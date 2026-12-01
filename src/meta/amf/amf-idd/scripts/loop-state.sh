#!/usr/bin/env bash
# IDD loop-state 状态机（T5）· D2 预算硬约束 · D4 停车-重入 · D6 硬边界③快照
#
# 状态文件（yaml，顶层标量，T3/T7 用 yaml_scalar 式解析）：
#   .idd/runs/<card_id>/loop-state.yaml
#   字段：card_id/intent/run_dir/status/phase/round/retry/ask/started_at/
#         budget_max_retry/budget_max_minutes/budget_max_ask/git_snapshot/snapshot_dir/stop_trigger
#
# 快照双轨（职责分离）：
#   git_snapshot  = 起点时刻 HEAD sha（供 T3 verify-objective.sh 作 diff 基线）
#   snapshot_dir  = 文件级备份目录（供本脚本 rollback 回退工作区；不产生 git 对象污染）
#
# 预算（D2 默认 3 / 60min / 3，意图卡 budget 可逐单覆盖；重入时计数恢复、预算重读）：
#   任一超限 → check 输出停车指令 + exit 3（T7 消费转黄灯停车）
#
# exit：0=正常 · 3=预算触顶停车指令 · 2=用法/输入错误
# bash 3.2 兼容：无 mapfile；空数组长度守卫；多字节字符前变量用 ${var} 界定
set -uo pipefail

LS_NAME="loop-state"

SKILL_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." 2>/dev/null && pwd) || exit 2

usage() {
  cat <<'EOF'
Usage: loop-state.sh <command> [options]

Commands:
  init     --intent <intent.md> [--run-dir <dir>]    创建状态文件+起点快照；意图卡含 resume.loop_state 时为重入恢复（计数恢复、预算重读）
  advance  --run-dir <dir> [--phase <p>]             轮次+1（phase 可选更新：start|decompose|execute|verify|review|decide）
  retry    --run-dir <dir>                           自修重试计数+1
  ask      --run-dir <dir>                           反问计数+1
  check    --run-dir <dir>                           预算检查（retry/ask 计数 + 实时时长）；超限输出停车指令 exit 3
  stop     --run-dir <dir> --type yellow|dashed --trigger <t>   停车登记（status=stopped-*）
  finish   --run-dir <dir>                           绿灯出口登记（status=finished-green）
  rollback --run-dir <dir>                           回退工作区至起点快照（只动白名单/manifest 范围，审计簿记保留）
  show     --run-dir <dir>                           人可读状态输出

约定：在目标 git 仓库根目录调用；所有路径相对当前目录解析。
EOF
  exit 2
}

fail_input() { echo "[$LS_NAME] INPUT-ERROR: ${1}" >&2; exit 2; }
log() { echo "[$LS_NAME] ${1}"; }

# ---------- 执行根解析（023 R1/R2/R3）----------
# IDD_PROJECT_ROOT 显式覆盖 > git 顶层兜底 > pwd 殿后；显式值剥首尾空白后为空串视为未提供。
# 显式覆盖生效时 cd 执行根（起点快照/rollback 的 git 操作与相对路径参数随之锚定）；
# 未显式覆盖时不 cd——维持「在目标 git 仓库根目录调用」既有约定；非有效目录 → exit 2 不回退 git 顶层。
_root_env="$(printf '%s' "${IDD_PROJECT_ROOT:-}" | awk '{gsub(/^[ \t]+|[ \t]+$/, ""); print}')"
if [[ -n "$_root_env" ]]; then
  if ! PROJECT_ROOT="$(cd "$_root_env" 2>/dev/null && pwd)"; then
    fail_input "执行根不是有效目录: $_root_env"
  fi
  cd "$PROJECT_ROOT" || exit 2
else
  PROJECT_ROOT=$(git -C "$SKILL_DIR" rev-parse --show-toplevel 2>/dev/null || pwd) || exit 2
fi
INTENTS="$PROJECT_ROOT/.idd/intents"
RUNS="$PROJECT_ROOT/.idd/runs"

STATE=""
RUN_DIR=""
INTENT=""

