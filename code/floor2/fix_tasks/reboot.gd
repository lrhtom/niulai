extends "res://code/floor2/fix_tasks/_base.gd"

## **监控线路 —— 监控重启**（用户令 2026-09-02：「一样是鼠标上移即可」）
##
## 六个任务里**唯一保留悬停机制**的那个：鼠标压在重启板上，每 0.3 秒 +1%，
## 涨到 100 就能确定。跟改版之前六个格子的手感一模一样，只是现在只剩这一处。
##
## 30 秒不动，而蛇每 4-6 秒挪一格 —— 这一关是六个里唯一会**逼你盯着地图算时间**
## 的：要么赌它不过来，要么中途松手去开声呐。这是有意的，别当成"太慢了"。
##
## ## 进度不清零
##
## 松手、切页、甚至关灯都只是**停住**，不是归零。归零的话这一关就成了
## "三十秒内不许有任何事发生"，而这层楼每 4-6 秒就有事发生。

const T_B := preload("res://2d/f2/tbtn.png")
const T_BH := preload("res://2d/f2/tbtn_hover.png")
const T_BO := preload("res://2d/f2/tbtn_off.png")

const STEP_SECS := 0.3      ## 用户令：跟原来一样，每 0.3 秒
const STEP_PCT := 1
const FULL := 100

var _pct := 0
var _t := 0.0
var _pad: TextureButton
var _bar: ProgressBar
var _num: Label


func hint_key() -> String:
	return "F2_T4_H"


func build() -> void:
	clear_all()
	_pct = 0
	_t = 0.0
	var w := 420.0
	var x := AREA.position.x + (AREA.size.x - w) * 0.5
	# 重启板本身。**它不接 pressed** —— 这一关是悬停，不是点击；
	# 接了的话玩家会以为点一下就好了，然后在那儿狂点。
	_pad = btn(T_B, T_BH, null, Rect2(x, -120.0, w, 140.0))
	_num = lab("0%", Rect2(x, -120.0, w, 140.0), 36, PAGES.C_TITLE)
	_bar = ProgressBar.new()
	_bar.show_percentage = false
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.max_value = float(FULL)
	# **样式在代码里给**：列表那六条的 StyleBox 是 fix_room.tscn 的 sub_resource，
	# 从脚本引用不到；不给的话这条会用引擎默认皮肤（灰白圆角），
	# 跟这块屏上别的东西完全不是一家。
	_bar.add_theme_stylebox_override("background", _sb(Color(0.059, 0.078, 0.106),
			Color(0.173, 0.376, 0.408)))
	_bar.add_theme_stylebox_override("fill", _sb(Color(0.494, 0.769, 0.784),
			Color(0, 0, 0, 0)))
	add_child(_bar)
	_bar.position = Vector2(x, 50.0)
	_bar.size = Vector2(w, 34.0)


func is_done() -> bool:
	return _pct >= FULL


func progress() -> int:
	return _pct


func _process(delta: float) -> void:
	if _pad == null:
		return
	if not is_visible_in_tree() or not live or _pct >= FULL \
			or not hovering(_pad):
		_t = 0.0                # 松手就把攒的时间丢掉，不许来回蹭
		_sync()
		return
	# **while 不是 if**：一帧超过 0.3 秒（掉帧、切窗口回来）时，
	# if 会把多攒的时间扔掉，涨速就跟着帧率走了。
	_t += delta
	var moved := false
	while _t >= STEP_SECS:
		_t -= STEP_SECS
		_pct = mini(FULL, _pct + STEP_PCT)
		moved = true
	# 每涨一格响一下（用户令 2026-09-04，跟接线共用 `S_TAP`）：
	# 这一关是六关里唯一没有点击的，鼠标压着不动，进度条又在屏幕另一处 ——
	# 不给声音的话玩家分不清"在涨"和"我压偏了"。0.3 秒一声正好是个心跳。
	#
	# **一帧最多一声**，不是每格一声：上面那个 while 在掉帧后会一口气补好几格，
	# 逐格调 beep 只是把同一个播放器重启好几遍，听着还是一声，白跑几次。
	if moved:
		beep(S_TAP)
	_sync()


func _sb(fill: Color, edge: Color) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = fill
	b.set_corner_radius_all(4)
	if edge.a > 0.0:
		b.set_border_width_all(2)
		b.border_color = edge
	return b


func _sync() -> void:
	if _bar:
		_bar.value = float(_pct)
	if _num:
		_num.text = "%d%%" % _pct
	if _pad:
		_pad.texture_normal = T_BO if (not live and _pct < FULL) else T_B
