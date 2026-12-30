package com.twokages.phoneconnector

import android.content.Context
import android.content.res.Configuration
import android.os.Bundle
import android.os.PowerManager
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.runtime.mutableStateOf
import com.twokages.phoneconnector.ui.App
import com.twokages.phoneconnector.ui.Theme

class MainActivity : ComponentActivity() {
    /** Whether Android lets the app go on in the background without limits. It tells nobody when that changes. */
    private val isUnlimited = mutableStateOf(false)

    /** Text has one size, whatever the phone is set to. */
    override fun attachBaseContext(base: Context) {
        super.attachBaseContext(base)
        applyOverrideConfiguration(Configuration().apply { fontScale = 1f })
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        setContent { Theme { App(connector, isUnlimited.value) } }
    }

    override fun onResume() {
        super.onResume()
        isUnlimited.value = getSystemService(PowerManager::class.java).isIgnoringBatteryOptimizations(packageName)
        connector.isAwaited = false // the owner is back without it
    }
}
