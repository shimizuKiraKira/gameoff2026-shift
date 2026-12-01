class_name DialogueGate
extends Node
## 全局字幕推进器（没有画面，只管「一串台词怎么被玩家点完」）。
##
## 旧的 play_lines 是定时器驱动：一句话念完 hold 秒就自动换下一句、自动淡出、
## 最后一念完就切关。玩家来不及读。现在改成：
##
##   · 每段字幕显示完（逐字打完 / 淡入完成）后**一直留在屏幕上**，没有定时器收它
##   · 鼠标左键是这一段结束的唯一条件
##   · 还在逐字时点一下 → 立刻补全全部文字，**不推进**
##   · 已经完整（或刚被补全）后，下一次左键才切到下一段
##   · 最后一段被点掉之后，await run() 的调用方才继续 —— 切关也就发生在这里
##
## 会话期间左键会被吞掉：交互节点走 _unhandled_input，收不到事件，
## 于是「读字幕时误点到八音盒 / 提前完成交互 / 提前切关」都不会发生。
## 暂停时故意不吞，暂停菜单的按钮照常能点。
##
## 一次点击只做一件事（补全 XOR 推进），并且有 CLICK_COOLDOWN_MS 冷却；
## 换句的那一帧也会刷新冷却起点，所以按住鼠标狂点不会一口气跳完好几段。

## 两次可被接受的点击之间的最小间隔（毫秒）。
## 220 那版在「点一下补全 → 紧接着点一下推进」时第二下会被吞，玩家反馈
## 二周目第二关台词「顿顿的」；收到 120 —— 双击仍然两段都吃得到，按住鼠标
## 狂点也不会一口气跳完（120ms 内人的连点一般只落 1 次）。
const CLICK_COOLDOWN_MS := 120

## 只给回归工具开：每段打完自动替玩家点一下，避免 headless 探针卡在等点击
var auto_advance: bool = false
## 是否有会话正在等玩家点击
var is_active: bool = false

var _serial: int = 0
var _queue: Array = []                  # Array[DialogueLine]
var _index: int = 0
var _presenter: Object = null           # DialogueBubble / NarrationBox，接口一致
var _done: bool = false
var _waiting_delay: bool = false        # 段间 delay_before 期间不许推进
var _last_click: int = -100000
var _auto_wanted: bool = false


func _ready() -> void:
	# 暂停时也要能收到输入（只是不拦），否则暂停菜单会被上一次的状态卡住
	process_mode = Node.PROCESS_MODE_ALWAYS


func _input(event: InputEvent) -> void:
	if not is_active or _done:
		return
	# 回归工具模式：字幕由 _start_auto 自己推进，探针的模拟点击要去打交互，
	# 这里不吞。游戏本体 auto_advance 恒为 false，门控照常生效。
	if auto_advance:
		return
	# 暂停界面弹出来时把点击让给它
	if get_tree().paused:
		return
	if not (event is InputEventMouseButton):
		return
	var mb := event as InputEventMouseButton
	if mb.button_index != MOUSE_BUTTON_LEFT or not mb.pressed:
		return

	# 会话期间吞掉左键：交互节点在 _unhandled_input 上，这里 handled 之后它们收不到
	get_viewport().set_input_as_handled()

	var now := Time.get_ticks_msec()
	if now - _last_click < CLICK_COOLDOWN_MS:
		return
	_last_click = now
	_on_click()


## 播一串台词。调用方 await 它 = 等到玩家把最后一段也点掉。
func run(lines: Array, presenter: Object) -> void:
	cancel()
	_serial += 1
	var my := _serial

	var queue: Array = []
	for raw in lines:
		var line := raw as DialogueLine
		if line != null:
			queue.append(line)
	if queue.is_empty() or presenter == null:
		# 空串（有些关没有收尾台词）不该拦玩家一次点击，直接放行
		await get_tree().process_frame
		return

	_queue = queue
	_index = 0
	_presenter = presenter
	_done = false
	_waiting_delay = false
	is_active = true
	# 会话开头不设冷却闸门：字幕一冒出来玩家就想点「补全」也必须有效。
	# 防连点靠的是下面「处理过一次点击之后」的时间戳，不是段落开始时间。
	_last_click = Time.get_ticks_msec() - CLICK_COOLDOWN_MS

	await _present_current(my)
	if _serial != my or not is_active:
		return
	if auto_advance:
		_start_auto(my)

	# 会话被推进到 _done，或被 cancel / 被新会话顶掉，循环就退出
	while is_active and _serial == my and not _done:
		await get_tree().process_frame
	if _serial == my:
		is_active = false


## 切关 / 回菜单 / 读档时把没点完的会话彻底作废
func cancel() -> void:
	_serial += 1
	if not is_active:
		return
	is_active = false
	_done = true
	_waiting_delay = false
	_queue.clear()
	if _presenter != null and is_instance_valid(_presenter) \
			and _presenter.has_method("clear_now"):
		_presenter.call("clear_now")
	_presenter = null


## 会话期间冒出来的零散氛围旁白：排到队尾，既不打断当前这句、也不偷偷替玩家点掉
func push_line(line: DialogueLine) -> void:
	if is_active and line != null:
		_queue.append(line)


func set_auto_advance(v: bool) -> void:
	_auto_wanted = v
	auto_advance = v


# ---------------------------------------------------------------- 内部

func _on_click() -> void:
	if _waiting_delay or _presenter == null or not is_instance_valid(_presenter):
		return
	# 严格二选一：补全的那一下绝不推进，避免「补一半就跳到下一句」
	if not bool(_presenter.call("is_complete")):
		_presenter.call("reveal_all")
		return
	_advance()


func _advance() -> void:
	var my := _serial
	_index += 1
	_last_click = Time.get_ticks_msec()      # 换句也吃冷却，连点不会连着吃两段
	if _index >= _queue.size():
		_finish_session(my)
		return
	_waiting_delay = true
	_present_current(my)


func _finish_session(my: int) -> void:
	if _serial != my:
		return
	_done = true
	is_active = false
	if _presenter != null and is_instance_valid(_presenter) \
			and _presenter.has_method("dismiss"):
		_presenter.call("dismiss")


func _present_current(my: int) -> void:
	if _serial != my or not is_active:
		return
	if _index >= _queue.size():
		_finish_session(my)
		return
	var line: DialogueLine = _queue[_index]
	if line.delay_before > 0.0:
		_waiting_delay = true
		await get_tree().create_timer(line.delay_before, false).timeout
		if _serial != my or not is_active:
			return
	_waiting_delay = false
	if _presenter == null or not is_instance_valid(_presenter):
		return
	_presenter.call("present", line)


## 回归工具专用：每段完整显示后自动当作一次「推进」点击
func _start_auto(my: int) -> void:
	while is_active and _serial == my and not _done:
		await get_tree().create_timer(0.06, false).timeout
		if _serial != my or not is_active or _done:
			return
		if _waiting_delay:
			continue                       # 段间静默，等它过去再看下一段
		if _presenter == null or not is_instance_valid(_presenter):
			return
		if not bool(_presenter.call("is_complete")):
			continue
		_advance()
