package com.budget.tracker_app

import android.Manifest
import android.content.ContentUris
import android.content.ContentValues
import android.content.Context
import android.content.pm.PackageManager
import android.database.sqlite.SQLiteDatabase
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import android.util.Base64
import androidx.work.Constraints
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.PeriodicWorkRequest
import androidx.work.WorkManager
import androidx.work.Worker
import androidx.work.WorkerParameters
import org.json.JSONObject
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.concurrent.TimeUnit

private const val PREFS = "FlutterSharedPreferences"

// Files in Download/<subdir>. They stay after the app is uninstalled. Android
// 10 and newer need no permission for files the app creates there
object Downloads {
    data class Entry(val id: Long, val name: String, val size: Long, val modified: Long, val path: String?)

    fun relativePath(subdir: String) = Environment.DIRECTORY_DOWNLOADS + "/" + subdir + "/"

    // Android 9 and older need storage access
    fun canWrite(context: Context) =
        Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q ||
            context.checkSelfPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE) == PackageManager.PERMISSION_GRANTED

    fun save(context: Context, subdir: String, name: String, bytes: ByteArray, mime: String): String {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val values = ContentValues().apply {
                put(MediaStore.Downloads.DISPLAY_NAME, name)
                put(MediaStore.Downloads.MIME_TYPE, mime)
                put(MediaStore.Downloads.RELATIVE_PATH, relativePath(subdir))
                put(MediaStore.Downloads.IS_PENDING, 1)
            }
            val resolver = context.contentResolver
            val uri = resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
                ?: throw Exception("Couldn't create the file")
            resolver.openOutputStream(uri)?.use { it.write(bytes) }
                ?: throw Exception("Couldn't write the file")
            values.clear()
            values.put(MediaStore.Downloads.IS_PENDING, 0)
            resolver.update(uri, values, null, null)
        } else {
            if (!canWrite(context)) throw Exception("Allow storage access, then try again")
            @Suppress("DEPRECATION")
            val folder = File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS), subdir)
            folder.mkdirs()
            File(folder, name).writeBytes(bytes)
        }
        return relativePath(subdir) + name
    }

    // The files this app saved in Download/<subdir>
    fun list(context: Context, subdir: String): List<Entry> {
        val files = mutableListOf<Entry>()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val projection = arrayOf(
                MediaStore.Downloads._ID,
                MediaStore.Downloads.DISPLAY_NAME,
                MediaStore.Downloads.SIZE,
                MediaStore.Downloads.DATE_MODIFIED,
            )
            context.contentResolver.query(
                MediaStore.Downloads.EXTERNAL_CONTENT_URI,
                projection,
                MediaStore.Downloads.RELATIVE_PATH + "=?",
                arrayOf(relativePath(subdir)),
                null,
            )?.use { cursor ->
                while (cursor.moveToNext()) {
                    files.add(Entry(cursor.getLong(0), cursor.getString(1) ?: "", cursor.getLong(2), cursor.getLong(3) * 1000, null))
                }
            }
        } else {
            @Suppress("DEPRECATION")
            val folder = File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS), subdir)
            folder.listFiles()?.filter { it.isFile }?.forEach {
                files.add(Entry(-1L, it.name, it.length(), it.lastModified(), it.absolutePath))
            }
        }
        return files
    }

    fun delete(context: Context, id: Long, path: String?) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q && id >= 0) {
            context.contentResolver.delete(ContentUris.withAppendedId(MediaStore.Downloads.EXTERNAL_CONTENT_URI, id), null, null)
        } else if (path != null) {
            File(path).delete()
        }
    }
}

// The backup key the app stored when a backup password was set (never the
// password). In the app's private preferences, not in the database or backups
object BackupKeys {
    class Key(val key: ByteArray, val salt: ByteArray, val iterations: Int)

    fun load(context: Context): Key? {
        val json = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .getString("flutter.cw_backup_key", null) ?: return null
        return try {
            val o = JSONObject(json)
            Key(
                Base64.decode(o.getString("key"), Base64.DEFAULT),
                Base64.decode(o.getString("salt"), Base64.DEFAULT),
                o.getInt("iterations"),
            )
        } catch (e: Exception) {
            null
        }
    }

    fun encrypt(key: Key, bytes: ByteArray) = BackupCrypto.encrypt(bytes, key.key, key.salt, key.iterations)
}

object AutoBackups {
    const val FOLDER = "Cashew-Wise"
    const val PREFIX = "cashew-wise-backup-"
    // Milliseconds of the last automatic backup, shared with the Dart side
    const val LAST_KEY = "flutter.cw_last_backup_ms"
    private const val WORK = "cashew-wise-auto-backup"

    // Checks twice a day; a backup is made when one is due
    fun schedule(context: Context, enabled: Boolean) {
        val manager = WorkManager.getInstance(context.applicationContext)
        if (!enabled) {
            manager.cancelUniqueWork(WORK)
            return
        }
        val request = PeriodicWorkRequest.Builder(AutoBackupWorker::class.java, 12, TimeUnit.HOURS)
            .setConstraints(
                Constraints.Builder()
                    .setRequiresBatteryNotLow(true)
                    .setRequiresStorageNotLow(true)
                    .build()
            )
            .build()
        manager.enqueueUniquePeriodicWork(WORK, ExistingPeriodicWorkPolicy.KEEP, request)
    }

