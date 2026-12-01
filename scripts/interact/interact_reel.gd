class_name InteractReel
extends BaseInteract
## 交互预制体 · 绕圈放线（第二关：转动风筝轴，把线放出去）
##
## **只认逆时针**：按住轴逆时针绕，轮子才转、线才往外走；顺时针绕什么都不发生
## （轮子不转、线不延伸、也不给任何别的反馈）。方向判定见 _on_motion()。
## 方向与轴上那支手绘小箭头指的走向一致 —— 箭头朝左、沿盘顶往左划，就是逆时针；
## 反过来（顺时针）是「往回卷」，玩家一开始会照着箭头的手势比划，不能让他白转。
## 累计量**没有上限** —— 玩家想转多久就转多久。
##
## 全程不给任何「还剩多少」的提示：轴上那圈光只说明「这里可以按住」，
## 不随进度走、不倒数、也不预告终点。转了几圈、什么时候结束，只能自己感觉到。
##
## 判定只有一个：累计**逆时针**转过的角度到 turns_to_snap 圈（约四圈半）就直接断线 ——
## 不看松没松手。那一瞬间 announce_answered(&"snapped") 让关卡的景（风筝掉下来）
## 自己接住；同时这条线从轴上松脱，交给下面那套质点约束自己掉到草地上。
##
## 「线放出去多少 / 风筝升多高」是另一条更短的曲线（turns_needed），纯画面，
## 与「什么时候断」无关 —— 两个阈值别搅在一起：线早就放满了，轴还在转。
##
## 线**一沾地就结算**：物理只负责把它摔下来，落地之后它只是一层固定的折线
## （RopeLayer），不再动、不再算 —— 解算器在草地上不会收敛，硬要它自己静下来
## 就会一直抽。那一层也不挂在轴下面：轴是 hide_on_complete，收尾时整件淡出，
## 挂在它下面的东西会跟着一起没；它挂在 rope_host_path 指的景上，和风筝同进退。
##
## 转几圈放满（画面）、转几圈断线（判定）、线从哪儿出、往哪个方向拉，都在场景参数里；
## 这个预制体不知道其实放的是风筝，只知道「有个东西要转开」。

## 「判定到点了、但还没真的断」：关卡的景靠它先把「啊！」那句气泡放出来。
## 只有 stage_dialogue 模式会发；正常模式仍是到点当场断。
signal snap_pending

@export_group("Stage Dialogue")
## 台词由关卡自己的画面内气泡播：判定到点后先停 snap_delay 秒（念「啊！」），
## 再真的断线，最后停 tail_hold 秒让风筝飘远，才 finish()。
## 默认 false：其余关卡照旧走 completion_lines / tail_lines 的全局门控。
@export var stage_dialogue: bool = false
@export var snap_delay: float = 2.0
@export var tail_hold: float = 2.6

@export_group("Reel")
## 轴上出线的点（本地坐标）
@export var line_from: Vector2 = Vector2(6.0, -26.0)
## 线被拉向的方向与满线长度
@export var line_to: Vector2 = Vector2(64.0, -300.0)
## 线放到尽头的圈数 —— **只是画面量**：决定 `line_out()` 什么时候到 1、
## 风筝什么时候升到最高。到这儿不会结算，轴照样能接着转下去。
@export var turns_needed: float = 2.1
## 断线的圈数 —— **唯一的判定阈值**。累计 |Δθ| 一到这里立刻断，不等松手、
## 不倒数、也不提前预告；4.5 圈落在需求给的「四到五圈」中间。
@export_range(0.25, 24.0, 0.1) var turns_to_snap: float = 4.5
## 可点的半径
@export var hit_radius: float = 118.0
## 线在满线时往下垂多少（松的时候更垂）
@export var line_sag: float = 58.0
## 一根线画多少段
@export var line_segments: int = 26

@export_group("Ink")
@export var line_color: Color = Color(0.98, 0.97, 0.92, 0.85)
## 轴外圈那层呼吸光的颜色。它只做「这里可以按住」的提示，**不代表进度**。
@export var ring_color: Color = Color(1.0, 0.90, 0.70, 0.55)

