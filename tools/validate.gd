extends SceneTree
## 一次性校验脚本（不属于游戏运行时代码）：
##   godot --headless --script res://tools/validate.gd
## 把每份数据资源与每个场景都真加载一遍，把字段打印出来，任何解析失败都会立刻暴露。

const RESOURCES := [
	"res://resources/environments/env_kitchen.tres",
	"res://resources/environments/env_yard.tres",
	"res://resources/environments/env_meadow.tres",
	"res://resources/environments/env_room.tres",
	"res://resources/environments/env_desk.tres",
	"res://resources/environments/env_cry.tres",
	"res://resources/environments/env_cg_sky.tres",
	"res://resources/interact_data/mem01_basket.tres",
	"res://resources/interact_data/mem02_laundry.tres",
	"res://resources/interact_data/mem03_sun.tres",
	"res://resources/interact_data/mem05_lie_down.tres",
	"res://resources/interact_data/mem04_musicbox.tres",
	"res://resources/interact_data/mem04_notes.tres",
	"res://resources/interact_data/mem06_craft.tres",
	"res://resources/interact_data/mem07_wind.tres",
	"res://resources/interact_data/mem07_reel.tres",
	"res://resources/interact_data/mem07_candy.tres",
	"res://resources/level_data/memory_01.tres",
	"res://resources/level_data/memory_02.tres",
	"res://resources/level_data/memory_03.tres",
	"res://resources/level_data/memory_04.tres",
	"res://resources/level_data/memory_05.tres",
	"res://resources/level_data/memory_06.tres",
	"res://resources/level_data/memory_07.tres",
	"res://resources/level_data/memory_07b.tres",
	"res://resources/level_data/memory_07c_kite_away.tres",
	"res://resources/ui/menu_data.tres",
	"res://resources/ui/episode_ending_data.tres",
	"res://resources/index/level_index.tres",
	# 第二周目（第一关）
	"res://resources/environments_ng/env_ng_ward.tres",
	"res://resources/interact_data_ng/ng01_musicbox.tres",
	"res://resources/interact_data_ng/ng01_towel.tres",
	"res://resources/interact_data_ng/ng01_oximeter.tres",
	"res://resources/interact_data_ng/ng01_blanket.tres",
	"res://resources/level_data_ng/ng_01_hands.tres",
	# 第二周目（第二关）
	"res://resources/environments_ng/env_ng_fall.tres",
	"res://resources/interact_data_ng/ng02a_machine.tres",
	"res://resources/interact_data_ng/ng02a_nurse.tres",
	"res://resources/interact_data_ng/ng02a_hand.tres",
	"res://resources/interact_data_ng/ng02a_jar.tres",
	"res://resources/level_data_ng/ng_02_fall.tres",
	# 第二周目（R2.8 续：医生办公室 → 护士站缴费）
	"res://resources/environments_ng/env_ng_office.tres",
	"res://resources/level_data_ng/ng_02b_office.tres",
	"res://resources/level_data_ng/ng_02c_nurse.tres",
	# 第二周目（第三~五关：护士段 / 床帘外 / 结局 CG —— 第五关已由 R3.6 移植版替换）
	"res://resources/environments_ng/env_ng_ending.tres",
	"res://resources/level_data_ng/ng_05_ending.tres",
	"res://resources/index/level_index_ng.tres",
]

const SCENES := [
	"res://scenes/menu/MainMenu.tscn",
	"res://scenes/menu/MenuItem.tscn",
	"res://scenes/ui/PauseMenu.tscn",
	"res://scenes/ui/SettingsPanel.tscn",
	"res://scenes/ui/SaveSlotsPanel.tscn",
	"res://scenes/global_ui/GlobalTransition.tscn",
	"res://scenes/global_ui/NarrationBox.tscn",
	"res://scenes/global_ui/GlobalFilter.tscn",
	"res://scenes/global_ui/HighlightEffect.tscn",
	"res://scenes/levels_ng/ng_level_01_hands.tscn",
	"res://scenes/interact_prefabs_ng/InteractNg_MusicBox.tscn",
	"res://scenes/interact_prefabs_ng/InteractNg_Towel.tscn",
	"res://scenes/interact_prefabs_ng/InteractNg_Oximeter.tscn",
	"res://scenes/interact_prefabs_ng/InteractNg_Blanket.tscn",
	"res://scenes/levels_ng/ng_level_02_fall.tscn",
	"res://scenes/levels_ng/ng_level_02b_office.tscn",
	"res://scenes/levels_ng/ng_level_02c_nurse.tscn",
	"res://scenes/cg/ng_ending_entry.tscn",
	"res://scenes/ending/NgEndingCG.tscn",
	"res://scenes/interact_prefabs/Interact_Touch.tscn",
	"res://scenes/interact_prefabs/Interact_Melody.tscn",
	"res://scenes/interact_prefabs/Interact_FillWord.tscn",
	"res://scenes/interact_prefabs/Interact_Sort.tscn",
	"res://scenes/interact_prefabs/Interact_LieDown.tscn",
	"res://scenes/interact_prefabs/Interact_Craft.tscn",
	"res://scenes/interact_prefabs/Interact_Offer.tscn",
	"res://scenes/interact_prefabs/Interact_Choose.tscn",
	"res://scenes/interact_prefabs/Interact_Reel.tscn",
	"res://scenes/levels/level_memory_01.tscn",
	"res://scenes/levels/level_memory_02.tscn",
	"res://scenes/levels/level_memory_03.tscn",
	"res://scenes/levels/level_memory_04.tscn",
	"res://scenes/levels/level_memory_05.tscn",
	"res://scenes/levels/level_memory_06.tscn",
	"res://scenes/levels/level_memory_07.tscn",
	"res://scenes/levels/level_memory_07_cry.tscn",
	"res://scenes/cg/cg_kite_away.tscn",
	"res://scenes/ending/EpisodeEnding.tscn",
]

