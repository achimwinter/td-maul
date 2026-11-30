# ADR-0009: Signaling stufenweise: Copy/Paste, später Relay

- **Status:** Accepted
- **Datum:** 2026-11-30
- **Entscheider:** Achim (PO), Lead Architect

## Kontext
WebRTC braucht Austausch von Offer/Answer, wir haben keinen Server.

## Entscheidung
Stufe 1: manueller Austausch von Codes (Copy/Paste/QR). Stufe 2: Room-Codes über kostenlosen Relay (MQTT/Nostr-Broker oder Cloudflare Worker) hinter einer `Signaling`-Schnittstelle.

## Konsequenzen
+ Sofort umsetzbar ohne Infrastruktur, später austauschbar.
- Stufe 1 ist umständlich für Spieler; Relay ist externe Abhängigkeit (Verfügbarkeit, Datenschutz prüfen).

## Alternativen
Sofort eigener Signaling-Server: Betriebsaufwand.
