extends CharacterBody3D
const Terrain := preload("res://scripts/terrain.gd")
## Ennemi de base : fonce vers le joueur et l'abîme au contact.

signal died(enemy: Node3D)

const Pickup := preload("res://scripts/pickup.gd")
const DamageNumber := preload("res://scripts/damage_number.gd")
const MAX_GEMS := 120
## Bonus au sol au plus (chacun porte sa propre lumière) : au-delà, plus de butin.
const MAX_PICKUPS := 24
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
	"mage": {"scene": preload("res://assets/models/kaykit/skeletons/Skeleton_Mage.glb"),
		"scale": 0.74, "move": "Running_A", "ref_speed": 5.0},
}
## Corps qui s'effondrent en même temps, au plus (au-delà : disparition immédiate).
const MAX_DYING := 12
const MAX_DEATH_FX_PER_FRAME := 6
const MAX_NEW_GEMS_PER_FRAME := 8
## Distance en deçà de laquelle un poursuiveur calcule sa propre direction exacte ;
## au-delà, il suit la direction partagée de sa case (voir enemy_spawner.gd).
const CROWD_EXACT_DIST := 6.0
## Au-delà de cette distance, move_and_slide n'est appelé qu'une image sur trois.
const SLIDE_LOD_DIST := 18.0
const SLIDE_LOD_EVERY := 3

## Voile blanc posé sur le modèle pendant un instant quand il est touché.
static var _flash_mat: StandardMaterial3D
static var _numbers_frame := -1
static var _numbers_count := 0
static var _death_fx_frame := -1
static var _death_fx_count := 0
static var _new_gems_frame := -1
static var _new_gems_count := 0
static var _last_new_gem: Node = null
## Guillotine : rang de la fusion (-1 = inactive).
static var guillotine_rank := -1
## Résistances déjà signalées (« résiste » / « vulnérable ») : type|élément.
static var _resist_seen := {}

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
## Créature de la carte (creatures.gd) à la place d'un squelette ; "" = squelette.
var creature := ""
var eye_color := Color(1.0, 0.15, 0.05)
## Liseré de la silhouette (couleur de la carte), appliqué par enemy_renderer.gd.
var rim_color := Color(0, 0, 0, 0)
## Durée pendant laquelle il sort de terre (immobile, inoffensif).
var spawn_time := 0.9
## AnimationPlayer (squelette) ou lecteur GPU (Vat.Player) selon `_vat`.
var _anim
const VatPlayer := preload("res://scripts/autoload/vat.gd").Player
const Creatures := preload("res://scripts/creatures.gd")
const Elements := preload("res://scripts/elements.gd")
const Gear := preload("res://scripts/gear.gd")
var _vat := false
var _vat_base := Transform3D.IDENTITY
var _model_node: Node3D
var _renderer: Node
## Éclat blanc restant après un coup (rendu GPU).
var _flash_time := 0.0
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
var resist := {}
var status_frost := 0
var status_frost_time := 0.0
var status_frozen := false
var status_frozen_time := 0.0
var status_freeze_immune := 0.0
var status_burn_dps := 0.0
var status_burn_time := 0.0
var status_poison_charges := 0
var status_poison_dps := 0.0
var status_poison_time := 0.0
var status_crack := 0
var status_crack_time := 0.0
var status_flags := 0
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
## Multijoueur : numéro commun à toutes les machines. Chez un invité, l'ennemi est
## une copie (`puppet`) qui suit la position envoyée par l'hôte ; ses coups reçus
## partent chez l'hôte, seul juge de sa mort.
## Type (enemy_spawner.gd, KINDS) et comportement : melee, ranged (tire de loin),
## charger (fonce), exploder (explose au contact), blinker (se téléporte).
var kind := "minion"
var behavior := "melee"
## Taille du modèle et teinte du corps (alpha 0 = aucune).
var model_scale := 1.0
var body_tint := Color(0, 0, 0, 0)
var _beh_state := ""
var _beh_time := 0.0
var _beh_timer := randf_range(1.5, 3.5)
var _beh_dir := Vector3.ZERO
var _act_time := 0.0
var net_id := 0
var puppet := false
var net_pos := Vector3.ZERO
var net_yaw := 0.0
var _retarget_timer := 0.0
## Index dans le tableau du horde_system (facilite le retrait O(1)).
var horde_index := -1
## Index dans le batch du rendu GPU (MultiMesh), pour retrait O(1).
var vat_batch_index := -1


