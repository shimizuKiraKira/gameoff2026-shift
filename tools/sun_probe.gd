extends Node
## 「给太阳选词」关卡回归探针（开发用）：
##   godot --path . --resolution 1280x720 res://tools/sun_probe.tscn
##
## 验的是「太阳展示够再说心声」这条时序，以及这一关只剩对话框字幕：
##   1. 开局仍是漫画分格：左格糖糖、中间白沟把画框切成两格、右格一枚**没上色**的太阳
##   2. 三个选项仍在云朵气泡里；数据层的开场/完成/收尾/彩蛋台词全清空
##   3. 点正解后 0.85s / 1.65s：太阳已上色，但奶奶那句「糖糖！过来帮奶奶个忙！」**还没出现**
##   4. 2.6s：心声框淡入完毕、文案正确；期间没有任何底部旁白会话
##   5. 之后不需要玩家点击，白屏自动盖下并切到下一关
##
## 故意**不开** set_dialogue_auto_advance：这一关已经没有需要点的字幕，
## 白屏是演出演完自己来的，探针只要看着就行。
## 出图：docs/shots/sun_scene.png / sun_after.png

const SHOT := "res://docs/shots/"
## 词卡中心（交互实例 865,545；chip_size 158×62、chip_y 34、shuffle=false）
const CORRECT_CHIP := Vector2(697.0, 610.0)
const SWEET_CHIP := Vector2(865.0, 610.0)
const GREEN_CHIP := Vector2(1033.0, 610.0)

var _fail: int = 0
var _gate: Node = null
var _saw_white: bool = false
var _saw_black: bool = false
var _watching: bool = false
var _cover: ColorRect = null


