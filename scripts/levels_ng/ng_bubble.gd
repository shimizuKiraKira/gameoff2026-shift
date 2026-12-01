class_name NgBubble
extends Node2D
## 二周目第一关的画面内气泡（交互 6 的 IMG_2693 小气泡 / IMG_2695 大气泡）。
##
## 为什么不用全局那两套（DialogueBubble / SpeechPanel）：策划书要求气泡**跟着画面走**——
## 八音盒开场在柜子下方、擦拭时在右上角、盖被子时在右格、关底要能排成一列。
## 全局那两套的位置是写死的（右侧竖条 / 屏幕下沿），做不到这些站位。
##
## 但「怎么被玩家点完」仍然归全局 DialogueGate 管：本节点实现的是 presenter 那五个方法
## （present / is_complete / reveal_all / dismiss / clear_now），
## 关卡把它交给 LevelDirector.set_level_presenter()，台词就照样逐字打、照样点一下才走。
##
## 画面只有三层：白底（气泡内部是透明的，必须补）→ 气泡线稿 → 文字。
## 贴图不按原尺寸摆，而是「按 alpha 包围盒缩放」——两张气泡图的留白宽度差三倍，
## 直接用 texture 尺寸算位置，框会飘出去一大截。

const TEX_SMALL := preload("res://assets/art/n_office_stage1/交互6/IMG_2693.PNG")
const TEX_BIG := preload("res://assets/art/n_office_stage1/交互6/IMG_2695.PNG")
## 粗墨线纸白版（tools/gen_ng1_bubble_ink.py 派生）：描边加粗约 5px、填充米白，
## 轮廓与尾巴方向与原图逐像素一致。常规对白统一换这套，细线版保留供 A/B 回退。
const TEX_SMALL_INK := preload("res://assets/art/n_office_stage1/交互6/IMG_2693_ink.png")
const TEX_SMALL_INK_OUTLINE := preload("res://assets/art/n_office_stage1/交互6/IMG_2693_ink_outline.png")
const TEX_BIG_INK := preload("res://assets/art/n_office_stage1/交互6/IMG_2695_ink.png")
## 柜子格开场奶奶那两句专用的半透明手绘长条框（加粗版）。
## 填充 alpha 仍为 175/255，柜子的墨线能从框里透出来；**千万别补白底**。
const TEX_SCRAWL := preload("res://assets/art/office_stage2/交互1/dialogueBox_ink.png")
## 幕4 手放下时奶奶那句「不用害怕，奶奶在这」专用框（交互2/IMG_2661_ink）：
## 用户 12-01 指定的手绘方框，尾巴在左上；线稿派生、闭合区整块填白、整体黑白。
const TEX_GRAN := preload("res://assets/art/n_office_stage1/交互2/IMG_2661_ink.png")
## 关底那四句顶升的奶奶台词专用：黑色涂抹框（交互6/IMG_2694.PNG）。
## 1280×720 的画布上只画了中间一块黑（alpha 包围盒 (273,385)-(1014,612)），
## 本体是不透明的深黑（RGB≈8）—— 白字压在上面，就是策划稿里那种「黑条白字」。
const TEX_DARK := preload("res://assets/art/n_office_stage1/交互6/IMG_2694.PNG")
## 关底最后浮现在黑框列之上的白色大对话框（护士那句）。
## 用 office_stage2 交互五的「有勾」素材；原稿内部填充半透明（alpha≈181），
## 直接叠在黑框上会透出发灰的底 —— 必须用 `_solid` 派生（alpha≥40 提满）。
## 关底护士白框按用户 12-01 确认**保持原样**（细线白底、小勾、压在黑框列之上），
## 不参与粗墨线替换；这里仍指向原始 _solid 素材。
const TEX_NURSE := preload("res://assets/art/n_office_stage2/交互五/新对话框（有勾）_solid.PNG")

