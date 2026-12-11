# Finding: nothing from the vendor cloud gates booting or printing

**Summary.** On current firmware, no vendor HTTP call is required for the printer to connect
to its broker or to run a print. The only genuine external dependency at boot is time (NTP),
and that uses **public** NTP pools, not vendor servers. So a printer pointed at a local broker
can operate with its internet access blocked — as long as it still has a time source on the
LAN.

## What was observed

- **MQTT connection needs no cloud HTTP.** The broker host, client ID, username and password
  are read from the printer's own on-device config — nothing is fetched from the vendor's
  web API at connect time.
- **Printing is driven over MQTT and dispatched locally.** A print command arrives on the
  MQTT command topic, is decrypted with the on-device key, and is handed to the motion
  controller. Starting a print checks only that LAN Wi-Fi is up; it makes no HTTP call and no
  "is-activated" check.
- **Startup launches the motion system and the network/cloud tasks as independent threads.**
  The motion side does not wait on the cloud. The only hard local gate at boot is a check that
  the printer's serial number exists in config (it does on any real unit).
- **Device activation is a one-time binding step**, run when a user first binds the printer to
  the app — not on every boot or every print. An already-bound printer does not re-run it to
  print.
- **Best-effort cloud reporting** (status upload, image/snapshot upload, OTA check) is
  non-fatal: if it can't reach the cloud it simply fails quietly. Removing it is a feature, not
  a regression.

## The one real external dependency: time

Time sync uses public NTP pools (e.g. `europe.pool.ntp.org`), not vendor servers. If you fully
block the printer's internet access, it can't reach those, so provide an **NTP server on the
LAN** (most routers/firewalls, including UniFi and dnsmasq, can serve NTP). No evidence a print
blocks on time sync, but give it a clock source to be safe.

## Why it matters

Together with the broker not verifying its certificate
([`tls-broker-verification.md`](tls-broker-verification.md)), this means local, cloud-free
operation is achievable without modifying the printer: redirect the broker to a local one,
give the LAN an NTP source, block the printer's WAN, and it keeps printing and reporting.

## Scope / caveats

Static analysis plus reasoning about the startup flow. The definitive test is a live one:
block the printer's internet while keeping the LAN broker and a LAN NTP source, then confirm it
still connects, prints and reports. Verified on one current-firmware unit; report differences
on yours.

## Verify on your own unit

In a dump of **your own** printer: confirm the broker credentials are read from local config
(not fetched), and that the print-start path contains no HTTP call. Then run the WAN-block live
test above. Document the behaviour, not the binary.
