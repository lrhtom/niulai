extends Node3D

## start.tscn 的根 —— 标题屏 HUILAI
##
## 背景是**真的 3D 渲染**：art/script/build_title.py 把牛来摆进办公室场景，
## 按视口原尺寸 2560x1600 渲一张单帧；art/svg/gen_title.py 再压暗、加上下暗幕、
## 把标题叠上去。按钮跟结算屏是同一套画法（gen_title.button_plate 抄自
## gen_gameover.button），两屏看着像同一台终端的两个界面。
##
## **2026-08-29 晚：这一屏不再是"菜单"，是一个能走的房间。**
## 用户令：把 UI 搬进 3D 场景 —— 玩家站在活动室里，按 WASD 走、鼠标转视角，
## 菜单项变成屋里七块发光的牌子，走过去用准星瞄住再点。
## 摆位（都在 start.tscn 的 hotspots 底下）：
##
## | 牌子 | 在哪 | 干什么 |
## |---|---|---|
## | START NIGHT   | 电梯门正前方，上面那块 | 开新的一局 |
## | CUSTOM NIGHT  | 同上，下面那块         | 自定义夜晚 |
## | HOW TO PLAY   | 左边那排桌子上方       | 帮助浮层（还是浮层，没另开场景） |
## | SETTINGS      | 右边那排桌子上方       | 设置屏 |
## | BEHIND THE SCREEN | 牛来雕像头顶       | **暂时没内容**，弹一句"敬请期待" |
## | QUIT          | 身后那面横幅墙上       | 退出 |
##
## 人怎么走、准星扫到了什么，全在 **code/roam.gd**（挂在 $player 上）；
## 这个脚本只接它的两个信号（focus_changed / activated）决定"点了之后干什么"。
## 原来那五颗 TextureButton 连同压暗背景的 scrim3d 一起从 .tscn 里删了，
## 那批底板贴图（2d/ui/button/ti_*.png）现在没人引用 —— 还留在硬盘上，
## 想清可以清，但 gen_title.py 还会出它们，先留着。
##
## HELP 是**浮层**不是另开场景，而且**可以翻页**（2026-08-28）：六页贴图
## 2d/screen/help_1..6.png 由 art/svg/gen_help.py 出 —— 第 1 页讲操作，
## 第 2~6 页一只角色一页，带头像和"怎么防"。
##
## **2026-08-29：帮助页的字也全部搬成 Label 了**，贴图里只剩边框 / 横线 /
## 头像凹槽，连页码（原来烤成 "PAGE n / 6"）都变成了 Label。
## 六页**共用同一组 Label**（$ui/help_layer/text 底下那一堆），翻页时换文案 + 挪 y ——
## 一页一组的话是六份节点，改版面要改六处，迟早漏一处。
##
## 左屏那一页（gen_screen_tabs.SECTIONS）是**另一份、压缩版**的同一件事：
## 那块屏才 508x236，放不下头像和长句，只留一句话的名册。

## 七块**立在屋里的牌子**（第七块「员工档案」浮在笔记本电脑上方）。
## 每块在 .tscn 里是一个 Area3D（第 2 物理层，
## 只挨射线打、自己不探测别人），底下挂一个 Label3D（字）和一个空的
## CollisionShape3D（准星的命中框）。
##
## **命中框故意在 .tscn 里留空、运行时才算**：英文 "STAFF FILE"
## 十个字符比中文「员工档案」宽出一大截 —— 写死一个尺寸，
## 切一次语言准星就跟字对不上了。见 _fit_hotspot()。
##
## key 复用原来那五颗按钮的 MENU_*，只新增一个 MENU_HOME ——
## 同一个词在两处各有一份译文，迟早走偏。
##
## 2026-09-03：「背后制作」那块（hs_behind，本来浮在牛来头上）**删掉了**，
## 内容搬进 home-behind_the_screen.tscn；它腾出来的位置由「回家」那扇门接手，
## 门摆在安全出口的镜像位置。CSV 里的 MENU_BEHIND 留着没删，
## 那个场景里多半还要用同一个词。
##
## **2026-09-06 又删了两块**（用户令）：
##
##   hs_staff  「员工档案」-> 改名**牛来操作系统**，搬到家里那台笔记本上
##             （home.gd 的 `laptop` 热点）。CSV 里 `MENU_STAFF` 的 key 没改、
##             只改了两列文案 —— staff/shop/mail 三个脚本都在用这个 key。
##             连带地，「邮箱有未读就在牌子后面挂个感叹号」那条提示
##             也一起搬到了那个热点上（见 home.gd 的 `_refresh()`）。
##   hs_help   「玩法说明」-> **不再需要**。每个兼职进门前那一页
##             （help_pre.tscn，Global.HELP_PRE）已经在讲同一件事。
##
## **六页帮助浮层的代码和贴图都留着没动**（`ui/help_layer`、`_on_help()`、
## `_turn()`、`_show_page()`、`2d/screen/help_1..6.png`）——
## 现在没有入口，等于休眠。要恢复的话，把 `hs_help` 那块牌子加回
## HOTSPOTS 和 start.tscn 的 hotspots 底下就行，别的一个字都不用改。
## **2026-09-08 又删了一块**（用户令「start 场景里面取消设置页面和进入按钮」）：
##
##   hs_settings 「设置」-> 设置搬到**主菜单**上去了，而且不再是一个场景，
##               是从左边滑进来的一层面板（`code/gate_settings.gd`）。
##               大厅里再留一块牌子等于同一件事有两个入口，
##               而其中一个还要先离场再回来。
##
## 那块 Area3D 连同它的 Label3D 一起从 start.tscn 里删了；
## `_on_settings()` 和 `SETTINGS_SCENE` 也跟着删了。
## CSV 里 `MENU_SETTINGS` 留着 —— 主菜单那颗按钮用的就是它。
const HOTSPOTS := {
	"hs_start": "MENU_START",
	"hs_home": "MENU_HOME",
	"hs_quit": "MENU_QUIT",
}

## 电梯车厢里那**八颗楼层按钮**。节点在 elevator/floors 底下，
## 做法跟外面七块牌子完全一样（Area3D + 空 CollisionShape3D + Label3D），
## 只有两点不同：
##
## 1. **按钮上的字两种语言一模一样**（B2 / B1 / 1F…6F），所以**钉死 term5x7**，
##    不跟 locale 换字体 —— 换了就是同一串字符在中英之间一大一小。
##    （同理见 ui-text-label-i18n 里字标 HUILAI 那条。）
## 2. **命中框留白要小得多**：八颗按钮竖排、间距只有 0.20 米，
##    照外面那套 0.24 的留白算，上下两颗的框会叠在一起，准星分不清点的是哪层。
##
## 点了之后干什么由 code/elevator.gd 的 ACT 表决定，这里只负责把点击转过去。
const FLOORS := ["f_6f", "f_5f", "f_4f", "f_3f", "f_2f", "f_1f",
		"f_b1", "f_b2"]

## 面板上那两颗宽键：模式开关 + 开门。跟楼层键同一套做法，
## 只是字要翻译（楼层号不用），所以走 _put3d 而不是 _put_floor。
const WIDE := ["f_free", "f_open"]

## B1 旁边那颗**「自由值班」开关**（用户令 2026-08-29）。跟八颗楼层按钮住在
## 一起、共用那套窄留白窄厚度的命中框，但**字要翻译**（"FREE MODE" / "自由值班"），
## 所以走 _put3d() 而不是 _put_floor()。
##
## 开着的时候底色换成琥珀 —— 一颗开关必须让人一眼看出它现在是开是关，
## 光靠状态行那句提示不够（提示 3 秒就退掉了）。
const FREE_SW := "f_free"
const OPENER := "f_open"

## 楼层按钮钉死的字体。**不能走 I18n.ui_font()** —— 那个跟着语言换。
const F_TERM: Font = preload("res://2d/ui/font/term5x7.fnt")

