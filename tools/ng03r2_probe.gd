extends Node
## 二周目第三关三轮抢救整段探针（开发用，非 headless 才出图）。
##   godot --path . --resolution 1280x720 res://tools/ng03r2_probe.tscn -- --tag=all
##
## 一路跑到关底：第一轮 3 件 → 组合2 +「妈妈在」→ 第二轮 5 件 → 组合3 →
## 第三轮 6 件（含三张台词框）→ R3.4 文字弹窗 + 推白 → finish。
## 关键帧落在 docs/shots/ng03r2_*.png。

var _entry: Node = null
var _tag := "all"
var _mode := "all"
## 第三轮全程的呼吸相位倍速采样（后台协程每 0.25s 记一点，关底验「越到后面越快」）
var _speed_samples: Array[float] = []


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			_tag = a.substr(6)
		elif a.begins_with("--mode="):
			_mode = a.substr(7)
	LevelDirector.set_dialogue_auto_advance(true)
	Engine.time_scale = 1.0
	await LevelDirector.ensure_ready()

	GameGlobal.wipe_save()
	GameGlobal._data["cleared_run_1"] = true
	GameGlobal._data["next_run"] = 2
	GameGlobal.begin_new_dream()
	GameGlobal.save_game()

	LevelDirector.start_game(&"ng_03_rescue", 2)
	await _wait_level()
	print("[ng03r2] entry=", _entry.name)

	var rescue: Node = await _until_unlocked(&"ng03v2_rescue_1")
	if rescue == null:
		_fail("没解锁")
		return
	if _mode == "reset":
		var ok := await _check_reset_music(rescue)
		_restore_save_backup()
		get_tree().quit(0 if ok else 1)
		return

	# ---- 第一轮 ----
	await _settle(5.6)
	await _capture("ng03r2_%s_r1_start" % _tag)
	await _solve_round(1)
	await _settle(0.6)
	await _capture("ng03r2_%s_r1_done" % _tag)
	_log("r1_done")

	# ---- 第二轮 ----
	if not await _wait_round(2, 25.0):
		_fail("第二轮没开始")
		return
	await _settle(0.6)
	await _capture("ng03r2_%s_r2_start" % _tag)
	await _solve_round(2)
	# 第二轮信息弹窗：药瓶后 1 张 + 两个对号后 1 张 + 五件全做完后 1 张，必须正好 3 张
	var sh := _entry.get_node_or_null("Interacts/Rescue1/Shouts")
	var info_seen: Array = sh.call("info_log") if sh != null else []
	if info_seen.size() != 3:
		_fail("第二轮信息弹窗应为 3 张，实为 %d（%s）" % [info_seen.size(), info_seen])
	else:
		print("[ng03r2] 第二轮信息弹窗 = 3（", info_seen, "）")
	await _settle(0.4)
	await _capture("ng03r2_%s_r2_drip_pen" % _tag)
	_log("r2_done")

	# ---- R3 前那段「弥留白雾」的呼吸（用户 2026-12-01）----
	if not await _check_breath():
		_fail("白雾呼吸不合格")
		return
	_log("breath_done")

	# ---- 第三轮 ----
	if not await _wait_round(3, 40.0):
		_fail("第三轮没开始")
		return
	await _settle(0.6)
	await _capture("ng03r2_%s_r3_start" % _tag)
	await _solve_round(3)
	await _settle(0.8)
	await _capture("ng03r2_%s_r3_dialogs" % _tag)
	# 第三轮都进行到这儿了，白雾必须还在呼吸（用户 2026-12-01）
	var stage_now: Node = _entry.get_node_or_null("Stage")
	if stage_now != null and not bool(stage_now.get("_breath_on")):
		_fail("第三轮中途呼吸停了")
		return
	_log("r3_done")

	# ---- R3.4：15 张（五件各 3 张）→ 重拍 → 再砸 20 张 = 35 张铺满；不推白，直接黑转场 ----
	await _wait_until(func() -> bool: return _dialog_count() >= 35, 40.0)
	await _settle(0.5)
	await _capture("ng03r2_%s_r34_popups" % _tag)
	print("[ng03r2] 台词弹窗 = %d（应为 35）" % _dialog_count())
	print("[ng03r2] whiteout = %.2f（应为 0，直黑转场）" % _white())
	await _wait_solved(&"ng03v2_rescue_1", 25.0)
	if not _check_r3_speed():
		_fail("第三轮呼吸没有越到后面越快")
		return

	_restore_save_backup()
	print("[ng03r2] DONE")
	get_tree().quit(0)


