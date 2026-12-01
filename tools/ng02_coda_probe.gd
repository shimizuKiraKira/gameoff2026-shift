extends Node
## 二周目第二关「关底」回归探针（开发用，非 headless 才出图）。
##
##   godot --path . --resolution 1280x720 res://tools/ng02_coda_probe.tscn -- --tag=coda
##
## 只跑关底那一幕（四个交互全标完成 → 直接摆到 Final → _coda(true)）：
##   g1_top    手 + 胳膊顶端贴死画框上沿（无白缝）
##   g2_move   手开始向右上抽、边走边淡的第 1 帧
##   g3_mid    抽到一半（位置已偏移、透明度已降）
##   g4_gone   手彻底消失之后的画面
## --swapcheck 另出 s1_rest / s2_swapped：同一 transform 下停手稿与起手稿的对照帧
## 断言：素材顶边 = 32（压在框条下 2px）；淡出结束后 position 偏移 = HAND_WITHDRAW_OFFSET。

const LEVEL_KEY := &"ng_02_fall"

var _entry: Node = null
var _tag := "coda"
var _fails := 0
## --chain：医生那句之后不收工，继续验 办公室 → 护士站（含拖卡）→ 第三关
var _chain := false
## --lang=en：整条链走英文
var _lang := "zh"
## --swapcheck：额外出一组「停手稿 / 起手稿」同 transform 对照帧（s1_rest / s2_swapped）
var _swapcheck := false
## 手在场景里的原位（淡出前），收尾位移以它为基准
var _p_home: Vector2 = Vector2.ZERO


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			_tag = a.substr(6)
		elif a == "--chain":
			_chain = true
		elif a == "--swapcheck":
			_swapcheck = true
		elif a.begins_with("--lang="):
			_lang = a.substr(7)

	LevelDirector.set_dialogue_auto_advance(true)
	await LevelDirector.ensure_ready()
	Loc.set_language(_lang)

	GameGlobal.wipe_save()
	GameGlobal._data["cleared_run_1"] = true
	GameGlobal._data["next_run"] = 2
	GameGlobal.begin_new_dream()
	GameGlobal._data["completed_ng"] = {
		"ng02a_machine": true, "ng02a_nurse": true,
	}
	GameGlobal.save_game()

	LevelDirector.start_game(LEVEL_KEY, 2)
	for i in range(300):
		await get_tree().process_frame
		_entry = LevelDirector.get("_current_entry")
		if _entry != null:
			break
	if _entry == null:
		_fail("关卡没装进来")
		return
	await get_tree().create_timer(0.8, false).timeout

	# 存档只标到护士（再往后整关会被跳过），这里把画面直接摆到 Final 再走关底
	var stage := _entry.get_node_or_null("Stage")
	if stage == null:
		_fail("找不到 Stage")
		return
	stage.call("_show_only", _entry.get_node("Acts/Final"))
	var black := _entry.get_node("BlackoutLayer/Black") as ColorRect
	black.color.a = 0.0

	var hand := _entry.get_node("Acts/Final/LeftCell/DadHand") as Sprite2D
	if hand == null:
		_fail("找不到 Acts/Final/LeftCell/DadHand")
		return
	_p_home = hand.global_position
	await _shot("g1_top")
	print("[g] hand pos=%s scale=%.2f 顶边 y=%.1f（原点在画框上方，顶带会盖住袖口）" % [
		hand.global_position, hand.scale.y,
		hand.global_position.y])
	# 12-01 三次校准：接触判定只用「左侧较短、未画完的那根手指」——
	# 手素材 IMG_2733 该指最低像素 y≈351（x≈34..52）；右侧较长下勾那根到 y≈430，不作依据。
	# 床底图 IMG_2737 前侧床栏横杆上沿 y≈355。
	# 相切条件：hand.y + 351*hand.scale.y == LeftBg.y + 355*LeftBg.scale.y
	#        = 34 + 355*0.8986 = 353.0  →  hand.y ≈ -47.1
	var bg := _entry.get_node("Acts/Final/LeftBg") as Sprite2D
	var finger_bottom := hand.global_position.y + 351.0 * hand.scale.y
	var rail_top := bg.position.y + 355.0 * bg.scale.y
	# 「严丝合缝」= 指底要压进栏线 1~4px：alpha 底边正好相切时，抗锯齿会留一条 1~2px 的灰缝，
	# 所以必须微微压进去，才看不出「悬空」。（用户 12-01 18:32 定稿）
	var sink := finger_bottom - rail_top
	_check(sink >= 1.0 and sink <= 5.0,
			"短手指压进床栏线 1~5px 无白缝（指底 %.1f / 栏顶 %.1f，压入 %.1f）" % [finger_bottom, rail_top, sink])
	_check(absf(hand.scale.x - 1.166) < 0.01 and absf(hand.scale.y - 1.14) < 0.01,
			"手相对床的缩放（实际 %s）" % str(hand.scale))

	# ---- 换稿对照（--swapcheck）：停手稿 vs 起手稿，transform 完全不动
	# 两张同画布 397×447，只有左指尖不同（x20..53 / y337..403）。这里不跑 tween，
	# 只把贴图原地换一次，出 s1/s2 两张让离线脚本做逐像素 diff —— 差异必须只落在那根手指上。
	if _swapcheck:
		var rest_tex := hand.texture
		var t_rest := hand.position
		var s_rest := hand.scale
		await _shot("s1_rest")
		hand.texture = load("res://assets/art/n_office_stage2/交互六/IMG_2733_lift.PNG")
		await _shot("s2_swapped")
		print("[g] 换稿对照 pos=%s scale=%s（换前 %s / %s）" % [
			hand.position, hand.scale, t_rest, s_rest])
		_check(hand.position == t_rest and hand.scale == s_rest,
				"换稿前后位置/缩放完全一致")
		hand.texture = rest_tex

	# ---- 走关底（instant：不压黑重播），重点看手怎么走
	stage.call("_coda", true)

	# ---- 等手开始抽走：轮询 modulate.a 掉下 1.0
	var t := 0.0
	while t < 40.0 and hand.modulate.a > 0.995:
		await get_tree().create_timer(0.05, false).timeout
		t += 0.05
	if hand.modulate.a > 0.995:
		_fail("等不到手抽走（%.1fs）" % t)
		return
	print("[g] 手开始抽走 @%.1fs，贴图=%s" % [t, hand.texture.resource_path.get_file()])
	_check(hand.texture.resource_path.ends_with("IMG_2733_lift.PNG"),
			"抽走时用的是补全稿（%s）" % hand.texture.resource_path.get_file())
	await _shot("g2_move")
	var p0 := hand.global_position
	await get_tree().create_timer(0.9, false).timeout
	await _shot("g3_mid")
	print("[g] 中段 pos=%s a=%.2f" % [hand.global_position, hand.modulate.a])
	_check(hand.global_position.x > p0.x + 6.0 and hand.global_position.y < p0.y - 6.0,
			"手在向右上移动（Δ=%s）" % str(hand.global_position - p0))
	_check(hand.modulate.a < 0.95, "同时已经在淡出（a=%.2f）" % hand.modulate.a)

	# ---- 等它化干净
	t = 0.0
	while t < 6.0 and hand.modulate.a > 0.01:
		await get_tree().create_timer(0.05, false).timeout
		t += 0.05
	await get_tree().create_timer(0.35, false).timeout
	await _shot("g4_gone")
	var off := hand.global_position - _p_home
	print("[g] 收尾 pos=%s offset=%s a=%.2f" % [hand.global_position, off, hand.modulate.a])
	_check(not hand.visible, "手已经收掉（visible=false）")
	_check(absf(off.x - 78.0) < 2.0 and absf(off.y + 58.0) < 2.0,
			"位移等于 HAND_WITHDRAW_OFFSET (+78,-58)，实际 %s" % str(off))

	# ---- 策划表 82 行：医生在门口叫住爸爸（手收走、叹完气之后）
	# 关掉自动推进，让这句停在屏幕上，好拍清楚
	LevelDirector.set_dialogue_auto_advance(false)
	await get_tree().create_timer(2.6, false).timeout
	await _shot("g5_doctor")

	if _chain:
		await _run_chain()

	print("[g] %s fail=%d" % ["OK" if _fails == 0 else "FAILED", _fails])
	GameGlobal.restore_wiped_backup()
	get_tree().quit(1 if _fails > 0 else 0)


