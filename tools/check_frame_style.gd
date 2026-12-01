extends SceneTree
## 画框样式体检（开发用，不参与正式流程）：
##   godot --headless --path . --script res://tools/check_frame_style.gd
##
## 画框现在是速写分镜框：棕 = 全篇默认（frame_style = 1），天蓝 = 躺下看天 /
## 风筝飞走 CG（2），墨线 = 睡吧（3），绿色手绘 = 书桌做风筝（4），
## 细墨白框 = 掉眼泪（5），正式美术蓝框 = 放风筝（6），
## 不画框 = 睡吧现行版（7，双格相框由关卡场景自己摆）。
## 这个脚本把两张关卡表全列一遍，防止某一份 .tres 里残留
## frame_style = 0（一关突然变回灰框，肉眼在转场里很难发现）。

const INDEXES: Array[String] = [
	"res://resources/index/level_index.tres",
	"res://resources/index/level_index_ng.tres",
]


func _initialize() -> void:
	var bad := 0
	var total := 0
	for path in INDEXES:
		var idx := load(path) as LevelIndex
		if idx == null:
			print("  MISS  ", path)
			bad += 1
			continue
		print("[", path.get_file(), "]")
		for d in idx.level_list():
			total += 1
			var style := d.frame_style
			var name := "速写棕"
			if style == 2:
				name = "速写天蓝"
			elif style == 3:
				name = "墨线速写"
			elif style == 4:
				name = "绿色手绘"
			elif style == 5:
				name = "细墨白框"
			elif style == 6:
				name = "蓝框(放风筝)"
			elif style == 7:
				name = "无框(睡吧现行版)"
			elif style != 1:
				name = "灰框/未知"
			print("  %-24s frame_style=%d  %s" % [String(d.level_key), style, name])
			if style < 1 or style > 7:
				bad += 1
	print("================ 结果 ================")
	print("关卡数 = ", total, "；不属于速写/蓝/无框的 = ", bad)
	quit(1 if bad > 0 else 0)