# ---------------------------------------------------------------- 驱动

func _solve_round(r: int) -> void:
	var r1: Node = _entry.get_node("Interacts/Rescue1")
	# 弹窗要等音乐真正响了才出现（第二三首有 1.875s 静音前奏）——先等它
	var cart_popup: Node2D = r1.get_node("PopupCart")
	if not await _wait_until(func() -> bool: return cart_popup.visible, 12.0):
		print("[ng03r2] round %d 弹窗没出现（音乐前奏等待超时）" % r)
	# 1 推车（第二轮有陷阱：第一次推到位 → 弹错误框 + 车弹回原点 → 叉掉 → 重推）
	var cart: Node2D = r1.get_node("PopupCart/Cart")
	var cart_err: Node2D = r1.get_node_or_null("CartError")
	await _drag_hold(cart.global_position, cart.global_position + Vector2(520, 0), 22)
	await _settle(1.9)   # 车以 88px/s 顶过去的，松手后还要滑完剩下的行程
	if r == 2 and cart_err != null:
		if not await _wait_until(func() -> bool: return cart_err.visible, 3.0):
			_fail("第二轮推到头没弹错误框")
		print("[ng03r2] r2 cart trap: 弹框=%s 车位=%.1f (home≈%.1f)" % [
				cart_err.visible, cart.position.x, float(r1.get("_cart_home").x)])
		await _capture("ng03r2_%s_r2_carterr" % _tag)
		# 框开着推车应无效（先验证一下），然后叉掉
		var cross: Node2D = r1.get_node("CartError/Cross")
		await _drag_hold(cart.global_position, cart.global_position + Vector2(520, 0), 10)
		await _settle(0.4)
		if cart.position.x > float(r1.get("_cart_home").x) + 8.0:
			_fail("黑框开着居然还能把车推走")
		await _click(cross.global_position)
		await _settle(0.4)
		if cart_err.visible:
			_fail("点叉之后黑框还看得见")
		# 重推一次，这次应该真的收掉
		await _drag_hold(cart.global_position, cart.global_position + Vector2(520, 0), 22)
		await _settle(1.9)
	# 2 药瓶（第一轮应看到箭头 + 虚线圈；第二、三轮应什么提示都没有）
	await _capture("ng03r2_%s_r%d_bottles" % [_tag, r])
	var a: Node2D = r1.get_node("PopupBottles/BottleA")
	var b: Node2D = r1.get_node("PopupBottles/BottleB")
	var bot_err: Node2D = r1.get_node_or_null("BottleError")
	if r == 2 and bot_err != null:
		# 第二轮陷阱：左瓶第一次点不开，弹错误框；叉掉后再点一次才掰开
		await _click(a.global_position)
		if not await _wait_until(func() -> bool: return bot_err.visible, 3.0):
			_fail("r2 左瓶第一次点击没弹错误框")
		await _settle(0.2)
		# 框开着时再点瓶子应完全无效
		await _click(a.global_position)
		await _settle(0.2)
		if bool(r1.get("_a_done")):
			_fail("r2 黑框开着左瓶还能掰开")
		await _capture("ng03r2_%s_r%d_boterr" % [_tag, r])
		var bcross: Node2D = r1.get_node("BottleError/Cross")
		await _click(bcross.global_position)
		await _settle(0.35)
		if bot_err.visible:
			_fail("r2 点叉之后药瓶黑框还看得见")
	await _click(a.global_position)
	await _settle(0.25)
	await _click(b.global_position)
	await _settle(0.4)
	# 3 注射（向上推：拖活塞杆，针筒固定；中间针已删除，只推左右两根）
	# 陷阱：R1 右针 / R3 左针，推到一半弹「错误」+ 针管弹回，叉掉后重推一次
	await _capture("ng03r2_%s_r%d_syringe" % [_tag, r])
	var pl: Node2D = r1.get_node("PopupSyringe/Plunger")
	var pl3: Node2D = r1.get_node("PopupSyringe/Plunger3")
	var axis := Vector2(0.7132, -0.7010)
	var syr_err: Node2D = r1.get_node_or_null("SyringeError")
	var trap_unit: int = 2 if r == 1 else (0 if r == 3 else -1)
	var trap_node: Node2D = pl3 if r == 1 else (pl if r == 3 else null)
	if trap_node != null and syr_err != null:
		# 第一次拖：推进度刚过一半就会被拦下
		await _drag_hold(trap_node.global_position, trap_node.global_position + axis * 260.0, 20)
		if not await _wait_until(func() -> bool: return syr_err.visible, 3.0):
			_fail("r%d 针管推到一半没弹错误框" % r)
		await _settle(0.45)   # 等针管弹回动画走完
		var tt: float = float(r1.call("_syringe_t", trap_unit))
		print("[ng03r2] r%d syr trap: 弹框=%s 进度=%.2f (应≈0)" % [r, syr_err.visible, tt])
		if tt > 0.05:
			_fail("r%d 针管没弹回原位" % r)
		await _capture("ng03r2_%s_r%d_syrerr" % [_tag, r])
		# 框开着时推针管应完全无效
		await _drag_hold(trap_node.global_position, trap_node.global_position + axis * 260.0, 10)
		await _settle(0.3)
		if float(r1.call("_syringe_t", trap_unit)) > 0.05:
			_fail("r%d 黑框开着针管还能推动" % r)
		# 叉掉框，重新推一次才算收
		var scross: Node2D = r1.get_node("SyringeError/Cross")
		await _click(scross.global_position)
		await _settle(0.35)
		if syr_err.visible:
			_fail("r%d 点叉之后针管黑框还看得见" % r)
		await _drag_hold(trap_node.global_position, trap_node.global_position + axis * 260.0, 20)
		await _settle(0.35)
	# 左针（unit 0；r3 已在陷阱段推完）
	if r != 3:
		await _drag_hold(pl.global_position, pl.global_position + axis * 260.0, 20)
		await _settle(0.3)
	# 右针（unit 2；r1 已在陷阱段推完）
	if r != 1:
		await _drag_hold(pl3.global_position, pl3.global_position + axis * 260.0, 20)
		await _settle(0.5)
	print("[ng03r2] plunger=%s/%s middle_vis=%s done=%s/%s/%s phase=%s" % [
		pl.global_position, pl3.global_position,
		r1.get_node("PopupSyringe/Plunger2").visible,
		r1.get("_syr_done"), r1.get("_syr_done2"), r1.get("_syr_done3"),
		r1.get("_phase")])
	if r < 2:
		return
	# 4 输液：滚轮夹从滴壶旁往下拖
	# 第三轮陷阱：拉到一半弹「错误」+ 夹子弹回壶脖；叉掉后从头拉到底才算收
	var clamp: Node2D = r1.get_node("PopupDrip/Clamp")
	var daxis := Vector2(0.42, 0.91)
	var cp: Vector2 = clamp.global_position
	var drip_err: Node2D = r1.get_node_or_null("DripError")
	if r == 3 and drip_err != null:
		await _drag_hold(cp, cp + daxis * 190.0, 20)
		if not await _wait_until(func() -> bool: return drip_err.visible, 3.0):
			_fail("r3 滚轮夹拉到一半没弹错误框")
		await _settle(0.45)   # 等弹回动画走完
		var dt: float = float(r1.get("_drip_t"))
		print("[ng03r2] r3 drip trap: 弹框=%s 进度=%.2f (应≈0)" % [drip_err.visible, dt])
		if dt > 0.05:
			_fail("r3 滚轮夹没弹回壶脖")
		await _capture("ng03r2_%s_r%d_driperr" % [_tag, r])
		# 框开着时拉夹子应完全无效
		await _drag_hold(clamp.global_position, clamp.global_position + daxis * 190.0, 10)
		await _settle(0.3)
		if float(r1.get("_drip_t")) > 0.05:
			_fail("r3 黑框开着滚轮夹还能拉")
		var dcross: Node2D = r1.get_node("DripError/Cross")
		await _click(dcross.global_position)
		await _settle(0.35)
		if drip_err.visible:
			_fail("r3 点叉之后滴管黑框还看得见")
		await _drag_hold(clamp.global_position, clamp.global_position + daxis * 190.0, 20)
		await _settle(0.3)
	else:
		await _drag_hold(cp, cp + daxis * 190.0, 20)
		await _settle(0.3)
	print("[ng03r2] drip: popup_vis=%s from=%s to=%s t=%s done=%s phase=%s" % [
		"1" if r1.get_node("PopupDrip").visible else "0", cp,
		clamp.global_position, r1.get("_drip_t"), r1.get("_drip_done"), r1.get("_phase")])
	# 5 记录：笔拖到两个方框各点一次
	var pen: Node2D = r1.get_node("PopupPen/Pen")
	var box_a: Node2D = r1.get_node("PopupPen/BoxA")
	var box_b: Node2D = r1.get_node("PopupPen/BoxB")
	var pp: Vector2 = pen.global_position
	# 回归：笔的静止位不能「按一下不动」就白送一个勾
	# （笔尖必须离两个方框都超过 PEN_BOX_R=46，否则一点就算写完）
	await _drag_hold(pp, pp, 4)
	await _settle(0.25)
	print("[ng03r2] pen0_deadclick: a=%s b=%s （都应为 false）" % [
		r1.get("_pen_a"), r1.get("_pen_b")])
	await _drag_hold(pp, box_a.global_position - Vector2(48, 89), 16)
	await _settle(0.3)
	print("[ng03r2] pen1: vis=%s from=%s to=%s boxA=%s a=%s b=%s phase=%s" % [
		"1" if r1.get_node("PopupPen").visible else "0", pp, pen.global_position,
		box_a.global_position, r1.get("_pen_a"), r1.get("_pen_b"), r1.get("_phase")])
	await _drag_hold(pen.global_position, box_b.global_position - Vector2(48, 89), 16)
	await _settle(0.4)
	print("[ng03r2] pen2: to=%s boxB=%s a=%s b=%s phase=%s" % [
		pen.global_position, box_b.global_position, r1.get("_pen_a"),
		r1.get("_pen_b"), r1.get("_phase")])
	if r < 3:
		return
	# 6 监护仪：点左侧旋钮要点三次，中间各弹一次「操作被拒」黑框，叉掉才能再点
	var mon: Node2D = r1.get_node("PopupMonitor")
	if mon != null and mon.visible:
		await _do_monitor(r1)
	await _settle(0.4)


