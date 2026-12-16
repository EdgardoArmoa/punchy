package com.punchy.app

import android.app.Activity
import android.content.ContentUris
import android.content.Intent
import android.os.Build
import android.provider.MediaStore
import androidx.activity.result.ActivityResultLauncher
import androidx.activity.result.IntentSenderRequest
import androidx.activity.result.contract.ActivityResultContracts
import com.ryanheise.audioservice.AudioServiceFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : AudioServiceFragmentActivity() {
    private val channelName = "punchy/media_delete"
    private var pendingResult: MethodChannel.Result? = null

    private val deleteLauncher: ActivityResultLauncher<IntentSenderRequest> =
        registerForActivityResult(ActivityResultContracts.StartIntentSenderForResult()) { result ->
            pendingResult?.success(result.resultCode == Activity.RESULT_OK)
            pendingResult = null
        }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                if (call.method == "deleteSong") {
                    val songId = (call.argument<Number>("songId"))?.toLong()
                    if (songId == null) {
                        result.success(false)
                        return@setMethodCallHandler
                    }
                    deleteMediaSong(songId, result)
                } else {
                    result.notImplemented()
                }
            }
    }

    private fun deleteMediaSong(songId: Long, result: MethodChannel.Result) {
        val uri = ContentUris.withAppendedId(
            MediaStore.Audio.Media.EXTERNAL_CONTENT_URI,
            songId
        )

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            pendingResult = result
            val pendingIntent = MediaStore.createDeleteRequest(contentResolver, listOf(uri))
            val intentSenderRequest = IntentSenderRequest.Builder(pendingIntent.intentSender).build()
            deleteLauncher.launch(intentSenderRequest)
        } else {
            val deletedRows = contentResolver.delete(uri, null, null)
            result.success(deletedRows > 0)
        }
    }
}