extends Node2D
## 二周目第三关 · 三轮抢救的导演（重建版，独立场景）。
##
## 一轮的时间轴（音乐规则，用户 2026-12-01 定稿）：
##   进入阶段：不播音乐 → 警报先行（第一轮 1.5s，后续轮 1.2s；警报.wav 一直循环）
##   → 屏幕糊上白滤镜 + 第一弹窗 + 本轮音乐重放
##   → 完成交互：音乐收停（AudioDirector.stop_music）、警报短渐弱后真停
##     （_alarm_fade_out），进完成画面；
##     阶段之间（组合2_前 / 组合3 +「妈妈在」）音乐警报都不留
##   → 下一阶段：又是 静默 → 警报 → 音乐，以此类推
##   前两轮：本轮要的件数一做完就进收尾，不等音乐走到重拍（ROUND_END）；
##   第三轮保持原逻辑，仍等那一记「砸下来」再收，R3.4 收尾里音乐 5 秒渐弱到全无。
##   没做完 → 从重拍那一记起**立即冻结操作**（画面不消失、弹窗不撤，只是点不动了），
##            再把本轮曲子的尾音自然放完，然后黑屏回到本轮开头完全重来（含 3 秒静止），直到做完
##
## 第二阶段沿用的例外（用户 2026-11-10）：
##   音乐跳过 1.875s 静音前奏起播，起播那一帧=有声那一帧，
##   交互框与音乐启动严格同帧（警报先行这一点现在对所有轮次成立，
##   因为上一轮的曲子在完成画面里已经 stop 干净了）。
##
## 三轮之间的景：
##   第一轮后 → 组合2_前（模糊式切换）+「妈妈在」，静 3 秒进第二轮
##   第二轮后 → 组合3（模糊式切换，之后留一层糊版底图模拟神志不清，
##              但弹窗本身不糊）+「妈妈在」，5 秒进第三轮
##   第三轮后 → R3.4：前五件做完时已经落了 15 张台词弹窗；第 6 件监护仪做完不落，
##              等重拍那一记砸下 20 张铺满全屏，音乐同步沉到 -60，静住 0.45s 后黑屏进结局

