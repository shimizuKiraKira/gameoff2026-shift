class_name InteractNgMusicBox
extends InteractNgProp
## 二周目那只旧八音盒（R1.2–R1.3）——「怎么打开」照抄一周目。
##
## 一周目的做法在 `interact_touch.gd`（第一关）与 `sleep_beat._apply_key()`（第三关 3.6）：
##
##   1) **发条点 4 下**。钥匙有两张画稿：正对镜头的双圈、侧过去只剩一条杆。
##      每点一下转 90°（两张图在「圈塌下去」这一段里交叉淡化），
##      四下正好一整圈、回到双圈那一态 —— 所以是「两种状态切换 4 次」。
##   2) **第四下之后上盖掀开**：绕盖子**右下角**转 126°，停在斜上方。
##      不是「抬起 + 纵向压扁」那套伪 3D，也不是整块缩小 —— 就是绕铰链转。
##
## 这里只做这两件事；拖上柜子、念台词、解锁下一件仍归 `InteractNgProp`。

## 两张钥匙画稿。杆的左端在两张图里都对准同一个转轴，所以能叠在一起切。
@export var key_face_path: NodePath
@export var key_bar_path: NodePath
## 点哪儿算点中发条 —— 视觉中心。转轴在杆端（盒壁边上），拿它当点击中心会偏左。
@export var key_hit_path: NodePath
## 侧过去时双圈压到多扁（1 = 不压）。和一周目同值：0.15 ≈ 圈只剩一条边
@export var key_face_squash: float = 0.15
## 一下点下去转 90° 用多久
@export var key_step_time: float = 0.30
## 转动时整把钥匙带一点点摆角（弧度），像手拧过去的
@export var key_turn_tilt: float = 0.035
## 上盖掀开的角度（度）与用时。126° ≈ 翻过竖直再往右后方倒一点
@export var hinge_open_deg: float = 126.0
@export var hinge_open_time: float = 0.55

## 转满一圈分几下点：4 下 × 90°
const TURNS := 4

## 发条拧满之后才起这一关的主题曲。`env_ng_ward.tres` 的 `music_db = -60`
## 只负责「开场全静、不继承主界面音乐」，不再代表这一关该响多大。
## 电平 -12 dB = 一周目「放风筝」env_kite_sky.music_db，按用户要求对齐响度。
## bgm_missdream.wav 已用 tools/convert_ost_audio.py 归一到 bgm_sweettime.wav
## 的 RMS（原始外部 OST 是 -36 dBFS 的 float WAV，轻了近 19 dB），所以同一
## 个 dB 就是同一个听感响度，不必给这条音轨单独开增益。
## 第一关发条拧满 → 第二关 env_ng_fall（同样 -12 dB / 同一条流）一路连续，
## 第三关才收掉换抢救曲。淡入 2.6s 与第二关 env.fade 同长，换关不跳变。
const NG_THEME_DB := -12.0
const NG_THEME_FADE := 2.6

var _face: Sprite2D = null
var _bar: Sprite2D = null
var _key: Node2D = null
var _key_hit: Node2D = null
## 双圈的原始缩放（压扁只改 y，收回来时照这个还原）
var _face_scale: Vector2 = Vector2.ONE
var _turns: int = 0
## 转到一整圈的哪儿了（0 = 双圈正对镜头，0.25 / 0.75 = 侧过去）
var _phase: float = 0.0
var _key_tw: Tween = null


func _on_ready() -> void:
	_face = get_node_or_null(key_face_path) as Sprite2D
	_bar = get_node_or_null(key_bar_path) as Sprite2D
	_key_hit = get_node_or_null(key_hit_path) as Node2D
	if _face != null:
		_face_scale = _face.scale
		_key = _face.get_parent() as Node2D
	_apply_key(0.0)


## 点的是发条那一下 → 先转 90°，再让基类走「推进 / 掀盖」。
## 判断只看「这一步的目标节点是不是发条热区」，不需要再往步骤数据里加字段。
func _advance(home: Variant = null) -> void:
	var step := _current()
	if step != null and step.kind == "click" and _key_hit != null and _target(step) == _key_hit:
		_turn_key()
	super(home)


