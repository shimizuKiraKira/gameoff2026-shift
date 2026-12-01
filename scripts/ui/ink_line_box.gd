class_name InkLineBox
extends Node2D
## 画面内的手绘对话框（关卡自己用，不走全局 DialogueBubble / SpeechPanel）。
##
## 两种状态，同一个框：
##   wave = 0  平静 —— 就是一只普通的白底手绘气泡（和全篇的笔画同一套脾气）
##   wave = 1  波动 —— 框线在慢慢「晃」，字也一个字一个字地上下浮
##                     （低头掉眼泪的时候，看见的就是这个）
##
## 另有两副轮廓：bubble_shape = false 是规整的手绘圆角框；= true 是起伏不定的
## 圆润气泡（下沿带一只小尖尾）。2.4 糖糖哭腔那一句用气泡，爸爸一开口就切回
## 规整框 —— 由 CryStage._set_box() 按句序调 set_bubble()，这里只管画。
##
## 它不认关卡键，也不写一句台词：文本永远来自 Loc.t(text_key)，key 由调用方给。

## 框的大小（屏幕坐标，1280×720 基准）
@export var box: Rect2 = Rect2(290.0, 470.0, 600.0, 160.0)
@export var corner: float = 44.0
@export var ink: Color = Color(0.115, 0.105, 0.100, 1.0)
@export var paper: Color = Color(1.0, 0.996, 0.980, 0.965)
@export var text_color: Color = Color(0.125, 0.115, 0.108, 1.0)
@export var text_size: int = 34
@export var line_gap: float = 6.0
@export var pad_x: float = 36.0
## true = 字在框里居中；false = 从左边起排（2.6 那只左下角的框）
@export var centered: bool = true
## 说话人名牌：草图里没有，默认不画（要开也只画一行小字）
@export var show_tag: bool = false
@export var tag_size: int = 19
## true = 不规则圆润气泡（哭腔那句）；false = 规整手绘圆角框（其余所有台词）
@export var bubble_shape: bool = false
## 哭腔那口气泡的正式美术（不填就还是代码画的轮廓）。
## 只在 bubble_shape = true 时生效：整张图按 bubble_frame 摆，
## 框里的字仍走 box，所以两套坐标可以各管各的 —— 美术给的框比文字框胖一圈。
@export var bubble_texture: Texture2D = null
## 贴图气泡在画面上的位置（1280×720 基准）；bubble_texture 为空时无意义
@export var bubble_frame: Rect2 = Rect2(240.0, 404.0, 720.0, 277.0)

## 0 = 平静，1 = 波动。调用方逐帧插值，框与字跟着一起变。
var wave: float = 0.0
## 0 = 看不见，1 = 全不透明
var alpha: float = 0.0
var text_key: String = ""
var speaker_key: String = ""

var _t: float = 0.0
var _ring: PackedVector2Array = PackedVector2Array()
var _normals: PackedVector2Array = PackedVector2Array()
var _us: PackedFloat32Array = PackedFloat32Array()
## 每个字的落点：{ ch, x, y, i }
var _chars: Array = []
var _used_size: int = 34


func _ready() -> void:
	_rebuild()
	set_process(true)


func _process(delta: float) -> void:
	_t += delta
	if alpha <= 0.002:
		return
	queue_redraw()


## 换轮廓：只有哭腔那一句用气泡，爸爸开口之前切回规整框。
## 环、法线、弧长都要跟着重算，波动才不会沿用上一副轮廓的比例。
func set_bubble(enabled: bool) -> void:
	if bubble_shape == enabled:
		return
	bubble_shape = enabled
	_rebuild()
	queue_redraw()


## 换一句：key 是 strings.json 里的原文。speaker 只用于名牌（默认不画）。
func set_line(key: String, speaker: String = "") -> void:
	text_key = key
	speaker_key = speaker
	_layout()
	queue_redraw()


func clear() -> void:
	text_key = ""
	speaker_key = ""
	_chars.clear()
	queue_redraw()


# ---------------------------------------------------------------- 框

