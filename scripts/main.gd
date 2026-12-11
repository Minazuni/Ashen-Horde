extends Node3D
## Scène de jeu : applique la classe choisie, relie joueur, ennemis, montée de
## niveau, défis et HUD.

const Upgrades := preload("res://scripts/upgrades.gd")
const TITLE_SCENE := "res://scenes/title.tscn"
const Pickup := preload("res://scripts/pickup.gd")
const Explosion := preload("res://scripts/explosion.gd")
const Skills := preload("res://scripts/skills.gd")
const Equipment := preload("res://scripts/equipment.gd")
const NetGame := preload("res://scripts/net_game.gd")
const DeathFeast := preload("res://scripts/death_feast.gd")
const Bench := preload("res://scripts/bench.gd")
const CreatureTest := preload("res://scripts/creature_test.gd")
const ProjectileSystem := preload("res://scripts/projectile_system.gd")
const EnemyScript := preload("res://scripts/enemy.gd")
const EnemyRenderer := preload("res://scripts/enemy_renderer.gd")
const Braises := preload("res://scripts/braises.gd")
const Gear := preload("res://scripts/gear.gd")
const Mythics := preload("res://scripts/mythics.gd")
const Mastery := preload("res://scripts/mastery.gd")
const Elements := preload("res://scripts/elements.gd")
const Legendaries := preload("res://scripts/legendaries.gd")
const GroundFire := preload("res://scripts/ground_fire.gd")
const BUFF_DURATION := 8.0
const HEART_HEAL := 30.0
const BOMB_RADIUS := 8.0
const BOMB_DAMAGE := 20.0

var kills := 0
var elapsed := 0.0
## Niveau atteint par chaque amélioration (id -> niveau).
var upgrade_levels := {}
## Bonus temporaires actifs (id -> secondes restantes).
var buffs := {}
## Série d'ennemis abattus à moins de COMBO_WINDOW secondes d'intervalle.
var combo := 0
var best_combo := 0
var _combo_timer := 0.0
const COMBO_WINDOW := 2.5
## Améliorations de diamant (voir upgrades.gd).
var nova_enabled := false
var heal_per_kill := 0.0
var _nova_timer := 3.0
const NOVA_INTERVAL := 3.0
const NOVA_RADIUS := 7.0
## Orage maudit (diamant) : un éclair toutes les STORM_INTERVAL secondes.
var storm_enabled := false
var _storm_timer := 1.5
const STORM_INTERVAL := 1.5

var _pending_levels := 0
## Relances des propositions de montée de niveau (amélioration Destin : +1).
var rerolls := 0
## Charges de Bannir achetées au Reliquaire (utilisées en partie).
var banishes := 0
## Ids des améliorations bannies pour la partie en cours.
var _banished: Array = []
## Options actuellement affichées dans le menu de montée de niveau (pour Bannir).
var _current_options: Array = []
var _challenge_timer := 0.0
var _run_over := false
## Contrats : ennemis abattus par type, objet utilisé, diamants pris.
var _kills_by := {}
var _item_used := false
var _diamonds_taken := 0
var _smoke_test := false
var _levelup_captured := false
var _reroll_captured := false
var _choose_captured := false
var _next_diamond := false
var event_successes := 0
## Fusions : rangs obtenus en partie et suivi.
var fusions := {}
var _fusions_taken: Array = []
var _last_fusion_level := -1  # tranche de 10 niveaux de la dernière fusion
## Test automatique : fusion appliquée et vérifiée.
var _fusion_smoke_ok := false
## Traces pour les règles de mythiques (--mythic-trace).
var mythic_trace := false
var _mythic_fired := {}
var source_ring := false
var skull_crown := false
var dawn_hourglass := false
var _hourglass_timer := 30.0
var drowned_lantern := false
var lantern_charge := 0

@onready var _player: CharacterBody3D = $Player
@onready var _weapon: Node3D = $Player/AutoWeapon
@onready var _spawner: Node3D = $EnemySpawner
@onready var _hud: CanvasLayer = $HUD
@onready var _zones: Node = $ZoneManager
var _skills: Node
var _equipment: Node


func _ready() -> void:
	var renderer := EnemyRenderer.new()
	renderer.name = "EnemyRenderer"
	add_child(renderer)
	var projectiles := ProjectileSystem.new()
	projectiles.name = "Projectiles"
	add_child(projectiles)
	var events := preload("res://scripts/events.gd").new()
	events.name = "Events"
	add_child(events)
	_skills = Skills.new()
	_skills.name = "Skills"
	_player.add_child(_skills)
	_equipment = Equipment.new()
	_equipment.name = "Equipment"
	_player.add_child(_equipment)
	_equipment.used.connect(func() -> void: _item_used = true)
	GameData.begin_run()
	Upgrades.mythic_bonus = {}
	Upgrades.augment_boost = {}
	_mythic_fired.clear()
	mythic_trace = "--mythic-trace" in OS.get_cmdline_user_args()
	Legendaries.reset()
	# Tests : --class=<id> force la classe (ex. --late --class=pyro).
	var forced := Bench.arg_value("class", "")
	if forced != "":
		GameData.selected_class = forced
	# Légendaires de test : --legendary=<id> (répétable).
	var legendary_ids: Array[String] = []
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--legendary="):
			legendary_ids.append(arg.substr(12))
	for lid in legendary_ids:
		for entry in Legendaries.LIST:
			if entry.id == lid and str(entry.cls) != "":
				GameData.selected_class = entry.cls
				break
	# Mythiques de test : --mythic=<id> répétable.
	var mythic_ids: Array[String] = []
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--mythic="):
			mythic_ids.append(arg.substr(9))
	for mid in mythic_ids:
		var mdef: Dictionary = Mythics.get_def(mid)
		if not mdef.is_empty() and str(mdef.get("cls", "")) != "":
			GameData.selected_class = str(mdef.get("cls", ""))
			break
	_apply_class(GameData.get_class_data(GameData.selected_class))
	_weapon.main_node = self
	var proj_sys: Node = get_tree().get_first_node_in_group("projectile_system")
	if proj_sys:
		proj_sys.on_hit = _weapon.on_projectile_hit
		proj_sys.on_kill = _weapon.on_projectile_kill
	Elements.damage_bonus = {}
	Elements.pen = {}
	_apply_gear()
	# Mythiques de test : appliqués en mémoire, sans sauvegarde.
	for mid in mythic_ids:
		var mdef: Dictionary = Mythics.get_def(mid)
		if not mdef.is_empty():
			# Simulation de test : +20 % d'augment_boost par augment de départ.
			for aug_id in mdef.get("augments", {}):
				Upgrades.augment_boost[aug_id] = float(Upgrades.augment_boost.get(aug_id, 0.0)) + 20.0
			_apply_mythic_rules(mdef)
	if not mythic_ids.is_empty():
		GameData.run_corruption = mini(mythic_ids.size(), 2)
	for lid in legendary_ids:
		Legendaries.apply(lid, self)
	EnemyScript.reset_resist_seen()
	# Effets de fusion portés par des variables statiques : remis à zéro à chaque partie.
	EnemyScript.guillotine_rank = -1
	ProjectileSystem.steel_storm_rank = -1
	# Fusion de test (voir README) : --fusion=<id> applique directement la fusion.
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--fusion="):
			_apply_fusion_test(arg.substr(9))
	# Relances et Bannir du Reliquaire.
	rerolls = 3 + GameData.relic()["rerolls"]
	banishes = GameData.relic()["banish"]
	# Attaque manuelle (clic / maintien), sauf option « automatique » ou test automatique.
	_weapon.manual = not GameData.data.get("auto_attack", false) and OS.get_cmdline_user_args().is_empty()
	# Tests : --gear=<n> génère n pièces en mémoire et en applique deux de familles différentes.
	var gear_count := int(Bench.arg_value("gear", ""))
	if gear_count > 0:
		_test_gear(gear_count)
	# Tests : --element=<id> force l'élément de l'arme du joueur.
	var forced_element := Bench.arg_value("element", "")
	if forced_element != "":
		_weapon.element = forced_element
	var hints: Array[String] = []
	if _weapon.manual:
		hints.append("%s : attaquer (maintiens pour attaquer en continu)" % InputSetup.action_label("attack"))
	for s in _skills.skills:
		if Skills.AIM.has(s.id):
			hints.append("Maintiens %s ou %s : choisis où lancer ton sort" % [InputSetup.action_label("skill_1"), InputSetup.action_label("skill_2")])
			break
	if not hints.is_empty() and OS.get_cmdline_user_args().is_empty():
		get_tree().create_timer(1.2).timeout.connect(func() -> void:
			_hud.show_toast("\n".join(hints)))
	# Annonce des Braises et de la corruption, après les rappels de touches.
	if (not GameData.run_braises.is_empty() or GameData.run_corruption > 0) and OS.get_cmdline_user_args().is_empty():
		get_tree().create_timer(2.5).timeout.connect(func() -> void:
			_hud.show_toast(Braises.summary(GameData.run_braises, GameData.run_corruption)))
	_spawner.enemy_killed.connect(_on_enemy_killed)
	_player.hurt.connect(_on_player_hurt)
	_zones.boss_defeated.connect(func(_z: int) -> void: kills += 1)
	_player.died.connect(_on_player_died)
	_player.revived.connect(_on_player_revived)
	_hud.reroll_requested.connect(_on_reroll)
	_hud.banish_requested.connect(_on_banish)
	Sound.music("battle")
	Sound.duck(false)
	_player.xp_changed.connect(_hud.update_xp)
	_player.leveled_up.connect(_on_player_leveled_up)
	_hud.menu_requested.connect(_return_to_menu)
	_hud.restart_requested.connect(_restart)
	_hud.codex_requested.connect(func() -> void: _hud.show_codex(upgrade_levels, _weapon.style))
	_hud.update_xp(_player.xp, _player.xp_to_next, _player.level)
	if Net.active:
		var net_game := NetGame.new()
		net_game.name = "NetGame"
		net_game.setup(self)
		add_child(net_game)
		if "--mp-host" in OS.get_cmdline_user_args() or "--mp-join" in OS.get_cmdline_user_args():
			_run_mp_test(net_game)
	var args := OS.get_cmdline_user_args()
	if "--late" in args or Bench.arg_value("mp-bench", "") != "" or "--mp-bench-join" in args \
			or Bench.arg_value("horde", "") != "":
		var bench := Bench.new()
		bench.name = "Bench"
		bench.main = self
		add_child(bench)
	if "--stress" in OS.get_cmdline_user_args():
		_run_stress_test()
	if "--jump-test" in OS.get_cmdline_user_args():
		_run_jump_test()
	if "--skills" in OS.get_cmdline_user_args():
		_run_skill_test()
	if "--xp-pace" in OS.get_cmdline_user_args():
		_run_xp_pace_test()
	if "--weapons" in OS.get_cmdline_user_args():
		_run_weapon_test()
	if "--maps" in OS.get_cmdline_user_args():
		_run_maps_test()
	if "--creatures" in OS.get_cmdline_user_args():
		var ct := CreatureTest.new()
		ct.main = self
		add_child(ct)
	if "--aim" in OS.get_cmdline_user_args():
		_run_aim_test()
	var event_arg := Bench.arg_value("event", "")
	if event_arg != "":
		get_tree().create_timer(3.0).timeout.connect(func() -> void:
			var events_node := get_node_or_null("Events")
			if events_node:
				events_node.start_event(event_arg, _player.global_position + Vector3(5,0,5), randi()))
	if "--hud-test" in OS.get_cmdline_user_args():
		_run_hud_test()
	if "--smoke-test" in OS.get_cmdline_user_args():
		_smoke_test = true
		_run_smoke_test()