## ## 面板上的字是**真几何**，不是 Label3D（用户令 2026-08-30）
##
## 十颗按键 + 三块楼层名牌全部走 `TextMesh`：字被挤成有厚度的多边形、
## 贴在键帽上，转过去能看见侧面。原来那批 Label3D 是永远正对着的贴图面片，
## 从侧面看是一张纸。
##
## **字体只能用 cjk.ttf，不能用 term5x7.fnt**：TextMesh 是照字体的轮廓
## 挤出来的，而 `.fnt` 是点阵字、根本没有轮廓 —— 实测拿它做，TextServer
## 直接报 `_font_get_glyph_contours` 失败，整串字只出 1 个面。
## 好在 cjk.ttf 本身就是 12px 网格的点阵风 TTF（有真 glyf 轮廓），
## 挤出来是方块立体字，跟这游戏的调子对得上。
##
## 顺带解决了一件事：楼层号**天然两种语言一样大**了 —— 以前要靠
## 「钉死 term5x7」来保证，现在整块面板本来就只有这一个字体。
const F_MESH: Font = preload("res://2d/ui/font/cjk.ttf")
const MESH_FS := 56

## 字的**行盒高度**（米）。真正的墨迹大约是它的 66%（拉丁）/ 100%（汉字）。
const MESH_H_KEY := 0.083        ## 楼层键：键帽直径 0.124，墨迹约 0.055
const MESH_H_WIDE := 0.099       ## 宽键（开门 / 自由值班）
const MESH_H_TAG := 0.036        ## 按键下面那三块楼层名牌

## 字挤出来的厚度。**2.6 毫米** —— 真按键上的蚀刻就这么点，再厚像贴了块牌子。
const MESH_DEPTH := 0.0026

## 字面**贴在哪一层**。要让字的**背面刚好浮在承载面前面 0.3 毫米** ——
## 正好齐平的话两个面共面，会 z-fighting 闪烁。
##   键帽正面：cp 在 0.019、柱高 0.02 -> 0.029
##   宽键正面：cp 在 0.019、盒厚 0.022 -> 0.030
const MESH_Z_KEY := 0.0306
const MESH_Z_WIDE := 0.0316

## 命中框的**最小尺寸**。光按墨迹算的话，「1F」那种两个字符的键，
## 命中框会比键帽还小一圈，瞄准键帽边缘会打空。
const HIT_MIN_KEY := Vector2(0.135, 0.135)
const HIT_MIN_WIDE := Vector2(0.80, 0.16)

## 电梯脚本当类型用（见 `elevator` 那行的说明）。
const ELEV := preload("res://code/elevator.gd")

## 名字 -> 那块牌子的 Label3D。_ready() 里填满，之后刷新文案 / 换高亮都查它，
## 每次 get_node 一遍的话，切语言那下要走 12 次节点查找。
var _signs: Dictionary = {}

## 准星当前停在哪块牌子上（Area3D 或 null）。**要自己记一份**：
## 换语言时 _refresh_labels() 会把七块牌子全刷回常态色，
## 不记的话高亮就在切语言那一下丢了，得移开准星再移回来才回来。
var _focused: Node3D = null

## 七块牌子在 SIGN_NEAR 之外时的 pixel_size（= SIGN_H / 当前字号）。
## 切语言会换字号，所以它跟着 _put3d() 一起更新，不能写成常量。
var _sign_px := 0.0

## 名字 -> Area3D。开关命中层要用（外面的 START 只在门关着时可点，
## 八颗楼层按钮只在人已经在车里、门也关上之后才可点）。
var _areas: Dictionary = {}

## 楼层按键的**发光圈**和**键帽**（elevator/car/btn 底下）。
## 每颗圈在 _ready() 里 duplicate 一份自己的材质 —— .tscn 里九颗共用一份，
## 不复制的话点亮一颗会九颗一起亮。
var _rings: Dictionary = {}
var _caps: Dictionary = {}

## 面板上每一串字自己的材质。**必须一颗一份** —— .tscn 里十三个共用一份
## `M_engrave`，不复制的话准星扫到一颗会十三个一起变亮。
## （跟 `_rings` 那圈灯是同一个理由、同一套做法。）
var _txt_mats: Dictionary = {}

@onready var elevator: ELEV = $elevator
@onready var player: CharacterBody3D = $player
@onready var cam3d: Camera3D = $player/head/cam
## 界面在不在（空格切）。**要自己记一份**：帮助浮层关掉的时候要把 HUD 放回来，
## 但"放回来"得看用户有没有把界面收起来 —— 不记的话关掉浮层会把收起的 HUD
## 一起变回来，读作"空格失灵了"。
var _ui_shown := true

@onready var hud: Control = $ui/hud
@onready var hud_hint: Label = $ui/hud/hint
@onready var hud_hint2: Label = $ui/hud/hint2
@onready var hud_toast: Label = $ui/hud/toast

@onready var help_layer: Control = $ui/help_layer
@onready var help_panel: Sprite2D = $ui/help_layer/panel
@onready var btn_prev: TextureButton = $ui/help_layer/prev
@onready var btn_next: TextureButton = $ui/help_layer/next

## 帮助浮层那一组 Label。**它们挂在 $ui/help_layer/text 底下**，
## 那个 Control 的 offset 正好对齐底图（100,40 起、2360x1500），
## 所以下面所有坐标都可以直接照抄 art/svg/gen_help.py 里的版面常量。
##
## **这一整棵子树全是 mouse_filter = MOUSE_FILTER_IGNORE（.tscn 里 `mouse_filter = 2`）。**
## 这条不能改：`text` 铺满整张浮层底图，只要它不是 IGNORE，鼠标事件就停在它身上，
## 底下的 prev / next 一次都收不到 —— 表现是"箭头画得好好的，点了没反应"。
@onready var lbl_h_title: Label = $ui/help_layer/text/title
@onready var lbl_h_sub: Label = $ui/help_layer/text/sub
@onready var lbl_h_page: Label = $ui/help_layer/text/page
@onready var lbl_h_hint: Label = $ui/help_layer/text/hint

## 八个行槽。**六页共用**，翻页时换文案 + 挪 y，用不到的整行 hide 掉。
## 在 _ready() 里按名字取，**不写成 @onready 的数组字面量** ——
## `$ui/x` 的静态类型是 Node，塞进 Array[Control] 编译期就会被拦。
var h_rows: Array[Control] = []

## 九页贴图。用 preload：翻页要立刻出图，运行时 load 会卡一下。
const HELP_PAGES: Array[Texture2D] = [
	preload("res://2d/screen/help_1.png"),
	preload("res://2d/screen/help_2.png"),
	preload("res://2d/screen/help_3.png"),
	preload("res://2d/screen/help_4.png"),
	preload("res://2d/screen/help_5.png"),
	preload("res://2d/screen/help_6.png"),
	preload("res://2d/screen/help_7.png"),
	preload("res://2d/screen/help_8.png"),
	preload("res://2d/screen/help_9.png"),
]

## **`I18N` 是 preload 的脚本，不是那个 autoload。** 常量表达式里写不了
## `I18n.FONT_SIZE_BODY` —— autoload 是运行时挂在场景树上的节点，编译期折叠不了。
## preload 脚本资源之后就能当普通类访问它的 const，字号仍然只有 i18n.gd 一个出处。
## 运行时的方法调用照旧用 autoload `I18n`。跟 settings.gd / custom_night.gd 一个路子。
const I18N := preload("res://code/i18n.gd")

## 帮助页正文的排版常量。**必须跟 art/svg/gen_help.py 里同名的那几个一致** ——
## 底图上的两条横线和头像凹槽是按那边的数画的，这边算错一格，
## 文字就会压到横线上或者糊在头像脸上。
##
## LINE_H 是 112 而不是旧版的 54：中文一个字高 96（cjk.ttf@96），
## 54 的行距会让上下两行粘在一起。**别往回压。**
const HELP_BODY_Y := 300.0
const HELP_LINE_H := 112.0
const HELP_SEC_GAP := 20.0

