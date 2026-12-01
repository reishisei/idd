---
card_id: 017-dist-profile
mode: idd
split_review: ask
depends_on: []
budget:
  max_retry: 3
  max_minutes: 90
  declared_minutes: 60
  max_ask: 3
write_whitelist:
  - "scripts/factory/build-dist.sh"
  - "scripts/factory/generate-version-artifacts.py"
  - "tests/factory/build-dist-profile/"
test_commands:
  - "bash tests/factory/build-dist-profile/run.sh"
---

# 意图卡 · 017-dist-profile

## 1 · 目标（Goal）

把 `scripts/factory/build-dist.sh` 从「只读一份 `src/factory/templates/config/factory-profile.default.yaml`、只写 `dist/default`」改成「按调用方指定的 profile 构建」，产物内容与产物落点都由入参决定：

- 新增 3 个参数：`--profile <id>`（未给时等价 `default`）、`--profile-file <path>`、`--dry-run`；`--help` 输出列出这 3 个参数。
- 产物根二选一：显式设置 `DIST_ROOT` 时该目录即最终产物根（与现状语义一致）；未设置时为 `<仓库根>/dist/<profile_id>`，其中 `default` 对应现有的 `dist/default`。
- 产物内容由 profile 的三个清单字段决定：`host_target` 决定展开哪个宿主目录；`host_skills` 与 `core_skills` 决定所选宿主 skills 目录下的 skill 集合；`bridge_extension_bundles` 决定扩展包集合。
- 产物内 profile 固定落为 `config/factory-profile.default.yaml`，且 `config/` 下只有这 1 份 profile。
- `.manifest.json` 增加 `profile_id` 字段。
- `--dry-run` 打印 3 行解析结果且零写盘；入参错误 exit 2；profile 引用与实际目录不一致时在写盘前 exit 1。

三个参数各自的可观察效果由 AC-1、AC-2、AC-3 承接；产物落点与 profile 落位由 AC-1、AC-4 承接；元数据由 AC-6 承接。

## 2 · 约束（Constraints）

- **兼容与环境**：bash 3.2 兼容（本机 macOS 自带 3.2.57 可实跑）；不使用 mapfile 与关联数组；多字节字符紧邻变量时用 `${var}` 界定；`rsync` 存在走 `-a`、缺失走 `cp -R`（沿用现状 `_copy_tree`）；现状 macOS 口径的 `sed -i ''` 清洗不在本卡改动。
- **依赖边界**：零外部依赖，只允许 bash / sed / awk / grep / cp / rsync（可选）/ python3；不引入 yq 与 jq；profile 解析沿用纯 bash 的 `parse_yaml_list`，它不认内联 `[]`，故 fixture 一律写块状列表。
- **读写边界**：只读 4 类源——所选 profile 文件（`src/factory/templates/config/factory-profile.<id>.yaml` 或 `--profile-file` 指向的文件）、`src/meta/amf/`、`src/meta/factory/speckit-extensions/`、实际使用的 skill 与扩展包目录（含 Meta 仓点号起首的协议目录）；只写 `DIST_ROOT` 这 1 个目录；`--dry-run` 零写盘；不写 `idd-poc/`；本卡不修改 `dist/` 下既有文件，构建验证一律落在沙盒 `DIST_ROOT`。
- **错误输出契约**：用法与入参错误（未知参数、`--profile` 与 `--profile-file` 同给、profile 文件缺失、`profile_id` 或 `host_target` 取值非法）→ stdout 0 行、stderr 恰 1 行、exit 2；profile 引用与实际目录不一致（`bridge_extension_bundles` 或 skills 缺失）→ 写盘前 stdout 0 行、stderr 恰 1 行且含缺失名称与该 profile 的绝对路径、exit 1；成功 → exit 0，stdout 末行 `build-dist: 完成 → <DIST_ROOT>`，stderr 允许出现 `build-dist: WARN` 行。
- **凭据与越界**：不读不写凭据、令牌、环境密钥，不联网；写权限按白名单收敛到 3 条；白名单外缺陷只上浮不就地修，已发现 2 处——profile 头注释引用的 `contracts/factory-profile.schema.json` 在仓内不存在；`src/factory/templates/.scripts/factory_init.sh` 读取的 `tests/contract/validate-factory-profile.sh` 实际位于 `tests/shared/contract/`。
- **C1 参数**：`--profile <id>` 取 `<仓库根>/src/factory/templates/config/factory-profile.<id>.yaml`；`--profile-file <path>` 直接取该文件；两者互斥，同给即按错误输出契约 exit 2；未给任何 profile 参数时等价 `--profile default`。
- **C2 产物根**（本卡落定，待人确认，见起草说明）：`DIST_ROOT` 显式设置 → 该目录即最终产物根；未设置 → `<仓库根>/dist/<profile_id>`；`profile_id` 取 profile 文件的 `profile_id:` 行，须匹配 `^[a-z0-9][a-z0-9-]*$`。
- **C3 dry-run**：只解析不写盘，exit 0，stdout 恰 3 行且顺序固定为 `profile=<绝对路径>`、`profile_id=<id>`、`dist_root=<绝对路径>`，stderr 0 行。
- **C4 内容裁剪**：`host_target` 合法值为 `cursor`、`claude_code`、`trae`、`agents`、`auto`（`auto` = 4 宿主全展开），其他值按错误输出契约 exit 2，不再静默走 4 宿主全展开；`host_skills` 与 `core_skills` 取并集后逐项部署到所选宿主的 skills 目录，`amf-*` 取 `src/meta/amf/<skill>`、其余取 `<宿主部署目录>/skills/<skill>`；`bridge_extension_bundles` 逐项取 Meta 仓扩展包目录。
- **C5 产物内 profile**：构建收尾把所选 profile 原文写到 `$DIST_ROOT/config/factory-profile.default.yaml`，并删除 `$DIST_ROOT/config/` 下其余 `factory-profile.*.yaml`；因此安装器零改动，本卡不动 `.scripts/`。
- **C6 前置校验（不留半成品）**：profile 解析、`profile_id` 与 `host_target` 取值校验、`bridge_extension_bundles` 与 skills 存在性校验，全部在首次写盘前完成；任一失败 exit 1 且产物根零新增。
- **C7 manifest**：`generate-version-artifacts.py` 新增 `--profile-id` 入参，`.manifest.json` 增 `profile_id` 字段，值为 profile 文件的 `profile_id:`；其余字段与 CHANGELOG 生成逻辑不变。
- **不做**：不改 `verify-dist.sh` 的 profile 对账、不改安装器、不改 profile 字段语义、不把插件式产物改造成「项目本体 / 中心仓」形态（见起草说明 non_goals）。
- **自检（D3）**：6 条验收标准均答得出怎么验收——AC-1、AC-2 用 `--dry-run`、`--help` 与错误入参断言 exit code 与 stdout 字面；AC-3 至 AC-6 用 fixture profile 实跑 1 次构建到 `mktemp -d` 目录后断言目录集合、profile 落位与 manifest 字段。

