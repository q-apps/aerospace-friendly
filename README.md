# AeroSpace, friendly fork

<img src="./resources/Assets.xcassets/AppIcon.appiconset/icon_512@2x.png" width="160" align="right" alt="App icon">

A personal fork of [AeroSpace](https://github.com/nikitabobko/AeroSpace), the tiling window manager for macOS.
It does the same job, but you set it up in a Settings window instead of a config file.

This fork isn't affiliated with or supported by the AeroSpace project.
For the original app, go to [nikitabobko/AeroSpace](https://github.com/nikitabobko/AeroSpace).

## What's different

- **Settings window.** Workspaces, apps, the bar and general options are all set here. No TOML needed.
- **Simple workspaces.** You start with one and add more as you need them.
  Each has its own name, shortcut, layout, monitor and list of apps that open there.
- **Three layouts.** Tiles puts windows side by side, Accordion stacks them, and Floating leaves them alone like normal macOS windows.
- **Always-floating apps.** Pick apps that should never be tiled, in any workspace.
- **Workspace bar.** Shows every workspace and the apps open in it. Click one to go there.
  It can sit at the top or bottom of the screen, or be hidden.
- **Shorter menu.** The menu bar icon opens Settings and little else.

## Install

There is no ready-made download yet, so you build it yourself. It has only been tested on macOS 26 with Apple silicon.

1. Install Xcode, or its command line tools with `xcode-select --install`. You need Swift 6.2 or newer.
2. Build it:

   ```bash
   git clone https://github.com/q-apps/aerospace-friendly.git
   cd aerospace-friendly
   swift build
   ```

3. Quit the original AeroSpace if it's running, then start this one:

   ```bash
   .build/debug/AeroSpaceApp
   ```

4. macOS asks for Accessibility permission, which the app needs to move windows.
   Because you started it from a terminal, the permission goes to your terminal app.
5. Click the menu bar icon and choose **Settings…**. The Getting Started page covers the basics.

The app stops when you close that terminal window, and "Start AeroSpace when I log in" has no effect in this kind of build.
Keep the `aerospace-friendly` folder where it is, because the app reads its default settings from there.

> [!NOTE]
> `brew install --cask nikitabobko/tap/aerospace` installs the original AeroSpace, not this fork.

## Default shortcuts

| Action | Shortcut |
| --- | --- |
| Move focus left, down, up, right | `⌥H` `⌥J` `⌥K` `⌥L` |
| Move the window left, down, up, right | `⌥⇧H` `⌥⇧J` `⌥⇧K` `⌥⇧L` |
| Make the window smaller, bigger | `⌥-` `⌥=` |
| Tiles layout, Accordion layout | `⌥/` `⌥,` |
| Go to a workspace | `⌥` + its key |
| Send the window to a workspace | `⌥⇧` + its key |

The Keyboard Shortcuts page in Settings lists the rest.

## If you already use AeroSpace

- Your `~/.aerospace.toml` is still read, and the app never changes it.
- Choices made in Settings are saved in `~/.config/aerospace/settings-ui.json` and win over the config file.
- Shortcuts in your config file for workspaces that aren't in the Settings list are ignored.
  To keep your own list, turn on **Use the workspace list from my config file instead** on the General page.
- The [AeroSpace guide](https://nikitabobko.github.io/AeroSpace/guide) and
  [command list](https://nikitabobko.github.io/AeroSpace/commands) still apply to everything this fork doesn't change.

## Development

Run the tests with `swift test`. [dev-docs/development.md](./dev-docs/development.md) comes from the original project and covers the full build setup.

## Credit and licence

AeroSpace was created by [Nikita Bobko](https://github.com/nikitabobko), and most of the code here comes from that project.
Both are under the [MIT licence](./LICENSE.txt).
