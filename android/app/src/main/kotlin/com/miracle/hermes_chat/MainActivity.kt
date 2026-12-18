package com.miracle.hermes_chat

import android.Manifest
import android.app.Activity
import android.app.ActivityManager
import android.content.Context
import android.content.ClipData
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import android.provider.MediaStore
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import android.speech.tts.TextToSpeech
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import androidx.work.Configuration
import androidx.work.Constraints
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.NetworkType
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import java.io.File
import java.util.Locale
import java.util.concurrent.TimeUnit
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        // 原生主题跟随 App 暗色开关，网页的 prefers-color-scheme 才对得上。
        try {
            val dark = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
                .getBoolean("flutter.dark_mode", false)
            setTheme(if (dark) com.miracle.hermeschat.R.style.DarkNormalTheme else com.miracle.hermeschat.R.style.NormalTheme)
        } catch (_: Exception) {}
        super.onCreate(savedInstanceState)
        savedInstanceState?.getString("camera_file")?.let { cameraFile = File(it) }
        // 最近任务里显示「神」，不显示旧名 Hermes。
        try {
            @Suppress("DEPRECATION")
            setTaskDescription(ActivityManager.TaskDescription("神"))
        } catch (_: Exception) {}
    }

    private var tts: TextToSpeech? = null
    private var ttsReady = false
    private var speech: SpeechRecognizer? = null
    private var speechSink: EventChannel.EventSink? = null
    private var pendingSpeechStart = false
    private var cameraResult: MethodChannel.Result? = null
    private var cameraFile: File? = null

    companion object {
        private const val REQ_RECORD = 4101
        private const val REQ_NOTIFY = 4102
        private const val REQ_CAMERA = 4103
        private const val REQ_CAMERA_PERM = 4104
    }

    override fun onResume() {
        super.onResume()
        JobWatchService.appForeground = true
        capturePortalIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        capturePortalIntent(intent)
    }

    // 点网页通知进来：记下要回的探索标签，Dart 恢复前台时取走并切换。
    private fun capturePortalIntent(intent: Intent?) {
        try {
            val tid = intent?.getStringExtra("portal_tid") ?: return
            if (tid.isNotEmpty()) {
                getSharedPreferences("hermes_notify", Context.MODE_PRIVATE).edit()
                    .putString("pending_portal_tid", tid).apply()
            }
        } catch (_: Exception) {}
    }

    override fun onPause() {
        JobWatchService.appForeground = false
        super.onPause()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        GeckoPortal.activity = this
        GeckoPortal.register(
            flutterEngine.dartExecutor.binaryMessenger,
            flutterEngine.platformViewsController.registry
        )
        try {
            tts = TextToSpeech(this) { status ->
            ttsReady = status == TextToSpeech.SUCCESS
            if (ttsReady) {
                val result = tts?.setLanguage(Locale.CHINESE)
                if (result == TextToSpeech.LANG_MISSING_DATA ||
                    result == TextToSpeech.LANG_NOT_SUPPORTED
                ) {
                    tts?.setLanguage(Locale.getDefault())
                }
            }
            }
        } catch (_: Exception) {
            tts = null
            ttsReady = false
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "hermes/tts")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "speak" -> {
                        val text = call.argument<String>("text") ?: ""
                        try {
                            tts?.setSpeechRate((call.argument<Double>("rate") ?: 1.0).toFloat())
                            tts?.setPitch((call.argument<Double>("pitch") ?: 1.0).toFloat())
                            tts?.setLanguage(
                                if (call.argument<String>("lang") == "en") Locale.ENGLISH
                                else Locale.CHINESE
                            )
                        } catch (_: Exception) {}
                        if (!ttsReady || text.isEmpty()) {
                            result.success(false)
                        } else {
                            tts?.stop()
                            val code = tts?.speak(
                                text, TextToSpeech.QUEUE_FLUSH, null, "hermes-tts"
                            )
                            result.success(code == TextToSpeech.SUCCESS)
                        }
                    }
                    "stop" -> { tts?.stop(); result.success(true) }
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "hermes/files")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "installApk" -> result.success(installApk(call.argument<String>("path") ?: ""))
                    "takePhoto" -> takePhoto(result)
                    else -> result.notImplemented()
                }
            }
        // --- Real speech recognition (native SpeechRecognizer) ---
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, "hermes/speech_events")
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    speechSink = events
                }
                override fun onCancel(arguments: Any?) { speechSink = null }
            })
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "hermes/speech")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "available" -> result.success(try { SpeechRecognizer.isRecognitionAvailable(this) } catch (_: Exception) { false })
                    "start" -> { try { startSpeech() } catch (e: Exception) { emitSpeech("error", "启动语音识别失败：${e.message}") }; result.success(true) }
                    "stop" -> { try { speech?.stopListening() } catch (_: Exception) {}; result.success(true) }
                    "cancel" -> { try { speech?.cancel() } catch (_: Exception) {}; result.success(true) }
                    else -> result.notImplemented()
                }
            }
        // --- Notifications + background polling setup ---
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "hermes/notify")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "setup" -> {
                        // Non-critical background setup: any failure here
                        // must never take the app down.
                        try {
                            val base = call.argument<String>("base") ?: ""
                            val user = call.argument<String>("user") ?: ""
                            val pass = call.argument<String>("pass") ?: ""
                            getSharedPreferences("hermes_notify", Context.MODE_PRIVATE).edit()
                                .putString("base", base).putString("user", user)
                                .putString("pass", pass).apply()
                            try { HermesNotify.ensureChannel(this) } catch (_: Exception) {}
                            try {
                                if (Build.VERSION.SDK_INT >= 33 &&
                                    ContextCompat.checkSelfPermission(
                                        this, Manifest.permission.POST_NOTIFICATIONS
                                    ) != PackageManager.PERMISSION_GRANTED
                                ) {
                                    ActivityCompat.requestPermissions(
                                        this, arrayOf(Manifest.permission.POST_NOTIFICATIONS), REQ_NOTIFY
                                    )
                                }
                            } catch (_: Exception) {}
                            try {
                                // Manual init (auto-init disabled in manifest).
                                try {
                                    WorkManager.initialize(
                                        applicationContext,
                                        Configuration.Builder().build()
                                    )
                                } catch (_: IllegalStateException) {
                                    // Already initialized.
                                }
                                val request = PeriodicWorkRequestBuilder<NotifyWorker>(15, TimeUnit.MINUTES)
                                    .setConstraints(
                                        Constraints.Builder()
                                            .setRequiredNetworkType(NetworkType.CONNECTED).build()
                                    ).build()
                                WorkManager.getInstance(this).enqueueUniquePeriodicWork(
                                    "hermes_notify_poll", ExistingPeriodicWorkPolicy.UPDATE, request
                                )
                            } catch (_: Exception) {}
                        } catch (_: Exception) {}
                        result.success(true)
                    }
                    "startJobWatch" -> {
                        JobWatchService.start(
                            this,
                            call.argument<String>("base") ?: "",
                            call.argument<String>("user") ?: "",
                            call.argument<String>("pass") ?: "",
                            call.argument<String>("jobId") ?: ""
                        )
                        result.success(true)
                    }
                    "stopJobWatch" -> {
                        JobWatchService.stop(this)
                        result.success(true)
                    }
                    "show" -> {
                        try { HermesNotify.show(
                            this,
                            (call.argument<Int>("id") ?: 1),
                            call.argument<String>("title") ?: "Hermes",
                            call.argument<String>("body") ?: "",
                            call.argument<String>("portalTid")
                        ) } catch (_: Exception) {}
                        result.success(true)
                    }
                    "takePendingPortal" -> {
                        val prefs = getSharedPreferences("hermes_notify", Context.MODE_PRIVATE)
                        val tid = prefs.getString("pending_portal_tid", "") ?: ""
                        prefs.edit().remove("pending_portal_tid").apply()
                        result.success(tid)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun emitSpeech(type: String, text: String) {
        runOnUiThread {
            speechSink?.success(mapOf("type" to type, "text" to text))
        }
    }

    private fun startSpeech() {
        if (ContextCompat.checkSelfPermission(this, Manifest.permission.RECORD_AUDIO)
            != PackageManager.PERMISSION_GRANTED
        ) {
            pendingSpeechStart = true
            ActivityCompat.requestPermissions(
                this, arrayOf(Manifest.permission.RECORD_AUDIO), REQ_RECORD
            )
            emitSpeech("waiting_permission", "")
            return
        }
        if (!SpeechRecognizer.isRecognitionAvailable(this)) {
            emitSpeech("error", "这台手机没有可用的语音识别服务（系统未装识别引擎），无法语音输入。")
            return
        }
        if (speech == null) {
            speech = SpeechRecognizer.createSpeechRecognizer(this)
            speech?.setRecognitionListener(object : RecognitionListener {
                override fun onReadyForSpeech(params: Bundle?) = emitSpeech("ready", "")
                override fun onBeginningOfSpeech() = emitSpeech("speaking", "")
                override fun onRmsChanged(rmsdB: Float) {}
                override fun onBufferReceived(buffer: ByteArray?) {}
                override fun onEndOfSpeech() = emitSpeech("processing", "")
                override fun onError(error: Int) {
                    val msg = when (error) {
                        SpeechRecognizer.ERROR_NO_MATCH -> "没听清，再试一次。"
                        SpeechRecognizer.ERROR_SPEECH_TIMEOUT -> "没听到声音。"
                        SpeechRecognizer.ERROR_INSUFFICIENT_PERMISSIONS -> "没有录音权限，请在系统设置里允许 Hermes 使用麦克风。"
                        SpeechRecognizer.ERROR_NETWORK, SpeechRecognizer.ERROR_NETWORK_TIMEOUT ->
                            "语音识别需要网络，当前网络连不上识别服务。"
                        SpeechRecognizer.ERROR_RECOGNIZER_BUSY -> "识别服务忙，稍后再试。"
                        else -> "语音识别失败（错误码 $error）。"
                    }
                    emitSpeech("error", msg)
                }
                override fun onResults(results: Bundle?) {
                    val list = results?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)
                    emitSpeech("final", list?.firstOrNull() ?: "")
                }
                override fun onPartialResults(partialResults: Bundle?) {
                    val list = partialResults?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)
                    val text = list?.firstOrNull() ?: ""
                    if (text.isNotEmpty()) emitSpeech("partial", text)
                }
                override fun onEvent(eventType: Int, params: Bundle?) {}
            })
        }
        val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
            putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
            putExtra(RecognizerIntent.EXTRA_LANGUAGE, "zh-CN")
            putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)
            putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 1)
        }
        try {
            speech?.cancel()
            speech?.startListening(intent)
        } catch (e: Exception) {
            emitSpeech("error", "启动语音识别失败：${e.message}")
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int, permissions: Array<out String>, grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == GeckoPortal.REQ_PERM) {
            GeckoPortal.onPermResult(grantResults)
            return
        }
        if (requestCode == REQ_CAMERA_PERM) {
            val granted = grantResults.isNotEmpty() &&
                grantResults[0] == PackageManager.PERMISSION_GRANTED
            if (granted) {
                launchCamera()
            } else {
                finishCamera(error = "没有相机权限，请在系统设置里允许「神」使用相机。")
            }
            return
        }
        if (requestCode == REQ_RECORD) {
            val granted = grantResults.isNotEmpty() &&
                grantResults[0] == PackageManager.PERMISSION_GRANTED
            if (granted && pendingSpeechStart) {
                pendingSpeechStart = false
                startSpeech()
            } else if (!granted) {
                pendingSpeechStart = false
                emitSpeech("error", "没有录音权限，无法语音输入。可在系统设置里允许 Hermes 使用麦克风。")
            }
        }
    }

    // Camera: the manifest declares CAMERA (web pages need it), so the
    // runtime permission must be granted before ACTION_IMAGE_CAPTURE or
    // some OEM cameras kill the caller with a SecurityException. Also
    // grant the output Uri explicitly to every resolved camera package:
    // intent flags alone are not honoured for EXTRA_OUTPUT everywhere
    // (Meizu included), which crashed on tap. Every path replies once.
    private fun finishCamera(path: String? = null, error: String? = null) {
        val r = cameraResult
        cameraResult = null
        cameraFile = null
        try {
            if (error != null) r?.error("camera_failed", error, null)
            else r?.success(path)
        } catch (_: Exception) {}
    }

    private fun takePhoto(result: MethodChannel.Result) {
        if (cameraResult != null) {
            try { result.error("camera_busy", "相机已打开。", null) } catch (_: Exception) {}
            return
        }
        cameraResult = result
        try {
            if (ContextCompat.checkSelfPermission(this, Manifest.permission.CAMERA)
                != PackageManager.PERMISSION_GRANTED
            ) {
                ActivityCompat.requestPermissions(
                    this, arrayOf(Manifest.permission.CAMERA), REQ_CAMERA_PERM
                )
                return
            }
            launchCamera()
        } catch (e: Throwable) {
            finishCamera(error = "打开相机失败：${e.message}")
        }
    }

    private fun launchCamera() {
        try {
            val dir = File(cacheDir, "camera").apply { mkdirs() }
            val file = File(dir, "photo-${System.currentTimeMillis()}.jpg")
            cameraFile = file
            val uri = FileProvider.getUriForFile(this, "$packageName.fileprovider", file)
            val intent = Intent(MediaStore.ACTION_IMAGE_CAPTURE).apply {
                putExtra(MediaStore.EXTRA_OUTPUT, uri)
                clipData = ClipData.newRawUri("photo", uri)
                addFlags(Intent.FLAG_GRANT_WRITE_URI_PERMISSION)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            val resolved = try {
                packageManager.queryIntentActivities(intent, PackageManager.MATCH_DEFAULT_ONLY)
            } catch (_: Exception) { emptyList() }
            if (resolved.isEmpty()) {
                finishCamera(error = "这台手机没有可用的相机应用。")
                return
            }
            for (info in resolved) {
                try {
                    grantUriPermission(
                        info.activityInfo.packageName, uri,
                        Intent.FLAG_GRANT_WRITE_URI_PERMISSION or
                            Intent.FLAG_GRANT_READ_URI_PERMISSION
                    )
                } catch (_: Exception) {}
            }
            @Suppress("DEPRECATION")
            startActivityForResult(intent, REQ_CAMERA)
        } catch (e: Throwable) {
            finishCamera(error = "打开相机失败：${e.message}")
        }
    }

    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        cameraFile?.let { outState.putString("camera_file", it.absolutePath) }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == GeckoPortal.REQ_FILE) {
            GeckoPortal.onFileResult(resultCode, data)
            return
        }
        if (requestCode == REQ_CAMERA) {
            val file = cameraFile
            if (resultCode == Activity.RESULT_OK && file != null && file.exists() && file.length() > 0) {
                finishCamera(path = file.absolutePath)
            } else {
                finishCamera()
            }
        }
    }

    private fun installApk(path: String): Boolean {
        return try {
            val source = File(path)
            if (!source.exists()) return false
            val dir = File(cacheDir, "apk").apply { mkdirs() }
            val target = File(dir, source.name)
            source.copyTo(target, overwrite = true)
            val uri = FileProvider.getUriForFile(this, "$packageName.fileprovider", target)
            val intent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(uri, "application/vnd.android.package-archive")
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(intent)
            true
        } catch (e: Exception) {
            false
        }
    }

    override fun onDestroy() {
        speech?.destroy()
        tts?.stop()
        tts?.shutdown()
        super.onDestroy()
    }
}