@export_group("Break")
## 断线之后这条线不再归线轴管：两端都松脱，靠重力 + 段长约束自己掉下去。
## 曲线全都基于本地坐标（线轴原点在 (0,0)，向下为正）。
@export var rope_gravity: float = 1500.0
## 每次子步吃掉多少速度（空气阻力）；线很轻，但也不能一直往下抽
@export var rope_drag: float = 0.02
## 段长约束迭代几次：越多次越「不拉长」，6 次对一条 300px 的线够用
@export var rope_iters: int = 6
## 线落地后躺在哪儿（本地 y）：线轴脚前那片草。它由 RopeLayer 画在线轴贴图**前面**，
## 所以压在轴上也不会被挡住；再往下就撞到底部字幕那一带了。
@export var rope_ground_y: float = 34.0
## 断开那一下线被还没停的风带走一点：越靠断口被带得越远。
## 不给这个，整条线会端端正正地原地垂直砸下来，像一根棍子。
@export var rope_kick: Vector2 = Vector2(300.0, 12.0)
## 草地不是一块玻璃板：给地面一条很缓的起伏，线搭上去才是弯的，不是一把直尺
@export var rope_ground_wave: float = 7.0
@export var rope_wave_len: float = 168.0
## 空中的横向乱流（加速度）。没有它，27 个质点受的重力一模一样，
## 整条线会像一根棍子那样齐刷刷地滑下来 —— 那不是线。
@export var rope_gust: float = 620.0
## 第一处触地之后再让它摊这么久（秒），然后就地压平、结算成静态层。
## 只留够「把最后一点余势走完」的时间 —— 再长就是在地上抽搐了。
@export var rope_settle: float = 0.30
## 断掉的线挂在谁名下：指向关卡里那层「和风筝一起消失」的景（第七关是 Scenery/ParkStage）。
## 留空就挂在线轴的父节点上；总之不能挂在线轴自己下面 —— 它是 hide_on_complete，
## 收尾淡出时会把子节点一起带走，绳子就跟着没了。
@export var rope_host_path: NodePath = ^""

## 绳子的两个缓冲：_rope 是当前帧，_rope_prev 是上一子步（Verlet 用它算速度）
var _rope: PackedVector2Array = PackedVector2Array()
var _rope_prev: PackedVector2Array = PackedVector2Array()
## 每段多长（断开时按整条线的实际长度均分，掉下去不会越拉越长也不会缩）
var _rope_seg: float = 0.0
## 已经结算成静态层了：不再积重力、不再解约束、也不再重绘
var _rope_rest: bool = false
## 已经有质点碰到草地（触地之后风就推不动它了，见 _rope_substep）
var _rope_touched: bool = false
## 触地之后过了多久 —— 到 rope_settle 就停约束（见 _check_rope_landed）
var _rope_land_t: float = 0.0
## 约束已经停了、还挂在空中的那几段正在自己往下掉（见 _drop_rope）
var _rope_collapsing: bool = false
## 收尾阶段每个质点的竖直速度（只在这时候用）
var _rope_fall_v: PackedFloat32Array = PackedFloat32Array()
## 固定子步的余量：掉帧时补步，绳子不会因为一帧跨太远而抽搐
var _rope_acc: float = 0.0
var _rope_clock: float = 0.0
const ROPE_STEP: float = 1.0 / 120.0

## 断掉的线自己一层：画在线轴贴图前面
var _rope_layer: RopeLayer = null

var _reel: Sprite2D = null
var _reel_home: Vector2 = Vector2.ZERO

## 轴上方那支手绘小箭头：跟呼吸光一起说「按住这里转」。玩家第一次**真的逆时针
## 转出角度**（不是光按住、更不是顺时针空转）就自然淡出，之后不再回来 ——
## 提示只给还没上手的人看。
## _arrow_done 记「已经收掉」（存档跟着走，读档不闪回），_arrow_k 是显示系数。
var _arrow_k: float = 1.0
var _arrow_done: bool = false

