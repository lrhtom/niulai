extends Control

## 挂在 dream_you_are_niulai_ma.tscn 的 `hud_robot` 上 ——
## **机内视觉的 HUD**（用户令 2026-09-05「机器人大量添加动态 svg（png）组件」）
##
## 零件是 `art/svg/gen_dream_hud.py` 出的 11 张 PNG（`2d/dream/hud/`），
## **一个字都没画**。这个脚本负责把它们摆开、让每一件各转各的。
##
## ## "动态"是**每件有自己的时间轴**，不是给一张图加 alpha 动画
##
##     ring_outer   慢速正转（8 秒一圈）
##     ring_inner   反向快转（3.1 秒一圈）—— 两圈反着走，眼睛才读得出"在转"
##     reticle      **不转**，只随呼吸缩放。转的已经有两圈了，正中必须钉死，
##                  否则整块屏幕没有一个静止的参照物，看久了会晕。
##                  **对准某个出口时会放大 + 变金**（用户令 2026-09-05）——
##                  这是这一屏唯一的"锁定"反馈
##     corner x4    四角括号随呼吸开合（往外推 / 收回）
##     scan_bar     一条横线匀速上下扫，走到头绕回来
##     bar_seg/fill 左下角电平条，按"信号强度"点亮前几格
##     dial         右下角半圆盘 + 一根代码画的指针
##     warn_tri     只在"丢信号"那一瞬闪 —— 整套里唯一的琥珀
##     grid         垫在最底下的淡网格，很慢地漂
##     水平仪       画面下方那条**航向带**（用户令 2026-09-05）——
##                  跟着转头滚动，带子上还标着这间屋每个出口的方位
##
## ## 为什么不做成一个 AnimationPlayer
##
## 这些运动全是**连续的周期函数**（正弦 / 线性绕回），不是关键帧。
## 用 `_process` 里几行三角函数写，比拉十条曲线短得多，改周期也只是改一个数。
## AnimationPlayer 适合有起止的动作（开门、跳杀），不适合"永远在转"。
##
## ## 层级
##
## 这一层在**滤镜之上**（滤镜 layer 100，这儿 105）：HUD 是她眼睛里的叠加层，
## 不该被镜头的桶形畸变和色差再揉一遍 —— 那读起来像 HUD 也是拍进去的画面。
## 但它在门按钮（110）**之下**，免得准星压住可点的东西。

const DIR := "res://2d/dream/hud/"

const T_RING_OUT := preload("res://2d/dream/hud/ring_outer.png")
const T_RING_IN := preload("res://2d/dream/hud/ring_inner.png")
const T_RETICLE := preload("res://2d/dream/hud/reticle.png")
const T_CORNER := preload("res://2d/dream/hud/corner.png")
const T_SCAN := preload("res://2d/dream/hud/scan_bar.png")
const T_BAR_SEG := preload("res://2d/dream/hud/bar_seg.png")
const T_BAR_FILL := preload("res://2d/dream/hud/bar_fill.png")
const T_DIAL := preload("res://2d/dream/hud/dial.png")
const T_GRID := preload("res://2d/dream/hud/grid.png")
## 跟着鼠标那个方框。`gen_dream_hud.py` 一直在出这张图，之前没人用 ——
## 它本来就是"这台机器盯上了什么"的符号，正好给指针。
const T_BOX := preload("res://2d/dream/hud/target_box.png")

## 转速（秒 / 圈）。**外圈慢、内圈快而且反向** —— 同向同速的两圈看起来
## 像一个整体，反着走才读得出是两层。
const SPIN_OUT := 8.0
const SPIN_IN := -3.1
## 呼吸周期（秒）。**跟滤镜里的 `breath_sec` 对上**（4.5）——
## HUD 跟着画面一起呼吸，才像是同一台机器；各喘各的会打架。
const BREATH := 4.5
## 扫描条跑完一趟用多久。
const SCAN_SEC := 5.2
## 网格漂移周期，很慢 —— 它是背景质感，不该被注意到。
const GRID_SEC := 26.0

## 整层的总透明度。**压到 0.5 上下**：HUD 是叠加层，压不住底下的房间就本末倒置。
const HUD_A := 0.62
## 四角括号往外推多远（屏幕像素，随呼吸在 0..这个数之间走）。
const CORNER_PUSH := 18.0

## ---- 锁定（用户令 2026-09-05「中间的锁定如果碰到按钮会变大+变金」）----
##
## 判定**只看横向**：这一层的相机不能俯仰（`floor2_player` 的 `pan_y` 关着），
## 所有门标永远在同一个高度上、比准星低一截，纵向永远碰不到。
## 所以"碰到"在这儿的实际含义就是**你正对着那扇门**，
## 拿准星和门标的横向距离判，比假装做一次矩形相交诚实。
## 准星中心离门标中心多少像素之内算锁定。
## **110 是算出来的**：门标 112 px 宽、准星那个方框约 108 px，
## 两者边缘相接就是 (112 + 108) / 2 = 110 —— 也就是"真的碰上了"。
const LOCK_PX := 110.0
const LOCK_SCALE := 1.5         ## 锁定时准星放多大
const LOCK_EASE := 9.0          ## 放大/变色的跟随速度，越大越干脆

## ---- 准星会**飞到**框里那颗按钮上（用户令 2026-09-06）----
##
##     「中间的锁定框如果大框范围内有按钮 那么中间的锁定框会移动到
##       最近的框内按钮 然后中间要一直存在一个点(像 start 一样」
##
## ## "大框" = 外面那个大圆环
##
## `LOCK_R` 是 `2d/dream/hud/ring_outer.png` **量出来的**可见半径：图 512x512，
## 不透明范围 (6,6)-(506,506)，所以可见直径 500、半径 250。
## 不是拍脑袋定的一个数 —— 它必须跟玩家看到的那个圈**严丝合缝**，
## 不然就成了"看着在圈里，可它不认"或者"明明在圈外，它却飞过去了"。
## 换了那张图就要回来重量一次。
##
## 判的是**按钮中心落没落在圈里**，不是整颗按钮都得进来：门标 112 px 宽，
## 要求全进的话有效半径就只剩 194，圈的边上一圈会是"看得见但抓不着"的死区。
##
## ## 为什么这一下值得做
##
## 在这之前准星是**钉死在正中**的，"锁上了"只能靠它变大变金 ——
## 而这一层同屏最多九个出口（电竞房），变金那一下你并不知道它认的是哪一个。
## 现在它**真的飞过去压在那颗上面**，认的是谁一目了然。
##
## 顺带解决了另一件事：门标是随转头连续移动的，准星钉在中间时，
## "刚好压上"的临界角只有几度宽；会跟过去之后，那一段变成了一个圈那么宽的软吸附。
const LOCK_R := 250.0
## 飞过去的跟随速度。比放大那条（`LOCK_EASE` 9）**快一档** ——
## 位置要先到，形变随后跟上；反过来会看着像"先胖了才挪过去"。
const LOCK_MOVE := 16.0

## ---- 正中那个点（同上条用户令：「中间要一直存在一个点(像 start 一样)」）----
##
## 抄的是 `start.tscn` 里那个 `ui/hud/cross`：12x12 的 ColorRect，
## 颜色 (0.878, 0.933, 0.945, 0.45)。**同一栋楼里"你正对着哪儿"该长一个样。**
##
## **它是这一屏唯一钉死不动的东西。** 准星飞走之后，没有它你就不知道
## 自己真正朝着哪儿 —— 而这一层走路靠的是"正对着那扇门再点"，
## 朝向是要紧的信息。
const DOT_PX := 12.0
const C_DOT := Color(0.8784, 0.9333, 0.9451, 0.45)

