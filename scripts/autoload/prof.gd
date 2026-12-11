extends Node
## Profileur : dit où passe le temps de chaque image.
##
## Découpe chaque image (du temps réel, de bout en bout) en postes :
##   - scripts de physique (par système), moteur physique ;
##   - scripts d'image (par système) ;
##   - fin d'image (appels différés, suppressions de nœuds, dessin du HUD) ;
##   - rendu côté processeur, attente (synchro verticale, GPU, entrées) ;
## et relève le temps GPU, les appels de dessin, le nombre d'ennemis, de projectiles…
##
## Mesure d'un système (les sections s'imbriquent : chaque poste ne compte que son
## temps propre, sans celui des sections ouvertes à l'intérieur) :
##     var t := Prof.t()
##     ...travail...
##     Prof.add(&"ennemis", t)
## Éteint, `t()` renvoie 0 et `add()` ne fait rien : presque gratuit.
##
## Enregistrement (une ligne par image) puis export CSV + JSON + rapport texte classé :
##   - en jeu : touche 3 jusqu'au mode « détaillé », puis F9 pour démarrer / arrêter ;
##   - en ligne de commande : -- --prof [--prof-warmup=4] [--prof-out=<dossier>]
##     (export automatique à la sortie ; avec --late, à la fin du banc d'essai).
## Les fichiers vont dans user://profils/ (ou --prof-out), le chemin est affiché.

signal recording_changed(on: bool)
signal exported(paths: Dictionary)

## Postes connus, dans l'ordre du rapport : identifiant -> libellé.
const LABELS := {
	&"spawner": "Apparitions (spawner) : reste",
	&"spawner_instanciation": "Apparitions : instanciation de la scène",
	&"spawner_ajout": "Apparitions : réglage + ajout à l'arbre",
	&"spawner_grille": "Apparitions : grille d'espacement",
	&"spawner_etats": "Apparitions : états (brûlure, poison…)",
	&"spawner_recyclage": "Apparitions : recyclage des traînards",
	&"spawner_file": "Apparitions : file d'attente (hors création)",
	&"spawner_cells": "Apparitions : directions par case (ancien chemin)",
	&"terrain_cache": "Sol : remplissage du cache de hauteurs",
	&"horde_boucle": "Horde : boucle centrale (déplacement)",
	&"horde_grille": "Horde : grille de masse",
	&"horde_cells": "Horde : directions par case",
	&"horde_obstacles": "Horde : grille des obstacles du décor",
	&"ennemis": "Ennemis : IA (reste)",
	&"ennemis_separation": "Ennemis : espacement entre voisins",
	&"ennemis_move_and_slide": "Ennemis : move_and_slide (physique)",
	&"ennemis_anim": "Ennemis : animation",
	&"rendu_ennemis": "Ennemis : envoi au GPU (MultiMesh)",
	&"boss": "Boss",
	&"projectiles": "Projectiles",
	&"armes": "Armes (attaque auto, orbites)",
	&"competences": "Compétences et équipement",
	&"joueur": "Joueur",
	&"augments": "Boucle de jeu et augments (main)",
	&"gemmes": "Gemmes et ramassables",
	&"dangers": "Dangers, événements, zones",
	&"decor": "Décor et météo",
	&"camera": "Caméra",
	&"hud": "Interface (HUD)",
	&"reseau": "Réseau (multijoueur)",
}
## Postes du moteur, calculés à chaque image.
const ENGINE_LABELS := {
	"phys_autres": "Autres scripts de physique",
	"phys_moteur": "Moteur physique (collisions, navigation)",
	"proc_autres": "Autres scripts d'image",
	"fin_image": "Fin d'image (différés, suppressions, dessin 2D)",
	"rendu_cpu": "Rendu : préparation côté processeur",
	"rendu_attente_gpu": "Rendu : attente du GPU",
	"attente": "Attente (synchro verticale, GPU, entrées)",
}
const COUNT_COLS := ["ennemis_n", "projectiles_n", "gemmes_n", "noeuds", "dessins", "objets",
		"triangles_k", "phys_actifs", "paires_collision", "vram_mo", "mem_mo"]

