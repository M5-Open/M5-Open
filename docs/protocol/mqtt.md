# M5 control protocol — MQTT

How the M5 is controlled over the network, described for interoperability. This documents
observed behaviour; it contains no vendor source code, no device keys, and no per-device
identifiers. Where a value is specific to *your* printer, read it from your own unit and keep
it private (see [`../../SCOPE.md`](../../SCOPE.md)).

Prior community work this builds on: the Ankermgmt `ankermake-m5-protocol` project and
bobbyb's `PROTOCOL.md` (a fuller, live-captured command reference). This page documents the
same protocol from the **printer side**.

## Transport

- **MQTT over TLS**, broker port **8789**.
- Broker hostnames are region-specific vendor cloud hosts, e.g.
  `make-mqtt-eu.ankermake.com` (EU) / `make-mqtt.ankermake.com` (US).
- The printer authenticates with a username and password that it reads from its own on-device
  config. These are **per-device** — read yours from your own unit; never commit them.
- File upload and the camera use a separate protocol (PPPP, UDP) that is already LAN-direct
  and does not depend on the cloud. This page covers the MQTT control/telemetry channel only.

## Topics

`<sn>` is the printer's serial number. From the printer's point of view:

**Subscribes (commands/queries in):**
- `/device/maker/<sn>/command` — control commands
- `/device/maker/<sn>/query` — queries
- `/smart/maker/<sn>/command` — smart-home channel (not needed for slicer control)
- `/server/maker/<sn>/command` — cloud-originated channel (not needed offline)

**Publishes (telemetry/replies out):**
- `/phone/maker/<sn>/notice` — unsolicited status/telemetry
- `/phone/maker/<sn>/command/reply`
- `/phone/maker/<sn>/query/reply`
- `/smart/maker/<sn>/command/reply`, `/server/maker/<sn>/command/reply`

A control client is the mirror image: it publishes to `/device/maker/<sn>/command` (and
`/query`) and subscribes to `/phone/maker/<sn>/#`. Because the two sides use complementary
topics, a plain MQTT broker with no access-control rules relays them to each other with no
custom logic — which is what makes a local broker a drop-in for the cloud one.

## Message frame

Each MQTT payload is a framed, encrypted blob (community-named the "MA" frame):

```
[ 64-byte header ][ AES-CBC( JSON payload ) ][ 1-byte XOR checksum ]
```

## Encryption scheme

- **Algorithm:** AES in CBC mode, PKCS padding. (Observed as AES-256 on current firmware;
  earlier community notes report AES-128 on older firmware — version-dependent.)
- **Key:** a per-device key held in the printer's own config. **Secret — never publish yours.**
- **IV:** a fixed 16-byte ASCII constant, the same on every unit. Available in the community
  `PROTOCOL.md` (bobbyb / Ankermgmt project) for anyone who needs it; not reproduced here.

So: `payload = AES-CBC( key = per-device key, iv = <fixed 16-byte constant>, data = JSON )`.

## JSON payload

Keys observed in the command parser:
`commandType`, `value`, `printMode`, `userName`, `userId`, `filePath`, `nickName`, `param`,
`data`, `resCode`.

`commandType` is an integer selecting the operation. The handled values cluster roughly in the
**1001–1135** range. A few well-understood ones (see bobbyb's `PROTOCOL.md` for the full,
live-captured table):

| commandType | meaning |
|---|---|
| 1001 | job info / progress |
| 1003 / 1004 | temperatures (scaled x100) |
| 1008 | pause / resume / stop (`value` = 2 / 3 / 4; requires `userId`) |
| 1043 | raw Marlin G-code passthrough (the general-purpose lever) |
| 1052 | layer info |
| 1072 | bed leveling |

## Verify on your own unit

Topic names and the command parser live in the printer's application binary, which you can
read from a dump of **your own** device. Search it for the topic templates
(`/device/maker/%s/command`, `/phone/maker/%s/notice`, ...) and for the JSON key strings above.
Do not publish the binary or your per-device key — document findings, not bytes.
