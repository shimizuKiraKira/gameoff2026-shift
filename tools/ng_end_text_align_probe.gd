extends Control
## 结局医生气泡的「台词块在气泡里的垂直位置」探针（开发用，不参与正式流程）：
##   godot --path . --resolution 1280x720 res://tools/ng_end_text_align_probe.tscn -- --tag=after
##
## 只搭 NgEndingCG 的对话场景，不跑演出：直接把医生 / 爸爸两条台词点亮取帧，
## 覆盖用户点名的两句中文（01c「身体已经经不住…」、04「决定不该由我们替你们做…」）。
## 截图落 docs/shots/ng_end_text_align_<line>[_tag][_lang].png，
## 同时打印台词块的实际像素上下沿与气泡中心，便于判断「是否真的上下居中」。

const CG_SCENE := preload("res://scenes/ending/NgEndingCG.tscn")
const DOCTOR_BUBBLE_CENTER_Y := 109.0   # 医生气泡本体（描边 25..191）的中心 y
## 用户点名的两句：LINE_KEYS 下标 10（01c）与 4（04）
const TARGET_LINES := {
	"01c": 10,
	"04": 4,
	"01": 0,   # 三行的对照样本，确认多行台词不被顶出去
}

var _tag := ""
var _lang := "zh"
var _lang_before := ""


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			_tag = a.substr(6)
		elif a.begins_with("--lang="):
			_lang = a.substr(7)

	_lang_before = Settings.language
	Settings.set_language(_lang)

	# LevelDirector 的转场幕布挂在 layer 30、默认不透明；探针自己起一层更高的画布，
	# 免得拍到的永远是那块幕布。
	var layer := CanvasLayer.new()
	layer.layer = 40
	add_child(layer)

	var cg := CG_SCENE.instantiate()
	layer.add_child(cg)
	await get_tree().process_frame

	# 只留医生 + 爸爸两个气泡，和玩家看到的构图一致（妈妈要拖拽后才出场）
	cg.set("_doctor_current_line", -1)
	cg.set("_father_current_line", 2)
	cg.set("_mother_current_line", -1)
	cg.call("_set_doctor_alpha", 1.0)
	cg.call("_set_doctor_text_alpha", 1.0)
	cg.call("_set_father_alpha", 1.0)
	cg.call("_set_father_text_alpha", 1.0)

	var doctor_label: Label = cg.get("_doctor_label")
	for line_name in TARGET_LINES:
		cg.set("_doctor_current_line", int(TARGET_LINES[line_name]))
		cg.call("_refresh_all_texts")
		await get_tree().process_frame
		await get_tree().process_frame
		_report(line_name, doctor_label)
		print("[align] text=", doctor_label.text.substr(0, 18), " doctor_alpha=", cg.get("_doctor_alpha"), " text_alpha=", cg.get("_doctor_text_alpha"), " phase=", cg.get("_phase"), " visible=", cg.visible, " rect=", doctor_label.get_rect())
		await _shot("ng_end_text_align_%s" % line_name)

	if Settings.language != _lang_before:
		Settings.set_language(_lang_before)
	get_tree().quit(0)


## 台词块的上下沿：Label 垂直居中时，块心应落在 rect 中心（= 气泡中心 116）。
func _report(line_name: String, label: Label) -> void:
	var font: Font = label.get_theme_font("font")
	var font_size: int = label.get_theme_font_size("font_size")
	var spacing: int = label.get_theme_constant("line_spacing")
	var lines := label.get_line_count()
	var block_h := lines * font.get_height(font_size) + maxi(lines - 1, 0) * spacing
	var rect := label.get_rect()
	var top := rect.position.y
	match label.vertical_alignment:
		VERTICAL_ALIGNMENT_CENTER:
			top = rect.position.y + (rect.size.y - block_h) * 0.5
		VERTICAL_ALIGNMENT_BOTTOM:
			top = rect.end.y - block_h
	var bottom := top + block_h
	print("[align] %s lang=%s lines=%d block=%.1f  top=%.1f bottom=%.1f  block_center=%.1f  bubble_center=%.1f  delta=%+.1f  within=%s" % [
		line_name, _lang, lines, block_h, top, bottom,
		(top + bottom) * 0.5, DOCTOR_BUBBLE_CENTER_Y,
		(top + bottom) * 0.5 - DOCTOR_BUBBLE_CENTER_Y,
		str(top >= 18.0 and bottom <= 214.0),
	])


func _shot(shot_name: String) -> void:
	RenderingServer.force_draw()
	var img := get_viewport().get_texture().get_image()
	if img == null:
		return
	var file_name := "%s%s%s.png" % [
		shot_name,
		("_" + _tag) if not _tag.is_empty() else "",
		("_en" if _lang == "en" else ""),
	]
	var path := ProjectSettings.globalize_path("res://docs/shots/" + file_name)
	img.save_png(path)
	# 抓图最怕拍到一层空画布：数几个暗像素，确认画面真的画出来了再报成功。
	var ink := 0
	for y in range(0, img.get_height(), 4):
		for x in range(0, img.get_width(), 4):
			if img.get_pixel(x, y).v < 0.9:
				ink += 1
	print("[align] shot -> docs/shots/", file_name, " size=", img.get_size(), " 暗像素采样=", ink)
