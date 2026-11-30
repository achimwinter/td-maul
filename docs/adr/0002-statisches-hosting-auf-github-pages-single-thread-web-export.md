# ADR-0002: Statisches Hosting auf GitHub Pages, Single-Thread-Web-Export

- **Status:** Accepted
- **Datum:** 2026-11-30
- **Entscheider:** Achim (PO), Lead Architect

## Kontext
Das Spiel soll kostenlos und ohne eigenen Server gehostet werden. GitHub Pages kann keine COOP/COEP-Header setzen, die Godot-Threads im Web benötigen.

## Entscheidung
Hosting auf GitHub Pages (public Repo) per Actions-Deploy. Export mit `thread_support=false`.

## Konsequenzen
+ Kostenlos, automatisch, kein Backend.
- Keine Threads/SharedArrayBuffer, keine serverseitige Logik, kein Server für Matchmaking; Performance-Budget ist enger (Single-Thread).

## Alternativen
Eigener Server/VPS: Kosten und Wartung. Cloudflare Pages mit Headers: möglich, aktuell nicht nötig.