func _ready() -> void:
	await LevelDirector.ensure_ready()
	# 冷启动等半拍，避开初始化尾巴里的 clear_narration
	await get_tree().create_timer(0.5).timeout
	GameGlobal.wipe_save()
	Loc.set_language("zh")
	# --lang=en：换英文再拍一轮，看长句在气泡/天空话框里排不排得下
	# 直接改 Loc，不走 Settings —— 上面刚把 Loc 强制成 zh，Settings 会以为
	# 「已经是 en 了」而提前返回，结果语言没换过来
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--lang="):
			Loc.set_language(a.substr(7))
	_gate = get_tree().root.get_node_or_null("DialogueGate")
	var tr: Node = get_tree().root.get_node_or_null("GlobalTransition")
	if tr != null:
		_cover = tr.get_node_or_null("Rect") as ColorRect

	await LevelDirector.start_game(&"memory_03", 1)
	# 进关白幕淡出 0.95s，等画面稳下来（没有开场白了）
	await _settle(1.5)

	var entry: Node = LevelDirector.get("_current_entry")
	if entry == null:
		_fail += 1
		print("  FAIL  没装上进关节点")
		_finish()
		return

	# ---- 1. 开局：分格 + 无颜色太阳 --------------------------------------
	var outline := entry.get_node_or_null("SunOutline") as Sprite2D
	var colored := entry.get_node_or_null("Scenery/SunReveal/Sun") as Sprite2D
	var tang := entry.get_node_or_null("TangTang") as Sprite2D
	var split_panel := entry.get_node_or_null("ComicSplit") as CanvasLayer
	var speech := entry.get_node_or_null("SkySpeech") as Node2D
	var fill := entry.get_node_or_null("Interacts/Sun") as Node2D

	var ok_start: bool = outline != null and outline.visible \
			and colored != null and colored.modulate.a < 0.05 \
			and tang != null and tang.visible and split_panel != null and split_panel.visible \
			and speech != null and not speech.visible
	if ok_start:
		print("  PASS  开局：左格糖糖 + 中间分格线 + 右格无颜色太阳，彩色太阳未出现")
	else:
		_fail += 1
		print("  FAIL  开局布局不对：outline=", outline != null and outline.visible,
				" colored_a=", colored.modulate.a if colored != null else -1.0,
				" tang=", tang != null, " split=", split_panel != null,
				" speech_hidden=", speech != null and not speech.visible)

	# ---- 1.5 两行版式严格居中：head 中心必须等于横线（输入框）中心 --------
	if fill != null and bool(fill.get("two_line")):
		var m: Dictionary = fill.call("_metrics")
		var head_w := Fonts.story().get_string_size(
				Loc.t("The sun feels "), HORIZONTAL_ALIGNMENT_LEFT, -1, int(m["size"])).x
		var head_center: float = float(m["head_x"]) + head_w * 0.5
		var line_center: float = float(m["bx"]) + float(fill.get("blank_width")) * 0.5
		var delta: float = absf(head_center - line_center)
		if delta <= 1.0:
			print("  PASS  两行居中：head 中心 %.1f == 横线中心 %.1f（误差 %.2fpx）" \
					% [head_center, line_center, delta])
		else:
			_fail += 1
			print("  FAIL  两行没对齐：head 中心 %.1f vs 横线中心 %.1f（差 %.2fpx）" \
					% [head_center, line_center, delta])

	# ---- 2. 气泡 + 三个选项；其余字幕全部清空 -----------------------------
	var paper: Texture2D = fill.get("paper_texture") if fill != null else null
	var idata: Resource = fill.get("data") if fill != null else null
	var chips: Array = idata.call("option_list") if idata != null else []
	var ok_bubble: bool = paper != null and paper.resource_path.ends_with("ui_thought_bubble.png") \
			and chips.size() == 3
	if ok_bubble:
		print("  PASS  主角所想的云朵气泡就位，三个选项仍在（", chips.size(), " 个）")
	else:
		_fail += 1
		print("  FAIL  气泡 / 选项不对：paper=", paper.resource_path if paper != null else "<无>",
				" chips=", chips.size())
	_check_no_lines(idata)
	await _shot("sun_scene.png")

	# ---- 2.5 彩蛋：糖糖在人物头顶说一句，退回时收掉 ------------------------
	var tangtang := entry.get_node_or_null("TangtangBubble") as Node2D
	var tb_text: Label = tangtang.get_node_or_null("Text") as Label if tangtang != null else null
	var tb_who: Label = tangtang.get_node_or_null("Tag/Name") as Label if tangtang != null else null
	# 右下角那个「继续小勾」不可点，已经删掉 —— 别再被谁加回来
	var tb_next: Node = tangtang.get_node_or_null("Next") if tangtang != null else null

	_click(SWEET_CHIP)
	await _settle(2.6)   #  ENGLISH 的长句逐字要 1.9s，等它打完再截图才看得出排不排得下
	var want_sweet := Loc.t("The sun only looks like that when it first comes up, right?")
	var sweet_ok: bool = tangtang != null and tangtang.visible \
			and tangtang.modulate.a > 0.5 \
			and tb_text != null and tb_text.text == want_sweet \
			and tb_who != null and tb_who.text == Loc.t("Tangtang") \
			and tb_next == null \
			and speech != null and not speech.visible
	_assert_no_subtitle("甜彩蛋气泡中")
	await _shot("sun_egg.png")
	if sweet_ok:
		print("  PASS  选甜的：糖糖在人物上方说「感觉甜甜的，不过太阳应该不是这样的吧...」（名牌「糖糖」，右下小勾已移除）")
	else:
		_fail += 1
		print("  FAIL  甜彩蛋气泡不对：visible=", tangtang.visible if tangtang != null else "?",
				" a=", tangtang.modulate.a if tangtang != null else -1.0,
				" text=", tb_text.text if tb_text != null else "?",
				" who=", tb_who.text if tb_who != null else "?",
				" next=", tb_next != null,
				" sky=", speech.visible if speech != null else "?")

	await _settle(4.4)   # 累计 4.9s > silent_preview_hold 4.3s
	var sweet_back: bool = tangtang != null and not tangtang.visible \
			and fill != null and not bool(fill.get("_previewing"))
	if sweet_back:
		print("  PASS  甜彩蛋退回：气泡收掉、词卡回到可选状态")
	else:
		_fail += 1
		print("  FAIL  甜彩蛋没退回：bubble_visible=", tangtang.visible if tangtang != null else "?",
				" previewing=", fill.get("_previewing") if fill != null else "?")

	_click(GREEN_CHIP)
	await _settle(2.6)   # 中文短句够；英文绿断行后逐字约 1s，也在窗口内
	var want_green := Loc.t("But something feels a little off...")
	var green_ok: bool = tangtang != null and tangtang.visible \
			and tb_text != null and tb_text.text == want_green \
			and tb_who != null and tb_who.text == Loc.t("Tangtang")
	if green_ok:
		print("  PASS  选绿的：糖糖说「不过感觉哪里怪怪的……」")
	else:
		_fail += 1
		print("  FAIL  绿彩蛋气泡不对：visible=", tangtang.visible if tangtang != null else "?",
				" text=", tb_text.text if tb_text != null else "?")
	await _shot("sun_egg_green.png")
	await _settle(4.4)
	var green_back: bool = tangtang != null and not tangtang.visible \
			and fill != null and not bool(fill.get("_previewing"))
	if green_back:
		print("  PASS  绿彩蛋退回：气泡与绿太阳一起收回")
	else:
		_fail += 1
		print("  FAIL  绿彩蛋没退回：bubble_visible=", tangtang.visible if tangtang != null else "?",
				" previewing=", fill.get("_previewing") if fill != null else "?")

	# ---- 3. 点正解：太阳先上色，心声框要等 2 秒 ----------------------------
	_click(CORRECT_CHIP)
	await _settle(0.85)
	var ok_sun: bool = colored != null and colored.modulate.a > 0.5
	var ok_wait: bool = speech != null and not speech.visible
	_assert_no_subtitle("点词后 0.85s")
	if ok_sun and ok_wait:
		print("  PASS  0.85s：太阳已上色（a=", colored.modulate.a, "），心声框仍未出现")
	else:
		_fail += 1
		print("  FAIL  0.85s 时序不对：sun_a=", colored.modulate.a if colored != null else -1.0,
				" speech_visible=", speech.visible if speech != null else "?")

	await _settle(0.80)   # 累计 1.65s，仍该只有太阳
	_assert_no_subtitle("点词后 1.65s")
	if speech != null and not speech.visible:
		print("  PASS  1.65s：太阳仍在静静展示，没有提前弹话框 / 没有抢着转场")
	else:
		_fail += 1
		print("  FAIL  1.65s 心声框提前出现")

	await _settle(0.95)   # 累计 2.6s：2.0s 起淡入 0.45s，此刻应已完整显示
	var label: Label = speech.get_node_or_null("Text") as Label if speech != null else null
	var ok_speech: bool = speech != null and speech.visible \
			and speech.modulate.a > 0.5 \
			and label != null and label.text == Loc.t("Tangtang! Come give Grandma a hand!")
	_assert_no_subtitle("心声框显示时")
	if ok_speech:
		print("  PASS  2.6s：天空浮出「糖糖！过来帮奶奶个忙！」，且没有别的字幕")
	else:
		_fail += 1
		print("  FAIL  2.6s 心声框不对：visible=", speech.visible if speech != null else "?",
				" a=", speech.modulate.a if speech != null else -1.0,
				" text=", label.text if label != null else "?")
	await _shot("sun_after.png")

	# ---- 4. 白屏转场：配置 + 实证（不再需要玩家点台词） ---------------------
	var data: Resource = LevelDirector.get("_current_data")
	var black_out: bool = bool(data.get("fade_out_black")) if data != null else true
	if not black_out:
		print("  PASS  本关收尾配置是白色幕布（_cover_color → 白屏）")
	else:
		_fail += 1
		print("  FAIL  本关被设成黑屏收尾")

	_watching = true
	var before := _current_key()
	for i in range(40):
		var now := _current_key()
		if not now.is_empty() and now != before:
			break
		await _settle(0.25)
	await _settle(0.2)
	_watching = false
	if _saw_white and not _saw_black and _current_key() != before:
		print("  PASS  心声框演完后白屏自动盖上并切到下一关（", before, " → ", _current_key(), "）")
	else:
		_fail += 1
		print("  FAIL  白屏转场没观察到：white=", _saw_white, " black=", _saw_black,
				" level=", _current_key())

	_finish()


