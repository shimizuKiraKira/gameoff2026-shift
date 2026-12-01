extends Node
## 二周目第三关 · 三轮抢救警报流切换探针（开发用，headless 即可）。
##   godot --headless --path . res://tools/ng03_alarm_probe.tscn
##
## 真把 ng_level_03_rescue_v2.tscn 实例化，逐轮调 Stage._alarm_on(r) 验：
##   第 1/2 轮 = 场景直挂的原版 警报.wav；第 3 轮 = alarm_rescue_urgent.wav；
##   两条流都补成整段 LOOP_FORWARD；换流后确实起播、电平回到 -10 dB；
##   3 → 1 的反向换流也成立（失败重来/重进关卡不会卡在急促版上）。

const BASE := "res://assets/audio/警报.wav"
const URGENT := "res://assets/audio/alarm_rescue_urgent.wav"
const SCENE := "res://scenes/levels_ng/ng_level_03_rescue_v2.tscn"

var _bad := 0


func _ready() -> void:
	await get_tree().process_frame

	var expect_base: AudioStream = load(BASE)
	var expect_urgent: AudioStream = load(URGENT)
	if expect_base == null or expect_urgent == null:
		_fail("两条警报素材有加载不出来的")
		_finish()
		return
	print("[ng03-alarm] 原版 %.3fs / 急促版 %.3fs"
			% [expect_base.get_length(), expect_urgent.get_length()])

	var packed: PackedScene = load(SCENE)
	if packed == null:
		_fail("关卡场景加载失败")
		_finish()
		return
	var inst := packed.instantiate()
	# 场景根节点平时由 LevelDirector 注入 level_data；探针直接实例化时补上，
	# 免得 LevelEntry._ready() 报一条与本改动无关的「没有绑定 LevelData」。
	inst.set("level_data", load("res://resources/level_data_ng/ng_03_rescue_v2.tres"))
	add_child(inst)
	await get_tree().process_frame

	var stage := inst.get_node_or_null("Stage")
	var alarm := inst.get_node_or_null("Alarm") as AudioStreamPlayer
	if stage == null or alarm == null:
		_fail("拿不到 Stage / Alarm 节点")
		_finish()
		return

	var base := stage.get("_alarm_base") as AudioStream
	var urgent := stage.get("_alarm_urgent") as AudioStream
	_check(base == expect_base, "_ready 缓存的原版流")
	_check(urgent == expect_urgent, "_ready 缓存的急促版流")
	_check_loop(base as AudioStreamWAV, "原版")
	_check_loop(urgent as AudioStreamWAV, "急促版")

	for r in [1, 2, 3, 3, 1]:
		stage.call("_alarm_on", r)
		var want: AudioStream = expect_urgent if r == 3 else expect_base
		_check(alarm.stream == want, "round %d 用的流%s" % [r, "" if r == 3 else "（原版）"])
		_check(alarm.playing, "round %d 起播" % r)
		_check(absf(alarm.volume_db - (-10.0)) < 0.01, "round %d 电平 -10 dB" % r)
		_check_loop(alarm.stream as AudioStreamWAV, "round %d 在播的流" % r)

	_finish()


func _check_loop(w: AudioStreamWAV, label: String) -> void:
	if w == null:
		_fail(label + "：不是 AudioStreamWAV")
		return
	_check(w.loop_mode == AudioStreamWAV.LOOP_FORWARD, label + " LOOP_FORWARD")
	_check(w.loop_begin == 0, label + " loop_begin=0")
	var want := int(w.mix_rate * w.get_length())
	_check(absf(float(w.loop_end - want)) <= 2.0, label + " loop_end=整段(%d)" % want)


func _check(ok: bool, what: String) -> void:
	if ok:
		print("[ng03-alarm] PASS  ", what)
	else:
		_fail(what)


func _fail(msg: String) -> void:
	_bad += 1
	printerr("[ng03-alarm] FAIL  ", msg)


func _finish() -> void:
	print("[ng03-alarm] FAILED: %d" % _bad)
	get_tree().quit(1 if _bad > 0 else 0)
