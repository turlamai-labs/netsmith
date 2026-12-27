# Netsmith agent contract

## 家族设计（必读入口）

- 设计/UI 任务先加载 `tlai-product`，必读 `references/policy.md` 与 `references/design-standard.md`（理念、决策规则、UI 验收）。技能缺失时读取 ZCode 真源：macOS/Linux `~/Sync/ZCode/skills/tlai-product/`；Windows `D:/ZCode/skills/tlai-product/`。无法读取须报告规范未核验，不凭记忆跳过。
- 家族规范管共性；本仓现有设计、行为与 token 真源管具体值和产品差异。例外记回原契约，不复制家族规则或新增数值表；已有界面按下一次相关切片渐进对齐。
- 改界面先改原型、落账后实现；按家族 UI 清单与本仓当前技术线的既有门禁验收，原型对照和真实交互证据都要保留；对外宣传使用验收后的实物截图。

Agent-native network debugging workbench, glaze line. File servers,
TCP/UDP endpoints, host network tools and packet capture. Local by design.

Start with `raco glaze inspect --json`; run `raco glaze schema check --json`
before merging an API change.

## 实现路由（agent 按任务读真源）

- 产品定位、选线、分期与待实测项 = `docs/PRODUCT.md`（立项决策真源）。
- 引擎真源 = `shared/engine/`；用例表 = `shared/engine/ops.rkt`（每条用例：输入、输出 JSON、权限）；API 契约 = `glaze-schema.json`（改动前跑 schema check）。
- 实现界面以 `design/prototype/index.html` 为准：对照 HTML/CSS 与实物截图验收，不依赖散文复述。
- Token/几何值真源 = `design/prototype/shared.css`；`design/DESIGN.md` 只记语义名、用途与决策。
- 改界面先改原型再改代码（tlai-product）；动共享层（design/、shared/）先 issue 声明，同 commit 落契约。
- CLI 与 MCP 都只是用例表的适配层，不单独持有逻辑：新增能力先在 `ops.rkt` 登记用例，再接适配层与界面。

## Verification floor

- `raco test shared/engine/ app/cli.rkt` — 引擎单测与 CLI 契约（确定性 JSON、退出码不撒谎）。
- `raco glaze schema check --json` — API 变更零破坏。
- `raco make main.rkt verify.rkt` — 入口可编译。
- 界面文案经 `api/i18n/strings` 取自 `shared/i18n/`（中英同源），两表同 PR 维护。

## 常用命令

```bash
raco pkg install --auto --no-docs --skip-installed \
  git+https://github.com/turlamai-labs/glaze.git#3d350ca17b7239ed85d0def7bf1f169fabc5ec1a
raco pkg install --auto --no-docs --skip-installed crypto
raco make main.rkt
raco test shared/engine/ app/cli.rkt
raco glaze schema check --json
bash scripts/check-release-version.sh
racket verify.rkt                         # 真实 WebView 验收（首跑扫描 + 占位页截图）
racket design/prototype/capture.rkt <dir> # 原型四页 × 亮暗截图
racket scripts/make-icon.rkt              # 由与 icon.svg 同源几何渲染 assets/icon-512.png
```

## Release and update discipline

- 版本同值：仓库根 `VERSION` + `shared/engine/main.rkt` 的 `app-version` + `CHANGELOG.md` 顶部段；`bash scripts/check-release-version.sh`（tag 传参时校验 tag）进 CI 常跑。发布 = 同值 + annotated tag `v*`，轻量 tag 被 validate 拒绝。
- 更新 feed 是 Ed25519 签名的 `update-manifest.json`（release 资产，`releases/latest/download/`），公钥嵌在 `shared/engine/updater.rkt`、私钥只在 CI secret 与密钥正本 `[netsmith]` 节——缺签名密钥 release.yml 拒绝发版（fail-closed）；永不发未签名 feed。私钥散件即到即收，本地不留副本。
- 发版前置门禁（首个 tag 前逐项销）：`raco glaze verify` 脚本已就位（`verify.rkt`）、声明平台实装冒烟。骨架期不 tag。
- 应用图标：`assets/icon.svg` 是手写源，`assets/icon-512.png` 由 `scripts/make-icon.rkt` 渲染（纯 Racket 光栅化，不用 racket/draw），改图标两处同步。

## Domain rules

- 示例数据一律合成（synthetic），零公司/项目信息进仓；测试不访问外网，只打回环地址。
- 平台能力如实声明：未实测的系统接口不写进支持矩阵，矩阵只由实测证据扩行。
- 需要管理员权限的用例在用例表标明权限；未提权时返回结构化错误，不静默失败。
- 失败有据：agent 面输出确定性 JSON，错误带稳定键位（中英同源本地化）。
- 说明文案是产品核心资产，不是注释：教学级质量，中英同源（i18n 键稳定）。

## 组合定位（Portfolio placement）

质量优先的非收费开发项目（组合真源 `PORTFOLIO.md`）。家族分工：Patchbay 管终端会话，Canal/Vernier/Crucible 管车载协议，Netsmith 管本机 IP 网络工具。与 Patchbay 的协作经各自 CLI/MCP，不在进程内耦合。

## Documentation languages

Public default documentation is English; maintain complete Chinese user paths in `*.zh-CN.md`, with reciprocal links. API/protocol identifiers and commands remain unchanged.
