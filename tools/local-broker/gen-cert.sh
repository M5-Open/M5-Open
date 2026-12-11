#!/usr/bin/env bash
# Generate a self-signed TLS cert+key for the local M5 broker.
# The printer does not verify the broker certificate, so the CN/SAN values are
# cosmetic — set to the vendor hostnames anyway, which is harmless and tidy.
set -euo pipefail

DAYS=3650
OUT_CRT="server.crt"
OUT_KEY="server.key"

openssl req -x509 -newkey rsa:2048 -nodes \
  -keyout "$OUT_KEY" -out "$OUT_CRT" \
  -days "$DAYS" \
  -subj "/CN=make-mqtt-eu.ankermake.com" \
  -addext "subjectAltName=DNS:make-mqtt-eu.ankermake.com,DNS:make-mqtt.ankermake.com"

chmod 600 "$OUT_KEY"
echo "Wrote $OUT_CRT and $OUT_KEY (valid ${DAYS} days)."
echo "Point mosquitto.conf's certfile/keyfile at these."
