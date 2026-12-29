package com.sdk.livechat_flutter.livechat_sdk

import android.app.Activity
import android.content.Context
import android.os.Handler
import android.os.Looper
import com.livechatinc.chatsdk.LiveChat
import com.livechatinc.chatsdk.src.domain.common.WebHttpException
import com.livechatinc.chatsdk.src.domain.common.WebResourceException
import com.livechatinc.chatsdk.src.domain.interfaces.ErrorListener
import com.livechatinc.chatsdk.src.domain.interfaces.FilePickerActivityNotFoundListener
import com.livechatinc.chatsdk.src.domain.interfaces.NewMessageListener
import com.livechatinc.chatsdk.src.domain.interfaces.UrlHandler
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.MethodChannel.MethodCallHandler
import io.flutter.plugin.common.MethodChannel.Result
import java.io.IOException

/** Bridges Flutter to the official LiveChat Android SDK (3.x). */
class LivechatSdkPlugin :
    FlutterPlugin,
    ActivityAware,
    MethodCallHandler,
    EventChannel.StreamHandler,
    ChatActivityMonitor.Listener {

    private data class CustomerInfo(
        val name: String? = null,
        val email: String? = null,
        val groupId: String? = null,
        val customParams: Map<String, String> = emptyMap(),
    )

    private val mainHandler by lazy { Handler(Looper.getMainLooper()) }

    private lateinit var applicationContext: Context
    private lateinit var methodChannel: MethodChannel
    private lateinit var eventChannel: EventChannel
    private var activity: Activity? = null
    private var eventSink: EventChannel.EventSink? = null

    /** License the SDK was initialized with, or `null` before `initialize`. */
    private var licenseId: String? = null
    private var customerInfo = CustomerInfo()
    private var interceptLinks = false

    /** The loaded chat is outdated and has to be recreated once it is closed. */
    private var reloadWhenClosed = false
    private var lastError: String? = null

    // region FlutterPlugin and ActivityAware

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        applicationContext = binding.applicationContext
        methodChannel = MethodChannel(binding.binaryMessenger, "livechat_sdk")
        methodChannel.setMethodCallHandler(this)
        eventChannel = EventChannel(binding.binaryMessenger, "livechat_sdk/events")
        eventChannel.setStreamHandler(this)
        ChatActivityMonitor.install(applicationContext)
        ChatActivityMonitor.addListener(this)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        methodChannel.setMethodCallHandler(null)
        eventChannel.setStreamHandler(null)
        eventSink = null
        ChatActivityMonitor.removeListener(this)
        if (licenseId != null) {
            LiveChat.getInstance().apply {
                // Another engine may have taken over the shared SDK instance.
                if (newMessageListener === messageListener) {
                    newMessageListener = null
                    errorListener = null
                    filePickerNotFoundListener = null
                    urlHandler = null
                }
            }
            licenseId = null
        }
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activity = binding.activity
    }

    override fun onDetachedFromActivityForConfigChanges() {
        activity = null
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) {
        activity = binding.activity
    }

    override fun onDetachedFromActivity() {
        activity = null
    }

    // endregion

    // region Methods

    override fun onMethodCall(call: MethodCall, result: Result) {
        if (call.method == "initialize") {
            initialize(call, result)
            return
        }
        if (call.method !in METHODS) {
            result.notImplemented()
            return
        }
        if (licenseId == null) {
            result.error("not_initialized", "Call initialize() first.", null)
            return
        }
        when (call.method) {
            "setCustomerInfo" -> {
                updateCustomerInfo(parseCustomerInfo(call.arguments as? Map<*, *>))
                result.success(null)
            }

            "show" -> show(result)

            "hide" -> {
                ChatActivityMonitor.close()
                result.success(null)
            }

            "signOut" -> {
                signOut()
                result.success(null)
            }
        }
    }

    private fun initialize(call: MethodCall, result: Result) {
        val license = call.argument<String>("licenseId")
        if (license.isNullOrBlank()) {
            result.error("invalid_argument", "licenseId must not be empty.", null)
            return
        }
        interceptLinks = call.argument<Boolean>("interceptLinks") ?: false

        if (license != licenseId) {
            if (licenseId != null) {
                ChatActivityMonitor.close()
                LiveChat.getInstance().destroyLiveChatView()
            }
            LiveChat.initialize(license, applicationContext)
            licenseId = license
            customerInfo = CustomerInfo()
            reloadWhenClosed = false
            LiveChat.getInstance().apply {
                newMessageListener = messageListener
                errorListener = loadErrorListener
                filePickerNotFoundListener = pickerNotFoundListener
                urlHandler = linkHandler
            }
        }
        updateCustomerInfo(parseCustomerInfo(call.argument<Map<*, *>>("customerInfo")))
        result.success(null)
    }

    private fun show(result: Result) {
        val currentActivity = activity
        if (currentActivity == null) {
            result.error("no_activity", "The chat can only be shown from a visible app.", null)
            return
        }
        ChatActivityMonitor.onLaunching()
        LiveChat.getInstance().show(currentActivity)
        result.success(null)
    }

    private fun signOut() {
        ChatActivityMonitor.close()
        // Also removes the loaded chat, so the next one starts from scratch.
        LiveChat.getInstance().signOutCustomer()
        reloadWhenClosed = false
        customerInfo = CustomerInfo()
        applyCustomerInfo()
    }

    private fun updateCustomerInfo(info: CustomerInfo) {
        if (info == customerInfo) return
        customerInfo = info
        applyCustomerInfo()
        // The SDK reads the customer info only when the chat loads.
        if (ChatActivityMonitor.isOpen) {
            reloadWhenClosed = true
        } else {
            LiveChat.getInstance().destroyLiveChatView()
        }
    }

    private fun applyCustomerInfo() {
        LiveChat.getInstance().setCustomerInfo(
            customerInfo.name,
            customerInfo.email,
            customerInfo.groupId,
            customerInfo.customParams,
        )
    }

    private fun parseCustomerInfo(map: Map<*, *>?) = CustomerInfo(
        name = map?.get("name") as? String,
        email = map?.get("email") as? String,
        groupId = map?.get("groupId") as? String,
        customParams = (map?.get("customParams") as? Map<*, *>).orEmpty()
            .entries.associate { (key, value) -> key.toString() to value.toString() },
    )

    // endregion

    // region Events

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        eventSink = events
    }

    override fun onCancel(arguments: Any?) {
        eventSink = null
    }

    override fun onChatOpened() = emit("opened")

    override fun onChatClosed() {
        if (reloadWhenClosed && licenseId != null) {
            reloadWhenClosed = false
            LiveChat.getInstance().destroyLiveChatView()
        }
        emit("closed")
    }

    private val messageListener = NewMessageListener { message, isChatShown ->
        if (message != null) {
            emit(
                "message",
                "id" to message.id,
                "text" to message.text,
                "authorName" to message.author?.name,
                "timestamp" to message.timestamp?.toLongOrNull(),
                "isChatVisible" to isChatShown,
            )
        }
    }

    private val loadErrorListener = ErrorListener { cause ->
        val message = cause.message ?: cause.toString()
        // The SDK reports a failed page load twice in a row.
        if (message != lastError) {
            lastError = message
            mainHandler.post { lastError = null }
            val type = when (cause) {
                is WebHttpException -> "http"
                is WebResourceException, is IOException -> "network"
                else -> "unknown"
            }
            emit("error", "errorType" to type, "message" to message)
        }
    }

    private val pickerNotFoundListener =
        FilePickerActivityNotFoundListener { emit("filePickerNotFound") }

    private val linkHandler = UrlHandler { uri ->
        if (interceptLinks) emit("linkTapped", "url" to uri.toString())
        interceptLinks
    }

    private fun emit(type: String, vararg data: Pair<String, Any?>) {
        eventSink?.success(mapOf("type" to type, *data))
    }

    // endregion

    private companion object {
        val METHODS = setOf("setCustomerInfo", "show", "hide", "signOut")
    }
}
