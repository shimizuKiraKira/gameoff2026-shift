extends Node
## 第二小关「西瓜的凉」+ 字幕点击推进 回归探针（开发用）：
##   godot --path . --resolution 1280x720 res://tools/basket_probe.tscn
##
## 验的是「字幕不再自己跑掉」这条新规则：
##   1. 配置表 1.2 没有开场白：进关屏幕上不该有任何字幕在等点击
##   2. 逐字还没打完时点一下 = 立刻补全，但**不换句**
##   3. 同一帧连点 5 下只算一次，不会一口气跳过多段 / 提前切关
##   4. 只有最后一段被点掉之后才切关
##   5. 顺带保留：落点在糖糖右手、对话框逐字出现、西瓜交互完成
##   6. 选错书本 / 老花镜：出的是「奶奶」的人物对话框（只有左上名牌，
##      右下角的小勾已移除，并且断言它不再出现），中英文都对、说完不自动消失，
##      点一下才收 —— 不是底部旁白
##
## 这个探针**故意不开** set_dialogue_auto_advance —— 全部用真实鼠标事件推进。
## 出图：docs/shots/basket_scene.png / basket_miss.png / basket_dialogue.png

const SHOT := "res://docs/shots/"
const WATERMELON := Vector2(360.0, 175.0)
## 三件东西的世界坐标（交互节点在 640,200，Item 本地 y=-25、间距 280）
const NOTEBOOK := Vector2(640.0, 175.0)
const GLASSES := Vector2(920.0, 175.0)
const MISS_BOOK_ZH := "写不完就算啦，没必要吃呀"
const MISS_BOOK_EN := "If you can't finish writing, that's all right. You don't need to eat it."
const MISS_GLASS_ZH := "呵呵，孩子，这个可不能吃呀！"
const MISS_GLASS_EN := "Oh, honey, that's not for eating!"
## 选对西瓜之后糖糖说的那一句（配置表 1.2）
const OK_WATERMELON_ZH := "冰冰凉凉的！"
## 糖糖两只手中间那一点的世界坐标（西瓜最终托在这里），用来防落点漂回盆里或单只手上
const PALM_POINT := Vector2(660.0, 545.0)
## 点画面右上角空白：字幕推进器会吞掉这个左键，交互收不到
const TAP := Vector2(1180.0, 100.0)
## 大于 DialogueGate.CLICK_COOLDOWN_MS，保证每次点击都被接受
const TAP_GAP := 0.32

var _fail: int = 0
var _gate: Node = null
var _bubble: Node = null
var _label: Label = null


