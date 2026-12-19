class_name Games
## Die Minispiele im Spiel (Menü "Minispiele" und Story). Siehe auch ARCHIVE.
## Neues Spiel: Ordner scenes/minigames/<id>/<id>.tscn anlegen und hier eintragen.
## Wo es in der Story vorkommt, steht in tools/story_from_docx.py (MINIGAMES / TEXT_GAMES).

const LIST := [
	{"id": "dodge", "name": "Ausweichmanöver"},
	{"id": "leak", "name": "Leck abdichten"},
	{"id": "laser", "name": "Trümmer zerkleinern"},
	{"id": "reentry", "name": "Kontrollierter Absturz"},
	{"id": "comms", "name": "Funkverbindung"},
]

## Aussortiert (Feedback 12. Dezember, max. 5 Minispiele). Code bleibt zum Nachschauen im Projekt.
const ARCHIVE := [
	{"id": "capture", "name": "Netzwerfer"},
	{"id": "shield", "name": "Schutzschild"},
	{"id": "cables", "name": "Daten teilen"},
	{"id": "recycling", "name": "Weltraum-Recycling"},
	{"id": "module", "name": "Modul-Satellit"},
	{"id": "power", "name": "Energie verteilen"},
	{"id": "refuel", "name": "Satellit betanken"},
	{"id": "traffic", "name": "Orbit-Verkehrsleitstelle"},
]


static func scene_path(id: String) -> String:
	return "res://scenes/minigames/%s/%s.tscn" % [id, id]
