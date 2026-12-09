extends Control

## agent boss 战 —— **监控平板**：房间画面 + 地图（机位按钮长在地图上）+ 准星 + hack / 命令面板
##
## 用户令 2026-09-11：
##
##     「玩家可以在监控里面点击玩具(必须翻到玩具所在页面)去按照最短路线进攻 boss
##       或者走到其他房间(地图也会显示玩具路径)」
##     「监控有一个准星 平时跟着鼠标 如果监控里面有玩具 就直接高速移动到玩具身上
##       然后显示 hack 按钮(这个玩具必须是没有被玩具控制的才可以 hack)」
##     「每秒可以查看的监控按钮也不一样」
##
## 由 `boss_fight._build_ui()` 代码建、挂在 layer 10。**规则不在这儿**，全问 `fight`。
##
## ## 举起 / 放下
##
## 抄正片 `code/cam.gd` 那套：屏幕底边两条横条**悬停**触发（同一批贴图 `tab_raise/lower`），
## 有"武装"那一步（刚翻完鼠标还压在条上就先不认，等它离开）；平板框借 `2d/ui/monitor/frame.png`，
## 摆位和缩放跟 main.tscn 一样（1.885），所以屏幕那块矩形也一样：`SCREEN`。
##
## ## 屏幕里什么在哪（屏幕局部坐标，2256x1140）
##
##     整块         这一间屋自己的渲染图（72 张一间一张，`boss_world.room_img()`）+ 很淡的字流
##     左半下方     这间屋里的玩偶：**全身像**一排站着，最多六个（`SLOT_*` / `FEET_Y`）
##                  （用户令 2026-09-11「并且玩具会在监控里面显示全身」；图是角色表那套 Blender 立绘）
##                  agent 核心（乱码牛来）在上方正中（`BOSS_AT`）
##     右侧竖条     地图（`MAP_RECT`）：**跟其他楼层一样的线稿平面图 + 机位按钮**（用户令 2026-09-11
##                  「地图显示应该类似于其他楼层的地图显示」「也就是有线条的空间图像覆盖+按钮」）。
##                  一个人格 = 5x5 格上随机长出来的 16~20 间；5 点之后是一张 8x8 上的 50~55 间大图、每 10 秒整张换
##                  （用户令 2026-09-11 深夜「改为5点之间每10秒变化50-55房间的地图 而不是全部合体」）。
##                  每间屋一颗 CAM 式按钮，点它切机位；坏掉的机位按钮灰 + 斜杠（照样点得动，得翻过去修）
##     右上         「云雀回声系统」键（地图左边）
##
## ## 地图的画法照 `art/svg/gen_map.py`（值班室平板那张 B1 图）
##
## 那几张图是 PIL 烤出来的，这一张是**每局随机的**，烤不了，所以在 `_draw_map` 里现画，
## 但**配色、线宽、记号一律抄那边**：
##     外墙      亮青 (168,218,222)，粗一档（落地 4px）
##     隔墙      青蓝 (150,205,210)，细一档（2px）；两间之间有路 = 墙正中开一个门洞，洞口两边一截门垛
##     值班室    锈红，正中「你在这」环 + 点（整张图只有这一处用锈红）
##     三条通道  出口屋底墙开洞，两道平行线一路下到值班室；左右两条画门（关着 = 琥珀粗杠），走廊没有门
##     图纸标记  右上间数、右下指北针、左下比例尺 —— 纯 ASCII，不走 tr()。
##               **不印 P1..P6 / P1-6**（用户令「并且不显示p几字样」「p几字样一直都不显示」—— 左上那个楼层号和合体时
##               每张小图的抬头一起删了）
## 按钮照平板那套 CAM 按钮：深底 + 左边一道色条，平时青、悬停亮、正在看绿、坏了灰 + 斜杠。
##     准星         没玩偶时跟着鼠标；屋里有玩偶就以 `LOCK_MOVE` 飞到最近那只身上、外面套一圈
##     面板         咬着谁就在它脚下：名字 + 状态；不是你的 -> HACK；是你的 -> 进攻 / 移动 / 堵左 / 堵右 / 堵走廊
##                  （**翻在核心那间时这五颗不出**，用户令 2026-09-12）
##
## ## 坏掉的机位（用户令 2026-09-11「摄像头碰坏改为直接永久碰坏 玩家可以点击修复按钮 … 修复是瞬间修复」
## ##            「无信号是直接整个画面黑了+无信号」「如果当前监控被封显示no single」）
##
## 规则在 `fight._break_tick()`：隔一阵坏一台，坏了一直坏着。翻到一台坏的 = **画面整个黑掉**（屋、字流、核心、玩偶
## 全盖住；地图不盖，不然切不走），正中一块大字「NO SIGNAL / 无信号」，底下一颗「修复」，点一下当场好。
## 左上照旧写这是哪间。地图上坏的机位按钮灰 + 斜杠，但**照样点得动**（得翻过去才修得了）。
## 坏掉那一台上的玩偶看不见，所以准星咬不上、hack 不了。
## （`2d/ui/monitor/no_signal.png` 那张是把字烤进图里的，不用 —— 界面字一律 Label + tr()。）
##
## ## 云雀回声（用户令 2026-09-11「玩家想看到全部玩家位置要开云雀回声系统」）
##
## ## 代码控制（用户令 2026-09-11「… 并且会有房间红起来代表即将感染」）
##
## 下一波要被代码控制的那几间，离到点 3 秒红起来：地图上那几格红着一呼一吸（三个口子每一波必定一起感染，也一起红），
## 翻到其中一间整个画面泛红；
## 到点那几格红闪一下灭掉（规则在 `fight._infect_tick()`）。
##
## ## 电 / 用电（用户令 2026-09-11「将电力和电力使用数据放监控里面」）
##
## 抬头左上那条挪进来了：屏幕左上房号底下「电力 N」+ 一条电量 + 「用电」一排格子（底耗 1 + 每扇关着的门 2，
## 看监控不耗电）。**只在举着平板的时候看得到**。
##
## ## 云雀回声
##
## 举着平板的时候按 **S** 也是放一发（用户令「并且里面的云雀探测可以使用s键」「在按钮上面说明」：键上写着 [S]）。
## 平时地图上只画你派出去的玩偶（`fight.always_seen()`：你的 + 你派去堵口子的）。屏幕右上那颗「云雀回声系统」
## 放一发：**放出去那一刻**六只的位置在地图上亮起来、2.6 秒淡掉，从值班室扩出去一圈波；放完 1 秒内键灰着，1 秒之后又能放（那会儿上一发还亮着）。
##
## ## 键盘（全在 `_unhandled_input`：平板举着、没被数码屏蔽封着、局没完才算；按住不放的连发不算）
##
##     S      放云雀                                  「云雀探测可以使用s键」
##     空格   这一台坏了 -> 修复；准星咬着的不是你的 -> 入侵；是你的 -> 进攻 agent
##            （2026-09-11「入侵按钮可以使用空格 并且攻击agent按钮也可以使用空格」「修复也可以使用空格」）
##     W      咬着的是你的 -> 堵走廊                   「点击w可以去守中间」
##
## 三件事**不会同时摆在屏幕上**（坏的机位咬不上玩偶；能入侵的一定不是你的），所以空格不用挑。
## 每颗键上都写着键名（「相关按钮上面要显示可以这么做」「说明即可」，同云雀那颗的 [S]），文案在 ui.csv。
##
## ## 点地图上的玩偶头像（2026-09-11「并且可以直接点击监控地图里面玩偶的图标…控制」「不是拖动是点击」
## ##                     「监控地图 不是监控」）
##
## 每只头像上盖一颗透明按钮（`_icon_btns`，挂在 `_map_fx` 底下 = 压在机位按钮上面）：悬停亮一圈 + 手形指针；
## 点一下 = 翻到它那台 + 准星直接咬上它。之后跟你自己翻过去对准它一样：你的出命令，别人的出入侵。
## 头像跟画出来的是**同一份位置**（`_map_icons()`），点的和看的对得上。
## 正在挑「移动到」哪间的时候点头像 = 点它那间屋；口子上的墙（中立、不动、那儿也没摄像头）不给点。
## [假设] 那一台坏了照样是「无信号」、咬不上（坏摄像头看不见东西这条不破）；修好（空格）那一刻咬上点的那只。

const W := preload("res://code/boss/boss_world.gd")
const SH_CODE := preload("res://2d/boss/codespace.gdshader")
const T_FRAME := preload("res://2d/ui/monitor/frame.png")
## 屋子的图：**一间一张**，72 张都是 Blender 渲的（用户令 2026-09-11「渲染40张房间图片」「如果不够就渲染更多」；
## `art/script/build_boss_room.py` -> `2d/boss/rooms/p<k>_<i>.png`，1280x720）。
## **不 preload**：72 张全常驻是 260 MB 显存。翻到哪间才 load 哪张，留最近 ROOM_CACHE 张。
const ROOM_CACHE := 16
## 字流叠层多透
const OVERLAY_A := 0.28
const T_RAISE_N := preload("res://2d/ui/button/tab_raise_normal.png")
const T_RAISE_H := preload("res://2d/ui/button/tab_raise_hover.png")
const T_LOWER_N := preload("res://2d/ui/button/tab_lower_normal.png")
const T_LOWER_H := preload("res://2d/ui/button/tab_lower_hover.png")
const T_RETICLE := preload("res://2d/dream/hud/reticle.png")
const T_RING := preload("res://2d/dream/hud/ring_outer.png")
## agent 核心的底图：牛来全身抠图（`art/script/gen_boss_core.py` 从跳杀雪碧图裁的），
## **画出来不是这张图** —— 过 `glitch_niulai.gdshader` 打成不停变化的乱码字块
## （用户令 2026-09-11「牛来 agent 形象就是牛来乱码形象」「动态乱码」）
const T_CORE := preload("res://2d/boss/niulai_core.png")
const SH_GLITCH := preload("res://2d/boss/glitch_niulai.gdshader")
## 核心画多高（屏幕局部像素）
const CORE_H := 460.0
const S_FLIP := preload("res://audio/sfx/cam_up_down.ogg")
## 指挥玩偶那五颗键按下去的一声。用户令 2026-09-12 先给的 os_click，同一天改成
## 「玩家对玩偶的操作按钮点击播放改为wire_link.mp3」—— 跟 2F 维修那五关的操作音同一个（fix_tasks/_base.gd）。
## 这条本来就小（SOURCES.md 里免压那一档），原样播
const S_CLICK := preload("res://audio/ui/wire_link.mp3")
const CLICK_DB := 0.0
const S_SWITCH := preload("res://audio/sfx/cam_switch.ogg")
const F_TERM := preload("res://2d/ui/font/term5x7.fnt")

enum S { DOWN, RAISING, UP, LOWERING }

