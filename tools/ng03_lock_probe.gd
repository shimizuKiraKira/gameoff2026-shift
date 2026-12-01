extends Node
## 二周目第三关「败局已定后冻结操作」探针（开发用，非 headless 才出图）。
##   godot --path . --resolution 1280x720 res://tools/ng03_lock_probe.tscn -- --mode=r1
##   godot --path . --resolution 1280x720 res://tools/ng03_lock_probe.tscn -- --mode=r3
##   末尾再跟 --shots 出图（不出图时只打断言），--tag=xxx 给所有出图加后缀（做改前/改后对照）
##
## --mode=r1：第一轮什么都不做 → 音乐走到重拍 13.140s 的那一刻必须上锁
##   （屏幕不消失：弹窗还在、没黑屏），此后点/拖一律无效，直到黑屏重来后放开。
## --mode=r3：先把第一、二轮打通，第三轮做到注射那一件就停 → 12.202s 重拍上锁，
##   此后推活塞杆无效、不会弹下一张弹窗。
##
## 断言失败以 FAIL 打印并 quit(1)。

const ROUND_END := {1: 13.14, 2: 12.243, 3: 12.202}
const SYR_AXIS := Vector2(0.7132, -0.7010)
## 用户 2026-12-01 要求「振屏幅度至少缩减到 1/3」：
## 严格的 1/3 由 **常量表** 判定（见 _check_shake_constants），稳定可复现。
## 下面这个只是粗上界：_shake_peak 采的是 0.5 秒里随机相位的位移峰值，
## 两次运行相位不同会差 ±25%（实测 4.73 / 4.76 / 5.99），拿采样值去卡
## 「恰好 1/3」会误报；它只负责挡住「谁把幅度又调回十几 px」。
const SHAKE_BEFORE_PEAK_PX := 15.37
const SHAKE_LIMIT_PX := SHAKE_BEFORE_PEAK_PX * 0.45
## 改前整层放大增量 0.045（scale 1.0450），1/3 后不得超过 1.0155
const SHAKE_COVER_LIMIT := 1.0155

var _entry: Node = null
var _mode := "r1"
var _shots := false
var _tag := ""
var _fails := 0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--mode="):
			_mode = a.substr(7)
		elif a == "--shots":
			_shots = true
		elif a.begins_with("--tag="):
			_tag = a.substr(6)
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
	print("[ng03lock] entry=", _entry.name, " mode=", _mode)
	_check_shake_constants()

	if _mode == "r3":
		await _run_r3()
	else:
		await _run_r1()

	_restore_save_backup()
	print("[ng03lock] DONE fails=%d" % _fails)
	get_tree().quit(0 if _fails == 0 else 1)


# ---------------------------------------------------------------- 第一轮