## 累计转过的角度：**只累加逆时针**（屏幕上角度减小的那一侧）。
## 顺时针那点角度一分都不进这里 —— 所以轮子不转、线不放，连「转过一点」都算不上。
var _turned: float = 0.0
## 贴图实际旋转量（带方向，纯装饰）
var _spin: float = 0.0
var _line_out: float = 0.0

var _dragging: bool = false
var _last_ang: float = 0.0
var _snapped: bool = false


func _on_ready() -> void:
	_reel = get_node_or_null("Reel") as Sprite2D
	if _reel != null:
		_reel_home = _reel.position
		if _reel.texture == null:
			_reel.texture = Stage2Assets.tex(Stage2Assets.REEL)


func _on_process(delta: float) -> void:
	# 箭头显示系数往目标滑：没收掉就满显，真的转起来过就平滑淡出
	_arrow_k = lerpf(_arrow_k, 0.0 if _arrow_done else 1.0, Vfx.follow(delta, 9.0))
	# 断了以后：线自己掉，轴不再跟着鼠标
	if not _rope.is_empty():
		_step_rope(delta)
		return
	if _snapped:
		return
	# 画面：线放出去多少（满 1 就停在那儿，轴还能接着转）
	var want: float = clampf(_turned / maxf(turns_needed * TAU, 0.01), 0.0, 1.0)
	_line_out = lerpf(_line_out, want, Vfx.follow(delta, 16.0))
	if _reel != null:
		_reel.rotation = _spin
		_reel.position = _reel_home + Vector2(0.0, sin(t * 1.4) * 1.6)

	# 判定：累计**逆时针**到 turns_to_snap 圈就断 —— 手指还按着也照断，
	# 不必先松手（以前是「线放满 + 松手」才结算，等于让玩家自己决定在哪停）。
	if _turned >= maxf(turns_to_snap, 0.25) * TAU:
		_snap()


## 已经逆时针转过多少圈（调试 / 回归工具读这里，不要自己去摸 _turned）。
## 顺时针不计入 —— 它会一直停在原地。
func turns_done() -> float:
	return _turned / TAU


## 线放出去多少（0..1）。关卡的景靠它决定「风筝牵出来多远」——
## 只暴露这一个数，外面不用认识这个预制体的内部状态。
## 注意它到 1 就饱和（在 turns_needed 圈），比断线早得多：
## 它是画面，不是进度条，别拿它当「还剩多少」用。
func line_out() -> float:
	return _line_out


func _hit_test(p: Vector2) -> bool:
	if _snapped:
		return false
	var c: Vector2 = _reel_home if _reel != null else Vector2.ZERO
	return p.distance_to(c) < hit_radius


func hint_center() -> Vector2:
	return global_position + hint_offset + _reel_home


func _on_press(p: Vector2) -> void:
	if _snapped or data == null:
		return
	var c: Vector2 = _reel_home if _reel != null else Vector2.ZERO
	if p.distance_to(c) >= hit_radius:
		return
	_dragging = true
	_last_ang = (p - c).angle()


func _on_motion(p: Vector2) -> void:
	if not _dragging or _snapped:
		return
	var c: Vector2 = _reel_home if _reel != null else Vector2.ZERO
	var a: float = (p - c).angle()
	var d: float = wrapf(a - _last_ang, -PI, PI)
	# _last_ang 每一帧都要跟上，哪怕这一下不算数 —— 否则顺时针攒下的角度
	# 会在下一次逆时针时被一次性补进来，轮子会「猛地跳一格」。
	_last_ang = a
	# 2D 坐标 y 朝下，Vector2.angle() 减小就是屏幕上的逆时针。
	# 顺时针（d > 0）整个丢掉：轮子不转、线不延伸，也不给任何别的反馈。
	if d >= 0.0:
		return
	# 太小的抖动不算：手一抖就跳一格的话，线会自己往外跑
	if d > -0.015 or d < -1.2:
		return
	_turned -= d
	_spin -= d
	# 第一次真的逆时针转出角度才算「上手了」：箭头从这里开始淡出
	_arrow_done = true


func _on_release(_p: Vector2) -> void:
	_dragging = false


