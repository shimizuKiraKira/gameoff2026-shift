extends Node
## 验证 3.4 药片两件事：拖动过程的缩放曲线，以及松手入掌后的收尾
## （定在松手点不消失 → 随背景一同淡出 → 满白换画面那一帧整件收掉）。
##
## 用法（必须非 headless，要出图）：
##   godot --path . --resolution 1280x720 res://tools/sleep_pill_probe.tscn -- --lang=zh
## 截图写进 docs/shots/，文件名 pill_*。
##
## 它量的是一件事：药片的 scale 只由**当前横向位置**决定 ——
## 台上是 PILL_SCALE(0.55)，往掌心拖一路长大，到掌心是 PILL_PALM_SCALE(1.25)，
## 往回拖又照着同一条线缩回去，松手之后不再额外放大。

const OUT := "res://docs/shots/"

## 起手点（药片落在柜面上的位置）与掌心（与 sleep_beat.gd 的 PILL_LAND / PALM 一致）
const PILL_LAND := Vector2(909, 297)
const PALM := Vector2(266, 342)

var _prefix: String = ""


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--lang="):
			Settings.set_language(a.substr(7))
	_prefix = "" if Loc.language().begins_with("zh") else Loc.language() + "_"
	DisplayServer.window_set_size(Vector2i(1280, 720))
	# 窗口被别的窗口压住时 D3D12 会停止出帧，get_image() 只能拿到一张旧图
	# （七张截图字节完全相同，就是这个症状）。抢到前台 + 置顶，保证每一帧都真的画了。
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_ALWAYS_ON_TOP, true)
	DisplayServer.window_move_to_foreground()
	await get_tree().process_frame
	GameGlobal.wipe_save()
	GameGlobal.begin_new_dream()
	await LevelDirector.start_game(&"memory_08")
	await _run()


func _run() -> void:
	# ---- 先把 3.1 ~ 3.3 走过去（这三段与本项无关，按 sleep_probe 的原节奏）----
	await _wait(4.2)
	await _wait_live(&"mem08b_light")
	await _click(Vector2(238, 186))
	await _wait_live(&"mem08b_towel")
	await _wait(1.4)
	await _drag(Vector2(975, 240), Vector2(300, 252), 0.9)
	await _wait(4.2)

	# ---- 3.4：点一下瓶盖（红瓶盖直接淡化消失）→ 药片弹出 → 落在柜面 ----
	await _wait_live(&"mem08b_medicine")
	await _click(Vector2(825, 171))
	await _wait(2.6)
	await _shot("pill_a_rest")

	# ---- 拖到一半：只按一次，中途逐点截图并打印真实 scale ----
	_move(PILL_LAND)
	await get_tree().process_frame
	_press(PILL_LAND)
	await get_tree().process_frame

	var marks := [
		{"x": 750.0, "tag": "pill_b_25"},
		{"x": 590.0, "tag": "pill_c_50"},
		{"x": 427.0, "tag": "pill_d_75"},
		{"x": 266.0, "tag": "pill_e_palm"},
	]
	for m in marks:
		var to := Vector2(float(m["x"]), PALM.y)
		await _glide(to, 0.5)
		await _wait(0.12)
		print("probe: x=%.0f  scale=%s  %.0f×%.0f" % [to.x, _pill_scale(),
				_texture_size().x * _pill_scale(),
				_texture_size().y * _pill_scale()])
		await _shot(String(m["tag"]))

	# ---- 往回拖：尺寸必须跟着退回去 ----
	await _glide(Vector2(749.0, 330.0), 0.5)
	await _wait(0.12)
	print("probe: 往右拖回 x=749  scale=%s" % _pill_scale())
	await _shot("pill_f_back_right")

	# ---- 再拖回掌心松手：落地那一帧就是最大，松手后不应再变大 ----
	# 后半段专测 3.4 的收尾：药片定在松手那一点、不隐藏、不重置，一路跟背景
	# 一起被 3.5 的模糊 / 涨白盖住；满白换画面那一帧才整件收掉，切换才算完成。
	await _glide(PALM, 0.5)
	await _wait(0.12)
	_release(PALM)
	await get_tree().process_frame
	await _wait(0.45)
	print("probe: 松手 0.45s 后 scale=%s" % _pill_scale())
	_pill_state("released")
	_watch_fade()                 # 不 await：后台逐帧盯整段淡出
	await _shot("pill_g_released")

	# 时间轴（从松手算起）：0.4 定住后 finish → 模糊 0.9 → 涨亮 0.85
	# → 满白换画面 → 光退 1.25 / 模糊退 1.5。
	await _wait(0.85)
	_pill_state("blur")
	await _shot("pill_h_blur")
	await _wait(0.45)
	_pill_state("bloom")
	await _shot("pill_i_bloom")
	await _wait(2.2)
	_pill_state("after")
	await _shot("pill_j_after")

	while not _watch_done:
		await get_tree().process_frame
	print("probe done")
	await get_tree().create_timer(0.3, false).timeout
	get_tree().quit()


