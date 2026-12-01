extends Node
## 二周目第二关「手格滑到左格之后」的画面探针（开发用，非 headless 才出图）。
##
##   godot --path . --resolution 1280x720 res://tools/ng02_handcell_probe.tscn -- --tag=before
##
## 存档只标到 ng02a_hand → 进关即 Cabinet 幕终态（手格已在左格、右格是柜子），
## 也就是用户截图的那一帧。拍整帧 + 左格左上角特写，并打印手格背景/画稿的
## 实际屏幕覆盖矩形，用来核对「背景有没有盖住左格洞口」。
##
## --mid：额外拍一张「滑动到一半」的帧（此刻左格天空还没撤，作对照）。

const LEVEL_KEY := &"ng_02_fall"

var _entry: Node = null
var _tag := "handcell"
var _mid := false
## --play：不读终态存档，而是从 Sky 幕现调一次 _slide_to_cabinet()，
## 拍滑动结束的那一帧（验证真实游玩路径与读档路径摆出来是同一个样子）。
var _play := false
var _fail := false


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			_tag = a.substr(6)
		elif a == "--mid":
			_mid = true
		elif a == "--play":
			_play = true

	LevelDirector.set_dialogue_auto_advance(true)
	Engine.time_scale = 1.0
	await LevelDirector.ensure_ready()

	GameGlobal.wipe_save()
	GameGlobal._data["cleared_run_1"] = true
	GameGlobal._data["next_run"] = 2
	GameGlobal.begin_new_dream()
	GameGlobal._data["completed_ng"] = {
		"ng02a_machine": true, "ng02a_nurse": true, "ng02a_hand": not _play,
	}
	GameGlobal.save_game()

	LevelDirector.start_game(LEVEL_KEY, 2)
	await _wait_level()
	await _settle(1.0)

	var stage := _entry.get_node("Stage")
	var black := _entry.get_node("BlackoutLayer/Black") as ColorRect
	black.color.a = 0.0
	var bubble: Node = _entry.get_node_or_null("Overlay/Bubble")
	if bubble != null and bubble is CanvasItem:
		(bubble as CanvasItem).visible = false

	_report("start")
	await _capture("ng02_%s_1_full" % _tag)
	await _shot_crop("ng02_%s_2_topleft" % _tag, Rect2i(20, 20, 240, 180))

	if _play:
		var art0: Sprite2D = _entry.get_node("Acts/Cabinet/Slider/HandCell/Art")
		print("[hc] 播放前 Art scale=%s" % art0.scale)
		stage.call("_slide_to_cabinet")
		# 切幕后柜子幕的左格风筝（SkyLeft/Kite2）必须继续抖：它接的是 Sky 幕
		# 最后一帧的位置，若这里不动就是用户 12-01 反馈的"突然定格"。
		var cab_kite: Node2D = _entry.get_node("Acts/Cabinet/SkyLeft/Kite2")
		var sky_left_n: Node2D = _entry.get_node("Acts/Cabinet/SkyLeft")
		var kp0 := cab_kite.position
		await _settle(0.35)
		var kp1 := cab_kite.position
		await _settle(0.35)
		var kp2 := cab_kite.position
		var kite_moving := kp1.distance_to(kp0) > 0.1 and kp2.distance_to(kp1) > 0.1
		if not kite_moving:
			_fail = true
		print("[hc] %s 滑动中 SkyLeft 风筝%s pos %s → %s → %s" % [
				"PASS" if kite_moving else "FAIL",
				"在动" if kite_moving else "定格", kp0, kp1, kp2])
		# 等 tween 走完（1.25s）再多留一点
		await _settle(2.0)
		var hidden_after_cover := not sky_left_n.visible
		if not hidden_after_cover:
			_fail = true
		print("[hc] %s 滑动收尾 SkyLeft visible=%s（要求在手格背景盖满后收起）" % [
				"PASS" if hidden_after_cover else "FAIL", str(sky_left_n.visible)])
		_report("after-slide")
		await _capture("ng02_%s_4_played" % _tag)
		await _shot_crop("ng02_%s_5_played_topleft" % _tag, Rect2i(20, 20, 240, 180))
		# 左缘第一列全不透明（x=14）必须压进边框半透明列 x<=42；
		# 右缘要埋进中缝不透明带 719..753，不能只贴到 718。
		var bg_final: Sprite2D = _entry.get_node("Acts/Cabinet/Slider/HandCell/Bg")
		var full_col := float(stage.get("HAND_TEX_ALPHA_FULL"))
		var full_l := bg_final.global_position.x + full_col * bg_final.scale.x
		var full_r := bg_final.global_position.x + bg_final.texture.get_width() * bg_final.scale.x
		var cover_ok := full_l <= 42.5 and full_r >= 740.0
		if not cover_ok:
			_fail = true
		print("[hc] %s 全不透明覆盖 x %.1f .. %.1f（要求 <=42.5 / >=740）" % [
				"PASS" if cover_ok else "FAIL", full_l, full_r])

	if _mid:
		# 把滑动中途那一帧摆出来（sky 的起点态 → 走到一半）
		var slider: Node2D = _entry.get_node("Acts/Cabinet/Slider")
		var bg: Sprite2D = _entry.get_node("Acts/Cabinet/Slider/HandCell/Bg")
		var art: Sprite2D = _entry.get_node("Acts/Cabinet/Slider/HandCell/Art")
		var sky_left: Node2D = _entry.get_node("Acts/Cabinet/SkyLeft")
		sky_left.visible = true
		slider.position.x = stage.get("SLIDE_DX") * 0.5
		var sr: Vector2 = stage.get("HAND_BG_SCALE_R")
		var sl: Vector2 = stage.get("HAND_BG_SCALE_L")
		var bg_r := Vector2(stage.call("hand_bg_x", sr.x), 33.0)
		var bg_l := Vector2(stage.call("hand_bg_x", sl.x), 33.0)
		bg.scale = sr.lerp(sl, 0.5)
		bg.position = bg_r.lerp(bg_l, 0.5)
		art.position = (stage.get("HAND_ART_POS_R") as Vector2).lerp(
				stage.get("HAND_ART_POS_L") as Vector2, 0.5)
		await _settle(0.2)
		_report("mid")
		await _capture("ng02_%s_3_mid" % _tag)

	_restore_save_backup()
	print("[hc] DONE")
	get_tree().quit(1 if _fail else 0)


