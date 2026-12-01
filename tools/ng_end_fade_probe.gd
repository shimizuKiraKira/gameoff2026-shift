extends Control
## 二周目结局「白闪 / 黑场」幕布层级回归探针（开发用，不参与正式流程）：
##   godot --path . --resolution 1280x720 res://tools/ng_end_fade_probe.tscn
##   godot --path . --resolution 1280x720 res://tools/ng_end_fade_probe.tscn -- --legacy
##
## 守的是玩家截图里的那个残影：白闪扫过来时背景、床帘、气泡都被白光吞掉，
## 气泡里的台词（Label 子节点）却清清楚楚浮在上面，直到白闪顶点才一起消失。
##
## 根因：旧版把白闪 / 压黑画在 NgEndingCG._draw() 里，而 Godot 先画父节点的
## _draw、再画子节点 —— 画在 _draw 里的幕布永远盖不住任何 Label。
##
## 现在断言四件事：
##   1. 白闪期间（alpha≈0.83）医生 / 妈妈两句台词所在的矩形里**没有暗像素**
##      （台词要么被幕布盖住、要么已跟白闪同步淡出；旧版这里会拍到 #171717 的黑字）；
##   2. 幕布确实排在全部台词之后、白字卡之前（树内顺序），且不吃鼠标；
##   3. 进入 CG 后对话台词清零；
##   4. 黑场落定后白字卡仍画在黑之上（「感谢游玩」不会被压黑吞掉）。
##
## `--legacy` 是探针自检：把幕布挪回全部台词之下、取消同步淡出，精确复刻旧版画面，
## 这个模式必须 FAIL —— 否则说明探针根本没在盯字幕残留。
##
## 截图落 docs/shots/ng_end_fade_flash.png（修复后）/ _legacy.png（旧版）/ ng_end_fade_card.png。

const CG_SCENE := preload("res://scenes/ending/NgEndingCG.tscn")

## 台词矩形（与 ng_ending_cg.gd 的 DOCTOR_TEXT_RECT / MOTHER_TEXT_RECT 一致）
const DOCTOR_TEXT_RECT := Rect2(878.0, 46.0, 307.0, 126.0)
const MOTHER_TEXT_RECT := Rect2(203.0, 509.0, 676.0, 92.0)
## 台词墨色 #171717 ≈ 0.09；白闪 0.83 时理论值 ≈ 0.85，留足余量取 0.55
const INK_FLOOR := 0.55
## 旧版复刻用的白闪不透明度（与新版 0.5s 处的取样值一致）
const LEGACY_FLASH := 0.833

var _lang_before := ""
var _fails: Array[String] = []
var _legacy := false


