package com.budget.tracker_app

import android.app.Notification
import android.content.Context
import android.util.Log
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import org.json.JSONArray
import org.json.JSONObject

// Captures payment notifications from UPI, bank and SMS apps while the app is
// closed. Only notifications that look like a payment (an amount and a word
// such as debited, paid or received, and no OTP) are kept, on the phone, in
// the app's own preferences: the app turns them into transactions to confirm.
// Nothing is sent anywhere.
class PaymentCaptureService : NotificationListenerService() {
    companion object {
        private const val PREFS = "FlutterSharedPreferences"
        private const val QUEUE_KEY = "flutter.paymentCaptureQueue"
        private const val ALL_APPS_KEY = "flutter.paymentCaptureAllApps"
        private const val MAX_QUEUE = 100
        private const val TAG = "CashewWiseCapture"

        // UPI and wallet apps, bank apps, and SMS apps (bank alerts arrive as SMS)
        val PACKAGES = setOf(
            "com.google.android.apps.nbu.paisa.user", "com.phonepe.app", "net.one97.paytm",
            "in.org.npci.upiapp", "in.amazon.mShop.android.shopping", "com.dreamplug.androidapp",
            "com.mobikwik_new", "com.freecharge.android", "money.jupiter",
            "com.sbi.lotusintouch", "com.sbi.SBIFreedomPlus", "com.csam.icici.bank.imobile",
            "com.snapwork.hdfc", "com.enstage.wibmo.hdfc", "com.axis.mobile", "com.msf.kbank.mobile",
            "com.bankofbaroda.mconnect", "com.infrasoft.uboi", "com.pnb.pnbone", "com.idfcfirstbank.optimus",
            "com.yesbank", "com.canarabank.mobility", "com.fss.indus", "com.rblbank.mobank",
            "com.google.android.apps.messaging", "com.samsung.android.messaging", "com.android.mms",
            "com.android.messaging", "com.oneplus.mms", "com.truecaller",
        )

        private val AMOUNT = Regex(
            "(₹|rs\\.?|inr)\\s*[0-9]|(debited|credited)\\s+(by|for|with)\\s+[0-9]",
            RegexOption.IGNORE_CASE,
        )
        private val KEYWORD = Regex(
            "debit|credit|paid|sent|received|spent|withdrawn|purchase|transferred|payment of",
            RegexOption.IGNORE_CASE,
        )
        private val OTP = Regex("\\botp\\b|one time password|verification code", RegexOption.IGNORE_CASE)
    }

    override fun onNotificationPosted(sbn: StatusBarNotification) {
        try {
            val prefs = getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            val allApps = prefs.getBoolean(ALL_APPS_KEY, false)
            if (!allApps && sbn.packageName !in PACKAGES) {
                Log.d(TAG, "Skipped: app not on the list")
                return
            }
            if (sbn.packageName == packageName) return
            val extras = sbn.notification.extras ?: return
            val title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString() ?: ""
            val text = (extras.getCharSequence(Notification.EXTRA_BIG_TEXT)
                ?: extras.getCharSequence(Notification.EXTRA_TEXT))?.toString() ?: ""
            val all = "$title $text"
            if (!AMOUNT.containsMatchIn(all) || !KEYWORD.containsMatchIn(all) || OTP.containsMatchIn(all)) {
                Log.d(TAG, "Skipped: not a payment")
                return
            }

            val queue = try {
                JSONArray(prefs.getString(QUEUE_KEY, "[]"))
            } catch (e: Exception) {
                JSONArray()
            }
            val id = sbn.packageName + ":" + sbn.postTime + ":" + all.hashCode()
            for (i in 0 until queue.length()) {
                if (queue.optJSONObject(i)?.optString("id") == id) return
            }
            queue.put(JSONObject().apply {
                put("id", id)
                put("package", sbn.packageName)
                put("title", title)
                put("text", text)
                put("time", sbn.postTime)
            })
            val trimmed = JSONArray()
            for (i in maxOf(0, queue.length() - MAX_QUEUE) until queue.length()) trimmed.put(queue.get(i))
            prefs.edit().putString(QUEUE_KEY, trimmed.toString()).apply()
            Log.d(TAG, "Kept a payment notification")
        } catch (e: Exception) {
            // Never crash the listener. Only the error's type: never the text
            Log.w(TAG, "Couldn't keep a notification: " + e.javaClass.simpleName)
        }
    }
}
