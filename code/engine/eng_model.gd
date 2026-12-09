extends RefCounted

## 制作引擎（规划沙盒）的**数据模型** —— 默认值 / 补全 / 增删 / 校验。
##
## **纯数据**：不碰磁盘（那是 eng_store.gd）、不碰节点（那是各个 page_*.gd）。
## 项目就是一个 Dictionary，跟导出的 game.js 里 `window.GAME` 的字段**一一对应**
## （engine_web/engine.js 读的就是这套结构），导出时只做三件事：
## 去掉编辑器私有字段、把资源 id 换成相对路径、加 meta。
##
## ## 用户令（2026-09-07）对应的字段
##
##     页 1  标志 + 特效                    logo
##     页 2  主页写死 4 颗按钮 + 点击特效      menu.buttons.{start,custom,extras,quit}
##     页 3  电话台词 5 夜 + 特效             phone.nights[0..4]
##     页 4  房间节点图 + 门线（进攻速度）     rooms / edges / doors / office
##     页 5  玩偶：路径 + 站位 + 权重 + 时间   toys[id].{path,nodes,levels}
##
## 「一个场景多张图自动动画」= 到处都是的 image_set：{images:[id], interval:秒}。
##
## ## 坐标约定
##
##   rooms[*].pos / office.pos    节点图上的坐标（像素，缩放 1 时），也是地图布局的来源
##   office.doors.*.button        办公室**图片像素**里的中心 + 宽高
##   toys[*].nodes[房间].x/y      **那间房图片像素**里的中心；scale 乘在贴图原尺寸上
##   toys[*].nodes[door_L/R].x/y  办公室图片像素（门口站位）
##   toys[*].nodes[*].rot / flip  旋转（度，顺时针）/ 左右翻转
##   office.doors.*.button.rot    门按钮也能转；icon / icon_on = 自己的图标
##   rooms.*.map_button           地图上那颗机位按钮的图（icon / icon_on），不给就画默认那颗
##                                （**没有灯**：2026-09-11 用户令「删除灯按钮 不需要灯」，见 ensure() 末尾）
##   office.doors.*.area          关门暗板（没放关门图时画的那块），null = 按办公室大小自动算
##   menu.buttons.*.sound / sound_hover     这颗按钮**自己的**点击音 / 悬停音（空 = 用 audio.click / hover）
##   office.doors.*.button.sound / sound_open   关门音 / 开门音（空 = 用 audio.door / door_open）
##   rooms.*.map_button.sound     切到这一台的声音（空 = 用 audio.cam_switch）
##   bgm.*                        背景音乐：每一夜、自定义夜、开场、6 点、游戏结束、结局、选关页、幕后
##                                （主菜单那首还是 menu.music）—— 见 BGM_SLOTS
##   logo.layout / menu.layout / hud / toys[*].jumpscare.{fit,x,y,s}
##                                **1280x720 画布上的摆放**，见下面 `lay()` 那段

const VERSION := 1
const NIGHTS := 5

const EFFECTS_ENTRANCE: Array[String] = ["none", "fade", "flicker", "glitch", "static", "zoom", "typewriter"]
const EFFECTS_CLICK: Array[String] = ["none", "flash", "glitch", "shake", "static", "fade", "zoom"]
const EFFECTS_CAPTION: Array[String] = ["none", "typewriter", "fade", "glitch", "static"]
const BLOCKED_MODES: Array[String] = ["previous", "start", "random"]
const MOVE_EFFECTS: Array[String] = ["static", "none"]
const AMBIENTS: Array[String] = ["static", "glitch", "none"]
const UNLOCKS: Array[String] = ["always", "after_5"]
## 监控怎么翻上来 / 放下去（用户令 2026-09-12「添加监控上下翻动触发条件」）。
## click = 点那条「监控」（**默认，老作品打开来一切照旧**）；hover = 鼠标碰到就翻，
## 本作正片（code/cam.gd）和 boss 战用的就是这个手感；both = 两个都算。
## 键盘（空格 / C）是另一条开关 camera.flip_key，跟这里互不影响。
const FLIP_BYS: Array[String] = ["click", "hover", "both"]
## 夜班画面上那几块字：画字还是画图（用户令 2026-09-12）。见 hud_style()。
const HUD_MODES: Array[String] = ["text", "image"]
## 耗电那排格子最多几格（engine.js 的 usage() 上限）—— 一档一张图
const USAGE_MAX := 5
const LANGS: Array[String] = ["zh", "en"]
const SIDES: Array[String] = ["L", "R"]
## 全局声音槽（第 6 步「音效」那一组，顺序就是那一组里的顺序）。
##
## 2026-09-12 用户令「fnaf引擎可以自定义点击或者交互效果音效 以及背景音乐」：
##   · 加了 `hover`（鼠标移到能点的东西上）和 `door_open`（开门；空着就用 `door` 那一声）；
##   · **`menu_music` 从这里拿掉了**：主菜单音乐原来有两个槽（第 2 步 `menu.music` 和这里），
##     运行时这里的赢、第 2 步那个静默失效。现在只剩 `menu.music`，老作品在 `ensure()` 里搬过去
##     （`_move_menu_music`），背景音乐统一在「背景音乐」那一组里设（见 BGM_SLOTS）。
##
## **按钮自己设了声音就用按钮自己的**（menu.buttons.*.sound 之类），没设才落到这里，
## 这里也空着才用 engine.js 合成的替身音 —— 三层，一层一层往下落。
const AUDIO_SLOTS: Array[String] = ["click", "hover", "door", "door_open", "cam_open",
	"cam_close", "cam_switch", "ambient", "jumpscare", "six_am", "power_out", "phone_ring",
	"static", "blocked"]

