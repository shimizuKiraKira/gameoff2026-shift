extends Node
## NG1 粗墨线气泡样式的回归探针（开发用）：用真实 NgBubble + 真实关卡美术逐幕拍照。
##
##   godot --path . --resolution 1280x720 res://tools/ng01_bubble_style_probe.tscn -- --tag=ink --lang=zh
##
## 不跑关卡流程：按 ng_level_01_hands.tscn 的节点贴图/坐标复刻背景，直接调
## NgBubble 的样式 API 与 BOX_* 站位，逐帧断言九宫格层已启用并出图。

const CASES := [
	{"name": "01_cabinet", "bg": "cabinet", "style": "scrawl",
	 "box": Rect2(280, 474, 660, 192), "font": 23,
	 "text": "You used to love this when you were four or five..."},
	{"name": "02_basin_nurse", "bg": "basin", "style": "comic",
	 "box": Rect2(672, 98, 440, 202), "font": 21,
	 "text": "There's no rush, ma'am. Just be careful not to knock the IV line while you wipe her arm."},
	{"name": "03_basin_cold", "bg": "basin", "style": "comic",
	 "box": Rect2(672, 98, 440, 202), "font": 23, "text": "Why's she so cold..."},
	{"name": "04_arm_nurse", "bg": "arm", "style": "comic",
	 "box": Rect2(726, 316, 500, 200), "font": 22, "text": "Would you hold her hand for me?"},
	{"name": "05_arm_oximeter", "bg": "arm_oxi", "style": "comic",
	 "box": Rect2(726, 316, 500, 200), "font": 22,
	 "text": "It won't hurt, sweetie... it won't hurt..."},
	{"name": "06_hold", "bg": "hold", "style": "gran",
	 "box": Rect2(726, 214, 500, 224), "font": 24,
	 "text": "No need to be scared here on your own. Grandma's right here..."},
	{"name": "07_bed", "bg": "bed", "style": "comic",
	 "box": Rect2(672, 440, 492, 228), "font": 22,
	 "text": "Can't have you catching a cold. Let's get you tucked in..."},
	{"name": "08_dots", "bg": "dots", "style": "comic_small_nofill",
	 "box": Rect2(742, 286, 262, 214), "font": 34, "text": "…"},
	{"name": "09_nurse", "bg": "coda", "style": "nurse",
	 "box": Rect2(320, 118, 640, 364), "font": 42,
	 "text": "Come on, ma'am. Let's step outside and get you some air."},
]

var _tag := "ink"
var _fails := 0
var _bg: Node2D = null
var _bubble: NgBubble = null


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			_tag = a.substr(6)
		elif a.begins_with("--lang="):
			_locale = a.substr(7)
	Loc.set_language(_locale)
	# LevelDirector 的全局画框是铺屏米白纸，探针只测气泡本身，先把它藏掉。
	# _build_global_layers 是 deferred，等一帧再取。
	await get_tree().process_frame
	for key in ["_frame", "_transition", "_narration", "_bubble", "_panel_layer", "_pause", "_filter", "_highlight"]:
		var n: Object = LevelDirector.get(key)
		if n is Node:
			(n as Node).hide()

	_bg = Node2D.new()
	add_child(_bg)
	_bubble = NgBubble.new()
	add_child(_bubble)

	for c in CASES:
		_build_bg(String(c["bg"]))
		_apply_style(String(c["style"]))
		_bubble.set_box(c["box"] as Rect2)
		_bubble.set_font_size(int(c["font"]))
		_bubble.show_static(Loc.t(String(c["text"])))
		await get_tree().process_frame
		await get_tree().process_frame
		if String(c["style"]) == "nurse":
			_check(bool(_bubble.get("_art").visible), "%s 护士白框应保持原 sprite 样式" % c["name"])
		else:
			var patch := _bubble.get("_patch") as NinePatchRect
			_check(patch != null and patch.visible, "%s 九宫格层应可见" % c["name"])
		_capture(String(c["name"]))

	print("[ng01bubble] %s fail=%d" % ["OK" if _fails == 0 else "FAILED", _fails])
	get_tree().quit(1 if _fails > 0 else 0)


