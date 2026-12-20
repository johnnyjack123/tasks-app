package dev.todoapp.todo_app

import android.app.Activity
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.res.ColorStateList
import android.graphics.Color
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.text.SpannableString
import android.text.Spanned
import android.text.style.StrikethroughSpan
import android.view.View
import androidx.annotation.RequiresApi
import android.widget.ArrayAdapter
import android.widget.ListView
import android.widget.RemoteViews
import android.widget.RemoteViewsService
import org.json.JSONArray
import org.json.JSONObject

/**
 * The home-screen widget: the open tasks of one list or smart list, chosen
 * when the widget is placed and again from its name, in a list that
 * scrolls. Its "+" adds a task ([QuickAddActivity]), the circle of a row
 * ticks the task off ([WidgetTickWorker]), and the rest of a row opens it.
 *
 * From Android 12 on, a tick plays out as in the app: the check box fills,
 * the title is struck through, the row stays as long as in the app
 * ([LINGER_MS]), then fades and goes. Before, a ticked row goes at once.
 *
 * The app writes a snapshot of every list whenever its tasks change
 * (lib/features/widget/home_widget.dart); the widget only reads it, so it
 * costs nothing while the app is closed.
 */
object TasksWidget {
    private const val PREFS = "widget"
    private const val KEY_SNAPSHOT = "snapshot"
    private const val KEY_SOURCE = "source_"

    /** Tasks ticked in the widget and still shown, checked: id to when. */
    private const val KEY_COMPLETING = "completing"

    /**
     * Tasks ticked in the widget and gone from it, while the app's
     * snapshots may still have them: id to when.
     */
    private const val KEY_GONE = "gone"

    /** How long a ticked row stays, as in the app (completionLinger). */
    const val LINGER_MS = 800L

    /** How long a ticked row fades after its linger (widget_row_out.xml). */
    private const val FADE_MS = 150L

    /** How long a strike-through takes (widget_strike_*.xml), and a little more. */
    private const val STRIKE_MS = 300L

    /**
     * How long a ticked task stays hidden from snapshots that still have
     * it; one without it ends that sooner. Long enough for the app to tick
     * it off while a sync holds the database.
     */
    private const val GONE_MS = 2 * 60 * 1000L

    private val main = Handler(Looper.getMainLooper())

    /**
     * Rows ticked, or unticked while they lingered, since the last update
     * (Android 12 on): their strike-through plays, or goes back. Only in
     * that update, as a flipper plays it whenever told, and a list binds a
     * row again as it scrolls back into view.
     */
    private val striking = mutableSetOf<String>()
    private val unticked = mutableSetOf<String>()

    /** Stores the app's snapshot and redraws every widget. */
    fun setSnapshot(context: Context, json: String) {
        prefs(context).edit().putString(KEY_SNAPSHOT, json).apply()
        // Ticked tasks the app has ticked off are in its snapshots no more.
        val listed = sources(context)
            .flatMap { source -> taskIds(source) }
            .toSet()
        val gone = stamps(context, KEY_GONE)
        if (gone.keys.retainAll(listed)) setStamps(context, KEY_GONE, gone)
        redraw(context)
    }

