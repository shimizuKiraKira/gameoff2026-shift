extends Node
## 截图工具（开发用）：把菜单、弹窗、五关画面、结局各拍一张。
##   godot --path . --resolution 1280x720 res://tools/shots.tscn
##   godot --path . res://tools/shots.tscn -- --from=memory_03   # 只从草地填词关开始拍
##   godot --path . res://tools/shots.tscn -- --lang=zh          # 用中文拍（看译文版面）
##   godot --path . res://tools/shots.tscn -- --pause            # 只拍 ESC 暂停 / 设置 / 存档位
## 输出到 docs/shots/
##
## 全部按「关卡真的到了 / 交互真的做完了」来等，不用固定 sleep ——
## 固定 sleep 会让出图顺序和实际关卡错位（拍到的其实是上一关）。

const OUT_DIR := "res://docs/shots/"

const PLAN := [
	{"key": "memory_04", "shot": "05_level_room"},
	{"key": "memory_01", "shot": "06_level_kitchen"},
	{"key": "memory_03", "shot": "07_level_meadow"},
	{"key": "memory_02", "shot": "08_level_yard"},
	{"key": "memory_05", "shot": "09_level_sky"},
	{"key": "memory_06", "shot": "09b_level_desk"},
	{"key": "memory_07", "shot": "09c_level_park"},
]

var _menu: Node = null


