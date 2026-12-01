extends Node
## GameGlobal（Autoload）
##
## 只做三件事：JSON 存档读写、周目标记、交互完成标记。
## 不加载场景、不做动画、不播音频 —— 那些分别属于 LevelDirector 与 AudioDirector。
##
## 存档标记一律使用全局唯一字符串 interact_id，不使用节点名。

signal progress_changed

const SAVE_PATH := "user://sweet_dream_save.json"
## 开发工具（tools/ 下的探针、冒烟、存读档回归）改用这一份。
##
## 它们全都会 wipe_save()，而 user:// 只有一份 —— 抄一次档就把玩家的自动进度
## 换成测试数据，恢复起来还得靠猜。所以工具跑的时候整套存档换到旁边这个文件，
## 玩家的档一个字都不动。
const DEV_SAVE_PATH := "user://sweet_dream_dev.json"

## 本次进程实际用的存档路径（见上一行）
var _save_path: String = SAVE_PATH
const SAVE_VERSION := 2

## 手动存档位。与 SAVE_PATH 的「自动进度」互不干扰：
## 自动进度只记两段梦各自的完成标记，手动存档还会记下「此刻站在哪一关、哪件交互、做到第几步」。
const SAVES_DIR := "user://saves"
const SLOT_COUNT := 3
const SLOT_VERSION := 1

## 存档结构（version 2）
## {
##   "version": 2,
##   "cleared_run_1": false,   # 一周目完整通关过（永久，不随新游戏清除）
##   "cleared_run_2": false,   # 二周目完整通关过
##   "next_run": 1,            # 下次「入梦」进第几周目（1 → 2 → 1 → 2 ……）
##   "completed":    { "mem01_basket": true, ... },   # 一周目本轮的进度
##   "completed_ng": { "ng01_musicbox": true, ... },   # 二周目本轮的进度
##   "watched":      { "memory_07_kite_away": true },  # 一周目看过的纯过场关
##   "watched_ng":   { "ng_02b_office": true },        # 二周目看过的纯过场关
## }
var _data: Dictionary = {}


func _ready() -> void:
	_save_path = DEV_SAVE_PATH if _is_dev_run() else SAVE_PATH
	load_save()


## 命令行里带着 tools/ 下的场景 = 这是开发工具在跑，不是玩家在玩。
func _is_dev_run() -> bool:
	for a in OS.get_cmdline_args():
		if String(a).find("tools/") >= 0:
			return true
	return false


# ---------------------------------------------------------------- 周目
#
# 只有一条规则：**入梦依次进入 1 → 2 → 1 → 2 ……**
# 一周目通关之前 next_run 永远是 1；之后每打完一段梦就翻到另一段。
# 两段梦的「通关标记」与「交互进度」各存一份，互不覆盖，也互不可读档。

## 这次「入梦」会进第几周目（1 / 2）
func planned_run() -> int:
	var run := clampi(int(_data.get("next_run", 1)), 1, 2)
	# 二周目必须一周目通关过才存在
	if run == 2 and not has_cleared(1):
		return 1
	return run


## 兼容旧调用点：菜单底部提示靠它判断「现在是不是第二段梦」
func is_second_run() -> bool:
	return planned_run() == 2


func playthrough() -> int:
	return planned_run()


func has_cleared(run: int = 1) -> bool:
	return bool(_data.get("cleared_run_%d" % clampi(run, 1, 2), false))


func has_cleared_any() -> bool:
	return has_cleared(1) or has_cleared(2)


## 新游戏：只清「这次要玩的那一周目」的进度（交互标记 + 过场「看过」账本），
## 另一段梦的账不动。
## cleared_run_* 是永久标记，绝不在这里清除 ——
## 否则玩家点一次新游戏，另一段梦就永远回不去了。
func begin_new_dream() -> void:
	var run := planned_run()
	_data[_completed_key(run)] = {}
	_data[_watched_key(run)] = {}
	save_game()
	progress_changed.emit()


## 一段梦走到结尾时调用：记住通关，并把下一次「入梦」翻到另一段。
func finish_run(run: int = 1) -> void:
	run = clampi(run, 1, 2)
	_data["cleared_run_%d" % run] = true
	_data["next_run"] = 3 - run
	save_game()
	progress_changed.emit()


