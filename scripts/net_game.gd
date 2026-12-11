extends Node
## Partie en multijoueur : ajouté par main.gd quand Net est actif.
## - envoie l'état du joueur local et affiche les alliés (remote_player.gd) ;
## - hôte : numérote les ennemis, annonce apparitions et morts, envoie leurs
##   positions 15 fois par seconde et applique les coups reçus des invités ;
## - invité : crée des copies des ennemis et du gardien, et envoie ses coups ;
## - relève des alliés à terre, fin de partie quand tout le groupe est tombé.

const RemotePlayer := preload("res://scripts/remote_player.gd")
const Explosion := preload("res://scripts/explosion.gd")
const Hazards := preload("res://scripts/hazards.gd")
const Elements := preload("res://scripts/elements.gd")
const STATE_INTERVAL := 1.0 / 20.0
const SNAPSHOT_INTERVAL := 1.0 / 15.0

var main: Node
var player: CharacterBody3D
var spawner: Node3D
var zones: Node
var hud: CanvasLayer

## Alliés : id réseau -> remote_player.gd.
var remotes := {}
## Ennemis (vrais chez l'hôte, copies chez l'invité) : numéro -> ennemi.
var enemies := {}
var _next_id := 1
var _spawned: Array = []
var _died := PackedInt32Array()
var _dmg_ids := PackedInt32Array()
var _dmg_amounts := PackedFloat32Array()
var _dmg_pushes := PackedVector3Array()
var _dmg_elems := PackedByteArray()
var _state_timer := 0.0
var _snapshot_timer := 0.0
var _check_timer := 0.0
var _ui_timer := 0.0
var _over := false
var _was_dead := false
var _allies_box: VBoxContainer
var _down_label: Label
var _down_bar: ProgressBar


func setup(main_node: Node) -> void:
	main = main_node
	player = main.get_node("Player")
	spawner = main.get_node("EnemySpawner")
	zones = main.get_node("ZoneManager")
	hud = main.get_node("HUD")


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Net.game = self
	player.global_position.x = zones._start_offset()  # côte à côte au départ
	for id in Net.players:
		if id != Net.my_id():
			_add_remote(id)
	if Net.is_host:
		spawner.enemy_spawned.connect(_on_host_enemy_spawned)
		zones.boss_spawned.connect(_on_host_boss_spawned)
	else:
		Net.request.rpc_id(1, "state", [])
	_build_ui()


func _exit_tree() -> void:
	if Net.game == self:
		Net.game = null


func _physics_process(delta: float) -> void:
	if get_tree().paused and not _over:
		return
	_state_timer -= delta
	if _state_timer <= 0.0:
		_state_timer = STATE_INTERVAL
		Net.player_state.rpc(player.net_state())
	if Net.is_host:
		_host_tick(delta)
	elif not _dmg_ids.is_empty():
		Net.damage.rpc_id(1, _dmg_ids, _dmg_amounts, _dmg_pushes, _dmg_elems)
		_dmg_ids = PackedInt32Array()
		_dmg_amounts = PackedFloat32Array()
		_dmg_pushes = PackedVector3Array()
		_dmg_elems = PackedByteArray()
	_revive_tick(delta)
	if player.is_dead != _was_dead:
		_was_dead = player.is_dead
		_down_label.visible = player.is_dead
		_down_bar.visible = false
	_ui_timer -= delta
	if _ui_timer <= 0.0:
		_ui_timer = 0.25
		_refresh_allies()


# ---------- joueurs ----------

func _add_remote(id: int) -> Node3D:
	if remotes.has(id):
		return remotes[id]
	var info: Dictionary = Net.players.get(id, {})
	var r := RemotePlayer.new()
	r.peer_id = id
	r.player_name = info.get("name", "Joueur")
	r.class_id = info.get("class", "knight")
	r.position = Vector3(0, -50, 0)
	main.add_child(r)
	remotes[id] = r
	return r


func on_player_state(id: int, data: Array) -> void:
	if not Net.players.has(id):
		return
	_add_remote(id).apply_state(data)


func on_peer_left(id: int, who: String) -> void:
	if remotes.has(id):
		remotes[id].queue_free()
		remotes.erase(id)
	hud.show_toast("%s a quitté la partie" % who)


## Effets d'un allié rejoués ici (tirs, coups d'épée, gestes, explosions).
func send_fx(kind: String, args: Array) -> void:
	Net.fx.rpc(kind, args)