## ---- 进屋先扫一遍（用户令 2026-09-06）----
##
##     「每进入一个场景 中间的锁定栏会以 0.1 秒一个按钮的速度
##       全部锁定一遍房间按钮 然后回到中间 之后给出可到达房间」
##
## ## 这一下是**这台机器在报告**，不是装饰
##
## 换一间屋，玩家面对的是一张全新的全景：几个门标散在 360 度里，得转一圈才
## 数得清有几条路。这一趟扫描替他数完了 —— 准星从左到右挨个咬一遍，
## 完事在右边列出名字。走进一间屋、机器自己过一遍出口、给你一份清单，
## 这正是"你现在是那台机器"该有的样子。
##
## ## 一步 0.1 秒，而且是**硬跳不是滑过去**
##
## 平时准星是平滑跟随的（`LOCK_MOVE`），扫描这一趟**直接把位置写过去**：
## 0.1 秒一格的硬跳读作"机器在一个一个过"，滑过去读作"准星飘走了"。
## 两种运动方式说的是两件事，不能混。
##
## 顺序按**屏幕横坐标从左到右**（`dream_doors.all_exits()` 排好）——
## 按 rooms.json 的顺序跳会像准星在乱蹦。
##
## 每一步都**现问一次那颗按钮在哪**（`exit_pos`）：这 0.1 秒里玩家可能正在
## 转头，按钮是每帧重新投影的。
##
## 扫完回正中，靠平滑跟随滑回去 —— 硬跳过去、软滑回来，"报告完毕"那口气就有了。
const SWEEP_STEP := 0.1
## 一格 0.1 秒里，**前 60% 在飞、后 40% 停在那颗上**（用户令 2026-09-06：
## 「不是瞬间移动 是高速移动」）。
##
## 第一版是硬跳 —— 位置直接写过去。那读作"闪现"，看不出它经过了哪儿，
## 九个出口扫完只留下一串残影。现在它**真的飞**：每一格用 0.06 秒从上一颗
## 滑到下一颗，再停 0.04 秒。停这一下不能省 —— 全程都在动就没有"锁定"可言了，
## 而用户要的是"锁定一遍"。
##
## 走的是 smoothstep（两头慢中间快）而不是匀速：匀速的起停是硬的，
## 像被拖着走；两头收一下才像一个有质量的东西自己甩过去。
const SWEEP_MOVE_F := 0.6
## 扫完在正中停多久再交回给平时那套锁定逻辑。**一小拍**，
## 不然扫完那一瞬准星就被最近的门标勾走，看着像没扫完。
const SWEEP_TAIL := 0.18

## ---- 右边那份「可到达」清单（用户令 2026-09-06：「可到房间列表放右边」）----
##
## **右边，不是左下**：左下那条是"你正瞄着哪一间"（一行），这一块是
## "这屋通向哪几间"（一列）。两件不同的事，挤在一处会互相盖。
## 而右边从上到下只有右下角那条保安预测占着底部，中间那一段是空的。
##
## 从下往上长（`REACH_BOTTOM` 是块底离画面下沿多远），所以**行数变了也不会
## 压到底下那条预测**：门最多的一间屋（电竞房）有九条路，从 1060 往上长 460。
const REACH_PAD := 56.0         ## 离右边沿多远（跟保安那条链表同一个数）
const REACH_BOTTOM := 540.0     ## 块底离画面下沿多远 —— 正好在预测链表上面
const REACH_W := 520.0
const REACH_ROW := 46.0
const REACH_HEAD := 46.0
const REACH_SIZE := 24          ## 正文字号（走 I18n.ui_font_size）
const REACH_HEAD_SIZE := 20
## **一直挂到换屋为止**，不自动淡掉。
##
## 本来打算亮几秒就收（"扫完的结果"，门标上又不是没写名字）。改成常驻是因为
## 下面那条用户令：「玩家的鼠标对着哪个 哪个文字就高亮 + 变大一点」——
## 一块会跟鼠标互动的东西，三秒就消失是没法用的。常驻之后它不再是一份
## "扫描回执"，而是这间屋的**出口目录**：门标散在 360 度里要转头才数得清，
## 这一列不用转头。
const REACH_FADE := 6.0         ## 淡入淡出速度（同 BRIEF_EASE 那一档）
## ---- 三类出口三个色，**跟画面里的门标一模一样**（用户令 2026-09-06：
## 「通风管使用蓝色显示」）----
##
## 这一列和满屏的门标是同一批东西的两种画法，颜色**必须**是同一套 ——
## 一列全刷成琥珀的话，玩家得逐行去读"风管"两个字才知道哪几条是爬管子的；
## 颜色一分，一眼就数得出"三条门、四条管子、一条通值班室"。
##
##     琥珀  普通房门        （同 `dream_doors.C_CAP`）
##     蓝    钻管子          （同 `dream_doors.C_VENT`，全作只有这儿用蓝）
##     锈红  值班室（目标）  （同 `dream_doors.C_TARGET`）
##
## 三个数是从 `dream_doors.gd` 抄过来的常量。**不 preload 那个脚本去取** ——
## 那边是 `extends Control` 的场景脚本，为三个颜色把它整个拉进来不值当；
## 抄一份的代价是改色要改两处，所以两边都写了这句话。
const C_REACH := Color(0.910, 0.659, 0.361, 1.0)          ## 普通房门：琥珀
const C_REACH_VENT := Color(0.40, 0.70, 1.00, 1.0)        ## 风管：蓝
const C_REACH_TARGET := Color(208.0 / 255.0, 96.0 / 255.0, 74.0 / 255.0, 1.0)
const C_REACH_HEAD := Color(0.502, 0.941, 0.847, 0.9)

## ---- 鼠标指着哪一条，哪一条就亮 + 大一点（用户令 2026-09-06）----
##
## 三条路都算"你正指着它"，因为它们说的是同一件事：
##   · 鼠标压在这一行上
##   · 鼠标压在那间屋的**门标**上（`dream_doors.hovered_to()`）
##   · 准星咬着那间屋
## 门标那条是关键 —— 这一列和满屏的门标是**同一批东西的两种画法**，
## 指着其中一个、另一个跟着亮，玩家一眼就把"右边这行字"和"画面里那个洞"
## 对上了。只做"鼠标压在行上"的话，这一列就还是一块自说自话的字。
##
## **变大要从右边沿长**（`pivot_offset` 放到行的右端）：整列是右对齐的，
## 从中心放大会让右边沿参差不齐 —— 一行字凸出去一点，读起来像排版坏了。
const REACH_HOT_K := 1.12       ## 亮起来的那行放多大
const REACH_HOT_EASE := 14.0    ## 亮/灭的跟随速度，要干脆
const C_REACH_HOT := Color(1.0, 0.94, 0.80, 1.0)
## 锁定时准星的颜色。**故意过曝**（分量 > 1）：整层 HUD 压着 0.62 的
## 透明度，外面还罩着一层往青绿推的滤镜（`dream_view.gdshader` 的 tint
## 是 (0.66, 1.0, 0.94)）—— 老老实实给一个 (1.0, 0.8, 0.36) 的金，
## 到屏幕上会被压成一个发绿的土黄，跟没锁定时几乎分不出来。
## 乘上去之后落在眼睛里才是"金"。
## 红要给得比绿多得多：滤镜的 tint 是 (0.66, 1.0, 0.94)，红分量先被砍掉三分之一，
## 按 1:1 给的话出来是发绿的黄。2.1 / 1.05 折回去落在 (1.39, 1.05) —— 偏暖的金黄。
const C_LOCK := Color(2.10, 1.05, 0.40, 1.0)

## ---- 左下角那条房间简介（用户令 2026-09-05）----
##
## 「如果中间的瞄准镜瞄准到了通向位置 左下角会显示房间简介(20字内)」。
##
## 跟门牌上那行名字是**两件事**：名字回答"那边叫什么"，简介回答
## "那边长什么样、值不值得去"。所以它只在**准星真的对上**时才出现 ——
## 转头扫过一圈，屏幕左下角就跟着换一条，读起来像这台机器在替你认路。
##
## 文案走 Label + tr()（memory/ui-text-label-i18n），key 是把机位的
## `name_key`（`DRM_N01`..`DRM_N15`）里的 `_N` 换成 `_B`；值班室单独一条
## `DRM_BOFF`。中文每条都在 20 字以内（用户令）。
const BRIEF_SIZE := 24          ## 字号（走 I18n.ui_font_size，中英各自缩放）
const BRIEF_PAD := Vector2(72.0, 62.0)   ## 离画面左下角多远（基线在左下）
const BRIEF_W := 560.0
const BRIEF_EASE := 11.0        ## 淡入淡出速度；比准星那个略快，字要跟得上
## 简介的颜色跟航向带同一套青绿 —— 它是"机器读出来的字"，
## 不是门牌（琥珀），这一点必须一眼分得开。
const C_BRIEF := Color(0.72, 1.0, 0.94, 1.0)
const C_BRIEF_BAR := Color(0.502, 0.941, 0.847, 1.0)

