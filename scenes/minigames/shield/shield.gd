extends Minigame
## SCHUTZSCHILD – Kleinstteile fliegen von allen Seiten auf die Station zu.
## Vier Schutzplatten um die Station ziehen, um die Treffer abzufangen.
## Eine Platte hält nur 3 Treffer aus. Das Radar zeigt Teile erst, wenn der Strahl sie erfasst.
## Echter Hintergrund: Die ISS hat "Whipple-Schilde" gegen Teile unter 1 cm.

const C := Vector2(640, 380)
const RADAR_R := 290.0
const PLATE_R := 92.0
const PLATE_ARC := deg_to_rad(46.0)
const PLATE_HP := 3
const MAX_HITS := 5
const SPEED := 70.0

var plates: Array[Dictionary] = []   # {a, hp}
var parts: Array[Dictionary] = []    # {a, r, seen}
var hits := 0
var sweep := 0.0
var spawn_t := 0.8
var flashes: Array[Dictionary] = []
var _drag := -1


func _init() -> void:
	title = "Schutzschild"
	instructions = UI.ctrl("Platte antippen und im Kreis dorthin ziehen, wo Teile kommen",
		"Platte anklicken und im Kreis dorthin ziehen, wo Teile kommen")
	time_limit = 22.0


func start() -> void:
	for i in 4:
		plates.append({"a": i * TAU / 4.0 + PI / 4.0, "hp": PLATE_HP})


func tick(delta: float) -> void:
	sweep = wrapf(sweep + delta * 2.6, 0.0, TAU)
	spawn_t -= delta
	if spawn_t <= 0.0:
		spawn_t = lerpf(1.1, 0.35, difficulty())
		var n := 1 if difficulty() < 0.5 else randi_range(1, 2)
		for k in n:
			parts.append({"a": randf() * TAU, "r": RADAR_R + 10.0, "seen": 0.0})
	for p in parts:
		p.r -= SPEED * (1.0 + difficulty() * 0.6) * delta
		var da: float = absf(angle_difference(p.a, sweep))
		if da < 0.25:
			p.seen = 1.6
		p.seen = maxf(p.seen - delta, 0.0)
	# Treffer prüfen
	for i in range(parts.size() - 1, -1, -1):
		var p: Dictionary = parts[i]
		if p.r <= PLATE_R + 4.0:
			var blocked := false
			for pl in plates:
				if pl.hp > 0 and absf(angle_difference(p.a, pl.a)) < PLATE_ARC / 2.0:
					pl.hp -= 1
					blocked = true
					flashes.append({"pos": C + Vector2.from_angle(p.a) * PLATE_R, "t": 0.3, "col": Pal.ACCENT})
					break
			if not blocked:
				hits += 1
				flashes.append({"pos": C + Vector2.from_angle(p.a) * 40.0, "t": 0.4, "col": Pal.ALERT})
			parts.remove_at(i)
	for f in flashes:
		f.t -= delta
	flashes = flashes.filter(func(f): return f.t > 0.0)
	if _drag >= 0:
		plates[_drag].a = (get_global_mouse_position() - C).angle()
	if hits > MAX_HITS:
		finish(false, "HÜLLE DURCHLÖCHERT")


func on_timeout() -> void:
	finish(true, "STATION GESCHÜTZT")


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
		return
	if not event.pressed:
		_drag = -1
		return
	var m := get_global_mouse_position()
	var best := -1
	var best_d := 80.0
	for i in plates.size():
		if plates[i].hp <= 0:
			continue
		var d := m.distance_to(C + Vector2.from_angle(plates[i].a) * PLATE_R)
		if d < best_d:
			best_d = d
			best = i
	_drag = best


func _draw() -> void:
	# Radar
	draw_circle(C, RADAR_R, Color("06281c"))
	for k in 3:
		draw_arc(C, RADAR_R * (k + 1) / 3.0, 0, TAU, 64, Color(Pal.OK, 0.18), 2.0)
	draw_line(C - Vector2(RADAR_R, 0), C + Vector2(RADAR_R, 0), Color(Pal.OK, 0.12), 1.0)
	draw_line(C - Vector2(0, RADAR_R), C + Vector2(0, RADAR_R), Color(Pal.OK, 0.12), 1.0)
	for k in 12:
		var a := sweep - k * 0.05
		draw_line(C, C + Vector2.from_angle(a) * RADAR_R, Color(Pal.OK, 0.35 - k * 0.028), 3.0)
	# Teile (nur sichtbar, kurz nachdem der Strahl drüber war)
	for p in parts:
		if p.seen > 0.0:
			draw_circle(C + Vector2.from_angle(p.a) * p.r, 6, Color(Pal.WARN, clampf(p.seen, 0.0, 1.0)))
	# Station
	draw_rect(Rect2(C - Vector2(34, 10), Vector2(68, 20)), Pal.HULL)
	draw_rect(Rect2(C - Vector2(60, 4), Vector2(120, 8)), Pal.LINE)
	draw_rect(Rect2(C - Vector2(66, 18), Vector2(14, 36)), Color("c79a3a"))
	draw_rect(Rect2(C + Vector2(52, -18), Vector2(14, 36)), Color("c79a3a"))
	# Platten
	for i in plates.size():
		var pl: Dictionary = plates[i]
		if pl.hp <= 0:
			continue
		var col: Color = Pal.ACCENT.lerp(Pal.ALERT, 1.0 - float(pl.hp) / PLATE_HP)
		draw_arc(C, PLATE_R, pl.a - PLATE_ARC / 2, pl.a + PLATE_ARC / 2, 12, col, 14.0 if i != _drag else 18.0)
	for f in flashes:
		draw_circle(f.pos, 26.0 * (1.0 - f.t), Color(f.col, f.t * 2.0))
	# Anzeige
	draw_text(Vector2(40, 110), "Treffer auf der Hülle: %d / %d" % [hits, MAX_HITS], 24, Pal.ALERT if hits >= 3 else Pal.TEXT)
	var alive := plates.filter(func(p): return p.hp > 0).size()
	draw_text(Vector2(40, 145), "Platten: %d / 4" % alive, 22, Pal.DIM)
