class_name NgOfficeTalkStage
extends CutsceneEntry
## 二周目 R2.8 续 · 医生办公室（策划表第 83–98 行，接在「护士：探视时间到了」之后）。
##
## 这一镜只有**一页两格**：
##   左格 = 检查报告特写（IMG_2972，手指压着那叠纸）
##   右格 = 医生和爸爸隔着办公桌（IMG_2977）
## 两格同时在场；台词压在右格里，医生用 IMG_2714 大胶囊、爸爸用「新对话框（无勾）」。
##
## 版式不是估的：用户给的分镜稿（1914×1101）逐像素量出来的。稿子四周那圈白纸边
## 是截图带进来的，**不要** —— 可用的画面就是黑框本身 (27,28)-(1891,1076)，
## 1864×1048、比例 1.7786，几乎正好 16:9，所以整块铺满 1280×720
## （横纵各自缩放：SX=1280/1864、SY=720/1048）。
## 黑框因此压到屏幕四边：左 18.5 / 上 20.6 / 右 15.8 / 下 24.7，
## 左格洞口 (18.5,20.6) 443.6×674.7、右格洞口 (484.1,20.6) 780.0×674.7。
## 两张素材都是用 1.458 倍、各自偏移摆进格子的（不是按格居中 cover），
## 所以这里写死位置+缩放，别改成「按格居中 cover」—— 那样报告和手会整个偏。
##
## 时间轴（全部由点击推进，不是定时器）：
##   83 您先坐 → 84 检查报告 → 85/86 爸爸 → 87/88 医生说 ANE
##   ★ 黑屏一闪 → 失焦 + 画面颤抖（策划表 89 行条件：表达他的震惊）
##   89 还能治吗 → 90–94 医生的长段解释
##   ★ 特效结束（95 行条件）
##   95–98 收尾 → 黑场，交给 LevelDirector 切下一关
##
## 台词仍然只存 key（key = 英文原句，中文在 resources/localization/strings.json）。

# ---------------------------------------------------------------- 台词 key
const L_SEAT := "Please, have a seat."
const L_RESULT := "The test results are back, and I thought I should talk to you about them privately."
const L_DOTS := "..."
const L_BAD := "It's... not good, is it?"
const L_SERIOUS := "All I can say is... it's more serious than we expected."
const L_ANE := "Tangtang has been diagnosed with acute necrotizing encephalopathy—ANE. It comes on very quickly, mainly affects the brain, and can cause severe brain swelling and damage."
const L_TREAT := "So... can it be treated?"
const L_CURE := "As for a cure... there isn't one right now that can reliably reverse brain damage that's already happened."
const L_CARE := "But we'll keep working to control the pressure in her brain, support her breathing and circulation, and watch closely for any changes in how she responds."
const L_FIGHT := "She's still fighting, and we'll do everything we can to treat her."
const L_DANGER := "Still... she isn't out of danger yet. We'll let you know right away if anything changes."
const L_HARD := "...I know this is hard to hear. Take a seat for a moment. If anything isn't clear, I'll go over it again."
const L_UNDERSTAND := "I understand..."
const L_BILL := "Your hospital bill may change as treatment continues. Please check with the nurses' station."
const L_THANKS := "Okay... thank you, Doctor."

# ---------------------------------------------------------------- 版式
#
# 稿面里要用的那块 = 黑框本体，不是整张 1914×1101 的纸（那圈白边是截图带的）。
## 稿面黑框 (27,28)-(1891,1076) → 1280×720，横纵各缩放一次
const FRAME_RECT := Rect2(27.0, 28.0, 1864.0, 1048.0)
const SX := 1280.0 / FRAME_RECT.size.x
const SY := 720.0 / FRAME_RECT.size.y
## 黑框外沿贴满整屏
const FRAME := Rect2(0.0, 0.0, 1280.0, 720.0)
## 两个洞口 —— 素材溢出的部分由 Frame 盖住，不需要在贴图上抠
const CELL_LEFT := Rect2(18.54, 20.61, 443.61, 674.66)
const CELL_RIGHT := Rect2(484.13, 20.61, 780.03, 674.66)
## 两张素材共同的缩放（稿面 1.458 × 页面缩放），以及各自相对洞口的偏移
## （偏移也是稿面像素：左格往左 28 / 往下 48，右格往左 37 / 往上 30 ——
##  右格那一份算下来正好落在 y=0，说明这个裁切就是作者的本意）
const ART_SCALE := Vector2(1.458 * SX, 1.458 * SY)
const ART_LEFT_OFFSET := Vector2(-28.0 * SX, 48.0 * SY)
const ART_RIGHT_OFFSET := Vector2(-37.0 * SX, -30.0 * SY)
## 黑框四个边的粗细（稿面像素 → 屏幕像素）：左 27 / 上 30 / 右 23 / 下 36
const INK := Color(0.025, 0.025, 0.025, 1.0)
## 黑框外沿本来就贴屏幕边，抖动时整页会平移几个像素，边缘就会露出底下的白纸 ——
## 所以四条边向外多画 12px（屏幕外，看不见），抖动再大也不会漏白。
const FRAME_BLEED := 12.0

