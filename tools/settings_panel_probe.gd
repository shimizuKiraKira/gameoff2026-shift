extends Node
## 设置面板回归（开发用，不参与正式流程）：
##   godot --path . --resolution 1280x720 res://tools/settings_panel_probe.tscn
##
## 验四件事：
##   1. 署名两行的「角色」跟着语言换（zh 美术 策划 / 音乐音效 程序；
##      en Art & Planning / Music, Sound & Programming）
##   2. 姓名两种语言都保持 Firmiana / ShimizuKiraKira
##   3. 页脚「改动会自动记住」与「Made with Godot」已经不在面板里
##   4. 卡片内容不溢出（VBox 最小高度 <= 卡片可用高度）
##
## 顺带出图（主食是主菜单上的真实观感，不是白底）：
##   docs/shots/settings_zh.png / settings_en.png
##   docs/shots/settings_pause_zh.png —— 游戏内 Esc 那条路（暂停层 + 设置实例）
##
## 跑的是 dev 档；语言偏好跑完会还原。

const MENU_SCENE := preload("res://scenes/menu/MainMenu.tscn")
const PAUSE_SCENE := preload("res://scenes/ui/PauseMenu.tscn")
const SHOT_DIR := "res://docs/shots/"
## 卡片 640x480、Margin 46/38/46/30
const CARD_INNER := Vector2(548.0, 412.0)

var _fail: int = 0
var _menu: Node = null
var _panel: SettingsPanel = null


func _ready() -> void:
	var original_lang := Settings.language
	LevelDirector.set_dialogue_auto_advance(true)
	await LevelDirector.ensure_ready()
	GameGlobal.wipe_save()
	Settings.set_language("zh")

	_menu = MENU_SCENE.instantiate()
	add_child(_menu)
	await get_tree().process_frame
	await get_tree().create_timer(3.6).timeout
	_menu.call("_open_settings")
	await get_tree().create_timer(1.2).timeout
	_panel = _menu.get("_settings") as SettingsPanel

	_check("zh", "美术 策划", "音乐音效 程序", "制作人员")
	await _shot("settings_zh")

	Settings.set_language("en")
	await get_tree().create_timer(0.8).timeout
	_check("en", "Art & Planning", "Music, Sound & Programming", "Credits")
	await _shot("settings_en")

	Settings.set_language("zh")
	await get_tree().create_timer(0.3).timeout

	_panel.close()
	await get_tree().create_timer(0.35).timeout

	# 游戏内 Esc 那条路：暂停层 + 它自己的设置实例。这里不真的暂停树，
	# 只把暂停页点亮，确认设置卡片仍然压在暂停卡片上面、没有串层。
	var pause := PAUSE_SCENE.instantiate() as CanvasLayer
	add_child(pause)
	await get_tree().process_frame
	pause.visible = true
	var pause_root: Control = pause.get_node("Root")
	pause_root.modulate.a = 1.0
	pause.call("_build")
	pause.call("_on_action", "settings")
	await get_tree().create_timer(1.0).timeout
	var pause_settings := pause.get("_settings") as SettingsPanel
	pause_settings.refresh_text()
	await get_tree().create_timer(0.3).timeout
	await _shot("settings_pause_zh")

	# 半透明叠半透明会透出暂停页的字：开设置时暂停卡必须收起
	if pause_root.visible:
		_fail += 1
		print("  !! 开设置时暂停卡没收起，会透字")
	pause_settings.close()
	await get_tree().create_timer(0.8).timeout
	if not pause_root.visible:
		_fail += 1
		print("  !! 关设置后暂停卡没回来")
	pause.queue_free()
	await get_tree().process_frame

	Settings.set_language(original_lang)
	print("[settings] ", "PASS" if _fail == 0 else "FAIL(%d)" % _fail)
	get_tree().quit(0 if _fail == 0 else 1)


func _check(tag: String, role_art: String, role_music: String, title: String) -> void:
	var got_roles: Array[String] = []
	for l in _panel.credit_roles:
		got_roles.append(l.text)
	var name_art: Label = _panel.get_node("Card/Margin/VBox/CreditsBlock/CreditGrid/NameArt")
	var name_music: Label = _panel.get_node("Card/Margin/VBox/CreditsBlock/CreditGrid/NameMusic")
	var vbox: VBoxContainer = _panel.get_node("Card/Margin/VBox")
	var card: Panel = _panel.card
	var close: Button = _panel.close_button

	print("[settings] ", tag, " title=", _panel.credits_title.text,
			" roles=", got_roles, " names=[", name_art.text, " / ", name_music.text, "]")
	print("    vbox_min=", vbox.get_combined_minimum_size(), " 可用=", CARD_INNER,
			" close_bottom=", close.get_global_rect().end.y,
			" card_bottom=", card.get_global_rect().end.y)
	print("    role_rect=", _panel.credit_roles[1].get_global_rect(),
			" name_rect=", name_music.get_global_rect())

	if _panel.credits_title.text != title:
		_fail += 1
		print("  !! 小标题不对：", _panel.credits_title.text)
	if got_roles[0] != role_art or got_roles[1] != role_music:
		_fail += 1
		print("  !! 角色行不对：", got_roles)
	if name_art.text != "Firmiana" or name_music.text != "ShimizuKiraKira":
		_fail += 1
		print("  !! 姓名被翻译了：", name_art.text, " / ", name_music.text)
	if _panel.get_node_or_null("Card/Margin/VBox/Footer") != null:
		_fail += 1
		print("  !! Footer 还在")
	if vbox.get_combined_minimum_size().y > CARD_INNER.y + 0.5:
		_fail += 1
		print("  !! 内容溢出卡片：", vbox.get_combined_minimum_size().y, " > ", CARD_INNER.y)
	if close.get_global_rect().end.y > card.get_global_rect().end.y:
		_fail += 1
		print("  !! 关闭按钮掉出卡片")


func _shot(name: String) -> void:
	await get_tree().process_frame
	RenderingServer.force_draw(true, 1.0 / 60.0)
	var img := get_viewport().get_texture().get_image()
	var out := SHOT_DIR + name + ".png"
	img.save_png(out)
	print("  shot -> ", out)
