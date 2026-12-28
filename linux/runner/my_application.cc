#include "my_application.h"

#include <flutter_linux/flutter_linux.h>
#ifdef GDK_WINDOWING_X11
#include <gdk/gdkx.h>
#endif

#include "data_lock.h"
#include "flutter/generated_plugin_registrant.h"

struct _MyApplication {
  GtkApplication parent_instance;
  char** dart_entrypoint_arguments;
  GtkWindow* window;

  // Tasks to open or tick off, for lib/platform/task_link_channel.dart.
  FlMethodChannel* links;
  // Dart only listens once the tasks are loaded; until then the calls wait,
  // method and task in turn.
  gboolean listening;
  GPtrArray* waiting;
};

G_DEFINE_TYPE(MyApplication, my_application, GTK_TYPE_APPLICATION)

// A background sync ends once the app has its bus name (background.cc), a
// task ticked off from a reminder within moments; never load the tasks
// beside either. The limit only outlasts a run that hangs past its own.
static constexpr int kDataWaitMs = 3 * 60 * 1000 + 30 * 1000;

static void send_link(MyApplication* self, const gchar* method,
                      const gchar* task) {
  if (!self->listening) {
    g_ptr_array_add(self->waiting, g_strdup(method));
    g_ptr_array_add(self->waiting, g_strdup(task));
    return;
  }
  g_autoptr(FlValue) argument = fl_value_new_string(task);
  fl_method_channel_invoke_method(self->links, method, argument, nullptr,
                                  nullptr, nullptr);
}

static void links_method_cb(FlMethodChannel* channel, FlMethodCall* call,
                            gpointer user_data) {
  MyApplication* self = MY_APPLICATION(user_data);
  if (g_strcmp0(fl_method_call_get_name(call), "initial") != 0) {
    fl_method_call_respond_not_implemented(call, nullptr);
    return;
  }
  // What the app was started for comes as a call like any later one.
  fl_method_call_respond_success(call, nullptr, nullptr);
  self->listening = TRUE;
  for (guint i = 0; i + 1 < self->waiting->len; i += 2) {
    send_link(self,
              static_cast<const gchar*>(g_ptr_array_index(self->waiting, i)),
              static_cast<const gchar*>(
                  g_ptr_array_index(self->waiting, i + 1)));
  }
  g_ptr_array_set_size(self->waiting, 0);
}

// The reminder agent (agent.cc) asks for these, through a second launch
// with `--open-task` or straight over D-Bus (background.cc).
static void open_task_cb(GSimpleAction* action, GVariant* task,
                         gpointer user_data) {
  send_link(MY_APPLICATION(user_data), "open",
            g_variant_get_string(task, nullptr));
}

static void complete_task_cb(GSimpleAction* action, GVariant* task,
                             gpointer user_data) {
  send_link(MY_APPLICATION(user_data), "complete",
            g_variant_get_string(task, nullptr));
}

// Called when first Flutter frame received.
static void first_frame_cb(MyApplication* self, FlView* view) {
  gtk_widget_show(gtk_widget_get_toplevel(GTK_WIDGET(view)));
}

