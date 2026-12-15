#include "data_lock.h"

#include <fcntl.h>
#include <glib.h>
#include <sys/file.h>

bool TakeDataLock(int wait_ms) {
  g_autofree gchar* path = g_build_filename(
      g_get_user_runtime_dir(), APPLICATION_ID ".lock", nullptr);
  // Never closed: the lock goes with the process, also when it crashes. Not
  // inherited, or a program the app started would keep it.
  const int file = open(path, O_RDWR | O_CREAT | O_CLOEXEC, 0600);
  if (file < 0) {
    g_warning("%s: %s", path, g_strerror(errno));
    return false;
  }
  constexpr int kStepMs = 100;
  for (int waited = 0;; waited += kStepMs) {
    if (flock(file, LOCK_EX | LOCK_NB) == 0) return true;
    if (waited >= wait_ms) {
      close(file);
      return false;
    }
    g_usleep(kStepMs * 1000);
  }
}