## 抢救音乐：三轮各一首（rescue_stage1/2/3，用户桌面提供，均已入库转 16bit）
const MUSIC_PATHS := {
	1: "res://assets/audio/bgm_rescue_stage1.wav",
	2: "res://assets/audio/bgm_rescue_stage2.wav",
	3: "res://assets/audio/bgm_rescue_stage3.wav",
}
## 抢救警报循环：场景 Alarm 节点直挂的是原版 `警报.wav`（第 1/2 轮用）；
## 第 3 轮换 `alarm_rescue_urgent.wav` —— 由 tools/gen_ng_alarm_urgent.py 从原版
## 生成，每一声「嘀」的波形/音色/电平逐样本不变，只把「嘀」之间的空隙压掉一半
## （0.232s→0.172s，约 4.3→5.8 记/秒），听上去还是同一台监护仪，只是叫得更急。
## 两条都不进 SFX 池；缺素材时第 3 轮静默回退到原版，不让关卡哑掉。
const ALARM_URGENT_PATH := "res://assets/audio/alarm_rescue_urgent.wav"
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
## 完成交互后音乐收停的渐弱时长（警报的短渐弱 EARLY_CLEAR_FADE 同拍走完，
## 音乐稍长一点，听感是「一并送走」；到 -60 后 AudioDirector 会真的 stop）。
const MUSIC_CLEAR_FADE := 1.2
## 玩家做完后警报的渐弱时长（三轮统一）：渐弱到 -60 后 _alarm_fade_out 会
## 真 stop，不让警报拖进完成画面、更不让它在阶段之间无声循环。
## 原来按「离重拍还有多久」算，提前收尾/第三轮会拖成好几秒残留（已废）。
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
## 判死（音乐最响那一记）之后视线糊掉的最终强度，与轮间转场用的整屏模糊同一档。
## 用户 2026-12-01：「最高音之后屏幕就开始逐渐变模糊，不要呆呆傻傻的原样保持」——
## 曲子还有 5 秒尾巴要放完，这几秒不能把画面原样钉在那里，得一点点糊上去。
const FAIL_BLUR := 1.0
## 判死时曲尾音乐渐弱让位给心跳（不是切断）：第一记心跳必须「贴脸」听得见，
## 音乐退到 -12dB 做远景；尾音放完 _wait_music_tail 自会送到 -60。
const FAIL_MUSIC_DB := -12.0
const FAIL_MUSIC_FADE := 1.2
## ── 判死后的震屏（用户 2026-12-01）──────────────────────────────────────────
## 情境：重拍那一记砸下来，本轮没做完 = 角色没救回来。除了视线一点点糊掉，
## 整个画面还要**震**：先被那一记砸得猛地一晃，然后转成越来越弱的抽搐，
## 跟着糊上去、被黑屏吃掉一起消失。
## 底图正好 1280×720，平移就会露出画面外的黑边，所以抖动期间整层放大
## SHAKE_COVER（像镜头被撞了一下），并且每帧把位移**夹在放大撑出来的余量里** ——
## 这样以后怎么调振幅都不可能露边。
## 2026-12-01 用户嫌幅度太大：位移与缩放增量一律收到原来的 1/3（峰值 15.37px → ≤5.1px）。
const SHAKE_COVER := 1.015        # 抖动期间整层放大倍数（边距：横 9.6px / 纵 5.4px）
const SHAKE_COVER_IN := 0.18      # 放大到 SHAKE_COVER 的时长（短促，像挨了一下）
const SHAKE_PUNCH_PX := 4.0       # 重击那一下的瞬时幅度（原 13.0）
const SHAKE_PUNCH_IN := 0.12      # 重击起振时间（0→峰值）
const SHAKE_PUNCH_DECAY := 0.40   # 重击衰减时间常数（秒，越大拖得越久）
const SHAKE_TREMBLE_PX := 1.6     # 之后持续抽搐的起始幅度（原 5.0）
const SHAKE_TREMBLE_TAIL_PX := 0.4 # 抽搐到尾巴（快进黑屏）时的幅度（原 1.2）
const SHAKE_FREQ_BASE := 3.0      # 抽搐基频（Hz）
const SHAKE_FREQ_SWAY := 1.6      # 频率自身的漂移：3.0±1.6Hz，不是匀速节拍器
const SHAKE_FREQ_SWAY_T := 1.9    # 漂移周期（秒）
## 黑屏压到这个白度时抖动已经基本停住（否则黑底下面还在动，重开那一下会跳）
const SHAKE_DYING_VEIL := 0.85
## 重拍（ROUND_END）只是「砸下来」那一击，不是曲子的结束：三条抢救曲都长 18.63s，
## 后面还留着 5~6s 的自然衰减。失败时先听到素材尾，再在末尾静音段里收电平，
## 免得循环播放器跳回开头时带出新的一拍、也免得重置把衰减尾巴掐断。
const RETRY_TAIL_FADE := 0.6
## 收尾（R3.4）：音乐跟着洪水沉下去的时长由 shouts.flood() 返回，
## 这里只是「静住」的兜底下限（flood 异常返回 0 时别让音乐一瞬间断掉）
const FINALE_SEC := 0.3
## 「妈妈在」气泡：字号与最多行数。
## 12-01 用户反馈「字太大」：原来 52px 时右上那个小气泡（BubbleMom2，文字区仅 348×120）
## 的中文会被挤成三行、最后一行顶出框外，中间大气泡也几乎撑满。
## 44px 时两句中文都稳稳落在两行（7+7），四周留白也回来了；
## 长英文仍由 _fit_bubble_text 按真实折行结果继续降字号兜底。
const BUBBLE_FONT_PX := 44
const BUBBLE_MAX_LINES := 2
## 兜底降字号的下限：再小就糊了，宁可让它多占一行
const BUBBLE_FONT_MIN := 26