func _snap() -> void:
	if _snapped or data == null:
		return
	_snapped = true
	solved = true
	unlocked = false
	_dragging = false
	# 线在这里收满：正常参数下（turns_needed < turns_to_snap）它早就到 1 了，
	# 这一行只是兜底 —— 万一有人把两个阈值调反，风筝不会停在半路。
	_line_out = 1.0
	hide_prompt()
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)

	if stage_dialogue:
		await _snap_stage()
		return

	# 完成台词一句一句念，最后一句是「然后它断了」—— 那一句起头的同一帧才真的断。
	# 以前是一喊 snapped 就把整段从头念，景比字幕早了两句开始演：
	# 字幕还在说「线一直放」，天上那只已经在往下掉了。
	var lines: Array = data.line_list()
	if lines.size() <= 1:
		_break_free()
		await speak(lines)
	else:
		await speak(lines.slice(0, lines.size() - 1))
		var last := lines[lines.size() - 1] as DialogueLine
		if last == null:
			_break_free()
			await speak([lines[lines.size() - 1]])
		else:
			# 这句之前的静默要等完再断 —— 断完这句才上屏。
			# 延迟在这里自己等掉，narrate 只负责把这句话放上去（不再等第二遍）。
			if last.delay_before > 0.0:
				await get_tree().create_timer(last.delay_before, false).timeout
			_break_free()
			say(last.text, last.hold, last.big)
			await get_tree().create_timer(last.hold, false).timeout

	await speak(data.tail_list())
	finish(&"snapped")


## 漫画分镜关的收尾：转到阈值 → 先放「啊！」→ 约 2s → 断线 → 风筝飘远 → finish。
## 全程不调 speak()，所以 DialogueGate 不会吞掉玩家的左键，景可以按秒表走。
func _snap_stage() -> void:
	snap_pending.emit()
	await get_tree().create_timer(snap_delay, false).timeout
	_break_free()
	await get_tree().create_timer(tail_hold, false).timeout
	finish(&"snapped")


## 线真的断了这一下：喊景、出声、轴抖一下，这条线从轴上松开自己掉下去。
## 一个动作只断一次 —— `_rope` 建起来就是闸门。
func _break_free() -> void:
	if not _rope.is_empty() or data == null:
		return
	announce_answered(&"snapped")
	if not data.sfx_tail.is_empty():
		AudioDirector.play_sfx(data.sfx_tail)
	elif not data.sfx_success.is_empty():
		AudioDirector.play_sfx(data.sfx_success)
	_shake_reel()
	# 分镜关里断掉的线由 KiteComicStage._draw() 画（两截：手里一截、跟着风筝飘走一截），
	# 不用质點绳 —— 这一关没有草地，线不该往地上掉。
	if stage_dialogue:
		return
	_start_rope()


## 线绷紧那一下：轴跟着抖一抖
func _shake_reel() -> void:
	if _reel == null:
		return
	var tw := create_tween()
	tw.tween_property(_reel, "rotation", _spin + 0.16, 0.06)
	tw.tween_property(_reel, "rotation", _spin - 0.09, 0.10)
	tw.tween_property(_reel, "rotation", _spin, 0.22) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


## finish 会把这一件的 _process 关掉 —— 但断掉的线可能还在半空
## （台词可以被下一句顶掉，收尾会比落地早）。这一件退场之后仍然要把那一小段跑完，
## 否则线会僵在半空，而且当场就跟着线轴的淡出一起消失。
func finish(variant: StringName = &"") -> void:
	super(variant)
	if not _rope_rest and _rope.size() >= 2:
		set_process(true)


# ---------------------------------------------------------------- 存档状态

func is_resolving() -> bool:
	return _snapped and not _completed


func cancel_gesture() -> void:
	_dragging = false


func save_state() -> Dictionary:
	var s := super.save_state()
	s["turned"] = _turned
	s["spin"] = _spin
	s["snapped"] = _snapped
	s["arrow"] = _arrow_done
	return s


