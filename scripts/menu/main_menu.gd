class_name MainMenu
extends Control
## 开始界面。整个游戏的入口。
##
## 它只做 UI 响应：点「开始回忆」时清档、重置周目，把决定交给
## LevelDirector.start_game()，自己绝不换场景。
## 文案全部来自 MenuData 与 Loc，脚本里没有一句面向玩家的话。
##
## 版面按美术稿（bg_menu_1 + 两张带字的参考图）复刻：
##   标题居中偏左（墨迹中心 x≈630），选项五条，行距 100，不加方框。
##   云朵压在选项图层下面；风筝与西瓜在画面右侧发光并轻微抖。
##
## 背景与「开始」键文案按周目三态切换（见 MenuState）：
##   一       → 开始回忆
##   二       → 开始陪护
##   三       → 再次回忆（两段梦都走完了，再点就是从头重看一遍）
## 三态点「再次回忆」不直接进梦：整页模糊泛白，白里把自动进度拨回
## 「从未玩过」，露出来的就是一周目那一页（_begin_accompany）。
## 三态也是唯一「不许再入梦」的一页：继续游戏 / 读取游戏置灰拒点，
## 否则会落回一周目尾部、通关时又被 finish_run(1) 推进二周目。

const MENU_DATA_PATH := "res://resources/ui/menu_data.tres"
const ITEM_SCENE := preload("res://scenes/menu/MenuItem.tscn")
const SETTINGS_SCENE := preload("res://scenes/ui/SettingsPanel.tscn")
const SLOTS_SCENE := preload("res://scenes/ui/SaveSlotsPanel.tscn")

## 选项的宽与行距：美术稿上四条四字选项的墨迹高 36–48、行距 100，
## 所以字高 68 的条目 + 32 的间隔正好压在 100 上。
const ITEM_WIDTH := 320.0
const ITEM_HEIGHT := 68.0
const ITEM_SPACING := 32.0
## 第一行的上沿 = 墨迹中心 248 - 34；五条走完正好落在 682
const ITEMS_TOP := 214.0
const ITEMS_LEFT := 470.0

## 标题版面（按两张参考图实测的墨迹反推）：
##   中文「甜梦」墨迹 290×140 → 152pt；英文 Sweet Dream 墨迹 525×88 → 100pt
## offset 是相对场景里标称位置的微调，只用来对齐墨迹中心。
const TITLE_LOOK := {
	"zh": {"size": 152, "offset": Vector2(0.0, 0.0)},
	"en": {"size": 101, "offset": Vector2(9.0, -16.0)},
}

## 标题字色：场景里那支近白字是配第一态的深底画的。二 / 三态都是浅底
## （二态黑白病房封面、三态病床边的病房），白字会糊掉 —— 所以二 / 三态
## 都把「甜梦」压成深墨（跟二周目字幕的大字墨色同值）。一态显式设回近白，
## 避免从浅底态退回来时 theme override 残留。五条菜单项的字色一律不动。
const TITLE_COLOR_LIGHT := Color(0.996, 0.996, 0.984, 1.0)
const TITLE_COLOR_INK := Color(0.09, 0.09, 0.10, 1.0)

## 菜单项字色：默认是美术稿的暖橄榄灰（MenuItem 里那对常量）。
## 二 / 三态都是浅底封面，橄榄灰压上去发闷 —— 跟标题一样压成墨黑
## （同 TITLE_COLOR_INK），悬停加深到纯黑。
const ITEM_COLOR_INK_IDLE := Color(0.09, 0.09, 0.10, 0.92)
const ITEM_COLOR_INK_HOVER := Color(0.0, 0.0, 0.0, 1.0)

@onready var bg: TextureRect = $Bg
@onready var decor: MenuDecor = $Decor
@onready var title_label: Label = $Title
@onready var menu_box: VBoxContainer = $MenuBox
@onready var whiteout: MenuWhiteout = $Whiteout

var _data: MenuData = null
var _settings: SettingsPanel = null
var _slots: SaveSlotsPanel = null
var _items: Array[MenuItem] = []
var _locked: bool = false


func _ready() -> void:
	LevelDirector.register_menu(self)
	await LevelDirector.ensure_ready()

	_data = load(MENU_DATA_PATH) as MenuData
	if _data == null:
		push_error("主菜单数据缺失：" + MENU_DATA_PATH)
		return

	_settings = SETTINGS_SCENE.instantiate() as SettingsPanel
	add_child(_settings)
	_settings.closed.connect(_on_overlay_closed)

	_slots = SLOTS_SCENE.instantiate() as SaveSlotsPanel
	add_child(_slots)
	_slots.closed.connect(_on_overlay_closed)
	_slots.slot_action.connect(_on_slot_action)

	Loc.language_changed.connect(_on_language_changed)

	_build()
	_apply_tone()
	# 三态菜单音乐（初见 stiilCalm / 待入二周目 Wane / 结束八音盒）：
	# 判定交给 MenuState 一处，这里只把结果递过去。首次进场与从梦境回来
	# 两个入口都走 AudioDirector.enter_menu()，二态换成哪首只改那一处。
	AudioDirector.enter_menu(MenuState.stage())
	LevelDirector.fade_in(1.6)


