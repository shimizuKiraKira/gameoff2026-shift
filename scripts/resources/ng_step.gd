class_name NgStep
extends Resource
## 二周目一件物件交互里的「一步」。
##
## 策划书把交互写成了动词序列（单击 → 拖动 → 单击 → 绕圈 → …），
## 这里就把那串动词直接做成数据：预制体只管把 kind 演出来，不管它属于谁。
##
## 一周目的 InteractData 不写 steps，所以这个资源对旧关卡完全不存在。

@export_enum("click", "drag_snap", "wind", "wipe", "hold") var kind: String = "click"

## 这一步作用在哪个节点上（相对交互节点的 NodePath）。
##   click      —— 点这里才算
##   drag_snap  —— 拖到这个位置（吸附圆心）
##   wipe       —— 从这里开始擦
##   hold       —— 按在这里不动
##   wind       —— 留空（绕的是交互自己手里的发条）
@export var target_path: NodePath

## 这一步要**抓起来拖动**的那件东西（相对交互节点的 NodePath）。
## 留空 = 拖交互本体（body_path）。
##
## 抢救关里一条步骤链上有两件不同的东西要被拖（抢救车、注射器），
## 本体只有一个，所以拖动件必须能逐步指定。
@export var grab_path: NodePath

## click 点几下 / wind 绕几圈 / wipe 擦几次
@export var count: int = 1

## hold 要按住几秒
@export var hold_seconds: float = 0.0

## 吸附半径（px）。策划书要求吸附区 ≥ 96×96，所以默认 60 已经比它宽。
@export var radius_px: float = 60.0

## **画出来**的那圈虚线框半径（px）。留 0 = 和 radius_px 一样。
##
## 判定区和提示区不是一回事：策划书 1.4 要求吸附区至少 96×96（「糖果、注射器
## 这类小块不必精准放入」），但画在糖罐上的那圈如果也按 96 画，就会顶到画格边框。
## 于是判定继续宽、画出来的圈收进物件里。只有「画小一点更好看」的步骤才需要它。
@export var draw_radius_px: float = 0.0

## 这一步画出来的「往哪儿拖」箭头用哪种样子。
##
## 关掉（默认）= 虚线箭头，和虚线框配套，是全关通用的拖动语汇。
## 打开        = 一支实心弯箭头：从本体拱起来再落到落点圈外沿，尖指圈心。
## 二周目第一关的八音盒用它（策划书 R1.2 的示意图就是一支绕过来的粗箭头）。
@export var solid_arrow: bool = false

## 极简引导（目前只有二周目第一关的血氧夹用）：这一步在世界层**什么都不画**。
##
## 血氧夹那一幕画稿里已经有一整只手，再套半径 92 的呼吸环 + 目标虚线圈
## + 点击收拢圈，玩家分不清该夹哪儿。引导改由 `Overlay/OxiGuide`
## （CanvasLayer 12，压在去色滤镜 layer 10 之上）画：只有手指上一个
## 红色虚线圈和一支短实线箭头。世界层画红色会被 `desat = 1.0` 抽成灰的。
@export var clean_guide: bool = false

## 「只留一支实线箭头」（目前只有二周目第一关的毛巾用）。
##
## 与 clean_guide 的区别：clean_guide 还留一个套住食指的小红圈；这个开关
## **连圈也不留** —— 毛巾旁边两个大圆圈（本体呼吸环 + 闲置招手环）加上
## 目标虚线圈挤在一起，玩家读不出该点哪儿。开着的时候整件交互只剩一支
## 连续实线 + 原样箭头尖的箭头：click 指本体、drag_snap 指落点、wipe 指方向。
## 其余交互件一律不开，保留「虚线圈 + 虚线箭头」那套通用语汇。
@export var arrow_only: bool = false

## wipe 的一次行程：沿 dir 走够 span_px 才算一次。
## drag_snap 也用它 —— 但只在真的填了 dir + span 时才变成「往上拉一段」，
## 默认 0 表示「拖到 target_path 那个点」。这两个默认值必须是 0，
## 否则每一件拖动都会被误判成滑动。
@export var dir: Vector2 = Vector2.ZERO
@export var span_px: float = 0.0

## 这一步成功时的音效（留空不响）
@export var sfx: StringName = &""

## 这一步进行时要把哪件景**高亮**出来（相对交互节点的 NodePath）。
## 例如「把毛巾放进水盆」时高亮水盆、「擦前臂」时高亮手臂 ——
## 不写文字提示，就靠被用到的那件东西自己亮一下告诉玩家"是它"。
@export var highlight_path: NodePath

## 同一步里**第二件**要一起亮出来的景（相对交互节点的 NodePath）。
##
## 只有第三轮抢救开头的「画面一开始只剩床铃与抢救车两个热点」用它：
## 那一刻画面上一共只有两件东西可以碰，两件都得亮着，玩家才读得出
## 「现在只剩这两个」。其余步骤留空 = 只亮 highlight_path。
@export var highlight_path2: NodePath

## 做完这一步时夹口要张开还是合拢（只有血氧夹用；留 none 就不动）
@export_enum("none", "open", "close") var jaw: String = "none"

## 做完这一步时要不要掀开铰链（只有八音盒的盒盖用；留 none 就不动）。
## 以前这里是「做到第二步就掀盖」写死在预制体里 —— 步骤一换顺序，
## 盒子还没开盖就先掀了盖。做成数据之后，谁点开盒盖谁负责说这一声。
@export_enum("none", "open") var hinge: String = "none"

## 按住期间本体要慢慢挪过去的那一段（被子：按住时继续盖到胸口）。
## 留零 = 按住不动。挪动量随按住进度 smoothstep，松手弹回起手点。
@export var hold_move: Vector2 = Vector2.ZERO

## 做完这一步时要不要给关卡发一声「这里对了」（BaseInteract.interact_answered）。
##
## 默认不发：第一关的演出都挂在「这一件做完了」上，等台词念完正合适。
## 第二关的托手不同 —— 点下去的那一刻手就要抬起来，不能等心声念完。
@export var announce: bool = false

## 限时抢救：这一步**最迟在本轮第几秒**完成。留 0 = 没有单独时限，只受轮次总时长约束。
##
## 过了这一秒还没做完，别人就接手把它做掉（BaseInteract 里没有任何「失败」）。
## 策划书 4.5 逐条给了这几秒（3 / 9 / 16 / 20……），所以它是数据，不是代码里算出来的。
@export var deadline: float = 0.0


## 这一步必须显式给 target_path 吗？
## click / wind / hold 默认作用在本体上；drag_snap 只要是「向上滑一段」也不需要落点；
## 只有「拖到某个点」和「从某处开始擦」必须要一个外部节点。
func needs_target() -> bool:
	if kind == "wind" or kind == "click" or kind == "hold":
		return false
	if kind == "drag_snap" and span_px > 0.0 and dir.length() > 0.01:
		return false
	return true


func has_target() -> bool:
	return not String(target_path).is_empty()
