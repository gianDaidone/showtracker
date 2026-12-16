package com.dexterous.flutterlocalnotifications;

import android.content.Context;
import android.widget.RemoteViews;
import androidx.annotation.Keep;
import androidx.annotation.Nullable;
import com.dexterous.flutterlocalnotifications.models.NotificationDetails;

/**
 * ShowTracker patch: lets the app replace the content of a notification with
 * its own layout, keeping the system header (icon, app name, time, expand).
 */
@Keep
public interface NotificationDecorator {
  /**
   * Returns {collapsed, expanded} views, or null to keep the standard template.
   * Called for every notification right before it is built, also when the app
   * process was started only by a scheduled alarm.
   */
  @Nullable
  RemoteViews[] customViews(Context context, NotificationDetails details);
}
