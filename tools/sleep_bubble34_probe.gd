extends Node
## 3.4「妈妈说话」那只气泡（Bubble34）的尺寸对照探针。
##
## 这条气泡只在玩家把糖拖错地方时出现（`wrong_candy` 这一拍），正常走关流程
## 很难刚好停在它挂着的那一秒，所以这里直接：
##   1. 打两个完成标记（点灯 / 毛巾），让景**从 3.4 的画面起步**（见 _apply_save_look）；
##   2. 调一次 `Stage._on_cue(&"wrong_candy")` 把气泡放出来；
##   3. 等它淡入完，拍一张 1280×720 的整帧。
##
## 用法（必须非 headless，否则取不到纹理）：
##   godot --path . --resolution 1280x720 res://tools/sleep_bubble34_probe.tscn -- --tag=before
## 图落在 docs/shots/bubble34_<tag>.png，`--tag` 缺省为 "shot"。

const OUT := "res://docs/shots/"

var _tag := "shot"


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			_tag = a.substr(6)
		if a.begins_with("--lang="):
			Settings.set_language(a.substr(7))
	DisplayServer.window_set_size(Vector2i(1280, 720))
	# 窗口被压住时 D3D12 不再出帧，_shot 会把同一张旧缓冲存好几遍。
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_ALWAYS_ON_TOP, true)
	DisplayServer.window_move_to_foreground()
	await get_tree().process_frame
	GameGlobal.wipe_save()
	GameGlobal.begin_new_dream()
	# 3.1 / 3.2 标记成已完成 → 一进关就是 3.3 收尾 / 3.4 的画面
	#（左格掌心、柜面上的药瓶与糖），不必再演点灯和拖毛巾那两段。
	GameGlobal.mark_interact_done(&"mem08b_light")
	GameGlobal.mark_interact_done(&"mem08b_towel")
	await LevelDirector.start_game(&"memory_08")
	await _wait(1.6)
	var stage := get_tree().root.find_child("Stage", true, false)
	if stage == null:
		print("probe: 找不到 Stage")
		get_tree().quit()
		return
	stage._on_cue(&"wrong_candy")
	# SleepBubble.fade_in = 0.36，等它实了再拍，否则截到半透明的框。
	await _wait(0.6)
	print("probe: bubble34 scale=", stage.get_node("Bubbles/Bubble34").scale,
			" pos=", stage.get_node("Bubbles/Bubble34").position)
	await _shot("bubble34_" + _tag)
	get_tree().quit()


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec, false).timeout


func _shot(name: String) -> void:
	var box := {"drawn": false}
	_await_draw(box)
	for i in range(60):
		if bool(box["drawn"]):
			break
		await get_tree().create_timer(0.016, false).timeout
	RenderingServer.force_draw(true, 1.0 / 60.0)
	var img := get_viewport().get_texture().get_image()
	if img != null:
		img.save_png(OUT + name + ".png")
	print("shot -> ", name)


func _await_draw(box: Dictionary) -> void:
	await RenderingServer.frame_post_draw
	box["drawn"] = true
