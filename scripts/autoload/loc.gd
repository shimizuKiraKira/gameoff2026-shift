extends Node
## Loc（Autoload）
##
## 全篇唯一的文字入口。任何要显示给玩家看的字符串都必须先过这里：
##   label.text = Loc.t("The Basket")
## 脚本里不存文案，只存 key —— 真正的句子在
## resources/localization/strings.json 里，en / zh 两列并排放着。
##
## 取词规则（宽容，不会因为漏翻而崩）：
##   1. 当前语言有这一条 -> 用它
##   2. 没有 -> 退回英文
##   3. 英文也没有 -> 原样返回（旧 .tres 里的英文仍然能正常显示）
##
## 所以「给 .tres 里新增一句英文台词」永远不会白屏 —— 只是暂时没有译文，
## tools/check_text.gd 会把这种漏网之鱼列出来。

signal language_changed(code: String)

const TABLE_PATH := "res://resources/localization/strings.json"
const FALLBACK := "en"

var _tables: Dictionary = {}      # lang -> { key -> text }
var _code: String = FALLBACK
var _languages: Array[String] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load_table()
	_code = FALLBACK
	if not _languages.has(_code) and not _languages.is_empty():
		_code = _languages[0]


# ---------------------------------------------------------------- 对外

func language() -> String:
	return _code


func languages() -> Array[String]:
	return _languages.duplicate()


func has_key(key: String) -> bool:
	return (_tables.get(_code, {}) as Dictionary).has(key) \
			or (_tables.get(FALLBACK, {}) as Dictionary).has(key)


func t(key: String) -> String:
	if key.is_empty():
		return ""
	var table: Dictionary = _tables.get(_code, {})
	if table.has(key):
		return String(table[key])
	var fallback: Dictionary = _tables.get(FALLBACK, {})
	if fallback.has(key):
		return String(fallback[key])
	return key


func set_language(code: String) -> void:
	if code.is_empty() or code == _code:
		return
	if not _tables.has(code):
		push_warning("[Loc] 没有这个语言表：" + code)
		return
	_code = code
	language_changed.emit(_code)


# ---------------------------------------------------------------- 读表

func _load_table() -> void:
	if not FileAccess.file_exists(TABLE_PATH):
		push_error("[Loc] 找不到文本表：" + TABLE_PATH)
		return
	var f := FileAccess.open(TABLE_PATH, FileAccess.READ)
	if f == null:
		push_error("[Loc] 文本表打不开：" + TABLE_PATH)
		return
	var raw := f.get_as_text()
	f.close()

	var parsed: Variant = JSON.parse_string(raw)
	if not parsed is Dictionary:
		push_error("[Loc] 文本表不是合法 JSON：" + TABLE_PATH)
		return

	var root: Dictionary = parsed
	var meta: Variant = root.get("_meta")
	if meta is Dictionary:
		var langs: Variant = (meta as Dictionary).get("languages")
		if langs is Array:
			for l in langs:
				var code := String(l)
				if not code.is_empty():
					_languages.append(code)
	if _languages.is_empty():
		_languages = [FALLBACK, "zh"]

	for key in root.keys():
		var k := String(key)
		if k.begins_with("_"):
			continue
		var row: Variant = root[key]
		if not row is Dictionary:
			continue
		for lang in (row as Dictionary).keys():
			var code := String(lang)
			if not _tables.has(code):
				_tables[code] = {}
			var table: Dictionary = _tables[code]
			table[k] = String((row as Dictionary)[lang])
