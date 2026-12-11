extends Node3D
## Arme automatique du personnage. Les améliorations (dégâts, cadence, projectiles,
## perforation, portée) agissent sur les mêmes valeurs quelle que soit l'arme.
##
## Styles (`style`, réglé par la classe) :
## - sword    : épée, coup circulaire autour du joueur. Un projectile de plus élargit
##              l'arc du coup, la perforation allonge la lame, la portée = allonge.
## - orb      : braises magiques tirées du bout du bâton.
## - crossbow : carreaux d'arbalète rapides.
## - axe      : haches lancées qui tournoient.
## - knives   : couteaux de lancer.
## - greatsword : épée à deux mains, arc plus large (230°), plus de recul.
## - soul     : âmes magiques lentes qui poursuivent les ennemis.

const ModelStyle := preload("res://scripts/model_style.gd")
const Explosion := preload("res://scripts/explosion.gd")
const GroundFire := preload("res://scripts/ground_fire.gd")
const KIT := "res://assets/models/kaykit/"
## Réglages des armes à distance. scene : modèle du projectile (null = braise),
## scale : taille du modèle, spin : rotation en tours/s, anim : geste du personnage.
const STYLES := {
	"orb": {"scene": "", "speed": 32.0, "anim": "Spellcast_Shoot", "anim_speed": 2.5},
	"crossbow": {"scene": KIT + "skeletons/Skeleton_Arrow.gltf", "scale": 1.0, "flip": true, "speed": 46.0,
		"anim": "2H_Ranged_Shoot", "anim_speed": 2.2},
	"axe": {"scene": KIT + "skeletons/Skeleton_Axe.gltf", "scale": 0.6, "speed": 22.0, "spin": 2.5,
		"knockback": 11.0, "anim": "Throw", "anim_speed": 2.4},
	"knives": {"scene": KIT + "adventurers/dagger.gltf", "scale": 0.6, "speed": 38.0,
		"anim": "Throw", "anim_speed": 2.8},
	"soul": {"scene": "", "speed": 19.0, "homing": 6.0, "anim": "Spellcast_Shoot", "anim_speed": 2.0},
}
## Gestes de l'épée, joués à tour de rôle.
const SWORD_ANIMS := ["1H_Melee_Attack_Slice_Horizontal", "1H_Melee_Attack_Slice_Diagonal"]
const GREATSWORD_ANIMS := ["2H_Melee_Attack_Slice", "2H_Melee_Attack_Chop"]
## Ouverture de base de l'arc du coup, en degrés.
const SWORD_ARC := {"sword": 150.0, "greatsword": 230.0}

