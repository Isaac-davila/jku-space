extends Minigame
## ENERGIE VERTEILEN – zu wenig Energie für alle Dienste.
## Mit Reglern Energie verteilen. Die Gesamtenergie sinkt in 3 Stufen (Solarpanels fallen aus).
## Lebenswichtige Dienste (★) brauchen ihren Bedarf, sonst sinkt die Versorgung der Menschen.
## Wird zu viel verteilt, schaltet die Notabschaltung ALLES für einen Moment ab.
## Lernziel: Bei Knappheit verliert immer jemand.

const SERVICES := [
	{"name": "Notruf", "need": 25, "vital": true},
	{"name": "GPS", "need": 25, "vital": true},
	{"name": "Wetter", "need": 20, "vital": true},
	{"name": "Internet", "need": 30, "vital": false},
	{"name": "Fernsehen", "need": 20, "vital": false},
]
const STAGES := [110, 90, 70]   # verfügbare Energie je Stufe
const STAGE_TIME := 8.0
const COL_X := 220.0
const COL_W := 180.0
const BAR_TOP := 170.0
const BAR_H := 340.0

var power: Array[float] = [20.0, 20.0, 20.0, 20.0, 20.0]
var supply := 100.0      # Versorgung der Menschen in %
var overload_t := 0.0
var _drag := -1


func _init() -> void:
	title = "Energie verteilen"
	instructions = UI.ctrl("Regler hoch/runter ziehen – ★ Dienste zuerst. Nicht mehr verteilen, als da ist!",
		"Regler hoch/runter ziehen – ★ Dienste zuerst. Nicht mehr verteilen, als da ist!")
	time_limit = STAGE_TIME * STAGES.size()


func available() -> float:
	var stage := mini(int(elapsed / STAGE_TIME), STAGES.size() - 1)
	return STAGES[stage]


func used() -> float:
	var s := 0.0
	for p in power:
		s += p
	return s


func tick(delta: float) -> void:
	if _drag >= 0:
		var y := get_global_mouse_position().y
		power[_drag] = clampf((BAR_TOP + BAR_H - y) / BAR_H * 50.0, 0.0, 50.0)
		power[_drag] = roundf(power[_drag] / 5.0) * 5.0
	if overload_t > 0.0:
		overload_t -= delta
		supply -= 14.0 * delta
	elif used() > available():
		overload_t = 1.5     # Notabschaltung!
	else:
		var missing := 0.0
		for i in SERVICES.size():
			if SERVICES[i].vital:
				missing += maxf(SERVICES[i].need - power[i], 0.0)
		if missing > 0.0:
			supply -= missing * 0.35 * delta
		else:
			supply = minf(supply + 3.0 * delta, 100.0)
	if supply <= 0.0:
		supply = 0.0
		finish(false, "VERSORGUNG ZUSAMMENGEBROCHEN")


func on_timeout() -> void:
	finish(supply >= 40.0, "VERSORGUNG GEHALTEN: %d %%" % int(supply))


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
		return
	if not event.pressed:
		_drag = -1
		return
	var m := get_global_mouse_position()
	for i in SERVICES.size():
		var x := COL_X + i * COL_W
		if absf(m.x - x) < 60 and m.y > BAR_TOP - 30 and m.y < BAR_TOP + BAR_H + 30:
			_drag = i
			return


func _draw() -> void:
	draw_stars()
	var avail := available()
	var off := overload_t > 0.0
	# Gesamtanzeige
	var r := Rect2(220, 105, 720, 26)
	draw_rect(r, Pal.PANEL)
	draw_rect(Rect2(r.position, Vector2(r.size.x * minf(used() / 120.0, 1.0), r.size.y)), Pal.ALERT if used() > avail else Pal.ACCENT)
	var ax := r.position.x + r.size.x * avail / 120.0
	draw_line(Vector2(ax, r.position.y - 8), Vector2(ax, r.end.y + 8), Pal.WARN, 4.0)
	draw_rect(r, Pal.LINE, false, 2.0)
	draw_text(Vector2(960, 126), "verteilt %d / %d" % [int(used()), int(avail)], 22, Pal.TEXT)
	# Regler
	for i in SERVICES.size():
		var s: Dictionary = SERVICES[i]
		var x := COL_X + i * COL_W
		var bar := Rect2(x - 30, BAR_TOP, 60, BAR_H)
		draw_rect(bar, Pal.PANEL)
		var need_y: float = BAR_TOP + BAR_H - s.need / 50.0 * BAR_H
		var h := power[i] / 50.0 * BAR_H
		var ok: bool = power[i] >= float(s.need)
		var col := Pal.LINE if off else (Pal.OK if ok else (Pal.ALERT if s.vital else Pal.DIM))
		draw_rect(Rect2(bar.position.x, bar.end.y - h, bar.size.x, h), col)
		draw_line(Vector2(bar.position.x - 10, need_y), Vector2(bar.end.x + 10, need_y), Pal.WARN, 3.0)
		draw_rect(bar, Pal.LINE, false, 2.0)
		# Griff
		draw_rect(Rect2(x - 42, bar.end.y - h - 8, 84, 16), Pal.HULL)
		var label: String = ("★ " if s.vital else "") + s.name
		draw_string(ThemeDB.fallback_font, Vector2(x - 90, BAR_TOP + BAR_H + 36), label, HORIZONTAL_ALIGNMENT_CENTER, 180, 22, Pal.TEXT)
		draw_string(ThemeDB.fallback_font, Vector2(x - 90, BAR_TOP + BAR_H + 62), "braucht %d" % s.need, HORIZONTAL_ALIGNMENT_CENTER, 180, 18, Pal.DIM)
	# Versorgung
	var sb := Rect2(1150, 170, 50, 340)
	draw_rect(sb, Pal.PANEL)
	var sh := sb.size.y * supply / 100.0
	draw_rect(Rect2(sb.position.x, sb.end.y - sh, sb.size.x, sh), Pal.OK if supply > 50 else (Pal.WARN if supply > 25 else Pal.ALERT))
	draw_rect(sb, Pal.LINE, false, 2.0)
	draw_string(ThemeDB.fallback_font, Vector2(1105, 160), "Versorgung", HORIZONTAL_ALIGNMENT_CENTER, 140, 18, Pal.DIM)
	draw_string(ThemeDB.fallback_font, Vector2(1105, 545), "%d %%" % int(supply), HORIZONTAL_ALIGNMENT_CENTER, 140, 22, Pal.TEXT)
	if off:
		draw_rect(Rect2(Vector2.ZERO, VIEW), Color(Pal.ALERT, 0.12))
		draw_text(Vector2(380, 95), "ÜBERLASTUNG – NOTABSCHALTUNG!", 28, Pal.ALERT)
	elif int(elapsed / STAGE_TIME) > 0 and fmod(elapsed, STAGE_TIME) < 1.5:
		draw_text(Vector2(420, 95), "Solarpanel ausgefallen – weniger Energie!", 24, Pal.WARN)