## Applique les objets portés : affixes comme augments invisibles, élémentaires dans
## Elements.damage_bonus / pen, et légendaires via legendaries.gd si présent.
func _apply_gear() -> void:
	Elements.damage_bonus.clear()
	Elements.pen.clear()
	var class_id := GameData.selected_class
	var equipped := GameData.gear_equipped(class_id)
	for piece in equipped:
		if piece.is_empty():
			continue
		for affix in piece.get("affixes", []):
			if affix.get("id", "") == "aug_boost":
				continue
			var upgrade_id: String = affix.get("upgrade", "")
			if upgrade_id != "":
				var option := {
					"id": upgrade_id, "amount": float(affix.get("value", 0.0)),
					"rarity": "bronze", "rarity_name": "Bronze",
					"color": Color(0.85, 0.55, 0.32), "diamond": false,
				}
				option["amount"] *= 1.0 + 0.05 * (int(piece.get("level", 1)) - 1)
				Upgrades.apply(option, _player, _weapon, self)
			elif affix.get("element", "") != "":
				var element: String = affix.get("element", "")
				var value: float = float(affix.get("value", 0.0)) * (1.0 + 0.05 * (int(piece.get("level", 1)) - 1))
				if affix.get("pen", false):
					Elements.pen[element] = float(Elements.pen.get(element, 0.0)) + value
				else:
					Elements.damage_bonus[element] = float(Elements.damage_bonus.get(element, 0.0)) + value
	# Bonus d'augment des mythiques portés : s'ajoutent aux valeurs des augments.
	for piece in equipped:
		if piece.is_empty() or piece.get("rarity", "") != "mythic":
			continue
		for affix in piece.get("affixes", []):
			if affix.get("id", "") == "aug_boost":
				var aug_id: String = str(affix.get("augment", ""))
				var value: float = float(affix.get("value", 0.0)) * (1.0 + 0.05 * (int(piece.get("level", 1)) - 1))
				Upgrades.augment_boost[aug_id] = float(Upgrades.augment_boost.get(aug_id, 0.0)) + value
	# Mythiques portés : règles, augments de départ et élément.
	for piece in equipped:
		if piece.is_empty() or piece.get("rarity", "") != "mythic":
			continue
		var mdef: Dictionary = Mythics.get_def(str(piece.get("base", "")))
		if mdef.is_empty():
			continue
		_apply_mythic_rules(mdef)
	# Légendaires : chargement dynamique du fichier s'il existe.
	if ResourceLoader.exists("res://scripts/legendaries.gd"):
		var L: Script = load("res://scripts/legendaries.gd")
		for piece in equipped:
			if piece.is_empty() or piece.get("rarity", "") != "legendary":
				continue
			L.apply(str(piece.get("base", "")), self)


## Applique les effets non liés aux affixes d'un mythique :
## augments de départ (rangs), plafond relevé et élément d'arme.
func _apply_mythic_rules(mdef: Dictionary) -> void:
	for aug_id in mdef.get("augments", {}):
		var ranks: int = int(mdef["augments"][aug_id])
		for k in ranks:
			var option := Upgrades.make_by_id(aug_id, "bronze")
			if not option.is_empty():
				Upgrades.apply(option, _player, _weapon, self)
		upgrade_levels[aug_id] = int(upgrade_levels.get(aug_id, 0)) + ranks
		Upgrades.mythic_bonus[aug_id] = int(Upgrades.mythic_bonus.get(aug_id, 0)) + ranks
	if str(mdef.get("slot", "")) == "weapon" and str(mdef.get("element", "")) != "":
		_weapon.element = str(mdef.get("element", ""))
	var rule_id: String = str(mdef.get("id", ""))
	if rule_id != "":
		Mythics.apply_rule(rule_id, self)
		if mythic_trace:
			print("MYTHIC rule %s" % rule_id)
		if rule_id == "source_ring":
			for el in Elements.IDS:
				Elements.pen[el] = float(Elements.pen.get(el, 0.0)) + 15.0
			_zones.zone_changed.connect(_on_zone_changed_for_source_ring)
	if OS.get_cmdline_user_args().is_empty():
		_hud.show_toast("Mythique : %s" % mdef.get("name", ""))


## Test --gear : crée n pièces aléatoires, en équipe deux de familles différentes.
func _test_gear(n: int) -> void:
	for i in n:
		var slot = Gear.SLOTS[i % Gear.SLOTS.size()]
		var rarity := "rare" if i % 2 == 1 else "common"
		var piece: Dictionary = Gear.generate_piece(rarity, slot, 1, "", GameData.run_braises.size())
		GameData.add_gear(piece)
	# Équipe une pièce par famille pour la partie.
	var used := []
	for piece in GameData.gear_collection():
		var fam: String = piece.get("slot", "")
		var k := Gear.EQUIP_SLOTS.find(fam)
		if fam in used:
			k = Gear.EQUIP_SLOTS.rfind(fam) if used.count(fam) == 1 and fam == "ring" else -1
		if k < 0:
			continue
		GameData.set_gear_equipped(GameData.selected_class, k, int(piece.get("uid", 0)))
		used.append(fam)


func _apply_class(c: Dictionary) -> void:
	_player.max_health = c.max_health
	_player.health = c.max_health
	_player.move_speed = c.move_speed
	_player.health_regen = c.regen
	_player.pickup_radius = c.pickup_radius
	_weapon.fire_interval = c.fire_interval
	_weapon.damage = c.damage
	_weapon.projectile_count = c.projectile_count
	_weapon.pierce = c.pierce
	_weapon.attack_range = c.attack_range
	_weapon.element = str(c.get("element", ""))
	_player.apply_class(c)
	_skills.setup(c.id, _player, _weapon, GameData.skill_choice(c.id))
	_equipment.setup(GameData.selected_equipment(), _player, _weapon)
	var slot: Dictionary = _equipment.item.duplicate()
	slot.action = "equipment"
	_hud.setup_skills(_skills.skills + [slot])
	_hud.set_class_name(c.name)
	_hud.set_braises(GameData.run_braises, GameData.run_corruption)


func _process(delta: float) -> void:
	var prof_t := Prof.t()
	_process_step(delta)
	Prof.add(&"augments", prof_t)


func _process_step(delta: float) -> void:
	elapsed += delta
	if Net.active:
		# Multijoueur : pas de pause, le héros reste immobile et intouchable dans les menus.
		var busy: bool = _hud.is_paused or _hud.is_choosing
		_player.frozen = busy
		if busy:
			_player._invulnerable_time = maxf(_player._invulnerable_time, 0.3)
	var prof_hud := Prof.t()
	_hud.update_stats(_player.health, _player.max_health, elapsed, kills)
	Prof.add(&"hud", prof_hud)
	_tick_buffs(delta)
	prof_hud = Prof.t()
	_hud.update_dash(_player.dash_left, _player.dash_charges, _player.dash_progress)
	_hud.update_skills([_skills.cooldowns[0], _skills.cooldowns[1], _equipment.cooldown],
			[_skills.max_cooldown(0), _skills.max_cooldown(1), _equipment.max_cooldown()])
	Prof.add(&"hud", prof_hud)
	if nova_enabled and not _run_over:
		_nova_timer -= delta
		if _nova_timer <= 0.0:
			_nova_timer = NOVA_INTERVAL
			_soul_nova()
	if storm_enabled and not _run_over:
		_storm_timer -= delta
		if _storm_timer <= 0.0:
			_storm_timer = STORM_INTERVAL
			_storm_strike()
	if fusions.has("f_soul_well") and not _run_over:
		_soul_well_timer -= delta
		if _soul_well_timer <= 0.0:
			_soul_well_timer = _soul_well_interval
			for gem in get_tree().get_nodes_in_group("gems"):
				gem.attract()
	if combo > 0:
		_combo_timer -= delta
		if _combo_timer <= 0.0:
			combo = 0
			_hud.update_combo(0)
	if skull_crown:
		_weapon.combo_damage_bonus = minf(combo / 10.0 * 0.01, 0.5)
	else:
		_weapon.combo_damage_bonus = 0.0
	if dawn_hourglass and not _run_over:
		_hourglass_timer -= delta
		if _hourglass_timer <= 0.0:
			_hourglass_timer = 30.0
			_skills._slow(_player.global_position, 9999.0, 0.3, 3.0)
			var fx := Explosion.new()
			fx.radius = 10.0
			fx.color = Color(0.6, 0.8, 1.0)
			fx.height_ratio = 0.05
			fx.opacity = 0.2
			fx.soft = true
			fx.position = _player.global_position
			add_child(fx)
			if mythic_trace:
				mythic_fired_once("dawn_hourglass")
			elif OS.get_cmdline_user_args().is_empty():
				_hud.show_toast("Sablier de l'aube : le temps ralentit")
	# Défis accomplis en cours de partie : on prévient tout de suite.
	_challenge_timer -= delta
	if _challenge_timer <= 0.0 and not _run_over:
		_challenge_timer = 0.5
		var run_stats := _run_stats()
		# Cendres de la partie jusqu'ici : gain calculé (Braises comprises) + contrats.
		var ashes_now := int(GameData.ash_gain(run_stats).get("total", 0))
		for entry in GameData.run_contract_gains:
			ashes_now += int(entry[1])
		_hud.update_ashes(ashes_now)
		for ch in GameData.check_challenges(run_stats):
			var reward := GameData.reward_text(ch)
			_hud.show_toast("Défi accompli : %s" % ch.name + ("\n" + reward if reward != "" else ""))
		for c in GameData.check_contracts(run_stats):
			_hud.show_toast("Contrat accompli : %s\n+%d Cendres" % [c.name, c.reward])


