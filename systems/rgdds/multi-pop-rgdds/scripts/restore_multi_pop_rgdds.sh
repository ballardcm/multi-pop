#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later

SCRIPT_DIR=$(cd -- "$(dirname -- "$0")" && pwd)
. "$SCRIPT_DIR/multi_pop_rgdds_common.sh"

check_host
[[ -f "$STATE/active" && -f "$STATE/settings.backup" ]] || fail 'No completed Multi Pop RG DDS activation was recorded.'
guard_startup_override
lock_state
stop_frontend
remove_startup_override

# Only the settings activation or theme selection changed are put back, so anything changed since then survives restore.
# A key is reverted only while it still holds Multi Pop's value; one changed again since is a later choice and is kept.
settings_temp=$(mktemp "$SETTINGS.multi-pop-rgdds.XXXXXX")
cp -p "$SETTINGS" "$settings_temp"
awk '
    BEGIN {
        set["FullScreenMenu"] = "false"; set["GameTransitionStyle"] = "fade"
        set["ThemeSet"] = "multi-pop-rgdds"; set["GamelistViewStyle"] = "gamecarousel"
    }
    function key_of(line,    found) {
        if (!match(line, /name[[:space:]]*=[[:space:]]*"[^"]*"/)) return ""
        found = substr(line, RSTART, RLENGTH)
        sub(/^name[[:space:]]*=[[:space:]]*"/, "", found)
        sub(/"$/, "", found)
        return (found in set) ? found : ""
    }
    function value_of(line,    found) {
        if (!match(line, /value[[:space:]]*=[[:space:]]*"[^"]*"/)) return ""
        found = substr(line, RSTART, RLENGTH)
        sub(/^value[[:space:]]*=[[:space:]]*"/, "", found)
        sub(/"$/, "", found)
        return found
    }
    FNR == NR { key = key_of($0); if (key != "") original[key] = $0; next }
    {
        key = key_of($0)
        if (key != "" && value_of($0) == set[key]) {
            # A key the original file lacked is removed, which returns it to the frontend default.
            if (key in original) print original[key]
            next
        }
        print
    }
' "$STATE/settings.backup" "$SETTINGS" > "$settings_temp" || fail "Settings were preserved. Inspect the diagnostic file $settings_temp."
mv "$settings_temp" "$SETTINGS"

mv "$STATE/active" "$STATE/restored"
start_frontend

say 'Restored your previous theme and the ROCKNIX frontend. Settings changed since activation were kept.'
say "The original settings backup remains in $STATE."
