class_name KiteComicStage
extends Node2D
## 「放风筝」漫画分镜关的景（只挂在 level_memory_07.tscn 上）。
##
## 它按用户给的五张草图 +「第二关修改案」排一条秒表，不认关卡键、不写一句面向玩家的话：
##   图 1  白屏退下就是天空（kc_sky）+ 云层 + 两只别人的风筝（交互2）
##         —— 四句台词走全局 DialogueGate，玩家左键补全 / 推进，不自动换句
##   图 2  左格底板（kc_panel，正式美术是一整幅草地背景，523×720 整幅贴满）从右侧
##         划进来，格子里是「举着风筝准备放」的拼合图：
##         风筝（交互4 的燕子风筝）+ 风筝线（交互3）+ 手 / 线轴（交互3）三件分开给，
##         由本脚本按坐标拼起来；手背上会闪一下滞留针（交互3），只闪一次
##   图 3  和右边那道白沟当成一整块，一路滑到左边缘就停；**停稳之后**才把天空换成
##         镜像过的半张天（half_sky / flip_h），云落到右半 —— 原图方向是反的。
##         换天必须等底板盖住左边：半张天的左半是空的，先淡会有一块白扫过天空。
##   图 4  选「蓝的」→ 一朵云横穿屏幕，云心扫过左格时左格从「举着风筝」溶成
##         正式放线：线轴 + 手 + 线（交互4 三件按示意图组装），线一直牵到右格天上的风筝
##   图 5  转到判定点 → 先出「啊！」气泡 → 约 2s → 线断、风筝往上飘远
##
## 台词画在 ComicBubble：开场四句由门控推进（名牌方框、点击换句），
## 选词 / 断线那些单句仍按 hold 自动淡出，数据来自 LevelData.comic_lines /
## InteractOption.lines / InteractData.completion_lines。选词起气泡挪到画面上方并
## 提到 CanvasLayer 9，既不压词卡与「天空是___的」，也不会被中间分格白沟盖住。
## 别人的两只风筝自带牵引线（正式美术里画进图里了），但只画到贴图画布边缘 ——
## 风筝吊在画面中段，线头就悬在半空。所以 SkyStrings 那一层只负责把这两根线
## 顺着原走向补到画面底边（见 _sky_string），线本身仍是美术那根，不是重画。
## 放线的主线改用美术给的 kc_fly_string，按「手 → 风筝尾」
## 每帧摆位（两端拉伸）。断了之后换成美术给的两张断线素材（BreakLow / BreakUp，
## 各是一张独立贴图，不合成）：同一帧两张都用「整根线」的变换摆好，接缝就是素材里
## 自带的小豁口；之后下半截钉在出线口、上半截跟着风筝飘走，豁口自己越拉越大。
##
## 【滑入时的左边界】底板从右边滑进来那一段，小框左边也有一道跟右边隔板同款
## （kc_split）的竖笔，跟着底板走 —— 格子进画的时候是左右两道蓝线封边的。
## 底板贴住左边缘之后它按 left_edge_out_seconds 淡掉：那个位置正好压在全局画框的
## 左框条上，留着就成了两道边。
##
## 【左右两段线】以前左格用一张细淡的 kc_string_hold、右格用粗黑的 kc_fly_string，
## 两段还在白沟两侧各留一个断口、走的方向也不一样，看着像两根不相干的线。
## 现在左半截由 HoldString/Ink+Core 现画：笔性（近黑外描边 + 白芯）、宽度、颜色
## 全部按右半截那张贴图此刻的缩放反推，末端切线也顺着右半截的起始走向转平；
## 两段的端点都落在白沟蓝色笔心 (515, 252)（笔身覆盖 x 501..545），
## 连两端的圆头都藏进笔身里 —— 露出来的两截就是同一根线穿过分格，
## 而不是两根线在沟边各断一头、各露一个封口。
## 图层：FlyString 已从 SplitLayer(CanvasLayer 6) 挪到世界层，压在白格之上、
## 过场云 CloudSweep(z=4) 之下；分格竖笔仍留在 CanvasLayer 6 顶住全局画框横线。
##
## 【转轮与线的图层】按示意图，红色轮盘必须画在黑色杆子（FlyHand）**之上**：
## 旧场景把杆子排在轮盘后面画，黑杆整条横压在红轮前面，图层正好颠倒。
## 现在 FlyHand z=0 先画、FlyReel z=1 后画，黑杆只剩从轮盘右缘露出的一小截；
## 风筝线 FlyString 提到 z=3，压在这两件之上（线不会被轮子 / 杆子错误遮住），
## 仍在过场云 z=4 之下。出线口由 reel_exit_deg 钉在红轮右下角底部，
## 线从那儿一路往右上牵到风筝尾，不再从轮盘上方 / 顶部起笔。
##
## 【天气彩蛋】图 3 三选项里的「有雾的 / 暗的」是两个 hold_preview 分支：选一眼、
## 2.8s 后自动退回。以前它们只出一句台词，天一点不动。现在各挂一套天气差分
## （整组挂在 Weather，世界层 z=-3：压在天 / 布景云之上，纸白格与词卡之下）：
##   雾 → kc_sky_fog 淡入，两朵乌云从画面两侧往中间靠；右边那朵是厂商半幅裁切的
##        （右沿是直边），所以只做「从右往左移入」，终点由贴图宽度算，裁口恰好贴在
##        画面右沿外 —— 它绝不会被推进画面里露出那道直切口。
##   暗 → kc_sky_night 淡入，kc_night_stars 星点晚半拍浮出来，只有整体明暗呼吸。
## 四条进度（雾 / 夜 / 星 / 乌云）各写各的节点，两条天气可以分别触发、互不干扰。
## 分格平移、风筝上升、断线各只有一条进度在写同一个属性 —— 不建补间、不排队。

signal panel_arrived

enum Phase { LINES, SLIDE, CHOOSE, FLY, CRY, BROKEN, DONE }

## 选词那一拍的两个「只看一眼」分支（InteractionOption.hold_preview）各挂一套天气：
##   雾 → kc_sky_fog 整幅淡入 + 两朵乌云从画面两侧往中间靠
##   暗 → kc_sky_night 整幅淡入 + 一层 kc_night_stars 星点浮出来
## 两套各走各的 alpha 进度、各写各的节点，谁都读不到对方的数值 —— 站在雾里选暗，
## 也只是雾淡下去、夜淡上来，不会互相把对方的图点亮。
enum Weather { NONE, FOG, DARK }

## kc_split.png 里那条蓝笔的横向中心（透明画布 123 宽，笔在 33..77）
const SPLIT_HALF_W := 55.0
## 那支笔的实心笔心在贴图局部坐标里的 x（笔身实际画在 40..66）。
## 左竖笔要跟右边隔板一样「压在纸边上」，就得按笔心而不是画布边缘来对位。
const SPLIT_PEN_X := 53.0
## 左格的底板贴图 kc_panel.png 现在是一整幅画好的草地（画布 523 宽，画面填在 3..522）。
## 右隔板的笔心钉在 521、正好压住格子的右沿，关于格心 263 镜像过来就是 5 ——
## 左竖笔按 5 摆，压在格子边上的量和右边一模一样（各 14.5px 进图、12.5px 出图）。
const PAPER_LEFT := 5.0
## 设计画布宽（project.godot 里固定 1280×720、canvas_items 拉伸）——
## 右朵乌云要贴着画面右沿摆，得知道右沿在哪
const SCREEN_W: float = 1280.0
## kc_fly_string.png 画布内那根线的两个端点
const FLY_STRING_A := Vector2(0.0, 529.0)
const FLY_STRING_B := Vector2(454.0, 17.0)
## 那根线在贴图 100% 下的粗细（按 alpha 积分量出来的垂直厚度）：整根 10.6px、
## 中间的白芯 4.2px。左半截（HoldString）按同一个比例描 —— 它跟右半截贴图同一支笔，
## 不能一粗一细。断线那两截直接用美术素材，不再现画。
const STRING_INK_W := 10.6
const STRING_CORE_W := 4.2
## kc_fly_string 在起点 A=(0,529) 处的切线（贴图坐标，度，按 alpha 路径量出来的）。
## 左半截的末端方向 = 它 + _fit_line() 这一帧给贴图加的旋转角，两段才真正顺着接上。
const FLY_START_TANGENT_DEG := -50.2
## 左半截那支笔：跟 SkyStrings 补画牵引线同一套（正式美术线里量出的灰黑 + 米白芯），
## 不和 _string() 那两截断线的纯黑混用 —— 断线时左半截已经淡掉了。
const HOLD_INK := Color(0.14, 0.14, 0.145, 0.95)
const HOLD_CORE := Color(0.882, 0.898, 0.867, 0.97)
## 天上那两只风筝的牵引线：美术在贴图里只画到画布边缘就没了，风筝又吊在画面中段，
## 线头就悬在半空、跟画面底部接不上。这里按那根线的走向继续补到画面底边。
## 贴图 100% 下的粗细（在 kc_kite_a / kc_kite_b 上垂直量出来的）：整根 5.0px、白芯 2.4px。
const SKY_STRING_INK_W := 5.0
const SKY_STRING_CORE_W := 2.4

@export_group("Watch")
@export var wind_id: StringName = &"mem07_wind"
@export var reel_id: StringName = &"mem07_reel"