func _ready() -> void:
	add_to_group("enemies")
	health = max_health
	_target = get_tree().get_first_node_in_group("player")
	if has_node("Model"):
		_build_model()
	_meshes = find_children("*", "MeshInstance3D", true, false)
	if get_parent().has_method("separation"):
		_spawner = get_parent()
		if not puppet and not is_in_group("bosses") and get_script() == preload("res://scripts/enemy.gd") \
				and _spawner.get("horde") != null:
			_spawner.horde.register(self)
	if _flash_mat == null:
		_flash_mat = StandardMaterial3D.new()
		_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_flash_mat.albedo_color = Color(1, 1, 1, 0.75)


func _physics_process(delta: float) -> void:
	var prof_t := Prof.t()
	_physics_step(delta)
	Prof.add(&"ennemis", prof_t)


func _physics_step(delta: float) -> void:
	if puppet:
		_puppet_physics(delta)
		return
	if Net.active:
		_retarget_timer -= delta
		if _retarget_timer <= 0.0:
			_retarget_timer = 0.4
			_target = nearest_hero(global_position)
	if not _grounded:
		velocity.y -= _gravity * delta
	if spawn_time > 0.0:
		# Sort de terre : immobile et inoffensif.
		spawn_time -= delta
		velocity.x = 0.0
		velocity.z = 0.0
		_slide(delta)
		if spawn_time <= 0.0 and _anim:
			_anim.play(_move_anim, 0.2)
			_anim.speed_scale = clampf(move_speed / _ref_speed, 0.6, 2.2)
		return

	if status_frozen:
		velocity.x = 0.0
		velocity.z = 0.0
		status_frozen_time -= delta
		if status_frozen_time <= 0.0:
			status_frozen = false
			slow_factor = 1.0
			slow_time = 0.0
		_slide(delta)
		return

	_tick_act(delta)
	if behavior != "melee" and is_instance_valid(_target) and _behave(delta):
		_cooldown -= delta
		_knock = _knock.move_toward(Vector3.ZERO, 30.0 * delta)
		velocity.x += _knock.x
		velocity.z += _knock.z
		_slide(delta)
		return
	var target_dist := -1.0
	_cooldown -= delta
	if is_instance_valid(_target):
		var to_target := _target.global_position - global_position
		to_target.y = 0.0
		var dist_sq := to_target.length_squared()
		var dir := Vector3.ZERO
		if dist_sq <= CROWD_EXACT_DIST * CROWD_EXACT_DIST:
			# Près : la direction exacte sert au contact et à la rotation.
			target_dist = sqrt(dist_sq)
			if target_dist > 0.05:
				dir = to_target / target_dist
		else:
			# Loin : direction partagée de la case, calculée une fois par tick.
			if _spawner and _spawner.has_method("cell_dir"):
				dir = _spawner.cell_dir(global_position)
			if dir == Vector3.ZERO:
				# Filet de sécurité si la case n'a pas de direction (pas de cible).
				target_dist = sqrt(dist_sq)
				if target_dist > 0.05:
					dir = to_target / target_dist
			else:
				# Distance réelle : le niveau de détail de _slide commence à SLIDE_LOD_DIST.
				target_dist = sqrt(dist_sq)
		var push := Vector3.ZERO
		if _spawner:
			var pt := Prof.t()
			push = _spawner.crowd_push(self, spacing)
			Prof.add(&"ennemis_separation", pt)
		if dir != Vector3.ZERO:
			var speed := move_speed
			# Collé au joueur : on cesse d'avancer (évite que toute la horde s'entasse).
			if target_dist >= 0.0 and target_dist <= contact_range * 0.6:
				speed = 0.0
			if slow_time > 0.0:
				slow_time -= delta
				speed *= slow_factor
			velocity.x = dir.x * speed + _knock.x + push.x
			velocity.z = dir.z * speed + _knock.z + push.z
			rotation.y = atan2(-dir.x, -dir.z)
		if target_dist >= 0.0 and target_dist < contact_range and _cooldown <= 0.0 \
				and _within_height(_target) and _target.is_in_group("player"):
			_target.take_damage(contact_damage)
			_cooldown = damage_cooldown

	_knock = _knock.move_toward(Vector3.ZERO, 30.0 * delta)
	_slide(delta, target_dist)


