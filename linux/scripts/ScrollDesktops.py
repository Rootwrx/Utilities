#!/usr/bin/env python3
"""
scroll_desktops.py - KDE Plasma (6) port of ScrollDesktops.ahk

Wheel up = previous virtual desktop, wheel down = next virtual desktop, when:
  1) Alt is held, anywhere (works in fullscreen apps/games too)
  2) the mouse is in one of the screen corners (even over a window)
  3) the mouse is over a panel / taskbar
(KDE already switches desktops when the wheel is over the empty desktop.)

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
import struct
import tempfile

import dbus
import dbus.service
import evdev
from dbus.mainloop.glib import DBusGMainLoop
from evdev import UInput, InputDevice, ecodes as e
from gi.repository import GLib

try:                                   # native input_event layout, same as evdev uses
    from evdev.events import event_format as _EVENT_FORMAT
except ImportError:
    _EVENT_FORMAT = None

# ---------------- settings ----------------
COOLDOWN_MS = 250   # minimum delay between two switches
CORNER_SIZE = 40    # size (px) of the square corner zones on each monitor
MODIFIER_KEYS = (e.KEY_LEFTALT, e.KEY_RIGHTALT)
PANEL_SCROLL = True
VERBOSE = False
INVERT = False
RESCAN_SECONDS = 3      # hot-plug rescan (was 2)
EVAL_DEBOUNCE_MS = 50   # max ~20 corner evaluations/s while the cursor moves
# ------------------------------------------

VIRTUAL_PREFIX = "scrolldesktops-"
BUS_NAME = "org.scrolldesktops.Helper"
KWIN_SCRIPT_NAME = "scrolldesktops-corner"

QML = """
import QtQuick
import org.kde.kwin

