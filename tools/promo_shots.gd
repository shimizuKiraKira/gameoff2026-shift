extends Node
## 宣传图截图工具（一周目实机画面，开发用）：
## 每关独立拍：wipe_save() -> start_game(该关) -> 等到位 -> 拍 -> 下一关。
## 不做 drain、不靠链自然推进——中途的进度污染会让链「找第一个未完成关」乱跳。
## （这正是 shots.gd 各 demo 模式 --pick/--notes/--cg 的成熟用法。）
##   godot --path . --resolution 1280x720 res://tools/promo_shots.tscn
## 输出 docs/shots/promo/。玩家存档由外部脚本备份/还原（wipe_save 会动盘上的档）。

const OUT_DIR := "res://docs/shots/promo/"

## --only=meadow,desk,sleep：只重拍指定块（逗号分隔；缺省全拍）
var _only: Dictionary = {}


func _want(key: String) -> bool:
	return _only.is_empty() or _only.has(key)


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			for part in a.substr(7).split(","):
				_only[part.strip_edges()] = true
	LevelDirector.set_dialogue_auto_advance(true)
	await LevelDirector.ensure_ready()
	await get_tree().process_frame

	# 1) 主菜单（一周目一态）
	if _want("menu"):
		GameGlobal.wipe_save()
		var menu_scene := load("res://scenes/menu/MainMenu.tscn") as PackedScene
		var menu: Node = menu_scene.instantiate()
		get_tree().root.add_child(menu)
		await get_tree().process_frame
		await _settle(2.4)
		await _shot("promo_01_menu")
		menu.free()
		await _wait_not_busy()

	# 2) 厨房（第一关）：全景 + 真实拖起西瓜的中间帧
	if _want("kitchen"):
		if await _goto(&"memory_01"):
			await _wait_unlock()
			await _settle(1.4)
			await _shot("promo_02_kitchen")
			await _kitchen_drag()

	# 3) 院子（晾衣绳）
	if _want("yard"):
		if await _goto(&"memory_02"):
			await _wait_unlock()
			await _settle(1.8)
			await _shot("promo_03_yard")

	# 4) 草地填词：初始 + 绿色太阳浮上来（连拍三张挑构图）
	if _want("meadow"):
		if await _goto(&"memory_03"):
			await _wait_unlock()
			await _settle(1.8)
			await _shot("promo_04_meadow")
			_pick_green_sun()
			# 绿太阳浮上来 ~2s 关卡就收尾——0.3s 起密拍
			for si in range(4):
				await _settle(0.4)
				await _shot("promo_04_sun_%d" % si)

	# 5) 音乐房：全景 + 八音盒开盖
	if _want("music"):
		if await _goto(&"memory_04"):
			await _settle(1.2)
			await _shot("promo_05_music_room")
			await _wait_unlock()
			var box := _interact(&"mem04_musicbox")
			if box != null:
				_click(box.call("hint_center"))
				await _settle(1.7)
				_click(box.call("hint_center"))
				await _settle(1.9)
				await _shot("promo_05b_musicbox_open")

	# 6) 天空（草地躺下）
	if _want("sky"):
		if await _goto(&"memory_05"):
			await _wait_unlock()
			await _settle(1.8)
			await _shot("promo_06_sky")

	# 7) 书桌：散着原料 -> 风筝成形（提前快门，赶在收尾白场之前）
	if _want("desk"):
		if await _goto(&"memory_06"):
			await _wait_unlock()
			await _settle(1.8)
			await _shot("promo_07_desk")
			await _steps_demo(&"mem06_craft")
			await _settle(0.05)
			await _shot("promo_07b_desk_kite")
			await _settle(0.5)
			await _shot("promo_07c_desk_kite_late")

	# 8) 天空漫画分镜关（等开场四句 + 右格划入走完）
	if _want("comic"):
		if await _goto(&"memory_07"):
			await _settle(14.0)
			await _shot("promo_08_sky_comic")

	# 9) 风筝飞走 CG：让 CG 自己演到中段再拍（不 seek，seek 会卡住收尾）
	if _want("cg"):
		if await _goto(&"memory_07_kite_away"):
			var cg := await _wait_cg_started(60.0)
			if cg != null:
				print("[promo] CG 开演，等 3.6s 拍中段")
				await _settle(3.6)
				await _shot("promo_09_cg_drift")
			else:
				push_error("[promo] 等不到风筝飞走 CG")

	# 10) 睡吧：先点天花板上的灯，拍亮着灯的房间
	if _want("sleep"):
		if await _goto(&"memory_08"):
			await _wait_unlock()
			var lamp := _interact(&"mem08b_light")
			if lamp != null:
				# 开场白念完之前点它是没反应的：轮询重试，直到天花板灯真的点亮
				for attempt in range(8):
					if bool(lamp.get("solved")):
						break
					_click(lamp.call("hint_center"))
					await _settle(1.2)
				print("[promo] 天花板灯 solved=", lamp.get("solved"))
			await _settle(1.5)
			await _shot("promo_10_sleep")
			# 暖色调备选：把妈妈手里的毛巾拖到额头
			var towel := _interact(&"mem08b_towel")
			var entry := LevelDirector.get("_current_entry") as Node
			var stage := entry.get_node_or_null("Stage") as Node2D
			if towel != null and stage != null:
				for attempt in range(12):
					if bool(towel.get("unlocked")) and not bool(towel.get("solved")):
						break
					await _settle(1.0)
				var face := stage.get("towel_face") as Sprite2D
				if face != null and not bool(towel.get("solved")):
					await _drag(Vector2(1036.0, 228.0), face.global_position)
					await _settle(1.5)
					await _shot("promo_10b_sleep_towel")
					print("[promo] 毛巾 solved=", towel.get("solved"))

	# 11) 08「睡吧」3.6 之后：日间八音盒 → 夜色 → 关灯 → 「睡吧」
	if _want("sleep_late"):
		if await _goto(&"memory_08"):
			await _sleep_late()

	print("[promo] done -> ", ProjectSettings.globalize_path(OUT_DIR))
	get_tree().quit(0)


