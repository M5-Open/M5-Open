# Local MQTT broker rig — cut the cloud without touching the printer

This sets up a **local MQTT broker** that the M5 will talk to instead of the vendor cloud,
using nothing but your LAN's DNS. It works because the printer doesn't verify the broker's TLS
certificate and doesn't need the vendor's web API to run (see
[`../../docs/findings/tls-broker-verification.md`](../../docs/findings/tls-broker-verification.md)
and [`../../docs/findings/offline-boot-dependencies.md`](../../docs/findings/offline-boot-dependencies.md)).

**No printer modification: no root, no writes, no soldering.** Everything here runs on a
machine on your LAN (a Mac, a Pi, a NAS, a mini-PC — anything that can run mosquitto + dnsmasq).

## How it works

1. A local **mosquitto** broker listens on TLS port **8789** with a **self-signed** cert.
2. Your LAN's DNS (**dnsmasq**, Pi-hole, or your router) resolves the vendor's MQTT hostname to
   that broker's LAN IP instead of the internet.
3. The printer connects to your broker exactly as it would to the cloud, and a control client
   (OrcaSlicer via a bridge, or a community client) connects to the same broker. Because the
   printer and the client use complementary topics, mosquitto relays them with no special
   config.

File upload and the camera (PPPP) are already LAN-direct, so they need no redirect.

## Setup

1. **Generate the self-signed cert** (any CN works — the printer doesn't check it):
   ```
   ./gen-cert.sh
   ```
   Produces `server.crt` and `server.key`. Put them where `mosquitto.conf` expects, or edit
   the paths in it.

2. **Run the broker** with the provided config:
   ```
   mosquitto -c mosquitto.conf -v
   ```

3. **Redirect DNS.** Point the vendor MQTT hostname at this machine's LAN IP. With dnsmasq, use
   `dnsmasq.conf` (edit the IP). On Pi-hole use *Local DNS Records*; on UniFi use a per-client
   DNS override or a host record. The printer must be using this DNS server (set it via DHCP,
   or per-client).

4. **Watch it connect.** With `-v`, mosquitto logs each connection — you should see the printer
   join on :8789 and subscribe to its `/device/maker/<sn>/...` topics.

## Full offline test

Once the printer connects to the local broker, block the printer's **WAN** access at your
router (keep LAN), and give the LAN an **NTP** source (most routers can serve it — the printer
syncs time from public NTP pools, not the vendor). Then confirm it still prints and reports
with the internet off. That's the end-to-end proof of cloud independence.

## Security notes

- Keep this on your LAN. Do **not** expose port 8789 to the internet.
- The example uses `allow_anonymous true` so the printer is accepted whatever per-device
  credentials it presents — fine for a trusted LAN. To lock it down, set `allow_anonymous
  false` and add a `password_file` with the printer's and client's usernames (read the
  printer's from your own unit; never commit them).
