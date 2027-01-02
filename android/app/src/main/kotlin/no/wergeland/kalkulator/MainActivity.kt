package no.wergeland.kalkulator

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.os.PowerManager
import androidx.core.splashscreen.SplashScreen.Companion.installSplashScreen
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var fileResult: MethodChannel.Result? = null
    private var textToSave: String? = null

    /** Holder prosessoren våken under bryggingen når Home Assistant er i bruk. */
    private val wakeLock by lazy {
        (applicationContext.getSystemService(Context.POWER_SERVICE) as PowerManager)
            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "wergeland:brygging")
            .apply { setReferenceCounted(false) }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        installSplashScreen()
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        setUpFiles(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "wergeland/vaaken")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "hold" -> {
                        wakeLock.acquire((call.arguments as Number).toLong())
                        result.success(null)
                    }
                    "release" -> {
                        releaseWakeLock()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    // ── Sikkerhetskopi: lagre og åpne en fil brukeren velger ────────────────

    private fun setUpFiles(flutterEngine: FlutterEngine) {
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "wergeland/filer")
            .setMethodCallHandler { call, result ->
                val intent = when (call.method) {
                    "save" -> Intent(Intent.ACTION_CREATE_DOCUMENT)
                        .setType("application/json")
                        .putExtra(Intent.EXTRA_TITLE, call.argument<String>("name"))
                    // Filer fra e-post og skytjenester har ofte en annen type
                    "open" -> Intent(Intent.ACTION_OPEN_DOCUMENT).setType("*/*")
                    else -> return@setMethodCallHandler result.notImplemented()
                }.addCategory(Intent.CATEGORY_OPENABLE)
                fileResult?.success(null)
                fileResult = result
                textToSave = call.argument<String>("text")
                try {
                    @Suppress("DEPRECATION")
                    startActivityForResult(intent, if (call.method == "save") SAVE else OPEN)
                } catch (e: Exception) {
                    fileResult = null
                    result.error("fil", e.message, null)
                }
            }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != SAVE && requestCode != OPEN) {
            @Suppress("DEPRECATION")
            return super.onActivityResult(requestCode, resultCode, data)
        }
        val result = fileResult ?: return
        val text = textToSave
        fileResult = null
        textToSave = null
        val uri = data?.data
        if (resultCode != RESULT_OK || uri == null) {
            return result.success(if (requestCode == SAVE) false else null)
        }
        // Filen kan ligge i en skytjeneste, så ikke les den på hovedtråden
        Thread {
            val answer = runCatching {
                if (requestCode == SAVE) write(uri, text ?: "") else read(uri)
            }
            runOnUiThread {
                answer.fold(
                    { result.success(it) },
                    { result.error("fil", it.message, null) })
            }
        }.start()
    }

    private fun write(uri: Uri, text: String): Boolean {
        val out = contentResolver.openOutputStream(uri, "wt") ?: error("Ingen tilgang")
        out.use { it.write(text.toByteArray()) }
        return true
    }

    private fun read(uri: Uri): String {
        val input = contentResolver.openInputStream(uri) ?: error("Ingen tilgang")
        val bytes = input.use { stream ->
            val buffer = java.io.ByteArrayOutputStream()
            val chunk = ByteArray(64 * 1024)
            while (true) {
                val n = stream.read(chunk)
                if (n < 0) break
                buffer.write(chunk, 0, n)
                if (buffer.size() > MAX_BYTES) error("Filen er for stor")
            }
            buffer.toByteArray()
        }
        return String(bytes, Charsets.UTF_8)
    }

    override fun onDestroy() {
        releaseWakeLock()
        super.onDestroy()
    }

    private fun releaseWakeLock() {
        if (wakeLock.isHeld) wakeLock.release()
    }

    private companion object {
        const val SAVE = 7001
        const val OPEN = 7002
        const val MAX_BYTES = 10 * 1024 * 1024
    }
}