func _rebuild() -> void:
	# 静止状态就已经是手绘的（不是「直边 + 抖线」），波动只是在这个底子上再推一把
	_ring = _bubble_ring() if bubble_shape \
			else Art.wobble_rrect(box, corner, 1.9, 9.0, 18.0)
	_normals = PackedVector2Array()
	_us = PackedFloat32Array()
	var n := _ring.size()
	if n < 3:
		return
	var c: Vector2 = box.get_center()
	var total := 0.0
	for i in range(n):
		total += _ring[i].distance_to(_ring[(i + 1) % n])
	var acc := 0.0
	for i in range(n):
		var d: Vector2 = _ring[i] - c
		_normals.append(d.normalized() if d.length() > 0.01 else Vector2.UP)
		_us.append(acc / maxf(total, 1.0))
		acc += _ring[i].distance_to(_ring[(i + 1) % n])


## 不规则的圆润气泡：椭圆打底，三条固定相位的低频正弦把边捏得歪一点，
## 下沿偏左再戳出一只小尖尾（指向低头的人）。半径始终为正、角度单调，填充不会
## 自交；横向比 box 略收、纵向略鼓，两行文字仍稳稳落在里面。
func _bubble_ring() -> PackedVector2Array:
	var out := PackedVector2Array()
	var c: Vector2 = box.get_center()
	var rx: float = box.size.x * 0.5 * 0.98
	var ry: float = box.size.y * 0.5 + 22.0
	var n := 96
	var tail_a := 1.86
	for i in range(n):
		var a: float = TAU * float(i) / float(n)
		var w: float = sin(a * 3.0 + 0.65) * 0.58 \
				+ sin(a * 5.0 - 1.15) * 0.27 \
				+ sin(a * 8.0 + 2.35) * 0.15
		var d: float = absf(atan2(sin(a - tail_a), cos(a - tail_a)))
		var tail: float = 1.0 - clampf(d / 0.14, 0.0, 1.0)
		var r: float = 1.0 + 0.075 * w + 0.42 * tail
		out.append(c + Vector2(cos(a) * rx * r, sin(a) * ry * r))
	return out


## 每帧的框线：低频三条正弦叠起来，沿法线推 —— 像隔着水看一条直线
func _waved() -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := _ring.size()
	if n < 3:
		return _ring
	out.resize(n)
	var amp: float = wave * 3.1
	var breath: float = 1.0 + 0.006 * sin(_t * 2.2) * wave
	var c: Vector2 = box.get_center()
	for i in range(n):
		var u: float = _us[i]
		var off: float = sin(u * TAU * 2.0 + _t * 2.35) * 0.55 \
				+ sin(u * TAU * 3.0 - _t * 1.62) * 0.30 \
				+ sin(u * TAU * 5.0 + _t * 0.94) * 0.15
		var p: Vector2 = _ring[i] + _normals[i] * off * amp
		out[i] = c + (p - c) * breath
	return out


# ---------------------------------------------------------------- 字

func _layout() -> void:
	_chars.clear()
	_used_size = text_size
	var raw: String = Loc.t(text_key) if not text_key.is_empty() else ""
	if raw.is_empty():
		return
	var f := Fonts.story()
	var max_w: float = maxf(box.size.x - pad_x * 2.0, 40.0)

	# 先按原字号折行；折完还是太高，才一档一档缩字号。
	# 英文那几句比中文长得多，只缩字号会把字缩成蚂蚁，所以折行优先。
	var s: int = text_size
	var rows: PackedStringArray = _wrap(raw, f, s, max_w)
	while s > 18 and float(rows.size()) * (float(s) * 1.20 + line_gap) > box.size.y - 12.0:
		s -= 2
		rows = _wrap(raw, f, s, max_w)
	_used_size = s

	var row_h: float = float(_used_size) * 1.20 + line_gap
	var block_h: float = row_h * float(rows.size()) - line_gap
	var top: float = box.position.y + (box.size.y - block_h) * 0.5
	var idx: int = 0
	for li in range(rows.size()):
		var row: String = rows[li]
		var row_w: float = f.get_string_size(row, HORIZONTAL_ALIGNMENT_LEFT, -1, _used_size).x
		var x: float = box.position.x + (box.size.x - row_w) * 0.5 if centered \
				else box.position.x + pad_x
		var y: float = top + float(li) * row_h + float(_used_size) * 0.94
		var prev := 0.0
		for ci in range(row.length()):
			var adv: float = f.get_string_size(row.substr(0, ci + 1),
					HORIZONTAL_ALIGNMENT_LEFT, -1, _used_size).x
			_chars.append({"ch": row.substr(ci, 1), "x": x + prev, "y": y, "i": idx})
			prev = adv
			idx += 1