    fun fileName(time: Long, encrypted: Boolean) =
        PREFIX + SimpleDateFormat("yyyy-MM-dd-HHmm", Locale.US).format(Date(time)) +
            (if (encrypted) BackupCrypto.EXTENSION else ".sql")

    // Keeps the newest few
    fun prune(context: Context, keep: Int) {
        Downloads.list(context, FOLDER)
            .filter { it.name.startsWith(PREFIX) }
            .sortedByDescending { it.modified }
            .drop(keep)
            .forEach {
                try {
                    Downloads.delete(context, it.id, it.path)
                } catch (e: Exception) {
                }
            }
    }
}

// A backup while the app is closed: copies the database file, checks the copy,
// encrypts it when a backup password is set and saves it in Download
class AutoBackupWorker(context: Context, params: WorkerParameters) : Worker(context, params) {
    override fun doWork(): Result {
        val context = applicationContext
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val settings = try {
            JSONObject(prefs.getString("flutter.userSettings", null) ?: "{}")
        } catch (e: Exception) {
            JSONObject()
        }
        if (!settings.optBoolean("localAutoBackups", true)) return Result.success()
        val days = settings.optInt("localAutoBackupDays", 7).coerceAtLeast(1)
        val keep = settings.optInt("localAutoBackupKeep", 5).coerceAtLeast(1)
        val now = System.currentTimeMillis()
        // Backups made by versions before this one only noted it in settings
        val lastFromSettings = try {
            java.time.LocalDateTime.parse(settings.optString("lastLocalAutoBackup", ""))
                .atZone(java.time.ZoneId.systemDefault()).toInstant().toEpochMilli()
        } catch (e: Exception) {
            0L
        }
        val last = maxOf(
            try { prefs.getLong(AutoBackups.LAST_KEY, 0L) } catch (e: Exception) { 0L },
            lastFromSettings,
        )
        if (now - last < days * 24L * 3600_000L - 3600_000L) return Result.success()
        // No permission dialogs in the background (Android 9 and older)
        if (!Downloads.canWrite(context)) return Result.success()
        val db = File(context.getDir("flutter", Context.MODE_PRIVATE), "db.sqlite")
        if (!db.exists()) return Result.success()
        val bytes = stableCopy(db) ?: return Result.retry()
        when (check(context, bytes)) {
            Check.DAMAGED -> return Result.retry()
            // Right after reinstalling: an empty file must never be the newest backup
            Check.EMPTY -> return Result.success()
            else -> {}
        }
        return try {
            val key = BackupKeys.load(context)
            Downloads.save(
                context,
                AutoBackups.FOLDER,
                AutoBackups.fileName(now, key != null),
                if (key != null) BackupKeys.encrypt(key, bytes) else bytes,
                "application/octet-stream",
            )
            AutoBackups.prune(context, keep)
            prefs.edit().putLong(AutoBackups.LAST_KEY, now).apply()
            Result.success()
        } catch (e: Exception) {
            Result.retry()
        }
    }

    // The file as it is between writes: not while a write is under way
    // (a -journal file), and unchanged while it was read
    private fun stableCopy(db: File): ByteArray? {
        repeat(3) {
            val journal = File(db.path + "-journal")
            if (!(journal.exists() && journal.length() > 0)) {
                val size = db.length()
                val modified = db.lastModified()
                val bytes = db.readBytes()
                // A write that started while reading leaves a -journal
                if (!(journal.exists() && journal.length() > 0) &&
                    bytes.size.toLong() == size && db.length() == size && db.lastModified() == modified &&
                    String(bytes.copyOfRange(0, minOf(15, bytes.size))) == "SQLite format 3"
                ) return bytes
            }
            Thread.sleep(3000)
        }
        return null
    }

    private enum class Check { OK, EMPTY, DAMAGED, UNKNOWN }

    private fun check(context: Context, bytes: ByteArray): Check {
        val copy = File(context.cacheDir, "auto-backup-check.sqlite")
        try {
            copy.writeBytes(bytes)
            SQLiteDatabase.openDatabase(copy.path, null, SQLiteDatabase.OPEN_READONLY).use { db ->
                db.rawQuery("PRAGMA quick_check", null).use { c ->
                    if (!c.moveToFirst() || c.getString(0) != "ok") return Check.DAMAGED
                }
                db.rawQuery("SELECT 1 FROM transactions LIMIT 1", null).use { c ->
                    return if (c.moveToFirst()) Check.OK else Check.EMPTY
                }
            }
        } catch (e: Exception) {
            // An older Android SQLite that can't read it: the copy itself was
            // checked to be stable
            return Check.UNKNOWN
        } finally {
            copy.delete()
            File(copy.path + "-journal").delete()
        }
    }
}
