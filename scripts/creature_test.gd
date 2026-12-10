extends Node
## Test des créatures de chaque carte : `-- --creatures` (scène main.tscn).
## Pour chaque carte (ou seulement --map=<id>) : quelques exemplaires de chaque
## créature de son roster foncent vers le joueur (capture « en marche »), une
## attaque (capture), puis la moitié meurt (capture de la chute). Lignes `CREATURES`.

const Creatures := preload("res://scripts/creatures.gd")

var main: Node


func _ready() -> void:
	_run()


func _run() -> void:
	var player: Node = main.get_node("Player")
	var spawner: Node = main.get_node("EnemySpawner")
	var zones: Node = main.get_node("ZoneManager")
	var weapon: Node = main.get_node("Player/AutoWeapon")
	player._invulnerable_time = 1e9
	player.xp_to_next = 100000000
	spawner.max_enemies = 0
	weapon.process_mode = Node.PROCESS_MODE_DISABLED
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--map="):
			only = a.substr(6)
	GameData.map_order = range(GameData.Maps.MAPS.size())
	var failures := 0
	for i in GameData.Maps.MAPS.size():
		var def: Dictionary = GameData.Maps.MAPS[i]
		if only != "" and def.id != only:
			continue
		for e in get_tree().get_nodes_in_group("enemies"):
			e.queue_free()
		zones.zone = i + 1
		zones._apply_zone()
		player.global_position = Vector3(0.0, player.global_position.y, 0.0)
		await get_tree().create_timer(0.4).timeout
		var kinds: Array = []
		for r in def.roster:
			if spawner.KINDS.get(r[0], {}).has("c"):
				kinds.append(r[0])
		var fwd := Vector3.FORWARD.rotated(Vector3.UP, player.camera_yaw)
		var made: Array = []
		for k in kinds.size():
			var a := (k - (kinds.size() - 1) * 0.5) * 0.5
			for n in 2:
				var e: Node3D = spawner.spawn_at(fwd.rotated(Vector3.UP, a + n * 0.12) * (6.0 + n * 2.5), kinds[k])
				e.max_health = 1e6
				e.health = 1e6
				made.append(e)
		await get_tree().create_timer(1.3).timeout
		main._save_screenshot("creatures_%s_walk.png" % def.id)
		var gpu := 0
		for e in made:
			if is_instance_valid(e) and e._vat:
				gpu += 1
			var cid: String = e.creature
			if not Creatures.has(cid):
				failures += 1
				print("CREATURES ERREUR modèle absent : %s" % cid)
		for e in made:
			if is_instance_valid(e):
				e.act("Taunt", 0.6)
		await get_tree().create_timer(0.22).timeout
		main._save_screenshot("creatures_%s_attack.png" % def.id)
		for j in made.size():
			if j % 2 == 0 and is_instance_valid(made[j]):
				made[j].take_damage(2e6)
		await get_tree().create_timer(0.45).timeout
		main._save_screenshot("creatures_%s_death.png" % def.id)
		print("CREATURES map=%s kinds=%s spawned=%d gpu=%d fps=%d" % [def.id, ", ".join(kinds), made.size(), gpu,
			Engine.get_frames_per_second()])
		await get_tree().create_timer(0.8).timeout
	print("CREATURES fin erreurs=%d" % failures)
	get_tree().quit()
