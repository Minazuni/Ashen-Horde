extends Node
const Terrain := preload("res://scripts/terrain.gd")
## Deux compétences actives par classe : E (compétence 1) et R (compétence 2).
## Leurs dégâts suivent ceux de l'arme : elles profitent des améliorations.
## Pour en ajouter une : une entrée dans DEFS, puis une fonction `_<id>()`.

signal used(index: int)

const Explosion := preload("res://scripts/explosion.gd")

## Compétences de chaque classe : deux emplacements (E puis R), chacun avec deux
## variantes au choix (choisies sur l'écran des classes). cooldown : recharge en secondes.
const DEFS := {
	"knight": [
		[
			{"id": "whirlwind", "name": "Tourbillon", "cooldown": 8.0,
				"desc": "Trois tours sur lui-même en moins d'une seconde. Chaque tour frappe tous les ennemis autour de lui, avec 30 % d'allonge en plus, pour 2x les dégâts de l'épée."},
			{"id": "charge", "name": "Charge héroïque", "cooldown": 7.0,
				"desc": "Fonce droit devant sur une dizaine de mètres, intouchable. Tout ce qu'il traverse subit 3x les dégâts de l'épée et est projeté sur le côté."},
		],
		[
			{"id": "bulwark", "name": "Rempart", "cooldown": 14.0,
				"desc": "Lève son bouclier : invulnérable pendant 3 s. Une onde de 6 m repousse violemment la horde et inflige les dégâts de l'épée."},
			{"id": "war_cry", "name": "Cri de guerre", "cooldown": 16.0,
				"desc": "Pendant 6 s, ses coups infligent 60 % de dégâts en plus. Les ennemis à moins de 8 m sont ralentis de moitié pendant 3 s."},
		],
	],
	"ranger": [
		[
			{"id": "volley", "name": "Volée", "cooldown": 7.0,
				"desc": "Tire 12 carreaux en cercle autour d'elle. Chacun traverse 2 ennemis de plus que d'habitude : idéal quand elle est encerclée."},
			{"id": "snare", "name": "Piège à loups", "cooldown": 9.0,
				"desc": "Pose un piège à ses pieds qui se referme un instant plus tard : les ennemis à moins de 4 m sont immobilisés 3 s et subissent 3x les dégâts de l'arbalète."},
		],
		[
			{"id": "hunter_eye", "name": "Œil du chasseur", "cooldown": 16.0,
				"desc": "Pendant 5 s, l'arbalète tire 2,5x plus vite et ses carreaux traversent 2 ennemis de plus. Une aura verte l'entoure."},
			{"id": "bolt_rain", "name": "Pluie de carreaux", "cooldown": 14.0,
				"desc": "Pendant 2 s, 12 salves s'abattent autour d'elle (jusqu'à 10 m), chacune infligeant 2,5x les dégâts de l'arbalète dans un rayon de 2,5 m."},
		],
	],
	"pyro": [
		[
			{"id": "meteor", "name": "Météore", "cooldown": 8.0,
				"desc": "Une boule de feu tombe du ciel sur l'ennemi le plus proche (jusqu'à 22 m) et explose : 8x les dégâts des braises dans un rayon de 5 m, avec un fort recul."},
			{"id": "flame_wave", "name": "Souffle ardent", "cooldown": 6.0,
				"desc": "Projette un cône de flammes devant elle (8 m, 120°) : 4x les dégâts des braises et un fort recul."},
		],
		[
			{"id": "fire_ring", "name": "Anneau de feu", "cooldown": 14.0,
				"desc": "Un cercle de flammes de 4,5 m l'entoure pendant 5 s et la suit. Il brûle tout ce qui entre, environ 3 fois par seconde (1,2x les dégâts des braises)."},
			{"id": "meteor_shower", "name": "Pluie de météores", "cooldown": 18.0,
				"desc": "Cinq météores s'abattent l'un après l'autre sur les ennemis les plus proches : 5x les dégâts des braises chacun, dans un rayon de 4 m."},
		],
	],
	"warden": [
		[
			{"id": "quake", "name": "Fracas", "cooldown": 8.0,
				"desc": "Abat sa hache sur le sol : une onde de choc de 6 m inflige 5x les dégâts de ses haches et projette les ennemis au loin."},
			{"id": "axe_storm", "name": "Tempête de haches", "cooldown": 8.0,
				"desc": "Lance 10 haches en cercle autour de lui. Chacune traverse 3 ennemis de plus que d'habitude."},
		],
		[
			{"id": "iron_skin", "name": "Peau de fer", "cooldown": 18.0,
				"desc": "Pendant 6 s, sa peau se change en fer : il ne subit que 30 % des dégâts et régénère 6 PV par seconde en plus."},
			{"id": "anchor", "name": "Ancrage", "cooldown": 15.0,
				"desc": "Attire violemment vers lui les ennemis à moins de 11 m (dégâts de ses haches), puis ne subit que la moitié des dégâts pendant 4 s."},
		],
	],
	"wraith": [
		[
			{"id": "knife_fan", "name": "Éventail", "cooldown": 6.0,
				"desc": "Lance 16 couteaux en cercle autour de lui. Chacun traverse 4 ennemis de plus que d'habitude."},
			{"id": "death_mark", "name": "Marque mortelle", "cooldown": 8.0,
				"desc": "Marque les 6 ennemis les plus proches (jusqu'à 20 m). 1,2 s plus tard, chaque marque explose : 6x les dégâts des couteaux."},
		],
		[
			{"id": "veil", "name": "Voile spectral", "cooldown": 15.0,
				"desc": "Se fond dans l'ombre pendant 3 s : intouchable, 50 % plus rapide, et il laisse des images fantômes derrière lui. Parfait pour traverser la horde."},
			{"id": "phantoms", "name": "Doubles spectraux", "cooldown": 16.0,
				"desc": "Pendant 5 s, des doubles fantômes lancent toutes les 0,5 s six couteaux en cercle autour de lui."},
		],
	],
	"revenant": [
		[
			{"id": "cleave", "name": "Fendoir", "cooldown": 7.0,
				"desc": "Un coup d'espadon à 360° avec 60 % d'allonge en plus : 3x les dégâts et un recul énorme."},
			{"id": "ground_slam", "name": "Séisme", "cooldown": 9.0,
				"desc": "Plante son espadon dans le sol : trois ondes de choc successives (4, 6,5 puis 9 m), chacune à 2x les dégâts."},
		],
		[
			{"id": "blood_rage", "name": "Rage sanguinaire", "cooldown": 16.0,
				"desc": "Pendant 6 s, frappe 80 % plus vite et chaque ennemi abattu lui rend 2 PV."},
			{"id": "oath", "name": "Serment du revenant", "cooldown": 20.0,
				"desc": "Refuse la mort : invulnérable pendant 2,5 s et récupère aussitôt 25 % de ses PV max."},
		],
	],
	"necro": [
		[
			{"id": "soul_burst", "name": "Gerbe d'âmes", "cooldown": 7.0,
				"desc": "Libère 14 âmes en cercle autour d'elle. Elles traquent les ennemis et traversent un ennemi de plus que d'habitude."},
			{"id": "bone_spikes", "name": "Ossuaire", "cooldown": 8.0,
				"desc": "Des pointes d'os jaillissent sous les 6 ennemis les plus proches (jusqu'à 18 m) : 4x les dégâts des âmes dans un rayon de 2 m."},
		],
		[
			{"id": "life_drain", "name": "Siphon de vie", "cooldown": 15.0,
				"desc": "Pendant 4 s, draine les ennemis à moins de 7 m deux fois par seconde (dégâts des âmes) et récupère 1 PV par ennemi touché (jusqu'à 6 par impulsion)."},
			{"id": "grave_chill", "name": "Froid du tombeau", "cooldown": 16.0,
				"desc": "Une vague glaciale de 12 m inflige 2x les dégâts des âmes et ralentit les ennemis de 70 % pendant 5 s."},
		],
	],
}
const ACTIONS := ["skill_1", "skill_2"]

