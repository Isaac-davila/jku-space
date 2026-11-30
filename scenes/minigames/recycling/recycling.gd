extends Minigame
## WELTRAUM-RECYCLING – geborgene Objekte richtig zuordnen.
##   links  = Wiederverwenden (intakte Bauteile)
##   unten  = Rohstofflager   (Kleinschrott, z. B. Aluminium – wird eingeschmolzen)
##   rechts = Friedhofsorbit  (große tote Satelliten/Raketenstufen – Rückholung zu teuer)
## Ziel: 15 richtige in 30 Sekunden. Falsch = −3 Sekunden. Es wird immer schneller.

const GOAL := 15
const ENTRY := Vector2(1340, 300)
const CENTER := Vector2(640, 300)
const TARGETS := {
	"reuse": Rect2(30, 170, 230, 260),
	"raw": Rect2(450, 520, 380, 120),
	"grave": Rect2(1020, 120, 230, 220),
}
const ITEMS := [
	["panel", "reuse", "Solarpanel (intakt)"],
	["sat_wing", "reuse", "Solarflügel (intakt)"],
	["antenna", "reuse", "Antenne (intakt)"],
	["sat_dish", "reuse", "Parabolspiegel"],
	["tank", "reuse", "Treibstofftank"],
	["shard", "raw", "Alu-Splitter"],
	["strut", "raw", "verbogene Strebe"],
	["shell", "raw", "Hüllenstück"],
	["panel_half", "raw", "zerbrochenes Panel"],
	["nozzle", "raw", "kaputte Düse"],
	["sat", "grave", "toter Satellit"],
	["stage", "grave", "alte Raketenstufe"],
	["vanguard", "grave", "Satellit (1958)"],
]

var current: Dictionary = {}
var correct := 0
var _drag := false
var _feedback := ""
var _feedback_t := 0.0
var _feedback_ok := true


func _init() -> void:
	title = "Weltraum-Recycling"
	instructions = UI.ctrl("Objekt auf das richtige Ziel ziehen: Wiederverwenden · Rohstofflager · Friedhofsorbit",
		"Objekt auf das richtige Ziel ziehen: Wiederverwenden · Rohstofflager · Friedhofsorbit")
	time_limit = 30.0


func start() -> void:
	_next()


func _next() -> void:
	var it: Array = ITEMS.pick_random()
	var lvl: int = Debris.LEVEL[it[0]]
	var sc := 1.4 if lvl == 0 else (4.0 if lvl == 2 else 2.6)
	var d := Debris.make(it[0], ENTRY, Vector2.ZERO, sc)
	current = {"d": d, "cat": it[1], "name": it[2]}


func tick(delta: float) -> void:
	_feedback_t = maxf(_feedback_t - delta, 0.0)
	if current.is_empty():
		return
	var d: Dictionary = current.d
	d.rot += d.spin * delta * 0.4
	if _drag:
		d.pos = get_global_mouse_position()
	else:
		var speed := lerpf(220.0, 520.0, float(correct) / GOAL)
		d.pos = d.pos.move_toward(CENTER, speed * delta)


func _drop() -> void:
	var p: Vector2 = current.d.pos
	for key in TARGETS:
		if TARGETS[key].grow(30).has_point(p):
			if key == current.cat:
				correct += 1
				_show("Richtig! +1", true)
				if correct >= GOAL:
					finish(true, "ALLES SORTIERT")
					return
			else:
				time_left = maxf(time_left - 3.0, 0.0)
				_show("Falsch! −3 s", false)
			_next()
			return
	# nirgends abgelegt → zurück in die Mitte


func _show(t: String, ok: bool) -> void:
	_feedback = t
	_feedback_ok = ok
	_feedback_t = 0.8


func on_timeout() -> void:
	finish(correct >= GOAL, "ZEIT ABGELAUFEN – %d / %d" % [correct, GOAL])


func _unhandled_input(event: InputEvent) -> void:
	if done or current.is_empty():
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_drag = get_global_mouse_position().distance_to(current.d.pos) < 90.0
		elif _drag:
			_drag = false
			_drop()


func _draw() -> void:
	draw_stars()
	# Bergungsschlepper in der Mitte
	draw_rect(Rect2(CENTER + Vector2(-70, 60), Vector2(140, 50)), Pal.PANEL)
	draw_rect(Rect2(CENTER + Vector2(-70, 60), Vector2(140, 50)), Pal.HULL, false, 2.0)
	draw_line(CENTER + Vector2(-40, 60), CENTER + Vector2(-60, 20), Pal.HULL, 4.0)
	draw_line(CENTER + Vector2(40, 60), CENTER + Vector2(60, 20), Pal.HULL, 4.0)
	# Ziele
	_target("reuse", "WIEDERVERWENDEN", "Andockbucht", Pal.OK)
	_target("raw", "ROHSTOFFLAGER", "Frachtraum – wird eingeschmolzen", Pal.WARN)
	_target("grave", "FRIEDHOFSORBIT", "↑ höhere Bahn", Pal.ACCENT)
	# Objekt
	if not current.is_empty():
		Debris.draw(self, current.d)
		var p: Vector2 = current.d.pos
		draw_string(ThemeDB.fallback_font, p + Vector2(-120, 80), current.name, HORIZONTAL_ALIGNMENT_CENTER, 240, 22, Pal.TEXT)
	# Punkte
	draw_text(Vector2(500, 110), "Richtig: %d / %d" % [correct, GOAL], 26, Pal.TEXT)
	if _feedback_t > 0.0:
		draw_text(Vector2(560, 470), _feedback, 28, Pal.OK if _feedback_ok else Pal.ALERT)


func _target(key: String, name: String, sub: String, col: Color) -> void:
	var r: Rect2 = TARGETS[key]
	var hot := _drag and r.grow(30).has_point(get_global_mouse_position())
	draw_rect(r, Color(col, 0.22 if hot else 0.1))
	draw_rect(r, col, false, 3.0)
	draw_string(ThemeDB.fallback_font, r.position + Vector2(0, 36), name, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 22, col)
	draw_string(ThemeDB.fallback_font, r.position + Vector2(0, 64), sub, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 16, Pal.DIM)
