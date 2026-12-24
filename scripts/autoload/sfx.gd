extends Node
## 占位音效：assets/audio/*.wav（由 tools/gen_placeholder_sfx.py 生成）。
## 找不到文件时静默跳过，保证没有音频资源时游戏逻辑照常运行。

const AUDIO_DIR := "res://assets/audio"
const POOL_SIZE := 10

var _players: Array[AudioStreamPlayer] = []
var _cache: Dictionary = {}
var _next := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in POOL_SIZE:
		var player := AudioStreamPlayer.new()
		player.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(player)
		_players.append(player)


func has_sound(sound_name: String) -> bool:
	return _get_stream(sound_name) != null


func play(sound_name: String, volume_db: float = -8.0, pitch: float = 1.0) -> void:
	var stream := _get_stream(sound_name)
	if stream == null:
		return
	var player := _players[_next]
	_next = (_next + 1) % _players.size()
	player.stream = stream
	player.volume_db = volume_db
	player.pitch_scale = pitch
	player.play()


func _get_stream(sound_name: String) -> AudioStream:
	if _cache.has(sound_name):
		return _cache[sound_name]
	var path := "%s/%s.wav" % [AUDIO_DIR, sound_name]
	var stream: AudioStream = null
	if ResourceLoader.exists(path):
		stream = load(path) as AudioStream
	_cache[sound_name] = stream
	return stream


func _exit_tree() -> void:
	# 退出时主动停掉还在播放的音效，避免退出时报告资源泄漏
	for player in _players:
		player.stop()
		player.stream = null
	_cache.clear()
