class_name CryStage
extends Node2D
## 第二关 2.4 → 2.5 那一场：低着头掉眼泪，然后爸爸把手摊开。
##
## 一条秒表，不认关卡键、不写一句面向玩家的话（台词全部来自 LevelData.comic_lines，
## 用 key 取，见 resources/level_data/memory_07b.tres）：
##
##   0.0        白转场退下去：自己的双手压在最前、头帘居中、爸爸的手还没进来，视野是糊的
##   ~0.45      「呜呜……我的风筝！！」浮在画面正中 —— 手绘气泡轻轻呼吸、字在浮
##   0.45–1.95  完全模糊 → 清晰
##   1.95–3.55  清晰停留（把这句看清）
##   3.55–4.65  清晰 → 稍微模糊
##   4.65 起     在「稍微清晰 / 稍微模糊」之间来回（这就是眼泪一直在眼里）
##   5.45        哭够 5 秒：气泡换回规整框，说爸爸第一句，手从头帘后面垂下来
##               （糖贴在掌心，跟手共用一条位移和透明度 —— 一起出现、一起递过来，
##               不是「手先到、糖后冒」）
##   +2.4/+4.8   爸爸第二句、第三句；第三句出现的那一刻糖才可以点
##   点糖        糖化掉 → 爸爸第四句 → 糖糖「嗯……约好了……」→ 交回 LevelDirector 切关
##
## 图层（自上而下，见 level_memory_07_cry.tscn 的 z_index）：
##   自己的双手 Arms(5) → 头帘 Hair(4) → 糖 Candy(3) → 爸爸的手 DadHand(2)
## 头帘挡住爸爸的手腕、几缕发丝压在糖上，自己的双手再压住头帘左右两片。
## 顺序一翻，「低头看自己掌心」的透视就散了。前三张都是 1280×720 同画布对齐，
## 爸爸的手整幅摆正、手心落在画面正中；糖是单独的 527×408 贴图，
## 按示意图原尺寸摆在掌心 (627,238)。
##
## 所有运动都是「读同一个时钟算出来的」，不建补间、不排队：
## 眼泪的模糊、肩膀的起伏、爸爸的手进场，各自只有一条曲线在写自己的属性。

enum Phase { CRY, CALM, OFFER, REPLY, DONE }

@export_group("Watch")
@export var candy_id: StringName = &"mem07_candy"

@export_group("Nodes")
@export var body_path: NodePath = ^"../Body"
@export var hair_path: NodePath = ^"../Body/Hair"
@export var dad_hand_path: NodePath = ^"../Body/DadHand"
@export var candy_path: NodePath = ^"../Body/Candy"
@export var box_path: NodePath = ^"../BoxLayer/Box"

@export_group("Beats")
## 第一句浮出来之前那一点点静默
@export var line_delay: float = 0.45
## 「哭」持续多久（从第一句出现算起）。策划：5 秒之后才进下一个交互
@export var cry_seconds: float = 5.0
## 爸爸前两句之间的间隔（第三句出现时糖才可以点）
@export var dad_gap: float = 2.4
## 糖被拿走之后，爸爸那句 / 糖糖那句各停多久
@export var reply_gap: float = 3.0
## 最后一句念完到切关之间留的气口
@export var finish_hold: float = 1.2
## 爸爸的手从下方伸进来用多久
@export var dad_in_seconds: float = 1.3
## 糖没了之后，爸爸的手收回去用多久
@export var dad_out_seconds: float = 1.5

@export_group("Tears")
## 一开始完全糊住（数值是 EnvironmentState.blur 的同一把尺子）
@export var blur_full: float = 5.0
## 「稍微模糊」的上限 / 下限
@export var blur_soft: float = 1.7
@export var blur_soft_low: float = 0.55
## 完全模糊 → 清晰
@export var blur_in_seconds: float = 1.5
## 清晰停留
@export var blur_hold_seconds: float = 1.6
## 清晰 → 稍微模糊
@export var blur_out_seconds: float = 1.1
## 「稍微清晰 ↔ 稍微模糊」一个来回用多久
@export var blur_cycle_seconds: float = 3.0

@export_group("Body")
## 爸爸的手进场时从画面上方落下来多少（正式美术里手腕藏在头帘后面，
## 所以是「从头帘里垂下来」，不是从画框下沿升上来；上沿全程压在画框上边）
@export var dad_rise: Vector2 = Vector2(36.0, -170.0)
## 糖没了之后，爸爸的手往哪儿退、退多少
@export var dad_leave: Vector2 = Vector2(76.0, -110.0)
## 头帘在哭的时候往下压多少（平静下来会抬起来）
@export var hair_drop: float = 14.0

