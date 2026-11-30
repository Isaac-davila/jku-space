extends Minigame
## KONTROLLIERTER ABSTURZ – einen ausgedienten Satelliten so abbremsen, dass er
## über dem Meer (Point Nemo) niedergeht. Zu wenig gebremst = bleibt als Schrott im
## Orbit, zu viel = stürzt über Land ab. Bremsen ist nicht umkehrbar (Treibstoff weg!).
## Echter Hintergrund: Große Satelliten werden gezielt im Südpazifik "versenkt".

const EARTH_C := Vector2(640, 1650)
const EARTH_R := 1180.0
const ORBIT_R := 1380.0
const ZONE := Vector2(0.56, 0.66)        # Zielbereich als Anteil der Strecke (Meer)
const BRAKE_RATE := 0.42                 # Bremswirkung pro Sekunde
const FUEL_MAX := 1.0
const NEED := 0.18                       # unter diesem Wert erreicht er die Atmosphäre nicht
const BTN_BRAKE := Rect2(40, 540, 300, 76)
const BTN_GO := Rect2(940, 540, 300, 76)

var brake := 0.0          # 0..1 – wie stark gebremst wurde
var fuel := FUEL_MAX
var phase := "aim"        # aim → fall → done
var fall_t := 0.0
var heat := 0.0
var sat_angle := -0.55    # Position auf der Umlaufbahn (rad, 0 = oben)
var landed_at := -1.0
var _brake_down := false


func _init() -> void:
	title = "Kontrollierter Absturz"
	instructions = UI.ctrl("BREMSEN gedrückt halten, bis die Linie im Zielbereich endet – dann BESTÄTIGEN",
		"BREMSEN (oder Leertaste) halten, bis die Linie im Zielbereich endet – dann BESTÄTIGEN")
	time_limit = 25.0


func tick(delta: float) -> void:
	if phase == "aim":
		sat_angle = wrapf(sat_angle + delta * 0.25, -0.75, -0.35)
		var holding := _brake_down or Input.is_action_pressed("interact")
		if holding and fuel > 0.0:
			var d := BRAKE_RATE * delta
			brake = minf(brake + d, 1.0)
			fuel = maxf(fuel - d * 1.1, 0.0)
	elif phase == "fall":
		fall_t += delta / 3.2
		heat = clampf(sin(clampf(fall_t, 0.0, 1.0) * PI) * 1.2, 0.0, 1.0)
		if fall_t >= 1.0:
			phase = "done"
			_judge()


## Wo der Satellit aufschlägt (0 = links … 1 = rechts), -1 = bleibt im Orbit.
func impact() -> float:
	if brake < NEED:
		return -1.0
	# je stärker gebremst, desto früher (weiter links) kommt er runter
	return clampf(1.05 - (brake - NEED) * 1.25, 0.0, 1.05)


func _judge() -> void:
	landed_at = impact()
	if landed_at < 0.0:
		finish(false, "ZU WENIG GEBREMST – BLEIBT SCHROTT")
	elif landed_at < ZONE.x:
		finish(false, "ABSTURZ ÜBER LAND!")
	elif landed_at > ZONE.y:
		finish(false, "ZU WENIG GEBREMST – VERFEHLT")
	else:
		finish(true, "SICHER IM MEER VERSENKT")


func confirm() -> void:
	if phase != "aim" or done:
		return
	phase = "fall"
	fall_t = 0.0


func on_timeout() -> void:
	if phase == "aim":
		confirm()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var p := get_global_mouse_position()
		if event.pressed:
			if BTN_BRAKE.grow(10).has_point(p):
				_brake_down = true
			elif BTN_GO.grow(10).has_point(p):
				confirm()
		else:
			_brake_down = false


# --- Geometrie -----------------------------------------------------------------

func _ground_point(f: float) -> Vector2:
	var a := lerpf(-0.62, 0.62, f)
	return EARTH_C + Vector2(sin(a), -cos(a)) * EARTH_R


func _orbit_point(a: float) -> Vector2:
	return EARTH_C + Vector2(sin(a), -cos(a)) * ORBIT_R


## Punkt auf der vorhergesagten Bahn: t=0 Satellit, t=1 Aufschlag.
func _path_point(t: float) -> Vector2:
	var imp := impact()
	var start_a := sat_angle
	if imp < 0.0:
		var a := start_a + t * 1.3
		return EARTH_C + Vector2(sin(a), -cos(a)) * lerpf(ORBIT_R, ORBIT_R - 40.0 * brake / NEED, t)
	var end_a := lerpf(-0.62, 0.62, imp)
	var a := lerpf(start_a, end_a, t)
	var r := lerpf(ORBIT_R, EARTH_R, ease(t, 1.8))
	return EARTH_C + Vector2(sin(a), -cos(a)) * r


