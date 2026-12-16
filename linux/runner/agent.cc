// What stays of Tasks while its window is closed: shows reminders when they
// are due and starts the background sync, about as Windows' notification
// platform and Task Scheduler do. Linux has nothing for either that works on
// every desktop, so this runs from sign-in on, small and asleep until the
// next reminder. It ends by itself when there is nothing to wait for.
//
//   tasks_agent <directory> [<seconds until the first sync>]
//
// The app writes into the directory (lib/platform/linux_agent.dart):
//   reminders.ini  what to show and when
//   sync           exists while there is an account to sync with
// and the agent itself:
//   shown.ini      what it has shown, so a restart does not show it again
//
// It neither opens the database nor links Flutter. What a click asks for it
// hands to the app next to it, see main.cc.

#include <gio/gio.h>
#include <glib-unix.h>
#include <sys/timerfd.h>
#include <unistd.h>

#include <cstdint>
#include <cstdlib>
#include <map>
#include <string>

namespace {

constexpr char kAgentName[] = APPLICATION_ID ".Agent";
constexpr char kAppName[] = APPLICATION_ID;

constexpr char kNotifications[] = "org.freedesktop.Notifications";
constexpr char kNotificationsPath[] = "/org/freedesktop/Notifications";

constexpr char kPlanFile[] = "reminders.ini";
constexpr char kShownFile[] = "shown.ini";
constexpr char kShownGroup[] = "shown";
constexpr char kSyncFile[] = "sync";

constexpr gint64 kSecond = 1000;
// The network is seldom up at the moment of signing in.
constexpr gint64 kFirstSync = 2 * 60;
constexpr gint64 kSyncEvery = 15 * 60 * kSecond;
// Also how long a notification service that does not answer is left alone.
constexpr gint64 kRetry = 60 * kSecond;
constexpr gint64 kIdleLimit = 60 * kSecond;

struct Reminder {
  gint64 at = 0;  // Milliseconds since the epoch, like every time here.
  std::string task;
  std::string title;
  std::string body;
  // The next date of a repeating task: what is on screen stays until then.
  bool follows = false;
};

struct Shown {
  guint32 notification = 0;
  gint64 at = 0;
  std::string task;
};

struct Agent {
  GMainLoop* loop = nullptr;
  GDBusConnection* bus = nullptr;
  std::string directory;
  std::string app;

  // All three by the reminder's id.
  std::map<std::string, Reminder> plan;
  std::map<std::string, gint64> shown;
  std::map<std::string, Shown> on_screen;

  std::string complete_label;
  bool knows_service = false;
  bool takes_markup = false;
  std::string activation_token;

