# Finding: the M5 does not verify the MQTT broker's TLS certificate

**Summary.** On current firmware the printer's MQTT client connects to the broker with server
certificate verification **disabled**. This means a local MQTT broker presenting a
**self-signed certificate** on port 8789 is accepted — so the cloud broker can be replaced
with a local one by a LAN-level DNS redirect, with **no change on the printer** (no root, no
writes, no soldering).

## What was observed

The application binary configures its MQTT TLS options (it uses the Eclipse Paho MQTT C client
over OpenSSL). In the connection routine:

- `enableServerCertAuth` is set to **0**. In Paho this selects `SSL_VERIFY_NONE`, so the
  server may present any certificate — including self-signed — and verification errors do not
  abort the handshake.
- A trust store (a bundled CA file) is set, but with cert auth disabled it is not enforced.
- No certificate pinning and no custom verification callback are configured.

The hostname-verification (`verify`) flag is set, but it has no effect once peer verification
is off.

## Why it matters

Going fully local normally needs you to swap the broker's CA or root the device. Because the
printer doesn't verify the broker, you don't need either: point the vendor MQTT hostname at a
local broker via your LAN's DNS, run a local broker with a self-signed cert on :8789, and the
printer connects to it. Combined with the fact that nothing gates startup on the vendor's HTTP
API (see [`offline-boot-dependencies.md`](offline-boot-dependencies.md)), this is the basis
for cloud-free local control.

## Scope / caveats

- This is **static analysis** of the configuration. A live confirmation (stand up a local
  broker + DNS redirect, watch the printer connect) is the final proof and is recommended
  before relying on it.
- Verified on one current-firmware unit. Behaviour may differ across firmware versions —
  report what you see on yours.

## Verify on your own unit

In a dump of **your own** printer's application binary, find the MQTT connection routine and
inspect the `MQTTClient_SSLOptions` it builds — specifically the `enableServerCertAuth` field.
Document the field's value; do not publish the binary.
