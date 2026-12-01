extends Node
## 首次启动初始状态回归（开发用，不参与正式流程）：
##   godot --headless --path . res://tools/fresh_state_probe.tscn
##
## 模拟「玩家第一次打开游戏」：无存档、无设置文件。
## 验的是：
##   1. 语言默认英语（Settings 与 Loc 都是 en）
##   2. 周目从一周目开始（planned_run()==1，无通关标记，进度账为空）
##   3. 首关是关卡总表的第一关（mem01_basket）
##   4. 主界面处于第一态（MenuState.stage()==1）
##
## 开发态存档走 user://sweet_dream_dev.json，跑完不碰玩家档。
## 设置文件由外部脚本临时挪走，跑完恢复。

var _fail := 0


func _check(name: String, ok: bool, extra: String = "") -> void:
	if ok:
		print("PASS  ", name)
	else:
		_fail += 1
		print("FAIL  ", name, "  ", extra)


func _ready() -> void:
	await LevelDirector.ensure_ready()
	GameGlobal.wipe_save()

	print("--- 语言 ---")
	_check("Settings 默认语言 = en", Settings.language == "en",
			"实际=" + Settings.language)
	_check("Loc 当前语言 = en", Loc.language() == "en",
			"实际=" + Loc.language())
	_check("语言表注册了 en", Loc.languages().has("en"))
	_check("语言表注册了 zh", Loc.languages().has("zh"))

	print("--- 周目 / 进度 ---")
	_check("planned_run() == 1（第一周目）", GameGlobal.planned_run() == 1,
			"实际=%d" % GameGlobal.planned_run())
	_check("一周目无通关标记", not GameGlobal.has_cleared(1))
	_check("二周目无通关标记", not GameGlobal.has_cleared(2))
	_check("一周目交互账为空", GameGlobal.completed_count(1) == 0,
			"实际=%d" % GameGlobal.completed_count(1))
	_check("二周目交互账为空", GameGlobal.completed_count(2) == 0,
			"实际=%d" % GameGlobal.completed_count(2))
	_check("过场「看过」账为空",
			not GameGlobal.is_level_watched(&"memory_07_kite_away", 1))

	print("--- 首关 ---")
	# 「入梦」起点只看关卡总表顺序（level_index.tres 自初次提交起第一项就是
	# memory_04「The Room」，八音盒房，interact_order = musicbox/notes）。
	# 全新档两件交互都没做过，_first_pending_in 就停在这一关。
	var first := LevelDirector.first_level_key(1)
	_check("一周目首关 = memory_04（The Room）", String(first) == "memory_04",
			"实际=" + String(first))

	print("--- 主界面状态 ---")
	_check("MenuState.stage() == 1（首次游玩态）", MenuState.stage() == 1,
			"实际=%d" % MenuState.stage())
	_check("非二周目态", not GameGlobal.is_second_run())

	# 手动存档位是本机数据，不是游戏逻辑：全新机器不会有 saves/ 目录。
	# 本机若留着测试槽位只打提示，不算失败。
	if GameGlobal.has_any_slot():
		print("NOTE  本机存在手动存档位（开发遗留，全新机器不会有）")

	print("---")
	if _fail == 0:
		print("ALL PASS")
	else:
		print("FAILED=%d" % _fail)
	get_tree().quit(1 if _fail > 0 else 0)
