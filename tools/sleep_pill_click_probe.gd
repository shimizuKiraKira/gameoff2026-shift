extends Node
## 3.4「药与糖」的音效触发回归探针。
##
## 要证的两件事（对应 sleep_beat.gd 的 TAP_SLOP / _drop_medicine）：
##   1. 单击药片 / 单击糖果 —— **一声不出**，不计 miss、不弹对话框、东西留在原位；
##   2. 药片真的拖进掌心并判定成功 —— 那一刻**照旧**播成功音效（sfx_success），
##      并把这一段交出去。
##
## 音效不靠听：每帧扫一遍 AudioDirector 的音效池，谁从「没在响」变成「在响」
## 就记一条 (时刻, 音效名)。于是「点一下之后有没有声音」是数出来的，不是感觉出来的。
##
## 用法（非 headless，要真出帧才收得到输入与音频节点）：
##   godot --path . --resolution 1280x720 res://tools/sleep_pill_click_probe.tscn -- --lang=zh
## 通过时逐条打 `[pill-click] OK`，失败打 `[pill-click] FAIL`，最后一行 `[pill-click] PASS/FAIL`。

const PILL_LAND := Vector2(909, 306)
const CANDY_POS := Vector2(1028, 294)
const PALM := Vector2(266, 342)

## 单击与成功各留一段观察窗（秒）：窗内出现的任何一记音效都算这一下的反应
const WINDOW := 1.2

var _sfx: Array = []            # [{t: 秒, id: 音效名}]
var _was_playing: Dictionary = {}
var _clock: float = 0.0
var _fails: int = 0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--lang="):
			Settings.set_language(a.substr(7))
	DisplayServer.window_set_size(Vector2i(1280, 720))
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_ALWAYS_ON_TOP, true)
	DisplayServer.window_move_to_foreground()
	await get_tree().process_frame
	GameGlobal.wipe_save()
	GameGlobal.begin_new_dream()
	await LevelDirector.start_game(&"memory_08")
	await _run()


func _run() -> void:
	# ---- 3.1 ~ 3.3 走完（与本项无关，沿用 sleep_pill_probe 的节奏）----
	await _wait(4.2)
	await _wait_live(&"mem08b_light")
	await _click(Vector2(238, 186))
	await _wait_live(&"mem08b_towel")
	await _wait(1.4)
	await _drag(Vector2(975, 240), Vector2(300, 252), 0.9)
	await _wait(4.2)

	# ---- 3.4：点开瓶盖 → 药片弹出落地 ----
	await _wait_live(&"mem08b_medicine")
	var beat := _beat()
	await _click(Vector2(825, 171))
	await _wait(2.6)
	if beat == null:
		beat = _beat()
	if beat == null:
		print("[pill-click] FAIL 找不到 3.4 的交互件")
		_finish()
		return
	var pill := beat.get("_pill") as Sprite2D
	if pill == null:
		print("[pill-click] FAIL 药片没弹出来")
		_finish()
		return

	# ---- 1. 单击药片：应当完全静默 ----
	var miss_before := beat.miss_count
	var home := pill.position
	var t0 := _clock
	await _tap(PILL_LAND)
	await _wait(WINDOW)
	var silent := _sfx_between(t0, _clock)
	_expect(silent.is_empty(), "单击药片没有声音（窗内音效：%s）" % str(silent))
	_expect(beat.miss_count == miss_before, "单击药片不计 miss（%d → %d）"
			% [miss_before, beat.miss_count])
	_expect(pill.visible and pill.position.distance_to(home) < 2.0, "单击药片后它留在柜面原位")
	_expect(beat.is_live(), "单击药片后这一段仍在等玩家操作")

	# ---- 2. 单击糖果：同样静默 ----
	var candy := _candy(beat)
	if candy == null:
		print("[pill-click] FAIL 找不到糖")
	else:
		var c_home := candy.position
		var miss_c := beat.miss_count
		var t1 := _clock
		await _tap(CANDY_POS)
		await _wait(WINDOW)
		var silent_c := _sfx_between(t1, _clock)
		_expect(silent_c.is_empty(), "单击糖果没有声音（窗内音效：%s）" % str(silent_c))
		_expect(beat.miss_count == miss_c, "单击糖果不计 miss（%d → %d）"
				% [miss_c, beat.miss_count])
		_expect(candy.visible and candy.position.distance_to(c_home) < 2.0,
				"单击糖果后它留在柜面原位")

	# ---- 3. 药片拖进掌心：这一下必须出声 ----
	var t2 := _clock
	var success_id: StringName = beat.data.sfx_success
	await _drag(PILL_LAND, PALM, 0.9)
	await _wait(1.0)
	var got := _sfx_between(t2, _clock)
	_expect(got.has(String(success_id)), "拖进掌心播出成功音效 %s（实际：%s）"
			% [String(success_id), str(got)])
	_expect(bool(beat.get("_pill_placed")), "药片被判定进了掌心")
	_expect(beat.solved or beat._completed, "这一段交出去了")

	_finish()


