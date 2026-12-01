class_name InteractMelody
extends BaseInteract
## 交互预制体 · 按顺序点亮五个八分音符
##
## 八音盒的盖子打开之后，音符从画面下方**一颗一颗**浮上来：画面上永远只有
## 左边那颗和「刚被点开的那一颗」，点过几颗就走几颗，五颗不会同时铺在屏幕上。
## 点中的那一刻：亮起、弹一下、撒一圈光点、响一个音，下一颗才跟着升上来。
## 点错不惩罚 —— 只有那一颗轻轻沉一下：它还不是这一颗（现在几乎点不到）。
##
## 「下一颗是哪一颗」由三件事同时指出来：
##   · 屏幕上那句提示（Prompt）
##   · 下一颗外面那圈呼吸的金环（_draw）
##   · 全局高亮罩（hint_center 指着下一颗走）
##
## 音画对齐：点击的那一帧先响这一颗的音，隔 reveal_delay 再让下一颗冒头 ——
## 听感上是那一声把下一颗托出来的，而不是「先看见、后听见」。
##
## 这一关的音频三段式（点盒子那一下只管开盒声，这里管后两段）：
##   1. 五颗依次响 C E G A G（第五颗与第三颗共用 G.wav）；
##   2. 第五颗点完、最后一个音落定，本关曲子（env_room.music_path 指定的
##      SweetTime）才从第一个音淡进来；
##   3. 淡入用的是这一关写在 mem04_notes.tres 里的常规电平（-14 dB），
##      与后面几关的 music_db 一致 —— 不额外把音乐推大。
## 起曲走 AudioDirector.start_level_music()：本关 env.music_db = -60 只把
## 主旋律收干净、**并不换流**，声道里留着的往往是主界面的 stiilCalm ——
## 绝不能用 restart_music() 重播它（那样会先响几秒主题界面音乐，到下一关
## 才被切成关卡曲）。新接口明确换到本关曲、清掉主题音乐残留，且幂等：
## 重复点击不会重头，也不会打断已经响着的旋律。
## 读档回来时按自己的进度补：五颗没点完就继续静音，点完了才把本关曲接上。
##
## 音符位置是本地坐标，交互节点本身摆在 (0, 0) —— 所以本地坐标就是屏幕坐标。

const NOTE_COUNT := 5

## 五颗音符的中心点（左下 → 左中 → 中 → 右中 → 右下）。中间那颗最低，
## 是为了让开举到镜头前之后占住画面中央的八音盒。
@export var note_homes: PackedVector2Array = PackedVector2Array([
	Vector2(152.0, 592.0), Vector2(396.0, 618.0), Vector2(640.0, 640.0),
	Vector2(884.0, 618.0), Vector2(1128.0, 592.0),
])
## 音符的显示宽度（贴图是 96×120，等比缩放）
@export var note_size: float = 86.0
## 点击判定半径。比音符本身略小一点，五颗之间不会抢
@export var hit_radius: float = 52.0
## 从下方多远浮上来
@export var rise_from: float = 74.0
## 一颗从「还在下面」到「完全到位」用多久
@export var pop_duration: float = 0.62
## 点完之后隔这么久，下一颗才开始冒头。
## 那一声「叮」先响出来、音符再跟着声音升起来 —— 音画是对齐的。
@export var reveal_delay: float = 0.08
## 原地上下漂浮：幅度（像素）与频率（Hz）。
## 每颗的相位和频率都错开一点点 —— 五颗才不会像一串提线木偶同起同落。
@export var float_amp: float = 8.0
@export var float_speed: float = 0.5
## 点完最后一颗之后，五颗一起飘走用多久
@export var out_duration: float = 0.9
## 最后一声 G 落定多久再起主题曲（给单音留一点余韵，别硬压上去）
@export var theme_delay: float = 0.75

var _notes: Array[Sprite2D] = []
var _glows: Array[Sprite2D] = []
var _glow_scale: float = 1.0