## 三次点击 + 两次叉：黑框盖住旋钮，不叉掉点不动
func _do_monitor(r1: Node) -> void:
	var knob: Node2D = r1.get_node("PopupMonitor/Knob")
	var cross: Node2D = r1.get_node("MonitorError/Cross")
	for i in 2:
		await _click(knob.global_position)
		await _settle(0.3)
		await _click(cross.global_position)
		await _settle(0.3)
	await _click(knob.global_position)


## 白雾呼吸（用户 2026-12-01）：第三轮前那段要有足够振幅、最透/最浓各留一张图；
## 呼吸此后不停，第三轮开场起后台采样相位倍速，关底再验「越到后面越快」。
func _check_breath() -> bool:
	var filter: ColorRect = _entry.get_node_or_null("WhiteFilter") as ColorRect
	var stage: Node = _entry.get_node_or_null("Stage")
	if filter == null or stage == null:
		printerr("[ng03breath] FAIL 缺节点")
		return false
	if not await _wait_until(func() -> bool: return bool(stage.get("_breath_on")), 10.0):
		printerr("[ng03breath] FAIL 呼吸没启动")
		return false
	var lo := 99.0
	var hi := -99.0
	var shot_lo := false
	var shot_hi := false
	var shot_mid := false
	var t := 0.0
	var xs: Array[float] = []
	var ws: Array[float] = []
	var max_off := 0.0
	var min_s := 99.0
	var max_s := -99.0
	while t < 22.0:
		var a := filter.modulate.a
		lo = minf(lo, a)
		hi = maxf(hi, a)
		# 微抖：根节点 position 里含「以屏幕中心缩放」的补偿量，减掉才是净位移
		var root := _entry as Node2D
		var sc := root.scale.x
		var off := root.position - Vector2(640.0, 360.0) * (1.0 - sc)
		max_off = maxf(max_off, off.length())
		min_s = minf(min_s, sc)
		max_s = maxf(max_s, sc)
		xs.append(off.x)
		ws.append(a)
		if not shot_mid and t > 1.5 and absf(a - 1.0) <= 0.02:
			shot_mid = true
			await _capture("ng03r2_%s_breath_mid" % _tag)
		if not shot_lo and a <= 0.74:
			shot_lo = true
			await _capture("ng03r2_%s_breath_thin" % _tag)
		if not shot_hi and a >= 1.30:
			shot_hi = true
			await _capture("ng03r2_%s_breath_thick" % _tag)
		t += get_process_delta_time()
		if bool(stage.get("_breath_r3")):
			break
		await get_tree().process_frame
	print("[ng03breath] R3 前窗口 %.2fs  a∈[%.2f, %.2f]  振幅 %.2f（要求 ≥0.30）"
			% [t, lo, hi, hi - lo])
	if hi - lo < 0.30:
		printerr("[ng03breath] FAIL 白雾没起伏")
		return false
	# 极微抖：必须真的在动、但绝不能狠（≤1px / 放大 ≤0.3%），
	# 且位移与白雾浓淡强负相关 = 两者共用同一个呼吸相位（同节奏）。
	var corr := _corr(xs, ws)
	print("[ng03breath] 微抖 净位移≤%.2fpx  scale∈[%.4f, %.4f]  与白雾相关 %.2f（应 < -0.6）"
			% [max_off, min_s, max_s, corr])
	if max_off < 0.08 or max_off > 1.0 or max_s > 1.003:
		printerr("[ng03breath] FAIL 微抖没起来或抖太狠")
		return false
	if corr > -0.6:
		printerr("[ng03breath] FAIL 微抖没跟呼吸同一个节奏")
		return false
	# 判死大震屏期间微抖必须让路；撤掉后画面只回到常驻微抖（0.6px / 1.0025），
	# 不留大震屏的位移或放大 —— 等价验证 lock_probe「重来后复位」那条断言。
	stage.call("_shake_start", 0.5)
	await _settle(0.18)
	var root_big := _entry as Node2D
	var s_big := root_big.scale.x
	stage.call("_shake_stop")
	await _settle(0.12)
	var s_back := root_big.scale.x
	var off_back := root_big.position - Vector2(640.0, 360.0) * (1.0 - s_back)
	print("[ng03breath] 大震屏让路 scale=%.4f（应 >1.005）→ 复位后 %.4f / 净位移 %.2fpx"
			% [s_big, s_back, off_back.length()])
	if s_big < 1.005:
		printerr("[ng03breath] FAIL 判死震屏没接管画面")
		return false
	if absf(s_back - 1.0025) > 0.001 or off_back.length() > 1.0:
		printerr("[ng03breath] FAIL 大震屏撤掉后没回到常驻微抖")
		return false
	# 第三轮开场了：呼吸不许停，从这一刻起后台记倍速，关底统一断言
	if not bool(stage.get("_breath_on")):
		printerr("[ng03breath] FAIL 第三轮开场呼吸就停了")
		return false
	_sample_r3_speed()
	print("[ng03breath] R3 前段 PASS（提速在关底验）")
	return true