## 背景音乐槽（第 6 步「背景音乐」那一组）。**一个槽一首，循环放**；空着 = 这一屏不放音乐。
##
##     night_1..5    那一夜的夜班（跟 `audio.ambient` 环境音一起放，两个不打架）
##     custom        自定义夜那一晚
##     intro         每夜开场那几秒（「第 n 夜 / 12 AM」）
##     six_am / game_over / ending    三个结算屏
##     custom_menu / extras           自定义夜选关页 / 幕后 —— **空着就接着放主菜单那首**
##                                    （它们是从主菜单点进去的子页面，突然没声音像卡住了）
##
## 表跟 `audio` 一样是「键 -> 资源 id」的平铺字典，所以 `_collect` / `_uses` 按同一条规矩认它。
const BGM_SLOTS: Array[String] = ["night_1", "night_2", "night_3", "night_4", "night_5", "custom",
	"intro", "six_am", "game_over", "ending", "custom_menu", "extras"]

## 特效名 -> i18n key（下拉里显示的字）。
const FX_KEY := {
	"none": "FE_FX_NONE", "fade": "FE_FX_FADE", "flicker": "FE_FX_FLICKER",
	"glitch": "FE_FX_GLITCH", "static": "FE_FX_STATIC", "zoom": "FE_FX_ZOOM",
	"typewriter": "FE_FX_TYPEWRITER", "flash": "FE_FX_FLASH", "shake": "FE_FX_SHAKE",
	"previous": "FE_BLK_PREV", "start": "FE_BLK_START", "random": "FE_BLK_RANDOM",
	"always": "FE_UNLOCK_ALWAYS", "after_5": "FE_UNLOCK_AFTER5",
	"zh": "FE_LANG_ZH", "en": "FE_LANG_EN", "L": "FE_SIDE_L", "R": "FE_SIDE_R",
	"click": "FE_FLIP_CLICK", "hover": "FE_FLIP_HOVER", "both": "FE_FLIP_BOTH",
	"text": "FE_HUD_MODE_TEXT", "image": "FE_HUD_MODE_IMAGE",
}
## 耗电那排格子的「文字模式」其实是「默认那几格」，下拉里得换个说法
const USAGE_MODE_KEY := {"text": "FE_HUD_MODE_BARS", "image": "FE_HUD_MODE_IMAGE"}


static func image_set(interval := 0.2) -> Dictionary:
	return {"images": [], "interval": interval}


# ================================================================ 摆放
## 用户令 2026-09-10：「显示位置 旋转 大小自定义」—— 标志页 / 主菜单 / 夜班画面上
## 那几块、跳杀图，都能挪、能改大小。
##
## 一件摆得动的东西存成 `{x, y, s}`：(x, y) 是它在 **1280x720 画布**上的锚点，
## s 是大小倍数（1 = 原来那么大）。**锚点是哪一点每件不一样**，照的是
## engine.js 原来写死的画法（左对齐的字锚在左边、居中的字锚在中间、
## 框子锚在中心 ……），所以：
##
##   **默认值 = 原来写死的那些数。** 旧项目 ensure() 补上这些字段之后，
##   打开、导出、玩起来都跟改之前一个像素不差。
##
## 画法和锚点的对应关系在两处，**改一处要改两处**：
##   engine_web/engine.js  真正画的那一份
##   code/engine/eng_stage.gd  编辑器里拖着摆的那一份
const STAGE_W := 1280.0
const STAGE_H := 720.0
## 主菜单那四颗按钮的 id（跟 menu.buttons 的键一样，顺序 = 从上往下）
const MENU_BTNS: Array[String] = ["start", "custom", "extras", "quit"]
## 夜班画面上能摆的那几块。**顺序就是编辑器里画的顺序**（后画的压在上面、先被点中）。
const HUD_KEYS: Array[String] = ["clock", "power", "monitor", "phone", "map", "cam_label", "rec"]
## 跳杀图怎么放：铺满（原来的样子）/ 原大居中 / 自己摆
const JS_FITS: Array[String] = ["cover", "center", "custom"]


static func lay(x: float, y: float, s := 1.0) -> Dictionary:
	return {"x": x, "y": y, "s": s}


## 标志页：标志图（锚在图框中心）、标题 / 副标题（居中的字，锚在中心）。
## 标题**只在没有标志图时才画**（原来就是这样），摆放照样存着。
static func logo_layout() -> Dictionary:
	return {"image": lay(STAGE_W * 0.5, STAGE_H * 0.4),
		"title": lay(STAGE_W * 0.5, STAGE_H * 0.42),
		"subtitle": lay(STAGE_W * 0.5, STAGE_H * 0.74)}


## 主菜单：标题（左对齐，锚在第一行的左端中线）+ 四颗按钮（左对齐，锚在字的左端中线）。
static func menu_layout() -> Dictionary:
	var d := {"title": lay(80.0, 110.0)}
	for i in MENU_BTNS.size():
		d[MENU_BTNS[i]] = lay(80.0, STAGE_H * 0.42 + i * 62.0)
	return d


## 夜班画面：
##   clock      右对齐的时间，锚在右端中线（下面那行「第几夜」跟着走）
##   power      左下的电量，锚在「剩余电量」那行左端中线（耗电格跟着走）
##   monitor    底下那条「监控」，锚在条子中心
##   phone      电话字幕框，锚在框中心
##   map        监控画面上的地图框，锚在框中心
##   cam_label  监控画面左上角的机位名，锚在左端中线
##   rec        监控画面右上角的红点，锚在红点圆心（REC 三个字跟着走）
static func hud_layout() -> Dictionary:
	return {"clock": lay(STAGE_W - 30.0, 70.0),
		"power": lay(30.0, STAGE_H - 96.0),
		"monitor": lay(STAGE_W * 0.5, STAGE_H - 25.0),
		"phone": lay(STAGE_W * 0.5, STAGE_H - 117.0),
		"map": lay(STAGE_W - 212.0, STAGE_H - 185.0),
		"cam_label": lay(30.0, 38.0),
		"rec": lay(STAGE_W - 40.0, 38.0)}


