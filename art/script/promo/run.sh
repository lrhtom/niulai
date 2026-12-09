#!/bin/bash
# 批量出宣传图。一场景一进程 —— 互不污染，某一张崩了不连累其余。
#
#   ./run.sh                   全部，中文（跟历史那 20 张一致）
#   ./run.sh -l en             全部，英文，落到 promo/en/
#   ./run.sh -l en f3 f4       只出名字里带 f3 / f4 的，英文
#   ./run.sh f4_flash          只出这一张
#
# 语言走 shot.gd 的 `pre` 里那个 `loc:`，它调的是
# I18n._set_locale_internal(code, false) —— **不写盘**，截完英文图
# 不会把用户自己的游戏改成英文。
G="D:/destop/Godot_v4.7.1-stable_win64.exe"
LOC="zh_CN"
if [ "$1" = "-l" ]; then LOC="$2"; shift 2; fi
O="D:/godot/project/exp/promo"
[ "$LOC" != "zh_CN" ] && O="$O/$LOC"
mkdir -p "$O"
FILTER="$*"

shoot() {  # 名字 场景 帧数 poke pre
  # 名字过滤：给了词就只跑名字里含这些词的
  if [ -n "$FILTER" ]; then
    local hit=0
    for w in $FILTER; do case "$1" in *"$w"*) hit=1;; esac; done
    [ $hit -eq 0 ] && return
  fi
  printf '%-18s ' "$1"
  # 语言拼在 pre 的最前面。pre 是 `|` 分步的，本来就为空时不要留一个空步。
  local pre="loc:$LOC"
  [ -n "$5" ] && pre="$pre|$5"
  timeout 180 "$G" --path . --windowed --resolution 640x400 --audio-driver Dummy \
    --quit-after 3000 art/script/promo/shot.tscn -- "$2" "$O/$1.png" "$3" "$4" "$pre" \
    > "/tmp/shot_$1.log" 2>&1
  if [ -f "$O/$1.png" ]; then
    echo "ok  $(stat -c%s "$O/$1.png" | awk '{printf "%.1f MB",$1/1048576}')"
  else
    echo "挂了 -> /tmp/shot_$1.log"; grep -iE "error|找不到|没有方法" "/tmp/shot_$1.log" | head -3
  fi
}

# ---------------------------------------------------------------- B1 值班室 + 2F
shoot 01_title      res://start.tscn                 200 "" ""
shoot 02_office     res://main.tscn                  150 "" ""
shoot 03_monitor    res://main.tscn                  150 "call:player/cam:_on_hover:true|wait:70" ""
# **回头看默认是全黑的** —— 手电要按住左键才亮（look_back.gd 开头那段）。
# 只转身不点灯，拍出来是一张 24 KB 的纯黑图。挂脚本的节点是 `player/touch`。
# 光靠 `set_torch:true` 没用：`_process` 每帧都拿 `Input.is_mouse_button_pressed`
# 重算一遍（look_back.gd 那句"按住才亮"），下一帧就被按回 false。
# 所以**先把那个节点的 _process 关掉**（process_mode:4 = DISABLED）再点灯。
# 关之前要留够帧数让它把 visible / position / scale 都算对。
# **而且要让背后真的站着东西。** 光点亮手电只是一片空屋子（黑得看不出内容），
# 回头看这个玩法的意义就是"背后有人"。`background_look_back` 底下三只
# 默认 visible=false，掀开一只（牛来妈趴窗）拍。
shoot 04_lookback   res://main.tscn                  150 "set:background_look_back/mama_cow_in_window:visible:true|call:player:_on_turn_pressed|wait:60|set:player/touch:process_mode:4|call:player/touch:set_torch:true|wait:12" ""
shoot 05_doorshut   res://main.tscn                  150 "call:background_front:left_door_button_clikced|wait:50" ""
shoot 06_f2_hall    res://floor_scene/floor2.tscn    150 "" ""
shoot 07_f2_phone   res://floor_scene/floor2.tscn    150 "call:f2_player/phone:_enter:2|wait:50" ""
shoot 08_f2_note    res://floor_scene/floor2.tscn    150 "call:f2_player/phone:_enter:2|wait:30|set:f2_player/phone/map:_picked:fix|call:f2_player/phone/map:_apply_note|wait:25" ""
shoot 09_fixroom    res://floor_scene/fix_room.tscn  150 "" ""
shoot 10_sonar      res://floor_scene/fix_room.tscn  150 "call:bg/cam_yunque:_on_hover:true|wait:70" ""
shoot 11_fixpanel   res://floor_scene/fix_room.tscn  150 "call:bg/cam_yunque:_on_hover:true|wait:55|set:bg/cam_yunque/display_screen/sidebar/tab_fix:button_pressed:true|wait:35" ""
shoot 12_blackout   res://floor_scene/fix_room.tscn  150 "signal:bg/light_button:pressed|wait:50" ""
shoot 13_customnight res://custom_night.tscn         140 "" ""
# 商店 / 邮箱 / 档案 **不再是三个场景** —— 2026-09-07 它们变成「牛来 OS」
# 桌面上的三扇窗（用户令：重写成 windows 布局）。所以这几张都进同一个场景，
# 靠 poke 里那句 `call:.:open_app:<id>` 把对应的窗开出来。
# id 见 code/os/os_desktop.gd 的 APPS：file / doc / shop / mail / web / set。
shoot 14_shop       res://niulai_os.tscn             140 "call:.:open_app:shop" ""
shoot 15_mail       res://niulai_os.tscn             140 "call:.:open_app:mail" ""
shoot 16_staff      res://niulai_os.tscn             140 "call:.:open_app:file" ""
shoot 16_os_doc     res://niulai_os.tscn             140 "call:.:open_app:doc" ""
shoot 16_os_web     res://niulai_os.tscn             140 "call:.:open_app:web" ""
shoot 16_os_set     res://niulai_os.tscn             140 "call:.:open_app:set" ""
shoot 17_promotion  res://promotion.tscn             140 "" ""
shoot 18_gameover   res://game_over.tscn             140 "" ""

