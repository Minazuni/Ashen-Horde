extends Node3D
## Allié en multijoueur : copie du personnage d'un autre joueur, déplacée d'après
## l'état qu'il envoie (position, orientation, animation, PV, à terre).
## Ses tirs et coups d'épée sont rejoués ici pour l'image seulement : les dégâts,
## eux, passent par l'hôte.

const Mastery := preload("res://scripts/mastery.gd")
const CharacterModel := preload("res://scripts/character_model.gd")
const AutoWeapon := preload("res://scripts/auto_weapon.gd")
const PROJECTILE := preload("res://scenes/projectile.tscn")
const HERO_MODEL := "res://assets/models/kaykit/adventurers/%s.glb"
const MODEL_SCALE := 0.78
## Temps passé près d'un allié à terre pour le relever.
const REVIVE_TIME := 3.0
const REVIVE_RANGE := 2.4
const ARROW_HEIGHT := 3.05
const BEACON_HEIGHT := 40.0


## Vitesse de relève selon le nombre d'alliés autour du corps : 1 → 3 s,
## 2 → 1,8 s, 3 → 1,3 s… (chaque aide en plus compte un peu moins).
static func revive_speed(helpers: int) -> float:
	if helpers <= 0:
		return 0.0
	return 1.0 + 0.65 * (helpers - 1)

var peer_id := 0
var player_name := "Joueur"
var class_id := "knight"
## Index du skin choisi par l'allié (-1 = couleurs de base).
var skin_index := -1
## Titre affiché sous le nom (si palier 5 atteint).
var class_title := ""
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
var _arrow: Label3D
var _beacon: Node3D
var _beacon_light: OmniLight3D
var _time := 0.0
## Nombre d'alliés en train de le relever (pour l'affichage).
var revive_helpers := 0
var _target_pos := Vector3.ZERO
var _target_yaw := 0.0
var _has_state := false