var on := false
var recording := false
var warmup := 3.0
var out_dir := "user://profils"
var label := "partie"

## Dernière image complète (ms par poste), lue par l'overlay.
var last := {}
## Moyenne glissante (~0,5 s) des postes, lue par l'overlay.
var smooth := {}

# Pile des sections ouvertes : temps des enfants à retrancher.
var _stack := PackedInt64Array()
var _acc := {}          # poste -> µs propres sur l'image en cours
var _calls := {}        # poste -> nombre d'appels
var _phys_measured := 0
var _proc_measured := 0
var _in_phys := false

# Repères de l'image en cours (µs).
var _frame_start := 0
var _phys_start := 0
var _phys_end := 0
var _phys_end_pending := false
var _proc_start := 0
var _proc_end := 0
var _pre_draw := 0
var _post_draw := 0
var _after_draw := false
var _phys_ticks := 0
var _f := {}            # postes du moteur sur l'image en cours

# Enregistrement.
var _rec_start := 0
var _rows: Array = []   # Array[Dictionary]
var _viewport_rid: RID
var _end_marker: Node


class EndMarker extends Node:
	var prof: Node
	func _physics_process(_d: float) -> void:
		prof._mark_phys_end()
	func _process(_d: float) -> void:
		prof._mark_proc_end()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = -2000000000
	process_physics_priority = -2000000000
	_end_marker = EndMarker.new()
	_end_marker.name = "End"
	_end_marker.prof = self
	_end_marker.process_mode = Node.PROCESS_MODE_ALWAYS
	_end_marker.process_priority = 2000000000
	_end_marker.process_physics_priority = 2000000000
	add_child(_end_marker)
	RenderingServer.frame_pre_draw.connect(_on_pre_draw)
	RenderingServer.frame_post_draw.connect(_on_post_draw)
	_viewport_rid = get_viewport().get_viewport_rid()
	for id in LABELS:
		var key: StringName = id
		Performance.add_custom_monitor("Profil/" + LABELS[id], func() -> float: return smooth.get(key, 0.0))
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a.begins_with("--prof-warmup="):
			warmup = float(a.substr(14))
		elif a.begins_with("--prof-out="):
			out_dir = a.substr(11)
		elif a.begins_with("--prof-label="):
			label = a.substr(13)
	if "--late" in args:
		label = "fin_de_partie"
		warmup = 4.0 if not _has_arg(args, "--prof-warmup=") else warmup
	elif _has_arg(args, "--horde="):
		label = "horde_" + Array(args).filter(func(x): return x.begins_with("--horde="))[0].substr(8)
	elif "--stress" in args:
		label = "stress"
	if "--prof" in args:
		set_enabled(true)
		start_recording()


static func _has_arg(args: PackedStringArray, prefix: String) -> bool:
	for a in args:
		if a.begins_with(prefix):
			return true
	return false


func set_enabled(v: bool) -> void:
	if on == v:
		return
	on = v
	_stack.clear()
	_acc.clear()
	_calls.clear()
	RenderingServer.viewport_set_measure_render_time(_viewport_rid, v)
	if not v and recording:
		stop_recording()


## Début d'une section (0 si le profileur est éteint).
func t() -> int:
	if not on:
		return 0
	_stack.append(0)
	return Time.get_ticks_usec()


## Fin d'une section ouverte par `t()` : compte son temps propre dans `section`.
func add(section: StringName, start: int) -> void:
	if start == 0:
		return
	var dt := Time.get_ticks_usec() - start
	var n := _stack.size()
	if n == 0:
		return
	var children := _stack[n - 1]
	_stack.resize(n - 1)
	if n >= 2:
		_stack[n - 2] += dt
	else:
		# Section de premier niveau : comptée dans la phase en cours.
		if _in_phys:
			_phys_measured += dt
		else:
			_proc_measured += dt
	_acc[section] = _acc.get(section, 0) + dt - children
	_calls[section] = _calls.get(section, 0) + 1


# ---------- repères de l'image ----------

