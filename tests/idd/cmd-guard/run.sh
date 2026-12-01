#!/usr/bin/env bash
# 018-cmd-guard 客观测试（AC-1 ~ AC-7）
# 双向追溯：场景注释标 # maps: AC-n；eval-set.yaml tests[].ac 同向映射。
# 判定约定：check 拒绝 exit 1 / run 拒绝 exit 126 / 入参错误 exit 2；元字符一律拒绝。
# bash 3.2 兼容：无 mapfile；多字节字符紧邻变量用 ${var} 界定。
set -uo pipefail

GUARD="src/meta/amf/amf-idd/scripts/cmd-guard.sh"
VERIFIER="src/meta/amf/amf-idd/scripts/verify-objective.sh"
PROTOCOL="src/meta/amf/amf-idd/orchestrator/reference/protocol.md"
SKILL="src/meta/amf/amf-idd/orchestrator/SKILL.md"
FIX="tests/idd/cmd-guard/fixtures"
FAIL=0
TMP="$(mktemp -d)"
trap 'rm -rf "${TMP}"' EXIT

count_lines() { wc -l < "$1" | tr -d ' '; }
fail() { echo "FAIL $*" >&2; FAIL=1; }

# 抽取意图卡 frontmatter 的 test_commands 列表项（去掉缩进与引号）
extract_test_cmds() { # <intent-file>
  awk '
    /^test_commands:[[:space:]]*$/ {inlist=1; next}
    inlist {
      if ($0 ~ /^[[:space:]]+-[[:space:]]*/) {
        line=$0
        sub(/^[[:space:]]+-[[:space:]]*/,"",line)
        gsub(/^"|"$/,"",line)
        print line
        next
      }
      if ($0 ~ /^[^[:space:]]/) inlist=0
    }' "$1"
}

