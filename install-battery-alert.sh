#!/bin/bash
# =============================================================================
# install-battery-alert.sh — Installer for battery-alert on antiX 26 / IceWM
# =============================================================================
set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
INSTALL_DIR="$HOME/.local/bin"
AUTOSTART_FILE="$HOME/.icewm/startup"
SCRIPT_NAME="battery-alert.sh"
INSTALLED_PATH="${INSTALL_DIR}/${SCRIPT_NAME}"

echo "============================================="
echo "  Installing battery-alert for antiX / IceWM"
echo "============================================="
echo ""

# --- 1. Check dependencies ---
echo "[1/4] Checking dependencies..."

MISSING_TOOLS=""
for tool in yad xdpyinfo; do
    if ! command -v "$tool" &>/dev/null; then
        MISSING_TOOLS="$MISSING_TOOLS $tool"
    fi
done

if [ -n "$MISSING_TOOLS" ]; then
    echo "  Missing tools:$MISSING_TOOLS"
    echo "  Installing via apt..."
    sudo apt-get install -y $MISSING_TOOLS
else
    echo "  OK: all dependencies are installed."
fi

# Check that at least one dialog tool is available
if ! command -v yad &>/dev/null && ! command -v zenity &>/dev/null && ! command -v xmessage &>/dev/null; then
    echo "  ERROR: no dialog tool found (yad, zenity, xmessage)."
    echo "  Install yad: sudo apt-get install yad"
    exit 1
fi

# --- 2. Copy the script ---
echo "[2/4] Installing script to ${INSTALL_DIR}..."
mkdir -p "$INSTALL_DIR"
cp "${SCRIPT_DIR}/${SCRIPT_NAME}" "$INSTALLED_PATH"
chmod +x "$INSTALLED_PATH"
echo "  OK: script installed → ${INSTALLED_PATH}"

# --- 3. Add to IceWM autostart ---
echo "[3/4] Configuring IceWM autostart..."

# Make sure the startup file exists
if [ ! -f "$AUTOSTART_FILE" ]; then
    mkdir -p "$HOME/.icewm"
    touch "$AUTOSTART_FILE"
fi

# Skip if an entry already exists
if grep -q "battery-alert" "$AUTOSTART_FILE" 2>/dev/null; then
    echo "  Autostart entry already exists — skipping."
else
    # Append the entry to the end of the startup file
    cat >> "$AUTOSTART_FILE" << EOF

# --- battery-alert: low battery warning daemon ---
${INSTALLED_PATH} &
EOF
    echo "  OK: added to ${AUTOSTART_FILE}"
fi

# Make sure the startup file is executable
chmod +x "$AUTOSTART_FILE"

# --- 4. Start immediately for the current session ---
echo "[4/4] Starting for the current session..."

# Stop a previous instance if running
if pgrep -f "battery-alert.sh" &>/dev/null; then
    echo "  Stopping previous instance..."
    pkill -f "battery-alert.sh" || true
    sleep 1
fi

# Launch the new instance
"$INSTALLED_PATH" &
echo "  OK: battery-alert started (PID $!)"

echo ""
echo "============================================="
echo "  Installation complete!"
echo ""
echo "  • Script:     ${INSTALLED_PATH}"
echo "  • Autostart:  ${AUTOSTART_FILE}"
echo "  • The daemon will start automatically"
echo "    on every IceWM login."
echo "  • Alerts at 8% and 4% battery charge."
echo "============================================="