func _run_r1() -> void:
	var rescue: Node = await _until_unlocked(&"ng03v2_rescue_1")
	if rescue == null:
		_check(false, "ng03v2_rescue_1 没解锁")
		return
	var popup: Node2D = rescue.get_node("PopupCart")
	if not await _wait_until(func() -> bool: return popup.visible, 12.0):
		_check(false, "第一轮推车弹窗没出现")
		return
	# 起始就把车推歪一点：判死那一刻正在动手，最能看出「松手了」
	var cart: Node2D = rescue.get_node("PopupCart/Cart")
	await _drag_hold(cart.global_position, cart.global_position + Vector2(90, 0), 8)
	await _settle(0.5)
	var cart_x := cart.position.x
	print("[ng03lock] 判死前 cart.x=%.1f phase=%s" % [cart_x, rescue.get("_phase")])

	var at_lock := await _wait_lock(rescue, ROUND_END[1], 25.0)
	if at_lock == -2.0:
		_check(false, "还没判死，第一轮就自己进了下一轮（round=%d，谁推进的？）"
				% int(rescue.get("_round")))
		return
	if at_lock < 0.0:
		_check(false, "第一轮重拍到了却没上锁")
		return
	_check(at_lock >= ROUND_END[1] - 0.35,
			"上锁时刻 music=%.3fs 应不早于重拍 %.3fs" % [at_lock, ROUND_END[1]])
	_assert_screen_alive(rescue, "r1 上锁瞬间")
	await _shot("ng03lock_r1_locked")
	# 判死同帧三件套：视线已经起糊（不是 0）、画面在震、心跳已经响
	var blur0 := _blur()
	_check(blur0 >= 0.08 and blur0 < 0.3,
			"上锁那一刻视线就得开始糊（blur=%.2f，应 ≥0.08）" % blur0)
	var hb := await _wait_until(_heartbeat_playing, 0.6)
	_check(hb, "判死那一刻心脏跳动声要响起来")
	var hbs := _heartbeat_stream()
	_check(hbs != null and "sfx_ng_heartbeat" in hbs.resource_path,
			"心跳要挂在 sfx_ng_heartbeat.wav 上")
	var hdb := _heartbeat_db()
	_check(hdb >= -6.0,
			"心跳音量必须 ≥-6dB（素材已归一化，再低就被音乐盖住；实测 %.1f）" % hdb)
	# 重击那一下：判死后头 0.5 秒里振幅最大（4px 级），之后才转成抽搐
	var pk0 := await _shake_peak(0.5)
	_check(pk0[0] > 1.2, "判死那一下仍要抖得看得见（峰值抖幅 %.2f px）" % pk0[0])
	_check(pk0[0] <= SHAKE_LIMIT_PX,
			"振屏采样峰值不许回到改前量级（上限 %.2f，实测 %.2f px）"
			% [SHAKE_LIMIT_PX, pk0[0]])
	_check(pk0[1] <= SHAKE_COVER_LIMIT,
			"顶近量也要同比收小（scale %.4f，上限 %.4f）"
			% [pk0[1], SHAKE_COVER_LIMIT])
	_check(int(pk0[2]) == 0, "重击期间不许露边（露边 %d 帧）" % int(pk0[2]))
	# 连拍重击这几帧，拼成 gif 看震感最直观
	await _seq("ng03lock_r1_punch", 9, 0.07)

	# 锁着的时候：点瓶子 / 拖车 全都不许有反应
	var phase_before := int(rescue.get("_phase"))
	var cart_before: Vector2 = cart.position
	var pops_before := _visible_map(rescue)
	await _click(cart.global_position)
	await _drag_hold(cart.global_position,
			cart.global_position + Vector2(320, 0), 16)
	await _settle(0.5)
	_check(not bool(rescue.call("is_live")), "锁着的时候 is_live() 必须是 false")
	_check(int(rescue.get("_phase")) == phase_before,
			"锁着的时候点了车，phase 不该变（%d → %d）"
			% [phase_before, int(rescue.get("_phase"))])
	_check(cart.position.distance_to(cart_before) < 0.5,
			"锁着的时候拖车，车不该动（%.1f px）"
			% cart.position.distance_to(cart_before))
	_check(_visible_map(rescue) == pops_before, "锁着的时候不许再弹下一张弹窗")
	_assert_screen_alive(rescue, "r1 锁住期间（拖动后）")
	await _shot("ng03lock_r1_dragged_while_locked")

	# 判死之后不能「原样钉住」：画面要一点点糊上去（用户 2026-12-01）
	await _settle(2.0)
	var blur1 := _blur()
	_check(blur1 > blur0 + 0.2,
			"判死后画面要逐渐变糊（blur %.2f → %.2f）" % [blur0, blur1])
	_check(_veil() < 0.1, "还没黑屏就该已经在糊了（veil=%.2f）" % _veil())
	await _shot("ng03lock_r1_blurring")
	# 音乐让位（1.2s 渐弱已完成）：曲尾音乐必须退到 ≤-9dB，心跳才压得住声场。
	# 素材已按「单记峰值 -1dBFS」重做，此前听不见就是音乐还压在 -3dB 满电平上。
	var mus := AudioDirector.get("_music") as AudioStreamPlayer
	_check(mus == null or mus.volume_db <= -9.0,
			"判死时音乐必须渐弱让位到 ≤-9dB（实测 %.1f）"
			% (mus.volume_db if mus != null else -100.0))

	# 判死之后除了糊，画面还得**震**（角色没救回来）：根节点在动、还顶近了一点
	var pk := await _shake_peak(0.6)
	_check(pk[0] > 0.12, "抽搐要一直持续到黑屏前（此刻抖幅 %.2f px）" % pk[0])
	_check(pk[0] <= SHAKE_LIMIT_PX,
			"抽搐段也不许超过 1/3 上限（%.2f > %.2f px）" % [pk[0], SHAKE_LIMIT_PX])
	_check(pk[1] > 1.005 and pk[1] <= SHAKE_COVER_LIMIT,
			"抖动期间顶近量要在 [1.005, %.4f]（scale %.4f）"
			% [SHAKE_COVER_LIMIT, pk[1]])
	_check(int(pk[2]) == 0, "抖动期间不许露出画面外的黑边（露边 %d 帧）" % int(pk[2]))
	await _shot("ng03lock_r1_shaking")

	# 等黑屏：这一段里也必须是锁着的
	if not await _wait_until(func() -> bool: return _veil() > 0.5, 15.0):
		_check(false, "等不到黑屏重置")
		return
	_check(bool(rescue.call("is_input_locked")), "黑屏时仍应是锁着的")
	_check(_blur() > 0.9, "黑屏时应该已经糊满（blur=%.2f）" % _blur())
	_check(not _heartbeat_playing(), "黑幕压上时心跳必须收干净")
	await _shot("ng03lock_r1_black")

	# 重来：锁必须放开，而且真的能再操作
	if not await _wait_until(_is_retry.bind(popup), 20.0):
		_check(false, "重来后弹窗没回来")
		return
	await _settle(0.5)
	_check(not bool(rescue.call("is_input_locked")), "重来后必须解锁")
	_check(bool(rescue.call("is_live")), "重来后 is_live() 必须是 true")
	_check(not _heartbeat_playing(), "重来后不许还带着心跳")
	_check(_blur() < 0.02 and not _blur_layer_on(), "重来后模糊必须撤干净")
	_check(_root_pos().length() < 0.5 and absf(_root_scale() - 1.0) < 0.001,
			"重来后震屏必须复位（pos %.2f / scale %.4f）"
			% [_root_pos().length(), _root_scale()])
	var x0: float = cart.position.x
	var x_peak := await _drag_measure(cart, cart.global_position + Vector2(140, 0), 8, 0.9)
	_check(x_peak > x0 + 20.0,
			"重来后推车要能动（x %.1f → 峰值 %.1f）" % [x0, x_peak])
	await _shot("ng03lock_r1_retry")