## `knockback` : poussée horizontale reçue (direction du coup x force).
## `element` : gel, feu, poison, chaos ou "" (physique) ; `is_crit` : coup critique (Guillotine).
func take_damage(amount: float, knockback := Vector3.ZERO, element := "", is_crit := false) -> void:
	if health <= 0.0:
		return
	if puppet:
		## Invité : applique ses propres bonus avant d'envoyer à l'hôte.
		var local_amount := amount
		if element != "" and Elements.damage_bonus.has(element):
			local_amount *= 1.0 + float(Elements.damage_bonus[element]) / 100.0
		if element != "" and Elements.pen.has(element) and not resist.is_empty() and resist.has(element):
			var res_val: float = float(resist[element])
			if res_val > 0.0:
				local_amount *= Elements.res_mult(maxf(res_val - float(Elements.pen[element]) / 100.0, 0.0), element) / Elements.res_mult(res_val, element)
		_puppet_hit(local_amount, knockback, element)
		return
	var res := 0.0
	if element != "" and not resist.is_empty():
		res = float(resist.get(element, 0.0))
	if not Elements.remote_hit:
		if element != "" and Elements.damage_bonus.has(element):
			amount *= 1.0 + float(Elements.damage_bonus[element]) / 100.0
		if element != "" and Elements.pen.has(element) and res > 0.0:
			res = maxf(res - float(Elements.pen[element]) / 100.0, 0.0)
	var final_amount: float = amount * Elements.res_mult(res, element)
	if status_crack > 0:
		final_amount *= 1.0 + 0.03 * status_crack
	health -= final_amount
	Sound.play("hit")
	_maybe_show_resist(element, res)
	_hit_feedback(final_amount, knockback, element)
	var killed := health <= 0.0
	if is_crit and guillotine_rank >= 0 and health > 0.0 and health <= max_health * 0.15 and not is_guardian():
		health = 0.0
		killed = true
	if killed:
		Sound.play("death")
		_drop_gem()
		died.emit(self)
		_die()
	else:
		# Petit « pop » visuel quand on est touché (sur le modèle seul : agrandir le
		# corps physique de 20 ennemis d'un coup d'épée faisait ramer la physique).
		_apply_status(element, final_amount)
		var model := get_node_or_null("Model")
		if model and not _vat:
			var tween := create_tween()
			tween.tween_property(model, "scale", Vector3.ONE * 1.25, 0.05)
			tween.tween_property(model, "scale", Vector3.ONE, 0.1)