@export var projectile_scene: PackedScene
@export var fire_interval := 0.6
@export var attack_range := 18.0
@export var damage := 1.0
## Nombre de projectiles par tir (chacun vise un ennemi différent si possible).
@export var projectile_count := 1
## Nombre d'ennemis supplémentaires qu'un projectile peut traverser.
@export var pierce := 0
var style := "orb"
## Couleur de la classe (braises, liseré des armes, traînée de l'épée).
var color := Color(1.0, 0.55, 0.2)
## Élément de l'arme, vide = physique (voir scripts/elements.gd).
var element := ""
## Matériau du cœur des braises ; null = celui de la scène.
var projectile_material: Material
## Bonus temporaire de cadence de tir (arc) : 2.0 = deux fois plus vite.
var fire_rate_multiplier := 1.0
## Bonus de cadence des compétences (Œil du chasseur).
var skill_rate_mult := 1.0
## Chance de coup critique (dégâts x2) et multiplicateur de recul (améliorations).
var crit_chance := 0.0
## Multiplicateur des coups critiques (x2 de base ; Exécution, Faux du moissonneur).
var crit_mult := 2.0
var knockback_mult := 1.0
## Multiplicateur temporaire des dégâts (Étendard de guerre).
var damage_mult := 1.0
## Bonus de cadence après une compétence (Ferveur).
var cast_rate_mult := 1.0
## Bout du bâton des magiciennes, d'où partent leurs projectiles.
var muzzle: Node3D
## Attaque manuelle : clic gauche = une attaque, bouton maintenu = attaques en continu,
## dans la direction de la caméra (avec une petite aide à la visée). Faux : l'arme
## attaque seule l'ennemi le plus proche (option de l'écran titre, tests automatiques).
var manual := false
## Légendaires : drapeaux posés par scripts/legendaries.gd.
var ember_blade := false
var magma_heart := false
var boomerang := false
var twin_blades := false
var thirst := false
var phylactery := false
## Mythiques : drapeaux posés par scripts/mythics.gd.
var dawn_ash := false
var tomb_guard := false
var queen_sting := false
var pestilence := false
var bastion_heart := false
var headsman_cleaver := false
var winter_axe := false
var void_fangs := false
var scarab_needles := false
var charnel_scythe := false
var abyss_blade := false
var lich_phylactery := false
## Référence à la scène principale pour les règles qui en ont besoin.
var main_node: Node
## Bonus de dégâts du Casque de crânes (mis à jour par main.gd).
var combo_damage_bonus := 0.0
## Nuages de peste actifs (au plus 4) : position et heure de fin.
var _pestilence_clouds: Array = []
## Jetons pour les âmes bonus de la Phylactère de la Liche (max 6 par seconde).
var _lich_bonus_tokens := 6
var _lich_bonus_replenish := 0.0
var _queued := false

var _timer := 0.0
var _swing := 0
static var _scenes := {}
static var _arc_meshes := {}
var _slashes: Array[MeshInstance3D] = []
## Dernier coup était-il critique ? (pour Guillotine).
static var last_hit_crit := false
## Fusion Frénésie : rang (0..3) et compteur de tirs.
var frenzy_rank := -1
var _shot_count := 0


func _physics_process(delta: float) -> void:
	var prof_t := Prof.t()
	_physics_step(delta)
	Prof.add(&"armes", prof_t)


func _physics_step(delta: float) -> void:
	_timer -= delta
	_lich_bonus_replenish += delta
	if _lich_bonus_replenish >= 1.0:
		_lich_bonus_replenish -= 1.0
		_lich_bonus_tokens = 6
	if manual:
		_manual_tick()
		return
	if _timer > 0.0:
		return
	if is_melee():
		_sword_physics()
		return
	if projectile_scene == null:
		return
	var targets := _find_nearest_enemies(projectile_count, attack_range)
	if targets.is_empty():
		return
	_timer = fire_interval / (fire_rate_multiplier * skill_rate_mult * cast_rate_mult)
	_gesture(STYLES.get(style, STYLES.orb))
	_shot_sound()

	var dirs := PackedVector3Array()
	for i in projectile_count:
		var target: Node3D = targets[i % targets.size()]
		var aim := target.global_position + Vector3.UP * 0.7 - _origin()
		# Plus de projectiles que de cibles : on écarte les tirs en éventail.
		var extra := i / targets.size()
		if extra > 0:
			var side := 1.0 if extra % 2 == 1 else -1.0
			aim = aim.rotated(Vector3.UP, side * deg_to_rad(12.0) * ceilf(extra / 2.0))
		dirs.append(aim.normalized())
	fire_volley(dirs)
	_shot_count += 1
	if frenzy_rank >= 0 and _shot_count % 10 == 0:
		_frenzy_volley()


## Point de départ des projectiles : le bout du bâton pour la magie, la main sinon.
func _origin() -> Vector3:
	if is_magic():
		if is_instance_valid(muzzle):
			return muzzle.global_position
		return global_position
	return get_parent().global_position + Vector3.UP * 1.15


func _fire(direction: Vector3) -> void:
	fire_volley(PackedVector3Array([direction]))


