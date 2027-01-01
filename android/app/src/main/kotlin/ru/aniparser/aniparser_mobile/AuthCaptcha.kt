package ru.aniparser.aniparser_mobile

import android.app.AlertDialog
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.view.ViewGroup
import android.webkit.WebResourceError
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient
import io.flutter.plugin.common.MethodChannel

/** First-party, isolated WebView; no JavaScript/native bridge or arbitrary navigation. */
internal class AuthCaptcha(private val activity: MainActivity) {
    private var active: (() -> Unit)? = null
    private val handler = Handler(Looper.getMainLooper())

    fun show(result: MethodChannel.Result) {
        if (active != null || activity.isFinishing || activity.isDestroyed) {
            result.success(null)
            return
        }
        val browser = WebView(activity)
        val height = (340 * activity.resources.displayMetrics.density).toInt()
        browser.layoutParams = ViewGroup.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, height)
        browser.minimumHeight = height
        browser.settings.apply {
            javaScriptEnabled = true
            domStorageEnabled = true
            allowFileAccess = false
            allowContentAccess = false
            mixedContentMode = WebSettings.MIXED_CONTENT_NEVER_ALLOW
            setSupportMultipleWindows(false)
            javaScriptCanOpenWindowsAutomatically = false
            cacheMode = WebSettings.LOAD_NO_CACHE
        }
        var finished = false
        lateinit var dialog: AlertDialog
        lateinit var timeout: Runnable
        fun complete(token: String?) {
            if (finished) return
            finished = true
            handler.removeCallbacks(timeout)
            active = null
            dialog.dismiss()
            browser.stopLoading()
            (browser.parent as? ViewGroup)?.removeView(browser)
            browser.destroy()
            result.success(token)
        }
        timeout = Runnable { complete(null) }
        browser.webViewClient = object : WebViewClient() {
            override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest): Boolean {
                val uri = request.url
                if (!request.isForMainFrame) {
                    return uri.scheme != "https" ||
                        uri.host !in setOf("sync.aniparser.site", "challenges.cloudflare.com")
                }
                val token = captchaToken(uri)
                if (token != null) {
                    // No URI is opened externally. Return the one-use token to Core.
                    handler.post { complete(token) }
                    return true
                }
                return uri.toString() != PAGE
            }
            override fun onReceivedError(view: WebView, request: WebResourceRequest, error: WebResourceError) {
                if (request.isForMainFrame) handler.post { complete(null) }
            }
            override fun onReceivedHttpError(view: WebView, request: WebResourceRequest, errorResponse: WebResourceResponse) {
                if (request.isForMainFrame && errorResponse.statusCode >= 400) handler.post { complete(null) }
            }
        }
        dialog = AlertDialog.Builder(activity)
            .setTitle("Проверка безопасности")
            .setView(browser)
            .setNegativeButton("Отмена") { _, _ -> complete(null) }
            .create()
        dialog.setOnDismissListener { complete(null) }
        active = { complete(null) }
        handler.postDelayed(timeout, 300_000L)
        try {
            dialog.show()
            browser.loadUrl(PAGE)
        } catch (_: RuntimeException) {
            complete(null)
        }
    }

    fun close() { active?.invoke() }

    companion object {
        private const val PAGE = "https://sync.aniparser.site/captcha/"
        internal fun captchaToken(uri: Uri): String? {
            if (uri.scheme != "aniparser-captcha" || uri.host != "complete" ||
                uri.userInfo != null || uri.port != -1 || !uri.path.isNullOrEmpty() ||
                uri.fragment != null || uri.queryParameterNames != setOf("token")) return null
            val tokens = uri.getQueryParameters("token")
            return tokens.singleOrNull()?.takeIf { it.length in 1..2048 && it.matches(Regex("[A-Za-z0-9._-]+")) }
        }
    }
}
