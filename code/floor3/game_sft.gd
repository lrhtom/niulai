extends Control

## 训练第三段：**监督微调阶段** —— 找不同（用户令 2026-09-03）
##
## 「有 10 关，每一关是 (n+1)x(n+1) 个方块，找出不同颜色的那块。
##  全部过关后点『微调完毕』。」
##
##   第 1 关  2x2 = 4 块
##   第 10 关 11x11 = 121 块
##
## ## 色差是**恒定**的，难度只由格子数决定
##
## 这是照用户说的做：他只提了格子数递增。真去做"越到后面色差越小"的话，
## 第 10 关会变成 121 块里找一块几乎看不出的 —— 那是另一种游戏，
## 而且没人要求。格子越多、扫视越久，本身就是曲线。
##
## ## 每关重新随机底色
##
## 同一个底色连打 10 关，眼睛会适应，后面几关反而更容易。每关换一个色相
## （限定在青蓝那一段，跟整套界面同色系），适应就用不上了。

signal finished

const LEVELS := 10
## 画格子的正方形区域边长（屏幕像素）。**必须跟场景里 `grid` 那个框一样大**
## （gen_wolf_fix_scene.SFT_SIDE），对不上的话方块会铺出框外或者缩在一角。
const SIDE := 740.0
const GAP := 8.0
## 异色块比底色**亮**这么多（HSV 的 V）。恒定，理由见文件头。
const DV := 0.10
## 点错了闪红多久（秒）。
const MISS_FLASH := 0.16

const C_KEY := Color(0.910, 0.659, 0.361)
const C_BODY := Color(0.588, 0.804, 0.824)
const C_DIM := Color(0.290, 0.408, 0.431)
const C_WARN := Color(0.847, 0.243, 0.227)
const C_OK := Color(0.541, 0.804, 0.541)

@onready var grid: Control = $grid
@onready var btn_finish: BaseButton = $finish

var level := 1                    ## 1..LEVELS；> LEVELS 表示全过了
var _odd := -1                    ## 这一关哪一块是异色的
var _done := false


func _ready() -> void:
	btn_finish.pressed.connect(_finish)
	I18n.locale_changed.connect(_sync)
	_build()


func _exit_tree() -> void:
	if I18n.locale_changed.is_connected(_sync):
		I18n.locale_changed.disconnect(_sync)


func is_done() -> bool:
	return _done


func open() -> void:
	visible = true
	_sync("")


func close() -> void:
	visible = false


# ------------------------------------------------------------------ 关卡
func _build() -> void:
	for c in grid.get_children():
		c.queue_free()
	if level > LEVELS:
		_sync("")
		return
	var n := level + 1
	var cell := (SIDE - GAP * float(n - 1)) / float(n)
	# 底色限定在青蓝那一段，跟整套界面同色系
	var hue := randf_range(0.42, 0.58)
	var base := Color.from_hsv(hue, 0.34, 0.52)
	var odd := Color.from_hsv(hue, 0.34, 0.52 + DV)
	_odd = randi() % (n * n)
	for i in n * n:
		var r := ColorRect.new()
		r.color = odd if i == _odd else base
		r.size = Vector2(cell, cell)
		r.position = Vector2(float(i % n) * (cell + GAP),
				float(i / n) * (cell + GAP))
		# 方块自己不收鼠标；上面盖一颗透明按钮收 —— ColorRect 没有 pressed 信号，
		# 用 gui_input 要自己判左键和按下/抬起，按钮省事而且行为跟别处一致。
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		grid.add_child(r)
		var b := Button.new()
		b.flat = true
		b.focus_mode = Control.FOCUS_NONE
		b.modulate = Color(1, 1, 1, 0)
		b.size = r.size
		b.position = r.position
		grid.add_child(b)
		b.pressed.connect(_hit.bind(i, r))
	_sync("")


func _hit(i: int, tile: ColorRect) -> void:
	if _done or level > LEVELS:
		return
	if i != _odd:
		# 点错了闪一下红。**给反馈但不惩罚** —— 用户没说错了要怎样，
		# 而完全没反应会被读成"点了没用 / 卡了"。
		_beep("miss")
		var c := tile.color
		tile.color = C_WARN
		var tw := create_tween()
		tw.tween_interval(MISS_FLASH)
		tw.tween_callback(func() -> void:
			if is_instance_valid(tile):
				tile.color = c)
		return
	_beep("tap")
	level += 1
	print("[game_sft] 过第 %d 关" % (level - 1))
	_build()


## 声音走监控那块屏（mon_pages.beep）—— 配法和理由都写在那边
func _beep(kind: String) -> void:
	var p := get_parent()
	if p and p.has_method(&"beep"):
		p.call("beep", kind)


func _finish() -> void:
	if _done or level <= LEVELS:
		return
	_done = true
	print("[game_sft] 微调完毕")
	_sync("")
	finished.emit()


# ------------------------------------------------------------------ 界面
func _sync(_code: String = "") -> void:
	_skin($title as Label, tr("GS_T"), 34, C_KEY)
	# 提示走**正文色和正文档**，不是暗青 24 ——
	# 暗青压在这块深灰屏上左半边几乎读不出来（截图量过）。
	_skin($hint as Label, tr("GS_HINT"), 26, C_BODY)
	_skin(btn_finish.get_node_or_null(^"cap") as Label, tr("GS_FINISH"), 26, C_KEY)
	_skin($back/cap as Label, tr("WM_G_BACK"), 26, C_KEY)
	var cleared: int = mini(level - 1, LEVELS)
	_skin($lv as Label, "%s  %d / %d" % [tr("GS_LV"), cleared, LEVELS], 30,
			C_OK if cleared >= LEVELS else C_KEY)
	_skin($msg as Label, tr("WM_G_DONE") if _done else "", 26, C_OK)
	var ok := level > LEVELS
	btn_finish.disabled = not ok or _done
	btn_finish.modulate = Color(1, 1, 1, 1.0 if ok else 0.45)


func _skin(l: Label, txt: String, base: int, col: Color) -> void:
	if l == null:
		return
	l.text = txt
	I18n.apply_font(l, base)
	l.add_theme_color_override("font_color", col)