@export_group("Nodes")
@export var panel_path: NodePath = ^"../ComicPanel"
@export var sky_alt_path: NodePath = ^"../SkyAlt"
@export var divider_path: NodePath = ^"../SplitLayer/Divider"
## 小框左边那道竖笔：只在底板从右往左滑入的那一段里出现 —— 滑进来时小框是
## 「左右各一道蓝线」封边的；底板贴住左边缘之后它淡掉（那儿正好压在全局画框的
## 左框条上，留着就成了两道边）。
@export var divider_left_path: NodePath = ^"../SplitLayer/DividerLeft"
## 右半截线挂在世界层（z=3）：分格竖笔还得留在 CanvasLayer 6 顶住全局画框，
## 但这根线必须落到过场云之下，所以不能跟竖笔同一个 CanvasLayer。
@export var fly_string_path: NodePath = ^"../FlyString"
## 正式放线之后，同一根线还要在分格层里补一份（只压过蓝色竖笔那一道）：
## 图 3 两段线的接缝仍由竖笔盖住，图 4 起已经是一整根线，不能再被竖笔切出缺口。
@export var fly_string_bridge_path: NodePath = ^"../SplitLayer/FlyStringBridge"
## 左半截线：纸白格里一对 Line2D（Ink 黑边 / Core 白芯），节点顺序排在手之前，
## 手会盖住线的起点；整组由 _apply_hold_string() 一处管可见性与透明度。
@export var hold_string_path: NodePath = ^"../ComicPanel/HoldString"
@export var bubble_path: NodePath = ^"../BubbleLayer/Bubble"
@export var question_path: NodePath = ^"../Question"
@export var cards_host_path: NodePath = ^"../Interacts/CardsHost"
@export var wind_path: NodePath = ^"../Interacts/CardsHost/Wind"
@export var reel_path: NodePath = ^"../Interacts/Reel"
@export var kite_path: NodePath = ^"../KiteMain"
@export var small_kite_path: NodePath = ^"../KiteSmall"
@export var far_kite_path: NodePath = ^"../KiteFar"
@export var cloud_path: NodePath = ^"../CloudSweep"

@export_group("Panel")
## 图 2 起：底板 + 隔板是一整块，从屏幕右侧（1280）一路滑到左边缘（0）。
## 终点就是图 3 的相对位置，中途不再停顿，所以没有「两段」可言。
@export var panel_off_x: float = 1280.0
@export var panel_left_x: float = 0.0
## 隔板中心相对底板左边界的偏移 = 底板宽 523（白沟压在白格右边界上）
@export var split_center_offset: float = 523.0
@export var slide_seconds: float = 1.6
## 左边界竖笔：滑入时淡进来用 in 秒（底板起步停在画面右沿，那道线正好在屏幕外，
## 硬开会在右上角「啪」地闪一条），底板贴住左边缘、进 CHOOSE 之后淡出去用 out 秒。
@export var left_edge_in_seconds: float = 0.35
@export var left_edge_out_seconds: float = 0.6
## 右边那格换天（kc_sky → 镜像的半张天）用多少秒。
## 一定等底板贴到左边缘、把左边整片盖住之后才开始淡 —— 半张天的左半是空的（白），
## 底板没到位就淡，会有一块白从左边顺着天空扫过去，看着就是「背景自己先换了」。
@export var sky_swap_seconds: float = 0.85

@export_group("Hold Shot")
## 图 2 / 图 3 左格里「举着风筝」那套拼合图（三件分开给，坐标在这儿定）：
## 指尖（左半截线的起点）与手背（滞留针落点）都按 kc_hand_kite 的画布算。
@export var hold_string_from: Vector2 = Vector2(367.0, 421.0)
## 左半截的终点就落在白沟笔心；右半截也在这里起笔，两段端点重合，
## 接缝被那条蓝色竖笔盖住。不再留「沟两侧各一个断口」，也不靠角度差做错位感。
@export var hold_string_edge: Vector2 = Vector2(515.0, 252.0)
## 指尖出线时的走向（度，0 = 正右，负值朝上）：沿用原来那张细线的陡上扬，
## 到笔心附近再由贝塞尔逐渐转平，去接右半截那条平缓的起笔。
@export var hold_start_deg: float = -61.0
## 起 / 终点控制柄长度，按两端直线距离的比例取
@export var hold_pull_start: float = 0.42
@export var hold_pull_end: float = 0.32
## 沿法线加一点低频手绘抖动；两端乘 sin(πt) 收敛到 0，接缝处绝不错位。
@export var hold_wobble_px: float = 1.4

@export_group("Sky String")
## 右半截线的起点（面板局部坐标）。与 hold_string_edge 取同一点：两段在白沟笔心接上。
## 放线之后起点才换成轮盘本体的出线口（_reel_exit_local），过渡由 _art_swap 驱动。
@export var sky_string_from: Vector2 = Vector2(515.0, 252.0)

@export_group("Needle")
## 手背滞留针：图 3 停稳之后**只闪一次**（用户口径），到点开闪、needle_hold 秒走完
@export var needle_times: PackedFloat32Array = PackedFloat32Array([1.8])
@export var needle_hold: float = 0.22

@export_group("Sky Kites")
## 背景里那两只别人风筝随风摆动的幅度（用户给的「轻微一点」）
@export var kite_sway_px: Vector2 = Vector2(7.0, 4.0)
@export var kite_sway_deg: float = 2.2

@export_group("Sky Strings")
## 补画的那两截牵引线挂在 SkyStrings（z = -2）下：压在天空之上、风筝与纸白格之下，
## 所以格子滑进来会照样把线盖住，气泡也是半透明地透出它。
@export var sky_strings_path: NodePath = ^"../SkyStrings"
## 美术那根线从贴图的哪儿出画（贴图像素，左上角为原点）—— 两个都是画布边缘上的点
@export var small_string_exit: Vector2 = Vector2(42.5, 448.0)
@export var far_string_exit: Vector2 = Vector2(66.8, 652.0)
## 出画时的走向（贴图像素方向，用前会归一化）
@export var small_string_dir: Vector2 = Vector2(-0.840, 0.543)
@export var far_string_dir: Vector2 = Vector2(-0.701, 0.714)
## 补到画面底边（720）再多画这么一截，保证线是「出画」而不是「停在边上」
@export var sky_string_bottom: float = 780.0

@export_group("Cloud Wash")
## 选对之后那朵横穿屏幕的云：跟风同向（风筝往右上飘 → 风往右），所以它从左飘到右。
## 云心从 from 飘到 to 要 cloud_seconds；这段时间里左格把「举着风筝」溶成正式放线。
@export var cloud_seconds: float = 3.0
@export var cloud_from_x: float = -900.0
@export var cloud_to_x: float = 2100.0
## 云心从 x0 飘到 x1 的这段路上，左格换完图：起点是云刚压上左格，终点是云离开左格
@export var cloud_swap_x0: float = -40.0
@export var cloud_swap_x1: float = 640.0

@export_group("Weather")
## 天气差分整组（世界层 z = -3）：压在天空 / 布景云之上，纸白格（z=1）、
## 词卡（z=5）与画面内气泡之下 —— 雾和夜只改「天」，不改分镜里的东西。
@export var fog_sky_path: NodePath = ^"../Weather/FogSky"
@export var night_sky_path: NodePath = ^"../Weather/NightSky"
@export var night_stars_path: NodePath = ^"../Weather/NightStars"
@export var dark_cloud_left_path: NodePath = ^"../Weather/DarkCloudLeft"
@export var dark_cloud_right_path: NodePath = ^"../Weather/DarkCloudRight"
## 雾 / 夜两块差分天淡入、淡出各用多久。预览窗口只有 2.8s，所以进得快、退得也快。
@export var weather_in_seconds: float = 0.55
@export var weather_out_seconds: float = 0.75
## 星星比天再晚半拍：等天真的黑下来，星点才浮出来
@export var stars_in_seconds: float = 0.95
@export var stars_out_seconds: float = 0.5
## 整片星子的明暗呼吸幅度（0 = 焊死）。星点位是美术画的，这里只动整体亮度
@export_range(0.0, 0.5, 0.01) var stars_shimmer: float = 0.14
## 两朵乌云从两侧靠到中间用多久 —— 贴着 2.8s 的预览窗口，靠到位之后还留一拍看清
@export var fog_cloud_seconds: float = 2.2
## 左朵（完整那朵，kc_dark_cloud_left）从画面左侧外滑到这儿（中心点）
@export var dark_cloud_left_from: Vector2 = Vector2(-160.0, 210.0)
@export var dark_cloud_left_to: Vector2 = Vector2(620.0, 210.0)
## 右朵（kc_dark_cloud_right）的右沿是厂商裁出来的直边 —— 它只能从右往左移入，
## 终点由贴图宽度算出来，裁口正好压在画面右沿上：多一分露直边，少一分就进不来。
## 所以这里给的不是坐标，而是「贴画面右沿往内缩多少」和「起点再往右推多远」。
@export var dark_cloud_right_inset: float = 0.0
@export var dark_cloud_right_y: float = 250.0
@export var dark_cloud_right_travel: float = 520.0
## 靠拢路上上下轻浮的高度，别让两朵云像两张卡纸在平移
@export var dark_cloud_bob_px: float = 6.0

