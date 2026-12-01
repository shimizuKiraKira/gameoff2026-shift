extends Node
## 第二关 2.4 / 2.5 那一场（低头掉眼泪 → 掌心里的糖）的逐拍探针（开发用）。
##   godot --path . --resolution 1280x720 res://tools/cry_probe.tscn
##
## 它只验三件容易被后来的改动碰坏的事：
##   1. 眼泪的模糊真的按「满 → 清晰 → 稍模糊 → 来回」走（逐帧读全局滤镜的值）
##   2. 哭满 5 秒之后框才平静、爸爸的手才进来、糖才可点；
##      手和糖共用同一条入场位移与透明度（不许手先到、糖后冒）
##   3. 点掉糖 → 糖消失 → 台词念完 → 白光切到风筝飞走那一镜
##
## 关键帧写进 docs/shots/cry_*.png / kite_away_*.png。

const LEVEL_KEY := &"memory_07_cry"
const NEXT_KEY := &"memory_07_kite_away"

var _stage: Node = null
var _box: Node = null
var _entry: Node = null
var _lang_before: String = ""


func _ready() -> void:
	LevelDirector.set_dialogue_auto_advance(true)
	Engine.time_scale = 1.0
	# 探针改语言会写进玩家的偏好文件 —— 记下原值，跑完还回去
	_lang_before = Settings.language
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--lang="):
			Settings.set_language(a.substr(7))
	await LevelDirector.ensure_ready()

	GameGlobal.wipe_save()
	GameGlobal.begin_new_dream()

	LevelDirector.start_game(LEVEL_KEY, 1)
	await _wait_level()
	_stage = _entry.get_node_or_null("Stage")
	_box = _entry.get_node_or_null("BoxLayer/Box")
	if _stage == null or _box == null:
		_fail("这一关没有 Stage 或画面内对话框")
		return
	print("[cry] order=", LevelDirector._current_data.interact_order,
			" comic=", LevelDirector._current_data.comic_list().size())
	# 这一场（掉眼泪 / 给糖）用的是交互5 那套细墨线白框，别被改回天蓝 / 棕色
	var frame: Node = get_tree().root.get_node_or_null("GameFrame")
	_expect(frame != null and bool(frame.get_node("SketchPaper5").visible),
			"掉眼泪那一场应该用细墨线白框（frame_style 5）", 0.0)

	# 图层透视：自己的双手压在最前，头帘居中，爸爸的手在最下（糖夹在中间）
	var arms := _entry.get_node_or_null("Body/Arms") as Sprite2D
	var hair := _entry.get_node_or_null("Body/Hair") as Sprite2D
	var dad := _entry.get_node_or_null("Body/DadHand") as Sprite2D
	var candy_layer := _entry.get_node_or_null("Body/Candy") as Node2D
	_expect(arms != null and hair != null and dad != null and candy_layer != null,
			"四个画面层应该都在", 0.0)
	_expect(arms.z_index > hair.z_index and hair.z_index > candy_layer.z_index \
			and candy_layer.z_index > dad.z_index,
			"图层应是 前景双手 > 刘海 > 糖 > 爸爸的手",
			float(arms.z_index - dad.z_index))
	var cry_bg := _entry.get_node_or_null("Bg") as Sprite2D
	_expect(cry_bg != null and cry_bg.visible and cry_bg.texture != null \
			and String(cry_bg.texture.resource_path).ends_with("bg_cry.png"),
			"背景图片应该仍然是 bg_cry.png 且保持可见", 0.0)

	# ① 完全模糊；糖糖哭腔这一句用不规则气泡框
	await _at(0.55)
	var blur_full: float = _stage.call("blur_now")
	await _capture("cry_01_blur_full")
	_expect(blur_full > 3.4, "开场应该完全糊住", blur_full)
	_expect(bool(_box.get("bubble_shape")), "哭腔那句应该是不规则气泡框", 0.0)

	# ② 清晰
	await _at(2.30)
	var blur_clear: float = _stage.call("blur_now")
	await _capture("cry_02_clear")
	_expect(blur_clear < 0.06, "两秒后应该对上了焦", blur_clear)

	# ③ 稍微模糊
	await _at(4.30)
	var blur_soft: float = _stage.call("blur_now")
	await _capture("cry_03_soft")
	_expect(blur_soft > 0.7 and blur_soft < 1.9, "第四秒应该是「稍微模糊」", blur_soft)

	# ④ 哭满 5 秒 → 平静；手和糖同时从刘海后面出来
	#    先逐帧看完整个进场（5.35 → 6.95），糖不许比手晚、也不许不同一条透明度
	await _at(5.35)
	var candy_node := _entry.get_node_or_null("Body/Candy") as Node2D
	var dad_hand := _entry.get_node_or_null("Body/DadHand") as Sprite2D
	_expect(candy_node != null and dad_hand != null, "糖和爸爸的手应该都在", 0.0)
	var candy_late: float = 0.0
	var alpha_gap: float = 0.0
	var offset_gap: float = 0.0
	var first_alpha: float = -1.0
	var shot_in: bool = false
	while float(_stage.call("clock")) < 6.95:
		if not shot_in and float(_stage.call("clock")) >= 5.95:
			shot_in = true
			await _capture("cry_045_candy_in")
		var ha: float = dad_hand.modulate.a
		var ca: float = candy_node.modulate.a
		if ha > 0.02 and not candy_node.visible:
			candy_late = maxf(candy_late, ha)
		if candy_node.visible:
			if first_alpha < 0.0:
				first_alpha = ha
			alpha_gap = maxf(alpha_gap, absf(ca - ha))
			var hand_off: Vector2 = dad_hand.position - Vector2(640, 360)
			var candy_off: Vector2 = candy_node.position - Vector2(627, 238)
			offset_gap = maxf(offset_gap, hand_off.distance_to(candy_off))
		await get_tree().process_frame
	_expect(candy_late < 0.02, "手一出来糖就得在场，不能手先到、糖后冒", candy_late)
	_expect(alpha_gap < 0.03, "糖和手应该共用同一条透明度", alpha_gap)
	_expect(offset_gap < 0.5, "糖应该一直贴在掌心，跟手同一个位移", offset_gap)
	print("[cry] hand+candy first alpha=", snappedf(first_alpha, 0.01),
			" alpha_gap=", snappedf(alpha_gap, 0.001),
			" offset_gap=", snappedf(offset_gap, 0.001))
	var wave: float = _stage.call("box_wave")
	var phase: int = _stage.call("phase")
	await _capture("cry_04_calm")
	_expect(phase >= 1, "5 秒之后应该进到「爸爸」那一拍", float(phase))
	_expect(wave < 0.45, "框应该已经平静下来", wave)
	_expect(not bool(_box.get("bubble_shape")),
			"爸爸开口起应该换回规整圆角框", 0.0)
	var blur_calm: float = _stage.call("blur_now")
	_expect(blur_calm < 0.35, "不哭了，模糊应该退干净", blur_calm)

	# ⑤ 爸爸的手伸进来、糖可点
	await _at(10.70)
	await _capture("cry_05_candy")
	var candy := _interact(&"mem07_candy")
	if candy == null:
		_fail("找不到糖")
		return
	_expect(bool(candy.get("unlocked")), "第三句之后糖应该可点", 0.0)
	var candy_item := candy.get_node_or_null("Item") as Sprite2D
	_expect(candy_item != null and candy_item.texture != null \
			and candy_item.scale.x > 0.9,
			"掌心里的糖应该按示意图放到原尺寸（不是 0.28 的小糖）",
			candy_item.scale.x if candy_item != null else 0.0)
	_expect(candy.position.distance_to(Vector2(627, 238)) < 3.0,
			"糖应该落在掌心偏上的 (627,238)", candy.position.y)
	_expect(float(candy.get("hit_radius")) >= 200.0,
			"糖放大后点击半径也要跟着放大", float(candy.get("hit_radius")))
	# 到这一拍入场动画已经走完、头帘也抬回来了，才验静态摆位
	_expect(dad.position.distance_to(Vector2(640, 360)) < 2.0 \
			and is_equal_approx(dad.scale.x, 1.0),
			"爸爸的手应该整幅对齐、置于画面正中央", dad.position.x)
	_expect(arms.position.length() < 0.01 and hair.position.length() < 0.5,
			"前景双手与刘海应该和 1280×720 画布同原点", hair.position.y)
	print("[cry] candy center=", candy.call("hint_center"),
			" visible=", candy.visible)

	# ⑥ 点掉糖
	var at: Vector2 = candy.call("hint_center")
	await _click(at)
	await _settle(0.55)
	await _capture("cry_06_taken")
	var item := candy.get_node_or_null("Item") as Sprite2D
	_expect(item != null and item.modulate.a < 0.15, "糖点完应该没了", 0.0)

	# ⑦ 台词念完 → 白转场 → 风筝那一镜
	await _wait_level_key(NEXT_KEY, 30.0)
	if _entry == null:
		_fail("没有切到风筝飞走那一镜")
		return
	# 这一镜的画面换回 10/28 那套现成 CG 美术，别被后面的重写又改回白纸线稿
	var sky := _entry.get_node_or_null("Shake/Sky") as Sprite2D
	var kite := _entry.get_node_or_null("Shake/Kite") as Sprite2D
	_expect(sky != null and sky.texture != null
			and String(sky.texture.resource_path).ends_with("cg_sky.png"),
			"风筝飞走应该用原先做好的蓝天板", 0.0)
	_expect(kite != null and kite.texture != null
			and String(kite.texture.resource_path).ends_with("cg_kite.png"),
			"风筝飞走应该用原先做好的燕子风筝特写", 0.0)
	_expect(_entry.get_node_or_null("Paper") == null
			and _entry.get_node_or_null("Shake/CloudL") == null,
			"白纸 + kc 线稿云那一版应该已经撤掉", 0.0)
	_expect(frame != null and bool(frame.get_node("SketchSky").visible),
			"风筝飞走这一镜也该是天蓝画框", 0.0)
	# 云朵图层：直接复用交互 2 给的 kc_cloud.PNG，主层在天空与风筝之间，
	# 另有一层薄云压在风筝前面、阵风时淡入
	var clouds := _entry.get_node_or_null("Shake/Clouds") as Sprite2D
	var veil := _entry.get_node_or_null("Shake/CloudVeil") as Sprite2D
	_expect(clouds != null and clouds.texture != null \
			and String(clouds.texture.resource_path).ends_with("kc_cloud.png"),
			"风筝飞走这一镜应该叠上交互2给的云朵图层", 0.0)
	_expect(clouds != null and sky != null and kite != null \
			and clouds.z_index > sky.z_index and clouds.z_index < kite.z_index,
			"主云层应该压在天空板之上、风筝之下", 0.0)
	_expect(veil != null and kite != null and veil.z_index > kite.z_index,
			"阵风时该有一层薄云从风筝前面掠过", 0.0)
	# 这一镜的跟拍镜头 + 左下角云朵贴图框 + 「装好就起飞」的时间轴
	var cg_cam := _entry.get_node_or_null("Camera2D") as Camera2D
	var cg_box := _entry.get_node_or_null("BoxLayer/Box")
	_expect(cg_cam != null and cg_cam.zoom.x > 1.0,
			"这一镜应该有一只推近的特写镜头",
			cg_cam.zoom.x if cg_cam != null else 0.0)
	_expect(cg_box != null and bool(cg_box.get("bubble_shape")) \
			and cg_box.get("bubble_texture") != null,
			"左下角应该复用图1的云朵贴图框，不是常规圆角对话框", 0.0)
	_expect(float(_entry.get("_t")) > 0.0,
			"时间轴应该从场景装好就起跑（不等白幕退干净）",
			float(_entry.get("_t")))
	# 阵风之后镜头要撒手，但风筝得被卷得更远、缩得更小、姿态更不稳
	_expect(float(_entry.get("cam_follow_gust")) < float(_entry.get("cam_follow")),
			"阵风之后镜头应该基本放弃跟拍",
			float(_entry.get("cam_follow_gust")))
	await _settle(0.6)
	await _capture("kite_away_01")
	if _entry.has_method("seek"):
		_entry.call("seek", 3.20)
		await _settle(0.15)
		await _capture("kite_away_02")
		var cam_mid: Vector2 = cg_cam.position if cg_cam != null else Vector2.ZERO
		var s_pre: float = kite.scale.x if kite != null else 0.0
		var pos_pre: Vector2 = kite.position if kite != null else Vector2.ZERO
		var cloud_x_pre: float = clouds.position.x if clouds != null else 0.0
		var veil_a_pre: float = veil.modulate.a if veil != null else 0.0

		_entry.call("seek", 5.60)
		await _settle(0.15)
		await _capture("kite_away_03")
		var s_mid: float = kite.scale.x if kite != null else 0.0

		_entry.call("seek", 7.20)
		await _settle(0.15)
		await _capture("kite_away_04")
		var s_far: float = kite.scale.x if kite != null else 0.0
		var pos_far: Vector2 = kite.position if kite != null else Vector2.ZERO

		_expect(s_pre > s_mid and s_mid > s_far and s_far < 0.45,
				"风筝应该被越吹越远、一点点变小", s_far)
		_expect(pos_far.distance_to(pos_pre) > 420.0,
				"阵风应该把风筝卷出去一大段", pos_far.distance_to(pos_pre))
		if clouds != null:
			_expect(cloud_x_pre - clouds.position.x > 150.0,
					"云层应该跟着阵风一起被吹走", cloud_x_pre - clouds.position.x)
		if veil != null:
			_expect(veil.modulate.a > veil_a_pre + 0.15,
					"近云应该在阵风里淡入、从风筝前面掠过", veil.modulate.a)
		if cg_cam != null:
			var cam_move: float = cam_mid.distance_to(cg_cam.position)
			_expect(cam_move > 100.0 \
					and pos_far.distance_to(pos_pre) > cam_move * 1.15,
					"镜头跟一段就撒手，风筝跑得比镜头快", cam_move)

		# ⑤ 切关前的空镜：8.30 已过 T_VANISH(7.90)，离 DURATION(8.60) 还有 0.3s。
		#    风筝要透明且连节点都不再绘制，断线也会跟着 _draw() 一起停掉。
		_entry.call("seek", 8.30)
		await _settle(0.15)
		await _capture("kite_away_05")
		if kite != null:
			_expect(kite.modulate.a <= 0.01 and not kite.visible,
					"切关前风筝应该已经彻底消失，不能留在屏幕上", kite.modulate.a)
			_entry.call("seek", 8.60)
			_expect(kite.modulate.a <= 0.01 and not kite.visible,
					"到 finish() 那一刻也不能有风筝被白幕带进下一关", kite.modulate.a)
	print("[cry] DONE")
	_restore_save_backup()
	get_tree().quit(0)


