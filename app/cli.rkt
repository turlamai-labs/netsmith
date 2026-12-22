#lang racket/base

;; netsmith — the headless agent face: a thin adapter over the use-case
;; table (shared/engine/ops.rkt). It never requires glaze: the CLI runs
;; where no window can.
;;
;;   racket app/cli.rkt ops [--json] [--lang en|zh]
;;   racket app/cli.rkt <use-case> [--key value …] [--json] [--lang en|zh]
;;   racket app/cli.rkt scan --host 127.0.0.1 --ports 22,80,443 --json
;;
;; Every result is one JSON document (the table declares the output shape;
;; `ops` lists it). Without --json a one-line human summary is printed
;; for successful scans; errors always print the document.
;;
;; Exit codes: 0 ok · 2 usage · 3 engine error. Exit codes never lie.

(require json
         racket/format
         racket/match
         racket/runtime-path
         racket/string
         "../shared/engine/ops.rkt")

(define-runtime-path self "cli.rkt")

(provide cli-main)

(define (usage)
  (eprintf "usage: netsmith <use-case> [--key value …] [--json] [--lang en|zh]\n")
  (eprintf "       netsmith ops [--json] [--lang en|zh]\n")
  (eprintf "use cases: ~a\n"
           (string-join (map symbol->string (sort (hash-keys operations) symbol<?))
                        ", ")))

