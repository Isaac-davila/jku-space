class_name Games
## Liste ALLER Minispiele (für das Menü "Minispiele" und die Tests).
## Neues Spiel: Ordner scenes/minigames/<id>/<id>.tscn anlegen und hier eintragen.
## Wo es in der Story vorkommt, steht in tools/story_from_docx.py (MINIGAMES / TEXT_GAMES).

const LIST := [
	{"id": "dodge", "name": "Ausweichmanöver"},
	{"id": "leak", "name": "Leck abdichten"},
	{"id": "capture", "name": "Netzwerfer"},
	{"id": "laser", "name": "Abwehrlaser"},
	{"id": "comms", "name": "Funkverbindung"},
	{"id": "shield", "name": "Schutzschild"},
	{"id": "reentry", "name": "Kontrollierter Absturz"},
	{"id": "cables", "name": "Daten teilen"},
	{"id": "recycling", "name": "Weltraum-Recycling"},
	{"id": "module", "name": "Modul-Satellit"},
	{"id": "power", "name": "Energie verteilen"},
	{"id": "refuel", "name": "Satellit betanken"},
	{"id": "traffic", "name": "Orbit-Verkehrsleitstelle"},
]


static func scene_path(id: String) -> String:
	return "res://scenes/minigames/%s/%s.tscn" % [id, id]
