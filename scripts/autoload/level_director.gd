extends Node
## LevelDirector（Autoload）
##
## 关卡调度 + 全局转场 + 全局 UI 管理。
## 不写剧情、不做交互校验 —— 它只认三件事：
##   1. LevelEntry 上报的 LevelData 与交互表
##   2. 交互发来的 interact_completed(interact_id, variant)
##   3. LevelEntry 发来的 level_local_finished
##
## 全局 UI（白转场 / 旁白 / 高亮 / 二周目注释）都由它实例化到 root 根节点，
## 既不属于菜单场景，也不属于任何关卡场景。
##
## 注意：本文件对关卡与交互只用 Node + 鸭子类型，不写 LevelEntry / BaseInteract 类型标注 ——
## 那两个脚本会反过来引用本 Autoload，静态类型标注会形成编译环。

signal level_started(level_key: StringName)
signal interact_completed(interact_id: StringName, variant: StringName)
## 选对的那一刻（早于 interact_completed，也不等台词念完）。
## 关卡里自己演自己的景（草地的太阳）订阅它，才不会被字幕拖住。
signal interact_answered(interact_id: StringName, variant: StringName)
## 预览分支演完、退回选择状态。关卡的景靠它把自己收回去（绿太阳落下、雾散、天亮）。
signal interact_reverted(interact_id: StringName, variant: StringName)
signal level_finished(level_key: StringName)
signal dream_finished
signal menu_returned
## 读档完成（关卡已重新装好、交互状态已还原）
signal game_restored(level_key: StringName)

## 调试：设成 "memory_02" 之类的关卡键可直接跳过菜单进场；发布版本必须置空。
const DEBUG_START_LEVEL := ""

const LEVEL_INDEX_PATH := "res://resources/index/level_index.tres"
## 二周目是另一套场景、另一张表 —— 一周目的那张一个字都不动。
const LEVEL_INDEX_NG_PATH := "res://resources/index/level_index_ng.tres"
## 结局页：第三大关之后落在黑白现实里（策划书 5:15–5:30）。
const ENDING_SCENE := preload("res://scenes/ending/EpisodeEnding.tscn")
const TRANSITION_SCENE := preload("res://scenes/global_ui/GlobalTransition.tscn")
const NARRATION_SCENE := preload("res://scenes/global_ui/NarrationBox.tscn")
const DIALOGUE_SCENE := preload("res://scenes/global_ui/DialogueBubble.tscn")
## 底部那版对话框（左立绘 + 右宽气泡）：和右侧竖气泡是同一套接口的两个 presenter
const SPEECH_SCENE := preload("res://scenes/global_ui/SpeechPanel.tscn")
const FRAME_SCENE := preload("res://scenes/global_ui/GameFrame.tscn")
const FILTER_SCENE := preload("res://scenes/global_ui/GlobalFilter.tscn")
const HIGHLIGHT_SCENE := preload("res://scenes/global_ui/HighlightEffect.tscn")
const PAUSE_SCENE := preload("res://scenes/ui/PauseMenu.tscn")
## 二周目结尾那行字（黑底白字，只停三秒）

## CG 进场后等多久才开演：白转场退干净（0.55 + 0.9 秒）之后才开始，
## 否则最前面那两个镜头全被白光吃掉，观众一睁眼风筝已经在脸上了。
const CUTSCENE_LEAD_IN := 1.45

var _index: LevelIndex = null
var _index_ng: LevelIndex = null
## 当前这一局属于第几周目（1 / 2）。关卡自己也会在 LevelData.run_kind 里声明一次，
## 两边不一致时以 LevelData 为准（装关时对齐）。
var _current_run: int = 1

var _world: Node2D = null
var _transition: GlobalTransition = null
var _narration: NarrationBox = null
var _bubble: DialogueBubble = null
## 底部对话框（SpeechPanel）：只有 LevelData.dialogue_bottom 的关卡用它
var _panel: SpeechPanel = null
var _panel_layer: CanvasLayer = null
var _frame: GameFrame = null
var _gate: DialogueGate = null
## 回归工具可能在全局层建好之前就设它，先记着，建好再应用
var _auto_advance_wanted: bool = false
## 这一关的台词画在哪：false = 底部旁白，true = 对话框（来自 LevelData）
var _dialogue_box: bool = false
## 对话框摆在哪：false = 右侧竖气泡，true = 屏幕底部那条宽气泡
var _dialogue_bottom: bool = false
var _filter: GlobalFilter = null
var _highlight: HighlightEffect = null
var _pause: Node = null
## 关卡自带的字幕呈现者（二周目第一关的画面内气泡）。
## 台词照旧走 DialogueGate，只是「画在哪」由关卡自己决定 —— 策划书要求气泡
## 跟着柜子 / 手臂 / 被子走，全局那两套写死的位置做不到。
var _level_presenter: Object = null