## 夜班画面上这几块**长什么样**（用户令 2026-09-12「时间可以设置 0 1 2 3 4 5 6 点图片或者
## 文字模式并且可以设置字体　剩余电量 耗电 和耗电的图标都一样」）。摆在哪儿是 `hud`，
## 长什么样是这里，两份分开 —— 摆放台只管前者。
##
##   mode  text = 画字（原来的样子）/ image = 画图。
##         **图片模式下哪一张没放就退回画字**，所以「3 点用图、别的点用字」也做得到。
##   font  字体资源 id（ttf / otf / woff / woff2），null = 默认那套字
##   pics  一格一张图：时间是每个整点一张（`pics[h].icon`，h = 0..night.hours），
##         耗电格子是每一档一张（`pics[u - 1].icon`，u = 1..USAGE_MAX）
##   icon  只有一张的那两块：「剩余电量」/「耗电」**那几个字**换成图；
##         后面的百分数照样画字（数字是活的，图钉不住）
##
## **为什么一张图要包一层 `{"icon": ...}`**：`icon` 在 ASSET_KEYS 里，这样
## referenced_assets / asset_uses / 导出 / 清理没人用的，一处都不用改就认得它们。
## 直接写成 `["a1", "a2"]` 的话得叫 `images`，可那是「多张轮播」的意思，两码事。
static func hud_style() -> Dictionary:
	return {
		"clock": {"mode": "text", "font": null, "pics": []},
		"power": {"mode": "text", "font": null, "icon": null},
		"usage": {"mode": "text", "font": null, "icon": null},
		"usage_icon": {"mode": "text", "font": null, "pics": []},
	}


static func pic_slot() -> Dictionary:
	return {"icon": null}


## `hud_style` 里那两排图槽补到该有的长度（时间跟着 night.hours 走，耗电格子固定 5 档）。
## **ensure() 会调，页面每次重建也调** —— 「一晚几小时」是随时能改的，改完槽数就得跟着变。
static func pad_hud(p: Dictionary) -> void:
	var hs: Dictionary = p["hud_style"]
	_pad_pics(hs["clock"], hours_of(p) + 1)
	_pad_pics(hs["usage_icon"], USAGE_MAX)
	var labels: Array = p["night"]["hour_labels"]
	while labels.size() < hours_of(p) + 1:
		labels.append("%d" % labels.size())


static func hours_of(p: Dictionary) -> int:
	return maxi(1, int(p["night"].get("hours", 6)))


static func _pad_pics(st: Dictionary, n: int) -> void:
	var pics: Array = st["pics"]
	while pics.size() < n:
		pics.append(pic_slot())
	for i in pics.size():
		if not (pics[i] is Dictionary):
			pics[i] = pic_slot()


## 门按钮：位置 + 宽高（办公室图片像素）+ 旋转 + 自己的图标 + 自己的声音。
## `icon` = 平时那张，`icon_on` = 按下之后（门关着）那张；
## 只给 icon 不给 icon_on 的话，按下时在 icon 上盖一层颜色。
## `sound` = 关门那一声、`sound_open` = 开门那一声（用户令 2026-09-12）。null = 用全局的
## `audio.door` / `audio.door_open`；`door_open` 也空着就还是 `door` 那一声（原来开关同一声）。
static func _button(x: float, y: float) -> Dictionary:
	var r := _rect(x, y)
	r["rot"] = 0.0
	r["icon"] = null
	r["icon_on"] = null
	r["sound"] = null
	r["sound_open"] = null
	return r


static func _rect(x: float, y: float, w := 110.0, h := 90.0) -> Dictionary:
	return {"x": x, "y": y, "w": w, "h": h}


static func _door_side(x: float) -> Dictionary:
	return {
		"closed": image_set(0.2),
		"button": _button(x, 300.0),
		## 关门暗板 {x, y, w, h}（办公室图片像素，x/y 是中心）。**null = 按办公室
		## 大小自动算**（运行时原来就是这么兜底的），所以旧项目不受影响。
		"area": null,
	}


static func _phone_night() -> Dictionary:
	return {"lines": [], "effect": "typewriter", "audio": null, "delay": 2.0}


static func _screen(seconds := 0.0) -> Dictionary:
	var d := {"images": [], "interval": 0.2, "text": ""}
	if seconds > 0.0:
		d["seconds"] = seconds
	return d


