#lang racket/base

;; TCP connect scan — the first use case. Pure Racket, so it runs the same
;; on every declared platform and tests against a loopback listener.
;;
;; Probe states are honest about what a connect scan can know:
;;   open     — the peer completed the TCP handshake
;;   closed   — the peer refused (RST) or the connection raised
;;   filtered — no answer within the timeout (dropped, or the host is down)
;; No SYN scanning: that needs raw sockets and privilege, and the
;; trade-off is recorded in docs/PRODUCT.md.
;;
;; Racket exposes no standalone system resolver call, so a bad host name
;; surfaces as a name-resolution failure on the connect itself. The first
;; such failure is kept; when nothing opened, the scan answers err-host
;; instead of a table of "closed" ports that would read as a live host.

(require racket/format
         racket/list
         racket/string
         racket/tcp
         "error.rkt")

(provide parse-ports
         scan-host
         common-ports
         resolution-failure?)

(define common-ports
  '(21 22 23 25 53 80 110 135 139 143 443 445 1900 3306 3389 5060 5900 8080 8443))

;; "22,80,443" | "1-1024" | "22,80-90,443" | "common" → sorted unique ports.
;; Errors carry the offending token so the caller can point at it.
(define (parse-ports spec)
  (define text (string-trim spec))
  (cond
    [(string=? text "common") common-ports]
    [(string=? text "") (raise-netsmith-error 'err-ports #:detail spec)]
    [else
     (define ports
       (append*
        (for/list ([token (in-list (string-split text ","))])
          (define t (string-trim token))
          (cond
            [(string=? t "common") common-ports]
            [(regexp-match #rx"^([0-9]+)-([0-9]+)$" t)
             => (lambda (m)
                  (define lo (string->number (cadr m)))
                  (define hi (string->number (caddr m)))
                  (check-port lo t)
                  (check-port hi t)
                  (when (> lo hi) (raise-netsmith-error 'err-ports #:detail t))
                  (range lo (+ hi 1)))]
            [(regexp-match #rx"^[0-9]+$" t)
             => (lambda (m)
                  (define p (string->number (car m)))
                  (check-port p t)
                  (list p))]
            [else (raise-netsmith-error 'err-ports #:detail t)]))))
     (define sorted (sort (remove-duplicates ports) <))
     (when (> (length sorted) 65535)
       (raise-netsmith-error 'err-too-many-ports #:detail (length sorted)))
     sorted]))

(define (check-port p token)
  (unless (<= 1 p 65535)
    (raise-netsmith-error 'err-port-range #:detail token)))

;; One connect attempt under its own custodian: on timeout the custodian
;; shutdown closes the half-open socket and stops the attempt thread, so a
;; scan of a silent host never leaves sockets or threads behind.
;; Returns (cons state message-or-#f): the message is kept only to
;; recognise a name-resolution failure afterwards.
(define (probe host port timeout-ms)
  (define attempt (make-custodian))
  (define done (make-semaphore 0))
  (define result (cons 'filtered #f))
  (parameterize ([current-custodian attempt])
    (thread (lambda ()
              (with-handlers ([exn:fail?
                               (lambda (e)
                                 (set! result (cons 'closed (exn-message e)))
                                 (semaphore-post done))])
                (define-values (in out) (tcp-connect host port))
                (close-input-port in)
                (close-output-port out)
                (set! result (cons 'open #f))
                (semaphore-post done)))))
  (sync/timeout (/ timeout-ms 1000.0) done)
  (custodian-shutdown-all attempt)
  result)

;; The system resolver's failure text differs by platform; every known
;; wording mentions the resolver or the host lookup.
(define (resolution-failure? message)
  (and message
       (regexp-match? #rx"getaddrinfo|name or service|no such host|not known|nodename"
                      (string-downcase message))))

;; Scan `ports` on `host` with at most `concurrency` attempts in flight.
;; Results come back in the caller's port order (deterministic output);
;; the per-port state is the only thing that varies with the network.
(define (scan-host host ports
                   #:timeout-ms timeout-ms
                   #:concurrency concurrency)
  (define gate (make-semaphore (max 1 (min concurrency 512))))
  (define results (make-vector (length ports) (cons 'filtered #f)))
  (define threads
    (for/list ([p (in-list ports)] [i (in-naturals)])
      (call-with-semaphore gate void)
      (thread (lambda ()
                (define state
                  (with-handlers ([exn:fail? (lambda (_) (cons 'filtered #f))])
                    (probe host p timeout-ms)))
                (vector-set! results i state)
                (semaphore-post gate)))))
  (for ([t (in-list threads)])
    (sync/timeout (/ (+ timeout-ms 5000) 1000.0) (thread-dead-evt t)))
  (define any-open? (for/or ([r (in-vector results)]) (eq? (car r) 'open)))
  (define first-failure
    (for/first ([r (in-vector results)] #:when (cdr r)) (cdr r)))
  (when (and (not any-open?) (resolution-failure? first-failure))
    (raise-netsmith-error 'err-host #:detail host))
  (for/list ([p (in-list ports)] [i (in-naturals)])
    (hasheq 'port p 'state (symbol->string (car (vector-ref results i))))))