func on_fx(id: int, kind: String, args: Array) -> void:
	var r: Node3D = remotes.get(id)
	if r == null or not is_instance_valid(r):
		return
	match kind:
		"shot":
			r.shot(args[0], args[1], args[2])
		"volley":
			for d in args[1]:
				r.shot(args[0], d, args[2])
		"slash":
			r.slash(args[0], args[1], args[2], args[3])
		"gesture":
			r.gesture(args[0], args[1])
		"boom":
			var fx := Explosion.new()
			fx.networked = false
			fx.color = args[1]
			fx.radius = args[2]
			fx.height_ratio = args[3]
			fx.opacity = args[4]
			fx.soft = args.size() > 5 and bool(args[5])
			fx.position = args[0]
			main.add_child(fx)


# ---------- ennemis : hôte ----------

func _register(enemy: Node3D) -> int:
	var id := _next_id
	_next_id += 1
	enemy.net_id = id
	enemies[id] = enemy
	enemy.died.connect(func(_e: Node3D) -> void: _died.append(id))
	return id


func _on_host_enemy_spawned(enemy: Node3D) -> void:
	var id := _register(enemy)
	_spawned.append(_enemy_info(id, enemy))


func _enemy_info(id: int, e: Node3D) -> Dictionary:
	return {"id": id, "k": e.kind, "p": e.global_position, "r": e.rotation.y, "hp": e.max_health,
		"s": e.move_speed, "d": e.contact_damage, "x": e.xp_value, "h": e.hit_height,
		"n": e.number_height, "spawning": e.spawn_time > 0.0}


func _on_host_boss_spawned(boss: Node3D) -> void:
	var id := _register(boss)
	send_event("boss", [_boss_info(id, boss)])


func _boss_info(id: int, b: Node3D) -> Dictionary:
	return {"id": id, "p": b.global_position, "hp": b.max_health, "d": b.contact_damage}


func _host_tick(delta: float) -> void:
	if not _spawned.is_empty():
		Net.enemies_spawned.rpc(_spawned)
		_spawned = []
	if not _died.is_empty():
		Net.enemies_died.rpc(_died)
		_died = PackedInt32Array()
	_snapshot_timer -= delta
	if _snapshot_timer <= 0.0:
		_snapshot_timer = SNAPSHOT_INTERVAL
		_send_snapshot()
	_check_timer -= delta
	if _check_timer <= 0.0:
		_check_timer = 0.5
		_check_party_down()


func _send_snapshot() -> void:
	var ids := PackedInt32Array()
	# Position au centimètre et cap en 1/10000 de radian, sur 16 bits chacun :
	# 8 octets par ennemi au lieu de 16 (l'arène tient dans ±327 m).
	var data := PackedByteArray()
	data.resize(enemies.size() * 9)
	var o := 0
	for id in enemies.keys():
		var e = enemies[id]
		if not is_instance_valid(e) or not e.is_in_group("enemies"):
			enemies.erase(id)
			continue
		var p: Vector3 = e.global_position
		ids.append(id)
		data.encode_s16(o, clampi(roundi(p.x * 100.0), -32768, 32767))
		data.encode_s16(o + 2, clampi(roundi(p.y * 100.0), -32768, 32767))
		data.encode_s16(o + 4, clampi(roundi(p.z * 100.0), -32768, 32767))
		data.encode_s16(o + 6, roundi(wrapf(e.rotation.y, -PI, PI) * 10000.0))
		data.encode_u8(o + 8, e.status_flags)
		o += 9
	data.resize(o)
	var boss_hp := -1.0
	if is_instance_valid(zones.boss) and zones.boss.health > 0.0:
		boss_hp = zones.boss.health
	Net.snapshot.rpc(ids, data, [zones.time_left, zones.zone, boss_hp])


## Coups portés par les invités : appliqués aux vrais ennemis.
func on_damage(ids: PackedInt32Array, amounts: PackedFloat32Array, pushes: PackedVector3Array,
		elems: PackedByteArray) -> void:
	for i in ids.size():
		var e = enemies.get(ids[i])
		if is_instance_valid(e) and e.health > 0.0:
			var element := ""
			if i < elems.size():
				element = Elements.element_from_code(int(elems[i]))
			e.take_damage(amounts[i], pushes[i], element)


func on_request(sender: int, kind: String, args: Array) -> void:
	match kind:
		"state":
			if not Net.is_host:
				return
			# Un invité vient d'arriver : liste complète des ennemis déjà là.
			var list := []
			for id in enemies:
				var e = enemies[id]
				if is_instance_valid(e) and e.is_in_group("enemies") and not e.is_in_group("bosses"):
					list.append(_enemy_info(id, e))
			if not list.is_empty():
				Net.enemies_spawned.rpc_id(sender, list)
			if is_instance_valid(zones.boss) and zones.boss.is_in_group("enemies"):
				Net.event.rpc_id(sender, "boss", [_boss_info(zones.boss.net_id, zones.boss)])
		"portal":
			if Net.is_host:
				zones._enter_portal()
		"revive":
			if player.is_dead:
				player.revive_at(0.5)
				hud.show_toast("%s t'a relevé !" % args[0])


