package com.miracle.hermes_chat

import android.app.Activity
import android.app.AlertDialog
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Color
import android.net.Uri
import android.os.Handler
import android.os.Looper
import java.io.File
import java.io.FileOutputStream
import android.view.MotionEvent
import android.view.View
import android.view.inputmethod.InputMethodManager
import java.lang.ref.WeakReference
import android.widget.EditText
import android.widget.Toast
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import org.mozilla.geckoview.AllowOrDeny
import org.mozilla.geckoview.GeckoResult
import org.mozilla.geckoview.GeckoRuntime
import org.mozilla.geckoview.GeckoRuntimeSettings
import org.mozilla.geckoview.GeckoSession
import org.mozilla.geckoview.GeckoSessionSettings
import org.mozilla.geckoview.GeckoView
import org.mozilla.geckoview.StorageController
import org.mozilla.geckoview.WebResponse

/**
 * 入口浏览器：GeckoView（火狐内核）替代系统 WebView，避开 WebView 风控。
 * 每个标签一个 GeckoSession，共用一个 GeckoRuntime（登录态持久在 profile 里）。
 */
object GeckoPortal {
    private var runtime: GeckoRuntime? = null
    private val sessions = LinkedHashMap<String, GeckoSession>()
    // 登录弹窗（window.open）：开成独立新标签（自己的 tid/视图），保留 opener
    // 关系供 OAuth postMessage 回传；同视图切会话会闪退、同标签硬开会白屏。
    private var popupCounter = 0
    private val views = HashMap<String, WeakReference<GeckoView>>()
    private val canGoBack = HashMap<String, Boolean>()
    private var dark: Boolean? = null
    var activity: Activity? = null
    private var eventChannel: MethodChannel? = null
    @Volatile private var downloadDir: String? = null

    const val REQ_FILE = 4201
    const val REQ_PERM = 4202
    private var pendingFilePrompt: GeckoSession.PromptDelegate.FilePrompt? = null
    private var pendingFileResult: GeckoResult<GeckoSession.PromptDelegate.PromptResponse>? = null
    private var pendingPermCallback: GeckoSession.PermissionDelegate.Callback? = null

    /** 诊断日志落文件库（documents/files），闪退后用户可在文件库看到并回传。 */
    fun logEvent(context: Context, msg: String) {
        try {
            val dir = File(downloadDir ?: File(context.filesDir, "app_flutter/files").absolutePath)
            if (!dir.exists()) dir.mkdirs()
            File(dir, "gecko-debug.log").appendText(
                "${java.text.SimpleDateFormat("MM-dd HH:mm:ss", java.util.Locale.US).format(java.util.Date())} $msg\n"
            )
        } catch (_: Throwable) {}
    }

    private var crashHandlerInstalled = false
    private fun installCrashHandler(context: Context) {
        if (crashHandlerInstalled) return
        crashHandlerInstalled = true
        val prev = Thread.getDefaultUncaughtExceptionHandler()
        Thread.setDefaultUncaughtExceptionHandler { thread, e ->
            try {
                val dir = File(downloadDir ?: File(context.filesDir, "app_flutter/files").absolutePath)
                if (!dir.exists()) dir.mkdirs()
                val name = "crash-" + java.text.SimpleDateFormat(
                    "yyyyMMdd-HHmmss", java.util.Locale.US
                ).format(java.util.Date()) + ".log"
                File(dir, name).writeText(
                    "thread=${thread.name}\n" +
                        android.util.Log.getStackTraceString(e)
                )
            } catch (_: Throwable) {}
            prev?.uncaughtException(thread, e)
        }
    }

