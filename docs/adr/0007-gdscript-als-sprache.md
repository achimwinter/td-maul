# ADR-0007: GDScript als Sprache

- **Status:** Accepted
- **Datum:** 2026-11-30
- **Entscheider:** Achim (PO), Lead Architect

## Kontext
Wahl zwischen GDScript und C# für Godot.

## Entscheidung
GDScript mit statischer Typisierung (`: Type`) überall.

## Konsequenzen
+ Funktioniert im Web-Export ohne .NET (C# Web-Export ist in Godot 4 nicht unterstützt), schnelle Iteration, kleine Builds.
- Geringere Rohperformance; Hot-Paths der Sim sorgfältig (Arrays/Packed Arrays, wenig Allokation) bauen.

## Alternativen
C#: Web-Export nicht verfügbar. GDExtension (C++/Rust): hohe Komplexität, später nur für Hot-Paths denkbar.
