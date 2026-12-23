# Field notes

What was learned while building this launcher on a rooted LG TV (webOS 7.6 "Rockhopper",
Realtek k8lp SoC, 1.2 GB RAM). These are observations on one device: check them on yours.

## Platform limits

- **Some luna calls are closed to Dev Mode apps, `launch` is not.** On webOS 6+/7,
  `listLaunchPoints`, the input list and the like answer *Denied method call*. The launcher routes
  those through the Homebrew Channel root service (`luna://org.webosbrew.hbchannel.service/exec`),
  which runs `luna-send` as root. `applicationManager/launch` is open, so apps are launched
  directly (about 60 ms); the root service is only the fallback.
- **The root service sleeps.** It exits after some 10–20 s without a request, and the next call
  then waits about 4 s for it to start (42 ms when awake). Nothing the user is waiting on should
  depend on it: launches do not, and focusing the Customize button wakes it before the popup
  needs it.
- **The app sandbox cannot load `file://` outside its own folder.** App icons are therefore copied
  into the app directory (`sync-icons.sh`).
- **The HBC exec service kills what it spawns.** A daemon started from it dies with the call,
  unless it is detached with `start-stop-daemon -b`. That is how the editor backend survives for
  the life of the Customize popup, and only for that long.
- **WAM caches a web app by version.** After changing files in place, bump `appinfo.json`'s
  version (or restart the TV) to be sure the new code is loaded.
- **An IPK built with GNU `ar` does not install** (*IPK Extraction Failure*): its member names end
  with a slash. `scripts/build-ipk.sh` writes the container itself.

## Startup time

Measured by photographing the screen every 100 ms during a cold launch:

| After the launch call | What happens |
|---|---|
| 0.35 s | the system shows the splash |
| 0.6 s | the page starts loading (process spawn — outside the app) |
| 0.9–1.6 s | the app has painted its first frame (0.3–1.0 s after the page started, depending on load) |
| 2.0–2.9 s | the system reveals the app, about 1.1 s after that first frame |

- The last second is the system's own opening transition. It does not depend on the splash
  (`noSplashOnLaunch` just leaves the previous screen frozen for as long), nor on the page's
  `load` event (starting after it changed nothing).
- A background app is not kept: coming back to the launcher is always a cold start. LG's own
  Home is preloaded by the system; a Dev Mode app cannot ask for that.
- What the app can do is say at once where the user is landing. `splashBackground` names an image
  the system shows from 0.35 s on, instead of its default grey screen with a spinner: the flavor's
  icon in large with its title.
- The system re-reads that file at every launch, so a launcher with root can replace it with a
  capture of its own screen (the capture service writes a 100 KB JPEG) and show its real layout
  from 0.35 s on. This was built, measured, then removed: every layout change, and every passage
  of the wallpaper from day to night, cost a capture in RAM and a write to the TV's flash, and
  blanked the clock and the focus for 0.2 s. On a 1.2 GB TV with soldered storage, a static image
  is the better trade. Keys pressed during the splash are lost either way.
- An in-place upgrade replaces the packaged files but leaves the others in the app directory
  (the synced icons): whatever is written there must survive, or detect, a new version.
- Launch times vary a lot from one day to the next on the same TV (2-3 s one day, 4-5.5 s the
  next, every app alike): compare builds back to back, never against an earlier day.
- For comparison, Homebrew Channel takes 3.3–4.5 s to show its screen on the same TV.

## Remote keys

- The app-shortcut keys (Netflix, Disney+, Prime Video, Rakuten TV) never reach a web app's `keydown`,
  and they do not show up on `/dev/input/event*` either. LG Input Hook catches them by injecting
  native code into the input daemons; a userspace reader cannot.
- Consequence: the editor's "capture" works for ordinary keys only. For the shortcut keys the
  editor uses their usual codes, editable by hand: `773` Home, `1037` Netflix, `1042` Disney+,
  `1038` Prime Video, `1044` Rakuten TV.
- Never empty Input Hook's `keybinds.json` to "pause" it: without a binding, the key falls through
  to the firmware (on the test TV it started the Netflix installer).

## Home Chooser 0.3.0 on this TV: the memory manager breaks on a symlinked policy file

Fixed in Home Chooser 0.3.1, which no longer sets up a keep list on webOS 4.0 to 9.x: see the end
of this section. What follows is what 0.3.0 did.

Making the launcher the *system* Home with webosbrew Home Chooser was first tried once on top of
Input Hook: within minutes the TV lagged, then froze (swap 95 % full, `kswapd0` near 50 % CPU).
A second, controlled trial (Home Chooser 0.3.0, webOS 7.6.0, Realtek k8lp, 1.2 GB RAM, under the kill switch
of `scripts/tvguard.sh`) isolated the mechanism.

To keep the chosen launcher alive, Home Chooser links `/home/root/memorymanager-conf.json` to a
copy of the stock policy with the launcher added to `KeepOnLaunchEx`, then restarts LG's memory
manager, `memchute`. On this TV `memchute` does not survive that link. Same launches
(three small apps in a row) in every case, one run each:

