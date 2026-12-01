extends Node
## 临时校验：不跑整条流程，直接把结局页实例化出来，在几个关键秒数截图。
##   Godot --path . res://tools/ending_probe.tscn
## 图落在 user://ending_probe/（控制台会打印绝对路径）。
## 拍的是「纯黑 + 正中白字」这一版结局：黑 → 哭声 → 白字浮出 → 「点一下」出来。
##
## 渲染进一只 1280×720 的 SubViewport：窗口表面在离屏 / 受限环境下不一定取得到，
## 自己开一张渲染目标就与窗口是否前置无关。

const SHOT_DIR := "user://ending_probe"

var _vp: SubViewport = null
var _ending: Node = null
var _t0: int = 0


func _ready() -> void:
	OS.low_processor_usage_mode = false
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SHOT_DIR))
	# 用中文拍，看「家属，节哀吧。」的实际版面
	Loc.set_language("zh")
	_vp = SubViewport.new()
	_vp.size = Vector2i(1280, 720)
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_vp)
	var packed := load("res://scenes/ending/EpisodeEnding.tscn") as PackedScene
	_ending = packed.instantiate()
	_vp.add_child(_ending)
	_t0 = Time.get_ticks_msec()
	print("[ending] viewport=", _vp.size, " window=", DisplayServer.window_get_size())
	await _at(1.0, "01_black")
	await _at(5.2, "02_sob")
	await _at(7.5, "03_fade")
	await _at(9.6, "04_card")
	await _at(13.2, "05_prompt")
	# 再换英文拍一张：同一只框里，长句要能一行放得下
	Loc.set_language("en")
	await _at(14.2, "06_en")
	print("[ending] done -> ", ProjectSettings.globalize_path(SHOT_DIR))
	get_tree().quit(0)


func _at(sec: float, name: String) -> void:
	var wait := sec - float(Time.get_ticks_msec() - _t0) / 1000.0
	if wait > 0.0:
		await get_tree().create_timer(wait, false).timeout
	# 窗口失焦时整条渲染会被系统挡住（截图会停在失焦前那一帧），
	# 所以每一拍都强制重画一次这张渲染目标，再取图。
	await get_tree().process_frame
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	RenderingServer.force_draw(false)
	await get_tree().process_frame
	var sub: Label = _ending.get_node("Subtitle")
	var pr: Label = _ending.get_node("Prompt")
	print("[ending] ", name, " t=", "%.1f" % (float(Time.get_ticks_msec() - _t0) / 1000.0),
			" frame=", Engine.get_process_frames(),
			" focus=", DisplayServer.window_is_focused(),
			" prompt_a=", "%.2f" % pr.modulate.a,
			" text=", sub.text)
	var img := _vp.get_texture().get_image()
	print("[ending] ", name, " img=", img.get_size(), " px(640,690)=", img.get_pixel(640, 690))
	var err := img.save_png(SHOT_DIR + "/" + name + ".png")
	print("[ending] ", name, " -> ", err)
