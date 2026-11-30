# ADR-0001: Godot 4 als Engine

- **Status:** Accepted
- **Datum:** 2026-11-30
- **Entscheider:** Achim (PO), Lead Architect

## Kontext
Wir wollen ein Roguelike-Tower-Defense mit schöner 2D-Grafik, Koop und statischem Hosting auf GitHub. Zur Wahl standen Godot und Unity.

## Entscheidung
Godot 4.4 mit GL-Compatibility-Renderer. Web-Export als einziges Pflicht-Target.

## Konsequenzen
+ Kleines Web-Bundle, Open Source, schnelle Iteration, starke 2D-Pipeline (Shader, Partikel, Licht, Tilemaps), einfache CI.
- Weniger Fertig-Ökosystem als Unity; WebRTC auf Desktop nur per GDExtension; GDScript-Performance begrenzt.

## Alternativen
Unity WebGL: großes Bundle, lange Ladezeit, aufwendigere CI/Lizenz. Eigenes JS/Canvas/Phaser: mehr Eigenbau bei Shadern/Editor.