var skills: Array = []
var cooldowns: Array[float] = [0.0, 0.0]
## Réduction des recharges (amélioration Concentration) : 0,9 = 10 % plus court.
var cooldown_mult := 1.0
## Multiplicateur des dégâts des compétences (Maîtrise).
var power_mult := 1.0
## Vitesse d'écoulement des recharges (Étendard de guerre : 2).
var tick_mult := 1.0
## Améliorations de compétences : zone, écho (relance), soin et cadence au lancement,
## recharge réduite par ennemi abattu, et diamants (onde rituelle, double incantation).
var area_mult := 1.0
var echo_chance := 0.0
var heal_on_cast := 0.0
var haste_on_cast := 0.0
var flow_per_kill := 0.0
var ritual := false
var twin := false
var _haste_token := 0
var _player: CharacterBody3D
var _weapon: Node3D


func setup(class_id: String, player: CharacterBody3D, weapon: Node3D, choice := [0, 0]) -> void:
	_player = player
	_weapon = weapon
	skills = []
	var slots: Array = DEFS.get(class_id, [])
	for i in slots.size():
		var variants: Array = slots[i]
		skills.append(variants[clampi(int(choice[i]) if i < choice.size() else 0, 0, variants.size() - 1)])
	cooldowns = [0.0, 0.0]


