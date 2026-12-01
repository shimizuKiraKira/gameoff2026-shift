extends Node
## 临时校验用：直接进第三关，脚本化走完 3.1→3.8，并在关键节点截图。
## 用法：godot --path . --resolution 1280x720 res://tools/sleep_probe.tscn -- --lang=zh
##   `--lang=en` 用英文拍一遍（3.1 那两句英文会折两行，专门用来验证不顶到气泡边）
##
## 它只做两件事：把鼠标事件灌进输入系统、在指定时刻存一张 PNG。
## 跑通一遍就等于把七件交互都过了一遍（点灯、落点、吸附、错拖、转圈都算）。

const OUT := "res://docs/shots/"

## 非中文那一轮图加个前缀（en_v1b_lamp_line1.png），免得把中文那套正式截图覆盖掉
var _prefix: String = ""


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--lang="):
			Settings.set_language(a.substr(7))
	_prefix = "" if Loc.language().begins_with("zh") else Loc.language() + "_"
	DisplayServer.window_set_size(Vector2i(1280, 720))
	# 窗口被压住时 D3D12 不再出帧，_shot 会把同一张旧缓冲存十几遍。
	# 和药片探针一样抢到前台 + 置顶，保证每一帧都真的画过。
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_ALWAYS_ON_TOP, true)
	DisplayServer.window_move_to_foreground()
	await get_tree().process_frame
	# 工具跑的是 user://sweet_dream_dev.json（见 GameGlobal._is_dev_run），
	# 每回都从「一周目、什么都没做」起步：上一趟跑完会把 next_run 翻到 2，
	# 而 memory_08 是第一周目的关，留在 2 上会直接「关卡键无效」。
	GameGlobal.wipe_save()
	GameGlobal.begin_new_dream()
	await LevelDirector.start_game(&"memory_08")
	await _run()


