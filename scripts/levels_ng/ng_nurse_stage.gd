class_name NgNurseStage
extends CutsceneEntry
## 二周目 R2.8 续 · 护士站缴费（策划表第 99–106 行，接在办公室「好的……谢谢你大夫。」之后）。
##
## 四张参考图就是这一镜的四个状态，全部按 1280×720 原尺寸量出来的：
##   图1 护士站在窗口后（IMG_2980 整幅底图）
##   图2 桌面上多了一只钱包（IMG_2983，内容包围盒落在 (267,432)-(575,662)）
##   图3 钱包里抽出银行卡（IMG_2987，内容 (438,416)-(654,567)）
##   图4 回执纸从下往上顶到前景（IMG_2986，纸头 y=353，纸身一直延到画面外）
## 中间那个窗口：外框 (416,284)-(865,600)，玻璃洞 (456,327)-(822,539)，
## 就是玩家要把卡拖进去的目标。黑框沿用办公室那一套（同厚度、外扩 12px 出血）。
##
## 流程（2026-12-01 20:50 用户再次修正）：
##   爸爸七句全是「脑中所想」——整句一起浮现在屏幕随机位置、自己淡掉，
##   一个对话框都不用（「为什么」不再拆单字，字号 30；七句撒开且互不重叠）
##   → 钱包淡入（轻轻上下浮，示意可以点）→ 点一下，银行卡从钱包里抽出来
##   → 拖起卡才亮目标虚线圆 → 拖进玻璃洞自动吸附 → 卡与钱包一起淡掉
##   → 护士「交完了，给您回执。」（有勾气泡，勾朝护士）
##   → 回执纸升起 → 停一拍 → 黑场进第三关
##
## 台词仍然只存 key（key = 英文原句，中文在 resources/localization/strings.json）。

const NgGuideArt := preload("res://scripts/levels_ng/ng_guide_art.gd")

# ---------------------------------------------------------------- 台词 key
const L_WHY := "WHY..."
const L_SWEET := "My sweet girl... why?"
const L_MONEY := "Daddy earned all that money... and you never even got to spend it..."
const L_HONEY := "Honey... I'm sorry..."
const L_HOW := "How did it come to this..."
const L_WAKE := "Can you still wake up?"
const L_SMILE := "I just want to see you smile at me one more time..."
const L_RECEIPT := "The payment has gone through. Please take your receipt."

## 「为什么」之后、进钱包之前，爸爸脑中浮起的六句（连同 L_WHY 共七句）
const DAD_LINES := [L_SWEET, L_MONEY, L_HONEY, L_HOW, L_WAKE, L_SMILE]

# ---------------------------------------------------------------- 素材
const TEX_BG := preload("res://assets/art/ng_nurse_station/IMG_2980.JPG")
const TEX_WALLET := preload("res://assets/art/ng_nurse_station/IMG_2983.PNG")
const TEX_CARD := preload("res://assets/art/ng_nurse_station/IMG_2987.PNG")
const TEX_RECEIPT := preload("res://assets/art/ng_nurse_station/IMG_2986.PNG")
## 护士：有勾那张，勾在右上角 —— 气泡摆在护士右侧，水平翻转后勾朝向她。
## 爸爸七句按策划表 G99 走「脑内浮字」，这一镜只有护士这句还用气泡。
const TEX_CHECK := preload("res://assets/art/n_office_stage2/交互五/新对话框（有勾）_solid.PNG")

# ---------------------------------------------------------------- 版式（1280×720，与参考图同坐标）
## 三个道具的 alpha 包围盒（素材内像素）—— 摆位一律「内容角对画面角」，
## 直接用贴图左上角会出现几像素的漂移
const WALLET_INNER := Rect2(27.0, 78.0, 304.0, 225.0)
const CARD_INNER := Rect2(41.0, 47.0, 211.0, 147.0)
const RECEIPT_INNER := Rect2(44.0, 61.0, 531.0, 262.0)

