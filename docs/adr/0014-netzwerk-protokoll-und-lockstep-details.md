# ADR-0014: Netzwerk-Protokoll und Lockstep-Details

- **Status:** Accepted
- **Datum:** 2026-12-01
- **Entscheider:** netcode-engineer (Umsetzung M4), Review: Auftraggeber/Architektur-Review (#34-#36)

## Kontext
ADR-0003/0004/0009 legen WebRTC, Lockstep und Copy/Paste-Signaling fest. Offen waren Protokolldetails, Resync, Fehlerfaelle und die Koop-Regeln. Das unabhaengige Review (#34, #35, #36) hat Luecken benannt (kein Snapshot, verspaetete Commands, Sim-Steuerung am Lockstep vorbei).

## Entscheidung
**Topologie/Transport.** Sterntopologie: Host = Peer 1 = Spieler 0, Clients Peer 2.. = Spieler 1.. (bis 4). `Transport` (Signale `peer_connected/peer_disconnected/message`, zuverlaessig + geordnet): `WebRtcTransport` (je Client eine `WebRTCPeerConnection`, vorab ausgehandelter DataChannel id 1), `LoopbackTransport` (Tests). Nachrichten = `Dictionary` mit Typ `k`, kodiert per `var_to_bytes` / `bytes_to_var` (nie mit Objekten). Commands reisen als `Command.to_dict()`; der Empfaenger setzt Spieler und Tick aus der Protokollherkunft (Netzdaten nie vertrauen). Signaling: `Signaling`-Interface; Stufe 1 `CopyPasteSignaling` (Code `TDR1:` + Base64(Deflate(JSON)), ICE vollstaendig gesammelt, kein Trickle). Relay (Stufe 2) = weitere Unterklasse, nicht gebaut. STUN: `stun.l.google.com`; kein TURN (strenge NATs scheitern, bekannte Grenze).

**Handshake.** Client sendet `hello {v, content}` (Protokollversion, Content-Hash der lokalen `rules`+`shop`). Host lehnt bei Abweichung ab (`reject`, klare Meldung), sonst `welcome {p, players}` + `roster`. Start durch den Host: `start {seed, rules, shop, delay, players, content}`. Clients nutzen Seed und Regeln des Hosts (nie lokales `randi()`), pruefen den Content-Hash. Der Content-Hash fliesst auch in den State-Hash ein.

**Lockstep.** Vor Tick t veroeffentlicht jeder Peer seine Eingaben (auch leer) fuer Tick t+delay (`in {p,t,c}`); der Host relayt sie an die anderen Clients (Herkunft = Absender). Tick t laeuft erst, wenn Eingaben **aller** Spieler fuer t vorliegen; sonst wartet die Session (stallt), sie verwirft nie. Ticks 0..delay-1 sind leer vorbelegt. Eingaben sind pro (Spieler, Tick) idempotent (Duplikate ignoriert); `SimWorld.submit` lehnt Vergangenheit/Duplikate ab, die Session wertet `false` als schweren Fehler (Abbruch). Netzgrenze: Eingaben > Tick+600 oder < Tick-200 werden verworfen. Ausfuehrungsreihenfolge: (Spieler, seq, serialisierter Command) - totale Ordnung. Eingabe-Delay: Host leitet ihn beim Start aus der gemessenen RTT ab (`2 + ceil(RTT/50 ms)`, 4..12 Ticks), Standard 4 (200 ms). Er ist pro Lauf fix (adaptiv mitten im Lauf: spaeter).

**Takt/Steuerung.** Der `LevelRunner` ruft nur `TickSource.try_step()` (`SoloTickSource` oder `LockstepSession`) und `submit_local()`; er ruft nie `world.step()/submit()` selbst. Im Koop gilt fix 1x, keine Pause (Speed/Pause aendern die Tick-Rate und laufen sonst am Lockstep vorbei); ein spaeteres `SetSpeedCommand` waere ein regulaerer Command. Simulationszeit wird im Koop nie verworfen (`_acc`-Reset nur Solo).

**State-Hash und Resync.** Alle 20 Ticks (1 s) sendet jeder Client seinen Hash an den Host, der Host broadcastet seinen. Verglichen wird immer gegen den Host. Hash deckt Zahlen, Entities (inkl. Definition/Besitzer/Modus), WaveDirector-Queue, offene Commands, RNG-Zustand und Content-Hash ab. Bei Abweichung fordert der Client einen Snapshot an (`snap_req`); der Host sendet `SimWorld.to_dict()` (Deflate, in 12-KB-Stuecken, Hash+Tick zur Pruefung); der Client baut die Welt per `SimWorld.from_dict` neu (Karte aus Seed) und spielt anhand des aufbewahrten Eingabeverlaufs (200 Ticks) weiter. Max. 3 Resyncs, danach Abbruch mit Meldung "Desync ...". Ohne `auto_resync` sofort Abbruch.

**Disconnect.** Faellt ein Peer aus, meldet die Session `peer_lost`; der Lockstep pausiert (fehlende Eingaben) und die UI zeigt eine Meldung mit Rueckkehr ins Menue. Wiederverbinden ist nicht umgesetzt (Snapshot-Mechanismus waere die Basis). Hostausfall beendet die Sitzung (ADR-0003).

**Game Over.** `SimWorld.step()` zaehlt den Tick bei Niederlage nicht weiter. Die Session behandelt Game Over als Endzustand (`Phase.ENDED`): keine Eingaben mehr, kein Warten.

**Koop-Regeln (DESIGN Annahme 9).** Gold/EXP/Level/Basis gemeinsam. Jeder Spieler darf kaufen, upgraden und Level-up waehlen; `owner_id` am Gebaeude ist nur Information, kein Recht. Level-up-Wahlen gehoeren der Gruppe: die aelteste offene Wahl wird vom ersten ausgefuehrten `ChooseLevelUpCommand` entschieden (Reihenfolge: Tick, Spieler, seq); weitere Wahlen desselben Ticks betreffen die naechste offene Wahl oder verfallen.

## Konsequenzen
+ Alles ausser dem Verbindungsaufbau ist headless testbar (2-3 Sessions im selben Prozess).
+ Resync benoetigt keine Sim-Sonderlogik ausser `to_dict/from_dict`.
- Resync stoppt den Client ca. 1 s (Karte wird neu erzeugt).
- Echter WebRTC-Betrieb braucht Browser-Tests; Desktop braucht webrtc-native.
- Delay fix pro Lauf; Mitspieler mit schlechter Leitung bremsen alle (Lockstep).

## Alternativen
Snapshot-Replikation der Entities (Bandbreite/Komplexitaet), Host-Relay ohne Lockstep (Host-Latenz fuer alle), Rollback-Netcode (Aufwand, Sim muss rueckspulbar sein).

## Nachtrag (Review-Haertung)
- **Validierung:** pro Richtung eine Whitelist an Nachrichtentypen (Host->Client: welcome, roster, reject, ping, start, in, hash, lost, snap, bye; Client->Host: hello, pong, in, hash, snap_req, bye). Commands werden gegen die Nutzlast-Pruefung der Command-Klasse geprueft (`Command._valid_payload` via `Wire.decode_commands`, einzige Quelle), Duplikate (seq) im Frame first-wins, max. 32 Commands/Frame (`Wire.MAX_CMDS_PER_FRAME`, auch beim Absenden erzwungen, s.u.), Hash-Fenster begrenzt, `snap_req` Rate-Limit (3 s), `start`/`snap` mit Grenzwerten, Resync-Timeout 15 s.
- **Build-ID:** `hello` enthaelt `BuildInfo.id()` (Projektversion + optional `res://build_id.txt`, vom Export/CI mit Git-Hash zu schreiben). Abweichung => `reject` mit klarer Meldung. Ohne Datei vergleichen Dev-Builds nur die Version.
- **Slots:** Der Host kann bis zu 3 Clients einladen (je Client ein Code-Paar; UI mit mehreren Slots, "Neuer Code" erzeugt einen Slot neu). Doppeltes Angebot: alter Link wird geschlossen; doppelte Antwort wird ignoriert.
- **Game Over:** `Phase.ENDED` wird auch ohne `try_step` erreicht (`poll`), Signal `ended`; das Overlay zeigt dann nichts mehr. Faellt ein Peer aus, werden bereits bekannte Eingaben noch abgearbeitet (max. `delay` Ticks), dann pausiert die Session.
- **Dev-Hook** `?nettest` ist nur in Debug-Exporten aktiv.
- **Commands je Tick begrenzt (#141):** `Wire.MAX_CMDS_PER_FRAME` (32) gilt fuer Sender und Empfaenger. `_publish` veroeffentlicht je Tick hoechstens 32 Commands; der Rest bleibt in der lokalen Queue und geht in den folgenden Ticks raus (Reihenfolge und `seq` bleiben erhalten, keine Verzoegerung der Ausfuehrung ueber die Queue-Laenge hinaus). Die Queue ist auf `MAX_QUEUE` (512) begrenzt; weitere `submit_local`-Aufrufe werden abgelehnt (`rejected_local`). Der Empfaenger verwirft ueberlange Nachrichten weiterhin (boeswilliger Peer), ein ehrlicher Sender erzeugt sie aber nie, daher kein Stall.
- **Spielmodus (ADR-0019, `PROTO` 2):** `hello`, `welcome` und `start` tragen `mode` (Modus-ID). Der Host prueft nach `v` zuerst den Modus und lehnt mit `reject` (`why: "mode"`) ab, bevor Daten ausgetauscht werden; der Client bricht bei fremdem Modus in `welcome`/`start` ab (`LockstepSession.fail_code == "mode"`). Content-Hash = Modus-ID + Regeln + Shop + sortierte Command-Typnamen (`GameMode.content_hash`). Die Command-Registry wird je Sitzung auf den Katalog des Modus gesetzt (`GameMode.register_commands`, leert vorher), fremde Typen fallen in `Command.from_dict` durch. Typfremde Handshake-Felder (int statt String) werden ohne Skriptfehler abgelehnt (`_same`).