## 16:9（2026-09-14 用户令「将游戏分辨率写死为 1920x1080」「全部元素也按照 1920x1080 重置」）
const VP := Vector2(2560.0, 1440.0)
## 框：1400x820 放大 1.885，中心跟 main.tscn 一样落在 (1279, 787)（值班室平板 720 + POS_UP 67）
const FRAME_K := 1.885
const FRAME_CENTER := Vector2(1279.0, 787.0)
## 屏幕那块（视口坐标，举起来时）：1280x720 x (0.935, 0.84) x 1.885，中心 (1283, 765)
const SCREEN := Rect2(155.0, 195.0, 2256.0, 1140.0)
const POS_UP := 0.0
const POS_DOWN := 1513.0
const T_RAISE := 0.38
const T_LOWER := 0.30
const BAR_K := 1.2

## 地图那一条（屏幕局部）
const MAP_RECT := Rect2(1500.0, 40.0, 720.0, 1060.0)
## 单张图：5x5 格（boss_world.GRID），一格一间屋、132 见方（4x4 那时是 160）
const CELL := 132.0
const MAP_TOP := 96.0
## 屋里那颗机位按钮（「3-17」四个字 21 号点阵字 + 左边色条，112 放得下）
const BTN := Vector2(112.0, 42.0)
## 5 点那张大图：8x8 格（boss_world.BIG_GRID），一格 82 —— 8 x 82 = 656，宽放得进 720、底边 752 在值班室（812）上面
## 留得出通道；按钮只印间号（「55」两个 14 号点阵字）。名字里的 _F 是原来"合体小图"那一套留下来的
const CELL_F := 82.0
const BTN_F := Vector2(66.0, 28.0)
## 大图的线宽缩多少（格子是单张图的 0.62）
const K_F := 0.7
## 值班室：顶墙在哪、多高、左右比出口屋多出多少
const OFFICE_Y := 812.0
const OFFICE_H := 92.0
const OFFICE_PAD := 74.0
## 通道净宽 / 门洞占墙长几成
const PASS_W := 36.0
const DOOR_K := 0.30
## 线宽：照 gen_map 落地尺寸（外墙 4、隔墙 2）；5 点大图乘 K_F
const W_OUT := 4.0
const W_IN := 2.0

## 平面图的配色 —— **抄 art/svg/gen_map.py 那一套**，改要两边一起改
const C_WALL := Color(168.0 / 255.0, 218.0 / 255.0, 222.0 / 255.0)
const C_WALL_IN := Color(150.0 / 255.0, 205.0 / 255.0, 210.0 / 255.0)
const C_DIM_M := Color(74.0 / 255.0, 104.0 / 255.0, 110.0 / 255.0)
const C_KEY := Color(232.0 / 255.0, 168.0 / 255.0, 92.0 / 255.0)
const C_RED := Color(208.0 / 255.0, 96.0 / 255.0, 74.0 / 255.0)

## 屋里那排全身像（角色表立绘 720x1200，脚底在第 1139 行）
const BODY_H := 430.0
const BODY_FOOT := 1139.0 / 1200.0
const FEET_Y := 950.0
const SLOT_X0 := 210.0
const SLOT_DX := 220.0
const BOSS_AT := Vector2(760.0, 300.0)
## 地图小格子上的头像多大（单张 / 5 点大图）
const ICON := 30.0
const ICON_F := 22.0

## 准星：没玩偶跟鼠标；有玩偶飞过去（用户令「直接高速移动」）
const LOCK_MOVE := 16.0
const FREE_MOVE := 28.0
const RET_K := 0.62
const RING_K := 0.50
const HUD_A := 0.85

const C_INK := Color(0.502, 0.941, 0.847)
const C_INK_DIM := Color(0.360, 0.706, 0.647, 0.9)
const C_AMBER := Color(0.910, 0.659, 0.361)
const C_BOSS := Color(0.95, 0.32, 0.28)
const C_PLAYER := Color(0.55, 0.95, 1.0)
const C_GREY := Color(0.62, 0.66, 0.68)
const C_LOCK := Color(2.10, 1.05, 0.40, 1.0)
const C_PANEL := Color(0.02, 0.05, 0.06, 0.78)
const SZ_TXT := 21
const SZ_ROOM := 28
## 没信号那块大字（英文 term5x7@112 <-> 中文 cjk@192，同一档）
const SZ_NOSIG := 112

var fight: Node
var _state: S = S.DOWN
var _tablet: Control
var _frame: TextureRect
var _screen: Control
var _room: TextureRect
var _view: ColorRect
var _mat: ShaderMaterial
var _core: TextureRect
var _core_mat: ShaderMaterial
var _toylayer: Control
var _black: ColorRect                  ## 坏掉的机位：整个画面黑掉
var _map: Control
## 地图上**压在按钮上面**的那一层：玩偶小头像 / 核心 / 路 / 高亮。房间按钮是 `_map` 的子节点，
## 画在 `_map._draw` 之上 —— 标记画在 `_map` 自己身上会被按钮盖住（2026-09-11 第一版核心那颗菱形就不见了）。
var _map_fx: Control
var _panel: Control
var _name_lbl: Label
var _side_lbl: Label
var _hack_btn: Button
var _cmd: HBoxContainer
var _cmd_btns := {}             ## "attack"/"move"/"L"/"R"/"M" -> Button
var _room_lbl: Label
var _nosig: Label                      ## 坏掉的机位：黑底正中那块大字「无信号」
var _warn_wash: ColorRect              ## 这一间马上要被代码控制：整个画面泛红
var _power_lbl: Label                  ## 电力 N
var _usage_lbl: Label                  ## 用电
var _pw: Control                       ## 电量条 + 用电格子画在这上面
var _pw_bar := Rect2()
var _use_at := Vector2.ZERO
var _repair_btn: Button                ## 坏掉的机位：「修复」
var _echo_btn: Button                  ## 云雀回声系统
var _mark_rooms: Label                 ## 右上间数
var _mark_n: Label                     ## 指北针底下的 N
var _mark_scale: Label                 ## 比例尺底下的 5 M
var _room_rect := {}                   ## node -> Rect2：这间屋的墙心矩形（地图局部）
var _ap_at := {}                       ## ap -> Vector2：三条通道的中点（口子上的人画这儿）
var _office := Rect2()
var _ring: TextureRect
var _reticle: TextureRect
var _arc: Control
var _bar_raise: TextureButton
var _bar_lower: TextureButton
var _armed := {}
var _tw: Tween
var _sfx: AudioStreamPlayer
var _voices: AudioStreamPlaybackPolyphonic
var _faces: Array[Texture2D] = []
var _bodies: Array[Texture2D] = []
var _room_cache := {}           ## 图路径 -> Texture2D（见 ROOM_CACHE）

var _view_node := 0
var _lock := -1                 ## 准星咬着第几只（-1 = 没有）
var _ret_at := Vector2.ZERO
var _lock_k := 0.0              ## 咬上的程度（放大 / 变金）
var _pick_move := false         ## 按了「移动」，等你在图上点一间
var _hover_room := -1
var _icon_btns: Array[Button] = []  ## 地图上每只玩偶头像那颗透明按钮（下标 = 玩偶号）
var _icon_node := {}            ## 玩偶 -> 它的头像现在画在哪个节点
var _hover_icon := -1
## 点头像点的那只：准星没咬着东西的时候先挑它（翻过去那台正坏着、修好那一刻就咬它）。换机位就清
var _icon_pick := -1
var _room_btns := {}            ## node -> Button
var _box := {}                  ## node -> Rect2（屏幕局部）

var _layout_key := ""
var _t := 0.0
var _sb := {}                   ## 按钮样式缓存


func _ready() -> void:
	position = Vector2.ZERO
	size = VP
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for d in W.TOYS:
		_faces.append(load(String(d["face"])) as Texture2D)
		_bodies.append(load(String(d["body"])) as Texture2D)
	_sfx = AudioStreamPlayer.new()
	_sfx.name = "sfx"
	var poly := AudioStreamPolyphonic.new()
	poly.polyphony = 4
	_sfx.stream = poly
	add_child(_sfx)
	_sfx.play()
	_voices = _sfx.get_stream_playback() as AudioStreamPlaybackPolyphonic
	_build_styles()
	_build_tablet()
	_build_bars()
	if fight != null:
		_view_node = int(fight.get("boss_room"))
		fight.connect("persona_switched", _on_persona)
	I18n.locale_changed.connect(_on_locale)
	_on_locale("")
	_enter(S.DOWN)


func _exit_tree() -> void:
	if I18n.locale_changed.is_connected(_on_locale):
		I18n.locale_changed.disconnect(_on_locale)


func _play(st: AudioStream, db := 0.0) -> void:
	if _voices != null:
		_voices.play_stream(st, 0.0, db)


# ============================================================================
#  建
# ============================================================================
func _sbox(bg: Color, border: Color, w := 2) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(w)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 10.0
	sb.content_margin_right = 10.0
	sb.content_margin_top = 4.0
	sb.content_margin_bottom = 4.0
	return sb


func _build_styles() -> void:
	# 机位按钮：照平板那套 CAM 按钮（深底 + 左边一道色条）。人格图一套、5 点大图的小格子一套
	for f in [false, true]:
		var sf := "_f" if f else ""
		_sb["room_n" + sf] = _cam_sb(Color8(14, 28, 36, 240), Color8(52, 112, 112), f)
		_sb["room_h" + sf] = _cam_sb(Color8(20, 44, 52, 250), Color8(120, 210, 205), f)
		_sb["room_on" + sf] = _cam_sb(Color8(18, 48, 40, 250), Color8(120, 205, 120), f)
		_sb["room_off" + sf] = _cam_sb(Color8(24, 26, 28, 230), Color8(66, 70, 72), f)
	_sb["hack_n"] = _sbox(Color(0.10, 0.08, 0.02, 0.92), C_AMBER, 3)
	_sb["hack_h"] = _sbox(Color(0.30, 0.22, 0.08, 0.98), Color(1.0, 0.86, 0.60), 3)
	_sb["cmd_n"] = _sbox(Color(0.02, 0.08, 0.10, 0.92), C_PLAYER, 2)
	_sb["cmd_h"] = _sbox(Color(0.08, 0.24, 0.30, 0.98), Color(1, 1, 1, 0.9), 3)
	_sb["off"] = _sbox(Color(0.04, 0.05, 0.06, 0.8), Color(0.30, 0.34, 0.36), 2)


func _cam_sb(bg: Color, border: Color, small: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1 if small else 2)
	sb.border_width_left = 3 if small else 6
	sb.set_corner_radius_all(3 if small else 6)
	sb.content_margin_left = 6.0 if small else 14.0
	sb.content_margin_right = 2.0
	sb.content_margin_top = 1.0
	sb.content_margin_bottom = 1.0
	return sb


func _mk_btn(nm: String, n_key: String, h_key: String, col: Color) -> Button:
	var b := Button.new()
	b.name = nm
	b.focus_mode = Control.FOCUS_NONE
	b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_stylebox_override("normal", _sb[n_key])
	b.add_theme_stylebox_override("hover", _sb[h_key])
	b.add_theme_stylebox_override("pressed", _sb[h_key])
	b.add_theme_stylebox_override("focus", _sb[n_key])
	b.add_theme_stylebox_override("disabled", _sb["off"])
	b.add_theme_color_override("font_disabled_color", Color(0.45, 0.48, 0.5))
	b.add_theme_color_override("font_color", col)
	b.add_theme_color_override("font_hover_color", Color(1, 1, 1, 1))
	b.add_theme_color_override("font_pressed_color", Color(1, 1, 1, 1))
	return b