@export_group("Kite")
## 图 3 起风筝就已经在天上（左格里只有手和伸到画框边的那半截线），这是它的落脚点；
## 放满线之后飞到 kite_high。两处都在右格天空的上半部 —— 下面要被题干气泡占掉，
## 所以「升高」这一段的位移不大，靠尺寸变化把「又放出去一截」补回来。
@export var kite_hold: Vector2 = Vector2(990.0, 135.0)
@export var kite_high: Vector2 = Vector2(1090.0, 78.0)
@export var kite_size_hold: float = 0.46
@export var kite_size_top: float = 0.62
## 线头落在**轮子本体**上：取轮缘的这个方向（度，0 = 3 点钟，正值朝下）。
## 示意图里线是从红轮的**右下角底部**甩出去的，不是从上方 / 顶部出来；
## 旧值 -50° 把线头挂在轮盘右上沿，整根线看着像从轮子上面横着飘出去。
@export_range(-180.0, 180.0) var reel_exit_deg: float = 57.0
## 轮盘外描边在贴图上的半径比例（× 短边的一半）：线头要压在实际外缘上，
## 0.90 才落在那圈黑色描边（旧值 0.82 缩在红盘内侧，线头像从盘面上冒出来）。
@export_range(0.5, 1.0) var reel_rim_ratio: float = 0.90
## 兜底：场景里取不到轮盘贴图时才用这个手写坐标（正常走 _reel_exit_local()）
@export var string_from: Vector2 = Vector2(274.0, 695.0)
## 线接在风筝的哪儿（贴图像素，原点在贴图中心）：燕子尾巴的那个尖
@export var kite_tail: Vector2 = Vector2(66.0, 140.0)

@export_group("String")
## 主风筝线的「细化」倍率：只压垂直方向，沿线的长度与两个端点都不动。
## 1 = 贴图原粗；0.68 约细三分之一 —— 白芯 / 黑边 / 笔触都保留，不是重画一根线。
## FlyString、SplitLayer 里那份桥接、断线两截、以及左边 HoldString 都乘这个值。
@export_range(0.4, 1.0, 0.01) var line_thin: float = 0.68

@export_group("Break")
## 断线后风筝飘远用多久走完
@export var drift_seconds: float = 2.4
@export var wind_db: float = -19.0
## 断线后的两截：美术给的两张独立贴图（同一张 464×530 画布，中间自带豁口）。
## 断线那一帧两张都用同一个「整根线」的变换摆上去，所以画面几乎不跳；
## 之后下半截留在出线口、上半截每帧跟着风筝尾平移，豁口自然张开。
## 它们和 FlyStringBridge 一样挂在 SplitLayer（画在蓝色分格竖笔之上）：
## 下半截要跨过那道竖笔，留在世界层会被竖笔切成两段、凭空多一个断口。
## 不要去把两张图合成一张：分开摆，上位机（探针）也能分别验。
@export var break_low_path: NodePath = ^"../SplitLayer/BreakLow"
@export var break_up_path: NodePath = ^"../SplitLayer/BreakUp"

var _panel: Node2D = null
var _sky_alt: Sprite2D = null
var _hold: Array[CanvasItem] = []
var _fly: Array[CanvasItem] = []
var _hand_hold: Sprite2D = null
## 左半截线：一对 Line2D（黑边 + 白芯）收在同一个 Node2D 下，跟着纸白格平移
var _hold_string: Node2D = null
var _hold_ink: Line2D = null
var _hold_core: Line2D = null
var _needle: Sprite2D = null
var _fly_reel: Sprite2D = null
var _fly_string: Sprite2D = null
## 分格层里那一份线：只让线连续跨过蓝色竖笔，摆位每帧从世界层那根抄过来
var _fly_string_bridge: Sprite2D = null
## 0 = 「举着风筝」，1 = 「线轴 + 手 + 线」。选词结束后由那朵云把它从 0 推到 1。
var _art_swap: float = 0.0
var _divider: Sprite2D = null
## 小框左边那道竖笔（同 kc_split）：滑入时跟底板一起走，到位后淡掉
var _divider_left: Sprite2D = null
## 0 = 看不见，1 = 满不透明；只在 SLIDE 那一拍往 1 走，之后往 0 走
var _left_edge_a: float = 0.0
var _bubble: ComicBubble = null
var _question: CanvasItem = null
var _question_label: Label = null
var _cards_host: CanvasItem = null
var _wind_node: Node2D = null
var _reel_node: Node2D = null
var _kite: Sprite2D = null
var _small_kite: Sprite2D = null
var _far_kite: Sprite2D = null
## 两只背景风筝补画的那截牵引线（黑边一层 + 白芯一层，各一条 Line2D）
var _small_ink: Line2D = null
var _small_core: Line2D = null
var _far_ink: Line2D = null
var _far_core: Line2D = null
var _cloud: Node2D = null
## 云在场景里摆的那个高度；飘的时候只在这个高度上下晃，不改构图
var _cloud_base_y: float = 360.0

## 天气彩蛋的五个精灵：两块差分天、一层星点、两朵乌云
var _fog_sky: Sprite2D = null
var _night_sky: Sprite2D = null
var _night_stars: Sprite2D = null
var _dark_left: Sprite2D = null
var _dark_right: Sprite2D = null
## 现在演的是哪一套天气（雾 / 夜 / 都没有）
var _weather: int = Weather.NONE
## 雾、夜、星、乌云各一条 0..1 的进度；四条互不写同一个属性，
## 所以「站在雾里选暗」也只是各自往自己那头走，不会把对方点亮
var _fog_k: float = 0.0
var _night_k: float = 0.0
var _stars_k: float = 0.0
var _dark_cloud_k: float = 0.0
## 右朵乌云的终点（裁口贴画面右沿），按贴图宽度算一次就够
var _dark_right_to: Vector2 = Vector2.ZERO
var _small_home: Vector2 = Vector2.ZERO
var _far_home: Vector2 = Vector2.ZERO
## < 0 = 这朵云没在演
var _cloud_t: float = -1.0
## 图 3 停稳之后开始走的滞留针计时
var _needle_clock: float = -1.0

var _lines: Array[DialogueLine] = []
var _wind_data: InteractData = null
var _reel_data: InteractData = null
var _reel_lines: Array[DialogueLine] = []

var _phase: Phase = Phase.LINES
var _t: float = 0.0
var _clock: float = 0.0
var _question_k: float = 0.0
var _cards_a: float = 1.0
var _static_a: float = 1.0
var _sky_alt_a: float = 0.0
var _kite_k: float = 0.0
## 风筝在不在天上（0 = 图 1 还没有这只风筝，1 = 图 3 起一直在）
var _kite_a: float = 0.0
var _break_t: float = 0.0
## 断线后的两截：美术给的两张独立贴图，各占一个 Sprite2D（不合成一张）
var _break_low: Sprite2D = null
var _break_up: Sprite2D = null
## 断线那一刻「整根线」的变换（两张贴图共用；已按 line_thin 压扁）。
## 上半截之后只换这个变换的原点，基底不动 —— 断开的是一截线，不该跟着风筝扭 / 拉伸。
var _break_basis_x: Vector2 = Vector2.RIGHT
var _break_basis_y: Vector2 = Vector2.DOWN
var _break_origin: Vector2 = Vector2.ZERO
var _break_tail0: Vector2 = Vector2.ZERO
var _break_placed: bool = false
var _released: bool = false
var _snap_seen: bool = false


func _ready() -> void:
	_collect()
	_reset_look()
	Loc.language_changed.connect(_on_language_changed)
	LevelDirector.interact_answered.connect(_on_interact_answered)
	LevelDirector.interact_reverted.connect(_on_interact_reverted)
	if _reel_node != null and _reel_node.has_signal("snap_pending") \
			and not _reel_node.is_connected("snap_pending", _on_snap_pending):
		_reel_node.connect("snap_pending", _on_snap_pending)

	# 读档 / 中途重进：开场演出不重播，直接把分镜摆到该在的那一拍。
	# 存档停在「三选项还没做完」时，光看 is_interact_done 判断不出来，
	# 所以还要看 LevelDirector 手里的那份还没被消费掉的快照（此时子节点
	# _ready 先于根节点 register_level，它还在这儿）。
	var pending: Variant = LevelDirector.get("_restore_pending")
	var from_save: bool = pending is Dictionary and not (pending as Dictionary).is_empty()
	if from_save or GameGlobal.is_interact_done(wind_id, 1):
		_skip_intro()
	else:
		set_process(true)
		_run_intro_lines()


func _exit_tree() -> void:
	if Loc.language_changed.is_connected(_on_language_changed):
		Loc.language_changed.disconnect(_on_language_changed)
	if LevelDirector.interact_answered.is_connected(_on_interact_answered):
		LevelDirector.interact_answered.disconnect(_on_interact_answered)
	if LevelDirector.interact_reverted.is_connected(_on_interact_reverted):
		LevelDirector.interact_reverted.disconnect(_on_interact_reverted)
	# 别把天上的风带进亭子那一关
	AudioDirector.fade_wind(-60.0, 0.8)


