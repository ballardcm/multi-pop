#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later

set -euo pipefail

SETTINGS=/storage/.config/emulationstation/es_settings.cfg
STATE=/storage/.config/multi-pop-rgdds
SERVICE_OVERRIDE=/storage/.config/system.d/essway.service.d/multi-pop-rgdds.conf
# ROCKNIX's KWin session writes this file afresh at every boot, so nothing added to it outlives a restart.
WINDOW_RULES=/run/rocknix/kwin/kwinrulesrc
SERVICE_STOPPED=false

fail() {
    printf 'Multi Pop RG DDS: %s\n' "$*" >&2
    exit 1
}

say() {
    printf 'Multi Pop RG DDS: %s\n' "$*"
}

check_host() {
    [[ $EUID -eq 0 ]] || fail 'Run this helper as root on the RG DDS.'
    [[ $(tr -d '\0' < /proc/device-tree/model) == 'Anbernic RG DDS' ]] || fail 'This theme requires Anbernic RG DDS hardware.'
    systemctl cat kwin.service >/dev/null 2>&1 || fail 'This theme requires a ROCKNIX build that uses KWin.'
    [[ -f "$SETTINGS" ]] || fail "Settings were not found at $SETTINGS."
    awk '
        /^[[:space:]]*<config>[[:space:]]*$/ { opening++ }
        /^[[:space:]]*<\/config>[[:space:]]*$/ { closing++ }
        END { exit !(opening == 1 && closing == 1) }
    ' "$SETTINGS" || fail 'The settings file does not have the expected single config root.'
}

find_theme() {
    local candidate
    for candidate in /roms/themes/multi-pop-rgdds /storage/.config/emulationstation/themes/multi-pop-rgdds; do
        if [[ -f "$candidate/theme.xml" && -f "$candidate/scripts/start_es_rgdds.sh" ]]; then
            THEME=$candidate
            return
        fi
    done
    fail 'Copy the complete multi-pop-rgdds folder into /roms/themes first.'
}

frontend_loads() {
    # A firmware update can change the libraries this frontend was built against. The loader's trace mode resolves every
    # library and symbol without running the program; asking for --help instead takes the frontend 30 seconds to exit.
    local report
    [[ -x "$THEME/frontend/emulationstation" ]] || return 1
    report=$(LD_TRACE_LOADED_OBJECTS=1 LD_WARN=yes LD_BIND_NOW=1 "$THEME/frontend/emulationstation" 2>&1) || return 1
    [[ "$report" == *libSDL2* && "$report" != *'not found'* && "$report" != *'undefined symbol'* ]]
}

guard_startup_override() {
    local overrides entry
    overrides=$(systemctl show essway --property=DropInPaths --value)
    for entry in $overrides; do
        # Drop-ins under /usr are part of the read-only firmware image, not another theme's startup override.
        [[ "$entry" != /usr/* ]] || continue
        [[ "$entry" == "$SERVICE_OVERRIDE" ]] || fail "Another essway service override exists: $entry. It was preserved."
    done
    if [[ -e "$SERVICE_OVERRIDE" ]]; then
        [[ -f "$STATE/installed.service" ]] && cmp -s "$SERVICE_OVERRIDE" "$STATE/installed.service" ||
            fail 'The startup override is not owned by this activation. It was preserved.'
    fi
}

install_startup_override() {
    mkdir -p "$(dirname "$SERVICE_OVERRIDE")"
    cat > "$STATE/installed.service" <<EOF
[Service]
# The helper opens Multi Pop across both panels, or ROCKNIX's own frontend whenever another theme is selected.
ExecStart=
ExecStart=/bin/bash $THEME/scripts/start_es_rgdds.sh
EOF
    cp "$STATE/installed.service" "$SERVICE_OVERRIDE"
    systemctl daemon-reload
}

remove_startup_override() {
    rm -f "$SERVICE_OVERRIDE" "$STATE/installed.service"
    rmdir "$(dirname "$SERVICE_OVERRIDE")" 2>/dev/null || true
    systemctl daemon-reload
}

install_window_rule() {
    # ROCKNIX stretches DS games over both panels with a rule of this same form. The class is one only Multi Pop's
    # frontend uses, so no game and no other frontend is affected.
    local staged
    [[ -f "$WINDOW_RULES" ]] || return 1
    grep -q '^\[multi-pop-rgdds\]$' "$WINDOW_RULES" && return 0
    grep -q '^Order=' "$WINDOW_RULES" || return 1
    staged=$(mktemp "$WINDOW_RULES.XXXXXX")
    sed 's/^Order=/Order=multi-pop-rgdds,/' "$WINDOW_RULES" > "$staged"
    cat >> "$staged" <<'EOF'

[multi-pop-rgdds]
Description=Multi Pop across both panels
wmclass=multi-pop-rgdds
wmclassmatch=1
types=1
fullscreen=false
fullscreenrule=2
decorationpolicy=none
decorationpolicyrule=2
position=0,0
positionrule=2
size=1200,1440
sizerule=2
EOF
    chmod 644 "$staged"
    mv "$staged" "$WINDOW_RULES"
    DBUS_SESSION_BUS_ADDRESS=unix:path=/var/run/0-runtime-dir/bus \
        dbus-send --session --type=method_call --print-reply --dest=org.kde.KWin /KWin org.kde.KWin.reconfigure >/dev/null
}

write_integration_keys() {
    # Each device already carries ROCKNIX's service keys in its stock frontend. Copying them into a root-only file lets the
    # Multi Pop frontend scrape and show achievements while no key is ever compiled into, or shipped with, the theme.
    local stock=/usr/bin/emulationstation target="$STATE/integration.env" staged entry name pattern value
    command -v strings >/dev/null 2>&1 && [[ -f "$stock" ]] || return 0
    mkdir -p "$STATE"
    staged=$(mktemp "$target.XXXXXX")
    chmod 600 "$staged"
    for entry in 'SCREENSCRAPER_DEV_LOGIN=^devid=[^&]+&devpassword=[^&]+$' 'CHEEVOS_DEV_LOGIN=^z=[^&]+&y=[^&]+$' 'GAMESDB_APIKEY=^[0-9a-f]{64}$'; do
        name=${entry%%=*}
        pattern=${entry#*=}
        value=$(strings -n 6 "$stock" | grep -E "$pattern" || true)
        # A key is written only when exactly one candidate exists, so a different firmware never yields a wrong key.
        if [[ -n "$value" && "$value" != *$'\n'* ]]; then
            printf '%s=%s\n' "$name" "$value" >> "$staged"
        fi
    done
    if [[ -s "$staged" ]] && ! cmp -s "$staged" "$target"; then
        mv "$staged" "$target"
    else
        rm -f "$staged"
    fi
}

lock_state() {
    mkdir -p "$STATE"
    mkdir "$STATE/lock" 2>/dev/null || fail 'Another activation or restore is running, or its lock needs inspection.'
    trap finish EXIT
}

finish() {
    local status=$?
    trap - EXIT
    if [[ "$SERVICE_STOPPED" == true ]]; then
        # Restarting after an error returns control to the device while preserving the diagnostic.
        systemctl start essway || printf 'Multi Pop RG DDS: Start essway manually; the service could not be started.\n' >&2
    fi
    rmdir "$STATE/lock" 2>/dev/null || true
    exit "$status"
}

stop_frontend() {
    # Stopping first lets EmulationStation save its settings before any backup or update is made.
    SERVICE_STOPPED=true
    systemctl stop essway
}

start_frontend() {
    systemctl start essway
    SERVICE_STOPPED=false
}
