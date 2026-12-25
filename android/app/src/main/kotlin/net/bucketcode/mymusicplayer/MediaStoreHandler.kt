package net.bucketcode.mymusicplayer

import android.content.Context
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

class MediaStoreHandler(private val context: Context) : MethodChannel.MethodCallHandler {
    private val main = Handler(Looper.getMainLooper())

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "sdkInt" -> result.success(Build.VERSION.SDK_INT)
            "mountedVolumes" -> reply(result, ::mountedVolumes)
            "audioFiles" -> reply(result, ::audioFiles)
            else -> result.notImplemented()
        }
    }

    // Las consultas pueden tardar con muchos archivos.
    private fun reply(result: MethodChannel.Result, work: () -> Any) {
        worker.execute {
            val outcome = runCatching(work)
            main.post {
                outcome.fold(
                    { result.success(it) },
                    { result.error("media_store", it.message, null) },
                )
            }
        }
    }

    // Hay un directorio de la app por cada volumen montado, en cualquier version.
    private fun mountedVolumes(): List<String> =
        context.getExternalFilesDirs(null)
            .filterNotNull()
            .filter {
                val state = Environment.getExternalStorageState(it)
                state == Environment.MEDIA_MOUNTED ||
                    state == Environment.MEDIA_MOUNTED_READ_ONLY
            }
            .map { it.absolutePath.substringBefore("/Android/") }

    @Suppress("DEPRECATION") // DATA es la unica ruta utilizable por el reproductor.
    private fun audioFiles(): List<Map<String, Any>> {
        val columns = arrayOf(
            MediaStore.Audio.Media.DATA,
            MediaStore.Audio.Media.SIZE,
            MediaStore.Audio.Media.IS_MUSIC,
        )
        val cursor = context.contentResolver.query(
            MediaStore.Audio.Media.EXTERNAL_CONTENT_URI,
            columns,
            null,
            null,
            null,
        ) ?: error("MediaStore query failed")

        return cursor.use {
            buildList {
                while (it.moveToNext()) {
                    val path = it.getString(0) ?: continue
                    add(
                        mapOf(
                            "path" to path,
                            "size" to it.getLong(1),
                            "isMusic" to (it.getInt(2) != 0),
                        ),
                    )
                }
            }
        }
    }

    private companion object {
        val worker = Executors.newSingleThreadExecutor()
    }
}
