class_name SpeechBox
extends Control
## Die Sprechbox aus dem Figma: graue Box mit lila Rahmen und Namens-Reiter.
## Wird per Code gezeichnet, damit sie bei jeder Bildschirmbreite scharf bleibt.

enum Tab { NONE, LEFT, RIGHT }

var tab := Tab.LEFT
var tab_size := Vector2(270, 40)   # wird von story.gd gesetzt
var border := 3.0
var radius := 8.0
var show_next := false             # kleines Dreieck "weiter" unten rechts
var _blink := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	if show_next:
		_blink += delta
		queue_redraw()


## Bereich des Haupt-Kastens (ohne Reiter) in lokalen Koordinaten.
func body_rect() -> Rect2:
	return Rect2(Vector2.ZERO, size)


func tab_rect() -> Rect2:
	if tab == Tab.LEFT:
		return Rect2(Vector2(0, -tab_size.y), tab_size + Vector2(0, border))
	return Rect2(Vector2(size.x - tab_size.x, -tab_size.y), tab_size + Vector2(0, border))


func _draw() -> void:
	var body := body_rect()
	if tab != Tab.NONE:
		var t := tab_rect()
		_rounded(t, Look.BOX, radius, true)
	_rounded(body, Look.BOX, radius, false)
	# Rahmen: Haupt-Kasten + Reiter als ein Umriss
	var pts := _outline(body)
	draw_polyline(pts, Look.FRAME, border, true)
	if show_next:
		var a := 0.45 + 0.55 * absf(sin(_blink * 3.0))
		var s := size.y * 0.05
		var c := body.end - Vector2(s * 1.6, s * 1.3)
		draw_colored_polygon(PackedVector2Array([c + Vector2(-s * 0.6, -s * 0.4), c + Vector2(s * 0.6, -s * 0.4), c + Vector2(0, s * 0.45)]),
			Color(Look.FRAME, a))


func _rounded(r: Rect2, col: Color, rad: float, top_only: bool) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(int(rad))
	if top_only:
		sb.corner_radius_bottom_left = 0
		sb.corner_radius_bottom_right = 0
	draw_style_box(sb, r)


## Umriss als Punktliste (mit abgerundeten Ecken), inkl. Reiter oben links/rechts.
func _outline(body: Rect2) -> PackedVector2Array:
	var p := PackedVector2Array()
	var r := radius
	var x0 := body.position.x
	var y0 := body.position.y
	var x1 := body.end.x
	var y1 := body.end.y
	var th := tab_size.y
	var tw := tab_size.x
	match tab:
		Tab.LEFT:
			_arc(p, Vector2(x0 + r, y1 - r), 90, 180)        # unten links
			_arc(p, Vector2(x0 + r, y0 - th + r), 180, 270)  # Reiter oben links
			_arc(p, Vector2(x0 + tw - r, y0 - th + r), 270, 360)
			p.append(Vector2(x0 + tw, y0))
			_arc(p, Vector2(x1 - r, y0 + r), 270, 360)       # oben rechts
			_arc(p, Vector2(x1 - r, y1 - r), 0, 90)
		Tab.RIGHT:
			_arc(p, Vector2(x0 + r, y1 - r), 90, 180)
			_arc(p, Vector2(x0 + r, y0 + r), 180, 270)
			p.append(Vector2(x1 - tw, y0))
			_arc(p, Vector2(x1 - tw + r, y0 - th + r), 180, 270)
			_arc(p, Vector2(x1 - r, y0 - th + r), 270, 360)
			_arc(p, Vector2(x1 - r, y1 - r), 0, 90)
		_:
			_arc(p, Vector2(x0 + r, y1 - r), 90, 180)
			_arc(p, Vector2(x0 + r, y0 + r), 180, 270)
			_arc(p, Vector2(x1 - r, y0 + r), 270, 360)
			_arc(p, Vector2(x1 - r, y1 - r), 0, 90)
	p.append(p[0])
	return p


func _arc(p: PackedVector2Array, c: Vector2, from_deg: float, to_deg: float) -> void:
	for i in 7:
		var a := deg_to_rad(lerpf(from_deg, to_deg, i / 6.0))
		p.append(c + Vector2(cos(a), sin(a)) * radius)
