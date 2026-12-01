extends Node
## 放风筝漫画分镜关探针（开发用）：按图 1 → 图 5 逐拍断言 + 出截图。
##
##   godot --headless --path . res://tools/kite_comic_probe.tscn
##   godot --path . --resolution 1280x720 res://tools/kite_comic_probe.tscn -- --shots --lang=zh
##
## 断言顺序就是玩家的顺序：白屏退下是天空（两只背景风筝在飘）→ 四句半透明气泡
## （左键点击推进，探针开 auto_advance 替玩家点）→ 底板 + 隔板整块从右侧滑到左边缘、
## 中途不停、隔板始终贴底板右边界、天空同时换成镜像的半张天 → 三选项（雾：整幅差分天
## 淡入 + 两朵乌云从两侧往中间靠；暗：入夜 + 星点；两个都看一眼就退回，退回的同一刻
## 接着点另一个，验两套天气互不干扰；蓝的进 2.4）→ 一朵云横穿屏幕、扫过左格时把
## 「举着风筝」溶成「线轴 + 手 + 线」、风筝上升、线一直连着 →「啊！」→ 约 2s 断线 → 收尾切关。
## 任何一拍卡住都会 timeout 退出，不会静默挂死。

const OUT := "res://docs/shots/"
const TIMEOUT := 30.0
const LINES := 0
const SLIDE := 1
const CHOOSE := 2
const FLY := 3
const CRY := 4
const BROKEN := 5
## 隔板相对底板左边界的固定偏移 = 底板宽 523 − 白沟笔心 55
const DIVIDER_OFFSET := 468.0
## 左竖笔相对底板左边界的偏移 = 纸白格左边界 5 − 笔心偏移 53（镜像右边那道的压边量）
const LEFT_EDGE_OFFSET := -48.0
## 线轴轴心（Interact_Reel 的位置，也是美术那只红线轴的中心）
const REEL_CENTER := Vector2(185, 580)

var _shots: bool = false
var _fail: int = 0
var _stage: Node = null
var _bubble: Node = null
var _entry: Node = null
var _hand_hold: Sprite2D = null
var _needle: Sprite2D = null
var _fly_reel: Sprite2D = null
var _fly_hand: Sprite2D = null
var _fly_string: Sprite2D = null
var _break_low: Sprite2D = null
var _break_up: Sprite2D = null
var _kite_node: Sprite2D = null
var _fog_sky: Sprite2D = null
var _night_sky: Sprite2D = null
var _night_stars: Sprite2D = null
var _dark_left: Sprite2D = null
var _dark_right: Sprite2D = null