# ---------------------------------------------------------------- 3F 制作部
# 这一层是俯视摸黑图，默认状态**本来就该几乎全黑** —— 20 那张不是拍砸了。
# 21 要趁音波推出去的半路拍：max_r 235 px / wave_speed 300 px·s⁻¹ = 0.78 秒到头，
# 26 帧 ≈ 0.43 秒，波前还在飞、余晖已经铺开。
shoot 20_f3_dark    res://floor_scene/f3/floor3.tscn 150 "" ""
shoot 21_f3_echo    res://floor_scene/f3/floor3.tscn 150 "call:echo:ping|wait:26" ""
# 狼平常是黑的，只有音波扫到才现形（f3_wolf.gd 的设计）。所以得先把它冻住
# 挪到玩家旁边（玩家在 453,131；这个点离它 80 px，在 235 px 的照明半径里），
# 再放一发。不冻的话它下一帧就自己走了。
shoot 22_f3_wolf    res://floor_scene/f3/floor3.tscn 150 "set:wolf:process_mode:4|pos:wolf:520:175|call:echo:ping|wait:26" ""
shoot 23_f3_phone   res://floor_scene/f3/floor3.tscn 150 "call:hud/phone:_enter:2|wait:40" ""
shoot 24_f3_rooms   res://floor_scene/f3/floor3.tscn 150 "call:hud/phone:_enter:2|wait:30|set:hud/phone/tabs/tab_rooms:button_pressed:true|wait:20" ""

# ---------------------------------------------------------------- 3F 狼的维修室
shoot 25_f3_fixroom res://floor_scene/f3/wolf_fix.tscn 150 "" ""
# 病毒是 5-10 秒长一个，等不起。手动把倒计时按到 0 再敲三下 `_tick_virus`，
# 就有三个（KILL_AT 是 5，不会当场跳杀）。
shoot 26_f3_pov     res://floor_scene/f3/wolf_fix.tscn 150 "set:.:_spawn:0|call:.:_tick_virus:0.02|set:.:_spawn:0|call:.:_tick_virus:0.02|set:.:_spawn:0|call:.:_tick_virus:0.02|call:.:_enter_wolf|wait:70" ""
# 翻到「训练任务」要**按那颗 tab 按钮**，别直接写 `_tab` ——
# tab 条的高亮是按钮自己的 toggle 状态，写变量只换页不换高亮，
# 截出来是「任务描述」亮着却显示训练页，一眼假。
MONTAB="call:mon:_on_hover:true|wait:45|set:mon/panel/body/screen/tabs/t1:button_pressed:true|wait:8"
shoot 27_f3_train   res://floor_scene/f3/wolf_fix.tscn 150 "$MONTAB|wait:12" ""
# 第 3、4 段平时要前面几段做完才进得去。截图直接写 `_game` 再 `_show()`，
# 绕开 `_enter()` 里那道解锁判定 —— 那道判定是玩法，不该为了拍照改掉。
#
# SFT 还要把关卡推到第 7 关（8x8）：第 1 关只有 2x2 四块，
# 看不出"格子越来越多"这条难度曲线，而那正是这一关唯一的机制。
# 改完 `level` 必须调 `_build()`，格子是它铺的。
shoot 28_f3_sft     res://floor_scene/f3/wolf_fix.tscn 150 "$MONTAB|set:mon/panel/body/screen:_game:2|call:mon/panel/body/screen:_show|set:mon/panel/body/screen/game_sft:level:7|call:mon/panel/body/screen/game_sft:_build|wait:20" ""
shoot 29_f3_rlhf    res://floor_scene/f3/wolf_fix.tscn 150 "$MONTAB|set:mon/panel/body/screen:_game:3|call:mon/panel/body/screen:_show|wait:30" ""

