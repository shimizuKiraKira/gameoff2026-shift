extends Node
## 一周目第三关「睡吧」右格下半的回归探针：
##   · 3.2 / 3.4 右格下半必须是抽屉（不压棕）
##   · 3.3「妈妈在右下角说话」那句期间才压棕（气泡旁边必须是深棕纸色）
##   · 本关全程只用「只有中缝」那张相框（FrameTall），带横档的 FrameSplit 不出现
##
## 两种用法：
##   A) 定格对照（改前 / 改后各拍一张）：
##      godot --path . --resolution 1280x720 res://tools/sleep_rightcell_probe.tscn \
##          -- --pose=32 --dim=0 --frame=tall --tag=32_after
##      --pose=32|33|34  --dim=0|1  --frame=split|tall
##   B) 走真实节拍（点灯之后的 3.2 → 交毛巾 → 3.3 → 3.4），并做像素断言：
##      godot --path . --resolution 1280x720 res://tools/sleep_rightcell_probe.tscn -- --flow
## 图落在 docs/shots/rightcell_<tag>.png；断言点见 PROBE_POINT。

const OUT := "res://docs/shots/"
## 右格下半、柜面左缘之外的空白处：压棕时是纸边深棕，不压时是暖白纸
const PROBE_POINT := Vector2i(700, 430)
const PAPER_RGB := Vector3(93, 73, 63)

var _pose := "32"
var _dim := 1.0
var _frame := "split"
var _tag := "shot"
var _flow := false
var _fail := 0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--pose="):
			_pose = a.substr(7)
		elif a.begins_with("--dim="):
			_dim = float(a.substr(6))
		elif a.begins_with("--frame="):
			_frame = a.substr(8)
		elif a.begins_with("--tag="):
			_tag = a.substr(6)
		elif a == "--flow":
			_flow = true
	DisplayServer.window_set_size(Vector2i(1280, 720))
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_ALWAYS_ON_TOP, true)
	DisplayServer.window_move_to_foreground()
	await get_tree().process_frame
	GameGlobal.wipe_save()
	GameGlobal.begin_new_dream()
	GameGlobal.mark_interact_done(&"mem08b_light")
	if _pose == "34" and not _flow:
		GameGlobal.mark_interact_done(&"mem08b_towel")
	if _pose == "35" and not _flow:
		# 3.5 之后也要确认那块棕真的收掉了（换画面那一帧起它就不该再出现）
		GameGlobal.mark_interact_done(&"mem08b_towel")
		GameGlobal.mark_interact_done(&"mem08b_medicine")
	await LevelDirector.start_game(&"memory_08")
	await _wait(1.8)
	var stage := get_tree().root.find_child("Stage", true, false)
	if stage == null:
		print("probe: 找不到 Stage")
		get_tree().quit()
		return
	if _flow:
		await _run_flow(stage)
	else:
		await _run_pose(stage)
	print("probe: %s  fail=%d" % ["PASS" if _fail == 0 else "FAILED", _fail])
	await get_tree().create_timer(0.3, false).timeout
	get_tree().quit(1 if _fail > 0 else 0)


# ---------------------------------------------------------------- 定格对照

func _run_pose(stage: Node) -> void:
	if _pose == "33":
		_pose_33(stage)
		var tw := create_tween()
		tw.tween_property(stage.get_node("Panels/DimBlock"), "modulate:a", _dim, 1.0) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		await _wait(1.4)
		stage.get_node("Bubbles/Bubble33").hold_open(
				"“Come on, be a good girl and take your medicine. It'll help you get better. Then Mommy'll give you some candy.”")
		await _wait(0.8)
	else:
		(stage.get_node("Panels/DimBlock") as Sprite2D).modulate.a = _dim
	(stage.get_node("FrameSplit") as Sprite2D).visible = _frame == "split"
	(stage.get_node("FrameTall") as Sprite2D).visible = _frame == "tall"
	print("probe: pose=%s dim=%.1f frame=%s" % [_pose, _dim, _frame])
	await _shot("rightcell_" + _tag)