func _physics_process(_d: float) -> void:
	if not on:
		return
	var now := Time.get_ticks_usec()
	_close_draw_tail(now)
	if _phys_end_pending:
		_f.phys_moteur = _f.get("phys_moteur", 0) + now - _phys_end
		_phys_end_pending = false
	_phys_start = now
	_in_phys = true
	_phys_ticks += 1


func _mark_phys_end() -> void:
	if not on:
		return
	var now := Time.get_ticks_usec()
	_f.phys_scripts = _f.get("phys_scripts", 0) + now - _phys_start
	_phys_end = now
	_phys_end_pending = true
	_in_phys = false


func _process(_d: float) -> void:
	if not on:
		return
	var now := Time.get_ticks_usec()
	_close_draw_tail(now)
	if _phys_end_pending:
		_f.phys_moteur = _f.get("phys_moteur", 0) + now - _phys_end
		_phys_end_pending = false
	_proc_start = now
	_in_phys = false


func _mark_proc_end() -> void:
	if not on:
		return
	var now := Time.get_ticks_usec()
	_f.proc_scripts = now - _proc_start
	_proc_end = now
	_finish_frame(now)


func _on_pre_draw() -> void:
	if not on:
		return
	_pre_draw = Time.get_ticks_usec()
	if _proc_end > 0:
		_f.fin_image = _pre_draw - _proc_end


func _on_post_draw() -> void:
	if not on:
		return
	_post_draw = Time.get_ticks_usec()
	if _pre_draw > 0:
		_f.rendu_cpu = _post_draw - _pre_draw
	_after_draw = true


## Temps entre la fin du rendu et le début de l'image suivante : attente.
func _close_draw_tail(now: int) -> void:
	if _after_draw:
		_f.attente = now - _post_draw
		_after_draw = false


## Image terminée (fin des scripts d'image) : de la fin de la précédente à maintenant.
func _finish_frame(now: int) -> void:
	if _frame_start == 0:
		_frame_start = now
		_reset_frame()
		return
	var total := now - _frame_start
	_frame_start = now
	var row := {}
	row["image"] = total / 1000.0
	row["ticks_physique"] = _phys_ticks
	var phys_scripts: int = _f.get("phys_scripts", 0)
	var proc_scripts: int = _f.get("proc_scripts", 0)
	for id in _acc:
		row[String(id)] = _acc[id] / 1000.0
	row["phys_autres"] = maxi(phys_scripts - _phys_measured, 0) / 1000.0
	row["proc_autres"] = maxi(proc_scripts - _proc_measured, 0) / 1000.0
	row["phys_moteur"] = _f.get("phys_moteur", 0) / 1000.0
	row["fin_image"] = _f.get("fin_image", 0) / 1000.0
	# Le rendu (entre les signaux pre/post draw) mêle la préparation des commandes
	# par le processeur et l'attente du GPU quand il est en retard.
	var rs_cpu := RenderingServer.viewport_get_measured_render_time_cpu(_viewport_rid) \
			+ RenderingServer.get_frame_setup_time_cpu()
	var render_wall: float = _f.get("rendu_cpu", 0) / 1000.0
	row["rendu_cpu"] = minf(rs_cpu, render_wall) if render_wall > 0.0 else 0.0
	row["rendu_attente_gpu"] = maxf(render_wall - rs_cpu, 0.0)
	row["attente"] = _f.get("attente", 0) / 1000.0
	var covered := phys_scripts + proc_scripts + int(_f.get("phys_moteur", 0)) + int(_f.get("fin_image", 0)) \
			+ int(_f.get("rendu_cpu", 0)) + int(_f.get("attente", 0))
	# Sans fenêtre (headless), pas de signal de rendu : le reste est mis en attente.
	row["attente"] += maxi(total - covered, 0) / 1000.0
	row["scripts_physique"] = phys_scripts / 1000.0
	row["scripts_image"] = proc_scripts / 1000.0
	row["gpu"] = RenderingServer.viewport_get_measured_render_time_gpu(_viewport_rid)
	row["rendu_cpu_rs"] = rs_cpu
	row["appels_ennemis"] = _calls.get(&"ennemis", 0)
	var tree := get_tree()
	row["ennemis_n"] = tree.get_node_count_in_group("enemies")
	var sys := tree.get_first_node_in_group("projectile_system")
	row["projectiles_n"] = tree.get_node_count_in_group("projectiles") + (sys.active_count() if sys else 0)
	row["gemmes_n"] = tree.get_node_count_in_group("gems")
	row["noeuds"] = Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	row["dessins"] = Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	row["objets"] = Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)
	row["triangles_k"] = Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000.0
	row["phys_actifs"] = Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS)
	row["paires_collision"] = Performance.get_monitor(Performance.PHYSICS_3D_COLLISION_PAIRS)
	row["vram_mo"] = Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0
	row["mem_mo"] = Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
	last = row
	for k in row:
		var v := float(row[k])
		smooth[k] = lerpf(float(smooth.get(k, v)), v, 0.1)
	if recording:
		row["t"] = (now - _rec_start) / 1000000.0
		_rows.append(row)
	_reset_frame()


