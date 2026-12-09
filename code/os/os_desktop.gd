extends Control

## `niulai_os.tscn` 的根 —— **牛来操作系统的桌面**（用户令 2026-09-07）
##
## 原话：「现在我们看牛来 os，将相关页面全部重写为类似 windows 系统布局，
## 背景是牛来的海报，档案 商店 邮箱 游览器里面是幕后制作，并且这几个变成
## 4 个桌面软件」+「并且添加系统设置 可以换背景」。
##
## 所以：**壁纸 = 电影海报**，桌面上五个图标（档案 / 商店 / 邮箱 / 浏览器 /
## 系统设置），点开是能拖能叠的窗口，底下一条任务栏 + 开始菜单。
##
## ## 它替掉了哪三屏
##
##     staff.tscn  员工档案   ->  app_file.gd
##     shop.tscn   商店       ->  app_shop.gd
##     mail.tscn   邮箱       ->  app_mail.gd
##
## 那三个 .tscn 和它们的 .gd **已删**。三屏原来是互相 `change_scene_to_file`
## 跳的（档案 -> 商店 -> 档案 ...），每跳一次一段黑幕；现在是同一个桌面上
## 三扇窗，能同时开着。商店里买完东西，档案那扇窗上的资金**当场就变**
## （靠 `save_changed` 广播，见 os_app.gd）。
##
## 老代码里那些经验没丢，都跟着搬进了对应的 app：商品表和"记忆消除器要点
## 两下"在 `app_shop.gd`，"赏金没领的信删不得"在 `app_mail.gd`，
## "改名要 focus_exited 也接一次"在 `app_file.gd`。
##
## ## 进出这一屏
##
## 进：家里那间屋桌上的笔记本（`code/home.gd` 的 `laptop` 热点）。
## 出：开始菜单 -> 关机，或者按 ESC。**回的是家那间屋**，不是标题屏 ——
## 从电脑前站起来该还在自己屋里（老 staff.gd 那段注释同理）。
##
## ## 窗口的层级由**子节点顺序**决定，没有 z_index
##
## `_wins` 底下谁在后面谁在上面。`raise()` 就是 `move_child(w, -1)`。
## 用 z_index 的话鼠标拾取仍按树序走，会出现"看着在最上面、点不着"。
##
## ## 点窗体任何地方都要提到最前 —— 这件事在 `_input` 里做
##
## 只接窗根的 `gui_input` 是不够的：点在窗里的按钮上时，事件被那颗按钮吃掉，
## 窗根收不到。所以这里在 `_input` 里做一次自上而下的命中测试，
## **不吃事件**，只调整顺序。顺序调整发生在 GUI 拾取之前，但被提上来的
## 恰好就是鼠标底下那扇，拾取结果不变。

const UI := preload("res://code/os/os_ui.gd")
const WIN := preload("res://code/os/os_window.gd")
const SCENE_FADE := preload("res://code/scene_fade.gd")

## 牛来 OS 的三条声音（用户令 2026-09-09：「os 启动使用 os_start.mp3
## 离开使用 os_close.mp3 app 打开关闭使用 app_open_close.mp3 其他不动」）。
const S_OS_START := preload("res://audio/ui/os_start.mp3")
const S_OS_CLOSE := preload("res://audio/ui/os_close.mp3")
const S_APP := preload("res://audio/ui/app_open_close.mp3")
## **只有开关窗那条要压。** 量出来峰值 -4.0 dBFS，比本作音效那条
## -13 dBFS 的线高 9 dB（那条线怎么定的见 art/script/quiet_sfx.py）；
## 而且它是全屏最频繁的一声，开一扇关一扇都响，冒头会很烦。
## 开机 -15.4 / 关机 -15.3，本来就在线以下，按 0 放。
## **压在代码里、不重编文件** —— 用户令说「其他不动」，
## 而 volume_db 这个旋钮全项目到处都是（DOOR_DB / STEP_DB / RING_DB…）。
const OS_START_DB := 0.0
const OS_CLOSE_DB := 0.0
const APP_DB := -9.0
## OS 里**其余那些本来没声音的按钮**按下去的一声。
## 原件峰值 0.0 dBFS 顶格，压到 -13 —— 用户令里那句「音量同步」，
## 同步的就是本作音效这条 -13 dBFS 的线（见 art/script/quiet_sfx.py）。
const S_CLICK := preload("res://audio/ui/os_click.mp3")
const CLICK_DB := -13.0
## 存档脚本 preload 一份**当类型用** —— 要的是它身上那两个 user:// 路径常量。
const PDATA := preload("res://code/players_data.gd")

## 关机回哪儿。
const BACK_SCENE := "res://home-behind_the_screen.tscn"
## 进场从黑里淡出来 / 关机淡进黑。
##
## **两头都是 0.8，不是 3.0。** 3.0 那一档是进出 3D 大厅用的；
## 开笔记本和关笔记本是**同一间屋里换一块屏**，`home.gd` 的 `OPEN_FADE`
## 已经按 0.8 进来了，出去用 3 秒的话一进一出节奏对不上。
const ENTER_FADE := 0.8
const LEAVE_FADE := 0.8

## 提示停多久（之后半秒淡掉）。跟老商店页同一档。
const TOAST_HOLD := 2.4

## ## 五个 app
##
## `title` 是**翻译 key**（切语言要重刷标题栏和图标名，所以不能存字面量）。
## `size` 是窗口开出来的大小，单位是视口像素（视口 2560x1600）。
##
## `rank` = **打开这个 app 要什么职级**（可以不写，不写就是谁都能开）。
## 浏览器要正式员工（用户令 2026-09-07）—— 实习生看得见图标但点不开，
## 点了弹一句「权限 正式员工」。
##
## 加一个 app = 这里加一条 + `code/os/app_<id>.gd` + `2d/ui/os/icon/<id>.svg`
## + i18n/ui.csv 加标题那一行。别的地方不用动。
const APPS := [
	{"id": "file", "title": "STF_TITLE", "icon": "file",
		"src": preload("res://code/os/app_file.gd"), "size": Vector2i(1780, 1040)},
	# 文件夹（用户令 2026-09-09：「牛来 os 里面添加文件夹部分」）。
	# 三栏 —— 夹子 / 文件 / 正文 —— 所以比档案宽一号。
	# 里面装什么在 `code/os/os_docs.gd`，**写信挑附件读的是同一份**。
	{"id": "doc", "title": "DOC_TITLE", "icon": "doc",
		# **2026-09-09 加宽到 2360**：改成 Windows 那个「详细信息」视图之后，
		# 中间那栏要塞下 图标+名称+类型+大小 四格（1000 px），2060 的时候
		# 右边正文只剩六百多，一夜三十多句电话读起来太挤。
		"src": preload("res://code/os/app_doc.gd"), "size": Vector2i(2360, 1300)},
	{"id": "shop", "title": "SHP_TITLE", "icon": "shop",
		"src": preload("res://code/os/app_shop.gd"), "size": Vector2i(1900, 1160)},
	{"id": "mail", "title": "MAIL_TITLE", "icon": "mail",
		"src": preload("res://code/os/app_mail.gd"), "size": Vector2i(1960, 1240)},
	# 浏览器里除了「幕后制作」那五页文字，还装着**三本图集**
	# （用户令 2026-09-07：「图集放浏览器」）—— 所以它比别的窗大一号。
	{"id": "web", "title": "OS_APP_WEB", "icon": "browser",
		"src": preload("res://code/os/app_browser.gd"), "size": Vector2i(2120, 1360),
		"rank": PDATA.Rank.STAFF},
	{"id": "set", "title": "OS_APP_SET", "icon": "settings",
		"src": preload("res://code/os/app_settings.gd"), "size": Vector2i(1720, 1320)},
]

