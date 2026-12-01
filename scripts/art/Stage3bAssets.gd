class_name Stage3bAssets
extends RefCounted
## 第三大关「睡吧」双格版式的素材注册表。
##
## 这一套图放在 assets/art/stage3b/，命名统一 s3b_ 开头。
## 2026-11-07 起换成美术正式稿：来源 `assets/art/office_stage3/`（7 组、24 张），
## 由 `tools/import_stage3_art.py` 落盘（改名 + 两张气泡按内容裁切）。
## 除了气泡裁切之外不做任何缩放 —— 摆位全在场景与 sleep_beat.gd 的常量里。
##
## 与旧的 stage3/ 那套（s3_*）并存，但这一关不再引用它：
## 旧卧室关 level_memory_08_sleep.tscn 仍按原样读 stage3/，可以随时回退。

const DIR := "res://assets/art/stage3b/"

# ---------------------------------------------------------------- 3.1 开场黑场
const BLACK := &"s3b_black"               ## 整屏黑纸（1280×720，纯黑）
const LAMP_BOARD := &"s3b_lamp_board"     ## 天花板灯那块暗色板（410×370）
const LAMP_GLOW := &"s3b_lamp_glow"       ## 板上的白灯晕（387×348，边缘渐隐）

# ---------------------------------------------------------------- 版式：两张相框
## 3.2–3.4：左格 + 右格（右格不再自带横向隔条，柜顶那条边改由 TABLE_LINE 单独画）
const FRAME_SPLIT := &"s3b_frame_split"
## 3.2–3.4 右格里那条「柜面 / 桌沿」横线：680×152 的手绘墨线，笔画本身 585×24
## （笔画在画布内 x 68..652 / y 47..77）。它和相框同一套墨色，粗细等于相框上下边。
const TABLE_LINE := &"s3b_table_line"
## 3.5 起：左格 + 右格整格（抽屉沉到格底，上半留给大对话框）
const FRAME_TALL := &"s3b_frame_tall"

# ---------------------------------------------------------------- 左格
const LEFT_GIRL := &"s3b_left_girl"       ## 3.2 / 3.3：躺在床上的糖糖（617×720）
## 3.5 吃药之后：同一张床、同一个姿势，镜头更近、被子拉到胸口（668×720，
## 右侧 20px 是透明留白）。和 LEFT_GIRL 叠在同一格里交叉淡入淡出，不硬切。
const LEFT_GIRL_AFTER := &"s3b_left_girl_after"
const LEFT_BEAR := &"s3b_left_bear"       ## 3.7：抱着泰迪熊（647×720）
## 3.7 下拉关灯之后：与 LEFT_BEAR 同一画布（647×720）、同一 alpha、同一坐标，
## 只把屋子里的灯光拿掉。由 tools/gen_stage3b_lamp_off.py 对齐生成。
const LEFT_BEAR_OFF := &"s3b_left_bear_off"
const LEFT_PALM := &"s3b_left_palm"       ## 3.4：摊开的掌心大特写（636×720）

# ---------------------------------------------------------------- 右格
const RIGHT_HAND := &"s3b_right_hand"     ## 3.2：妈妈伸进来的手（345×347）
const RIGHT_DRAWERS := &"s3b_right_drawers"  ## 床头柜柜体（587×490）
const RIGHT_SHELF := &"s3b_right_shelf"   ## 柜面（520×138，3.3 起浮出）
const RIGHT_NIGHT := &"s3b_right_night"   ## 3.7：暖色夜景整幅，灯与八音盒都在画里（644×720）
## 3.7 关灯之后：与 RIGHT_NIGHT 逐列对齐（644×720 / 全不透明 / 同原点），
## 只有 RGB 里的台灯光亮被移除。拉绳的关灯版也由同一张裁出。
const RIGHT_NIGHT_OFF := &"s3b_right_night_off"
const DIM_BLOCK := &"s3b_dim_block"       ## 3.3：把右格下半压暗的深棕块（656×350）

