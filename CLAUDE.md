# TD Rogue

**Zuerst `UEBERGABE.md` lesen** (aktueller Stand, nächste Schritte). Vor `/clear` und am Ende jeder Arbeitseinheit dort Abschnitte 3-6 aktualisieren und committen.
**`CORE_IDEA.md` ist die verbindliche Kernidee** (Umsetzung/Annahmen: `docs/DESIGN.md`). Abweichungen nur nach PO-Freigabe.
Roguelike-Tower-Defense, Godot 4.4 (GDScript, GL Compatibility), Web-Export auf GitHub Pages, WebRTC-Koop.
- Projekt liegt in `game/`; Architektur siehe `docs/ARCHITEKTUR.md`.
- Web-Export muss single-threaded bleiben (keine COOP/COEP auf Pages), keine Features nutzen, die Threads oder Compute-Shader brauchen.
- Gameplay deterministisch über `Game.run_seed` halten (Koop).
- Daten (Türme, Gegner, Relikte) datengetrieben in `game/data/`.

## Struktur & Rollen
- Prozess: `docs/PROZESS.md` (DoR/DoD, Review, Velocity), Entscheidungen: `docs/adr/`. Neue Langzeitentscheidung => ADR schreiben.
- Modulplan: `docs/MODULE.md`, Meilensteine: `docs/PLAN.md`.
- Rollen als Subagenten in `.claude/agents/` (lead-architect, game-designer, gameplay-engineer, netcode-engineer, ui-engineer, technical-artist, qa-engineer, devops-release).
- Godot lokal: `~/tools/godot/godot` (4.4.1, Web-Templates installiert).
