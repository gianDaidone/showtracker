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
        return RemoteViews(context.packageName, R.layout.widget_maratona).apply {

            val title = widgetData.getString("marathon_title", "Tutto in pari!")
            val episodeInfo = widgetData.getString("marathon_episode_title", "Ottimo lavoro.")
            val showId = widgetData.getString("marathon_show_id", "")

            setTextViewText(R.id.tv_marathon_title, title)
            setTextViewText(R.id.tv_marathon_episode, episodeInfo)

            val compact = width < 116 || height < 62 * scale
            visible(R.id.watch_compact, compact)
            visible(R.id.watch_content, !compact)
            visible(R.id.watch_heading, !compact && height >= 118 * scale && width >= 122 * scale)
            val image = if (compact || showId.isNullOrBlank()) null else widgetData.getString("marathon_image", "")
            visible(R.id.img_gradient_overlay, loadPoster(R.id.img_poster_marathon, image))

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
            setOnClickPendingIntent(R.id.watch_compact, home)
        }
    }
}
