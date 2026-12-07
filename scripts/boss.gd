extends "res://scripts/enemy.gd"
## Gardien de zone : un mort-vivant géant. Il poursuit le joueur, se prépare
## puis charge en ligne droite, et invoque régulièrement des serviteurs.
## Construit en code par zone_manager.gd (`Boss.new()`).

var boss_name := "Gardien"
var tint := Color(0.9, 0.2, 0.15)
## Taille du modèle (1 = ennemi normal).
var size := 2.6
var charge_every := 3.0
var charge_speed := 19.0
var summon_every := 7.0
## Modèle KayKit (dossier skeletons) et armes tenues en main droite / gauche.
var model_name := "Skeleton_Warrior"
var weapon := "Skeleton_Axe"
var offhand := ""

const CharacterModel := preload("res://scripts/character_model.gd")
const BOSS_MODEL := "res://assets/models/kaykit/skeletons/%s.glb"
const BOSS_WEAPON := "res://assets/models/kaykit/skeletons/%s.gltf"

enum { CHASE, WINDUP, DASH }

var _state := CHASE
var _state_time := 0.0
var _charge_timer := 2.5
var _summon_timer := 6.0
var _dash_dir := Vector3.ZERO
var _visual: Node3D
var _eye_mat: StandardMaterial3D
var _light: OmniLight3D
## Temps restant d'une animation ponctuelle (invocation) avant de reprendre la marche.
var _action_time := 0.0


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


func _physics_process(delta: float) -> void:
	if spawn_time > 0.0:
		super._physics_process(delta)
		return
	if _action_time > 0.0:
		_action_time -= delta
		if _action_time <= 0.0 and _state == CHASE:
			_walk()
	if _state == CHASE:
		super._physics_process(delta)
		_charge_timer -= delta
		_summon_timer -= delta
		if _summon_timer <= 0.0:
			_summon_timer = summon_every
			_summon()
		if _charge_timer <= 0.0 and is_instance_valid(_target):
			_state = WINDUP
			_state_time = 0.7
			_visual.replay("Taunt", 0.1, 1.6)
		return

	if not is_on_floor():
		velocity.y -= _gravity * delta
	_cooldown -= delta
	_state_time -= delta
	if _state == WINDUP:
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
			_state_time = 0.55
	else:
		velocity.x = _dash_dir.x * charge_speed
		velocity.z = _dash_dir.z * charge_speed
		if is_instance_valid(_target) and _cooldown <= 0.0 \
				and _within_height(_target) \
				and global_position.distance_to(_target.global_position) < contact_range + 0.5:
			_target.take_damage(contact_damage)
			_cooldown = damage_cooldown
		if _state_time <= 0.0:
			_state = CHASE
			_charge_timer = charge_every
			_visual.position.x = 0.0
			_eye_mat.emission_energy_multiplier = 6.0
			_walk()
	move_and_slide()


func take_damage(amount: float, knockback := Vector3.ZERO) -> void:
	if health <= 0.0:
		return
	health -= amount
	_hit_feedback(amount, knockback)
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
		gem.position = Vector3(global_position.x + cos(a) * 1.8, 0.0, global_position.z + sin(a) * 1.8)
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
	_action_time = 1.1
	for i in 3:
		var a := randf() * TAU
		spawner.spawn_at(global_position + Vector3(cos(a), 0.0, sin(a)) * 3.0)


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
