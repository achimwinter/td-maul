# Build, Deploy, Release

Zustaendig: devops-release. Hosting-Entscheidung: ADR-0002 (GitHub Pages, Single-Thread-Export, keine COOP/COEP-Header).

## Workflows (`.github/`)
| Datei | Wann | Was |
|---|---|---|
| `workflows/ci.yml` | jeder PR | Parallele Jobs `tests (maul)`, `tests (rogue)` (Composite-Action `actions/run-tests`), `web-export` (Smoke) und Sammel-Job `test-and-export` (Pflicht-Check des Rulesets `main-ci-gate`, schlaegt bei Fehler/Abbruch/Skip eines Teil-Jobs fehl; Name nicht aendern) |
| `workflows/deploy.yml` | Push auf `main` | Tests als **Gate**, dann Export und Pages-Deploy. Schlaegt ein Test oder ein `SCRIPT ERROR` fehl, wird nicht deployt |
| `workflows/release.yml` | Tag `v*` | Tests, Export, GitHub Release mit `td-maul-web-vX.Y.Z.zip` und Changelog-Abschnitt |
| `workflows/balance.yml` | nightly/manuell | Bot-Laeufe, kein Gate |

- Container `barichello/godot-ci:4.4` (per Digest gepinnt, siehe Abschnitt Supply-Chain; Godot 4.4.x, Templates im Image; der Test-Schritt kopiert sie nach `$HOME`). Daher kein Template-Cache (Pull des Images ~50 s je Job ist der groesste Posten). Die Composite-Action cacht `game/.godot/imported` (Key aus `project.godot` und `assets/**`); Deploy/Release bleiben seriell mit beiden Modi als Gate.
- Deploy-Concurrency: Gruppe `pages` ohne `cancel-in-progress`. Ein laufender Deploy wird nie abgebrochen, bei mehreren schnellen Merges bleibt nur der neueste wartende Lauf, es deployt nie ein aelterer Stand nach.
- Der Deploy-Lauf nach einem Merge zeigt, ob neue Action-Versionen funktionieren (PRs deployen nicht).

## CI-Haertung und Supply-Chain
- **Rechte**: Alle Workflows setzen explizit `permissions: contents: read` (deploy zusaetzlich `pages`/`id-token: write`). `release.yml` vergibt `contents: write` nur im Job `release` (der Build-Job fuehrt Tag-Code aus und hat nur read).
- **Eingaben**: `workflow_dispatch`-Inputs (`balance.yml`) laufen nur ueber `env:`, werden gequotet und per Regex validiert, nie direkt in `run:` interpoliert.
- **Pinning**: Alle Actions stehen als volle Commit-SHA mit Versionskommentar (`# v7`). Der Container ist per Index-Digest gepinnt (`barichello/godot-ci:4.4@sha256:595e6173...`, Stand 2026-12-01, ermittelt per Registry-API `docker-content-digest` fuer Tag 4.4).
- **Aktualisieren**: `.github/dependabot.yml` (github-actions, woechentlich, gruppiert) schlaegt neue Action-SHAs vor. Dependabot liest `container:` in Workflows nicht: den Container-Digest bei Godot-Updates von Hand erneuern (`curl -sI` mit Bearer-Token gegen `registry-1.docker.io/v2/barichello/godot-ci/manifests/4.4`, Header `docker-content-digest`) und in ci/deploy/release/balance.yml gleichlautend ersetzen. - **Digest-Konsistenz**: `container.image` kann keine Composite-Action nutzen (Repo-Variablen waeren eine Einstellung ausserhalb des Codes). Massgeblich ist `EXPECTED` in `tools/ci/check-digests.sh`; `ci.yml` ruft das Skript in jedem PR auf und schlaegt fehl, wenn ein Workflow abweicht. Erneuern: neuen Digest in `EXPECTED` und in allen vier Workflows eintragen, Skript lokal ausfuehren.
- **Tag-Schutz (PO-Entscheidung, nicht aktiviert)**: `release.yml` laeuft bei jedem `v*`-Tag. Aktivieren: GitHub -> Settings -> Rules -> Rulesets -> New ruleset -> New tag ruleset; Enforcement Active; Target tags, Muster `v*`; Regeln "Restrict creations", "Restrict updates", "Restrict deletions" (Bypass nur fuer Repo-Admin/PO). Ohne Ruleset prueft nur die `main`-Ahnenpruefung im Workflow.
- Das Tag 4.4 kann upstream auf neue Patch-Versionen zeigen; der Digest friert den getesteten Stand ein.

