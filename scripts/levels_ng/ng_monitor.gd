class_name NgMonitor
extends Node2D
## 二周目床头的监护仪：只画「一条在走的线」+ 一声「滴」。
##
## 策划书 4.2 的红线：不做完整的心电大片、不显示可调参数。
## 所以这里只有屏幕的一角、一条波形、两段认不出内容的读数条。
##
## 波形与「滴」是同一个人算的：`_beat()` 既画尖峰也放音效，
## 不会出现「线在跳、声音在别处」的错位。

## 屏幕在世界坐标里的位置与大小（分镜构图里它跟着画格走）。
@export var screen: Rect2 = Rect2(1158, 36, 124, 122)
const INK := Color(0.90, 0.90, 0.895)

## 每秒几下（0 = 一条平线）
@export var rate_hz: float = 0.0
## 「滴」的音量
@export var beep_db: float = -21.0
## 线走得多快（px/s）
@export var sweep_px: float = 46.0

var _t: float = 0.0
var _beat_acc: float = 0.0
var _phase: float = 0.0
## 每个尖峰离屏幕左缘多远（屏幕宽度内循环）
var _marks: Array[float] = []
var _flash: float = 0.0


func _ready() -> void:
	z_index = 6
	_beat_acc = 0.0
	queue_redraw()


## 让线开始跑（rate 次/秒）
func set_rate(hz: float) -> void:
	rate_hz = maxf(hz, 0.0)
	_beat_acc = 0.0


## 手动补一拍（比如夹上血氧夹的那一刻）
func beat() -> void:
	_flash = 1.0
	_marks.append(screen.size.x + 8.0)
	AudioDirector.play_sfx(&"ng_beep", beep_db)


func _process(delta: float) -> void:
	_t += delta
	_flash = maxf(0.0, _flash - delta * 3.0)
	for i in range(_marks.size()):
		_marks[i] -= sweep_px * delta
	while _marks.size() > 0 and _marks[0] < -20.0:
		_marks.remove_at(0)
	if rate_hz > 0.0:
		_beat_acc += delta
		if _beat_acc >= 1.0 / rate_hz:
			_beat_acc = 0.0
			beat()
	queue_redraw()


func _draw() -> void:
	# 屏幕底：盖掉背景里烤进去的那条静线
	draw_rect(screen, Color(0.105, 0.105, 0.11, 1.0))
	# 很淡的扫描线
	for i in range(1, 6):
		var y := screen.position.y + screen.size.y * float(i) / 6.0
		draw_line(Vector2(screen.position.x, y),
				Vector2(screen.position.x + screen.size.x, y),
				Color(1, 1, 1, 0.035), 1.0)

	var base_y := screen.position.y + screen.size.y * 0.52
	var pts: Array[Vector2] = []
	var steps := 62
	for i in range(steps + 1):
		var x := screen.position.x + screen.size.x * float(i) / float(steps)
		var y := base_y
		for m in _marks:
			var d: float = x - (screen.position.x + m)
			# 一个很窄的 QRS 似的尖峰
			if absf(d) < 3.0:
				y -= 12.0 * (1.0 - absf(d) / 3.0)
			elif d > 3.0 and d < 8.0:
				y += 4.0 * (1.0 - (d - 3.0) / 5.0)
		pts.append(Vector2(x, y))
	# 一条线画完：相邻点连起来（draw_polyline 需要 PackedVector2Array）
	var packed := PackedVector2Array(pts)
	draw_polyline(packed, Color(INK, 0.55), 1.2, true)
	if _flash > 0.01:
		draw_polyline(packed, Color(INK, 0.55 * _flash), 2.4, true)

	# 两段读数条（不给数字，只给"有数"的形）
	draw_line(Vector2(screen.position.x + 8, screen.position.y + 84),
			Vector2(screen.position.x + 34, screen.position.y + 84),
			Color(INK, 0.42), 3.0)
	draw_line(Vector2(screen.position.x + 8, screen.position.y + 96),
			Vector2(screen.position.x + 24, screen.position.y + 96),
			Color(INK, 0.28), 2.4)
