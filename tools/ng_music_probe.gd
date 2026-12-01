extends Node
## 二周目音乐时序的真实流程回归探针（开发用）。
##   godot --headless --path . res://tools/ng_music_probe.tscn
##
## 走真的关卡 + 真的鼠标事件，不直接改音量：
##   一周目结局页 Wane → 点回二态菜单（同一条流连续）→ 点「开始陪护」进第一关
##   → 发条拧好之前一直全静、也不继承主界面音乐 → 第 4 下拧满才起 MissDream
##   → 第二关接同一条流连续播（-12 dB、不换曲、不从头）→ 医生办公室起换成 Wane
##   →（-15 dB）→ 护士站同一份环境接着放不换曲 → 第三关收掉它换抢救曲。
## -12 dB 与一周目「放风筝」env_kite_sky 同档（见 ⑥ 的等响断言）：
## bgm_missdream.wav 已按 SweetTime 的 RMS 归一，同 dB 即同响度。
## ①–⑤ 验的是 interact_ng_musicbox.gd 那个真实调用点，不是直接调 play_music()；
## ⑥⑦⑧ 按环境资源验跨关路由（第二关起的舞台脚本完全不碰音乐，全靠配置接上）。

const LEVEL_KEY := &"ng_01_hands"
const NG_THEME_DB := -12.0
## 医生办公室 / 护士站那一场的曲子电平：Wane 素材本身比常规曲轻约 4 dB，
## -15 是它的「常规档」（与菜单、一周目结局页同档）。
const OFFICE_DB := -15.0
const TOL := 0.8

var _entry: Node = null
var _fail: int = 0
var _music: AudioStreamPlayer = null
var _wane: AudioStream = null
var _ng_theme: AudioStream = null


