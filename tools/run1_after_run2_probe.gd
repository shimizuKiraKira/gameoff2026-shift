extends Node
## 「二周目通关 → 再次回到一周目」全链回归（开发用）：
##   godot --path . --resolution 1280x720 res://tools/run1_after_run2_probe.tscn -- --tag=diag
##
## 用户实报：二周目结束后再回一周目，一周目的画面会跟着变黑白 / 黑屏。
## 这一支把整条链上所有会「盖住画面」的全局状态都量一遍：
##   GlobalFilter（desat / blur / white / visible）、GlobalTransition（黑幕 alpha / 颜色）、
##   MainMenu（背景 / 去色 / 白化层 / 锁）、以及最终一周目关卡的实机截图。
##
## 覆盖两条入口：
##   1. 三态「开始陪护」白化回一态 → 「开始回忆」入一周目；
##   2. 三态不点陪护，直接「继续游戏」进一周目（next_run 已被 finish_run(2) 拨回 1）。
##
## 存档用独立文件，不碰玩家档、也不与其它正在跑的开发工具抢 dev 档。

const MENU_SCENE := preload("res://scenes/menu/MainMenu.tscn")
const SHOT_DIR := "res://docs/shots/"
const PROBE_SAVE := "user://sweet_dream_run1_after_run2.json"

var _fail := 0
var _menu: Node = null
var _tag := "diag"


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			_tag = a.substr(6)
	GameGlobal._save_path = PROBE_SAVE
	GameGlobal.load_save()
	LevelDirector.set_dialogue_auto_advance(true)
	await LevelDirector.ensure_ready()
	Loc.set_language("zh")

	GameGlobal.wipe_save()
	_set_cleared_both()

	_menu = MENU_SCENE.instantiate()
	add_child(_menu)
	await get_tree().process_frame
	await _settle(3.2)
	_dump("A 三态菜单")
	await _shot("A_menu3")

	# 结局 CG 收尾走的就是这条：黑幕盖满 → 回菜单 → 黑幕淡出
	await LevelDirector.return_to_menu(Color(0.0, 0.0, 0.0))
	await _settle(0.4)
	_dump("A2 黑幕退回菜单后")
	await _shot("A2_menu3_black")
	_expect("A2 · 黑幕已退干净", _trans_alpha() < 0.02, true)

	# ---- 入口 1：三态「开始陪护」→ 一态 → 一周目 ----
	_emit_first()
	await _wait_menu_flow()
	_dump("B 回落一态")
	await _shot("B_menu1")
	_expect("B · 态", MenuState.stage(), MenuState.FIRST)
	_expect("B · 去色滤镜已关", _filter_visible(), false)
	_expect("B · desat 已复位", _param(&"desat") <= 0.01, true)
	_expect("B · 白幕已退干净", _trans_alpha() < 0.02, true)
	_expect("B · 幕布颜色回白", _trans_color().r > 0.9, true)

	_emit_first()
	await _wait_not_busy()
	await _settle(1.4)
	_dump("C 一周目第一关")
	await _shot("C_run1_first")
	_assert_run1_picture("C")

	# 用户截图那一关：一周目第四关·音乐房八音盒
	await LevelDirector.start_game(&"memory_04", 1)
	await _wait_not_busy()
	await _settle(1.8)
	_dump("D 一周目音乐盒关")
	await _shot("D_run1_musicbox")
	_assert_run1_picture("D")

	# ---- 入口 2：三态不点陪护，直接「继续游戏」进一周目 ----
	await LevelDirector.return_to_menu(Color(0.0, 0.0, 0.0))
	_set_cleared_both()
	_menu.call("on_menu_shown")
	await get_tree().process_frame
	await _settle(0.3)
	_dump("E 三态·不点陪护")
	_expect("E · 态", MenuState.stage(), MenuState.THIRD)
	var box := _menu.get_node("MenuBox")
	(box.get_child(1) as Node).emit_signal("activated")   # 继续游戏
	await _wait_not_busy()
	await _settle(1.4)
	_dump("F 三态直接进入的一周目")
	await _shot("F_run1_direct")
	_assert_run1_picture("F")

	GameGlobal.wipe_save()
	print("")
	print("================ 结果 ================")
	if _fail == 0:
		print("二周目 → 一周目全链通过。")
	else:
		print("失败 ", _fail, " 条")
	get_tree().quit(0 if _fail == 0 else 1)


# ---------------------------------------------------------------- 状态读取

func _set_cleared_both() -> void:
	GameGlobal._data["cleared_run_1"] = true
	GameGlobal._data["cleared_run_2"] = true
	GameGlobal._data["next_run"] = 1
	GameGlobal.save_game()


func _filter_visible() -> bool:
	var f := LevelDirector.get("_filter") as CanvasLayer
	return f != null and f.visible


