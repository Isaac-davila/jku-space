extends Minigame
## MODUL-SATELLIT – kaputte Module austauschen statt den ganzen Satelliten wegzuwerfen.
## Jeder Satellit hat 4 Steckplätze mit Formen (Kreis, Quadrat, Dreieck, Sechseck).
## Kaputte Module (rot) in den Müll ziehen, dann das passende Ersatzmodul einsetzen.
## Es liegen auch falsche Formen in der Ersatzteil-Kiste. 3 Satelliten reparieren.

const SHAPES := ["circle", "square", "triangle", "hex"]
const SAT_C := Vector2(640, 300)
const SLOT_OFF := [Vector2(-150, -70), Vector2(150, -70), Vector2(-150, 80), Vector2(150, 80)]
const BIN := Rect2(1060, 440, 180, 150)
const TRAY_Y := 520.0
const GOAL := 3

var slots: Array[Dictionary] = []    # {shape, state: ok|broken|empty}
var spares: Array[Dictionary] = []   # {shape, pos}
var fixed := 0
var _drag: Dictionary = {}           # {from: "slot"/"spare", idx, shape, pos}
var _msg := ""
var _msg_t := 0.0


func _init() -> void:
	title = "Modul-Satellit"
	instructions = UI.ctrl("Rote Module in den Müll ziehen – dann das passende Ersatzmodul einsetzen",
		"Rote Module in den Müll ziehen – dann das passende Ersatzmodul einsetzen")
	time_limit = 40.0


func start() -> void:
	_new_sat()


func _new_sat() -> void:
	slots.clear()
	var shapes := SHAPES.duplicate()
	shapes.shuffle()
	for s in shapes:
		slots.append({"shape": s, "state": "ok"})
	var broken := [0, 1, 2, 3]
	broken.shuffle()
	var n_broken := 2 if fixed < 2 else 3
	for i in n_broken:
		slots[broken[i]].state = "broken"
	# Ersatzteile: die benötigten + falsche Formen, gemischt
	spares.clear()
	var need: Array = []
	for s in slots:
		if s.state == "broken":
			need.append(s.shape)
	var pool: Array = need.duplicate()
	while pool.size() < 5:
		pool.append(SHAPES.pick_random())
	pool.shuffle()
	for i in pool.size():
		spares.append({"shape": pool[i], "pos": Vector2(140 + i * 160, TRAY_Y + 60)})


func tick(delta: float) -> void:
	_msg_t = maxf(_msg_t - delta, 0.0)
	if not _drag.is_empty():
		_drag.pos = get_global_mouse_position()


func on_timeout() -> void:
	finish(false, "ZEIT UM – %d / %d REPARIERT" % [fixed, GOAL])


func _say(t: String) -> void:
	_msg = t
	_msg_t = 1.0


func _unhandled_input(event: InputEvent) -> void:
	if done or not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
		return
	var m := get_global_mouse_position()
	if event.pressed:
		for i in slots.size():
			if slots[i].state == "broken" and m.distance_to(SAT_C + SLOT_OFF[i]) < 55:
				_drag = {"from": "slot", "idx": i, "shape": slots[i].shape, "pos": m}
				return
		for i in spares.size():
			if m.distance_to(spares[i].pos) < 55:
				_drag = {"from": "spare", "idx": i, "shape": spares[i].shape, "pos": m}
				return
	elif not _drag.is_empty():
		_release(m)
		_drag = {}


func _release(m: Vector2) -> void:
	if _drag.from == "slot":
		if BIN.grow(30).has_point(m):
			slots[_drag.idx].state = "empty"
		return
	# Ersatzteil in einen leeren Steckplatz?
	for i in slots.size():
		if m.distance_to(SAT_C + SLOT_OFF[i]) < 70:
			if slots[i].state == "broken":
				_say("Erst das kaputte Modul ausbauen!")
			elif slots[i].state == "empty":
				if slots[i].shape == _drag.shape:
					slots[i].state = "ok"
					spares.remove_at(_drag.idx)
					_check_done()
				else:
					_say("Passt nicht – andere Form!")
					time_left = maxf(time_left - 2.0, 0.0)
			return