func _drop_gem() -> void:
	if death_fx != null:
		var frame := Engine.get_physics_frames()
		if frame != _death_fx_frame:
			_death_fx_frame = frame
			_death_fx_count = 0
		_death_fx_count += 1
		if _death_fx_count <= MAX_DEATH_FX_PER_FRAME:
			var fx := death_fx.instantiate()
			fx.position = global_position + Vector3.UP * 0.8
			get_tree().current_scene.add_child.call_deferred(fx)
	if gem_scene == null:
		return
	var gems_count := get_tree().get_node_count_in_group("gems")
	if gems_count >= MAX_GEMS:
		# Trop d'âmes au sol : on grossit une âme existante au lieu d'en créer une.
		_add_xp_to_existing_gem()
	else:
		var frame := Engine.get_physics_frames()
		if frame != _new_gems_frame:
			_new_gems_frame = frame
			_new_gems_count = 0
			_last_new_gem = null
		_new_gems_count += 1
		if _new_gems_count > MAX_NEW_GEMS_PER_FRAME:
			_add_xp_to_existing_gem()
		else:
			var gem := gem_scene.instantiate()
			gem.value = xp_value
			gem.position = Terrain.on_ground(global_position)
			get_tree().current_scene.add_child.call_deferred(gem)
			_last_new_gem = gem
	if randf() < pickup_chance and get_tree().get_node_count_in_group("pickups") < MAX_PICKUPS:
		var pickup := Pickup.new()
		pickup.kind = Pickup.random_kind()
		pickup.position = Terrain.on_ground(global_position + Vector3(0.6, 0.0, 0.0))
		get_tree().current_scene.add_child.call_deferred(pickup)
	# Élite : 4 % de pièce commune pour le joueur local.
	if has_meta("elite") and randf() < 0.04 and not is_guardian():
		var slot: String = Gear.SLOTS[randi() % Gear.SLOTS.size()]
		var piece: Dictionary = Gear.generate_piece("common", slot, 1, "", 0)
		var msg := GameData.add_gear(piece)
		var scene := get_tree().current_scene
		if scene and scene.get("_hud"):
			scene._hud.show_toast("Butin d'élite : %s" % msg)


func _add_xp_to_existing_gem() -> void:
	if _last_new_gem and is_instance_valid(_last_new_gem):
		_last_new_gem.value += xp_value
		return
	var gems := get_tree().get_nodes_in_group("gems")
	if gems.size() > 0:
		gems[randi() % gems.size()].value += xp_value


## Recul, flash blanc et chiffre de dégâts.
func _hit_feedback(amount: float, knockback: Vector3, element := "") -> void:
	knockback.y = 0.0
	_knock += knockback * knockback_scale
	if _vat:
		_flash_time = 0.07
	else:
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
	number.element = element
	number.position = global_position + Vector3(0, number_height * scale.y + randf() * 0.3, 0)
	get_tree().current_scene.add_child.call_deferred(number)


func _apply_status(element: String, damage: float) -> void:
	match element:
		"fire":
			var new_burn: float = damage * 0.2
			if new_burn >= status_burn_dps or status_burn_time <= 0.0:
				status_burn_dps = new_burn
				status_burn_time = 3.0
		"poison":
			if status_poison_charges < 10:
				status_poison_charges += 1
				status_poison_dps += damage * 0.04
				status_poison_time = maxf(status_poison_time, 5.0)
		"chaos":
			if status_crack < 5:
				status_crack += 1
				status_crack_time = 4.0
		"ice":
			if status_freeze_immune > 0.0 or status_frozen:
				return
			status_frost_time = 3.0  # les charges de froid retombent 3 s après le dernier coup
			if is_in_group("bosses"):
				status_frost = mini(status_frost + 1, 5)  # gardien : ralenti, jamais gelé
			else:
				status_frost += 1
				if status_frost >= 5:
					status_frost = 0
					status_frozen = true
					status_frozen_time = 1.5
					status_freeze_immune = 4.0


## Nouvelle partie : les mentions « résiste » / « vulnérable » réapparaissent.
static func reset_resist_seen() -> void:
	_resist_seen.clear()