func _ready() -> void:
	# 回归工具不等玩家点击：字幕打完自动推进，保持原有跑批节奏
	LevelDirector.set_dialogue_auto_advance(true)
	await LevelDirector.ensure_ready()

	# --lang=zh：整轮截图用中文（顺便验证译文版面与字形）
	var lang := _arg("--lang")
	if not lang.is_empty():
		Settings.set_language(lang)
		print("[shot] 语言 = ", Settings.language)

	# --pause：只拍 ESC 那一层（暂停 / 设置 / 存档位）
	if _has_arg("--pause"):
		await _pause_demo()
		print("[shot] done -> ", ProjectSettings.globalize_path(OUT_DIR))
		get_tree().quit(0)
		return

	# --second：二周目模式，拍病房第一关
	if _has_arg("--second"):
		GameGlobal._data["cleared_run_1"] = true
		GameGlobal._data["next_run"] = 2
		GameGlobal.begin_new_dream()
		await _ng_demo()
		print("[shot] done -> ", ProjectSettings.globalize_path(OUT_DIR))
		get_tree().quit(0)
		return

	# --stage3：二周目第三关与结局 CG 的关键帧
	#   （默认拍护士段抢救；--at=ending 拍 R3.6 结局）
	if _has_arg("--stage3"):
		GameGlobal.wipe_save()
		GameGlobal._data["cleared_run_1"] = true
		GameGlobal._data["next_run"] = 2
		GameGlobal.begin_new_dream()
		await _stage3_demo(_arg("--at"))
		print("[shot] done -> ", ProjectSettings.globalize_path(OUT_DIR))
		get_tree().quit(0)
		return

	# --menu：只拍开始界面那几张（01-04），几秒出图
	if _has_arg("--menu"):
		await _prologue_shots()
		print("[shot] done -> ", ProjectSettings.globalize_path(OUT_DIR))
		get_tree().quit(0)
		return

	# --pick：用真鼠标点第一关篮子里的西瓜，拍「点得中」的前后对照
	if _has_arg("--pick"):
		GameGlobal.wipe_save()
		await _pick_demo()
		print("[shot] done -> ", ProjectSettings.globalize_path(OUT_DIR))
		get_tree().quit(0)
		return

	# --pick4：用真鼠标点开八音盒
	if _has_arg("--pick4"):
		GameGlobal.wipe_save()
		await _musicbox_demo()
		print("[shot] done -> ", ProjectSettings.globalize_path(OUT_DIR))
		get_tree().quit(0)
		return

	# --notes：第一关新加的五个八分音符（浮入 / 点中 / 全亮）
	if _has_arg("--notes"):
		GameGlobal.wipe_save()
		await _melody_demo()
		print("[shot] done -> ", ProjectSettings.globalize_path(OUT_DIR))
		get_tree().quit(0)
		return

	# --kite 已停用：memory_07 重构成天空漫画分镜关之后，旧的公园流程
	# （拿线 / 拼句 / ParkStage 掉落）不再存在。逐拍截图改用 kite_comic_probe。
	if _has_arg("--kite"):
		print("[shot] --kite 已停用，逐拍截图请用 tools/kite_comic_probe.tscn -- --shots")
		get_tree().quit(0)
		return

	# --cg：风筝飞走 CG 的逐拍分镜（蓝天板 + 燕子风筝特写 / 飘远 / 收尾）
	if _has_arg("--cg"):
		await _cg_demo()
		print("[shot] done -> ", ProjectSettings.globalize_path(OUT_DIR))
		get_tree().quit(0)
		return

	var from_key := _arg("--from")
	if from_key.is_empty():
		await _prologue_shots()
	else:
		print("[shot] 直接从 ", from_key, " 开始")
		# 从指定关开始跑，先把周目拨回一周目：否则上一条 --second 留下的 next_run=2
		# 会让 start_game() 去二周目表里找 memory_03，找不到就直接返回，
		# 白转场幕布一直盖着，拍出来是一串纯白空图。
		GameGlobal.wipe_save()

	while LevelDirector.is_dream_running():
		await get_tree().process_frame

	GameGlobal._data["cleared"] = false
	GameGlobal.begin_new_dream()
	GameGlobal.save_game()

	# ---------------------------------------------------------------- 全部关卡
	var start_i := 0
	if not from_key.is_empty():
		for i in range(PLAN.size()):
			if String(PLAN[i]["key"]) == from_key:
				start_i = i

	LevelDirector.start_game(StringName(PLAN[start_i]["key"]))

	for i in range(start_i, PLAN.size()):
		var key := StringName(PLAN[i]["key"])
		if key == &"memory_03":
			# 草地填词关先拍初始画面，再走「green」彩蛋分支，确认绿色太阳
			await _wait_level(key)
			await _wait_unlock()
			await _settle(1.8)
			await _shot("07_level_meadow")
			_pick_green_sun()
			# 台词念完（约 9.5s）之后太阳才真正浮上来，所以这里要等够
			await _settle(10.5)
			await _shot("07b_level_meadow_sun")
			await _drain_level()
		elif key == &"memory_06":
			# 书桌：先拍散着原料的台面，再一步一步做到风筝成形
			await _wait_level(key)
			await _wait_unlock()
			await _settle(1.8)
			await _shot("09b_level_desk")
			await _steps_demo(&"mem06_craft")
			await _shot("09b2_desk_kite")
			await _drain_level()
		elif key == &"memory_07":
			# 天空漫画分镜关：逐拍截图交给 kite_comic_probe.tscn -- --shots，
			# 这里等开场分镜走完（2.2 四句 + 右格划入 + 格子平移）拍一张整关图，
			# 再用通用推进把这一关走掉，别再引用已下线的 thread / sentence。
			await _wait_level(key)
			await _settle(14.0)
			await _shot("09c_level_park")
			await _drain_level()
		else:
			await _shot_level(key, String(PLAN[i]["shot"]))

	# PLAN 只列到 memory_07：它后面还挂着亭子与风筝飞走的 CG，
	# 一路走完（CG 没有交互，靠自己的时间轴收尾）才是结局页。
	var guard := 0
	while _current_key() != &"" and guard < 4:
		guard += 1
		await _drain_level(60.0)

	await _wait_ending(60.0)
	# 结局页现在是纯黑 + 底部对话框：黑屏静默 5s、哭 0.6s、再 0.9s 才浮出框，
	# 2.4s 淡完、2.2s 后「点一下」才出来 —— 拍在 14s 上，字与提示都在。
	await _settle(14.0)
	await _shot("10_ending")

	print("[shot] done -> ", ProjectSettings.globalize_path(OUT_DIR))
	get_tree().quit(0)


## 二周目：病房第一关的几张关键帧
func _ng_demo() -> void:
	LevelDirector.start_game(&"ng_01_hands", 2)
	await _wait_level(&"ng_01_hands")
	await _settle(1.8)
	await _shot("30_ng01_ward")
	await _wait_unlock()
	await _settle(1.2)
	await _shot("31_ng01_first")


