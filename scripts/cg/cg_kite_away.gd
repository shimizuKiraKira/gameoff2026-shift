class_name CgKiteAway
extends CutsceneEntry
## CG · 风筝飞走（第二关 2.6，「放风筝」这一段最后一个镜头）。
##
## 前一镜：爸爸摊开手，糖化在她手里，最后一句是「嗯……约好了……」。
## 这一镜：`cg_sky.png` 蓝天板 + `kc_cloud.png` 云层（交互 2 给的
## `office_stage2/交互2/kc_cloud.PNG` 的落盘版，与放风筝关 `CloudSweep` 同一张）
## + `cg_kite.png` 燕子风筝特写（断掉的绳头）。
## 后一镜：白光压满 → 第三大关「睡吧」。
##
## 分镜（秒；t 从**场景装好**那一刻起算，台词仍然是数据，
## 见 resources/level_data/memory_07c_kite_away.tres）：
##   0.00 – 1.45  LevelDirector 的白转场还在退，风筝已经在飞了
##   1.55 – 2.10  左下角浮出云朵对话框「我下次要做个花的风筝……」
##   0.00 – 4.40  镜头咬住风筝跟拍、缓缓推近，天空从它身后掠过去
##   4.40 – 7.80  一阵风来了：越吹越猛，风筝被卷向右上、一边翻滚一边缩小，
##                镜头基本放弃跟拍（只象征性地挪一点），但抖得更厉害
##   7.10 – 7.90  最后一段：一边继续往远处飘一边淡没，7.90 已经完全看不见
##   7.90 – 8.60  空镜收住，交给 LevelDirector 的白转场。切关时画面里
##                既没有风筝，也没有那截断线 —— 别让它跟着白幕一起被带进下一关
##
## 为什么时间轴从 _on_ready() 起跑：LevelDirector 有 1.45s 的 CUTSCENE_LEAD_IN，
## 旧版要等白幕退干净才 play_cutscene() 才开始推 _t —— 玩家一进这界面，
## 看到的是一只**停住**的风筝。现在场景一装好就起飞，白幕退开时它已在半路上。
## 对话框是唯一的例外：它等白幕退开才浮出，否则"浮出"这一下白播了。
##
## 全部按时间轴算：位置 / 缩放 / 透明度 / 镜头各自只有一条曲线在写，
## 不建补间、不排队 —— 上一版那种「两条补间抢同一个属性」的坑这里一次都不踩。
## 也因此 _apply()/seek() 是纯函数：给一个 t，整幅画面就定格在那一拍。

## LevelDirector 的白转场长度（scripts/autoload/level_director.gd: CUTSCENE_LEAD_IN）
const LEAD_IN := 1.45
## 云朵对话框浮出来的时刻（白幕退干净之后一点点）
const T_BOX := 1.55
## 风筝开始飘走 / 飘完
const T_DRIFT := Vector2(0.0, 7.80)
## 阵风起来的时刻：之前是稳稳跟拍，之后越吹越猛、镜头撒手
const T_GUST := 4.40
## 整段时长：到点就 finish()（8.60 - 1.45 ≈ 7.15s，和旧版玩家可见的 7.2s 对齐）
const DURATION := 8.60
## 风筝淡没的窗口。结束点必须明显早于 DURATION：finish() 之后是 LevelDirector
## 的白转场，画面还要在屏幕上停一会儿，留这点余量才不会带着一只半透明风筝切关。
## 起点放在 7.10 是为了不破坏 7.20 那张「远处小风筝」的关键帧。
const T_VANISH := Vector2(7.10, 7.90)
## 镜头比风筝慢这么多秒：「追不上」的那一点相对漂移，跟拍才不像贴图钉在屏幕上
const CAM_LAG := 0.42
const VIEW_CENTER := Vector2(640.0, 360.0)
const SKY_HOME := Vector2(640.0, 360.0)

## `kc_cloud.png` 是整幅 1280×720 的层，左右和上边缘本身就带不透明的云。
## 它跟着镜头一路往左下漂，末段贴图边缘会被拉进画面，不处理就会留下一条
## 「这边有云 / 那边没云」的笔直分界。用一层极薄的 canvas_item shader 把四边
## 化开（横 8.5% ≈ 109px、竖 13% ≈ 94px），既不用另存一张美术，也不影响
## seek() 定格 —— 羽化只作用于采样出来的 alpha，不写任何状态。
const CLOUD_FADE_CODE := """shader_type canvas_item;
void fragment() {
	vec2 e = min(UV, vec2(1.0) - UV);
	COLOR.a *= smoothstep(0.0, 0.085, e.x) * smoothstep(0.0, 0.13, e.y);
}"""

