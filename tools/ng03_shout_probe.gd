extends Node
## 二周目第三关「台词弹窗洪流」探针（开发用）。
##   godot --headless --path . res://tools/ng03_shout_probe.tscn
##   ... -- --lang=en          切英文再验一遍字号与折行
##   ... -- --mode=info        只验第二轮 2 张信息弹窗（位置/文案/2 秒自动淡出/reset）
##   ... -- --shots            非 headless 时出图（需要 --resolution 1280x720）
##
## 只测台词弹窗层本身，不起整关（整关那条链在 ng03r2_probe 里跑）：
##   1. 五组各落 3 张：3/6/9/12/15 递增，且本组三张不压「这一件之后还要用」的交互点
##   2. 洪水 20 张落完 = 35 张；两套覆盖率都验：
##      · 几何并集（按 322×191 整张卡）必须 100% —— 摆位不留结构空洞
##      · 可见并集（按 IMG_2779 真正不透明的 268×153 内区）≥ 94% —— 用户定「不用 100%」
##   3. 每张卡的字都装得进文字安全区（中英各验一次）
##   4. reset() 能把 35 张一次清干净（失败回环要用）
## 断言失败以 FAIL 打印并 quit(1)。

const LAYER_SCRIPT := preload("res://scripts/levels_ng/ng_shout_layer.gd")
const CARD_TEX := preload("res://assets/art/n_office_stage3/交互四/IMG_2779.PNG")
## Sprite 底图 322×191；IMG_2779 四边是透明的（左32/右22/上22/下17），
## 真正画出来的是 x 32..299 / y 22..174 这块 268×153。
## 该内区相对「居中 Sprite」的中心偏移 = ((32+299)/2-161, (22+174)/2-95.5)。
const CARD_W := 322.0
const CARD_H := 191.0
const OPAQUE_W := 268.0
const OPAQUE_H := 153.0
const OPAQUE_OFF := Vector2(4.5, 2.5)
const VISIBLE_COVER_MIN := 0.94
const COVER_STEP := 4.0
const SHOT := "res://docs/shots/"

## 各交互「要看得见才点得到」的点（场景里节点的全局坐标）
const POINTS := {
	"cart": Vector2(212, 231),
	"bottle_a": Vector2(568, 320),
	"bottle_b": Vector2(712, 320),
	"plunger_a": Vector2(946.77, 502.98),
	"plunger_c": Vector2(1035.12, 545.91),
	"clamp": Vector2(324, 499),
	"pen": Vector2(805, 105),
	"box_a": Vector2(918, 171),
	"box_b": Vector2(905, 217),
}
## 第 g 组落下时，还没做的那几件分别要用到哪些点
const NEEDED := {
	1: ["bottle_a", "bottle_b", "plunger_a", "plunger_c", "clamp", "pen", "box_a", "box_b"],
	2: ["plunger_a", "plunger_c", "clamp", "pen", "box_a", "box_b"],
	3: ["clamp", "pen", "box_a", "box_b"],
	4: ["pen", "box_a", "box_b"],
	5: [],
}

var _layer: Node2D = null
var _lang := "zh"
var _shots := false
var _mode := "all"
var _fails := 0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--lang="):
			_lang = a.substr(7)
		elif a == "--shots":
			_shots = true
		elif a.begins_with("--mode="):
			_mode = a.substr(7)
	Loc.set_language(_lang)
	_build()
	_hide_global_overlays()

	if _mode == "info":
		await _test_info()
	else:
		await _test_bursts()
		await _test_flood()
		_test_text_fit()
		_test_reset()

	print("================ ng03_shout (%s / %s) ================" % [_lang, _mode])
	if _fails == 0:
		print("[ng03shout] PASS")
	else:
		print("[ng03shout] FAIL ", _fails, " 项")
	get_tree().quit(0 if _fails == 0 else 1)