func _ready() -> void:
	LevelDirector.set_dialogue_auto_advance(true)
	Engine.time_scale = 1.0
	await LevelDirector.ensure_ready()

	# 只在 dev 档里写：一周目通关、下一次入梦落在病房
	GameGlobal.wipe_save()
	GameGlobal._data["cleared_run_1"] = true
	GameGlobal._data["next_run"] = 2
	GameGlobal.begin_new_dream()
	GameGlobal.save_game()

	_music = AudioDirector.get("_music") as AudioStreamPlayer
	_wane = AudioDirector.get("_wane") as AudioStream
	_ng_theme = AudioDirector.get("_ng_theme_music") as AudioStream
	_check("Wane / MissDream 两条流都在", _wane != null and _ng_theme != null)

	# ① 一周目结局页（宣布家属死亡）：Wane 淡入；点一下回二态菜单得是同一条流
	AudioDirector.play_wane()
	await _settle(4.3)
	var pos0 := _music.get_playback_position()
	AudioDirector.enter_menu(MenuState.SECOND)
	await _settle(0.4)
	_check("二态菜单沿用 Wane 且不换流", _music.stream == _wane)
	_check("从一周目连续进二周目：播放位置没归零",
			_music.get_playback_position() > pos0 + 0.2,
			"%.2f → %.2f" % [pos0, _music.get_playback_position()])
	_check("点「开始陪护」之前 Wane 还在响",
			_music.playing and AudioDirector.music_db() > -20.0)

	# ② 点「开始陪护」：真的进第一关（走 LevelDirector.start_game / apply_environment）
	var ok: bool = await LevelDirector.start_game(LEVEL_KEY, 2)
	_check("二周目第一关装载成功", ok)
	if not ok:
		_finish()
		return
	await _wait_level()
	await _settle(1.6)
	_check("进关后主界面 Wane 被收干净（全静、没在播）",
			AudioDirector.music_db() <= -55.0 and not _music.playing,
			"实测 %.1f dB / playing=%s" % [AudioDirector.music_db(), _music.playing])

	var it := await _until(&"ng01_musicbox")
	if it == null:
		_check("八音盒没有解锁", false)
		_finish()
		return
	_check("八音盒解锁时仍然全静", AudioDirector.music_db() <= -55.0,
			"实测 %.1f dB" % AudioDirector.music_db())

	# ③ 拖盒身到柜面上：这一步也不该冒出音乐
	var slot: Node2D = _entry.get_node("Acts/Cabinet/Targets/CabinetSlot")
	await _drag(it.call("hint_center"), slot.global_position, 22)
	await _settle(0.5)
	_check("拖完盒身仍然全静", AudioDirector.music_db() <= -55.0
			and _music.stream != _ng_theme,
			"实测 %.1f dB" % AudioDirector.music_db())

	# ④ 发条前三下：静音；第四下拧满：才换成 MissDream
	var key: Node2D = it.get_node("Rig/Key/Hit")
	for i in range(3):
		await _click(key.global_position)
		await _settle(0.45)
		_check("第 %d 下发条仍然全静" % (i + 1),
				AudioDirector.music_db() <= -55.0 and _music.stream != _ng_theme,
				"实测 %.1f dB" % AudioDirector.music_db())
	await _click(key.global_position)
	await _settle(0.35)
	_check("第 4 下（发条拧好）换成 MissDream", _music.stream == _ng_theme,
			"实测 stream=%s" % ("MissDream" if _music.stream == _ng_theme else "别的"))
	_check("MissDream 从头播（Wane 已不在主声道）",
			_music.stream != _wane and _music.playing)
	await _settle(2.8)
	_check("MissDream 淡入到 ≈ -12 dB",
			absf(AudioDirector.music_db() - NG_THEME_DB) <= TOL,
			"实测 %.1f dB" % AudioDirector.music_db())

	# ⑤ 读档停在发条拧好之后：那一下点击不会重演，restore_state() 要自己补上
	var snap: Dictionary = it.call("save_state")
	it.call("restore_state", snap)
	await _settle(0.4)
	_check("读档补摆后 MissDream 仍在播（不会退回全静）",
			_music.stream == _ng_theme and _music.playing,
			"实测 %.1f dB" % AudioDirector.music_db())

	# ⑥ 第一关 → 第二关（env_ng_fall）：同一条 MissDream 连续播。
	#    这一关的舞台脚本完全不碰音乐，靠环境配置自己接上：music_path 指同一条
	#    文件、music_db 同档 -12 dB，_use_music() 见同一流对象会早退。
	var pos_fall := _music.get_playback_position()
	var env_fall := load("res://resources/environments_ng/env_ng_fall.tres") as EnvironmentState
	var env_kite := load("res://resources/environments/env_kite_sky.tres") as EnvironmentState
	_check("二周目前两关电平 = 一周目放风筝关", env_fall != null and env_kite != null
			and absf(env_fall.music_db - env_kite.music_db) <= TOL,
			"NG %.1f / 放风筝 %.1f dB" % [env_fall.music_db if env_fall != null else 999.0,
					env_kite.music_db if env_kite != null else 999.0])
	_check("env_ng_fall 不再静音、电平 -12 dB", env_fall != null
			and absf(env_fall.music_db - NG_THEME_DB) <= TOL)
	AudioDirector.apply_environment(env_fall)
	_check("第二关仍是 MissDream（没换曲）", _music.stream == _ng_theme)
	_check("第二关不从头播", _music.get_playback_position() >= pos_fall - 0.05,
			"%.2f → %.2f" % [pos_fall, _music.get_playback_position()])
	await _settle(2.8)
	_check("第二关电平 ≈ -12 dB 且仍在播",
			absf(AudioDirector.music_db() - NG_THEME_DB) <= TOL and _music.playing,
			"实测 %.1f dB / playing=%s" % [AudioDirector.music_db(), _music.playing])

	# ⑦ 第二关 → 医生办公室（env_ng_office）：换成 Wane、从第一个音起。
	#    病房关底医生把爸爸叫走、黑幕落下来，再亮起来就是另一首 —— 换流在黑幕里
	#    完成（_use_music 硬切），亮起来时由 env.fade=1.2s 淡进来。
	var env_office := load("res://resources/environments_ng/env_ng_office.tres") as EnvironmentState
	_check("env_ng_office 指 Wane", env_office != null and env_office.music_path.ends_with("bgm_wane.wav"),
			env_office.music_path if env_office != null else "环境资源缺失")
	AudioDirector.apply_environment(env_office)
	_check("办公室换成 Wane（不沿用病房的 MissDream）", _music.stream == _wane,
			"实测 stream=%s" % ("Wane" if _music.stream == _wane else "别的"))
	_check("Wane 从第一个音起（不是接在病房那条流的位置上）",
			_music.get_playback_position() < 0.4,
			"实测 %.2fs" % _music.get_playback_position())
	await _settle(1.8)
	_check("Wane 淡入到 ≈ -15 dB 且仍在播",
			absf(AudioDirector.music_db() - OFFICE_DB) <= TOL and _music.playing,
			"实测 %.1f dB / playing=%s" % [AudioDirector.music_db(), _music.playing])

	# ⑧ 护士站（同一份 env_ng_office）：同一条流接着放，不换曲、不从头
	var pos_office := _music.get_playback_position()
	AudioDirector.apply_environment(env_office)
	await _settle(1.4)
	_check("护士站仍是同一条 Wane（同一份环境，早退不重播）",
			_music.stream == _wane and _music.playing
			and _music.get_playback_position() > pos_office + 0.5,
			"播放位置 %.2f → %.2f" % [pos_office, _music.get_playback_position()])
	_check("护士站电平仍在 -15 dB 档",
			absf(AudioDirector.music_db() - OFFICE_DB) <= TOL,
			"实测 %.1f dB" % AudioDirector.music_db())

	# ⑨ 第三关（env_ng_rescue_v2）：Wane 收干净，改由抢救曲接管
	var env_rescue := load("res://resources/environments_ng/env_ng_rescue_v2.tres") as EnvironmentState
	AudioDirector.apply_environment(env_rescue)
	await _settle(1.5)
	_check("第三关不再播 Wane",
			AudioDirector.music_db() <= -55.0 and not _music.playing,
			"实测 %.1f dB / playing=%s" % [AudioDirector.music_db(), _music.playing])
	AudioDirector.replay_music("res://assets/audio/bgm_rescue_stage1.wav", -3.0, 0.25)
	await _settle(0.4)
	_check("第三关换成抢救曲",
			_music.stream != _ng_theme and _music.stream != _wane
			and _music.playing and AudioDirector.music_db() > -55.0,
			"实测 %.1f dB" % AudioDirector.music_db())
	_finish()


