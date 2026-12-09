extends ColorRect

## 「安防终端屏」那层底噪的**装配件** —— 七块平面终端屏共用
## （用户令 2026-09-12：给全项目的静态画面加动态背景）
##
## 效果本身、每个 uniform 的取舍、以及「为什么不读屏 / 一个像素都不许挪 /
## 时间为什么走 uniform 而不是 TIME」全在 `2d/fx/terminal_bg.gdshader` 的文件头。
## 这里只管三件事：**建节点、挑一档参数、每帧喂时间**。
##
## ## 一屏一行，全在 PRESETS 里
##
##     code/you_win_demo.gd   report     撑到 6 点的通关屏
##     code/game_over.gd      report     死亡结算屏
##     code/shift_result.gd   win/fail/dead  兼职三结算页（颜色跟着那一屏的主色）
##     code/custom_night.gd   panel      自定义夜的底板
##     code/help_pre.gd       help       进兼职前那一页
##                            streak     ↑ 同一页那条分隔线上的流光（不铺满全屏）
##
## 七屏必须是**同一套语言**，所以参数集中在这一张表里：想让全作的终端屏
## 一起变凶一点 / 变淡一点，改这一张表，不去七个脚本里各调各的。
##
## ## 我自己拿的几个主意（[假设]，用户令里没写）
##
## 1. **兼职三结算页各一档，不是共用一档**。用户令说"颜色跟着那一屏的主色走"，
##    只要求换颜色。这里顺手让 `dead` 的网格更大更慢、颗粒更重 ——
##    "被摸到了"和"活没干完"读起来该不一样。不想要的话把 dead 抄成 fail 即可。
## 2. **`report` 那一档的 tint 取数码管那串数字的墨色**，不是绿/红各取各的。
##    通关屏是绿标题、死亡屏是红标题，各自跟着走的话两屏就不是"同一台终端"了；
##    取读数的颜色，两屏提亮的方向一致，各自的标题色还归底图管。
## 3. **总闸 `gain` 进场 0.9 秒淡进来**。用户令没提，但这七屏全接在黑幕后面，
##    不淡的话底噪跟画面一起满上，像第一帧渲错了。
##
## ## 怎么用
##
##     const TERM_FX := preload("res://code/fx/terminal_fx.gd")
##     TERM_FX.attach(self, "report", 1)      # 第三个参数 = 摆在第几个孩子
##
## ## **永远摆在正文底下**（硬规矩）
##
## `attach()` 的 index 一律指向"底图之后、字和按钮之前"那一格。
## 这七屏里字是主角（三个结算页干脆就是纯 Label 版面），底噪盖上去
## 就算再淡也是在跟正文抢。压在底下，扫描线照样铺满整幅画面 ——
## 字本来就只占那么几行墨迹，视觉上一点差别都看不出来，
## 但"字一定在最上层"这件事变成了结构上成立，不用每次改版面都重新担心一遍。
##
## ## 它不吃鼠标
##
## 全屏 Control 一不留神就把底下的按钮吃光了（memory/probe-viewport-eats-clicks
## 就是这么领掉两封赏金的）。所以 `_ready` 里**无条件**设 MOUSE_FILTER_IGNORE，
## 不靠调用方记得设。

const SHADER := preload("res://2d/fx/terminal_bg.gdshader")

## **不能 preload 自己**（编译期循环依赖）。`load()` 是运行时的，
## 而 attach() 被调到的时候这个脚本早就在资源缓存里了，等于一次字典查询。
const SRC := "res://code/fx/terminal_fx.gd"

## 效果自己从 0 淡到满用多久。**不能是 0**：这几屏都是接在一段黑幕后面出现的，
## 底噪跟着画面一起"啪"地满上，会被读成第一帧渲错了。
const RAMP := 0.9