func max_cooldown(i: int) -> float:
	return skills[i].cooldown * cooldown_mult


func _physics_process(delta: float) -> void:
	for i in cooldowns.size():
		cooldowns[i] = maxf(cooldowns[i] - delta * tick_mult, 0.0)
	if _player == null or _player.is_dead or _player.frozen:
		return
	for i in ACTIONS.size():
		if Input.is_action_just_pressed(ACTIONS[i]):
			use(i)


## Lance la compétence `i` si elle est prête. Renvoie vrai si elle est partie.
func use(i: int) -> bool:
	if i >= skills.size() or cooldowns[i] > 0.0 or _player.is_dead:
		return false
	cooldowns[i] = max_cooldown(i)
	_cast(skills[i].id)
	Sound.play("skill")
	if twin or (echo_chance > 0.0 and randf() < echo_chance):
		var id: String = skills[i].id
		_after(0.45, func() -> void:
			if not _player.is_dead:
				_cast(id))
	used.emit(i)
	return true


## Lance l'effet d'une compétence et les bonus liés au lancement.
func _cast(id: String) -> void:
	call("_" + id)
	if heal_on_cast > 0.0:
		_player.heal(heal_on_cast)
	if haste_on_cast > 0.0:
		_weapon.cast_rate_mult = 1.0 + haste_on_cast
		_haste_token += 1
		var token := _haste_token
		_after(3.0, func() -> void:
			if token == _haste_token:
				_weapon.cast_rate_mult = 1.0)
	if ritual:
		_hit_radius(_player.global_position, 6.0, _dmg() * 5.0, 14.0)
		_boom(_player.global_position, 6.0, Color(0.7, 0.5, 1.0), 0.15, 0.35)


## Flux : chaque ennemi abattu avance les recharges.
func on_kill() -> void:
	if flow_per_kill > 0.0:
		for k in cooldowns.size():
			cooldowns[k] = maxf(cooldowns[k] - flow_per_kill, 0.0)


# ---------- outils communs ----------

func _dmg() -> float:
	return _weapon.damage * power_mult


func _hit_radius(center: Vector3, radius: float, damage: float, push: float) -> int:
	var hits := 0
	for enemy in get_tree().get_nodes_in_group("enemies"):
		var d: Vector3 = enemy.global_position - center
		d.y = 0.0
		var r: float = radius * area_mult + enemy.get("spacing") * 0.5
		if d.length() <= r:
			var n := d.normalized() if d.length() > 0.01 else Vector3.FORWARD
			enemy.take_damage(damage, n * push)
			hits += 1
	return hits


func _boom(center: Vector3, radius: float, color: Color, height_ratio := 0.3, opacity := 0.45) -> void:
	var fx := Explosion.new()
	fx.radius = radius * area_mult
	fx.color = color
	fx.height_ratio = height_ratio
	fx.opacity = opacity
	fx.position = center
	get_tree().current_scene.add_child(fx)


func _shake(amount: float) -> void:
	get_tree().call_group("camera_rig", "shake", amount)


