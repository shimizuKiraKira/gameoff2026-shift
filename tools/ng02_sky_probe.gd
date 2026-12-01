extends Node
## 二周目第二关「天空格（握手前）」回归探针（开发用，非 headless 才出图）。
##
##   godot --path . --resolution 1280x720 res://tools/ng02_sky_probe.tscn -- --tag=sky
##
## 存档只标到护士 → 直接进 Sky 幕（左格风筝 + 右格主角的手），
## 拍一张整帧 + 一张风筝/线接点特写，并打印线尖与风筝的实机屏幕坐标。

const LEVEL_KEY := &"ng_02_fall"

var _entry: Node = null
var _tag := "sky"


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
		"ng02a_machine": true, "ng02a_nurse": true,
	}
	GameGlobal.save_game()

	LevelDirector.start_game(LEVEL_KEY, 2)
	for i in range(300):
		await get_tree().process_frame
		_entry = LevelDirector.get("_current_entry")
		if _entry != null:
			break
	if _entry == null:
		printerr("[sky] FAIL: 关卡没装进来")
		GameGlobal.restore_wiped_backup()
		get_tree().quit(1)
		return
	await get_tree().create_timer(0.8, false).timeout

	var stage := _entry.get_node("Stage")
	stage.call("_show_only", _entry.get_node("Acts/Sky"))
	var black := _entry.get_node("BlackoutLayer/Black") as ColorRect
	black.color.a = 0.0
	_entry.get_node("Overlay/Bubble").visible = false
	# 提示圈会盖住手，拍图前先停掉
	var hand_hit := _entry.get_node_or_null("Acts/Sky/Interacts/HandHit")
	if hand_hit != null:
		for c in hand_hit.get_children():
			if c is CanvasItem:
				(c as CanvasItem).visible = false

	await get_tree().create_timer(0.5, false).timeout
	var kite2 := _entry.get_node("Acts/Sky/LeftCell/Kite2") as Node2D
	var str_s := kite2.get_node("String") as Sprite2D
	var kite := kite2.get_node("Kite") as Sprite2D
	# 线尖：贴图里最靠上的一点（alpha 包围盒右上）→ 换算成屏幕坐标
	var tip_tex := Vector2(509.0, 7.0)
	var tip := str_s.global_position + tip_tex * str_s.scale
	print("[sky] Kite2=%s  String pos=%s scale=%s  线尖=%s" % [
		kite2.global_position, str_s.global_position, str_s.scale, tip])
	print("[sky] Kite pos=%s scale=%s  贴图=%s" % [
		kite.global_position, kite.scale, kite.texture.resource_path.get_file()])

	await _shot("full")
	await _shot_crop("joint", Rect2i(430, 100, 360, 240))
	GameGlobal.restore_wiped_backup()
	get_tree().quit(0)


func _shot(what: String) -> void:
	await get_tree().process_frame
	RenderingServer.force_draw()
	var img := get_viewport().get_texture().get_image()
	if img == null:
		return
	if img.get_width() != 1280 or img.get_height() != 720:
		img.resize(1280, 720, Image.INTERPOLATE_BILINEAR)
	var path := "res://docs/shots/ng02%s_%s.png" % [_tag, what]
	img.save_png(path)
	print("[sky] shot -> ", path)


func _shot_crop(what: String, r: Rect2i) -> void:
	await get_tree().process_frame
	RenderingServer.force_draw()
	var img := get_viewport().get_texture().get_image()
	if img == null:
		return
	if img.get_width() != 1280 or img.get_height() != 720:
		img.resize(1280, 720, Image.INTERPOLATE_BILINEAR)
	var crop := img.get_region(r)
	crop.resize(r.size.x * 3, r.size.y * 3, Image.INTERPOLATE_NEAREST)
	var path := "res://docs/shots/ng02%s_%s.png" % [_tag, what]
	crop.save_png(path)
	print("[sky] shot -> ", path)
