# -*- coding: utf-8 -*-
"""
run_isolated.py —— 在一个**单独的 user 目录**里跑某个探针场景，不碰玩家的真存档

    python art/script/run_isolated.py res://art/script/promo/_probe_boss.tscn [godot 参数...] [-- 探针参数...]

## 什么时候必须走这个

一个场景**一加载就写盘**的时候。老板结局 `you are boss.tscn` 的 `_ready()` 调
`PlayersData.win_boss()`（兜底用的）—— 直接跑就是给玩家当前那个号记一次老板结局、
发两封信、升 BOSS（memory/probe-deleted-user-save 里记着上一次就是这么改坏的）。
探针切语言也会写 settings.cfg。单独的目录里这些都随便写。

## 怎么隔离（2026-09-11 改成这样）

**只给这一个 Godot 子进程换掉 APPDATA 环境变量**，指到 `%APPDATA%/niulai_probe/`。
Windows 上 Godot 的 user:// = APPDATA + `Godot/app_userdata/<项目名>`（开了自定义目录就是
APPDATA + 目录名），所以探针的 user 目录整个落在 `%APPDATA%/niulai_probe/` 里面。
**工程里一个文件都不改。**

## 旧做法为什么不能再用

旧做法是跑的时候往 project.godot 塞两行（use_custom_user_dir / custom_user_dir_name），
跑完删掉。2026-09-10 晚上用户的编辑器一直开着，探针跑的那几分钟里编辑器把这两行
读进了内存，文件还原之后内存里的没撤 —— 第二天从编辑器导出的发布版 exe 里就写死了
`niulai_probe`：发布版的存档跑进了探针目录，跟编辑器里 F5 看到的不是一份
（用户令：「桌面发布版的 exe 和 godot 里面调试 exe 为什么玩家数据不一样」）。
环境变量只活在这一个子进程里，开着的编辑器、F5、导出都碰不到它。
导出那头另有一道保险：`addons/niulai_export_guard`（导出时用户目录指着探针目录就当场改回来）。

## 探针自己还要再查一道

探针开头查 `OS.get_user_data_dir()` 里有没有 `/niulai_probe/` 这一段，没有就拒绝跑 ——
有人不经过这个脚本、直接用 Godot 打开探针场景时，user 目录就是玩家的真存档。

跑完截图在 user 目录底下（最后一行打印出来）。
"""

import io
import os
import re
import shutil
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.abspath(os.path.join(HERE, "..", ".."))
# CI and other computers can select the engine without changing this file.
GODOT = (os.environ.get("GODOT_BIN") or shutil.which("godot")
         or shutil.which("godot4") or r"D:/destop/Godot_v4.7.1-stable_win64.exe")
TAG = "niulai_probe"
DEFAULT_ARGS = ["--windowed", "--resolution", "1280x800", "--position", "0,0",
                "--audio-driver", "Dummy", "--fixed-fps", "60"]
## 旧版包装脚本塞进 project.godot 的记号。还在 = 旧脚本跑到一半被掐了、那两行没删掉
OLD_MARKS = ("run_isolated.py 临时加的", "run_name_probe.py 临时加的")


def isolated_env(tag):
    """子进程用的环境：APPDATA 换成 %APPDATA%/<tag>（没有就建）。返回 (env, 那个目录)。"""
    base = os.environ.get("NIULAI_TEST_ROOT") or os.environ.get("APPDATA") or tempfile.gettempdir()
    root = os.path.abspath(os.path.join(base, tag))
    os.makedirs(root, exist_ok=True)
    env = dict(os.environ)
    env["APPDATA"] = root
    env["XDG_DATA_HOME"] = os.path.join(root, "data")
    env["XDG_CONFIG_HOME"] = os.path.join(root, "config")
    env["XDG_CACHE_HOME"] = os.path.join(root, "cache")
    return env, root


def user_dir_under(root):
    """照 Godot 的规矩算出子进程的 user 目录 —— 只是打印给人看。"""
    t = io.open(os.path.join(PROJ, "project.godot"), encoding="utf-8").read()
    sec = t.split("[application]", 1)[1].split("\n[", 1)[0] if "[application]" in t else ""

    def get(key, default=""):
        m = re.search(r"^config/%s=(.*)$" % re.escape(key), sec, re.M)
        return m.group(1).strip().strip('"') if m else default

    name = get("name", "[unnamed project]")
    if get("use_custom_user_dir", "false") == "true":
        return os.path.join(root, get("custom_user_dir_name") or name)
    if sys.platform.startswith("linux"):
        return os.path.join(root, "data", "godot", "app_userdata", name)
    return os.path.join(root, "Godot", "app_userdata", name)


def leftover():
    """project.godot 里还有旧版脚本没删干净的临时段吗"""
    t = io.open(os.path.join(PROJ, "project.godot"), encoding="utf-8").read()
    return any(m in t for m in OLD_MARKS)


def main():
    if len(sys.argv) < 2:
        print(__doc__)
        return 2
    scene = sys.argv[1]
    rest = sys.argv[2:]
    probe_args = []
    if "--" in rest:
        k = rest.index("--")
        probe_args = rest[k + 1:]
        rest = rest[:k]
    godot_args = rest or DEFAULT_ARGS
    if not os.path.isfile(GODOT):
        print("[iso] Godot executable not found. Set GODOT_BIN to Godot 4.7.1.")
        return 2
    if leftover():
        print("[iso] project.godot 里还留着旧版脚本临时加的两行（上次跑到一半被掐了），先删掉再跑")
        return 2
    env, root = isolated_env(TAG)
    cmd = [GODOT, "--path", PROJ] + godot_args + [scene]
    if probe_args:
        cmd += ["--"] + probe_args
    r = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8",
                       errors="replace", timeout=900, env=env)
    for line in (r.stdout or "").splitlines():
        if line.strip():
            print(line)
    for line in (r.stderr or "").splitlines():
        # 探针自己的 FAIL / 拒绝跑 那几行是 printerr 打的（走 stderr）—— 以 [ 开头，一并放出来
        if ("ERROR" in line or "SCRIPT" in line or "WARNING" in line or "at:" in line
                or line.startswith("[")):
            print("[stderr]", line)
    print("[iso] 退出码 %d   user 目录 %s" % (r.returncode, user_dir_under(root)))
    return r.returncode


if __name__ == "__main__":
    sys.exit(main())
