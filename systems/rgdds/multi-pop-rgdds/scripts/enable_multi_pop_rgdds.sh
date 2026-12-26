#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later

SCRIPT_DIR=$(cd -- "$(dirname -- "$0")" && pwd)
. "$SCRIPT_DIR/multi_pop_rgdds_common.sh"

[[ $# -eq 0 ]] || fail 'Usage: enable_multi_pop_rgdds.sh'
check_host
find_theme
chmod +x "$THEME/frontend/emulationstation" 2>/dev/null || true
frontend_loads || fail 'The Multi Pop frontend does not load on this firmware. No files were changed.'
guard_startup_override
lock_state
stop_frontend

if [[ ! -f "$STATE/active" ]]; then
    # Taken once per activation, so running this helper again cannot replace the original settings.
    cp -p "$SETTINGS" "$STATE/settings.backup"
fi

settings_temp=$(mktemp "$SETTINGS.multi-pop-rgdds.XXXXXX")
cp -p "$SETTINGS" "$settings_temp"
awk '
    BEGIN {
        keys[1] = "FullScreenMenu"; values["FullScreenMenu"] = "false"
        keys[2] = "GameTransitionStyle"; values["GameTransitionStyle"] = "fade"
        keys[3] = "ThemeSet"; values["ThemeSet"] = "multi-pop-rgdds"
        count = 3
    }
    {
        for (i = 1; i <= count; i++) {
            key = keys[i]
            expression = "name[[:space:]]*=[[:space:]]*\"" key "\""
            if ($0 ~ expression) {
                if ($0 !~ /^[[:space:]]*<(string|bool)[[:space:]][^>]*\/>[[:space:]]*$/ || seen[key]++) {
                    print "The settings layout or duplicate keys require inspection." > "/dev/stderr"
                    invalid = 1
                    exit 1
                }
                printf "\t<string name=\"%s\" value=\"%s\" />\n", key, values[key]
                next
            }
        }
        if ($0 ~ /^[[:space:]]*<\/config>[[:space:]]*$/) {
            for (i = 1; i <= count; i++) {
                key = keys[i]
                if (!seen[key]) printf "\t<string name=\"%s\" value=\"%s\" />\n", key, values[key]
            }
        }
        print
    }
    END { if (invalid) exit 1 }
' "$SETTINGS" > "$settings_temp" || fail "Settings were preserved. Inspect the diagnostic file $settings_temp."
mv "$settings_temp" "$SETTINGS"

printf 'active\n' > "$STATE/active"
install_startup_override
start_frontend

say 'Enabled: artwork above, browsing below, and native menus on the upper screen.'
say "Your original settings are backed up in $STATE."
say 'Multi Pop starts after every reboot while it is the selected theme.'
