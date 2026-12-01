extends Node
## 二周目第一关「给糖糖盖被子」拖拽约束的回归探针（开发用）。
##
##   godot --path . --resolution 1280x720 res://tools/ng_blanket_drag_probe.tscn -- --tag=after
##   godot --path . --resolution 1280x720 res://tools/ng_blanket_drag_probe.tscn -- --tag=before --legacy
##
## `--legacy` 只是把新加的 drag_lock_vertical 开关临时关掉，用来拍「改前」对照图。
## 走的是真的鼠标事件（BaseInteract._unhandled_input → InteractNgProp._on_press /
## _on_motion），不是直接改坐标。断言四件事：
##   1) 左右拖 260px，本体的 x 一动不动
##   2) 往下拖仍然能动（下限没被顺手锁掉）
##   3) 往上拖 400px，本体停在滑动终点（初始 606 − span 100 = 506），不继续上移
##   4) 正常上拉 + 按住 2 秒仍能做完两步（其余交互行为没被改坏）

const LEVEL_KEY := &"ng_01_hands"

var _entry: Node = null
var _tag := "after"
var _legacy := false
var _fails := 0
var _it: Node = null
var _body: Node2D = null
var _home := Vector2.ZERO
var _limit_y := 0.0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			_tag = a.substr(6)
		elif a == "--legacy":
			_legacy = true

	LevelDirector.set_dialogue_auto_advance(true)
	Engine.time_scale = 1.0
	await LevelDirector.ensure_ready()

	# 前三件直接记成已做完，开局就只剩被子；只在 dev 档里写，不碰玩家存档
	GameGlobal.wipe_save()
	GameGlobal._data["cleared_run_1"] = true
	GameGlobal._data["next_run"] = 2
	GameGlobal.begin_new_dream()
	GameGlobal._data["completed_ng"] = {
		"ng01_musicbox": true, "ng01_towel": true, "ng01_oximeter": true,
	}
	GameGlobal.save_game()

	LevelDirector.start_game(LEVEL_KEY, 2)
	await _wait_level()

	# 存档停在血氧夹，景会摆成 Arm 幕；这里把被子那一幕手工推上来
	var acts: Node = _entry.get_node("Acts")
	for n in ["Cabinet", "Basin", "Arm"]:
		(acts.get_node(n) as Node2D).visible = false
	var slide := acts.get_node("Slide") as Node2D
	slide.visible = true
	slide.position.x = 0.0
	var black := _entry.get_node_or_null("BlackoutLayer/Black") as ColorRect
	if black != null:
		black.color.a = 0.0

	_it = await _until_unlocked()
	if _it == null:
		_fail("被子没有解锁")
		return
	# 0) 解锁即满：被子不能淡入 —— 淡入期间被子半透明，会露出糖糖半截身体（穿帮）。
	#    appear_on_unlock 已在预制体里关掉，解锁那一帧就该是不透明的。
	_check(bool(_it.get("visible")) and absf(float(_it.get("modulate").a) - 1.0) < 0.02,
			"解锁即满：visible=%s modulate.a=%.2f（应为 1，不许淡入）"
			% [str(_it.get("visible")), float(_it.get("modulate").a)])
	if _legacy:
		_it.set("drag_lock_vertical", false)
	print("[blanket] mode=", "legacy" if _legacy else "locked",
			" drag_lock_vertical=", _it.get("drag_lock_vertical"))

	_body = _it.get_node("Rig") as Node2D
	_home = _body.position
	var steps: Array = (_it.get("data") as InteractData).step_list()
	var step: NgStep = steps[0]
	_limit_y = _home.y + step.dir.normalized().y * step.span_px
	print("[blanket] home=", _home, " span=", step.span_px, " upper_limit_y=", _limit_y)

	await _settle(0.4)
	await _capture("ng_blanket_%s_1_idle" % _tag)

	# 1) 横向：光标跑 260px，本体 x 必须一直钉在起手点
	var side := await _drag_track(Vector2(260, 0), 18, "ng_blanket_%s_2_side" % _tag)
	_check(absf(side["max_dx"]) < 0.01,
			"横向锁定：拖动中最大 Δx=%.2f（应为 0）" % absf(side["max_dx"]))
	await _settle(0.45)
	_check(absf(_body.position.x - _home.x) < 0.01, "横拖松手后 x 仍在起手点")

	# 2) 向下：允许往下拖一段（策划极限 ≈75px），但拖再多也钉在下限上
	var down := await _drag_track(Vector2(0, 200), 16,
			"ng_blanket_%s_2b_downlimit" % _tag)
	_check(down["max_y"] > _home.y + 40.0,
			"向下仍可拖：最下 y=%.1f（起手 %.1f）" % [down["max_y"], _home.y])
	var down_limit := _home.y + 75.0
	_check(down["max_y"] <= down_limit + 0.01,
			"向下上限：拖到底 y=%.1f（下限 %.1f，不许更大）" % [down["max_y"], down_limit])
	await _settle(0.45)

	# 3) 向上过冲：拖 400px 也不许越过终点横线
	var up := await _drag_track(Vector2(0, -400), 26,
			"ng_blanket_%s_3_overdrag" % _tag)
	_check(up["min_y"] >= _limit_y - 0.01,
			"上移上限：拖到顶 y=%.1f（下限 %.1f，不许更小）" % [up["min_y"], _limit_y])
	await _settle(0.5)
	_check(int(_it.get("_step_i")) >= 1, "拖到上限后松手仍推进了第一步")
	await _capture("ng_blanket_%s_4_settled" % _tag)

	# 4) 按住盖到胸口这一步照旧能完成
	var p: Vector2 = _it.call("hint_center")
	_press(p)
	await _settle(2.5)
	_release(p)
	await _settle(0.6)
	_check(bool(_it.get("solved")), "按住 2 秒后被子照旧完成")
	await _capture("ng_blanket_%s_5_done" % _tag)

	print("[blanket] %s fail=%d" % ["OK" if _fails == 0 else "FAILED", _fails])
	_restore_save_backup()
	get_tree().quit(1 if _fails > 0 else 0)


