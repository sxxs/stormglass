# Stormglass

See what's brewing on your Mac.

Stormglass shows how busy your Mac is, and which app is to blame, for as long as you hold a key.

![The panel over a text window: a video conversion keeps processor and disk busy](docs/images/glance.png)

Press ⌃⌥⌘M. A small panel appears over whatever you are doing, with one row each for CPU, GPU, memory, disk, network and power: a coarse level meter, the total, and the process at the top. Let go and it is gone.

It is for the quick look in between. Until now that meant opening Activity Monitor and working through its tables, or installing a complete monitoring tool.

Stormglass has no Dock icon and no menu bar icon. While the panel is hidden, it measures nothing.

A storm glass is a sealed glass whose crystals were said to announce the weather. Captain Nemo has one on board the *Nautilus*. The real ones were notoriously unreliable; this one is meant to do better.

## Use

| | |
|---|---|
| Hold ⌃⌥⌘M | shows the panel until you let go |
| Tap ⌃⌥⌘M | keeps the panel open; tap again to close it |
| Tap ⇧ while it is open | switches between the top process and the top three |
| Tap ⌥ while it is open | keeps the panel open until you close it |
| Drag the panel | moves it; Stormglass remembers the place |
| Double-click the panel | puts it back |

With the pointer on the panel, small buttons appear: more, keep open, settings, close.

An open panel closes by itself after 20 seconds, unless the pointer is on it or VoiceOver is running. The keyboard focus stays in the app you are working in.

The first values appear after a fraction of a second. They come from a very short measurement, so they are rough and shown slightly fainter. A thin line along the bottom edge fills while they settle, which takes about two seconds. After that they update every second.

A panel that you keep open measures every two seconds, which takes about 3 to 4 percent of one processor core. While other windows cover it completely, it measures nothing. ⇧ and ⌥ then work only with the pointer on it, because you are probably typing elsewhere.

### Apps that do not respond

If an app stops answering, a row for it appears at the bottom: "Slow to respond" after 5 seconds, "Not responding" once macOS itself says so, after about 15. Both count from the first click or key press that the app left unanswered. An app that hangs unnoticed, without anyone clicking it, does not show up; Activity Monitor has the same limit.

### Power

The figure on the left is what the whole Mac draws, including the display. The figure for each app is an estimate by macOS and covers only processor, graphics and Neural Engine, so the apps normally add up to less than the total. Right after a load starts, the meter lags a second or two; until then the figure on the left is at least the sum of the apps. It is not the "Energy Impact" of Activity Monitor, which has no unit.

**Settings:** click the gear that appears with the pointer on the panel, right-click the panel, or open Stormglass again while it is running. There you can change the shortcut and the closing time, let Esc close the panel, open Stormglass at login, or quit it.

If the shortcut does nothing, another app may have taken it. Stormglass cannot always detect that; record a different one.

The panel follows the system's light or dark appearance. To pin it, run `defaults write de.dominikherrmann.stormglass appearance dark` (or `light`) and start Stormglass again.

### What the names mean

![The top three processes per row, with plain names for the services of macOS](docs/images/services.png)

Background services of macOS carry names like `mds_stores` or `lsd`. Stormglass shows them in plain words ("Spotlight index", "App registry") with the real name next to it. The three-process view adds what usually keeps such a service busy. These hints come from a built-in list; for services that are not on it, Stormglass uses the first line of the manual page.

- "likely Safari" next to "Screen drawing" is a guess: Safari is the app that uses the graphics chip most at that moment.
- "Network drive" is traffic of macOS itself while a server volume is connected. macOS does not say which app reads or writes there.
- Only programs from the protected part of macOS are translated. Anything else that calls itself `lsd` keeps its bare name.

### From other apps

LaunchBar, Hammerspoon, scripts and anything else that can open a URL can control the panel:

```sh
open -g stormglass://toggle        # also stormglass://show, stormglass://hide, stormglass://pin and stormglass://settings
open -g "stormglass://show?top=3"  # three processes per row
```

`-g` leaves the app in front where it is. In Hammerspoon, use `hs.execute("open -g stormglass://toggle")`.

## Install

Stormglass needs macOS 26 or later and a Mac with Apple silicon. So far it has only been tested on macOS 27.

Move `Stormglass.app` to your Applications folder and open it. At the first start, a window shows the shortcut and lets you practise it; the settings bring it back. It asks for no permissions. To remove it, turn off "Open at login", quit it and delete the app. `defaults delete de.dominikherrmann.stormglass` removes its settings.

Stormglass tells you about new versions and installs them if you agree. You can also check in Settings, or download the new version and open it: it quits the old one and takes over.

## Privacy

Stormglass has no analytics and writes no log of what it measures. It stores only its settings.

It connects to the internet for one purpose: every 7 days it asks getstormglass.com for the number of the newest version, for the first time a week after the first start. The request carries nothing about you or your Mac, and the server keeps no IP addresses. You can turn this off in Settings. Stormglass downloads a new version only after you agree, and installs it only if it is signed by the same developer and notarized by Apple.

It sees process names and how much each process uses, not what the processes do.

## Private interfaces

macOS has no public way to ask which process is using the network, or how much some system processes use. Stormglass therefore relies on interfaces that Apple does not document:

- the NetworkStatistics framework, for traffic per process (the system tool `nettop` adds the traffic of macOS itself)
- `coalition_info_resource_usage`, for the CPU, disk and energy use of apps including system processes
- `responsibility_get_pid_responsible_for_pid`, to tell which app a helper process belongs to
- undocumented fields in the graphics driver's registry entry, for GPU use
- the system management controller, for the power the whole Mac draws
- `CGSEventAppUnresponsiveStatus`, for apps that do not respond

A macOS update can break them. Stormglass then falls back to the system tools `nettop` and `ps`, or leaves a value out. These interfaces are also why Stormglass cannot be in the Mac App Store.

## Limits

- The numbers will not match Activity Monitor exactly: the time windows are different, and Stormglass adds up processes that belong together.
- The meters are deliberately coarse and not linear. Their low end is stretched, so that one busy core or a slow download is visible at all; the figure beside the meter is the exact one.
- Behind a VPN, traffic can be counted for the VPN as well as for the app that causes it. Stormglass tries to name the app.
- Stormglass is no security tool. A program that wants to hide can pass itself off as something else, for example as a VPN.
- The hints on what keeps a service busy are typical reasons, not a diagnosis of your Mac.
- A program that runs for less than a second, such as a single compiler call, is counted for the app that started it.

## Build

You need Xcode 26 or later.

```sh
swift test
scripts/build-app.sh    # makes dist.noindex/Stormglass.app
```

The script signs with the Developer ID Application identity in your keychain. Without one, it signs ad hoc, which is enough for your own Mac. Set `SIGN_IDENTITY` to choose another identity.

To give the app to others, have Apple notarize it. `release.sh` insists on a clean working tree, runs the tests, builds and notarizes:

```sh
xcrun notarytool store-credentials my-profile --apple-id you@example.com --team-id TEAMID
NOTARY_PROFILE=my-profile scripts/release.sh
```

This makes `dist.noindex/Stormglass-<version>.zip`.

The pictures and the video come from `swift run StormglassPromo stills <folder>` and `video <folder>`, with made-up readings and imitated glass, so that no screen content gets into them.

The package also contains `stormglass-cli`, which prints the same readings in the terminal: `swift run -c release stormglass-cli --help`.

## How it was made

Stormglass was built with [Claude Code](https://claude.com/claude-code).

## License

MIT, see [LICENSE](LICENSE).
