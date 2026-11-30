extends Minigame
## SATELLIT BETANKEN – einen alten Satelliten auftanken, damit er länger arbeitet
## statt zu Schrott zu werden. TANKEN gedrückt halten, im grünen Bereich loslassen.
## Die Pumpe läuft nicht gleichmäßig (Druck schwankt) und jeder Satellit hat einen
## anderen Zielbereich. Überfüllt = Treibstoff verschwendet, Tank wird abgelassen (−3 s).
## Echter Hintergrund: Erste Servicemissionen (z. B. MEV-1, 2020) verlängern Satelliten-Leben.

const TANK := Rect2(520, 140, 240, 400)
const BTN := Rect2(880, 420, 300, 110)
const GOAL := 3

var level := 0.0
var zone := Vector2(0.6, 0.72)
var filled := 0
var pumping := false
var _btn_down := false
var _msg := ""
var _msg_t := 0.0
var _msg_ok := true
var _drain := 0.0


func _init() -> void:
	title = "Satellit betanken"
	instructions = UI.ctrl("TANKEN gedrückt halten – im grünen Bereich loslassen",
		"TANKEN (oder Leertaste) gedrückt halten – im grünen Bereich loslassen")
	time_limit = 30.0


func start() -> void:
	_new_tank()


func _new_tank() -> void:
	level = 0.0
	var w := 0.12 - filled * 0.025     # wird jedes Mal enger
	var c := randf_range(0.45, 0.85)
	zone = Vector2(c - w / 2.0, c + w / 2.0)


func tick(delta: float) -> void:
	_msg_t = maxf(_msg_t - delta, 0.0)
	if _drain > 0.0:
		_drain -= delta
		level = maxf(level - delta * 1.2, 0.0)
		return
	var holding := _btn_down or Input.is_action_pressed("interact")
	if holding:
		pumping = true
		# Druck schwankt → mal schnell, mal langsam
		var speed := 0.22 + 0.16 * sin(elapsed * 5.5) + 0.08 * sin(elapsed * 13.0)
		level += maxf(speed, 0.04) * delta
		if level > 1.0:
			_overfill()
	elif pumping:
		pumping = false
		_judge()


func _judge() -> void:
	if level >= zone.x and level <= zone.y:
		filled += 1
		_say("Perfekt getankt!", true)
		if filled >= GOAL:
			finish(true, "ALLE SATELLITEN BETANKT")
		else:
			_new_tank()
	elif level > zone.y:
		_overfill()
	else:
		_say("Noch zu wenig – weiter tanken", false)


func _overfill() -> void:
	pumping = false
	_btn_down = false
	_say("Überfüllt! Treibstoff verschwendet (−3 s)", false)
	time_left = maxf(time_left - 3.0, 0.0)
	_drain = 0.8


func _say(t: String, ok: bool) -> void:
	_msg = t
	_msg_ok = ok
	_msg_t = 1.2


func on_timeout() -> void:
	finish(false, "ZEIT UM – %d / %d BETANKT" % [filled, GOAL])


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_btn_down = BTN.grow(10).has_point(get_global_mouse_position())
		else:
			_btn_down = false


func _draw() -> void:
	draw_stars()
	# Satellit links mit Schlauch
	var sp := Vector2(240, 330)
	draw_rect(Rect2(sp - Vector2(60, 50), Vector2(120, 100)), Pal.HULL)
	draw_rect(Rect2(sp - Vector2(200, 25), Vector2(130, 50)), Color("2f5fb3"))
	draw_rect(Rect2(sp + Vector2(70, -25), Vector2(10, 50)), Pal.LINE)
	draw_line(sp + Vector2(80, 0), TANK.position + Vector2(0, TANK.size.y - 40), Color(Pal.WARN, 0.8), 6.0)
	# Tank
	draw_rect(TANK, Pal.PANEL)
	var h := TANK.size.y * clampf(level, 0.0, 1.0)
	var col := Pal.ACCENT
	if level > zone.y:
		col = Pal.ALERT
	elif level >= zone.x:
		col = Pal.OK
	draw_rect(Rect2(TANK.position.x, TANK.end.y - h, TANK.size.x, h), col)
	var zy1 := TANK.end.y - zone.y * TANK.size.y
	var zy0 := TANK.end.y - zone.x * TANK.size.y
	draw_rect(Rect2(TANK.position.x - 20, zy1, TANK.size.x + 40, zy0 - zy1), Color(Pal.OK, 0.2))
	draw_rect(Rect2(TANK.position.x - 20, zy1, TANK.size.x + 40, zy0 - zy1), Pal.OK, false, 3.0)
	draw_rect(TANK, Pal.HULL, false, 3.0)
	draw_text(TANK.position + Vector2(40, -14), "Tank %d %%" % int(level * 100), 22, Pal.TEXT)
	# Knopf
	var holding := _btn_down or Input.is_action_pressed("interact")
	draw_rect(BTN, Pal.WARN if holding else Pal.PANEL)
	draw_rect(BTN, Pal.HULL, false, 3.0)
	draw_string(ThemeDB.fallback_font, BTN.position + Vector2(0, 68), "TANKEN", HORIZONTAL_ALIGNMENT_CENTER, BTN.size.x, 34, Pal.TEXT)
	draw_text(Vector2(40, 110), "Betankt: %d / %d" % [filled, GOAL], 24, Pal.TEXT)
	if _msg_t > 0.0:
		draw_text(Vector2(820, 380), _msg, 24, Pal.OK if _msg_ok else Pal.ALERT)
