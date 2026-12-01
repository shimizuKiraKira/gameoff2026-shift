extends Node2D
## 二周目第三关 · 第三轮「台词弹窗洪流」。
##
## 这一类弹窗是**台词性弹窗**：只演台词，不参与任何判定 ——
##   不吃鼠标（Label 一律 MOUSE_FILTER_IGNORE）、不进 _sprites 命中池、
##   不改抢救流程、失败回环只是清场。玩家在它上面点/拖，事件照样落到
##   下面的抢救交互上，所以「压住某个物件」只影响看得见、不影响点得到。
##
## 用法（由 interact_ng_rescue01 调）：
##   burst(group)  —— 某件交互做完，在这一件的三张坐标上依次落 3 张（仅第三轮）
##   flood()       —— 五件做完后，20 张乱序砸满全屏（返回总时长，给 Stage 等）
##   show_info(no) —— 第二轮单张信息弹窗：落卡后 2 秒自己淡出，不常驻
##   reset()       —— 失败回环 / 每轮开头清场
##   fade_out(dur) —— 轮间转场淡掉（信息弹窗除外，见下方注释）
##
## 文案键：前 15 张按类别从 5 句候选里随机抽 3 句（用户 2026-12-01）。
##   GROUP_KEYS[1..5] = 每组 5 句候选（cart/amp/syr/drip/write 各 5 条）
##   抽中的 3 句按槽位落卡；**没抽中的 2 句本次彻底不出现**（洪水文案以后另给）
##   推车组分两段：车推到一半先落前 2 张，推完再落最后 1 张（burst(1,2)+burst_rest(1)）
##   16..35 = 洪水 20 张的真台词（用户 2026-12-01 给的 20 组中英对照，不再是数字占位）
## 以后替换真台词只改 strings.json，不动这里。

## 单张落下的时长与收势
const CARD_IN := 0.16
const DROP_PX := 6.0
const POP_SCALE := 1.06
## 组内三张的间隔 / 洪水逐张的间隔 / 洪水落完后的静住
const BURST_STAGGER := 0.08
const FLOOD_STAGGER := 0.13
const FLOOD_HOLD := 0.45
## 一次性音效电平（都远低于音乐）
const BURST_DB := -26.0
const BURST_DB_STEP := 2.0
const FLOOD_DB := -23.0

const SFX := &"ng_stamp"

## 每组 5 句候选文案键（strings.json）。组号 = 交互件号（1 推车 / 2 药瓶 / 3 注射 /
## 4 输液 / 5 记录），类别 = cart 拖车 / amp 打开安瓿 / syr 针管吸药 /
## drip 打点滴 / write 写字。burst 时每 组随机抽 3 句，没抽中的不出。
const GROUP_KEYS := {
	1: ["ng_rescue.shout.cart.1", "ng_rescue.shout.cart.2", "ng_rescue.shout.cart.3",
			"ng_rescue.shout.cart.4", "ng_rescue.shout.cart.5"],
	2: ["ng_rescue.shout.amp.1", "ng_rescue.shout.amp.2", "ng_rescue.shout.amp.3",
			"ng_rescue.shout.amp.4", "ng_rescue.shout.amp.5"],
	3: ["ng_rescue.shout.syr.1", "ng_rescue.shout.syr.2", "ng_rescue.shout.syr.3",
			"ng_rescue.shout.syr.4", "ng_rescue.shout.syr.5"],
	4: ["ng_rescue.shout.drip.1", "ng_rescue.shout.drip.2", "ng_rescue.shout.drip.3",
			"ng_rescue.shout.drip.4", "ng_rescue.shout.drip.5"],
	5: ["ng_rescue.shout.write.1", "ng_rescue.shout.write.2", "ng_rescue.shout.write.3",
			"ng_rescue.shout.write.4", "ng_rescue.shout.write.5"],
}