## 地图上的图纸标记：点阵字、固定 ASCII 文本（两种语言一样）
func _mk_mark(nm: String, txt: String, col: Color, sz: int) -> Label:
	var l := Label.new()
	l.name = nm
	l.text = txt
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.add_theme_font_override("font", F_TERM)
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", col)
	_map.add_child(l)
	return l


func _mk_lbl(nm: String, col: Color, parent: Control) -> Label:
	var l := Label.new()
	l.name = nm
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.add_theme_color_override("font_color", col)
	parent.add_child(l)
	return l


func _build_tablet() -> void:
	_tablet = Control.new()
	_tablet.name = "tablet"
	_tablet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tablet.position = Vector2(0.0, POS_DOWN)
	_tablet.size = VP
	add_child(_tablet)

	_frame = TextureRect.new()
	_frame.name = "frame"
	_frame.texture = T_FRAME
	_frame.scale = Vector2(FRAME_K, FRAME_K)
	_frame.position = FRAME_CENTER - T_FRAME.get_size() * FRAME_K * 0.5
	# 举着的时候平板盖住底下的门键：吃掉点击（同 cam.gd 那层 input_block）
	_frame.mouse_filter = Control.MOUSE_FILTER_STOP
	_tablet.add_child(_frame)

	_screen = Control.new()
	_screen.name = "screen"
	_screen.position = SCREEN.position
	_screen.size = SCREEN.size
	_screen.clip_contents = true
	_screen.mouse_filter = Control.MOUSE_FILTER_STOP
	_screen.gui_input.connect(_on_screen_input)
	_tablet.add_child(_screen)

	_room = TextureRect.new()
	_room.name = "room"
	_room.texture = null              # 每帧按正在看的那间现取（_room_tex）
	_room.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_room.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_room.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_room.position = Vector2.ZERO
	_room.size = SCREEN.size
	_screen.add_child(_room)
	_view = ColorRect.new()
	_view.name = "view"
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.position = Vector2.ZERO
	_view.size = SCREEN.size
	_mat = ShaderMaterial.new()
	_mat.shader = SH_CODE
	_mat.set_shader_parameter("density", 52.0)
	_mat.set_shader_parameter("aspect", SCREEN.size.x / SCREEN.size.y)
	_mat.set_shader_parameter("gain", 1.1)
	_mat.set_shader_parameter("speed", 1.3)
	_mat.set_shader_parameter("overlay", 1.0)
	_mat.set_shader_parameter("alpha_mul", OVERLAY_A)
	_view.material = _mat
	_screen.add_child(_view)

	# agent 核心：乱码牛来。排在底之后、玩偶层之前（头顶原来那条血，用户令「监控里面 不需要显示agent血量」删了）
	_core = TextureRect.new()
	_core.name = "core"
	_core.texture = T_CORE
	_core.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ck := CORE_H / float(T_CORE.get_height())
	_core.scale = Vector2(ck, ck)
	_core.pivot_offset = T_CORE.get_size() * 0.5
	_core.position = BOSS_AT - T_CORE.get_size() * 0.5
	_core_mat = ShaderMaterial.new()
	_core_mat.shader = SH_GLITCH
	_core.material = _core_mat
	_core.visible = false
	_screen.add_child(_core)

	_toylayer = Control.new()
	_toylayer.name = "toys"
	_toylayer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toylayer.position = Vector2.ZERO
	_toylayer.size = SCREEN.size
	_toylayer.draw.connect(_draw_toys)
	_screen.add_child(_toylayer)


	# 这一间马上要被代码控制：整个画面泛红（盖在玩偶上面：屋里那几只就是要被策反的）
	_warn_wash = ColorRect.new()
	_warn_wash.name = "infect_warn"
	_warn_wash.color = Color(1.0, 0.12, 0.08, 0.0)
	_warn_wash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_warn_wash.position = Vector2.ZERO
	_warn_wash.size = SCREEN.size
	_warn_wash.visible = false
	_screen.add_child(_warn_wash)
	# 坏掉的机位：整个画面黑掉（用户令「无信号是直接整个画面黑了+无信号」）—— 盖住屋、字流、核心、玩偶；
	# 地图、左上房号、准星排在它后面，不盖
	_black = ColorRect.new()
	_black.name = "black"
	_black.color = Color(0.0, 0.0, 0.0, 1.0)
	_black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_black.position = Vector2.ZERO
	_black.size = SCREEN.size
	_black.visible = false
	_screen.add_child(_black)
	# 黑底正中一块大字「NO SIGNAL / 无信号」+ 底下一颗「修复」（用户令「玩家可以点击修复按钮」「修复是瞬间修复」）。
	# 摆在画面那半边（地图左边）正中
	_nosig = _mk_lbl("no_signal", Color(0.94, 0.96, 0.97), _screen)
	_nosig.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_nosig.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_nosig.visible = false
	_repair_btn = _mk_btn("repair", "hack_n", "hack_h", C_AMBER)
	_repair_btn.pressed.connect(_on_repair)
	_repair_btn.visible = false
	_screen.add_child(_repair_btn)

	_room_lbl = _mk_lbl("room_lbl", C_INK, _screen)
	_room_lbl.position = Vector2(36.0, 24.0)
	# 电 / 用电（用户令「将电力和电力使用数据放监控里面」）：房号底下。排在黑屏后面，坏了的机位上也看得到
	_power_lbl = _mk_lbl("power", C_INK, _screen)
	_usage_lbl = _mk_lbl("usage", C_INK_DIM, _screen)
	_pw = Control.new()
	_pw.name = "power_fx"
	_pw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pw.position = Vector2.ZERO
	_pw.size = SCREEN.size
	_pw.draw.connect(_draw_power)
	_screen.add_child(_pw)

	_map = Control.new()
	_map.name = "map"
	_map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map.position = MAP_RECT.position
	_map.size = MAP_RECT.size
	_map.draw.connect(_draw_map)
	_screen.add_child(_map)
	# 图纸标记：纯 ASCII、两种语言一样，**钉死点阵字、不走 tr()**（同 gen_map 那几张图烤进去的 15 CAM / N / 4 M）。
	# 左上原来的楼层号 P1..P6 / P1-6 不建了（用户令「p几字样一直都不显示」）
	_mark_rooms = _mk_mark("mark_rooms", "", C_DIM_M, 14)
	_mark_rooms.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_mark_rooms.size = Vector2(240.0, 0.0)
	_mark_rooms.position = Vector2(MAP_RECT.size.x - 264.0, 26.0)
	_mark_n = _mk_mark("mark_n", "N", C_DIM_M, 14)
	_mark_scale = _mk_mark("mark_scale", "5 M", C_DIM_M, 14)
	_map_fx = Control.new()
	_map_fx.name = "map_fx"
	_map_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map_fx.position = MAP_RECT.position
	_map_fx.size = MAP_RECT.size
	_map_fx.draw.connect(_draw_map_fx)
	_screen.add_child(_map_fx)
	# 玩偶头像的透明按钮：挂在 _map_fx 底下（排在 _map 的机位按钮后面，点的时候压在它们上面）。
	# 位置每帧跟着头像摆（`_sync_icon_btns`），亮一圈画在 `_draw_map_fx` 里
	var empty := StyleBoxEmpty.new()
	for i in W.TOYS.size():
		var ib := Button.new()
		ib.name = "icon_%d" % i
		ib.flat = true
		ib.focus_mode = Control.FOCUS_NONE
		ib.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		for st: StringName in [&"normal", &"hover", &"pressed", &"focus", &"disabled"]:
			ib.add_theme_stylebox_override(st, empty)
		ib.visible = false
		ib.pressed.connect(_on_icon.bind(i))
		ib.mouse_entered.connect(_on_icon_hover.bind(i, true))
		ib.mouse_exited.connect(_on_icon_hover.bind(i, false))
		_map_fx.add_child(ib)
		_icon_btns.append(ib)

	# 准星那一组
	_ring = TextureRect.new()
	_ring.name = "ring"
	_ring.texture = T_RING
	_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ring.scale = Vector2(RING_K, RING_K)
	_ring.pivot_offset = T_RING.get_size() * 0.5
	_ring.modulate = Color(1, 1, 1, 0.0)
	_screen.add_child(_ring)
	_reticle = TextureRect.new()
	_reticle.name = "reticle"
	_reticle.texture = T_RETICLE
	_reticle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reticle.scale = Vector2(RET_K, RET_K)
	_reticle.pivot_offset = T_RETICLE.get_size() * 0.5
	_reticle.modulate = Color(1, 1, 1, HUD_A)
	_screen.add_child(_reticle)
	_arc = Control.new()
	_arc.name = "arc"
	_arc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_arc.position = Vector2.ZERO
	_arc.size = SCREEN.size
	_arc.draw.connect(_draw_arc)
	_screen.add_child(_arc)

	# 面板：名字 / 状态 / HACK / 五颗命令
	_panel = Control.new()
	_panel.name = "panel"
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.visible = false
	_screen.add_child(_panel)
	_name_lbl = _mk_lbl("name", Color(1, 1, 1, 1), _panel)
	_name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_side_lbl = _mk_lbl("side", C_INK, _panel)
	_side_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hack_btn = _mk_btn("hack", "hack_n", "hack_h", C_AMBER)
	_hack_btn.pressed.connect(_on_hack)
	_panel.add_child(_hack_btn)
	_cmd = HBoxContainer.new()
	_cmd.name = "cmd"
	_cmd.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 键间距 6 不是 10：英文加了 [SPACE] / [W] 之后（用户令「相关按钮上面要显示可以这么做」）
	# 五颗一排 1454 px，比画面那半边（地图左边，1452）多 2 px；字号已经在下限 21 上降不了，只能挤间距
	_cmd.add_theme_constant_override("separation", 6)
	_panel.add_child(_cmd)
	for k in ["attack", "move", "L", "R", "M"]:
		var b := _mk_btn("cmd_" + k, "cmd_n", "cmd_h", C_PLAYER)
		b.pressed.connect(_on_cmd.bind(k))
		_cmd.add_child(b)
		_cmd_btns[k] = b

	# 云雀回声系统（用户令「玩家想看到全部玩家位置要开云雀回声系统」）：屏幕右上、地图左边。摆位每帧按字宽算
	_echo_btn = _mk_btn("echo", "cmd_n", "cmd_h", C_PLAYER)
	_echo_btn.pressed.connect(_on_echo)
	_screen.add_child(_echo_btn)


