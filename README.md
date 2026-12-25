# Toplight

[Türkçe](README.tr.md)

Toplight turns the MacBook notch into a small control panel. Move the pointer to the notch and the panel opens.

- **Music:** Spotify and Apple Music
- **Tray:** hold files and AirDrop them
- **Claude Code:** open sessions and what each one is doing
- **Controls:** volume, brightness, Wi-Fi and battery
- **Brain summary:** only for Macs that run the DaSoftBrain Control Center; off everywhere else

Use the gear at the top right to choose modules, their order, the panel size, the color and whether Toplight opens at login. The interface is in English and Turkish and follows your system language.

## Requirements

- macOS 15 or later
- Xcode or the Command Line Tools with Swift 6 (`xcode-select --install`)

On a Mac without a notch, the panel opens from a small strip at the top center of the screen.

## Install

```bash
git clone https://github.com/devaeterne/toplight.git
cd toplight
./install.sh
```

This builds the app on your Mac, puts it in `~/Applications` and opens it.

Update to the latest version:

```bash
./install.sh --update
```

Uninstall:

```bash
./install.sh --uninstall
```

If you turned on opening at login, turn it off in the settings before uninstalling.

## Permissions and privacy

- Toplight makes no network requests of its own and sends no data.
- **Automation** is requested the first time you press a music button, and may be requested again after an update. To avoid that, install with your own signing identity: `SIGN_ID="Apple Development: …" ./install.sh`
- **Claude Code:** reads `~/.claude/sessions/*.json` and the end of session logs. It changes no hooks or settings. The format is undocumented, so a Claude Code update may break this module.
- **Tray:** stores only file paths. Files are never copied or deleted.
- **Brightness:** macOS has no public API for this, so Toplight uses the private DisplayServices framework. If it is missing, the slider is hidden.
- **Wi-Fi:** the network name is not shown, because macOS requires Location permission for it.
- **Brain summary:** reads the Control Center's local file and the local quota records of Codex and the dispatcher. It never triggers a new measurement.

## Development

    swift test
    ./build.sh        # dist/Toplight.app

`--pinned` keeps the panel open, `--settings` starts in the settings, and `--snapshot file.png` saves an image of the panel and quits.

User-facing text is written in English inside `L(…)`. Translations are in `Resources/<language>.lproj`.

## License

[MIT](LICENSE)
