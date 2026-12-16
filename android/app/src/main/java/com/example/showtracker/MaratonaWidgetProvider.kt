package com.example.showtracker

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.widget.RemoteViews

class MaratonaWidgetProvider : ResizableWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: android.content.SharedPreferences
    ) {
        for (appWidgetId in appWidgetIds) {
            val (width, height) = dimensions(context, appWidgetManager, appWidgetId)
            appWidgetManager.updateAppWidget(appWidgetId, render(context, widgetData, width, height))
        }
    }

    internal fun render(
        context: Context,
        widgetData: android.content.SharedPreferences,
        width: Int,
        height: Int
    ): RemoteViews {
        val scale = context.resources.configuration.fontScale.coerceAtLeast(1f)
        val title = widgetData.getString("marathon_title", "Tutto in pari!")
        val episodeInfo = widgetData.getString("marathon_episode_title", "Ottimo lavoro.")
        val showId = widgetData.getString("marathon_show_id", "")

        val compact = width < 116 || height < 62 * scale
        // La foto vale solo per un titolo reale: «Tutto in pari!» resta sul
        // fondo a tema, senza immagini del titolo precedente.
        val poster = if (compact || showId.isNullOrBlank()) null
            else decodePoster(widgetData.getString("marathon_image", ""))
        val layout = if (poster != null) R.layout.widget_maratona else R.layout.widget_maratona_plain
        return RemoteViews(context.packageName, layout).apply {
            setTextViewText(R.id.tv_marathon_title, title)
            setTextViewText(R.id.tv_marathon_episode, episodeInfo)

            visible(R.id.watch_content, !compact)
            visible(R.id.watch_heading, !compact && height >= 118 * scale && width >= 122 * scale)
            if (poster != null) {
                showPoster(R.id.img_poster_marathon, poster)
            } else {
                visible(R.id.watch_compact, compact)
            }

            fun destination(path: String, request: Int): PendingIntent {
                val intent = Intent(context, MainActivity::class.java).apply {
                    data = Uri.parse("showtracker:///$path")
                }
                return PendingIntent.getActivity(context, request, intent,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
            }
            val home = destination("series", 100)
            val detail = if (compact || showId.isNullOrBlank()) home
                else destination("series/detail/$showId", 0)
            setOnClickPendingIntent(R.id.maratona_container, detail)
            setOnClickPendingIntent(R.id.btn_open_show, home)
            if (poster == null) setOnClickPendingIntent(R.id.watch_compact, home)
        }
    }
}