## 台词气泡：两种皮肤轮换 —— 医生说用 IMG_2714 大胶囊，爸爸说用「新对话框（无勾）」。
## 两张素材都是 _solid 派生（填充提满 alpha）：原稿内部半透明，压在这张白页上
## 会把报告/桌沿的墨线透出来，字就糊了。
## 医生那句最长，胶囊压右格下半（办公桌那片灰底），比例 707:235 = 3.01 不拉扁；
## 爸爸的两句短，方框靠右下、贴着桌面，别去盖他手里那份报告。
const TEX_DOC := preload("res://assets/art/n_office_stage2/交互三/IMG_2714_solid.PNG")
const TEX_DAD := preload("res://assets/art/n_office_stage2/交互五/新对话框（无勾）_solid.PNG")
## 左格的手从 IMG_2972 里拆成独立图层：底图补掉手的位置，手层只留灰描边。
## 这样「明白了」那拍可以让手轻微上下颤，纸面不跟着动。
const TEX_LEFT_BASE := preload("res://assets/art/ng_office_talk/IMG_2972_base.png")
const TEX_LEFT_HAND := preload("res://assets/art/ng_office_talk/IMG_2972_hand.png")
const BOX_DOC := Rect2(526.0, 452.0, 690.0, 229.0)
const BOX_DAD := Rect2(880.0, 440.0, 372.0, 211.0)
const PAD_DOC := Vector2(46.0, 26.0)
const PAD_DAD := Vector2(44.0, 28.0)
const FONT_DOC := 24
const FONT_DAD := 22

# ---------------------------------------------------------------- 震感
#
# 震动不是每帧随机（那是「高频抖动」，像信号不好）。这里用一条连续的相位去推
# 两条正弦，频率按「慢 → 稍快 → 慢」走一条钟形曲线；越快的时段失焦越重，
# 于是观感是「嗡——越来越抖、画面越来越糊，然后又慢慢缓下来」。
## 2026-12-01 用户反馈「抖得太严重」：5 → 3px（气泡跟着从 1.75 → 1.05px）。
## 画格位移峰值不再大到抢读台词；黑框外扩 12px 仍绰绰有余，不会露白。
const SHAKE_PX := 3.0
## 最慢 / 最快的抖频（Hz）。
## 2026-12-01 用户再反馈「震得太快」：整体 ×2/3（原 1.7 / 5.6）。
## 频率包络的秒数（RAMP_IN/HOLD_FAST/RAMP_OUT）不动 —— 只是单位时间内摆的次数少了。
const FREQ_SLOW := 1.7 * (2.0 / 3.0)
const FREQ_FAST := 5.6 * (2.0 / 3.0)
## 频率包络：0→2.4s 由慢加速，2.4→5.0s 保持较快，5.0→8.4s 再回到慢
const RAMP_IN := 2.4
const HOLD_FAST := 2.6
const RAMP_OUT := 3.4
## 失焦跟着抖频走：慢的时候只是轻微发虚，最快时糊到几乎看不清。
## 2026-12-01 用户要「更模糊一点」：0.45/1.45 → 0.75/2.1（shader 上限 5.0）。
## 画面更糊但气泡文字在滤镜之上，仍然清楚。
const BLUR_SLOW := 0.75
const BLUR_FAST := 2.1
## 起振 / 收振的缓动时长（收尾那 1.3s 是对焦回来的时间）
const SHAKE_EASE := 0.30
const CALM_FADE := 1.30
## 气泡跟着抖的比例：画格抖 3px 时气泡只抖 1.05px —— 字要「在震」但不能晃到读不动。
## 文字在滤镜之上（CanvasLayer 12 > filter 10），所以失焦只糊画面、不糊字。
const BUBBLE_SHAKE_K := 0.35
## 左格那只拿账单的手：只在抖动的两句里跟着轻轻上下抖，幅度比字还小。
const HAND_TREMOR_AMP := 1.2
const HAND_TREMOR_FREQ := 9.0
## 同一拍气泡自己也轻轻颤（连框带字一起动，字相对框的抖动另算）。
const BUBBLE_TREMOR_AMP := 1.0
const BUBBLE_TREMOR_FREQ := 10.0
## 抖动强度档位（2026-12-01 定稿）：
## 「明白了……」是情绪最绷的一刻，用满强度；收尾「好的……谢谢你大夫。」时
## 人已经缓过来一点，幅度与频率都比前一句小一号 —— 更缓、更轻，表示平复。
const TREMOR_STD_AMP_K := 1.0
const TREMOR_STD_FREQ_K := 1.0
const TREMOR_CALM_AMP_K := 0.6
const TREMOR_CALM_FREQ_K := 0.75

