# Project History — M5-Open

The AnkerMake M5 was discontinued in July 2025. By September 2026 no printers or parts were
being sold, and the cloud services that the printer depends on will not be maintained
indefinitely. This project exists so M5 owners can keep their printers working after the cloud
is gone — and ultimately to run fully open firmware (Klipper or equivalent) on hardware the
community already owns.

This is the story of how that work unfolded, written so anyone following the same path knows
what was tried, what worked, and what didn't.

---

## Phase 1 — Research

The project started in October 2026. The goal was to understand the printer before touching
anything.

### OTA and cloud

The first thing worth checking was the update path. Querying Anker's OTA servers (using the
serial number and security code printed on the printer) returned the latest firmware versions
for EU and US regions, both marked `force_upgrade: true`. Firmware is a 58 MB encrypted ZIP
served from Amazon S3. This confirmed the printer was always going to need a cloud connection
to update — and that if the cloud went away, it would be stuck on whatever version it last
downloaded.

### G-code and the firmware intercept

An early experiment: writing a custom G-code script (run via eufyMake Studio) to do
a "dimple" post-print move. The printer crashed into the occupied bed because the M5/M5C
firmware **always runs a hardcoded pre-print routine** before the first line of any new print
job — G28 home, nozzle wipe, strain-gauge probe — regardless of what the G-code says. There is
no way to skip or override this from G-code alone. The only workaround is appending moves to
the End G-Code of an existing job, within the same coordinate system.

This was the first concrete finding about the firmware's behaviour, and it set the tone: the
printer is locked down at the firmware level, not just at the UI level.

### Community research

Community work provided useful context:

- **charliex2**'s reverse engineering of the E1 UV printer (Eufy's other product line)
  independently confirmed the M5's crypto stack: AES-256 encryption on MQTT, per-device key,
  fixed IV, broker on port 8789, PPPP P2P tunnelling. The encrypted firmware wall is the same
  finding. The E1 and M5 share an app/protocol layer but not hardware, so the E1 root work
  doesn't transfer directly.
- **DistriNet / KU Leuven** published eufy ecosystem security research (WOOT'24,
  CVE-2023-37822) which identified `dAngr` as a potential tool for extracting keys from
  `libAnkerNet`.
- **bobbyb** produced `PROTOCOL.md` and OpenPolyPrint — the most complete community
  documentation of the M5's MQTT protocol.
- **artur9010**'s multi-platform client fork added Linux/Windows builds and CI.

### Hardware identification

Examining the PCB identified:
- **Ingenic X2000** MIPS32 LE SoC
- **128 MB Samsung LPDDR3** (W63AH6NKB_BI)
- **7.28 GB Samsung eMMC** (the only non-volatile storage on the board — no SPI NOR flash)
- **UART header pads** on the board (ttyS3/UART3 for our custom console, ttyS4/UART4 for
  the stock console)
- **BOOT footprint** — 5-pad SMT DNP (do-not-populate from the factory). Pulling these HIGH
  forces the X2000 bootROM into USB diagnostic mode. Polarity: HIGH, not to ground.

The EufyMake Linux board guide confirmed the boot source selection mechanism
(`boot_sel[2:0]` GPIO pads, sampled at reset) and established that USB boot is the
diagnostic / mask-ROM path.

---

## Phase 2 — Soldering the Serial Header

The UART header pads were exposed by opening the printer. A 4-pin header was soldered to the
pads; the CP2102 USB-UART adapter connects to it via jumper wires.

TX and RX are labelled directly on the board.

**matey_bath** on Discord was the only person known to have rooted the M5 — which at least
confirmed it was possible. He never shared how he did it.

---

## Phase 3 — Serial Work Without Boot Mode

With the serial header wired up, the goal was to read the boot console and ideally get an
interactive shell.

### What was tried

The CP2102 was swept through the baud rates it supports. At every rate the output was garbage
or unreadable. The best result (~62–68% printable characters) came at 500,000 baud, but it
was still noise. The U-Boot interrupt attempt (mashing space/Enter during boot) produced no
response.

A theory emerged that the console might be intentionally silenced. It wasn't — the actual
cause was that the M5's stock console runs at **3,000,000 baud**, which the CP2102 simply
cannot reach (it maxes out around 1 Mbaud). The FT232H was brought in specifically for that
reason (see Phase 5). The CP2102 remains useful for U-Boot work at 115,200 baud on a
different console port.

### What was established

Even without reading the console, examining the hardware confirmed the pinout, that the
electrical connections were solid, and that the board was at least outputting *something* on
UART. The groundwork for the later serial work was laid here.

---

## Phase 4 — Soldering the Boot Mode Button

The BOOT footprint on the PCB (5 DNP pads) is the hardware entry point for USB diagnostic
mode. With it connected, the X2000 can be forced into mask-ROM mode on power-up — the same
mode Ingenic's factory tools use to program devices.