var _layers_ready: bool = false
var _menu: Node = null
var _current_entry: Node = null
var _current_data: LevelData = null
var _interacts: Dictionary = {}      # interact_id -> BaseInteract
var _data_by_id: Dictionary = {}     # interact_id -> InteractData
var _busy: bool = false
## 每换一关就 +1。用来让「上一关残留的协程」失效，避免旧关卡迟到的解锁碰到新关卡的节点。
var _level_serial: int = 0
## 每开始一串新台词就 +1。正在念的那一串发现号变了就自己停下 ——
## 否则「开场白还在念，玩家已经答完」时，两串字幕会叠在一起抢同一个 Label。
var _lines_serial: int = 0
## 忙的时候收到的「本关结束」先记下来，等手头这段转场做完再处理
var _pending_finish: bool = false
## 读档时暂存快照：_mount_level 装好关卡后由 register_level 取走
var _restore_pending: Dictionary = {}
## 开场演出是否已经放完。关卡在把它切进"可以玩了"的那一刻喊 release_intro_now()，
## 之后 _begin_intro 就不必把 intro_ready_delay 熬完 —— 中途重进这一关时，
## 开场根本没有播，不该让玩家对着画面干等五秒。
var _intro_released: bool = false
## 有一轮「等 settle 秒再解锁下一件」正在跑吗。景喊 release_settle_now() 时
## 只放行这一轮 —— 关卡静止 / 读档时喊过来不该凭空解锁别的交互。
var _settle_pending: bool = false
## 这一轮的解锁已经由景在演出收尾的那一帧亲自放行（原协程不许再解锁一次）。
var _settle_released: bool = false
## 每开始一轮 settle 等待就 +1：后一轮完成会把旧协程作废，免得旧定时器
## 到点以后误把「已经交给玩家的下一件」再解锁一次。
var _settle_serial: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_index = _read_index()
	_index_ng = _read_index_ng()
	# 旧档补账要读两张表与 GameGlobal 的账本，放到帧末做，别拖慢启动
	_backfill_watched_ledgers.call_deferred()
	# Autoload 的 _ready 里 root 正在装配子节点，加子节点必须推迟一帧
	_build_global_layers.call_deferred()
	if DEBUG_START_LEVEL != "":
		_boot_debug.call_deferred()


func _boot_debug() -> void:
	await ensure_ready()
	start_game(StringName(DEBUG_START_LEVEL))


## 等全局层挂好（开始界面第一次出现时用）
func ensure_ready() -> void:
	while not _layers_ready:
		await get_tree().process_frame


# ---------------------------------------------------------------- 全局层

func _build_global_layers() -> void:
	var root := get_tree().root

	_world = Node2D.new()
	_world.name = "DreamWorld"
	root.add_child(_world)

	_filter = FILTER_SCENE.instantiate() as GlobalFilter
	_filter.visible = false
	root.add_child(_filter)

	_highlight = HIGHLIGHT_SCENE.instantiate() as HighlightEffect
	root.add_child(_highlight)

	_narration = NARRATION_SCENE.instantiate() as NarrationBox
	root.add_child(_narration)

	_bubble = DIALOGUE_SCENE.instantiate() as DialogueBubble
	root.add_child(_bubble)

	# 底部对话框自己是一层（和控制节点分开：Control 没有 layer，
	# 而它必须压在旁白层之上、暂停菜单之下）
	_panel_layer = CanvasLayer.new()
	_panel_layer.name = "SpeechLayer"
	_panel_layer.layer = 21
	root.add_child(_panel_layer)
	_panel = SPEECH_SCENE.instantiate() as SpeechPanel
	_panel_layer.add_child(_panel)

	_gate = DialogueGate.new()
	_gate.name = "DialogueGate"
	_gate.auto_advance = _auto_advance_wanted
	root.add_child(_gate)

	# 画框在所有关卡之上、旁白之下：开盖甩出画幅的部分会被它切掉
	_frame = FRAME_SCENE.instantiate() as GameFrame
	root.add_child(_frame)

	_transition = TRANSITION_SCENE.instantiate() as GlobalTransition
	root.add_child(_transition)

	# 暂停界面永远在所有全局层之上（layer 40），并且自己处理 process_mode = ALWAYS
	_pause = PAUSE_SCENE.instantiate()
	root.add_child(_pause)

	_layers_ready = true


func _read_index() -> LevelIndex:
	return _load_index(LEVEL_INDEX_PATH)


func _read_index_ng() -> LevelIndex:
	return _load_index(LEVEL_INDEX_NG_PATH)


func _load_index(path: String) -> LevelIndex:
	if not ResourceLoader.exists(path):
		push_warning("找不到关卡总表：" + path)
		return null
	return load(path) as LevelIndex


## 从 `start` 开始往后找第一个「还有没做完的」关卡。
## 全做完就返回最后一关 —— 让它正常走结局，而不是凭空跳到一个不存在的地方。
##
## 「做完了」对两种关的判据不同：
##   · 有交互的关 —— interact_order 里每一件都记在账上（completed / completed_ng）
##   · 纯过场关（interact_order 为空）—— 看「看过」账本（GameGlobal.is_level_watched）
##
## 以前这里对过场关一律 `return d`，等于认定「表里第一段过场永远还有事可做」。
## 于是二周目打完第三关退出、再点「继续游戏」时，续玩点落在办公室 / 护士站上：
## 它们早看过了，却因为是空交互表被选中，重放一遍之后后面那一关（抢救）已经全做完 ——
## 整关跳过，直接跳结局。一周目同一处是风筝飞走那段 CG（memory_07_kite_away）。
func _first_pending_in(idx: LevelIndex, start: LevelData) -> LevelData:
	if idx == null or start == null:
		return start
	var all := idx.level_list()
	var i := idx.index_of(start.level_key)
	if i < 0:
		return start
	for k in range(i, all.size()):
		var d := all[k]
		if d.interact_order.is_empty():
			if GameGlobal.is_level_watched(d.level_key, _run_of(d)):
				continue
			return d
		for id in d.interact_order:
			if not GameGlobal.is_interact_done(id, _run_of(d)):
				return d
	return all[all.size() - 1]


## 一份关卡数据属于第几周目。LevelData.run_kind 为 0 的是老数据（一周目那批），
## 按当前这一局算 —— 和 is_interact_done(id, 0) 走 clampi 得到的 1 是同一个结果。
func _run_of(d: LevelData, fallback: int = 0) -> int:
	if d != null and d.run_kind > 0:
		return clampi(d.run_kind, 1, 2)
	return clampi(fallback if fallback > 0 else _current_run, 1, 2)