## 3 · 验收标准（Acceptance Criteria）

| 编号 | 标准 | 验收方式 | 判据来源 | 反例 | 断言覆盖 |
|---|---|---|---|---|---|
| AC-1 | 解析与 dry-run 零写盘，共 3 组断言：① `bash scripts/factory/build-dist.sh --dry-run` 在仓库根、未设 `DIST_ROOT` 时 exit 0、stderr 0 行、stdout 恰 3 行且依次为 `profile=<仓库根>/src/factory/templates/config/factory-profile.default.yaml`、`profile_id=default`、`dist_root=<仓库根>/dist/default`；② `bash scripts/factory/build-dist.sh --profile-file tests/factory/build-dist-profile/fixtures/factory-profile.mini-cursor.yaml --dry-run` 输出 `profile_id=mini-cursor`、`dist_root=<仓库根>/dist/mini-cursor`，且运行前后 `<仓库根>/dist/mini-cursor` 均不存在；③ `bash scripts/factory/build-dist.sh --help` exit 0、stderr 0 行、stdout 含 `--profile`、`--profile-file`、`--dry-run` 三个字面 | test: TD-001 | 卡内：§2 C1、C2、C3；§1 第 1、2、6 条 | 反例 4 类：`dist_root` 打印为 `dist` 或带尾斜杠；stdout 多于 3 行或次序颠倒；dry-run 后 `dist/mini-cursor` 被创建；`--help` 未列出 3 个参数 | 断言: exit=0; stderr 0 行; stdout 恰 3 行且含 profile=/profile_id=default/dist_root=…; --help 含 --profile、--profile-file、--dry-run |
| AC-2 | 三类入参错误统一 exit 2、stdout 0 行、stderr 恰 1 行：`--profile corpus`（对应文件不存在）stderr 含 `factory-profile.corpus.yaml`；`--bogus` stderr 含 `--bogus`；`--profile default --profile-file <fixture>` stderr 含 `--profile-file`；三次运行后 `<仓库根>/dist/corpus` 不存在，且 `git status --porcelain dist/` 与运行前逐行相同 | test: TD-002 | 卡内：§2 C1、C2；§2 错误输出契约 | 反例 4 类：exit 0 或 exit 1；错误写到 stdout；stderr 只写「错误」而不回显参数名或文件名；运行后新建了 `dist/corpus` | 断言: exit=2; stdout 0 行; stderr 恰 1 行含参数名或文件名; dist/corpus 不存在; git status --porcelain dist/ 逐行相同 |
| AC-3 | fixture `tests/factory/build-dist-profile/fixtures/factory-profile.mini-cursor.yaml`（`profile_id: mini-cursor`、`host_target: cursor`、`host_skills` 仅 `amf-help`、`core_skills` 仅 `speckit-specify`、`bridge_extension_bundles` 仅 `constitution-ext`）以 `DIST_ROOT=<mktemp 目录>` 实跑：exit 0 且 stdout 末行为 `build-dist: 完成 → <mktemp 目录>`；`<DIST_ROOT>/.cursor/skills` 下目录集合恰为 6 个，即 `amf-help`、`speckit-specify`、`speckit-ext-brainstorm`、`speckit-ext-gsd-map`、`speckit-ext-superclaude-specify`、`speckit-ext-superpowers-dispatching`；`speckit-plan` 与 `amf-gitlab` 两个目录不存在；`<DIST_ROOT>/.claude`、`<DIST_ROOT>/.trae`、`<DIST_ROOT>/.agents` 三目录均不存在；`<DIST_ROOT>` 下协议目录（点号起首的 specify 目录）的 extensions 下 `constitution-ext` 存在 | test: TD-003 | 卡内：§2 C2、C4；§1 第 2、3 条 | 反例 4 类：4 个宿主目录同时出现（`host_target` 未生效）；清单外 skill 出现（未按清单裁剪）；`speckit-specify` 缺失（`core_skills` 未参与并集）；`.claude` 存在 | 断言: exit=0; 末行为 build-dist: 完成; .cursor/skills 恰 6 目录; speckit-plan 与 amf-gitlab 不存在; .claude/.trae/.agents 不存在; extensions 下 constitution-ext 存在 |
| AC-4 | 复用 AC-3 的同一次构建产物：`<DIST_ROOT>/config/` 下匹配 `factory-profile.*.yaml` 的文件恰 1 个且名为 `factory-profile.default.yaml`；该文件 `profile_id:` 行值为 `mini-cursor`，`host_target:` 行值为 `cursor` | test: TD-004 | 卡内：§2 C5；§1 第 4 条 | 反例 3 类：同时存在 `factory-profile.default.yaml` 与 `factory-profile.mini-cursor.yaml` 两份；`profile_id:` 仍为 `default`（未被所选 profile 覆盖）；`host_target:` 行丢失 | 断言: factory-profile.*.yaml 恰 1 个且名 default; profile_id=mini-cursor; host_target=cursor |
| AC-5 | 两份坏 profile 各以 `DIST_ROOT=<新的空 mktemp 目录>` 实跑：`factory-profile.bad-bundle.yaml`（`bridge_extension_bundles` 仅 `no-such-bundle-xyz`）与 `factory-profile.bad-skill.yaml`（`host_skills` 仅 `no-such-skill-xyz`）——两次均 exit 1、stdout 0 行、stderr 恰 1 行且同时含对应缺失名称与该 profile 的绝对路径；两次运行后各自 `<DIST_ROOT>` 下条目数为 0 | test: TD-005 | 卡内：§2 C6、C4；§2 错误输出契约 | 反例 4 类：exit 0 或 exit 2；先写盘再报错导致产物根有文件；stderr 不回显缺失名称；stderr 缺 profile 路径 | 断言: exit=1; stdout 0 行; stderr 恰 1 行含缺失名与该 profile 绝对路径; 各自 DIST_ROOT 条目数=0 |
| AC-6 | 复用 AC-3 的同一次构建产物：`<DIST_ROOT>/.manifest.json` 可被 `python3 -m json.tool` 解析通过，其 `profile_id` 字段值等于 `mini-cursor`，`managed_files` 为非空列表；`<DIST_ROOT>/CHANGELOG.md` 字节数大于 0 | test: TD-006 | 卡内：§2 C7；§1 第 5 条 | 反例 4 类：manifest 无 `profile_id` 键；`profile_id` 值仍为 `default`；manifest 不可解析；`CHANGELOG.md` 为 0 字节 | 断言: python3 -m json.tool 可解析; profile_id=mini-cursor; managed_files 非空; CHANGELOG.md 字节数>0 |

## 4 · 无法验收清单（Unverifiable）

（空）

理由：6 条标准全部可由 `bash tests/factory/build-dist-profile/run.sh` 机判——exit code、stdout/stderr 行数与字面、目录集合、文件存在性、manifest 字段。唯一不进入标准的是「这套定制维度是否就是人想要的中心仓形态」：它属需求充分性，不是「答不出怎么验收」，已登记到起草说明的 pending_decisions，未静默删除也未改标 semantic。