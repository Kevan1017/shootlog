package top.lrevan.shootlog

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "top.lrevan.shootlog/storage")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "hasFolderAccess" -> {
                        result.success(
                            Build.VERSION.SDK_INT >= Build.VERSION_CODES.R &&
                                hasAllFilesAccess(),
                        )
                    }
                    "saveToFolder" -> {
                        val filename = call.argument<String>("filename")
                        val bytes = call.argument<ByteArray>("bytes")
                        if (filename == null || bytes == null) {
                            result.error("bad_args", "filename or bytes missing", null)
                            return@setMethodCallHandler
                        }
                        if (!hasAllFilesAccess()) {
                            result.error(
                                "need_permission",
                                "MANAGE_EXTERNAL_STORAGE not granted",
                                null,
                            )
                            return@setMethodCallHandler
                        }
                        try {
                            result.success(saveToFolder(filename, bytes))
                        } catch (e: Exception) {
                            result.error("save_failed", e.message, null)
                        }
                    }
                    "openStorageSettings" -> {
                        openStorageSettings()
                        result.success(null)
                    }
                    "listLocalBackups" -> {
                        if (!hasAllFilesAccess()) {
                            result.error(
                                "need_permission",
                                "MANAGE_EXTERNAL_STORAGE not granted",
                                null,
                            )
                            return@setMethodCallHandler
                        }
                        try {
                            result.success(listLocalBackups())
                        } catch (e: Exception) {
                            result.error("list_failed", e.message, null)
                        }
                    }
                    "deleteLocalBackup" -> {
                        val name = call.argument<String>("name")
                        if (name == null) {
                            result.error("bad_args", "name missing", null)
                            return@setMethodCallHandler
                        }
                        if (!hasAllFilesAccess()) {
                            result.error(
                                "need_permission",
                                "MANAGE_EXTERNAL_STORAGE not granted",
                                null,
                            )
                            return@setMethodCallHandler
                        }
                        try {
                            result.success(deleteLocalBackup(name))
                        } catch (e: Exception) {
                            result.error("delete_failed", e.message, null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "top.lrevan.shootlog/install")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "availableBytes" -> {
                        val path = call.argument<String>("path")
                        if (path == null) {
                            result.error("invalid_args", "path missing", null)
                            return@setMethodCallHandler
                        }
                        try {
                            result.success(AppInstaller.availableBytes(File(path)))
                        } catch (e: Exception) {
                            result.error("invalid_args", e.message, null)
                        }
                    }
                    "canInstallApk" -> {
                        result.success(AppInstaller.canInstallApk(this))
                    }
                    "openInstallPermissionSettings" -> {
                        result.success(AppInstaller.openInstallPermissionSettings(this))
                    }
                    "installApk" -> {
                        val path = call.argument<String>("path")
                        val expectedPackageName =
                            call.argument<String>("expectedPackageName")
                        if (path == null || expectedPackageName == null) {
                            result.error("invalid_args", "path or package missing", null)
                            return@setMethodCallHandler
                        }
                        try {
                            AppInstaller.installApk(this, File(path), expectedPackageName)
                            result.success(null)
                        } catch (e: InstallerException) {
                            result.error(e.code, e.message, null)
                        } catch (e: Exception) {
                            result.error("install_failed", e.message, null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun hasAllFilesAccess(): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.R || Environment.isExternalStorageManager()

    // Android 10 及以下没有「所有文件访问」开关，返回 null 由 Dart 侧回退到系统保存框。
    private fun saveToFolder(filename: String, bytes: ByteArray): String? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return null
        val dir = File(Environment.getExternalStorageDirectory(), "拾光")
        if (!dir.exists() && !dir.mkdirs()) throw IllegalStateException("mkdir failed")

        // 清掉上次中断留下的隐藏临时文件。
        dir.listFiles { file -> file.name.startsWith(".") && file.name.endsWith(".tmp") }
            ?.forEach { it.delete() }

        val target = uniqueTarget(dir, filename)
        val tmp = File(dir, ".${target.name}.tmp")
        tmp.writeBytes(bytes)
        if (!tmp.renameTo(target)) {
            tmp.delete()
            throw IllegalStateException("rename failed")
        }
        return target.absolutePath
    }

    // 重名时追加 -1、-2…，不覆盖已有备份。
    private fun uniqueTarget(dir: File, filename: String): File {
        val first = File(dir, filename)
        if (!first.exists()) return first
        val base = filename.removeSuffix(".zip")
        var index = 1
        while (true) {
            val candidate = File(dir, "$base-$index.zip")
            if (!candidate.exists()) return candidate
            index++
        }
    }

    private fun backupDir(): File = File(Environment.getExternalStorageDirectory(), "拾光")

    private fun isBackupName(name: String): Boolean =
        name.endsWith(".zip") &&
            (name.startsWith("shootlog-") ||
                name.startsWith("pre-restore-") ||
                name.startsWith("snapshot-")) &&
            !name.contains('/') && !name.contains('\\') && !name.startsWith(".")

    // Android 10 及以下存不了「拾光」，列表直接返回空。
    private fun listLocalBackups(): List<Map<String, Any?>> {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return emptyList()
        val dir = backupDir()
        val files = dir.listFiles { file -> file.isFile && isBackupName(file.name) }
            ?: return emptyList()
        return files.map {
            mapOf(
                "name" to it.name,
                "size" to it.length(),
                "modified" to it.lastModified(),
            )
        }
    }

    private fun deleteLocalBackup(name: String): Boolean {
        if (!isBackupName(name)) throw IllegalArgumentException("invalid name")
        return File(backupDir(), name).delete()
    }

    private fun openStorageSettings() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return
        val packageUri = Uri.parse("package:$packageName")
        val attempts = listOf(
            Intent(Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION, packageUri),
            Intent(Settings.ACTION_MANAGE_ALL_FILES_ACCESS_PERMISSION),
            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, packageUri),
        )
        for (intent in attempts) {
            try {
                startActivity(intent)
                return
            } catch (_: Exception) {
            }
        }
    }
}