# ---------------------------------------------------------------- 第三轮

func _run_r3() -> void:
	var rescue: Node = await _until_unlocked(&"ng03v2_rescue_1")
	if rescue == null:
		_check(false, "ng03v2_rescue_1 没解锁")
		return
	# 前两轮打通（前两轮做完就收，不陪音乐走）。
	# 第二轮判死点在音乐 12.243s，带陷阱的做题流程约 12s，时间预算很紧：
	# 偶发拖拽丢帧就会判死重开 —— 所以判据不是「解题循环退出」，而是
	# 「关卡真的进了下一轮」；没进就说明刚才那次判死了，等重开后接着解。
	for r in [1, 2]:
		var solved := false
		for attempt in 3:
			if not await _wait_round_start(rescue, r, 40.0):
				_check(false, "第 %d 轮没开始" % r)
				return
			await _solve_round(r)
			# 判据：关卡真的进了下一轮。做完要走「完成画面 → 过场」，轮次号
			# 要十几秒才翻；等不到（判死重开或掉拍）才重试。
			if await _wait_until(
					func() -> bool: return int(rescue.get("_round")) > r, 15.0):
				solved = true
				break
			print("[ng03lock] round %d 判死重开（第 %d 次），重试" % [r, attempt + 1])
		if not solved:
			_check(false, "第 %d 轮连续 3 次没在判死点前做完（合成拖拽丢帧？）" % r)
			return
		await _settle(0.4)
		print("[ng03lock] round %d 通关" % r)

	if not await _wait_round_start(rescue, 3, 45.0):
		_check(false, "第三轮没开始")
		return
	# 第三轮只做到「注射推了一半」就停手：判死那一刻正握着活塞杆
	var r1: Node = _entry.get_node("Interacts/Rescue1")
	await _push_cart(r1, 3)
	await _seek_phase(r1, 2, 4.0)
	await _open_bottles(r1)
	await _seek_phase(r1, 3, 4.0)
	var pl: Node2D = r1.get_node("PopupSyringe/Plunger")
	await _drag_hold(pl.global_position, pl.global_position + SYR_AXIS * 60.0, 10)
	await _settle(0.3)
	# 理论上前三件做完就在 DRIP（等输液 + 记录），注射只推到一半
	print("[ng03lock] r3 判死前 phase=%s plunger=%s"
			% [r1.get("_phase"), pl.global_position])
	await _shot("ng03lock_r3_before_peak")

	var at_lock := await _wait_lock(rescue, ROUND_END[3], 25.0)
	if at_lock == -2.0:
		_check(false, "还没判死，第三轮就自己进了下一轮（round=%d，谁推进的？）"
				% int(rescue.get("_round")))
		return
	if at_lock < 0.0:
		_check(false, "第三轮重拍到了却没上锁")
		return
	_check(at_lock >= ROUND_END[3] - 0.35,
			"上锁时刻 music=%.3fs 应不早于重拍 %.3fs" % [at_lock, ROUND_END[3]])
	_assert_screen_alive(rescue, "r3 上锁瞬间")
	await _shot("ng03lock_r3_locked")
	var blur0 := _blur()
	_check(blur0 >= 0.08 and blur0 < 0.3,
			"r3 上锁那一刻视线就得开始糊（blur=%.2f，应 ≥0.08）" % blur0)
	var hb3 := await _wait_until(_heartbeat_playing, 0.6)
	_check(hb3, "r3 判死那一刻心脏跳动声要响起来")

	var phase_before := int(r1.get("_phase"))
	## 注意：判死那一刻起 _fail_and_restart() 会震整个关卡根节点，
	## global_position 会跟着抖（几 px），那不是「拖拽漏进去了」。
	## 活塞是否被推动只看它自己的局部坐标（_place_syringe 写的就是 pl.position）。
	var pl_before: Vector2 = pl.position
	var pl_global_before: Vector2 = pl.global_position
	var dialogs_before := _dialog_count()
	var pops_before := _visible_map(r1)
	# 继续往右上推：一步都不许动，也不许因此弹出输液 / 记录
	await _drag_hold(pl.global_position, pl.global_position + SYR_AXIS * 260.0, 20)
	await _settle(0.6)
	_check(not bool(rescue.call("is_live")), "r3 锁着的时候 is_live() 必须是 false")
	_check(int(r1.get("_phase")) == phase_before,
			"r3 锁着时推杆，phase 不该变（%d → %d）"
			% [phase_before, int(r1.get("_phase"))])
	_check(pl.position.distance_to(pl_before) < 0.5,
			"r3 锁着时推杆，活塞不该动（局部 %.1f px / 全局 %.1f px 含震屏）"
			% [pl.position.distance_to(pl_before),
				pl.global_position.distance_to(pl_global_before)])
	_check(_visible_map(r1) == pops_before,
			"r3 锁着时不许弹出输液 / 记录 / 监护仪（弹窗在场情况 %s → %s）"
			% [pops_before, _visible_map(r1)])
	_check(_dialog_count() == dialogs_before,
			"r3 锁着时台词框数不该变（%d → %d）" % [dialogs_before, _dialog_count()])
	_assert_screen_alive(rescue, "r3 锁住期间（推杆后）")
	await _shot("ng03lock_r3_pushed_while_locked")

	# 判死后视线逐渐糊上来（第三轮本来底图就糊，这里看的是整屏 blur 层）
	await _settle(2.0)
	var blur1 := _blur()
	_check(blur1 > blur0 + 0.2,
			"r3 判死后画面要逐渐变糊（blur %.2f → %.2f）" % [blur0, blur1])
	_check(_veil() < 0.1, "r3 还没黑屏就该已经在糊了（veil=%.2f）" % _veil())
	await _shot("ng03lock_r3_blurring")
	var pk3 := await _shake_peak(0.6)
	_check(pk3[0] > 0.12, "r3 判死后画面要抖（抖幅 %.2f px）" % pk3[0])
	_check(pk3[0] <= SHAKE_LIMIT_PX,
			"r3 抖幅不许超过 1/3 上限（%.2f > %.2f px）" % [pk3[0], SHAKE_LIMIT_PX])
	_check(pk3[1] > 1.005 and pk3[1] <= SHAKE_COVER_LIMIT,
			"r3 顶近量要在 [1.005, %.4f]（scale %.4f）"
			% [SHAKE_COVER_LIMIT, pk3[1]])
	_check(int(pk3[2]) == 0, "r3 抖动期间不许露边（露边 %d 帧）" % int(pk3[2]))
	await _shot("ng03lock_r3_shaking")

	# 黑屏 → 重来第三轮：解锁
	if not await _wait_until(func() -> bool: return _veil() > 0.5, 15.0):
		_check(false, "r3 等不到黑屏重置")
		return
	_check(bool(rescue.call("is_input_locked")), "r3 黑屏时仍应是锁着的")
	_check(_blur() > 0.9, "r3 黑屏时应该已经糊满（blur=%.2f）" % _blur())
	_check(not _heartbeat_playing(), "r3 黑幕压上时心跳必须收干净")
	if not await _wait_until(_is_r3_retry.bind(r1), 25.0):
		_check(false, "r3 重来没回到第三轮开头")
		return
	await _settle(0.4)
	_check(not bool(rescue.call("is_input_locked")), "r3 重来后必须解锁")
	_check(not _heartbeat_playing(), "r3 重来后不许还带着心跳")
	_check(_blur() < 0.02 and not _blur_layer_on(), "r3 重来后模糊必须撤干净")
	# 重来后判死的大震屏必须撤干净；但呼吸微抖是常驻的（用户 2026-12-01），
	# 根节点会一直有 ≤0.6px 净位移 / 1.0025 放大。用 _shake_off() 减掉缩放
	# 补偿后的净位移判，别把常驻微抖误判成震屏没撤。
	var net3 := _shake_off().length()
	_check(net3 < 1.2 and absf(_root_scale() - 1.0) <= 0.003,
			"r3 重来后判死震屏必须复位（净位移 %.2f / scale %.4f）"
			% [net3, _root_scale()])
	var cart3: Node2D = r1.get_node("PopupCart/Cart")
	var x3: float = cart3.position.x
	var x3_peak := await _drag_measure(cart3, cart3.global_position + Vector2(140, 0), 8, 0.9)
	_check(x3_peak > x3 + 20.0,
			"r3 重来后推车要能动（x %.1f → 峰值 %.1f）" % [x3, x3_peak])
	await _shot("ng03lock_r3_retry")