func _run_stats() -> Dictionary:
	return {"time": elapsed, "level": _player.level, "kills": kills, "zone": _zones.zone,
		"combo": best_combo, "bosses": _zones.bosses_killed, "boss_names": _zones.boss_names,
		"class": GameData.selected_class, "item_used": _item_used, "diamonds": _diamonds_taken,
		"kills_by": _kills_by, "events": event_successes,
		"ash_mult": Braises.ash_mult(GameData.run_braises, GameData.run_corruption),
		"braises": GameData.run_braises.size() + GameData.run_corruption}


func _end_run() -> Array:
	if _run_over:
		return []
	_run_over = true
	return GameData.end_run(_run_stats())


func _on_player_died() -> void:
	# Multijoueur : à terre, en attendant qu'un allié le relève.
	var net_game := get_node_or_null("NetGame")
	if net_game and not net_game._over:
		net_game.on_local_downed()
		return
	show_game_over()


## Écran de fin de partie (en multijoueur : quand tout le groupe est tombé).
func show_game_over() -> void:
	Sound.duck(true)
	var newly := _end_run()
	var unlocked := []
	for ch in newly:
		var reward := GameData.reward_text(ch)
		if reward != "":
			unlocked.append(reward)
	if GameData.last_mastery_up > 0:
		unlocked.append("Maîtrise de %s : palier %d atteint" % [GameData.get_class_data(GameData.selected_class).name, GameData.last_mastery_up])
	var gain: Dictionary = GameData.last_ash_gain
	_hud.show_game_over(elapsed, kills, _player.level, unlocked, _zones.zone, gain)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = true
	# Les morts-vivants viennent s'acharner sur le corps derrière le menu.
	if not has_node("DeathFeast"):
		var feast := DeathFeast.new()
		feast.name = "DeathFeast"
		add_child(feast)
		feast.start(_player, get_node_or_null("CameraRig"))


func _return_to_menu() -> void:
	_end_run()
	Net.leave()
	get_tree().paused = false
	get_tree().change_scene_to_file(TITLE_SCENE)


func _restart() -> void:
	if Net.active:
		if not Net.is_host:
			_hud.show_toast("Seul l'hôte peut relancer la partie")
			return
		_end_run()
		Net.start_game()
		return
	GameData.reset_run_maps()
	_end_run()
	get_tree().paused = false
	get_tree().reload_current_scene()


func _on_player_leveled_up(_level: int) -> void:
	_pending_levels += 1
	if not _hud.is_choosing:
		_offer_upgrades()


func _offer_upgrades(with_sound := true, forced_rarity := "", force_diamond := false, keep_fusion: Variant = null) -> void:
	var bonus_title := false
	if forced_rarity != "" or force_diamond:
		bonus_title = true
	if _next_diamond:
		force_diamond = true
		_next_diamond = false
	var options := Upgrades.pick(3, upgrade_levels, _player.level, _banished, forced_rarity, force_diamond)
	options = options.map(func(o): return Upgrades.for_weapon(o, _weapon.style))
	for o in options:
		o.preview = Upgrades.preview(o, _player, _weapon, self)
	# Fusion : une par tranche de 10 niveaux, reproposée tant qu'elle n'est pas prise.
	var window: int = int(_player.level) / 10
	if window > _last_fusion_level and keep_fusion == null:
		var ready_fusions := Upgrades.fusion_ready(upgrade_levels, GameData.relic()["fusions"], _fusions_taken)
		if not ready_fusions.is_empty():
			var fusion_def: Dictionary = ready_fusions[0]
			var fusion_rank: int = GameData.fusion_rank(fusion_def.id)
			options.append(Upgrades.make_fusion(fusion_def, fusion_rank))
	if keep_fusion != null:
		options.append(keep_fusion)
	_current_options = options
	if options.is_empty():
		# Tout est au maximum : un soin complet à la place.
		_pending_levels = 0
		_player.heal(_player.max_health)
		return
	if with_sound:
		Sound.play("level_up")
	if not Net.active:
		get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var display_level: int = _player.level - _pending_levels + 1
	_hud.show_level_up(display_level, options, upgrade_levels, _on_upgrade_chosen, rerolls, banishes, bonus_title)
	if _smoke_test:
		_smoke_pick_first()


## Propose une bénédiction gratuite de rareté forcée (sanctuaire). Si un choix est
## déjà ouvert, elle s'ajoute simplement aux montées de niveau en attente.
func offer_bonus_upgrade(rarity_id := "gold") -> void:
	_pending_levels += 1
	if not _hud.is_choosing:
		_offer_upgrades(false, rarity_id, false)


## Relance : trois nouvelles propositions pour le même niveau.
func _on_reroll() -> void:
	if rerolls <= 0:
		return
	rerolls -= 1
	var keep_fusion: Variant = null
	for o in _current_options:
		if o.get("fusion", false):
			keep_fusion = o
			break
	_offer_upgrades(false, "", false, keep_fusion)


## Bannir : retire l'option choisie des propositions, conserve les deux autres,
## et ajoute une nouvelle proposition à la place.
func _on_banish(index: int) -> void:
	if banishes <= 0 or index < 0 or index >= _current_options.size():
		return
	if _current_options[index].get("fusion", false):
		return  # On ne bannit pas une carte de fusion.
	var banned_id: String = _current_options[index].id
	_banished.append(banned_id)
	banishes -= 1
	# Conserver les options non bannies.
	var kept := []
	for i in _current_options.size():
		if i != index:
			kept.append(_current_options[i])
	# Générer une nouvelle option en excluant les ids déjà affichés et les bannis.
	var excluded := _banished.duplicate()
	if not excluded.has(banned_id):
		excluded.append(banned_id)
	for o in kept:
		if not excluded.has(o.id):
			excluded.append(o.id)
	var candidates := Upgrades.pick(1, upgrade_levels, _player.level, excluded)
	var new_options := kept
	if not candidates.is_empty():
		var new_opt: Dictionary = candidates[0]
		new_opt = Upgrades.for_weapon(new_opt, _weapon.style)
		new_opt.preview = Upgrades.preview(new_opt, _player, _weapon, self)
		new_options.append(new_opt)
	_current_options = new_options
	# Ré-ouvrir le menu du même niveau.
	var level_display: int = _player.level - _pending_levels + 1
	if not Net.active:
		get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_hud.show_level_up(level_display, new_options, upgrade_levels, _on_upgrade_chosen, rerolls, banishes)
	if _smoke_test:
		_smoke_pick_first()


func _on_upgrade_chosen(option: Dictionary) -> void:
	_apply_upgrade(option)
	if option.get("fusion", false):
		_last_fusion_level = int(_player.level) / 10
		_fusions_taken.append(option.id)
	_pending_levels -= 1
	if _pending_levels > 0:
		_offer_upgrades()
	else:
		get_tree().paused = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Test automatique (voir README) : donne de l'XP, fait avancer et sauter le
## joueur, ouvre le menu pause, affiche l'état de la partie, enregistre des
## captures puis quitte.
var _smoke_save := {}
## Timer du Puits d'âmes (fusion).
var _soul_well_timer := 0.0
var _soul_well_interval := 20.0


func _run_smoke_test() -> void:
	# La sauvegarde est remise en l'état à la fin (Cendres, contrats… gagnés en test).
	_smoke_save = GameData.data.duplicate(true)
	await get_tree().create_timer(0.5).timeout
	_player.add_xp(80)  # assez pour deux montées de niveau d'un coup
	await get_tree().create_timer(2.0).timeout
	while _hud.is_choosing or get_tree().paused:
		await get_tree().create_timer(0.2).timeout
	var start := _player.global_position
	Input.action_press("move_forward")
	await get_tree().create_timer(1.5).timeout
	Input.action_press("jump")
	await get_tree().create_timer(0.3).timeout
	Input.action_release("jump")
	var jump_height := _player.global_position.y
	await get_tree().create_timer(1.0).timeout
	Input.action_release("move_forward")
	_hud.show_toast("Défi accompli : Test\nClasse test débloquée")
	await get_tree().create_timer(4.0).timeout
	print("SMOKE fps=%d quality=%s" % [Engine.get_frames_per_second(), GameData.GRAPHICS_LEVELS[GameData.graphics_quality()]])
	print("SMOKE class=%s moved=%.2f jump_y=%.2f enemies=%d kills=%d gems=%d hp=%.0f level=%d xp=%d/%d upgrades=%s" % [
		GameData.selected_class, start.distance_to(_player.global_position), jump_height,
		get_tree().get_node_count_in_group("enemies"), kills,
		get_tree().get_node_count_in_group("gems"), _player.health,
		_player.level, _player.xp, _player.xp_to_next, upgrade_levels])
	_save_screenshot("smoke_test.png")
	_hud.toggle_pause()
	await get_tree().create_timer(0.4).timeout
	_save_screenshot("smoke_pause.png")
	(_hud._pause_root.find_child("GameGuide", true, false) as Button).pressed.emit()
	await get_tree().create_timer(0.3).timeout
	assert(_hud._guide.visible and _hud.is_paused and get_tree().paused,
			"Le livre doit rester consultable pendant la pause")
	_save_screenshot("smoke_guide_pause.png")
	var close_guide := InputEventKey.new()
	close_guide.keycode = KEY_ESCAPE
	close_guide.physical_keycode = KEY_ESCAPE
	close_guide.pressed = true
	Input.parse_input_event(close_guide)
	await get_tree().create_timer(0.2).timeout
	assert(not _hud._guide.visible and _hud._pause_root.visible and _hud.is_paused and get_tree().paused,
			"Fermer le livre doit revenir à la pause, sans relancer la partie")
	print("SMOKE guide_pause closed_to_pause=true")
	_hud.show_codex(upgrade_levels, _weapon.style)
	await get_tree().create_timer(0.4).timeout
	_save_screenshot("smoke_codex.png")
	_hud._codex.closed.emit()
	_hud.toggle_pause()
	await _smoke_test_zones()
	get_tree().quit()