## ---------------------------------------------------------------- 第二轮信息弹窗
## 第二轮共 3 张「信息弹窗」：每张落卡 → 停 INFO_HOLD → 自己淡出，不常驻。
## 复用 0/1/2 号卡位（第二轮永不 burst / flood，begin_round() 的 reset() 会清干净）。
## 位置按物件热区避让过：① 右上角不压笔/对勾，② 左上角只压已做完的推车卡，
## ③ 右下角在全部交互做完才出，那时已无热区要避。
const INFO_HOLD := 2.0
const INFO_OUT := 0.35
const INFO_DB := -24.0
const INFO_POS := [Vector2(1110, 105), Vector2(170, 105), Vector2(1110, 605)]
const INFO_ROT := [-0.8, 0.9, -1.0]
const INFO_KEYS := ["ng_rescue.info.1", "ng_rescue.info.2", "ng_rescue.info.3"]

## 15 张的落点（屏幕坐标 = 卡心）。按「物件热区」避让过：
## 输液夹 278..370/441..557、注射 773..1227/307..703、药瓶 518..762/245..395、
## 笔 713..897/-31..241、两个对勾 858..965/149..239。
## 第 1 组第三张原来在 (650,605)，会压住输液卡右侧与注射卡左缘，已上移到 (630,65)。
const BURST_POS := {
	1: [Vector2(170, 325), Vector2(430, 105), Vector2(630, 65)],
	2: [Vector2(170, 105), Vector2(430, 305), Vector2(670, 505)],
	3: [Vector2(270, 205), Vector2(650, 375), Vector2(1110, 445)],
	4: [Vector2(170, 605), Vector2(910, 375), Vector2(1110, 605)],
	5: [Vector2(590, 205), Vector2(890, 545), Vector2(1110, 105)],
}
## 组内旋转（写死，不用 randf：探针要能复现同一帧）
const BURST_ROT := {
	1: [-1.1, 0.8, -0.4],
	2: [0.6, -1.2, 0.9],
	3: [-0.7, 1.1, -0.9],
	4: [1.0, -0.5, 0.4],
	5: [-1.0, 0.7, -0.8],
}

## 洪水 20 张：Vector4(x, y, 旋转°, 缩放)。
## **不是网格、不按行列算** —— 随机撒点 + 随机旋转 + 局部修复后的定值，
## 顺序也打乱过（第 1 张正中、第 2 张左上、第 3 张右上…）。
## 15 张 + 这 20 张并集 = 100.0000%（2px 网格逐点验，空洞 0），最后一张落下整屏全黑。
## 改这张表必须重跑 tools/ng03_shout_probe.tscn --coverage。
const FLOOD_DATA := [
	Vector4(526, 503, -5.8, 1.06),
	Vector4(136, 186, -1.7, 1.08),
	Vector4(1074, 22, 0.2, 1.28),
	Vector4(260, 541, 2.2, 1.09),
	Vector4(963, 324, -10.5, 1.30),
	Vector4(29, 403, 1.5, 1.21),
	Vector4(1099, 198, -9.6, 1.11),
	Vector4(12, 544, 8.5, 1.16),
	Vector4(1349, 215, -3.1, 1.20),
	Vector4(305, -40, 3.5, 1.10),
	Vector4(1232, 452, -5.1, 1.27),
	Vector4(424, 633, 1.1, 1.13),
	Vector4(-28, 75, 8.3, 1.20),
	Vector4(842, 624, 0.4, 1.05),
	Vector4(418, 479, -7.5, 1.16),
	Vector4(893, 114, -1.4, 1.28),
	Vector4(1067, 745, 7.4, 1.08),
	Vector4(666, 689, -12.0, 1.04),
	Vector4(165, 756, 0.1, 1.11),
	Vector4(1319, 660, -3.3, 1.04),
]

