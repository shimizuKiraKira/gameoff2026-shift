extends Node
## 「躺下看云」关探针（开发用）。跑一遍完整流程，逐拍断言 / 截图。
##
##   godot --headless --path . res://tools/sky_probe.tscn
##   godot --path . --resolution 1280x720 res://tools/sky_probe.tscn -- --shots
##   godot --path . --resolution 1280x720 res://tools/sky_probe.tscn -- --shots -- --lang=zh
##
## 断言的顺序就是玩家的顺序：
##   进关（左宽天空格 + 右窄凉席，无全局旁白）
##   → 点凉席（女主淡入、凉席淡出）
##   → 奶奶话框从左侧浮出
##   → 云从下往上一口气盖满（进度必须单调不减，中途不许「停住等字幕」）
##   → 白屏 → 切下一关
## 任何一步卡住都会 timeout 退出，不会静默挂死。

const OUT := "res://docs/shots/"
const MAT_POINT := Vector2(1040, 360)

var _shots: bool = false
var _fail: int = 0


func _ready() -> void:
	_shots = _has("--shots")
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--lang="):
			# 只改这一次运行的语言，不写进 user://sweet_dream_settings.json ——
			# 探针不该改掉玩家自己的语言偏好
			Loc.set_language(a.substr(7))
	await LevelDirector.ensure_ready()
	GameGlobal.wipe_save()
	GameGlobal.begin_new_dream()

	LevelDirector.start_game(&"memory_05")
	if not await _wait_until(func() -> bool: return _key() == &"memory_05", 40.0):
		_fail_and_quit("没进到 memory_05")
		return
	await _wait(1.7)

	var entry: Node = LevelDirector.get("_current_entry")
	var stage: Node = entry.get_node_or_null("SkyStage") if entry != null else null
	var lie: Node = _interact(&"mem05_lie_down")
	if stage == null or lie == null:
		_fail_and_quit("拿不到 SkyStage / mem05_lie_down 交互")
		return

	var girl: Sprite2D = entry.get_node_or_null("Scenery/Girl")
	var bubble: Node2D = entry.get_node_or_null("TangtangBubble")
	var speech: Node2D = entry.get_node_or_null("NanaSpeech")
	var veil: CanvasLayer = entry.get_node_or_null("CloudVeil")
	var white: ColorRect = veil.get_node_or_null("White") if veil != null else null
	var clouds: Array = []
	if veil != null:
		for c in veil.get_children():
			if c is Sprite2D:
				clouds.append(c)
	var split: Sprite2D = entry.get_node_or_null("ComicSplit/Bg")

	# ① 进关：左宽分镜、右格可点、女主/话框/云都还没出来、没有全局旁白
	_expect(split != null and split.texture != null
			and split.texture.resource_path.ends_with("ui_comic_split_left_wide.png"),
			"分镜不是「左宽」那张")
	var caption: Label = LevelDirector.get("_narration").get_node("Caption")
	_expect(caption.modulate.a < 0.05, "进关时屏幕上还有全局旁白")
	_expect(girl != null and girl.modulate.a < 0.05, "进关时女主已经出来了")
	_expect(speech != null and speech.modulate.a < 0.05, "进关时奶奶话框已经出来了")
	_expect(veil != null and not veil.visible, "进关时云层已经可见")
	_expect(clouds.size() >= 4, "云朵数量不够")
	_expect(bool(lie.get("unlocked")), "右格没有解锁")
	var prompt: Label = lie.get_node_or_null("Prompt") as Label
	_expect(prompt == null, "旧的字幕提示还在")
	var cue: Node2D = lie.get_node_or_null("Cue") as Node2D
	_expect(cue != null and cue.modulate.a > 0.9, "草地的淡光光点没有亮起来")
	await _shot("sky_01_entry")

	# ② 点右格：这一下必须真的点得中
	var home_y: Array = []
	for c in clouds:
		home_y.append((c as Sprite2D).position.y)
	_click(MAT_POINT)
	if not await _wait_until(func() -> bool: return bool(stage.call("is_playing")), 3.0):
		_fail_and_quit("点右格没有触发演出")
		return
	await _wait(0.70)
	_expect(girl.modulate.a > 0.9, "女主没有淡入")
	# 凉席贴图已删（右格直接用美术画的草地），这里只确认交互进到「已点」状态
	_expect(bool(lie.get("_pressed")), "点完之后交互没有记成已点")
	_expect(cue == null or cue.modulate.a < 0.05, "点完之后光点没有退场")
	_expect(bubble != null and bubble.modulate.a > 0.5, "糖糖那句「天气可真好……」没有冒出来")
	await _shot("sky_02_girl")

	# 配置表 1.6：奶奶那三句在糖糖那句之后才起，第一句 2.3 秒左右出现
	if not await _wait_until(func() -> bool: return speech.modulate.a > 0.85, 6.0):
		_fail_and_quit("奶奶的话框没有浮出来")
		return
	_expect(speech.position.x < 640.0, "奶奶话框没有浮在左侧天空格里")
	await _shot("sky_03_nana")

	# ③ 云：一条连续进度，从下往上，中途不许停住等字幕
	var prev := -1.0
	var samples := 0
	var shot_mid := false
	var shot_late := false
	var rising := false
	var deadline := Time.get_ticks_msec() + 20000
	while float(stage.call("cover")) < 1.0 and Time.get_ticks_msec() < deadline:
		var c: float = float(stage.call("cover"))
		_expect(c >= prev - 0.0001, "云覆盖进度倒退 / 被重置（分段盖住）")
		prev = c
		samples += 1
		if not rising and c > 0.25:
			for i in range(clouds.size()):
				if (clouds[i] as Sprite2D).position.y < float(home_y[i]) - 20.0:
					rising = true
		if not shot_mid and c > 0.55:
			shot_mid = true
			await _shot("sky_04_clouds")
			# 台词还挂在画面上（云盖过去才遮掉），证明没有「等字幕结束」
			_expect(speech.modulate.a > 0.8, "云盖到一半时奶奶话框被提前收掉了")
		if not shot_late and c > 0.84:
			shot_late = true
			await _shot("sky_04b_near_white")
		await get_tree().process_frame
	_expect(samples > 20, "云覆盖采样太少，可能是一瞬间硬切")
	_expect(rising, "云没有从画面下沿往上升")
	if not await _wait_until(func() -> bool: return float(stage.call("cover")) >= 1.0, 3.0):
		_fail_and_quit("云没有盖满")
		return
	_expect(white != null and white.modulate.a > 0.98, "盖满之后不是纯白屏")
	await _shot("sky_05_white")

	# ④ 盖满之后才放行转场
	if not await _wait_until(func() -> bool: return _key() != &"memory_05", 12.0):
		_fail_and_quit("白屏之后没有切到下一关")
		return

	if _fail == 0:
		print("[sky] OK  采样 ", samples, " 帧，云上升 = ", rising)
	get_tree().quit(0 if _fail == 0 else 1)


