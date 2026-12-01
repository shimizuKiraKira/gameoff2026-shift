extends Node
## 二周目第一关「被子那一幕怎么进场」的回归探针（开发用）。
##
##   godot --path . --resolution 1280x720 res://tools/ng01_entry_probe.tscn -- --tag=entry
##
## 从「血氧夹已完成」的存档进入：手放下 → 点一下 → 握手 → 黑场切到被子那一幕。
## 断言一件事：**被子那一幕可见期间，被子的 modulate.a 必须一直是 1.0**。
##
## 以前 `appear_on_unlock` 是开的：解锁那一刻起 1.3s 的 alpha 淡入，而糖糖躺着的
## 躯干画稿是一帧到位的 —— 淡入期间被子半透明，会露出半截身体（穿帮）。
## 预制体现在关掉了这个开关：被子与立绘同帧、不透明地进来。

const LEVEL_KEY := &"ng_01_hands"

var _entry: Node = null
var _tag := "entry"
var _slide: Node2D = null
var _blanket: CanvasItem = null
var _fails := 0
var _min_alpha := 1.0
var _shot_done := false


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
	_blanket = slide.get_node("Bed/Interacts/Blanket") as CanvasItem
	print("[entry] 进场 slide.visible=", slide.visible, " blanket.a=", _blanket.modulate.a)

	# 点过去：手放下之后要点一下才进握手，握手演完再黑场切被子
	var clicks := 0
	while not slide.visible and clicks < 40:
		await get_tree().create_timer(0.4, false).timeout
		_push_click()
		clicks += 1
	if not slide.visible:
		_fail("一直没进到被子那一幕")
		return

	# 被子露出来的整个过程盯 alpha（不锁帧，按真实时间轮询）；
	# 黑场 hold 1.0–1.5s + 淡出 0.8s，3s 左右画面才亮透，那时拍一张作证据。
	var t := 0.0
	while t < 3.8:
		_min_alpha = minf(_min_alpha, _blanket.modulate.a)
		if t > 2.6 and not _shot_done:
			_shot_done = true
			await _capture("lit")
		await get_tree().create_timer(0.05, false).timeout
		t += 0.05

	_check(_min_alpha > 0.999,
			"被子没有淡入：可见期间最小 modulate.a=%.3f（应为 1.000）" % _min_alpha)
	print("[entry] %s fail=%d clicks=%d" % ["OK" if _fails == 0 else "FAILED",
			_fails, clicks])
	GameGlobal.restore_wiped_backup()
	get_tree().quit(1 if _fails > 0 else 0)



func _check(ok: bool, what: String) -> void:
	if ok:
		print("[entry] OK   ", what)
	else:
		_fails += 1
		printerr("[entry] FAIL ", what)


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


func _capture(what: String) -> void:
	RenderingServer.force_draw()
	var img := get_viewport().get_texture().get_image()
	if img == null:
		return
	var path := "res://docs/shots/ng_entry_%s_%s.png" % [_tag, what]
	img.save_png(path)
	print("[entry] shot -> ", path)


func _fail(msg: String) -> void:
	printerr("[entry] FAIL: " + msg)
	GameGlobal.restore_wiped_backup()
	get_tree().quit(1)