var _body: Node2D = null
var _hair: Sprite2D = null
var _dad_hand: Sprite2D = null
var _candy: InteractOffer = null
var _box: InkLineBox = null

var _body_home: Vector2 = Vector2.ZERO
var _hair_home: Vector2 = Vector2.ZERO
var _dad_home: Vector2 = Vector2.ZERO
var _candy_home: Vector2 = Vector2.ZERO

var _lines: Array[DialogueLine] = []
var _phase: Phase = Phase.CRY
var _t: float = 0.0
var _pt: float = 0.0
var _cry: float = 1.0
var _blur: float = 0.0
var _dad: float = 0.0
var _dad_gone: float = 0.0
var _taken: bool = false
var _said_2: bool = false
var _said_3: bool = false


func _ready() -> void:
	_collect()
	_blur = blur_full
	LevelDirector.set_filter_value(&"blur", _blur)
	if _box != null:
		_box.alpha = 0.0
		_box.wave = 1.0
		_set_box(0)
	if _dad_hand != null:
		_dad_hand.modulate.a = 0.0
	if _candy != null:
		_candy.visible = false
		_candy.reply = _play_reply
		_candy.taken.connect(_on_candy_taken)
	# 读完存档再判断：存档正停在「糖已经在手里」时，不该让玩家再看一遍五秒的哭
	_sync_from_save.call_deferred()


func _exit_tree() -> void:
	# 这一关把全局模糊拉满过，走之前放回清晰 —— 别让下一关开头先糊一下
	LevelDirector.set_filter_value(&"blur", 0.0)


func _collect() -> void:
	_body = get_node_or_null(body_path) as Node2D
	_hair = get_node_or_null(hair_path) as Sprite2D
	_dad_hand = get_node_or_null(dad_hand_path) as Sprite2D
	_candy = get_node_or_null(candy_path) as InteractOffer
	_box = get_node_or_null(box_path) as InkLineBox
	if _body != null:
		_body_home = _body.position
	if _hair != null:
		_hair_home = _hair.position
	if _dad_hand != null:
		_dad_home = _dad_hand.position
	if _candy != null:
		_candy_home = _candy.position
	var entry := get_parent()
	if entry != null:
		var ld := entry.get("level_data") as LevelData
		if ld != null:
			_lines = ld.comic_list()


## 读档落进来：糖已经在玩家手上，直接摆到「可以点」的那一拍
func _sync_from_save() -> void:
	if _phase != Phase.CRY or _candy == null:
		return
	if not _candy.unlocked:
		return
	_cry = 0.0
	_dad = 1.0
	_blur = 0.0
	_said_2 = true
	_said_3 = true
	if _box != null:
		_box.alpha = 1.0
		_box.wave = 0.0
	_set_box(3)
	_phase = Phase.OFFER


func _process(delta: float) -> void:
	_t += delta
	_pt += delta
	_tick_phase()
	_tick_tears(delta)
	_tick_body(delta)
	_tick_box(delta)


# ---------------------------------------------------------------- 拍子

func _tick_phase() -> void:
	if _phase == Phase.CRY:
		if _pt >= line_delay + cry_seconds:
			_enter_calm()
	elif _phase == Phase.CALM:
		if not _said_2 and _pt >= dad_gap:
			_said_2 = true
			_set_box(2)
		elif not _said_3 and _pt >= dad_gap * 2.0:
			_said_3 = true
			_set_box(3)
			# 糖就是在这句话上才可点的：先把开场闸门放开，LevelDirector
			# 下一拍（0.1s 内）就会解锁它并挂上高亮环
			LevelDirector.release_intro_now()


func _enter_calm() -> void:
	_phase = Phase.CALM
	_pt = 0.0
	_set_box(1)


func _set_box(i: int) -> void:
	if _box == null or i < 0 or i >= _lines.size():
		return
	# 只有糖糖哭腔那句用不规则气泡；爸爸一开口（comic_lines[1]）就换回规整框。
	# 按句序判断，读档直接跳到 [3] 时也自然落在规整框上。
	_box.set_bubble(i == 0)
	_box.set_line(_lines[i].text, _lines[i].speaker)


func _on_candy_taken() -> void:
	_taken = true
	_phase = Phase.REPLY
	_pt = 0.0


# ---------------------------------------------------------------- 眼泪

func _tick_tears(delta: float) -> void:
	if _phase == Phase.CRY:
		_blur = _blur_wanted(_t)
	else:
		# 不哭了：模糊自己退干净，爸爸那张脸才慢慢对上焦
		_blur = lerpf(_blur, 0.0, Vfx.follow(delta, 3.2))
	LevelDirector.set_filter_value(&"blur", _blur)


