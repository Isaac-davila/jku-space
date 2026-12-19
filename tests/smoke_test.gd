extends SceneTree
## Smoke-Test: lädt jede Szene, lässt sie laufen und prüft die Minispiel-Schnittstelle.
## Aufruf (vorher einmal: godot --headless --import):
##   godot --headless --script res://tests/smoke_test.gd

var MINIGAMES: Array = (Games.LIST + Games.ARCHIVE).map(func(g): return Games.scene_path(g.id))
const SCREENS := [
	"res://scenes/menu/menu.tscn",
	"res://scenes/intro/intro.tscn",
	"res://scenes/hub/hub.tscn",
	"res://scenes/ending/ending.tscn",
]

var failures: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var gs = root.get_node_or_null("GameState")
	_check(gs != null, "Autoload GameState fehlt")

	# Jede Aufgabe in GameState muss auf eine existierende Szene zeigen
	for id in gs.TASK_ORDER:
		_check(gs.TASKS.has(id), "TASKS hat keinen Eintrag für " + id)
		_check(ResourceLoader.exists(gs.TASKS[id].scene), "Szene fehlt: " + gs.TASKS[id].scene)

	for path in MINIGAMES:
		await _test_minigame(path)

	for path in SCREENS:
		var s: PackedScene = load(path)
		_check(s != null, "Kann nicht laden: " + path)
		if s == null:
			continue
		var n := s.instantiate()
		root.add_child(n)
		for i in 90:
			await process_frame
		n.queue_free()
		await process_frame
		gs.running = false
		print("OK  ", path)

	_test_story_graph()
	await _test_story_paths()
	await _test_story_minigame()
	await _test_story_lose_keeps_path()
	_test_minigame_rules()
	await _test_tester_keys()
	await _test_laser_lesson()
	_test_debris_split()
	await _test_capture_combo()
	await _test_full_run()

	if failures.is_empty():
		print("\nALLE TESTS BESTANDEN")
		quit(0)
	else:
		print("\nFEHLER:\n- " + "\n- ".join(failures))
		quit(1)


func _test_minigame(path: String) -> void:
	var s: PackedScene = load(path)
	_check(s != null, "Kann nicht laden: " + path)
	if s == null:
		return
	var mg = s.instantiate()
	_check(mg is Minigame, path + " erbt nicht von Minigame")
	root.add_child(mg)
	var got := [false]
	mg.finished.connect(func(_ok): got[0] = true)
	for i in 120:
		await process_frame
	if not mg.done:
		mg.finish(true)
	_check(got[0], path + " hat finished nicht gesendet")
	mg.queue_free()
	await process_frame
	print("OK  ", path)


## Prüft, dass Schießen wirklich Fragmente erzeugt und die Lektion auslöst.
func _test_laser_lesson() -> void:
	var gs = root.get_node("GameState")
	gs.flags.clear()
	var mg = load("res://scenes/minigames/laser/laser.tscn").instantiate()
	root.add_child(mg)
	await process_frame
	var before: int = mg.pieces.size()
	var guard := 0
	while not mg.lesson and guard < 400:
		guard += 1
		if mg.pieces.is_empty():
			break
		var target: Vector2 = mg.first_target()
		if target == Vector2.INF:
			break
		mg.shoot_at(target)
		await process_frame
	_check(mg.pieces.size() > before, "Laser: Treffer erzeugen keine Fragmente")
	_check(mg.lesson, "Laser: Kessler-Lektion wurde nicht ausgelöst")
	await create_timer(mg.LESSON_TIME + 1.0).timeout
	_check(gs.flags.get("kessler_seen", false), "Laser: Flag kessler_seen nicht gesetzt")
	print("OK  Laser-Lektion (%d Teile nach %d Schüssen)" % [mg.pieces.size(), mg.shots])
	mg.queue_free()


## Prüft den Zerfall: groß → 3 sinnvolle Bauteile → je 3 blaue Splitter → Ende.
func _test_debris_split() -> void:
	for kind in ["panel", "stage", "vanguard"]:
		var big := Debris.make(kind, Vector2(500, 300), Vector2.ZERO)
		var parts := Debris.split(big)
		_check(parts.size() == 3, "%s: sollte in 3 Teile zerfallen" % kind)
		for part in parts:
			_check(part.level == 1 and part.kind != "shard", "%s: 1. Zerfall muss Bauteile liefern" % kind)
			var shards := Debris.split(part)
			_check(shards.size() == 3, "%s: 2. Zerfall sollte 3 Splitter liefern" % part.kind)
			for s in shards:
				_check(s.kind == "shard" and not Debris.can_split(s), "Splitter dürfen nicht weiter zerfallen")
	print("OK  Trümmer-Zerfall (groß → Bauteile → blaue Splitter)")