# ---------- yaml 工具（顶层标量；与 T3 verify-objective 解析约定一致）----------
yscalar() { # file key
  awk -v k="$2" 'index($0, k":")==1 {sub("^"k":[[:space:]]*",""); gsub(/^"|"$/,""); print; exit}' "$1"
}
# 意图卡嵌套块提取：block_scalar <file> <block-key> <sub-key>（budget.max_retry / resume.loop_state）
block_scalar() {
  awk -v bk="$2" -v sk="$3" '
    index($0, bk":")==1 {inb=1; next}
    inb && /^[[:space:]]+/ && index($0, sk":")>1 {line=$0; sub(/^[[:space:]]+/,"",line); sub("^"sk":[[:space:]]*","",line); gsub(/^"|"$/,"",line); print line; exit}
    inb && /^[^[:space:]]/ {exit}' "$1"
}

need_state() { # 确保 --run-dir 已给且状态文件存在
  [[ -n "$RUN_DIR" ]] || fail_input "缺 --run-dir"
  STATE="$RUN_DIR/loop-state.yaml"
  [[ -f "$STATE" ]] || fail_input "状态文件不存在: ${STATE}（先 init）"
}

# ---------- 状态写入（固定字段顺序，幂等重写）----------
write_state() { # 逐字段已装入全局变量
  mkdir -p "$RUN_DIR"
  cat > "$STATE.tmp" <<EOF
card_id: $S_CARD_ID
intent: $S_INTENT
run_dir: $RUN_DIR
status: $S_STATUS
phase: $S_PHASE
round: $S_ROUND
retry: $S_RETRY
ask: $S_ASK
started_at: $S_STARTED_AT
budget_max_retry: $S_B_RETRY
budget_max_minutes: $S_B_MINUTES
budget_max_ask: $S_B_ASK
git_snapshot: $S_GIT_SNAPSHOT
snapshot_dir: $S_SNAP_DIR
stop_trigger: $S_TRIGGER
EOF
  mv "$STATE.tmp" "$STATE"
}

load_state() { # 从 STATE 读入全局变量
  S_CARD_ID="$(yscalar "$STATE" card_id)"
  S_INTENT="$(yscalar "$STATE" intent)"
  S_RUN_DIR="$(yscalar "$STATE" run_dir)"
  S_STATUS="$(yscalar "$STATE" status)"
  S_PHASE="$(yscalar "$STATE" phase)"
  S_ROUND="$(yscalar "$STATE" round)"
  S_RETRY="$(yscalar "$STATE" retry)"
  S_ASK="$(yscalar "$STATE" ask)"
  S_STARTED_AT="$(yscalar "$STATE" started_at)"
  S_B_RETRY="$(yscalar "$STATE" budget_max_retry)"
  S_B_MINUTES="$(yscalar "$STATE" budget_max_minutes)"
  S_B_ASK="$(yscalar "$STATE" budget_max_ask)"
  S_GIT_SNAPSHOT="$(yscalar "$STATE" git_snapshot)"
  S_SNAP_DIR="$(yscalar "$STATE" snapshot_dir)"
  S_TRIGGER="$(yscalar "$STATE" stop_trigger)"
}

# ---------- 快照（文件级，双轨之一）----------
snapshot_create() { # 备份当前全部"变更候选"（tracked 修改 ∪ untracked）逐文件
  mkdir -p "$S_SNAP_DIR/files"
  local files=() f
  while IFS= read -r f; do [[ -n "$f" ]] && files+=("$f"); done < <(git diff --name-only HEAD -- 2>/dev/null; git ls-files --others --exclude-standard 2>/dev/null)
  : > "$S_SNAP_DIR/manifest.txt"
  for f in ${files[@]+"${files[@]}"}; do
    [[ -f "$f" ]] || continue
    echo "$f" >> "$S_SNAP_DIR/manifest.txt"
    mkdir -p "$S_SNAP_DIR/files/$(dirname "$f")"
    cp -p "$f" "$S_SNAP_DIR/files/$f"
  done
  echo "snapshot: ${#files[@]} files"
}