## 九页的内容 —— 全是 i18n/ui.csv 的 key，**这里一个字面量都不许有**。
## 每页：[标题 key, [ [左栏小标题 key, [正文行 key…] ], … ] ]
##
## 角色页的标题**复用自定义夜晚那五个 key**（CN_NIULAI 等），不另起
## HELP_P2_TITLE —— 同一个角色名在两屏出现，两份译文迟早会走偏。
##
## 行数上限是 8（版面到页脚线只放得下这么多，gen_help.py 会核）。
## 想加第 9 行就得先把版面加高，别偷偷压行距。
## 九页的内容搬进了 `code/help_book.gd` —— 角色表（牛来 OS）要用同一批
## 文案，抄第二份正好是这张表自己警告过的"两份译文迟早走偏"。
## 这里保留 `PAGES` 这个名字，下面所有用法一个字都不用改。
const BOOK := preload("res://code/help_book.gd")
const PAGES := BOOK.PAGES

var _help_page := 0

## 副标题和提示两个 Label 的框（.tscn 里填的是**英文那版**的 offset_top /
## offset_bottom，跟 art/svg/gen_title.py 的 SUB_BAND / HINT_BAND 同一套数）。
## 中文那版由 `_nudge()` 整体抬 CJK_INK_NUDGE，理由见那个函数。
const SUB_BAND := Vector2(518.0, 646.0)
const HINT_BAND := Vector2(1446.0, 1574.0)

## 中文墨迹相对英文墨迹的**下沉量**，切中文时要把框抬这么多补回来。
##
## 8 = 4 + 4，两头各占一半，都是实测（2026-08-29，numpy 量真截图的包围盒）：
##   - term5x7@56：行高 64，字形从行顶起满 56 —— 墨迹中心比框中心**高** 4；
##   - cjk@96：行高 96，汉字从行顶起 8px 才开始、只有 88 高 —— 墨迹中心比框中心**低** 4。
## 两套字在同一个居中的框里，墨迹中心差 8px（基线差更大，8px 是中心差）。
##
## **不补会怎样**：切中文时整行往下掉一档，跟分隔线 / 按钮块的间距同时变 ——
## 版面是按最挤的中文那版排的，掉下去正好是往按钮那边掉。
const CJK_INK_NUDGE := -8.0

## 离场淡入黑幕的时长（2026-08-29 用户令：点 START / CUSTOM 都是 3 秒淡入）。
## 黑幕在淡的过程中会把鼠标全吃掉（black_in_out.gd 里那层 input_block），
## 所以这三秒里连点第二颗按钮也不会切两次场景 —— 不用另加防重入标志。
const LEAVE_FADE := 3.0

## 回家的门通向哪儿。**文件名带连字符**（home-behind_the_screen.tscn），
## 是用户建好的那个场景，别自作主张改成下划线。
const HOME_SCENE := "res://home-behind_the_screen.tscn"
## 主菜单（牛来科技公司门口）。「退出」这块牌子通向它，见 `_on_quit()`。
const GATE_SCENE := "res://gate.tscn"
const LOADER := preload("res://code/scene_loader.gd")

## 推开回家那扇门的关门声（用户令 2026-09-03）。
##
## **在淡黑的同一刻放**，不是切场景之后 —— 那三秒黑幕表达的就是"我走出去了"，
## 关门声压在这段上才读成"门在身后合上"。放到下一个场景里就晚了，
## 而且那边是另一棵场景树，这个播放器活不过去。
##
## 片子很短（8 KB），三秒黑幕足够放完，不会被切场景掐断。
const S_DOOR_CLOSE := preload("res://audio/sfx/door_close.mp3")

@onready var fade: Sprite2D = $ui/black_in_out

## 按钮文字的两档颜色。字搬到 Label 之后 hover 的高亮**丢了一半**：
## 底板贴图有 normal / hover 两张，会自己换；字不在贴图里了，
## 不手动改就只有框亮、字不亮，看着像只有半边响应。这两个值抄自
## gen_gameover.button 里原来烤字用的 ink 色，跟以前一模一样。
## 牌子在世界里的**行高**（米）。七块共用一个数，靠 pixel_size 现算：
## `pixel_size = SIGN_H / font_size`。这样英文档（term5x7@56）和中文档
## （cjk.ttf@96）渲出来一样高 —— 直接给两档字体填同一个 pixel_size 的话，
## 中文那版会大出 1.7 倍。
##
## 0.12 是被**最长的那条**卡出来的：英文 "BEHIND THE SCREEN" 十七个字符，
## term5x7 一个字符步进 48 像素 => 17 * 48 * (0.12/56) = 1.75 米宽。
## 那块牌子挂在 x=2.58 的雕像头顶，右墙内表面在 3.60，勉强塞得下；
## 再大一档（0.155）就是 2.26 米，一半插进墙里 —— 而它是绕 Y 转的广告牌，
## 转到某个角度就真的穿模了。**加新牌子前先按这个式子量一遍宽度。**
const SIGN_H := 0.12

## 描边粗细跟着字号走（字号的 14%）。写死一个像素数的话，
## 中文档（96）显得描边太细、英文档（56）太粗。
const SIGN_OUTLINE := 0.14

## 命中框比字**四周各放宽 12 厘米**、厚 0.5 米。
## 放宽是因为准星只有 12 像素，正好照字的包围盒做框，瞄起来像穿针；
## 0.5 米的厚度是给斜着走过来的人留的 —— 命中框不跟着广告牌转，
## 薄板在掠射角下会打不中。
const SIGN_PAD := 0.24
const SIGN_DEPTH := 0.5

## 电梯里那八颗楼层按钮用的留白和厚度。**两个都必须收窄**：
##
## - 留白：竖排间距只有 0.20 米，用外面那档 0.24 的话框高 0.36 > 间距，
##   上下两颗直接叠在一起。
## - 厚度：外面那档是 0.5 米的厚板（为了斜着走过来也打得到）。
##   在密排面板上这个厚度是**致命的** —— 人站在车里抬眼 1.62 米，
##   往下瞄 1.10 米那颗，射线会先从上面那颗的厚板侧面穿进去。
##   实测就是这样：瞄 f_1f 打中 f_2f、瞄 f_b1 打中 f_1f，整整错一格。
##   收成 0.06 米的薄片之后，射线只在面板那一层平面上判定，才对得上。
const SIGN_PAD_TIGHT := 0.09
const SIGN_DEPTH_TIGHT := 0.06

## 电梯面板上那些字的行高。**比外面那档小得多**：它们是**印在键帽上的**，
## 键帽直径才 0.124 米 —— 照外面 0.12 米的行高排，"B1" 两个字就有 0.21 米宽，
## 整整比键帽宽一圈，读起来像浮在按键前面的字而不是印上去的。
## 0.064 这一档，"B1" 宽 0.11 米，正好落在键帽里。
const SIGN_H_PANEL := 0.064

## 牌子的**最小观看距离**（米）。比这个近之后不再继续放大 ——
## 改成按 d / SIGN_NEAR 缩世界尺寸，屏幕上的大小就钉在 1.6 米那一档不动了。
##
## **不做会怎样**：走到电梯门口时人离牌子只剩 0.4 米，START NIGHT 会
## 铺满整个屏幕，字大到读不出来、屋子也全被挡住（实测截图就是这样）。
## 而这**不是边缘情况** —— 正对电梯直走过去就是这个位置。
##
## 1.6 米这一档，一行字约占屏幕高度的 8%（2560x1600 下约 128 像素），
## 看得清清楚楚又不挡视野。
##
## **命中框不跟着缩**（_fit_hotspot 用的是原始 pixel_size）：
## 瞄准的目标始终是牌子"真正的"那个大小，近了反而更好瞄。
const SIGN_NEAR := 1.6

## 牌子的两档颜色。3D 那边 shaded = false，modulate 就是最终颜色。
## 高亮那档**故意超过 1.0**：WorldEnvironment 的 glow_hdr_threshold 是 0.9，
## 超出去才会真的晕开一圈 —— 隔着半间屋也看得出准星扫在哪一块上。
## 按键外圈的灯色和亮度。三档：
##
## | 档 | 什么时候 | 读作 |
## |---|---|---|
## | 琥珀 2.6 | 选中了这一层（或模式开关开着） | 这就去 |
## | 亮红 3.1 | **刚按了一颗按不动的** | 你按了，但不行 |
## | 暗红 0.9 | **现在按不动**（用户令：全部按钮不能按下时发红光） | 别费劲 |
##
## 亮红和暗红分开是有必要的：一整面板都暗红的时候，玩家按了其中一颗，
## 得看得出"我这一下被系统收到了"，否则跟没按一样。
const RING_AMBER := Color(1.0, 0.72, 0.35)
const RING_RED := Color(1.0, 0.16, 0.10)
const E_LIT := 2.6
const E_DENY := 3.1
const E_OFF_RED := 0.9

