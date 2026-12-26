# RG DDS port status

## How it differs from Thor and RG DS

This ROCKNIX build runs KWin, not Sway, and stacks the panels: DSI-1 at 0,0 (1200×720) and DSI-2 at 120,720 (960×720). Its DS window rules, lower-backlight watcher and touch mapping depend on that arrangement, so the port leaves it alone.

The frontend still draws Multi Pop's one-row canvas, 3120×720: a hidden 960-pixel margin, the upper panel, then the lower panel. `rgdds-stacked-panels.patch` draws it off screen, copies the two visible parts into one 1200×1440 window, and maps touch back to canvas coordinates. The launcher adds a KWin rule for that window's own class; ROCKNIX rewrites the rules file at every boot, so the rule never persists.

The other four patches are Thor's, with the geometry changed. The upper layout follows Thor's and the lower one the RG DS's.

## Tested on hardware, 2026-12-25, ROCKNIX 20261225 nightly

Checked with injected input and screen captures of both panels:

- System and game views, covers, video previews, START menu, jump list, savestate manager.
- Swipes on both panels, card taps on the lower one, the upper back arrow, D-pad and buttons.
- Starting an Atari 2600 game in RetroArch and returning to the same entry, with ROCKNIX's lower-screen menu shown during play.
- Mario Kart DS in melonDS, ROCKNIX's default here: both panels filled, touch reaches the game, and leaving it returns to the same entry.
- Mario Kart DS in DraStic, chosen through the game options menu: both panels filled, played by hand and left again.
- Super Mario 3D Land in Azahar: both panels filled, touch reaches the game, and leaving it returns to the same entry. Played by hand as well, including the quit hotkey (L1 + SELECT + START). Azahar shows its own Mii picker on the upper panel when a new save file is created; tap Ok.
- Restore to the stock frontend with settings identical to the original, activation again, and a reboot.
- The updater, against test releases served on the device: Check for updates and Automatic updates from the menu, installing at the next start, skipping a release whose frontend does not load, and rolling back one that never starts.
- A frontend that no longer loads: ROCKNIX's own started instead, a newer release was found and staged, and Multi Pop returned at the next start.

## Not tested

- Suspend and resume, an external display, long sessions, scraping and the on-screen keyboard.
- Any other firmware build.