;; argv parsing stays hand-rolled and total: unknown flags or missing
;; values answer #f (the caller prints usage and exits 2). --json and
;; --lang are adapter flags; everything else is a use-case argument keyed
;; by name. Returns (list json? lang flags) where flags is an alist.
(define (parse-flags args)
  (let loop ([args args] [json? #f] [lang "en"] [acc '()])
    (cond
      [(null? args) (list json? lang (reverse acc))]
      [(string=? (car args) "--json") (loop (cdr args) #t lang acc)]
      [(and (string=? (car args) "--lang") (pair? (cdr args)))
       (loop (cddr args) json? (cadr args) acc)]
      [(and (pair? args) (pair? (cdr args)) (string-prefix? (car args) "--"))
       (loop (cddr args) json? lang
             (cons (cons (substring (car args) 2) (cadr args)) acc))]
      [else #f])))

;; A one-line human summary for a successful scan; other use cases print
;; their document.
(define (human-summary name doc)
  (match name
    ['scan
     (format "scan ~a: ~a open, ~a closed, ~a filtered of ~a ports in ~a ms"
             (hash-ref doc 'host)
             (hash-ref doc 'open)
             (hash-ref doc 'closed)
             (hash-ref doc 'filtered)
             (hash-ref doc 'total)
             (hash-ref doc 'durationMs))]
    [_ (jsexpr->string doc)]))

;; One result line: the human summary unless the document was asked for
;; (--json) or the run failed (errors are documents, never prose).
(define (print-result json? name doc)
  (define line (if json? (jsexpr->string doc) (human-summary name doc)))
  (displayln line)
  line)

(define (flags->hash flags)
  (for/hash ([f (in-list flags)])
    (values (car f) (cdr f))))

;; One use case (or the table listing) with its adapter flags already
;; parsed. Sets exit-code from the engine's verdict.
(define (run-parsed name json? lang flags)
  (define exit-code 0)
  (define doc
    (if (eq? name 'ops)
        (hasheq 'schema "netsmith.ops/1" 'ok #t 'ops (op-describe-all lang))
        (let ([result (run-op name (flags->hash flags) #:lang lang)])
          (set! exit-code (car result))
          (cdr result))))
  (cons exit-code (print-result (or json? (= 3 exit-code)) name doc)))

;; The whole run in one function — callable from tests without argv.
;; Returns (cons exit-code stdout-text); usage errors answer (cons 2 "").
;; The CLI never exits from inside: `main` turns the code into a process
;; exit, and tests can call cli-main freely.
(define (cli-main argv)
  (define args (vector->list argv))
  (define (usage-result code) (usage) (cons code ""))
  (cond
    [(null? args) (usage-result 2)]
    [(member (car args) '("--help" "-h")) (usage-result 0)]
    [else
     (define parsed (parse-flags (cdr args)))
     (if (not parsed)
         (usage-result 2)
         (run-parsed (string->symbol (car args))
                     (list-ref parsed 0)
                     (list-ref parsed 1)
                     (list-ref parsed 2)))]))

(define (main argv)
  (define result (cli-main argv))
  (exit (car result)))

(module+ main
  (main (current-command-line-arguments)))

(module+ test
  (require rackunit
           racket/list
           racket/port
           racket/tcp
           "../shared/engine/scan.rkt")
  ;; cli-main prints its result line; tests capture the text it returns.
  (define (quiet thunk)
    (parameterize ([current-output-port (open-output-nowhere)])
      (thunk)))

  ;; ---- table face ---------------------------------------------------------

  (define ops-doc
    (string->jsexpr
     (cdr (quiet (lambda () (cli-main (vector "ops" "--json")))))))
  (check-equal? (hash-ref ops-doc 'schema) "netsmith.ops/1")
  (define names (map (lambda (o) (hash-ref o 'name)) (hash-ref ops-doc 'ops)))
  (check-not-false (member "scan" names))
  ;; --lang zh localizes the table.
  (define zh-doc
    (string->jsexpr
     (cdr (quiet (lambda () (cli-main (vector "ops" "--json" "--lang" "zh")))))))
  (define scan-row (findf (lambda (o) (string=? (hash-ref o 'name) "scan"))
                          (hash-ref zh-doc 'ops)))
  (check-true (string-contains? (hash-ref scan-row 'summary) "扫描"))

  ;; ---- scan against loopback listeners --------------------------------------

  ;; Racket does not expose the port chosen for port 0, so take a port
  ;; from the dynamic range by listening on it and keep that listener.
  (define (grab-listener)
    (let loop ()
      (define candidate (+ 49152 (random 16384)))
      (with-handlers ([exn:fail:network? (lambda (_) (loop))])
        (cons candidate (tcp-listen candidate 4 #t)))))
  (define open-l (grab-listener))
  (define open-port (car open-l))
  (define closed-l (grab-listener))
  (define closed-port (car closed-l))
  (tcp-close (cdr closed-l))

  (define run (run-op 'scan (hash "host" "127.0.0.1"
                                  "ports" (format "~a,~a" closed-port open-port)
                                  "timeout-ms" "3000"
                                  "concurrency" "2")))
  (check-equal? (car run) 0)
  (define doc (cdr run))
  (check-equal? (hash-ref doc 'schema) "netsmith.scan/1")
  (check-equal? (hash-ref doc 'open) 1)
  (check-equal? (hash-ref doc 'closed) 1)
  (check-equal? (hash-ref doc 'total) 2)
  (define rows (hash-ref doc 'ports))
  ;; Port order is the table's (ascending), so find rows by port.
  (check-equal? (map (lambda (r) (hash-ref r 'port)) rows)
                (sort (list closed-port open-port) <))
  (define (state-of port)
    (hash-ref (findf (lambda (r) (= (hash-ref r 'port) port)) rows) 'state))
  (check-equal? (state-of open-port) "open")
  (check-equal? (state-of closed-port) "closed")

  ;; ---- CLI face -------------------------------------------------------------

  (define cli-run
    (quiet (lambda ()
             (cli-main (vector "scan" "--host" "127.0.0.1"
                               "--ports" (format "~a" open-port)
                               "--timeout-ms" "3000" "--json")))))
  (check-equal? (car cli-run) 0)
  (check-equal? (hash-ref (string->jsexpr (cdr cli-run)) 'open) 1)
  (define human
    (quiet (lambda ()
             (cli-main (vector "scan" "--host" "127.0.0.1"
                               "--ports" (format "~a" open-port)
                               "--timeout-ms" "3000")))))
  (check-equal? (car human) 0)
  (check-true (string-contains? (cdr human) "1 open"))

  ;; ---- argument errors: exit 3 with a stable key, never a crash -------------

  (define bad-ports (run-op 'scan (hash "host" "127.0.0.1" "ports" "80,abc")))
  (check-equal? (car bad-ports) 3)
  (define bad-doc (cdr bad-ports))
  (check-equal? (hash-ref bad-doc 'error) "err-ports")
  (check-equal? (hash-ref bad-doc 'detail) "abc")
  (define missing (run-op 'scan (hash "ports" "80")))
  (check-equal? (car missing) 3)
  (check-equal? (hash-ref (cdr missing) 'error) "err-missing-arg")
  (define bad-int (run-op 'scan (hash "host" "127.0.0.1"
                                      "ports" "80"
                                      "timeout-ms" "fast")))
  (check-equal? (hash-ref (cdr bad-int) 'error) "err-arg")
  (define unknown (run-op 'nope (hash)))
  (check-equal? (car unknown) 3)
  (check-equal? (hash-ref (cdr unknown) 'error) "err-unknown-op")
  ;; Name-resolution failures are recognised by their message text; the
  ;; test does not depend on DNS behaviour (some resolvers answer any name).
  (check-true (resolution-failure? "getaddrinfo: Name or service not known"))
  (check-false (resolution-failure? "由于目标计算机积极拒绝，无法连接。"))
  (check-false (resolution-failure? "tcp-connect: connection failed"))
  (check-false (resolution-failure? #f))
  (define zh-bad (run-op 'scan (hash "host" "127.0.0.1" "ports" "80,abc")
                         #:lang "zh"))
  (check-true (string-contains?
               (hash-ref (cdr zh-bad) 'message) "端口"))

  ;; ---- usage errors: exit 2, empty stdout -------------------------------------

  (check-equal? (cdr (quiet (lambda () (cli-main (vector))))) "")
  (check-equal? (car (quiet (lambda () (cli-main (vector "scan" "--host"))))) 2)

  ;; ---- subprocess smoke ---------------------------------------------------------

  (define (run-cli . args)
    (define-values (sp out in err)
      (apply subprocess #f #f #f (find-executable-path "racket")
             (path->string self) args))
    (close-output-port in)
    (define text (port->string out))
    (close-input-port out)
    (close-input-port err)
    (subprocess-wait sp)
    (cons (subprocess-status sp) text))
  (define ops-run (run-cli "ops" "--json"))
  (check-equal? (car ops-run) 0)
  (check-equal? (hash-ref (string->jsexpr (cdr ops-run)) 'schema) "netsmith.ops/1")
  (define scan-run (run-cli "scan" "--host" "127.0.0.1"
                            "--ports" (format "~a" open-port)
                            "--timeout-ms" "3000" "--json"))
  (check-equal? (car scan-run) 0)
  (check-equal? (hash-ref (string->jsexpr (cdr scan-run)) 'open) 1)
  (define no-args (run-cli))
  (check-equal? (car no-args) 2)
  (check-equal? (cdr no-args) "")
  (define bad-run (run-cli "nonsense"))
  (check-equal? (car bad-run) 3)
  (check-equal? (hash-ref (string->jsexpr (cdr bad-run)) 'error) "err-unknown-op")
  (tcp-close (cdr open-l)))
