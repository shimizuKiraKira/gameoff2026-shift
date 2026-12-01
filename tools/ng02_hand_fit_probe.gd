extends Node
## NG2 握手格贴合探针：分别定格「右格握住」与「滑到左格」两态，
## 量爸爸手最左墨线到洞口左沿的缝隙，并出全帧 + 格子特写。
##
##   godot --path . --resolution 1280x720 res://tools/ng02_hand_fit_probe.tscn -- --tag=x

const LEVEL_KEY := &"ng_02_fall"
const CELL_L_X := 43.0
const CELL_R_X := 755.0
const HAND_INK_MIN_X := 8.0  # IMG_2724 alpha/墨线实测最左列

var _tag := "fit"
var _entry: Node = null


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
		printerr("[ng02-hand] FAIL: 关卡没装进来")
		GameGlobal.restore_wiped_backup()
		get_tree().quit(1)
		return
	await get_tree().create_timer(0.6, false).timeout

	var stage := _entry.get_node("Stage")
	var black := _entry.get_node("BlackoutLayer/Black") as ColorRect
	black.color.a = 0.0
	var bubble := _entry.get_node("Overlay/Bubble")
	bubble.visible = false

	# 状态 A：天空幕，点手之后的「握住」稿，停在右格
	stage.call("_place_for_save")
	await get_tree().process_frame
	var held: Sprite2D = _entry.get_node("Acts/Sky/RightCell/HandArtHeld")
	_report("right", held, CELL_R_X)
	await _shot("right")
	await _crop("right_cell", Rect2i(755, 33, 493, 650))

	# 状态 B：柜子幕，手格已经滑到左格
	GameGlobal._data["completed_ng"]["ng02a_hand"] = true
	GameGlobal.save_game()
	stage.call("_place_for_save")
	await get_tree().process_frame
	var slid: Sprite2D = _entry.get_node("Acts/Cabinet/Slider/HandCell/Art")
	_report("left", slid, CELL_L_X)
	await _shot("left")
	await _crop("left_cell", Rect2i(43, 33, 675, 650))

	GameGlobal.restore_wiped_backup()
	get_tree().quit(0)


func _report(where: String, art: Sprite2D, cell_x: float) -> void:
	if art == null or art.texture == null:
		printerr("[ng02-hand] FAIL: %s 没有手稿" % where)
		return
	var ink_x := art.global_position.x + HAND_INK_MIN_X * art.scale.x
	var gap := ink_x - cell_x
	var w := art.texture.get_width() * art.scale.x
	var h := art.texture.get_height() * art.scale.y
	print("[ng02-hand] %s pos=%s scale=%s size=%.1fx%.1f ink_x=%.1f cell_x=%.1f gap=%.2fpx" % [
		where, art.global_position, art.scale, w, h, ink_x, cell_x, gap])


func _shot(what: String) -> void:
	await get_tree().process_frame
	RenderingServer.force_draw()
	var img := get_viewport().get_texture().get_image()
	if img == null:
		return
	if img.get_width() != 1280 or img.get_height() != 720:
		img.resize(1280, 720, Image.INTERPOLATE_BILINEAR)
	var path := "res://docs/shots/ng02_hand_fit_%s_%s.png" % [_tag, what]
	img.save_png(path)
	print("[ng02-hand] shot -> ", path)


func _crop(what: String, r: Rect2i) -> void:
	await get_tree().process_frame
	RenderingServer.force_draw()
	var img := get_viewport().get_texture().get_image()
	if img == null:
		return
	if img.get_width() != 1280 or img.get_height() != 720:
		img.resize(1280, 720, Image.INTERPOLATE_BILINEAR)
	var crop := img.get_region(r)
	var path := "res://docs/shots/ng02_hand_fit_%s_%s.png" % [_tag, what]
	crop.save_png(path)
	print("[ng02-hand] shot -> ", path)
