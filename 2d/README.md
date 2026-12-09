# Midnight at Marlow's —— 素材包说明

「玩具熊五夜后宫」类玩法（守夜 + 监控 + 关门关灯 + 电量）的**全套 2D 素材**。
全部图形由 [`_gen_horror_assets.py`](_gen_horror_assets.py) 程序化绘制，**原创设计**，
不含任何现有商业作品的角色、商标或美术资源，可自由修改、二次创作、商用。

- 基准分辨率 **1280×720**（`project.godot` 里把 `window/size/viewport_*` 设成这个）
- 办公室全景 **2048×720**（比屏幕宽，用来左右平移）
- 每个素材都有 `.svg`（矢量源，可用 Inkscape/编辑器改）+ `.png`（Godot 直接用）
- `manifest.json` 是机器可读清单：房间站位坐标、角色锚点、门洞坐标全在里面

重新生成（改了脚本后）：

```bash
python texture/_gen_horror_assets.py
```

---

## 1. 角色阵容（原创五人组）

| key | 中文 | 物种 | 配件 | 定位 |
|---|---|---|---|---|
| `marlow` | 玛洛熊 | 熊 | 礼帽 + 领结 + 麦克风 | 主吉祥物，行动最慢但最致命 |
| `cinder` | 烬猫 | 猫 | 铃铛项圈 + 吉他 | 走西侧，速度快 |
| `puddle` | 噗哒蛙 | 蛙 | 铙钹 | 走东侧，靠声音判断 |
| `ollie`  | 奥利鸮 | 鸮 | 提灯 | 会盯着摄像头，被看久了会加速 |
| `hollow` | 空壳玛洛 | 熊（褪色） | 破损头壳 | 断电/彩蛋角色 |

每个角色 9 张精灵 + 3 帧 jumpscare：

```
char/<key>/stand.png    360×380   站立（拿道具）  脚底锚点 (180,366)
char/<key>/walk.png     360×380   行走
char/<key>/lean.png     360×380   前倾逼近（针眼瞳）
char/<key>/slump.png    360×380   瘫软（"这里刚才有人"）
char/<key>/raise.png    360×380   举臂（准备扑）
char/<key>/door.png     560×640   门口半身特写   脚底锚点 (280,624)
char/<key>/peek.png     420×420   走廊尽头探头   头心锚点 (210,240)
char/<key>/head.png     256×256   脱下的空头（道具）
char/<key>/icon.png     128×128   UI 头像
jumpscare/<key>/1..3.png 1280×720 三帧：逼近 → 张口 → 全屏尖叫
```

站立图的角色实际高度 ≈ **310 px**（`figure_height`），把 `manifest.json` 里房间
slot 的 `scale` 直接乘上去就是该位置应有的大小。

---

## 2. 办公室（核心场景）

六张图**尺寸全部是 2048×720、坐标完全对齐**，直接同位置叠加即可：

| 文件 | 用途 |
|---|---|
| `office/room.png` | 底图（常态） |
| `office/blackout.png` | 断电后（几乎全黑，只剩轮廓） |
| `office/light/left.png` | 左走廊灯亮 → 叠在底图上 |
| `office/light/right.png` | 右走廊灯亮 |
| `office/door/left_closed.png` | 左门卷帘放下 |
| `office/door/right_closed.png` | 右门卷帘放下 |

图层顺序（从下往上）：

```
office/room → office/light/<side> → char/<key>/door → office/door/<side>_closed → fx/overlay/vignette_wide
```

门洞坐标（`manifest.json → office_layout`）：

| | x | w | top | bot |
|---|---|---|---|---|
| 左门 | 190 | 340 | 140 | 610 |
| 右门 | 1518 | 340 | 140 | 610 |

角色贴门口：把 `char/<key>/door.png` 的锚点 (280,624) 对到 `(x + w/2, bot)`，
即左门 `(360, 610)`、右门 `(1688, 610)`。

按钮面板中心：左 `(566, 250)`、右 `(1482, 250)`。做成 `Area2D`/`TextureButton`
点击区大约 112×190 即可；亮起状态用 `ui/button/door_on.png` / `ui/button/light_on.png` 叠在上面。

摄像机水平范围：`Camera2D.position.x` 在 `640 ~ 1408` 之间插值（鼠标靠边平移）。

---

## 3. 监控房间

11 个房间，全部 1280×720，**房间里没有画机器人**——角色由代码贴 slot，方便做移动 AI。

