extends TextureButton

## 挂在 floor3.tscn 的 `world_hud/*` 上 —— 楼层上的**房间标记按钮**
##
## 现在有两颗，同一份脚本：
##
##   ele_home   琥珀 + 上下箭头   回电梯（start.tscn，轿厢停 3F）
##   wfix_btn   红 + 扳手         狼的维修室（wolf_fix.tscn）
##
## 都是「门口拉着挡板、进不去，但点标记能进」—— 挡板和标记是一对，
## 由 `export_f3_meta.py` 的 `VIEWS` 一张表同时决定，不会只剩一半。
##
## ## 为什么它们挂在 `world_hud` 而不是场景根
##
## 3F 整层被 `dark`（CanvasModulate）压黑了，挂在主画布里的按钮也是黑的 ——
## 那就成了"看不见的出口"，玩家得靠回声一点点扫才找得到。
## CanvasLayer 是另一个画布，不吃那层黑，所以这两颗标记一直亮着。
##
## 摸黑关卡里必须有永远看得见的锚点，否则 3588 m² 全靠记路，
## 那不是紧张是烦躁。
##
## ## 位置是**每帧投影**出来的，不是摆死的
##
## 第一版把这层开了 `follow_viewport_enabled`，坐标直接用世界坐标 —— 简单，
## 但相机 zoom 一改（现在是 3）按钮就跟着放大，字号还得除以 zoom 才不溢出，
## 小到渲不出字形。
##
## 现在这层是**纯屏幕空间**，每帧用画布变换把房间的世界坐标投到屏幕：
##
##     屏幕坐标 = get_canvas_transform() * 世界坐标
##
## 好处是按钮和字幕的像素尺寸跟 zoom 彻底无关 —— 以后再调 zoom 不用回来动它。
##
## ## 切场景怎么带参数
##
## `change_scene_to_file()` 带不了参数。回电梯那颗要让 start.tscn 知道
## "人是从 3F 回来的"，走的是 `Global.board_from`（autoload，活得比场景久）：
## start.gd 的 `_board()` 读到非空就把人放进轿厢，**读完立刻置空**。
## 2F 的电梯箭头走的是同一条路。

## 黑屏淡入用多久（秒）。跟 2F 的 walk.gd::FADE_OUT 同一档，
## 楼层之间来回走的节奏才一致。
const FADE := 0.42

## **按下这颗键时的门声**（用户令 2026-09-04：「进入狼的维修室」指的是
## 按下按钮那一刻）。按 target_scene 查表，查不到就不响。
##
## 只有狼的维修室有：那是一扇真的门，跟值班室的门、2F 下班共用同一段
## （cam_doors_and_light_contorl.gd 的 S_DOOR_CLOSE）—— 同一栋楼里同一种门
## 该是同一个声。回电梯那颗**不响** —— 电梯自己有整套按键 / 运行 / 开门声
## （elevator.gd），这儿再补一声只会跟它打架。
##
## **写成表不写成 @export**：floor3.tscn 是 export_f3_meta.py 生成的
## （见文件头那段 VIEWS），往场景里加一个导出属性，下次重新生成就没了。
const ENTER_SFX := {
	"res://floor_scene/f3/wolf_fix.tscn":
			preload("res://audio/sfx/door_close.mp3"),
}

## 这间屋在楼层里的世界坐标（生成器从 floor3.json 填进来的）。
@export var world_pos := Vector2.ZERO
## 点下去切到哪个场景。空 = 只是个标记，点了不动（编辑器里能看出没接）。
@export var target_scene := ""
## 切场景前把 `Global.board_from` 设成这一层的代号。**只有回电梯那颗要**，
## 别的填空 —— 乱设会让下次从标题屏开局也被塞进电梯。
@export var board_floor := ""
## 按钮底下那行字的 i18n key。
@export var cap_key := ""
## 字幕字号和颜色。跟按钮尺寸一样是**屏幕像素**，不受 zoom 影响。
@export var cap_font_size := 14
@export var cap_color := Color(0.910, 0.659, 0.361)

