#lang racket/base

;; Renders assets/icon-512.png from the same geometry as assets/icon.svg
;; (a 4×4 grid of ports, four of them open). The release legs consume the
;; PNG; the SVG is the hand-editable source. Keep both in step.
;;
;; Pure Racket, no racket/draw: shapes are anti-aliased rounded squares
;; rasterised through a signed-distance field, scanlines are deflated with
;; the built-in `file/gzip` deflate, and the PNG envelope (CRC32,
;; Adler32) is written by hand. Deterministic output on every platform.
;;
;;   racket scripts/make-icon.rkt

(require file/gzip
         racket/fixnum
         racket/flonum
         racket/list
         racket/runtime-path)

(define-runtime-path icon-png "../assets/icon-512.png")

(define (fl n) (exact->inexact n))

;; ---- geometry (mirror of assets/icon.svg) ------------------------------
(define size 512)
(define cell 64.0)
(define gap 28.0)
(define radius 14.0)
(define origin (fl/ (fl- (fl size) (fl+ (fl* 4.0 cell) (fl* 3.0 gap))) 2.0))
(define open-cells '((0 1) (3 1) (0 2) (2 3)))

;; rgb triples 0..255, drawn back to front.
(define background '(#x11 #x18 #x20))
(define rim '(#x25 #x31 #x3e))
(define closed '(#x27 #x34 #x3a))
(define open '(#x4f #xb3 #xa9))

(struct shape (cx cy half r rgb) #:transparent)

(define (rounded-square cx cy half r rgb)
  (shape (fl cx) (fl cy) (fl half) (fl r) rgb))

;; Signed distance to an axis-aligned rounded square centred at
;; (cx, cy) with half extent h and corner radius r (negative inside).
(define (sd-rounded-square px py s)
  (define qx (fl- (flabs (fl- px (shape-cx s))) (fl- (shape-half s) (shape-r s))))
  (define qy (fl- (flabs (fl- py (shape-cy s))) (fl- (shape-half s) (shape-r s))))
  (define ox (flmax qx 0.0))
  (define oy (flmax qy 0.0))
  (define outside (flsqrt (fl+ (fl* ox ox) (fl* oy oy))))
  (define inside (flmin (flmax qx qy) 0.0))
  (fl- (fl+ outside inside) (shape-r s)))

;; Coverage of a shape at a pixel centre, 1px anti-aliasing band.
(define (coverage d)
  (flmin 1.0 (flmax 0.0 (fl- 0.5 d))))

(define shapes
  (list (rounded-square 256 256 256 104 background)
        (rounded-square 256 256 248 96 rim)
        (rounded-square 256 256 244 92 background)
        (for*/list ([row (in-range 4)] [col (in-range 4)])
          (define lit? (member (list col row) open-cells))
          (rounded-square (fl+ origin (fl* (fl col) (fl+ cell gap)) (fl/ cell 2.0))
                          (fl+ origin (fl* (fl row) (fl+ cell gap)) (fl/ cell 2.0))
                          (fl/ cell 2.0) radius
                          (if lit? open closed)))))

;; ---- raster ------------------------------------------------------------------
;; Sample at pixel centres; composite back to front with "over".
(define (composite-shape! rgba s)
  (define rgb (shape-rgb s))
  (define (unit c) (fl/ (fl c) 255.0))
  (define r (unit (car rgb)))
  (define g (unit (cadr rgb)))
  (define b (unit (caddr rgb)))
  (for* ([y (in-range size)] [x (in-range size)])
    (define a (coverage (sd-rounded-square (fl+ (fl x) 0.5) (fl+ (fl y) 0.5) s)))
    (unless (fl= a 0.0)
      (define i (fx* 4 (fx+ x (fx* y size))))
      (define da (flvector-ref rgba (fx+ i 3)))
      (define out-a (fl+ a (fl* da (fl- 1.0 a))))
      (when (fl> out-a 0.0)
        (define keep (fl/ (fl* da (fl- 1.0 a)) out-a))
        (define add (fl/ a out-a))
        (for ([k (in-range 3)] [src (in-list (list r g b))])
          (flvector-set! rgba (fx+ i k)
                         (fl+ (fl* src add) (fl* (flvector-ref rgba (fx+ i k)) keep))))
        (flvector-set! rgba (fx+ i 3) out-a)))))

(define rgba (make-flvector (fx* 4 size size) 0.0))
(for ([s (in-list (flatten shapes))])
  (composite-shape! rgba s))

;; ---- PNG encoding -----------------------------------------------------------------
(define crc-table
  (let ([t (make-vector 256)])
    (for ([n (in-range 256)])
      (let loop ([c n] [k 0])
        (if (fx= k 8)
            (vector-set! t n c)
            (loop (fxior (fxrshift (fxand c #xfffffffe) 1)
                         (if (fx= (fxand c 1) 1) #xedb88320 0))
                  (fx+ k 1)))))
    t))

(define (crc32 bstr start end)
  (let loop ([c #xffffffff] [i start])
    (if (fx>= i end)
        (fxxor c #xffffffff)
        (loop (fxxor (fxrshift (fxand c #xfffffffe) 1)
                     (vector-ref crc-table (fxand (fxxor c (bytes-ref bstr i)) #xff)))
              (fx+ i 1)))))

(define (adler32 bstr)
  (let loop ([a 1] [b 0] [i 0])
    (if (fx>= i (bytes-length bstr))
        (fxior (fx* b 65536) a)
        (loop (fxmodulo (fx+ a (bytes-ref bstr i)) 65521)
              (fxmodulo (fx+ b (fxmodulo (fx+ a (bytes-ref bstr i)) 65521)) 65521)
              (fx+ i 1)))))

(define (u32 n) (bytes (fxrshift n 24) (fxrshift (fxand n #xff0000) 16) (fxrshift (fxand n #xff00) 8) (fxand n #xff)))

(define (chunk type data)
  (define body (bytes-append (string->bytes/latin-1 type) data))
  (bytes-append (u32 (bytes-length data)) body (u32 (crc32 body 0 (bytes-length body)))))

;; Raw scanlines: filter byte 0 (none) then RGBA per pixel.
(define raw
  (let ([out (open-output-bytes)])
    (for ([y (in-range size)])
      (write-byte 0 out)
      (for ([x (in-range size)])
        (define i (fx* 4 (fx+ x (fx* y size))))
        (define a (flvector-ref rgba (fx+ i 3)))
        (for ([k (in-range 3)])
          (write-byte (inexact->exact (round (fl* (flvector-ref rgba (fx+ i k)) 255.0))) out))
        (write-byte (inexact->exact (round (fl* a 255.0))) out)))
    (get-output-bytes out)))

;; zlib stream = 0x78 0x9C + raw deflate + Adler32 (big-endian).
(define zlib
  (let ([out (open-output-bytes)])
    (write-byte #x78 out)
    (write-byte #x9c out)
    (deflate (open-input-bytes raw) out)
    (write-bytes (u32 (adler32 raw)) out)
    (get-output-bytes out)))

(define png
  (bytes-append
   (bytes #x89 #x50 #x4e #x47 #x0d #x0a #x1a #x0a)
   (chunk "IHDR" (bytes-append (u32 size) (u32 size) (bytes 8 6 0 0 0)))
   (chunk "IDAT" zlib)
   (chunk "IEND" #"")))

(void (with-output-to-file icon-png #:exists 'truncate/replace
        (lambda () (write-bytes png (current-output-port)))))
(printf "[icon] wrote ~a (~a×~a, ~a bytes)\n" icon-png size size (bytes-length png))
