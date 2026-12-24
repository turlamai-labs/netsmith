#lang racket/base

;; English strings. Keys are stable identifiers; UI truth = design/prototype/.
;; Explanatory copy is a product asset, not a comment — keep it at teaching
;; quality and mirror every key in zh.rkt.

(provide strings)

(define strings
  (hasheq
   ;; ---- app ----
   'app-name "Netsmith"
   'lbl-theme "Switch light/dark appearance"
   'lbl-language "Switch language"
   'update-available "Version ~a is available."
   'update-uptodate "Netsmith is up to date."

   ;; ---- use cases ----
   'op-scan "Scan TCP ports on a host with a connect scan: open, closed or filtered per port."
   'param-scan-host "Host name or address"
   'param-scan-ports "Ports: 22,80,443 · 1-1024 · common"
   'param-scan-timeout-ms "Per-port timeout in milliseconds"
   'param-scan-concurrency "Attempts in flight at once"
   'op-port-check "Check whether a port can be bound (tcp or udp) before starting a service on it. Never names a process."
   'op-capture-stack-check "Report whether the packet capture stack (Npcap / libpcap) is present on this machine."
   'param-port-check-port "Port number to check"
   'param-port-check-proto "Protocol: tcp or udp"
   'op-settings-get "Read the persisted settings as the engine sees them, with one-time notices."
   'op-settings-set "Merge the given fields into the persisted settings file; fields not given keep their value."
   'param-settings-theme "Appearance: system, light or dark"
   'param-settings-language "Interface language: system, en or zh"
   'param-settings-update-channel "Update channel: stable or beta"
   'param-settings-diagnostics "Share diagnostics: true or false (off by default)"
   'param-settings-services "Service rows as JSON: [{id, kind, port, root, readOnly, running}]"
   'param-settings-endpoints "Endpoint rows as JSON: [{id, kind, mode, port, host, running}]"
   'op-diagnostics-export "Write a diagnostics bundle to a local JSON file so it can be inspected before anyone sends it. The engine only keeps a run log after \"Share diagnostics\" is turned on; the file never contains paths, file names, host addresses or captured traffic."
   'param-diagnostics-out "Path of the file to write (.json)"

   ;; ---- errors ----
   'err-diagnostics-write "The diagnostics file could not be written."
   'err-ports "This port list has an entry that cannot be read."
   'err-port-range "Port numbers run from 1 to 65535."
   'err-too-many-ports "One scan covers at most 65535 ports."
   'err-host "This host name could not be resolved."
   'err-arg "Argument ~a does not have the expected type."
   'err-missing-arg "Argument ~a is required."
   'err-unknown-op "There is no use case named ~a."
   'err-internal "The engine hit an unexpected failure."
   'err-port-in-use "Something is already listening on port ~a. Stop it, or use another port such as ~a."
   'err-permission "This step needs a permission Netsmith does not have (~a). On Windows, run Netsmith as administrator; on macOS or Linux, grant the permission to your user or run it with sudo."
   'err-capture-missing "Packet capture needs a capture stack that is not installed (~a). On Windows, install Npcap from npcap.com; on macOS and Linux, install libpcap (included with macOS; on Linux, the libpcap package from your distribution). Until then nothing is captured, and Netsmith will not pretend otherwise."
   'err-settings-write "The settings file could not be written."
   'err-usage "usage: netsmith <use-case> [--key value …] [--json]\n       netsmith ops [--json]"

   ;; ---- notices (shown once, in the status bar) ----
   'note-settings-corrupted "The settings file could not be read, so defaults are in use. Saving any setting replaces it."
   'note-services-stopped "Running when Netsmith last closed, now stopped: ~a"

   ;; ---- workbench shell ----
   'nav-servers "File servers"
   'nav-endpoints "Endpoints"
   'nav-ports "Ports"
   'nav-addresses "Addresses"
   'nav-scan "Scan"
   'lbl-host "Host"
   'lbl-ports "Ports"
   'lbl-timeout "Timeout ms"
   'lbl-concurrency "In flight"
   'btn-scan "Scan"
   'scan-idle "Enter a host to scan."
   'scan-running "Scanning ~a ports on ~a…"
   'scan-done "Scanned ~a ports on ~a in ~a ms: ~a open."
   'col-port "Port"
   'col-service "Service"
   'col-state "State"
   'tab-scan "Scan"
   'tab-local-ports "Local port table"
   'note-local-ports "The local port table arrives with the host network phase."
   'state-open "open"
   'state-closed "closed"
   'state-filtered "filtered"
   'summary-open "open"
   'summary-closed "closed"
   'summary-filtered "filtered"
   'summary-total "ports"
   'st-ready "Ready"
   'st-scan-done "Scan finished: ~a ports, ~a open, ~a ms"
   'note-planned "This tool lands with a later phase (docs/PRODUCT.md)."))
