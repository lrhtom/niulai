extends RefCounted

## 给一台**工位显示器**贴上「这是一块屏幕」的那一层
## （用户令 2026-09-09：「给 3 楼的 wolf 和 2 楼修理室的监控上面添加屏幕效果」）
##
## 着色器和它的取舍在 `2d/fx/screen_crt.gdshader` 的文件头；这里只管**装配**，
## 因为装配有两处容易漏，而且两台机器都得漏一遍：
##
##   1. **要自己补一份 BackBufferCopy。** 两个场景里都已经有别的读屏 Shader
##      （perspective_pan 挂在相机上），而 Godot 只会为**第一个**读屏 Shader
##      自动拷贝后备缓冲。不补的话，这一层读到的是"监控还没升起来"的那一帧
##      —— 屏幕上会糊着一片办公室。整屏拷（COPY_MODE_VIEWPORT），不能只拷
##      这块矩形：着色器是按 SCREEN_UV 取的，矩形外那一圈照样会被读到。
##      同 cam.gd::_build_tear 的那段注释（2026-09-07 用户报过一次）。
##
##   2. **两个都要排在最后。** 子节点顺序就是绘制顺序：拷贝要在内容**之后**
##      （才拷得到内容），滤镜要在拷贝之后。`add_child` 追加到末尾，所以
##      按 copy -> rect 的顺序加就是对的。
##
## ## 为什么代码建、不进场景
##
## 同 cam.gd 的撕裂层、cam.gd/phone.gd 的音效播放器：场景是手摆的，
## 能不碰就不碰（memory/dont-fix-user-placed-transforms）。这一层没有任何
## 需要用眼睛定的参数 —— 矩形是从机身贴图上量出来的常数，写在调用方那儿。
##
## ## 挂在谁底下
##
## 挂在**"亮屏"那个节点**底下，不是机身底下：两台机器都是「滑到位之后才亮屏」
## （`screen.visible = s == S.IN`），挂在那儿就自动跟着灭 —— 收起来的时候
## 是一块黑玻璃，不是一块还在扫描的屏。

const SHADER := preload("res://2d/fx/screen_crt.gdshader")


## `host`：亮屏那个节点（狼那台是 panel/body/screen，云雀是 display_screen）
## `rect`：玻璃在 host 局部坐标里的矩形，从机身贴图上量出来
## `params`：要覆盖的着色器参数，不给就用着色器里的默认值
static func attach(host: CanvasItem, rect: Rect2, params: Dictionary = {},
		nm: String = "crt") -> ColorRect:
	if host == null:
		return null
	# 幂等：场景被重复 _ready（读档回同一屏）时不该叠第二层
	var had := host.get_node_or_null(NodePath(nm)) as ColorRect
	if had != null:
		return had

	var copy := BackBufferCopy.new()
	copy.name = nm + "_copy"
	copy.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	host.add_child(copy)

	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	for k: String in params:
		mat.set_shader_parameter(StringName(k), params[k])

	var r := ColorRect.new()
	r.name = nm
	# **不吃鼠标**：它盖在页签和一堆功能键的地盘上，STOP 的话一个都点不着。
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.position = rect.position
	r.size = rect.size
	r.material = mat
	host.add_child(r)
	return r