## Tire une salve (un projectile par direction). En multijoueur, la salve entière part
## aux alliés en un seul message (avant : un message par projectile).
func fire_volley(dirs: PackedVector3Array) -> void:
	var origin := _origin()
	# Lames jumelles : chaque couteau part en paire, écartée de 7°.
	if twin_blades:
		var paired := PackedVector3Array()
		for d in dirs:
			paired.append(d.rotated(Vector3.UP, deg_to_rad(7.0)))
			paired.append(d.rotated(Vector3.UP, deg_to_rad(-7.0)))
		dirs = paired
	for d in dirs:
		_spawn_projectile(origin, d, false)
	if Net.game and not dirs.is_empty():
		Net.game.send_fx("volley", [origin, dirs, style])
	if boomerang and not dirs.is_empty():
		_boomerang_return(origin, dirs)


## Hache-boomerang : au bout de leur course, les haches repartent vers le Gardien.
func _boomerang_return(origin: Vector3, dirs: PackedVector3Array) -> void:
	var cfg: Dictionary = STYLES.get(style, STYLES.orb)
	var dist := minf(attack_range, float(cfg.speed) * BASE_LIFETIME) * 0.8
	var ends := PackedVector3Array()
	for d in dirs:
		ends.append(origin + d * dist)
	await get_tree().create_timer(dist / float(cfg.speed), false).timeout
	if not is_inside_tree():
		return
	var target: Vector3 = get_parent().global_position + Vector3.UP * 1.0
	var system := get_tree().get_first_node_in_group("projectile_system")
	if system == null:
		return
	for e in ends:
		var back := target - e
		var length := back.length()
		if length < 0.5:
			continue
		var d := back / length
		var return_element := "fire" if headsman_cleaver else element
		if headsman_cleaver and main_node and main_node.get("mythic_trace"):
			main_node.mythic_fired_once("headsman_cleaver")
		system.spawn(e, d, _look_for(system, cfg), cfg.speed, hit_damage(), pierce,
			cfg.get("knockback", BASE_KNOCKBACK) * knockback_mult, 0.0, cfg.get("spin", 0.0),
			false, length / float(cfg.speed), last_hit_crit, return_element, false,
			false, false)
		if Net.game:
			Net.game.send_fx("volley", [e, PackedVector3Array([d]), style])


## Phylactère (légendaire ou mythique) : une âme qui tue peut en relâcher une nouvelle.
## `enemy` est l'ennemi tué, `pos` la position de la mort.
func on_projectile_kill(enemy: Node3D, pos: Vector3) -> void:
	# Phylactère de la Liche : 100 % si l'ennemi était gelé, limité à 6 par seconde.
	if lich_phylactery and enemy.status_frozen:
		if _lich_bonus_tokens > 0:
			_lich_bonus_tokens -= 1
			_spawn_bonus_soul(pos)
			if main_node and main_node.get("mythic_trace"):
				main_node.mythic_fired_once("lich_phylactery")
	# Phylactère légendaire : 25 % de chance.
	if not phylactery or randf() >= 0.25:
		return
	_spawn_bonus_soul(pos)
	if main_node and main_node.get("mythic_trace"):
		main_node.mythic_fired_once("phylactery")


## Crée une âme bonus vers l'ennemi le plus proche (commun aux deux phylactères).
func _spawn_bonus_soul(pos: Vector3) -> void:
	var best: Node3D = null
	var best_d := attack_range * attack_range
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.health <= 0.0:
			continue
		var dd: float = (e.global_position - pos).length_squared()
		if dd < best_d and dd > 0.25:
			best_d = dd
			best = e
	if best == null:
		return
	var origin := pos + Vector3.UP * 0.8
	var d := (best.global_position + Vector3.UP * 0.7 - origin).normalized()
	_spawn_projectile(origin, d, false)
	if Net.game:
		Net.game.send_fx("volley", [origin, PackedVector3Array([d]), style])


