extends Node
## 二周目第二关「握手格左侧气泡」素材探针（开发用，非 headless 才出图）。
##
##   godot --path . --resolution 1280x720 res://tools/ng02_bubble_probe.tscn -- --tag=x
##
## 只摆天空格 + 走场景自己的 _place_for_save() 取气泡样式，把第三句握手台词
## 定格拍下来，用来比对气泡贴图清晰度。拍完整帧 + 气泡特写（3× nearest）。

const LEVEL_KEY := &"ng_02_fall"
const LINE := "So keep fighting, baby... please don't give up..."

var _entry: Node = null
var _tag := "bubble"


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
		printerr("[ng02-bubble] FAIL: 关卡没装进来")
		GameGlobal.restore_wiped_backup()
		get_tree().quit(1)
		return
	await get_tree().create_timer(0.6, false).timeout

	var stage := _entry.get_node("Stage")
	stage.call("_place_for_save")
	var black := _entry.get_node("BlackoutLayer/Black") as ColorRect
	black.color.a = 0.0
	var bubble := _entry.get_node("Overlay/Bubble")
	bubble.visible = true
	bubble.modulate.a = 1.0
	bubble.call("show_static", Loc.t(LINE))

	var art: Sprite2D = bubble.get("_art") as Sprite2D
	print("[ng02-bubble] tex=%s box=%s" % [
		art.texture.resource_path.get_file() if art != null and art.texture != null else "-",
		bubble.get("_box")])

	await _shot("full")
	await _shot_crop("crop", Rect2i(150, 390, 448, 256))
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
	var path := "res://docs/shots/ng02_bubble_%s_%s.png" % [_tag, what]
	img.save_png(path)
	print("[ng02-bubble] shot -> ", path)


func _shot_crop(what: String, r: Rect2i) -> void:
	await get_tree().process_frame
	RenderingServer.force_draw()
	var img := get_viewport().get_texture().get_image()
	if img == null:
		return
	if img.get_width() != 1280 or img.get_height() != 720:
		img.resize(1280, 720, Image.INTERPOLATE_BILINEAR)
	var crop := img.get_region(r)
	crop.resize(r.size.x * 2, r.size.y * 2, Image.INTERPOLATE_NEAREST)
	var path := "res://docs/shots/ng02_bubble_%s_%s.png" % [_tag, what]
	crop.save_png(path)
	print("[ng02-bubble] shot -> ", path)
