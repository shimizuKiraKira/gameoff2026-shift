extends Node2D
## 二周目第三关 · 三轮抢救的导演（重建版，独立场景）。
##
## 一轮的时间轴：
##   警报先行（第一轮 1.5s，后续轮 1.2s；警报.wav 一直循环）
##   → 屏幕糊上白滤镜 + 第一弹窗 + 音乐重放（第二轮见下面的例外：跳过曲子开头的静音前奏）
##   → 前两轮：本轮要的件数一做完就进收尾，不等音乐走到重拍（ROUND_END）；
##     第三轮保持原逻辑，仍等那一记「砸下来」再收。
##     没做完 → 先把本轮曲子的尾音自然放完，再黑屏回到本轮开头完全重来（含 3 秒静止），直到做完
##
## 提前收尾只改「什么时候进完成画面」：模糊/滤镜/背景交叉淡入照旧，
## 音乐沿用 _after_round1/2 压到 -20dB 的渐弱（当「妈妈在」底噪），警报改短渐弱。
## 第二轮进场仍先把上一首收静再响警报（用户 2026-11-10 的时序要求不变）。
##
## 第二阶段（第二轮）例外，用户点名的时序（2026-11-10）：
##   进这一阶段先把上一轮「妈妈在」那段 -20dB 的尾音收干净（警报不许和音乐叠着来），
##   然后警报响 → 1.2s → **音乐跳过 1.875s 静音前奏起播 + 同帧弹出本轮交互框**。
##   音乐不许早于警报，交互框不许早于/晚于音乐启动。
##
## 三轮之间的景：
##   第一轮后 → 组合2_前（模糊式切换）+「妈妈在」，静 3 秒进第二轮
##   第二轮后 → 组合3（模糊式切换，之后留一层糊版底图模拟神志不清，
##              但弹窗本身不糊）+「妈妈在」，5 秒进第三轮
##   第三轮后 → R3.4：不断弹出「孩子挺住」文字框，5 秒里音效一点点减小，
##              再一起淡掉、整屏推白，收尾进结尾

## 抢救音乐：三轮各一首（rescue_stage1/2/3，用户桌面提供，均已入库转 16bit）
const MUSIC_PATHS := {
	1: "res://assets/audio/bgm_rescue_stage1.wav",
	2: "res://assets/audio/bgm_rescue_stage2.wav",
	3: "res://assets/audio/bgm_rescue_stage3.wav",
}
const MUSIC_DB := -3.0
## 第三轮仍踩在本轮音乐**最后一小节里那一记突然加重的拍点**上；
## 前两轮现在玩家做完就收，这个点只当「没做完才等」的重拍/失败判定基准。
## （对文件逐毫秒量 1ms RMS 包络，取尾段突增到峰值的时刻，不是曲子放完）：
##   第一轮 13.140s = 那记「砸下来」冲到 0 dBFS 的峰值
##   第二轮 12.243s = 尾段最强拍（12.241 起音、12.243 冲到 -5.4 dBFS）
##   第三轮 12.202s = 尾段最强拍（12.187 起音、12.202 冲到 -5.9 dBFS）
## 旧值 13.120 / 12.450 落在衰减尾巴上（已经跌到 -30 dB 以下），
## 听起来就是「音乐放完了才收」；改到峰点才有那一下冲击。
const ROUND_END := {1: 13.14, 2: 12.243, 3: 12.202}
## 每首音乐开头的静音前奏（对文件逐 5ms 量：第一首 0s，第二、三首都是 1.875s）。
## 交互弹窗必须等音乐**真正响了**才出现 —— 不许「弹窗先出、音乐没响」，
## 否则玩家白捡了静音前奏那一段反应时间（用户两次点名）。
## 第二阶段改为「起播就跳过这段静音」（replay_music 的 from 参数），
## 于是起播那一帧=有声那一帧，弹窗与音乐同帧放行（见 _run_round 里的 r == 2 分支）。
const MUSIC_LEAD := {1: 0.0, 2: 1.875, 3: 1.875}
## 第二阶段进场前把上一轮的曲子收干净用的时长（警报必须是这一阶段第一个响的声音）
const MUSIC_TAIL_OUT := 0.45
## 前两轮玩家做完后的警报渐弱时长。原来按「离重拍还有多久」算，
## 提前收尾时会拖成十几秒，听感就是警报一直压着完成画面，所以固定成短渐弱。
const EARLY_CLEAR_FADE := 0.9
## 开场静止 / 警报先行 / 轮间静止
const INTRO_HOLD := 3.0
const ALARM_LEAD := 1.5
const ALARM_LEAD_LATER := 1.2
const BETWEEN_HOLD := 3.0
const BETWEEN3_HOLD := 5.0
## 失败回环
const BLACK_IN := 0.5
const BLACK_HOLD := 0.8
const RETRY_HOLD := 3.0
## 重拍（ROUND_END）只是「砸下来」那一击，不是曲子的结束：三条抢救曲都长 18.63s，
## 后面还留着 5~6s 的自然衰减。失败时先听到素材尾，再在末尾静音段里收电平，
## 免得循环播放器跳回开头时带出新的一拍、也免得重置把衰减尾巴掐断。
const RETRY_TAIL_FADE := 0.6
## 收尾（R3.4）
const FINALE_SEC := 5.0
## 「妈妈在」气泡：字号与最多行数（放大气泡后中文一行、英文最多两行）
const BUBBLE_FONT_PX := 52
const BUBBLE_MAX_LINES := 2