var _bad: int = 0


func _initialize() -> void:
	print("================ 资源 ================")
	for path in RESOURCES:
		var res: Resource = load(path)
		if res == null:
			_fail("加载失败：" + path)
			continue
		_describe(path, res)

	print("================ 场景 ================")
	for path in SCENES:
		var packed: PackedScene = load(path)
		if packed == null:
			_fail("场景加载失败：" + path)
			continue
		var inst := packed.instantiate()
		if inst == null:
			_fail("场景实例化失败：" + path)
			continue
		print("OK  ", path, "  root=", inst.name, " (", inst.get_class(), ")")
		_print_tree(inst, 1)
		inst.free()

	print("================ 结果 ================")
	print("FAILED: ", _bad)
	quit(1 if _bad > 0 else 0)


func _describe(path: String, res: Resource) -> void:
	if res is InteractData:
		var d: InteractData = res
		print("OK  ", path)
		print("     id=", d.interact_id, " title=", d.title,
				" options=", d.option_list().size(),
				" lines=", d.line_list().size(),
				" tail=", d.tail_list().size(),
				" rounds=", d.round_list().size(),
				" sfx_seq=", d.sfx_sequence.size())
		for o in d.option_list():
			print("       - ", o.option_id, " art=", o.art_id,
					" correct=", o.correct, " variant=", o.variant,
					" label='", o.label, "' lines=", o.line_list().size(),
					" preview=", o.hold_preview, " makes=", o.produced_art)
		for r in d.round_list():
			print("       * round words=", r.words, " lines=", r.line_list().size())
		# 二周目多步交互：步骤表不能是空的（否则那件东西点不动）
		var steps := d.step_list()
		if not steps.is_empty():
			print("       steps=", steps.size(),
					" kinds=", steps.map(func(x): return x.kind))
		for st in steps:
			if st.needs_target() and not st.has_target():
				_fail("%s 的 %s 步骤没有 target_path" % [path, st.kind])
	elif res is LevelData:
		var l: LevelData = res
		print("OK  ", path, " key=", l.level_key, " title=", l.title,
				" order=", l.interact_order, " scene=",
				"<none>" if l.scene == null else l.scene.resource_path)
		if l.scene == null:
			_fail("LevelData 没有绑定场景：" + path)
		if l.environment == null:
			_fail("LevelData 没有环境状态：" + path)
	elif res is LevelIndex:
		var idx: LevelIndex = res
		print("OK  ", path, " levels=", idx.level_list().size(),
				" keys=", idx.level_list().map(func(x): return x.level_key))
	elif res is InteractIndex:
		var ii: InteractIndex = res
		print("OK  ", path, " datas=", ii.data_list().size())
	elif res is MenuData:
		var m: MenuData = res
		print("OK  ", path, " entries=", m.entry_list().size(),
				" labels=", m.entry_list().map(func(x): return x.label))
	elif res is EpisodeEndingData:
		var e: EpisodeEndingData = res
		print("OK  ", path, " subtitle=", e.subtitle,
				" black=", e.black_hold, " reveal=", e.reveal_time)
	elif res is EnvironmentState:
		var env: EnvironmentState = res
		print("OK  ", path, " music=", env.music_db, " monitor=", env.monitor_db,
				" focus=", env.focus_duration)
	else:
		print("OK  ", path, " (", res.get_class(), ")")


func _print_tree(node: Node, depth: int) -> void:
	for child in node.get_children():
		var line := "  ".repeat(depth) + "- " + String(child.name) \
				+ " [" + child.get_class() + "]"
		if child is Sprite2D and (child as Sprite2D).texture == null:
			line += "  (无贴图)"
		# 这里刻意不写 `is BaseInteract`：validate 是 --script 启动的，它的编译
		# 早于 autoload 注册，一旦它依赖 BaseInteract，BaseInteract 就会在那个
		# 时刻被编译，AudioDirector 这类 autoload 标识符一个都认不出来。
		# 用鸭子类型读 data，和 LevelDirector 对交互的处理方式保持一致。
		var it_data: Variant = child.get("data")
		if it_data is InteractData:
			var d := it_data as InteractData
			line += "  data=" + String(d.interact_id)
			if d.interact_id.is_empty():
				_fail("交互实例的 InteractData 没有 id：" + String(child.name))
		elif child.has_method("hint_center") and child.get("data") == null:
			line += "  data=<none>"
			_fail("交互实例没有 data：" + String(child.name))
		print(line)
		_print_tree(child, depth + 1)


func _fail(msg: String) -> void:
	_bad += 1
	printerr("FAIL: " + msg)
