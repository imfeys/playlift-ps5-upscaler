<p align="center">
  <img src="site/img/banner.png" alt="PlayLift: PS5 Remote Play and capture card upscaler for Windows" width="100%">
</p>

<p align="center">
  <a href="https://github.com/imfeys/playlift-ps5-upscaler/releases/latest/download/PlayLift-Setup.exe"><img alt="Download PlayLift for Windows" src="https://img.shields.io/badge/Download-PlayLift_for_Windows-b4f34d?style=for-the-badge&labelColor=0b0f19&logo=windows&logoColor=b4f34d"></a>
  <a href="https://imfeys.github.io/playlift-ps5-upscaler/"><img alt="Website" src="https://img.shields.io/badge/Website-playlift-182236?style=for-the-badge&labelColor=0b0f19"></a>
  <a href="https://github.com/imfeys/playlift-ps5-upscaler/releases/latest"><img alt="Latest release" src="https://img.shields.io/github/v/release/imfeys/playlift-ps5-upscaler?style=for-the-badge&label=Release&color=182236&labelColor=0b0f19"></a>
  <a href="LICENSE"><img alt="License: GPL-3.0" src="https://img.shields.io/badge/License-GPL--3.0-182236?style=for-the-badge&labelColor=0b0f19"></a>
</p>

**PlayLift makes PS5 Remote Play and capture-card gameplay look better on a Windows PC, in real
time.** AI upscaling to 4K and beyond, denoise, anti-aliasing, SDR-to-HDR and frame generation,
in a simple app made for playing, streaming and recording.

