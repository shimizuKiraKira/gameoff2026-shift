extends Node
## 二周目第二关「提示素材」盲拍探针（开发用）。
##   godot --path . --resolution 1280x720 res://tools/ng02_hint_probe.tscn
##
## NG2 开场演出较长，ng_guide_probe 的 20 s 等待上限等不到呼吸机解锁。
## 这里不做断言：进关之后每 4 s 拍一帧、连拍 15 帧（60 s），
## 事后从 docs/shots/ng02_hint_*.png 里人工挑出带箭头 / 虚线圈的帧做验收。

const LEVEL := &"ng_02_fall"

var _entry: Node = null


func _ready() -> void:
	LevelDirector.set_dialogue_auto_advance(true)
	Engine.time_scale = 1.0
	await LevelDirector.ensure_ready()
	GameGlobal.wipe_save()
	GameGlobal._data["cleared_run_1"] = true
	GameGlobal._data["next_run"] = 2
	GameGlobal.begin_new_dream()
	LevelDirector.start_game(LEVEL, 2)
	var spins := 0
	while spins < 400:
		spins += 1
		await get_tree().process_frame
		var e: Node = LevelDirector.get("_current_entry")
		if e != null:
			_entry = e
			break
	if _entry == null:
		printerr("[ng02hint] FAIL 关卡没有装进来")
		get_tree().quit(1)
		return
	await get_tree().create_timer(0.4, false).timeout
	# 已解锁但没做完的交互名 + 步号，方便对着截图读
	for i in range(15):
		await get_tree().create_timer(4.0, false).timeout
		_report()
		await _capture(i)
	print("[ng02hint] DONE")
	get_tree().quit(0)


func _report() -> void:
	var acts: Dictionary = LevelDirector.get("_interacts")
	var names: Array[String] = []
	for id in acts:
		var n: Node = acts[id]
		if bool(n.get("unlocked")) and not bool(n.get("solved")):
			names.append("%s(step=%d)" % [id, int(n.get("_step_i"))])
	print("[ng02hint] unlocked: ", ", ".join(names) if not names.is_empty() else "(none)")


func _capture(idx: int) -> void:
	await get_tree().process_frame
	RenderingServer.force_draw()
	var img := get_viewport().get_texture().get_image()
	if img == null:
		return
	var path := "res://docs/shots/ng02_hint_%02d.png" % idx
	img.save_png(path)
	print("[ng02hint] shot -> ", path)