func _maybe_show_resist(element: String, res: float) -> void:
	if element == "":
		return
	if res <= 0.01 and res >= -0.01:
		return
	var key := kind + "|" + element
	if _resist_seen.has(key):
		return
	_resist_seen[key] = true
	var label := Label3D.new()
	label.text = "résiste" if res > 0.0 else "vulnérable"
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.fixed_size = true
	label.pixel_size = 0.001
	label.font_size = 28
	label.outline_size = 8
	label.outline_modulate = Color(0, 0, 0, 0.85)
	label.modulate = Elements.COLORS.get(element, Color.WHITE)
	label.render_priority = 12
	label.position = global_position + Vector3(0, number_height * scale.y + 0.8, 0)
	get_tree().current_scene.add_child.call_deferred(label)
	var tween := label.create_tween().set_parallel()
	tween.tween_property(label, "position:y", label.position.y + 0.5, 0.5)
	tween.tween_property(label, "modulate:a", 0.0, 0.4).set_delay(0.3)
	tween.chain().tween_callback(label.queue_free)


func _end_flash() -> void:
	for m in _meshes:
		if is_instance_valid(m):
			m.material_overlay = null


# ---------- modèle animé ----------

func _build_model() -> void:
	if creature != "" and Creatures.has(creature):
		_build_creature()
	elif not _try_vat():
		_build_skeleton()


## Créature générée : dessinée et animée sur le GPU (enemy_renderer.gd,
## creature.gdshader). Sans moteur de rendu (cas isolé), un simple maillage fixe.
func _build_creature() -> void:
	var d: Dictionary = Creatures.data(creature)
	_model_node = $Model
	_move_anim = Creatures.MOVE
	_ref_speed = d.ref_speed
	_anim = Creatures.Player.new()
	var renderer := get_tree().get_first_node_in_group("enemy_renderer")
	if renderer:
		_vat = true
		_vat_base = Transform3D(Basis(Vector3.UP, PI).scaled(Vector3.ONE * model_scale), Vector3.ZERO)
		variant = "c:" + creature
		renderer.register(self)
		_renderer = renderer
	else:
		var mi := MeshInstance3D.new()
		mi.mesh = d.mesh
		mi.scale = Vector3.ONE * model_scale
		mi.rotation.y = PI
		$Model.add_child(mi)
	if spawn_time > 0.0:
		_anim.play("Spawn_Ground_Skeletons")
		_anim.speed_scale = 1.6
	else:
		_anim.play(_move_anim)


## Animation sur le GPU (autoload/vat.gd) si le modèle est déjà cuit : aucun nœud de
## modèle, l'ennemi est dessiné par enemy_renderer.gd.
func _try_vat() -> bool:
	if not Vat.ready_for(variant):
		return false
	var renderer := get_tree().get_first_node_in_group("enemy_renderer")
	if renderer == null:
		return false
	var v: Dictionary = VARIANTS.get(variant, VARIANTS.minion)
	var d: Dictionary = Vat.data(variant)
	_vat = true
	_model_node = $Model
	_vat_base = Transform3D(Basis(Vector3.UP, PI).scaled(Vector3.ONE * v.scale * model_scale), Vector3.ZERO) * d.xform
	_anim = VatPlayer.new(d.anims)
	_move_anim = v.move
	_ref_speed = v.ref_speed
	if eye_color != renderer.eye_color:
		renderer.set_eye_color(eye_color)
	renderer.register(self)
	_renderer = renderer
	if spawn_time > 0.0 and _anim.has_animation("Spawn_Ground_Skeletons"):
		_anim.play("Spawn_Ground_Skeletons")
		_anim.speed_scale = 1.6
	else:
		spawn_time = 0.0
		_anim.play(_move_anim)
	return true


## Position du modèle pour le rendu GPU (interpolée entre deux images physiques).
func vat_transform() -> Transform3D:
	return _model_node.get_global_transform_interpolated() * _vat_base


## Écran de mort : la scène DeathFeast anime quelques squelettes avec d'autres gestes,
## qui ne sont pas cuits. On leur rend un vrai squelette animé.
func use_skeleton_model() -> void:
	if not _vat or creature != "":
		return
	_vat = false
	if _renderer and is_instance_valid(_renderer):
		_renderer.unregister(self)
	set_process(true)  # réactive l'avance manuelle de l'animation squelette
	_build_skeleton()
	_meshes = find_children("*", "MeshInstance3D", true, false)


