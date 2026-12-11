package com.example.expense_tracker

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.IOException

/**
 * Channel "keeptang/export": "download my data". Opens Android's own
 * "save as" screen (no storage permission needed) and writes the bytes only
 * to the file the user picked. Returns true when written, false when the
 * user backed out.
 */
internal class FileExporter(private val activity: Activity) {
    companion object {
        private const val CHANNEL = "keeptang/export"
        private const val REQUEST = 0x4B54 // "KT"

        fun register(activity: Activity, messenger: BinaryMessenger): Pair<MethodChannel, FileExporter> {
            val exporter = FileExporter(activity)
            val channel = MethodChannel(messenger, CHANNEL)
            channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "save" -> exporter.save(
                        call.argument<String>("name"),
                        call.argument<String>("mime"),
                        call.argument<ByteArray>("bytes"),
                        result,
                    )
                    else -> result.notImplemented()
                }
            }
            return channel to exporter
        }
    }

    private var pendingBytes: ByteArray? = null
    private var pendingResult: MethodChannel.Result? = null
    private val main = Handler(Looper.getMainLooper())

    private fun save(name: String?, mime: String?, bytes: ByteArray?, result: MethodChannel.Result) {
        if (bytes == null || name.isNullOrBlank()) {
            result.error("args", "name and bytes are required", null)
            return
        }
        if (pendingResult != null) {
            result.error("busy", "a save is already open", null)
            return
        }
        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT)
            .addCategory(Intent.CATEGORY_OPENABLE)
            .setType(mime ?: "application/octet-stream")
            .putExtra(Intent.EXTRA_TITLE, name)
        pendingBytes = bytes
        pendingResult = result
        try {
            activity.startActivityForResult(intent, REQUEST)
        } catch (e: ActivityNotFoundException) {
            clear()
            result.error("no-picker", null, null)
        }
    }

    /** True when [requestCode] was ours. */
    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQUEST) return false
        val bytes = pendingBytes
        val result = pendingResult
        clear()
        if (bytes == null || result == null) return true
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result.success(false)
            return true
        }
        Thread {
            try {
                val out = activity.contentResolver.openOutputStream(uri, "wt")
                    ?: throw IOException("no output stream")
                out.use { it.write(bytes) }
                main.post { result.success(true) }
            } catch (e: Exception) {
                main.post { result.error("write", null, null) }
            }
        }.start()
        return true
    }

    private fun clear() {
        pendingBytes = null
        pendingResult = null
    }
}