## 钱包：内容左上角落在画面 (267,432)
const WALLET_HOME := Vector2(240.0, 354.0)
## 银行卡：内容左上角落在画面 (438,416)（图3 的位置）
const CARD_HOME := Vector2(397.0, 369.0)
## 回执：纸头落在 y=353；素材底部是被画布切断的直边，纵向拉 1.4 倍
## 让切断处正好落到画面外（再被黑框下沿盖住），看不到「一刀切」
const RECEIPT_SCALE := Vector2(1.0, 1.4)
const RECEIPT_HOME := Vector2(409.0, 267.6)
const RECEIPT_HIDDEN_Y := 760.0

## 窗口玻璃洞：拖动目标
const GLASS := Rect2(456.0, 327.0, 366.0, 212.0)
## 判定放宽 26px：卡中心擦到洞边也算进去（手感优先，图上完全看不出来）
const GLASS_SLOP := 26.0

## 卡落进窗口之后，机器「嘀」一声的时间差。
## 0.20s 是卡被吸到洞心的补间时长（见 _drop），所以这一声落在卡刚吃进窗口、
## 还没开始淡出的那一拍上：先「嗒」（ng_snap，卡片到底），再「嘀」（ng_card，刷上了）。
const CARD_BEEP_DELAY := 0.26

## 黑框（与 ng_office_talk_stage 同一套厚度，只留一圈，不分格）
const INK := Color(0.025, 0.025, 0.025, 1.0)
const OPENING := Rect2(18.54, 20.61, 1245.67, 674.66)
const FRAME_BLEED := 12.0

## 护士气泡（本镜唯一还在用对话框的一句）
const BOX_NURSE := Rect2(770.0, 96.0, 400.0, 228.0)
const PAD_NURSE := Vector2(44.0, 28.0)
const FONT_NURSE := 24

# ------------------------------------------------------- 脑内浮字（爸爸七句）
## 字号：散字期 74 → 37（减半）→ 30（用户再要求「再小一点」）；中英统一，
## 不再分档、不给英文补偿。字号小一档，长句在同样限宽下折行更少、字块更矮，
## 画面上更容易把七句撒开而不挤在一起。
const THOUGHT_FONT := 30
## 白描边（显示像素）：随字号一起收细，保持「细实白边」的观感
const THOUGHT_OUTLINE := 3.0
## 整句限宽（显示像素）：长句按此宽度自动折行，落位才不会出画
const THOUGHT_MAX_W := 600.0
## 落位安全边距（黑框内沿 + 视觉留白）；随机只在生成那一帧取一次
const THOUGHT_MARGIN_X := 60.0
const THOUGHT_MARGIN_Y := 96.0
## 一条连续补间管完一生：alpha 包络 + 上浮 + 横漂全由同一个 k 推出
const THOUGHT_LIFE := 3.4
## 句与句间隔（略短于寿命 → 念头此起彼伏，最多同屏 2–3 句）
const THOUGHT_GAP := 1.5
## 最后一句散尽再让钱包进场
const THOUGHT_TAIL := 1.5
## 上浮距离 / 横向漂移：连续可微，绝不逐帧 randf（旧版白噪声是「一卡一卡」的根因）
const THOUGHT_RISE := 54.0
const THOUGHT_DRIFT := 14.0
## 3x 超采样 + 边缘柔晕：沿用散字期定稿的清晰度处理，字号变小后依然细腻
const THOUGHT_SS := 3.0
const THOUGHT_HALO_A := 0.22
const THOUGHT_HALO_GROW := 1.08

## ---- 同屏不重叠（用户要求「种子安排得宽一点，保证不重叠」）----
## 两块字之间至少留的净空（显示像素，顺带盖住柔晕那圈 1.08 倍外扩）。
## 判定用的不是「当下这一帧的矩形」，而是整段生命会扫过的最大范围：
## 字块从落位起向上浮 THOUGHT_RISE、左右漂 THOUGHT_DRIFT，所以把起始
## 矩形向左右各扩 DRIFT、向上扩 RISE 得到「扫掠盒」。两块扫掠盒不相交
## ⇒ 任意时刻两块实际字块都不相交，这是严格保证，不是概率上不撞。
const THOUGHT_PAD := 20.0
## 候选种子：先在安全区上铺 COLS×ROWS 个格心（各带半格抖动），再补一批
## 纯随机点 —— 候选铺满整块画面而不扎堆，就是「种子安排得宽一点」。
const THOUGHT_GRID_COLS := 7
const THOUGHT_GRID_ROWS := 5
const THOUGHT_CAND_RANDOM := 24
## 打分里加一点随机权重（px 量级）：同类空位里随机挑，保留「随机显示」的散劲，
## 又不会每次都死板地选同一个最远角落
const THOUGHT_SCORE_JITTER := 70.0
## 这一拍实在排不进空位时，等旧念头散一点再试（宁可晚一点，也绝不压字）。
## 12×0.35=4.2s > THOUGHT_LIFE=3.4s，旧句必然已散尽 → 一定能找到空位。
const THOUGHT_SLOT_RETRY := 12
const THOUGHT_SLOT_WAIT := 0.35