## 钥匙转到哪儿 = 画面。phase 0..1 是一整圈：
## 一圈里钥匙两次正对镜头（0 / 0.5）、两次侧过去（0.25 / 0.75），
## 所以 f = 1 − |cos| 在 0 → 1 → 0 → 1 → 0 之间来回走。
## 和 `sleep_beat._apply_key()` 是同一条曲线、同一组压扁/淡化区间。
func _apply_key(phase: float) -> void:
	_phase = clampf(phase, 0.0, 1.0)
	if _face == null or _bar == null:
		return
	var theta := TAU * _phase
	var f := 1.0 - absf(cos(theta))
	_bar.modulate.a = smoothstep(0.10, 0.45, f)
	# 圈往杆的中轴线上压扁，同时一路收淡 —— 压到最扁还留着不透明的话，
	# 那圈粗描边会糊成一道黑杠
	_face.scale = Vector2(_face_scale.x, _face_scale.y * lerpf(1.0, key_face_squash, f))
	_face.modulate.a = 1.0 - smoothstep(0.12, 0.88, f)
	if _key != null:
		_key.rotation = sin(theta) * key_turn_tilt


func _turn_key() -> void:
	if _turns >= TURNS:
		return
	_turns += 1
	if _key_tw != null and _key_tw.is_valid():
		_key_tw.kill()
	# 一下 = 90°，起手收手都停得住（SINE in-out），像手拧过去的那一下
	_key_tw = create_tween()
	_key_tw.tween_method(_apply_key, _phase, float(_turns) / float(TURNS), key_step_time) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	# 第四下 = 发条转满一整圈 = 这一关第一次有背景音乐。
	# 开场 env_ng_ward 的 music_db=-60 已经把主界面带过来的 Wane 收干净，
	# 这里才从第一个音起 MissDream。不能再 restart_music()：那只重播
	# 声道里留下的那条流（主界面的 Wane / 默认曲），不是这一关的主题曲。
	# 从此一路播到第三关：第二关 env_ng_fall 指同一条流、同档电平，
	# apply_environment 不会换曲也不会从头播；第三关才收掉换抢救曲。
	# 音高也不动 —— 以前那套「越绕越高、从 0.82 推到 1.0」已经去掉了。
	if _turns >= TURNS:
		AudioDirector.play_music(AudioDirector.NG_THEME_MUSIC_PATH,
				NG_THEME_DB, NG_THEME_FADE)


## 上盖：绕铰链（盒子右下角那个点）转到 hinge_open_deg。
## 基类那版是「抬起 + 纵向压扁」，看着像盖子在变扁；这里换成真的转。
func _open_hinge(instant: bool) -> void:
	if _hinge == null or _hinged:
		return
	_hinged = true
	var to := deg_to_rad(hinge_open_deg)
	if instant:
		_hinge.rotation = to
		return
	var tw := create_tween()
	# 发条最后那 90° 走完再掀：两件事同一帧起手，盒子会像在抖
	tw.tween_interval(key_step_time * 0.8 \
			if _key_tw != null and _key_tw.is_valid() else 0.0)
	tw.tween_property(_hinge, "rotation", to, hinge_open_time) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


## 读档：发条转到第几下，按「已经点过几下」补回来。
## 拖上柜子是第 0 步，所以点过几下发条 = _step_i - 1。
func restore_state(state: Dictionary) -> void:
	super(state)
	_turns = clampi(_step_i - 1, 0, TURNS)
	_apply_key(float(_turns) / float(TURNS))
	# 读档停在「发条已经拧好」之后时，那一下点击不会重演，主题曲得自己补上。
	# play_music() 对同一条流是幂等的，不会把已经响着的曲子掐回第一个音；
	# 停在发条之前则什么都不做，这一关照旧全静。
	if _turns >= TURNS:
		AudioDirector.play_music(AudioDirector.NG_THEME_MUSIC_PATH,
				NG_THEME_DB, NG_THEME_FADE)
