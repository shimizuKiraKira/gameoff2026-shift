class_name InteractChoose
extends BaseInteract
## 交互预制体 · 三选一词卡（第二关：天上缺的是风、是雾，还是床？）
##
## 几张卡片浮在半空，选中的那张沉下来。正解留下来、把这一关走完；
## hold_preview 的选项只演一段就自己退回去 —— 卡片升回原位、提示重新出现，
## 玩家可以接着选另一个（雾 / 床就是这么「试一下再回来」的）。
##
## 卡片不建节点，全部由 _draw() 画：换美术时改这里的颜色与圆角即可，
## 卡片数量与文案完全由 InteractData.options 决定。
## 悬停 / 选中的反馈是「变大 + 卡面提亮 + 影子浮起」，描边始终是中性墨色，
## 不给词卡加红色（或任何强调色）边框 —— 卡片本身的圆角墨线一直都在。

@export_group("Stage Dialogue")
## 这一关的台词由关卡自己的画面内气泡播（不吞点击、不用玩家点推进）。
## 打开后 _preview / _accept 只等一段固定时间，台词由景订阅 interact_answered 自己演。
## 默认 false：其余关卡照旧走全局字幕门控。
@export var stage_dialogue: bool = false
@export var stage_preview_hold: float = 2.6
@export var stage_accept_hold: float = 2.4

@export_group("Cards")
@export var card_size: Vector2 = Vector2(214.0, 98.0)
@export var card_gap: float = 26.0
@export var card_y: float = 0.0
@export var card_radius: float = 18.0

@export_group("Ink")
@export var ink_color: Color = Color(0.98, 0.96, 0.90)
## 卡片压在草地 / 亭子这些深浅不一的东西上，太透会让卡面发脏 —— 0.7 上下最稳
@export var card_color: Color = Color(0.42, 0.55, 0.66, 0.70)
@export var edge_color: Color = Color(0.90, 0.96, 1.0, 0.55)
## 高亮时卡面提亮到的颜色（浅奶油黄，只改卡面、不改描边）
@export var hot_fill: Color = Color(1.0, 0.95, 0.78, 1.0)
## 悬停时居中放大的比例：0.075 = 放大 7.5%
@export var hover_grow: float = 0.075
@export var text_size: int = 40

var _opts: Array[InteractOption] = []
var _hover_idx: int = -1
var _lift: Array[float] = []
var _shake: float = 0.0
var _shake_idx: int = -1
## 选中的那张卡：_fill_k 到 1 时它沉下来，回退时再升回去
var _chosen_idx: int = -1
var _fill_k: float = 0.0
var _previewing: bool = false


func _on_ready() -> void:
	if data != null:
		_opts = data.option_list()
	_lift.resize(_opts.size())
	_lift.fill(0.0)


func _card_rect(i: int) -> Rect2:
	var n := maxi(_opts.size(), 1)
	var total: float = float(n) * card_size.x + float(n - 1) * card_gap
	var x0: float = -total * 0.5
	return Rect2(x0 + float(i) * (card_size.x + card_gap), card_y - card_size.y * 0.5,
			card_size.x, card_size.y)


func _hit_test(p: Vector2) -> bool:
	if _previewing or _chosen_idx >= 0:
		return false
	for i in range(_opts.size()):
		if _card_rect(i).has_point(p):
			return true
	return false


func _on_process(delta: float) -> void:
	_shake = maxf(0.0, _shake - delta * 3.2)
	if _chosen_idx >= 0:
		_fill_k = minf(1.0, _fill_k + delta * 2.6)
	elif _fill_k > 0.0:
		_fill_k = maxf(0.0, _fill_k - delta * 2.8)

	_hover_idx = -1
	if _fill_k <= 0.001:
		for i in range(_opts.size()):
			if _card_rect(i).has_point(mouse):
				_hover_idx = i

	var follow := Vfx.follow(delta, 16.0)
	for i in range(_lift.size()):
		var want: float = 1.0 if i == _hover_idx else 0.0
		_lift[i] = lerpf(_lift[i], want, follow)


func _on_press(p: Vector2) -> void:
	if _previewing or _chosen_idx >= 0:
		return
	for i in range(_opts.size()):
		if not _card_rect(i).has_point(p):
			continue
		var opt := _opts[i]
		if opt.hold_preview:
			_preview(i, opt)
		elif opt.correct or not opt.variant.is_empty():
			_accept(i, opt)
		else:
			_reject(i, opt)
		return


# ---------------------------------------------------------------- 三个去向

func _accept(i: int, opt: InteractOption) -> void:
	solved = true
	unlocked = false
	_chosen_idx = i
	_previewing = false
	hovered = false
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	hide_prompt()
	if not opt.sfx_override.is_empty():
		override_success_sfx(opt.sfx_override)
	announce_answered(opt.variant)

	await get_tree().create_timer(0.45, false).timeout
	cue_success()
	if stage_dialogue:
		await get_tree().create_timer(stage_accept_hold, false).timeout
	else:
		await speak(_lines_for(opt))
	finish(opt.variant)


