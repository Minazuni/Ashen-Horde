extends CanvasLayer
## Indicateur de performances, partout dans le jeu (menu, chargement, partie).
## Touche 3 (ou 3 du pavé numérique) : afficher / masquer. Le choix est sauvegardé.
## Images par seconde, temps d'image (moyen et pire de la dernière seconde),
## temps de calcul et de physique, rendu (appels de dessin, objets, triangles),
## mémoire vidéo, nœuds et ennemis en vie, plus un graphique des 120 dernières images.

const UI := preload("res://scripts/ui_style.gd")
const HISTORY := 120
## Seuils de couleur des images par seconde.
const GOOD_FPS := 55.0
const OK_FPS := 30.0
const GOOD := Color(0.55, 0.85, 0.45)
const WARN := Color(0.95, 0.75, 0.3)
const BAD := Color(0.95, 0.35, 0.25)

var _panel: PanelContainer
var _fps_label: Label
var _details: Label
var _graph: Graph
var _frames := PackedFloat32Array()
var _refresh := 0.0


## Graphique des temps d'image : une barre par image, lignes à 60 et 30 i/s.
class Graph extends Control:
	var frames: PackedFloat32Array
	const MAX_MS := 50.0

	func _draw() -> void:
		var w := size.x
		var h := size.y
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.35))
		for line in [[1000.0 / 60.0, GOOD], [1000.0 / 30.0, WARN]]:
			var y: float = h - h * minf(line[0] / MAX_MS, 1.0)
			draw_line(Vector2(0, y), Vector2(w, y), Color(line[1], 0.35), 1.0)
		var n := frames.size()
		if n == 0:
			return
		var bw := w / float(HISTORY)
		for i in n:
			var ms := frames[i]
			var bh := h * minf(ms / MAX_MS, 1.0)
			var fps := 1000.0 / maxf(ms, 0.001)
			var col := GOOD if fps >= GOOD_FPS else (WARN if fps >= OK_FPS else BAD)
			var x := w - (n - i) * bw
			draw_rect(Rect2(x, h - bh, maxf(bw - 0.5, 1.0), bh), col)


func _ready() -> void:
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	var forced := "--perf-overlay" in OS.get_cmdline_user_args()
	_panel.visible = forced or bool(GameData.data.get("perf_overlay", false))


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	var code := key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode
	if code != KEY_3 and code != KEY_KP_3:
		return
	# Pas pendant la saisie d'un texte (nom en jeu, adresse du serveur…).
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit:
		return
	# (Le choix d'une touche dans les paramètres consomme la touche avant d'arriver ici.)
	if key.ctrl_pressed or key.alt_pressed or key.meta_pressed:
		return
	toggle()


func toggle() -> void:
	_panel.visible = not _panel.visible
	_frames.clear()
	GameData.data["perf_overlay"] = _panel.visible
	GameData.save_data()


func _process(delta: float) -> void:
	if not _panel.visible:
		return
	_frames.append(delta * 1000.0)
	if _frames.size() > HISTORY:
		_frames = _frames.slice(_frames.size() - HISTORY)
	_graph.frames = _frames
	_graph.queue_redraw()
	_refresh -= delta
	if _refresh > 0.0:
		return
	_refresh = 0.25
	_update_text()


func _update_text() -> void:
	var fps := Engine.get_frames_per_second()
	_fps_label.text = "%d i/s" % fps
	_fps_label.add_theme_color_override("font_color", GOOD if fps >= GOOD_FPS else (WARN if fps >= OK_FPS else BAD))
	# Moyenne et pire temps d'image sur la dernière seconde environ.
	var recent := _frames.slice(maxi(0, _frames.size() - 60))
	var total := 0.0
	var worst := 0.0
	for ms in recent:
		total += ms
		worst = maxf(worst, ms)
	var avg := total / maxf(recent.size(), 1.0)
	var enemies := get_tree().get_node_count_in_group("enemies")
	var lines := PackedStringArray([
		"Image       %5.1f ms   (pire %5.1f)" % [avg, worst],
		"Calcul      %5.1f ms" % (Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0),
		"Physique    %5.1f ms" % (Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0),
		"Dessins     %5d" % Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		"Objets      %5d" % Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
		"Triangles   %5.0fk" % (Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000.0),
		"Mém. vidéo  %5.0f Mo" % (Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0),
		"Nœuds       %5d" % Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
	])
	if enemies > 0:
		lines.append("Ennemis     %5d" % enemies)
	lines.append("Graphismes  %s" % GameData.GRAPHICS_LEVELS[GameData.graphics_quality()])
	_details.text = "\n".join(lines)


func _build() -> void:
	_panel = PanelContainer.new()
	var style := UI.box_style(Color(0.03, 0.03, 0.04, 0.78), Color(UI.BRONZE, 0.7))
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 8
	style.content_margin_bottom = 10
	_panel.add_theme_stylebox_override("panel", style)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_panel)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
	_panel.offset_left = 12
	_panel.offset_top = -130
	_panel.grow_vertical = Control.GROW_DIRECTION_BOTH

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(box)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	box.add_child(head)
	_fps_label = UI.label("— i/s", 22, GOOD)
	_fps_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_fps_label)
	var hint := UI.label("[3] masquer", 11, UI.BONE_DIM)
	hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(hint)

	_graph = Graph.new()
	_graph.custom_minimum_size = Vector2(230, 44)
	_graph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_graph)

	_details = UI.label("", 12, UI.BONE)
	# Police à chasse fixe : les colonnes restent alignées.
	var mono := SystemFont.new()
	mono.font_names = PackedStringArray(["Consolas", "Cascadia Mono", "Courier New", "monospace"])
	_details.add_theme_font_override("font", mono)
	_details.add_theme_constant_override("outline_size", 3)
	box.add_child(_details)
	for c in [_panel, box, head]:
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
