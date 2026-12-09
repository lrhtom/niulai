extends CanvasLayer

## 挂在 floor4.tscn 的 `eyes` 上 —— **盖在画面上的两块幕**
##
##     白幕   电击那一下（用户令 2026-09-04：「添加一个白幕，点击 s 会直接
##            显示代表电击，然后淡出」）。**瞬间满白，然后淡出**。
##     黑幕   缺氧（用户令：「玩家氧气低于 20% 的时候，玩家视角会又出现黑幕，
##            并且可见性 = 氧气值 x 5，平常是 100%」）。
##
## ## 为什么两块幕在同一层，而且在 HUD 底下
##
## 这一层的分工是：
##
##     画布 0      屋子（全景 + 豹拉）+ 闪光灯
##     eyes  2     **这两块幕 = 你的眼睛**
##     hud_top 3   房间名 / 闪光灯充电 / **平板**（氧气+电力+HP 都在平板上）
##
## 眼睛会瞎，仪表不会。所以缺氧的黑幕会把屋子和门标记一起吞掉
## （门标记在 `hud` 层 1，在幕底下），但平板和屏外那两行始终读得清 ——
## 不然玩家连"我还剩多少气"都不知道，那是断电不是窒息。
##
## 白幕跟黑幕**同层、白在下**：正在窒息的时候被电一下，那道白光也是暗的。
## 这一条不用另外写规则，摆对顺序就成立了。
##
## ## 可见性就是用户给的那条式子，没有加料
##
##     可见性 = clamp(氧气 x 5, 0, 1)
##     黑幕不透明度 = 1 - 可见性
##
## 氧气 20% 以上 -> 可见性 100%，幕是全透的（等于不存在）；
## 10% -> 一半；见底 -> 全黑。**没有加渐晕、没有加脉动** ——
## 用户给的是一条乘法，那就是一条乘法。
## 唯一加的是 `LERP`：数值突变时幕跟着突变会闪，插值一下才像视力在退。

## 电击那一下的声音（用户令 2026-09-04，素材是用户给的）。
##
## **跟白幕绑在同一个方法里**（`shock()`）：白幕是这一下的画面，
## 这是这一下的声音，同一件事不该由两个地方各触发一次 ——
## 分开写的话早晚会出现"闪了但没声"或者反过来。
##
## **它表达的是"电击棒放了一下"，不是"打着了"**（用户令 2026-09-04：
## 「豹子不在玩家位置也可以电击，只不过是浪费电」）。空放照闪照响 ——
## 那是你手里那根棒子在放电，跟目标在不在没关系。
##
## 打没打着由别的东西说：豹拉的抽搐动画、平板上那条 HP。
const S_ZAP := preload("res://audio/sfx/shock_zap.mp3")

## 电击白幕：出现之后多久淡干净（秒）。
## 0.42 —— 比闪光灯的 0.9 短一半：电击是"啪"的一下，不是照明。
const SHOCK_FADE := 0.42
## 白幕的峰值不透明度。**不给满 1.0**：全白会把整屏糊死，
## 玩家连自己电到没电到都看不见。0.86 留一点点画面透出来。
const SHOCK_PEAK := 0.86
## 白幕的颜色。**偏暖一点点**，纯白像截图过曝，暖一点像真的有东西在放电。
const SHOCK_COL := Color(1.0, 0.97, 0.90)

## 缺氧黑幕从多少氧气开始出现，以及可见性的斜率。
## 两个数**必须一起看**：`START x SLOPE = 1.0`，也就是刚跌破 20% 那一刻
## 可见性正好还是 100%，幕从 0 开始长。改一个不改另一个会在阈值处跳一下。
const O2_START := 0.20
const O2_SLOPE := 5.0

## 幕跟随数值的插值速度（每秒）。见文件头最后一段。
const LERP := 6.0

@onready var floor4: Node = get_parent()

var _shock: ColorRect
var _veil: ColorRect
var _sfx: AudioStreamPlayer
var _shock_t := 0.0
var _want_dark := 0.0


func _ready() -> void:
	layer = 2
	# 两块幕都**代码建**：它们盖满整屏、平时全透明，摆进场景只会在编辑器里
	# 挡着一整块什么都看不见（同 walk.gd 的黑幕、f3 的 veil 的做法）。
	_shock = _rect("shock", SHOCK_COL)
	_veil = _rect("veil", Color(0, 0, 0))
	_sfx = AudioStreamPlayer.new()
	_sfx.name = "zap"
	_sfx.stream = S_ZAP
	add_child(_sfx)
	if floor4 != null and floor4.has_signal(&"o2_changed"):
		floor4.connect(&"o2_changed", _on_o2)
		_on_o2(float(floor4.get("o2")))


func _rect(nm: String, col: Color) -> ColorRect:
	var r := ColorRect.new()
	r.name = nm
	r.color = Color(col.r, col.g, col.b, 0.0)
	# **必须 IGNORE**：盖满整屏的 Control 默认吃鼠标，不设的话门按钮
	# 和电击键全部点不动 —— 而且画面上完全看不出为什么（幕是透明的）。
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(r)
	return r


# ================================================================ 电击白幕
## 放了一下 —— 由 `f4_hud._do_shock()` 在**电真的放出去之后**调
## （充好了 + 扣得起 10% 电）。打没打着不影响这一下。
func shock() -> void:
	_shock_t = SHOCK_FADE
	_shock.color.a = SHOCK_PEAK        # **立刻满**，不淡入（用户令：「直接显示」）
	if is_instance_valid(_sfx):
		_sfx.play()


func is_flashing() -> bool:
	return _shock_t > 0.0


# ================================================================ 缺氧黑幕
func _on_o2(v: float) -> void:
	_want_dark = 1.0 - visibility_at(v)


## 这个氧气值下能看见多少（0..1）。**用户给的那条式子**：
## 可见性 = clamp(氧气 x 5, 0, 1)。
static func visibility_at(o2: float) -> float:
	return clampf(o2 * O2_SLOPE, 0.0, 1.0)


func visibility() -> float:
	return 1.0 - _veil.color.a


func _process(delta: float) -> void:
	if _shock_t > 0.0:
		_shock_t = maxf(0.0, _shock_t - delta)
		# 平方衰减：前面掉得快、后面拖一点，跟视网膜的余像一致
		_shock.color.a = SHOCK_PEAK * pow(_shock_t / SHOCK_FADE, 2.0)
	var a := _veil.color.a
	if absf(a - _want_dark) > 0.001:
		_veil.color.a = lerpf(a, _want_dark, clampf(delta * LERP, 0.0, 1.0))
	elif a != _want_dark:
		_veil.color.a = _want_dark
