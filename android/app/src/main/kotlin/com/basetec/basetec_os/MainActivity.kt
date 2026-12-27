package com.basetec.basetec_os

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.media.AudioAttributes
import android.media.RingtoneManager
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        criarCanaisDeAviso()
    }

    // Canais usados pelos avisos de OS (push com o app fechado).
    //  - avisos_os:          mudança comum (som de notificação, aparece na tela)
    //  - avisos_os_critico:  cancelamento/exclusão (som de alarme, mais forte)
    private fun criarCanaisDeAviso() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return

        val gerente = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

        val comum = NotificationChannel(
            "avisos_os",
            "Avisos de OS",
            NotificationManager.IMPORTANCE_HIGH
        ).apply {
            description = "Quando uma OS é criada ou alterada"
            enableVibration(true)
            vibrationPattern = longArrayOf(0, 400, 200, 400)
            setSound(
                RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION),
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_NOTIFICATION)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build()
            )
            lockscreenVisibility = android.app.Notification.VISIBILITY_PUBLIC
        }

        val critico = NotificationChannel(
            "avisos_os_critico",
            "Avisos urgentes (cancelamento e exclusão)",
            NotificationManager.IMPORTANCE_HIGH
        ).apply {
            description = "OS cancelada ou excluída: som de alarme"
            enableVibration(true)
            vibrationPattern = longArrayOf(0, 800, 300, 800, 300, 800)
            setSound(
                RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM),
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_ALARM)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build()
            )
            lockscreenVisibility = android.app.Notification.VISIBILITY_PUBLIC
        }

        gerente.createNotificationChannel(comum)
        gerente.createNotificationChannel(critico)
    }
}