## 从本体中心按下，沿 delta 拖过去；逐帧记下本体的 x 漂移与 y 极值。
## 拖动中途可选拍一张（这是「拖到顶」的对照图，松手前才拍得到）。
func _drag_track(delta: Vector2, steps: int, shot: String) -> Dictionary:
	var from: Vector2 = _it.call("hint_center")
	var to := from + delta
	var max_dx := 0.0
	var min_y := _body.position.y
	var max_y := _body.position.y
	_press(from)
	await get_tree().process_frame
	for i in range(1, steps + 1):
		_move(from.lerp(to, float(i) / float(steps)))
		await get_tree().process_frame
		var p: Vector2 = _body.position
		max_dx = maxf(max_dx, absf(p.x - _home.x))
		min_y = minf(min_y, p.y)
		max_y = maxf(max_y, p.y)
	if not shot.is_empty():
		await _capture(shot)
	_release(to)
	await get_tree().process_frame
	return {"max_dx": max_dx, "min_y": min_y, "max_y": max_y}


func _check(ok: bool, what: String) -> void:
	# legacy 只用来出「改前」对照图，不做断言（旧行为本来就不满足约束）
	if _legacy:
		print("[blanket] legacy ", what)
		return
	if ok:
		print("[blanket] OK   ", what)
	else:
		_fails += 1
		printerr("[blanket] FAIL ", what)


func _until_unlocked() -> Node:
	for i in range(400):
		var acts: Dictionary = LevelDirector.get("_interacts")
		var n := acts.get(&"ng01_blanket") as Node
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
			await _settle(0.4)
			return
	_fail("关卡没有装进来")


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


func _capture(name: String) -> void:
	await get_tree().process_frame
	RenderingServer.force_draw()
	var img := get_viewport().get_texture().get_image()
	if img == null:
		return
	var path := "res://docs/shots/%s.png" % name
	img.save_png(path)
	print("[blanket] shot -> ", path)


func _fail(msg: String) -> void:
	printerr("[blanket] FAIL: " + msg)
	_restore_save_backup()
	get_tree().quit(1)


func _restore_save_backup() -> void:
	GameGlobal.restore_wiped_backup()