## 这个探针不起关卡，但全局层整页铺纸白（PauseMenu 的卡片、GameFrame 的画框、
## 转场白幕），出图前统统藏掉，否则拍到的是纯白一张。
func _hide_global_overlays() -> void:
	const HIDE := ["PauseMenu", "GameFrame", "GlobalTransition",
			"HighlightEffect", "SpeechLayer", "NarrationBox", "DialogueBubble"]
	for n in get_tree().root.find_children("*", "", true, false):
		if String(n.name) in HIDE:
			n.set("visible", false)
		elif n is CanvasLayer:
			n.visible = false


func _build() -> void:
	var root := Node2D.new()
	root.name = "TestRoot"
	add_child(root)
	# 出图时垫一层灰底：本探针不起关卡，viewport 清屏色近白，
	# 白纸卡贴在白底上完全看不出来（探针数值不受影响，只为看图）。
	if _shots:
		var bg := ColorRect.new()
		bg.name = "ShotBackdrop"
		bg.color = Color(0.34, 0.35, 0.36)
		bg.size = Vector2(1280, 720)
		bg.z_index = -20
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(bg)
	_layer = Node2D.new()
	_layer.name = "Shouts"
	_layer.z_index = 40
	_layer.set_script(LAYER_SCRIPT)
	_layer.set("card_texture", CARD_TEX)
	root.add_child(_layer)
	await get_tree().process_frame


# ---------------------------------------------------------------- 第二轮信息弹窗

## --mode=info：只验第二轮那 2 张单发信息弹窗（位置 / 文案 / 2 秒自动淡出 /
## 轮间淡出不误伤 / reset 清场 / 中英字号）。不跑第三轮的 burst / flood。
func _test_info() -> void:
	const EXPECT_POS := [Vector2(1110, 105), Vector2(170, 105), Vector2(1110, 605)]
	const EXPECT_ROT := [-0.8, 0.9, -1.0]
	const EXPECT_KEY := ["ng_rescue.info.1", "ng_rescue.info.2", "ng_rescue.info.3"]
	const LIFE := 0.16 + 2.0 + 0.35 + 0.30
	for no in [1, 2, 3]:
		_layer.call("reset")
		_layer.call("show_info", no)
		await _wait(0.30)
		var cards: Array = _layer.call("active_cards")
		_check(cards.size() == 1,
				"第 %d 张落完应只有 1 张在场（实为 %d）" % [no, cards.size()])
		if not cards.is_empty():
			var c: Dictionary = cards[0]
			var got_pos: Vector2 = c["pos"]
			var want_pos: Vector2 = EXPECT_POS[no - 1]
			var want_key := String(EXPECT_KEY[no - 1])
			_check(int(c["no"]) == no, "第 %d 张应落在 %d 号卡位" % [no, no])
			_check(String(c["key"]) == want_key,
					"第 %d 张文案键应为 %s" % [no, want_key])
			_check(got_pos.distance_to(want_pos) < 0.5,
					"第 %d 张位置应为 %s（实为 %s）" % [no, want_pos, got_pos])
			_check(absf(float(c["rot"]) - float(EXPECT_ROT[no - 1])) < 0.05,
					"第 %d 张旋转应为 %.1f°（实为 %.1f°）"
							% [no, float(EXPECT_ROT[no - 1]), float(c["rot"])])
			_check(String(c["text"]) == Loc.t(want_key),
					"第 %d 张文字应取当前语言（实为 %s）" % [no, c["text"]])
			_check_info_text_fit(no - 1, want_key)
		if _shots:
			await _shot("ng03info_%d" % no)
		await _wait(LIFE)
		_check(int(_layer.call("visible_count")) == 0,
				"第 %d 张应自己淡出（场上还剩 %d 张）"
						% [no, int(_layer.call("visible_count"))])

	# 通关那一刻 dismiss_popups() 会调 fade_out()，不许把信息卡一起冲掉
	_layer.call("reset")
	_layer.call("show_info", 1)
	await _wait(0.25)
	_layer.call("fade_out", 0.35)
	await _wait(0.45)
	_check(int(_layer.call("visible_count")) == 1,
			"轮间淡出不许收掉信息弹窗（玩家还得读 2 秒）")
	await _wait(LIFE)
	_check(int(_layer.call("visible_count")) == 0, "被淡出放过的信息卡仍要自己淡出")

	# reset 必须连旧协程一起废掉：下一轮 begin_round() 会调它
	_layer.call("show_info", 2)
	await _wait(0.25)
	_layer.call("reset")
	_check(int(_layer.call("visible_count")) == 0, "reset 应立刻清掉信息弹窗")
	await _wait(LIFE)
	_check(int(_layer.call("visible_count")) == 0, "reset 后旧的自动淡出协程不许复活卡片")