## ---- 跟着鼠标走的那一小组件（用户令 2026-09-05「添加 ui 跟着鼠标」）----
##
## 这一层的相机是**贴边转头**（`floor2_player` 的 EDGE），鼠标一直是露着的、
## 而且玩家的注意力就钉在指针上 —— 所以指针这儿是全屏最该有反馈的一点。
##
## 三件：
##   · 一圈慢慢反转的细环（借内环那张图缩到 0.16）—— "机器在看这儿"
##   · 一个方框（`target_box.png`），**压在出口按钮上时才张开 + 变金**
##   · 四根短刻度 + 转头时那一侧的两个尖角（`_draw_cursor` 里画）
##
## 转头的尖角**不重算贴边判定**，直接拿已经在算的转头速度 `_rate`：
## 抄一份 EDGE 的算法过来，改一处就会两边不一致。
const CUR_RING_K := 0.16        ## 细环缩到多大
const CUR_BOX_K := 0.40         ## 方框平时多大
const CUR_BOX_ON := 0.62        ## 压在出口上时多大
const CUR_SPIN := -5.0          ## 秒 / 圈，负号 = 跟内环反着转
const CUR_EASE := 12.0
const CUR_TICK := 13.0          ## 四根短刻度多长
const CUR_GAP := 26.0           ## 刻度离指针多远
const CUR_CHEV := 34.0          ## 转头尖角离指针多远
const C_CUR := Color(0.502, 0.941, 0.847, 0.9)

## ---- 点击特效（用户令 2026-09-05：「点击特效移植到 5 楼梦境」）----
##
## 从 3F 狼视角那份搬过来（`code/floor3/wolf_hud.gd` 的 `_pings`），
## 一样的形状、一样的时长 —— **两处必须长得一模一样**：它们是同一台机器的
## 两只眼睛（见那边的文件头），点一下的反馈要是两个样，玩家会以为是两套系统。
##
## 按下去原地炸开一圈涟漪 + 几根放射线，0.42 秒烧完。
## **压在出口上点的那一下更大更亮（金）**，点空的小一圈（青）——
## 这一屏上到处是可以点的地方，"我刚才那一下点到东西了没有"必须有答案。
##
## 涟漪**只画不拦**：这一层 `mouse_filter = IGNORE`，事件走 `_input()`
## 只读不吞 —— 吞掉的话门就点不动了。
const PING_SEC := 0.42
const PING_R0 := 26.0
const PING_R1 := 132.0          ## 点空时扩到多大
const PING_R1_HIT := 210.0      ## 点在出口上时扩到多大
const PING_MAX := 8             ## 同时最多几圈，超了丢最老的
const C_PING := Color(0.502, 0.941, 0.847, 1.0)

var _ring_out: TextureRect
var _ring_in: TextureRect
var _reticle: TextureRect
var _dot: ColorRect              ## 正中那个点，永远不动（见 DOT_PX）
## 准星现在飘在哪儿（屏幕坐标，指的是它的**中心**）。
## 没锁上的时候就是画面正中。
var _ret_at := Vector2.ZERO
## ---- 进屋扫描那一趟的状态（见 SWEEP_STEP）----
var _sweep: Array[String] = []   ## 这一趟要挨个咬的机位 id，已按屏幕从左到右排好
var _sweep_i := -1               ## 现在咬到第几个；-1 = 没在扫
var _sweep_t := 0.0
var _sweep_from := Vector2.ZERO   ## 这一格是从哪儿起飞的（见 SWEEP_MOVE_F）
## 上一帧人在哪间屋。**换屋就是"进入一个场景"** —— 用它触发扫描。
var _room_seen := ""
## 扫描要等入场那一串演完才允许（见 `_arm_sweep`）。
var _armed := false
var _reach_head: Label
var _reach_rows: Array[Label] = []   ## 右边那份清单，**一行一个 Label**
var _reach_ids: Array[String] = []   ## 每一行对应哪个机位
var _reach_hot: Array[float] = []    ## 每一行"亮着"的程度 0..1
## 每一行"已经露出来"的程度 0..1。**扫到第几个就露到第几行**
## （用户令 2026-09-06：「每扫描一个就多一个」）。
var _reach_vis: Array[float] = []
var _reach_a := 0.0              ## 整块的透明度（自己淡，不跟准星走）
var _reach_on := false           ## 该不该亮着（扫完 -> true，换屋 -> false）
var _corners: Array[TextureRect] = []
var _scan: TextureRect
var _bar_clip: Control
var _bar_fill: TextureRect
var _dial: TextureRect
var _grid: TextureRect
var _brief: Label
var _cur_ring: TextureRect
var _cur_box: TextureRect

## ---- 水平仪 / 航向带（用户令 2026-09-05「类似于飞行员的水平仪的 UI，
## 可以根据玩家的转向变化」）----
##
## 做成**航向带**而不是姿态球：这一层的相机只左右转、不俯仰
## （`floor2_player` 的 `pan_y` 关着），姿态球的俯仰轴会永远停在正中，
## 那就成了一个假仪表。航向带反过来，把"我现在朝哪儿"这唯一在变的量
## 铺满一整条，转头时整条带子横着滚 —— 一眼就读得出转了多少。
##
## **带子上还标着出口**：每个门 / 风口在它的方位上画一个小菱形，
## 颜色跟门牌一致（琥珀 = 房门、蓝 = 风管、锈红 = 值班室）。
## 于是这条带子同时回答了两件事：我朝哪儿、路在哪个方向。
## 这也是它跟"装饰性仪表"的分界 —— 它是真有情报的。
const HZ_PX_PER_DEG := 7.0      ## 带子上一度多少像素（±100 度铺满 1400）
const HZ_W := 1400.0            ## 带子多宽（屏幕像素）
## 带子中线离画面底边多远。
##
## **300 不是 168**（2026-09-06 用户令：「保安电力显示应该在水平仪下面
## 并且确保水平仪左右倾斜不会覆盖电力 ui」）—— 带子下面要腾出一整块给
## `dream_guard` 那条保安室电力。
##
## 腾多少是**算出来的**，不是试出来的：带子半宽 700、最大滚转 5 度，
## 所以两头最多往下甩 700 * sin5° = 61 px；再加刻度半高 26，
## 带子的最低点在中线下方 **87 px**。电力面板顶在底边上方 158，
## 300 - 87 = 213 > 158，中间还剩 55 px 的缝 —— 滚到底也压不上去。
##
## 改这三个数（HZ_BOTTOM / HZ_W / HZ_ROLL_MAX）任何一个，
## 都要回头对一遍 `dream_guard.PWR_BOTTOM`。
const HZ_BOTTOM := 300.0
## 刻度长度（屏幕像素）。**比第一版长一倍** —— 这块屏是 2560x1600，
## 而且整层 HUD 还压着 0.62 的透明度、外面又罩着一层滤镜；
## 9 px 的短线在实机上根本看不见（第一版实测就是一条光秃秃的基线）。
const HZ_TICK_MIN := 16.0       ## 5 度那档
const HZ_TICK_MAJ := 34.0       ## 15 度那档
const HZ_TICK_CARD := 52.0      ## 45 度那档（四个方位）
## 滚转：转头越快，整条带子越歪。**这是"水平仪"那个味道的来源** ——
## 真的姿态仪在转弯时会滚，带子跟着歪一点，读起来就是"她在转身"而不是
## "画面在平移"。上限压得很小，歪多了会晕。
const HZ_ROLL_MAX := 5.0        ## 最大滚转角（度）
const HZ_ROLL_RATE := 0.06      ## 每度/秒的转头速度换多少度滚转
const HZ_ROLL_EASE := 6.0       ## 滚转跟随的平滑系数（越大越跟手）

const C_HZ := Color(0.502, 0.941, 0.847, 1.0)
const C_HZ_DIM := Color(0.360, 0.706, 0.647, 0.95)
const C_HZ_HOT := Color(0.776, 1.0, 0.941, 1.0)
const C_PIP_DOOR := Color(0.910, 0.659, 0.361, 0.95)
const C_PIP_VENT := Color(0.40, 0.70, 1.00, 0.95)
const C_PIP_TARGET := Color(0.816, 0.376, 0.290, 1.0)

var _yaw_prev := 0.0
var _roll := 0.0
## 锁定强度 0..1（平滑过的）。0 = 没对着任何出口，1 = 正对着。
var _lock := 0.0
## 左下角那条简介现在写的是哪个机位（空串 = 没有）。
## **来源有两条**：准星对上的，或者鼠标压着的（见 `_process` 里那段）。
var _lock_id := ""
## 上一帧准星咬着谁。**只给悬停音用**，跟 `_lock_id` 分开 ——
## 那个混了鼠标，见 `_process` 里那段。
var _hit_seen := ""
## 简介那条的淡入淡出，跟准星的 `_lock` 分开 —— 鼠标压着但准星没对上时
## 字要出来、准星不该跟着变金。
var _brief_a := 0.0
## 鼠标是不是压在某个出口按钮上（给指针那个方框用）。
var _cur_on := 0.0
## 转头速度（度/秒），`_process` 里算一次，滚转和指针尖角共用。
var _rate := 0.0
## 点击涟漪。每条 {pos: Vector2, t: float, hit: bool}，`t` 从 0 数到 PING_SEC。
var _pings: Array[Dictionary] = []

