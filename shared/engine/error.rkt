#lang racket/base

;; Engine errors: a stable key (localized at the boundary) plus the raw
;; cause in `data`. Every use case raises this; adapters (CLI, MCP, routes)
;; turn it into {ok:false, error, detail} with an exit code that never
;; lies.

(require racket/format)

(provide exn:fail:netsmith?
         exn:fail:netsmith-key
         exn:fail:netsmith-data
         raise-netsmith-error)

(struct exn:fail:netsmith exn:fail (key data) #:transparent)

;; key   — stable identifier the string tables localize (e.g. 'err-ports)
;; data  — jsexpr detail: the offending value, the parameter name, ...
(define (raise-netsmith-error key #:detail [detail #f])
  (raise (exn:fail:netsmith (format "netsmith: ~a" key)
                            (current-continuation-marks)
                            key
                            detail)))
