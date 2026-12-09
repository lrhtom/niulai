extends Object

## 开场「从黑里淡出来」—— 一行就能给任何场景根加上（用户令 2026-09-02）
##
##     const SCENE_FADE := preload("res://code/scene_fade.gd")
##     func _ready() -> void:
##         SCENE_FADE.play(self)
##
## 用在：
##   · `code/you_win_demo.gd`   撑到 6 点的通关屏
##   · `code/floor2/mission.gd` 2F 维修室（fix_room.tscn 的根）
##
## 2F 走廊（floor2.tscn）**没用这个** —— walk.gd 早就有一块自己的 `_fade`
## （换房间要用），再挂一层是多余的，那边直接把那块的初始 alpha 设成 1。
##
## ## 为什么是 CanvasLayer 而不是直接挂一个 ColorRect
##
## 这几个场景的相机会平移（2F 走廊转头、维修室的待机飘移）。挂在场景树里的
## 普通 CanvasItem 会跟着相机的变换一起走，转个头黑幕边上就露白。
## CanvasLayer 不吃相机变换，坐标就是屏幕坐标。
##
## ## 挂在**场景根**底下，不是 `get_tree().root`
##
## 挂 tree root 上的话，淡到一半玩家触发了换场景（比如维修室里被蛇摸死），
## `change_scene_to_file` 只释放 current_scene，这一层会留下来盖住下一屏 ——
## code/floor2/snack.gd 和 days_off.gd 的跳杀/黑幕就踩过这个坑，
## 那两处最后是靠手动 `queue_free()` 补的。挂场景根底下就不用记这件事。
##
## ## 淡完自己收掉
##
## 留着一个全屏 Control 只会给后面的人添麻烦（它 STOP 的时候吃鼠标，
## IGNORE 的时候又白占一层）。用完就 `queue_free()`，场景里干干净净。

const DEFAULT_SECS := 0.7
## 回标题屏用多久。**3.0 是这个游戏定死的档**：settings / staff / start
## 三处的 LEAVE_FADE 都是 3.0，标题屏那边 `black_out(3.0)` 也是 3.0，
## 一出一进正好接成一段完整的黑。改这儿记得那几处一起改。
const DEFAULT_OUT_SECS := 3.0
const LAYER := 80        ## 压在场景内容之上；跳杀是 90，比它低一档


## 给 `root` 盖一层黑，然后在 `secs` 秒里淡开。
##
## `secs <= 0` 直接不做（给"这一次不要淡入"留个口子，不用在调用方写 if）。
static func play(root: Node, secs := DEFAULT_SECS) -> void:
	if root == null or secs <= 0.0:
		return
	var lay := CanvasLayer.new()
	lay.name = "scene_fade_in"
	lay.layer = LAYER
	var rect := ColorRect.new()
	rect.color = Color(0, 0, 0, 1)
	# **淡的过程中吃掉鼠标**：这一秒画面还是黑的，玩家看不见自己点了什么，
	# 点中了反而是意外（同 black_in_out.gd 里那层 input_block 的理由）。
	rect.mouse_filter = Control.MOUSE_FILTER_STOP
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	lay.add_child(rect)
	root.add_child(lay)
	var tw := lay.create_tween()
	tw.tween_property(rect, "color:a", 0.0, secs).set_trans(Tween.TRANS_SINE)
	await tw.finished
	# 场景可能在淡的过程中就被换掉了（比如维修室里当场被摸死）——
	# 那时候 lay 已经跟着场景一起释放了，再 queue_free 就是在已释放的实例上调。
	if is_instance_valid(lay):
		lay.queue_free()


## 反过来：盖一层黑上去，**淡到全黑为止**。给身上没有 black_in_out 节点的
## 场景用（结算屏那几块）。
##
##     await SCENE_FADE.play_out(self)
##     get_tree().change_scene_to_file("res://start.tscn")
##
## ## 这一层**不自己收**
##
## 收了画面就又亮回来了。它挂在场景根底下，调用方紧接着换场景时会连同
## 整棵场景一起被释放 —— 所以**调用方必须换场景**，不换的话屏幕就一直黑着。
## （反过来说也正因为挂在场景根上，它不会像 snack.gd 那层跳杀一样活过换场景。）
static func play_out(root: Node, secs := DEFAULT_OUT_SECS) -> void:
	if root == null:
		return
	var lay := CanvasLayer.new()
	lay.name = "scene_fade_out"
	lay.layer = LAYER
	var rect := ColorRect.new()
	rect.color = Color(0, 0, 0, 0)
	# 从盖上去那一刻就吃掉鼠标：这几秒里玩家看着画面在变黑，
	# 再点中点什么（比如又点一次 MAIN MENU）纯属意外。
	rect.mouse_filter = Control.MOUSE_FILTER_STOP
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	lay.add_child(rect)
	root.add_child(lay)
	if secs <= 0.0:
		rect.color = Color(0, 0, 0, 1)
		return
	var tw := lay.create_tween()
	tw.tween_property(rect, "color:a", 1.0, secs).set_trans(Tween.TRANS_SINE)
	await tw.finished