func _reset_frame() -> void:
	_acc.clear()
	_calls.clear()
	_f = {}
	_phys_measured = 0
	_proc_measured = 0
	_phys_ticks = 0


# ---------- enregistrement et export ----------

func start_recording() -> void:
	set_enabled(true)
	_rows.clear()
	_rec_start = Time.get_ticks_usec()
	recording = true
	print("PROF enregistrement démarré (%s)" % label)
	recording_changed.emit(true)


## Arrête l'enregistrement et écrit les fichiers. Renvoie leurs chemins.
func stop_recording() -> Dictionary:
	if not recording:
		return {}
	recording = false
	recording_changed.emit(false)
	var paths := export_rows(_rows, label)
	_rows.clear()
	exported.emit(paths)
	return paths


func _exit_tree() -> void:
	if recording:
		stop_recording()
	# Détache tout ce que le moteur pourrait encore appeler après la libération du nœud.
	RenderingServer.frame_pre_draw.disconnect(_on_pre_draw)
	RenderingServer.frame_post_draw.disconnect(_on_post_draw)
	for id in LABELS:
		var mid: String = "Profil/" + LABELS[id]
		if Performance.has_custom_monitor(mid):
			Performance.remove_custom_monitor(mid)


## Postes du rapport (dans l'ordre : systèmes du jeu puis moteur).
static func section_keys(rows: Array) -> Array:
	var keys := []
	for id in LABELS:
		keys.append(String(id))
	for r in rows:
		for k in r:
			if not keys.has(k) and not ENGINE_LABELS.has(k) and not _is_meta(k):
				keys.append(k)
	for k in ENGINE_LABELS:
		keys.append(k)
	return keys


static func _is_meta(k: String) -> bool:
	return k in ["t", "image", "ticks_physique", "scripts_physique", "scripts_image", "gpu",
			"rendu_cpu_rs", "appels_ennemis"] or k in COUNT_COLS


static func label_of(k: String) -> String:
	if LABELS.has(StringName(k)):
		return LABELS[StringName(k)]
	return ENGINE_LABELS.get(k, k)


static func _stats(values: PackedFloat32Array) -> Dictionary:
	if values.is_empty():
		return {"moy": 0.0, "p50": 0.0, "p95": 0.0, "p99": 0.0, "max": 0.0}
	var total := 0.0
	for v in values:
		total += v
	var s := values.duplicate()
	s.sort()
	var n := s.size()
	return {
		"moy": total / n,
		"p50": s[int(n * 0.5)],
		"p95": s[mini(int(n * 0.95), n - 1)],
		"p99": s[mini(int(n * 0.99), n - 1)],
		"max": s[n - 1],
	}