func _collect() -> void:
	_panel = get_node_or_null(panel_path) as Node2D
	_sky_alt = get_node_or_null(sky_alt_path) as Sprite2D
	_divider = get_node_or_null(divider_path) as Sprite2D
	_divider_left = get_node_or_null(divider_left_path) as Sprite2D
	_fly_string = get_node_or_null(fly_string_path) as Sprite2D
	_fly_string_bridge = get_node_or_null(fly_string_bridge_path) as Sprite2D
	_break_low = get_node_or_null(break_low_path) as Sprite2D
	_break_up = get_node_or_null(break_up_path) as Sprite2D
	for s in [_break_low, _break_up]:
		if s != null:
			s.visible = false
	_bubble = get_node_or_null(bubble_path) as ComicBubble
	_question = get_node_or_null(question_path) as CanvasItem
	_question_label = get_node_or_null(^"../Question/Label") as Label
	_cards_host = get_node_or_null(cards_host_path) as CanvasItem
	_refresh_question()

	# 两套左格插画的节点各收一组：溶图时整组一起淡，不逐个去找。
	# HoldString 不进 _hold —— 它的可见性 / 透明度由 _apply_hold_string() 一条路径管
	# （还要叠 _kite_a），两边写同一个属性又会互相拉扯。
	_hold.clear()
	_fly.clear()
	for p in ["HandHold", "Needle"]:
		var n := get_node_or_null(NodePath("../ComicPanel/" + p)) as CanvasItem
		if n != null:
			_hold.append(n)
	for p in ["FlyReel", "FlyHand"]:
		var n := get_node_or_null(NodePath("../ComicPanel/" + p)) as CanvasItem
		if n != null:
			_fly.append(n)
	_hold_string = get_node_or_null(hold_string_path) as Node2D
	if _hold_string != null:
		_hold_ink = _hold_string.get_node_or_null("Ink") as Line2D
		_hold_core = _hold_string.get_node_or_null("Core") as Line2D
	_hand_hold = get_node_or_null(^"../ComicPanel/HandHold") as Sprite2D
	_needle = get_node_or_null(^"../ComicPanel/Needle") as Sprite2D
	_fly_reel = get_node_or_null(^"../ComicPanel/FlyReel") as Sprite2D

	_wind_node = get_node_or_null(wind_path) as Node2D
	_reel_node = get_node_or_null(reel_path) as Node2D
	if _reel_node != null:
		# 纸白格里那张「线轴 + 手」插画已经画好了轴；预制体自带的彩色轴贴图
		# 藏掉，避免两只轴叠在一起。转起来的是美术给的那只轴本身（见 _apply_reel_art）。
		var reel_sprite := _reel_node.get_node_or_null("Reel") as Sprite2D
		if reel_sprite != null:
			reel_sprite.visible = false
	_kite = get_node_or_null(kite_path) as Sprite2D
	_small_kite = get_node_or_null(small_kite_path) as Sprite2D
	_far_kite = get_node_or_null(far_kite_path) as Sprite2D
	if _small_kite != null:
		_small_home = _small_kite.position
	if _far_kite != null:
		_far_home = _far_kite.position
	_cloud = get_node_or_null(cloud_path) as Node2D
	if _cloud != null:
		_cloud.visible = false
		_cloud_base_y = _cloud.position.y
		_cloud.position.x = cloud_from_x

	_fog_sky = get_node_or_null(fog_sky_path) as Sprite2D
	_night_sky = get_node_or_null(night_sky_path) as Sprite2D
	_night_stars = get_node_or_null(night_stars_path) as Sprite2D
	_dark_left = get_node_or_null(dark_cloud_left_path) as Sprite2D
	_dark_right = get_node_or_null(dark_cloud_right_path) as Sprite2D

	var sky_strings := get_node_or_null(sky_strings_path)
	if sky_strings != null:
		_small_ink = sky_strings.get_node_or_null("SmallInk") as Line2D
		_small_core = sky_strings.get_node_or_null("SmallCore") as Line2D
		_far_ink = sky_strings.get_node_or_null("FarInk") as Line2D
		_far_core = sky_strings.get_node_or_null("FarCore") as Line2D
	for l in [_small_ink, _small_core, _far_ink, _far_core]:
		if l != null:
			l.visible = false

	# LevelData 由 LevelDirector 在 add_child 之前注入到根节点，这里鸭子类型取，
	# 不在场景里内嵌资源（避免和关卡表互相引用成环）。
	var entry := get_parent()
	if entry != null:
		var ld := entry.get("level_data") as LevelData
		if ld != null:
			_lines = ld.comic_list()
	if _wind_node != null:
		_wind_data = _wind_node.get("data") as InteractData
	if _reel_node != null:
		_reel_data = _reel_node.get("data") as InteractData
		if _reel_data != null:
			_reel_lines = _reel_data.line_list()


## 左半截线：每帧按右半截那张贴图此刻的缩放反推笔宽，再画一条「陡起 → 转平」的
## 三次贝塞尔。两端钉在指尖与白沟笔心；末端切线 = 右半截起笔的屏幕方向，
## 两截在笔心处方向连续，被竖笔盖住的接缝就看不出折角。
func _apply_hold_string() -> void:
	if _hold_string == null or _hold_ink == null or _hold_core == null:
		return
	# 图 1 还没放线时不出现；云把左格溶成线轴之后整段淡出（只剩右半截从轮盘起笔）
	var a: float = clampf((1.0 - _art_swap) * _kite_a, 0.0, 1.0)
	_hold_string.visible = a > 0.005
	_hold_string.modulate.a = a
	if not _hold_string.visible:
		return
	var ink_w: float = STRING_INK_W * _live_string_scale() * line_thin
	_hold_ink.width = ink_w
	_hold_core.width = ink_w * (STRING_CORE_W / STRING_INK_W)
	_hold_ink.default_color = HOLD_INK
	_hold_core.default_color = HOLD_CORE
	var pts := _hold_curve()
	_hold_ink.points = pts
	_hold_core.points = pts


## 右半截贴图这一帧被拉到多长（= 它此刻的线宽倍率）。左半截照这个倍率描，
## 风筝升高 / 放线时两支笔一起变粗变细，不会一粗一细。
func _live_string_scale() -> float:
	var from: Vector2 = (_panel.position if _panel != null else Vector2.ZERO) \
			+ sky_string_from.lerp(_reel_exit_local(), _art_swap)
	var live: float = (_kite_tail_point() - from).length()
	return clampf(live / maxf((FLY_STRING_B - FLY_STRING_A).length(), 1.0), 0.25, 3.0)


## 右半截贴图起笔在屏幕上的方向：贴图 A 处的切线 + _fit_line() 这一帧加的旋转角。
func _fly_start_angle() -> float:
	var from: Vector2 = (_panel.position if _panel != null else Vector2.ZERO) \
			+ sky_string_from.lerp(_reel_exit_local(), _art_swap)
	var w: Vector2 = _kite_tail_point() - from
	var ang: float = w.angle() - (FLY_STRING_B - FLY_STRING_A).angle()
	return deg_to_rad(FLY_START_TANGENT_DEG) + ang


## 指尖 → 白沟笔心的三次贝塞尔；末端控制柄沿右半截的起笔方向，两端不抖。
func _hold_curve() -> PackedVector2Array:
	var p0: Vector2 = hold_string_from
	var p3: Vector2 = hold_string_edge
	var d: float = (p3 - p0).length()
	var p1: Vector2 = p0 + Vector2.RIGHT.rotated(deg_to_rad(hold_start_deg)) \
			* d * hold_pull_start
	var p2: Vector2 = p3 - Vector2.RIGHT.rotated(_fly_start_angle()) \
			* d * hold_pull_end
	var pts := PackedVector2Array()
	var n_steps: int = 28
	for i in range(n_steps + 1):
		var t: float = float(i) / float(n_steps)
		var u: float = 1.0 - t
		var p: Vector2 = p0 * (u * u * u) + p1 * (3.0 * u * u * t) \
				+ p2 * (3.0 * u * t * t) + p3 * (t * t * t)
		var dp: Vector2 = (p1 - p0) * (3.0 * u * u) + (p2 - p1) * (6.0 * u * t) \
				+ (p3 - p2) * (3.0 * t * t)
		# 手绘笔的轻微起伏；乘 sin(πt) 让两端收敛到 0，接缝与指尖都不飘出线外
		var nrm: Vector2 = dp.normalized().orthogonal()
		p += nrm * sin(t * TAU * 1.6) * sin(t * PI) * hold_wobble_px
		pts.append(p)
	return pts


## 把一张「画着一根线」的贴图摆成正好连住 a_pos → b_pos：
## 两端对齐、沿线的长度按比例缩放；`thin` 只压**垂直方向**（1 = 原粗）。
## 细线用不着等比缩放：主风筝线想细一点时，沿画布法线压扁即可，
## 白芯、黑边、笔触都还在，只是整根线变薄，长度和两个端点一动不动。
func _fit_line(s: Sprite2D, a_local: Vector2, b_local: Vector2,
		a_pos: Vector2, b_pos: Vector2, thin: float = 1.0) -> Transform2D:
	var v := b_local - a_local
	var w := b_pos - a_pos
	var lv: float = maxf(v.length(), 0.001)
	var along: float = w.length() / lv
	var across: float = along * clampf(thin, 0.05, 1.0)
	# 贴图里的线沿 v 走；把「沿 v」和「垂直 v」拆成两个正交基，
	# 到世界里再沿 w / 垂直 w 各自缩放，就能只在垂直方向把线压细。
	var e1: Vector2 = v / lv
	var e2 := Vector2(-e1.y, e1.x)
	var f1: Vector2 = w.normalized()
	var f2 := Vector2(-f1.y, f1.x)
	var x_axis: Vector2 = f1 * (e1.x * along) + f2 * (e2.x * across)
	var y_axis: Vector2 = f1 * (e1.y * along) + f2 * (e2.y * across)
	var origin: Vector2 = a_pos - f1 * (a_local.dot(e1) * along) \
			- f2 * (a_local.dot(e2) * across)
	var t := Transform2D(x_axis, y_axis, origin)
	s.transform = t
	return t


