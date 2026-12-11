extends CharacterBody3D
## Personnage joueur : déplacement relatif à la caméra, saut, points de vie.

signal health_changed(current: float, maximum: float)
signal died
signal hurt(amount: float)
signal xp_changed(xp: int, needed: int, level: int)
signal leveled_up(level: int)

@export var move_speed := 9.5
@export var acceleration := 90.0
@export var jump_velocity := 9.0
@export var max_health := 100.0
## Distance à laquelle les gemmes d'XP sont attirées.
@export var pickup_radius := 3.0
## PV regagnés par seconde.
@export var health_regen := 0.0
@export_group("Dash")
## Distance parcourue par un dash.
@export var dash_distance := 5.0
## Nombre de dashs utilisables d'affilée.
@export var dash_charges := 1
## Temps pour récupérer une charge.
@export var dash_recharge := 1.2
@export var dash_duration := 0.18
## Durée d'invulnérabilité à chaque dash (un peu plus longue que le dash).
@export var dash_invulnerability := 0.35
## Dégâts du dash aux ennemis traversés, en multiple des dégâts de l'arme (0 = aucun).
var dash_damage_mult := 0.0
@export_group("")

var health := 0.0
## Bouclier (Seigneur vampire) : absorbe les dégâts avant les PV.
var shield := 0.0
var shield_max := 0.0
## Bastion vivant : rang (-1 = inactif) et timers.
var bastion_rank := -1
var _bastion_cooldown := 0.0
var _bastion_buff := 0.0
## Faux d'ombre : rang (-1 = inactif).
var faux_rank := -1
## Lames de Faux d'ombre en cours : {"node", "time", "tick"}.
var _scythes: Array = []
## Orientation horizontale de la caméra, mise à jour par CameraRig.
var camera_yaw := 0.0
## Bonus temporaire de vitesse (bottes).
var speed_multiplier := 1.0
## Légendaires : drapeaux posés par scripts/legendaries.gd.
var hanged_boots := false
var soul_lantern := false
var nameless_shroud := false
var gallows_soles := false
## Bonus des compétences (distincts des objets ramassés, qui ont leurs propres valeurs).
var skill_speed_mult := 1.0
## Part des dégâts réellement subis (Peau de fer : 0,3).
var damage_taken_mult := 1.0
## PV régénérés par seconde en plus, pendant une compétence (Peau de fer).
var skill_regen := 0.0
## Part des dégâts subis après armure (Carapace, Colosse d'os).
var armor_mult := 1.0
## Multiplicateur d'expérience (Érudition).
var xp_mult := 1.0
## Résurrections restantes (Cendres du phénix).
var revives := 0
signal revived
var _xp_frac := 0.0
var is_dead := false
## Multijoueur : immobile le temps d'un menu (le monde, lui, continue).
var frozen := false
## Orientation imposée par une attaque (le héros se tourne vers sa cible un instant).
var _face_yaw := 0.0
var _face_time := 0.0
var level := 1
var xp := 0
var xp_to_next := xp_needed_for(1)
## Charges de dash disponibles et progression de la suivante (0 à 1).
var dash_left := 1
var dash_progress := 0.0
var ember_color := Color(1.0, 0.55, 0.2)

var _dash_time := 0.0
## Distance parcourue depuis la dernière flaque (Bottes du pendu).
var _dash_travelled := 0.0
var _dash_dir := Vector3.ZERO
var _invulnerable_time := 0.0
var _ghost_timer := 0.0
var _dash_hits: Array = []
var _shroud_overlay: Material = null

var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")

const HERO_MODEL := "res://assets/models/kaykit/adventurers/%s.glb"
## Les modèles KayKit mesurent ~2,4 m : ramenés à ~1,9 m.
const MODEL_SCALE := 0.78
const GroundFire := preload("res://scripts/ground_fire.gd")

@onready var _visual: Node3D = $Visual
@onready var _model: Node3D = $Visual/Model


func _ready() -> void:
	# Relief : reste collé au sol en descendant une pente, grimpe les côtes raides.
	floor_snap_length = 0.6
	floor_max_angle = deg_to_rad(52.0)
	add_to_group("player")
	add_to_group("heroes")
	_model.broadcast = true
	health = max_health
	dash_left = dash_charges


func _physics_process(delta: float) -> void:
	var prof_t := Prof.t()
	_physics_step(delta)
	Prof.add(&"joueur", prof_t)