## ## 壁纸
##
## 图在 `2d/ui/os/wall/<id>.png`（全屏）和 `<id>_t.png`（设置页的小格子），
## 由 `art/script/make_os_wallpapers.py` 从**电影官方海报**烤出来。
##
## **这张表跟那个脚本的 `WALLS` 一一对应**，改一边要改另一边；
## 少一张不会崩（`_wall_ids()` 会把贴图不存在的跳掉），但设置页就少一格。
const WALLS := ["shanhe", "shuimo", "d3", "d2", "d1"]
const WALL_DIR := "res://2d/ui/os/wall/"

## ## 第六张：**动态壁纸**（用户令 2026-09-12：给全项目的静态画面加动态背景）
##
## 它**不在 `WALLS` 里**，也**没有任何贴图文件** —— 整张图是
## `2d/fx/os_wall_live.gdshader` 现算的（慢速数据列 + 扫描带 + 网格，
## 设定上是"这台机器在正常运转"）。所以：
##
##   · `wall_tex(LIVE)` 返回 null，`_wall` 那块 TextureRect 被置空；
##   · 真正在画背景的是 `_live` 那一层（`code/os/os_wall_live.gd`）；
##   · 设置页那一格里放的**也是一块真的在跑的小号壁纸**，不是缩略图
##     —— 这一张的卖点就是它在动，渲一张静态缩略图等于什么都没说。
##
## 那五张海报是从电影官方海报烤出来的素材，这一次**一个像素都没动**
## （`art/script/make_os_wallpapers.py` 的 `WALLS` 表也没动）。
##
## [假设] id 叫 `live`、名字叫「动态壁纸 / LIVE WALLPAPER」（i18n key `OS_W_LIVE`）
## 是我定的。**id 写进存档**，改名等于把已经选了它的存档打回默认壁纸
## （同 make_os_wallpapers.py 里那句提醒），所以要改趁早。
const LIVE := "live"
const LIVE_SRC := preload("res://code/os/os_wall_live.gd")

## ## 玩家自己传的那张（用户令 2026-09-07：「自定义是可以上传照片」）
##
## 头像和壁纸**共用这一个 id**：`os_face` 是 "custom" 就读
## `PlayersData.face_file()`，`os_wall` 是 "custom" 就读 `PlayersData.wall_file()`。
## 两边各起一个 id 没有好处，反而多一处能写错的地方。
##
## **两点必须一起记住**（2026-09-08 加账号系统时两条都踩了）：
## 1) 走**方法**不走常量 —— 那两张图跟着账号走（见 players_data.face_file）；
## 2) 走 **`PlayersData`（autoload 实例）不走 `PDATA`（preload 的脚本类）**。
##    `PDATA.FACE_FILE` 那种常量在类上取得到，但 `PDATA.face_file()` 是实例方法，
##    在类上调会在**解析期**就报 "Cannot call non-static function ... directly"，
##    整个 niulai_os.tscn 加载不出来。`PDATA` 现在只用来取 `Rank` 那个枚举。
##
## 它**不在 `WALLS` / `FACES` 那两张表里** —— 那两张是"随游戏发的图"，
## 这一张是运行时才可能出现的。`wall_ids()` / `face_ids()` 会在文件存在时
## 把它接在最后面。
const CUSTOM := "custom"

## 传上来的图存成多大。
##
## 头像 256 见方：档案上那一格显示 300 px，256 已经够，再大只是白占盘。
## 壁纸就是视口尺寸 —— 全屏铺的，比视口小等于让引擎上采样。
##
## 两个都**先按覆盖裁再缩**（`_fit_image`），不拉伸 ——
## 玩家传一张竖着的手机照片进来，拉成 16:10 会把人压成饼。
const FACE_PX := 256
const WALL_W := 2560
## 16:9（2026-09-14 画面改成 1920x1080 同比例的 2560x1440）。之前导进来的 1600 高的壁纸照样能用（显示是按覆盖裁的）
const WALL_H := 1440
## 源图大过这个就直接拒绝。一张 20000 见方的 png 解出来是 1.6 GB，
## 在 `Image.load()` 那一句就把进程吃光了 —— 拒绝比崩好。
const SRC_MAX := 12000
## 存档里记玩家选了哪张。**存 id 不存路径** —— 路径以后可能改。
const WALL_KEY := "os_wall"


## ## 员工头像（用户令 2026-09-07：「员工头像 壁纸都可以自定义」）
##
## 图直接用 `2d/ui/portrait/` 里已有的那批 180x180 —— 那是雷达和帮助页
## 在用的角色像，**没有为这件事新画任何东西**。
## 第一条是默认：`unknown` 就是那张问号，也是这一格原本的样子
## （公司给夜班保安建了档，照片那一栏是空的）。
##
## 拿玩偶当工牌照是个玩笑，但也是这个工程眼下**唯一有的一批肖像画**。
## 要换成正经的员工头像，往 `2d/ui/portrait/` 里丢图 + 这张表加一行 +
## i18n 加一条名字就行，别处不用动。
##
## 每条 `[id, 名字的翻译 key]`。名字全是已有的 key，只有"没有照片"是新的。
const FACES := [
	["unknown", "OS_F_NONE"],
	["niulai", "CN_NIULAI"],
	["niulai_adult", "CN_ADULT"],
	["cow", "CN_LIULAI_MA"],
	["cats", "CN_LEOPARD"],
	["wolf", "CN_WOLF"],
	["snack", "CN_SNAKE"],
	["papa", "CN_PAPA"],
]
const FACE_DIR := "res://2d/ui/portrait/"
## 存档里记玩家挑了哪张。**存 id 不存路径**，同 WALL_KEY。
const FACE_KEY := "os_face"