@export var bg1_path: NodePath
@export var bg2_path: NodePath
@export var bg3_path: NodePath
@export var soft3_path: NodePath
@export var filter_path: NodePath
@export var veil_path: NodePath
@export var whiteout_path: NodePath
@export var alarm_path: NodePath
@export var bubble_path: NodePath
@export var bubble2_path: NodePath
@export var blur_path: NodePath
@export var rescue_path: NodePath

var _bg1: Sprite2D = null
var _bg2: Sprite2D = null
var _bg3: Sprite2D = null
var _soft3: Sprite2D = null
var _filter: ColorRect = null
var _veil: ColorRect = null
var _whiteout: ColorRect = null
var _alarm: AudioStreamPlayer = null
var _bubble: Node2D = null
var _bubble2: Node2D = null
var _blur_layer: CanvasLayer = null
var _blur_mat: ShaderMaterial = null
var _rescue: Node = null

var _intro_done: bool = false
var _round: int = 1
## 前两轮：玩家已经在重拍之前做完所有小交互，等音乐的 await 要立刻放行
var _cleared_early: bool = false


func _ready() -> void:
	_bg1 = get_node_or_null(bg1_path) as Sprite2D
	_bg2 = get_node_or_null(bg2_path) as Sprite2D
	_bg3 = get_node_or_null(bg3_path) as Sprite2D
	_soft3 = get_node_or_null(soft3_path) as Sprite2D
	_filter = get_node_or_null(filter_path) as ColorRect
	_veil = get_node_or_null(veil_path) as ColorRect
	_whiteout = get_node_or_null(whiteout_path) as ColorRect
	_alarm = get_node_or_null(alarm_path) as AudioStreamPlayer
	_bubble = get_node_or_null(bubble_path) as Node2D
	_bubble2 = get_node_or_null(bubble2_path) as Node2D
	_rescue = get_node_or_null(rescue_path)
	if blur_path != null:
		_blur_layer = get_node_or_null(blur_path) as CanvasLayer
		if _blur_layer != null:
			var rect := _blur_layer.get_node_or_null("Rect") as ColorRect
			if rect != null:
				_blur_mat = rect.material as ShaderMaterial

	for n in [_bg2, _bg3, _soft3]:
		if n != null:
			n.modulate.a = 0.0
	if _filter != null:
		_filter.modulate.a = 0.0
	if _veil != null:
		_veil.modulate.a = 0.0
	if _whiteout != null:
		_whiteout.modulate.a = 0.0
	for b in [_bubble, _bubble2]:
		if b != null:
			b.visible = false
			_bubble_style(b)
	if _alarm != null and _alarm.stream is AudioStreamWAV:
		var s := _alarm.stream as AudioStreamWAV
		if s.loop_mode == AudioStreamWAV.LOOP_DISABLED:
			s.loop_mode = AudioStreamWAV.LOOP_FORWARD
			s.loop_begin = 0
			s.loop_end = int(s.mix_rate * s.get_length())
	if _rescue != null:
		if not _rescue.is_connected("rescue_unlocked", _on_rescue_unlocked):
			_rescue.connect("rescue_unlocked", _on_rescue_unlocked)
		if not _rescue.is_connected("rescue_cleared", _on_rescue_cleared):
			_rescue.connect("rescue_cleared", _on_rescue_cleared)

	_play_intro()


## 台词框里的字统一走正文字体（PF 频凡胡涂体，含汉字）
func _bubble_style(b: Node2D) -> void:
	var label := b.get_node_or_null("Text") as Label
	if label == null:
		return
	label.add_theme_font_override("font", Fonts.story())
	label.add_theme_font_size_override("font_size", BUBBLE_FONT_PX)
	label.add_theme_color_override("font_color", Color(0.07, 0.07, 0.09))
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


