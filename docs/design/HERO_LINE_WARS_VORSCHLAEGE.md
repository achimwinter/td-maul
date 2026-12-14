# Hero Line Wars: Vorschläge für die offenen Punkte (Phase H1)

> Status: **Vorschlag** (2026-12-14), zur PO-Freigabe. Beantwortet die offenen Punkte aus ADR-0026 / `HERO_LINE_WARS_ENTWURF.md`. **Alle Zahlen sind ganzzahlige Platzhalter** zum Balancing in H5. Die Sim-Daten in `game/data/hero/` setzen genau diese Werte um (H1).
> Einheiten der Sim: 20 Ticks pro Sekunde; Längen in **Zentikacheln** (1 Kachel = 100); Geschwindigkeit in Zentikacheln pro Tick (14 = 2,8 Kacheln/s); Zeiten in Ticks (20 = 1 s); Anteile in Promille (1000 = 100 %).

## 1. Teamzahl
- **Start: 2 Teams zu je 2 Spielern (4 Spieler)**, `team_size` 2 in den Daten.
- **Später bis 3 Teams (6 Spieler):** die Geometrie ist je Team eine verschobene Kopie derselben Zone (siehe 2.), mehr Teams brauchen nur mehr Kopien. Obergrenze `max_teams` 3, Web-Leistung dann messen (ADR-0026).
- Senden: der Absender wählt eine **Ziel-Lane** (ein Spieler eines anderen, noch lebenden Teams). Bei 2 Teams ist das die Lane des Gegners; die UI (H2) schlägt die gegenüberliegende Lane vor. Mit 3 Teams wählt man zusätzlich das Zielteam.
- Eliminiertes Team: seine Lanes nehmen nichts mehr an, seine Helden frieren ein, das Spiel läuft weiter, bis nur noch ein Team übrig ist.

## 2. Lane-Geometrie
Jedes Team besitzt eine **Zone von 40 x 48 Kacheln**; Zonen liegen nebeneinander (Abstand 4 Kacheln, Versatz x = 44 je Team). Die Zonen sind **nur Darstellung/Heldenbereich**: gesendete Einheiten erscheinen direkt am Anfang der Ziel-Lane (kein Weg über die Karte), Helden verlassen ihre Zone nie. Dadurch gibt es **keinen Held-gegen-Held-Kampf** (wie im Original); Helden verteidigen nur die eigene Zone.

Koordinaten (Kacheln, relativ zur Zone), alle Wege **achsenparallel** (kein Wurzelziehen in der Sim):

| Teil | Punkte (x,y) | Länge |
|---|---|---|
| Lane 0 (oben) | (4,2) → (4,18) → (26,18) → (26,24) | 16 + 22 + 6 = 44 |
| Lane 1 (unten) | (4,46) → (4,30) → (26,30) → (26,24) | 16 + 22 + 6 = 44 |
| Zusammenführung | beide Lanes enden in **(26,24)** | |
| gemeinsamer Weg | (26,24) → (36,24) | 10 |
| Teambasis | (36,24), Einheiten erreichen sie = Lebensverlust | |
| Helden-Spawn | (26,24) (Zusammenführung) | |

- Gesamtweg je Einheit **54 Kacheln**: ca. 19 s bei 2,8 Kacheln/s. Helden laufen 4,4 Kacheln/s und brauchen von Lane 0 zu Lane 1 (Luftlinie, frei in der Zone) etwa 3 s.
- Der gemeinsame Weg (10 Kacheln) ist der Ort, an dem sich Einheiten beider Lanes mischen; dort kann ein Held beide Lanes erreichen.
- Held darf sich überall in der eigenen Zone bewegen (Rechteck, keine Hindernisse in H1).
- Einheiten spawnen in einer **Warteschlange je Lane** (1 Einheit alle 10 Ticks, max. 60 wartend) und laufen ohne Kollision.

## 3. Einkommen und Anfangswerte
| Wert | Vorschlag |
|---|---|
| Startgold je Spieler | 100 |
| Basiseinkommen | 8 Gold je Tick-Intervall |
| Einkommens-Intervall | alle 200 Ticks (10 s) |
| Einkommens-Zuwachs | dauerhaft beim **Kauf** einer Einheit (Spalte Einkommen unten) |
| Kill-Gold (Kopfgeld) | direkt an den Besitzer des Helden, der die Einheit tötet |
| Basis-Leben je Team | **40** (verlorene Leben = `Leben`-Wert der durchgekommenen Einheit) |
| Held-Respawn | 200 Ticks (10 s) + 60 Ticks je Level (Level 1: 13 s, Level 10: 40 s), danach volles Leben/Mana an der Zusammenführung |
| Max. gleichzeitig senden | 20 je Befehl |

