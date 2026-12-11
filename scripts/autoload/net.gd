extends Node
## Multijoueur coopératif (2 à 6 joueurs) en ENet : un joueur héberge, les autres
## le rejoignent avec son adresse IP.
##
## Répartition des rôles :
## - l'hôte fait vivre le monde : apparition et IA des ennemis, gardiens, zones ;
## - chaque joueur garde la main sur son personnage, son XP, ses âmes, ses objets
##   ramassés et ses améliorations (butin propre à chacun) ;
## - les coups portés par un invité sont envoyés à l'hôte, qui les applique.
##
## Toutes les RPC passent par ce nœud (/root/Net, même chemin sur chaque machine),
## puis sont confiées à `game` (net_game.gd) pendant une partie.

signal lobby_changed
signal status_changed(text: String)
## Connexion perdue ou refusée (raison lisible).
signal disconnected(reason: String)

## Version du protocole réseau. À incrémenter dès qu'une RPC, le format d'un snapshot ou
## une table de contenu partagée (classes, améliorations, ennemis, cartes, événements…)
## change : l'hôte refuse les joueurs d'une autre version.
const NET_VERSION := 6
const DEFAULT_PORT := 24680
const MAX_PLAYERS := 6
const GAME_SCENE := "res://scenes/main.tscn"
const TITLE_SCENE := "res://scenes/title.tscn"

var active := false
var is_host := false
## Joueurs du salon : id réseau -> {name, class}.
var players := {}
var in_game := false
## Logique réseau de la partie en cours (net_game.gd), ou null.
var game: Node
## Adresse publique trouvée par UPnP, et état de l'ouverture automatique du port.
var public_ip := ""
var upnp_status := ""
## Vrai tant que la box n'a pas répondu (adresse Internet encore inconnue).
var upnp_pending := false
var port := DEFAULT_PORT
## Dernier message d'erreur à afficher sur l'écran titre (connexion perdue…).
var last_error := ""

var _upnp: UPNP
var _upnp_thread: Thread


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_lost)


func is_client() -> bool:
	return active and not is_host


func my_id() -> int:
	return multiplayer.get_unique_id() if active else 1


func player_count() -> int:
	return players.size() if active else 1


func player_name() -> String:
	var n := str(GameData.data.get("player_name", "")).strip_edges()
	return n if n != "" else "Joueur"


func display_name(id: int) -> String:
	return players.get(id, {}).get("name", "Joueur %d" % id)


## Corruption du groupe : la plus haute des joueurs, plafonnée à 2.
func group_corruption() -> int:
	var max_corr := 0
	for id in players:
		max_corr = maxi(max_corr, int(players[id].get("corruption", 0)))
	return clampi(max_corr, 0, 2)


# ---------- salon ----------

func host(p := DEFAULT_PORT) -> Error:
	leave()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(p, MAX_PLAYERS - 1)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	port = p
	active = true
	is_host = true
	in_game = false
	players = {1: _my_info()}
	public_ip = ""
	upnp_status = "Ouverture automatique du port (UPnP)…"
	upnp_pending = true
	_upnp_thread = Thread.new()
	_upnp_thread.start(_upnp_open.bind(p))
	lobby_changed.emit()
	return OK


func join(address: String, p := DEFAULT_PORT) -> Error:
	leave()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(address.strip_edges(), p)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	port = p
	active = true
	is_host = false
	in_game = false
	players = {}
	status_changed.emit("Connexion à %s:%d…" % [address, p])
	return OK


## Quitte le salon ou la partie (ferme le port ouvert par UPnP).
func leave() -> void:
	if _upnp_thread and _upnp_thread.is_started():
		_upnp_thread.wait_to_finish()
	_upnp_thread = null
	upnp_pending = false
	if _upnp and is_host:
		var u := _upnp
		var p := port
		# Fermeture du port en arrière-plan : la passerelle peut mettre un moment à répondre.
		var t := Thread.new()
		t.start(func() -> void: u.delete_port_mapping(p, "UDP"))
		_cleanup_threads.append(t)
	_upnp = null
	if multiplayer.multiplayer_peer and not multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	active = false
	is_host = false
	in_game = false
	players = {}
	game = null
	lobby_changed.emit()