PlayLift is a focused, redesigned interface for the [Veyra](https://github.com/Likely7/Veyra-NRVideo)
engine. It keeps the two live inputs, **PS5 Remote Play** over your network and a
**capture card** (HDMI from a PS5, PS4, Xbox, Switch, camera or second PC), and every real-time
effect.

## Download

| | |
|---|---|
| **[PlayLift-Setup.exe](https://github.com/imfeys/playlift-ps5-upscaler/releases/latest/download/PlayLift-Setup.exe)** | **Recommended.** Installs PlayLift for your Windows account (no administrator rights) and fetches the GPU components it needs. |
| [All downloads](https://github.com/imfeys/playlift-ps5-upscaler/releases/latest) | A portable zip, an interface-only pack for Veyra users, and checksums. |

Windows 10 or 11 (64-bit) and a recent GPU: NVIDIA GeForce RTX recommended, AMD Radeon and
Intel Arc supported. Each download is built from this repository by
[GitHub Actions](https://github.com/imfeys/playlift-ps5-upscaler/actions) and carries a
[build attestation](#verify-a-download).

## Screenshots

| | |
|---|---|
| ![Home: pick PS5 Remote Play or a capture card](site/img/home.png) | ![Play: the picture with the effects dock and the Upscale panel](site/img/play-upscale.png) |
| **Home.** Pick where the picture comes from. | **Play.** One tile per effect; tap a tile for its settings. |
| ![Color panel](site/img/play-color.png) | ![Capture card setup drawer](site/img/capture.png) |
| **Color.** Wheels, curves, LUTs and looks. | **Capture card setup**, in a drawer. |

## Features

- **Two live inputs.** PS5 Remote Play (find or enter the console, pair once with your Account
  ID and PIN, play with keyboard, mouse or a controller) and any capture card (device,
  resolution, frame rate, pixel format, HDR and range matching).
- **Upscale.** AI super resolution: RTX Video, DLSS and the other upscalers the engine supports,
  up to 8K.
- **Denoise and Anti-alias** clean up compression noise and jagged edges before upscaling.
- **AI detail.** NR restoration layers, an output stabiliser, inference reuse and protected areas.
- **HDR.** RTX Video HDR turns an SDR picture into HDR, with an HDR brightness curve and metadata.
- **Frame gen.** DLSS Frame Generation and the other frame generators, with HUD protection,
  display sync and low-latency options.
- **Color.** Wheels, curves, mixer, LUTs, looks and presets. **Face** restore and smoothing for
  camera sources.
- **Share.** Screenshots, recording (H.264 / HEVC, microphone), instant replay and a virtual camera
  for OBS and other apps.
- **Play your way.** Fullscreen with a compact control bar (press Home for the effects), a Focus
  mode that shows only the picture, presets for your favourite looks, and a controller panel.

## How it works

1. **Connect.** Pair your PS5, or pick your capture card, on Home.
2. **Pick your effects.** On Play, switch on Upscale, Denoise, HDR or Frame gen in the dock under
   the picture. Tap a tile for its settings.
3. **Play.** F11 or a double-click goes fullscreen. Press Home there to adjust effects.

## FAQ

<details>
<summary><b>Why does Setup download a Veyra package?</b></summary>

The GPU effects need runtime files from NVIDIA, AMD and Intel (and Veyra's NR models) that
PlayLift is not allowed to redistribute. Setup downloads the official Veyra 2.2.2 package from
[Likely7/Veyra-NRVideo](https://github.com/Likely7/Veyra-NRVideo/releases/tag/v2.2.2) on your PC,
checks it against the published SHA-256, and keeps only its GPU component folders. PlayLift's
engine is Veyra 2.2.2, so the files match.
</details>

<details>
<summary><b>Windows says "Windows protected your PC".</b></summary>

PlayLift is new and not code-signed, so SmartScreen warns about it. Choose
**More info → Run anyway**, or check the file first as shown below.
</details>

<details>
<summary><b>Is PlayLift made by Sony or by Veyra's author?</b></summary>

No. PlayLift is an independent fork of Veyra. It is not affiliated with or endorsed by Sony
Interactive Entertainment or by Veyra's author. PlayStation and PS5 are trademarks of their owners.
</details>

<details>
<summary><b>I already use Veyra. Can I keep it?</b></summary>

Yes. PlayLift installs into its own folder. If you only want the new interface, download the
`PlayLift-UI` pack and follow its INSTALL.txt to drop it over an official Veyra 2.2.2 portable.
</details>

<details>
<summary><b>How do I uninstall?</b></summary>

Windows Settings → Apps → Installed apps → PlayLift → Uninstall. This removes PlayLift's folder,
including its settings and presets; a PS5 pairing is kept. Running Setup again to update keeps
everything.
</details>

### Verify a download

Every release file comes from the [Build PlayLift](.github/workflows/build.yml) workflow:

```
gh attestation verify PlayLift-Setup.exe -R imfeys/playlift-ps5-upscaler
```

or compare its SHA-256 with `SHA256SUMS.txt` in the same release.

## Build from source

GitHub Actions builds everything with [`.github/workflows/build.yml`](.github/workflows/build.yml):
the engine and PS5 Remote Play (chiaki-ng, pinned and patched as in `scripts/remoteplay`), the
portable package, the interface pack and PlayLift Setup (`installer/`). Run it from the Actions
tab, or push a `vX.Y.Z` tag to publish a release. For local builds, see
[docs/DEVELOPMENT.md](docs/DEVELOPMENT.md).

| Folder | What it holds |
|---|---|
| `qml/Veyra/` | PlayLift's interface (QML) |
| `installer/` | PlayLift Setup and the package read-me files |
| `site/` | The download page ([imfeys.github.io/playlift-ps5-upscaler](https://imfeys.github.io/playlift-ps5-upscaler/)) |
| `src/`, `include/`, `shaders/` | The Veyra engine |
| `docs/upstream/` | Veyra's original README and project documents |

<details>
<summary><b>What PlayLift changes compared with Veyra</b></summary>

| | Veyra | PlayLift |
|---|---|---|
| Sources | files, images, network, screen, PC stream, capture card, PS5, Xbox | capture card, PS5 |
| Pages | Home, Minimal, Pro (list / node), Export, Settings | Home, Play, Settings |
| Navigation | auto-hiding top dock | navigation rail on the left, slim top bar |
| Effects | always-open tabbed inspector, meter cards under the picture | effects dock under the picture; each tile opens that effect's panel |
| Stats | three meter cards always on screen | a Stats panel and an fps chip |
| Settings | side menu | category chips over one column |
| Dialogs | centred pop-ups | drawers from the right |
| Look | dusk / classic palettes, intro animation and music | one "midnight" theme with a lime accent |

Removed: the node editor, export page, playlist, file / network / screen / PC sources, Xbox
streaming as a source, subtitle and live-translation settings, and the sponsor and portrait
panels. New interface text is English in every language; existing text keeps its translations.
</details>

## Credits and license

PlayLift is built on [Veyra](https://github.com/Likely7/Veyra-NRVideo) by Likely7 and its
contributors, and on [chiaki-ng](https://github.com/streetpea/chiaki-ng) for PS5 Remote Play.
License: GPL-3.0 ([LICENSE](LICENSE)); the combined PS5 Remote Play part is also under AGPL-3.0
with its OpenSSL exception (`licenses/remoteplay`). See
[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md). Proprietary GPU runtimes and models are not part
of this repository or its releases.