| 文件 | 房间 | slot 数 |
|---|---|---|
| `cam/cam01_stage.png` | 表演舞台 | 3（三个默认站位） |
| `cam/cam02_dining.png` | 用餐区 | 4 |
| `cam/cam03_party.png` | 派对角 | 3 |
| `cam/cam04_backstage.png` | 后台（备用头架 + 内骨架） | 3 |
| `cam/cam05_kitchen.png` | 厨房（可配 `ui/monitor/audio_only.png` 做"只有声音"） | 2 |
| `cam/cam06_west_hall.png` | 西走廊 | 4（由远及近） |
| `cam/cam07_west_corner.png` | 西走廊尽头（就是办公室门外） | 3 |
| `cam/cam08_east_hall.png` | 东走廊 | 4 |
| `cam/cam09_east_corner.png` | 东走廊尽头 | 3 |
| `cam/cam10_storage.png` | 储藏室 | 2 |
| `cam/cam11_arcade.png` | 游戏机厅 | 2 |

`manifest.json → cameras[i].slots[j] = {x, y, scale}`：`(x, y)` 是**脚底**位置，
`scale` 直接给 `Sprite2D.scale`（配合 `stand` 图 (180,366) 的锚点）。举例：

```gdscript
var slot := cam.slots[idx]
sprite.texture = load("res://texture/char/%s/stand.png" % key)
sprite.offset  = Vector2(-180, -366)      # 锚点挪到脚底
sprite.position = Vector2(slot.x, slot.y)
sprite.scale    = Vector2.ONE * slot.scale
```

走廊尽头（cam07 / cam09）出现角色时用 `_peek` 或 `_lean` 更有压迫感。

---

## 4. UI

```
ui/monitor/tablet_full.png     1280×720  ★ 监控平板·完全举起（带手套拇指，屏幕区镂空）
ui/monitor/tablet_full_nohands.png       同上，不画手
ui/monitor/tablet_glass.png    1280×720  可选的玻璃反光层（铺在画面上、平板下）
ui/monitor/tablet_lowered.png  1280×720  平板放下（只露上边缘），举起动画的起始帧
ui/monitor/frame.png   1280×720  监控外框（中间镂空，直接盖在 cam 图上）
ui/monitor/map.png      460×560  平面图，房间格子和 cam 编号一一对应
ui/button/tab_off.png      420×90   底部"拉起监控"标签
ui/button/cam/cam01..11_<state>.png     240×76  ★ 11 个摄像头按钮 × 4 态（见下）
ui/button/generic_[normal|hover|active].png   160×56  通用小按钮（不带编号）
ui/panel/camlabel_01..11.png           每个摄像头的英文标签（免字体，直接贴）
ui/button/door_[off|on].png         160×160  关门按钮
ui/button/light_[off|on].png        160×160  开灯按钮
ui/hud/power_frame.png      420×96   电量框
ui/hud/power_fill_[green|amber|red].png 388×38  电量条（用 clip 或 region 裁百分比）
ui/hud/usage_1..5.png       240×84   耗电格数（同时开门/灯/监控越多格数越高）
ui/hud/clock_panel.png      330×130  时钟底板
ui/hud/seg_0..9 / seg_colon / seg_am 七段数码管，自己拼 "12 AM"…"5 AM"
ui/hud/night_1..7.png       300×110  第 N 夜标题
ui/panel/logo.png             900×380  游戏 LOGO
ui/panel/dialog_panel.png     820×300  对话框
ui/panel/note_paper.png       520×680  纸条（新手引导/剧情）
ui/monitor/audio_only.png / ui/monitor/no_signal.png / ui/hud/warning_frame.png   全屏状态层
ui/icon/*.png            64×64   电量/摄像头/门/灯/时钟/警告/风扇/静音
ui/hud/rec_dot.png / ui/hud/signal_bars.png / ui/panel/cursor.png
```

> 界面里的英文全部是**画进图里的点阵字**，所以不需要额外字体资源。
> 中文文本请用 Godot 的 `Label` + 你自己的字体，叠在 `ui/panel/dialog_panel.png` 上。

### 摄像头按钮（`texture/ui/button/cam/`）

11 个摄像头，每个 4 张，共 **44 张**，统一 240×76：

```
ui/button/cam/cam01_normal.png    默认（青色描边）
ui/button/cam/cam01_hover.png     鼠标悬停（高亮 + 顶部反光）
ui/button/cam/cam01_active.png    正在查看（绿色描边 + 红色 REC 点）
ui/button/cam/cam01_off.png       该摄像头故障 / 无信号（灰掉 + 斜杠）
```

按钮上直接画好了编号和房间英文名（`CAM 07 / WEST CORNER`），不需要字体资源。
对应关系：01 STAGE · 02 DINING · 03 PARTY · 04 BACKSTAGE · 05 KITCHEN ·
06 WEST HALL · 07 WEST CORNER · 08 EAST HALL · 09 EAST CORNER · 10 STORAGE · 11 ARCADE。

`manifest.json` 里：
- `cam_buttons` 记了文件夹、尺寸、四个状态名
- `cameras[i].button_states` 是该摄像头四张图的路径
- `map.boxes` 是平面图上每个房间格子的矩形（想在 `ui/monitor/map.png` 上直接做点击区就用它）