var _cleanup_threads: Array[Thread] = []


func _exit_tree() -> void:
	leave()
	for t in _cleanup_threads:
		t.wait_to_finish()


## Change la classe annoncée aux autres joueurs.
func set_class(class_id: String) -> void:
	GameData.selected_class = class_id
	if not active:
		return
	if is_host:
		players[1] = _my_info()
		_sync_lobby.rpc(players)
		lobby_changed.emit()
	else:
		_register.rpc_id(1, _my_info())


## Hôte : lance la partie pour tout le salon.
func start_game() -> void:
	if not is_host:
		return
	# Ordre des cartes tiré par l'hôte, le même pour tout le groupe.
	GameData.reset_run_maps()
	GameData.run_map(1)
	# Braises choisies par l'hôte, corruption du groupe (la plus haute).
	var braises: Array = []
	for id in GameData.data.get("braises", []):
		if not GameData.Braises.get_braise(id).is_empty():
			braises.append(id)
	var corruption := group_corruption()
	_begin.rpc(GameData.map_order, braises, corruption)
	_begin(GameData.map_order, braises, corruption)


func _my_info() -> Dictionary:
	var skin_data: Dictionary = GameData.data.get("skin", {})
	return {"name": player_name(), "class": GameData.selected_class,
		"corruption": GameData.corruption_level(),
		"skin": int(skin_data.get(GameData.selected_class, -1)),
		"title": GameData.class_title(GameData.selected_class).left(16),
		"version": NET_VERSION, "game": GameData.GAME_VERSION}


func _on_peer_connected(_id: int) -> void:
	pass


func _on_peer_disconnected(id: int) -> void:
	var who := display_name(id)
	players.erase(id)
	if is_host:
		_sync_lobby.rpc(players)
	lobby_changed.emit()
	if game:
		game.on_peer_left(id, who)


func _on_connected() -> void:
	_register.rpc_id(1, _my_info())


func _on_connection_failed() -> void:
	_fail("Impossible de joindre l'hôte. Vérifie l'adresse, le port et le pare-feu.")


func _on_server_lost() -> void:
	_fail("L'hôte a quitté la partie.")


func _fail(reason: String) -> void:
	var was_in_game := in_game
	leave()
	last_error = reason
	disconnected.emit(reason)
	if was_in_game:
		get_tree().paused = false
		get_tree().change_scene_to_file(TITLE_SCENE)


@rpc("any_peer", "call_remote", "reliable")
func _register(info: Dictionary) -> void:
	if not is_host:
		return
	var id := multiplayer.get_remote_sender_id()
	# Absente (0) = ancienne version du jeu, refusée aussi.
	if int(info.get("version", 0)) != NET_VERSION:
		var theirs := "la %s" % info.game if info.has("game") else "une plus ancienne"
		_refused.rpc_id(id, "Versions différentes : l'hôte a la version %s, toi %s. Mettez le jeu à jour tous les deux."
			% [GameData.GAME_VERSION, theirs])
		return
	if in_game and not players.has(id):
		_refused.rpc_id(id, "La partie a déjà commencé.")
		return
	if not players.has(id) and players.size() >= MAX_PLAYERS:
		_refused.rpc_id(id, "Le salon est plein (%d joueurs)." % MAX_PLAYERS)
		return
	players[id] = {"name": str(info.get("name", "Joueur")).left(16), "class": str(info.get("class", "knight")),
		"corruption": clampi(int(info.get("corruption", 0)), 0, 2),
		"skin": clampi(int(info.get("skin", -1)), -1, 1),
		"title": str(info.get("title", "")).left(16)}
	_sync_lobby.rpc(players)
	lobby_changed.emit()


