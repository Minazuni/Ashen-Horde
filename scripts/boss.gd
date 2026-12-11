extends "res://scripts/enemy.gd"
## Gardien de zone : un mort-vivant géant, propre à chaque carte (maps.gd).
## Il poursuit les héros et enchaîne les attaques de son `pattern` :
## - charge    : se prépare (yeux qui s'embrasent) puis fonce en ligne droite ;
## - slam      : abat son arme, onde annoncée au sol autour de lui ;
## - summon    : invoque des serviteurs de sa carte ;
## - spiral    : trois anneaux de projectiles qui tournent ;
## - volley    : trois salves de trois projectiles visés ;
## - blades    : des lames tombent là où se tient sa cible (cercles annoncés) ;
## - blink     : surgit dans le dos de sa cible et charge aussitôt ;
## - knives    : deux éventails de lames rapides ;
## - submerge  : disparaît et resurgit plus loin ;
## - frost     : pics de glace en pluie autour de sa cible ;
## - nova      : immense onde autour de lui (il faut s'éloigner).
## Construit en code par zone_manager.gd (`Boss.new()`).

var boss_name := "Gardien"
var tint := Color(0.9, 0.2, 0.15)
## Taille du modèle (1 = ennemi normal).
var size := 2.6
var charge_speed := 19.0
## Attaques enchaînées dans l'ordre, une toutes les `attack_every` secondes.
var pattern: Array = ["charge", "slam", "summon"]
var attack_every := 2.6
## Serviteurs invoqués (types de enemy_spawner.gd) et distance gardée (0 = au contact).
var summon_kind := "minion"
var keep_distance := 0.0
## Modèle KayKit (dossier skeletons) et armes tenues en main droite / gauche.
var model_name := "Skeleton_Warrior"
var weapon := "Skeleton_Axe"
var offhand := ""
## Résistances du gardien (clés ice/fire/poison/chaos). Toujours ≥ 0.
var res := {}

const CharacterModel := preload("res://scripts/character_model.gd")
const BOSS_MODEL := "res://assets/models/kaykit/skeletons/%s.glb"
const BOSS_WEAPON := "res://assets/models/kaykit/skeletons/%s.gltf"

enum { CHASE, WINDUP, DASH, CAST }

var _state := CHASE
var _state_time := 0.0
var _attack_timer := 2.0
var _attack_index := 0
var _dash_dir := Vector3.ZERO
var _visual: Node3D
var _eye_mat: StandardMaterial3D
var _light: OmniLight3D
## Temps restant d'une animation ponctuelle (invocation) avant de reprendre la marche.
var _action_time := 0.0
var _base_speed := 0.0


func _ready() -> void:
	collision_layer = 4
	collision_mask = 1
	contact_range = 0.9 * size
	knockback_scale = 0.08
	spacing = 0.9 * size
	number_height = 1.9 * size
	hit_height = 0.75 * size
	_build()
	super._ready()
	add_to_group("bosses")
	if not res.is_empty():
		var r: Dictionary = res.duplicate()
		for key in r.keys():
			r[key] = maxf(0.0, float(r[key]))
		resist = r
	_base_speed = move_speed


func _physics_process(delta: float) -> void:
	var prof_t := Prof.t()
	_boss_physics_step(delta)
	Prof.add(&"boss", prof_t)


func _boss_physics_step(delta: float) -> void:
	if puppet:
		_puppet_physics(delta)
		return
	if spawn_time > 0.0:
		super._physics_process(delta)
		return
	if _action_time > 0.0:
		_action_time -= delta
		if _action_time <= 0.0 and _state == CHASE:
			_walk()
	if _state == CHASE:
		# Gardien qui attaque de loin : il s'arrête à bonne distance.
		move_speed = _base_speed
		if keep_distance > 0.0 and is_instance_valid(_target) \
				and global_position.distance_to(_target.global_position) < keep_distance:
			move_speed = 0.0
		super._physics_process(delta)
		_attack_timer -= delta
		if _attack_timer <= 0.0 and is_instance_valid(_target):
			_attack_timer = attack_every
			var next: String = pattern[_attack_index % pattern.size()]
			_attack_index += 1
			_start_attack(next)
		return

	if not _grounded:
		velocity.y -= _gravity * delta
	_cooldown -= delta
	_state_time -= delta
	if _state == CAST:
		velocity.x = 0.0
		velocity.z = 0.0
		_face_target()
	elif _state == WINDUP:
		velocity.x = 0.0
		velocity.z = 0.0
		if is_instance_valid(_target):
			var to := _target.global_position - global_position
			to.y = 0.0
			if to.length() > 0.05:
				_dash_dir = to.normalized()
				rotation.y = atan2(-_dash_dir.x, -_dash_dir.z)
		# Il tremble et ses yeux s'embrasent avant de charger.
		_visual.position.x = sin(_state_time * 90.0) * 0.06
		_eye_mat.emission_energy_multiplier = 6.0 + (0.7 - _state_time) * 14.0
		if _state_time <= 0.0:
			_state = DASH
			get_tree().call_group("camera_rig", "shake", 0.3)
			_visual.play("2H_Melee_Attack_Spinning", 0.05, 1.6)
			_net_anim("dash")
			_state_time = 0.55
	else:
		velocity.x = _dash_dir.x * charge_speed
		velocity.z = _dash_dir.z * charge_speed
		if is_instance_valid(_target) and _target.is_in_group("player") and _cooldown <= 0.0 \
				and _within_height(_target) \
				and global_position.distance_to(_target.global_position) < contact_range + 0.5:
			_target.take_damage(contact_damage)
			_cooldown = damage_cooldown
		if _state_time <= 0.0:
			_back_to_chase()
	_slide()