## 3.3 的定格：手撤走、柜面 / 药瓶 / 瓶盖 / 糖浮现、额头上有毛巾
func _pose_33(stage: Node) -> void:
	stage.get_node("Panels/RightHand").modulate.a = 0.0
	stage.get_node("Panels/RightShelf").modulate.a = 1.0
	stage.get_node("Items/Bottle").modulate.a = 1.0
	stage.get_node("Items/BottleCap").modulate.a = 1.0
	stage.get_node("Items/Candy").modulate.a = 1.0
	stage.get_node("Items/TowelFace").modulate.a = 1.0
	var towel := stage.get_parent().get_node_or_null("Interacts/Towel")
	if towel != null and towel.has_method("hide_now"):
		towel.hide_now()


# ---------------------------------------------------------------- 真实节拍

## 3.2 站住 → 把毛巾这一件判完成（景自己会跑 _beat_33）→ 按秒拍：
##   1.6s（药瓶刚露头，左格正在化出手）  3.0s（左格化完、还没说话）
##   4.9s（妈妈那句挂着，棕色满）       8.7s（3.4：棕色退净、抽屉回来）
func _run_flow(stage: Node) -> void:
	_expect("3.2 有中缝框", _frame_shown(stage, "FrameTall") and not _frame_shown(stage, "FrameSplit"))
	_expect_not_brown("3.2 右格下半是抽屉不压棕")
	await _shot("flow_32")

	LevelDirector._on_interact_completed(&"mem08b_towel", &"")
	await _wait(1.6)
	await _shot("flow_33_palm_fade")
	await _wait(1.4)
	await _shot("flow_33_palm_done")
	await _wait(1.9)
	_expect_brown("3.3 妈妈说话时右下角压棕")
	await _shot("flow_33_bubble")
	await _wait(3.8)
	_expect_not_brown("3.4 棕色退净、抽屉回来")
	await _shot("flow_34")


func _frame_shown(stage: Node, name_: String) -> bool:
	var sp := stage.get_node_or_null(name_) as Sprite2D
	return sp != null and sp.visible


func _expect(label: String, ok: bool) -> void:
	if not ok:
		_fail += 1
	print("  %s %s" % ["OK  " if ok else "FAIL", label])


func _expect_brown(label: String) -> void:
	var c := _sample()
	var ok := absf(c.r * 255.0 - PAPER_RGB.x) < 26.0 \
			and absf(c.g * 255.0 - PAPER_RGB.y) < 26.0 \
			and absf(c.b * 255.0 - PAPER_RGB.z) < 26.0
	_expect("%s（(%d,%d,%d)）" % [label, roundi(c.r * 255.0), roundi(c.g * 255.0),
			roundi(c.b * 255.0)], ok)


func _expect_not_brown(label: String) -> void:
	var c := _sample()
	var ok := absf(c.r * 255.0 - PAPER_RGB.x) > 26.0 \
			or absf(c.g * 255.0 - PAPER_RGB.y) > 26.0 \
			or absf(c.b * 255.0 - PAPER_RGB.z) > 26.0
	_expect("%s（(%d,%d,%d)）" % [label, roundi(c.r * 255.0), roundi(c.g * 255.0),
			roundi(c.b * 255.0)], ok)


func _sample() -> Color:
	RenderingServer.force_draw(true, 1.0 / 60.0)
	var img := get_viewport().get_texture().get_image()
	if img == null:
		return Color.BLACK
	return img.get_pixel(PROBE_POINT.x, PROBE_POINT.y)


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec, false).timeout


func _shot(name: String) -> void:
	var box := {"drawn": false}
	_await_draw(box)
	for i in range(60):
		if bool(box["drawn"]):
			break
		await get_tree().create_timer(0.016, false).timeout
	RenderingServer.force_draw(true, 1.0 / 60.0)
	var img := get_viewport().get_texture().get_image()
	if img != null:
		img.save_png(OUT + name + ".png")
	print("shot -> ", name)


func _await_draw(box: Dictionary) -> void:
	await RenderingServer.frame_post_draw
	box["drawn"] = true