  int timer = -1;
  guint reload = 0;
  gint64 first_sync = kFirstSync * kSecond;
  gint64 next_sync = 0;
  gint64 retry_at = 0;
  gint64 idle_since = 0;
};

gint64 Now() { return g_get_real_time() / 1000; }

std::string PathOf(const Agent& agent, const char* name) {
  g_autofree gchar* path =
      g_build_filename(agent.directory.c_str(), name, nullptr);
  return path;
}

std::string StringOf(GKeyFile* file, const char* group, const char* key) {
  g_autofree gchar* value = g_key_file_get_string(file, group, key, nullptr);
  return value ? value : "";
}

void LoadPlan(Agent* agent) {
  g_autoptr(GKeyFile) file = g_key_file_new();
  g_autoptr(GError) error = nullptr;
  if (!g_key_file_load_from_file(file, PathOf(*agent, kPlanFile).c_str(),
                                 G_KEY_FILE_NONE, &error)) {
    if (g_error_matches(error, G_FILE_ERROR, G_FILE_ERROR_NOENT)) {
      agent->plan.clear();
    } else {
      g_warning("Reading the reminders: %s", error->message);
    }
    return;
  }
  agent->plan.clear();
  agent->complete_label = StringOf(file, "labels", "complete");
  const std::string prefix = "reminder ";
  g_auto(GStrv) groups = g_key_file_get_groups(file, nullptr);
  for (gchar** group = groups; *group; ++group) {
    if (!g_str_has_prefix(*group, prefix.c_str())) continue;
    Reminder reminder;
    reminder.at = g_key_file_get_int64(file, *group, "at", nullptr);
    reminder.task = StringOf(file, *group, "task");
    reminder.title = StringOf(file, *group, "title");
    reminder.body = StringOf(file, *group, "body");
    reminder.follows =
        g_key_file_get_boolean(file, *group, "follows", nullptr);
    if (reminder.at == 0 || reminder.task.empty()) continue;
    agent->plan[*group + prefix.size()] = reminder;
  }
}

void LoadShown(Agent* agent) {
  g_autoptr(GKeyFile) file = g_key_file_new();
  if (!g_key_file_load_from_file(file, PathOf(*agent, kShownFile).c_str(),
                                 G_KEY_FILE_NONE, nullptr)) {
    return;
  }
  g_auto(GStrv) keys =
      g_key_file_get_keys(file, kShownGroup, nullptr, nullptr);
  for (gchar** key = keys; key && *key; ++key) {
    agent->shown[*key] =
        g_key_file_get_int64(file, kShownGroup, *key, nullptr);
  }
}

void SaveShown(const Agent& agent) {
  g_autoptr(GKeyFile) file = g_key_file_new();
  for (const auto& entry : agent.shown) {
    g_key_file_set_int64(file, kShownGroup, entry.first.c_str(),
                         entry.second);
  }
  g_autoptr(GError) error = nullptr;
  if (!g_key_file_save_to_file(file, PathOf(agent, kShownFile).c_str(),
                               &error)) {
    g_warning("Remembering what was shown: %s", error->message);
  }
}

GVariant* CallNotifications(Agent* agent, const char* method,
                            GVariant* arguments, const char* reply) {
  g_autoptr(GError) error = nullptr;
  GVariant* result = g_dbus_connection_call_sync(
      agent->bus, kNotifications, kNotificationsPath, kNotifications, method,
      arguments, G_VARIANT_TYPE(reply), G_DBUS_CALL_FLAGS_NONE, 10 * 1000,
      nullptr, &error);
  if (!result) g_warning("%s: %s", method, error->message);
  return result;
}

void LearnService(Agent* agent) {
  if (agent->knows_service) return;
  g_autoptr(GVariant) reply =
      CallNotifications(agent, "GetCapabilities", nullptr, "(as)");
  if (!reply) return;
  g_autofree const gchar** capabilities = nullptr;
  g_variant_get(reply, "(^a&s)", &capabilities);
  agent->takes_markup = g_strv_contains(capabilities, "body-markup");
  agent->knows_service = true;
}

void Withdraw(Agent* agent, guint32 notification) {
  g_dbus_connection_call(agent->bus, kNotifications, kNotificationsPath,
                         kNotifications, "CloseNotification",
                         g_variant_new("(u)", notification), nullptr,
                         G_DBUS_CALL_FLAGS_NONE, -1, nullptr, nullptr,
                         nullptr);
}

// Returns whether the notification service took it.
bool Show(Agent* agent, const std::string& id, const Reminder& reminder) {
  LearnService(agent);
  g_autofree gchar* markup =
      agent->takes_markup ? g_markup_escape_text(reminder.body.c_str(), -1)
                          : g_strdup(reminder.body.c_str());

  GVariantBuilder actions;
  g_variant_builder_init(&actions, G_VARIANT_TYPE("as"));
  // "default" is a click on the notification itself.
  g_variant_builder_add(&actions, "s", "default");
  g_variant_builder_add(&actions, "s", "");
  if (!agent->complete_label.empty()) {
    g_variant_builder_add(&actions, "s", "complete");
    g_variant_builder_add(&actions, "s", agent->complete_label.c_str());
  }
  GVariantBuilder hints;
  g_variant_builder_init(&hints, G_VARIANT_TYPE("a{sv}"));
  g_variant_builder_add(&hints, "{sv}", "desktop-entry",
                        g_variant_new_string(kAppName));

  const auto before = agent->on_screen.find(id);
  const guint32 replaces =
      before == agent->on_screen.end() ? 0 : before->second.notification;
  g_autoptr(GVariant) reply = CallNotifications(
      agent, "Notify",
      g_variant_new("(susssasa{sv}i)", "Tasks", replaces, kAppName,
                    reminder.title.c_str(), markup, &actions, &hints,
                    0 /* stays until it is dealt with */),
      "(u)");
  if (!reply) return false;
  Shown shown;
  g_variant_get(reply, "(u)", &shown.notification);
  shown.at = reminder.at;
  shown.task = reminder.task;
  agent->on_screen[id] = shown;
  return true;
}

void StartApp(const Agent& agent, const char* option, const char* task,
              const std::string& activation_token) {
  g_auto(GStrv) environment = g_get_environ();
  if (!activation_token.empty()) {
    // Lets the window come to the front: Wayland gives the focus only to
    // whom the click was meant for. GTK 3 reads the second one.
    environment = g_environ_setenv(environment, "XDG_ACTIVATION_TOKEN",
                                   activation_token.c_str(), TRUE);
    environment = g_environ_setenv(environment, "DESKTOP_STARTUP_ID",
                                   activation_token.c_str(), TRUE);
  }
  const gchar* arguments[] = {agent.app.c_str(), option, task, nullptr};
  g_autoptr(GError) error = nullptr;
  if (!g_spawn_async(nullptr, const_cast<gchar**>(arguments), environment,
                     G_SPAWN_DEFAULT, nullptr, nullptr, nullptr, &error)) {
    g_warning("Starting the app: %s", error->message);
  }
}

bool AppRuns(const Agent& agent) {
  g_autoptr(GVariant) reply = g_dbus_connection_call_sync(
      agent.bus, "org.freedesktop.DBus", "/org/freedesktop/DBus",
      "org.freedesktop.DBus", "NameHasOwner", g_variant_new("(s)", kAppName),
      G_VARIANT_TYPE("(b)"), G_DBUS_CALL_FLAGS_NONE, -1, nullptr, nullptr);
  gboolean runs = FALSE;
  if (reply) g_variant_get(reply, "(b)", &runs);
  return runs;
}

// Wakes the agent at [at], or never for 0. By the wall clock, which unlike
// GLib's timeouts goes on while the computer sleeps, and again when the clock
// is set.
void WakeAt(const Agent& agent, gint64 at) {
  itimerspec when = {};
  when.it_value.tv_sec = at / 1000;
  when.it_value.tv_nsec = (at % 1000) * 1000000;
  if (timerfd_settime(agent.timer, TFD_TIMER_ABSTIME | TFD_TIMER_CANCEL_ON_SET,
                      &when, nullptr) != 0) {
    g_warning("Setting the timer: %s", g_strerror(errno));
  }
}

// Does everything that is due, and sets the timer for what comes next.
void Update(Agent* agent) {
  const gint64 now = Now();
  gint64 next = 0;
  const auto wait_for = [&next](gint64 at) {
    if (next == 0 || at < next) next = at;
  };

  // Ticked off, deleted or moved meanwhile.
  for (auto it = agent->on_screen.begin(); it != agent->on_screen.end();) {
    const auto planned = agent->plan.find(it->first);
    if (planned == agent->plan.end() ||
        (planned->second.at != it->second.at && !planned->second.follows)) {
      Withdraw(agent, it->second.notification);
      it = agent->on_screen.erase(it);
    } else {
      ++it;
    }
  }

  bool remember = false;
  for (auto it = agent->shown.begin(); it != agent->shown.end();) {
    if (agent->plan.count(it->first) == 0) {
      it = agent->shown.erase(it);
      remember = true;
    } else {
      ++it;
    }
  }
  for (const auto& entry : agent->plan) {
    const Reminder& reminder = entry.second;
    if (reminder.at > now) {
      wait_for(reminder.at);
      continue;
    }
    const auto shown = agent->shown.find(entry.first);
    if (shown != agent->shown.end() && shown->second == reminder.at) continue;
    if (agent->retry_at <= now) {
      if (Show(agent, entry.first, reminder)) {
        agent->shown[entry.first] = reminder.at;
        remember = true;
        continue;
      }
      // No notification service yet, as while the desktop is starting.
      agent->retry_at = Now() + kRetry;
    }
    wait_for(agent->retry_at);
  }
  if (remember) SaveShown(*agent);

  if (g_file_test(PathOf(*agent, kSyncFile).c_str(), G_FILE_TEST_EXISTS)) {
    if (agent->next_sync == 0) agent->next_sync = now + agent->first_sync;
    if (agent->next_sync <= now) {
      // The open app syncs by itself.
      if (!AppRuns(*agent)) {
        StartApp(*agent, "--background-sync", nullptr, "");
      }
      agent->next_sync = now + kSyncEvery;
    }
    wait_for(agent->next_sync);
  } else {
    agent->next_sync = 0;
  }

  if (next == 0 && agent->on_screen.empty()) {
    if (agent->idle_since == 0) agent->idle_since = now;
    if (now - agent->idle_since >= kIdleLimit) {
      g_main_loop_quit(agent->loop);
      return;
    }
    wait_for(agent->idle_since + kIdleLimit);
  } else {
    agent->idle_since = 0;
  }
  WakeAt(*agent, next);
}

gboolean OnTimer(gint fd, GIOCondition, gpointer data) {
  uint64_t expirations;
  // Fails with ECANCELED when the clock was set, which is as good a reason to
  // look again.
  const ssize_t size = read(fd, &expirations, sizeof(expirations));
  (void)size;
  Update(static_cast<Agent*>(data));
  return G_SOURCE_CONTINUE;
}

gboolean OnReload(gpointer data) {
  Agent* agent = static_cast<Agent*>(data);
  agent->reload = 0;
  LoadPlan(agent);
  Update(agent);
  return G_SOURCE_REMOVE;
}

void OnDirectoryChanged(GFileMonitor*, GFile* file, GFile*, GFileMonitorEvent,
                        gpointer data) {
  Agent* agent = static_cast<Agent*>(data);
  g_autofree gchar* name = g_file_get_basename(file);
  // Its own, and the temporary file it is written through.
  if (g_str_has_prefix(name, kShownFile)) return;
  if (agent->reload == 0) {
    agent->reload = g_timeout_add(200, OnReload, agent);
  }
}

void OnNotificationSignal(GDBusConnection*, const gchar*, const gchar*,
                          const gchar*, const gchar* signal,
                          GVariant* arguments, gpointer data) {
  Agent* agent = static_cast<Agent*>(data);
  if (g_variant_n_children(arguments) < 1) return;
  g_autoptr(GVariant) first = g_variant_get_child_value(arguments, 0);
  if (!g_variant_is_of_type(first, G_VARIANT_TYPE_UINT32)) return;
  const guint32 notification = g_variant_get_uint32(first);
  auto it = agent->on_screen.begin();
  while (it != agent->on_screen.end() &&
         it->second.notification != notification) {
    ++it;
  }
  if (it == agent->on_screen.end()) return;

  if (g_str_equal(signal, "ActivationToken") &&
      g_variant_is_of_type(arguments, G_VARIANT_TYPE("(us)"))) {
    // Comes just before the ActionInvoked it belongs to.
    const gchar* token;
    g_variant_get_child(arguments, 1, "&s", &token);
    agent->activation_token = token;
  } else if (g_str_equal(signal, "ActionInvoked") &&
             g_variant_is_of_type(arguments, G_VARIANT_TYPE("(us)"))) {
    const gchar* action;
    g_variant_get_child(arguments, 1, "&s", &action);
    const bool complete = g_str_equal(action, "complete");
    StartApp(*agent, complete ? "--complete-task" : "--open-task",
             it->second.task.c_str(), agent->activation_token);
    agent->activation_token.clear();
    // Most services do so by themselves.
    Withdraw(agent, notification);
    agent->on_screen.erase(it);
    Update(agent);
  } else if (g_str_equal(signal, "NotificationClosed")) {
    agent->on_screen.erase(it);
    Update(agent);
  }
}

void OnServiceAppeared(GDBusConnection*, const gchar*, const gchar*,
                       gpointer data) {
  Agent* agent = static_cast<Agent*>(data);
  agent->retry_at = 0;
  Update(agent);
}

void OnServiceVanished(GDBusConnection*, const gchar*, gpointer data) {
  Agent* agent = static_cast<Agent*>(data);
  // Whatever it showed went with it.
  agent->on_screen.clear();
  agent->knows_service = false;
  Update(agent);
}

// Whether this is the only agent of the session.
bool TakeName(GDBusConnection* bus) {
  constexpr guint32 kDoNotQueue = 4;
  constexpr guint32 kPrimaryOwner = 1;
  g_autoptr(GVariant) reply = g_dbus_connection_call_sync(
      bus, "org.freedesktop.DBus", "/org/freedesktop/DBus",
      "org.freedesktop.DBus", "RequestName",
      g_variant_new("(su)", kAgentName, kDoNotQueue), G_VARIANT_TYPE("(u)"),
      G_DBUS_CALL_FLAGS_NONE, -1, nullptr, nullptr);
  guint32 result = 0;
  if (reply) g_variant_get(reply, "(u)", &result);
  return result == kPrimaryOwner;
}

}  // namespace

