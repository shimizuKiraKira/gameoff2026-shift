extends Node
## 主界面三态回归（开发用，不参与正式流程）：
##   godot --path . --resolution 1280x720 res://tools/menu_state_probe.tscn
##
## 验的是四件事：
##   1. MenuState.stage() 在五次 finish_run 之后是不是 1 → 2 → 3 → 2 → 3
##   2. 每个态换的背景图对不对（一 / 二 / 三）
##   3. 第一个条目（入梦）的字对不对（一 = 开始回忆；二 = 开始陪护；三 = 再次回忆）
##   4. 整页去色只开在二周目那两页：一周目页上是彩色的，通关过也不许变黑白
##   5. 二 / 三态整页浅底：标题与菜单项一起压成墨黑，一态保持原色
##
## 顺带把三张图存到 docs/shots/menu_state_*.png，方便人眼复核。
## 开发态存档走 user://sweet_dream_dev.json，跑完会还原，不碰玩家档。

const MENU_SCENE := preload("res://scenes/menu/MainMenu.tscn")
const SHOT_DIR := "res://docs/shots/"
## 入场 1.1s + 底部淡入 1.2+1.6s + 开场白转场 1.6s，等够再截图
const SETTLE := 3.6
## 标题「甜梦」：二 / 三态都是浅底封面，压成深墨；一态保持近白。
const TITLE_LIGHT := Color(0.996, 0.996, 0.984, 1.0)
const TITLE_INK := Color(0.09, 0.09, 0.10, 1.0)
## 菜单项字色：二 / 三态整组压成墨黑（idle 档），一态是美术稿橄榄灰。
const ITEM_IDLE := Color(0.537, 0.509, 0.239, 0.92)
const ITEM_INK_IDLE := Color(0.09, 0.09, 0.10, 0.92)

var _fail := 0
var _menu: Node = null


func _ready() -> void:
	# 回归工具不等玩家点击：字幕打完自动推进，保持原有跑批节奏
	LevelDirector.set_dialogue_auto_advance(true)
	await LevelDirector.ensure_ready()
	GameGlobal.wipe_save()
	Loc.set_language("zh")

	_menu = MENU_SCENE.instantiate()
	add_child(_menu)
	await get_tree().process_frame

	await _check("首次进入", 1, "run1/bg.png", "开始回忆", true)

	GameGlobal.finish_run(1)
	# 「一周目主界面」：clear 掉一周目、next_run 又被拨回 1（tools/restore_run1.py
	# 与真实玩家档都会是这个组合）。它仍然是「开始回忆」那一页，必须保持原色 ——
	# 判据如果写成「通关过任意一段梦」，这里就会被整页去色。
	GameGlobal._data["next_run"] = 1
	await _check("一周目·通关后回到原周目", 1, "run1/bg.png", "开始回忆", false)
	GameGlobal._data["next_run"] = 2

	await _check("一周目通关", 2, "run2/bg.png", "开始陪护", true)

	GameGlobal.finish_run(2)
	await _check("二周目通关", 3, "run3/bg.png", "再次回忆", true)

	GameGlobal.finish_run(1)
	await _check("再次通关一周目", 2, "run2/bg.png", "开始陪护", false)

	GameGlobal.finish_run(2)
	await _check("再次通关二周目", 3, "run3/bg.png", "再次回忆", false)

	# 模拟「关掉游戏再打开」：从磁盘重读，态不能退回去
	GameGlobal.load_save()
	_expect("重读存档", MenuState.stage(), 3)

	# 英文下也要能切（同一套 key，不写死中文）
	Loc.set_language("en")
	_menu.call("on_menu_shown")
	await get_tree().process_frame
	_expect("英文开始键", _first_label(), "Reminisce Again")

	GameGlobal.restore_wiped_backup()

	print("")
	print("================ 结果 ================")
	if _fail == 0:
		print("主界面三态全部通过。")
	else:
		print("失败 ", _fail, " 条")
	get_tree().quit(0 if _fail == 0 else 1)


## bg_rel 是相对 assets/art/menu/ 的路径：一 / 二态的正式图都叫 bg.png，
## 只比文件名分不出来，所以带上目录一起断言。
func _check(what: String, stage: int, bg_rel: String, label: String,
		shot: bool) -> void:
	_menu.call("on_menu_shown")
	await get_tree().process_frame
	await get_tree().create_timer(SETTLE).timeout

	_expect(what + " · 态", MenuState.stage(), stage)
	# 去色滤镜只属于二周目那两页；一周目那页的风筝、西瓜、云是彩色的，不能被抽掉
	_expect(what + " · 去色", _tone_on(), stage != MenuState.FIRST)
	var path: String = _bg_path()
	_expect(what + " · 背景", path.replace("res://assets/art/menu/", ""), bg_rel)
	var title := _menu.get_node("Title") as Label
	var want_ink := TITLE_INK if stage != MenuState.FIRST else TITLE_LIGHT
	_expect(what + " · 标题色",
			title.get_theme_color("font_color").is_equal_approx(want_ink), true)
	_expect(what + " · 开始键", _first_label(), label)
	var first_item_label := _menu.get_node("MenuBox").get_child(0).get_node("Label") as Label
	var want_item := ITEM_INK_IDLE if stage != MenuState.FIRST else ITEM_IDLE
	_expect(what + " · 菜单项色",
			first_item_label.get_theme_color("font_color").is_equal_approx(want_item), true)

	if shot:
		# 直接读 viewport 会拿到上一张缓存帧（窗口被遮住时甚至是几秒前的白场），
		# 所以先强制重绘一帧再取图 —— 不用 await frame_post_draw，
		# 那个信号在窗口失焦时不触发，探针会挂死。
		await get_tree().process_frame
		RenderingServer.force_draw(true, 1.0 / 60.0)
		var img := get_viewport().get_texture().get_image()
		var out := SHOT_DIR + "menu_state_%d.png" % stage
		img.save_png(out)
		print("  shot -> ", out)


## 菜单那层全局去色滤镜此刻开着没有（set_menu_filter 只切 CanvasLayer.visible）
func _tone_on() -> bool:
	var f: CanvasLayer = LevelDirector.get("_filter") as CanvasLayer
	return f != null and f.visible


func _bg_path() -> String:
	var bg := _menu.get_node("Bg") as TextureRect
	return bg.texture.resource_path if bg.texture != null else ""


func _first_label() -> String:
	var box := _menu.get_node("MenuBox")
	if box.get_child_count() == 0:
		return "<空>"
	return (box.get_child(0).get_node("Label") as Label).text


func _expect(what: String, got: Variant, want: Variant) -> void:
	if got == want:
		print("  PASS  ", what, " = ", got)
	else:
		_fail += 1
		print("  FAIL  ", what, " 期望 ", want, " 实际 ", got)