# ---------------------------------------------------------------- 断言工具

## 震屏抖的是画面根节点（Stage 的父节点）
## 注：根节点 position 里还含着「以屏幕中心缩放」的补偿量 (640,360)*(1-s)，
## 量抖动幅度必须把这部分减掉，否则会读成 30 多 px。
func _root_pos() -> Vector2:
	return (_entry as Node2D).position


func _root_scale() -> float:
	return (_entry as Node2D).scale.x


func _shake_off() -> Vector2:
	var s := _root_scale()
	return _root_pos() - Vector2(640.0, 360.0) * (1.0 - s)


## 采样一小段时间里根节点的最大抖幅与最大放大，返回 [抖幅 px, scale, 露边帧数]
## 露边帧数：抖动把画面挪开后，底图（正好 1280×720）若不再盖住视口，就会看到黑边 —— 必须为 0。
func _shake_peak(sec: float) -> Array:
	var mx := 0.0
	var ms := 1.0
	var naked := 0
	var t := 0.0
	while t < sec:
		if is_instance_valid(_entry):
			mx = maxf(mx, _shake_off().length())
			ms = maxf(ms, _root_scale())
			if not _shake_covers():
				naked += 1
		await get_tree().process_frame
		t += get_process_delta_time()
	return [mx, ms, naked]