## 皮尔逊相关：微抖位移与白雾浓淡若共用同一相位，应是强负相关（≈-0.9）。
func _corr(xs: Array[float], ys: Array[float]) -> float:
	var n := mini(xs.size(), ys.size())
	if n < 8:
		return 0.0
	var mx := 0.0
	var my := 0.0
	for i in n:
		mx += xs[i]
		my += ys[i]
	mx /= float(n)
	my /= float(n)
	var num := 0.0
	var dx := 0.0
	var dy := 0.0
	for i in n:
		var a := xs[i] - mx
		var b := ys[i] - my
		num += a * b
		dx += a * a
		dy += b * b
	if dx < 0.000001 or dy < 0.000001:
		return 0.0
	return num / sqrt(dx * dy)


## 后台协程：第三轮每 0.25s 记一次 _breath_speed，直到呼吸收住（关卡交出）为止。
func _sample_r3_speed() -> void:
	var stage: Node = _entry.get_node_or_null("Stage")
	while is_instance_valid(_entry) and is_instance_valid(stage):
		if not bool(stage.get("_breath_on")):
			return
		if bool(stage.get("_breath_r3")):
			_speed_samples.append(float(stage.get("_breath_speed")))
		await get_tree().create_timer(0.25, false).timeout


## 关底断言：倍速从 ≈1.0 单调升到 2.0 以上（周期 2.8s → 1.4s 以内），
## 最高点必须落在最后一个样本上（不许中途倒退回慢速）。
func _check_r3_speed() -> bool:
	if _speed_samples.size() < 12:
		printerr("[ng03breath] FAIL R3 采样点太少：%d" % _speed_samples.size())
		return false
	var first: float = _speed_samples[0]
	var last: float = _speed_samples[_speed_samples.size() - 1]
	var mx := 0.0
	for s in _speed_samples:
		mx = maxf(mx, s)
	print("[ng03breath] R3 采样 %d 点  倍速 %.2f → %.2f（峰值 %.2f，周期 2.8s→%.2fs）"
			% [_speed_samples.size(), first, last, mx, 2.8 / maxf(mx, 0.01)])
	if last < first + 0.8 or last < 2.0 or absf(mx - last) > 0.05:
		printerr("[ng03breath] FAIL 第三轮没有越到后面越快")
		return false
	print("[ng03breath] R3 提速 PASS")
	return true