## 「再次回忆」（三态入口）收尾用：自动进度整体拨回「从未玩过」。
##
## 这是**唯一**允许抹掉 cleared_run_* 的运行时入口 —— 只有这里代表
## 「从头再陪一遍」：通关标记、两本周目账、next_run 全部归零，
## MenuState 从此回到一态，点「开始回忆」的体验与首次游玩完全一致。
## 手动存档位是另一份文件，不在这里动。
func reset_progression() -> void:
	_data = _default_data()
	save_game()
	progress_changed.emit()


# ---------------------------------------------------------------- 交互标记

## 两个周目各有一本账：一周目 `completed`，二周目 `completed_ng`。
## 分开存是为了让「整关跳过」的判定在周目之间不会互相污染。
func _completed_key(run: int) -> String:
	return "completed" if clampi(run, 1, 2) == 1 else "completed_ng"


func mark_interact_done(interact_id: StringName, run: int = 1) -> void:
	var id := String(interact_id)
	if id.is_empty():
		return
	var key := _completed_key(run)
	var done: Dictionary = _data.get(key, {})
	if done.get(id, false):
		return
	done[id] = true
	_data[key] = done
	save_game()
	progress_changed.emit()


func is_interact_done(interact_id: StringName, run: int = 1) -> bool:
	var done: Dictionary = _data.get(_completed_key(run), {})
	return bool(done.get(String(interact_id), false))


func completed_count(run: int = 1) -> int:
	return (_data.get(_completed_key(run), {}) as Dictionary).size()


# ---------------------------------------------------------------- 过场关「看过」账本
#
# 纯过场关（LevelData.interact_order 为空：办公室 / 护士站 / 风筝飞走 / 结局 CG）
# 身上没有 interact_id 可记，进度只能记在**关卡**这一层。
#
# 不记的后果不是「少记一笔」，而是「继续游戏」根本分不清这一段放过没放过：
# 它只认交互账，于是把表里第一段过场当成「还有事可做」的关 ——
# 二周目打完第三关退出再进，就从办公室 / 护士站重新放一遍，
# 而这两段后面那一关（抢救）已经全做完，一放完就整关跳过，直接跳结局。
# 判定见 LevelDirector._first_pending_in()，写入见 _on_level_finished()。
#
# 与 completed 一样按周目分两本：一周目看过的过场不该让二周目跳过同一段。

func _watched_key(run: int) -> String:
	return "watched" if clampi(run, 1, 2) == 1 else "watched_ng"


func mark_level_watched(level_key: StringName, run: int = 1) -> void:
	var id := String(level_key)
	if id.is_empty():
		return
	var key := _watched_key(run)
	var done: Dictionary = _data.get(key, {})
	if done.get(id, false):
		return
	done[id] = true
	_data[key] = done
	save_game()
	progress_changed.emit()


func is_level_watched(level_key: StringName, run: int = 1) -> bool:
	var done: Dictionary = _data.get(_watched_key(run), {})
	return bool(done.get(String(level_key), false))


## 这份存档里有没有这一周目的「看过」账本。
## 只有旧档（写档时这两个键还不存在）才返回 false ——
## LevelDirector 靠它决定要不要给旧档补账（_backfill_watched_ledgers）。
func has_watched_ledger(run: int = 1) -> bool:
	return _data.has(_watched_key(run))


## 建一本空的「看过」账本（旧档补账用；已经有了就什么都不做）。
## 补完即落盘，下次启动不必再补一遍。
func ensure_watched_ledger(run: int = 1) -> void:
	var key := _watched_key(run)
	if _data.has(key):
		return
	_data[key] = {}
	save_game()


# ---------------------------------------------------------------- 存档 IO