30 SWG enamelled copper wire was soldered to the BOOT pads. Pulling HIGH + power-cycling
drops the chip into USB diagnostic mode and it enumerates on the host as
`Ingenic USB BOOT DEVICE` (VID `0xa108`, PID `0xeaef`).

This opened the USB side of the work: the ability to upload code (SPL, U-Boot, custom
tooling) directly to the chip before the eMMC is ever touched.

---

## Phase 5 — Serial Work and USB Boot Mode (Pre-ADB)

This phase is where most of the fundamental discoveries happened. The two threads — serial
console and USB boot — ran in parallel across roughly November 26 to December 2.

### Building the toolchain

The eufymake Linux SDK contains the Ingenic U-Boot/cloner source. Building it for the M5
required:

1. **DDR fix:** The SDK's default config included three DDR chips; the M5 has one (Samsung
   W63AH6NKB_BI, LPDDR3, 128 MB). Selecting only the correct chip made DDR init deterministic.
2. **GPIO pinmux:** The cloner build muxes GPIO pins from a table sent at runtime by the
   factory host. Without that table, `gpio_init()` leaves every pin unmuxed — the eMMC
   clock/data lines are never connected and every MMC command times out. Fix: baking the
   correct pin table in statically.
3. **SPL pinfix:** A minimal SPL (`m5-spl-pinfix.bin`) with the correct UART3/ttyS3 pinmux,
   used as the stage-1 loader for all USB boot operations.

### USB progress-beacon — debugging without serial

Before the serial console was solved, there was no way to see what the SPL was doing. An
approach was invented: the SPL writes 32-bit markers to a fixed SRAM address at each init
step, then returns to ROM. The host reads those markers back via the ROM memory-read command.
This gave a way to bisect exactly where the DDR initialization was hanging, without needing
any serial output at all.

### The eMMC dump (November 28, 2026)

With the GPIO fix in place, the USB cloner read the entire eMMC. No cloud login, no serial
interaction, no risk of damaging the firmware. The dump came out cleanly on the first
successful attempt.

**What was in the dump:**

The partition layout (GPT):

| Partition | Offset | Content |
|-----------|--------|---------|
| Slot A kernel | 0x100000 | U-Boot SPL + kernel, v3.3.19 |
| Slot B kernel | 0x4900000 | U-Boot SPL + kernel, v3.3.20 |
| Slot A rootfs (p2) | 0x900000 | squashfs, 64 MB, v3.3.19 (factory) |
| Slot B rootfs (p4) | 0x5100000 | squashfs, 64 MB, v3.3.20 (**active**) |
| OTA flag (p5) | 0x9100000 | 1 MB — controls which slot boots |
| Config (p7) | 0x9600000 | 8 MB ext4, writable |
| Userdata | 0xD600000 | 7.2 GB |

Root access: `etc/shadow` = `root::::::::` — **no root password on either slot.** The init
table spawns a root shell on `/dev/console`. Root access is trivially available once you
can reach the serial console or ADB — the firmware relies on physical access being the
barrier, not any credential.

### MQTT crypto and the most important single finding

Reverse engineering `maker_app_sample` from the dump resolved the full encryption chain:
**AES-256-CBC**, per-device key stored in the NVS config partition, fixed 16-byte IV
hardcoded in firmware (same on every unit). The MQTT frame format: `"MA"` header + AES-CBC
encrypted JSON + XOR checksum.

The most important single discovery of the whole project came from the same binary:
`enableServerCertAuth = 0` — **the printer does not verify the MQTT broker's TLS
certificate.** A self-signed local broker on port 8789, pointed to via LAN DNS override, is
accepted with no firmware modification and no root access. The printer will connect to it and
take commands. This is the foundation of the local broker path.

Boot-time analysis confirmed: **no Anker HTTP call gates MQTT or printing.** Motion and cloud
are separate threads. The only hard local gate is the serial number in config. The only real
external dependency is NTP (public pools, not Anker-specific). A WAN-blocked printer with
a local broker and local NTP can operate fully normally.

### Serial console solved (November 29 – December 1, 2026)

The serial console required two things the CP2102 couldn't provide:

1. **True baud measurement:** an RP2040-Zero with PIO hardware UART, measuring pulse widths
   directly. Result: **3,000,000 baud exactly.** The 3.125M theory (which came from
   calculation) was excluded by measurement — the pulse-width histogram fit 3.0M, not 3.125M,
   with no ambiguity.

2. **A better USB UART adapter:** the FT232H with `pyftdi` (direct libusb, bypassing the
   macOS Apple FTDI driver which has an immutable 16 ms latency timer and silently drops bytes
   at high throughput). Result: 27% → 90.5% printable characters, 276 distinct boot log lines.

