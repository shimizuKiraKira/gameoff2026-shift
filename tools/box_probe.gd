extends Node
## 第一关「八音盒」音频流程回归探针（开发用，不参与正式流程）：
##   godot --path . --resolution 1280x720 res://tools/box_probe.tscn
##   （--headless 也能跑，只是不截图）
##
## 验五件事：
##   1. 进关之后、点盒子之前，主旋律是静音的
##   2. 点一下盒子：靠近 + 开盖，但音乐**仍然静音** —— 这一下只响 openMusicBox
##   3. 五个音符依次点响 C E G A G，这期间主旋律一直静音
##   4. 第五颗点完，本关曲 SweetTime 才从开头淡入到常规电平（-14 dB，
##      不额外抬高）—— 绝不重播主界面的 stiilCalm，也不留主题音乐在副声道
##   5. 重复点音符 / 再起一次曲，都不重头播、不打断已经响着的本关曲
##
## 进场前先真的走一遍一周目主题界面：声道里那时是 stiilCalm，正是旧缺陷
## 会被 restart_music() 重播出来的那条流，回归必须走这个入口。
## 纯音频层的各进场组合另见 tools/mem04_music_probe.tscn。
##
## 顺带出两张图：docs/shots/box_before.png / box_after.png
## 开发态存档走 user://sweet_dream_dev.json，跑完还原，不碰玩家档。

const SHOT := "res://docs/shots/"
const BOX_ID := &"mem04_musicbox"
const NOTES_ID := &"mem04_notes"
const LEVEL_KEY := &"memory_04"
const CLICK_AT := Vector2(640.0, 363.0)
## 主题曲的常规电平：与后面几关的 music_db 对齐，不是旧的 -4 dB
const THEME_DB := -14.0
const EXPECTED_NOTES: Array[String] = ["note_c", "note_e", "note_g", "note_a", "note_g"]

var _fail := 0


func _ready() -> void:
	# 回归工具不等玩家点击：字幕打完自动推进，保持原有跑批节奏
	LevelDirector.set_dialogue_auto_advance(true)
	await LevelDirector.ensure_ready()
	GameGlobal.wipe_save()
	Loc.set_language("en")

	# 从主题界面入梦：让进场那条流真的是主界面的 stiilCalm
	AudioDirector.enter_menu(MenuState.FIRST)
	await _settle(2.1)
	var menu_ch := AudioDirector.get("_music") as AudioStreamPlayer
	print("  INFO  进场前主题界面曲 = ",
			menu_ch.stream.resource_path if menu_ch != null and menu_ch.stream != null else "<无>")

	_check_bank()
	await LevelDirector.start_game(LEVEL_KEY, 1)

	if not await _wait_live(BOX_ID, 14.0):
		_fail += 1
		print("  FAIL  八音盒一直没解锁")
		_finish()
		return

	# 进关那次淡出按 env.fade 走，长度不定 —— 轮询到静音再断言，别用固定等待
	var db_before: float = await _wait_music_at_most(-55.0, 6.0)
	if db_before <= -55.0:
		print("  PASS  点之前静音 music_db=", db_before)
	else:
		_fail += 1
		print("  FAIL  点之前不该有音乐 music_db=", db_before)
	await _shot("box_before.png")

	_click(CLICK_AT)

	await _settle(2.4)
	var box: Node = _node(BOX_ID)
	var k: float = float(box.get("_k")) if box != null else -1.0
	if k >= 0.95:
		print("  PASS  盒子已经打开 k=", k)
	else:
		_fail += 1
		print("  FAIL  盒子没打开 k=", k)

	# 新流程：开盒之后只留那声开盒音，主题曲还没轮到
	var db_after_box: float = AudioDirector.music_db()
	if db_after_box <= -55.0:
		print("  PASS  开盒后仍静音 music_db=", db_after_box)
	else:
		_fail += 1
		print("  FAIL  开盒不该放主题曲 music_db=", db_after_box)

	await _settle(0.4)
	await _shot("box_after.png")

	if not await _wait_live(NOTES_ID, 10.0):
		_fail += 1
		print("  FAIL  五个音符一直没解锁")
		_finish()
		return
	var mel: Node = _node(NOTES_ID)
	_check_sequence(mel)

	# 一颗一颗真点过去；每颗都取它这一帧的实际位置（音符在上下漂）
	var last_note_at: Vector2 = CLICK_AT
	for i in EXPECTED_NOTES.size():
		if not await _wait_note_ready(mel, i, 6.0):
			_fail += 1
			print("  FAIL  第 ", i + 1, " 颗没浮到位")
			break
		var pos: Array = mel.get("_pos")
		var at: Vector2 = pos[i] if i < pos.size() else Vector2(640.0, 620.0)
		last_note_at = at
		_click(at)
		await _settle(0.22)
		if i < EXPECTED_NOTES.size() - 1:
			var db: float = AudioDirector.music_db()
			if db > -55.0:
				_fail += 1
				print("  FAIL  第 ", i + 1, " 颗之后不该有主题曲 music_db=", db)

	# 第五颗点完：先等最后一个 G 落定（theme_delay），本关曲才由音符交互接上
	await _settle(0.9)
	var started: bool = bool(mel.get("_theme_started")) if is_instance_valid(mel) else false
	if started:
		print("  PASS  五颗点完由音符交互起本关曲")
	else:
		_fail += 1
		print("  FAIL  五颗点完没有起本关曲")

	# 关键回归：声道里进场时是主题界面的 stiilCalm，这里必须已经换成本关曲
	var music_ch := AudioDirector.get("_music") as AudioStreamPlayer
	var fade_ch := AudioDirector.get("_music_fade") as AudioStreamPlayer
	var sweet := AudioDirector.get("_music_default") as AudioStream
	if music_ch != null and music_ch.stream == sweet:
		print("  PASS  播的是本关曲 SweetTime（不是主题界面曲）")
	else:
		_fail += 1
		print("  FAIL  播错了曲子，主题界面音乐被重播了")
	if fade_ch == null or (not fade_ch.playing and fade_ch.stream == null):
		print("  PASS  副声道没有主题音乐残留")
	else:
		_fail += 1
		print("  FAIL  副声道仍有残留")

	var db_up: float = await _wait_music_at_least(-25.0, 4.0)
	if db_up >= -25.0:
		print("  PASS  本关曲淡入了 music_db=", db_up)
	else:
		_fail += 1
		print("  FAIL  本关曲没起来 music_db=", db_up)

	await _settle(1.2)
	var db_final: float = AudioDirector.music_db()
	if absf(db_final - THEME_DB) <= 2.5:
		print("  PASS  停在常规电平 music_db=", db_final)
	else:
		_fail += 1
		print("  FAIL  不该特意抬高/压低音量 music_db=", db_final,
				" 期望 ", THEME_DB)

	# 重复点第五颗（交互已 busy，不该重新触发音乐），再验曲目没被从头播
	var pos_before: float = music_ch.get_playback_position() if music_ch != null else 0.0
	for i in 3:
		_click(last_note_at)
		await _settle(0.10)
	await _settle(0.30)
	if music_ch != null and music_ch.stream == sweet and music_ch.playing \
			and music_ch.get_playback_position() > pos_before + 0.2:
		print("  PASS  重复点击不重头播、不打断本关曲")
	else:
		_fail += 1
		print("  FAIL  重复点击打断了本关曲")

	_finish()


