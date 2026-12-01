class_name MenuItem
extends Control
## 菜单上的一条：一行手写字，卧在一团贴着字的白色柔光里。
##
## 美术稿的白边不是「描边」，是外发光：字的外轮廓往外化开十几像素。
## Godot 的 outline 画出来是硬边的，放大看像贴纸，所以这里用**多层白字**叠出来
## （每层只改 outline 宽度与透明度，最外最淡、最内最实）——
## 叠在一起就是一条从字边到背景的衰减曲线，且不引入任何着色器。
##
## hover：字压深一档 + 轻微放大 + 整团光提亮（纯 SINE，不弹跳）。
## 点击：光闪一下，然后把决定交出去（进关 / 开弹窗由 MainMenu 决定）。
##
## 没有方框 —— 美术稿上选项就是直接写在画上的（"选项不加方框"）。

signal activated

## 美术稿实测：#89823D 的暖橄榄灰，压在白 T 恤上也不会糊成一团
const COLOR_IDLE := Color(0.537, 0.509, 0.239, 0.92)
const COLOR_HOVER := Color(0.310, 0.290, 0.120, 1.0)
## 柔光各层：outline = 这一层白边宽度（px），alpha = 这一层的白度。
## 由外到内叠：18px 只有一成白，5px 已经是很实的白边 —— 衰减读作"发光"而不是"描边"。
const GLOW_LAYERS := [
	{"outline": 22, "alpha": 0.30},
	{"outline": 16, "alpha": 0.50},
	{"outline": 11, "alpha": 0.72},
	{"outline": 6, "alpha": 0.90},
	{"outline": 2, "alpha": 0.98},
]
## 整团光的基准亮度：平时压到八成，hover 才满，别让五条一起亮得晃眼
const GLOW_IDLE := 0.95
const GLOW_HOVER := 1.0
## 「本页不可用」的置灰档：三态菜单的「继续游戏」/「读取游戏」。
## 与转场期间临时 set_enabled(false) 分开 —— 那把锁是全局的、一瞬的，
## 不该顺手把整页压灰；而置灰是常驻的，得看得出来点不动。
const UNAVAILABLE_LABEL_ALPHA := 0.34
const UNAVAILABLE_GLOW_ALPHA := 0.45
const HOVER_SCALE := 1.04
const FADE_IN := 0.5
const FADE_OUT := 0.6

@onready var glow: Control = $Glow
@onready var label: Label = $Label

var _layers: Array[Label] = []
var _enabled: bool = true
## 常驻不可用（置灰 + 拒点），见 set_unavailable()
var _unavailable: bool = false
var _hover: bool = false
var _busy: bool = false
var _tw: Tween = null
var _appear_tw: Tween = null
## 当前调色板：默认是美术稿的暖橄榄灰；二周目主题界面会换成墨黑
## （set_palette，见 main_menu.gd 的 SECOND 态）。悬停/回落都只追这两个变量。
var _idle_color: Color = COLOR_IDLE
var _hover_color: Color = COLOR_HOVER
var _tint: Color = COLOR_IDLE


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE

	label.add_theme_font_override("font", Fonts.menu_item())
	_build_glow()
	_apply_tint(_idle_color)
	glow.modulate.a = GLOW_IDLE
	label.modulate.a = 0.35

	mouse_entered.connect(_on_pointer.bind(true))
	mouse_exited.connect(_on_pointer.bind(false))
	resized.connect(_update_pivot)
	_update_pivot()


## 每一层都是「同一个字的白色替身」，只差 outline 宽度 —— 所以字一改，只改这一处
func _build_glow() -> void:
	for spec in GLOW_LAYERS:
		var layer := Label.new()
		layer.name = "Glow%d" % int(spec["outline"])
		layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		layer.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var a: float = float(spec["alpha"])
		layer.add_theme_color_override("font_color", Color(1, 1, 1, a))
		layer.add_theme_color_override("font_shadow_color", Color(1, 1, 1, a))
		layer.add_theme_constant_override("shadow_offset_x", 0)
		layer.add_theme_constant_override("shadow_offset_y", 0)
		layer.add_theme_constant_override("shadow_outline_size", int(spec["outline"]))
		layer.add_theme_font_override("font", Fonts.menu_item())
		glow.add_child(layer)
		layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_layers.append(layer)


