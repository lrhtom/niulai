extends ColorRect

## 牛来 OS 桌面的**动态壁纸**那一层（用户令 2026-09-12：给全项目的静态画面
## 加动态背景 —— 「全加」）。
##
## 桌面原来只有五张壁纸，全是从**电影官方海报**烤出来的图
## （`2d/ui/os/wall/`，见 `os_desktop.WALLS`）。这是**第六个选项**，
## 那五张一个像素都没动。
##
## ## 它不占任何贴图文件
##
## 整张图是 `2d/fx/os_wall_live.gdshader` 现算的：慢慢往下淌的数据列 +
## 一条十几秒扫一趟的扫描带 + 一层几乎看不见的网格。
## 设定上牛来 OS 是一家 AI 公司的内部操作系统，桌面背景画的就是
## 「机器在正常运转」。基调和取色都在那个 .gdshader 的文件头里写清了。
##
## ## 为什么是 ColorRect 而不是 Control
##
## `ColorRect` 自带一块纯色底，**shader 编译失败时还剩这块底**（BASE，
## 取的是 os_ui.C_WELL）。用 Control 的话 shader 一挂整块背景就是透明的，
## 露出引擎那块黑 —— 而且不报错，只是"壁纸没了"。
## 桌面那边 `_wall.texture` 被置空了，这一层是**唯一**在画背景的东西。
##
## ## 每帧的开销：一次全屏 fragment + 最多两句 set_shader_parameter
##
## 这块东西**一直在屏幕最底下画着**，上面还摞着能拖能叠的窗口，所以：
##
##   · `_process` 里不 new 任何对象、不建贴图，只算两个 float；
##   · 视差**没动到就不喂** —— 鼠标停着的时候一句 uniform 都不写
##     （`PAR_EPS`）。壁纸本身照样在动，那是 shader 里的 `TIME`，不花 CPU；
##   · 不选这张壁纸的时候桌面那边**整个节点 free 掉**，不是 `visible = false`
##     —— 隐藏的 Control 不画，但 `_process` 照跑（见 os_desktop._set_live）。
##
## ## 视差跟的是鼠标，不是窗口 [假设]
##
## 用户要的是"跟鼠标或者窗口拖动轻微联动"。**拖窗口的时候鼠标本来就在动**，
## 跟鼠标就等于两件都跟上了，而且**一行都不用碰 `os_window.gd`**（拖动是
## 那边的事，从那儿往这儿连信号等于在两个文件之间多一根线）。
##
## 幅度按 PAR_MAX 封顶：满屏扫过去也就挪十几个像素 —— 「轻微」是用户的原话，
## 桌面背景要是跟着鼠标大幅游动，拖窗口会拖得人晕。

const SHADER := preload("res://2d/fx/os_wall_live.gdshader")

## shader 挂了的时候剩下的那块底色 = os_ui.C_WELL（窗口内容区那一档）。
## 不写死 os_ui 的常量是因为那边 `extends Object`、preload 进来只为一个颜色不值。
const BASE := Color(0.0275, 0.0392, 0.0471, 1.0)

## 视差最大位移（UV 单位）。0.012 x 1600 ≈ 19 像素 —— 鼠标从屏幕这头扫到那头，
## 背景总共挪不到二十个像素。再大就不是"纵深"是"背景在滑"。
const PAR_MAX := 0.012
## 视差跟手的快慢（每秒补上剩余差距的比例）。**必须平滑** ——
## 直接跟鼠标的话背景会跟着手抖，比不动还难受。
const PAR_LERP := 2.6
## 目标和当前差得比这还小就不写 uniform 了。鼠标停着 = 一句都不写
const PAR_EPS := 0.000002

## 设置页那个小格子（384x240）用的密度；桌面全屏用 DENSITY_FULL。
## 小格子里列数照搬 30 的话，一列才 13 像素宽，短横杠糊成一片。
const DENSITY_FULL := 30.0
const DENSITY_SMALL := 16.0

