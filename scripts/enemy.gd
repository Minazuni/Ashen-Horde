extends CharacterBody3D
## Ennemi de base : fonce vers le joueur et l'abîme au contact.

signal died(enemy: Node3D)

const Pickup := preload("res://scripts/pickup.gd")
const DamageNumber := preload("res://scripts/damage_number.gd")
const MAX_GEMS := 120
const MAX_DAMAGE_NUMBERS := 30
const ModelStyle := preload("res://scripts/model_style.gd")
## Modèles des morts-vivants. scale : ramène les ~2,2 m KayKit à la taille du jeu.
## move : animation de déplacement ; ref_speed : vitesse (m/s) à laquelle elle colle au sol.
const VARIANTS := {
	"minion": {"scene": preload("res://assets/models/kaykit/skeletons/Skeleton_Minion.glb"),
		"scale": 0.72, "move": "Running_C", "ref_speed": 5.0},
	"rogue": {"scene": preload("res://assets/models/kaykit/skeletons/Skeleton_Rogue.glb"),
		"scale": 0.72, "move": "Running_B", "ref_speed": 5.5},
	"warrior": {"scene": preload("res://assets/models/kaykit/skeletons/Skeleton_Warrior.glb"),
		"scale": 0.8, "move": "Walking_D_Skeletons", "ref_speed": 2.6},
}
## Corps qui s'effondrent en même temps, au plus (au-delà : disparition immédiate).
const MAX_DYING := 12

## Voile blanc posé sur le modèle pendant un instant quand il est touché.
static var _flash_mat: StandardMaterial3D
static var _numbers_frame := -1
static var _numbers_count := 0

@export var move_speed := 4.6
@export var max_health := 1.0
@export var contact_damage := 10.0
@export var contact_range := 1.3
@export var damage_cooldown := 0.8
@export var gem_scene: PackedScene
@export var xp_value := 1
@export var death_fx: PackedScene
## Chance de lâcher un objet ramassable en mourant.
@export var pickup_chance := 0.03
## Part du recul subi quand on est touché (0 = inébranlable).
@export var knockback_scale := 1.0
## Hauteur où apparaissent les chiffres de dégâts.
var number_height := 1.9
## Modèle à charger (voir VARIANTS) et couleur des yeux, réglés par le générateur.
var variant := "minion"
var eye_color := Color(1.0, 0.15, 0.05)
## Durée pendant laquelle il sort de terre (immobile, inoffensif).
var spawn_time := 0.9
var _anim: AnimationPlayer
var _move_anim := ""
var _ref_speed := 5.0
var _anim_accum := 0.0
var _anim_slot := randi() % 15
## Animations déjà allégées (pistes d'os de contrôle retirées), partagées par tous.
static var _slimmed := {}
## Maillages fusionnés par type d'ennemi (voir merge_skinned).
static var _merged := {}

var health := 0.0

var _target: Node3D
var _cooldown := 0.0
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var _knock := Vector3.ZERO
var _meshes: Array[Node] = []
var _spawner: Node
## Distance gardée avec les autres ennemis.
var spacing := 0.95
## Hauteur de la zone de contact au-dessus des pieds : un joueur qui saute plus haut
## passe au-dessus sans être touché.
var hit_height := 1.2
## Ralentissement (équipements) : facteur de vitesse et durée restante.
var slow_factor := 1.0
var slow_time := 0.0


func _ready() -> void:
	add_to_group("enemies")
	health = max_health
	_target = get_tree().get_first_node_in_group("player")
	if has_node("Model"):
		_build_model()
	_meshes = find_children("*", "MeshInstance3D", true, false)
	if get_parent().has_method("separation"):
		_spawner = get_parent()
	if _flash_mat == null:
		_flash_mat = StandardMaterial3D.new()
		_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_flash_mat.albedo_color = Color(1, 1, 1, 0.75)


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= _gravity * delta
	if spawn_time > 0.0:
		# Sort de terre : immobile et inoffensif.
		spawn_time -= delta
		velocity.x = 0.0
		velocity.z = 0.0
		move_and_slide()
		if spawn_time <= 0.0 and _anim:
			_anim.play(_move_anim, 0.2)
			_anim.speed_scale = clampf(move_speed / _ref_speed, 0.6, 2.2)
		return

	_cooldown -= delta
	if is_instance_valid(_target):
		var to_target := _target.global_position - global_position
		to_target.y = 0.0
		var distance := to_target.length()
		var push := Vector3.ZERO
		if _spawner:
			push = _spawner.separation(self, spacing) * 8.0
		if distance > 0.05:
			var dir := to_target / distance
			# Collé au joueur : on cesse d'avancer (évite que toute la horde s'entasse).
			var speed := move_speed if distance > contact_range * 0.6 else 0.0
			if slow_time > 0.0:
				slow_time -= delta
				speed *= slow_factor
			velocity.x = dir.x * speed + _knock.x + push.x
			velocity.z = dir.z * speed + _knock.z + push.z
			rotation.y = atan2(-dir.x, -dir.z)
		if distance < contact_range and _cooldown <= 0.0 and _within_height(_target) \
				and _target.has_method("take_damage"):
			_target.take_damage(contact_damage)
			_cooldown = damage_cooldown

	_knock = _knock.move_toward(Vector3.ZERO, 30.0 * delta)
	move_and_slide()