var _t := 0.0


func _ready() -> void:
	# 整层不吃鼠标 —— 底下是门按钮和地图，HUD 只是画上去的。
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	modulate.a = HUD_A
	_build()
	resized.connect(_layout)
	_layout()


func _mk(tex: Texture2D, z: int = 0) -> TextureRect:
	var t := TextureRect.new()
	t.texture = tex
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	# **轴心放中心**：这些件全靠 rotation 转，pivot 不在中心就会绕着左上角甩。
	t.pivot_offset = tex.get_size() * 0.5
	t.size = tex.get_size()
	t.z_index = z
	add_child(t)
	return t


func _build() -> void:
	_grid = _mk(T_GRID, -2)
	_grid.modulate.a = 0.55
	_scan = _mk(T_SCAN, -1)
	_ring_out = _mk(T_RING_OUT)
	_ring_in = _mk(T_RING_IN)
	_reticle = _mk(T_RETICLE, 1)
	# 正中那个点。**z 比准星还高**：准星飞走之后它是留在原地的那一个，
	# 万一两者重叠（没锁上的时候本来就重叠），该看见的是点。
	_dot = ColorRect.new()
	_dot.name = "center_dot"
	_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dot.size = Vector2(DOT_PX, DOT_PX)
	_dot.z_index = 2
	# **除以 HUD_A 把它顶回满不透明**：整层压着 0.62，再乘一道就只剩 0.28 了，
	# 而 start 那个点是实打实的 0.45。（同左下角那条简介的做法。）
	_dot.color = Color(C_DOT.r, C_DOT.g, C_DOT.b, C_DOT.a / maxf(HUD_A, 0.01))
	add_child(_dot)
	for i in 4:
		var c := _mk(T_CORNER)
		# 一张图摆四个角：右边的水平翻、下面的垂直翻。
		c.flip_h = (i % 2) == 1
		c.flip_v = i >= 2
		_corners.append(c)
	var seg := _mk(T_BAR_SEG)
	seg.name = "bar_seg"
	# 点亮的那几格：一个**会裁剪的容器**里放整条实心图，改容器宽度 = 改点亮长度。
	# 直接改 TextureRect 的 size 是不行的 —— STRETCH_KEEP_CENTERED 会把图
	# 居中保持原尺寸，宽度改了什么都不会发生；换成 STRETCH_SCALE 又会把
	# 整条压扁成"12 格挤在一半宽里"，那是完全不同的意思。
	_bar_clip = Control.new()
	_bar_clip.name = "bar_clip"
	_bar_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar_clip.clip_contents = true
	_bar_clip.size = T_BAR_FILL.get_size()
	_bar_clip.z_index = 1
	add_child(_bar_clip)
	_bar_fill = TextureRect.new()
	_bar_fill.texture = T_BAR_FILL
	_bar_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar_fill.size = T_BAR_FILL.get_size()
	_bar_clip.add_child(_bar_fill)
	_dial = _mk(T_DIAL)
	_build_brief()
	_build_reach()
	_arm_sweep()
	# 指针那一组。z 给到 3：它要压在别的 HUD 件上面 —— 指针底下藏着东西
	# 就等于没做。（整层仍然在门按钮 110 之下，点击不受影响。）
	_cur_ring = _mk(T_RING_IN, 3)
	_cur_ring.scale = Vector2(CUR_RING_K, CUR_RING_K)
	_cur_box = _mk(T_BOX, 3)
	_cur_box.scale = Vector2(CUR_BOX_K, CUR_BOX_K)


## 左下角那条简介。**Label + tr()**，一个字都不烤进图
## （memory/ui-text-label-i18n）。
func _build_brief() -> void:
	_brief = Label.new()
	_brief.name = "brief"
	_brief.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_brief.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_brief.z_index = 2
	_brief.modulate.a = 0.0
	add_child(_brief)
	_skin_brief()
	I18n.locale_changed.connect(_on_locale)


func _exit_tree() -> void:
	if I18n.locale_changed.is_connected(_on_locale):
		I18n.locale_changed.disconnect(_on_locale)


func _on_locale(_code: String) -> void:
	_skin_brief()
	_skin_reach()
	_set_brief(_lock_id)


## 把清单摆到右边、从下往上长。行数变了要重新叫一次。
func _place_reach(s: Vector2) -> void:
	if _reach_head == null:
		return
	var n := _reach_ids.size()
	var h := REACH_ROW * float(n)
	var x := s.x - REACH_PAD - REACH_W
	var bottom := s.y - REACH_BOTTOM
	for i in _reach_rows.size():
		var l := _reach_rows[i]
		l.size = Vector2(REACH_W, REACH_ROW)
		l.position = Vector2(x, bottom - h + REACH_ROW * float(i))
		# **轴心放右端**：整列右对齐，从中心放大会让右边沿参差不齐。
		l.pivot_offset = Vector2(REACH_W, REACH_ROW * 0.5)
	_reach_head.size = Vector2(REACH_W, REACH_HEAD)
	_reach_head.position = Vector2(x, bottom - h - REACH_HEAD)


## 右边那份「可到达」。两个 Label 而不是一个多行的：标题要青、房间名要琥珀，
## 一个 Label 只能有一个颜色，而这两者的区别（"这是什么" vs "这是内容"）
## 正是整块读得懂的原因。
func _build_reach() -> void:
	_reach_head = Label.new()
	_reach_head.name = "reach_head"
	_reach_head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reach_head.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_reach_head.z_index = 2
	add_child(_reach_head)
	_reach_head.modulate.a = 0.0
	_skin_reach()


## 按当前这屋的出口数把行补够 / 收掉。**行是复用的**，不是每次换屋全删重建 ——
## 一间屋最多九行，来回换屋会一直 new/free。
func _sync_reach_rows(n: int) -> void:
	while _reach_rows.size() < n:
		var l := Label.new()
		l.name = "reach%d" % _reach_rows.size()
		# **能点**（用户令 2026-09-06：「点击后也可以移动」）。
		# `mouse_filter` 由 `_paint_reach` 每帧按"这一行现在露没露出来"开关 ——
		# 藏着的时候必须是 IGNORE，否则一块看不见的字会吃掉右边的点击。
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.z_index = 2
		l.gui_input.connect(_on_reach_click.bind(_reach_rows.size()))
		add_child(l)
		_reach_rows.append(l)
		_reach_hot.append(0.0)
		_reach_vis.append(0.0)
	for i in _reach_rows.size():
		_reach_rows[i].visible = i < n
	_skin_reach()


func _skin_reach() -> void:
	var f := I18n.ui_font()
	for l in ([_reach_head] as Array[Label]) + _reach_rows:
		if l == null:
			continue
		if f == null:
			l.remove_theme_font_override("font")
		else:
			l.add_theme_font_override("font", f)
		l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
		l.add_theme_constant_override("outline_size", 6)
	if _reach_head != null:
		_reach_head.add_theme_font_size_override("font_size",
				I18n.ui_font_size(REACH_HEAD_SIZE))
		_reach_head.add_theme_color_override("font_color", C_REACH_HEAD)
		_reach_head.text = tr("DRM_REACH")
	for l in _reach_rows:
		l.add_theme_font_size_override("font_size", I18n.ui_font_size(REACH_SIZE))
		l.add_theme_color_override("font_color", C_REACH)   # 真正的颜色每帧按类别给


func _skin_brief() -> void:
	if _brief == null:
		return
	var f := I18n.ui_font()
	if f == null:
		_brief.remove_theme_font_override("font")
	else:
		_brief.add_theme_font_override("font", f)
	_brief.add_theme_font_size_override("font_size",
			I18n.ui_font_size(BRIEF_SIZE))
	_brief.add_theme_color_override("font_color", C_BRIEF)
	# 描边：底下是全景图，什么底色都可能出现（厨房那间几乎是白的）。
	# 没有描边的话简介会在亮墙上直接消失。
	_brief.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_brief.add_theme_constant_override("outline_size", 6)


## 换一条简介。`to` 是机位 id，空串 = 收起来。
func _set_brief(to: String) -> void:
	if _brief == null:
		return
	if to.is_empty():
		return                          # 文字先留着，靠 alpha 淡出，别闪一下变空
	var key := _brief_key(to)
	if key.is_empty():
		_brief.text = to
		return
	var txt := tr(key)
	_brief.text = to if txt == key else txt      # 还没翻译 -> 退回 id