func _after(seconds: float, callback: Callable) -> void:
	get_tree().create_timer(seconds, false).timeout.connect(callback)


func _gesture(anim: String, speed := 2.0) -> void:
	var model := _player.get_node_or_null("Visual/Model")
	if model and model.has_method("upper_action"):
		model.upper_action(anim, speed)


## Tire `count` projectiles de l'arme en cercle, avec `pierce_bonus` en plus.
func _ring_of_shots(count: int, pierce_bonus: int) -> void:
	_weapon.pierce += pierce_bonus
	for k in count:
		_weapon._fire(Vector3.FORWARD.rotated(Vector3.UP, TAU * k / count))
	_weapon.pierce -= pierce_bonus


## Bulle lumineuse autour du joueur pendant `duration` s.
func _aura(color: Color, radius: float, duration: float) -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(color, 0.0)
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	var bubble := MeshInstance3D.new()
	bubble.mesh = sphere
	bubble.material_override = mat
	bubble.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bubble.position = Vector3.UP * 1.0
	_player.add_child(bubble)
	var t := bubble.create_tween()
	t.tween_property(mat, "albedo_color:a", 0.22, 0.15)
	t.tween_interval(maxf(duration - 0.45, 0.0))
	t.tween_property(mat, "albedo_color:a", 0.0, 0.3)
	t.tween_callback(bubble.queue_free)


# ---------- Chevalier ----------

func _whirlwind() -> void:
	var model: Node3D = _player.get_node("Visual/Model")
	var reach: float = _weapon._sword_reach() * 1.3
	for k in 3:
		_after(k * 0.28, func() -> void:
			if _player.is_dead:
				return
			_hit_radius(_player.global_position, reach, _dmg() * 2.0, 10.0)
			_weapon._slash_fx(_player.global_position, Vector3.FORWARD.rotated(Vector3.UP, k * 2.1), reach, TAU)
			var t := model.create_tween()
			t.tween_property(model, "rotation:y", model.rotation.y + TAU, 0.26)
			_shake(0.15))


func _bulwark() -> void:
	_player._invulnerable_time = maxf(_player._invulnerable_time, 3.0)
	_hit_radius(_player.global_position, 6.0, _dmg(), 22.0)
	_boom(_player.global_position, 6.0, Color(1.0, 0.8, 0.45), 0.25)
	_aura(Color(1.0, 0.8, 0.45), 1.5, 3.0)
	_gesture("Block", 2.0)
	_shake(0.3)


# ---------- Rôdeuse ----------

func _volley() -> void:
	_ring_of_shots(12, 2)
	_gesture("2H_Ranged_Shoot", 2.5)


func _hunter_eye() -> void:
	_weapon.skill_rate_mult = 2.5
	_weapon.pierce += 2
	_aura(Color(0.6, 1.0, 0.35), 1.2, 5.0)
	_after(5.0, func() -> void:
		_weapon.skill_rate_mult = 1.0
		_weapon.pierce -= 2)


# ---------- Pyromancienne ----------

func _meteor() -> void:
	var targets: Array = _weapon._find_nearest_enemies(1, 22.0)
	var at: Vector3
	if targets.is_empty():
		at = _player.global_position + _forward() * 6.0
	else:
		at = targets[0].global_position
	_gesture("Spellcast_Shoot", 2.0)
	_meteor_at(at, 5.0, 8.0)


## Une boule de feu tombe sur `at` et explose (rayon `radius`, `mult` x les dégâts).
func _meteor_at(at: Vector3, radius: float, mult: float) -> void:
	at.y = Terrain.height(at.x, at.z)
	# La boule tombe du ciel puis explose.
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.6, 0.2)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.45, 0.1)
	mat.emission_energy_multiplier = 6.0
	var mesh := SphereMesh.new()
	mesh.radius = 0.7
	mesh.height = 1.4
	var rock := MeshInstance3D.new()
	rock.mesh = mesh
	rock.material_override = mat
	rock.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	get_tree().current_scene.add_child(rock)
	rock.global_position = at + Vector3(3.0, 14.0, 3.0)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.55, 0.2)
	light.light_energy = 3.0
	light.omni_range = 6.0
	rock.add_child(light)
	var t := rock.create_tween()
	t.tween_property(rock, "global_position", at + Vector3.UP * 0.5, 0.45).set_ease(Tween.EASE_IN)
	t.tween_callback(func() -> void:
		_hit_radius(at, radius, _dmg() * mult, 14.0)
		_boom(at, radius, Color(1.0, 0.5, 0.15), 0.6, 0.5)
		_shake(0.45)
		rock.queue_free())