## 画面里几条横向黑线（窗口上下框、桌面条）：字块骑在线上会被「划一道」，
## 可读性最差。落位只避开这几条线带，其余区域仍全屏随机 ——
## 策划书的「随机显示」不变（散字期也是有意避开窗的黑边）。
const THOUGHT_INK_BANDS := [
		Rect2(0.0, 274.0, 1280.0, 22.0),
		Rect2(0.0, 310.0, 1280.0, 20.0),
		Rect2(0.0, 530.0, 1280.0, 22.0),
		Rect2(0.0, 592.0, 1280.0, 20.0),
		Rect2(0.0, 620.0, 1280.0, 22.0)]

## 点了钱包（银行卡该出来了）/ 卡落进洞里（该说护士那句了）
signal card_taken
signal card_dropped

@onready var _page: Node2D = $"Page"
@onready var _wallet: Sprite2D = $"Page/Props/Wallet"
@onready var _card: Sprite2D = $"Page/Props/Card"
@onready var _receipt: Sprite2D = $"Page/Props/Receipt"
@onready var _guide: Node2D = $"Page/Guide"
@onready var _bubble: Ng2Bubble = $"Overlay/Bubble"
@onready var _float_root: Node2D = $"Overlay/FloatRoot"
@onready var _black: ColorRect = $"BlackoutLayer/Black"

var _wallet_home: Vector2 = WALLET_HOME
var _wallet_t: float = 0.0
var _card_out: bool = false
var _dragging: bool = false
var _drag_grab: Vector2 = Vector2.ZERO
var _solved: bool = false
var _guide_a: float = 0.0
var _guide_on: bool = false
var _ended: bool = false


func _on_ready() -> void:
	_build_page()
	# 爸爸七句全走脑内浮字，这一镜开场就把气泡收干净（护士那句才重新设皮肤）
	_bubble.clear_now()
	_black.color.a = 0.0
	_wallet.visible = false
	_wallet.modulate.a = 0.0
	_card.visible = false
	_card.modulate.a = 0.0
	_receipt.visible = false
	_receipt.scale = RECEIPT_SCALE
	_receipt.position = Vector2(RECEIPT_HOME.x, RECEIPT_HIDDEN_Y)
	_guide.z_index = 15
	_guide.draw.connect(_draw_guide)
	set_process(true)


## 黑框 + 道具初始位。框只画一圈（这一镜不分格），外面多 12px 出血。
func _build_page() -> void:
	_wallet.position = WALLET_HOME
	_card.position = CARD_HOME
	var outer := Rect2(-FRAME_BLEED, -FRAME_BLEED,
			1280.0 + FRAME_BLEED * 2.0, 720.0 + FRAME_BLEED * 2.0)
	var frame := Node2D.new()
	frame.name = "Frame"
	frame.z_index = 50
	_page.add_child(frame)
	var bands := [
		Rect2(outer.position.x, outer.position.y,
				outer.size.x, OPENING.position.y - outer.position.y + 0.6),
		Rect2(outer.position.x, OPENING.end.y - 0.6,
				outer.size.x, outer.end.y - OPENING.end.y + 0.6),
		Rect2(outer.position.x, OPENING.position.y,
				OPENING.position.x - outer.position.x + 0.6, OPENING.size.y),
		Rect2(OPENING.end.x - 0.6, OPENING.position.y,
				outer.end.x - OPENING.end.x + 0.6, OPENING.size.y),
	]
	for r in bands:
		var rect := ColorRect.new()
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rect.color = INK
		rect.position = (r as Rect2).position
		rect.size = (r as Rect2).size
		frame.add_child(rect)


