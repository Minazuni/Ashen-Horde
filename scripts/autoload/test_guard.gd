extends Node
## Garde-fou des tests scriptés : un test (--smoke-test, --mp-host, --late…) doit
## toujours finir par fermer le jeu, même s'il plante ou attend quelque chose qui
## n'arrive jamais. Inactif en partie normale (aucune option de test).
##
## - Délai maximal : --test-timeout=<secondes> (sinon DEFAULT_TIMEOUT). Passé ce
##   délai, le jeu quitte avec le code 124. Un fil séparé surveille l'horloge : si
##   la boucle principale est bloquée et ne quitte pas dans les KILL_GRACE_MS
##   suivantes, il termine le processus.
## - Erreur de script (dont un assert raté) : le jeu quitte avec le code 1, une
##   seconde plus tard. --keep-on-error désactive cet arrêt.
## - Test multijoueur : si la connexion est perdue, le jeu quitte avec le code 3
##   (sinon il reviendrait au titre et attendrait pour toujours).
##
## Codes de sortie : 0 test terminé, 1 erreur de script, 3 connexion perdue,
## 124 délai dépassé. Les lignes de ce script commencent par TESTGUARD.

const TEST_FLAGS := ["--smoke-test", "--mp-host", "--mp-join", "--weapons", "--skills", "--maps",
	"--aim", "--jump-test", "--xp-pace", "--creatures", "--hud-test", "--stress", "--late",
	"--mp-bench-join", "--tavern-test"]
const DEFAULT_TIMEOUT := 300.0
const KILL_GRACE_MS := 10000
const EXIT_SCRIPT_ERROR := 1
const EXIT_NET_LOST := 3
const EXIT_TIMEOUT := 124

var active := false
var _deadline_ms := 0
var _quitting := false
var _mutex := Mutex.new()
var _stop_thread := false
var _thread: Thread
var _logger: ErrorWatch


## Récupère les erreurs de script depuis n'importe quel fil (voir OS.add_logger).
class ErrorWatch extends Logger:
	var guard: Node
	var mutex: Mutex
	var first_error := ""

	func _log_error(function: String, file: String, line: int, code: String, rationale: String,
			_editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type != ERROR_TYPE_SCRIPT:
			return
		mutex.lock()
		var first := first_error == ""
		if first:
			first_error = "%s (%s:%d, %s)" % [rationale if rationale != "" else code, file, line, function]
		mutex.unlock()
		if first:
			guard.call_deferred("_on_script_error")

	func _log_message(_message: String, _error: bool) -> void:
		pass


static func is_test_run() -> bool:
	for a in OS.get_cmdline_user_args():
		if a in TEST_FLAGS or a.begins_with("--mp-bench=") or a.begins_with("--test-timeout="):
			return true
	return false


func _ready() -> void:
	if not is_test_run():
		set_process(false)
		return
	active = true
	process_mode = Node.PROCESS_MODE_ALWAYS
	var timeout := DEFAULT_TIMEOUT
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--test-timeout="):
			timeout = maxf(1.0, float(a.substr("--test-timeout=".length())))
	_deadline_ms = Time.get_ticks_msec() + int(timeout * 1000.0)
	print("TESTGUARD actif : délai %d s, pid %d" % [int(timeout), OS.get_process_id()])
	if not "--keep-on-error" in OS.get_cmdline_user_args():
		_logger = ErrorWatch.new()
		_logger.guard = self
		_logger.mutex = _mutex
		OS.add_logger(_logger)
	# Net est chargé après ce script (premier de la liste, pour voir toutes les erreurs).
	(func() -> void: Net.disconnected.connect(_on_net_lost)).call_deferred()
	_thread = Thread.new()
	_thread.start(_watch)
	_self_test()


## Vérifie le garde-fou lui-même : --test-selftest=erreur (erreur de script),
## =attente (le test n'appelle jamais quit), =gel (boucle principale bloquée).
func _self_test() -> void:
	var mode := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--test-selftest="):
			mode = a.substr("--test-selftest=".length())
	if mode == "":
		return
	await get_tree().create_timer(2.0, true, false, true).timeout
	print("TESTGUARD selftest=%s" % mode)
	if mode == "erreur":
		var empty := {}
		print(empty["absent"])
	elif mode == "gel":
		while true:
			OS.delay_msec(100)


func _exit_tree() -> void:
	if _logger:
		OS.remove_logger(_logger)
		_logger = null
	if _thread and _thread.is_started():
		_mutex.lock()
		_stop_thread = true
		_mutex.unlock()
		_thread.wait_to_finish()


## Arrêt propre demandé par le garde-fou. Le fil de surveillance tue le processus si
## ce n'est pas fait dans les KILL_GRACE_MS.
func fail(code: int, reason: String) -> void:
	if _quitting:
		return
	_quitting = true
	printerr("TESTGUARD ECHEC code=%d : %s" % [code, reason])
	_mutex.lock()
	_deadline_ms = mini(_deadline_ms, Time.get_ticks_msec())
	_mutex.unlock()
	get_tree().paused = false
	get_tree().quit(code)


func _on_script_error() -> void:
	if _quitting:
		return
	_mutex.lock()
	var reason := _logger.first_error if _logger else "?"
	_mutex.unlock()
	# Une seconde de grâce pour que les dernières lignes du test s'impriment.
	await get_tree().create_timer(1.0, true, false, true).timeout
	fail(EXIT_SCRIPT_ERROR, "erreur de script : " + reason)


func _on_net_lost(reason: String) -> void:
	fail(EXIT_NET_LOST, "connexion perdue : " + reason)


func _on_timeout() -> void:
	fail(EXIT_TIMEOUT, "délai dépassé, le test n'a pas fini à temps")


## Fil de surveillance : ne dépend pas de la boucle principale.
func _watch() -> void:
	var asked := false
	while true:
		OS.delay_msec(200)
		_mutex.lock()
		var stop := _stop_thread
		var deadline := _deadline_ms
		_mutex.unlock()
		if stop:
			return
		var now := Time.get_ticks_msec()
		if not asked and now >= deadline:
			asked = true
			call_deferred("_on_timeout")
		elif now >= deadline + KILL_GRACE_MS:
			printerr("TESTGUARD ECHEC code=%d : le jeu ne répond plus, processus terminé" % EXIT_TIMEOUT)
			OS.kill(OS.get_process_id())
			return
