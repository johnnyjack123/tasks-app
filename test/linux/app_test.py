#!/usr/bin/env python3
"""Runs the built Linux app: reminders and ticking off with it closed.

    xvfb-run dbus-run-session -- \\
        python3 test/linux/app_test.py <bundle directory>

Starts it with an empty home directory. Needs PyGObject (python3-gi). Run by
.github/workflows/release.yml.
"""

import os
import sqlite3
import subprocess
import sys
import tempfile
import time
from datetime import datetime, timedelta
from pathlib import Path

from desktop import Desktop, spin

APP = Path(sys.argv[1]).resolve() / "todo_app"
HOME = Path(tempfile.mkdtemp())
DATA = HOME / ".local/share/dev.todoapp.todo_app"
DATABASE = DATA / "tasks.sqlite"

runtime = HOME / "run"
runtime.mkdir(mode=0o700)
ENVIRONMENT = {
    **os.environ,
    "HOME": str(HOME),
    "XDG_RUNTIME_DIR": str(runtime),
    "XDG_DATA_HOME": str(HOME / ".local/share"),
    "XDG_CONFIG_HOME": str(HOME / ".config"),
    "XDG_CACHE_HOME": str(HOME / ".cache"),
    "GDK_BACKEND": "x11",
    "LIBGL_ALWAYS_SOFTWARE": "1",
}


def step(text):
    print(f"{datetime.now():%H:%M:%S} {text}", flush=True)


def until(condition, what, seconds=60):
    deadline = time.time() + seconds
    while time.time() < deadline:
        result = condition()
        if result:
            return result
        spin(100)
    sys.exit(f"Waited in vain: {what}")


def query(sql, *arguments):
    with sqlite3.connect(DATABASE, timeout=10) as database:
        return database.execute(sql, arguments).fetchall()


def start(*arguments):
    return subprocess.Popen([APP, *arguments], env=ENVIRONMENT)


def run(*arguments):
    """A run that has to end by itself, and well."""
    began = time.time()
    code = start(*arguments).wait(timeout=90)
    step(f"  {' '.join(arguments) or 'second launch'}: {time.time() - began:.1f} s")
    if code != 0:
        sys.exit(f"{arguments} ended with {code}")


def first_list():
    if not DATABASE.exists():
        return None
    try:
        rows = query("select id from lists")
    except sqlite3.OperationalError:
        return None  # Still being created.
    return rows[0][0] if rows else None


def add_task(task, due):
    now = int(time.time() * 1000)
    query(
        "insert into tasks (id, list_id, title, due_date, due_time, sort_order,"
        " created_at, modified_at) values (?, ?, ?, ?, ?, 0, ?, ?)",
        task,
        first_list(),
        f"Test {task}",
        f"{due:%Y-%m-%d}",
        due.hour * 60 + due.minute,
        now,
        now,
    )


def completed(task):
    return query("select completed_at from tasks where id = ?", task)[0][0]


def close(app):
    app.terminate()
    app.wait(timeout=30)


desktop = Desktop()

step("The app starts and creates its database")
app = start()
until(first_list, "a first list")

step("A second launch leaves it to the first")
run()
if app.poll() is not None:
    sys.exit("The first one ended too")
close(app)

step("It plans a reminder for a task")
# Tasks are due on the minute; this one leaves time to start and close the app.
due = (datetime.now() + timedelta(seconds=130)).replace(second=0, microsecond=0)
add_task("closed", due)
app = start()
plan = DATA / "agent/reminders.ini"
until(lambda: plan.exists() and "Test closed" in plan.read_text(), "the plan")
autostart = HOME / ".config/autostart/dev.todoapp.todo_app.agent.desktop"
until(autostart.exists, "the entry to start with the desktop")
close(app)

step(f"It shows at {due:%H:%M}, with the app closed")
until(lambda: desktop.shown, "the notification", seconds=200)
shown = desktop.shown[0]
late = shown["at"] - due.timestamp()
step(f"  {late:.2f} s late: {shown['title']}, {shown['actions']}")
if shown["title"] != "Test closed" or not 0 <= late < 2:
    sys.exit(f"Not as planned: {shown}")

step("Its button ticks the task off without the app")
desktop.emit("ActionInvoked", "(us)", shown["id"], "complete")
until(lambda: completed("closed"), "the tick")
until(lambda: "Test closed" not in plan.read_text(), "the plan without it")

step("A background sync without an account just ends")
run("--background-sync")

step("With the app open, the button goes through it")
add_task("open", datetime.now() + timedelta(days=1))
app = start()
until(lambda: "Test open" in plan.read_text(), "the plan")
run("--complete-task", "open")
until(lambda: completed("open"), "the tick")
run("--open-task", "open")
if app.poll() is not None:
    sys.exit("The app ended")
close(app)
step("All well")
