# Home — a custom Home screen for rooted LG webOS TVs

**Home** is a lightweight replacement Home screen for rooted LG webOS TVs. It opens on the
physical Home button, remaps the remote's app shortcut keys to any app you like, and draws a
procedural wallpaper that shifts with the season and the time of day.

It is a plain webOS web app: HTML, CSS and JavaScript, no framework, no bundler.

| Flavor | Title on the TV | App id | Home button | Get it from | Status |
|---|---|---|---|---|---|
| standalone | MyHome Lite | `io.github.1e1.lghome.standalone` | an LG Input Hook keybind | the GitHub release | available |
| legacy | Home Lite | `io.github.1e1.lghome` | Home Chooser (also Back and boot) | the Homebrew Channel, later | built, tested off a TV, tried on one TV; Home button not tried yet, so not in the release |

> Layout of the repository: [`launcher/`](launcher/) is the common core, [`flavors/`](flavors/)
> holds what differs between flavors, [`tests/`](tests/) the off-TV tests, `scripts/` the build
> scripts and a few helpers to reach a rooted TV. [`NOTES.md`](NOTES.md) records what was learned
> on the way.

## Screenshots

| A configured Home | The editor (phone / computer browser) |
|---|---|
| ![Configured Home: apps and a folder in the center, four remote shortcut keys on the right](docs/screenshot-home.png) | ![Editor: remote buttons, apps and folders, hidden apps](docs/screenshot-editor.png) |

**First run** — the stock apps are listed as they are, the four remote keys are unassigned, and a
coach mark points at the **Customize** button:

![First run: stock LG apps and a coach mark pointing at the Customize button](docs/screenshot-first-run.png)

## Features

- **A splash that says where you land** — a cold start takes a few seconds, most of them outside
  the app; meanwhile the system shows the app's icon in large with its title instead of a grey
  screen. It is a packaged image: the launcher writes nothing to the TV's storage on its own.
- **First-run coach mark** — until a layout has been saved or the Customize popup has been opened
  once, an arrow points at the Customize button. On a fresh install the four remote shortcut keys
  show what LG Input Hook really launches (or an empty slot), never an assumed app.
- **Home button takeover** — in the standalone flavor, the physical Home button opens the launcher
  through an LG Input Hook keybind (`773 → io.github.1e1.lghome.standalone`). The planned legacy
  flavor hands the Home button, Back and boot to the webosbrew Home Chooser instead.
- **Remote shortcut remapping** — the physical Netflix / Disney+ / Prime Video / Rakuten TV keys
  are rebound to any installed app through LG Input Hook. Each key shows the launched app's icon
  with a small shortcut-key badge; unassigned keys show an empty dashed slot.
- **Procedural dynamic wallpaper** — color interpolated by season (winter white → spring green →
  summer blue → autumn orange), brightness by time of day (24h sinusoid, dark at night, bright at
  noon), and gradient angle by the day's solar declination (Earth's axial tilt). Cheap enough for
  the 1.5 GB k8lp SoC; you can force a static gradient or a JPG instead.
- **Center grid of apps and folders** — a folder opens as a window while the Home goes one step
  down, like the bottom of a box seen from above (arrows move, Enter launches, Back closes). The
  Home keeps showing the folder's name one step down, under the name of the selected app. Both
  grids follow one rule: a full rectangle between a square and two squares when the count allows
  it (4 apps make 2×2, 6 make 3×2), else the shape closest to the golden ratio.
