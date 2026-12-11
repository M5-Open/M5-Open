# AnkerMake M5 — Linux board overview

Hardware access notes for the AnkerMake / eufyMake M5. Covers the board's key
components, how to reach the serial console, and how to enter USB boot mode for
a non-destructive eMMC dump.

---

## SoC and storage

| Component | Detail |
|-----------|--------|
| SoC | Ingenic X2000-V12 (XBurst2 MIPS32 LE) |
| RAM | 128 MB LPDDR3 (Winbond W63AH6NKB) |
| eMMC | Samsung 8GTF4R, 7.28 GiB user area |
| Other storage | None — confirmed from stock kernel dmesg (`grep mtd/spi-nand/nor` = 0 hits). The eMMC is the only non-volatile chip on the board. |

The eMMC user area is split into 11 GPT partitions (A/B dual-slot rootfs, kernel,
OTA selector, config, userdata). The hardware boot partitions (`mmcblk0boot0`,
`mmcblk0boot1`, 4 MiB each) are separate from the user area.

---

## Identifying the board

The EufyMake / AnkerMake Linux board replacement guide (published by Anker) shows
the development board variant, which has UART and other headers populated.
Production units have the same pads but most are unpopulated (DNP).
Community research (credit: matey_bath on Discord) and published Anker-related
GitHub repositories helped map which pads are which.

---

## UART serial console

The board has a 4-pin UART header. On production units the pins are not populated
— you solder your own header.

**Electrical:** 3.3V logic only. Do not connect a 5V adapter directly.

**Hardware used during this project's serial work:**

| Device | Role |
|--------|------|
| CP2102 USB-to-serial | Initial serial console access |
| FT232H (FTDI multi-protocol) | Logic capture and serial reading at higher speeds |
| Raspberry Pi Pico (RP2040) | Baud rate measurement using PIO; accurately clocked the UART bit width when the baud was unknown |

The Pico's PIO peripheral was particularly useful: it measures the actual bit
period on the line rather than guessing from a divisor table, which is how the
real UART clock (150 MHz functional clock, fractional divider) was confirmed.

**Console:** The stock kernel console is on `ttyS4`. The 4-pin header is
`ttyS3`, which is silent on stock firmware — you only see output once a custom
U-Boot or kernel is running that prints on `ttyS3`. For the USB cloner work,
serial is not required; it is useful for SPL/U-Boot bringup and debugging.

**Baud rate:** The kernel runs the UART functional clock at ~150 MHz (requires
the Ingenic fractional divider — not a plain divisor). The SPL/U-Boot stage
typically uses EXTAL (24 MHz) before PLLs are up.

---

## USB boot mode

The X2000 mask-ROM supports USB boot, controlled by three `boot_sel` GPIO straps
sampled at reset. Normal boot (`000`) loads from eMMC. USB boot is `010` or `110`
— i.e. `boot_sel[1]` pulled HIGH, `boot_sel[0]` left LOW.

### The BOOT footprint

The production board has a 5-pad SMT tactile button footprint (DNP — the button
is not fitted). One side of the button connects the `boot_sel[1]` strap line;
the other connects to a positive rail (~1.8 V or ~3.3 V depending on the pad).
Pressing the button pulls `boot_sel[1]` high → USB boot.

> **Polarity note:** the strap pads read ~0 V at rest (internal pull-downs).
> The button drives them HIGH to a rail — not to ground. This is the opposite
> of what you might assume. Identify pads with a multimeter before bridging
> anything: strap pad ≈ 0 V, rail pad ≈ 1.8–3.3 V.

### Reaching unpopulated pads with tracer wire

The SMT footprint pads are too small to solder a header pin directly. The
approach that worked: **30 SWG enamelled copper wire (0.315 mm, solderable)**
— sold as "tracer wire" or magnet wire. Strip the enamel with solder flux and
a hot iron, then tack one wire to the strap pad and one to the rail pad. Run
the free ends out of the case to a momentary push button.

![BOOT footprint pads — connector sizing](boot-pads-connector.jpeg)
![BOOT footprint pads — closeup](boot-pads-closeup.jpeg)

This gives a reliable, repeatable way to hold the BOOT condition during
power-on without opening the case each time.

### Entering boot mode

1. Connect the top USB-C port on the M5 Linux board to the host machine.
2. Hold the BOOT button (or bridge the tracer wire leads).
3. While holding, power-cycle the board (or hold BOOT + press RESET if a reset
   line is accessible).
4. Release after power is applied.

**Success:** the board enumerates as `Ingenic USB BOOT DEVICE`,
USB ID `0xa108` / `0xeaef`. Verify with:

```sh
# macOS — system_profiler is unreliable for this device; use ioreg instead
ioreg -p IOUSB | grep -i ingenic
```

Nothing is written to the board in this mode. A power-cycle with BOOT released
returns to normal firmware.

### Flash-short fallback

If the button circuit cannot be reached, briefly shorting the SPI-NOR flash
data pins at power-on also forces USB boot (the mask-ROM falls back when it
cannot read a valid bootloader). On the M5 this requires locating the SFC bus
pads — only use this if the BOOT footprint approach is not viable.

---

## What comes next

- **eMMC dump:** once in USB boot mode, load the SPL and cloner images to take
  a non-destructive read-only backup. See `method/` for the runbook.
- **ADB root:** gained by patching the active slot's squashfs and inserting a
  USB OTG init script. See `method/` for the procedure.
- **Local control:** MQTT protocol documented in `docs/protocol/mqtt.md`;
  local broker setup in `tools/local-broker/`.
