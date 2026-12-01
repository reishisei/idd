#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""backlog.md ↔ GitLab issue 同步小工具。

子命令：
  list                      只解析 backlog.md 并打印条目（不发任何请求）
  push [--dry-run] [--yes]  未映射条目 → 创建 GitLab issue（默认先预览，人工确认后才提交）
  pull [--yes]              接收：GitLab issue 的关闭/指派/评论 → 回写 backlog.md
  label [--dry-run] [--yes] BK-001[,BK-002…] 标签1[,标签2…]  给已映射 issue 增补标签（并集，不改 backlog）

环境变量（可写在 .local/gitlab.env，已 gitignore，一次配置长期生效）：
  GITLAB_TOKEN  push/pull 必填：个人访问令牌（api scope，兼容 GLAB_TOKEN）
  GITLAB_HOST   可选，默认 git.comeyes.com
  IDD_PROJECT   可选，默认 zhisheng.li/idd
  IDD_BACKLOG   可选，默认 <仓库根>/idd-vision/backlog.md

约定：backlog.md 是唯一事实源（SSOT）；GitLab issue 只是投影。
"""
import argparse
import json
import os
import re
import sys
import urllib.error
import urllib.parse
import urllib.request
from datetime import date


def _repo_root():
    return os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def _load_local_env():
    """从 gitignored 的 .local/gitlab.env 加载令牌等配置（一次配置，长期生效）。

    文件格式：KEY=VALUE 每行一条，# 开头为注释；已导出的环境变量优先生效。
    """
    path = os.path.join(_repo_root(), ".local", "gitlab.env")
    if not os.path.isfile(path):
        return
    with open(path, encoding="utf-8") as f:
        for line in f.read().splitlines():
            line = line.strip()
            if not line or line.startswith("#") or "=" not in line:
                continue
            key, val = line.split("=", 1)
            val = val.strip().strip('"').strip("'")
            if key.strip() and val:
                os.environ.setdefault(key.strip(), val)


_load_local_env()

HOST = os.environ.get("GITLAB_HOST", "git.comeyes.com")
PROJECT_PATH = os.environ.get("IDD_PROJECT", "zhisheng.li/idd")

MAP_HEADER = "## issue 索引（backlog ↔ GitLab 映射，工具维护）"
LOG_HEADER = "## 处理记录"
ROW_RE = re.compile(r"^\|\s*BK-\d+\s*\|")

LABEL_COLORS = {
    "bug": "#cc0000", "feature": "#1f75cb",
    "待处理": "#fc9403", "处理中": "#428bca", "已完成": "#1aaa55",
    "暂缓": "#8b8b8b", "挂起": "#404040",
    "中心化": "#6e49cb", "P0": "#e01414", "P1": "#fc9403", "P2": "#b8b8b8",
}


# ---------- GitLab API ----------

def api(token, method, path, data=None, query=None):
    url = f"https://{HOST}/api/v4{path}"
    if query:
        url += "?" + urllib.parse.urlencode(query)
    req = urllib.request.Request(url, method=method)
    req.add_header("PRIVATE-TOKEN", token)
    if data is not None:
        req.add_header("Content-Type", "application/json")
        req.data = json.dumps(data).encode("utf-8")
    try:
        with urllib.request.urlopen(req, timeout=30) as resp:
            body = resp.read().decode("utf-8")
            return json.loads(body) if body else None
    except urllib.error.HTTPError as e:
        detail = e.read().decode("utf-8", "replace")
        if e.code == 401:
            raise RuntimeError(
                f"GitLab API 401（令牌被拒）：请检查 GITLAB_TOKEN 是否复制完整（glpat- 开头）、"
                f"是否勾了 api scope、是否已过期。可用此命令自查：\n"
                f"  curl -s -H \"PRIVATE-TOKEN: $GITLAB_TOKEN\" https://{HOST}/api/v4/user"
            ) from e
        raise RuntimeError(f"GitLab API {e.code} {method} {path}: {detail}") from e


def require_token():
    token = os.environ.get("GITLAB_TOKEN") or os.environ.get("GLAB_TOKEN")
    if not token:
        sys.exit("缺少 GitLab 令牌（api scope），请任选其一：\n"
                 "  ① 推荐：写入 .local/gitlab.env（已 gitignore，一次配置长期生效），"
                 "格式一行：GITLAB_TOKEN=glpat-…\n"
                 "  ② 临时：export GITLAB_TOKEN=glpat-…")
    return token


def project_id(token):
    enc = urllib.parse.quote(PROJECT_PATH, safe="")
    return api(token, "GET", f"/projects/{enc}")["id"]


def ensure_labels(token, pid, names):
    for name in names:
        try:
            api(token, "POST", f"/projects/{pid}/labels",
                data={"name": name, "color": LABEL_COLORS.get(name, "#6666cc")})
        except RuntimeError as err:
            if " 409 " not in str(err):  # 409 = 已存在，忽略
                raise


# ---------- backlog.md 解析与改写 ----------

def default_backlog():
    return os.path.join(_repo_root(), "idd-vision", "backlog.md")


def read(path):
    with open(path, encoding="utf-8") as f:
        return f.read()


def write(path, text):
    with open(path, "w", encoding="utf-8") as f:
        f.write(text)


def split_row(line):
    return [c.strip() for c in line.strip().strip("|").split("|")]


def parse_entries(text):
    entries = []
    for line in text.splitlines():
        if not ROW_RE.match(line):
            continue
        cells = split_row(line)
        if len(cells) < 5 or cells[1] not in ("bug", "feature"):
            continue  # 跳过 issue 索引表等非条目行
        entries.append({
            "bk": cells[0], "type": cells[1], "content": cells[2],
            "status": cells[3], "proposer": cells[4],
            "owner": cells[5] if len(cells) > 5 else "",
            "labels": cells[6] if len(cells) > 6 else "", "line": line,
        })
    return entries


def find_entry(text, bk):
    for e in parse_entries(text):
        if e["bk"] == bk:
            return e
    return None


def parse_mapping(text):
    mapping = {}
    in_map = False
    for line in text.splitlines():
        if line.startswith("## "):
            in_map = line.startswith(MAP_HEADER)
            continue
        if in_map and ROW_RE.match(line):
            cells = split_row(line)
            if len(cells) >= 2 and cells[1].startswith("#"):
                mapping[cells[0]] = {
                    "iid": cells[1],
                    "last_note": int(cells[2]) if len(cells) >= 3 and cells[2].isdigit() else 0,
                }
    return mapping


def ensure_map_section(text):
    if MAP_HEADER in text:
        return text
    section = f"\n{MAP_HEADER}\n\n| 编号 | issue | 最近同步评论 |\n|---|---|---|\n\n"
    return text.replace(f"\n{LOG_HEADER}", f"{section}\n{LOG_HEADER}", 1)


def add_mapping_row(text, bk, iid):
    text = ensure_map_section(text)
    lines = text.splitlines()
    in_map = False
    for i, line in enumerate(lines):
        if line.startswith("## "):
            in_map = line.startswith(MAP_HEADER)
            continue
        if in_map and line.startswith("|---"):
            lines.insert(i + 1, f"| {bk} | #{iid} | 0 |")
            break
    return "\n".join(lines) + "\n"


def update_mapping(text, bk, iid, last_note):
    lines = text.splitlines()
    in_map = False
    for i, line in enumerate(lines):
        if line.startswith("## "):
            in_map = line.startswith(MAP_HEADER)
            continue
        if in_map and ROW_RE.match(line):
            cells = split_row(line)
            if cells and cells[0] == bk:
                lines[i] = f"| {bk} | {iid} | {last_note} |"
                break
    return "\n".join(lines) + "\n"


def update_entry_row(text, bk, status=None, owner=None):
    lines = text.splitlines()
    for i, line in enumerate(lines):
        if not ROW_RE.match(line):
            continue
        cells = split_row(line)
        if len(cells) < 5 or cells[0] != bk or cells[1] not in ("bug", "feature"):
            continue
        while len(cells) < 6:
            cells.append("")
        if status:
            cells[3] = status
        if owner:
            cells[5] = owner
        lines[i] = "| " + " | ".join(cells) + " |"
        break
    return "\n".join(lines) + "\n"


def append_log(text, new_lines):
    lines = text.splitlines()
    for i, line in enumerate(lines):
        if line.strip() == LOG_HEADER:
            j = i + 1
            while j < len(lines) and not lines[j].startswith("## "):
                j += 1
            while j > i + 1 and not lines[j - 1].strip():
                j -= 1
            lines[j:j] = new_lines
            return "\n".join(lines) + "\n"
    return "\n".join(lines + ["", LOG_HEADER, ""] + new_lines) + "\n"


# ---------- issue 标题 / 正文 ----------

def status_label(status):
    return re.sub(r"[（(].*?[)）]", "", status).strip()


def issue_title(e):
    t = f"[{e['bk']}][{e['type']}] {e['content']}"
    return t[:80] + "…" if len(t) > 80 else t


def issue_body(e):
    extra = f"**标签**：{e['labels']}\n" if e.get("labels") else ""
    return (f"**编号**：{e['bk']}\n**类型**：{e['type']}\n**状态**：{e['status']}\n"
            f"**提出人**：{e['proposer'] or '—'}\n**接管人**：{e['owner'] or '（未分配）'}\n{extra}\n"
            f"**内容**：{e['content']}\n\n---\n\n"
            f"由 `bin/backlog.py push` 自 `idd-vision/backlog.md` 创建；"
            f"backlog.md 为唯一事实源，状态变更请同步修改。")


def entry_labels(e):
    """条目标签 = 类型 + 状态 + 第 7 列自定义标签（去重保序）。"""
    raw = [e["type"], status_label(e["status"])] + [
        x for x in re.split(r"[，,、\s]+", e.get("labels") or "") if x]
    out, seen = [], set()
    for x in raw:
        if x not in seen:
            seen.add(x)
            out.append(x)
    return out


# ---------- 交互 ----------

def confirm(msg, auto_yes=False):
    if auto_yes:
        return True
    try:
        return input(f"{msg} [y/N] ").strip().lower() in ("y", "yes", "是")
    except EOFError:
        return False


# ---------- 子命令 ----------

def cmd_list(_args, backlog):
    entries = parse_entries(read(backlog))
    print(f"{backlog}：共 {len(entries)} 条")
    for e in entries:
        print(f"  {e['bk']:<7} {e['type']:<8} {e['status']:<8} "
              f"提出人={e['proposer'] or '—':<12} 接管人={e['owner'] or '—'}")
        print(f"          {e['content']}")


def cmd_push(args, backlog):
    text = read(backlog)
    entries = parse_entries(text)
    mapping = parse_mapping(text)
    todo = [e for e in entries if e["bk"] not in mapping]
    print(f"backlog 共 {len(entries)} 条；已映射 {len(mapping)} 条；本次将创建 {len(todo)} 个 issue。\n")
    for e in todo:
        print(f"  {e['bk']:<7} {'/'.join(entry_labels(e)):<16} {issue_title(e)}")
    if args.dry_run or not todo:
        print("\n（dry-run / 无待建条目，未发出任何请求）")
        return
    if not confirm(f"\n确认在 {HOST}/{PROJECT_PATH} 创建以上 {len(todo)} 个 issue？", args.yes):
        print("已取消，未创建任何 issue。")
        return
    token = require_token()
    pid = project_id(token)
    ensure_labels(token, pid,
                  {lab for e in todo for lab in entry_labels(e)})
    for e in todo:
        issue = api(token, "POST", f"/projects/{pid}/issues", data={
            "title": issue_title(e),
            "description": issue_body(e),
            "labels": ",".join(entry_labels(e)),
        })
        text = add_mapping_row(text, e["bk"], issue["iid"])
        write(backlog, text)  # 逐条写回，中断可续跑（已建的自动跳过）
        print(f"  ✓ {e['bk']} → issue #{issue['iid']}  {issue['web_url']}")
    print(f"\n完成：{len(todo)} 个 issue 已创建，映射已写回 {os.path.relpath(backlog)}。")


def cmd_pull(args, backlog):
    token = require_token()
    text = read(backlog)
    mapping = parse_mapping(text)
    if not mapping:
        print("尚无 issue 映射，请先执行 push。")
        return
    pid = project_id(token)
    today = date.today().isoformat()
    log_lines = []
    changed = False
    for bk, m in sorted(mapping.items()):
        iid = m["iid"].lstrip("#")
        issue = api(token, "GET", f"/projects/{pid}/issues/{iid}")
        entry = find_entry(text, bk)
        if issue["state"] == "closed" and entry and status_label(entry["status"]) != "已完成":
            text = update_entry_row(text, bk, status="已完成")
            log_lines.append(f"- {today} · {bk} · issue #{iid} 已关闭 → 状态改为已完成")
            changed = True
        if issue.get("assignees") and entry and not entry["owner"]:
            a = issue["assignees"][0]
            name = a.get("name") or a.get("username") or ""
            text = update_entry_row(text, bk, owner=name)
            log_lines.append(f"- {today} · {bk} · issue #{iid} 指派 {name} → 回填接管人")
            changed = True
        notes = api(token, "GET", f"/projects/{pid}/issues/{iid}/notes",
                    query={"per_page": 100, "sort": "asc"}) or []
        new_notes = [n for n in notes if not n.get("system") and n["id"] > m["last_note"]]
        for n in new_notes:
            author = (n.get("author") or {}).get("name", "?")
            body = (n.get("body") or "").strip()
            first = body.splitlines()[0] if body else "（空）"
            log_lines.append(f"- {today} · {bk} · issue #{iid} 评论 @{author}：{first}")
        if new_notes:
            text = update_mapping(text, bk, m["iid"], new_notes[-1]["id"])
            changed = True
    if not changed:
        print("GitLab 侧无状态/指派/评论变化，backlog.md 未改动。")
        return
    print("将写入 backlog.md 的变化：")
    for line in log_lines:
        print(f"  {line}")
    if not confirm(f"\n确认写回 {os.path.relpath(backlog)}？", args.yes):
        print("已取消，backlog.md 未改动。")
        return
    text = append_log(text, log_lines)
    write(backlog, text)
    print(f"完成：{len(log_lines)} 条记录已写入《处理记录》/表格。")


def cmd_label(args, backlog):
    text = read(backlog)
    mapping = parse_mapping(text)
    bks = [x.strip() for x in args.bks.split(",") if x.strip()]
    add = [x.strip() for x in args.labels.split(",") if x.strip()]
    if not bks or not add:
        sys.exit("用法：label BK-001,BK-002 标签1,标签2")
    missing = [bk for bk in bks if bk not in mapping]
    if missing:
        sys.exit(f"以下条目尚未映射 issue，请先 push：{'、'.join(missing)}")
    token = require_token()
    pid = project_id(token)
    plan = []
    for bk in bks:
        iid = mapping[bk]["iid"].lstrip("#")
        issue = api(token, "GET", f"/projects/{pid}/issues/{iid}")
        current = [l for l in (issue.get("labels") or []) if isinstance(l, str)]
        merged = current + [x for x in add if x not in current]
        plan.append((bk, iid, current, merged))
    print(f"将给 {len(plan)} 个 issue 增补标签（并集，已有标签保留）：\n")
    for bk, iid, current, merged in plan:
        print(f"  {bk} → #{iid}：{','.join(current) or '（无）'} + {','.join(add)} ⇒ {','.join(merged)}")
    if args.dry_run:
        print("\n（dry-run，未发出任何请求）")
        return
    if not confirm(f"\n确认更新以上 {len(plan)} 个 issue 的标签？", args.yes):
        print("已取消，标签未改动。")
        return
    ensure_labels(token, pid, set(add))
    for bk, iid, _cur, merged in plan:
        api(token, "PUT", f"/projects/{pid}/issues/{iid}", data={"labels": ",".join(merged)})
        print(f"  ✓ {bk} → #{iid} 标签已更新")
    print("\n完成。backlog.md 的「标签」列请手工同步（SSOT）。")


def main():
    p = argparse.ArgumentParser(description="backlog.md ↔ GitLab issue 同步工具")
    sub = p.add_subparsers(dest="cmd", required=True)
    sub.add_parser("list", help="解析并打印 backlog 条目")
    sp = sub.add_parser("push", help="未映射条目 → 创建 GitLab issue")
    sp.add_argument("--dry-run", action="store_true", help="只预览不提交")
    sp.add_argument("--yes", action="store_true", help="跳过确认（慎用）")
    pl = sub.add_parser("pull", help="接收 issue 状态/指派/评论 → 回写 backlog.md")
    pl.add_argument("--yes", action="store_true", help="跳过确认（慎用）")
    lb = sub.add_parser("label", help="给已映射 issue 增补标签（并集）")
    lb.add_argument("bks", help="BK-001,BK-002 或 all（backlog 表中全部已映射条目）")
    lb.add_argument("labels", help="标签1,标签2")
    lb.add_argument("--dry-run", action="store_true", help="只预览不提交")
    lb.add_argument("--yes", action="store_true", help="跳过确认（慎用）")
    a = p.parse_args()

    backlog = os.path.abspath(os.environ.get("IDD_BACKLOG") or default_backlog())
    if not os.path.exists(backlog):
        sys.exit(f"找不到 {backlog}")
    if a.cmd == "label" and a.bks.strip().lower() == "all":
        a.bks = ",".join(parse_mapping(read(backlog)).keys())
    {"list": cmd_list, "push": cmd_push, "pull": cmd_pull,
     "label": cmd_label}[a.cmd](a, backlog)


if __name__ == "__main__":
    main()