## 每颗自己的浮现进度：0 = 还没出现（贴在屏幕下方、全透明），1 = 完全到位。
## 只有 _next 那一颗会推进 —— 点完一颗，下一颗才开始往上冒。
var _appear_t: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0]
## 刚点开的那一颗要等这个数减到 0 才开始浮现（音先响，画随后）
var _reveal_hold: float = 0.0
## 每颗这一帧的实际位置（含上下漂浮）。点击判定 / 金环 / 高亮罩都读它，
## 免得「画在漂、判定圈不动」。
var _pos: Array[Vector2] = []
## 每颗自己的三个进度：亮起 / 点击闪光 / 点错的轻沉
var _lit: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0]
var _flash: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0]
var _sink: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0]
## 扩散圆环：{"pos": Vector2, "r": float, "a": float}
var _rings: Array[Dictionary] = []

## 已点亮的数量 = 下一颗该点的索引
var _next: int = 0
## 浮入演完、可以点了
var _armed: bool = false
## 最后一颗点完之后的收尾演出
var _busy: bool = false
var _out: float = 0.0
var _out_target: float = 0.0
## 主题曲只起一次：正常流程在 _sing_out，读档恢复 / 外部直接 finish 都可能再喊一遍
var _theme_started: bool = false


func _on_ready() -> void:
	var tex: Texture2D = ArtAssets.tex(ArtAssets.UI_NOTE)
	_glow_scale = note_size * 1.62 / 256.0

	for i in NOTE_COUNT:
		_pos.append(_home(i))

		var s := Sprite2D.new()
		s.texture = tex
		s.position = _home(i) + Vector2(0.0, rise_from)
		s.scale = Vector2.ONE * (note_size / 96.0)
		s.modulate = Color(0.80, 0.79, 0.76, 0.0)
		s.z_index = 10
		add_child(s)
		_notes.append(s)

		var g := Vfx.additive(self, ArtAssets.FX_GLOW, s.position, note_size * 1.62,
				Color(1.0, 0.86, 0.52, 0.0), 9)
		_glows.append(g)


## 轮到自己时先把台面上的字幕收干净 —— 音符就在字幕那一条上，
## 上一关那句话的余影不能和音符叠在一起。
func _on_unlock() -> void:
	LevelDirector.clear_narration()


# ---------------------------------------------------------------- 画面

func _on_process(delta: float) -> void:
	_out = lerpf(_out, _out_target, Vfx.follow(delta, 3.4))

	# 新的一颗：先在下面等着，「叮」响过 reveal_delay 才往上冒
	if _reveal_hold > 0.0:
		_reveal_hold = maxf(0.0, _reveal_hold - delta)
	# 点过的几颗继续把浮现走完 —— 它可能在半路就被点中了，别让它僵在那儿
	for i in _next:
		_appear_t[i] = minf(1.0, _appear_t[i] + delta / maxf(pop_duration, 0.01))
	# 只有「下一颗」从 0 开始推进；后面没轮到的都停在 0
	if _next < NOTE_COUNT and _reveal_hold <= 0.0:
		_appear_t[_next] = minf(1.0,
				_appear_t[_next] + delta / maxf(pop_duration, 0.01))

	for i in range(_rings.size() - 1, -1, -1):
		var r: Dictionary = _rings[i]
		r["r"] = float(r["r"]) + delta * 290.0
		r["a"] = float(r["a"]) - delta * 2.1
		if float(r["a"]) <= 0.0:
			_rings.remove_at(i)

	_update_notes(delta)

	# 第一颗浮到位就能点，不必等它完全停稳 —— 等待越短，手上的感觉越顺
	if not _armed and not _busy and _appear_t[0] >= 0.62:
		_armed = true