## Export lokal
```bash
GODOT=~/tools/godot/godot ./tools/web/build.sh release   # -> build/   (wie CI/Deploy)
GODOT=~/tools/godot/godot ./tools/web/build.sh debug     # -> build-debug/ (mit ?nettest-Hook)
python3 -m http.server -d build 8000
```
Das Skript schreibt `game/build_id.txt` (8-stelliger Git-Hash, gitignored; `BuildInfo.id()` haengt ihn an die Version und lehnt im Koop abweichende Builds ab), importiert, exportiert und kopiert `game/web/og.png` ins Ausgabeverzeichnis.

- **Release-Export**: fuer Pages/Releases. Dev-Hook `?nettest=host|join` ist aus.
- **Debug-Export**: nur lokal fuer `tools/net/browser_e2e.mjs` (`GAME_URL=http://localhost:8010/index.html`, Server auf `build-debug`). Nie deployen.
- `export_presets.cfg`: `exclude_filter="tests/*, tools/*, web/*, *.md"` (Dev-Dateien nicht im `.pck`), `include_filter="build_id.txt"`, `html/custom_html_shell="res://web/shell.html"`, `thread_support=false`.
- `game/web/shell.html`: eigene Ladeseite (deutsch, Fortschritt in MB, Pruefung auf WebAssembly/WebGL 2 mit Fehlermeldung, Meta/Open-Graph). `game/web/.gdignore` haelt den Ordner aus dem Editor-Import. Neues OG-Bild: Screenshot mit `WIDTH=1200 HEIGHT=630 SOLO=8 SHOT=game/web/og.png node tools/web/smoke.mjs`.

## Automatischer Smoke-Test
```bash
python3 -m http.server -d build 8000 &
node tools/web/smoke.mjs                       # laedt, wartet auf Canvas, keine Konsolenfehler
SOLO=8 SHOT=/pfad.png node tools/web/smoke.mjs # klickt Solo, wartet 8 s, Screenshot
```
Node >= 22, Chrome aus dem Playwright-Cache (oder `CHROME_BIN`). Nicht Teil der CI.

## Groessen (Stand 2026-12-01, Release-Export)
| Datei | roh | gzip (Pages-Transfer) | brotli (nur lokal gemessen) |
|---|---|---|---|
| `index.wasm` (Engine) | 43,7 MB | 9,4 MB | 6,3 MB |
| `index.pck` (Spiel, Audio inkl.) | 0,52 MB | 0,42 MB | 0,40 MB |
| `index.js` | 0,32 MB | 0,08 MB | 0,07 MB |

- Vorher/nachher Export-Hygiene: `.pck` 331 KB -> 239 KB (ohne Tests/Tools), seither durch Audio (M5-2) 517 KB.
- GitHub Pages liefert **nur gzip** (kein Brotli, nicht konfigurierbar). `cache-control: max-age=600` mit ETag, Revalidierung ist ein 304.
- Der Ladebedarf ist die Engine (Wasm). Naechster Hebel waere ein Custom-Engine-Build ohne ungenutzte Module (3D, Physik, Navigation, XR, ...), geschaetzt 43 -> ~20-25 MB roh. Aufwand/Risiko hoch (eigene scons-Toolchain mit Emscripten im CI), siehe Issue #96; noch nicht gebaut.
- Das `.pck` ist unkomprimiert klein genug; Audio ist der Hauptposten.

