extends ColorRect

## 挂在 Camera2D 的第一个可见子节点上：它随相机抵消世界位移，始终铺满屏幕。
## 不能只在场景里写死 2560x1600 —— 项目使用 expand，宽屏会得到更宽的逻辑视口。


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	get_viewport().size_changed.connect(_fit_viewport)
	_fit_viewport()


func _fit_viewport() -> void:
	var viewport_size := get_viewport().get_visible_rect().size
	position = -viewport_size * 0.5
	size = viewport_size
