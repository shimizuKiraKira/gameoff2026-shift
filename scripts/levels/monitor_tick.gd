class_name MonitorTick
extends Node
## 关卡装饰 · 监护仪的「滴」（策划书 0:00–0:06，以及 0:20–0:55「滴声藏在旋律间隙」）。
##
## 它只是这个场景的一部分：进关就开始，前几秒一秒一下、之后变稀变轻，然后自己安静下来。
## 不认识关卡、不认识交互，也不判断玩家在做什么 —— 音色与电平都从导出属性来。

## 音效 id（对应 assets/audio/sfx_<id>.wav）
@export var sfx_id: StringName = &"beep"

@export_group("Opening")
## 开场这一段：每几秒一下
@export var open_interval: float = 1.0
## 开场这一段持续多久
@export var open_span: float = 6.0
@export var open_db: float = -15.0

@export_group("Drift")
## 之后藏进旋律间隙：更稀、更轻
@export var tail_interval: float = 2.6
## 再响多久就彻底停
@export var tail_span: float = 26.0
@export var tail_db: float = -23.0

var _t: float = 0.0
var _next: float = 0.0
var _running: bool = false


func _ready() -> void:
	_running = true
	_next = 0.0
	set_process(true)


func _process(delta: float) -> void:
	if not _running:
		return
	_t += delta
	if _t > open_span + tail_span:
		_running = false
		set_process(false)
		return
	if _t < _next:
		return

	var opening: bool = _t <= open_span
	AudioDirector.play_sfx(sfx_id, open_db if opening else tail_db)
	_next = _t + (open_interval if opening else tail_interval)