Item {
    property bool last: false
    property var docks: []        // plain rects {x,y,width,height}
    property var bigWins: []      // cached window info, no QObject reads while moving
    property var popups: []       // launcher, tray popups, menus, KRunner...
    property var screenGeoms: []  // plain rects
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

    function windowList() {
        return (typeof Workspace.windowList === "function")
                ? Workspace.windowList() : Workspace.windows;
    }

    // Open widgets must receive the wheel themselves. Tooltips and OSDs are
    // left out so scrolling still works while they are showing over the panel.
    function isPopup(w) {
        if (w.tooltip || w.onScreenDisplay) return false;
        if (w.appletPopup || w.popupWindow || w.popupMenu || w.dropdownMenu
                || w.comboBox || w.notification || w.criticalNotification)
            return true;
        var cls = String(w.resourceClass);
        if (cls.indexOf("krunner") !== -1) return true;
        // any other plasmashell window (e.g. Application Dashboard)
        return cls.indexOf("plasmashell") !== -1 && !w.dock;
    }

    function overPopup(p) {
        for (var i = 0; i < popups.length; i++) {
            var r = popups[i];
            if (p.x >= r.x && p.x < r.x + r.width && p.y >= r.y && p.y < r.y + r.height)
                return true;
        }
        return false;
    }

    // Rebuild plain-JS caches. Runs on startup, on window/screen changes and every 3 s.
    function refresh() {
        try {
            var S = Workspace.screens, sg = [];
            for (var i = 0; i < S.length; i++) {
                var g = S[i].geometry;
                sg.push({x:g.x, y:g.y, width:g.width, height:g.height});
            }
            screenGeoms = sg;
        } catch (err) { console.log("scrolldesktops screen refresh failed: " + err); }

        try {
            var W = windowList(), d = [], bw = [], pu = [];
            for (var j = 0; j < W.length; j++) {
                var w = W[j];
                if (!w) continue;
                var f = w.frameGeometry;
                var r = {x:f.x, y:f.y, width:f.width, height:f.height};
                if (w.desktopWindow || w.minimized || w.deleted) continue;
                if (isPopup(w)) { pu.push(r); continue; }
                if (w.dock) { d.push(r); continue; }
                bw.push({r:r,
                         full:w.fullScreen,
                         all:w.onAllDesktops || !w.desktops || w.desktops.length === 0,
                         ds:w.desktops || []});
            }
            docks = d;
            bigWins = bw;
            popups = pu;
            lastX = -1;           // a popup may open/close under a still cursor
            evaluate();
        } catch (err) { console.log("scrolldesktops window refresh failed: " + err); }
    }

    Connections {
        target: Workspace
        function onWindowAdded(w) { refresh(); refreshDebounce.restart(); }
        function onWindowRemoved(w) { refresh(); refreshDebounce.restart(); }
    }

    Timer { id: refreshDebounce; interval: 300; repeat: false; onTriggered: refresh() }
    Timer { id: refreshSafety;   interval: 3000; repeat: true; running: true; onTriggered: refresh() }

    // Cursor-driven, debounced: zero work while the pointer is idle.
    Timer { id: evalDebounce; interval: %(debounce)d; repeat: false; onTriggered: evaluate() }
    // Cheap safety net in case the signal is unavailable / stops firing.
    Timer { id: pollSafety; interval: 1000; repeat: true; running: true; onTriggered: evaluate() }

    Component.onCompleted: {
        console.log("scrolldesktops helper started");
        refresh();
        helloCall.arguments = [];
        helloCall.call();

        if (typeof Workspace.cursorPosChanged !== "undefined") {
            try {
                Workspace.cursorPosChanged.connect(function() { evalDebounce.start(); });
                pollSafety.interval = 2000;   // 0.5 eval/s, early-outs on unchanged pos
                console.log("scrolldesktops: using cursorPosChanged signal");
            } catch (err) {
                console.log("scrolldesktops: cursor signal failed, polling: " + err);
            }
        }
        if (typeof Workspace.screensChanged !== "undefined") {
            try { Workspace.screensChanged.connect(refresh); } catch (err) {}
        }
    }

    function coveredByBigWindow(p, sg) {
        var W = bigWins, cur = Workspace.currentDesktop;
        for (var j = 0; j < W.length; j++) {
            var b = W[j], r = b.r;
            if (p.x < r.x || p.x >= r.x + r.width || p.y < r.y || p.y >= r.y + r.height)
                continue;
            if (!b.full && !(sg && r.width >= sg.width && r.height >= sg.height))
                continue;
            if (b.all) return true;
            for (var k = 0; k < b.ds.length; k++)
                if (b.ds[k] === cur) return true;
        }
        return false;
    }

    function evaluate() {
        var p = Workspace.cursorPos;
        if (p.x === lastX && p.y === lastY) return;   // cursor did not move
        lastX = p.x; lastY = p.y;

        var SIZE = %(size)d, inside = false, sg = null, G = screenGeoms;
        for (var i = 0; i < G.length; i++) {
            var g = G[i];
            if (p.x < g.x || p.x >= g.x + g.width || p.y < g.y || p.y >= g.y + g.height)
                continue;
            sg = g;
            var nearLeft = p.x - g.x < SIZE;
            var nearRight = g.x + g.width - 1 - p.x < SIZE;
            var nearTop = p.y - g.y < SIZE;
            var nearBottom = g.y + g.height - 1 - p.y < SIZE;

            // Entire top edge, plus the two bottom corners.
            inside = nearTop || (nearBottom && (nearLeft || nearRight));
            break;
        }
        if (!inside && %(panel)s) {
            var onPanel = false, D = docks;
            for (var d = 0; d < D.length; d++) {
                var f = D[d];
                if (p.x >= f.x && p.x < f.x + f.width && p.y >= f.y && p.y < f.y + f.height) {
                    onPanel = true; break;
                }
            }
            // full window scan only while over a panel, and only against cached data
            if (onPanel && !coveredByBigWindow(p, sg)) inside = true;
        }
        if (inside && overPopup(p)) inside = false;
        if (inside !== last) {
            last = inside;
            cornerCall.arguments = [inside];
            cornerCall.call();      // D-Bus traffic only on enter/leave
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


_accel = None   # cached org.kde.kglobalaccel.Component proxy

def switch_desktop(bus, going_right):
    global _accel
    now = time.monotonic()
    if (now - State.last_switch) * 1000 < COOLDOWN_MS:
        return
    State.last_switch = now
    if VERBOSE:
        print("switch", "right" if going_right else "left")
    name = "Switch One Desktop to the " + ("Right" if going_right else "Left")
    try:
        if _accel is None:
            obj = bus.get_object("org.kde.kglobalaccel", "/component/kwin")
            _accel = dbus.Interface(obj, "org.kde.kglobalaccel.Component")
        _accel.invokeShortcut(name)
    except dbus.DBusException as ex:
        _accel = None                 # service restarted -> re-resolve next time
        print("switch failed:", ex, file=sys.stderr)


KWIN_QML_PATH = ""

def load_kwin_helper(bus):
    global KWIN_QML_PATH
    d = os.path.join(tempfile.gettempdir(), "scrolldesktops-%d" % os.getuid())
    os.makedirs(d, exist_ok=True)
    for old in glob.glob(os.path.join(d, "run*")):
        shutil.rmtree(old, ignore_errors=True)
    rundir = os.path.join(d, "run%d" % time.time_ns())
    os.makedirs(rundir)
    path = KWIN_QML_PATH = os.path.join(rundir, "corner.qml")
    with open(path, "w") as f:
        f.write(QML % {
            "size": CORNER_SIZE,
            "panel": "true" if PANEL_SCROLL else "false",
            "debounce": EVAL_DEBOUNCE_MS,
        })

    scripting = dbus.Interface(bus.get_object("org.kde.KWin", "/Scripting"),
                               "org.kde.kwin.Scripting")
    for n in (KWIN_SCRIPT_NAME, path):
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


def event_nodes():
    """Cheaper than glob.glob (no fnmatch compile). /dev/input/event* are char devs."""
    try:
        with os.scandir("/dev/input") as it:
            return sorted("/dev/input/" + ent.name for ent in it
                          if ent.name.startswith("event"))
    except OSError:
        return sorted(glob.glob("/dev/input/event*"))


def flush_events(ui, events):
    """One write() per batch instead of one per InputEvent. False = uinput gone."""
    if not events:
        return True
    if _EVENT_FORMAT is not None:
        try:
            fd = ui.fd
        except AttributeError:
            fd = ui.fileno()
        try:
            blob = b"".join(
                struct.pack(_EVENT_FORMAT, ev.sec, ev.usec, ev.type, ev.code, ev.value)
                for ev in events
            )
            mv = memoryview(blob)
            while mv:
                n = os.write(fd, mv)
                if n <= 0:
                    return False
                mv = mv[n:]
            return True
        except OSError:
            return False
        except (struct.error, TypeError, AttributeError, ValueError):
            pass                      # fall back to the safe per-event API
    for ev in events:
        try:
            ui.write_event(ev)
        except OSError:
            return False
    return True


def main():
    DBusGMainLoop(set_as_default=True)
    bus = dbus.SessionBus()
    helper = Helper(bus)              # keep a reference
    scripting = load_kwin_helper(bus)

    outputs = []                     # (dev, ui) currently handled
    known = set()                    # event paths already examined
    seen, errors, denied = [], [], 0

    IO_WATCH_FLAGS = GLib.IO_IN | GLib.IO_HUP | GLib.IO_ERR | GLib.IO_NVAL
    IO_BAD = GLib.IO_HUP | GLib.IO_ERR | GLib.IO_NVAL

    def should_scroll():
        return bool(State.mods_down) or State.corner

    def drop_device(dev, ui):
        State.mods_down.clear()      # avoid a stuck Alt state
        try: dev.ungrab()
        except Exception: pass
        if ui is not None:
            try: ui.close()
            except Exception: pass
        try: dev.close()
        except Exception: pass
        try: outputs.remove((dev, ui))
        except ValueError: pass
        print("device removed:", dev.name)

    def make_handler(dev, ui, has_lowres=True):
        def on_readable(fd, cond):
            if cond & IO_BAD:         # stops the 100% CPU poll() spin
                drop_device(dev, ui)
                return False

            forward = []              # only allocated for mice
            try:
                for ev in dev.read():
                    if ev.type == e.EV_KEY and ev.code in MODIFIER_KEYS:
                        if ev.value:
                            State.mods_down.add(ev.code)
                        else:
                            State.mods_down.discard(ev.code)
                    if ui is None:
                        continue      # keyboard: no forwarding, no allocation
                    if ev.type == e.EV_REL and ev.code in (e.REL_WHEEL, e.REL_WHEEL_HI_RES) \
                            and should_scroll():
                        trigger = e.REL_WHEEL if has_lowres else e.REL_WHEEL_HI_RES
                        if ev.code == trigger and ev.value != 0:
                            up = ev.value > 0
                            switch_desktop(bus, going_right=(not up) != INVERT)
                        continue      # swallow the wheel event
                    forward.append(ev)
            except BlockingIOError:
                return True           # spurious wakeup, keep watching
            except OSError:
                drop_device(dev, ui)
                return False

            if ui is not None and not flush_events(ui, forward):
                drop_device(dev, ui)
                return False
            return True
        return on_readable

    def add_device(path, initial):
        nonlocal denied
        try:
            dev = InputDevice(path)
        except PermissionError:
            if initial: denied += 1
            return                    # retry on next rescan (udev may not be done)
        except OSError as ex:
            if initial: errors.append("  %s: %s" % (path, ex))
            return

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
        if initial:
            seen.append((path, dev.name, is_mouse, is_kbd))
        if not (is_mouse or is_kbd):
            dev.close()
            return

        ui = None
        if is_mouse:
            try:
                ui = UInput.from_device(dev, name=VIRTUAL_PREFIX + dev.name)
                dev.grab()
            except OSError as ex:
                print("cannot grab %s: %s" % (dev.name, ex), file=sys.stderr)
                if ui is not None: ui.close()
                dev.close()
                return
        outputs.append((dev, ui))
        GLib.io_add_watch(dev.fd, IO_WATCH_FLAGS, make_handler(dev, ui, has_lowres))
        print(("mouse   " if is_mouse else "keyboard"), dev.name)

    # ---- initial scan ----
    found = event_nodes()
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

    def rescan():
        current = set(event_nodes())
        known.intersection_update(current)
        for path in sorted(current - known):
            add_device(path, initial=False)
        return True

    GLib.timeout_add_seconds(RESCAN_SECONDS, rescan)

    def check_helper():
        if not State.helper_ok:
            print("WARNING: KWin corner helper did not connect - corners won't work.\n"
                  "See errors with:  journalctl --user -b -g scrolldesktops",
                  file=sys.stderr)
        return False

    GLib.timeout_add_seconds(3, check_helper)

    loop = GLib.MainLoop()

    def cleanup(*_):
        for dev, ui in list(outputs):
            try: dev.ungrab()
            except Exception: pass
            if ui is not None:
                try: ui.close()
                except Exception: pass
        for n in (KWIN_SCRIPT_NAME, KWIN_QML_PATH):
            try: scripting.unloadScript(n)
            except Exception: pass
        loop.quit()

    signal.signal(signal.SIGINT, cleanup)
    signal.signal(signal.SIGTERM, cleanup)
    print("running - Alt+wheel or wheel in a corner switches desktops (Ctrl+C to quit)")
    loop.run()


if __name__ == "__main__":
    main()