# ---------------------------------------------------------------- 道具
const TOWEL := &"s3b_towel"               ## 3.2：妈妈手里那卷毛巾（可拖，551×328）
const TOWEL_FACE := &"s3b_towel_face"     ## 3.2 落点：铺在额头上的那块布（270×174）
const PILL := &"s3b_pill"                 ## 3.4：拧开瓶盖后冒出来的那粒药（素材包未提供，沿用）
const BOTTLE := &"s3b_bottle"             ## 3.3：药瓶（114×213）
const CAP := &"s3b_cap"                   ## 3.3：瓶盖（114×213，与瓶身同画布，原点对齐即扣在瓶口）
const CANDY := &"s3b_candy"               ## 3.3：糖（198×90）
const LAMP := &"s3b_lamp"                 ## 3.6：台灯（329×320）
const PULL_SWITCH := &"s3b_pull_switch"   ## 3.7：台灯拉绳（44×94，夜景里那根绳的逐像素副本，仅绳体不透明）
## 3.7 关灯之后：同一裁片、同一绳体蒙版，只换成 s3b_right_night_off 里的 RGB。
const PULL_SWITCH_OFF := &"s3b_pull_switch_off"
## 3.7 拉绳的提示箭头（122×202，橙色实心、朝下，四周透明边各 2px）。
## 美术给的是一张 397×447 的画布（128,81)–(246,279) 是实形，这里已按 alpha 裁到实形。
## 原来屏幕底部那句「（向下拉动台灯开关）」撤掉，改用这一只 ——
## 摆位与浮动见 sleep_beat.gd 的 PULL_ARROW_*。
const PULL_ARROW := &"s3b_pull_arrow"
## 3.6 发条的提示箭头（122×202，与 s3b_pull_arrow **同形**，只是橙色换成了黄色
## #F2C93F —— 逐像素按通道比例重上色，边羽化原样保留）。底部那句
## 「（点发条上弦）」撤掉，改用这一只 —— 摆位见 sleep_beat.gd 的 WIND_ARROW_*。
const WIND_ARROW := &"s3b_wind_arrow"

# ---------------------------------------------------------------- 气泡
## 3.1 原本有自己那只深棕边的小气泡；按需求统一成 3.8 那只白气泡（BUBBLE_38），
## 这只留在这里备查（图还在 assets/art/stage3b/，随时可以换回去）。
const BUBBLE_31 := &"s3b_bubble_31"
const BUBBLE_33 := &"s3b_bubble_33"       ## 3.3 压暗区里的白实心（513×271）
const BUBBLE_34 := &"s3b_bubble_34"       ## 3.4 柜子上方的墨线框（513×196）
const BUBBLE_35 := &"s3b_bubble_35"       ## 3.5 右上的大对话框（583×342，原稿）
## 3.5 那个对话框的**扁版**（583×222）：同一张图的描边、四角和右上角的小尾巴都没动，
## 只把中间那段空白抽掉 —— 和九宫格拉扁一个道理，所以笔宽不会被压细。
## 3.5 用它：原来 583×342 摆在右格里几乎是半格高，压得柜面和下面那排字块没地方。
const BUBBLE_35_FLAT := &"s3b_bubble_35_flat"
## 624×250：3.1 点灯后右下角那句（904,547）与 3.8 画面下方那句（650,558）共用
const BUBBLE_38 := &"s3b_bubble_38"

# ---------------------------------------------------------------- 光
const WARM_GLOW := &"s3b_warm_glow"       ## 3.7：台灯那一圈暖光（加法混合，沿用）

static var _cache: Dictionary = {}


static func tex(id: StringName) -> Texture2D:
	var key := String(id)
	if key.is_empty():
		return null
	if _cache.has(key):
		return _cache[key]
	var path := DIR + key + ".png"
	var t: Texture2D = null
	if ResourceLoader.exists(path):
		t = load(path)
	else:
		push_warning("缺少第三关双格素材：" + path)
	_cache[key] = t
	return t