## Prüft das Netz: 3 Teile auf einmal fangen = 90 Punkte.
func _test_capture_combo() -> void:
	var mg = load("res://scenes/minigames/capture/capture.tscn").instantiate()
	root.add_child(mg)
	await process_frame
	mg.pieces.clear()
	for k in 3:
		mg.pieces.append({"pos": Vector2(600 + k * 30, 300), "vel": Vector2.ZERO, "r": 12.0,
			"rot": 0.0, "spin": 0.0, "seed": 0.0})
	mg.throw_at(Vector2(630, 300))
	await create_timer(0.6).timeout
	_check(mg.score == 90, "Netz: 3er-Fang sollte 90 Punkte geben, war %d" % mg.score)
	_check(mg.nets_left == mg.NETS - 1, "Netz: Netzzähler falsch")
	print("OK  Netz-Kombo (%d Punkte)" % mg.score)
	mg.queue_free()
	await process_frame


## Spielt einen kompletten Durchlauf: Hub → alle Minispiele → Ending.
func _test_full_run() -> void:
	var gs = root.get_node("GameState")
	gs.reset()
	change_scene_to_file("res://scenes/hub/hub.tscn")
	await create_timer(0.3).timeout
	var hub = current_scene
	_check(hub != null and hub.name == "Hub", "Hub wurde nicht geladen")
	for id in gs.TASK_ORDER:
		hub.player_pos = hub.ROOMS[id].get_center()
		await create_timer(0.6).timeout
		_check(hub.in_minigame, "Minispiel '%s' startet nicht beim Betreten des Raums" % id)
		var mg = hub.game_layer.get_child(0) if hub.game_layer.get_child_count() > 0 else null
		if mg == null:
			return
		mg.finish(id != "leak")   # einmal absichtlich verlieren → Hüllenschaden
		await create_timer(2.0).timeout
	await create_timer(0.5).timeout
	_check(current_scene != null and current_scene.name == "Ending", "Nach allen Aufgaben kein Ending")
	_check(gs.hull == 100 - gs.FAIL_DAMAGE, "Hüllenschaden falsch: %d" % gs.hull)
	print("OK  Kompletter Durchlauf (Hülle %d %%)" % gs.hull)


# --- Story (Visual Novel) -----------------------------------------------------

func _story() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://data/story.json"))


## Alle Wege durch den Entscheidungsbaum: [[Auswahl-Indizes], Ende, Minispiele].
func _story_paths(st: Dictionary) -> Array:
	var out: Array = []
	var stack: Array = [["START", [], []]]
	while not stack.is_empty():
		var item: Array = stack.pop_back()
		var id: String = item[0]
		var picks: Array = item[1]
		var games: Array = item[2].duplicate()
		var node: Dictionary = st.nodes[id]
		for l in node.lines:
			if l.who == "game":
				games.append(l.id)
		if node.has("ending"):
			out.append([picks, node.ending, games])
		elif node.has("goto"):
			stack.append([node.goto, picks, games])
		else:
			for i in node.choices.size():
				stack.append([node.choices[i].goto, picks + [i], games])
	return out


## Prüft den Baum: alle Ziele existieren, jede Entscheidung hat 2 Antworten,
## jedes Ende hat Text und JEDER Weg enthält mindestens ein Minispiel.
func _test_story_graph() -> void:
	var st := _story()
	_check(st.nodes.has(st.start), "Story: Start-Knoten fehlt")
	for id in st.nodes:
		var n: Dictionary = st.nodes[id]
		if n.has("choices"):
			_check(n.choices.size() == 2, "Story: %s hat nicht genau 2 Antworten" % id)
			for c in n.choices:
				_check(st.nodes.has(c.goto), "Story: Ziel fehlt %s → %s" % [id, c.goto])
		elif n.has("goto"):
			_check(st.nodes.has(n.goto), "Story: Ziel fehlt %s → %s" % [id, n.goto])
		elif n.has("ending"):
			_check(st.endings.has(n.ending), "Story: Ende %s fehlt (%s)" % [n.ending, id])
		else:
			_check(false, "Story: %s führt nirgendwohin" % id)
		for l in n.lines:
			if l.who == "game":
				var path := "res://scenes/minigames/%s/%s.tscn" % [l.id, l.id]
				_check(ResourceLoader.exists(path), "Story: Minispiel fehlt " + path)
	var paths := _story_paths(st)
	var no_game := paths.filter(func(p): return p[2].is_empty())
	_check(no_game.is_empty(), "Story: %d Wege ohne Minispiel" % no_game.size())
	for e in st.endings:
		_check(not st.endings[e].paragraphs.is_empty(), "Story: Ende %s hat keinen Text" % e)
	print("OK  Story-Baum (%d Knoten, %d Wege, %d Enden, jeder Weg mit Minispiel)" % [st.nodes.size(), paths.size(), st.endings.size()])


## Spielt JEDEN Weg einmal komplett durch (Minispiele übersprungen).
func _test_story_paths() -> void:
	var st := _story()
	var reached := {}
	for p in _story_paths(st):
		var s = load("res://scenes/story/story.tscn").instantiate()
		s.autoplay_active = true
		s.skip_minigames = true
		s.autoplay = p[0].duplicate()
		root.add_child(s)
		await process_frame
		await s.play_from(st.start)
		_check(s.finished_ending == p[1], "Story: Weg %s endet bei %s statt %s" % [str(p[0]), s.finished_ending, p[1]])
		reached[p[1]] = true
		s.queue_free()
		await process_frame
	_check(reached.size() == st.endings.size(), "Story: nicht alle Enden erreichbar")
	print("OK  Story: alle Wege durchgespielt, %d Enden erreicht" % reached.size())