func _build_bars() -> void:
	_bar_raise = TextureButton.new()
	_bar_raise.name = "tab_raise"
	_bar_raise.texture_normal = T_RAISE_N
	_bar_raise.texture_hover = T_RAISE_H
	_bar_raise.texture_pressed = T_RAISE_H
	_bar_raise.scale = Vector2(BAR_K, BAR_K)
	_bar_raise.position = Vector2((VP.x - T_RAISE_N.get_width() * BAR_K) * 0.5, VP.y - T_RAISE_N.get_height() * BAR_K)
	add_child(_bar_raise)
	_bar_lower = TextureButton.new()
	_bar_lower.name = "tab_lower"
	_bar_lower.texture_normal = T_LOWER_N
	_bar_lower.texture_hover = T_LOWER_H
	_bar_lower.texture_pressed = T_LOWER_H
	_bar_lower.scale = Vector2(BAR_K, BAR_K)
	_bar_lower.position = Vector2((VP.x - T_LOWER_N.get_width() * BAR_K) * 0.5, VP.y - T_LOWER_N.get_height() * BAR_K)
	add_child(_bar_lower)
	for b: TextureButton in [_bar_raise, _bar_lower]:
		# 不拿键盘焦点（同值班室门键）：这两条是悬停触发的，但点一下照样会把焦点拿走 ——
		# 之后空格（= ui_accept）就被它先吃了，「空格入侵 / 空格进攻」整个失灵，还看不出为什么
		b.focus_mode = Control.FOCUS_NONE
		_armed[b] = true
		b.mouse_exited.connect(func() -> void: _armed[b] = true)
	_bar_raise.mouse_entered.connect(_on_bar.bind(true))
	_bar_lower.mouse_entered.connect(_on_bar.bind(false))


func _on_locale(_c: String) -> void:
	I18n.apply_font(_room_lbl, SZ_ROOM)
	_nosig.text = tr("BOSS_NO_SIGNAL")
	I18n.apply_font(_nosig, SZ_NOSIG)
	I18n.apply_font(_power_lbl, SZ_TXT)
	_usage_lbl.text = tr("BOSS_USAGE")
	I18n.apply_font(_usage_lbl, SZ_TXT)
	_repair_btn.text = tr("BOSS_REPAIR")
	I18n.apply_font(_repair_btn, SZ_ROOM)
	_echo_btn.text = tr("BOSS_ECHO")
	I18n.apply_font(_echo_btn, SZ_TXT)
	I18n.apply_font(_name_lbl, SZ_TXT)
	I18n.apply_font(_side_lbl, SZ_TXT)
	_hack_btn.text = tr("BOSS_HACK")
	I18n.apply_font(_hack_btn, SZ_TXT)
	var keys := {"attack": "BOSS_CMD_ATTACK", "move": "BOSS_CMD_MOVE",
			"L": "BOSS_CMD_HOLD_L", "R": "BOSS_CMD_HOLD_R", "M": "BOSS_CMD_HOLD_M"}
	for k in _cmd_btns:
		var b: Button = _cmd_btns[k]
		b.text = tr(keys[k])
		I18n.apply_font(b, SZ_TXT)
	_layout_key = ""             # 字号变了，地图重排


# ============================================================================
#  举 / 放（抄 cam.gd）
# ============================================================================
func is_up() -> bool:
	return _state == S.UP


## 平板完全收着（不在举、不在放、不在举着）。抬头那条 agent 血量只在这时候画
func is_down() -> bool:
	return _state == S.DOWN


func view_node() -> int:
	return _view_node


func force_down() -> void:
	if _state == S.UP or _state == S.RAISING:
		_move(S.LOWERING, POS_DOWN, T_LOWER, Tween.TRANS_CUBIC, Tween.EASE_IN, S.DOWN)


func _on_bar(up: bool) -> void:
	var b: TextureButton = _bar_raise if up else _bar_lower
	if not _armed.get(b, false):
		return
	flip(up)


func flip(up: bool) -> void:
	if fight != null and bool(fight.get("over")):
		return
	if up and _state == S.DOWN and not (fight != null and bool(fight.get("blackout"))):
		_move(S.RAISING, POS_UP, T_RAISE, Tween.TRANS_BACK, Tween.EASE_OUT, S.UP)
	elif not up and _state == S.UP:
		_move(S.LOWERING, POS_DOWN, T_LOWER, Tween.TRANS_CUBIC, Tween.EASE_IN, S.DOWN)


func _move(during: S, to_y: float, dur: float, trans: Tween.TransitionType,
		eas: Tween.EaseType, done: S) -> void:
	if _tw and _tw.is_valid():
		_tw.kill()
	_enter(during)
	_play(S_FLIP, -4.0)
	_tw = create_tween()
	_tw.tween_property(_tablet, "position:y", to_y, dur).set_trans(trans).set_ease(eas)
	_tw.finished.connect(_enter.bind(done))


func _enter(s: S) -> void:
	_state = s
	_tablet.visible = s != S.DOWN
	_screen.visible = s == S.UP
	if s == S.DOWN:
		_tablet.position.y = POS_DOWN
		_pick_move = false
	elif s == S.UP:
		_tablet.position.y = POS_UP
		_ret_at = _screen.get_local_mouse_position()
	_sync_bars()
	if s == S.DOWN:
		_arm(_bar_raise)
	elif s == S.UP:
		_arm(_bar_lower)


func _sync_bars() -> void:
	var blackout := fight != null and bool(fight.get("blackout"))
	var over := fight != null and bool(fight.get("over"))
	_show(_bar_raise, _state == S.DOWN and not blackout and not over)
	_show(_bar_lower, _state == S.UP)


func _show(b: TextureButton, want: bool) -> void:
	if b == null or b.visible == want:
		return
	b.visible = want
	if want:
		_arm(b)


func _arm(b: TextureButton) -> void:
	_armed[b] = not b.get_global_rect().has_point(b.get_global_mouse_position())


# ============================================================================
#  机位
# ============================================================================
func set_view(n: int) -> void:
	if n == _view_node:
		return
	_view_node = n
	_play(S_SWITCH, -6.0)
	_pick_move = false
	_lock = -1
	_icon_pick = -1


## 换图（换人格 / 5 点换上大图 / 大图每 10 秒重长）：翻着的机位换到新图里同一个下标（跟玩偶搬家同一条规矩）
func _on_persona(shard: int, fused: bool) -> void:
	if not W.active_rooms(fused, shard).has(_view_node):
		_view_node = W.same_slot(_view_node, W.BIG if fused else shard)
	_pick_move = false
	_lock = -1
	_icon_pick = -1


# ============================================================================
#  每帧
# ============================================================================
func _process(dt: float) -> void:
	_t += dt
	_sync_bars()
	if fight == null or _state != S.UP:
		return
	var fused := bool(fight.get("fused"))
	var shard := int(fight.get("shard"))
	if not W.active_rooms(fused, shard).has(_view_node):
		_view_node = W.same_slot(_view_node, W.BIG if fused else shard)
	# ---- 屋子本身：这一间自己的渲染图 + 很淡的字流
	var rt := _room_tex(_view_node)
	if rt != null and _room.texture != rt:
		_room.texture = rt
	_mat.set_shader_parameter("seed", float(_view_node) * 1.37 + 3.0)
	_mat.set_shader_parameter("warp", float(fight.get("warp")) * 0.8)
	_mat.set_shader_parameter("flash", float(fight.get("flash")))
	_mat.set_shader_parameter("accent", W.room_hue(_view_node))
	# 这一台坏了：整个画面黑 + 正中「无信号」+ 底下「修复」
	var jammed := bool(fight.call("is_broken", _view_node))
	_black.visible = jammed
	_nosig.visible = jammed
	_repair_btn.visible = jammed
	if jammed:
		var c := Vector2(MAP_RECT.position.x, SCREEN.size.y) * 0.5
		_nosig.reset_size()
		_nosig.position = (c - _nosig.size * 0.5 - Vector2(0.0, 60.0)).round()
		_repair_btn.reset_size()
		_repair_btn.size.x = maxf(_repair_btn.size.x, 280.0)
		_repair_btn.position = Vector2(c.x - _repair_btn.size.x * 0.5, _nosig.position.y + _nosig.size.y + 36.0).round()
	# 这一间马上要被代码控制：整个画面泛红、一呼一吸（用户令「会有房间红起来代表即将感染」）
	var warned := bool(fight.call("is_infect_warned", _view_node)) and not jammed
	_warn_wash.visible = warned
	if warned:
		_warn_wash.color = Color(1.0, 0.12, 0.08, 0.10 + 0.16 * (0.5 + 0.5 * sin(_t * TAU / 0.6)))
	# 左上照旧写是哪间（坏了也写：你得知道是哪台坏了）
	_room_lbl.text = tr("BOSS_ROOM") % W.room_label(_view_node)
	# 电 / 用电（从抬头挪进来的）：房号底下一行字、一条电量、一行「用电」+ 格子
	var pw := int(ceil(float(fight.get("power"))))
	_power_lbl.text = tr("BOSS_POWER") % pw
	_power_lbl.add_theme_color_override("font_color", C_BOSS if pw <= 20 else (C_AMBER if pw <= 50 else C_INK))
	var py := _room_lbl.position.y + _line_h(_room_lbl) + 10.0
	_power_lbl.position = Vector2(36.0, py)
	py += _line_h(_power_lbl) + 4.0
	_pw_bar = Rect2(36.0, py, 360.0, 12.0)
	py += 12.0 + 12.0
	_usage_lbl.reset_size()
	_usage_lbl.position = Vector2(36.0, py)
	_use_at = Vector2(36.0 + _usage_lbl.size.x + 14.0, py + (_line_h(_usage_lbl) - 22.0) * 0.5)
	_pw.queue_redraw()
	# 云雀键：冷却中灰着
	# 冷却一共 1 秒（用户令 2026-09-12「那就一共冷却时间是1秒」）：这 1 秒里键灰着，1 秒之后又能按
	_echo_btn.disabled = bool(fight.get("over")) or float(fight.get("echo_cd")) > 0.0
	_echo_btn.reset_size()
	_echo_btn.position = Vector2(MAP_RECT.position.x - 36.0 - _echo_btn.size.x, 24.0).round()
	# 核心：翻在它那间才画；剩余时间越少乱码越红、撕得越狠；整块还轻轻抖
	var boss_here := int(fight.get("boss_room")) == _view_node and not jammed
	_core.visible = boss_here
	if boss_here:
		var hp := float(fight.call("hp_frac"))          # 血量 = 离 06:00 还剩几成
		_core_mat.set_shader_parameter("hot_mix", lerpf(0.12, 0.6, 1.0 - hp))
		_core_mat.set_shader_parameter("tear", lerpf(0.5, 1.4, 1.0 - hp))
		_core_mat.set_shader_parameter("rate", lerpf(7.0, 14.0, 1.0 - hp))
		var shake := Vector2(sin(_t * 23.0) * 3.0, cos(_t * 19.0) * 2.0)
		# 正在挨打就颤抖（用户令「如果boss正在被攻击会颤抖」）：在打的玩偶越多抖得越狠
		var n_att := int(fight.call("attackers"))
		if n_att > 0:
			var amp := 10.0 + 6.0 * float(n_att - 1)
			shake += Vector2(randf_range(-amp, amp), randf_range(-amp, amp) * 0.6)
			_core.rotation = randf_range(-0.03, 0.03) * float(n_att)
		else:
			_core.rotation = 0.0
		_core.position = BOSS_AT - T_CORE.get_size() * 0.5 + shake
	# ---- 地图重排（换人格 / 5 点大图重长 / 字号变了才重建按钮）
	var key := "%d|%d|%d" % [shard, 1 if fused else 0, W.gen_id]
	if key != _layout_key:
		_layout_key = key
		_layout_map(fused, shard)
	_sync_room_btns()
	_sync_icon_btns()
	# ---- 准星 + 面板
	_lock_step(dt, jammed)
	_toylayer.queue_redraw()
	_map.queue_redraw()
	_map_fx.queue_redraw()
	_arc.queue_redraw()


