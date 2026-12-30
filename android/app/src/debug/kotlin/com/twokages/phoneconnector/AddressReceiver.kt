package com.twokages.phoneconnector

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/** Turns both switches on, and tells the end-to-end test the address of this phone. Not part of the released app. */
class AddressReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        context.connector.allow(true)
        context.connector.open(true)
        resultData = context.connector.account.value.address
    }
}