    private fun redraw(context: Context) {
        finishStale(context)
        val manager = AppWidgetManager.getInstance(context)
        val ids = manager.getAppWidgetIds(ComponentName(context, TasksWidgetProvider::class.java))
        for (id in ids) update(context, manager, id)
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
            @Suppress("DEPRECATION")
            manager.notifyAppWidgetViewDataChanged(ids, R.id.widget_list)
        } else if (striking.isNotEmpty() || unticked.isNotEmpty()) {
            striking.clear()
            unticked.clear()
            redrawLater(context, STRIKE_MS)
        }
    }

    private fun redrawLater(context: Context, delay: Long) {
        val app = context.applicationContext
        main.postDelayed({ redraw(app) }, delay)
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

    /**
     * The check box of [taskId] was ticked (Android 12 on): the row stays,
     * checked, until [finishCompleting], [LINGER_MS] later. Returns when,
     * which tells this tick from a later one of the same task.
     */
    fun startCompleting(context: Context, taskId: String): Long {
        val now = System.currentTimeMillis()
        val completing = stamps(context, KEY_COMPLETING)
        completing[taskId] = now
        setStamps(context, KEY_COMPLETING, completing)
        striking.add(taskId)
        redraw(context)
        return now
    }

    /** The check box of [taskId] was unticked while its row lingered. */
    fun stopCompleting(context: Context, taskId: String) {
        val completing = stamps(context, KEY_COMPLETING)
        if (completing.remove(taskId) == null) return
        setStamps(context, KEY_COMPLETING, completing)
        striking.remove(taskId)
        unticked.add(taskId)
        redraw(context)
    }

    /**
     * Ends the linger of the tick of [taskId] made at [since], unless it
     * was unticked meanwhile: its row fades, then goes, and an engine of the
     * app's ticks it off in the database, which takes a moment; the
     * snapshot it sends then no longer has it.
     */
    fun finishCompleting(context: Context, taskId: String, since: Long) {
        if (!moveToGone(context, taskId, since)) return
        redraw(context)
        redrawLater(context, FADE_MS)
        WidgetTickWorker.enqueue(context, taskId)
    }

    /** Moves [taskId] from lingering to gone; only the tick made at [since], if given. */
    private fun moveToGone(context: Context, taskId: String, since: Long? = null): Boolean {
        val completing = stamps(context, KEY_COMPLETING)
        val stamp = completing[taskId] ?: return false
        if (since != null && stamp != since) return false
        completing.remove(taskId)
        setStamps(context, KEY_COMPLETING, completing)
        val gone = stamps(context, KEY_GONE)
        gone[taskId] = System.currentTimeMillis()
        setStamps(context, KEY_GONE, gone)
        return true
    }

    /**
     * Ticks done long ago: lingering ones whose end never came, as the
     * process was ended meanwhile, are finished now; hidden ones show
     * again if the app still has them open.
     */
    private fun finishStale(context: Context) {
        val now = System.currentTimeMillis()
        val stale = stamps(context, KEY_COMPLETING)
            .filterValues { now - it > LINGER_MS + 10_000 }
            .keys
        for (taskId in stale) {
            if (moveToGone(context, taskId)) WidgetTickWorker.enqueue(context, taskId)
        }
        // Their rows fade in this update; the next leaves them out.
        if (stale.isNotEmpty()) redrawLater(context, FADE_MS)
        val gone = stamps(context, KEY_GONE)
        if (gone.values.removeAll { now - it > GONE_MS }) setStamps(context, KEY_GONE, gone)
    }

    /**
     * Ticks [taskId] off before Android 12: gone from every widget at once,
     * while an engine of the app's ticks it off in the database, which
     * takes a moment; the snapshot it sends then is the real one.
     */
    fun complete(context: Context, taskId: String) {
        val json = prefs(context).getString(KEY_SNAPSHOT, null)
        if (json != null) {
            val snapshot = JSONObject(json)
            val sources = snapshot.optJSONArray("sources") ?: JSONArray()
            for (i in 0 until sources.length()) {
                val source = sources.getJSONObject(i)
                val tasks = source.optJSONArray("tasks") ?: continue
                val kept = JSONArray()
                for (j in 0 until tasks.length()) {
                    val task = tasks.getJSONObject(j)
                    if (task.getString("id") != taskId) kept.put(task)
                }
                source.put("tasks", kept)
            }
            setSnapshot(context, snapshot.toString())
        }
        WidgetTickWorker.enqueue(context, taskId)
    }

    fun update(context: Context, manager: AppWidgetManager, widgetId: Int) {
        val source = sourceOf(context, widgetId)
        val views = RemoteViews(context.packageName, R.layout.widget_tasks)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            checkRows(context, views, widgetId, source)
        } else {
            serviceRows(context, views, widgetId, source)
        }
        views.setEmptyView(R.id.widget_list, R.id.widget_empty)
        views.setTextViewText(
            R.id.widget_empty,
            source?.optString("empty") ?: context.getString(R.string.widget_open_app),
        )
        header(context, views, widgetId, source)
        manager.updateAppWidget(widgetId, views)
    }

    /** What a row of [checkRows] shows of its task's tick. */
    private enum class Tick {
        /** Not ticked. */
        OPEN,

        /** Ticked just now: the strike-through plays. */
        STRIKING,

        /** Ticked, struck through, for the rest of its linger. */
        LINGERING,

        /** Unticked just now, while it lingered: the strike-through goes back. */
        TAKEN_BACK,

        /** Its linger is over: the row fades, and the next update leaves it out. */
        FADING,
    }

    /**
     * The rows from Android 12 on, handed over with the update. A row keeps
     * its views from one update to the next by its task (stable ids), so
     * what they play goes on, and the list keeps its place as it changes.
     * A list does not animate rows that come or go: when a ticked row has
     * faded and goes, those below move up at once.
     */
    @RequiresApi(Build.VERSION_CODES.S)
    private fun checkRows(context: Context, views: RemoteViews, widgetId: Int, source: JSONObject?) {
        val now = System.currentTimeMillis()
        val completing = stamps(context, KEY_COMPLETING).keys
        val gone = stamps(context, KEY_GONE)
        val accent = color(source)
        val tasks = tasksOf(source)
        val rows = RemoteViews.RemoteCollectionItems.Builder()
            .setHasStableIds(true)
            // Also while there are no rows: a list given more kinds of rows
            // than before gets a new adapter, which scrolls it to the top.
            .setViewTypeCount(1)
        for (task in tasks) {
            val id = task.getString("id")
            val tick = when (id) {
                in completing -> if (id in striking) Tick.STRIKING else Tick.LINGERING
                in gone -> if (now - gone.getValue(id) < FADE_MS) Tick.FADING else continue
                in unticked -> Tick.TAKEN_BACK
                else -> Tick.OPEN
            }
            rows.addItem(id.hashCode().toLong(), checkRow(context, task, accent, tick))
        }
        views.setRemoteAdapter(R.id.widget_list, rows.build())
        // A list has one template for all its rows' taps. A broadcast, so a
        // tick starts nothing; a tap that opens the task starts the app from
        // there (WidgetTickReceiver).
        views.setPendingIntentTemplate(
            R.id.widget_list,
            PendingIntent.getBroadcast(
                context,
                widgetId,
                Intent(context, WidgetTickReceiver::class.java),
                // Mutable: a row fills in its task, the launcher whether the
                // box is checked.
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE,
            ),
        )
        val open = tasks.count { it.getString("id").let { id -> id !in completing && id !in gone } }
        views.setTextViewText(R.id.widget_count, if (source == null) "" else "$open")
    }

    @RequiresApi(Build.VERSION_CODES.S)
    private fun checkRow(context: Context, task: JSONObject, accent: Int, tick: Tick): RemoteViews {
        val id = task.getString("id")
        val title = task.getString("title")
        val ticked = tick == Tick.STRIKING || tick == Tick.LINGERING || tick == Tick.FADING
        val row = RemoteViews(context.packageName, R.layout.widget_task_row_check)
        row.setTextViewText(R.id.widget_task_title, title)
        row.setTextViewText(
            R.id.widget_task_struck,
            SpannableString(title).apply {
                setSpan(StrikethroughSpan(), 0, length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
            },
        )
        // The row's views may have been another row's, ticked or faded, so
        // every row sets what they show. A flipper animates whenever told
        // what to show, even what it shows: told only as a tick plays.
        when (tick) {
            Tick.STRIKING -> {
                // Back first, so it plays even in views struck through.
                row.setDisplayedChild(R.id.widget_task_cover, 0)
                row.setDisplayedChild(R.id.widget_task_unstruck, 0)
                row.setDisplayedChild(R.id.widget_task_cover, 1)
                row.setDisplayedChild(R.id.widget_task_unstruck, 1)
            }
            Tick.TAKEN_BACK -> {
                row.setDisplayedChild(R.id.widget_task_cover, 0)
                row.setDisplayedChild(R.id.widget_task_unstruck, 0)
            }
            Tick.OPEN, Tick.LINGERING, Tick.FADING -> {
                show(row, R.id.widget_task_cover_title, R.id.widget_task_uncovered, !ticked)
                show(row, R.id.widget_task_title, R.id.widget_task_title_gone, !ticked)
            }
        }
        if (tick == Tick.FADING) {
            row.setDisplayedChild(R.id.widget_task_row, 1)
        } else {
            show(row, R.id.widget_task_row_content, R.id.widget_task_row_gone, true)
        }
        due(context, row, task)
        row.setCompoundButtonChecked(R.id.widget_task_check, ticked)
        row.setColorStateList(
            R.id.widget_task_check,
            "setButtonTintList",
            ColorStateList.valueOf(accent),
        )
        row.setContentDescription(
            R.id.widget_task_check,
            context.getString(R.string.widget_complete, title),
        )
        row.setOnCheckedChangeResponse(
            R.id.widget_task_check,
            RemoteViews.RemoteResponse.fromFillInIntent(
                Intent().putExtra(GeofenceReminders.EXTRA_TASK_ID, id),
            ),
        )
        row.setOnClickFillInIntent(
            R.id.widget_task_row,
            Intent().putExtra(GeofenceReminders.EXTRA_TASK_ID, id),
        )
        return row
    }

    /** Shows [first] or else [second], a flipper's two children, without its animations. */
    private fun show(row: RemoteViews, first: Int, second: Int, showFirst: Boolean) {
        row.setViewVisibility(first, if (showFirst) View.VISIBLE else View.GONE)
        row.setViewVisibility(second, if (showFirst) View.GONE else View.VISIBLE)
    }

    /** The rows before Android 12: a service hands them out, one adapter per widget. */
    private fun serviceRows(context: Context, views: RemoteViews, widgetId: Int, source: JSONObject?) {
        val tasks = source?.optJSONArray("tasks")?.length() ?: 0
        views.setTextViewText(R.id.widget_count, if (source == null) "" else "$tasks")
        val service = Intent(context, TasksWidgetService::class.java)
            .putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widgetId)
        service.data = Uri.parse(service.toUri(Intent.URI_INTENT_SCHEME))
        @Suppress("DEPRECATION")
        views.setRemoteAdapter(R.id.widget_list, service)

        // The rows' taps, to open or tick off, go through one activity: a
        // list has one template for all its rows.
        views.setPendingIntentTemplate(
            R.id.widget_list,
            PendingIntent.getActivity(
                context, widgetId,
                Intent(context, WidgetClickActivity::class.java)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                // Mutable: each row fills in what and which task.
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE,
            ),
        )
    }

    /** Above the rows: the list's name, its count's colour, "+". */
    private fun header(context: Context, views: RemoteViews, widgetId: Int, source: JSONObject?) {
        views.setTextViewText(R.id.widget_title, source?.optString("name") ?: "Tasks")
        views.setTextColor(R.id.widget_title, color(source))
        views.setTextColor(R.id.widget_count, color(source))
        views.setInt(R.id.widget_chevron, "setColorFilter", color(source))
        views.setInt(R.id.widget_add, "setColorFilter", color(source))
        // Requests differ per widget by their data, so one widget's
        // intent never stands in for another's.
        val perWidget = Uri.parse("tasks-widget://$widgetId")
        views.setOnClickPendingIntent(
            R.id.widget_choose,
            PendingIntent.getActivity(
                context, widgetId,
                Intent(context, TasksWidgetConfigureActivity::class.java)
                    .setData(perWidget)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    .putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widgetId),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            ),
        )
        views.setOnClickPendingIntent(
            R.id.widget_add,
            PendingIntent.getActivity(
                context, widgetId,
                Intent(context, QuickAddActivity::class.java)
                    .setData(perWidget)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    .putExtra(QuickAddActivity.EXTRA_SOURCE, source?.optString("id") ?: ""),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            ),
        )
        views.setOnClickPendingIntent(
            R.id.widget_count,
            PendingIntent.getActivity(
                context, -widgetId - 1,
                Intent(context, MainActivity::class.java)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            ),
        )
    }

    /** A row's due date, red when overdue. */
    fun due(context: Context, row: RemoteViews, task: JSONObject) {
        val due = task.optString("due")
        row.setViewVisibility(R.id.widget_task_due, if (due.isEmpty()) View.GONE else View.VISIBLE)
        row.setTextViewText(R.id.widget_task_due, due)
        row.setTextColor(
            R.id.widget_task_due,
            if (task.optBoolean("overdue")) Color.parseColor("#FF3B30")
            else context.getColor(R.color.widget_secondary),
        )
    }

    private fun tasksOf(source: JSONObject?): List<JSONObject> {
        val array = source?.optJSONArray("tasks") ?: return emptyList()
        return (0 until array.length()).map { array.getJSONObject(it) }
    }

    private fun taskIds(source: JSONObject) = tasksOf(source).map { it.getString("id") }

    private fun stamps(context: Context, key: String): MutableMap<String, Long> {
        val json = JSONObject(prefs(context).getString(key, null) ?: "{}")
        return json.keys().asSequence().associateWithTo(mutableMapOf()) { json.getLong(it) }
    }

    private fun setStamps(context: Context, key: String, stamps: Map<String, Long>) {
        prefs(context).edit().putString(key, JSONObject(stamps).toString()).apply()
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

/**
 * Where a tap on a row of the widget goes from Android 12 on: a list has
 * one template for its rows' taps. Its check box, ticked or unticked (the
 * launcher has changed the box and runs its animation already), or the
 * rest of the row, which opens the task.
 */
class WidgetTickReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val taskId = intent.getStringExtra(GeofenceReminders.EXTRA_TASK_ID) ?: return
        if (!intent.hasExtra(RemoteViews.EXTRA_CHECKED)) {
            // Android lets this start an activity: the launcher, in front,
            // sent the broadcast just now.
            context.startActivity(
                Intent(context, MainActivity::class.java)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
                    .putExtra(GeofenceReminders.EXTRA_TASK_ID, taskId),
            )
            return
        }
        if (!intent.getBooleanExtra(RemoteViews.EXTRA_CHECKED, true)) {
            TasksWidget.stopCompleting(context, taskId)
            return
        }
        val since = TasksWidget.startCompleting(context, taskId)
        // Not held with goAsync: Android hands an app's receivers one
        // broadcast after the other, the next once the one before has
        // finished, so a second tap that takes the tick back came only after
        // the row had gone. A process ended meanwhile leaves the end to the
        // next update (finishStale).
        val app = context.applicationContext
        Handler(Looper.getMainLooper()).postDelayed(
            { TasksWidget.finishCompleting(app, taskId, since) },
            TasksWidget.LINGER_MS,
        )
    }
}