func _back_to_chase() -> void:
	_state = CHASE
	_visual.position.x = 0.0
	_eye_mat.emission_energy_multiplier = 6.0
	_walk()
	_net_anim("walk")


func _face_target() -> void:
	if not is_instance_valid(_target):
		return
	var to := _target.global_position - global_position
	to.y = 0.0
	if to.length() > 0.05:
		rotation.y = atan2(-to.x, -to.z)


# ---------- attaques ----------

func _start_attack(name: String) -> void:
	match name:
		"charge":
			_windup(0.7)
		"summon":
			_summon()
		_:
			_state = CAST
			_run_attack(name)


func _windup(seconds: float) -> void:
	_state = WINDUP
	_state_time = seconds
	_visual.replay("Taunt", 0.1, 1.6)
	_net_anim("windup")


## Vrai tant que le gardien combat (une attaque en plusieurs temps s'arrête s'il meurt).
func _fighting() -> bool:
	return is_inside_tree() and health > 0.0 and _state == CAST


func _wait(seconds: float) -> bool:
	await get_tree().create_timer(seconds, false).timeout
	return _fighting()


func _target_pos() -> Vector3:
	return _target.global_position if is_instance_valid(_target) else global_position


func _bolt(dir: Vector3, spd: float, dmg_k: float, size_k := 0.45) -> void:
	var from := global_position + Vector3.UP * (0.9 * size) + Vector3(dir.x, 0.0, dir.z).normalized() * size * 0.4
	Hazards.bolt(get_tree(), from, dir, spd, contact_damage * dmg_k, tint, size_k)


func _aim_from_chest() -> Vector3:
	return _target_pos() + Vector3.UP * 0.9 - (global_position + Vector3.UP * (0.9 * size))


func _run_attack(name: String) -> void:
	match name:
		"slam":
			_cast_anim("slam")
			Hazards.zone(get_tree(), global_position, 6.5, 1.0, contact_damage * 1.2, tint)
			if not await _wait(1.05):
				return
			get_tree().call_group("camera_rig", "shake", 0.5)
		"spiral":
			_cast_anim("cast")
			for w in 3:
				for k in 10:
					var a := TAU * k / 10.0 + w * 0.3
					_bolt(Vector3(cos(a), 0.0, sin(a)), 9.0, 0.55)
				if not await _wait(0.45):
					return
		"volley":
			for v in 3:
				_cast_anim("shoot")
				var aim := _aim_from_chest()
				for k in [-1, 0, 1]:
					_bolt(aim.rotated(Vector3.UP, deg_to_rad(12.0) * k), 14.0, 0.6)
				if not await _wait(0.5):
					return
		"blades":
			_cast_anim("cast")
			for i in 5:
				var p := _target_pos() + Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0))
				Hazards.zone(get_tree(), p, 2.4, 0.9, contact_damage * 0.9, tint)
				if not await _wait(0.35):
					return
			if not await _wait(0.6):
				return
		"knives":
			for v in 2:
				_cast_anim("shoot")
				var aim := _aim_from_chest()
				for k in 7:
					_bolt(aim.rotated(Vector3.UP, deg_to_rad(-27.0 + 9.0 * k)), 18.0, 0.5, 0.3)
				if not await _wait(0.45):
					return
		"frost":
			_cast_anim("cast")
			for i in 6:
				var a := randf() * TAU
				var p := _target_pos() + Vector3(cos(a), 0.0, sin(a)) * randf_range(0.0, 6.0)
				Hazards.zone(get_tree(), p, 3.0, 1.3, contact_damage * 0.9, tint)
				if not await _wait(0.12):
					return
			if not await _wait(1.0):
				return
		"line":
			# Trois lignes d'os jaillissent du sol, l'une après l'autre, en éventail vers la cible.
			_cast_anim("slam")
			var to := _target_pos() - global_position
			to.y = 0.0
			to = to.normalized() if to.length() > 0.1 else Vector3.FORWARD
			for k in [0, -1, 1]:
				var dir := to.rotated(Vector3.UP, deg_to_rad(22.0) * k)
				for i in 8:
					var p := global_position + dir * (2.5 + i * 2.2)
					Hazards.zone(get_tree(), p, 1.5, 0.55 + i * 0.09, contact_damage * 0.9, tint)
				if not await _wait(0.4):
					return
			if not await _wait(0.8):
				return
			get_tree().call_group("camera_rig", "shake", 0.3)
		"nova":
			_cast_anim("cast")
			Hazards.zone(get_tree(), global_position, 10.0, 1.6, contact_damage * 1.5, tint)
			if not await _wait(1.7):
				return
			get_tree().call_group("camera_rig", "shake", 0.7)
		"submerge":
			_teleport(_target_pos() + Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) * randf_range(10.0, 14.0))
			if not await _wait(0.4):
				return
		"blink":
			var t := _target_pos()
			var away := global_position - t
			away.y = 0.0
			away = away.normalized() if away.length() > 0.1 else Vector3.FORWARD
			# Dans le dos de sa cible (du côté opposé à lui), puis charge éclair.
			_teleport(t - away * 3.5)
			if not await _wait(0.15):
				return
			_windup(0.35)
			return
	if _fighting():
		_back_to_chase()


