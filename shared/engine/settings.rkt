#lang racket/base

;; Persisted settings — the one configuration the desktop shell, the CLI
;; and the MCP face all read and write (docs/PRODUCT.md: 配置是人和 agent
;; 都能读写的 JSON).
;;
;; The file is plain JSON, human- and agent-readable, at the platform's
;; usual per-user location (next to the shell's own window-state file):
;;   Windows  %APPDATA%\Netsmith\settings.json
;;   macOS    ~/Library/Application Support/Netsmith/settings.json
;;   Linux    $XDG_CONFIG_HOME/netsmith/settings.json (default ~/.config)
;; NETSMITH_SETTINGS_PATH overrides the location (tests, portable runs).
;;
;; Honest restart state: a service or endpoint that was running when the
;; process ended leaves a `running: true` marker in the file. On the next
;; load that marker is reported once as a notice and cleared — nothing is
;; ever shown as still running across a restart.

(require json
         racket/file
         racket/format
         racket/list
         racket/path
         racket/string
         "../i18n/en.rkt"
         (prefix-in zh: "../i18n/zh.rkt")
         "error.rkt")

(provide current-settings-path
         settings-path
         window-state-path
         default-settings
         normalize-settings
         normalize-rows
         normalize-service
         normalize-endpoint
         settings-root
         product-dir-name
         load-settings
         save-settings!
         read-window-geometry)

;; ---- location -------------------------------------------------------------

(define current-settings-path (make-parameter #f))

(define (env-ref name)
  (define value (getenv name))
  (and value (non-empty-string? (string-trim value)) value))

;; The per-user configuration root, by platform convention. The selector
;; is pure so the regression runs on every CI platform.
(define (settings-root os appdata xdg-config home)
  (cond
    [(eq? os 'windows) (or appdata (build-path home "AppData" "Roaming"))]
    [(eq? os 'macosx) (build-path home "Library" "Application Support")]
    [else (if (and xdg-config
                   (complete-path? (string->path xdg-config)))
              (string->path xdg-config)
              (build-path home ".config"))]))

(define (product-dir-name os)
  (if (eq? os 'unix) "netsmith" "Netsmith"))

(define (settings-path #:os [os (system-type 'os)])
  (define override (or (current-settings-path) (env-ref "NETSMITH_SETTINGS_PATH")))
  (if override
      (if (string? override) (string->path override) override)
      (build-path (settings-root os (env-ref "APPDATA") (env-ref "XDG_CONFIG_HOME")
                                 (find-system-path 'home-dir))
                  (product-dir-name os)
                  "settings.json")))

;; The shell (glaze window-state) owns the native window geometry and
;; keeps it in a sibling file. Settings do not duplicate it; the agent
;; face reads it from there on request.
(define (window-state-path #:os [os (system-type 'os)])
  (define settings (settings-path #:os os))
  (if (or (current-settings-path) (env-ref "NETSMITH_SETTINGS_PATH"))
      #f
      (build-path (path-only settings) "window-state.json")))

(define (read-window-geometry #:os [os (system-type 'os)])
  (define path (window-state-path #:os os))
  (and path
       (file-exists? path)
       (with-handlers ([exn:fail? (lambda (_) #f)])
         (define v (call-with-input-file path read-json))
         (and (hash? v)
              (hasheq 'x (hash-ref v 'x #f)
                      'y (hash-ref v 'y #f)
                      'width (hash-ref v 'width #f)
                      'height (hash-ref v 'height #f)
                      'maximized (and (hash-ref v 'maximized #f) #t))))))

;; ---- schema ----------------------------------------------------------------

;; netsmith.settings/1
;;   theme           "system" | "light" | "dark"
;;   language        "system" | "en" | "zh"
;;   update-channel  "stable" | "beta"
;;   diagnostics     boolean — opt-in only; false collects nothing
;;   services        [{id, kind:"tftp"|"ftp", port, root, readOnly, running}]
;;   endpoints       [{id, kind:"tcp"|"udp", mode:"server"|"client", port, host}]
;; `running` is the restart marker described at the top of this file.

(define (default-settings)
  (hasheq 'schema "netsmith.settings/1"
          'theme "system"
          'language "system"
          'update-channel "stable"
          'diagnostics #f
          'services '()
          'endpoints '()))

(define service-kinds '("tftp" "ftp"))
(define endpoint-kinds '("tcp" "udp"))
(define endpoint-modes '("server" "client"))

(define (one-of value allowed)
  (and (member value allowed) value))

(define (port? value)
  (and (exact-integer? value) (<= 1 value 65535)))

(define (non-empty-string?* value)
  (and (string? value) (not (string=? (string-trim value) ""))))

;; One service row, or #f when the row cannot be trusted. Unknown keys
;; are dropped so a hand-edited file never smuggles state into the engine.
(define (normalize-service v)
  (and (hash? v)
       (let* ([id (hash-ref v 'id #f)]
              [kind (one-of (hash-ref v 'kind #f) service-kinds)]
              [port (hash-ref v 'port #f)]
              [root (hash-ref v 'root #f)])
         (and (non-empty-string?* id) kind (port? port) (string? root)
              (hasheq 'id id
                      'kind kind
                      'port port
                      'root root
                      'readOnly (eq? (hash-ref v 'readOnly #f) #t)
                      'running (eq? (hash-ref v 'running #f) #t))))))

(define (normalize-endpoint v)
  (and (hash? v)
       (let* ([id (hash-ref v 'id #f)]
              [kind (one-of (hash-ref v 'kind #f) endpoint-kinds)]
              [mode (one-of (hash-ref v 'mode #f) endpoint-modes)]
              [port (hash-ref v 'port #f)]
              [host (hash-ref v 'host "0.0.0.0")])
         (and (non-empty-string?* id) kind mode (port? port) (string? host)
              (hasheq 'id id
                      'kind kind
                      'mode mode
                      'port port
                      'host host
                      'running (eq? (hash-ref v 'running #f) #t))))))

(define (normalize-rows v normalize)
  (if (list? v)
      (filter values (map normalize v))
      '()))

;; Any value → a complete, valid settings document. Invalid fields fall
;; back to their default; invalid rows are dropped; unknown keys vanish.
(define (normalize-settings v)
  (if (hash? v)
      (hasheq 'schema "netsmith.settings/1"
              'theme (or (one-of (hash-ref v 'theme #f) '("system" "light" "dark")) "system")
              'language (or (one-of (hash-ref v 'language #f) '("system" "en" "zh")) "system")
              'update-channel (or (one-of (hash-ref v 'update-channel #f) '("stable" "beta")) "stable")
              ;; Only a JSON `true` opts in; a hand-typed "yes" never does.
              'diagnostics (and (eq? (hash-ref v 'diagnostics #f) #t) #t)
              'services (normalize-rows (hash-ref v 'services '()) normalize-service)
              'endpoints (normalize-rows (hash-ref v 'endpoints '()) normalize-endpoint))
      (default-settings)))

;; ---- load / save -----------------------------------------------------------

;; Read the file and answer {settings, notices}. `notices` is a list of
;; {key, detail} for things the user should see once: a file that could
;; not be read (defaults were used) and services that were running when
;; the previous process ended (now shown as stopped).
(define (load-settings #:path [path (settings-path)])
  (define (corrupted detail)
    (hasheq 'settings (default-settings)
            'notices (list (hasheq 'key "settings-corrupted" 'detail detail))))
  (define (supported? v)
    (and (hash? v) (equal? (hash-ref v 'schema #f) "netsmith.settings/1")))
  ;; Exactly one JSON value, or the file is not trusted.
  (define (read-file)
    (with-handlers ([exn:fail? (lambda (_) 'unreadable)])
      (call-with-input-file path
        (lambda (in)
          (define first (read-json in))
          (if (eof-object? (read-json in)) first 'unreadable)))))
  (define (stopped-notice loaded)
    (define running? (lambda (r) (hash-ref r 'running)))
    (define stopped
      (append (filter running? (hash-ref loaded 'services))
              (filter running? (hash-ref loaded 'endpoints))))
    (if (null? stopped)
        '()
        (list (hasheq 'key "services-stopped"
                      'detail (map (lambda (r) (hash-ref r 'id)) stopped)))))
  (cond
    [(not (file-exists? path))
     (hasheq 'settings (default-settings) 'notices '())]
    [else
     (define v (read-file))
     (cond
       [(eq? v 'unreadable)
        (corrupted (format "not valid JSON: ~a" path))]
       [(not (supported? v))
        (corrupted (format "unknown schema: ~a"
                           (if (hash? v) (hash-ref v 'schema #f) (format "~a" v))))]
       [else
        (define loaded (normalize-settings v))
        (hasheq 'settings (clear-running loaded)
                'notices (stopped-notice loaded))])]))

;; The running marker never survives a load: a restart shows every
;; service and endpoint as stopped.
(define (clear-running s)
  (define (clear rows) (map (lambda (r) (hash-set r 'running #f)) rows))
  (hasheq 'schema (hash-ref s 'schema)
          'theme (hash-ref s 'theme)
          'language (hash-ref s 'language)
          'update-channel (hash-ref s 'update-channel)
          'diagnostics (hash-ref s 'diagnostics)
          'services (clear (hash-ref s 'services))
          'endpoints (clear (hash-ref s 'endpoints))))

;; Atomic write: a reader never sees a half-written file.
(define (save-settings! s #:path [path (settings-path)])
  (define doc (normalize-settings s))
  (with-handlers ([exn:fail:filesystem?
                   (lambda (e)
                     (raise-netsmith-error 'err-settings-write
                                           #:detail (exn-message e)))])
    (make-parent-directory* path)
    (call-with-atomic-output-file path
                                  (lambda (out tmp)
                                    (write-json doc out)
                                    (newline out))))
  doc)
