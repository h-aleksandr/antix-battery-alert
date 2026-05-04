# battery-alert — Low Battery Warning Daemon
## for antiX Linux 26 / IceWM

---

## What it does

Runs as a background daemon and monitors the battery charge level.  
When the charge drops **below 8%** while discharging — a warning window appears
at the top center of the screen. At **4%** it repeats with a critical alert.

**Features:**
- Window closes via the × button **or disappears automatically after 10 seconds**
- Respects the **system locale** (ru, uk, de, fr, es, pt, it, pl, tr, zh, ja, en)
- Detects the **IceWM theme** (dark/light) and matches the window colors accordingly
- No alert while charging — only while discharging
- Resets flags when power is connected (ready to warn again on the next discharge)
- Single instance — no duplicate processes

---

## File structure

```
battery-alert/
├── battery-alert.sh                 — main script (daemon)
├── install-battery-alert.sh         — installer
├── uninstall-battery-alert.sh       — uninstaller
└── README.md                        — this file
```

---

## Quick install

```bash
cd battery-alert/
chmod +x install-battery-alert.sh battery-alert.sh uninstall-battery-alert.sh
./install-battery-alert.sh
```

The installer will:
1. Check dependencies (`yad`, `xdpyinfo`) and offer to install them via apt
2. Copy `battery-alert.sh` to `~/.local/bin/`
3. Add the launch line to `~/.icewm/startup`
4. Start the daemon immediately in the current session

---

## Manual install

```bash
# 1. Copy the script
mkdir -p ~/.local/bin
cp battery-alert.sh ~/.local/bin/
chmod +x ~/.local/bin/battery-alert.sh

# 2. Add to IceWM autostart
echo '~/.local/bin/battery-alert.sh &' >> ~/.icewm/startup
chmod +x ~/.icewm/startup

# 3. Start now (or log out and back in)
~/.local/bin/battery-alert.sh &
```

---

## Dependencies

| Package    | Purpose                              | Status in antiX 26         |
|------------|--------------------------------------|----------------------------|
| `yad`      | Dialog windows (primary)             | Installed by default       |
| `xdpyinfo` | Screen resolution detection          | Part of `x11-utils`        |
| `bash`     | Shell                                | Always present             |
| `acpi`     | (optional) for manual diagnostics    | Installed in antiX full    |

If `yad` is not available, the script automatically falls back to `zenity` or `xmessage`.

---

## Adjusting thresholds

Open `battery-alert.sh` and edit the values at the very top:

```bash
THRESHOLD_WARN=8       # First warning (%)
THRESHOLD_CRIT=4       # Critical warning (%)
ALERT_TIMEOUT=10       # Seconds before the window auto-closes
CHECK_INTERVAL=30      # Battery check interval (seconds)
```

---

## How theme detection works

The script reads `~/.icewm/theme`, locates the active theme's `default.theme` file,
and extracts the `ColorNormalBg` value. Perceived brightness is calculated using the
ITU-R BT.709 formula — if brightness is below 128 out of 255, the theme is treated as dark.

Dark theme → dark alert window background (dark red / dark yellow).  
Light theme → light alert window background (pale red / pale yellow).

---

## Supported locales

`ru` (Russian), `uk` (Ukrainian), `de` (German), `fr` (French),
`es` (Spanish), `pt` (Portuguese), `it` (Italian), `pl` (Polish),
`tr` (Turkish), `zh` (Chinese), `ja` (Japanese).

All other locales fall back to English (`en`).

---

## Uninstall

```bash
./uninstall-battery-alert.sh
```

---

## Diagnostics

Check whether the daemon is running:
```bash
pgrep -f battery-alert.sh
```

Check battery level manually:
```bash
cat /sys/class/power_supply/BAT0/capacity
cat /sys/class/power_supply/BAT0/status
# or
acpi -b
```

Test the alert window without waiting for a low charge:
```bash
# Temporarily lower the threshold for testing:
THRESHOLD_WARN=100 ~/.local/bin/battery-alert.sh &
# The alert window should appear within a few seconds
```

---

## How it works internally

```
IceWM startup
    └─► battery-alert.sh (background daemon, loop every 30 sec)
            ├─ find_battery()        → /sys/class/power_supply/BAT*/
            ├─ get_battery_percent() → reads the capacity file
            ├─ is_discharging()      → reads the status file
            ├─ detect_theme_mode()   → parses ~/.icewm/theme → default.theme
            │                           → ColorNormalBg → brightness → dark/light
            ├─ get_messages()        → selects language from $LANG
            ├─ get_theme_colors()    → picks CSS colors
            └─ show_alert()          → yad / zenity / xmessage
```

Semaphore flag files in `$XDG_RUNTIME_DIR` (typically `/run/user/UID/`) prevent
the same alert from appearing more than once. When power is connected the flags
are cleared, so warnings will fire again on the next discharge cycle.

> **Note:** a system restart is recommended after installation.