func _process(delta: float) -> void:
	# 钱包：还没被点之前轻轻上下浮（唯一的「可以点我」提示，不画圈）
	if _wallet.visible and not _card_out:
		_wallet_t += delta
		_wallet.position.y = _wallet_home.y + sin(_wallet_t * 2.1) * 3.0
	# 目标虚线圆：拖起卡才亮，呼吸式明暗（亮着的时候每帧重画，呼吸才动得起来）
	var want := 1.0 if _guide_on and _dragging else 0.0
	if not is_equal_approx(_guide_a, want):
		_guide_a = move_toward(_guide_a, want, delta / 0.25)
	if _guide_a > 0.01:
		_guide.queue_redraw()


func _begin() -> void:
	LevelDirector.set_level_presenter(_bubble)

	await _wait(0.45)
	await _thought_lines()
	await _show_wallet()
	await card_taken
	await _card_pop()
	await card_dropped
	await _nurse_line()


# ------------------------------------------------------- 脑内浮字（策划表 G99）

## 爸爸在缴费室说的七句全是「脑中所想」：整句一起浮现在屏幕随机位置，
## 自己淡掉，一个对话框都不用（策划表 G99「这些字悬浮在屏幕上……随机显示」）。
## 「为什么」不再拆单字 / 乱序 / 三档字号：直接整句一起出现，字号 30。
## 落位随机只在生成那一帧取一次；之后整段生命由**一条**连续补间驱动，
## alpha 与位置都从同一个 k 推出（smoothstep 包络 + smoothstep 上浮 +
## 低频正弦横漂），逐帧位移连续可微，绝不逐帧 randf —— 这是「不卡」的关键。
func _thought_lines() -> void:
	var keys := [L_WHY] + DAD_LINES
	for k in keys:
		var text := Loc.t(String(k))
		# 找不到不与在场浮字重叠的空位就等一拍再试：宁可这句晚一点浮，
		# 也绝不和别的念头压在一起（12 拍 > 一句寿命，必然能排进去）。
		var tries := 0
		while not _spawn_thought(text) and tries < THOUGHT_SLOT_RETRY:
			tries += 1
			await _wait(THOUGHT_SLOT_WAIT)
		if tries >= THOUGHT_SLOT_RETRY:
			printerr("[NgNurse] FAIL: 浮字排不进空位，跳过一句：", text)
		await _wait(THOUGHT_GAP)
	# 最后一句还在淡出，等它散尽再让钱包进场
	await _wait(THOUGHT_TAIL)


## 返回 false = 这一拍没有合法空位（调用方等旧念头散掉再试）。
func _spawn_thought(text: String) -> bool:
	if text.is_empty():
		return true
	var font_size := int(round(THOUGHT_FONT * THOUGHT_SS))
	var wrap_w := THOUGHT_MAX_W * THOUGHT_SS
	var base_scale := 1.0 / THOUGHT_SS
	# 折行后的实际字块尺寸（超采样像素）→ 换算成显示尺寸，落位才准
	var raw := Fonts.ui().get_multiline_string_size(text,
			HORIZONTAL_ALIGNMENT_LEFT, wrap_w, font_size)
	var disp := Vector2(maxf(raw.x, 1.0), maxf(raw.y, 1.0)) * base_scale

	var start := _pick_thought_start(disp)
	if start.x < 0.0:
		return false

	var lab := _make_thought_label(text, font_size, wrap_w, raw.y, true)
	var halo := _make_thought_label(text, font_size, wrap_w, raw.y, false)
	lab.scale = Vector2(base_scale, base_scale)
	halo.scale = Vector2(base_scale * THOUGHT_HALO_GROW,
			base_scale * THOUGHT_HALO_GROW)
	# 落位与字块尺寸挂在主字上：下一句生成时直接从画面上的活跃节点读，
	# 不必另维护一张登记表（节点 free 掉就自然不再占位）。
	lab.set_meta("thought_start", start)
	lab.set_meta("thought_disp", disp)
	# 柔晕层放大一圈，回挪半个差量让两层同心
	var grow_off := disp * (THOUGHT_HALO_GROW - 1.0) * 0.5
	lab.position = start
	halo.position = start - grow_off
	lab.modulate.a = 0.0
	halo.modulate.a = 0.0
	_float_root.add_child(halo)
	_float_root.add_child(lab)

	var tw := create_tween()
	tw.tween_method(func(k: float) -> void:
		# alpha：淡入 → 停留 → 淡出，全是一条连续 smoothstep 包络
		var a := clampf(_smooth01(k / 0.16) *
				(1.0 - _smooth01((k - 0.62) / 0.38)), 0.0, 1.0)
		# 位置：连续可微的 smoothstep 上浮 + sin(kπ) 窗内的低频横漂
		var off := Vector2(
				THOUGHT_DRIFT * sin(k * PI) * sin(k * TAU * 0.75),
				-THOUGHT_RISE * _smooth01(k))
		lab.position = start + off
		halo.position = start - grow_off + off
		lab.modulate.a = a
		halo.modulate.a = a * THOUGHT_HALO_A,
			0.0, 1.0, THOUGHT_LIFE)
	tw.tween_callback(halo.queue_free)
	tw.tween_callback(lab.queue_free)
	return true


