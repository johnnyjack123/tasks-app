#include "background.h"

#include <flutter_linux/flutter_linux.h>
#include <gtk/gtk.h>

#include <cstdlib>

#include "data_lock.h"

namespace {

// A run that takes longer has hung; the next one starts fresh.
constexpr guint kLimitSeconds = 3 * 60;

// Runs Dart's `main` with the command line, which tells it what to do
// (lib/main.dart). It ends the process when done.
//
// The engine only starts with a view, and a view only in a window, so there
// is one, which is never shown.
//
// With [yield_to_app], the run ends as soon as the app takes its name on the
// session bus, which it does before it waits for the tasks: both keep them
// in memory and write them back, and the user waits for the app. Ending
// there is no worse than a crash: SQLite's journal rolls back a write cut
// short, and the next sync redoes what the server did not confirm.
int RunDart(int argc, char** argv, bool yield_to_app) {
  if (!gtk_init_check(nullptr, nullptr)) {
    g_printerr("No display\n");
    return EXIT_FAILURE;
  }
  // path_provider names the folder with the tasks after it. Not registered,
  // or it would look like the app itself.
  g_autoptr(GApplication) application =
      g_application_new(APPLICATION_ID, G_APPLICATION_NON_UNIQUE);
  g_application_set_default(application);

  g_autoptr(FlDartProject) project = fl_dart_project_new();
  fl_dart_project_set_dart_entrypoint_arguments(project, argv + 1);
  GtkWidget* window = gtk_window_new(GTK_WINDOW_TOPLEVEL);
  FlView* view = fl_view_new(project);
  gtk_widget_show(GTK_WIDGET(view));
  gtk_container_add(GTK_CONTAINER(window), GTK_WIDGET(view));
  // Starts the engine, as in my_application.cc.
  gtk_widget_realize(GTK_WIDGET(view));

  g_timeout_add_seconds(
      kLimitSeconds,
      [](gpointer) -> gboolean {
        g_printerr("Took too long\n");
        _exit(EXIT_FAILURE);
      },
      nullptr);
  if (yield_to_app) {
    g_bus_watch_name(
        G_BUS_TYPE_SESSION, APPLICATION_ID, G_BUS_NAME_WATCHER_FLAGS_NONE,
        [](GDBusConnection*, const gchar*, const gchar*, gpointer) {
          g_printerr("The app started; leaving it the tasks\n");
          _exit(EXIT_FAILURE);
        },
        nullptr, nullptr, nullptr);
  }
  gtk_main();
  return EXIT_FAILURE;
}

// Whether reading the password would make the keyring ask for its own, out
// of nowhere. Also true without a keyring, where the password is out of
// reach.
bool KeyringIsLocked() {
  constexpr char kSecrets[] = "org.freedesktop.secrets";
  g_autoptr(GError) error = nullptr;
  g_autoptr(GDBusConnection) bus =
      g_bus_get_sync(G_BUS_TYPE_SESSION, nullptr, &error);
  if (!bus) return true;
  g_autoptr(GVariant) alias = g_dbus_connection_call_sync(
      bus, kSecrets, "/org/freedesktop/secrets",
      "org.freedesktop.Secret.Service", "ReadAlias",
      g_variant_new("(s)", "default"), G_VARIANT_TYPE("(o)"),
      G_DBUS_CALL_FLAGS_NONE, -1, nullptr, &error);
  if (!alias) return true;
  const gchar* collection;
  g_variant_get(alias, "(&o)", &collection);
  // No default keyring, so nothing in one either.
  if (g_str_equal(collection, "/")) return true;
  g_autoptr(GVariant) reply = g_dbus_connection_call_sync(
      bus, kSecrets, collection, "org.freedesktop.DBus.Properties", "Get",
      g_variant_new("(ss)", "org.freedesktop.Secret.Collection", "Locked"),
      G_VARIANT_TYPE("(v)"), G_DBUS_CALL_FLAGS_NONE, -1, nullptr, &error);
  if (!reply) return true;
  g_autoptr(GVariant) locked = nullptr;
  g_variant_get(reply, "(v)", &locked);
  return !g_variant_is_of_type(locked, G_VARIANT_TYPE_BOOLEAN) ||
         g_variant_get_boolean(locked);
}

// Hands the task to the running app (my_application.cc); false without one.
bool ForwardToApp(const char* task) {
  g_autoptr(GDBusConnection) bus =
      g_bus_get_sync(G_BUS_TYPE_SESSION, nullptr, nullptr);
  if (!bus) return false;
  // As GApplication makes it from the id.
  g_autofree gchar* path = g_strdup("/" APPLICATION_ID);
  g_strdelimit(path, ".", '/');
  GVariantBuilder parameters;
  g_variant_builder_init(&parameters, G_VARIANT_TYPE("av"));
  g_variant_builder_add(&parameters, "v", g_variant_new_string(task));
  g_autoptr(GVariant) reply = g_dbus_connection_call_sync(
      bus, APPLICATION_ID, path, "org.freedesktop.Application",
      "ActivateAction",
      g_variant_new("(sava{sv})", "complete-task", &parameters, nullptr),
      nullptr, G_DBUS_CALL_FLAGS_NO_AUTO_START, -1, nullptr, nullptr);
  return reply != nullptr;
}

}  // namespace

int RunBackgroundSync(int argc, char** argv) {
  if (!TakeDataLock(0) || KeyringIsLocked()) return EXIT_SUCCESS;
  return RunDart(argc, argv, true);
}

int RunCompleteTask(int argc, char** argv) {
  // A background sync may have the tasks, and the app may start meanwhile;
  // ask again until one of them is free to take it.
  for (int tries = 0; tries < 60; ++tries) {
    if (ForwardToApp(argv[2])) return EXIT_SUCCESS;
    // Not given up for the app: the tick would be lost.
    if (TakeDataLock(1000)) return RunDart(argc, argv, false);
  }
  g_printerr("The tasks stayed in use\n");
  return EXIT_FAILURE;
}
