#!/usr/bin/env bash
# 决策日志 Round 锚校验器（013-log-check · T11 自举）
# 用法：log-check.sh [--allow-legacy] <decision-log.md> <loop-state.yaml>
# 校验：①每 ## Round 块有锚 ②锚 round 序列非降且相邻差∈{0,1}、max≤state round ③outcome 枚举合法 ④四字段齐
# --allow-legacy：存量 run（001–012）未写锚，缺锚不报错，改用标题 round 做序列校验；新卡不得使用
# exit：0=全过（零输出） · 1=校验失败（错误收集后统一中文输出 stderr） · 2=用法错误
# bash 3.2 兼容：无 mapfile；多字节字符前变量用 ${var} 界定。
set -uo pipefail

usage_err() { echo "用法错误：$1" >&2; echo "用法：log-check.sh [--allow-legacy] <decision-log.md> <loop-state.yaml>" >&2; exit 2; }

LEGACY=0
if [[ "${1:-}" == "--allow-legacy" ]]; then LEGACY=1; shift; fi

LOG="${1:-}"
STATE="${2:-}"
[[ -n "${LOG}" ]] || usage_err "缺 <decision-log.md> 参数"
[[ -n "${STATE}" ]] || usage_err "缺 <loop-state.yaml> 参数"
[[ -f "${LOG}" ]] || usage_err "决策日志不存在: ${LOG}"
[[ -f "${STATE}" ]] || usage_err "loop-state 状态文件不存在: ${STATE}"

STATE_ROUND="$(awk 'index($0,"round:")==1 {sub(/^round:[[:space:]]*/,""); print; exit}' "${STATE}")"
[[ "${STATE_ROUND}" =~ ^[0-9]+$ ]] || usage_err "loop-state 缺 round 字段或非数值: ${STATE_ROUND:-<empty>}"

RC=0
awk -v state_round="${STATE_ROUND}" -v legacy="${LEGACY}" '
function seq(r) {
  if (r + 0 > state_round + 0)
    errs[++ne] = "Round " r "：锚 round 超出 loop-state round（state=" state_round "）"
  if (prev != -1) {
    d = r + 0 - prev
    if (d < 0)
      errs[++ne] = "Round " r "：锚 round 序列降序（前值 " prev "，须非降）"
    else if (d > 1)
      errs[++ne] = "Round " r "：锚 round 跳号（前值 " prev "，差 " d "，仅允许 0=续块 或 1=递进）"
  }
  prev = r + 0
}
function flush() {
  if (!in_block) return
  if (!anchor_seen) {
    if (legacy)
      seq(title_round)
    else
      errs[++ne] = "Round " title_round "：缺机读锚（标题行下一行应为 <!-- round:N outcome:O -->）"
  } else {
    if (anchor_outcome !~ /^(continue|retry|ask|stop-yellow|stop-dashed|green)$/)
      errs[++ne] = "Round " title_round "：outcome 非法枚举（" anchor_outcome "），合法值 continue|retry|ask|stop-yellow|stop-dashed|green"
    seq(anchor_round)
  }
  if (!f_time)   errs[++ne] = "Round " title_round "：缺字段 **时间**"
  if (!f_dec)    errs[++ne] = "Round " title_round "：缺字段 **决定**"
  if (!f_basis)  errs[++ne] = "Round " title_round "：缺字段 **依据**"
  if (!f_res)    errs[++ne] = "Round " title_round "：缺字段 **结果**"
  in_block = 0
}
/^## Round [0-9]+/ {
  flush()
  title_round = $0; sub(/^## Round /, "", title_round); sub(/[^0-9].*$/, "", title_round)
  in_block = 1; anchor_pending = 1; anchor_seen = 0; anchor_round = ""; anchor_outcome = ""
  f_time = 0; f_dec = 0; f_basis = 0; f_res = 0
  next
}
in_block && anchor_pending {
  anchor_pending = 0
  if ($0 ~ /^<!-- round:[0-9]+ outcome:[a-z-]+ -->[[:space:]]*$/) {
    anchor_seen = 1
    r = $0; sub(/^<!-- round:/, "", r); sub(/ .*/, "", r); anchor_round = r
    o = $0; sub(/^<!-- round:[0-9]+ outcome:/, "", o); sub(/ -->.*/, "", o); anchor_outcome = o
    next
  }
}
in_block && /\*\*时间\*\*/ { f_time = 1 }
in_block && /\*\*决定\*\*/ { f_dec = 1 }
in_block && /\*\*依据\*\*/ { f_basis = 1 }
in_block && /\*\*结果\*\*/ { f_res = 1 }
END {
  flush()
  if (ne == 0) exit 0
  for (i = 1; i <= ne; i++) print errs[i] > "/dev/stderr"
  exit 1
}' "${LOG}"
RC=$?
[[ $RC -eq 0 ]] || exit 1
exit 0
