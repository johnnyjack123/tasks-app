package dev.todoapp.todo_app

import android.app.Activity
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.net.Uri
import android.os.Bundle
import android.view.View
import android.widget.ArrayAdapter
import android.widget.ListView
import android.widget.RemoteViews
import android.widget.RemoteViewsService
import org.json.JSONArray
import org.json.JSONObject

/**
 * The home-screen widget: the open tasks of one list or smart list, chosen
 * when the widget is placed (and again with a long press, Android 12+).
 *
 * The app writes a snapshot of every list whenever its tasks change
 * (lib/features/widget/home_widget.dart); the widget only reads it, so it
 * costs nothing while the app is closed.
 */
object TasksWidget {
    private const val PREFS = "widget"
    private const val KEY_SNAPSHOT = "snapshot"
    private const val KEY_SOURCE = "source_"

    /** Stores the app's snapshot and redraws every widget. */
    fun setSnapshot(context: Context, json: String) {
        prefs(context).edit().putString(KEY_SNAPSHOT, json).apply()
        val manager = AppWidgetManager.getInstance(context)
        val ids = manager.getAppWidgetIds(ComponentName(context, TasksWidgetProvider::class.java))
        for (id in ids) update(context, manager, id)
        @Suppress("DEPRECATION")
        manager.notifyAppWidgetViewDataChanged(ids, R.id.widget_list)
    }

    fun sources(context: Context): List<JSONObject> {
        val json = prefs(context).getString(KEY_SNAPSHOT, null) ?: return emptyList()
        val array = JSONObject(json).optJSONArray("sources") ?: JSONArray()
        return (0 until array.length()).map { array.getJSONObject(it) }
    }

    fun sourceOf(context: Context, widgetId: Int): JSONObject? {
        val chosen = prefs(context).getString(KEY_SOURCE + widgetId, "smart:today")
        val all = sources(context)
        return all.firstOrNull { it.getString("id") == chosen } ?: all.firstOrNull()
    }

    fun choose(context: Context, widgetId: Int, sourceId: String) {
        prefs(context).edit().putString(KEY_SOURCE + widgetId, sourceId).apply()
    }

    fun forget(context: Context, widgetId: Int) {
        prefs(context).edit().remove(KEY_SOURCE + widgetId).apply()
    }

    fun update(context: Context, manager: AppWidgetManager, widgetId: Int) {
        val source = sourceOf(context, widgetId)
        val views = RemoteViews(context.packageName, R.layout.widget_tasks)
        val tasks = source?.optJSONArray("tasks")?.length() ?: 0
        views.setTextViewText(R.id.widget_title, source?.optString("name") ?: "Tasks")
        views.setTextColor(R.id.widget_title, color(source))
        views.setTextColor(R.id.widget_count, color(source))
        views.setTextViewText(R.id.widget_count, if (source == null) "" else "$tasks")

        // The rows: a service hands them out, one adapter per widget.
        val service = Intent(context, TasksWidgetService::class.java)
            .putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widgetId)
        service.data = Uri.parse(service.toUri(Intent.URI_INTENT_SCHEME))
        @Suppress("DEPRECATION")
        views.setRemoteAdapter(R.id.widget_list, service)
        views.setEmptyView(R.id.widget_list, R.id.widget_empty)
        views.setTextViewText(
            R.id.widget_empty,
            source?.optString("empty") ?: context.getString(R.string.widget_open_app),
        )

        // A tap on a row opens its task; on the header, the app.
        val open = Intent(context, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        views.setPendingIntentTemplate(
            R.id.widget_list,
            PendingIntent.getActivity(
                context, widgetId, open,
                // Mutable: each row fills in its task id.
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE,
            ),
        )
        views.setOnClickPendingIntent(
            R.id.widget_header,
            PendingIntent.getActivity(
                context, -widgetId - 1, open,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            ),
        )
        manager.updateAppWidget(widgetId, views)
    }

