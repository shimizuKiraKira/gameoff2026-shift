extends Node
## 二周目第一关的逐拍探针（开发用）。
##   godot --path . --resolution 1280x720 res://tools/ng_probe.tscn
##
## 它不用 finish() 作弊，而是把**真的鼠标事件**塞进视口，走 _hit_test 那条路：
## 拖盒身到柜子上 → 点盒盖 → 点发条 → 绕两圈 →
## 点毛巾 → 拖过水 → 擦前臂三次 →
## 一次把血氧夹拖到食指（不先点夹口、不再点夹背）→
## 拖被子到胸口 → 按住 2 秒。
## 每一步都把「做到第几步」打出来，任何一步没推进就当场停下报错。

const LEVEL_KEY := &"ng_01_hands"

var _entry: Node = null


func _ready() -> void:
	# 回归工具不等玩家点击：字幕打完自动推进，保持原有跑批节奏
	LevelDirector.set_dialogue_auto_advance(true)
	Engine.time_scale = 1.0
	await LevelDirector.ensure_ready()

	# 直接进二周目：一周目标记置上，下次入梦就落在病房
	GameGlobal.wipe_save()
	GameGlobal._data["cleared_run_1"] = true
	GameGlobal._data["next_run"] = 2
	GameGlobal.begin_new_dream()
	print("[ng] planned_run=", GameGlobal.planned_run())

	LevelDirector.start_game(LEVEL_KEY, 2)
	await _wait_level()

	print("[ng] order=", LevelDirector._current_data.interact_order)
	print("[ng] run=", LevelDirector.current_run())

	# R1.1：黑屏 → 白字心声 → 柜子淡入。三张分别是这三拍。
	await _settle(1.6)
	await _capture("ng_01_intro")
	await _settle(2.6)
	await _capture("ng_01_mount")
	await _settle(1.2)
	await _capture("ng_01b_cabinet")
	await _musicbox()
	await _towel()
	await _oximeter()
	await _blanket()

	await _settle(2.0)
	print("[ng] completed_ng=", GameGlobal.completed_count(2))
	print("[ng] DONE")
	_restore_save_backup()
	get_tree().quit(0)


# ---------------------------------------------------------------- 第一件：八音盒

func _musicbox() -> void:
	var it := await _until(&"ng01_musicbox")
	if it == null:
		_fail("八音盒没有解锁")
		return
	var key: Node2D = it.get_node("Rig/Key/Hit")
	var slot: Node2D = _entry.get_node("Acts/Cabinet/Targets/CabinetSlot")

	print("[ng] box step=", it.get("_step_i"))
	# R1.2：先把它拖到柜面上（虚线框亮起来的那一步）
	await _drag(it.hint_center(), slot.global_position, 22)
	await _settle(0.5)
	_expect(it, 1, "拖盒身到柜子")

	# R1.3：点发条 4 下 —— 两种形态来回切，第四下走满一圈才掀盖
	# （和一周目第三关 3.6 同一套：一下 90°，四下 360°）
	for i in range(4):
		await _click(key.global_position)
		await _settle(0.45)
		print("[ng] wind ", i + 1, " phase=%.2f step=%d"
				% [float(it.get("_phase")), int(it.get("_step_i"))])
	_expect(it, 5, "点发条四下")
	await _settle(0.9)
	await _capture("ng_02_box")
	await _wait_solved(it, 8.0, "八音盒")
	await _settle(2.4)


# ---------------------------------------------------------------- 第二件：毛巾

