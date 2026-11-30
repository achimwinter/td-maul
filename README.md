# TD Rogue

Roguelike-Tower-Defense mit Koop, gebaut in **Godot 4**, als statische Web-App auf GitHub Pages.

## Entwickeln
1. Godot 4.4 (Standard, nicht .NET) installieren: https://godotengine.org/download
2. `game/project.godot` im Editor öffnen, F5 startet.
3. Web-Export lokal: Projekt -> Exportieren -> "Web" (benötigt Export-Templates), Ausgabe nach `build/`.
   Testen: `python3 -m http.server -d build 8000`

## Deployen
Repo auf GitHub pushen, unter Settings -> Pages "Source: GitHub Actions" wählen. Jeder Push auf `main` deployt automatisch.

Details: [docs/ARCHITEKTUR.md](docs/ARCHITEKTUR.md)