## `knockback` : poussée horizontale reçue (direction du coup x force).
func take_damage(amount: float, knockback := Vector3.ZERO) -> void:
	if health <= 0.0:
		return
	health -= amount
	Sound.play("hit")
	_hit_feedback(amount, knockback)
	if health <= 0.0:
		Sound.play("death")
		_drop_gem()
		died.emit(self)
		_die()
	else:
		# Petit « pop » visuel quand on est touché (sur le modèle seul : agrandir le
		# corps physique de 20 ennemis d'un coup d'épée faisait ramer la physique).
		var model := get_node_or_null("Model")
		if model:
			var tween := create_tween()
			tween.tween_property(model, "scale", Vector3.ONE * 1.25, 0.05)
			tween.tween_property(model, "scale", Vector3.ONE, 0.1)


func _drop_gem() -> void:
	if death_fx != null:
		var fx := death_fx.instantiate()
		fx.position = global_position + Vector3.UP * 0.8
		get_tree().current_scene.add_child.call_deferred(fx)
	if gem_scene == null:
		return
	var gems := get_tree().get_nodes_in_group("gems")
	if gems.size() >= MAX_GEMS:
		# Trop d'âmes au sol : on grossit une âme existante au lieu d'en créer une.
		gems[randi() % gems.size()].value += xp_value
	else:
		var gem := gem_scene.instantiate()
		gem.value = xp_value
		gem.position = Vector3(global_position.x, 0.0, global_position.z)
		# Différé : on peut être en plein calcul physique (collision du projectile).
		get_tree().current_scene.add_child.call_deferred(gem)
	if randf() < pickup_chance:
		var pickup := Pickup.new()
		pickup.kind = Pickup.random_kind()
		pickup.position = Vector3(global_position.x + 0.6, 0.0, global_position.z)
		get_tree().current_scene.add_child.call_deferred(pickup)


## Recul, flash blanc et chiffre de dégâts.
func _hit_feedback(amount: float, knockback: Vector3) -> void:
	knockback.y = 0.0
	_knock += knockback * knockback_scale
	for m in _meshes:
		m.material_overlay = _flash_mat
	get_tree().create_timer(0.07, false).timeout.connect(_end_flash)
	# Les chiffres sont ajoutés en différé : la limite globale ne voit pas ceux du
	# même coup (un coup d'épée en touche 40). On en crée donc 4 par image au plus.
	var frame := Engine.get_physics_frames()
	if frame != _numbers_frame:
		_numbers_frame = frame
		_numbers_count = 0
	_numbers_count += 1
	if _numbers_count > 4 or get_tree().get_node_count_in_group("damage_numbers") >= MAX_DAMAGE_NUMBERS:
		return
	var number := DamageNumber.new()
	number.amount = amount
	number.position = global_position + Vector3(0, number_height * scale.y + randf() * 0.3, 0)
	get_tree().current_scene.add_child.call_deferred(number)


func _end_flash() -> void:
	for m in _meshes:
		if is_instance_valid(m):
			m.material_overlay = null


# ---------- modèle animé ----------

