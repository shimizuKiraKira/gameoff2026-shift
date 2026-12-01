extends Node
## 二周目 R2.8 续「医生办公室」探针（开发用，非 headless 才出图）。
##   godot --path . --resolution 1280x720 res://tools/ng02b_office_probe.tscn -- --tag=cur
##
## 拍四张：
##   o1_page    整页两格（藏掉气泡），用来和用户给的分镜稿逐像素比对
##   o2_ane_zh  最长那句（ANE 诊断）中文排版 —— 验折行不溢出
##   o3_ane_en  同一句英文排版
##   o4_shock   失焦 + 颤抖那一拍（把画面钉在偏移位上，量模糊与位移）
##   o8_shock_bubble 最快段 + 气泡同框（验气泡随抖、字不被糊）
##
## 时间轴本身不在这里逐拍复跑（自动推进太快，抓不住中间那一拍）：
## 装好关、等第一句出来之后把 Engine.time_scale 打到 0 冻住，再手工把台词
## 塞给气泡、把画面摆成震动帧 —— 拍出来的就是那一拍的静态样张。
## 同时把两格洞口、两张素材的屏幕矩形打进日志，和稿面换算值对照。

const LEVEL_KEY := &"ng_02b_office"

## 稿面黑框 (27,28)-(1891,1076) → 1280×720（与 Stage 常量同源）
const SX := 1280.0 / 1864.0
const SY := 720.0 / 1048.0
const ORIGIN := Vector2(27.0, 28.0)
const L_ANE := "Tangtang has been diagnosed with acute necrotizing encephalopathy—ANE. It comes on very quickly, mainly affects the brain, and can cause severe brain swelling and damage."