## Appelé par le système de projectiles après chaque dégât non cosmétique.
func on_projectile_hit(enemy: Node3D, pos: Vector3, _proj_index: int) -> void:
	if not is_instance_valid(enemy):
		return
	# Reine des piqûres : gel au 3e carreau sur la même cible.
	if queen_sting and style == "crossbow" and not enemy.get("puppet"):
		var hits: int = int(enemy.get_meta("queen_sting_hits", 0)) + 1
		if hits >= 3:
			enemy.set_meta("queen_sting_hits", 0)
			enemy.status_frost = 0
			enemy.status_frozen = true
			enemy.status_frozen_time = 1.0
			if main_node and main_node.get("mythic_trace"):
				main_node.mythic_fired_once("queen_sting")
		else:
			enemy.set_meta("queen_sting_hits", hits)
	# Pestilence : nuage de poison à l'impact.
	if pestilence and style == "crossbow":
		# Supprime les nuages expirés (durée 2 s).
		while not _pestilence_clouds.is_empty() and _pestilence_clouds[0].time < Time.get_ticks_msec() / 1000.0:
			_pestilence_clouds.pop_front()
		if _pestilence_clouds.size() < 4:
			_pestilence_clouds.append({"pos": pos, "time": Time.get_ticks_msec() / 1000.0 + 2.0})
			GroundFire.get_for(get_tree().current_scene).add(pos, 1.8, 2.0, 0.4 * hit_damage(), "poison")
			if main_node and main_node.get("mythic_trace"):
				main_node.mythic_fired_once("pestilence")
	# Crocs du vide : traversent tout et infligent 1 charge de Fêlure.
	if void_fangs and style == "knives" and not enemy.get("puppet"):
		enemy.status_crack = mini(enemy.status_crack + 1, 5)
		enemy.status_crack_time = 4.0
		if main_node and main_node.get("mythic_trace"):
			main_node.mythic_fired_once("void_fangs")
	# Aiguilles de scarabée : 2 charges de poison, explosion à 10.
	if scarab_needles and style == "knives" and not enemy.get("puppet"):
		enemy.status_poison_charges += 2
		if enemy.status_poison_charges >= 10:
			enemy.status_poison_charges = 0
			_posion_burst(enemy.global_position)
			if main_node and main_node.get("mythic_trace"):
				main_node.mythic_fired_once("scarab_needles")


## Explosion de poison de l'ennemi (Aiguilles de scarabée).
func _posion_burst(pos: Vector3) -> void:
	GroundFire.get_for(get_tree().current_scene).add(pos, 2.5, 3.0, 0.5 * hit_damage(), "poison")


## Explosion d'Aube-de-Cendre : dégâts de feu dans 3 m autour d'un ennemi tué.
func _explode_dawn_ash(pos: Vector3) -> void:
	var dmg := hit_damage() * 1.5
	var fx := Explosion.new()
	fx.radius = 3.0
	fx.color = Color(1.0, 0.4, 0.1)
	fx.height_ratio = 0.3
	fx.opacity = 0.45
	fx.position = pos
	get_tree().current_scene.add_child(fx)
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(enemy) and enemy.health > 0.0 and enemy.global_position.distance_to(pos) <= 3.0:
			var push = enemy.global_position - pos
			enemy.take_damage(dmg, push.normalized() * 6.0, "fire")


## Tir d'un allié rejoué chez soi : même image, aucun dégât.
func fire_cosmetic(origin: Vector3, direction: Vector3) -> void:
	_spawn_projectile(origin, direction, true)


## Dégâts par défaut d'un projectile qui n'en précise pas (ancienne scène).
const BASE_KNOCKBACK := 6.0
const BASE_LIFETIME := 2.0