# ---------------------------------------------------------------- 整链回归
## NG2 关底 → 办公室 → 护士站（自己把卡拖了）→ NG3。
## 上一版探针只分别跑单场景 --flow，这一支才真的把三关串起来。
func _run_chain() -> void:
	# 医生那句是在 auto=false 时开的会话；中途把 auto 改 true 不会补起自动循环，
	# 所以这里手动走一次门控的「已完整 → 推进」分支，后面的会话才吃 auto。
	LevelDirector.set_dialogue_auto_advance(true)
	# 英文台词比中文长，拍 g5 那 2.6s 可能还没打完（甚至还在 delay_before 里）：
	# 第一下只补全，第二下才推进；这里按门控状态补点几下，而不是假定一次就够。
	var gate := LevelDirector.dialogue_gate()
	for i in range(20):
		if not bool(gate.get("is_active")):
			break
		gate.call("_on_click")
		await get_tree().create_timer(0.25, false).timeout

	var office := await _await_level(&"ng_02b_office", 90.0)
	_check(office != null, "NG2 关底 → 医生办公室")
	if office == null:
		return
	await _shot("chain_1_office")

	var nurse := await _await_level(&"ng_02c_nurse", 150.0)
	_check(nurse != null, "办公室 → 护士站")
	if nurse == null:
		return
	await _shot("chain_2_nurse")
	await _pay_at_nurse(nurse)

	var ng3 := await _await_level(&"ng_03_rescue", 90.0)
	_check(ng3 != null, "护士站 → 第三关 ng_03_rescue")
	if ng3 != null:
		await _shot("chain_3_ng3")