## 3.6 之后的三拍（坐标沿用 tools/sleep_flow_test.gd 跑通的那一套）：
##   16 日间：八音盒 + 发条钥匙 + 台灯还没换夜
##   17 夜色：左格女孩抱泰迪熊、右格暖光夜景（3.7 换图之后）
##   18 关灯：拉绳拽下、暖光收掉的那一版夜色
##   19 收尾：「睡吧」填进空位、黑场刚起
func _sleep_late() -> void:
	# 3.1 点灯
	var light := await _wait_beat(&"mem08b_light", 20.0)
	if light == null:
		return
	for i in range(10):
		if bool(light.get("solved")):
			break
		_click(Vector2(238.0, 186.0))
		await _settle(1.2)
	await _settle(9.8)   # 两句内心话 + 黑场化开
	# 3.2 毛巾 → 额头
	var towel := await _wait_beat(&"mem08b_towel", 15.0)
	if towel != null:
		await _drag(Vector2(944.0, 206.0), Vector2(322.0, 246.0))
		await _settle(1.4)
	# 3.3/3.4 瓶盖 → 药片到掌心
	var med := await _wait_beat(&"mem08b_medicine", 15.0)
	if med != null:
		_click(Vector2(806.0, 222.0))
		await _settle(2.8)
		await _drag(Vector2(909.0, 306.0), Vector2(266.0, 342.0))
		await _settle(1.6)
	# 3.5 三张字块
	var words := await _wait_beat(&"mem08b_words", 12.0)
	if words != null:
		for p in [Vector2(150.0, 648.0), Vector2(302.0, 648.0), Vector2(452.0, 648.0)]:
			_click(p)
			await _settle(0.7)
		await _settle(2.6)
	# 3.6 发条：先拧两下拍日间八音盒，再拧满两下换夜
	var wind := await _wait_beat(&"mem08b_wind", 12.0)
	if wind != null:
		for i in range(2):
			_click(Vector2(1170.0, 300.0))
			await _settle(0.5)
		await _settle(0.6)
		await _shot("promo_16_sleep_musicbox")
		for i in range(2):
			_click(Vector2(1170.0, 300.0))
			await _settle(0.5)
		await _settle(2.7)   # 3.7：压暗 0.22 + 夜景退回 2.2
		await _shot("promo_17_sleep_night")
	# 3.7 拉绳关灯
	var lamp := await _wait_beat(&"mem08b_lamp", 12.0)
	if lamp != null:
		await _drag(Vector2(774.0, 226.0), Vector2(774.0, 288.0))
		await _settle(1.7)
		await _shot("promo_18_sleep_lampoff")
	# 3.8 「睡吧」拖进空位
	var slp := await _wait_beat(&"mem08b_sleep", 12.0)
	if slp != null:
		await _drag(Vector2(800.0, 380.0), Vector2(650.0, 570.0))
		await _settle(0.45)
		await _shot("promo_19_sleep_fill")