func _report(label: String) -> void:
	var bg: Sprite2D = _entry.get_node("Acts/Cabinet/Slider/HandCell/Bg")
	var art: Sprite2D = _entry.get_node("Acts/Cabinet/Slider/HandCell/Art")
	var slider: Node2D = _entry.get_node("Acts/Cabinet/Slider")
	var frame: Sprite2D = _entry.get_node("Acts/Cabinet/Frame")
	var seam: Control = _entry.get_node("Acts/Cabinet/Seam")
	print("[hc] ---- %s ----" % label)
	print("[hc] slider.x=%.2f" % slider.position.x)
	print("[hc] Bg  pos=%s scale=%s tex=%s  屏幕覆盖 x %.1f .. %.1f" % [
			bg.position, bg.scale, bg.texture.get_size(),
			bg.global_position.x, bg.global_position.x + bg.texture.get_width() * bg.scale.x])
	print("[hc] Bg  全不透明列覆盖 x %.1f .. %.1f" % [
			bg.global_position.x + 14.0 * bg.scale.x,
			bg.global_position.x + bg.texture.get_width() * bg.scale.x])
	print("[hc] Art pos=%s scale=%s  屏幕 x %.1f .. %.1f  y %.1f .. %.1f" % [
			art.position, art.scale,
			art.global_position.x, art.global_position.x + art.texture.get_width() * art.scale.x,
			art.global_position.y, art.global_position.y + art.texture.get_height() * art.scale.y])
	print("[hc] Frame pos=%s   Seam x %.1f .. %.1f" % [
			frame.global_position, seam.global_position.x,
			seam.global_position.x + seam.size.x])
	var sky_left: Node2D = _entry.get_node("Acts/Cabinet/SkyLeft")
	print("[hc] SkyLeft visible=%s" % str(sky_left.visible))
	var mb: Node2D = _entry.get_node("Acts/Cabinet/CabCell/MusicBox")
	print("[hc] MusicBox vis=%s mod=%s pos=%s z=%d  CabCell.a=%.2f" % [
			str(mb.visible), mb.modulate, mb.global_position, mb.z_index,
			(_entry.get_node("Acts/Cabinet/CabCell") as Node2D).modulate.a])


func _wait_level() -> void:
	for i in range(300):
		_entry = LevelDirector.get("_current_entry")
		if _entry != null:
			await _settle(0.3)
			return
		await get_tree().create_timer(0.05, false).timeout
	print("[hc] FAIL: 关卡没装进来")
	_restore_save_backup()
	get_tree().quit(1)


func _settle(sec: float) -> void:
	if sec > 0.0:
		await get_tree().create_timer(sec, false).timeout


func _capture(name: String) -> void:
	await get_tree().process_frame
	RenderingServer.force_draw()
	var img := get_viewport().get_texture().get_image()
	if img == null:
		print("[hc] headless，跳过 ", name)
		return
	if img.get_width() != 1280 or img.get_height() != 720:
		img.resize(1280, 720, Image.INTERPOLATE_BILINEAR)
	var path := "res://docs/shots/%s.png" % name
	img.save_png(path)
	print("[hc] shot -> ", path)


func _shot_crop(name: String, r: Rect2i) -> void:
	await get_tree().process_frame
	RenderingServer.force_draw()
	var img := get_viewport().get_texture().get_image()
	if img == null:
		return
	if img.get_width() != 1280 or img.get_height() != 720:
		img.resize(1280, 720, Image.INTERPOLATE_BILINEAR)
	var crop := img.get_region(r)
	crop.resize(r.size.x * 3, r.size.y * 3, Image.INTERPOLATE_NEAREST)
	var path := "res://docs/shots/%s.png" % name
	crop.save_png(path)
	print("[hc] shot -> ", path)


func _restore_save_backup() -> void:
	GameGlobal.restore_wiped_backup()
