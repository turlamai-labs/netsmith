#lang racket/base

;; Netsmith desktop entry: glaze runs the shared engine behind the system
;; WebView. Window behavior stays here; product logic stays in
;; shared/engine/ (see AGENTS.md ownership routing).

(require glaze
         racket/runtime-path
         "shared/engine/main.rkt")

(define-runtime-path public "public")

(module+ main
  (run-app #:public-dir public
           #:api api
           #:title "Netsmith"
           #:width 1240
           #:height 820
           #:app-id netsmith-app-id
           #:window-state #t
           ;; The page's theme toggle drives the native window chrome through
           ;; this setter so the title bar and the content never disagree.
           #:on-ready
           (lambda (wv _url)
             (set-shell-appearance-setter!
              (lambda (mode)
                (webview-set-appearance! wv (string->symbol mode)))))))

(provide api netsmith-app-id public)
