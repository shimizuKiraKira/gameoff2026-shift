extends RefCounted
## 二周目一、二关的「箭头 / 虚线圆圈」提示素材绘制（静态助手）。
##
## 用 `const NgGuideArt := preload("res://scripts/levels_ng/ng_guide_art.gd")`
## 引用（不走 class_name，免得新脚本依赖全局类缓存刷新）。
##
## 引导图形不再用代码画，全部换成三张美术素材（唯一的箭头 / 圈图像来源）：
##   arrow_down.png  —— 向下的实心箭头（竖构图那张）
##   arrow_left.png  —— 向左的实心箭头（横构图那张）
##   ring_dash.png   —— 白色虚线圆圈（白纸上要用墨色/红色调制才看得见）
##
## 允许的变换只有**等比缩放 + 旋转**（圆圈不转），箭尖 / 圆心对准指定位置。
## 尺寸、指向全部按素材 alpha 包围盒量出来的常量反推，改素材要一起改这里。

const ARROW_DOWN := preload("res://assets/art/ng_guide/arrow_down.png")
const ARROW_LEFT := preload("res://assets/art/ng_guide/arrow_left.png")
const RING := preload("res://assets/art/ng_guide/ring_dash.png")

## 每张箭头素材在图内的「箭尖 / 箭尾」像素位置（量自 alpha 包围盒）：
##   向下那张：尖 (83.5,169)、尾 (83,18)，固有指向 ≈ 正下
##   向左那张：尖 (5,91.5)、尾 (156,110)，固有指向 ≈ 正左（略仰 7°）
const ARROW_METRICS := [
	{"tex": ARROW_DOWN, "tip": Vector2(83.5, 169.0), "tail": Vector2(83.0, 18.0)},
	{"tex": ARROW_LEFT, "tip": Vector2(5.0, 91.5), "tail": Vector2(156.0, 110.0)},
]

## 圈素材的圆心与虚线圆外径（图内像素）。素材是纯白虚线，白纸上不可见，
## 调用方必须给调制色（墨 / 红），并按老习惯先垫一层白晕再压色圈。
const RING_CENTER := Vector2(80.0, 88.0)
const RING_OUTER_PX := 119.0

## 箭头画到屏幕上的长度上下限：太短箭头糊成一团，太长会糊满整格画稿
const ARROW_MIN_LEN := 48.0
const ARROW_MAX_LEN := 300.0


## 画一支箭头：尖落在 `tip`、指向 `dir`（单位向量即可）、箭尾到尖 `target_len`。
##
## 两张素材按指向挑：偏纵向用「向下」那张，偏横向用「向左」那张，
## 旋转补齐差角 —— 两张图本身的构图（横 / 竖）最接近目标方向，笔画不会斜着拉变形。
## `tint` 是可选的调制色（默认白 = 原行为）；素材画在白纸弹窗上时传墨色才看得见。
static func arrow(ci: CanvasItem, tip: Vector2, dir: Vector2,
		target_len: float, alpha: float, tint: Color = Color(1, 1, 1, 1)) -> void:
	if ci == null or not ci.is_inside_tree():
		return
	var d := dir.normalized()
	if d == Vector2.ZERO:
		return
	var idx := 0 if absf(d.y) >= absf(d.x) else 1
	var m: Dictionary = ARROW_METRICS[idx]
	var tip_px: Vector2 = m["tip"]
	var tail_px: Vector2 = m["tail"]
	var tex_len: float = maxf((tip_px - tail_px).length(), 1.0)
	var s: float = clampf(target_len, ARROW_MIN_LEN, ARROW_MAX_LEN) / tex_len
	var rot: float = d.angle() - (tip_px - tail_px).angle()
	var origin := tip - (tip_px * s).rotated(rot)
	ci.draw_set_transform(origin, rot, Vector2(s, s))
	ci.draw_texture(m["tex"], Vector2.ZERO,
			Color(tint.r, tint.g, tint.b, clampf(alpha, 0.0, 1.0)))
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## 画一圈虚线圆：圆心 `c`、外径半径 `r`、调制色 `tint`（素材本身纯白）。
##
## 沿用代码画圈时代的两笔画法：先垫一层白晕（alpha×0.45），再压一层
## 墨 / 红圈 —— 深色带子（床头黑带）上靠白晕分边，白纸上靠墨圈读形。
static func ring(ci: CanvasItem, c: Vector2, r: float, alpha: float,
		tint: Color) -> void:
	if ci == null or not ci.is_inside_tree():
		return
	if r < 6.0:
		return
	var s: float = (r * 2.0) / RING_OUTER_PX
	_ring_pass(ci, c, s, Color(1.0, 1.0, 1.0, clampf(alpha * 0.45, 0.0, 1.0)))
	_ring_pass(ci, c, s, Color(tint.r, tint.g, tint.b, clampf(alpha, 0.0, 1.0)))


static func _ring_pass(ci: CanvasItem, c: Vector2, s: float, col: Color) -> void:
	var origin := c - RING_CENTER * s
	ci.draw_set_transform(origin, 0.0, Vector2(s, s))
	ci.draw_texture(RING, Vector2.ZERO, col)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