# ---------------------------------------------------------------- 药片读数

func _beat() -> SleepBeat:
	for n in get_tree().root.find_children("*", "Node2D", true, false):
		var b := n as SleepBeat
		if b != null and b.data != null and b.data.interact_id == &"mem08b_medicine":
			return b
	return null


func _pill() -> Sprite2D:
	var b := _beat()
	return b.get("_pill") as Sprite2D if b != null else null


func _pill_scale() -> float:
	var p := _pill()
	return p.scale.x if p != null else -1.0


func _texture_size() -> Vector2:
	var p := _pill()
	return p.texture.get_size() if p != null and p.texture != null else Vector2.ZERO


# ---------------------------------------------------------------- 入掌后的收尾读数
#
# 药片松手之后的三条硬约束（对应 sleep_beat._drop_medicine / _retire 与
# sleep_panel_stage._swap_after_pill）：
#   1. 位置 / 尺寸 / 可见性 / 透明度一路不变，直到满白换画面；
#   2. 整件交互不自己淡出（beat.modulate.a 保持 1），药片吃的是和背景同一层
#      模糊与同一层白场（下面把这两层的实时强度一起打出来）；
#   3. 淡出结束（满白）之后整件才收掉。
var _fixed_pos: Vector2 = Vector2.ZERO
var _fixed_scale: float = -1.0


func _pill_state(tag: String) -> void:
	var b := _beat()
	var p := _pill()
	if p == null or b == null:
		print("[pill] %-9s FAIL 找不到药片 / 交互件" % tag)
		return
	var white_a := -1.0
	var blur := -1.0
	var swapped := false
	var st := get_tree().root.find_child("Stage", true, false)
	if st != null:
		var w := st.get_node_or_null("White") as ColorRect
		if w != null:
			white_a = w.color.a
		var rect := st.get_node_or_null("Blur/Rect") as ColorRect
		if rect != null:
			var mat := rect.material as ShaderMaterial
			if mat != null:
				blur = float(mat.get_shader_parameter("strength"))
		# _swap_after_pill() 在满白那一帧把它打开：这是「淡出结束 / 已换画面」的判据，
		# 比按秒数猜阶段可靠（窗口出帧被压住时截图时刻会漂）。
		var lga := st.get_node_or_null("Panels/LeftGirlAfter") as Sprite2D
		swapped = lga != null and lga.visible
	print("[pill] %-9s pos=%s scale=%.3f a=%.2f vis=%s | beat vis=%s a=%.2f | white=%.2f blur=%.2f swap=%s" % [
			tag, str(p.position), p.scale.x, p.modulate.a, str(p.visible),
			str(b.visible), b.modulate.a, white_a, blur, str(swapped)])
	if tag == "released":
		_fixed_pos = p.position
		_fixed_scale = p.scale.x
		if not p.visible or p.modulate.a < 0.99 or b.modulate.a < 0.99 or swapped:
			print("[pill] FAIL 松手后药片被隐藏 / 整件先自己淡出了")
		else:
			print("[pill] OK   药片固定在松手点，整件仍在画面上")
	elif tag == "after":
		if not swapped or (b.visible and p.visible):
			print("[pill] FAIL 换画面没完成，或药片还留在屏上")
		else:
			print("[pill] OK   淡出结束后整件收掉，切换完成")
	elif swapped:
		print("[pill] --   这一帧已过满白切点，药片按设计随旧画面收掉")
	elif not b.visible or not p.visible or b.modulate.a < 0.99:
		print("[pill] FAIL 过场途中药片提前消失了")
	elif p.position.distance_to(_fixed_pos) > 0.5 or absf(p.scale.x - _fixed_scale) > 0.001:
		print("[pill] FAIL 过场途中药片被移动 / 缩放 / 重置了")
	else:
		print("[pill] OK   药片固定在松手点，随背景一同淡出")


var _watch_done: bool = false


