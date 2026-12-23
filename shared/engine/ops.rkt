#lang racket/base

;; The use-case table — the one place a capability is declared.
;;
;; Every use case records its name, the permission it needs, its input
;; structure, its output JSON and the procedure that runs it. The CLI,
;; the MCP server and the desktop routes are thin adapters over this
;; table: they parse arguments, call `run-op` and present the result. No
;; adapter holds business logic (family policy: 核心能力可被 agent 调用).
;;
;; Permissions:
;;   read        — queries and scans; no privilege
;;   serve       — binds a listening socket (TFTP, FTP, TCP/UDP endpoints)
;;   privileged  — changes host network state or uses raw sockets /
;;                 capture; fails with err-privilege when unprivileged

(require json
         racket/format
         racket/list
         racket/string
         "../i18n/en.rkt"
         (prefix-in zh: "../i18n/zh.rkt")
         "error.rkt"
         "netcheck.rkt"
         "scan.rkt")

(provide (struct-out op)
         (struct-out arg-spec)
         operations
         register-op!
         op-describe
         op-describe-all
         run-op
         format-arg
         localize)

(struct arg-spec (name type required default description) #:transparent)
(struct op (name permission summary params run output) #:transparent)

(define operations (make-hash))

(define (register-op! o)
  (hash-set! operations (op-name o) o))

(define (localize lang key)
  (define table (if (equal? lang "zh") zh:strings strings))
  (hash-ref table key (hash-ref strings key (symbol->string key))))

;; ---- scan ---------------------------------------------------------------

(register-op!
 (op 'scan
     'read
     'op-scan
     (list (arg-spec "host" "string" #t #f 'param-scan-host)
           (arg-spec "ports" "string" #t #f 'param-scan-ports)
           (arg-spec "timeout-ms" "int" #f "400" 'param-scan-timeout-ms)
           (arg-spec "concurrency" "int" #f "64" 'param-scan-concurrency))
     (lambda (args)
       (define ports (parse-ports (hash-ref args "ports")))
       (define timeout-ms (hash-ref args "timeout-ms"))
       (define concurrency (hash-ref args "concurrency"))
       (define started (current-inexact-milliseconds))
       (define rows (scan-host (hash-ref args "host") ports
                               #:timeout-ms timeout-ms
                               #:concurrency concurrency))
       (define (tally state)
         (length (filter (lambda (r) (string=? (hash-ref r 'state) state)) rows)))
       (hasheq 'schema "netsmith.scan/1"
               'ok #t
               'host (hash-ref args "host")
               'timeoutMs timeout-ms
               'concurrency concurrency
               'total (length rows)
               'open (tally "open")
               'closed (tally "closed")
               'filtered (tally "filtered")
               'durationMs (inexact->exact
                            (round (- (current-inexact-milliseconds) started)))
               'ports rows))
     "netsmith.scan/1: {schema, ok, host, timeoutMs, concurrency, total, open, closed, filtered, durationMs, ports:[{port, state}]}"))

;; ---- port check -----------------------------------------------------------
;; The pre-flight for every service and endpoint: can this port be bound?
;; The answer is proven by a bind attempt, never by a guess, and no
;; process is named — a failed bind does not say who holds the port.

(define (coerce-proto text)
  (define p (string-downcase (string-trim text)))
  (unless (member p '("tcp" "udp"))
    (raise-netsmith-error 'err-arg #:detail "proto"))
  (string->symbol p))

(register-op!
 (op 'port-check
     'read
     'op-port-check
     (list (arg-spec "port" "int" #t #f 'param-port-check-port)
           (arg-spec "proto" "string" #f "tcp" 'param-port-check-proto))
     (lambda (args)
       (define port (hash-ref args "port"))
       (define proto (coerce-proto (hash-ref args "proto")))
       (define in-use (port-in-use? port proto))
       (hasheq 'schema "netsmith.port-check/1"
               'ok #t
               'port port
               'proto (symbol->string proto)
               'inUse in-use
               'suggested (and in-use (suggest-free-port port proto))))
     "netsmith.port-check/1: {schema, ok, port, proto, inUse, suggested}"))

(register-op!
 (op 'capture-stack-check
     'read
     'op-capture-stack-check
     '()
     (lambda (_args)
       (hasheq 'schema "netsmith.capture-stack/1"
               'ok #t
               'present (capture-stack-present?)
               'expected (case (system-type 'os)
                           [(windows) "Npcap"]
                           [else "libpcap"])))
     "netsmith.capture-stack/1: {schema, ok, present, expected}"))

;; ---- table faces ---------------------------------------------------------

;; One row of the table as jsexpr, for `ops --json` and the MCP tool list.
(define (op-describe lang o)
  (hasheq 'name (symbol->string (op-name o))
          'permission (symbol->string (op-permission o))
          'summary (localize lang (op-summary o))
          'output (op-output o)
          'params (for/list ([p (in-list (op-params o))])
                    (hasheq 'name (arg-spec-name p)
                            'type (arg-spec-type p)
                            'required (and (arg-spec-required p) #t)
                            'default (arg-spec-default p)
                            'description (localize lang (arg-spec-description p))))))

(define (op-describe-all lang)
  (for/list ([name (in-list (sort (hash-keys operations) symbol<?))])
    (op-describe lang (hash-ref operations name))))

;; ---- argument checking and dispatch ---------------------------------------

;; Coerce strings (CLI/MCP argv) to the declared types. A missing required
;; argument or a type mismatch is an argument error, never a crash.
(define (coerce-args o raw)
  (define (as-int text name)
    (define n (string->number text))
    (unless (and (exact-integer? n) (not (negative? n)))
      (raise-netsmith-error 'err-arg #:detail name))
    n)
  (for/hash ([p (in-list (op-params o))])
    (define name (arg-spec-name p))
    (define int? (string=? (arg-spec-type p) "int"))
    (define given (hash-ref raw name #f))
    (cond
      [(not given)
       (if (arg-spec-required p)
           (raise-netsmith-error 'err-missing-arg #:detail name)
           (values name (if int?
                            (as-int (arg-spec-default p) name)
                            (arg-spec-default p))))]
      [int? (values name (as-int given name))]
      [else (values name given)])))

;; Run a use case with raw string arguments. Returns (cons exit-code jsexpr):
;;   0 ok · 3 engine error (argument, permission or runtime).
;; Keys are localized through the string tables; the raw detail rides along.
(define (run-op name raw-args #:lang [lang "en"])
  (with-handlers ([exn:fail:netsmith?
                   (lambda (e)
                     (cons 3
                           (hasheq 'schema "netsmith.error/1"
                                   'ok #f
                                   'op (symbol->string name)
                                   'error (symbol->string (exn:fail:netsmith-key e))
                                   'message (format-arg lang (exn:fail:netsmith-key e)
                                                       (exn:fail:netsmith-data e))
                                   'detail (exn:fail:netsmith-data e))))])
    (define o (hash-ref operations name #f))
    (unless o
      (raise-netsmith-error 'err-unknown-op #:detail (symbol->string name)))
    (define args (coerce-args o raw-args))
    (cons 0 ((op-run o) args))))

;; Error messages may take the detail as a format argument (~a). A list
;; detail supplies one argument per element (err-port-in-use names the
;; port and the suggested alternative).
(define (format-arg lang key detail)
  (define text (localize lang key))
  (define args (if (list? detail) detail (list detail)))
  (if (regexp-match? #rx"~a" text)
      (apply format text (map (lambda (d) (if d d "")) args))
      text))