# ---------------------------------------------------------------- 工具



func _expect(ok: bool, what: String, value: float) -> void:
	if ok:
		print("[cry] ok   ", what, "  (", snappedf(value, 0.01), ")")
	else:
		printerr("[cry] FAIL: ", what, "  (", snappedf(value, 0.01), ")")
		get_tree().quit(1)


func _at(t: float) -> void:
	if _stage == null:
		return
	while float(_stage.call("clock")) < t:
		await get_tree().process_frame


func _interact(id: StringName) -> Node:
	var acts: Dictionary = LevelDirector.get("_interacts")
	return acts.get(id) as Node


func _wait_level() -> void:
	var spins := 0
	while spins < 600:
		spins += 1
		await get_tree().process_frame
		var e: Node = LevelDirector.get("_current_entry")
		if e != null:
			_entry = e
			await _settle(0.35)
			return
	_fail("关卡没有装进来")


func _wait_level_key(key: StringName, timeout: float) -> void:
	var t := 0.0
	while t < timeout:
		t += 0.1
		await _settle(0.1)
		var d := LevelDirector.get("_current_data") as LevelData
		if d != null and d.level_key == key:
			_entry = LevelDirector.get("_current_entry") as Node
			return
	_entry = null


func _settle(sec: float) -> void:
	await get_tree().create_timer(sec, false).timeout


func _move(pos: Vector2) -> void:
	var mm := InputEventMouseMotion.new()
	mm.position = pos
	mm.global_position = pos
	get_viewport().push_input(mm, true)


func _click(pos: Vector2) -> void:
	_move(pos)
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.position = pos
	ev.global_position = pos
	ev.pressed = true
	get_viewport().push_input(ev, true)
	await get_tree().process_frame
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.position = pos
	up.global_position = pos
	up.pressed = false
	get_viewport().push_input(up, true)
	await get_tree().process_frame


func _capture(name: String) -> void:
	var img := get_viewport().get_texture().get_image()
	if img == null:
		return
	var path := "res://docs/shots/%s.png" % name
	img.save_png(path)
	print("[cry] shot -> ", path)


func _fail(msg: String) -> void:
	printerr("[cry] FAIL: " + msg)
	get_tree().quit(1)


func _restore_save_backup() -> void:
	GameGlobal.restore_wiped_backup()
	if not _lang_before.is_empty():
		Settings.set_language(_lang_before)
