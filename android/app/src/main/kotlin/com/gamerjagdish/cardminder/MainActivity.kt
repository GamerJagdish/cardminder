package com.gamerjagdish.cardminder

import android.content.Intent
import android.net.Uri
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val channelName = "com.gamerjagdish.cardminder/file_utils"

    // Storage calls can be slow, so they run off the main thread.
    private val storageExecutor = Executors.newSingleThreadExecutor()

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "canWriteToFolder" -> runStorageCall(result) {
                        BackupFolderAccess.canWrite(this, folderUri(call))
                    }
                    "writeFileToFolder" -> runStorageCall(result) {
                        BackupFolderAccess.writeFile(
                            this,
                            folderUri(call),
                            call.argument<String>("fileName")!!,
                            call.argument<ByteArray>("content")!!,
                        )
                        null
                    }
                    "releaseFolder" -> runStorageCall(result) {
                        BackupFolderAccess.release(this, folderUri(call))
                        null
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onDestroy() {
        storageExecutor.shutdown()
        super.onDestroy()
    }

    private fun folderUri(call: MethodCall): Uri = Uri.parse(call.argument<String>("uri")!!)

    /** Runs [work] in the background and sends its result back on the main thread. */
    private fun runStorageCall(result: MethodChannel.Result, work: () -> Any?) {
        storageExecutor.execute {
            try {
                val value = work()
                runOnUiThread { result.success(value) }
            } catch (e: Exception) {
                runOnUiThread { result.error("STORAGE_ERROR", e.message, null) }
            }
        }
    }
}