func _ready() -> void:
	await LevelDirector.ensure_ready()
	# 冷启动直接 start_game 会偶发撞上初始化尾巴里的 clear_narration，等半拍
	await get_tree().create_timer(0.5).timeout
	GameGlobal.wipe_save()
	Loc.set_language("zh")
	_gate = get_tree().root.get_node_or_null("DialogueGate")
	_bubble = get_tree().root.get_node_or_null("DialogueBubble")
	if _bubble != null:
		_label = _bubble.get_node_or_null("Root/Bubble/Text") as Label
	if _gate == null or _label == null:
		print("  FAIL  找不到字幕推进器或对话框文字节点")
		_fail += 1
		_finish()
		return

	await LevelDirector.start_game(&"memory_01", 1)
	# 配置表 1.2 没有开场白：进关那一刻屏幕上不该有任何字幕在等点击
	await _settle(1.2)
	if bool(_gate.get("is_active")):
		_fail += 1
		print("  FAIL  进关就有字幕在等点击（配置表 1.2 没有开场白）")
	await _shot("basket_scene.png")

	# ---- 1. 选错：奶奶的话（人物对话框），不是旁白 ----------------------
	await _check_miss(NOTEBOOK, MISS_BOOK_ZH, MISS_BOOK_EN, "书本", "basket_miss.png")
	await _check_miss(GLASSES, MISS_GLASS_ZH, MISS_GLASS_EN, "老花镜", "")
	# 配置表里没有「错两次」的安抚句，这里不再等那段自动提示
	await _settle(0.6)

	# ---- 4. 落点与拖拽 ---------------------------------------------------
	var it: Node = LevelDirector.get("_interacts").get(&"mem01_basket")
	if it == null:
		_fail += 1
		print("  FAIL  没找到西瓜关的交互")
		_finish()
		return
	var palm: Vector2 = it.call("drop_point")
	if palm.distance_to(PALM_POINT) <= 40.0 and absf(palm.x - 640.0) <= 60.0:
		print("  PASS  落点在糖糖两手之间 ", palm)
	else:
		_fail += 1
		print("  FAIL  落点不在两手之间: ", palm)

	await _drag(WATERMELON, palm)

	# ---- 5. 糖糖那句：同帧连点 5 下不能跳段 / 不能切关 --------------------
	if not await _wait_gate(5.0):
		_fail += 1
		print("  FAIL  糖糖那句没有进入点击等待")
		_finish()
		return
	if not await _wait_revealing(3.0):
		_fail += 1
		print("  FAIL  没抓到糖糖那句的逐字阶段")
	var grandma := _label.text
	if grandma == OK_WATERMELON_ZH:
		print("  PASS  选对西瓜说的是糖糖那句：", grandma)
	else:
		_fail += 1
		print("  FAIL  选对西瓜的台词不是配置表 1.2 那句：", grandma)
	for i in range(5):
		_click(TAP)             # 故意不 await：五下全在同一帧
	await _settle(0.35)
	if _label.text == grandma and bool(_gate.get("is_active")) \
			and _current_key() == "memory_01":
		print("  PASS  同帧连点 5 下只算一次，没有跳段 / 提前切关")
	else:
		_fail += 1
		print("  FAIL  连点误跳：text=", _label.text, " active=", _gate.get("is_active"),
				" level=", _current_key())
	await _shot("basket_dialogue.png")

	# ---- 6. 正常节奏点完，最后一段之后才切关 -----------------------------
	var before := _current_key()
	var seen: Array = []
	for i in range(10):
		if not bool(_gate.get("is_active")):
			break
		var txt := _label.text
		if not txt.is_empty() and (seen.is_empty() or seen[-1] != txt):
			seen.append(txt)
		if _current_key() != before:
			_fail += 1
			print("  FAIL  字幕还没点完就切关了")
			break
		_click(TAP)
		await _settle(TAP_GAP)

	if seen.size() >= 1:
		print("  PASS  看到糖糖那句：", seen)
	else:
		_fail += 1
		print("  FAIL  没有看到完成台词：", seen)

	if not bool(_gate.get("is_active")) and _current_key() == before:
		# 最后一段点掉 -> finish -> settle 0.8 -> 转场，给它一点时间
		await _settle(3.0)
	if _current_key() != before:
		print("  PASS  最后一段被点掉之后才切到下一关（", before, " → ", _current_key(), "）")
	else:
		_fail += 1
		print("  FAIL  点完最后一段仍没切关：", _current_key())

	if GameGlobal.is_interact_done(&"mem01_basket", 1):
		print("  PASS  西瓜交互记为已完成")
	else:
		_fail += 1
		print("  FAIL  西瓜交互没有完成")

	_finish()


# ---------------------------------------------------------------- 工具