func restore_state(state: Dictionary) -> void:
	super.restore_state(state)
	if state.is_empty():
		return
	_turned = float(state.get("turned", 0.0))
	_spin = float(state.get("spin", 0.0))
	_snapped = bool(state.get("snapped", false))
	_dragging = false
	# 老存档没有 arrow 字段：只要转过角度就当已经上手，箭头不再回来
	_arrow_done = bool(state.get("arrow", false)) or _turned > 0.0
	if _arrow_done:
		_arrow_k = 0.0
	_line_out = clampf(_turned / maxf(turns_needed * TAU, 0.01), 0.0, 1.0)


func _restore_solved() -> void:
	_snapped = true
	_dragging = false
	_arrow_done = true
	_arrow_k = 0.0
	_turned = turns_needed * TAU
	_line_out = 1.0
	_rope = PackedVector2Array()
	_rope_prev = PackedVector2Array()


# ---------------------------------------------------------------- 断线之后的线
#
# 一条线掉到地上的样子，靠「质点 + 段长约束」算出来，不是把一条曲线 lerp 到终点：
#   · 每个子步只做两件事 —— 重力把质点往下推、相邻两点之间不许被拉长；
#   · 碰到底下的草地就停住，竖直速度清零、横向被磨掉大半（所以它会堆起来、会叠住）；
#   · 固定 1/120s 子步，掉帧时补步：否则一帧跨太远，约束会把线拉成弹簧。
# 两端都是自由的 —— 断了的线没有哪一头还拴在轴上。
#
# 但这套解算器**在草地上不会收敛**：段长约束还在把点往两边推、抗弯还在把点往
# 邻居的中点上抹、残风还在吹 —— 三者互相顶着，线会一直小幅翻滚（空中质点数
# 在 5~18 之间来回跳），看上去就是「绳子落地之后一直抽搐」。所以它只负责把线
# 摔下来：第一处触地之后再摊 rope_settle 秒，就地压平、锁死成静态层。

## 断开的瞬间：把「刚放到底的那条线」原样抄成质点，再给它一点被风带走的初速
func _start_rope() -> void:
	# 关卡已经把「真正那根绳子」交过来了（detach_string）—— 不再自己造一条直线，
	# 否则天上那根线会突然变成一根从轴心指向天空的假线，再接不上风筝
	if not _rope.is_empty():
		return
	var n: int = maxi(line_segments, 4)
	var pts := PackedVector2Array()
	for i in range(n + 1):
		pts.append(line_from.lerp(line_to, float(i) / float(n)))
	_build_rope(pts)


## 关卡在断线那一刻调这里，交来「刚才画面上那根绳子」（世界坐标）。
## 交接的是同一串点，所以画面上看不到接缝：上一帧还连着风筝，下一帧从这里开始掉。
func detach_string(world_points: PackedVector2Array) -> void:
	if not _rope.is_empty() or world_points.size() < 2:
		return
	var local := PackedVector2Array()
	for p in world_points:
		local.append(to_local(p))
	_build_rope(local)


## 把一串本地坐标的点变成会掉的线：段长按实际总长均分，
## 初速越靠断口越大（0 = 轴上那头，1 = 断掉那头），每个质点再错开一点 ——
## 落下去才有褶皱，否则会像一根棍子一样整齐地砸在地上。
func _build_rope(pts: PackedVector2Array) -> void:
	if pts.size() < 2:
		return
	_rope = pts
	_rope_prev = PackedVector2Array()
	var n: int = _rope.size() - 1
	var total: float = 0.0
	for i in range(1, _rope.size()):
		total += _rope[i].distance_to(_rope[i - 1])
	_rope_seg = total / float(n)
	for i in range(_rope.size()):
		var k: float = float(i) / float(n)
		var pull: float = rope_kick.x * (0.35 + 0.65 * k)
		var vel := Vector2(pull + sin(float(i) * 1.9) * 30.0, rope_kick.y)
		_rope_prev.append(_rope[i] - vel * ROPE_STEP)
	_rope_rest = false
	_rope_touched = false
	_rope_land_t = 0.0
	_rope_collapsing = false
	_rope_fall_v.clear()
	_rope_acc = 0.0
	_rope_clock = 0.0

	if _rope_layer == null:
		_rope_layer = RopeLayer.new()
		# z_index 是相对父节点的：3 这一层照样压在线轴贴图前面（父节点都是 0）
		_rope_layer.z_index = 3
		var host := _rope_host()
		if host != null:
			host.add_child(_rope_layer)
			# 点仍然是线轴本地坐标：把图层摆回线轴原点，画面位置和原先一模一样
			_rope_layer.position = host.to_local(global_position)
		else:
			add_child(_rope_layer)
	_rope_layer.ink = Color(line_color.r, line_color.g, line_color.b, 0.88)
	_rope_layer.pts = _rope
	_rope_layer.queue_redraw()


