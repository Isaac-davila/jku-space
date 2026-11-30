extends Minigame
## ORBIT-VERKEHRSLEITSTELLE – 6 neue Satelliten auf Umlaufbahnen verteilen.
## Jede Bahn hat nur begrenzt Platz. Bahnen voller Schrott (rot) sind gefährlich.
## Rote oder volle Bahn = Warnung. Mehr als 2 Warnungen = verloren.
## Die Satelliten gehören verschiedenen Ländern – Platz im Orbit ist für alle da.

const C := Vector2(520, 380)
const RINGS := [
	{"name": "550 km", "r": 130.0, "cap": 5, "used": 2, "debris": 7},
	{"name": "800 km", "r": 200.0, "cap": 4, "used": 1, "debris": 1},
	{"name": "1200 km", "r": 270.0, "cap": 4, "used": 1, "debris": 2},
]
const DANGER := 5         # ab so viel Schrott ist eine Bahn rot
const MAX_WARN := 2
const QUEUE_X := 1080.0
const COUNTRIES := ["Österreich", "Nigeria", "Peru", "Vietnam", "Norwegen", "Ägypten"]

var rings: Array[Dictionary] = []
var queue: Array[String] = []
var warnings := 0
var _drag := -1
var _hover_ring := -1
var _msg := ""
var _msg_t := 0.0
var _phase := 0.0


func _init() -> void:
	title = "Orbit-Verkehrsleitstelle"
	instructions = UI.ctrl("Satellit von rechts auf eine Bahn ziehen – grün = frei, rot = gefährlich",
		"Satellit von rechts auf eine Bahn ziehen – grün = frei, rot = gefährlich")
	time_limit = 35.0


func start() -> void:
	for r in RINGS:
		rings.append(r.duplicate())
	queue.assign(COUNTRIES.duplicate())
	queue.shuffle()


func ring_state(i: int) -> String:
	var r: Dictionary = rings[i]
	if r.used >= r.cap:
		return "full"
	if r.debris >= DANGER:
		return "danger"
	return "free"


func tick(delta: float) -> void:
	_phase += delta
	_msg_t = maxf(_msg_t - delta, 0.0)
	# Nach der Hälfte wandert eine Trümmerwolke auf die 1200-km-Bahn
	if elapsed > time_limit * 0.4 and rings[2].debris < DANGER and not rings[2].get("hit", false):
		rings[2].debris = DANGER + 1
		rings[2].hit = true
		rings[0].debris = 3   # … und die unterste Bahn wird durch Abbremsen der Teile frei
		_say("Trümmerwolke! 1200 km ist jetzt gefährlich – 550 km wieder frei", false)
	_hover_ring = -1
	if _drag >= 0:
		var d := get_global_mouse_position().distance_to(C)
		for i in rings.size():
			if absf(d - rings[i].r) < 30.0:
				_hover_ring = i


func _say(t: String, _ok: bool) -> void:
	_msg = t
	_msg_t = 2.5


func on_timeout() -> void:
	finish(false, "ZEIT UM – %d SATELLITEN WARTEN NOCH" % queue.size())


func _unhandled_input(event: InputEvent) -> void:
	if done or not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
		return
	var m := get_global_mouse_position()
	if event.pressed:
		for i in queue.size():
			if m.distance_to(_queue_pos(i)) < 40:
				_drag = i
				return
	elif _drag >= 0:
		if _hover_ring >= 0:
			_place(_drag, _hover_ring)
		_drag = -1


func _place(qi: int, ri: int) -> void:
	var st := ring_state(ri)
	if st == "full":
		warnings += 1
		_say("Bahn voll! Warnung %d / %d" % [warnings, MAX_WARN], false)
	else:
		if st == "danger":
			warnings += 1
			_say("Gefährliche Bahn! Warnung %d / %d" % [warnings, MAX_WARN], false)
		rings[ri].used += 1
		queue.remove_at(qi)
	if warnings > MAX_WARN:
		finish(false, "ZU VIELE WARNUNGEN")
	elif queue.is_empty():
		finish(true, "ALLE SATELLITEN SICHER IM ORBIT")


func _queue_pos(i: int) -> Vector2:
	return Vector2(QUEUE_X, 150 + i * 80)


func _draw() -> void:
	draw_stars()
	# Erde
	draw_circle(C, 70, Color("1d4f8c"))
	draw_circle(C + Vector2(-20, -15), 28, Color("3e7d4a"))
	draw_circle(C + Vector2(25, 20), 20, Color("3e7d4a"))
	# Bahnen
	for i in rings.size():
		var r: Dictionary = rings[i]
		var st := ring_state(i)
		var col := Pal.OK if st == "free" else (Pal.ALERT if st == "danger" else Pal.DIM)
		var w := 6.0 if i != _hover_ring else 12.0
		draw_arc(C, r.r, 0, TAU, 96, Color(col, 0.75), w)
		# Satelliten und Schrott auf der Bahn
		for k in r.used:
			var a: float = _phase * (0.5 - i * 0.12) + k * TAU / r.cap
			var p: Vector2 = C + Vector2.from_angle(a) * r.r
			draw_rect(Rect2(p - Vector2(7, 5), Vector2(14, 10)), Pal.HULL)
		for k in r.debris:
			var a: float = -_phase * 0.3 + k * 2.4 + i
			draw_circle(C + Vector2.from_angle(a) * (r.r + sin(k * 3.0) * 8.0), 4, Pal.DEBRIS)
		var lp: Vector2 = C + Vector2.from_angle(-0.35 - i * 0.32) * r.r + Vector2(10, 0)
		draw_text(lp, "%s  %d/%d" % [r.name, r.used, r.cap], 17, col)
	# Warteschlange
	draw_text(Vector2(QUEUE_X - 60, 115), "Neue Satelliten", 20, Pal.DIM)
	for i in queue.size():
		var p := _queue_pos(i)
		if i == _drag:
			p = get_global_mouse_position()
		draw_rect(Rect2(p - Vector2(16, 12), Vector2(32, 24)), Pal.HULL)
		draw_rect(Rect2(p - Vector2(40, 6), Vector2(22, 12)), Color("2f5fb3"))
		draw_rect(Rect2(p + Vector2(18, -6), Vector2(22, 12)), Color("2f5fb3"))
		draw_text(p + Vector2(50, 8), queue[i], 18, Pal.TEXT)
	draw_text(Vector2(40, 110), "Warnungen: %d / %d" % [warnings, MAX_WARN], 24, Pal.ALERT if warnings > 0 else Pal.TEXT)
	if _msg_t > 0.0:
		draw_text(Vector2(40, 640), _msg, 22, Pal.WARN)