func _smoke_pick_first() -> void:
	await get_tree().create_timer(1.3).timeout
	if not _levelup_captured:
		_levelup_captured = true
		_save_screenshot("smoke_levelup.png")
		# Relance : de nouvelles propositions, une relance en moins.
		var before := rerolls
		_hud._reroll()
		print("SMOKE reroll rerolls=%d->%d choosing=%s" % [before, rerolls, _hud.is_choosing])
		return
	if not _reroll_captured:
		_reroll_captured = true
		_save_screenshot("smoke_levelup_reroll.png")
		# Bannir (charge donnée au test) : la première carte est remplacée, le menu
		# se rouvre et rappelle cette fonction.
		banishes = 1
		var first_id: String = _current_options[0].id
		_hud.show_level_up(_player.level - _pending_levels + 1, _current_options, upgrade_levels, _on_upgrade_chosen, rerolls, banishes)
		await get_tree().create_timer(1.0).timeout
		_hud._levelup.toggle_banish_mode()
		_hud._choose(0)
		print("SMOKE banish banished=%s left=%d options=%s ok=%s" % [_banished, banishes,
			_current_options.map(func(o): return o.id), first_id in _banished and _current_options.all(func(o): return o.id != first_id)])
		return
	if not _choose_captured:
		_choose_captured = true
		_save_screenshot("smoke_levelup_banish.png")
		_hud._choose(0)
		await get_tree().create_timer(0.12).timeout
		_save_screenshot("smoke_levelup_choose.png")
		return
	_hud._choose(0)


## --hud-test : remplit le HUD (alliés, bonus, recharges, Braises, événement, PV bas),
## capture hud_full.png et hud_low.png, mesure le coût du HUD, puis quitte.
func _run_hud_test() -> void:
	await get_tree().create_timer(2.5).timeout
	_hud.set_braises(["tough", "mist", "elites"], 1)
	var allies := []
	var names := ["Aldric", "Brune", "Cassius", "Dagny", "Elric"]
	var ids := ["knight", "ranger", "pyro", "knight", "ranger"]
	for i in 5:
		var c := GameData.get_class_data(ids[i])
		allies.append({"name": names[i], "class_id": ids[i], "color": c.ember,
			"hp": [1.0, 0.62, 0.18, 0.0, 0.85][i], "level": 3 + i, "down": i == 3, "revive": 0.4})
	_hud.update_party(allies)
	_hud.update_xp(_player.xp_to_next * 2 / 3, _player.xp_to_next, 4)
	buffs["boots"] = BUFF_DURATION
	buffs["bow"] = BUFF_DURATION * 0.4
	_skills.cooldowns[0] = _skills.max_cooldown(0) * 0.65
	_skills.cooldowns[1] = 2.4
	_player.dash_left = 0
	_player.dash_progress = 0.3
	var events_node := get_node_or_null("Events")
	if events_node:
		events_node.start_event("sanctuary", _player.global_position + Vector3(6, 0, 6), 1)
	await get_tree().create_timer(1.2).timeout
	_player.dash_left = 0
	_player.dash_progress = 0.2
	_hud.update_party(allies)  # portraits rendus entre-temps
	await get_tree().process_frame
	await get_tree().process_frame
	_save_screenshot("hud_full.png")
	_hud.toggle_party()
	await get_tree().process_frame
	_save_screenshot("hud_party_folded.png")
	_hud.toggle_party()
	_player.health = _player.max_health * 0.2
	_hud.update_combo(42)
	await get_tree().create_timer(1.5).timeout
	_save_screenshot("hud_low.png")
	# Coût du HUD : temps de traitement moyen sur 120 images.
	var t0 := Time.get_ticks_usec()
	for i in 120:
		_hud.update_stats(_player.health - i * 0.1, _player.max_health, elapsed + i, kills + i)
		_hud.update_skills([_skills.cooldowns[0] - i * 0.016, 1.0, 0.0], [_skills.max_cooldown(0), 8.0, 1.0])
	print("HUD update_cost_us=%.1f per frame  fps=%d" % [(Time.get_ticks_usec() - t0) / 120.0, Engine.get_frames_per_second()])
	get_tree().quit()


func _save_screenshot(file_name: String) -> void:
	var path := ProjectSettings.globalize_path("user://" + file_name)
	get_viewport().get_texture().get_image().save_png(path)
	print("SMOKE screenshot=", path)


# ---------- objets ramassables ----------

## Appelé par pickup.gd quand le joueur ramasse un objet.
func apply_pickup(kind: String) -> void:
	var info: Dictionary = Pickup.KINDS.get(kind, {})
	var color: Color = info.get("color", Color.WHITE)
	match kind:
		"gear_chest":
			_open_gear_chest()
		"heart":
			_player.heal(HEART_HEAL)
			_hud.show_pickup("Cœur  ·  +%d PV" % HEART_HEAL, color)
		"magnet":
			var count := 0
			for gem in get_tree().get_nodes_in_group("gems"):
				gem.attract()
				count += 1
			_hud.show_pickup("Aimant  ·  %d âmes attirées" % count, color)
		"bomb":
			_detonate_bomb()
			_hud.show_pickup("Bombe !", color)
		"boots":
			buffs["boots"] = BUFF_DURATION
			_player.speed_multiplier = 1.5
			_hud.show_pickup("Bottes  ·  vitesse +50 %% pendant %d s" % BUFF_DURATION, color)
		"bow":
			buffs["bow"] = BUFF_DURATION
			_weapon.fire_rate_multiplier = 2.0
			_hud.show_pickup("Arc  ·  cadence x2 pendant %d s" % BUFF_DURATION, color)


## Ouvre le coffre de gardien : génère une pièce commune ou rare selon la zone et
## les Braises, l'ajoute à la collection et affiche un toast.
func _open_gear_chest() -> void:
	var zone = _zones.zone
	var braises_count := GameData.run_braises.size()
	var rare_chance = 0.25 + 0.10 * (zone - 1) + 0.05 * braises_count
	var rarity := "rare" if randf() < rare_chance else "common"
	var slot: String = Gear.SLOTS[randi() % Gear.SLOTS.size()]
	# Légendaire (si legendaries.gd existe) : 3 % + 1 % par zone.
	if ResourceLoader.exists("res://scripts/legendaries.gd"):
		var L: Script = load("res://scripts/legendaries.gd")
		var leg_chance = 0.03 + 0.01 * (zone - 1)
		if randf() < leg_chance:
			var legs: Array = L.LIST.filter(func(l): return l.cls == "" or l.cls == GameData.selected_class)
			if not legs.is_empty():
				var leg: Dictionary = legs[randi() % legs.size()]
				var piece := {
					"uid": 0, "base": leg.id, "name": leg.name, "rarity": "legendary",
					"slot": leg.slot, "level": 1, "reforged": -1,
					"affixes": Gear.roll_legendary_affixes(leg.slot, braises_count),
					"cls": leg.cls,
				}
				var msg := GameData.add_gear(piece)
				_hud.show_toast("Coffre de gardien : %s" % msg)
				Sound.play("pickup")
				return
	var piece: Dictionary = Gear.generate_piece(rarity, slot, 1, "", braises_count)
	var msg := GameData.add_gear(piece)
	_hud.show_toast("Coffre de gardien : %s" % msg)
	Sound.play("pickup")


## Dégâts à tous les ennemis (gardiens compris) dans un rayon autour du joueur.
## Les dégâts suivent la difficulté de la zone pour rester utiles.
func _detonate_bomb() -> void:
	var center := _player.global_position
	var fx := Explosion.new()
	fx.radius = BOMB_RADIUS
	fx.height_ratio = 0.35
	fx.position = center
	add_child(fx)
	get_tree().call_group("camera_rig", "shake", 0.6)
	var damage: float = BOMB_DAMAGE * _zones.hp_mult()
	for enemy in get_tree().get_nodes_in_group("enemies").duplicate():
		if is_instance_valid(enemy) and enemy.global_position.distance_to(center) <= BOMB_RADIUS:
			var push: Vector3 = enemy.global_position - center
			enemy.take_damage(damage, push.normalized() * 16.0)


func _tick_buffs(delta: float) -> void:
	if buffs.is_empty():
		return
	for id in buffs.keys():
		buffs[id] -= delta
		if buffs[id] <= 0.0:
			buffs.erase(id)
			match id:
				"boots": _player.speed_multiplier = 1.0
				"bow": _weapon.fire_rate_multiplier = 1.0
	_hud.update_buffs(buffs)


