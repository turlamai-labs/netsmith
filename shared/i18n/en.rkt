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

   ;; ---- errors ----
   'err-ports "This port list has an entry that cannot be read."
   'err-port-range "Port numbers run from 1 to 65535."
   'err-too-many-ports "One scan covers at most 65535 ports."
   'err-host "This host name could not be resolved."
   'err-arg "Argument ~a does not have the expected type."
   'err-missing-arg "Argument ~a is required."
   'err-unknown-op "There is no use case named ~a."
   'err-internal "The engine hit an unexpected failure."
   'err-usage "usage: netsmith <use-case> [--key value …] [--json]\n       netsmith ops [--json]"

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