## 机位 id -> 简介的翻译 key。
##
## **从 `name_key` 推**（`DRM_N07` -> `DRM_B07`）而不是再列一张表：
## 两张表迟早对不上，而机位名那张已经在 `rooms.json` 里了。
func _brief_key(to: String) -> String:
	var d := get_tree().get_first_node_in_group("dream_floor")
	if d == null:
		return ""
	if bool(d.call("is_target", to)):
		return "DRM_BOFF"
	var nk := String((d.call("info", to) as Dictionary).get("name_key", ""))
	return "" if nk.is_empty() else nk.replace("_N", "_B")


## 按当前视口大小摆位。**用 resized 信号驱动，不在 _process 里每帧算** ——
## 窗口尺寸一局之内基本不变，每帧重排是白烧。
func _layout() -> void:
	var s := size
	if s.x < 1.0:
		s = get_viewport_rect().size
	var c := s * 0.5
	for n in [_ring_out, _ring_in, _reticle, _grid]:
		if n != null:
			n.position = c - n.size * 0.5
	if _dot != null:
		_dot.position = c - _dot.size * 0.5
	# 右边那份清单：右对齐、从 REACH_BOTTOM 往上长（见那段常量）。
	# 高度按**当前行数**算 —— 行数是换屋才变的，所以在这儿和填内容时各排一次。
	_place_reach(s)
	if _ret_at == Vector2.ZERO:
		_ret_at = c              # 第一帧的落点，之后由 _process 接管
	# 网格铺满：一张 512 的图撑到整屏，`STRETCH_KEEP_CENTERED` 会保持
	# 原尺寸，所以这里直接把它放大到盖住画面。
	if _grid != null:
		var k: float = maxf(s.x, s.y) / _grid.size.x * 1.2
		_grid.scale = Vector2(k, k)
	if _scan != null:
		_scan.position = Vector2(c.x - _scan.size.x * 0.5, 0.0)
		_scan.scale = Vector2(s.x / _scan.size.x * 0.92, 1.0)
	var seg := get_node_or_null(^"bar_seg") as TextureRect
	var bar_pos := Vector2(72.0, s.y - 120.0)
	if seg != null:
		seg.position = bar_pos
		seg.scale = Vector2(1.6, 1.6)
	if _bar_clip != null:
		_bar_clip.position = bar_pos
		_bar_clip.scale = Vector2(1.6, 1.6)
	if _dial != null:
		# **摆左下，不摆右下。** 右下角是那张平面图的地盘（`dream_map.gd`，
		# 而且它还能被玩家拖到别处）—— 表盘压上去会跟图叠在一起，
		# 两个都读不清。左下这一列本来就是 HUD 的：电平条在下，表盘在它上面。
		_dial.position = Vector2(64.0, s.y - _dial.size.y - 150.0)
	if _brief != null:
		# 摆在电平条**底下**那一条空带里（条子在 s.y-120，高 32x1.6=51，
		# 到 s.y-69 为止），左边跟表盘/条子同一条竖线对齐。
		_brief.size = Vector2(BRIEF_W, 44.0)
		_brief.position = Vector2(BRIEF_PAD.x, s.y - BRIEF_PAD.y)


func _process(dt: float) -> void:
	_t += dt
	var th := _t * TAU / BREATH
	var breath := 0.5 + 0.5 * sin(th)

	# ---- 两圈反着转
	if _ring_out != null:
		_ring_out.rotation = _t * TAU / SPIN_OUT
		_ring_out.scale = Vector2.ONE * (1.0 + 0.02 * sin(th))
	if _ring_in != null:
		_ring_in.rotation = _t * TAU / SPIN_IN
	# ---- 准星只呼吸不转；对准出口时放大 + 变金
	# **平滑过去，不要硬切**：门标在画面里是随转头连续移动的，
	# 硬切会让准星在临界角上反复跳（那个抖比不做还难受）。
	var hit_d := _lock_hit()
	var hit := String(hit_d.get("to", ""))
	var vps := size if size.x > 1.0 else get_viewport_rect().size
	var home := vps * 0.5
	# **鼠标压在右边某一行上 -> 准星直接飞到那颗门标上**（用户令 2026-09-06）。
	# 这一条**压过大圈里那个最近的**：那是"你正朝着哪儿"（被动），
	# 这是"你在问哪一间"（主动）—— 两者冲突时该答后者（同下面那条门牌的理由）。
	var pick := _reach_hover()
	# ---- 换了一间屋 -> 开扫（用户令 2026-09-06，见 SWEEP_STEP 那段）。
	# **等走完那 0.84 秒过场**：过场里门按钮是收起来的（`dream_doors._process`
	# 把 mouse_filter 收成 IGNORE），那时候开扫会扫到一半旧一半新的一堆按钮。
	var dfloor := get_tree().get_first_node_in_group("dream_floor")
	if dfloor != null and bool(dfloor.call("is_walking")):
		# **一点下去就开始收**（用户令 2026-09-06：「可到达应该是玩家点击按钮后
		# 就开始隐身」）。收在**起步那一刻**、不是落地那一刻：那张单子讲的是
		# "你现在这间屋通向哪儿"，脚一抬它就已经过期了，还挂着就是在说谎。
		# 而且这样它的淡出正好铺满走路那 0.84 秒，落地时屏幕是干净的，
		# 接着才是扫描 -> 新的一份。
		_reach_on = false
	elif _armed and dfloor != null:
		var now_room := String(dfloor.get("room"))
		if now_room != _room_seen:
			_room_seen = now_room
			_start_sweep()
	# ---- 准星：扫描期间**硬跳**，平时平滑跟随（两种运动说的是两件事）。
	if _sweep_i >= 0:
		_sweep_t += dt
		while _sweep_t >= SWEEP_STEP and _sweep_i >= 0:
			_sweep_t -= SWEEP_STEP
			_sweep_from = _ret_at                 # 这一格从上一颗的位置起飞
			_sweep_i += 1
			if _sweep_i >= _sweep.size():
				_sweep_i = -1                     # 扫完了，滑回正中
		if _sweep_i >= 0:
			var doors := _doors()
			var at: Variant = (doors.call("exit_pos", _sweep[_sweep_i])
					if doors != null and doors.has_method(&"exit_pos") else null)
			var tgt: Vector2 = (at as Vector2) if at != null else home
			# **飞过去，不是闪过去**（用户令）：一格的前 60% 在路上，
			# 后 40% 停在那颗上。两头收一下（smoothstep），起停才不硬。
			var f := clampf(_sweep_t / (SWEEP_STEP * SWEEP_MOVE_F), 0.0, 1.0)
			_ret_at = _sweep_from.lerp(tgt, f * f * (3.0 - 2.0 * f))
	else:
		# **位置一直在追**，不是"锁上才动、松开才弹回" —— 门标随转头连续移动，
		# 硬切位置会让准星在临界角上跳来跳去（同下面那条变色的理由）。
		var goal: Vector2 = hit_d.get("at", home)
		if not pick.is_empty():
			var dr := _doors()
			var pat: Variant = (dr.call("exit_pos", pick)
					if dr != null and dr.has_method(&"exit_pos") else null)
			if pat != null:
				goal = pat as Vector2
		_ret_at = _ret_at.lerp(goal, clampf(dt * LOCK_MOVE, 0.0, 1.0))
	if _reticle != null:
		_reticle.position = _ret_at - _reticle.size * 0.5
	# ---- 右边那份清单：扫完亮起来，一直挂到换屋（见 REACH_FADE 那段）。
	_reach_a = lerpf(_reach_a, 1.0 if _reach_on else 0.0,
			clampf(dt * REACH_FADE, 0.0, 1.0))
	# **除以 HUD_A 顶回满不透明**：整层压着 0.62，字再压一道就看不清了
	# （同左下角那条简介的做法）。
	var ra := _reach_a / maxf(HUD_A, 0.01)
	if _reach_head != null:
		_reach_head.modulate.a = ra
	_paint_reach(ra, dt, hit, pick)
	# **准星刚咬上一个新目标 -> 滴一声**（用户令 2026-09-06：
	# 「当鼠标或者准星锁定的时候 播放这个」）。
	#
	# 盯的是 `hit`（准星那条）**不是下面那个 `want`**：`want` 里混着鼠标
	# 命中的门，而那些门是 TextureButton，它们的 `mouse_entered` 已经被
	# `Global.wire_hover()` 自动接上了 —— 盯 `want` 会让鼠标那条路响两声。
	# （真同一帧两条都中的话，Global 那道 HOVER_GAP 冷却也会吃掉第二声。）
	if hit != _hit_seen:
		_hit_seen = hit
		if not hit.is_empty():
			Global.ui_hover()
	# 扫描那一趟**强制按"咬上了"画**（变大 + 变金）：它正一个一个咬，
	# 而 `hit` 是拿画面正中去判的，扫描期间准星根本不在正中。
	_lock = lerpf(_lock,
			1.0 if (_sweep_i >= 0 or not hit.is_empty() or not pick.is_empty())
			else 0.0, clampf(dt * LOCK_EASE, 0.0, 1.0))
	# **鼠标压上去也出字**（用户令 2026-09-05：「鼠标也会触发字样」）。
	# 两条路都算数，但**鼠标优先**：准星是你朝哪儿看（被动），
	# 鼠标是你在问哪一个（主动）—— 两个同时命中时该答后者。
	var want := pick                # 压着右边那一行 —— 最主动，优先级最高
	if want.is_empty():
		want = _mouse_door()
	if want.is_empty():
		want = hit
	if not want.is_empty() and want != _lock_id:
		_set_brief(want)                # 换目标才重设文字，别每帧翻译一次
	_lock_id = want
	_brief_a = lerpf(_brief_a, 1.0 if not want.is_empty() else 0.0,
			clampf(dt * BRIEF_EASE, 0.0, 1.0))
	if _brief != null:
		# **这一条不吃 HUD_A**：整层压在 0.62，字再压一道就该看不清了。
		# 除以 HUD_A 把它顶回满不透明（modulate 是逐级相乘的）。
		_brief.modulate.a = _brief_a / maxf(HUD_A, 0.01)
	if _reticle != null:
		var k := (0.96 + 0.07 * breath) * lerpf(1.0, LOCK_SCALE, _lock)
		_reticle.scale = Vector2.ONE * k
		_reticle.modulate = Color(1, 1, 1, 1).lerp(C_LOCK, _lock)
	# ---- 四角随呼吸开合
	var s := size if size.x > 1.0 else get_viewport_rect().size
	var push := CORNER_PUSH * breath
	for i in _corners.size():
		var cr := _corners[i]
		if cr == null:
			continue
		var right := (i % 2) == 1
		var bottom := i >= 2
		cr.position = Vector2(
			(s.x - cr.size.x - 24.0 + push) if right else (24.0 - push),
			(s.y - cr.size.y - 24.0 + push) if bottom else (24.0 - push))
	# ---- 扫描条上下跑。fmod 绕回来，不用判边界。
	if _scan != null:
		_scan.position.y = fmod(_t / SCAN_SEC, 1.0) * (s.y + _scan.size.y) \
				- _scan.size.y
	# ---- 网格很慢地漂
	if _grid != null:
		var gt := _t * TAU / GRID_SEC
		_grid.position = s * 0.5 - _grid.size * 0.5 \
				+ Vector2(sin(gt) * 14.0, cos(gt * 0.7) * 10.0)
	# ---- 电平条：拿"这间屋有几条路"当信号强度，越多越满。
	# 不是装饰 —— 玩家扫一眼就知道这间屋是死胡同还是路口。
	if _bar_clip != null:
		_bar_clip.size.x = T_BAR_FILL.get_size().x * _signal()
	# ---- 水平仪的滚转：拿转头**速度**驱动，再平滑一下。
	# 直接用速度会抖（鼠标事件本来就是一顿一顿的），指数平滑之后
	# 起转和回正都有惯性，才像个真的仪表。
	var cam := _find_cam()
	if cam != null:
		var y: float = float(cam.call("current_yaw"))
		_rate = (y - _yaw_prev) / maxf(dt, 0.0001)
		_yaw_prev = y
		var roll_to: float = clampf(-_rate * HZ_ROLL_RATE, -HZ_ROLL_MAX, HZ_ROLL_MAX)
		_roll = lerpf(_roll, roll_to, clampf(dt * HZ_ROLL_EASE, 0.0, 1.0))
	# ---- 指针那一组：跟着鼠标走
	_cursor_step(dt)
	# ---- 点击涟漪：往前走，烧完的丢掉。**倒着删**，正着删会跳过一条。
	for i in range(_pings.size() - 1, -1, -1):
		_pings[i]["t"] = float(_pings[i]["t"]) + dt
		if float(_pings[i]["t"]) >= PING_SEC:
			_pings.remove_at(i)
	queue_redraw()