## 旧档补账：v0.9 之前的存档没有「看过」账本，纯过场关到底放没放过无从得知。
##
## 补账只补**能证明确实看过**的：关卡是按表顺着装的，跳不过去 ——
## 所以只要第 i 关之后第一段「有交互的关」里已经做过任意一件，
## 玩家就一定已经穿过第 i 关这段过场，记上。
## 拿不到这个证据（后面那一段一件都没做）就当没看过，
## 让「继续游戏」照样从这一段开始放 —— 宁可重放，不能漏看。
##
## 没有这一步，修好之后的第一次「继续游戏」还是会从办公室 / 护士站重放一遍，
## 看起来跟没修一样 —— 而玩家的档就是旧档。
func _backfill_watched_ledgers() -> void:
	for run_idx in [1, 2]:
		var run := int(run_idx)
		if _index_for(run) == null:
			continue
		if GameGlobal.has_watched_ledger(run):
			continue
		var all := _index_for(run).level_list()
		GameGlobal.ensure_watched_ledger(run)
		for i in range(all.size()):
			var d := all[i]
			if not d.interact_order.is_empty():
				continue
			if _passed_through(all, i, run):
				GameGlobal.mark_level_watched(d.level_key, run)


## 第 i 关之后第一段「有交互的关」里已经做过任意一件吗 —— 过场关补账的判据。
## 后面没有交互关了（结局 CG）也返回 true：能走到表尾，说明前面都穿过去了。
func _passed_through(all: Array[LevelData], i: int, run: int) -> bool:
	for k in range(i + 1, all.size()):
		var later := all[k]
		if later.interact_order.is_empty():
			continue
		for id in later.interact_order:
			if GameGlobal.is_interact_done(id, _run_of(later, run)):
				return true
		return false
	return true


## 某个周目该用哪张表。二周目的表还没建出来时退回到一周目，
## 免得「入梦」在半成品状态下把玩家丢进空场景。
func _index_for(run: int) -> LevelIndex:
	if clampi(run, 1, 2) == 2 and _index_ng != null:
		return _index_ng
	return _index


## 关卡总表里的第一关。「入梦」的起点不写死在脚本里，只看那张表的顺序。
func first_level_key(run: int = 0) -> StringName:
	var kind := run if run > 0 else _current_run
	var idx := _index_for(kind)
	if idx == null:
		return &""
	var all := idx.level_list()
	if all.is_empty():
		return &""
	return all[0].level_key


# ---------------------------------------------------------------- 菜单登记

func register_menu(menu: Node) -> void:
	_menu = menu


func unregister_menu(menu: Node) -> void:
	if _menu == menu:
		_menu = null


func is_dream_running() -> bool:
	return _current_entry != null


func is_busy() -> bool:
	return _busy


## 只有「梦真的在跑、且不在转场中」才允许开暂停
func can_pause() -> bool:
	return _current_entry != null and _current_data != null and not _busy


## 存档闸门：正在演「做完这一下」的动画 / 台词时不给存，
## 否则存下来的是一个没有 finish 的中间态，读回去会卡住。
func can_save() -> bool:
	if _current_entry == null or _current_data == null or _busy:
		return false
	for id in _interacts:
		var node := _interacts[id] as Node
		if node != null and node.has_method("is_resolving") \
				and bool(node.call("is_resolving")):
			return false
	return true


## 暂停时把「按住的拖拽」放开 —— 否则树一停，mouse up 永远送不到，
## 读档回来那件衣服会一直黏在鼠标上。
func cancel_active_gestures() -> void:
	for id in _interacts:
		var node := _interacts[id] as Node
		if node != null and node.has_method("cancel_gesture"):
			node.call("cancel_gesture")


## 暂停界面副标题用：当前关卡 / 当前交互的标题 key（显示时再 Loc.t）
func current_level_title_key() -> String:
	return _current_data.title if _current_data != null else ""


func current_interact_title_key() -> String:
	var id := current_interact_id()
	if id == &"":
		return ""
	var d: InteractData = _data_by_id.get(id)
	return d.title if d != null else ""


## 当前该被操作的交互：优先「已解锁且还没做完」，否则退到「第一个还没做的」。
## 存档与暂停副标题都用它，保证两边说的是同一件事。
func current_interact_id() -> StringName:
	if _current_data == null:
		return &""
	for id in _current_data.interact_order:
		var node := _interacts.get(id) as Node
		if node != null and bool(node.get("unlocked")) and not bool(node.get("solved")):
			return id
	for id in _current_data.interact_order:
		if not GameGlobal.is_interact_done(id, _current_run):
			return id
	return &""


## 给手动存档用：核心进度 + 此刻位置 + 每件交互的内部状态。
## 返回空字典 = 现在不该存（没有关卡 / 正在转场）。
func build_snapshot() -> Dictionary:
	if _current_entry == null or _current_data == null or _busy:
		return {}
	var snap := GameGlobal.snapshot_core()
	var live := current_interact_id()
	var interact_title := ""
	var d: InteractData = _data_by_id.get(live) if live != &"" else null
	if d != null:
		interact_title = d.title

	snap["saved_at"] = Time.get_datetime_string_from_system(false, true)
	snap["level_key"] = String(_current_data.level_key)
	snap["level_title"] = _current_data.title
	snap["interact_id"] = String(live)
	snap["interact_title"] = interact_title
	snap["level_finished"] = live == &""

	var states: Dictionary = {}
	for id in _interacts:
		var node := _interacts[id] as Node
		if node != null and node.has_method("save_state"):
			states[String(id)] = node.call("save_state")
	snap["states"] = states
	return snap


## 让全局白转场从白淡出（开始界面第一次出现时用）
func fade_in(dur: float = 1.2) -> void:
	await ensure_ready()
	await _transition.fade_to(0.0, dur)


# ---------------------------------------------------------------- 启动一关