func _towel() -> void:
	var it := await _until(&"ng01_towel")
	if it == null:
		_fail("毛巾没有解锁")
		return
	var water: Node2D = _entry.get_node("Acts/Basin/Targets/BasinWater")
	var arm: Node2D = _entry.get_node("Acts/Basin/Targets/Forearm")

	await _click(it.hint_center())
	await _settle(0.4)
	_expect(it, 1, "点毛巾")

	await _drag(it.hint_center(), water.global_position, 18)
	await _settle(0.4)
	_expect(it, 2, "拖过水面")

	# 第二步：把湿毛巾**拖到手臂上**（不是点手臂）
	await _drag(it.hint_center(), arm.global_position, 14)
	await _settle(0.4)
	_expect(it, 3, "把毛巾放到手臂上")

	for i in range(3):
		await _drag(arm.global_position, arm.global_position + Vector2(160, 20), 10)
		await _settle(0.35)
		print("[ng] wipe ", i + 1, " counter=", it.get("_counter"), " step=", it.get("_step_i"))
	_expect(it, 4, "擦前臂三次")
	await _wait_solved(it, 8.0, "毛巾")
	await _settle(1.0)
	await _capture("ng_03_towel")
	await _settle(1.6)


# ---------------------------------------------------------------- 第三件：血氧夹

func _oximeter() -> void:
	var it := await _until(&"ng01_oximeter")
	if it == null:
		_fail("血氧夹没有解锁")
		return
	# 切幕的黑还压着的时候别急着点：等上一幕的黑彻底退干净
	await _settle(1.6)
	var finger: Node2D = _entry.get_node("Acts/Arm/Targets/Finger")

	await _capture("ng_04a_before_drag")

	# 反例：拖到离指尖很远的地方不该算成功（也不该把夹子留在那里）
	await _drag(it.hint_center(), finger.global_position + Vector2(240, 150), 20)
	await _settle(0.9)
	if int(it.get("_step_i")) != 0:
		_fail("放得离指尖很远却判成功了")
	else:
		print("[ng] ok  放歪了不算成功")

	# 正例：就一个手势，把夹子本体拖到红圈心松手即成功。
	# 不先点夹口、拖完也不再点夹背 —— 旧版这两步连提示都没有，玩家会卡死。
	await _drag(it.hint_center(), finger.global_position, 20)
	await _settle(0.5)
	_expect(it, 1, "一次拖到指尖")
	# 换底图包在 0.46s 失焦 + 0.62s 对焦里：等它彻底对完再拍，否则这张是糊的
	await _settle(0.8)
	# 落位补间走完后，钳口咬合点应该压在指尖上。
	# 容差 12px：钳口中心是**往手指里咬 9px** 的（见 gen_ng_arm_oxi.py 的
	# GRIP_DEPTH），不然夹子看着像挂在指尖外面。别按 0 容差断言。
	var body: Node2D = it.get("_body")
	var tip_off: Vector2 = it.get("tip_judge_offset")
	var landed_tip: Vector2 = body.global_position + tip_off
	if landed_tip.distance_to(finger.global_position) > 12.0:
		_fail("针头没落在指尖：tip=%s target=%s"
				% [landed_tip, finger.global_position])
	else:
		print("[ng] ok  针头落在指尖 tip=", landed_tip)
	await _capture("ng_04b_landed")

	await _wait_solved(it, 8.0, "血氧夹")
	await _settle(1.2)
	# 手放下的横幅换好、奶奶还没俯身的那一拍
	await _until_hand_down()
	await _capture("ng_04_hand")
	# 奶奶俯身扶手的两张画稿自动浮现，接着奶奶那句说完才黑屏切呼吸机格
	await _until_overlays()
	await _settle(0.35)
	await _capture("ng_04b_nana")
	await _until_bed()
	await _settle(1.0)


## 等「手放下」那一拍：横幅已换成 IMG_2670，两张画稿还没开始淡入
func _until_hand_down() -> void:
	var cloth: CanvasItem = _entry.get_node_or_null("Acts/Arm/NanaCloth") as CanvasItem
	var banner: Sprite2D = _entry.get_node_or_null("Acts/Arm/Banner") as Sprite2D
	var spins := 0
	while spins < 400:
		spins += 1
		var is_down: bool = banner != null and banner.texture != null \
				and banner.texture.resource_path.ends_with("IMG_2670.PNG")
		if is_down and cloth != null and not cloth.visible:
			return
		await get_tree().create_timer(0.02, false).timeout


