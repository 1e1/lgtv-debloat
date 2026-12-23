# Contributing

Thanks for your interest in **Home**!

## Ground rules

- **Language:** all code, comments, commit messages, and docs are in **English**.
- **No framework, no bundler:** the launcher is plain HTML/CSS/JS. `make` only assembles files
  (see `flavors/README.md`). Keep it dependency-free and small — it has to be light on the TV's
  k8lp SoC.
- **Core or flavor:** anything that reaches a privileged TV service belongs in a flavor's
  `platform.js`, behind the `PLATFORM` contract; `launcher/` stays the same for every flavor.
- **Performance:** wallpapers are CSS gradients by default; a photo must be a JPG 1920×1080
  under ~300 KB. No full-screen PNGs, no animated SVGs.
- **No emoji in the UI:** webOS doesn't render them all — use the in-house SVG icon set.

## Workflow

1. Fork and branch from `main`.
2. Run `make check test` before anything else: the tests run the app as packaged, off the TV.
   A behavior change comes with its test in `tests/`. Then try it on a real rooted TV when the
   change touches what the tests cannot reach (see the README).
3. Keep changes focused; describe the behavior change in the PR.
4. Open a pull request. If you used AI assistance, disclose it (the webosbrew apps-repo requires it).

Releases are cut from `main` by a tag; which older releases stay is a written policy, applied by
the CI (see “Releases” in the README).

## Security

The on-TV editor's backend must stay **ephemeral** (running only while the Customize popup is open)
and gated by a one-time password. Please don't introduce an always-on server or persistent
credentials.

## Do not commit secrets

Dev Mode keys and host data stay out of git — see `.gitignore` (`webos_rsa`, `*.key`,
`known_hosts`, …). Never commit a private key or a TV's credentials. `make check` scans for
private addresses, home paths and e-mail addresses; list your own terms (device names, app
ids…) in a local `.private-terms` file, which is git-ignored.