func _shake_covers() -> bool:
	var s := _root_scale()
	if s <= 0.0:
		return false
	var tl := _root_pos()
	var br := tl + Vector2(1280.0, 720.0) * s
	return tl.x <= 0.5 and tl.y <= 0.5 and br.x >= 1279.5 and br.y >= 719.5


## 「至少缩到 1/3」的严格判据：直接读关卡脚本的常量表，跟改前值逐项比。
## 改前：punch 13 / tremble 5 / tail 1.2 / 缩放增量 0.045（scale 1.0450）。
## 这条是稳定可复现的，不受采样相位影响；_shake_peak 那条只做粗上界。
func _check_shake_constants() -> void:
	var scr := load("res://scripts/levels_ng/ng_rescue01_stage.gd") as GDScript
	if scr == null:
		_check(false, "拿不到 ng_rescue01_stage.gd 的常量表")
		return
	var c := scr.get_script_constant_map()
	var punch := float(c.get("SHAKE_PUNCH_PX", 999.0))
	var tremble := float(c.get("SHAKE_TREMBLE_PX", 999.0))
	var tail := float(c.get("SHAKE_TREMBLE_TAIL_PX", 999.0))
	var cover := float(c.get("SHAKE_COVER", 2.0)) - 1.0
	_check(punch <= 13.0 / 3.0 + 0.001
			and tremble <= 5.0 / 3.0 + 0.001
			and tail <= 1.2 / 3.0 + 0.001,
			"位移常量必须 ≤ 改前 1/3（punch %.1f≤4.33 / tremble %.1f≤1.67 / tail %.1f≤0.40）"
			% [punch, tremble, tail])
	_check(cover <= 0.045 / 3.0 + 0.0001,
			"缩放增量必须 ≤ 改前 1/3（%.4f≤0.0150）" % cover)


## 判死同帧的心跳：素材要注册进音效库，且 SFX 池里真的有一个在播它
func _heartbeat_stream() -> AudioStream:
	var bank: Dictionary = AudioDirector.get("_bank")
	return bank.get(&"ng_heartbeat") as AudioStream


func _heartbeat_playing() -> bool:
	var stream := _heartbeat_stream()
	if stream == null:
		return false
	var pool: Array = AudioDirector.get("_pool")
	for p in pool:
		var pl := p as AudioStreamPlayer
		if pl != null and pl.playing and pl.stream == stream:
			return true
	return false


## 心跳实例的播放音量。素材已按「单记峰值归一化 -1dBFS」重做，播放音量
## 必须 ≥ -6dB 才能从曲尾音乐里钻出来（2026-12-01 用户反馈听不见，别再调回去）。
func _heartbeat_db() -> float:
	var stream := _heartbeat_stream()
	if stream == null:
		return -100.0
	var pool: Array = AudioDirector.get("_pool")
	for p in pool:
		var pl := p as AudioStreamPlayer
		if pl != null and pl.playing and pl.stream == stream:
			return pl.volume_db
	return -100.0