@onready var _page: Node2D = $"Page"
@onready var _art_left: Sprite2D = $"Page/ArtLeft"
@onready var _art_right: Sprite2D = $"Page/ArtRight"
@onready var _bubble: Ng2Bubble = $"Overlay/Bubble"
@onready var _black: ColorRect = $"BlackoutLayer/Black"

## 颤抖的当前幅度（0..1）、目标幅度、相位与「起震后过了多久」
var _shake_cur: float = 0.0
var _shake_goal: float = 0.0
var _phase: float = 0.0
var _shake_t: float = 0.0

var _hand: Sprite2D = null
var _hand_base := Vector2.ZERO
var _hand_tremor := false
var _hand_t: float = 0.0
var _bubble_tremor := false
var _bubble_t: float = 0.0
## 当前档位算出来的实际幅度 / 频率（由 set_tremor_gain 从上面那组常量折算）
var _hand_amp := HAND_TREMOR_AMP
var _hand_freq := HAND_TREMOR_FREQ
var _bub_amp := BUBBLE_TREMOR_AMP
var _bub_freq := BUBBLE_TREMOR_FREQ


func _on_ready() -> void:
	_build_page()
	# 气泡先摆好医生那一版：整段第一句就是他说的
	_style_doc()
	_bubble.clear_now()
	_black.color.a = 0.0
	_page.position = Vector2.ZERO


## 一页两格全部由上面的常量摆出来（场景里只有贴图，没有坐标）。
## 两个格子里的素材都比洞口大 —— 超出的部分压在黑框下面，不需要在贴图上抠。
func _build_page() -> void:
	_art_left.texture = TEX_LEFT_BASE
	if _hand == null:
		_hand = Sprite2D.new()
		_hand.name = "Hand"
		_hand.centered = false
		_hand.z_index = 1
		_hand.texture = TEX_LEFT_HAND
		_page.add_child(_hand)
	for pair in [[_art_left, CELL_LEFT, ART_LEFT_OFFSET],
			[_art_right, CELL_RIGHT, ART_RIGHT_OFFSET]]:
		var sp := pair[0] as Sprite2D
		sp.scale = ART_SCALE
		sp.position = (pair[1] as Rect2).position + (pair[2] as Vector2)
	_hand.scale = _art_left.scale
	_hand_base = _art_left.position
	_hand.position = _hand_base
	# 黑框 = 上 / 下 / 左 / 分格缝 / 右 五条，拼成一个「日」字底的黑框。
	# 相接处各多盖 0.6px：分数坐标下相邻两个矩形会留出发丝一样的白缝。
	var frame := Node2D.new()
	frame.name = "Frame"
	frame.z_index = 50
	_page.add_child(frame)
	var outer := Rect2(FRAME.position - Vector2(FRAME_BLEED, FRAME_BLEED),
			FRAME.size + Vector2(FRAME_BLEED, FRAME_BLEED) * 2.0)
	var top := outer.position.y
	var bottom := outer.end.y
	var left := outer.position.x
	var right := outer.end.x
	var open_top := CELL_LEFT.position.y
	var open_bottom := CELL_LEFT.end.y
	var bands := [
		Rect2(left, top, right - left, open_top - top + 0.6),
		Rect2(left, open_bottom - 0.6, right - left, bottom - open_bottom + 0.6),
		Rect2(left, open_top, CELL_LEFT.position.x - left + 0.6, open_bottom - open_top),
		Rect2(CELL_LEFT.end.x - 0.6, open_top,
				CELL_RIGHT.position.x - CELL_LEFT.end.x + 1.2, open_bottom - open_top),
		Rect2(CELL_RIGHT.end.x - 0.6, open_top,
				right - CELL_RIGHT.end.x + 0.6, open_bottom - open_top),
	]
	for r in bands:
		var rect := ColorRect.new()
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rect.color = INK
		rect.position = (r as Rect2).position
		rect.size = (r as Rect2).size
		frame.add_child(rect)


