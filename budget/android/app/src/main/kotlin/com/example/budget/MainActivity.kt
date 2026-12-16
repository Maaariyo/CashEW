package com.budget.tracker_app

import android.Manifest
import android.content.ComponentName
import android.content.Intent
import android.net.Uri
import android.provider.Settings
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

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
                                call.argument<Boolean>("encrypt") ?: false,
                            )
                        )
                        "listDownloads" -> result.success(
                            Downloads.list(this, call.argument<String>("subdir")!!).map {
                                mapOf(
                                    "id" to it.id,
                                    "name" to it.name,
                                    "size" to it.size,
                                    "modified" to it.modified,
                                    "path" to it.path,
                                )
                            }
                        )
                        "deleteDownload" -> {
                            Downloads.delete(this, call.argument<Number>("id")!!.toLong(), call.argument<String>("path"))
                            result.success(true)
                        }
                        "scheduleAutoBackups" -> {
                            AutoBackups.schedule(this, call.argument<Boolean>("enabled") ?: true)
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

    // Encrypted with the stored backup key when asked; the Dart side names
    // the file
    private fun saveToDownloads(
        subdir: String,
        name: String,
        bytes: ByteArray,
        mime: String,
        askPermission: Boolean,
        encrypt: Boolean,
    ): String {
        if (!Downloads.canWrite(this)) {
            if (askPermission) {
                requestPermissions(arrayOf(Manifest.permission.WRITE_EXTERNAL_STORAGE), 4815)
                throw Exception("Allow storage access, then try again")
            }
            throw Exception("Storage access is off: open Automatic backups and tap Back up now")
        }
        val data = if (encrypt) {
            val key = BackupKeys.load(this) ?: throw Exception("No backup password is set")
            BackupKeys.encrypt(key, bytes)
        } else bytes
        return Downloads.save(this, subdir, name, data, mime)
    }

    private fun captureAccessEnabled(): Boolean {
        val enabled = Settings.Secure.getString(contentResolver, "enabled_notification_listeners") ?: return false
        val component = ComponentName(this, PaymentCaptureService::class.java).flattenToString()
        return enabled.split(":").any { it == component }
    }
}
