#!/usr/bin/env bash
# scripts/volume-check.sh · T18 体量检测可执行化（D7）
# 用法: volume-check.sh <card>
# 四信号: ①AC>7 ②白名单跨域 ③声明时长>预算 ④depends_on 非空
# 退出码: 0 = 前三类无命中（可带 SERIAL-HINT）/ 3 = 前三类至少 1 类命中 / 2 = 入参错误
# 卡内约定见 .idd/intents/015-volume-check.md §2（本脚本不得偏离该契约）
set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SKILL_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
PROJECT_ROOT="$(git -C "$SKILL_DIR" rev-parse --show-toplevel 2>/dev/null || pwd)"
# IDD 域判定前缀：包目录相对项目根路径（包不在项目内时为绝对路径）
PKG_REL="${SKILL_DIR#"$PROJECT_ROOT"/}"

usage() {
  printf '用法: volume-check.sh <意图卡路径>\n' >&2
  exit 2
}

[ "$#" -eq 1 ] || usage
CARD="$1"
[ -f "$CARD" ] || {
  printf '错误: 文件不存在: %s\n' "$CARD" >&2
  exit 2
}

FM_CLOSE=$(awk 'NR == 1 && $0 != "---" { exit 0 } NR > 1 && $0 == "---" { print NR; exit }' "$CARD")
if [ -z "$FM_CLOSE" ]; then
  printf '错误: 缺 frontmatter（首行须为 --- 且有闭合 ---）: %s\n' "$CARD" >&2
  exit 2
fi

# ---- 信号① AC 条数（正文，物理行号 > 闭合 ---）----
AC_TOTAL=$(awk -v s="$FM_CLOSE" '
  NR > s && /^[[:space:]]*\|[[:space:]]*AC-[0-9]+[[:space:]]*\|/ { n++ }
  END { print n + 0 }' "$CARD")

# ---- 信号② 白名单跨域（条目归类：本包目录与 tests/idd/ 属 IDD 域，其余属外域）----
WL=$(awk -v s="$FM_CLOSE" '
  NR >= 2 && NR < s {
    if ($0 ~ /^write_whitelist:/) { inwl = 1; next }
    if (inwl && $0 ~ /^[^[:space:]]/) { inwl = 0 }
    if (inwl && $0 ~ /^[[:space:]]*-[[:space:]]*/) {
      v = $0
      sub(/^[[:space:]]*-[[:space:]]*/, "", v)
      sub(/[[:space:]]+$/, "", v)
      gsub(/"/, "", v)
      sub(/^\.\//, "", v)
      if (v != "") print v
    }
  }' "$CARD")

IDD_ENTRY=""
EXT_ENTRY=""
while IFS= read -r e; do
  [ -n "$e" ] || continue
  case "$e" in
    "$PKG_REL"/*|tests/idd/*) [ -n "$IDD_ENTRY" ] || IDD_ENTRY="$e" ;;
    *) [ -n "$EXT_ENTRY" ] || EXT_ENTRY="$e" ;;
  esac
done <<EOF
${WL}
EOF

# ---- 信号③ 声明时长（budget 块内注释行 declared_minutes vs max_minutes）----
BUDGET=$(awk -v s="$FM_CLOSE" '
  NR >= 2 && NR < s {
    if ($0 ~ /^budget:/) { inb = 1; next }
    if (inb && $0 ~ /^[^[:space:]]/) { inb = 0 }
    if (!inb) next
    if ($0 ~ /declared_minutes[[:space:]]*:/) {
      v = $0
      sub(/^.*declared_minutes[[:space:]]*:[[:space:]]*/, "", v)
      sub(/[[:space:]]+$/, "", v)
      print "DECLARED=" v
      next
    }
    if ($0 ~ /^[[:space:]]*max_minutes[[:space:]]*:/) {
      v = $0
      sub(/^[[:space:]]*max_minutes[[:space:]]*:[[:space:]]*/, "", v)
      sub(/[[:space:]]+#.*$/, "", v)
      sub(/[[:space:]]+$/, "", v)
      print "MAX=" v
    }
  }' "$CARD")

DECLARED=$(printf '%s\n' "$BUDGET" | awk -F= '$1 == "DECLARED" { print $2; exit }')
MAX_MIN=$(printf '%s\n' "$BUDGET" | awk -F= '$1 == "MAX" { print $2; exit }')

# ---- 信号④ depends_on（行内列表或块列表，卡 id 以逗号连接）----
DEP=$(awk -v s="$FM_CLOSE" '
  NR >= 2 && NR < s {
    if ($0 ~ /^depends_on:/) {
      v = $0
      sub(/^depends_on:[[:space:]]*/, "", v)
      sub(/[[:space:]]+#.*$/, "", v)
      sub(/[[:space:]]+$/, "", v)
      if (v ~ /^\[.*\]$/) {
        gsub(/^\[|\]$/, "", v)
        n = split(v, a, ",")
        out = ""
        for (i = 1; i <= n; i++) {
          x = a[i]
          gsub(/^[[:space:]"]+|[[:space:]"]+$/, "", x)
          if (x != "") out = out (out == "" ? "" : ",") x
        }
        if (out != "") print out
      } else if (v == "") {
        blk = 1
      }
      next
    }
    if (blk == 1) {
      if ($0 ~ /^[[:space:]]*-[[:space:]]*/) {
        x = $0
        sub(/^[[:space:]]*-[[:space:]]*/, "", x)
        gsub(/"/, "", x)
        sub(/[[:space:]]+$/, "", x)
        if (x != "") out = out (out == "" ? "" : ",") x
        next
      }
      if ($0 ~ /[^[:space:]]/) { if (out != "") print out; exit }
    }
  }
  END { if (blk == 1 && out != "") print out }' "$CARD")

# ---- 汇总输出（①②③ 各 1 行，④ 不参与退出码）----
SPLIT=0
if [ "$AC_TOTAL" -gt 7 ]; then
  printf 'SPLIT-SUGGEST: ac-count total=%s limit=7\n' "$AC_TOTAL"
  SPLIT=1
fi
if [ -n "$IDD_ENTRY" ] && [ -n "$EXT_ENTRY" ]; then
  printf 'SPLIT-SUGGEST: cross-domain idd=%s external=%s\n' "$IDD_ENTRY" "$EXT_ENTRY"
  SPLIT=1
fi
if [ -n "$DECLARED" ] && [ -n "$MAX_MIN" ]; then
  case "$DECLARED" in
    *[!0-9]*) : ;;
    *)
      case "$MAX_MIN" in
        *[!0-9]*) : ;;
        *) [ "$DECLARED" -gt "$MAX_MIN" ] && { printf 'SPLIT-SUGGEST: duration declared=%s budget=%s\n' "$DECLARED" "$MAX_MIN"; SPLIT=1; } ;;
      esac
      ;;
  esac
fi
if [ -n "$DEP" ]; then
  printf 'SERIAL-HINT: depends_on=%s\n' "$DEP"
fi

[ "$SPLIT" -eq 1 ] && exit 3
exit 0