func _teleport(pos: Vector3) -> void:
	pos.x = clampf(pos.x, -80.0, 80.0)
	pos.z = clampf(pos.z, -80.0, 80.0)
	pos.y = Terrain.height(pos.x, pos.z) + 0.3
	Hazards.puff(get_tree(), global_position)
	global_position = pos
	reset_physics_interpolation()
	Hazards.puff(get_tree(), global_position)
	_face_target()


func _cast_anim(kind: String) -> void:
	_play_attack_anim(kind)
	_net_anim(kind)


func _play_attack_anim(kind: String) -> void:
	match kind:
		"slam":
			_visual.replay("2H_Melee_Attack_Chop", 0.08, 1.0)
		"cast":
			_visual.replay("Spellcast_Long", 0.1, 1.3)
		"shoot":
			_visual.replay("Spellcast_Shoot", 0.08, 1.6)


func take_damage(amount: float, knockback := Vector3.ZERO, element := "", _is_crit := false) -> void:
	if health <= 0.0:
		return
	if puppet:
		var local_amount := amount
		if element != "" and Elements.damage_bonus.has(element):
			local_amount *= 1.0 + float(Elements.damage_bonus[element]) / 100.0
		if element != "" and Elements.pen.has(element) and not resist.is_empty() and resist.has(element):
			var res_val: float = float(resist[element])
			if res_val > 0.0:
				local_amount *= Elements.res_mult(maxf(res_val - float(Elements.pen[element]) / 100.0, 0.0), element) / Elements.res_mult(res_val, element)
		_puppet_hit(local_amount, knockback, element)
		return
	var res_value := 0.0
	if element != "":
		res_value = maxf(0.0, float(resist.get(element, 0.0)))  # jamais négative
	if not Elements.remote_hit:
		if element != "" and Elements.damage_bonus.has(element):
			amount *= 1.0 + float(Elements.damage_bonus[element]) / 100.0
		if element != "" and Elements.pen.has(element) and res_value > 0.0:
			res_value = maxf(res_value - float(Elements.pen[element]) / 100.0, 0.0)
	var final_amount: float = amount * Elements.res_mult(res_value, element)
	if status_crack > 0:
		final_amount *= 1.0 + 0.03 * status_crack
	health -= final_amount
	_maybe_show_resist(element, res_value)
	_hit_feedback(final_amount, knockback, element)
	if health > 0.0:
		_apply_status(element, final_amount)
	if health <= 0.0:
		_drop_gem()
		died.emit(self)
		_boss_die()
	else:
		# Pas de « pop » sur tout le corps : un léger sursaut du modèle suffit.
		var tween := create_tween()
		tween.tween_property(_visual, "scale", Vector3.ONE * size * 1.05, 0.05)
		tween.tween_property(_visual, "scale", Vector3.ONE * size, 0.1)


## Explosion d'âmes : l'XP est répartie en plusieurs orbes autour du cadavre.
func _drop_gem() -> void:
	if death_fx != null:
		for i in 3:
			var fx := death_fx.instantiate()
			fx.position = global_position + Vector3(randf_range(-1, 1), 1.0 + i, randf_range(-1, 1))
			get_tree().current_scene.add_child.call_deferred(fx)
	if gem_scene == null:
		return
	var pieces := 8
	for i in pieces:
		var gem := gem_scene.instantiate()
		gem.value = maxi(1, xp_value / pieces)
		var a := TAU * i / pieces
		gem.position = Terrain.on_ground(global_position + Vector3(cos(a), 0.0, sin(a)) * 1.8)
		get_tree().current_scene.add_child.call_deferred(gem)