## 真实点击：不调 finish()，直接往视口里塞鼠标事件，走 _hit_test 那条路
func _pick_demo() -> void:
	LevelDirector.start_game(&"memory_01")
	await _wait_level(&"memory_01")
	await _wait_unlock()
	await _settle(1.4)
	await _shot("12_pick_before")

	var ids = LevelDirector.get("_interacts")
	var node := (ids as Dictionary).get(&"mem01_basket") as Node if ids != null else null
	if node == null:
		push_error("[shot] 找不到篮子")
		return
	var items: Array = node.get("_items")
	var opts: Array = node.get("_opts")
	for i in range(mini(items.size(), opts.size())):
		if (opts[i] as InteractOption).correct:
			var p: Vector2 = (items[i] as Sprite2D).global_position
			var to: Vector2 = node.call("drop_point")
			print("[shot] 真实拖拽西瓜 ", p, " -> ", to)
			# 按下先不松手：拍一张「手伸进来、西瓜跟着走」的中间帧
			_move(p)
			_press(p)
			for k in range(1, 7):
				_move(p.lerp(to, float(k) / 10.0))
				await get_tree().process_frame
			await _settle(0.4)
			await _shot("12b_pick_dragging")
			for k in range(7, 11):
				_move(p.lerp(to, float(k) / 10.0))
				await get_tree().process_frame
			_release(to)
			break
	await _settle(2.0)
	print("[shot] 松手后 solved=", node.get("solved"), " 完成数=",
			GameGlobal.completed_count())
	await _shot("13_pick_after")


## 第四关：真实点击八音盒，确认它真的在、真的开得开
func _musicbox_demo() -> void:
	LevelDirector.start_game(&"memory_04")
	await _wait_level(&"memory_04")
	# 开场白还在念的时候先拍一张：屋子不能是空的
	await _settle(0.9)
	await _shot("14_musicbox_intro")
	await _wait_unlock()
	await _settle(1.2)
	await _shot("14_musicbox_before")

	var ids = LevelDirector.get("_interacts")
	var node := (ids as Dictionary).get(&"mem04_musicbox") as Node if ids != null else null
	if node == null:
		push_error("[shot] 第四关没有八音盒交互")
		return
	print("[shot] 第一次点击（把盒子举起来）@ ", node.hint_center())
	_click(node.hint_center())
	await _settle(1.7)
	print("[shot] 举起后 picked=", node.get("_picked"), " lift=", node.get("_lift_k"),
			" solved=", node.get("solved"))
	await _shot("14b_musicbox_lifted")

	print("[shot] 第二次点击（开盖）@ ", node.hint_center())
	_click(node.hint_center())
	await _settle(1.9)
	print("[shot] 开盖后 solved=", node.get("solved"))
	await _shot("15_musicbox_open")