## Suite du test automatique : objets, gardien, portail, zone 2.
func _smoke_test_zones() -> void:
	await get_tree().create_timer(0.5).timeout
	# Le test reste immobile au milieu de la horde : on le rend plus robuste.
	_player.max_health = 600.0
	_player.heal(600.0)
	while get_tree().paused:
		await get_tree().process_frame
	# Raretés : un menu avec Argent, Or et Diamant, puis les autres diamants.
	get_tree().paused = true
	var rare_options := [Upgrades.make_by_id("damage", "silver"), Upgrades.make_by_id("multishot", "gold"),
		Upgrades.make_by_id("d_crown")]
	rare_options = rare_options.map(func(o): return Upgrades.for_weapon(o, _weapon.style))
	for o in rare_options:
		o.preview = Upgrades.preview(o, _player, _weapon, self)
	_hud.show_level_up(_player.level, rare_options, upgrade_levels, func(o: Dictionary) -> void:
		_apply_upgrade(o)
		get_tree().paused = false)
	await get_tree().create_timer(1.3).timeout
	_save_screenshot("smoke_rarity.png")
	_hud._choose(2)
	for id in ["d_nova", "d_vampire", "d_shadow", "d_fury", "d_storm", "d_phoenix", "d_titan", "d_hourglass",
			"crit", "ferocity", "crit_power", "d_reaper", "armor", "xp_gain", "skill_power", "leech", "knockback", "reroll",
			"skill_area", "skill_echo", "skill_heal", "skill_haste", "skill_flow", "d_ritual", "d_twin"]:
		_on_upgrade_chosen_silent(id)
	print("SMOKE new_upgrades crit=%.2f armor=%.2f xp_mult=%.2f power=%.2f heal_kill=%.1f knock=%.2f storm=%s revives=%d cd_mult=%.2f" % [
		_weapon.crit_chance, _player.armor_mult, _player.xp_mult, _skills.power_mult, heal_per_kill,
		_weapon.knockback_mult, storm_enabled, _player.revives, _skills.cooldown_mult])
	print("SMOKE skill_upgrades area=%.2f echo=%.2f heal=%.0f haste=%.2f flow=%.1f ritual=%s twin=%s rerolls=%d" % [
		_skills.area_mult, _skills.echo_chance, _skills.heal_on_cast, _skills.haste_on_cast, _skills.flow_per_kill,
		_skills.ritual, _skills.twin, rerolls])
	var cast_ok: bool = _skills.use(0)
	print("SMOKE skill_cast ok=%s cast_rate=%.2f" % [cast_ok, _weapon.cast_rate_mult])
	var odds := {}
	for i in 2000:
		var r: String = Upgrades.roll_rarity(1).id
		odds[r] = odds.get(r, 0) + 1
	print("SMOKE rarity odds_lvl1=%s diamond_chance=%.3f dmg=%.1f shots=%d dash_mult=%.0f heal_per_kill=%.0f nova=%s" % [
		odds, Upgrades.diamond_chance(1), _weapon.damage, _weapon.projectile_count,
		_player.dash_damage_mult, heal_per_kill, nova_enabled])
	await get_tree().create_timer(3.5).timeout
	_save_screenshot("smoke_diamonds.png")
	# Dash : deux charges, invulnérable pendant le dash.
	_on_upgrade_chosen_silent("dash_charges")
	# Au centre (toujours dégagé), loin des murs que la carte tirée a pu placer.
	_player.global_position = Vector3(0.0, _player.global_position.y, 0.0)
	await get_tree().physics_frame
	var dash_start := _player.global_position
	var hp_dash: float = _player.health
	Input.action_press("dash")
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_release("dash")
	_player.take_damage(50)
	var invulnerable: bool = _player.is_invulnerable()
	await get_tree().create_timer(0.06).timeout
	var dash_fov: float = get_tree().get_first_node_in_group("camera_rig")._camera.fov
	_save_screenshot("smoke_dash.png")
	# Chiffres de dégâts sur un ennemi juste devant la caméra.
	var fwd := Vector3.FORWARD.rotated(Vector3.UP, _player.camera_yaw)
	var dummy: Node3D = _spawner.spawn_at(_player.global_position + fwd * 4.0)
	dummy.max_health = 999.0
	dummy.health = 999.0
	for n in [3.0, 12.0, 1.5]:
		dummy.take_damage(n, fwd * 6.0)
		await get_tree().create_timer(0.08).timeout
	_save_screenshot("smoke_hit.png")
	await get_tree().create_timer(0.3).timeout
	print("SMOKE dash moved=%.2f invulnerable=%s hp=%.0f->%.0f charges=%d/%d" % [
		dash_start.distance_to(_player.global_position), invulnerable, hp_dash, _player.health,
		_player.dash_left, _player.dash_charges])
	var kinds := Pickup.KINDS.keys()
	var spawned := []
	for i in kinds.size():
		var p := Pickup.new()
		p.kind = kinds[i]
		var a: float = _player.camera_yaw + (i - 2) * 0.35
		p.position = _player.global_position + Vector3(sin(a), 0.0, cos(a)) * -4.0
		p.position.y = preload("res://scripts/terrain.gd").height(p.position.x, p.position.z)
		add_child(p)
		spawned.append(p)
	await get_tree().create_timer(1.2).timeout
	_save_screenshot("smoke_pickups.png")
	while get_tree().paused:
		await get_tree().process_frame
	_player.take_damage(40)
	var hp_before: float = _player.health
	for p in spawned:
		if is_instance_valid(p):
			p.global_position = _player.global_position
			await get_tree().create_timer(0.25).timeout
	await get_tree().create_timer(0.3).timeout
	print("SMOKE pickups hp=%.0f->%.0f buffs=%s speed_x=%.1f fire_x=%.1f gems_left=%d" % [
		hp_before, _player.health, buffs, _player.speed_multiplier,
		_weapon.fire_rate_multiplier, get_tree().get_node_count_in_group("gems")])

	_zones.spawn_boss()
	await get_tree().create_timer(2.5).timeout
	_save_screenshot("smoke_boss.png")
	var boss: Node3D = _zones.boss
	print("SMOKE boss=%s hp=%.0f/%.0f zone=%d" % [boss.boss_name, boss.health, boss.max_health, _zones.zone])
	boss.take_damage(boss.health + 1.0)
	await get_tree().create_timer(1.5).timeout
	var portal := get_tree().get_first_node_in_group("portal") as Node3D
	print("SMOKE portal=%s pickups=%d" % [portal != null, get_tree().get_node_count_in_group("pickups")])
	_save_screenshot("smoke_portal.png")
	if portal:
		_player.global_position = portal.global_position
	await _zones.zone_changed
	await get_tree().create_timer(2.5).timeout
	print("SMOKE zone=%d name=%s enemies=%d level=%d" % [
		_zones.zone, _zones.current().name,
		get_tree().get_node_count_in_group("enemies"), _player.level])
	_save_screenshot("smoke_zone2.png")
	# Événements : sanctuaire, éclipse et âmes dorées.
	var events_node := get_node_or_null("Events")
	var events_ok := true
	if events_node:
		events_node.start_event("sanctuary", _player.global_position + Vector3(5,0,5), 12345)
		await get_tree().create_timer(3.0).timeout
		_save_screenshot("smoke_event.png")
		events_node.force_end()
		await get_tree().create_timer(0.5).timeout
		events_node.start_event("eclipse", _player.global_position, 54321)
		await get_tree().create_timer(2.0).timeout
		events_node.force_end()
		await get_tree().create_timer(0.5).timeout
		events_node.start_event("golden_souls", _player.global_position, 99999)
		await get_tree().create_timer(2.0).timeout
		events_node.force_end()
		events_ok = events_node.current_event_id == "" and not events_node.event_active
		print("SMOKE events ok=%s" % events_ok)
	else:
		print("SMOKE events ok=false (no Events node)")

	# Fusions : Frénésie et Tempête d'acier quelques secondes.
	_apply_fusion_test("f_frenzy")
	_apply_fusion_test("f_steel_storm")
	await get_tree().create_timer(3.0).timeout
	_fusion_smoke_ok = _weapon.frenzy_rank >= 0 and ProjectileSystem.steel_storm_rank >= 0 		and fusions.has("f_frenzy") and fusions.has("f_steel_storm")
	print("SMOKE fusion ok=%s" % _fusion_smoke_ok)
	# Objets portés : génère 30 communes et 30 rares, vérifie les bornes.
	var gear_ok := true
	var saved_gear: Array = GameData.data.get("gear", []).duplicate(true)
	var saved_equipped: Dictionary = GameData.data.get("gear_equipped", {}).duplicate(true)
	var saved_next_uid: int = int(GameData.data.get("gear_next_uid", 1))
	GameData.data["gear"] = []
	GameData.data["gear_equipped"] = {}
	for i in 30:
		var slot = Gear.SLOTS[i % Gear.SLOTS.size()]
		var rarity := "rare" if i % 2 == 1 else "common"
		var piece: Dictionary = Gear.generate_piece(rarity, slot, 1, "", GameData.run_braises.size())
		GameData.add_gear(piece)
		# Rare avec un coût (affixe négatif) : le premier affixe vaut jusqu'à 1,5 × le max.
		var piece_cost := false
		for affix in piece.get("affixes", []):
			if float(affix.get("value", 0.0)) < 0.0:
				piece_cost = true
		for affix in piece.get("affixes", []):
			var def: Dictionary = Gear.affix_by_id(affix.get("id", ""))
			var max_allowed: float = def.max
			if affix.get("greater", false) or piece_cost:
				max_allowed *= 1.5
			if float(affix.get("value", 0.0)) > max_allowed + 0.001:
				gear_ok = false
			if affix.get("greater", false) and piece.get("rarity", "") == "common":
				gear_ok = false
	for piece in GameData.gear_collection():
		if piece.get("rarity", "") == "rare":
			var has_cost := false
			for affix in piece.get("affixes", []):
				if float(affix.get("value", 0.0)) < 0.0:
					has_cost = true
			if has_cost and piece.get("affixes", []).size() != 2:
				gear_ok = false
	print("SMOKE gear ok=%s" % gear_ok)
	GameData.data["gear"] = saved_gear
	GameData.data["gear_equipped"] = saved_equipped
	GameData.data["gear_next_uid"] = saved_next_uid

	# Légendaires : anneau du parjure, lanterne des âmes et flaque de feu.
	var legendary_ok := true
	var hp_max_before: float = _player.max_health
	Legendaries.apply("perjury_ring", self)
	legendary_ok = legendary_ok and _player.max_health < hp_max_before * 0.999
	_player.health = _player.max_health * 0.5
	var hp_before_heal: float = _player.health
	Legendaries.apply("soul_lantern", self)
	_player.health_regen = 0.0
	# Invulnérable pendant la mesure : un coup reçu masquerait le soin de la lanterne.
	var saved_invuln: float = _player._invulnerable_time
	_player._invulnerable_time = 5.0
	var lantern_gem: Node3D = preload("res://scenes/xp_gem.tscn").instantiate()
	lantern_gem.position = _player.global_position
	add_child(lantern_gem)
	await get_tree().create_timer(1.5).timeout
	legendary_ok = legendary_ok and _player.health > hp_before_heal
	_player._invulnerable_time = saved_invuln
	var enemy_for_pool = _spawner.spawn_at(_player.global_position + Vector3.FORWARD * 3.0)
	if is_instance_valid(enemy_for_pool):
		GroundFire.get_for(self).add(enemy_for_pool.global_position, 1.0, 1.0, 1.0, "fire", false)
		var ground_fire = get_node_or_null("GroundFire")
		legendary_ok = legendary_ok and ground_fire != null and ground_fire.pool_count() > 0
	print("SMOKE legendary ok=%s (pv_max %.0f->%.0f, pv %.1f->%.1f, flaques %s)" % [legendary_ok, hp_max_before, _player.max_health, hp_before_heal, _player.health, get_node_or_null("GroundFire") != null])
	# Objets mythiques : génération, affixes, plafond relevé et recettes valides.
	var mythic_piece_ok := false
	var mythic_bonus_ok := false
	var mythic_recipes_ok := true
	var dawn_def: Dictionary = Mythics.get_def("dawn_ash")
	if not dawn_def.is_empty():
		var mythic_piece: Dictionary = Gear.make_mythic(dawn_def)
		var boost_ids: Array = []
		for a in mythic_piece.get("affixes", []):
			if a.get("id", "") == "aug_boost":
				boost_ids.append(str(a.get("augment", "")))
		var boost_ok: bool = boost_ids.size() == 2 and "ferocity" in boost_ids and "skill_area" in boost_ids
		var text_ok: bool = false
		for a in mythic_piece.get("affixes", []):
			if a.get("id", "") == "aug_boost":
				var txt: String = Gear.affix_text(a)
				var aug_label: String = Upgrades.base_def(str(a.get("augment", ""))).get("name", "?")
				text_ok = text_ok or (txt.contains("% à l'augment") and txt.contains(aug_label))
		mythic_piece_ok = mythic_piece.get("rarity", "") == "mythic" and mythic_piece.get("affixes", []).size() == 4 and boost_ok and text_ok
		# Vérification de l'effet d'augment_boost sur make_by_id.
		var saved_augment_boost := Upgrades.augment_boost.duplicate(true)
		Upgrades.augment_boost = {}
		var base_ferocity: float = Upgrades.make_by_id("ferocity", "bronze").amount
		Upgrades.augment_boost["ferocity"] = 50.0
		var boosted_ferocity: float = Upgrades.make_by_id("ferocity", "bronze").amount
		Upgrades.augment_boost = saved_augment_boost
		var boost_ratio_ok: bool = is_equal_approx(boosted_ferocity / base_ferocity, 1.5)
		mythic_piece_ok = mythic_piece_ok and boost_ratio_ok
		var saved_mythic_bonus := Upgrades.mythic_bonus.duplicate(true)
		Upgrades.mythic_bonus = {}
		var rank_before := Upgrades.max_rank("ferocity")
		Upgrades.mythic_bonus["ferocity"] = 3
		var rank_after := Upgrades.max_rank("ferocity")
		mythic_bonus_ok = rank_after == rank_before + 3
		Upgrades.mythic_bonus = saved_mythic_bonus
	var valid_resources := {}
	for r in Gear.RESOURCES:
		valid_resources[r.id] = true
	for m in Mythics.LIST:
		var recipe: Dictionary = m.get("recipe", {})
		var total := 0
		for res_id in recipe:
			total += int(recipe[res_id])
			if not valid_resources.has(res_id):
				mythic_recipes_ok = false
		if total != 10:
			mythic_recipes_ok = false
	var mythic_ok: bool = mythic_piece_ok and mythic_bonus_ok and mythic_recipes_ok
	print("SMOKE mythic ok=%s" % mythic_ok)
	# Maîtrise : vérifie les paliers et le légendaire en mémoire, sans modifier la sauvegarde.
	var saved_mastery: Dictionary = GameData.data.get("mastery", {}).duplicate(true)
	var saved_skin: Dictionary = GameData.data.get("skin", {}).duplicate(true)
	var m_saved_gear: Array = GameData.data.get("gear", []).duplicate(true)
	var m_saved_gear_next_uid: int = int(GameData.data.get("gear_next_uid", 1))
	var mastery_ok := true
	mastery_ok = mastery_ok and Mastery.tier_for(0) == 0
	mastery_ok = mastery_ok and Mastery.tier_for(300) == 1
	mastery_ok = mastery_ok and Mastery.tier_for(9000) == 5
	GameData.data["mastery"] = {}
	var gained_tier := GameData.add_mastery("knight", 5000)
	mastery_ok = mastery_ok and gained_tier >= 4
	var has_legendary := false
	for piece in GameData.gear_collection():
		if piece.get("base", "") == "ember_blade":
			has_legendary = true
			break
	mastery_ok = mastery_ok and has_legendary
	GameData.data["mastery"] = {}
	GameData.data["skin"] = {}
	# Palier 0 : le skin du palier 3 est refusé.
	GameData.set_skin("knight", 1)
	mastery_ok = mastery_ok and GameData.skin_for("knight").is_empty()
	var leg_before := has_legendary
	GameData.add_mastery("knight", 9000)
	GameData.set_skin("knight", 1)
	var skin1 := GameData.skin_for("knight")
	var skin_ok: bool = not skin1.is_empty() and skin1.get("tint", Color.WHITE) == Mastery.SKINS["knight"][1]["tint"]
	var title_ok: bool = GameData.class_title("knight") != ""
	mastery_ok = mastery_ok and skin_ok and title_ok
	print("SMOKE mastery ok=%s (paliers %s, légendaire %s, skin %s, titre %s)" % [mastery_ok, gained_tier, leg_before, skin_ok, title_ok])
	GameData.data["mastery"] = saved_mastery
	GameData.data["skin"] = saved_skin
	GameData.data["gear"] = m_saved_gear
	GameData.data["gear_next_uid"] = m_saved_gear_next_uid
	# Charge maximale : rythme d'apparition au plus haut pendant 8 s.
	_player._invulnerable_time = 999.0
	_spawner.elapsed = 900.0
	await get_tree().create_timer(8.0).timeout
	print("SMOKE stress enemies=%d (max %d) gems=%d fps=%d" % [
		get_tree().get_node_count_in_group("enemies"), _spawner.max_enemies,
		get_tree().get_node_count_in_group("gems"), Engine.get_frames_per_second()])
	_save_screenshot("smoke_stress.png")
	print("SMOKE feel dash_fov=%.1f best_combo=%d kills=%d" % [dash_fov, best_combo, kills])
	# Éléments : on frappe un ennemi avec chaque élément via take_damage et on vérifie l'état.
	var elem_enemy: Node3D = _spawner.spawn_at(_player.global_position + Vector3.FORWARD * 5.0)
	elem_enemy.max_health = 1e9
	elem_enemy.health = 1e9
	elem_enemy.spawn_time = 0.0
	elem_enemy.move_speed = 0.0
	var elements_ok := true
	for el in ["fire", "poison", "ice", "chaos"]:
		var frost_before: int = elem_enemy.status_frost
		var crack_before: int = elem_enemy.status_crack
		var poison_before: int = elem_enemy.status_poison_charges
		elem_enemy.take_damage(10.0, Vector3.ZERO, el)
		await get_tree().create_timer(0.05).timeout
		match el:
			"fire":
				elements_ok = elements_ok and elem_enemy.status_burn_time > 0.0
			"poison":
				elements_ok = elements_ok and elem_enemy.status_poison_charges > poison_before
			"ice":
				elements_ok = elements_ok and elem_enemy.status_frost > frost_before
			"chaos":
				elements_ok = elements_ok and elem_enemy.status_crack > crack_before
	elem_enemy.take_damage(1e9, Vector3.ZERO, "")
	print("SMOKE elements ok=%s" % elements_ok)
	# Écran de mort avec le gain de Cendres ; la sauvegarde est remise en l'état ensuite.
	_run_over = false
	show_game_over()
	await get_tree().create_timer(1.0).timeout
	print("SMOKE death ashes=%s balance=%d" % [GameData.last_ash_gain, int(GameData.data.ashes)])
	_save_screenshot("smoke_death.png")
	GameData.data = _smoke_save
	GameData.save_data()


