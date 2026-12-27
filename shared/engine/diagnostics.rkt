#lang racket/base

;; Diagnostics — the opt-in local log bundle (docs/PRODUCT.md: 默认零遥测).
;;
;; Nothing here talks to a network. While the persisted `diagnostics`
;; setting is off (the default) the engine records nothing. When the
;; user turns it on, `run-op` appends one line per use case to a small
;; in-memory ring: which use case, when, how long, the exit code and
;; the stable error key. Never the arguments — a host name, a port list
;; or a path is the user's business, not the log's.
;;
;; `diagnostics-export` writes the bundle to a path the user names so it
;; can be inspected before anyone sends it. The bundle never contains:
;; directory paths and file names, service root folders, endpoint hosts,
;; scanned hosts and port lists, captured traffic, credentials.
;;
;;   netsmith settings-set --diagnostics true
;;   netsmith diagnostics-export --out ./netsmith-diagnostics.json

(require json
         racket/file
         racket/format
         racket/list
         racket/runtime-path
         racket/string
         "error.rkt"
         "netcheck.rkt"
         "settings.rkt")

(provide diagnostics-enabled?
         diagnostics-log-recorded?
         record-op!
         clear-op-log!
         diagnostics-bundle
         write-diagnostics-bundle!)

;; ---- version -------------------------------------------------------------
;; The same value as app-version in main.rkt (CI keeps VERSION, main.rkt
;; and CHANGELOG in step). Read from the file so the CLI — which never
;; loads the window shell — reports it too.

(define-runtime-path version-file "../../VERSION")

(define (app-version)
  (with-handlers ([exn:fail? (lambda (_) "unknown")])
    (string-trim (file->string version-file))))

;; ---- the ring ------------------------------------------------------------

(define ring-limit 100)
(define op-log '())

(define (diagnostics-enabled?)
  (with-handlers ([exn:fail? (lambda (_) #f)])
    (eq? (hash-ref (hash-ref (load-settings) 'settings) 'diagnostics) #t)))

(define (diagnostics-log-recorded?)
  (and (diagnostics-enabled?) (pair? op-log)))

(define (clear-op-log!)
  (set! op-log '()))

;; One line per use case run. `detail` is left out on purpose: it is
;; where a path, a host or a port list would otherwise end up.
(define (record-op! name exit-code duration-ms error-key)
  (when (diagnostics-enabled?)
    (define entry
      (hasheq 'at (timestamp)
              'op (symbol->string name)
              'exitCode exit-code
              'durationMs (inexact->exact (round duration-ms))
              'error (and error-key (symbol->string error-key))))
    (set! op-log (take (cons entry op-log) (min ring-limit (add1 (length op-log)))))))

(define (timestamp)
  (define d (seconds->date (current-seconds) #f))
  (format "~a-~a-~aT~a:~a:~aZ"
          (date-year d)
          (pad (date-month d))
          (pad (date-day d))
          (pad (date-hour d))
          (pad (date-minute d))
          (pad (date-second d))))

(define (pad n) (if (< n 10) (format "0~a" n) (format "~a" n)))

;; ---- the bundle ----------------------------------------------------------

;; Services and endpoints appear without ids, roots and hosts: what the
;; user configured *is* the sensitive part, the shape of the
;; configuration is what a diagnosis needs.
(define (service-row s)
  (hasheq 'kind (hash-ref s 'kind)
          'port (hash-ref s 'port)
          'readOnly (hash-ref s 'readOnly)
          'running (hash-ref s 'running)))

(define (endpoint-row e)
  (hasheq 'kind (hash-ref e 'kind)
          'mode (hash-ref e 'mode)
          'port (hash-ref e 'port)
          'running (hash-ref e 'running)))

;; `system-type 'os` answers a list of symbols on some platforms.
(define (os-name)
  (define os (system-type 'os))
  (symbol->string (if (pair? os) (car os) os)))

(define (platform)
  (hasheq 'os (os-name)
          'arch (symbol->string (system-type 'arch))
          'racket (version)))

(define (diagnostics-bundle)
  (define loaded (load-settings))
  (define s (hash-ref loaded 'settings))
  (define recorded? (diagnostics-enabled?))
  (hasheq 'schema "netsmith.diagnostics/1"
          'generatedAt (timestamp)
          'app (hasheq 'name "Netsmith" 'version (app-version))
          'platform (platform)
          'captureStack (let ([present (capture-stack-present?)])
                          (hasheq 'present present
                                  'expected (if (string=? (os-name) "windows") "Npcap" "libpcap")))
          'settings (hasheq 'theme (hash-ref s 'theme)
                            'language (hash-ref s 'language)
                            'update-channel (hash-ref s 'update-channel)
                            'diagnostics recorded?)
          'services (map service-row (hash-ref s 'services))
          'endpoints (map endpoint-row (hash-ref s 'endpoints))
          'notices (hash-ref loaded 'notices)
          ;; Empty while diagnostics are off: the ring records nothing
          ;; then, and the bundle says so rather than implying a quiet run.
          'logRecorded recorded?
          'log (if recorded? (reverse op-log) '())))

(define (write-diagnostics-bundle! out)
  (unless (and (string? out) (not (string=? (string-trim out) "")))
    (raise-netsmith-error 'err-arg #:detail "out"))
  (define path (string->path out))
  (with-handlers ([exn:fail:filesystem?
                   (lambda (e)
                     (raise-netsmith-error 'err-diagnostics-write
                                           #:detail (exn-message e)))])
    (define doc (diagnostics-bundle))
    (make-parent-directory* path)
    (call-with-atomic-output-file path
                                  (lambda (port _tmp)
                                    (write-json doc port)
                                    (newline port)))
    (hasheq 'schema "netsmith.diagnostics-export/1"
            'ok #t
            'path (path->string (simplify-path path))
            'bytes (file-size path)
            'logRecorded (hash-ref doc 'logRecorded)
            'entries (length (hash-ref doc 'log)))))