## 「种子安排得宽一点」：候选点铺满整块安全区（网格格心带半格抖动 +
## 一批纯随机点），再逐个筛掉骑墨线带、或与在场任一浮字扫掠盒相交的；
## 剩下的按「离其他字块最远」打分（加一点随机权重保留随机感）取最优。
## 返回 Vector2(-1,-1) 表示这一拍没有合法空位。
func _pick_thought_start(disp: Vector2) -> Vector2:
	var hi_x := maxf(THOUGHT_MARGIN_X, 1280.0 - disp.x - THOUGHT_MARGIN_X)
	var hi_y := maxf(THOUGHT_MARGIN_Y, 720.0 - disp.y - THOUGHT_MARGIN_Y)
	var active := _active_sweeps()
	var cands: Array[Vector2] = []
	var cw := (hi_x - THOUGHT_MARGIN_X) / float(THOUGHT_GRID_COLS)
	var ch := (hi_y - THOUGHT_MARGIN_Y) / float(THOUGHT_GRID_ROWS)
	for r in range(THOUGHT_GRID_ROWS):
		for c in range(THOUGHT_GRID_COLS):
			cands.append(Vector2(
					THOUGHT_MARGIN_X + (float(c) + randf()) * cw,
					THOUGHT_MARGIN_Y + (float(r) + randf()) * ch))
	for i in range(THOUGHT_CAND_RANDOM):
		cands.append(Vector2(randf_range(THOUGHT_MARGIN_X, hi_x),
				randf_range(THOUGHT_MARGIN_Y, hi_y)))
	var best := Vector2(-1.0, -1.0)
	var best_score := -1.0
	for p in cands:
		if _thought_crosses_ink(p, disp):
			continue
		var sweep := _thought_sweep(p, disp)
		var score := 1e9
		for a in active:
			if sweep.intersects(a):
				score = -1.0
				break
			score = minf(score, _rect_gap(sweep, a))
		if score < 0.0:
			continue
		if active.is_empty():
			score = 0.0
		score += randf() * THOUGHT_SCORE_JITTER
		if score > best_score:
			best_score = score
			best = p
	return best


## 当前还挂在 FloatRoot 上的浮字各自的「扫掠盒」。只认主字（带 thought_start
## meta、可见），柔晕层与已 free 的节点都不占位，与画面天然同步。
func _active_sweeps() -> Array[Rect2]:
	var out: Array[Rect2] = []
	for c in _float_root.get_children():
		if c is Label and c.visible and (c as Label).has_meta("thought_start"):
			var s: Vector2 = (c as Label).get_meta("thought_start")
			var d: Vector2 = (c as Label).get_meta("thought_disp")
			out.append(_thought_sweep(s, d))
	return out


## 字块从落位起一路向上浮 RISE、左右漂 DRIFT，整段生命可能占到的最大范围。
func _thought_sweep(p: Vector2, size: Vector2) -> Rect2:
	return Rect2(p.x - THOUGHT_DRIFT, p.y - THOUGHT_RISE,
			size.x + THOUGHT_DRIFT * 2.0, size.y + THOUGHT_RISE).grow(THOUGHT_PAD)


