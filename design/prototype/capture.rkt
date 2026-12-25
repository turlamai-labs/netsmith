#lang racket/base

;; Prototype capture — opens the design prototype in the real system
;; WebView (same shell as the product) and captures every tool view, the
;; settings page and the first-run state in both themes for review.
;; Fixture data lives in the prototype itself.
;;
;;   racket capture.rkt <output-dir>
;;
;; Prints the capture paths. The prototype accepts ?lang=, ?theme=,
;; ?view= and ?first-run= query parameters so each capture is reproducible.

(require glaze
         racket/file
         racket/format
         racket/runtime-path
         racket/string)

(define-runtime-path here ".")
(define out-dir (if (> (vector-length (current-command-line-arguments)) 0)
                    (vector-ref (current-command-line-arguments) 0)
                    (find-system-path 'temp-dir)))
(make-directory* out-dir)

;; name, extra query beyond lang/theme/view
(define shots-spec
  (list (list "servers" "")
        (list "endpoints" "&open=1")
        (list "ports" "&scan=1")
        (list "addresses" "")
        (list "settings" "")
        ;; First launch: no services, legal defaults, empty state with its
        ;; start action.
        (list "first-run" "&first-run=1")))
(define themes '("dark" "light"))
(define shots '())

(define (wait-until ok? ms)
  (define deadline (+ (current-inexact-milliseconds) ms))
  (let loop ()
    (cond [(ok?) #t]
          [(>= (current-inexact-milliseconds) deadline) #f]
          [else (sleep 0.15) (loop)])))

(define (capture-view wv base name theme extra)
  ;; Navigate on the shell-served URL (not a file:// URL) so the WebView
  ;; reloads the page with the new query.
  (define view (if (string=? name "first-run") "servers" name))
  (define target
    (string-append base (if (regexp-match? #rx"\\?" base) "&" "?")
                   (format "lang=zh&theme=~a&view=~a~a" theme view extra)))
  (webview-navigate wv target)
  ;; The product mirrors a pinned theme to the window chrome; do the same
  ;; so the capture shows what the real window looks like.
  (webview-set-appearance! wv (string->symbol theme))
  (wait-until (lambda () (and (string-contains? (webview-url wv) (format "view=~a" view))
                              (equal? (webview-title wv) "Netsmith · 原型")))
              8000)
  ;; Let the fixture render (scan results paint on a timer).
  (sleep (cond [(equal? name "ports") 1.8] [(equal? name "first-run") 0.5] [else 0.5]))
  (webview-capture! wv (build-path out-dir (format "proto-~a-~a.png" name theme)))
  (set! shots (cons (cons name theme) shots)))

(define-values (_kind stop)
  (run-app #:public-dir here
           #:title "Netsmith · 原型"
           #:width 1860
           #:height 1080
           #:app-id "io.glaze.Netsmith.prototype"
           #:window-state #f
           #:on-ready
           (lambda (wv url)
             (for ([theme (in-list themes)])
               (for ([spec (in-list shots-spec)])
                 (capture-view wv url (car spec) theme (cadr spec))))
             (webview-close wv))))

(void (stop))

(define failed '())
(for ([shot (in-list (reverse shots))])
  (define path (build-path out-dir (format "proto-~a-~a.png" (car shot) (cdr shot))))
  (define ok? (and (file-exists? path) (> (file-size path) 0)))
  (printf "[capture] ~a = ~a\n" path (if ok? "ok" "MISSING"))
  (unless ok? (set! failed (cons path failed))))

(unless (null? failed)
  (eprintf "[capture] missing captures: ~a\n" failed)
  (exit 1))
