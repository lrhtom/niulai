#!/bin/bash
# 出 GIF 缩略图。渲一串 PNG（shot.gd 的连拍模式）再用 make_gif.py 装起来。
#
#   ./gif.sh              全部候选
#   ./gif.sh baozi        只出这一个
#
# 成品落在 promo/gif/<名字>.gif，中间那串 PNG 落在 promo/gif/frames/。
#
# ## 为什么是"闪光灯"这个循环
#
# 4F 的闪光灯本来就是**硬开硬灭**：按一下整间屋亮到顶，0.9 秒淡回全黑，
# 1.0 秒充好电。这条曲线自己就是一个循环 —— 从最亮开始录，录到全黑，
# 接回开头那一下硬切正好读作"它又闪了一次"。
# 不用挑帧、不用交叉淡入、不用凑首尾，是这个游戏里现成的一段动画。
#
# ## `--fixed-fps` 不能省
#
# 连拍的"间隔"数的是**引擎帧**，而引擎帧不等于固定时长：这个探针每帧要渲一张
# 2560x1600 的 SubViewport，实际只跑到十几 fps，一帧就是六七十毫秒的真实时间。
# 按 60 fps 估出来的间隔全是错的 —— 第一版按"间隔 4 帧 = 1/15 秒"录，
# 结果 0.9 秒的淡出五帧就走完了，剩下 25 帧全是黑的。
#
# `--fixed-fps 30` 把 delta 钉死成 1/30 秒，跟真实耗时脱钩（Godot 录屏用的就是
# 这个开关）。之后"一帧 = 1/30 秒"才是真的，GIF 的帧率照抄就行。
G="D:/destop/Godot_v4.7.1-stable_win64.exe"
O="D:/godot/project/exp/promo/gif"
F="$O/frames"
mkdir -p "$F"
FILTER="$*"

# 40 张 x 间隔 1 帧 @ fixed-fps 30 = 1.33 秒。闪光灯 fade 0.9 秒、指数 2.2，
# 所以头 0.7 秒（21 张）是有效的淡出，后面是黑 ——
# 黑那一段交给 make_gif.py 合成一帧，所以多录几张不花体积。
BURST="40:1"
# 相机固定在全景正中；HUD 全关掉 —— 缩略图上房间名和平板提示条都是噪音。
CAM="set:f4_player:process_mode:4|pos:f4_player:0:0|set:hud_top/panel:visible:false|set:hud_top/tablet:visible:false|set:hud/doors:visible:false"

shot() {  # 名字 房间 spotx spoty
  if [ -n "$FILTER" ]; then
    local hit=0
    for w in $FILTER; do case "$1" in *"$w"*) hit=1;; esac; done
    [ $hit -eq 0 ] && return
  fi
  printf '%-14s ' "$1"
  rm -f "$F/$1"_[0-9][0-9][0-9].png
  # poke 的**最后一步**必须是 fire —— 连拍第 0 张就是最亮那一帧，
  # 它同时是循环起点和浏览器不放动画时显示的静帧。
  timeout 300 "$G" --path . --windowed --resolution 640x400 --audio-driver Dummy \
    --fixed-fps 30 --quit-after 6000 art/script/promo/shot.tscn -- \
    "res://floor_scene/f4/floor4.tscn" "$F/$1.png" 90 \
    "call:.:enter:$2|set:hunt:process_mode:4|set:bg/baozi:room:$2|set2:bg/baozi:spot:$3:$4|set:bg/baozi:yaw_deg:0|call:bg/baozi:_sync|$CAM|call:flash_light:fire" \
    "loc:zh_CN" "$BURST" > "/tmp/gif_$1.log" 2>&1
  local n=$(ls "$F/$1"_[0-9][0-9][0-9].png 2>/dev/null | wc -l)
  if [ "$n" -gt 0 ]; then
    echo "渲了 $n 帧"
    python art/script/promo/make_gif.py "$F/$1" "$O/$1.gif" --every 3 --fps 10 --tail 0.55
  else
    echo "挂了 -> /tmp/gif_$1.log"; grep -iE "error|找不到|没有方法" "/tmp/gif_$1.log" | head -3
  fi
}

# spot 是**房间局部米**，(x, y)。经度 = atan2(x, y) + 房间 heading，要它在正中
# 就让这个和 ≈ 0；长度就是离镜头多远，越近它在画面里越大（scale ∝ 1/距离）。
#   cell2 heading 0      烘道前段，一排下线的玩偶挂在输送链上
#   rack3 heading 45.45  总装线 C·缝合，墙是浅色的，小图上更跳
#
# **在用的是 baozi_close**。三个候选按卡片实际尺寸（330x186）比过：
#   baozi_line   豹拉偏在右边，门框和料台把画面切得很碎，小图上一团乱
#   baozi_tunnel 构图最稳，但 2.38 米远，缩到卡片上豹拉只有六十来像素
#   baozi_close  同一个机位挪到 1.88 米，豹拉占到画高一半 ——
#                缩略图是要在一格一格的列表里被认出来的，主体必须够大
shot baozi_close  cell2  0.26  1.88
shot baozi_tunnel cell2  0.33  2.38
shot baozi_line   rack3 -1.70  1.68