## 一屏一档。键名就是 shader 的 uniform 名（`tint` 是 Color，其余是数）。
##
## **数值一律压得极低**（扫描线 5%、网格 3%、噪点 1%）：用户令里这七屏
## 分了两种场合，但要求是同一句 ——「别晃眼」「别抢正文」。
## 玩家在这些屏上要么刚死、要么刚通关、要么在读规矩，这层东西的职责是
## "这块屏是活的"，不是"看我"。
const PRESETS := {
	# ---- 烤好的 2560x1600 事故单（通关屏 / 死亡屏）
	# 底图本来就满，所以**不铺网格**，只给 CRT 那三样：细扫描线慢慢往下漂、
	# 一道很宽很淡的亮带循环、整幅极轻的亮度起伏。
	# tint 用数码管那串数字的颜色（seg_strip.png 的墨色 127,214,198），
	# 提亮的时候整屏往读数的颜色上偏一点点，不会冒出第四种光。
	"report": {
		"tint": Color(0.498, 0.839, 0.776),
		"scan_px": 6.0, "scan_depth": 0.050, "scan_drift": 18.0,
		"band_sec": 11.0, "band_h": 0.18, "band_amt": 0.030,
		"noise_amt": 0.006, "noise_hz": 9.0,
		"breathe": 0.012, "breathe_sec": 8.5,
		"edge": 0.10,
	},
	# ---- 兼职三结算页：纯色底 + 纯 Label 版面
	# 底子是空的，所以反过来 —— **网格当主角**，扫描线压到几乎看不见（2%），
	# 只留一点点好让它跟上面那两屏是同一种东西。
	# 颜色分别取 shift_result.gd 的 C_WIN / C_FAIL / C_DEAD。
	"win": {
		"tint": Color(0.541, 0.804, 0.541),
		"scan_px": 7.0, "scan_depth": 0.022, "scan_drift": 12.0,
		"grid_px": 88.0, "grid_amt": 0.035, "grid_drift": Vector2(4.0, 7.0),
		"grid_w": 1.5,
		"noise_amt": 0.008, "noise_hz": 10.0,
		"breathe": 0.010, "breathe_sec": 9.1,
		"edge": 0.18,
	},
	"fail": {
		"tint": Color(0.792, 0.318, 0.353),
		"scan_px": 7.0, "scan_depth": 0.022, "scan_drift": 12.0,
		# 网格拉大一格、漂得更慢。数值**比绿那一档还高一点**：红在近黑的底子上
		# 加的亮度本来就少（蓝绿两个通道几乎不出力），照绿的数值给就看不见了 ——
		# 2026-09-12 第一版按"红更响所以要更淡"调，截图出来整屏跟没加一样。
		"grid_px": 96.0, "grid_amt": 0.045, "grid_drift": Vector2(-3.0, 6.0),
		"grid_w": 1.5,
		"noise_amt": 0.009, "noise_hz": 10.0,
		"breathe": 0.010, "breathe_sec": 10.3,
		# 暗角也比绿那一档浅：红本来就不亮，四角再压一道网就整个没了
		"edge": 0.15,
	},
	"dead": {
		"tint": Color(0.776, 0.290, 0.243),
		"scan_px": 7.0, "scan_depth": 0.024, "scan_drift": 9.0,
		# 死了那一档：网格更大更慢、颗粒更重 —— 读作"信号快没了"，
		# 而不是又一张失败单。跟 C_DEAD 跟事故单同一个红是一回事。
		"grid_px": 124.0, "grid_amt": 0.045, "grid_drift": Vector2(2.0, 4.0),
		"grid_w": 1.4,
		"noise_amt": 0.014, "noise_hz": 8.0,
		"breathe": 0.012, "breathe_sec": 12.7,
		"edge": 0.15,
	},
	# ---- 自定义夜的底板：凹槽 + 卡片框，中间那一大片是空的
	# 用户令要的是「流动的扫描线 / 数据流」，所以扫描线漂得比别处快
	# （26 px/s，别处 9~18），再加一道循环亮带 —— 两者一起读作"数据在过"。
	"panel": {
		"tint": Color(0.360, 0.706, 0.647),
		"scan_px": 6.0, "scan_depth": 0.045, "scan_drift": 26.0,
		"band_sec": 7.5, "band_h": 0.13, "band_amt": 0.045,
		"noise_amt": 0.007, "noise_hz": 11.0,
		"breathe": 0.010, "breathe_sec": 8.9,
		"edge": 0.12,
	},
	# ---- 进兼职前那一页：纯色底，一条横线，几行字
	# 跟三个结算页一路（网格为主），颜色取 help_pre.gd 的 C_LINE。
	"help": {
		"tint": Color(0.360, 0.706, 0.647),
		"scan_px": 7.0, "scan_depth": 0.022, "scan_drift": 12.0,
		"grid_px": 96.0, "grid_amt": 0.030, "grid_drift": Vector2(5.0, 8.0),
		"grid_w": 1.6,
		"noise_amt": 0.010, "noise_hz": 10.0,
		"breathe": 0.008, "breathe_sec": 11.5,
		"edge": 0.20,
	},
	# ---- help_pre 那条分隔线上的流光。**不铺满全屏**（full_rect = false），
	# 由调用方在 _layout() 里摆到横线上，所以窗口一改它跟着走。
	# 只开一件事：横着扫的亮带。扫描线在一条 2px 高的线上没有意义。
	"streak": {
		"tint": Color(0.588, 1.000, 0.925),
		"scan_px": 0.0, "scan_depth": 0.0,
		"band_sec": 5.0, "band_h": 0.07, "band_amt": 0.85, "band_axis": 1,
	},
}

