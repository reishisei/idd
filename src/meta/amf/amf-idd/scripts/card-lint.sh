#!/usr/bin/env bash
# IDD 意图卡校验器（001-card-lint 交付物 · T15 扩至标准层机检）
# 用法：bash card-lint.sh [--std <contract_version>] <intent.md>
# 职责：把入口 P0.2 结构化检查清单与 intent-contract.md 的 [机检] 条款机器化——
#   ① frontmatter 提取（--- 块）
#   ② 必填字段存在性：mode / card_id / split_review / budget / write_whitelist / test_commands
#   ③ 取值合法性：mode=idd / split_review=auto|ask / budget 三子键为正整数
#   ④ write_whitelist / test_commands 列表非空
#   ⑤ 正文三段可用（SC-01）：标题形态 H1–H3 + 可选 `N · ` 前缀 + 可选（括注），段体非空
#   ⑥ 约束五类必填（SC-04）：运行环境 / 依赖边界 / 读写边界 / 错误输出契约 / 凭据与越界
#   ⑦ AC 四件齐（SC-06 v0.2.0）：验收方式 / 判据来源 / 反例 / 断言覆盖（表须 6 列）
#   ⑧ semantic 占比 ≤30%（SC-07）
#   ⑨ 无阈值形容词（SC-05）：目标/约束/AC 陈述出现弱化词时须同句给可判成分
#   ⑩ 「无法验收清单」段存在（SC-09 v0.3.0）：只查段存在，内容仍人检
# 输出：合法 exit 0 且无输出；非法 exit 1 且 stderr 逐条中文错误（指明字段/段名/AC 号）
#   --std <version> 时额外在 stdout 输出一行判定记录：
#   card-lint record: std=<ver> card=<id> result=pass|fail errors=<n> clauses=<SC-xx,...|none>
# 约束：只读被校验文件；零外部依赖（bash + grep + awk）；bash 3.2 兼容
#   （无 mapfile；多字节字符前变量用 ${var} 界定；管道会丢计数，多行扫描用 here-doc）
set -uo pipefail

ERRS=0
FAILED=""
fail_clause() {
  case ",${FAILED}," in *",$1,"*) ;; *) FAILED="${FAILED}${FAILED:+,}$1" ;; esac
}
err() { # err <中文错误> [<SC 条款号>]
  echo "card-lint: ${1}" >&2
  ERRS=$((ERRS + 1))
  if [[ -n "${2:-}" ]]; then fail_clause "$2"; fi
  return 0
}

# ---------- 入参 ----------
FILE=""
STD=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --std)
      if [[ $# -lt 2 || -z "${2:-}" ]]; then
        err "--std 缺参数：用法 card-lint.sh --std <contract_version> <意图卡路径>"
        exit 1
      fi
      STD="$2"; shift 2 ;;
    --std=*)
      STD="${1#--std=}"; shift ;;
    -*)
      err "未知参数: ${1}（仅支持 --std <version>）"
      exit 1 ;;
    *)
      FILE="$1"; shift ;;
  esac
done

if [[ -z "$FILE" ]]; then
  err "缺参数：用法 bash card-lint.sh [--std <version>] <意图卡路径>"
  exit 1
fi
if [[ ! -f "$FILE" ]]; then
  err "意图卡文件不存在: ${FILE}"
  exit 1
fi

# ---------- ① frontmatter 提取（首行 --- 至闭合 ---）----------
FM="$(awk 'NR==1{if($0!="---")exit; infm=1; next} infm{if($0=="---")exit; print}' "$FILE")"
if [[ -z "$FM" ]]; then
  err "缺 frontmatter：首行须为 ---（结构见 templates/intent.md）"
  exit 1
fi