func _dialog_count() -> int:
	if not is_instance_valid(_entry):
		return 0
	var root: Node = _entry.get_node_or_null("Interacts/Rescue1/Shouts")
	if root == null:
		return 0
	var n := 0
	for c in root.get_children():
		if c is Node2D and (c as Node2D).visible and (c as Node2D).modulate.a > 0.5:
			n += 1
	return n


func _white() -> float:
	if not is_instance_valid(_entry):
		return 0.0
	var w: ColorRect = _entry.get_node_or_null("WhiteOut") as ColorRect
	return w.modulate.a if w != null else 0.0


func _wait_until(cond: Callable, timeout: float) -> bool:
	var t := 0.0
	while t < timeout:
		if bool(cond.call()):
			return true
		await _settle(0.1)
		t += 0.1
	return false


func _wait_round(r: int, timeout: float) -> bool:
	var t := 0.0
	while t < timeout:
		if is_instance_valid(_entry):
			var r1: Node = _entry.get_node_or_null("Interacts/Rescue1")
			if r1 != null and int(r1.get("_round")) == r \
					and int(r1.get("_phase")) > 0:
				return true
		await _settle(0.1)
		t += 0.1
	return false


## --mode=reset：第一轮什么都不做，验「失败重置必须等本轮曲子放到素材尾」。
func _check_reset_music(rescue: Node) -> bool:
	var popup: Node2D = rescue.get_node("PopupCart")
	if not await _wait_until(func() -> bool: return popup.visible, 12.0):
		printerr("[ng03reset] FAIL 弹窗没出现")
		return false
	print("[ng03reset] 弹窗出现 round=%s phase=%s unlocked=%s solved=%s"
			% [rescue.get("_round"), rescue.get("_phase"),
			rescue.get("unlocked"), rescue.get("solved")])
	var veil: ColorRect = _entry.get_node_or_null("Veil") as ColorRect
	var total := AudioDirector.music_length()
	if not await _wait_until(func() -> bool: return AudioDirector.music_position() >= 13.6, 20.0):
		printerr("[ng03reset] FAIL 音乐没走到重拍")
		return false
	var db := AudioDirector.music_db()
	var va := veil.modulate.a if veil != null else -1.0
	var phase := int(rescue.get("_phase"))
	print("[ng03reset] 重拍后 music=%.2fs / len=%.2fs db=%.1f veil=%.2f phase=%d"
			% [AudioDirector.music_position(), total, db, va, phase])
	if db < -10.0 or va > 0.1 or phase == 0:
		printerr("[ng03reset] FAIL 重拍处就抢跑进重置")
		return false
	var prev := AudioDirector.music_position()
	var wrapped := false
	for i in range(240):
		await _settle(0.05)
		var pos := AudioDirector.music_position()
		if not wrapped and pos + 1.0 < prev:
			wrapped = true
			var end_db := AudioDirector.music_db()
			var end_veil := veil.modulate.a if veil != null else -1.0
			print("[ng03reset] 曲尾回绕 music=%.3fs db=%.1f veil=%.2f phase=%d"
					% [pos, end_db, end_veil, int(rescue.get("_phase"))])
			if end_db > -50.0 or end_veil > 0.1:
				printerr("[ng03reset] FAIL 曲尾未收干净就进重置")
				return false
		if not wrapped and veil != null and veil.modulate.a > 0.1:
			printerr("[ng03reset] FAIL 曲尾前就黑屏")
			return false
		if not wrapped and int(rescue.get("_phase")) == 0:
			printerr("[ng03reset] FAIL 曲尾前就 reset_rescue")
			return false
		prev = pos
		if wrapped:
			break
	if not wrapped:
		printerr("[ng03reset] FAIL 等不到曲尾回绕")
		return false
	if not await _wait_until(func() -> bool: return veil != null and veil.modulate.a > 0.5, 3.0):
		printerr("[ng03reset] FAIL 曲尾后没进黑屏")
		return false
	print("[ng03reset] PASS 曲尾收干净后才进黑屏重置")
	return true