## 这间屋的渲染图（现 load，留最近 ROOM_CACHE 张）
func _room_tex(n: int) -> Texture2D:
	var p := W.room_img(n)
	if p.is_empty():
		return null
	if _room_cache.has(p):
		return _room_cache[p]
	if not ResourceLoader.exists(p):
		return null
	if _room_cache.size() >= ROOM_CACHE:
		_room_cache.clear()
	var t := load(p) as Texture2D
	_room_cache[p] = t
	return t


## 屏幕上这一间屋里每只玩偶站哪儿（屏幕局部）：`at` = 身子中间（准星咬这儿），`feet` = 脚底
func _slots() -> Array:
	var out := []
	var here: Array = fight.call("toys_at", _view_node)
	for k in here.size():
		var x := SLOT_X0 + k * SLOT_DX
		out.append({"i": int(here[k]), "at": Vector2(x, FEET_Y - BODY_H * 0.45),
				"feet": Vector2(x, FEET_Y)})
	return out


func _lock_step(dt: float, jammed: bool) -> void:
	var m := _screen.get_local_mouse_position()
	var inside := Rect2(Vector2.ZERO, SCREEN.size).has_point(m)
	var slots := _slots()
	var want := -1
	var goal := m
	if not jammed and not slots.is_empty() and not bool(fight.get("over")):
		# 还咬着的那只还在就不换（免得两只并排时来回跳）；否则挑离鼠标最近的
		var best_d := 1e9
		for s in slots:
			if int(s["i"]) == _lock:
				want = _lock
				goal = s["at"]
				best_d = -1.0
				break
		# 点地图头像点的那只（`_on_icon`）排在"离鼠标最近"前面 —— 鼠标这会儿在地图上，按远近挑会挑错
		if want < 0 and _icon_pick >= 0:
			for s in slots:
				if int(s["i"]) == _icon_pick:
					want = _icon_pick
					goal = s["at"]
					break
		if want < 0:
			for s in slots:
				var d: float = (s["at"] as Vector2).distance_to(m)
				if d < best_d:
					best_d = d
					want = int(s["i"])
					goal = s["at"]
	if want != _lock:
		_lock = want
		_pick_move = false
		if _lock >= 0:
			Global.ui_hover()           # 准星咬上新目标滴一声（同梦境 HUD 那条）
	# **飞过去**：咬着玩偶时快、跟鼠标时更快（用户令「直接高速移动到玩具身上」）
	var rate := LOCK_MOVE if _lock >= 0 else FREE_MOVE
	_ret_at = _ret_at.lerp(goal, clampf(dt * rate, 0.0, 1.0))
	_lock_k = lerpf(_lock_k, 1.0 if _lock >= 0 else 0.0, clampf(dt * 9.0, 0.0, 1.0))
	_reticle.position = _ret_at - T_RETICLE.get_size() * 0.5
	_reticle.scale = Vector2.ONE * RET_K * lerpf(1.0, 1.45, _lock_k)
	_reticle.modulate = Color(1, 1, 1, HUD_A if inside or _lock >= 0 else 0.0).lerp(C_LOCK, _lock_k)
	_ring.position = _ret_at - T_RING.get_size() * 0.5
	_ring.rotation = _t * TAU / 8.0
	_ring.modulate = Color(1, 1, 1, 0.75 * _lock_k)
	_ring.scale = Vector2.ONE * RING_K * lerpf(0.7, 1.0, _lock_k)
	_sync_panel()


## 面板跟着咬着的那只：不是你的 -> HACK；是你的 -> 五颗命令；堵口子 / 休眠的说明状态
func _sync_panel() -> void:
	if _lock < 0:
		_panel.visible = false
		return
	var toys: Array = fight.get("toys")
	var t: Dictionary = toys[_lock]
	_panel.visible = true
	var at := Vector2.ZERO
	for s in _slots():
		if int(s["i"]) == _lock:
			at = s["at"]
	_name_lbl.text = tr(String(W.TOYS[_lock]["name"]))
	_side_lbl.text = tr(String(fight.call("side_key", _lock)))
	var side := int(t["side"])
	var mine := side == 1                  # Side.PLAYER
	var col := C_PLAYER if mine else (C_BOSS if side == 0 else C_GREY)
	_side_lbl.add_theme_color_override("font_color", col)
	var can_hack := bool(fight.call("can_hack", _lock))
	_hack_btn.visible = can_hack
	# **核心那间不出指挥键**（用户令 2026-09-12「并且boss所在位置直接不显示玩偶操作按钮」）：
	# 站在 agent 脚底下的玩偶不听你的。HACK 那颗还在 —— 用户说的是"操作按钮"，入侵是另一颗 [假设]
	var at_boss := int(fight.get("boss_room")) == _view_node
	_cmd.visible = mine and not at_boss
	if int(fight.get("hacking")) == _lock:
		_hack_btn.text = tr("BOSS_HACKING")
	else:
		_hack_btn.text = tr("BOSS_HACK")
	# 排版：名字 / 状态 / 按钮，挂在脚底下，以身子中线为轴居中
	var y := FEET_Y + 14.0
	_name_lbl.size = Vector2(520.0, 0.0)
	_name_lbl.position = Vector2(at.x - 260.0, y)
	y += _line_h(_name_lbl) + 2.0
	_side_lbl.size = Vector2(520.0, 0.0)
	_side_lbl.position = Vector2(at.x - 260.0, y)
	y += _line_h(_side_lbl) + 10.0
	if can_hack:
		_hack_btn.reset_size()
		_hack_btn.size.x = maxf(_hack_btn.size.x, 220.0)
		_hack_btn.position = Vector2(at.x - _hack_btn.size.x * 0.5, y)
	if mine:
		var blocked := {W.AP_L: int(fight.call("blocker_at", W.AP_L)) >= 0,
				W.AP_R: int(fight.call("blocker_at", W.AP_R)) >= 0,
				W.AP_M: int(fight.call("blocker_at", W.AP_M)) >= 0}
		(_cmd_btns["L"] as Button).disabled = bool(blocked[W.AP_L])
		(_cmd_btns["R"] as Button).disabled = bool(blocked[W.AP_R])
		(_cmd_btns["M"] as Button).disabled = bool(blocked[W.AP_M])
		_cmd.reset_size()
		# 命令那一排可能比头像宽得多，靠屏幕左沿对齐、不出屏
		var x := clampf(at.x - _cmd.size.x * 0.5, 24.0, MAP_RECT.position.x - _cmd.size.x - 24.0)
		_cmd.position = Vector2(x, y)


func _line_h(l: Label) -> float:
	var f := l.get_theme_font(&"font")
	if f == null:
		return 32.0
	return f.get_height(l.get_theme_font_size(&"font_size"))


func _on_hack() -> void:
	if _lock >= 0:
		fight.call("hack_start", _lock)


## 电量条 + 用电格子（字是 `_power_lbl` / `_usage_lbl`，摆位在 _process 里按字高算好了）
func _draw_power() -> void:
	if fight == null:
		return
	var pw := clampf(float(fight.get("power")) / 100.0, 0.0, 1.0)
	_pw.draw_rect(_pw_bar, Color(0, 0, 0, 0.7), true)
	_pw.draw_rect(Rect2(_pw_bar.position, Vector2(_pw_bar.size.x * pw, _pw_bar.size.y)),
			C_BOSS if pw <= 0.2 else (C_AMBER if pw <= 0.5 else C_INK), true)
	_pw.draw_rect(_pw_bar, C_INK_DIM, false, 2.0)
	# 用电：一格一格（底耗 1 + 每扇关着的门 2；看监控不耗电），越往后越红
	var u := int(fight.call("usage"))
	for k in int(fight.call("usage_max")):
		var r := Rect2(_use_at + Vector2(float(k) * 32.0, 0.0), Vector2(26.0, 22.0))
		if k < u:
			_pw.draw_rect(r, C_INK if k < 2 else (C_AMBER if k < 4 else C_BOSS), true)
		else:
			_pw.draw_rect(r, Color(0, 0, 0, 0.55), true)
		_pw.draw_rect(r, C_INK_DIM, false, 1.5)


## 「修复」：当场就好（用户令「修复是瞬间修复」）
func _on_repair() -> void:
	fight.call("repair", _view_node)


func _on_echo() -> void:
	fight.call("echo_ping")


## S 键 = 点云雀那颗键（用户令「并且里面的云雀探测可以使用s键」）。只在平板举着的时候算（键就在平板上）；
## 被数码屏蔽封着的时候不算（那时候平板上的键也点不到）。按住不放的连发不算
##
## 空格 = 点准星咬着那只脚底下的那颗键（用户令 2026-09-11「入侵按钮可以使用空格 并且攻击agent按钮
## 也可以使用空格」）：不是你的 -> 「入侵」；是你的 -> 「进攻 agent」。两颗**不会同时在**
## （`_sync_panel`：能入侵的一定不是你的，命令那排只给你的），所以不用挑。
## **只在那颗键真显出来的时候算** —— 准星没咬着 / 面板没亮 = 空格什么都不做，跟鼠标能点到的完全一样。
##
## 跟数码屏蔽不打架：封着的时候空格归屏蔽（`boss_shield._input` 比这里早，当场吃掉），
## 解开的那最后一下也被它吃了，不会顺手再入侵一次。
##
## W 键 = 点「堵走廊」（用户令 2026-09-11「点击w可以去守中间」；中间就是那条没门的走廊）。
## 同样只在那颗键真能点的时候算：咬着的是你的、而且走廊还没人堵（有人堵着那颗是灰的）。
##
## 三个键条件都一样：平板举着、没封、局没完；按住不放的连发不算。
func _unhandled_input(e: InputEvent) -> void:
	var k := e as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	var is_s := k.keycode == KEY_S or k.physical_keycode == KEY_S
	var is_space := k.keycode == KEY_SPACE or k.physical_keycode == KEY_SPACE
	var is_w := k.keycode == KEY_W or k.physical_keycode == KEY_W
	if not is_s and not is_space and not is_w:
		return
	if fight == null or _state != S.UP or bool(fight.get("shielded")) or bool(fight.get("over")):
		return
	if is_s:
		get_viewport().set_input_as_handled()
		_on_echo()
		return
	# 这一台坏了：空格 = 修复（那时候准星咬不上任何一只，面板不会同时在）
	if is_space and _repair_btn.visible:
		get_viewport().set_input_as_handled()
		_on_repair()
		return
	if _lock < 0 or not _panel.visible:
		return
	if is_w:
		if _cmd.visible and not (_cmd_btns["M"] as Button).disabled:
			get_viewport().set_input_as_handled()
			_on_cmd("M")
		return
	if _hack_btn.visible:
		get_viewport().set_input_as_handled()
		_on_hack()
	elif _cmd.visible and not (_cmd_btns["attack"] as Button).disabled:
		get_viewport().set_input_as_handled()
		_on_cmd("attack")