func _ready() -> void:
	_lang_before = Settings.language
	Settings.set_language("zh")
	for a in OS.get_cmdline_user_args():
		if a == "--legacy":
			_legacy = true

	# LevelDirector 的转场幕布挂在 layer 30、默认不透明；探针自起一层更高的画布
	var layer := CanvasLayer.new()
	layer.layer = 40
	add_child(layer)

	var cg := CG_SCENE.instantiate()
	layer.add_child(cg)
	await get_tree().process_frame

	# 搭出玩家截图的那一拍：医生「我知道，这对你们来说太难了……」+ 妈妈「别让她受苦了。」
	cg.set("_doctor_current_line", 8)
	cg.set("_father_current_line", -1)
	cg.set("_mother_current_line", 9)
	cg.call("_refresh_all_texts")
	cg.call("_set_doctor_alpha", 1.0)
	cg.call("_set_doctor_text_alpha", 1.0)
	cg.call("_set_mother_alpha", 1.0)
	cg.call("_set_mother_text_alpha", 1.0)
	cg.set("_phase", NgEndingCG.Phase.RESOLVED)
	await get_tree().process_frame
	await get_tree().process_frame

	if _legacy:
		_run_legacy(cg)
		return

	# ---- 1. 白闪期间：台词必须和背景 / 气泡一起消失 ----------------------
	cg.call("_begin_white_transition")
	await _wait(0.5)
	var flash_alpha: float = float(cg.get("_white_flash_alpha"))
	var img := _capture()
	_shot(img, "ng_end_fade_flash")
	var doctor_min := _min_value_in(img, DOCTOR_TEXT_RECT)
	var mother_min := _min_value_in(img, MOTHER_TEXT_RECT)
	print("[ngendfade] 白闪 alpha=%.3f doctor_text_min=%.3f mother_text_min=%.3f"
			% [flash_alpha, doctor_min, mother_min])
	if flash_alpha < 0.7:
		_fail("取样时白闪还没推到 0.7（alpha=%.3f），取样点不对" % flash_alpha)
	if doctor_min < INK_FLOOR:
		_fail("白闪期间医生台词还浮在幕布上（min=%.3f < %.2f）——幕布没盖住子节点 Label" % [doctor_min, INK_FLOOR])
	if mother_min < INK_FLOOR:
		_fail("白闪期间妈妈台词还浮在幕布上（min=%.3f < %.2f）——幕布没盖住子节点 Label" % [mother_min, INK_FLOOR])

	# ---- 2. 白闪顶点：台词退场，进入第一张道别 CG ------------------------
	var t := 0.0
	while t < 4.0 and String(cg.probe_snapshot()["phase"]) != "CG_ONE":
		await _wait(0.1)
		t += 0.1
	if String(cg.probe_snapshot()["phase"]) != "CG_ONE":
		_fail("白闪之后没有进入 CG_ONE：" + str(cg.probe_snapshot()))
	var doctor_label: Label = cg.get("_doctor_label")
	var mother_label: Label = cg.get("_mother_label")
	if doctor_label.modulate.a > 0.001 or mother_label.modulate.a > 0.001:
		_fail("进入 CG 后对话台词没有清零：doctor=%.2f mother=%.2f"
				% [doctor_label.modulate.a, mother_label.modulate.a])

	# ---- 3. 幕布顺序 / 鼠标过滤（结构约束，防止以后又挪回 _draw） ---------
	var white_rect: ColorRect = cg.get("_white_flash_rect")
	var black_rect: ColorRect = cg.get("_black_rect")
	var farewell_label: Label = cg.get("_farewell_label")
	var ending_card: Label = cg.get("_ending_card")
	if white_rect == null or black_rect == null:
		_fail("白闪 / 黑场幕布节点不存在（又被画回 _draw 了？）")
	else:
		if white_rect.get_index() < mother_label.get_index():
			_fail("白闪幕布排在妈妈台词之前，盖不住字幕")
		if black_rect.get_index() < farewell_label.get_index():
			_fail("黑场幕布排在道别字幕之前，盖不住字幕")
		if ending_card.get_index() < black_rect.get_index():
			_fail("白字卡排在黑场幕布之前，会被黑场吞掉")
		if white_rect.mouse_filter != Control.MOUSE_FILTER_IGNORE \
				or black_rect.mouse_filter != Control.MOUSE_FILTER_IGNORE:
			_fail("幕布没有设 MOUSE_FILTER_IGNORE，会吃掉「点击继续」")

	# ---- 4. 黑场落定后，白字卡必须还能看见 -------------------------------
	cg.call("_show_disclaimer_card")
	await _wait(0.9)
	var card_img := _capture()
	_shot(card_img, "ng_end_fade_card")
	var bright := _count_bright_in(card_img, Rect2(120.0, 120.0, 1040.0, 480.0))
	print("[ngendfade] 黑场 alpha=%.3f 白字卡亮像素=%d" % [float(cg.get("_black_alpha")), bright])
	if float(cg.get("_black_alpha")) < 0.99:
		_fail("黑场没有落定（alpha=%.3f）" % float(cg.get("_black_alpha")))
	if bright < 200:
		_fail("黑场把白字卡也吞了（亮像素=%d < 200）" % bright)

	_finish()


