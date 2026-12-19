extends Control
## STORY – das ganze Spiel als Visual Novel im Figma-Look.
##
## Ablauf: Intro (Black Screen) → Gespräch S.E.P.P. ↔ Kind → Entscheidungen → Minispiele → Ende.
## Die Texte kommen aus data/story.json (erzeugt aus Story.docx mit tools/story_from_docx.py).
##
## Regeln aus dem Figma:
##   * Wer spricht, steht VOR der Sprechbox, die andere Figur dahinter.
##   * Beide Figuren schweben langsam auf und ab.
##   * Alles ist in Bildschirm-Anteilen gebaut (vh) → passt auf Handy, Tablet und Laptop.

signal _advance
signal _chosen(index: int)

const STORY_PATH := "res://data/story.json"
const CHARS_PER_SEC := 55.0
const MINIGAME_VIEW := Vector2(1280, 720)

# Layout in Anteilen der Bildschirmhöhe H (aus dem Figma abgemessen)
const ROBIN_HEIGHT := 1.27       # Kind ist größer als der Bildschirm (Beine abgeschnitten)
const ROBIN_TOP := 0.13
const ROBIN_CENTER_X := 0.34     # Abstand vom linken Rand
const SEPP_HEIGHT := 0.63
const SEPP_TOP := 0.035
const SEPP_CENTER_FROM_RIGHT := 0.31
const BOX_TOP := 0.6
const BOX_MARGIN := 0.038
const BOX_BOTTOM := 0.032
const TAB_H := 0.055
const TAB_W := 0.36
const CHOICE_LEFT := 0.66        # Buttons beginnen rechts vom Kind (Hand darf überlappen)

var story: Dictionary
var choices_made: Array[String] = []
## Für Tests: wählt automatisch (Liste von Indizes) und überspringt Minispiele.
var autoplay: Array = []
var autoplay_active := false
var skip_minigames := false
## Für Tests: Ergebnis übersprungener Minispiele (id → true/false), Standard = gewonnen.
var fake_results: Dictionary = {}
var finished_ending := ""

var _bg: TextureRect
var _stage: Control
var _robin: TextureRect
var _sepp: TextureRect
var _box: SpeechBox
var _name: Label
var _text: Label
var _choices: VBoxContainer
var _flash: ColorRect
var _black: ColorRect
var _black_title: Label
var _black_text: Label
var _black_hint: Label
var _black_buttons: VBoxContainer
var _game_holder: ColorRect
var _game_box: SubViewportContainer
var _game_vp: SubViewport
var _menu_btn: Button
var _voice_sepp: AudioStreamPlayer
var _voice_kid: AudioStreamPlayer
var _chars_since_blip := 0
var _front := ""                      # wer gerade vor der Box steht

var _speaker := "sepp"
var _waiting := false
var _typing := false
var _type_label: Label
var _time := 0.0
var _shake := 0.0
var _robin_base := Vector2.ZERO
var _sepp_base := Vector2.ZERO


func _ready() -> void:
	# Das Allererste beim Spielstart ist IMMER das Menü – auch wenn die Story als Hauptszene eingetragen ist.
	if not autoplay_active and not GameState.came_from_menu:
		get_tree().change_scene_to_file.call_deferred("res://scenes/menu/menu.tscn")
		return
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	story = JSON.parse_string(FileAccess.get_file_as_string(STORY_PATH))
	_build()
	resized.connect(_layout)
	_layout()
	if not autoplay_active:
		_run.call_deferred()


func _run() -> void:
	await play_intro()
	await play_from(story.start)


# --- Ablauf ------------------------------------------------------------------

func play_intro() -> void:
	await _black_pages("", "", story.intro, false)
	await _fade_black(false)


func play_from(node_id: String) -> void:
	# Gewinnen oder Verlieren eines Minispiels ändert den Weg NICHT (Anforderung US-04) –
	# das Ergebnis zeigt sich nur in der Rückmeldung von S.E.P.P.
	var id := node_id
	while true:
		var node: Dictionary = story.nodes[id]
		for line in node.lines:
			await _do_line(line)
		if node.has("ending"):
			await _show_ending(node.ending)
			return
		if node.has("goto"):
			id = node.goto
			continue
		var idx: int = await _ask(node.choices)
		choices_made.append(node.choices[idx].text)
		id = node.choices[idx].goto