/** Hands the rows of one widget to the launcher (before Android 12). */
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
            TasksWidget.due(context, row, task)
            row.setInt(R.id.widget_task_circle, "setColorFilter", accent)
            val id = task.getString("id")
            row.setOnClickFillInIntent(
                R.id.widget_task_row,
                Intent().putExtra(GeofenceReminders.EXTRA_TASK_ID, id),
            )
            row.setOnClickFillInIntent(
                R.id.widget_task_check,
                Intent()
                    .putExtra(GeofenceReminders.EXTRA_TASK_ID, id)
                    .putExtra(WidgetClickActivity.EXTRA_COMPLETE, true),
            )
            row.setContentDescription(
                R.id.widget_task_check,
                context.getString(R.string.widget_complete, task.getString("title")),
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

/** Asks which list a widget shows: when it is placed, and from its name. */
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
            android.R.layout.simple_list_item_single_choice,
            sources.map { it.getString("name") },
        )
        list.choiceMode = ListView.CHOICE_MODE_SINGLE
        val current = TasksWidget.sourceOf(this, widgetId)?.optString("id")
        val index = sources.indexOfFirst { it.getString("id") == current }
        if (index >= 0) list.setItemChecked(index, true)
        list.setOnItemClickListener { _, _, position, _ ->
            choose(widgetId, sources[position].getString("id"))
        }
        setContentView(list)
    }

    private fun choose(widgetId: Int, sourceId: String) {
        TasksWidget.choose(this, widgetId, sourceId)
        val manager = AppWidgetManager.getInstance(this)
        TasksWidget.update(this, manager, widgetId)
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
            // The rows of a widget chosen anew come from its existing adapter.
            @Suppress("DEPRECATION")
            manager.notifyAppWidgetViewDataChanged(widgetId, R.id.widget_list)
        }
        setResult(RESULT_OK, Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widgetId))
        finish()
    }
}