const SIGN_INK := Color(0.5882, 0.8039, 0.8235)
const SIGN_HOT := Color(1.35, 1.13, 0.79)

## 邮箱有未读时员工档案那块牌子的颜色（琥珀，跟全项目"要注意"那一档同色）。
## 比 SIGN_HOT 暗一档 —— 那一档是"准星正瞄着"，两个不能撞。
const SIGN_MAIL := Color(0.9098, 0.6588, 0.3608)

## 关门声。见 S_DOOR_CLOSE。
var _sfx_door: AudioStreamPlayer


func _ready() -> void:
	fade.black_out(3.0)
	# 关门声的播放器。跟 elevator.gd 那几个一样代码建 ——
	# 场景是手摆的版面，能不碰就不碰。
	_sfx_door = AudioStreamPlayer.new()
	_sfx_door.name = "sfx_door"
	_sfx_door.stream = S_DOOR_CLOSE
	add_child(_sfx_door)
	help_layer.visible = false
	for i in 8:
		h_rows.append($ui/help_layer/text.get_node(NodePath("row%d" % i)) as Control)
	help_layer.gui_input.connect(_on_help_click)
	btn_prev.pressed.connect(_turn.bind(-1))
	btn_next.pressed.connect(_turn.bind(1))
	for nm in HOTSPOTS:
		_signs[nm] = $hotspots.get_node(NodePath(String(nm) + "/lbl")) as Label3D
		_areas[nm] = $hotspots.get_node(NodePath(String(nm))) as Area3D
	for nm in FLOORS + WIDE:
		# 一颗键的零件全在同一个 Area3D 底下：sh / bz / rg / cap(cp + lbl)。
		# **字挂在 cap 里**，按下去键帽和字一起沉（用户令：字要和模型一体）。
		var p: String = "panel/" + String(nm)
		var mi := elevator.get_node(NodePath(p + "/cap/lbl")) as MeshInstance3D
		_signs[nm] = mi
		_areas[nm] = elevator.get_node(NodePath(p)) as Area3D
		# 字的材质也要一颗一份（理由同下面那圈灯）。
		var tmat := mi.material_override
		if tmat:
			mi.material_override = tmat.duplicate()
			_txt_mats[nm] = mi.material_override
		var rg := elevator.get_node(NodePath(p + "/rg")) as MeshInstance3D
		var m := rg.get_active_material(0)
		if m:
			# **每颗单独 duplicate 一份材质**：.tscn 里十颗共用一份，
			# 不复制的话点亮一颗会十颗一起亮。
			rg.material_override = m.duplicate()
		_rings[nm] = rg
		_caps[nm] = elevator.get_node(NodePath(p + "/cap")) as Node3D
	# 走路和准星都在 roam.gd；这边只管"扫到了什么"和"点了之后干什么"。
	player.focus_changed.connect(_on_focus)
	player.activated.connect(_on_activated)
	elevator.state_changed.connect(_on_elev_state)
	elevator.depart.connect(_on_depart)
	elevator.free_toggled.connect(_on_free_toggled)
	elevator.lit_changed.connect(_on_lit)
	elevator.denied.connect(_on_denied)
	_on_elev_state(elevator.state)
	player.ui_toggled.connect(_on_ui_toggled)
	_refresh_labels()
	# **接单例的信号，而不是只在进场刷一次**：设置页改完语言回到这一屏，
	# 七块牌子的字、字体、字号和命中框都要跟着变。
	#
	# **牌子和帮助浮层共用这一条刷新链路**（回调里两个都刷）——
	# 分成两条连接的话，将来有人只断开一条，另一条就变成指向已释放对象的野连接。
	I18n.locale_changed.connect(_on_locale_changed)
	_show_page()
	_board()


## 是不是从别的楼层走回电梯来的。是的话直接站进车厢，不站在活动室里。
##
## **放在 _ready 的最后**：前面那一堆要先把电梯的信号接上、_on_elev_state
## 也要先按初始状态刷过一遍，否则 board_at 发出来的 state_changed 没人接，
## 牌子和显示屏还停在"门关着、等人来叫"。
##
## **读完立刻清空**。这是个跨场景的一次性交接，留着的话下一次从标题屏
## 正常开局也会被塞进电梯 —— 而且那时候没人会想到是上一趟从 2F 回来时留的。
func _board() -> void:
	var code: String = Global.board_from
	if code.is_empty():
		return
	Global.board_from = ""
	elevator.board_at(code)

## autoload 活得比场景久。**不断开的话**，这个场景被释放之后 I18n 那边还留着
## 一条指向已释放对象的连接，下次有人切语言就是一次
## "Attempt to call function on a previously freed instance"。
func _exit_tree() -> void:
	if I18n.locale_changed.is_connected(_on_locale_changed):
		I18n.locale_changed.disconnect(_on_locale_changed)


func _on_locale_changed(_code: String) -> void:
	_refresh_labels()
	# 帮助浮层就算现在没显示也要刷：藏着的 Label 不会自己重取，
	# 等下次点开 HOW TO PLAY 才发现还是上一门语言就晚了。
	_show_page()


## 刷一块牌子：文案 + 字体 + 字号 + 世界尺寸 + 命中框，**五件事一起做**。
##
## `l.font = null` 是合法的，表示"用引擎默认字体" —— 跟 Control 那边
## 必须 remove_theme_font_override() 才能退回默认不一样，Label3D 直接赋 null。
func _put3d(nm: String, key: String, pad: float = SIGN_PAD,
		depth: float = SIGN_DEPTH, height: float = SIGN_H) -> void:
	var l: Label3D = _signs[nm]
	# 这一屏自己 tr()，把引擎那套自动重翻关掉（理由同 _put()）。
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.text = tr(key)
	# 「邮箱有未读 -> 牌子后面挂个感叹号」那条（用户令 2026-08-30）
	# **2026-09-06 跟着「员工档案」一起搬到家里那台笔记本上了**，
	# 见 code/home.gd 的 `_refresh()`。这儿不再有牌子需要挂它。
	l.font = I18n.ui_font()
	var fs := I18n.ui_font_size(I18N.FONT_SIZE_BODY)
	l.font_size = fs
	l.outline_size = int(round(float(fs) * SIGN_OUTLINE))
	l.pixel_size = height / float(fs)
	# **颜色不在这儿定**：`_on_focus()` 每次准星移动都会把所有牌子按
	# `_base()` 刷一遍，写在这里的话第一次移动准星就被盖掉了。
	# 未读那一档的琥珀色统一由 `_base()` 给。
	l.modulate = _base(nm)
	l.outline_modulate = Color(0.02, 0.025, 0.035, 1.0)
	_fit_hotspot(_areas[nm] as Area3D, l, pad, depth)


## 把命中框按当前这行字的实际尺寸做出来。
##
## **不用 Label3D.get_aabb()**：那个网格是下一帧才按新文案重建的，
## 刚设完 text 就量，拿到的是上一版的尺寸（进场第一次更是零），
## 表现是"英文下准星对得上、切成中文就得瞄到字外面去"。
## `Font.get_string_size()` 是当场算的，没有这个时序问题。
## 一颗楼层按钮上的字。**是挤出来的几何，不是 Label**（见 F_MESH 那段）。
##
## 键面上印什么**直接从节点名推**（f_b1 -> B1、f_6f -> 6F）。以前是写死在
## .tscn 的 text 里；重建面板时那批 text 清空了，结果八颗键全是空白 ——
## 同一个字符串放两处迟早对不上，索性只留一处。
func _put_floor(nm: String) -> void:
	_put_mesh(nm, nm.substr(2).to_upper(), MESH_H_KEY, MESH_Z_KEY,
			SIGN_PAD_TIGHT, SIGN_DEPTH_TIGHT, HIT_MIN_KEY)


