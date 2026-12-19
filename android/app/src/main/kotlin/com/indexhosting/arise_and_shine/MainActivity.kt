package com.indexhosting.arise_and_shine

import android.app.NotificationChannel
import android.app.NotificationManager
import android.media.AudioAttributes
import android.media.RingtoneManager
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        createNotificationChannels()
        super.onCreate(savedInstanceState)
    }

    private fun createNotificationChannels() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return

        val sound = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
        val audioAttributes = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_NOTIFICATION)
            .build()

        val channels = listOf(
            NotificationChannel("as_live_service_v2", "Live service", NotificationManager.IMPORTANCE_HIGH),
            NotificationChannel("as_ministry_updates_v2", "Ministry updates", NotificationManager.IMPORTANCE_HIGH),
            NotificationChannel("as_events_v2", "Events", NotificationManager.IMPORTANCE_HIGH),
        )

        channels.forEach { channel ->
            channel.description = "Arise and Shine notifications"
            channel.setSound(sound, audioAttributes)
            channel.enableVibration(true)
            channel.vibrationPattern = longArrayOf(0, 250, 150, 250)
        }

        getSystemService(NotificationManager::class.java).createNotificationChannels(channels)
    }
}
