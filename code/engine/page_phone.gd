extends "res://code/engine/eng_page.gd"

## 页 3 —— 电话台词（用户令：「电话台词设计（5 个晚上）并且自定义特效（预设）」）
##
## 左边一列五夜，中间一个大文本框（**一行一句**，运行时按句出字幕），
## 右边：这一夜的字幕特效 / 来电延迟 / 录音文件，以及全局的每句秒数 / 铃声开关。
## 「AI 生成」按项目名 + 第几夜 + 玩偶名字让模型写一段，直接填进文本框。

var _night := 0
var _text: W.MultiText
var _right: VBoxContainer
var _center: VBoxContainer
var _title: Label
## 五夜那一排按钮，下标 = 第几夜
var _tabs: Array[Button] = []


func build() -> void:
	var cols := split(self)
	_center = cols[0]
	_right = cols[1]
	# ## 五夜那一排按钮（2026-09-08 重置版面时**补回来的**）
	#
	# 上一版把它挪进了左边的层级树，理由是"树里已经有五夜"。层级树在这一版
	# 没有了 —— 不补回来的话第 3 步**只能编第 1 夜**，另外四夜根本点不到。
	#
	# 摆成一排而不是一列：五个是固定的（MODEL.NIGHTS），横着一排占一行，
	# 竖着一列要占五行 —— 中间这块地方是留给写台词的。
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	_center.add_child(tabs)
	for i in MODEL.NIGHTS:
		var b := Button.new()
		b.custom_minimum_size = Vector2(0, 64)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.focus_mode = Control.FOCUS_NONE
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.pressed.connect(func(): select_object(str(i)))
		tabs.add_child(b)
		_tabs.append(b)
	_title = Label.new()
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_center.add_child(_title)
	W.note(_center, "FE_PHONE_NOTE")
	_text = W.MultiText.new("")
	_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_text.changed.connect(_on_text)
	_center.add_child(_text)




## 层级树点了第几夜
func select_object(id: String) -> void:
	var i := int(id)
	if i < 0 or i >= MODEL.NIGHTS:
		return
	_night = i
	refresh()


func selected_object() -> String:
	return str(_night)


func refresh() -> void:
	var N: Dictionary = _cur()
	for i in _tabs.size():
		var b: Button = _tabs[i]
		var on: bool = i == _night
		UI.row(b, on)
		# 按钮上带**这一夜写了几句**：一眼看出哪几夜还是空的
		# （空的那几夜校验会报警告，但那要低头看底条才知道）。
		var lines: int = ((p()["phone"]["nights"] as Array)[i]["lines"] as Array).size()
		UI.put_fit(b, "%s  %d" % [tr("FE_NIGHT_N") % (i + 1), lines], UI.S_TINY)
		UI.tint(b, UI.C_KEY if on else UI.C_INK)
	UI.put(_title, tr("FE_PHONE_TITLE") % (_night + 1), UI.S_TINY)
	UI.tint(_title, UI.C_KEY)
	_text.set_block_signals(true)
	_text.text = "\n".join((N["lines"] as Array).map(func(l): return String(l)))
	_text.set_block_signals(false)
	# ---- 右边
	clear(_right)
	W.head(_right, "FE_PHONE_THIS_NIGHT")
	var fx := W.Cycler.new(MODEL.EFFECTS_CAPTION, String(N["effect"]), MODEL.FX_KEY)
	fx.changed.connect(func(v: String): N["effect"] = v; dirty())
	W.row(_right, "FE_PHONE_EFFECT", fx)
	var delay := W.Stepper.new(float(N["delay"]), 0.0, 120.0, 0.5, 1)
	delay.changed.connect(func(v: float): N["delay"] = v; dirty())
	W.row(_right, "FE_PHONE_DELAY", delay, "FE_PHONE_DELAY_HELP")
	var audio := W.AudioSlot.new(ctx, N, "audio", "FE_PHONE_AUDIO")
	audio.changed.connect(dirty)
	_right.add_child(audio)
	W.note(_right, "FE_PHONE_AUDIO_NOTE")
	gap(_right)
	var ai := W.button(_right, "FE_AI_PHONE", true)
	ai.pressed.connect(_on_ai)
	var cp := W.button(_right, "FE_PHONE_COPY_PREV", false)
	cp.disabled = _night == 0
	cp.pressed.connect(_copy_prev)
	var cl := W.button(_right, "FE_CLEAR", false)
	cl.pressed.connect(func(): N["lines"] = []; dirty(); refresh())
	gap(_right)
	W.head(_right, "FE_PHONE_GLOBAL")
	var PH: Dictionary = p()["phone"]
	var ls := W.Stepper.new(float(PH["line_seconds"]), 0.5, 30.0, 0.5, 1)
	ls.changed.connect(func(v: float): PH["line_seconds"] = v; dirty())
	W.row(_right, "FE_PHONE_LINE_SECONDS", ls, "FE_PHONE_LINE_SECONDS_HELP")
	var ring := W.Toggle.new(bool(PH["ring"]))
	ring.changed.connect(func(v: bool): PH["ring"] = v; dirty())
	W.row(_right, "FE_PHONE_RING", ring)
	var slot := W.AudioSlot.new(ctx, p()["audio"], "phone_ring", "FE_AUDIO_PHONE_RING")
	slot.changed.connect(dirty)
	_right.add_child(slot)


func _cur() -> Dictionary:
	return (p()["phone"]["nights"] as Array)[_night]


func _on_text(t: String) -> void:
	var lines: Array = []
	for l in t.split("\n"):
		lines.append(l)
	_cur()["lines"] = lines
	dirty()


func _copy_prev() -> void:
	if _night == 0:
		return
	var prev: Dictionary = (p()["phone"]["nights"] as Array)[_night - 1]
	_cur()["lines"] = (prev["lines"] as Array).duplicate()
	dirty()
	refresh()


func _on_ai() -> void:
	var names: Array = []
	for tid in p()["toy_order"]:
		names.append(MODEL.toy_name(p(), tid))
	var en := String(p()["lang"]) == "en"
	var prompt: String
	if en:
		prompt = ("Write the phone call script for night %d of a Five Nights at Freddy's style horror game named \"%s\". " +
			"The caller is the previous night guard leaving a recorded message. Animatronics: %s. " +
			"Return 6 to 10 short spoken lines, one per line, no numbering, no quotes, no stage directions.") \
			% [_night + 1, String(p()["name"]), ", ".join(names)]
	else:
		prompt = ("为一款《玩具熊的五夜后宫》风格的恐怖游戏《%s》写第 %d 夜的电话录音台词。" +
			"打电话的是上一任夜班保安留下的留言。玩偶有：%s。" +
			"输出 6 到 10 句口语化的短句，一行一句，不要编号、不要引号、不要舞台提示。") \
			% [String(p()["name"]), _night + 1, "、".join(names)]
	ctx.ai_text(prompt, func(txt: String):
		if txt.strip_edges().is_empty():
			return
		var lines: Array = []
		for l in txt.split("\n"):
			var s := l.strip_edges()
			if not s.is_empty():
				lines.append(s)
		_cur()["lines"] = lines
		dirty()
		refresh())