## ── 弥留白雾的呼吸（用户 2026-12-01）──────────────────────────────────────
## 第二轮收尾「妈妈陪着你呢，一定要挺住啊」这几秒（已经换到组合3、留了一层糊版
## 底图当「神志不清」），WhiteFilter 不再是一层死白，而是像呼吸一样浓淡起伏：
## 时不时憋住、更白一片，又慢慢泄回去透出底下的画面，给生命垂危的感觉。
## 节奏本身也在漂（喘得快一阵、憋得慢一阵），不是节拍器。
## 幅度按 modulate.a 写；节点 color 的 alpha 是 0.5，所以实际白度 ≈ a × 0.5。
## 2026-12-01 追加：呼吸**不再在第三轮开场收住**，而是一路持续到 R3.4 黑转场；
## 且从第三轮开场起越到后面频率越快（见下面一组常量）。
const BREATH_PERIOD := 2.8          # 一次完整呼吸（秒）
## 幅度不是恒定的：平时只轻轻起伏（闷着），慢包络涨到顶时才来一次深喘，
## 所以是「时不时」加深/放缓，而不是每一下都一样重，也不是节拍器。
const BREATH_AMP_MIN := 0.10        # 浅呼吸（几乎只是轻轻一暗一淡）
const BREATH_AMP_MAX := 0.42        # 深喘（白到几乎化掉 / 又透出来）
const BREATH_RATE_PERIOD := 5.6     # 呼吸速率自身的慢速涨落（±32%）
const BREATH_SWAY_PERIOD := 9.1     # 深浅包络：决定「多久来一次深喘」
const BREATH_PULSE_AMP := 0.045     # 叠一点更快的细颤，像心电不稳
const BREATH_PULSE_PERIOD := 1.05
const BREATH_MIN := 0.52            # 最透：白度 ≈ 0.26，画面清楚一瞬（像缓过来一点）
const BREATH_MAX := 1.55            # 最浓：白度 ≈ 0.78，几乎化掉（像要过去了）
## ── 第三轮：越到后面喘得越快 ──────────────────────────────────────────────
## 从 _run_round(3) 起按第三轮内的时间线性加速：周期 2.8s → 1.15s（频率 ×2.43）。
## 用「相位倍速」推进（除数始终是 BREATH_PERIOD），变频时相位连续、不会跳一下。
## 幅度同时收窄到 55%：真实濒死是浅而快的喘，1.15s 周期配 ±0.42 会变成刺眼频闪。
const BREATH_R3_END_PERIOD := 1.15
const BREATH_R3_RAMP := 16.0        # 约 16 秒走完加速（重拍 12.2s + R3.4 收尾）
const BREATH_R3_DEPTH_END := 0.55   # 最快时的幅度倍率
## ── 与呼吸同节奏的极微抖（用户 2026-12-01）───────────────────────────────
## 不是另一套随机抖动：位移用的就是白雾那个 sin(相位)，呼吸一涨一落、
## 画面同一拍轻轻推一下，所以第三轮提速时它自动跟着变快。
## 「极其略微」= 峰值只有 0.6px；配 0.25% 的放大撑出余量，绝不露黑边。
const BREATH_SHAKE_PX := 0.6
const BREATH_SHAKE_Y := 0.55        # 纵向只有横向的一半多一点
const BREATH_SHAKE_COVER := 1.0025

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
## 场景里直挂的原版循环（第 1/2 轮）与第 3 轮专用的急促版循环
var _alarm_base: AudioStream = null
var _alarm_urgent: AudioStream = null
var _bubble: Node2D = null
var _bubble2: Node2D = null
var _blur_layer: CanvasLayer = null
var _blur_mat: ShaderMaterial = null
var _rescue: Node = null

var _intro_done: bool = false
var _round: int = 1
## 前两轮：玩家已经在重拍之前做完所有小交互，等音乐的 await 要立刻放行
var _cleared_early: bool = false
## 白雾呼吸：一旦 _breath_start() 开起来，就由 _process 独占写 modulate.a，
## 直到 _breath_stop()（关卡交出）为止；其余 tween 遇到呼吸开着时一律让路。
var _breath_on: bool = false
var _breath_t: float = 0.0
var _breath_phase: float = 0.0
## 第三轮加速：从 _run_round(3) 起按 _breath_r3_t 线性提频；
## _breath_speed 是相位倍速（1.0 → BREATH_PERIOD/BREATH_R3_END_PERIOD），探针直接读它验频率。
var _breath_r3: bool = false
var _breath_r3_t: float = 0.0
var _breath_speed: float = 1.0
## 判死后的震屏：_shake_on 期间由 _process 独占画面根节点的 position/scale，
## 黑屏压住时 _shake_stop() 复位（其余任何时刻都不许碰这两个属性）
var _shake_on: bool = false
var _shake_t: float = 0.0
var _shake_len: float = 5.0
var _shake_phase: float = 0.0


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
	if _alarm != null:
		_alarm_base = _alarm.stream
		_ensure_alarm_loop(_alarm_base)
	if ResourceLoader.exists(ALARM_URGENT_PATH):
		_alarm_urgent = load(ALARM_URGENT_PATH) as AudioStreamWAV
		_ensure_alarm_loop(_alarm_urgent)
	else:
		push_warning("[ng03-st] 第三轮急促警报缺失：%s，回退原版循环" % ALARM_URGENT_PATH)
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