## 等「奶奶扶着手」两张整幅画稿淡入完成（手放下段的自动演出）
func _until_overlays() -> void:
	var arm: CanvasItem = _entry.get_node_or_null("Acts/Arm/NanaArm") as CanvasItem
	var spins := 0
	while spins < 400:
		spins += 1
		if arm != null and arm.visible and arm.modulate.a >= 0.95:
			return
		await get_tree().create_timer(0.05, false).timeout


# ---------------------------------------------------------------- 第四件：被子

func _blanket() -> void:
	var it := await _until(&"ng01_blanket")
	if it == null:
		_fail("被子没有解锁")
		return
	# 被子在「握手」那一拍演完之前就解锁了，但那一幕还没出场 —— 等它真的推上来
	await _until_bed()
	await _until_clear()
	await _settle(0.6)
	await _capture("ng_05_bed")
	var p: Vector2 = it.hint_center()

	await _drag(p, p + Vector2(0, -96), 16)
	await _settle(0.4)
	_expect(it, 1, "把被子拉到胸口")

	# 按住 2 秒（中途抓一张，看进度圈）
	_move(p)
	_press(p)
	await _settle(1.0)
	await _capture("ng_05a_hold")
	await _settle(1.4)
	_release(p)
	await _settle(0.6)
	await _wait_solved(it, 8.0, "被子")
	# R1.8 末：整格平移 + 省略号气泡
	await _settle(2.4)
	await _capture("ng_05_blanket")
	# R1.9：模糊 + 奶奶的气泡一条条顶上来
	await _until_stack(2)
	await _settle(0.6)
	await _capture("ng_06_closing")
	await _until_stack(4)
	# 第 4 条刚顶进来、前三条还没被顶到位：拍推挤动效的中间帧
	await _settle(0.16)
	await _capture("ng_07b_push")
	await _settle(1.2)
	await _capture("ng_07_stack")
	# 最后一句要留在白挡板上一会儿才好看：先把「自动点掉」关掉，
	# 截到完整的台词再自己点一下放关（自动推进的话，字一打完就淡出了）。
	LevelDirector.set_dialogue_auto_advance(false)
	await _until_board()
	await _until_line()
	await _settle(1.3)
	await _capture("ng_08_board")
	await _click(Vector2(1188, 300))
	await _settle(1.0)
	# 关底演完之后应当自动切到下一关（二周目第二关「风筝」）
	await _settle(6.0)
	var data: LevelData = LevelDirector._current_data
	print("[ng] next=", data.level_key if data != null else "none")


## 等切幕的黑彻底退干净
func _until_clear() -> void:
	var blk: ColorRect = _entry.get_node_or_null("BlackoutLayer/Black")
	var spins := 0
	while spins < 400:
		spins += 1
		if blk != null and blk.color.a < 0.02:
			return
		await get_tree().create_timer(0.05, false).timeout


## 等关底那列气泡攒够 n 条
func _until_stack(n: int) -> void:
	var root: Node = _entry.get_node_or_null("Overlay/Bubbles")
	var spins := 0
	while spins < 400:
		spins += 1
		if root != null and root.get_child_count() >= n:
			return
		await get_tree().create_timer(0.05, false).timeout


## 等被子那一幕真的推上来（幻灯片停在 0，且可见）
func _until_bed() -> void:
	var act: Node2D = _entry.get_node_or_null("Acts/Slide")
	var spins := 0
	while spins < 400:
		spins += 1
		if act != null and act.visible and absf(act.position.x) < 1.0:
			return
		await get_tree().create_timer(0.05, false).timeout


## 等护士那句真的挂到白挡板上（台词会话开始）
func _until_line() -> void:
	var spins := 0
	while spins < 300:
		spins += 1
		var g := LevelDirector.dialogue_gate()
		if g != null and bool(g.get("is_active")):
			return
		await get_tree().create_timer(0.05, false).timeout


