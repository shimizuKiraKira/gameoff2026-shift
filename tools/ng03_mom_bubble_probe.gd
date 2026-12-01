extends Node
## NG3「妈妈在」两个气泡的字号预览探针（开发用，非 headless 才出图）。
##
##   godot --path . --resolution 1280x720 res://tools/ng03_mom_bubble_probe.tscn -- --px=52 --tag=before
##
## 走真实关卡把开场停在白场上（不推进任何交互），再把 BubbleMom / BubbleMom2
## 手动亮起来、按指定字号填两句妈妈台词，拍一张 1280×720 全帧。
## 用来给「字太大」这类纯视觉问题做改前/改后对照；节点与 offset 都是场景里的真货，
## 预览和游戏里一致。

const LEVEL_KEY := &"ng_03_rescue"
const LINE_KEYS := ["ng_rescue.line.mom1", "ng_rescue.line.mom2"]

var _px: int = -1
var _diag: bool = false
var _loc_code: String = ""
var _tag: String = "cur"
var _entry: Node = null


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--px="):
			_px = int(a.substr(5))
		elif a.begins_with("--tag="):
			_tag = a.substr(6)
		elif a == "--diag":
			_diag = true
		elif a.begins_with("--lang="):
			_loc_code = a.substr(7)

	if not _loc_code.is_empty():
		Loc.set_language(_loc_code)
	LevelDirector.set_dialogue_auto_advance(true)
	Engine.time_scale = 1.0
	await LevelDirector.ensure_ready()

	GameGlobal.wipe_save()
	GameGlobal._data["cleared_run_1"] = true
	GameGlobal._data["next_run"] = 2
	GameGlobal.begin_new_dream()

	LevelDirector.start_game(LEVEL_KEY, 2)
	for i in range(300):
		await get_tree().process_frame
		_entry = LevelDirector.get("_current_entry")
		if _entry != null:
			break
	if _entry == null:
		printerr("[mom-bubble] FAIL: 关卡没装进来")
		GameGlobal.restore_wiped_backup()
		get_tree().quit(1)
		return
	await get_tree().create_timer(0.8, false).timeout

	var black := _entry.get_node_or_null("BlackoutLayer/Black") as ColorRect
	if black != null:
		black.color.a = 0.0

	var bubbles: Array[Node2D] = []
	for n in ["BubbleMom", "BubbleMom2"]:
		var b := _entry.get_node_or_null(n) as Node2D
		if b == null:
			printerr("[mom-bubble] FAIL: 缺节点 " + n)
			GameGlobal.restore_wiped_backup()
			get_tree().quit(1)
			return
		bubbles.append(b)
	for i in range(bubbles.size()):
		_style(bubbles[i], LINE_KEYS[i])
		bubbles[i].visible = true
		bubbles[i].modulate.a = 1.0
	await get_tree().create_timer(0.4, false).timeout
	RenderingServer.force_draw()
	await RenderingServer.frame_post_draw

	var img := get_viewport().get_texture().get_image()
	if img == null:
		printerr("[mom-bubble] FAIL: 取图为空")
		GameGlobal.restore_wiped_backup()
		get_tree().quit(1)
		return
	var path := "res://docs/shots/ng03_mom_%s.png" % _tag
	img.save_png(path)
	print("[mom-bubble] px=%d shot -> %s" % [_px, path])
	GameGlobal.restore_wiped_backup()
	get_tree().quit(0)


## 与 ng_rescue01_stage._bubble_style / _fit_bubble_text 同步的排版。
## 不传 --px 时直接调关卡自己的 _fit_bubble_text，出图 = 游戏里真实效果。
func _style(b: Node2D, key: String) -> void:
	var label := b.get_node_or_null("Text") as Label
	if label == null:
		return
	label.add_theme_font_override("font", Fonts.story())
	label.add_theme_color_override("font_color", Color(0.07, 0.07, 0.09))
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.text = Loc.t(key)
	label.visible_characters = -1
	var stage := _entry.get_node_or_null("Stage")
	if _px > 0 or stage == null:
		label.add_theme_font_size_override("font_size", _px)
	else:
		stage.call("_fit_bubble_text", label)
	print("[mom-bubble] ", key, " -> ", label.text,
			"  label=", label.offset_right - label.offset_left,
			"x", label.offset_bottom - label.offset_top,
			"  font=", label.get_theme_font_size("font_size"))
	if _diag:
		_dump_fit(label)


## 各字号下的真实折行尺寸，用于定 fit 的判据
func _dump_fit(label: Label) -> void:
	var f := Fonts.story()
	var max_w := label.offset_right - label.offset_left - 12.0
	var max_h := label.offset_bottom - label.offset_top - 8.0
	print("[mom-bubble] diag max_w=%.1f max_h=%.1f spacing=%d" % [
			max_w, max_h, label.get_theme_constant("line_spacing")])
	for size in range(52, 39, -1):
		var ext := f.get_multiline_string_size(label.text, HORIZONTAL_ALIGNMENT_CENTER, max_w, size)
		var asc := f.get_ascent(size)
		var desc := f.get_descent(size)
		print("  px=%d extent=(%.1f,%.1f) h=%.1f asc+desc=%.1f lines_by_h=%.2f" % [
				size, ext.x, ext.y, f.get_height(size), asc + desc, ext.y / (asc + desc)])