func _walk() -> void:
	_visual.play(_move_anim, 0.2, clampf(move_speed / _ref_speed, 0.6, 2.0))


## Le gardien s'écroule, puis disparaît.
func _boss_die() -> void:
	remove_from_group("enemies")
	remove_from_group("bosses")
	collision_layer = 0
	set_physics_process(false)
	_visual.position.x = 0.0
	_visual.replay("Death_C_Skeletons", 0.05, 0.9)
	var t := create_tween()
	t.tween_property(_light, "light_energy", 0.0, 2.0)
	get_tree().create_timer(3.0, false).timeout.connect(queue_free)


func _summon() -> void:
	var spawner := get_tree().get_first_node_in_group("spawner")
	if spawner == null or not spawner.has_method("spawn_at"):
		return
	if get_tree().get_node_count_in_group("enemies") >= spawner.max_enemies:
		return
	_visual.replay("Spellcast_Summon", 0.1, 1.3)
	_net_anim("summon")
	_action_time = 1.1
	for i in 3:
		var a := randf() * TAU
		spawner.spawn_at(global_position + Vector3(cos(a), 0.0, sin(a)) * 3.0, summon_kind)


# ---------- modèle ----------

func _build() -> void:
	var shape := CapsuleShape3D.new()
	shape.radius = 0.45 * size
	shape.height = 1.4 * size
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position = Vector3(0, 0.7 * size, 0)
	add_child(col)

	_visual = CharacterModel.new()
	_visual.scale = Vector3.ONE * size
	add_child(_visual)
	_visual.setup(BOSS_MODEL % model_name, 0.75, "undead", {
		"tint": Color(0.8, 0.77, 0.72), "rim": Color(tint, 0.55), "grime": 0.6,
	})
	# Yeux propres à ce gardien : leur éclat s'intensifie avant la charge.
	_eye_mat = StandardMaterial3D.new()
	_eye_mat.albedo_color = tint
	_eye_mat.emission_enabled = true
	_eye_mat.emission = tint
	_eye_mat.emission_energy_multiplier = 6.0
	for mi in _visual.model.find_children("*_Eyes", "MeshInstance3D", true, false):
		mi.material_override = _eye_mat
	var weapon_style := {"tint": Color(0.75, 0.72, 0.7), "metallic": 0.5, "roughness": 0.55}
	if weapon != "":
		_visual.attach("handslot.r", BOSS_WEAPON % weapon, "undead", weapon_style)
	if offhand != "":
		_visual.attach("handslot.l", BOSS_WEAPON % offhand, "undead", weapon_style)

	# Mouvements : repris par enemy.gd (sortie de terre puis marche).
	_anim = _visual.anim
	_move_anim = "Walking_D_Skeletons"
	_anim.get_animation(_move_anim).loop_mode = Animation.LOOP_LINEAR
	_ref_speed = 2.4 * size
	spawn_time = 1.5
	_anim.play("Spawn_Ground_Skeletons")
	_anim.speed_scale = 1.1

	_light = OmniLight3D.new()
	_light.light_color = tint
	_light.light_energy = 2.5
	_light.omni_range = 7.0
	_light.position = Vector3(0, 1.7 * size, -0.6)
	add_child(_light)


# ---------- multijoueur ----------

## Hôte : annonce aux invités le geste du gardien (préparation, charge, marche, invocation).
func _net_anim(kind: String) -> void:
	if Net.game and Net.is_host:
		Net.game.send_event("boss_anim", [net_id, kind])


## Invité : rejoue le geste annoncé par l'hôte.
func net_boss_anim(kind: String) -> void:
	match kind:
		"windup":
			_visual.replay("Taunt", 0.1, 1.6)
			_eye_mat.emission_energy_multiplier = 14.0
		"dash":
			_visual.play("2H_Melee_Attack_Spinning", 0.05, 1.6)
			get_tree().call_group("camera_rig", "shake", 0.3)
		"walk":
			_eye_mat.emission_energy_multiplier = 6.0
			_walk()
		"summon":
			_visual.replay("Spellcast_Summon", 0.1, 1.3)
		_:
			_play_attack_anim(kind)


func _puppet_physics(delta: float) -> void:
	var was_spawning := spawn_time > 0.0
	super._puppet_physics(delta)
	if was_spawning and spawn_time <= 0.0:
		_walk()


func remote_die() -> void:
	if not is_in_group("enemies"):
		return
	health = 0.0
	_drop_gem()
	died.emit(self)
	_boss_die()
