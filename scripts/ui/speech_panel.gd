class_name SpeechPanel
extends Control
## 对话框（底部那一块）：左边一格立绘，右边一只宽气泡。
##
## 和右侧竖气泡（DialogueBubble）是同一套接口的两个 presenter：
##   present(line) / is_complete() / reveal_all() / dismiss() / clear_now() / say()
## DialogueGate 不关心台词画在哪儿，只按这套方法叫它。
##
## 形状走 Art.wobble_rrect：边线是抖的，和关卡里那些手绘的绳子、夹子同一个笔性。
## 书桌做风筝这一关例外（dialogue_art_box）：底框换成正式美术贴图
## ui_dialogue_box.png，按原图 777:254 的比例等比缩放摆放，不再现画手绘框。

## 气泡（屏幕坐标，1280×720 基准；下边缘留在速写画框里面）
const BUBBLE := Rect2(178.0, 548.0, 1002.0, 122.0)
## 草图里的气泡更窄、居中偏下（书桌关：压不住中央红虚线框的那一版）
const BUBBLE_COMPACT := Rect2(210.0, 534.0, 860.0, 136.0)
## 立绘那一格：压在气泡左端上，像漫画分格
const FRAME := Rect2(48.0, 532.0, 144.0, 144.0)

## 正式美术对话框：原图 777×254 按 1:1 原始尺寸画，水平居中。
## 宽度按参考图实测（两图同为 1280 宽、同一坐标系）：
##   游戏内旧版 黑色外轮廓 x=312..964 → 可见宽 653px（原缩放 0.9009，700×228.83）
##   参考图     黑色外轮廓 x=295..1019 → 可见宽 725px
##   放大系数 725/653 = 1.1103；0.9009 × 1.1103 ≈ 1.000，即恢复 777×254 原尺寸。
## 贴图 alpha 内容区是 (24,26)-(749,235)，四边有透明留白，所以可见框约 726×210。
## 矩形下沿 y=674 = 绿框内缘（可见描边底 y≈656，没越界）；上沿 y=420。
## 2026-11-06 第三次调版：按参考图把板子下移、对话框放大，两者**允许重叠**——
## 对话框压住切割垫下半，正是参考图的样子（不再是之前「必须留缝」那版）。
const ART_BOX := Rect2(251.5, 420.0, 777.0, 254.0)
const ART_BOX_TEXT := Rect2(302.5, 460.0, 675.0, 172.0)
const ART_BOX_TEX_PATH := "res://assets/art/ui_dialogue_box.png"

const INK := Color(0.32, 0.28, 0.24, 0.90)
const PAPER := Color(1.0, 0.995, 0.97, 0.96)

## 说话人 → 字色（2026-12-01）：书桌关开场爸爸和糖糖共用同一只白框，
## 光看框分不清谁在说 —— 爸爸的话改用**深棕字**，糖糖与旁白保持原墨色。
## 框不分人：仍是同一张贴图 / 同一只手绘气泡，只在 _place_text() 里换字色。
## 键 = DialogueLine.speaker（英语 key，与 .tres 里填的一致）。
const BROWN_SPEAKERS: Array[StringName] = [&"Papa"]
## 深棕 #543826：取自相框墨色与木色之间的一档，和 INK 有明显色差但不脏
const BROWN_INK := Color(0.33, 0.22, 0.15, 1.0)
## 白纸上的深棕字仍用一层纸色柔光托住笔画，和原墨字同一档
const PAPER_GLOW := Color(1.0, 0.995, 0.96, 0.85)

## 说话人 → 立绘。没有登记的人只出气泡、不留空框。
## 奶奶的立绘（ui_nana_face.png）已按第一大关的美术替换要求删除，
## 所以这一格现在是空的 —— 外婆那三段收尾台词照常念，只是不再配有头像。
const PORTRAITS := {}