func _fire_ring() -> void:
	var radius := 4.5
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = radius - 0.35
	torus.outer_radius = radius
	torus.rings = 48
	ring.mesh = torus
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Color(1.0, 0.5, 0.12, 0.9)
	ring.material_override = mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.position = Vector3.UP * 0.25
	ring.scale = Vector3(1.0, 0.4, 1.0)
	_player.add_child(ring)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.5, 0.15)
	light.light_energy = 2.5
	light.omni_range = radius + 2.0
	light.position = Vector3.UP
	ring.add_child(light)
	var spin := ring.create_tween().set_loops(15)
	spin.tween_property(ring, "rotation:y", TAU, 0.33).as_relative()
	for k in 14:
		_after(0.35 * k, func() -> void:
			if is_instance_valid(ring):
				_hit_radius(_player.global_position, radius, _dmg() * 1.2, 3.0))
	_after(5.0, func() -> void:
		var t := ring.create_tween()
		t.tween_property(mat, "albedo_color:a", 0.0, 0.3)
		t.tween_callback(ring.queue_free))


# ---------- Gardien ----------

func _quake() -> void:
	_gesture("2H_Melee_Attack_Chop", 2.2)
	_after(0.15, func() -> void:
		_hit_radius(_player.global_position, 6.0, _dmg() * 5.0, 20.0)
		_boom(_player.global_position, 6.0, Color(0.85, 0.75, 0.6), 0.2, 0.5)
		_shake(0.6))


func _iron_skin() -> void:
	_player.damage_taken_mult = 0.3
	_player.skill_regen = 6.0
	_aura(Color(0.75, 0.78, 0.85), 1.4, 6.0)
	_after(6.0, func() -> void:
		_player.damage_taken_mult = 1.0
		_player.skill_regen = 0.0)


# ---------- Spectre ----------

func _knife_fan() -> void:
	_ring_of_shots(16, 4)
	_gesture("Throw", 2.6)


func _veil() -> void:
	_player._invulnerable_time = maxf(_player._invulnerable_time, 3.0)
	_player.skill_speed_mult = 1.5
	_aura(Color(0.5, 0.75, 1.0), 1.3, 3.0)
	for k in 15:
		_after(0.2 * k, func() -> void:
			if is_instance_valid(_player) and not _player.is_dead:
				_player._spawn_ghost())
	_after(3.0, func() -> void:
		_player.skill_speed_mult = 1.0)


# ---------- outils des variantes ----------

## Direction dans laquelle regarde le personnage (à plat).
func _forward() -> Vector3:
	var f: Vector3 = -_player.get_node("Visual").global_basis.z
	f.y = 0.0
	return f.normalized() if f.length() > 0.01 else Vector3.FORWARD


## Ralentit (`factor` 0 = immobilise) les ennemis dans un rayon, pendant `seconds`.
func _slow(center: Vector3, radius: float, factor: float, seconds: float) -> void:
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if enemy.global_position.distance_to(center) <= radius * area_mult and "slow_time" in enemy:
			enemy.slow_factor = factor
			enemy.slow_time = seconds


## Frappe les ennemis dans un cône devant le personnage.
func _hit_cone(reach: float, angle_deg: float, damage: float, push: float) -> void:
	var origin := _player.global_position
	var dir := _forward()
	var cos_half := cos(deg_to_rad(angle_deg) * 0.5)
	for enemy in get_tree().get_nodes_in_group("enemies").duplicate():
		var d: Vector3 = enemy.global_position - origin
		d.y = 0.0
		var dist := d.length()
		if dist > reach * area_mult + enemy.get("spacing") * 0.5:
			continue
		var n := d / dist if dist > 0.01 else dir
		if n.dot(dir) >= cos_half:
			enemy.take_damage(damage, n * push)