# ---------------------------------------------------------------- 工具

func _until_unlocked(id: StringName, timeout := 30.0) -> Node:
	var t := 0.0
	while t < timeout:
		var acts: Dictionary = LevelDirector.get("_interacts")
		var n := acts.get(id) as Node
		if n != null and bool(n.get("unlocked")) and not bool(n.get("solved")):
			return n
		await _settle(0.1)
		t += 0.1
	return null


func _wait_solved(id: StringName, timeout := 30.0) -> void:
	var t := 0.0
	while t < timeout:
		var acts: Dictionary = LevelDirector.get("_interacts")
		var n := acts.get(id) as Node
		if n != null and bool(n.get("solved")):
			print("[ng03r2] ", id, " solved")
			return
		if GameGlobal.is_interact_done(id, 2):
			print("[ng03r2] ", id, " solved（关卡已收尾，存档已记）")
			return
		await _settle(0.1)
		t += 0.1
	_fail(String(id) + " 没判完成")


func _log(label: String) -> void:
	if not is_instance_valid(_entry):
		print("[ng03r2] %s <关卡已释放>" % label)
		return
	var filter: ColorRect = _entry.get_node_or_null("WhiteFilter") as ColorRect
	var bg2: Sprite2D = _entry.get_node_or_null("Backdrop2") as Sprite2D
	var bg3: Sprite2D = _entry.get_node_or_null("Backdrop3") as Sprite2D
	var soft: Sprite2D = _entry.get_node_or_null("Backdrop3Soft") as Sprite2D
	var r1: Node = _entry.get_node_or_null("Interacts/Rescue1")
	print("[ng03r2] %-9s filter=%.2f bg2=%.2f bg3=%.2f soft=%.2f round=%s phase=%s" % [
		label,
		filter.modulate.a if filter != null else -1.0,
		bg2.modulate.a if bg2 != null else -1.0,
		bg3.modulate.a if bg3 != null else -1.0,
		soft.modulate.a if soft != null else -1.0,
		r1.get("_round") if r1 != null else "?",
		r1.get("_phase") if r1 != null else "?"])
	if r1 != null:
		var syr: Node2D = r1.get_node_or_null("PopupSyringe/Syringe")
		var syr2: Node2D = r1.get_node_or_null("PopupSyringe/Syringe2")
		var syr3: Node2D = r1.get_node_or_null("PopupSyringe/Syringe3")
		var pl: Node2D = r1.get_node_or_null("PopupSyringe/Plunger")
		var ca: Node2D = r1.get_node_or_null("PopupPen/CheckA")
		var cb: Node2D = r1.get_node_or_null("PopupPen/CheckB")
		print("[ng03r2]   syr=%s/%s/%s plunger_vis=%s checkA=%s checkB=%s" % [
			syr.position if syr != null else Vector2(-1, -1),
			syr2.position if syr2 != null else Vector2(-1, -1),
			syr3.position if syr3 != null else Vector2(-1, -1),
			"1" if pl != null and pl.visible else "0",
			"1" if ca != null and ca.visible else "0",
			"1" if cb != null and cb.visible else "0"])


