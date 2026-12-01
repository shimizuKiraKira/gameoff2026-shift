extends Node
## SpeechPanel 说话人字色探针：同一只白框，按 speaker 换字色 ——
##   爸爸（Papa）   = 深棕字 #543826（2026-12-01 用户要求）
##   糖糖 / 旁白     = 白底原墨字（原样）
##
## 用法（必须非 headless，要出图）：
##   godot --path . --resolution 1280x720 res://tools/panel_speaker_probe.tscn -- --shots
## 图落在 docs/shots/panel_papa.png / panel_tangtang.png / panel_narration.png。
##
## 版式照抄书桌关（memory_06）：art_box + compact 都打开，
## 才是玩家真正看到的那只白框。
## 渲染走独立 SubViewport —— 主视口在没进关卡时被白纸遮罩盖着，直接截会全白。

const OUT := "res://docs/shots/"

const PAPA_LINE := "How about we make one ourselves?"
const TANGTANG_LINE := "I wanna fly the kite I made with Daddy!"
const NARRATION_LINE := "(The bones are thin and light. Now the paper.)"

var _vp: SubViewport = null
var _panel: SpeechPanel = null


func _ready() -> void:
	_vp = SubViewport.new()
	_vp.size = Vector2i(1280, 720)
	_vp.transparent_bg = false
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_vp)

	# 桌垫绿灰底：白框和两种字色都看得清（纯白底上白框会消失）
	var stage := Control.new()
	stage.size = Vector2(1280, 720)
	_vp.add_child(stage)
	var bg := ColorRect.new()
	bg.color = Color(0.72, 0.75, 0.64)
	bg.size = Vector2(1280, 720)
	stage.add_child(bg)

	var scene: PackedScene = load("res://scenes/global_ui/SpeechPanel.tscn")
	_panel = scene.instantiate()
	_panel.art_box = true
	_panel.compact = true
	stage.add_child(_panel)
	await get_tree().process_frame

	_panel.say(PAPA_LINE, "Papa", 0.24)
	await _settle(_panel)
	await _shot("panel_papa")
	_report("papa", _panel)
	_panel.dismiss()
	await get_tree().create_timer(0.5, false).timeout

	_panel.say(TANGTANG_LINE, "Tangtang", 0.24)
	await _settle(_panel)
	await _shot("panel_tangtang")
	_report("tangtang", _panel)
	_panel.dismiss()
	await get_tree().create_timer(0.5, false).timeout

	# 旁白（speaker 空）：必须回到原墨字
	_panel.say(NARRATION_LINE, "", 0.24)
	await _settle(_panel)
	await _shot("panel_narration")
	_report("narration", _panel)
	_panel.dismiss()

	print("[panel_probe] done")
	get_tree().quit(0)


## 等 0.24s 淡入走完再拍，避免截到半透明中间态
func _settle(panel: SpeechPanel) -> void:
	await get_tree().create_timer(0.55, false).timeout
	while panel.modulate.a < 0.98:
		await get_tree().process_frame
	await get_tree().process_frame


func _report(tag: String, panel: SpeechPanel) -> void:
	var label := panel.get_node_or_null("Text") as Label
	var color := label.get_theme_color("font_color") if label != null else Color.MAGENTA
	var shown := label.text if label != null else ""
	print("[panel_probe] %s font=#%s text=%s" % [tag, color.to_html(false), shown])


func _shot(shot_name: String) -> void:
	await get_tree().process_frame
	RenderingServer.force_draw()
	var img := _vp.get_texture().get_image()
	if img == null:
		print("[panel_probe] 取不到图，跳过 ", shot_name)
		return
	if img.get_width() != 1280 or img.get_height() != 720:
		img.resize(1280, 720, Image.INTERPOLATE_BILINEAR)
	var err := img.save_png(OUT + shot_name + ".png")
	print("[panel_probe] ", shot_name, " -> ", err)