## 把一串字做成贴在按键上的立体几何，并按它的实际大小重算命中框。
##
## **每次都复用同一个 TextMesh 实例**（有就改、没有才新建）：切一次语言要重做
## 十串字，每次都 new 一个的话旧的那批要等 GC，而且换 mesh 实例会让 Godot
## 重新上传一次顶点缓冲。
func _put_mesh(nm: String, txt: String, height: float, z: float,
		pad: float, hit_d: float, hit_min: Vector2) -> void:
	var mi := _signs[nm] as MeshInstance3D
	if mi == null:
		return
	var tm := mi.mesh as TextMesh
	if tm == null:
		tm = TextMesh.new()
		mi.mesh = tm
	tm.font = F_MESH
	tm.font_size = MESH_FS
	tm.pixel_size = height / float(MESH_FS)
	tm.depth = MESH_DEPTH
	tm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tm.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	tm.text = txt
	mi.position.z = z
	_fit_mesh(_areas[nm] as Area3D, tm, pad, hit_d, hit_min)


## 按**这串字挤出来的真实包围盒**做命中框。
##
## 比 Label3D 那条路准：那边只能拿 `Font.get_string_size()` 估（那是排版
## 前进宽度、含左右边距，比墨迹宽一点），而 TextMesh 的 AABB 就是墨迹本身。
## 但因此**必须夹一个下限** —— 「1F」的墨迹只有 7.5 厘米宽，比 12.4 厘米的
## 键帽还窄，不夹的话瞄着键帽边缘会打空。
func _fit_mesh(hs: Area3D, tm: TextMesh, pad: float, depth: float,
		hit_min: Vector2) -> void:
	var ab := tm.get_aabb()
	var sh := hs.get_node(^"sh") as CollisionShape3D
	var box := sh.shape as BoxShape3D
	if box == null:
		# **每块牌子一个独立的 BoxShape3D**：共用一个 SubResource 的话，
		# 改一块的尺寸十几块一起变。
		box = BoxShape3D.new()
		sh.shape = box
	box.size = Vector3(maxf(ab.size.x + pad, hit_min.x),
			maxf(ab.size.y + pad, hit_min.y), depth)

func _fit_hotspot(hs: Area3D, l: Label3D, pad: float = SIGN_PAD,
		depth: float = SIGN_DEPTH) -> void:
	var f: Font = l.font if l.font != null else ThemeDB.fallback_font
	var px := f.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.font_size)
	var sh := hs.get_node(^"sh") as CollisionShape3D
	var box := sh.shape as BoxShape3D
	if box == null:
		# **每块牌子一个独立的 BoxShape3D**。在 .tscn 里共用一个 SubResource
		# 的话，改一块的尺寸七块一起变。
		box = BoxShape3D.new()
		sh.shape = box
	box.size = Vector3(px.x * l.pixel_size + pad,
			f.get_height(l.font_size) * l.pixel_size + pad, depth)


## 准星扫到 / 离开一块牌子。整轮七块都刷一遍而不是"关上一块、开这一块" ——
## 换语言那条路径也会走到这里，那时候七块刚被刷回常态色，增量改法会漏。
## 电梯状态一变就重排命中层。
##
## - 外面那块 START：**只有门关着的时候可点**。不关的话门开着还能再点一次，
##   会把正在跑的开门 tween 打断（request_open 里也挡了一道，这里是第二道）。
## - 车厢里那八颗楼层按钮：**只有人已经进来、门也关上了才可点**。
##   不关的话站在门外隔着门洞就能瞄到面板（准星够得着 3.4 米），
##   等于不用进电梯就能选楼层。
func _on_elev_state(s: int) -> void:
	var shut: bool = s == elevator.CLOSED
	(_areas["hs_start"] as Area3D).collision_layer = 2 if shut else 0
	# 牌子也一起收。它挂在门前 0.7 米处，门开着的时候正好悬在门洞中间、
	# 挡住车厢里的「第 n 夜」；而且"叫电梯"这件事在电梯已经开着时也没意义了。
	(_signs["hs_start"] as Label3D).visible = shut
	# 命中层只管"这颗键收不收点击"，跟灯色（_pressable）**不是一回事** ——
	# 锁着的楼层照样要收点击，否则按下去连「权限不足」都弹不出来。
	# 收不收点击只看一件事：**人在不在车里、电梯有没有在跑**。
	var live: int = (2 if s == elevator.RIDING or s == elevator.ARRIVED else 0)
	for nm in FLOORS + WIDE:
		(_areas[nm] as Area3D).collision_layer = live
	# 状态一变，"哪些键按不动"就变了 —— 灯得跟着重算。
	_refresh_lights()


## 走近了就别再放大（见 SIGN_NEAR）。每帧六次距离计算，可以忽略不计。
func _process(_dt: float) -> void:
	var eye := cam3d.global_position
	# **只钳外面那七块牌子**。电梯面板上的字是印在键帽上的实物，
	# 走近了跟着缩就等于字和按键脱开了 —— 那比"字太大"难看得多。
	for nm in HOTSPOTS:
		var l: Label3D = _signs[nm]
		l.pixel_size = _sign_px * minf(
				1.0, eye.distance_to(l.global_position) / SIGN_NEAR)


func _on_focus(hs: Node3D) -> void:
	_focused = hs
	for nm in _signs:
		var on: bool = hs != null and hs.name == nm
		var col: Color = SIGN_HOT if on else _base(nm)
		# 屋里那几块牌子还是 Label3D（面片），面板上的字是几何 —— 前者改
		# modulate，后者只能改材质。MeshInstance3D 上没有 modulate 这个属性。
		var l := _signs[nm] as Label3D
		if l != null:
			l.modulate = col
			continue
		_tint_mesh(String(nm), col)


## 给一串立体字上色。`col` 是给 Label3D 的 modulate 用的（会超过 1，
## 那是个乘数），当 albedo 要夹回 0..1。
##
## **亮不亮主要靠自发光那一档，不靠颜色**：车厢里只有一盏顶灯，光改 albedo
## 在暗处几乎看不出区别；把 emission 从 0.3 拉到 1.0 才有被瞄上了的感觉。
func _tint_mesh(nm: String, col: Color) -> void:
	var m := _txt_mats.get(nm) as StandardMaterial3D
	if m == null:
		return
	var c := Color(minf(col.r, 1.0), minf(col.g, 1.0), minf(col.b, 1.0))
	m.albedo_color = c
	m.emission = c
	m.emission_energy_multiplier = 1.0 if col == SIGN_HOT else 0.3


## 一块牌子**没被准星扫到时**该是什么颜色。
## 「自由值班」开着的时候常驻琥珀 —— 状态行那句提示 3 秒就退了，
## 只靠它的话玩家过一会儿就不知道自己到底开没开。
func _base(nm: String) -> Color:
	if nm == FREE_SW and elevator.free_mode:
		return SIGN_HOT
	# 「邮箱有未读 -> 员工档案那块牌子转琥珀」那条也跟着 hs_staff
	# 一起去了家里（2026-09-06）。`SIGN_MAIL` 这个颜色常量留着没删 ——
	# 牌子要是加回来，颜色规则也该照旧。
	return SIGN_INK


## 按键外圈那道光 = **选中态**，跟真电梯一样：按下去亮着，到站开门才灭。
## **同时只亮一颗**（elevator.lit 保证），模式开关另算 —— 它开着就常亮。
##
## 准星扫到的反馈走**字变色**（_on_focus 里的 SIGN_HOT），跟这道光分开：
## 两件事挤在同一个视觉信号上，玩家分不清"我瞄着它"和"我按了它"。
func _glow(nm: String, col: Color, energy: float) -> void:
	var rg := _rings.get(nm) as MeshInstance3D
	if rg == null:
		return
	var m := rg.material_override as StandardMaterial3D
	if m == null:
		return
	# 颜色**每次都写**，不能只在点亮时写：一颗键先报过红、后来被选中，
	# 不改回琥珀的话它会用红色发琥珀的亮度，读成"选中了但出错了"。
	m.emission = col
	m.emission_energy_multiplier = energy