func _spawn_projectile(origin: Vector3, direction: Vector3, cosmetic: bool) -> void:
	var system := get_tree().get_first_node_in_group("projectile_system")
	if system == null:
		return
	var cfg: Dictionary = STYLES.get(style, STYLES.orb)
	var dmg := 0.0 if cosmetic else hit_damage()
	var is_crit := last_hit_crit and not cosmetic
	system.spawn(origin + direction * 0.4, direction, _look_for(system, cfg), cfg.speed,
		dmg, pierce, cfg.get("knockback", BASE_KNOCKBACK) * knockback_mult,
		cfg.get("homing", 0.0), cfg.get("spin", 0.0), cosmetic,
		minf(BASE_LIFETIME, (attack_range + 4.0) / cfg.speed) if cosmetic else BASE_LIFETIME,
		is_crit, element, magma_heart and not cosmetic,
		bastion_heart and style == "orb" and not cosmetic, false)


## Apparence des projectiles de cette arme (modèle 3D ou braise), créée une fois.
func _look_for(system: Node, cfg: Dictionary) -> int:
	if cfg.scene != "":
		var key := "%s/%s" % [style, color.to_html()]
		var base := Transform3D(Basis(Vector3.RIGHT, PI / 2.0 if cfg.get("flip", false) else -PI / 2.0) 				.scaled(Vector3.ONE * cfg.scale), Vector3.ZERO)
		if system._looks.has(key):
			return system._looks[key]
		return system.look_index(key, _weapon_model(cfg.scene), null, base)
	var mat: Material = projectile_material
	if mat == null:
		mat = _default_core()
	return system.look_index("orb/%d" % mat.get_instance_id(), null, mat)


static var _core_mat: StandardMaterial3D


static func _default_core() -> StandardMaterial3D:
	if _core_mat == null:
		_core_mat = StandardMaterial3D.new()
		_core_mat.albedo_color = Color(1, 0.8, 0.45)
		_core_mat.emission_enabled = true
		_core_mat.emission = Color(1, 0.55, 0.15)
		_core_mat.emission_energy_multiplier = 8.0
	return _core_mat


## Modèle 3D d'un projectile, habillé comme les armes des héros.
func _weapon_model(path: String) -> Node3D:
	if not _scenes.has(path):
		_scenes[path] = load(path)
	var model: Node3D = _scenes[path].instantiate()
	ModelStyle.apply(model, "hero", {"rim": Color(color, 0.35), "metallic": 0.5})
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return model


func _gesture(cfg: Dictionary) -> void:
	var model := get_parent().get_node_or_null("Visual/Model")
	if model and model.has_method("upper_action"):
		model.upper_action(cfg.anim, cfg.anim_speed)


# ---------- épée ----------

func _sword_reach() -> float:
	return attack_range * (1.0 + 0.15 * pierce)


func _sword_physics() -> void:
	var reach := _sword_reach()
	var targets := _find_nearest_enemies(1, reach + 1.8)
	if targets.is_empty():
		return
	var target: Node3D = targets[0]
	var origin: Vector3 = get_parent().global_position
	var to := target.global_position - origin
	to.y = 0.0
	if to.length() > reach + _radius_of(target):
		return
	_swing_at(to.normalized() if to.length() > 0.01 else Vector3.FORWARD)


