extends Node
## 二周目第一关「关底演出」回归探针（开发用）。
##
##   godot --path . --resolution 1280x720 res://tools/ng01_coda_probe.tscn -- --tag=coda
##
## 1. 从「血氧夹已完成」的存档进场，点进被子那一幕，拍一张隔板（Divider）的实机图
## 2. 直接触发 Stage._coda()，拍到「四条黑框顶成一列」和「白色大对话框浮现在列上」
## 3. 断言：黑框 4 条都在、白框可见且不透明、旧白挡板（Overlay/Board）已不存在
## 4. 音乐断言：MissDream 在关底全程保持 -12 dB、播放位置连续推进；
##    apply_environment(env_ng_fall) 接过去也不换曲、不从头、不压低。

const LEVEL_KEY := &"ng_01_hands"

var _entry: Node = null
var _tag := "coda"
var _fails := 0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			_tag = a.substr(6)

	LevelDirector.set_dialogue_auto_advance(true)
	await LevelDirector.ensure_ready()

	GameGlobal.wipe_save()
	GameGlobal._data["cleared_run_1"] = true
	GameGlobal._data["next_run"] = 2
	GameGlobal.begin_new_dream()
	GameGlobal._data["completed_ng"] = {
		"ng01_musicbox": true, "ng01_towel": true, "ng01_oximeter": true,
	}
	GameGlobal.save_game()

	LevelDirector.start_game(LEVEL_KEY, 2)
	for i in range(200):
		await get_tree().process_frame
		_entry = LevelDirector.get("_current_entry")
		if _entry != null:
			break
	if _entry == null:
		_fail("关卡没装进来")
		return
	var slide := _entry.get_node("Acts/Slide") as Node2D
	var stage := _entry.get_node("Stage")

	# 点过去：手放下 → 握手 → 黑场切被子幕
	var clicks := 0
	while not slide.visible and clicks < 40:
		await get_tree().create_timer(0.4, false).timeout
		_push_click()
		clicks += 1
	if not slide.visible:
		_fail("一直没进到被子那一幕")
		return

	# 等黑场退掉、画面亮透，拍隔板
	await get_tree().create_timer(3.0, false).timeout
	await _shot("divider")

	# 关底音乐回归：先让 MissDream 在 -12 dB 上响着，下面每一段都盯电平和播放位置
	AudioDirector.play_music(AudioDirector.NG_THEME_MUSIC_PATH, -12.0, 0.1)
	await get_tree().create_timer(0.3, false).timeout
	var music := AudioDirector.get("_music") as AudioStreamPlayer
	var ng_theme := AudioDirector.get("_ng_theme_music") as AudioStream
	var db0 := AudioDirector.music_db()
	var pos0 := music.get_playback_position()
	_check(music.stream == ng_theme and absf(db0 + 12.0) <= 0.5,
			"关底起播 MissDream -12 dB（实测 %.1f dB）" % db0)

	# 直接触发关底演出（不走被子交互，探针只看视觉 + 音乐连续性）
	stage.call("_coda")
	# 省略号气泡：滑出 1.15s 后出现、亮 2.6s，中途拍一张（无白垫底）
	await get_tree().create_timer(2.8, false).timeout
	_check_music("省略号段", db0, pos0 + 2.0, music, ng_theme)
	await _shot("dots")
	# 时序：0.2 + 滑出 1.15 + 省略号 2.6 + 1.0 + 顶升 4×1.05 + 0.9 ≈ 10.1s 后白框浮现
	await get_tree().create_timer(7.1, false).timeout
	_check_music("黑框列段", db0, pos0 + 9.0, music, ng_theme)
	var pos_stack := music.get_playback_position()
	await _shot("stack")
	# 白框浮现的瞬间拍下来（不锁帧 + 台词门时序有抖动，轮询等它真的亮出来）
	var bubble := _entry.get_node("Overlay/Bubble") as CanvasItem
	var t := 0.0
	while t < 8.0:
		if bubble.visible and bubble.modulate.a > 0.9:
			break
		await get_tree().create_timer(0.1, false).timeout
		t += 0.1
	await _shot("nurse")
	# 白框那一拍的等待是轮询提前退出，实际经过时间不固定：只要求比上一段再往前走
	_check_music("关底白框段", db0, pos_stack + 0.2, music, ng_theme)

	# 第二关进场：同流同档，接过去不压低也不从头播
	var env_fall := load("res://resources/environments_ng/env_ng_fall.tres") as EnvironmentState
	var pos_handoff := music.get_playback_position()
	AudioDirector.apply_environment(env_fall)
	_check_music("接第二关", db0, pos_handoff - 0.05, music, ng_theme)

	# ---- 断言 ----
	var stack_root := _entry.get_node("Overlay/Bubbles")
	var n_stack := stack_root.get_child_count()
	_check(n_stack == 4, "黑框列应有 4 条，实际 %d" % n_stack)
	var board := _entry.get_node_or_null("Overlay/Board")
	_check(board == null, "旧白挡板 Overlay/Board 应已从场景移除")
	_check(bubble.visible and bubble.modulate.a > 0.9,
			"白色大对话框可见且不透明（a=%.2f）" % bubble.modulate.a)

	print("[coda] %s fail=%d" % ["OK" if _fails == 0 else "FAILED", _fails])
	GameGlobal.restore_wiped_backup()
	get_tree().quit(1 if _fails > 0 else 0)


## 关底任何一拍都不许把音乐压低、换流或掐回开头。
func _check_music(where: String, ref_db: float, min_pos: float,
		music: AudioStreamPlayer, ng_theme: AudioStream) -> void:
	var now_db := AudioDirector.music_db()
	var pos := music.get_playback_position()
	_check(music.stream == ng_theme and absf(now_db - ref_db) <= 0.5,
			"%s：仍是 MissDream，电平没被压低（实测 %.1f dB / 基准 %.1f）"
			% [where, now_db, ref_db])
	_check(pos >= min_pos and music.playing,
			"%s：播放位置连续推进（%.2fs / 应 ≥ %.2fs）" % [where, pos, min_pos])


func _check(ok: bool, what: String) -> void:
	if ok:
		print("[coda] OK   ", what)
	else:
		_fails += 1
		printerr("[coda] FAIL ", what)


func _push_click() -> void:
	var p := Vector2(640, 400)
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.position = p
	ev.global_position = p
	ev.pressed = true
	get_viewport().push_input(ev, true)
	var up := ev.duplicate() as InputEventMouseButton
	up.pressed = false
	get_viewport().push_input(up, true)


func _shot(what: String) -> void:
	RenderingServer.force_draw()
	var img := get_viewport().get_texture().get_image()
	if img == null:
		return
	var path := "res://docs/shots/ng_coda_%s_%s.png" % [_tag, what]
	img.save_png(path)
	print("[coda] shot -> ", path)


func _fail(msg: String) -> void:
	printerr("[coda] FAIL: " + msg)
	GameGlobal.restore_wiped_backup()
	get_tree().quit(1)