@export_group("Kite")
## 开场时风筝在画面上的位置（世界坐标，镜头会自己找过去）
@export var kite_from: Vector2 = Vector2(760.0, 300.0)
## 常规飘行的终点
@export var kite_to: Vector2 = Vector2(1080.0, 120.0)
## 阵风把它额外卷出去多远（世界坐标）。别调太大：相机已经撒手，位移会被
## zoom 1.30 放大，风筝会一下子冲出画框，「一点点变小」的过程就看不见了。
@export var gust_push: Vector2 = Vector2(300.0, -200.0)
## cg_kite.png 是 367×319 的燕子风筝特写。前段一直是特写，
## 阵风之后才一路缩到 0.16 倍 —— 「被吹得很远」主要靠这个，不是靠位移堆出来。
@export var kite_scale: float = 1.20
@export var kite_scale_pre: float = 1.00
@export var kite_scale_far: float = 0.16
@export var kite_alpha_pre: float = 0.92
@export var kite_alpha_far: float = 0.38
## 淡没那一段：继续缩到这么小、再被风带走这么远，同时 alpha 归零。
## 只是「唰」地淡掉会像卡帧，配上远去才像是飞出了视野。
@export var kite_scale_gone: float = 0.06
@export var vanish_push: Vector2 = Vector2(70.0, -46.0)
## 线接在风筝的哪儿（贴图像素，原点在贴图中心）。
## cg_kite.png 尾巴的尖在 (256, 308)，相对中心 (183.5, 159.5) 就是 (72, 148)。
@export var kite_tail: Vector2 = Vector2(72.0, 148.0)
## 断线那截的长度（以开场那一拍为准，越飘越短）
@export var string_len: float = 190.0
## 暖灰的旧绳色，接得上贴图里那截米色绳头；深墨色是白纸版留下的，在蓝天上太扎眼
@export var string_color: Color = Color(0.55, 0.52, 0.46, 0.75)

@export_group("Camera")
## 风筝想落在屏幕的哪儿（1280×720 基准）：偏右上，给左下角的云朵框留位置
@export var cam_screen_anchor: Vector2 = Vector2(876.0, 270.0)
@export var cam_zoom_from: float = 1.08
@export var cam_zoom_to: float = 1.30
## 跟拍的咬合度：1 = 完全咬住（风筝在屏幕上钉着不动），0 = 固定机位。
## 前段 0.90 留 10% 余量，风筝会缓缓往右上挪一点，飞走感不至于只剩云在动。
@export var cam_follow: float = 0.90
## 阵风之后镜头基本撒手：跟随权重往下掉，且 zoom 钉在阵风那一刻不再推近，
## 是「停住目送」而不是「追上去」。仍留一点跟随是为了别让它一眨眼冲出画框。
@export var cam_follow_gust: float = 0.72
## 天空板跟着镜头滑一点点，云才不会"钉死"在风筝上；0 = 完全固定，1 = 完全跟镜头
@export var sky_parallax: float = 0.30
## 阵风连云也一起吹（对应 gust 的二次曲线）
@export var sky_gust: Vector2 = Vector2(-64.0, 16.0)

@export_group("Clouds")
## `assets/art/kc_cloud.png`（交互 2 给的 `kc_cloud.PNG` 落盘版，像素一致）：
## 1280×720 透明云带，和 `cg_sky.png` 完全同画布。
## 主云层与天空板同位置、同缩放起步，再叠一段自己的顺风漂移 ——
## 天空是远景、云是中景，两者速度不同才看得出「云从风筝身后掠过去」。
@export var cloud_drift: float = 20.0
## 阵风把云额外卷走多远（顺势往左下，与 sky_gust 同向）
@export var cloud_gust_drift: Vector2 = Vector2(-190.0, 26.0)
@export var cloud_bob: float = 7.0
@export var cloud_alpha: float = 0.88
## 近处一层薄云压在风筝**前面**：风起来才淡入，风筝穿云才有纵深。
## 同一张贴图水平翻转 + 更快的漂移，省一份美术，也看不出是同一朵。
@export var veil_alpha_from: float = 0.0
@export var veil_alpha_gust: float = 0.26
@export var veil_scale_k: float = 1.08
@export var veil_offset: Vector2 = Vector2(170.0, 120.0)
@export var veil_drift: float = 42.0

