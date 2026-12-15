#ifndef RUNNER_DATA_LOCK_H_
#define RUNNER_DATA_LOCK_H_

// Makes this process the only one with the database open, until it ends.
//
// The app keeps its tasks in memory and writes them back, so nothing else may
// change them beside it. Waits up to [wait_ms] for whoever has them. Returns
// whether it got the lock.
bool TakeDataLock(int wait_ms);

#endif  // RUNNER_DATA_LOCK_H_