## 五颗指挥键（进攻 / 移动 / 堵左 / 堵右 / 堵走廊）。按下去就响（用户令），成不成都响 [假设]
func _on_cmd(k: String) -> void:
	_play(S_CLICK, CLICK_DB)
	if _lock < 0:
		return
	match k:
		"attack":
			_pick_move = false
			fight.call("cmd_attack", _lock)
		"move":
			_pick_move = true
		"L":
			fight.call("cmd_deploy", _lock, W.AP_L)
		"R":
			fight.call("cmd_deploy", _lock, W.AP_R)
		"M":
			fight.call("cmd_deploy", _lock, W.AP_M)


func _on_screen_input(e: InputEvent) -> void:
	var mb := e as InputEventMouseButton
	if mb == null or not mb.pressed:
		return
	if mb.button_index == MOUSE_BUTTON_RIGHT:
		_pick_move = false


# ============================================================================
#  地图
# ============================================================================
## 一张图的格子左上角（地图局部）：横着居中、顶在 MAP_TOP
func _grid_origin(s: int, fused: bool) -> Vector2:
	var cell := CELL_F if fused else CELL
	return Vector2((MAP_RECT.size.x - W.grid_size(s) * cell) * 0.5, MAP_TOP)


## 排地图：每间屋的墙心矩形、屋里那颗按钮、三条通道、值班室、图纸标记。
## 人格图 5x5 格、一格 132；5 点大图 8x8 格、一格 82。两种排法一样，只是尺寸不同。
func _layout_map(fused: bool, shard: int) -> void:
	_box.clear()
	_room_rect.clear()
	_ap_at.clear()
	var ms := W.BIG if fused else shard
	var cell := CELL_F if fused else CELL
	var btn := BTN_F if fused else BTN
	var rooms: Array[int] = W.active_rooms(fused, shard)
	var o := _grid_origin(ms, fused)
	for n in rooms:
		var p := W.room_pos(n)
		var r := Rect2(o + Vector2(p.x, p.y) * cell, Vector2(cell, cell))
		_room_rect[n] = r
		# 按钮在屋里偏下一点，上沿留一排给玩偶头像
		var c := r.get_center() + Vector2(0.0, cell * 0.10)
		_box[n] = Rect2(c - btn * 0.5, btn)
	var x0 := 1e9
	var x1 := -1e9
	var gy := MAP_TOP + W.grid_size(ms) * cell
	for ap in W.APPROACHES:
		var ex := W.exit_room(ms, ap)
		var rx := (_room_rect[ex] as Rect2).get_center().x
		var ry := (_room_rect[ex] as Rect2).end.y
		_ap_at[ap] = Vector2(rx, (maxf(ry, gy - 40.0) + OFFICE_Y) * 0.5)
		x0 = minf(x0, rx)
		x1 = maxf(x1, rx)
	_office = Rect2(Vector2(x0 - OFFICE_PAD, OFFICE_Y), Vector2(x1 - x0 + OFFICE_PAD * 2.0, OFFICE_H))
	_mark_rooms.text = "%d ROOM" % rooms.size()
	_mark_n.position = Vector2(MAP_RECT.size.x - 58.0, 1004.0)
	_mark_scale.position = Vector2(40.0 + CELL * 0.5, 1016.0)
	# 按钮：多的藏、少的建
	for n in _room_btns:
		(_room_btns[n] as Button).visible = _box.has(n)
	var sf := "_f" if fused else ""
	for n in rooms:
		var b: Button = _room_btns.get(n)
		if b == null:
			b = _mk_btn("room_%d" % n, "room_n", "room_h", C_INK)
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.pressed.connect(_on_room_btn.bind(n))
			b.mouse_entered.connect(_on_room_enter.bind(n))
			b.mouse_exited.connect(_on_room_exit.bind(n))
			_map.add_child(b)
			_room_btns[n] = b
		b.visible = true
		# 房间号是数字，钉死点阵字（两种语言一样）；大图只印间号（`room_label` 对大图本来就只给间号）、字号降一档
		b.text = W.room_label(n)
		b.add_theme_font_override("font", F_TERM)
		b.add_theme_font_size_override("font_size", 14 if fused else 21)
		b.add_theme_stylebox_override("hover", _sb["room_h" + sf])
		b.add_theme_stylebox_override("pressed", _sb["room_h" + sf])
		b.add_theme_stylebox_override("focus", _sb["room_n" + sf])
		b.add_theme_color_override("font_color", Color8(120, 200, 195))
		var r: Rect2 = _box[n]
		b.position = r.position
		b.size = r.size


func _on_room_enter(n: int) -> void:
	_hover_room = n


func _on_room_exit(n: int) -> void:
	if _hover_room == n:
		_hover_room = -1


func _on_room_btn(n: int) -> void:
	if _pick_move and _lock >= 0:
		fight.call("cmd_move", _lock, n)
		_pick_move = false
		return
	set_view(n)


## 点地图上的头像：翻到它那台 + 准星咬上它（用户令见文件头「点地图上的玩偶头像」）
func _on_icon(i: int) -> void:
	var n := int(_icon_node.get(i, -1))
	if not _room_rect.has(n):
		return
	# 正在挑「移动到」哪间：头像画在屋里，点它就是点这间屋
	if _pick_move and _lock >= 0:
		_on_room_btn(n)
		return
	set_view(n)
	_icon_pick = i
	# 它真在这台里、这台也没坏 -> 当场咬上（不等下一帧按鼠标远近去挑）
	if _lock != i and (fight.call("toys_at", n) as Array).has(i) and not bool(fight.call("is_broken", n)):
		_lock = i
		Global.ui_hover()


func _on_icon_hover(i: int, on: bool) -> void:
	if on:
		_hover_icon = i
	elif _hover_icon == i:
		_hover_icon = -1


## 每帧：头像在哪、透明按钮就摆在哪（口子上的墙不给点）
func _sync_icon_btns() -> void:
	var live := {}
	for e in _map_icons():
		if _room_rect.has(int(e[1])):
			live[int(e[0])] = e
	for i in _icon_btns.size():
		var b := _icon_btns[i]
		if live.has(i):
			var r: Rect2 = (live[i][3] as Rect2).grow(4.0)
			b.position = r.position
			b.size = r.size
			b.visible = true
			_icon_node[i] = int(live[i][1])
		else:
			b.visible = false
			_icon_node.erase(i)
			if _hover_icon == i:
				_hover_icon = -1


## 每帧：坏了的灰掉、正在看的那台亮绿（照 CAM 按钮的 normal / active / off 三态）
func _sync_room_btns() -> void:
	var sf := "_f" if bool(fight.get("fused")) else ""
	for n in _room_btns:
		var b: Button = _room_btns[n]
		if not b.visible:
			continue
		# 坏了的灰 + 斜杠，但**照样点得动**：「修复」在那一台的画面上，得翻过去才修得了
		var jammed := bool(fight.call("is_broken", n))
		if jammed and not _pick_move:
			b.add_theme_stylebox_override("normal", _sb["room_off" + sf])
			b.add_theme_color_override("font_color", Color8(170, 176, 178) if n == _view_node else Color8(95, 100, 102))
		elif n == _view_node:
			b.add_theme_stylebox_override("normal", _sb["room_on" + sf])
			b.add_theme_color_override("font_color", Color8(200, 245, 200))
		else:
			b.add_theme_stylebox_override("normal", _sb["room_n" + sf])
			b.add_theme_color_override("font_color", Color8(120, 200, 195))


## 一间屋 / 一个口子在地图上的中心点（路就是把这些点连起来）
func _center(n: int) -> Vector2:
	if _room_rect.has(n):
		return (_room_rect[n] as Rect2).get_center()
	if _ap_at.has(n):
		return _ap_at[n]
	return Vector2.ZERO


func _side_col(t: Dictionary) -> Color:
	match int(t["side"]):
		0: return C_BOSS
		1: return C_PLAYER
	return C_GREY


## 同一张图里 (p + d) 那一格是哪间屋（没有 = -1）
func _room_at(s: int, p: Vector2i) -> int:
	for i in W.room_count(s):
		var n := W.nid(s, i)
		if W.room_pos(n) == p:
			return n
	return -1


## 画一段墙，`gap` 为真就在正中开一个门洞（两边各一截门垛）
func _wall(m: Control, a: Vector2, b: Vector2, col: Color, w: float, gap: bool, gap_w: float) -> void:
	if not gap:
		m.draw_line(a, b, col, w)
		return
	var mid := (a + b) * 0.5
	var dir := (b - a).normalized()
	var h := gap_w * 0.5
	var g0 := mid - dir * h
	var g1 := mid + dir * h
	m.draw_line(a, g0, col, w)
	m.draw_line(g1, b, col, w)
	var nrm := Vector2(-dir.y, dir.x) * (w * 1.8)
	m.draw_line(g0 - nrm, g0 + nrm, col, maxf(1.0, w * 0.75))
	m.draw_line(g1 - nrm, g1 + nrm, col, maxf(1.0, w * 0.75))


## 地图底层：线稿平面图（照 art/svg/gen_map.py 的画法，见文件头）
func _draw_map() -> void:
	# **还没排过版就不画**：平板刚翻上来那一帧，`_map` 因为变可见先要一次重画，
	# 那时 `_process` 还没跑到 `_layout_map`，`_ap_at` 是空的
	if fight == null or _room_rect.is_empty() or _ap_at.size() < 3:
		return
	var fused := bool(fight.get("fused"))
	var shard := int(fight.get("shard"))
	var m := _map
	var k := K_F if fused else 1.0
	var cell := CELL_F if fused else CELL
	var gap_w := cell * DOOR_K
	# ---- 很淡的一层底：线稿是**盖在屋子画面上**的（同平板那张 B1 图），只压暗一点让线读得出来
	m.draw_rect(Rect2(Vector2.ZERO, MAP_RECT.size), Color(0.01, 0.03, 0.035, 0.30), true)
	# ---- 每间屋四面墙：跟别的屋共用的是隔墙（只画一次），外面没屋的是外墙
	var dirs: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
	for n in _room_rect:
		var sh := W.shard_of(n)
		var p := W.room_pos(n)
		var r: Rect2 = _room_rect[n]
		var corners := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
		var ex_ap := W.approach_of(n)
		for di in 4:
			var d := dirs[di]
			var nb := _room_at(sh, p + d)
			if nb >= 0 and nb < n:
				continue                                # 共用的那面墙，编号小的那间已经画过
			var a: Vector2 = corners[di]
			var b: Vector2 = corners[(di + 1) % 4]
			if nb >= 0:
				var linked := W.neighbors(n, fused, shard).has(nb)
				_wall(m, a, b, C_WALL_IN, W_IN * k, linked, gap_w)
			else:
				# 出口屋底墙：通道从这儿下去（开一个通道那么宽的洞）
				var open := d == Vector2i(0, 1) and ex_ap >= 0
				_wall(m, a, b, C_WALL, W_OUT * k, open, PASS_W if open else gap_w)
	# ---- 屋子正中一个青蓝小圈 = 这间屋的摄像机（照 gen_map 的 draw_room_dots；大半被按钮盖住）
	for n in _room_rect:
		m.draw_arc((_room_rect[n] as Rect2).get_center(), 6.0 * k + 2.0, 0.0, TAU, 20, C_WALL_IN, W_IN * k)
	# ---- 三条通道 + 值班室
	_draw_passages(m, fused, shard)


