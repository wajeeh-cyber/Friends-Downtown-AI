package com.example.freind_resturent

import android.annotation.SuppressLint
import android.content.Context
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.MediaRecorder
import java.io.File
import java.util.concurrent.atomic.AtomicBoolean
import java.util.zip.ZipInputStream
import org.json.JSONObject
import org.vosk.Model
import org.vosk.Recognizer

class OfflineSpeech(private val context:Context) {
    private val active=AtomicBoolean()
    @Volatile var cancelled=false
    @Volatile private var disposed=false
    private var model:Model?=null
    fun begin():Boolean {
        if(disposed || !active.compareAndSet(false,true))return false
        cancelled=false
        return true
    }
    @Synchronized fun finish(){active.set(false);if(disposed)close()}
    @Synchronized fun close(){
        disposed=true
        cancelled=true
        if(!active.get()){model?.close();model=null}
    }
    private fun english():Model {
        model?.let{return it}
        val dir=File(context.noBackupFilesDir,"vosk-model-small-en-us-0.15")
        val ready=File(dir,".installed")
        if(!ready.exists()){
            ZipInputStream(context.assets.open("friends-english.zip").buffered()).use { zip ->
                while(true){
                    val item=zip.nextEntry?:break
                    if(item.isDirectory)continue
                    val file=File(context.noBackupFilesDir,item.name)
                    require(file.canonicalPath.startsWith(dir.canonicalPath+File.separator))
                    file.parentFile?.mkdirs()
                    file.outputStream().use{zip.copyTo(it)}
                }
            }
            ready.createNewFile()
        }
        return Model(dir.path).also{model=it}
    }
    @SuppressLint("MissingPermission")
    fun capture(partial:(String)->Unit):String? {
        val recognizer=Recognizer(english(),16000f)
        try {
            if(cancelled)return null
            val channel=AudioFormat.CHANNEL_IN_MONO
            val format=AudioFormat.ENCODING_PCM_16BIT
            val mic=AudioRecord(MediaRecorder.AudioSource.VOICE_RECOGNITION,16000,channel,format,maxOf(8192,AudioRecord.getMinBufferSize(16000,channel,format)))
            try {
                val block=ShortArray(1600)
                mic.startRecording()
                for(i in 0 until 120){
                    if(cancelled)return null
                    val n=mic.read(block,0,block.size)
                    check(n>0)
                    if(recognizer.acceptWaveForm(block,n)){
                        val text=JSONObject(recognizer.result).optString("text").trim()
                        if(text.isNotEmpty())return text
                    } else {
                        val words=JSONObject(recognizer.partialResult).optString("partial")
                        if(words.isNotBlank())partial(words)
                    }
                }
                return JSONObject(recognizer.finalResult).optString("text").trim().ifEmpty{null}
            } finally {mic.release()}
        } finally {recognizer.close()}
    }
}