## Applique une amélioration sans passer par le menu (test automatique).
func _on_upgrade_chosen_silent(id: String, rarity := "bronze") -> void:
	_apply_upgrade(Upgrades.make_by_id(id, rarity))


## Applique directement une fusion (test --fusion=<id>) : met les sources au rang requis
## puis applique la fusion sans passer par le menu.
func _apply_fusion_test(id: String) -> void:
	var f := Upgrades.fusion_def(id)
	if f.is_empty():
		return
	var a: String = f.a
	var b: String = f.b
	upgrade_levels[a] = mini(3, Upgrades.max_rank(a))
	upgrade_levels[b] = mini(3, Upgrades.max_rank(b))
	var option := Upgrades.make_fusion(f, 0)
	_apply_upgrade(option)
	print("FUSION test applied: %s" % id)


func _apply_upgrade(option: Dictionary) -> void:
	Upgrades.apply(option, _player, _weapon, self)
	upgrade_levels[option.id] = upgrade_levels.get(option.id, 0) + 1
	if option.diamond:
		_diamonds_taken += 1
		_hud.show_toast("Bénédiction de diamant
%s" % option.name)


## Applique l'effet propre d'une fusion (les augments sources restent inchangés).
func apply_fusion(id: String, rank: int) -> void:
	fusions[id] = rank
	if not id in _fusions_taken:
		_fusions_taken.append(id)
	match id:
		"f_frenzy":
			_weapon.frenzy_rank = rank
		"f_guillotine":
			EnemyScript.guillotine_rank = rank
		"f_vampire_lord":
			_player.shield_max = _player.max_health * 0.25
		"f_soul_well":
			_soul_well_timer = 20.0
		"f_bastion":
			_player.bastion_rank = rank
		"f_shadow_scythe":
			_player.faux_rank = rank
		"f_choir":
			_skills.choir_rank = rank
		"f_black_ritual":
			_skills.black_ritual_rank = rank
			_skills.power_mult *= 1.4 + 0.1 * rank
		"f_steel_storm":
			ProjectileSystem.steel_storm_rank = rank
		"f_infinite_fervor":
			_skills.fervor_rank = rank


# ---------- sensations ----------

func _on_enemy_killed(kind: String = "") -> void:
	kills += 1
	_skills.on_kill()
	if heal_per_kill > 0.0:
		_player.heal(heal_per_kill)
	combo += 1
	best_combo = maxi(best_combo, combo)
	_combo_timer = COMBO_WINDOW
	_hud.update_combo(combo)
	if kind != "":
		_kills_by[kind] = int(_kills_by.get(kind, 0)) + 1


func _on_player_hurt(amount: float) -> void:
	get_tree().call_group("camera_rig", "shake", clampf(amount / 40.0, 0.2, 0.6))
	_hud.flash_hurt(clampf(amount / 60.0, 0.18, 0.45))


## Test de charge (voir README) : ennemis au plafond pendant 10 s, affiche les FPS.
func _run_stress_test() -> void:
	_player._invulnerable_time = 9999.0
	_spawner.elapsed = 900.0
	# --mythic-drive : ennemis faibles et conditions forcées pour vérifier les règles.
	if "--mythic-drive" in OS.get_cmdline_user_args():
		if not "--mythic-tough" in OS.get_cmdline_user_args():
			_spawner.elapsed = 60.0
		_drive_mythic_rules()
	var samples: Array[float] = []
	for i in 7:
		await get_tree().create_timer(2.0).timeout
		print("STRESS t=%ds enemies=%d fps=%d physics_ms=%.1f process_ms=%.1f" % [
			(i + 1) * 2, get_tree().get_node_count_in_group("enemies"), Engine.get_frames_per_second(),
			Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
			Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0])
		if i >= 2:
			samples.append(Engine.get_frames_per_second())
	var total := 0.0
	for s in samples:
		total += s
	print("STRESS moyenne_fps=%.0f (t=6 à 14 s, horde rassemblée) max_enemies=%d" % [total / samples.size(), _spawner.max_enemies])
	get_tree().quit()


## Nova d'âmes : onde qui frappe tous les ennemis proches.
func _soul_nova() -> void:
	var center := _player.global_position
	var fx := Explosion.new()
	fx.radius = NOVA_RADIUS
	fx.color = Color(0.55, 0.8, 1.0)
	fx.height_ratio = 0.12
	fx.opacity = 0.4
	fx.position = center
	add_child(fx)
	get_tree().call_group("camera_rig", "shake", 0.25)
	var damage: float = _weapon.damage * 4.0
	for enemy in get_tree().get_nodes_in_group("enemies").duplicate():
		if is_instance_valid(enemy) and enemy.global_position.distance_to(center) <= NOVA_RADIUS:
			var push: Vector3 = enemy.global_position - center
			enemy.take_damage(damage, push.normalized() * 12.0)


## Test des armes (voir README) : chaque classe combat 3 s, avec une capture prise
## juste après un coup ou un tir.
func _run_weapon_test() -> void:
	_player._invulnerable_time = 9999.0
	_player.xp_to_next = 1000000
	# Peu d'ennemis, placés à la main : les projectiles restent visibles.
	_spawner.max_enemies = 4
	for c in GameData.CLASSES:
		_apply_class(c)
		for e in get_tree().get_nodes_in_group("enemies"):
			e.queue_free()
		var p := _player.global_position
		for off in [Vector3(-7, 0, -6), Vector3(7, 0, -7), Vector3(-2, 0, -10), Vector3(3, 0, 8)]:
			_spawner.spawn_at(p + off)
		var before := kills
		await get_tree().create_timer(1.6).timeout
		var interval: float = _weapon.fire_interval / _weapon.fire_rate_multiplier
		for i in 400:
			await get_tree().physics_frame
			if _weapon._timer >= interval - 0.03:
				break
		await get_tree().create_timer(0.07 if c.weapon in ["sword", "greatsword"] else 0.12).timeout
		_save_screenshot("weapon_%s.png" % c.id)
		print("WEAPON class=%s style=%s kills=%d fps=%d" % [c.id, _weapon.style, kills - before, Engine.get_frames_per_second()])
	get_tree().quit()


## Test de la hauteur des contacts : un squelette collé au joueur ne le blesse pas
## quand il est en l'air au-dessus de lui, mais le blesse au sol.
func _run_jump_test() -> void:
	_spawner.max_enemies = 0
	_weapon.process_mode = Node.PROCESS_MODE_DISABLED
	await get_tree().create_timer(0.3).timeout
	for e in get_tree().get_nodes_in_group("enemies"):
		e.queue_free()
	_player.global_position.y = 2.0
	_player.velocity.y = 0.0
	var ground := Vector3(_player.global_position.x + 0.5, 0.0, _player.global_position.z)
	_player._invulnerable_time = 0.6
	var enemy: Node3D = _spawner.spawn_at(ground)
	enemy.spawn_time = 0.0
	for i in 30:  # le squelette apparaît un peu en l'air : on attend qu'il touche le sol
		_player.global_position.y = 2.0
		_player.velocity.y = 0.0
		await get_tree().physics_frame
	var hp_start: float = _player.health
	for i in 120:  # 2 s maintenu à 2 m au-dessus du sol
		_player.global_position.y = 2.0
		_player.velocity.y = 0.0
		await get_tree().physics_frame
	var hp_air: float = _player.health
	print("JUMP enemy_y=%.2f player_y=%.2f" % [enemy.global_position.y, _player.global_position.y])
	await get_tree().create_timer(2.0).timeout  # retombe au contact
	print("JUMP hp_start=%.0f hp_after_air=%.0f hp_after_ground=%.0f" % [hp_start, hp_air, _player.health])
	get_tree().quit()


## Test des compétences (voir README) : chaque classe lance ses deux compétences
## au milieu de quelques squelettes, avec une capture pour chacune.
func _run_skill_test() -> void:
	_spawner.max_enemies = 10
	_player.xp_to_next = 1000000
	var runs := []
	for c in GameData.CLASSES:
		for v in 2:
			runs.append([c, v])
	for run in runs:
		var c: Dictionary = run[0]
		var v: int = run[1]
		_apply_class(c)
		_skills.setup(c.id, _player, _weapon, [v, v])
		_player.max_health = 1000.0
		_player.health = 1000.0
		for e in get_tree().get_nodes_in_group("enemies"):
			e.queue_free()
		var p := _player.global_position
		for k in 8:
			var at := p + Vector3.FORWARD.rotated(Vector3.UP, TAU * k / 8.0) * (3.0 + k % 3)
			at.y = 0.0
			_spawner.spawn_at(at)
		await get_tree().create_timer(1.3).timeout
		for i in 2:
			var before := kills
			var hp_before: float = _player.health
			var ok: bool = _skills.use(i)
			await get_tree().create_timer(0.35).timeout
			_save_screenshot("skill_%s_%d%s.png" % [c.id, i + 1, "b" if v == 1 else ""])
			await get_tree().create_timer(1.2).timeout
			print("SKILL class=%s skill=%s used=%s kills=%d invuln=%s dmg_mult=%.1f speed=%.1f rate=%.1f hp=%.0f->%.0f cd=%.1f" % [
				c.id, _skills.skills[i].id, ok, kills - before, _player.is_invulnerable(),
				_player.damage_taken_mult, _player.skill_speed_mult, _weapon.skill_rate_mult,
				hp_before, _player.health, _skills.cooldowns[i]])
		await get_tree().create_timer(4.0).timeout
		print("SKILL class=%s after: wdmg=%.1f slot1=%s slot2=%s invuln=%s dmg_mult=%.1f speed=%.1f rate=%.1f pierce=%d regen=%.1f" % [
			c.id, _weapon.damage_mult, _skills.skills[0].id, _skills.skills[1].id, _player.is_invulnerable(), _player.damage_taken_mult, _player.skill_speed_mult,
			_weapon.skill_rate_mult, _weapon.pierce, _player.health_regen])
	# Équipements : chacun utilisé une fois au milieu de quelques ennemis.
	for it in Equipment.ITEMS:
		for k in 6:
			_spawner.spawn_at(_player.global_position + Vector3.FORWARD.rotated(Vector3.UP, TAU * k / 6.0) * 4.0)
		await get_tree().create_timer(0.8).timeout
		_player.health = 500.0
		_equipment.setup(it.id, _player, _weapon)
		var before := kills
		var ok: bool = _equipment.use()
		await get_tree().create_timer(0.3).timeout
		_save_screenshot("equip_%s.png" % it.id)
		print("EQUIP item=%s used=%s kills=%d hp=%.0f invuln=%s dmg_mult=%.1f tick=%.1f cd=%.0f" % [
			it.id, ok, kills - before, _player.health, _player.is_invulnerable(),
			_weapon.damage_mult, _skills.tick_mult, _equipment.cooldown])
		await get_tree().create_timer(1.0).timeout
	await get_tree().create_timer(8.0).timeout
	print("EQUIP after: dmg_mult=%.1f tick=%.1f" % [_weapon.damage_mult, _skills.tick_mult])
	get_tree().quit()


## Rythme de montée de niveau (voir README) : 3 minutes de jeu accélérées x4, joueur
## immobile et invulnérable, améliorations choisies automatiquement. Indicatif : un
## vrai joueur qui bouge ramasse plus d'âmes.
func _run_xp_pace_test() -> void:
	_player._invulnerable_time = 99999.0
	Engine.time_scale = 4.0
	for minute in [1, 2, 3]:
		while elapsed < minute * 60.0:
			if _hud.is_choosing:
				# Menu de montée de niveau ouvert : on prend la première proposition.
				_hud._choose(0)
			await get_tree().process_frame
		print("XPPACE minute=%d level=%d kills=%d" % [minute, _player.level, kills])
	Engine.time_scale = 1.0
	get_tree().quit()


## Orage maudit : un éclair frappe un ennemi au hasard à moins de 16 m.
func _storm_strike() -> void:
	var center := _player.global_position
	var near := get_tree().get_nodes_in_group("enemies").filter(func(e):
		return is_instance_valid(e) and e.global_position.distance_to(center) < 16.0)
	if near.is_empty():
		return
	var target: Node3D = near.pick_random()
	var at := target.global_position
	var bolt := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.12
	mesh.bottom_radius = 0.25
	mesh.height = 14.0
	bolt.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.7, 0.85, 1.0, 0.9)
	bolt.material_override = mat
	bolt.position = at + Vector3.UP * 7.0
	add_child(bolt)
	var tween := bolt.create_tween()
	tween.tween_property(mat, "albedo_color:a", 0.0, 0.25)
	tween.tween_callback(bolt.queue_free)
	var fx := Explosion.new()
	fx.radius = 2.2
	fx.color = Color(0.6, 0.8, 1.0)
	fx.height_ratio = 0.3
	fx.opacity = 0.45
	fx.position = at
	add_child(fx)
	var damage: float = _weapon.damage * 6.0
	for enemy in get_tree().get_nodes_in_group("enemies").duplicate():
		if is_instance_valid(enemy) and enemy.global_position.distance_to(at) <= 2.2:
			enemy.take_damage(damage, Vector3.ZERO)


