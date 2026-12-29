package com.sdk.livechat_flutter.livechat_sdk

import android.app.Activity
import android.app.Application
import android.content.Context
import android.os.Bundle
import com.livechatinc.chatsdk.LiveChat
import com.livechatinc.chatsdk.src.presentation.LiveChatActivity

/**
 * Observes the SDK's [LiveChatActivity].
 *
 * SDK 3.x has neither an API to close the chat nor callbacks for its
 * visibility, so both are derived from the activity's lifecycle.
 */
internal object ChatActivityMonitor : Application.ActivityLifecycleCallbacks {
    interface Listener {
        fun onChatOpened()
        fun onChatClosed()
    }

    private val listeners = mutableSetOf<Listener>()
    private var installed = false
    private var chatActivity: Activity? = null

    /** The chat was requested, but its activity does not exist yet. */
    private var launching = false
    private var closeOnceLaunched = false

    /** Whether the chat is open, i.e. [Listener.onChatOpened] was called last. */
    var isOpen = false
        private set

    fun install(context: Context) {
        if (installed) return
        val application = context.applicationContext as? Application ?: return
        application.registerActivityLifecycleCallbacks(this)
        installed = true
    }

    fun addListener(listener: Listener) {
        listeners += listener
    }

    fun removeListener(listener: Listener) {
        listeners -= listener
    }

    fun onLaunching() {
        launching = chatActivity == null
        closeOnceLaunched = false
    }

    fun close() {
        val activity = chatActivity
        if (activity != null) {
            activity.finish()
        } else if (launching) {
            closeOnceLaunched = true
        }
    }

    override fun onActivityCreated(activity: Activity, savedInstanceState: Bundle?) {
        if (activity !is LiveChatActivity) return
        launching = false

        // When Android recreates the chat after the process was killed, Dart has
        // not initialized the SDK yet and the activity would crash right after
        // this callback. Give it an instance to work with, and close it.
        val restoredWithoutSdk = !isSdkInitialized()
        if (restoredWithoutSdk) {
            LiveChat.initialize(PLACEHOLDER_LICENSE, activity.applicationContext)
        }

        chatActivity = activity
        if (restoredWithoutSdk || closeOnceLaunched) {
            closeOnceLaunched = false
            activity.finish()
        }
    }

    override fun onActivityResumed(activity: Activity) {
        if (activity === chatActivity && !activity.isFinishing) setOpen(true)
    }

    override fun onActivityPaused(activity: Activity) {
        // Destroying a finished activity can take seconds, so don't wait for it.
        if (activity === chatActivity && activity.isFinishing) onClosed()
    }

    override fun onActivityDestroyed(activity: Activity) {
        if (activity === chatActivity) {
            if (activity.isChangingConfigurations) chatActivity = null else onClosed()
        }
    }

    override fun onActivityStarted(activity: Activity) = Unit

    override fun onActivityStopped(activity: Activity) = Unit

    override fun onActivitySaveInstanceState(activity: Activity, outState: Bundle) = Unit

    private fun onClosed() {
        chatActivity = null
        setOpen(false)
    }

    private fun setOpen(open: Boolean) {
        if (isOpen == open) return
        isOpen = open
        listeners.toList().forEach { if (open) it.onChatOpened() else it.onChatClosed() }
    }

    private fun isSdkInitialized() = try {
        LiveChat.getInstance()
        true
    } catch (_: IllegalStateException) {
        false
    }

    private const val PLACEHOLDER_LICENSE = "0"
}