func _main() -> Node:
	return get_tree().current_scene


# ---------- Chevalier (variantes) ----------

func _charge() -> void:
	var dir := _forward()
	_player._dash_dir = dir
	_player._dash_time = 0.36
	_player._invulnerable_time = maxf(_player._invulnerable_time, 0.6)
	_player._dash_hits.clear()
	_gesture("1H_Melee_Attack_Stab", 2.0)
	for k in 5:
		_after(0.07 * k + 0.02, func() -> void:
			var side := dir.cross(Vector3.UP)
			for enemy in get_tree().get_nodes_in_group("enemies").duplicate():
				var d: Vector3 = enemy.global_position - _player.global_position
				d.y = 0.0
				if d.length() < 2.6 and not enemy in _player._dash_hits:
					_player._dash_hits.append(enemy)
					var s := 1.0 if d.dot(side) >= 0.0 else -1.0
					enemy.take_damage(_dmg() * 3.0, side * s * 14.0))
	_shake(0.25)


func _war_cry() -> void:
	_weapon.damage_mult *= 1.6
	_slow(_player.global_position, 8.0, 0.5, 3.0)
	_boom(_player.global_position, 8.0, Color(1.0, 0.45, 0.2), 0.15, 0.35)
	_aura(Color(1.0, 0.45, 0.2), 1.3, 6.0)
	_gesture("Cheer", 2.0)
	_shake(0.3)
	_after(6.0, func() -> void:
		_weapon.damage_mult /= 1.6)


# ---------- Rôdeuse (variantes) ----------

func _snare() -> void:
	var at := _player.global_position
	_boom(at, 1.2, Color(0.6, 1.0, 0.35), 0.1, 0.5)
	_after(0.5, func() -> void:
		_slow(at, 4.0, 0.0, 3.0)
		_hit_radius(at, 4.0, _dmg() * 3.0, 0.0)
		_boom(at, 4.0, Color(0.6, 1.0, 0.35), 0.15, 0.45)
		_shake(0.2))


func _bolt_rain() -> void:
	_gesture("2H_Ranged_Shoot", 2.5)
	for k in 12:
		_after(0.17 * k, func() -> void:
			if _player.is_dead:
				return
			var a := randf() * TAU
			var at := _player.global_position + Vector3(cos(a), 0.0, sin(a)) * randf_range(2.0, 10.0)
			_hit_radius(at, 2.5, _dmg() * 2.5, 6.0)
			_boom(at, 2.5, Color(0.6, 1.0, 0.35), 0.4, 0.4))


# ---------- Pyromancienne (variantes) ----------

func _flame_wave() -> void:
	_gesture("Spellcast_Shoot", 2.2)
	_hit_cone(8.0, 120.0, _dmg() * 4.0, 16.0)
	_boom(_player.global_position + _forward() * 4.0, 4.0, Color(1.0, 0.5, 0.15), 0.3, 0.45)
	_shake(0.3)


func _meteor_shower() -> void:
	_gesture("Spellcast_Raise", 2.0)
	var targets: Array = _weapon._find_nearest_enemies(5, 24.0)
	for k in 5:
		_after(0.3 * k, func() -> void:
			if _player.is_dead:
				return
			var at: Vector3
			if k < targets.size() and is_instance_valid(targets[k]):
				at = targets[k].global_position
			else:
				var a := randf() * TAU
				at = _player.global_position + Vector3(cos(a), 0.0, sin(a)) * randf_range(3.0, 9.0)
			_meteor_at(at, 4.0, 5.0))


# ---------- Gardien (variantes) ----------

func _axe_storm() -> void:
	_ring_of_shots(10, 3)
	_gesture("Throw", 2.4)


func _anchor() -> void:
	_hit_radius(_player.global_position, 11.0, _dmg(), -18.0)
	_boom(_player.global_position, 11.0, Color(0.7, 0.75, 0.85), 0.1, 0.3)
	_aura(Color(0.7, 0.75, 0.85), 1.4, 4.0)
	_player.damage_taken_mult = 0.5
	_shake(0.35)
	_after(4.0, func() -> void:
		_player.damage_taken_mult = 1.0)


