package com.sdk.livechat_flutter.livechat_sdk

import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.mockito.ArgumentMatchers.anyString
import org.mockito.ArgumentMatchers.eq
import org.mockito.ArgumentMatchers.isNull
import org.mockito.Mockito.mock
import org.mockito.Mockito.verify
import kotlin.test.Test

internal class LivechatSdkPluginTest {
    private val plugin = LivechatSdkPlugin()
    private val result = mock(MethodChannel.Result::class.java)

    @Test
    fun methodsFailBeforeInitialize() {
        for (method in listOf("setCustomerInfo", "show", "hide", "signOut")) {
            val result = mock(MethodChannel.Result::class.java)
            plugin.onMethodCall(MethodCall(method, null), result)
            verify(result).error(eq("not_initialized"), anyString(), isNull())
        }
    }

    @Test
    fun initializeRejectsBlankLicense() {
        plugin.onMethodCall(MethodCall("initialize", mapOf("licenseId" to " ")), result)
        verify(result).error(eq("invalid_argument"), anyString(), isNull())
    }

    @Test
    fun unknownMethodIsNotImplemented() {
        plugin.onMethodCall(MethodCall("unknown", null), result)
        verify(result).notImplemented()
    }
}