    fun register(messenger: BinaryMessenger, registry: io.flutter.plugin.platform.PlatformViewRegistry) {
        activity?.applicationContext?.let { installCrashHandler(it) }
        eventChannel = MethodChannel(messenger, "hermes/gecko_events")
        registry.registerViewFactory("hermes/gecko", GeckoViewFactory(messenger))
        MethodChannel(messenger, "hermes/gecko").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "focus" -> {
                        // 网页输入框弹键盘的前提：GeckoView 必须持有窗口焦点。
                        val tid = call.argument<String>("tid") ?: ""
                        sessions[tid]?.let { if (it.isOpen) it.setActive(true) }
                        val v = views[tid]?.get()
                        v?.post { v.requestFocus() }
                        result.success(v != null)
                    }
                    "activeTab" -> {
                        // 流畅度：只有当前标签 active+focused，其余暂停降耗。
                        val tid = call.argument<String>("tid") ?: ""
                        // 发热优化：非当前标签彻底暂停（setActive(false) 停
                        // 定时器/媒体解码/渲染，视频切走即停），弹窗同理。
                        sessions.forEach { (id, session) ->
                            try {
                                if (session.isOpen) {
                                    // 保持 active：后台标签的 JS/网络/标题
                                    // 变化要继续跑，网页新消息才能转系统
                                    // 通知；只取消焦点并暂停媒体降耗。
                                    session.setActive(true)
                                    session.setFocused(id == tid)
                                    if (id != tid) pauseMedia(session)
                                }
                            } catch (_: Exception) {}
                        }
                        result.success(true)
                    }
                    "suspendAll" -> {
                        // 切出探索页/退后台：取消焦点+暂停媒体，但保持
                        // active 让标题变化/通知拦截继续工作（系统通知
                        // 需求优先于彻底暂停；媒体暂停是主要降耗手段）。
                        sessions.values.forEach { s ->
                            try {
                                if (s.isOpen) {
                                    s.setActive(true); s.setFocused(false)
                                    pauseMedia(s)
                                }
                            } catch (_: Exception) {}
                        }
                        result.success(true)
                    }
                    "load" -> {
                        val tid = call.argument<String>("tid") ?: ""
                        val url = call.argument<String>("url") ?: ""
                        sessions[tid]?.let { if (it.isOpen) it.loadUri(url) }
                        result.success(true)
                    }
                    "goBack" -> {
                        val tid = call.argument<String>("tid") ?: ""
                        val handled = canGoBack[tid] == true
                        if (handled) sessions[tid]?.let { if (it.isOpen) it.goBack() }
                        result.success(handled)
                    }
                    "reload" -> {
                        val tid = call.argument<String>("tid") ?: ""
                        sessions[tid]?.let { if (it.isOpen) it.reload() }
                        result.success(true)
                    }
                    "close" -> {
                        val tid = call.argument<String>("tid") ?: ""
                        try { views[tid]?.get()?.releaseSession() } catch (_: Throwable) {}
                        try { sessions.remove(tid)?.close() } catch (_: Throwable) {}
                        canGoBack.remove(tid)
                        views.remove(tid)
                        result.success(true)
                    }
                    "setDownloadDir" -> {
                        downloadDir = call.argument<String>("path")
                        result.success(true)
                    }
                    "setDark" -> {
                        setDark(
                            call.argument<Boolean>("dark") ?: false,
                            call.argument<Boolean>("force") ?: false
                        )
                        result.success(true)
                    }
                    "clearCache" -> {
                        // 只清网络/图片缓存，保留 Cookie 与站点存储，登录不掉。
                        val rt = runtime
                        if (rt == null) {
                            result.success(true)
                        } else {
                            val r = rt.storageController
                                .clearData(StorageController.ClearFlags.ALL_CACHES)
                            r.accept { result.success(true) }
                            r.exceptionally<Void> { result.success(false); null }
                        }
                    }
                    "clearLogin" -> {
                        val rt = runtime
                        if (rt == null) {
                            result.success(true)
                        } else {
                            val flags = StorageController.ClearFlags.COOKIES or
                                StorageController.ClearFlags.DOM_STORAGES or
                                StorageController.ClearFlags.AUTH_SESSIONS
                            val r = rt.storageController.clearData(flags)
                            r.accept {
                                sessions.values.forEach { try { if (it.isOpen) it.reload() } catch (_: Exception) {} }
                                result.success(true)
                            }
                            r.exceptionally<Void> { result.success(false); null }
                        }
                    }
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.error("gecko", e.message, null)
            }
        }
    }

    private fun ensureRuntime(context: Context, darkMode: Boolean): GeckoRuntime {
        runtime?.let {
            if (dark != darkMode) setDark(darkMode)
            return it
        }
        val settings = GeckoRuntimeSettings.Builder()
            .javaScriptEnabled(true)
            .preferredColorScheme(
                if (darkMode) GeckoRuntimeSettings.COLOR_SCHEME_DARK
                else GeckoRuntimeSettings.COLOR_SCHEME_LIGHT
            )
            .build()
        dark = darkMode
        val rt = GeckoRuntime.create(context.applicationContext, settings)
        runtime = rt
        return rt
    }

    private fun setDark(darkMode: Boolean, force: Boolean = false) {
        val changed = dark != darkMode
        dark = darkMode
        views.values.forEach {
            try {
                it.get()?.setBackgroundColor(if (darkMode) Color.rgb(17, 17, 17) else Color.WHITE)
            } catch (_: Exception) {}
        }
        val rt = runtime ?: return
        // 每次都重申，不能因本地 dark 标记相同就跳过：runtime 可能先于
        // Flutter 读到持久化开关而以浅色创建，标记与内核实际状态会脱节。
        rt.settings.setPreferredColorScheme(
            if (darkMode) GeckoRuntimeSettings.COLOR_SCHEME_DARK
            else GeckoRuntimeSettings.COLOR_SCHEME_LIGHT
        )
        if (!changed && !force) return
        // 先让支持 prefers-color-scheme 的站点走原生深色；刷新后仍是
        // 白底的站点（自带浅色主题，如 Antigravity）在 onPageStop
        // 再注入强制深色兜底。切回浅色刷新即移除兜底。
        sessions.values.forEach { session ->
            try {
                if (session.isOpen) {
                    if (!darkMode) removeForceDark(session)
                    session.reload()
                }
            } catch (_: Exception) {}
        }
    }

    private fun runScript(session: GeckoSession, script: String) {
        try {
            if (session.isOpen) session.loadUri("javascript:" + Uri.encode(script))
        } catch (_: Exception) {}
    }

    /**
     * 网页 Notification API 拦截：站点调 new Notification(...) 时，
     * 把通知标题写进 document.title 并加 🔔 前缀，标题变化事件回
     * Dart 后转成手机系统通知。requestPermission 直接报 granted，
     * 让站点愿意走通知路径。原 Notification 保留引用不破坏页面。
     */
    private fun injectNotifyHook(session: GeckoSession) {
        runScript(
            session,
            "(function(){try{" +
                "if(window.__hermesNotifyHook)return;" +
                "window.__hermesNotifyHook=true;" +
                "var Orig=window.Notification;" +
                "function Hook(title,opts){" +
                "try{var b=(opts&&opts.body)?(' '+opts.body):'';" +
                "document.title='\uD83D\uDD14 '+title+b;}catch(e){}" +
                "try{return Orig?new Orig(title,opts):{close:function(){}};}" +
                "catch(e){return{close:function(){}};}}" +
                "Hook.permission='granted';" +
                "Hook.requestPermission=function(cb){" +
                "if(cb)try{cb('granted');}catch(e){}" +
                "return Promise.resolve('granted');};" +
                "try{window.Notification=Hook;}catch(e){}" +
                "}catch(e){}})();"
        )
    }

    private fun pauseMedia(session: GeckoSession) {
        runScript(
            session,
            "(function(){try{document.querySelectorAll('video,audio')" +
                ".forEach(function(m){try{m.pause();}catch(e){}});" +
                "}catch(e){}})();"
        )
    }

    private fun removeForceDark(session: GeckoSession) {
        runScript(
            session,
            "(function(){try{if(window.__hermesDarkObserver){" +
                "window.__hermesDarkObserver.disconnect();" +
                "delete window.__hermesDarkObserver;}" +
                "var e=document.getElementById('hermes-force-dark');" +
                "if(e)e.remove();}catch(e){}})();"
        )
    }

    /**
     * 强制深色兜底：preferredColorScheme 只是告诉站点「用户偏好深色」，
     * 站点自带浅色主题/不理会该偏好时仍是白底。这里按页面实际背景
     * 亮度判断——已是深色不动，仍浅色才整页反色（图片/视频/画布
     * 二次反色保原样），并用 MutationObserver 防 SPA 重渲染摘掉样式。
     */
    private fun applyForceDark(session: GeckoSession) {
        if (dark != true) return
        val script = """
            (function(){try{
              var id='hermes-force-dark';
              function lum(c){var m=(c||'').match(/[\d.]+/g);
                if(!m||m.length<3)return null;
                var a=m.length>3?parseFloat(m[3]):1;
                if(a<0.05)return null;
                return (0.2126*m[0]+0.7152*m[1]+0.0722*m[2])/255;}
              function apply(){
                var old=document.getElementById(id);
                var cs=getComputedStyle(document.documentElement);
                var bs=document.body?getComputedStyle(document.body):cs;
                var l=lum(bs.backgroundColor);
                if(l===null)l=lum(cs.backgroundColor);
                var alreadyDark=(l!==null&&l<0.35)||
                  document.documentElement.classList.contains('dark')||
                  (document.body&&document.body.classList.contains('dark'));
                if(alreadyDark){if(old)old.remove();return;}
                if(!old){
                  old=document.createElement('style');
                  old.id=id;
                  old.textContent='html{background:#111!important;'+
                    'filter:invert(1) hue-rotate(180deg)!important}'+
                    'img,video,canvas,iframe{'+
                    'filter:invert(1) hue-rotate(180deg)!important}';
                  (document.head||document.documentElement).appendChild(old);
                }
              }
              apply();
              if(window.__hermesDarkObserver)window.__hermesDarkObserver.disconnect();
              var obs=new MutationObserver(function(){apply();});
              obs.observe(document.documentElement,
                {attributes:true,attributeFilter:['class','style'],childList:true});
              if(document.head)obs.observe(document.head,{childList:true});
              if(document.body)obs.observe(document.body,
                {attributes:true,attributeFilter:['class','style']});
              window.__hermesDarkObserver=obs;
            }catch(e){}})();
        """.trimIndent()
        runScript(session, script)
    }

    private fun emit(method: String, tid: String, value: Any?) {
        // 下载在子线程完成，MethodChannel 必须切回主线程。
        Handler(Looper.getMainLooper()).post {
            try {
                eventChannel?.invokeMethod(method, mapOf("tid" to tid, "value" to value))
            } catch (_: Exception) {}
        }
    }

    fun sessionFor(context: Context, tid: String, url: String, darkMode: Boolean): GeckoSession {
        sessions[tid]?.let {
            if (dark != darkMode) setDark(darkMode)
            return it
        }
        val rt = ensureRuntime(context, darkMode)
        if (dark != darkMode) setDark(darkMode)
        // TikTok 移动网页版游客只能刷几条就弹登录墙；桌面模式游客可刷更多。
        val isTikTok = url.contains("tiktok.com")
        val session = GeckoSession(
            GeckoSessionSettings.Builder()
                .usePrivateMode(false)
                .allowJavascript(true)
                .userAgentMode(
                    if (isTikTok) GeckoSessionSettings.USER_AGENT_MODE_DESKTOP
                    else GeckoSessionSettings.USER_AGENT_MODE_MOBILE
                )
                .viewportMode(
                    if (isTikTok) GeckoSessionSettings.VIEWPORT_MODE_DESKTOP
                    else GeckoSessionSettings.VIEWPORT_MODE_MOBILE
                )
                .build()
        )
        attachDelegates(context, tid, session, null)
        sessions[tid] = session
        session.open(rt)
        session.setActive(true)
        if (url.isNotEmpty()) session.loadUri(url)
        return session
    }

    private fun attachDelegates(context: Context, tid: String, session: GeckoSession, parentTid: String?) {
        session.navigationDelegate = object : GeckoSession.NavigationDelegate {
            override fun onCanGoBack(session: GeckoSession, canGoBackNow: Boolean) {
                canGoBack[tid] = canGoBackNow
            }

            override fun onLocationChange(
                session: GeckoSession,
                urlNow: String?,
                perms: MutableList<GeckoSession.PermissionDelegate.ContentPermission>,
                hasUserGesture: Boolean
            ) {
                emit("url", tid, urlNow)
            }

            override fun onLoadRequest(
                session: GeckoSession,
                request: GeckoSession.NavigationDelegate.LoadRequest
            ): GeckoResult<AllowOrDeny>? {
                val uri = request.uri
                val scheme = try { Uri.parse(uri).scheme?.lowercase() } catch (_: Exception) { null }
                if (scheme == null || scheme in setOf("http", "https", "about", "data", "blob", "javascript")) {
                    return GeckoResult.fromValue(AllowOrDeny.ALLOW)
                }
                // 外部协议（intent://、tel:、market: 等）交给系统，不在内核里硬开。
                try {
                    val intent = if (scheme == "intent") {
                        Intent.parseUri(uri, Intent.URI_INTENT_SCHEME)
                    } else {
                        Intent(Intent.ACTION_VIEW, Uri.parse(uri))
                    }
                    intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    context.startActivity(intent)
                } catch (_: Exception) {}
                return GeckoResult.fromValue(AllowOrDeny.DENY)
            }

            override fun onNewSession(session: GeckoSession, uri: String): GeckoResult<GeckoSession>? {
                // 弹窗开成新标签：独立会话+独立视图，opener 关系保留，
                // OAuth 选完账号 postMessage 回传原页后 window.close，
                // Dart 收到 popupClosed 关掉该标签切回原标签。
                return try {
                    // 铁律（Mozilla Bug 1441982）：onNewSession 只能返回
                    // 新建且【未 open】的会话，内核自己负责 open 并加载 uri。
                    // 此前这里 popup.open(rt) 后再返回，内核校验 isOpen()
                    // 直接抛 IllegalArgumentException("Must use a new,
                    // unopened GeckoSession instance")，未捕获=整 App 闪退，
                    // 这就是点第三方登录必闪退的根因（同视图/新标签都一样）。
                    // 官方 geckoview_example 也是 new GeckoSession(session.settings)
                    // 不 open 直接返回。
                    val popupTid = tid + "#pop" + (++popupCounter)
                    val popup = GeckoSession(session.settings)
                    attachDelegates(context, popupTid, popup, tid)
                    sessions[popupTid] = popup
                    logEvent(context, "onNewSession opener=$tid popup=$popupTid uri=$uri")
                    emit("popup", tid, mapOf("popupTid" to popupTid, "uri" to uri))
                    GeckoResult.fromValue(popup)
                } catch (e: Throwable) {
                    logEvent(context, "onNewSession failed opener=$tid uri=$uri err=$e")
                    GeckoResult.fromValue(null)
                }
            }
        }
        session.progressDelegate = object : GeckoSession.ProgressDelegate {
            override fun onProgressChange(session: GeckoSession, progress: Int) {
                emit("progress", tid, progress)
            }

            override fun onPageStart(session: GeckoSession, urlNow: String) {
                emit("progress", tid, 5)
            }

            override fun onPageStop(session: GeckoSession, success: Boolean) {
                emit("progress", tid, 100)
                if (success) {
                    applyForceDark(session)
                    injectNotifyHook(session)
                }
            }
        }
        session.contentDelegate = object : GeckoSession.ContentDelegate {
            override fun onTitleChange(session: GeckoSession, title: String?) {
                emit("title", tid, title)
            }

            override fun onExternalResponse(session: GeckoSession, response: WebResponse) {
                download(context, response)
            }

            override fun onCloseRequest(session: GeckoSession) {
                // 弹窗 window.close（登录完成）：通知 Dart 关标签切回原标签；
                // 普通标签的 window.close 忽略。
                logEvent(context, "onCloseRequest tid=$tid parent=$parentTid")
                if (parentTid != null) emit("popupClosed", tid, parentTid)
            }

            override fun onCrash(session: GeckoSession) {
                logEvent(context, "onCrash tid=$tid parent=$parentTid")
                recoverFromCrash(tid, session, parentTid)
                emit("crash", tid, true)
            }

            override fun onKill(session: GeckoSession) {
                logEvent(context, "onKill tid=$tid parent=$parentTid")
                recoverFromCrash(tid, session, parentTid)
                emit("crash", tid, true)
            }
        }
        session.promptDelegate = PromptHandler(context)
        session.permissionDelegate = PermissionHandler(context)
    }

    private fun recoverFromCrash(tid: String, session: GeckoSession, parentTid: String?) {
        // 弹窗标签崩了只关它自己（Dart 收到 crash 关标签切回原标签），
        // 不动原标签会话，避免连带闪退。
        if (parentTid != null) {
            sessions.remove(tid)
            try { session.close() } catch (_: Throwable) {}
        }
    }

    private fun download(context: Context, response: WebResponse) {
        // 网页下载直接存进 App 文件库目录（Flutter 传入），不再走系统下载目录。
        var name = "download"
        try {
            val uri = Uri.parse(response.uri)
            name = uri.lastPathSegment ?: "download"
            val disposition = response.headers["Content-Disposition"]
                ?: response.headers["content-disposition"]
            if (disposition != null) {
                val m = Regex("""filename\*?=(?:UTF-8'')?"?([^";]+)"?""").find(disposition)
                if (m != null) name = Uri.decode(m.groupValues[1])
            }
        } catch (_: Exception) {}
        name = name.replace(Regex("[/\\\\]"), "_").trim()
        if (name.isBlank() || name == "." || name == "..") name = "download"
        val body = response.body
        if (body == null) {
            emit("downloadFailed", "", name)
            return
        }
        Toast.makeText(context, "开始下载：$name", Toast.LENGTH_SHORT).show()
        val dirPath = downloadDir
            ?: File(context.filesDir, "app_flutter/files").absolutePath
        Thread {
            try {
                val dir = File(dirPath)
                if (!dir.exists()) dir.mkdirs()
                var target = File(dir, name)
                if (target.exists()) {
                    val dot = name.lastIndexOf('.')
                    val stem = if (dot > 0) name.substring(0, dot) else name
                    val ext = if (dot > 0) name.substring(dot) else ""
                    var i = 1
                    while (target.exists()) {
                        target = File(dir, "$stem ($i)$ext")
                        i++
                    }
                }
                body.use { input ->
                    FileOutputStream(target).use { out -> input.copyTo(out) }
                }
                emit("downloadDone", "", target.name)
            } catch (_: Exception) {
                emit("downloadFailed", "", name)
            }
        }.start()
    }

    /** MainActivity 转发文件选择结果。 */
    fun onFileResult(resultCode: Int, data: Intent?): Boolean {
        val prompt = pendingFilePrompt ?: return false
        val result = pendingFileResult
        pendingFilePrompt = null
        pendingFileResult = null
        val act = activity
        if (resultCode != Activity.RESULT_OK || data == null || act == null) {
            result?.complete(prompt.dismiss())
            return true
        }
        val uris = ArrayList<Uri>()
        data.data?.let { uris.add(it) }
        val clip = data.clipData
        if (clip != null) {
            for (i in 0 until clip.itemCount) {
                val u = clip.getItemAt(i).uri
                if (u != null && !uris.contains(u)) uris.add(u)
            }
        }
        if (uris.isEmpty()) {
            result?.complete(prompt.dismiss())
        } else if (uris.size == 1) {
            result?.complete(prompt.confirm(act, uris[0]))
        } else {
            result?.complete(prompt.confirm(act, uris.toTypedArray()))
        }
        return true
    }

    /** MainActivity 转发运行时权限结果。 */
    fun onPermResult(grantResults: IntArray): Boolean {
        val callback = pendingPermCallback ?: return false
        pendingPermCallback = null
        if (grantResults.isNotEmpty() && grantResults.all { it == PackageManager.PERMISSION_GRANTED }) {
            callback.grant()
        } else {
            callback.reject()
        }
        return true
    }

    private class PromptHandler(private val context: Context) : GeckoSession.PromptDelegate {
        override fun onPopupPrompt(
            session: GeckoSession,
            prompt: GeckoSession.PromptDelegate.PopupPrompt
        ): GeckoResult<GeckoSession.PromptDelegate.PromptResponse>? {
            // 弹窗拦截询问：默认 dismiss=拦截，第三方登录弹窗会被挡。
            // 明确放行，弹窗走 onNewSession 开新标签。
            logEvent(context, "onPopupPrompt allow uri=${prompt.targetUri}")
            return GeckoResult.fromValue(prompt.confirm(AllowOrDeny.ALLOW))
        }

        override fun onAlertPrompt(
            session: GeckoSession,
            prompt: GeckoSession.PromptDelegate.AlertPrompt
        ): GeckoResult<GeckoSession.PromptDelegate.PromptResponse>? {
            val act = activity ?: return GeckoResult.fromValue(prompt.dismiss())
            val result = GeckoResult<GeckoSession.PromptDelegate.PromptResponse>()
            AlertDialog.Builder(act)
                .setTitle(prompt.title)
                .setMessage(prompt.message)
                .setPositiveButton("确定") { _, _ -> result.complete(prompt.dismiss()) }
                .setOnCancelListener { result.complete(prompt.dismiss()) }
                .show()
            return result
        }

        override fun onButtonPrompt(
            session: GeckoSession,
            prompt: GeckoSession.PromptDelegate.ButtonPrompt
        ): GeckoResult<GeckoSession.PromptDelegate.PromptResponse>? {
            val act = activity ?: return GeckoResult.fromValue(prompt.dismiss())
            val result = GeckoResult<GeckoSession.PromptDelegate.PromptResponse>()
            AlertDialog.Builder(act)
                .setTitle(prompt.title)
                .setMessage(prompt.message)
                .setPositiveButton("确定") { _, _ ->
                    result.complete(prompt.confirm(GeckoSession.PromptDelegate.ButtonPrompt.Type.POSITIVE))
                }
                .setNegativeButton("取消") { _, _ ->
                    result.complete(prompt.confirm(GeckoSession.PromptDelegate.ButtonPrompt.Type.NEGATIVE))
                }
                .setOnCancelListener { result.complete(prompt.dismiss()) }
                .show()
            return result
        }

        override fun onTextPrompt(
            session: GeckoSession,
            prompt: GeckoSession.PromptDelegate.TextPrompt
        ): GeckoResult<GeckoSession.PromptDelegate.PromptResponse>? {
            val act = activity ?: return GeckoResult.fromValue(prompt.dismiss())
            val result = GeckoResult<GeckoSession.PromptDelegate.PromptResponse>()
            val input = EditText(act).apply { setText(prompt.defaultValue ?: "") }
            AlertDialog.Builder(act)
                .setTitle(prompt.title)
                .setMessage(prompt.message)
                .setView(input)
                .setPositiveButton("确定") { _, _ -> result.complete(prompt.confirm(input.text.toString())) }
                .setNegativeButton("取消") { _, _ -> result.complete(prompt.dismiss()) }
                .setOnCancelListener { result.complete(prompt.dismiss()) }
                .show()
            return result
        }

        override fun onFilePrompt(
            session: GeckoSession,
            prompt: GeckoSession.PromptDelegate.FilePrompt
        ): GeckoResult<GeckoSession.PromptDelegate.PromptResponse>? {
            val act = activity ?: return GeckoResult.fromValue(prompt.dismiss())
            if (prompt.type == GeckoSession.PromptDelegate.FilePrompt.Type.FOLDER) {
                return GeckoResult.fromValue(prompt.dismiss())
            }
            val result = GeckoResult<GeckoSession.PromptDelegate.PromptResponse>()
            pendingFilePrompt = prompt
            pendingFileResult = result
            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = "*/*"
                val mimes = prompt.mimeTypes?.filter { it.isNotBlank() }?.toTypedArray()
                if (!mimes.isNullOrEmpty()) putExtra(Intent.EXTRA_MIME_TYPES, mimes)
                if (prompt.type == GeckoSession.PromptDelegate.FilePrompt.Type.MULTIPLE) {
                    putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
                }
            }
            try {
                @Suppress("DEPRECATION")
                act.startActivityForResult(intent, REQ_FILE)
            } catch (_: Exception) {
                pendingFilePrompt = null
                pendingFileResult = null
                return GeckoResult.fromValue(prompt.dismiss())
            }
            return result
        }
    }

    private class PermissionHandler(private val context: Context) : GeckoSession.PermissionDelegate {
        override fun onContentPermissionRequest(
            session: GeckoSession,
            perm: GeckoSession.PermissionDelegate.ContentPermission
        ): GeckoResult<Int>? {
            // 站点内容权限（通知/地理等）默认拒绝，避免乱弹窗；媒体走 onMediaPermissionRequest。
            return GeckoResult.fromValue(GeckoSession.PermissionDelegate.ContentPermission.VALUE_DENY)
        }

        override fun onAndroidPermissionsRequest(
            session: GeckoSession,
            permissions: Array<String>?,
            callback: GeckoSession.PermissionDelegate.Callback
        ) {
            val act = activity
            val needed = permissions?.filter {
                ContextCompat.checkSelfPermission(context, it) != PackageManager.PERMISSION_GRANTED
            }?.toTypedArray()
            if (act == null || needed.isNullOrEmpty()) {
                if (needed.isNullOrEmpty()) callback.grant() else callback.reject()
                return
            }
            pendingPermCallback = callback
            ActivityCompat.requestPermissions(act, needed, REQ_PERM)
        }

        override fun onMediaPermissionRequest(
            session: GeckoSession,
            uri: String,
            video: Array<GeckoSession.PermissionDelegate.MediaSource>?,
            audio: Array<GeckoSession.PermissionDelegate.MediaSource>?,
            callback: GeckoSession.PermissionDelegate.MediaCallback
        ) {
            // 摄像头/麦克风：先要 Android 权限，拿到再放行站点。
            val act = activity
            val needed = ArrayList<String>()
            if (!video.isNullOrEmpty() &&
                ContextCompat.checkSelfPermission(context, android.Manifest.permission.CAMERA) != PackageManager.PERMISSION_GRANTED
            ) needed.add(android.Manifest.permission.CAMERA)
            if (!audio.isNullOrEmpty() &&
                ContextCompat.checkSelfPermission(context, android.Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED
            ) needed.add(android.Manifest.permission.RECORD_AUDIO)
            if (act != null && needed.isNotEmpty()) {
                pendingPermCallback = object : GeckoSession.PermissionDelegate.Callback {
                    override fun grant() {
                        callback.grant(video?.firstOrNull(), audio?.firstOrNull())
                    }

                    override fun reject() {
                        callback.reject()
                    }
                }
                ActivityCompat.requestPermissions(act, needed.toTypedArray(), REQ_PERM)
            } else {
                callback.grant(video?.firstOrNull(), audio?.firstOrNull())
            }
        }
    }

    private class GeckoViewFactory(messenger: BinaryMessenger) :
        PlatformViewFactory(StandardMessageCodec.INSTANCE) {
        override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
            val params = args as? Map<*, *> ?: emptyMap<Any, Any>()
            val tid = params["tid"] as? String ?: "tab$viewId"
            val url = params["url"] as? String ?: ""
            val darkMode = params["dark"] as? Boolean ?: false
            return GeckoPlatformView(context, tid, url, darkMode)
        }
    }

    private class GeckoPlatformView(
        context: Context,
        private val tid: String,
        url: String,
        darkMode: Boolean
    ) : PlatformView {
        private val geckoView = GeckoView(context)

        init {
            val session = sessionFor(context, tid, url, darkMode)
            geckoView.setBackgroundColor(if (darkMode) Color.rgb(17, 17, 17) else Color.WHITE)
            geckoView.setSession(session)
            // 软键盘：GeckoView 默认不抢焦点，Flutter 平台视图里点输入框不弹键盘。
            geckoView.isFocusable = true
            geckoView.isFocusableInTouchMode = true
            views[tid] = WeakReference(geckoView)
            geckoView.setOnFocusChangeListener { _, hasFocus ->
                if (hasFocus) sessions[tid]?.let { if (it.isOpen) it.setActive(true) }
            }
            geckoView.setOnTouchListener { v, ev ->
                if (ev.actionMasked == MotionEvent.ACTION_DOWN) {
                    if (!v.hasFocus()) v.requestFocus()
                    // 让 IME 重新绑定到 GeckoView 的 InputConnection，
                    // 否则点输入框时键盘可能不弹（HC 模式下兜底）。
                    try {
                        val imm = v.context.getSystemService(Context.INPUT_METHOD_SERVICE)
                            as? InputMethodManager
                        imm?.restartInput(v)
                    } catch (_: Exception) {}
                }
                false // 不拦截，触摸继续交给 Gecko 处理
            }
            geckoView.addOnAttachStateChangeListener(object : View.OnAttachStateChangeListener {
                override fun onViewAttachedToWindow(v: View) {
                    v.post { v.requestFocus() }
                }
                override fun onViewDetachedFromWindow(v: View) {}
            })
        }

        override fun getView(): View = geckoView

        override fun dispose() {
            // 只解绑视图，会话保留在 map 里，切回来不重载；关标签由 Dart 调 close。
            if (views[tid]?.get() === geckoView) views.remove(tid)
            try { geckoView.releaseSession() } catch (_: Exception) {}
        }
    }
}
