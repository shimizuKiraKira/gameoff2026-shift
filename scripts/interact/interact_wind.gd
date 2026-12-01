class_name InteractWind
extends BaseInteract
## 交互预制体 · 上发条
##
## 点一下钥匙，发条就自己一路收到头：整整一圈，约四秒。转角走一条首尾都停得住的
## S 曲线（Vfx.smooth01），所以起手轻、收满时稳稳沉住，中间没有一格一格的台阶。
## 八音盒的调子读的是同一个进度 —— 钥匙转到哪儿，音高就在哪儿，一路连续地往下沉，
## 而不是「点一下掉一格」；上满之后旋律还会继续慢下去（策划书 2:20–3:10）。
##
## 它不认识「监护仪」是什么，也不认识这一关；它只是按数据里的音效与线索调音量。

@export_group("Winding")
## 上满一次要转几圈（1 = 整整一圈）
@export var wind_turns: float = 1.0
## 转满这一圈用多久
@export var wind_time: float = 4.0
## 可点的半径（钥匙那一小块）
@export var hit_radius: float = 92.0

@export_group("Sound")
## 这一圈转满，旋律一共降多少音高（1.0 → 1.0 - pitch_drop）
@export var pitch_drop: float = 0.22
## 上满之后旋律继续慢下去的目标音高与耗时
@export var final_pitch: float = 0.74
@export var final_slow_time: float = 16.0
## 上满时现实层推到多少 dB、音高降到多少
@export var monitor_peak_db: float = -23.0
@export var monitor_pitch_final: float = 0.82
## 上满时把环境声收到多少
@export var ambience_db: float = -52.0

var _box: Sprite2D = null
var _key: Sprite2D = null
var _glow: Sprite2D = null
## 发条上了多少（0..1）。钥匙的转角与旋律的音高都读它 —— 同一条曲线，天然同步
var _wind: float = 0.0
## 正在连续收弦：这四秒里不再吃点击
var _winding: bool = false
var _music_on: bool = false
var _resolving: bool = false


func _on_ready() -> void:
	_box = get_node_or_null("Box") as Sprite2D
	if _box != null:
		_box.texture = Stage3Assets.tex(Stage3Assets.MUSICBOX)
	_key = get_node_or_null("Key") as Sprite2D
	if _key != null:
		_key.texture = Stage3Assets.tex(Stage3Assets.WIND_KEY)
	_glow = get_node_or_null("Glow") as Sprite2D
	if _glow != null:
		_glow.modulate.a = 0.0


func _on_unlock() -> void:
	_glow_visibility()


func _on_process(delta: float) -> void:
	if _winding:
		_advance_wind(delta)
	_update_glow()


func _glow_visibility() -> void:
	if _glow != null:
		_glow.modulate.a = 0.0 if _wind <= 0.0 else 0.3


# ---------------------------------------------------------------- 输入

func _hit_test(p: Vector2) -> bool:
	if _resolving or _winding:
		return false
	var c := Vector2.ZERO if _key == null else _key.position
	return p.distance_to(c) <= hit_radius


func _on_press(p: Vector2) -> void:
	if _resolving or _winding or not _hit_test(p):
		return
	_start_wind()


# ---------------------------------------------------------------- 上弦

## 一次点击 = 一次完整的收弦：钥匙连续转满一圈，音高跟着同一条曲线往下走。
## 没有「四个四分之一圈」这回事，所以中途也不存在「停手」的断奏。
func _start_wind() -> void:
	_winding = true
	AudioDirector.play_sfx(&"windkey")
	if not _music_on:
		_start_music()


func _advance_wind(delta: float) -> void:
	_wind = minf(1.0, _wind + delta / maxf(wind_time, 0.01))
	var k := _wind_curve()
	_update_key_angle(k)
	if _music_on:
		# dur = 0：每帧直接给值。音高跟着转角连续下沉，转角停在哪里音高就在哪里；
		# 若每帧都建一条补间，一秒六十条互相抢同一个 pitch_scale，听感就成了台阶。
		AudioDirector.set_music_pitch(_pitch_at(k), 0.0)
	if _wind >= 1.0:
		_winding = false
		_complete()