## 开场：组合1_前 静止 3 秒（重进不重播开场）
func _play_intro() -> void:
	if GameGlobal.is_interact_done(&"ng03v2_rescue_1", 2):
		_intro_done = true
		LevelDirector.release_intro_now()
		return
	await get_tree().create_timer(INTRO_HOLD, false).timeout
	if not is_inside_tree():
		return
	_intro_done = true
	LevelDirector.release_intro_now()
	if _rescue != null and bool(_rescue.get("unlocked")):
		_run_round(1)


# ---------------------------------------------------------------- 抢救主循环

func _on_rescue_unlocked() -> void:
	if not _intro_done:
		return
	_run_round(1)


func _round_len() -> float:
	return float(ROUND_END.get(_round, 12.45))


func _run_round(r: int) -> void:
	_round = r
	_cleared_early = false
	# 第二阶段起手：先把上一轮留下的曲子收干净，再响警报。
	# 「妈妈在」那段是把上一首压到 -20dB 继续放的，直接开警报的话，听感就是
	# 「音乐早就响着、警报后插进来」——用户要求警报必须是这一阶段第一个声音。
	if r == 2:
		AudioDirector.set_music_volume(-60.0, MUSIC_TAIL_OUT)
		await _wait(MUSIC_TAIL_OUT + 0.05)
		if not is_inside_tree():
			return
	var t0 := Time.get_ticks_msec()
	print("[ng03-st] round %d: 警报起 (t=0.00s)" % r)
	_alarm_on()
	await _wait(ALARM_LEAD if r <= 1 else ALARM_LEAD_LATER)
	if not is_inside_tree():
		return
	if _filter != null:
		var tw := create_tween()
		tw.tween_property(_filter, "modulate:a", 1.0, 0.8) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	# 每轮都重放本轮的曲子（同一 stream 会早退，见 AudioDirector.replay_music）。
	# 第二阶段跳过 1.875s 静音前奏 —— 起播那一帧就是有声那一帧，下面不等前奏，
	# 交互框与音乐启动严格同帧；其余轮次仍从第 0 秒起、等音乐真的响了再放行。
	var lead: float = float(MUSIC_LEAD.get(r, 0.0))
	var from: float = lead if r == 2 else 0.0
	AudioDirector.replay_music(String(MUSIC_PATHS.get(r, MUSIC_PATHS[1])), MUSIC_DB, 0.25, from)
	print("[ng03-st] round %d: 音乐流起 (t=+%.2fs, from %.3fs)"
			% [r, (Time.get_ticks_msec() - t0) / 1000.0, from])
	# 只有「还差一段静音前奏」的轮次才等：音乐完全启动的那一刻才放行交互 ——
	# 不许弹窗先出、音乐没响，也不许弹窗拖到音乐响过之后。
	if lead > from:
		await _wait_music(lead)
		if not is_inside_tree():
			return
	if _rescue != null:
		_rescue.call("begin_round", r)
	print("[ng03-st] round %d: 弹窗放行 (t=+%.2fs, 音乐位置 %.3fs)"
			% [r, (Time.get_ticks_msec() - t0) / 1000.0, AudioDirector.music_position()])
	# 前两轮一旦 rescue_cleared 就放行等待，第三轮仍等重拍（early_ok 在那边被忽略）
	await _wait_music(_round_len(), true)
	if not is_inside_tree():
		return
	# 回归用的一行探针：记下本轮真正收在音乐的第几秒
	if _cleared_early:
		print("[ng03-st] round %d end at music %.3fs (提前收，target %.3fs)"
				% [_round, AudioDirector.music_position(), _round_len()])
	else:
		print("[ng03-st] round %d end at music %.3fs (target %.3fs)"
				% [_round, AudioDirector.music_position(), _round_len()])
	# 提前收时警报正在短渐弱里，别在这里掐断尾巴；第三轮照旧立即停
	if not _cleared_early:
		_alarm_off()
	var ok: bool = _rescue != null and bool(_rescue.call("is_cleared"))
	if not ok:
		await _fail_and_restart(r)
		return
	match r:
		2:
			await _after_round2()
		3:
			await _finale()
		_:
			await _after_round1()