## PWA / Offline
`progressive_web_app/enabled` ist **aus**. Technisch waere es ohne COOP/COEP moeglich (Single-Thread, Service Worker liegt unter `/td-maul/`), aber: Koop braucht ohnehin Netz, der Gewinn beschraenkt sich auf Solo-Offline und schnellere Wiederholungsstarts, dafuer riskiert man veraltete Caches neben dem Build-ID-Handshake (Spieler mit altem Cache werden abgelehnt) und der 43-MB-Wasm wird zusaetzlich im Cache gehalten. Empfehlung: in M8 nach Stabilisierung mit eigenem Test (Update-Verhalten) aktivieren. Siehe Issue #96.

## Release
1. `config/version` in `game/project.godot` anheben, `CHANGELOG.md`: Abschnitt `## [X.Y.Z] - Datum` aus `[Unreleased]` bilden (die Release-Notes werden daraus gelesen), PR, Merge.
2. Auf dem gemergten `main`-Commit taggen und pushen: `git tag vX.Y.Z && git push origin vX.Y.Z`.
3. `release.yml` prueft, dass der getaggte Commit auf `main` liegt (`git merge-base --is-ancestor`) und Tag == `config/version`, testet, exportiert und legt das Release mit Zip an. Das Zip ist statisch hostbar (jeder Webserver, keine Spezial-Header).
4. Pages zeigt immer den neuesten `main`-Stand, nicht den Tag.

## Smoke-Test-Checkliste (manuell, Chrome und Firefox, vor Release)
- [ ] Seite laedt, Fortschrittsbalken laeuft, danach Menue; Titel/Favicon stimmen; Konsole ohne Fehler (Firefox: F12).
- [ ] Hard-Reload (Strg+F5) und normaler Reload laden das neue Build (Version stimmt mit `build_id` im Koop-Fehlertext/Overlay).
- [ ] Solo: Spiel startet, Karte erscheint (Dauer notieren), Turm kaufen/platzieren, Welle laeuft, Pause/Speed, Game Over / Neustart.
- [ ] Audio setzt nach erstem Klick ein (Autoplay-Policy), Lautstaerke/Stumm funktioniert.
- [ ] Fenstergroesse aendern, Zoom (Mausrad), Verschieben (WASD/Mitteltaste), Vollbild.
- [ ] Koop auf **zwei Geraeten/Netzen**: Host erzeugt Code, Gast antwortet, Spiel startet synchron, 2+ Minuten ohne Desync, Gast mit altem Build wird mit Versionsmeldung abgelehnt.
- [ ] Ohne WebGL 2 (z.B. Browser-Flag) erscheint die deutsche Fehlermeldung statt eines leeren Bildschirms.
- [ ] Mobil (Touch): Menue sichtbar; Touch-Steuerung ist noch nicht umgesetzt (siehe unten).

## Bekannte Einschraenkungen
- Erststart laedt ~9,4 MB (gzip) Engine; danach HTTP-Cache (10 Min. gueltig, dann 304-Revalidierung).
- Single-Thread: Kartengenerierung und Sim laufen im Hauptthread, die UI kann dabei kurz stocken (Issue #40).
- Koop: WebRTC mit Google-STUN, kein TURN; hinter symmetrischem NAT kann der Aufbau scheitern. Copy/Paste-Signaling statt Relay.
- Kein Brotli auf Pages. Keine COOP/COEP-Header, daher keine Threads/SharedArrayBuffer.
- Safari/iOS und Firefox: bisher nur Chrome headless getestet.

## Test-Browser stumm halten (WSLg)
WSLg leitet Audio aus WSL per PulseAudio (`/mnt/wslg/PulseServer`) an den Windows-Ausgang. Headless Chrome (`--headless=new`) nutzt echte Audioausgabe,
Testlaeufe waren so am Rechner des PO hoerbar. Regeln: Chrome nur ueber `tools/web/chrome.mjs` starten (`--mute-audio`, `PULSE_SERVER=/dev/null`,
`SDL_AUDIODRIVER=dummy`); Godot nur mit `--headless` oder `--audio-driver Dummy`. `tools/web/audio_probe.mjs` misst weiterhin (Analyser im Audio-Graph, geprueft
mit Sanity-Oszillator und Spielmusik: -6,8 dBFS trotz Mute). Test: `game/tests/core/test_tooling_mute.gd`.