func _param(p: StringName) -> float:
	var f: Node = LevelDirector.get("_filter") as Node
	if f == null:
		return -1.0
	return float(f.call("value_of", p))


func _trans_alpha() -> float:
	var t: Node = LevelDirector.get("_transition") as Node
	if t == null:
		return -1.0
	return float(t.call("alpha"))


func _trans_color() -> Color:
	var t: Node = LevelDirector.get("_transition") as Node
	if t == null:
		return Color(0, 0, 0, 0)
	return (t.get_node("Rect") as ColorRect).color


func _dump(what: String) -> void:
	var bg := _menu.get_node("Bg") as TextureRect
	var bg_path := bg.texture.resource_path if bg.texture != null else "<无>"
	var whiteout := _menu.get_node("Whiteout") as Control
	print("[dump] %s | stage=%d run=%d | filter.visible=%s desat=%.3f blur=%.3f white=%.3f vignette=%.3f | trans.alpha=%.3f rgb=(%.1f,%.1f,%.1f) | menu.visible=%s bg=%s whiteout=%s locked=%s" % [
		what, MenuState.stage(), GameGlobal.planned_run(),
		str(_filter_visible()), _param(&"desat"), _param(&"blur"),
		_param(&"white"), _param(&"vignette"),
		_trans_alpha(), _trans_color().r, _trans_color().g, _trans_color().b,
		str(_menu.visible), bg_path.replace("res://assets/art/menu/", ""),
		str(whiteout.visible), str(_menu.get("_locked")),
	])


## 一周目画面必须是「彩色 + 没有黑白滤镜 + 没有黑幕」：
## 截图里量到的色度（max−min 的均值）太小 = 整页被去色；亮度太低 = 黑屏。
func _assert_run1_picture(tag: String) -> void:
	_expect(tag + " · 去色已退", _param(&"desat") <= 0.05, true)
	_expect(tag + " · 冷白已退", _param(&"white") <= 0.05, true)
	_expect(tag + " · 幕布已退", _trans_alpha() < 0.02, true)
	var m := await _picture_metrics()
	_expect(tag + " · 画面有颜色", m["chroma"] > 3.0, true)
	_expect(tag + " · 画面不是黑屏", m["luma"] > 40.0, true)
	print("[dump] %s · chroma=%.2f luma=%.2f" % [tag, m["chroma"], m["luma"]])


## 取一帧真实渲染结果，量平均色度与亮度（缩到 64×36 再逐像素算）
func _picture_metrics() -> Dictionary:
	await get_tree().process_frame
	RenderingServer.force_draw(true, 1.0 / 60.0)
	var img := get_viewport().get_texture().get_image()
	img.resize(64, 36, Image.INTERPOLATE_BILINEAR)
	var chroma := 0.0
	var luma := 0.0
	for y in range(36):
		for x in range(64):
			var c := img.get_pixel(x, y)
			chroma += maxf(c.r, maxf(c.g, c.b)) - minf(c.r, minf(c.g, c.b))
			luma += (c.r + c.g + c.b) / 3.0
	return {"chroma": chroma / (64.0 * 36.0) * 255.0,
			"luma": luma / (64.0 * 36.0) * 255.0}


# ---------------------------------------------------------------- 流程辅助

func _emit_first() -> void:
	var box := _menu.get_node("MenuBox")
	(box.get_child(0) as Node).emit_signal("activated")


func _wait_menu_flow(timeout: float = 9.0) -> void:
	var t0 := Time.get_ticks_msec()
	# 先等它上锁（点击已经派发），再等整条 cover+reveal 走完解锁
	while not bool(_menu.get("_locked")) and (Time.get_ticks_msec() - t0) < 1000:
		await get_tree().process_frame
	while bool(_menu.get("_locked")) and (Time.get_ticks_msec() - t0) < timeout * 1000.0:
		await get_tree().process_frame


func _wait_not_busy(timeout: float = 25.0) -> void:
	var t0 := Time.get_ticks_msec()
	while (Time.get_ticks_msec() - t0) < timeout * 1000.0:
		if not bool(LevelDirector.get("_busy")):
			return
		await get_tree().process_frame


func _settle(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _shot(what: String) -> void:
	await get_tree().process_frame
	RenderingServer.force_draw(true, 1.0 / 60.0)
	var img := get_viewport().get_texture().get_image()
	var out := SHOT_DIR + "run1after2_%s_%s.png" % [_tag, what]
	img.save_png(out)
	print("  shot -> ", out)


func _expect(what: String, got: Variant, want: Variant) -> void:
	if got == want:
		print("  PASS  ", what, " = ", got)
	else:
		_fail += 1
		print("  FAIL  ", what, " 期望 ", want, " 实际 ", got)
