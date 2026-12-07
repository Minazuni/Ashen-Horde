extends Node
## Effets sonores et musiques (fichiers générés par tools/gen_audio.gd).
##
##   Sound.play("hit")          joue un effet (variation de hauteur, anti-saturation)
##   Sound.music("battle")      change de musique en fondu ("" = silence)
##
## Volumes : GameData.data.music_volume / sfx_volume (0 à 1), réglables sur l'écran titre.

const DIR := "res://assets/audio/"
## vol : volume en dB ; pitch : variation aléatoire de hauteur (± ) ;
## gap : délai minimal entre deux lectures du même son (évite la cacophonie).
const SFX := {
	"hit": {"vol": -15.0, "pitch": 0.2, "gap": 0.045},
	"swing": {"vol": -11.0, "pitch": 0.12, "gap": 0.08},
	"throw": {"vol": -12.0, "pitch": 0.15, "gap": 0.08},
	"dash": {"vol": -9.0, "pitch": 0.1, "gap": 0.1},
	"magic": {"vol": -14.0, "pitch": 0.15, "gap": 0.07},
	"bolt": {"vol": -13.0, "pitch": 0.12, "gap": 0.06},
	"death": {"vol": -13.0, "pitch": 0.2, "gap": 0.06},
	"gem": {"vol": -19.0, "pitch": 0.25, "gap": 0.035},
	"level_up": {"vol": -6.0, "pitch": 0.0, "gap": 0.3},
	"click": {"vol": -12.0, "pitch": 0.05, "gap": 0.04},
	"hurt": {"vol": -7.0, "pitch": 0.1, "gap": 0.25},
	"explosion": {"vol": -9.0, "pitch": 0.15, "gap": 0.09},
	"skill": {"vol": -8.0, "pitch": 0.08, "gap": 0.1},
	"equip": {"vol": -7.0, "pitch": 0.0, "gap": 0.2},
	"pickup": {"vol": -8.0, "pitch": 0.05, "gap": 0.1},
	"reroll": {"vol": -8.0, "pitch": 0.05, "gap": 0.15},
	"roar": {"vol": -3.0, "pitch": 0.05, "gap": 1.0},
	"portal": {"vol": -6.0, "pitch": 0.0, "gap": 0.5},
	"revive": {"vol": -5.0, "pitch": 0.0, "gap": 1.0},
	"boss_down": {"vol": -3.0, "pitch": 0.0, "gap": 1.0},
}
const MUSIC_DB := -8.0
const VOICES := 20

var _streams := {}
var _players: Array[AudioStreamPlayer] = []
var _next := 0
var _last := {}
var _music_players: Array[AudioStreamPlayer] = []
var _music_index := 0
var _track := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_bus("Music")
	_ensure_bus("SFX")
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_players.append(p)
	for i in 2:
		var m := AudioStreamPlayer.new()
		m.bus = "Music"
		m.volume_db = -80.0
		add_child(m)
		_music_players.append(m)
	apply_volumes()


func _ensure_bus(bus: String) -> void:
	if AudioServer.get_bus_index(bus) == -1:
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, bus)
		AudioServer.set_bus_send(i, "Master")


## Applique les volumes de la sauvegarde aux bus Music et SFX.
func apply_volumes() -> void:
	for pair in [["Music", "music_volume", 0.7], ["SFX", "sfx_volume", 0.8]]:
		var v := clampf(float(GameData.data.get(pair[1], pair[2])), 0.0, 1.0)
		var i := AudioServer.get_bus_index(pair[0])
		AudioServer.set_bus_mute(i, v <= 0.001)
		AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v, 0.001)))


func _stream(name: String) -> AudioStream:
	if not _streams.has(name):
		var path := DIR + name + ".wav"
		_streams[name] = load(path) if ResourceLoader.exists(path) else null
	return _streams[name]


## Joue l'effet `name`. `db` s'ajoute à son volume, `pitch` multiplie sa hauteur.
func play(name: String, db := 0.0, pitch := 1.0) -> void:
	var cfg: Dictionary = SFX.get(name, {"vol": -10.0, "pitch": 0.0, "gap": 0.05})
	var now := Time.get_ticks_msec() / 1000.0
	if now - float(_last.get(name, -10.0)) < cfg.gap:
		return
	var stream := _stream(name)
	if stream == null:
		return
	_last[name] = now
	# Une voix libre, sinon on reprend la plus ancienne.
	var p: AudioStreamPlayer = null
	for k in VOICES:
		var cand := _players[(_next + k) % VOICES]
		if not cand.playing:
			p = cand
			break
	if p == null:
		p = _players[_next]
	_next = (_next + 1) % VOICES
	p.stream = stream
	p.volume_db = cfg.vol + db
	var spread: float = cfg.pitch
	p.pitch_scale = pitch * (1.0 + randf_range(-spread, spread))
	p.play()


## Change de musique avec un fondu enchaîné : "menu", "battle", "boss" ou "" (silence).
func music(track: String, fade := 1.5) -> void:
	if track == _track:
		return
	_track = track
	var old := _music_players[_music_index]
	if old.playing:
		var out := _tween_for(old)
		out.tween_property(old, "volume_db", -80.0, fade)
		out.tween_callback(old.stop)
	if track == "":
		return
	_music_index = 1 - _music_index
	var p := _music_players[_music_index]
	var stream := _looped("music_" + track)
	if stream == null:
		return
	p.stream = stream
	p.volume_db = -40.0
	p.play()
	_tween_for(p).tween_property(p, "volume_db", MUSIC_DB, fade)


## Un seul fondu à la fois par lecteur (un changement rapide annule le précédent).
func _tween_for(p: AudioStreamPlayer) -> Tween:
	var old: Tween = p.get_meta("tween") if p.has_meta("tween") else null
	if old and old.is_valid():
		old.kill()
	var t := create_tween()
	p.set_meta("tween", t)
	return t


## Baisse (ou rétablit) la musique, par exemple à l'écran de défaite.
func duck(on: bool) -> void:
	var p := _music_players[_music_index]
	if p.playing:
		_tween_for(p).tween_property(p, "volume_db", MUSIC_DB - (14.0 if on else 0.0), 0.8)


func _looped(name: String) -> AudioStream:
	var key := "loop_" + name
	if not _streams.has(key):
		var s := _stream(name)
		if s is AudioStreamWAV:
			s = s.duplicate()
			s.loop_mode = AudioStreamWAV.LOOP_FORWARD
			s.loop_begin = 0
			s.loop_end = int(s.get_length() * s.mix_rate)
		_streams[key] = s
	return _streams[key]
