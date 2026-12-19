# KASKADE – ein 5-Minuten-Spiel über Weltraummüll

Du bist Crew-Mitglied der Raumstation *Aurora*, an deinem letzten Tag vor dem Heimflug.
Ein toter Satellit zerbricht, und eine Trümmerwolke rast auf euch zu. Halte die Station in
fünf Minispielen zusammen. Am Ende zeigt das Spiel, dass der Müll echt ist.

**Engine:** Godot **4.5 stable** (GDScript, 2D, Renderer *Compatibility*).
**Ziel-Plattform:** Browser (Web-Export → itch.io / QR-Code), Querformat, Maus **und** Touch.

---

## Schnellstart (jede Person, Tag 1)

1. **Godot 4.5 stable** herunterladen (Standard-Version, **nicht** .NET/C#): <https://godotengine.org/download/archive/>
   → Alle im Team nutzen **exakt dieselbe Version**, sonst ändert der Editor ständig Dateien.
2. Repo klonen und in Godot öffnen: *Importieren* → `project.godot` auswählen.
3. **F5** startet das ganze Spiel. **F6** startet nur die gerade offene Szene. So testest du dein Minispiel allein.

## Projektstruktur

```
scenes/menu/menu.gd        Startmenü: "Story spielen" oder "Minispiele" (jedes Spiel einzeln)
core/games.gd              Liste aller 13 Minispiele (neues Spiel hier eintragen)
scenes/story/story.gd      ★ DAS SPIEL: Visual Novel im Figma-Look (Hauptszene)
scenes/story/speech_box.gd Sprechbox mit Namens-Reiter (per Code gezeichnet)
data/story.json            Alle Texte + Entscheidungsbaum (aus Story.docx erzeugt)
tools/story_from_docx.py   Wandelt Story.docx → data/story.json
core/look.gd               Figma-Design: Farben, Schrift Datatype, Größen in vh
assets/                    Hintergrund, Figuren (Kind, S.E.P.P.), Schrift
core/minigame.gd           ★ Basisklasse für ALLE Minispiele (die Team-Schnittstelle)
scenes/minigames/<name>/   Ein Ordner pro Minispiel – gehört EINER Person
autoload/game_state.gd     Eingaben, Vollbild am Handy, Hinweis "Handy drehen"
tests/smoke_test.gd        Automatischer Test: Baum, ALLE Wege, Minispiele
scenes/intro|hub|ending/   Alter Prototyp (wird nicht mehr gestartet)
```

## Ablauf

```
Menü → Story: Intro (Black Screen) → S.E.P.P. warnt → Entscheidung (2 Antworten) → Ergebnis-Text
   → evtl. Minispiel → nächstes Event → … → eines von 14 Enden → "Deine Entscheidungen"
```

* Wer spricht, steht **vor** der Sprechbox, die andere Figur dahinter. Beide schweben.
* Alles ist in Bildschirm-Anteilen gebaut (Schrift in vh) → passt auf Handy, Tablet, Laptop.
  Minispiele laufen in einem festen 16:9-Feld in der Mitte.
* Jeder Weg durch den Baum hat mindestens ein Minispiel (prüft der Test automatisch).

### Texte ändern (Bruno & Vanessa)

1. Texte in **data/Story.docx** ändern (gleiches Format wie bisher: Tabellen + "Ende N – Titel").
2. Im Projektordner: `pip install python-docx` und `python tools/story_from_docx.py`
3. Godot starten – fertig.

Das Skript erledigt dabei automatisch: doppelte Absätze am Event-Anfang überspringen,
Schreibweise "Mikroschrott" vereinheitlichen, fehlendes BI-Event durch BE ersetzen.

### Minispiele in der Story (Feedback 12. Dezember)

* 5 Minispiele: Ausweichmanöver, Leck abdichten, Trümmer zerkleinern, Kontrollierter Absturz,
  Funkverbindung (optional – `USE_COMMS` in `tools/story_from_docx.py`).
* Wo sie vorkommen: Liste `PLACEMENTS` in `tools/story_from_docx.py`.
* Gewinnen oder Verlieren ändert den Weg **nicht** (US-04). S.E.P.P. leitet vorher über und
  kommentiert danach das Ergebnis (Texte: `GAME_TEXTS`).
* Regeln, die der Test prüft: erstes Spiel nach der 2. Entscheidung, 1–3 pro Weg, keines doppelt.
* Tester: im Minispiel **G** = sofort gewinnen, **V** = sofort verlieren.

## ★ Die Minispiel-Schnittstelle

Jedes Minispiel ist eine Szene mit `Node2D` als Wurzel und einem Skript, das von `Minigame` erbt:

```gdscript
extends Minigame

func _init() -> void:
	title = "Mein Minispiel"
	instructions = "Kurze Anleitung, max. 1 Zeile"
	time_limit = 20.0

func start() -> void:          # einmalig
	pass

func tick(delta: float) -> void:   # jeden Frame, solange das Spiel läuft
	if gewonnen:
		finish(true)            # oder finish(false, "EIGENER TEXT")

func on_timeout() -> void:     # Zeit abgelaufen (Standard: verloren)
	finish(true)

func _draw() -> void:          # zeichnen; wird automatisch jeden Frame aufgerufen
	draw_stars()
```

**Regeln:**
- **Nicht** `_ready()` oder `_process()` überschreiben, sondern `start()` und `tick()` verwenden.
- Spielfeld ist **1280 × 720**. Klicks kommen auch per Touch an. Nutze `is_click(event)` in `_unhandled_input`.
- Helfer in der Basisklasse: `difficulty()` (0 → 1 über die Zeit), `show_message()`, `draw_debris()`, `draw_text()`, `draw_stars()`.
- Story-Infos für das Ende gehören in `GameState.flags["..."] = true`.
- **Neues Minispiel einbinden:** Eintrag in `GameState.TASKS` und `TASK_ORDER`, Raum in `hub.gd → ROOMS`, Pfad in `tests/smoke_test.gd`.

Die 5 Prototypen in `scenes/minigames/` sind **spielbar, aber hässlich**. Sie sind Startpunkte: Grafiken austauschen, Balancing anpassen, Sound und Juice ergänzen.

## Git-Regeln (wichtig bei 6 Leuten!)

1. **Eine Szene gehört einer Person.** Niemand bearbeitet die `.tscn`/`.gd` einer anderen Person ohne Absprache.
   `project.godot`, `game_state.gd` und `hub.gd` gehören **Rolle 1**.
2. **Branch pro Aufgabe:** `git switch -c minigame/leak-sound`, dann ein Pull Request auf `main`, den eine zweite Person kurz anschaut.
3. **Klein und oft committen**, und **vor dem Arbeiten immer `git pull`**.
4. Der Ordner `.godot/` wird **nie** committet (steht schon in `.gitignore`).
5. Godot-Szenen per Text-Merge zu reparieren ist mühsam. Bei einem Konflikt in einer `.tscn` lieber die eigene Version neu aufbauen.
6. Vor jedem PR den Test laufen lassen:
   ```
   godot --headless --import
   godot --headless --script res://tests/smoke_test.gd
   ```
   Die GitHub Action in `.github/workflows/test.yml` macht das bei jedem Push automatisch.

## Web-Export (für itch.io / QR-Code)

1. Godot → *Editor → Exportvorlagen verwalten* → Vorlagen für 4.5 herunterladen.
2. *Projekt → Exportieren → Hinzufügen → Web*. **„Thread Support“ AUS lassen**, dann läuft es auf jedem Hosting ohne Spezial-Header.
3. Exportieren nach `build/web/index.html` und den Ordner als ZIP auf **itch.io** hochladen (Projektart *HTML*, *„This file will be played in the browser“*).
4. Auf echten Handys im **Querformat** testen: iPhone Safari und Android Chrome.

## Rollen

| # | Rolle | Besitzt |
|---|-------|---------|
| 1 | Lead / Hub & Ablauf | `project.godot`, `autoload/`, `core/`, `scenes/hub/`, Builds, Git-Reviews |
| 2 | Minispiel Ausweichmanöver (+ Funk) | `scenes/minigames/dodge/`, `comms/` |
| 3 | Minispiel Leck | `scenes/minigames/leak/` |
| 4 | Minispiel Abwehrlaser (Kessler-Twist) | `scenes/minigames/laser/` |
| 5 | Minispiel Trümmer einfangen (Netze) | `scenes/minigames/capture/` |
| 6 | Story, Fakten, Grafik & Sound | `scenes/intro/`, `scenes/ending/`, `data/`, `assets/` |

Wer kein GDScript kann, übernimmt Rolle 6 oder Balancing und Playtests. Dann reichen auch 4 Minispiele.

Freie Assets (CC0): <https://kenney.nl/assets> (Space Kit, UI, Sounds), <https://freesound.org> (Lizenz prüfen!).