func _reset_look() -> void:
	_art_swap = 0.0
	_set_panel_art(0.0)
	_cloud_t = -1.0
	_needle_clock = -1.0
	_sky_alt_a = 0.0
	_reset_weather()
	if _cloud != null:
		_cloud.visible = false
	if _sky_alt != null:
		_sky_alt.modulate.a = 0.0
	if _panel != null:
		_panel.position.x = panel_off_x
	if _divider != null:
		_divider.visible = false
		_divider.position.x = _divider_x_at(panel_off_x)
	_left_edge_a = 0.0
	if _divider_left != null:
		_divider_left.visible = false
		_divider_left.modulate.a = 0.0
		_divider_left.position.x = _left_edge_x_at(panel_off_x)
	if _fly_string != null:
		_fly_string.visible = false
	if _fly_string_bridge != null:
		_fly_string_bridge.visible = false
	if _break_low != null:
		_break_low.visible = false
	if _break_up != null:
		_break_up.visible = false
	_break_placed = false
	if _hold_string != null:
		_hold_string.visible = false
	if _question != null:
		_question.visible = false
		_question.modulate.a = 0.0
	if _kite != null:
		_kite.visible = false
		_kite.modulate.a = 0.0
		_kite.position = kite_hold
		_kite.scale = Vector2.ONE * kite_size_hold
	_kite_a = 0.0
	if _bubble != null:
		_bubble.clear_now()
	_cards_a = 0.0
	if _cards_host != null:
		_cards_host.modulate.a = 0.0
		_cards_host.visible = false


## 读档：分镜已经在图 3 之后了，别让玩家再看一遍二十秒的开场
func _skip_intro() -> void:
	_released = true
	_static_a = 0.0
	_sky_alt_a = 1.0
	if _sky_alt != null:
		_sky_alt.modulate.a = 1.0
	if _panel != null:
		_panel.position.x = panel_left_x
	if _divider != null:
		_divider.visible = true
		_divider.position.x = _divider_x_at(panel_left_x)
	# 读档进来底板已经在左边缘了：左边那道线不补，位置先摆正（不会亮）
	_left_edge_a = 0.0
	if _divider_left != null:
		_divider_left.visible = false
		_divider_left.modulate.a = 0.0
		_divider_left.position.x = _left_edge_x_at(panel_left_x)
	if _bubble != null:
		_bubble.clear_now()

	# 摆到存档那一拍：三选项未完成 → 图 3；线轴未完成 → 图 4；都做完 → 图 5
	if GameGlobal.is_interact_done(reel_id, 1):
		_phase = Phase.BROKEN
		_break_t = drift_seconds
		_kite_k = 1.0
	elif GameGlobal.is_interact_done(wind_id, 1):
		_phase = Phase.FLY
	else:
		_phase = Phase.CHOOSE
	_question_k = 1.0 if _phase == Phase.CHOOSE else 0.0
	_cards_a = 1.0 if _phase == Phase.CHOOSE else 0.0
	# 读档：选词没做完左格还是举着风筝，已经开放了就是正式放线
	_set_panel_art(1.0 if _phase >= Phase.FLY else 0.0)
	# 图 3 起风筝一直在天上，读档进来也一样
	_kite_a = 1.0
	if _kite != null:
		_kite.visible = true
		_kite.modulate.a = 1.0
	if _bubble != null:
		_bubble.set_top(true)
	if _question != null:
		_question.visible = _question_k > 0.01
		_question.modulate.a = _question_k
	if _cards_host != null:
		_cards_host.visible = _cards_a > 0.01
		_cards_host.modulate.a = _cards_a
	LevelDirector.release_intro_now()
	set_process(true)


func _process(delta: float) -> void:
	_clock += delta
	_apply_panel_art(delta)
	_apply_panel(delta)
	_apply_sky_swap(delta)
	_apply_left_edge(delta)
	_apply_question(delta)
	_apply_cards(delta)
	_apply_weather(delta)
	_apply_kite(delta)
	_apply_hold_string()
	_apply_needle(delta)
	_apply_reel_art()
	_apply_broken_string()


# ---------------------------------------------------------------- 图 1：台词（点击推进）

## 开场四句走全局 DialogueGate：逐字没打完点一下补全，完整后再点一下换句，
## 最后一句点掉才放行分镜。探针开了 auto_advance，由推进器自己替玩家点。
func _run_intro_lines() -> void:
	var gate: DialogueGate = LevelDirector.dialogue_gate()
	if gate == null or _bubble == null or _lines.is_empty():
		_begin_slide()
		return
	await gate.run(_lines, _bubble)
	# 切关 / 读档把会话 cancel 掉时，别让旧协程再把分镜推回开场
	if not is_instance_valid(self) or _phase != Phase.LINES:
		return
	_begin_slide()


func _begin_slide() -> void:
	_phase = Phase.SLIDE
	_t = 0.0
	if _divider != null:
		_divider.visible = true
	# 选词那一拍起，大横气泡挪到画面上方（不盖三选项 / 题干，也不被分格白沟切）
	if _bubble != null:
		# 最后一句点掉就把气泡收干净，别让半透明框压在划进来的纸白格上
		_bubble.clear_now()
		_bubble.set_top(true)


# ---------------------------------------------------------------- 图 2 / 图 3：格子平移

## 左右格里那张画：选词前是「举着风筝」，选词结束（进 FLY）之后由那朵横穿屏幕的
## 云把它溶成「线轴 + 手 + 线」。两套贴图完全独立 —— 修改案要求特写不与正式放线 /
## 旋转线轴共用一张图；同时也不能在一帧里硬切（用户要「云飘过去再丝滑换」）。
func _apply_panel_art(delta: float) -> void:
	var want: float = 1.0 if _phase >= Phase.FLY else 0.0
	if _cloud_t >= 0.0:
		_cloud_t += delta
		var k: float = clampf(_cloud_t / maxf(cloud_seconds, 0.01), 0.0, 1.0)
		var x: float = lerpf(cloud_from_x, cloud_to_x, Vfx.smooth01(k))
		if _cloud != null:
			_cloud.visible = true
			# 横着飘的同时上下轻轻起伏 —— 一条直线平移的风筝/云看着就是贴图在滑
			_cloud.position = Vector2(x, _cloud_base_y + sin(_clock * 1.35) * 9.0)
		# 云心扫过左格那一段才是换图窗口：云还没压上来时一点不动，
		# 等它飘到左格边缘时已经换完。这样「换」永远发生在云挡得最多的时候，
		# 玩家看到的是云过去、图已经变了，而不是盯着两张图互相透。
		want = clampf((x - cloud_swap_x0) / maxf(cloud_swap_x1 - cloud_swap_x0, 1.0),
				0.0, 1.0)
		if k >= 1.0:
			_cloud_t = -1.0
			if _cloud != null:
				_cloud.visible = false
	_art_swap = lerpf(_art_swap, want, Vfx.follow(delta, 7.0))
	_set_panel_art(_art_swap)


func _set_panel_art(swap: float) -> void:
	_art_swap = clampf(swap, 0.0, 1.0)
	var hold_a: float = 1.0 - _art_swap
	var fly_a: float = _art_swap
	for n in _hold:
		n.visible = hold_a > 0.001
		if n != _needle:
			n.modulate.a = hold_a
	for n in _fly:
		n.visible = fly_a > 0.001
		n.modulate.a = fly_a


## 隔板永远按「贴在底板右边界」摆 —— 位置只由底板位置决定，两边不会各自蠕动，
## 也就不会有旧版那种「停一下、再让竖笔从格子左边翻到右边」的交叉。
func _divider_x_at(panel_x: float) -> float:
	return panel_x + split_center_offset - SPLIT_HALF_W


## 左竖笔的节点 x：把右隔板「笔心压在纸白格右边界」的那个量镜像到左边界。
## 右隔板笔心 = panel_x + split_center_offset - SPLIT_HALF_W + SPLIT_PEN_X，
## 镜像到左边就是 panel_x + PAPER_LEFT，节点再退掉一个笔心偏移。
func _left_edge_x_at(panel_x: float) -> float:
	return panel_x + PAPER_LEFT - SPLIT_PEN_X


## 小框左边那道竖笔：跟右边隔板同一张 kc_split、同一支笔，钉在底板左边界上，
## 每帧跟着底板走 —— 底板滑进来的时候，小框看着就是左右都封了边的。
## 底板贴住左边缘（进 CHOOSE）之后它往 0 淡：那个位置正好压在全局画框的左框条上，
## 留着会变成两道边。淡入淡出各走一条固定时长的 move_toward，不建补间，
## 中途读档 / 重进把 phase 拽回去也不会留下半透明的残影。
func _apply_left_edge(delta: float) -> void:
	if _divider_left == null:
		return
	var px: float = _panel.position.x if _panel != null else panel_left_x
	_divider_left.position.x = _left_edge_x_at(px)
	var want: float = 1.0 if _phase == Phase.SLIDE else 0.0
	var dur: float = left_edge_in_seconds if want > _left_edge_a else left_edge_out_seconds
	_left_edge_a = move_toward(_left_edge_a, want, delta / maxf(dur, 0.01))
	_divider_left.visible = _left_edge_a > 0.004
	_divider_left.modulate.a = _left_edge_a