## 选错一件东西：断言「奶奶的人物对话框」而不是旁白
func _check_miss(pos: Vector2, zh: String, en: String, what: String, shot: String) -> void:
	_click(pos)                       # 选错是点一下，不是拖拽
	if not await _wait_gate(4.0):
		_fail += 1
		print("  FAIL  选", what, "没有弹出奶奶的对话框")
		return

	# 逐字阶段点一下补全，后面的断言都基于完整文本
	if await _wait_revealing(2.0):
		_click(TAP)
		await _settle(0.12)
	var t := 0.0
	while t < 2.0 and _label.visible_characters < _label.text.length():
		await _settle(0.05)
		t += 0.05

	var tag: Control = _bubble.get("tag")
	var who: Label = _bubble.get("who")
	var ok_zh: bool = _label.text == zh
	# 人物对话框：只挂左上名牌「奶奶」；右下角那个小勾已经去掉了，别再长回来
	var ok_ui: bool = tag != null and tag.visible \
			and who != null and who.text == "奶奶" \
			and _bubble.get_node_or_null("Root/NextMark") == null

	# 英语也要跟着切换：验证 strings.json 的 en 列 + 对话框订阅语言信号
	Loc.set_language("en")
	await _settle(0.12)
	var ok_en: bool = _label.text == en and who != null and who.text == "Grandma"
	Loc.set_language("zh")
	await _settle(0.12)

	if not shot.is_empty():
		await _shot(shot)

	# 说完不自动消失、也不自动切关
	var held := _label.text
	await _settle(4.0)
	var ok_hold: bool = _label.text == held and bool(_gate.get("is_active")) \
			and _current_key() == "memory_01"

	if ok_zh and ok_ui and ok_en and ok_hold:
		print("  PASS  选", what, " → 奶奶对话框（名牌；右下小勾已移除）、中英双语、4 秒不自动消失")
	else:
		_fail += 1
		print("  FAIL  选", what, "：zh=", ok_zh, " ui=", ok_ui, " en=", ok_en,
				" hold=", ok_hold, " text=", _label.text)

	# 点一下才收；若被冷却挡了就按节奏再点
	for i in range(3):
		if not bool(_gate.get("is_active")):
			break
		_click(TAP)
		await _settle(TAP_GAP)
	if bool(_gate.get("is_active")):
		_fail += 1
		print("  FAIL  选", what, "的提示点不掉")


func _current_key() -> String:
	var d: Resource = LevelDirector.get("_current_data")
	return String(d.get("level_key")) if d != null else ""


func _wait_gate(timeout: float) -> bool:
	var t := 0.0
	while t < timeout:
		if _gate != null and bool(_gate.get("is_active")):
			return true
		await get_tree().create_timer(0.05).timeout
		t += 0.05
	return false


## 等到「字幕正在逐字、还没打完」的那一小段窗口
func _wait_revealing(timeout: float) -> bool:
	var t := 0.0
	while t < timeout:
		var n := _label.text.length()
		var vc := _label.visible_characters
		if n > 0 and vc >= 0 and vc < n:
			return true
		await get_tree().create_timer(0.02).timeout
		t += 0.02
	return false


## 按节奏点，直到这一串字幕被点完（给开场白收尾用）
func _drain(max_taps: int) -> void:
	for i in range(max_taps):
		if not bool(_gate.get("is_active")):
			return
		_click(TAP)
		await _settle(TAP_GAP)


func _settle(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func _move(pos: Vector2) -> void:
	var m := InputEventMouseMotion.new()
	m.position = pos
	m.global_position = pos
	get_viewport().push_input(m, true)


func _click(pos: Vector2) -> void:
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.position = pos
	down.global_position = pos
	down.pressed = true
	get_viewport().push_input(down, true)
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.position = pos
	up.global_position = pos
	up.pressed = false
	get_viewport().push_input(up, true)


## 和 playtest 一样走真实的鼠标事件，别绕过命中判定
func _drag(from: Vector2, to: Vector2) -> void:
	_move(from)
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.position = from
	down.global_position = from
	down.pressed = true
	get_viewport().push_input(down, true)
	for i in range(1, 9):
		_move(from.lerp(to, float(i) / 8.0))
		await get_tree().process_frame
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.position = to
	up.global_position = to
	up.pressed = false
	get_viewport().push_input(up, true)


func _shot(name: String) -> void:
	await get_tree().process_frame
	RenderingServer.force_draw(true, 1.0 / 60.0)
	var img := get_viewport().get_texture().get_image()
	img.save_png(SHOT + name)
	print("  shot -> ", SHOT + name)


func _finish() -> void:
	print("")
	print("================ 结果 ================")
	if _fail == 0:
		print("西瓜关 / 字幕推进全部通过。")
	else:
		print("失败 ", _fail, " 条")
	get_tree().quit(0 if _fail == 0 else 1)
