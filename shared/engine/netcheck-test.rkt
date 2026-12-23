#lang racket/base

;; Contract tests for the three common failures (issue #7): the engine
;; proves what it says (a bind that fails), names no process, carries a
;; stable key through the agent face, and the zh/en copy says what to do.

(require rackunit
         racket/format
         racket/string
         racket/tcp
         "netcheck.rkt"
         "ops.rkt")

;; ---- port in use: proven by a bind, on tcp and udp -----------------------------

(define (grab-port)
  (let loop ()
    (define candidate (+ 49152 (random 16384)))
    (with-handlers ([exn:fail:network? (lambda (_) (loop))])
      (cons candidate (tcp-listen candidate 4 #f #f)))))

(define held (grab-port))
(define held-port (car held))
(define next-port (add1 held-port))

(check-true (port-in-use? held-port 'tcp))
;; A port nobody holds binds and is released again.
(check-false (port-in-use? next-port 'tcp))
(check-false (port-in-use? held-port 'udp))   ; tcp and udp namespaces differ
(check-not-false (suggest-free-port held-port 'tcp))

;; ---- the agent face carries the same keys --------------------------------------

(define in-use (run-op 'port-check (hash "port" (number->string held-port))))
(check-equal? (car in-use) 0)
(check-equal? (hash-ref (cdr in-use) 'schema) "netsmith.port-check/1")
(check-true (hash-ref (cdr in-use) 'inUse))
(check-true (exact-integer? (hash-ref (cdr in-use) 'suggested)))
(check-false (hash-has-key? (cdr in-use) 'process))   ; never names a process

(define free (run-op 'port-check (hash "port" (number->string next-port) "proto" "udp")))
(check-equal? (car free) 0)
(check-false (hash-ref (cdr free) 'inUse))
(check-false (hash-ref (cdr free) 'suggested))
(define bad-proto (run-op 'port-check (hash "port" "80" "proto" "sctp")))
(check-equal? (car bad-proto) 3)
(check-equal? (hash-ref (cdr bad-proto) 'error) "err-arg")

;; ---- the copy: what happened and what to do next, zh and en -------------------

(define (tildes text) (length (regexp-match* #rx"~a" text)))

;; Every key exists in both tables with the same number of placeholders.
(for ([key (in-list '(err-port-in-use err-permission err-capture-missing))]
      [placeholders (in-list '(2 1 1))])
  (check-equal? (tildes (localize "en" key)) placeholders)
  (check-equal? (tildes (localize "zh" key)) placeholders))

(define (message lang key detail)
  (format-arg lang key detail))

;; err-port-in-use: names the port, suggests another.
(define en-port (message "en" 'err-port-in-use (list held-port next-port)))
(check-true (string-contains? en-port (number->string held-port)))
(check-true (string-contains? en-port (number->string next-port)))
(check-true (string-contains? (message "zh" 'err-port-in-use (list held-port next-port))
                              "已有程序在监听"))
;; err-permission: names the permission and the way to get it on each platform.
(define en-perm (message "en" 'err-permission "administrator rights"))
(check-true (string-contains? en-perm "administrator rights"))
(check-true (string-contains? en-perm "sudo"))
(check-true (string-contains? (message "zh" 'err-permission "管理员权限") "管理员权限"))
(check-true (string-contains? (message "zh" 'err-permission "管理员权限") "sudo"))
;; err-capture-missing: names the stack and its source; never a fake capture.
(define en-cap (message "en" 'err-capture-missing "Npcap"))
(check-true (string-contains? en-cap "Npcap"))
(check-true (string-contains? en-cap "npcap.com"))
(check-true (string-contains? en-cap "libpcap"))
(check-true (string-contains? (message "zh" 'err-capture-missing "libpcap") "libpcap"))

;; ---- permission classification and capture-stack detection ------------------------

(check-true (permission-denied? "tcp-listen: Permission denied"))
(check-true (permission-denied? "bind: WSAEACCES (10013)"))
(check-true (permission-denied? "拒绝访问"))
(check-false (permission-denied? "由于目标计算机积极拒绝，无法访问"))
(check-false (permission-denied? "tcp-listen: Address already in use"))
(check-false (permission-denied? #f))

;; The stack check answers a boolean and names the expected stack.
(define stack (run-op 'capture-stack-check (hash)))
(check-equal? (car stack) 0)
(check-true (boolean? (hash-ref (cdr stack) 'present)))
(check-not-false (member (hash-ref (cdr stack) 'expected) '("Npcap" "libpcap")))
(tcp-close (cdr held))