func export_rows(rows: Array, name: String) -> Dictionary:
	var dir := out_dir
	if dir.begins_with("user://") or dir.begins_with("res://"):
		dir = ProjectSettings.globalize_path(dir)
	DirAccess.make_dir_recursive_absolute(dir)
	var stamp := Time.get_datetime_string_from_system().replace(":", "").replace("T", "_").replace("-", "")
	var base := dir.path_join("%s_%s" % [stamp, name])
	var keys := section_keys(rows)
	var cols := ["t", "image", "ticks_physique", "scripts_physique", "scripts_image"] + keys \
			+ ["gpu", "rendu_cpu_rs", "appels_ennemis"] + COUNT_COLS
	# CSV : une ligne par image, en millisecondes (comptes pour les dernières colonnes).
	var csv := FileAccess.open(base + ".csv", FileAccess.WRITE)
	if csv:
		csv.store_line(",".join(cols))
		for r in rows:
			var line := PackedStringArray()
			for c in cols:
				line.append("%.3f" % float(r.get(c, 0.0)))
			csv.store_line(",".join(line))
		csv.close()
	var report := build_report(rows, name)
	var json := FileAccess.open(base + ".json", FileAccess.WRITE)
	if json:
		json.store_string(JSON.stringify(report, "  "))
		json.close()
	var txt := FileAccess.open(base + "_rapport.txt", FileAccess.WRITE)
	var text := report_text(report)
	if txt:
		txt.store_string(text)
		txt.close()
	print(text)
	var paths := {"csv": base + ".csv", "json": base + ".json", "rapport": base + "_rapport.txt"}
	print("PROF fichiers : %s" % paths.rapport.get_base_dir())
	return paths


## Synthèse : postes classés par temps moyen, pics, compteurs. Les `warmup`
## premières secondes sont écartées (chargement, apparition de la horde).
func build_report(all_rows: Array, name: String) -> Dictionary:
	var rows := []
	for r in all_rows:
		if float(r.get("t", 0.0)) >= warmup:
			rows.append(r)
	if rows.is_empty():
		rows = all_rows
	var n := rows.size()
	var frame := PackedFloat32Array()
	for r in rows:
		frame.append(r.image)
	var fs := _stats(frame)
	var duration := 0.0
	for v in frame:
		duration += v
	var keys := section_keys(rows)
	var postes := []
	for k in keys:
		var vals := PackedFloat32Array()
		for r in rows:
			vals.append(float(r.get(k, 0.0)))
		var st := _stats(vals)
		if st.max <= 0.0:
			continue
		st["poste"] = k
		st["libelle"] = label_of(k)
		st["part"] = st.moy / maxf(fs.moy, 0.0001)
		st["moteur"] = ENGINE_LABELS.has(k)
		postes.append(st)
	postes.sort_custom(func(a, b): return a.moy > b.moy)
	# Images lentes (> 1,5 × la médiane et > 20 ms) : quel poste les a fait déborder ?
	var spike_limit := maxf(fs.p50 * 1.5, 20.0)
	var spikes := 0
	var culprits := {}
	for r in rows:
		if r.image < spike_limit:
			continue
		spikes += 1
		var worst := ""
		var worst_v := -1.0
		for k in keys:
			if k == "attente":
				continue
			var v := float(r.get(k, 0.0))
			if v > worst_v:
				worst_v = v
				worst = k
		culprits[worst] = culprits.get(worst, 0) + 1
	var pics := []
	for k in culprits:
		pics.append({"poste": k, "libelle": label_of(k), "images": culprits[k]})
	pics.sort_custom(func(a, b): return a.images > b.images)
	var extra := {}
	for k in ["gpu", "rendu_cpu_rs", "scripts_physique", "scripts_image", "ticks_physique", "appels_ennemis"] + COUNT_COLS:
		var vals := PackedFloat32Array()
		for r in rows:
			vals.append(float(r.get(k, 0.0)))
		extra[k] = _stats(vals)
	var cpu_busy: float = fs.moy - _mean(rows, "attente") - _mean(rows, "rendu_attente_gpu")
	return {
		"nom": name,
		"date": Time.get_datetime_string_from_system(),
		"version": GameData.GAME_VERSION,
		"classe": GameData.selected_class,
		"qualite": GameData.GRAPHICS_LEVELS[GameData.graphics_quality()],
		"joueurs": Net.player_count() if Net.active else 1,
		"headless": DisplayServer.get_name() == "headless",
		"vsync": DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED if DisplayServer.get_name() != "headless" else false,
		"images": n,
		"duree_s": duration / 1000.0,
		"ecartees_s": warmup,
		"image_ms": fs,
		"fps_moyen": 1000.0 / maxf(fs.moy, 0.001),
		"cpu_occupe_ms": cpu_busy,
		"gpu_ms": extra.gpu.moy,
		"limite_par": "GPU" if extra.gpu.moy > cpu_busy else "processeur",
		"autres_godot": _other_godot_running(),
		"postes": postes,
		"images_lentes": {"seuil_ms": spike_limit, "nombre": spikes, "coupables": pics},
		"compteurs": extra,
	}