func _draw() -> void:
	draw_stars()
	# Atmosphäre + Erde
	draw_circle(EARTH_C, EARTH_R + 60, Color(0.35, 0.6, 1.0, 0.10))
	draw_circle(EARTH_C, EARTH_R + 25, Color(0.35, 0.6, 1.0, 0.15))
	draw_circle(EARTH_C, EARTH_R, Color("1d4f8c"))
	# Land links (Kontinent) und rechts kleine Inseln
	for i in 24:
		var f := i / 23.0
		if f < ZONE.x - 0.04 and f > 0.05:
			draw_circle(_ground_point(f) + Vector2(0, 26), 46, Color("3e7d4a"))
	draw_circle(_ground_point(0.9) + Vector2(0, 28), 34, Color("3e7d4a"))
	# Zielbereich im Meer
	var pts := PackedVector2Array()
	for i in 13:
		pts.append(_ground_point(lerpf(ZONE.x, ZONE.y, i / 12.0)))
	draw_polyline(pts, Pal.OK, 10.0)
	var mid := _ground_point((ZONE.x + ZONE.y) / 2.0)
	draw_text(mid + Vector2(-70, 50), "Point Nemo", 20, Pal.OK)
	draw_text(_ground_point(0.25) + Vector2(-30, 60), "Städte", 18, Color(Pal.WARN, 0.8))

	# Umlaufbahn
	draw_arc(EARTH_C, ORBIT_R, -PI / 2 - 0.75, -PI / 2 + 0.75, 64, Color(Pal.DIM, 0.4), 2.0)

	# Vorhersage (gestrichelt)
	if phase == "aim":
		var prev := _path_point(0.0)
		for i in range(1, 41):
			var p := _path_point(i / 40.0)
			if i % 2 == 0:
				draw_line(prev, p, Color(Pal.WARN, 0.9), 3.0)
			prev = p
		var imp := impact()
		if imp >= 0.0:
			draw_circle(_ground_point(imp), 9, Pal.WARN)

	# Satellit
	var sp := _orbit_point(sat_angle)
	if phase != "aim":
		sp = _path_point(clampf(fall_t, 0.0, 1.0))
	if heat > 0.05:
		draw_circle(sp, 30 + heat * 30, Color(1.0, 0.5, 0.15, heat * 0.5))
		draw_circle(sp, 18 + heat * 10, Color(1.0, 0.8, 0.3, heat * 0.7))
	if fall_t < 0.95:
		draw_rect(Rect2(sp - Vector2(10, 8), Vector2(20, 16)), Pal.HULL)
		draw_rect(Rect2(sp - Vector2(34, 4), Vector2(22, 8)), Color("4a6fb5"))
		draw_rect(Rect2(sp + Vector2(12, -4), Vector2(22, 8)), Color("4a6fb5"))

	# Anzeigen
	_bar(Rect2(40, 110, 30, 260), fuel / FUEL_MAX, Pal.ACCENT, "Treibstoff")
	_bar(Rect2(1210, 110, 30, 260), heat, Pal.ALERT, "Hitze")
	draw_text(Vector2(90, 150), "Gebremst: %d %%" % int(brake * 100), 22, Pal.TEXT)

	if phase == "aim":
		var holding := _brake_down or Input.is_action_pressed("interact")
		_button(BTN_BRAKE, "BREMSEN", Pal.WARN if holding else Pal.PANEL)
		_button(BTN_GO, "BESTÄTIGEN", Pal.OK.darkened(0.5) if impact() >= 0.0 else Pal.PANEL)


func _bar(r: Rect2, v: float, col: Color, label: String) -> void:
	draw_rect(r, Pal.PANEL)
	var h := r.size.y * clampf(v, 0.0, 1.0)
	draw_rect(Rect2(r.position.x, r.end.y - h, r.size.x, h), col)
	draw_rect(r, Pal.LINE, false, 2.0)
	draw_text(Vector2(r.position.x - 20 if r.position.x > 600 else r.position.x, r.end.y + 26), label, 18, Pal.DIM)


func _button(r: Rect2, text: String, col: Color) -> void:
	draw_rect(r, col)
	draw_rect(r, Pal.HULL, false, 3.0)
	draw_string(ThemeDB.fallback_font, r.position + Vector2(0, r.size.y / 2 + 10), text, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 28, Pal.TEXT)
