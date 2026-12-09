# -*- coding: utf-8 -*-
"""
run_name_probe.py —— 跑「存档不许同名」那个探针，**不碰玩家的真存档**

    python art/script/run_name_probe.py

## 为什么要包一层

`art/script/promo/_probe_names.gd` 要真的建号、删号、改名才验得出那条规则，
而那三件事全是往 `user://` 写盘。直接跑就是拿玩家的真存档做试验 ——
这个项目为这件事栽过两次（memory/probe-deleted-user-save）。

## 怎么隔离（2026-09-11 改成这样，跟 run_isolated.py 同一套）

只给这一个 Godot 子进程换掉 APPDATA 环境变量，指到 `%APPDATA%/niulai_nametest/`，
探针的 user 目录整个落在那里面。**工程里一个文件都不改** —— 旧做法往 project.godot
临时塞两行，开着的编辑器会把它读进内存、导出的发布版就写死了那个目录（见 run_isolated.py 文件头）。

探针自己还会再查一道：user 目录里没有 `/niulai_nametest/` 这一段就拒绝跑 ——
有人不经过这个脚本、直接跑那个 tscn，也不会落到真存档上。
"""

import subprocess
import sys

from run_isolated import GODOT, PROJ, isolated_env, leftover, user_dir_under

TAG = "niulai_nametest"


def main():
    if leftover():
        print("[names] project.godot 里还留着旧版脚本临时加的两行，先删掉")
        return 2
    env, root = isolated_env(TAG)
    r = subprocess.run(
        [GODOT, "--headless", "--path", PROJ,
         "res://art/script/promo/_probe_names.tscn"],
        capture_output=True, text=True, encoding="utf-8", errors="replace",
        timeout=180, env=env)
    for line in (r.stdout or "").splitlines():
        if line.startswith("[names]") or line.strip().startswith(("[ok]", "[NG]")):
            print(line)
    for line in (r.stderr or "").splitlines():
        if "[names]" in line or "SCRIPT ERROR" in line:
            print(line)
    print("[names] user 目录 %s" % user_dir_under(root))
    return r.returncode


if __name__ == "__main__":
    sys.exit(main())
