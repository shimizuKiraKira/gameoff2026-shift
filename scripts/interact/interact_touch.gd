class_name InteractTouch
extends BaseInteract
## 交互预制体 · 八音盒（一次点完）
##
## 点一下连着做四件事：
##   · 盒子朝镜头靠近 —— Rig 整组放大并下沉，盒子在画面里变大变近；
##   · 盖子以**右后角为轴**向斜后方掀开，停在斜上方（参考图里那片朝右上立着的样子）；
##   · 小人从盒子里升起来 —— 这一下**只响开盒声**，主题曲还不起来；
##   · 停半拍，盒侧的发条拧过去 —— 正对镜头的两个圈转成侧面的一条杆。
##
## 「靠近」只作用在 Rig 这一层：Body / LidPivot / Key / Dancer 都是它的孩子，
## 整组一起做同一个变换 —— 各缩各的会让盖子与盒身接缝错开。
##
## 三处接缝（这一版重点，改数值前先读）：
##
## 1) 盖子压在盒口里。LidPivot 摆在盒口右缘（65, -80）、**盒身轮廓以内**；
##    盖子静止时整片盖住盒口，且 z 在盒身之下 —— 绕这个点掀，盖子的近端
##    永远落在盒身轮廓里，不会出现「盖子飘在墙前」的缝。
##    （旧版把轴放在盒口正角上，掀 105° 以后盖子整片飘在墙前。）
##
##    尺寸按盒口逐像素对齐过（改前先量一遍贴图再动）：
##    盒身 alpha 在盒口那几行（贴图 y=69..77）横跨 x 46..181 = 136px；
##    盖子底缘（贴图 y=52..53）横跨 47..180 = 134px。所以 Lid 用 1.03 倍
##    （134 × 1.03 ≈ 138），底缘落在 Rig 的 -69..68，左右各压过盒口 1px；
##    静止时盖子左下角与盒身左上角是同一个像素，没有台阶。
##    旧版 0.97 倍只有 130px 宽、左缘缩进 7px，画面上就是那道错位。
##
## 2) 发条插进盒身。Key 的转轴（Node2D 原点）在盒身右轮廓以内 8px 处，
##    钥匙贴图里「杆的左端」正好落在这一点；杆伸进盒子里的那截被盒身挡住，
##    外面只剩完整的一截 —— 插进去和长出来是同一个像素位置，所以没有接缝。
##    钥匙的 z 同样在盒身之下。
##
## 3) 两种钥匙形态是**同一条杆**。蝴蝶（正视图，两个圈）和直杆（转过 90°，
##    圈侧过来只剩一条边）两张图的杆在像素上完全重合（x 45..159 / y 68..86）。
##    所以直杆那层垫在下面先淡进来、蝴蝶那层在上面边压扁边淡出：
##    杆始终是实的，屏幕上只有「圈塌下去」这一个动作。

## 可点区域（Rig 本地坐标）。盒身 176×159，留一圈余量
@export var hit_rect: Rect2 = Rect2(-100.0, -86.0, 200.0, 172.0)
## 靠近镜头：放大幅度与下沉量（1.0 / 零位移 = 这一步不存在）
@export var lift_scale: float = 1.32
@export var lift_offset: Vector2 = Vector2(0.0, 30.0)
## 靠近 + 开盖一起走完用多久
@export var open_duration: float = 1.6
## 盖子掀开的角度（弧度）。约 120°：翻过竖直再往右后方倒下去，
## 停在斜上方约 60°——参考图里那片盖子的角度
@export var lid_open_angle: float = 2.20
## 小人站定后脚底离盒口上沿留几像素 —— 留一点是给呼吸浮动，
## 0 会让她在浮动的最低点被盒沿吃掉一两个像素
@export var dancer_stand_gap: float = 2.0
## 小人站定后有多高 = 盒身高度 × 这个比例。
## 参考图里小人（277）比盒子（323）矮一点，约 0.86
@export var dancer_body_ratio: float = 0.86
## 发条这一转什么时候开始 / 转多久（秒）。
## 故意不挂在开盖进度上：开盖是 CUBIC ease-out，进度条前 40% 只占 0.3 秒，
## 按进度算出来的一转只有 0.2 秒，看着像闪一下。这里单独给一段时间。
##
## 中途不给存盘（can_save 会拦住 is_resolving），所以这一转没进存档；
## 读档时按 _k 补成「没转 / 转完」两档即可。
##
## 0.55 秒这个开头是留给参考图那一帧的：盖先开、小人先站上去，
## 这时候发条还是正对镜头的蝴蝶（= 参考图的样子），停半拍再拧过去。
@export var key_turn_delay: float = 0.55
@export var key_turn_time: float = 0.90
## 蝴蝶钥匙转到侧面时压到多扁（1 = 不压）
@export var key_face_squash: float = 0.15
## 转动时整把钥匙带一点点摆角，像手拧过去的（弧度）
@export var key_turn_tilt: float = 0.06

