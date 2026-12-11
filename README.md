# M5-Open

Open research, documentation, and local-control tools for the AnkerMake / eufyMake M5 3D printer (Ingenic X2000 SoC).

The goal is to understand and locally control the M5 without depending on the vendor's cloud — and to document everything reproducibly so others can do the same.

**Not affiliated with, endorsed by, or sponsored by Anker Innovations or eufy.**

## What this project has established

Starting from USB boot-mode and serial (UART) access to a device the author owns, the following has been worked out:

- **Full eMMC backup** — a non-destructive read-only dump of the device's storage taken over USB, using a custom-built cloner tool derived from the Ingenic X2000 SDK. Kept locally; not published.
- **ADB root** — root access gained on the active firmware slot via a custom USB OTG init script inserted into the squashfs.
- **MQTT protocol** — the full GCode control protocol reverse-engineered. The printer communicates over MQTT with AES-CBC-encrypted payloads. Documented in `docs/protocol/`.
- **Local broker** — the Anker cloud MQTT broker replaced with a local Mosquitto instance. Full GCode round-trip confirmed offline. Setup in `tools/local-broker/`.
- **Two confirmed findings** — (1) no vendor cloud call is required for the printer to boot or print; (2) the printer does not verify the MQTT broker's TLS certificate. Both documented in `docs/findings/`.

## What you can do with this today

- Run a local MQTT broker and send GCode to your M5 without the Anker cloud. See `tools/local-broker/`.
- Understand the MQTT control protocol. See `docs/protocol/mqtt.md`.
- Read the confirmed findings on offline boot and TLS. See `docs/findings/`.

## Repository layout

- `docs/protocol/` — MQTT protocol and communication findings.
- `docs/findings/` — Confirmed findings with evidence and methodology.
- `docs/hardware/` — Board overview, partition layout, and USB boot-mode notes.
- `method/` — User-run procedures: backing up your own device, serial console setup, entering boot mode.
- `tools/` — Helper scripts and configuration (local broker, certificate generation).

## Policy

- **No vendor firmware redistribution.** No firmware images, rootfs blobs, partition dumps, or cryptographic keys are published here. Anyone inspecting or backing up their own hardware does so on their own device.
- **No device identifiers.** Serial numbers, MAC addresses, account IDs, P2P IDs, and local machine paths are excluded from all tracked files.
- **Hardware caution.** Serial UART uses 3.3V logic only. Writing to flash partitions carries a real risk of bricking a board if incorrect offsets or unverified images are used.

Nothing in this repository contains vendor firmware, keys, or device identifiers.