## 第七关（公园）放风筝：从选「风」一路拍到断线、进亭子。
## 全部用真鼠标事件，线轴是绕着轴心画圈转出来的 —— 走的是玩家那条路。
func _kite_demo() -> void:
	GameGlobal.wipe_save()
	GameGlobal.begin_new_dream()
	LevelDirector.start_game(&"memory_07")
	await _wait_level(&"memory_07")
	await _wait_unlocked(&"mem07_thread")
	await _settle(1.4)
	await _shot("20a_park_start")

	# 1) 接过爸爸手里的线（它要念完两句话才 finish，所以等下一件解锁，不要等固定秒数）
	_click(_hint_of(&"mem07_thread"))
	await _settle(2.4)
	await _wait_unlocked(&"mem07_wind", 30.0)

	# 2) 选「风」—— 白线扫过画面 + 风声淡入
	await _settle(1.4)
	_click_choose_correct(&"mem07_wind")
	await _settle(2.8)
	await _shot("20b_park_wind_lines")
	await _settle(5.0)
	print("[shot] 风声 dB = ", "%.1f" % AudioDirector.wind_db())

	# 3) 拼句直接收掉（这一段前面已经拍过）
	await _wait_unlocked(&"mem07_sentence", 30.0)
	_finish_active(&"mem07_sentence")
	await _wait_unlocked(&"mem07_reel", 30.0)
	await _settle(1.2)
	await _shot("20c_reel_before")

	# 4) 真转线轴：绕着轴心画圈，转到一半拍「风筝刚被牵出来」
	var ids: Dictionary = LevelDirector.get("_interacts")
	var reel := ids.get(&"mem07_reel") as Node2D
	if reel == null:
		push_error("[shot] 找不到线轴")
		return
	var c: Vector2 = reel.global_position
	var steps := 16
	var snap_turns: float = float(reel.get("turns_to_snap"))
	_press(c + Vector2(58.0, 0.0))
	for i in range(steps):
		var a: float = TAU * float(i) / float(steps)
		_move(c + Vector2(cos(a), sin(a)) * 58.0)
		await get_tree().process_frame
	await _settle(0.4)
	await _shot("20d_kite_appear")
	# 继续转到断线：轴上没有进度弧，只有它自己在转 —— 转够 turns_to_snap 圈当场断
	var more: int = int(ceil((snap_turns - 1.0) * float(steps))) + 4
	for i in range(more):
		var a: float = TAU * float(i) / float(steps)
		_move(c + Vector2(cos(a), sin(a)) * 58.0)
		await get_tree().process_frame
	_release(c + Vector2(58.0, 0.0))
	await _settle(0.4)
	print("[shot] 转过 ", "%.2f" % float(reel.call("turns_done")), " 圈 / 线放出去 ",
			"%.2f" % float(reel.call("line_out")), " / 已断=", reel.get("_snapped"))
	await _shot("20e_kite_out")

	# 5) 等台词念到「然后它断了」，景一开演就连拍
	var entry := LevelDirector.get("_current_entry") as Node
	var stage := entry.get_node_or_null("Scenery/ParkStage")
	var t0 := Time.get_ticks_msec()
	while _elapsed(t0) < 20.0:
		if stage != null and bool(stage.get("_falling")):
			break
		await get_tree().process_frame
	await _settle(0.18)
	await _shot("20f_kite_falling")
	await _settle(0.55)
	await _shot("20g_kite_landed")
	await _settle(3.0)
	await _shot("20h_string_on_grass")

	# 6) 断线之后转场进亭子
	await _wait_level(&"memory_07_cry", 40.0)
	await _wait_unlock()
	await _settle(2.0)
	await _shot("21_cry_candy")

	# 7) 接过糖 → 收尾台词 → 风筝飞走 CG。这一段专门看「衔接」：
	# 亭子那一镜的最后一帧、白光、CG 的第一帧，颜色和构图得接得上。
	_click(_hint_of(&"mem07_candy"))
	await _wait_level(&"memory_07_kite_away", 60.0)
	var cg := await _wait_cg_started(60.0)
	if cg == null:
		push_error("[shot] 等不到风筝飞走 CG")
		return
	cg.call("seek", 0.10)
	await _settle(0.10)
	await _shot("22z_cg_first_frame")
	cg.call("seek", 4.60)
	await _settle(0.10)
	await _shot("22z_cg_closeup")


## 等 CG 的根节点挂上来、并且真的开演（白转场退干净之后才 play）。
## 注意 _current_data 比 _current_entry 先到位，所以不能只看关卡键。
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