snapshot_rollback() {
  need_state
  load_state
  local manifest="$S_SNAP_DIR/manifest.txt"
  [[ -f "$manifest" ]] || fail_input "快照 manifest 不存在: $manifest"
  # 白名单从意图卡读（回退删除范围收紧到白名单）
  local wl=() e
  if [[ -n "$S_INTENT" && -f "$S_INTENT" ]]; then
    while IFS= read -r e; do [[ -n "$e" ]] && wl+=("$e"); done < <(
      fm="$(awk 'NR==1{if($0!="---")exit; infm=1; next} infm{if($0=="---")exit; print}' "$S_INTENT")"
      printf '%s\n' "$fm" | awk '
        index($0, "write_whitelist:")==1 {inlist=1; next}
        inlist && /^[[:space:]]*#/ {next}
        inlist && /^[[:space:]]+-[[:space:]]*/ {line=$0; sub(/^[[:space:]]+-[[:space:]]*/,"",line); gsub(/^"|"$/,"",line); print line; next}
        inlist {exit}')
  fi
  wl_match() { # path
    local p="$1"
    for e in ${wl[@]+"${wl[@]}"}; do
      [[ "$e" == */ && "$p" == "$e"* ]] && return 0
      [[ "$p" == "$e" ]] && return 0
    done
    return 1
  }
  local cur=() f restored=0 removed=0 skipped=0
  while IFS= read -r f; do [[ -n "$f" ]] && cur+=("$f"); done < <(git diff --name-only HEAD -- 2>/dev/null; git ls-files --others --exclude-standard 2>/dev/null)
  for f in ${cur[@]+"${cur[@]}"}; do
    # 簿记目录不动（审计资产保留，D8 原则④）
    [[ "$f" == "$RUN_DIR"/* ]] && continue
    if grep -qxF -- "$f" "$manifest"; then
      # 起点存在 → 恢复起点内容
      if [[ -f "$S_SNAP_DIR/files/$f" ]]; then
        mkdir -p "$(dirname "$f")"; cp -p "$S_SNAP_DIR/files/$f" "$f"; restored=$((restored + 1))
      else
        # 起点被 git 跟踪且无备份（未变更过）→ 恢复 HEAD 版本
        git checkout -- "$f" 2>/dev/null && restored=$((restored + 1)) || skipped=$((skipped + 1))
      fi
    elif git ls-files --error-unmatch -- "$f" >/dev/null 2>&1; then
      # tracked 但不在起点快照（循环中修改的干净文件）→ 恢复 HEAD 版本
      git checkout -- "$f" 2>/dev/null && restored=$((restored + 1)) || skipped=$((skipped + 1))
    elif wl_match "$f"; then
      # untracked 且循环中新建（白名单内）→ 删除
      rm -f "$f"; removed=$((removed + 1))
    else
      # 白名单外 untracked → 不动（安全兜底，人工处置）
      skipped=$((skipped + 1))
    fi
  done
  # 清理 rollback 后产生的空目录（仅白名单内）
  log "rollback 完成：restored=$restored removed=$removed skipped=$skipped"
}

# ---------- init（新建 / 重入恢复）----------
cmd_init() {
  [[ -n "$INTENT" && -f "$INTENT" ]] || fail_input "--intent 指向的意图卡不存在: ${INTENT:-<empty>}"
  local card_id; card_id="$(yscalar "$INTENT" card_id)"
  [[ -n "$card_id" ]] || card_id="$(basename "$INTENT" .md)"
  RUN_DIR="${RUN_DIR:-$RUNS/$card_id}"
  STATE="$RUN_DIR/loop-state.yaml"

  # 预算：意图卡 budget 块覆盖，缺省 D2 默认 3/60/3
  local b_retry b_minutes b_ask
  b_retry="$(block_scalar "$INTENT" budget max_retry)";  [[ -n "$b_retry" ]] || b_retry=3
  b_minutes="$(block_scalar "$INTENT" budget max_minutes)"; [[ -n "$b_minutes" ]] || b_minutes=60
  b_ask="$(block_scalar "$INTENT" budget max_ask)";        [[ -n "$b_ask" ]] || b_ask=3

  # 重入判定：意图卡 frontmatter resume.loop_state 指向已存在的状态文件
  local resume_state=""; resume_state="$(block_scalar "$INTENT" resume loop_state)"
  if [[ -n "$resume_state" && -f "$resume_state" ]]; then
    # ---- 重入恢复：计数/轮次/相位/起点/起始时间恢复（不清零）；预算按当前意图卡重读 ----
    local old="$resume_state"
    S_CARD_ID="$(yscalar "$old" card_id)"; [[ -n "$S_CARD_ID" ]] || S_CARD_ID="$card_id"
    S_INTENT="$INTENT"
    S_PHASE="$(yscalar "$old" phase)";        [[ -n "$S_PHASE" ]] || S_PHASE="start"
    S_ROUND="$(yscalar "$old" round)";        [[ -n "$S_ROUND" ]] || S_ROUND=0
    S_RETRY="$(yscalar "$old" retry)";        [[ -n "$S_RETRY" ]] || S_RETRY=0
    S_ASK="$(yscalar "$old" ask)";            [[ -n "$S_ASK" ]] || S_ASK=0
    S_STARTED_AT="$(yscalar "$old" started_at)"; [[ -n "$S_STARTED_AT" ]] || S_STARTED_AT="$(date +%s)"
    S_GIT_SNAPSHOT="$(yscalar "$old" git_snapshot)"; [[ -n "$S_GIT_SNAPSHOT" ]] || S_GIT_SNAPSHOT="$(git rev-parse HEAD 2>/dev/null || echo HEAD)"
    S_SNAP_DIR="$(yscalar "$old" snapshot_dir)";     [[ -n "$S_SNAP_DIR" ]] || S_SNAP_DIR="$RUN_DIR/snap"
    S_TRIGGER=""
    S_STATUS="running"   # 停车状态解除，计数原值恢复
    # 重入沿用旧 run_dir（状态与簿记原地续写）；若调用方显式给了不同 --run-dir 则以显式为准
    local old_run; old_run="$(yscalar "$old" run_dir)"
    [[ -n "$RUN_DIR" && "$RUN_DIR" != "$RUNS/$card_id" ]] || RUN_DIR="$old_run"
    STATE="$RUN_DIR/loop-state.yaml"
    S_RUN_DIR="$RUN_DIR"
    S_B_RETRY="$b_retry"; S_B_MINUTES="$b_minutes"; S_B_ASK="$b_ask"
    write_state
    log "resume: ${S_CARD_ID} 恢复（round=$S_ROUND retry=$S_RETRY ask=$S_ASK elapsed 不清零）预算重读=${b_retry}/${b_minutes}min/${b_ask}"
  else
    # ---- 新建：计数清零 + 起点快照 ----
    S_CARD_ID="$card_id"; S_INTENT="$INTENT"; S_RUN_DIR="$RUN_DIR"
    S_STATUS="running"; S_PHASE="start"; S_ROUND=0; S_RETRY=0; S_ASK=0
    S_STARTED_AT="$(date +%s)"
    S_GIT_SNAPSHOT="$(git rev-parse HEAD 2>/dev/null || echo HEAD)"
    S_SNAP_DIR="$RUN_DIR/snap"; S_TRIGGER=""
    S_B_RETRY="$b_retry"; S_B_MINUTES="$b_minutes"; S_B_ASK="$b_ask"
    write_state
    log "init: ${S_CARD_ID} 新建（起点 HEAD=${S_GIT_SNAPSHOT:0:8}）"
    log "$(snapshot_create)"
  fi
  log "state: $STATE"
}

# ---------- advance / retry / ask ----------
cmd_advance() {
  need_state; load_state
  S_ROUND=$((S_ROUND + 1))
  [[ -n "${1:-}" ]] && S_PHASE="$1"
  write_state; log "round=$S_ROUND phase=$S_PHASE"
}
cmd_retry() {
  need_state; load_state
  S_RETRY=$((S_RETRY + 1))
  write_state; log "retry=$S_RETRY/$S_B_RETRY"
}
cmd_ask() {
  need_state; load_state
  S_ASK=$((S_ASK + 1))
  write_state; log "ask=$S_ASK/$S_B_ASK"
}

# ---------- check（预算检查 → 停车指令）----------
cmd_check() {
  need_state; load_state
  local now elapsed trigger=""
  now="$(date +%s)"; elapsed=$(( (now - S_STARTED_AT) / 60 ))
  if (( S_RETRY >= S_B_RETRY )); then
    trigger="retry ${S_RETRY}/${S_B_RETRY} 触顶"
  elif (( S_ASK >= S_B_ASK )); then
    trigger="ask ${S_ASK}/${S_B_ASK} 触顶（无法再反问）"
  elif (( elapsed >= S_B_MINUTES )); then
    trigger="time ${elapsed}/${S_B_MINUTES}min 超限"
  fi
  if [[ -n "$trigger" ]]; then
    # 停车指令（T7 消费：转黄灯停车，渲染 stop-report）
    echo "STOP-INSTRUCTION"
    echo "stop_type: yellow"
    echo "trigger: $trigger"
    echo "rounds: $S_ROUND"
    echo "retry: ${S_RETRY}/${S_B_RETRY}"
    echo "ask: ${S_ASK}/${S_B_ASK}"
    echo "elapsed_minutes: ${elapsed}/${S_B_MINUTES}"
    exit 3
  fi
  log "CONTINUE（round=$S_ROUND retry=${S_RETRY}/${S_B_RETRY} ask=${S_ASK}/${S_B_ASK} elapsed=${elapsed}min/${S_B_MINUTES}min）"
  exit 0
}

# ---------- stop / finish ----------
cmd_stop() {
  need_state; load_state
  local stype="${1:-}" trigger="${2:-}"
  case "$stype" in
    yellow) S_STATUS="stopped-yellow" ;;
    dashed) S_STATUS="stopped-dashed" ;;
    *) fail_input "--type 须为 yellow|dashed" ;;
  esac
  S_TRIGGER="$trigger"
  write_state; log "stopped: $S_STATUS trigger=$trigger"
}
cmd_finish() {
  need_state; load_state
  S_STATUS="finished-green"; S_TRIGGER=""
  write_state; log "finished-green"
}

# ---------- show ----------
cmd_show() {
  need_state; load_state
  local now elapsed
  now="$(date +%s)"; elapsed=$(( (now - S_STARTED_AT) / 60 ))
  cat <<EOF
card_id: $S_CARD_ID
status:  $S_STATUS
phase:   $S_PHASE
round:   $S_ROUND
retry:   ${S_RETRY}/${S_B_RETRY}
ask:     ${S_ASK}/${S_B_ASK}
elapsed: ${elapsed}min/${S_B_MINUTES}min
intent:  $S_INTENT
run_dir: $S_RUN_DIR
git_snapshot: $S_GIT_SNAPSHOT
snapshot_dir: $S_SNAP_DIR
stop_trigger: ${S_TRIGGER:-<none>}
EOF
}

# ---------- 参数解析 ----------
CMD="${1:-}"; shift || true
case "$CMD" in
  init)
    while [[ $# -gt 0 ]]; do
      case "$1" in
        --intent) INTENT="${2:-}"; shift 2 ;;
        --run-dir) RUN_DIR="${2:-}"; shift 2 ;;
        *) fail_input "init: 未知参数 $1" ;;
      esac
    done
    cmd_init ;;
  advance)
    local_phase=""
    while [[ $# -gt 0 ]]; do
      case "$1" in
        --run-dir) RUN_DIR="${2:-}"; shift 2 ;;
        --phase) local_phase="${2:-}"; shift 2 ;;
        *) fail_input "advance: 未知参数 $1" ;;
      esac
    done
    cmd_advance "$local_phase" ;;
  retry)
    while [[ $# -gt 0 ]]; do case "$1" in --run-dir) RUN_DIR="${2:-}"; shift 2 ;; *) fail_input "retry: 未知参数 $1" ;; esac; done
    cmd_retry ;;
  ask)
    while [[ $# -gt 0 ]]; do case "$1" in --run-dir) RUN_DIR="${2:-}"; shift 2 ;; *) fail_input "ask: 未知参数 $1" ;; esac; done
    cmd_ask ;;
  check)
    while [[ $# -gt 0 ]]; do case "$1" in --run-dir) RUN_DIR="${2:-}"; shift 2 ;; *) fail_input "check: 未知参数 $1" ;; esac; done
    cmd_check ;;
  stop)
    st=""; tg=""
    while [[ $# -gt 0 ]]; do
      case "$1" in
        --run-dir) RUN_DIR="${2:-}"; shift 2 ;;
        --type) st="${2:-}"; shift 2 ;;
        --trigger) tg="${2:-}"; shift 2 ;;
        *) fail_input "stop: 未知参数 $1" ;;
      esac
    done
    cmd_stop "$st" "$tg" ;;
  finish)
    while [[ $# -gt 0 ]]; do case "$1" in --run-dir) RUN_DIR="${2:-}"; shift 2 ;; *) fail_input "finish: 未知参数 $1" ;; esac; done
    cmd_finish ;;
  rollback)
    while [[ $# -gt 0 ]]; do case "$1" in --run-dir) RUN_DIR="${2:-}"; shift 2 ;; *) fail_input "rollback: 未知参数 $1" ;; esac; done
    snapshot_rollback ;;
  show)
    while [[ $# -gt 0 ]]; do case "$1" in --run-dir) RUN_DIR="${2:-}"; shift 2 ;; *) fail_input "show: 未知参数 $1" ;; esac; done
    cmd_show ;;
  -h | --help | "") usage ;;
  *) usage ;;
esac