func _check_info_text_fit(i: int, key: String) -> void:
	var lb: Label = _layer.call("card_label", i)
	if lb == null:
		_check(false, "第 %d 张没有 Label" % (i + 1))
		return
	var font := lb.get_theme_font("font")
	var size := lb.get_theme_font_size("font_size")
	if font == null:
		_check(false, "第 %d 张没有字体" % (i + 1))
		return
	var extent := font.get_multiline_string_size(lb.text,
			HORIZONTAL_ALIGNMENT_CENTER, 236.0, size)
	_check(lb.text == Loc.t(key) and extent.x <= 236.5 and extent.y <= 108.5,
			"第 %d 张文字要装进 236x108（实为 %.0fx%.0f，字号 %d）"
					% [i + 1, extent.x, extent.y, size])


# ---------------------------------------------------------------- 五组

func _test_bursts() -> void:
	for g in range(1, 6):
		_layer.call("burst", g)
		await _wait(0.55)
		var n := int(_layer.call("visible_count"))
		_check(n == g * 3, "第 %d 组落完应为 %d 张，实为 %d" % [g, g * 3, n])
		_check_group_points(g)
		if _shots:
			await _shot("ng03shout_g%d" % g)


## 本组三张不许压在「还没做的那几件」的关键点上（台词卡是点得穿的，
## 但看不见就等于让人瞎摸）。限本组：前面几组的卡本来就压在已经做完的东西上。
func _check_group_points(group: int) -> void:
	var cards: Array = _layer.call("active_cards")
	var need: Array = NEEDED[group]
	var hit := 0
	for c in cards:
		var no := int(c["no"])
		if no <= (group - 1) * 3 or no > group * 3:
			continue
		for key in need:
			var p: Vector2 = POINTS[key]
			if _covers(c, p, false):
				hit += 1
				print("[ng03shout]   第 %d 组第 %d 张压住 %s %s"
						% [group, no - (group - 1) * 3, key, p])
	_check(hit == 0, "第 %d 组不该压住还没做的交互点（命中 %d 处）" % [group, hit])


# ---------------------------------------------------------------- 洪水

func _test_flood() -> void:
	var dur := float(_layer.call("flood"))
	print("[ng03shout] 洪水时长 %.2fs" % dur)
	await _wait(dur + 0.15)
	var n := int(_layer.call("visible_count"))
	_check(n == 35, "洪水落完应为 35 张，实为 %d" % n)
	var cards: Array = _layer.call("active_cards")
	var cov := _coverage(cards, false)
	print("[ng03shout] 几何并集覆盖 %.2f%%（322×191 整张）" % (cov * 100.0))
	_check(cov >= 0.9999, "35 张摆位不该留结构空洞（实为 %.2f%%）" % (cov * 100.0))
	var vis := _coverage(cards, true)
	print("[ng03shout] 可见并集覆盖 %.2f%%（268×153 不透明内区）" % (vis * 100.0))
	_check(vis >= VISIBLE_COVER_MIN,
			"可见覆盖应 ≥ %.0f%%（实为 %.2f%%）" % [VISIBLE_COVER_MIN * 100.0, vis * 100.0])
	if _shots:
		await _shot("ng03shout_flood")


## 逐点判「有没有被任一张卡盖住」；卡带旋转，按局部坐标判。
## visible_only=true 时按贴图真正不透明的内区算（含偏心），否则按整张 Sprite 矩形。
func _coverage(cards: Array, visible_only: bool) -> float:
	var total := 0
	var covered := 0
	var y := COVER_STEP * 0.5
	while y < 720.0:
		var x := COVER_STEP * 0.5
		while x < 1280.0:
			total += 1
			for c in cards:
				if _covers(c, Vector2(x, y), visible_only):
					covered += 1
					break
			x += COVER_STEP
		y += COVER_STEP
	if covered < total and not visible_only:
		_debug_holes(cards)
	return float(covered) / float(maxi(total, 1))