var _entry: Node = null
var _tag := "cur"
## --flow：不冻时间轴，从头自动播到尾，验「演完切下一关」这条链
var _flow := false
## --lang=en：爸爸那几句与震惊气泡改走英文（o2/o3 仍固定中/英各拍一张）
var _lang := "zh"
## --seq：额外拍一组「同一句、同一串时间点」的连拍（STD / CALM 两档并列），
## 静态峰值帧看不出频率差，连拍才看得出收尾那句摆得更缓
var _seq := false
## 关卡脚本的常量表（TREMOR_STD_*/TREMOR_CALM_* 等），装好关后取一次
var _gains: Dictionary = {}


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			_tag = a.substr(6)
		elif a == "--flow":
			_flow = true
		elif a.begins_with("--lang="):
			_lang = a.substr(7)
		elif a == "--seq":
			_seq = true

	LevelDirector.set_dialogue_auto_advance(true)
	Engine.time_scale = 1.0
	await LevelDirector.ensure_ready()

	GameGlobal.wipe_save()
	GameGlobal._data["cleared_run_1"] = true
	GameGlobal._data["next_run"] = 2
	GameGlobal.begin_new_dream()
	GameGlobal.save_game()

	LevelDirector.start_game(LEVEL_KEY, 2)
	await _wait_level()
	_gains = _entry.get_script().get_script_constant_map()
	print("[office] entry=", _entry.name)
	_report_geometry()

	# --flow：一路自动播完，再看导演有没有把下一关装上来
	if _flow:
		var t := 0.0
		while t < 120.0:
			await _settle(0.2)
			t += 0.2
			var data: Variant = LevelDirector.get("_current_data")
			if data != null and String(data.level_key) != String(LEVEL_KEY):
				print("[office] flow: 切到 %s @%.1fs" % [data.level_key, t])
				break
		print("[office] flow: 结尾关卡 = %s" % [
				String(LevelDirector.get("_current_data").level_key)])
		_restore_save_backup()
		get_tree().quit(0)
		return

	# 等 LevelDirector 的黑转场退干净（CUTSCENE_LEAD_IN 1.45 + 淡入 0.95）
	await _settle(2.8)
	# 冻住时间轴：之后气泡与画面都由本探针手工摆
	Engine.time_scale = 0.0
	await get_tree().process_frame

	var overlay := _entry.get_node_or_null("Overlay") as CanvasLayer
	var bubble := _entry.get_node_or_null("Overlay/Bubble")
	if overlay != null:
		overlay.visible = false
	await _capture("o1_page")
	if overlay != null:
		overlay.visible = true

	if bubble != null:
		Loc.set_language("zh")
		_show_line(bubble, L_ANE)
		await _capture("o2_ane_zh")
		Loc.set_language("en")
		_show_line(bubble, L_ANE)
		await _capture("o3_ane_en")
		Loc.set_language(_lang)
		# 爸爸那一版气泡（新对话框·无勾）
		_entry.call("_style_dad")
		_show_line(bubble, "It's... not good, is it?")
		await _capture("o4_dad")
		var lab := bubble.get_child(1) as Control
		if lab != null:
			print("[office] dad label rect=", lab.position, " size=", lab.size)
		# 「明白了」逐字抖动版式：整句显示后把**每个**字/点的抖动相位手工摆到
		# 中间帧（time_scale=0 打字机与抖动都不走），验六个省略号点各自抖动。
		_entry.call("set_tremor_gain",
				_gains.get("TREMOR_STD_AMP_K", 1.0), _gains.get("TREMOR_STD_FREQ_K", 1.0))
		bubble.set("char_shake", true)
		_show_line(bubble, "I understand...")
		var shown_at: Array = bubble.get("_char_shown_at")
		var labels: Array = bubble.get("_char_labels")
		var texts: Array = []
		for lb in labels:
			texts.append((lb as Label).text)
		print("[office] understand labels=", labels.size(), " texts=", texts,
				" shown_at=", shown_at)
		for i in shown_at.size():
			shown_at[i] = 0.05 + 0.05 * float(i)
		bubble.call("_update_char_shake")
		# 左格拿账单的手摆到上抖峰值，连同字一起出在样张里
		# （不打开 _hand_tremor：time_scale=0 时 _process 会用 t=0 把摆位冲掉）
		_entry.call("pose_hand_tremor_peak")
		# 气泡也摆到自颤峰值；_process 在 time_scale=0 时不会推进 _bubble_t
		_entry.call("set_bubble_tremor", true)
		_entry.call("pose_bubble_tremor_peak")
		print("[office] hand pos=", _entry.get_node("Page/Hand").position,
				" bubble pos=", bubble.position)
		await _capture("o7_understand")
		_entry.call("set_bubble_tremor", false)
		_entry.call("pose_hand_tremor", 0.0)
		bubble.set("char_shake", false)
		# 收尾那句「好的……谢谢你大夫」：同款抖动 + 手/气泡自颤，
		# 但走 CALM 档 —— 幅度与频率都比「明白了」小一号（情绪平复）
		_entry.call("_style_dad")
		_entry.call("set_tremor_gain",
				_gains.get("TREMOR_CALM_AMP_K", 0.6), _gains.get("TREMOR_CALM_FREQ_K", 0.75))
		bubble.set("char_shake", true)
		_show_line(bubble, "Okay... thank you, Doctor.")
		var thanks_at: Array = bubble.get("_char_shown_at")
		var thanks_labels: Array = bubble.get("_char_labels")
		var thanks_texts: Array = []
		for lb in thanks_labels:
			thanks_texts.append((lb as Label).text)
		print("[office] thanks labels=", thanks_labels.size(), " texts=", thanks_texts)
		for i in thanks_at.size():
			thanks_at[i] = 0.05 + 0.05 * float(i)
		bubble.call("_update_char_shake")
		_entry.call("pose_hand_tremor_peak")
		_entry.call("set_bubble_tremor", true)
		_entry.call("pose_bubble_tremor_peak")
		await _capture("o9_thanks")
		_entry.call("set_bubble_tremor", false)
		_entry.call("pose_hand_tremor", 0.0)
		bubble.set("char_shake", false)
		_entry.call("_style_doc")

	# --seq：同一句、同一串时间点各拍一帧，STD 与 CALM 两档并列。
	# 静态峰值帧看不出频率差；连拍能直观看到收尾那句摆得更缓、幅度更小。
	if _seq and bubble != null:
		_entry.call("_style_dad")
		bubble.set("char_shake", true)
		_show_line(bubble, "Okay... thank you, Doctor.")
		var seq_at: Array = bubble.get("_char_shown_at")
		for i in seq_at.size():
			seq_at[i] = 0.0
		for pair in [["std", _gains.get("TREMOR_STD_AMP_K", 1.0),
					_gains.get("TREMOR_STD_FREQ_K", 1.0)],
				["calm", _gains.get("TREMOR_CALM_AMP_K", 0.6),
					_gains.get("TREMOR_CALM_FREQ_K", 0.75)]]:
			_entry.call("set_tremor_gain", float(pair[1]), float(pair[2]))
			for k in 10:
				bubble.set("_now", 0.05 + 0.045 * float(k))
				bubble.call("_update_char_shake")
				await _capture("o9_seq_%s_%d" % [String(pair[0]), k])
		bubble.set("char_shake", false)
		_entry.call("set_tremor_gain",
				_gains.get("TREMOR_STD_AMP_K", 1.0), _gains.get("TREMOR_STD_FREQ_K", 1.0))

	# 震颤两拍：慢速段（轻糊）与最快段（重糊）—— 频率包络 慢→快→慢，越快越糊
	_entry.set("_shake_goal", 1.0)
	_entry.set("_shake_cur", 1.0)
	for pair in [["o5_shock_slow", 0.6], ["o6_shock_fast", 3.8]]:
		_entry.set("_shake_t", float(pair[1]))
		_entry.set("_phase", 1.2)
		print("[office] %s freq=%.2fHz" % [pair[0], _entry.call("shake_freq", float(pair[1]))])
		await _capture(String(pair[0]))
	# 气泡随抖的样张：上面两拍是「纯画面」，这里把震惊后爸爸那句摆回气泡，
	# 保持最快段同一相位 —— 验气泡随抖（SHAKE_PX × BUBBLE_SHAKE_K）、字清楚且仍在框内。
	if bubble != null:
		_entry.call("_style_dad")
		_show_line(bubble, "So... can it be treated?")
		_entry.set("_shake_t", 3.8)
		# 挑页面位移接近峰值的相位（1.2 那拍气泡几乎没偏，看不出随抖）
		_entry.set("_phase", 2.65)
		await _capture("o8_shock_bubble")
		# 必须在 capture 的一帧之后再读，否则拿到的是上一相位留下的旧位置
		print("[office] bubble offset=", _entry.get_node("Overlay/Bubble").position)
	_entry.set("_shake_goal", 0.0)
	_entry.set("_shake_cur", 0.0)
	LevelDirector.set_filter_value(&"blur", 0.0)

	Engine.time_scale = 1.0
	_restore_save_backup()
	get_tree().quit(0)