## Autres fenêtres de Godot ouvertes (Windows) : elles faussent la mesure.
static func _other_godot_running() -> int:
	if OS.get_name() != "Windows":
		return 0
	var out := []
	OS.execute("tasklist", ["/NH", "/FO", "CSV"], out)
	if out.is_empty():
		return 0
	var n := 0
	for line in String(out[0]).split("\n"):
		# Les lanceurs « _console » ne font que relayer la sortie d'un autre processus.
		var image := line.get_slice(",", 0).to_lower()
		if image.begins_with("\"godot") and not image.contains("console"):
			n += 1
	return maxi(n - 1, 0)  # sans compter le nôtre


static func _mean(rows: Array, k: String) -> float:
	var total := 0.0
	for r in rows:
		total += float(r.get(k, 0.0))
	return total / maxf(rows.size(), 1)


static func report_text(rep: Dictionary) -> String:
	var L := PackedStringArray()
	L.append("PROF ==== Rapport de performances : %s (%s) ====" % [rep.nom, rep.date])
	L.append("PROF classe=%s qualité=%s joueurs=%d headless=%s vsync=%s" % [
		rep.classe, rep.qualite, rep.joueurs, rep.headless, rep.vsync])
	L.append("PROF %d images sur %.1f s (premières %.0f s écartées)" % [rep.images, rep.duree_s, rep.ecartees_s])
	var im: Dictionary = rep.image_ms
	L.append("PROF image : moyenne %.2f ms (%.0f i/s), médiane %.2f, p95 %.2f, p99 %.2f, pire %.2f" % [
		im.moy, rep.fps_moyen, im.p50, im.p95, im.p99, im.max])
	L.append("PROF processeur occupé %.2f ms, GPU %.2f ms -> limité par le %s" % [
		rep.cpu_occupe_ms, rep.gpu_ms, rep.limite_par])
	if int(rep.get("autres_godot", 0)) > 0:
		L.append("PROF ATTENTION : %d autre(s) instance(s) de Godot tournaient pendant la mesure (GPU et processeur partagés)" % rep.autres_godot)
	L.append("PROF")
	L.append("PROF  #  %-46s %7s %6s %7s %7s" % ["Poste", "moy ms", "part", "p95", "pire"])
	var i := 1
	for p in rep.postes:
		L.append("PROF %2d  %-46s %7.2f %5.1f%% %7.2f %7.2f" % [
			i, p.libelle, p.moy, p.part * 100.0, p.p95, p.max])
		i += 1
	var c: Dictionary = rep.compteurs
	L.append("PROF")
	L.append("PROF ennemis %.0f (max %.0f), projectiles %.0f (max %.0f), gemmes %.0f, nœuds %.0f" % [
		c.ennemis_n.moy, c.ennemis_n.max, c.projectiles_n.moy, c.projectiles_n.max, c.gemmes_n.moy, c.noeuds.moy])
	L.append("PROF dessins %.0f, objets %.0f, triangles %.0fk, corps physiques actifs %.0f, paires de collision %.0f" % [
		c.dessins.moy, c.objets.moy, c.triangles_k.moy, c.phys_actifs.moy, c.paires_collision.moy])
	L.append("PROF ticks de physique par image %.2f, mise à jour d'ennemis par image %.0f, mémoire vidéo %.0f Mo" % [
		c.ticks_physique.moy, c.appels_ennemis.moy, c.vram_mo.moy])
	var sp: Dictionary = rep.images_lentes
	L.append("PROF images lentes (> %.1f ms) : %d" % [sp.seuil_ms, sp.nombre])
	for p in sp.coupables.slice(0, 5):
		L.append("PROF    %-46s %d images" % [p.libelle, p.images])
	return "\n".join(L) + "\n"