## 这一颗按下去**有没有用**。只用来决定灯色，**不等于"收不收点击"**。
##
## 两件事故意不一样，别把它们并成一个：
##
## | | 命中层（_on_elev_state） | _pressable（灯色） |
## |---|---|---|
## | 1F / B1 在车里 | 2 收点击 | true → 灭 |
## | 2F..6F / B2 在车里 | **2 也收点击** | false → 红 |
## | 任何键，人不在车里 | 0 不收 | false → 红 |
##
## 锁着的楼层**必须照样收点击** —— 不收的话按下去连「权限不足」都弹不出来，
## 那才真是"点了没反应"。红灯的含义是"按了也去不了"，不是"按不着"。
func _pressable(nm: String) -> bool:
	var s: int = elevator.state
	if nm == OPENER:
		# 「开门」在车里没出发时是反悔、到站之后是出去，两种都能按。
		return s == elevator.RIDING or s == elevator.ARRIVED
	# 楼层键和模式开关：**到站之后只要没出去，一样能按**
	# （用户令 2026-08-29：到了别的楼层不出去就能继续选）。
	var in_car: bool = s == elevator.RIDING or s == elevator.ARRIVED
	if nm == FREE_SW:
		# 自定义夜要**正式员工以上**（用户令）。级别不够就常驻暗红，
		# 让人在按之前就看得出这颗轮不到自己 —— 而不是按下去才知道。
		return in_car and PlayersData.has_rank(elevator.SW_RANK)
	return in_car and elevator.is_reachable(nm)


## **整面板的灯一次算清楚**，不做增量。
##
## 灯的状态由四件事共同决定（电梯状态 / 选中了哪层 / 刚按了哪颗按不动的 /
## 模式开关开没开），增量改法迟早漏一种组合 —— 上一版就是分成 _on_lit 和
## _on_denied 两个循环各扫各的，运行中按一颗锁着的键会把选中的那颗扫灭。
func _refresh_lights() -> void:
	for nm in FLOORS + WIDE:
		var k := String(nm)
		if k == elevator.lit or (k == FREE_SW and elevator.free_mode
				and _pressable(k)):
			_glow(k, RING_AMBER, E_LIT)
		elif k == elevator.deny:
			_glow(k, RING_RED, E_DENY)
		elif not _pressable(k):
			_glow(k, RING_RED, E_OFF_RED)
		else:
			_glow(k, RING_AMBER, 0.0)


## 按下去的那一下把键帽压进去一点再弹回来。**只有 3 毫米** ——
## 真按键的行程就这么点，再多就像在弹钢琴。
func _press(nm: String) -> void:
	var cp := _caps.get(nm) as Node3D
	if cp == null:
		return
	var z0: float = cp.position.z
	var tw := create_tween()
	tw.tween_property(cp, "position:z", z0 - 0.003, 0.06)
	tw.tween_property(cp, "position:z", z0, 0.10)


## 模式开关拨动了：键面上的字要跟着换（显示的是**当前状态**），灯也要跟着。
func _on_free_toggled(on: bool) -> void:
	_put_mesh(FREE_SW, tr("EL_FREE_B" if on else "EL_FREE_A"),
			MESH_H_WIDE, MESH_Z_WIDE, SIGN_PAD_TIGHT, SIGN_DEPTH_TIGHT,
			HIT_MIN_WIDE)
	_refresh_lights()
	_on_focus(_focused)


func _on_lit(_nm: String) -> void:
	_refresh_lights()


func _on_denied(_nm: String) -> void:
	_refresh_lights()


## 楼层代号 -> 场景。**只有这一处知道哪个楼层对应哪个 .tscn** ——
## 电梯那边只知道「哪几层有出口」（elevator.EXIT_FLOORS）。两处都知道的话，
## 以后加一层要改两个文件，而且漏改一个不报错、只是按了没反应。
##
## **B1 不在表里**：它不是「切一个场景」那么简单，还要开夜、归位难度、
## 判自由值班（_on_start / _on_custom），单独一条路。
const FLOOR_SCENE := {
	"B2": "res://floor_scene/b2.tscn",
	"2F": "res://floor_scene/floor2.tscn",
	"3F": "res://floor_scene/f3/floor3.tscn",
	"4F": "res://floor_scene/f4/floor4.tscn",
	"5F": "res://floor_scene/f5/floor5.tscn",
	"6F": "res://floor_scene/f6/floor6.tscn",
}


## 电梯到站开门、该走了。
##
## B1 = 正片：开着「自由值班」去自定义夜那一屏，否则直接开这一夜。
## 其余楼层：查 FLOOR_SCENE 切过去。`custom` 对它们没意义，不看。
func _on_depart(custom: bool, code: String) -> void:
	if code == "B1":
		if custom:
			_on_custom()
		else:
			_on_start()
		return
	var path: String = String(FLOOR_SCENE.get(code, ""))
	if path.is_empty():
		# 电梯说这层有出口、这边却没登记场景 —— 两张表对不上了。
		# **不静默**：静默的表现是「门开了但什么都没发生」，最难查。
		push_error("floor: %s 在 elevator.EXIT_FLOORS 里，却没在 FLOOR_SCENE 里" % code)
		return
	# 兼职进门前先过一页帮助（用户令 2026-09-06）。四层里只有 4F 在表上 ——
	# 那一层整层就是那一班（有工钱、有胜负页），2F/3F/5F 的班在楼里另开一扇门。
	# 见 Global.HELP_PRE。
	await _leave(Global.help_pre_for(path))


func _on_activated(hs: Node3D) -> void:
	var nm := String(hs.name)
	if nm.begins_with("f_"):
		_press(nm)
		elevator.pick(nm)
		return
	match nm:
		# **START 现在只是"叫电梯"**（用户令 2026-08-29）：门开了人走进去、
		# 门关上，再在车里选 B1 才真的开始这一夜（elevator.depart -> _on_start）。
		"hs_start": elevator.request_open()
		"hs_home": _on_home()
		"hs_quit": _on_quit()


## 离场：**先把漫游停掉再淡黑幕**。
## 黑幕那层 input_block 是个 MOUSE_FILTER_STOP 的 Control，挡得住鼠标点击，
## 但**挡不住 WASD** —— 那是 roam.gd 直接 Input.is_key_pressed() 读的，
## 不走 GUI。不停的话这三秒里人还能走到另一块牌子前面（只是点不动），
## 而且鼠标一直是捕获状态，切到下一屏才放开，中间那三秒动不了光标。
##
## `after_black`：**黑透之后、切场景之前**要做的事（可不给）。开夜班走这里 ——
## 见 `_on_start` 里「先淡黑、再开夜」那段。
func _leave(path: String, after_black := Callable()) -> void:
	player.set_active(false)
	# **必须 await**：不等黑幕黑完就 change_scene_to_file，这个场景连同黑幕
	# 一起被释放，三秒淡入等于没写。
	await fade.black_in(LEAVE_FADE)
	if not is_inside_tree():
		return
	# 走加载页（用户令 2026-09-13）。`after_black` **挪到读完、马上要换的那一刻**：
	# 开夜（Global.start_night）一开钟就走、电就掉，放在后台读的那几秒前面，
	# 钟会在加载页上先走一截（night_card 进来才冻得住）
	await LOADER.change_scene(self, path, after_black)

## 给一个控件套上"当前语言"的字体 + 字号。**两件事必须一起做** ——
## term5x7 是 7px 字模、cjk.ttf 是 12px 原生，同一个字号下实际字高差 1.7 倍，
## 只换字体不换字号，切到中文这一行就会突然缩水一圈。
##
## `base_size` 填的是**英文那一档**（56 / 112），中文档（96 / 192）由 I18n 换算。
func _apply_font(c: Control, base_size: int) -> void:
	var f := I18n.ui_font()
	if f:
		c.add_theme_font_override("font", f)
	else:
		# **这句 remove 不能省**：I18n.ui_font() 返回 null 表示"该用引擎默认字体"，
		# 只在有字体时 add 的话，上一门语言留下的覆盖会赖着不走。
		c.remove_theme_font_override("font")
	c.add_theme_font_size_override("font_size", I18n.ui_font_size(base_size))


## 一个 Label = 一条 key + 一档字号。**这一屏自己负责翻译**，
## 所以要把引擎那套自动重翻关掉（auto_translate_mode = DISABLED）——
## 否则引擎拿已经翻好的中文再去查一次表，虽然查不到会原样返回（不出错），
## 但"谁在负责这个字符串"就变成两处了，以后排错要多绕一圈。
func _put(l: Label, key: String, base_size: int) -> void:
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.text = tr(key) if not key.is_empty() else ""
	_apply_font(l, base_size)


