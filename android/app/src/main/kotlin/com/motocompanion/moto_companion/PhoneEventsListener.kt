package com.motocompanion.moto_companion

import android.app.Notification
import android.content.pm.PackageManager
import android.os.Build
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification

/**
 * Receives every notification posted on the phone (once the user grants
 * "Notification access") and hands the useful ones to Flutter through
 * [PhoneBridge]. Mirrors what the stock app collects: type (posted/removed),
 * category (SNS / EMAIL / OTHER), title, body and sender.
 */
class PhoneEventsListener : NotificationListenerService() {

    override fun onListenerConnected() {
        PhoneBridge.listenerConnected = true
    }

    override fun onListenerDisconnected() {
        PhoneBridge.listenerConnected = false
    }

    override fun onNotificationPosted(sbn: StatusBarNotification) {
        handle(sbn, posted = true)
    }

    override fun onNotificationRemoved(sbn: StatusBarNotification) {
        handle(sbn, posted = false)
    }

    private fun handle(sbn: StatusBarNotification, posted: Boolean) {
        if (sbn.packageName == packageName) return
        val n = sbn.notification ?: return
        val extras = n.extras ?: return

        // Caller name for the call-state stream comes from the dialer's
        // call notification; it never needs READ_CALL_LOG / READ_CONTACTS.
        if (n.category == Notification.CATEGORY_CALL) {
            if (posted) {
                val who = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString()
                if (!who.isNullOrBlank()) PhoneBridge.lastCallerName = who
            }
            return
        }

        if (n.flags and Notification.FLAG_GROUP_SUMMARY != 0) return
        if (n.flags and Notification.FLAG_ONGOING_EVENT != 0) return
        if (n.flags and Notification.FLAG_FOREGROUND_SERVICE != 0) return
        if (n.category in SKIPPED_CATEGORIES) return

        val sender = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString()?.trim().orEmpty()
        val body = (extras.getCharSequence(Notification.EXTRA_BIG_TEXT)
            ?: extras.getCharSequence(Notification.EXTRA_TEXT))?.toString()?.trim().orEmpty()
        if (posted && sender.isEmpty() && body.isEmpty()) return

        PhoneBridge.emit(
            mapOf(
                "kind" to "notification",
                "type" to if (posted) "posted" else "removed",
                "category" to categorize(sbn.packageName, n.category),
                "package" to sbn.packageName,
                "app" to appLabel(sbn.packageName),
                "sender" to sender,
                "body" to body,
                "key" to sbn.key,
                "time" to sbn.postTime,
            )
        )
    }

    private fun appLabel(pkg: String): String = try {
        val pm = packageManager
        val info = if (Build.VERSION.SDK_INT >= 33) {
            pm.getApplicationInfo(pkg, PackageManager.ApplicationInfoFlags.of(0))
        } else {
            @Suppress("DEPRECATION") pm.getApplicationInfo(pkg, 0)
        }
        pm.getApplicationLabel(info).toString()
    } catch (_: Exception) {
        pkg
    }

    companion object {
        private val SKIPPED_CATEGORIES = setOf(
            Notification.CATEGORY_TRANSPORT,
            Notification.CATEGORY_PROGRESS,
            Notification.CATEGORY_SERVICE,
            Notification.CATEGORY_SYSTEM,
            Notification.CATEGORY_NAVIGATION,
            Notification.CATEGORY_STATUS,
        )

        private val EMAIL_APPS = setOf(
            "com.google.android.gm",
            "com.microsoft.office.outlook",
            "com.samsung.android.email.provider",
            "com.yahoo.mobile.client.android.mail",
            "ch.protonmail.android",
            "me.proton.android.mail",
            "com.vivo.email",
            "com.android.email",
        )

        private val SNS_APPS = setOf(
            "com.whatsapp", "com.whatsapp.w4b",
            "org.telegram.messenger", "org.telegram.plus", "org.thunderdog.challegram",
            "com.instagram.android", "com.instagram.barcelona",
            "com.facebook.orca", "com.facebook.katana", "com.facebook.mlite",
            "com.snapchat.android", "com.twitter.android", "com.discord",
            "com.Slack", "com.microsoft.teams", "jp.naver.line.android",
            "com.viber.voip", "org.thoughtcrime.securesms", "com.skype.raider",
            "com.google.android.apps.messaging", "com.samsung.android.messaging",
            "com.android.mms", "com.vivo.message", "com.google.android.apps.dynamite",
        )

        fun categorize(pkg: String, category: String?): String = when {
            category == Notification.CATEGORY_EMAIL || pkg in EMAIL_APPS -> "email"
            category == Notification.CATEGORY_MESSAGE ||
                category == Notification.CATEGORY_SOCIAL || pkg in SNS_APPS -> "sns"
            else -> "other"
        }
    }
}
