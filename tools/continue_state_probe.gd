extends Node
## 「中途退出 → 继续游戏」后各关画面的通用探针（开发用）。
##
##   godot --path . --resolution 1280x720 res://tools/continue_state_probe.tscn \
##         -- --level=memory_04 --pending=mem04_notes --tag=m04
##   godot --path . --resolution 1280x720 res://tools/continue_state_probe.tscn \
##         -- --level=ng_level_01_hands --run=2 --pending=ng01_blanket --tag=ng01
##
## 它做的事和玩家点「继续游戏」一模一样：
##   1) 清档（清完后按 --run 决定是一周目还是二周目）
##   2) 把关卡表里除 --pending 之外的交互全标成已完成（可选 --done=a,b,c 指定已完成的几件）
##   3) LevelDirector.start_game(level, run) —— 与「继续游戏」同一条代码路径
##   4) 等画面稳下来存一张 docs/shots/continue_<tag>.png
##
## 用途：肉眼比对「继续游戏」进来的画面，与「一路玩到同一拍」的画面是否一致。
## 只看画面，不做断言 —— 断言的活儿在各关自己的探针里。

const OUT := "res://docs/shots/"

var _level: String = "memory_08"
var _run: int = 1
var _pending: PackedStringArray = PackedStringArray()
var _done: PackedStringArray = PackedStringArray()
var _tag: String = "probe"
var _wait_sec: float = 4.0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--level="):
			_level = a.substr(8)
		elif a.begins_with("--run="):
			_run = int(a.substr(6))
		elif a.begins_with("--pending="):
			_pending = a.substr(10).split(",", false)
		elif a.begins_with("--done="):
			_done = a.substr(7).split(",", false)
		elif a.begins_with("--tag="):
			_tag = a.substr(6)
		elif a.begins_with("--wait="):
			_wait_sec = float(a.substr(7))
	DisplayServer.window_set_size(Vector2i(1280, 720))
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_ALWAYS_ON_TOP, true)
	DisplayServer.window_move_to_foreground()
	await get_tree().process_frame
	await LevelDirector.ensure_ready()

	GameGlobal.wipe_save()
	GameGlobal.begin_new_dream()
	if _run == 2:
		GameGlobal._data["cleared_run_1"] = true
		GameGlobal._data["next_run"] = 2
	_mark_all_but()
	var ok: bool = await LevelDirector.start_game(StringName(_level), _run)
	if not ok:
		print("[continue-state] 起不来：", _level)
		get_tree().quit(1)
		return
	await get_tree().create_timer(_wait_sec, false).timeout
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img != null:
		img.save_png(OUT + "continue_%s.png" % _tag)
		print("[continue-state] shot continue_%s.png  level=%s run=%d" % [_tag, _level, _run])
	else:
		print("[continue-state] 拿不到画面")


## --done 给了就只标那几件；没给就把整张表里除 --pending 之外的全标完成。
func _mark_all_but() -> void:
	var idx := load("res://resources/index/level_index.tres") as LevelIndex
	if _run == 2:
		idx = load("res://resources/index/level_index_ng.tres") as LevelIndex
	if idx == null:
		print("[continue-state] 关卡表读不出来")
		return
	for d in idx.level_list():
		for id in d.interact_order:
			var sid := String(id)
			if _pending.has(sid):
				continue
			if not _done.is_empty() and not _done.has(sid):
				continue
			GameGlobal.mark_interact_done(id, d.run_kind)