@export_group("Shake")
## 「屏幕略微抖动」：±2.6px，两个不同频率叠起来才不会看出周期
@export var shake_px: float = 2.6
## 阵风段抖动额外涨幅（1.3 = 最多到 2.3 倍）；镜头不跟了，抖动反而要更明显
@export var shake_gust: float = 1.30
## 抖动的三个落点：画面层、镜头、UI 对话框。三者幅度接近，才像整块屏幕在晃，
## 而不是某个图层自己抽筋。
@export var shake_center_weight: float = 0.35
@export var cam_shake_weight: float = 0.55
@export var box_shake_weight: float = 0.85

var _shake: Node2D = null
var _sky: Sprite2D = null
var _clouds: Sprite2D = null
var _veil: Sprite2D = null
var _kite: Sprite2D = null
var _camera: Camera2D = null
var _box: InkLineBox = null

var _line_key: String = ""

var _t: float = 0.0
## seek() 之后钉住时间轴，供逐拍探针截图；正式流程永远不会置 true
var _pinned: bool = false
var _offset: Vector2 = Vector2.ZERO
var _k_pos: Vector2 = Vector2.ZERO
var _k_scale: float = 1.12
var _k_rot: float = 0.0
var _k_alpha: float = 1.0


func _on_ready() -> void:
	_shake = get_node_or_null("Shake") as Node2D
	_sky = get_node_or_null("Shake/Sky") as Sprite2D
	_clouds = get_node_or_null("Shake/Clouds") as Sprite2D
	_veil = get_node_or_null("Shake/CloudVeil") as Sprite2D
	_kite = get_node_or_null("Shake/Kite") as Sprite2D
	_camera = get_node_or_null("Camera2D") as Camera2D
	_box = get_node_or_null("BoxLayer/Box") as InkLineBox
	_setup_cloud_fade()

	# 台词仍然只从数据里取：comic_lines[0] 就是这一镜唯一的那句
	var lines := _comic()
	if not lines.is_empty():
		_line_key = lines[0].text
	if _box != null:
		_box.alpha = 0.0
		_box.wave = 0.0
		_box.set_line(_line_key)
	if _camera != null:
		_camera.enabled = true
		if _camera.has_method("make_current"):
			_camera.call("make_current")
	_apply(0.0)


func _begin() -> void:
	# LevelDirector 在白转场退干净之后才调这里（父类同时把 _started 置 true）。
	# 旧版在这里把 _t 归零、整段从头重放；现在**什么都不做** —— 时间轴从装场景
	# 那一刻就一直在跑，这里只是把「可以 finish()」的权限交过来。
	pass


func _process(delta: float) -> void:
	if _finished:
		return
	if not _pinned:
		_t += delta
	_apply(minf(_t, DURATION))
	# 白幕还没退干净时不许喊完：否则这一镜会在玩家看见之前就切走。
	if not _pinned and _t >= DURATION and _started:
		finish()


## 给探针用：把画面钉在第 t 秒
func seek(t: float) -> void:
	_pinned = true
	_t = clampf(t, 0.0, DURATION)
	_apply(_t)


func _comic() -> Array[DialogueLine]:
	var out: Array[DialogueLine] = []
	if level_data != null:
		out = level_data.comic_list()
	return out


## 两层云共用同一份羽化材质：运行时建 shader，省一份 .gdshader 资源文件，
## 也让「为什么云边是软的」这件事留在这一镜的代码里，不散到别处。
func _setup_cloud_fade() -> void:
	var sh := Shader.new()
	sh.code = CLOUD_FADE_CODE
	var mat := ShaderMaterial.new()
	mat.shader = sh
	for node in [_clouds, _veil]:
		var s := node as Sprite2D
		if s != null:
			s.material = mat


## 阵风进度 0..1：略偏"前发"的幂曲线。用 g² 会让缩小全挤在最后半秒，
## 前半段风筝还是一张大特写、却被位移推到画框边缘裁掉 —— 1.3 次方才能
## 让它从阵风一起就开始一点点变小，整个过程留在画面里看得见。
func _gust(t: float) -> float:
	var g: float = _seg(T_GUST, T_DRIFT.y, t)
	return pow(g, 1.3)


func _gust_linear(t: float) -> float:
	return _seg(T_GUST, T_DRIFT.y, t)


# ---------------------------------------------------------------- 时间轴