# ---------- Spectre (variantes) ----------

func _death_mark() -> void:
	_gesture("Throw", 2.4)
	var targets: Array = _weapon._find_nearest_enemies(6, 20.0)
	for t in targets:
		_boom(t.global_position + Vector3.UP * 2.0, 0.5, Color(0.5, 0.75, 1.0), 1.0, 0.6)
	_after(1.2, func() -> void:
		for t in targets:
			if is_instance_valid(t) and t.health > 0.0:
				var at: Vector3 = t.global_position
				t.take_damage(_dmg() * 6.0, Vector3.ZERO)
				_boom(at, 1.6, Color(0.5, 0.75, 1.0), 0.6, 0.5)
		_shake(0.2))


func _phantoms() -> void:
	_aura(Color(0.5, 0.75, 1.0), 1.3, 5.0)
	for k in 10:
		_after(0.5 * k, func() -> void:
			if _player.is_dead:
				return
			_ring_of_shots(6, 1)
			_player._spawn_ghost())


# ---------- Revenant ----------

func _cleave() -> void:
	var reach: float = _weapon._sword_reach() * 1.6
	_gesture("2H_Melee_Attack_Spin", 2.0)
	_hit_radius(_player.global_position, reach, _dmg() * 3.0, 20.0)
	_weapon._slash_fx(_player.global_position, _forward(), reach, TAU)
	_shake(0.4)


func _ground_slam() -> void:
	_gesture("2H_Melee_Attack_Chop", 2.0)
	var radii := [4.0, 6.5, 9.0]
	for k in 3:
		_after(0.15 + 0.25 * k, func() -> void:
			if _player.is_dead:
				return
			_hit_radius(_player.global_position, radii[k], _dmg() * 2.0, 12.0)
			_boom(_player.global_position, radii[k], Color(1.0, 0.25, 0.25), 0.15, 0.4)
			_shake(0.3))


func _blood_rage() -> void:
	_weapon.skill_rate_mult = 1.8
	var main := _main()
	if "heal_per_kill" in main:
		main.heal_per_kill += 2.0
	_aura(Color(1.0, 0.15, 0.2), 1.3, 6.0)
	_after(6.0, func() -> void:
		_weapon.skill_rate_mult = 1.0
		if is_instance_valid(main) and "heal_per_kill" in main:
			main.heal_per_kill -= 2.0)


func _oath() -> void:
	_player._invulnerable_time = maxf(_player._invulnerable_time, 2.5)
	_player.heal(_player.max_health * 0.25)
	_boom(_player.global_position, 3.0, Color(1.0, 0.2, 0.25), 0.4, 0.45)
	_aura(Color(1.0, 0.2, 0.25), 1.5, 2.5)
	_gesture("Cheer", 2.0)


# ---------- Nécromancienne ----------

func _soul_burst() -> void:
	_ring_of_shots(14, 1)
	_gesture("Spellcast_Raise", 2.2)


func _bone_spikes() -> void:
	_gesture("Spellcast_Long", 2.2)
	var targets: Array = _weapon._find_nearest_enemies(6, 18.0)
	for k in targets.size():
		var at: Vector3 = targets[k].global_position
		_after(0.08 * k, func() -> void:
			_hit_radius(at, 2.0, _dmg() * 4.0, 5.0)
			_boom(at, 2.0, Color(0.85, 0.9, 0.8), 0.9, 0.5))
	_shake(0.2)


func _life_drain() -> void:
	_aura(Color(0.5, 1.0, 0.7), 7.0, 4.0)
	for k in 8:
		_after(0.5 * k, func() -> void:
			if _player.is_dead:
				return
			var hits := _hit_radius(_player.global_position, 7.0, _dmg(), 0.0)
			if hits > 0:
				_player.heal(minf(hits, 6)))


func _grave_chill() -> void:
	_gesture("Spellcast_Shoot", 2.0)
	_hit_radius(_player.global_position, 12.0, _dmg() * 2.0, 6.0)
	_slow(_player.global_position, 12.0, 0.3, 5.0)
	_boom(_player.global_position, 12.0, Color(0.55, 0.85, 1.0), 0.08, 0.35)
	_shake(0.3)
