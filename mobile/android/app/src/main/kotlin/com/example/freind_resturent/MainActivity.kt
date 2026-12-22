package com.example.freind_resturent

import android.app.Activity
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.Manifest
import android.content.pm.PackageManager
import android.speech.tts.TextToSpeech
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.util.Locale

class MainActivity : FlutterActivity() {
    private val local by lazy { OfflineSpeech(applicationContext) }
    private lateinit var media:MethodChannel
    private var permissionReply: MethodChannel.Result? = null
    private var waiting: MethodChannel.Result? = null
    private var speaker: TextToSpeech? = null
    private var ready = false
    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        speaker = TextToSpeech(this) { ready = it == TextToSpeech.SUCCESS }
        media=MethodChannel(engine.dartExecutor.binaryMessenger, "friends/media")
        media.setMethodCallHandler { call, result ->
            when (call.method) {
                "say" -> {
                    val t = speaker
                    val voice = if (ready) t?.voices?.firstOrNull { it.locale.language == Locale.ENGLISH.language && !it.isNetworkConnectionRequired && !it.features.orEmpty().contains("notInstalled") } else null
                    val ok = voice != null && t != null && t.setVoice(voice) == TextToSpeech.SUCCESS &&
                        t.speak(call.arguments as String, TextToSpeech.QUEUE_FLUSH, null, "menu") == TextToSpeech.SUCCESS
                    result.success(ok)
                }
                "cancel" -> { local.cancelled=true; speaker?.stop(); result.success(null) }
                "listen" -> {
                    if (permissionReply != null) return@setMethodCallHandler result.error("busy",null,null)
                    speaker?.stop()
                    if (checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED) record(result)
                    else {
                        permissionReply = result
                        requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO),6510)
                    }
                }
                "pick" -> {
                    if (waiting != null) return@setMethodCallHandler result.error("busy",null,null)
                    speaker?.stop()
                    val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type = "image/*"
                    }
                    waiting = result
                    try { startActivityForResult(intent, 6502) }
                    catch (_: Exception) { waiting = null; result.error("missing",null,null) }
                }
                else -> result.notImplemented()
            }
        }
    }
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != 6502) {
            super.onActivityResult(requestCode,resultCode,data)
            return
        }
        val reply = waiting ?: return
        waiting = null
        if (resultCode != Activity.RESULT_OK || data == null) return reply.success(null)

        val uri = data.data ?: return reply.success(null)
        Thread {
            try {
                val opts = BitmapFactory.Options().apply { inJustDecodeBounds = true }
                contentResolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it,null,opts) }
                require(opts.outWidth in 1..30000 && opts.outHeight in 1..30000)
                opts.inSampleSize = 1
                while (maxOf(opts.outWidth,opts.outHeight)/opts.inSampleSize > 1024) opts.inSampleSize *= 2
                opts.inJustDecodeBounds = false
                val image = requireNotNull(contentResolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it,null,opts) })
                val out = ByteArrayOutputStream()
                image.compress(Bitmap.CompressFormat.JPEG, 72, out)
                image.recycle()
                require(out.size() in 1..600000)
                runOnUiThread { reply.success(out.toByteArray()) }
            } catch (_: Exception) { runOnUiThread { reply.error("photo",null,null) } }
        }.start()
    }
    override fun onRequestPermissionsResult(code:Int, permissions:Array<out String>, results:IntArray) {
        super.onRequestPermissionsResult(code,permissions,results)
        if(code!=6510)return
        val reply=permissionReply ?: return
        permissionReply=null
        if(results.firstOrNull()==PackageManager.PERMISSION_GRANTED)record(reply)
        else reply.error("permission",null,null)
    }
    private fun record(reply:MethodChannel.Result) {
        if(!local.begin())return reply.error("busy",null,null)
        Thread {
            val answer=runCatching { local.capture { words -> runOnUiThread { if(!local.cancelled)media.invokeMethod("partial",words) } } }
            local.finish()
            runOnUiThread {
                if(answer.isFailure)reply.error("audio",null,null)
                else reply.success(answer.getOrNull())
            }
        }.start()
    }
    override fun onPause(){
        local.cancelled=true
        speaker?.stop()
        super.onPause()
    }
    override fun onDestroy() {
        local.close()
        speaker?.shutdown()
        super.onDestroy()
    }
}



