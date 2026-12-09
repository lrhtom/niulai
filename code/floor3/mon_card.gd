extends Control

## 数据准备那关里的一张**牌**。运行时由 game_data.gd 建出来。
##
## 结构（顺序就是画的顺序）：
##
##   bg   ColorRect      随机色的底板 —— "样式随机"里看得最清楚的那一半
##   img  TextureRect    玩具头像
##   x    TextureButton  左上角的「丢掉」
##
## ## 为什么根节点是 Control 不是 TextureRect
##
## 第一版是 TextureRect 直接当牌。加了随机底板之后不行了：Control 的子节点
## **画在父节点上面**，底板做成子节点会盖住头像，做成兄弟节点又不会跟着牌一起被拖。
## 根节点换成空的 Control，底板和头像都当子节点、按顺序摆，两个问题一起没了。
##
## ## 为什么用 Godot 内建的拖放
##
## 内建那套（`_get_drag_data` / `_can_drop_data` / `_drop_data`）**判定归引擎管**：
## 松手时它自己去问鼠标底下的 Control 收不收，不用我维护一张"哪个框在哪儿"的表。
## 自己写的话，框一挪、页一滚、监控一升降，判定就跟画面对不上了 ——
## 而这种错不报错，只表现为"拖进去了但没算"。
##
## ## 拖影必须包一层
##
## `set_drag_preview()` 把给它的 Control **左上角**钉在鼠标上。直接给一张图，
## 鼠标会咬在牌的左上角，看着像捏着牌的一个角在甩。包一层空 Control、
## 把图往左上挪半个身位，鼠标才在牌中间。

var kind := ""                    ## 玩具 key（niulai / cats / wolf / cow / snack）
var tex: Texture2D                ## 头像，拖影要用
var host: Node                    ## game_data.gd，丢弃时回调它


func _get_drag_data(_at: Vector2) -> Variant:
	var wrap := Control.new()
	var ghost := TextureRect.new()
	ghost.texture = tex
	ghost.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ghost.stretch_mode = TextureRect.STRETCH_SCALE
	ghost.size = size
	ghost.position = -size * 0.5          # 鼠标咬在牌中间
	ghost.modulate = Color(1, 1, 1, 0.75)
	wrap.add_child(ghost)
	set_drag_preview(wrap)
	# 字典里同时带 kind 和 card：kind 给 `_can_drop_data` 快速判断收不收，
	# card 给 `_drop_data` 拿去销毁。只带其中一个都要在对面再查一次表。
	return {"kind": kind, "card": self}


## 左上角那个 × ——「丢掉这张」。
##
## **必须有这颗**：分类框满了 4 张之后，同类的牌就再也塞不进去；
## 而「数据收集」要等大框**清空**才能再按（用户令 2026-09-03），
## 不丢掉这些废牌就永远收不到下一批 —— 局面会死在那儿。
func discard() -> void:
	if host and host.has_method(&"drop_card"):
		host.call("drop_card", self)
	else:
		queue_free()