## Cendres du phénix : explosion qui repousse tout, et un message.
func _on_player_revived() -> void:
	var center := _player.global_position
	var fx := Explosion.new()
	fx.radius = 9.0
	fx.color = Color(1.0, 0.55, 0.2)
	fx.height_ratio = 0.2
	fx.opacity = 0.5
	fx.position = center
	add_child(fx)
	get_tree().call_group("camera_rig", "shake", 0.6)
	for enemy in get_tree().get_nodes_in_group("enemies").duplicate():
		if is_instance_valid(enemy) and enemy.global_position.distance_to(center) <= 9.0:
			var push: Vector3 = enemy.global_position - center
			enemy.take_damage(_weapon.damage * 5.0, push.normalized() * 22.0)
	_hud.show_toast("Cendres du phénix\nTu renais !")


## Test : force les conditions des règles de mythiques (compétences, dash, PV bas,
## changement de zone, sablier, lanterne) pendant un test de charge.
func _drive_mythic_rules() -> void:
	for t in 14:
		await get_tree().create_timer(1.0).timeout
		for i in _skills.cooldowns.size():
			_skills.cooldowns[i] = 0.0
			_skills.use(i)
		Input.action_press("dash")
		await get_tree().physics_frame
		await get_tree().physics_frame
		Input.action_release("dash")
		_player.dash_left = maxi(_player.dash_left, 1)
		if t == 3:
			_player.health = _player.max_health * 0.4
			_hourglass_timer = 0.05
			lantern_charge = 59
		if t == 5:
			_zones.zone_changed.emit(2)
		# Aube-de-Cendre : un ennemi en feu, presque mort, frappé à l'épée.
		if _weapon.is_melee():
			var near: Array = _weapon._find_nearest_enemies(1, 30.0)
			if not near.is_empty():
				var target: Node3D = near[0]
				target.global_position = _player.global_position + Vector3.FORWARD * 1.2
				target.status_burn_time = 2.0
				target.health = 0.01
				_weapon._swing_at(Vector3.FORWARD)


## Trace une règle de mythique la première fois qu'elle se déclenche (--mythic-trace).
func mythic_fired_once(id: String) -> void:
	if not _mythic_fired.has(id):
		_mythic_fired[id] = true
		print("MYTHIC fired %s" % id)