# ---------------------------------------------------------------- 白雾呼吸

## 白雾呼吸（第二轮收尾起，穿过整个第三轮直到黑转场）。只在 _breath_on 时写
## modulate.a；第三轮起按 _breath_r3_t 提频，变频用「相位倍速」而不是改除数，
## 所以频率怎么变都不会让画面跳一下。
func _process(delta: float) -> void:
	if _shake_on:
		_update_shake(delta)
	if not _breath_on or _filter == null:
		return
	_breath_t += delta
	_breath_speed = 1.0
	if _breath_r3:
		_breath_r3_t += delta
		var p := clampf(_breath_r3_t / BREATH_R3_RAMP, 0.0, 1.0)
		_breath_speed = lerpf(1.0, BREATH_PERIOD / BREATH_R3_END_PERIOD, p)
	# 相位按「会变的速度」累加：喘得快一阵、憋得慢一阵，节奏不落在节拍器上
	var rate := 1.0 + 0.32 * sin(TAU * _breath_t / BREATH_RATE_PERIOD)
	_breath_phase += delta * rate * _breath_speed
	_filter.modulate.a = _breath_alpha(_breath_phase, _breath_t, _breath_speed)
	# 判死震屏优先（它要大得多）；其余时刻这层极微抖与白雾共用刚算好的同一相位
	if not _shake_on:
		_update_breath_shake()


## t=0 时三项都是 0 → 正好等于 1.0，从原来那层静止白雾平滑接上去（不跳变）。
## 先向下（透出画面）、再向上（憋住变白）：像一口气泄掉、又提不上来。
## 深浅由慢包络 breath_env 决定：平方一下让「喘起来」更集中在包络的峰上，
## 于是大部分时间是闷闷的浅呼吸，偶尔才重重来一下。
## 第三轮越喘越快时同步收窄幅度：浅快呼吸才像濒死，不然会变成刺眼的频闪。
func _breath_alpha(ph: float, t: float, speed: float = 1.0) -> float:
	var breath_env := 0.5 + 0.5 * sin(TAU * t / BREATH_SWAY_PERIOD - PI * 0.5)
	var depth := BREATH_AMP_MIN + (BREATH_AMP_MAX - BREATH_AMP_MIN) * breath_env * breath_env
	var max_speed := BREATH_PERIOD / BREATH_R3_END_PERIOD
	var fast := clampf((speed - 1.0) / (max_speed - 1.0), 0.0, 1.0)
	depth *= lerpf(1.0, BREATH_R3_DEPTH_END, fast)
	var a := 1.0 \
			- depth * sin(TAU * ph / BREATH_PERIOD) \
			+ BREATH_PULSE_AMP * sin(TAU * t / BREATH_PULSE_PERIOD)
	return clampf(a, BREATH_MIN, BREATH_MAX)


func _breath_start() -> void:
	if _filter == null:
		return
	_breath_t = 0.0
	_breath_phase = 0.0
	_filter.modulate.a = 1.0
	_breath_on = true


## 收住呼吸。只在关卡交出去（_finale → finish）时调；第三轮进行中、
## 失败重来都不许停，白雾得一路喘到黑转场。当前白度留给后续 tween。
## 顺手把根节点变换复位（判死震屏没在跑的话），别把微抖带进黑转场。
func _breath_stop(reset: bool = false) -> void:
	_breath_on = false
	if reset and _filter != null:
		_filter.modulate.a = 1.0
	if not _shake_on and is_inside_tree():
		var root := _shake_root()
		if root != null:
			root.position = Vector2.ZERO
			root.scale = Vector2.ONE