## 只换字。字号与字体由场景 / Fonts 决定，主菜单与暂停菜单共用这一份。
## 白字的每一层都要跟着改，字号也要一起同步（暂停菜单会把字号调小）。
func setup(text: String) -> void:
	label.text = text
	var font: Font = label.get_theme_font("font")
	var size: int = label.get_theme_font_size("font_size")
	for layer in _layers:
		layer.text = text
		layer.add_theme_font_override("font", font)
		layer.add_theme_font_size_override("font_size", size)


## 入场：字一行一行亮起，柔光跟着渗出来
func appear(delay: float) -> void:
	label.modulate.a = 0.0
	glow.modulate.a = 0.0
	var tw := create_tween().set_parallel(true)
	tw.tween_property(label, "modulate:a", _label_alpha(), 1.1).set_delay(delay) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(glow, "modulate:a", _glow_alpha(false), 1.1).set_delay(delay) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_appear_tw = tw


func _label_alpha() -> float:
	return UNAVAILABLE_LABEL_ALPHA if _unavailable else 1.0


func _glow_alpha(on: bool) -> float:
	if _unavailable:
		return GLOW_IDLE * UNAVAILABLE_GLOW_ALPHA
	return GLOW_HOVER if on else GLOW_IDLE


func set_enabled(on: bool) -> void:
	_enabled = on
	if not on:
		_on_pointer(false)


## 这一条本页不可用：置灰 + 拒点。三态菜单用它，set_enabled() 只留给转场锁。
## appear() / _on_pointer() 的补间都会把 alpha 往满值推，所以两处的终点
## 都读 _unavailable；这里再把当前值一次按到位，调用先后都不影响结果。
func set_unavailable(on: bool) -> void:
	_unavailable = on
	set_enabled(not on)
	if _appear_tw != null and _appear_tw.is_valid():
		_appear_tw.kill()
	if _tw != null and _tw.is_valid():
		_tw.kill()
	label.modulate.a = _label_alpha()
	glow.modulate.a = _glow_alpha(false)
	scale = Vector2.ONE


## 换一套字色（平时 / 悬停各一档）。只换字，柔光各层不动 ——
## 二周目的浅底上白柔光读不出来也不碍事；调用后立刻套用平时色。
func set_palette(idle: Color, hover: Color) -> void:
	_idle_color = idle
	_hover_color = hover
	if _tw != null and _tw.is_valid():
		_tw.kill()
	_apply_tint(_idle_color)


func _update_pivot() -> void:
	pivot_offset = size * 0.5


func _on_pointer(on: bool) -> void:
	if not _enabled:
		on = false
	if _hover == on:
		return
	_hover = on

	# 入场还没走完就被 hover：直接收尾，别让两条补间抢同一个属性
	if _appear_tw != null and _appear_tw.is_valid():
		_appear_tw.kill()
		label.modulate.a = _label_alpha()

	Input.set_default_cursor_shape(
			Input.CURSOR_POINTING_HAND if on else Input.CURSOR_ARROW)

	var dur := FADE_IN if on else FADE_OUT
	if _tw != null and _tw.is_valid():
		_tw.kill()
	_tw = create_tween().set_parallel(true)
	_tw.tween_method(_apply_tint, _tint,
			_hover_color if on else _idle_color, dur) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tw.tween_property(self, "scale",
			Vector2.ONE * (HOVER_SCALE if on else 1.0), dur) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tw.tween_property(glow, "modulate:a", _glow_alpha(on), dur * 1.1) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _apply_tint(c: Color) -> void:
	_tint = c
	if label != null:
		label.add_theme_color_override("font_color", c)


func _gui_input(event: InputEvent) -> void:
	if not _enabled or _busy:
		return
	var mb := event as InputEventMouseButton
	if mb == null or mb.button_index != MOUSE_BUTTON_LEFT or not mb.pressed:
		return
	accept_event()
	_busy = true
	_flash()


## 光闪一下 —— 不刺眼，只是「那团白亮了一层」然后交出去
func _flash() -> void:
	if _tw != null and _tw.is_valid():
		_tw.kill()
	glow.pivot_offset = glow.size * 0.5
	var tw := create_tween().set_parallel(true)
	tw.tween_property(glow, "scale", Vector2(1.06, 1.06), 0.10) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(glow, "modulate:a", 1.0, 0.10) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_tw = tw
	activated.emit()


func release() -> void:
	_busy = false
