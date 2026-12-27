# Changelog

All notable changes to Netsmith are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); versions are
semver. The signed update feed (update-manifest.json) is produced from
this file's release section.

## [0.1.0]

Unreleased project skeleton — established at project initiation.

### Added

- Settings persist across restarts in one human- and agent-readable JSON
  file (`netsmith.settings/1`): theme, language, update channel, the
  diagnostics opt-in, and service and endpoint configurations. The new
  `settings-get` / `settings-set` use cases read and write the same file
  from the desktop, the CLI and the MCP face; the update check follows
  the persisted channel. A file that cannot be read falls back to
  defaults with a visible notice; services that were running when the
  app last closed are reported as stopped, never as still running.
- Diagnostics are opt-in and local (issue #9). With the `diagnostics`
  setting on, the engine keeps a bounded log of use-case runs (name,
  time, duration, exit code, error key — never the arguments). The new
  `diagnostics-export` use case writes a bundle to a path the user
  names so it can be inspected before anyone sends it; the bundle never
  contains paths, file names, hosts, scanned ports, traffic or
  credentials. README documents what it contains and what it never
  contains (English and Chinese).

### Fixed

- The window no longer repeats the product name: the title bar owns it,
  so the brand header and tagline inside the page are gone and the
  content area starts with the task.
- The page follows the system appearance (`color-scheme: light dark`
  with `light-dark()` tokens) instead of forcing a dark theme. A theme
  chosen in the sidebar is remembered and mirrored to the native title
  bar through the new `api/app/set-appearance` route, so the title bar
  and the content always agree.
- Browser defaults that made the window look like a web page are gone:
  arrow cursors on buttons and navigation, non-selectable UI chrome
  (tables, logs and inputs stay selectable), thin theme-matched
  scrollbars, button navigation instead of links.
- `verify.rkt` gates the shell: no brand header/tagline/link navigation
  in `public/index.html`, the stylesheet declares system-following
  colors, and a pinned theme reaches the shell setter.
- The sidebar language button now switches zh/en at runtime.

### Added

- Dedicated copy for the three common failures, in Chinese and English with stable keys: a port already in use (names the port and suggests a free one; never names a process it cannot prove), a missing permission (names the permission and how to obtain it on Windows vs macOS/Linux), and a missing capture stack (names Npcap / libpcap and where it comes from). The new port-check and capture-stack-check use cases give the desktop, CLI and MCP the same pre-flight checks.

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