func _exit_tree() -> void:
	if _vat and _renderer and is_instance_valid(_renderer):
		_renderer.unregister(self)
	if horde_index >= 0 and _spawner and _spawner.horde:
		_spawner.horde.unregister(self)


func _build_skeleton() -> void:
	var v: Dictionary = VARIANTS.get(variant, VARIANTS.minion)
	var model: Node3D = v.scene.instantiate()
	model.scale = Vector3.ONE * v.scale * model_scale
	model.rotation.y = PI
	$Model.add_child(model)
	var merged := merge_skinned(model, variant)
	ModelStyle.apply(model, "undead", {"tint": body_tint} if body_tint.a > 0.0 else {})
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
		for n in [_move_anim, "Spawn_Ground_Skeletons", "Death_C_Skeletons", "Spellcast_Shoot", "Taunt"]:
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
	if horde_index >= 0 and _spawner and _spawner.horde:
		_spawner.horde.unregister(self)
	var crowded := get_tree().get_node_count_in_group("dying") >= MAX_DYING
	if _anim == null or not _anim.has_animation("Death_C_Skeletons") or crowded:
		queue_free()
		return
	add_to_group("dying")
	_anim.speed_scale = 1.4
	_anim.play("Death_C_Skeletons", 0.05)
	get_tree().create_timer(1.1, false).timeout.connect(queue_free)


func _process(delta: float) -> void:
	var prof_t := Prof.t()
	_process_step(delta)
	Prof.add(&"ennemis_anim", prof_t)


func _process_step(delta: float) -> void:
	if _vat or creature != "":
		_anim.advance(delta)
		_flash_time -= delta
		return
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


## Vrai si l'ennemi est un gardien (pas affecté par Guillotine).
func is_guardian() -> bool:
	return is_in_group("bosses") or is_in_group("guardians")


## Vrai si `target` est à hauteur de contact (ni au-dessus de la tête, ni en dessous).
func _within_height(target: Node3D) -> bool:
	var dy := target.global_position.y - global_position.y
	return dy < hit_height and dy > -hit_height


# ---------- multijoueur ----------

## Héros vivant le plus proche (joueur local ou allié), ou null.
func nearest_hero(from: Vector3) -> Node3D:
	var best: Node3D = null
	var best_d := INF
	for h in get_tree().get_nodes_in_group("heroes"):
		if h.get("is_dead"):
			continue
		var d: float = from.distance_squared_to(h.global_position)
		if d < best_d:
			best_d = d
			best = h
	return best


## Copie chez un invité : glisse vers la position de l'hôte et blesse le joueur
## local à son contact (chaque joueur gère les coups qu'il reçoit).
func _puppet_physics(delta: float) -> void:
	_tick_act(delta)
	# Téléportation (ou gros écart) : on saute directement à la position de l'hôte.
	if global_position.distance_squared_to(net_pos) > 25.0:
		global_position = net_pos
		reset_physics_interpolation()
	if spawn_time > 0.0:
		spawn_time -= delta
		if spawn_time <= 0.0 and _anim:
			_anim.play(_move_anim, 0.2)
			_anim.speed_scale = clampf(move_speed / _ref_speed, 0.6, 2.2)
	var k := clampf(12.0 * delta, 0.0, 1.0)
	global_position = global_position.lerp(net_pos, k)
	rotation.y = lerp_angle(rotation.y, net_yaw, k)
	_cooldown -= delta
	if spawn_time > 0.0 or not is_instance_valid(_target) or _target.is_dead:
		return
	var to := _target.global_position - global_position
	to.y = 0.0
	if to.length() < contact_range and _cooldown <= 0.0 and _within_height(_target):
		_target.take_damage(contact_damage)
		_cooldown = damage_cooldown


## Coup porté à une copie : effet immédiat ici, dégâts envoyés à l'hôte.
func _puppet_hit(amount: float, knockback: Vector3, element := "") -> void:
	health -= amount
	Sound.play("hit")
	_hit_feedback(amount, knockback, element)
	if Net.game:
		Net.game.queue_damage(net_id, amount, knockback, element)