## 菜单唯一入口：不换场景，唤醒梦境。
## 不传关卡键 = 从当前周目那张表的第一关开始。
## run_kind 传 0 = 用 GameGlobal.planned_run()（1 → 2 → 1 → 2 …… 由存档决定）。
##
## 返回 false = 这一次没能开演（正在转场 / 关卡键无效 / 场景装不起来）。
## 菜单靠这个返回值决定「要不要把选项解锁」——
## 以前这里是 void，菜单点完就先上锁，一旦 start_game 因为 _busy 提前 return，
## 锁就再也没人解，整张主菜单会静悄悄焊死（回主菜单的淡入里点一下就中招）。
func start_game(level_key: StringName = &"", run_kind: int = 0) -> bool:
	if _busy:
		return false
	# 先占坑再 await：两个同帧的点击不能都进到这里
	_busy = true
	_restore_pending = {}
	await ensure_ready()

	_current_run = clampi(run_kind if run_kind > 0 else GameGlobal.planned_run(), 1, 2)
	var idx := _index_for(_current_run)
	if level_key == &"":
		level_key = first_level_key(_current_run)
	var data := idx.find(level_key) if idx != null else null
	if data == null:
		push_error("关卡键无效：%s（第 %d 周目）" % [String(level_key), _current_run])
		_busy = false
		return false
	# 「入梦」永远从这一张表的第一关开始 —— 但如果那一关在存档里已经全做完
	# （昨天打完今天再进来），就从第一个还有事可做的关开始。
	# 否则玩家要先看十几秒他已经听过的收尾台词，才轮得到新的一关。
	data = _first_pending_in(idx, data)
	# 幕布盖上之前先把框定好，_mount_level() 里还会再兜一次
	if _frame != null:
		_frame.set_style(data.frame_style)

	var cover := _cover_color(data)
	await _transition.fade_to_color(1.0, 0.55, cover)
	_hide_menu()
	_clear_world()
	await _mount_level(data)
	# 关卡没装起来（数据没绑场景 / 加载失败 / 根节点脚本不对）：
	# 这时候菜单已经藏了、世界也清空了，必须把它放回来，否则玩家面对的是一块黑屏。
	if _current_entry == null:
		push_error("[LevelDirector] 关卡没装起来，退回主菜单：" + String(level_key))
		_show_menu()
		await _transition.fade_to_color(0.0, 0.6, cover)
		_busy = false
		return false
	await _transition.fade_to_color(0.0, 0.9, cover)
	_busy = false
	# 万一还是装上了一关「全都做完了」的（关卡里会喊 level_local_finished），
	# 这里把它接住，别让 _pending_finish 一直挂着。
	_finish_deferred_check()
	# 交互是「进场就能点」的，所以玩家完全可能在一片白里就把第一件事做完。
	# 那时候 _busy 还是 true，_on_level_finished 只能把它记成 _pending_finish ——
	# 这里补一次，否则那一声「本关结束」会永远没人处理，整关卡死。
	_finish_deferred_check()
	return true


## 这一关上下场用白还是黑。二周目全篇是「直接黑屏」，
## 一周目仍然是白光 —— 两种语法各自属于各自的梦，不互相借。
func _cover_color(data: LevelData) -> Color:
	if data != null and (data.fade_in_black or data.fade_out_black):
		return Color(0.0, 0.0, 0.0)
	return Color(1.0, 1.0, 1.0)


func _mount_level(data: LevelData) -> void:
	_level_serial += 1
	# 上一关遗留的「本关结束」不算数：新关卡刚挂上来就被判完成 = 整关凭空消失
	_pending_finish = false
	_intro_released = false
	_settle_pending = false
	_settle_released = false
	_current_data = data
	_dialogue_bottom = data.dialogue_bottom
	_dialogue_box = data.dialogue_box or data.dialogue_bottom
	if _panel != null:
		_panel.compact = data.dialogue_compact
		_panel.art_box = data.dialogue_art_box
		_panel.clear_now()
	# 画框样式是关卡数据里的开关（0 灰框 / 1 速写分镜框），脚本不认关卡键
	if _frame != null:
		_frame.set_style(data.frame_style)
	clear_narration()
	_interacts.clear()
	_data_by_id.clear()

	if data.scene == null:
		push_error("LevelData 没有绑定场景：" + String(data.level_key))
		return

	var packed: PackedScene = await _load_packed(data.scene.resource_path)
	if packed == null:
		push_error("关卡场景加载失败：" + data.scene.resource_path)
		return

	var entry := packed.instantiate() as Node
	if entry == null:
		push_error("关卡场景实例化失败：" + data.scene.resource_path)
		return
	# 两种根节点：有交互的关卡（LevelEntry）／只演一段就走的 CG（CutsceneEntry）。
	# 这里只认形状、不认类型 —— 和本文件对交互的处理方式一致。
	if not entry.has_method("list_interacts") and not entry.has_method("play_cutscene"):
		push_error("关卡根节点必须挂 level_entry.gd 或 cutscene_entry.gd")
		return

	entry.set("level_data", data)   # 场景本身不内嵌 LevelData，由这里注入，避免资源环
	# 关卡自己声明了周目就以它为准（两份关卡表混装时也不会错）
	if data.run_kind > 0:
		_current_run = data.run_kind
	_current_entry = entry
	_world.add_child(entry)         # entry._ready() 会回调 register_level()
	level_started.emit(data.level_key)


