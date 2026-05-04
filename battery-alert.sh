#!/bin/bash
# =============================================================================
# battery-alert.sh — Low battery warning daemon
# for antiX Linux 26 with IceWM window manager
#
# Installation: see README in the same directory
# Author: antiX developer
# Version: 1.0.0
# =============================================================================

# --- Battery level thresholds (percent) ---
THRESHOLD_WARN=8       # First warning
THRESHOLD_CRIT=4       # Critical warning
ALERT_TIMEOUT=10       # Seconds before the alert window auto-closes
CHECK_INTERVAL=30      # Battery check interval (seconds)

# --- Semaphore files to prevent repeated alerts ---
RUNTIME_DIR="${XDG_RUNTIME_DIR:-/tmp}"
FLAG_WARN="${RUNTIME_DIR}/battery_alert_warn_sent"
FLAG_CRIT="${RUNTIME_DIR}/battery_alert_crit_sent"

# =============================================================================
# POWER SOURCE DETECTION
# =============================================================================
find_battery() {
    local bat
    # Look for the first available battery in /sys/class/power_supply
    for bat in /sys/class/power_supply/BAT* /sys/class/power_supply/CMB*; do
        if [ -f "${bat}/capacity" ] && [ -f "${bat}/status" ]; then
            echo "$bat"
            return 0
        fi
    done
    return 1
}

get_battery_percent() {
    local bat="$1"
    cat "${bat}/capacity" 2>/dev/null || echo "100"
}

is_discharging() {
    local bat="$1"
    local status
    status=$(cat "${bat}/status" 2>/dev/null)
    # Discharging if status is "Discharging" (not "Charging", "Full", etc.)
    [[ "$status" == "Discharging" ]] && return 0
    return 1
}