## L'hôte annonce sa mort : âmes et objets tombent ici aussi (butin propre à chacun).
func remote_die() -> void:
	if not is_inside_tree() or not is_in_group("enemies"):
		return
	health = 0.0
	Sound.play("death")
	_drop_gem()
	died.emit(self)
	_die()


# ---------- comportements ----------

const Hazards := preload("res://scripts/hazards.gd")


## Joue une animation ponctuelle (tir, préparation), puis reprend la course.
func act(anim_name: String, duration: float) -> void:
	if _anim == null or not _anim.has_animation(anim_name) or spawn_time > 0.0:
		return
	_anim.play(anim_name, 0.08)
	_anim.speed_scale = 1.5
	_act_time = duration


func _tick_act(delta: float) -> void:
	if _act_time > 0.0:
		_act_time -= delta
		if _act_time <= 0.0 and _anim and health > 0.0:
			_anim.play(_move_anim, 0.2)
			_anim.speed_scale = clampf(move_speed / _ref_speed, 0.6, 2.2)


## Vrai si le comportement décide du mouvement à cette image.
func _behave(delta: float) -> bool:
	var to := _target.global_position - global_position
	to.y = 0.0
	var dist := to.length()
	var dir := to / dist if dist > 0.01 else Vector3.FORWARD
	_beh_timer -= delta
	match behavior:
		"ranged":
			return _ranged(delta, dist, dir)
		"charger":
			return _charger(delta, dist, dir)
		"exploder":
			return _exploder(delta, dist)
		"blinker":
			return _blinker(delta, dist)
		"fleer":
			return _flee(delta, dist, dir)
	return false


func _stand(dir: Vector3) -> void:
	velocity.x = 0.0
	velocity.z = 0.0
	if dir.length_squared() > 0.01:
		rotation.y = atan2(-dir.x, -dir.z)


## Mage : garde ses distances et lance un trait magique visé.
func _ranged(delta: float, dist: float, dir: Vector3) -> bool:
	if _beh_state == "cast":
		_beh_time -= delta
		_stand(dir)
		if _beh_time <= 0.0:
			_beh_state = ""
		return true
	if _beh_timer <= 0.0 and dist < 17.0:
		_beh_timer = randf_range(2.6, 3.6)
		_beh_state = "cast"
		_beh_time = 0.5
		_stand(dir)
		act("Spellcast_Shoot", 0.6)
		var from := global_position + Vector3.UP * 1.3 + dir * 0.6
		var aim := _target.global_position + Vector3.UP * 0.9 - from
		Hazards.bolt(get_tree(), from, aim, 11.0, contact_damage * 0.8, eye_color, 0.3, net_id)
		return true
	if dist < 7.0:
		# Trop près : il recule en gardant l'œil sur sa cible.
		velocity.x = -dir.x * move_speed * 0.7
		velocity.z = -dir.z * move_speed * 0.7
		rotation.y = atan2(-dir.x, -dir.z)
		return true
	return false


## Chargeur : se fige un instant, puis fonce en ligne droite.
func _charger(delta: float, dist: float, dir: Vector3) -> bool:
	if _beh_state == "windup":
		_beh_time -= delta
		_stand(_beh_dir)
		if _beh_time <= 0.0:
			_beh_state = "dash"
			_beh_time = 0.5
		return true
	if _beh_state == "dash":
		_beh_time -= delta
		velocity.x = _beh_dir.x * move_speed * 3.4
		velocity.z = _beh_dir.z * move_speed * 3.4
		if dist < contact_range + 0.4 and _cooldown <= 0.0 and _within_height(_target) \
				and _target.is_in_group("player"):
			_target.take_damage(contact_damage * 1.3)
			_cooldown = damage_cooldown
		if _beh_time <= 0.0:
			_beh_state = ""
			_beh_timer = randf_range(3.0, 4.5)
		return true
	if _beh_timer <= 0.0 and dist < 9.0 and dist > 2.5:
		_beh_state = "windup"
		_beh_time = 0.45
		_beh_dir = dir
		act("Taunt", 0.45)
		return true
	return false