## 调试：把没盖住的点打出来（最多 12 个）
func _debug_holes(cards: Array) -> void:
	var shown := 0
	var y := COVER_STEP * 0.5
	while y < 720.0 and shown < 12:
		var x := COVER_STEP * 0.5
		while x < 1280.0 and shown < 12:
			var hit := false
			for c in cards:
				if _covers(c, Vector2(x, y), false):
					hit = true
					break
			if not hit:
				print("[ng03shout]   空洞 (%.0f, %.0f)" % [x, y])
				shown += 1
			x += COVER_STEP
		y += COVER_STEP


func _covers(c: Dictionary, p: Vector2, visible_only: bool) -> bool:
	var pos: Vector2 = c["pos"]
	var s := float(c["scale"])
	var a := deg_to_rad(-float(c["rot"]))
	var d := p - pos
	var lx := d.x * cos(a) - d.y * sin(a)
	var ly := d.x * sin(a) + d.y * cos(a)
	if visible_only:
		lx -= OPAQUE_OFF.x * s
		ly -= OPAQUE_OFF.y * s
		return absf(lx) <= OPAQUE_W * s * 0.5 and absf(ly) <= OPAQUE_H * s * 0.5
	return absf(lx) <= CARD_W * s * 0.5 and absf(ly) <= CARD_H * s * 0.5


# ---------------------------------------------------------------- 文案

## 每张卡的字都必须装进文字安全区（中英各跑一遍；长句由层自己降字号）
func _test_text_fit() -> void:
	var half_w := float(_layer.get("text_half_w"))
	var half_h := float(_layer.get("text_half_h"))
	var bad := 0
	for i in 35:
		var lb: Label = _layer.call("card_label", i)
		if lb == null:
			continue
		var font := lb.get_theme_font("font")
		var size := lb.get_theme_font_size("font_size")
		if font == null or lb.text.is_empty():
			bad += 1
			print("[ng03shout]   第 %d 张没字" % (i + 1))
			continue
		var ext := font.get_multiline_string_size(
				lb.text, HORIZONTAL_ALIGNMENT_CENTER, half_w * 2.0, size)
		if ext.x > half_w * 2.0 + 0.5 or ext.y > half_h * 2.0 + 0.5:
			bad += 1
			print("[ng03shout]   第 %d 张溢出 %.0fx%.0f（限 %.0fx%.0f）"
					% [i + 1, ext.x, ext.y, half_w * 2.0, half_h * 2.0])
	_check(bad == 0, "35 张的字都要装进 %dx%d（溢 %d 张）"
			% [int(half_w * 2.0), int(half_h * 2.0), bad])


# ---------------------------------------------------------------- 清场

func _test_reset() -> void:
	_layer.call("reset")
	await _wait(0.1)
	var n := int(_layer.call("visible_count"))
	_check(n == 0, "reset() 后应为 0 张，实为 %d" % n)


# ---------------------------------------------------------------- 工具

func _check(ok: bool, msg: String) -> void:
	if ok:
		print("[ng03shout] OK   ", msg)
	else:
		_fails += 1
		printerr("[ng03shout] FAIL ", msg)


func _wait(sec: float) -> void:
	if sec > 0.0:
		await get_tree().create_timer(sec, false).timeout


func _shot(name: String) -> void:
	if not _shots:
		return
	if DisplayServer.get_name() == "headless":
		return
	# 全局层可能在探针启动之后才被 LevelDirector 建出来，所以每拍之前都再藏一次
	_hide_global_overlays()
	await get_tree().process_frame
	# 读 viewport 必须等「这一帧真正画完」，否则拿到的是上一帧/空白
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SHOT))
	var img := get_viewport().get_texture().get_image()
	if img != null:
		print("[ng03shout] shot -> ", SHOT + name + ".png")
		img.save_png(SHOT + name + ".png")
