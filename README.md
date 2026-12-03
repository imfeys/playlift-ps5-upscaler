# PlayLift: PS5 Remote Play & Capture Card Upscaler

**PlayLift makes PS5 Remote Play and capture-card gameplay look better on a Windows PC**, in real
time: AI upscaling to 4K and beyond, denoise, anti-aliasing, HDR and frame generation, for
playing, streaming and recording.

It is a focused, redesigned interface for [Veyra](https://github.com/Likely7/Veyra-NRVideo) that
keeps only the two live inputs, a **capture card** (HDMI from a PS5, PS4, Xbox, Switch or second
PC) and **PS5 Remote Play** over your network, with the full real-time enhancement chain intact:

- super resolution (RTX Video SR, DLSS and the other upscalers Veyra ships)
- NR enhancement, video denoise, anti-aliasing
- RTX Video HDR, HDR curve and metadata, colour wheels / curves / mixer
- frame generation (DLSS FG, XeSS, VFG) and display sync
- screenshots, recording, instant replay and the virtual camera
- controller passthrough, key mapping and the controller panel

The engine is Veyra's own C++ / D3D12 code, unchanged except for one small preferences patch
(see below). This fork replaces the QML user interface.

> PlayLift is an unofficial fork of Veyra and is not affiliated with or endorsed by Sony
> Interactive Entertainment. PlayStation and PS5 are trademarks of their owners.
> Download Veyra itself only from the official
> [Likely7/Veyra-NRVideo releases](https://github.com/Likely7/Veyra-NRVideo/releases) and check
> the file against that release's `SHA256SUMS.txt`. The original README is kept as
> [README.upstream.md](README.upstream.md).

## What changed

| | Veyra | PlayLift |
|---|---|---|
| Sources | files, images, network, screen, PC stream, capture card, PS5, Xbox | capture card, PS5 |
| Pages | Home, Minimal, Pro (list / node), Export, Settings | **Home**, **Play**, **Settings** |
| Navigation | auto-hiding top dock | navigation rail on the left; slim top bar with page name, live status and window buttons |
| Look | dusk / classic palettes, sunset gradients, intro animation and music, portrait backgrounds | one "midnight" theme (navy, rounded cards), accent lime / blue / teal / violet / amber / white |
| Home | file browser and recent files | greeting, large PS5 and capture-card cards, resume strip, three-step "how it works" |
| Effects | always-open tabbed inspector with meter cards under the picture | **effects dock** under the picture: one tile per effect with an on/off switch and its status; a tap opens that effect's panel beside the picture |
| Stats | three meter cards always on screen | a **Stats** panel (signal, processing order, GPU time per stage, frame pacing), plus an fps chip in the top row |
| Top row | seek bar, speed, subtitles, playlist | source switcher, LIVE / FROZEN, fps, sound, screenshot, record, share (virtual camera, instant replay), Focus, fullscreen |
| Settings | 220 px side menu | category chips over one centred column |
| Dialogs | centred pop-ups | drawers that slide in from the right |
| Fullscreen bar | media-player bar | live bar: status, freeze, audio, volume, screenshot, record, effects panel, controller, lock |

Removed outright: the node editor, export page, playlist, file / network / screen / PC sources,
Xbox streaming as a source, subtitle and live-translation settings, sponsor and portrait panels,
and the GTA-themed artwork. (The Xbox *controller* host picker stays, because the controller panel
uses it with a capture card.)

Every effect Veyra's list mode offered is still there, each with its full set of controls:
Upscale, Denoise, Anti-alias, AI detail (NR layers, stabiliser, inference reuse, protected areas),
HDR, Frame gen, Color, Face, Sound, Display and Stats. "Reset all effects" now asks first.

## Files

- `qml/Veyra/` is the whole interface. New files are `NavRail.qml`, `TitleBar.qml`,
  `SourceCard.qml`, `LiveBar.qml` and `logo-mark.svg`. `Main.qml`, `HomePage.qml`, `ProPage.qml`
  (layout), `Theme.qml`, `DialogLayer.qml`, `FullscreenBar.qml`, `VBackdrop.qml` and
  `VAccentFill.qml` are rewritten. `SettingsPage.qml` and `DialogHost.qml` are trimmed and restyled.
- `src/ui/bridge/Preferences.cpp` accepts the new accent names and saves the `liveFocus` switch.

## Trying it on an official build (no compiler needed)

The interface is plain QML files loaded from next to the executable, so it can be dropped into an
official **portable** Veyra 2.2.3:

1. Extract the official portable ZIP to a folder of its own.
2. Rename its `qml\Veyra` folder to `qml\Veyra.original`.
3. Copy this repository's `qml\Veyra` folder in its place.
4. Run `veyra_qml_ui.exe`.

Without the C++ patch, the official build cannot save the new accent colours (lime, blue, teal, violet)
or the Focus switch. The interface keeps them for the session and falls back to the default on the
next launch. Orange / amber and white are saved as before. Veyra's own updater replaces the
interface with the official one when it updates.

## Building

The full build (engine plus interface) is unchanged from Veyra. See
[docs/DEVELOPMENT.md](docs/DEVELOPMENT.md) and the GitHub Actions workflow in
`.github/workflows/windows-build.yml`, which builds on a Windows runner.

Not yet adapted to this fork:

- the QML tests in `tests/qml` (some still load the removed playlist window and pages)
- the installer artwork step in `scripts/package-windows-installer.py`, which composes the
  removed dusk backdrop and wordmark images
- the interface translations: new text is English in every language; existing text keeps its
  translations from `i18n/catalog.json`

The CI workflow builds only `veyra_qml_ui` and stages a portable folder, so it is not affected.

## Testing done

The interface was loaded on an official Veyra 2.2.1 NVIDIA runtime with a private data directory.
Home, Play (with the Upscale, Frame gen, Color and Stats panels open), Settings and the
capture-card dialog drawer opened without errors from the new files, at 1280 × 800 and 1024 × 680. Messages about missing bridge properties come from the 2.2.1 engine being
older than this source and also occur with the original interface. A live capture-card or PS5
session, and the fullscreen bar during one, have **not** been tested yet.

## License

Same as Veyra: original code GPL-3.0 ([LICENSE](LICENSE)). The combined Chiaki-based PS5
streaming is also subject to AGPL-3.0 and its OpenSSL exception (`licenses/remoteplay`).
See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md). Proprietary runtimes and models are not
part of this repository, as upstream.