## 读档：装回存档里的那一关，并把每件交互的内部状态放回去。
## 与 start_game 的区别只有两点：
##   · 不播开场白（玩家已经听过，回到梦里不该再被念一遍）
##   · 解锁的是存档里那件交互，而不是「第一个没做的」
func restore_snapshot(snapshot: Dictionary) -> bool:
	if _busy or snapshot.is_empty():
		return false
	var level_key := StringName(String(snapshot.get("level_key", "")))
	var snap_run := clampi(int(snapshot.get("run", 1)), 1, 2)
	# 两段梦互不可读档：读到另一段梦的存档时直接拒绝，让 UI 给出提示。
	if snap_run != GameGlobal.planned_run():
		push_warning("[LevelDirector] 这个存档属于第 %d 周目，当前是第 %d 周目"
				% [snap_run, GameGlobal.planned_run()])
		return false
	var idx := _index_for(snap_run)
	var data := idx.find(level_key) if idx != null else null
	if data == null:
		push_error("[LevelDirector] 存档指向的关卡不存在：" + String(level_key))
		return false
	_current_run = snap_run

	await ensure_ready()
	if _frame != null:
		_frame.set_style(data.frame_style)
	_busy = true
	await _transition.fade_to(1.0, 0.5)
	_hide_menu()
	_clear_world()

	# 先回写核心进度，再装关：LevelEntry._ready() 会用 completed 判断「整关是否已做完」
	GameGlobal.apply_snapshot(snapshot)
	_restore_pending = snapshot.duplicate(true)
	await _mount_level(data)

	if _current_entry == null:
		_restore_pending = {}
		# 菜单和世界都已经藏掉/清掉了：读档失败必须把菜单放回来，
		# 否则玩家停在一块黑屏上，连暂停都打不开（_current_entry 已经没了）。
		_show_menu()
		_busy = false
		await _transition.fade_to(0.0, 0.6)
		return false

	await _transition.fade_to(0.0, 0.9)
	_busy = false
	game_restored.emit(level_key)
	_finish_deferred_check()
	return true


func _load_packed(path: String) -> PackedScene:
	if path.is_empty():
		return null
	# 保证这是一个协程，调用方可以无条件 await
	await get_tree().process_frame
	var err := ResourceLoader.load_threaded_request(path, "PackedScene")
	if err != OK:
		return load(path) as PackedScene

	while true:
		var status := ResourceLoader.load_threaded_get_status(path)
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			return ResourceLoader.load_threaded_get(path) as PackedScene
		if status == ResourceLoader.THREAD_LOAD_FAILED \
				or status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			push_error("异步加载失败：" + path)
			return null
		await get_tree().process_frame
	return null


# ---------------------------------------------------------------- 关卡登记（由 entry 在 _ready 里调用）

func register_level(entry: Node, data: LevelData, interacts: Dictionary) -> void:
	if data != null:
		_current_data = data
	_current_entry = entry
	_interacts = interacts

	_collect_data_by_id(entry)

	# 信号带上发送者：上一关的 LevelEntry 在被 queue_free 之前若又喊一声，
	# 也不能把刚装好的新关卡判成「已完成」。
	if not entry.has_meta("ld_wired"):
		entry.set_meta("ld_wired", true)
		entry.connect("interact_answered", _on_interact_answered.bind(entry))
		entry.connect("interact_reverted", _on_interact_reverted.bind(entry))
		entry.connect("interact_completed", _on_interact_completed)
		entry.connect("level_local_finished", _on_level_finished.bind(entry))

	_apply_environment(data.environment)

	var restore: Dictionary = _restore_pending
	_restore_pending = {}
	if restore.is_empty():
		_begin_intro()
	else:
		_restore_level(restore)


## CG 入场登记（由 CutsceneEntry._ready 调用）。
##
## 它和 register_level 的差别只有三处：没有交互表、不解锁 / 不高亮、
## 「演完了」由 CG 自己喊。转场、环境、旁白、下一关是谁，仍然全在这里。
## 读档落在一段 CG 上时照样从头放一遍 —— CG 不进进度，也没有「做到一半」。
func register_cutscene(entry: Node, data: LevelData) -> void:
	if data != null:
		_current_data = data
	_current_entry = entry
	_interacts.clear()
	_data_by_id.clear()

	if not entry.has_meta("ld_wired"):
		entry.set_meta("ld_wired", true)
		entry.connect("level_local_finished", _on_level_finished.bind(entry))

	_apply_environment(data.environment)
	_restore_pending = {}
	_begin_cutscene(entry)


## 白转场退干净之后再开演。台词仍然从数据里取：
## opening_lines 的 delay_before 就是这一段的分镜表（第几秒念哪一句）。
func _begin_cutscene(entry: Node) -> void:
	var serial := _level_serial
	await get_tree().create_timer(CUTSCENE_LEAD_IN, false).timeout
	if serial != _level_serial or entry != _current_entry:
		return
	if _current_data != null:
		play_lines(_current_data.opening_list())
	if entry.has_method("play_cutscene"):
		entry.call("play_cutscene")


## 把快照里的交互状态逐件放回去，然后只解锁存档里那一个。
## 顺序很重要：先 restore_state（内部步数），再 unlock（提示语才能选对「第一步 / 第二步」）。
func _restore_level(snapshot: Dictionary) -> void:
	var states: Dictionary = _dict_of(snapshot.get("states"))
	for id in _interacts:
		var node := _interacts[id] as Node
		if node == null or not node.has_method("restore_state"):
			continue
		var raw: Variant = states.get(String(id))
		if raw is Dictionary and not (raw as Dictionary).is_empty():
			node.call("restore_state", raw)

	var target := StringName(String(snapshot.get("interact_id", "")))
	var node := _interacts.get(target) as Node
	if node != null and not bool(node.get("solved")):
		node.call("unlock")
		_highlight.attach(node as Node2D)
	else:
		# 存档停在「这一关刚好做完」的那一瞬：让 LevelEntry 自己收尾
		_unlock_next()


func _dict_of(value: Variant) -> Dictionary:
	if value is Dictionary:
		return value as Dictionary
	return {}


## 把这一关里所有交互的 InteractData 建个索引，二周目注释与节奏参数都从这里取
func _collect_data_by_id(entry: Node) -> void:
	_data_by_id.clear()
	var list: Array = entry.call("list_interacts")
	for raw in list:
		var node := raw as Node
		if node == null:
			continue
		var d := node.get("data") as InteractData
		if d != null:
			_data_by_id[d.interact_id] = d


func _apply_environment(env: EnvironmentState) -> void:
	# 数据缺环境时宁可是干净的原色画面，也别把菜单 / 上一关的黑白带进这一关。
	if env == null:
		if _filter != null:
			_filter.call("reset_state")
			_filter.visible = false
		return
	if _narration != null:
		_narration.set_ink(env.narration_ink)
	_filter.call("reset_state")
	_filter.visible = true
	_filter.focus_in(env)
	AudioDirector.apply_environment(env)