## 由 LevelDirector 按 LevelData.dialogue_compact 在装关时设，切关会重设。
## 只改气泡与文字的版式，接口（present/is_complete/dismiss/clear_now）不变。
var compact: bool = false
## 由 LevelDirector 按 LevelData.dialogue_art_box 在装关时设，切关会重设。
## true = 用正式美术贴图当底框；只有 memory_06 打开，其它关卡照旧现画。
var art_box: bool = false

var _portrait: Texture2D = null
var _box_tex: Texture2D = null
var _key: String = ""
## 这一句是不是「深棕字名单」里的人在说（目前只有爸爸）。say() 每句重算，
## _place_text() 按它换字色。
var _brown_speaker: bool = false
var _tw: Tween = null
## present() 之后就算「说完了」——底部这一版不做逐字，玩家不用点补全
var _complete: bool = true

@onready var text_label: Label = get_node_or_null("Text")


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	modulate.a = 0.0
	visible = false
	if ResourceLoader.exists(ART_BOX_TEX_PATH):
		_box_tex = load(ART_BOX_TEX_PATH) as Texture2D
	if text_label != null:
		text_label.add_theme_color_override("font_color", INK)
	Loc.language_changed.connect(_on_language_changed)
	queue_redraw()


## 门控调用的主入口
func present(line: DialogueLine) -> void:
	if line == null:
		return
	say(line.text, line.speaker, 0.24)


## 门控调用的零散旁白入口（narrate / speak_line 都落到这里）
func say(text: String, speaker: String = "", dur: float = 0.24) -> void:
	if text.strip_edges().is_empty():
		return
	_portrait = _portrait_for(speaker)
	_brown_speaker = BROWN_SPEAKERS.has(StringName(speaker))
	_key = text
	_complete = true
	visible = true
	if text_label != null:
		text_label.text = Loc.t(text)
		_place_text()
	# 换句永远先掐掉上一条补间，然后无条件淡到 1.0。
	# 2026-11-08 修：原来只在「alpha < 0.02」时才新建淡入补间，
	# 于是「dismiss() 的 0.42 秒淡出还没走完就来了下一句」这个中间态
	# （书桌关：点掉一句 OS 立刻拖错材料）会让旧的淡出继续把 alpha 拖到 0 ——
	# 字写进去了却只有 1 成不透明度，玩家看到的就是一句看不清的鬼影。
	_kill_tween()
	if modulate.a < 0.02:
		# 从下方一点点浮上来，不抢镜
		position = Vector2(0.0, 14.0)
	var fade := maxf(dur, 0.2)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(self, "modulate:a", 1.0, fade) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "position:y", 0.0, fade * 1.15) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_tw = tw
	queue_redraw()


func _place_text() -> void:
	if text_label == null:
		return
	# 贴图底框那套字色/柔光是开局调过的，切到别的关卡要还原，免得带到下一关
	if not art_box:
		var ink: Color = BROWN_INK if _brown_speaker else INK
		text_label.add_theme_color_override("font_color", ink)
		text_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))
		text_label.add_theme_constant_override("shadow_outline_size", 0)
	if art_box:
		# 贴图底框：文字压在框线以内，居中排；长英文两行也放得下
		text_label.offset_left = ART_BOX_TEXT.position.x
		text_label.offset_top = ART_BOX_TEXT.position.y
		text_label.offset_right = ART_BOX_TEXT.end.x
		text_label.offset_bottom = ART_BOX_TEXT.end.y
		text_label.add_theme_font_size_override("font_size", 27)
		# 同一只白框按人换字色：爸爸深棕 #543826，糖糖 / 旁白仍是原墨色。
		# 纸面提到 97% 之后不再需要 3px 那么厚的纸色柔光（那会把笔画吃细），
		# 2px 足够把字从手绘边线上托起来。
		var art_ink: Color = BROWN_INK if _brown_speaker else Color(0.17, 0.13, 0.10, 1.0)
		text_label.add_theme_color_override("font_color", art_ink)
		text_label.add_theme_color_override("font_shadow_color", PAPER_GLOW)
		text_label.add_theme_constant_override("shadow_offset_x", 0)
		text_label.add_theme_constant_override("shadow_offset_y", 0)
		text_label.add_theme_constant_override("shadow_outline_size", 2)
		return
	if compact:
		# 草图里这条气泡只占下沿中间一段；中文长句要一行排得下，字要收一号
		text_label.offset_left = 226.0
		text_label.offset_top = 550.0
		text_label.offset_right = 1054.0
		text_label.offset_bottom = 654.0
		text_label.add_theme_font_size_override("font_size", 26)
	else:
		text_label.offset_left = 186.0
		text_label.offset_top = 566.0
		text_label.offset_right = 1172.0
		text_label.offset_bottom = 652.0
		text_label.add_theme_font_size_override("font_size", 28)