func load_save() -> void:
	_data = _default_data()
	if not FileAccess.file_exists(_save_path):
		return
	var f := FileAccess.open(_save_path, FileAccess.READ)
	if f == null:
		push_warning("存档打不开，按新档处理：" + _save_path)
		return
	var raw := f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(raw)
	if parsed is Dictionary:
		var d: Dictionary = parsed
		for key in _default_data().keys():
			if d.has(key):
				_data[key] = d[key]
		# 旧档（写档时还没有这两个键）没有「看过」账本。把默认值里那两本空账撤掉，
		# 让 has_watched_ledger() 如实回答 false —— 补账由 LevelDirector 做，
		# 这里不能默默给一本空账，否则「这档到底记没记过」就永远分不清了。
		for key in ["watched", "watched_ng"]:
			if not d.has(key):
				_data.erase(key)
		_migrate_old_run_keys(d)
	_data["version"] = SAVE_VERSION


## 旧档（version 1）只有 cleared / run_index / notes。
## 迁移规则：通关过一周目 → 下次入梦自然落到二周目；注释账本不再存在，直接丢弃。
func _migrate_old_run_keys(d: Dictionary) -> void:
	if d.has("cleared_run_1"):
		return
	if bool(d.get("cleared", false)):
		_data["cleared_run_1"] = true
		_data["next_run"] = clampi(int(d.get("run_index", 2)), 1, 2)
		if int(_data["next_run"]) == 1:
			_data["next_run"] = 2


func save_game() -> void:
	var f := FileAccess.open(_save_path, FileAccess.WRITE)
	if f == null:
		push_warning("存档写不进去：" + _save_path)
		return
	f.store_string(JSON.stringify(_data, "\t"))
	f.close()


## 调试用：连通关标记一起抹掉，回到从未玩过
## 清档（只在开发工具里用：smoke / playtest / 各种 probe）。
##
## 开发工具跑的时候用的是 DEV_SAVE_PATH，所以这一步碰不到玩家的档。
## 即便真的清的是玩家档，也会先备份到「当前存档路径 + .wiped」再清。
func wipe_save() -> void:
	if FileAccess.file_exists(_save_path):
		var src := FileAccess.open(_save_path, FileAccess.READ)
		if src != null:
			var raw := src.get_as_text()
			var dst := FileAccess.open(_save_path + ".wiped", FileAccess.WRITE)
			if dst != null:
				dst.store_string(raw)
	_data = _default_data()
	save_game()
	progress_changed.emit()


## 把 wipe_save() 备份的自动进度放回去（开发工具收尾用）。
func restore_wiped_backup() -> bool:
	var path := _save_path + ".wiped"
	if not FileAccess.file_exists(path):
		return false
	var src := FileAccess.open(path, FileAccess.READ)
	if src == null:
		return false
	var raw := src.get_as_text()
	var dst := FileAccess.open(_save_path, FileAccess.WRITE)
	if dst == null:
		return false
	dst.store_string(raw)
	# 不 close 就读：缓冲还没落盘，load_save() 会读到空文件、报 JSON 解析错。
	dst.close()
	load_save()
	return true


# ---------------------------------------------------------------- 快照（给手动存档用）

## 当前这一轮的核心进度。LevelDirector 会在这上面补 level_key / 交互状态。
func snapshot_core() -> Dictionary:
	return {
		"version": SAVE_VERSION,
		"run": planned_run(),
		"cleared_run_1": has_cleared(1),
		"cleared_run_2": has_cleared(2),
		"next_run": clampi(int(_data.get("next_run", 1)), 1, 2),
		"completed": (_data.get("completed", {}) as Dictionary).duplicate(true),
		"completed_ng": (_data.get("completed_ng", {}) as Dictionary).duplicate(true),
		"watched": (_data.get("watched", {}) as Dictionary).duplicate(true),
		"watched_ng": (_data.get("watched_ng", {}) as Dictionary).duplicate(true),
	}