## 窗口一扇扇往右下错开这么多，跟 Windows 一样。
const CASCADE := Vector2(58, 52)

## 存档被谁改了（买了东西 / 领了钱 / 改了名）。所有开着的窗重读一遍。
signal save_changed

var _wall: TextureRect
## 动态壁纸那一层（`_wall` 的子节点）。没选动态壁纸时是 null，见 `_set_live()`。
var _live: Control = null
var _icons: HBoxContainer
var _wins: Control
var _bar: Panel
var _tasks: HBoxContainer
var _menu: Panel
var _clock: Label
var _unread: Label
var _toast: Label
var _start: Button

## app id -> 那扇窗
var _open: Dictionary = {}
## 那扇窗 -> 任务栏上它那颗按钮
var _tabs: Dictionary = {}
## 桌面上那五颗图标：id -> [按钮, 名字 Label]
var _shortcuts: Dictionary = {}
var _cascade := 0
var _leaving := false
var _toast_tw: Tween
var _act: Control = null
## 开机音和开关窗音**共用一个播放器**：两者不会同时响（开机那一下还没有窗），
## 而开关窗本身要的就是**重新起播**而不是叠加 —— 连着关三扇窗听到的是
## 三下清脆的咔哒，不是糊成一团。关机音不走它，见 _shutdown()。
var _sfx: AudioStreamPlayer
## 上一次放**专用音**是第几帧。通用点击音靠它让路，见 `_click()`。
var _sfx_frame := -1


func _ready() -> void:
	# **无条件放开鼠标**。`Input.mouse_mode` 挂在 DisplayServer 上、换场景不重置，
	# 从别的漫游屏跳进来的话鼠标还锁着，这一屏一颗按钮都点不中，
	# 而症状（"点了没反应"）跟按钮坏了一模一样（home.gd / 老 staff.gd 同）。
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	# **在建界面之前就开始盯** —— 图标、任务栏、开始菜单都是下面几行建的，
	# 连晚了这一批就全漏掉。
	get_tree().node_added.connect(_on_node_added)
	_build_wall()
	_build_icons()
	_wins = Control.new()
	_wins.name = "wins"
	_wins.set_anchors_preset(Control.PRESET_FULL_RECT)
	_wins.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_wins)
	_build_bar()
	_build_menu()
	_build_toast()

	I18n.locale_changed.connect(_on_locale)
	refresh_lang()
	SCENE_FADE.play(self, ENTER_FADE)
	_sfx = AudioStreamPlayer.new()
	_sfx.name = "os_sfx"
	add_child(_sfx)
	play_sfx(S_OS_START, OS_START_DB)

	# 时钟。**1 秒一跳**，不是每帧 —— 这一屏没别的东西在动，
	# 每帧刷一个 Label 纯属白烧 GPU。
	var t := Timer.new()
	t.wait_time = 1.0
	t.autostart = true
	t.timeout.connect(_tick)
	add_child(t)
	_tick()


func _exit_tree() -> void:
	# autoload 活得比场景久，不断开的话下次切语言就是一次
	# "Attempt to call function on a previously freed instance"。
	if get_tree() != null and get_tree().node_added.is_connected(_on_node_added):
		get_tree().node_added.disconnect(_on_node_added)
	if I18n.locale_changed.is_connected(_on_locale):
		I18n.locale_changed.disconnect(_on_locale)


## 桌面可用区 = 整屏扣掉任务栏。窗口的拖动边界和最大化都用它。
func desk_rect() -> Rect2:
	# **用视口尺寸，不用 `size`** —— `_ready()` 跑的时候布局还没走一遍，
	# 根 Control 的 size 还是 (0,0)，第一扇窗会被夹到左上角一个点上。
	var v := get_viewport_rect().size
	return Rect2(0, 0, v.x, v.y - UI.TASK_H)


# ============================================================================
#  搭桌面
# ============================================================================
func _build_wall() -> void:
	_wall = TextureRect.new()
	_wall.name = "wall"
	_wall.set_anchors_preset(Control.PRESET_FULL_RECT)
	# **COVERED 不是 SCALE**：壁纸和视口都是 2560x1600，正常情况下两者相等；
	# 但玩家把窗口拉成别的比例时 SCALE 会把海报拉变形，COVERED 只裁不拉。
	_wall.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_wall.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_wall.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_wall)
	apply_wall()


## 现在选的是哪张壁纸。存档里那张没了（改过 id / 删过图）就退回第一张。
func wall_id() -> String:
	var v := String(PlayersData.get_v(WALL_KEY, ""))
	var ids := wall_ids()
	if ids.is_empty():
		return ""
	return v if ids.has(v) else String(ids[0])


## 盘上真有图的那几张，**玩家自己传的排在最后**。
##
## 不信常量表信文件 —— 少烤了一张的话这里少一格，总比运行时 load 出 null、
## 壁纸整块变透明（露出引擎那块黑）强。
func wall_ids() -> Array:
	var out: Array = []
	for w: String in WALLS:
		if ResourceLoader.exists(WALL_DIR + w + ".png"):
			out.append(w)
	# 动态那张**排在海报后面、玩家自己传的前面**：海报是"随游戏发的图"，
	# 它是"随游戏发的效果"，都算发的；`custom` 永远垫底。
	# **不能排到第一个** —— `wall_id()` 找不到存档里那张时退回 `ids[0]`，
	# 排头就等于把所有老存档的默认壁纸换掉了。
	out.append(LIVE)
	if FileAccess.file_exists(PlayersData.wall_file()):
		out.append(CUSTOM)
	return out


## 这个 id 是动态壁纸吗。设置页要问（那一格不放图、放一块真在跑的预览）。
## **给一个方法而不是让外面读 `LIVE` 常量** —— 各 app 是运行时 `new()` 出来的，
## 手上只有 `bus`（这个桌面节点），`bus.get("LIVE")` 取常量在引擎里不保证。
func wall_is_live(id: String) -> bool:
	return id == LIVE