## 只看一眼：照常通知关卡把景演起来，但演完退回选择
func _preview(i: int, opt: InteractOption) -> void:
	if _previewing or _completed:
		return
	_previewing = true
	_chosen_idx = i
	hovered = false
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	if not opt.sfx_override.is_empty():
		override_success_sfx(opt.sfx_override)
	if data != null and not data.sfx_open.is_empty():
		AudioDirector.play_sfx(data.sfx_open)

	announce_answered(opt.variant)

	var serial := _preview_serial
	if stage_dialogue:
		await get_tree().create_timer(stage_preview_hold, false).timeout
	else:
		await speak(_lines_for(opt))
	if serial != _preview_serial or _completed:
		return
	_revert(opt)


func _revert(opt: InteractOption) -> void:
	_previewing = false
	_chosen_idx = -1
	announce_reverted(opt.variant)
	if not opt.preview_hint.strip_edges().is_empty():
		say(opt.preview_hint, 2.2, false)


func _reject(i: int, opt: InteractOption) -> void:
	_shake_idx = i
	_shake = 1.0
	miss(i)
	if not opt.miss_text.strip_edges().is_empty():
		say(opt.miss_text, 2.4, false)
	await get_tree().create_timer(1.2, false).timeout
	maybe_nudge()


func _lines_for(opt: InteractOption) -> Array:
	var lines := opt.line_list()
	if lines.is_empty() and data != null:
		lines = data.line_list()
	return lines


func _on_reverted(_variant: StringName) -> void:
	_previewing = false
	_chosen_idx = -1
	_hover_idx = -1
	_shake = 0.0
	_shake_idx = -1
	for i in range(_lift.size()):
		_lift[i] = 0.0


# ---------------------------------------------------------------- 存档状态

func is_resolving() -> bool:
	return (_chosen_idx >= 0 or _previewing) and not _completed


func save_state() -> Dictionary:
	var s := super.save_state()
	s["chosen"] = _chosen_idx
	return s


func restore_state(state: Dictionary) -> void:
	super.restore_state(state)
	if state.is_empty():
		return
	_chosen_idx = int(state.get("chosen", -1))
	_previewing = false


func _restore_solved() -> void:
	_previewing = false
	if _chosen_idx < 0:
		for i in range(_opts.size()):
			if _opts[i].correct:
				_chosen_idx = i
				break
	_fill_k = 1.0


# ---------------------------------------------------------------- 绘制

func _draw() -> void:
	for i in range(_opts.size()):
		var r := _card_rect(i)
		var lift: float = _lift[i] if i < _lift.size() else 0.0
		var off: float = -9.0 * lift
		if _shake_idx == i:
			off += sin(t * 40.0) * 12.0 * _shake

		var fade := 1.0
		var drop := 0.0
		var chosen: bool = i == _chosen_idx
		# 悬停看 lift、选中看 _fill_k；两者都只喂给「放大 + 提亮」，不喂给描边
		var glow: float = lift if not chosen else maxf(lift, Vfx.ease_out(_fill_k))
		var grow := 1.0 + hover_grow * lift
		if _fill_k > 0.001:
			if chosen:
				drop = 26.0 * Vfx.ease_out(_fill_k)
				grow += 0.04 * Vfx.ease_out(_fill_k)
			else:
				fade = 1.0 - 0.72 * Vfx.smooth01(_fill_k)
				drop = 46.0 * Vfx.ease_in(_fill_k)
			if fade <= 0.02:
				continue

		# 以卡心为锚放大，卡片才不会往右下偏
		var rr := Rect2(r.get_center() - r.size * grow * 0.5
				+ Vector2(off, off * 0.4 + drop), r.size * grow)
		# 影子整个沉到卡片下沿以外：卡片本身是半透明的，影子压在卡面上会糊成一团脏。
		# 高亮时影子稍大稍深，卡片像浮起来
		Art.wash(self, Vector2(rr.get_center().x, rr.end.y + 10.0),
				rr.size.x * (0.42 + 0.04 * glow), 11.0 + 3.0 * glow,
				Color(0.10, 0.16, 0.22, (0.16 + 0.10 * glow) * fade), 4, 0.02, i + 11)
		var fill := Color(card_color.r, card_color.g, card_color.b, card_color.a * fade)
		fill = fill.lerp(Color(hot_fill.r, hot_fill.g, hot_fill.b, hot_fill.a * fade),
				0.9 * glow)
		draw_colored_polygon(Art.rrect(rr, card_radius), fill)

		# 描边一直用中性墨色：悬停 / 选中都不换成红框
		var pts := Art.rrect(rr, card_radius)
		pts.append(pts[0])
		draw_polyline(pts, Color(edge_color.r, edge_color.g, edge_color.b,
				edge_color.a * fade), 2.2, true)

		# 文字只用字体本身：不加灰色描边、不加外发光（用户：底部字体不要描边，
		# 直接用字体写选项即可）。卡面本身够浅，深墨字直接压上去就清楚。
		Vfx.text(self, rr.get_center(), Loc.t(_opts[i].label), text_size,
				Color(ink_color.r, ink_color.g, ink_color.b, fade),
				Color(0.0, 0.0, 0.0, 0.0), 0)