With both in place: **clean reads of the full boot log** (U-Boot SPL 2013.07 → Linux 4.4.94)
and **an interactive root shell over serial** (typed `echo ROOTOK`, it appeared in the board's
output). Two dead ends were confirmed: the stock OS console has no usable shell (`maker_app`
seizes it ~21 seconds after boot), and stock U-Boot cannot be interrupted (kernel booting by
~1.3 seconds, no prompt). The only interactive root path is USB boot with our own SPL.

### Cloud API, broker, and the severance design

Everything needed to cut the cloud dependency was established offline from the dump:

- **MQTT channel** (control): redirect to local Mosquitto on port 8789 via LAN DNS override.
  The broker address is cached in the writable config partition — change the hostname, the
  printer connects to your server instead.
- **HTTP channel** (cloud features, phone-home): block via DNS. The printer verifies TLS
  certificates for HTTPS, so stubbing it isn't practical — but DNS-blocking it is.

The full endpoint map was produced, including the phone-home URLs (`upload_log`,
`upload_events`, `maker_diary/add`, etc.) that should be blocked first.

---

## Phase 6 — Post-ADB

### ADB root achieved (December 2, 2026)

The USB-C port on the M5 is parked in HOST mode at boot by the SGM7220 USB switch IC, and
`usb_mode_set` is called only from `main` — the developer-menu ADB toggle cannot flip it.
Enabling ADB required a custom init script (`S98adb_device_mode`) injected into the Slot A
rootfs.

v3 failed (stale UDC binding). v5 succeeded: `setup_gadget()` fully recreates the configfs
USB gadget from scratch when absent, and unbinds/rebinds when present-but-stale. Packed into
a repacked `rootfs-a-v5.squash`, written to Slot A at 0x900000 via USB boot, readback-
verified. `adb devices` → `ingenic,x2000_module_base device`.

**Slot B (the active slot, v3.3.20) was not touched.**

### Dev-PIN and Developer Mode

With ADB working, the developer-mode PIN could be tested properly. The PIN entry screen takes
**(last 4 characters of the serial number) concatenated with `8111`** — an algorithm, not a
displayed challenge code and not a per-unit secret. It's consistent across units and
derivable from the serial number printed on the printer.

The Developer Mode ADB toggle in the screen UI was then tested: **no effect on a production
unit.** The toggle only works on actual development boards. The USB-C port is parked in HOST
mode at boot by the SGM7220 IC and cannot be flipped from the UI — which is exactly what the
firmware analysis already showed. Developer Mode as a root path is a dead end.

### p6 — backup partition (December 2, 2026)

ADB exploration found `mmcblk0p6` (ext4, ~2 MB, mounted at `/usr/backup`) containing:
- `marlin.key` — AES-256 key for Marlin sub-board firmware
- `upgrade.key` / `upgrade.pub` — RSA-1024 private/public key pair
- `dev_info` — factory identity data (device-specific, not published)

All files are timestamped `Mar 1 2020` (Linux epoch default) — written at build time, not
at factory provisioning. This is a strong indicator that the RSA-1024 upgrade key pair is
**the same on every M5 unit ever shipped.**

### OTA decryption (December 9, 2026)

OTA zip encryption: AES-256-CBC, fixed IV (same on every unit, hardcoded in firmware). The
AES-256 key is **RSA-OAEP decrypted from `zip.key`** using the device's `upgrade.key`
(RSA-1024, from p6). The decrypted payload: a 64-character ASCII hex string = 32-byte
AES-256 key.

The OTA zip decrypts to valid standard zip containing rootfs squashfs chunks, kernel images,
and sub-firmware bundles.

### OTA signing — standard path blocked, four alternate vectors

The OTA update signature is **RSA-2048 using Anker's server key.** The device's own
`upgrade.key` (RSA-1024) is a different key and algorithm — it only decrypts the AES key
wrapper, it doesn't sign firmware. RSA-2048 verification is enforced on all 7+ firmware
modules and cannot be bypassed without patching.

**The standard OTA path is blocked for custom firmware.** Four alternate vectors exist:

1. **`local_ota_update.sh` via ADB** — the OTA shell script on the device performs no RSA
   check (the check is in `upgrade_app.mips`, which calls the script after its own
   verification). Called directly from an ADB shell, it bypasses everything and accepts any
   squashfs image. Version comparison is also commented out. This is currently the clearest
   path to custom firmware delivery.
2. **OTA flag flip** — writing `ota:kernel2` to p5 switches the active boot slot. Combined
   with a pre-written custom rootfs in the inactive slot, this gives full firmware control.
   Not yet executed.
3. **`fw_pub_key.pem` replacement** — the RSA-2048 public key used for OTA verification is
   read at runtime from `/usr/bin/fw_pub_key.pem`. Replace it with your own key pair and the
   standard OTA path accepts custom-signed firmware.
