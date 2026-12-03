## Download

| File | What it is |
|---|---|
| **PlayLift-Setup.exe** | **Recommended.** Installs PlayLift for your Windows account and downloads the GPU components (DLSS, RTX Video, NR, frame generation) from the official Veyra 2.2.3 release, checking the file against its published checksum. No administrator rights needed. |
| PlayLift-{{VERSION}}-win64.zip | Portable PlayLift. GPU components not included: see *READ ME FIRST.txt* inside. |
| PlayLift-UI-{{VERSION}}.zip | Only the interface, to drop over an official Veyra 2.2.3 portable package. |
| SHA256SUMS.txt | Checksums for the files above. |

Windows 10 / 11, 64-bit. An NVIDIA RTX, AMD Radeon or Intel Arc GPU is recommended.

Every file is built from this repository by GitHub Actions. To check that a download came from that build:

```
gh attestation verify PlayLift-Setup.exe -R imfeys/playlift-ps5-upscaler
```

## What PlayLift is

A simplified, redesigned interface for the [Veyra](https://github.com/Likely7/Veyra-NRVideo) engine (2.2.3), focused on PS5 Remote Play and capture cards, with every real-time effect kept: super resolution, denoise, anti-aliasing, NR layers, HDR, frame generation, color, recording, instant replay and the virtual camera.

Windows SmartScreen may warn about a new, unsigned app: choose *More info → Run anyway*.

PlayLift is not affiliated with or endorsed by Sony Interactive Entertainment or by Veyra's author. Source: this tag. License: GPL-3.0; the PS5 Remote Play part (chiaki-ng) is AGPL-3.0.