## 建一块动态壁纸。`small = true` 是设置页那个小格子用的（列少一点、不跟鼠标）。
##
## **设置页那边也从这儿拿** —— 参数只有一处出处，两边永远长得一样
## （同 os_ui.gd 那套"样式不许有两个出处"）。
func make_live_wall(small: bool) -> Control:
	var n: Control = LIVE_SRC.new()
	n.call("setup", small)
	return n


## `thumb` 只对随游戏发的那几张有意义 —— 玩家传的那张没有单独的小图，
## 格子里直接用大图（一张 2560x1600 挂在设置页里，不值得再存一份缩略图）。
func wall_tex(id: String, thumb := false) -> Texture2D:
	if id == CUSTOM:
		return user_tex(PlayersData.wall_file())
	# 动态那张没有图，它由 `_live` 那一层画。返回 null 是**正常的**，
	# 调用方按"这张没有贴图"处理（设置页会改放一块小预览）。
	if id == LIVE:
		return null
	var p := WALL_DIR + id + ("_t.png" if thumb else ".png")
	if not ResourceLoader.exists(p):
		return null
	return load(p) as Texture2D


func apply_wall() -> void:
	var id := wall_id()
	if id == "":
		return
	var live := id == LIVE
	# **先置空再建**：动态那一层是 `_wall` 的子节点，底下那块 TextureRect
	# 还挂着上一张海报的话，shader 那层每一帧都白白画在一张全屏海报上面。
	_wall.texture = null if live else wall_tex(id)
	_set_live(live)


## 动态壁纸那一层的开关。
##
## **不选它的时候整个节点 free 掉，不是 `visible = false`** ——
## 隐藏的 Control 确实不画，但它的 `_process` 照跑（每帧还在算视差）。
## 这一层的全部意义就是"便宜"，留个空转的 _process 在那儿说不过去。
func _set_live(on: bool) -> void:
	var have := _live != null and is_instance_valid(_live)
	if on == have:
		return
	if on:
		_live = make_live_wall(false)
		_live.name = "live"
		# 挂在 `_wall` 底下 = 铺满、而且天然排在图标和窗口**之前**
		# （这一屏的层级由子节点顺序决定，没有 z_index，见文件头）。
		_live.set_anchors_preset(Control.PRESET_FULL_RECT)
		_wall.add_child(_live)
	else:
		# **先摘出树再 queue_free**：`queue_free()` 要到这一帧末尾才真的释放，
		# 在那之前它还占着 "live" 这个名字。同一帧里连着切走再切回来
		# （设置页上快速点两下），新建那个会被引擎改名成 `live2`，
		# 于是 `get_node("wall/live")` 当场找不到 —— 而且不报错。
		# 摘出树这一下顺便也立刻停了它的 `_process`。
		_wall.remove_child(_live)
		_live.queue_free()
		_live = null


## 换壁纸（设置页调）。**立刻写盘** —— `PlayersData.set_v` 自己会存。
func set_wall(id: String) -> void:
	PlayersData.set_v(WALL_KEY, id)
	apply_wall()
	note_save_changed()


# ============================================================================
#  员工头像
# ============================================================================
## 盘上真有图的那几张。跟 `wall_ids()` 一个路子：**不信常量表信文件**。
func face_ids() -> Array:
	var out: Array = []
	for f: Array in FACES:
		if ResourceLoader.exists(FACE_DIR + String(f[0]) + ".png"):
			out.append(String(f[0]))
	if FileAccess.file_exists(PlayersData.face_file()):
		out.append(CUSTOM)
	return out


## 现在挑的是哪张。存档里那张没了就退回第一张（unknown）。
func face_id() -> String:
	var v := String(PlayersData.get_v(FACE_KEY, ""))
	var ids := face_ids()
	if ids.is_empty():
		return ""
	return v if ids.has(v) else String(ids[0])


func face_tex(id: String) -> Texture2D:
	if id == CUSTOM:
		return user_tex(PlayersData.face_file())
	var p := FACE_DIR + id + ".png"
	if not ResourceLoader.exists(p):
		return null
	return load(p) as Texture2D


## 这张头像叫什么（翻译 key）。表里没有就返回空串。
func face_name_key(id: String) -> String:
	if id == CUSTOM:
		return "OS_F_CUSTOM"
	for f: Array in FACES:
		if String(f[0]) == id:
			return String(f[1])
	return ""


## 换头像（设置页调）。**立刻写盘**，同 set_wall()。
## 广播出去，档案那扇窗要是开着，照片当场就换。
func set_face(id: String) -> void:
	PlayersData.set_v(FACE_KEY, id)
	note_save_changed()


# ============================================================================
#  上传自己的图（用户令 2026-09-07：「自定义是可以上传照片」）
# ============================================================================
## `user://` 里那两张图的贴图缓存。
##
## **必须自己缓存、而且换图要清掉。** 走 `load()` 的话 ResourceLoader 会把
## user:// 那张缓存住，换一张之后拿回来的还是旧的 —— 而且没有任何报错，
## 只是"点了没反应"。所以这里一律 `Image.load()` + `ImageTexture`，
## 缓存在自己手上，导入新图时 `erase` 掉那一条。
var _user_tex: Dictionary = {}


## 读 `user://` 里的一张图。读不出来（文件坏了 / 被删了）返回 null，
## 调用方按"没有这张"处理，不崩。
func user_tex(path: String) -> Texture2D:
	if _user_tex.has(path):
		return _user_tex[path]
	if not FileAccess.file_exists(path):
		return null
	var im := Image.new()
	if im.load(path) != OK:
		return null
	var t := ImageTexture.create_from_image(im)
	_user_tex[path] = t
	return t


## 把一张图**按覆盖裁到** w x h：先等比缩到能盖满，再从正中裁下来。
##
## **不是 `resize(w, h)`** —— 那是拉伸。玩家传一张竖的手机照片进来，
## 拉成 16:10 就是把人压成一张饼。
static func _fit_image(im: Image, w: int, h: int) -> void:
	var s := maxf(float(w) / float(im.get_width()),
			float(h) / float(im.get_height()))
	im.resize(maxi(w, int(round(im.get_width() * s))),
			maxi(h, int(round(im.get_height() * s))), Image.INTERPOLATE_LANCZOS)
	var x := int((im.get_width() - w) * 0.5)
	# 竖图**往上偏一点取景**：人像的脸在上半张，正中裁容易把下巴以上切掉。
	var y := int((im.get_height() - h) * 0.35)
	im.copy_from(im.get_region(Rect2i(x, y, w, h)))


## 把玩家挑的那个文件收成头像。返回成没成。
func import_face(src: String) -> bool:
	return _import(src, PlayersData.face_file(), FACE_PX, FACE_PX, FACE_KEY)