func send_event(kind: String, args: Array) -> void:
	Net.event.rpc(kind, args)


# ---------- ennemis : invité ----------

func queue_damage(id: int, amount: float, push: Vector3, element := "") -> void:
	_dmg_ids.append(id)
	_dmg_amounts.append(amount)
	_dmg_pushes.append(push)
	_dmg_elems.append(Elements.element_code(element))


func on_enemies_spawned(list: Array) -> void:
	for info in list:
		if enemies.has(info.id) and is_instance_valid(enemies[info.id]):
			continue
		enemies[info.id] = spawner.spawn_puppet(info)


func on_enemies_died(ids: PackedInt32Array) -> void:
	for id in ids:
		var e = enemies.get(id)
		enemies.erase(id)
		if is_instance_valid(e):
			e.remote_die()


func on_snapshot(ids: PackedInt32Array, data: PackedByteArray, world: Array) -> void:
	for i in ids.size():
		var e = enemies.get(ids[i])
		if is_instance_valid(e) and e.puppet:
			var o := i * 9
			e.net_pos = Vector3(data.decode_s16(o), data.decode_s16(o + 2), data.decode_s16(o + 4)) * 0.01
			e.net_yaw = data.decode_s16(o + 6) * 0.0001
			e.status_flags = data.decode_u8(o + 8)
	zones.time_left = world[0]
	if world[2] >= 0.0 and is_instance_valid(zones.boss) and zones.boss.puppet:
		zones.boss.health = minf(zones.boss.health, world[2])


func on_event(kind: String, args: Array) -> void:
	match kind:
		"boss":
			var info: Dictionary = args[0]
			if enemies.has(info.id) and is_instance_valid(enemies[info.id]):
				return
			if zones.state != zones.WAITING:
				return
			zones.spawn_boss(info)
			enemies[info.id] = zones.boss
		"boss_anim":
			var b = enemies.get(args[0])
			if is_instance_valid(b) and b.has_method("net_boss_anim"):
				b.net_boss_anim(args[1])
		"evt":
			# args: [id, pos, seed, elite_net_id]
			var events_node = main.get_node_or_null("Events")
			if events_node:
				var elite_net_id: int = 0
				if args.size() > 3:
					elite_net_id = int(args[3])
				events_node.start_event(str(args[0]), args[1] as Vector3, int(args[2]), elite_net_id)
		"evt_end":
			# args: [id, success, death_pos]
			var events_node = main.get_node_or_null("Events")
			if events_node:
				events_node.end_event_remote(str(args[0]), bool(args[1]), args[2] as Vector3)
		"portal":
			enemies.clear()
			zones._enter_portal(true)
		"game_over":
			_game_over()
		"hz":
			Hazards.spawn(get_tree(), args[0], args[1])
			# Tir d'un ennemi : son geste est rejoué sur sa copie.
			if args[0] == "bolt" and args[1][6] > 0:
				var shooter = enemies.get(args[1][6])
				if is_instance_valid(shooter) and shooter.has_method("act"):
					shooter.act("Spellcast_Shoot", 0.6)


# ---------- à terre, relève et fin de partie ----------

## Le joueur local vient de tomber : il attend qu'un allié le relève.
func on_local_downed() -> void:
	hud.show_toast("Tu es à terre !\nUn allié doit rester près de toi pour te relever")


## Relève : chaque joueur près d'un allié à terre fait avancer sa propre jauge,
## d'autant plus vite que d'autres héros debout sont aussi autour du corps
## (chacun voit les mêmes positions, les jauges avancent donc ensemble).
func _revive_tick(delta: float) -> void:
	for r in remotes.values():
		if not is_instance_valid(r):
			continue
		var progress: float = r.revive_progress
		var helpers := _helpers_around(r.global_position, r)
		var me_helping: bool = r.is_dead and not player.is_dead \
				and player.global_position.distance_to(r.global_position) < r.REVIVE_RANGE
		if me_helping:
			progress += delta * RemotePlayer.revive_speed(helpers)
			if progress >= r.REVIVE_TIME:
				progress = 0.0
				Net.request.rpc_id(r.peer_id, "revive", [Net.player_name()])
				hud.show_toast("Tu as relevé %s" % r.player_name)
		else:
			progress = maxf(progress - delta * 2.0, 0.0)
		r.set_revive_progress(progress, helpers if me_helping else 0)
	_local_revive_tick(delta)


