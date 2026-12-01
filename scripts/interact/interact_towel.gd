class_name InteractTowel
extends InteractMatch
## 交互预制体 · 凉毛巾（InteractMatch 的专门化）
##
## 拖拽、吸附、按住跟随的整套手感直接复用 Match，只换掉「交给谁」与「放下之后」：
## 别的三选一是「把东西拖进自己掌心」，这里却是妈妈把毛巾递过来、你把它按在自己额头上 ——
## 所以画面上不出现接手的那只手，只出现额头上那一圈「放这里」的淡光；
## 毛巾落稳之后手不动、凉意留下，散开一圈凉色波纹。
##
## 因此只覆盖四处：
##   · _reveal_hand() / _hand_retreat()：不伸手，改成把目标光环淡入淡出
##   · _cue_success_at()：落稳的那一下先响一声凉、再散波纹（不等台词）
##   · _hand_leave()：毛巾留在原地（基类会把它一起带走）
##   · _draw()：那圈目标光与波纹（实时画，不烤进贴图）
##
## 其余的（点位、吸附半径、文案、音效）仍然全在场景与 InteractData 里。

## 波纹持续多久
@export var ripple_time: float = 1.45
## 毛巾落稳之后再往额头方向压一点点
@export var press_offset: Vector2 = Vector2.ZERO
## 波纹的颜色（偏冷的蓝白，和暖房间拉开）
@export var ripple_color: Color = Color(0.74, 0.88, 1.0)
## 拖拽时额头那圈「放这里」的半径
@export var target_radius: float = 78.0
## 波纹最大扩散到多远
@export var ripple_spread: float = 168.0

var _ripple: float = 0.0
var _ripple_at: Vector2 = Vector2.ZERO
var _target_k: float = 0.0
var _target_tw: Tween = null


func _on_ready() -> void:
	super._on_ready()
	# 这只手只是「额头那一点」的锚，不该出现在画面里（妈妈的手由关卡的景自己画）
	if _hand != null:
		_hand.visible = false
		_hand.modulate.a = 0.0
	_hand_shown = false


func _on_process(delta: float) -> void:
	super._on_process(delta)
	_ripple = maxf(0.0, _ripple - delta)
	if _ripple > 0.0 or _target_k > 0.001:
		queue_redraw()


## 第三关的物件放在 assets/art/stage3/ 下（前缀 s3_），基类只认识 ArtAssets。
## 在子类里补一条路由，既不改基类，也不往 ArtAssets 里塞别人的东西。
func tex_of(art_id: StringName) -> Texture2D:
	if String(art_id).begins_with("s3_"):
		return Stage3Assets.tex(art_id)
	return super.tex_of(art_id)


# ---------------------------------------------------------------- 目标光环

## 开始拖：不伸手，只在额头上亮起一圈淡淡的「放这里」
func _reveal_hand() -> void:
	if _hand_shown:
		return
	_hand_shown = true
	_fade_target(1.0, 0.35)


## 没放稳：光环收回去（下次再亮）
func _hand_retreat() -> void:
	if not _hand_shown:
		return
	_hand_shown = false
	_fade_target(0.0, 0.30)


func _fade_target(to: float, dur: float) -> void:
	if _target_tw != null and _target_tw.is_valid():
		_target_tw.kill()
	_target_tw = create_tween()
	_target_tw.tween_method(_set_target, _target_k, to, dur) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _set_target(v: float) -> void:
	_target_k = v
	queue_redraw()


# ---------------------------------------------------------------- 落稳

## 东西吸到额头的那一下：一声凉，同时散开波纹 —— 不等台词念完
func _cue_success_at(pos: Vector2, opt: InteractOption) -> void:
	super._cue_success_at(pos, opt)
	AudioDirector.play_sfx(&"cool")
	_hand_shown = false
	_target_k = 0.0
	_ripple_at = _palm_point() + press_offset
	_ripple = ripple_time


## 放下之后：手本来就不在画面里，只把毛巾按稳
func _hand_leave(i: int) -> void:
	if i >= 0 and i < _items.size():
		var item := _items[i]
		item.z_index = 3
		var ti := create_tween()
		ti.tween_property(item, "position", _palm_point() + press_offset, 0.45) \
				.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		ti.tween_property(item, "rotation", 0.04, 0.45) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	await get_tree().create_timer(0.5, false).timeout


func _restore_solved() -> void:
	super._restore_solved()
	# 读档回来：毛巾应该在额头上，而不是躺回柜面
	for i in range(mini(_items.size(), _opts.size())):
		if _opts[i].correct:
			_items[i].position = _palm_point() + press_offset
			_items[i].modulate.a = 1.0
			_items[i].z_index = 3
	_ripple = 0.0
	_target_k = 0.0
	_hand_shown = false


# ---------------------------------------------------------------- 绘制

func _draw() -> void:
	if _target_k > 0.001:
		# 额头上那一圈「放这里」：一层很淡的冷雾 + 两道呼吸的环
		var c := _palm_point()
		var a: float = _target_k * (0.42 + 0.14 * Vfx.breathe(t, 0.34))
		for i in range(4):
			var k: float = float(i) / 3.0
			draw_circle(c, target_radius * (1.0 - 0.22 * k),
					Color(0.80, 0.91, 1.0, 0.11 * a * (1.0 - k * 0.7)))
		draw_arc(c, target_radius, 0.0, TAU, 56,
				Color(0.78, 0.90, 1.0, a * 0.85), 2.5, true)
		draw_arc(c, target_radius * 0.62, 0.0, TAU, 40,
				Color(0.78, 0.90, 1.0, a * 0.48), 1.6, true)

	if _ripple <= 0.0:
		return
	var k2: float = 1.0 - _ripple / maxf(ripple_time, 0.01)
	for i in range(3):
		var kk: float = clampf(k2 * 1.25 - float(i) * 0.16, 0.0, 1.0)
		if kk <= 0.0 or kk >= 1.0:
			continue
		var r: float = 26.0 + ripple_spread * Vfx.ease_out(kk)
		var a2: float = 0.52 * (1.0 - kk) * (0.7 + 0.3 * float(3 - i) / 3.0)
		draw_arc(_ripple_at, r, 0.0, TAU, 56, Color(ripple_color.r, ripple_color.g,
				ripple_color.b, a2), 4.2 - float(i) * 0.8, true)
