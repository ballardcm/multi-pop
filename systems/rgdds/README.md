# Multi Pop for Anbernic RG DDS

> **AI disclosure:** This port was developed with the help of AI (Claude Code), and the original system illustrations were AI-generated.

> **Tested on one ROCKNIX build only.** This release was built for and tested on the **ROCKNIX 20261225 nightly**, on one RG DDS. ROCKNIX for this device is still changing, and a later build may break Multi Pop. We are monitoring new builds and will publish updates as needed. If the frontend cannot load after a firmware update, the device is set to start ROCKNIX's own frontend instead.

System artwork or a game preview appears on the upper screen (1200×720), and a three-card library on the lower one (960×720). Touch works on both. It includes a patched EmulationStation frontend and does not change your ROMs, BIOS, saves or emulator settings. [What has and has not been tested](https://github.com/ballardcm/multi-pop/blob/main/systems/rgdds/docs/port-status.md) is listed separately.

## Install

1. Download `multi-pop-rgdds-rocknix-theme.zip` and `SHA256SUMS` from the newest `rgdds-` entry on the [releases page](https://github.com/ballardcm/multi-pop/releases?q=rgdds-). Releases for other devices share that page and will not work here.
2. In the folder with both downloads, compare the ZIP's checksum with its line in `SHA256SUMS` (use `sha256sum` on Linux), then extract it:

   ```sh
   shasum -a 256 multi-pop-rgdds-rocknix-theme.zip
   cat SHA256SUMS
   unzip multi-pop-rgdds-rocknix-theme.zip
   ```

3. On the RG DDS, enable SSH in START → **Network Settings**. Copy the theme over, using the device's IP address and the root password shown in **System Settings → Security**:

   ```sh
   scp -r multi-pop-rgdds root@DEVICE_IP:/roms/themes/
   ```

4. Close any running game and activate it:

   ```sh
   ssh root@DEVICE_IP bash /roms/themes/multi-pop-rgdds/scripts/enable_multi_pop_rgdds.sh
   ```

Activation changes three frontend settings, backed up first, and adds one systemd drop-in.

## Update

In START → **User Interface Settings → Theme Configuration**:

- **Check for updates** looks for a newer release now.
- **Automatic updates** is off until you turn it on. It then checks at most every six hours, when the frontend starts.

Either way the update is downloaded, checked against its checksum, and installed the next time EmulationStation starts. A release whose frontend does not load on your ROCKNIX build is skipped, and one that does not start is rolled back after three failed starts.

If a ROCKNIX update stops Multi Pop loading, ROCKNIX's own frontend starts and shows the theme squeezed onto the upper screen. Games still launch from there. With Automatic updates on, it keeps looking for a release that works and installs it at the next start.

## Remove

This returns to the previous theme and ROCKNIX's own frontend, and keeps settings changed since:

```sh
ssh root@DEVICE_IP bash /roms/themes/multi-pop-rgdds/scripts/restore_multi_pop_rgdds.sh
```

Then delete the theme, along with the previous versions the updater keeps beside it:

```sh
ssh root@DEVICE_IP 'rm -rf /roms/themes/multi-pop-rgdds /roms/themes/.multi-pop-rgdds-*'
```

To reinstall by hand, do both steps before installing.

## Useful buttons

- **B** on the systems screen opens a list to go straight to a manufacturer.
- **X** on a game opens its options, including which emulator it uses.
- **L1 + SELECT + START** is ROCKNIX's quit combination. It force-closes the 3DS emulator and DraStic, so save in the game first.

## Credits and license

Multi Pop is by **ballardcm**, with additional systems contributed by **DekosAnjo**. The platform and manufacturer logos are the work of HVR88, the Carbon theme contributors and others, credited in `multi-pop-rgdds/assets/logos/README.md`. Original material is CC BY-NC-SA 4.0; frontend code, shell helpers, fonts and logos keep their own licenses. See `multi-pop-rgdds/LICENSING.md`.

## For maintainers

[docs/releases.md](docs/releases.md) covers building the frontend, packaging and publishing.