## 卡片底 IMG_2779：322×191，四边黑框 左32/右22/上22/下17，中间是噪声屏。
@export var card_texture: Texture2D
## 文字安全区（内区 268×153，再各留 12px）
@export var text_half_w: float = 118.0
@export var text_half_h: float = 54.0
@export var font_size: int = 30
## 长句兜底的最小字号
@export var font_size_min: int = 20

var _cards: Array[Node2D] = []
var _labels: Array[Label] = []
## 每张卡当前挂的文案键（切语言时按它重取）
var _keys: Array[String] = []
## 第二轮信息弹窗专用标记：这些卡自己走 2 秒生命周期，轮间淡出不许连它们一起收
var _info_mask: Array[bool] = []
## 只给整关回归探针读：本轮一共落过哪几张信息弹窗（append-only，不随 reset 清）
var _info_log: Array[String] = []
## 每次 reset / 重新 flood 都 +1：旧的协程看到代数变了就自己收手
var _gen: int = 0
## 分两段落的组（推车）：burst(group, 2) 时存下抽签结果，burst_rest() 落最后一张
var _pending: Dictionary = {}


func _ready() -> void:
	if card_texture == null:
		push_warning("[ng_shout] 没挂 card_texture，弹窗会是空白的")
	_build_pool()
	if not Loc.language_changed.is_connected(_on_language_changed):
		Loc.language_changed.connect(_on_language_changed)


## 池化 35 张：一次建好，之后只改 visible / 位置 / 文案
func _build_pool() -> void:
	if not _cards.is_empty():
		return
	for i in (BURST_POS.size() * 3 + FLOOD_DATA.size()):
		var n := Node2D.new()
		n.name = "Card%02d" % (i + 1)
		var sp := Sprite2D.new()
		sp.name = "Frame"
		sp.texture = card_texture
		sp.centered = true
		n.add_child(sp)
		var lb := Label.new()
		lb.name = "Text"
		lb.offset_left = -text_half_w
		lb.offset_top = -text_half_h
		lb.offset_right = text_half_w
		lb.offset_bottom = text_half_h
		lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lb.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		## 台词卡不吃鼠标：点在它上面要能穿到下面的抢救交互
		lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lb.add_theme_font_override("font", Fonts.story())
		lb.add_theme_font_size_override("font_size", font_size)
		lb.add_theme_color_override("font_color", Color(1, 1, 1, 1))
		n.add_child(lb)
		n.visible = false
		n.modulate.a = 0.0
		add_child(n)
		_cards.append(n)
		_labels.append(lb)
		_keys.append("")
		_info_mask.append(false)


# ---------------------------------------------------------------- 对外接口

## 某一组做完：随机抽 3 句，落前 count 张（组内 0.08s 依次落，音效 -26/-24/-22dB）。
## count < 3 时抽签结果存进 _pending，剩下那张等 burst_rest() 再落
## （推车：车推到一半 burst(1, 2)，推完 burst_rest(1)）。
func burst(group: int, count: int = 3) -> void:
	if not BURST_POS.has(group):
		return
	count = clampi(count, 1, 3)
	var keys: Array = _pick_keys(group)
	if count < 3:
		_pending[group] = keys
	else:
		_pending.erase(group)
	var pos_list: Array = BURST_POS[group]
	var rot_list: Array = BURST_ROT[group]
	for slot in count:
		var idx: int = (group - 1) * 3 + slot
		_spawn(idx, keys[slot], pos_list[slot], float(rot_list[slot]), 1.0,
				BURST_DB + BURST_DB_STEP * slot, BURST_STAGGER * slot)


## 落这一组的最后一张（burst(group, 2) 之后调）。
## 没存过抽签（异常路径）就现抽 3 句、只落第 3 张，保证卡位/音效节拍一致。
func burst_rest(group: int) -> void:
	if not BURST_POS.has(group):
		return
	var keys: Array = _pending.get(group, [])
	if keys.is_empty():
		keys = _pick_keys(group)
	_pending.erase(group)
	var idx: int = (group - 1) * 3 + 2
	_spawn(idx, keys[2], BURST_POS[group][2], float(BURST_ROT[group][2]), 1.0,
			BURST_DB + BURST_DB_STEP * 2, 0.0)