func _ready() -> void:
	add_to_group("heroes")
	add_to_group("allies")
	var c := GameData.get_class_data(class_id)
	var skin: Dictionary = {}
	if skin_index >= 0 and skin_index <= 1 and Mastery.SKINS.has(class_id):
		var skins: Array = Mastery.SKINS[class_id]
		if skin_index < skins.size():
			skin = skins[skin_index]
	var tint: Color = skin.get("tint", c.get("model_tint", Color.WHITE))
	var rim: Color = skin.get("rim", c.get("rim", Color(0, 0, 0, 0)))
	ember = skin.get("ember", c.ember) as Color
	_model = CharacterModel.new()
	add_child(_model)
	_model.setup(HERO_MODEL % c.get("model", "Knight"), MODEL_SCALE, "hero", {
		"tint": tint, "metallic": c.get("metal", 0.15),
		"rim": rim,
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

	var label_text := player_name
	if class_title != "":
		label_text += "\n" + class_title
	_label = _tag(label_text, 46 if class_title == "" else 36, ember.lerp(Color.WHITE, 0.45), 2.65 if class_title == "" else 2.9)
	_bar = _tag("", 30, Color(0.85, 0.25, 0.2), 2.35)
	_build_arrow()
	_build_beacon()


## Flèche aux couleurs de la classe, au-dessus du nom : taille fixe à l'écran
## et visible à travers le décor, pour repérer ses alliés de loin.
func _build_arrow() -> void:
	_arrow = Label3D.new()
	_arrow.text = "▼"
	_arrow.font_size = 64
	_arrow.modulate = ember.lerp(Color.WHITE, 0.2)
	_arrow.outline_size = 14
	_arrow.outline_modulate = Color(0, 0, 0, 0.9)
	_arrow.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_arrow.no_depth_test = true
	_arrow.fixed_size = true
	_arrow.pixel_size = 0.0009
	_arrow.render_priority = 2
	_arrow.position = Vector3(0, ARROW_HEIGHT, 0)
	add_child(_arrow)


## Balise d'un allié à terre : colonne de lumière haute de 40 m, visible de loin.
func _build_beacon() -> void:
	_beacon = Node3D.new()
	_beacon.visible = false
	add_child(_beacon)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.no_depth_test = false
	var glow := ember.lerp(Color(1.0, 0.95, 0.8), 0.45)
	mat.albedo_color = Color(glow.r, glow.g, glow.b, 0.35)
	# Colonne : un cœur fin et brillant dans un halo plus large et plus pâle.
	for spec in [[0.18, 1.0], [0.55, 0.45]]:
		var cyl := CylinderMesh.new()
		cyl.top_radius = spec[0] * 0.6
		cyl.bottom_radius = spec[0]
		cyl.height = BEACON_HEIGHT
		cyl.radial_segments = 12
		cyl.cap_top = false
		cyl.cap_bottom = false
		var m := mat.duplicate() as StandardMaterial3D
		m.albedo_color.a *= spec[1]
		var mi := MeshInstance3D.new()
		mi.mesh = cyl
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position.y = BEACON_HEIGHT * 0.5
		_beacon.add_child(mi)
	_beacon_light = OmniLight3D.new()
	_beacon_light.light_color = glow
	_beacon_light.light_energy = 3.0
	_beacon_light.omni_range = 7.0
	_beacon_light.position = Vector3(0, 1.0, 0)
	_beacon.add_child(_beacon_light)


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
			revive_helpers = 0
			_model.play("Idle", 0.1)
		_beacon.visible = dead
		_arrow.modulate = Color(1.0, 0.3, 0.25) if dead else ember.lerp(Color.WHITE, 0.2)
	if not is_dead and anim != "":
		_model.play(anim, 0.12, data[3])
	_refresh_tag()


func _process(delta: float) -> void:
	var prof_t := Prof.t()
	_process_step(delta)
	Prof.add(&"reseau", prof_t)


func _process_step(delta: float) -> void:
	global_position = global_position.lerp(_target_pos, clampf(18.0 * delta, 0.0, 1.0))
	_model.rotation.y = lerp_angle(_model.rotation.y, _target_yaw, clampf(18.0 * delta, 0.0, 1.0))
	_time += delta
	# La flèche flotte doucement ; plus vite et plus haut quand l'allié est à terre.
	var bob := sin(_time * (6.0 if is_dead else 3.0)) * (0.18 if is_dead else 0.1)
	_arrow.position.y = (1.6 if is_dead else ARROW_HEIGHT) + bob
	if _beacon.visible:
		var pulse := 0.5 + 0.5 * sin(_time * 4.0)
		_beacon_light.light_energy = 2.0 + 2.0 * pulse
		_beacon.scale = Vector3(1.0 + 0.15 * pulse, 1.0, 1.0 + 0.15 * pulse)


func _refresh_tag() -> void:
	if is_dead:
		if revive_progress > 0.0:
			_bar.text = "Relève… %d %%" % roundi(revive_progress / REVIVE_TIME * 100.0)
			if revive_helpers > 1:
				_bar.text += "  (×%d)" % revive_helpers
			_bar.modulate = Color(0.55, 0.95, 0.55)
		else:
			_bar.text = "À TERRE : reste près de lui pour le relever"
			_bar.modulate = Color(1.0, 0.3, 0.25)
	else:
		var blocks := roundi(health / max_health * 10.0)
		_bar.text = "Niv. %d  %s" % [level, "■".repeat(blocks) + "□".repeat(10 - blocks)]
		_bar.modulate = Color(0.85, 0.25, 0.2).lerp(Color(0.5, 0.9, 0.5), health / max_health)


func set_revive_progress(value: float, helpers := 0) -> void:
	if not is_equal_approx(value, revive_progress) or helpers != revive_helpers:
		revive_progress = value
		revive_helpers = helpers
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
