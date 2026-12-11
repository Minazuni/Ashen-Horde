extends CanvasLayer
## Indicateur de performances, partout dans le jeu (menu, chargement, partie).
## Touche 3 (ou 3 du pavé numérique) : masqué -> compact -> détaillé -> masqué.
## Le mode est sauvegardé.
##   Compact : images par seconde, temps d'image (moyen et pire de la dernière seconde),
##   rendu (appels de dessin, objets, triangles), mémoire vidéo, nœuds, ennemis,
##   plus un graphique des 120 dernières images.
##   Détaillé : allume le profileur (Prof) et montre où passe le temps de l'image :
##   barre découpée (scripts, physique, rendu, attente), temps GPU, et les systèmes
##   du jeu les plus coûteux. F9 : enregistrer / arrêter, puis export CSV + JSON +
##   rapport classé (le chemin s'affiche).

const UI := preload("res://scripts/ui_style.gd")
const HISTORY := 120
## Seuils de couleur des images par seconde.
const GOOD_FPS := 55.0
const OK_FPS := 30.0
const GOOD := Color(0.55, 0.85, 0.45)
const WARN := Color(0.95, 0.75, 0.3)
const BAD := Color(0.95, 0.35, 0.25)
const HIDDEN := 0
const COMPACT := 1
const DETAILED := 2
## Morceaux de la barre d'image : clé de Prof.smooth, libellé court, couleur.
const PARTS := [
	["scripts_physique", "scripts phys.", Color(0.95, 0.55, 0.25)],
	["phys_moteur", "moteur phys.", Color(0.85, 0.35, 0.3)],
	["scripts_image", "scripts image", Color(0.95, 0.8, 0.3)],
	["fin_image", "fin d'image", Color(0.6, 0.75, 0.4)],
	["rendu_cpu", "rendu CPU", Color(0.4, 0.65, 0.95)],
	["rendu_attente_gpu", "attente GPU", Color(0.7, 0.45, 0.95)],
	["attente", "attente", Color(0.45, 0.45, 0.5)],
]
const TOP := 8

var mode := HIDDEN
var _panel: PanelContainer
var _fps_label: Label
var _hint: Label
var _details: Label
var _graph: Graph
var _split: SplitBar
var _profile: Label
var _rec_label: Label
var _frames := PackedFloat32Array()
var _refresh := 0.0
var _message_time := 0.0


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


## Barre de l'image découpée par poste (échelle : 33 ms = toute la largeur), et GPU dessous.
class SplitBar extends Control:
	var values: Array = []   # [ms, couleur]
	var gpu := 0.0
	const FULL_MS := 1000.0 / 30.0

	func _draw() -> void:
		var w := size.x
		var bar_h := size.y * 0.6
		draw_rect(Rect2(0, 0, w, bar_h), Color(0, 0, 0, 0.35))
		var x := 0.0
		for v in values:
			var bw := w * float(v[0]) / FULL_MS
			if x + bw > w:
				bw = w - x
			if bw > 0.0:
				draw_rect(Rect2(x, 0, bw, bar_h), v[1])
			x += bw
		var x60 := w * (1000.0 / 60.0) / FULL_MS
		draw_line(Vector2(x60, 0), Vector2(x60, size.y), Color(GOOD, 0.8), 1.0)
		var gy := bar_h + 2.0
		draw_rect(Rect2(0, gy, minf(w * gpu / FULL_MS, w), size.y - gy), Color(0.55, 0.3, 0.8))


func _ready() -> void:
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	var saved = GameData.data.get("perf_overlay", 0)
	var m := int(saved) if not saved is bool else (COMPACT if saved else HIDDEN)
	if "--perf-overlay" in OS.get_cmdline_user_args():
		m = maxi(m, COMPACT)
	if "--perf-detail" in OS.get_cmdline_user_args():
		m = DETAILED
	_set_mode(m)
	Prof.exported.connect(_on_exported)
	Prof.recording_changed.connect(func(_on: bool) -> void: _update_rec())


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	var code := key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode
	if code == KEY_F9 and mode == DETAILED:
		if Prof.recording:
			Prof.stop_recording()
		else:
			Prof.start_recording()
		get_viewport().set_input_as_handled()
		return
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


## Passe au mode suivant : masqué -> compact -> détaillé -> masqué.
func toggle() -> void:
	_set_mode((mode + 1) % 3)
	GameData.data["perf_overlay"] = mode
	GameData.save_data()


func _set_mode(m: int) -> void:
	mode = m
	_panel.visible = mode != HIDDEN
	_split.visible = mode == DETAILED
	_profile.visible = mode == DETAILED
	_frames.clear()
	# Le profileur ne tourne qu'en mode détaillé (ou s'il enregistre déjà, --prof).
	if mode == DETAILED:
		Prof.set_enabled(true)
	elif not Prof.recording:
		Prof.set_enabled(false)
	_hint.text = "[3] masquer · [F9] enregistrer" if mode == DETAILED else "[3] détails"
	_update_rec()