Beispiel: 10 Soldaten (250 Gold) heben das Einkommen um 20 je 10 s; Amortisation 125 s. Späher amortisieren schnell (10 Gold, +1), Titanen sind teuer, aber stark (400 Gold, +32).

## 4. Einheitentabelle (Senden, 8 Typen)
Einheiten verteidigen nie; sie laufen die Ziel-Lane ab und greifen Helden des Zielteams in Reichweite an (bleiben stehen, solange einer in Reichweite ist). Rüstung senkt Schaden: `Schaden * 100 / (100 + 6 * Rüstung)`.

| Id | Name | Kosten | HP | Schaden | Angriffs-CD (Ticks) | Tempo | Rüstung | Reichweite | Leben (Leck) | Einkommen + | Kopfgeld | XP |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| scout | Späher | 10 | 60 | 4 | 20 | 18 | 0 | 100 | 1 | 1 | 2 | 4 |
| soldier | Soldat | 25 | 150 | 8 | 20 | 14 | 1 | 100 | 1 | 2 | 5 | 8 |
| archer | Bogenschütze | 40 | 110 | 12 | 24 | 14 | 0 | 500 | 1 | 3 | 8 | 12 |
| knight | Ritter | 70 | 380 | 14 | 24 | 12 | 5 | 100 | 2 | 5 | 14 | 20 |
| mage | Magier | 100 | 220 | 30 | 30 | 13 | 1 | 600 | 2 | 8 | 20 | 30 |
| wyvern | Wyvern | 140 | 450 | 25 | 20 | 20 | 2 | 300 | 3 | 11 | 28 | 40 |
| golem | Belagerungsgolem | 180 | 900 | 40 | 30 | 10 | 4 | 100 | 4 | 14 | 35 | 50 |
| titan | Titan | 400 | 2600 | 90 | 40 | 9 | 8 | 150 | 10 | 32 | 80 | 120 |

Richtwert: Einkommen-Zuwachs ca. 8 % der Kosten je 10 s (Titan 8 %, Späher 10 %).

## 5. Upgrades (je Spieler, 5 Stufen)
Gold-Kosten je Stufe 1-5. "Held" wirkt auf den eigenen Helden, "Truppen" auf alle künftig gesendeten Einheiten dieses Spielers.

| Id | Name | Bereich | Wirkung je Stufe | Kosten |
|---|---|---|---|---|
| up_hero_damage | Waffenschmiede | Held | +4 Schaden | 60 / 120 / 200 / 320 / 480 |
| up_hero_armor | Rüstungsschmiede | Held | +1 Rüstung | 50 / 100 / 170 / 260 / 380 |
| up_hero_life | Heldenvitalität | Held | +120 max. Leben | 60 / 120 / 200 / 320 / 480 |
| up_unit_life | Gepanzerte Truppen | Truppen | +10 % HP | 80 / 160 / 260 / 400 / 600 |
| up_unit_damage | Geschärfte Waffen | Truppen | +10 % Schaden | 80 / 160 / 260 / 400 / 600 |
| up_unit_armor | Schwere Rüstung | Truppen | +1 Rüstung | 70 / 140 / 230 / 360 / 520 |
| up_income | Handelskontor | Wirtschaft | +2 Basiseinkommen | 100 / 200 / 350 / 550 / 800 |

Held-Fähigkeiten werden nicht mit Gold, sondern mit **Fertigkeitspunkten** gelernt (siehe 6.).

## 6. Helden (WC3-Stil, 4 Stück)
Gemeinsame Regeln: Level 1-10; je Level +1 Fertigkeitspunkt, Held-Werte steigen linear. **XP-Schwellen** (kumulativ für Level 2-10): 60, 160, 300, 500, 760, 1080, 1480, 1960, 2520. XP bekommt der Held, der die Einheit tötet (Fähigkeits-Kills zählen). Fähigkeiten 1-3: bis Rang 3, Rang n ab Level `2n-1`. **Ultimate: Rang 1 ab Level 6, Rang 2 ab Level 9** (10 Punkte, aber 11 Ränge: man kann nicht alles ausbauen). Regeneration alle 20 Ticks. Mana wird nur durch Fähigkeiten verbraucht.

