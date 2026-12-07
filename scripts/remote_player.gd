extends Node3D
## Allié en multijoueur : copie du personnage d'un autre joueur, déplacée d'après
## l'état qu'il envoie (position, orientation, animation, PV, à terre).
## Ses tirs et coups d'épée sont rejoués ici pour l'image seulement : les dégâts,
## eux, passent par l'hôte.

const CharacterModel := preload("res://scripts/character_model.gd")
const AutoWeapon := preload("res://scripts/auto_weapon.gd")
const PROJECTILE := preload("res://scenes/projectile.tscn")
const HERO_MODEL := "res://assets/models/kaykit/adventurers/%s.glb"
const MODEL_SCALE := 0.78
## Temps passé près d'un allié à terre pour le relever.
const REVIVE_TIME := 3.0
const REVIVE_RANGE := 2.4

var peer_id := 0
var player_name := "Joueur"
var class_id := "knight"
var health := 100.0
var max_health := 100.0
var level := 1
var is_dead := false
## Progression du relevé (0 à REVIVE_TIME), tenue par le joueur local qui aide.
var revive_progress := 0.0
var ember := Color(1.0, 0.55, 0.2)

var _model: Node3D
var _weapon: Node3D
var _label: Label3D
var _bar: Label3D
var _light: OmniLight3D
var _target_pos := Vector3.ZERO
var _target_yaw := 0.0
var _has_state := false


func _ready() -> void:
	add_to_group("heroes")
	add_to_group("allies")
	var c := GameData.get_class_data(class_id)
	ember = c.ember
	_model = CharacterModel.new()
	add_child(_model)
	_model.setup(HERO_MODEL % c.get("model", "Knight"), MODEL_SCALE, "hero", {
		"tint": c.get("model_tint", Color.WHITE), "metallic": c.get("metal", 0.15),
		"rim": c.get("rim", Color(0, 0, 0, 0)),
	}, c.get("hide", []))
	_model.play("Idle", 0.0)

	# Arme « vitrine » : sert à rejouer les tirs et les traînées d'épée, sans viser ni frapper.
	_weapon = AutoWeapon.new()
	_weapon.style = c.get("weapon", "orb")
	_weapon.color = ember
	_weapon.projectile_scene = PROJECTILE
	_weapon.position = Vector3(0.55, 1.95, 0.15)
	_weapon.set_physics_process(false)
	add_child(_weapon)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = ember.lerp(Color.WHITE, 0.25)
	mat.emission_enabled = true
	mat.emission = ember.lerp(Color.WHITE, 0.25)
	mat.emission_energy_multiplier = 5.0
	_weapon.projectile_material = mat

	_light = OmniLight3D.new()
	_light.light_color = ember.lerp(Color.WHITE, 0.2)
	_light.light_energy = 1.2
	_light.omni_range = 5.0
	_light.position = Vector3(0, 2.0, 0)
	add_child(_light)

	_label = _tag(player_name, 46, ember.lerp(Color.WHITE, 0.45), 2.65)
	_bar = _tag("", 30, Color(0.85, 0.25, 0.2), 2.35)


func _tag(text: String, size: int, color: Color, height: float) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.modulate = color
	l.outline_size = 10
	l.outline_modulate = Color(0, 0, 0, 0.85)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.fixed_size = false
	l.pixel_size = 0.006
	l.position = Vector3(0, height, 0)
	add_child(l)
	return l


## data : [position, orientation, animation, vitesse d'anim, PV, PV max, à terre, niveau]
func apply_state(data: Array) -> void:
	if data.size() < 8:
		return
	_target_pos = data[0]
	_target_yaw = data[1]
	var anim: String = data[2]
	health = data[4]
	max_health = maxf(data[5], 1.0)
	var dead: bool = data[6]
	level = data[7]
	if not _has_state or global_position.distance_to(_target_pos) > 8.0:
		global_position = _target_pos
		_model.rotation.y = _target_yaw
		_has_state = true
	if dead != is_dead:
		is_dead = dead
		if dead:
			remove_from_group("heroes")
			_model.play("Death_A", 0.1)
		else:
			add_to_group("heroes")
			revive_progress = 0.0
			_model.play("Idle", 0.1)
	if not is_dead and anim != "":
		_model.play(anim, 0.12, data[3])
	_refresh_tag()


func _process(delta: float) -> void:
	global_position = global_position.lerp(_target_pos, clampf(18.0 * delta, 0.0, 1.0))
	_model.rotation.y = lerp_angle(_model.rotation.y, _target_yaw, clampf(18.0 * delta, 0.0, 1.0))


func _refresh_tag() -> void:
	if is_dead:
		if revive_progress > 0.0:
			_bar.text = "Relève… %d %%" % roundi(revive_progress / REVIVE_TIME * 100.0)
			_bar.modulate = Color(0.55, 0.95, 0.55)
		else:
			_bar.text = "À TERRE : reste près de lui pour le relever"
			_bar.modulate = Color(1.0, 0.3, 0.25)
	else:
		var blocks := roundi(health / max_health * 10.0)
		_bar.text = "Niv. %d  %s" % [level, "■".repeat(blocks) + "□".repeat(10 - blocks)]
		_bar.modulate = Color(0.85, 0.25, 0.2).lerp(Color(0.5, 0.9, 0.5), health / max_health)


func set_revive_progress(value: float) -> void:
	if not is_equal_approx(value, revive_progress):
		revive_progress = value
		_refresh_tag()


# ---------- effets rejoués ----------

func gesture(anim: String, speed: float) -> void:
	if not is_dead:
		_model.upper_action(anim, speed)


func shot(origin: Vector3, direction: Vector3, style: String) -> void:
	_weapon.style = style
	_weapon.fire_cosmetic(origin, direction)


func slash(origin: Vector3, direction: Vector3, reach: float, arc: float) -> void:
	_weapon._slash_fx(origin, direction, reach, arc)
	_weapon._swing += 1