## 等某一件交互真的轮到自己（解锁且没做完）
func _wait_beat(id: StringName, timeout := 12.0) -> Node:
	var t0 := Time.get_ticks_msec()
	while _elapsed(t0) < timeout:
		var node := _interact(id)
		if node != null and bool(node.get("unlocked")) and not bool(node.get("solved")):
			return node
		await _settle(0.1)
	push_error("[promo] 等不到解锁：" + String(id))
	return null


# ---------------------------------------------------------------- 关卡块

## 独立开一关：清进度 -> 等上一场安静下来 -> 直接 start_game 这一关
func _goto(key: StringName) -> bool:
	GameGlobal.wipe_save()
	await _wait_not_busy()
	for attempt in range(3):
		if await LevelDirector.start_game(key):
			await _wait_level(key, 45.0)
			if _current_key() == key:
				return true
		await _settle(1.0)
	push_error("[promo] 放弃这一关：" + String(key))
	return false


func _wait_not_busy(timeout: float = 30.0) -> void:
	var t0 := Time.get_ticks_msec()
	while _elapsed(t0) < timeout:
		if not bool(LevelDirector.get("_busy")):
			return
		await get_tree().process_frame


## 厨房：真鼠标把西瓜拖到半路拍一张「手伸进来」的活帧，再送到位
func _kitchen_drag() -> void:
	var node := _interact(&"mem01_basket")
	if node == null:
		push_error("[promo] 找不到篮子")
		return
	var items: Array = node.get("_items")
	var opts: Array = node.get("_opts")
	for i in range(mini(items.size(), opts.size())):
		if not (opts[i] as InteractOption).correct:
			continue
		var p: Vector2 = (items[i] as Sprite2D).global_position
		var to: Vector2 = node.call("drop_point")
		_move(p)
		_press(p)
		for k in range(1, 6):
			_move(p.lerp(to, float(k) / 10.0))
			await get_tree().process_frame
		await _settle(0.4)
		await _shot("promo_02b_kitchen_drag")
		for k in range(6, 11):
			_move(p.lerp(to, float(k) / 10.0))
			await get_tree().process_frame
		_release(to)
		break
	await _settle(1.6)


# ---------------------------------------------------------------- 基础

func _interact(id: StringName) -> Node:
	var ids = LevelDirector.get("_interacts")
	if ids == null:
		return null
	var node := (ids as Dictionary).get(id) as Node
	if node == null:
		push_error("[promo] 找不到交互：" + String(id))
	return node


func _wait_unlock(timeout: float = 20.0) -> void:
	var t0 := Time.get_ticks_msec()
	while _elapsed(t0) < timeout:
		var ids = LevelDirector.get("_interacts")
		if ids != null:
			for id in (ids as Dictionary):
				var node := (ids as Dictionary)[id] as Node
				if node != null and bool(node.get("unlocked")) and not bool(node.get("solved")):
					return
		await get_tree().process_frame
	push_error("[promo] 这一关没有可交互的东西：" + _interact_brief())


func _wait_level(key: StringName, timeout: float = 45.0) -> void:
	var t0 := Time.get_ticks_msec()
	while _elapsed(t0) < timeout:
		if _current_key() == key:
			print("[promo] 到达 ", key, "（", "%.1f" % _elapsed(t0), "s）")
			return
		await get_tree().process_frame
	push_error("[promo] 等不到关卡：" + String(key) + "，现在在 "
			+ String(_current_key()) + " / " + _interact_brief())


func _wait_cg_started(timeout: float = 40.0) -> Node:
	var t0 := Time.get_ticks_msec()
	var found: Node = null
	while _elapsed(t0) < timeout:
		if found == null:
			var e := LevelDirector.get("_current_entry") as Node
			if e != null and e.has_method("seek"):
				found = e
		if found != null and bool(found.get("_started")):
			return found
		await get_tree().process_frame
	return null