func _wait_level() -> void:
	for i in range(300):
		_entry = LevelDirector.get("_current_entry")
		if _entry != null:
			await _settle(0.3)
			return
		await get_tree().create_timer(0.05, false).timeout
	_fail("关卡没装进来")


func _settle(sec: float) -> void:
	if sec > 0.0:
		await get_tree().create_timer(sec, false).timeout


func _move(pos: Vector2) -> void:
	var mm := InputEventMouseMotion.new()
	mm.position = pos
	mm.global_position = pos
	get_viewport().push_input(mm, true)


func _press(pos: Vector2) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.position = pos
	ev.global_position = pos
	ev.pressed = true
	get_viewport().push_input(ev, true)


func _release(pos: Vector2) -> void:
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.position = pos
	up.global_position = pos
	up.pressed = false
	get_viewport().push_input(up, true)


func _click(pos: Vector2) -> void:
	_move(pos)
	await get_tree().process_frame
	_press(pos)
	await get_tree().process_frame
	_release(pos)
	await get_tree().process_frame


func _drag_hold(from: Vector2, to: Vector2, steps: int) -> void:
	_move(from)
	await get_tree().process_frame
	_press(from)
	await get_tree().process_frame
	for i in range(1, steps + 1):
		_move(from.lerp(to, float(i) / float(steps)))
		await get_tree().process_frame
	_release(to)
	await get_tree().process_frame


func _capture(name: String) -> void:
	await get_tree().process_frame
	RenderingServer.force_draw()
	var img := get_viewport().get_texture().get_image()
	if img == null:
		print("[ng03r2] headless，跳过 ", name)
		return
	if img.get_width() != 1280 or img.get_height() != 720:
		img.resize(1280, 720, Image.INTERPOLATE_BILINEAR)
	var path := "res://docs/shots/%s.png" % name
	img.save_png(path)
	print("[ng03r2] shot -> ", path)


func _fail(msg: String) -> void:
	printerr("[ng03r2] FAIL: " + msg)
	_restore_save_backup()
	get_tree().quit(1)


func _restore_save_backup() -> void:
	GameGlobal.restore_wiped_backup()
