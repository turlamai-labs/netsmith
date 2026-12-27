# Netsmith

[English](README.md) · **简体中文**

面向 macOS、Windows 和 Linux 的 agent 原生网络调试工作台。

[![CI](https://github.com/turlamai-labs/netsmith/actions/workflows/ci.yml/badge.svg)](https://github.com/turlamai-labs/netsmith/actions/workflows/ci.yml) [![License: AGPL-3.0](https://img.shields.io/badge/license-AGPL--3.0-blue)](LICENSE)

设备接上网线之后要用到的工具都在这里：让设备拉文件的文件服务（TFTP、FTP），收发字节的 TCP/UDP 端点，主机网络工具（网卡、地址、端口表、端口扫描），以及报文捕获。每个动作同时也是同一个 Racket 引擎暴露给脚本和编码 agent 的用例，入口是一个输出确定 JSON 的 CLI 和一个 MCP 服务。

**人先用得上，agent 原生，本地优先。**

## 现状

开发预览——项目骨架。引擎已登记用例表，第一个用例（TCP 端口扫描）已可用，带 CLI 入口和契约测试。文件服务、端点、主机网络工具和报文捕获按 `docs/PRODUCT.md` 的分期推进。尚未发布安装包。

## 安装

还没有发布产物。从源码构建运行：

```bash
git clone https://github.com/turlamai-labs/netsmith.git
cd netsmith
raco pkg install --auto --no-docs --skip-installed \
  git+https://github.com/turlamai-labs/glaze.git#3d350ca17b7239ed85d0def7bf1f169fabc5ec1a
raco pkg install --auto --no-docs --skip-installed crypto
raco make main.rkt
racket main.rkt
```

## agent 入口

CLI 只是引擎用例表的薄适配层：加 `--json` 输出 JSON，退出码不说谎（0 成功 · 2 用法错误 · 3 引擎错误）。

```bash
racket app/cli.rkt scan --host 127.0.0.1 --ports 22,80,443 --json
racket app/cli.rkt ops --json          # 用例表：输入、输出、所需权限
```

## 诊断与隐私

Netsmith 默认不收集任何东西：联网只有更新检查和你自己发起的动作。“共享诊断信息”开关（默认关）也不会发送任何内容，它只是允许引擎在本机记一小段运行日志——哪个用例、什么时候、用了多久、退出码和错误码，不记参数。

想看这段日志，先导出到你指定的文件，看过再决定：

```bash
racket app/cli.rkt settings-set --diagnostics true
racket app/cli.rkt diagnostics-export --out ./netsmith-diagnostics.json
```

文件里有：应用版本、平台（操作系统、架构、Racket 版本）、捕获栈是否就位、通用设置（主题、语言、更新通道、诊断开关）、服务与端点的形状（类型、端口、是否只读、是否运行中）、一次性提示，以及打开诊断后的运行日志。

不会有：目录路径和文件名、服务根目录、端点主机、扫描过的主机和端口列表、捕获到的报文、任何凭据。诊断关着时日志为空，文件里会写明 `logRecorded: false`，不会把“没记”说成“没出事”。

## 文档

- 用户文档（安装、第一个场景、工具、CLI、权限、故障排查）：[netsmith.jrtx.site/docs](https://netsmith.jrtx.site/docs/)
- 产品决策（范围、平台、分期）：[docs/PRODUCT.md](docs/PRODUCT.md)
- 设计契约与原型：[design/DESIGN.md](design/DESIGN.md)
- agent 约定：[AGENTS.md](AGENTS.md)

## 许可证

[AGPL-3.0](LICENSE)——源码保持开放并采用著佐权许可。