## 同上，壁纸。
func import_wall(src: String) -> bool:
	return _import(src, PlayersData.wall_file(), WALL_W, WALL_H, WALL_KEY)


## 读源文件 -> 裁到目标尺寸 -> 存进 user:// -> 选中它。
##
## **每一步都可能失败**（文件没了、不是图片、盘满了、图大到解不开），
## 一步不成就返回 false，让调用方弹一句人话。这一路上**不许 push_error** ——
## 玩家选错文件不是程序的错。
func _import(src: String, dst: String, w: int, h: int, key: String) -> bool:
	if src.is_empty() or not FileAccess.file_exists(src):
		return false
	var im := Image.new()
	# `Image.load()` 认 png / jpg / webp / bmp / tga / svg。
	# 拿不认识的文件（比如 .txt 改名成 .png）会返回错误码，不会崩。
	if im.load(src) != OK or im.is_empty():
		return false
	if im.get_width() > SRC_MAX or im.get_height() > SRC_MAX:
		return false
	_fit_image(im, w, h)
	if im.save_png(dst) != OK:
		return false
	# **缓存要清**，见 `_user_tex` 那段。
	_user_tex.erase(dst)
	PlayersData.set_v(key, CUSTOM)
	if key == WALL_KEY:
		apply_wall()
	note_save_changed()
	return true


## ## 桌面图标**竖着排满一列再换下一列**
##
## 跟 Windows 一样，也跟 GridContainer 的行为**相反** —— 那个是横着先填，
## 六个图标会并排铺满屏幕上沿。所以这儿是"一个 HBox 装着几个 VBox"，
## 每列塞满 `per_col` 个再开新的一列。
##
## `per_col` 按桌面高度现算，**不写死**：app 加到第七个、或者以后改了
## 图标大小，都不用回来动这儿。第六个图标就是被这条救的 ——
## 一列到底的话它会长到任务栏底下去（5 个 x 286 = 1430，第六个到 1716，
## 而可用高度只有 1504）。
func _build_icons() -> void:
	_icons = HBoxContainer.new()
	_icons.name = "icons"
	_icons.position = Vector2(40, 40)
	_icons.add_theme_constant_override("separation", 12)
	_icons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_icons)

	var cell := 268.0 + 18.0
	var per_col := maxi(1, int((desk_rect().size.y - 80.0) / cell))
	var col: VBoxContainer = null

	for a: Dictionary in APPS:
		if col == null or col.get_child_count() >= per_col:
			col = VBoxContainer.new()
			col.add_theme_constant_override("separation", 18)
			col.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_icons.add_child(col)
		var b := Button.new()
		b.name = "ic_" + String(a["id"])
		# **不能设 `flat = true`。** Button 的 flat 会把 StyleBox 整个跳过 ——
		# 底色、边框、选中态、悬停态全部不画，只剩光秃秃的内容
		# （`home.gd` 的 `_make_btn` 踩过同一个坑，那边有一整段注释）。
		# 这颗按钮平时不显眼靠的是"normal 那块 StyleBox 是全透明的"，
		# 不是靠 flat。
		b.flat = false
		b.focus_mode = Control.FOCUS_NONE
		# 280x268 是按**最长那条英文**留的：SYSTEM SETTINGS 15 个字符，
		# term5x7 在 S_TINY 档下步进 24 px = 360 px，一行放不下、要折成两行。
		# 折行本身没问题（Windows 也折），但格子必须留得下两行，
		# 不然第二行会压到下一个图标的图上（第一版就是这样）。
		b.custom_minimum_size = Vector2(280, 268)   # 跟上面那个 `cell` 是同一个数
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.add_theme_stylebox_override("normal",
				UI.box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 10))
		b.add_theme_stylebox_override("hover", UI.box(UI.C_SEL, UI.C_KEY, 2, 10))
		b.add_theme_stylebox_override("pressed", UI.box(UI.C_SEL, UI.C_KEY, 3, 10))
		col.add_child(b)

		# 图 + 名字竖着摞。**整块 IGNORE 鼠标** —— 不然名字那块把点击吃了，
		# 玩家点在字上没反应、点在图上才开，是最莫名其妙的那种手感。
		var v := VBoxContainer.new()
		v.set_anchors_preset(Control.PRESET_FULL_RECT)
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_theme_constant_override("separation", 10)
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		b.add_child(v)

		var tr_ := TextureRect.new()
		tr_.texture = UI.icon(String(a["icon"]))
		tr_.custom_minimum_size = Vector2(UI.ICON, UI.ICON)
		tr_.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr_.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr_.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(tr_)

		var l := Label.new()
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(0, 104)      # 两行的地方，见上面
		# **字底下垫一块深色片**：壁纸是能换的，换到浅色那张时
		# 琥珀字在上面几乎看不见（Label 有 `normal` 这个 StyleBox 项）。
		l.add_theme_stylebox_override("normal", UI.box(UI.C_CHIP,
				Color(0, 0, 0, 0), 0, 6, 12))
		v.add_child(l)

		b.pressed.connect(open_app.bind(String(a["id"])))
		_shortcuts[String(a["id"])] = [b, l]


func _build_bar() -> void:
	_bar = Panel.new()
	_bar.name = "taskbar"
	_bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_bar.offset_top = -UI.TASK_H
	_bar.add_theme_stylebox_override("panel", UI.box(UI.C_TASK, UI.C_HI, 0))
	add_child(_bar)

	var h := HBoxContainer.new()
	h.set_anchors_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 10.0
	h.offset_right = -18.0
	h.offset_top = 8.0
	h.offset_bottom = -8.0
	h.add_theme_constant_override("separation", 12)
	_bar.add_child(h)

	_start = Button.new()
	_start.name = "start"
	# **必须给一个够宽的最小宽度。** `expand_icon = true` 的按钮里，图标拿的是
	# "文字排完之后剩下的地方" —— 不给最小宽，按钮就按文字宽收紧，
	# 剩下 0 像素，那只牛头会**整个消失**（不报错，就是没了）。
	# 300 = 图标一格 96 + 「牛来操作系统」四到六个字 + 两边内边距。
	_start.custom_minimum_size = Vector2(300, UI.TASK_H - 16)
	_start.icon = UI.icon("start")
	_start.expand_icon = true
	_start.add_theme_constant_override("h_separation", 14)
	UI.button(_start, true, 22)
	_start.toggle_mode = true
	_start.toggled.connect(_menu_show)
	h.add_child(_start)

	_tasks = HBoxContainer.new()
	_tasks.name = "tasks"
	_tasks.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tasks.add_theme_constant_override("separation", 10)
	# **必须夹掉溢出**。BoxContainer 在空间不够时不会把子节点压到最小宽以下，
	# 它就让它们**超出容器往右长** —— 那样最后一颗按钮会盖到时钟上。
	# 夹一下的话最多是最后一颗被切掉一半，时钟不动（Windows 满了也是这样）。
	_tasks.clip_contents = true
	h.add_child(_tasks)

	# ---- 托盘：未读角标 + 时钟
	_unread = Label.new()
	_unread.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_unread.add_theme_stylebox_override("normal",
			UI.box(UI.C_KEY, Color(0, 0, 0, 0), 0, 8, 14))
	_unread.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(_unread)

	_clock = Label.new()
	_clock.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_clock.custom_minimum_size = Vector2(220, 0)
	_clock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(_clock)


