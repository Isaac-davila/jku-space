extends Control
## HAUPTMENÜ – ganz am Anfang: "Story spielen" oder "Minispiele" (jedes Spiel einzeln).
## Im Figma-Look: Stations-Hintergrund, Sprechbox-Farben, Schrift Datatype, Größen in vh.

const STORY_SCENE := "res://scenes/story/story.tscn"
const MINIGAME_VIEW := Vector2(1280, 720)

var _bg: TextureRect
var _shade: ColorRect
var _panel: SpeechBox
var _title: Label
var _sub: Label
var _buttons: GridContainer
var _back: Button
var _frame: ColorRect
var _game_box: SubViewportContainer
var _game_vp: SubViewport
var _quit: Button
var _result: ColorRect
var _result_title: Label
var _result_text: Label
var _result_btn: Button
var _mode := "main"
var _game_texts: Dictionary = {}
var _version: Label


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var story = JSON.parse_string(FileAccess.get_file_as_string("res://data/story.json"))
	if story is Dictionary:
		_game_texts = story.get("games", {})
	_build()
	resized.connect(_layout)
	_show_main()


func _build() -> void:
	_bg = TextureRect.new()
	_bg.texture = load("res://assets/backgrounds/station.png")
	_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg)
	_shade = ColorRect.new()
	_shade.color = Color(0, 0, 0, 0.25)
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_shade)

	_panel = SpeechBox.new()
	_panel.tab = SpeechBox.Tab.NONE
	add_child(_panel)
	_title = Look.label()
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_panel.add_child(_title)
	_sub = Look.label()
	_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_panel.add_child(_sub)
	_buttons = GridContainer.new()
	_buttons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(_buttons)
	_back = Look.button("Zurück")
	_back.pressed.connect(_show_main)
	_panel.add_child(_back)

	_version = Look.label(Color(Look.WHITE, 0.7))
	_version.text = "Version " + GameState.VERSION + UI.ctrl("", "   ·   Tester: im Minispiel G = gewinnen, V = verlieren")
	_version.autowrap_mode = TextServer.AUTOWRAP_OFF
	add_child(_version)

	# Minispiel-Rahmen (festes 16:9-Feld in der Mitte)
	_frame = ColorRect.new()
	_frame.color = Look.BLACK
	_frame.hide()
	add_child(_frame)
	_game_box = SubViewportContainer.new()
	_game_box.stretch = true
	_frame.add_child(_game_box)
	_game_vp = SubViewport.new()
	_game_vp.size_2d_override = Vector2i(MINIGAME_VIEW)
	_game_vp.size_2d_override_stretch = true
	_game_box.add_child(_game_vp)
	_quit = Look.button("Beenden")
	_quit.pressed.connect(_end_game)
	_frame.add_child(_quit)

	# Ergebnis-Screen
	_result = ColorRect.new()
	_result.color = Look.BLACK
	_result.hide()
	add_child(_result)
	_result_title = Look.label(Look.WHITE)
	_result.add_child(_result_title)
	_result_text = Look.label(Look.WHITE)
	_result.add_child(_result_text)
	_result_btn = Look.button("Weiter")
	_result_btn.pressed.connect(func(): _result.hide(); _show_games())
	_result.add_child(_result_btn)


# --- Seiten --------------------------------------------------------------------

func _show_main() -> void:
	_mode = "main"
	_title.text = "SPACE"
	_sub.text = "Ein Spiel über Weltraummüll und Entscheidungen für den Orbit"
	_clear_buttons()
	_buttons.columns = 1
	_add_button("Story spielen", func():
		GameState.came_from_menu = true
		get_tree().change_scene_to_file(STORY_SCENE))
	_add_button("Minispiele", _show_games)
	_back.hide()
	_layout()


func _show_games() -> void:
	_mode = "games"
	_title.text = "Minispiele"
	_sub.text = "Jedes Spiel einzeln ausprobieren"
	_clear_buttons()
	_buttons.columns = 3 if size.x / maxf(size.y, 1.0) > 1.2 else 2
	for g in Games.LIST:
		var id: String = g.id
		_add_button(g.name, func(): _start_game(id))
	_back.show()
	_layout()


func _clear_buttons() -> void:
	for c in _buttons.get_children():
		_buttons.remove_child(c)
		c.queue_free()


func _add_button(text: String, cb: Callable) -> void:
	var b := Look.button(text)
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.pressed.connect(cb)
	_buttons.add_child(b)


# --- Minispiel ---------------------------------------------------------------------

func _start_game(id: String) -> void:
	var mg: Minigame = load(Games.scene_path(id)).instantiate()
	mg.set_meta("game_id", id)
	_game_vp.add_child(mg)
	mg.finished.connect(func(ok: bool): _on_finished(id, ok))
	_frame.show()
	_layout()