## 全部默认值。`ensure()` 拿它补齐旧项目缺的字段，所以**加字段只加这里**。
static func defaults() -> Dictionary:
	var audio := {}
	for s in AUDIO_SLOTS:
		audio[s] = null
	var bgm := {}
	for s in BGM_SLOTS:
		bgm[s] = null
	var nights: Array = []
	for i in NIGHTS:
		nights.append(_phone_night())
	return {
		"version": VERSION,
		"id": "",
		"name": "",
		"created": "",
		"modified": "",
		"lang": "zh",
		## 导出到哪儿。**留空 = `<项目文件夹>/export`**（eng_export 现算）。
		## 存的是绝对路径，所以项目文件夹整个拷给别人时这一条多半要重设 ——
		## 拷过去打不开的话把它清空就回到默认。
		"export_path": "",
		"counters": {"room": 0, "toy": 0, "asset": 0},
		"assets": {},
		"logo": {"images": [], "interval": 0.2, "effect": "static", "title": "", "subtitle": "",
			"duration": 3.0, "skip": true, "bg": image_set(), "layout": logo_layout()},
		## title_image / buttons.*.icon：**用一张图代替字**（用户令 2026-09-11「主菜单的文字
		## 比如未命名这些的可以替换图片」）。null = 照旧画字。图怎么摆见 eng_stage 的
		## _menu_title_rect / _menu_btn_rect（跟 engine.js 的 Menu 逐句对应）。
		## buttons.*.sound / sound_hover：这颗按钮**自己的**点击音 / 悬停音（用户令 2026-09-12）。
		## null = 用全局的 audio.click / audio.hover。
		"menu": {"bg": image_set(), "music": null, "ambient": "static", "title_image": null, "buttons": {
			"start": {"label": "", "effect": "static", "icon": null, "sound": null, "sound_hover": null},
			"custom": {"label": "", "effect": "glitch", "icon": null, "sound": null, "sound_hover": null},
			"extras": {"label": "", "effect": "fade", "icon": null, "sound": null, "sound_hover": null},
			"quit": {"label": "", "effect": "flash", "icon": null, "sound": null, "sound_hover": null},
		}, "layout": menu_layout()},
		## 夜班画面上那几块的摆放（见 hud_layout()）
		"hud": hud_layout(),
		## ……以及长什么样：画字还是画图 + 字体（见 hud_style()）
		"hud_style": hud_style(),
		"phone": {"nights": nights, "line_seconds": 4.0, "ring": true},
		"office": {"images": [], "interval": 0.2, "w": 1280, "h": 720, "pan": true,
			"pos": {"x": 600.0, "y": 560.0}, "blackout": image_set(),
			"doors": {"L": _door_side(360.0), "R": _door_side(920.0)}},
		"rooms": {},
		"room_order": [],
		"edges": [],
		"doors": [],
		"toys": {},
		"toy_order": [],
		"night": {"hours": 6, "hour_seconds": 60.0,
			"hour_labels": ["12 AM", "1 AM", "2 AM", "3 AM", "4 AM", "5 AM", "6 AM"]},
		"power": {"enabled": true, "start": 100.0,
			"drain": {"base": 0.1, "door": 0.13, "cam": 0.1},
			"blackout_toy": "", "blackout_seconds": [10.0, 25.0]},
		## flip_by / flip_key：见 FLIP_BYS。**默认 = 原来写死的那套**（点条子翻 + 空格 / C 也能翻）
		"camera": {"flip_seconds": 0.35, "flip_by": "click", "flip_key": true,
			"static": true, "map_image": null},
		"custom_night": {"unlock": "always", "bg": image_set()},
		"extras": {"title": "", "images": [], "texts": []},
		"screens": {"intro": _screen(3.0), "six_am": _screen(4.0), "game_over": _screen(),
			"ending": _screen()},
		"audio": audio,
		"bgm": bgm,
		"ui": {"font": "", "ink": "#e8e8e8", "key": "#e9a85c"},
	}


static func new_room_data(name: String, pos: Vector2) -> Dictionary:
	return {"name": name, "code": "", "camera": true, "images": [], "interval": 0.5,
		"pos": {"x": pos.x, "y": pos.y}, "map_button": new_map_button()}


## 地图上那颗机位按钮（用户令 2026-09-12「游戏引擎每个监控地图每个房间应该是都有一个按钮
## 并且可以自定义材质」）。**一间房一颗**，玩家在监控里点它切机位。
##
## `icon` = 平时那张图，`icon_on` = 正在看这一台时那张；**两张都不给就画默认那颗**
## （深底 + 左边一道色条 + 机位编号，照本作平板上那套 CAM 按钮）。
## 只给 `icon` 不给 `icon_on` 的话，正在看的时候在 icon 上盖一层亮色 —— 同门按钮那条规矩。
static func new_map_button() -> Dictionary:
	# sound = 切到这一台时那一声（null = 用 audio.cam_switch），用户令 2026-09-12
	return {"icon": null, "icon_on": null, "sound": null}


## 取一间房的机位按钮设置。**老作品里没有这一项就当场补上** —— `ensure()` 已经补过一遍，
## 这儿是给"页面直接拿着房间字典改"的那几处兜底（拿到的是同一个字典，改了就存得下）
static func map_button_of(room: Dictionary) -> Dictionary:
	if not (room.get("map_button") is Dictionary):
		room["map_button"] = new_map_button()
	return room["map_button"]


static func new_toy_data(name: String) -> Dictionary:
	return {"name": name, "icon": null, "start": "", "levels": [1, 3, 5, 8, 12], "custom": true,
		"blocked": "previous", "nodes": {}, "path": [],
		## fit：cover = 铺满（原来的样子）/ center = 原大居中 / custom = 自己摆（x, y, s）。
		## custom 时 s 乘在**图片原尺寸**上，x / y 是图的中心（1280x720 画布）。
		"jumpscare": {"images": [], "interval": 0.1, "duration": 1.4, "sound": null,
			"fit": "cover", "x": STAGE_W * 0.5, "y": STAGE_H * 0.5, "s": 1.0},
		"move_effect": "static"}


## rot = 旋转（度，顺时针，-180..180）；flip = 左右翻转。**转和翻都绕着站位中心**。
static func new_toy_node(x: float, y: float) -> Dictionary:
	return {"images": [], "interval": 0.3, "x": x, "y": y, "scale": 1.0, "rot": 0.0, "flip": false}


static func new_path_edge(from: String, to: String) -> Dictionary:
	return {"from": from, "to": to, "weight": 1, "time": 6.0, "rand": [0.7, 1.4]}


static func new_door(room: String, side: String) -> Dictionary:
	return {"room": room, "side": side, "wait": 5.0, "wait_rand": [0.8, 1.2]}


