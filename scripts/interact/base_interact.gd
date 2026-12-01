class_name BaseInteract
extends Node2D
## 所有交互预制体的基类。
##
## 它只知道自己在做什么（点一下 / 选一个 / 排个序），不知道：
##   · 自己在第几关
##   · 下一个交互是谁
##   · 存档写在哪
## 完成时只 emit interact_completed，交给 LevelDirector 处理。
##
## 无失败、无惩罚：选错只 emit interact_reset，只重置自己，不报警、不抖动进度条。

signal interact_completed(interact_id: StringName, variant: StringName)
signal interact_reset(interact_id: StringName)
## 「选对了」的那一刻就发 —— 早于 finish，因此也早于完成台词。
## 关卡自己的景（比如填词关的太阳）靠它立刻开始演，不用等字幕念完。
## 它只是通知，不代表这一关结束了；流程照旧走 interact_completed。
signal interact_answered(interact_id: StringName, variant: StringName)
## 「刚才那一眼演完了，把选择权交回玩家」。
## 只有 InteractOption.hold_preview 的分支会发（绿太阳 / 雾 / 床）：
## 关卡的景收到它就把自己收回去，状态机回到「还没选」。
signal interact_reverted(interact_id: StringName, variant: StringName)

## 交互数据（在关卡场景里逐个实例赋值）
@export var data: InteractData

## 全局高亮罩在这里时往上偏移多少
@export var hint_offset: Vector2 = Vector2.ZERO
@export var hint_radius_px: float = 130.0
## 全局高亮的强度倍率（1 = 全局默认）。默认不写就还是 1，
## 只有「底层本来就亮」的关（书桌：浅色纸面 + 灯下暖光）需要压到 0.3–0.4，
## 否则那层加法混合的柔光会把台面烧成一片白，摆在上面的原料反而看不见。
@export_range(0.0, 1.5, 0.05) var hint_alpha_mul: float = 1.0

## 轮到自己时才淡入（同一关里多件东西不会挤在一起）
@export var appear_on_unlock: bool = true
## 做完之后淡出（让位给下一件事；想留在画面里就关掉）
@export var hide_on_complete: bool = false
## true = 「继续游戏」重进这一关时，若存档里已经做完这一件，就在 _ready 里把画面
## 直接摆成做完的样子（等价于读档 restore_state 的 solved 分支，只摆画面不动步数）。
##
## 「继续游戏」走的是 start_game：它只按完成标记**跳步**，不会重放已经做完的交互，
## 也不会发 game_restored。缺了这一下，画面上留下的是「存档说做完了、画面上还没做」
## 的残影（一周目第一关：八音盒合着盖子，旋律却已经能点）。
##
## 默认关：多数关卡有自己的景（Stage），会按完成标记把整套画面重建一遍，这里再补
## 一次反而会把景已经收掉的道具重新画出来。只有「景不重建、画面全靠这一件自己撑着」
## 的交互才打开它。
@export var look_when_done: bool = false

var unlocked: bool = false
var solved: bool = false
var t: float = 0.0
var mouse: Vector2 = Vector2.ZERO
var hovered: bool = false
var miss_count: int = 0

## 已经上报过完成（子类可能先自己置 solved，再调 finish —— 用这个防止重复上报）
var _completed: bool = false
## 已经喊过「选对了」（announce_answered 只发一次，免得特效被重复触发）
var _answered: bool = false
## 每回退一次 / 完成一次就 +1。预览分支里正在 await 的那段协程靠它判断
## 「我等的这段时间里，玩家已经被我放回选择状态了」—— 避免回退后再调一次 finish。
var _preview_serial: int = 0

var _success_sfx: StringName = &""
## _retire 的淡出补间。有的关卡要在「画稿已经换成带着这件东西的那一帧」把它
## 当场掐掉（hide_now），不然这 1.4 秒的淡出会叠在画稿上化，看着像残留了一件。
var _retire_tw: Tween = null
## 提示文字的淡入淡出补间：换提示 / 收起时要顶掉上一条，否则两条补间会抢同一个 alpha
var _prompt_tw: Tween = null
## 当前提示的「原文 key」。语言一切换就靠它重新取词，不用重进关卡。
var _prompt_key: String = ""

