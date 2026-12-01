extends SceneTree
## 文本体检（开发用，不参与正式流程）：
##   godot --headless --path . --script res://tools/check_text.gd
##
## 本地化表是「数据驱动文案」的唯一来源，所以它自己也会过期。这个脚本负责三件事：
##   1. .tres / .gd 里出现了、但表里没有的句子 -> 漏翻（跑起来会显示英文）
##   2. 表里有、但某一列是空的            -> 半翻（切到那一列就露馅）
##   3. 表里躺着、但 nobody 引用的句子     -> 死词条（只是提示，不一定错）
##
## 它不是「必须通过」的门禁，只是把问题点名列出来。

const TABLE_PATH := "res://resources/localization/strings.json"

## .tres 里装着面向玩家文案的字段
const TEXT_FIELDS: Array[String] = [
	"text", "prompt", "prompt_after", "nudge_text",
	## 关卡自己画在画面上的字（指尖气泡 / 躺下看云的进关小字）。
	## 奶奶那几句在 InteractData.scene_lines 里，是 DialogueLine 的 text 字段，已被上面覆盖。
	"cry_text", "intro_text",
	## 对话框名牌上的说话人（DialogueLine.speaker）
	"speaker", "miss_speaker",
	"title", "subtitle", "label", "label_second_run", "label_third_run", "miss_text", "preview_hint",
	"template_head", "template_tail",
	## 二周目第三关起：卡片上那颗按钮的字（「妈妈在」「别让她受苦了」）
	"action_label",
	"about_title", "about_footer",
	"journal_title", "journal_intro", "journal_empty", "journal_close",
	"journal_bullet",
]
## 同上，但是字符串数组
## words：拼句关卡的字块（SpellRound.words），同样是面向玩家的字，必须进表
const TEXT_ARRAYS: Array[String] = ["about_lines", "about_credits", "words"]

var _table: Dictionary = {}
var _langs: Array[String] = []
var _used: Dictionary = {}
var _problems: int = 0


func _initialize() -> void:
	if not _load_table():
		quit(1)
		return

	_scan_dir("res://resources")
	print("")

	_unused_keys()
	print("")

	print("================ 结果 ================")
	if _problems == 0:
		print("全部文本都有 en / zh 两列，且没有漏翻。")
	else:
		print("待处理 ", _problems, " 条")
	quit(0)


# ---------------------------------------------------------------- 读表

func _load_table() -> bool:
	if not FileAccess.file_exists(TABLE_PATH):
		push_error("[check_text] 找不到文本表：" + TABLE_PATH)
		return false
	var f := FileAccess.open(TABLE_PATH, FileAccess.READ)
	if f == null:
		push_error("[check_text] 文本表打不开：" + TABLE_PATH)
		return false
	var raw := f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(raw)
	if not parsed is Dictionary:
		push_error("[check_text] 文本表不是合法 JSON")
		return false

	var root: Dictionary = parsed
	var meta: Variant = root.get("_meta")
	if meta is Dictionary:
		var ls: Variant = (meta as Dictionary).get("languages")
		if ls is Array:
			for l in ls:
				_langs.append(String(l))
	if _langs.is_empty():
		_langs = ["en", "zh"]

	for key in root.keys():
		var k := String(key)
		if k.begins_with("_"):
			continue
		var row: Variant = root[key]
		if row is Dictionary:
			_table[k] = row

	print("[check_text] 词条 ", _table.size(), " 条，语言 ", _langs)
	_check_columns()
	return true


## 每一条都要有全部语言列，而且不能是空串
func _check_columns() -> void:
	for key in _table:
		var row: Dictionary = _table[key]
		for lang in _langs:
			if not row.has(lang):
				_problems += 1
				print("[check_text] 缺列 ", lang, "：", key)
				continue
			var v := String(row[lang])
			if v.strip_edges().is_empty():
				_problems += 1
				print("[check_text] 空列 ", lang, "：", key)


# ---------------------------------------------------------------- 扫资源

func _scan_dir(dir_path: String) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		var full := dir_path.path_join(name)
		if dir.current_is_dir():
			if not name.begins_with("."):
				_scan_dir(full)
		elif name.ends_with(".tres"):
			_scan_tres(full)
		name = dir.get_next()
	dir.list_dir_end()


func _scan_tres(path: String) -> void:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return
	var lines := f.get_as_text().split("\n")
	f.close()

	for line in lines:
		var s := line.strip_edges()
		if s.is_empty():
			continue
		_found_key(path, _match_field(s))
		for v in _match_array(s):
			_found_key(path, v)


func _match_field(line: String) -> String:
	if not line.contains(" = \""):
		return ""
	var head := line.get_slice(" = ", 0).strip_edges()
	if not TEXT_FIELDS.has(head):
		return ""
	var rest := line.substr(line.find(" = ") + 3)
	# 首尾各一个引号都要去掉 —— 只去尾巴的话，每条都会带着一个前引号，
	# 于是整张表看起来「一条都没翻」。
	if rest.length() < 2 or not rest.begins_with("\"") or not rest.ends_with("\""):
		return ""
	return rest.substr(1, rest.length() - 2)


## about_lines = Array[String](["a", "b"]) -> ["a", "b"]
func _match_array(line: String) -> Array[String]:
	var out: Array[String] = []
	if not line.contains(" = Array[String](["):
		return out
	var head := line.get_slice(" = ", 0).strip_edges()
	if not TEXT_ARRAYS.has(head):
		return out
	var inner := line.substr(line.find("([") + 2)
	inner = inner.substr(0, inner.rfind("])"))
	var parsed: Variant = JSON.parse_string("[" + inner + "]")
	if parsed is Array:
		for v in parsed:
			out.append(String(v))
	return out


## 记下「这条文案被用到了」，并报告表里没有的
func _found_key(path: String, value: String) -> void:
	if value.strip_edges().is_empty():
		return
	_used[value] = true
	if not _table.has(value):
		_problems += 1
		print("[check_text] 漏翻 ", path, "：", value)


# ---------------------------------------------------------------- 死词条

func _unused_keys() -> void:
	var dead: Array[String] = []
	for key in _table:
		var k := String(key)
		if k.begins_with("ui."):
			continue        # UI 文案由脚本直接取，扫不到 .tres
		if not _used.has(k):
			dead.append(k)
	if dead.is_empty():
		return
	print("[check_text] 没有被 .tres 引用（可能只是预留）：")
	for k in dead:
		print("    ", k)