# ---------------------------------------------------------------- 工具

func _current_key() -> String:
	var d: Resource = LevelDirector.get("_current_data")
	return String(d.get("level_key")) if d != null else ""


## 这一关只允许存在天空那块话框：所有 DialogueLine 数据与零散提示都得是空的
func _check_no_lines(idata: Resource) -> void:
	var lv: Resource = LevelDirector.get("_current_data") as Resource
	if lv == null or idata == null:
		_fail += 1
		print("  FAIL  拿不到关卡 / 交互数据")
		return
	var opening: Array = lv.get("opening_lines")
	var closing: Array = lv.get("closing_lines")
	var completion: Array = idata.get("completion_lines")
	var prompt := String(idata.get("prompt"))
	var extras: int = 0
	var bubble_lines: int = 0
	for raw in idata.call("option_list"):
		var opt := raw as Resource
		if opt == null:
			continue
		var lines: Array = opt.get("lines")
		if not lines.is_empty():
			# 彩蛋台词现在交给糖糖的对话气泡：只允许「一句 + preview_bubble」，
			# 多出来的、或者仍想走底部旁白的，都算残留。
			if bool(opt.get("preview_bubble")) and lines.size() == 1:
				bubble_lines += 1
			else:
				extras += lines.size()
		if not String(opt.get("preview_hint")).strip_edges().is_empty():
			extras += 1
	if opening.is_empty() and closing.is_empty() and completion.is_empty() \
			and prompt.strip_edges().is_empty() and extras == 0 and bubble_lines == 2:
		print("  PASS  底部旁白全清空；只剩甜 / 绿两条糖糖气泡台词")
	else:
		_fail += 1
		print("  FAIL  字幕配置不对：opening=", opening.size(), " closing=", closing.size(),
				" completion=", completion.size(), " prompt=", prompt,
				" extras=", extras, " bubble_lines=", bubble_lines)


