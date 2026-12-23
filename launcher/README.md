# The common core

What every flavor ships. See the [root README](../README.md) for the features and the build, and
[`../flavors/README.md`](../flavors/README.md) for what a flavor adds.

## Files
- `appinfo.json` — the webOS manifest, with `__APP_…__` tokens the build fills from `../app.env`
  and the flavor.
- `index.html` — the launcher: engraved clock, inputs top-left, 4 remote shortcuts on the right,
  apps + folders in the center, procedural dynamic wallpaper, navigation by zone. It launches apps
  directly and asks `PLATFORM` (the flavor's layer, inlined at build time where the
  `<script src="platform.js">` line stands) for everything webOS refuses to a Dev Mode app.
- `editor.html` + `editor-server.js` — the editor page and its ephemeral, one-time-password-gated
  backend.
- `qrcode.min.js` — QR code of the editor URL, loaded only when the Customize popup opens.
- `home.example.json` — an example layout; the live one is `/home/root/.config/lghome/home.json`.

The files here are not runnable as they stand (tokens, missing platform layer): run `make stage`
and open `build/<flavor>/index.html`. Off the TV the luna bridge is absent, so the page renders
with no app.

## Performance reminder (k8lp SoC)
Wallpaper = CSS gradient by default; photo = JPG 1920×1080 < 300 KB; no full-screen PNG nor animated SVG.
