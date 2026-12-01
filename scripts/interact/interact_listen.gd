class_name InteractListen
extends BaseInteract
## 交互预制体 · 躺下看云
## 云缓慢横移；玩家点一下，剩下全交给镜头 —— 云向视野中心收拢、放大、包裹，
## 前景的席子缓缓移出画面，暖白淡入。没有对错，只有「看完了」。

@export var drift_speeds: Array[float] = [9.0, 6.0, 4.0, 12.0, 8.0]
@export var click_delay: float = 2.2
@export var ascend_speed: float = 0.155
@export var mat_drop: float = 300.0
@export var wrap_start_size: float = 420.0
@export var wrap_grow: float = 5.2
@export var gather: float = 0.58
@export var cloud_grow: float = 2.3

@export_group("Cover")
## 云收到最大时，垫在云后面的一层「云白」。
## 云是柔边贴图，放到最大也压不满 1280×720 的底边与四角 —— 不垫这一层，
## 画面下方会一直露出草地（底边尤其明显）。这一层只是一张运行时生成的
## 竖直渐变（无外部素材），下浓上透，压在云下面，所以云的轮廓仍然看得见。
## 这层白从 _asc 的哪一段开始铺、到哪里铺满（0..1）
@export var cover_ramp: Vector2 = Vector2(0.34, 0.94)

var _clouds: Array[Sprite2D] = []
var _cloud_home: Array[Vector2] = []
var _cloud_scale: Array[float] = []
var _cloud_alpha: Array[float] = []

var _mat: Sprite2D = null
var _mat_home: Vector2 = Vector2.ZERO
var _wrap: Sprite2D = null
var _fill: TextureRect = null
var _sun_glow: Sprite2D = null
var _sun_rays: Sprite2D = null

var _can_click: bool = false
var _started: bool = false
var _asc: float = 0.0
var _done: bool = false


func _on_ready() -> void:
	if data == null:
		return
	var opts := data.option_list()

	var i := 0
	while true:
		var node := get_node_or_null("Cloud%d" % i) as Sprite2D
		if node == null:
			break
		_clouds.append(node)
		_cloud_home.append(node.position)
		if i < opts.size():
			var tex := tex_of(opts[i].art_id)
			if tex != null:
				node.texture = tex
			node.scale = Vector2.ONE * opts[i].scale_k
			_cloud_scale.append(opts[i].scale_k)
			_cloud_alpha.append(node.modulate.a)
		else:
			_cloud_scale.append(node.scale.x)
			_cloud_alpha.append(node.modulate.a)
		i += 1

	_mat = get_node_or_null("Mat") as Sprite2D
	if _mat != null:
		_mat_home = _mat.position
	_wrap = get_node_or_null("WrapGlow") as Sprite2D
	_fill = get_node_or_null("WrapFill") as TextureRect
	if _fill != null:
		_fill.modulate.a = 0.0
	_sun_glow = get_node_or_null("SunGlow") as Sprite2D
	_sun_rays = get_node_or_null("SunRays") as Sprite2D


func _on_unlock() -> void:
	_arm_click()


func _arm_click() -> void:
	var delay: float = maxf(click_delay, 0.0)
	if delay > 0.0:
		await get_tree().create_timer(delay, false).timeout
	if not solved:
		_can_click = true


func _hit_test(_p: Vector2) -> bool:
	return _can_click and not _started


func _on_process(delta: float) -> void:
	for i in range(_clouds.size()):
		var node := _clouds[i]
		var speed: float = drift_speeds[i] if i < drift_speeds.size() else 6.0
		var p := node.position
		p.x += speed * delta * (1.0 + 3.0 * _asc)
		if p.x > 1700.0:
			p.x = -420.0
		node.position = p

		var k: float = _cloud_scale[i] if i < _cloud_scale.size() else 1.0
		var pos := node.position
		if _asc > 0.001:
			pos = pos.lerp(Vector2(640.0, 336.0), _asc * gather)
			k *= 1.0 + cloud_grow * _asc
		node.position = pos
		node.scale = Vector2.ONE * k
		var a: float = _cloud_alpha[i] if i < _cloud_alpha.size() else 1.0
		node.modulate.a = clampf(a * (1.0 + 0.8 * _asc), 0.0, 1.0)

	if _sun_glow != null:
		_sun_glow.modulate.a = 0.16 * (0.9 + 0.1 * Vfx.breathe(t, 0.14))
	if _sun_rays != null:
		_sun_rays.rotation += delta * 0.03

	if _started and not _done:
		_asc = minf(1.0, _asc + delta * ascend_speed)
		if _mat != null:
			_mat.position = _mat_home + Vector2(0, mat_drop * _asc)
		if _wrap != null:
			_wrap.scale = Vector2.ONE * (wrap_start_size * (1.0 + wrap_grow * _asc) / 256.0)
			_wrap.modulate.a = clampf(pow(_asc, 1.15), 0.0, 1.0) * 0.92
		if _fill != null:
			# 白垫跟着收拢进度铺开：起步只补最下面的空档，末段整块压满
			var fill_k: float = clampf(
					inverse_lerp(cover_ramp.x, cover_ramp.y, _asc), 0.0, 1.0)
			_fill.modulate.a = Vfx.smooth01(fill_k)
		if _asc >= 1.0:
			_done = true
			_finish_sequence()


func _on_press(_p: Vector2) -> void:
	if not _can_click or _started:
		return
	_started = true
	_can_click = false
	unlocked = false
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	hide_prompt()

	if data != null:
		if not data.sfx_open.is_empty():
			AudioDirector.play_sfx(data.sfx_open)
		if not data.sfx_tail.is_empty():
			AudioDirector.play_sfx(data.sfx_tail)
		# 云开始围拢的这一刻把院子收掉，只留八音盒送玩家进下一段
		if data.stop_cicada:
			AudioDirector.fade_cicada(-60.0, data.cicada_fade)
		speak(data.line_list())

	Vfx.motes(self, Rect2(160, 260, 960, 420), 40,
			Color(1.0, 0.99, 0.94, 0.85), -8.0, Vector2(0.08, 0.22))


func _finish_sequence() -> void:
	await speak(data.tail_list())
	finish()


# ---------------------------------------------------------------- 存档状态

func is_resolving() -> bool:
	return _started and not _completed


func save_state() -> Dictionary:
	var s := super.save_state()
	s["started"] = _started
	s["asc"] = _asc
	return s


func restore_state(state: Dictionary) -> void:
	super.restore_state(state)
	if state.is_empty():
		return
	_started = bool(state.get("started", false))
	_asc = clampf(float(state.get("asc", 0.0)), 0.0, 1.0)
	_done = _asc >= 1.0
	_can_click = not _started


func _restore_solved() -> void:
	_started = true
	_done = true
	_asc = 1.0
	_can_click = false
	if _mat != null:
		_mat.position = _mat_home + Vector2(0, mat_drop)
	if _wrap != null:
		_wrap.scale = Vector2.ONE * (wrap_start_size * (1.0 + wrap_grow) / 256.0)
		_wrap.modulate.a = 0.92
	if _fill != null:
		_fill.modulate.a = 1.0
	if _sun_glow != null:
		_sun_glow.modulate.a = 0.16