## 完全模糊 → 清晰 → 稍微模糊 → 在「稍微清晰 / 稍微模糊」之间来回
func _blur_wanted(t: float) -> float:
	var e: float = t - line_delay
	if e <= 0.0:
		return blur_full
	if e < blur_in_seconds:
		return lerpf(blur_full, 0.0, Vfx.smooth01(e / maxf(blur_in_seconds, 0.01)))
	var u: float = e - blur_in_seconds
	if u < blur_hold_seconds:
		return 0.0
	u -= blur_hold_seconds
	if u < blur_out_seconds:
		return lerpf(0.0, blur_soft, Vfx.smooth01(u / maxf(blur_out_seconds, 0.01)))
	var k: float = 0.5 - 0.5 * cos((u - blur_out_seconds) * TAU
			/ maxf(blur_cycle_seconds, 0.01))
	return lerpf(blur_soft_low, blur_soft, k)


# ---------------------------------------------------------------- 身体

func _tick_body(delta: float) -> void:
	_cry = lerpf(_cry, 1.0 if _phase == Phase.CRY else 0.0, Vfx.follow(delta, 2.0))

	# 低头哭的整个画面在很慢地起伏（不是抖，是抽气）
	if _body != null:
		_body.position = _body_home \
				+ Vector2(sin(_t * 1.85) * 2.6, sin(_t * 1.5 + 0.7) * 2.2) * _cry

	# 头帘：哭的时候压得低，平静下来抬起来一点
	if _hair != null:
		_hair.position.y = _hair_home.y + hair_drop * _cry \
				+ sin(_t * 3.15) * 1.7 * _cry

	# 爸爸的手：CALM 之后才进场，糖跟着它一起从头帘里垂下来
	if _phase != Phase.CRY:
		_dad = clampf(_dad + delta / maxf(dad_in_seconds, 0.01), 0.0, 1.0)
	if _taken:
		_dad_gone = clampf(_dad_gone + delta / maxf(dad_out_seconds, 0.01), 0.0, 1.0)
	var k: float = Vfx.smooth01(_dad)
	var offset: Vector2 = dad_rise * (1.0 - k) + dad_leave * _dad_gone
	# 手和糖是同一件东西：同一条位移、同一条透明度，从进场第一帧就一起淡入。
	# 糖若自己一条曲线（以前是按 k > 0.28 硬切、且整颗不透明），就会「手先到、糖后冒」，
	# 像掌心凭空长出一颗糖；这里让它贴在掌心、跟着手一起被递到糖糖眼前。
	var hand_a: float = k * (1.0 - 0.82 * _dad_gone)
	if _dad_hand != null:
		_dad_hand.position = _dad_home + offset
		# 正式美术是一整幅 1280×720 的手层：收回去时淡得比旧占位图更狠一点，
		# 否则停在 38% 会像一张半透明的贴纸浮在画面上
		_dad_hand.modulate.a = hand_a
	if _candy != null and not _taken:
		_candy.position = _candy_home + offset
		_candy.modulate.a = hand_a
		# 第一帧 _dad 还是 0，别在开场那一下把糖闪出来
		_candy.visible = _dad > 0.0


func _tick_box(delta: float) -> void:
	if _box == null:
		return
	# 框的「平静度」：哭的时候满，进下一拍自己慢慢落下去
	_box.wave = lerpf(_box.wave, 1.0 if _phase == Phase.CRY else 0.0,
			Vfx.follow(delta, 2.0))
	# 第一句浮出来那一下
	if _t >= line_delay:
		_box.alpha = clampf((_t - line_delay) / 0.42, 0.0, 1.0)


# ---------------------------------------------------------------- 糖之后那几句

## 糖一没，爸爸先说，糖糖再应。念完才让交互 finish（切关由 LevelDirector 管）。
func _play_reply() -> void:
	_set_box(4)
	await _wait(reply_gap)
	if not is_inside_tree():
		return
	_set_box(5)
	await _wait(reply_gap)
	if not is_inside_tree():
		return
	await _wait(finish_hold)


func _wait(sec: float) -> void:
	if sec <= 0.0 or not is_inside_tree():
		return
	await get_tree().create_timer(sec, false).timeout


# ---------------------------------------------------------------- 给探针看

func phase() -> int:
	return int(_phase)


## 这一场自己走了多少秒（白转场退下去那一刻是 0）
func clock() -> float:
	return _t


func blur_now() -> float:
	return _blur


func box_wave() -> float:
	return _box.wave if _box != null else 0.0


func candy_ready() -> bool:
	return _candy != null and _candy.unlocked