func _pick_green_sun() -> void:
	var node := _interact(&"mem03_sun")
	if node == null:
		return
	node.call("unlock")
	var d = node.get("data")
	if d == null:
		return
	for opt in d.option_list():
		if opt.variant == &"green":
			node.call("_accept", opt)
			return


func _steps_demo(id: StringName, max_steps: int = 8) -> void:
	var node := _interact(id)
	if node == null:
		return
	for _k in range(max_steps):
		var guard := 0
		while bool(node.get("_gated")) and guard < 30:
			await _settle(0.12)
			guard += 1
		var queue: Array = node.get("_queue")
		var step: int = int(node.get("_step"))
		if step >= queue.size():
			return
		var items: Array = node.get("_items")
		var sprite := items[int(queue[step])] as Sprite2D
		var st: Vector2 = node.get("station")
		await _drag(sprite.global_position, node.to_global(st))
		await _settle(1.35)


func _interact_brief() -> String:
	var ids = LevelDirector.get("_interacts")
	if ids == null:
		return "-"
	var out: Array[String] = []
	for id in (ids as Dictionary):
		var node := (ids as Dictionary)[id] as Node
		if node == null:
			continue
		out.append("%s(u=%s,s=%s)" % [id, node.get("unlocked"), node.get("solved")])
	return " ".join(out)


func _current_key() -> StringName:
	var d = LevelDirector.get("_current_data")
	if d == null:
		return &""
	return d.level_key


func _elapsed(t0: int) -> float:
	return float(Time.get_ticks_msec() - t0) / 1000.0


func _click(pos: Vector2) -> void:
	_move(pos)
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.position = pos
	down.global_position = pos
	down.pressed = true
	get_viewport().push_input(down, true)
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.position = pos
	up.global_position = pos
	up.pressed = false
	get_viewport().push_input(up, true)


func _drag(from: Vector2, to: Vector2) -> void:
	_move(from)
	_press(from)
	for i in range(1, 11):
		_move(from.lerp(to, float(i) / 10.0))
		await get_tree().process_frame
	_release(to)


func _press(pos: Vector2) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.position = pos
	ev.global_position = pos
	ev.pressed = true
	get_viewport().push_input(ev, true)


func _release(pos: Vector2) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.position = pos
	ev.global_position = pos
	ev.pressed = false
	get_viewport().push_input(ev, true)


func _move(pos: Vector2) -> void:
	var mm := InputEventMouseMotion.new()
	mm.position = pos
	mm.global_position = pos
	get_viewport().push_input(mm, true)


func _settle(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


## 快门瞬间把呼吸高亮圈藏起来（拍完还原），画面干净
func _shot(shot_name: String) -> void:
	var h = LevelDirector.get("_highlight")
	var vis := false
	if h != null:
		vis = h.get("visible")
		h.set("visible", false)
	# 引导提示字（「（点发条上弦）」这类）是 UI 不是画面内容，宣传图里收掉。
	# 3.7 的拉绳没有字幕、改成画面里那只橙色箭头 —— 同样是提示，一起收。
	var prompts: Array = []
	var ids = LevelDirector.get("_interacts")
	if ids != null:
		for k in (ids as Dictionary):
			var n: Node = (ids as Dictionary)[k]
			if n == null or not is_instance_valid(n):
				continue
			var pl: Label = n.get("prompt_label")
			if pl != null and pl.visible:
				prompts.append([pl, pl.modulate.a])
				pl.visible = false
			if n is SleepBeat:
				# 3.7 拉绳 / 3.6 发条的提示箭头同为提示 UI，宣传图里一起收
				for prop in ["_pull_arrow", "_wind_arrow"]:
					var arrow: Sprite2D = (n as SleepBeat).get(prop)
					if arrow != null and arrow.visible:
						prompts.append([arrow, arrow.modulate.a])
						arrow.visible = false
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var err := img.save_png(OUT_DIR + shot_name + ".png")
	print("[promo] ", shot_name, " -> ", err)
	for e in prompts:
		(e[0] as CanvasItem).visible = true
		(e[0] as CanvasItem).modulate.a = e[1]
	if h != null:
		h.set("visible", vis)