## 等白挡板盖满（R1.10）——关底这两拍没有可点的东西，只能看画面标志位
func _until_board() -> void:
	var board: Node = _entry.get_node_or_null("Overlay/Board/L")
	var spins := 0
	while spins < 400:
		spins += 1
		if board != null and board.visible and (board.get("modulate") as Color).a > 0.99:
			return
		await get_tree().create_timer(0.05, false).timeout


# ---------------------------------------------------------------- 工具

## 等到某一件交互被解锁（上一件做完 + settle 之后才轮到它）
func _until(id: StringName) -> Node:
	var spins := 0
	while spins < 400:
		spins += 1
		var acts: Dictionary = LevelDirector.get("_interacts")
		var n := acts.get(id) as Node
		if n != null and bool(n.get("unlocked")) and not bool(n.get("solved")):
			return n
		await get_tree().create_timer(0.05, false).timeout
	return null


## 最后一步做完还要把「做完这一下」的那句台词念完才 finish，所以要等
func _wait_solved(it: Node, limit: float, what: String) -> void:
	var t := 0.0
	while t < limit:
		if bool(it.get("solved")):
			print("[ng] ", what, " solved=true")
			return
		await get_tree().create_timer(0.1, false).timeout
		t += 0.1
	_fail(what + " 没有完成")


func _expect(it: Node, want: int, what: String) -> void:
	var got := int(it.get("_step_i"))
	if got < want:
		_fail("%s 没有推进（step=%d，期望 >= %d）" % [what, got, want])
	else:
		print("[ng] ok  ", what, " step=", got)


func _wait_level() -> void:
	var spins := 0
	while spins < 200:
		spins += 1
		await get_tree().process_frame
		var e: Node = LevelDirector.get("_current_entry")
		if e != null:
			_entry = e
			await _settle(0.4)
			return
	_fail("关卡没有装进来")


func _settle(sec: float) -> void:
	await get_tree().create_timer(sec, false).timeout


func _move(pos: Vector2) -> void:
	var mm := InputEventMouseMotion.new()
	mm.position = pos
	mm.global_position = pos
	get_viewport().push_input(mm, true)


func _press(pos: Vector2) -> void:
	_move(pos)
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


func _click(pos: Vector2, wait: float = 0.0) -> void:
	_press(pos)
	await get_tree().process_frame
	_release(pos)
	if wait > 0.0:
		await _settle(wait)


func _drag(from: Vector2, to: Vector2, steps: int) -> void:
	_press(from)
	await get_tree().process_frame
	for i in range(1, steps + 1):
		_move(from.lerp(to, float(i) / float(steps)))
		await get_tree().process_frame
	_release(to)
	await get_tree().process_frame


## 按住发条顺时针绕圈（屏幕坐标 y 向下，角度增大就是顺时针）
func _wind(center: Vector2, steps: int) -> void:
	var r := 54.0
	_press(center + Vector2(r, 0))
	await get_tree().process_frame
	for i in range(1, steps + 1):
		var a := 0.32 * float(i)
		_move(center + Vector2(cos(a), sin(a)) * r)
		await get_tree().process_frame
	_release(center + Vector2(cos(0.32 * steps), sin(0.32 * steps)) * r)
	await get_tree().process_frame


func _capture(name: String) -> void:
	var img := get_viewport().get_texture().get_image()
	if img == null:
		return
	var path := "res://docs/shots/%s.png" % name
	img.save_png(path)
	print("[ng] shot -> ", path)


func _fail(msg: String) -> void:
	printerr("[ng] FAIL: " + msg)
	get_tree().quit(1)

## 开发工具共用一个 user:// 目录：跑完把 wipe_save 备份的玩家进度放回去，
## 否则一次探针就能把玩家的自动存档换成测试数据。
func _restore_save_backup() -> void:
	GameGlobal.restore_wiped_backup()