    fun color(source: JSONObject?): Int = try {
        Color.parseColor(source?.optString("color") ?: "#0A84FF")
    } catch (_: IllegalArgumentException) {
        Color.parseColor("#0A84FF")
    }

    private fun prefs(context: Context) = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
}

class TasksWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        for (id in ids) TasksWidget.update(context, manager, id)
    }

    override fun onDeleted(context: Context, ids: IntArray) {
        for (id in ids) TasksWidget.forget(context, id)
    }
}

/** Hands the rows of one widget to the launcher. */
class TasksWidgetService : RemoteViewsService() {
    override fun onGetViewFactory(intent: Intent): RemoteViewsFactory = Factory(
        applicationContext,
        intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, AppWidgetManager.INVALID_APPWIDGET_ID),
    )

    private class Factory(private val context: Context, private val widgetId: Int) :
        RemoteViewsFactory {
        private var tasks: List<JSONObject> = emptyList()
        private var accent = Color.BLUE

        override fun onCreate() = onDataSetChanged()

        override fun onDataSetChanged() {
            val source = TasksWidget.sourceOf(context, widgetId)
            accent = TasksWidget.color(source)
            val array = source?.optJSONArray("tasks") ?: JSONArray()
            tasks = (0 until array.length()).map { array.getJSONObject(it) }
        }

        override fun getViewAt(position: Int): RemoteViews {
            val task = tasks[position]
            val row = RemoteViews(context.packageName, R.layout.widget_task_row)
            row.setTextViewText(R.id.widget_task_title, task.getString("title"))
            val due = task.optString("due")
            row.setViewVisibility(R.id.widget_task_due, if (due.isEmpty()) View.GONE else View.VISIBLE)
            row.setTextViewText(R.id.widget_task_due, due)
            row.setTextColor(
                R.id.widget_task_due,
                if (task.optBoolean("overdue")) Color.parseColor("#FF3B30")
                else context.getColor(R.color.widget_secondary),
            )
            row.setInt(R.id.widget_task_circle, "setColorFilter", accent)
            row.setOnClickFillInIntent(
                R.id.widget_task_row,
                Intent().putExtra(GeofenceReminders.EXTRA_TASK_ID, task.getString("id")),
            )
            return row
        }

        override fun getCount() = tasks.size
        override fun getLoadingView(): RemoteViews? = null
        override fun getViewTypeCount() = 1
        override fun getItemId(position: Int) = tasks[position].getString("id").hashCode().toLong()
        override fun hasStableIds() = true
        override fun onDestroy() {}
    }
}

/** Asks which list a new widget shows. */
class TasksWidgetConfigureActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val widgetId = intent.getIntExtra(
            AppWidgetManager.EXTRA_APPWIDGET_ID,
            AppWidgetManager.INVALID_APPWIDGET_ID,
        )
        // Backing out without a choice removes the widget again.
        setResult(RESULT_CANCELED, Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widgetId))
        if (widgetId == AppWidgetManager.INVALID_APPWIDGET_ID) {
            finish()
            return
        }
        val sources = TasksWidget.sources(this)
        if (sources.isEmpty()) {
            // Never opened the app: show today's tasks once it has run.
            choose(widgetId, "smart:today")
            return
        }
        setTitle(R.string.widget_choose_list)
        val list = ListView(this)
        list.adapter = ArrayAdapter(
            this,
            android.R.layout.simple_list_item_1,
            sources.map { it.getString("name") },
        )
        list.setOnItemClickListener { _, _, position, _ ->
            choose(widgetId, sources[position].getString("id"))
        }
        setContentView(list)
    }

    private fun choose(widgetId: Int, sourceId: String) {
        TasksWidget.choose(this, widgetId, sourceId)
        TasksWidget.update(this, AppWidgetManager.getInstance(this), widgetId)
        setResult(RESULT_OK, Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widgetId))
        finish()
    }
}