## 贴图里那张气泡**本体**画到的地方（不含右侧 / 左下那根小尾巴，逐像素量出来的）。
## 按本体缩放，`set_box()` 给的就是玩家看到的那块气泡；尾巴会自己探出去一点。
const INNER_SMALL := Rect2(44.0, 58.0, 300.0, 190.0)
const INNER_BIG := Rect2(200.0, 52.0, 890.0, 613.0)
## 手绘框没有尾巴，alpha 包围盒就是框本体：(23,25)-(750,237)
const INNER_SCRAWL := Rect2(23.0, 25.0, 727.0, 212.0)
## 黑框本体 = 它的 alpha 包围盒 (273,385)-(1014,612)，741×227
const INNER_DARK := Rect2(273.0, 385.0, 741.0, 227.0)
## 白色大对话框本体 = 它的 alpha 包围盒 (19,16)-(348,203)，329×187
##（右上那道小勾也在包围盒内，等比缩放不会被切掉）
const INNER_NURSE := Rect2(19.0, 16.0, 329.0, 187.0)
## 黑框放大走**九宫格**（NinePatchRect）：关底要把它拉到 1100 宽，
## 直接整体缩放会把两端的手绘涂抹口、上下不规则的毛边一起拉成规整直线，
## 一眼就露馅。中间是纯黑，随便拉；边缘留 48/26 保持原样。
const DARK_MARGIN_H := 48
const DARK_MARGIN_V := 26

## 九宫格用的「alpha 包围盒」。INNER_* 是去掉尾巴的本体框，直接拿它切九宫格会把
## 左/右描边与尾巴切掉（只剩上下两条线）；必须从整张贴图的 alpha 包围盒切。
## 含尾巴的一侧留更宽的固定边，拉伸时尾巴与手绘毛边才不变形。
const BODY_BIG := Rect2(127.0, 52.0, 1027.0, 613.0)      # 尾巴在左
const BODY_SMALL := Rect2(44.0, 58.0, 335.0, 191.0)      # 尾巴在右
const BODY_SCRAWL := Rect2(23.0, 25.0, 727.0, 212.0)
## IMG_2661 的 alpha 包围盒 (17,31)-(437,342)。尾巴在左上（x 49-79、y 31-60），
## 主框顶边从 y≈61 开始：左边距 66 / 上边距 32 把尾巴锁进角块，拉伸不变形。
const BODY_GRAN := Rect2(17.0, 31.0, 420.0, 311.0)
const COMIC_BIG_MARGIN := Vector4(95, 64, 26, 26)        # left/right/top/bottom
const COMIC_SMALL_MARGIN := Vector4(26, 55, 20, 20)
const SCRAWL_MARGIN := Vector4(45, 45, 25, 25)
const GRAN_MARGIN := Vector4(66, 26, 32, 26)

const CHAR_DELAY := 0.032
const FADE_IN := 0.22
const FADE_OUT := 0.4

## 文字相对于气泡框的内边距（左右 / 上下）
const PAD_SMALL := Vector2(46.0, 36.0)
const PAD_BIG := Vector2(70.0, 50.0)
## 手绘框两端是收进来的圆弧（约 48px），左右留 58 既压不到弧线，
## 又刚好让奶奶那句最长台词（21 字）单行排完，不会孤零零掉两个字到第二行。
const PAD_SCRAWL := Vector2(58.0, 40.0)
## 黑框两端也是涂抹收进来的，留 50/36：最长那句（13 字）单行排得开，
## 折两行时上下也压不到框沿。
const PAD_DARK := Vector2(50.0, 36.0)
## 白色大对话框：四周涂抹边不规则，留 54/44 既压不到边，两行字也排得开。
const PAD_NURSE := Vector2(54.0, 44.0)
## IMG_2661 框：左侧尾巴探进来一点，上下手绘边也不规则，留 52/40。
const PAD_GRAN := Vector2(52.0, 40.0)

var _fill: Panel = null
var _art: Sprite2D = null
## 九宫格层：黑框与所有粗墨线皮肤共用，按当前样式换 atlas/margin
var _patch: NinePatchRect = null
var _atlas: AtlasTexture = null
var _label: Label = null

var _box: Rect2 = Rect2(760.0, 220.0, 460.0, 200.0)
var _big: bool = false
## 柜子格开场专用的半透明手绘框（与 _big / 小气泡互斥）
var _scrawl: bool = false
## 关底堆叠列专用的黑框白字（与 _big / _scrawl 互斥）
var _dark: bool = false
## 关底最后那句白色大对话框（与 _big / _scrawl / _dark 互斥）
var _nurse: bool = false
## 粗墨线纸白皮肤：常规大气泡 / 小气泡（替代细线 IMG_2695 / 2693）
var _comic_big: bool = false
var _comic_small: bool = false
## 幕4「奶奶在这呢」专用手绘方框（IMG_2661 派生，与其它样式互斥）
var _gran: bool = false
## 关掉小气泡的白色垫底（关底省略号那句：只留描边和字，背景透出去）
var _no_fill: bool = false
var _font_px: int = 24
var _ink: Color = Color(0.13, 0.12, 0.11, 1.0)
var _paper: Color = Color(1.0, 1.0, 0.995, 1.0)