## 风筝飞走 CG：逐拍钉在分镜点上出图。
## 直接用 seek() 把时间轴按到第 n 秒 —— 不赌真实时间，也不受转场影响。
func _cg_demo() -> void:
	GameGlobal.wipe_save()
	GameGlobal.begin_new_dream()
	LevelDirector.start_game(&"memory_07_kite_away")
	await _wait_level(&"memory_07_kite_away", 30.0)

	var cg := await _wait_cg_started(40.0)
	if cg == null:
		push_error("[shot] 这一关不是 CG")
		return
	print("[shot] CG 开演")

	# 先不 seek，让时间轴自己走 3.4 秒 —— 这一张验的是「它真的在放」：
	# 风筝飘到第几拍、风声起没起、左下角那句台词有没有浮上来。
	await _settle(3.4)
	await _shot("22a0_cg_playback")
	var narr := LevelDirector.get("_narration") as Node
	if narr != null:
		print("[shot] t≈3.4 的旁白 = ", (narr.get_node("Caption") as Label).text)

	var beats := [
		["22a_cg_first", 0.5],
		["22b_cg_line", 1.6],
		["22c_cg_drift", 3.6],
		["22d_cg_away", 5.6],
		["22e_cg_last", 6.9],
	]
	for b in beats:
		cg.call("seek", float(b[1]))
		await _settle(0.12)
		var kite := cg.get_node_or_null("Shake/Kite") as Node2D
		if kite != null:
			print("[shot] t=", b[1], " kite=", kite.position,
					" scale=", kite.scale.x, " a=", kite.modulate.a)
		await _shot(String(b[0]))

	# 演完 → 白 → 下一关是「睡吧」（资源叫 memory_08_sleep.tres，但 level_key 是
	# &"memory_08"）。11/6 改过关卡链，CG 后面不再是结局页，
	# 以前这里等 _wait_ending 会白等 60 秒再报「等不到结局」。
	# 看的是 CG 交出去的那一下：天空板是这一场自己的子节点，
	# 清场时连着带走，下一关不能被它挪了位置。
	await _wait_level(&"memory_08", 30.0)
	await _settle(1.2)
	await _shot("22i_after_cg_sleep")


## 第一关新增的「五个八分音符」：拍浮入完成、点中一颗的反馈、五颗全亮。
## 全部用真鼠标事件，位置取交互缓存的那五个静止点。
func _melody_demo() -> void:
	LevelDirector.start_game(&"memory_04")
	await _wait_level(&"memory_04")
	await _wait_unlock()
	await _settle(1.2)

	var ids: Dictionary = LevelDirector.get("_interacts")
	var box := ids.get(&"mem04_musicbox") as Node
	if box == null:
		push_error("[shot] 第四关没有八音盒交互")
		return
	_click(box.hint_center())
	await _settle(2.0)
	_click(box.hint_center())

	var mel := ids.get(&"mem04_notes") as Node
	if mel == null:
		push_error("[shot] 第四关没有音符交互")
		return
	# 等它真的轮到自己并浮上来，不用固定 sleep 猜时机
	if not await _wait_armed(mel):
		push_error("[shot] 音符一直没浮上来")
		return
	await _settle(0.7)
	print("[shot] 音符浮入后 armed=", mel.get("_armed"), " next=", mel.get("_next"),
			" visible=", mel.visible)
	# 顺便量一下「原地漂浮」真的在动（不是把位置写死了）
	var y0: float = (mel.get("_pos") as Array)[0].y
	await _settle(0.6)
	var y1: float = (mel.get("_pos") as Array)[0].y
	print("[shot] 第一颗浮位 y %.1f -> %.1f（差 %.1f px）" % [y0, y1, y1 - y0])
	await _shot("16_notes_intro")

	var homes: PackedVector2Array = mel.get("note_homes")
	if homes.size() < 5:
		push_error("[shot] 音符位置不足五个")
		return

	# 点第一颗，隔 0.26s 拍：它亮着，第二颗正跟着那一声从下面冒出头来
	_click(mel.hint_center())
	await _settle(0.26)
	await _shot("16b_notes_hit")
	print("[shot] 点完第一颗 next=", mel.get("_next"), " appear=", mel.get("_appear_t"))

	# 一颗一颗来：每点一次都等下一颗浮到能点的位置
	for i in range(1, homes.size()):
		if not await _wait_note_ready(mel, i):
			push_error("[shot] 第 %d 颗一直没浮上来" % (i + 1))
			return
		if i == 2:
			await _shot("16b2_notes_next")
		_click(mel.hint_center())
		await _settle(0.45)
	print("[shot] 五颗点完 next=", mel.get("_next"), " busy=", mel.get("_busy"))
	await _shot("16c_notes_all_lit")
	await _settle(1.8)
	await _shot("16d_notes_sung_out")


