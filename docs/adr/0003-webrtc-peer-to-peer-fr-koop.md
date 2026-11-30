# ADR-0003: WebRTC Peer-to-Peer für Koop

- **Status:** Accepted
- **Datum:** 2026-11-30
- **Entscheider:** Achim (PO), Lead Architect

## Kontext
Koop ist gefordert, aber es gibt keinen Spielserver.

## Entscheidung
Peers verbinden sich per WebRTC DataChannels (Godot `WebRTCMultiplayerPeer`). Ein Peer ist Host für Sitzung, Lobby und Resync.

## Konsequenzen
+ Kein Server für Spieldaten, geringe Latenz.
- Signaling nötig (siehe ADR-0009), strenge NATs brauchen TURN, Desktop-Tests brauchen webrtc-native, Host-Disconnect beendet Sitzung (Host-Migration später evaluieren).

## Alternativen
WebSocket-Relay-Server: Kosten/Betrieb. Dienste wie Photon/Nakama: Abhängigkeit/Kosten.
