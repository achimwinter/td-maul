# TD Maul (Repo mit zwei Spielmodi: Maul und Rogue)

**Zuerst `UEBERGABE.md` lesen** (aktueller Stand, nächste Schritte). Vor `/clear` und am Ende jeder Arbeitseinheit dort Abschnitte 3-6 aktualisieren und committen.
**Zwei verbindliche Kernideen, je Spielmodus** (ADR-0019, ADR-0013): Maul = `CORE_IDEA.md`, Rogue = `docs/design/CORE_IDEA_ROGUE_ARCHIV.md` (Umsetzung/Annahmen: `docs/DESIGN.md`). Abweichungen nur nach PO-Freigabe.
Ein Repo, ein Web-Export, Moduswahl im Menü; Migration zu `sim_maul/`/`sim_rogue/` läuft in PRs laut `docs/MIGRATION_ZWEI_MODI.md` (Tag `rogue-final` = Rogue-Ausgangsstand 99b3805; `td-rogue` nie anfassen). Tower-Defense, Godot 4.4 (GDScript, GL Compatibility), Web-Export auf GitHub Pages, WebRTC-Koop.
- Projekt liegt in `game/`; Architektur siehe `docs/ARCHITEKTUR.md`.
- Web-Export muss single-threaded bleiben (keine COOP/COEP auf Pages), keine Features nutzen, die Threads oder Compute-Shader brauchen.
- Gameplay deterministisch über `Game.run_seed` halten (Koop).
- Daten (Türme, Gegner, Relikte) datengetrieben in `game/data/<modus>/` (`maul`, `rogue`).

## Struktur & Rollen
- Prozess: `docs/PROZESS.md` (DoR/DoD, Review, Velocity), Entscheidungen: `docs/adr/`. Neue Langzeitentscheidung => ADR schreiben.
- Modulplan: `docs/MODULE.md`, Meilensteine: `docs/PLAN.md`.
- Rollen als Subagenten in `.claude/agents/` (lead-architect, game-designer, gameplay-engineer, netcode-engineer, ui-engineer, technical-artist, qa-engineer, devops-release).
- Godot lokal: `~/tools/godot/godot` (4.4.1, Web-Templates installiert).