## 开始菜单。**建好就藏着**，不是每次点了再 new ——
## 每次 new 要重跑一遍样式，样式就有两个出处了。
func _build_menu() -> void:
	_menu = Panel.new()
	_menu.name = "startmenu"
	_menu.visible = false
	_menu.add_theme_stylebox_override("panel", UI.box(UI.C_FACE, UI.C_KEY, 3))
	add_child(_menu)

	var v := VBoxContainer.new()
	v.name = "list"
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 10.0
	v.offset_right = -10.0
	v.offset_top = 10.0
	v.offset_bottom = -10.0
	v.add_theme_constant_override("separation", 4)
	_menu.add_child(v)

	var head := Label.new()
	head.name = "brand"
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_theme_stylebox_override("normal",
			UI.box(UI.C_WELL, Color(0, 0, 0, 0), 0, 0, 18))
	v.add_child(head)

	for a: Dictionary in APPS:
		var b := Button.new()
		b.name = "mi_" + String(a["id"])
		b.icon = UI.icon(String(a["icon"]))
		b.expand_icon = true
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(560, 92)
		b.add_theme_constant_override("h_separation", 18)
		UI.row(b, false)
		b.pressed.connect(func() -> void:
			_menu_show(false)
			open_app(String(a["id"])))
		v.add_child(b)

	var sep := ColorRect.new()
	sep.color = UI.C_LO
	sep.custom_minimum_size = Vector2(0, 3)
	v.add_child(sep)

	var off := Button.new()
	off.name = "mi_off"
	off.alignment = HORIZONTAL_ALIGNMENT_LEFT
	off.custom_minimum_size = Vector2(560, 92)
	UI.row(off, false)
	UI.tint(off, UI.C_KEY)
	off.pressed.connect(_shutdown)
	v.add_child(off)


func _build_toast() -> void:
	_toast = Label.new()
	_toast.name = "toast"
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	# **贴着底边居中，宽度跟着字走** —— 用 `BOTTOM_WIDE` 的话那块底板会
	# 横贯整个屏幕，一句「购买成功」拖着两千多像素的黑条，很难看。
	_toast.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_toast.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_toast.offset_bottom = -(UI.TASK_H + 30.0)
	_toast.modulate.a = 0.0
	_toast.add_theme_stylebox_override("normal",
			UI.box(Color(0.043, 0.055, 0.062, 0.92), UI.C_KEY, 3, 8, 26))
	add_child(_toast)


# ============================================================================
#  文字
# ============================================================================
func refresh_lang() -> void:
	for a: Dictionary in APPS:
		var id := String(a["id"])
		# 职级不够的**压暗一档**（图标本身也压暗）—— 看得见但明显是灰的，
		# 玩家知道"这儿有东西，但现在还轮不到我"。
		var ok := _can_open(a)
		if _shortcuts.has(id):
			# 桌面图标的名字用**小一档**（S_TINY）：Windows 的图标标题本来就比
			# 正文小，而且中文四个字在 S_BODY 档下正好顶破 280 的格子。
			UI.put(_shortcuts[id][1] as Label, tr(String(a["title"])), UI.S_TINY)
			UI.tint(_shortcuts[id][1] as Label, UI.C_KEY if ok else UI.C_DIM)
			(_shortcuts[id][0] as Button).modulate = (Color(1, 1, 1, 1) if ok
					else Color(1, 1, 1, 0.45))
		var mi := _menu.get_node_or_null(NodePath("list/mi_" + id)) as Button
		if mi != null:
			UI.put(mi, tr(String(a["title"])), UI.S_BODY)
			UI.tint(mi, UI.C_INK if ok else UI.C_DIM)
			mi.modulate = Color(1, 1, 1, 1) if ok else Color(1, 1, 1, 0.55)
	UI.put(_start, tr("OS_START"), UI.S_BODY)
	UI.tint(_start, UI.C_KEY)
	var brand := _menu.get_node_or_null(^"list/brand") as Label
	if brand != null:
		UI.put(brand, tr("MENU_STAFF"), UI.S_HEAD)
		UI.tint(brand, UI.C_KEY)
	var off := _menu.get_node_or_null(^"list/mi_off") as Button
	if off != null:
		UI.put(off, tr("OS_SHUTDOWN"), UI.S_BODY)
		UI.tint(off, UI.C_KEY)
	UI.face(_clock, UI.S_BODY)
	UI.tint(_clock, UI.C_INK)
	UI.face(_unread, UI.S_TINY)
	UI.tint(_unread, UI.C_WELL)
	UI.face(_toast, UI.S_BODY)
	UI.tint(_toast, UI.C_KEY)
	_menu_layout()
	for w: Control in _tabs:
		UI.put(_tabs[w] as Button, tr((w as WIN).title_key), UI.S_TINY)
		(w as WIN).refresh_lang()
	_tick()


func _on_locale(_code: String) -> void:
	refresh_lang()
	for id: String in _open:
		var c: Control = (_open[id] as WIN).content()
		if c != null and c.has_method("refresh_lang"):
			c.call("refresh_lang")


## 一秒一跳：时钟 + 未读角标。
func _tick() -> void:
	if _clock == null:
		return
	# `get_time_string_from_system()` 返回 "HH:MM:SS"，砍掉秒 ——
	# 秒每跳一下整条托盘都在闪，看着心慌。
	_clock.text = Time.get_time_string_from_system().substr(0, 5)
	var n := PlayersData.unread_count()
	_unread.visible = n > 0
	# **只印数字**：term5x7 那 69 个字形里没有叹号（memory/ui-text-label-i18n），
	# 而这块角标本来就是琥珀底，一个数字已经够醒目。
	_unread.text = "  %d  " % n