## 落地之后这根绳子挂在谁名下（见 rope_host_path）。找不到就用父节点，
## 反正不能是线轴自己 —— 线轴收尾时会把自己整件淡掉。
func _rope_host() -> Node2D:
	if not rope_host_path.is_empty():
		var host := get_node_or_null(rope_host_path) as Node2D
		if host != null:
			return host
	return get_parent() as Node2D


func _step_rope(delta: float) -> void:
	if _rope_rest or _rope.size() < 2:
		return
	if _rope_collapsing:
		_drop_rope(delta)
		return
	# 暂停时 delta 会是 0；一帧最多补 8 个子步，免得卡顿之后一下子跳完
	_rope_acc = minf(_rope_acc + delta, ROPE_STEP * 8.0)
	while _rope_acc >= ROPE_STEP:
		_rope_acc -= ROPE_STEP
		_rope_substep(ROPE_STEP)
		# 这一子步触地满 rope_settle 了：约束到此为止，剩下的只是掉完最后一段
		if _check_rope_landed():
			return
	if _rope_layer != null:
		_rope_layer.pts = _rope
		_rope_layer.queue_redraw()


func _rope_substep(h: float) -> void:
	var n: int = _rope.size()
	var g: float = rope_gravity * h * h
	_rope_clock += h
	for i in range(n):
		var p: Vector2 = _rope[i]
		var v: Vector2 = (p - _rope_prev[i]) * (1.0 - rope_drag)
		_rope_prev[i] = p
		# 已经搭在草上了：风推不动它，再吹就只是让它在原地翻滚
		var gust: float = 0.0
		if not _rope_touched:
			gust = sin(float(i) * 0.62 + _rope_clock * 2.2) * rope_gust * h * h
		_rope[i] = p + v + Vector2(gust, g)

	for _it in range(rope_iters):
		for i in range(n - 1):
			var a: Vector2 = _rope[i]
			var b: Vector2 = _rope[i + 1]
			var d: Vector2 = b - a
			var dist: float = d.length()
			if dist < 0.0001:
				continue
			# 两端都自由：差多少各补一半，不偏向任何一头
			var corr: Vector2 = d * ((dist - _rope_seg) / dist * 0.5)
			_rope[i] = a + corr
			_rope[i + 1] = b - corr
		_smooth_rope()
		_land_rope()


## 一点抗弯：褶皱上的尖角抹圆了才像一根线。
## 只管已经落地的那几段 —— 空中的线要软。
func _smooth_rope() -> void:
	for i in range(1, _rope.size() - 1):
		if _rope[i].y < _ground_at(_rope[i].x) - 2.0:
			continue
		var mid: Vector2 = (_rope[i - 1] + _rope[i + 1]) * 0.5
		var target: Vector2 = _rope[i].lerp(mid, 0.26)
		_rope_prev[i] += target - _rope[i]
		_rope[i] = target


## 草地：没有弹性。竖直速度直接清零，横向被磨掉将近一半 ——
## 线落在草上就是「搭住了」，不会弹。
func _land_rope() -> void:
	for i in range(_rope.size()):
		var floor_y: float = _ground_at(_rope[i].x)
		if _rope[i].y <= floor_y:
			continue
		var p: Vector2 = _rope[i]
		var vx: float = (p.x - _rope_prev[i].x) * 0.45
		_rope[i] = Vector2(p.x, floor_y)
		_rope_prev[i] = Vector2(p.x - vx, floor_y)


## 这一处草地有多高（很缓的一条起伏，只是为了线躺下去不是一条直线）
func _ground_at(x: float) -> float:
	return rope_ground_y + sin(x / rope_wave_len * TAU) * rope_ground_wave