## 5 句候选随机抽 3 句（洗牌走全局随机数；探针只验数量/位置/字号，
## 不断言具体文案，抽签结果不需要复现）
func _pick_keys(group: int) -> Array:
	var pool: Array = (GROUP_KEYS[group] as Array).duplicate()
	pool.shuffle()
	return pool.slice(0, 3)


## 洪水：20 张乱序砸满。返回「从开始到静住结束」的总秒数，给 Stage 等。
func flood() -> float:
	_gen += 1
	var gen := _gen
	_run_flood(gen)
	return FLOOD_STAGGER * (FLOOD_DATA.size() - 1) + CARD_IN + FLOOD_HOLD


## 失败回环 / 重进本轮：全清（含未跑完的协程与未落完的抽签）
func reset() -> void:
	_gen += 1
	_pending.clear()
	for i in _cards.size():
		var n := _cards[i]
		n.visible = false
		n.modulate.a = 0.0
		n.scale = Vector2.ONE
		n.rotation_degrees = 0.0
		_info_mask[i] = false


## 轮间转场：现有卡片一起淡掉（与白纸弹窗同一拍）。
## 第二轮的信息弹窗自己有 2 秒生命周期，跳过它们 —— 否则「最后一个对号」刚画完
## 就通关，dismiss_popups() 会在 ~0.35s 里把那张卡一起冲掉，玩家根本来不及读。
## 反正下一轮 begin_round() 的 reset() 会清干净。
func fade_out(dur: float = 0.35) -> void:
	_gen += 1
	for i in _cards.size():
		var n := _cards[i]
		if not n.visible or _info_mask[i]:
			continue
		var tw := create_tween()
		tw.tween_property(n, "modulate:a", 0.0, dur) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		tw.tween_callback(func() -> void:
			if is_instance_valid(n):
				n.visible = false)


## 第二轮：落一张信息弹窗，停 INFO_HOLD 秒后自己淡出（no = 1 / 2 / 3）。
## 不用 _gen 当守卫 —— fade_out() 会 +1，但那时信息卡还得继续走完自己的 2 秒；
## 改用 _info_mask 判「这张还是不是刚才那张信息卡」，reset() 会把它清掉。
func show_info(no: int) -> void:
	if no < 1 or no > INFO_POS.size():
		return
	var idx: int = no - 1
	var pos: Vector2 = INFO_POS[idx]
	var n: Node2D = _cards[idx]
	_info_log.append(INFO_KEYS[idx])
	_info_mask[idx] = true
	_spawn(idx, INFO_KEYS[idx], pos, float(INFO_ROT[idx]), 1.0, INFO_DB, 0.0)
	_fit_info_text(_labels[idx])
	var tw := create_tween()
	tw.tween_interval(CARD_IN + INFO_HOLD)
	tw.tween_callback(func() -> void:
		if not _info_mask[idx] or not is_instance_valid(n) or not n.visible:
			return
		var out := create_tween()
		out.tween_property(n, "modulate:a", 0.0, INFO_OUT) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		out.tween_callback(func() -> void:
			if not _info_mask[idx] or not is_instance_valid(n):
				return
			n.visible = false
			_info_mask[idx] = false))


## 探针：当前在场（按出场顺序）的卡
func active_cards() -> Array:
	var out: Array = []
	for i in _cards.size():
		var n := _cards[i]
		if n.visible and n.modulate.a > 0.5:
			out.append({
				"no": i + 1,
				"pos": n.position,
				"rot": n.rotation_degrees,
				"scale": n.scale.x,
				"key": _keys[i],
				"text": _labels[i].text,
			})
	return out


func visible_count() -> int:
	return active_cards().size()