## 新项目 = 默认值 + 用户令里的初始状态：**保安室 + 一个房间 + 两条门线**，
## 外加一只玩偶（起点在那间房、一条到左门的路），这样新建完立刻就能导出跑起来。
static func new_project(name: String, lang := "zh") -> Dictionary:
	var p := defaults()
	p["name"] = name
	p["lang"] = lang if lang in LANGS else "zh"
	var now := Time.get_datetime_string_from_system()
	p["created"] = now
	p["modified"] = now
	var rid := add_room(p, "", Vector2(600.0, 220.0))
	p["doors"] = [new_door(rid, "L"), new_door(rid, "R")]
	var tid := add_toy(p, "")
	var toy: Dictionary = p["toys"][tid]
	toy["start"] = rid
	toy["nodes"][rid] = new_toy_node(640.0, 400.0)
	toy["path"] = [new_path_edge(rid, "door_L")]
	# 整点 / 耗电格子那两排图槽（默认值里是空数组，长度跟着「一晚几小时」走）
	pad_hud(p)
	return p


## 补齐缺的字段（旧版本项目、手改过的 JSON）。**不覆盖已有值**。
static func ensure(p: Dictionary) -> Dictionary:
	_merge(p, defaults())
	# 每一夜的电话、每只玩偶、每间房也各补一遍（它们是数组/字典里的子结构，_merge 到不了）
	var nights: Array = p["phone"]["nights"]
	while nights.size() < NIGHTS:
		nights.append(_phone_night())
	for i in nights.size():
		if nights[i] is Dictionary:
			_merge(nights[i], _phone_night())
	for rid in p["rooms"].keys():
		if p["rooms"][rid] is Dictionary:
			_merge(p["rooms"][rid], new_room_data("", Vector2.ZERO))
	for tid in p["toys"].keys():
		if p["toys"][tid] is Dictionary:
			var t: Dictionary = p["toys"][tid]
			_merge(t, new_toy_data(""))
			while (t["levels"] as Array).size() < NIGHTS:
				(t["levels"] as Array).append(0)
			for nid in t["nodes"].keys():
				if t["nodes"][nid] is Dictionary:
					_merge(t["nodes"][nid], new_toy_node(0.0, 0.0))
			for e in t["path"]:
				if e is Dictionary:
					_merge(e, new_path_edge("", ""))
	for d in p["doors"]:
		if d is Dictionary:
			_merge(d, new_door("", "L"))
	for side in SIDES:
		_merge(p["office"]["doors"][side], _door_side(360.0))
	pad_hud(p)
	_drop_lights(p)
	_move_menu_music(p)
	# room_order / toy_order 跟字典对齐：漏的补上、多的去掉
	_sync_order(p, "rooms", "room_order")
	_sync_order(p, "toys", "toy_order")
	return p


## **灯整个删了**（用户令 2026-09-11「删除灯按钮 不需要灯」）。老项目里还留着的灯的数据
## 在这里摘掉：门的 `light`（开灯叠图）/ `light_button`（灯按钮）、电量的 `drain.light`、
## 声音槽 `audio.light`。不摘的话它们照样进 game.js，灯光图、灯按钮图标也还算「有人用」——
## 导出白带、清理也清不掉。图的**文件**不删，只是没人引用了，「清理没人用的」会收走。
static func _drop_lights(p: Dictionary) -> void:
	for side in SIDES:
		var d: Variant = (p["office"]["doors"] as Dictionary).get(side)
		if d is Dictionary:
			(d as Dictionary).erase("light")
			(d as Dictionary).erase("light_button")
	var dr: Variant = (p.get("power", {}) as Dictionary).get("drain")
	if dr is Dictionary:
		(dr as Dictionary).erase("light")
	var au: Variant = p.get("audio")
	if au is Dictionary:
		(au as Dictionary).erase("light")


## 主菜单音乐原来有**两个槽**：第 2 步的 `menu.music` 和第 6 步「音效」里的 `audio.menu_music`。
## engine.js 是 `A.menu_music || menu.music` —— 第 6 步那个赢，第 2 步那个设了也白设、还不报错。
## 2026-09-12 把第 6 步那个槽拿掉了，老作品在这里搬家：**`audio.menu_music` 有值就搬进
## `menu.music`（覆盖）**，因为原来游戏里响的就是它 —— 搬完玩起来一模一样。
static func _move_menu_music(p: Dictionary) -> void:
	var au: Variant = p.get("audio")
	if not (au is Dictionary) or not (au as Dictionary).has("menu_music"):
		return
	var id: Variant = au["menu_music"]
	if id is String and not String(id).is_empty() and p.get("menu") is Dictionary:
		p["menu"]["music"] = id
	(au as Dictionary).erase("menu_music")


static func _merge(dst: Dictionary, src: Dictionary) -> void:
	for k in src.keys():
		if not dst.has(k):
			dst[k] = (src[k] as Dictionary).duplicate(true) if src[k] is Dictionary \
					else ((src[k] as Array).duplicate(true) if src[k] is Array else src[k])
		elif dst[k] is Dictionary and src[k] is Dictionary:
			_merge(dst[k], src[k])


static func _sync_order(p: Dictionary, dict_key: String, order_key: String) -> void:
	var d: Dictionary = p[dict_key]
	var order: Array = p[order_key]
	var seen := {}
	var clean: Array = []
	for id in order:
		if d.has(id) and not seen.has(id):
			clean.append(id)
			seen[id] = true
	for id in d.keys():
		if not seen.has(id):
			clean.append(id)
	p[order_key] = clean


static func touch(p: Dictionary) -> void:
	p["modified"] = Time.get_datetime_string_from_system()


# ================================================================ 增删
static func next_id(p: Dictionary, kind: String) -> String:
	var c: Dictionary = p["counters"]
	c[kind] = int(c.get(kind, 0)) + 1
	var prefix: String = {"room": "r", "toy": "t", "asset": "a"}.get(kind, "x")
	return "%s%d" % [prefix, int(c[kind])]


