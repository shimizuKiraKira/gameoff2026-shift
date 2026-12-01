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
## 断言：素材顶边 = 32（压在框条下 2px）；淡出结束后 position 偏移 = HAND_WITHDRAW_OFFSET。

const LEVEL_KEY := &"ng_02_fall"

var _entry: Node = null
var _tag := "coda"
var _fails := 0
## 手在场景里的原位（淡出前），收尾位移以它为基准
var _p_home: Vector2 = Vector2.ZERO


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			_tag = a.substr(6)

	LevelDirector.set_dialogue_auto_advance(true)
	await LevelDirector.ensure_ready()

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
	print("[g] hand pos=%s scale=%.2f 顶边 y=%.1f（左格洞口上沿 34）" % [
		hand.global_position, hand.scale.y,
		hand.global_position.y])
	_check(hand.global_position.y <= 34.0 and hand.global_position.y >= 26.0,
			"素材顶边压在画框条上（y=%.1f，应 26~34）" % hand.global_position.y)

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
	print("[g] 手开始抽走 @%.1fs" % t)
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

	print("[g] %s fail=%d" % ["OK" if _fails == 0 else "FAILED", _fails])
	GameGlobal.restore_wiped_backup()
	get_tree().quit(1 if _fails > 0 else 0)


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
