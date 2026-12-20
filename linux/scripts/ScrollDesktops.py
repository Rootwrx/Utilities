#!/usr/bin/env python3
"""
scroll_desktops.py - KDE Plasma (6) port of ScrollDesktops.ahk

Wheel up = previous virtual desktop, wheel down = next virtual desktop, when:
  1) Alt is held, anywhere (works in fullscreen apps/games too)
  2) the mouse is in one of the screen corners (even over a window)
  3) the mouse is over a panel / taskbar
(KDE already switches desktops when the wheel is over the empty desktop.)

How it works (works on Wayland AND X11):
  - reads/grabs the mouse at the evdev level and re-emits everything through
    uinput, except the wheel events that should switch desktops
  - a tiny KWin QML helper (loaded automatically) reports "cursor is in a
    corner" over D-Bus, because evdev has no absolute cursor position
  - desktop switch = KWin's own "Switch One Desktop to the Left/Right" shortcut

Setup (Arch):
  sudo pacman -S python-evdev python-dbus python-gobject
  sudo usermod -aG input $USER
  echo 'KERNEL=="uinput", GROUP="input", MODE="0660", OPTIONS+="static_node=uinput"' \
      | sudo tee /etc/udev/rules.d/99-uinput.rules
  echo uinput | sudo tee /etc/modules-load.d/uinput.conf
  sudo modprobe uinput; sudo udevadm control --reload; sudo udevadm trigger
  # log out and back in (group change), then:
  python3 scroll_desktops.py
"""

import glob
import shutil
import os
import sys
import time
import signal
import tempfile

import dbus
import dbus.service
import evdev
from dbus.mainloop.glib import DBusGMainLoop
from evdev import UInput, InputDevice, ecodes as e
from gi.repository import GLib

# ---------------- settings ----------------
COOLDOWN_MS = 250   # minimum delay between two switches
CORNER_SIZE = 40    # size (px) of the square corner zones on each monitor
MODIFIER_KEYS = (e.KEY_LEFTALT, e.KEY_RIGHTALT)   # e.g. (e.KEY_LEFTMETA, e.KEY_RIGHTMETA) for Super
PANEL_SCROLL = True # wheel over a panel (taskbar) switches desktops, like the AHK taskbar zone
VERBOSE = False     # True = print corner enter/leave and switches (for debugging)
INVERT = False      # True = wheel up -> next desktop
RESCAN_SECONDS = 2  # how often to look for newly plugged-in devices
# ------------------------------------------

VIRTUAL_PREFIX = "scrolldesktops-"
BUS_NAME = "org.scrolldesktops.Helper"
KWIN_SCRIPT_NAME = "scrolldesktops-corner"