func _finish() -> void:
	print("[ng-music] %s fail=%d" % ["OK" if _fail == 0 else "FAILED", _fail])
	GameGlobal.restore_wiped_backup()
	get_tree().quit(1 if _fail > 0 else 0)


func _check(label: String, ok: bool, detail: String = "") -> void:
	if ok:
		print("[ng-music] OK   ", label, "  ", detail)
	else:
		_fail += 1
		printerr("[ng-music] FAIL ", label, "  ", detail)


func _until(id: StringName) -> Node:
	for i in range(400):
		var acts: Dictionary = LevelDirector.get("_interacts")
		var n := acts.get(id) as Node
		if n != null and bool(n.get("unlocked")) and not bool(n.get("solved")):
			return n
		await get_tree().create_timer(0.05, false).timeout
	return null


func _wait_level() -> void:
	for i in range(200):
		await get_tree().process_frame
		var e: Node = LevelDirector.get("_current_entry")
		if e != null:
			_entry = e
			return


func _settle(sec: float) -> void:
	await get_tree().create_timer(sec, false).timeout


func _move(pos: Vector2) -> void:
	var mm := InputEventMouseMotion.new()
	mm.position = pos
	mm.global_position = pos
	get_viewport().push_input(mm, true)


func _press(pos: Vector2) -> void:
	_move(pos)
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.position = pos
	ev.global_position = pos
	ev.pressed = true
	get_viewport().push_input(ev, true)


func _release(pos: Vector2) -> void:
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.position = pos
	up.global_position = pos
	up.pressed = false
	get_viewport().push_input(up, true)


func _click(pos: Vector2) -> void:
	_press(pos)
	await get_tree().process_frame
	_release(pos)


func _drag(from: Vector2, to: Vector2, steps: int) -> void:
	_press(from)
	await get_tree().process_frame
	for i in range(1, steps + 1):
		_move(from.lerp(to, float(i) / float(steps)))
		await get_tree().process_frame
	_release(to)
	await get_tree().process_frame
