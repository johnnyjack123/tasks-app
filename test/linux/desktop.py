"""A stand-in for the desktop's notification service, for the tests here."""

import time

from gi.repository import Gio, GLib

INTERFACE = """
<node><interface name="org.freedesktop.Notifications">
  <method name="GetCapabilities"><arg type="as" direction="out"/></method>
  <method name="Notify">
    <arg type="s" direction="in"/><arg type="u" direction="in"/>
    <arg type="s" direction="in"/><arg type="s" direction="in"/>
    <arg type="s" direction="in"/><arg type="as" direction="in"/>
    <arg type="a{sv}" direction="in"/><arg type="i" direction="in"/>
    <arg type="u" direction="out"/>
  </method>
  <method name="CloseNotification"><arg type="u" direction="in"/></method>
</interface></node>
"""


def spin(milliseconds):
    """Lets D-Bus calls in for a while."""
    loop = GLib.MainLoop()
    GLib.timeout_add(milliseconds, loop.quit)
    loop.run()


class Desktop:
    """Shows notifications, as far as the agent can tell."""

    NAME = "org.freedesktop.Notifications"

    def __init__(self):
        self.shown = []
        self.closed = []
        self.bus = Gio.bus_get_sync(Gio.BusType.SESSION)
        self.object = self.bus.register_object(
            "/org/freedesktop/Notifications",
            Gio.DBusNodeInfo.new_for_xml(INTERFACE).interfaces[0],
            self._call,
        )
        self.name = Gio.bus_own_name_on_connection(
            self.bus, self.NAME, Gio.BusNameOwnerFlags.NONE, None, None
        )
        spin(100)

    def stop(self):
        Gio.bus_unown_name(self.name)
        self.bus.unregister_object(self.object)
        spin(100)

    def _call(self, _bus, _sender, _path, _interface, method, args, call):
        if method == "GetCapabilities":
            capabilities = ["actions", "body", "body-markup"]
            call.return_value(GLib.Variant("(as)", (capabilities,)))
        elif method == "Notify":
            _, replaces, _, title, body, actions, hints, timeout = args.unpack()
            notification = dict(
                id=replaces or len(self.shown) + 1,
                replaces=replaces,
                title=title,
                body=body,
                actions=actions,
                hints=hints,
                timeout=timeout,
                at=time.time(),
            )
            self.shown.append(notification)
            call.return_value(GLib.Variant("(u)", (notification["id"],)))
        else:
            self.closed.append(args.unpack()[0])
            call.return_value(None)

    def emit(self, signal, signature, *args):
        self.bus.emit_signal(
            None,
            "/org/freedesktop/Notifications",
            self.NAME,
            signal,
            GLib.Variant(signature, args),
        )