## Héros debout (joueur local compris) à portée de relève de `pos`.
func _helpers_around(pos: Vector3, skip: Node) -> int:
	var n := 0
	if not player.is_dead and player != skip \
			and player.global_position.distance_to(pos) < RemotePlayer.REVIVE_RANGE:
		n += 1
	for other in remotes.values():
		if is_instance_valid(other) and other != skip and not other.is_dead \
				and other.global_position.distance_to(pos) < RemotePlayer.REVIVE_RANGE:
			n += 1
	return n


## À terre : on suit sa propre relève (même calcul que les alliés) pour afficher
## le temps restant.
var _self_revive := 0.0


func _local_revive_tick(delta: float) -> void:
	if not player.is_dead:
		_self_revive = 0.0
		return
	var helpers := _helpers_around(player.global_position, player)
	if helpers > 0:
		_self_revive = minf(_self_revive + delta * RemotePlayer.revive_speed(helpers), RemotePlayer.REVIVE_TIME)
		var left := (RemotePlayer.REVIVE_TIME - _self_revive) / RemotePlayer.revive_speed(helpers)
		var who := "1 allié te relève" if helpers == 1 else "%d alliés te relèvent" % helpers
		_down_label.text = "%s… %.1f s" % [who, left]
		_down_label.add_theme_color_override("font_color", Color(0.55, 1.0, 0.55))
		_down_bar.visible = true
		_down_bar.value = _self_revive / RemotePlayer.REVIVE_TIME
	else:
		_self_revive = maxf(_self_revive - delta * 2.0, 0.0)
		_down_label.text = "À TERRE : un allié doit rester près de toi pour te relever"
		_down_label.add_theme_color_override("font_color", Color(1.0, 0.35, 0.3))
		_down_bar.visible = false


func _check_party_down() -> void:
	if _over or not player.is_dead:
		return
	for r in remotes.values():
		if is_instance_valid(r) and not r.is_dead:
			return
	send_event("game_over", [])
	_game_over()


func _game_over() -> void:
	if _over:
		return
	_over = true
	main.show_game_over()


# ---------- interface : liste des alliés ----------

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 0  # sous le HUD : les menus (niveau, pause) passent devant
	add_child(layer)
	_allies_box = VBoxContainer.new()
	_allies_box.position = Vector2(26, 96)
	_allies_box.add_theme_constant_override("separation", 2)
	_allies_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_allies_box)
	_down_label = Label.new()
	_down_label.text = "À TERRE : un allié doit rester près de toi pour te relever"
	_down_label.add_theme_font_size_override("font_size", 26)
	_down_label.add_theme_color_override("font_color", Color(1.0, 0.35, 0.3))
	_down_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_down_label.add_theme_constant_override("outline_size", 6)
	_down_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_down_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_down_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_down_label.offset_top = 80
	_down_label.visible = false
	layer.add_child(_down_label)
	# Jauge de relève sous le message (visible quand des alliés te relèvent).
	_down_bar = ProgressBar.new()
	_down_bar.show_percentage = false
	_down_bar.max_value = 1.0
	_down_bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_down_bar.offset_left = -180
	_down_bar.offset_right = 180
	_down_bar.offset_top = 124
	_down_bar.offset_bottom = 140
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0, 0, 0, 0.7)
	bg.border_color = Color(0.2, 0.4, 0.2)
	bg.set_border_width_all(1)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.45, 0.95, 0.45)
	_down_bar.add_theme_stylebox_override("background", bg)
	_down_bar.add_theme_stylebox_override("fill", fill)
	_down_bar.visible = false
	layer.add_child(_down_bar)


func _refresh_allies() -> void:
	var lines := []
	for r in remotes.values():
		if not is_instance_valid(r):
			continue
		var c := GameData.get_class_data(r.class_id)
		var status := "À TERRE" if r.is_dead else "%d %%  ·  niv. %d" % [roundi(r.health / r.max_health * 100.0), r.level]
		lines.append([("%s  (%s)  %s" % [r.player_name, c.name, status]), r.is_dead, r.ember])
	while _allies_box.get_child_count() < lines.size():
		var l := Label.new()
		l.add_theme_font_size_override("font_size", 14)
		l.add_theme_color_override("font_outline_color", Color.BLACK)
		l.add_theme_constant_override("outline_size", 4)
		_allies_box.add_child(l)
	for i in _allies_box.get_child_count():
		var l: Label = _allies_box.get_child(i)
		l.visible = i < lines.size()
		if l.visible:
			l.text = lines[i][0]
			l.add_theme_color_override("font_color", Color(1.0, 0.35, 0.3) if lines[i][1] else lines[i][2].lerp(Color.WHITE, 0.4))
