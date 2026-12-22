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
           #:window-state #t))

(provide api netsmith-app-id public)