## Kamikaze : allume sa mèche près d'une cible, puis explose (cercle annoncé au sol).
func _exploder(delta: float, dist: float) -> bool:
	if _beh_state == "fuse":
		_beh_time -= delta
		_stand(Vector3.ZERO)
		var model := get_node_or_null("Model")
		if model:
			model.scale = Vector3.ONE * (1.0 + 0.12 * sin(_beh_time * 40.0))
		if _beh_time <= 0.0:
			_beh_state = "done"
			take_damage(health + 1.0)
		return true
	if dist < 2.4 and _beh_state == "":
		_beh_state = "fuse"
		_beh_time = 0.75
		Hazards.zone(get_tree(), global_position, 3.2, 0.75, contact_damage * 2.2, Color(1.0, 0.45, 0.15))
		return true
	return false


## Téléporteur : disparaît et resurgit à côté de sa cible, puis marque une pause.
func _blinker(delta: float, dist: float) -> bool:
	if _beh_state == "stun":
		_beh_time -= delta
		_stand((_target.global_position - global_position))
		if _beh_time <= 0.0:
			_beh_state = ""
		return true
	if _beh_timer <= 0.0 and dist > 6.0 and dist < 28.0:
		_beh_timer = randf_range(4.5, 7.0)
		Hazards.puff(get_tree(), global_position)
		var side := Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU)
		global_position = Terrain.on_ground(_target.global_position + side * 2.8, 0.3)
		reset_physics_interpolation()
		Hazards.puff(get_tree(), global_position)
		_beh_state = "stun"
		_beh_time = 0.5
		return true
	return false


## Fuyard (élite porte-relique) : s'éloigne du héros le plus proche.
func _flee(delta: float, dist: float, dir: Vector3) -> bool:
	# S'éloigne en gardant une distance, sans attaquer.
	var speed := move_speed * 1.15
	if slow_time > 0.0:
		slow_time -= delta
		speed *= slow_factor
	velocity.x = -dir.x * speed
	velocity.z = -dir.z * speed
	rotation.y = atan2(dir.x, dir.z)  # opposé à la direction du joueur
	return true


# ---------- relief ----------

## Vrai quand l'ennemi est posé sur le sol (relief, voir terrain.gd).
var _grounded := false


## Déplacement : collisions avec le décor (move_and_slide), puis posé sur le relief
## par le calcul de la hauteur du sol. Le sol n'est pas testé par la physique des
## ennemis (couche 5) : avec la horde, c'était bien trop coûteux.
func _slide(delta := 0.0, target_dist := -1.0) -> void:
	var should_slide := true
	var horizontal_speed := Vector2(velocity.x, velocity.z).length()
	# Un ennemi immobile au sol n'appelle pas move_and_slide.
	var g := Terrain.height_fast(global_position.x, global_position.z)
	if horizontal_speed < 0.01 and global_position.y <= g + 0.3:
		should_slide = false
	# Loin de la cible : move_and_slide seulement une image sur SLIDE_LOD_EVERY,
	# décalé par ennemi (créneau tiré au _ready, comme _anim_slot).
	elif target_dist > SLIDE_LOD_DIST:
		var frame := Engine.get_physics_frames()
		if (frame + _anim_slot) % SLIDE_LOD_EVERY != 0:
			should_slide = false
	if should_slide:
		var pt := Prof.t()
		move_and_slide()
		Prof.add(&"ennemis_move_and_slide", pt)
	else:
		global_position += Vector3(velocity.x, 0.0, velocity.z) * delta
	var g2 := Terrain.height_fast(global_position.x, global_position.z)
	if global_position.y <= g2 + 0.3 and velocity.y <= 0.5:
		global_position.y = g2
		velocity.y = 0.0
		_grounded = true
	else:
		_grounded = false