## 两个矩形之间的最短边到边距离（相交时为 0）
func _rect_gap(a: Rect2, b: Rect2) -> float:
	var dx := maxf(0.0, maxf(b.position.x - a.end.x, a.position.x - b.end.x))
	var dy := maxf(0.0, maxf(b.position.y - a.end.y, a.position.y - b.end.y))
	return sqrt(dx * dx + dy * dy)


## 落位是否骑在横向黑线带上（只避线带，不避整块窗口，随机性照旧）
func _thought_crosses_ink(p: Vector2, size: Vector2) -> bool:
	var r := Rect2(p, size)
	for b in THOUGHT_INK_BANDS:
		var band: Rect2 = b
		if r.intersects(band):
			return true
	return false


## 浮字 Label 工厂：整句按限宽自动折行；主字带细实白描边，
## 柔晕层无描边、挂 meta 供探针跳过（沿用散字期的 3x 超采样 + 柔晕）
func _make_thought_label(text: String, font_size: int, wrap_w: float,
		height_px: float, main: bool) -> Label:
	var lb := Label.new()
	lb.text = text
	lb.add_theme_font_override("font", Fonts.ui())
	lb.add_theme_font_size_override("font_size", font_size)
	lb.add_theme_color_override("font_color", Color(0.08, 0.07, 0.07, 1.0))
	lb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lb.size = Vector2(wrap_w, maxf(height_px, 1.0))
	if main:
		# 描边宽度按超采样倍率补：缩回后仍是 THOUGHT_OUTLINE px 细实白边
		lb.add_theme_constant_override("outline_size",
				int(round(THOUGHT_OUTLINE * THOUGHT_SS)))
		lb.add_theme_color_override("font_outline_color", Color(1.0, 1.0, 1.0, 1.0))
	else:
		lb.set_meta("glyph_halo", true)
	return lb


# ---------------------------------------------------------------- 钱包 → 银行卡

func _show_wallet() -> void:
	_wallet.visible = true
	_wallet.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(_wallet, "modulate:a", 1.0, 0.55).set_trans(Tween.TRANS_SINE)
	AudioDirector.play_sfx(&"ng_tick", -30.0)
	await tw.finished


## 银行卡从钱包口里抽出来：位置从钱包中心滑到图3 的位置，同时放大、显形。
func _card_pop() -> void:
	_card.visible = true
	_card.modulate.a = 0.0
	_card.position = _wallet.position + Vector2(120.0, 150.0)
	_card.scale = Vector2(0.86, 0.86)
	AudioDirector.play_sfx(&"ng_pick", -14.0)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(_card, "position", CARD_HOME, 0.34) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(_card, "scale", Vector2.ONE, 0.34) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(_card, "modulate:a", 1.0, 0.22)
	await tw.finished
	_guide_on = true


# ---------------------------------------------------------------- 拖动

func _unhandled_input(event: InputEvent) -> void:
	if _ended or _solved:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if mb.pressed:
			if not _card_out:
				# 钱包还没淡入时点这块桌面不算数 —— 提前置位会让 _begin 的
				# await card_taken 再也等不到信号
				if _wallet.visible and _wallet_hit(mb.position):
					_card_out = true
					card_taken.emit()
					get_viewport().set_input_as_handled()
				return
			if _card_hit(mb.position):
				_dragging = true
				_drag_grab = mb.position - _card.position
				_card.z_index = 30
				AudioDirector.play_sfx(&"ng_clip", -20.0)
				get_viewport().set_input_as_handled()
		elif _dragging:
			_dragging = false
			_card.z_index = 0
			_drop()
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and _dragging:
		_card.position = (event as InputEventMouseMotion).position - _drag_grab
		get_viewport().set_input_as_handled()


func _wallet_hit(p: Vector2) -> bool:
	var r := Rect2(_wallet.position + WALLET_INNER.position, WALLET_INNER.size)
	return r.grow(20.0).has_point(p)


func _card_hit(p: Vector2) -> bool:
	var r := Rect2(_card.position + CARD_INNER.position, CARD_INNER.size)
	return r.grow(16.0).has_point(p)


