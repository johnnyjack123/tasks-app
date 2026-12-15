#ifndef RUNNER_BACKGROUND_H_
#define RUNNER_BACKGROUND_H_

// Runs of the app without its window. Both return the process' exit code.

// `--background-sync`: syncs once, unless the app has the tasks and does so
// itself.
int RunBackgroundSync(int argc, char** argv);

// `--complete-task <id>`: ticks a task off for the button of its reminder,
// through the app where it runs.
int RunCompleteTask(int argc, char** argv);

#endif  // RUNNER_BACKGROUND_H_