## 底部旁白 / 人物对话框在这一关都不该被推进器激活
func _assert_no_subtitle(tag: String) -> void:
	var active: bool = _gate != null and bool(_gate.get("is_active"))
	if active:
		_fail += 1
		print("  FAIL  ", tag, "：竟然还有字幕会话在跑")


## 逐帧盯着转场幕布：盖到 0.75 以上就记一次颜色。
## 用 _process 而不是协程 —— GDScript 里协程不能「不 await 地丢在后台跑」。
func _process(_delta: float) -> void:
	if not _watching or _cover == null:
		return
	var c := _cover.color
	if c.a <= 0.75:
		return
	if c.r > 0.95 and c.g > 0.95 and c.b > 0.95:
		_saw_white = true
	elif c.r < 0.1 and c.g < 0.1 and c.b < 0.1:
		_saw_black = true


func _settle(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func _click(pos: Vector2) -> void:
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


func _shot(name: String) -> void:
	await get_tree().process_frame
	RenderingServer.force_draw(true, 1.0 / 60.0)
	var img := get_viewport().get_texture().get_image()
	img.save_png(SHOT + name)
	print("  shot -> ", SHOT + name)


func _finish() -> void:
	print("")
	print("================ 结果 ================")
	if _fail == 0:
		print("太阳关 / 2 秒展示 + 只留对话框字幕，全部通过。")
	else:
		print("失败 ", _fail, " 条")
	get_tree().quit(0 if _fail == 0 else 1)