func _await_level(key: StringName, timeout: float) -> Node:
	var t := 0.0
	while t < timeout:
		await get_tree().create_timer(0.1, false).timeout
		t += 0.1
		var data: Variant = LevelDirector.get("_current_data")
		if data == null or String(data.level_key) != String(key):
			continue
		var e: Node = LevelDirector.get("_current_entry")
		if e != null:
			await get_tree().create_timer(0.3, false).timeout
			print("[g] chain: 到达 %s @%.1fs" % [key, t])
			return e
	printerr("[g] FAIL 等不到 %s（%.1fs）" % [key, timeout])
	_fails += 1
	return null


## 护士站的交互不在存档表里，探针得自己喂合成事件把流程推过去
func _pay_at_nurse(nurse: Node) -> void:
	var wallet := nurse.get_node_or_null("Page/Props/Wallet") as Node2D
	var card := nurse.get_node_or_null("Page/Props/Card") as Node2D
	if wallet == null or card == null:
		_check(false, "护士站钱包/银行卡节点存在")
		return
	var t := 0.0
	while t < 90.0 and not bool(wallet.get("visible")):
		await get_tree().create_timer(0.1, false).timeout
		t += 0.1
	_check(bool(wallet.get("visible")), "六句之后钱包出现")
	if not bool(wallet.get("visible")):
		return
	# _show_wallet() 先把 visible 置 true 再淡入 0.55s，_begin 要等它 await 完
	# 才走到 await card_taken；这 0.8s 内点掉的话信号发出来没人接，必须等。
	await get_tree().create_timer(0.8, false).timeout
	var wc := wallet.position + Vector2(27.0, 78.0) + Vector2(304.0, 225.0) * 0.5
	_mouse(nurse, wc, true)
	await get_tree().process_frame
	_mouse(nurse, wc, false)
	await get_tree().create_timer(0.9, false).timeout
	_check(bool(card.get("visible")), "点钱包 → 银行卡抽出")
	if not bool(card.get("visible")):
		return
	var cc := card.position + Vector2(41.0, 47.0) + Vector2(211.0, 147.0) * 0.5
	var glass := Vector2(456.0 + 366.0 * 0.5, 327.0 + 212.0 * 0.5)
	_mouse(nurse, cc, true)
	await get_tree().create_timer(0.1, false).timeout
	_move(nurse, glass)
	await get_tree().create_timer(0.2, false).timeout
	_check(bool(nurse.get("_dragging")), "按住卡拖到玻璃洞")
	_mouse(nurse, glass, false)


func _mouse(target: Node, p: Vector2, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	e.position = p
	e.global_position = p
	target.call("_unhandled_input", e)


func _move(target: Node, p: Vector2) -> void:
	var m := InputEventMouseMotion.new()
	m.position = p
	m.global_position = p
	target.call("_unhandled_input", m)


func _check(ok: bool, what: String) -> void:
	if ok:
		print("[g] OK   ", what)
	else:
		_fails += 1
		printerr("[g] FAIL ", what)


func _shot(what: String) -> void:
	await get_tree().process_frame
	RenderingServer.force_draw()
	var img := get_viewport().get_texture().get_image()
	if img == null:
		print("[g] headless，跳过 ", what)
		return
	if img.get_width() != 1280 or img.get_height() != 720:
		img.resize(1280, 720, Image.INTERPOLATE_BILINEAR)
	var path := "res://docs/shots/ng02%s_%s.png" % [_tag, what]
	img.save_png(path)
	print("[g] shot -> ", path)


func _fail(msg: String) -> void:
	printerr("[g] FAIL: " + msg)
	GameGlobal.restore_wiped_backup()
	get_tree().quit(1)