@onready var prompt_label: Label = get_node_or_null("Prompt")


func _ready() -> void:
	visible = not appear_on_unlock
	if data == null:
		push_error("[interact] %s 没有 data —— 场景里的交互节点丢了 InteractData"
				% String(get_path()))
	if prompt_label != null:
		prompt_label.text = ""
		prompt_label.modulate.a = 0.0
	Loc.language_changed.connect(_on_language_changed)
	_on_ready()
	set_process(false)
	# 「继续游戏」重进：这一件在存档里已经做完了 —— 画面不能还停在初始态。
	# 放在 _on_ready() 之后：子类的精灵 / 状态都是在那里面建出来的。
	if look_when_done and data != null and not data.interact_id.is_empty() \
			and GameGlobal.is_interact_done(data.interact_id, LevelDirector.current_run()):
		apply_completed_look()


## 把这一件直接摆成「做完的样子」（不重放动画、不动步数）。
## 读档走 restore_state 的 solved 分支；「继续游戏」没有快照可读，走这里。
## 子类只要覆盖 _restore_solved()，两条路就会得到同一个终态。
func apply_completed_look() -> void:
	if solved:
		return
	solved = true
	unlocked = false
	_completed = true
	_answered = true
	set_process(false)
	hide_prompt()
	_restore_solved()
	visible = not hide_on_complete
	modulate.a = 0.0 if hide_on_complete else 1.0


# ---------------------------------------------------------------- 生命周期

## 由 LevelDirector 调用：轮到它了
func unlock() -> void:
	if solved or unlocked:
		return
	unlocked = true
	set_process(true)
	if appear_on_unlock:
		visible = true
		modulate.a = 0.0
		var tw_in := create_tween()
		tw_in.tween_property(self, "modulate:a", 1.0, 1.3) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	if prompt_label != null and data != null:
		_set_prompt(_prompt_source(), 1.2)
	_on_unlock()


func lock() -> void:
	unlocked = false
	set_process(false)
	hovered = false
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	queue_redraw()


func hint_center() -> Vector2:
	return global_position + hint_offset


func hint_radius() -> float:
	return hint_radius_px


## 全局高亮在这一件上的强度倍率（HighlightEffect 读它，不知道谁是谁）
func hint_alpha_scale() -> float:
	return hint_alpha_mul


func is_live() -> bool:
	return unlocked and not solved


# ---------------------------------------------------------------- 输入

func _process(delta: float) -> void:
	t += delta
	mouse = get_local_mouse_position()

	if is_live():
		hovered = _hit_test(mouse)
		Input.set_default_cursor_shape(
				Input.CURSOR_POINTING_HAND if hovered else Input.CURSOR_ARROW)
	_on_process(delta)
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if not is_live():
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		# 事件坐标是视口坐标，_hit_test / _on_press 收的是本节点局部坐标 ——
		# 交互摆在哪里，这两套坐标就差多少。必须先换成本地坐标，
		# 否则第一关（节点在 640,536）点篮子里的东西永远点不中。
		var p := to_local(mb.position)
		if mb.pressed:
			if _hit_test(p):
				_on_press(p)
		else:
			_on_release(p)
	elif event is InputEventMouseMotion:
		_on_motion(to_local((event as InputEventMouseMotion).position))


# ---------------------------------------------------------------- 交给子类实现

func _hit_test(_p: Vector2) -> bool:
	return false


func _on_press(_p: Vector2) -> void:
	pass


func _on_release(_p: Vector2) -> void:
	pass


func _on_motion(_p: Vector2) -> void:
	pass


func _on_process(_delta: float) -> void:
	pass


func _apply_idle_look() -> void:
	pass


func _on_ready() -> void:
	pass


func _on_unlock() -> void:
	pass


# ---------------------------------------------------------------- 完成