## 收点击。**用 `_input` 不用 `_gui_input`**：这一层 `mouse_filter = IGNORE`
## （它不该挡住底下的门按钮和地图），根本收不到 gui 事件。
## `_input` 在 GUI 分发**之前**跑，所以点在门上那一下也看得见。
##
## **只读不吞**：这儿绝不调 `set_input_as_handled()` —— 吞掉的话门就点不动了。
func _input(e: InputEvent) -> void:
	var mb := e as InputEventMouseButton
	if mb == null or not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	_pings.append({
		"pos": get_local_mouse_position(),
		"t": 0.0,
		"hit": not _mouse_door().is_empty(),
	})
	while _pings.size() > PING_MAX:
		_pings.pop_front()


## 指针那一组每帧的活。位置直接用鼠标坐标 —— 这一层是全屏 Control 且
## 挂在 CanvasLayer 上，局部坐标就是屏幕坐标。
func _cursor_step(dt: float) -> void:
	var m := get_local_mouse_position()
	_cur_on = lerpf(_cur_on, 0.0 if _mouse_door().is_empty() else 1.0,
			clampf(dt * CUR_EASE, 0.0, 1.0))
	if _cur_ring != null:
		_cur_ring.position = m - _cur_ring.size * 0.5
		_cur_ring.rotation = _t * TAU / CUR_SPIN
	if _cur_box != null:
		_cur_box.position = m - _cur_box.size * 0.5
		# 压在出口上：方框张开 + 变金（跟中间那个准星同一套语言，
		# 免得玩家要学两遍"什么叫瞄上了"）。
		_cur_box.scale = Vector2.ONE * lerpf(CUR_BOX_K, CUR_BOX_ON, _cur_on)
		_cur_box.rotation = -_t * TAU / (CUR_SPIN * 2.4)
		var cb := Color(1, 1, 1, 0.55 + 0.45 * _cur_on)
		_cur_box.modulate = cb.lerp(C_LOCK, _cur_on * 0.9)


## 鼠标现在压着的那个出口通向哪儿（空串 = 没压着）。问 `dream_doors`，
## 不自己判 —— 那批按钮的屏幕位置是它算的（同 `_lock_to` 的理由）。
func _mouse_door() -> String:
	var d := get_tree().get_first_node_in_group("dream_floor")
	if d == null:
		return ""
	var doors := d.get_node_or_null(^"hud/doors")
	if doors == null or not doors.has_method(&"hovered_to"):
		return ""
	return String(doors.call("hovered_to"))


## 准星现在是不是压在某个出口上。
##
## **拿门按钮的真实屏幕位置判，不拿角度算**：那批按钮是 `dream_doors.gd`
## 每帧投影出来的，位置里已经含着相机的平移和 bg 的缩放；
## 在这儿再算一遍角度等于把那套换算抄第二份，两份迟早会不一致。
## 返回准星压着的那个机位 id（空串 = 没压着）。
##
## 判定本身在 `dream_doors.nearest_to()` 里 —— 按钮的屏幕位置是那边每帧
## 投影出来的，这儿再算一遍等于把那套换算抄第二份。
## （返回 id 而不是 bool，是因为左下角那条简介要知道**是哪一间**。）
func _lock_to() -> String:
	return String(_lock_hit().get("to", ""))


## 点右边那一行 = 走过去（用户令 2026-09-06：「点击后也可以移动」）。
##
## **走的是同一个 `dream_floor.go()`**，跟点画面里那个门标一模一样 ——
## 另写一份迟早会跟"门关着进不去"（`target_locked`）那条对不上。
func _on_reach_click(e: InputEvent, i: int) -> void:
	var mb := e as InputEventMouseButton
	if mb == null or not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	if i >= _reach_ids.size():
		return
	var d := get_tree().get_first_node_in_group("dream_floor")
	if d != null:
		d.call("go", _reach_ids[i])
	_reach_rows[i].accept_event()


## 鼠标现在压在哪一行上（机位 id，空串 = 没压着）。
##
## **手写命中判定而不是问 `is_hovered()`**：这几行是带缩放的（亮起来会放大），
## 而且藏着的时候 `mouse_filter` 是 IGNORE —— 拿 `Rect2` 自己判，
## 露没露出来、缩放多少都不影响，一句话说清"鼠标在不在这块字上"。
func _reach_hover() -> String:
	if _reach_a < 0.5:
		return ""
	var m := get_global_mouse_position()
	for i in _reach_ids.size():
		if _reach_vis[i] > 0.5 and Rect2(_reach_rows[i].position,
				_reach_rows[i].size).has_point(m):
			return _reach_ids[i]
	return ""