## 五段素材都在音效库里，且确实来自 start/godot/ 那一组
func _check_bank() -> void:
	var bank: Dictionary = AudioDirector.get("_bank")
	for id in [&"open_musicbox", &"note_c", &"note_e", &"note_g", &"note_a"]:
		if bank.has(id) and bank[id] != null:
			print("  PASS  音效就位 ", id)
		else:
			_fail += 1
			print("  FAIL  音效缺失 ", id, "（跑一遍 tools/convert_start_audio.py）")


func _check_sequence(mel: Node) -> void:
	var d: InteractData = null
	if mel != null:
		d = mel.get("data") as InteractData
	if d == null:
		_fail += 1
		print("  FAIL  音符交互没有 data")
		return
	var got: Array[String] = []
	for id in d.sfx_sequence:
		got.append(String(id))
	if got == EXPECTED_NOTES:
		print("  PASS  音序 C E G A G  ", got)
	else:
		_fail += 1
		print("  FAIL  音序不对 ", got, " 期望 ", EXPECTED_NOTES)


func _node(id: StringName) -> Node:
	var map: Dictionary = LevelDirector.get("_interacts")
	return map.get(id) as Node


func _wait_live(id: StringName, timeout: float) -> bool:
	var t := 0.0
	while t < timeout:
		var node: Node = _node(id)
		if node != null and is_instance_valid(node) and node.call("is_live"):
			return true
		await get_tree().process_frame
		t += get_process_delta_time()
	return false


## 等到第 i 颗真的浮到位、轮到它了再点 —— 不按固定节拍瞎点
func _wait_note_ready(mel: Node, i: int, timeout: float) -> bool:
	var t := 0.0
	while t < timeout:
		if not is_instance_valid(mel):
			return false
		var next: int = int(mel.get("_next"))
		var appear: Array = mel.get("_appear_t")
		if next == i and bool(mel.get("_armed")) \
				and i < appear.size() and float(appear[i]) >= 0.60:
			return true
		await get_tree().process_frame
		t += get_process_delta_time()
	return false


func _settle(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


## 等主旋律落到 db 以下（最多 timeout 秒），返回最终读数
func _wait_music_at_most(db: float, timeout: float) -> float:
	var t := 0.0
	while t < timeout and AudioDirector.music_db() > db:
		await get_tree().create_timer(0.1).timeout
		t += 0.1
	return AudioDirector.music_db()


func _wait_music_at_least(db: float, timeout: float) -> float:
	var t := 0.0
	while t < timeout and AudioDirector.music_db() < db:
		await get_tree().create_timer(0.1).timeout
		t += 0.1
	return AudioDirector.music_db()


## 和 playtest 一样走真实的视口鼠标事件，别绕过命中判定
func _click(pos: Vector2) -> void:
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.position = pos
	down.global_position = pos
	down.pressed = true
	get_viewport().push_input(down, true)

	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.position = pos
	up.global_position = pos
	up.pressed = false
	get_viewport().push_input(up, true)


func _shot(name: String) -> void:
	if OS.has_feature("headless") or DisplayServer.get_name() == "headless":
		return
	await get_tree().process_frame
	# 直接读 viewport 会拿到缓存帧，先强制画一帧
	RenderingServer.force_draw(true, 1.0 / 60.0)
	var img := get_viewport().get_texture().get_image()
	img.save_png(SHOT + name)
	print("  shot -> ", SHOT + name)


func _finish() -> void:
	GameGlobal.restore_wiped_backup()
	print("")
	print("================ 结果 ================")
	if _fail == 0:
		print("八音盒音频流程全部通过。")
	else:
		print("失败 ", _fail, " 条")
	get_tree().quit(0 if _fail == 0 else 1)