func _run() -> void:
	# 时间轴按「上一段演完 + 配置里的 settle」排：每段演出都必须比 settle 短，
	# 这里留的余量就是两段之间的空白，截图要落在演出完成的那一帧上，不是半截上。
	#
	# 3.1 现在是「玩家点灯才往下演」：先拍灯亮着 + 提示语的那一帧，再点灯，
	# 拍右下角白对话框的两句，最后等毛巾解锁（settle 9.6）拍两格亮起的画面。
	await _wait(4.2)
	await _shot("v1_intro_lamp")
	await _wait_live(&"mem08b_light")
	await _click(Vector2(238, 186))
	await _wait(1.2)
	await _shot("v1b_lamp_line1")
	await _wait(3.3)
	await _shot("v1c_lamp_line2")
	await _wait_live(&"mem08b_towel")
	# 毛巾 unlock 时会淡入 1.3s，等它实了再拍/再拖（否则截到的是一块半透明的布）
	await _wait(1.4)
	await _shot("v2_panels")
	await _drag(Vector2(975, 240), Vector2(300, 252), 0.9)
	await _wait(4.2)
	await _shot("v3_cabinet_black")
	# 3.3 收尾现在落在 ≈6.7 s（气泡淡出与白闪同一拍），v4 不能再踩在 6.6 s 上，
	# 那会儿气泡正在化、白场正在涨；往前挪到气泡还挂着的那一帧。
	await _wait(1.2)
	await _shot("v4_black_line")

	# 3.3 → 3.4 由景在右下角气泡化尽的那一帧交棒，不靠 settle 猜秒数。
	await _wait_live(&"mem08b_medicine")
	# 解锁当帧就拍：验证「聊天框一没，瓶盖已经高亮、提示语已经写满、马上能点」。
	await _shot("v4b_cap_live")
	# 开瓶：点一下瓶盖 → 景里那只红瓶盖原地淡化消失（不进特写）→
	# 药片自己从瓶口弹到柜面上。
	await _click(Vector2(825, 183))
	# 趁盖子还在淡化（0.5s）的那一拍拍一张：红盖半透明、正在化掉
	await _wait(0.22)
	await _shot("v5a_cap_fading")
	# 盖子淡化（0.5）+ 药片弹出（≈1.1）都要走完，药片才可拖。
	# 留足余量：给少了这一步会被静默吞掉，后面整条流程都停在 3.4。
	await _wait(2.4)
	await _shot("v5_cap_off")
	# 药片这时已经落在柜面 (892,300) 上，拖进左格的掌心。
	# 药片进掌心的那一刻这一段就算完，景会接着演 3.5 的新转场：
	#   整屏模糊涨满(0.9) → 模糊里涨亮(0.85) → 满白那一帧换画面(0.25)
	#   → 光退(1.25) → 视线清回来 + 大对话框(1.5)。
	await _drag(Vector2(909, 306), Vector2(266, 342), 1.0)
	# 释放之后还有 0.4s 的入掌补间才 finish，所以 finish 约在 +0.4；
	# 下面三个时间点分别落在：糊到一半 / 涨亮中段 / 光退完、已经是新画面。
	await _wait(0.9)
	await _shot("v5d_blur")
	await _wait(0.8)
	await _shot("v5e_bright")
	await _wait(1.7)
	await _shot("v6_after")
	await _wait(2.5)
	await _shot("v7_words")

	# 3.5 的字块：点一下 → 字立刻回显进右上那只对话框 → 纸片飞进去化掉。
	# 每张各拍一张，验证「点一张、框里立刻多一个字」（顺序：宝宝 → 不怕 → 妈妈在）；
	# 半路那张（v7b）顺带看「纸片有没有被对话框的白纸吃掉」（字块 z 78 > Bubbles 70）。
	await _click(Vector2(150, 648))
	await _wait(0.30)
	await _shot("v7b_word_over_bubble")
	await _click(Vector2(302, 648))
	await _wait(0.35)
	await _shot("v7b2_two_words")
	await _click(Vector2(452, 648))
	await _wait(0.45)
	# 三张集齐 → 那只扁对话框换成整句（淡入 0.36s）。趁它还在拍一张：
	# 这张专门验证 583×222 的框装得下整句（中英两种语言都要跑一遍）。
	await _wait(0.75)
	await _shot("v7c_bubble_line")
	await _wait(3.4)
	await _shot("v8_after_words")

	# 字块的 settle 已收紧到 1.4（= _beat_36 里对话框收掉、发条露面的那一刻），
	# 发条解锁比以前早得多；这里仍用 _wait_live 兜底，不按死秒数点。
	await _wait_live(&"mem08b_wind")
	# 发条的两态：一上来是状态 1（蝴蝶柄正对镜头），点一下转 90° 变成状态 2（直杆）。
	# unlock 时这一件要淡入 1.3s，所以等它淡完再拍，否则拍到的是一把半透明的钥匙。
	await _wait(1.5)
	await _shot("v9a_key_face")
	await _click(Vector2(1193, 236))
	await _wait(0.55)
	await _shot("v9b_key_bar")
	# 剩下三下：2→1→2→1，四下正好一圈，钥匙自己回到状态 1
	for i in 3:
		await _click(Vector2(1193, 236))
		await _wait(0.42)
	# 第 4 下之后约 0.3s 转完、0.25s 后 finish，3.7 再过 0.22s 换夜景。
	# 旧版这里 Wind 交互件走 hide_on_complete 的 0.6s+1.4s 淡出，整段落在夜景里：
	# 画稿自带的钥匙上叠着一只慢慢化的金色摇杆。现在 _beat_37 换夜景那一帧直接
	# hide_now，所以这张「换到夜景 0.7s 后」的图里只能有画稿那把深色钥匙。
	await _wait(1.0)
	await _shot("v9b2_night_swap")
	await _wait(2.0)
	await _shot("v9_dim")

	# 等拉绳这一件真的解锁、淡入完再拍一张：这一拍交互件那根「副本绳」是可见的，
	# 专门用来回归「副本与夜景自带的绳逐像素重合、画面上只有一根绳」。
	await _wait_live(&"mem08b_lamp")
	await _wait(1.4)
	await _shot("v9c_lamp_live")
	# 3.7 只认向下拉够 PULL_TRAVEL：先点一下、再只往下蹭 8px，两者都必须
	# **不**触发状态变化（还挂在 mem08b_lamp、两格仍是开灯版贴图）。
	await _click(Vector2(774, 226))
	await _wait(0.3)
	await _drag(Vector2(774, 226), Vector2(774, 234), 0.2)
	await _wait(0.3)
	await _shot("v9d_lamp_tap_noop")
	print("probe: tap/touch -> lamp_done=", GameGlobal.is_interact_done(&"mem08b_lamp"),
			" ", _art_lines())
	# 这一下才真的关灯：按住绳子往下拽 62px 再松手，左右两格换成关灯稿、
	# 整屏统一压暗，字幕层保持原样。
	await _drag(Vector2(774, 226), Vector2(774, 288), 0.5)
	await _wait(1.0)
	await _shot("v9e_lamp_off")
	print("probe: pull -> lamp_done=", GameGlobal.is_interact_done(&"mem08b_lamp"),
			" ", _art_lines())
	await _wait(2.8)
	await _shot("v10_words_float")
	# 「睡吧」的落点（sleep_beat.gd 的 SLEEP_POS）：两只词现在一高一低、各带一点倾角
	await _drag(Vector2(800, 380), Vector2(650, 570), 0.9)
	await _wait(2.0)
	await _shot("v11_sleep_in")
	await _wait(3.9)
	await _shot("v12_black")
	print("probe done")
	await get_tree().create_timer(0.3, false).timeout
	get_tree().quit()


## 等某一件交互真的轮到自己（unlocked）。按死秒数点会踩在 settle 的边上下不来。
func _wait_live(id: StringName, timeout: float = 12.0) -> void:
	var t := 0.0
	while t < timeout:
		var b := _beat(id)
		if b != null and b.is_live():
			return
		await get_tree().create_timer(0.05, false).timeout
		t += 0.05
	print("probe: 等不到 ", id, " 解锁")


