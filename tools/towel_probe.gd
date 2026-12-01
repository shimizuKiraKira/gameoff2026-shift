extends Node
## 临时校验用：只看 3.2 毛巾段的图层与落点。
## 用法：godot --path . --resolution 1280x720 res://tools/towel_probe.tscn

const OUT := "res://docs/shots/"


func _ready() -> void:
	DisplayServer.window_set_size(Vector2i(1280, 720))
	# 挪到屏幕外：探针窗口弹在桌面上，物理鼠标一点进来就会真的拖走毛巾
	DisplayServer.window_set_position(Vector2i(-1180, 100))
	await get_tree().process_frame
	GameGlobal.wipe_save()
	GameGlobal.begin_new_dream()
	await LevelDirector.start_game(&"memory_08")
	await _run()


func _run() -> void:
	# 3.1 起已经不是「等 11.6 秒自己往下演」，而是**等玩家点天花板上的灯**：
	# 不点就永远停在黑场，后面这套 3.2 的等待会一路等空。
	await _wait_live(&"mem08b_light")
	await _click(Vector2(238, 186))
	await _wait(10.0)
	# 关卡偶尔会整场景重载一次（重载后 beat 又回到未解锁态），所以等到
	# 「可见 + 不透明 + 黑场散净」才动手；万一截到黑屏就再多等一轮。
	for attempt in range(4):
		await _wait_live(&"mem08b_towel")
		var t := 0.0
		while t < 16.0:
			var b := _beat(&"mem08b_towel")
			var blk := _own_black() as ColorRect
			if b != null and b.visible and b.modulate.a > 0.98 \
					and blk != null and (not blk.visible or blk.color.a < 0.02):
				break
			await get_tree().create_timer(0.05, false).timeout
			t += 0.05
		await _wait(1.5)  # unlock 的淡入 1.3 秒，半截透明时看不清层叠
		if not _frame_is_dark():
			break
		print("towel probe: 第 %d 次截到黑场（关卡重载中），再等一轮" % (attempt + 1))
	_force_towel_home()
	_dump()
	await _shot("towel_a_in_hand")
	# 按住往左拖，停在半路：毛巾这时还压在妈妈手那一带，看它是在手的上面还是下面
	await _drag_hold(_towel_home(), Vector2(560, 260), 0.8)
	await _shot("towel_b_dragging")
	# 一路拖到额头再松手（不中途松手，否则毛巾会自己滑回手里）
	await _drag_more(Vector2(560, 260), _towel_const("FOREHEAD"), 0.5)
	# 吸附 0.42 秒 → 交互件淡出、景里 TowelFace 淡入 0.5 秒
	await _wait(1.0)
	await _shot("towel_c_on_head")
	await _wait(1.6)
	await _shot("towel_d_settled")
	print("towel probe done")
	await get_tree().create_timer(0.3, false).timeout
	get_tree().quit()


## 把毛巾精灵按回起手位（防物理鼠标把它拖走）
func _force_towel_home() -> void:
	var b := _beat(&"mem08b_towel")
	if b == null:
		return
	for c in b.get_children():
		var sp := c as Sprite2D
		if sp != null and sp.texture != null \
				and sp.texture.resource_path.ends_with("s3b_towel.png"):
			sp.position = _towel_home()
			sp.rotation = _towel_const("TOWEL_ROT")
			sp.scale = Vector2.ONE * _towel_const("TOWEL_SCALE")


## 读 sleep_beat.gd 的脚本常量，免得改了那边这里忘改
func _towel_const(key: String) -> Variant:
	var s := load("res://scripts/interact/sleep_beat.gd") as GDScript
	return s.get_script_constant_map()[key]


## 拖拽起点按当前常量算，免得改了 TOWEL_HOME 这里忘改
func _towel_home() -> Vector2:
	return _towel_const("TOWEL_HOME")


## 当前帧是不是还糊在黑场里（粗略：整屏平均亮度）
func _frame_is_dark() -> bool:
	var img := get_viewport().get_texture().get_image()
	if img == null:
		return true
	var d := img.get_data()
	var acc := 0
	var step := 97
	for i in range(0, d.size() / 4, step):
		acc += int(d[i * 4]) + int(d[i * 4 + 1]) + int(d[i * 4 + 2])
	return acc < 60 * 3 * (d.size() / 4 / step)


