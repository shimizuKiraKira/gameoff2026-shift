extends Node
## 二周目第一关「柜子格底部奶奶对话框」的取图 / 断言探针（开发用）。
##   godot --path . --resolution 1280x720 res://tools/ng_bubble_probe.tscn -- --tag=before
##
## 走真实的开场（黑幕退 → 八音盒解锁），再把第一句奶奶台词停在底部气泡上拍一张。
## 用来核对对话框贴图 / 半透明感 / 站位，改前改后用同一个探针出对照图。

const LEVEL_KEY := &"ng_01_hands"
const LINES := [
	"你四五岁的时候就爱听这个……",
	"你一听这个就开心……所以奶奶给你带过来了。",
]

var _entry: Node = null
var _tag := "cur"


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			_tag = a.substr(6)

	LevelDirector.set_dialogue_auto_advance(true)
	Engine.time_scale = 1.0
	await LevelDirector.ensure_ready()

	GameGlobal.wipe_save()
	GameGlobal._data["cleared_run_1"] = true
	GameGlobal._data["next_run"] = 2
	GameGlobal.begin_new_dream()

	LevelDirector.start_game(LEVEL_KEY, 2)
	await _wait_level()
	await _until_intro_free()
	await _settle(0.5)

	var bubble: Node2D = _entry.get_node("Overlay/Bubble")
	var art: Sprite2D = bubble.get("_art")
	var fill: Panel = bubble.get("_fill")
	var tex: Texture2D = art.texture if art != null else null
	print("[bubble] tag=", _tag,
			" scrawl=", bubble.get("_scrawl"),
			" tex=", tex.resource_path if tex != null else "NULL",
			" fill_visible=", fill.visible if fill != null else "NULL",
			" alpha=", bubble.modulate.a)

	if _tag == "after" and not _assert_style(bubble):
		GameGlobal.restore_wiped_backup()
		get_tree().quit(1)
		return

	bubble.set_font_size(24)
	for i in range(LINES.size()):
		bubble.show_static(LINES[i])
		await _settle(0.42)
		RenderingServer.force_draw()
		await get_tree().process_frame
		await _capture("ng_bubble_%s%s" % [_tag, "" if i == 0 else "_line2"])

	GameGlobal.restore_wiped_backup()
	get_tree().quit(0)


## 柜子格开场用半透明手绘框；后面每一幕调 set_art() 必须能切回标准大气泡。
func _assert_style(b: Node2D) -> bool:
	var art: Sprite2D = b.get("_art")
	var fill: Panel = b.get("_fill")
	var ok: bool = bool(b.get("_scrawl")) \
			and art != null and art.texture.resource_path.ends_with("dialogueBox.PNG") \
			and fill != null and not fill.visible
	b.set_art(true)
	ok = ok and not bool(b.get("_scrawl")) \
			and art.texture.resource_path.ends_with("IMG_2695.PNG")
	b.set_scrawl(true)
	ok = ok and bool(b.get("_scrawl")) \
			and art.texture.resource_path.ends_with("dialogueBox.PNG") \
			and not fill.visible
	print("[bubble] assert style_switch=", ok)
	if not ok:
		printerr("[bubble] FAIL: 手绘框 / 标准气泡切换不对")
	return ok


func _until_intro_free() -> void:
	var blk: ColorRect = _entry.get_node_or_null("BlackoutLayer/Black")
	var spins := 0
	while spins < 400:
		spins += 1
		if blk != null and blk.color.a < 0.02:
			return
		await get_tree().create_timer(0.05, false).timeout


func _wait_level() -> void:
	var spins := 0
	while spins < 200:
		spins += 1
		await get_tree().process_frame
		var e: Node = LevelDirector.get("_current_entry")
		if e != null:
			_entry = e
			await _settle(0.4)
			return
	printerr("[bubble] FAIL: 关卡没有装进来")
	get_tree().quit(1)


func _settle(sec: float) -> void:
	await get_tree().create_timer(sec, false).timeout


func _capture(name: String) -> void:
	var img := get_viewport().get_texture().get_image()
	if img == null:
		printerr("[bubble] FAIL: 取图为空")
		return
	var path := "res://docs/shots/%s.png" % name
	img.save_png(path)
	print("[bubble] shot -> ", path)