func _beat(id: StringName) -> SleepBeat:
	for n in get_tree().root.find_children("*", "Node2D", true, false):
		var b := n as SleepBeat
		if b != null and b.data != null and b.data.interact_id == id:
			return b
	return null


# ---------------------------------------------------------------- 输入灌入
#
# 一律走 push_input(e, true)：headless / 离屏运行下窗口→视口还有一层 final_transform，
# 用 Input.parse_input_event 送进去的 (944,206) 会被放大成 (18880,3840)，
# 于是所有 _hit_test 都落空 —— 现象是「点了没反应」，实际点到了画外。

func _send(e: InputEvent) -> void:
	get_viewport().push_input(e, true)


func _press(p: Vector2) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.button_mask = MOUSE_BUTTON_MASK_LEFT
	e.pressed = true
	e.position = p
	e.global_position = p
	_send(e)


func _release(p: Vector2) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.button_mask = 0
	e.pressed = false
	e.position = p
	e.global_position = p
	_send(e)


func _move(p: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = p
	e.global_position = p
	e.relative = Vector2(2, 2)
	_send(e)


func _click(p: Vector2) -> void:
	_move(p)
	await get_tree().process_frame
	_press(p)
	await get_tree().process_frame
	_release(p)
	await get_tree().process_frame


func _drag(from: Vector2, to: Vector2, dur: float) -> void:
	_move(from)
	await get_tree().process_frame
	_press(from)
	await get_tree().process_frame
	var steps := 14
	for i in range(1, steps + 1):
		_move(from.lerp(to, float(i) / float(steps)))
		await get_tree().create_timer(dur / float(steps), false).timeout
	_release(to)
	await get_tree().process_frame


# ---------------------------------------------------------------- 工具

func _wait(sec: float) -> void:
	await get_tree().create_timer(sec, false).timeout


func _shot(name: String) -> void:
	# 必须等这一帧真正画完再取图：直接 get_image() 有时拿到的是刚 clear 过的缓冲，
	# 十二张会一模一样全是纸色，看着像「卡住了」，其实只是抓早了。
	# 但窗口被别的窗口压住时 D3D12 可能不再发这个信号 —— 所以配一个 1 秒的保险，
	# 等不到就硬取一张，别让整条流程停死在这一行上。
	var box := {"drawn": false}
	_await_draw(box)
	for i in range(60):
		if bool(box["drawn"]):
			break
		await get_tree().create_timer(0.016, false).timeout
	# 窗口被压住时这个信号可能一发不发，buffer 就一直停在旧帧上 ——
	# 那样一批图会全是同一张（19:01 那轮 22 张 md5 相同，全是 3.1 的黑场）。
	# 所以取图前先强制重绘一帧，跟菜单探针同一套办法。
	RenderingServer.force_draw(true, 1.0 / 60.0)
	var img := get_viewport().get_texture().get_image()
	# headless 跑（只想看流程与音乐日志、不要图）时视口没有可取纹理：
	# 跳过存图，音乐状态照打 —— 这一行是「换曲有没有发生」的唯一证据。
	if img != null:
		img.save_png(OUT + _prefix + name + ".png")
	print("shot -> ", _prefix, name, "  ", _music_line())


## 3.7 换图只看贴图名：点击 / 轻触之后必须还是开灯版，下拉之后才是关灯版。
func _art_lines() -> String:
	var st := get_tree().root.find_child("Stage", true, false)
	if st == null:
		return "stage=?"
	var lb := st.get_node_or_null("Panels/LeftBear") as Sprite2D
	var rn := st.get_node_or_null("Panels/RightNight") as Sprite2D
	var l := "?"
	var r := "?"
	if lb != null and lb.texture != null:
		l = lb.texture.resource_path.get_file()
	if rn != null and rn.texture != null:
		r = rn.texture.resource_path.get_file()
	return "left=%s right=%s" % [l, r]


## 音乐这一路只认证据：3.1 里必须是「没有曲子 / 已经停」，3.2 起必须是钢琴版
## （`bgm_stiilcalm_piano.wav`），发条拧满之后必须换成八音盒版（`bgm_stiilcalm.wav`），
## 而且换的那一帧播放位置要接着走、不能跳回 0。主旋律声道在 AudioDirector 里是私有的，探针按名字取。
func _music_line() -> String:
	var p := AudioDirector.get("_music") as AudioStreamPlayer
	if p == null:
		return "music=?"
	var file := "-"
	if p.stream != null:
		var path := p.stream.resource_path
		file = path.get_file() if not path.is_empty() else "?"
	return "music=%s %.1fdB%s @%.1fs" % [file, p.volume_db,
			"" if p.playing else " (stopped)", p.get_playback_position()]


func _await_draw(box: Dictionary) -> void:
	await RenderingServer.frame_post_draw
	box["drawn"] = true