func _release_once() -> void:
	if _released:
		return
	_released = true
	# 开场按住输入的那道闸门到这里才开，三选项这时才解锁
	LevelDirector.release_intro_now()
	panel_arrived.emit()


## 底板 + 隔板当成一整块：一次滑到底（图 3 的相对位置就是终点），中途不停。
## 天空**不在这一段里换** —— 滑行的整段只让底板自己走，右边那格保持原来的整张天。
func _apply_panel(delta: float) -> void:
	if _phase != Phase.SLIDE:
		return
	_t += delta
	var k: float = clampf(_t / maxf(slide_seconds, 0.01), 0.0, 1.0)
	var px: float = lerpf(panel_off_x, panel_left_x, Vfx.ease_out(k))
	if _panel != null:
		_panel.position.x = px
	if _divider != null:
		_divider.position.x = _divider_x_at(px)
	if k >= 1.0:
		# 先放开开场闸门再切 CHOOSE：_begin_intro() 每 0.1s 才看一次
		# _intro_released，晚一拍解锁会让探针（和玩家第一下点击）扑空。
		_release_once()
		_phase = Phase.CHOOSE
		_needle_clock = 0.0


## 右边那格换天：从整张 kc_sky 溶成镜像的半张天（云在右半边）。
## 必须等底板完全贴到左边缘、把 0..523 盖住之后才开始 —— 半张天只画了右半边的天，
## 左半是空的（白底），底板还在路上就淡进来的话，左边会先浮出一块白，
## 跟「格子滑过去盖住」的动势打架，看着非常突兀。
## 底板到位之后右边那一格已经是满的，这时候再淡，变化只发生在新露出来的那一格里。
func _apply_sky_swap(delta: float) -> void:
	var want: float = 1.0 if _phase >= Phase.CHOOSE else 0.0
	_sky_alt_a = move_toward(_sky_alt_a, want, delta / maxf(sky_swap_seconds, 0.01))
	if _sky_alt != null:
		_sky_alt.modulate.a = _sky_alt_a


func _apply_question(delta: float) -> void:
	var want: float = 1.0 if _phase == Phase.CHOOSE else 0.0
	_question_k = lerpf(_question_k, want, Vfx.follow(delta, 9.0))
	_static_a = lerpf(_static_a, 1.0 if _phase <= Phase.SLIDE else 0.0,
			Vfx.follow(delta, 3.0))
	if _question != null:
		_question.visible = _question_k > 0.01
		_question.modulate.a = _question_k
	_apply_sky_kites()


## 天上那两只别人风筝：轻微随风摆动（用户给的幅度是「轻微」）。
## 位置与倾斜各走一条不同频率 / 不同相位的正弦，两只再错开，
## 加起来才不像两个钟摆同步摆。频率都取 3~6 秒一个来回 —— 再慢就成了「慢慢漂移」，
## 幅度小但看得见在动。牵引线画在贴图里，跟着精灵一起动。
func _apply_sky_kites() -> void:
	_sway(_small_kite, _small_home, 0.0)
	_sway(_far_kite, _far_home, 2.3)
	_sky_string(_small_kite, _small_ink, _small_core, small_string_exit, small_string_dir)
	_sky_string(_far_kite, _far_ink, _far_core, far_string_exit, far_string_dir)


## 把美术那根「画到画布边缘就断」的牵引线接着往下描到画面底部：
## 起点 = 贴图里那根线出画的那个点，方向 = 它出画时的走向，一路拉到画面下沿之外。
## 线跟着风筝一起摆（每帧按精灵此刻的变换重算），粗细也跟着风筝的缩放走，
## 所以放大风筝之后线不会忽然变细；淡出用的是跟风筝同一个 _static_a。
func _sky_string(kite: Sprite2D, ink: Line2D, core: Line2D,
		exit_px: Vector2, dir_px: Vector2) -> void:
	if kite == null or ink == null or core == null or kite.texture == null:
		return
	var a: float = _static_a
	var show: bool = a > 0.005
	ink.visible = show
	core.visible = show
	if not show:
		return
	var tex := kite.texture
	# 贴图像素 → 节点局部坐标（Sprite2D 居中，offset 再挪一下）
	var half := Vector2(float(tex.get_width()), float(tex.get_height())) * 0.5
	var from: Vector2 = kite.to_global(exit_px - half + kite.offset)
	# 贴图里的走向要过一遍精灵的旋转（风筝会随风轻轻摆）
	var dir: Vector2 = kite.global_transform.basis_xform(dir_px.normalized()).normalized()
	# 往下走到画面底边为止；方向万一被摆成横的，就别拉出一根几万像素的线
	var t: float = (sky_string_bottom - from.y) / maxf(dir.y, 0.08)
	var to: Vector2 = from + dir * maxf(t, 0.0)
	var pts := PackedVector2Array([ink.to_local(from), ink.to_local(to)])
	ink.points = pts
	core.points = PackedVector2Array([core.to_local(from), core.to_local(to)])
	var sc: float = absf(kite.scale.x)
	ink.width = SKY_STRING_INK_W * sc
	core.width = SKY_STRING_CORE_W * sc
	ink.modulate.a = a
	core.modulate.a = a


func _sway(s: Sprite2D, home: Vector2, phase: float) -> void:
	if s == null:
		return
	s.position = home + Vector2(
			sin(_clock * 1.42 + phase) * kite_sway_px.x,
			sin(_clock * 2.05 + phase + 1.9) * kite_sway_px.y)
	s.rotation = deg_to_rad(sin(_clock * 1.13 + phase + 0.6) * kite_sway_deg)
	s.modulate.a = _static_a


## 手背那块滞留针：图 3 停稳之后**只闪一次**（用户口径），一次不到四分之一秒。
## 它衬在举着风筝那只手的手背上 —— 提醒「这只手是在医院里的那只」。
## 以前按 needle_times 排了三个时间点（0.9 / 3.6 / 6.4）反复闪，玩家反馈太吵：
## 现在表里只有一个点，闪完就把计时器收掉（置 -1），后面不会再冒出来。
func _apply_needle(delta: float) -> void:
	if _needle == null:
		return
	if _needle_clock < 0.0:
		_needle.modulate.a = 0.0
		return
	_needle_clock += delta
	var a: float = 0.0
	for t in needle_times:
		var local: float = _needle_clock - t
		if local >= 0.0 and local <= needle_hold:
			a = sin(PI * local / needle_hold)
			break
	_needle.modulate.a = a * (1.0 - _art_swap)
	# 最后一个点闪完就停表：不留一个一直往上加的计数，重进 / 读档由 _reset_look 重新起算
	if needle_times.size() > 0:
		var last: float = needle_times[needle_times.size() - 1]
		if _needle_clock > last + needle_hold:
			_needle_clock = -1.0
			_needle.modulate.a = 0.0


## 三张词卡只在图 3 那一拍出现。用一层父节点收，不碰 Wind 自己的
## modulate.a —— 预制体 unlock 的淡入 / retire 的淡出都写在那个属性上，
## 两边抢同一个属性就是项目里反复踩过的「两条补间互拉」。
func _apply_cards(delta: float) -> void:
	if _cards_host == null:
		return
	# 只在选词那一拍出现：开场四句改成点击推进后，玩家读得再久，
	# 20s 的兜底解锁也不会让词卡提前浮在图 1 的天空上。
	var want: float = 1.0 if _phase == Phase.CHOOSE else 0.0
	_cards_a = lerpf(_cards_a, want, Vfx.follow(delta, 5.0))
	_cards_host.modulate.a = _cards_a
	_cards_host.visible = _cards_a > 0.01


# ---------------------------------------------------------------- 天气彩蛋（雾 / 夜）

## 选「有雾的 / 暗的」只摆状态，真正淡入淡出交给 _apply_weather() 逐帧走。
## 两个分支各认自己的那张差分图：雾只碰 FogSky 与两朵乌云，夜只碰 NightSky 与星点，
## 所以它们可以分别触发；同时被叫到时也只是各自往自己那头走，不会串。
func _begin_weather(variant: StringName) -> void:
	if variant == &"fog":
		_weather = Weather.FOG
	elif variant == &"dark":
		_weather = Weather.DARK
	else:
		_weather = Weather.NONE


## 天气整组收回原位、透明度归零（重进关卡 / 读档走这一条）。
## 右朵的终点在这里重算一次 —— 贴图换了、缩放改了都要跟着走。
func _reset_weather() -> void:
	_weather = Weather.NONE
	_fog_k = 0.0
	_night_k = 0.0
	_stars_k = 0.0
	_dark_cloud_k = 0.0
	_dark_right_to = _dark_cloud_right_target()
	for s in [_fog_sky, _night_sky, _night_stars, _dark_left, _dark_right]:
		if s != null:
			s.visible = false
			s.modulate.a = 0.0
	if _dark_left != null:
		_dark_left.position = dark_cloud_left_from
	if _dark_right != null:
		_dark_right.position = _dark_right_to + Vector2(dark_cloud_right_travel, 0.0)