## Spielt eine Zeile ab. Gibt false zurück, wenn ein Minispiel verloren wurde.
func _do_line(line: Dictionary) -> bool:
	match line.who:
		"sepp", "robin", "narrator":
			match line.get("fx", ""):
				"alarm":
					_alarm()
				"shake":
					_shake = 0.6
					_alarm()
			await _say(line.who, line.text)
		"pause":
			_box.hide()
			_stage_order("narrator")
			await _wait(1.2)
			_box.show()
		"game":
			return await _run_minigame(line.id)
	return true


# --- Sprechen ----------------------------------------------------------------

func _say(who: String, text: String) -> void:
	_set_speaker(who)
	_choices.hide()
	_text.show()
	for page in _paginate(text, _text.size.x, _text_font_size(), _max_box_lines()):
		_text.text = page
		await _type(_text)
		_box.show_next = true
		await _wait_click()
		_box.show_next = false


func _ask(choices: Array) -> int:
	_set_speaker("robin")
	_text.hide()
	for c in _choices.get_children():
		c.queue_free()
	for i in choices.size():
		var b := Look.button(choices[i].text)
		b.pressed.connect(func(): _chosen.emit(i))
		_choices.add_child(b)
	_choices.show()
	_layout()
	if autoplay_active:
		await get_tree().process_frame
		var pick: int = autoplay.pop_front() if not autoplay.is_empty() else 0
		return pick
	var idx: int = await _chosen
	_choices.hide()
	for k in 3:   # kurzes "Bla-bla" vom Kind
		_blip(_voice_kid)
		await get_tree().create_timer(0.09).timeout
	return idx


func _set_speaker(who: String) -> void:
	_speaker = who
	match who:
		"sepp":
			_box.tab = SpeechBox.Tab.LEFT
			_name.text = story.characters.sepp.name
			_name.show()
		"robin":
			_box.tab = SpeechBox.Tab.RIGHT
			_name.text = story.characters.robin.name
			_name.show()
		_:
			_box.tab = SpeechBox.Tab.NONE
			_name.hide()
	_stage_order(who)
	_layout()


## Wer spricht, kommt vor die Box – alle anderen dahinter und abgedunkelt.
func _stage_order(who: String) -> void:
	_stage.move_child(_robin, 0)
	_stage.move_child(_sepp, 1)
	_stage.move_child(_box, 2)
	if who == "sepp":
		_stage.move_child(_sepp, 2)
	elif who == "robin":
		_stage.move_child(_robin, 2)
	var front := who if who in ["sepp", "robin"] else ""
	var lit := Color(1, 1, 1, 1)
	var dim := Color(0.6, 0.6, 0.7, 1)
	var both := Color(0.82, 0.82, 0.88, 1)
	_highlight(_sepp, lit if front == "sepp" else (both if front == "" else dim), front != _front and (front == "sepp" or _front == "sepp"))
	_highlight(_robin, lit if front == "robin" else (both if front == "" else dim), front != _front and (front == "robin" or _front == "robin"))
	_front = front


## Sanfter Übergang: Farbe überblenden; wer die Ebene wechselt (vor/hinter die Box), blendet kurz ein.
func _highlight(c: TextureRect, col: Color, switched_layer: bool) -> void:
	if autoplay_active:
		c.modulate = col
		return
	var tw := create_tween()
	if switched_layer:
		c.modulate = Color(col, 0.0)
		tw.tween_property(c, "modulate", col, 0.28)
	else:
		tw.tween_property(c, "modulate", col, 0.25)


func _blip(p: AudioStreamPlayer) -> void:
	if autoplay_active:
		return
	p.pitch_scale = randf_range(0.85, 1.18)
	p.play()


# --- Schreibmaschine & Klicks ------------------------------------------------

func _type(l: Label) -> void:
	l.visible_characters = 0
	_type_label = l
	_typing = true
	if autoplay_active:
		_typing = false
		l.visible_characters = -1
		return
	while _typing:
		await get_tree().process_frame
	l.visible_characters = -1


func _wait_click() -> void:
	if autoplay_active:
		await get_tree().process_frame
		return
	_waiting = true
	await _advance
	_waiting = false