static func add_room(p: Dictionary, name: String, pos: Vector2) -> String:
	var rid := next_id(p, "room")
	if name.is_empty():
		name = "%s %d" % [_default_name(p, "FE_ROOM"), int(p["counters"]["room"])]
	var r := new_room_data(name, pos)
	p["rooms"][rid] = r
	(p["room_order"] as Array).append(rid)
	renumber_codes(p)
	return rid


## 机位编号按 room_order 重排成 01 02 03 …（导出后监控按钮和键盘 1-9 用的就是这个）。
static func renumber_codes(p: Dictionary) -> void:
	var i := 0
	for rid in p["room_order"]:
		i += 1
		if p["rooms"].has(rid):
			p["rooms"][rid]["code"] = "%02d" % i


static func del_room(p: Dictionary, rid: String) -> void:
	if not p["rooms"].has(rid):
		return
	p["rooms"].erase(rid)
	(p["room_order"] as Array).erase(rid)
	p["edges"] = (p["edges"] as Array).filter(func(e): return e["a"] != rid and e["b"] != rid)
	p["doors"] = (p["doors"] as Array).filter(func(d): return d["room"] != rid)
	for tid in p["toys"].keys():
		var t: Dictionary = p["toys"][tid]
		t["nodes"].erase(rid)
		t["path"] = (t["path"] as Array).filter(func(e): return e["from"] != rid and e["to"] != rid)
		if t["start"] == rid:
			t["start"] = ""
	renumber_codes(p)


static func add_toy(p: Dictionary, name: String) -> String:
	var tid := next_id(p, "toy")
	if name.is_empty():
		name = "%s %d" % [_default_name(p, "FE_TOY"), int(p["counters"]["toy"])]
	p["toys"][tid] = new_toy_data(name)
	(p["toy_order"] as Array).append(tid)
	return tid


static func del_toy(p: Dictionary, tid: String) -> void:
	p["toys"].erase(tid)
	(p["toy_order"] as Array).erase(tid)
	if p["power"]["blackout_toy"] == tid:
		p["power"]["blackout_toy"] = ""


static func _default_name(p: Dictionary, key: String) -> String:
	# 新建东西的默认名跟着**项目**的语言走（不是编辑器界面的语言）——
	# 这个名字会出现在导出的游戏里。
	var zh := {"FE_ROOM": "房间", "FE_TOY": "玩偶"}
	var en := {"FE_ROOM": "Room", "FE_TOY": "Toy"}
	return String((en if p.get("lang", "zh") == "en" else zh).get(key, key))


## 两间房之间的物理连线（画在地图上 / 可一键复制成玩偶路径）。重复的不加。
static func toggle_edge(p: Dictionary, a: String, b: String) -> bool:
	if a == b:
		return false
	var edges: Array = p["edges"]
	for i in edges.size():
		var e: Dictionary = edges[i]
		if (e["a"] == a and e["b"] == b) or (e["a"] == b and e["b"] == a):
			edges.remove_at(i)
			return false
	edges.append({"a": a, "b": b})
	return true


static func has_door(p: Dictionary, room: String, side: String) -> bool:
	return find_door(p, room, side) >= 0


static func find_door(p: Dictionary, room: String, side: String) -> int:
	var ds: Array = p["doors"]
	for i in ds.size():
		if ds[i]["room"] == room and ds[i]["side"] == side:
			return i
	return -1


static func add_door(p: Dictionary, room: String, side: String) -> Dictionary:
	var i := find_door(p, room, side)
	if i >= 0:
		return p["doors"][i]
	var d := new_door(room, side)
	(p["doors"] as Array).append(d)
	return d


static func del_door(p: Dictionary, room: String, side: String) -> void:
	var i := find_door(p, room, side)
	if i < 0:
		return
	(p["doors"] as Array).remove_at(i)
	# 玩偶路径里进这扇门的边一起删 —— 门没了那条边就是死路
	var nid := "door_" + side
	for tid in p["toys"].keys():
		var t: Dictionary = p["toys"][tid]
		t["path"] = (t["path"] as Array).filter(func(e): return not (e["from"] == room and e["to"] == nid))


static func find_path_edge(toy: Dictionary, from: String, to: String) -> int:
	var path: Array = toy["path"]
	for i in path.size():
		if path[i]["from"] == from and path[i]["to"] == to:
			return i
	return -1


## 给玩偶加一条有向边。返回 "" = 成功，否则是拒绝理由的 i18n key。
static func add_path_edge(p: Dictionary, tid: String, from: String, to: String) -> String:
	var toy: Dictionary = p["toys"][tid]
	if from == to:
		return "FE_ERR_SELF_LOOP"
	if is_door_node(from):
		return "FE_ERR_FROM_DOOR"
	if is_door_node(to) and not has_door(p, from, door_side(to)):
		return "FE_ERR_NO_DOOR"
	if find_path_edge(toy, from, to) >= 0:
		return "FE_ERR_DUP_EDGE"
	(toy["path"] as Array).append(new_path_edge(from, to))
	if String(toy["start"]).is_empty():
		toy["start"] = from
	if not toy["nodes"].has(from) and not is_door_node(from):
		toy["nodes"][from] = new_toy_node(640.0, 400.0)
	if not toy["nodes"].has(to):
		toy["nodes"][to] = new_toy_node(640.0, 400.0) if not is_door_node(to) \
				else new_toy_node(360.0 if door_side(to) == "L" else 920.0, 420.0)
	return ""


static func del_path_edge(p: Dictionary, tid: String, from: String, to: String) -> void:
	var toy: Dictionary = p["toys"][tid]
	var i := find_path_edge(toy, from, to)
	if i >= 0:
		(toy["path"] as Array).remove_at(i)