## 落地结算：哪个子步踩到草地，就从那一刻开始记时；摊够 rope_settle 秒就停掉约束。
##
## 判据只取「第一处触地」，不能等「全部静止」—— 解算器在地上本来就不会收敛
## （段长约束、抗弯、残风三者互相顶），空中质点数一直在 5~18 之间跳，
## 等它自己静下来就是等抽搐结束。以前这里写的是 `_rope_clock >= 2.4`，
## 于是线在草地上抽足两秒半才被硬停。
func _check_rope_landed() -> bool:
	if not _rope_touched:
		if not _touches_ground():
			return false
		_rope_touched = true
		_rope_land_t = 0.0
	_rope_land_t += ROPE_STEP
	if _rope_land_t < rope_settle:
		return false
	_start_rope_collapse()
	return true


## 有没有哪个质点已经压在草面上了
func _touches_ground() -> bool:
	for p in _rope:
		if p.y >= _ground_at(p.x) - 0.5:
			return true
	return false


## 结算第一步：解算器整个停掉 —— 抽搐就是它算出来的。
## 但还挂在空中的那几段要自己掉完最后一下：直接把点按到草面上，实测会在
## 一帧里塌下 20~90px，画面上是「啪」地一下。让它们只往下走（x 不动、不解约束），
## 落点才是连续的，而且这段时间网格早就不抖了。
func _start_rope_collapse() -> void:
	if _rope_collapsing or _rope_rest:
		return
	_rope_collapsing = true
	_rope_acc = 0.0
	_rope_fall_v.resize(_rope.size())
	# 初速沿用最后一子步的速度：接着刚才那一下掉，不是从静止重新开始
	for i in range(_rope.size()):
		var v: float = 0.0
		if i < _rope_prev.size():
			v = (_rope[i].y - _rope_prev[i].y) / ROPE_STEP
		_rope_fall_v[i] = v


## 收尾：空中那几段垂直落向草面。全部落完就真正锁死。
func _drop_rope(delta: float) -> void:
	var moving := false
	for i in range(_rope.size()):
		var floor_y: float = _ground_at(_rope[i].x)
		if _rope[i].y >= floor_y:
			continue
		_rope_fall_v[i] += rope_gravity * delta
		var y: float = _rope[i].y + _rope_fall_v[i] * delta
		if y >= floor_y:
			y = floor_y
			_rope_fall_v[i] = 0.0
		else:
			moving = true
		_rope[i] = Vector2(_rope[i].x, y)
	if _rope_layer != null:
		_rope_layer.pts = _rope
		_rope_layer.queue_redraw()
	if not moving:
		_freeze_rope()


## 结算第二步：把这一帧的形状定死，物理到此为止。
## 之后这一层只是画一次就再也不变 —— 这就是「固定的静态图层」。
func _freeze_rope() -> void:
	if _rope_rest or _rope.size() < 2:
		return
	_rope_rest = true
	_rope_collapsing = false
	_rope_acc = 0.0
	# 速度表只是解算用的，结算之后谁也不需要了
	_rope_prev.clear()
	_rope_fall_v.clear()
	if _rope_layer != null:
		_rope_layer.pts = _rope
		_rope_layer.queue_redraw()
	# 这一件已经没有要算的东西了（进度弧在断线时就收了），不必再每帧跑 _process
	set_process(false)


# ---------------------------------------------------------------- 绘制

## 落地的线要压在线轴贴图**前面**（它是掉在自己脚前的），
## 所以单独一层，不跟进度圆环一起画在父节点上 —— 父节点的东西都在贴图后面。
class RopeLayer:
	extends Node2D
	var pts: PackedVector2Array = PackedVector2Array()
	var ink: Color = Color(1.0, 1.0, 1.0, 0.88)

	func _draw() -> void:
		if pts.size() < 2:
			return
		draw_polyline(pts, Color(0.10, 0.14, 0.18, 0.22), 3.4, true)
		draw_polyline(pts, ink, 1.8, true)