## 把一句英文 key 直接塞进气泡并整句显示（time_scale=0 时打字机不走）
func _show_line(bubble: Node, key: String) -> void:
	bubble.call("clear_now")
	var line := DialogueLine.new()
	line.text = key
	bubble.call("present", line)
	bubble.call("reveal_all")
	# time_scale=0 时淡入补间不走，手动给满不透明度
	var ci := bubble as CanvasItem
	if ci != null:
		ci.modulate.a = 1.0
		ci.visible = true


func _report_geometry() -> void:
	var left := _entry.get_node("Page/ArtLeft") as Sprite2D
	var right := _entry.get_node("Page/ArtRight") as Sprite2D
	for pair in [["left", left], ["right", right]]:
		var sp := pair[1] as Sprite2D
		var size := sp.texture.get_size() * sp.scale
		print("[office] art_%s pos=(%.2f,%.2f) size=(%.2f,%.2f)" % [
				pair[0], sp.position.x, sp.position.y, size.x, size.y])
	# 稿面换算出来的期望值（洞口）
	for pair in [["L", Rect2(54, 58, 646, 982)], ["R", Rect2(732, 58, 1136, 982)]]:
		var r := pair[1] as Rect2
		print("[office] cell_%s  x=%.2f..%.2f  y=%.2f..%.2f" % [
				pair[0], (r.position.x - ORIGIN.x) * SX, (r.end.x - ORIGIN.x) * SX,
				(r.position.y - ORIGIN.y) * SY, (r.end.y - ORIGIN.y) * SY])
	var bands: Array = []
	var frame := _entry.get_node_or_null("Page/Frame")
	if frame != null:
		for c in frame.get_children():
			var cr := c as ColorRect
			if cr != null:
				bands.append("%.1f,%.1f %.1fx%.1f" % [cr.position.x, cr.position.y,
						cr.size.x, cr.size.y])
	print("[office] bands=", bands)


func _wait_level() -> void:
	for i in range(300):
		_entry = LevelDirector.get("_current_entry")
		if _entry != null:
			await _settle(0.2)
			return
		await get_tree().create_timer(0.05, false).timeout
	printerr("[office] FAIL: 关卡没装进来")
	get_tree().quit(1)


func _settle(sec: float) -> void:
	await get_tree().create_timer(sec, false).timeout


func _capture(name: String) -> void:
	await get_tree().process_frame
	RenderingServer.force_draw()
	var img := get_viewport().get_texture().get_image()
	if img == null:
		print("[office] headless，跳过 ", name)
		return
	if img.get_width() != 1280 or img.get_height() != 720:
		img.resize(1280, 720, Image.INTERPOLATE_BILINEAR)
	var path := "res://docs/shots/%s_%s.png" % [name, _tag]
	img.save_png(path)
	print("[office] shot -> ", path)


func _restore_save_backup() -> void:
	GameGlobal.restore_wiped_backup()
