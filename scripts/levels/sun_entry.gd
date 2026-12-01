class_name SunEntry
extends LevelEntry
## 「给太阳选词」专用的关卡入口（只有 level_memory_03.tscn 挂它）。
##
## 这一关把开场 / 完成 / 收尾旁白全删了，收尾节奏改由画面自己撑：
## 太阳先展示 2 秒 → 天空浮出「帮奶奶一下！」→ 再停一拍 → 白屏切下一关。
## 所以在所有交互都做完之后，先 await SkySpeech 演完，才喊 level_local_finished；
## 否则 `_on_level_finished()` 一旦没有台词可等，白幕会在点完词的一瞬间压上来。
##
## 别的关卡仍用通用 LevelEntry，行为完全不变。读档落在「本关已完成」时
## SkySpeech 没被触发过，wait_until_shown() 立即放行，也不会卡住。

func _on_child_completed(interact_id: StringName, variant: StringName) -> void:
	interact_completed.emit(interact_id, variant)
	if _finished or not _all_done():
		return
	_finished = true

	var speech := get_node_or_null("SkySpeech") as SunSpeech
	if speech != null and is_instance_valid(speech):
		await speech.wait_until_shown()

	# 这段等待里可能被读档 / 返回主菜单卸载，别在已释放的节点上再喊信号
	if is_instance_valid(self):
		level_local_finished.emit()