# ---------------------------------------------------------------- 断言

func _expect(ok: bool, what: String) -> void:
	if ok:
		print("[pill-click] OK   ", what)
	else:
		_fails += 1
		print("[pill-click] FAIL ", what)


func _finish() -> void:
	print("[pill-click] %s 失败 %d 项" % ["PASS" if _fails == 0 else "FAIL", _fails])
	print("[pill-click] 全程音效：", str(_sfx))
	await get_tree().create_timer(0.3, false).timeout
	get_tree().quit(0 if _fails == 0 else 1)


# ---------------------------------------------------------------- 音效监听
#
# play_sfx() 没有信号，所以这里逐帧看音效池：某个播放器从「没在响」翻成「在响」
# 就是新起了一记，按 stream 反查音效名记下来。（同一个播放器连播两条会漏一条，
# 但这几记音效的间隔远大于一帧，够用。）
#
# 必须写成 _process 回调，**不能**写成 `while true + await get_tree().process_frame`
# 的协程：实测那种写法会让 LevelDirector.start_game() 的 await 一直不返回，
# 关卡根本起不来（探针会卡在开局，一句输出都没有）。

func _process(delta: float) -> void:
	_clock += delta
	var bank: Dictionary = AudioDirector.get("_bank")
	var pool: Array = AudioDirector.get("_pool")
	for p in pool:
		var ap := p as AudioStreamPlayer
		if ap == null:
			continue
		var key := ap.get_instance_id()
		var playing := ap.playing and ap.stream != null
		var was := bool(_was_playing.get(key, false))
		if playing and not was:
			_sfx.append({"t": _clock, "id": _name_of(bank, ap.stream)})
		_was_playing[key] = playing


func _name_of(bank: Dictionary, stream: AudioStream) -> String:
	for k in bank.keys():
		if bank[k] == stream:
			return String(k)
	return "?"


func _sfx_between(from: float, to: float) -> Array:
	var out: Array = []
	for e in _sfx:
		var t := float(e["t"])
		if t >= from and t <= to:
			out.append(e["id"])
	return out


# ---------------------------------------------------------------- 读数

func _beat() -> SleepBeat:
	for n in get_tree().root.find_children("*", "Node2D", true, false):
		var b := n as SleepBeat
		if b != null and b.data != null and b.data.interact_id == &"mem08b_medicine":
			return b
	return null


func _candy(beat: SleepBeat) -> Sprite2D:
	var s := beat.get("_candy") as Sprite2D
	return s


func _wait_live(id: StringName, timeout: float = 15.0) -> void:
	var t := 0.0
	while t < timeout:
		var b := _find_beat(id)
		if b != null and b.is_live():
			return
		await get_tree().create_timer(0.05, false).timeout
		t += 0.05
	print("[pill-click] 等不到 ", id, " 解锁")


func _find_beat(id: StringName) -> SleepBeat:
	for n in get_tree().root.find_children("*", "Node2D", true, false):
		var b := n as SleepBeat
		if b != null and b.data != null and b.data.interact_id == id:
			return b
	return null


# ---------------------------------------------------------------- 输入灌入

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


## 真正的「单击」：指针移过去、按下、同一帧松开，中间没有任何位移
func _tap(p: Vector2) -> void:
	_move(p)
	await get_tree().process_frame
	_press(p)
	await get_tree().process_frame
	_release(p)
	await get_tree().process_frame


func _click(p: Vector2) -> void:
	await _tap(p)


func _drag(from: Vector2, to: Vector2, dur: float) -> void:
	_move(from)
	await get_tree().process_frame
	_press(from)
	await get_tree().process_frame
	var steps := 14
	for i in range(1, steps + 1):
		_move(from.lerp(to, float(i) / float(steps)))
		await get_tree().create_timer(dur / float(steps), false).timeout
	_release(to)
	await get_tree().process_frame


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec, false).timeout