## 读档：两本进度账都回写，通关标记只做并集（读旧档不该吞掉后来的通关）。
## 周目本身不由这里决定 —— LevelDirector 会先用 snapshot.run 挑关卡表，
## 再按那份表去装关；两个周目之间不可互读（见 restore_snapshot）。
func apply_snapshot(snapshot: Dictionary) -> void:
	if snapshot.is_empty():
		return
	var completed: Variant = snapshot.get("completed", {})
	if completed is Dictionary:
		_data["completed"] = (completed as Dictionary).duplicate(true)
	var completed_ng: Variant = snapshot.get("completed_ng", {})
	if completed_ng is Dictionary:
		_data["completed_ng"] = (completed_ng as Dictionary).duplicate(true)
	# 过场关的「看过」账本跟着一起回写：读回一份更早的档，
	# 那之后看过的过场就不该再被当成已经放过（否则续玩会跳过一整段剧情）。
	# 旧存档位里没有这两个键（那时还没有这本账）—— 那就留着当前的，别拿空账盖掉。
	if snapshot.has("watched"):
		var watched: Variant = snapshot.get("watched", {})
		if watched is Dictionary:
			_data["watched"] = (watched as Dictionary).duplicate(true)
	if snapshot.has("watched_ng"):
		var watched_ng: Variant = snapshot.get("watched_ng", {})
		if watched_ng is Dictionary:
			_data["watched_ng"] = (watched_ng as Dictionary).duplicate(true)

	_data["cleared_run_1"] = has_cleared(1) or bool(snapshot.get("cleared_run_1", false))
	_data["cleared_run_2"] = has_cleared(2) or bool(snapshot.get("cleared_run_2", false))
	if snapshot.has("next_run"):
		_data["next_run"] = clampi(int(snapshot.get("next_run", 1)), 1, 2)

	save_game()
	progress_changed.emit()


# ---------------------------------------------------------------- 手动存档位

func slot_path(index: int) -> String:
	return "%s/slot_%d.json" % [SAVES_DIR, index + 1]


func has_slot(index: int) -> bool:
	return not slot_info(index).is_empty()


func has_any_slot() -> bool:
	for i in range(SLOT_COUNT):
		if has_slot(i):
			return true
	return false


## 只读元信息，不改变当前进度。存档坏了 / 版本不对一律当成空位。
func slot_info(index: int) -> Dictionary:
	var snap := read_slot(index)
	if snap.is_empty():
		return {}
	return {
		"level_key": String(snap.get("level_key", "")),
		"level_title": String(snap.get("level_title", "")),
		"interact_id": String(snap.get("interact_id", "")),
		"interact_title": String(snap.get("interact_title", "")),
		"level_finished": bool(snap.get("level_finished", false)),
		"saved_at": String(snap.get("saved_at", "")),
		"run": int(snap.get("run", 1)),
		"cleared_run_1": bool(snap.get("cleared_run_1", false)),
		"completed_count": _dict_of(snap.get("completed" if int(snap.get("run", 1)) == 1 else "completed_ng")).size(),
	}


func read_slot(index: int) -> Dictionary:
	if index < 0 or index >= SLOT_COUNT:
		return {}
	var path := slot_path(index)
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var raw := f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(raw)
	if not parsed is Dictionary:
		push_warning("[GameGlobal] 存档不是合法 JSON：" + path)
		return {}
	var d: Dictionary = parsed
	if int(d.get("slot_version", 0)) != SLOT_VERSION:
		push_warning("[GameGlobal] 存档版本不符，按空位处理：" + path)
		return {}
	if String(d.get("level_key", "")).is_empty():
		return {}
	return d


func write_slot(index: int, snapshot: Dictionary) -> bool:
	if index < 0 or index >= SLOT_COUNT or snapshot.is_empty():
		return false
	_ensure_saves_dir()
	var payload := snapshot.duplicate(true)
	payload["slot_version"] = SLOT_VERSION
	var f := FileAccess.open(slot_path(index), FileAccess.WRITE)
	if f == null:
		push_warning("[GameGlobal] 存档位写不进去：" + slot_path(index))
		return false
	f.store_string(JSON.stringify(payload, "\t"))
	f.close()
	return true


func delete_slot(index: int) -> void:
	var path := slot_path(index)
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _ensure_saves_dir() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SAVES_DIR))


func _dict_of(value: Variant) -> Dictionary:
	if value is Dictionary:
		return value as Dictionary
	return {}


func _default_data() -> Dictionary:
	return {
		"version": SAVE_VERSION,
		"cleared_run_1": false,
		"cleared_run_2": false,
		"next_run": 1,
		"completed": {},
		"completed_ng": {},
		"watched": {},
		"watched_ng": {},
	}
