# Changelog

All notable changes to **Home** are documented here.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [1.0.1] - 2026-12-30

### Fixed
- An app installed after the layout was saved appeared nowhere: not on the Home, and not in the
  editor either, so it could not even be added. It now joins the end of the grid, on the Home and
  in the editor.

### Added
- `newApps` in the layout, and its checkbox in the editor ("Show newly installed apps on the
  Home"): unticked, the grid stays exactly as saved and a new app waits in the editor's Hidden zone.

## [1.0.0] - 2026-12-30

First version submitted to the webOS Homebrew Channel.

### Added
- **Home Lite** (`io.github.1e1.lghome`, the legacy flavor) is released: declared as a home app,
  it takes the app list, the input names and the icons from Home Chooser's launcher API and leaves
  the Home button to Home Chooser. It needs Home Chooser 0.3.1 or later.
- A release-retention policy, applied by the CI after each release (see the README).

### Changed
- MyHome Lite is the same as in 0.1.0, apart from its version number.

## [0.1.0] - 2026-12-23

First public release.

### Added
- A relaunch from the background brings the Home screen back to the front (the Home button no
  longer looks dead when the TV has kept the launcher alive).
- No flicker while the screen settles at startup: tiles are kept when nothing changed, late input
  names and icons are applied in place.
- `scripts/tvguard.sh`, a kill switch for trials on a TV: it watches memory and swap, undoes the
  registered changes on a threshold or a timeout, and can reboot as a last resort.
- Replacement Home screen for rooted LG webOS TVs, as a pure web app (no build step).
- Standalone flavor (`io.github.1e1.lghome.standalone`, “MyHome Lite”): Home button through an
  LG Input Hook keybind, privileged calls through the Homebrew Channel root service.
- Remapping of the physical remote shortcut keys (Netflix / Disney+ / Prime Video / Rakuten TV)
  to any installed app, through LG Input Hook. Each key shows the launched app's real icon with a
  small shortcut-key badge; unassigned keys show an empty slot.
- Procedural dynamic wallpaper: color by season, brightness by time of day, and gradient angle
  by the day's solar declination. Static gradient or JPG are also supported.
- Center grid of apps and folders; a folder opens as a window while the Home goes one step down,
  like the bottom of a box seen from above.
- One rule for every grid (the Home, a folder's window, the editor): a full rectangle between a
  square and two squares when the count allows it (4 apps make 2×2, 9 make 3×3), else the shape
  closest to the golden ratio.
- A flavor can tell the owner what is left to set up (one line under the clock).
- The same content builds to the same IPK, byte for byte, whenever it is built.
- Hidden-apps support to keep clutter out of the grid, reversibly.
- Remote navigation by zone (inputs, menu, shortcut keys, center grid), external input tiles with
  real input names, an engraved clock, and immediate visual feedback when an app is launched.
- First-run coach mark pointing at the Customize button, until a layout has been saved or the
  popup has been opened once.
- On-TV editor with an ephemeral, one-time-password-gated backend server that runs only while
  its popup is open, with a QR code for phone/computer access.
- Real app icons and titles pulled from webOS via luna, with a local cache for instant startup.
  Apps are launched directly; the calls webOS refuses to a Dev Mode app go through the Homebrew
  Channel root exec service.
- A splash that shows where you are landing: the app's icon in large with its title, a packaged
  image that is never rewritten on the TV.
- Clean uninstall that restores the stock LG Home and preserves other remote remaps.
- A common core and one platform layer per flavor, assembled by `make`; off-TV tests (navigation
  bench in a headless browser, editor backend, IPK) and a privacy check; a GitHub Actions workflow
  that runs the same `make release` on tagged versions (pre-releases for tags with a hyphen).

[Unreleased]: https://github.com/1e1/lgtv-debloat/compare/v0.1.0...HEAD
[0.1.0]: https://github.com/1e1/lgtv-debloat/releases/tag/v0.1.0
