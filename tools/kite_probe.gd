extends Node
## 一次性诊断探针（开发用）：进第七关 → 直接让线轴「断线」→ 逐帧打印风筝的
## 位置 / 角度 / 缩放，用来看断线之后到底哪一项在高频抖。
##
##   godot --headless --path . --fixed-fps 60 res://tools/kite_probe.tscn
##
## 输出是一行一帧的 CSV，末尾再算一次「每帧位移的符号翻转次数」——
## 平滑的抛物线不会翻转，抽搐会。

const LEVEL := &"memory_07"


func _ready() -> void:
	# 回归工具不等玩家点击：字幕打完自动推进，保持原有跑批节奏
	LevelDirector.set_dialogue_auto_advance(true)
	await LevelDirector.ensure_ready()
	GameGlobal.wipe_save()
	GameGlobal.begin_new_dream()
	LevelDirector.start_game(LEVEL)

	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 30000:
		var ids_now := LevelDirector.get("_interacts") as Dictionary
		if ids_now != null and ids_now.has(&"mem07_reel"):
			break
		await get_tree().process_frame
	if _key() != LEVEL:
		push_error("[probe] 进不了第七关")
		get_tree().quit(1)
		return

	var ids: Dictionary = LevelDirector.get("_interacts")
	var reel := ids.get(&"mem07_reel") as Node
	if reel == null:
		push_error("[probe] 没有线轴")
		get_tree().quit(1)
		return

	var entry := LevelDirector.get("_current_entry") as Node
	var stage := entry.get_node_or_null("Scenery/ParkStage")
	if stage == null:
		push_error("[probe] 没有 ParkStage")
		get_tree().quit(1)
		return
	var kite := stage.get_node_or_null("Kite") as Sprite2D
	if kite == null:
		push_error("[probe] 没有 Kite")
		get_tree().quit(1)
		return

	await _frames(6)
	# 走玩家那条路：线轴先转到头，再喊断线
	reel.call("unlock")
	reel.set("_turned", 99.0)
	reel.call("_break_free")
	await _frames(2)
	print("[probe] falling=", stage.get("_falling"))

	print("[probe] t, x, y, rot, sx, sy, falling, landed")
	var xs: Array[float] = []
	var ys: Array[float] = []
	for i in range(150):
		await get_tree().process_frame
		xs.append(kite.position.x)
		ys.append(kite.position.y)
		print("[probe] %5.2f, %8.2f, %8.2f, %7.4f, %6.3f, %6.3f, %s, %s" % [
			float(i) / 60.0, kite.position.x, kite.position.y, kite.rotation,
			kite.scale.x, kite.scale.y, stage.get("_falling"), stage.get("_landed")])
	print("[probe] x 方向符号翻转 = ", _flips(xs), "  y 方向符号翻转 = ", _flips(ys))
	get_tree().quit(0)


## 相邻两帧位移方向的翻转次数：平滑曲线接近 0，抖动会是一大串
func _flips(v: Array[float]) -> int:
	var n := 0
	var prev := 0.0
	for i in range(1, v.size()):
		var d: float = v[i] - v[i - 1]
		if absf(d) < 0.0005:
			continue
		if prev != 0.0 and signf(d) != signf(prev):
			n += 1
		prev = d
	return n


func _frames(n: int) -> void:
	for _i in range(n):
		await get_tree().process_frame


func _key() -> StringName:
	var d = LevelDirector.get("_current_data")
	return d.level_key if d != null else &""