func _exit_tree() -> void:
	LevelDirector.unregister_menu(self)


## LevelDirector 从梦境退回菜单时调用
func on_menu_shown() -> void:
	_locked = false
	_apply_tone()
	if _settings != null:
		_settings.close_now()
	if _slots != null:
		_slots.close_now()
	_build()
	AudioDirector.enter_menu(MenuState.stage())


# ---------------------------------------------------------------- 构建

func _build() -> void:
	# 三态背景先换好，再摆字 —— 两个入口（首次进场 / 从梦境回来）都走这里
	_apply_background()
	_apply_title()

	for item in _items:
		if is_instance_valid(item):
			# 必须当场脱离，不能只 queue_free：容器要等到帧末才真正删掉旧条目，
			# 这一帧里新旧十条并排，VBox 的最小高度直接翻倍，menu_box 的 size
			# 会被钳在 968 上再也缩不回来（菜单返回后量出来的就是这个数）。
			menu_box.remove_child(item)
			item.queue_free()
	_items.clear()

	var stage := MenuState.stage()
	# 二 / 三态整页换浅底封面，五条选项跟着标题一起压成墨黑；
	# 一态用默认橄榄灰。set_palette 内部会立刻套用平时色。
	var ink := stage != MenuState.FIRST
	var index := 0
	for entry in _data.entry_list():
		var text := entry.label
		if stage == MenuState.SECOND and not entry.label_second_run.is_empty():
			text = entry.label_second_run
		elif stage == MenuState.THIRD and not entry.label_third_run.is_empty():
			text = entry.label_third_run
		var item := ITEM_SCENE.instantiate() as MenuItem
		menu_box.add_child(item)
		item.setup(Loc.t(text))
		if ink:
			item.set_palette(ITEM_COLOR_INK_IDLE, ITEM_COLOR_INK_HOVER)
		# 三态（两段梦都走完）没有「上一次的梦」可续：finish_run(2) 把
		# next_run 拨回了 1，点「继续游戏」会落到一周目尾部；那一关打完
		# finish_run(1) 又把 next_run 翻回 2，玩家会被直接推进二周目。
		# 手动读档回一周目是同一条回头路，一并封死。三态唯一的入梦入口
		# 是「再次回忆」——它在白幕里 reset_progression()，回一态从头起。
		if stage == MenuState.THIRD and (entry.action == &"continue" \
				or entry.action == &"load_game"):
			item.set_unavailable(true)
		item.activated.connect(_on_item_activated.bind(entry, item))
		item.appear(0.25 + 0.12 * float(index))
		_items.append(item)
		index += 1

	_layout()


## 三态背景：一 / 二 / 三。判定只在 MenuState 一处，这里只负责换图。
## 只有第一态用的是「草坡上的女主」，四件点缀也只属于那一张 ——
## 二态是病房封面、三态是病床边的病房，多出来的云和风筝压上去只会打架。
func _apply_background() -> void:
	var stage := MenuState.stage()
	var tex := _data.background_for(stage)
	if tex != null:
		bg.texture = tex
	if decor != null:
		decor.visible = stage == MenuState.FIRST


## 标题：一张手写大字，跟着语言换字与字号（两张参考图各是一种语言）
func _apply_title() -> void:
	var code := Loc.language()
	var look: Dictionary = TITLE_LOOK.get(code, TITLE_LOOK["en"])
	title_label.text = _data.title_cn if code == "zh" else _data.title_en
	title_label.add_theme_font_override("font", Fonts.menu_title())
	title_label.add_theme_font_size_override("font_size", int(look["size"]))
	title_label.position = Vector2(310.0, 0.0) + (look["offset"] as Vector2)
	title_label.add_theme_color_override("font_color",
			TITLE_COLOR_INK if MenuState.stage() != MenuState.FIRST
			else TITLE_COLOR_LIGHT)


## 只有**二周目那一页**整页去色：待入二周目（R1.0）与两段梦都走完（4.8）。
## 不换图、不换字体 —— 只把全局去饱和打开，整页一起变。
##
## 判据必须是 MenuState.stage()，不能是「通关过任意一周目」：
## 一周目通关之后玩家仍可能回到一周目那一页（next_run 被拨回 1，比如
## tools/restore_run1.py 造出的玩家档），那时整个界面是「开始回忆」，
## 页面上唯一的颜色就是风筝和西瓜 —— 一起被抽掉会让人以为进错了屏幕。
func _apply_tone() -> void:
	LevelDirector.set_menu_filter(0.0 if MenuState.stage() == MenuState.FIRST else 1.0)


func _on_language_changed(_code: String) -> void:
	_build()
	if _slots != null and _slots.is_open():
		_slots.set_message("")
	if _settings != null and _settings.is_open():
		_settings.refresh_text()