## 收弦曲线：首尾速度都为 0，起手不突兀、收满时稳稳停住
func _wind_curve() -> float:
	return Vfx.smooth01(_wind)


## 音高与转角共用同一个 k：转到三成，调子就沉三成，不会各走各的
func _pitch_at(k: float) -> float:
	return 1.0 - pitch_drop * k


func _update_key_angle(k: float) -> void:
	if _key != null:
		_key.rotation = _base_angle() + TAU * wind_turns * k


func _update_glow() -> void:
	if _glow == null:
		return
	var k := _wind_curve()
	_glow.modulate.a = lerpf(0.0, 0.42, k) * (0.8 + 0.2 * Vfx.breathe(t, 0.3))


## 旋律起来：从第一个音重新放，音量交给这一关的数据
func _start_music() -> void:
	_music_on = true
	AudioDirector.restart_music()
	if data != null:
		AudioDirector.set_music_volume(data.music_db, 1.4)
	# 从头开始 = 原速；之后的减速全由 _advance_wind 每帧接着带
	AudioDirector.set_music_pitch(1.0, 0.0)


# ---------------------------------------------------------------- 上满

func _complete() -> void:
	_resolving = true
	unlocked = false
	announce_answered(&"")
	hide_prompt()
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)

	# 音高在这一刻正好停在 1 - pitch_drop，接下来交给一条长补间继续往下沉。
	# 此时 _winding 已经为 false，不会再有逐帧写入把它顶回去。
	AudioDirector.set_music_pitch(final_pitch, final_slow_time)
	if data != null:
		AudioDirector.set_music_volume(data.music_db, 1.0)
	# 现实层跟着浮上来，卧室的环境声退到几乎听不见
	AudioDirector.set_monitor_db(monitor_peak_db, 5.0)
	AudioDirector.set_monitor_pitch(monitor_pitch_final, 8.0)
	AudioDirector.fade_cicada(ambience_db, 5.0)
	AudioDirector.set_amb_db(ambience_db, 5.0)
	cue_success()

	await get_tree().create_timer(0.5, false).timeout
	if data != null:
		await speak(data.line_list())
	finish()


# ---------------------------------------------------------------- 存档

func save_state() -> Dictionary:
	var s := super.save_state()
	s["wind"] = _wind
	s["music_on"] = _music_on
	return s


func restore_state(state: Dictionary) -> void:
	super.restore_state(state)
	if state.is_empty():
		return
	_wind = 1.0 if solved else _load_wind(state)
	_music_on = bool(state.get("music_on", false))
	_resolving = false
	_winding = false
	_update_key_angle(_wind_curve())
	_glow_visibility()


## 旧档里存的是「点了几下」（turns，0..4）；新档存的是 0..1 的进度。
## 没上满的旧档直接当作还没开始 —— 四个四分之一圈已经不存在了，读回半圈没有意义。
func _load_wind(state: Dictionary) -> float:
	if state.has("wind"):
		return clampf(float(state["wind"]), 0.0, 1.0)
	return 1.0 if float(state.get("turns", 0)) >= 4.0 else 0.0


func _restore_solved() -> void:
	_wind = 1.0
	_resolving = false
	_winding = false
	_update_key_angle(1.0)
	if _glow != null:
		_glow.modulate.a = 0.42


func is_resolving() -> bool:
	# 收弦那四秒也算「正在演」：这时候存档会存下半圈，读回来没有 finish 可接
	return _resolving or _winding


func _base_angle() -> float:
	return 0.0


# ---------------------------------------------------------------- 绘制

func _draw() -> void:
	if data == null or _wind <= 0.0:
		return
	# 发条进度：钥匙外一圈短弧，跟着转角连续长出来（不写数字，也不弹提示框）
	var c := Vector2.ZERO if _key == null else _key.position
	var done := _wind_curve()
	var r: float = hit_radius * 0.72
	draw_arc(c, r, 0.0, TAU, 64, Color(1.0, 0.96, 0.86, 0.10), 2.0, true)
	draw_arc(c, r, -PI * 0.5, -PI * 0.5 + TAU * done, 64,
			Color(1.0, 0.93, 0.70, 0.45), 3.0, true)
