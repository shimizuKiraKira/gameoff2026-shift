class_name SkyEntry
extends LevelEntry
## 「躺下看云」专用关卡入口（只有 level_memory_05.tscn 挂它）。
##
## 这一关把开场 / 收尾旁白全删了，节奏交给画面：点凉席 → 女主 → 奶奶的话框 →
## 云一口气盖满 → 白屏。所以在交互 finish 之后，先 await 云盖满，才喊
## level_local_finished；否则白幕会在点下去的那一瞬间就压上来，云根本没机会盖住人。
##
## 别的关卡仍用通用 LevelEntry。smoke / shots 直接调 finish()，或读档落在
## 「本关已完成」时，SkyRestStage 没被触发过，wait_until_covered() 立即放行。

func _on_child_completed(interact_id: StringName, variant: StringName) -> void:
	interact_completed.emit(interact_id, variant)
	if _finished or not _all_done():
		return
	_finished = true

	var stage := get_node_or_null("SkyStage") as SkyRestStage
	if stage != null and is_instance_valid(stage):
		await stage.wait_until_covered()

	# 这段等待里可能被读档 / 返回主菜单卸载，别在已释放的节点上再喊信号
	if is_instance_valid(self):
		level_local_finished.emit()
