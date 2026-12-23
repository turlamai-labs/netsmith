#lang racket/base

;; Netsmith engine — the typed API surface (glaze.rktd schema-module) over
;; the use-case table. The desktop routes, the CLI and the MCP server all
;; end in `run-op` (shared/engine/ops.rkt); this module adds the session
;; shell (i18n, app meta, update check) and nothing else.
;;
;; Every string-bearing route takes `lang` ("en" | "zh"); string tables
;; live in ../i18n. Engine errors carry stable keys with the raw cause in
;; `detail`.

(require glaze
         glaze/api-macros
         glaze/types
         json
         racket/format
         racket/string
         "../i18n/en.rkt"
         (prefix-in zh: "../i18n/zh.rkt")
         "error.rkt"
         "ops.rkt"
         "settings.rkt"
         "updater.rkt")

(provide api
         netsmith-app-id
         app-version
         scan-route
         last-scan-result
         set-shell-appearance-setter!
         set-shell-appearance!)

(define netsmith-app-id "com.turlamai.netsmith")
(define app-version "0.1.0")

;; ---- string tables -------------------------------------------------------

(define en-strings strings)
(define zh-strings zh:strings)

(define (strings-for lang)
  (if (equal? lang "zh") zh-strings en-strings))

(define (norm-lang lang)
  (if (equal? lang "zh") "zh" "en"))

(define (s lang key)
  (hash-ref (strings-for lang) key (hash-ref en-strings key (symbol->string key))))

;; ---- use cases over the table --------------------------------------------

;; Run a use case for a route: engine errors answer {ok #f, error, detail}
;; in the caller's language; anything else is an unexpected failure.
(define (guard lang thunk)
  (with-handlers ([exn:fail:netsmith?
                   (lambda (e)
                     (hasheq 'ok #f
                             'blocked #t
                             'error-key (symbol->string (exn:fail:netsmith-key e))
                             'error (localize lang (exn:fail:netsmith-key e))
                             'detail (exn:fail:netsmith-data e)))]
                  [exn:fail?
                   (lambda (e)
                     (hasheq 'ok #f
                             'blocked #t
                             'error-key 'err-internal
                             'error (s lang 'err-internal)
                             'detail (exn-message e)))])
    (thunk)))

(define (scan-route host ports timeout-ms concurrency lang)
  (guard lang
         (lambda ()
           (define doc
             (cdr (run-op 'scan (hash "host" host
                                       "ports" ports
                                       "timeout-ms" (number->string timeout-ms)
                                       "concurrency" (number->string concurrency))
                           #:lang (norm-lang lang))))
           (set! last-scan doc)
           doc)))

;; The last scan the desktop route ran — the acceptance script's engine-side
;; truth that the page's Scan action actually reached the engine.
(define last-scan #f)
(define (last-scan-result) last-scan)

(define (ops-route lang)
  (hasheq 'ok #t
          'schema "netsmith.ops/1"
          'ops (op-describe-all (norm-lang lang))))

;; ---- shell appearance ------------------------------------------------------
;; The page's theme and the native window chrome must agree (a light title
;; bar over dark content reads as "web page in a window"). The desktop entry
;; registers the window setter here; the route is a no-op without a window
;; (CLI/MCP) and says so honestly.

(define shell-appearance-setter (box #f))

(define (set-shell-appearance-setter! proc)
  (set-box! shell-appearance-setter proc))

(define (set-shell-appearance! mode)
  (define setter (unbox shell-appearance-setter))
  (hasheq 'ok #t
          'mode mode
          'applied (and setter (begin0 #t (setter mode)))))

;; ---- api -----------------------------------------------------------------

(define-api-routes api
  [(GET "api/health" #:returns (grecord "Health" "ok" GString
                                        "version" GString))
   (health)
   (hasheq 'ok #t 'version app-version)]

  [(POST "api/app/meta" #:returns GValue)
   (app-meta [lang GString "en"])
   (hasheq 'name (s (norm-lang lang) 'app-name) 'version app-version)]

  [(POST "api/i18n/strings" #:returns GValue)
   (i18n-strings [lang GString "en"])
   (strings-for (norm-lang lang))]

  [(POST "api/app/update-check" #:returns GValue)
   (app-update-check [lang GString "en"])
   (let ([l (norm-lang lang)])
     ;; Family notify-and-open semantics: a failed check degrades to
     ;; "up to date", never to a less-verified claim. The channel is the
     ;; persisted setting (stable unless the user opted into beta).
     (define channel
       (string->symbol (hash-ref (hash-ref (load-settings) 'settings) 'update-channel)))
     (define candidate (check-update-signed app-version #:channel channel))
     (if candidate
         (hasheq 'ok #t 'update-available #t
                 'version (hash-ref candidate 'version)
                 'url (hash-ref candidate 'url)
                 'phrase (format (s l 'update-available)
                                 (hash-ref candidate 'version)))
         (hasheq 'ok #t 'update-available #f
                 'phrase (s l 'update-uptodate))))]

  [(POST "api/settings/get" #:returns GValue)
   (settings-get [lang GString "en"])
   (cdr (run-op 'settings-get (hash) #:lang (norm-lang lang)))]

  [(POST "api/settings/set" #:returns GValue)
   (settings-set [theme GString ""]
                 [language GString ""]
                 [updateChannel GString ""]
                 [diagnostics GString ""]
                 [services GString ""]
                 [endpoints GString ""]
                 [lang GString "en"])
   ;; Empty strings mean "not given" on this route (the page sends only
   ;; the field it changes).
   (define raw
     (for/hash ([k (in-list '("theme" "language" "update-channel" "diagnostics" "services" "endpoints"))]
                [v (in-list (list theme language updateChannel diagnostics services endpoints))]
                #:unless (string=? v ""))
       (values k v)))
   (cdr (run-op 'settings-set raw #:lang (norm-lang lang)))]

  [(POST "api/app/set-appearance" #:returns GValue)
   (app-set-appearance [mode GString "system"])
   (let ([m (string->symbol mode)])
     (if (memq m '(system light dark))
         (set-shell-appearance! (symbol->string m))
         (hasheq 'ok #f 'error-key 'err-arg 'detail mode)))]

  [(POST "api/ops/list" #:returns GValue)
   (ops-list [lang GString "en"])
   (ops-route lang)]

  [(POST "api/scan/run" #:returns GValue)
   (scan-run [host GString]
             [ports GString]
             [timeoutMs GInt64 "3000"]
             [concurrency GInt64 "64"]
             [lang GString "en"])
   (scan-route host ports timeoutMs concurrency lang)])
