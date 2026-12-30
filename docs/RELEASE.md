# Release

Texts, pictures and open points for giving Stormglass to others.

## Texts

**Name:** Stormglass

**Tagline:** See what's brewing on your Mac.

**One sentence:** Hold a key and see how busy your Mac is, and which app is behind it.

**Description:**

> Your Mac feels slow, or the fans are running. Hold ⌃⌥⌘M and a glass panel shows why: processor, graphics, memory, disk, network and power, each with the app that uses most of it. Let go and the panel is gone.
>
> - **Plain names.** `mds_stores` becomes "Spotlight index", with a hint on what usually keeps it busy.
> - **Stuck apps.** An app that stops responding shows up, with how long it has been stuck.
> - **Stays out of the way.** No Dock icon, and a menu bar icon only if you want one. Your keyboard focus stays where it is.
> - **Quiet.** While the panel is hidden, Stormglass measures nothing.
> - **Private.** No permissions, no analytics. It goes online only to check for updates, and you can turn that off.
>
> Free and open source. For Macs with Apple silicon and macOS 26 or later.

**Keywords:** system monitor, activity monitor, CPU, GPU, memory, network, power, process, keyboard, menu bar

## A new version

1. Set the version in `Resources/Info.plist`, describe it in `CHANGELOG.md`, commit and push
2. `NOTARY_PROFILE=stormglass scripts/release.sh`
3. Copy the zip to `dist.noindex/release-<version>/` and attach it to a release on GitHub
4. `DEPLOY_HOST=… website/deploy.sh`. From then on, running copies offer the new version

## Pictures and video

```sh
swift run StormglassPromo stills dist.noindex/promo
swift run StormglassPromo video dist.noindex/frames
ffmpeg -framerate 30 -i dist.noindex/frames/%04d.png -c:v libx264 -preset slow -crf 18 -pix_fmt yuv420p -movflags +faststart dist.noindex/promo/stormglass.mp4
```

The stills are 2880 × 1800, the video is 1920 × 1200 without sound. Readings are made up and the glass is imitated.

## Must be done before the release

- [x] Store the notary credentials, then run `scripts/release.sh`
- [ ] Download the zip with a browser and open it on another Mac
- [ ] Try by hand: hold, tap, ⇧, ⌥, drag, double-click, the four buttons, the right-click menu
- [ ] Try the menu bar icon by hand: click, click elsewhere, right-click, drag out with ⌘, turn off in Settings, second display
- [ ] Look at the real glass on bright and dark wallpapers
- [ ] Test on macOS 26: the energy fields per app were only checked on 27. README and website say so
- [x] Decide on the name and the domain: getstormglass.com. "Storm Glass" is also a weather service with an API; trademarks are unchecked
- [x] Decide where people download it: getstormglass.com and the releases on GitHub

## Should be done

- [ ] Try with VoiceOver: does ⌃⌥⌘M get through, and is the panel read out?
- [ ] Unplug a display while the panel is kept open
- [ ] Add a contact address and a link to the project in Settings, once there is a public one

## Could come later

- [ ] Homebrew cask
- [ ] German translation
- [ ] A Mac with Intel processor is not supported and not planned

The Mac App Store is not possible: its sandbox hides which app causes the load, and Stormglass uses private interfaces.