## 三条通道一路下到值班室。左右两条画门，走廊没有门（用户令「2 个门和中间一个空走廊」）
func _draw_passages(m: Control, fused: bool, shard: int) -> void:
	var o := _office
	var hw := PASS_W * 0.5
	var tops := {}
	for ap in W.APPROACHES:
		var x := (_ap_at[ap] as Vector2).x
		tops[ap] = (_room_rect[W.exit_room(W.BIG if fused else shard, ap)] as Rect2).end.y
		var y0 := float(tops[ap])
		m.draw_line(Vector2(x - hw, y0), Vector2(x - hw, o.position.y), C_WALL_IN, W_IN)
		m.draw_line(Vector2(x + hw, y0), Vector2(x + hw, o.position.y), C_WALL_IN, W_IN)
		if ap != W.AP_M:
			# 门：关着 = 琥珀粗杠横在通道口；开着 = 一道很淡的门框
			var closed := bool(fight.call("is_door_closed", ap))
			var y := o.position.y - 10.0
			if closed:
				m.draw_line(Vector2(x - hw, y), Vector2(x + hw, y), C_KEY, 7.0)
			else:
				m.draw_line(Vector2(x - hw, y), Vector2(x - hw + 7.0, y), C_KEY, 3.0)
				m.draw_line(Vector2(x + hw - 7.0, y), Vector2(x + hw, y), C_KEY, 3.0)
	# 值班室：锈红外框，三条通道进来的地方开口
	var xs: Array[float] = []
	for ap in W.APPROACHES:
		xs.append((_ap_at[ap] as Vector2).x)
	xs.sort()
	var y := o.position.y
	var x := o.position.x
	for cxp in xs:
		m.draw_line(Vector2(x, y), Vector2(cxp - hw, y), C_RED, W_OUT)
		x = cxp + hw
	m.draw_line(Vector2(x, y), Vector2(o.end.x, y), C_RED, W_OUT)
	m.draw_line(Vector2(o.end.x, y), o.end, C_RED, W_OUT)
	m.draw_line(o.end, Vector2(o.position.x, o.end.y), C_RED, W_OUT)
	m.draw_line(Vector2(o.position.x, o.end.y), o.position, C_RED, W_OUT)
	# 「你在这」：环 + 实心点（照 gen_map 的 draw_you_are_here）
	var c := Vector2(o.get_center().x, o.position.y + o.size.y * 0.58)
	m.draw_arc(c, 17.0, 0.0, TAU, 32, C_RED, W_IN)
	m.draw_circle(c, 7.0, C_RED)
	# ---- 图廓：指北针 + 比例尺（照 gen_map 的 draw_chrome）
	var nc := Vector2(MAP_RECT.size.x - 52.0, 976.0)
	m.draw_arc(nc, 22.0, 0.0, TAU, 32, C_DIM_M, 2.0)
	m.draw_colored_polygon(PackedVector2Array([nc + Vector2(0, -18), nc + Vector2(-8, 6), nc + Vector2(8, 6)]), C_KEY)
	var sx := 40.0
	var sy := 1006.0
	var seg := CELL * 0.25
	m.draw_line(Vector2(sx, sy), Vector2(sx + seg * 4.0, sy), C_DIM_M, 2.0)
	for i in 5:
		m.draw_line(Vector2(sx + seg * i, sy - 8.0), Vector2(sx + seg * i, sy + 8.0), C_DIM_M, 2.0)


## 从 a 走到 b 这一步在地图上经过的点（不含 a 自己）。只有一张图活着，一步就是直接到 b
## （原来合体时跨两张图要沿边绕出去走缝，那一套跟合体一起删了）
func _seg_pts(_a: int, b: int) -> PackedVector2Array:
	return PackedVector2Array([_center(b)])


func _draw_map_fx() -> void:
	if fight == null or _room_rect.is_empty() or _ap_at.size() < 3:
		return
	var fused := bool(fight.get("fused"))
	var m := _map_fx
	var toys: Array = fight.get("toys")
	var fsz := 22.0 if fused else 32.0
	var ea := float(fight.call("echo_frac"))
	# 看得到谁、头像摆哪：`_map_icons()`（点头像那几颗透明按钮用的也是这一份）
	var icons := _map_icons()
	# 云雀那一圈波：从值班室往外扩，前 1.3 秒
	if ea > 0.5 and _office.size.x > 0.0:
		var ph := (1.0 - ea) / 0.5
		m.draw_arc(_office.get_center(), 40.0 + ph * 1100.0, 0.0, TAU, 96,
				Color(C_INK.r, C_INK.g, C_INK.b, 0.75 * (1.0 - ph)), 4.0, true)
	# ---- 三条通道上的人：你派去堵的（头像 + 还能站多久）/ 云雀照到的（agent 的套一圈红）
	for e in icons:
		var ap := int(e[1])
		if not _ap_at.has(ap):
			continue
		var i := int(e[0])
		var ev := float(e[2])
		var at := (e[3] as Rect2).get_center()
		if int(toys[i]["side"]) == 0:
			m.draw_arc(at, 30.0, 0.0, TAU, 32, Color(C_BOSS.r, C_BOSS.g, C_BOSS.b, ev), 4.0)
		_draw_face(m, i, at, (e[3] as Rect2).size.x, ev)
		var blk := int(fight.call("blocker_at", ap))
		if blk == i and ev >= 1.0:
			# 墙还能站多久（用户令「堵门堵久了也会被hack」「走廊堵久也一样」）：满了就被 agent 黑掉
			var hp := float(fight.call("hold_progress", ap))
			if hp >= 0.0:
				var bar := Rect2(at + Vector2(-30.0, fsz * 0.5 + 10.0), Vector2(60.0, 7.0))
				m.draw_rect(bar, Color(0, 0, 0, 0.7), true)
				m.draw_rect(Rect2(bar.position, Vector2(bar.size.x * hp, bar.size.y)),
						C_GREY.lerp(C_BOSS, hp * hp), true)
				m.draw_rect(bar, C_GREY, false, 1.0)
	# ---- 下一波要被代码控制的屋：红着一呼一吸（用户令「会有房间红起来代表即将感染」）；刚感染完的那几格红闪一下
	var inf_br := 0.5 + 0.5 * sin(_t * TAU / 0.6)
	for n in (fight.get("infect_next") as Array):
		if _room_rect.has(int(n)):
			var ir := (_room_rect[int(n)] as Rect2).grow(-(2.0 if fused else 4.0))
			m.draw_rect(ir, Color(C_BOSS.r, C_BOSS.g, C_BOSS.b, 0.18 + 0.20 * inf_br), true)
			m.draw_rect(ir, Color(C_BOSS.r, C_BOSS.g, C_BOSS.b, 0.7 + 0.3 * inf_br), false, 2.0 if fused else 4.0)
	# 三个口子每一波必定一起感染（用户答「ai会在中间门口 和左右门口的地方一定会被感染」）：预警时也红
	if not (fight.get("infect_next") as Array).is_empty():
		for ap in W.APPROACHES:
			if _ap_at.has(ap):
				m.draw_circle(_ap_at[ap], 24.0 if fused else 30.0, Color(C_BOSS.r, C_BOSS.g, C_BOSS.b, 0.16 + 0.18 * inf_br))
				m.draw_arc(_ap_at[ap], 24.0 if fused else 30.0, 0.0, TAU, 32,
						Color(C_BOSS.r, C_BOSS.g, C_BOSS.b, 0.7 + 0.3 * inf_br), 3.0)
	var inf_fl := float(fight.call("infect_flash_frac"))
	if inf_fl > 0.0:
		for n in (fight.get("infect_last") as Array):
			if _room_rect.has(int(n)):
				m.draw_rect((_room_rect[int(n)] as Rect2).grow(-2.0), Color(C_BOSS.r, C_BOSS.g, C_BOSS.b, 0.55 * inf_fl), true)
		for ap in W.APPROACHES:
			if _ap_at.has(ap):
				m.draw_circle(_ap_at[ap], 24.0 if fused else 30.0, Color(C_BOSS.r, C_BOSS.g, C_BOSS.b, 0.55 * inf_fl))
	# ---- 悬停那间：**整间屋亮起来**（照其他楼层：填充 0.20 + 边框 + 四角括号 + 0.9 秒呼吸）
	if _hover_room >= 0 and _room_rect.has(_hover_room):
		_draw_cell_hot(m, _room_rect[_hover_room], C_INK if not _pick_move else C_PLAYER, fused)
	# ---- 刚被黑掉瞬移进去的那一间（口子上的墙）：一圈往外扩的光
	var wn := int(fight.get("warp_node"))
	var wl := float(fight.get("warp_left"))
	if wl > 0.0 and _room_rect.has(wn):
		var r: Rect2 = (_room_rect[wn] as Rect2).grow(-3.0)
		var ph := fmod(wl * 1.6, 1.0)
		m.draw_rect(r.grow(22.0 * (1.0 - ph)), Color(C_PLAYER.r, C_PLAYER.g, C_PLAYER.b, ph), false, 4.0)
		m.draw_rect(r, C_PLAYER, false, 3.0)
	# ---- 你的玩偶走的路（用户令「地图也会显示玩具路径」）
	for t in toys:
		if int(t["side"]) != 1:
			continue
		var path: Array = t["path"]
		if path.is_empty():
			continue
		var pts := PackedVector2Array([_center(int(t["node"]))])
		var prev := int(t["node"])
		for n in path:
			pts.append_array(_seg_pts(prev, int(n)))
			prev = int(n)
		var col := C_PLAYER if int(t["task"]) != 4 else C_AMBER      # Task.ATTACK = 4 -> 琥珀
		m.draw_polyline(pts, col, 4.0 if fused else 5.0, true)
		for q in pts:
			m.draw_circle(q, 4.0 if fused else 6.0, col)
	# ---- 按钮上的记号：正在看的那台一颗红 REC 点；没信号的一道斜杠（照 CAM 按钮的 active / off）
	for n in _box:
		var b: Rect2 = _box[n]
		if bool(fight.call("is_broken", n)) and not _pick_move:
			m.draw_line(b.position + Vector2(b.size.x * 0.18, b.size.y * 0.30),
					b.end - Vector2(b.size.x * 0.06, b.size.y * 0.22), Color8(95, 100, 102), 2.0)
		elif n == _view_node:
			m.draw_circle(Vector2(b.end.x - (6.0 if fused else 11.0), b.position.y + (6.0 if fused else 11.0)),
					3.0 if fused else 5.0, Color(1.0, 0.25, 0.25, 0.6 + 0.4 * sin(_t * 5.0)))
	# ---- agent 核心：那间屋墙里描一圈红（一闪一闪）+ 按钮右端一颗红菱形
	var boss_room := int(fight.get("boss_room"))
	if _room_rect.has(boss_room):
		var r: Rect2 = (_room_rect[boss_room] as Rect2).grow(-(3.0 if fused else 6.0))
		var pulse := 0.5 + 0.5 * sin(_t * 5.0)
		m.draw_rect(r, Color(C_BOSS.r, C_BOSS.g, C_BOSS.b, 0.45 + 0.45 * pulse), false, 2.0 if fused else 3.0)
		var bb: Rect2 = _box[boss_room]
		var c := Vector2(bb.end.x - (8.0 if fused else 18.0), bb.get_center().y)
		var kk := 7.0 if fused else 13.0
		var dia := PackedVector2Array([c + Vector2(0, -kk), c + Vector2(kk, 0), c + Vector2(0, kk), c + Vector2(-kk, 0)])
		m.draw_colored_polygon(dia, Color(C_BOSS.r, C_BOSS.g, C_BOSS.b, 0.65 + 0.35 * pulse))
		m.draw_polyline(PackedVector2Array([dia[0], dia[1], dia[2], dia[3], dia[0]]), Color(1, 0.8, 0.75, 1), 2.0)
	# ---- 屋里的玩偶（只画看得到的，见 `_map_icons`）。悬停着的那只先垫一圈亮（点得动的记号，
	# 同地图悬停亮一格那套：填充 + 边框 + 四角括号 + 呼吸），再画头像 —— 亮圈垫在底下，脸不被染色
	for e in icons:
		if not _room_rect.has(int(e[1])):
			continue
		var i := int(e[0])
		var r0: Rect2 = e[3]
		if i == _hover_icon:
			_draw_cell_hot(m, r0.grow(4.0 if fused else 8.0), C_PLAYER if int(toys[i]["side"]) == 1 else C_INK, fused)
		_draw_face(m, i, r0.get_center(), r0.size.x, float(e[2]))


