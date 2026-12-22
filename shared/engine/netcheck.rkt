#lang racket/base

;; Pre-flight checks for the three common failures (design/DESIGN.md
;; 常见失败的专门文案): a port already in use, a missing permission and
;; a missing capture stack.
;;
;; Each check raises an exn:fail:netsmith with a stable key; the copy in
;; ../i18n says what happened and what to do next, and the CLI JSON
;; carries the same key. Nothing here names a process it cannot prove:
;; the port check only says that something is listening, because that is
;; all a failed bind proves.

(require ffi/unsafe
         racket/file
         racket/format
         racket/list
         racket/string
         racket/tcp
         racket/udp
         "error.rkt")

(provide port-in-use?
         suggest-free-port
         assert-port-free!
         permission-denied?
         capture-stack-present?
         assert-capture-stack!)

;; ---- port in use -------------------------------------------------------------

;; True when a listening socket on this port cannot be bound on any
;; interface. Binding is the proof: a port nobody listens on binds and is
;; released at once. A bind refused for permission reasons (ports below
;; 1024 on macOS/Linux without root) is not "in use" and raises err-permission.
(define (port-in-use? port [proto 'tcp])
  (with-handlers ([exn:fail:network?
                   (lambda (e)
                     (if (permission-denied? (exn-message e))
                         (raise-netsmith-error 'err-permission
                                               #:detail (format "bind ~a port ~a" proto port))
                         #t))])
    (case proto
      [(tcp)
       (define listener (tcp-listen port 4 #f #f))
       (dynamic-wind void (lambda () #f) (lambda () (tcp-close listener)))]
      [(udp)
       (define socket (udp-open-socket #f #f))
       (dynamic-wind
         void
         (lambda () (udp-bind! socket #f port) #f)
         (lambda () (udp-close socket)))]
      [else (raise-netsmith-error 'err-arg #:detail "proto")])))

;; The next port above this one that binds — the "try another port"
;; suggestion in the error copy. Bounded so it always terminates.
(define (suggest-free-port port [proto 'tcp])
  (for/first ([candidate (in-range (add1 port) (min 65536 (+ port 64)))])
    (and (not (port-in-use? candidate proto)) candidate)))

(define (assert-port-free! port [proto 'tcp])
  (when (port-in-use? port proto)
    (raise-netsmith-error 'err-port-in-use
                          #:detail (list port (or (suggest-free-port port proto) (+ port 1))))))

;; ---- permission ----------------------------------------------------------------

;; Racket surfaces an OS permission refusal as text; this is the set of
;; texts the three declared platforms produce.
(define permission-words
  '("Permission denied" "permission denied" "Operation not permitted"
    "EACCES" "EPERM" "WSAEACCES" "10013" "拒绝访问" "权限"))

(define (permission-denied? message)
  (and (string? message)
       (for/or ([word (in-list permission-words)])
         (string-contains? message word))))

;; ---- capture stack ---------------------------------------------------------------

;; Best-effort presence check for the capture library the P3 capture use
;; case will load: Npcap on Windows, libpcap on macOS and Linux. False
;; means "not found in the usual places" — the use case will still say so
;; honestly rather than fake a capture.
(define (capture-stack-present?)
  (case (system-type 'os)
    ;; Npcap installs wpcap.dll under System32\Npcap (or System32 on
    ;; older installs). Only the file is checked; nothing is loaded.
    [(windows)
     (define root (or (getenv "SystemRoot") (getenv "WINDIR") "C:\\Windows"))
     (and (pair? (filter file-exists?
                         (list (build-path root "System32" "Npcap" "wpcap.dll")
                               (build-path root "System32" "wpcap.dll"))))
          #t)]
    ;; macOS ships libpcap; Linux distributions provide it as a package.
    ;; The loader's own search is the check, so a library in a
    ;; non-standard prefix is still found.
    [else
     (with-handlers ([exn:fail? (lambda (_) #f)])
       (and (ffi-lib "libpcap") #t))]))

(define (assert-capture-stack!)
  (unless (capture-stack-present?)
    (raise-netsmith-error 'err-capture-missing
                          #:detail (case (system-type 'os)
                                     [(windows) "Npcap"]
                                     [else "libpcap"]))))