int main(int argc, char** argv) {
  if (argc != 2 && argc != 3) {
    g_printerr("Usage: %s <directory> [<seconds until the first sync>]\n",
               argv[0]);
    return 2;
  }
  g_autoptr(GError) error = nullptr;
  Agent agent;
  // Ends the process when the session does (exit-on-close).
  agent.bus = g_bus_get_sync(G_BUS_TYPE_SESSION, nullptr, &error);
  if (!agent.bus) {
    g_printerr("No session bus: %s\n", error->message);
    return 1;
  }
  if (!TakeName(agent.bus)) return 0;

  agent.directory = argv[1];
  // Tests do not wait for it.
  // Not atoi: built against a new glibc it needs 2.38, and Debian 12 has 2.36.
  if (argc == 3) {
    agent.first_sync = g_ascii_strtoll(argv[2], nullptr, 10) * kSecond;
  }
  g_autofree gchar* self = g_file_read_link("/proc/self/exe", nullptr);
  g_autofree gchar* folder = g_path_get_dirname(self ? self : argv[0]);
  g_autofree gchar* app = g_build_filename(folder, "todo_app", nullptr);
  agent.app = app;
  agent.loop = g_main_loop_new(nullptr, FALSE);

  agent.timer = timerfd_create(CLOCK_REALTIME, TFD_NONBLOCK | TFD_CLOEXEC);
  if (agent.timer < 0) {
    g_printerr("No timer: %s\n", g_strerror(errno));
    return 1;
  }
  g_unix_fd_add(agent.timer, G_IO_IN, OnTimer, &agent);

  // Watching before reading, so no change falls in between.
  g_autoptr(GFile) directory = g_file_new_for_path(argv[1]);
  g_autoptr(GFileMonitor) monitor = g_file_monitor_directory(
      directory, G_FILE_MONITOR_NONE, nullptr, &error);
  if (!monitor) {
    g_printerr("Cannot watch %s: %s\n", argv[1], error->message);
    return 1;
  }
  g_signal_connect(monitor, "changed", G_CALLBACK(OnDirectoryChanged), &agent);
  g_dbus_connection_signal_subscribe(
      agent.bus, kNotifications, kNotifications, nullptr, kNotificationsPath,
      nullptr, G_DBUS_SIGNAL_FLAGS_NONE, OnNotificationSignal, &agent,
      nullptr);

  LoadShown(&agent);
  LoadPlan(&agent);
  Update(&agent);
  g_bus_watch_name_on_connection(agent.bus, kNotifications,
                                 G_BUS_NAME_WATCHER_FLAGS_NONE,
                                 OnServiceAppeared, OnServiceVanished, &agent,
                                 nullptr);
  g_main_loop_run(agent.loop);
  return 0;
}
