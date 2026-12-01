extends Node
## 端到端冒烟测试（开发用，不参与正式流程）
##   godot --headless --path . res://tools/smoke.tscn
## 把「进菜单 → 一周目全部关卡跑完 → 回菜单 → 二周目第一关」整条链路走一遍。

const TIME_SCALE := 5.0

var _finished: Array[String] = []


func _ready() -> void:
	# 回归工具不等玩家点击：字幕打完自动推进，保持原有跑批节奏
	LevelDirector.set_dialogue_auto_advance(true)
	Engine.time_scale = TIME_SCALE
	LevelDirector.level_started.connect(func(k: StringName) -> void:
		print("[smoke] level_started ", k))
	LevelDirector.level_finished.connect(func(k: StringName) -> void:
		print("[smoke] level_finished ", k))
	await LevelDirector.ensure_ready()
	print("[smoke] layers ready, planned_run=", GameGlobal.planned_run())

	GameGlobal.wipe_save()
	GameGlobal.begin_new_dream()
	print("[smoke] wiped -> planned_run=", GameGlobal.planned_run())

	await _run_all_levels()
	_check_cleared()

	print("[smoke] ---- 二周目 ----")
	print("[smoke] planned_run=", GameGlobal.planned_run())
	await _run_second_run()

	# 周目循环：1 → 2 → 1 → 2 ……（二周目还没做完，所以手动验一遍翻面）
	GameGlobal.finish_run(2)
	print("[smoke] after finish_run(2) planned=", GameGlobal.planned_run())
	GameGlobal.finish_run(1)
	print("[smoke] after finish_run(1) planned=", GameGlobal.planned_run())

	print("[smoke] finished interacts: ", _finished)
	print("[smoke] DONE")
	GameGlobal.restore_wiped_backup()
	get_tree().quit(0)


func _run_all_levels() -> void:
	LevelDirector.start_game()
	var spins := 0
	while spins < 500:
		spins += 1
		await get_tree().create_timer(0.25).timeout
		var id := _finish_active()
		if id != "":
			continue
		if GameGlobal.has_cleared(1):
			break
		if spins % 40 == 0:
			var lv := "<none>"
			if LevelDirector._current_data != null:
				lv = String(LevelDirector._current_data.level_key)
			print("[smoke] ... spin ", spins, " level=", lv,
					" interacts=", LevelDirector._interacts.size(),
					" busy=", LevelDirector._busy,
					" completed=", GameGlobal.completed_count())
	print("[smoke] levels done after ", spins, " spins")


## 二周目整条链路：五关全跑完 → 结尾（黑屏 + 「糖糖，晚安」）→ 回菜单。
##
## 抢救关是限时的，但 finish() 是直接上报完成，探针不参与计时；
## 第五关没有交互，靠它自己的时间轴跑完（time_scale 5 倍，约 10 秒真实时间）。
func _run_second_run() -> void:
	LevelDirector.return_to_menu()
	await get_tree().create_timer(2.0).timeout
	print("[smoke] back at menu, cleared_run_1=", GameGlobal.has_cleared(1),
			" planned_run=", GameGlobal.planned_run())

	GameGlobal.begin_new_dream()
	LevelDirector.start_game()
	var spins := 0
	while spins < 900:
		spins += 1
		await get_tree().create_timer(0.25).timeout
		var id := _finish_active()
		if id != "":
			print("[smoke] 2nd run finished ", id,
					" completed_ng=", GameGlobal.completed_count(2))
			continue
		if GameGlobal.has_cleared(2):
			break
	print("[smoke] 2nd run done after ", spins, " spins, cleared_2=",
			GameGlobal.has_cleared(2),
			" planned_now=", GameGlobal.planned_run())
	if not GameGlobal.has_cleared(2):
		printerr("[smoke] FAIL: 二周目没有走到结尾")


func _finish_active() -> String:
	if LevelDirector._interacts.is_empty():
		return ""
	for id in LevelDirector._interacts:
		var node := LevelDirector._interacts[id] as Node
		if node == null:
			continue
		if bool(node.get("unlocked")) and not bool(node.get("solved")):
			node.call("finish")
			_finished.append(String(id))
			return String(id)
	return ""


func _check_cleared() -> void:
	print("[smoke] cleared=", GameGlobal.has_cleared(1),
			" planned=", GameGlobal.planned_run(),
			" completed=", GameGlobal.completed_count(1))
	if not GameGlobal.has_cleared(1):
		printerr("[smoke] FAIL: 通关标记没有置上")