func _begin_intro() -> void:
	var serial := _level_serial
	await get_tree().create_timer(0.35, false).timeout
	if serial != _level_serial:
		return
	# 开场演出还没演完（二周目第二关的窗外镜头）：这时候不解锁，
	# 否则玩家会在看天空的时候点到一个不在画面上的东西。
	if _current_data != null and _current_data.intro_ready_delay > 0.0:
		var waited := 0.0
		while not _intro_released and waited < _current_data.intro_ready_delay:
			await get_tree().create_timer(0.1, false).timeout
			waited += 0.1
			if serial != _level_serial:
				return
	# 先把手交给玩家，再让开场白慢慢说。
	# 以前这里是「await 开场台词 → 解锁」，等于拿字幕当锁：
	# 厨房那句 hold 5.0 + delay 0.8，玩家进门要干等近 6 秒才点得动篮子。
	# 字幕是氛围，不是门闩 —— 解锁在前，台词照常往下念（新台词会自动顶掉它）。
	_unlock_next()
	if _current_data != null:
		await play_lines(_current_data.opening_list())


# ---------------------------------------------------------------- 交互流转

func _on_interact_answered(interact_id: StringName, variant: StringName,
		entry: Node = null) -> void:
	# 旧关卡的迟到喊话丢掉（它可能是在被 queue_free 前最后喊的一声）
	if entry != null and entry != _current_entry:
		return
	interact_answered.emit(interact_id, variant)


func _on_interact_reverted(interact_id: StringName, variant: StringName,
		entry: Node = null) -> void:
	if entry != null and entry != _current_entry:
		return
	interact_reverted.emit(interact_id, variant)


func _on_interact_completed(interact_id: StringName, variant: StringName) -> void:
	GameGlobal.mark_interact_done(interact_id, _current_run)
	_settle_serial += 1
	var my_serial := _settle_serial
	_settle_released = false
	_settle_pending = true
	interact_completed.emit(interact_id, variant)

	var settle: float = 0.8
	var d: InteractData = _data_by_id.get(interact_id)
	if d != null:
		settle = d.settle

	var serial := _level_serial
	await get_tree().create_timer(settle, false).timeout
	# 换关、或这一轮已经被后面一次完成接替：旧定时器直接作废
	if serial != _level_serial or my_serial != _settle_serial:
		return
	_settle_pending = false
	# 景在演出收尾的那一帧已经喊过 release_settle_now() 解过锁，这里别再解一次
	if _settle_released:
		return
	_unlock_next()


## 解锁「下一个还没做的」交互；顺序完全来自 LevelData.interact_order
## 返回是否真的解锁了东西 —— 解不到就说明配置对不上，必须当场喊出来，
## 否则玩家会面对一个「什么都没有」的空关卡。
func _unlock_next() -> bool:
	if _current_data == null:
		return false
	for id in _current_data.interact_order:
		if GameGlobal.is_interact_done(id, _current_run):
			continue
		var node := _interacts.get(id) as Node
		if node == null:
			push_error("关卡 %s 的交互表里有 %s，但场景里找不到对应的交互（检查 InteractData.interact_id）"
					% [String(_current_data.level_key), String(id)])
			continue
		node.call("unlock")
		_highlight.attach(node as Node2D)
		return true
	_highlight.detach()
	return false


# ---------------------------------------------------------------- 关卡结束

func _on_level_finished(entry: Node = null) -> void:
	# 旧关卡的残留喊话直接丢掉
	if entry != null and entry != _current_entry:
		return
	if _busy:
		# 正在转场/装关，先记下来，等手头这段结束再处理，别把事件丢了
		_pending_finish = true
		return
	_busy = true

	var finished_key: StringName = _current_data.level_key if _current_data != null else &""
	# 纯过场关没有交互可记，进度只能落在关卡这一层：演完就记「看过」。
	# 不记的话「继续游戏」会把它当成还没做、再从头上放一遍（见 _first_pending_in）。
	if _current_data != null and _current_data.interact_order.is_empty():
		GameGlobal.mark_level_watched(finished_key, _current_run)
	level_finished.emit(finished_key)
	_highlight.detach()

	if _current_data != null:
		await play_lines(_current_data.closing_list())

	# 收尾压黑还是压白，由关卡数据决定：
	# 一周目只有第三大关「睡吧」压黑（策划书要求的第一次真正的黑屏），
	# 二周目三关全部压黑（每一关之间都是「上一关结束音收住的同一帧切黑」）。
	var cover := _cover_color(_current_data)
	if _current_data != null and _current_data.fade_out_black:
		await _transition.fade_to_color(1.0, 1.6, cover)
	else:
		await _transition.fade_to_color(1.0, 0.7, cover)
	clear_narration()
	_clear_world()

	var next := _next_level_data(finished_key, _current_run)
	if next != null:
		await _mount_level(next)
		await _transition.fade_to_color(0.0, 0.95, _cover_color(next))
		_busy = false
	else:
		await _show_ending()
	_finish_deferred_check()


## 忙的时候压下来的「本关结束」，现在补上
func _finish_deferred_check() -> void:
	if not _pending_finish:
		return
	_pending_finish = false
	_on_level_finished()


func _next_level_data(level_key: StringName, run: int = 0) -> LevelData:
	var idx := _index_for(run if run > 0 else _current_run)
	if idx == null:
		return null
	var all := idx.level_list()
	var i := idx.index_of(level_key)
	if i < 0 or i + 1 >= all.size():
		return null
	return all[i + 1]


