#include <cstring>

#include "background.h"
#include "my_application.h"

int main(int argc, char** argv) {
  // tasks_agent starts these (agent.cc).
  if (argc == 2 && strcmp(argv[1], "--background-sync") == 0) {
    return RunBackgroundSync(argc, argv);
  }
  if (argc == 3 && strcmp(argv[1], "--complete-task") == 0) {
    return RunCompleteTask(argc, argv);
  }
  g_autoptr(MyApplication) app = my_application_new();
  return g_application_run(G_APPLICATION(app), argc, argv);
}