// Implements GApplication::activate.
static void my_application_activate(GApplication* application) {
  MyApplication* self = MY_APPLICATION(application);
  if (self->window != nullptr) {
    // Launched again. Before the first frame it is about to show by itself.
    if (gtk_widget_get_visible(GTK_WIDGET(self->window))) {
      gtk_window_present(self->window);
    }
    return;
  }
  GtkWindow* window =
      GTK_WINDOW(gtk_application_window_new(GTK_APPLICATION(application)));
  self->window = window;
  g_object_add_weak_pointer(G_OBJECT(window),
                            reinterpret_cast<gpointer*>(&self->window));

  // Use a header bar when running in GNOME as this is the common style used
  // by applications and is the setup most users will be using (e.g. Ubuntu
  // desktop).
  // If running on X and not using GNOME then just use a traditional title bar
  // in case the window manager does more exotic layout, e.g. tiling.
  // If running on Wayland assume the header bar will work (may need changing
  // if future cases occur).
  gboolean use_header_bar = TRUE;
#ifdef GDK_WINDOWING_X11
  GdkScreen* screen = gtk_window_get_screen(window);
  if (GDK_IS_X11_SCREEN(screen)) {
    const gchar* wm_name = gdk_x11_screen_get_window_manager_name(screen);
    if (g_strcmp0(wm_name, "GNOME Shell") != 0) {
      use_header_bar = FALSE;
    }
  }
#endif
  if (use_header_bar) {
    GtkHeaderBar* header_bar = GTK_HEADER_BAR(gtk_header_bar_new());
    gtk_widget_show(GTK_WIDGET(header_bar));
    gtk_header_bar_set_title(header_bar, "Tasks");
    gtk_header_bar_set_show_close_button(header_bar, TRUE);
    gtk_window_set_titlebar(window, GTK_WIDGET(header_bar));
  } else {
    gtk_window_set_title(window, "Tasks");
  }

  gtk_window_set_default_size(window, 1280, 720);

  g_autoptr(FlDartProject) project = fl_dart_project_new();
  fl_dart_project_set_dart_entrypoint_arguments(
      project, self->dart_entrypoint_arguments);

  FlView* view = fl_view_new(project);
  GdkRGBA background_color;
  // Background defaults to black, override it here if necessary, e.g. #00000000
  // for transparent.
  gdk_rgba_parse(&background_color, "#000000");
  fl_view_set_background_color(view, &background_color);
  gtk_widget_show(GTK_WIDGET(view));
  gtk_container_add(GTK_CONTAINER(window), GTK_WIDGET(view));

  // Show the window when Flutter renders.
  // Requires the view to be realized so we can start rendering.
  g_signal_connect_swapped(view, "first-frame", G_CALLBACK(first_frame_cb),
                           self);
  gtk_widget_realize(GTK_WIDGET(view));

  fl_register_plugins(FL_PLUGIN_REGISTRY(view));

  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  self->links = fl_method_channel_new(
      fl_engine_get_binary_messenger(fl_view_get_engine(view)),
      "todo_app/links", FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(self->links, links_method_cb, self,
                                            nullptr);

  gtk_widget_grab_focus(GTK_WIDGET(view));
}

// Implements GApplication::local_command_line.
static gboolean my_application_local_command_line(GApplication* application,
                                                  gchar*** arguments,
                                                  int* exit_status) {
  MyApplication* self = MY_APPLICATION(application);
  // Strip out the first argument as it is the binary name.
  self->dart_entrypoint_arguments = g_strdupv(*arguments + 1);

  g_autoptr(GError) error = nullptr;
  if (!g_application_register(application, nullptr, &error)) {
    g_warning("Failed to register: %s", error->message);
    *exit_status = 1;
    return TRUE;
  }

  // In a second launch both go to the running app, which comes forward.
  const gchar* const* options = self->dart_entrypoint_arguments;
  if (g_strv_length(self->dart_entrypoint_arguments) == 2 &&
      g_strcmp0(options[0], "--open-task") == 0) {
    g_action_group_activate_action(G_ACTION_GROUP(application), "open-task",
                                   g_variant_new_string(options[1]));
  }
  g_application_activate(application);
  *exit_status = 0;

  return TRUE;
}

// Implements GApplication::startup.
static void my_application_startup(GApplication* application) {
  G_APPLICATION_CLASS(my_application_parent_class)->startup(application);

  // Only the first launch gets here, so a second one does not wait for it.
  if (!TakeDataLock(kDataWaitMs)) {
    g_warning("Another process keeps the tasks open");
  }
  const GActionEntry actions[] = {
      {"open-task", open_task_cb, "s", nullptr, nullptr, {0}},
      {"complete-task", complete_task_cb, "s", nullptr, nullptr, {0}},
  };
  g_action_map_add_action_entries(G_ACTION_MAP(application), actions,
                                  G_N_ELEMENTS(actions), application);
}

// Implements GApplication::shutdown.
static void my_application_shutdown(GApplication* application) {
  // MyApplication* self = MY_APPLICATION(object);

  // Perform any actions required at application shutdown.

  G_APPLICATION_CLASS(my_application_parent_class)->shutdown(application);
}

// Implements GObject::dispose.
static void my_application_dispose(GObject* object) {
  MyApplication* self = MY_APPLICATION(object);
  g_clear_pointer(&self->dart_entrypoint_arguments, g_strfreev);
  g_clear_pointer(&self->waiting, g_ptr_array_unref);
  g_clear_object(&self->links);
  G_OBJECT_CLASS(my_application_parent_class)->dispose(object);
}

static void my_application_class_init(MyApplicationClass* klass) {
  G_APPLICATION_CLASS(klass)->activate = my_application_activate;
  G_APPLICATION_CLASS(klass)->local_command_line =
      my_application_local_command_line;
  G_APPLICATION_CLASS(klass)->startup = my_application_startup;
  G_APPLICATION_CLASS(klass)->shutdown = my_application_shutdown;
  G_OBJECT_CLASS(klass)->dispose = my_application_dispose;
}

static void my_application_init(MyApplication* self) {
  self->waiting = g_ptr_array_new_with_free_func(g_free);
}

MyApplication* my_application_new() {
  // Set the program name to the application ID, which helps various systems
  // like GTK and desktop environments map this running application to its
  // corresponding .desktop file. This ensures better integration by allowing
  // the application to be recognized beyond its binary name.
  g_set_prgname(APPLICATION_ID);

  // Unique, so a second launch brings the window forward instead of opening
  // the same database twice.
  return MY_APPLICATION(g_object_new(my_application_get_type(),
                                     "application-id", APPLICATION_ID,
                                     nullptr));
}
