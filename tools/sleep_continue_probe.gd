extends Node
## 一周目第三关「睡吧」：退出后点「继续游戏」，画面是否留下上一段的残影。
##
## 用法：godot --headless --path . res://tools/sleep_continue_probe.tscn
##      （出图：加 `--path . --resolution 1280x720 ... -- --shots`）
##
## 背景：这一关的景（妈妈的手 / 柜面药瓶 / 竖相框 / 夜景）**只由存档的完成标记决定**。
## 「继续游戏」走的是 LevelDirector.start_game()（不读快照、只跳到第一个还有事可做的关），
## 「读档」走的是 restore_snapshot()（会发 game_restored）。以前景的重建只挂在
## game_restored 上，于是在「继续游戏」时景停在 3.1 的初值：妈妈的手一直举着，
## 而交互已经解锁到 3.8 —— 屏幕上就是一只不该出现的手。
##
## 两个用例：
##   A 停在 3.4（灯 + 毛巾做完，药还没）→ 手必须收了、柜面药瓶/糖/瓶盖要露出来
##   B 停在 3.8（只剩填词）→ 手收、竖相框、夜景、抽屉收起
## 任何一条不成立就 FAIL。

const LIGHT := &"mem08b_light"
const TOWEL := &"mem08b_towel"
const MEDICINE := &"mem08b_medicine"
const WORDS := &"mem08b_words"
const WIND := &"mem08b_wind"
const LAMP := &"mem08b_lamp"
const SLEEP := &"mem08b_sleep"

var _fail: int = 0
var _shots: bool = false


func _ready() -> void:
	_shots = _has("--shots")
	await LevelDirector.ensure_ready()

	await _case("A · 停在 3.4", [MEDICINE, WORDS, WIND, LAMP, SLEEP], func(stage: Node) -> void:
		_expect_faded(stage.get_node("Panels/RightHand") as Sprite2D, "A 妈妈的手")
		_expect_shown(stage.get_node("Panels/RightShelf") as Sprite2D, "A 柜面")
		_expect_shown(stage.get_node("Items/Bottle") as Sprite2D, "A 药瓶")
		# 3.2–3.4 全程只有中缝那张相框；右下角那块棕只属于 3.3 妈妈那句台词，
		# 重进 3.4 必须已经退干净（不然抽屉被整块盖住）。
		_expect_shown(stage.get_node("FrameTall") as Sprite2D, "A 只有中缝的相框")
		_expect_faded(stage.get_node("FrameSplit") as Sprite2D, "A 带横档的相框")
		_expect_faded(stage.get_node("Panels/DimBlock") as Sprite2D, "A 右下角的棕色块")
		# 3.4 药这件一解锁就会喊 medicine_open，景里摆的那颗糖要让位给交互件自带的那颗
		# （两颗同位置会叠成双影），所以这里要的是「收掉」，不是「在」。
		_expect_faded(stage.get_node("Items/Candy"), "A 景里的糖已让位")
		_expect_faded(stage.get_node("Panels/RightNight") , "A 夜景不该在"))

	await _case("B · 停在 3.8", [SLEEP], func(stage: Node) -> void:
		_expect_faded(stage.get_node("Panels/RightHand") as Sprite2D, "B 妈妈的手")
		_expect_shown(stage.get_node("FrameTall") as Sprite2D, "B 竖相框")
		_expect_faded(stage.get_node("FrameSplit") as Sprite2D, "B 双格相框")
		_expect_shown(stage.get_node("Panels/RightNight") as Sprite2D, "B 夜景")
		_expect_faded(stage.get_node("Panels/RightDrawers"), "B 抽屉"))
	if _shots:
		await _shot("sleep_continue_b")
	print("[sleep-continue] %s  fail=%d" % ["OK" if _fail == 0 else "FAILED", _fail])
	get_tree().quit(1 if _fail > 0 else 0)


## 一次用例：把一周目**除 pending 之外**的交互全标完成 → 让「继续游戏」落回这一关
## → 用「继续游戏」那条入口进关 → 检查景。
##
## 这里直接 start_game(&"memory_08") 而不是 start_game(&"")：真实的「继续游戏」会先按
## 关卡表落到 07c 那段 CG（CG 的 interact_order 是空的，_first_pending_in 见到就停），
## 演完再由 LevelDirector 原样 start_game 到这一关 —— 与这里走的**是同一段代码**，
## 只是省掉前面那段 CG 的十几秒。
func _case(label: String, pending_ids: Array, verify: Callable) -> void:
	GameGlobal.wipe_save()
	GameGlobal.begin_new_dream()
	_mark_everything_but(pending_ids)
	var ok: bool = await LevelDirector.start_game(&"memory_08", 1)
	if not ok:
		_fail += 1
		print("[sleep-continue] %s 起不来（start_game 返回 false）" % label)
		return
	var entry := LevelDirector.get("_current_entry") as Node
	if entry == null or String(entry.name) != "LevelMemory08v2":
		_fail += 1
		print("[sleep-continue] %s 进的不是睡吧：%s" % [label, entry.name if entry != null else "<null>"])
		return
	# 等白转场退干净 + 景自己把开场那一下走完
	await _wait(2.2)
	var stage := entry.get_node_or_null("Stage")
	if stage == null:
		_fail += 1
		print("[sleep-continue] %s 找不到 Stage" % label)
		return
	print("[sleep-continue] —— %s" % label)
	verify.call(stage)


## 一周目整张关卡表里、除 pending 之外的所有交互都标成已完成。
## 只标 memory_08 自己的没用：start_game 会从第一关开始找「还有事可做」的那一关，
## 前面的关没标完就会被它先选中。
func _mark_everything_but(pending: Array) -> void:
	var idx := load("res://resources/index/level_index.tres") as LevelIndex
	if idx == null:
		_fail += 1
		print("[sleep-continue] 关卡总表读不出来")
		return
	for d in idx.level_list():
		for id in d.interact_order:
			if pending.has(id):
				continue
			GameGlobal.mark_interact_done(id, d.run_kind)


func _expect_faded(node: Node, what: String) -> void:
	if node == null:
		_fail += 1
		print("  FAIL %s：节点不存在" % what)
		return
	var a: float = 1.0
	if node is CanvasItem:
		a = (node as CanvasItem).modulate.a
		if (node as CanvasItem).visible == false:
			a = 0.0
	if a > 0.02:
		_fail += 1
		print("  FAIL %s 还在画面上（alpha=%.2f）" % [what, a])
	else:
		print("  PASS %s 已收掉" % what)


func _expect_shown(node: Node, what: String) -> void:
	if node == null:
		_fail += 1
		print("  FAIL %s：节点不存在" % what)
		return
	var ci := node as CanvasItem
	if ci == null:
		return
	if not ci.visible or ci.modulate.a < 0.98:
		_fail += 1
		print("  FAIL %s 没露出来（visible=%s alpha=%.2f）"
				% [what, str(ci.visible), ci.modulate.a])
	else:
		print("  PASS %s 在" % what)


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec, false).timeout


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png("res://docs/shots/%s.png" % name)
	print("[sleep-continue] shot ", name)


func _has(arg: String) -> bool:
	return OS.get_cmdline_user_args().has(arg)