QML = """
import QtQuick
import org.kde.kwin

Item {
    property bool last: false
    property bool panelErr: false
    property var docks: []
    property real lastX: -1
    property real lastY: -1

    DBusCall {
        id: cornerCall
        service: "org.scrolldesktops.Helper"
        path: "/Helper"
        dbusInterface: "org.scrolldesktops.Helper"
        method: "Corner"
    }

    DBusCall {
        id: helloCall
        service: "org.scrolldesktops.Helper"
        path: "/Helper"
        dbusInterface: "org.scrolldesktops.Helper"
        method: "Hello"
    }

    function refreshDocks() {
        try {
            var W = (typeof Workspace.windowList === "function")
                    ? Workspace.windowList() : Workspace.windows;
            var d = [];
            for (var i = 0; i < W.length; i++)
                if (W[i] && W[i].dock) d.push(W[i]);
            if (d.length !== docks.length)
                console.log("scrolldesktops docks: " + d.length);
            docks = d;
        } catch (err) { console.log("scrolldesktops dock refresh failed: " + err); }
    }

    Connections {
        target: Workspace
        function onWindowAdded(w) { dockRefresh.restart(); }
        function onWindowRemoved(w) { dockRefresh.restart(); }
    }

    // debounced, runs after the window properties have settled
    Timer {
        id: dockRefresh
        interval: 300; repeat: false
        onTriggered: refreshDocks()
    }

    // safety net: rescan every 3 s
    Timer {
        interval: 3000; repeat: true; running: true
        onTriggered: refreshDocks()
    }

    Component.onCompleted: {
        console.log("scrolldesktops helper started");
        refreshDocks();
        helloCall.arguments = [];
        helloCall.call();
    }

    function coveredByBigWindow(p, sg) {
        var W = (typeof Workspace.windowList === "function")
                ? Workspace.windowList() : Workspace.windows;
        for (var j = 0; j < W.length; j++) {
            var w = W[j];
            if (!w || w.dock || w.desktopWindow || w.minimized) continue;
            var f = w.frameGeometry;
            if (p.x < f.x || p.x >= f.x + f.width || p.y < f.y || p.y >= f.y + f.height)
                continue;
            var big = w.fullScreen || (sg && f.width >= sg.width && f.height >= sg.height);
            if (!big) continue;
            var here = w.onAllDesktops || !w.desktops || w.desktops.length === 0;
            for (var k = 0; !here && k < w.desktops.length; k++)
                if (w.desktops[k] === Workspace.currentDesktop) here = true;
            if (here) return true;
        }
        return false;
    }

    Timer {
        interval: 60; repeat: true; running: true
        onTriggered: {
            var p = Workspace.cursorPos;
            if (p.x === lastX && p.y === lastY) return;   // cursor did not move
            lastX = p.x; lastY = p.y;
            var S = Workspace.screens;
            var SIZE = %(size)d;
            var inside = false;
            var sg = null;
            for (var i = 0; i < S.length; i++) {
                var g = S[i].geometry;
                if (p.x < g.x || p.x >= g.x + g.width || p.y < g.y || p.y >= g.y + g.height)
                    continue;
                sg = g;
                var nx = (p.x - g.x < SIZE) || (g.x + g.width - 1 - p.x < SIZE);
                var ny = (p.y - g.y < SIZE) || (g.y + g.height - 1 - p.y < SIZE);
                inside = nx && ny;
                break;
            }
            if (!inside && %(panel)s) {
                var onPanel = false;
                for (var d = 0; d < docks.length; d++) {
                    var f = docks[d].frameGeometry;
                    if (p.x >= f.x && p.x < f.x + f.width && p.y >= f.y && p.y < f.y + f.height) {
                        onPanel = true; break;
                    }
                }
                // the expensive full window scan only happens while over a panel
                if (onPanel && !coveredByBigWindow(p, sg)) inside = true;
            }
            if (inside !== last) {
                last = inside;
                cornerCall.arguments = [inside];
                cornerCall.call();
            }
        }
    }
}
"""


class State:
    corner = False
    mods_down = set()
    last_switch = 0.0
    helper_ok = False


class Helper(dbus.service.Object):
    def __init__(self, bus):
        super().__init__(dbus.service.BusName(BUS_NAME, bus), "/Helper")

    @dbus.service.method(BUS_NAME, in_signature="")
    def Hello(self):
        State.helper_ok = True
        print("KWin corner helper connected")

    @dbus.service.method(BUS_NAME, in_signature="b")
    def Corner(self, inside):
        State.corner = bool(inside)
        if VERBOSE:
            print("corner:", State.corner)


def switch_desktop(bus, going_right):
    now = time.monotonic()
    if (now - State.last_switch) * 1000 < COOLDOWN_MS:
        return
    State.last_switch = now
    if VERBOSE:
        print("switch", "right" if going_right else "left")
    name = "Switch One Desktop to the " + ("Right" if going_right else "Left")
    try:
        obj = bus.get_object("org.kde.kglobalaccel", "/component/kwin")
        dbus.Interface(obj, "org.kde.kglobalaccel.Component").invokeShortcut(name)
    except dbus.DBusException as ex:
        print("switch failed:", ex, file=sys.stderr)


KWIN_QML_PATH = ""


