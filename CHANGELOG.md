# Changelog

All notable changes to Netsmith are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); versions are
semver. The signed update feed (update-manifest.json) is produced from
this file's release section.

## [0.1.0]

Unreleased project skeleton — established at project initiation.

### Added

- Product decision record (`docs/PRODUCT.md`): positioning, family
  boundaries, declared platforms, technology line, trade-offs and phases.
- Use-case table in the engine (`shared/engine/ops.rkt`) with the CLI as
  its adapter: `ops` lists the table, `scan` runs a TCP connect scan with
  bounded concurrency and a per-port timeout. Deterministic JSON, exit
  codes that never lie.
- Glaze desktop entry, API contract (`glaze-schema.json`) and the
  workbench prototype in `design/prototype/`.
- Release pipeline: version consistency gate, three-platform packaging,
  SHA256SUMS and an Ed25519-signed update feed (fail-closed without the
  signing secret).