## 等到 rescue 上锁，返回上锁时的音乐位置；
## -1 = 等到过了重拍还没锁（真失败）；-2 = 还没判死，本轮却自己「做完」进了下一轮
## （说明关卡逻辑自己走飞了，比「上锁时刻不对」更值得单独报出来）。
func _wait_lock(rescue: Node, target: float, timeout: float) -> float:
	var want_round := int(rescue.get("_round"))
	var t := 0.0
	while t < timeout:
		if bool(rescue.call("is_input_locked")):
			return AudioDirector.music_position()
		if int(rescue.get("_round")) != want_round:
			return -2.0
		if AudioDirector.music_position() >= target + 1.0:
			return -1.0
		await _settle(0.02)
		t += 0.02
	return -1.0


## 「屏幕不消失」：没黑屏、弹窗还在、没被 dismiss 掉
func _assert_screen_alive(rescue: Node, label: String) -> void:
	_check(_veil() < 0.1, "%s：不该黑屏（veil=%.2f）" % [label, _veil()])
	var any := false
	for p in rescue.get("_popups"):
		if p != null and (p as Node2D).visible and (p as Node2D).modulate.a > 0.3:
			any = true
	_check(any, "%s：弹窗应该还留在屏幕上" % label)
	_check(not bool(rescue.get("_faded")), "%s：不该 dismiss_popups" % label)


## 各弹窗「在不在场」（visible + 有透明度），用来比对锁住前后有没有偷偷弹新的
func _visible_map(rescue: Node) -> Array:
	var out: Array = []
	for p in rescue.get("_popups"):
		var n := p as Node2D
		out.append(n != null and n.visible and n.modulate.a > 0.2)
	return out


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


func _veil() -> float:
	if not is_instance_valid(_entry):
		return 0.0
	var v: ColorRect = _entry.get_node_or_null("Veil") as ColorRect
	return v.modulate.a if v != null else 0.0


## 整屏模糊强度（0 = 不糊）；模糊层被藏起来时返回 0
func _blur() -> float:
	if not is_instance_valid(_entry):
		return 0.0
	var bl := _entry.get_node_or_null("Blur") as CanvasLayer
	if bl == null or not bl.visible:
		return 0.0
	var r := bl.get_node_or_null("Rect") as ColorRect
	if r == null or not (r.material is ShaderMaterial):
		return 0.0
	return float((r.material as ShaderMaterial).get_shader_parameter(&"strength"))


func _blur_layer_on() -> bool:
	if not is_instance_valid(_entry):
		return false
	var bl := _entry.get_node_or_null("Blur") as CanvasLayer
	return bl != null and bl.visible


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("[ng03lock] PASS ", msg)
	else:
		_fails += 1
		printerr("[ng03lock] FAIL ", msg)


# ---------------------------------------------------------------- 流程工具

## 一路按当前阶段把这一轮做完（件件都会重试，避免鼠标动作掉一拍就卡住）。
## 第一轮只有 3 件，做完 phase 直接到 CLEARED。
func _solve_round(_round_no: int) -> void:
	var r1: Node = _entry.get_node("Interacts/Rescue1")
	var deadline := Time.get_ticks_msec() + 25000
	while Time.get_ticks_msec() < deadline:
		var ph := int(r1.get("_phase"))
		if ph <= 0 or ph >= 7:
			return
		match ph:
			1:
				await _push_cart(r1, _round_no)
			2:
				await _open_bottles(r1)
			3:
				await _push_syringes(r1, _round_no)
			4:
				await _do_drip_pen(r1)
			6:
				await _do_monitor(r1)
			_:
				return
		await _settle(0.12)   # 第二轮预算只有 ~11s，阶段间别再白白耗电


## 第三轮监护仪：点旋钮 → 被拒 → 叉掉，重复两次，第三次才亮
func _do_monitor(r1: Node) -> void:
	var knob: Node2D = r1.get_node("PopupMonitor/Knob")
	var cross: Node2D = r1.get_node("MonitorError/Cross")
	for i in 2:
		await _click(knob.global_position)
		await _settle(0.3)
		await _click(cross.global_position)
		await _settle(0.3)
	await _click(knob.global_position)
	await _settle(0.4)