# ---------------------------------------------------------------- 操作

func _interact(id: StringName) -> Node:
	var map: Dictionary = LevelDirector.get("_interacts")
	return map.get(id)


func _click(pos: Vector2) -> void:
	_move(pos)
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


func _move(pos: Vector2) -> void:
	var mm := InputEventMouseMotion.new()
	mm.position = pos
	mm.global_position = pos
	get_viewport().push_input(mm, true)


# ---------------------------------------------------------------- 工具

func _wait(sec: float) -> void:
	await get_tree().create_timer(sec, false).timeout


func _wait_until(check: Callable, timeout: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while float(Time.get_ticks_msec() - t0) < timeout * 1000.0:
		if bool(check.call()):
			return true
		await get_tree().process_frame
	return false


func _key() -> StringName:
	var d: Variant = LevelDirector.get("_current_data")
	if d == null:
		return &""
	return (d as LevelData).level_key


func _shot(shot_name: String) -> void:
	if not _shots:
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var err := img.save_png(OUT + shot_name + ".png")
	print("[sky] shot ", shot_name, " -> ", err)


func _expect(ok: bool, msg: String) -> void:
	if ok:
		return
	_fail += 1
	printerr("[sky] FAIL: " + msg)


func _fail_and_quit(msg: String) -> void:
	printerr("[sky] FAIL: " + msg)
	get_tree().quit(1)


func _has(arg: String) -> bool:
	return OS.get_cmdline_user_args().has(arg)