# ---------- TD-001 · maps: AC-1 五组放行断言 ----------
t1() {
  local errs="" rc total=0 bad="" has001=0 has018=0 card cmds cmd

  # ① test-runner
  bash "${GUARD}" check -- 'bash tests/idd/cmd-guard/run.sh' >"${TMP}/o1" 2>"${TMP}/e1"; rc=$?
  [[ ${rc} -eq 0 ]] || errs="${errs} [①exit=${rc}]"
  [[ "$(count_lines "${TMP}/o1")" -eq 1 ]] || errs="${errs} [①stdout行数=$(count_lines "${TMP}/o1")]"
  [[ "$(cat "${TMP}/o1")" == "ALLOW rule=test-runner" ]] || errs="${errs} [①stdout=$(cat "${TMP}/o1")]"
  [[ "$(count_lines "${TMP}/e1")" -eq 0 ]] || errs="${errs} [①stderr行数=$(count_lines "${TMP}/e1")]"

  # ② gate-bin（check 只判定不执行，故 card-lint 本身不必通过）
  bash "${GUARD}" check -- 'bash src/meta/amf/amf-idd/scripts/card-lint.sh --std 0.2.0 .idd/intents/018-cmd-guard.md' >"${TMP}/o2" 2>"${TMP}/e2"; rc=$?
  [[ ${rc} -eq 0 ]] || errs="${errs} [②exit=${rc}]"
  [[ "$(cat "${TMP}/o2")" == "ALLOW rule=gate-bin" ]] || errs="${errs} [②stdout=$(cat "${TMP}/o2")]"
  [[ "$(count_lines "${TMP}/o2")" -eq 1 ]] || errs="${errs} [②stdout行数=$(count_lines "${TMP}/o2")]"
  [[ "$(count_lines "${TMP}/e2")" -eq 0 ]] || errs="${errs} [②stderr行数=$(count_lines "${TMP}/e2")]"

  # ③ read-git
  bash "${GUARD}" check -- 'git status --porcelain' >"${TMP}/o3" 2>"${TMP}/e3"; rc=$?
  [[ ${rc} -eq 0 ]] || errs="${errs} [③exit=${rc}]"
  [[ "$(cat "${TMP}/o3")" == "ALLOW rule=read-git" ]] || errs="${errs} [③stdout=$(cat "${TMP}/o3")]"
  [[ "$(count_lines "${TMP}/o3")" -eq 1 ]] || errs="${errs} [③stdout行数=$(count_lines "${TMP}/o3")]"
  [[ "$(count_lines "${TMP}/e3")" -eq 0 ]] || errs="${errs} [③stderr行数=$(count_lines "${TMP}/e3")]"

  # ④ check 不执行：fixture 触碰的标记文件不得出现
  bash "${GUARD}" check -- "bash ${FIX}/touch-marker.sh ${TMP}/a.txt" >"${TMP}/o4" 2>"${TMP}/e4"; rc=$?
  [[ ${rc} -eq 0 ]] || errs="${errs} [④exit=${rc}]"
  [[ "$(cat "${TMP}/o4")" == "ALLOW rule=test-runner" ]] || errs="${errs} [④stdout=$(cat "${TMP}/o4")]"
  [[ -e "${TMP}/a.txt" ]] && errs="${errs} [④a.txt 被创建（check 执行了命令）]"

  # ⑤ 现有全部意图卡的 test_commands 均落 test-runner（防白名单过窄误伤既有卡）
  for card in .idd/intents/*.md; do
    case "${card}" in
      *001-card-lint.md) has001=1 ;;
      *018-cmd-guard.md) has018=1 ;;
    esac
    cmds="$(extract_test_cmds "${card}")"
    while IFS= read -r cmd; do
      [[ -z "${cmd}" ]] && continue
      total=$((total + 1))
      bash "${GUARD}" check -- "${cmd}" >"${TMP}/o5" 2>/dev/null; rc=$?
      if [[ ${rc} -ne 0 || "$(cat "${TMP}/o5")" != "ALLOW rule=test-runner" ]]; then
        bad="${bad} [${card}: ${cmd} -> exit=${rc} $(cat "${TMP}/o5")]"
      fi
    done <<< "${cmds}"
  done
  [[ ${total} -ge 10 ]] || errs="${errs} [⑤枚举命令数=${total}<10]"
  [[ ${has001} -eq 1 && ${has018} -eq 1 ]] || errs="${errs} [⑤枚举缺 001 或 018 卡]"
  [[ -z "${bad}" ]] || errs="${errs} [⑤既有卡命令被拒:${bad}]"

  if [[ -z "${errs}" ]]; then
    echo "PASS TD-001 allow-paths: 五组放行 exit 0 / stdout 恰 1 行 / stderr 0 行；${total} 条既有卡命令全 test-runner"
  else
    fail "TD-001 allow-paths:${errs}"
  fi
}

# ---------- TD-002 · maps: AC-2 三类拒绝断言 ----------
t2() {
  local errs="" rc

  # ① 显式 deny + 命令原文回显
  bash "${GUARD}" check -- 'git push origin main' >"${TMP}/o1" 2>"${TMP}/e1"; rc=$?
  [[ ${rc} -eq 1 ]] || errs="${errs} [①exit=${rc}]"
  [[ "$(count_lines "${TMP}/o1")" -eq 0 ]] || errs="${errs} [①stdout行数=$(count_lines "${TMP}/o1")]"
  [[ "$(count_lines "${TMP}/e1")" -eq 1 ]] || errs="${errs} [①stderr行数=$(count_lines "${TMP}/e1")]"
  local e1; e1="$(cat "${TMP}/e1")"
  [[ "${e1}" == *"DENY"* && "${e1}" == *"deny-git-write"* && "${e1}" == *"git push origin main"* ]] \
    || errs="${errs} [①stderr=${e1}]"

  # ② 安装类 deny
  bash "${GUARD}" check -- 'npm install left-pad' >"${TMP}/o2" 2>"${TMP}/e2"; rc=$?
  [[ ${rc} -eq 1 ]] || errs="${errs} [②exit=${rc}]"
  [[ "$(count_lines "${TMP}/o2")" -eq 0 ]] || errs="${errs} [②stdout行数=$(count_lines "${TMP}/o2")]"
  [[ "$(count_lines "${TMP}/e2")" -eq 1 ]] || errs="${errs} [②stderr行数=$(count_lines "${TMP}/e2")]"
  grep -q 'deny-install' "${TMP}/e2" || errs="${errs} [②stderr=$(cat "${TMP}/e2")]"

  # ③ 未登记命令落 default-deny
  bash "${GUARD}" check -- 'node -e "process.exit(0)"' >"${TMP}/o3" 2>"${TMP}/e3"; rc=$?
  [[ ${rc} -eq 1 ]] || errs="${errs} [③exit=${rc}]"
  [[ "$(count_lines "${TMP}/o3")" -eq 0 ]] || errs="${errs} [③stdout行数=$(count_lines "${TMP}/o3")]"
  [[ "$(count_lines "${TMP}/e3")" -eq 1 ]] || errs="${errs} [③stderr行数=$(count_lines "${TMP}/e3")]"
  grep -q 'default-deny' "${TMP}/e3" || errs="${errs} [③stderr=$(cat "${TMP}/e3")]"

  if [[ -z "${errs}" ]]; then
    echo "PASS TD-002 deny-paths: deny-git-write / deny-install / default-deny 三组 exit 1 + stdout 0 行 + stderr 恰 1 行"
  else
    fail "TD-002 deny-paths:${errs}"
  fi
}

# ---------- TD-003 · maps: AC-3 元字符优先于 allow 前缀 ----------
t3() {
  local errs="" rc redir="${TMP}/redir.txt"

  bash "${GUARD}" check -- "cat ${FIX}/data.txt > ${redir}" >"${TMP}/o1" 2>"${TMP}/e1"; rc=$?
  [[ ${rc} -eq 1 ]] || errs="${errs} [①exit=${rc}]"
  [[ "$(count_lines "${TMP}/o1")" -eq 0 ]] || errs="${errs} [①stdout行数=$(count_lines "${TMP}/o1")]"
  [[ "$(count_lines "${TMP}/e1")" -eq 1 ]] || errs="${errs} [①stderr行数=$(count_lines "${TMP}/e1")]"
  grep -q 'meta-char' "${TMP}/e1" || errs="${errs} [①stderr=$(cat "${TMP}/e1")]"
  [[ -e "${redir}" ]] && errs="${errs} [①redir.txt 被创建（执行了重定向）]"

  bash "${GUARD}" run -- "cat ${FIX}/data.txt ; git push origin main" >"${TMP}/o2" 2>"${TMP}/e2"; rc=$?
  [[ ${rc} -eq 126 ]] || errs="${errs} [②exit=${rc}]"
  [[ "$(count_lines "${TMP}/o2")" -eq 0 ]] || errs="${errs} [②stdout行数=$(count_lines "${TMP}/o2")]"
  [[ "$(count_lines "${TMP}/e2")" -eq 1 ]] || errs="${errs} [②stderr行数=$(count_lines "${TMP}/e2")]"
  grep -q 'meta-char' "${TMP}/e2" || errs="${errs} [②stderr=$(cat "${TMP}/e2")]"

  if [[ -z "${errs}" ]]; then
    echo "PASS TD-003 meta-char: 重定向与分号均 meta-char 拒绝（check=1 / run=126），通知路径未执行"
  else
    fail "TD-003 meta-char:${errs}"
  fi
}

# ---------- TD-004 · maps: AC-4 run 的放行与拒绝 ----------
t4() {
  local errs="" rc

  bash "${GUARD}" run -- "bash ${FIX}/echo-exit.sh" >"${TMP}/o1" 2>"${TMP}/e1"; rc=$?
  [[ ${rc} -eq 7 ]] || errs="${errs} [①exit=${rc}（期望子进程 7 原样透传）]"
  [[ "$(cat "${TMP}/o1")" == "HELLO-OK" ]] || errs="${errs} [①stdout=$(cat "${TMP}/o1")]"
  [[ "$(count_lines "${TMP}/o1")" -eq 1 ]] || errs="${errs} [①stdout行数=$(count_lines "${TMP}/o1")（guard 不得追加自有行）]"
  [[ "$(count_lines "${TMP}/e1")" -eq 0 ]] || errs="${errs} [①stderr行数=$(count_lines "${TMP}/e1")]"

  bash "${GUARD}" run -- "bash -c 'touch ${TMP}/b.txt'" >"${TMP}/o2" 2>"${TMP}/e2"; rc=$?
  [[ ${rc} -eq 126 ]] || errs="${errs} [②exit=${rc}]"
  [[ "$(count_lines "${TMP}/o2")" -eq 0 ]] || errs="${errs} [②stdout行数=$(count_lines "${TMP}/o2")]"
  [[ "$(count_lines "${TMP}/e2")" -eq 1 ]] || errs="${errs} [②stderr行数=$(count_lines "${TMP}/e2")]"
  grep -q 'default-deny' "${TMP}/e2" || errs="${errs} [②stderr=$(cat "${TMP}/e2")]"
  [[ -e "${TMP}/b.txt" ]] && errs="${errs} [②b.txt 被创建（拒绝分支仍执行了命令）]"

  if [[ -z "${errs}" ]]; then
    echo "PASS TD-004 run-paths: 放行透传 exit 7 + HELLO-OK；拒绝 exit 126 且未执行"
  else
    fail "TD-004 run-paths:${errs}"
  fi
}

# ---------- TD-005 · maps: AC-5 记录追加与字段 ----------
t5() {
  local errs="" rc log="${TMP}/audit.log" l1 l2 l3 ts_re
  ts_re='^ts=[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]T[0-9][0-9]:[0-9][0-9]:[0-9][0-9][+-][0-9][0-9][0-9][0-9] '

  bash "${GUARD}" check --log "${log}" -- 'git status' >/dev/null 2>&1
  bash "${GUARD}" check --log "${log}" -- 'git push origin main' >/dev/null 2>&1
  bash "${GUARD}" run --log "${log}" -- "bash ${FIX}/echo-exit.sh" >/dev/null 2>&1

  if [[ ! -f "${log}" ]]; then
    fail "TD-005 audit-log: --log 未生成文件"
    return
  fi
  [[ "$(count_lines "${log}")" -eq 3 ]] || errs="${errs} [行数=$(count_lines "${log}")（期望 3，追加不覆盖）]"
  l1="$(sed -n '1p' "${log}")"
  l2="$(sed -n '2p' "${log}")"
  l3="$(sed -n '3p' "${log}")"

  # 每行结构：ts + 五字段固定顺序
  printf '%s\n%s\n%s\n' "${l1}" "${l2}" "${l3}" | while IFS= read -r line; do
    printf '%s' "${line}" | grep -Eq "${ts_re}mode=(check|run) verdict=(allow|deny) rule=[a-z][a-z0-9-]* exit=(0|1|7|-) cmd=" \
      || echo "BAD"
  done > "${TMP}/struct.bad" 2>/dev/null
  [[ ! -s "${TMP}/struct.bad" ]] || errs="${errs} [字段结构不符]"

  [[ "${l1}" == *" mode=check verdict=allow rule=read-git exit=0 cmd=git status" ]] \
    || errs="${errs} [行1=${l1}]"
  [[ "${l2}" == *" mode=check verdict=deny rule=deny-git-write exit=1 cmd=git push origin main" ]] \
    || errs="${errs} [行2=${l2}]"
  [[ "${l3}" == *" mode=run verdict=allow rule=test-runner exit=7 "* ]] \
    || errs="${errs} [行3字段=${l3}]"
  [[ "${l3}" == *"cmd=bash ${FIX}/echo-exit.sh" ]] \
    || errs="${errs} [行3尾cmd=${l3}]"

  # 坏目录：入参错误 exit 2，且目标命令未执行
  bash "${GUARD}" run --log "${TMP}/no-such-dir/x.log" -- "bash ${FIX}/touch-marker.sh ${TMP}/never.txt" >"${TMP}/o4" 2>"${TMP}/e4"; rc=$?
  [[ ${rc} -eq 2 ]] || errs="${errs} [坏目录exit=${rc}（期望 2）]"
  [[ "$(count_lines "${TMP}/o4")" -eq 0 ]] || errs="${errs} [坏目录stdout行数=$(count_lines "${TMP}/o4")]"
  [[ "$(count_lines "${TMP}/e4")" -eq 1 ]] || errs="${errs} [坏目录stderr行数=$(count_lines "${TMP}/e4")]"
  [[ -e "${TMP}/never.txt" ]] && errs="${errs} [坏目录仍执行了命令]"

  if [[ -z "${errs}" ]]; then
    echo "PASS TD-005 audit-log: 三行追加字段顺序正确；坏目录 exit 2 且未执行"
  else
    fail "TD-005 audit-log:${errs}"
  fi
}

# ---------- TD-006 · maps: AC-6 verifier 真实拦截 ----------
t6() {
  local errs="" rc card="${TMP}/fixture-card.md" out="${TMP}/run"
  cat > "${card}" <<EOF
---
mode: idd
card_id: 018-fixture
split_review: ask
write_whitelist:
  - "tests/idd/cmd-guard/"
test_commands:
  - "bash ${FIX}/touch-marker.sh ${TMP}/ran.txt"
  - "bash -c 'touch ${TMP}/blocked.txt'"
---

# fixture（TD-006 运行时派生，不落库）
EOF

  bash "${VERIFIER}" --intent "${card}" --out "${out}" >/dev/null 2>"${TMP}/t6.err"; rc=$?
  [[ ${rc} -eq 1 ]] || errs="${errs} [exit=${rc}（期望 1）]"
  [[ -f "${out}/verify-result.yaml" ]] || errs="${errs} [verify-result.yaml 缺失]"
  [[ -f "${out}/cmd-audit.log" ]] || errs="${errs} [cmd-audit.log 缺失]"
  [[ -e "${TMP}/ran.txt" ]] || errs="${errs} [ran.txt 未生成（放行项未执行）]"
  [[ -e "${TMP}/blocked.txt" ]] && errs="${errs} [blocked.txt 被创建（verifier 仍走直执行路径）]"

  if [[ -f "${out}/verify-result.yaml" ]]; then
    awk '/^  - cmd: /{blk++; if (blk>2) exit} blk>0{print blk"\t"$0}' "${out}/verify-result.yaml" > "${TMP}/blocks.txt"
    awk -F'\t' '$1==1{sub(/^1\t/,"");print}' "${TMP}/blocks.txt" > "${TMP}/b1.txt"
    awk -F'\t' '$1==2{sub(/^2\t/,"");print}' "${TMP}/blocks.txt" > "${TMP}/b2.txt"

    grep -Eq 'denied: *"?true"?' "${TMP}/b2.txt" || errs="${errs} [第二条缺 denied: true]"
    grep -Eq 'rule: *"?default-deny"?' "${TMP}/b2.txt" || errs="${errs} [第二条缺 rule: default-deny]"
    grep -Eq 'exit_code: *126' "${TMP}/b2.txt" || errs="${errs} [第二条缺 exit_code: 126]"
    grep -Eq 'status: *"?fail"?' "${TMP}/b2.txt" || errs="${errs} [第二条缺 status: fail]"

    grep -Eq 'denied: *"?false"?' "${TMP}/b1.txt" || errs="${errs} [第一条缺 denied: false]"
    grep -Eq 'rule: *"?test-runner"?' "${TMP}/b1.txt" || errs="${errs} [第一条缺 rule: test-runner]"
    grep -Eq 'status: *"?pass"?' "${TMP}/b1.txt" || errs="${errs} [第一条缺 status: pass]"
  fi

  if [[ -f "${out}/cmd-audit.log" ]]; then
    [[ "$(count_lines "${out}/cmd-audit.log")" -eq 2 ]] \
      || errs="${errs} [cmd-audit.log 行数=$(count_lines "${out}/cmd-audit.log")（期望 2）]"
  fi

  if [[ -z "${errs}" ]]; then
    echo "PASS TD-006 verifier-intercept: 放行项执行、被拒项拦下（denied/rule/126/fail），audit 2 行"
  else
    fail "TD-006 verifier-intercept:${errs}"
  fi
}

# ---------- TD-007 · maps: AC-7 悬空引用消除 ----------
t7() {
  local errs="" n body item lit
  n="$(grep -c '^### 0\.3 · 命令白名单' "${PROTOCOL}" 2>/dev/null || true)"
  [[ "${n}" == "1" ]] || errs="${errs} [§0.3 标题行数=${n}]"

  body="$(awk '/^### 0\.3 · 命令白名单/{f=1;next} f&&/^#{1,3} /{exit} f' "${PROTOCOL}")"
  [[ -n "${body//[[:space:]]/}" ]] || errs="${errs} [§0.3 正文为空]"
  for lit in 'scripts/cmd-guard.sh' 'orchestrator/command-whitelist.txt' 'default-deny' 'exit 126'; do
    case "${body}" in
      *"${lit}"*) ;;
      *) errs="${errs} [§0.3 正文缺${lit}]" ;;
    esac
  done

  grep -q '无平台级拦截' "${PROTOCOL}" && errs="${errs} [仍含'无平台级拦截']"

  item="$(awk '/^## 8 /{f=1;next} f&&/^## /{exit} f&&/^- /{print;exit}' "${PROTOCOL}")"
  [[ "${item}" == *"cmd-guard.sh"* ]] || errs="${errs} [§8 首项未提 cmd-guard.sh:${item}]"

  grep -q '§0\.3' "${SKILL}" || errs="${errs} [SKILL.md 缺 §0.3 引用]"
  grep -q '§0\.3' "${PROTOCOL}" || errs="${errs} [protocol.md 缺 §0.3 引用]"

  if [[ -z "${errs}" ]]; then
    echo "PASS TD-007 dangling-ref: §0.3 标题唯一且正文四处字面齐；§8 首项含 cmd-guard.sh；两侧引用均在"
  else
    fail "TD-007 dangling-ref:${errs}"
  fi
}

t1
t2
t3
t4
t5
t6
t7

if (( FAIL )); then
  echo "RESULT: RED（存在失败场景）" >&2
  exit 1
fi
echo "RESULT: GREEN（7/7 场景通过）"
exit 0