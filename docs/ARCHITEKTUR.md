# Architektur

## Engine-Entscheidung: Godot 4 (GDScript)
- Web-Export ist ein statisches Bundle (HTML/WASM/PCK) -> läuft direkt auf GitHub Pages.
- Single-Thread-Export (`thread_support=false`): braucht **keine** COOP/COEP-Header, die GitHub Pages nicht setzen kann.
- 2D-Pipeline ideal für schöne Texturen: Shader, Partikel, Licht/Normal-Maps, Tilemaps, AnimatedSprite2D.
- Unity WebGL geht auch, ist aber deutlich größer (Ladezeit) und Lizenz/CI-aufwendiger.
- Renderer: GL Compatibility (Pflicht für Web).

## Koop ohne Server
- WebRTC P2P (`WebRTCMultiplayerPeer`), im Browser nativ verfügbar. Desktop-Editor braucht die `webrtc-native` GDExtension (AssetLib) zum Testen.
- Host-autoritativ: Host simuliert, Clients senden Eingaben (Turm bauen, Upgrade wählen).
- Run ist seed-deterministisch (`Game.new_run(seed)`): Karte, Wellen, Roguelike-Angebote lassen sich über den Seed teilen.
- Signaling (Verbindungsaufbau) ist der einzige Teil, der "etwas" braucht:
  1. **Start:** Copy/Paste von Offer/Answer-Codes (kein Server, funktioniert sofort).
  2. **Später:** kostenloser Relay (z.B. öffentlicher MQTT/Nostr-Broker oder Cloudflare Worker) für Room-Codes.
- STUN: öffentlicher Google-STUN; Spieler hinter strengem NAT bräuchten TURN.

## Ordner
- `game/` Godot-Projekt (`project.godot`)
  - `scenes/`, `scripts/{autoload,towers,enemies,roguelike,net}`, `assets/`, `data/` (Türme/Gegner/Relikte als `.tres`/JSON), `ui/`
- `build/` Export-Output (ignoriert)
- `.github/workflows/deploy.yml` baut bei Push auf `main` und deployt auf Pages

## Spielidee (Entwurf)
- Pro Run: verzweigte Karte (Slay-the-Spire-artig), jeder Knoten = TD-Level mit Wellen.
- Nach jeder Welle/Level: Roguelike-Wahl (Turm, Relikt, Upgrade), Koop: jeder wählt, Auswahl teils geteilt.
- Meta-Fortschritt in `localStorage` (Godot `user://` -> IndexedDB im Browser).