func _draw() -> void:
	_draw_ring()
	_draw_arrow_hint()


## 轴外圈那道很淡的呼吸圆：只说明「这里可以按住」。
## 它**不表达进度** —— 不跟着转过的角度长、不填满、也没有前端那颗圆点。
## 以前这里是一段随 _line_out 走满的进度弧 + 一颗跑在前面的光点，
## 那等于把「什么时候结束」直接写在屏幕上；现在整段删掉了：
## 玩家转多少圈、线还剩多少，只能从「轴在手底下一直转」感觉得到。
## 线真的离开手了（_rope 建起来）就收 —— 手里已经没有线了。
func _draw_ring() -> void:
	if not _rope.is_empty():
		return
	var c: Vector2 = _reel_home if _reel != null else Vector2.ZERO
	var r: float = hit_radius * 0.78
	var pulse: float = 0.55 + 0.35 * Vfx.breathe(t, 0.4)
	draw_arc(c, r, 0.0, TAU, 64, Color(ring_color.r, ring_color.g, ring_color.b,
			0.16 * pulse), 2.0, true)


## 轴上那支手绘弧形箭头（箭头朝左、沿盘顶往左划 = 逆时针）：压在红盘上沿、
## 探到盘外的草地上，左右轻轻晃，提示「按住这里逆时针转」。
## 玩家第一次逆时针真转出角度就淡出（见 _on_motion / _arrow_done）——
## 只是按住、或者顺时针空转，都不算上手，箭头继续留在那儿。
##
## 【位置与大小】按用户给的标注图（红色箭头）逐像素对位，两边的落差就是需求：
##   标注图上红箭头的外接框 = 198×68（图内像素），用轴心六角 + 红盘外沿反解出
##   那张图对游戏画面的变换（缩放 0.918、偏移 13.7/−230.0），换算到游戏坐标即
##   215.7×74.1、外接框中心落在轴心右侧 28.9、上方 195.4 处（轴心 =(185,570)）。
##   贴图内容 bbox 是 149×47（画布 208×213，箭头只画在左上角），所以两个方向
##   的缩放不一样（1.447 / 1.577）—— 手绘那支本来就比贴图更"耸"一点，等比缩放
##   会矮 7px。横竖分开给才能让外接框真正重合；再大的改动请连着这组数一起改。
const ARROW_CONTENT_BOX := Rect2(43.0, 30.0, 149.0, 47.0)
const ARROW_BOX_SIZE := Vector2(215.7, 74.1)
const ARROW_BOX_CENTER := Vector2(28.9, -195.4)


func _draw_arrow_hint() -> void:
	if _arrow_k <= 0.02 or _snapped or not _rope.is_empty():
		return
	var tex := Stage2Assets.tex(Stage2Assets.REEL_HINT_ARROW)
	if tex == null:
		return
	var c: Vector2 = _reel_home if _reel != null else Vector2.ZERO
	var s := Vector2(ARROW_BOX_SIZE.x / ARROW_CONTENT_BOX.size.x,
			ARROW_BOX_SIZE.y / ARROW_CONTENT_BOX.size.y)
	# 贴图里「箭头本体」的中心（画布左上角那块），对位按它算，不按画布中心
	var vis: Vector2 = ARROW_CONTENT_BOX.get_center()
	# 箭头朝左，就往它指的那一侧晃，像在替玩家起个手
	var sway: float = sin(t * 1.7) * 4.0
	var pulse: float = 0.82 + 0.18 * Vfx.breathe(t, 0.35)
	var pos: Vector2 = c + ARROW_BOX_CENTER + Vector2(sway, 0.0) - vis * s
	draw_texture_rect(tex, Rect2(pos, tex.get_size() * s), false,
			Color(1.0, 1.0, 1.0, _arrow_k * pulse))


# 这里原来还有一条 _draw_line()：从轴心笔直拉向天空的一段白线。
# 它不知道风筝在哪儿，放出去多少也只是一条直线 —— 换上真风筝之后，
# 「线」由关卡的景照着风筝的位置画（ParkStage._draw_string），断线之后由
# RopeLayer 接着画。线轴自己只留那道进度弧。