func _wait(sec: float) -> void:
	if autoplay_active:
		await get_tree().process_frame
		return
	await get_tree().create_timer(sec).timeout


func _unhandled_input(event: InputEvent) -> void:
	var pressed: bool = event.is_action_pressed("interact") \
		or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT)
	if not pressed:
		return
	if _typing:
		_typing = false
		get_viewport().set_input_as_handled()
	elif _waiting:
		get_viewport().set_input_as_handled()
		_advance.emit()


func _process(delta: float) -> void:
	_time += delta
	if _typing and _type_label:
		var total := _type_label.get_total_character_count()
		var step := maxi(1, int(CHARS_PER_SEC * delta + 0.5))
		_type_label.visible_characters += step
		if _type_label == _text and _speaker == "sepp":
			_chars_since_blip += step
			if _chars_since_blip >= 4:
				_chars_since_blip = 0
				_blip(_voice_sepp)
		if _type_label.visible_characters >= total:
			_typing = false
	# S.E.P.P. "pulsiert" leicht, solange er spricht
	var talking := _typing and _type_label == _text and _speaker == "sepp"
	var target := 1.0 + (0.018 * absf(sin(_time * 13.0)) if talking else 0.0)
	_sepp.scale = Vector2.ONE * lerpf(_sepp.scale.x, target, minf(delta * 18.0, 1.0))
	# Schweben
	var h := size.y
	_robin.position = _robin_base + Vector2(0, sin(_time * 1.25) * h * 0.012)
	_sepp.position = _sepp_base + Vector2(0, sin(_time * 1.6 + 1.3) * h * 0.016)
	# Erschütterung
	if _shake > 0.0:
		_shake = maxf(_shake - delta, 0.0)
		_stage.position = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * h * 0.012 * _shake
		_bg.position = _stage.position * 0.6
	else:
		_stage.position = Vector2.ZERO
		_bg.position = Vector2.ZERO
	_flash.color.a = maxf(_flash.color.a - delta * 0.6, 0.0)


func _alarm() -> void:
	_flash.color = Color(0.85, 0.15, 0.2, 0.35)


# --- Black Screens (Intro, Minispiel-Ansage, Enden) ---------------------------

## Zeigt Absätze seitenweise auf Schwarz. Mit buttons=true wartet es am Ende auf einen Button.
func _black_pages(title: String, subtitle: String, paragraphs: Array, keep_black: bool) -> void:
	_black.show()
	_black.modulate.a = 1.0
	_black_buttons.hide()
	_black_hint.show()
	var h := size.y
	var fs := Look.vh(Look.H2_VH, h)
	var pages: Array = []
	if title != "":
		pages.append({"title": title, "text": subtitle})
	var max_lines := int((size.y * 0.62) / (Look.font().get_height(fs) + _black_text.get_theme_constant("line_spacing")))
	var cur := ""
	for p in paragraphs:
		var trial: String = p if cur == "" else cur + "\n\n" + p
		if cur != "" and _line_count(trial, _black_text.size.x, fs) > max_lines:
			pages.append({"title": "", "text": cur})
			cur = p
		else:
			cur = trial
		while _line_count(cur, _black_text.size.x, fs) > max_lines:   # einzelner Riesen-Absatz
			var parts := _paginate(cur, _black_text.size.x, fs, max_lines)
			pages.append({"title": "", "text": parts[0]})
			cur = "\n".join(parts.slice(1))
	if cur != "":
		pages.append({"title": "", "text": cur})
	for pg in pages:
		_black_title.text = pg.title
		_black_title.visible = pg.title != ""
		_black_text.text = pg.text
		await _type(_black_text)
		await _wait_click()
	if not keep_black:
		_black_title.text = ""
		_black_text.text = ""


func _fade_black(to_black: bool) -> void:
	if autoplay_active:
		_black.visible = to_black
		return
	_black.show()
	var tw := create_tween()
	tw.tween_property(_black, "modulate:a", 1.0 if to_black else 0.0, 0.6)
	await tw.finished
	_black.visible = to_black