## 把页 4 的物理连线复制成这只玩偶的路径（双向），门线也一起带上。
static func copy_map_to_path(p: Dictionary, tid: String) -> int:
	var n := 0
	for e in p["edges"]:
		if add_path_edge(p, tid, e["a"], e["b"]).is_empty():
			n += 1
		if add_path_edge(p, tid, e["b"], e["a"]).is_empty():
			n += 1
	for d in p["doors"]:
		if add_path_edge(p, tid, d["room"], "door_" + d["side"]).is_empty():
			n += 1
	return n


static func is_door_node(id: String) -> bool:
	return id == "door_L" or id == "door_R"


static func door_side(id: String) -> String:
	return "L" if id == "door_L" else "R"


static func room_name(p: Dictionary, rid: String) -> String:
	if p["rooms"].has(rid):
		return String(p["rooms"][rid]["name"])
	return rid


## 节点在界面上显示的名字（房间名 / 左门 / 右门 / 保安室）。
static func node_label(p: Dictionary, nid: String) -> String:
	if nid == "door_L":
		return String(TranslationServer.translate("FE_SIDE_L"))
	if nid == "door_R":
		return String(TranslationServer.translate("FE_SIDE_R"))
	if nid == "office":
		return String(TranslationServer.translate("FE_OFFICE"))
	return room_name(p, nid)


static func toy_name(p: Dictionary, tid: String) -> String:
	if p["toys"].has(tid):
		return String(p["toys"][tid]["name"])
	return tid


# ================================================================ 资源引用
## 值是单个资源 id 的那几个键（图集 `images` 是数组，另算）。
## `font` 也在里面：字体是资源（ttf / otf / woff / woff2），导出要带上、清理不能误删
## `sound_hover` / `sound_open`：按钮自己的悬停音 / 门按钮的开门音（2026-09-12）
const ASSET_KEYS: Array[String] = ["icon", "icon_on", "sound", "sound_hover", "sound_open", "audio",
	"music", "map_image", "title_image", "font"]
## 值是「槽名 -> 资源 id」平铺字典的那几个键：全局音效表 + 背景音乐表
const ASSET_TABLES: Array[String] = ["audio", "bgm"]


## 走遍整个项目，收集所有被引用的资源 id（导出只带这些、gc 只删不在这里的）。
static func referenced_assets(p: Dictionary) -> Dictionary:
	var out := {}
	_collect(p, out)
	return out


## 这个资源用在项目的哪几处。每一处是一串键（从项目根往下），比如 ["rooms", "r3", "images"]、
## ["audio", "door"]、["menu", "buttons", "start", "icon"]。文档树的预览拿去说「用在第几步」。
## **认资源的规矩跟 `_collect` 一模一样**（images 数组 / ASSET_KEYS 的单值 / audio 那张表），
## 改一处要改两处 —— 不然预览说「还没用上」、导出却带上了（或者反过来）。
static func asset_uses(p: Dictionary, aid: String) -> Array:
	var out: Array = []
	if not aid.is_empty():
		_uses(p, aid, [], out)
	return out


static func _uses(v: Variant, aid: String, path: Array, out: Array) -> void:
	if v is Dictionary:
		var d: Dictionary = v
		for k in d.keys():
			if k == "assets" or k == "counters":
				continue
			var val: Variant = d[k]
			if k == "images" and val is Array:
				if (val as Array).has(aid):
					out.append(path + [k])
			elif k in ASSET_KEYS and val is String:
				if String(val) == aid:
					out.append(path + [k])
			elif k in ASSET_TABLES and val is Dictionary:
				for s in (val as Dictionary).keys():
					if val[s] is String and String(val[s]) == aid:
						out.append(path + [k, s])
			else:
				_uses(val, aid, path + [k], out)
	elif v is Array:
		for i in (v as Array).size():
			_uses(v[i], aid, path + [i], out)


static func _collect(v: Variant, out: Dictionary) -> void:
	if v is Dictionary:
		var d: Dictionary = v
		for k in d.keys():
			if k == "assets" or k == "counters":
				continue
			var val: Variant = d[k]
			if k == "images" and val is Array:
				for id in val:
					if id is String and not id.is_empty():
						out[id] = true
			elif k in ASSET_KEYS and val is String and not String(val).is_empty():
				out[val] = true
			elif k in ASSET_TABLES and val is Dictionary:
				for s in (val as Dictionary).keys():
					var id: Variant = val[s]
					if id is String and not String(id).is_empty():
						out[id] = true
			else:
				_collect(val, out)
	elif v is Array:
		for item in v:
			_collect(item, out)


