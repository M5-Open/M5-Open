# Project Scope

## What this is

Open research, documentation, and local-control tools for the AnkerMake / eufyMake M5 3D printer. The focus is understanding how the device works and enabling local control — not redistributing vendor intellectual property.

This project is in an active research phase: hands-on work with hardware the author owns. Documentation and tools are published as findings are confirmed and cleaned up for reproducibility.

## In scope

- Hardware interface documentation: board overview, boot behaviour, partition layout, USB boot mode.
- Protocol analysis and documentation: MQTT control protocol, encryption, broker setup.
- Original helper scripts, configuration templates, and local tools written for this research.
- User-run procedures for inspecting or backing up an owner's own device.

## Out of scope — never commit

- Proprietary vendor firmware binaries, rootfs images, partition dumps, or cryptographic keys.
- Device-specific identifiers: serial numbers, MAC addresses, account IDs, P2P IDs, local machine paths (`/Users/...`).
- Automated or abusive tooling targeting third-party infrastructure.