func _process(delta: float) -> void:
	_shake_cur = move_toward(_shake_cur, _shake_goal, delta / SHAKE_EASE)
	if _hand_tremor:
		_hand_t += delta
		pose_hand_tremor(_hand_t)
	# 气泡偏移 = 震惊段的大幅随抖 + 「明白了」那拍的轻微自颤，两者可叠加
	var bubble_off := Vector2.ZERO
	if _bubble_tremor:
		_bubble_t += delta
		bubble_off = _bubble_tremor_offset(_bubble_t)
	if _shake_cur <= 0.001:
		if _page.position != Vector2.ZERO:
			_page.position = Vector2.ZERO
		_bubble.position = bubble_off
		return
	_shake_t += delta
	var f := shake_freq(_shake_t)
	# 相位连续累加：频率变化时不会跳相位（跳相位 = 画面瞬移）
	_phase += TAU * f * delta
	_page.position = shake_offset(_phase) * SHAKE_PX * _shake_cur
	# 对话框跟着抖一点点（相位错开，免得跟画格像焊在一起）
	bubble_off += shake_offset(_phase * 0.87 + 0.6) \
			* (SHAKE_PX * BUBBLE_SHAKE_K) * _shake_cur
	_bubble.position = bubble_off
	# 「越快越糊」：只在起震期间接管失焦，_calm() 之后交给收尾补间
	if _shake_goal > 0.5:
		var k := clampf((f - FREQ_SLOW) / (FREQ_FAST - FREQ_SLOW), 0.0, 1.0)
		LevelDirector.set_filter_value(&"blur",
				lerpf(BLUR_SLOW, BLUR_FAST, k) * _shake_cur)


## 只让左格那只手轻轻上下颤（纸面与报告不动）。探针也走这两个接口摆静态中间帧。
func set_hand_tremor(on: bool) -> void:
	_hand_tremor = on
	_hand_t = 0.0
	if _hand != null:
		_hand.position = _hand_base


func pose_hand_tremor(t: float) -> void:
	if _hand == null:
		return
	_hand.position = _hand_base + Vector2(0.0,
			sin(t * _hand_freq) * _hand_amp)


func pose_hand_tremor_peak() -> void:
	pose_hand_tremor(TAU / (4.0 * _hand_freq))


## 「明白了」那拍：气泡连框带字轻轻颤。震惊段的 BUBBLE_SHAKE_K 是另一套，
## 这里幅度只有 1px，只求「活着」的感觉，不影响读字。
func set_bubble_tremor(on: bool) -> void:
	_bubble_tremor = on
	_bubble_t = 0.0
	if not on:
		_bubble.position = Vector2.ZERO


func _bubble_tremor_offset(t: float) -> Vector2:
	return Vector2(
			sin(t * _bub_freq + 0.4) * _bub_amp,
			cos(t * _bub_freq * 0.83 + 1.1) * _bub_amp)


func pose_bubble_tremor(t: float) -> void:
	_bubble_t = t
	_bubble.position = _bubble_tremor_offset(t)


func pose_bubble_tremor_peak() -> void:
	pose_bubble_tremor(TAU / (4.0 * _bub_freq))


