package com.tod.app

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.view.View
import android.widget.RemoteViews
import org.json.JSONArray
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/** Shows the open tasks of today. The app stores the data; this only draws it. */
class TodayWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        ids.forEach { manager.updateAppWidget(it, draw(context)) }
    }

    companion object {
        const val EXTRA_TAP = "com.tod.app.WIDGET_TAP"
        private const val STORE = "today_widget"
        private const val KEY = "data"
        private val rows = intArrayOf(R.id.widget_row1, R.id.widget_row2, R.id.widget_row3, R.id.widget_row4, R.id.widget_row5)

        fun store(context: Context, data: Map<*, *>) {
            context.getSharedPreferences(STORE, Context.MODE_PRIVATE)
                .edit().putString(KEY, JSONObject(data).toString()).apply()
            val manager = AppWidgetManager.getInstance(context)
            manager.updateAppWidget(ComponentName(context, TodayWidget::class.java), draw(context))
        }

        private fun draw(context: Context): RemoteViews {
            val views = RemoteViews(context.packageName, R.layout.today_widget)
            val text = context.getSharedPreferences(STORE, Context.MODE_PRIVATE).getString(KEY, null)
            val data = text?.let { runCatching { JSONObject(it) }.getOrNull() } ?: JSONObject()

            // Days are stored as 2026-01-31, so they compare as text.
            val today = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())
            val all = data.optJSONArray("tasks") ?: JSONArray()
            val due = (0 until all.length()).map { all.getJSONObject(it) }.filter { it.optString("day") <= today }

            views.setTextViewText(R.id.widget_title, data.optString("title", "Today"))
            views.setTextViewText(R.id.widget_count, if (due.isEmpty()) "" else due.size.toString())

            val hidden = data.optBoolean("private")
            val message = when {
                due.isEmpty() -> data.optString("empty", "Me++")
                hidden -> data.optString("hidden").replace("{n}", due.size.toString())
                else -> null
            }
            views.setViewVisibility(R.id.widget_message, if (message == null) View.GONE else View.VISIBLE)
            views.setTextViewText(R.id.widget_message, message ?: "")
            rows.forEachIndexed { i, row ->
                val task = if (message == null) due.getOrNull(i) else null
                views.setViewVisibility(row, if (task == null) View.GONE else View.VISIBLE)
                if (task != null) {
                    val time = if (task.optString("day") == today) task.optString("time") else ""
                    val title = task.optString("title")
                    views.setTextViewText(row, if (time.isEmpty()) title else "$time  $title")
                }
            }

            views.setOnClickPendingIntent(R.id.widget_root, open(context, "tasks", 1))
            views.setOnClickPendingIntent(R.id.widget_add, open(context, "add_task", 2))
            return views
        }

        private fun open(context: Context, tap: String, code: Int): PendingIntent {
            val intent = Intent(context, MainActivity::class.java)
                .setAction("com.tod.app.WIDGET_$tap")
                .putExtra(EXTRA_TAP, tap)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            return PendingIntent.getActivity(
                context, code, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
        }
    }
}
