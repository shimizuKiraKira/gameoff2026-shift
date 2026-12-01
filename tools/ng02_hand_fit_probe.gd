extends Node
## NG2 握手格贴合探针：分别定格「右格握住」与「滑到左格」两态，出全帧 + 格子特写，
## 并断言：边框绝对层高于手稿；新稿 IMG_2738 的**四条硬断口全部落在框条底下**
## （右格：左断口进中缝、上/下断口进上下框、右断口进右框；左格：四条同理）。
##
##   godot --path . --resolution 1280x720 res://tools/ng02_hand_fit_probe.tscn -- --tag=x

const LEVEL_KEY := &"ng_02_fall"
## IMG_2699 洞口实测：左格 42..718、右格 754..1248；中缝墨条 719..753（Seam 710..767）；
## 左框 0..41、右框 1249..1279；上下框 0..31 / 684..719。
const LEFT_HOLE := Rect2(42, 32, 676, 652)
const RIGHT_HOLE := Rect2(754, 32, 495, 652)

var _tag := "fit"
var _entry: Node = null
var _fails := 0
## --slide：额外拍手格「滑到左格」过程中的中间帧（看缩放/位移是否同步、有没有露缝）
var _slide := false


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			_tag = a.substr(6)
		elif a == "--slide":
			_slide = true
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
	_report("right", held)
	await _shot("right")
	await _crop("right_cell", Rect2i(754, 32, 495, 652))

	# 状态 B：柜子幕，手格已经滑到左格
	GameGlobal._data["completed_ng"]["ng02a_hand"] = true
	GameGlobal.save_game()
	stage.call("_place_for_save")
	await get_tree().process_frame
	var slid: Sprite2D = _entry.get_node("Acts/Cabinet/Slider/HandCell/Art")
	_report("left", slid)
	await _shot("left")
	await _crop("left_cell", Rect2i(42, 32, 676, 652))

	_check_layers(held, slid)
	_check_edges(held, "right")
	_check_edges(slid, "left")

	if _slide:
		# 滑动中间帧：手格从右格滑向左格，手稿同时 0.7423 → 0.98406 放大，
		# 与底图拉伸同曲线。拍 0.6s 那一帧看有没有错位/露缝。
		stage.call("_slide_to_cabinet")
		await get_tree().create_timer(0.6, false).timeout
		await _shot("slide_mid")
		await get_tree().create_timer(0.4, false).timeout
		await _shot("slide_1s")
		await get_tree().create_timer(0.5, false).timeout
		await _shot("slide_end")

	GameGlobal.restore_wiped_backup()
	print("[ng02-hand] %s fail=%d" % ["PASS" if _fails == 0 else "FAIL", _fails])
	get_tree().quit(1 if _fails > 0 else 0)


## 边框必须在手稿之上：两者都用绝对 z，Frame >= 200 > 手稿 0。
func _check_layers(held: Sprite2D, slid: Sprite2D) -> void:
	for pair in [["Sky/Frame", _entry.get_node("Acts/Sky/Frame"), held],
			["Cabinet/Frame", _entry.get_node("Acts/Cabinet/Frame"), slid]]:
		var frame := pair[1] as Sprite2D
		var art := pair[2] as Sprite2D
		if frame == null or art == null:
			_fail("图层节点缺失")
			continue
		var ok := (not frame.z_as_relative) and (not art.z_as_relative) \
				and frame.z_index > art.z_index
		print("[ng02-hand] layer %s frame_z=%d(abs) > art_z=%d(abs) -> %s" % [
			pair[0], frame.z_index, art.z_index, "OK" if ok else "FAIL"])
		if not ok:
			_fail("边框图层未压住手稿: " + String(pair[0]))


## 硬规则：边框在洞口是透明的，z 再高也遮不到；唯一可靠的"不穿帮"是让素材的
## 四条硬断口（左缘 y513..732、顶边 x469..689、底边 x143..400、右缘 y0..14）
## 全部压在**不透明**框条下面。断口一旦落进洞口，就会在画面上看到刀口。
func _check_edges(art: Sprite2D, where: String) -> void:
	if art == null or art.texture == null:
		_fail("手稿节点缺失: " + where)
		return
	var w := art.texture.get_width() * art.scale.x
	var h := art.texture.get_height() * art.scale.y
	var l := art.global_position.x
	var t := art.global_position.y
	var r := l + w
	var b := t + h
	if where == "right":
		_expect(l >= 710.0 and l <= 767.0,
				"右格·左断口落在中缝墨条/Seam 下（x=%.1f）" % l, where)
		_expect(t <= 31.0, "右格·上断口压进顶框（y=%.1f）" % t, where)
		_expect(b >= 683.5, "右格·下断口压进底框（y=%.1f）" % b, where)
		_expect(r >= 1250.0 and r <= 1290.0,
				"右格·右断口压进右框（x=%.1f）" % r, where)
	else:
		_expect(l >= 0.0 and l <= 41.0, "左格·左断口压进左框（x=%.1f）" % l, where)
		_expect(t <= 31.0, "左格·上断口藏在顶框下（y=%.1f）" % t, where)
		_expect(b >= 683.5, "左格·下断口压进底框（y=%.1f）" % b, where)
		_expect(r >= 720.0, "左格·右断口埋进中缝（x=%.1f）" % r, where)


func _expect(ok: bool, msg: String, where: String) -> void:
	print("[ng02-hand] edge %s -> %s" % [msg, "OK" if ok else "FAIL"])
	if not ok:
		_fail("断口露在洞口里: %s / %s" % [where, msg])


func _fail(msg: String) -> void:
	_fails += 1
	printerr("[ng02-hand] FAIL: ", msg)


func _report(where: String, art: Sprite2D) -> void:
	if art == null or art.texture == null:
		printerr("[ng02-hand] FAIL: %s 没有手稿" % where)
		return
	var w := art.texture.get_width() * art.scale.x
	var h := art.texture.get_height() * art.scale.y
	print("[ng02-hand] %s pos=%s scale=%s tex=%dx%d 显示矩形 x%.1f..%.1f y%.1f..%.1f" % [
		where, art.global_position, art.scale,
		art.texture.get_width(), art.texture.get_height(),
		art.global_position.x, art.global_position.x + w,
		art.global_position.y, art.global_position.y + h])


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
