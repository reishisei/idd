#!/usr/bin/env bash
# scripts/mode-guard.sh · T17 防串道入口拦截（D8 防串道③）
# 用法: mode-guard.sh <card>
# 退出码: 0 = 通过（五条件全不成立，零输出）/ 1 = 拒绝（定位写 stderr）/ 2 = 入参错误
# 卡内约定见 .idd/intents/016-mode-guard.md §2 R1–R8（本脚本不得偏离该契约）
set -u

usage() {
  printf '用法: mode-guard.sh <意图卡路径>\n' >&2
  exit 2
}

[ "$#" -eq 1 ] || usage
CARD="$1"
[ -f "$CARD" ] || {
  printf '错误: 文件不存在: %s\n' "$CARD" >&2
  exit 2
}

SEP=$(printf '\037')

# ---- 抽 frontmatter（带物理行号；首行非 --- 视为无 frontmatter）----
FM=$(awk -v sep="$SEP" '
  NR == 1 {
    if ($0 != "---") exit 0
    next
  }
  $0 == "---" { exit 0 }
  { printf "%d%s%s\n", NR, sep, $0 }
' "$CARD")

# ---- 条件① mode 缺失 / 取值为空 ----
MODE=""
if [ -n "$FM" ]; then
  MODE=$(printf '%s\n' "$FM" | awk -F"$SEP" '
    $2 ~ /^mode[ \t]*:/ {
      v = $2
      sub(/^mode[ \t]*:[ \t]*/, "", v)
      sub(/[ \t]+$/, "", v)
      print v
      exit
    }')
fi

if [ -z "$MODE" ]; then
  printf 'mode-guard: %s: mode 缺失（frontmatter 无 mode 键或取值为空）\n' "$CARD" >&2
  exit 1
fi

# ---- 条件② 枚举非法 ----
case "$MODE" in
  idd|sdd) : ;;
  *)
    printf 'mode-guard: %s: mode 取值非法: %s（允许 idd | sdd）\n' "$CARD" "$MODE" >&2
    exit 1
    ;;
esac

# ---- 条件③ mode: sdd 拒于 IDD 入口 ----
if [ "$MODE" = "sdd" ]; then
  printf 'mode-guard: %s: mode=sdd，拒于 IDD 入口（分流由人拍板，IDD 不承接）\n' "$CARD" >&2
  exit 1
fi

# ---- 条件④ SDD 产物路径形态（五类；同行多处只报 1 行，逐行按物理行号升序）----
HITS=$(awk -v p="$CARD" '
  {
    cls = ""
    if ($0 ~ /specs\/[a-z]/)                cls = "规格根目录路径"
    else if ($0 ~ /[.]specify\//)           cls = "协议目录路径"
    else if ($0 ~ /registry[.]yml/)         cls = "注册表文件名"
    else if ($0 ~ /feature-status/)         cls = "特性状态文件名"
    else if ($0 ~ /(spec|plan|tasks)[.]md/) cls = "规格三件套文件名"
    if (cls != "") printf "mode-guard: %s: line %d: %s\n", p, NR, cls
  }
' "$CARD")

if [ -n "$HITS" ]; then
  printf '%s\n' "$HITS" >&2
  exit 1
fi

# ---- 条件⑤ 卡必须在 .idd/intents/ 下 ----
DIRPATH=$(cd "$(dirname "$CARD")" 2>/dev/null && pwd -P) || DIRPATH=""
case "$DIRPATH" in
  */.idd/intents) : ;;
  *)
    printf 'mode-guard: %s: 卡不在 .idd/intents/ 目录下（实际目录: %s）\n' "$CARD" "${DIRPATH:-未知}" >&2
    exit 1
    ;;
esac

exit 0