#!/bin/bash
# =============================================================================
# uninstall-battery-alert.sh — Removal of battery-alert
# =============================================================================

INSTALL_DIR="$HOME/.local/bin"
AUTOSTART_FILE="$HOME/.icewm/startup"
SCRIPT_NAME="battery-alert.sh"
INSTALLED_PATH="${INSTALL_DIR}/${SCRIPT_NAME}"

echo "Removing battery-alert..."

# --- Stop the daemon ---

sleep 1
# If still alive — force kill
if pgrep -f "battery-alert.sh" &>/dev/null; then	
    pkill -KILL -9 -f "battery-alert.sh" 2>/dev/null
    sleep 1
fi
# Report the result independently of the kill command
if pgrep -f "battery-alert.sh" &>/dev/null; then
    echo "  WARNING: could not stop the daemon. It may already be stopped, or an error occurred."
else
    echo "  Daemon stopped."
fi

# --- Remove the script ---
if [ -f "$INSTALLED_PATH" ]; then
    rm -f "$INSTALLED_PATH"
    echo "  Script removed: $INSTALLED_PATH"
else
    echo "  Script not found (already removed?): $INSTALLED_PATH"
fi

# --- Remove entry from ~/.icewm/startup ---
if [ -f "$AUTOSTART_FILE" ]; then
    # Remove any line containing a reference to battery-alert
    sed -i '/battery-alert/d' "$AUTOSTART_FILE"
    echo "  Autostart entry removed."
else
    echo "  Autostart file not found: $AUTOSTART_FILE"
fi

# --- Clean up flag files and lockfile ---
rm -f "${XDG_RUNTIME_DIR:-/tmp}/battery_alert_"*
rm -f "${XDG_RUNTIME_DIR:-/tmp}/battery-alert.lock"
echo "  Temporary files cleaned up."

echo "Done. battery-alert has been removed."