## Coup d'épée en arc, centré sur `dir`.
func _swing_at(dir: Vector3) -> void:
	var reach := _sword_reach()
	var origin: Vector3 = get_parent().global_position
	_timer = fire_interval / (fire_rate_multiplier * skill_rate_mult * cast_rate_mult)
	var arc := minf(deg_to_rad(SWORD_ARC.get(style, 150.0) + 45.0 * (projectile_count - 1)), TAU)
	var cos_half := cos(arc * 0.5)
	var hit_count := 0
	for enemy in get_tree().get_nodes_in_group("enemies"):
		var d: Vector3 = enemy.global_position - origin
		d.y = 0.0
		var dist := d.length()
		if dist > reach + _radius_of(enemy):
			continue
		var n := d / dist if dist > 0.01 else dir
		if arc < TAU - 0.01 and n.dot(dir) < cos_half:
			continue
		var had_burn = enemy.status_burn_time > 0.0
		var dmg := hit_damage()
		if tomb_guard and enemy.status_frozen:
			dmg *= 1.3
			if main_node and main_node.get("mythic_trace"):
				main_node.mythic_fired_once("tomb_guard")
		var elem := element
		if abyss_blade and get_parent().health < get_parent().max_health * 0.5:
			elem = ""
		enemy.take_damage(dmg, n * (14.0 if style == "greatsword" else 9.0) * knockback_mult, elem)
		# Effets post-coup
		if dawn_ash and had_burn and enemy.health <= 0.0 and not enemy.get("puppet"):
			_explode_dawn_ash(enemy.global_position)
			if main_node and main_node.get("mythic_trace"):
				main_node.mythic_fired_once("dawn_ash")
		if charnel_scythe and style == "greatsword" and enemy.health <= 0.0 and not enemy.get("puppet"):
			var poison_charges: int = enemy.status_poison_charges
			(get_parent() as CharacterBody3D).heal(float(poison_charges))
			if main_node and main_node.get("mythic_trace"):
				main_node.mythic_fired_once("charnel_scythe")
		if abyss_blade and elem == "" and enemy.health > 0.0 and not enemy.get("puppet"):
			enemy._apply_status("chaos", dmg)
			if main_node and main_node.get("mythic_trace"):
				main_node.mythic_fired_once("abyss_blade")
		hit_count += 1
	# Espadon de la soif : un coup qui touche 5 ennemis rend 3 % des PV max.
	if thirst and hit_count >= 5:
		var player: Node = get_parent()
		player.heal(player.max_health * 0.03)
	_slash_fx(origin, dir, reach, arc)
	# Lame de braise : chaque 3e coup projette une onde tranchante de 8 m.
	if ember_blade and _swing % 3 == 2:
		_ember_wave(origin, dir)
	if Net.game:
		Net.game.send_fx("slash", [origin, dir, reach, arc])
	Sound.play("swing", 0.0, 0.75 if style == "greatsword" else 1.0)
	var anims: Array = GREATSWORD_ANIMS if style == "greatsword" else SWORD_ANIMS
	_gesture({"anim": anims[_swing % anims.size()], "anim_speed": 2.2 if style == "greatsword" else 2.6})
	_swing += 1


## Onde de la Lame de braise : touche tout ce qui est dans un couloir de 8 m × 2,4 m.
func _ember_wave(origin: Vector3, dir: Vector3) -> void:
	const LENGTH := 8.0
	const HALF_WIDTH := 1.2
	for enemy in get_tree().get_nodes_in_group("enemies"):
		var d: Vector3 = enemy.global_position - origin
		d.y = 0.0
		var along := d.dot(dir)
		if along < 0.0 or along > LENGTH + _radius_of(enemy):
			continue
		if (d - dir * along).length() > HALF_WIDTH + _radius_of(enemy):
			continue
		enemy.take_damage(hit_damage() * 0.8, dir * 6.0 * knockback_mult, "fire")
	_slash_fx(origin, dir, LENGTH, deg_to_rad(20.0))
	if Net.game:
		Net.game.send_fx("slash", [origin, dir, LENGTH, deg_to_rad(20.0)])


## Demi-largeur d'un ennemi : on touche les gros gardiens dès qu'on frappe leur bord.
func _radius_of(enemy: Node) -> float:
	var s = enemy.get("spacing")
	return (s if s != null else 0.95) * 0.5


