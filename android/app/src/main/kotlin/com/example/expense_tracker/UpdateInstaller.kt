package com.example.expense_tracker

import android.content.Context
import android.content.Intent
import androidx.core.content.FileProvider
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File

/** Shares a downloaded update APK with Android's package installer. */
class UpdateFileProvider : FileProvider()

/**
 * Channel "keeptang/update": hands a release APK the app downloaded from
 * GitHub Releases to Android's installer. Android then asks the user to
 * confirm (and, the first time, to allow installs from KeepTang).
 */
object UpdateInstaller {
    fun register(context: Context, messenger: BinaryMessenger): MethodChannel {
        val channel = MethodChannel(messenger, "keeptang/update")
        channel.setMethodCallHandler { call, result ->
            if (call.method != "installApk") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val path = call.argument<String>("path")
            if (path == null) {
                result.error("args", "Missing APK path", null)
                return@setMethodCallHandler
            }
            try {
                val uri = FileProvider.getUriForFile(
                    context,
                    "${context.packageName}.updates",
                    File(path),
                )
                val intent = Intent(Intent.ACTION_VIEW).apply {
                    setDataAndType(uri, "application/vnd.android.package-archive")
                    addFlags(
                        Intent.FLAG_GRANT_READ_URI_PERMISSION or
                            Intent.FLAG_ACTIVITY_NEW_TASK,
                    )
                }
                context.startActivity(intent)
                result.success(true)
            } catch (e: Exception) {
                result.error("install", e.message, null)
            }
        }
        return channel
    }
}
