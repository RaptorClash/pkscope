package com.example.pokedex_app

import android.content.Intent
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private const val RECOVERY_CHANNEL = "com.pokevault/recovery"
        private const val ACTION_RECOVERY = "com.example.pokedex_app.ACTION_RECOVERY"
    }

    private var pendingRecoveryLaunch: Boolean = false
    private var recoveryChannel: MethodChannel? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        handleRecoveryIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        if (intent.action == ACTION_RECOVERY) {
            val channel = recoveryChannel
            if (channel != null) {
                pendingRecoveryLaunch = false
                channel.invokeMethod(
                    "openRecovery",
                    null,
                    object : MethodChannel.Result {
                        override fun success(result: Any?) = Unit

                        override fun error(
                            errorCode: String,
                            errorMessage: String?,
                            errorDetails: Any?,
                        ) {
                            pendingRecoveryLaunch = true
                        }

                        override fun notImplemented() {
                            pendingRecoveryLaunch = true
                        }
                    },
                )
            } else {
                pendingRecoveryLaunch = true
            }
        }
    }

    private fun handleRecoveryIntent(intent: Intent?) {
        if (intent?.action == ACTION_RECOVERY) {
            pendingRecoveryLaunch = true
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        recoveryChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            RECOVERY_CHANNEL
        ).also { channel ->
            channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "consumeRecoveryLaunch" -> {
                        val launchRecovery = pendingRecoveryLaunch
                        pendingRecoveryLaunch = false
                        result.success(launchRecovery)
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }
}