## 松手：落在玻璃洞（放宽 26px）里 → 吸附到洞心 + 淡出，钱包一起收；
## 落在别处 → 弹回原位，不罚玩家。
func _drop() -> void:
	var center := _card.position + CARD_INNER.position + CARD_INNER.size * 0.5
	if GLASS.grow(GLASS_SLOP).has_point(center):
		_solved = true
		_guide_on = false
		_guide.queue_redraw()
		var target := GLASS.get_center() - CARD_INNER.size * 0.5 - CARD_INNER.position
		var tw := create_tween()
		tw.tween_property(_card, "position", target, 0.20) \
				.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_interval(0.22)
		tw.tween_property(_card, "modulate:a", 0.0, 0.36).set_trans(Tween.TRANS_SINE)
		tw.parallel().tween_property(_wallet, "modulate:a", 0.0, 0.36) \
				.set_trans(Tween.TRANS_SINE)
		AudioDirector.play_sfx(&"ng_snap", -18.0)
		# 卡到底之后再「嘀」一下：这一声是「刷上了」的凭据，不能和卡片到底的
		# 那一记「嗒」压在同一帧，否则两声糊成一下，听不出是机器在确认。
		await _wait(CARD_BEEP_DELAY)
		AudioDirector.play_sfx(&"ng_card")
		await tw.finished
		_card.visible = false
		_wallet.visible = false
		card_dropped.emit()
	else:
		var tw := create_tween()
		tw.tween_property(_card, "position", CARD_HOME, 0.26) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


# ---------------------------------------------------------------- 回执

## 护士那句（换成有勾气泡，勾朝护士）→ 说完纸才升上来
func _nurse_line() -> void:
	await _wait(0.45)
	_bubble.clear_now()
	_bubble.set_style(TEX_CHECK, true, false, PAD_NURSE)
	_bubble.set_box(BOX_NURSE)
	_bubble.set_font_size(FONT_NURSE)
	var line := DialogueLine.new()
	line.text = L_RECEIPT
	line.hold = 1.0
	line.big = false
	await LevelDirector.play_lines([line])
	_bubble.clear_now()
	await _wait(0.35)
	await _raise_receipt()
	# 纸升到位后多留 0.4s（原 2.6s）：这一张是给玩家读的收尾画面，别急着黑场
	await _wait(3.0)
	_finish_scene()


func _raise_receipt() -> void:
	_receipt.visible = true
	_receipt.position = Vector2(RECEIPT_HOME.x, RECEIPT_HIDDEN_Y)
	AudioDirector.play_sfx(&"ng_sheet", -16.0)
	var tw := create_tween()
	tw.tween_property(_receipt, "position:y", RECEIPT_HOME.y, 1.15) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	await tw.finished
	# 纸停住时再补一记很轻的纸响，像回执落到桌上：起手那声是滑动，这声是落定
	AudioDirector.play_sfx(&"ng_sheet", -26.0)


func _finish_scene() -> void:
	if _ended:
		return
	_ended = true
	_black_to(1.0, 1.0)
	await _wait(1.25)
	LevelDirector.set_level_presenter(null)
	finish()


# ---------------------------------------------------------------- 气泡皮肤

## 换皮肤前必须 clear_now()：Label 的最小高度按上一句在新宽度下折行算，
## 会把字顶偏（办公室实测偏 49px）。护士那句在 _nurse_line() 里已经照做。
## 爸爸七句已全部改成脑内浮字，这一镜不再有「爸爸气泡」这套皮肤。


# ---------------------------------------------------------------- 提示圈

func _draw_guide() -> void:
	if _guide_a <= 0.01:
		return
	var pulse := 0.72 + 0.28 * sin(Time.get_ticks_msec() * 0.006)
	NgGuideArt.ring(_guide, GLASS.get_center(), 92.0,
			_guide_a * pulse * 0.85, Color(0.13, 0.12, 0.11, 1.0))


# ---------------------------------------------------------------- 工具

func _wait(sec: float) -> void:
	await get_tree().create_timer(sec, false).timeout


func _black_to(a: float, dur: float) -> void:
	var tw := create_tween()
	tw.tween_property(_black, "color:a", a, dur).set_trans(Tween.TRANS_SINE)


## 0..1 的 smoothstep：浮字的 alpha 包络与上浮曲线都用它，一阶导数连续
## （起止都平缓），逐帧位移不会突然加速/减速 —— 「连贯浮动」的数学底子。
func _smooth01(x: float) -> float:
	var t := clampf(x, 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)
