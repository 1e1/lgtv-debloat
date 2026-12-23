# Flavors

A flavor is the common launcher (`../launcher/`) plus one directory here: its platform layer, its
icon, its app id and title. `make ipk` builds every flavor that has a `platform.js`.

| Flavor | App id | Title | How it reaches the TV | Status |
|---|---|---|---|---|
| `standalone` | `io.github.1e1.lghome.standalone` | MyHome Lite | Homebrew Channel root service; Home button through an LG Input Hook keybind | built |
| `legacy` | `io.github.1e1.lghome` | Home Lite | Home Chooser (Home button, Back and boot; app list, input names and icons through its launcher API) | built, tested off a TV, tried on one TV with Home Chooser 0.3.1; the remote's Home button not tried yet: not in the release |

The two have different ids on purpose: they can sit side by side on one TV, and a TV that has one
is never offered the other as an update.

## What a flavor directory holds

| File | Role |
|---|---|
| `flavor.env` | `FLAVOR_ID_SUFFIX` (appended to `APP_BASE_ID` from `../app.env`) and `FLAVOR_TITLE`; `FLAVOR_INLINE` and `FLAVOR_SHIP`, the shared parts it uses (below); `FLAVOR_PUBLISH=no` keeps its IPK out of `dist/`, under `build/unpublished/` |
| `platform.js` | the platform layer, inlined into `index.html` at build time, after the files named in `FLAVOR_INLINE` |
| `appinfo.extra` | the `appinfo.json` members only this flavor declares, one per line (the legacy flavor: `appCategory` and `requiredPermissions`) |
| `icon.png` | the app icon (130×130, transparent corners), rendered once from `icon.svg` and committed |
| `icon.svg` | the icon's source drawing: same house in both flavors, plain blue tile for legacy, dark tile with a blue frame for standalone |
| `splash.jpg` | what the system shows while the app starts: the flavor's icon in large with its title, rendered once from `splash.html` (in this directory's parent) and committed |
| anything else | shipped as is in the app directory: the shell scripts run on the TV as root (`sync-icons.sh`, `uninstall.sh`) |

`flavor.env`, `platform.js`, `appinfo.extra`, `icon.svg` and a `README.md` are build-only; they are not shipped as files.

## What flavors share

Two directories here are not flavors (they have no `platform.js`); a flavor takes from them by name:

| File | Taken with | What it is |
|---|---|---|
| `shared/hbc.js` | `FLAVOR_INLINE` | the calls that go through the Homebrew Channel root service, and `ROOT`: what only root can do, the same way in every flavor (the saved layout, the key map, the editor's server, the launch fallback) |
| `shared/start-editor.sh`, `shared/stop-editor.sh` | `FLAVOR_SHIP` | the editor backend's start and stop, run as root |
| `vendor/homechooser.js` | `FLAVOR_INLINE` | Home Chooser's own launcher-API client (generated upstream, release 0.3.0, API level 3, Apache-2.0), unmodified: do not edit, replace it with a newer upstream copy |
| `vendor/homechooser.LICENSE.txt` | `FLAVOR_SHIP` | its licence, shipped with every package that carries the client |

## The platform contract

The core never calls a privileged service itself. It calls `PLATFORM`, an object every
`platform.js` must define with these members:

| Member | Returns | Used for |
|---|---|---|
| `name` | string | the flavor's name |
| `listApps()` | Promise of `{id: {title, icon}}` | the apps to show; an empty object means "unknown", the cached list is kept |
| `inputLabels()` | Promise of `{HDMI_2: "Soundbar"}` | friendly names of the external inputs |
| `tvAddress()` | Promise of string | the TV's LAN address shown in the Customize popup, `''` if unknown |
| `iconUrl(id)` | string | where the core loads an app's icon from |
| `syncIcons()` | Promise | whatever makes those icon URLs loadable; the core repaints when it resolves |
| `readLayout()` | Promise of object or `null` | the layout saved by the editor |
| `readKeyBinds()` | Promise of object | the remote-key map in force, to pre-fill a first run |
| `startEditor(pw)` / `stopEditor()` | Promise | the editor backend, alive only while the popup is open |
| `launchFallback(id)` | Promise | launching an app when the direct call was refused |
| `warm()` | nothing | called when the Customize button takes the focus: wake anything slow ahead of the popup |
| `notice()` *(optional)* | Promise of string | one line telling the owner what is left to set up before the flavor can work fully (shown under the clock), `''` for nothing |
Every member must tolerate failure by resolving to its "nothing" value (empty object, `''`,
`null`) rather than rejecting: the launcher then shows what it has.

`platform.js` runs before the core's script and may use the core's `luna(uri, params)` function
from inside its functions (never at load time). The build replaces `__APP_ID__`,
`__APP_BASE_ID__`, `__APP_VERSION__`, `__APP_TITLE__` and `__FLAVOR__` in it, as in every staged
text file.

`tests/nav/run.py` is the executable version of this contract, for every flavor: it stands in for
the TV (the root service, and Home Chooser's service for the flavor that uses it) and checks what
the launcher does with the answers, including when Home Chooser is missing, not set up yet, or
has not granted its permission.
