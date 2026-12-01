extends Node
## 二周目第二关「闲置招手圈」的对照探针（开发用）。
##   godot --path . --resolution 1280x720 res://tools/ng_idle_ring_probe.tscn -- --tag=before
##
## 只拍三张图，不验流程：
##   <tag>_machine_ready  —— 机器刚解锁（闲置计时中，还没有圈）
##   <tag>_machine_ping   —— 闲置 5s 后招手进行中（改前=三道外扩环，改后=静止一圈）
##   <tag>_machine_glow   —— 招手演完余辉期（改前=慢呼吸圈，改后=同一圈静止）
##
## 目标交互：Acts/Ward/Interacts/Machine（interact id = ng02a_machine，
## 注意不是过期的 ng02_vent）。

const LEVEL2 := &"ng_02_fall"

var _tag: String = "shot"


func _ready() -> void:
	LevelDirector.set_dialogue_auto_advance(true)
	Engine.time_scale = 1.0
	await LevelDirector.ensure_ready()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			_tag = a.trim_prefix("--tag=")

	GameGlobal.wipe_save()
	GameGlobal._data["cleared_run_1"] = true
	GameGlobal._data["next_run"] = 2
	GameGlobal.begin_new_dream()

	LevelDirector.start_game(LEVEL2, 2)
	await _wait_level()

	var machine := await _until(&"ng02a_machine")
	if machine == null:
		_fail("机器（ng02a_machine）没有解锁")
		return
	await _settle(1.0)
	await _capture(_tag + "_machine_ready")

	# 等它真的开始招手（5s 阈值 + 一拍 1.4s），拍到招手正当中那一帧
	var waited := 0.0
	while float(machine.get("_ping")) < 0.5 and waited < 15.0:
		await _settle(0.1)
		waited += 0.1
	if int(machine.get("_pings")) < 1:
		_fail("机器没有招手（pings=%d idle=%.2f）" % [machine.get("_pings"), machine.get("_idle")])
		return
	print("[ring] ok  招手中 pings=%d ping=%.2f" % [machine.get("_pings"), machine.get("_ping")])
	await _capture(_tag + "_machine_ping")

	# 等这一拍演完进入余辉期（_ping 收 -1、_glow 留下）
	waited = 0.0
	while float(machine.get("_ping")) >= 0.0 and waited < 4.0:
		await _settle(0.1)
		waited += 0.1
	if float(machine.get("_glow")) <= 0.1:
		_fail("招手演完没有余辉（glow=%.2f）" % machine.get("_glow"))
		return
	await _settle(0.3)
	print("[ring] ok  余辉 glow=%.2f" % machine.get("_glow"))
	await _capture(_tag + "_machine_glow")

	print("[ring] DONE")
	GameGlobal.restore_wiped_backup()
	get_tree().quit(0)


func _until(id: StringName) -> Node:
	var spins := 0
	while spins < 900:
		spins += 1
		var acts: Dictionary = LevelDirector.get("_interacts")
		var n := acts.get(id) as Node
		if n != null and bool(n.get("unlocked")) and not bool(n.get("solved")):
			return n
		await get_tree().create_timer(0.05, false).timeout
	return null


func _wait_level() -> void:
	var spins := 0
	while spins < 300:
		spins += 1
		await get_tree().process_frame
		if LevelDirector.get("_current_entry") != null:
			await _settle(0.4)
			return
	_fail("关卡没有装进来")


func _settle(sec: float) -> void:
	await get_tree().create_timer(sec, false).timeout


func _capture(name: String) -> void:
	# 先逼渲染服务器把这一帧画完再读，免得窗口被压住时抓出一批同帧图
	RenderingServer.force_draw(false)
	await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	if img == null:
		return
	var path := "res://docs/shots/%s.png" % name
	img.save_png(path)
	print("[ring] shot -> ", path)


func _fail(msg: String) -> void:
	printerr("[ring] FAIL: " + msg)
	GameGlobal.restore_wiped_backup()
	get_tree().quit(1)