## 挑哪一档。`attach()` 在 add_child 之前塞进来，所以 `_ready` 里能读到。
var preset := "report"
## 铺满视口 / 由调用方自己摆（streak 那一档）。
var full_rect := true

## 给探针看的两个数：跑了多少秒、总闸拉到哪儿了。
var elapsed := 0.0
var level := 0.0

var _mat: ShaderMaterial


## 建一层底噪挂到 `host` 底下。
##
## `index >= 0` 时用 move_child 摆到那一格 —— 见文件头「永远摆在正文底下」。
static func attach(host: Node, which: String, index := -1) -> ColorRect:
	if host == null:
		return null
	var n := ColorRect.new()
	n.set_script(load(SRC))
	# **流光要另起一个名字**：help_pre 一页挂两层，重名的话 Godot 会把第二个
	# 悄悄改成 `term_fx2`，然后谁按名字找都只找得到一个（探针就这么红过一次）。
	n.name = "term_streak" if which == "streak" else "term_fx"
	n.set("preset", which)
	n.set("full_rect", which != "streak")
	host.add_child(n)
	if index >= 0:
		host.move_child(n, mini(index, host.get_child_count() - 1))
	return n


func _ready() -> void:
	# **无条件设 IGNORE**，见文件头。底下压着 MAIN MENU / 加减档 / 开始那些键。
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 底色留空：万一 shader 编不过（换驱动 / 换渲染后端），这一层什么都不画，
	# 而不是给整屏糊一块颜色。
	color = Color(0, 0, 0, 0)
	var cfg: Dictionary = PRESETS.get(preset, {})
	if cfg.is_empty():
		push_warning("[term_fx] 没有这一档参数：%s —— 这一屏不会动" % preset)
		set_process(false)
		return
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	for k: String in cfg.keys():
		_mat.set_shader_parameter(k, cfg[k])
	_mat.set_shader_parameter("t", 0.0)
	_mat.set_shader_parameter("gain", 0.0)
	material = _mat
	if full_rect:
		# **手算尺寸，不用 anchors**：这七屏的根有 Node2D 也有 Control，
		# 挂在 Node2D 底下的 Control 没有锚点可用。手算两行代码，七处一个写法。
		# （工程是 canvas_items 拉伸，视口恒为 2560x1600，所以这其实只跑一次；
		#   接 size_changed 是给以后万一改拉伸模式留的。）
		_fit()
		get_viewport().size_changed.connect(_fit)


func _fit() -> void:
	var vp := get_viewport()
	if vp == null:
		return
	var vs := vp.get_visible_rect().size
	# **按屏幕铺，不按父节点铺**：自定义夜 / 结算 / 通关那三屏的根节点整体缩了 0.9、
	# 往右挪了 128（2026-09-14 画面改 16:9，16:10 的底板等比缩进去），
	# 这一层挂在根底下，照父节点坐标铺的话会跟着缩成一小块、左右漏两条。
	# 反算回父节点坐标系，屏幕上永远是整屏。
	var par := get_parent() as CanvasItem
	if par != null and par.is_inside_tree():
		var inv := par.get_global_transform_with_canvas().affine_inverse()
		var a := inv * Vector2.ZERO
		position = a
		size = inv * vs - a
	else:
		position = Vector2.ZERO
		size = vs


## 每帧只做两件事：喂时间、（进场那 0.9 秒里）推总闸。
## 一个节点、最多两次 set_shader_parameter —— 别在这儿做任何别的事。
func _process(dt: float) -> void:
	elapsed += dt
	_mat.set_shader_parameter("t", elapsed)
	if level < 1.0:
		level = minf(1.0, level + dt / RAMP)
		_mat.set_shader_parameter("gain", level)
