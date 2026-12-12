package com.blue.segmeris

import android.app.Activity
import android.content.Intent
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import androidx.core.content.pm.PackageInfoCompat
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMethodCodec
import java.io.File

class UpdateFileProvider : FileProvider()

/** Archive parsing and certificate checks run on the engine's serial task queue. */
internal class UpdateInstaller(private val activity: Activity) {
    fun register(messenger: BinaryMessenger): MethodChannel {
        val channel = MethodChannel(
            messenger, "com.blue.segmeris/update", StandardMethodCodec.INSTANCE,
            messenger.makeBackgroundTaskQueue()
        )
        channel.setMethodCallHandler { call, result ->
            val intent = try {
                when (call.method) {
                    "requestInstallAccess" -> {
                        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O ||
                            activity.packageManager.canRequestPackageInstalls()) {
                            result.success(true)
                            return@setMethodCallHandler
                        }
                        Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:${activity.packageName}"))
                    }
                    "install" -> verifiedIntent(call)
                    else -> {
                        result.notImplemented()
                        return@setMethodCallHandler
                    }
                }
            } catch (_: Exception) {
                result.error("UPDATE_INVALID", "Could not verify the application package", null)
                return@setMethodCallHandler
            }
            activity.runOnUiThread {
                try {
                    check(!activity.isFinishing && !activity.isDestroyed)
                    activity.startActivity(intent)
                    result.success(if (call.method == "install") null else false)
                } catch (_: Exception) {
                    result.error("UPDATE_UNAVAILABLE", "System package installer is unavailable", null)
                }
            }
        }
        return channel
    }

    @Suppress("DEPRECATION")
    private fun verifiedIntent(call: MethodCall): Intent {
        val archive = File(requireNotNull(call.argument<String>("path"))).canonicalFile
        val root = File(activity.cacheDir, "segmeris-updates").canonicalFile
        require(archive.parentFile?.parentFile == root && archive.isFile && archive.extension == "apk")
        val manager = activity.packageManager
        val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            PackageManager.GET_SIGNING_CERTIFICATES
        } else PackageManager.GET_SIGNATURES
        val installed = manager.getPackageInfo(activity.packageName, flags)
        val candidate = requireNotNull(manager.getPackageArchiveInfo(archive.path, flags))
        UpdatePackageVerifier.checkIdentity(
            installed, candidate, requireNotNull(call.argument<String>("version")),
            call.argument<Number>("build")?.toLong()
        )
        val uri = FileProvider.getUriForFile(activity, "${activity.packageName}.updates", archive)
        return Intent(Intent.ACTION_VIEW)
            .setDataAndType(uri, "application/vnd.android.package-archive")
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
    }
}

internal object UpdatePackageVerifier {
    fun checkIdentity(installed: PackageInfo, candidate: PackageInfo, version: String, build: Long?) {
        require(candidate.packageName == installed.packageName)
        require(candidate.versionName == version)
        val code = PackageInfoCompat.getLongVersionCode(candidate)
        require(code > PackageInfoCompat.getLongVersionCode(installed))
        require(build == null || code == build)
        val signers = certificates(installed)
        require(signers.isNotEmpty() && certificates(candidate) == signers)
    }

    @Suppress("DEPRECATION")
    private fun certificates(info: PackageInfo) = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
        info.signingInfo?.apkContentsSigners.orEmpty().toSet()
    } else info.signatures.orEmpty().toSet()
}