## 自检模式：幕布挪回台词之下 + 不跑同步淡出，复刻旧版「背景没了、黑字还在」。
## 必须拍到暗像素并 FAIL，证明探针真的在盯这件事。
func _run_legacy(cg: Node) -> void:
	cg.move_child(cg.get("_white_flash_rect"), 0)
	cg.move_child(cg.get("_black_rect"), 1)
	print("[ngendfade] legacy 自检：幕布已挪到台词之下、取消同步淡出，预期 FAIL")
	cg.call("_set_white_flash_alpha", LEGACY_FLASH)
	await get_tree().process_frame
	await get_tree().process_frame
	var img := _capture()
	_shot(img, "ng_end_fade_flash")
	var doctor_min := _min_value_in(img, DOCTOR_TEXT_RECT)
	var mother_min := _min_value_in(img, MOTHER_TEXT_RECT)
	print("[ngendfade] legacy alpha=%.3f doctor_text_min=%.3f mother_text_min=%.3f"
			% [LEGACY_FLASH, doctor_min, mother_min])
	if doctor_min >= INK_FLOOR or mother_min >= INK_FLOOR:
		_fail("legacy 自检没有复刻出残字（探针失效：min=%.3f/%.3f）" % [doctor_min, mother_min])
	else:
		_fail("legacy 复刻出用户截图里的残字：白闪期间医生 / 妈妈台词仍浮在幕布上（min=%.3f/%.3f）"
				% [doctor_min, mother_min])
	_finish()


func _finish() -> void:
	if Settings.language != _lang_before:
		Settings.set_language(_lang_before)
	if _fails.is_empty():
		print("[ngendfade] PASS")
		get_tree().quit(0)
	else:
		for msg in _fails:
			printerr("[ngendfade] FAIL: " + msg)
		get_tree().quit(1)


# ---------------------------------------------------------------- 工具

func _wait(sec: float) -> void:
	await get_tree().create_timer(sec, false).timeout


func _capture() -> Image:
	RenderingServer.force_draw()
	var img := get_viewport().get_texture().get_image()
	return img


## 矩形内按实际视口尺寸缩放后取最暗像素（v = 三通道最大值；白=1，墨≈0.09）
func _min_value_in(img: Image, rect: Rect2) -> float:
	if img == null:
		_fail("取不到视口图像")
		return 1.0
	var scale := float(img.get_width()) / 1280.0
	var x0 := maxi(int(rect.position.x * scale), 0)
	var y0 := maxi(int(rect.position.y * scale), 0)
	var x1 := mini(int(rect.end.x * scale), img.get_width())
	var y1 := mini(int(rect.end.y * scale), img.get_height())
	var min_v := 1.0
	for y in range(y0, y1):
		for x in range(x0, x1):
			min_v = minf(min_v, img.get_pixel(x, y).v)
	return min_v


## 矩形内亮像素数量（白字卡用：v > 0.9）
func _count_bright_in(img: Image, rect: Rect2) -> int:
	if img == null:
		return 0
	var scale := float(img.get_width()) / 1280.0
	var x0 := maxi(int(rect.position.x * scale), 0)
	var y0 := maxi(int(rect.position.y * scale), 0)
	var x1 := mini(int(rect.end.x * scale), img.get_width())
	var y1 := mini(int(rect.end.y * scale), img.get_height())
	var count := 0
	for y in range(y0, y1):
		for x in range(x0, x1):
			if img.get_pixel(x, y).v > 0.9:
				count += 1
	return count


func _shot(img: Image, file_name: String) -> void:
	if img == null:
		return
	var shot_file := file_name + ("_legacy" if _legacy else "")
	var path := ProjectSettings.globalize_path("res://docs/shots/%s.png" % shot_file)
	img.save_png(path)
	print("[ngendfade] shot -> docs/shots/", shot_file, ".png")


func _fail(msg: String) -> void:
	_fails.append(msg)
