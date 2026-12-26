#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Copyright (C) 2024 ROCKNIX (https://github.com/ROCKNIX)

SCRIPT_DIR=$(cd -- "$(dirname -- "$0")" && pwd)
. "$SCRIPT_DIR/multi_pop_rgdds_common.sh"

# Every way this theme cannot run ends in ROCKNIX's own launcher, so the device always reaches a working frontend.
stock_frontend() {
    [[ $# -eq 0 ]] || say "$* Starting the ROCKNIX frontend instead."
    exec /usr/bin/start_es.sh
}

grep -q 'name="ThemeSet" value="multi-pop-rgdds"' "$SETTINGS" || stock_frontend
THEME=$(dirname "$SCRIPT_DIR")
# A downloaded update is swapped in before the frontend starts, so an update never restarts it under the player. The
# launcher then starts over from the theme folder, because the update may have replaced this very file.
auto_update="$THEME/scripts/auto_update.py"
if [[ "$THEME" == /roms/themes/multi-pop-rgdds && -f "$auto_update" ]]; then
    if [[ -z "${MULTI_POP_UPDATE_DONE:-}" ]]; then
        python3 "$auto_update" apply || true
        MULTI_POP_UPDATE_DONE=1 exec /bin/bash "$THEME/scripts/start_es_rgdds.sh"
    fi
    unset MULTI_POP_UPDATE_DONE
    # This confirms a just-applied update and stages any newer release for the next start. It also runs when ROCKNIX's
    # frontend is used below, since a newer release may be what makes this one load again.
    setsid python3 "$auto_update" background </dev/null >/dev/null 2>&1 &
fi
for panel in DSI-1 DSI-2; do
    [[ $(cat /sys/class/drm/card*-"$panel"/status 2>/dev/null) == connected ]] || stock_frontend "Panel $panel is not connected."
done
frontend_loads || stock_frontend 'The Multi Pop frontend does not load on this firmware.'
install_window_rule || stock_frontend 'The window rule could not be installed.'
# Refreshing the keys at each boot follows firmware updates; a failure only disables scraping and achievements.
write_integration_keys || true

# ROCKNIX's profile scripts fail under strict mode.
set +euo pipefail
. /usr/bin/es_settings
scanout_reset_stale

# The hidden 960-pixel margin centers native menus on the upper panel. The frontend recognizes this exact size and shows
# the canvas's two visible parts stacked, as ROCKNIX arranges the panels.
exec "$THEME/frontend/emulationstation" --log-path /var/log --no-splash --resolution 3120 720
