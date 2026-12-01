extends Node
## 3.8 彩蛋回归：选过「醒来」、只剩「睡吧」之后，停在画面前满 50 秒还没把
## 「睡吧」拖进去，气泡上的字要自己换成「妈妈还是舍不得你呀。」，**一直挂着**，
## 等玩家点一下屏幕才换回「宝宝啊，____。」；换回来之后再停再点也不再出现，
## 把「睡吧」拖进去照样收尾。
##
## 用法：godot --headless --path . --fixed-fps 60 res://tools/sleep_egg_probe.tscn -- --lang=zh
##
## 这一段全程靠真时间轴，所以 --fixed-fps 60 把 70 多秒压成几百帧；
## 采样用 _process(delta) 累加的「游戏时间」，不用挂钟（headless 里两者差很远）。

const BLANK := Vector2(650, 570)
const WAKE := Vector2(492, 344)
const SLEEP := Vector2(800, 380)
const BASE_KEY := "“Baby, ____.”"
const EGG_KEY := "“Mama still can't bear to let you go.”"
## 五句 5 × (0.36 + 2.2 + 0.42) ≈ 14.9，加「醒来」卡化掉 0.42、气泡挂回 0.36+0.36 ≈ 16.0
const WAKE_TAIL := 15.5
## 彩蛋自己等 50 秒（与 sleep_panel_stage.EGG_WAIT 同值）
const EGG_WAIT := 50.0
## 点一下屏幕用的位置：左上角空白处，离 3.1 那盏灯的圆热区（中心 234,195 / r190）够远
const CLICK_AT := Vector2(40, 40)

var _fails := 0
var _bubble: Node2D = null
var _sampling := false
var _t := 0.0
var _last := ""
var _egg_at := -1.0
var _back_at := -1.0
var _egg_again := false


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--lang="):
			Settings.set_language(a.substr(7))
	await get_tree().process_frame
	GameGlobal.wipe_save()
	GameGlobal.begin_new_dream()
	for id in ["mem08b_light", "mem08b_towel", "mem08b_medicine",
			"mem08b_words", "mem08b_wind", "mem08b_lamp"]:
		GameGlobal.mark_interact_done(StringName(id))
	await LevelDirector.start_game(&"memory_08")
	await _wait(1.6)

	var beat := _beat()
	var stage := get_tree().root.find_child("Stage", true, false)
	if beat == null or stage == null:
		_fail("找不到 Sleep / Stage")
		await _done()
		return
	_bubble = stage.get_node_or_null("Bubbles/Bubble38") as Node2D
	if _bubble == null:
		_fail("找不到 Bubble38")
		await _done()
		return
	# 存档直达时 Sleep 件不会自己 unlock；手动让它可见 + 挂气泡，跟真实进场同构
	beat.set("visible", true)
	beat.set("modulate", Color.WHITE)
	beat.call("unlock")
	await _wait(0.6)
	_expect("进场=空句", _text(), Loc.t(BASE_KEY))

	# 选「醒来」：五句念完后回到「只剩睡吧」的选择框，彩蛋的 50 秒从那一刻起算
	await _drag(WAKE, BLANK)
	_sampling = true
	_t = 0.0
	_last = _text()

	# 先等到彩蛋该出来的时间，再确认它「不早于 50 秒」
	while _egg_at < 0.0 and _t < 80.0:
		await get_tree().process_frame
	_expect("彩蛋出现过", _egg_at >= 0.0, true)
	if _egg_at >= 0.0:
		print("[sleep-egg] 彩蛋出现在 t=%.2fs（五句结束后约 %.2fs）"
				% [_egg_at, _egg_at - WAKE_TAIL])
		_expect("早于 50 秒不出", _egg_at >= WAKE_TAIL + EGG_WAIT - 3.0, true)
		_expect("不晚于 50 秒太多", _egg_at <= WAKE_TAIL + EGG_WAIT + 5.0, true)

	# 不点就不换：多挂 4 秒，字还是那一句（不再有自动两秒）
	await _wait(4.0)
	_expect("不点不自己切回", _text(), Loc.t(EGG_KEY))
	_expect("点击前没换回", _back_at < 0.0, true)

	# 点一下屏幕 → 当场换回空句
	_click(CLICK_AT)
	while _back_at < 0.0 and _t < 95.0:
		await get_tree().process_frame
	_expect("点一下换回空句", _text(), Loc.t(BASE_KEY))
	_expect("记录到换回", _back_at >= 0.0, true)
	if _back_at >= 0.0 and _egg_at >= 0.0:
		print("[sleep-egg] 彩蛋从出现到点击共 %.2fs" % (_back_at - _egg_at))

	# 之后不再出现：再停 8 秒、再点一下，字不许再变
	await _wait(8.0)
	_expect("之后不再出现", _egg_again, false)
	_expect("仍是空句", _text(), Loc.t(BASE_KEY))
	_click(CLICK_AT)
	await _wait(0.3)
	_expect("再点也不变", _text(), Loc.t(BASE_KEY))

	# 彩蛋演完不影响正事：把「睡吧」拖进去照样判完成
	await _drag(SLEEP, BLANK)
	await _wait(3.6)
	_expect("睡吧照常完成", GameGlobal.is_interact_done(&"mem08b_sleep"), true)
	await _done()


func _process(delta: float) -> void:
	if not _sampling or _bubble == null or not is_instance_valid(_bubble):
		return
	_t += delta
	var now := _text()
	if now == _last:
		return
	_last = now
	if now == Loc.t(EGG_KEY):
		if _egg_at < 0.0:
			_egg_at = _t
		else:
			_egg_again = true
	elif now == Loc.t(BASE_KEY) and _egg_at >= 0.0 and _back_at < 0.0:
		_back_at = _t


func _text() -> String:
	if _bubble == null or not is_instance_valid(_bubble):
		return ""
	var l := _bubble.get_node_or_null("Text") as Label
	return l.text if l != null else ""


func _beat() -> Node:
	for n in get_tree().root.find_children("*", "Node2D", true, false):
		if n.has_method("resume_after_wake") and n.data != null \
				and String(n.data.interact_id) == "mem08b_sleep":
			return n
	return null


func _expect(name: String, got, want) -> void:
	if got == want:
		print("[sleep-egg] OK ", name, " = ", got)
	else:
		_fails += 1
		print("[sleep-egg] FAIL ", name, " got=", got, " want=", want)


func _fail(name: String) -> void:
	_fails += 1
	print("[sleep-egg] FAIL ", name)


func _done() -> void:
	print("[sleep-egg] ", "PASS" if _fails == 0 else "FAIL(%d)" % _fails)
	get_tree().quit()


func _drag(from: Vector2, to: Vector2) -> void:
	_press(from)
	var steps := 16
	for i in range(1, steps + 1):
		await get_tree().create_timer(0.05, false).timeout
		_motion(from.lerp(to, float(i) / steps))
	_release(to)


## 普通「点一下」：按下 + 松开，不移动。彩蛋只认按下这一下，
## 但松手也要发，否则交互件那边会留着一只按着没放的手。
func _click(p: Vector2) -> void:
	_press(p)
	_release(p)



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