func _build_model() -> void:
	var v: Dictionary = VARIANTS.get(variant, VARIANTS.minion)
	var model: Node3D = v.scene.instantiate()
	model.scale = Vector3.ONE * v.scale
	model.rotation.y = PI
	$Model.add_child(model)
	var merged := merge_skinned(model, variant)
	ModelStyle.apply(model, "undead")
	if merged and merged.mesh.get_surface_count() > 1:
		merged.set_surface_override_material(1, ModelStyle.eye_material(eye_color))
	for mi in model.find_children("*_Eyes", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			mi.set_surface_override_material(s, ModelStyle.eye_material(eye_color))
	_anim = model.find_child("AnimationPlayer", true, false)
	_move_anim = v.move
	_ref_speed = v.ref_speed
	if _anim:
		# Mise à jour manuelle, une image sur 2 ou 3 : 90 squelettes animés à chaque
		# image coûtaient ~20 ms.
		_anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		# Non déterministe : ne réinitialise pas les pistes absentes (bien plus rapide).
		_anim.deterministic = false
		for n in [_move_anim, "Spawn_Ground_Skeletons", "Death_C_Skeletons"]:
			slim_animation(_anim, n)
		for n in [_move_anim]:
			_anim.get_animation(n).loop_mode = Animation.LOOP_LINEAR
		if spawn_time > 0.0 and _anim.has_animation("Spawn_Ground_Skeletons"):
			_anim.play("Spawn_Ground_Skeletons")
			_anim.speed_scale = 1.6
		else:
			spawn_time = 0.0
			_anim.play(_move_anim)


## Mort : il quitte le combat tout de suite et s'effondre en morceaux.
func _die() -> void:
	remove_from_group("enemies")
	collision_layer = 0
	set_physics_process(false)
	var crowded := get_tree().get_node_count_in_group("dying") >= MAX_DYING
	if _anim == null or not _anim.has_animation("Death_C_Skeletons") or crowded:
		queue_free()
		return
	add_to_group("dying")
	_anim.speed_scale = 1.4
	_anim.play("Death_C_Skeletons", 0.05)
	get_tree().create_timer(1.1, false).timeout.connect(queue_free)


func _process(delta: float) -> void:
	if _anim == null or _anim.callback_mode_process != AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL:
		return
	_anim_accum += delta
	# Près du joueur : une image sur 3 ; plus loin : une sur 5.
	var near := is_instance_valid(_target) and global_position.distance_squared_to(_target.global_position) < 196.0
	var every := 3 if near else 5
	if (Engine.get_process_frames() + _anim_slot) % every == 0:
		_anim.advance(_anim_accum)
		_anim_accum = 0.0


## Retire d'une animation les pistes des os de contrôle (IK) : ils ne déforment
## pas le maillage mais coûtent à chaque mise à jour.
static func slim_animation(player: AnimationPlayer, anim_name: String) -> void:
	if not player.has_animation(anim_name):
		return
	var a := player.get_animation(anim_name)
	var key := a.get_instance_id()
	if _slimmed.has(key):
		return
	_slimmed[key] = true
	for i in range(a.get_track_count() - 1, -1, -1):
		var path := String(a.track_get_path(i))
		if "IK" in path or "control-" in path:
			a.remove_track(i)


## Fusionne les morceaux animés d'un squelette (bras, jambes, tête…) en un seul
## maillage à 2 surfaces (os + yeux) : 9 maillages animés par ennemi coûtaient
## près de la moitié de l'image. Le résultat est partagé par tous ceux du même type.
static func merge_skinned(model: Node, key: String) -> MeshInstance3D:
	var parts: Array[MeshInstance3D] = []
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		if mi.skin != null and mi.get_parent() is Skeleton3D and mi.visible:
			parts.append(mi)
	if parts.size() < 2:
		return null
	if not _merged.has(key):
		_merged[key] = _build_merged(parts)
	var mesh: ArrayMesh = _merged[key]
	if mesh == null:
		return null
	var host := parts[0]
	host.mesh = mesh
	host.name = "Merged"
	for i in range(1, parts.size()):
		parts[i].get_parent().remove_child(parts[i])
		parts[i].free()
	return host


static func _build_merged(parts: Array[MeshInstance3D]) -> ArrayMesh:
	var skin := parts[0].skin
	for p in parts:
		if p.skin.get_bind_count() != skin.get_bind_count() or not p.transform.is_equal_approx(Transform3D.IDENTITY):
			return null
		for b in skin.get_bind_count():
			if p.skin.get_bind_bone(b) != skin.get_bind_bone(b) or p.skin.get_bind_name(b) != skin.get_bind_name(b):
				return null
	var groups := {"body": [], "eyes": []}
	for p in parts:
		for s in p.mesh.get_surface_count():
			groups["eyes" if String(p.name).ends_with("Eyes") else "body"].append(p.mesh.surface_get_arrays(s))
	var out := ArrayMesh.new()
	for g in ["body", "eyes"]:
		var list: Array = groups[g]
		if list.is_empty():
			continue
		var merged := []
		merged.resize(Mesh.ARRAY_MAX)
		var verts := 0
		for arrays in list:
			for a in Mesh.ARRAY_MAX:
				var src = arrays[a]
				if src == null:
					continue
				if a == Mesh.ARRAY_INDEX:
					var idx := PackedInt32Array(src)
					for i in idx.size():
						idx[i] += verts
					src = idx
				if merged[a] == null:
					merged[a] = src.duplicate()
				else:
					merged[a].append_array(src)
			verts += (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		var flags := 0
		if merged[Mesh.ARRAY_BONES] != null and merged[Mesh.ARRAY_BONES].size() == verts * 8:
			flags = Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, merged, [], {}, flags)
	return out


## Vrai si `target` est à hauteur de contact (ni au-dessus de la tête, ni en dessous).
func _within_height(target: Node3D) -> bool:
	var dy := target.global_position.y - global_position.y
	return dy < hit_height and dy > -hit_height
