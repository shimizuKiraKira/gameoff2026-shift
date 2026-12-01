extends Node
## 三态「再次回忆」收尾流程回归（开发用，不参与正式流程）：
##   godot --path . --resolution 1280x720 res://tools/menu_third_probe.tscn
##
## 验的是整条链：
##   1. 三态主界面第一条念「再次回忆」、背景是 run3；
##   2. 点下去 → 白化层盖满（模糊 + 泛白真跑完）；
##   3. 白退下去后：进度拨回「从未玩过」（cleared 全没了、next_run=1）、
##      MenuState 回一态、背景/文案/去色滤镜全部换回一周目那页；
##   4. 存档落盘重读，态不许弹回三态；
##   5. 白幕收干净、菜单解锁 —— 不留半程的糊或白（无状态残留）；
##   6. 三态「继续游戏」/「读取游戏」置灰拒点：直接派发 activated、
##      直接调 _enter_dream 都不许入梦，态与 planned_run 一律不动；
##      回落一态 / 二态后两条恢复可点（不误伤其余两种态）。
##
## 开发态存档走 user://sweet_dream_dev.json，跑完会还原，不碰玩家档。

const MENU_SCENE := preload("res://scenes/menu/MainMenu.tscn")
const SHOT_DIR := "res://docs/shots/"
## 入场 1.1s + 淡入 1.2+1.6s + 开场白转场，等够再动手
const SETTLE := 3.6
## cover 1.8s + reveal 1.4s + 余量
const FLOW_TIMEOUT := 8.0

var _fail := 0
var _menu: Node = null