func _push_cart(r1: Node, r: int) -> void:
	var cart: Node2D = r1.get_node("PopupCart/Cart")
	var err: Node2D = r1.get_node_or_null("CartError") as Node2D
	await _drag_hold(cart.global_position, cart.global_position + Vector2(520, 0), 22)
	await _settle(1.9)   # 车以 88px/s 顶过去，松手后还要滑完剩下的行程
	# 第二轮推车陷阱：框是「车滑到位」那一刻才弹的，可能晚于 1.9 秒。
	# 必须等它真出现再叉 —— 只等固定时长会漏掉，框后弹出来会把后续拖拽全吃掉。
	if r == 2 and err != null:
		await _wait_until(func() -> bool: return err.visible, 3.0)
	# 叉没点掉之前整个 CART 环节只认那枚叉 —— 先叉掉，再重新推一次。
	if err != null and err.visible:
		await _click((r1.get_node("CartError/Cross") as Node2D).global_position)
		await _settle(0.2)
		if err.visible:
			# 合成事件没落到叉上（输入层级变了）时兜底，别让探针卡死在这一轮
			r1.call("hide_cart_error", true)
			await _settle(0.1)
		await _drag_hold(cart.global_position, cart.global_position + Vector2(520, 0), 22)
		await _settle(1.8)


func _open_bottles(r1: Node) -> void:
	var bot_err: Node2D = r1.get_node_or_null("BottleError") as Node2D
	for name in ["BottleA", "BottleB"]:
		var n: Node2D = r1.get_node("PopupBottles/" + name)
		if n == null or not n.visible:
			continue
		await _click(n.global_position)
		# 第二轮陷阱：左瓶第一次点不开、黑框当帧就弹出（同步），叉掉再点一次。
		# 判定别加等待——B 瓶没陷阱，等了纯浪费判死点前的时间。
		if bot_err != null and bot_err.visible:
			await _click((r1.get_node("BottleError/Cross") as Node2D).global_position)
			await _settle(0.2)
			if bot_err.visible:
				r1.call("hide_bottle_error", true)
				await _settle(0.1)
			await _click(n.global_position)
		await _settle(0.2)


func _push_syringes(r1: Node, r: int) -> void:
	var pl: Node2D = r1.get_node("PopupSyringe/Plunger")
	var pl3: Node2D = r1.get_node("PopupSyringe/Plunger3")
	var syr_err: Node2D = r1.get_node_or_null("SyringeError") as Node2D
	# 陷阱：r1 在右针（Plunger3）、r3 在左针，推到一半会被拦下、弹一张黑框，
	# 叉掉重推才算收（关卡 2026-12-01 新增）。按 _syr_done3 / _syr_done 判，
	# 重复调用是幂等的，不会把陷阱再放一遍。
	if r == 1 and not bool(r1.get("_syr_done3")) and syr_err != null:
		await _drag_hold(pl3.global_position, pl3.global_position + SYR_AXIS * 260.0, 20)
		await _settle(0.45)
		if syr_err.visible:
			await _click((r1.get_node("SyringeError/Cross") as Node2D).global_position)
			await _settle(0.35)
			if syr_err.visible:
				r1.call("hide_syringe_error", true)
				await _settle(0.15)
			await _drag_hold(pl3.global_position, pl3.global_position + SYR_AXIS * 260.0, 20)
			await _settle(0.35)
	# 右针：哪一轮都要收（第二轮卡死就是因为漏了这根）
	if not bool(r1.get("_syr_done3")):
		await _drag_hold(pl3.global_position, pl3.global_position + SYR_AXIS * 260.0, 20)
		await _settle(0.3)
	# 左针
	if not bool(r1.get("_syr_done")):
		await _drag_hold(pl.global_position, pl.global_position + SYR_AXIS * 260.0, 20)
		await _settle(0.3)


func _do_drip_pen(r1: Node) -> void:
	if not bool(r1.get("_drip_done")):
		var clamp: Node2D = r1.get_node("PopupDrip/Clamp")
		var drip_err: Node2D = r1.get_node_or_null("DripError") as Node2D
		await _drag_hold(clamp.global_position,
				clamp.global_position + Vector2(0.42, 0.91) * 190.0, 20)
		await _settle(0.3)
		# 第三轮陷阱：拉到一半弹黑框、夹子弹回壶脖；叉掉后从头再拉
		if drip_err != null and drip_err.visible:
			await _click((r1.get_node("DripError/Cross") as Node2D).global_position)
			await _settle(0.2)
			if drip_err.visible:
				r1.call("hide_drip_error", true)
				await _settle(0.1)
			await _drag_hold(clamp.global_position,
					clamp.global_position + Vector2(0.42, 0.91) * 190.0, 20)
			await _settle(0.2)
	var pen: Node2D = r1.get_node("PopupPen/Pen")
	for pair in [["_pen_a", "BoxA"], ["_pen_b", "BoxB"]]:
		if bool(r1.get(pair[0])):
			continue
		var box: Node2D = r1.get_node("PopupPen/" + pair[1])
		await _drag_hold(pen.global_position, box.global_position - Vector2(48, 89), 16)
		await _settle(0.35)


