#lang racket/base

;; Contract tests for the persisted settings (issue #3):
;;   write → reload → same values; corrupted file → defaults + a
;;   notice, no crash; services that were running are reported stopped
;;   and never shown as running after a restart; the CLI/MCP face
;;   (run-op) reads and writes the same file.

(require rackunit
         json
         racket/file
         racket/list
         racket/runtime-path
         racket/string
         "ops.rkt"
         "settings.rkt")

(define (with-temp-settings thunk)
  (define dir (make-temporary-file "netsmith-settings-~a" 'directory))
  (dynamic-wind
    void
    (lambda ()
      (parameterize ([current-settings-path (build-path dir "settings.json")])
        (thunk)))
    (lambda () (delete-directory/files dir))))

(define (op-doc name)
  (define r (run-op name (hash)))
  (cons (car r) (cdr r)))

;; ---- location ----------------------------------------------------------------

;; The per-user location follows each platform's convention; the pure
;; selector is exercised for all three.
(define (norm p) (regexp-replace* #rx"[\\/]+" (path->string p) "/"))
(define (root->string os appdata xdg home)
  (norm (settings-root os appdata xdg home)))
(check-equal? (root->string 'windows #f #f (string->path "C:/Users/alice"))
              "C:/Users/alice/AppData/Roaming")
(check-equal? (root->string 'windows (string->path "C:/Users/alice/AppData/Roaming") #f #f)
              "C:/Users/alice/AppData/Roaming")
(check-equal? (root->string 'macosx #f #f (string->path "/Users/alice"))
              "/Users/alice/Library/Application Support")
(check-equal? (root->string 'unix #f "/home/alice/.config" (string->path "/home/alice"))
              "/home/alice/.config")
(check-equal? (root->string 'unix #f "relative" (string->path "/home/alice"))
              "/home/alice/.config")
(check-equal? (product-dir-name 'windows) "Netsmith")
(check-equal? (product-dir-name 'unix) "netsmith")

;; ---- write → reload → same values ---------------------------------------------

(with-temp-settings
 (lambda ()
   ;; No file yet: defaults, no notices, no crash.
   (define first (op-doc 'settings-get))
   (check-equal? (car first) 0)
   (check-equal? (hash-ref (cdr first) 'notices) '())
   (check-equal? (hash-ref (hash-ref (cdr first) 'settings) 'theme) "system")

   (define services
     (list (hasheq 'id "tftp-uboot" 'kind "tftp" 'port 69
                   'root "~/netsmith-share" 'readOnly #t 'running #t)))
   (define endpoints
     (list (hasheq 'id "tcp-echo" 'kind "tcp" 'mode "server" 'port 9000 'host "0.0.0.0")))
   (define set-r
     (run-op 'settings-set (hash "theme" "dark"
                                      "language" "zh"
                                      "update-channel" "beta"
                                      "diagnostics" "true"
                                      "services" (jsexpr->string services)
                                      "endpoints" (jsexpr->string endpoints))))
   (check-equal? (car set-r) 0)
   (define saved (hash-ref (cdr set-r) 'settings))
   (check-equal? (hash-ref saved 'theme) "dark")
   (check-equal? (hash-ref saved 'language) "zh")
   (check-equal? (hash-ref saved 'update-channel) "beta")
   (check-true (hash-ref saved 'diagnostics))
   (check-equal? (map (lambda (r) (hash-ref r 'id)) (hash-ref saved 'services)) '("tftp-uboot"))
   (check-equal? (map (lambda (r) (hash-ref r 'port)) (hash-ref saved 'endpoints)) '(9000))
   ;; The file on disk is plain JSON a person can read.
   (define on-disk (call-with-input-file (settings-path) read-json))
   (check-equal? (hash-ref on-disk 'theme) "dark")

   ;; A fresh read sees the same values — and the service that was saved
   ;; as running is reported stopped, once, with its id.
   (define again (op-doc 'settings-get))
   (define reread (hash-ref (cdr again) 'settings))
   (check-equal? (hash-ref reread 'theme) "dark")
   (check-equal? (hash-ref reread 'language) "zh")
   (check-true (hash-ref reread 'diagnostics))
   (check-false (hash-ref (car (hash-ref reread 'services)) 'running))
   (define notices (hash-ref (cdr again) 'notices))
   (check-equal? (length notices) 1)
   (check-equal? (hash-ref (car notices) 'key) "services-stopped")
   (check-equal? (hash-ref (car notices) 'detail) '("tftp-uboot"))

   ;; Fields not given keep their value; "false" really means false.
   (define partial (run-op 'settings-set (hash "diagnostics" "false")))
   (check-equal? (car partial) 0)
   (define partial-doc (hash-ref (cdr partial) 'settings))
   (check-false (hash-ref partial-doc 'diagnostics))
   (check-equal? (hash-ref partial-doc 'theme) "dark")
   (check-equal? (hash-ref partial-doc 'language) "zh")))

;; ---- corrupted file → defaults + visible notice, no crash -----------------------

(with-temp-settings
 (lambda ()
   (call-with-output-file #:exists 'replace (settings-path)
     (lambda (out) (displayln "{\"theme\": \"dark\", \"language\"" out)))
   (define doc (op-doc 'settings-get))
   (check-equal? (car doc) 0)
   (check-equal? (hash-ref (hash-ref (cdr doc) 'settings) 'theme) "system")
   (define notices (hash-ref (cdr doc) 'notices))
   (check-equal? (hash-ref (car notices) 'key) "settings-corrupted")
   ;; An unknown schema version is reported the same way instead of
   ;; being guessed at.
   (call-with-output-file #:exists 'replace (settings-path)
     (lambda (out) (displayln "{\"schema\": \"netsmith.settings/9\", \"theme\": \"dark\"}" out)))
   (define unknown (op-doc 'settings-get))
   (check-equal? (hash-ref (hash-ref (cdr unknown) 'settings) 'theme) "system")
   (check-equal? (hash-ref (car (hash-ref (cdr unknown) 'notices)) 'key) "settings-corrupted")
   ;; Saving after a corrupted file replaces it with a valid one.
   (check-equal? (car (run-op 'settings-set (hash "theme" "light"))) 0)
   (define clean (op-doc 'settings-get))
   (check-equal? (hash-ref (cdr clean) 'notices) '())
   (check-equal? (hash-ref (hash-ref (cdr clean) 'settings) 'theme) "light")))

;; ---- hand-edited files never smuggle state into the engine -----------------------

(with-temp-settings
 (lambda ()
   (call-with-output-file #:exists 'replace (settings-path)
     (lambda (out)
       (write-json (hasheq 'schema "netsmith.settings/1"
                           'theme "neon"
                           'language 7
                           'diagnostics "yes"
                           'services (list (hasheq 'id "ok" 'kind "tftp" 'port 69 'root "/srv" 'extra "drop me")
                                           (hasheq 'id "bad" 'kind "gopher" 'port 70000)
                                           "junk")
                           'surprise #t)
                  out)))
   (define s (hash-ref (cdr (op-doc 'settings-get)) 'settings))
   (check-equal? (hash-ref s 'theme) "system")
   (check-equal? (hash-ref s 'language) "system")
   (check-false (hash-ref s 'diagnostics))
   (check-false (hash-has-key? s 'surprise))
   (define rows (hash-ref s 'services))
   (check-equal? (length rows) 1)
   (check-false (hash-has-key? (car rows) 'extra))))

;; ---- invalid input through the agent face is an argument error -------------------

(with-temp-settings
 (lambda ()
   (define bad-theme (run-op 'settings-set (hash "theme" "neon")))
   (check-equal? (car bad-theme) 3)
   (check-equal? (hash-ref (cdr bad-theme) 'error) "err-arg")
   (define bad-bool (run-op 'settings-set (hash "diagnostics" "maybe")))
   (check-equal? (hash-ref (cdr bad-bool) 'error) "err-arg")
   (define bad-json (run-op 'settings-set (hash "services" "[{broken")))
   (check-equal? (hash-ref (cdr bad-json) 'error) "err-arg")
   (define bad-row (run-op 'settings-set (hash "services" "[{\"id\":\"x\",\"kind\":\"tftp\",\"port\":99999,\"root\":\"/\"}]")))
   (check-equal? (hash-ref (cdr bad-row) 'error) "err-arg")
   (define zh (run-op 'settings-set (hash "theme" "neon") #:lang "zh"))
   (check-true (string-contains? (hash-ref (cdr zh) 'message) "参数"))
   ;; Nothing invalid reached the file.
   (check-false (file-exists? (settings-path)))))

;; ---- the table lists both faces -------------------------------------------------

(define table (op-describe-all "en"))
(define names (map (lambda (o) (hash-ref o 'name)) table))
(check-true (and (member "settings-get" names) (member "settings-set" names) #t))
(define set-row (findf (lambda (o) (string=? (hash-ref o 'name) "settings-set")) table))
(check-equal? (hash-ref set-row 'permission) "configure")
(check-true (and (member "services" (map (lambda (p) (hash-ref p 'name)) (hash-ref set-row 'params))) #t))
