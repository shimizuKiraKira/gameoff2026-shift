extends Node
## 3.8 收尾回归：填「睡吧」后，气泡与黑场必须同速率消失（同一条 tween、
## 同一曲线），黑屏上不能再浮着一只白对话框；同时气泡峰值透明度/亮度已调低。
## 用法：godot --path . --resolution 1280x720 res://tools/sleep_end_probe.tscn

const OUT := "res://docs/shots/"
const END_FADE := 1.7
const PEAK := 0.86

var _fails := 0
var _sampling := false
var _max_dev := 0.0
var _bubble: Node2D = null
var _black: ColorRect = null


func _ready() -> void:
	DisplayServer.window_set_size(Vector2i(1280, 720))
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_ALWAYS_ON_TOP, true)
	DisplayServer.window_move_to_foreground()
	await get_tree().process_frame
	GameGlobal.wipe_save()
	GameGlobal.begin_new_dream()
	for id in ["mem08b_light", "mem08b_towel", "mem08b_medicine",
			"mem08b_words", "mem08b_wind", "mem08b_lamp"]:
		GameGlobal.mark_interact_done(StringName(id))
	await LevelDirector.start_game(&"memory_08")
	await _wait(1.4)

	var beat := _beat()
	var stage := get_tree().root.find_child("Stage", true, false)
	if beat == null or stage == null:
		_fail("找不到 Sleep / Stage")
		await _done()
		return
	beat.set("visible", true)
	beat.set("modulate", Color.WHITE)
	beat.call("unlock")
	await _wait(0.5)

	# 进入 3.8 时气泡已压淡：峰值 alpha 与 rgb 都低于满值
	_bubble = stage.get_node_or_null("Bubbles/Bubble38") as Node2D
	_black = stage.get_node_or_null("Black") as ColorRect
	if _bubble == null or _black == null:
		_fail("找不到 Bubble38 / Black")
		await _done()
		return
	# 进 3.8 的气泡观感（set_soft_look 在 word_fill_open 里做）
	stage.call("_on_cue", &"word_fill_open")
	await _wait(0.6)
	_expect("气泡峰值调低", _bubble.modulate.a < 0.99, true)
	_expect("气泡亮度调低", _bubble.modulate.r < 0.99, true)
	_expect("起始未沉黑", not _black.visible or _black.color.a < 0.01, true)
	# 3.8 两只白字也调低了透明度（读 Label 的 font_color alpha）
	var words_dimmed := true
	var words_found := 0
	for n in beat.get_children():
		if not n.has_meta(&"id"):
			continue
		words_found += 1
		var lb: Label = null
		for ch in n.get_children():
			if ch is Label:
				lb = ch as Label
				break
		var ca := -1.0
		if lb != null and lb.has_theme_color_override("font_color"):
			ca = lb.get_theme_color("font_color").a
		if ca < 0.0 or ca > 0.99:
			words_dimmed = false
	_expect("两只白字都在", words_found, 2)
	_expect("白字透明度调低", words_dimmed, true)

	# 正常流程里填完「睡吧」→ finish → 关卡立刻推进、景被释放，采不到收尾。
	# 这里照 finish() 的前置动作先把白字与提示语收掉（否则它们浮在 z81，
	# 黑屏上会残留），再直接叫景的 _beat_end()，原地看气泡与黑场两条 tween。
	beat.call("hide_prompt")
	for n in beat.get_children():
		if n.has_meta(&"id"):
			n.modulate.a = 0.0
			n.visible = false
	_black.visible = true
	_black.color = Color(0, 0, 0, 0)
	stage.call("_beat_end")
	_sampling = true
	await _wait(END_FADE + 0.35)
	_sampling = false

	_expect("黑场全黑", _black.color.a > 0.999, true)
	_expect("气泡化尽", _bubble.modulate.a < 0.01, true)
	_expect("同步消失(最大偏差)", _max_dev < 0.06, true)
	print("[sleep-end] max_dev = ", snappedf(_max_dev, 0.001))
	await _shot("sleep38_end_black")
	await _done()


func _process(_delta: float) -> void:
	if not _sampling or not is_instance_valid(_bubble) or not is_instance_valid(_black):
		return
	# 同一条 tween、同一曲线：任意时刻 a_bubble ≈ peak * (1 - a_black)
	var want := PEAK * (1.0 - _black.color.a)
	_max_dev = maxf(_max_dev, absf(_bubble.modulate.a - want))


func _beat() -> Node:
	for n in get_tree().root.find_children("*", "Node2D", true, false):
		if n.has_method("resume_after_wake") and n.data != null \
				and String(n.data.interact_id) == "mem08b_sleep":
			return n
	return null


func _expect(name: String, got, want) -> void:
	if got == want:
		print("[sleep-end] OK ", name, " = ", got)
	else:
		_fails += 1
		print("[sleep-end] FAIL ", name, " got=", got, " want=", want)


func _fail(name: String) -> void:
	_fails += 1
	print("[sleep-end] FAIL ", name)


func _done() -> void:
	print("[sleep-end] ", "PASS" if _fails == 0 else "FAIL(%d)" % _fails)
	get_tree().quit()


func _drag(from: Vector2, to: Vector2, dur: float) -> void:
	_press(from)
	var steps := 16
	for i in range(1, steps + 1):
		await get_tree().create_timer(dur / steps, false).timeout
		_motion(from.lerp(to, float(i) / steps))
	_release(to)


func _press(p: Vector2) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.button_mask = MOUSE_BUTTON_MASK_LEFT
	e.pressed = true
	e.position = p
	e.global_position = p
	get_viewport().push_input(e, true)


func _motion(p: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = p
	e.global_position = p
	get_viewport().push_input(e, true)


func _release(p: Vector2) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.button_mask = MOUSE_BUTTON_MASK_LEFT
	e.pressed = false
	e.position = p
	e.global_position = p
	get_viewport().push_input(e, true)


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec, false).timeout


func _shot(name: String) -> void:
	var box := {"drawn": false}
	_await_draw(box)
	for i in range(60):
		if bool(box["drawn"]):
			break
		await get_tree().create_timer(0.016, false).timeout
	RenderingServer.force_draw(true, 1.0 / 60.0)
	var img := get_viewport().get_texture().get_image()
	if img != null:
		img.save_png(OUT + name + ".png")
	print("shot -> ", name)


func _await_draw(box: Dictionary) -> void:
	await RenderingServer.frame_post_draw
	box["drawn"] = true
