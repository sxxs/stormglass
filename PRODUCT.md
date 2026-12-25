# Product

<!-- impeccable:product-schema 1 -->

## Platform

web

(The website. The product it presents is a native Mac app.)

## Stack

Static HTML and CSS, a few lines of JavaScript, no framework and no build server. Follows the owner's existing site flipschach.de: Apache, relative paths, a Content-Security-Policy without inline script, no third-party requests.

## Users

People who know their way around a Mac: they know Activity Monitor, use keyboard shortcuts, and wonder what `mds_stores` is doing right now. Their situation: the fans run or something feels slow while they are in the middle of other work.

## Product Purpose

Stormglass shows, for as long as a key is held, how busy the Mac is and which app is behind it. The website succeeds when such a person understands that in seconds and downloads the app.

## Positioning

Hold ⌃⌥⌘M to look, let go and it is gone. Nothing is measured while the panel is hidden. Background services of macOS get plain names and a hint on what usually keeps them busy.

## Operating Context

The panel appears over whatever the user is doing and never takes the keyboard focus. Six rows: CPU, GPU, memory, disk, network, power. Each has a meter of eight segments, a total and the app at the top. Tap instead of hold keeps it open for 20 seconds; ⇧ shows the top three, ⌥ keeps it open, dragging moves it.

## Capabilities and Constraints

- macOS 26 or later, Apple silicon. Free, MIT licence.
- No permissions, no analytics. The only network connection is the update check: every 7 days, to getstormglass.com only, can be turned off, installs nothing without asking.
- Not in the Mac App Store: the sandbox hides which app causes the load, and the app uses private interfaces.
- Figures differ from Activity Monitor; power per app is an estimate; not a security tool.
- The app is in English only.
- Open: the app is not notarized yet, so there is no download yet. The source repository is private, so the site must not call it open source.
- Open: domain, final contact address.

## Brand Commitments

- Name: Stormglass. Tagline: "See what's brewing on your Mac."
- Icon: a sealed storm glass with pale crystals, the middle one glowing orange (Resources/AppIcon.icns).
- A storm glass is a sealed glass whose crystals were said to announce the weather; Captain Nemo has one on board the Nautilus. The real ones were unreliable.
- The owner asked for a landing page without the usual cheap SaaS flair.

## Evidence on Hand

- The panel rendered from the real interface with made-up readings: Sources/StormglassPromo, dist.noindex/promo.
- The list of plain names: Sources/SamplerCore/SystemServices.swift.
- No users, testimonials, reviews, press or download numbers. Do not invent any.
- Legal notice of the owner: flipschach repository, web/impressum.md.

## Product Principles

1. A glance is enough.
2. Say what is known, and say where it is a guess.
3. Cost nothing while nobody is looking.
4. State the limits as plainly as the features.

## Accessibility & Inclusion

Usable by keyboard and screen reader, readable at 200 percent zoom, reduced motion respected. English and German versions with the same content.
