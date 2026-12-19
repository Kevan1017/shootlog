package top.lrevan.shootlog

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.StatFs
import android.provider.Settings
import androidx.core.content.FileProvider
import java.io.File

class InstallerException(
    val code: String,
    message: String,
) : Exception(message)

object AppInstaller {
    private const val APK_MIME = "application/vnd.android.package-archive"

    fun availableBytes(path: File): Long {
        val target = if (path.exists()) path else path.parentFile ?: path
        val stat = StatFs(target.absolutePath)
        return stat.availableBytes
    }

    fun canInstallApk(activity: Activity): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return true
        return activity.packageManager.canRequestPackageInstalls()
    }

    fun openInstallPermissionSettings(activity: Activity): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return false
        val packageUri = Uri.parse("package:${activity.packageName}")
        val attempts = listOf(
            Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, packageUri),
            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, packageUri),
        )
        for (intent in attempts) {
            try {
                activity.startActivity(intent)
                return true
            } catch (_: ActivityNotFoundException) {
            } catch (_: SecurityException) {
            }
        }
        return false
    }

    fun installApk(
        activity: Activity,
        file: File,
        expectedPackageName: String,
    ) {
        if (!file.exists() || !file.isFile) {
            throw InstallerException("file_missing", "apk not found")
        }
        val updateDir = File(activity.cacheDir, "update").canonicalPath
        val canonical = file.canonicalPath
        if (!canonical.startsWith("$updateDir${File.separator}")) {
            throw InstallerException("invalid_args", "apk outside update cache")
        }
        if (!canInstallApk(activity)) {
            throw InstallerException("no_permission", "install permission not granted")
        }

        val pm = activity.packageManager
        val archive: PackageInfo = archiveInfo(pm, canonical)
            ?: throw InstallerException("invalid_apk", "cannot parse apk")
        if (archive.packageName != expectedPackageName) {
            throw InstallerException("package_mismatch", "package name mismatch")
        }
        val current: PackageInfo = try {
            pm.getPackageInfo(activity.packageName, 0)
        } catch (e: PackageManager.NameNotFoundException) {
            throw InstallerException("install_failed", e.message ?: "package not found")
        }
        if (archiveVersionCode(archive) <= archiveVersionCode(current)) {
            throw InstallerException("version_not_newer", "versionCode not newer")
        }

        val uri = try {
            FileProvider.getUriForFile(
                activity,
                "${activity.packageName}.fileprovider",
                file,
            )
        } catch (e: IllegalArgumentException) {
            throw InstallerException("install_failed", e.message ?: "file provider failed")
        }
        val intent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, APK_MIME)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        try {
            activity.startActivity(intent)
        } catch (_: ActivityNotFoundException) {
            throw InstallerException("no_installer", "no installer activity")
        } catch (_: SecurityException) {
            throw InstallerException("install_failed", "installer rejected uri")
        }
    }

    private fun archiveInfo(
        pm: PackageManager,
        path: String,
    ): PackageInfo? {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            pm.getPackageArchiveInfo(path, PackageManager.PackageInfoFlags.of(0))
        } else {
            @Suppress("DEPRECATION")
            pm.getPackageArchiveInfo(path, 0)
        }
    }

    private fun archiveVersionCode(info: PackageInfo): Long {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            info.longVersionCode
        } else {
            @Suppress("DEPRECATION")
            info.versionCode.toLong()
        }
    }
}