func _show_ending() -> void:
	if _current_run == 2:
		await _show_ng_ending()
		return

	GameGlobal.finish_run(1)
	dream_finished.emit()

	var node := ENDING_SCENE.instantiate()
	_world.add_child(node)
	# 黑屏 → 结局：中间闪一下白，同时砸一记闷响（全片唯一一次「过曝」）。
	# 结局页一进场就把自己的黑拉满了，所以白闪退掉是直接落回黑，
	# 不会漏出任何画面 —— 「第一次真正的黑屏」仍然成立。
	AudioDirector.play_sfx(&"impact")
	await _transition.flash(Color(1.0, 1.0, 1.0), 0.05, 0.10, 0.95)
	_busy = false


## 二周目的收尾。
##
## 关卡表最后一关演完（画面已经是黑的：结局 CG 自己以「感谢游玩」黑底字卡收尾），
## 这里记下二周目通关，然后直接回菜单 ——
## 而且标题从此是背景 3（MainMenu 读 has_cleared(2)）。
##
## 二周目现在只有三关（握手 / 摔倒 / 抢救）+ 结局 CG。
## 「床帘外 · 别让她受苦了」是嫁接前的旧结局段，已从表里摘掉：
## 医生告知、拖拽抉择、三段道别 CG 与制作名单全部由《R3.6 结局字幕版》接过
## （见 resources/level_data_ng/ng_05_ending.tres），演完它自己喊 finished，
## 走完上面那条「本关结束」的通用收场（压黑 → 清场）才落到这里。
const NG_ENDING_KEY := &"ng_05_ending"

func _show_ng_ending() -> void:
	var idx := _index_for(2)
	var all: Array[LevelData] = idx.level_list() if idx != null else []
	# 关卡表坏了（一关都没有）才拦；关数不再写死 —— 加一关/减一关都不用改这里。
	if all.is_empty():
		push_warning("[LevelDirector] 二周目关卡表是空的，先回菜单（不记通关）")
		_busy = false
		await return_to_menu(Color(0.0, 0.0, 0.0))
		return
	# 表尾不是结局 = 关卡表接错了（比如又插回了旧结局段），报出来别静悄悄放过去。
	if all[all.size() - 1].level_key != NG_ENDING_KEY:
		push_warning("[LevelDirector] 二周目表尾是 %s，不是结局 %s"
				% [String(all[all.size() - 1].level_key), String(NG_ENDING_KEY)])

	# 不放任何音效。这一段的声音在结局 CG 的《Just a sweet dream》里已经结束了
	# —— 黑屏里再来一记响，就变成"仪器长鸣"，那是策划书明令禁止的。
	GameGlobal.finish_run(2)
	dream_finished.emit()
	_busy = false
	await return_to_menu(Color(0.0, 0.0, 0.0))


# ---------------------------------------------------------------- 回菜单

func return_to_menu(cover: Color = Color(1.0, 1.0, 1.0)) -> void:
	if _busy:
		return
	_busy = true
	await _transition.fade_to_color(1.0, 0.9, cover)
	clear_narration()
	_highlight.detach()
	_clear_world()
	_show_menu()
	await _transition.fade_to_color(0.0, 1.2, cover)
	# 黑幕虽然已经透明，RGB 还留着「黑」。下一次任何一次闪 / 淡入若被中断，
	# 露出来的会是整块黑 —— 回菜单收尾一律把幕布颜色拨回白。
	_transition.set_color(Color(1.0, 1.0, 1.0))
	_busy = false
	menu_returned.emit()


func _clear_world() -> void:
	_level_serial += 1
	_settle_pending = false
	_settle_released = false
	_current_entry = null
	_current_data = null
	_level_presenter = null
	_interacts.clear()
	_data_by_id.clear()
	if _world == null:
		return
	for child in _world.get_children():
		_world.remove_child(child)
		child.queue_free()


func _hide_menu() -> void:
	# 画框跟着「进入游戏」走，和菜单在不在没关系（探针 / 回放里没有菜单，也得有框）
	_frame.show_frame()
	# 菜单那层去色（二 / 三态）绝不能跟着入梦：先补间、参数一起清干净。
	# 放在 _menu 判空之前，探针 / 回放没有注册菜单时也不会漏。
	if _filter != null:
		_filter.call("reset_state")
		_filter.visible = false
	if _menu == null:
		return
	_menu.visible = false
	_menu.process_mode = Node.PROCESS_MODE_DISABLED


func _show_menu() -> void:
	_frame.hide_now()
	_bubble.clear_now()
	if _panel != null:
		_panel.clear_now()
	if _menu == null:
		return
	# 三态的整页去色只属于菜单自己；关卡残留的黑白 / 冷白先清掉，
	# 再由 on_menu_shown() 按态决定要不要重新打开。
	if _filter != null:
		_filter.call("reset_state")
		_filter.visible = false
	_menu.process_mode = Node.PROCESS_MODE_INHERIT
	_menu.visible = true
	if _menu.has_method("on_menu_shown"):
		_menu.call("on_menu_shown")


# ---------------------------------------------------------------- 给关卡用的接口

## 菜单自己的滤镜状态：二周目通关后整页去色（0 = 正常，1 = 全黑白）。
## 菜单里没有关卡、没有环境资源，所以给菜单单开一个口，而不是伪造一份 EnvironmentState。
func set_menu_filter(desat: float) -> void:
	if _filter == null:
		return
	# 每次都先清：菜单自己不跑 focus 补间，但上一关的对焦补间可能还挂在
	# 这个常驻节点上，慢一拍就会把 desat 写回二周目的 1.0。
	_filter.call("reset_state")
	var on := desat > 0.001
	_filter.visible = on
	if not on:
		# 一态（以及「再次回忆」回落）必须是彻底的中性状态：不能只藏起来，
		# 参数留在 shader 里，下一周目一开滤镜就会整页黑白。
		return
	_filter.set_param(&"desat", clampf(desat, 0.0, 1.0))
	_filter.set_param(&"blur", 0.0)
	_filter.set_param(&"white", 0.0)
	_filter.set_param(&"vignette", 0.0)
	_filter.set_param(&"grain", 0.02)


## 关卡的景说「开场演完了，可以把手交给玩家了」
func release_intro_now() -> void:
	_intro_released = true