## 地图上看得到的玩偶头像：`[玩偶, 画在哪个节点, 多亮, 头像矩形（地图局部）]`。
## **画（`_draw_map_fx`）和点（`_sync_icon_btns`）共用这一份** —— 各算各的迟早对不上，
## 那就是「看到的 ≠ 点到的」。
##
## 看得到谁（用户令 2026-09-11「玩家想看到全部玩家位置要开云雀回声系统」）：
## 平时只有你派出去的（fight.always_seen：你的 + 你派去堵口子的）；放了云雀，**放出去那一刻**六只的位置
## 亮着、ECHO_SHOW 秒淡掉（快照不跟着走：淡出 = "这是几秒钟之前的位置"，同 4F）。
## 摆法：屋里的沿屋子上沿从左往右排（5 点大图格子小，一只压一只地挤着排）；口子上的画在那条通道正中、大一号。
func _map_icons() -> Array:
	var out := []
	if fight == null:
		return out
	var fused := bool(fight.get("fused"))
	var toys: Array = fight.get("toys")
	var ea := float(fight.call("echo_frac"))
	var snap: Dictionary = fight.get("echo_snap")
	var seen := []                  ## [玩偶, 画在哪个节点, 多亮]
	for t in toys:
		var i := int(t["i"])
		if bool(fight.call("always_seen", i)):
			seen.append([i, int(t["node"]), 1.0])
		elif ea > 0.0 and snap.has(i):
			seen.append([i, int(snap[i]), ea])
	for e in seen:
		var n := int(e[1])
		var sz := 0.0
		var at := Vector2.ZERO
		if _ap_at.has(n):
			sz = (22.0 if fused else 32.0) + 6.0
			at = _ap_at[n]
		elif _room_rect.has(n):
			var r: Rect2 = _room_rect[n]
			var k := 0
			for e2 in seen:
				if int(e2[1]) == n and int(e2[0]) < int(e[0]):
					k += 1
			sz = ICON_F if fused else ICON
			if fused:
				at = r.position + Vector2(5.0 + sz * 0.5 + k * sz * 0.55, 5.0 + sz * 0.5)
			else:
				at = r.position + Vector2(12.0 + sz * 0.5 + k * (sz + 3.0), 10.0 + sz * 0.5)
		else:
			continue
		out.append([int(e[0]), n, float(e[2]), Rect2(at - Vector2(sz, sz) * 0.5, Vector2(sz, sz))])
	return out


## 悬停亮一格：填充 0.20 + 边框 + 四角括号 + 0.9 秒呼吸（跟梦境 / 2F / 4F / 5F 地图同一套）
func _draw_cell_hot(m: Control, r: Rect2, col: Color, small: bool) -> void:
	var br := 0.5 + 0.5 * sin(_t * TAU / 0.9)
	var rr := r.grow(-(2.0 if small else 4.0))
	m.draw_rect(rr, Color(col.r, col.g, col.b, 0.14 + 0.08 * br), true)
	m.draw_rect(rr, Color(col.r, col.g, col.b, 0.6 + 0.4 * br), false, 2.0 if small else 3.0)
	var a := rr.size.x * 0.22
	var w := 3.0 if small else 5.0
	for c in [[rr.position, Vector2(1, 1)], [Vector2(rr.end.x, rr.position.y), Vector2(-1, 1)],
			[Vector2(rr.position.x, rr.end.y), Vector2(1, -1)], [rr.end, Vector2(-1, -1)]]:
		var p: Vector2 = c[0]
		var d: Vector2 = c[1]
		m.draw_line(p, p + Vector2(d.x * a, 0.0), col, w)
		m.draw_line(p, p + Vector2(0.0, d.y * a), col, w)


## 小头像 + 阵营色的圈
func _draw_face(on: Control, i: int, at: Vector2, sz: float, a := 1.0) -> void:
	var toys: Array = fight.get("toys")
	var col := _side_col(toys[i])
	col.a *= a
	var r := Rect2(at - Vector2(sz, sz) * 0.5, Vector2(sz, sz))
	on.draw_rect(r.grow(2.0), Color(0, 0, 0, 0.8 * a), true)
	on.draw_texture_rect(_faces[i], r, false, Color(1, 1, 1, a))
	on.draw_rect(r.grow(2.0), col, false, 3.0)


# ============================================================================
#  屋里的画面
# ============================================================================
func _draw_toys() -> void:
	if fight == null:
		return
	var on := _toylayer
	var toys: Array = fight.get("toys")
	var jammed := bool(fight.call("is_broken", _view_node))
	if jammed:
		return
	# agent 核心头顶原来有一条血，用户令「监控里面 不需要显示agent血量」删了（核心本身是 `_core` 那块 TextureRect）
	# 这间屋里的玩偶：**全身**（用户令「并且玩具会在监控里面显示全身」）
	for s in _slots():
		var i := int(s["i"])
		var feet: Vector2 = s["feet"]
		var t: Dictionary = toys[i]
		var side := int(t["side"])
		var col := _side_col(t)
		var tex := _bodies[i]
		var h := BODY_H
		var w := h * float(tex.get_width()) / float(tex.get_height())
		var jit := Vector2.ZERO
		if side == 0:
			jit = Vector2(sin(_t * 37.0 + i) * 5.0, cos(_t * 31.0 + i) * 3.0)
		var r := Rect2(Vector2(feet.x - w * 0.5, feet.y - h * BODY_FOOT) + jit, Vector2(w, h))
		# 脚下一圈阵营色的地光
		on.draw_set_transform(feet, 0.0, Vector2(1.0, 0.26))
		on.draw_circle(Vector2.ZERO, 92.0, Color(col.r, col.g, col.b, 0.18))
		on.draw_arc(Vector2.ZERO, 92.0, 0.0, TAU, 48, col, 6.0, true)
		on.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		if side == 0:
			# 被 agent 控制：红青两道残影 + 整个偏红，读作"被黑了"
			on.draw_texture_rect(tex, Rect2(r.position + Vector2(10.0, 0.0), r.size), false, Color(1.0, 0.2, 0.2, 0.35))
			on.draw_texture_rect(tex, Rect2(r.position - Vector2(10.0, 0.0), r.size), false, Color(0.2, 0.9, 1.0, 0.35))
			on.draw_texture_rect(tex, r, false, Color(1.0, 0.62, 0.58, 1.0))
		elif side == 2:
			on.draw_texture_rect(tex, r, false, Color(0.62, 0.66, 0.70, 1.0))
		else:
			on.draw_texture_rect(tex, r, false)
		# 四角括号框住身子（立绘上下留白多，框按身子那一截收）
		var box := Rect2(feet.x - w * 0.34, feet.y - h * 0.88, w * 0.68, h * 0.88)
		var a := 26.0
		for c in [[box.position, Vector2(1, 1)], [box.position + Vector2(box.size.x, 0), Vector2(-1, 1)],
				[box.position + Vector2(0, box.size.y), Vector2(1, -1)], [box.end, Vector2(-1, -1)]]:
			var p: Vector2 = c[0]
			var d: Vector2 = c[1]
			on.draw_line(p, p + Vector2(d.x * a, 0.0), col, 4.0)
			on.draw_line(p, p + Vector2(0.0, d.y * a), col, 4.0)
		# 进攻中的：头顶一条暴露值（打满就被策反）
		if bool(t["attacking"]):
			var expo := float(t["expo"]) / float(fight.call("turn_after"))
			var bar := Rect2(Vector2(box.position.x, box.position.y - 24.0), Vector2(box.size.x, 12.0))
			on.draw_rect(bar, Color(0, 0, 0, 0.7), true)
			on.draw_rect(Rect2(bar.position, Vector2(bar.size.x * clampf(expo, 0.0, 1.0), bar.size.y)),
					C_BOSS.lerp(C_AMBER, 1.0 - expo), true)
			on.draw_rect(bar, C_AMBER, false, 2.0)


## hack 进度：绕准星画一圈弧
func _draw_arc() -> void:
	if fight == null:
		return
	var p := float(fight.call("hack_progress"))
	# 翻到别的机位 hack 照样在算（用户令「入侵的时候切换监控也可以继续入侵」）：这一圈只画在正被 hack 的那只身上
	if p <= 0.0 or _lock < 0 or int(fight.get("hacking")) != _lock:
		return
	var r := T_RING.get_size().x * RING_K * 0.5 + 14.0
	_arc.draw_arc(_ret_at, r, -PI * 0.5, -PI * 0.5 + TAU * p, 48, C_AMBER, 10.0, true)
	_arc.draw_arc(_ret_at, r, 0.0, TAU, 64, Color(C_AMBER.r, C_AMBER.g, C_AMBER.b, 0.25), 4.0, true)
