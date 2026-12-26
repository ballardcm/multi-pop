# RG DDS releases

## Frontend

Docker must be able to read the `--work` folder; Colima shares only the home folder by default. From `systems/rgdds`:

```sh
python3 frontend-build/build.py \
  --target root@DEVICE \
  --work ~/.cache/agent-scratch/rgdds-build
```

Any change to a patch or compiler input needs a new build, tested on the device. Record its checksum in `frontend-build/release.json` and `multi-pop-rgdds/frontend/compatibility.json`, and give `release_tag` a new name.

Packaging downloads the pinned binary and three source archives from the prerelease named by `release_tag`, so that prerelease must exist before any preview or release run. The asset names are in `release.json`. A binary built with service keys must never be uploaded; the packager refuses one.

## Publishing

1. Set the date and revision in `release-version.json` and describe the change in `docs/release-notes.md`. Name the ROCKNIX build it was tested on and keep the warning until there is a stable build for this device.
2. After the PR merges, run `rgdds.yml` on `main`. The updater ignores prereleases and any tag other than `rgdds-MM.DD.YY.N`.

## New ROCKNIX builds

Start Multi Pop on each new build and see that both panels, touch and a DS game work. `start_es_rgdds.sh` falls back to ROCKNIX's frontend if a panel is missing, the binary does not load, or the KWin rule cannot be installed; the reason is in `journalctl -u essway`.

The updater offers any newer release whose frontend loads on the device, whichever firmware it was built for. It keeps looking while ROCKNIX's frontend is standing in, provided Automatic updates is on, so publishing a rebuilt frontend repairs those devices.