func _apply(t: float) -> void:
	_apply_shake(t)
	_apply_kite(t)
	_apply_camera(t)
	_apply_clouds(t)
	if _box != null:
		_box.alpha = clampf((t - T_BOX) / 0.55, 0.0, 1.0)
		# CanvasLayer 不吃 Camera2D 的变换，UI 得自己跟着抖一下
		_box.position = _offset * box_shake_weight
	queue_redraw()


## 风筝在 t 秒的完整状态 [pos, rotation, scale, alpha]。
## 纯函数：镜头要取落后 0.42 秒的位置时直接再算一次，不用逐帧累积状态，
## seek() 才能定格在任意一拍。
func _kite_state(t: float) -> Array:
	var k: float = Vfx.smooth01(_seg(T_DRIFT.x, T_DRIFT.y, t))
	var gust: float = _gust(t)

	# 不稳是常态：三条不同频率的正弦叠着来，还掺了一个高频小颠簸。
	# 阵风起来以后摆幅放大到三倍多、频率也抬高 —— 不能一直端着飞。
	var amp: float = lerpf(1.0, 0.62, k) + gust * 2.4
	var jitter: float = 0.30 + gust * 1.5
	var sway: float = sin(t * 0.83) * 0.62 + sin(t * 1.91 + 1.3) * 0.38 \
			+ sin(t * 5.1 + 0.6) * 0.24 * jitter
	var bob: float = cos(t * 0.67 + 0.4) * 0.58 + sin(t * 1.37 + 2.1) * 0.42 \
			+ cos(t * 4.4 + 1.7) * 0.22 * jitter

	# 最后一程：飞远、缩小、淡没三件事一起做完，到 T_VANISH.y 彻底没有风筝
	var gone: float = Vfx.smooth01(_seg(T_VANISH.x, T_VANISH.y, t))
	var pos: Vector2 = kite_from.lerp(kite_to, k) + gust_push * gust \
			+ Vector2(sway * 17.0 * amp, bob * 12.0 * amp) \
			+ vanish_push * gone
	# 阵风里会打转、翻侧，不再一直是那副稳稳端着的姿态
	var rot: float = 0.06 + 0.05 * sway * amp \
			+ gust * (0.42 * sin(t * 2.7) + 0.18 * sin(t * 6.1) + 0.12)

	# 前段保持特写；阵风之后才一点点缩到很远
	var s: float = lerpf(kite_scale, kite_scale_pre, Vfx.ease_in(k))
	s = lerpf(s, kite_scale_far, gust)
	s = lerpf(s, kite_scale_gone, gone)
	var a: float = lerpf(1.0, kite_alpha_pre, k)
	a = lerpf(a, kite_alpha_far, gust)
	a *= 1.0 - gone
	return [pos, rot, s, a]


## 风筝：往右上飘，阵风一到就被卷得更远、更小、更淡。
func _apply_kite(t: float) -> void:
	var s := _kite_state(t)
	_k_pos = s[0]
	_k_rot = s[1]
	_k_scale = s[2]
	_k_alpha = s[3]
	if _kite == null:
		return
	_kite.position = _k_pos
	_kite.rotation = _k_rot
	_kite.scale = Vector2.ONE * _k_scale
	_kite.modulate.a = _k_alpha
	# 连节点一起停画：透明只是「看不见」，节点仍在绘制队列里；
	# 切关时宁可让它彻底不在画面上。
	_kite.visible = _k_alpha > 0.002


## 镜头：前段推近成特写并咬住风筝；阵风之后基本撒手，停在那里目送它飞远。
## 相机中心 = 落后一拍的风筝位置 - (想让它落在屏幕哪儿 / zoom)；
## 于是前段风筝在画面上几乎不动、天空板以视差往后掠 —— 这才是「跟着风筝飞」。
func _apply_camera(t: float) -> void:
	if _camera == null:
		return
	var g: float = _gust_linear(t)
	# zoom 钉在阵风那一刻：不追上去，也不拉远，就停住看它走
	var zoom: float = lerpf(cam_zoom_from, cam_zoom_to,
			Vfx.smooth01(_seg(0.0, T_GUST, minf(t, T_GUST))))
	var follow: float = lerpf(cam_follow, cam_follow_gust, Vfx.smooth01(g))
	var lag: Array = _kite_state(maxf(t - CAM_LAG, 0.0))
	var lag_pos: Vector2 = lag[0]
	_camera.zoom = Vector2.ONE * zoom
	_camera.position = VIEW_CENTER.lerp(lag_pos, follow) \
			- (cam_screen_anchor - VIEW_CENTER) / zoom
	_camera.offset = _offset * cam_shake_weight
	# 天空板放大到 1.30 倍并带一点视差：镜头一路走到右上角也不会露出板外白边；
	# 阵风段再叠一小段顺风漂移，云也在被吹。
	if _sky != null:
		_sky.position = SKY_HOME + (_camera.position - SKY_HOME) * sky_parallax \
				+ sky_gust * _gust(t)