# ================================================================ 校验（图遍历）
## 返回 {"errors": [{key, args, go}], "warnings": [同]}。
## `go` = 层级树里的 id，控制台点一条消息就跳去选中它（Unity 控制台的做法）。
## error = 导出不了；warning = 能导出但玩起来大概率不对。
##
## 用户令：「使用图遍历保证监控室会被进攻」—— 每只玩偶从起点 BFS，
## 必须走得到 door_L / door_R 之一，而且进门那条边的房间要真有那扇门。
static func validate(p: Dictionary) -> Dictionary:
	var errors: Array = []
	var warnings: Array = []
	var rooms: Dictionary = p["rooms"]
	var toys: Dictionary = p["toys"]
	if rooms.is_empty():
		errors.append({"key": "FE_V_NO_ROOMS", "args": [], "go": "sec:rooms"})
	if (p["doors"] as Array).is_empty():
		errors.append({"key": "FE_V_NO_DOORS", "args": [], "go": "sec:rooms"})
	if toys.is_empty():
		errors.append({"key": "FE_V_NO_TOYS", "args": [], "go": "sec:toys"})
	for d in p["doors"]:
		if not rooms.has(d["room"]):
			errors.append({"key": "FE_V_DOOR_ROOM", "args": [String(d["room"])],
					"go": "sec:rooms"})
	if (p["office"]["images"] as Array).is_empty():
		warnings.append({"key": "FE_V_OFFICE_NO_IMG", "args": [], "go": "room:office"})
	if (p["logo"]["images"] as Array).is_empty() and String(p["logo"]["title"]).is_empty():
		warnings.append({"key": "FE_V_LOGO_EMPTY", "args": [], "go": "page:logo"})
	var visited_rooms := {}
	var night_active: Array = []
	for i in NIGHTS:
		night_active.append(false)
	for tid in p["toy_order"]:
		var t: Dictionary = toys[tid]
		var tname := String(t["name"])
		var start := String(t["start"])
		var path: Array = t["path"]
		if start.is_empty() or (not rooms.has(start) and not is_door_node(start)):
			errors.append({"key": "FE_V_TOY_NO_START", "args": [tname], "go": "toy:" + tid})
			continue
		# 边本身合法吗
		var bad := false
		for e in path:
			var a := String(e["from"]); var b := String(e["to"])
			if not rooms.has(a) or (not rooms.has(b) and not is_door_node(b)):
				errors.append({"key": "FE_V_BAD_EDGE", "args": [tname], "go": "toy:" + tid})
				bad = true
				break
			if is_door_node(b) and not has_door(p, a, door_side(b)):
				errors.append({"key": "FE_V_DOOR_BAD", "args": [tname, room_name(p, a),
						node_label(p, b)], "go": "toy:" + tid})
				bad = true
		if bad:
			continue
		var r := reach(p, tid)
		if not r["to_office"]:
			errors.append({"key": "FE_V_TOY_NO_PATH", "args": [tname], "go": "toy:" + tid})
		for nid in r["reachable"]:
			if not is_door_node(nid):
				visited_rooms[nid] = true
				var nd: Variant = t["nodes"].get(nid)
				if nd == null or (nd["images"] as Array).is_empty():
					warnings.append({"key": "FE_V_TOY_NO_IMG", "args": [tname, room_name(p, nid)],
							"go": "toy:" + tid})
		for nid in r["dead"]:
			warnings.append({"key": "FE_V_TOY_DEAD_NODE", "args": [tname, node_label(p, nid)],
					"go": "toy:" + tid})
		# 出边权重全 0（运行时会退成均匀随机，但作者多半不是这个意思）
		for nid in r["reachable"]:
			var outs := path.filter(func(e): return e["from"] == nid)
			if outs.is_empty():
				continue
			var sum := 0.0
			for e in outs:
				sum += maxf(0.0, float(e["weight"]))
			if sum <= 0.0:
				warnings.append({"key": "FE_V_WEIGHT_ZERO", "args": [tname, node_label(p, nid)],
						"go": "toy:" + tid})
		if (t["jumpscare"]["images"] as Array).is_empty():
			warnings.append({"key": "FE_V_TOY_NO_JS", "args": [tname], "go": "toy:" + tid})
		for i in NIGHTS:
			if int((t["levels"] as Array)[i]) > 0:
				night_active[i] = true
	for i in NIGHTS:
		if not night_active[i] and not toys.is_empty():
			warnings.append({"key": "FE_V_NIGHT_IDLE", "args": [i + 1], "go": "night:%d" % i})
	for rid in p["room_order"]:
		var r: Dictionary = rooms[rid]
		if (r["images"] as Array).is_empty():
			warnings.append({"key": "FE_V_ROOM_NO_IMG", "args": [String(r["name"])],
					"go": "room:" + rid})
		if not visited_rooms.has(rid) and not toys.is_empty():
			warnings.append({"key": "FE_V_ROOM_UNVISITED", "args": [String(r["name"])],
					"go": "room:" + rid})
	var bt := String(p["power"]["blackout_toy"])
	if not bt.is_empty() and not toys.has(bt):
		warnings.append({"key": "FE_V_BLACKOUT_TOY", "args": [], "go": "sec:toys"})
	return {"errors": errors, "warnings": warnings}


## 一只玩偶从起点出发的可达集。
## 返回 {"reachable": [节点], "to_office": bool, "dead": [路径里出现但到不了的节点]}
static func reach(p: Dictionary, tid: String) -> Dictionary:
	var t: Dictionary = p["toys"][tid]
	var start := String(t["start"])
	var path: Array = t["path"]
	var seen := {start: true}
	var queue: Array[String] = [start]
	var to_office := false
	while not queue.is_empty():
		var cur: String = queue.pop_front()
		if is_door_node(cur):
			to_office = true
			continue
		for e in path:
			if e["from"] == cur:
				var to := String(e["to"])
				if not seen.has(to):
					seen[to] = true
					queue.append(to)
	var mentioned := {}
	for e in path:
		mentioned[String(e["from"])] = true
		mentioned[String(e["to"])] = true
	var dead: Array = []
	for nid in mentioned.keys():
		if not seen.has(nid):
			dead.append(nid)
	return {"reachable": seen.keys(), "to_office": to_office, "dead": dead}


## 校验结果格式化成一行行的字（给状态栏 / 导出对话框）。
static func describe(items: Array) -> PackedStringArray:
	var out := PackedStringArray()
	for it in items:
		var tmpl := String(TranslationServer.translate(String(it["key"])))
		var args: Array = it["args"]
		var s := tmpl
		if not args.is_empty():
			# 参数数量跟模板对不上时别炸（翻译漏了一个 %s 的话）
			var n := tmpl.count("%s") + tmpl.count("%d")
			if n == args.size():
				s = tmpl % args
			else:
				s = tmpl + "  " + " / ".join(args.map(func(a): return str(a)))
		out.append(s)
	return out