func is_complete() -> bool:
	return _complete


func reveal_all() -> void:
	_complete = true


func dismiss() -> void:
	if not is_showing():
		visible = false
		return
	_kill_tween()
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, 0.42) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_tw = tw
	await get_tree().create_timer(0.46, false).timeout
	if _tw == tw:
		visible = false


func clear_now() -> void:
	_kill_tween()
	modulate.a = 0.0
	position = Vector2.ZERO
	visible = false


func is_showing() -> bool:
	return visible and modulate.a > 0.02


func _portrait_for(speaker: String) -> Texture2D:
	if speaker.strip_edges().is_empty():
		return null
	var id: String = PORTRAITS.get(StringName(speaker), "")
	if id.is_empty():
		id = PORTRAITS.get(speaker, "")
	if id.is_empty():
		return null
	return ArtAssets.tex(id)


func _kill_tween() -> void:
	if _tw != null and _tw.is_valid():
		_tw.kill()
	_tw = null


func _on_language_changed(_code: String) -> void:
	if text_label != null and not _key.is_empty():
		text_label.text = Loc.t(_key)


func _draw() -> void:
	# 正式美术对话框：贴图按原始 777×254 1:1 画，比例不变，不再现画 wobble_rrect
	if art_box and _box_tex != null:
		# 贴图内部 alpha 只有 175/255（约 69%）：单画一遍纸面太透，
		# 压在底下的切割垫蓝格会从框里透出来，格线正好穿在字上（看不清词）。
		# 叠 3 遍 → 1-(0.314)^3 ≈ 97%，和现画气泡的 PAPER(0.96) 同一档，
		# 手绘边线原样保留，只是纸面实了。
		# 框不分人：爸爸和糖糖共用这一只白框，谁在说只看字色（见 _place_text）。
		for i in 3:
			draw_texture_rect(_box_tex, ART_BOX, false)
		return
	var has_portrait := _portrait != null
	var body := BUBBLE_COMPACT if compact else BUBBLE
	if not has_portrait and not compact:
		# 没有立绘就把气泡往左补满，不留一个空方框
		body = Rect2(BUBBLE.position.x - 60.0, BUBBLE.position.y,
				BUBBLE.size.x + 60.0, BUBBLE.size.y)

	# 气泡：先填，再描边（描边压在填色上，边线才干净）
	var bubble := Art.wobble_rrect(body, 26.0, 2.6, 4.1, 18.0)
	draw_colored_polygon(bubble, PAPER)
	var closing := bubble.duplicate()
	closing.append(bubble[0])
	draw_polyline(closing, INK, 2.6, true)

	if has_portrait:
		_draw_portrait()


func _draw_portrait() -> void:
	var frame := Art.wobble_rrect(FRAME, 10.0, 1.6, 11.3, 14.0)
	draw_colored_polygon(frame, Color(0.99, 0.97, 0.92, 1.0))
	draw_texture_rect_region(_portrait, FRAME.grow(-7.0),
			Rect2(0.0, 0.0, float(_portrait.get_width()), float(_portrait.get_height())))
	var closing := frame.duplicate()
	closing.append(frame[0])
	draw_polyline(closing, INK, 2.6, true)
