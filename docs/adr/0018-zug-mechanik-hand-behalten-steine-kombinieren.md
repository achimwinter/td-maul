# ADR-0018: Zug-Mechanik (Hand, Behalten, Steine, Kombinieren) und Turmtypen

- **Status:** Ersetzt durch ADR-0022 (Kaufmodell statt Zug-Mechanik). Hand, Behalten, Kombinieren und Draw-RNG sind entfernt; dieser Text bleibt als Historie.
- **Datum:** 2026-12-01
- **Entscheider:** Gameplay-Engineering (Fork TD Maul, Meilenstein C)

## Kontext
`CORE_IDEA.md` ("Tuerme"): Pro Bauphase erhaelt jeder Spieler 5 zufaellige Tier-1-Tuerme, platziert sie, behaelt einen, die anderen werden zu Steinen (reine Wegblocker, verkaufbar). Zwei gleiche Tuerme gleicher Stufe ergeben Tier+1. Mehrere Typen (Einzelziel, Flaeche, Verlangsamung, Gift). Alles seed-deterministisch, jede Aktion ein Command, Daten in `game/data`.

## Entscheidung
**Ziehung.** `rules.draw = {count, pool, stone}`. Bei Spielstart und bei jedem Beginn einer Bauphase (`WaveDirector` nach `wave_cleared`) zieht jeder Slot `count` (5) Karten aus `pool` (Stufe-1-Tuerme) mit Zuruecklegen. Je Spieler ein eigener RNG-Stream `draw_<id>` ueber `RngStreams`: die Haende sind unabhaengig von Spielerzahl, Reihenfolge und anderen Streams. `SimWorld.hands[player]` (Karten-ids) und `drawn[player]` (Entity-ids der platzierten, noch nicht entschiedenen Tuerme) liegen im State-Hash und im Snapshot (validiert: Pool, Groesse, `drawn` nennt nur lebende eigene Tuerme).

**Platzieren.** `BuildCommand` mit einer Karte der Hand: kostenlos, verbraucht die Karte, Turm mit `paid = 0` (kein Gold durch Verkaufen) und Eintrag in `drawn`. Alles andere ueber Commands ist nur erlaubt, wenn die Definition `buyable` ist (Stein, `data/shop/stone.json`, kostet Gold, Erstattung 50 %); sonst Ablehnung `nohand`. Die direkte API `try_build` (Tests/Bots/Dev) ohne `from_command` kauft jede Definition fuer Gold (Altverhalten); `preview_build(..., as_command=true)` prueft wie ein Command (UI).

**Behalten.** `KeepCommand(cell)`: Der Turm muss in `drawn` des Spielers stehen; alle anderen Tuerme der Ziehung werden zu Steinen (neues Entity `stone` auf derselben Kachel, `paid` = 0 (Gold-Farm-Schutz #51: nur gekaufte Steine erstatten), das Hindernis bleibt, die Wegfelder aendern sich nicht), uebrige Handkarten verfallen. Nur in der Bauphase. Beim Wellenstart werden offene Ziehungen automatisch entschieden (erster platzierter Turm bleibt, Hand verfaellt), damit der Timer nie etwas blockiert.

**Kombinieren.** `CombineCommand(cell, other)`: beide Tuerme eigen, entschieden (nicht in `drawn`), gleiche Definition, Definition Stufe+1 mit gleichem `type` existiert (`SimWorld.next_tier_id`, Index `typ|stufe`). Der neue Turm steht auf `cell`, `paid` = Summe, `other` wird frei (Hindernis weg, Felder neu berechnet; ein Weg bleibt immer). Zaehlt wie ein Verkauf zum Wegberechnungs-Budget (ADR-0016 Nachtrag). Nur Bauphase. Gruende bei Ablehnung: `phase`, `invalid`, `pending`, `mismatch`, `max`, `budget`.

**Turmtypen als Daten.** Je Definition `type`, `tier`, `buyable`, `mode`: `single`, `area`, `slow` (Schaden + Verlangsamung `slow_permille` fuer `slow_ticks`), `poison` (Schaden + Gift `poison_dmg` je 10 Ticks fuer `poison_ticks`, Kill-Gold an den Giftturm-Besitzer), `stone` (feuert nie). Je Typ 3 Stufen (`single`, `single_2`, `single_3`, ...). Gegner tragen `slow_pm/slow_left` und `poison_dmg/poison_left/poison_owner` (Hash, Snapshot, validiert); staerkerer Effekt ersetzt, gleich starker verlaengert, Verlangsamung ganzzahlig `speed * (1000 - pm) / 1000`. Datenvalidierung (`SimWorld.data_error`) prueft Modi, Pflichtfelder je Modus, eindeutiges `typ|stufe`, Pool (nur Stufe 1, existierend) und Steindefinition.

**Bot.** `tools/bot.gd` spielt ueber Commands: Handkarten neben den Gegnerweg setzen (Maze-Bot) bzw. zufaellig (Random-Bot), einen behalten (bevorzugt eine Sorte, die er schon hat), gleiche Tuerme kombinieren, frei gewordene Kachel mit einem Stein zumauern, mit Gold Steine fuer die Serpentinen-Waende kaufen.

## Konsequenzen
- Gold hat eine neue Rolle: Steine fuer das Maze (10 Gold, Erstattung 5); Kill-Gold bleibt. Die Draw-Tuerme sind der Kampfkern.
- Snapshot/Hash/Wire: neue Commands `keep`, `combine`; neue Snapshot-Felder `hands`, `drawn` und Gegner-Effekte (nicht abwaertskompatibel; Handshake prueft Build-ID und Content-Hash).
- UI: Draw-Panel (Handkarten als Knoepfe, Tasten 1-n), Behalten (K) und Kombinieren (C, Partner gruen markiert), Steine grau gezeichnet, offene Ziehung pulsierend umrandet.
- Offen: Relikte (CORE_IDEA), Luft-Abwehr/Gold-Bonus-Typen, Baubereiche je Spieler, Balancing der Werte.

## Alternativen
- **Karten als Gold-Shop mit steigenden Preisen:** widerspricht der Kernidee (Zug-Mechanik).
- **Keep per Auswahl vor dem Platzieren:** nimmt den Reiz, mit allen 5 Tuermen das Maze zu probieren.
- **Combine-Ergebnis auf freier Kachel:** haette Gold/Platz erzeugt; so schrumpft das Maze beim Kombinieren (bewusst, Stein dazukaufen).

## Nachtrag (PO-Wunsch, D3): Flieger und Zielart
Turmdaten `targets` = `ground` (Standard) | `both` (kein reiner Luftturm). Gegnertyp `flying: true` (`air`, `rules.wave.air_every` = 5, `air_type`; Boss hat Vorrang): Flieger folgen keinem Flowfield, sondern fliegen Luftlinie zur Mitte des jeweils naechsten Teilziels (Integer-Mathe, `Fx.isqrt`), ignorieren Mauern/Tuerme/Felsen und blockieren weder Bau noch Wegpruefung. `Enemy.x/y` sind Zustand (Hash, Snapshot; Flieger-Position muss zur Kachel `cur` passen). `nearest_enemy/enemies_in_radius` filtern nach Zielart, Flaechenschaden verschont Flieger bei `ground`-Tuermen. `targets` liegt im Hash (identity_strings) und im Content-Hash (shop). Single/Slow sind `both`, Area/Poison `ground`.