## 云层：主层与天空板同画布、同缩放起步，自己再往左下顺风漂一点点 ——
## 天空是远景、云是中景，速度不同才看得出云从风筝身后掠过去。
## 阵风一到两层一起被卷走，近云同时淡入，从风筝前面压过去。
## 与整份脚本一致：只由 t 决定，不累积状态，seek() 定格时云也在正确的那一拍。
func _apply_clouds(t: float) -> void:
	if _sky == null:
		return
	var g: float = _gust(t)
	if _clouds != null:
		_clouds.scale = _sky.scale
		_clouds.position = _sky.position \
				+ Vector2(-cloud_drift * t, sin(t * 0.62) * cloud_bob) \
				+ cloud_gust_drift * g
		_clouds.modulate.a = cloud_alpha
	if _veil != null:
		_veil.scale = _sky.scale * veil_scale_k
		_veil.position = _sky.position + veil_offset \
				+ Vector2(-veil_drift * t, cos(t * 0.48 + 1.2) * cloud_bob * 1.4) \
				+ cloud_gust_drift * g * 1.35
		_veil.modulate.a = lerpf(veil_alpha_from, veil_alpha_gust,
				Vfx.smooth01(_gust_linear(t)))


## 抖动只给「画面」：两个频率叠起来，你看不出周期，只觉得在晃。
## 阵风段幅度抬到最多 2.3 倍 —— 镜头已经不跟了，这一下得撑住「风很大」。
## 飞完前 0.5 秒开始收住，收尾那一拍是稳的。
func _apply_shake(t: float) -> void:
	var gain: float = 1.0 + shake_gust * _gust_linear(t)
	var fade: float = 1.0 - Vfx.smooth01(_seg(T_DRIFT.y - 0.5, DURATION, t))
	_offset = Vector2(
			sin(t * 7.3) * 0.55 + sin(t * 3.1 + 1.1) * 0.45,
			cos(t * 5.7) * 0.55 + sin(t * 2.3 + 0.4) * 0.45) \
			* shake_px * gain * fade
	if _shake != null:
		_shake.position = _offset * shake_center_weight


# ---------------------------------------------------------------- 断线

## 断掉的那截绳子：从风筝尾巴甩下来，越靠断口抖得越厉害，末端散成三根毛边。
func _draw() -> void:
	if _kite == null or not _kite.visible or _kite.modulate.a <= 0.01:
		return
	var anchor: Vector2 = _kite.position + _offset * shake_center_weight \
			+ (kite_tail * _k_scale).rotated(_kite.rotation)
	var len_px: float = string_len * clampf(_k_scale / maxf(kite_scale, 0.001), 0.3, 1.0)
	var dir := Vector2(-0.60, 0.80).normalized()
	var perp := Vector2(-dir.y, dir.x)
	var pts := PackedVector2Array()
	var n := 20
	for i in range(n + 1):
		var k: float = float(i) / float(n)
		var p: Vector2 = anchor + dir * (len_px * k)
		p += perp * sin(k * 4.4 + _t * 3.4) * 15.0 * k * k
		p += dir * sin(k * 3.1 + _t * 2.2) * 5.0 * k * k
		pts.append(p)

	var a: float = _kite.modulate.a
	draw_polyline(pts, Color(0.35, 0.32, 0.28, 0.10 * a), 4.6, true)
	draw_polyline(pts, Color(string_color.r, string_color.g, string_color.b,
			string_color.a * a), 2.0, true)

	var tip: Vector2 = pts[pts.size() - 1]
	for i in range(3):
		var d: Vector2 = dir.rotated(-0.5 + 0.5 * float(i))
		draw_line(tip, tip + d * (8.0 + 5.0 * float(i)),
				Color(string_color.r, string_color.g, string_color.b, 0.55 * a), 1.2, true)


func _seg(a: float, b: float, t: float) -> float:
	if b <= a:
		return 1.0 if t >= b else 0.0
	return clampf((t - a) / (b - a), 0.0, 1.0)