var _raw: String = ""
var _shown: int = 0
var _char_t: float = 0.0
var _complete: bool = false
var _hold: float = 3.0
var _auto: bool = false
var _hold_t: float = 0.0
var _fade_tw: Tween = null
## 关底堆叠列的竖直补间（同一条框只允许一条活着）
var _rise_tw: Tween = null


func _ready() -> void:
	z_index = 60
	# 气泡本体是「描边 + 中空」：不补一层白底，底下的人体 / 被子会透上来压在字上。
	# 用圆角 Panel 而不是方角 ColorRect —— 方角的四个尖会从气泡的圆角外面戳出来，
	# 看上去像贴了一张卡片。
	_fill = Panel.new()
	_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = _paper
	sb.set_corner_radius_all(26)
	_fill.add_theme_stylebox_override("panel", sb)
	add_child(_fill)

	_art = Sprite2D.new()
	_art.centered = false
	add_child(_art)

	# 黑框 / 粗墨线皮肤都只取 alpha 包围盒那一块，再交给九宫格去拉
	_atlas = AtlasTexture.new()
	_atlas.atlas = TEX_DARK
	_atlas.region = INNER_DARK
	_patch = NinePatchRect.new()
	_patch.texture = _atlas
	_patch.patch_margin_left = DARK_MARGIN_H
	_patch.patch_margin_right = DARK_MARGIN_H
	_patch.patch_margin_top = DARK_MARGIN_V
	_patch.patch_margin_bottom = DARK_MARGIN_V
	_patch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_patch.visible = false
	add_child(_patch)

	_label = Label.new()
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.add_theme_font_override("font", Fonts.ui())
	_label.add_theme_color_override("font_color", _ink)
	_label.add_theme_constant_override("line_spacing", 6)
	add_child(_label)

	visible = false
	modulate.a = 0.0
	_apply_box()


func _process(delta: float) -> void:
	if not visible:
		return
	if not _complete:
		_char_t += delta
		while _char_t >= CHAR_DELAY and not _complete:
			_char_t -= CHAR_DELAY
			_shown += 1
			if _shown >= _raw.length():
				reveal_all()
			else:
				_label.visible_characters = _shown
		return
	if _auto:
		_hold_t += delta
		if _hold_t >= _hold:
			_auto = false
			dismiss()


# ---------------------------------------------------------------- 排版

## 气泡摆在哪儿、多大。box 是**可见气泡**的矩形（不是贴图矩形）。
func set_box(box: Rect2) -> void:
	_box = box
	_apply_box()


## 小气泡 / 大气泡两套贴图。大气泡的圆角更圆，适合放在画面中间的长句。
## 调这个就回到标准气泡（清掉柜子格的手绘框 / 关底的黑框）。
func set_art(big: bool) -> void:
	_big = big
	_scrawl = false
	_dark = false
	_nurse = false
	_gran = false
	_clear_comic()
	_no_fill = false
	_apply_box()


## 常规对白统一改用的粗墨线纸白皮肤（九宫格，描边粗细不随框尺寸变化）。
func set_comic(on: bool = true) -> void:
	_comic_big = on
	if on:
		_big = false
		_scrawl = false
		_dark = false
		_nurse = false
		_comic_small = false
		_gran = false
		_no_fill = false
	_apply_box()


## 关底省略号：小气泡加粗描边版，仍由 set_fill_visible(false) 决定透背景。
func set_comic_small(on: bool = true) -> void:
	_comic_small = on
	if on:
		_big = false
		_scrawl = false
		_dark = false
		_nurse = false
		_comic_big = false
		_gran = false
		_no_fill = false
	_apply_box()


func _clear_comic() -> void:
	_comic_big = false
	_comic_small = false


## 幕4 手放下段奶奶那句：用户指定的手绘方框（IMG_2661 派生，尾巴在左上）。
func set_gran(on: bool = true) -> void:
	_gran = on
	if on:
		_big = false
		_scrawl = false
		_dark = false
		_nurse = false
		_clear_comic()
		_no_fill = false
	_apply_box()


## 柜子格开场两句奶奶台词：换成半透明手绘长条框。
## 素材自己带 alpha=175 的白填充，不补底，背景墨线会透进来。
func set_scrawl(on: bool = true) -> void:
	_scrawl = on
	if on:
		_big = false
		_dark = false
	_nurse = false
	_gran = false
	_clear_comic()
	_no_fill = false
	_apply_box()