# ============================================================================
#  窗口
# ============================================================================
## 开一个 app。**已经开着就提到最前**（最小化了就还原），不开第二扇 ——
## 这五个 app 每个都只有一份数据，开两扇只会互相打架。
func open_app(id: String) -> void:
	if _leaving:
		return
	_menu_show(false)
	if _open.has(id):
		var old: Control = _open[id]
		if not old.visible:
			(old as WIN).restore()
			# 从任务栏收起来的状态弹回来 —— 屏幕上多出一扇窗，跟新开一扇一样响。
			play_sfx(S_APP, APP_DB)
		else:
			# **只是把已经看得见的那扇提到最上面，不响** —— 画面上没有东西
			# 出现或消失，配一声反而像点错了。
			raise(old)
		return
	var a := _app_of(id)
	if not a.has("src"):
		push_warning("os: 没有 %s 这个 app" % id)
		return
	# **职级不够就开不了。** 弹一句人话说清楚差在哪儿 ——
	# 图标点了没反应是最难受的那种。
	var need := int(a.get("rank", PDATA.Rank.INTERN))
	if not PlayersData.has_rank(need):
		say(tr("SHP_REQ") % PlayersData.rank_text_of(need))
		return

	var body: Control = (a["src"] as Script).new()
	var w: Control = WIN.new()
	_wins.add_child(w)
	w.desk = desk_rect()
	w.setup(id, String(a["title"]), String(a["icon"]), body, a["size"])
	# **先进树再 boot**：boot 里要建界面、连桌面的信号，
	# 那些都得在节点已经在树上之后才有意义。
	body.call("boot", self)

	var sz: Vector2 = w.size
	var d := desk_rect()
	w.position = Vector2(
			clampf(260.0 + CASCADE.x * _cascade, 0.0, maxf(0.0, d.size.x - sz.x)),
			clampf(70.0 + CASCADE.y * _cascade, 0.0, maxf(0.0, d.size.y - sz.y)))
	_cascade = (_cascade + 1) % 5

	w.closed.connect(_close_win)
	w.raised.connect(raise)
	w.shown_changed.connect(_sync_tab)
	_open[id] = w
	_add_tab(w)
	raise(w)
	play_sfx(S_APP, APP_DB)


# ============================================================================
#  其余按钮的点击音
# ============================================================================
## 用户令 2026-09-09：「os 其他没有音效的按钮使用 os_click.mp3」「只点击使用」。
##
## ## 为什么这次可以自动挂，而悬停音那次不行
##
## [[ui-hover-sound]] 里记着我做错过一次：给悬停音在 `Global` 上盯
## `node_added`，全作每颗按钮都响，被用户当场否掉。那次错在**范围** ——
## 用户说的是梦境那一屏的门标，我把它变成了全局规则。
##
## 这次用户说的就是「**OS** 其他没有音效的按钮」，范围本身就是「这一屏的全部」。
## 所以盯的是 `node_added` 但**只认自己的后代**（`is_ancestor_of`），
## 出了牛来 OS 一颗都不接 —— 制作引擎、值班室、楼层全不受影响。
## 自动挂在这里是对的，因为 app 的列表是**每次刷新重建**的
## （商店的货架、邮箱的信、文件浏览器的行），一处一处接必漏。
##
## ## 已经有专用音的按钮不会变成两声
##
## 买东西 / 领赏金 / 删信 / 开关窗都走 `play_sfx()`，跟点击音**共用一个
## 播放器**，所以同一帧里后放的会盖掉先放的。但两边谁先连上 `pressed`
## 是不定的（各处 `add_child` 和 `connect` 的先后不一样），光靠「后放的赢」
## 会时对时错。所以 `play_sfx()` 盖一个帧号，通用音看见同帧就**让路**：
##
##     点击音先放 -> 专用音后放盖掉它        净效果 = 专用音
##     专用音先放 -> 点击音看见同帧，不放    净效果 = 专用音
##
## 两种顺序结果一样，不用维护「哪些按钮要排除」的名单 —— 那种名单
## 一定会跟代码走散。
##
## 唯一会叠的是**关机**：那一声走 `Global.play_oneshot()`（另一个播放器，
## 因为它要活过切场景），盖不掉也让不了路。点一下「关机」听到的是
## 咔哒 + 关机音 —— 那个叠法是对的，不特殊处理。
func _on_node_added(n: Node) -> void:
	var b := n as BaseButton
	if b == null or not is_ancestor_of(b):
		return
	if not b.pressed.is_connected(_click):
		b.pressed.connect(_click)


func _click() -> void:
	# **不当场放，推到这一帧的末尾再决定。**
	#
	# 第一版是当场放、让专用音随后盖掉它。逻辑上「净效果 = 专用音」没错，
	# 但实际是 os_click **真的起播了**、几毫秒后才被换掉 —— 真设备上听得见
	# 那一小截头。用户就是这么发现的（「浏览器打开的时候是不是多播放了什么」）；
	# headless 是 Dummy 驱动，听不出来，靠打点才指认出来：
	# 同一帧里先 `_click` 后 `play_sfx`，两次都真的执行了。
	#
	# 推到帧末就没这回事：那时候专用音放没放已成定局，看一眼帧号，
	# 该让路就**压根不起播**。`call_deferred` 在本帧空闲末尾冲刷、帧号还没变，
	# 所以那道判断照样成立；这点延迟对玩家不可感。
	_click_now.call_deferred()


func _click_now() -> void:
	if _sfx_frame == Engine.get_process_frames():
		return                  # 这一帧有专用音 —— 让路，连播都不播
	if is_instance_valid(_sfx):
		_sfx.stream = S_CLICK
		_sfx.volume_db = CLICK_DB
		_sfx.play()


## 放一条本屏内的音。**每次都重设 stream** —— 几条流轮着用同一个播放器。
##
## **公开的**：各 app（商店买成功、邮箱领赏金）也从这儿放，走法同 `say()` ——
## 窗可能正被拖出屏幕或正在关闭，声音挂在窗里会跟着一起没。
func play_sfx(st: AudioStream, db: float) -> void:
	_sfx_frame = Engine.get_process_frames()
	if not is_instance_valid(_sfx):
		return
	_sfx.stream = st
	_sfx.volume_db = db
	_sfx.play()