func _show_ending(num: String) -> void:
	finished_ending = num
	var e: Dictionary = story.endings.get(num, {"title": "?", "time": "", "paragraphs": []})
	_box.hide()
	await _fade_black(true)
	await _black_pages("Ende %s – %s" % [num, e.title], e.time, e.paragraphs, true)
	# Rückblick: welche Entscheidungen haben hierher geführt?
	_black_title.text = "Deine Entscheidungen"
	_black_title.show()
	var lines := PackedStringArray()
	for c in choices_made:
		lines.append("- " + c)
	_black_text.text = "\n".join(lines)
	_black_text.visible_characters = -1
	_black_hint.hide()
	for c in _black_buttons.get_children():
		c.queue_free()
	var again := Look.button("Nochmal spielen")
	again.pressed.connect(func(): get_tree().reload_current_scene())
	_black_buttons.add_child(again)
	var menu := Look.button("Zum Menü")
	menu.pressed.connect(func(): get_tree().change_scene_to_file("res://scenes/menu/menu.tscn"))
	_black_buttons.add_child(menu)
	_black_buttons.show()
	_layout()


# --- Minispiele --------------------------------------------------------------

func _run_minigame(id: String) -> bool:
	var texts: Dictionary = story.get("games", {}).get(id, {})
	# 1) S.E.P.P. leitet über
	if texts.has("intro"):
		await _say("sepp", texts.intro)
	var ok := true
	if skip_minigames:
		ok = fake_results.get(id, true)
	else:
		ok = await _play_minigame(id)
	# 3) S.E.P.P. kommentiert das Ergebnis – der Weg bleibt derselbe
	if texts.has("win"):
		await _say("sepp", texts.win if ok else texts.lose)
	return ok


## 2) Anleitung über dem stehenden Spiel (Vorschau), Start per Tipp, dann spielen.
func _play_minigame(id: String) -> bool:
	var mg: Minigame = load(Games.scene_path(id)).instantiate()
	_box.hide()
	await _fade_black(true)
	mg.process_mode = Node.PROCESS_MODE_DISABLED     # steht still, bis man startet
	_game_vp.add_child(mg)
	mg.set_hud_visible(false)                        # sonst steht der Titel doppelt da
	_game_holder.show()
	_layout()
	_black.color = Color(0, 0, 0, 0.72)              # Spiel schimmert als Vorschau durch
	_black_hint.text = UI.ctrl("Tippen zum Starten", "Klicken oder Leertaste zum Starten")
	var how: String = mg.instructions
	if how == "" and id == "dodge":
		how = UI.ctrl("Halte den Finger über oder unter die Station, um sie zu steuern. Weiche den Trümmern aus – jeder Schub kostet Energie!",
			"Maus über oder unter die Station halten (oder Pfeiltasten). Weiche den Trümmern aus – jeder Schub kostet Energie!")
	await _black_pages(mg.title, how, [], true)
	_black_title.text = ""
	_black_text.text = ""
	_black_hint.text = UI.ctrl("Tippen zum Fortfahren", "Klicken oder Leertaste")
	mg.set_hud_visible(true)
	mg.process_mode = Node.PROCESS_MODE_INHERIT
	await _fade_black(false)
	_black.color = Look.BLACK
	var ok: bool = await mg.finished
	GameState.results[id] = ok
	await _wait(2.0)
	await _fade_black(true)
	mg.queue_free()
	_game_holder.hide()
	_box.show()
	await _fade_black(false)
	return ok


# --- Aufbau & Layout -----------------------------------------------------------