## 把一个**独占一行**的 Label 的框按当前语言摆正（见 CJK_INK_NUDGE）。
##
## 只给字标底下那两行用。**按钮和帮助页那些行不需要**：那些框比字高得多，
## 8px 的差落在框里看不出来；而这两行的上下都是硬邻居（分隔线、按钮块、画布底边），
## 差 8px 就直接吃掉八分之一的留白。
func _nudge(l: Label, band: Vector2) -> void:
	var dy: float = CJK_INK_NUDGE if I18n.is_cjk() else 0.0
	l.offset_top = band.x + dy
	l.offset_bottom = band.y + dy


## 五颗按钮的文案集中在这里设。**2026-08-29 已接上 tr()**，
## 五个 key 在 i18n/ui.csv 里（MENU_START / MENU_CUSTOM / MENU_HELP /
## MENU_SETTINGS / MENU_QUIT）。换语言之后由 `_on_locale_changed()` 再调一遍 ——
## 语言是运行时切的，Label 不会自己重取。
##
## ## 换中文时字体也得换
##
## 这五个 Label 在 .tscn 里挂的是 res://2d/ui/font/term5x7.fnt、font_size = 56。
## 那套点阵字**只有 ASCII，没有汉字** —— 直接塞中文会全变豆腐块。
## 中文那一档是 res://2d/ui/font/cjk.ttf + font_size **96**，
## 由 `_apply_font()` 走 I18n.ui_font() / ui_font_size(56) 换过去。
## 56 和 96 是配对的那一档：cjk 原生 12px 网格，96/12 = 8，正好等于
## term5x7 导出时的 SCALE=8，两者 ASCII 步进都是 48px，混排看不出接缝。
## **别猜别的数**：非整数倍会把点阵字糊掉。
##
## ## 加新文案前先量宽度（**中英两边都要量**）
##
## 底板 680 宽，两条导光带之间净宽 **652**，用户令是**左右各至少留 40px**，
## 所以墨迹**不能超过 572px**。
##
## - 英文 term5x7@56：一个字符步进 48px，墨迹 = 48n - 8 => **上限 12 个字符**。
##   现在是 11/12/11/8/4 个字符，最挤的 "CUSTOM NIGHT" 576-8=568px、左右各余 42px。
## - 中文 cjk@96：一个汉字 96px => **上限 5 个汉字**（480px、左右各余 86px）。
##   现在译文是 开始夜班(4) / 自定义夜班(5) / 玩法说明(4) / 设置(2) / 退出(2)，
##   最挤的"自定义夜班"正好卡在 5 字上限，还余 86px。
##
## 再长就得回 art/svg/gen_title.py 把 TI_BTN_W 调大重出底板 ——
## 那个脚本跑完会自己打一张留白自检表，照着看就行。
func _refresh_labels() -> void:
	# **先把基准 pixel_size 算好再刷**：以前它是 _put3d() 顺手写的，
	# 而 _put3d 现在也给电梯面板那颗开关用（行高不一样），
	# 顺手写的话基准值会被最后一次调用污染，外面七块牌子的近距离钳位就错了。
	_sign_px = SIGN_H / float(I18n.ui_font_size(I18N.FONT_SIZE_BODY))
	for nm in HOTSPOTS:
		_put3d(nm, HOTSPOTS[nm])
	for nm in FLOORS:
		_put_floor(nm)
	# 两颗宽键的字要翻译，所以走 _put3d；但命中框得跟楼层键一样窄，
	# 不然 0.5 米厚的板会挡住旁边楼层键的射线。
	# **模式开关上写的是当前状态**（用户令）：自由值班 / 自定义值班，
	# 不是"点这里开启…"那种祈使句。
	_put_mesh(FREE_SW, tr("EL_FREE_B" if elevator.free_mode else "EL_FREE_A"),
			MESH_H_WIDE, MESH_Z_WIDE, SIGN_PAD_TIGHT, SIGN_DEPTH_TIGHT,
			HIT_MIN_WIDE)
	_put_mesh(OPENER, tr("EL_OPEN"), MESH_H_WIDE, MESH_Z_WIDE,
			SIGN_PAD_TIGHT, SIGN_DEPTH_TIGHT, HIT_MIN_WIDE)
	_on_free_toggled(elevator.free_mode)
	_refresh_lights()
	_put(hud_hint, "ROAM_MOVE", I18N.FONT_SIZE_BODY)
	_put(hud_hint2, "ROAM_KEYS", I18N.FONT_SIZE_BODY)
	_put(hud_toast, "ROAM_SOON", I18N.FONT_SIZE_BODY)


	# 上面那轮把七块牌子全刷回了常态色。切语言的时候准星很可能正停在
	# 某一块上，得把它重新点亮 —— 不补这一句，高亮就在切语言那一下没了。
	_on_focus(_focused)

## 开新的一局，从第一夜起。
## start_night() 会把电量 / 时间 / 门的开关 / 玩偶位置 / 当前监控全部归位，
## 所以从结算屏一路退回标题再点开始，不会带着上一局的残留进去。
func _on_start() -> void:
	# **普通夜晚要把五只的难度打回默认**。不打回的话，玩过一次自定义夜晚
	# 之后再点 START NIGHT，带进去的还是上一次自定义的那套数值 ——
	# Global 是 autoload，切场景不会重置它，而 start_night() 只管电量/时间/
	# 门/玩偶位置，从来不碰 speed。
	# 牛来爸（father_speed）也在里面：他不进升职考核，但**正片是要出场的**
	# （NIGHT_SPEED 里有他那一行，前提是玩家买了他）。漏掉的话，玩过一次
	# 把他调成 0 的自定义夜之后，正片里他就再也不动了。
	for k in ["toy1_speed", "cats_speed", "wolf_speed", "mama_speed",
			"snack_speed", "father_speed"]:
		Global.set(k, 1.0)
	# 正片。**必须显式置回 false** —— Global 是 autoload，玩过一次自定义夜
	# 之后这个标记还留着 true，不清的话正片会沿用上一次的自定义数值。
	# （也是提醒页那一行写「第 N 夜」还是「值班」的判据。）
	Global.custom_night = false
	# **开存档里那一夜**。电梯面板显示的「第 n 夜」和 2F..6F 的解锁
	# 都是读存档，这里再读 Global.night 的话三者会各说各的
	# （Global.night 每次开进程都从 1 开始，不是进度）。
	var n := maxi(1, int(PlayersData.get_v("night")))
	# **先淡黑、再开夜，再去提醒页**（用户令 2026-09-13：「等屏幕完全黑下来后
	# 跳转到一个提醒天数的新场景」，提醒页演完自己进 main.tscn）。
	#
	# 原来是先 `start_night()` 再淡黑 —— `running` 一开钟就走、电就掉，淡黑那 3 秒
	# 白白算进了这一夜（custom_night.gd 的 _on_start 里记过这个小毛病）。提醒页
	# 上写着 00:00，进门之前就跑掉 3 秒对不上，所以这次顺序改成跟自定义夜一样。
	# 提醒页自己演的那几秒它会冻住钟和电，见 night_card.gd 文件头。
	await _leave(Global.NIGHT_CARD_SCENE, func(): Global.start_night(n))


## 自定义夜晚。那一屏自己会写 Global 的五个 *_speed 再切进主场景，
## 这里只负责把人送过去。
func _on_custom() -> void:
	await _leave("res://custom_night.tscn")


## 六页帮助浮层。**2026-09-06 起没有入口了**（「玩法说明」那块牌子按用户令删了，
## 那件事现在由每个兼职进门前的 help_pre.tscn 负责）。
## 整套代码和贴图都留着 —— 要恢复只需要把 `hs_help` 加回 HOTSPOTS
## 和 start.tscn，见文件头那段。
func _on_help() -> void:
	# 每次打开都从第 1 页起 —— 上次翻到第 5 页，下次进来还停在第 5 页，
	# 新玩家会以为帮助就是从"某只牛"开始的。
	_help_page = 0
	_show_page()
	_set_overlay(true)


