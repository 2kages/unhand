package com.twokages.phoneconnector

import android.app.Activity
import android.content.Intent
import android.os.Bundle

/** "Talk to AI": what Android starts for the assistant gesture, once this is the phone's assistant app. It has no screen. */
class TalkActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        connector.talk()
        if (connector.service.value == null) startActivity(Intent(this, MainActivity::class.java))
        finish()
    }
}
