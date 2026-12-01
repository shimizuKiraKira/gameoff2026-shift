extends "res://tools/ng_probe.gd"
## 只复现玩家那一个手势：看见红色虚线圈 → 按住血氧夹 → 一次拖到圈心 → 松手。
##
##   godot --path . --resolution 1280x720 res://tools/ng_oxi_drag_probe.tscn -- --tag=before
##   godot --path . --resolution 1280x720 res://tools/ng_oxi_drag_probe.tscn -- --tag=after
##
## 它故意不先「点夹口」：玩家看到的引导只有圈和箭头，没有「先点一下」的提示。
## 探针把这一步做完之后的 step / solved / 本体坐标打出来，用来回归
## 「拖到指尖就该成功、然后继续」这条要求。

var _tag := "before"


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			_tag = a.substr(6)
	LevelDirector.set_dialogue_auto_advance(true)
	Engine.time_scale = 1.0
	await LevelDirector.ensure_ready()

	GameGlobal.wipe_save()
	GameGlobal._data["cleared_run_1"] = true
	GameGlobal._data["next_run"] = 2
	GameGlobal.begin_new_dream()

	LevelDirector.start_game(LEVEL_KEY, 2)
	await _wait_level()
	await _settle(1.6)

	# 老老实实走完八音盒和毛巾，不跳关：跳关会进读档分支，景摆得不对。
	await _musicbox()
	await _towel()
	await _single_drag()
	_restore_save_backup()
	get_tree().quit(0)


## 窗口被压住时 frame_post_draw 不发，不强制画一张就会一批图全是同一帧。
func _capture(name: String) -> void:
	await get_tree().process_frame
	RenderingServer.force_draw()
	var img := get_viewport().get_texture().get_image()
	if img == null:
		print("[oxi] headless，跳过 ", name)
		return
	var path := "res://docs/shots/%s.png" % name
	img.save_png(path)
	print("[oxi] shot -> ", path)


func _single_drag() -> void:
	var it := await _until(&"ng01_oximeter")
	if it == null:
		_fail("血氧夹没有解锁")
		return
	# 切幕的黑彻底退干净再动手
	await _settle(1.6)
	var finger: Node2D = _entry.get_node("Acts/Arm/Targets/Finger")
	var body: Node2D = it.get("_body")
	print("[oxi] tag=", _tag, " before step=", int(it.get("_step_i")),
			" unlocked=", bool(it.get("unlocked")),
			" body=", body.position, " finger=", finger.global_position)
	await _capture("oxi_drag_%s_0_guide" % _tag)

	# 玩家的手势：从夹子按下去，一路拖到红色圈心，松手。就这一下。
	# 中途先不松手，拍一张「本体正好停在落点」；松手后夹子会被藏掉、
	# 换成烤进底图的那一只 —— 这两帧必须重合，差几像素就会看到夹子跳。
	var seat: Vector2 = finger.global_position + (it.get("land_offset") as Vector2)
	var from: Vector2 = it.hint_center()
	_press(from)
	await get_tree().process_frame
	for i in range(1, 21):
		_move(from.lerp(seat, float(i) / 20.0))
		await get_tree().process_frame
	await _capture("oxi_drag_%s_1_inslot" % _tag)
	_release(seat)
	await get_tree().process_frame
	# 换图现在包在一次「失焦 → 换图 → 对焦」里（0.20 起糊，0.26 到峰值换图，
	# 再用 0.62 对回来）。三张图各拍一段：正在糊、刚换完、对完焦。
	await _settle(0.34)
	await _capture("oxi_drag_%s_2_blur" % _tag)
	await _settle(0.16)
	await _capture("oxi_drag_%s_2_swap" % _tag)
	await _settle(0.72)
	print("[oxi] tag=", _tag, " after  step=", int(it.get("_step_i")),
			" solved=", bool(it.get("solved")),
			" body=", body.position,
			" clip_visible=", (it.get("_body") as CanvasItem).visible,
			" blur=", LevelDirector.filter_blur(),
			" banner=", (_entry.get_node("Acts/Arm/Banner") as Sprite2D).texture.resource_path.get_file())
	await _capture("oxi_drag_%s_2_settled" % _tag)

	# 再等一会儿看会不会自己「继续」：手放下 → 奶奶俯身扶手的画稿浮现（自动演出）
	await _settle(8.0)
	var stage: Node = _entry.get_node_or_null("Stage")
	var nana: CanvasItem = _entry.get_node_or_null("Acts/Arm/NanaArm") as CanvasItem
	print("[oxi] tag=", _tag, " later step=", int(it.get("_step_i")),
			" solved=", bool(it.get("solved")),
			" nana_a=", (nana.modulate.a if nana != null else -1.0),
			" busy=", (bool(stage.get("_busy")) if stage != null else false))
	await _capture("oxi_drag_%s_3_later" % _tag)