## 把「亮了几颗 / 刚点了哪颗 / 谁该点」换算成每一帧的画面。
## 全部走指数平滑而不是补间：这些值随时可能被新的点击改掉，
## 一条常驻的补间会在下一次点击时和旧补间抢同一个属性。
func _update_notes(delta: float) -> void:
	var base_scale: float = note_size / 96.0

	for i in NOTE_COUNT:
		var target: float = 1.0 if i < _next else 0.0
		_lit[i] = lerpf(_lit[i], target, Vfx.follow(delta, 8.0))
		_flash[i] = maxf(0.0, _flash[i] - delta * 2.3)
		_sink[i] = maxf(0.0, _sink[i] - delta * 1.7)

		var k: float = _appear_t[i]
		var pop: float = Vfx.pop_in(k)
		var appear: float = clampf(k * 2.4, 0.0, 1.0)

		# 相位和频率都按颗错开：五颗各漂各的，像悬在空气里，而不是钉死的一条线。
		# 频率差得很小（0.86~1.14 倍），所以不会越漂越散、也不会整齐划一地上下。
		var wave: float = t * TAU * float_speed * (0.86 + 0.07 * float(i)) + float(i) * 1.9
		var bob: float = sin(wave) * float_amp
		var sway: float = sin(wave * 0.7 + float(i) * 1.3)

		var pos: Vector2 = _home(i)
		pos.y += rise_from * (1.0 - pop)
		pos.y += bob * appear
		pos.y -= 9.0 * _lit[i]
		pos.y += 7.0 * _sink[i]
		pos.y -= 34.0 * _out
		pos.x += sway * 1.8 * appear
		pos.x += sin(t * 1.15 + float(i) * 0.85) * 2.4 * _lit[i]
		_pos[i] = pos

		var sc: float = base_scale * (0.88 + 0.12 * pop)
		sc *= 1.0 + 0.18 * _lit[i] + 0.32 * _flash[i]
		if i == _next and _armed and not _busy:
			sc *= 1.0 + 0.035 * Vfx.breathe(t, 0.55)
		sc *= 1.0 - 0.10 * _out

		var s: Sprite2D = _notes[i]
		s.position = pos
		s.scale = Vector2.ONE * sc
		# 没点亮偏灰偏冷、点亮后偏暖偏亮：只靠明暗差不够，色温差才一眼看得出
		var shade: float = lerpf(0.70, 1.0, _lit[i])
		s.modulate = Color(shade, shade * lerpf(0.985, 1.0, _lit[i]),
				shade * lerpf(0.945, 0.855, _lit[i]), appear * (1.0 - _out))

		var g: Sprite2D = _glows[i]
		g.position = pos
		g.scale = Vector2.ONE * _glow_scale * (1.0 + 0.18 * _lit[i] + 0.45 * _flash[i]) \
				* (1.0 - 0.20 * _out)
		var ga: float
		if i < _next:
			ga = 0.46 + 0.30 * _flash[i]
		elif i == _next and _armed and not _busy:
			ga = 0.14 + 0.16 * Vfx.breathe(t, 0.55)
		else:
			ga = 0.05
		g.modulate = Color(1.0, 0.86, 0.52, ga * appear * (1.0 - _out))


func _draw() -> void:
	if not is_live():
		return
	# 下一颗的金环：两层，外圈更淡、呼吸幅度更大。
	# 中心取那颗的实际位置（它在上下漂），并随它浮现一起淡入 —— 不让金环
	# 先于音符出现在半空中一个空位子上。
	if _armed and not _busy and _next < NOTE_COUNT:
		var c: Vector2 = _pos[_next] if _next < _pos.size() else _home(_next)
		var fade: float = clampf((_appear_t[_next] - 0.30) / 0.45, 0.0, 1.0)
		if fade > 0.0:
			var pulse: float = Vfx.breathe(t, 0.6)
			draw_arc(c, note_size * 0.66 + 5.0 * pulse, 0.0, TAU, 64,
					Color(1.0, 0.88, 0.55, (0.22 + 0.16 * pulse) * fade), 2.5, true)
			draw_arc(c, note_size * 0.80 + 12.0 * pulse, 0.0, TAU, 64,
					Color(1.0, 0.92, 0.68, (0.09 + 0.09 * pulse) * fade), 1.5, true)
	for r in _rings:
		draw_arc(r["pos"], float(r["r"]), 0.0, TAU, 48,
				Color(1.0, 0.91, 0.64, float(r["a"]) * 0.5), 3.0, true)