## 右朵乌云的终点：贴图右沿正好压在画面右沿上。
## 这张图是厂商从一整片云里裁出来的 —— 右沿是一条直边，一旦被推进画面，
## 天空里就会多一道竖直的切口，所以它只能「从右往左移入」到这为止。
func _dark_cloud_right_target() -> Vector2:
	var half_w: float = 0.0
	if _dark_right != null and _dark_right.texture != null:
		half_w = float(_dark_right.texture.get_width()) * 0.5 * absf(_dark_right.scale.x)
	return Vector2(SCREEN_W - dark_cloud_right_inset - half_w, dark_cloud_right_y)


## 一条 0..1 的进度往目标推：进场用 in_sec、退场用 out_sec。
## 不建补间 —— 预览随时可能被 revert 打断，move_toward 掉头就是同一条进度往回走。
func _slide(cur: float, want: float, delta: float, in_sec: float, out_sec: float) -> float:
	var dur: float = maxf(in_sec if want > cur else out_sec, 0.01)
	return move_toward(cur, want, delta / dur)


## 天气每帧推一次。四条进度各管各的节点，只有 _weather 指着的那一套会到 1：
##   雾：kc_sky_fog 整幅淡入，两朵乌云从画面两侧往中间靠（右朵只从右往左）
##   夜：kc_sky_night 整幅淡入，星点在它上面再晚半拍浮出来
func _apply_weather(delta: float) -> void:
	var fog_want: float = 1.0 if _weather == Weather.FOG else 0.0
	var night_want: float = 1.0 if _weather == Weather.DARK else 0.0
	_fog_k = _slide(_fog_k, fog_want, delta, weather_in_seconds, weather_out_seconds)
	_night_k = _slide(_night_k, night_want, delta, weather_in_seconds, weather_out_seconds)
	_stars_k = _slide(_stars_k, night_want, delta, stars_in_seconds, stars_out_seconds)
	_dark_cloud_k = _slide(_dark_cloud_k, fog_want, delta, fog_cloud_seconds,
			fog_cloud_seconds * 0.7)

	if _fog_sky != null:
		_fog_sky.visible = _fog_k > 0.004
		_fog_sky.modulate.a = _fog_k
	if _night_sky != null:
		_night_sky.visible = _night_k > 0.004
		_night_sky.modulate.a = _night_k
	if _night_stars != null:
		# 星点位是美术画的，这里只让整片亮度轻轻呼吸：一条低频正弦，
		# 幅度取 stars_shimmer 的一半，星星不会一颗颗乱闪，也不像贴纸钉死
		var shimmer: float = 1.0 - stars_shimmer * 0.5 * (1.0 - cos(_clock * 1.7))
		_night_stars.visible = _stars_k > 0.004
		_night_stars.modulate.a = _stars_k * shimmer

	# 两朵乌云跟着雾走：雾淡出时它们一起淡，不会留在暗天里
	var k: float = Vfx.ease_out(clampf(_dark_cloud_k, 0.0, 1.0))
	var show_cloud: bool = _fog_k > 0.004
	if _dark_left != null:
		_dark_left.visible = show_cloud
		_dark_left.modulate.a = _fog_k
		_dark_left.position = dark_cloud_left_from.lerp(dark_cloud_left_to, k) \
				+ Vector2(0.0, sin(_clock * 0.9) * dark_cloud_bob_px)
	if _dark_right != null:
		_dark_right.visible = show_cloud
		_dark_right.modulate.a = _fog_k
		var from: Vector2 = _dark_right_to + Vector2(dark_cloud_right_travel, 0.0)
		_dark_right.position = from.lerp(_dark_right_to, k) \
				+ Vector2(0.0, sin(_clock * 0.73 + 1.7) * dark_cloud_bob_px)


# ---------------------------------------------------------------- 图 4 / 图 5：风筝

## 美术给的那只红线轴：图 4 起整只跟着玩家的手势转（轴心就是 Interact_Reel 的位置）。
## 以前是代码在轴心画四根辐条假装在转；现在是真图在转，边缘那根摇柄也跟着转。
## 手势是**逆时针**（见 InteractReel._on_motion），所以这里取负号 —— rotation 在
## Godot 里正方向是屏幕上的顺时针，直接用 turns 会跟玩家的手拧反。
func _apply_reel_art() -> void:
	if _fly_reel == null or _fly_reel.modulate.a <= 0.01:
		return
	var turns: float = 0.0
	if _reel_node != null and _reel_node.has_method("turns_done"):
		turns = float(_reel_node.call("turns_done"))
	_fly_reel.rotation = -turns * TAU


func _apply_kite(delta: float) -> void:
	if _kite == null:
		return
	# 图 3 起风筝就在天上：左格里只有手、和伸到画框边就断的那半截线；风筝从白沟
	# 另一侧接住后半截 —— 「被放出去、前后错开一层」就是靠这一断做出来的。
	# 所以「在不在天上」由 _kite_a 单独管，不再绑在放线进度上：放线只是把它再升高一截。
	var want_a: float = 1.0 if _phase >= Phase.CHOOSE else 0.0
	_kite_a = lerpf(_kite_a, want_a, Vfx.follow(delta, 5.0))
	if _kite_a <= 0.004:
		_kite.visible = false
		_hide_fly_string()
		return
	_kite.visible = true

	var flying: bool = _phase == Phase.FLY or _phase == Phase.CRY \
			or _phase == Phase.BROKEN or _phase == Phase.DONE
	if flying:
		var out: float = 0.0
		if _reel_node != null and _reel_node.has_method("line_out"):
			out = float(_reel_node.call("line_out"))
		if _phase == Phase.CRY or _phase == Phase.BROKEN or _phase == Phase.DONE:
			out = 1.0
		_kite_k = lerpf(_kite_k, maxf(out, 0.001), Vfx.follow(delta, 8.0))
	else:
		_kite_k = lerpf(_kite_k, 0.0, Vfx.follow(delta, 6.0))

	var lift: float = Vfx.ease_out(clampf(_kite_k, 0.0, 1.0))
	var p: Vector2 = kite_hold.lerp(kite_high, lift)
	p += Vector2(sin(_clock * 0.83) * 14.0, sin(_clock * 1.31) * 9.0) * lift
	var sc: float = lerpf(kite_size_hold, kite_size_top, lift)
	var a: float = _kite_a

	if _phase == Phase.CRY:
		p.x += sin(_clock * 24.0) * 3.6
		sc *= 1.0 + 0.012 * sin(_clock * 18.0)
	if _phase == Phase.BROKEN or _phase == Phase.DONE:
		_break_t = minf(_break_t + delta, drift_seconds)
		var bk: float = Vfx.ease_out(clampf(_break_t / maxf(drift_seconds, 0.01), 0.0, 1.0))
		p += Vector2(112.0, -116.0) * bk
		sc *= 1.0 - 0.38 * bk
		a *= 1.0 - 0.30 * bk

	_kite.position = p
	# 示意图里的燕子风筝是正立的（头在右上、尾尖朝左下），不再给常驻倾斜角
	_kite.rotation = 0.035 * sin(_clock * 0.9) \
			+ (0.06 * sin(_clock * 5.0) if _phase == Phase.CRY else 0.0)
	_kite.scale = Vector2.ONE * sc
	_kite.modulate.a = a
	_apply_fly_string(a)


## 右半截风筝线：一端接风筝尾，另一端在图 3 与左半截同点（白沟笔心），
## 放线之后才换成轮子本体上的出线口。两个起点之间只在云盖住左格的那一小段里过渡，
## 所以玩家看不到线头在画面上滑动。
## 这一层是 z=3：压在纸白格（含红轮 / 黑杆）之上、过场云之下，线头不会被
## 轮盘或杆子盖掉；白沟竖笔仍在 CanvasLayer 6，盖住图 3 两段线在笔心重合的接缝。
func _apply_fly_string(kite_a: float) -> void:
	if _fly_string == null or _kite == null:
		return
	if _phase == Phase.BROKEN or _phase == Phase.DONE:
		_hide_fly_string()
		return
	if kite_a <= 0.02:
		_hide_fly_string()
		return
	var from_local: Vector2 = sky_string_from.lerp(_reel_exit_local(), _art_swap)
	var from: Vector2 = (_panel.position if _panel != null else Vector2.ZERO) + from_local
	var tail: Vector2 = _kite_tail_point()
	_fit_line(_fly_string, FLY_STRING_A, FLY_STRING_B, from, tail, line_thin)
	_fly_string.visible = true
	_fly_string.modulate.a = minf(kite_a, 1.0)
	_apply_fly_string_bridge()


## 图 4 起这一根线是「从红轮直通风筝」的一整根，不能在蓝色竖笔处被切成两段。
## 竖笔留在 CanvasLayer 6 顶全局画框横线，所以补一份同摆位的线挂在它之上（z=1），
## 只在换图完成、过场云退场之后亮；图 3 两段线的接缝照样由竖笔盖住。
## 断线、图 1、云过场期间都收掉 —— 云要能压住线，断了也不能留着重影。
func _apply_fly_string_bridge() -> void:
	if _fly_string_bridge == null:
		return
	var show: bool = _art_swap > 0.985 and _cloud_t < 0.0 \
			and _phase != Phase.BROKEN and _phase != Phase.DONE and _fly_string.visible
	_fly_string_bridge.visible = show
	if not show:
		return
	# 整份变换一起抄：线是「压扁」过的（法线方向非等比），只抄 position/rotation/scale
	# 会把压扁丢掉，桥接那份就会比主线粗一截。
	_fly_string_bridge.transform = _fly_string.transform
	_fly_string_bridge.modulate = _fly_string.modulate


