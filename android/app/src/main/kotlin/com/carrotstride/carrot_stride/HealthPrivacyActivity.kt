package com.carrotstride.carrot_stride

import android.app.Activity
import android.os.Bundle
import android.widget.TextView

class HealthPrivacyActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        title = "Health data privacy"
        val body = TextView(this)
        body.setPadding(48, 48, 48, 48)
        body.textSize = 18f
        body.text = "Carrot Stride reads step totals to grant XP and recruitment gates. " +
            "It stores totals and game progress locally and does not send them to a server. " +
            "You can revoke access in Health Connect and clear local data in Android app settings."
        setContentView(body)
    }
}