| `/home/root/memorymanager-conf.json` | `getPolicy` | background apps on a launch |
| --- | --- | --- |
| absent (stock), before and after the trial | answers | closed |
| regular file, byte-identical copy of the stock file | answers | closed |
| regular file, stock + the launcher in `KeepOnLaunchEx` | answers | closed |
| regular file, same content minified | answers | closed |
| regular file, same content, keys in Home Chooser's order | answers | closed |
| **symlink** written by Home Chooser 0.3.0 | **`memchute` dies (SIGSEGV), 6 calls out of 6** | **all kept** |
| **symlink** to that same content in `/tmp` | **dies** | **all kept** |
| **symlink** to that same content in `/home/root` | **dies** | **all kept** |
| **symlink** to the stock file itself, `/etc/palm/memorymanager-conf.json` | **dies** | not measured |

The shortest way to see it, as root, and to undo it:

```sh
ln -s /etc/palm/memorymanager-conf.json /home/root/memorymanager-conf.json
systemctl restart memchute; sleep 6
luna-send -n 1 luna://com.webos.memorymanager/getPolicy '{}'   # "Message status unknown."
dmesg | grep 'memchute.service: Main process exited' | tail -1  # code=killed, status=11/SEGV
rm -f /home/root/memorymanager-conf.json; systemctl restart memchute
```

With the link in place, and once `memchute` has died and been restarted by systemd, nothing is
closed any more when an app starts; on 1.2 GB of RAM a few heavy apps are then enough to fill the
swap, which is what the first trial looked like. Removing the link
and restarting `memchute` restores the stock behaviour at once, without a reboot.

What this does not show: why `memchute` mishandles the link (its code was not read); whether
apps are also kept when nothing has called `getPolicy` — every launch measured with a link came
after that call had killed `memchute` once, and what called it during the first trial is unknown; whether
other models or firmwares do the same (Home Chooser's notes list 7.6 among the versions it was verified on);
and what two key-interception layers do together — Home Chooser's key filter never became active
in this trial. Each case was run once.

Reported as [home-chooser#30](https://github.com/webosbrew/home-chooser/issues/30). A regular
file at the same path works, including the keep list, and so does a bind mount of a tmpfs copy
over the stock file (no crash, the listed app kept, the others closed).

Home Chooser 0.3.1 removed the keep list on webOS 4.0 to 9.x: its notes say `memchute` only takes
a regular file there and loads no policy at all from a link, on every binary they read from 6.5 to
8.3. Tried on the same TV, with the legacy flavor chosen as Home through Home Chooser's service:

| With Home Chooser 0.3.1, a launcher chosen | Seen |
| --- | --- |
| `/home/root/memorymanager-conf.json`, mounts over the stock file | none |
| `memchute` | same process as at boot, no restart, no exit in `dmesg` |
| `getPolicy` | answers, byte-identical to the stock reply |
| background apps on a launch, the launcher included | closed, as without Home Chooser |
| `applicationManager/launchDefaultApp {"category":"home"}` | opens the chosen launcher |

The price of the fix: the chosen launcher is no longer kept alive on these releases, so coming
back to it is a cold start, as for any app. Not tried: the remote's Home button, Back and a boot
with a launcher chosen (Home Chooser's key filter was not active in this trial either).

## Coming back from the background

`"handlesRelaunch": true` in `appinfo.json` means "the page brings itself back": when the app is
launched while it is still alive in the background, the system only sends `webOSRelaunch` and
shows nothing until the page calls `PalmSystem.activate()`. Without a handler the Home button
looks dead — invisible as long as the TV closes the launcher at every launch, obvious as soon as
it does not. The launcher no longer sets the flag (the system brings it to the front) and
activates itself on `webOSRelaunch` anyway.

The launcher itself is passive (a web page that intercepts nothing), so nothing in it ties it to
one Home mechanism or the other: that is what the flavors are for.

## Reading the TV's health

- On this SoC an idle load average around 30 is normal: it counts the kernel's video and audio
  threads, which sit in uninterruptible sleep without using CPU. Look at swap, `kswapd0` and idle
  CPU instead.
- With 1.2 GB of RAM the TV saturates when several heavy apps stay open; swap is not reclaimed
  until a reboot.

## Performance choices

- Wallpaper: a CSS gradient by default; a photo must be a JPG, 1920×1080, under 300 KB. No
  full-screen PNG, no animated SVG.
- Startup paints from a local cache first, then refreshes app list, config and icons in the
  background.
- Folders: move whole planes, never items. A first design was a ring whose items were placed by
  script at every frame, over a blurred backdrop; it stalled on this SoC. The current one is a
  window in front of the Home, which goes one step down inside a box drawn with CSS 3D: only
  `transform` and `opacity` change, on three planes. Longest gap between two frames, measured in
  the page on the TV (four runs each; 17 ms is a steady 60 frames a second):

  | | ring | window, drawn at opening | window, prepared at focus |
  | --- | --- | --- | --- |
  | open | 60 to 560 ms | 159 to 1207 ms | 34 to 98 ms |
  | next item | 177 to 182 ms | 23 to 91 ms | 24 to 38 ms |
  | close | 191 to 326 ms | 116 to 140 ms | 17 to 18 ms |

  What made the difference between the last two columns: the planes are set up when a folder
  takes the focus (150 ms later, put away when it leaves), not when it opens; the walls are only
  as long as the step (long walls were large pictures to draw, and cost some 40 MB while open);
  the icons are decoded ahead. These are gaps between frames of the page's own thread: a proxy
  for what the eye sees, not a recording of the screen.
- `backdrop-filter: blur()` over the whole screen is one of the costly things here: the ring had
  one.