@onready var cap: Label = $cap

var _busy := false


func _ready() -> void:
	pressed.connect(_on_pressed)
	I18n.locale_changed.connect(_on_locale)
	_on_locale("")
	if target_scene.is_empty():
		push_warning("f3_room_btn: %s 没填 target_scene，点了不会动" % name)


func _exit_tree() -> void:
	if I18n.locale_changed.is_connected(_on_locale):
		I18n.locale_changed.disconnect(_on_locale)


## 按钮上的字走 Label + tr()，**不烤进贴图**（memory/ui-text-label-i18n）。
## 字体和字号是配对档，必须一起换。
func _on_locale(_code: String) -> void:
	if cap == null or cap_key.is_empty():
		return
	cap.text = tr(cap_key)
	I18n.apply_font(cap, cap_font_size)
	cap.add_theme_color_override("font_color", cap_color)


## 把这间屋的世界坐标投到屏幕上。**每帧算** —— 相机一直跟着人动，
## 缓存下来就会慢一帧，读起来像标记在抖。
func _process(_delta: float) -> void:
	var vp := get_viewport()
	if vp == null:
		return
	position = vp.get_canvas_transform() * world_pos - size * 0.5


func _on_pressed() -> void:
	if _busy or target_scene.is_empty():
		return
	_busy = true
	# 黑幕**代码建**：它盖满整屏、只活 0.42 秒，摆进场景只会碍事
	# （编辑器里永远挡着一整块）。同 walk.gd 的做法。
	var fade := ColorRect.new()
	fade.color = Color(0, 0, 0, 0)
	fade.mouse_filter = Control.MOUSE_FILTER_STOP
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	var lay := CanvasLayer.new()
	lay.layer = 128                 # 压在所有东西上面，包括手机
	lay.add_child(fade)
	# **挂 current_scene 不挂 root** —— change_scene_to_file 只释放 current_scene，
	# 挂 root 的话这块黑幕切完场景还盖在上面，整个屏幕永远是黑的（实测翻过车）
	var cs := get_tree().current_scene
	(cs if cs != null else get_parent()).add_child(lay)

	# 门声跟淡黑**同时起步**：按下去就该听见门在动，不是黑完了才响。
	# 播放器挂在黑幕那一层底下 —— 它跟着 current_scene 一起被换场景释放，
	# 而下面那个 await 保证释放的时候声音已经放完了。
	var sfx: AudioStreamPlayer = null
	var st: AudioStream = ENTER_SFX.get(target_scene)
	if st != null:
		sfx = AudioStreamPlayer.new()
		sfx.name = "enter_sfx"
		sfx.stream = st
		lay.add_child(sfx)
		sfx.play()

	var tw := create_tween()
	tw.tween_property(fade, "color:a", 1.0, FADE).set_trans(Tween.TRANS_SINE)
	await tw.finished
	if not is_inside_tree():
		return
	# **黑完了还要等门声放完再切**。素材 0.55 秒 > FADE 的 0.42，不等的话
	# 换场景会把门拦腰掐断，听着像门卡住了。等的这一小段屏幕已经全黑，
	# 什么都不耽误 —— 而且"全黑里门咔哒一声关上"正好接下一屏的淡入。
	#
	# **不能整体调大 FADE 去凑**：那颗回电梯的键共用这个常量，
	# 它没有门声，跟着变慢纯属白等。
	if sfx != null and sfx.playing:
		await sfx.finished
		if not is_inside_tree():
			return
	if not board_floor.is_empty():
		Global.board_from = board_floor
	print("[f3] %s -> %s%s" % [name, target_scene,
			("（轿厢停 %s）" % board_floor) if not board_floor.is_empty() else ""])
	# 兼职进门前先过一页帮助（用户令 2026-09-06）。见 Global.HELP_PRE。
	get_tree().change_scene_to_file(Global.help_pre_for(target_scene))