func set_font_size(px: int) -> void:
	_font_px = px
	_apply_box()


## 黑色涂抹框（IMG_2694）+ 白字 —— 关底那四句顶升的奶奶台词用。
## 那时画面压暗又模糊，白气泡太扎眼、黑字也读不清；黑条白字才压得住
## （策划稿就是画在本子照片上的两道黑涂抹）。本体是不透明黑，不补底。
func set_dark(on: bool) -> void:
	_dark = on
	if on:
		_big = false
		_scrawl = false
	_nurse = false
	_gran = false
	_clear_comic()
	_no_fill = false
	_ink = Color(0.97, 0.97, 0.96, 1.0) if on else Color(0.13, 0.12, 0.11, 1.0)
	if _label != null:
		_label.add_theme_color_override("font_color", _ink)
	_apply_box()


## 关底最后那句护士台词：白色大对话框直接浮现在黑框列之上。
## 素材内部不透明（_solid 派生），不用补白底。
func set_nurse(on: bool = true) -> void:
	_nurse = on
	if on:
		_big = false
		_scrawl = false
		_dark = false
	_gran = false
	_clear_comic()
	_no_fill = false
	_apply_box()


## 小气泡是纯描边，平时要垫一块白底免得底下的人体透上来压住字；
## 关底省略号那句反过来：就是要透出背景，只留描边和字。
func set_fill_visible(on: bool = true) -> void:
	_no_fill = not on
	_apply_box()


## 九宫格换皮肤：atlas 取贴图 alpha 包围盒，四边固定边距保住描边与尾巴。
func _set_patch(tex: Texture2D, body: Rect2, m: Vector4, target: Rect2) -> void:
	if _atlas == null or _patch == null:
		return
	_atlas.atlas = tex
	_atlas.region = body
	_patch.texture = _atlas
	_patch.patch_margin_left = int(m.x)
	_patch.patch_margin_right = int(m.y)
	_patch.patch_margin_top = int(m.z)
	_patch.patch_margin_bottom = int(m.w)
	_patch.position = target.position
	_patch.size = target.size
	_patch.queue_redraw()


func _apply_box() -> void:
	if _art == null or _label == null or _fill == null:
		return
	if _dark or _comic_big or _comic_small or _scrawl or _gran:
		# 黑框与全部粗墨线皮肤都走九宫格：整体缩放会把描边拉成横竖不同粗细。
		_art.visible = false
		_fill.visible = false
		if _patch != null:
			_patch.visible = true
			if _dark:
				_set_patch(TEX_DARK, INNER_DARK,
						Vector4(DARK_MARGIN_H, DARK_MARGIN_H, DARK_MARGIN_V, DARK_MARGIN_V), _box)
			elif _comic_big:
				var sc := Vector2(_box.size.x / INNER_BIG.size.x, _box.size.y / INNER_BIG.size.y)
				var target := Rect2(_box.position + (BODY_BIG.position - INNER_BIG.position) * sc,
						BODY_BIG.size * sc)
				_set_patch(TEX_BIG_INK, BODY_BIG, COMIC_BIG_MARGIN, target)
			elif _comic_small:
				var tex := TEX_SMALL_INK_OUTLINE if _no_fill else TEX_SMALL_INK
				var sc := Vector2(_box.size.x / INNER_SMALL.size.x, _box.size.y / INNER_SMALL.size.y)
				var target := Rect2(_box.position + (BODY_SMALL.position - INNER_SMALL.position) * sc,
						BODY_SMALL.size * sc)
				_set_patch(tex, BODY_SMALL, COMIC_SMALL_MARGIN, target)
			elif _scrawl:
				_set_patch(TEX_SCRAWL, BODY_SCRAWL, SCRAWL_MARGIN, _box)
			elif _gran:
				_set_patch(TEX_GRAN, BODY_GRAN, GRAN_MARGIN, _box)
	else:
		# 旧细线皮肤与关底护士白框（用户要求保留原样）：按 alpha 本体非等比缩放
		_art.visible = true
		if _patch != null:
			_patch.visible = false
		var inner := INNER_NURSE if _nurse else (INNER_BIG if _big else INNER_SMALL)
		_art.texture = TEX_NURSE if _nurse else (TEX_BIG if _big else TEX_SMALL)
		var sc := Vector2(_box.size.x / inner.size.x, _box.size.y / inner.size.y)
		_art.scale = sc
		_art.position = _box.position - inner.position * sc
		_fill.visible = not _big and not _scrawl and not _nurse and not _no_fill

	var pad := PAD_DARK if _dark else (PAD_SCRAWL if _scrawl else (PAD_GRAN if _gran else (PAD_NURSE if _nurse else (PAD_BIG if _big or _comic_big else PAD_SMALL))))
	var inset := Rect2(_box.position + pad, _box.size - pad * 2.0)
	_fill.position = inset.position
	_fill.size = inset.size
	var sb := _fill.get_theme_stylebox("panel") as StyleBoxFlat
	if sb != null:
		sb.set_corner_radius_all(int(clampf(inset.size.y * 0.32, 8.0, 44.0)))
	_label.position = inset.position
	_label.size = inset.size
	_label.add_theme_font_size_override("font_size", _font_px)
	# 半透明框会透出柜子的墨线，细字压在线上就糊了。给字加一圈极淡白描边，
	# 只把线从字身上推开，不改变框的透明度。标准气泡和黑框（白字压黑底，
	# 对比已经足够，策划稿里就是无描边的白手写体）都不需要。
	if _scrawl:
		_label.add_theme_constant_override("outline_size", 3)
		_label.add_theme_color_override("font_outline_color", Color(1.0, 1.0, 1.0, 0.88))
	else:
		_label.add_theme_constant_override("outline_size", 0)