@rpc("authority", "call_remote", "reliable")
func _refused(reason: String) -> void:
	_fail(reason)


@rpc("authority", "call_remote", "reliable")
func _sync_lobby(list: Dictionary) -> void:
	players = list
	lobby_changed.emit()


@rpc("authority", "call_remote", "reliable")
func _begin(order: Array, braises: Array = [], corruption := 0) -> void:
	GameData.map_order = order.duplicate()
	GameData.run_braises = braises.duplicate()
	GameData.run_corruption = clampi(int(corruption), 0, 2)
	if game and game.main:
		game.main._end_run()  # relance : la partie finie compte dans les records
	in_game = true
	game = null
	get_tree().paused = false
	get_tree().change_scene_to_file(GAME_SCENE)


# ---------- UPnP ----------

func _upnp_open(p: int) -> void:
	var u := UPNP.new()
	var text := ""
	var ip := ""
	var err := u.discover(2000, 2, "InternetGatewayDevice")
	if err == UPNP.UPNP_RESULT_SUCCESS and u.get_gateway() and u.get_gateway().is_valid_gateway():
		if u.add_port_mapping(p, p, "Ashen Horde", "UDP") == UPNP.UPNP_RESULT_SUCCESS:
			ip = u.query_external_address()
			text = "Port %d ouvert automatiquement (UPnP)." % p
		else:
			text = "La box a refusé d'ouvrir le port %d (UPnP)." % p
	else:
		text = "Ouverture automatique impossible (UPnP absent ou désactivé sur la box)."
	_upnp_done.call_deferred(u, ip, text)


func _upnp_done(u: UPNP, ip: String, text: String) -> void:
	if not is_host:
		return
	upnp_pending = false
	_upnp = u if ip != "" else null
	public_ip = ip
	upnp_status = text
	lobby_changed.emit()


## Adresses IPv4 de cette machine (réseau local, Radmin VPN, Tailscale, ZeroTier…).
static func local_addresses() -> Array:
	var out := []
	for a in IP.get_local_addresses():
		if a.count(".") == 3 and not a.begins_with("127.") and not a.begins_with("169.254."):
			out.append(a)
	out.sort()
	return out


# ---------- partie : relais vers net_game.gd ----------
# Canaux : 0 fiable (événements), 1 état des joueurs, 2 état des ennemis.

@rpc("any_peer", "call_remote", "unreliable_ordered", 1)
func player_state(data: Array) -> void:
	if game:
		game.on_player_state(multiplayer.get_remote_sender_id(), data)


@rpc("any_peer", "call_remote", "unreliable", 1)
func fx(kind: String, args: Array) -> void:
	if game:
		game.on_fx(multiplayer.get_remote_sender_id(), kind, args)


@rpc("any_peer", "call_remote", "reliable")
func damage(ids: PackedInt32Array, amounts: PackedFloat32Array, pushes: PackedVector3Array,
		elems: PackedByteArray) -> void:
	if game and is_host:
		game.on_damage(ids, amounts, pushes, elems)


@rpc("authority", "call_remote", "reliable")
func enemies_spawned(list: Array) -> void:
	if game:
		game.on_enemies_spawned(list)


@rpc("authority", "call_remote", "reliable")
func enemies_died(ids: PackedInt32Array) -> void:
	if game:
		game.on_enemies_died(ids)


@rpc("authority", "call_remote", "unreliable_ordered", 2)
func snapshot(ids: PackedInt32Array, data: PackedByteArray, world: Array) -> void:
	if game:
		game.on_snapshot(ids, data, world)


@rpc("authority", "call_remote", "reliable")
func event(kind: String, args: Array) -> void:
	if game:
		game.on_event(kind, args)


@rpc("any_peer", "call_remote", "reliable")
func request(kind: String, args: Array) -> void:
	if game:
		game.on_request(multiplayer.get_remote_sender_id(), kind, args)