## 五条选项是固定版面（美术稿钉死的行距），所以这里只兜一次宽度与起点，
## 不让容器按内容自己缩 —— 换语言换字号都不会让整组字跳位置。
func _layout() -> void:
	var n := _items.size()
	var total: float = float(n) * ITEM_HEIGHT + maxf(0.0, float(n - 1)) * ITEM_SPACING
	menu_box.position = Vector2(ITEMS_LEFT, ITEMS_TOP)
	menu_box.size = Vector2(ITEM_WIDTH, maxf(total, ITEM_HEIGHT))


# ---------------------------------------------------------------- 点击

func _on_item_activated(entry: MenuEntry, item: MenuItem) -> void:
	# 转场期间（尤其是「从梦里回菜单」那 1.2 秒淡入）菜单已经画出来了，
	# 但 LevelDirector 还在忙：这时候点「开始回忆」，start_game 会直接拒绝。
	# 所以点击一律先放掉，绝不上锁 —— 否则一次点空就把整张菜单焊死。
	if _locked or LevelDirector.is_busy():
		item.release()
		return
	# 三态不许再入梦：这两条在上面已经置灰，这里再挡一层 —— 探针、读档补起
	# 或任何直接派发 activated 的入口都绕不过去。
	if MenuState.stage() == MenuState.THIRD and (entry.action == &"continue" \
			or entry.action == &"load_game"):
		item.release()
		return

	AudioDirector.play_menu_tap()

	match entry.action:
		&"new_game":
			# 三态的「再次回忆」不是入梦：先在白里把进度拨回「从未玩过」，
			# 让玩家从一周目那一页重新走起（体验与首次游玩一致）。
			if MenuState.stage() == MenuState.THIRD:
				_begin_accompany()
			else:
				_enter_dream(true)
		&"continue":
			_enter_dream(false)
		&"load_game":
			_open_load()
			item.release()
		&"settings":
			_open_settings()
			item.release()
		&"quit":
			_locked = true
			await get_tree().create_timer(0.35).timeout
			get_tree().quit()
		_:
			item.release()


## 两条入口的区别只有一句：开始回忆把这一周目的进度清空，继续游戏接着上次往下走。
## 这次进哪一段梦由存档里的 next_run 决定（1 → 2 → 1 → 2 ……），见 GameGlobal.planned_run()。
func _enter_dream(fresh: bool) -> void:
	# 最后一道闸：三态永远没有梦可续，哪怕有人绕过菜单直接调到这里。
	if MenuState.stage() == MenuState.THIRD:
		return
	_locked = true
	for it in _items:
		it.set_enabled(false)
	if fresh:
		GameGlobal.begin_new_dream()
	var started: bool = await LevelDirector.start_game(&"", GameGlobal.planned_run())
	# 没开演（转场撞车 / 关卡数据坏了）：把菜单原样还回去，别让玩家对着死菜单
	if not started:
		_locked = false
		for it in _items:
			if is_instance_valid(it):
				it.set_enabled(true)
				it.release()


## 三态「再次回忆」：整页先糊掉、再泛白；白透到顶的那一会儿在白里
## 把自动进度拨回「从未玩过」（GameGlobal.reset_progression），并按一态
## 把背景、字色、去色滤镜与菜单音乐全部换掉 —— 白退下去时露出来的就是
## 一周目那一页，此后点「开始回忆」入梦，体验与首次游玩完全一致。
## 白幕收干净才解锁，中途不留半程的糊或白（无状态残留）。
func _begin_accompany() -> void:
	_locked = true
	for it in _items:
		it.set_enabled(false)
	await whiteout.cover()
	# 全白里换状态：换图、换字、换滤镜、换音乐都发生在白底下，看不到中间帧
	GameGlobal.reset_progression()
	_apply_tone()
	AudioDirector.enter_menu(MenuState.FIRST)
	_build()
	await whiteout.reveal()
	_locked = false


func _on_overlay_closed() -> void:
	_locked = false
	for it in _items:
		it.release()


# ---------------------------------------------------------------- 读档 / 设置

func _open_settings() -> void:
	_locked = true
	_settings.open()


func _open_load() -> void:
	_locked = true
	_slots.open("load")
	if not GameGlobal.has_any_slot():
		_slots.set_message("ui.slots.none")


## 主菜单只负责「读」；存 / 读两个模式共用同一个面板，动作由这里接住
func _on_slot_action(index: int, mode: String) -> void:
	if mode != "load":
		return
	# 三态不允许读档回梦：读一周目旧档同样会落回一周目尾部、再被推进二周目。
	if MenuState.stage() == MenuState.THIRD:
		_slots.set_message("ui.slots.load_failed")
		return
	var snap := GameGlobal.read_slot(index)
	if snap.is_empty():
		_slots.set_message("ui.slots.load_failed")
		return
	_slots.close_now()
	var ok: bool = await LevelDirector.restore_snapshot(snap)
	if not ok:
		_locked = false
		_slots.open("load")
		_slots.set_message("ui.slots.load_failed")