## 出线口在面板局部坐标里的位置：红轮**右下角底部**的轮缘上，不跟轮子一起转。
func _reel_exit_local() -> Vector2:
	if _fly_reel == null or _fly_reel.texture == null:
		return string_from
	var tex := _fly_reel.texture
	# 贴图是接近正圆的轮盘，外描边半径按短边的一半再乘比例
	var rim: float = minf(float(tex.get_width()), float(tex.get_height())) \
			* 0.5 * reel_rim_ratio
	# 轮心 = 贴图轴心（offset 也跟着缩放）。轮子会跟着玩家一圈圈转，但出线口钉在场景里
	# 不跟着转：线是绕在盘上的，跟着辐条转反而像有根棍子插在轮子上甩。
	var center: Vector2 = _fly_reel.position + _fly_reel.offset * _fly_reel.scale
	return center + Vector2.RIGHT.rotated(deg_to_rad(reel_exit_deg)) \
			* maxf(rim, 1.0) * _fly_reel.scale.x


## 风筝尾那个尖（燕子的尾巴）在世界里的位置
func _kite_tail_point() -> Vector2:
	if _kite == null:
		return Vector2.ZERO
	return _kite.position + (kite_tail * _kite.scale.x).rotated(_kite.rotation)


func _hide_fly_string() -> void:
	if _fly_string != null:
		_fly_string.visible = false
	if _fly_string_bridge != null:
		_fly_string_bridge.visible = false


# ---------------------------------------------------------------- 事件

func _on_interact_answered(interact_id: StringName, variant: StringName) -> void:
	if interact_id == wind_id:
		var opt := _option(variant)
		if opt == null:
			return
		var lines := opt.line_list()
		if not lines.is_empty() and _bubble != null:
			_bubble.show_line(lines[0])
		if not variant.is_empty():
			# 雾 / 暗：看一眼就退回，分镜不用改 —— 但天要跟着变一下，
			# 否则两个彩蛋分支只剩一句台词，点完跟没点一样
			_begin_weather(variant)
			return
		_weather = Weather.NONE
		_phase = Phase.FLY
		# 选对这一刻起，一片云横穿屏幕；左格的「举着风筝 → 正式放线」由它带着换，
		# 不再是同一帧里一隐一现的硬切。
		_cloud_t = 0.0
		AudioDirector.fade_wind(wind_db, 2.2)
	elif interact_id == reel_id and variant == &"snapped":
		_phase = Phase.BROKEN
		_break_t = 0.0
		# 整张风筝线当场收掉，同一帧换成美术给的两截断线素材。
		# 两截都按断前整根线的同一个变换摆位，中间只多出素材自带的那个小豁口 ——
		# 不再用 _draw() 现画（粗黑线一出现，断线那一下会明显换一支笔）。
		_hide_fly_string()
		_place_break(_kite_tail_point())
		# 「呜呜……我的风筝！！」不在这儿说了：断线之后白光一转，
		# 那一句由下一镜（低头掉眼泪）用波动气泡在画面正中说出来。
		# 这里只把「啊！」收干净，天上那只继续飘。
		if _bubble != null:
			_bubble.clear_now()


func _on_interact_reverted(interact_id: StringName, _variant: StringName) -> void:
	if interact_id != wind_id:
		return
	# 两个彩蛋分支演完：天各自淡回原样（雾、夜、星、乌云一起退）
	_weather = Weather.NONE
	if _bubble != null:
		_bubble.clear_now()


func _on_snap_pending() -> void:
	if _snap_seen:
		return
	_snap_seen = true
	_phase = Phase.CRY
	if _bubble != null and not _reel_lines.is_empty():
		_bubble.show_line(_reel_lines[0], true)


func _option(variant: StringName) -> InteractOption:
	if _wind_data == null:
		return null
	for o in _wind_data.option_list():
		if variant.is_empty():
			if o.option_id == &"blue" or o.correct:
				return o
		elif o.variant == variant:
			return o
	return null


func _on_language_changed(_code: String) -> void:
	_refresh_question()
	# 气泡里正在念的那一句由 ComicBubble 自己换


func _refresh_question() -> void:
	if _question_label == null:
		return
	_question_label.text = Loc.t("The sky is ___")
	_question_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_question_label.add_theme_font_override("font", Fonts.ui())
	_question_label.add_theme_color_override("font_color", Color(0.22, 0.21, 0.20, 0.92))


# ---------------------------------------------------------------- 断线

## 断线当帧：两截素材共用「断前整根线」的同一个变换。
## 两张图都画在同一张 464×530 画布里、中间自带豁口，所以不需要手动拼 ——
## 同一个 from→tail 摆位就能让下端落在出线口、上端落在风筝尾，接缝只多出图里那道小口。
func _place_break(tail: Vector2) -> void:
	if _break_low == null or _break_up == null:
		return
	var from: Vector2 = _string_anchor()
	var t := _fit_line(_break_low, FLY_STRING_A, FLY_STRING_B, from, tail, line_thin)
	# 两张素材画在同一张画布上，同一个变换就能让它们对成断前那根线（只多出图里的小豁口）
	_break_up.transform = t
	_break_tail0 = tail
	_break_basis_x = t.x
	_break_basis_y = t.y
	_break_origin = t.origin
	_break_placed = true
	# 同一帧就露出来：断线的那一下不能空一帧，否则会闪一下再出现两截
	_break_low.visible = true
	_break_low.modulate.a = 1.0
	_break_up.visible = true
	_break_up.modulate.a = _kite.modulate.a if _kite != null else 1.0


## 断线之后每帧：下半截钉在出线口不动，上半截只平移（当前风筝尾 - 断线那一刻的尾）。
## 不旋转、不缩放：断开的是一截线，不是橡皮筋；两截之间的豁口靠平移自然张开。
func _apply_broken_string() -> void:
	var broken: bool = _phase == Phase.BROKEN or _phase == Phase.DONE
	if not broken or _break_low == null or _break_up == null or _kite == null:
		if _break_low != null:
			_break_low.visible = false
		if _break_up != null:
			_break_up.visible = false
		_break_placed = false
		return
	if not _break_placed:
		# 读档直接落进 BROKEN：拿不到断线当帧的尾巴，按「线已放满、风筝还在高位、
		# 尚未漂移」把那一刻反推出来（_clock 从 0 起，摆动项本来就是 0）。
		_place_break(_snap_tail_guess())
	_break_low.visible = true
	_break_low.transform = Transform2D(_break_basis_x, _break_basis_y, _break_origin)
	_break_low.modulate.a = 1.0
	_break_up.visible = true
	_break_up.modulate.a = _kite.modulate.a
	# 只换原点：上半截保持同一个「压细」基底，跟着风筝尾平移
	_break_up.transform = Transform2D(_break_basis_x, _break_basis_y,
			_break_origin + (_kite_tail_point() - _break_tail0))


## 读档落进 BROKEN 时反推断线那一刻的风筝尾：线已放满 → kite_high + 尾尖偏移。
func _snap_tail_guess() -> Vector2:
	var p: Vector2 = kite_high
	p += Vector2(sin(_clock * 0.83) * 14.0, sin(_clock * 1.31) * 9.0)
	var rot: float = 0.035 * sin(_clock * 0.9)
	return p + (kite_tail * kite_size_top).rotated(rot)


## 出线口在世界里的位置（轮子本体上，见 _reel_exit_local）。
func _string_anchor() -> Vector2:
	return (_panel.position if _panel != null else Vector2.ZERO) + _reel_exit_local()


# ---------------------------------------------------------------- 给探针看

func phase() -> int:
	return int(_phase)


func panel_x() -> float:
	return _panel.position.x if _panel != null else -1.0


func divider_x() -> float:
	return _divider.position.x if _divider != null else -1.0


## 左竖笔的节点 x（探针用）
func divider_left_x() -> float:
	return _divider_left.position.x if _divider_left != null else -1.0


## 左竖笔现在的不透明度：滑入中是 1，底板到位之后应该落到 0
func left_edge_alpha() -> float:
	return _left_edge_a


func kite_progress() -> float:
	return _kite_k


## 风筝现在在不在天上（图 3 起是 1）
func kite_alpha() -> float:
	return _kite_a


## 0 = 左格还是「举着风筝」，1 = 已经溶成「线轴 + 手 + 线」
func art_swap() -> float:
	return _art_swap


## 那朵过场云演到哪儿了；< 0 表示没在演
func cloud_time() -> float:
	return _cloud_t


func break_time() -> float:
	return _break_t


## 半张天（镜像）已经顶上来多少；1 = 图 3 之后的天空
func sky_alt_alpha() -> float:
	return _sky_alt_a


## 手背滞留针当前的不透明度（0 = 没在闪）
func needle_alpha() -> float:
	return _needle.modulate.a if _needle != null else 0.0


## 现在演的是哪一套天气：0 = 都没有，1 = 雾，2 = 夜
func weather() -> int:
	return _weather


## 雾天差分图淡到几成
func fog_alpha() -> float:
	return _fog_k


## 暗天差分图淡到几成
func night_alpha() -> float:
	return _night_k


## 星点浮到几成（已经乘过呼吸）
func stars_alpha() -> float:
	return _stars_k


## 两朵乌云靠拢到几成：0 = 都还在画面外，1 = 靠到位
func dark_cloud_progress() -> float:
	return _dark_cloud_k