func _wait_live(id: StringName, timeout: float = 16.0) -> void:
	var t := 0.0
	while t < timeout:
		var b := _beat(id)
		if b != null and b.is_live():
			return
		await get_tree().create_timer(0.05, false).timeout
		t += 0.05
	print("towel probe: 等不到 ", id, " 解锁")


func _dump() -> void:
	var b := _beat(&"mem08b_towel")
	if b == null:
		print("dump: 找不到毛巾")
		return
	print("dump: beat z=", b.z_index, " visible=", b.visible, " a=", b.modulate.a,
			" pos=", b.global_position)
	for c in b.get_children():
		var s := c as Sprite2D
		if s == null:
			continue
		print("dump:   sprite ", s.name, " z=", s.z_index, " a=", s.modulate.a,
				" pos=", s.position, " scale=", s.scale, " tex=",
				s.texture.resource_path if s.texture != null else "-")
	for x in get_tree().root.find_children("*", "Sprite2D", true, false):
		var sp := x as Sprite2D
		if sp != null and sp.name == "RightHand":
			print("dump:   RightHand z=", sp.z_index, " a=", sp.modulate.a,
					" pos=", sp.position, " size=", sp.texture.get_size() if sp.texture else "")


## 只认关卡景自己的那块黑场（Stage/Black），别抓到全局过场帘
func _own_black() -> Node:
	var b := _beat(&"mem08b_towel")
	if b == null:
		return null
	var stage := b.get_parent().get_parent().get_node_or_null("Stage")
	if stage == null:
		return null
	return stage.get_node_or_null("Black")


func _beat(id: StringName) -> SleepBeat:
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


func _release_at(p: Vector2) -> void:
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


## 点一下（按下 + 原地松开）：3.1 点灯、以及后面按需点某件都用它
func _click(p: Vector2) -> void:
	_move(p)
	await get_tree().process_frame
	_press(p)
	await get_tree().process_frame
	_release_at(p)
	await get_tree().process_frame


## 按住不松，停在 to 点
func _drag_hold(from: Vector2, to: Vector2, dur: float) -> void:
	_move(from)
	await get_tree().process_frame
	_press(from)
	await get_tree().process_frame
	var steps := 12
	for i in range(1, steps + 1):
		_move(from.lerp(to, float(i) / float(steps)))
		await get_tree().create_timer(dur / float(steps), false).timeout


## 已经按住了：继续移动，到点松手
func _drag_more(from: Vector2, to: Vector2, dur: float) -> void:
	var steps := 12
	for i in range(1, steps + 1):
		_move(from.lerp(to, float(i) / float(steps)))
		await get_tree().create_timer(dur / float(steps), false).timeout
	_release_at(to)
	await get_tree().process_frame


func _drag(from: Vector2, to: Vector2, dur: float) -> void:
	_move(from)
	await get_tree().process_frame
	_press(from)
	await get_tree().process_frame
	var steps := 14
	for i in range(1, steps + 1):
		_move(from.lerp(to, float(i) / float(steps)))
		await get_tree().create_timer(dur / float(steps), false).timeout
	_release_at(to)
	await get_tree().process_frame


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec, false).timeout


func _shot(name: String) -> void:
	var box := {"drawn": false}
	_await_draw(box)
	for i in range(60):
		if bool(box["drawn"]):
			break
		await get_tree().create_timer(0.016, false).timeout
	var img := get_viewport().get_texture().get_image()
	# 系统 DPI 缩放会把整张图翻倍（2560×1440）。这里统一缩回 1280×720，
	# 免得同一套坐标有时对得上、有时差一倍。
	if img.get_width() != 1280 or img.get_height() != 720:
		img.resize(1280, 720, Image.INTERPOLATE_LANCZOS)
	img.save_png(OUT + name + ".png")
	print("shot -> ", name)


func _await_draw(box: Dictionary) -> void:
	await RenderingServer.frame_post_draw
	box["drawn"] = true
