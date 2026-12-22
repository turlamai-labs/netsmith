# Contributing to Netsmith

Netsmith follows the TurLamAI family workflow:

- **Interface changes start in the prototype.** `design/prototype/` is the
  UI truth source; production UI and engine API land after the prototype
  is accepted (`design/DESIGN.md` records the contract).
- **Capabilities are use cases first.** Register the use case in
  `shared/engine/ops.rkt` (inputs, output JSON, permission) before wiring
  the CLI, the MCP server or the UI. The adapters hold no logic.
- **API changes are schema-checked.** Run `raco glaze schema check --json`
  before merging any change to `shared/engine/`.
- **Verification floor.** `raco test shared/engine/ app/cli.rkt` and
  `bash scripts/check-release-version.sh` must pass; CI runs both on
  every push and pull request.
- **Loopback only in tests.** Every test talks to 127.0.0.1; no test
  reaches the public network.
- **Bilingual docs.** Public default is English; complete Chinese paths
  live in `*.zh-CN.md` with reciprocal links.

License: AGPL-3.0. By contributing you agree your contributions are
licensed under it.
