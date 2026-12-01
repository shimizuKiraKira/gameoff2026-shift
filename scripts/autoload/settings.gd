extends Node
## Settings（Autoload）
##
## 玩家偏好：语言、音乐音量、音效音量。
## 与 GameGlobal 的存档分开存在 user://sweet_dream_settings.json ——
## 换存档、重开一周目、读旧档都不会把设置冲掉。
##
## 音量走音频总线（Music / Ambient / SFX），关卡里写好的 dB 仍然保留，
## 这里只是在总线上再乘一个玩家可调的系数。

signal changed

const PATH := "user://sweet_dream_settings.json"
const DEFAULT_LANGUAGE := "en"
const DEFAULT_MUSIC := 0.8
const DEFAULT_SFX := 0.85

var language: String = DEFAULT_LANGUAGE
var music: float = DEFAULT_MUSIC
var sfx: float = DEFAULT_SFX


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	load_settings()
	_apply_all()


# ---------------------------------------------------------------- 对外

func set_language(code: String) -> void:
	if code.is_empty() or code == language:
		return
	language = code
	Loc.set_language(code)
	save_now()
	changed.emit()


func set_music(v: float) -> void:
	var next := clampf(v, 0.0, 1.0)
	if is_equal_approx(next, music):
		return
	music = next
	_apply_audio()
	changed.emit()


func set_sfx(v: float) -> void:
	var next := clampf(v, 0.0, 1.0)
	if is_equal_approx(next, sfx):
		return
	sfx = next
	_apply_audio()
	changed.emit()


## 拖动滑杆时只改内存与总线；松手或关面板时再落盘
func save_now() -> void:
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f == null:
		push_warning("[Settings] 写不进去：" + PATH)
		return
	f.store_string(JSON.stringify({
		"version": 1,
		"language": language,
		"music": music,
		"sfx": sfx,
	}, "\t"))
	f.close()


func load_settings() -> void:
	language = DEFAULT_LANGUAGE
	music = DEFAULT_MUSIC
	sfx = DEFAULT_SFX

	if not FileAccess.file_exists(PATH):
		return
	var f := FileAccess.open(PATH, FileAccess.READ)
	if f == null:
		return
	var raw := f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(raw)
	if not parsed is Dictionary:
		return
	var d: Dictionary = parsed
	language = String(d.get("language", DEFAULT_LANGUAGE))
	music = clampf(float(d.get("music", DEFAULT_MUSIC)), 0.0, 1.0)
	sfx = clampf(float(d.get("sfx", DEFAULT_SFX)), 0.0, 1.0)


# ---------------------------------------------------------------- 应用

func _apply_all() -> void:
	Loc.set_language(language)
	_apply_audio()


func _apply_audio() -> void:
	AudioDirector.apply_volume_settings(music, sfx)