## 本轮件数做完：前两轮立刻放行等待并短渐弱警报，第三轮仍按到重拍的剩余时长衰减
func _on_rescue_cleared() -> void:
	if _round <= 2:
		_cleared_early = true
		print("[ng03-st] round %d: 玩家做完，提前进完成画面 (music %.3fs)"
				% [_round, AudioDirector.music_position()])
	if _alarm == null or not _alarm.playing:
		return
	var left := clampf(_round_len() - AudioDirector.music_position(), 0.2, _round_len())
	if _round <= 2:
		left = minf(left, EARLY_CLEAR_FADE)
	var tw := create_tween()
	tw.tween_property(_alarm, "volume_db", -60.0, left) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


func _alarm_on() -> void:
	if _alarm != null:
		_alarm.volume_db = -10.0
		if not _alarm.playing:
			_alarm.play()
		else:
			_alarm.stream_paused = false


func _alarm_off() -> void:
	if _alarm != null and _alarm.playing:
		_alarm.stop()


## 第一轮收尾：模糊底下换 组合2_前，浮现「妈妈在」，静 3 秒进第二轮
func _after_round1() -> void:
	AudioDirector.set_music_volume(-20.0, 2.4)
	if _rescue != null:
		_rescue.call("dismiss_popups")
	_blur_to(1.0, 0.45)
	await _wait(0.55)
	if not is_inside_tree():
		return
	var tw := create_tween().set_parallel(true)
	if _filter != null:
		tw.tween_property(_filter, "modulate:a", 0.0, 1.0) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if _bg2 != null:
		tw.tween_property(_bg2, "modulate:a", 1.0, 0.9) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	await _wait(1.05)
	if not is_inside_tree():
		return
	_blur_to(0.0, 0.7)
	await _wait(0.8)
	if not is_inside_tree():
		return
	await _show_line(_bubble, 3.2)
	if not is_inside_tree():
		return
	await _wait(BETWEEN_HOLD)
	if not is_inside_tree():
		return
	_run_round(2)


## 第二轮收尾：换 组合3（模糊式切换），之后留一层糊版底图当「神志不清」，
## 弹窗不糊；「妈妈在」→ 5 秒进第三轮
func _after_round2() -> void:
	AudioDirector.set_music_volume(-20.0, 2.0)
	if _rescue != null:
		_rescue.call("dismiss_popups")
	_blur_to(1.0, 0.45)
	await _wait(0.55)
	if not is_inside_tree():
		return
	var tw := create_tween().set_parallel(true)
	if _bg3 != null:
		tw.tween_property(_bg3, "modulate:a", 1.0, 0.9) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	await _wait(1.0)
	if not is_inside_tree():
		return
	# 模糊退掉，但压一层预先做好的糊版底图 → 背景糊、弹窗清晰
	_blur_to(0.0, 0.6)
	await _wait(0.5)
	if not is_inside_tree():
		return
	if _soft3 != null:
		var tw2 := create_tween()
		tw2.tween_property(_soft3, "modulate:a", 0.72, 0.8) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	await _wait(0.4)
	if not is_inside_tree():
		return
	await _show_line(_bubble2, 4.2)
	if not is_inside_tree():
		return
	await _wait(BETWEEN3_HOLD)
	if not is_inside_tree():
		return
	_run_round(3)


## R3.4：文字弹窗不断盖上来 → 5 秒里音效一路减小 → 一起淡掉、推白收尾
func _finale() -> void:
	# 旧弹窗留在原地，原来的 5 张新框按原尺寸一张张盖上来（用户要求保留多弹窗）。
	for i in range(5):
		if _rescue != null:
			_rescue.call("pop_extra_dialog", 3 + i)
		await _wait(0.22 if i < 4 else 0.4)
		if not is_inside_tree():
			return
	# 这 5 秒：警报与音乐一起往下走，最后完全消失
	if _alarm != null and _alarm.playing:
		var a := create_tween()
		a.tween_property(_alarm, "volume_db", -60.0, FINALE_SEC) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	AudioDirector.set_music_volume(-60.0, FINALE_SEC)
	await _wait(FINALE_SEC)
	if not is_inside_tree():
		return
	# 不再淡掉弹窗、也不再推白：三张框还铺在屏幕上，直接交给 LevelDirector 的黑转场
	if _rescue != null:
		_rescue.call("finish")


## 「妈妈在」气泡：淡入 → 停 hold → 淡出
func _show_line(b: Node2D, hold: float) -> void:
	if b == null:
		await _wait(hold)
		return
	var label := b.get_node_or_null("Text") as Label
	if label != null:
		label.text = Loc.t("ng_rescue.line.mom1" if b == _bubble else "ng_rescue.line.mom2")
		_fit_bubble_text(label)
	b.visible = true
	b.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(b, "modulate:a", 1.0, 0.7) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	await _wait(hold)
	if not is_inside_tree():
		return
	var tw2 := create_tween()
	tw2.tween_property(b, "modulate:a", 0.0, 0.6) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	await _wait(0.7)


