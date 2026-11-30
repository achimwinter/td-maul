# TD Rogue
Roguelike-Tower-Defense, Godot 4.4 (GDScript, GL Compatibility), Web-Export auf GitHub Pages, WebRTC-Koop.
- Projekt liegt in `game/`; Architektur siehe `docs/ARCHITEKTUR.md`.
- Web-Export muss single-threaded bleiben (keine COOP/COEP auf Pages), keine Features nutzen, die Threads oder Compute-Shader brauchen.
- Gameplay deterministisch über `Game.run_seed` halten (Koop).
- Daten (Türme, Gegner, Relikte) datengetrieben in `game/data/`.
