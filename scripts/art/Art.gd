class_name Art
extends RefCounted
## 纯代码绘制的小工具集：圆角轮廓、下垂曲线、柔和色块。
##
## 只服务于各关卡 _draw() 里的即时绘制，不生成节点、不加载贴图，
## 所以正式美术进场后这些形状依然可以直接复用（比如给卡片描边、给绳子定形）。


## 圆角矩形轮廓点（顺时针），可直接喂给 draw_colored_polygon / draw_polyline。
static func rrect(rect: Rect2, radius: float, seg: int = 6) -> PackedVector2Array:
	var r: float = minf(radius, minf(rect.size.x, rect.size.y) * 0.5)
	var pts := PackedVector2Array()
	# 四个圆角的圆心与起始角：右上 → 右下 → 左下 → 左上
	var corners := [
		[Vector2(rect.end.x - r, rect.position.y + r), -PI * 0.5],
		[Vector2(rect.end.x - r, rect.end.y - r), 0.0],
		[Vector2(rect.position.x + r, rect.end.y - r), PI * 0.5],
		[Vector2(rect.position.x + r, rect.position.y + r), PI],
	]
	for c in corners:
		var center: Vector2 = c[0]
		var a0: float = c[1]
		for i in range(seg + 1):
			var a: float = a0 + (PI * 0.5) * (float(i) / float(seg))
			pts.append(center + Vector2(cos(a), sin(a)) * r)
	return pts


## 两点之间自然下垂的曲线（晾衣绳、电线、悬链线都用得上）。
static func sag_line(a: Vector2, b: Vector2, sag: float, segs: int = 32) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in range(segs + 1):
		var t: float = float(i) / float(maxi(segs, 1))
		var p: Vector2 = a.lerp(b, t)
		p.y += sin(t * PI) * sag
		pts.append(p)
	return pts


## 手绘感的圆角矩形：沿整条周长均匀取点，再叠三层低频起伏，
## 于是边线不再是尺子画的直线，而像一支笔抖着描出来的。
## 对话框、气泡、纸片都用它 —— 抖动幅度按像素给（2~4 已经够明显）。
##
## 与 rrect 的区别：rrect 只在四个角上取点（直边靠两点连线），
## 这里直边上也布点，所以长边上也能抖起来。
static func wobble_rrect(rect: Rect2, radius: float, amp: float = 2.4,
		seed: float = 0.0, step: float = 16.0) -> PackedVector2Array:
	var r: float = clampf(radius, 0.0, minf(rect.size.x, rect.size.y) * 0.5)
	var ring := _ring(rect, r, maxf(step, 6.0))
	var n := ring.size()
	if n < 4:
		return ring
	var c := rect.get_center()
	var total := _ring_length(ring)
	var acc := 0.0
	for i in range(n):
		# 用「走了多少路」当相位，而不是点的序号 —— 直边与圆角上的刻度才连贯
		var u: float = acc / maxf(total, 1.0)
		acc += ring[i].distance_to(ring[(i + 1) % n])
		var a: float = u * TAU
		var d: float = sin(a * 3.0 + seed) * 0.55 \
				+ sin(a * 5.0 + seed * 1.7) * 0.28 \
				+ sin(a * 2.0 + seed * 0.6) * 0.17
		var p := ring[i]
		ring[i] = p + (p - c).normalized() * d * amp
	return ring


## 圆角矩形的周长采样（顺时针，从左上角之后开始）
static func _ring(rect: Rect2, r: float, step: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var x0 := rect.position.x
	var y0 := rect.position.y
	var x1 := rect.end.x
	var y1 := rect.end.y

	# 每条直边 / 每个圆角各自按弧长取点（点数不写死，长边自然更密）
	var n_h: int = maxi(2, int(ceil((rect.size.x - r * 2.0) / step)))
	var n_v: int = maxi(2, int(ceil((rect.size.y - r * 2.0) / step)))
	var n_a: int = maxi(4, int(ceil(PI * 0.5 * r / step)))

	for i in range(n_h):
		pts.append(Vector2(lerpf(x0 + r, x1 - r, float(i) / float(n_h)), y0))
	for i in range(n_a + 1):
		var a: float = -PI * 0.5 + (PI * 0.5) * float(i) / float(n_a)
		pts.append(Vector2(x1 - r + cos(a) * r, y0 + r + sin(a) * r))
	for i in range(n_v):
		pts.append(Vector2(x1, lerpf(y0 + r, y1 - r, float(i) / float(n_v))))
	for i in range(n_a + 1):
		var a: float = (PI * 0.5) * float(i) / float(n_a)
		pts.append(Vector2(x1 - r + cos(a) * r, y1 - r + sin(a) * r))
	for i in range(n_h):
		pts.append(Vector2(lerpf(x1 - r, x0 + r, float(i) / float(n_h)), y1))
	for i in range(n_a + 1):
		var a: float = PI * 0.5 + (PI * 0.5) * float(i) / float(n_a)
		pts.append(Vector2(x0 + r + cos(a) * r, y1 - r + sin(a) * r))
	for i in range(n_v):
		pts.append(Vector2(x0, lerpf(y1 - r, y0 + r, float(i) / float(n_v))))
	for i in range(n_a + 1):
		var a: float = PI + (PI * 0.5) * float(i) / float(n_a)
		pts.append(Vector2(x0 + r + cos(a) * r, y0 + r + sin(a) * r))
	return pts


static func _ring_length(ring: PackedVector2Array) -> float:
	var total := 0.0
	for i in range(ring.size()):
		total += ring[i].distance_to(ring[(i + 1) % ring.size()])
	return total


## 柔和的椭圆色块：由外向内叠几层，边界自然虚开，不会有硬边。
## layers 越多越柔；jitter 让每层轻微偏移，像手绘的笔触。
static func wash(ci: CanvasItem, pos: Vector2, rx: float, ry: float, color: Color,
		layers: int = 4, jitter: float = 0.0, seed: int = 0) -> void:
	if ci == null:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var n: int = maxi(layers, 1)
	for i in range(n):
		var f: float = float(i) / float(maxi(n - 1, 1))          # 0 最外 → 1 最内
		var k: float = lerpf(1.0, 0.42, f)
		var off := Vector2(rng.randf_range(-jitter, jitter), rng.randf_range(-jitter, jitter)) * rx
		var c := Color(color.r, color.g, color.b, color.a * lerpf(0.30, 0.90, f))
		ci.draw_colored_polygon(_ellipse(pos + off, rx * k, ry * k, 30), c)


static func _ellipse(center: Vector2, rx: float, ry: float, seg: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in range(seg):
		var a: float = TAU * float(i) / float(seg)
		pts.append(center + Vector2(cos(a) * rx, sin(a) * ry))
	return pts