## 等第 idx 颗浮现到能点（_appear_t >= 0.55）—— 现在是点一颗、出一颗，
## 固定 sleep 猜时机很容易拍到「还没浮上来」的空位
func _wait_note_ready(node: Node, idx: int, timeout: float = 12.0) -> bool:
	var t0 := Time.get_ticks_msec()
	while _elapsed(t0) < timeout:
		var appear: Array = node.get("_appear_t")
		if idx < appear.size() and float(appear[idx]) >= 0.55:
			return true
		await get_tree().process_frame
	return false


## 等五颗音符浮上来（_armed 置真）
func _wait_armed(node: Node, timeout: float = 25.0) -> bool:
	var t0 := Time.get_ticks_msec()
	while _elapsed(t0) < timeout:
		if bool(node.get("_armed")):
			return true
		await get_tree().process_frame
	return false


## ESC 那一层：暂停页 -> 设置 -> 存档位。
## 用真接口开（不是摆静态图），所以顺带验证「暂停时这一层还能动」。
func _pause_demo() -> void:
	GameGlobal.wipe_save()
	LevelDirector.start_game(&"memory_04")
	await _wait_level(&"memory_04")
	await _wait_unlock()
	await _settle(1.6)

	var pause: Node = LevelDirector.get("_pause")
	if pause == null:
		push_error("[shot] 全局层里没有暂停界面")
		return
	pause.call("open")
	await _settle(0.8)
	await _shot("16_pause")

	pause.get("_settings").call("open")
	await _settle(0.8)
	await _shot("17_settings")
	pause.get("_settings").call("close")
	await _settle(0.6)

	pause.get("_slots").call("open", "save")
	await _settle(0.8)
	await _shot("18_save_slots")
	pause.get("_slots").call("close")
	await _settle(0.6)

	pause.call("close")
	await _settle(0.6)
	print("[shot] 暂停层拍完，树已恢复 = ", not get_tree().paused)


# ---------------------------------------------------------------- 开场几张

func _prologue_shots() -> void:
	# 存档会跨次运行残留：先真清一次，否则「一周目菜单」拍到的其实是二周目
	GameGlobal.wipe_save()

	var menu_scene := load("res://scenes/menu/MainMenu.tscn") as PackedScene
	_menu = menu_scene.instantiate()
	get_tree().root.add_child(_menu)
	await get_tree().process_frame
	await _settle(2.4)
	await _shot("01_menu")

	# 「关于」已经并进设置面板：这一拍改为验设置里那块作者署名
	_menu.call("_open_settings")
	await _settle(1.2)
	await _shot("02_settings")
	var panel: Node = _menu.get("_settings")
	if panel != null:
		panel.call("close")
	await _settle(1.0)

	# 强制二周目：底部那行字是唯一的入口暗示（没有第二条菜单项）
	GameGlobal._data["cleared_run_1"] = true
	GameGlobal._data["next_run"] = 2
	_menu.call("on_menu_shown")
	await _settle(2.6)
	await _shot("03_menu_second_run")


# ---------------------------------------------------------------- 关卡推进

func _shot_level(key: StringName, shot_name: String) -> void:
	await _wait_level(key)
	await _wait_unlock()
	await _settle(1.8)
	print("[shot] ", shot_name, " 高亮=", _highlight_brief())
	await _shot(shot_name)
	await _drain_level()


func _highlight_brief() -> String:
	var h = LevelDirector.get("_highlight")
	if h == null:
		return "无"
	var halo := h.get("_halo") as Sprite2D
	var tgt = h.get("_target")
	return "vis=%s alpha=%s target=%s halo_a=%s" % [
		h.get("visible"), h.get("_alpha"),
		(tgt.name if tgt != null else "<null>"),
		(halo.modulate.a if halo != null else -1.0)]


## 等「某一件」交互真的轮到自己（比 _wait_unlock 严：
## 一件交互做完但还在念台词时，下一件还没解锁，这时候点下去是没反应的）
func _wait_unlocked(id: StringName, timeout: float = 25.0) -> bool:
	var t0 := Time.get_ticks_msec()
	while _elapsed(t0) < timeout:
		var ids = LevelDirector.get("_interacts")
		if ids != null:
			var node := (ids as Dictionary).get(id) as Node
			if node != null and bool(node.get("unlocked")) and not bool(node.get("solved")):
				return true
		await get_tree().process_frame
	push_error("[shot] 等不到交互解锁：" + String(id) + " -> " + _interact_brief())
	return false