## Traînée de la lame : un croissant lumineux qui balaie l'arc puis s'efface.
func _slash_fx(origin: Vector3, dir: Vector3, reach: float, arc: float) -> void:
	var key := snappedf(arc, 0.05)
	if not _arc_meshes.has(key):
		_arc_meshes[key] = _build_arc(arc)
	# Deux traînées réutilisées à tour de rôle : en créer une à chaque coup
	# coûtait ~25 ms (nouveau nœud et nouveau matériau).
	if _slashes.is_empty():
		for i in 2:
			var mat := StandardMaterial3D.new()
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			mat.vertex_color_use_as_albedo = true
			var s := MeshInstance3D.new()
			s.material_override = mat
			s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			s.top_level = true
			s.visible = false
			add_child(s)
			_slashes.append(s)
	var slash: MeshInstance3D = _slashes[_swing % _slashes.size()]
	var mat: StandardMaterial3D = slash.material_override
	if slash.has_meta("tween"):
		(slash.get_meta("tween") as Tween).kill()
	slash.mesh = _arc_meshes[key]
	mat.albedo_color = Color(color.lerp(Color.WHITE, 0.4), 0.6)
	if abyss_blade and get_parent().health < get_parent().max_health * 0.5:
		mat.albedo_color = Color(0.8, 0.4, 0.9, 0.6)
	slash.visible = true
	slash.global_position = origin + Vector3.UP * 1.0
	var yaw := atan2(-dir.x, -dir.z)
	var sweep := 1.0 if _swing % 2 == 0 else -1.0
	slash.rotation = Vector3(0.0, yaw - 0.35 * sweep, 0.0)
	slash.scale = Vector3.ONE * reach * 0.8
	var t := create_tween().set_parallel()
	t.tween_property(slash, "rotation:y", yaw + 0.35 * sweep, 0.16)
	t.tween_property(slash, "scale", Vector3.ONE * reach, 0.16).set_ease(Tween.EASE_OUT)
	t.tween_property(mat, "albedo_color:a", 0.0, 0.24)
	t.chain().tween_callback(slash.hide)
	slash.set_meta("tween", t)