## 设一档抖动强度：amp_k 缩幅度、freq_k 缩频率（1.0/1.0 = 定稿强度）。
## 字、手、气泡三者一起缩，比例保持一致 —— 观感上是同一个「人」在颤。
func set_tremor_gain(amp_k: float, freq_k: float) -> void:
	_bubble.shake_amp_k = amp_k
	_bubble.shake_freq_k = freq_k
	_hand_amp = HAND_TREMOR_AMP * amp_k
	_hand_freq = HAND_TREMOR_FREQ * freq_k
	_bub_amp = BUBBLE_TREMOR_AMP * amp_k
	_bub_freq = BUBBLE_TREMOR_FREQ * freq_k
	print("[office] tremor gain amp=", amp_k, " freq=", freq_k,
			" -> hand ", _hand_amp, "@", _hand_freq, " bubble ", _bub_amp, "@", _bub_freq)


## 「明白了」与收尾「好的……谢谢你大夫」共用：逐字抖 + 手轻颤 + 气泡自颤。
## 强度按档位给：前一句满强度，收尾那句更缓更轻（情绪平复）。
func _begin_tremor_beat(amp_k: float = TREMOR_STD_AMP_K,
		freq_k: float = TREMOR_STD_FREQ_K) -> void:
	set_tremor_gain(amp_k, freq_k)
	_bubble.char_shake = true
	set_hand_tremor(true)
	set_bubble_tremor(true)


func _end_tremor_beat() -> void:
	set_bubble_tremor(false)
	set_hand_tremor(false)
	_bubble.char_shake = false
	# 档位复原成定稿强度：下一拍若没显式给档，不会继承上一句的「平复档」
	set_tremor_gain(TREMOR_STD_AMP_K, TREMOR_STD_FREQ_K)


## 抖频包络：慢 → 稍快 → 慢。两段 smoothstep 拼起来，两端都不生硬。
func shake_freq(t: float) -> float:
	if t < RAMP_IN:
		var k := t / RAMP_IN
		return lerpf(FREQ_SLOW, FREQ_FAST, k * k * (3.0 - 2.0 * k))
	var t2 := t - RAMP_IN
	if t2 < HOLD_FAST:
		return FREQ_FAST
	var k2 := clampf((t2 - HOLD_FAST) / RAMP_OUT, 0.0, 1.0)
	return lerpf(FREQ_FAST, FREQ_SLOW, k2 * k2 * (3.0 - 2.0 * k2))


## 相位 → 位移（-1..1 量级）。两条不同频率的正弦叠起来，轨迹才是乱走的，
## 单一正弦会看出「左右摆」。
func shake_offset(phase: float) -> Vector2:
	return Vector2(
			sin(phase) * 0.62 + sin(phase * 2.31 + 1.7) * 0.38,
			cos(phase * 1.07 + 0.4) * 0.58 + sin(phase * 3.13 + 2.2) * 0.30)


func _begin() -> void:
	LevelDirector.set_level_presenter(_bubble)

	await _wait(0.35)
	# 医生：您先坐 / 检查报告出来了
	# 段间 delay 全部 0（2026-12-01 用户反馈：点击换句不许有吞点击的死区；
	# delay_before 期间 DialogueGate 会把点击整个丢掉，玩起来「顿顿的」）。
	# 唯一保留的 1.0 是「明白了」那句：失焦刚起、字要在糊屏里逐字抖出来。
	await _say_doc([[L_SEAT, 0.0], [L_RESULT, 0.0]])
	# 爸爸：…… / 是不是……不太好
	await _say_dad([[L_DOTS, 0.0], [L_BAD, 0.0]])
	# 医生：比我们预想的更重 / ANE 是什么
	await _say_doc([[L_SERIOUS, 0.0], [L_ANE, 0.0]])

	# 策划表 89 行：爸爸问「还能治吗」之前 —— 黑屏一闪，然后失焦 + 颤抖
	await _shock()

	await _say_dad([[L_TREAT, 0.0]])
	await _say_doc([[L_CURE, 0.0], [L_CARE, 0.0],
			[L_FIGHT, 0.0], [L_DANGER, 0.0], [L_HARD, 0.0]])

	# 策划表 95 行：特效结束 —— 颤抖先停，焦距慢慢回来
	_calm()

	# 「明白了」与收尾「好的……谢谢你大夫」：逐字出现后一直轻微抖动、不归于平静；
	# 手轻颤、气泡自颤同拍开。两句都只在这两句期间开，段间不吞点击。
	# 收尾那句情绪已经平复一点 —— 幅度与频率都比前一句小一号。
	_begin_tremor_beat(TREMOR_STD_AMP_K, TREMOR_STD_FREQ_K)
	await _say_dad([[L_UNDERSTAND, 1.0]])
	_end_tremor_beat()
	await _say_doc([[L_DOTS, 0.0], [L_BILL, 0.0]])
	_begin_tremor_beat(TREMOR_CALM_AMP_K, TREMOR_CALM_FREQ_K)
	await _say_dad([[L_THANKS, 0.0]])
	_end_tremor_beat()

	await _wait(0.6)
	LevelDirector.set_level_presenter(null)
	finish()


