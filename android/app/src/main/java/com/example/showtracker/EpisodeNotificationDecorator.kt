package com.example.showtracker

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.text.Html
import android.view.View
import android.widget.RemoteViews
import com.dexterous.flutterlocalnotifications.NotificationDecorator
import com.dexterous.flutterlocalnotifications.models.BitmapSource
import com.dexterous.flutterlocalnotifications.models.NotificationDetails
import com.dexterous.flutterlocalnotifications.models.styles.BigTextStyleInformation

/**
 * Layout delle notifiche di uscita: intestazione di sistema, poi nome della
 * serie e riga episodio in grassetto, disponibilità e locandina verticale
 * centrata a destra. Riguarda solo il canale degli episodi; dati e
 * pianificazione restano quelli preparati da Dart.
 */
object EpisodeNotificationDecorator : NotificationDecorator {
    private const val CHANNEL = "episode_releases"

    override fun customViews(context: Context, details: NotificationDetails): Array<RemoteViews>? {
        if (details.channelId != CHANNEL) return null
        val title = details.title.orEmpty()
        // bigText: "<b>S01E01 · «Titolo»</b><br>Disponibile oggi".
        val expanded = (details.styleInformation as? BigTextStyleInformation)?.bigText
        val lines = expanded
            ?.let { Html.fromHtml(it, Html.FROM_HTML_MODE_LEGACY).toString().trim().split('\n') }
            ?: listOf(details.body.orEmpty())
        val line = lines.firstOrNull().orEmpty()
        val note = lines.drop(1).joinToString(" ").trim()
        val poster = loadPoster(context, details)

        fun build(layout: Int) = RemoteViews(context.packageName, layout).apply {
            setTextViewText(R.id.notif_title, title)
            setTextViewText(R.id.notif_line, line)
            if (poster != null) {
                setImageViewBitmap(R.id.notif_poster, poster)
            } else {
                setViewVisibility(R.id.notif_poster, View.GONE)
            }
        }

        val collapsed = build(R.layout.notification_episode_collapsed)
        val big = build(R.layout.notification_episode_expanded).apply {
            setTextViewText(R.id.notif_note, note)
            setViewVisibility(R.id.notif_note, if (note.isEmpty()) View.GONE else View.VISIBLE)
        }
        return arrayOf(collapsed, big)
    }

    /**
     * Locandina alta [POSTER_HEIGHT] px in RGB_565 (~50 KB): viaggia due volte,
     * una per vista, e una notifica deve restare ben sotto il limite Binder.
     */
    private fun loadPoster(context: Context, details: NotificationDetails): Bitmap? =
        decode(context, details)?.let { full ->
            if (full.height <= POSTER_HEIGHT) return@let full
            val width = (full.width * POSTER_HEIGHT.toFloat() / full.height).toInt().coerceAtLeast(1)
            Bitmap.createScaledBitmap(full, width, POSTER_HEIGHT, true).also {
                if (it != full) full.recycle()
            }
        }

    private const val POSTER_HEIGHT = 216

    private fun decode(context: Context, details: NotificationDetails): Bitmap? {
        val source = details.largeIcon as? String ?: return null
        val options = BitmapFactory.Options().apply { inPreferredConfig = Bitmap.Config.RGB_565 }
        return try {
            when (details.largeIconBitmapSource) {
                BitmapSource.FilePath -> {
                    options.inJustDecodeBounds = true
                    BitmapFactory.decodeFile(source, options)
                    options.inSampleSize = sample(options.outHeight)
                    options.inJustDecodeBounds = false
                    BitmapFactory.decodeFile(source, options)
                }
                BitmapSource.DrawableResource -> {
                    val id = context.resources.getIdentifier(source, "drawable", context.packageName)
                    if (id == 0) null else BitmapFactory.decodeResource(context.resources, id, options)
                }
                else -> null
            }
        } catch (_: RuntimeException) {
            null
        } catch (_: OutOfMemoryError) {
            null
        }
    }

    private fun sample(height: Int): Int {
        var sample = 1
        while (height / (sample * 2) >= POSTER_HEIGHT) sample *= 2
        return sample
    }
}