代码见下面「按钮按下逻辑」。

### 监控平板怎么用

`ui/monitor/tablet_full.png` 的**屏幕区域是镂空的**，把摄像头画面放在它下面就行。图层从下到上：

```
cam/<id>.png  →  角色精灵  →  fx/static/alpha_0X  →  fx/scanlines
              →  ui/monitor/tablet_glass.png   →  ui/monitor/tablet_full.png
```

屏幕镂空区的四角坐标（`tablet_full` / `tablet_glass` / `tablet_lowered` 完全一致）：

| | x | y |
|---|---|---|
| 左上 | 88 | 44 |
| 右上 | 1192 | 44 |
| 右下 | 1214 | 592 |
| 左下 | 66 | 592 |

也就是画面可视区约 `x 88…1192`、`y 44…592`。摄像头画面按 1280×720 铺满整屏即可，
四周多出来的部分会被平板机身盖住。

举起 / 放下就是同一张图上下平移（`tablet_lowered.png` 只是把它整体下移 596px 的成品）：

```gdscript
@onready var tablet: Sprite2D = $UI/Tablet     # centered = false, position = (0, 720)

func toggle_tablet(up: bool) -> void:
	var tw := create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(tablet, "position:y", 0.0 if up else 720.0, 0.28)
	feed.visible = up                              # 画面跟着开关
```

平板举起时**看不见办公室**——这正是这类游戏的核心张力：你在看监控的时候，门口发生了什么你不知道。
配合 `fx/static/heavy_0X.png` 做切换摄像头时的一帧撕裂噪声。

---

## 5. 特效与瓷砖

```
fx/static/00..07.png        512×512  可平铺雪花噪点（8 帧循环）
fx/static/alpha_00..07.png  512×512  半透版，叠在画面上做信号噪声
fx/static/heavy_00..03.png 1280×720  切换摄像头时的撕裂强噪声
fx/overlay/scanlines.png / scanlines_fine.png  可平铺扫描线
fx/overlay/vignette*.png            暗角（720p 两档 + 2048 宽屏版）
fx/overlay/grain.png                256×256 可平铺胶片颗粒
fx/light/flash_white.png / flash_red.png    闪光
fx/light/glow_warm.png / glow_cyan.png      光晕
fx/light/light_cone.png           手电/门灯光锥
fx/prop/dust.png                 512×512 浮尘
fx/prop/oil_splat.png            机油飞溅
fx/overlay/glass_crack.png          玻璃裂纹（jumpscare 叠加）
fx/overlay/screen_curve.png         CRT 屏幕反光
fx/prop/fan_00..05.png           风扇扇叶 6 帧（办公室桌上那台）
tile/floor_check.png / wall_stripe.png / wall_wainscot.png / carpet.png / metal_plate.png
```

监控画面推荐叠法：

```
cam/<id>.png → fx/static/alpha_0X.png (α≈0.25, 每帧换图)
             → fx/overlay/scanlines.png (平铺)
             → ui/monitor/frame.png → ui/monitor/map.png
```

---

## 6. 其它场景图

```
screen/title.png       标题背景（店门口的夜）
screen/night_intro.png    每夜过场黑底
screen/win_6am.png        撑到 6AM 的日出
screen/gameover.png    Game Over
screen/blackout.png 断电全黑（配音乐盒）
```

---

## 7. 导入建议（Godot 4）

首次在编辑器里打开项目时 `.import` 会自动生成。几点建议：

- 这些图是**平滑矢量风**，保持默认 `Filter = Linear`（不要开 Nearest）
- `fx/static/*`、`fx/overlay/scanlines*`、`tile/*` 需要平铺 → 导入面板勾 **Repeat = Enabled**
- 全屏叠加层（vignette / scanlines / static）放 `CanvasLayer`，`Mode = Multiply / Add`
  可以用 `CanvasItemMaterial.blend_mode` 调
- 大图（office 2048×720、jumpscare 1280×720）建议保持 PNG，不用 `Lossy`

---

## 8. 目录一览