def load_kwin_helper(bus):
    global KWIN_QML_PATH
    d = os.path.join(tempfile.gettempdir(), "scrolldesktops-%d" % os.getuid())
    os.makedirs(d, exist_ok=True)
    # KWin caches QML by file path, so use a fresh directory on every start
    # (the file itself must keep a plain name: KWin rejects odd QML filenames)
    for old in glob.glob(os.path.join(d, "run*")):
        shutil.rmtree(old, ignore_errors=True)
    rundir = os.path.join(d, "run%d" % time.time_ns())
    os.makedirs(rundir)
    path = KWIN_QML_PATH = os.path.join(rundir, "corner.qml")
    with open(path, "w") as f:
        f.write(QML % {"size": CORNER_SIZE, "panel": "true" if PANEL_SCROLL else "false"})

    scripting = dbus.Interface(bus.get_object("org.kde.KWin", "/Scripting"),
                               "org.kde.kwin.Scripting")
    for n in (KWIN_SCRIPT_NAME, path):   # remove any stale copy from a previous run
        try:
            scripting.unloadScript(n)
        except dbus.DBusException:
            pass

    sid = None
    for method in ("loadDeclarativeScript", "loadScript"):
        for args in ((path, KWIN_SCRIPT_NAME), (path,)):
            try:
                if len(args) == 2:
                    sid = getattr(scripting, method)(*args, signature="ss")
                else:
                    sid = getattr(scripting, method)(*args, signature="s")
            except (dbus.DBusException, TypeError):
                continue
            if sid is not None and int(sid) >= 0:
                break
            sid = None
        if sid is not None:
            break
    if sid is None:
        sys.exit("could not load the KWin helper script (is KWin running?)")
    print("KWin helper loaded, id", sid)
    try:
        script = bus.get_object("org.kde.KWin", "/Scripting/Script%d" % sid)
        dbus.Interface(script, "org.kde.kwin.Script").run()
    except dbus.DBusException:
        scripting.start()
    return scripting


