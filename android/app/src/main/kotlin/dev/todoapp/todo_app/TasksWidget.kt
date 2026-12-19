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
import android.os.SystemClock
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
import kotlin.random.Random

/**
 * The home-screen widget: the open tasks of one list or smart list, chosen
 * when the widget is placed and again from its name. Its "+" adds a task
 * ([QuickAddActivity]), the circle of a row ticks the task off
 * ([WidgetTickWorker]), and the rest of a row opens it.
 *
 * From Android 12 on, the rows are the widget's own views rather than a
 * list's, and a tick plays out as in the app: the check box fills, the
 * title is struck through, the row stays as long as in the app
 * ([LINGER_MS]), then fades while the rows below move up. Before, rows
 * come from a list that scrolls, and a ticked one goes at once.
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

    /**
     * How long a ticked task stays hidden from snapshots that still have
     * it; one without it ends that sooner. Long enough for the app to tick
     * it off while a sync holds the database.
     */
    private const val GONE_MS = 2 * 60 * 1000L

    /** At most this many rows: more than any widget shows. */
    private const val MAX_ROWS = 25

    /**
     * How long the rows below a leaving one take to move up: Android's
     * layout animation (LayoutTransition, 300 ms), and a little more.
     * Updates wait until then, as one that adds or removes a row would stop
     * the movement and restart it after a pause.
     */
    const val SETTLE_MS = 350L

    /** The stable id of the empty view above the rows, see [ownRowsOf]. */
    private const val KEY_SPACER = "spacer"

    private val main = Handler(Looper.getMainLooper())

    /** Until when updates wait, in [SystemClock.uptimeMillis]. */
    private var holdUntil = 0L
    private var redrawHeld = false

    /** Whether the next update hides a row whose linger ended. */
    private var hiding = false

    /**
     * Rows unticked while they lingered, since the last update: their
     * strike-through is taken back. Only then, as it plays whenever told.
     */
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
        val wait = holdUntil - SystemClock.uptimeMillis()
        if (wait > 0) {
            if (!redrawHeld) {
                redrawHeld = true
                val app = context.applicationContext
                main.postDelayed({
                    redrawHeld = false
                    redraw(app)
                }, wait)
            }
            return
        }
        finishStale(context)
        val manager = AppWidgetManager.getInstance(context)
        val ids = manager.getAppWidgetIds(ComponentName(context, TasksWidgetProvider::class.java))
        for (id in ids) update(context, manager, id)
        unticked.clear()
        if (hiding) {
            hiding = false
            holdUntil = SystemClock.uptimeMillis() + SETTLE_MS
        }
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
            @Suppress("DEPRECATION")
            manager.notifyAppWidgetViewDataChanged(ids, R.id.widget_list)
        }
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
     * checked, until [finishCompleting], [LINGER_MS] later.
     */
    fun startCompleting(context: Context, taskId: String) {
        val completing = stamps(context, KEY_COMPLETING)
        completing[taskId] = System.currentTimeMillis()
        setStamps(context, KEY_COMPLETING, completing)
        redraw(context)
    }

    /** The check box of [taskId] was unticked while its row lingered. */
    fun stopCompleting(context: Context, taskId: String) {
        val completing = stamps(context, KEY_COMPLETING)
        if (completing.remove(taskId) == null) return
        setStamps(context, KEY_COMPLETING, completing)
        unticked.add(taskId)
        redraw(context)
    }

    /**
     * Ends the linger of [taskId], unless it was unticked meanwhile: its
     * row goes, and an engine of the app's ticks it off in the database,
     * which takes a moment; the snapshot it sends then no longer has it.
     */
    fun finishCompleting(context: Context, taskId: String) {
        if (!moveToGone(context, taskId)) return
        // A new empty view above the rows, see ownRowsOf.
        prefs(context).edit().putInt(KEY_SPACER, Random.nextInt(1, Int.MAX_VALUE)).apply()
        hiding = true
        redraw(context)
        WidgetTickWorker.enqueue(context, taskId)
    }

    private fun moveToGone(context: Context, taskId: String): Boolean {
        val completing = stamps(context, KEY_COMPLETING)
        if (completing.remove(taskId) == null) return false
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
        val gone = stamps(context, KEY_GONE)
        val back = gone.filterValues { now - it > GONE_MS }.keys
        if (back.isEmpty()) return
        gone.keys.removeAll(back)
        setStamps(context, KEY_GONE, gone)
        // Still open in the app after all: shown again, not struck through.
        unticked.addAll(back)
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
        val views = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            ownRowsOf(context, widgetId, source)
        } else {
            scrollingListOf(context, widgetId, source)
        }
        header(context, views, widgetId, source)
        manager.updateAppWidget(widgetId, views)
    }

    /** What a row of [ownRowsOf] shows of its task's tick. */
    private enum class Tick { NONE, TAKEN_BACK, LINGERING, GONE }

    /**
     * The widget with a row of its own per task (Android 12 on). The same
     * layout every time, so the launcher applies an update to the views it
     * has (AppWidgetHostView), and rows keep their views by their stable
     * ids; their layout animates rows that come, go or move
     * (animateLayoutChanges).
     *
     * A ticked row stays after its linger, hidden (GONE) and faded, until
     * the app's snapshots no longer have its task. As it is hidden, an empty
     * view with a new id is put above the rows first: Android sets up how
     * the other rows move for the first change of an update, and for a view
     * added they move at once, while for one hidden or removed they wait
     * until it has faded (LayoutTransition's CHANGE_APPEARING and
     * CHANGE_DISAPPEARING).
     */
    @RequiresApi(Build.VERSION_CODES.S)
    private fun ownRowsOf(context: Context, widgetId: Int, source: JSONObject?): RemoteViews {
        val views = RemoteViews(context.packageName, R.layout.widget_tasks_rows)
        val gone = stamps(context, KEY_GONE).keys
        val completing = stamps(context, KEY_COMPLETING).keys
        val tasks = tasksOf(source)
        val accent = color(source)
        views.removeAllViews(R.id.widget_rows)
        views.addStableView(
            R.id.widget_rows,
            RemoteViews(context.packageName, R.layout.widget_rows_spacer),
            prefs(context).getInt(KEY_SPACER, 0),
        )
        var shown = 0
        for (task in tasks) {
            val id = task.getString("id")
            val tick = when (id) {
                in gone -> Tick.GONE
                in completing -> Tick.LINGERING
                in unticked -> Tick.TAKEN_BACK
                else -> Tick.NONE
            }
            if (tick != Tick.GONE) {
                if (shown == MAX_ROWS) break
                shown++
            }
            views.addStableView(
                R.id.widget_rows,
                checkRow(context, widgetId, task, accent, tick),
                id.hashCode(),
            )
        }
        views.setViewVisibility(R.id.widget_empty, if (shown == 0) View.VISIBLE else View.GONE)
        views.setTextViewText(
            R.id.widget_empty,
            source?.optString("empty") ?: context.getString(R.string.widget_open_app),
        )
        val open = tasks.count { it.getString("id").let { id -> id !in completing && id !in gone } }
        views.setTextViewText(R.id.widget_count, if (source == null) "" else "$open")
        return views
    }

    @RequiresApi(Build.VERSION_CODES.S)
    private fun checkRow(
        context: Context,
        widgetId: Int,
        task: JSONObject,
        accent: Int,
        tick: Tick,
    ): RemoteViews {
        val id = task.getString("id")
        val title = task.getString("title")
        val row = RemoteViews(context.packageName, R.layout.widget_task_row_check)
        row.setTextViewText(R.id.widget_task_title, title)
        row.setTextViewText(
            R.id.widget_task_struck,
            SpannableString(title).apply {
                setSpan(StrikethroughSpan(), 0, length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
            },
        )
        // A flipper animates whenever it is told which child to show, even
        // the one it shows: the strike-through's are told only as it
        // changes. The row's has no animation for its first child.
        when (tick) {
            Tick.LINGERING, Tick.GONE -> {
                row.setDisplayedChild(R.id.widget_task_cover, 1)
                row.setDisplayedChild(R.id.widget_task_unstruck, 1)
            }
            Tick.TAKEN_BACK -> {
                row.setDisplayedChild(R.id.widget_task_cover, 0)
                row.setDisplayedChild(R.id.widget_task_unstruck, 0)
            }
            Tick.NONE -> {}
        }
        val leaving = tick == Tick.GONE
        row.setDisplayedChild(R.id.widget_task_row, if (leaving) 1 else 0)
        row.setViewVisibility(R.id.widget_task_row, if (leaving) View.GONE else View.VISIBLE)
        due(context, row, task)
        row.setCompoundButtonChecked(
            R.id.widget_task_check,
            tick == Tick.LINGERING || tick == Tick.GONE,
        )
        row.setColorStateList(
            R.id.widget_task_check,
            "setButtonTintList",
            ColorStateList.valueOf(accent),
        )
        row.setContentDescription(
            R.id.widget_task_check,
            context.getString(R.string.widget_complete, title),
        )
        // An intent per row and task. The identifier tells them apart
        // without data, which Flutter would take for a route to open.
        val key = "$widgetId:$id"
        row.setOnCheckedChangeResponse(
            R.id.widget_task_check,
            RemoteViews.RemoteResponse.fromPendingIntent(
                PendingIntent.getBroadcast(
                    context,
                    0,
                    Intent(context, WidgetTickReceiver::class.java)
                        .setIdentifier("tick:$key")
                        .putExtra(GeofenceReminders.EXTRA_TASK_ID, id),
                    // Mutable: the launcher adds whether the box is checked.
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE,
                ),
            ),
        )
        row.setOnClickPendingIntent(
            R.id.widget_task_row,
            PendingIntent.getActivity(
                context,
                0,
                Intent(context, MainActivity::class.java)
                    .setIdentifier("open:$key")
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
                    .putExtra(GeofenceReminders.EXTRA_TASK_ID, id),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            ),
        )
        return row
    }

    /** The widget with its tasks in a list that scrolls (before Android 12). */
    private fun scrollingListOf(context: Context, widgetId: Int, source: JSONObject?): RemoteViews {
        val views = RemoteViews(context.packageName, R.layout.widget_tasks)
        val tasks = source?.optJSONArray("tasks")?.length() ?: 0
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
        return views
    }

    /** What both layouts share: the list's name, its count's colour, "+". */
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
 * Where a ticked or unticked check box of a widget row goes (Android 12
 * on). The launcher has checked the box and runs its animation already.
 */
class WidgetTickReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val taskId = intent.getStringExtra(GeofenceReminders.EXTRA_TASK_ID) ?: return
        if (!intent.getBooleanExtra(RemoteViews.EXTRA_CHECKED, true)) {
            TasksWidget.stopCompleting(context, taskId)
            return
        }
        TasksWidget.startCompleting(context, taskId)
        // Keeps the process until the row has gone and the rows below have
        // moved up, with the updates held meanwhile: one without anything
        // running may be ended as soon as this returns. A later tick of the
        // same task, after unticking, is a new linger; this one then finds
        // nothing to finish, or the new one's end early, which is harmless.
        val pending = goAsync()
        val main = Handler(Looper.getMainLooper())
        main.postDelayed({ TasksWidget.finishCompleting(context, taskId) }, TasksWidget.LINGER_MS)
        main.postDelayed(
            { pending.finish() },
            TasksWidget.LINGER_MS + TasksWidget.SETTLE_MS + 100,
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
        // The rows of a widget chosen anew come from its existing adapter.
        @Suppress("DEPRECATION")
        manager.notifyAppWidgetViewDataChanged(widgetId, R.id.widget_list)
        setResult(RESULT_OK, Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widgetId))
        finish()
    }
}