```
texture/
├─ _gen_horror_assets.py   ← 生成脚本（改这个再跑一次就能重出全套）
├─ manifest.json           ← 素材清单 + 站位/锚点/门洞坐标（路径已同步新结构）
├─ README.md
├─ office/          2  办公室底图 + 断电
│   ├─ door/        4  左右门 开/关 四张（全透明的是"开"）
│   └─ light/       2  左右走廊灯 overlay
├─ screen/          5  标题 / 过场 / 日出 / GameOver / 断电黑屏
├─ cam/            11  11 个监控房间
├─ char/            角色精灵，一角色一文件夹
│   ├─ marlow/      9   ├─ cinder/  9
│   ├─ puddle/      9   ├─ ollie/   9
│   └─ hollow/      9
├─ jumpscare/       每角色 3 帧，一角色一文件夹（1.png 2.png 3.png）
├─ ui/
│   ├─ button/      9  门/灯/监控标签 开关两态 + 通用按钮
│   │   └─ cam/     44  11 个摄像头按钮 × 4 态
│   ├─ monitor/     9  监控外框 / 平面图 / 平板 / 无信号
│   ├─ hud/         34  电量 / 耗电 / 时钟数码管 / 夜数 / 数字图集
│   ├─ icon/        8  小图标（不带 icon_ 前缀了）
│   └─ panel/       15  LOGO / 对话框 / 纸条 / 光标 / 摄像头标签
├─ fx/
│   ├─ static/      20  雪花噪点（00..07 / alpha_ / heavy_）
│   ├─ overlay/     8  扫描线 / 暗角 / 颗粒 / 裂纹 / CRT 反光
│   ├─ light/       5  光晕 / 光锥 / 闪光
│   └─ prop/        8  风扇帧 / 浮尘 / 机油
└─ tile/            5  可平铺贴图
```

> `_regen_assets.py` 是之前那个 2D 平台跳跃 demo 的素材脚本，与本套无关，可留可删。


---

## 9. 按钮按下逻辑（摄像头切换）

11 个按钮不用在编辑器里手摆，运行时从文件夹生成即可。把这个脚本挂在一个
`VBoxContainer`（或 `GridContainer`）上：

```gdscript
extends VBoxContainer

signal cam_selected(cam_id: String)

const DIR := "res://texture/ui/button/cam/"
const STATES := ["normal", "hover", "active", "off"]
const CAM_IDS := ["cam01", "cam02", "cam03", "cam04", "cam05", "cam06",
                  "cam07", "cam08", "cam09", "cam10", "cam11"]

var current := ""
var _btn := {}      # id -> TextureButton
var _tex := {}      # id -> {state: Texture2D}

func _ready() -> void:
	add_theme_constant_override("separation", 6)
	for id in CAM_IDS:
		_tex[id] = {}
		for st in STATES:
			_tex[id][st] = load("%s%s_%s.png" % [DIR, id, st])
		var b := TextureButton.new()
		b.pressed.connect(select.bind(id))     # bind 把 id 当参数传进去
		add_child(b)
		_btn[id] = b
	select("cam01")

func select(id: String) -> void:
	if id == current or not _btn.has(id):
		return                                  # already 选中就别重复切
	current = id
	_refresh()
	cam_selected.emit(id)

func _refresh() -> void:
	for k in _btn:
		var on: bool = (k == current)
		var b: TextureButton = _btn[k]
		b.texture_normal  = _tex[k]["active" if on else "normal"]
		b.texture_hover   = _tex[k]["active" if on else "hover"]
		b.texture_pressed = _tex[k]["active"]
		b.texture_disabled = _tex[k]["off"]

func set_offline(id: String, off: bool) -> void:
	_btn[id].disabled = off                     # 灰掉 = 用 _off 那张
```

关键点是 **`pressed.connect(select.bind(id))`**：`bind()` 把循环变量固化进去，
11 个按钮共用一个回调，不用写 11 个函数。

接收方（挂在平板 / 监控面板上）：

```gdscript
@onready var feed: Sprite2D = $Feed              # 摄像头画面
@onready var noise: Sprite2D = $Noise            # 切台噪声
@onready var buttons := $CamButtons

var _cams := {}                                   # cam01 -> manifest 里那条

func _ready() -> void:
	var f := FileAccess.open("res://texture/manifest.json", FileAccess.READ)
	var m: Dictionary = JSON.parse_string(f.get_as_text())
	for c in m.cameras:
		_cams[String(c.id).substr(0, 5)] = c
	buttons.cam_selected.connect(_on_cam_selected)

func _on_cam_selected(id: String) -> void:
	feed.texture = load("res://texture/" + String(_cams[id].file))
	_burst()

func _burst() -> void:                            # 切台时闪一下撕裂噪声
	noise.texture = load("res://texture/fx/static/heavy_%02d.png" % randi_range(0, 3))
	noise.modulate.a = 1.0
	create_tween().tween_property(noise, "modulate:a", 0.0, 0.18)
```

门 / 灯按钮同理，只是状态只有开关两种：

```gdscript
@onready var door_btn: TextureButton = %DoorLeft

func _ready() -> void:
	door_btn.toggle_mode = true
	door_btn.toggled.connect(_on_door_toggled)

func _on_door_toggled(on: bool) -> void:
	door_btn.texture_normal = load("res://texture/ui/button/door_%s.png"
		% ("on" if on else "off"))
	door_overlay.visible = on                     # office/door/left_closed.png
	GameState.power_drain = 1.0 + int(on) + int(light_on)   # 关门更费电
```