func _ready() -> void:
	LevelDirector.set_dialogue_auto_advance(true)
	await LevelDirector.ensure_ready()
	GameGlobal.wipe_save()
	Loc.set_language("zh")

	# 造一个「两段梦都走完了」的档：MenuState 应落在三态
	GameGlobal._data["cleared_run_1"] = true
	GameGlobal._data["cleared_run_2"] = true
	GameGlobal._data["next_run"] = 1
	GameGlobal.save_game()

	_menu = MENU_SCENE.instantiate()
	add_child(_menu)
	await get_tree().process_frame
	await get_tree().create_timer(SETTLE).timeout

	_expect("三态 · 态", MenuState.stage(), MenuState.THIRD)
	_expect("三态 · 背景", _bg_rel(), "run3/bg.png")
	_expect("三态 · 开始键", _first_label(), "再次回忆")
	_expect("三态 · 解锁", _menu.get("_locked"), false)

	# 三态没有「上一次的梦」可续：这两条必须点不动，也看得出来点不动
	_expect("三态 · 继续游戏拒点", _item(1).get("_enabled"), false)
	_expect("三态 · 继续游戏置灰", _item(1).get("_unavailable"), true)
	_expect("三态 · 继续游戏字变暗", _label_alpha(_item(1)) < 0.5, true)
	_expect("三态 · 读取游戏拒点", _item(2).get("_enabled"), false)
	_expect("三态 · 再次回忆仍可点", _item(0).get("_enabled"), true)
	await _shot("menu_third_idle")

	# 直接派发 activated、直接调 _enter_dream：两条绕路也都不许入梦
	var planned_before := GameGlobal.planned_run()
	_item(1).emit_signal("activated")
	_item(2).emit_signal("activated")
	_menu.call("_enter_dream", false)
	await get_tree().create_timer(0.7).timeout
	_expect("三态 · 派发后菜单未上锁", _menu.get("_locked"), false)
	_expect("三态 · 没有开演", LevelDirector.is_busy(), false)
	_expect("三态 · 态不变", MenuState.stage(), MenuState.THIRD)
	_expect("三态 · planned_run 不变", GameGlobal.planned_run(), planned_before)

	# 走真实派发：第一条的 activated 信号（点击的落点就是它）
	var first: Node = _item(0)
	first.emit_signal("activated")

	# 中程：白化层应已可见、菜单上锁
	await get_tree().create_timer(0.9).timeout
	var whiteout: Node = _menu.get_node("Whiteout")
	_expect("中程 · 白化层可见", whiteout.visible, true)
	_expect("中程 · 菜单上锁", _menu.get("_locked"), true)
	await _shot("menu_third_cover")

	# 等整条流程走完（cover + reveal 都 await 在 _begin_accompany 里）
	var waited := 0.0
	while waited < FLOW_TIMEOUT:
		if not bool(_menu.get("_locked")):
			break
		await get_tree().create_timer(0.1).timeout
		waited += 0.1
	_expect("流程结束 · 解锁", waited < FLOW_TIMEOUT, true)

	_expect("回落 · 态", MenuState.stage(), MenuState.FIRST)
	_expect("回落 · planned_run", GameGlobal.planned_run(), 1)
	_expect("回落 · 一周目通关标记", GameGlobal.has_cleared(1), false)
	_expect("回落 · 二周目通关标记", GameGlobal.has_cleared(2), false)
	_expect("回落 · 背景", _bg_rel(), "run1/bg.png")
	_expect("回落 · 开始键", _first_label(), "开始回忆")
	_expect("回落 · 去色滤镜关", _tone_on(), false)
	_expect("回落 · 白化层收干净", whiteout.visible, false)
	_expect("回落 · 继续游戏恢复可点", _item(1).get("_enabled"), true)
	_expect("回落 · 读取游戏恢复可点", _item(2).get("_enabled"), true)
	await _shot("menu_third_revealed")

	# 存档落盘重读：态不许弹回三态
	GameGlobal.load_save()
	_expect("重读存档 · 态", MenuState.stage(), MenuState.FIRST)

	# 二态（待入二周目）仍要能继续游戏 —— 别把封禁范围扩错
	GameGlobal._data["cleared_run_1"] = true
	GameGlobal._data["next_run"] = 2
	GameGlobal.save_game()
	_menu.call("on_menu_shown")
	await get_tree().process_frame
	_expect("二态 · 态", MenuState.stage(), MenuState.SECOND)
	_expect("二态 · 继续游戏可点", _item(1).get("_enabled"), true)
	_expect("二态 · 读取游戏可点", _item(2).get("_enabled"), true)

	GameGlobal.restore_wiped_backup()

	print("")
	print("================ 结果 ================")
	if _fail == 0:
		print("三态收尾流程全部通过。")
	else:
		print("失败 ", _fail, " 条")
	get_tree().quit(0 if _fail == 0 else 1)


func _bg_rel() -> String:
	var bg := _menu.get_node("Bg") as TextureRect
	return (bg.texture.resource_path if bg.texture != null else "") \
			.replace("res://assets/art/menu/", "")


func _first_label() -> String:
	var box := _menu.get_node("MenuBox")
	if box.get_child_count() == 0:
		return "<空>"
	return (box.get_child(0).get_node("Label") as Label).text


## 菜单项顺序由 menu_data.tres 定：0 开始 / 1 继续 / 2 读取 / 3 设置 / 4 退出
func _item(i: int) -> Node:
	return _menu.get_node("MenuBox").get_child(i)


func _label_alpha(item: Node) -> float:
	return (item.get_node("Label") as Label).modulate.a


## 菜单那层全局去色滤镜此刻开着没有
func _tone_on() -> bool:
	var f: CanvasLayer = LevelDirector.get("_filter") as CanvasLayer
	return f != null and f.visible


func _shot(what: String) -> void:
	await get_tree().process_frame
	RenderingServer.force_draw(true, 1.0 / 60.0)
	var img := get_viewport().get_texture().get_image()
	var out := SHOT_DIR + what + ".png"
	img.save_png(out)
	print("  shot -> ", out)


func _expect(what: String, got: Variant, want: Variant) -> void:
	if got == want:
		print("  PASS  ", what, " = ", got)
	else:
		_fail += 1
		print("  FAIL  ", what, " 期望 ", want, " 实际 ", got)