# ---------------------------------------------------------------- 4F 总装车间
# **每张都要 `pos:f4_player:0:0`**：shot.tscn 里鼠标停在 (0,0)，floor2_player
# 会一路把相机推到全景的左上角。先 process_mode:4 冻住再摆，不然下一帧又被推走。
# (0,0) = 全景正中（bg 勾了 centered、摆在原点）。
F4CAM="set:f4_player:process_mode:4|pos:f4_player:0:0"
shoot 30_f4_dark    res://floor_scene/f4/floor4.tscn 150 "call:.:enter:rack2|$F4CAM|wait:10" ""
shoot 31_f4_flash   res://floor_scene/f4/floor4.tscn 150 "call:.:enter:rack2|$F4CAM|call:flash_light:fire|wait:6" ""
# 豹拉的 `spot` 是**房间局部米**，得自己算 —— `hunt._place()` 摇的是随机方位，
# 而全景 360 度、镜头只看 160 度，随机摆有一多半落在画外（第一版就是空屋子）。
#
# f4_baozi._place() 那条式子：经度 = atan2(spot.x, spot.y) + 房间 heading。
# 要它出现在画面正中就让经度 ≈ 0，即 atan2(x, y) = -heading。
#   cell2 heading 0     -> (0.8, 2.9) 是正前方偏右 15 度、3 米远
#   rack3 heading 45.45 -> (-2.0, 2.0) 抵掉那 45 度
#
# `yaw_deg` 也**必须显式写 0**（0 = 正对镜头）：hunt._ready() 开局就摇过一次
# 随机朝向，只盖 room/spot 的话拍到的是那个随机值 —— 第一版拍成了侧身。
shoot 32_f4_baozi   res://floor_scene/f4/floor4.tscn 150 "call:.:enter:cell2|set:hunt:process_mode:4|set:bg/baozi:room:cell2|set2:bg/baozi:spot:0.8:2.9|set:bg/baozi:yaw_deg:0|call:bg/baozi:_sync|$F4CAM|call:flash_light:fire|wait:6" ""
# 平板默认停在「数据」页，所以 33 要**显式** _pick:0 翻到「帮助」——
# 不翻的话 33 和 34 会是同一张图。帮助页第一行就是这一夜的目标，值得单独一张。
shoot 33_f4_tablet  res://floor_scene/f4/floor4.tscn 150 "call:.:enter:corm_c|$F4CAM|call:hud_top/tablet:raise|wait:40|call:hud_top/tablet:_pick:0|wait:15" ""
shoot 34_f4_data    res://floor_scene/f4/floor4.tscn 150 "call:.:enter:corm_c|$F4CAM|call:hud_top/tablet:raise|wait:40|call:hud_top/tablet:_pick:1|wait:15" ""
shoot 35_f4_fill    res://floor_scene/f4/floor4.tscn 150 "call:.:enter:air|$F4CAM|call:hud_top/tablet:raise|wait:40|call:hud_top/tablet:_pick:2|wait:15" ""
# 电击那一下：白幕 + 豹拉的 shock 那 4 帧（专门为这一下渲的抽搐）。
# 白幕 SHOCK_PEAK 0.86 / SHOCK_FADE 0.42 秒 —— 6 帧（0.1 秒）时还接近全白，
# 屋子和豹拉都还透得出来。再晚就只剩白，再早就看不出被电了。
shoot 36_f4_shock   res://floor_scene/f4/floor4.tscn 150 "call:.:enter:rack3|set:hunt:process_mode:4|set:bg/baozi:room:rack3|set2:bg/baozi:spot:-2.0:2.0|set:bg/baozi:yaw_deg:0|call:bg/baozi:_sync|call:bg/baozi:set_clip:shock|$F4CAM|call:flash_light:fire|wait:3|call:eyes:shock|wait:6" ""
# 缺氧黑幕：`o2` 是楼层的变量，但画黑幕的是 eyes，它只认 o2_changed 信号。
# 直接写变量不发信号，所以两边都要动一下。eyes 的 LERP 是 6/秒，等 60 帧才到位。
#
# **一定要同时开闪光灯**：黑幕的浓度 = 1 - 氧气x5，10% 氧就是压掉一半。
# 不开灯的话屋子本来就是黑的，再压一半还是黑的 —— 第一版截出来是一整块黑，
# 看不出"视野在收窄"这件事。开着灯才看得出被吃掉的是**边上**那一圈。
shoot 37_f4_lowo2   res://floor_scene/f4/floor4.tscn 150 "call:.:enter:corn_e|$F4CAM|set:.:o2:0.10|call:eyes:_on_o2:0.10|wait:55|call:flash_light:fire|wait:6" ""