## 呼吸浮动幅度：只往上飘，别往下沉，否则脚会插进盒沿
const DANCER_BOB := 1.4
## 盒身高度的兜底值（贴图取不到时用）
const BODY_FALLBACK_H := 159.0

var _k: float = 0.0
## 发条转到哪了（0 = 蝴蝶正对镜头，1 = 侧过去只剩直杆）。独立计时，见 key_turn_*
var _turn: float = 0.0
var _busy: bool = false

var _rig: Node2D = null
var _body: Sprite2D = null
var _pivot: Node2D = null
var _lid: Sprite2D = null
var _dancer: Sprite2D = null
var _gap: Sprite2D = null
var _glow: Sprite2D = null
var _key: Node2D = null
var _face: Sprite2D = null
var _bar: Sprite2D = null
var _dancer_rest: Vector2 = Vector2.ZERO
var _dancer_stand: Vector2 = Vector2.ZERO


func _on_ready() -> void:
	_rig = get_node_or_null("Rig") as Node2D
	_body = get_node_or_null("Rig/Body") as Sprite2D
	_pivot = get_node_or_null("Rig/LidPivot") as Node2D
	_lid = get_node_or_null("Rig/LidPivot/Lid") as Sprite2D
	_dancer = get_node_or_null("Rig/Dancer") as Sprite2D
	_gap = get_node_or_null("Rig/Gap") as Sprite2D
	_glow = get_node_or_null("Rig/InnerGlow") as Sprite2D
	_key = get_node_or_null("Rig/Key") as Node2D
	_face = get_node_or_null("Rig/Key/Face") as Sprite2D
	_bar = get_node_or_null("Rig/Key/Bar") as Sprite2D

	if _dancer != null:
		_fit_dancer()
		_dancer_rest = _dancer.position
		_dancer_stand = _stand_point()
		_dancer.modulate.a = 0.0
	if _gap != null:
		_gap.modulate.a = 0.0
	if _glow != null:
		_glow.modulate.a = 0.0
	_apply_key_turn(_turn)


## 小人多大：按「盒身高度的 0.86」定，不写死缩放。
## 身高取贴图里真有像素的那段（133×208 的图里只有 142 行有内容），上下留白不算。
## 顺带把节点原点挪到脚底 —— 旋转和呼吸都绕脚转，脚才不会在盒沿上来回打滑。
func _fit_dancer() -> void:
	var used: Rect2i = _used_rect(_dancer.texture)
	if used.size.y <= 0:
		return
	var h: float = _dancer.texture.get_height()
	_dancer.offset = Vector2(0.0, -(float(used.end.y) - h * 0.5))

	var body_h: float = BODY_FALLBACK_H
	if _body != null and _body.texture != null:
		var bu: Rect2i = _used_rect(_body.texture)
		if bu.size.y > 0:
			body_h = float(bu.size.y) * _body.scale.y
	var want: float = body_h * dancer_body_ratio
	_dancer.scale = Vector2.ONE * (want / float(used.size.y))


## 贴图里真正有像素的范围 —— 导入的 PNG 四周常带透明留白，身高、脚底都得按它算
func _used_rect(tex: Texture2D) -> Rect2i:
	if tex == null:
		return Rect2i()
	var img: Image = tex.get_image()
	if img == null or img.is_empty():
		return Rect2i(Vector2i.ZERO, Vector2i(tex.get_size()))
	return img.get_used_rect()


## 脚底落在盒口上沿时，Dancer 这个节点该摆在 Rig 的哪一点。
## 节点原点已经在脚底（见 _fit_dancer），所以这里直接就是「脚放在哪」。
func _stand_point() -> Vector2:
	return Vector2(_dancer_rest.x, _rim_y() + dancer_stand_gap)


## 盒口上沿的 y。不能用贴图顶边 —— 盒身贴图上面留了 67 行空白，
## 拿顶边当盒口，小人会站在离盒子 67px 的空气里。
func _rim_y() -> float:
	if _body == null or _body.texture == null:
		return -79.5
	var used: Rect2i = _used_rect(_body.texture)
	return _body.position.y \
			+ (float(used.position.y) - _body.texture.get_height() * 0.5) * _body.scale.y


## 热区跟着 Rig 一起放大：靠近之后，可点的范围也应该是大的那个
func _hit_test(p: Vector2) -> bool:
	if _busy:
		return false
	var q: Vector2 = p if _rig == null else _rig.transform.affine_inverse() * p
	return hit_rect.has_point(q)


## 全局高亮罩要跟着盒子走 —— 否则放大以后那团光还留在桌上的原位
func hint_center() -> Vector2:
	return global_position + hint_offset + lift_offset * Vfx.smooth01(_k)


func _on_process(_delta: float) -> void:
	_apply_visuals()