## Changement de zone pour l'Anneau de la Source : l'élément de l'arme tourne.
func _on_zone_changed_for_source_ring(_zone: int) -> void:
	var cycle: Array[String] = ["fire", "ice", "poison", "chaos"]
	var current: String = _weapon.element
	var idx := cycle.find(current)
	if idx < 0:
		idx = 0
	var next := cycle[(idx + 1) % cycle.size()]
	_weapon.element = next
	if OS.get_cmdline_user_args().is_empty() and not _smoke_test:
		_hud.show_toast("Anneau de la Source : %s" % Elements.NAMES[next])
	if mythic_trace:
		mythic_fired_once("source_ring")


## Test multijoueur, une fois la partie lancée sur les deux fenêtres.
func _run_mp_test(net: Node) -> void:
	var host := Net.is_host
	var role := "host" if host else "client"
	_player._invulnerable_time = 9999.0
	await get_tree().create_timer(4.0).timeout
	print("MP %s enemies=%d tracked=%d remotes=%d kills=%d" % [role, get_tree().get_node_count_in_group("enemies"),
		net.enemies.size(), net.remotes.size(), kills])
	_save_screenshot("mp_%s.png" % role)
	# Gardien : réveillé par l'hôte, achevé par l'invité.
	if host:
		_zones.spawn_boss()
	await get_tree().create_timer(3.0).timeout
	if not host:
		var b = _zones.boss
		print("MP client boss=%s puppet=%s" % [is_instance_valid(b), is_instance_valid(b) and b.puppet])
		if is_instance_valid(b):
			b.take_damage(999999.0)
	await get_tree().create_timer(2.0).timeout
	print("MP %s zone_state=%d bosses=%d portal=%s" % [role, _zones.state, _zones.bosses_killed,
		get_tree().get_node_count_in_group("portal")])
	if not host:
		_zones._enter_portal()  # l'invité entre dans le portail : tout le groupe passe
	await get_tree().create_timer(3.0).timeout
	print("MP %s zone=%d" % [role, _zones.zone])
	# Relève : l'hôte tombe, l'invité vient se placer à côté de lui.
	if host:
		_player._invulnerable_time = 0.0
		_player.take_damage(999999.0)
		print("MP host downed=%s" % _player.is_dead)
	await get_tree().create_timer(1.0).timeout
	if not host:
		for i in 50:
			var r = net.remotes.get(1)
			if is_instance_valid(r):
				_player.global_position = r.global_position + Vector3(1.0, 0.0, 0.0)
				if i == 12:
					print("MP client beacon=%s bar=%s" % [r._beacon.visible, r._bar.text])
			await get_tree().create_timer(0.1).timeout
	else:
		await get_tree().create_timer(1.8).timeout
		print("MP host down_text=%s" % net._down_label.text)
		await get_tree().create_timer(3.2).timeout
	print("MP %s alive=%s" % [role, not _player.is_dead])
	_save_screenshot("mp_%s_revive.png" % role)
	# Fin de partie : tout le monde tombe.
	_player._invulnerable_time = 0.0
	_player.take_damage(999999.0)
	await get_tree().create_timer(2.0).timeout
	print("MP %s game_over=%s" % [role, net._over])
	# Le test ne garde pas son pseudo de test dans la sauvegarde.
	GameData.data["player_name"] = Net.get_meta("test_saved_name", "")
	GameData.save_data()
	# L'hôte part en dernier : si l'invité perdait l'hôte avant de finir, il reviendrait
	# au titre (et le garde-fou des tests le fermerait en échec, code 3).
	await get_tree().create_timer(3.0 if host else 1.0, true).timeout
	Net.leave()
	get_tree().quit()


## Test des cartes (voir README) : chaque carte est chargée tour à tour, avec ses
## ennemis propres, puis son gardien enchaîne toutes les attaques de son pattern.
func _run_maps_test() -> void:
	_player._invulnerable_time = 9999.0
	_player.xp_to_next = 1000000
	_spawner.max_enemies = 0
	_weapon.process_mode = Node.PROCESS_MODE_DISABLED
	GameData.map_order = range(GameData.Maps.MAPS.size())
	var terrain := preload("res://scripts/terrain.gd")
	for i in GameData.Maps.MAPS.size():
		var def: Dictionary = GameData.Maps.MAPS[i]
		for e in get_tree().get_nodes_in_group("enemies"):
			e.queue_free()
		_zones.zone = i + 1
		_zones._apply_zone()
		# Relief : le joueur posé en hauteur sur une colline doit retomber sur le sol.
		var lo := INF
		var hi := -INF
		for s in 400:
			var h: float = terrain.height(randf_range(-80, 80), randf_range(-80, 80))
			lo = minf(lo, h)
			hi = maxf(hi, h)
		var hill: Vector3 = terrain.on_ground(Vector3(34.0, 0.0, 22.0), 3.0)
		_player.global_position = hill
		_player.velocity = Vector3.ZERO
		await get_tree().create_timer(1.2).timeout
		var pp := _player.global_position
		print("MAPS terrain=%s min=%.1f max=%.1f player_y=%.2f ground_y=%.2f" % [def.id, lo, hi, pp.y, terrain.height(pp.x, pp.z)])
		_player.global_position = Vector3(0.0, _player.global_position.y, 0.0)
		await get_tree().create_timer(0.5).timeout
		# Un exemplaire de chaque ennemi de la carte, en arc devant la caméra.
		var fwd := Vector3.FORWARD.rotated(Vector3.UP, _player.camera_yaw)
		var kinds: Array = []
		for r in def.roster:
			kinds.append(r[0])
		for k in kinds.size():
			var a := (k - (kinds.size() - 1) * 0.5) * 0.45
			_spawner.spawn_at(fwd.rotated(Vector3.UP, a) * 8.0, kinds[k])
		await get_tree().create_timer(2.5).timeout
		_save_screenshot("map_%s.png" % def.id)
		var spawned := []
		for e in get_tree().get_nodes_in_group("enemies"):
			spawned.append("%s/%s" % [e.kind, e.behavior])
		print("MAPS map=%s name=%s enemies=%s fps=%d" % [def.id, def.name, ", ".join(spawned), Engine.get_frames_per_second()])
		for e in get_tree().get_nodes_in_group("enemies"):
			e.queue_free()
		# Gardien : chaque attaque du pattern, l'une après l'autre.
		_zones.state = _zones.WAITING
		_zones.spawn_boss()
		var boss: Node3D = _zones.boss
		boss.max_health = 1e9
		boss.health = 1e9
		await get_tree().create_timer(1.5).timeout
		var seen := {}
		for attack in def.boss.pattern:
			if seen.has(attack):
				continue
			seen[attack] = true
			boss._attack_timer = 99.0
			boss._state = boss.CHASE
			_spawner.max_enemies = 20 if attack == "summon" else 0
			boss._start_attack(attack)
			var peak_bolts := 0
			var peak_zones := 0
			for f in 150:
				await get_tree().physics_frame
				peak_bolts = maxi(peak_bolts, get_tree().get_node_count_in_group("hazard_bolts"))
				var zones := 0
				for n in get_tree().current_scene.get_children():
					if n.get("kind") == "zone" and n.has_method("_hits_player"):
						zones += 1
				peak_zones = maxi(peak_zones, zones)
				if f == 40:
					_save_screenshot("boss_%s_%s.png" % [def.id, attack])
			print("MAPS boss=%s attack=%s bolts=%d zones=%d enemies=%d fps=%d" % [
				def.boss.name, attack, peak_bolts, peak_zones,
				get_tree().get_node_count_in_group("enemies"), Engine.get_frames_per_second()])
		boss.queue_free()
		_zones.boss = null
		_hud.hide_boss()
		_zones.state = _zones.WAITING
		for e in get_tree().get_nodes_in_group("enemies"):
			e.queue_free()
		await get_tree().create_timer(0.3).timeout
	print("MAPS done hp=%.0f" % _player.health)
	get_tree().quit()


## Test de la visée des compétences (voir README) : un leurre tout près, une cible au
## loin. Appui bref : le météore frappe le leurre (ciblage automatique). Touche
## maintenue en visant la cible : il tombe sur elle.
func _run_aim_test() -> void:
	_player._invulnerable_time = 9999.0
	_player.xp_to_next = 1000000
	_spawner.max_enemies = 0
	_weapon.process_mode = Node.PROCESS_MODE_DISABLED
	_skills.setup("pyro", _player, _weapon, [0, 1])
	await get_tree().create_timer(0.5).timeout
	var rig := get_tree().get_first_node_in_group("camera_rig")
	rig.pitch = deg_to_rad(-15.0)
	await get_tree().physics_frame
	var aim: Vector3 = _skills._aim_point(_skills.AIM.meteor)
	var fwd := Vector3.FORWARD.rotated(Vector3.UP, _player.camera_yaw)
	var side := fwd.cross(Vector3.UP)
	for e in get_tree().get_nodes_in_group("enemies"):
		e.queue_free()
	var decoy: Node3D = _spawner.spawn_at(_player.global_position + side * 5.0)
	var target: Node3D = _spawner.spawn_at(aim)
	for e in [decoy, target]:
		e.max_health = 1e6
		e.health = 1e6
		e.move_speed = 0.0
	await get_tree().create_timer(1.0).timeout
	# Appui bref : ciblage automatique (le leurre, plus proche).
	Input.action_press("skill_1")
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_release("skill_1")
	await get_tree().create_timer(1.6).timeout
	print("AIM tap decoy_hit=%s target_hit=%s" % [decoy.health < 1e6, target.health < 1e6])
	decoy.health = 1e6
	target.health = 1e6
	_skills.cooldowns[0] = 0.0
	# Touche maintenue : le cercle suit la caméra, puis le sort part à l'endroit visé.
	Input.action_press("skill_1")
	await get_tree().create_timer(0.5).timeout
	var reticle_ok: bool = is_instance_valid(_skills._reticle) and _skills._reticle.visible
	var dist: float = _skills._reticle.global_position.distance_to(aim) if reticle_ok else -1.0
	_save_screenshot("aim_reticle.png")
	Input.action_release("skill_1")
	await get_tree().create_timer(1.6).timeout
	print("AIM hold reticle=%s reticle_to_aim=%.2f aim_dist=%.1f decoy_hit=%s target_hit=%s" % [
		reticle_ok, dist, aim.distance_to(_player.global_position), decoy.health < 1e6, target.health < 1e6])
	# Clic droit pendant la visée : annulé, la compétence reste prête.
	_skills.cooldowns[0] = 0.0
	Input.action_press("skill_1")
	await get_tree().create_timer(0.4).timeout
	Input.action_press("aim_cancel")
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_release("aim_cancel")
	Input.action_release("skill_1")
	await get_tree().create_timer(0.3).timeout
	print("AIM cancel ready=%s reticle_hidden=%s" % [_skills.cooldowns[0] <= 0.0, not _skills._reticle.visible])
	get_tree().quit()
