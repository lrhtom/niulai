extends Control

## 数据准备那关下面那五个**分类框**之一。挂在场景里的 `bins/b0..b4` 上。
##
## `kind` 由 game_data.gd 在 `_ready` 之后写进来，**不写在 .tscn 里** ——
## .tscn 里脚本定义的属性必须排在 `script =` 后面，排错了 Godot 会静默丢掉
## （这工程翻过一次车，见 gen_wolf_fix_scene.verify）。运行时赋值没有这个坑。
##
## `mouse_filter` 必须是 STOP 或 PASS：IGNORE 的 Control **收不到拖放回调**，
## 表现是"拖过去松手，牌弹回原处"，而且不报任何错。

var kind := ""
var host: Node                    ## game_data.gd


## 收不收这张牌。返回 false 时鼠标是"禁止"光标，玩家当场就知道塞不进去。
func _can_drop_data(_at: Vector2, data: Variant) -> bool:
	if host == null or not (data is Dictionary):
		return false
	if String(data.get("kind", "")) != kind:
		return false
	return int(host.call("bin_count", kind)) < int(host.call("need"))


func _drop_data(_at: Vector2, data: Variant) -> void:
	if host == null or not (data is Dictionary):
		return
	host.call("accept", data.get("card"), kind)
