# ScrollDesktops (KDE Plasma 6, Arch Linux)

Switch virtual desktops with the mouse wheel:

- **Alt + wheel**, anywhere (also in fullscreen apps and games)
- **Wheel in a screen corner**, even over a window
- **Wheel over the panel** (taskbar)

Wheel up = previous desktop, wheel down = next desktop.
(KDE already switches desktops when the wheel is over the empty desktop.)

Works on Wayland and X11. Tested on Plasma 6.8 / Arch.

## Requirements

- Arch Linux with KDE Plasma 6
- At least 2 virtual desktops (System Settings → Workspace Behavior → Virtual Desktops)

## Install

### 1. Packages

```bash
sudo pacman -S python-evdev python-dbus python-gobject
```

### 2. Permissions

The script reads your mouse from `/dev/input` and forwards it through `/dev/uinput`,
so your user needs access to both.

```bash
sudo usermod -aG input $USER

echo 'KERNEL=="uinput", GROUP="input", MODE="0660", OPTIONS+="static_node=uinput"' \
    | sudo tee /etc/udev/rules.d/99-uinput.rules

echo uinput | sudo tee /etc/modules-load.d/uinput.conf

sudo modprobe uinput
sudo udevadm control --reload
sudo udevadm trigger
```

**Reboot** (a plain logout is often not enough). Afterwards `id -nG` must list `input`.

Quick test without rebooting (lasts until the next reboot):

```bash
sudo setfacl -m u:$USER:rw /dev/input/event* /dev/uinput
```

## Run

```bash
python ScrollDesktops.py
```

You should see:

```
mouse    <your mouse>
keyboard <your keyboard>
KWin corner helper connected
```

Stop it with `Ctrl+C`.

## Run in the background

Once:

```bash
nohup python ~/Scripts/ScrollDesktops.py >/dev/null 2>&1 &
disown
```

Stop: `pkill -f ScrollDesktops.py`

## Start automatically at login

Edit the path in `ExecStart` if your script is somewhere else.

```bash
mkdir -p ~/.config/systemd/user
cat > ~/.config/systemd/user/scrolldesktops.service <<'EOF'
[Unit]
Description=Scroll desktops
After=graphical-session.target

[Service]
ExecStart=/usr/bin/python %h/Scripts/ScrollDesktops.py
Restart=on-failure
RestartSec=3

[Install]
WantedBy=graphical-session.target
EOF

systemctl --user daemon-reload
systemctl --user enable --now scrolldesktops
```

| Task | Command |
|---|---|
| Status | `systemctl --user status scrolldesktops` |
| Logs | `journalctl --user -u scrolldesktops -f` |
| Restart (after editing) | `systemctl --user restart scrolldesktops` |
| Disable | `systemctl --user disable --now scrolldesktops` |

## Settings

At the top of the script:

| Setting | Default | Meaning |
|---|---|---|
| `COOLDOWN_MS` | `250` | Minimum delay between two switches |
| `CORNER_SIZE` | `40` | Size (px) of each corner zone |
| `MODIFIER_KEYS` | Alt | Use `KEY_LEFTMETA`/`KEY_RIGHTMETA` for Super |
| `PANEL_SCROLL` | `True` | Wheel over the panel switches desktops |
| `INVERT` | `False` | Reverse the direction |
| `VERBOSE` | `False` | Print debug info (corner enter/leave, switches) |

Restart the script after changing a setting.

## Troubleshooting

| Problem | Fix |
|---|---|
| "No permission to read /dev/input/event*" | You're not in the `input` group yet. Run `id -nG`; if `input` is missing, reboot. |
| "No mouse with a scroll wheel found" | Same cause, or you're inside a container. Run it from a normal terminal. |
| Alt works but corners/panel don't | Look for the "KWin corner helper did not connect" warning, then check: `journalctl --user -b --since "3 min ago" --no-pager -o cat \| grep -i -E "corner.qml\|scrolldesktops"` |
| Nothing switches | Make sure you have at least 2 virtual desktops. |
| New mouse not detected | Restart the script (devices are read at startup). |
| Menu bar pops up when releasing Alt | Use Super as the modifier (`MODIFIER_KEYS`). |

If the script crashes, your mouse is not left frozen: the kernel releases the grab automatically.