func _close_win(w: Control) -> void:
	play_sfx(S_APP, APP_DB)
	_open.erase((w as WIN).app_id)
	if _tabs.has(w):
		(_tabs[w] as Button).queue_free()
		_tabs.erase(w)
	w.queue_free()
	if _act == w:
		_act = null
	# 关掉一扇之后把**还开着的最上面那扇**点亮，不然整个桌面没有焦点窗，
	# 看着像全都失活了。
	for i in range(_wins.get_child_count() - 1, -1, -1):
		var c := _wins.get_child(i) as Control
		if c != null and c != w and c.visible:
			raise(c)
			break


## 提到最前 + 只让它一个是激活态。
func raise(w: Control) -> void:
	if w == null or not is_instance_valid(w) or w.get_parent() != _wins:
		return
	_wins.move_child(w, -1)
	_act = w
	for id: String in _open:
		var o: Control = _open[id]
		(o as WIN).set_active(o == w)
	for k: Control in _tabs:
		_tab_paint(k)


func _add_tab(w: Control) -> void:
	var b := Button.new()
	b.name = "tab_" + (w as WIN).app_id
	b.icon = UI.icon(String(_app_of((w as WIN).app_id)["icon"]))
	b.expand_icon = true
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	# 380 x 5 + 间隔 = 1940，正好放得进 start(300) 和托盘(220) 之间剩下的 2004。
	# 字用**小一档**（S_TINY）：英文最长的 STAFF FILE 在这一档是 240 px，
	# 加图标 80 + 内边距 40 = 360，塞得进 380。用 S_BODY 的话是 300+120=420，超。
	b.custom_minimum_size = Vector2(380, 0)
	b.add_theme_constant_override("h_separation", 14)
	b.clip_text = true
	UI.put(b, tr((w as WIN).title_key), UI.S_TINY)
	UI.button(b)
	b.pressed.connect(func() -> void:
		# 点当前激活的那颗 = 收起来（Windows 就是这个手感）
		if w.visible and _act == w:
			(w as WIN).minimize()
		elif not w.visible:
			(w as WIN).restore()
		else:
			raise(w))
	_tasks.add_child(b)
	_tabs[w] = b
	_tab_paint(w)


func _sync_tab(w: Control) -> void:
	_tab_paint(w)
	if not w.visible and _act == w:
		_act = null


## 任务栏那颗按钮的样子：激活 = 琥珀边，最小化了 = 压暗。
func _tab_paint(w: Control) -> void:
	if not _tabs.has(w):
		return
	var b: Button = _tabs[w]
	var on: bool = w.visible and _act == w
	UI.button(b, on)
	UI.tint(b, UI.C_KEY if on else (UI.C_INK if w.visible else UI.C_DIM))


func _app_of(id: String) -> Dictionary:
	for it: Dictionary in APPS:
		if String(it["id"]) == id:
			return it
	return {"icon": ""}


## 这个 app 现在开得了吗（职级够不够）。
func _can_open(a: Dictionary) -> bool:
	return PlayersData.has_rank(int(a.get("rank", PDATA.Rank.INTERN)))


# ============================================================================
#  开始菜单
# ============================================================================
func _menu_layout() -> void:
	if _menu == null:
		return
	# 高度按内容算：六行 92 + 分隔 + 标题 + 内边距。
	_menu.size = Vector2(600, 92.0 * (APPS.size() + 1) + 150.0)
	var vp := get_viewport_rect().size
	_menu.position = Vector2(10, vp.y - UI.TASK_H - _menu.size.y - 6)


func _menu_show(on: bool) -> void:
	if _menu == null:
		return
	_menu.visible = on
	if _start.button_pressed != on:
		_start.set_pressed_no_signal(on)
	if on:
		_menu_layout()
		move_child(_menu, -1)      # 压在窗口和任务栏之上


# ============================================================================
#  提示 / 广播
# ============================================================================
## 弹一句。连点两下要**重新计时**而不是叠两条 tween ——
## 叠的话第一条到点会把还该亮着的那句提前淡掉（老几屏同）。
func say(msg: String) -> void:
	if _toast == null:
		return
	UI.put(_toast, msg, UI.S_BODY)
	UI.tint(_toast, UI.C_KEY)
	# 换了字就要重新量宽 —— 见 `_build_toast()` 里那段。
	_toast.reset_size()
	if _toast_tw != null and _toast_tw.is_valid():
		_toast_tw.kill()
	_toast.modulate.a = 1.0
	_toast_tw = create_tween()
	_toast_tw.tween_interval(TOAST_HOLD)
	_toast_tw.tween_property(_toast, "modulate:a", 0.0, 0.5)


## 有人写了存档。托盘的未读角标 + 所有开着的窗一起重读。
func note_save_changed() -> void:
	_tick()
	# **职级可能刚变了**（记忆消除器清档、以后可能有的就地升职）——
	# 桌面图标和开始菜单的"灰不灰"要跟着改。
	refresh_lang()
	save_changed.emit()


# ============================================================================
#  输入
# ============================================================================
## 点在哪扇窗上就把哪扇提到最前。**不吃事件**，见文件头。
func _input(e: InputEvent) -> void:
	var mb := e as InputEventMouseButton
	if mb == null or not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	var p := get_global_mouse_position()
	# 点在开始菜单或任务栏之外 -> 收起开始菜单（同所有桌面系统）
	if _menu.visible and not _menu.get_global_rect().has_point(p) \
			and not _bar.get_global_rect().has_point(p):
		_menu_show(false)
	for i in range(_wins.get_child_count() - 1, -1, -1):
		var c := _wins.get_child(i) as Control
		if c != null and c.visible and c.get_global_rect().has_point(p):
			if c != _act:
				raise(c)
			return


func _unhandled_input(e: InputEvent) -> void:
	if _leaving:
		return
	if e.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		# ESC 一层层退：开始菜单 -> 最上面那扇窗 -> 关机。
		# 一下直接退出去的话，玩家想关个菜单就被弹回卧室了。
		if _menu.visible:
			_menu_show(false)
			return
		if _act != null and is_instance_valid(_act):
			_close_win(_act)
			return
		_shutdown()


## 关机 = 回家里那间屋。
func _shutdown() -> void:
	if _leaving:
		return
	_leaving = true
	_menu_show(false)
	# **走 Global 不走 _sfx**：这条 3.34 秒，而下面淡出 0.8 秒就换场景了，
	# 挂在这一屏上会被掐掉四分之三。Global 是 autoload，不随场景释放。
	Global.play_oneshot(S_OS_CLOSE, OS_CLOSE_DB)
	await SCENE_FADE.play_out(self, LEAVE_FADE)
	get_tree().change_scene_to_file(BACK_SCENE)