## 与呼吸同拍的极微抖：主位移就是 _breath_alpha 里那个 sin(相位)，
## 再叠一点二次谐波免得看起来像匀速直线推拉。判死震屏期间本函数不会被调。
func _update_breath_shake() -> void:
	var root := _shake_root()
	if root == null:
		return
	var ph := TAU * _breath_phase / BREATH_PERIOD
	var wave := sin(ph) * 0.72 + sin(ph * 2.0 + 0.8) * 0.28
	var s := BREATH_SHAKE_COVER
	var off := Vector2(wave, sin(ph + 0.7) * BREATH_SHAKE_Y) * BREATH_SHAKE_PX
	# 和判死震屏同一套「夹在放大余量里」的做法：怎么调幅度都不会露出黑边
	var mx := maxf(640.0 * (s - 1.0) - 0.05, 0.0)
	var my := maxf(360.0 * (s - 1.0) - 0.05, 0.0)
	off.x = clampf(off.x, -mx, mx)
	off.y = clampf(off.y, -my, my)
	root.scale = Vector2(s, s)
	root.position = Vector2(640.0, 360.0) * (1.0 - s) + off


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
	# 第三轮正式开场 = 呼吸加速的起点；只起一次，失败重来也不倒退
	#（人只会越来越垂危，不会重来一次就喘回慢速）。
	if r == 3 and not _breath_r3:
		_breath_r3 = true
		_breath_r3_t = 0.0
	# 上一轮的曲子已经在完成画面里 stop 干净（_after_round1/2），这里不用再收尾音 ——
	# 警报天然是这一阶段第一个响的声音（用户 2026-12-01 的音乐规则）。
	var t0 := Time.get_ticks_msec()
	# 回归用的一行日志：顺便记下这一轮用的是哪条警报循环
	var alarm_tag := "急促版" if (r >= 3 and _alarm_urgent != null) else "原版"
	print("[ng03-st] round %d: 警报起 (t=0.00s, %s)" % [r, alarm_tag])
	_alarm_on(r)
	await _wait(ALARM_LEAD if r <= 1 else ALARM_LEAD_LATER)
	if not is_inside_tree():
		return
	# 呼吸开着时 modulate.a 由 _process 独占：第三轮（含失败重来）不再用 tween
	# 把白雾按回 1.0，起伏要一路持续到 R3.4 黑转场。前两轮呼吸没开，照旧淡入。
	if _filter != null and not _breath_on:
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
	# 没做完（失败回环）→ 警报在重拍那一记上立即停；做完的路径里警报
	# 已经在 _on_rescue_cleared 渐弱后真停，这里对它是不动声色的空操作
	if not _cleared_early:
		_alarm_off()
	var ok: bool = _rescue != null and bool(_rescue.call("is_cleared"))
	# 重拍（音乐最响那一记）已经落地而本轮没做完 = 败局已定：
	# **当场冻结操作**。后面还要把这首曲子的尾巴听完（5~6 秒）才黑屏重来，
	# 这几秒里屏幕照旧停在那里，但绝不能再让玩家点/拖 —— 这时候做的动作
	# 一律不会被算（ok 已经取过了），只会让玩家以为「还来得及」。
	if not ok:
		if _rescue != null:
			_rescue.call("lock_input")
		await _fail_and_restart(r)
		return
	match r:
		2:
			await _after_round2()
		3:
			await _finale()
		_:
			await _after_round1()


## 本轮件数做完：立刻放行等待（前两轮）并让警报短渐弱后**真停**。
## 旧实现只把电平往下压、从不 stop：前两轮压到 -60 后警报还在无声循环；
## 第三轮更是按「离重拍的剩余时长」慢慢衰减（EASE_IN 前半段几乎不降），
## 做完交互后警报还能嗡好几秒 —— 用户 2026-12-01 点名的残留，按音乐的
## 逻辑改：渐弱到 -60 就 stop，阶段之间一条警报都不留。
func _on_rescue_cleared() -> void:
	if _round <= 2:
		_cleared_early = true
		print("[ng03-st] round %d: 玩家做完，提前进完成画面 (music %.3fs)"
				% [_round, AudioDirector.music_position()])
	_alarm_fade_out(EARLY_CLEAR_FADE)


## 警报渐弱到 -60 后**真 stop**：与音乐的 AudioDirector.stop_music() 同一逻辑。
## 只压电平不停的话，播放器还在无声循环，「阶段之间不响警报」就不成立；
## 下一次 _alarm_on(r) 会把电平抬回 -10，所以停完不必复位音量。
func _alarm_fade_out(sec: float) -> void:
	if _alarm == null or not _alarm.playing:
		return
	var ch := _alarm
	var tw := create_tween()
	tw.tween_property(ch, "volume_db", -60.0, maxf(sec, 0.01))
	tw.tween_callback(func() -> void:
		if ch != null and ch.volume_db <= -55.0:
			ch.stop())


