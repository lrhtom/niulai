"""
check_i18n_glyphs.py —— 界面文案的字形体检

    python art/script/check_i18n_glyphs.py

## 它查什么

1. **英文那一列有没有 term5x7 画不出来的字符。**

   `2d/ui/font/term5x7.fnt` 现在是 **85 个字形**（2026-09-08 补标点，
   2026-09-09 补 `*` 和 `_`）：

       空格 ! " % & ' ( ) * + , - . / 0-9 : ; < = > ? A-Z _ a-z [ ]

   **还是没有的**：`#` `$` `@` `^` `{` `|` `}` `~` 反斜杠 和一切排版引号
   （中文的 “ ” 、破折号 —— 、省略号 …）。写进去的话英文 locale 下屏幕上
   就是一个豆腐块 —— 而且不报错、不崩，只有盯着那一行看才发现。

   缺字形时**优先补字模**（`art/svg/gen_map.py` 的 `_F` + 重跑
   `python art/svg/gen_font.py`），别去改文案绕开它：绕一次只解决一行，
   下一句英文还得再绕一次。

2. **中英两列的 printf 占位符个数对不对得上。**
   中文那列漏一个 `%d`，`tr(key) % n` 在中文下就会抛
   "not all arguments converted"。

3. **列数。** `i18n/ui.csv` 是 `keys,en,zh_CN` 三列。
   值里要带半角逗号必须整个字段加双引号（csv 标准写法，工程里已经有几行
   是这么写的）；不加引号那一行就被切成四列，多出来的部分静默丢掉。

## 三个不算错的情况，脚本自己会跳过

* **占位符里的百分号**（`%d` / `%s`）—— 上屏之前已经被格式化吃掉了。
  但 `%%` 会留下一个**真的百分号**，那个照报。
* **英文列写的就是中文**（语言开关上那颗永远写「中文」的键）——
  那种行代码里钉死了 cjk 字体，不吃 term5x7。
* **`<` `>` 之类只出现在中文列**的符号 —— 只查英文列。

## 什么时候跑

**往 `i18n/ui.csv` 加行之后、进游戏之前。** 一秒钟的事，
比在截图里一个个找豆腐块便宜得多。

退出码：有问题 = 1（方便挂进一键脚本）。
"""

import csv
import io
import os
import re
import sys

PROJ = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
CSV_PATH = os.path.join(PROJ, "i18n", "ui.csv")
FNT = os.path.join(PROJ, "2d", "ui", "font", "term5x7.fnt")

## printf 占位符。摘掉之后再查字形。
PH = re.compile(r"%[-+ 0-9.#]*[a-zA-Z]")
## 数个数用的（`%%` 也算一个，它在两列里也得成对出现）。
COUNT_PH = re.compile(r"%[-+ 0-9.#]*[a-zA-Z]|%%")
## `%%` 摘走之后先占个位，免得跟别的字符混在一起。
MARK = "\x01"


def _is_cjk(t):
    return any("一" <= c <= "鿿" for c in t)


def glyphs():
    """term5x7 里真有的那些码位。"""
    s = io.open(FNT, encoding="utf-8", errors="replace").read()
    return set(int(m) for m in re.findall(r"^char id=(\d+)", s, re.M))


def main():
    ok = set(chr(i) for i in glyphs())
    print("term5x7 有 %d 个字形" % len(ok))

    bad = 0
    with io.open(CSV_PATH, encoding="utf-8", newline="") as f:
        for ln, cols in enumerate(csv.reader(f), 1):
            if ln == 1 or not cols or not cols[0].strip():
                continue                      # 表头 / 空行
            if len(cols) != 3:
                print("L%-4d %-18s 列数是 %d 不是 3" % (ln, cols[0], len(cols)))
                bad += 1
                continue
            key, en, zh = cols
            if _is_cjk(en):
                continue                      # 见文件头第 2 条
            probe = PH.sub("", en.replace("%%", MARK))
            miss = sorted(set(c for c in probe if c not in ok and c != MARK))
            # `%%` 会留下一个**真的**百分号 —— 只有字模里没有 '%' 时才算错。
            # 2026-09-08 补了标点字模之后 '%' 有了，这一条不能再无条件报。
            if MARK in probe and "%" not in ok:
                miss.append("%")
            if miss:
                print("L%-4d %-18s term5x7 画不出: %s"
                      % (ln, key, " ".join(repr(c) for c in miss)))
                print("        %s" % en)
                bad += 1
            if len(COUNT_PH.findall(en)) != len(COUNT_PH.findall(zh)):
                print("L%-4d %-18s 占位符个数对不上: en=%s zh=%s"
                      % (ln, key, COUNT_PH.findall(en), COUNT_PH.findall(zh)))
                bad += 1

    if bad:
        print("")
        print("%d 处要改。" % bad)
        return 1
    print("全部通过。")
    return 0


if __name__ == "__main__":
    sys.exit(main())