| Held | Rolle | Leben (+/Level) | Mana (+/Level) | Schaden (+/Level) | Rüstung | Reichweite | Tempo | Angriffs-CD |
|---|---|---|---|---|---|---|---|---|
| paladin Lichtwächter | Nahkampf-Tank | 760 (+110) | 160 (+20) | 26 (+3) | 3 | 120 | 20 | 20 |
| blademaster Klingentänzer | Nahkampf-Schaden | 620 (+95) | 130 (+20) | 30 (+4) | 1 | 110 | 23 | 20 |
| archmage Frostmagier | Fernkampf-Magier | 480 (+75) | 260 (+40) | 18 (+2) | 0 | 550 | 20 | 20 |
| ranger Waldläuferin | Fernkampf-Schaden | 520 (+80) | 150 (+25) | 22 (+3) | 1 | 600 | 22 | 20 |

Fähigkeiten (Werte je Rang 1/2/3; Radius/Reichweite in Zentikacheln, Zeiten in Ticks):

**Lichtwächter (paladin)**
| Fähigkeit | Art | Wirkung | Mana | Abklingzeit |
|---|---|---|---|---|
| Heiliges Licht | Heilung | heilt 150 / 300 / 450 | 30 / 40 / 50 | 120 |
| Hammer des Zorns | Zielgebiet (Reichweite 600, Radius 120) | 60 / 120 / 180 Schaden, Betäubung 30 / 40 / 50 | 40 / 45 / 50 | 160 |
| Aura der Hingabe | Passiv | +1 / 2 / 3 Rüstung, +1 / 2 / 3 Leben-Regeneration | - | - |
| **Göttlicher Schild** (Ult, Rang 1/2) | Stärkung | unverwundbar 100 / 160 Ticks | 120 / 150 | 1200 / 1000 |

**Klingentänzer (blademaster)**
| Fähigkeit | Art | Wirkung | Mana | Abklingzeit |
|---|---|---|---|---|
| Wirbelwind | Nova (Radius 220) | 50 / 90 / 130 Schaden | 35 / 40 / 45 | 120 |
| Kritischer Schlag | Passiv | jeder 5. / 4. / 3. Angriff mit 200 % / 250 % / 300 % Schaden (Zähler, kein Zufall) | - | - |
| Klingentanz | Stärkung (140 Ticks) | +30 % / 50 % / 70 % Angriffstempo | 40 | 300 |
| **Schwertsturm** (Ult, Rang 1/2) | Nova (Radius 350) | 220 / 400 Schaden | 150 / 175 | 1400 |

**Frostmagier (archmage)**
| Fähigkeit | Art | Wirkung | Mana | Abklingzeit |
|---|---|---|---|---|
| Eissplitter | Zielgebiet (Reichweite 650, Radius 150) | 70 / 130 / 200 Schaden, 40 % langsamer für 60 | 30 / 35 / 40 | 60 |
| Frostnova | Nova (Radius 250) | 40 / 80 / 120 Schaden, 50 % langsamer für 80 | 50 / 60 / 70 | 140 |
| Brillanz | Passiv | +1 / 2 / 3 Mana-Regeneration | - | - |
| **Blizzard** (Ult, Rang 1/2) | Zielgebiet (Reichweite 700, Radius 400) | 300 / 520 Schaden, 60 % langsamer für 100 | 180 / 220 | 1200 |

**Waldläuferin (ranger)**
| Fähigkeit | Art | Wirkung | Mana | Abklingzeit |
|---|---|---|---|---|
| Pfeilhagel | Zielgebiet (Reichweite 650, Radius 260) | 80 / 140 / 200 Schaden | 40 / 45 / 50 | 100 |
| Schnellfeuer | Stärkung (100 Ticks) | +25 % / 40 % / 55 % Angriffstempo | 35 | 240 |
| Naturkraft | Passiv | Lebensraub 5 % / 10 % / 15 % des Angriffsschadens | - | - |
| **Sternenregen** (Ult, Rang 1/2) | Zielgebiet (Reichweite 700, Radius 450) | 260 / 460 Schaden, Betäubung 0 / 20 | 160 / 190 | 1200 |

Auto-Angriffe nutzen die Rüstungsformel, **Fähigkeitsschaden ignoriert Rüstung** (magisch).

## 7. Offene Punkte für den PO
1. Gefällt die Heldenliste (Rollen/Namen)? Eigene Namen, keine Warcraft-Marken.
2. Kein Held-gegen-Held-Kampf (Heldenzone je Team): ok?
3. Einkommen-Zuwachs beim **Kauf** (nicht erst beim Spawn): ok?
4. Kopfgeld und XP nur an den Helden, der tötet (nicht geteilt): ok?
5. Basis-Leben 40 und Leck-Werte: Platzhalter, in H5 zu balancen.