func _ready() -> void:
	_shots = _has("--shots")
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--lang="):
			Settings.set_language(a.substr(7))
	await LevelDirector.ensure_ready()
	GameGlobal.wipe_save()
	GameGlobal.begin_new_dream()
	LevelDirector.set_dialogue_auto_advance(true)
	LevelDirector.start_game(&"memory_07")
	await _wait_key(&"memory_07")
	await _wait(1.3)

	_entry = LevelDirector.get("_current_entry")
	if _entry == null:
		_fail_and_quit("拿不到当前关卡入口")
		return
	_stage = _entry.get_node_or_null("Stage")
	_bubble = _entry.get_node_or_null("BubbleLayer/Bubble")
	_hand_hold = _entry.get_node_or_null("ComicPanel/HandHold") as Sprite2D
	_needle = _entry.get_node_or_null("ComicPanel/Needle") as Sprite2D
	_fly_reel = _entry.get_node_or_null("ComicPanel/FlyReel") as Sprite2D
	_fly_hand = _entry.get_node_or_null("ComicPanel/FlyHand") as Sprite2D
	_fly_string = _entry.get_node_or_null("FlyString") as Sprite2D
	_break_low = _entry.get_node_or_null("SplitLayer/BreakLow") as Sprite2D
	_break_up = _entry.get_node_or_null("SplitLayer/BreakUp") as Sprite2D
	_kite_node = _entry.get_node_or_null("KiteMain") as Sprite2D
	_fog_sky = _entry.get_node_or_null("Weather/FogSky") as Sprite2D
	_night_sky = _entry.get_node_or_null("Weather/NightSky") as Sprite2D
	_night_stars = _entry.get_node_or_null("Weather/NightStars") as Sprite2D
	_dark_left = _entry.get_node_or_null("Weather/DarkCloudLeft") as Sprite2D
	_dark_right = _entry.get_node_or_null("Weather/DarkCloudRight") as Sprite2D
	if _stage == null or _bubble == null:
		_fail_and_quit("分镜景或画面内气泡没装好")
		return
	_expect(_hand_hold != null and _fly_reel != null \
			and _fly_hand != null and _fly_string != null,
			"左格两套拼合图（举着风筝 / 线轴 + 手 + 线）没装好")
	# 断线之后用美术给的两张独立素材（不是一张合成图），断前必须藏着
	var break_art_ok: bool = _break_low != null and _break_up != null \
			and _break_low.texture != null and _break_up.texture != null \
			and _break_low.texture != _break_up.texture \
			and _break_low.texture.resource_path.ends_with("kc_break_low.png") \
			and _break_up.texture.resource_path.ends_with("kc_break_up.png")
	_expect(break_art_ok, "断线两截素材没装好（应该是分开的 kc_break_low / kc_break_up）")
	_expect(not bool(_break_low.visible) and not bool(_break_up.visible),
			"还没断线，两截断线素材就露出来了")
	var wind: Node = _entry.get_node_or_null("Interacts/CardsHost/Wind")
	var reel: Node = _entry.get_node_or_null("Interacts/Reel")
	if wind == null or reel == null:
		_fail_and_quit("三选项 / 线轴交互没装好")
		return
	var sky: Sprite2D = _entry.get_node_or_null("Sky") as Sprite2D
	var sky_alt: Sprite2D = _entry.get_node_or_null("SkyAlt") as Sprite2D
	_expect(sky != null and sky.texture != null, "天空底图没加载")
	_expect(sky_alt != null and sky_alt.texture != null and sky_alt.flip_h,
			"半张天没装好 / 没做镜像（原图方向是反的）")
	_expect(int(_stage.get("_lines").size()) == 4, "配置表 2.2 不是四句")
	# 第二大关的画框换成交互3 那套正式蓝框
	var frame: Node = get_tree().root.get_node_or_null("GameFrame")
	_expect(frame != null and bool(frame.get_node("SketchKite").visible)
			and not bool(frame.get_node("SketchBorder").visible),
			"放风筝这一关应该用正式美术蓝框")
	# 别人的两只风筝自带牵引线（画进贴图里了），但美术只画到贴图画布边缘 ——
	# 风筝吊在画面中段，线头就悬在半空。SkyStrings 现在只负责把这两根线
	# 顺着原走向补到画面底边（不是以前那层自己重画的线，所以不会重影）。
	var sky_strings: Node2D = _entry.get_node_or_null("SkyStrings") as Node2D
	var strings_ok: bool = sky_strings != null \
			and sky_strings.get_node_or_null("SmallInk") is Line2D \
			and sky_strings.get_node_or_null("SmallCore") is Line2D \
			and sky_strings.get_node_or_null("FarInk") is Line2D \
			and sky_strings.get_node_or_null("FarCore") is Line2D
	_expect(strings_ok, "两只背景风筝的牵引线没装好（SkyStrings 缺 Line2D）")
	var panel: CanvasItem = _entry.get_node_or_null("ComicPanel") as CanvasItem
	_expect(panel != null, "纸白格没装好")
	# 天气差分（雾 / 夜）只许改「天」：整组要压在天空之上、纸白格之下，
	# 否则起雾 / 入夜会把分镜里的手、风筝线一起糊掉
	var weather: Node2D = _entry.get_node_or_null("Weather") as Node2D
	_expect(weather != null and panel != null and weather.z_index < panel.z_index,
			"天气差分整组压到纸白格上面了（雾 / 夜会糊到分镜上）")
	var weather_ok: bool = _fog_sky != null and _night_sky != null \
			and _night_stars != null and _dark_left != null and _dark_right != null
	_expect(weather_ok, "天气差分没装好（缺差分天 / 星点 / 乌云）")
	if weather_ok:
		_expect(_fog_sky.texture.resource_path.ends_with("kc_sky_fog.png")
				and _night_sky.texture.resource_path.ends_with("kc_sky_night.png"),
				"雾 / 夜用的不是交互4 那两张差分天")
		_expect(not bool(_fog_sky.visible) and not bool(_night_sky.visible),
				"开局雾 / 夜就亮着")
		# 右朵是厂商半幅裁切的那朵：右沿是直边，起点必须整朵在画面右沿之外，
		# 终点也要让裁口压在 1280 上 —— 它只能从右往左移入，不能被推进画面里
		var cut0: float = _dark_right.position.x \
				+ float(_dark_right.texture.get_width()) * 0.5
		_expect(cut0 >= 1279.0, "右朵乌云的裁口一开始就在画面里（%.1f）" % cut0)
	# 词卡反馈改成「变大 + 高亮」，不许再把描边染成红色
	var hot_fill: Color = wind.get("hot_fill")
	_expect(hot_fill.g > 0.8 and hot_fill.b > 0.6, "词卡高亮色还是红色系")
	_expect(float(wind.get("hover_grow")) > 0.0, "词卡悬停没有变大")

	# ① 图 1：白屏退下就是天空 + 半透明主角气泡，右格还在屏幕外
	_expect(int(_stage.call("phase")) == LINES, "进关没有先播 2.2 台词")
	_expect(bool(_bubble.call("is_showing")), "主角半透明对话框没出现")
	_expect(not bool(_bubble.call("is_small")), "2.2 台词没用大横气泡")
	_expect(float(_bubble.call("alpha")) > 0.25, "气泡没有半透明淡入")
	_expect(float(_stage.call("panel_x")) >= 1270.0, "图 1 右格提前进场了")
	_expect(float(_stage.call("kite_alpha")) < 0.1, "图 1 天上就出现主角那只风筝了")
	# 过场云必须压在可平移的纸白格上面，否则盖不住左格换图
	var cloud: Node2D = _entry.get_node_or_null("CloudSweep") as Node2D
	_expect(cloud != null and panel != null and cloud.z_index > panel.z_index,
			"过场云没压在纸白格之上")
	# 风筝线以前挂在 SplitLayer(CanvasLayer 6)，云(z=4)永远盖不住它 ——
	# 云飘过去时那根线就浮在云前面。现在它必须回到世界层、落在云之下。
	_expect(_fly_string != null and cloud != null \
			and _fly_string.z_index < cloud.z_index,
			"风筝线浮在过场云之上（线应该在云之下）")
	var split_layer: CanvasLayer = _entry.get_node_or_null("SplitLayer") as CanvasLayer
	_expect(split_layer != null and _fly_string != null \
			and _fly_string.get_parent() != split_layer,
			"风筝线还挂在分格 CanvasLayer 上（云盖不住）")
	# 天上的布景云 = 素材包那张 kc_cloud（铺满一帧：左上一团 + 右侧一团）；
	# 过场云必须是自己生成的那张 —— 同一朵云又布景又横穿，看着就是「云飘走了」
	var sky_cloud: Sprite2D = _entry.get_node_or_null("SkyCloud") as Sprite2D
	_expect(sky_cloud != null and sky_cloud.texture != null \
			and sky_cloud.texture.resource_path.ends_with("kc_cloud.png"),
			"天空里没铺素材包那张布景云")
	_expect(sky_cloud != null and sky_cloud.z_index < panel.z_index,
			"布景云浮到纸白格上面了")
	_expect(cloud != null and (cloud as Sprite2D).texture != null \
			and (cloud as Sprite2D).texture.resource_path.ends_with("kc_cloud_soft.png"),
			"过场云还是素材包那张（会和天上那朵撞脸）")
	# 天上那两只别人风筝要随风轻微摆动，不能定死
	var small: Sprite2D = _entry.get_node_or_null("KiteSmall") as Sprite2D
	var far: Sprite2D = _entry.get_node_or_null("KiteFar") as Sprite2D
	_expect(small != null and far != null, "天上两只别人的风筝没装好")
	if small != null and far != null:
		var p0 := small.position
		var r0 := small.rotation
		await _wait(0.9)
		_expect(small.position.distance_to(p0) > 0.8 or absf(small.rotation - r0) > 0.002,
				"背景风筝定死在原地（没有随风摆动）")
	# 那两根线必须一路牵到画面底边：线头停在风筝下面半空就是「没接上」
	if sky_strings != null:
		for n in ["SmallInk", "FarInk"]:
			var ln: Line2D = sky_strings.get_node_or_null(n) as Line2D
			_expect(ln != null and ln.visible and ln.points.size() == 2 \
					and ln.to_global(ln.points[1]).y >= 719.0,
					"背景风筝的牵引线没牵到画面底部（%s）" % n)

	var gate: Object = LevelDirector.dialogue_gate()
	_expect(gate != null and bool(gate.get("is_active")), "开场四句没走左键点击门控")
	_expect(not String(_bubble.call("current_speaker")).is_empty(),
			"左上名牌方框没显示说话人")
	# 逐字只打了一半时出图会是一句空话，等这句显示完整再拍
	if not await _wait_until(func() -> bool:
			return bool(_bubble.call("is_complete")), 5.0):
		_fail_and_quit("开场台词没有完整显示（点击门控没接上）")
		return
	_expect(not String(_bubble.call("current_text")).is_empty(), "开场台词是空的")
	await _shot("kite_01_lines")

	# ② 四句念完 → 图 2 / 图 3 连成一段：底板 + 隔板整块从右侧滑到左边缘
	if not await _wait_until(func() -> bool:
			return int(_stage.call("phase")) >= SLIDE, TIMEOUT):
		_fail_and_quit("2.2 四句没念完")
		return
	print("[kite] 2.2 四句念完，底板 + 隔板开始划入")
	if not await _wait_until(func() -> bool:
			return float(_stage.call("panel_x")) <= 900.0, 4.0):
		_fail_and_quit("右格没有从右侧划入")
		return
	_expect(_hand_hold != null and bool(_hand_hold.visible) \
			and _fly_reel != null and not bool(_fly_reel.visible),
			"图 2 划进来的不是「举着风筝」那一套")
	# 隔板必须一直贴在底板右边界：两者相对位置写死，才不会又出现「竖笔从格子
	# 左边翻到右边」的交叉。旧版那一段就是靠这一点会踩到。
	var px0: float = float(_stage.call("panel_x"))
	var dx0: float = float(_stage.call("divider_x"))
	_expect(absf((dx0 - px0) - DIVIDER_OFFSET) < 2.0,
			"隔板没跟着底板走（格子与竖笔又在换位）")
	# 滑入这一段里，小框左边也要有一道同款竖笔（跟底板一起走），
	# 否则格子是「右边封边、左边一刀切」。它到位之后应该淡掉。
	var left_edge: Sprite2D = _entry.get_node_or_null("SplitLayer/DividerLeft") as Sprite2D
	var right_edge: Sprite2D = _entry.get_node_or_null("SplitLayer/Divider") as Sprite2D
	_expect(left_edge != null, "小框左边的竖笔没装好（SplitLayer/DividerLeft）")
	if left_edge != null:
		# 滑入刚开始那 0.35s 是淡进来的（否则线会在屏幕右沿「啪」地闪一条），
		# 所以这里只要求它已经在亮，满不透明留到下面再验
		_expect(left_edge.visible and left_edge.modulate.a > 0.2,
				"滑入时小框左边那道竖笔没亮（%.2f）" % left_edge.modulate.a)
		_expect(absf((left_edge.position.x - px0) - LEFT_EDGE_OFFSET) < 3.0,
				"左竖笔没钉在底板左边界上（%.0f / 底板 %.0f）" % [left_edge.position.x, px0])
		_expect(right_edge != null and left_edge.texture == right_edge.texture,
				"左竖笔用的不是右边那道隔板的同一张图")
	await _shot("kite_02_slide")

	# ③ 图 3：一次滑到左边缘就停，中途不再停两秒；换天要等它到位之后才开始
	if await _wait_until(func() -> bool:
			return float(_stage.call("panel_x")) <= 420.0, 3.0):
		await _shot("kite_03a_move")
	# 底板还在滑（离左边缘 420px），右边那格不许已经开始换天：
	# 半张天只画了右半边的云、左半是空的，先淡进来的话左边会浮出一块白。
	_expect(float(_stage.call("sky_alt_alpha")) < 0.02,
			"底板还没滑到左边，右边就已经开始换天了（%.2f）" % float(_stage.call("sky_alt_alpha")))
	# 滑到中途它得是满不透明的 —— 跟右边隔板一样是一道实线，不能半透明发灰
	_expect(left_edge != null and float(_stage.call("left_edge_alpha")) > 0.95,
			"左竖笔滑入到中途还没淡满（%.2f）" % float(_stage.call("left_edge_alpha")))
	if not await _wait_until(func() -> bool:
			return int(_stage.call("phase")) == CHOOSE, 8.0):
		_fail_and_quit("格子没有一次滑到左侧（CHOOSE 没到）")
		return
	_expect(absf(float(_stage.call("panel_x"))) < 1.0, "纸白格没停在 x=0")
	_expect(absf(float(_stage.call("divider_x")) - DIVIDER_OFFSET) < 2.0,
			"白沟竖笔没停在底板右边界 x≈523")
	# 小框贴到左边缘之后，左边那道竖笔要自己淡干净（否则会跟画框左框条叠成两道边）
	if not await _wait_until(func() -> bool:
			return float(_stage.call("left_edge_alpha")) <= 0.004, 3.0):
		_fail_and_quit("底板到位后左竖笔没有淡出")
		return
	_expect(left_edge != null and not left_edge.visible,
			"左竖笔淡完了还留在画面上")
	# 半张天：格子到左边之后露出来的右半必须是镜像那张（云在右侧）
	if not await _wait_until(func() -> bool:
			return float(_stage.call("sky_alt_alpha")) > 0.985, 3.0):
		_fail_and_quit("图 3 的天空没换成镜像的半张天")
		return

	if not await _wait_until(func() -> bool:
			return bool(wind.get("unlocked")), 3.0):
		_fail_and_quit("三选项没解锁")
		return
	var question: Control = _entry.get_node_or_null("Question") as Control
	_expect(question != null and question.visible, "题干气泡没出现")
	_expect(_hand_hold != null and bool(_hand_hold.visible) \
			and _fly_reel != null and not bool(_fly_reel.visible),
			"选词时左格不是「举着风筝」那一套")
	# 图 3 的构图：风筝已经被放出去、在天上（不再挤在纸白格里），
	# 左格里那半截线到画框边就断，白沟另一侧由天上的那半截接着牵到风筝尾。
	if not await _wait_until(func() -> bool:
			return float(_stage.call("kite_alpha")) > 0.95, 3.0):
		_fail_and_quit("图 3 天上没有主角那只风筝")
		return
	_expect(_kite_node != null and _kite_node.visible \
			and _kite_node.position.x > 600.0,
			"风筝还压在纸白格里（应该已经放出去、在天上）")
	_expect(_kite_node != null and _kite_node.position.y < 260.0,
			"风筝压到题干气泡上了")
	_expect(_fly_string != null and bool(_fly_string.visible),
			"图 3 白沟另一侧那半截线没接上")
	var edge: Vector2 = _stage.get("hold_string_edge")
	_expect(edge.x > 480.0 and edge.x < 523.0,
			"左格那半截线的断口没落在画框边上（%.0f）" % edge.x)
	# 左右两段线必须在白沟笔心同一点起落：以前一个在 503、一个在 548，
	# 中间还隔着整条蓝笔，看着就是两根不相干的线。
	var join: Vector2 = _stage.get("sky_string_from")
	_expect(edge.distance_to(join) < 2.0,
			"左右两段线的端点没接在同一点（%.0f,%.0f / %.0f,%.0f）" %
			[edge.x, edge.y, join.x, join.y])
	# 左半截改成与右半截同一支笔：近黑外描边 + 白芯，宽度按贴图此刻的缩放反推
	var hold_ink: Line2D = _entry.get_node_or_null("ComicPanel/HoldString/Ink") as Line2D
	var hold_core: Line2D = _entry.get_node_or_null("ComicPanel/HoldString/Core") as Line2D
	_expect(hold_ink != null and hold_core != null,
			"左半截线没换成同笔性的两条 Line2D")
	if hold_ink != null and _fly_string != null:
		# 主线现在是「压扁」过的：不能读 FlyString.scale.x（带剪切的 Transform2D 分解出来不准），
		# 直接按 A→B 两端算这一帧沿线的缩放，再乘线上统一的 line_thin。
		var t: Transform2D = _fly_string.transform
		var a := t * Vector2(0.0, 529.0)
		var b := t * Vector2(454.0, 17.0)
		var along: float = (b - a).length() / Vector2(454.0, -512.0).length()
		var want: float = 10.6 * along * float(_stage.get("line_thin"))
		_expect(absf(hold_ink.width - want) < 0.8,
				"左右两段线的粗细不一致（左 %.1f / 右 %.1f）" % [hold_ink.width, want])
	_expect(bool(_bubble.get("_top")), "选词时对话气泡没有挪到画面上方")
	var bubble_layer: CanvasLayer = _entry.get_node_or_null("BubbleLayer") as CanvasLayer
	_expect(bubble_layer != null and bubble_layer.layer > 6,
			"对话气泡没压在分格白沟之上（会被中间分割覆盖）")
	# 先把鼠标挪出卡片区，常态截图里三张卡才都是原色原大小
	if _shots:
		Input.warp_mouse(Vector2(640, 700))
	# 滞留针：图 3 停稳之后手背上只闪**一次**（用户口径），且必须真的闪起来过。
	# 等待起点要早于那一下（needle_times 首点 1.8s），所以先盯着看，截完针再拍常态图。
	if not await _wait_until(func() -> bool:
			return float(_stage.call("needle_alpha")) > 0.4, 4.0):
		_fail_and_quit("手背上的滞留针一次都没闪")
		return
	await _shot("kite_03d_needle")
	if not await _wait_until(func() -> bool:
			return float(_stage.call("needle_alpha")) < 0.05, 2.0):
		_fail_and_quit("滞留针闪上去之后没收掉（会一直挂着）")
		return
	# 收掉之后再看一段：旧版第二下在 3.6s、第三下在 6.4s，这里再亮就是又闪回去了
	if await _wait_until(func() -> bool:
			return float(_stage.call("needle_alpha")) > 0.05, 2.6):
		_fail_and_quit("滞留针收掉之后又亮了第二次（这里只该闪一次）")
		return
	# 题干气泡与词卡都是逐帧淡入的，等它们站定再拍常态图
	await _wait(1.0)
	await _shot("kite_03_choose")
	# 悬停「蓝的」：只放大 + 卡面提亮，描边仍是灰的（不能冒出红框）
	if _shots:
		Input.warp_mouse(Vector2(1120, 548))
		var lifts: Array = wind.get("_lift")
		if await _wait_until(func() -> bool:
				return lifts.size() == 3 and float(lifts[2]) > 0.7, 2.0):
			await _shot("kite_03c_hover")
		Input.warp_mouse(Vector2(640, 700))

	# ④ 雾 / 暗各看一眼就退回；正解「蓝的」进 2.4
	_click(Vector2(680, 548))
	if not await _wait_until(func() -> bool:
			return bool(_bubble.call("is_showing")), 4.0):
		_fail_and_quit("选「有雾的」没出糖糖台词")
		return
	print("[kite] 雾台词 = ", _bubble.call("current_text"))
	if not await _wait_until(func() -> bool:
			return bool(_bubble.call("is_complete")), 4.0):
		_fail_and_quit("雾分支台词没显示完整")
		return
	# 雾：整幅差分天淡入，两朵乌云从画面两侧往中间靠
	if not await _wait_until(func() -> bool:
			return float(_stage.call("fog_alpha")) > 0.9, 3.0):
		_fail_and_quit("选「有雾的」天没起雾（差分天没淡入）")
		return
	_expect(_fog_sky != null and bool(_fog_sky.visible), "雾天差分图没显示")
	_expect(float(_stage.call("night_alpha")) < 0.02 \
			and (_night_sky == null or not bool(_night_sky.visible)),
			"起雾的时候暗天跟着亮了（两套天气串了）")
	_expect(_dark_left != null and bool(_dark_left.visible) \
			and _dark_right != null and bool(_dark_right.visible),
			"雾天里两朵乌云没出来")
	await _shot("kite_03b_fog")
	# 两朵云必须真的在往中间走：左朵向右、右朵向左（右朵绝不能往右）。
	# 判据用景里导出的 from / to，不用点选前抓的位置 —— 截图模式会卡帧，
	# 抓到的快照可能正好落在半路上。
	var cl_from: Vector2 = _stage.get("dark_cloud_left_from")
	var cl_to: Vector2 = _stage.get("dark_cloud_left_to")
	var cr_to: Vector2 = _stage.get("_dark_right_to")
	var cr_travel: float = float(_stage.get("dark_cloud_right_travel"))
	if not await _wait_until(func() -> bool:
			return float(_stage.call("dark_cloud_progress")) > 0.92, 4.0):
		_fail_and_quit("两朵乌云没有靠到中间")
		return
	_expect(_dark_left != null and _dark_left.position.x > cl_from.x + (cl_to.x - cl_from.x) * 0.6,
			"左边那朵乌云没往中间靠（%.0f）" % (_dark_left.position.x if _dark_left else -9999.0))
	_expect(_dark_right != null and _dark_right.position.x < cr_to.x + cr_travel * 0.4,
			"右边那朵乌云没从右往左移入（%.0f）" % (_dark_right.position.x if _dark_right else -9999.0))
	var cut1: float = _dark_right.position.x \
			+ float(_dark_right.texture.get_width()) * 0.5
	_expect(cut1 >= 1279.0, "右朵乌云的裁口被推进画面里了（露出直边，%.1f）" % cut1)
	await _shot("kite_03b2_fog_full")
	if not await _wait_until(func() -> bool:
			return not bool(_bubble.call("is_showing")), 7.0):
		_fail_and_quit("雾分支没有退回选择")
		return
	_expect(not bool(wind.get("solved")), "雾分支被当成做完了")
	# 退回的同一刻就点「暗的」：两套天气各走各的 —— 雾自己淡下去、夜自己淡上来，
	# 谁也不许把对方那套节点点亮（这是「互不干扰」的实测，不只是看代码）
	if not await _wait_until(func() -> bool:
			return not bool(wind.get("_previewing")), 2.0):
		_fail_and_quit("雾分支退回后词卡没交回玩家")
		return
	_click(Vector2(900, 548))
	await _wait(0.5)
	_expect(bool(_bubble.call("is_showing")), "选「暗的」没出糖糖台词")
	# 暗：整幅差分天入夜，星点在它上面浮出来
	if not await _wait_until(func() -> bool:
			return float(_stage.call("night_alpha")) > 0.9, 3.0):
		_fail_and_quit("选「暗的」天没黑（暗天差分没淡入）")
		return
	_expect(_night_sky != null and bool(_night_sky.visible), "暗天差分图没显示")
	if not await _wait_until(func() -> bool:
			return float(_stage.call("stars_alpha")) > 0.85, 3.0):
		_fail_and_quit("暗天上没有星点浮出来")
		return
	_expect(_night_stars != null and bool(_night_stars.visible) \
			and _night_stars.modulate.a > 0.5, "星点层没淡到看得见的程度")
	_expect(float(_stage.call("fog_alpha")) < 0.02 \
			and (_fog_sky == null or not bool(_fog_sky.visible)),
			"入夜的时候雾还在（两套天气串了）")
	_expect(_dark_left == null or _dark_left.modulate.a < 0.05,
			"雾退了，乌云还留在暗天里")
	await _shot("kite_03e_dark")
	if not await _wait_until(func() -> bool:
			return not bool(_bubble.call("is_showing")), 7.0):
		_fail_and_quit("暗分支没有退回选择")
		return
	_expect(not bool(wind.get("solved")), "暗分支被当成做完了")
	if not await _wait_until(func() -> bool:
			return float(_stage.call("night_alpha")) < 0.02, 3.0):
		_fail_and_quit("暗分支退回之后天没亮回来")
		return

	_click(Vector2(1120, 548))
	if not await _wait_until(func() -> bool:
			return int(_stage.call("phase")) == FLY, 5.0):
		_fail_and_quit("选「蓝的」没进 2.4")
		return
	# 选对这一帧左格还必须是「举着风筝」：换图要等云飘过来，不能同帧硬切
	if not await _wait_until(func() -> bool:
			return cloud != null and bool(cloud.visible), 1.5):
		_fail_and_quit("选对之后没起那片过场云")
		return
	_expect(float(_stage.call("art_swap")) < 0.35,
			"选对之后左格在同一帧里硬切了（没有云转场）")
	_expect(_hand_hold != null and bool(_hand_hold.visible),
			"云还没来「举着风筝」就没了")
	# 云压过左格、又飘到天上各拍一张：纸白格和蓝天两种底色上都要看得出这朵云
	if not await _wait_until(func() -> bool:
			return float(_stage.call("cloud_time")) > 0.9, 3.0):
		_fail_and_quit("过场云没有开始横穿")
		return
	await _shot("kite_04a_cloud")
	if await _wait_until(func() -> bool:
			return float(_stage.call("cloud_time")) > 1.9, 3.0):
		await _shot("kite_04b_cloud_sky")
	# 云扫过左格之后，左格才溶成正式放线那套「线轴 + 手 + 线」，而且云要飘出去
	if not await _wait_until(func() -> bool:
			return float(_stage.call("art_swap")) > 0.985, 4.0):
		_fail_and_quit("云飘过之后左格没转成线轴 + 手 + 线")
		return
	_expect(_fly_reel != null and bool(_fly_reel.visible), "正式放线时线轴没显示")
	_expect(_fly_hand != null and bool(_fly_hand.visible), "正式放线时手没显示")
	_expect(absf(_hand_hold.modulate.a) < 0.05,
			"正式放线时「举着风筝」那一套没与线轴分开")
	if not await _wait_until(func() -> bool:
			return float(_stage.call("cloud_time")) < 0.0, 4.0):
		_fail_and_quit("过场云没有飘出去（还挂在画面上）")
		return
	_expect(cloud == null or not bool(cloud.visible), "云飘完之后还留着")
	# 示意图：红轮压在黑杆之上（旧场景反过来，黑杆横压在轮盘前面）
	_expect(_fly_reel != null and _fly_hand != null \
			and _fly_reel.z_index > _fly_hand.z_index,
			"红轮没压在黑杆之上（图层顺序又颠倒了）")
	# 出线口必须在红轮右下角底部：正值代表轮心以下，且 x/y 都在轮心右下方
	_expect(float(_stage.get("reel_exit_deg")) > 0.0,
			"线头又跑到红轮上方 / 顶部去了")
	var exit_p: Vector2 = _stage.call("_reel_exit_local")
	if _fly_reel != null:
		var hub: Vector2 = _fly_reel.position + _fly_reel.offset * _fly_reel.scale
		_expect(exit_p.x > hub.x and exit_p.y > hub.y,
				"出线口不在红轮的右下角底部（%.0f,%.0f / 轮心 %.0f,%.0f）" %
				[exit_p.x, exit_p.y, hub.x, hub.y])
	# 线要压在轮盘 / 杆子之上、过场云之下；图 4 起整根线还要连续跨过蓝色竖笔
	_expect(_fly_string != null and panel != null and cloud != null \
			and _fly_string.z_index > panel.z_index \
			and _fly_string.z_index < cloud.z_index,
			"风筝线层级不对（被轮子遮住或压到云上面）")
	var bridge: Sprite2D = _entry.get_node_or_null("SplitLayer/FlyStringBridge") as Sprite2D
	_expect(bridge != null and bool(bridge.visible),
			"图 4 一整根线还被蓝色竖笔切断（补层没亮）")

	# show_line 只把可见性打开，alpha 是下一帧才淡入的，别在信号那一帧就断言
	if not await _wait_until(func() -> bool:
			return bool(_bubble.call("is_showing")), 2.0):
		_fail_and_quit("正解那句「这么好的天」没出气泡")
		return
	if not await _wait_until(func() -> bool:
			return bool(reel.get("unlocked")), 6.0):
		_fail_and_quit("线轴没解锁")
		return

	# 轴上方那支「按住转」的手绘小箭头：解锁后悬在那里，一按就收
	await _wait(1.5)   # 等交互件 1.3s 的淡入走完，箭头才是全显
	await _shot("kite_04_arrow")
	_expect(not bool(reel.get("_arrow_done")), "还没按轴，箭头提示就先收了")
	# ⑤ 图 4：先**顺时针**（反方向）拧一圈多 —— 画面上的红轮、线、箭头都不许有任何变化。
	# 现在的手势是逆时针（与轴上那支小箭头指的走向一致）；顺时针是「往回卷」，
	# 一分角度都不该进 _turned，红轮（读 turns_done）也不该动。
	var rot0: float = _fly_reel.rotation if _fly_reel != null else 0.0
	await _turn(reel, 1.2, "", 1.0)
	_expect(absf(float(reel.call("turns_done"))) < 0.001,
			"顺时针也累计了圈数（实测 %.3f 圈）" % float(reel.call("turns_done")))
	_expect(float(reel.call("line_out")) < 0.001,
			"顺时针也把线放出去了（实测 %.3f）" % float(reel.call("line_out")))
	if _fly_reel != null:
		_expect(absf(_fly_reel.rotation - rot0) < 0.001,
				"顺时针时画面上的红轮跟着转了（Δ%.3f rad）" % (_fly_reel.rotation - rot0))
	_expect(not bool(reel.get("_arrow_done")), "只顺时针拧过，箭头提示就收了（不该有反馈）")
	await _shot("kite_04_cw")
	# 再逆时针转：转到一半拍一张「风筝正在往上」
	await _turn(reel, 4.8, "kite_04_fly", -1.0)
	_expect(bool(reel.get("_arrow_done")), "开始转了，箭头提示还没收")
	if not await _wait_until(func() -> bool:
			return int(_stage.call("phase")) == CRY, 6.0):
		_fail_and_quit("转满圈没有进入「啊！」那一拍")
		return
	# 主线必须是美术那张风筝线，而且两端连着「手」和「风筝尾」
	_expect(_fly_string != null and bool(_fly_string.visible),
			"放线时美术那张风筝线没显示")
	if _fly_string != null:
		var tail: Vector2 = _fly_reel.position
		_expect(tail.x > 0.0, "线轴被摆到了画面外")
		# 主线是压扁过的（带剪切的 Transform2D），scale.x 分解出来不准：
		# 直接用 A→B 两端算沿线的缩放
		var t: Transform2D = _fly_string.transform
		var a := t * Vector2(0.0, 529.0)
		var b := t * Vector2(454.0, 17.0)
		var along: float = (b - a).length() / Vector2(454.0, -512.0).length()
		_expect(along > 0.3 and along < 1.6,
				"风筝线拉伸比例失真（%.2f）" % along)
	# 红线轴要跟着手势转起来，不能是张死图；方向必须是屏幕上的逆时针（rotation 取负）
	_expect(_fly_reel != null and _fly_reel.rotation < -0.5,
			"线轴没跟着逆时针转（rotation=%.3f）" % (_fly_reel.rotation if _fly_reel != null else 0.0))
	# snap_delay 只有 2s，先拍「啊！」那一拍，别把断线等过来
	await _wait(0.32)
	_expect(bool(_bubble.call("is_small")), "「啊！」没用右格那只小气泡")
	print("[kite] 判定到点，小气泡 = ", _bubble.call("current_text"))
	await _shot("kite_05_ah")
	# 判定到点时线在逻辑上已放满，_kite_k 还在做最后一小段平滑
	if not await _wait_until(func() -> bool:
			return float(_stage.call("kite_progress")) > 0.9, 2.5):
		_fail_and_quit("风筝没有升到顶")
		return

	# ⑥ 图 5：约 2s 后风筝才真的断线
	if not await _wait_until(func() -> bool:
			return int(_stage.call("phase")) == BROKEN, 5.0):
		_fail_and_quit("「啊！」之后没有断线")
		return
	var bt: float = float(_stage.call("break_time"))
	_expect(bt < 0.8, "断线那一刻计时器没归零")
	_expect(_fly_string == null or not bool(_fly_string.visible),
			"断了之后整张风筝线还挂着（会和两截断线重影）")
	# 断线当帧两截素材就该接上：下端在出线口、上端在风筝尾，中间只有素材自带的小豁口
	_expect(_break_low != null and bool(_break_low.visible)
			and _break_up != null and bool(_break_up.visible),
			"断了之后两截断线素材没有显示")
	_expect(_break_up != null and _break_up.modulate.a > 0.5,
			"断了之后上半截断线是透明的")
	print("[kite] 断线，小气泡 = ", _bubble.call("current_text"))
	await _wait(0.08)
	await _shot("kite_06_break")
	await _wait(0.82)
	await _shot("kite_06_broken")

	# ⑦ 收尾：风筝飘远之后白屏切到亭子那一关（2.5）
	if not await _wait_until(func() -> bool:
			return _key() != &"memory_07", 12.0):
		_fail_and_quit("断线演完这一关没结束")
		return
	print("[kite] OK  fail=", _fail, "  next=", _key())
	get_tree().quit(0 if _fail == 0 else 1)