func _process(delta: float) -> void:
	if mode == HIDDEN:
		return
	_frames.append(delta * 1000.0)
	if _frames.size() > HISTORY:
		_frames = _frames.slice(_frames.size() - HISTORY)
	_graph.frames = _frames
	_graph.queue_redraw()
	if _message_time > 0.0:
		_message_time -= delta
		if _message_time <= 0.0:
			_update_rec()
	_refresh -= delta
	if _refresh > 0.0:
		return
	_refresh = 0.25
	_update_text()
	if mode == DETAILED:
		_update_profile()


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
		"Dessins     %5d" % Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		"Objets      %5d" % Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
		"Triangles   %5.0fk" % (Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000.0),
		"Mém. vidéo  %5.0f Mo" % (Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0),
		"Nœuds       %5d" % Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
	])
	if mode == COMPACT:
		# Moniteurs du moteur : le pire temps de la dernière seconde, pas celui de l'image.
		lines.insert(1, "Physique    %5.1f ms (pire/s)" % (Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0))
		lines.insert(1, "Calcul      %5.1f ms (pire/s)" % (Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0))
	if enemies > 0:
		lines.append("Ennemis     %5d" % enemies)
	if mode == DETAILED:
		var proj := int(Prof.last.get("projectiles_n", 0))
		if proj > 0:
			lines.append("Projectiles %5d" % proj)
	lines.append("Graphismes  %s" % GameData.GRAPHICS_LEVELS[GameData.graphics_quality()])
	_details.text = "\n".join(lines)


func _update_profile() -> void:
	var s: Dictionary = Prof.smooth
	var vals := []
	for p in PARTS:
		vals.append([float(s.get(p[0], 0.0)), p[2]])
	_split.values = vals
	var gpu := float(s.get("gpu", 0.0))
	_split.gpu = gpu
	_split.queue_redraw()
	var busy := float(s.get("image", 0.0)) - float(s.get("attente", 0.0)) - float(s.get("rendu_attente_gpu", 0.0))
	var lines := PackedStringArray()
	var legend := PackedStringArray()
	for p in PARTS:
		legend.append("%s %.1f" % [p[1], float(s.get(p[0], 0.0))])
	lines.append(" · ".join(legend.slice(0, 3)))
	lines.append(" · ".join(legend.slice(3, 5)))
	lines.append(" · ".join(legend.slice(5)))
	lines.append("GPU %.1f ms  CPU occupé %.1f ms -> limité par le %s" % [
		gpu, busy, "GPU" if gpu > busy else "processeur"])
	lines.append("")
	# Systèmes du jeu et postes du moteur, du plus coûteux au moins coûteux.
	var items := []
	for k in Prof.section_keys([s]):
		if k == "attente" or k == "rendu_attente_gpu":
			continue
		var v := float(s.get(k, 0.0))
		if v >= 0.01:
			items.append([v, k])
	items.sort_custom(func(a, b): return a[0] > b[0])
	for it in items.slice(0, TOP):
		var bar := "█".repeat(mini(int(it[0] / 0.5), 20))
		lines.append("%5.2f %-40s %s" % [it[0], Prof.label_of(it[1]).left(40), bar])
	_profile.text = "\n".join(lines)


func _update_rec() -> void:
	if _rec_label == null or _message_time > 0.0:
		return
	_rec_label.visible = Prof.recording
	_rec_label.text = "● ENREGISTREMENT (F9 pour arrêter)"
	_rec_label.add_theme_color_override("font_color", BAD)


func _on_exported(paths: Dictionary) -> void:
	_rec_label.visible = true
	_rec_label.text = "Profil enregistré :\n%s" % paths.get("rapport", "")
	_rec_label.add_theme_color_override("font_color", GOOD)
	_message_time = 8.0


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
	_hint = UI.label("[3] masquer", 11, UI.BONE_DIM)
	_hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(_hint)

	_graph = Graph.new()
	_graph.custom_minimum_size = Vector2(230, 44)
	_graph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_graph)

	# Police à chasse fixe : les colonnes restent alignées.
	var mono := SystemFont.new()
	mono.font_names = PackedStringArray(["Consolas", "Cascadia Mono", "Courier New", "monospace"])

	_details = UI.label("", 12, UI.BONE)
	_details.add_theme_font_override("font", mono)
	_details.add_theme_constant_override("outline_size", 3)
	box.add_child(_details)

	_split = SplitBar.new()
	_split.custom_minimum_size = Vector2(230, 18)
	_split.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_split)

	_profile = UI.label("", 11, UI.BONE)
	_profile.add_theme_font_override("font", mono)
	_profile.add_theme_constant_override("outline_size", 3)
	box.add_child(_profile)

	_rec_label = UI.label("", 12, BAD)
	_rec_label.visible = false
	box.add_child(_rec_label)
	for c in [_panel, box, head, _details, _profile, _rec_label]:
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
