package com.example.showtracker

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.widget.RemoteViews

class ProssimamenteWidgetProvider : ResizableWidgetProvider() {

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
        return RemoteViews(context.packageName, R.layout.widget_prossimamente).apply {
            val second = !widgetData.getString("upcoming_2_title", "").isNullOrBlank()
            val rowHeight = height / if (second) 2 else 1
            visible(R.id.upcoming_heading, height >= 144 * scale)
            visible(R.id.card_2, second)
            visible(R.id.row_divider, second)

            fun row(index: Int, image: Int, title: Int, episode: Int, date: Int, relative: Int) {
                val prefix = "upcoming_${index}_"
                val name = widgetData.getString(prefix + "title", if (index == 1) "Nessuna uscita" else "")
                val code = widgetData.getString(prefix + "se", "")
                val spacious = rowHeight >= 46 * scale
                val showImage = width >= 275 * scale && spacious && !name.isNullOrEmpty()
                loadPoster(image, if (showImage) widgetData.getString(prefix + "image", "") else null, 2)
                setTextViewText(title, name)
                setTextViewText(episode, code)
                visible(episode, spacious && !code.isNullOrBlank())
                setTextViewText(relative, widgetData.getString(prefix + "countdown", ""))
                visible(relative, spacious && width >= 205 * scale)
                setTextViewText(date, widgetData.getString(prefix + "date", ""))
            }
            row(1, R.id.img_poster_1, R.id.tv_title_1, R.id.tv_se_1, R.id.tv_date_1, R.id.tv_countdown_1)
            row(2, R.id.img_poster_2, R.id.tv_title_2, R.id.tv_se_2, R.id.tv_date_2, R.id.tv_countdown_2)

            val intentRoot = Intent(context, MainActivity::class.java).apply {
                data = Uri.parse("showtracker:///series?tab=1")
                flags = Intent.FLAG_ACTIVITY_NEW_TASK
            }
            val pendingIntentRoot = PendingIntent.getActivity(context, 0, intentRoot, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
            setOnClickPendingIntent(R.id.widget_root, pendingIntentRoot)
        }
    }
}
