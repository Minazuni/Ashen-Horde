extends Node
## Banc d'essai « fin de partie » : reproduit une partie avancée (toutes les
## améliorations au maximum, rythme d'apparition au plus haut, horde au plafond)
## et affiche les performances toutes les 2 s, puis la moyenne.
##
##   -- --horde=500 : N ennemis en vie, le héros ne frappe pas (coût de l'IA).
##   -- --late [--class=pyro] [--quality=3] [--bench-time=20] [--prof]
##   --prof : profil détaillé par système (voir autoload/prof.gd), exporté à la fin.
##   Multijoueur (voir title.gd) : -- --mp-bench=4 (hôte, attend 3 invités)
##                                 -- --mp-bench-join (invité, souvent avec --headless)
##
## Lignes `BENCH …` : FPS, temps de calcul par image, ennemis, projectiles, appels de
## dessin, nœuds, et en multijoueur le débit réseau envoyé / reçu (Ko/s).

const Upgrades := preload("res://scripts/upgrades.gd")

var main: Node


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run()


static func arg_value(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name):
			return a.substr(name.length() + 3)
	return fallback


func _run() -> void:
	var player: Node = main.get_node("Player")
	var spawner: Node = main.get_node("EnemySpawner")
	var hud: Node = main.get_node("HUD")
	player._invulnerable_time = 1e9
	player.xp_to_next = 100000000
	player.level = 75
	var horde := int(arg_value("horde", "0"))
	if horde > 0:
		# Banc de la horde : N ennemis en vie autour d'un héros qui ne frappe pas.
		main.get_node("Player/AutoWeapon").process_mode = Node.PROCESS_MODE_DISABLED
		spawner.max_enemies = horde
		spawner.rate_scale = 20.0
	else:
		_late_build()
	spawner.elapsed = 1200.0
	main.elapsed = float(arg_value("run-time", "1800"))
	var duration := float(arg_value("bench-time", "20"))
	var headless := DisplayServer.get_name() == "headless"
	var role := "solo"
	if Net.active:
		role = "host" if Net.is_host else "client"
	# Les menus éventuels (niveau) ne doivent pas figer le banc d'essai.
	var samples := []
	var t := 0.0
	var last_sent := 0.0
	var last_recv := 0.0
	while t < duration:
		await get_tree().create_timer(2.0).timeout
		t += 2.0
		if hud.is_choosing:
			hud._choose(0)
		if t == 6.0 and not headless:
			var path := ProjectSettings.globalize_path("user://bench_%s_%s.png" % [role, GameData.selected_class])
			get_viewport().get_texture().get_image().save_png(path)
		var sent := 0.0
		var recv := 0.0
		var peer = multiplayer.multiplayer_peer
		if peer is ENetMultiplayerPeer and peer.host:
			sent = peer.host.pop_statistic(ENetConnection.HOST_TOTAL_SENT_DATA) / 1024.0 / 2.0
			recv = peer.host.pop_statistic(ENetConnection.HOST_TOTAL_RECEIVED_DATA) / 1024.0 / 2.0
		var s := {
			"fps": Engine.get_frames_per_second(),
			"proc": Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
			"phys": Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
			"enemies": get_tree().get_node_count_in_group("enemies"),
			"proj": get_tree().get_node_count_in_group("projectiles") + _system_projectiles(),
			"draws": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			"nodes": Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
			"sent": sent, "recv": recv,
		}
		print("BENCH %s t=%ds fps=%d proc_ms=%.1f phys_ms=%.1f enemies=%d proj=%d draws=%d nodes=%d net_out=%.0fKo/s net_in=%.0fKo/s" % [
			role, t, s.fps, s.proc, s.phys, s.enemies, s.proj, s.draws, s.nodes, s.sent, s.recv])
		if spawner.get("pressure") != null:
			print(spawner.pressure.debug_line())
		if t > 4.0:
			samples.append(s)
	var avg := {}
	for k in ["fps", "proc", "phys", "enemies", "proj", "draws", "sent", "recv"]:
		var total := 0.0
		for s in samples:
			total += s[k]
		avg[k] = total / maxf(samples.size(), 1)
	print("BENCH %s MOYENNE class=%s quality=%s players=%d fps=%.0f proc_ms=%.1f phys_ms=%.1f enemies=%.0f proj=%.0f draws=%.0f net_out=%.0fKo/s net_in=%.0fKo/s%s" % [
		role, GameData.selected_class, GameData.GRAPHICS_LEVELS[GameData.graphics_quality()], Net.player_count(),
		avg.fps, avg.proc, avg.phys, avg.enemies, avg.proj, avg.draws, avg.sent, avg.recv,
		" (headless)" if headless else ""])
	if spawner.get("pressure") != null:
		print(spawner.pressure.debug_line())
	if Prof.recording:
		Prof.stop_recording()
	if Net.active:
		# Laisse aux autres le temps de finir leur mesure.
		await get_tree().create_timer(3.0, true).timeout
		Net.leave()
	get_tree().quit()


func _system_projectiles() -> int:
	var sys := get_tree().get_first_node_in_group("projectile_system")
	return sys.active_count() if sys else 0


## Toutes les améliorations au rang maximum (rareté Or) et toutes les bénédictions de
## diamant : à peu près ce qu'on a vers le niveau 75.
func _late_build() -> void:
	for u in Upgrades.LIST:
		for i in u.max:
			main._apply_upgrade(Upgrades.make_by_id(u.id, "gold"))
	for d in Upgrades.DIAMONDS:
		main._apply_upgrade(Upgrades.make_by_id(d.id))
