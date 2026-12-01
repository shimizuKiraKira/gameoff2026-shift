class_name Ng2Bubble
extends Node2D
## 二周目第二关的画面内气泡。
##
## 与第一关的 NgBubble 走同一套 presenter 协议（present / is_complete / reveal_all /
## dismiss / clear_now），关卡把它交给 LevelDirector.set_level_presenter()，
## 台词照样逐字打、照样点一下才走。
##
## 与 NgBubble 的差别：本关的对话框**贴图不写死**——提示词给了五张形状各异的
## 气泡（IMG_2714 大胶囊 / IMG_2736 白框 / 新对话框（无勾）（有勾） / 护士的圆气泡 /
## 爸爸的带尾气泡），其中护士圆气泡要**镜像翻转**（尾巴冲着护士）、结尾那句
## 护士台词要**上下左右颠倒**。所以这里按「贴图 + 镜像 + 旋转 180° + 内边距」配置，
## 贴图的本体范围用 alpha 包围盒在加载时现算，不再手工量常量。

const CHAR_DELAY := 0.032
const FADE_IN := 0.22
const FADE_OUT := 0.4

var _tex: Texture2D = null
## 贴图里气泡本体画到的地方（alpha 包围盒，加载时算一次）
var _inner := Rect2(0, 0, 100, 100)
var _flip_h: bool = false
var _rot180: bool = false
var _pad: Vector2 = Vector2(46.0, 36.0)

var _art: Sprite2D = null
var _label: Label = null

var _box: Rect2 = Rect2(760.0, 220.0, 460.0, 200.0)
var _font_px: int = 24
var _ink: Color = Color(0.13, 0.12, 0.11, 1.0)

var _raw: String = ""
var _shown: int = 0
var _char_t: float = 0.0
var _complete: bool = false
var _hold: float = 3.0
var _auto: bool = false
var _hold_t: float = 0.0
var _fade_tw: Tween = null


func _ready() -> void:
	z_index = 60
	# 本关的五张对话框素材本身就是带透明通道的手绘泡沫（半透明灰 / 白底黑边），
	# 直接按贴图原样画 —— 不垫任何底板：垫板的白会从气泡圆角外露出来，
	# 看起来就像"JPG 白底"。字要压在画格墨线上的问题交给素材自己的半透明填充。
	_art = Sprite2D.new()
	_art.centered = false
	add_child(_art)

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


# ---------------------------------------------------------------- 配置

## 换一张气泡贴图。flip_h = 水平镜像（护士那句「冲着护士」）；
## rot180 = 上下左右一起颠倒（有勾气泡的收尾台词）。
## pad 是文字相对可见气泡的内边距。
func set_style(tex: Texture2D, flip_h: bool = false, rot180: bool = false,
		pad: Vector2 = Vector2(46.0, 36.0)) -> void:
	_tex = tex
	_flip_h = flip_h
	_rot180 = rot180
	_pad = pad
	if tex != null:
		var img := tex.get_image()
		if img != null:
			_inner = Rect2(img.get_used_rect())
		else:
			_inner = Rect2(Vector2.ZERO, Vector2(tex.get_size()))
	_apply_box()


func set_box(box: Rect2) -> void:
	_box = box
	_apply_box()


func set_font_size(px: int) -> void:
	_font_px = px
	_apply_box()


func _apply_box() -> void:
	if _art == null or _label == null:
		return
	if _tex != null:
		_art.visible = true
		var s := Vector2(_box.size.x / maxf(_inner.size.x, 1.0),
				_box.size.y / maxf(_inner.size.y, 1.0))
		_art.texture = _tex
		_art.flip_h = _flip_h
		if _rot180:
			# 上下左右一起颠倒 = 两轴同时取负（等价于旋转 180°）。
			# 此时贴图内容点 p 落在 origin + p*(-s)，要让内容的另一角
			# （inner.end）对齐 box 左上角，原点就得放在 box 左上 + inner.end*s。
			_art.scale = -s
			_art.position = _box.position + _inner.end * s
		else:
			_art.scale = s
			_art.position = _box.position - _inner.position * s
	else:
		_art.visible = false

	var inset := Rect2(_box.position + _pad, _box.size - _pad * 2.0)
	_label.position = inset.position
	_label.size = inset.size
	_label.add_theme_font_size_override("font_size", _font_px)


# ---------------------------------------------------------------- presenter 接口

func present(line: DialogueLine) -> void:
	if line == null:
		return
	_show(Loc.t(line.text), false, line.hold)


## 不进门的零散一句：自己按 hold 收掉，不吞点击
func say(text: String, hold: float = 3.0) -> void:
	_show(text, true, hold)


## 直接摆好一句（不逐字）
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
