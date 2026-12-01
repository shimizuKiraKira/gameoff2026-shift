class_name LevelEntry
extends Node2D
## 关卡根节点上唯一的一层薄脚本。
##
## 它只做两件事：
##   1. 把「我是哪一关、我身上有哪些交互」上报给 LevelDirector
##   2. 把子交互的完成信号转出去，全部做完时喊一声 level_local_finished
##
## 这里没有下一关的路径、没有交互顺序数组、没有转场、没有结局判断。

signal interact_completed(interact_id: StringName, variant: StringName)
## 「选对了」的瞬间（早于 interact_completed）—— 转给 LevelDirector，
## 关卡自己的景（SunReveal 之类）靠它立刻开始演。
signal interact_answered(interact_id: StringName, variant: StringName)
## 「看一眼就收回去」：预览分支演完了，关卡自己的景该退场
signal interact_reverted(interact_id: StringName, variant: StringName)
signal level_local_finished

@export var level_data: LevelData

## 最后一件做完之后，这一关还有一整段收尾演出（二周目第一关：省略号气泡 →
## 整格平移 → 画面模糊 → 奶奶四句气泡排成一列 → 白挡板 → 黑屏）。
## 这段时间里不能把「本关结束」喊出去 —— LevelDirector 一收到就会压黑切关，
## 演出会被它从中间剪断。所以这类关卡把它置真，自己演完再调 release_finish()。
@export var hold_finish: bool = false

var _interacts: Dictionary = {}     # interact_id -> BaseInteract
var _finished: bool = false


func _ready() -> void:
	_collect(self)

	if level_data == null:
		push_error("LevelEntry 没有绑定 LevelData：" + name)
		return

	for id in _interacts:
		var it := _interacts[id] as BaseInteract
		if it == null:
			continue
		if not it.interact_completed.is_connected(_on_child_completed):
			it.interact_completed.connect(_on_child_completed)
		if not it.interact_answered.is_connected(_on_child_answered):
			it.interact_answered.connect(_on_child_answered)
		if not it.interact_reverted.is_connected(_on_child_reverted):
			it.interact_reverted.connect(_on_child_reverted)

	LevelDirector.register_level(self, level_data, _interacts)

	# 续玩：这一关在存档里已经全部做完了，直接放行。
	# 正常流程不会走到这里 —— 「Enter the Dream」会先清空本轮标记。
	# 一旦真的走到，说明存档与本关配置对不上，留一行警告方便排查「整关凭空消失」。
	if _all_done():
		_finished = true
		push_warning("关卡 %s 的所有交互都已在存档中标记完成，整关跳过"
				% String(level_data.level_key))
		if hold_finish and has_node("Stage"):
			# 收尾演出还没演：让 Stage 自己喊着落，否则整关会凭空消失
			_finished = false
			return
		level_local_finished.emit.call_deferred()


func list_interacts() -> Array:
	return _interacts.values()


func _collect(node: Node) -> void:
	for child in node.get_children():
		var it := child as BaseInteract
		if it != null:
			if it.data == null:
				push_warning("%s 下的交互没有绑定 InteractData" % child.name)
			elif it.data.interact_id.is_empty():
				push_warning("%s 的 InteractData 没有 interact_id" % child.name)
			else:
				_interacts[it.data.interact_id] = it
		_collect(child)


func _on_child_completed(interact_id: StringName, variant: StringName) -> void:
	interact_completed.emit(interact_id, variant)
	if _finished:
		return
	if _all_done():
		# 这一关的收尾演出还没演：先记下「全做完了」，等关卡自己 release_finish()
		if hold_finish:
			return
		_finished = true
		level_local_finished.emit()


## 关卡自己的收尾演出演完了 —— 这才是真的「本关结束」。
## hold_finish 为真的关卡必须调它；其余关卡不受影响（LevelDirector 已经收到过了）。
func release_finish() -> void:
	if _finished:
		return
	_finished = true
	level_local_finished.emit()


func _on_child_answered(interact_id: StringName, variant: StringName) -> void:
	interact_answered.emit(interact_id, variant)


func _on_child_reverted(interact_id: StringName, variant: StringName) -> void:
	interact_reverted.emit(interact_id, variant)


## 完成情况一律以存档标记为准（GameGlobal 在 LevelDirector 收到信号时同步写入）
func _all_done() -> bool:
	if level_data == null:
		return false
	if level_data.interact_order.is_empty():
		return false
	for id in level_data.interact_order:
		if not GameGlobal.is_interact_done(id, level_data.run_kind):
			return false
	return true