## 整关回归探针：第二轮落过的信息弹窗文案键（应该正好 2 个）
func info_log() -> Array:
	return _info_log.duplicate()


## 探针：按 0 基拿某一张卡的 Label（查字号/折行用）
func card_label(i: int) -> Label:
	if i < 0 or i >= _labels.size():
		return null
	return _labels[i]


func total_slots() -> int:
	return _cards.size()


# ---------------------------------------------------------------- 内部

func _spawn(idx: int, key: String, pos: Vector2, rot: float, s: float,
		db: float, delay: float) -> void:
	if idx < 0 or idx >= _cards.size():
		return
	var n := _cards[idx]
	_set_text(idx, key)
	n.position = pos + Vector2(0.0, -DROP_PX)
	n.rotation_degrees = rot
	n.scale = Vector2.ONE * (s * POP_SCALE)
	n.modulate.a = 0.0
	n.visible = true
	var tw := create_tween()
	if delay > 0.0:
		tw.tween_interval(delay)
	tw.tween_callback(func() -> void:
		AudioDirector.play_sfx(SFX, db))
	tw.set_parallel(true)
	var in_sec := CARD_IN
	tw.tween_property(n, "modulate:a", 1.0, in_sec) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(n, "position", pos, in_sec) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(n, "scale", Vector2.ONE * s, in_sec) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _run_flood(gen: int) -> void:
	for i in FLOOD_DATA.size():
		if gen != _gen or not is_inside_tree():
			return
		var v: Vector4 = FLOOD_DATA[i]
		var idx: int = 15 + i
		var key := "ng_rescue.shout.%d" % (16 + i)
		_spawn(idx, key, Vector2(v.x, v.y), v.z, v.w, FLOOD_DB, 0.0)
		if i < FLOOD_DATA.size() - 1:
			await get_tree().create_timer(FLOOD_STAGGER, false).timeout


func _set_text(idx: int, key: String) -> void:
	_keys[idx] = key
	var lb := _labels[idx]
	lb.text = Loc.t(key)
	_fit_text(lb)


## 信息弹窗专用：中文短语宁可小几号也要压成一行，
## 否则 30px 下「推一支肾上腺素！」会被拆成「推一支肾上腺 / 素！」。
## 英文长句一行塞不下就退回 _fit_text()，让它按单词折行（不硬缩到 20px）。
func _fit_info_text(lb: Label) -> void:
	var font := lb.get_theme_font("font")
	if font == null:
		return
	# 拉丁长句按单词折两行比硬压到 21px 一行清楚得多：交给 _fit_text()
	if lb.text.contains(" "):
		_fit_text(lb)
		return
	var max_w := text_half_w * 2.0
	var size := font_size
	while size > font_size_min:
		if font.get_string_size(lb.text,
				HORIZONTAL_ALIGNMENT_LEFT, -1.0, size).x <= max_w:
			lb.add_theme_font_size_override("font_size", size)
			return
		size -= 1
	_fit_text(lb)


## 按真实折行结果降到装得下为止（中英都只改 strings.json，不能指望同一字号）
func _fit_text(lb: Label) -> void:
	var font := lb.get_theme_font("font")
	if font == null:
		return
	var max_w := text_half_w * 2.0
	var max_h := text_half_h * 2.0
	var size := font_size
	lb.add_theme_font_size_override("font_size", size)
	while size > font_size_min:
		var extent := font.get_multiline_string_size(
				lb.text, HORIZONTAL_ALIGNMENT_CENTER, max_w, size)
		if extent.x <= max_w + 0.5 and extent.y <= max_h + 0.5:
			break
		size -= 1
	lb.add_theme_font_size_override("font_size", size)


func _on_language_changed(_code: String) -> void:
	for i in _cards.size():
		if _keys[i].is_empty():
			continue
		_labels[i].text = Loc.t(_keys[i])
		if _info_mask[i]:
			_fit_info_text(_labels[i])
		else:
			_fit_text(_labels[i])