var _locale: String = "zh"


func _apply_style(style: String) -> void:
	_bubble.clear_now()
	match style:
		"scrawl":
			_bubble.set_scrawl(true)
		"comic":
			_bubble.set_comic()
		"gran":
			_bubble.set_gran()
		"comic_small_nofill":
			_bubble.set_comic_small()
			_bubble.set_fill_visible(false)
		"nurse":
			_bubble.set_nurse()
		_:
			_check(false, "未知样式 %s" % style)


func _add_sprite(path: String, pos: Vector2, scale: float = 1.0, z: int = 0) -> void:
	var s := Sprite2D.new()
	s.texture = load("res://assets/art/" + path)
	s.centered = false
	s.position = pos
	s.scale = Vector2(scale, scale)
	s.z_index = z
	_bg.add_child(s)


func _paper() -> void:
	var r := ColorRect.new()
	r.color = Color(1, 1, 1, 1)
	r.offset_right = 1280.0
	r.offset_bottom = 720.0
	_bg.add_child(r)


func _build_bg(kind: String) -> void:
	for c in _bg.get_children():
		c.free()
	_add_sprite("n_office_stage1/交互1/IMG_2640.JPG", Vector2.ZERO)
	match kind:
		"cabinet":
			_add_sprite("n_office_stage1/交互1/IMG_2641.PNG", Vector2(398.6, 290), 0.95)
		"basin":
			_add_sprite("n_office_stage1/交互2/IMG_2657.PNG", Vector2.ZERO)
			_add_sprite("n_office_stage1/交互2/IMG_2658.PNG", Vector2(40, -68))
		"arm":
			_add_sprite("n_office_stage1/交互3/IMG_2663.PNG", Vector2.ZERO)
		"arm_oxi":
			_add_sprite("n_office_stage1/交互3/IMG_2663_OXI.PNG", Vector2.ZERO)
		"hold":
			_add_sprite("n_office_stage1/交互4/IMG_2675.PNG", Vector2.ZERO)
			_add_sprite("n_office_stage1/交互3/IMG_2663.PNG", Vector2.ZERO)
			_add_sprite("n_office_stage1/交互4/IMG_2674.PNG", Vector2.ZERO)
		"bed":
			_paper()
			_add_sprite("n_office_stage1/交互5/IMG_2687.PNG", Vector2(414, 0))
			_add_sprite("n_office_stage1/交互5/IMG_2686.PNG", Vector2(499, 141))
			_add_sprite("n_office_stage1/交互5/IMG_2685.PNG", Vector2.ZERO)
		"dots", "coda":
			_add_sprite("n_office_stage1/交互1/IMG_2641.PNG", Vector2(398.6, 290), 0.95)
			_add_sprite("n_office_stage1/交互1/IMG_2642.PNG", Vector2(639.5, 255), 0.85)
			_add_sprite("n_office_stage1/交互1/IMG_2638.PNG", Vector2.ZERO)
			if kind == "coda":
				for i in range(4):
					var r := ColorRect.new()
					r.color = Color(0.03, 0.03, 0.03, 1)
					r.offset_left = 90.0
					r.offset_top = float(52 + i * 162)
					r.offset_right = 1190.0
					r.offset_bottom = float(202 + i * 162)
					_bg.add_child(r)


func _capture(name: String) -> void:
	RenderingServer.force_draw()
	var img := get_viewport().get_texture().get_image()
	if img == null:
		_check(false, "%s 取图失败" % name)
		return
	var path := "res://docs/shots/ng1_bubble_live/%s_%s_%s.png" % [_tag, name, _locale]
	img.save_png(path)
	print("[ng01bubble] shot -> ", path)


func _check(ok: bool, what: String) -> void:
	if not ok:
		_fails += 1
		printerr("[ng01bubble] FAIL ", what)