def main():
    DBusGMainLoop(set_as_default=True)
    bus = dbus.SessionBus()
    helper = Helper(bus)  # keep a reference
    scripting = load_kwin_helper(bus)

    outputs = []          # (dev, ui) of devices currently handled
    known = set()         # event paths already examined (handled or deliberately ignored)
    seen = []
    errors = []
    denied = 0

    IO_WATCH_FLAGS = GLib.IO_IN | GLib.IO_HUP | GLib.IO_ERR | GLib.IO_NVAL
    IO_BAD = GLib.IO_HUP | GLib.IO_ERR | GLib.IO_NVAL

    def should_scroll():
        return bool(State.mods_down) or State.corner

    def drop_device(dev, ui):
        """Release a device that disappeared / errored."""
        State.mods_down.clear()          # avoid a stuck Alt state
        try:
            dev.ungrab()
        except Exception:
            pass
        if ui is not None:
            try:
                ui.close()
            except Exception:
                pass
        try:
            dev.close()
        except Exception:
            pass
        try:
            outputs.remove((dev, ui))
        except ValueError:
            pass
        print("device removed:", dev.name)

    def make_handler(dev, ui, has_lowres=True):
        def on_readable(fd, cond):
            # device vanished: stop watching it, otherwise poll() spins at 100% CPU
            if cond & IO_BAD:
                drop_device(dev, ui)
                return False
            try:
                events = list(dev.read())
            except BlockingIOError:
                return True              # nothing to read right now, keep watching
            except OSError:
                drop_device(dev, ui)     # real error (ENODEV)
                return False

            for ev in events:
                if ev.type == e.EV_KEY and ev.code in MODIFIER_KEYS:
                    if ev.value:
                        State.mods_down.add(ev.code)
                    else:
                        State.mods_down.discard(ev.code)
                if ui is not None:
                    if ev.type == e.EV_REL and ev.code in (e.REL_WHEEL, e.REL_WHEEL_HI_RES) \
                            and should_scroll():
                        trigger = e.REL_WHEEL if has_lowres else e.REL_WHEEL_HI_RES
                        if ev.code == trigger and ev.value != 0:
                            up = ev.value > 0          # wheel up = previous desktop
                            switch_desktop(bus, going_right=(not up) != INVERT)
                        continue                       # swallow the wheel event
                    try:
                        ui.write_event(ev)
                    except OSError:
                        pass
            return True
        return on_readable

    def add_device(path, initial):
        nonlocal denied
        try:
            dev = InputDevice(path)
        except PermissionError:
            if initial:
                denied += 1
            return        # not marked as known: retry on next rescan
        except OSError as ex:
            if initial:
                errors.append("  %s: %s" % (path, ex))
            return        # not marked as known: retry on next rescan

        known.add(path)

        if dev.name.startswith(VIRTUAL_PREFIX):
            dev.close()
            return

        caps = dev.capabilities()
        keys = caps.get(e.EV_KEY, [])
        rels = caps.get(e.EV_REL, [])
        has_lowres = e.REL_WHEEL in rels
        is_mouse = has_lowres or e.REL_WHEEL_HI_RES in rels
        is_kbd = any(k in keys for k in MODIFIER_KEYS)
        seen.append((path, dev.name, is_mouse, is_kbd))
        if not (is_mouse or is_kbd):
            dev.close()
            return

        ui = None
        if is_mouse:
            try:
                ui = UInput.from_device(dev, name=VIRTUAL_PREFIX + dev.name)
                dev.grab()             # we re-emit everything through `ui`
            except OSError as ex:
                print("cannot grab %s: %s" % (dev.name, ex), file=sys.stderr)
                if ui is not None:
                    ui.close()
                dev.close()
                return
        outputs.append((dev, ui))
        GLib.io_add_watch(dev.fd, IO_WATCH_FLAGS, make_handler(dev, ui, has_lowres))
        print(("mouse   " if is_mouse else "keyboard"), dev.name)

    # ---- initial scan ----
    found = sorted(glob.glob('/dev/input/event*'))
    for path in found:
        add_device(path, initial=True)

    if not outputs:
        if denied:
            sys.exit("No permission to read /dev/input/event* (%d devices denied).\n"
                     "Add yourself to the 'input' group and log out/in:\n"
                     "  sudo usermod -aG input $USER\n"
                     "Check with: id -nG   (must list 'input')" % denied)
        lines = ["  %s  %s  wheel=%s alt=%s" % x for x in seen]
        lines.append("evdev found %d event files; open errors:" % len(found))
        lines += errors or ["  (none)"]
        sys.exit("No mouse with a scroll wheel found. Devices seen:\n" + "\n".join(lines)
                 + "\nIf your mouse is missing, check: ls -l /dev/input/ and id -nG")

    # ---- hot-plug: periodically look for new event nodes ----
    def rescan():
        current = set(glob.glob('/dev/input/event*'))
        known.intersection_update(current)     # forget nodes that no longer exist
        for path in sorted(current - known):
            add_device(path, initial=False)
        return True

    GLib.timeout_add_seconds(RESCAN_SECONDS, rescan)

    def check_helper():
        if not State.helper_ok:
            print("WARNING: KWin corner helper did not connect - corners won't work.\n"
                  "See errors with:  journalctl --user -b -g scrolldesktops\n"
                  "or:  journalctl -b -g 'scrolldesktops|qml' --since '2 min ago'",
                  file=sys.stderr)
        return False

    GLib.timeout_add_seconds(3, check_helper)

    loop = GLib.MainLoop()

    def cleanup(*_):
        for dev, ui in list(outputs):
            try:
                dev.ungrab()
            except Exception:
                pass
            if ui is not None:
                try:
                    ui.close()
                except Exception:
                    pass
        try:
            scripting.unloadScript(KWIN_SCRIPT_NAME)
        except Exception:
            pass
        try:
            scripting.unloadScript(KWIN_QML_PATH)
        except Exception:
            pass
        loop.quit()

    signal.signal(signal.SIGINT, cleanup)
    signal.signal(signal.SIGTERM, cleanup)

    print("running - Alt+wheel or wheel in a corner switches desktops (Ctrl+C to quit)")
    loop.run()


if __name__ == "__main__":
    main()
