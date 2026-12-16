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
            val heading = height >= 190 * scale
            visible(R.id.upcoming_heading, heading)
            visible(R.id.card_2, second)
            visible(R.id.card_gap, second)
            // Spazio per l'immagine: altezza utile meno padding, testata e
            // due righe di testo. Sotto i 56 dp restano solo i testi.
            val textBlock = 42 * scale
            val media = height - 24 - (if (heading) 30 * scale else 0f) - textBlock
            val showMedia = media >= 56

            fun card(index: Int, frame: Int, image: Int, title: Int, episode: Int, separator: Int,
                     date: Int, pill: Int, inline: Int) {
                val prefix = "upcoming_${index}_"
                val name = widgetData.getString(prefix + "title", if (index == 1) "Nessuna uscita" else "")
                val code = widgetData.getString(prefix + "se", "")
                val dateText = widgetData.getString(prefix + "date", "")
                val countdown = widgetData.getString(prefix + "countdown", "")
                val hasItem = !code.isNullOrBlank() || !dateText.isNullOrBlank()
                val withMedia = showMedia && hasItem
                visible(frame, withMedia)
                loadPoster(image, if (withMedia) widgetData.getString(prefix + "image", "") else null, 2)
                setTextViewText(title, name)
                setTextViewText(episode, code)
                visible(episode, !code.isNullOrBlank())
                setTextViewText(date, dateText)
                visible(date, !dateText.isNullOrBlank())
                visible(separator, !code.isNullOrBlank() && !dateText.isNullOrBlank())
                setTextViewText(pill, countdown)
                visible(pill, withMedia && !countdown.isNullOrBlank())
                setTextViewText(inline, countdown)
                visible(inline, !withMedia && !countdown.isNullOrBlank())
            }
            card(1, R.id.media_1, R.id.img_poster_1, R.id.tv_title_1, R.id.tv_se_1, R.id.tv_sep_1,
                R.id.tv_date_1, R.id.tv_countdown_1, R.id.tv_countdown_inline_1)
            card(2, R.id.media_2, R.id.img_poster_2, R.id.tv_title_2, R.id.tv_se_2, R.id.tv_sep_2,
                R.id.tv_date_2, R.id.tv_countdown_2, R.id.tv_countdown_inline_2)

            val intentRoot = Intent(context, MainActivity::class.java).apply {
                data = Uri.parse("showtracker:///series?tab=1")
                flags = Intent.FLAG_ACTIVITY_NEW_TASK
            }
            val pendingIntentRoot = PendingIntent.getActivity(context, 0, intentRoot, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
            setOnClickPendingIntent(R.id.widget_root, pendingIntentRoot)
        }
    }
}
