#!/usr/bin/env bash
# T11 自举 · 013-log-check 客观测试（AC-1/AC-2/AC-3/AC-4）
# 双向追溯：场景注释标 # maps: AC-n；eval-set.yaml tests[].ac 同向映射。
# 增补 TD-005：--allow-legacy 存量 run 兼容（协议修补，不属 013 卡评估集 traceability）。
# bash 3.2 兼容：无 mapfile；多字节字符前变量用 ${var} 界定。
set -uo pipefail

TARGET="src/meta/amf/amf-idd/scripts/log-check.sh"
TEMPLATE="src/meta/amf/amf-idd/templates/decision-log.md"
FAIL=0
TMP="$(mktemp -d)"
trap 'rm -rf "${TMP}"' EXIT

# ---------- fixture 派生（运行时构造，不落盘）----------
mk_log() { # <file> —— 合规日志：Round 0 / 1 / 1续 / 2（重入续跑形态），max=2
  cat > "$1" <<'EOF'
# 决策日志 · 013-sample

| 项 | 值 |
|---|---|
| card_id | 013-sample |

---

## Round 0 · 点火
<!-- round:0 outcome:continue -->
- **时间**：2026-11-05T10:00:00+08:00
- **决定**：点火。
- **依据**：split_review: auto。
- **结果**：continue

## Round 1 · 执行
<!-- round:1 outcome:continue -->
- **时间**：2026-11-05T10:05:00+08:00
- **决定**：实现初版。
- **依据**：AC-1。
- **结果**：continue

## Round 1 · 续 · 重入
<!-- round:1 outcome:continue -->
- **时间**：2026-11-05T10:20:00+08:00
- **决定**：重入续跑。
- **依据**：D4。
- **结果**：continue

## Round 2 · 收束
<!-- round:2 outcome:green -->
- **时间**：2026-11-05T10:30:00+08:00
- **决定**：绿灯出口。
- **依据**：J2。
- **结果**：green
EOF
}

mk_state() { # <file> <round>
  printf 'card_id: 013-sample\nround: %s\nstatus: finished-green\n' "$2" > "$1"
}

# maps: AC-1 —— 合规日志（锚齐、字段齐、非降且差∈{0,1}、max≤state）→ exit 0 且零输出
t1() {
  mk_log "${TMP}/ok.md"; mk_state "${TMP}/ok.yaml" 2
  local out err rc
  out="$(bash "${TARGET}" "${TMP}/ok.md" "${TMP}/ok.yaml" 2>"${TMP}/t1.err")"; rc=$?
  err="$(cat "${TMP}/t1.err")"
  if [[ $rc -eq 0 && -z "${out}" && -z "${err}" ]]; then
    echo "PASS TD-001 compliant-log: exit 0 零输出"
  else
    echo "FAIL TD-001 compliant-log: 期望 exit 0 且零输出，实际 exit=${rc} stdout=${out:-<empty>} stderr=${err:-<empty>}" >&2
    FAIL=1
  fi
}

# maps: AC-2 —— round 越界：超出 state round（日志 Round 5 > state 3）→ exit 1，stderr 含 Round 5
t2a() {
  sed 's|## Round 2 · 收束|## Round 5 · 越界|; s|round:2 outcome:green|round:5 outcome:green|' "${TMP}/ok.md" > "${TMP}/over.md"
  mk_state "${TMP}/over.yaml" 3
  local err rc
  bash "${TARGET}" "${TMP}/over.md" "${TMP}/over.yaml" 2>"${TMP}/t2a.err" >/dev/null; rc=$?
  err="$(cat "${TMP}/t2a.err")"
  if [[ $rc -ne 0 && "${err}" == *"Round 5"* ]]; then
    echo "PASS TD-002a round-over-state: exit ${rc}，stderr 指明 Round 5"
  else
    echo "FAIL TD-002a round-over-state: 期望 exit 1 且 stderr 含 Round 5，实际 exit=${rc} stderr=${err:-<empty>}" >&2
    FAIL=1
  fi
}

# maps: AC-2 —— round 跳号：锚序列 0,1,1,4（末块 1→4 跳号，差=3）→ exit 1，stderr 含 Round 4
t2b() {
  sed 's|## Round 2 · 收束|## Round 4 · 跳号|; s|round:2 outcome:green|round:4 outcome:green|' "${TMP}/ok.md" > "${TMP}/jump.md"
  mk_state "${TMP}/jump.yaml" 4
  local err rc
  bash "${TARGET}" "${TMP}/jump.md" "${TMP}/jump.yaml" 2>"${TMP}/t2b.err" >/dev/null; rc=$?
  err="$(cat "${TMP}/t2b.err")"
  if [[ $rc -ne 0 && "${err}" == *"Round 4"* ]]; then
    echo "PASS TD-002b round-skip: exit ${rc}，stderr 指明 Round 4"
  else
    echo "FAIL TD-002b round-skip: 期望 exit 1 且 stderr 含 Round 4，实际 exit=${rc} stderr=${err:-<empty>}" >&2
    FAIL=1
  fi
}