# ---------------------------------------------------------------- 输入

func _hit_test(p: Vector2) -> bool:
	return _armed and not _busy and _note_at(p) >= 0


## 取最近的一颗（不用「第一个命中」：判定圈挨得近时，先到先得更符合直觉）。
## 还没浮上来的那颗不算 —— 否则会点到画面外一个看不见的东西。
func _note_at(p: Vector2) -> int:
	var best: int = -1
	var best_d: float = hit_radius
	for i in NOTE_COUNT:
		if _appear_t[i] < 0.55:
			continue
		var d: float = p.distance_to(_pos[i] if i < _pos.size() else _home(i))
		if d <= best_d:
			best_d = d
			best = i
	return best


func _on_press(p: Vector2) -> void:
	if not _armed or _busy or data == null:
		return
	var i: int = _note_at(p)
	# 已经亮过的那几颗不再响应：顺序只能往前走
	if i < 0 or i < _next:
		return
	if i == _next:
		_light(i)
	else:
		_wrong(i)


func _light(i: int) -> void:
	var at: Vector2 = _pos[i] if i < _pos.size() else _home(i)
	_flash[i] = 1.0
	_rings.append({"pos": at, "r": note_size * 0.48, "a": 0.95})
	# 这一声就是它自己的音。同一帧把「下一颗」放出来，只让它压着 reveal_delay
	# 等一小会儿 —— 玩家听到的是这一声把下一颗托出画面，而不是音画各演各的。
	AudioDirector.play_sfx(_sfx(i))
	Vfx.motes(self, Rect2(at - Vector2(78.0, 78.0), Vector2(156.0, 156.0)), 14,
			Color(1.0, 0.93, 0.72, 0.92), -30.0, Vector2(0.08, 0.20))
	_next += 1
	if _next >= NOTE_COUNT:
		_sing_out()
	else:
		_reveal_hold = reveal_delay


func _wrong(i: int) -> void:
	_sink[i] = 1.0
	miss(i)


# ---------------------------------------------------------------- 收尾

## 五颗全亮了：最后一圈暖光、满屏光尘，然后五颗一起往上飘走，
## 台词等它们走干净了再念 —— 否则字幕会和音符挤在同一条上。
func _sing_out() -> void:
	_busy = true
	unlocked = false
	hide_prompt()
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)

	var c := Vector2.ZERO
	for i in NOTE_COUNT:
		c += _home(i)
	c /= float(NOTE_COUNT)
	_rings.append({"pos": c, "r": note_size * 0.5, "a": 1.0})
	Vfx.motes(self, Rect2(Vector2(100.0, 540.0), Vector2(1080.0, 170.0)), 52,
			Color(1.0, 0.94, 0.74, 0.95), -26.0, Vector2(0.10, 0.26))

	# 等最后一声 G 落定，本关旋律才接上：先换到本关曲的第一个音，
	# 再按常规电平淡入。音符往上飘走的那一段，就是旋律起来的那一段。
	await get_tree().create_timer(theme_delay, false).timeout
	_start_theme(1.6)
	_out_target = 1.0
	await get_tree().create_timer(out_duration, false).timeout
	if data != null:
		await speak(data.line_list())
	_out = 1.0
	_update_notes(0.0)
	finish()


## 五个音点完 = 本关旋律的起点。幂等：正常流程、读档恢复、外部直接 finish
## 三条路都可能走到这里，只让第一条真的动音乐。
##
## 电平取自 data.music_db（-14 dB，与后面几关一致），**不做任何额外抬高**；
## change_music 是这份数据里的总开关，策划关掉它就整关只留五个单音。
## 起哪一首不在脚本里写死：AudioDirector 按本关 env.music_path 取，
## 顺手收掉主界面流在声道 / 副声道里的残留，并且重复调用不会重头播。
func _start_theme(fade: float = 1.6) -> void:
	if _theme_started or data == null or not data.change_music:
		return
	_theme_started = true
	AudioDirector.start_level_music(data.music_db, fade)


