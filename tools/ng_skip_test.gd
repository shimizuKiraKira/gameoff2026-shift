extends Node
## 开发用：验「整关在存档里已经全做完」时进场会发生什么。
##   godot --headless --path . res://tools/ng_skip_test.tscn
##
## 这是玩家真实会遇到的路径：把二周目第一关打完，再从菜单点「入梦」。

func _ready() -> void:
	# 回归工具不等玩家点击：字幕打完自动推进，保持原有跑批节奏
	LevelDirector.set_dialogue_auto_advance(true)
	await LevelDirector.ensure_ready()
	GameGlobal.wipe_save()
	GameGlobal._data["cleared_run_1"] = true
	GameGlobal._data["next_run"] = 2
	GameGlobal.begin_new_dream()
	var done: Dictionary = GameGlobal._data.get("completed_ng", {})
	for id in ["ng01_musicbox", "ng01_towel", "ng01_oximeter", "ng01_blanket"]:
		done[id] = true
	GameGlobal._data["completed_ng"] = done
	GameGlobal.save_game()

	LevelDirector.start_game(&"", 2)
	await get_tree().create_timer(9.0, false).timeout
	var d = LevelDirector.get("_current_data")
	print("[skip] current=", d.level_key if d != null else "none",
			" busy=", LevelDirector.get("_busy"),
			" pending=", LevelDirector.get("_pending_finish"))
	get_tree().quit(0)
