class_name InteractLieDown
extends BaseInteract
## 交互预制体 · 躺下看云（一周目 memory_05）
##
## 只负责「点一下右边那一格」：点中的那一刻 announce_answered() 把演出交给
## 关卡的景（SkyRestStage），然后立刻 finish() 把进度记上。女主出现、奶奶说话、
## 云从下往上盖满、白屏转场，全都不在这里。
##
## 这一格现在**没有自己的贴图**：正式美术把右窄格画成了草地，凉席（prop_mat_panel）
## 已按需求删掉，可点范围就是那块格子本身。
##
## 提示也不用字：右格整体一层很淡的暖光，中央一颗缓慢呼吸的小光点引出点击。
## 光点在按下的 0.3 秒里退场，正好让位给女主躺下的淡入。

## 右窄格在屏幕上的可点范围（本预制体挂在原点，局部坐标 = 视口坐标）
@export var mat_rect: Rect2 = Rect2(812.0, 24.0, 456.0, 672.0)

## 光点位置与尺寸：都在本预制体的局部坐标里，和 mat_rect 同一套坐标系。
const CUE_POS := Vector2(1040.0, 344.0)
const CUE_WASH_SIZE := Vector2(430.0, 610.0)
const CUE_HALO_SIZE := 150.0
const CUE_CORE_SIZE := 24.0

var _pressed: bool = false

var _cue: Node2D = null
var _wash: Sprite2D = null
var _halo: Sprite2D = null
var _core: Sprite2D = null
var _halo_base: Vector2 = Vector2.ONE
var _core_base: Vector2 = Vector2.ONE
var _cue_tw: Tween = null


func _on_ready() -> void:
	# 纯代码搭出来的提示层：不占场景文件，也不用新贴图。
	_cue = Node2D.new()
	_cue.name = "Cue"
	_cue.modulate.a = 0.0
	add_child(_cue)

	# 整片草地的淡暖光：拉成右格的椭圆，只比底色亮一点点。
	_wash = Vfx.additive(_cue, ArtAssets.FX_GLOW, CUE_POS, 256.0,
			Color(1.0, 0.98, 0.88, 0.055), 1)
	_wash.scale = CUE_WASH_SIZE / 256.0

	# 中央光点：柔晕 + 很小的亮芯，两层都用加法混合。
	_halo = Vfx.additive(_cue, ArtAssets.FX_GLOW, CUE_POS, CUE_HALO_SIZE,
			Color(1.0, 0.96, 0.82, 0.30), 2)
	_halo_base = _halo.scale
	_core = Vfx.additive(_cue, ArtAssets.FX_SPARK, CUE_POS, CUE_CORE_SIZE,
			Color(1.0, 0.97, 0.86, 0.64), 3)
	_core_base = _core.scale


func _on_unlock() -> void:
	_fade_cue(1.0, 1.2)


func _on_process(_delta: float) -> void:
	if _cue == null:
		return
	# 慢呼吸，不是闪烁；光心只上下挪 2px，动静小到像草叶上的反光。
	var b := Vfx.breathe(t, 0.22)
	_cue.position = Vector2(0.0, sin(t * TAU * 0.13) * 2.0)
	_wash.modulate.a = 0.045 + 0.018 * b
	_halo.modulate.a = 0.26 + 0.08 * b
	_halo.scale = _halo_base * (1.0 + 0.06 * b)
	_core.modulate.a = 0.58 + 0.12 * b
	_core.scale = _core_base * (1.0 + 0.035 * b)


func _prompt_source() -> String:
	# 这一关不说话：即使数据里以后又填了 prompt，也不把它画到屏幕上。
	return ""


func _fade_cue(to_alpha: float, dur: float) -> void:
	if _cue == null:
		return
	if _cue_tw != null and _cue_tw.is_valid():
		_cue_tw.kill()
	_cue_tw = create_tween()
	_cue_tw.tween_property(_cue, "modulate:a", to_alpha, dur) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _hit_test(p: Vector2) -> bool:
	return not _pressed and mat_rect.has_point(p)


func _on_press(_p: Vector2) -> void:
	if _pressed:
		return
	_pressed = true
	hide_prompt()
	# 光点先退场，再让关卡起演；0.3 秒和女主淡入叠在一起，不会闪一下空草地。
	_fade_cue(0.0, 0.30)
	# 布料声：这一下是「人躺下去」，不是「选对了」，所以不走 cue_success()
	if data != null and not data.sfx_open.is_empty():
		AudioDirector.play_sfx(data.sfx_open)
	# 先喊「点中了」再 finish：关卡的景靠这条信号立刻起演，
	# 不等任何台词、不等转场。
	announce_answered()
	finish()


func _restore_solved() -> void:
	# 读档落在「已完成」：画面随即就会被关卡收尾压白，不用再摆完整的躺姿。
	_pressed = true
	if _cue_tw != null and _cue_tw.is_valid():
		_cue_tw.kill()
	if _cue != null:
		_cue.modulate.a = 0.0
		_cue.visible = false