## 这一行该是什么颜色 —— 跟画面里那个门标同色（见 C_REACH_VENT 那段）。
func _reach_col(rid: String) -> Color:
	var d := get_tree().get_first_node_in_group("dream_floor")
	if d == null:
		return C_REACH
	if bool(d.call("is_target", rid)):
		return C_REACH_TARGET
	if bool(d.call("is_vent", rid)):
		return C_REACH_VENT
	return C_REACH


## 逐行上色 + 放大。哪一行算"你正指着它"见 REACH_HOT_K 那段。
func _paint_reach(a: float, dt: float, locked: String, pick: String) -> void:
	if _reach_rows.is_empty():
		return
	var doors := _doors()
	var hov := ""
	if doors != null and doors.has_method(&"hovered_to"):
		hov = String(doors.call("hovered_to"))
	for i in _reach_ids.size():
		var l := _reach_rows[i]
		var rid := _reach_ids[i]
		# 三条路都算"指着它"：鼠标压在这行上 / 压在那间屋的门标上 / 准星咬着它。
		var on: bool = rid == hov or rid == locked or rid == pick
		_reach_hot[i] = lerpf(_reach_hot[i], 1.0 if on else 0.0,
				clampf(dt * REACH_HOT_EASE, 0.0, 1.0))
		# **扫到第几个就露到第几行**：扫描进行中（`_sweep_i >= 0`）只露到当前那一个，
		# 扫完了（-1）全露。位置是按最终行数排好的，所以是"原地显出来"，
		# 不会每加一行把上面的往上顶。
		var shown: bool = _sweep_i < 0 or i <= _sweep_i
		_reach_vis[i] = lerpf(_reach_vis[i], 1.0 if shown else 0.0,
				clampf(dt * REACH_HOT_EASE, 0.0, 1.0))
		var k: float = _reach_hot[i]
		l.modulate.a = a * _reach_vis[i]
		# 藏着的行不许吃点击（见建行那段）。
		l.mouse_filter = (Control.MOUSE_FILTER_STOP
				if a > 0.5 and _reach_vis[i] > 0.5 else Control.MOUSE_FILTER_IGNORE)
		l.scale = Vector2.ONE * lerpf(1.0, REACH_HOT_K, k)
		l.add_theme_color_override("font_color",
				_reach_col(rid).lerp(C_REACH_HOT, k))


## 找到门按钮那一层。
func _doors() -> Node:
	var d := get_tree().get_first_node_in_group("dream_floor")
	return null if d == null else d.get_node_or_null(^"hud/doors")


## 扫描要等入场那一串演完才允许开工。
##
## **等的是保安那三块界面飞完**（`dream_guard.intro_done`）——跟「怎么玩」那块
## 面板同一个信号、同一个理由：入场那四拍屏幕整片是白的，这时候扫等于白扫；
## 而那三块界面正从铺满全屏往角落收，跟画面正中的扫描抢地方。
##
## 找不到保安就退回 `dream_floor.entry_done`（白幕烧完），再找不到就直接开工。
func _arm_sweep() -> void:
	var d := get_tree().get_first_node_in_group("dream_floor")
	if d == null:
		_armed = true
		return
	var g := d.get_node_or_null(^"guard")
	if g != null and g.has_signal(&"intro_done"):
		g.connect(&"intro_done", Callable(self, "_on_armed"), CONNECT_ONE_SHOT)
		return
	if d.has_signal("entry_done"):
		d.connect("entry_done", Callable(self, "_on_armed"), CONNECT_ONE_SHOT)
		return
	_armed = true


func _on_armed() -> void:
	_armed = true
	_room_seen = ""             # 逼它把当前这间屋也当成"刚进来"，扫第一趟


## 开扫。把这一屋的出口按屏幕从左到右排好，一格 0.1 秒挨个咬过去。
func _start_sweep() -> void:
	var doors := _doors()
	if doors == null or not doors.has_method(&"all_exits"):
		return
	_sweep.clear()
	for e_any in (doors.call("all_exits") as Array):
		_sweep.append(String((e_any as Dictionary).get("to", "")))
	if _sweep.is_empty():
		return
	_sweep_i = 0
	_sweep_t = 0.0
	_sweep_from = (size if size.x > 1.0 else get_viewport_rect().size) * 0.5
	_fill_reach()               # 名字和位置先排好，行一个一个露
	# **整块从这一刻起就在**（标题 + 第一行）。行是一个一个加的，
	# 但那块地方得先留出来 —— 见 `_place_reach`：位置按**最终行数**排，
	# 所以后面每露一行都是"原地显出来"，不会把上面几行往上顶。
	_reach_on = true


## 把清单的文字填好（**不管透明度**，那个由 `_reach_t` 管）。
func _fill_reach() -> void:
	_reach_ids = _sweep.duplicate()
	_sync_reach_rows(_reach_ids.size())
	for i in _reach_ids.size():
		_reach_rows[i].text = _room_name(_reach_ids[i])
		_reach_hot[i] = 0.0
		_reach_vis[i] = 0.0      # 全部先藏起来，扫到一个露一个
	var s := size if size.x > 1.0 else get_viewport_rect().size
	_place_reach(s)


## 机位名。走 Label + tr()（memory/ui-text-label-i18n），key 在 rooms.json 里；
## 值班室单独给（它在表里没有 name_key）。
func _room_name(rid: String) -> String:
	var d := get_tree().get_first_node_in_group("dream_floor")
	if d == null:
		return rid
	if bool(d.call("is_target", rid)):
		return tr("DRM_OFFICE")
	var key := String((d.call("info", rid) as Dictionary).get("name_key", ""))
	if key.is_empty():
		return rid
	var txt := tr(key)
	return rid if txt == key else txt


## 准星该咬住谁、咬在哪儿。`{"to": id, "at": 屏幕坐标}`，空字典 = 圈里没东西。
##
## **判定在 `dream_doors.nearest_at()` 里**，理由同上：那批按钮的屏幕位置是
## 那边每帧投影出来的，在这儿再算一遍等于把那套换算抄第二份。
func _lock_hit() -> Dictionary:
	var d := get_tree().get_first_node_in_group("dream_floor")
	if d == null:
		return {}
	var doors := d.get_node_or_null(^"hud/doors")
	if doors == null or not doors.has_method(&"nearest_at"):
		return {}
	var s := size if size.x > 1.0 else get_viewport_rect().size
	return doors.call("nearest_at", s * 0.5, LOCK_R) as Dictionary


## "信号强度" 0..1 —— 这间屋有几条路，最多按 8 条算满。
##
## **拿玩法里真有的东西驱动 HUD**，别用一条假的正弦：假的看久了就是壁纸，
## 真的会让玩家学会"条子越长路越多"，等于白送一层情报。
func _signal() -> float:
	var d := get_tree().get_first_node_in_group("dream_floor")
	if d == null:
		return 0.5
	var n: int = (d.call("neighbours", String(d.get("room"))) as Array).size()
	return clampf(float(n) / 8.0, 0.12, 1.0)


## 表盘上那根指针 —— 代码画，跟着相机的朝向走。
## 画在 `_draw` 里而不是再做一张 PNG：它是**唯一一件位置每帧都变**的东西，
## 做成图还要每帧改 rotation 和 pivot，不如两行 draw_line。
func _draw() -> void:
	# **涟漪先画**：它跟表盘、水平仪谁在上面都无所谓，但要在最外面那一句
	# `if _dial == null: return` **之前** —— 没有表盘的时候点击照样该有反馈。
	_draw_pings()
	if _dial == null:
		return
	var c := _dial.position + _dial.size * 0.5
	var cam := _find_cam()
	var a := deg_to_rad(200.0 + 140.0 * 0.5)
	if cam != null:
		# current_yaw 是图上角度（-180..180），映射到表盘那 140 度扇区
		var y: float = float(cam.call("current_yaw"))
		a = deg_to_rad(200.0 + 140.0 * clampf((y + 180.0) / 360.0, 0.0, 1.0))
	var r := _dial.size.x * 0.36
	draw_line(c, c + Vector2(cos(a), sin(a)) * r,
			Color(0.776, 1.0, 0.941, 0.9), 3.0, true)
	draw_circle(c, 5.0, Color(0.776, 1.0, 0.941, 0.9))
	_draw_horizon()
	_draw_brief()
	_draw_cursor()