# ---------------------------------------------------------------- presenter 接口

func present(line: DialogueLine) -> void:
	if line == null:
		return
	_show(Loc.t(line.text), false, line.hold)


## 不进门的零散一句（省略号那种）：自己按 hold 收掉，不吞点击
func say(text: String, hold: float = 3.0) -> void:
	_show(text, true, hold)


## 直接摆好一句（关底堆叠列用：四句要在同一时刻各自停在各自的位置上）
func show_static(text: String) -> void:
	_show(text, false, 0.0)
	reveal_all()


func is_complete() -> bool:
	return _complete


func reveal_all() -> void:
	if _label == null:
		return
	_complete = true
	_shown = _raw.length()
	_label.visible_characters = -1


func dismiss() -> void:
	_auto = false
	_fade(0.0, FADE_OUT, true)


func clear_now() -> void:
	_auto = false
	_raw = ""
	_complete = false
	visible = false
	modulate.a = 0.0
	if _label != null:
		_label.text = ""


func is_idle() -> bool:
	return not visible or modulate.a <= 0.01


# ---------------------------------------------------------------- 内部

## 关底气泡列：把整条框移到某个竖直偏移（相对父节点的 position.y）。
## 连续 push 时先收掉上一条补间 —— 同一属性两条 tween 会互相按回半路，
## 看上去像「卡住再抖一下」。
func rise_to(y: float, dur: float, delay: float = 0.0) -> void:
	if _rise_tw != null and _rise_tw.is_valid():
		_rise_tw.kill()
	_rise_tw = create_tween()
	_rise_tw.tween_property(self, "position:y", y, dur) \
			.set_delay(delay) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


## 被新框顶着往上走。用 BACK/EASE_OUT：走到位会先冲过头一点再落回来，
## 这就是「被撞了一下」的观感；换成 CUBIC 就变成自己匀速飘上去了。
func rise_by_impact(dy: float, dur: float, delay: float = 0.0) -> void:
	if _rise_tw != null and _rise_tw.is_valid():
		_rise_tw.kill()
	_rise_tw = create_tween()
	_rise_tw.tween_property(self, "position:y", position.y + dy, dur) \
			.set_delay(delay) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _show(text: String, auto: bool, hold: float) -> void:
	_raw = text
	_auto = auto
	_hold = maxf(hold, 0.6)
	_hold_t = 0.0
	_char_t = 0.0
	_shown = 0
	_complete = false
	visible = true
	_label.text = text
	_label.visible_characters = 0
	_fade(1.0, FADE_IN, false)


func _fade(to_a: float, dur: float, hide_at_end: bool) -> void:
	if _fade_tw != null and _fade_tw.is_valid():
		_fade_tw.kill()
	_fade_tw = create_tween()
	_fade_tw.tween_property(self, "modulate:a", to_a, dur) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	if hide_at_end:
		_fade_tw.finished.connect(func() -> void:
			if modulate.a <= 0.02:
				visible = false)