## 子类在自己的动画做到位之后调用它（只改状态、发信号，不再播音画）
## 注意：判定用的是 _completed 而不是 solved —— 有的预制体会先自己把 solved 置真
## 再调这里（为了立刻停掉输入），那种情况下如果拿 solved 当闸门，信号就永远发不出去。
func finish(variant: StringName = &"") -> void:
	if _completed or data == null:
		return
	_completed = true
	solved = true
	unlocked = false
	_preview_serial += 1
	set_process(false)
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	hide_prompt()
	# 必须重绘一次：process 一关就没人再 queue_redraw 了，
	# 最后一帧画上去的提示圈会一直留在屏幕上（托手那张截图里那个大圆）。
	queue_redraw()

	interact_completed.emit(data.interact_id, variant)

	if hide_on_complete:
		_retire()


## 选对的那一刻喊一声（子类在 _accept / _on_sorted 里紧跟着 cue_success 调）。
## 和 finish() 分开：finish 要等台词念完，关卡里的景不该跟着一起等。
func announce_answered(variant: StringName = &"") -> void:
	if _answered or data == null:
		return
	_answered = true
	interact_answered.emit(data.interact_id, variant)


## 「先看一眼」的分支演完了：把选择权交回玩家。
##
## 这里只做所有预制体共同的那部分（醒来、清掉「已经答过」、把提示放回来），
## 各自的画面（词卡回到原样、卡片落回、字块散开）由子类在 _on_reverted 里收尾。
## 与 finish 的区别：不写 _completed、不 emit interact_completed —— 玩家还能再选。
func announce_reverted(variant: StringName = &"") -> void:
	if data == null or _completed:
		return
	_preview_serial += 1
	_answered = false
	solved = false
	reset_success_sfx()
	interact_reverted.emit(data.interact_id, variant)
	if unlocked:
		restore_prompt()
	_on_reverted(variant)


## 子类把自己被这次预览占用的画面收回来（默认什么都不用做）
func _on_reverted(_variant: StringName) -> void:
	pass


## 回退后把「该做什么」那句提示放回屏幕上
func restore_prompt() -> void:
	if prompt_label == null or data == null:
		return
	_set_prompt(_prompt_source(), 0.7)


## 这一次成功换过的音效要还回去，否则下一次正解会带着彩蛋的声音
func reset_success_sfx() -> void:
	_success_sfx = &""


## 成功发生的那一刻：音效 / 表层音量 / 现实层脉冲。
## 预制体在「对了」的瞬间调用，而不是等到 finish。
func cue_success() -> void:
	if data == null:
		return
	var sfx_id: StringName = _success_sfx if not _success_sfx.is_empty() else data.sfx_success
	if not sfx_id.is_empty():
		AudioDirector.play_sfx(sfx_id)
	if data.change_music:
		AudioDirector.set_music_volume(data.music_db, 1.6)
	if data.reality_pulse:
		AudioDirector.clue_pulse()


## 悄悄退场，把位置让给下一件事
func _retire() -> void:
	_retire_tw = create_tween()
	_retire_tw.tween_interval(0.6)
	_retire_tw.tween_property(self, "modulate:a", 0.0, 1.4) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_retire_tw.finished.connect(func() -> void: visible = false)


## 当场收掉这一件，不走 _retire 的淡出。
## 用在「下一个场景的画稿里本来就画着这件东西」的地方：比如 3.7 的夜景整幅
## 自带发条钥匙，交互件那只若还挂在上面按 0.6s + 1.4s 淡出，就是叠在画稿
## 上慢慢化的第二根摇杆。切换那一帧必须直接关掉（画面此刻正压在暗块里，
## 硬关看不见切点）。
func hide_now() -> void:
	if _retire_tw != null and _retire_tw.is_valid():
		_retire_tw.kill()
	_retire_tw = null
	modulate.a = 0.0
	visible = false


## 让这一次成功换个音（比如彩蛋分支自己的声音）
func override_success_sfx(sfx_id: StringName) -> void:
	_success_sfx = sfx_id


## 选错：只重置自己的状态，不惩罚
func miss(index: int) -> void:
	miss_count += 1
	if data != null and not data.sfx_miss.is_empty():
		AudioDirector.play_sfx(data.sfx_miss)
	interact_reset.emit(data.interact_id if data != null else &"")
	_on_miss(index)