## 点三选一里「正确」的那张卡（正确项不一定带 variant）
func _click_choose_correct(id: StringName) -> void:
	var ids = LevelDirector.get("_interacts")
	if ids == null:
		return
	var node := (ids as Dictionary).get(id) as Node
	if node == null:
		push_error("[shot] 找不到交互：" + String(id))
		return
	var opts: Array = node.get("_opts")
	for i in range(opts.size()):
		if not (opts[i] as InteractOption).correct:
			continue
		var r: Rect2 = node.call("_card_rect", i)
		var p: Vector2 = node.to_global(r.get_center())
		print("[shot] 点「", (opts[i] as InteractOption).label, "」@ ", p)
		_click(p)
		return
	push_error("[shot] 这个三选一没有正确项：" + String(id))


## 等这一关真的有东西可以点（开场白念完、第一个交互淡入）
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
	push_error("[shot] 这一关没有可交互的东西：" + _interact_brief())


## 等真正的关卡数据切过去（而不是等固定秒数）
func _wait_level(key: StringName, timeout: float = 45.0) -> void:
	var t0 := Time.get_ticks_msec()
	while _elapsed(t0) < timeout:
		if _current_key() == key:
			return
		await get_tree().process_frame
	push_error("[shot] 等不到关卡：" + String(key))


func _wait_ending(timeout: float = 45.0) -> void:
	var t0 := Time.get_ticks_msec()
	while _elapsed(t0) < timeout:
		if _current_key() == &"" and GameGlobal.has_cleared():
			return
		await get_tree().process_frame
	push_error("[shot] 等不到结局")


## 把当前关从头做到尾，直到关卡真的换了
func _drain_level(timeout: float = 45.0) -> void:
	var key := _current_key()
	var t0 := Time.get_ticks_msec()
	var beat := 0.0
	while _elapsed(t0) < timeout and _current_key() == key:
		if _finish_active():
			await _settle(1.6)
		else:
			await _settle(0.35)
		if _elapsed(t0) - beat >= 8.0:
			beat = _elapsed(t0)
			print("[shot] 还在 ", key, "，已等 ", "%.0f" % _elapsed(t0), "s，busy=",
					LevelDirector.get("_busy"), " 交互=", _interact_brief())
	if _current_key() == key:
		push_error("[shot] 这一关走不完：" + String(key) + " -> " + _interact_brief())


func _elapsed(t0: int) -> float:
	return float(Time.get_ticks_msec() - t0) / 1000.0


func _current_key() -> StringName:
	var d = LevelDirector.get("_current_data")
	if d == null:
		return &""
	return d.level_key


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


## 完成当前已解锁、还没做的交互。传了 only 就只做那一条。
func _finish_active(only: StringName = &"") -> bool:
	var ids = LevelDirector.get("_interacts")
	if ids == null:
		return false
	for id in (ids as Dictionary):
		if only != &"" and id != only:
			continue
		var node := (ids as Dictionary)[id] as Node
		if node == null:
			continue
		if not bool(node.get("unlocked")) or bool(node.get("solved")):
			continue
		node.call("finish")
		return true
	return false


## 第三关的太阳：走数据里那条带 variant 的彩蛋选项，看绿色变体。
## 按 variant 名字取，别「取第一个非空的」—— 现在 sweet 也带 variant，
## 顺序一变就会拍到甜甜圈。
func _pick_green_sun() -> void:
	var ids = LevelDirector.get("_interacts")
	if ids == null:
		return
	var node := (ids as Dictionary).get(&"mem03_sun") as Node
	if node == null:
		return
	node.call("unlock")
	var d = node.get("data")
	if d == null:
		return
	for opt in d.option_list():
		if opt.variant == &"green":
			node.call("_accept", opt)   # 走和玩家点词卡一样的路径
			return


