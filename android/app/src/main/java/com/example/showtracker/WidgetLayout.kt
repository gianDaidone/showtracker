package com.example.showtracker

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.os.Bundle
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetProvider

/** Il launcher comunica gli ingombri in dp, diversi per istanza e orientamento. */
abstract class ResizableWidgetProvider : HomeWidgetProvider() {
    override fun onAppWidgetOptionsChanged(
        context: Context,
        manager: AppWidgetManager,
        id: Int,
        options: Bundle
    ) {
        super.onAppWidgetOptionsChanged(context, manager, id, options)
        onUpdate(context, manager, intArrayOf(id))
    }

    protected fun dimensions(context: Context, manager: AppWidgetManager, id: Int): Pair<Int, Int> {
        val options = manager.getAppWidgetOptions(id)
        val landscape = context.resources.configuration.orientation == Configuration.ORIENTATION_LANDSCAPE
        val width = options.getInt(if (landscape) AppWidgetManager.OPTION_APPWIDGET_MAX_WIDTH
            else AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH)
        val height = options.getInt(if (landscape) AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT
            else AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT)
        return (width.takeIf { it > 0 } ?: 160) to (height.takeIf { it > 0 } ?: 150)
    }
}

internal fun RemoteViews.visible(id: Int, show: Boolean) {
    setViewVisibility(id, if (show) View.VISIBLE else View.GONE)
}

/** File assente o illeggibile: null, senza download dal launcher. */
internal fun decodePoster(path: String?, sample: Int = 1): Bitmap? =
    path?.takeIf { it.isNotBlank() }?.let {
        BitmapFactory.decodeFile(it, BitmapFactory.Options().apply { inSampleSize = sample })
    }

// Azzerare anche il bitmap: RemoteViews può riutilizzare la vista precedente.
internal fun RemoteViews.showPoster(id: Int, bitmap: Bitmap?): Boolean {
    setImageViewBitmap(id, bitmap)
    visible(id, bitmap != null)
    return bitmap != null
}

internal fun RemoteViews.loadPoster(id: Int, path: String?, sample: Int = 1): Boolean =
    showPoster(id, decodePoster(path, sample))