## 按住轴，沿半径 62 的圆推鼠标，直到累计转过 turns 圈。
## dir = 1 顺时针（屏幕上的正方向）、-1 逆时针。
## mid_shot 不为空时，在转到约 45% 的地方拍一张（图 4：风筝正在往上）。
func _turn(reel: Node, turns: float, mid_shot: String = "", dir: float = 1.0) -> void:
	var c := REEL_CENTER
	var r := 96.0
	var steps := int(turns * 30.0) + 16
	var mid_at := int(float(steps) * 0.45)
	var p0 := c + Vector2(r, 0.0)
	_move(p0)
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.position = p0
	down.global_position = p0
	down.pressed = true
	get_viewport().push_input(down, true)
	for i in range(1, steps + 1):
		var a: float = dir * TAU * turns * float(i) / float(steps)
		_move(c + Vector2(cos(a), sin(a)) * r)
		await get_tree().process_frame
		if bool(reel.get("_snapped")):
			break
		if not mid_shot.is_empty() and i == mid_at:
			await _shot(mid_shot)
			mid_shot = ""
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.position = p0
	up.global_position = p0
	up.pressed = false
	get_viewport().push_input(up, true)


func _move(pos: Vector2) -> void:
	var mm := InputEventMouseMotion.new()
	mm.position = pos
	mm.global_position = pos
	get_viewport().push_input(mm, true)