## 逐帧盯住 3.5 的淡出：在「满白换画面」之前，药片必须一直可见、位置不变，
## 整件交互也不能自己淡掉。截图时刻会被窗口出帧拖偏，这条监控与时间轴无关，
## 是「随背景一同淡出、淡出结束后才收掉」最硬的证据。
func _watch_fade() -> void:
	var frames := 0
	var violations := 0
	var max_white := 0.0
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < 8000:
		await get_tree().process_frame
		var st := get_tree().root.find_child("Stage", true, false)
		if st == null:
			continue
		var lga := st.get_node_or_null("Panels/LeftGirlAfter") as Sprite2D
		if lga != null and lga.visible:
			break
		var w := st.get_node_or_null("White") as ColorRect
		if w != null:
			max_white = maxf(max_white, w.color.a)
		frames += 1
		var b := _beat()
		var p := _pill()
		if b == null or p == null or not b.visible or not p.visible \
				or b.modulate.a < 0.99 or p.modulate.a < 0.99 \
				or p.position.distance_to(_fixed_pos) > 0.5:
			violations += 1
	_watch_done = true
	print("[pill] fade-watch 换画面前 %d 帧 / 药片异常 %d 帧 / 白场峰值 %.2f"
			% [frames, violations, max_white])
	if frames > 0 and violations == 0 and max_white > 0.5:
		print("[pill] OK   整段涨白里药片都在，和背景吃同一层淡出")
	else:
		print("[pill] FAIL 淡出过程中药片提前消失 / 被重置")


# ---------------------------------------------------------------- 输入灌入

func _wait_live(id: StringName, timeout: float = 12.0) -> void:
	var t := 0.0
	while t < timeout:
		var b := _find_beat(id)
		if b != null and b.is_live():
			return
		await get_tree().create_timer(0.05, false).timeout
		t += 0.05
	print("probe: 等不到 ", id, " 解锁")


func _find_beat(id: StringName) -> SleepBeat:
	for n in get_tree().root.find_children("*", "Node2D", true, false):
		var b := n as SleepBeat
		if b != null and b.data != null and b.data.interact_id == id:
			return b
	return null


func _send(e: InputEvent) -> void:
	get_viewport().push_input(e, true)


func _press(p: Vector2) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.button_mask = MOUSE_BUTTON_MASK_LEFT
	e.pressed = true
	e.position = p
	e.global_position = p
	_send(e)


func _release(p: Vector2) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.button_mask = 0
	e.pressed = false
	e.position = p
	e.global_position = p
	_send(e)


func _move(p: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = p
	e.global_position = p
	e.relative = Vector2(2, 2)
	_send(e)


## 已经按住了，往目标点匀速滑过去（不松手）
func _glide(to: Vector2, dur: float) -> void:
	var from := _last_pos
	var steps := 12
	for i in range(1, steps + 1):
		var p := from.lerp(to, float(i) / float(steps))
		_last_pos = p
		_move(p)
		await get_tree().create_timer(dur / float(steps), false).timeout


var _last_pos: Vector2 = Vector2.ZERO


func _click(p: Vector2) -> void:
	_move(p)
	_last_pos = p
	await get_tree().process_frame
	_press(p)
	await get_tree().process_frame
	_release(p)
	await get_tree().process_frame


func _drag(from: Vector2, to: Vector2, dur: float) -> void:
	_move(from)
	_last_pos = from
	await get_tree().process_frame
	_press(from)
	await get_tree().process_frame
	var steps := 14
	for i in range(1, steps + 1):
		var p := from.lerp(to, float(i) / float(steps))
		_last_pos = p
		_move(p)
		await get_tree().create_timer(dur / float(steps), false).timeout
	_release(to)
	await get_tree().process_frame


# ---------------------------------------------------------------- 工具

func _wait(sec: float) -> void:
	await get_tree().create_timer(sec, false).timeout


func _shot(name: String) -> void:
	var box := {"drawn": false}
	_await_draw(box)
	# 窗口被压住时 D3D12 一帧不发，buffer 会一直停在旧帧上 —— 一批图会字节全同。
	# 保险等得越久，后面的时间轴被拖得越偏，所以只等 6 帧就强制重绘一帧
	# （与 sleep_probe._shot 同一套办法）。
	for i in range(6):
		if bool(box["drawn"]):
			break
		await get_tree().create_timer(0.016, false).timeout
	RenderingServer.force_draw(true, 1.0 / 60.0)
	var img := get_viewport().get_texture().get_image()
	img.save_png(OUT + _prefix + name + ".png")
	print("shot -> ", _prefix, name, "  sum=", hash(img.get_data()))


func _await_draw(box: Dictionary) -> void:
	await RenderingServer.frame_post_draw
	box["drawn"] = true