## Minispiel läuft in der Story mit festem 16:9-Feld und Klicks kommen richtig an.
## (Nur headless aussagekräftig – mit echtem Fenster nimmt Godot die echte Mausposition.)
func _test_story_minigame() -> void:
	var s = load("res://scenes/story/story.tscn").instantiate()
	s.autoplay_active = true
	root.add_child(s)
	await process_frame
	s._run_minigame("leak")
	for i in 10:
		await process_frame
	var mg = s._game_vp.get_child(0) if s._game_vp.get_child_count() > 0 else null
	_check(mg != null, "Story: Minispiel wurde nicht gestartet")
	if mg == null:
		return
	mg.holes.clear()
	mg.holes.append({"pos": Vector2(400, 300), "age": 0.0})
	var k: float = s._game_box.size.x / 1280.0
	# logische Koordinate → Fenster-Koordinate (wegen Stretch/Skalierung)
	var screen: Vector2 = root.get_final_transform() * (s._game_box.global_position + Vector2(400, 300) * k)
	var mv := InputEventMouseMotion.new()
	mv.position = screen
	mv.global_position = screen
	Input.parse_input_event(mv)
	await process_frame
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
		ev.position = screen
		ev.global_position = screen
		Input.parse_input_event(ev)
		await process_frame
	var still_there: bool = mg.holes.any(func(h): return h.pos == Vector2(400, 300))
	_check(not still_there, "Story: Klick im Minispiel trifft nicht (Koordinaten falsch)")
	mg.finish(true)
	for i in 20:
		await process_frame
	_check(not s._game_holder.visible, "Story: nach dem Minispiel geht es nicht weiter")
	print("OK  Story: Minispiel eingebettet, Klicks treffen")
	s.queue_free()
	await process_frame


## Minispiel verloren → man bleibt auf seinem Weg (US-04), S.E.P.P. kommentiert nur.
func _test_story_lose_keeps_path() -> void:
	var st := _story()
	for p in _story_paths(st):
		if p[2].is_empty():
			continue
		var s = load("res://scenes/story/story.tscn").instantiate()
		s.autoplay_active = true
		s.skip_minigames = true
		for g in p[2]:
			s.fake_results[g] = false
		s.autoplay = p[0].duplicate()
		root.add_child(s)
		await process_frame
		await s.play_from(st.start)
		_check(s.finished_ending == p[1], "Story: verlorenes Minispiel ändert den Weg %s" % str(p[0]))
		s.queue_free()
		await process_frame
	print("OK  Story: verlorene Minispiele ändern keinen Weg")


## Regeln aus dem Feedback: erstes Minispiel nach der 2. Entscheidung, 1–3 pro Weg, keines doppelt.
func _test_minigame_rules() -> void:
	var st := _story()
	var bad := 0
	for p in _story_paths(st):
		var games: Array = p[2]
		var unique := {}
		for g in games:
			unique[g] = true
		if games.size() < 1 or games.size() > 3 or unique.size() != games.size():
			bad += 1
	# erstes Spiel frühestens nach der 2. Entscheidung: die Ergebnisse der 1. Entscheidung haben kein Spiel
	for c in st.nodes[st.start].choices:
		for l in st.nodes[c.goto].lines:
			_check(l.who != "game", "Minispiel schon nach der 1. Entscheidung (%s)" % c.goto)
	for id in st.nodes:
		for l in st.nodes[id].lines:
			if l.who == "game":
				_check(Games.LIST.any(func(g): return g.id == l.id), "Story nutzt aussortiertes Minispiel %s" % l.id)
	_check(bad == 0, "%d Wege verletzen die Minispiel-Regeln (1–3, keines doppelt)" % bad)
	print("OK  Minispiel-Regeln (1–3 pro Weg, keines doppelt, nicht vor der 2. Entscheidung)")


## Tester-Tasten: G gewinnt, V verliert jedes Minispiel sofort.
func _test_tester_keys() -> void:
	for key in [KEY_G, KEY_V]:
		for g in Games.LIST:
			var mg = load(Games.scene_path(g.id)).instantiate()
			root.add_child(mg)
			await process_frame
			var got := []
			mg.finished.connect(func(ok): got.append(ok))
			var ev := InputEventKey.new()
			ev.keycode = key
			ev.pressed = true
			Input.parse_input_event(ev)
			await process_frame
			await process_frame
			_check(got.size() == 1 and got[0] == (key == KEY_G), "Tester-Taste %s wirkt nicht in %s" % [OS.get_keycode_string(key), g.id])
			mg.queue_free()
			await process_frame
	print("OK  Tester-Tasten G/V in allen %d Minispielen" % Games.LIST.size())


func _check(cond: bool, msg: String) -> void:
	if not cond:
		failures.append(msg)
		push_error(msg)