4. **Marlin sub-board path** — independent AES-256 encryption via `marlin.key`, separate code
   path in `maker_app_sample`.

### Local broker — fully operational (December 9, 2026)

The full MQTT intercept stack is running: `nvs_app` on the device patched to point
`MqttBroker` to a local Mosquitto instance, AES-256-CBC decode working, full G-code
round-trip verified (`M114` → `X:-1.00 Y:248.00 Z:0.03 E:0.00`). No cloud required for
printing.

TLS detail: Anker uses a self-signed root CA — no commercial certificate chain to defeat.

### Cloner rebuilt from source (December 9, 2026)

The Ingenic USB cloner (which performs the read-only eMMC dump) was rebuilt from the
eufymake SDK source. The rebuild was initially declared impossible due to unexplained binary
divergence. Source analysis found the actual bug: `patch6_ddr_innophy.py` re-gated the DDR
parameter lookup with `&& defined(CONFIG_SPL_BUILD)`, causing Stage-2 `initdram()` to
NULL-deref before the board could respond. Fix applied and verified on hardware. Board test:
**PASS.** The rebuilt cloner is functionally byte-exact and board-verified (SPL matches the
original exactly modulo build timestamp; cloner is +16 bytes in one function due to a
register allocation difference — no functional impact).

### Marlin board (December 10, 2026)

The M5 is a three-layer MCU stack:

```
Ingenic X2000 (MIPS, Linux) — maker_app_sample
        ↓ G-code / M-codes over ttyS5 at 1 Mbaud
STM32F4x7 Marlin board — Marlin V8111_V3.2.2 (Oct 2024)
        ↓ nozzle protocol
Nozzle MCU (V7111/V8111 smart hotend)
```

The X2000 and Marlin are **separate physical boards.** The Marlin board handles all motion;
the X2000 handles cloud, MQTT, UI, and job management. With ADB root, the Marlin board is
directly accessible by writing to `/dev/ttyS5` — standard Marlin G-code and M-codes work
without the Anker middleware layer at all.

### Custom firmware delivery (December 10, 2026)

`local_ota_update.sh` takes a local directory containing a squashfs image (chunked, with
MD5 checksums per chunk). It writes to the **inactive** slot, verifies each chunk against
its MD5, and flips the OTA flag in p5 on success. On next reboot the device boots from the
newly written slot; the previously running slot is untouched.

Tooling written (`build_ota_dir.py`): packages any squashfs image into the OTA directory
format. Combined with ADB push and a one-line shell call, this is the current path to
deploying modified firmware.

### G-code file push (December 10, 2026)

Two paths for pushing a G-code file to the printer over the network:

**Path A — MQTT 0x3fc:** The broker (or our local intercept) sends a `ZZ_MQTT_CMD_GCODE_FILE_DOWNLOAD` command. The printer fetches the file via HTTP (libcurl). Required fields: `url`, `fileSize`, `md5`, `modelId`, `modelUrl`. Natural fit for the local broker setup — no new connections needed. Awaiting live test.

**Path B — PPPP P2P:** Fully implemented in the `ankerctl` community project. Works directly over local network given the device IP. Independent of MQTT.

---

## Where things stand

**Done:**
- Full non-destructive eMMC dump (USB boot, no cloud, no solder beyond the header/boot pads)
- Complete firmware analysis — partition map, root access model, full crypto stack, cloud API
- ADB root on Slot A (modified init script, USB boot delivery)
- Local MQTT broker intercept fully operational
- OTA decryption solved
- Custom firmware delivery tooling

**Active / up next:**
- Live test: file push via MQTT 0x3fc
- Reboot persistence check (nvs_app patch after power-cycle)

**The solder-free goal:**
Everything achieved so far requires soldering a UART header and wiring the BOOT footprint —
limiting this to people comfortable with that hardware work. The eventual goal is a path that
works on a stock, unmodified printer. Most likely route: `local_ota_update.sh` delivered via
the PPPP P2P or MQTT 0x3fc file-push mechanism to a printer that hasn't been touched yet.
One open question is whether the USB disk upgrade path (`ul_check_if_custom_upgrade_package`
in `maker_app_sample`) skips the RSA verification — if it does, any M5 owner could plug in a
USB drive and get a modified rootfs with zero hardware access.

---

## Community credits

| | Contribution |
|---|---|
| **matey_bath** (Discord) | Confirmed root was possible — the only known person to have done it. |
| **bobbyb** | PROTOCOL.md, libAnkerNet, OpenPolyPrint — M5 protocol reference and native client |
| **charliex2** | E1 reverse engineering — independently corroborated M5 crypto stack |
| **artur9010** | Multi-platform client fork (Linux/Windows, CI, `AnkerNetNative`) |
| **Ankermgmt** | Protocol libraries (libflagship) and research notes |