## 书桌那关：按数据里的顺序一步一步真点，做到成品成形
func _steps_demo(id: StringName, max_steps: int = 8) -> void:
	var ids = LevelDirector.get("_interacts")
	if ids == null:
		return
	var node := (ids as Dictionary).get(id) as Node
	if node == null:
		push_error("[shot] 找不到交互：" + String(id))
		return
	for _k in range(max_steps):
		# 这一步之前那句内心 OS 还没被点掉时，不抢着拖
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
		print("[shot] 第 ", step + 1, " 步拖进红框 @ ", sprite.global_position)
		await _drag(sprite.global_position, node.to_global(st))
		await _settle(1.35)


## 点选词关里带某个 variant 的卡片（用来拍「看一眼再退回来」那条分支）
func _click_choose_variant(id: StringName, variant: StringName) -> void:
	var ids = LevelDirector.get("_interacts")
	if ids == null:
		return
	var node := (ids as Dictionary).get(id) as Node
	if node == null:
		push_error("[shot] 找不到交互：" + String(id))
		return
	var opts: Array = node.get("_opts")
	for i in range(opts.size()):
		if (opts[i] as InteractOption).variant != variant:
			continue
		var r: Rect2 = node.call("_card_rect", i)
		var p: Vector2 = node.to_global(r.get_center())
		print("[shot] 点卡片 ", variant, " @ ", p)
		_click(p)
		return
	push_error("[shot] 找不到卡片：" + String(variant))


## 某件交互「该点哪儿」的视口坐标（和玩家看到的呼吸高亮圈一致）
func _hint_of(id: StringName) -> Vector2:
	var ids = LevelDirector.get("_interacts")
	if ids == null:
		return Vector2.ZERO
	var node := (ids as Dictionary).get(id) as Node
	if node == null:
		push_error("[shot] 找不到交互：" + String(id))
		return Vector2.ZERO
	return node.call("hint_center")


# ---------------------------------------------------------------- 基础

## 往视口里塞一次真实的左键点击（坐标已经是视口空间，和玩家点下去时一致）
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


## 真实按住、拖过去、松手（第一关的西瓜、晾衣架的衣物都走这条路）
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


func _arg(prefix: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(prefix + "="):
			return a.substr(prefix.length() + 1)
	return ""


func _has_arg(flag: String) -> bool:
	return OS.get_cmdline_user_args().has(flag)


func _settle(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var err := img.save_png(OUT_DIR + shot_name + ".png")
	print("[shot] ", shot_name, " -> ", err)


## 二周目第三关 + 结局 CG（原「床帘外」「告别」两关已从表里摘除）
##
## 两段的画面语言不同（限时抢救 / 无输入 CG 演出），所以分开拍：
##   （无参数）   护士段：开场、刻度在退、车到位
##   --at=ending  结局 CG：医生告知 / 拖拽段 / 第一张道别 CG
func _stage3_demo(at: String) -> void:
	match at:
		"ending":
			LevelDirector.start_game(&"ng_05_ending", 2)
			await _wait_level(&"ng_05_ending")
			await _settle(2.4)
			await _shot("42_ending_doctor")
			for i in range(8):
				await _click(Vector2(640.0, 690.0))
				await _settle(1.4)
			await _shot("43_ending_drag")
			await _click(Vector2(640.0, 690.0))
			await _settle(0.6)
			# 结局壳里的拖拽句直接拖进妈妈的对话框（MOTHER_TARGET 中心）
			var cg: Node = (LevelDirector.get("_current_entry") as Node).get("_cg")
			var phrase := cg.get("_phrase_control") as Control
			await _drag(phrase.get_global_rect().get_center(), Vector2(542.0, 550.0))
			await _settle(4.0)
			await _shot("44_ending_cg_one")
		_:
			LevelDirector.start_game(&"ng_03_rescue", 2)
			await _wait_level(&"ng_03_rescue")
			await _settle(1.5)
			await _shot("40_ng03_rescue_start")
			await _settle(5.0)
			await _shot("41_ng03_rescue_ticks")
			await _settle(6.0)
			await _shot("42_ng03_rescue_taken")
