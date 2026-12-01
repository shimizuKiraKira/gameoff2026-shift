extends Node
## 二周目第二关「开场窗格」风筝线接点探针（开发用，非 headless 才出图）。
##
##   godot --path . --resolution 1280x720 res://tools/ng02_window_probe.tscn -- --tag=kite
##
## 拍四张：w0_first（开场第一帧，先冻结抖动）/ w1_shake（抖动中）/
## w2_break（断线交接那一帧）/ w3_fly（风筝带线上半截飞走）。
## 同时打印「线尖」与「燕尾接触点」的实机全局坐标和间距，0 才算接上。

const LEVEL_KEY := &"ng_02_fall"
## 与 ng_autumn_stage.gd 里的同名常量保持一致。
const STRING_TIP_TEX := Vector2(509.0, 7.0)  # IMG_2711 / IMG_2712 线尖（alpha bbox 右上）
const KITE_TAIL_TEX := Vector2(100.0, 170.0) # IMG_2697 燕尾下缘稍内侧

var _entry: Node = null
var _tag := "kite"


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
	GameGlobal.save_game()
	LevelDirector.start_game(LEVEL_KEY, 2)

	for i in range(300):
		await get_tree().process_frame
		_entry = LevelDirector.get("_current_entry")
		if _entry != null:
			break
	if _entry == null:
		printerr("[win] FAIL: 关卡没装进来")
		GameGlobal.restore_wiped_backup()
		get_tree().quit(1)
		return

	var stage := _entry.get_node("Stage")
	var black := _entry.get_node("BlackoutLayer/Black") as ColorRect
	_entry.get_node("Overlay/Bubble").visible = false
	stage.call("_show_only", _entry.get_node("Acts/Window"))
	# 全局转场幕布在关卡刚装进来时还是不透明的；第一帧特写要先把它掀掉，
	# 否则拍到的是纯黑，看不到接点本身。
	var transition: Object = LevelDirector.get("_transition")
	if transition != null:
		transition.call("_kill")
		transition.call("set_alpha", 0.0)

	# ---- 第一帧：把抖动与转场冻住，只看"生成出来时"的接点 ----
	stage.set_process(false)
	var root := _entry.get_node("Acts/Window/KiteRoot") as Node2D
	root.position = Vector2(612.0, 256.0)
	root.rotation = 0.0
	black.color.a = 0.0
	await get_tree().process_frame
	_report("w0_first", "Acts/Window/KiteRoot")
	await _shot("w0_first")
	await _shot_crop("w0_first_joint")

	# ---- 抖动中 ----
	stage.set_process(true)
	await _wait(1.4)
	_report("w1_shake", "Acts/Window/KiteRoot")
	await _shot("w1_shake")

	# ---- 断线交接 + 飞走 ----
	var fly := _entry.get_node("Acts/Window/KiteFly") as Node2D
	for i in range(300):
		if fly.visible:
			break
		await _wait(0.05)
	await get_tree().process_frame
	_report("w2_break", "Acts/Window/KiteFly")
	await _shot("w2_break")
	await _wait(0.7)
	_report("w3_fly", "Acts/Window/KiteFly")
	await _shot("w3_fly")

	GameGlobal.restore_wiped_backup()
	print("[win] DONE")
	get_tree().quit(0)


func _report(label: String, root_path: String) -> void:
	if _entry == null:
		return
	var root := _entry.get_node(root_path) as Node2D
	var string_sprite := root.get_node("String") as Sprite2D
	var kite_sprite: Sprite2D = null
	if root.name == "KiteFly":
		kite_sprite = root.get_node("Art") as Sprite2D
	else:
		kite_sprite = root.get_node("Kite") as Sprite2D
	var tip := string_sprite.to_global(STRING_TIP_TEX)
	var anchor := kite_sprite.to_global(KITE_TAIL_TEX)
	print("[win] %-8s root=%s rot=%.4f 线尖=%s 燕尾接点=%s 间距=%.3fpx" % [
		label, root.global_position, root.global_rotation, tip, anchor,
		tip.distance_to(anchor)])


func _wait(sec: float) -> void:
	if sec > 0.0:
		await get_tree().create_timer(sec, false).timeout


func _shot(what: String) -> void:
	await get_tree().process_frame
	RenderingServer.force_draw()
	var img := get_viewport().get_texture().get_image()
	if img == null:
		print("[win] headless，跳过 ", what)
		return
	if img.get_width() != 1280 or img.get_height() != 720:
		img.resize(1280, 720, Image.INTERPOLATE_BILINEAR)
	var path := "res://docs/shots/ng02%s_%s.png" % [_tag, what]
	img.save_png(path)
	print("[win] shot -> ", path)


func _shot_crop(what: String) -> void:
	await get_tree().process_frame
	RenderingServer.force_draw()
	var img := get_viewport().get_texture().get_image()
	if img == null:
		return
	if img.get_width() != 1280 or img.get_height() != 720:
		img.resize(1280, 720, Image.INTERPOLATE_BILINEAR)
	var r := Rect2i(930, 150, 260, 220)
	var crop := img.get_region(r)
	crop.resize(r.size.x * 3, r.size.y * 3, Image.INTERPOLATE_NEAREST)
	var path := "res://docs/shots/ng02%s_%s.png" % [_tag, what]
	crop.save_png(path)
	print("[win] shot -> ", path)