## 两条警报流都按整段循环播（脚本只补 LOOP_DISABLED 的流，不覆盖已有设置）。
## 循环点由素材自己保证在噪声底上；急促版首尾还做了 2ms 淡入淡出。
func _ensure_alarm_loop(s: AudioStream) -> void:
	var w := s as AudioStreamWAV
	if w == null or w.loop_mode != AudioStreamWAV.LOOP_DISABLED:
		return
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	w.loop_end = int(w.mix_rate * w.get_length())


## 每轮开场起警报。第 1/2 轮用原版 `警报.wav`，第 3 轮换急促版循环：
## 只换 stream，不碰 ALARM_LEAD / 音乐 / ROUND_END 任何时序。
## 换流必须先 stop —— 正在播的 AudioStreamPlayer 直接换 stream 会丢播放位置，
## 而且新流的循环标记要在起播前补好，否则第 3 轮警报只会响一遍。
func _alarm_on(r: int) -> void:
	if _alarm == null:
		return
	var target: AudioStream = _alarm_urgent if (r >= 3 and _alarm_urgent != null) else _alarm_base
	if target == null:
		target = _alarm.stream
	if target != null and _alarm.stream != target:
		_alarm.stop()
		_alarm.stream = target
		_ensure_alarm_loop(target)
		_alarm.volume_db = -10.0
		_alarm.play()
		return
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
	# 完成交互 → 音乐收停：阶段之间一点音乐不留（用户 2026-12-01）。
	# 下一阶段自己会 静默 → 警报 → 起下一首。
	AudioDirector.stop_music(MUSIC_CLEAR_FADE)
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
	# 同第一轮：完成交互 → 音乐收停，「妈妈在」这段完全静音。
	AudioDirector.stop_music(MUSIC_CLEAR_FADE)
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
	# 白雾从这一拍开始呼吸，此后不停：穿过「妈妈在」、整个第三轮，直到黑转场
	_breath_start()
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


## R3.4：五件做完的 15 张台词弹窗留在屏上 → 等重拍那一记 → 20 张乱序砸满全屏
## → 静住 0.45s → 黑屏进结局（用户 2026-12-01 定的新收尾）。
## 台词卡是台词性弹窗：不吃鼠标、不改流程，压在谁身上都不影响点得到。
func _finale() -> void:
	# 最后一张的收势走完再起下一拍（五件做完到这里通常还有几秒等重拍）
	await _wait(0.6)
	if not is_inside_tree():
		return
	# 兜底：正常路径 _run_round 已经等到 ROUND_END，这里基本立即放行
	await _wait_music(_round_len())
	if not is_inside_tree():
		return
	var flood_sec := 0.0
	if _rescue != null:
		flood_sec = float(_rescue.call("flood_shouts"))
	# 音乐跟着洪水一起沉：20 张落满 + 静住结束那一帧正好到 -60，接黑屏不出断层
	var fade_sec := maxf(flood_sec, FINALE_SEC)
	_alarm_fade_out(fade_sec)
	AudioDirector.set_music_volume(-60.0, fade_sec)
	await _wait(flood_sec)
	if not is_inside_tree():
		return
	# 不淡掉弹窗、也不推白：35 张还铺在屏幕上，直接交给 LevelDirector 的黑转场
	if _rescue != null:
		_rescue.call("finish")
	# 关卡交出去了，黑转场盖住前收住呼吸（此后不再写 modulate.a）
	_breath_stop()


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


## 台词按框宽自动折行；长句逐级降字号，始终压在两行内、不越出气泡。
## 按**真实折行结果**判（get_multiline_string_size），不再用「总宽 / 行数」估算：
## 中文有避头尾规则，估算出来的两行常常实排成三行，第三行就顶到框外了。
func _fit_bubble_text(label: Label) -> void:
	var font := label.get_theme_font("font")
	if font == null:
		return
	var max_w := maxf(label.offset_right - label.offset_left - 12.0, 1.0)
	## 高度直接用 Label 的可视高度：Label 是垂直居中，两行 44px 实排 117px
	## 正好装在 120px 里；再往下扣就会把本来漂亮的 7+7 折行硬压成 8+6、右端贴边。
	var max_h := maxf(label.offset_bottom - label.offset_top, 1.0)
	var spacing := float(label.get_theme_constant("line_spacing"))
	label.add_theme_font_size_override("font_size", BUBBLE_FONT_PX)
	var size := BUBBLE_FONT_PX
	while size > BUBBLE_FONT_MIN:
		var extent := font.get_multiline_string_size(
				label.text, HORIZONTAL_ALIGNMENT_CENTER, max_w, size)
		var line_h := maxf(font.get_height(size), 1.0)
		var lines := maxi(1, int(round(extent.y / line_h)))
		var total_h := extent.y + float(lines - 1) * spacing
		if extent.x <= max_w + 0.5 and lines <= BUBBLE_MAX_LINES and total_h <= max_h:
			break
		size -= 1
	label.add_theme_font_size_override("font_size", size)