# ---------------------------------------------------------------- 存档状态

## 正常流程走 _sing_out 收尾；万一被外部直接 finish（冒烟测试 / 调试分支），
## 也要把五颗音符立刻收干净 —— 不能让它们留在画面上，挡住下一件东西。
func finish(variant: StringName = &"") -> void:
	if not _completed:
		if _next >= NOTE_COUNT:
			_start_theme()
		_out = 1.0
		_out_target = 1.0
		_update_notes(0.0)
	super(variant)


func save_state() -> Dictionary:
	var s := super.save_state()
	s["next"] = _next
	# 每颗浮现到了哪里也要存：只存 _next 的话，半路存档的那一颗读回来会「跳」到位
	s["appear"] = _appear_t.duplicate()
	s["hold"] = _reveal_hold
	s["out"] = _out
	s["out_target"] = _out_target
	return s


func restore_state(state: Dictionary) -> void:
	super.restore_state(state)
	if state.is_empty() or _completed:
		return
	_next = clampi(int(state.get("next", 0)), 0, NOTE_COUNT)
	_reveal_hold = maxf(0.0, float(state.get("hold", 0.0)))
	var appear: Array = state.get("appear", [])
	for i in NOTE_COUNT:
		# 旧存档没有 appear：点过的算已出现，正在点的那颗算刚浮现完
		var fallback: float = 1.0 if i <= _next else 0.0
		var k: float = float(appear[i]) if i < appear.size() else fallback
		_appear_t[i] = clampf(k, 0.0, 1.0)
	_out = clampf(float(state.get("out", 0.0)), 0.0, 1.0)
	_out_target = clampf(float(state.get("out_target", 0.0)), 0.0, 1.0)
	_busy = _out_target > 0.0
	_armed = not _busy and _appear_t[0] >= 0.62
	_update_notes(0.0)
	# 存档停在「五颗已点完、还在收尾」：本关旋律当时已经起来了，读档要接上。
	# 没点完就什么都不做 —— 这一段本来就该是静音的。
	if _next >= NOTE_COUNT:
		_start_theme(0.4)


func _restore_solved() -> void:
	_next = NOTE_COUNT
	_armed = false
	_busy = false
	_reveal_hold = 0.0
	for i in NOTE_COUNT:
		_appear_t[i] = 1.0
	_out = 1.0
	_out_target = 1.0
	_update_notes(0.0)
	# 读档回来整件已经做完：本关旋律不能因为「没重新点过五个音」就一直缺席
	_start_theme(0.4)


## 收尾演出期间不给存档：中间态存下去，读回来没有 finish 可以接
func is_resolving() -> bool:
	return _busy and not _completed


# ---------------------------------------------------------------- 配置

func _home(i: int) -> Vector2:
	if i >= 0 and i < note_homes.size():
		return note_homes[i]
	return Vector2(640.0 + float(i - 2) * 240.0, 620.0)


func _sfx(i: int) -> StringName:
	if data != null and i >= 0 and i < data.sfx_sequence.size():
		return data.sfx_sequence[i]
	return &""


func _prompt_source() -> String:
	if data == null:
		return ""
	if _next > 0 and not data.prompt_after.strip_edges().is_empty():
		return data.prompt_after
	return data.prompt


## 全局高亮罩跟着「下一颗」走（取它这一帧的实际位置，含漂浮）
func hint_center() -> Vector2:
	var i: int = clampi(_next, 0, NOTE_COUNT - 1)
	return to_global(_pos[i] if i < _pos.size() else _home(i))


func hint_radius() -> float:
	return note_size * 0.72