func _build() -> void:
	_bg = TextureRect.new()
	_bg.texture = load("res://assets/backgrounds/station.png")
	_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	add_child(_bg)

	_stage = Control.new()
	add_child(_stage)
	_robin = _sprite("res://assets/characters/robin.png")
	_sepp = _sprite("res://assets/characters/sepp.png")
	_stage.add_child(_robin)
	_stage.add_child(_sepp)

	_box = SpeechBox.new()
	_stage.add_child(_box)
	_name = Look.label()
	_name.autowrap_mode = TextServer.AUTOWRAP_OFF
	_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_box.add_child(_name)
	_text = Look.label()
	_box.add_child(_text)
	_choices = VBoxContainer.new()
	_choices.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_choices.hide()
	_box.add_child(_choices)

	# Sprechlaute (wie bei Die Sims) – zeigen auch, wer gerade spricht
	_voice_sepp = AudioStreamPlayer.new()
	_voice_sepp.stream = load("res://assets/sounds/talk_sepp.wav")
	_voice_sepp.volume_db = -10.0
	add_child(_voice_sepp)
	_voice_kid = AudioStreamPlayer.new()
	_voice_kid.stream = load("res://assets/sounds/talk_kid.wav")
	_voice_kid.volume_db = -9.0
	add_child(_voice_kid)

	_menu_btn = Look.button("Menü")
	_menu_btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_menu_btn.pressed.connect(func(): get_tree().change_scene_to_file("res://scenes/menu/menu.tscn"))
	add_child(_menu_btn)

	_flash = ColorRect.new()
	_flash.color = Color(1, 0, 0, 0)
	add_child(_flash)

	_game_holder = ColorRect.new()
	_game_holder.color = Look.BLACK
	_game_holder.hide()
	add_child(_game_holder)
	_game_box = SubViewportContainer.new()
	_game_box.stretch = true
	_game_holder.add_child(_game_box)
	_game_vp = SubViewport.new()
	_game_vp.size_2d_override = Vector2i(MINIGAME_VIEW)
	_game_vp.size_2d_override_stretch = true
	_game_box.add_child(_game_vp)

	_black = ColorRect.new()
	_black.color = Look.BLACK
	add_child(_black)
	_black_title = Look.label(Look.WHITE)
	_black.add_child(_black_title)
	_black_text = Look.label(Look.WHITE)
	_black.add_child(_black_text)
	_black_hint = Look.label(Color(Look.WHITE, 0.45))
	_black_hint.text = UI.ctrl("Tippen zum Fortfahren", "Klicken oder Leertaste")
	_black_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_black.add_child(_black_hint)
	_black_buttons = VBoxContainer.new()
	_black_buttons.hide()
	_black.add_child(_black_buttons)

	for c in [_bg, _stage, _flash, _game_holder, _black]:
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_black_buttons.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _sprite(path: String) -> TextureRect:
	var t := TextureRect.new()
	t.texture = load(path)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


func _text_font_size() -> int:
	return Look.vh(Look.P_VH, size.y)


func _max_box_lines() -> int:
	var fs := _text_font_size()
	return maxi(1, int(_text.size.y / (Look.font().get_height(fs) + _text.get_theme_constant("line_spacing"))))