## 失败：视线先一点点糊上去（正好在尾音放完时糊满）→ 黑屏 → 回到本轮开头（同一背景）
## → 完全重来（含 3 秒静止）。判死到黑屏这几秒画面始终留在屏幕上，但不许再操作。
func _fail_and_restart(r: int) -> void:
	## 判死同帧四件套 —— 重拍那一记落地、_run_round 里 lock_input() 的**同一帧**：
	##   ① 操作冻结（上一行已做完） ② 视线立刻开始糊 ③ 画面开始震
	##   ④ 心跳声响起来。谁都不许慢半拍，也不许屏幕原样钉着干等。
	# 先给一记看得见的底糊：tween 从 0 起步时头半秒会像「没反应」，
	# 这里在最高音那一帧就把模糊层点亮到 0.10，后面再一路糊上去。
	if _blur_layer != null and _blur_mat != null:
		_set_blur(0.10)
		_blur_layer.visible = true
	# 糊的时长按「离素材尾还剩多久」算，与 _wait_music_tail 同一条公式：
	# 尾音收干净的同一刻刚好糊满，接黑屏时看不出断点。
	var remain := maxf(AudioDirector.music_length() - RETRY_TAIL_FADE
			- AudioDirector.music_position(), 0.8)
	# 与糊同一拍起：这一记砸下来 = 人没救回来 → 画面先被砸得猛晃一下，
	# 再转成越来越弱的抽搐，跟着糊上去一起消失。
	var tail := clampf(remain, 1.0, 6.0)
	_shake_start(tail)
	# front_load：EASE_OUT，前段糊得快，最高音刚过就已经看得出视线在散
	_blur_to(FAIL_BLUR, tail, true)
	# 心跳从这一记起，5.8 秒里越跳越慢、越跳越轻，到黑屏前自己没掉。
	# 音乐同时渐弱让位（不切断，符合「允许渐弱尾巴」的规则）：最高音落下后
	# 人已经没救回来，声场让给心跳，音乐退到远处 —— 尾音放完会自然送到 -60。
	AudioDirector.set_music_volume(FAIL_MUSIC_DB, FAIL_MUSIC_FADE)
	AudioDirector.play_sfx(&"ng_heartbeat")
	await _wait_music_tail()
	if not is_inside_tree():
		return
	print("[ng03-st] round %d: 曲尾收干净，进重置" % r)
	AudioDirector.set_music_volume(-60.0, 0.05)
	# 黑幕压上的同一帧收掉心跳：它跟着画面一起被黑屏吃掉，
	# 曲尾偏短时也不许漏进重来那一轮
	AudioDirector.stop_sfx(&"ng_heartbeat")
	if _veil != null:
		var tw := create_tween()
		tw.tween_property(_veil, "modulate:a", 1.0, BLACK_IN) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	await _wait(BLACK_IN + BLACK_HOLD)
	if not is_inside_tree():
		return
	# 呼吸不停：黑屏底下照样起伏，重来那一轮仍带着这层弥留白雾。
	# 只有呼吸没开（前两轮）时才把白度清掉，交给下一轮 tween 淡入。
	if _filter != null and not _breath_on:
		_filter.modulate.a = 0.0
	# 趁黑屏正压着把糊和抖动都撤掉：重来那一轮的画面必须是清白的
	_clear_blur_now()
	_shake_stop()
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
## front_load = true 时用 EASE_OUT 把变化堆在前段 —— 判死那一刻要「立刻看得出在糊」，
## 而不是线性地等好几秒才显形；其余短模糊（0.45/0.7s）照旧走线性。
func _blur_to(v: float, dur: float, front_load: bool = false) -> void:
	if _blur_layer == null or _blur_mat == null:
		return
	if v > 0.001:
		_blur_layer.visible = true
	var tw := create_tween()
	var meth := tw.tween_method(_set_blur, _get_blur(), v, dur)
	if front_load:
		meth.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	if v <= 0.001:
		tw.finished.connect(func() -> void: _blur_layer.visible = false)


