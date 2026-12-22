package com.jaiswal.jarx

import android.content.ActivityNotFoundException
import android.content.Intent
import android.media.audiofx.AudioEffect
import android.media.audiofx.Visualizer
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

// The launcher screen. AudioServiceActivity shares audio_service's Flutter
// engine, so the UI and background playback stay one app.
class MainActivity : AudioServiceActivity() {
    private companion object { const val LISTEN_REQUEST = 7301 }
    private var visualizer: Visualizer? = null
    private var appChannel: MethodChannel? = null
    private var linkTaken = false
    // MOM edition voice search: the open speech request and recording.
    private var listenResult: MethodChannel.Result? = null
    private var recorder: android.media.MediaRecorder? = null
    private var recordFile: java.io.File? = null

    /** A Jam link (https://…/j/CODE or jarx://jam/CODE) or a song gift's
     *  (https://…/g/ID or jarx://gift/ID), or null. */
    private fun jamLinkOf(intent: Intent?): String? {
        val link = intent?.data?.toString() ?: return null
        return if ("/j/" in link || link.startsWith("jarx://jam/") ||
            "/g/" in link || link.startsWith("jarx://gift/")) link else null
    }

    // A Jam link opened while JARX is already running.
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        jamLinkOf(intent)?.let { appChannel?.invokeMethod("link", it) }
    }

    // Offers JARX's audio session to equalizer apps, takes it back, or opens
    // the installed equalizer's panel. PlayerEngine decides when.
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Restarts the app process: the only way to reopen a database left
        // locked by an earlier engine in this process (see AppRestart in Dart).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "jarx/app")
            .also { appChannel = it }
            .setMethodCallHandler { call, result ->
                // Jam: the link JARX was opened with (once), and Google's
                // code scanner for a friend's Jam code.
                if (call.method == "takeLink") {
                    val link = if (linkTaken) null else jamLinkOf(intent)
                    linkTaken = true
                    return@setMethodCallHandler result.success(link)
                }
                if (call.method == "scanQr") {
                    com.google.mlkit.vision.codescanner.GmsBarcodeScanning.getClient(this)
                        .startScan()
                        .addOnSuccessListener { result.success(it.rawValue) }
                        .addOnCanceledListener { result.success(null) }
                        .addOnFailureListener { result.error("scan", it.message, null) }
                    return@setMethodCallHandler
                }
                // In-app updater: hand a downloaded JARX APK to Android's
                // installer (Android asks the user to allow it once).
                if (call.method == "installApk") {
                    val file = java.io.File(call.argument<String>("path")!!)
                    val uri = androidx.core.content.FileProvider.getUriForFile(
                        this, "$packageName.apkprovider", file)
                    startActivity(Intent(Intent.ACTION_VIEW)
                        .setDataAndType(uri, "application/vnd.android.package-archive")
                        .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK))
                    return@setMethodCallHandler result.success(true)
                }
                // Video mode: the screen stays on while a music video plays.
                if (call.method == "keepScreenOn") {
                    val flag = android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
                    if (call.argument<Boolean>("on") == true) window.addFlags(flag)
                    else window.clearFlags(flag)
                    return@setMethodCallHandler result.success(null)
                }
                // Birthday wish at 00:00 (BirthdayAlarm); month 0 cancels it.
                if (call.method == "birthday") {
                    BirthdayAlarm.set(applicationContext, call.argument<Int>("month") ?: 0,
                        call.argument<Int>("day") ?: 0, call.argument<String>("title") ?: "",
                        call.argument<String>("text") ?: "")
                    return@setMethodCallHandler result.success(null)
                }
                if (call.method == "birthdayTest") {
                    BirthdayAlarm.test(applicationContext, call.argument<Int>("seconds") ?: 60)
                    return@setMethodCallHandler result.success(null)
                }
                // Player's device bar: where the sound goes now.
                if (call.method == "audioOutput") return@setMethodCallHandler result.success(audioOutput())
                // Voice search (MOM edition): the phone's own speech
                // recognizer; its words come back, or null.
                if (call.method == "listen") {
                    listenResult?.success(null)
                    listenResult = result
                    val i = Intent(android.speech.RecognizerIntent.ACTION_RECOGNIZE_SPEECH)
                        .putExtra(android.speech.RecognizerIntent.EXTRA_LANGUAGE_MODEL,
                            android.speech.RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
                        .putExtra(android.speech.RecognizerIntent.EXTRA_LANGUAGE,
                            call.argument<String>("lang") ?: "hi-IN")
                        .putExtra(android.speech.RecognizerIntent.EXTRA_PROMPT,
                            call.argument<String>("prompt") ?: "")
                    try {
                        startActivityForResult(i, LISTEN_REQUEST)
                    } catch (e: ActivityNotFoundException) {
                        listenResult = null
                        result.success(null)
                    }
                    return@setMethodCallHandler
                }
                // Voice search fallback: record the microphone (AAC) until
                // recordStop, which returns the file's path.
                if (call.method == "recordStart") {
                    stopRecorder()
                    val f = java.io.File(cacheDir, "voice_search.m4a")
                    try {
                        @Suppress("DEPRECATION")
                        recorder = android.media.MediaRecorder().apply {
                            setAudioSource(android.media.MediaRecorder.AudioSource.MIC)
                            setOutputFormat(android.media.MediaRecorder.OutputFormat.MPEG_4)
                            setAudioEncoder(android.media.MediaRecorder.AudioEncoder.AAC)
                            setAudioSamplingRate(16000)
                            setAudioEncodingBitRate(32000)
                            setOutputFile(f.absolutePath)
                            prepare()
                            start()
                        }
                        recordFile = f
                        return@setMethodCallHandler result.success(true)
                    } catch (e: Exception) {
                        stopRecorder()
                        return@setMethodCallHandler result.success(false)
                    }
                }
                if (call.method == "recordStop") {
                    val f = recordFile
                    val ok = stopRecorder()
                    return@setMethodCallHandler result.success(if (ok && f != null) f.absolutePath else null)
                }
                // The phone's media volume in percent (remote control).
                if (call.method == "getVolume" || call.method == "setVolume") {
                    val am = getSystemService(AUDIO_SERVICE) as android.media.AudioManager
                    val stream = android.media.AudioManager.STREAM_MUSIC
                    val max = am.getStreamMaxVolume(stream).coerceAtLeast(1)
                    if (call.method == "setVolume") {
                        val pct = (call.argument<Int>("percent") ?: 0).coerceIn(0, 100)
                        try {
                            am.setStreamVolume(stream, Math.round(pct * max / 100f), 0)
                        } catch (_: SecurityException) { /* Do Not Disturb blocks it */ }
                    }
                    return@setMethodCallHandler result.success(Math.round(am.getStreamVolume(stream) * 100f / max))
                }
                if (call.method != "restart") return@setMethodCallHandler result.notImplemented()
                result.success(null)
                packageManager.getLaunchIntentForPackage(packageName)?.let {
                    startActivity(it.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK))
                }
                android.os.Process.killProcess(android.os.Process.myPid())
            }
        // Download progress notification (DownloadNotifications).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "jarx/downloads")
            .setMethodCallHandler { call, result ->
                val ctx = applicationContext
                when (call.method) {
                    "show" -> {
                        DownloadNotifications.show(
                            ctx,
                            call.argument<Int>("id") ?: 0,
                            call.argument<String>("title") ?: "",
                            call.argument<String>("text") ?: "",
                            call.argument<String>("sub"),
                            call.argument<Int>("progress") ?: 0,
                            call.argument<Int>("max") ?: 0,
                            call.argument<Boolean>("ongoing") ?: true,
                            call.argument<Boolean>("done") ?: false,
                            call.argument<String>("cover"),
                            (call.argument<Int>("timeoutMs") ?: 0).toLong(),
                        )
                        result.success(null)
                    }
                    "cancel" -> {
                        DownloadNotifications.cancel(ctx, call.argument<Int>("id") ?: 0)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        // Encrypted downloads (DownloadCrypto). Runs off the main thread;
        // uses the application context so it outlives this activity.
        val app = applicationContext
        val main = android.os.Handler(android.os.Looper.getMainLooper())
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "jarx/crypto")
            .setMethodCallHandler { call, result ->
                val src = call.argument<String>("src")!!
                val dst = call.argument<String>("dst")!!
                Thread {
                    try {
                        when (call.method) {
                            "encrypt" -> DownloadCrypto.encrypt(app, src, dst)
                            "decrypt" -> DownloadCrypto.decrypt(app, src, dst)
                            else -> throw IllegalArgumentException(call.method)
                        }
                        main.post { result.success(null) }
                    } catch (e: Exception) {
                        main.post { result.error("crypto", e.message, null) }
                    }
                }.start()
            }
        // Live visualizer: waveform of JARX's own audio session, ~20 per
        // second. The argument is the session id. Needs RECORD_AUDIO.
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, "jarx/visualizer")
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(args: Any?, events: EventChannel.EventSink) {
                    releaseVisualizer()
                    try {
                        val v = Visualizer(args as Int)
                        v.captureSize = Visualizer.getCaptureSizeRange()[1].coerceAtMost(512)
                        v.setDataCaptureListener(object : Visualizer.OnDataCaptureListener {
                            override fun onWaveFormDataCapture(vis: Visualizer, wave: ByteArray, rate: Int) {
                                events.success(mapOf("wave" to wave))
                            }
                            override fun onFftDataCapture(vis: Visualizer, fft: ByteArray, rate: Int) {}
                        }, Visualizer.getMaxCaptureRate(), true, false)
                        v.enabled = true
                        visualizer = v
                    } catch (e: Exception) {
                        events.error("visualizer", e.message, null)
                    }
                }

                override fun onCancel(args: Any?) = releaseVisualizer()
            })
        // Christmas: a shake of the phone (more snow). Listens to the
        // accelerometer only while Dart listens (snow on screen, app open).
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, "jarx/shake")
            .setStreamHandler(object : EventChannel.StreamHandler {
                private var listener: android.hardware.SensorEventListener? = null
                private val sm get() = getSystemService(SENSOR_SERVICE) as android.hardware.SensorManager

                override fun onListen(args: Any?, events: EventChannel.EventSink) {
                    val sensor = sm.getDefaultSensor(android.hardware.Sensor.TYPE_ACCELEROMETER) ?: return
                    var last = 0L
                    listener = object : android.hardware.SensorEventListener {
                        override fun onSensorChanged(e: android.hardware.SensorEvent) {
                            val (x, y, z) = Triple(e.values[0], e.values[1], e.values[2])
                            val g = Math.sqrt((x * x + y * y + z * z).toDouble()) / 9.81
                            val now = System.currentTimeMillis()
                            if (g > 2.3 && now - last > 700) {
                                last = now
                                events.success(g)
                            }
                        }
                        override fun onAccuracyChanged(s: android.hardware.Sensor?, a: Int) {}
                    }
                    sm.registerListener(listener, sensor, android.hardware.SensorManager.SENSOR_DELAY_GAME)
                }

                override fun onCancel(args: Any?) {
                    listener?.let { sm.unregisterListener(it) }
                    listener = null
                }
            })
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "jarx/audio_effects")
            .setMethodCallHandler { call, result ->
                val session = call.arguments as Int
                fun intent(action: String) = Intent(action)
                    .putExtra(AudioEffect.EXTRA_AUDIO_SESSION, session)
                    .putExtra(AudioEffect.EXTRA_PACKAGE_NAME, packageName)
                    .putExtra(AudioEffect.EXTRA_CONTENT_TYPE, AudioEffect.CONTENT_TYPE_MUSIC)
                when (call.method) {
                    "open" -> {
                        broadcast(intent(AudioEffect.ACTION_OPEN_AUDIO_EFFECT_CONTROL_SESSION))
                        result.success(null)
                    }
                    "close" -> {
                        broadcast(intent(AudioEffect.ACTION_CLOSE_AUDIO_EFFECT_CONTROL_SESSION))
                        result.success(null)
                    }
                    "panel" -> try {
                        startActivityForResult(
                            intent(AudioEffect.ACTION_DISPLAY_AUDIO_EFFECT_CONTROL_PANEL), 0)
                        result.success(true)
                    } catch (e: ActivityNotFoundException) {
                        result.success(false)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    /** The phone's name and the output music plays on: Bluetooth or USB
     *  (its name), wired headphones, or the phone itself. */
    private fun audioOutput(): Map<String, String> {
        val phone = android.provider.Settings.Global.getString(contentResolver, "device_name")
            ?.takeIf { it.isNotBlank() }
            ?: "${android.os.Build.MANUFACTURER.replaceFirstChar { it.uppercase() }} ${android.os.Build.MODEL}"
        val am = getSystemService(AUDIO_SERVICE) as android.media.AudioManager
        val outs = am.getDevices(android.media.AudioManager.GET_DEVICES_OUTPUTS)
        fun find(vararg types: Int) = outs.firstOrNull { it.type in types }
        val bt = find(android.media.AudioDeviceInfo.TYPE_BLUETOOTH_A2DP, 26 /* BLE headset */, 27 /* BLE speaker */)
        if (bt != null) return mapOf("kind" to "bluetooth", "name" to bt.productName.toString(), "phone" to phone)
        val wired = find(android.media.AudioDeviceInfo.TYPE_WIRED_HEADPHONES, android.media.AudioDeviceInfo.TYPE_WIRED_HEADSET)
        if (wired != null) return mapOf("kind" to "wired", "name" to "Wired headphones", "phone" to phone)
        val usb = find(android.media.AudioDeviceInfo.TYPE_USB_HEADSET, android.media.AudioDeviceInfo.TYPE_USB_DEVICE)
        if (usb != null) return mapOf("kind" to "usb", "name" to usb.productName.toString(), "phone" to phone)
        return mapOf("kind" to "phone", "name" to phone, "phone" to phone)
    }


    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != LISTEN_REQUEST) return
        val words = data?.getStringArrayListExtra(android.speech.RecognizerIntent.EXTRA_RESULTS)
            ?.firstOrNull()?.takeIf { it.isNotBlank() }
        // "cancelled" when she closed it, else her words or null.
        listenResult?.success(if (resultCode == RESULT_CANCELED && words == null) "\u0000cancelled" else words)
        listenResult = null
    }

    /** Stops the voice-search recording; true when it saved something. */
    private fun stopRecorder(): Boolean {
        val r = recorder ?: return false
        recorder = null
        return try {
            r.stop(); true
        } catch (e: Exception) {
            false
        } finally {
            r.release()
        }
    }

    private fun releaseVisualizer() {
        visualizer?.release()
        visualizer = null
    }

    override fun onDestroy() {
        releaseVisualizer()
        stopRecorder()
        super.onDestroy()
    }

    private fun broadcast(intent: Intent) {
        sendBroadcast(intent)
        // Android 8+ does not deliver implicit broadcasts to receivers declared
        // in a manifest, which is how equalizer apps listen, so send it to each
        // of them directly as well (they are listed in <queries>).
        for (r in packageManager.queryBroadcastReceivers(intent, 0)) {
            sendBroadcast(Intent(intent).setClassName(r.activityInfo.packageName, r.activityInfo.name))
        }
    }
}