## 按框宽折行：西文优先在空格处断，中日文逐字断。原文里的 \n 仍然有效。
func _wrap(raw: String, f: Font, size: int, max_w: float) -> PackedStringArray:
	var out := PackedStringArray()
	for para in raw.split("\n"):
		if f.get_string_size(para, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x <= max_w:
			out.append(para)
			continue
		var cur := ""
		var last_space := -1
		for i in range(para.length()):
			var ch := para.substr(i, 1)
			var test := cur + ch
			if not cur.is_empty() \
					and f.get_string_size(test, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > max_w:
				if last_space > 0:
					out.append(cur.substr(0, last_space))
					cur = cur.substr(last_space + 1) + ch
				else:
					out.append(cur)
					cur = ch
				last_space = -1
				continue
			cur = test
			if ch == " ":
				last_space = cur.length() - 1
		if not cur.is_empty():
			out.append(cur)
	return out


func _draw() -> void:
	if alpha <= 0.004:
		return
	var a: float = clampf(alpha, 0.0, 1.0)
	if bubble_shape and bubble_texture != null:
		_draw_bubble_texture(a)
		_draw_chars(a)
		return
	var pts := _waved()
	if pts.size() < 3:
		return
	draw_colored_polygon(pts, Color(paper.r, paper.g, paper.b, paper.a * a))
	var closed := pts.duplicate()
	closed.append(pts[0])
	# 三遍叠出「一支粗笔」：最外一圈几乎透明，中间一圈半透，最里一道实墨
	draw_polyline(closed, Color(ink.r, ink.g, ink.b, 0.09 * a), 10.0, true)
	draw_polyline(closed, Color(ink.r, ink.g, ink.b, 0.30 * a), 6.8, true)
	draw_polyline(closed, Color(ink.r, ink.g, ink.b, 0.96 * a), 4.6, true)

	_draw_chars(a)
	if show_tag and not speaker_key.is_empty():
		var name: String = Loc.t(speaker_key)
		if not name.is_empty():
			draw_string(Fonts.story(), box.position + Vector2(6.0, -8.0), name,
					HORIZONTAL_ALIGNMENT_LEFT, -1, tag_size,
					Color(ink.r, ink.g, ink.b, 0.55 * a))


## 正式美术版的哭腔气泡：整张图按 bubble_frame 摆，哭的时候只做很轻的呼吸与歪头，
## 不做顶点级抖动 —— 手绘的边已经够不规则了，再扭就成了果冻。
func _draw_bubble_texture(a: float) -> void:
	if bubble_frame.size.x <= 0.0 or bubble_frame.size.y <= 0.0:
		return
	var c: Vector2 = bubble_frame.get_center()
	var k: float = 1.0 + 0.012 * sin(_t * 2.1) * wave
	var rot: float = sin(_t * 1.37) * 0.006 * wave
	draw_set_transform(c, rot, Vector2(k, k))
	draw_texture_rect(bubble_texture,
			Rect2(-bubble_frame.size * 0.5, bubble_frame.size), false,
			Color(1.0, 1.0, 1.0, a))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## 字：一个字一个字地画（波动时各自上下浮），两副轮廓共用
func _draw_chars(a: float) -> void:
	if _chars.is_empty():
		return
	var f := Fonts.story()
	var col := Color(text_color.r, text_color.g, text_color.b, text_color.a * a)
	for c in _chars:
		var off := Vector2.ZERO
		if wave > 0.001:
			var i: float = float(c["i"])
			off.y = sin(_t * 5.3 + i * 0.86) * 1.9 * wave \
					+ sin(_t * 2.1 + i * 0.33) * 1.1 * wave
			off.x = sin(_t * 4.2 + i * 1.13) * 0.8 * wave
		draw_string(f, Vector2(float(c["x"]), float(c["y"])) + off,
				String(c["ch"]), HORIZONTAL_ALIGNMENT_LEFT, -1, _used_size, col)
