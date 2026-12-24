<p align="center">
  <img src="Resources/AppIcon.png" width="160" alt="HiddenBar">
</p>

<h1 align="center">HiddenBar</h1>

<p align="center">Hide menu bar icons in one click. Native Swift, works on macOS 27.</p>

## Install

```sh
brew install --cask noahsmo/tap/hiddenbar
```

Or download the zip from [Releases](https://github.com/NoahSmo/HiddenBar/releases) and move `HiddenBar.app` to `/Applications`.

## Usage

- <kbd>⌘</kbd>-drag icons to the left of the `|` separator to hide them. Icons on its right stay visible.
- Click the chevron to show / hide them.
- On macOS 27, allow HiddenBar in *System Settings › Privacy & Security › Accessibility* when asked. Without it, HiddenBar can't hide icons.
- Right-click the chevron for *Settings*, *Launch at login*, *Check for updates* and *Quit*.
- Can't find the chevron? Open HiddenBar again: it shows all icons.

In *Settings* you can hide the icons again automatically after a delay, choose whether they are hidden at launch, and turn on the <kbd>⌃⌥⌘H</kbd> shortcut. HiddenBar is available in English and French.

### Good to know on macOS 27

- Accessibility is only used to see which icons are left of the separator.
- Icons are hidden per app: an app with several icons is hidden only if all of them are left of the separator.
- Apple's own icons (Wi-Fi, battery, clock…) stay visible.
- While icons are hidden, macOS ignores clicks on the clock and also hides Focus and Now Playing.
- macOS also hides icons of apps that run from outside `/Applications`.
- The macOS `«` button can still appear if the remaining icons don't fit.
- This uses a private macOS feature, which Apple may change. If Apple removes it, HiddenBar widens the separator instead, which makes the `«` button appear.

### Automation

Use these links from Shortcuts, Raycast or a script, e.g. `open hiddenbar://toggle`:

`hiddenbar://toggle` · `hiddenbar://show` · `hiddenbar://hide` · `hiddenbar://settings`

### On a Mac with a notch

macOS only shows the icons that fit to the right of the notch. If you have many, some may stay in the macOS overflow area even when HiddenBar shows everything.

HiddenBar checks GitHub Releases once a day. When a newer version exists, the right-click menu shows *Update available*. Update with `brew upgrade --cask hiddenbar` or download the zip.

Keep the app in `/Applications`: macOS 27 remembers icon positions per app location.

## Build

```sh
./build.sh            # build, install to /Applications, launch
./build.sh --release  # build zip + sha256 for a release
swift test            # run the tests
```

Requires Xcode 15+, macOS 13+.

## License

[MIT](LICENSE)