func _on_miss(_index: int) -> void:
	pass


# ---------------------------------------------------------------- 存档状态

## 每一件交互自己决定「什么算状态」：八音盒记「已举起」、晾衣架记槽位顺序、
## 填词记词卡顺序……基类只记三个共同标记。
## 读档时先 restore_state（把内部步数放回去），再 unlock（提示语才对得上）。
func save_state() -> Dictionary:
	return {
		"solved": solved,
		"completed": _completed,
		"answered": _answered,
	}


func restore_state(state: Dictionary) -> void:
	if state.is_empty():
		return
	_answered = bool(state.get("answered", false))
	_completed = bool(state.get("completed", false))
	if bool(state.get("solved", false)):
		solved = true
		unlocked = false
		_completed = true
		set_process(false)
		hide_prompt()
		_restore_solved()
		visible = not hide_on_complete
		modulate.a = 0.0 if hide_on_complete else 1.0


## 子类把「已经做完」的画面直接摆好（此时 process 已关，动画不会再跑）
func _restore_solved() -> void:
	pass


## 正在演「做完这一下」的过程（动画 / 台词还没收尾）。
## LevelDirector 用它拦住存档：这种中间态存下来，读回去没有 finish 可以接。
func is_resolving() -> bool:
	return false


## 暂停 / 读档前放开按住的拖拽
func cancel_gesture() -> void:
	pass


# ---------------------------------------------------------------- 台词与提示

## 念完这串台词（通常在 finish 之前 await 它）
func speak(lines: Array) -> void:
	await LevelDirector.play_lines(lines)


func say(text: String, hold: float = 2.6, big: bool = false) -> void:
	if text.strip_edges().is_empty():
		return
	LevelDirector.narrate(text, hold, big)


## 人物说的话：带说话人名牌，走全局字幕推进器（点一下才收，不自动淡出）。
## 只有 InteractOption.miss_speaker 非空时才用；其余交互仍走上面的 say()。
func say_speaker(text: String, speaker: String, hold: float = 3.0, big: bool = false) -> void:
	if text.strip_edges().is_empty():
		return
	await LevelDirector.speak_line(text, speaker, hold, big)


## 反复选错后的那句安抚（内容来自 InteractData.nudge_text）
func maybe_nudge() -> void:
	if data == null:
		return
	if data.nudge_after_misses <= 0:
		return
	if miss_count != data.nudge_after_misses:
		return
	say(data.nudge_text, 2.6, false)


func hide_prompt() -> void:
	if prompt_label == null:
		return
	_fade_prompt(0.0, 0.6)


## 换一句提示并淡入 —— 多步交互（先举起、再开盖）在第一步做完后用它，
## 免得预制体自己去摸 Label 的节点路径。
func show_prompt(text: String) -> void:
	if prompt_label == null or text.strip_edges().is_empty():
		return
	_set_prompt(text, 0.9)


## 解锁时该显示哪一句。多步交互（比如八音盒「已经举起来了」）覆盖它，
## 读档回来后就不会又让玩家「把盒子举起来」。
func _prompt_source() -> String:
	return data.prompt if data != null else ""


func _set_prompt(key: String, dur: float) -> void:
	_prompt_key = key
	if prompt_label == null:
		return
	prompt_label.text = Loc.t(key)
	_fade_prompt(1.0, dur)


func _on_language_changed(_code: String) -> void:
	if prompt_label != null and not _prompt_key.is_empty():
		prompt_label.text = Loc.t(_prompt_key)
	queue_redraw()


func _fade_prompt(to_alpha: float, dur: float) -> void:
	if prompt_label == null:
		return
	if _prompt_tw != null and _prompt_tw.is_valid():
		_prompt_tw.kill()
	_prompt_tw = create_tween()
	_prompt_tw.tween_property(prompt_label, "modulate:a", to_alpha, dur) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


# ---------------------------------------------------------------- 贴图 / 预制的便捷工具

func tex_of(art_id: StringName) -> Texture2D:
	return ArtAssets.tex(String(art_id))


func sibling(path: String) -> Node:
	return get_node_or_null(path)
