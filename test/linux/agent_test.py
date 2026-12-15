#!/usr/bin/env python3
"""Tests tasks_agent against a stand-in for the desktop's notifications.

    dbus-run-session -- python3 test/linux/agent_test.py <path to tasks_agent>

Needs PyGObject (python3-gi). Run by .github/workflows/release.yml.
"""

import shutil
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path

from gi.repository import Gio

from desktop import Desktop, spin

AGENT = Path(sys.argv.pop(1)).resolve() if len(sys.argv) > 1 else None


@unittest.skipUnless(AGENT, "pass the path to tasks_agent")
class AgentTest(unittest.TestCase):
    def setUp(self):
        self.folder = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.folder)
        # Looks for the app next to itself.
        self.agent = self.folder / "tasks_agent"
        shutil.copy(AGENT, self.agent)
        self.calls = self.folder / "calls"
        app = self.folder / "todo_app"
        app.write_text(
            "#!/bin/sh\n"
            f'echo "$* token=$XDG_ACTIVATION_TOKEN" >> "{self.calls}"\n'
        )
        app.chmod(0o755)
        self.data = self.folder / "agent"
        self.data.mkdir()
        self.desktop = Desktop()
        # Not self.desktop.stop: a test may replace the service.
        self.addCleanup(lambda: self.desktop.stop())

    def start(self, *options):
        process = subprocess.Popen([self.agent, self.data, *options])

        def stop():
            process.kill()
            process.wait()
            spin(100)

        self.addCleanup(stop)
        return process

    def plan(self, *reminders):
        text = "[labels]\ncomplete=Erledigt\n"
        for number, fields in enumerate(reminders, 1):
            fields = {"title": "Müll", "body": "Privat", **fields}
            fields.setdefault("task", f"task-{number}")
            text += f"\n[reminder {number}]\n"
            text += "".join(f"{key}={value}\n" for key, value in fields.items())
        # As the app writes it, in one go.
        part = self.data / "reminders.ini.part"
        part.write_text(text)
        part.rename(self.data / "reminders.ini")

    def until(self, condition, seconds=5):
        deadline = time.time() + seconds
        while time.time() < deadline:
            if condition():
                return
            spin(20)
        self.fail("waited in vain")

    @staticmethod
    def now(seconds=0):
        return int((time.time() + seconds) * 1000)

    def called(self):
        return self.calls.read_text().splitlines() if self.calls.exists() else []

    def test_shows_what_is_due_and_the_rest_in_time(self):
        due = self.now(2)
        self.plan(
            {"at": self.now(-60), "body": "Privat · Glas & <Papier>"},
            {"at": due, "title": "Später"},
        )
        self.start()
        self.until(lambda: len(self.desktop.shown) == 1)
        first = self.desktop.shown[0]
        self.assertEqual(first["title"], "Müll")
        self.assertEqual(first["body"], "Privat · Glas &amp; &lt;Papier&gt;")
        self.assertEqual(first["actions"], ["default", "", "complete", "Erledigt"])
        self.assertEqual(first["hints"]["desktop-entry"], "dev.todoapp.todo_app")
        self.assertEqual(first["timeout"], 0)

        self.until(lambda: len(self.desktop.shown) == 2)
        late = self.desktop.shown[1]["at"] - due / 1000
        self.assertTrue(0 <= late < 0.5, f"{late} s late")

    def test_a_changed_plan_counts_at_once(self):
        self.start()
        spin(300)
        self.plan({"at": self.now(1)})
        self.until(lambda: len(self.desktop.shown) == 1)

    def test_a_click_opens_the_task_and_the_button_ticks_it_off(self):
        self.plan({"at": self.now(-1)}, {"at": self.now(-1)})
        self.start()
        self.until(lambda: len(self.desktop.shown) == 2)
        self.desktop.emit("ActivationToken", "(us)", 1, "for-the-window")
        self.desktop.emit("ActionInvoked", "(us)", 1, "default")
        self.until(lambda: len(self.called()) == 1)
        self.desktop.emit("ActionInvoked", "(us)", 2, "complete")
        self.until(lambda: len(self.called()) == 2)
        self.assertEqual(
            self.called(),
            [
                "--open-task task-1 token=for-the-window",
                "--complete-task task-2 token=",
            ],
        )
        # Another app's notification.
        self.desktop.emit("ActionInvoked", "(us)", 99, "complete")
        spin(300)
        self.assertEqual(len(self.called()), 2)

    def test_withdraws_what_was_done_or_moved(self):
        self.plan({"at": self.now(-1)}, {"at": self.now(-1)})
        self.start()
        self.until(lambda: len(self.desktop.shown) == 2)
        self.plan({"at": self.now(3600)})
        self.until(lambda: sorted(self.desktop.closed) == [1, 2])

    def test_the_next_date_of_a_repeating_task_replaces_the_last(self):
        self.plan({"at": self.now(-1)})
        self.start()
        self.until(lambda: len(self.desktop.shown) == 1)
        self.plan({"at": self.now(1.5), "follows": "true"})
        self.until(lambda: len(self.desktop.shown) == 2)
        self.assertEqual(self.desktop.shown[1]["replaces"], 1)
        self.assertEqual(self.desktop.closed, [])

    def test_a_restart_does_not_remind_again(self):
        self.plan({"at": self.now(-1)})
        first = self.start()
        self.until(lambda: (self.data / "shown.ini").exists())
        first.kill()
        first.wait()
        spin(100)
        self.start()
        spin(700)
        self.assertEqual(len(self.desktop.shown), 1)

    def test_a_service_that_comes_late_is_told_at_once(self):
        self.desktop.stop()
        self.plan({"at": self.now(-1)})
        agent = self.start()
        spin(500)
        self.assertIsNone(agent.poll())
        self.assertFalse((self.data / "shown.ini").exists())
        self.desktop = Desktop()
        self.until(lambda: len(self.desktop.shown) == 1)

    def test_there_is_only_one(self):
        self.plan({"at": self.now(3600)})
        first = self.start()
        spin(300)
        second = self.start()
        self.until(lambda: second.poll() == 0)
        self.assertIsNone(first.poll())

    def test_syncs_only_while_the_app_is_closed(self):
        (self.data / "sync").touch()
        first = self.start("1")
        self.until(lambda: self.called() == ["--background-sync token="])
        first.kill()
        first.wait()
        self.calls.unlink()

        bus = Gio.bus_get_sync(Gio.BusType.SESSION)
        app = Gio.bus_own_name_on_connection(
            bus, "dev.todoapp.todo_app", Gio.BusNameOwnerFlags.NONE, None, None
        )
        self.addCleanup(Gio.bus_unown_name, app)
        spin(100)
        self.start("1")
        spin(1800)
        self.assertEqual(self.called(), [])

    def test_ends_without_anything_to_wait_for(self):
        agent = self.start()
        self.until(lambda: agent.poll() == 0, seconds=70)


if __name__ == "__main__":
    unittest.main(verbosity=2)