func _physics_step(delta: float) -> void:
	if is_dead:
		return

	var regen := health_regen + skill_regen
	if regen > 0.0 and health < max_health:
		heal(regen * delta)

	if _bastion_cooldown > 0.0:
		_bastion_cooldown -= delta
	if _bastion_buff > 0.0:
		_bastion_buff -= delta
	if not _scythes.is_empty():
		_update_scythes(delta)

	if not is_on_floor():
		# On retombe plus vite qu'on ne monte : saut plus vif.
		velocity.y -= _gravity * delta * (1.7 if velocity.y < 0.0 else 1.15)
	if Input.is_action_just_pressed("jump") and is_on_floor() and not frozen:
		velocity.y = jump_velocity

	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if frozen:
		input = Vector2.ZERO
	var direction := Vector3(input.x, 0.0, input.y).rotated(Vector3.UP, camera_yaw)
	_update_dash(delta, direction)
	if _dash_time > 0.0:
		move_and_slide()
		_update_animation()
		return
	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	horizontal = horizontal.move_toward(direction * move_speed * speed_multiplier * skill_speed_mult, acceleration * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.z

	move_and_slide()

	_face_time -= delta
	if _face_time > 0.0:
		_visual.rotation.y = lerp_angle(_visual.rotation.y, _face_yaw, 25.0 * delta)
	elif direction.length_squared() > 0.01:
		var target_yaw := atan2(-direction.x, -direction.z)
		_visual.rotation.y = lerp_angle(_visual.rotation.y, target_yaw, 20.0 * delta)
	_update_animation()

	# Filet de sécurité si on tombe du plateau.
	if global_position.y < -20.0:
		global_position = Vector3(0, 2, 0)
		velocity = Vector3.ZERO


func take_damage(amount: float) -> void:
	if is_dead or is_invulnerable():
		return
	# Hache d'hiver : dans une zone de givre, les dégâts sont réduits de 20 %.
	var gf := get_tree().get_first_node_in_group("ground_fire") as Node3D
	if gf and gf.has_method("has_ice_pool"):
		if gf.has_ice_pool(global_position):
			amount *= 0.8
	amount *= damage_taken_mult * armor_mult
	if _bastion_buff > 0.0:
		amount *= 0.6
	if shield > 0.0:
		var absorbed := minf(shield, amount)
		shield -= absorbed
		amount -= absorbed
	if amount <= 0.0:
		return
	health = maxf(health - amount, 0.0)
	health_changed.emit(health, max_health)
	hurt.emit(amount)
	Sound.play("hurt")
	if bastion_rank >= 0 and _bastion_cooldown <= 0.0 and health / max_health < 0.3:
		_bastion_cooldown = 30.0
		_bastion_buff = 4.0
	if health <= 0.0 and revives > 0:
		revives -= 1
		health = max_health * 0.6
		_invulnerable_time = 2.0
		health_changed.emit(health, max_health)
		Sound.play("revive")
		revived.emit()
		return
	if health <= 0.0:
		is_dead = true
		# La partie se met en pause : l'animation de mort, elle, continue.
		_model.process_mode = Node.PROCESS_MODE_ALWAYS
		_model.play("Death_A", 0.1)
		died.emit()


## Attaque manuelle : le héros se tourne vers `dir` le temps du coup.
func face_direction(dir: Vector3) -> void:
	_face_yaw = atan2(-dir.x, -dir.z)
	_face_time = 0.35


## Multijoueur : relevé par un allié, avec une part de ses PV.
func revive_at(fraction: float) -> void:
	if not is_dead:
		return
	is_dead = false
	health = max_health * fraction
	_invulnerable_time = 2.5
	_model.process_mode = Node.PROCESS_MODE_INHERIT
	_model.play("Idle", 0.2)
	health_changed.emit(health, max_health)
	Sound.play("revive")


## État envoyé aux alliés : [position, orientation, animation, vitesse d'anim,
## PV, PV max, à terre, niveau] (voir remote_player.gd).
func net_state() -> Array:
	var speed := 1.0
	if _model.anim:
		speed = _model.anim.speed_scale
	return [global_position, _visual.rotation.y, _model.current, speed, health, max_health, is_dead, level]


func heal(amount: float) -> void:
	if is_dead:
		return
	var before := health
	health = minf(health + amount, max_health)
	# Seigneur vampire : le soin en trop devient un bouclier (25 % des PV max).
	if shield_max > 0.0:
		shield_max = max_health * 0.25
		var overheal := before + amount - max_health
		if overheal > 0.0:
			shield = minf(shield + overheal, shield_max)
	health_changed.emit(health, max_health)


func add_xp(amount: int) -> void:
	if is_dead:
		return
	var gained := amount * xp_mult + _xp_frac
	_xp_frac = gained - floorf(gained)
	xp += int(gained)
	while xp >= xp_to_next:
		xp -= xp_to_next
		level += 1
		xp_to_next = xp_needed_for(level)
		leveled_up.emit(level)
	xp_changed.emit(xp, xp_to_next, level)


## XP pour passer du niveau `lvl` au suivant : 30, 47, 70, 97, 130, 167, 210…
## (environ niveau 6 à 1 min, 10 à 2 min, 12 à 3 min ; voir le test --xp-pace).
static func xp_needed_for(lvl: int) -> int:
	var n := lvl - 1
	return 30 + 15 * n + int(2.5 * n * n)


## Couleurs de la classe : armure, cape, braise (orbe, visière, projectiles).
func apply_class(c: Dictionary) -> void:
	var skin: Dictionary = GameData.skin_for(c.id)
	var tint: Color = skin.get("tint", c.get("model_tint", Color.WHITE))
	var rim: Color = skin.get("rim", c.get("rim", Color(0, 0, 0, 0)))
	var ember: Color = skin.get("ember", c.ember)
	_model.setup(HERO_MODEL % c.get("model", "Knight"), MODEL_SCALE, "hero", {
		"tint": tint, "metallic": c.get("metal", 0.15),
		"rim": rim,
	}, c.get("hide", []))
	_model.play("Idle", 0.0)
	# Plus d'orbe flottant : les magiciennes tirent du bout de leur bâton, les
	# autres frappent avec leur arme (la lumière reste, pour éclairer le personnage).
	var style: String = c.get("weapon", "orb")
	$AutoWeapon.style = style
	var magic: bool = $AutoWeapon.is_magic()
	$AutoWeapon.color = ember
	$AutoWeapon.muzzle = _staff_tip() if magic else null
	$AutoWeapon/Ember.visible = false
	$AutoWeapon/Sparks.emitting = false
	$AutoWeapon/Sparks.visible = false
	$AutoWeapon/Ember.material_override = _glow(ember, 7.0)
	$AutoWeapon/EmberLight.light_color = ember.lerp(Color.WHITE, 0.2)
	$AutoWeapon/EmberLight.light_energy = 2.2 if magic else 1.2
	ember_color = ember
	$AutoWeapon.projectile_material = _glow(ember.lerp(Color.WHITE, 0.25), 5.0)


## Repère placé à l'extrémité haute du bâton tenu en main (null sans bâton).
func _staff_tip() -> Node3D:
	if _model.model == null:
		return null
	var staff := _model.model.find_child("*Staff*", true, false) as MeshInstance3D
	if staff == null or staff.mesh == null:
		return null
	var box := staff.mesh.get_aabb()
	var tip := Node3D.new()
	tip.name = "StaffTip"
	var center := box.get_center()
	tip.position = Vector3(center.x, box.end.y - 0.15, center.z)
	staff.add_child(tip)
	return tip


func _glow(color: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m


# ---------- dash ----------

func is_invulnerable() -> bool:
	return _invulnerable_time > 0.0


## Recharge des charges, déclenchement et déplacement du dash.
func _update_dash(delta: float, direction: Vector3) -> void:
	_invulnerable_time -= delta
	if dash_left < dash_charges:
		dash_progress += delta / dash_recharge
		if dash_progress >= 1.0:
			dash_progress = 0.0
			dash_left += 1
	else:
		dash_progress = 0.0

	if Input.is_action_just_pressed("dash") and dash_left > 0 and _dash_time <= 0.0 and not frozen:
		dash_left -= 1
		_dash_time = dash_duration
		Sound.play("dash")
		_invulnerable_time = dash_invulnerability
		# Sans direction, on file droit devant soi.
		if direction.length_squared() > 0.01:
			_dash_dir = direction.normalized()
		else:
			_dash_dir = Vector3.FORWARD.rotated(Vector3.UP, _visual.rotation.y)
		_visual.rotation.y = atan2(-_dash_dir.x, -_dash_dir.z)
		_ghost_timer = 0.0
		_dash_hits.clear()
		if nameless_shroud:
			_invulnerable_time = maxf(_invulnerable_time, 1.0)
			_shroud_start()
			for enemy in get_tree().get_nodes_in_group("enemies"):
				if is_instance_valid(enemy) and enemy.global_position.distance_to(global_position) <= 6.0 and not enemy.get("puppet"):
					enemy.status_crack = mini(enemy.status_crack + 2, 5)
					enemy.status_crack_time = 4.0
			if get_tree().current_scene.get("mythic_trace"):
				get_tree().current_scene.mythic_fired_once("nameless_shroud")
		if faux_rank >= 0:
			_spawn_scythe()
		_dash_travelled = 0.0

	if _dash_time > 0.0:
		_dash_time -= delta
		var speed := dash_distance / dash_duration
		velocity = Vector3(_dash_dir.x * speed, 0.0, _dash_dir.z * speed)
		_dash_travelled += speed * delta
		if hanged_boots:
			while _dash_travelled >= 1.2:
				_dash_travelled -= 1.2
				GroundFire.get_for(get_tree().current_scene).add(global_position, 1.3, 2.0, 0.5 * $AutoWeapon.damage, "fire")
		if gallows_soles:
			while _dash_travelled >= 1.5:
				_dash_travelled -= 1.5
				var fire_damage = 0.75 * $AutoWeapon.hit_damage()
				GroundFire.get_for(get_tree().current_scene).add(global_position, 1.2, 3.0, fire_damage, "fire")
				if get_tree().current_scene.get("mythic_trace"):
					get_tree().current_scene.mythic_fired_once("gallows_soles")
		_ghost_timer -= delta
		if _ghost_timer <= 0.0:
			_ghost_timer = dash_duration / 4.0
			_spawn_ghost()
		if dash_damage_mult > 0.0:
			_dash_strike()
		if _dash_time <= 0.0:
			# Fin du dash : on garde l'élan à vitesse normale.
			velocity = _dash_dir * move_speed * speed_multiplier


## Image rémanente translucide du personnage (pose du moment), qui s'efface aussitôt.
func _spawn_ghost() -> void:
	if _model.model == null:
		return
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Color(ember_color, 0.4)
	var ghost: Node3D = _model.snapshot(mat)
	get_tree().current_scene.add_child(ghost)
	ghost.global_transform = _model.model.global_transform
	var tween := ghost.create_tween()
	tween.tween_property(mat, "albedo_color:a", 0.0, 0.3)
	tween.tween_callback(ghost.queue_free)


## Activer la semi-transparence du Linceul de l'Innommé (1 s).
func _shroud_start() -> void:
	if _shroud_overlay == null:
		_shroud_overlay = StandardMaterial3D.new()
		_shroud_overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_shroud_overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_shroud_overlay.albedo_color = Color(1, 1, 1, 0.5)
	for mi in _model.find_children("*", "MeshInstance3D", true, false):
		mi.material_overlay = _shroud_overlay
	get_tree().create_timer(1.0, false).timeout.connect(_clear_shroud)


func _clear_shroud() -> void:
	if not is_inside_tree():
		return
	for mi in _model.find_children("*", "MeshInstance3D", true, false):
		if is_instance_valid(mi) and mi.material_overlay == _shroud_overlay:
			mi.material_overlay = null
	_shroud_overlay = null


## Faux d'ombre : une lame tournoyante laissée au départ du dash, 2 s.
func _spawn_scythe() -> void:
	var blade := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(3.6, 0.08, 0.35)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.55, 0.35, 0.9)
	blade.mesh = mesh
	blade.material_override = mat
	get_tree().current_scene.add_child(blade)
	blade.global_position = global_position + Vector3(0, 0.8, 0)
	_scythes.append({"node": blade, "time": 2.0, "tick": 0.0})


func _update_scythes(delta: float) -> void:
	var damage: float = $AutoWeapon.damage * (0.6 + 0.2 * faux_rank)
	for s in _scythes.duplicate():
		var blade: MeshInstance3D = s.node
		s.time -= delta
		if s.time <= 0.0 or not is_instance_valid(blade):
			if is_instance_valid(blade):
				blade.queue_free()
			_scythes.erase(s)
			continue
		blade.rotate_y(delta * 12.0)
		s.tick -= delta
		if s.tick > 0.0:
			continue
		s.tick = 0.25  # quatre coups par seconde
		for enemy in get_tree().get_nodes_in_group("enemies"):
			var d: Vector3 = enemy.global_position - blade.global_position
			d.y = 0.0
			if d.length() < 1.9:
				enemy.take_damage(damage, d.normalized() * 4.0)


## Pas de l'ombre : chaque ennemi traversé pendant le dash est taillé une fois.
func _dash_strike() -> void:
	var damage: float = $AutoWeapon.damage * dash_damage_mult
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if enemy in _dash_hits or not is_instance_valid(enemy):
			continue
		var d: Vector3 = enemy.global_position - global_position
		d.y = 0.0
		if d.length() < 1.8:
			_dash_hits.append(enemy)
			enemy.take_damage(damage, _dash_dir * 10.0)


## Animation selon l'état : dash, saut, course (vitesse adaptée) ou repos.
func _update_animation() -> void:
	if _dash_time > 0.0:
		_model.play("Dodge_Forward", 0.05, 2.4)
		return
	if not is_on_floor():
		_model.play("Jump_Idle", 0.15)
		return
	var h := Vector2(velocity.x, velocity.z).length()
	if h > 0.6:
		_model.play("Running_A", 0.12, clampf(h / 8.0, 0.7, 1.8))
	else:
		_model.play("Idle", 0.2)