- **Hidden apps** — clutter (LG Channels, Sports Alert, ads, …) is moved out of sight, reversibly.
- **Full remote navigation** — arrows move focus, Enter = OK, Delete/Backspace = Back.
- **On-TV editor** with an ephemeral, password-gated backend (see
  [Editor security model](#editor-security-model)).

## Requirements

- An LG TV running **webOS 5 or newer**, **rooted**.
- **[Homebrew Channel](https://github.com/webosbrew/webos-homebrew-channel)** installed.
- **[LG Input Hook](https://github.com/webosbrew/webos-input-hook)** — binds the Home button to
  this launcher (`773 → io.github.1e1.lghome.standalone`) and remaps the physical Netflix /
  Disney+ / Prime Video / Rakuten TV keys to any installed app.

## Build, test

Everything goes through `make`; it needs `sh`, `tar`, `gzip`, and for the tests `python3`, `node`
and a Chromium-family browser.

```sh
make ipk        # dist/io.github.1e1.lghome.standalone_<version>_all.ipk
make test       # the off-TV tests, on the app exactly as packaged
make check      # syntax, and nothing private about to be published
make help       # every target
```

What identifies the app is written once, in [`app.env`](app.env) (base id, version, vendor) and
in each flavor's `flavor.env` (id suffix, title). The build assembles `build/<flavor>/` from the
common core and the flavor's files, inlines the flavor's platform layer into `index.html`, and
packages that directory. See [`flavors/README.md`](flavors/README.md).

The IPK's `ar` container is written by the build script itself. This matters: an archive made with
GNU `ar` stores member names with a trailing slash (`debian-binary/`), and the webOS installer
rejects it with *IPK Extraction Failure*.

### What the tests cover

| Tested off the TV | How |
|---|---|
| Navigation by zone, focus, folder ring, first-run coach mark, launch path, for each flavor | the launcher in a headless browser, a fake luna bridge standing in for the TV |
| Legacy flavor: app list, input names and icons through Home Chooser's API; what the owner is told when Home Chooser is missing, not set up, or has not granted its permission | Home Chooser's own client, unmodified, against a fake of its service answering in the shapes of its API description |
| Editor backend: password, redirect, layout and key-binding files | the server run locally against temporary files |
| The IPK: container format, ids, nothing left unreplaced or unwanted, what each flavor must and must not declare, the same bytes when built again | the package itself |

Not testable off a TV: the real interception of the remote keys, Home Chooser itself (its real
service, being chosen as Home, how it behaves next to LG Input Hook), memory pressure, and real
launch times.

## Trying things on a TV

A TV with little memory does not fail cleanly: a mistake swaps until the set freezes. Before a
risky session, arm the kill switch on the TV:

```sh
export TV_HOST=192.168.1.50
scripts/tvput.sh scripts/tvguard.sh /tmp/tvguard.sh
scripts/tvroot.sh 'sh /tmp/tvguard.sh start 30'          # watch memory for at most 30 minutes
scripts/tvroot.sh 'sh /tmp/tvguard.sh add-app org.example.app'   # register what the session starts…
scripts/tvroot.sh 'sh /tmp/tvguard.sh add-cmd "rm -f /some/change"'   # …and how to revert a change
scripts/tvroot.sh 'sh /tmp/tvguard.sh status'
scripts/tvroot.sh 'sh /tmp/tvguard.sh kill'              # the kill switch
```

It undoes everything registered when swap or available memory cross a threshold, when it is told
to, or when the time is up — whichever comes first. `scripts/tvguard.sh` documents the thresholds.

## Install (standalone flavor)

```sh
# 1. install the IPK on the TV
ares-install ./dist/io.github.1e1.lghome.standalone_<version>_all.ipk

# 2. in LG Input Hook, add the keybind  773 -> io.github.1e1.lghome.standalone
#    so the physical Home button opens the launcher
```

To remove it cleanly (as root on the TV): run `uninstall.sh` from the app's own directory. It
drops the `773` keybind, keeps your other remaps, and uninstalls the app.

## Editor security model

Editing the home layout is done from a phone or computer browser, not with the remote. To avoid
leaving an open web server running on the TV, the backend is **ephemeral**:

1. From the launcher's top menu you open the **Customize** popup.
2. The backend HTTP server starts **only while that popup is open** and stops when it closes.
3. The popup shows a **one-time password** and a **QR code** encoding the URL (and password).
4. You scan/open it, make your changes, and close the popup — the server is gone.

This keeps the attack surface near zero: no always-on server, and no persistent credentials.

## Configuration (`home.json`)

The launcher reads a single JSON config, `/home/root/.config/lghome/home.json`, written by the
editor. Without one it lists every installed app and reads the shortcut keys from LG Input Hook.
[`launcher/home.example.json`](launcher/home.example.json) is an example. Schema:

| Key | Type | Meaning |
|-----|------|---------|
| `wallpaper` | object | `{ "type": "dynamic" \| "gradient" \| "jpg", … }`. `dynamic` = procedural (season/time/angle). |
| `clock` | object | `{ "show": bool, "withDate": bool, "style": "engraved" }`. |
| `folderStyle` | string | Reserved (not read yet): folders always open as a window. |
| `quickAccess` | array | Remote shortcut bindings: `{ "code": <keycode>, "button": "Netflix", "icon": "NETFLIX", "color": "#e50914", "target": "<appId>" }`. `target: null` = unassigned. |
| `items` | array | Ordered center grid. Each entry is either `{ "type": "app", "id": "<appId>" }` or `{ "type": "folder", "name": "...", "icon": "...", "tint": "#...", "apps": ["<appId>", …] }`. |
| `hidden` | array | App IDs hidden from the grid. |
| `inputs` | array | External inputs to show, e.g. `["HDMI_1","HDMI_2","HDMI_3","TV"]`. |

Captured remote key codes on the author's TV: `773`=HOME, `1037`=Netflix, `1042`=Disney+,
`1038`=Prime Video, `1044`=Rakuten TV. The system-level remap is written by the editor to
`/config/keybinds.json` (Input Hook); the in-launcher keymap handles arrows/OK/Back.

## Releases: stable for users, `main` for development

`main` is the development branch and can move freely: nothing on it reaches users. A version is
published only when a tag is pushed.

```sh
# 1. set APP_VERSION in app.env, note the changes in CHANGELOG.md, commit
make release                                   # 2. check + test + IPK + manifest, locally
git tag v0.2.0 && git push origin v0.2.0       # 3. CI runs the same `make release` and publishes dist/
```

The tag and `app.env` must carry the same version, or the CI stops.

- **Stable**: a plain tag (`v0.2.0`). It becomes the *latest* release.
- **Pre-release**: a tag with a hyphen (`v0.2.0-rc.1`). It is published for testers but never
  becomes *latest*, so users stay on the last stable version.

A release carries, for each flavor, one IPK and one Homebrew manifest
(`<app id>.manifest.json`, generated: id, version, URLs pinned to the tag, IPK hash).

## Listing on the webOS Homebrew Channel

Only the **legacy** flavor is meant to be listed. It is built, passes the off-TV tests, and
has run on one TV with Home Chooser 0.3.1 (app list, icons, chosen as Home through Home Chooser's
service). The remote's Home button, Back and a boot with it chosen have not been tried yet, so
`make` still leaves its IPK under `build/unpublished/`, out of the release, and nothing has been
submitted. Use Home Chooser 0.3.1 or later: 0.3.0 could freeze a TV with little memory
([home-chooser#30](https://github.com/webosbrew/home-chooser/issues/30), see [NOTES.md](NOTES.md)). The channel's
[review rules](https://github.com/webosbrew/apps-repo/blob/main/AGENTS.md) ask of a launcher that
it works through [Home Chooser](https://github.com/webosbrew/home-chooser) — declared as a home
app, leaving the Home button to Home Chooser, taking its app list from Home Chooser's launcher API
rather than from root of its own — and of any app that its id sits under a domain or GitHub
namespace its author owns. The standalone flavor does not go through Home Chooser, so it stays on
GitHub.

Once listed, the channel will read `releases/latest/download/io.github.1e1.lghome.manifest.json`:
the package file is submitted once, and every later stable release is picked up without touching
apps-repo again. The standalone flavor has another id and another manifest, so the channel never
sees it.

## License

[MIT](LICENSE) © 2026 1e1. See [CONTRIBUTING.md](CONTRIBUTING.md) to contribute.

The legacy flavor carries Home Chooser's launcher-API client, unmodified
([`flavors/vendor/homechooser.js`](flavors/vendor/homechooser.js), © webOSbrew contributors,
[Apache-2.0](flavors/vendor/homechooser.LICENSE.txt)).