## 台词按框宽自动折行；英文过长时降字号，始终压在两行内，不越出气泡
func _fit_bubble_text(label: Label) -> void:
	var font := label.get_theme_font("font")
	if font == null:
		return
	label.add_theme_font_size_override("font_size", BUBBLE_FONT_PX)
	var size := BUBBLE_FONT_PX
	var max_w := maxf(label.offset_right - label.offset_left - 8.0, 1.0)
	var raw_w := font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	if raw_w > max_w * float(BUBBLE_MAX_LINES):
		size = maxi(32, int(float(size) * (max_w * float(BUBBLE_MAX_LINES)) / raw_w))
		label.add_theme_font_size_override("font_size", size)


## 失败：先把曲子放到尾 → 黑屏 → 回到本轮开头（同一背景）→ 完全重来（含 3 秒静止）
func _fail_and_restart(r: int) -> void:
	await _wait_music_tail()
	if not is_inside_tree():
		return
	print("[ng03-st] round %d: 曲尾收干净，进重置" % r)
	AudioDirector.set_music_volume(-60.0, 0.05)
	if _veil != null:
		var tw := create_tween()
		tw.tween_property(_veil, "modulate:a", 1.0, BLACK_IN) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	await _wait(BLACK_IN + BLACK_HOLD)
	if not is_inside_tree():
		return
	if _filter != null:
		_filter.modulate.a = 0.0
	if _rescue != null:
		_rescue.call("reset_rescue")
	if _veil != null:
		var tw2 := create_tween()
		tw2.tween_property(_veil, "modulate:a", 0.0, 0.5) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	await _wait(RETRY_HOLD)
	if not is_inside_tree():
		return
	_run_round(r)


## 整屏模糊（复用 sleep_blur，mip 采样）：v 0→1
func _blur_to(v: float, dur: float) -> void:
	if _blur_layer == null or _blur_mat == null:
		return
	if v > 0.001:
		_blur_layer.visible = true
	var tw := create_tween()
	tw.tween_method(_set_blur, _get_blur(), v, dur)
	if v <= 0.001:
		tw.finished.connect(func() -> void: _blur_layer.visible = false)


func _get_blur() -> float:
	return float(_blur_mat.get_shader_parameter(&"strength"))


func _set_blur(v: float) -> void:
	_blur_mat.set_shader_parameter(&"strength", v)


# ---------------------------------------------------------------- 工具

func _wait(sec: float) -> void:
	if sec > 0.0:
		await get_tree().create_timer(sec, false).timeout


## 等**音频流自己**走到 sec 秒（不是等墙钟）。
## early_ok=true 时，前两轮玩家先做完就直接返回，不再陪音乐走到重拍。
func _wait_music(sec: float, early_ok: bool = false) -> void:
	var spent := 0.0
	while is_inside_tree():
		if early_ok and _round <= 2 and _cleared_early:
			return
		if AudioDirector.music_position() >= sec:
			return
		await get_tree().process_frame
		spent += get_process_delta_time()
		if spent >= sec + 3.0:
			push_warning("[ng03r1] 音乐没走到 %.2fs（播放器没起来？）按墙钟兜底" % sec)
			return


## 失败分支专用：把本轮曲子从重拍一直听到素材尾，再交回重置流程。
## 不能按 ROUND_END 收 —— 那是峰值拍点，后面还有几秒衰减；直接淡出会把
## 「砸下来」的余韵掐掉，听起来就是收尾无力。播放位置按音频走，不按墙钟猜。
func _wait_music_tail() -> void:
	var total := AudioDirector.music_length()
	var pos := AudioDirector.music_position()
	if total <= 0.0:
		push_warning("[ng03-st] 拿不到曲长，按原时序进重置")
		return
	var remain := maxf(total - RETRY_TAIL_FADE - pos, 0.0)
	print("[ng03-st] round %d: 未完成，等曲尾 pos=%.3fs / len=%.3fs"
			% [_round, pos, total])
	await _wait(remain)
	if not is_inside_tree():
		return
	# 三条曲子的最后一秒本来就是静音段；在这里把电平送到底，循环播放器
	# 跳回开头时就不会带出一声新的起拍，重置也从真正的静默里开始。
	AudioDirector.set_music_volume(-60.0, RETRY_TAIL_FADE)
	await _wait(RETRY_TAIL_FADE + 0.05)
