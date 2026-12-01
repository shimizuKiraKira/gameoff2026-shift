class_name Stage2Assets
extends RefCounted
## 第二关（书桌做风筝 / 公园放风筝）的占位素材注册表。
##
## 第二关的占位图统一放在 assets/art/stage2/ 一个目录里，命名都以 s2_ 开头；
## 换正式美术时同名同画布尺寸覆盖即可 —— 场景、数据与逻辑都不需要改。
##
## 与 ArtAssets 分开是因为这一批素材只在第二关用：
## 等美术定稿，只要把真正要留的几张并进 ArtAssets 即可，不会影响第一关。

const DIR := "res://assets/art/stage2/"

# 背景
const BG_DESK := &"s2_bg_desk"
const BG_PARK := &"s2_bg_park"
## 2.4 / 2.5「低头掉眼泪 → 掌心里的糖」那一场的底色（米白纸面，实测就一块平涂）
const BG_CRY := &"bg_cry"

# 书桌：原料与成品
const BAMBOO := &"s2_bamboo"
const PAPER_SHEET := &"s2_paper_sheet"
const PAINT := &"s2_paint"
const SCISSORS := &"s2_scissors"
const GLUE := &"s2_glue"
const NOTEBOOK := &"s2_notebook"
const TEXTBOOK := &"s2_textbook"
## 草图里左上两本叠放的泛黄旧教材（tools/gen_desk_scene.py 生成）
const OLD_BOOK_A := &"s2_old_book_a"
const OLD_BOOK_B := &"s2_old_book_b"
const KITE_FRAME := &"s2_kite_frame"
const KITE_SKINNED := &"s2_kite_skinned"
const KITE_PAINTED := &"s2_kite_painted"
const KITE_TRIMMED := &"s2_kite_trimmed"
const KITE_GLUED := &"s2_kite_glued"
const KITE_FLYING := &"s2_kite_flying"

# 公园：手与道具
const HAND_TOP := &"s2_hand_top"
const HAND_BOTTOM := &"s2_hand_bottom"
const REEL := &"s2_reel"
## 转轴上方那支「按住转」的手绘小箭头（透明底黑墨；转起来之后就收掉）
const REEL_HINT_ARROW := &"s2_reel_hint_arrow"
const CANDY := &"s2_candy"
const MOON := &"s2_moon"
const SUN := &"s2_sun"
const BED := &"s2_bed"
const BANDAID := &"s2_bandaid"

# 2.4 / 2.5 走路那一段的成套美术（1280×720 整幅层，按画布原点摆，不缩放）
## 低头时压在上沿的头帘
const HAIR_FRINGE := &"s2_hair_fringe"
## 画面左右下角的一双手（两只画在同一张整幅层里）
const ARMS := &"s2_arms"
## 爸爸摊开的手掌（独立一件，位置/缩放由场景定）
const HAND := &"s2_hand"
## 哭腔那口气泡（手绘不规则框，白底黑线）
const CRY_BUBBLE := &"ui_cry_bubble"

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
		push_warning("缺少第二关占位素材：" + path)
	_cache[key] = t
	return t


static func size_of(id: StringName) -> Vector2:
	var t := tex(id)
	return t.get_size() if t != null else Vector2.ZERO
