extends Node
## 监护仪音效探针：确认 AudioDirector 的音效库真的装进了 ng_error / ng_confirm，
## 并且点下去那一刻 SFX 池里确实有流在播。
##
## 为什么要这个：play_sfx() 在 _bank 缺 id 时是**静默 return**，
## 不报错、不告警，代码看着「调了」，实际一声不响。

const LEVEL_SCENE := "res://scenes/levels_ng/ng_level_03_rescue_v2.tscn"

var _tag := "sfx"


func _ready() -> void:
	for a in OS.get_cmdline_args():
		if a.begins_with("--tag="):
			_tag = a.substr(6)
	await _run()


func _settle(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func _run() -> void:
	print("[sfx] ---- 音效库 ----")
	for id in [&"ng_error", &"ng_confirm", &"ng_beep", &"ng_card", &"ng_reward"]:
		var has: bool = AudioDirector._bank.has(id)
		var s: AudioStream = AudioDirector._bank.get(id)
		var dur := -1.0
		if s is AudioStreamWAV:
			var w := s as AudioStreamWAV
			dur = float(w.data.size()) / float(w.mix_rate * 2.0)
		elif s is AudioStream:
			dur = s.get_length()
		print("[sfx] %-12s bank=%s len=%.2fs %s" % [id, has, dur,
				"" if has else "  <<< 缺失，play_sfx 会静默跳过"])

	print("[sfx] ---- 直接播一记，看池子 ----")
	AudioDirector.play_sfx(&"ng_error")
	await _settle(0.05)
	print("[sfx] pool_playing=", _pool_snapshot())

	# 进关卡，走到监护仪，真点一下，再听池子
	var entry: Node = load(LEVEL_SCENE).instantiate()
	add_child(entry)
	await _settle(0.6)

	var r1: Node = entry.get_node_or_null("Interacts/Rescue1")
	if r1 == null:
		_fail("找不到 Interacts/Rescue1")
		return

	# 直接构造到「第三轮 + 监护仪」这一拍
	var stage: Node = entry.get_node_or_null("Stage")
	if stage != null:
		stage.set_process(false)
		if stage.has_method("unlock_input"):
			stage.call("unlock_input")
	r1.set("_locked", false)
	r1.call("begin_round", 3)
	await _settle(0.3)
	var cp: Node2D = r1.get_node_or_null("PopupCart") as Node2D
	if cp != null:
		cp.visible = false
	r1.set("_phase", 6)
	r1.call("_show_popup", 5)
	await _settle(0.7)

	print("[sfx] ---- 真实点一下旋钮（应弹框 + 出声）----")
	var knob: Node2D = r1.get_node("PopupMonitor/Knob")
	r1.set("_locked", false)
	if stage != null and stage.has_method("unlock_input"):
		stage.call("unlock_input")
	_silence_pool()
	await _settle(0.05)
	r1.call("_on_press", knob.global_position)
	await _settle(0.03)
	print("[sfx] 点后池子=", _pool_snapshot())
	print("[sfx] err_visible=", r1.call("monitor_error_visible"),
			" clicks=", r1.get("_mon_clicks"))

	# ---- 完整三次点击序列：每次弹框各一记拒绝音，第三次一记机器音 + 一记确认音 ----
	# 用 _pool_idx 的增量数播放次数（play_sfx 每调一次就轮一格声道），
	# 比「看某个声道 playing」可靠，短音效可能已经播完。
	r1.set("_mon_clicks", 0)
	r1.set("_mon_done", false)
	r1.set("_phase", 6)
	r1.call("hide_monitor_error", true)
	await _settle(0.2)

	var cross: Node2D = r1.get_node("MonitorError/Cross")
	var total := 0
	for i in range(1, 4):
		_unlock(r1, stage)
		_silence_pool()
		var before: int = AudioDirector._pool_idx
		r1.call("_on_press", knob.global_position)
		await _settle(0.16)         # 等确认音那个 0.12s 的延迟回调
		var played := _played_since(before)
		total += played
		print("[sfx] 第%d次点旋钮 -> 播放%d记 %s | 弹框=%s clicks=%d" % [
				i, played, _pool_snapshot(),
				r1.call("monitor_error_visible"), r1.get("_mon_clicks")])
		if i < 3:
			_unlock(r1, stage)
			var b2: int = AudioDirector._pool_idx
			r1.call("_on_press", cross.global_position)
			await _settle(0.2)
			print("[sfx]   叉掉 -> 播放%d记 弹框=%s" % [
					_played_since(b2),
					r1.call("monitor_error_visible")])

	print("[sfx] 全程共 %d 记音效, mon_done=%s" % [total, r1.get("_mon_done")])
	if total != 4:
		_fail("期望 4 记（2×拒绝 + 1×机器 + 1×确认），实际 %d" % total)
	if not r1.get("_mon_done"):
		_fail("第三下没点亮监护仪")

	print("[sfx] DONE tag=", _tag)


func _played_since(before: int) -> int:
	var n: int = AudioDirector._pool.size()
	return ((AudioDirector._pool_idx - before) % n + n) % n


func _unlock(r1: Node, stage: Node) -> void:
	r1.set("_locked", false)
	if stage != null:
		stage.set_process(false)
		if stage.has_method("unlock_input"):
			stage.call("unlock_input")


func _silence_pool() -> void:
	for p in AudioDirector._pool:
		var ap := p as AudioStreamPlayer
		ap.stop()


func _pool_snapshot() -> String:
	var out: Array[String] = []
	for p in AudioDirector._pool:
		var ap := p as AudioStreamPlayer
		if ap.playing:
			out.append("%s@%.1fdB" % [ap.stream.resource_path.get_file(), ap.volume_db])
	return "静音" if out.is_empty() else ", ".join(out)


func _fail(msg: String) -> void:
	print("[sfx] FAIL: ", msg)
	get_tree().quit(1)