func _click(pos: Vector2) -> void:
	_move(pos)
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.position = pos
	down.global_position = pos
	down.pressed = true
	get_viewport().push_input(down, true)
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.position = pos
	up.global_position = pos
	up.pressed = false
	get_viewport().push_input(up, true)


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec, false).timeout


func _wait_until(check: Callable, timeout: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while float(Time.get_ticks_msec() - t0) < timeout * 1000.0:
		if bool(check.call()):
			return true
		await get_tree().process_frame
	return false


func _wait_key(key: StringName, timeout: float = 40.0) -> void:
	await _wait_until(func() -> bool: return _key() == key, timeout)


func _key() -> StringName:
	var d: Variant = LevelDirector.get("_current_data")
	if d == null:
		return &""
	return (d as LevelData).level_key


func _shot(shot_name: String) -> void:
	if not _shots:
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var err := img.save_png(OUT + shot_name + ".png")
	print("[kite] shot ", shot_name, " -> ", err)


func _expect(ok: bool, msg: String) -> void:
	if ok:
		return
	_fail += 1
	printerr("[kite] FAIL: " + msg)


func _fail_and_quit(msg: String) -> void:
	printerr("[kite] FAIL: " + msg)
	get_tree().quit(1)


func _has(arg: String) -> bool:
	return OS.get_cmdline_user_args().has(arg)
