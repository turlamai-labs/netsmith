#lang racket/base

;; Non-interactive native-UI acceptance check for Netsmith.
;;
;; Beyond the family scaffold gate (page boots, title and URL commit,
;; window capture), this drives the FIRST-RUN TASK end to end through the
;; real WebView: a loopback listener is opened in the engine process, the
;; page is navigated to `index.html?scan=1&host=127.0.0.1&ports=<port>`
;; (the bootstrap query the frontend understands — family product-acceptance
;; contract; never require a human click), and the engine's own record of
;; the last scan must show the listener's port as open. A planned-tool view
;; follows so the capture shows the honest placeholder state.

(require racket/file
         racket/format
         racket/runtime-path
         racket/string
         racket/tcp
         glaze
         "main.rkt"
         "shared/engine/main.rkt")

(define verdicts '())

(define (wait-until ok? ms)
  (define deadline (+ (current-inexact-milliseconds) ms))
  (let loop ()
    (cond
      [(ok?) #t]
      [(>= (current-inexact-milliseconds) deadline) #f]
      [else (sleep 0.2) (loop)])))

(define (with-query url . pairs)
  (string-append url (if (regexp-match? #rx"\\?" url) "&" "?")
                 (string-join (map (lambda (p) (format "~a=~a" (car p) (cdr p))) pairs) "&")))

;; Racket does not expose the port chosen for port 0: take one from the
;; dynamic range by listening on it.
(define (grab-port)
  (let loop ()
    (define candidate (+ 49152 (random 16384)))
    (with-handlers ([exn:fail:network? (lambda (_) (loop))])
      (begin0 candidate (tcp-listen candidate 4 #t)))))

(define open-port (grab-port))

;; Gate 0: native-shell contract, checked statically so the regression the
;; user hit (product name painted by the title bar AND repeated inside
;; the page; hard-coded dark theme) can never come back unnoticed.
(define-runtime-path public-dir "public")
(define (read-public name) (file->string (build-path public-dir name)))
(define index-html (read-public "index.html"))
(define shared-css (read-public "shared.css"))

(define (absent? pattern text) (not (regexp-match? pattern text)))

(define no-repeated-title?
  (and (absent? #rx"class=\"topbar\"" index-html)
       (absent? #rx"class=\"brand\"" index-html)
       (absent? #rx"class=\"tagline\"" index-html)
       (absent? #rx"<nav[^>]*>\\s*<a[ >]" index-html)))

(define system-theme-followed?
  (and (regexp-match? #rx"color-scheme: light dark" shared-css)
       (absent? #rx"(?m:^\\s*color-scheme: dark;)" shared-css)))

;; The pinned theme must reach the shell: register a recorder, ask the
;; engine to apply a mode, and check the recorder saw exactly that mode.
(define seen-modes '())
(set-shell-appearance-setter! (lambda (mode) (set! seen-modes (cons mode seen-modes))))
(define appearance-reply (set-shell-appearance! "dark"))
(define appearance-mirrored?
  (and (hash-ref appearance-reply 'ok #f)
       (hash-ref appearance-reply 'applied #f)
       (equal? (car seen-modes) "dark")))

(define-values (_kind stop)
  (run-app #:public-dir public
           #:api api
           #:title "Netsmith"
           #:width 1240
           #:height 820
           #:app-id netsmith-app-id
           #:window-state #f
           #:on-ready
           (lambda (wv url)
             ;; The product registers the real setter (main.rkt); mirror
             ;; that here so the capture shows the mirrored chrome too.
             (set-shell-appearance-setter!
              (lambda (mode) (webview-set-appearance! wv (string->symbol mode))))
             ;; Gate 1: the shell commits in the real WebView.
             (define loaded? (wait-until
                               (lambda () (equal? (webview-title wv) "Netsmith"))
                               15000))
             (define boot-url-ok? (and loaded? (equal? (webview-url wv) url)))

             ;; Gate 2: the first-run task. The page performs the Scan action
             ;; by itself; the engine's record must show the open port.
             (define scanned? #f)
             (when loaded?
               (webview-navigate wv (with-query url '(scan . "1")
                                                  `(host . "127.0.0.1")
                                                  `(ports . ,open-port)))
               (wait-until (lambda () (equal? (webview-title wv) "Netsmith")) 10000)
               (set! scanned?
                     (wait-until
                       (lambda ()
                         (define doc (last-scan-result))
                         (and doc (= (hash-ref doc 'open) 1)
                              (= (hash-ref doc 'total) 1)))
                       15000)))

             ;; Steady state: let the result table paint before the capture.
             (when scanned? (sleep 1.0))
             (define shot (and scanned? (webview-capture! wv)))
             (when shot (printf "[verify] scan screenshot = ~a\n" shot))

             ;; Gate 3: a tool that lands later renders its honest placeholder.
             (define planned-shot #f)
             (when loaded?
               (webview-navigate wv (with-query url '(view . "servers")))
               (wait-until (lambda () (equal? (webview-title wv) "Netsmith")) 10000)
               (sleep 0.8)
               (set! planned-shot (webview-capture! wv))
               (when planned-shot
                 (printf "[verify] planned-tool screenshot = ~a\n" planned-shot)))

             (define (shot-ok? path)
               (and path (file-exists? path) (> (file-size path) 0)))
             (set! verdicts
                   (list (cons 'no-repeated-title no-repeated-title?)
                         (cons 'system-theme-followed system-theme-followed?)
                         (cons 'appearance-mirrored appearance-mirrored?)
                         (cons 'page-loaded loaded?)
                         (cons 'url boot-url-ok?)
                         (cons 'first-run-scanned scanned?)
                         (cons 'scan-capture (shot-ok? shot))
                         (cons 'planned-tool-capture (shot-ok? planned-shot))))
             (webview-close wv))))

(void (stop))

(for ([verdict (in-list verdicts)])
  (printf "[verify] ~a = ~a\n" (car verdict) (cdr verdict)))

(unless (and (pair? verdicts) (andmap cdr verdicts))
  (eprintf "[verify] native UI verification failed\n")
  (exit 1))

(displayln "[verify] ALL PASS")
