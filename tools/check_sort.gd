extends Node
## 一次性检查（开发用）：晾衣架的「进门即乱」「进门即在摇」与「四件由短到长」。
##   godot --headless --path . res://tools/check_sort.tscn
##
## 四件事：
##   1. 进关第一帧就已经是打乱的样子（不是先摆好、解锁那一帧才跳乱）
##   2. 进关第一帧就已经在风里 —— 锁着的时候 process 也在跑，
##      姿势（x 偏移 + 角度）不是正的，不用等解锁才起步
##   3. 每件都在自己的槽位上（_x 与 initial_slots 对得上）
##   4. 四件的长度按数据顺序严格递增 —— 换成新美术后这条最先被撞坏

var _fail: int = 0


func _ready() -> void:
	var packed: PackedScene = load("res://scenes/levels/level_memory_02.tscn")
	var inst := packed.instantiate()
	# 不挂到树上：BaseInteract._ready 依赖 LevelDirector 等运行时环境；
	# 手动跑一遍排序预制体的初始化路径即可（_on_ready 里已经做了全部摆放）。
	var laundry: Node = null
	for child in inst.get_node("Interacts").get_children():
		if child is InteractSort:
			laundry = child
			break
	if laundry == null:
		printerr("[check] FAIL: 找不到 InteractSort")
		get_tree().quit(1)
		return

	# 挂到树上让 _ready 跑起来，但不需要 LevelDirector（不会 unlock）
	add_child(inst)
	await get_tree().process_frame

	var items: Array = laundry.get("_items")
	var slots: Array = laundry.get("_slot_of_item")
	var xs: Array = laundry.get("_x")

	var lengths: Array[float] = []
	var sway := 0.0
	for i in range(items.size()):
		var s: Sprite2D = items[i]
		var length: float = float(laundry.call("_length_of", i))
		lengths.append(length)
		var expect: float = float(laundry.call("_slot_x", int(slots[i])))
		var logical: float = float(xs[i])
		var w: float = float(s.texture.get_width() if s.texture != null else 0) * s.scale.x
		print("[check] item", i, " slot=", slots[i], " pos=", s.position,
				" rot=", s.rotation, " w=", w, " h=", length)
		# 槽位算的是「逻辑位置」：_x 才是摆位，node.position 还要叠上风的偏移
		if absf(logical - expect) > 0.01:
			_expect(false, "件 %d 没落在槽 %d 的 x=%.0f 上（实际 %.0f）"
					% [i, slots[i], expect, logical])
		if absf(s.position.x - logical) > 2.0:
			_expect(false, "件 %d 的 x 偏离了自己的槽 %.1f px"
					% [i, s.position.x - logical])
		sway += absf(s.position.x - logical) + absf(s.rotation)

	# 1. 乱序：槽位里的件号不能正好是 0,1,2,3
	var in_order := true
	for slot in range(slots.size()):
		var idx: int = int(slots.find(slot))
		if idx != slot:
			in_order = false
	print("[check] 进门已打乱 = ", not in_order)
	_expect(not in_order, "进关时是排好的一排，初始乱序没生效")

	# 2. 进门即在风里：锁着的时候 process 也得在跑，且第一帧的姿势不是正的
	print("[check] 进关即在摇 = ", sway > 0.02, "（偏移合计 %.3f）" % sway)
	_expect(bool(laundry.is_processing()),
			"锁着的时候 process 被关掉了 —— 衣服会僵到解锁那一帧才起步")
	_expect(sway > 0.02, "进关第一帧四件都还在正位上 —— 摇曳没有从第一帧开始")

	# 3. 长度严格递增
	for i in range(lengths.size() - 1):
		_expect(lengths[i] < lengths[i + 1],
				"件 %d(%.0f) 不比件 %d(%.0f) 短 —— 排序判定会排不出来"
				% [i, lengths[i], i + 1, lengths[i + 1]])

	if _fail == 0:
		print("[check] OK")
	get_tree().quit(0 if _fail == 0 else 1)


func _expect(ok: bool, msg: String) -> void:
	if ok:
		return
	_fail += 1
	printerr("[check] FAIL: " + msg)