## 翻页。**夹在两端不回绕**：回绕的话在第 6 页按"下一页"会跳回第 1 页，
## 看着像误触把浮层重置了。到头就把那颗箭头禁掉，按下去没反应也看得见。
func _turn(step: int) -> void:
	_help_page = clampi(_help_page + step, 0, HELP_PAGES.size() - 1)
	_show_page()


## 换一页：换底图 + 把这一页的文案 tr() 进那组共用的 Label + 重排行的 y。
##
## **每次都整页重排，不做增量**：段落数（第 1 页 5 段、角色页 4 段）和每段的行数
## 都不一样，行的 y 是一路累加出来的，只改文字不挪位置就会串行。
##
## 行的 y 算法**跟 art/svg/gen_help.py 的 row_tops() 必须一致** ——
## 那边靠这个算法判断"哪几行会撞到右上角的头像"并收窄那几行的限宽，
## 两边算出来不一样的话，自检表就在核一个假的版面。
func _show_page() -> void:
	help_panel.texture = HELP_PAGES[_help_page]

	var pg: Array = PAGES[_help_page]
	_put(lbl_h_title, pg[0], I18N.FONT_SIZE_TITLE)
	_put(lbl_h_sub, "HELP_SUBHEAD", I18N.FONT_SIZE_BODY)
	_put(lbl_h_hint, "HELP_CLOSE", I18N.FONT_SIZE_BODY)
	# 页码**不走 tr()** —— 数字没有语言之分，走翻译表等于往 ui.csv 里塞
	# 六条没意义的条目。但**字体仍然要跟着换**：两套点阵字的数字步进不一样，
	# 不换的话切到中文这一格会变形（跟 custom_night 那五个数字一个道理）。
	lbl_h_page.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	lbl_h_page.text = "%d / %d" % [_help_page + 1, PAGES.size()]
	_apply_font(lbl_h_page, I18N.FONT_SIZE_BODY)

	var secs: Array = pg[1]
	var y := HELP_BODY_Y
	var n := 0
	for si in secs.size():
		var sec: Array = secs[si]
		if si > 0:
			y += HELP_SEC_GAP
		var lines: Array = sec[1]
		for li in lines.size():
			if n >= h_rows.size():
				# 版面只有 8 个行槽。多写的行**宁可丢掉也不许挤进来** ——
				# 挤进来就是压在页脚线上，比少一行难看得多。
				push_warning("help 第 %d 页正文超过 %d 行，多的丢弃"
						% [_help_page + 1, h_rows.size()])
				break
			var row := h_rows[n]
			row.visible = true
			row.position = Vector2(row.position.x, y)
			# 左栏小标题**只写在这一段的第一行**，后面几行留空 ——
			# 每行都写一遍的话，一段四行就有四个 "DEFEND" 叠在左边。
			_put(row.get_node(^"k") as Label,
					sec[0] if li == 0 else "", I18N.FONT_SIZE_BODY)
			_put(row.get_node(^"t") as Label, lines[li], I18N.FONT_SIZE_BODY)
			y += HELP_LINE_H
			n += 1
	for i in range(n, h_rows.size()):
		h_rows[i].visible = false

	btn_prev.disabled = _help_page == 0
	btn_next.disabled = _help_page == HELP_PAGES.size() - 1
	# 禁用的按钮压暗一档，不然"点了没反应"会被当成 bug
	btn_prev.modulate.a = 0.35 if btn_prev.disabled else 1.0
	btn_next.modulate.a = 0.35 if btn_next.disabled else 1.0


## 浮层本身是个铺满屏幕、mouse_filter = STOP 的 Control，点哪儿都会落到它身上，
## 所以「点任意处关闭」不用另做全屏命中检测。它盖在四个按钮上面，
## 浮层开着的时候也点不到底下的按钮 —— 这正是要的。
##
## **翻页那两颗按钮不会被这条误伤**：它们是 help_layer 的子节点，
## GUI 事件先给鼠标下面最上层的控件，按钮吃掉了就轮不到这里。
## 所以点箭头翻页、点别处关闭，两件事不打架。
func _on_help_click(e: InputEvent) -> void:
	var mb := e as InputEventMouseButton
	if mb and mb.pressed:
		_set_overlay(false)
		help_layer.accept_event()


## 帮助浮层开 / 关。**三件事必须一起做**：
## 1. 浮层本身显隐；
## 2. **把鼠标放回来**（roam.gd 平时是 MOUSE_MODE_CAPTURED，没有光标 ——
##    浮层上那两颗翻页箭头就永远点不着，看着像浮层坏了）；
## 3. 收掉准星和那两行操作提示，浮层上飘着一个准星很奇怪。
func _set_overlay(on: bool) -> void:
	help_layer.visible = on
	# 浮层开着的时候**整层收**，连准星一起 —— 浮层上飘个准星很怪。
	hud.visible = not on
	player.set_active(not on)


## 空格收 / 放 2D 那层界面：准星、两行操作提示、toast、左上角的字标和版本号。
##
## **只收 2D。屋里那七块牌子不收**（用户令 2026-08-29「只隐藏 ui，
## 3d 下的其他 ui 不隐藏」）。所以牌子的 Area3D 一律不动 ——
## 走路、准星高亮、点击确认在收起状态下全部照常，
## 只是屏幕上少了一层浮层，看屋子干净些。
##
## **黑幕不在收的范围里**：它是切场景用的，收掉等于淡入淡出全没了。
func _on_ui_toggled(shown: bool) -> void:
	_ui_shown = shown
	# **准星不跟着收**（用户令 2026-08-29「准星不要随着 ui 消失」）：
	# 收起界面是为了干净地看屋子，但屋里那七块牌子和电梯面板还是要能瞄、
	# 能点 —— 没有准星就只能凭感觉对准，等于把交互也一起收了。
	# 所以这里逐个收文字，**不动 $ui/hud 本身**（cross 在它底下）。
	hud_hint.visible = shown
	hud_hint2.visible = shown
	hud_toast.visible = shown


## 回家的门（用户令 2026-09-03）。摆在安全出口的镜像位置，点了去
## `home-behind_the_screen.tscn`。
##
## **走 _leave() 而不是直接 change_scene_to_file**：那三秒黑幕里要先把漫游
## 停掉、放开鼠标捕获，理由见 _leave 自己那段注释。
##
## 先探一下资源在不在（原来这句写的是"跟 _on_settings 一样"，
## 那个函数 2026-09-08 随设置牌子一起删了）：这个场景现在还基本是空的
## （用户说后面自己往里放东西），万一被改名/挪走，不探的话玩家会被永久
## 留在已经黑透的黑幕后面，看着像卡死。
func _on_home() -> void:
	if not ResourceLoader.exists(HOME_SCENE):
		push_warning("%s 不存在，回家的门暂时不跳转" % HOME_SCENE)
		return
	# **先响再淡**：_leave 里那句 await 一等就是三秒，写在它后面那行
	# 根本轮不到执行 —— 那会儿场景已经换掉了。
	if _sfx_door != null:
		_sfx_door.play()
	await _leave(HOME_SCENE)


## 「退出」**不再直接关游戏，而是退回主菜单**
## （用户令 2026-09-08：「start 里面的退出按钮选择退出到这里」）。
##
## 主菜单那一屏（gate.tscn，牛来科技门口）自己也有一颗「退出」，
## 那一颗才是真的关游戏。两级出口是故意的：从大厅退出来还能换个账号、
## 改个设置，不用把整个游戏关掉再开。
func _on_quit() -> void:
	if not ResourceLoader.exists(GATE_SCENE):
		push_warning("start: 没有 %s，退出退回直接关游戏" % GATE_SCENE)
		get_tree().quit()
		return
	# **先响再淡**（用户令 2026-09-08「start 里面退出也有开门音效」）。
	# 跟「回家」那扇门用的是同一段 —— 从大厅走出去就是同一个动作，
	# 两头用两个音效会读成两扇门。
	#
	# 顺序不能反：`_leave` 里那句 await 一等就是三秒，写在它后面那行
	# 根本轮不到执行（那会儿场景已经换掉了）。同 `_on_home()`。
	if _sfx_door != null:
		_sfx_door.play()
	await _leave(GATE_SCENE)