## Croissant plat de rayon 1 centré sur -Z : bord extérieur vif, intérieur et
## extrémités transparents.
static func _build_arc(arc: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := maxi(8, int(arc / 0.12))
	for i in steps:
		var rows := []
		for k in [i, i + 1]:
			var f: float = float(k) / steps
			var a := -arc * 0.5 + arc * f
			var fade := sin(f * PI) if arc < TAU - 0.01 else 1.0
			rows.append([Vector3(sin(a), 0, -cos(a)), fade])
		var o0: Vector3 = rows[0][0]
		var o1: Vector3 = rows[1][0]
		var c_out0 := Color(1, 1, 1, rows[0][1])
		var c_out1 := Color(1, 1, 1, rows[1][1])
		var c_in := Color(1, 1, 1, 0)
		st.set_color(c_in); st.add_vertex(o0 * 0.55)
		st.set_color(c_out0); st.add_vertex(o0)
		st.set_color(c_out1); st.add_vertex(o1)
		st.set_color(c_in); st.add_vertex(o0 * 0.55)
		st.set_color(c_out1); st.add_vertex(o1)
		st.set_color(c_in); st.add_vertex(o1 * 0.55)
	return st.commit()


func _find_nearest_enemies(count: int, max_range: float) -> Array:
	var max_d := max_range * max_range
	var from: Vector3 = global_position if is_magic() else get_parent().global_position
	var in_range: Array = []
	for enemy in get_tree().get_nodes_in_group("enemies"):
		var d := from.distance_squared_to(enemy.global_position)
		if d < max_d:
			in_range.append([d, enemy])
	in_range.sort_custom(func(a, b): return a[0] < b[0])
	var result: Array = []
	for i in mini(count, in_range.size()):
		result.append(in_range[i][1])
	return result


## Dégâts d'un coup : multipliés par crit_mult en cas de coup critique.
func hit_damage() -> float:
	var d := damage * damage_mult * (1.0 + combo_damage_bonus)
	var crit := crit_chance > 0.0 and randf() < crit_chance
	last_hit_crit = crit
	if crit and main_node and main_node.get("skull_crown"):
		main_node._combo_timer = 10.0
		if main_node.get("mythic_trace"):
			main_node.mythic_fired_once("skull_crown")
	return d * crit_mult if crit else d


## Armes magiques : tirées depuis le bout du bâton.
func is_magic() -> bool:
	return style == "orb" or style == "soul"


## Armes de corps à corps : coup en arc autour du joueur.
func is_melee() -> bool:
	return style == "sword" or style == "greatsword"


func _shot_sound() -> void:
	match style:
		"orb":
			Sound.play("magic")
		"soul":
			Sound.play("magic", 0.0, 0.7)
		"crossbow":
			Sound.play("bolt")
		_:
			Sound.play("throw")


# ---------- attaque manuelle ----------

func _manual_tick() -> void:
	var player: Node = get_parent()
	var ready: bool = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not player.is_dead \
			and not player.get("frozen") and not get_tree().paused
	if not ready:
		_queued = false
		return
	# Un clic pendant la recharge n'est pas perdu : l'attaque part dès que possible.
	if Input.is_action_just_pressed("attack"):
		_queued = true
	if _timer > 0.0 or not (_queued or Input.is_action_pressed("attack")):
		return
	_queued = false
	var aim: Vector3 = Vector3.FORWARD.rotated(Vector3.UP, player.camera_yaw)
	var reach: float = _sword_reach() + 1.5 if is_melee() else attack_range
	var target := _assist_target(aim, reach)
	var dir := aim
	if target:
		var to: Vector3 = target.global_position - player.global_position
		to.y = 0.0
		if to.length() > 0.05:
			dir = to.normalized()
	if player.has_method("face_direction"):
		player.face_direction(dir)
	if is_melee():
		_swing_at(dir)
		return
	if projectile_scene == null:
		return
	_timer = fire_interval / (fire_rate_multiplier * skill_rate_mult * cast_rate_mult)
	_gesture(STYLES.get(style, STYLES.orb))
	_shot_sound()
	var first := dir
	if target:
		first = (target.global_position + Vector3.UP * 0.7 - _origin()).normalized()
	var dirs := PackedVector3Array()
	for i in projectile_count:
		var side := 1.0 if i % 2 == 1 else -1.0
		dirs.append(first.rotated(Vector3.UP, side * deg_to_rad(12.0) * ceilf(i / 2.0)))
	fire_volley(dirs)
	_shot_count += 1
	if frenzy_rank >= 0 and _shot_count % 10 == 0:
		_frenzy_volley()


## Frénésie : salve en éventail de `count` projectiles.
func _frenzy_volley() -> void:
	var count: int = 8 + 2 * clampi(frenzy_rank, 0, 3)
	var forward := Vector3.FORWARD.rotated(Vector3.UP, get_parent().camera_yaw) if manual else Vector3.FORWARD.rotated(Vector3.UP, get_parent().rotation.y)
	var dirs := PackedVector3Array()
	for i in count:
		var angle := deg_to_rad(-30.0 + 60.0 * i / maxi(count - 1, 1))
		dirs.append(forward.rotated(Vector3.UP, angle))
	fire_volley(dirs)
	_shot_sound()


## Aide à la visée : l'ennemi le mieux placé dans un cône de 35° devant la caméra.
func _assist_target(aim: Vector3, reach: float) -> Node3D:
	var from: Vector3 = get_parent().global_position
	var best: Node3D = null
	var best_score := INF
	var cos_cone := cos(deg_to_rad(35.0))
	for enemy in get_tree().get_nodes_in_group("enemies"):
		var d: Vector3 = enemy.global_position - from
		d.y = 0.0
		var dist := d.length()
		if dist > reach or dist < 0.01:
			continue
		var c := d.dot(aim) / dist
		if c < cos_cone:
			continue
		var score := dist * (2.0 - c)
		if score < best_score:
			best_score = score
			best = enemy
	return best