# maps: AC-3 —— 缺件：块缺锚 / 缺"依据"字段 / outcome 非法枚举 → exit 1，stderr 中文定位三条
t3() {
  cat > "${TMP}/broken.md" <<'EOF'
# 决策日志 · 013-sample

---

## Round 1 · 无锚块
- **时间**：2026-11-05T10:05:00+08:00
- **决定**：缺锚。
- **依据**：AC-3。
- **结果**：continue

## Round 2 · 缺依据
<!-- round:2 outcome:continue -->
- **时间**：2026-11-05T10:10:00+08:00
- **决定**：缺依据字段。
- **结果**：continue

## Round 3 · 枚举非法
<!-- round:3 outcome:wip -->
- **时间**：2026-11-05T10:15:00+08:00
- **决定**：outcome 非法。
- **依据**：枚举。
- **结果**：continue
EOF
  mk_state "${TMP}/broken.yaml" 3
  local err rc
  bash "${TARGET}" "${TMP}/broken.md" "${TMP}/broken.yaml" 2>"${TMP}/t3.err" >/dev/null; rc=$?
  err="$(cat "${TMP}/t3.err")"
  if [[ $rc -ne 0 && "${err}" == *"Round 1"* && "${err}" == *"Round 2"* && "${err}" == *"Round 3"* && "${err}" == *锚* && "${err}" == *依据* ]]; then
    echo "PASS TD-003 missing-parts: exit ${rc}，stderr 中文定位三条（缺锚/缺依据/枚举非法）"
  else
    echo "FAIL TD-003 missing-parts: 期望 exit 1 且 stderr 三条定位，实际 exit=${rc} stderr=${err:-<empty>}" >&2
    FAIL=1
  fi
}

# maps: AC-4 —— 模板落定锚约定：含锚样例行与 outcome 枚举说明
t4() {
  if grep -q 'round:N outcome:O' "${TEMPLATE}" && grep -q 'stop-dashed' "${TEMPLATE}" && grep -q '<!-- round:1 outcome:continue -->' "${TEMPLATE}"; then
    echo "PASS TD-004 template-anchor: 模板含锚样例行与枚举说明"
  else
    echo "FAIL TD-004 template-anchor: 模板缺锚样例行或枚举说明（grep 不到）" >&2
    FAIL=1
  fi
}

# 增补 —— 存量 run（001/010/012 未写锚）兼容：--allow-legacy 跳过缺锚报错，但仍校验标题 round 序列
t5() {
  awk '!/^<!-- round:/' "${TMP}/ok.md" > "${TMP}/legacy.md"
  mk_state "${TMP}/legacy.yaml" 2
  local a b c
  bash "${TARGET}" --allow-legacy "${TMP}/legacy.md" "${TMP}/legacy.yaml" >/dev/null 2>"${TMP}/t5a.err"; a=$?
  bash "${TARGET}" "${TMP}/legacy.md" "${TMP}/legacy.yaml" >/dev/null 2>&1; b=$?
  sed 's|## Round 2 · 收束|## Round 4 · 跳号|' "${TMP}/legacy.md" > "${TMP}/legacy-jump.md"
  mk_state "${TMP}/legacy-jump.yaml" 4
  bash "${TARGET}" --allow-legacy "${TMP}/legacy-jump.md" "${TMP}/legacy-jump.yaml" >/dev/null 2>"${TMP}/t5c.err"; c=$?
  if [[ $a -eq 0 && $b -ne 0 && $c -ne 0 ]] && grep -q 'Round 4' "${TMP}/t5c.err"; then
    echo "PASS TD-005 legacy-allow: 缺锚仅 legacy 放行（strict 拦），标题 round 跳号仍拦"
  else
    echo "FAIL TD-005 legacy-allow: allow=${a}(期望0) strict=${b}(期望非0) legacy-jump=${c}(期望非0) stderr=$(cat "${TMP}/t5c.err" 2>/dev/null)" >&2
    FAIL=1
  fi
}

mk_log "${TMP}/ok.md"
t1
t2a
t2b
t3
t4
t5

if (( FAIL )); then
  echo "RESULT: RED（存在失败场景）" >&2
  exit 1
fi
echo "RESULT: GREEN（6/6 场景通过）"
exit 0