## 左下角那条简介外面的一小段引导线。
##
## 只画**一竖一横**：竖线立在文字左边当"这是一条读数"的标记，
## 横线压在文字下面把它跟上面的电平条隔开。再多就跟表盘打架了。
func _draw_brief() -> void:
	if _brief == null or _brief_a < 0.02:
		return
	var o := _brief.position
	var h := _brief.size.y
	var c := Color(C_BRIEF_BAR.r, C_BRIEF_BAR.g, C_BRIEF_BAR.b,
			C_BRIEF_BAR.a * _brief_a)
	draw_line(o + Vector2(-14.0, 2.0), o + Vector2(-14.0, h - 2.0), c, 4.0)
	# 横线的长度跟着文字走 —— 固定长度在中英文之间会一头长一头短。
	var w: float = minf(_brief.get_minimum_size().x + 12.0, BRIEF_W)
	draw_line(o + Vector2(-14.0, h + 3.0), o + Vector2(w, h + 3.0),
			Color(c.r, c.g, c.b, c.a * 0.5), 2.0)


## 跟着鼠标那一组里**画出来**的那半：四根短刻度 + 转头那一侧的两个尖角。
##
## 为什么这两样不做成 PNG：刻度要跟着"压没压在出口上"张合、
## 尖角要跟着转头速度亮灭 —— 两件都是每帧在变的量，做成图还得每帧改
## position/modulate，不如四行 draw_line。
func _draw_cursor() -> void:
	var m := get_local_mouse_position()
	var gap := CUR_GAP + 10.0 * _cur_on
	var col := Color(C_CUR.r, C_CUR.g, C_CUR.b, C_CUR.a).lerp(C_LOCK, _cur_on)
	var w := 2.0 + 1.6 * _cur_on
	for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		draw_line(m + d * gap, m + d * (gap + CUR_TICK), col, w, true)
	# 转头的尖角：往哪边转，哪边亮。强度按转速给，停下来就没了。
	# `_rate` 是 `_process` 里算好的（度/秒），120 度/秒当作满格。
	var turn: float = clampf(absf(_rate) / 120.0, 0.0, 1.0)
	if turn < 0.04:
		return
	var sx := 1.0 if _rate > 0.0 else -1.0
	var tc := Color(C_CUR.r, C_CUR.g, C_CUR.b, 0.9 * turn)
	for i in 2:
		var x := m.x + sx * (CUR_CHEV + i * 11.0)
		draw_line(Vector2(x, m.y - 9.0), Vector2(x + sx * 7.0, m.y), tc, 3.0, true)
		draw_line(Vector2(x + sx * 7.0, m.y), Vector2(x, m.y + 9.0), tc, 3.0, true)


## 画面下方那条航向带。理由和参数见 HZ_* 那段常量。
##
## **整条带子绕自己的中心滚转**：`draw_set_transform` 一次搞定，
## 比给每根刻度各自算旋转短得多，也不会在转角处累积误差。
func _draw_horizon() -> void:
	var cam := _find_cam()
	if cam == null:
		return
	var s := size if size.x > 1.0 else get_viewport_rect().size
	var c := Vector2(s.x * 0.5, s.y - HZ_BOTTOM)
	var yaw: float = float(cam.call("current_yaw"))
	var half := HZ_W * 0.5

	draw_set_transform(c, deg_to_rad(_roll), Vector2.ONE)
	# 基线
	draw_line(Vector2(-half, 0), Vector2(half, 0), C_HZ_DIM, 3.0, true)
	# 刻度：每 5 度一根，15 度加长，45 度最长（那四根是"方位"）
	var d0 := int(floor((yaw - 100.0) / 5.0)) * 5
	var d1 := int(ceil((yaw + 100.0) / 5.0)) * 5
	# 步长 5：range(from, to, step)，GDScript 的 range 跟 Python 一样
	for deg in range(d0, d1 + 1, 5):
		var x := float(deg - yaw) * HZ_PX_PER_DEG
		if absf(x) > half:
			continue
		var m := ((deg % 360) + 360) % 360
		var h := HZ_TICK_MIN
		var col := C_HZ_DIM
		if m % 45 == 0:
			h = HZ_TICK_CARD
			col = C_HZ_HOT
		elif m % 15 == 0:
			h = HZ_TICK_MAJ
			col = C_HZ
		draw_line(Vector2(x, -h), Vector2(x, 0.0), col,
				(3.0 if m % 45 == 0 else 2.0), true)
	# 出口在带子上的位置
	_draw_pips(yaw, half)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# 中间那个卡尺 —— **不跟着滚**，它代表"你正对着的方向"，是唯一的定盘星
	var caret := PackedVector2Array([
		c + Vector2(0.0, 8.0), c + Vector2(-16.0, 34.0), c + Vector2(16.0, 34.0)])
	draw_colored_polygon(caret, C_HZ_HOT)
	draw_line(c + Vector2(0.0, -HZ_TICK_CARD - 10.0), c + Vector2(0.0, 6.0),
			C_HZ_HOT, 3.0, true)


## 把这间屋每个出口画成带子上的一个小菱形。
##
## `rooms.json` 里每扇门的 `rel` 是它**相对全景正中**的角度，
## 而 `current_yaw()` 也是同一套（图上角度），所以差值直接就是
## "它在我正前方左右多少度"。
func _draw_pips(yaw: float, half: float) -> void:
	var d := get_tree().get_first_node_in_group("dream_floor")
	if d == null:
		return
	var r: Dictionary = d.call("info", String(d.get("room")))
	for e_any in (r.get("doors", []) as Array):
		var e: Dictionary = e_any
		var off: float = float(e.get("rel", 0.0)) - yaw
		off = fmod(off + 540.0, 360.0) - 180.0
		var x := off * HZ_PX_PER_DEG
		if absf(x) > half:
			continue
		var col := C_PIP_DOOR
		if bool(e.get("target", false)):
			col = C_PIP_TARGET
		elif bool(e.get("vent", false)):
			col = C_PIP_VENT
		var y := -HZ_TICK_CARD - 14.0
		draw_colored_polygon(PackedVector2Array([
			Vector2(x, y - 7.0), Vector2(x + 6.0, y),
			Vector2(x, y + 7.0), Vector2(x - 6.0, y)]), col)


## 找那台全景相机。**从 `dream_floor` 那个节点往下找，不要用
## `get_tree().current_scene`。**
##
## 这个场景可以被别人当子场景挂起来跑（宣传图探针 `art/script/promo/shot.gd`
## 就是把它实例化进一个 SubViewport），那时候 `current_scene` 是**探针那一屏**，
## 底下根本没有相机 —— 表现是水平仪整条不画，而且一声不吭。
## 认能力不认路径（`current_yaw`），这样相机改名也不会断。
func _find_cam() -> Node:
	var root := get_tree().get_first_node_in_group("dream_floor")
	if root == null:
		root = owner if owner != null else get_tree().current_scene
	if root == null:
		return null
	for c in root.get_children():
		if c.has_method(&"current_yaw"):
			return c
	return null


## 点击涟漪：一圈炸开的环 + 几根放射线。点在出口上的那一圈更大更亮（金）。
##
## **跟 3F 狼视角那份是同一段**（`wolf_hud._draw_pings`）—— 改一处就要两处
## 一起改，理由见 PING_SEC 那段。
func _draw_pings() -> void:
	for d in _pings:
		var k: float = clampf(float(d["t"]) / PING_SEC, 0.0, 1.0)
		var hit: bool = bool(d["hit"])
		var p: Vector2 = d["pos"]
		# 扩得先快后慢（1 - (1-k)^2）：炸开那一下要冲出去，收尾要拖住
		var e := 1.0 - (1.0 - k) * (1.0 - k)
		var r := lerpf(PING_R0, PING_R1_HIT if hit else PING_R1, e)
		var a := (1.0 - k) * (1.0 if hit else 0.8)
		var c := C_LOCK if hit else C_PING
		draw_arc(p, r, 0.0, TAU, 40, Color(c.r, c.g, c.b, a),
				(5.0 if hit else 3.0) * (1.0 - k * 0.6), true)
		# 放射线：从环上往外挑一小截，点中时给八根、点空给四根
		var n := 8 if hit else 4
		var off := 0.0 if hit else PI * 0.25
		for i in n:
			var ang := off + TAU * float(i) / float(n)
			var dir := Vector2(cos(ang), sin(ang))
			draw_line(p + dir * r, p + dir * (r + 18.0 * (1.0 - k)),
					Color(c.r, c.g, c.b, a * 0.8), 3.0, true)