# ---------- frontmatter 解析工具（值统一剥离行内注释与引号）----------
# fm_value <key>：顶层标量值
fm_value() {
  printf '%s\n' "$FM" | awk -v k="$1" '
    index($0, k":")==1 {
      line=$0; sub("^"k":[[:space:]]*","",line)
      sub(/[[:space:]]+#.*$/,"",line)
      gsub(/^"|"$/,"",line); print line; exit
    }'
}
# fm_has <key>：顶层键存在（标量或块均可）
fm_has() {
  printf '%s\n' "$FM" | grep -q -- "^$1:"
}
# fm_block_value <block> <sub-key>：块内子键值
fm_block_value() {
  printf '%s\n' "$FM" | awk -v bk="$1" -v sk="$2" '
    index($0, bk":")==1 {inb=1; next}
    inb && /^[[:space:]]+/ && index($0, sk":")>1 {
      line=$0; sub(/^[[:space:]]+/,"",line); sub("^"sk":[[:space:]]*","",line)
      sub(/[[:space:]]+#.*$/,"",line)
      gsub(/^"|"$/,"",line); print line; exit
    }
    inb && /^[^[:space:]]/ {exit}'
}
# fm_list_count <key>：列表字段条目数（跳过注释行）
fm_list_count() {
  printf '%s\n' "$FM" | awk -v k="$1" '
    index($0, k":")==1 {inlist=1; next}
    inlist && /^[[:space:]]*#/ {next}
    inlist && /^[[:space:]]+-[[:space:]]*/ {n++; next}
    inlist {exit}
    END{print n+0}'
}

# ---------- ② 必填字段存在性（AC-2）----------
for k in mode card_id split_review write_whitelist test_commands; do
  fm_has "$k" || err "缺必填字段: ${k}（frontmatter，模板见 templates/intent.md）"
done
fm_has budget || err "缺必填字段: budget（frontmatter，模板见 templates/intent.md）"

# ---------- ③ 取值合法性 ----------
MODE="$(fm_value mode)"
if [[ -z "$MODE" ]]; then
  :
elif [[ "$MODE" != "idd" ]]; then
  err "mode 字段取值非法: ${MODE}（card-lint 仅校验 IDD 意图卡，mode 须为 idd；SDD 需求请走 speckit 流程，不经本卡）"
fi

SR="$(fm_value split_review)"
if [[ -n "$SR" && "$SR" != "auto" && "$SR" != "ask" ]]; then
  err "split_review 字段取值非法: ${SR}（仅 auto | ask）"
fi

CID="$(fm_value card_id)"
[[ -n "$CID" ]] || err "card_id 字段取值非法: 不能为空（意图卡唯一标识）"

if fm_has budget; then
  for sub in max_retry max_minutes max_ask; do
    v="$(fm_block_value budget "$sub")"
    if [[ -z "$v" ]]; then
      err "budget 缺子键: ${sub}（正整数，默认 3 / 60 / 3）"
    elif ! [[ "$v" =~ ^[1-9][0-9]*$ ]]; then
      err "budget.${sub} 取值非法: ${v}（须为正整数）"
    fi
  done
fi

# ---------- ④ 列表非空（白名单与测试命令是循环的硬前提）----------
if fm_has write_whitelist; then
  n="$(fm_list_count write_whitelist)"
  [[ "$n" -gt 0 ]] || err "write_whitelist 为空列表（D6 硬边界①：须至少声明一条可写路径）"
fi
if fm_has test_commands; then
  n="$(fm_list_count test_commands)"
  [[ "$n" -gt 0 ]] || err "test_commands 为空列表（D2 客观层：须至少声明一条验收测试命令）"
fi

# ---------- 正文段工具（SC-01 统一口径）----------
# sec_head_line <段名> → 首个匹配标题的行号；无则输出空
sec_head_line() {
  grep -nE "^#{1,3}[[:space:]]+([0-9]+[[:space:]]*·[[:space:]]*)?$1(（.*）)?[[:space:]]*$" "$FILE" \
    | head -n 1 | cut -d: -f1
}
# sec_body_count <起始行号> → 段体非空行数
sec_body_count() {
  awk -v s="$1" '
    NR>s { if ($0 ~ /^#{1,3}[[:space:]]/) exit; if ($0 ~ /[^[:space:]]/) n++ }
    END { print n+0 }' "$FILE"
}
# sec_body_text <起始行号> → 段体全文
sec_body_text() {
  awk -v s="$1" '
    NR>s { if ($0 ~ /^#{1,3}[[:space:]]/) exit; print }' "$FILE"
}

# ---------- 弱化词扫描（SC-05）----------
weak_scan() { # <位置标签> <待检文本>
  printf '%s' "$2" | grep -Eq '尽量|适当|合理|友好|高效|快速|稳定|清晰|简洁|完善|优化|更好|规范化|标准化|健壮|丝滑|顺手|靠谱' || return 0
  # 同句已有可判成分（数字阈值 / 退出码 / 枚举量词）则视为已给判据
  # 注意：「行」「个」等单字在「运行」「整个」中会误命中，故只收无歧义计量词
  printf '%s' "$2" | grep -Eq '[0-9]|exit|退出码|秒|毫秒|字节|条|次|枚举|阈值' && return 0
  err "无阈值形容词: ${1}（须同句给数字阈值/枚举/命令/退出码）" SC-05
  return 0
}
# scan_section_weak <标签> <段起始行>：逐行扫描（here-doc 保持当前 shell，计数不回丢）
scan_section_weak() {
  local body=""
  [[ -z "${2}" ]] && return 0
  body="$(sec_body_text "$2")"
  while IFS= read -r line; do
    [[ -z "$line" ]] && continue
    weak_scan "$1" "$line"
  done <<EOF
${body}
EOF
  return 0
}

# ---------- ⑤ 正文三段可用（SC-01）----------
SEC_CONS_LN=""
for sec in 目标 约束 验收标准; do
  ln="$(sec_head_line "$sec")"
  if [[ -z "$ln" ]]; then
    err "缺正文段: ${sec}（三段结构见 templates/intent.md）" SC-01
    continue
  fi
  [[ "$sec" == "约束" ]] && SEC_CONS_LN="$ln"
  n="$(sec_body_count "$ln")"
  [[ "$n" -gt 0 ]] || err "正文段为空: ${sec}（标题下须至少一行非空内容）" SC-01
done

# ---------- ⑥ 约束五类必填（SC-04）----------
if [[ -n "$SEC_CONS_LN" ]]; then
  CONS_BODY="$(sec_body_text "$SEC_CONS_LN")"
  cons_family() { # <类名> <正则>
    printf '%s\n' "$CONS_BODY" | grep -Eq "$2" || err "约束缺一类: ${1}" SC-04
  }
  cons_family "①运行环境/兼容性" "兼容|bash[[:space:]]*[0-9]|环境"
  cons_family "②依赖边界"        "依赖|零外部"
  cons_family "③读写边界"        "只读|只写|不落|仅写"
  cons_family "④错误输出契约"    "stderr|exit|退出码|错误输出|错误码"
  cons_family "⑤凭据与越界"      "凭据|白名单|上浮|就地"
fi

# ---------- ⑦ AC 四件齐（SC-06 · v0.2.0：判据来源两形态 + 断言覆盖）----------
# 表形态：| # | 标准 | 验收方式 | 判据来源 | 反例 | 断言覆盖 |
ac_rows() {
  awk -F'|' '
    BEGIN { US = sprintf("%c", 31) }
    function trim(s) { sub(/^[[:space:]]+/,"",s); sub(/[[:space:]]+$/,"",s); return s }
    /^[[:space:]]*\|[[:space:]]*AC-[0-9]+[[:space:]]*\|/ {
      print trim($2) US trim($4) US trim($5) US trim($6) US trim($7) US trim($3)
    }' "$FILE"
}
AC_TOTAL=0
AC_SEM=0
AC_ROWS="$(ac_rows)"
if [[ -z "$AC_ROWS" ]]; then
  err "验收标准段未找到 AC 表行（须 | AC-n | 标准 | 验收方式 | 判据来源 | 反例 | 断言覆盖 |）" SC-06
else
  while IFS=$'\037' read -r ac_id ac_method ac_src ac_anti ac_assert ac_text; do
    [[ -z "$ac_id" ]] && continue
    AC_TOTAL=$((AC_TOTAL + 1))
    case "$ac_method" in
      test:*|semantic) ;;
      "") err "${ac_id} 缺验收方式（test: TD-xxx 或 semantic）" SC-06 ;;
      *)  err "${ac_id} 验收方式非法: ${ac_method}（仅 test: TD-xxx 或 semantic）" SC-06 ;;
    esac
    # 判据来源只认两形态（test 类允许 test:<TD-id> · SAR-0002）
    case "$ac_src" in
      "") err "${ac_id} 缺判据来源（卡内：<段名>·<第 N 句> 或 卡外：<路径>#<标题>@<版本>）" SC-06 ;;
      卡内：*|卡外：*|test:*) ;;
      *) err "${ac_id} 判据来源形态非法: ${ac_src}（只认「卡内：…」「卡外：…」或 test:<TD-id>）" SC-06 ;;
    esac
    [[ -n "$ac_anti" ]] || err "${ac_id} 缺反例（确无反例写「无反例：<理由>」）" SC-06
    # 断言覆盖（SAR-0003）：只查存在与非空，强度由 SC-08 人检
    if [[ "$ac_method" == "semantic" ]]; then
      [[ "$ac_assert" == "断言: 不适用（人检）" ]] \
        || err "${ac_id} semantic 行的断言覆盖须为「断言: 不适用（人检）」" SC-06
    else
      case "$ac_assert" in
        断言:*) [[ -n "$(printf '%s' "${ac_assert#断言:}" | tr -d '[:space:]')" ]] \
                  || err "${ac_id} 断言覆盖为空（须列出全部可判成分及对应断言）" SC-06 ;;
        *) err "${ac_id} 缺断言覆盖（须以「断言:」起始，如 断言: exit=1; 含\"非 IDD\"）" SC-06 ;;
      esac
    fi
    [[ "$ac_method" == "semantic" ]] && AC_SEM=$((AC_SEM + 1))
    # ⑨ 弱化词按 AC 陈述单元格扫描（SC-05）
    weak_scan "${ac_id} 陈述" "$ac_text"
  done <<EOF
${AC_ROWS}
EOF
fi

# ---------- ⑧ semantic 占比 ≤30%（SC-07）----------
if [[ "$AC_TOTAL" -gt 0 ]]; then
  if [[ $((AC_SEM * 10)) -gt $((AC_TOTAL * 3)) ]]; then
    err "semantic 占比超限: ${AC_SEM}/${AC_TOTAL}（上限 30%，超出须改写为可测或拆卡）" SC-07
  fi
fi

# ---------- ⑨ 目标段 / 约束段弱化词扫描（SC-05）----------
scan_section_weak "目标段" "$(sec_head_line 目标)"
scan_section_weak "约束段" "$SEC_CONS_LN"

# ---------- ⑩ 「无法验收」段存在（SC-09 · v0.3.0 · SAR-0005）----------
# 只查段存在，不查内容（清单是否为空/是否闭包仍由人检）
[[ -n "$(sec_head_line '无法验收(清单)?')" ]] \
  || err "缺正文段: 无法验收清单（答不出怎么验收的标准须逐条登记，可写（空））" SC-09

# ---------- 出口 ----------
if [[ -n "$STD" ]]; then
  if [[ "$ERRS" -gt 0 ]]; then _res=fail; else _res=pass; fi
  printf 'card-lint record: std=%s card=%s result=%s errors=%d clauses=%s\n' \
    "$STD" "${CID:-unknown}" "$_res" "$ERRS" "${FAILED:-none}"
fi

if [[ "$ERRS" -gt 0 ]]; then
  exit 1
fi
exit 0