func _on_finished(id: String, ok: bool) -> void:
	await get_tree().create_timer(2.0).timeout
	if not _frame.visible:
		return
	_end_game()
	var texts: Dictionary = _game_texts.get(id, {})
	_result_title.text = "Geschafft!" if ok else "Nicht geschafft"
	_result_text.text = texts.get("win" if ok else "lose", "")
	_result.show()
	_layout()


func _end_game() -> void:
	for c in _game_vp.get_children():
		c.queue_free()
	_frame.hide()


# --- Layout ------------------------------------------------------------------------

func _layout() -> void:
	var w := size.x
	var h := size.y
	if w <= 0 or h <= 0:
		return
	for c in [_bg, _shade, _frame, _result]:
		c.position = Vector2.ZERO
		c.size = size
	var h1 := Look.vh(Look.H1_VH, h)
	var p := Look.vh(Look.P_VH, h)
	var pw := minf(w * 0.86, h * (1.9 if _mode == "games" else 1.1))
	var ph := h * (0.84 if _mode == "games" else 0.6)
	_panel.size = Vector2(pw, ph)
	_panel.position = (size - _panel.size) / 2.0
	_panel.border = maxf(2.0, h * 0.004)
	_panel.radius = h * 0.012
	_panel.queue_redraw()
	_title.add_theme_font_size_override("font_size", h1 * (2 if _mode == "main" else 1))
	_title.position = Vector2(0, h * 0.04)
	_title.size = Vector2(pw, h * 0.12)
	_sub.add_theme_font_size_override("font_size", p)
	_sub.position = Vector2(pw * 0.08, h * (0.16 if _mode == "main" else 0.11))
	_sub.size = Vector2(pw * 0.84, h * 0.08)
	var cols := _buttons.columns
	var gap := h * 0.025
	_buttons.add_theme_constant_override("h_separation", int(gap))
	_buttons.add_theme_constant_override("v_separation", int(gap * (1.6 if _mode == "main" else 1.0)))
	var bw := (pw * (0.6 if _mode == "main" else 0.9) - gap * (cols - 1)) / cols
	_buttons.position = Vector2((pw - (bw * cols + gap * (cols - 1))) / 2.0, h * (0.3 if _mode == "main" else 0.2))
	for b in _buttons.get_children():
		_fit(b as Button, bw, h, h1 if _mode == "main" else Look.vh(Look.H2_VH, h))
	_back.position = Vector2(pw * 0.05, ph - h * 0.1)
	_fit(_back, h * 0.3, h, p)

	_version.add_theme_font_size_override("font_size", Look.vh(2.2, h))
	_version.position = Vector2(h * 0.03, h * 0.95)
	_version.size = Vector2(w, h * 0.04)

	var k := minf(w / MINIGAME_VIEW.x, h / MINIGAME_VIEW.y)
	_game_box.size = MINIGAME_VIEW * k
	_game_box.position = (size - _game_box.size) / 2.0
	_fit(_quit, h * 0.26, h, Look.vh(2.4, h))
	# "Beenden" nie über dem Spiel: im schwarzen Rand, wenn Platz ist, sonst oben in der Mitte (Titel links, Zeit rechts)
	var bar_h := _game_box.position.y
	var bar_w := _game_box.position.x
	var qh := _quit.get_combined_minimum_size().y
	if bar_h >= qh + h * 0.02:
		_quit.position = Vector2(w - h * 0.3, (bar_h - qh) / 2.0)
	elif bar_w >= h * 0.28:
		_quit.position = Vector2(w - h * 0.28, h * 0.02)
	else:
		_quit.position = Vector2((w - h * 0.26) / 2.0, h * 0.015)

	var bx := w * 0.074
	_result_title.add_theme_font_size_override("font_size", h1)
	_result_title.position = Vector2(bx, h * 0.18)
	_result_title.size = Vector2(w - 2 * bx, h * 0.1)
	_result_text.add_theme_font_size_override("font_size", Look.vh(Look.H2_VH, h))
	_result_text.add_theme_constant_override("line_spacing", int(h * 0.03))
	_result_text.position = Vector2(bx, h * 0.32)
	_result_text.size = Vector2(w - 2 * bx, h * 0.4)
	_fit(_result_btn, h * 0.4, h, p)
	_result_btn.position = Vector2(bx, h * 0.78)


func _fit(b: Button, width: float, h: float, fs: int) -> void:
	Look.size_button(b, h, fs)
	b.custom_minimum_size = Vector2(width, 0)
	b.size = Vector2(width, 0)
