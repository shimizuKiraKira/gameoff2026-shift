extends Node
## 3.5 三张词卡的字是否居中在纸片里（中 / 英各量一遍）。
##
## 回归的是 2026-12-01 那次修复：Label 的最小宽度是按**主题字体**（PFanHuTuTi）
## 量的，而卡上的字是手写体（MaShanZheng）—— 两者差三四十像素，控件一旦被最小
## 宽度撑大、又默认沿 END 往右长，左上角钉在原地，整段字就整体右偏
## （英文「don't be scared」偏 18px、「Mama's here」偏 5px，右侧顶出纸边）。
## 现在卡宽由字量出来、Label 与卡同心、grow 方向改成 BOTH，这里逐张断言
## 「字框中心 − 纸片中心」≈ 0，并且字框不比纸片宽。
## 只实例化 SleepBeat 预制体的 WORDS 分支，不读存档、不改存档。
## 用法（非 headless）：
##   godot --path . --resolution 1280x720 res://tools/sleep_words_layout_probe.tscn

## 字框中心与纸片中心允许的偏差（像素）
const CENTER_EPS := 0.6

var _fails := 0
var _beat: SleepBeat = null


func _ready() -> void:
	DisplayServer.window_move_to_foreground()
	get_window().grab_focus()
	_beat = load("res://scenes/interact_prefabs/SleepBeat.tscn").instantiate()
	_beat.beat = SleepBeat.Beat.WORDS
	_beat.data = load("res://resources/interact_data/mem08b_words.tres")
	add_child(_beat)
	await get_tree().process_frame
	# 预制体在 appear_on_unlock 下先藏着；这一探针只看版式，直接摊开
	_beat.visible = true
	_beat.modulate = Color.WHITE
	if _beat.prompt_label != null:
		_beat.prompt_label.visible = false

	Settings.set_language("zh")
	await _wait(0.2)
	_report("zh")
	Settings.set_language("en")
	await _wait(0.2)
	_report("en")
	# 切回去也要重排一遍（_relayout_words），不能留着英文的卡宽
	Settings.set_language("zh")
	await _wait(0.2)
	_report("zh back")

	print("[words-layout] ", "PASS" if _fails == 0 else "FAIL(%d)" % _fails)
	get_tree().quit()


## 三张卡按 slot 排好（0..2 = Baby / don't be scared / Mama's here）
func _cards() -> Array:
	var out: Array = []
	for n in _beat.get_children():
		if n is Sprite2D and n.has_meta(&"slot"):
			out.append(n)
	out.sort_custom(func(a, b) -> bool:
		return int(a.get_meta(&"slot")) < int(b.get_meta(&"slot")))
	return out


func _report(tag: String) -> void:
	for c in _cards():
		var card := c as Sprite2D
		var size: Vector2 = card.get_meta(&"size")
		var lb: Label = null
		var paper: ColorRect = null
		for ch in card.get_children():
			if ch is Label:
				lb = ch as Label
			elif ch is ColorRect:
				paper = ch as ColorRect
		if lb == null or paper == null:
			_fails += 1
			print("[words-layout] FAIL ", tag, " 卡里缺 Label / ColorRect")
			continue
		var slot := int(card.get_meta(&"slot"))
		# 字框中心相对纸片中心（卡的原点就是纸片中心）：0 = 真居中
		var dx := absf(lb.position.x + lb.size.x * 0.5)
		print("[words-layout] %s slot=%d pos=(%.1f,%.1f) card=(%.1fx%.1f) label=(%.1fx%.1f)@%.2f dx=%.3f text=%s"
				% [tag, slot, card.position.x, card.position.y, size.x, size.y,
				lb.size.x, lb.size.y, lb.position.x, dx, lb.text])
		if paper.size != size:
			_fails += 1
			print("   FAIL 纸面尺寸与命中框不一致 paper=", paper.size, " card=", size)
		if dx > CENTER_EPS:
			_fails += 1
			print("   FAIL 字没居中 dx=", dx)
		if lb.size.x > size.x + 0.5:
			_fails += 1
			print("   FAIL 字框比纸片宽 label_w=", lb.size.x, " card_w=", size.x)


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec, false).timeout
