extends Minigame
## DATEN-KABEL VERBINDEN – Bahndaten mit anderen Ländern teilen (Among-Us-Style).
## Jedes Kabel zum Land mit derselben Farbe ziehen. 3 Runden mit 4, 5, 6 Kabeln.
## Falsche Verbindung kostet 2 Sekunden.
## Echter Hintergrund: Ausweichen klappt nur, wenn Betreiber ihre Bahndaten teilen.

const COUNTRIES := ["Österreich", "Brasilien", "Kenia", "Indien", "Japan", "Kanada"]
const COLORS := [Color("ff5a5a"), Color("ffd24d"), Color("4de07a"), Color("5ab4ff"), Color("c77dff"), Color("ff9a3d")]
const ROUNDS := [4, 5, 6]
const LEFT_X := 260.0
const RIGHT_X := 1020.0

var round_i := 0
var left: Array[int] = []     # Farbindex je Stecker links
var right: Array[int] = []    # Farbindex je Antenne rechts
var links: Dictionary = {}    # links-Index → rechts-Index
var _drag := -1
var _wrong_t := 0.0


func _init() -> void:
	title = "Daten teilen"
	instructions = UI.ctrl("Kabel von links zur Antenne mit derselben Farbe ziehen",
		"Kabel von links zur Antenne mit derselben Farbe ziehen")
	time_limit = 30.0


func start() -> void:
	_new_round()


func _new_round() -> void:
	var n: int = ROUNDS[round_i]
	left.clear()
	right.clear()
	links.clear()
	for i in n:
		left.append(i)
		right.append(i)
	left.shuffle()
	right.shuffle()


func _y(i: int, n: int) -> float:
	var top := 150.0
	var bottom := 600.0
	return top + (bottom - top) * (i + 0.5) / n


func tick(delta: float) -> void:
	_wrong_t = maxf(_wrong_t - delta, 0.0)


func on_timeout() -> void:
	finish(false, "DATEN NICHT ÜBERTRAGEN")


func _unhandled_input(event: InputEvent) -> void:
	if done or not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
		return
	var m := get_global_mouse_position()
	var n := left.size()
	if event.pressed:
		for i in n:
			if not links.has(i) and m.distance_to(Vector2(LEFT_X, _y(i, n))) < 45:
				_drag = i
				return
	elif _drag >= 0:
		for j in n:
			if m.distance_to(Vector2(RIGHT_X, _y(j, n))) < 55 and not links.values().has(j):
				if right[j] == left[_drag]:
					links[_drag] = j
				else:
					time_left = maxf(time_left - 2.0, 0.0)
					_wrong_t = 0.5
				break
		_drag = -1
		if links.size() == n:
			round_i += 1
			if round_i >= ROUNDS.size():
				finish(true, "ALLE LÄNDER VERBUNDEN")
			else:
				_new_round()


func _draw() -> void:
	draw_stars()
	var n := left.size()
	draw_text(Vector2(LEFT_X - 110, 125), "Unsere Station", 22, Pal.DIM)
	draw_text(Vector2(RIGHT_X - 30, 125), "Bodenstationen", 22, Pal.DIM)
	draw_text(Vector2(560, 125), "Runde %d / %d" % [round_i + 1, ROUNDS.size()], 22, Pal.TEXT)
	# Verbundene Kabel
	for i in links:
		var a := Vector2(LEFT_X, _y(i, n))
		var b := Vector2(RIGHT_X, _y(links[i], n))
		_cable(a, b, COLORS[left[i]])
	if _drag >= 0:
		_cable(Vector2(LEFT_X, _y(_drag, n)), get_global_mouse_position(), COLORS[left[_drag]])
	# Stecker und Antennen
	for i in n:
		var p := Vector2(LEFT_X, _y(i, n))
		draw_rect(Rect2(p - Vector2(70, 18), Vector2(60, 36)), Pal.PANEL)
		draw_circle(p, 20, COLORS[left[i]])
		draw_circle(p, 8, Pal.BG)
	for j in n:
		var p := Vector2(RIGHT_X, _y(j, n))
		var col: Color = COLORS[right[j]]
		draw_circle(p, 20, col)
		draw_line(p + Vector2(20, 0), p + Vector2(52, -22), col, 4.0)
		draw_arc(p + Vector2(52, -22), 14, -PI * 0.9, -PI * 0.1, 10, col, 3.0)
		draw_text(p + Vector2(70, 8), COUNTRIES[right[j]], 22, col)
	if _wrong_t > 0.0:
		draw_rect(Rect2(Vector2.ZERO, VIEW), Color(Pal.ALERT, _wrong_t * 0.3))
		draw_text(Vector2(520, 660), "Falsches Land! −2 s", 26, Pal.ALERT)


func _cable(a: Vector2, b: Vector2, col: Color) -> void:
	var pts := PackedVector2Array()
	for k in 21:
		var t := k / 20.0
		var p := a.lerp(b, t)
		p.y += sin(t * PI) * 30.0
		pts.append(p)
	draw_polyline(pts, col.darkened(0.4), 12.0)
	draw_polyline(pts, col, 7.0)
