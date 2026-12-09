extends Node2D

## 挂在 fix_room.tscn 的 `bg/cam_yunque/display_screen/page_help` 上 ——
## **帮助页**：这一班到底该怎么打（用户令 2026-09-01）
##
## 场景里躺着 `l0`..`l8` 九块空 Label，这个脚本只往里填 `tr()`。
## 文案全在 i18n/ui.csv 的 `F2H_L1`..`F2H_L9`
## （见 memory/ui-text-label-i18n：界面文字一律 Label + tr()）。
##
## ## 九行的顺序是有讲究的
##
## 前四行是**怎么修**（目标 / 操作 / 灯的前提 / 灯在哪开），
## 中间三行是**蛇**（它在动 / 怎么看见它 / 修得越多它越快），
## 最后两行是**会怎么死、怎么收工**。
## 玩家从上往下读一遍，正好是一整局的顺序：修 -> 盯 -> 躲 -> 下班。
##
## 第 7 行那个"修得越多它爬得越快"是这一班唯一的**反直觉规则**
## （snack.gd 的等待公式：`(2400 - sum(fix_ps)*2)/10` 格），
## 不写出来玩家只会觉得后半段莫名其妙变难。
##
## ## 空行也要留着
##
## 某一行的译文是空的时候，这里让 Label 留空**但不隐藏** ——
## 隐藏会让下面的行位置不变、中间空一条缝，读作"这里少了点什么"；
## 而 Label 是场景里手摆的固定位置，本来就不会自动重排。

const PAGES := preload("res://code/floor2/tablet_pages.gd")

## 行数。**必须跟场景里 l0..l<N-1> 的块数一致**，也跟 ui.csv 里
## F2H_L1..F2H_L<N> 的条数一致。少了会报，多了不会静默丢。
const LINES := 9


func _ready() -> void:
	_apply()
	I18n.locale_changed.connect(_on_locale)


func _exit_tree() -> void:
	# I18n 是 autoload，活得比场景久；不断开的话下一次切语言就是一次
	# "Attempt to call function on a previously freed instance"。
	if I18n.locale_changed.is_connected(_on_locale):
		I18n.locale_changed.disconnect(_on_locale)


func _on_locale(_code: String) -> void:
	_apply()


func _apply() -> void:
	var miss: Array[String] = []
	for i in LINES:
		var lb := get_node_or_null(NodePath("l%d" % i)) as Label
		if lb == null:
			miss.append("l%d" % i)
			continue
		var key := "F2H_L%d" % (i + 1)
		var txt := tr(key)
		# tr() 查不到 key 时原样返回 key 本身。让它上屏就是玩家看见
		# "F2H_L7" 这种东西 —— 宁可留空，然后在控制台点名。
		if txt == key:
			miss.append(key)
			txt = ""
		lb.text = txt
		lb.autowrap_mode = TextServer.AUTOWRAP_OFF
		PAGES.skin(lb, PAGES.SZ_BODY, PAGES.C_BODY)
	if not miss.is_empty():
		push_error("help_page: 缺这些行 / 译文：%s" % " ".join(miss))