# ---------------------------------------------------------------- 这一版新加的
# 名单原来停在 4 楼。下面这几张是 2026-09 之后加的东西，发页面必须有：
# 主菜单（现在的起始场景）、账号位、回家那间屋、5F/梦境、6F、制作引擎。
#
# gate 有一段**四拍开场**（标题淡入 -> 移到左上 -> 菜单淡入，约 4 秒），
# 所以稳定帧给到 280；给少了拍到的是黑屏或者标题还在正中间。
shoot 40_gate       res://gate.tscn                  280 "" ""
shoot 41_accounts   res://gate.tscn                  280 "call:.:_open_accounts|wait:45" ""
shoot 42_home       res://home-behind_the_screen.tscn 150 "" ""
shoot 43_f5_hall    res://floor_scene/f5/floor5.tscn 150 "" ""
shoot 44_f5_dream   res://floor_scene/f5/dream_you_are_niulai_ma.tscn 200 "" ""
shoot 45_f6_hall    res://floor_scene/f6/floor6.tscn 150 "" ""
# **制作引擎不走这个截图器。** 它的界面全在自建的 Control 树里，shot.tscn 那个
# SubViewport 拍出来是一张 12 色的空图（2560x1600 只有 12 种颜色 = 基本全黑）。
# 引擎有自己的截图探针，用那个：
#   Godot --path . --windowed --resolution 640x400 --audio-driver Dummy \n#         --quit-after 6000 art/script/promo/engine_walk.tscn -- user://engwalk_en en
# 出图在 user://engwalk_en/，04_rooms.png 和 02_menu.png 是最能说明问题的两张。

# ---- 补覆盖（2026-09-09）：这几屏原来一张都没有
# 断电那一段：全场唯一一次"电用光了会怎样"。
shoot 48_powerout   res://power_out.tscn             160 "" ""
# 熬到 6 点的结算屏。
shoot 49_shiftwin   res://shift_win.tscn             160 "" ""
# 6F 的 CEO 房 —— 制作引擎的入口就藏在这间的沙盘上。
# 走 `Global.f6_entry`（f6_floor 进场读完即清），不设的话落在前台。
shoot 50_f6_ceo     res://floor_scene/f6/floor6.tscn 170 "" "gset:f6_entry:ceo"
# 2F 的平板（跟 3F/4F 的不是一套界面）。
shoot 51_f2_tablet  res://floor_scene/floor2.tscn    160 "call:f2_player/tablet:_enter:2|wait:50" ""

# ---- 正式版补的（2026-09-12 用户令「更新双语宣传为正式版本 并且将图片也更新/添加」）
# **这一批要在演示存档里拍**：先跑 `_seed_promo.tscn`，再用同一个 APPDATA 跑这个脚本 ——
#   ISO="$APPDATA/niulai_probe/_promo"
#   APPDATA="$ISO" Godot --path . --headless res://art/script/promo/_seed_promo.tscn
#   APPDATA="$ISO" bash art/script/promo/run.sh -l en
# 不换 APPDATA 的话账号页拍到的是玩家自己的真存档（上一版就是这么拍的）。
#
# B2 顶级研发部：中间那只 agent 牛来**买了才有热区**（演示存档 1 号买了）
shoot 52_b2         res://floor_scene/b2.tscn        170 "" ""
# 牢房：自爆结局之后那个号只剩这一屏，「贿赂看守」那颗键上印着身上多少钱
shoot 53_prison     res://ending/prison.tscn         200 "" ""
# 自定义夜第 2 页 = 老板视察模式（要老板级 —— 演示存档 1 号是老板）
shoot 54_cn_boss    res://custom_night.tscn          140 "call:.:_flip:1|wait:20" ""
