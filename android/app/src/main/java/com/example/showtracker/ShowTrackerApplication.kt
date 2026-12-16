package com.example.showtracker

import android.app.Application
import com.dexterous.flutterlocalnotifications.FlutterLocalNotificationsPlugin

/**
 * Registra il layout delle notifiche episodio prima di qualsiasi receiver:
 * le notifiche pianificate possono avviare il processo senza l'activity.
 */
class ShowTrackerApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        FlutterLocalNotificationsPlugin.notificationDecorator = EpisodeNotificationDecorator
    }
}