var _mat: ShaderMaterial
## 设置页那个小预览。小号**不跟鼠标**（那一格才 384 宽，视差没意义），
## 所以它连 `_process` 都不开。
var _small := false
var _par := Vector2.ZERO        ## 当前位移（平滑之后）
var _par_to := Vector2.ZERO     ## 目标位移
var _par_sent := Vector2(9.0, 9.0)  ## 上一次真喂进 shader 的值（初值故意取不可能的数）


func _init() -> void:
	color = BASE
	# 背景层，一切鼠标事件都要穿过去 —— 桌面图标和窗口在它上面。
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	material = _mat


## 建出来之后、进树之前调。`small` = 设置页那个小格子。
func setup(small := false) -> void:
	_small = small
	_mat.set_shader_parameter("density", DENSITY_SMALL if small else DENSITY_FULL)
	# 小格子里网格线按比例会显得粗一倍，压淡一点
	_mat.set_shader_parameter("grid_a", 0.035 if small else 0.05)
	# [假设] 小格子提亮四成。全屏那一档是按"别抢窗口的戏"定的，
	# 缩到 384x240 之后同样的亮度只剩几个小点，在设置页里那一格看着像坏的。
	# 提的只是**预览**，桌面上那一张一点没动。
	_mat.set_shader_parameter("gain", 1.4 if small else 1.0)
	_mat.set_shader_parameter("speed", 1.0)


func _ready() -> void:
	resized.connect(_on_resized)
	_on_resized()
	set_process(not _small)


## 宽高比要现算 —— 玩家把窗口拉成别的比例时，列不跟着改就会被拉扁。
func _on_resized() -> void:
	_mat.set_shader_parameter("aspect", size.x / maxf(size.y, 1.0))


## **"看哪儿"和"怎么跟过去"是分开的两句。**
##
## 探针要能钉死视差这件事，而它**不能去挪玩家真实的鼠标指针**
## （`Input.warp_mouse` 动的是真光标）。合成一句的话，探针每调一次
## `_process` 都会被里面那句 `_follow_mouse()` 把瞄点又按真实鼠标改回去，
## 什么都测不成 —— 所以探针关掉 `_process`，自己 `aim()` + `step()`。
func _process(dt: float) -> void:
	_follow_mouse()
	step(dt)


func _follow_mouse() -> void:
	var v := get_viewport_rect().size
	if v.x <= 1.0 or v.y <= 1.0:
		return
	var m := get_viewport().get_mouse_position()
	aim(Vector2(m.x / v.x - 0.5, m.y / v.y - 0.5) * 2.0)


## 把视线瞄到画面上的某一点：`n` 是 -1..1 的归一化坐标（0 = 正中）。
##
## **必须夹到 -1..1。** `get_mouse_position()` 在鼠标跑到窗外时照样返回坐标，
## 而且是**越界的**坐标 —— 探针实测到过 n = 6.6，于是背景挪了 PAR_MAX 的
## 六倍多（一百多像素），而且要好几秒才挪到位。那已经不是"轻微视差"，
## 是整幅背景在滑。这个坑是靠"把 shader 的 speed 改成 0，探针居然还是绿的"
## 抓出来的：当时量到的"画面在动"全是这一下平移。
##
## 取反是因为背景要往鼠标的**反方向**挪才是纵深；同方向挪读起来像背景被推着走。
func aim(n: Vector2) -> void:
	_par_to = -Vector2(clampf(n.x, -1.0, 1.0), clampf(n.y, -1.0, 1.0)) * PAR_MAX


## 往瞄点挪一步，挪动了才喂 uniform。见文件头「每帧的开销」那一段。
func step(dt: float) -> void:
	_par = _par.lerp(_par_to, clampf(dt * PAR_LERP, 0.0, 1.0))
	if _par.distance_squared_to(_par_sent) > PAR_EPS:
		_par_sent = _par
		_mat.set_shader_parameter("par", _par)


## 现在实际喂进 shader 的位移（探针读它）。
func par() -> Vector2:
	return _par
