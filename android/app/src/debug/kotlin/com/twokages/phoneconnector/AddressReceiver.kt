package com.twokages.phoneconnector

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/** Tells the end-to-end test the address of this phone. Not part of the released app. */
class AddressReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        resultData = context.connector.account.value.address
    }
}