func _get_blur() -> float:
	return float(_blur_mat.get_shader_parameter(&"strength"))


## 立刻撤掉模糊并藏层（只在黑屏底下用，看不见切换）
func _clear_blur_now() -> void:
	if _blur_layer == null or _blur_mat == null:
		return
	_set_blur(0.0)
	_blur_layer.visible = false


func _set_blur(v: float) -> void:
	_blur_mat.set_shader_parameter(&"strength", v)


# ---------------------------------------------------------------- 判死震屏

## 抖的是**整幅画面**：Stage 只是关卡的子节点，往上拿根节点（底图 / 弹窗 / 台词框全在里面）。
## Blur / Veil 这些 CanvasLayer 不受 Node2D 变换影响，黑场本身不会被抖出边。
func _shake_root() -> Node2D:
	return get_parent() as Node2D


## 判死那一刻由 _fail_and_restart 调：sec = 这条尾巴还要放多久（跟糊满同一刻收）。
func _shake_start(sec: float) -> void:
	if _shake_root() == null:
		return
	_shake_on = true
	_shake_t = 0.0
	_shake_phase = 0.0
	_shake_len = maxf(sec, 1.2)
	_update_shake(0.0)


## 停：放大与平移一次复位。只在黑屏底下调（看不见切换）。
func _shake_stop() -> void:
	_shake_on = false
	var root := _shake_root()
	if root != null:
		root.position = Vector2.ZERO
		root.scale = Vector2.ONE


func _update_shake(delta: float) -> void:
	var root := _shake_root()
	if root == null:
		_shake_on = false
		return
	_shake_t += delta
	# ① 镜头像被撞了一下：短促 EASE_OUT 顶到 SHAKE_COVER，之后保持
	var ck := clampf(_shake_t / SHAKE_COVER_IN, 0.0, 1.0)
	var s := 1.0 + (SHAKE_COVER - 1.0) * (1.0 - pow(1.0 - ck, 3.0))
	# ② 重击：0 → 峰值（SHAKE_PUNCH_IN 处）→ 指数衰减，峰值恰好落在放大到位之后
	var punch := 0.0
	if _shake_t < 6.0:
		var x := _shake_t / SHAKE_PUNCH_IN
		punch = SHAKE_PUNCH_PX * x * exp(1.0 - x)
	# ③ 抽搐：随尾音一路变弱；黑屏压上来时退干净（黑底下面不该还在动）
	var k := clampf(_shake_t / _shake_len, 0.0, 1.0)
	var tremble := lerpf(SHAKE_TREMBLE_PX, SHAKE_TREMBLE_TAIL_PX, k) \
			* (1.0 - clampf(_veil_alpha() / SHAKE_DYING_VEIL, 0.0, 1.0))
	var amp := punch + tremble
	# ④ 频率自己漂（不是匀速节拍器）；相位连续累加，变频时不会跳（跳 = 画面瞬移）
	var f := SHAKE_FREQ_BASE + SHAKE_FREQ_SWAY \
			* sin(TAU * _shake_t / SHAKE_FREQ_SWAY_T)
	_shake_phase += TAU * f * delta
	var off := _shake_offset(_shake_phase) * amp
	# ⑤ 夹在「放大撑出来的余量」里：以后怎么调振幅都不会露出底图外的黑边
	#    幅度收到 1/3 后余量也只剩 1/3，缓冲从 1.0px 收到 0.4px，免得把波峰削平
	var mx := maxf(640.0 * (s - 1.0) - 0.4, 0.0)
	var my := maxf(360.0 * (s - 1.0) - 0.4, 0.0)
	off.x = clampf(off.x, -mx, mx)
	off.y = clampf(off.y, -my, my)
	# 以屏幕中心为缩放中心：position = c*(1-s) + 抖动量
	root.scale = Vector2(s, s)
	root.position = Vector2(640.0, 360.0) * (1.0 - s) + off


## 两条不同频率的正弦叠起来，轨迹才像「乱抖」；单一正弦会看出左右摆。
func _shake_offset(ph: float) -> Vector2:
	return Vector2(
			sin(ph) * 0.62 + sin(ph * 2.31 + 1.7) * 0.38,
			cos(ph * 1.07 + 0.4) * 0.58 + sin(ph * 3.13 + 2.2) * 0.30)


func _veil_alpha() -> float:
	return _veil.modulate.a if _veil != null else 0.0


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
