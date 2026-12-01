extends Node
## 二周目第一关开场白「两行居中」的像素级回归探针（开发用）。
##
##   godot --path . --resolution 1280x720 res://tools/ng01_intro_probe.tscn -- --tag=x --lang=zh
##
## 不靠肉眼看截图：把 1280×720 视口截图里的亮像素按行分组，先单独量两行
## 各自的 ink 包围盒，再量同屏时的行间空白和整体包围盒中心，和画面中心
## (640, 360) 比。判据：两行、每行水平中心误差 ≤1px、整体中心误差 ≤1px、
## 行间空白 ≥8px、文字不越出画面。

const LEVEL_KEY := &"ng_01_hands"
const VIEW_W := 1280
const VIEW_H := 720
const LUMA_MIN := 0.45
const CENTER_TOL := 1.0
const MIN_GAP := 8

var _tag := "x"
var _lang := "zh"
var _fails := 0
var _entry: Node = null


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			_tag = a.substr(6)
		elif a.begins_with("--lang="):
			_lang = a.substr(7)

	LevelDirector.set_dialogue_auto_advance(true)
	await LevelDirector.ensure_ready()
	Loc.set_language(_lang)

	GameGlobal.wipe_save()
	GameGlobal._data["cleared_run_1"] = true
	GameGlobal._data["next_run"] = 2
	GameGlobal.begin_new_dream()
	LevelDirector.start_game(LEVEL_KEY, 2)

	for i in range(200):
		await get_tree().process_frame
		_entry = LevelDirector.get("_current_entry")
		if _entry != null:
			break
	if _entry == null:
		_fail("关卡没装进来")
		_finish()
		return

	var intro := _entry.get_node("BlackoutLayer/IntroText") as Label
	var intro2 := _entry.get_node("BlackoutLayer/IntroText2") as Label
	if intro == null or intro2 == null:
		_fail("找不到 IntroText / IntroText2")
		_finish()
		return

	# 文案在进场 0.85s 后出现，再用 1.0s 淡到全亮；等到完全不透明再拍。
	for i in range(60):
		if not intro.text.is_empty() and not intro2.text.is_empty() \
				and intro.modulate.a >= 0.999 and intro2.modulate.a >= 0.999:
			break
		await get_tree().create_timer(0.1, false).timeout

	intro.visible = true
	intro2.visible = true
	print("[ng01-intro] text=", intro.text, " / ", intro2.text)
	print("[ng01-intro] label1=", intro.get_global_rect(),
			" label2=", intro2.get_global_rect(),
			" font_size=", intro.get_theme_font_size("font_size"))

	var b1 := _shot_single(intro, intro2, "line1")
	var b2 := _shot_single(intro2, intro, "line2")
	var all_img := _grab("ng01_intro_%s_%s.png" % [_tag, _lang])

	var groups := _row_groups(all_img)
	_check(groups.size() == 2, "同屏文字应为 2 行，实测 %d 行" % groups.size())
	if groups.size() == 2:
		_check(_bbox_of(groups[0]) == b1 and _bbox_of(groups[1]) == b2,
				"同屏两行与单独测量的包围盒一致")
		var gap := b2.position.y - b1.end.y - 1
		print("[ng01-intro] gap=%dpx" % gap)
		_check(gap >= MIN_GAP, "行间空白 %dpx，应 ≥%dpx" % [gap, MIN_GAP])

		var all := b1.merge(b2)
		var ccx := float(all.position.x + all.end.x) / 2.0
		var ccy := float(all.position.y + all.end.y) / 2.0
		print("[ng01-intro] total bbox=(%d,%d)-(%d,%d) center=(%.1f,%.1f) target=(640,360)"
				% [all.position.x, all.position.y, all.end.x, all.end.y, ccx, ccy])
		_check(absf(ccx - 640.0) <= CENTER_TOL,
				"整体水平居中（中心 x=%.1f，期望 640）" % ccx)
		_check(absf(ccy - 360.0) <= CENTER_TOL,
				"整体垂直居中（中心 y=%.1f，期望 360）" % ccy)
		_check(all.position.x >= 0 and all.position.y >= 0 \
				and all.end.x < VIEW_W and all.end.y < VIEW_H,
				"文字没有越出画面：%s" % all)
	_finish()


func _shot_single(target: Label, other: Label, suffix: String) -> Rect2i:
	other.visible = false
	target.visible = true
	var img := _grab("ng01_intro_%s_%s_%s.png" % [_tag, _lang, suffix])
	other.visible = true
	var groups := _row_groups(img)
	if groups.size() != 1:
		_fail("%s 应只有 1 行，实测 %d 行" % [suffix, groups.size()])
		return Rect2i()
	return _bbox_of(groups[0])


func _grab(file_name: String) -> Image:
	RenderingServer.force_draw()
	var img := get_viewport().get_texture().get_image()
	if img == null:
		_fail("截图拿不到图像")
		return Image.new()
	var path := "res://docs/shots/" + file_name
	img.save_png(path)
	print("[ng01-intro] shot -> ", path)
	return img


## 每行记 [y, 亮像素数, 该行最左 x, 该行最右 x]，再按 y 连成行组。
func _row_groups(img: Image) -> Array:
	var rows: Array = []
	for y in range(img.get_height()):
		var count := 0
		var lo := VIEW_W
		var hi := -1
		for x in range(img.get_width()):
			var c := img.get_pixel(x, y)
			if (c.r + c.g + c.b) / 3.0 > LUMA_MIN:
				count += 1
				lo = mini(lo, x)
				hi = maxi(hi, x)
		if count > 0:
			rows.append([y, count, lo, hi])

	var groups: Array = []
	var cur: Array = []
	var last_y := -10
	for row in rows:
		if int(row[0]) > last_y + 1:
			if not cur.is_empty():
				groups.append(cur)
			cur = []
		cur.append(row)
		last_y = int(row[0])
	if not cur.is_empty():
		groups.append(cur)
	return groups


func _bbox_of(group: Array) -> Rect2i:
	var lo := VIEW_W
	var hi := -1
	var top := int((group[0] as Array)[0])
	var bottom := top
	for row in group:
		lo = mini(lo, int(row[2]))
		hi = maxi(hi, int(row[3]))
		bottom = int(row[0])
	var b := Rect2i(lo, top, hi - lo + 1, bottom - top + 1)
	var idx := 1 if b.position.y > 360 else 0
	var cx := float(b.position.x + b.end.x) / 2.0
	print("[ng01-intro] line%d bbox=(%d,%d)-(%d,%d) center_x=%.1f"
			% [idx + 1, b.position.x, b.position.y, b.end.x, b.end.y, cx])
	_check(absf(cx - 640.0) <= CENTER_TOL,
			"第 %d 行水平居中（中心 x=%.1f，期望 640）" % [idx + 1, cx])
	return b


func _check(ok: bool, what: String) -> void:
	if ok:
		print("[ng01-intro] OK   ", what)
	else:
		_fails += 1
		printerr("[ng01-intro] FAIL ", what)


func _fail(msg: String) -> void:
	_fails += 1
	printerr("[ng01-intro] FAIL ", msg)


func _finish() -> void:
	GameGlobal.restore_wiped_backup()
	print("[ng01-intro] %s fail=%d"
			% ["OK" if _fails == 0 else "FAILED", _fails])
	get_tree().quit(1 if _fails > 0 else 0)
