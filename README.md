# Netsmith

**English** · [简体中文](README.zh-CN.md)

An agent-native network debugging workbench for macOS, Windows and Linux.

[![CI](https://github.com/turlamai/netsmith/actions/workflows/ci.yml/badge.svg)](https://github.com/turlamai/netsmith/actions/workflows/ci.yml) [![License: AGPL-3.0](https://img.shields.io/badge/license-AGPL--3.0-blue)](LICENSE)

Netsmith is the toolbox you reach for when a device is on the other end of a
network cable: file servers (TFTP, FTP) the device can pull from, TCP/UDP
endpoints for sending and watching bytes, host network tools (interfaces,
addresses, port tables, port scanning) and packet capture. Every action is
also a use case the same Racket engine exposes to scripts and coding agents
through a deterministic CLI and an MCP server.

**Human-first. Agent-native. Local by design.**

## Status

Development preview — project skeleton. The engine registers its use-case
table and the first use case (TCP port scanning) is live with a CLI face
and contract tests. File servers, endpoints, host network tools and capture
land with the phases in `docs/PRODUCT.md`. No installers are published yet.

## Install

No release assets are published yet. Build and run from source:

```bash
git clone https://github.com/turlamai/netsmith.git
cd netsmith
raco pkg install --auto --no-docs --skip-installed \
  git+https://github.com/turlamai/glaze.git#3d350ca17b7239ed85d0def7bf1f169fabc5ec1a
raco pkg install --auto --no-docs --skip-installed crypto
raco make main.rkt
racket main.rkt
```

## Agent surface

The CLI is a thin adapter over the engine's use-case table: JSON on
`--json`, exit codes that never lie (0 ok · 2 usage · 3 engine error).

```bash
racket app/cli.rkt scan --host 127.0.0.1 --ports 22,80,443 --json
racket app/cli.rkt ops --json          # the use-case table: inputs, outputs, permissions
```

## Documentation

- User documentation (install, first scenario, tools, CLI, permissions, troubleshooting): [netsmith.jrtx.site/docs](https://netsmith.jrtx.site/docs/)
- Product decisions (scope, platforms, phases): [docs/PRODUCT.md](docs/PRODUCT.md)
- Design contract and prototype: [design/DESIGN.md](design/DESIGN.md)
- Agent contract: [AGENTS.md](AGENTS.md)

## License

[AGPL-3.0](LICENSE) — the source stays open and copyleft.