## 关卡的景说「对话气泡已经收掉、画面已经换好，下一件现在就该交到玩家手里」。
##
## 正常关卡靠 settle 猜一个「演出大概演完了」的秒数，误差全落在玩家眼前：
## 气泡没了的那一两秒里瓶盖既不亮也不能点。这一声把解锁**钉在演出结束的同一帧**，
## settle 退成兜底（读档 / 景没喊时仍会解），不再参与计时。
## 解锁这一帧柔光直接给满，不留 attach 的淡入 —— 否则又是一段看得见的等待。
func release_settle_now() -> void:
	if not _settle_pending or _settle_released:
		return
	_settle_released = true
	_settle_pending = false
	if _highlight != null:
		_highlight.force_alpha(1.0)
	_unlock_next()


## 当前这一局属于第几周目（1 / 2）
func current_run() -> int:
	return _current_run


## 画面开始模糊。关卡只说「糊一点」，不摸滤镜节点、不写死 shader 参数。
func set_filter_blur(value: float, dur: float = 3.0) -> void:
	if _filter == null:
		return
	var from: float = _filter.value_of(&"blur")
	var tw := create_tween()
	tw.tween_method(func(v: float) -> void: _filter.set_param(&"blur", v),
			from, maxf(value, 0.0), maxf(dur, 0.01)) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## 每帧直接写一个滤镜参数（关卡自己在跑一条时间线时用）。
## 和上面那个补间版分开：一条曲线上「一边算一边写」的时候，再来一条补间
## 就会变成两个人在抢同一个参数 —— 眼泪那一场的模糊是逐帧算的，不能用补间。
func set_filter_value(param: StringName, value: float) -> void:
	if _filter == null:
		return
	_filter.set_param(param, value)


## 当前画面的模糊量。关卡要做「糊上去 → 换景 → 对焦回来」时先把它记下来，
## 复原回到这个值，而不是硬写 0（这一关的环境本身可能就带一点模糊）。
func filter_blur() -> float:
	if _filter == null:
		return 0.0
	return _filter.value_of(&"blur")


## 说一句话（旁白由全局旁白层承担，关卡场景里没有字幕节点）
## 零散的一句也会顶掉正在念的那一串 —— 屏幕上永远只有最新的一句话。
func narrate(text: String, hold: float = 3.0, big: bool = true) -> void:
	_lines_serial += 1
	# 对话串正在等玩家点击时，零散氛围旁白不插队盖掉当前这句：
	# 排到队尾，等玩家把整串点完再显示（内容不丢、顺序不乱）。
	if _gate != null and _gate.is_active:
		var extra := DialogueLine.new()
		extra.text = text
		extra.hold = hold
		extra.big = big
		_gate.push_line(extra)
		return
	if _dialogue_bottom:
		_panel.say(text, "", hold)
		return
	if _dialogue_box:
		_bubble.say(text, "", hold)
		return
	_narration.narrate(text, hold, big)


## 这一关的台词由谁画：关卡自带气泡 / 底部宽气泡 / 右侧竖气泡 / 屏幕下沿那行小字。
## 四者的接口是同一套（present / is_complete / reveal_all / dismiss / clear_now），
## 所以 DialogueGate 不需要知道画面长什么样。
func _presenter() -> Object:
	if _level_presenter != null and is_instance_valid(_level_presenter):
		return _level_presenter
	if _dialogue_bottom:
		return _panel
	if _dialogue_box:
		return _bubble
	return _narration


## 关卡把自己的气泡交给字幕推进器（关卡的景自己不碰 DialogueGate）。
## 传 null = 收回，台词回到全局那套呈现者。
func set_level_presenter(node: Object) -> void:
	_level_presenter = node


## 分镜关的画面内气泡也走同一个推进器（放风筝关的开场四句）。
## 只把实例交出去，闸门、冷却、auto_advance 仍全部归 DialogueGate 管。
func dialogue_gate() -> DialogueGate:
	return _gate


## 按 DialogueLine 序列一句一句说下去，由玩家左键点击推进。
##
## 定时器不再收字幕：每段完整显示后一直留在屏幕上。
## 逐字没打完时点一下 = 补全；已经完整时点一下 = 换下一段。
## 只有整串被点完这个协程才返回 —— 所以 await 它的调用方
## （交互的 finish、关卡收尾的切关）都会等到最后一次点击。
func play_lines(lines: Array) -> void:
	_lines_serial += 1
	# 空串也会走 _gate.run()，而 run() 开头就 cancel() —— 会把别的协程
	# 正在念的那句顶掉（书桌关：开场 cutscene 的空 opening_lines 会掐掉
	# 交互自己刚开口的第一句内心 OS）。没有台词就什么都不要动。
	if _gate == null or lines.is_empty():
		await get_tree().process_frame
		return
	await _gate.run(lines, _presenter())


## 单句「人物语言」：也走点击门控 —— 说完整句后留在屏幕上，玩家点一下才收。
## 西瓜的凉里选错书本 / 老花镜时，奶奶那两句话走这里：
## 有说话人名牌（不画右下小勾），不是底部旁白，也不会自己淡出。
func speak_line(text: String, speaker: String, hold: float = 3.0, big: bool = false) -> void:
	if _gate == null:
		narrate(text, hold, big)
		return
	var line := DialogueLine.new()
	line.text = text
	line.speaker = speaker
	line.hold = hold
	line.big = big
	await _gate.run([line], _presenter())


## 只给回归工具用：每段打完自动替玩家点一下，避免探针卡在等点击。
## 游戏本体永远是 false。
func set_dialogue_auto_advance(v: bool) -> void:
	_auto_advance_wanted = v
	if _gate != null:
		_gate.set_auto_advance(v)


func clear_narration() -> void:
	if _gate != null:
		_gate.cancel()
	_narration.clear_now()
	_bubble.clear_now()
	if _panel != null:
		_panel.clear_now()