# =============================================================================
# ICEWM THEME DETECTION (DARK / LIGHT)
# =============================================================================
detect_theme_mode() {
    # ~/.icewm/theme contains a line like:
    #   Theme="ThemeName/default.theme"
    # We locate the theme file and read ColorNormalBg from it

    local theme_file="$HOME/.icewm/theme"
    local theme_name bg_color r g b brightness

    # Read the theme name
    if [ ! -f "$theme_file" ]; then
        echo "light"
        return
    fi

    theme_name=$(grep -m1 '^Theme=' "$theme_file" | sed 's/Theme=//; s/"//g; s|/.*||')

    # Search for the theme file (user directory first, then system-wide)
    local theme_path=""
    for dir in "$HOME/.icewm/themes" "/usr/share/icewm/themes"; do
        if [ -f "${dir}/${theme_name}/default.theme" ]; then
            theme_path="${dir}/${theme_name}/default.theme"
            break
        fi
    done

    if [ -z "$theme_path" ]; then
        echo "light"
        return
    fi

    # Extract ColorNormalBg (background color of the panel/windows)
    bg_color=$(grep -m1 'ColorNormalBg\s*=' "$theme_path" 2>/dev/null \
        | sed 's/.*=\s*//; s/"//g; s/\s*$//')

    if [ -z "$bg_color" ]; then
        echo "light"
        return
    fi

    # Parse the color value. Supported formats: #RRGGBB, rgb:RR/GG/BB
    if [[ "$bg_color" =~ ^#([0-9A-Fa-f]{2})([0-9A-Fa-f]{2})([0-9A-Fa-f]{2}) ]]; then
        r=$((16#${BASH_REMATCH[1]}))
        g=$((16#${BASH_REMATCH[2]}))
        b=$((16#${BASH_REMATCH[3]}))
    elif [[ "$bg_color" =~ ^rgb:([0-9A-Fa-f]+)/([0-9A-Fa-f]+)/([0-9A-Fa-f]+) ]]; then
        # IceWM uses rgb:RR/GG/BB format (8-bit or 16-bit hex)
        local rh="${BASH_REMATCH[1]}" gh="${BASH_REMATCH[2]}" bh="${BASH_REMATCH[3]}"
        # Normalize to 8-bit by taking the first 2 hex characters
        r=$((16#${rh:0:2}))
        g=$((16#${gh:0:2}))
        b=$((16#${bh:0:2}))
    else
        # Unrecognized color format — fall back to light theme
        echo "light"
        return
    fi

    # Perceived brightness formula (ITU-R BT.709)
    brightness=$(( (r * 2126 + g * 7152 + b * 722) / 10000 ))

    if [ "$brightness" -lt 128 ]; then
        echo "dark"
    else
        echo "light"
    fi
}

# =============================================================================
# MESSAGE LOCALIZATION
# =============================================================================
get_messages() {
    local level="$1"   # "warn" or "crit"
    local percent="$2"

    # Determine the language from environment variables
    local lang="${LANG:-en_US.UTF-8}"
    local lang_code="${lang%%_*}"   # Extract first 2 chars: "ru", "uk", "de", etc.

    # Select message strings based on the language code
    case "$lang_code" in
        ru)
            ALERT_TITLE="⚠ Предупреждение о батарее"
            if [ "$level" = "crit" ]; then
                ALERT_TEXT="КРИТИЧЕСКИЙ УРОВЕНЬ ЗАРЯДА: ${percent}%\n\nПодключитесь к электросети немедленно\nили смените батарею!\n\nКомпьютер может выключиться в любой момент."
            else
                ALERT_TEXT="Низкий заряд батареи: ${percent}%\n\nПожалуйста, подключитесь к электросети\nили смените батарею."
            fi
            BTN_CLOSE="Закрыть"
            ;;
        uk)
            ALERT_TITLE="⚠ Попередження про батарею"
            if [ "$level" = "crit" ]; then
                ALERT_TEXT="КРИТИЧНИЙ РІВЕНЬ ЗАРЯДУ: ${percent}%\n\nПідключіться до електромережі негайно\nабо замініть батарею!\n\nКомп'ютер може вимкнутися будь-якої миті."
            else
                ALERT_TEXT="Низький заряд батареї: ${percent}%\n\nБудь ласка, підключіться до електромережі\nабо замініть батарею."
            fi
            BTN_CLOSE="Закрити"
            ;;
        de)
            ALERT_TITLE="⚠ Akku-Warnung"
            if [ "$level" = "crit" ]; then
                ALERT_TEXT="KRITISCHER AKKUSTAND: ${percent}%\n\nBitte sofort ans Stromnetz anschließen\noder den Akku wechseln!\n\nDer Computer kann sich jederzeit ausschalten."
            else
                ALERT_TEXT="Niedriger Akkustand: ${percent}%\n\nBitte schließen Sie das Gerät ans Stromnetz an\noder wechseln Sie den Akku."
            fi
            BTN_CLOSE="Schließen"
            ;;
        fr)
            ALERT_TITLE="⚠ Avertissement batterie"
            if [ "$level" = "crit" ]; then
                ALERT_TEXT="NIVEAU CRITIQUE DE BATTERIE: ${percent}%\n\nConnectez immédiatement à l'alimentation\nou remplacez la batterie!\n\nL'ordinateur peut s'éteindre à tout moment."
            else
                ALERT_TEXT="Batterie faible: ${percent}%\n\nVeuillez connecter à l'alimentation\nou remplacer la batterie."
            fi
            BTN_CLOSE="Fermer"
            ;;
        es)
            ALERT_TITLE="⚠ Advertencia de batería"
            if [ "$level" = "crit" ]; then
                ALERT_TEXT="NIVEL CRÍTICO DE BATERÍA: ${percent}%\n\n¡Conecte a la red eléctrica inmediatamente\no cambie la batería!\n\nEl equipo puede apagarse en cualquier momento."
            else
                ALERT_TEXT="Batería baja: ${percent}%\n\nPor favor, conecte a la red eléctrica\no cambie la batería."
            fi
            BTN_CLOSE="Cerrar"
            ;;
        pt)
            ALERT_TITLE="⚠ Aviso de bateria"
            if [ "$level" = "crit" ]; then
                ALERT_TEXT="NÍVEL CRÍTICO DE BATERIA: ${percent}%\n\nLigue à tomada imediatamente\nou substitua a bateria!\n\nO computador pode desligar a qualquer momento."
            else
                ALERT_TEXT="Bateria fraca: ${percent}%\n\nPor favor, ligue à tomada\nou substitua a bateria."
            fi
            BTN_CLOSE="Fechar"
            ;;
        it)
            ALERT_TITLE="⚠ Avviso batteria"
            if [ "$level" = "crit" ]; then
                ALERT_TEXT="LIVELLO CRITICO BATTERIA: ${percent}%\n\nCollegare immediatamente alla rete elettrica\no sostituire la batteria!\n\nIl computer potrebbe spegnersi in qualsiasi momento."
            else
                ALERT_TEXT="Batteria scarica: ${percent}%\n\nSi prega di collegare alla rete elettrica\no sostituire la batteria."
            fi
            BTN_CLOSE="Chiudi"
            ;;
        pl)
            ALERT_TITLE="⚠ Ostrzeżenie o baterii"
            if [ "$level" = "crit" ]; then
                ALERT_TEXT="KRYTYCZNY POZIOM BATERII: ${percent}%\n\nNatychmiast podłącz do sieci elektrycznej\nlub wymień baterię!\n\nKomputer może się wyłączyć w dowolnej chwili."
            else
                ALERT_TEXT="Niski poziom baterii: ${percent}%\n\nProszę podłączyć do sieci elektrycznej\nlub wymienić baterię."
            fi
            BTN_CLOSE="Zamknij"
            ;;
        tr)
            ALERT_TITLE="⚠ Pil uyarısı"
            if [ "$level" = "crit" ]; then
                ALERT_TEXT="KRİTİK PİL SEVİYESİ: ${percent}%\n\nHemen güç kaynağına bağlanın\nveya pili değiştirin!\n\nBilgisayar her an kapanabilir."
            else
                ALERT_TEXT="Düşük pil seviyesi: ${percent}%\n\nLütfen güç kaynağına bağlanın\nveya pili değiştirin."
            fi
            BTN_CLOSE="Kapat"
            ;;
        zh)
            ALERT_TITLE="⚠ 电池警告"
            if [ "$level" = "crit" ]; then
                ALERT_TEXT="严重电量不足: ${percent}%\n\n请立即连接电源\n或更换电池！\n\n计算机随时可能关机。"
            else
                ALERT_TEXT="电池电量低: ${percent}%\n\n请连接电源\n或更换电池。"
            fi
            BTN_CLOSE="关闭"
            ;;
        ja)
            ALERT_TITLE="⚠ バッテリー警告"
            if [ "$level" = "crit" ]; then
                ALERT_TEXT="バッテリー残量が危険レベルです: ${percent}%\n\n今すぐ電源に接続するか\nバッテリーを交換してください！\n\nコンピュータがいつでもシャットダウンする可能性があります。"
            else
                ALERT_TEXT="バッテリー残量が少なくなっています: ${percent}%\n\n電源に接続するか\nバッテリーを交換してください。"
            fi
            BTN_CLOSE="閉じる"
            ;;
        *)
            # English — fallback for all other locales
            ALERT_TITLE="⚠ Battery Warning"
            if [ "$level" = "crit" ]; then
                ALERT_TEXT="CRITICAL BATTERY LEVEL: ${percent}%\n\nPlease connect to AC power immediately\nor replace the battery!\n\nThe computer may shut down at any moment."
            else
                ALERT_TEXT="Low battery: ${percent}%\n\nPlease connect to AC power\nor replace the battery."
            fi
            BTN_CLOSE="Close"
            ;;
    esac
}

# =============================================================================
# ALERT WINDOW COLOR SCHEME
# =============================================================================
get_theme_colors() {
    local mode="$1"   # "dark" or "light"
    local level="$2"  # "warn" or "crit"

    if [ "$mode" = "dark" ]; then
        # Dark theme colors
        if [ "$level" = "crit" ]; then
            BG_COLOR="#3D0000"
            FG_COLOR="#FF6B6B"
            ICON="dialog-error"
        else
            BG_COLOR="#2D2D00"
            FG_COLOR="#FFD700"
            ICON="dialog-warning"
        fi
    else
        # Light theme colors
        if [ "$level" = "crit" ]; then
            BG_COLOR="#FFE0E0"
            FG_COLOR="#CC0000"
            ICON="dialog-error"
        else
            BG_COLOR="#FFFBE0"
            FG_COLOR="#8B6000"
            ICON="dialog-warning"
        fi
    fi
}

# =============================================================================
# SHOW ALERT WINDOW
# =============================================================================
show_alert() {
    local level="$1"
    local percent="$2"

    # Fetch localized strings
    get_messages "$level" "$percent"

    # Detect the current IceWM theme mode
    local theme_mode
    theme_mode=$(detect_theme_mode)

    # Fetch matching colors
    get_theme_colors "$theme_mode" "$level"

    # Build CSS for yad window styling
    # (yad supports GTK CSS via the --css option)
    local css_style=""
    if [ "$theme_mode" = "dark" ]; then
        css_style="window { background-color: ${BG_COLOR}; color: ${FG_COLOR}; }
label { color: ${FG_COLOR}; font-size: 13pt; }
button { background-color: #444; color: #eee; border: 1px solid #666; }"
    else
        css_style="window { background-color: ${BG_COLOR}; color: ${FG_COLOR}; }
label { color: ${FG_COLOR}; font-size: 13pt; }
button { background-color: #e0e0e0; color: #222; border: 1px solid #aaa; }"
    fi

    # Write CSS to a temporary file
    local css_file
    css_file=$(mktemp /tmp/battery_alert_XXXXXX.css)
    echo "$css_style" > "$css_file"

    # Position the window: horizontally centered, near the top of the screen
    # Get screen dimensions via xdpyinfo
    local screen_w screen_h win_w win_h pos_x pos_y
    screen_w=$(xdpyinfo 2>/dev/null | awk '/dimensions:/{print $2}' | cut -dx -f1)
    screen_h=$(xdpyinfo 2>/dev/null | awk '/dimensions:/{print $2}' | cut -dx -f2)
    screen_w=${screen_w:-1024}
    screen_h=${screen_h:-768}

    # Alert window size
    win_w=420
    win_h=180
    pos_x=$(( (screen_w - win_w) / 2 ))
    pos_y=$(( screen_h / 10 ))   # ~10% from the top

    # Choose the display tool (priority: yad > zenity > xmessage)
    if command -v yad &>/dev/null; then
        # yad — preferred option (available in antiX by default)
        yad \
            --title="$ALERT_TITLE" \
            --text="$ALERT_TEXT" \
            --image="$ICON" \
            --image-on-top \
            --button="$BTN_CLOSE":0 \
            --timeout="$ALERT_TIMEOUT" \
            --timeout-indicator=top \
            --posx="$pos_x" \
            --posy="$pos_y" \
            --width="$win_w" \
            --no-markup \
            --css="$css_file" \
            --on-top \
            --skip-taskbar \
            2>/dev/null &

    elif command -v zenity &>/dev/null; then
        # Fallback — zenity
        if [ "$level" = "crit" ]; then
            zenity --error \
                --title="$ALERT_TITLE" \
                --text="$ALERT_TEXT" \
                --timeout="$ALERT_TIMEOUT" \
                --width="$win_w" \
                2>/dev/null &
        else
            zenity --warning \
                --title="$ALERT_TITLE" \
                --text="$ALERT_TEXT" \
                --timeout="$ALERT_TIMEOUT" \
                --width="$win_w" \
                2>/dev/null &
        fi

    elif command -v xmessage &>/dev/null; then
        # Last resort — xmessage (always available in a standard X11 install)
        local xmsg_text
        # xmessage does not interpret \n directly — use printf to expand newlines
        xmsg_text=$(printf "%s\n\n%s" "$ALERT_TITLE" \
            "$(echo -e "$ALERT_TEXT" | sed 's/\\n/\n/g')")
        xmessage \
            -center \
            -timeout "$ALERT_TIMEOUT" \
            -buttons "$BTN_CLOSE":0 \
            "$xmsg_text" \
            2>/dev/null &
    fi

    # Remove the temporary CSS file after 30 seconds
    ( sleep 30 && rm -f "$css_file" ) &
}

# =============================================================================
# MAIN DAEMON LOOP
# =============================================================================
main() {
    # Ensure no other instance of this script is already running
    local lockfile="${RUNTIME_DIR}/battery-alert.lock"
    if [ -f "$lockfile" ]; then
        local old_pid
        old_pid=$(cat "$lockfile")
        if kill -0 "$old_pid" 2>/dev/null; then
            echo "battery-alert: already running (PID $old_pid). Exiting." >&2
            exit 1
        fi
    fi
    echo $$ > "$lockfile"
    trap 'rm -f "$lockfile" "$FLAG_WARN" "$FLAG_CRIT"' EXIT INT TERM

    # Wait a few seconds after session start so X11 and IceWM are fully loaded
    sleep 5

    # Locate the battery
    local bat_path
    bat_path=$(find_battery)

    if [ -z "$bat_path" ]; then
        echo "battery-alert: no battery found. Daemon stopped." >&2
        exit 0
    fi

    echo "battery-alert: started. Battery: $bat_path. PID: $$"

    local prev_percent=100
    local percent status

    while true; do
        percent=$(get_battery_percent "$bat_path")

        # Skip the cycle if the value is not a valid integer
        if ! [[ "$percent" =~ ^[0-9]+$ ]]; then
            sleep "$CHECK_INTERVAL"
            continue
        fi

        # Only act while the battery is discharging (not charging or full)
        if is_discharging "$bat_path"; then

            # --- WARN level: 8% ---
            # Trigger on the first tick the percentage drops to or below 8
            if [ "$percent" -le "$THRESHOLD_WARN" ] && [ "$percent" -gt "$THRESHOLD_CRIT" ]; then
                if [ ! -f "$FLAG_WARN" ]; then
                    show_alert "warn" "$percent"
                    touch "$FLAG_WARN"
                fi

            # --- CRIT level: 4% ---
            elif [ "$percent" -le "$THRESHOLD_CRIT" ]; then
                if [ ! -f "$FLAG_CRIT" ]; then
                    show_alert "crit" "$percent"
                    touch "$FLAG_CRIT"
                    # Repeat the critical alert every 60 seconds
                    # by removing the flag after that interval
                    ( sleep 60 && rm -f "$FLAG_CRIT" ) &
                fi
            fi

        else
            # Battery is charging or full — reset all alert flags
            rm -f "$FLAG_WARN" "$FLAG_CRIT"
        fi

        prev_percent=$percent
        sleep "$CHECK_INTERVAL"
    done
}

# --- Entry point ---
main "$@"