## 等第 r 轮真的开始：轮次号对上、阶段不是 IDLE / CLEARED、推车弹窗不透明地摆出来。
## 只看「弹窗 visible」是不够的 —— 上一轮 CLEARED 之后弹窗还 visible 着（只是 alpha=0）。
func _wait_round_start(rescue: Node, r: int, timeout: float) -> bool:
	var t := 0.0
	while t < timeout:
		if not is_instance_valid(rescue):
			print("[ng03lock] rescue 失效 t=%.1f entry_valid=%s"
					% [t, is_instance_valid(_entry)])
			return false
		if _is_round_started(rescue, r):
			return true
		await _settle(0.1)
		t += 0.1
	print("[ng03lock] 等第 %d 轮开始超时（round=%s phase=%s）"
			% [r, rescue.get("_round"), rescue.get("_phase")])
	return false


## 等交互推进到某个阶段（推车滑行、弹窗淡入都需要时间）
func _seek_phase(r1: Node, want: int, timeout: float) -> bool:
	var t := 0.0
	while t < timeout:
		if int(r1.get("_phase")) == want:
			return true
		await _settle(0.1)
		t += 0.1
	return false


func _is_round_started(rescue: Node, r: int) -> bool:
	if not is_instance_valid(rescue):
		return false
	var ph := int(rescue.get("_phase"))
	if int(rescue.get("_round")) != r or ph < 1 or ph > 6:
		return false
	var p := rescue.get_node_or_null("PopupCart") as Node2D
	return p != null and p.visible and p.modulate.a > 0.35


func _is_retry(popup: Node2D) -> bool:
	return _veil() < 0.1 and popup != null and popup.visible


func _is_r3_retry(r1: Node) -> bool:
	return _veil() < 0.1 and is_instance_valid(r1) \
			and int(r1.get("_round")) == 3 and int(r1.get("_phase")) > 0


## 关卡开场（警报 + 前奏 + 白雾呼吸）在慢机器上会超过 30 秒，等宽一点，
## 免得把「关卡还在起」误判成「交互没解锁」。
func _until_unlocked(id: StringName, timeout := 45.0) -> Node:
	var t := 0.0
	while t < timeout:
		var acts: Dictionary = LevelDirector.get("_interacts")
		var n := acts.get(id) as Node
		if n != null and bool(n.get("unlocked")) and not bool(n.get("solved")):
			return n
		await _settle(0.1)
		t += 0.1
	return null


func _wait_until(cond: Callable, timeout: float) -> bool:
	var t := 0.0
	while t < timeout:
		if bool(cond.call()):
			return true
		await _settle(0.1)
		t += 0.1
	return false


func _wait_level() -> void:
	for i in range(300):
		_entry = LevelDirector.get("_current_entry")
		if _entry != null:
			await _settle(0.3)
			return
		await get_tree().create_timer(0.05, false).timeout
	_check(false, "关卡没装进来")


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


## 按住拖一段、**不松手**再读一次位置（推车松手会弹回去，只能在按住时看它动没动）
func _drag_measure(n: Node2D, to: Vector2, steps: int, hold: float) -> float:
	var from: Vector2 = n.global_position
	_move(from)
	await get_tree().process_frame
	_press(from)
	await get_tree().process_frame
	for i in range(1, steps + 1):
		_move(from.lerp(to, float(i) / float(steps)))
		await get_tree().process_frame
	await _settle(hold)
	var x: float = n.position.x
	_release(to)
	await get_tree().process_frame
	return x


## 连拍：n 张、间隔 gap 秒（不出图时什么都不做）
func _seq(tag: String, n: int, gap: float) -> void:
	if not _shots:
		return
	for i in n:
		await _shot("%s_%02d" % [tag, i])
		await _settle(gap)


func _shot(name: String) -> void:
	if not _shots:
		return
	await get_tree().process_frame
	RenderingServer.force_draw()
	var img := get_viewport().get_texture().get_image()
	if img == null:
		print("[ng03lock] headless，跳过 ", name)
		return
	if img.get_width() != 1280 or img.get_height() != 720:
		img.resize(1280, 720, Image.INTERPOLATE_BILINEAR)
	var fname := name if _tag == "" else "%s_%s" % [name, _tag]
	var path := "res://docs/shots/%s.png" % fname
	img.save_png(path)
	print("[ng03lock] shot -> ", path)


func _restore_save_backup() -> void:
	GameGlobal.restore_wiped_backup()