func _layout() -> void:
	var w := size.x
	var h := size.y
	if w <= 0 or h <= 0:
		return
	var full := Rect2(Vector2.ZERO, size)
	for c in [_bg, _stage, _flash, _game_holder, _black]:
		c.position = Vector2.ZERO
		c.size = full.size

	# Figuren
	var rt: Vector2 = _robin.texture.get_size()
	var rs := Vector2(h * ROBIN_HEIGHT * rt.x / rt.y, h * ROBIN_HEIGHT)
	_robin.size = rs
	_robin_base = Vector2(h * ROBIN_CENTER_X - rs.x / 2.0, h * ROBIN_TOP)
	var st: Vector2 = _sepp.texture.get_size()
	var ss := Vector2(h * SEPP_HEIGHT * st.x / st.y, h * SEPP_HEIGHT)
	_sepp.size = ss
	_sepp_base = Vector2(w - h * SEPP_CENTER_FROM_RIGHT - ss.x / 2.0, h * SEPP_TOP)
	_sepp.pivot_offset = Vector2(ss.x / 2.0, ss.y)

	# Sprechbox
	var m := h * BOX_MARGIN
	_box.position = Vector2(m, h * BOX_TOP)
	_box.size = Vector2(w - 2 * m, h * (1.0 - BOX_TOP - BOX_BOTTOM))
	_box.tab_size = Vector2(h * TAB_W, h * TAB_H)
	_box.border = maxf(2.0, h * 0.004)
	_box.radius = h * 0.012
	var h1 := Look.vh(Look.H1_VH, h)
	var p := Look.vh(Look.P_VH, h)
	_name.add_theme_font_size_override("font_size", h1)
	var tr := _box.tab_rect()
	_name.position = tr.position + Vector2(h * 0.045, 0)
	_name.size = Vector2(tr.size.x - h * 0.05, tr.size.y)
	if _box.tab == SpeechBox.Tab.RIGHT:
		_name.position.x = tr.position.x + h * 0.03
	_text.add_theme_font_size_override("font_size", p)
	_text.add_theme_constant_override("line_spacing", int(h * 0.04))
	var pad_x := h * 0.058
	_text.position = Vector2(pad_x, h * 0.075)
	_text.size = Vector2(_box.size.x - 2 * pad_x, _box.size.y - h * 0.09)

	# Antwort-Buttons rechts vom Kind
	var cl := maxf(h * CHOICE_LEFT - m, h * 0.3)
	_choices.position = Vector2(cl, h * 0.065)
	_choices.size = Vector2(_box.size.x - cl - h * 0.035, _box.size.y - h * 0.09)
	_choices.add_theme_constant_override("separation", int(h * 0.04))
	for b in _choices.get_children():
		_fit_button(b as Button, _choices.size.x, h)

	# Black Screen (Figma: Text links, viel Zeilenabstand)
	var bx := w * 0.074
	var bfs := Look.vh(Look.H2_VH, h)
	_black_title.add_theme_font_size_override("font_size", h1)
	_black_title.position = Vector2(bx, h * 0.12)
	_black_title.size = Vector2(w - 2 * bx, h * 0.1)
	_black_text.add_theme_font_size_override("font_size", bfs)
	_black_text.add_theme_constant_override("line_spacing", int(h * 0.04))
	_black_text.position = Vector2(bx, h * 0.24)
	_black_text.size = Vector2(w - 2 * bx, h * 0.62)
	_black_hint.add_theme_font_size_override("font_size", Look.vh(2.4, h))
	_black_hint.position = Vector2(bx, h * 0.9)
	_black_hint.size = Vector2(w - 2 * bx, h * 0.05)
	_black_buttons.position = Vector2(bx, h * 0.72)
	_black_buttons.size = Vector2(minf(w - 2 * bx, h * 0.8), h * 0.2)
	for b in _black_buttons.get_children():
		_fit_button(b as Button, _black_buttons.size.x, h)

	_fit_button(_menu_btn, h * 0.16, h)
	_menu_btn.add_theme_font_size_override("font_size", Look.vh(2.6, h))
	_menu_btn.position = Vector2(h * 0.03, h * 0.02)

	# Minispiel: festes 16:9-Feld, mittig, so groß wie möglich
	var k := minf(w / MINIGAME_VIEW.x, h / MINIGAME_VIEW.y)
	_game_box.size = MINIGAME_VIEW * k
	_game_box.position = (size - _game_box.size) / 2.0

	_box.queue_redraw()


## Buttons: H1-Größe, bei langen Antworten kleiner (min. Textgröße), notfalls 2 Zeilen.
func _fit_button(b: Button, width: float, h: float) -> void:
	var fs := Look.vh(Look.H1_VH, h)
	var min_fs := Look.vh(Look.P_VH, h)
	var avail := width - h * 0.05
	while fs > min_fs and Look.font().get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > avail:
		fs -= 1
	Look.size_button(b, h, fs)
	b.custom_minimum_size = Vector2(width, 0)


# --- Text auf Seiten verteilen -------------------------------------------------

func _line_count(text: String, width: float, fs: int) -> int:
	if width <= 0:
		return 1
	var sz := Look.font().get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, width, fs)
	return maxi(1, roundi(sz.y / Look.font().get_height(fs)))


## Teilt langen Text an Satzgrenzen in Seiten mit höchstens max_lines Zeilen.
func _paginate(text: String, width: float, fs: int, max_lines: int) -> Array:
	if _line_count(text, width, fs) <= max_lines:
		return [text]
	var re := RegEx.create_from_string("[^.!?…]+[.!?…]+[“\"]?\\s*|[^.!?…]+$")
	var pages: Array = []
	var cur := ""
	for m in re.search_all(text):
		var sentence := m.get_string().strip_edges()
		if sentence == "":
			continue
		var trial := sentence if cur == "" else cur + " " + sentence
		if cur != "" and _line_count(trial, width, fs) > max_lines:
			pages.append(cur)
			cur = sentence
		else:
			cur = trial
	if cur != "":
		pages.append(cur)
	return pages