# ---------------------------------------------------------------- 两种气泡

## 换皮肤前必须先把上一句清掉：Label 的「最小高度」是按**当前文字**在**新宽度**
## 下折行算出来的，控件高度会被它顶大 —— 拿医生那句长台词去换爸爸的小方框，
## 文字会被顶到框子底下（实测偏 49px）。清空后 _apply_box 量到的最小高度是 0，
## 尺寸才真的等于 inset，换完再 present 新句子。
func _style_doc() -> void:
	_bubble.clear_now()
	_bubble.set_style(TEX_DOC, false, false, PAD_DOC)
	_bubble.set_box(BOX_DOC)
	_bubble.set_font_size(FONT_DOC)


func _style_dad() -> void:
	_bubble.clear_now()
	_bubble.set_style(TEX_DAD, false, false, PAD_DAD)
	_bubble.set_box(BOX_DAD)
	_bubble.set_font_size(FONT_DAD)


func _say_doc(spec: Array) -> void:
	_style_doc()
	await LevelDirector.play_lines(_lines(spec))


func _say_dad(spec: Array) -> void:
	_style_dad()
	await LevelDirector.play_lines(_lines(spec))


# ---------------------------------------------------------------- 震惊特效

## 「黑屏特效 → 画面开始变得模糊 / 颤抖」。
##
## 黑屏这一下要短（0.06 进、0.10 停、0.30 退）：长了像转场，短了才像被什么
## 撞了一下。黑幕盖着的那 0.16 秒里气泡是看不见的，所以退黑之后才起失焦，
## 爸爸那句「还能治吗」正好在糊着的画面上浮出来。
func _shock() -> void:
	AudioDirector.play_sfx(&"impact", -19.0)
	var tw := create_tween()
	tw.tween_property(_black, "color:a", 1.0, 0.06).set_trans(Tween.TRANS_SINE)
	tw.tween_interval(0.10)
	tw.tween_property(_black, "color:a", 0.0, 0.30).set_trans(Tween.TRANS_SINE)
	await tw.finished
	# 黑幕退干净才开始抖、才起失焦：黑的那 0.16 秒里抖是看不见的
	_shake_t = 0.0
	_shake_goal = 1.0


## 特效结束：颤抖的频率已经自己回到「慢」，这里把幅度与失焦一起收干净。
## 收尾从**当前**失焦值补到 0，不从常数起步 —— 否则画面对不上，会闪一下。
func _calm() -> void:
	_shake_goal = 0.0
	var from := LevelDirector.filter_blur()
	var blur := create_tween()
	blur.tween_method(func(v: float) -> void: LevelDirector.set_filter_value(&"blur", v),
			from, 0.0, CALM_FADE) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


# ---------------------------------------------------------------- 工具

func _wait(sec: float) -> void:
	await get_tree().create_timer(sec, false).timeout


## [key, delay_before] → DialogueLine 数组。hold 不参与推进（点击驱动），
## 但 gate 会拿它当最短停留，给一个小值即可。
func _lines(spec: Array) -> Array:
	var out: Array = []
	for row in spec:
		var l := DialogueLine.new()
		l.text = String(row[0])
		l.delay_before = float(row[1])
		l.hold = 1.0
		l.big = false
		out.append(l)
	return out