func _check_done() -> void:
	for s in slots:
		if s.state != "ok":
			return
	fixed += 1
	if fixed >= GOAL:
		finish(true, "ALLE SATELLITEN REPARIERT")
	else:
		_say("Satellit läuft wieder!")
		_new_sat()


func _draw() -> void:
	draw_stars()
	# Satellit
	draw_rect(Rect2(SAT_C - Vector2(420, 20), Vector2(160, 40)), Color("2f5fb3"))
	draw_rect(Rect2(SAT_C + Vector2(260, -20), Vector2(160, 40)), Color("2f5fb3"))
	draw_rect(Rect2(SAT_C - Vector2(240, 140), Vector2(480, 290)), Pal.PANEL)
	draw_rect(Rect2(SAT_C - Vector2(240, 140), Vector2(480, 290)), Pal.HULL, false, 3.0)
	for i in slots.size():
		var p: Vector2 = SAT_C + SLOT_OFF[i]
		draw_rect(Rect2(p - Vector2(55, 55), Vector2(110, 110)), Pal.BG)
		_shape(p, slots[i].shape, 40.0, Color(Pal.DIM, 0.35), false)   # Umriss = was hier hinein passt
		match slots[i].state:
			"ok":
				_shape(p, slots[i].shape, 36.0, Pal.OK, true)
			"broken":
				var blink := 0.6 + 0.4 * sin(elapsed * 10.0)
				_shape(p, slots[i].shape, 36.0, Color(Pal.ALERT, blink), true)
	# Ersatzteile
	draw_rect(Rect2(60, TRAY_Y, 820, 130), Color(Pal.PANEL, 0.8))
	draw_text(Vector2(70, TRAY_Y - 10), "Ersatzteile", 20, Pal.DIM)
	for i in spares.size():
		if not _drag.is_empty() and _drag.from == "spare" and _drag.idx == i:
			continue
		_shape(spares[i].pos, spares[i].shape, 36.0, Pal.ACCENT, true)
	# Müll
	draw_rect(BIN, Color(Pal.ALERT, 0.12))
	draw_rect(BIN, Pal.ALERT, false, 3.0)
	draw_string(ThemeDB.fallback_font, BIN.position + Vector2(0, 85), "MÜLL", HORIZONTAL_ALIGNMENT_CENTER, BIN.size.x, 26, Pal.ALERT)
	# Gezogenes Teil
	if not _drag.is_empty():
		var col := Pal.ALERT if _drag.from == "slot" else Pal.ACCENT
		_shape(_drag.pos, _drag.shape, 36.0, col, true)
	draw_text(Vector2(40, 110), "Repariert: %d / %d" % [fixed, GOAL], 24, Pal.TEXT)
	if _msg_t > 0.0:
		draw_text(Vector2(480, 480), _msg, 26, Color(Pal.WARN, clampf(_msg_t * 2.0, 0.0, 1.0)))


func _shape(p: Vector2, shape: String, r: float, col: Color, filled: bool) -> void:
	var pts := PackedVector2Array()
	match shape:
		"circle":
			if filled:
				draw_circle(p, r, col)
			else:
				draw_arc(p, r, 0, TAU, 32, col, 3.0)
			return
		"square":
			for a in [-0.75, -0.25, 0.25, 0.75]:
				pts.append(p + Vector2.from_angle(a * PI - PI / 2) * r * 1.2)
		"triangle":
			for k in 3:
				pts.append(p + Vector2.from_angle(-PI / 2 + k * TAU / 3) * r * 1.15)
		"hex":
			for k in 6:
				pts.append(p + Vector2.from_angle(k * TAU / 6) * r * 1.05)
	if filled:
		draw_colored_polygon(pts, col)
	else:
		pts.append(pts[0])
		draw_polyline(pts, col, 3.0)
