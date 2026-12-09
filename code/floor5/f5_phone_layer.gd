extends CanvasLayer

## 挂在 floor5.tscn 的 `phone_layer` 上 —— **手机自己那一层画布**
##
## ## 为什么手机要单独一层
##
## 门按钮（`hud/doors`）挂在 CanvasLayer 上，而 CanvasLayer 一律画在
## 主画布（layer 0）**上面**。手机原来是 `f5_player` 的子节点，也就是在主画布里
## —— 于是举起手机的时候，琥珀色的门牌连带中文房名**糊在手机屏幕上**，
## 而且 `phone.gd` 那层 `input_block` 也拦不住点击：Godot 挑控件是
## **从高层往低层挑**，layer 1 的按钮比 layer 0 的挡板先拿到鼠标。
## 表现是「点在机身上，人却走掉了」—— 正是 2F 当年写 `input_block` 要防的那件事。
##
## 所以把手机整个搬到 layer 2：比门按钮（1）高、比 HUD（3）低。
##
##   · 画：手机盖住门按钮，按钮被机身边缘**切一半**也正常，是真的 z 序
##   · 点：`input_block` 现在在最高的那一层，机身范围内的点击被它吃掉，
##         机身以外照样点得到门（用户令：举着手机也能走位）
##   · HUD 留在手机上面：权限提示 / 到账提示那行字举着手机也得看得见
##
## ## 这个脚本只干一件事：把原点挪到屏幕正中
##
## 手机原来是相机的子节点，坐标以**屏幕中心**为原点（场景里那个 -818 就是
## 「离中心 818 像素」）。CanvasLayer 的原点默认在**左上角**，直接搬过来
## 手机会跑到屏幕外面去。
##
## **每帧读 `get_visible_rect()` 而不是读 ProjectSettings 的 2560x1600**：
## 工程的拉伸模式是 `canvas_items` + `expand`（见 project.godot），窗口比例
## 跟 16:10 不一样时可见区会**变宽**，中心也就跟着挪。读死那两个数的话，
## 宽屏窗口上手机会往左偏 —— 而且只在那种窗口上偏，平时怎么测都测不出来。

func _ready() -> void:
	_sync()


func _process(_delta: float) -> void:
	_sync()


func _sync() -> void:
	var vp := get_viewport()
	if vp == null:
		return
	# 只在真变了的时候写 —— CanvasLayer 改 offset 会脏掉整层的变换
	var c := vp.get_visible_rect().size * 0.5
	if not offset.is_equal_approx(c):
		offset = c