## 把「靠近 / 开盖 / 拧发条」换算成画面。单独拆出来，是为了读档时能直接摆到某一帧，
## 而不用等动画从头再播一遍。
func _apply_visuals() -> void:
	var k: float = Vfx.smooth01(_k)

	if _rig != null:
		_rig.position = lift_offset * k
		_rig.scale = Vector2.ONE * lerpf(1.0, lift_scale, k)

	# 小人比盖子晚一点露头：盖先开，人才站起来
	var shown: float = clampf((_k - 0.18) / 0.55, 0.0, 1.0)
	if _dancer != null:
		_dancer.modulate.a = shown
		# 从盒底升到「脚踩盒口上沿」，再叠一点只往上飘的呼吸
		_dancer.position = _dancer_rest.lerp(_dancer_stand, shown)
		_dancer.position.y -= (1.0 - cos(t * 1.9)) * 0.5 * DANCER_BOB * shown
		_dancer.rotation = sin(t * 1.35) * 0.05
	if _gap != null:
		_gap.modulate.a = 0.38 * k
	if _glow != null:
		_glow.modulate.a = 0.40 * k * (0.78 + 0.22 * Vfx.breathe(t, 0.33))
	if _pivot != null:
		_pivot.rotation = lid_open_angle * k
	_apply_key_turn(_turn)


## 发条：蝴蝶（圈朝前）→ 直杆（圈侧过去）。
##
## 两张贴图的杆在像素上完全重合，所以杆根本不用动 —— 直杆那层压在下面先淡进来，
## 上面那片蝴蝶再边压扁边淡出。杆始终是实的，屏幕上只有「圈塌下去」这一个动作，
## 不会出现两层半透明叠在一起、整把钥匙发虚的那一帧。
func _apply_key_turn(turn: float) -> void:
	if _face == null or _bar == null:
		return
	var f: float = clampf(turn, 0.0, 1.0)
	_bar.modulate.a = smoothstep(0.10, 0.45, f)
	# 圈往杆的轴线上压扁（0.15 ≈ 侧过去只剩一条边），同时一路收淡。
	# 收淡必须和压扁同步开始：压到最扁还留着不透明，那圈粗描边会糊成一道黑杠。
	_face.scale = Vector2(1.0, lerpf(1.0, key_face_squash, f))
	_face.modulate.a = 1.0 - smoothstep(0.12, 0.88, f)
	if _key != null:
		# 起手和收尾都回正，中间那一下最用力
		_key.rotation = sin(f * PI) * key_turn_tilt


func _on_press(p: Vector2) -> void:
	if data == null or _busy or not _hit_test(p):
		return
	_open()


# ---------------------------------------------------------------- 存档状态

func save_state() -> Dictionary:
	var s := super.save_state()
	s["k"] = _k
	return s


func restore_state(state: Dictionary) -> void:
	super.restore_state(state)
	if state.is_empty():
		return
	# 旧存档里还有 picked / lift_k（两步式的第一步）。新流程一次点完，
	# 那两个字段不再影响画面 —— 盒子保持关着，等玩家再点一下。
	_k = float(state.get("k", 0.0))
	# 中途不给存，所以存档里只有「没转 / 转完」两种：按 _k 补齐
	_turn = _k
	_busy = false
	_apply_visuals()
	# 盒子已经开了也不能补主题曲：五个音符还没点，旋律要等它们点完才起来。
	# 读档时该不该有音乐，由 InteractMelody 按自己的进度决定。


func _restore_solved() -> void:
	_k = 1.0
	_turn = 1.0
	_busy = false
	_apply_visuals()
	# 同上：这里只把画面摆成「开着的盒子」，不放音乐。


func is_resolving() -> bool:
	return _busy and not _completed


# ---------------------------------------------------------------- 点开

func _open() -> void:
	_busy = true
	unlocked = false
	hide_prompt()
	# 开盒这一声先落定，之后才轮到五个音符，最后才轮到主题曲。
	# 所以这里**不动主旋律**：这一关进场时它压在 -60，继续静着。
	if not data.sfx_open.is_empty():
		AudioDirector.play_sfx(data.sfx_open)
	# change_music 已关，cue_success 只处理成功反馈，不会把音乐放出来。
	cue_success()

	var tw := create_tween()
	tw.tween_property(self, "_k", 1.0, open_duration) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	# 发条单独一条时间轴：等盒子抬起来一点再拧，拧的过程将近一秒
	var tw_key := create_tween()
	tw_key.tween_interval(key_turn_delay)
	tw_key.tween_property(self, "_turn", 1.0, key_turn_time) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	Vfx.motes(self, Rect2(-100.0, -170.0, 200.0, 240.0), 34,
			Color(1.0, 0.90, 0.62, 0.95), -16.0, Vector2(0.08, 0.24))

	await tw.finished
	await speak(data.line_list())
	finish()


func _draw() -> void:
	# 提示弧画在 Rig 的坐标系里：盒子靠近镜头，弧也跟着变大
	if _rig != null:
		draw_set_transform(_rig.position, _rig.rotation, _rig.scale)

	if not is_live():
		return
	var pulse: float = 0.5 + 0.35 * Vfx.breathe(t, 0.42)
	draw_arc(hit_rect.get_center() + Vector2(0, 10), 138.0, 0.0, TAU, 72,
			Color(1.0, 0.97, 0.88, 0.10 * pulse), 2.0, true)
