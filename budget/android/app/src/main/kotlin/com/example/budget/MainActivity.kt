package com.budget.tracker_app

import android.Manifest
import android.content.ComponentName
import android.content.ContentUris
import android.content.ContentValues
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import android.provider.Settings
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity: FlutterFragmentActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "cashew_wise/native")
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "saveToDownloads" -> result.success(
                            saveToDownloads(
                                call.argument<String>("subdir")!!,
                                call.argument<String>("name")!!,
                                call.argument<ByteArray>("bytes")!!,
                                call.argument<String>("mime") ?: "application/octet-stream",
                                call.argument<Boolean>("askPermission") ?: true,
                            )
                        )
                        "listDownloads" -> result.success(listDownloads(call.argument<String>("subdir")!!))
                        "deleteDownload" -> {
                            deleteDownload(call.argument<Number>("id")!!.toLong(), call.argument<String>("path"))
                            result.success(true)
                        }
                        "captureAccessEnabled" -> result.success(captureAccessEnabled())
                        "openAppInfo" -> {
                            startActivity(
                                Intent(
                                    Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                    Uri.fromParts("package", packageName, null)
                                ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            )
                            result.success(true)
                        }
                        "openCaptureSettings" -> {
                            startActivity(
                                Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)
                                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            )
                            result.success(true)
                        }
                        else -> result.notImplemented()
                    }
                } catch (e: Exception) {
                    result.error("native_error", e.message ?: e.toString(), null)
                }
            }
    }

    private fun relativePath(subdir: String) = Environment.DIRECTORY_DOWNLOADS + "/" + subdir + "/"

    // Files in Download/<subdir> stay after the app is uninstalled. Android 10
    // and newer need no permission for files the app creates there
    private fun saveToDownloads(subdir: String, name: String, bytes: ByteArray, mime: String, askPermission: Boolean): String {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val values = ContentValues().apply {
                put(MediaStore.Downloads.DISPLAY_NAME, name)
                put(MediaStore.Downloads.MIME_TYPE, mime)
                put(MediaStore.Downloads.RELATIVE_PATH, relativePath(subdir))
                put(MediaStore.Downloads.IS_PENDING, 1)
            }
            val resolver = contentResolver
            val uri = resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
                ?: throw Exception("Couldn't create the file")
            resolver.openOutputStream(uri)?.use { it.write(bytes) }
                ?: throw Exception("Couldn't write the file")
            values.clear()
            values.put(MediaStore.Downloads.IS_PENDING, 0)
            resolver.update(uri, values, null, null)
        } else {
            if (checkSelfPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE) != PackageManager.PERMISSION_GRANTED) {
                if (askPermission) {
                    requestPermissions(arrayOf(Manifest.permission.WRITE_EXTERNAL_STORAGE), 4815)
                    throw Exception("Allow storage access, then try again")
                }
                throw Exception("Storage access is off: open Automatic backups and tap Back up now")
            }
            @Suppress("DEPRECATION")
            val folder = File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS), subdir)
            folder.mkdirs()
            File(folder, name).writeBytes(bytes)
        }
        return relativePath(subdir) + name
    }

    // The files this app saved in Download/<subdir>
    private fun listDownloads(subdir: String): List<Map<String, Any>> {
        val files = mutableListOf<Map<String, Any>>()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val projection = arrayOf(
                MediaStore.Downloads._ID,
                MediaStore.Downloads.DISPLAY_NAME,
                MediaStore.Downloads.SIZE,
                MediaStore.Downloads.DATE_MODIFIED,
            )
            contentResolver.query(
                MediaStore.Downloads.EXTERNAL_CONTENT_URI,
                projection,
                MediaStore.Downloads.RELATIVE_PATH + "=?",
                arrayOf(relativePath(subdir)),
                null,
            )?.use { cursor ->
                while (cursor.moveToNext()) {
                    files.add(
                        mapOf(
                            "id" to cursor.getLong(0),
                            "name" to (cursor.getString(1) ?: ""),
                            "size" to cursor.getLong(2),
                            "modified" to cursor.getLong(3) * 1000,
                        )
                    )
                }
            }
        } else {
            @Suppress("DEPRECATION")
            val folder = File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS), subdir)
            folder.listFiles()?.filter { it.isFile }?.forEach {
                files.add(mapOf("id" to -1L, "name" to it.name, "size" to it.length(),
                    "modified" to it.lastModified(), "path" to it.absolutePath))
            }
        }
        return files
    }

    private fun deleteDownload(id: Long, path: String?) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q && id >= 0) {
            contentResolver.delete(ContentUris.withAppendedId(MediaStore.Downloads.EXTERNAL_CONTENT_URI, id), null, null)
        } else if (path != null) {
            File(path).delete()
        }
    }

    private fun captureAccessEnabled(): Boolean {
        val enabled = Settings.Secure.getString(contentResolver, "enabled_notification_listeners") ?: return false
        val component = ComponentName(this, PaymentCaptureService::class.java).flattenToString()
        return enabled.split(":").any { it == component }
    }
}
