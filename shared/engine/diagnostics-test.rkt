#lang racket/base

;; Contract tests for the opt-in diagnostics bundle (issue #9):
;;   diagnostics off (default) → nothing recorded, the bundle says so;
;;   diagnostics on → one entry per use case run, successes and errors,
;;   never the arguments; the bundle never carries roots, hosts or paths
;;   from the configuration; export writes the file it names.

(require rackunit
         json
         racket/file
         racket/format
         racket/list
         racket/runtime-path
         racket/string
         "diagnostics.rkt"
         "ops.rkt"
         "settings.rkt")

(define-runtime-path version-file "../../VERSION")

(define (with-temp-settings thunk)
  (define dir (make-temporary-file "netsmith-diag-~a" 'directory))
  (dynamic-wind
    void
    (lambda ()
      (parameterize ([current-settings-path (build-path dir "settings.json")])
        (thunk dir)))
    (lambda () (delete-directory/files dir))))

;; A service with a root folder and an endpoint with a host, so the test
;; can prove neither reaches the bundle.
(define (seed-configuration!)
  (define r (run-op 'settings-set
                   (hash "services" (jsexpr->string
                                     (list (hasheq 'id "tftp-69" 'kind "tftp" 'port 69
                                                  'root "C:/Users/alice/board-images"
                                                  'readOnly #t 'running #t)))
                         "endpoints" (jsexpr->string
                                      (list (hasheq 'id "tcp-9000" 'kind "tcp" 'mode "server"
                                                    'port 9000 'host "192.168.1.10"
                                                    'running #f))))))
  (check-equal? (car r) 0))

;; ---- off by default ----------------------------------------------------------

(with-temp-settings
 (lambda (dir)
   (seed-configuration!)
   (clear-op-log!)
   (check-false (diagnostics-enabled?))
   ;; A run while off records nothing.
   (define scan (run-op 'scan (hash "host" "127.0.0.1" "ports" "1" "timeout-ms" "200")))
   (check-true (and (memq (car scan) '(0 3)) #t))
   (check-false (diagnostics-log-recorded?))
   (define bundle (diagnostics-bundle))
   (check-equal? (hash-ref bundle 'schema) "netsmith.diagnostics/1")
   (check-false (hash-ref bundle 'logRecorded))
   (check-equal? (hash-ref bundle 'log) '())
   ;; The bundle still shows the shape of the configuration, not its secrets.
   (define text (jsexpr->string bundle))
   (check-false (string-contains? text "board-images"))
   (check-false (string-contains? text "192.168.1.10"))
   (check-false (string-contains? text "alice"))
   (check-equal? (hash-ref (first (hash-ref bundle 'services)) 'port) 69)
   (check-equal? (hash-ref (first (hash-ref bundle 'services)) 'kind) "tftp")
   (check-equal? (hash-ref (first (hash-ref bundle 'endpoints)) 'mode) "server")
   (void dir)))

;; ---- on: the ring keeps what happened, not what was asked ---------------------

(with-temp-settings
 (lambda (dir)
   (check-equal? (car (run-op 'settings-set (hash "diagnostics" "true"))) 0)
   (check-true (diagnostics-enabled?))
   (clear-op-log!)
   ;; One success and one argument error.
   (check-equal? (car (run-op 'port-check (hash "port" "65535"))) 0)
   (define bad (run-op 'scan (hash "host" "10.0.0.1" "ports" "abc" "timeout-ms" "200")))
   (check-equal? (car bad) 3)
   (check-true (diagnostics-log-recorded?))
   (define log (hash-ref (diagnostics-bundle) 'log))
   (check-equal? (length log) 2)
   (check-equal? (map (lambda (e) (hash-ref e 'op)) log) '("port-check" "scan"))
   (check-equal? (map (lambda (e) (hash-ref e 'exitCode)) log) '(0 3))
   (check-equal? (hash-ref (second log) 'error) "err-ports")
   (check-false (hash-ref (first log) 'error))
   (define text (jsexpr->string log))
   (for ([secret '("10.0.0.1" "abc" "65535")])
     (check-false (string-contains? text secret)))
   ;; The ring is bounded: 100 lines, newest last.
   (for ([i (in-range 120)]) (run-op 'port-check (hash "port" (~a (+ 1 i)))))
   (define bounded (hash-ref (diagnostics-bundle) 'log))
   (check-equal? (length bounded) 100)
   (check-equal? (hash-ref (first bounded) 'op) "port-check")
   (void dir)))

;; ---- export ------------------------------------------------------------------

(with-temp-settings
 (lambda (dir)
   (check-equal? (car (run-op 'settings-set (hash "diagnostics" "true"))) 0)
   (clear-op-log!)
   (run-op 'port-check (hash "port" "80"))
   (define out (build-path dir "sub" "netsmith-diagnostics.json"))
   (define r (run-op 'diagnostics-export (hash "out" (path->string out))))
   (check-equal? (car r) 0)
   (define doc (cdr r))
   (check-equal? (hash-ref doc 'schema) "netsmith.diagnostics-export/1")
   (check-true (file-exists? out))
   (check-true (hash-ref doc 'logRecorded))
   (check-equal? (hash-ref doc 'entries) 1)
   (define written (with-input-from-file out read-json))
   (check-equal? (hash-ref written 'schema) "netsmith.diagnostics/1")
   (check-equal? (hash-ref (hash-ref written 'app) 'version)
                 (string-trim (file->string version-file)))
   (check-true (string? (hash-ref (hash-ref written 'platform) 'os)))
   ;; Export is still possible with diagnostics off, and says the log is empty.
   (run-op 'settings-set (hash "diagnostics" "false"))
   (define off (run-op 'diagnostics-export (hash "out" (path->string out))))
   (check-equal? (car off) 0)
   (check-false (hash-ref (cdr off) 'logRecorded))
   ;; An empty path is an argument error with a stable key.
   (define blocked (run-op 'diagnostics-export (hash "out" "  ")))
   (check-equal? (car blocked) 3)
   (check-equal? (hash-ref (cdr blocked) 'error) "err-arg")))

;; ---- table face --------------------------------------------------------------

(define rows (op-describe-all "en"))
(define row (findf (lambda (o) (string=? (hash-ref o 'name) "diagnostics-export")) rows))
(check-not-false row)
(check-equal? (hash-ref row 'permission) "read")
(check-equal? (map (lambda (p) (hash-ref p 'name)) (hash-ref row 'params)) '("out"))
(define zh-row (findf (lambda (o) (string=? (hash-ref o 'name) "diagnostics-export"))
                      (op-describe-all "zh")))
(check-true (string-contains? (hash-ref zh-row 'summary) "诊断"))

