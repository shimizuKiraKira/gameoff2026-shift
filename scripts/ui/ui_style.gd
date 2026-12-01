class_name UiStyle
extends RefCounted
## 新系统 UI（暂停 / 设置 / 存档位）共用的一小撮样式。
## 和游戏里的纸片弹窗同一套气质：没有硬边框，只有很淡的纸、很轻的暖色。

const INK := Color(0.30, 0.27, 0.25, 1.0)
const BODY := Color(0.42, 0.38, 0.35, 1.0)
const DIM := Color(0.55, 0.51, 0.48, 0.88)
const WARM := Color(0.66, 0.52, 0.38, 1.0)
const CARD_BG := Color(0.988, 0.990, 0.993, 0.97)
const VEIL := Color(0.955, 0.966, 0.977, 0.62)


## 纸卡底。bg_alpha 留了口子：设置面板要透一点（0.90），其余面板维持 0.97。
static func card_style(bg_alpha: float = 0.97) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(CARD_BG.r, CARD_BG.g, CARD_BG.b, bg_alpha)
	sb.corner_radius_top_left = 26
	sb.corner_radius_top_right = 26
	sb.corner_radius_bottom_left = 26
	sb.corner_radius_bottom_right = 26
	sb.shadow_color = Color(0.44, 0.49, 0.55, 0.14)
	sb.shadow_size = 28
	sb.shadow_offset = Vector2(0, 9)
	return sb


static func rounded(bg: Color, radius: int = 14, border: Color = Color.TRANSPARENT,
		border_width: int = 0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.corner_radius_top_left = radius
	sb.corner_radius_top_right = radius
	sb.corner_radius_bottom_left = radius
	sb.corner_radius_bottom_right = radius
	if border_width > 0:
		sb.border_width_left = border_width
		sb.border_width_top = border_width
		sb.border_width_right = border_width
		sb.border_width_bottom = border_width
		sb.border_color = border
	sb.content_margin_left = 18.0
	sb.content_margin_right = 18.0
	sb.content_margin_top = 10.0
	sb.content_margin_bottom = 10.0
	return sb


static func label(text: String, size: int, color: Color = BODY) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## 文字按钮：默认透明，hover 才浮出一层很淡的纸
static func button(text: String, size: int = 21) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_color_override("font_color", BODY)
	b.add_theme_color_override("font_hover_color", INK)
	b.add_theme_color_override("font_pressed_color", INK)
	b.add_theme_color_override("font_disabled_color", Color(DIM.r, DIM.g, DIM.b, 0.45))
	b.add_theme_stylebox_override("normal", rounded(Color(0, 0, 0, 0), 12))
	b.add_theme_stylebox_override("hover", rounded(Color(1.0, 0.975, 0.935, 0.70), 12))
	b.add_theme_stylebox_override("pressed", rounded(Color(1.0, 0.955, 0.895, 0.90), 12))
	b.add_theme_stylebox_override("disabled", rounded(Color(0, 0, 0, 0), 12))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	return b


static func set_button_selected(b: Button, on: bool) -> void:
	if b == null:
		return
	b.add_theme_stylebox_override("normal", rounded(
			Color(1.0, 0.94, 0.85, 0.62) if on else Color(0, 0, 0, 0), 12,
			Color(0.78, 0.62, 0.44, 0.35) if on else Color.TRANSPARENT, 1 if on else 0))
	b.add_theme_color_override("font_color", INK if on else BODY)
