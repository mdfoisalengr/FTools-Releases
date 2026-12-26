;;; ============================================================
;;;  PCAP v19 (PCAP_v19.lsp) - Pile cap plan details + section generator
;;;  v18 BUG FIXES:
;;;   - Fixed bottom dot spacing in SECTION (X-X) to use bys (matching byd@bys label)
;;;   - Saved and restored DIMLDRBLK in pc:sv / pc:rest to prevent dot-arrow leak on error
;;;   - Made basement bundle bars & mat bottom bar dots relative to cap rebar extents / vemb
;;;   - Added ray-casting point-in-polygon (pc:inpoly) check for pile/column selection
;;;   - Added collision check for bottom rebar callouts (bxd/byd) in SECTION (X-X)
;;;   - Improved pc:autopos & pc:notes offsets for basement section (D-D) to avoid overlap
;;;   - Fixed PCAPL Cancel bug (uses temp copy) and updates existing layer color in drawing
;;;   - Added input validation guards (T, cbot/ctop/cside, plen, lean) and narrow-cap guards
;;;   - Fixed 4-point leader with text in pc:defldr, negative handling in pc:m-2dec, and version strings
;;;  v17 NEW:
;;;   - Removed left/right ClearCover_F blue lines around rebar jali in section
;;;   - Always draw circular ring heads (no arrow) on dot-bar leaders (binder x2, top dot, bottom dot);
;;;     keep normal arrows (no circle) on leaders pointing directly to horizontal bars
;;;   - Added bottom cap jali rebar leaders (bxd + byd) to normal SECTION (X-X)
;;;   - Added 3"x3" CC cover block between each pile head and cap jali bottom (normal & basement sections)
;;;   - Spaced bottom rebar callouts & section title to prevent dimension/text overlap
;;;   - Rotated top rebar text on pile cap plan to vertical (90 deg) centered between both top leaders
;;;  v16 NEW: popup 'Basement slab' -> separate basement section (D-D). Normal plan/section/notes untouched.
;;;  Commands : PCAP  (draw)     PCAPL (layer settings)
;;;  Fixes in v8/v9: see earlier versions
;;;  Changes in v10:
;;;   - FIX  : 'ivs' leaked as global in pc:section (now local)
;;;   - FIX  : spacing = 0 / blank no longer hangs (pc:sp guard)
;;;   - FIX  : saved CAD state always refreshed (stale state after crash)
;;;   - FIX  : pile block entities: colour/lineweight codes in valid DXF order
;;;   - FIX  : selection ignores objects outside the cap, warns on mixed pile sizes
;;;   - NEW  : SMART LEADERS - auto left/right text box, collision avoidance
;;;            between callout texts (landing slides up/down until clear)
;;;   - NEW  : layer lineweights (applied to newly created layers)
;;;   - NEW  : underline under titles (exact width from text bounding box)
;;;   - NEW  : elevation piles drawn with a thinner lineweight
;;; ============================================================
(vl-load-com)

;; ---------- layer table : key  name  color  linetype  lineweight(1/100 mm) ----------
(setq *pc:ly*
 '(( "cap"   "PileCap_F"      160 "Continuous" 50)
   ( "pile"  "Pile_F"         224 "Continuous" 35)
   ( "col"   "Column_F"       1   "Continuous" 50)
   ( "rod"   "Rod_F"          92  "Continuous" 35)
   ( "rodt"  "RodTop_F"       151 "Continuous" 35)
   ( "dot"   "RodDot_F"       2   "Continuous" 35)
   ( "tie"   "Tie_F"          240 "Continuous" 18)
   ( "cover" "ClearCover_F"   5   "Continuous" 13)
   ( "lean"  "LeanConc_F"     193 "Continuous" 13)
   ( "gb"    "Beam_F"         6   "Continuous" 35)
   ( "hatch" "Hatch_F"        8   "Continuous" 9)
   ( "dim"   "Dimension_F"    144 "Continuous" 13)
   ( "txt"   "Text_F"         144 "Continuous" 13)
   ( "ldr"   "Leader_F"       30  "Continuous" 13)
   ( "lvl"   "Level_F"        144 "Continuous" 18)
   ( "note"  "Notes_F"        250 "Continuous" 13)
   ( "box"   "NotesBox_F"     91  "Continuous" 25)
   ( "ttl"   "Title_F"        216 "Continuous" 35)
   ( "sec"   "SectionMark_F"  144 "Continuous" 25)
   ( "soil"  "Soil_F"         150 "Continuous" 9)
   ( "slab"  "Slab_F"         242 "Continuous" 25)
   ( "brk"   "BreakLine_F"    251 "Continuous" 18)))

;; Drawing system (2 options).  Geometry is ALWAYS drawn in INCH units.
;;   0 = Feet-Inch : dimensions / texts as drawn   (3'-0", 4")
;;   1 = Meter     : after drawing, every dimension + text is converted
;;                   feet -> m   (1 ft = 0.300 / 0.3048 / custom m)
;;                   inch -> mm  (inch x 25  : 12" = 300 mm, 3" = 75 mm)
(setq *pc:kf* '(1.0 1.0))
(setq *pc:ul* '("Feet-Inch" "Meter"))

(setq *pc:keys*
 '("mark" "unit" "mconv" "mcustom" "cutat" "ts" "notes" "mesh"
   "T" "lean" "lext" "plen" "pbar" "pcov" "leg" "egl" "plh" "slab"
   "bxd" "bxs" "byd" "bys" "tpd" "tps" "bind" "cld" "cls"
   "cbot" "ctop" "cside" "gbw" "gbd" "gbg" "gbl" "fc" "fy"
   "bmode" "bst" "bsl" "bemb" "bbrk" "bsand" "begl" "bmd" "bms" "bbd" "bbs" "bbb"))

(setq *pc:def*
 '(("mark" . "PC-2") ("unit" . "0") ("mconv" . "0") ("mcustom" . "0.3") ("cutat" . "0") ("ts" . "1") ("notes" . "1") ("mesh" . "0")
   ("T" . "36") ("lean" . "3") ("lext" . "3") ("plen" . "30") ("pbar" . "24") ("pcov" . "3") ("leg" . "18")
   ("egl" . "30") ("plh" . "36") ("slab" . "5")
   ("bxd" . "20") ("bxs" . "5") ("byd" . "16") ("bys" . "4") ("tpd" . "12") ("tps" . "4")
   ("bind" . "12") ("cld" . "12") ("cls" . "4")
   ("cbot" . "6") ("ctop" . "3") ("cside" . "3") ("gbw" . "12") ("gbd" . "20") ("gbg" . "4") ("gbl" . "48")
   ("fc" . "28") ("fy" . "500")
   ("bmode" . "0") ("bst" . "10") ("bsl" . "31") ("bemb" . "30") ("bbrk" . "3") ("bsand" . "5") ("begl" . "84")
   ("bmd" . "12") ("bms" . "4") ("bbd" . "20") ("bbs" . "4") ("bbb" . "0")))

(setq *pc:v* *pc:def*)
(setq *pc:lb* nil)   ; placed leader text boxes (for collision avoidance)

;; ---------- small helpers ----------
(defun pc:L (k) (cadr (assoc k *pc:ly*)))
(defun pc:s (k) (cdr (assoc k *pc:v*)))
(defun pc:n (k) (atof (pc:s k)))
(defun pc:sp (k) (max 0.5 (pc:n k)))            ; spacing guard: never 0 / negative
(defun pc:p3 (p) (list (float (car p)) (float (cadr p)) 0.0))
(defun pc:U (v) (* *pc:k* v))
(defun pc:spt (x y) (list (+ (car *pc:sp*) (* *pc:k* x)) (+ (cadr *pc:sp*) (* *pc:k* y)) 0.0))
(defun pc:ms () (vla-get-modelspace (vla-get-activedocument (vlax-get-acad-object))))
(defun pc:put (k v lst) (if (assoc k lst) (subst (cons k v) (assoc k lst) lst) (append lst (list (cons k v)))))

(defun pc:num (v / s)
  (setq s (rtos v 2 2))
  (if (vl-string-search "." s)
    (setq s (vl-string-right-trim "." (vl-string-right-trim "0" s))))
  s)

(defun pc:metric () (= "1" (pc:s "unit")))
;; texts without a unit mark (dimension overrides): metric mode adds the inch mark so the converter sees it
(defun pc:dtx (v) (if (pc:metric) (strcat (pc:num v) "\"") (pc:num v)))
(defun pc:dstr (v) (strcat (pc:num v) "\""))

(defun pc:ftin (v / f i)
  (setq f (fix (/ v 12.0)) i (- v (* f 12.0)))
  (strcat (itoa f) "'-" (pc:num i) "\""))

(defun pc:rmin (l) (apply 'min l))
(defun pc:rmax (l) (apply 'max l))

;; ---------- polygon scanline helpers (for tapered/polygon caps) ----------
(defun pc:xspan (y poly / n i p1 p2 y1 y2 x1 x2 xs)
  (setq n (length poly) i 0 xs nil)
  (while (< i n)
    (setq p1 (nth i poly)
          p2 (nth (rem (1+ i) n) poly)
          x1 (car p1) y1 (cadr p1)
          x2 (car p2) y2 (cadr p2))
    (if (or (and (<= y1 y) (> y2 y)) (and (<= y2 y) (> y1 y)))
      (setq xs (cons (+ x1 (* (/ (- y y1) (- y2 y1)) (- x2 x1))) xs)))
    (setq i (1+ i)))
  (if xs (cons (apply 'min xs) (apply 'max xs)) (cons (nth 0 *pc:bb*) (nth 2 *pc:bb*))))

(defun pc:yspan (x poly / n i p1 p2 x1 x2 y1 y2 ys)
  (setq n (length poly) i 0 ys nil)
  (while (< i n)
    (setq p1 (nth i poly)
          p2 (nth (rem (1+ i) n) poly)
          x1 (car p1) y1 (cadr p1)
          x2 (car p2) y2 (cadr p2))
    (if (or (and (<= x1 x) (> x2 x)) (and (<= x2 x) (> x1 x)))
      (setq ys (cons (+ y1 (* (/ (- x x1) (- x2 x1)) (- y2 y1))) ys)))
    (setq i (1+ i)))
  (if ys (cons (apply 'min ys) (apply 'max ys)) (cons (nth 1 *pc:bb*) (nth 3 *pc:bb*))))

;; ---------- table setup ----------
(defun pc:init ( / x fnt)
  (if (not (tblsearch "LTYPE" "DASHED"))
    (vl-catch-all-apply
      '(lambda () (command "_.-linetype" "_Load" "DASHED" "acad.lin" "") )))
  (foreach x *pc:ly*
    (if (not (tblsearch "LAYER" (cadr x)))
      (entmake
        (list '(0 . "LAYER") '(100 . "AcDbSymbolTableRecord") '(100 . "AcDbLayerTableRecord")
              (cons 2 (cadr x)) '(70 . 0) (cons 62 (caddr x))
              (cons 6 (if (tblsearch "LTYPE" (cadddr x)) (cadddr x) "Continuous"))
              (cons 370 (if (nth 4 x) (nth 4 x) -3))))))
  (setq fnt (cond ((findfile "swissc.ttf") "swissc.ttf")
                  ((findfile "tt0009m_.ttf") "tt0009m_.ttf")
                  ((findfile "swisscl.ttf") "swisscl.ttf")
                  (T "arial.ttf")))
  (if (not (tblsearch "STYLE" "PCAP_F"))
    (entmake
      (list '(0 . "STYLE") '(100 . "AcDbSymbolTableRecord") '(100 . "AcDbTextStyleTableRecord")
            '(2 . "PCAP_F") '(70 . 0) '(40 . 0.0) '(41 . 0.78) '(50 . 0.0) '(71 . 0)
            '(42 . 0.2) (cons 3 fnt) '(4 . ""))))
  (princ))

;; ---------- full-output preview capture (*pc:pv* = T routes entities to vector_image) ----------
(setq *pc:pv* nil *pc:pv-shapes* nil *pc:pv-blocks* nil *pc:pv-curblk* nil)

(defun pc:pv-col (ly / x)
  (setq x (vl-some '(lambda (r) (if (= (strcase (cadr r)) (strcase ly)) r)) *pc:ly*))
  (if x (caddr x) 7))

(defun pc:pv-add (col dashed pts)
  (if (and pts (> (length pts) 1))
    (if *pc:pv-inblk*
      (setq *pc:pv-curblk* (cons (list col dashed pts) *pc:pv-curblk*))
      (setq *pc:pv-shapes* (cons (list col dashed pts) *pc:pv-shapes*)))))

(defun pc:pv-bulge-pts (p1 p2 b / dx dy d ang r mx my nx ny h cx cy a1 a2 i n pts a)
  (setq dx (- (car p2) (car p1)) dy (- (cadr p2) (cadr p1))
        d (sqrt (+ (* dx dx) (* dy dy))))
  (if (or (< d 1e-6) (< (abs b) 1e-5))
    (list p2)
    (progn
      (setq ang (* 4.0 (atan (abs b)))
            r (/ (* d (+ 1.0 (* b b))) (* 4.0 (abs b)))
            mx (/ (+ (car p1) (car p2)) 2.0)
            my (/ (+ (cadr p1) (cadr p2)) 2.0)
            h (* r (cos (/ ang 2.0)))
            nx (/ (- dy) d) ny (/ dx d))
      (if (< b 0.0) (setq nx (- nx) ny (- ny)))
      (setq cx (+ mx (* nx h)) cy (+ my (* ny h))
            a1 (atan (- (cadr p1) cy) (- (car p1) cx))
            a2 (if (> b 0.0) (+ a1 ang) (- a1 ang))
            n 6 i 1 pts nil)
      (while (<= i n)
        (setq a (+ a1 (* (- a2 a1) (/ (float i) (float n)))))
        (setq pts (append pts (list (list (+ cx (* r (cos a))) (+ cy (* r (sin a)))))))
        (setq i (1+ i)))
      pts)))

(defun pc:pv-pl-pts (pts cl / n i p1 p2 b out)
  (setq n (length pts) i 0 out nil)
  (if (> n 0)
    (progn
      (setq out (list (list (float (car (car pts))) (float (cadr (car pts))))))
      (while (< i (if cl n (1- n)))
        (setq p1 (nth i pts)
              p2 (nth (rem (1+ i) n) pts)
              b (if (and (cdddr p1) (cadddr p1)) (cadddr p1) 0.0))
        (setq out (append out (pc:pv-bulge-pts
                                (list (float (car p1)) (float (cadr p1)))
                                (list (float (car p2)) (float (cadr p2)))
                                b)))
        (setq i (1+ i)))))
  out)

;; "" (default arrow) is rejected by setvar, "." is the way to restore it
(defun pc:ldrset (v)
  (setvar "DIMLDRBLK" (if (= v "") "." v)))

;; ---------- entity makers ----------
(defun pc:line (ly a b)
  (if *pc:pv*
    (progn (pc:pv-add (pc:pv-col ly) nil (list (list (float (car a)) (float (cadr a)))
                                              (list (float (car b)) (float (cadr b))))) nil)
    (entmakex (list '(0 . "LINE") (cons 8 ly) (cons 10 (pc:p3 a)) (cons 11 (pc:p3 b))))))

(defun pc:pl (ly pts cl / d p)
  (if *pc:pv*
    (progn (pc:pv-add (pc:pv-col ly) nil (pc:pv-pl-pts pts cl)) nil)
    (progn
      (setq d (list '(0 . "LWPOLYLINE") '(100 . "AcDbEntity") (cons 8 ly)
                    '(100 . "AcDbPolyline") (cons 90 (length pts)) (cons 70 (if cl 1 0))))
      (foreach p pts
        (setq d (append d (list (cons 10 (list (float (car p)) (float (cadr p)))))))
        (if (and (cdddr p) (/= 0.0 (cadddr p)))
          (setq d (append d (list (cons 42 (cadddr p)))))))
      (entmakex d))))

(defun pc:circ (ly c r / i pts a)
  (if *pc:pv*
    (progn
      (setq i 0 pts nil)
      (while (<= i 18)
        (setq a (* 2.0 pi (/ (float i) 18.0)))
        (setq pts (cons (list (+ (car c) (* r (cos a))) (+ (cadr c) (* r (sin a)))) pts))
        (setq i (1+ i)))
      (pc:pv-add (pc:pv-col ly) nil pts)
      nil)
    (entmakex (list '(0 . "CIRCLE") (cons 8 ly) (cons 10 (pc:p3 c)) (cons 40 r)))))

;; solid filled disc of radius r (zero-hole wide polyline circle; needs FILLMODE 1)
(defun pc:dot (ly c r / i pts a)
  (if *pc:pv*
    (progn
      (setq i 0 pts nil)
      (while (<= i 10)
        (setq a (* 2.0 pi (/ (float i) 10.0)))
        (setq pts (cons (list (+ (car c) (* r (cos a))) (+ (cadr c) (* r (sin a)))) pts))
        (setq i (1+ i)))
      (pc:pv-add (pc:pv-col ly) nil pts)
      nil)
    (entmakex
      (list '(0 . "LWPOLYLINE") '(100 . "AcDbEntity") (cons 8 ly) '(100 . "AcDbPolyline")
            '(90 . 2) '(70 . 1) (cons 43 r)
            (cons 10 (list (- (car c) (/ r 2.0)) (cadr c))) '(42 . 1.0)
            (cons 10 (list (+ (car c) (/ r 2.0)) (cadr c))) '(42 . 1.0)))))

(defun pc:text (ly p s h j / d)
  (if *pc:pv* nil
    (progn
      (setq d (list '(0 . "TEXT") (cons 8 ly) (cons 10 (pc:p3 p)) (cons 40 h) (cons 1 s) '(7 . "PCAP_F")))
      (if j (setq d (append d (list '(72 . 1) (cons 11 (pc:p3 p))))))
      (entmakex d))))

(defun pc:mtext (ly p s h w att)
  (if *pc:pv* nil
    (entmakex
      (list '(0 . "MTEXT") '(100 . "AcDbEntity") (cons 8 ly) '(100 . "AcDbMText")
            (cons 10 (pc:p3 p)) (cons 40 h) (cons 41 w) (cons 71 att) '(72 . 1)
            (cons 1 (strcat "{\\fSwis721 LtCn BT|b0|i0|c0|p34;" s "}")) '(7 . "PCAP_F")))))

;; vertical MTEXT (90 deg CCW, direction vector 0,1,0)
(defun pc:mtext-v (ly p s h w att)
  (if *pc:pv* nil
    (entmakex
      (list '(0 . "MTEXT") '(100 . "AcDbEntity") (cons 8 ly) '(100 . "AcDbMText")
            (cons 10 (pc:p3 p)) (cons 40 h) (cons 41 w) (cons 71 att) '(72 . 1)
            (cons 11 '(0.0 1.0 0.0))
            (cons 1 (strcat "{\\fSwis721 LtCn BT|b0|i0|c0|p34;" s "}")) '(7 . "PCAP_F")))))

;; underline a text entity using its real bounding box (title polish)
(defun pc:uline (e ly gap / o mn mx a b)
  (if (and e (not *pc:pv*))
    (vl-catch-all-apply
      '(lambda ()
         (setq o (vlax-ename->vla-object e))
         (vla-getboundingbox o 'mn 'mx)
         (setq a (vlax-safearray->list mn) b (vlax-safearray->list mx))
         (pc:line ly (list (car a) (- (cadr a) gap)) (list (car b) (- (cadr a) gap)))))))

;; ---------- hatch ----------
(defun pc:hatch (ly ent pat sc ang / ms h arr)
  (if (and ent (not *pc:pv*))
    (vl-catch-all-apply
      '(lambda ()
         (setq ms (pc:ms))
         (setq h (vla-addhatch ms 1 pat :vlax-false))
         (setq arr (vlax-make-safearray vlax-vbobject '(0 . 0)))
         (vlax-safearray-put-element arr 0 (vlax-ename->vla-object ent))
         (vla-appendouterloop h (vlax-make-variant arr))
         (vla-put-patternscale h sc)
         (vla-put-patternangle h ang)
         (vla-put-layer h ly)
         (vla-evaluate h)))))

(defun pc:hbase () (if (= 1 (getvar "MEASUREMENT")) 3.175 0.125))

;; ---------- real dimension ----------
(defun pc:dim (a b loc txt / c)
  ;; zero-length dimension (e.g. cover = 0) is skipped instead of raising an error
  (if (> (distance (pc:p3 a) (pc:p3 b)) (* 1e-4 *pc:k*))
    (if *pc:pv*
      (progn
        (setq c (pc:pv-col (pc:L "dim")))
        (if (> (abs (- (car a) (car b))) (abs (- (cadr a) (cadr b))))
          (progn
            (pc:pv-add c nil (list (list (car a) (cadr loc)) (list (car b) (cadr loc))))
            (pc:pv-add c nil (list (list (car a) (cadr a)) (list (car a) (cadr loc))))
            (pc:pv-add c nil (list (list (car b) (cadr b)) (list (car b) (cadr loc)))))
          (progn
            (pc:pv-add c nil (list (list (car loc) (cadr a)) (list (car loc) (cadr b))))
            (pc:pv-add c nil (list (list (car a) (cadr a)) (list (car loc) (cadr a))))
            (pc:pv-add c nil (list (list (car b) (cadr b)) (list (car loc) (cadr b)))))))
      (progn
        (setvar "CLAYER" (pc:L "dim"))
        (setvar "DIMTAD" 1)
        (if txt
          (command "_.dimlinear" (pc:p3 a) (pc:p3 b) "_T" txt (pc:p3 loc))
          (command "_.dimlinear" (pc:p3 a) (pc:p3 b) (pc:p3 loc)))))))

(defun pc:dimstyle ( / u inch)
  (setq u (atoi (pc:s "unit")))
  (setq inch T)
  (setvar "DIMSCALE" 1.0)
  (setvar "DIMTXT"  (pc:U (* 3.5 (pc:n "ts"))))
  (setvar "DIMASZ"  (pc:U (* 2.0 (pc:n "ts"))))
  (setvar "DIMEXE"  (pc:U 1.5))
  (setvar "DIMEXO"  (pc:U 1.0))
  (setvar "DIMGAP"  (pc:U 1.0))
  (setvar "DIMCEN"  0.0)
  (setvar "DIMTAD"  1)
  (setvar "DIMTIH"  0)
  (setvar "DIMTOH"  0)
  (setvar "DIMTIX"  0)
  (setvar "DIMCLRD" 144)
  (setvar "DIMCLRE" 144)
  (setvar "DIMCLRT" 144)
  (setvar "DIMZIN"  0)
  (setvar "DIMDEC"  0)
  (setvar "DIMLUNIT" (if inch 4 2))
  (setvar "DIMFRAC" 0)
  (setvar "DIMLFAC" 1.0)
  (setvar "DIMTXSTY" "PCAP_F")
  (if (tblsearch "DIMSTYLE" "PCAP_F")
    (command "_.-dimstyle" "_Save" "PCAP_F" "_Yes")
    (command "_.-dimstyle" "_Save" "PCAP_F"))
  (command "_.-dimstyle" "_Restore" "PCAP_F"))

;; ============================================================
;;  SMART LEADER CALLOUTS
;;   - straight L-shape AutoCAD LEADER objects (text on the correct side)
;;   - estimated text box is registered in *pc:lb*
;;   - if a new text box would overlap an earlier one, the landing point
;;     slides up / down (+1, -1, +2, -2 ... steps) until the spot is free
;; ============================================================
(defun pc:defldr (pts txt / oldly)
  (if *pc:pv*
    (pc:pv-add (pc:pv-col (pc:L "ldr")) nil (mapcar '(lambda (q) (list (float (car q)) (float (cadr q)))) pts))
    (progn
  (setq oldly (getvar "CLAYER"))
  (setvar "CLAYER" (pc:L "ldr"))
  (if txt
    (cond
      ((= (length pts) 2)
       (command "_.leader" (pc:p3 (nth 0 pts)) (pc:p3 (nth 1 pts)) "" txt ""))
      ((= (length pts) 3)
       (command "_.leader" (pc:p3 (nth 0 pts)) (pc:p3 (nth 1 pts)) (pc:p3 (nth 2 pts)) "" txt ""))
      ((= (length pts) 4)
       (command "_.leader" (pc:p3 (nth 0 pts)) (pc:p3 (nth 1 pts)) (pc:p3 (nth 2 pts)) (pc:p3 (nth 3 pts)) "" txt "")))
    (cond
      ((= (length pts) 2)
       (command "_.leader" (pc:p3 (nth 0 pts)) (pc:p3 (nth 1 pts)) "" "" "_N"))
      ((= (length pts) 3)
       (command "_.leader" (pc:p3 (nth 0 pts)) (pc:p3 (nth 1 pts)) (pc:p3 (nth 2 pts)) "" "" "_N"))
      ((= (length pts) 4)
       (command "_.leader" (pc:p3 (nth 0 pts)) (pc:p3 (nth 1 pts)) (pc:p3 (nth 2 pts)) (pc:p3 (nth 3 pts)) "" "" "_N"))))
  (setvar "CLAYER" oldly))))

;; estimated text width (condensed style, deliberately a bit generous)
(defun pc:tw (s th) (* th 0.62 (strlen s)))

;; estimated text box (x1 y1 x2 y2) for a landing point; side from arrow centroid ax
(defun pc:lbox (landing s th ax / w pad m lx y)
  (setq w (pc:tw s th) pad th m (* 0.5 th) lx (car landing) y (cadr landing))
  (if (>= lx ax)
    (list (- lx m) (- y (* 0.9 th)) (+ lx pad w m) (+ y (* 0.9 th)))
    (list (- lx pad w m) (- y (* 0.9 th)) (+ lx m) (+ y (* 0.9 th)))))

(defun pc:lbhit (bx / r hit)
  (setq hit nil)
  (foreach r *pc:lb*
    (if (and (< (nth 0 bx) (nth 2 r)) (> (nth 2 bx) (nth 0 r))
             (< (nth 1 bx) (nth 3 r)) (> (nth 3 bx) (nth 1 r)))
      (setq hit T)))
  hit)

;; arrows = list of arrow-tip points, landing = preferred text point, txt, th = text height
(defun pc:call (arrows landing txt th / a dx pts oldtad oldasz oldtxt i ax land0 cand bx n off step)
  (setq oldtad (getvar "DIMTAD")
        oldasz (getvar "DIMASZ")
        oldtxt (getvar "DIMTXT"))
  (setvar "DIMTAD" 0)
  (setvar "DIMASZ" (pc:U (* 1.5 (pc:n "ts"))))
  (setvar "DIMTXT" th)
  ;; --- smart placement
  (setq ax (/ (apply '+ (mapcar 'car arrows)) (float (length arrows)))
        land0 landing
        step (* 1.8 th)
        n 0
        cand land0
        bx (pc:lbox cand (if txt txt "") th ax))
  (while (and (< n 30) (pc:lbhit bx))
    (setq off  (* step (1+ (/ n 2)) (if (= 0 (rem n 2)) 1 -1))
          cand (list (car land0) (+ (cadr land0) off))
          bx   (pc:lbox cand (if txt txt "") th ax)
          n    (1+ n)))
  (setq landing cand)
  (setq *pc:lb* (cons bx *pc:lb*))
  ;; --- draw (L-shape: vertical from arrow, then horizontal to landing)
  (setq i 0)
  (foreach a arrows
    (setq dx (- (car landing) (car a)))
    (cond
      ((< (abs (- (cadr a) (cadr landing))) (pc:U 0.5))
       (setq pts (list a landing)))
      ((> (abs dx) (pc:U 1.0))
       (setq pts (list a (list (car a) (cadr landing)) landing)))
      (T
       (setq pts (list a landing))))
    (pc:defldr pts (if (= i 0) txt nil))
    (setq i (1+ i)))
  (setvar "DIMTAD" oldtad)
  (setvar "DIMASZ" oldasz)
  (setvar "DIMTXT" oldtxt))

;; ============================================================
;;  PILE BLOCK BUILDER
;;   - Cut & Elevation piles have IDENTICAL geometry on same layers
;;   - Elevation piles use Gray color (8) and thinner lineweight
;;   - Circular piles ("CIRC") get SPIRAL ties; Rectangular ("RECT") get straight ties
;;   - Pile head extends into cap by 'vpcov' above CC (y=0)
;; ============================================================
(defun pc:bline (ly a b col / c)
  (if *pc:pv*
    (progn
      (setq c (if (and col (assoc 62 col)) (cdr (assoc 62 col)) (pc:pv-col ly)))
      (pc:pv-add c nil (list (list (float (car a)) (float (cadr a)))
                             (list (float (car b)) (float (cadr b))))))
    (entmake (append (list '(0 . "LINE") (cons 8 ly)) col
                     (list (cons 10 (pc:p3 a)) (cons 11 (pc:p3 b)))))))

(defun pc:make-pile-block (r vlean vplen vpbar vpcov iscut pshape / base i bname bx yy xm ybrk
                                                                   col_ent d sp_pts pitch xl_b xr_b pt ybot)
  (setq base (strcat "PCAP_PILE_" (if iscut "CUT_" "ELEV_") pshape "_"
                     (pc:num (* 2.0 r)) "_" (pc:num vplen) "_" (pc:num vpbar) "_" (pc:num vpcov))
        i 1 bname base)
  (if (or *pc:pv* (not (tblsearch "BLOCK" bname)))
    (progn
      (setq col_ent (if iscut nil (list '(62 . 8) '(370 . 13))))
  (setq ybot (- (+ vlean vplen)))
  (if *pc:pv* (setq *pc:pv-curblk* nil *pc:pv-inblk* T) (entmake (list '(0 . "BLOCK") (cons 2 bname) '(70 . 0) '(10 0.0 0.0 0.0))))
  ;; pile outline (extends up to +vpcov inside the cap)
  (pc:bline (pc:L "pile") (list (pc:U (- r)) (pc:U vpcov)) (list (pc:U (- r)) (pc:U ybot)) col_ent)
  (pc:bline (pc:L "pile") (list (pc:U r) (pc:U vpcov)) (list (pc:U r) (pc:U ybot)) col_ent)
  ;; pile head top cap line at y = vpcov
  (pc:bline (pc:L "pile") (list (pc:U (- r)) (pc:U vpcov)) (list (pc:U r) (pc:U vpcov)) col_ent)
  ;; bottom zigzag break line
  (setq ybrk ybot xm 0.0)
  (if *pc:pv*
    (pc:pv-add (pc:pv-col (pc:L "brk")) nil
      (list (list (pc:U (- (- r) 2.0)) (pc:U ybrk)) (list (pc:U (- xm 2.0)) (pc:U ybrk))
            (list (pc:U (- xm 0.7)) (pc:U (+ ybrk 1.75))) (list (pc:U (+ xm 0.7)) (pc:U (- ybrk 1.75)))
            (list (pc:U (+ xm 2.0)) (pc:U ybrk)) (list (pc:U (+ r 2.0)) (pc:U ybrk))))
  (entmake (append (list '(0 . "LWPOLYLINE") '(100 . "AcDbEntity") (cons 8 (pc:L "brk")))
                     col_ent
                     (list '(100 . "AcDbPolyline") '(90 . 6) '(70 . 0)
                           (cons 10 (list (pc:U (- (- r) 2.0)) (pc:U ybrk)))
                           (cons 10 (list (pc:U (- xm 2.0)) (pc:U ybrk)))
                           (cons 10 (list (pc:U (- xm 0.7)) (pc:U (+ ybrk 1.75))))
                           (cons 10 (list (pc:U (+ xm 0.7)) (pc:U (- ybrk 1.75))))
                           (cons 10 (list (pc:U (+ xm 2.0)) (pc:U ybrk)))
                           (cons 10 (list (pc:U (+ r 2.0)) (pc:U ybrk)))))))
  ;; 3 vertical pile bars
  (foreach bx (list (+ (- r) 2.8) 0.0 (- r 2.8))
    (pc:bline (pc:L "rod") (list (pc:U bx) (pc:U ybot)) (list (pc:U bx) (pc:U vpbar)) col_ent))
  ;; ties: spiral helix for CIRCULAR piles, straight horizontal ties for RECTANGULAR piles
  (setq xl_b (+ (- r) 2.8) xr_b (- r 2.8) pitch 5.0)
  (if (= pshape "CIRC")
    (progn
      (setq yy (- 3.0 (+ vlean vplen)) sp_pts nil)
      (while (< yy (- vpcov 1.0))
        (setq sp_pts (append sp_pts (list (list (pc:U xl_b) (pc:U yy)))))
        (if (< (+ yy (/ pitch 2.0)) (- vpcov 0.5))
          (setq sp_pts (append sp_pts (list (list (pc:U xr_b) (pc:U (+ yy (/ pitch 2.0))))))))
        (setq yy (+ yy pitch)))
      (if (> (length sp_pts) 1)
        (progn
          (setq d (append (list '(0 . "LWPOLYLINE") '(100 . "AcDbEntity") (cons 8 (pc:L "tie")))
                          col_ent
                          (list '(100 . "AcDbPolyline") (cons 90 (length sp_pts)) '(70 . 0))))
          (foreach pt sp_pts
            (setq d (append d (list (cons 10 pt)))))
          (if *pc:pv*
            (pc:pv-add (pc:pv-col (pc:L "tie")) nil sp_pts)
            (entmake d)))))
    (progn
      (setq yy (- 3.0 (+ vlean vplen)))
      (while (< yy (- vpcov 1.0))
        (pc:bline (pc:L "tie") (list (pc:U xl_b) (pc:U yy)) (list (pc:U xr_b) (pc:U yy)) col_ent)
        (setq yy (+ yy pitch)))))
  (if *pc:pv*
    (progn (setq *pc:pv-blocks* (cons (cons bname (reverse *pc:pv-curblk*)) *pc:pv-blocks*))
           (setq *pc:pv-curblk* nil *pc:pv-inblk* nil))
    (entmake '((0 . "ENDBLK"))))))
  bname)

(defun pc:insert-block (bname pt / blk sh)
  (if *pc:pv*
    (progn
      (setq blk (cdr (assoc bname *pc:pv-blocks*)))
      (foreach sh blk
        (pc:pv-add (car sh) (cadr sh)
                   (mapcar '(lambda (q) (list (+ (car q) (car pt)) (+ (cadr q) (cadr pt)))) (caddr sh)))))
    (entmakex (list '(0 . "INSERT") (cons 8 (pc:L "pile")) (cons 2 bname) (cons 10 (pc:p3 pt))))))

;; ============================================================
;;  DIALOG
;; ============================================================
(defun pc:eb (key lbl w)
  (strcat ": edit_box { key = \"" key "\"; label = \"" lbl "\"; edit_width = " (itoa w) "; }"))

(defun pc:dcl-write ( / f h s)
  (setq f (vl-filename-mktemp "pcap" nil ".dcl"))
  (setq h (open f "w"))
  (foreach s
    (list
      "pcap : dialog { label = \"Pile Cap Generator (FCAPS)\";"
      ": text { key = \"info\"; label = \"\"; width = 108; }"
      ": row {"
      ": column {"
      ": row {"
      "  : boxed_column { label = \"General\";"
      (pc:eb "mark" "Pile cap mark" 10)
      "    : popup_list { key = \"unit\"; label = \"Drawing system\"; edit_width = 14; }"
      "    : popup_list { key = \"mconv\"; label = \"Meter : 1 ft =\"; edit_width = 14; }"
      "    : popup_list { key = \"cutat\"; label = \"Section cut through\"; edit_width = 14; }"
      (pc:eb "mcustom" "Custom: metre per 1 ft" 6)
      (pc:eb "ts" "Text scale" 6)
      "    : toggle { key = \"mesh\"; label = \"Plan: full rod mesh (off = sample bars)\"; }"
      "    : toggle { key = \"notes\"; label = \"Draw notes and materials block\"; }"
      "  }"
      "  : boxed_column { label = \"Pile cap and levels (inch)\";"
      (pc:eb "T" "Pile cap thickness" 6)
      (pc:eb "lean" "Lean concrete (CC) thick" 6)
      (pc:eb "lext" "Lean extension each side" 6)
      (pc:eb "plen" "Pile length drawn" 6)
      (pc:eb "pbar" "Pile bar embed in cap" 6)
      (pc:eb "pcov" "Pile embed in cap above CC" 6)
      (pc:eb "egl" "Cap top to E.G.L" 6)
      (pc:eb "plh" "E.G.L to P.L" 6)
      (pc:eb "slab" "On-grade slab thick" 6)
      "  }"
      "}"
      ": row {"
      "  : boxed_column { label = \"Reinforcement (dia mm , spacing inch)\";"
      ": row {" (pc:eb "bxd" "Bottom X dia" 5) (pc:eb "bxs" "@" 5) "}"
      ": row {" (pc:eb "byd" "Bottom Y dia" 5) (pc:eb "bys" "@" 5) "}"
      ": row {" (pc:eb "tpd" "Top bar dia" 5) (pc:eb "tps" "@" 5) "}"
      ": row {" (pc:eb "cld" "Column tie dia" 5) (pc:eb "cls" "@" 5) "}"
      (pc:eb "bind" "Binder dia" 5)
      (pc:eb "leg" "Column bar leg length (inch)" 5)
      "  }"
      "  : boxed_column { label = \"Cover, grade beam, materials\";"
      (pc:eb "cbot" "Clear cover bottom (above CC)" 5)
      (pc:eb "ctop" "Clear cover top" 5)
      (pc:eb "cside" "Clear cover side" 5)
      (pc:eb "gbw" "GB width" 5)
      (pc:eb "gbd" "GB depth" 5)
      (pc:eb "gbg" "GB bottom above E.G.L" 5)
      (pc:eb "gbl" "GB length drawn" 5)
      ": row {" (pc:eb "fc" "fc' MPa" 5) (pc:eb "fy" "fy MPa" 5) "}"
      "  }"
      "}"
      ": boxed_column { label = \"Basement slab (separate section D-D, inch)\";"
      "  : popup_list { key = \"bmode\"; label = \"Basement slab\"; edit_width = 30; }"
      "  : row {"
      "    : column {"
      (pc:eb "bst" "Mat slab thickness" 5)
      (pc:eb "bsl" "Slab length beyond cap" 5)
      (pc:eb "bemb" "Bottom bar embed in cap" 5)
      (pc:eb "bbrk" "Brick wall thickness" 5)
      (pc:eb "bsand" "Compacted sand thick" 5)
      (pc:eb "begl" "Cap top to E.G.L (basement)" 5)
      "    }"
      "    : column {"
      (pc:eb "bmd" "Mat bar dia (mm)" 5)
      (pc:eb "bms" "Mat bar spacing (inch)" 5)
      (pc:eb "bbd" "Cap bottom bar dia (mm)" 5)
      (pc:eb "bbs" "Cap bottom bar spacing" 5)
      (pc:eb "bbb" "Bundle bar dia (0 = none)" 5)
      "    }"
      "  }"
      "}"
      "}"
      ": column {"
      "  : boxed_column { label = \"Live preview - Full AutoCAD Output\";"
      "    : image { key = \"prev_full\"; width = 56; height = 29; color = -2; }"
      "    : text { key = \"prev_full_info\"; label = \"\"; width = 56; }"
      "  }"
      "}"
      "}"
      "ok_cancel;"
      "}")
    (write-line s h))
  (close h)
  f)

(defun pc:mper ( / k v)
  ;; metres in one foot : 0 = 0.300 , 1 = 0.3048 , 2 = custom
  (setq k (pc:s "mconv"))
  (cond
    ((= k "1") 0.3048)
    ((= k "2")
     (setq v (pc:n "mcustom"))
     (if (and (> v 0.0) (< v 10.0)) v
       (progn (princ "\n[PCAP] Custom value is not valid, 1 ft = 0.300 m used.") 0.3)))
    (T 0.3)))

;; ---------- live preview inside dialog (FPI-style vector_image) ----------
(defun pc:imgline (p1 p2 col dashed / dx dy dist pos stop)
  (if dashed
    (progn
      (setq dx (- (car p2) (car p1)) dy (- (cadr p2) (cadr p1)))
      (setq dist (sqrt (+ (* dx dx) (* dy dy))))
      (setq pos 0.0)
      (while (< pos dist)
        (setq stop (min dist (+ pos 6.0)))
        (vector_image
          (fix (+ (car p1) (* dx (/ pos dist)))) (fix (+ (cadr p1) (* dy (/ pos dist))))
          (fix (+ (car p1) (* dx (/ stop dist)))) (fix (+ (cadr p1) (* dy (/ stop dist))))
          col)
        (setq pos (+ pos 10.0))))
    (vector_image (fix (car p1)) (fix (cadr p1)) (fix (car p2)) (fix (cadr p2)) col)))

(defun pc:render-prev (key shapes / w h xs ys sh pt xmin xmax ymin ymax sc xo yo prv cur)
  (setq w (dimx_tile key) h (dimy_tile key))
  (foreach sh shapes
    (foreach pt (caddr sh)
      (setq xs (cons (car pt) xs) ys (cons (cadr pt) ys))))
  (start_image key)
  (fill_image 0 0 w h -2)
  (if xs
    (progn
      (setq xmin (apply 'min xs) xmax (apply 'max xs))
      (setq ymin (apply 'min ys) ymax (apply 'max ys))
      (setq sc (min (/ (- w 16.0) (max (- xmax xmin) 0.000001))
                    (/ (- h 16.0) (max (- ymax ymin) 0.000001))))
      (setq xo (/ (- w (* sc (- xmax xmin))) 2.0))
      (setq yo (/ (- h (* sc (- ymax ymin))) 2.0))
      (foreach sh shapes
        (setq prv nil)
        (foreach pt (caddr sh)
          (setq cur (list (+ xo (* sc (- (car pt) xmin)))
                          (- h yo (* sc (- (cadr pt) ymin)))))
          (if prv (pc:imgline prv cur (car sh) (cadr sh)))
          (setq prv cur)))))
  (end_image))

(defun pc:tile-n (key def / s v)
  (setq s (get_tile key))
  (if (and s (/= s ""))
    (progn (setq v (atof s)) (if (= v 0.0) (if (= s "0") 0.0 def) v))
    def))

(defun pc:pcircle (cx cy r n / pts i a)
  (setq pts nil i 0)
  (while (<= i n)
    (setq a (* 2.0 pi (/ (float i) (float n))))
    (setq pts (cons (list (+ cx (* r (cos a))) (+ cy (* r (sin a)))) pts))
    (setq i (1+ i)))
  pts)

(defun pc:prect (x1 y1 x2 y2)
  (list (list x1 y1) (list x2 y1) (list x2 y2) (list x1 y2) (list x1 y1)))

(defun pc:pv-sync ( / k val)
  (foreach k *pc:keys*
    (setq val (get_tile k))
    (if (and val (/= val ""))
      (setq *pc:v* (pc:put k val *pc:v*)))))

(defun pc:prev-upd ( / sv_v sv_k sv_lb sv_ob sv_sp sv_yc bmode r perr)
  (if *pc:bb*
    (progn
      (setq sv_v *pc:v* sv_k *pc:k* sv_lb *pc:lb* sv_ob *pc:ob* sv_sp *pc:sp* sv_yc *pc:yc*)
      (pc:pv-sync)
      (setq bmode (= "1" (pc:s "bmode")))
      (setq *pc:k* 1.0 *pc:lb* nil *pc:ob* nil
            *pc:pv* T *pc:pv-shapes* nil *pc:pv-blocks* nil *pc:pv-curblk* nil)
      ;; Run the EXACT same pipeline as pc:draw: Plan -> autopos -> Section (X-X or D-D)
      (setq *pc:yc*
        (if (= "0" (pc:s "cutat"))
          (cadr (car (vl-sort *pc:piles* '(lambda (a b) (> (cadr a) (cadr b))))))
          (cadr (car *pc:cols*))))
      (setq *pc:pv-inblk* nil perr nil)
      (setq r (vl-catch-all-apply 'pc:plan nil))
      (if (vl-catch-all-error-p r) (setq perr (vl-catch-all-error-message r)))
      (pc:autopos)
      (setq *pc:lb* nil)
      (setq r (vl-catch-all-apply (if bmode 'pc:bsection 'pc:section) nil))
      (if (vl-catch-all-error-p r) (setq perr (vl-catch-all-error-message r)))
      (setq *pc:pv* nil *pc:pv-curblk* nil)
      (pc:render-prev "prev_full" (reverse *pc:pv-shapes*))
      (set_tile "prev_full_info"
        (if perr (strcat "PREVIEW ERROR: " perr)
        (strcat "FULL OUTPUT | Plan + "
                (if bmode "SECTION D-D (Basement)" "SECTION X-X (Normal)")
                " | T=" (pc:s "T") "\" | CC=" (pc:s "lean") "\" | Sand=" (pc:s "bsand") "\"")))
      (setq *pc:v* sv_v *pc:k* sv_k *pc:lb* sv_lb *pc:ob* sv_ob *pc:sp* sv_sp *pc:yc* sv_yc
            *pc:pv-shapes* nil *pc:pv-blocks* nil)))
  (princ))

(defun pc:upd ( / k m)
  (setq m (= "1" (get_tile "unit")))
  (mode_tile "mconv" (if m 0 1))
  (mode_tile "mcustom" (if (and m (= "2" (get_tile "mconv"))) 0 1))
  (setq k 1.0)
  (set_tile "info"
    (strcat "Piles: " (itoa (length *pc:piles*)) " (" (cadddr (car *pc:piles*)) ")   Columns: " (itoa (length *pc:cols*))
            "   Cap: " (pc:num (/ *pc:W* k)) " x " (pc:num (/ *pc:D* k)) " in   Pile size: "
            (pc:num (/ (* 2.0 (caddr (car *pc:piles*))) k)) " in")))

(defun pc:bupd ( / on k)
  ;; basement fields are active only when the popup says "With basement slab"
  (setq on (= "1" (get_tile "bmode")))
  (foreach k '("bst" "bsl" "bemb" "bbrk" "begl" "bmd" "bms" "bbd" "bbs" "bbb")
    (mode_tile k (if on 0 1)))
  (pc:prev-upd))

(defun pc:save ( / k)
  (foreach k *pc:keys*
    (setq *pc:v* (pc:put k (get_tile k) *pc:v*))))

(defun pc:dialog ( / f id ok k)
  (setq f (pc:dcl-write))
  (setq id (load_dialog f))
  (if (not (new_dialog "pcap" id))
    (progn (princ "\nCannot open the dialog.") nil)
    (progn
      (foreach k *pc:keys*
        (if (not (member k '("unit" "cutat" "mconv" "bmode")))
          (set_tile k (pc:s k))))
      (start_list "unit")  (mapcar 'add_list *pc:ul*) (end_list)
      (start_list "mconv") (mapcar 'add_list '("0.300 m" "0.3048 m" "Custom")) (end_list)
      (set_tile "mconv" (pc:s "mconv"))
      (start_list "cutat") (mapcar 'add_list '("Pile centre line" "Column centre line")) (end_list)
      (set_tile "unit" (pc:s "unit"))
      (set_tile "cutat" (pc:s "cutat"))
      (start_list "bmode") (mapcar 'add_list '("Normal section X-X" "Basement slab section D-D (instead of X-X)")) (end_list)
      (set_tile "bmode" (pc:s "bmode"))
      (pc:upd)
      (pc:bupd)
      (pc:prev-upd)
      (action_tile "bmode" "(pc:bupd)")
      (action_tile "cutat" "(pc:prev-upd)")
      (action_tile "mesh" "(pc:prev-upd)")
      (action_tile "unit" "(pc:upd)")
      (action_tile "mconv" "(pc:upd)")
      (foreach k '("T" "lean" "lext" "plen" "pcov" "egl" "plh" "cbot" "ctop" "cside"
                   "bst" "bsl" "bbrk" "bsand" "begl")
        (action_tile k "(pc:prev-upd)"))
      (action_tile "accept" "(pc:save) (done_dialog 1)")
      (action_tile "cancel" "(done_dialog 0)")
      (setq ok (start_dialog))
      (unload_dialog id)
      (vl-file-delete f)
      (= ok 1))))

;; ---------- layer settings dialog ----------
(defun pc:ldcl ( / f h s)
  (setq f (vl-filename-mktemp "pcapl" nil ".dcl"))
  (setq h (open f "w"))
  (foreach s
    '("pcapl : dialog { label = \"PCAP layer settings\";"
      " : popup_list { key = \"lay\"; label = \"Element\"; edit_width = 18; }"
      " : edit_box { key = \"nm\"; label = \"Layer name\"; edit_width = 22; }"
      " : edit_box { key = \"cl\"; label = \"Colour number\"; edit_width = 6; }"
      " : button { key = \"setb\"; label = \"Set this layer\"; }"
      " ok_cancel;"
      "}")
    (write-line s h))
  (close h)
  f)

(defun pc:lshow ( / x)
  (setq x (nth (atoi (get_tile "lay")) *pc:ly-tmp*))
  (set_tile "nm" (cadr x))
  (set_tile "cl" (itoa (caddr x))))

(defun pc:lset ( / i x nm cl nx)
  (setq i (atoi (get_tile "lay")))
  (setq x (nth i *pc:ly-tmp*))
  (setq nm (get_tile "nm") cl (atoi (get_tile "cl")))
  (if (= nm "") (setq nm (cadr x)))
  (if (or (< cl 1) (> cl 255)) (setq cl (caddr x)))
  (setq nx (list (car x) nm cl (cadddr x) (nth 4 x)))
  (setq *pc:ly-tmp* (pc:repl *pc:ly-tmp* i nx)))

(defun pc:lapply ( / x lo d)
  (foreach x *pc:ly*
    (if (setq lo (tblobjname "LAYER" (cadr x)))
      (progn
        (setq d (entget lo))
        (setq d (if (assoc 62 d) (subst (cons 62 (caddr x)) (assoc 62 d) d) (append d (list (cons 62 (caddr x))))))
        (if (nth 4 x)
          (setq d (if (assoc 370 d) (subst (cons 370 (nth 4 x)) (assoc 370 d) d) (append d (list (cons 370 (nth 4 x)))))))
        (entmod d))))
  (vl-catch-all-apply '(lambda () (command "_.regen"))))

(defun pc:repl (lst i v / r n x)
  (setq r nil n 0)
  (foreach x lst
    (setq r (cons (if (= n i) v x) r) n (1+ n)))
  (reverse r))

(defun c:FCAPL ( / f id ok)
  (setq *pc:ly-tmp* (mapcar '(lambda (x) (append x nil)) *pc:ly*))
  (setq f (pc:ldcl))
  (setq id (load_dialog f))
  (if (new_dialog "pcapl" id)
    (progn
      (start_list "lay") (mapcar 'add_list (mapcar 'car *pc:ly-tmp*)) (end_list)
      (set_tile "lay" "0")
      (pc:lshow)
      (action_tile "lay" "(pc:lshow)")
      (action_tile "setb" "(pc:lset)")
      (action_tile "accept" "(pc:lset) (done_dialog 1)")
      (action_tile "cancel" "(done_dialog 0)")
      (setq ok (start_dialog))
      (unload_dialog id)
      (vl-file-delete f)
      (if (= ok 1)
        (progn
          (setq *pc:ly* *pc:ly-tmp*)
          (pc:lapply)
          (princ "\nPCAP layer settings updated.")))
      (setq *pc:ly-tmp* nil)))
  (princ))

;; ============================================================
;;  SELECTION (supports CIRCLE or LWPOLYLINE piles)
;;   v10: objects whose centre is outside the cap are ignored,
;;        rectangular piles must be (near) square, mixed sizes are warned
;; ============================================================
(defun pc:ptsof (e)
  (mapcar 'cdr (vl-remove-if-not '(lambda (x) (= (car x) 10)) (entget e))))

(defun pc:bbox (pts)
  (list (apply 'min (mapcar 'car pts))  (apply 'min (mapcar 'cadr pts))
        (apply 'max (mapcar 'car pts))  (apply 'max (mapcar 'cadr pts))))

(defun pc:inbb (x y bb)
  (and (>= x (nth 0 bb)) (<= x (nth 2 bb)) (>= y (nth 1 bb)) (<= y (nth 3 bb))))

(defun pc:inpoly (x y poly / n i p1 p2 x1 y1 x2 y2 inside)
  (setq n (length poly))
  (if (< n 3)
    T
    (progn
      (setq i 0 inside nil)
      (while (< i n)
        (setq p1 (nth i poly)
              p2 (nth (rem (1+ i) n) poly)
              x1 (car p1) y1 (cadr p1)
              x2 (car p2) y2 (cadr p2))
        (if (and (or (and (<= y1 y) (> y2 y)) (and (<= y2 y) (> y1 y)))
                 (< x (+ x1 (* (/ (- y y1) (- y2 y1)) (- x2 x1)))))
          (setq inside (not inside)))
        (setq i (1+ i)))
      inside)))

;; selection with our own prompt : NOMUTT hides AutoCAD's plain "Select objects:"
(defun pc:ssask (msg flt / ss)
  (princ msg)
  (setvar "NOMUTT" 1)
  (setq ss (ssget flt))
  (setvar "NOMUTT" 0)
  ss)

(defun pc:select ( / cap_e e ss i d c b typ cx cy rs l)
  (setq cap_e (entsel "\n[STEP 1 of 3] Click the PILE CAP outline (outer polyline/rectangle): "))
  (cond
    ((not (and cap_e (= "LWPOLYLINE" (cdr (assoc 0 (entget (car cap_e)))))))
     (princ "\nPile cap outline must be a polyline.")
     nil)
    (T
     (setq *pc:poly* (pc:ptsof (car cap_e)))
     (setq *pc:bb* (pc:bbox *pc:poly*))
     (setq *pc:W* (- (nth 2 *pc:bb*) (nth 0 *pc:bb*))
           *pc:D* (- (nth 3 *pc:bb*) (nth 1 *pc:bb*)))
     (setq ss (pc:ssask "\n[STEP 2 of 3] Select all PILES only (circle/square), then press ENTER: "
                       '((0 . "CIRCLE,LWPOLYLINE"))))
     (setq *pc:piles* nil)
     (if ss
       (progn
         (setq i 0)
         (repeat (sslength ss)
           (setq e (ssname ss i))
           (if (not (equal e (car cap_e)))
             (progn
               (setq d (entget e) typ (cdr (assoc 0 d)))
               (if (= typ "CIRCLE")
                 (progn
                   (setq c (cdr (assoc 10 d)))
                   (if (and (pc:inbb (car c) (cadr c) *pc:bb*) (pc:inpoly (car c) (cadr c) *pc:poly*))
                     (setq *pc:piles* (cons (list (car c) (cadr c) (cdr (assoc 40 d)) "CIRC") *pc:piles*))))
                 (progn
                   (setq b (pc:bbox (pc:ptsof e)))
                   (setq cx (/ (+ (nth 0 b) (nth 2 b)) 2.0)
                         cy (/ (+ (nth 1 b) (nth 3 b)) 2.0)
                         rs (/ (- (nth 2 b) (nth 0 b)) 2.0))
                   (if (and (pc:inbb cx cy *pc:bb*)
                            (pc:inpoly cx cy *pc:poly*)
                            (< (abs (- (- (nth 2 b) (nth 0 b)) (- (nth 3 b) (nth 1 b))))
                               (* 0.05 (- (nth 2 b) (nth 0 b)))))
                     (setq *pc:piles* (cons (list cx cy rs "RECT") *pc:piles*)))))))
           (setq i (1+ i)))))
     (cond
       ((not *pc:piles*)
        (princ "\nNo piles found inside the cap.")
        nil)
       (T
        (setq *pc:piles* (vl-sort *pc:piles* '(lambda (a b) (< (car a) (car b)))))
        (setq l (mapcar 'caddr *pc:piles*))
        (if (> (- (apply 'max l) (apply 'min l)) (* 0.01 (apply 'max l)))
          (princ "\nWarning: selected piles have different sizes - the first pile's size is used for all."))
        (princ (strcat "\n  " (itoa (length *pc:piles*)) " pile(s) accepted."))
        (setq ss (pc:ssask "\n[STEP 3 of 3] Select COLUMN(S) only (closed polyline), then press ENTER: "
                          '((0 . "LWPOLYLINE"))))
        (setq *pc:cols* nil)
        (if ss
          (progn
            (setq i 0)
            (repeat (sslength ss)
              (setq e (ssname ss i))
              (if (not (equal e (car cap_e)))
                (progn
                  (setq b (pc:bbox (pc:ptsof e)))
                  (setq cx (/ (+ (nth 0 b) (nth 2 b)) 2.0)
                        cy (/ (+ (nth 1 b) (nth 3 b)) 2.0))
                  (if (and (pc:inbb cx cy *pc:bb*) (pc:inpoly cx cy *pc:poly*))
                    (setq *pc:cols*
                      (cons (list cx cy (- (nth 2 b) (nth 0 b)) (- (nth 3 b) (nth 1 b))) *pc:cols*)))))
              (setq i (1+ i)))))
        (if *pc:cols*
          (progn
            (setq *pc:cols* (vl-sort *pc:cols* '(lambda (a b) (< (car a) (car b)))))
            T)
          (progn (princ "\nNo columns found inside the cap.") nil)))))))

;; ============================================================
;;  PLAN DETAILS (polygon-clipped for tapered/rectangular caps)
;; ============================================================
(defun pc:plan ( / x1 y1 x2 y2 cs yc ts th r xa xb sp1 sp2 n i y x full yb1 yb2 xb1 xb2 ybt xbt xty
                   hk1 hk2 br xsp xsp2 ysp ysp2 oldtad oldasz oldtxt)
  (setq x1 (nth 0 *pc:bb*) y1 (nth 1 *pc:bb*) x2 (nth 2 *pc:bb*) y2 (nth 3 *pc:bb*))
  (setq ts (pc:n "ts") cs (pc:U (+ (pc:n "cside") 2.0)) th (pc:U (* 4.25 ts)))
  (setq yc *pc:yc* full (= "1" (pc:s "mesh")) br (pc:U 1.5))
  ;; --- section cut line and hollow X-X heads
  (setq r (pc:U (* 4.6875 ts)) xa (- x1 (pc:U 11.34)) xb (+ x2 (pc:U 10.18)))
  (pc:line (pc:L "sec") (list (+ xa r) yc) (list (- xb r) yc))
  (foreach x (list xa xb)
    (pc:circ (pc:L "sec") (list x yc) r)
    (pc:pl (pc:L "sec")
      (list (list (- x r) yc) (list (- x (* 1.414 r)) yc)
            (list x (+ yc (* 1.414 r)))
            (list (+ x (* 1.414 r)) yc) (list (+ x r) yc))
      T)
    (pc:mtext (pc:L "sec") (list x yc) "X" (pc:U (* 6.93 ts)) 0.0 5))
  ;; --- bottom X bars (clipped to polygon width at y)
  (setq sp1 (pc:U (pc:sp "bxs")) sp2 (pc:U (pc:sp "bys")))
  (if full
    (progn
      (setq n (1+ (fix (/ (- (- y2 y1) (* 2.0 cs)) sp1))) i 0)
      (while (< i n)
        (setq y (+ y1 cs (* i sp1)))
        (setq xsp (pc:xspan y *pc:poly*))
        (setq xb1 (+ (car xsp) cs) xb2 (- (cdr xsp) cs))
        (if (> xb2 xb1) (pc:line (pc:L "rod") (list xb1 y) (list xb2 y)))
        (if (= i 1) (setq yb1 y))
        (if (= i 2) (setq yb2 y))
        (setq i (1+ i))))
    (progn
      (setq yb1 (+ y1 (* 0.25 (- y2 y1)))
            yb2 (- yb1 sp1)
            hk1 (pc:U 8.5))
      (setq xsp (pc:xspan yb1 *pc:poly*))
      (setq xb1 (+ (car xsp) cs) xb2 (- (cdr xsp) cs))
      (if (> (- xb2 xb1) (* 2.0 br))
      (pc:pl (pc:L "rod")
        (list (list xb1 (+ yb1 hk1))
              (list xb1 (+ yb1 br) 0.0 0.41421356)
              (list (+ xb1 br) yb1)
              (list (- xb2 br) yb1 0.0 0.41421356)
              (list xb2 (+ yb1 br))
              (list xb2 (+ yb1 hk1)))
        nil))
      (setq xsp (pc:xspan yb2 *pc:poly*))
      (if (> (- (cdr xsp) cs) (+ (car xsp) cs))
        (pc:line (pc:L "rod") (list (+ (car xsp) cs) yb2) (list (- (cdr xsp) cs) yb2)))))
  (if (not yb1) (setq yb1 (+ y1 cs)))
  (if (not yb2) (setq yb2 (+ yb1 sp1)))
  ;; --- bottom Y bars (clipped to polygon height at x)
  (if full
    (progn
      (setq n (1+ (fix (/ (- (- x2 x1) (* 2.0 cs)) sp2))) i 0)
      (while (< i n)
        (setq x (+ x1 cs (* i sp2)))
        (setq ysp (pc:yspan x *pc:poly*))
        (if (> (- (cdr ysp) cs) (+ (car ysp) cs))
          (pc:line (pc:L "rod") (list x (+ (car ysp) cs)) (list x (- (cdr ysp) cs))))
        (if (= i 1) (setq xbt x))
        (setq i (1+ i))))
    (progn
      (setq xbt (+ x1 (* 0.68 (- x2 x1)))
            hk2 (pc:U 10.0))
      (setq ysp (pc:yspan xbt *pc:poly*))
      (pc:pl (pc:L "rod")
        (list (list (- xbt hk2) (- (cdr ysp) cs))
              (list (- xbt br) (- (cdr ysp) cs) 0.0 -0.41421356)
              (list xbt (- (cdr ysp) cs br))
              (list xbt (+ (car ysp) cs br) 0.0 -0.41421356)
              (list (- xbt br) (+ (car ysp) cs))
              (list (- xbt hk2) (+ (car ysp) cs)))
        nil)
      (setq ysp2 (pc:yspan (+ xbt sp2) *pc:poly*))
      (pc:line (pc:L "rod") (list (+ xbt sp2) (+ (car ysp2) cs)) (list (+ xbt sp2) (- (cdr ysp2) cs)))))
  (if (not xbt) (setq xbt (+ x1 cs)))
  ;; --- top bars (cyan, clipped to polygon)
  (setq sp1 (pc:U (pc:sp "tps")))
  (if full
    (progn
      (setq n (1+ (fix (/ (- (- y2 y1) (* 2.0 cs)) sp1))) i 0)
      (while (< i n)
        (setq y (+ y1 cs (* i sp1)))
        (setq xsp (pc:xspan y *pc:poly*))
        (if (> (- (cdr xsp) cs) (+ (car xsp) cs))
          (pc:line (pc:L "rodt") (list (+ (car xsp) cs) y) (list (- (cdr xsp) cs) y)))
        (setq i (1+ i)))
      (setq n (1+ (fix (/ (- (- x2 x1) (* 2.0 cs)) sp1))) i 0)
      (while (< i n)
        (setq x (+ x1 cs (* i sp1)))
        (setq ysp (pc:yspan x *pc:poly*))
        (if (> (- (cdr ysp) cs) (+ (car ysp) cs))
          (pc:line (pc:L "rodt") (list x (+ (car ysp) cs)) (list x (- (cdr ysp) cs))))
        (setq i (1+ i)))
      (setq ybt (+ y1 cs)
            xty (+ x1 cs (* sp1 (fix (/ (* 0.28 (- x2 x1)) sp1))))))
    (progn
      (setq hk2 (pc:U 10.0))
      (setq ybt (+ y1 (* 0.75 (- y2 y1))))
      (setq xty (+ x1 (* 0.28 (- x2 x1))))
      (setq xsp (pc:xspan ybt *pc:poly*)
            ysp (pc:yspan xty *pc:poly*))
      ;; Top X bar with downward L-hooks at both ends
      (setq xb1 (+ (car xsp) (- cs (pc:U 1.5))) xb2 (- (cdr xsp) cs))
      (if (> (- xb2 xb1) (* 2.0 br))
      (pc:pl (pc:L "rodt")
        (list (list xb2 (- ybt hk2))
              (list xb2 (- ybt br) 0.0 0.41421356)
              (list (- xb2 br) ybt)
              (list (+ xb1 br) ybt 0.0 0.41421356)
              (list xb1 (- ybt br))
              (list xb1 (- ybt hk2)))
        nil))
      ;; Top Y bar with rightward L-hooks at both ends
      (pc:pl (pc:L "rodt")
        (list (list (+ xty hk2) (- (cdr ysp) cs))
              (list (+ xty br) (- (cdr ysp) cs) 0.0 0.41421356)
              (list xty (- (cdr ysp) cs br))
              (list xty (+ (car ysp) cs br) 0.0 0.41421356)
              (list (+ xty br) (+ (car ysp) cs))
              (list (+ xty hk2) (+ (car ysp) cs)))
        nil)))
  ;; --- smart callouts
  (setq xsp (pc:xspan yb1 *pc:poly*) ysp (pc:yspan xbt *pc:poly*))
  (pc:call (list (list (- (cdr xsp) cs (pc:U 4)) yb2) (list (- (cdr xsp) cs (pc:U 4)) yb1))
           (list (+ x2 (pc:U 12)) (+ yb1 (pc:U 10.7)))
           (strcat (pc:s "bxd") "mm%%C@" (strcat (pc:s "bxs") "\" c/c")) th)
  ;; Bottom Y callout: horizontal leader at mid-height outside right edge
  (pc:call (list (list xbt (+ y1 (* 0.47 (- y2 y1)))) (list (+ xbt sp2) (+ y1 (* 0.47 (- y2 y1)))))
           (list (+ x2 (pc:U 5.2)) (+ y1 (* 0.47 (- y2 y1))))
           (strcat (pc:s "byd") "mm%%C@" (strcat (pc:s "bys") "\" c/c")) th)
  ;; Top bar callouts: vertical text on left side outside cap & clear of section cut X symbol
  (setq ysp2 (pc:yspan xty *pc:poly*) xsp (pc:xspan ybt *pc:poly*))
  (setq oldtad (getvar "DIMTAD") oldasz (getvar "DIMASZ") oldtxt (getvar "DIMTXT"))
  (setvar "DIMTAD" 0) (setvar "DIMASZ" (pc:U (* 1.5 ts))) (setvar "DIMTXT" th)
  (setq hk1 (- x1 (pc:U 24.0))
        hk2 (+ y1 (* 0.43 (- y2 y1)))
        br  (+ y2 (pc:U 3.37))
        n   (/ (+ hk2 br) 2.0)
        ysp2 (strcat (pc:s "tpd") "mm%%C@" (strcat (pc:s "tps") "\" c/c"))
        xsp2 (pc:tw ysp2 th))
  (pc:defldr
    (list (list xty hk2)
          (list hk1 hk2)
          (list hk1 (- n (* 0.55 xsp2))))
    nil)
  (pc:mtext-v (pc:L "ldr")
    (list hk1 n)
    ysp2 th 0.0 5)
  (pc:defldr
    (list (list (+ (car xsp) (pc:U 7.87)) ybt)
          (list (+ (car xsp) (pc:U 7.87)) br)
          (list hk1 br)
          (list hk1 (+ n (* 0.55 xsp2))))
    nil)
  (setvar "DIMTAD" oldtad) (setvar "DIMASZ" oldasz) (setvar "DIMTXT" oldtxt)
  ;; --- title (clean, no underline)
  (pc:mtext (pc:L "ttl") (list (+ x1 (pc:U 17.54)) (- y1 (pc:U (* 7.55 ts))))
            (strcat "PLAN OF PILE CAP: " (pc:s "mark")) (pc:U (* 6.57 ts)) 0.0 1)
  (princ))

;; point on the ring (radius rr) in the direction of (tx,ty)
(defun pc:bedge (cx cy tx ty rr / dx dy l)
  (setq dx (- tx cx) dy (- ty cy) l (sqrt (+ (* dx dx) (* dy dy))))
  (if (< l 1e-6) (list cx cy)
    (list (+ cx (* rr (/ dx l))) (+ cy (* rr (/ dy l))))))

;; ============================================================
;;  SECTION X-X
;; ============================================================
(defun pc:seg-lean (a b ly yb yt / e)
  (if (> (- b a) 0.01)
    (progn
      (setq e (pc:pl ly (list (pc:spt a yb) (pc:spt b yb) (pc:spt b yt) (pc:spt a yt)) T))
      (pc:hatch (pc:L "hatch") e "AR-CONC" (* 0.2245 *pc:k*) 0.0))))

(defun pc:brk (xe ye)
  (pc:pl (pc:L "brk")
    (list (pc:spt xe (+ ye 3.43)) (pc:spt xe (- ye 1.27)) (pc:spt (+ xe 1.75) (- ye 2.59))
          (pc:spt (- xe 1.47) (- ye 2.59)) (pc:spt xe (- ye 3.68)) (pc:spt xe (- ye 9.8)))
    nil))

(defun pc:hbrk (x1 x2 y / xm)
  (setq xm (/ (+ x1 x2) 2.0))
  (pc:pl (pc:L "brk")
    (list (pc:spt x1 y) (pc:spt (- xm 2.0) y) (pc:spt (- xm 0.7) (+ y 1.75))
          (pc:spt (+ xm 0.7) (- y 1.75)) (pc:spt (+ xm 2.0) y) (pc:spt x2 y))
    nil))

(defun pc:gbbrk (xe yb yt / ym)
  (setq ym (/ (+ yb yt) 2.0))
  (pc:pl (pc:L "brk")
    (list (pc:spt xe (+ yt 1.5)) (pc:spt xe (+ ym 2.0)) (pc:spt (+ xe 1.75) (+ ym 0.7))
          (pc:spt (- xe 1.75) (- ym 0.7)) (pc:spt xe (- ym 2.0)) (pc:spt xe (- yb 1.5)))
    nil))

(defun pc:lvlmark (x y)
  (pc:pl (pc:L "lvl")
    (list (pc:spt (- x 1.6) (+ y 3.2)) (pc:spt (+ x 1.6) (+ y 3.2))
          (pc:spt x y) (pc:spt (- x 1.6) (+ y 3.2)))
    T)
  (pc:line (pc:L "lvl") (pc:spt (- x 2.2) (+ y 3.2)) (pc:spt (+ x 2.2) (+ y 3.2))))

(defun pc:section ( / ts k xc vW xl xr vT vlean vlext vplen vpbar vpcov vleg vegl vplh vcb vct vcs
                      vgw vgd vgg vgl vslab yEGL yPL pls cutpls allp p c cur iv a b px r i bx1 bx2
                      ybb ytc yy xs xe cb ct ybot ytop gbl_y gbt_y xd1 xd2 yd1 yd2 th th2 e x y
                      xx rng pt bx sl cl cr spb spt ddx dir bcut belev br rx_out hit pshape col_cx
                      gb_x1 gb_x2 ivs vcls oldtad oldasz oldtxt oldldr
                      rr pe bx_l bx_e by_l btxt ttxt t_x1 t_x2 t_y dtx t_bx
                      bt_x bh_x b_y1 b_y2 b_lx dbx btxt_x btxt_y yd_i
                      vsand segs s sandw sandh ytx holes fi q cx hr)
  (setq ts (pc:n "ts") k *pc:k* xc (/ (+ (nth 0 *pc:bb*) (nth 2 *pc:bb*)) 2.0))
  (setq vW (/ *pc:W* k) xl (- (/ vW 2.0)) xr (/ vW 2.0))
  (setq vT (pc:n "T") vlean (pc:n "lean") vlext (pc:n "lext") vplen (pc:n "plen") vpbar (pc:n "pbar")
        vpcov (pc:n "pcov") vleg (pc:n "leg") vegl (pc:n "egl") vplh (pc:n "plh") vcb (pc:n "cbot")
        vct (pc:n "ctop") vcs (pc:n "cside") vgw (pc:n "gbw") vgd (pc:n "gbd") vgg (pc:n "gbg")
        vgl (pc:n "gbl") vslab (pc:n "slab") vcls (pc:sp "cls") vsand (pc:n "bsand"))
  (if (< vsand 0.0) (setq vsand 0.0))
  (setq yEGL (+ vT vegl) yPL (+ yEGL vplh))
  (setq th (pc:U (* 4.25 ts)) th2 (pc:U (* 3.0 ts)) br 2.0)
  (setq pshape (cadddr (car *pc:piles*)))
  ;; --- collect all unique pile X positions; mark whether each X is CUT by *pc:yc* or in ELEVATION
  (setq allp (mapcar '(lambda (p) (list (/ (- (car p) xc) k) (cadr p) (/ (caddr p) k))) *pc:piles*))
  (setq allp (vl-sort allp '(lambda (a b) (< (car a) (car b)))))
  (setq pls nil)
  (foreach p allp
    (setq px (car p) r (caddr p))
    (setq hit (<= (abs (- (cadr p) *pc:yc*)) (+ (* r k) (* 1e-6 k))))
    (if (or (not pls) (> (abs (- px (car (car pls)))) 0.5))
      (setq pls (cons (list px r hit) pls))
      (if hit (setq pls (cons (list px r T) (cdr pls))))))
  (setq pls (reverse pls))
  (setq cutpls (vl-remove-if-not 'caddr pls))
  (if (not cutpls) (setq cutpls pls))
  ;; columns cut by the section line
  (setq ivs nil)
  (foreach c *pc:cols*
    (if (<= (abs (- (cadr c) *pc:yc*)) (/ (cadddr c) 2.0))
      (setq ivs (cons (cons (/ (- (car c) (/ (caddr c) 2.0) xc) k) (/ (- (+ (car c) (/ (caddr c) 2.0)) xc) k)) ivs))))
  (if (not ivs)
    (progn (setq c (car *pc:cols*))
      (setq ivs (list (cons (/ (- (car c) (/ (caddr c) 2.0) xc) k) (/ (- (+ (car c) (/ (caddr c) 2.0)) xc) k))))))
  (setq ivs (vl-sort ivs '(lambda (a b) (< (car a) (car b)))))
  (setq a (car (car ivs)) b (cdr (last ivs)))
  ;; ---- cap outline (gaps where the columns come up)
  (setq cur (list (pc:spt xl 0) (pc:spt xl vT)))
  (foreach iv ivs
    (pc:pl (pc:L "cap") (append cur (list (pc:spt (car iv) vT))) nil)
    (setq cur (list (pc:spt (cdr iv) vT))))
  (pc:pl (pc:L "cap") (append cur (list (pc:spt xr vT) (pc:spt xr 0))) nil)
  (pc:line (pc:L "cap") (pc:spt xl 0) (pc:spt xr 0))
  ;; ---- lean concrete + compacted sand between the CUT piles (same as basement section)
  (setq segs nil cur (- xl vlext))
  (foreach p cutpls
    (setq segs (cons (cons cur (- (car p) (cadr p))) segs))
    (setq cur (+ (car p) (cadr p))))
  (setq segs (reverse (cons (cons cur (+ xr vlext)) segs)))
  (setq sandw (* 7.95 ts) sandh (* 2.02 ts) ytx (- (+ vlean (/ vsand 2.0))))
  (foreach s segs
    (pc:seg-lean (car s) (cdr s) (pc:L "lean") (- vlean) 0.0)
    (setq holes nil)
    ;; "Compacted Sand" goes into the first pile-free gap wide enough for it
    (if (>= vsand 2.5)
      (progn
        (setq fi (vl-remove-if '(lambda (q) (< (- (cdr q) (car q)) (+ sandw 1.0)))
                               (pc:bfree (car s) (cdr s) pls)))
        (if fi
          (progn
            (setq q (car fi) cx (/ (+ (car q) (cdr q)) 2.0))
            (setq hr (list (- cx (/ sandw 2.0)) (- ytx (/ sandh 2.0)) (+ cx (/ sandw 2.0)) (+ ytx (/ sandh 2.0))))
            (setq holes (list hr))
            (pc:mtext (pc:L "txt") (pc:spt (- (nth 2 hr) (* 0.53 ts)) ytx)
                      "Compacted Sand" (pc:U (* 1.1 ts)) 0.0 6)))))
    (if (> vsand 0.0)
      (pc:bseg-sand (car s) (cdr s) (pc:L "lean") (- (+ vlean vsand)) (- vlean) holes)))
  ;; ---- piles : CUT piles + ELEVATION piles (identical geometry, gray color for elevation)
  (setq bcut (pc:make-pile-block (cadr (car pls)) vlean vplen vpbar vpcov T pshape))
  (setq belev (pc:make-pile-block (cadr (car pls)) vlean vplen vpbar vpcov nil pshape))
  (foreach p pls
    (pc:insert-block (if (caddr p) bcut belev) (pc:spt (car p) 0.0)))
  ;; ---- CC cover blocks between pile head and cap jali bottom
  (if (> vcb vpcov)
    (foreach p pls
      (pc:pl (pc:L "lean")
        (list (pc:spt (- (car p) 1.5) vpcov)
              (pc:spt (+ (car p) 1.5) vpcov)
              (pc:spt (+ (car p) 1.5) vcb)
              (pc:spt (- (car p) 1.5) vcb))
        T)))
  ;; ---- bottom / top rods with smooth rounded L-bends, cover, and full row of rebar dots
  (setq xs (+ xl vcs 1.13) xe (- xr vcs 1.13) ybot vcb ytop (- vT vct))
  (pc:pl (pc:L "rod")
    (list (append (pc:spt xs (- ytop br)) (list -0.41421356))
          (pc:spt (+ xs br) ytop)
          (append (pc:spt (- xe br) ytop) (list -0.41421356))
          (pc:spt xe (- ytop br))
          (append (pc:spt xe (+ ybot br)) (list -0.41421356))
          (pc:spt (- xe br) ybot)
          (append (pc:spt (+ xs br) ybot) (list -0.41421356))
          (pc:spt xs (+ ybot br)))
    T)
  ;; bottom row of transverse bar dots
  (setq spb (pc:sp "bys") spt (pc:sp "tps"))
  (setq ddx (+ xs 2.5))
  (while (<= ddx (- xe 2.0))
    (pc:dot (pc:L "dot") (pc:spt ddx (+ ybot 0.9)) (* 0.9 ts k))
    (setq ddx (+ ddx spb)))
  ;; top row of transverse bar dots
  (setq ddx (+ xs 2.5))
  (while (<= ddx (- xe 2.0))
    (pc:dot (pc:L "dot") (pc:spt ddx (- ytop 0.9)) (* 0.9 ts k))
    (setq ddx (+ ddx spt)))
  ;; 2+2 side binder dots
  (setq xd1 (+ xl vcs 2.0) xd2 (- xr vcs 2.0)
        yd1 (- (/ vT 2.0) 0.68) yd2 (+ (- (/ vT 2.0) 0.68) 6.0))
  (foreach pt (list (list xd1 yd1) (list xd1 yd2) (list xd2 yd1) (list xd2 yd2))
    (pc:dot (pc:L "dot") (pc:spt (car pt) (cadr pt)) (* 0.9 ts k)))
  ;; ---- column : outline, 3 vertical bars (outer with 90-deg bent legs + center bar), ties, top break
  (setq ytc (+ yPL 27.0) ybb (+ vcb 1.67))
  (foreach iv ivs
    (pc:line (pc:L "col") (pc:spt (car iv) vT) (pc:spt (car iv) ytc))
    (pc:line (pc:L "col") (pc:spt (cdr iv) vT) (pc:spt (cdr iv) ytc))
    (pc:hbrk (- (car iv) 2.5) (+ (cdr iv) 2.5) ytc)
    (setq bx1 (+ (car iv) 2.5) bx2 (- (cdr iv) 2.5))
    (pc:pl (pc:L "rod")
      (list (pc:spt bx1 ytc) (append (pc:spt bx1 (+ ybb 3.07)) (list -0.41421356))
            (pc:spt (- bx1 3.07) ybb) (pc:spt (- bx1 vleg) ybb)) nil)
    (pc:line (pc:L "rod") (pc:spt (/ (+ bx1 bx2) 2.0) ytc) (pc:spt (/ (+ bx1 bx2) 2.0) ybb))
    (pc:pl (pc:L "rod")
      (list (pc:spt bx2 ytc) (append (pc:spt bx2 (+ ybb 3.07)) (list 0.41421356))
            (pc:spt (+ bx2 3.07) ybb) (pc:spt (+ bx2 vleg) ybb)) nil)
    (setq yy (+ ybb vcls 1.5))
    (while (< yy (- ytc 2.0))
      (pc:line (pc:L "tie") (pc:spt bx1 yy) (pc:spt bx2 yy))
      (setq yy (+ yy vcls))))
  ;; ---- grade beams (left, center through column, right) + end break lines + GB labels
  (setq gbl_y (+ yEGL vgg) gbt_y (+ yEGL vgg vgd))
  (foreach xx (list (cons (- a vgl) a) (cons (cdr (last ivs)) (+ b vgl)))
    (setq e (pc:pl (pc:L "gb")
              (list (pc:spt (car xx) gbl_y) (pc:spt (cdr xx) gbl_y)
                    (pc:spt (cdr xx) gbt_y) (pc:spt (car xx) gbt_y)) T))
    (pc:hatch (pc:L "hatch") e "ANSI31" (/ (* 2.5 k) (pc:hbase)) 0.0)
    (pc:mtext (pc:L "txt") (pc:spt (/ (+ (car xx) (cdr xx)) 2.0) (/ (+ gbl_y gbt_y) 2.0))
              "GB" (pc:U (* 4.0 ts)) 0.0 5))
  (pc:gbbrk (- a vgl) gbl_y gbt_y)
  (pc:gbbrk (+ b vgl) gbl_y gbt_y)
  ;; centre GB inside column uses exact GB width (gbw) centred on each column
  (foreach iv ivs
    (setq col_cx (/ (+ (car iv) (cdr iv)) 2.0)
          gb_x1 (- col_cx (/ vgw 2.0))
          gb_x2 (+ col_cx (/ vgw 2.0)))
    (setq e (pc:pl (pc:L "gb")
              (list (pc:spt gb_x1 gbl_y) (pc:spt gb_x2 gbl_y)
                    (pc:spt gb_x2 gbt_y) (pc:spt gb_x1 gbt_y)) T))
    (pc:hatch (pc:L "hatch") e "AR-CONC" (* 0.48 k) 0.0)
    (pc:mtext (pc:L "txt") (pc:spt col_cx (/ (+ gbl_y gbt_y) 2.0))
              "GB" (pc:U (* 4.0 ts)) 0.0 5))
  ;; ---- E.G.L line + alternating soil ticks
  (pc:line (pc:L "lvl") (pc:spt (- a vgl 5.0) yEGL) (pc:spt a yEGL))
  (pc:line (pc:L "lvl") (pc:spt b yEGL) (pc:spt (+ b vgl 5.0) yEGL))
  (foreach rng (list (cons (- a vgl 5.0) a) (cons b (+ b vgl 5.0)))
    (setq x (+ (car rng) 3.0) dir 1)
    (while (< x (- (cdr rng) 2.5))
      (if (= dir 1)
        (progn
          (pc:line (pc:L "soil") (pc:spt x yEGL) (pc:spt (- x 2.5) (- yEGL 2.8)))
          (pc:line (pc:L "soil") (pc:spt (+ x 1.5) yEGL) (pc:spt (- x 1.0) (- yEGL 2.8)))
          (pc:line (pc:L "soil") (pc:spt (+ x 3.0) yEGL) (pc:spt (+ x 0.5) (- yEGL 2.8))))
        (progn
          (pc:line (pc:L "soil") (pc:spt x yEGL) (pc:spt (+ x 2.5) (- yEGL 2.8)))
          (pc:line (pc:L "soil") (pc:spt (+ x 1.5) yEGL) (pc:spt (+ x 4.0) (- yEGL 2.8)))
          (pc:line (pc:L "soil") (pc:spt (+ x 3.0) yEGL) (pc:spt (+ x 5.5) (- yEGL 2.8)))))
      (setq dir (- dir) x (+ x 8.0))))
  ;; ---- on-grade slab, breaks, and P.L level datum triangles
  (setq sl (+ vgl 8.0))
  (pc:line (pc:L "slab") (pc:spt a yPL) (pc:spt (- a sl) yPL))
  (pc:line (pc:L "slab") (pc:spt a (- yPL vslab)) (pc:spt (- a sl) (- yPL vslab)))
  (pc:line (pc:L "slab") (pc:spt b yPL) (pc:spt (+ b sl) yPL))
  (pc:line (pc:L "slab") (pc:spt b (- yPL vslab)) (pc:spt (+ b sl) (- yPL vslab)))
  (pc:brk (- a sl) yPL)
  (pc:brk (+ b sl) yPL)
  (pc:lvlmark (- a vgl 2.0) yPL)
  (pc:lvlmark (+ b vgl 2.0) yPL)
  ;; ---- level texts
  (pc:mtext (pc:L "lvl") (pc:spt (- a vgl 2.0) (+ yEGL 2.0)) "E.G.L/R.L =  0'-0\"" (pc:U (* 4.2 ts)) 0.0 9)
  (pc:mtext (pc:L "lvl") (pc:spt (- a vgl 2.0) (+ yPL 6.0)) (strcat "P.L =+ " (pc:ftin vplh)) (pc:U (* 3.5 ts)) 0.0 9)
  ;; ---- dimensions (real)
  (setq cl (- xl 42.0) cr (+ xr 45.0))
  (pc:dim (pc:spt xl 0.0) (pc:spt xl vT) (pc:spt cl (/ vT 2.0)) nil)
  (pc:dim (pc:spt xl vT) (pc:spt xl yEGL) (pc:spt cl (/ (+ vT yEGL) 2.0)) nil)
  (pc:dim (pc:spt xl yEGL) (pc:spt xl yPL) (pc:spt cl (/ (+ yEGL yPL) 2.0)) nil)
  (pc:dim (pc:spt xr 0.0) (pc:spt xr vT) (pc:spt cr (/ vT 2.0)) nil)
  (pc:dim (pc:spt xr vT) (pc:spt xr yPL) (pc:spt cr (/ (+ vT yPL) 2.0)) nil)
  (pc:dim (pc:spt xr yEGL) (pc:spt xr gbl_y) (pc:spt (+ xr 25.0) (/ (+ yEGL gbl_y) 2.0)) nil)
  (pc:dim (pc:spt xr gbl_y) (pc:spt xr gbt_y) (pc:spt (+ xr 25.0) (/ (+ gbl_y gbt_y) 2.0)) nil)
  (pc:dim (pc:spt xr gbt_y) (pc:spt xr yPL) (pc:spt (+ xr 25.0) (/ (+ gbt_y yPL) 2.0)) nil)
  (pc:dim (pc:spt xr (- vlean)) (pc:spt xr 0.0) (pc:spt (+ xr 12.0) (/ (- vlean) 2.0))
          (strcat (pc:dtx vlean)))
  ;; two bottom dimensions: (1) pile embed in cap above CC, (2) clear cover from pile top to bottom rebar
  (pc:dim (pc:spt xr 0.0) (pc:spt xr vpcov) (pc:spt (+ xr 12.0) (/ vpcov 2.0))
          (strcat (pc:dtx vpcov)))
  (if (> vcb vpcov)
    (pc:dim (pc:spt xr vpcov) (pc:spt xr ybot) (pc:spt (+ xr 12.0) (/ (+ vpcov ybot) 2.0))
            (strcat (pc:dtx (- vcb vpcov)))))
  (setq bx1 (+ a 2.5) bx2 (- b 2.5))
  (pc:dim (pc:spt bx1 ybb) (pc:spt (- bx1 vleg) ybb) (pc:spt (- bx1 (/ vleg 2.0)) (+ ybb 9.0)) nil)
  (pc:dim (pc:spt bx2 ybb) (pc:spt (+ bx2 vleg) ybb) (pc:spt (+ bx2 (/ vleg 2.0)) (+ ybb 9.0)) nil)
  ;; ---- smart callouts (L-shape leaders with auto collision avoidance)
  (setq rx_out (- xr 9.0) rr (* 1.3 ts))
  (setq oldtad (getvar "DIMTAD") oldasz (getvar "DIMASZ") oldtxt (getvar "DIMTXT")
        oldldr (getvar "DIMLDRBLK"))
  (setvar "DIMTAD" 0) (setvar "DIMASZ" (pc:U (* 1.5 ts))) (setvar "DIMTXT" th)
  ;; 1) Left side binder callout: circle rings around BOTH binder dots (no arrow)
  (setq bx_l (- xl 4.36) bx_e (- xl 10.0) by_l (+ vT 6.0)
        btxt (strcat (pc:s "bind") "mm%%C Binder"))
  (setvar "DIMLDRBLK" ".")
  (foreach yd_i (list yd1 yd2)
    (pc:circ (pc:L "ldr") (pc:spt xd1 yd_i) (pc:U rr))
    (setq pe (pc:bedge xd1 yd_i bx_l by_l rr))
    (pc:defldr (list (pc:spt (car pe) (cadr pe)) (pc:spt bx_l by_l) (pc:spt bx_e by_l))
               (if (= yd_i yd1) btxt nil)))
  (setq *pc:lb* (cons (pc:lbox (pc:spt bx_e by_l) btxt th (car (pc:spt xd1 yd1))) *pc:lb*))
  ;; 2) Top cap rebar callout: arrow on horizontal bar (no circle) + circle ring on dot bar (no arrow)
  (setq ttxt (strcat (pc:s "tpd") "mm%%C@" (strcat (pc:s "tps") "\" c/c"))
        t_x1 (+ b (* 0.35 (- xe b)))
        t_x2 (+ b (* 0.70 (- xe b)))
        t_y  (+ vT 8.0))
  (setq dtx nil ddx (+ xs 2.5))
  (while (<= ddx (- xe 2.0))
    (if (or (not dtx) (< (abs (- ddx t_x2)) (abs (- dtx t_x2))))
      (setq dtx ddx))
    (setq ddx (+ ddx spt)))
  (if (not dtx) (setq dtx t_x2))
  (setq t_bx (pc:lbox (pc:spt rx_out t_y) ttxt th (car (pc:spt t_x1 ytop))))
  (pc:ldrset oldldr)
  (pc:defldr (list (pc:spt t_x1 ytop) (pc:spt t_x1 t_y) (pc:spt rx_out t_y)) ttxt)
  (setvar "DIMLDRBLK" ".")
  (pc:circ (pc:L "ldr") (pc:spt dtx (- ytop 0.9)) (pc:U rr))
  (setq pe (pc:bedge dtx (- ytop 0.9) dtx t_y rr))
  (pc:defldr (list (pc:spt (car pe) (cadr pe)) (pc:spt dtx t_y) (pc:spt rx_out t_y)) nil)
  (setq *pc:lb* (cons t_bx *pc:lb*))
  ;; 3) Bottom cap jali rebar callouts (now drawn for normal SECTION X-X too)
  ;;    - horizontal bar (bxd): direct arrow, NO circle
  ;;    - transverse dot bar (byd): circle ring, NO arrow
  (setq bt_x (* 0.25 xe)
        bh_x (+ bt_x 4.0)
        b_y1 (- (+ vlean vplen (* 6.5 ts)))
        b_y2 (- (+ vlean vplen (* 13.0 ts)))
        b_lx (+ xr 6.0))
  (setq dbx nil ddx (+ xs 2.5))
  (while (<= ddx (- xe 2.0))
    (if (or (not dbx) (< (abs (- ddx bt_x)) (abs (- dbx bt_x))))
      (setq dbx ddx))
    (setq ddx (+ ddx spb)))
  (if (not dbx) (setq dbx bt_x))
  (if (< (abs (- bh_x dbx)) 2.5) (setq bh_x (+ dbx 3.5)))
  (if (> bh_x (- xe 1.5)) (setq bh_x (- dbx 3.5)))
  (setq btxt_x (strcat (pc:s "bxd") "mm%%C@" (strcat (pc:s "bxs") "\" c/c"))
        btxt_y (strcat (pc:s "byd") "mm%%C@" (strcat (pc:s "bys") "\" c/c")))
  ;; slide bottom callouts downward if their text boxes overlap existing labels
  (while (pc:lbhit (pc:lbox (pc:spt b_lx b_y1) btxt_x th (car (pc:spt bh_x ybot))))
    (setq b_y1 (- b_y1 (* 1.8 (/ th k)))))
  (pc:ldrset oldldr)
  (pc:defldr (list (pc:spt bh_x ybot) (pc:spt bh_x b_y1) (pc:spt b_lx b_y1)) btxt_x)
  (setq *pc:lb* (cons (pc:lbox (pc:spt b_lx b_y1) btxt_x th (car (pc:spt bh_x ybot))) *pc:lb*))
  (while (or (>= b_y2 (- b_y1 (* 1.8 (/ th k))))
             (pc:lbhit (pc:lbox (pc:spt b_lx b_y2) btxt_y th (car (pc:spt dbx (+ ybot 0.9))))))
    (setq b_y2 (- b_y2 (* 1.8 (/ th k)))))
  (setvar "DIMLDRBLK" ".")
  (pc:circ (pc:L "ldr") (pc:spt dbx (+ ybot 0.9)) (pc:U rr))
  (setq pe (pc:bedge dbx (+ ybot 0.9) dbx b_y2 rr))
  (pc:defldr (list (pc:spt (car pe) (cadr pe)) (pc:spt dbx b_y2) (pc:spt b_lx b_y2)) btxt_y)
  (setq *pc:lb* (cons (pc:lbox (pc:spt b_lx b_y2) btxt_y th (car (pc:spt dbx (+ ybot 0.9)))) *pc:lb*))
  (pc:ldrset oldldr)
  (setvar "DIMTAD" oldtad) (setvar "DIMASZ" oldasz) (setvar "DIMTXT" oldtxt)
  ;; 4) Remaining smart callouts
  (pc:call (list (pc:spt (+ (/ (+ bx1 bx2) 2.0) 1.3) (+ ybb vcls 1.5 (* vcls 8.0)))
                 (pc:spt (+ (/ (+ bx1 bx2) 2.0) 1.3) (+ ybb vcls 1.5 (* vcls 9.0))))
           (pc:spt rx_out (+ vT 18.0)) "AS PER COLUMN SCHEDULE" th2)
  (pc:call (list (pc:spt a (+ vT 18.0))) (pc:spt (- a 14.0) (+ vT 18.0)) "COLUMN" th2)
  (pc:call (list (pc:spt (- (car (car pls)) (cadr (car pls))) (- (+ vlean 10.0))))
           (pc:spt (- (car (car pls)) (cadr (car pls)) 12.0) (- (+ vlean 10.0))) "PILE" th2)
  (setq p (last pls))
  (pc:call (list (pc:spt (+ (car p) (cadr p)) (- (+ vlean 10.0))))
           (pc:spt (+ (car p) (cadr p) 12.0) (- (+ vlean 10.0))) "PILE" th2)
  (pc:call (list (pc:spt (+ b 16.0) yPL)) (pc:spt (+ b 24.0) (+ yPL 11.0))
           (strcat (pc:dstr vslab) " On Grade Slab") th)
  ;; ---- title (clean, no underline, well below bottom rebar callouts)
  (pc:mtext (pc:L "ttl") (pc:spt 0.0 (min (- (+ vlean vplen (* 21.0 ts))) (- b_y2 (* 8.0 ts)))) "SECTION (X-X)" (pc:U (* 4.18 ts)) 0.0 2)
  (princ))

;; ============================================================
;;  NOTES BLOCK (bordered boxes scaled proportionally with ts)
;; ============================================================
(defun pc:comma (n / s r)
  (setq s (itoa n) r "")
  (while (> (strlen s) 3)
    (setq r (strcat "," (substr s (- (strlen s) 2)) r)
          s (substr s 1 (- (strlen s) 3))))
  (strcat s r))

(defun pc:psi (mpa)
  (pc:comma (* 500 (fix (+ 0.5 (/ (* mpa 145.038) 500.0))))))

(defun pc:notes ( / ts k vW xr yPL nx y0 w h1 h2 b1x1 b1x2 b1y1 b1y2 b2x1 b2x2 b2y1 b2y2)
  (setq ts (pc:n "ts") k *pc:k* vW (/ *pc:W* k) xr (/ vW 2.0)
        yPL (+ (pc:n "T") (pc:n "egl") (pc:n "plh")))
  (setq nx (+ xr (* 95.0 (max 1.0 ts)) (if (= "1" (pc:s "bmode")) (max 0.0 (pc:n "bsl")) 0.0)) y0 (+ yPL (* 40.0 (max 1.0 ts))) w (pc:U (* 85.0 ts)))
  (setq h1 (pc:U (* 4.74 ts)) h2 (pc:U (* 2.89 ts)))
  ;; --- Top Box : PILE CAP / CLEAR COVER (scaled with ts)
  (setq b1x1 (+ nx (* 18.0 ts)) b1x2 (+ b1x1 (* 52.8 ts))
        b1y2 (+ y0 (* 2.0 ts)) b1y1 (- b1y2 (* 26.24 ts)))
  (pc:pl (pc:L "box")
    (list (pc:spt b1x1 b1y1) (pc:spt b1x2 b1y1) (pc:spt b1x2 b1y2) (pc:spt b1x1 b1y2)) T)
  (pc:line (pc:L "box") (pc:spt b1x1 (- b1y2 (* 8.5 ts))) (pc:spt b1x2 (- b1y2 (* 8.5 ts))))
  (pc:mtext (pc:L "note") (pc:spt (/ (+ b1x1 b1x2) 2.0) (- b1y2 (* 4.25 ts)))
            "PILE CAP" (pc:U (* 4.22 ts)) 0.0 5)
  (pc:mtext (pc:L "note")
    (pc:spt (+ b1x1 (* 2.0 ts)) (- b1y2 (* 11.5 ts)))
    (strcat "{\\LCLEAR COVER:\\l\\P" (pc:dstr (pc:n "cbot")) " AT BOTTOM & "
            (pc:dstr (pc:n "ctop")) " AT TOP}")
    (pc:U (* 3.1 ts)) (pc:U (* 49.0 ts)) 1)
  ;; --- Main Notes Box (scaled with ts)
  (setq b2x1 (- nx (* 3.0 ts)) b2x2 (+ b2x1 (* 89.21 ts))
        b2y2 (- b1y1 (* 4.5 ts)) b2y1 (- b2y2 (* 177.20 ts)))
  (pc:pl (pc:L "box")
    (list (pc:spt b2x1 b2y1) (pc:spt b2x2 b2y1) (pc:spt b2x2 b2y2) (pc:spt b2x1 b2y2)) T)
  ;; Cautions & Notes
  (pc:mtext (pc:L "note") (pc:spt (+ b2x1 (* 4.0 ts)) (- b2y2 (* 2.5 ts))) "Cautions & Notes:" h1 w 1)
  (pc:line (pc:L "box") (pc:spt b2x1 (- b2y2 (* 9.5 ts))) (pc:spt b2x2 (- b2y2 (* 9.5 ts))))
  (pc:mtext (pc:L "note") (pc:spt (+ b2x1 (* 2.5 ts)) (- b2y2 (* 11.5 ts)))
    (strcat "1) Use Conduit for Laying of Concrete down to the Foundation Trench\\P"
            "2) Pile Length Need to be measured from E.G.L. (E.G.L means Existing Ground Level at the Day of Sub-Soil Investigation)\\P"
            "3) Pile Length Need to be increased up to Stiff/Dense Soil (if Soft/Loose Soil Pocket Exist at Design Pile Bottom Depth)\\P"
            "4) Curing Required for Pile Cap for 28(Twenty Eight) Days with 5mm thick Wet Jute Fabric Covered by Polly-thene Sheet\\P"
            "Use Half spacing for longitudinal bar with in diameter of piles or, densify longitudinal bars with in pile diameter")
    h2 w 1)
  ;; Materials Notes
  (pc:line (pc:L "box") (pc:spt b2x1 (- b2y2 (* 74.0 ts))) (pc:spt b2x2 (- b2y2 (* 74.0 ts))))
  (pc:mtext (pc:L "note") (pc:spt (+ b2x1 (* 4.0 ts)) (- b2y2 (* 76.0 ts))) "Materials Notes:" h1 w 1)
  (pc:line (pc:L "box") (pc:spt b2x1 (- b2y2 (* 83.5 ts))) (pc:spt b2x2 (- b2y2 (* 83.5 ts))))
  (pc:mtext (pc:L "note") (pc:spt (+ b2x1 (* 2.5 ts)) (- b2y2 (* 85.5 ts)))
    (strcat "Strength of Concrete (as per ASTM),\\Pf'c = " (pc:s "fc") " MPa(" (pc:psi (pc:n "fc")) " psi)\\P"
            "f'c = same material, same ratio and greater W/CM ratio (120mm slump) for pile cap.\\P"
            "Yield Strength of Steel Reinforcing Bar (as per ASTM),\\Pfy = " (pc:s "fy") " MPa(" (pc:psi (pc:n "fy")) " psi)")
    h2 w 1)
  ;; Failure reasons
  (pc:line (pc:L "box") (pc:spt b2x1 (- b2y2 (* 123.0 ts))) (pc:spt b2x2 (- b2y2 (* 123.0 ts))))
  (pc:mtext (pc:L "note") (pc:spt (+ b2x1 (* 2.5 ts)) (- b2y2 (* 125.0 ts)))
    (strcat "Any Structural Member may Fail or Lose serviceability due to Following Reasons -\\P"
            "i) Providing Load of Higher Occupancy Type\\Pii) Use of Unspecified Construction Materials\\P"
            "iii) Use of Unspecified Construction Methods\\Piv) Unspecified Construction Joints\\P"
            "v) Improper or Discontinuous Curing\\Pvi) Errorious Placement or Omission of Reinforcing Bars\\P"
            "vii) Improper Mixing, Improper Compaction or Segregation of Fresh Concrete.")
    h2 w 1)
  ;; --- Sheet Title below Plan (clean, no extra underline line)
  (pc:mtext (pc:L "ttl")
    (list (car *pc:sp*) (- (nth 1 *pc:bb*) (pc:U (* 54.0 ts))))
    "{\\LPILE CAP DETAILS: (PART-1)}"
    (pc:U (* 10.0 ts)) 0.0 2)
  (princ))

;; ============================================================
;;  BASEMENT SLAB SECTION (D-D)  -  NEW in v16
;;   Separate drawing, placed ABOVE the normal section X-X.
;;   Drawn only when the popup "Basement slab" = "With basement slab".
;;   Normal plan / section X-X / notes code is not used or changed here:
;;   this function only READS the same selection data and dialog values.
;;   Layout copied from "basement slab on pile cap.dxf":
;;     3" brick wall on the cap sides, mat slab flush with cap top,
;;     3" CC under the slab, mat bars (embedded into the cap), sand under CC.
;; ============================================================
;; ---------- obstacle map (section units) : callouts / texts never overlap ----------
(setq *pc:ob* nil)

(defun pc:oadd (x1 y1 x2 y2)
  (setq *pc:ob* (cons (list (min x1 x2) (min y1 y2) (max x1 x2) (max y1 y2)) *pc:ob*)))

(defun pc:ohit (x1 y1 x2 y2 / hit r)
  (setq hit nil x1 (- x1 0.5) y1 (- y1 0.5) x2 (+ x2 0.5) y2 (+ y2 0.5))
  (foreach r *pc:ob*
    (if (and (< x1 (nth 2 r)) (> x2 (nth 0 r)) (< y1 (nth 3 r)) (> y2 (nth 1 r)))
      (setq hit T)))
  hit)

;; register a line segment (axis aligned = one thin rectangle, slanted = row of small squares)
(defun pc:oseg (xa ya xb yb / n i f px py)
  (if (or (< (abs (- xa xb)) 1e-6) (< (abs (- ya yb)) 1e-6))
    (pc:oadd (- (min xa xb) 0.3) (- (min ya yb) 0.3) (+ (max xa xb) 0.3) (+ (max ya yb) 0.3))
    (progn
      (setq n (max 1 (fix (/ (distance (list xa ya) (list xb yb)) 1.2))) i 0)
      (while (<= i n)
        (setq f (/ i (float n)) px (+ xa (* f (- xb xa))) py (+ ya (* f (- yb ya))))
        (pc:oadd (- px 0.7) (- py 0.7) (+ px 0.7) (+ py 0.7))
        (setq i (1+ i))))))

;; register a text : att 4 = starts at x , 6 = ends at x , else centred
(defun pc:otext (x y s h att / w x1 x2)
  (setq w (* h 0.62 (strlen s)))
  (cond ((= att 6) (setq x1 (- x w) x2 x))
        ((= att 4) (setq x1 x x2 (+ x w)))
        (T (setq x1 (- x (/ w 2.0)) x2 (+ x (/ w 2.0)))))
  (pc:oadd x1 (- y (* 0.7 h)) x2 (+ y (* 0.7 h))))

;; text box of a leader text (same estimate as pc:call uses)
(defun pc:btxbox (lx ly txt th side / w m pad)
  (setq w (* th 0.62 (strlen txt)) pad th m (* 0.5 th))
  (if (>= side 0)
    (list (- lx m) (- ly (* 0.9 th)) (+ lx pad w m) (+ ly (* 0.9 th)))
    (list (- lx pad w m) (- ly (* 0.9 th)) (+ lx m) (+ ly (* 0.9 th)))))

;; the L-shaped legs pc:call will draw : vertical from the arrow, then horizontal
(defun pc:bsegs (arrows lx ly / res a)
  (setq res nil)
  (foreach a arrows
    (cond
      ((< (abs (- (cadr a) ly)) 0.5)
       (setq res (cons (list (car a) (cadr a) lx ly) res)))
      ((> (abs (- (car a) lx)) 1.0)
       (setq res (cons (list (car a) (cadr a) (car a) ly) res))
       (setq res (cons (list (car a) ly lx ly) res)))
      (T (setq res (cons (list (car a) (cadr a) lx ly) res)))))
  res)

(defun pc:btry (arrows lx ly txt th side / bx ok s)
  (setq bx (pc:btxbox lx ly txt th side) ok T)
  (if (pc:ohit (nth 0 bx) (nth 1 bx) (nth 2 bx) (nth 3 bx)) (setq ok nil))
  (foreach s (pc:bsegs arrows lx ly)
    (if (pc:ohit (min (nth 0 s) (nth 2 s)) (min (nth 1 s) (nth 3 s))
                 (max (nth 0 s) (nth 2 s)) (max (nth 1 s) (nth 3 s)))
      (setq ok nil)))
  ok)

(defun pc:breg (arrows lx ly txt th side / bx s)
  (foreach s (pc:bsegs arrows lx ly)
    (pc:oseg (nth 0 s) (nth 1 s) (nth 2 s) (nth 3 s)))
  (setq bx (pc:btxbox lx ly txt th side))
  (pc:oadd (nth 0 bx) (nth 1 bx) (nth 2 bx) (nth 3 bx)))

;; fixed callout (normal arrow) : draw + register
(defun pc:bfix (arrows lx ly txt th / ax side)
  (setq ax (/ (apply '+ (mapcar 'car arrows)) (float (length arrows))))
  (setq side (if (>= lx ax) 1 -1))
  (pc:call (mapcar '(lambda (a) (pc:spt (car a) (cadr a))) arrows) (pc:spt lx ly) txt (pc:U th))
  (pc:breg arrows lx ly txt th side))

;; ring (circle) round a rebar dot : the round rebar sits INSIDE the ring
(defun pc:bring (x y / )
  (pc:circ (pc:L "ldr") (pc:spt x y) (pc:U (* 1.6 (pc:n "ts")))))

(defun pc:bgrid (x0 sp xmax / lst x)
  (setq lst nil x x0)
  (while (<= x xmax) (setq lst (cons x lst) x (+ x sp)))
  (reverse lst))

(defun pc:bincol (x ivs / hit iv)
  (setq hit nil)
  (foreach iv ivs
    (if (and (> x (- (car iv) 2.0)) (< x (+ (cdr iv) 2.0))) (setq hit T)))
  hit)

(defun pc:bsortx (lst pref)
  (vl-sort lst '(lambda (p q) (< (abs (- p pref)) (abs (- q pref))))))

;; free x-intervals of [s0,e0] that are not covered by a pile
(defun pc:bfree (s0 e0 pls / cur iv p lo hi)
  (setq cur s0 iv nil)
  (foreach p pls
    (setq lo (- (car p) (cadr p)) hi (+ (car p) (cadr p)))
    (if (and (> hi cur) (< lo e0))
      (progn
        (if (> lo cur) (setq iv (cons (cons cur lo) iv)))
        (setq cur (max cur hi)))))
  (if (< cur e0) (setq iv (cons (cons cur e0) iv)))
  (reverse iv))

;; search an overlap-free ring callout : dot x (nearest first) x landing row x run x side
(defun pc:bsearch (xs ydot dirn rows runs sides txt nar sp th / res xv rv nv sv arrs i base lx ok rr a)
  (setq res nil rr (* 1.6 (pc:n "ts")))
  (foreach xv xs
    (if (not res)
      (foreach rv rows
        (if (not res)
          (foreach nv runs
            (if (not res)
              (foreach sv sides
                (if (not res)
                  (progn
                    (setq arrs nil i 0 ok T)
                    (repeat nar
                      (setq arrs (append arrs (list (list (+ xv (* i sp)) (+ ydot (* dirn rr))))))
                      (setq i (1+ i)))
                    (foreach a arrs
                      (if (pc:ohit (- (car a) rr) (- ydot rr) (+ (car a) rr) (+ ydot rr)) (setq ok nil)))
                    (if ok
                      (progn
                        (setq base (if (> sv 0)
                                     (apply 'max (mapcar 'car arrs))
                                     (apply 'min (mapcar 'car arrs))))
                        (setq lx (+ base (* sv nv)))
                        (if (pc:btry arrs lx rv txt th sv)
                          (setq res (list arrs lx rv sv))))))))))))))
  res)

;; draw a found callout : rings, leader, text, and register them
(defun pc:bcommit (res ydot txt th / arrs lx ly side rr a)
  (setq arrs (nth 0 res) lx (nth 1 res) ly (nth 2 res) side (nth 3 res)
        rr (* 1.6 (pc:n "ts")))
  (foreach a arrs
    (pc:bring (car a) ydot)
    (pc:oadd (- (car a) rr) (- ydot rr) (+ (car a) rr) (+ ydot rr)))
  (pc:call (mapcar '(lambda (q) (pc:spt (car q) (cadr q))) arrs) (pc:spt lx ly) txt (pc:U th))
  (pc:breg arrs lx ly txt th side))

;; sand hatch with rectangular holes (the text sits in a hole, hatch never touches it)
(defun pc:bseg-sand (a b ly yb yt holes / e hl r hh h ms arr arr2)
  (if (> (- b a) 0.01)
    (if *pc:pv*
      (pc:pv-add 30 T (list (pc:spt a yb) (pc:spt b yb) (pc:spt b yt) (pc:spt a yt) (pc:spt a yb)))
      (progn
      (setq e (pc:pl ly (list (pc:spt a yb) (pc:spt b yb) (pc:spt b yt) (pc:spt a yt)) T))
      (setq hl nil)
      (foreach r holes
        (setq hl (cons (pc:pl ly (list (pc:spt (nth 0 r) (nth 1 r)) (pc:spt (nth 2 r) (nth 1 r))
                                       (pc:spt (nth 2 r) (nth 3 r)) (pc:spt (nth 0 r) (nth 3 r))) T) hl)))
      (vl-catch-all-apply
        '(lambda ()
           (setq ms (pc:ms))
           (setq h (vla-addhatch ms 1 "AR-SAND" :vlax-false))
           (setq arr (vlax-make-safearray vlax-vbobject '(0 . 0)))
           (vlax-safearray-put-element arr 0 (vlax-ename->vla-object e))
           (vla-appendouterloop h (vlax-make-variant arr))
           (foreach hh hl
             (setq arr2 (vlax-make-safearray vlax-vbobject '(0 . 0)))
             (vlax-safearray-put-element arr2 0 (vlax-ename->vla-object hh))
             (vla-appendinnerloop h (vlax-make-variant arr2)))
           (vla-put-patternscale h (* 0.2 *pc:k*))
           (vla-put-patternangle h 0.0)
           (vla-put-layer h (pc:L "hatch"))
           (vla-evaluate h)))))))

(defun pc:bsection ( / sp0 ts k xc vW xl xr vT vlean vlext vplen vpbar vpcov vleg vegl vplh vcb vcs vcls vslab
                       vbst vbsl vemb vbrk vsand vbegl vmd vms vbbd vbbs vbbb
                       yb ybrk yEGL yPL ybot xs xe ym scov rdot yh xsr xer ths3 ths4 rr
                       allp pls cutpls ivs p px r hit c iv a b pshape bcut belev cur segs s q
                       e ddx spt1 spb xd1 xd2 yd1 yd2 pt ytc ybb bx1 bx2 yy cl cr ctr sl_l sl_r
                       oldtad oldasz oldtxt oldldr lo hi mid mids y0
                       sandw sandh ytx cx holes hr fi epile dxE dxC txt1 txtm txtB
                       dotsT dotsB rowsT rowsB runs sides res i n pe ex ey ylow yTd yBd dx hx side
                       yt0 yt1 yt2 xcs rowv runv sv done lx ly)
  (setq sp0 *pc:sp*)
  (setq *pc:ob* nil *pc:lb* nil)
  (setq ts (pc:n "ts") k *pc:k* xc (/ (+ (nth 0 *pc:bb*) (nth 2 *pc:bb*)) 2.0))
  (setq vW (/ *pc:W* k) xl (- (/ vW 2.0)) xr (/ vW 2.0))
  (setq vT (pc:n "T") vlean (pc:n "lean") vlext (pc:n "lext") vplen (pc:n "plen") vpbar (pc:n "pbar")
        vpcov (pc:n "pcov") vleg (pc:n "leg") vegl (pc:n "egl") vplh (pc:n "plh") vcb (pc:n "cbot")
        vcs (pc:n "cside") vcls (pc:sp "cls") vslab (pc:n "slab"))
  (setq vbst (pc:n "bst") vbsl (pc:n "bsl") vemb (pc:n "bemb") vbrk (pc:n "bbrk") vsand (pc:n "bsand")
        vbegl (pc:n "begl") vbbd (pc:s "bbd") vbbs (pc:s "bbs") vbbb (pc:n "bbb"))
  (setq vmd (pc:s "bmd") vms (pc:s "bms"))
  ;; guards
  (if (< vbst 4.0)  (setq vbst 10.0))
  (if (< vbsl 10.0) (setq vbsl 31.0))
  (if (< vemb 1.0)  (setq vemb 30.0))
  (if (<= vbrk 0.0) (setq vbrk 3.0))
  (if (< vsand 0.0) (setq vsand 0.0))
  (if (<= vbegl 0.0) (setq vbegl 84.0))
  (setq scov 1.5 rdot (* 0.75 ts k) ths3 (* 3.0 ts) ths4 (* 4.0 ts) rr (* 1.6 ts))
  ;; ---- levels (y = 0 is the cap bottom, like the normal section)
  (setq yb (- vT vbst)                    ; slab bottom
        ybrk (- yb vlean))                ; top of brick wall (under the CC)
  (if (< ybrk 1.0) (setq ybrk 1.0))
  (setq yEGL (+ vT vbegl) yPL (+ yEGL vplh) ybot (- (+ vlean vplen)))
  (setq xs (- xl vbsl) xe (+ xr vbsl) ym (+ yb (/ vbst 2.0)))
  (setq sl_l (+ xs 5.4) sl_r (- xe 7.4))
  ;; ---- piles / columns cut by the section line (same collection as the normal section)
  (setq pshape (cadddr (car *pc:piles*)))
  (setq allp (mapcar '(lambda (p) (list (/ (- (car p) xc) k) (cadr p) (/ (caddr p) k))) *pc:piles*))
  (setq allp (vl-sort allp '(lambda (a b) (< (car a) (car b)))))
  (setq pls nil)
  (foreach p allp
    (setq px (car p) r (caddr p))
    (setq hit (<= (abs (- (cadr p) *pc:yc*)) (+ (* r k) (* 1e-6 k))))
    (if (or (not pls) (> (abs (- px (car (car pls)))) 0.5))
      (setq pls (cons (list px r hit) pls))
      (if hit (setq pls (cons (list px r T) (cdr pls))))))
  (setq pls (reverse pls))
  (setq cutpls (vl-remove-if-not 'caddr pls))
  (if (not cutpls) (setq cutpls pls))
  (setq ivs nil)
  (foreach c *pc:cols*
    (if (<= (abs (- (cadr c) *pc:yc*)) (/ (cadddr c) 2.0))
      (setq ivs (cons (cons (/ (- (car c) (/ (caddr c) 2.0) xc) k) (/ (- (+ (car c) (/ (caddr c) 2.0)) xc) k)) ivs))))
  (if (not ivs)
    (progn (setq c (car *pc:cols*))
      (setq ivs (list (cons (/ (- (car c) (/ (caddr c) 2.0) xc) k) (/ (- (+ (car c) (/ (caddr c) 2.0)) xc) k))))))
  (setq ivs (vl-sort ivs '(lambda (a b) (< (car a) (car b)))))
  (setq a (car (car ivs)) b (cdr (last ivs)))
  ;; ---- pile lines are obstacles (cut AND elevation piles)
  (foreach p pls
    (setq lo (- (car p) (cadr p)) hi (+ (car p) (cadr p)))
    (pc:oadd (- lo 0.3) (- ybot 2.0) (+ lo 0.3) vpcov)
    (pc:oadd (- hi 0.3) (- ybot 2.0) (+ hi 0.3) vpcov)
    (pc:oadd lo (- ybot 2.0) hi (+ ybot 2.0)))
  ;; ---- pile cap outline : sides always run up to the slab bottom, top has gaps where columns rise
  (pc:line (pc:L "cap") (pc:spt xl 0.0) (pc:spt xl yb))
  (pc:line (pc:L "cap") (pc:spt xr 0.0) (pc:spt xr yb))
  (setq cur (list (pc:spt xl vT)))
  (foreach iv ivs
    (pc:pl (pc:L "cap") (append cur (list (pc:spt (car iv) vT))) nil)
    (setq cur (list (pc:spt (cdr iv) vT))))
  (pc:pl (pc:L "cap") (append cur (list (pc:spt xr vT))) nil)
  ;; ---- mat slab outline (top flush with cap top) with zig-zag break at both ends
  (pc:pl (pc:L "cap")
    (list (pc:spt xl yb) (pc:spt xs yb) (pc:spt xs (- ym 0.8)) (pc:spt (+ xs 2.4) (+ ym 0.12))
          (pc:spt (- xs 2.4) (- ym 0.17)) (pc:spt xs (+ ym 0.91)) (pc:spt xs vT) (pc:spt xl vT))
    nil)
  (pc:pl (pc:L "cap")
    (list (pc:spt xr yb) (pc:spt xe yb) (pc:spt xe (- ym 0.8)) (pc:spt (- xe 2.4) (+ ym 0.12))
          (pc:spt (+ xe 2.4) (- ym 0.17)) (pc:spt xe (+ ym 0.91)) (pc:spt xe vT) (pc:spt xr vT))
    nil)
  ;; ---- brick walls outside both cap faces
  (setq e (pc:pl (pc:L "lean")
            (list (pc:spt (- xl vbrk) 0.0) (pc:spt xl 0.0) (pc:spt xl ybrk) (pc:spt (- xl vbrk) ybrk)) T))
  (pc:hatch (pc:L "hatch") e "AR-B816" (* 0.2 k) 0.0)
  (setq e (pc:pl (pc:L "lean")
            (list (pc:spt xr 0.0) (pc:spt (+ xr vbrk) 0.0) (pc:spt (+ xr vbrk) ybrk) (pc:spt xr ybrk)) T))
  (pc:hatch (pc:L "hatch") e "AR-B816" (* 0.2 k) 0.0)
  ;; ---- CC under the mat slab
  (pc:seg-lean xs xl (pc:L "lean") ybrk yb)
  (pc:seg-lean xr xe (pc:L "lean") ybrk yb)
  ;; ---- CC + compacted sand under the cap, between the cut piles
  (setq segs nil cur (- xl vlext))
  (foreach p cutpls
    (setq segs (cons (cons cur (- (car p) (cadr p))) segs))
    (setq cur (+ (car p) (cadr p))))
  (setq segs (reverse (cons (cons cur (+ xr vlext)) segs)))
  (setq sandw (* 7.95 ts) sandh (* 2.02 ts) ytx (- (+ vlean (/ vsand 2.0))))
  (foreach s segs
    (pc:seg-lean (car s) (cdr s) (pc:L "lean") (- vlean) 0.0)
    (setq holes nil)
    ;; "Compacted Sand" goes into the first pile-free gap wide enough for it
    (if (>= vsand 2.5)
      (progn
        (setq fi (vl-remove-if '(lambda (q) (< (- (cdr q) (car q)) (+ sandw 1.0)))
                               (pc:bfree (car s) (cdr s) pls)))
        (if fi
          (progn
            (setq q (car fi) cx (/ (+ (car q) (cdr q)) 2.0))
            (setq hr (list (- cx (/ sandw 2.0)) (- ytx (/ sandh 2.0)) (+ cx (/ sandw 2.0)) (+ ytx (/ sandh 2.0))))
            (setq holes (list hr))
            (pc:mtext (pc:L "txt") (pc:spt (- (nth 2 hr) (* 0.53 ts)) ytx)
                      "Compacted Sand" (pc:U (* 1.1 ts)) 0.0 6)
            (pc:oadd (nth 0 hr) (nth 1 hr) (nth 2 hr) (nth 3 hr))))))
    (if (> vsand 0.0)
      (pc:bseg-sand (car s) (cdr s) (pc:L "lean") (- (+ vlean vsand)) (- vlean) holes)))
  ;; ---- piles
  (setq bcut (pc:make-pile-block (cadr (car pls)) vlean vplen vpbar vpcov T pshape))
  (setq belev (pc:make-pile-block (cadr (car pls)) vlean vplen vpbar vpcov nil pshape))
  (foreach p pls
    (pc:insert-block (if (caddr p) bcut belev) (pc:spt (car p) 0.0)))
  ;; ---- CC cover blocks between pile head and cap jali bottom
  (if (> vcb vpcov)
    (foreach p pls
      (pc:pl (pc:L "lean")
        (list (pc:spt (- (car p) 1.5) vpcov)
              (pc:spt (+ (car p) 1.5) vpcov)
              (pc:spt (+ (car p) 1.5) vcb)
              (pc:spt (- (car p) 1.5) vcb))
        T)))
  ;; ---- cap bottom rod (open box turned up at both ends)
  (setq xsr (+ xl vcs 0.14) xer (- xr vcs 0.14))
  (setq yh (- vT 4.5))
  (if (< yh (+ vcb 2.0)) (setq yh (+ vcb 2.0)))
  (pc:pl (pc:L "rod")
    (list (pc:spt xsr yh) (pc:spt xsr vcb) (pc:spt xer vcb) (pc:spt xer yh)) nil)
  (if (> vbbb 0.0)
    (progn   ; bundled bars
      (pc:line (pc:L "rod") (pc:spt xsr (+ vcb 0.5)) (pc:spt xer (+ vcb 0.5)))
      (pc:line (pc:L "rod") (pc:spt (- xer (min 24.6 (* 0.4 (- xer xsr)))) (+ vcb 1.5)) (pc:spt xer (+ vcb 1.5)))))
  ;; ---- cap bottom bar : round bar dots along the bottom rod
  (setq spb (max 0.5 (atof vbbs)) yBd (+ vcb (* 0.9 ts)))
  (setq dotsB (pc:bgrid (+ xsr 2.5) spb (- xer 2.0)))
  (foreach ddx dotsB
    (pc:dot (pc:L "dot") (pc:spt ddx yBd) rdot))
  ;; ---- mat slab rebar : top bar full length, bottom bars embedded into the cap
  (pc:line (pc:L "rod") (pc:spt xs (- vT scov)) (pc:spt xe (- vT scov)))
  (pc:line (pc:L "rod") (pc:spt xs (+ yb scov)) (pc:spt (+ xl vemb) (+ yb scov)))
  (pc:line (pc:L "rod") (pc:spt (- xr vemb) (+ yb scov)) (pc:spt xe (+ yb scov)))
  (setq spt1 (pc:sp "bms") yTd (- vT scov (* 0.9 ts)))
  ;; top mat bar : round bar dots along the FULL slab length (also under the column)
  (setq dotsT (pc:bgrid (+ xs 1.9) spt1 (- xe 1.9)))
  (foreach ddx dotsT
    (pc:dot (pc:L "dot") (pc:spt ddx yTd) rdot))
  (setq ddx (+ xs 1.9))
  (while (<= ddx (min (+ xl vemb) xr))
    (pc:dot (pc:L "dot") (pc:spt ddx (+ yb scov (* 0.9 ts))) rdot)
    (setq ddx (+ ddx spt1)))
  (setq ddx (- xe 1.9))
  (while (>= ddx (max (- xr vemb) xl))
    (pc:dot (pc:L "dot") (pc:spt ddx (+ yb scov (* 0.9 ts))) rdot)
    (setq ddx (- ddx spt1)))
  ;; ---- side binder dots (2 + 2)
  (setq xd1 (+ xl vcs 1.04) xd2 (- xr vcs 1.04)
        yd2 (- yb 3.34) yd1 (- yd2 7.0))
  (foreach pt (list (list xd1 yd1) (list xd1 yd2) (list xd2 yd1) (list xd2 yd2))
    (pc:dot (pc:L "dot") (pc:spt (car pt) (cadr pt)) (* 0.9 ts k)))
  ;; ---- column : outline, bars, ties, top break
  (setq ytc (+ yPL 30.25) ybb (+ vcb 1.67))
  (foreach iv ivs
    (pc:line (pc:L "col") (pc:spt (car iv) vT) (pc:spt (car iv) ytc))
    (pc:line (pc:L "col") (pc:spt (cdr iv) vT) (pc:spt (cdr iv) ytc))
    (pc:hbrk (- (car iv) 5.4) (+ (cdr iv) 5.4) ytc)
    (setq bx1 (+ (car iv) 2.5) bx2 (- (cdr iv) 2.5))
    (pc:pl (pc:L "rod")
      (list (pc:spt bx1 ytc) (append (pc:spt bx1 (+ ybb 3.07)) (list -0.41421356))
            (pc:spt (- bx1 3.07) ybb) (pc:spt (- bx1 vleg) ybb)) nil)
    (pc:line (pc:L "rod") (pc:spt (/ (+ bx1 bx2) 2.0) ytc) (pc:spt (/ (+ bx1 bx2) 2.0) ybb))
    (pc:pl (pc:L "rod")
      (list (pc:spt bx2 ytc) (append (pc:spt bx2 (+ ybb 3.07)) (list 0.41421356))
            (pc:spt (+ bx2 3.07) ybb) (pc:spt (+ bx2 vleg) ybb)) nil)
    (setq yy (+ ybb vcls 1.5))
    (while (< yy (- ytc 2.0))
      (pc:line (pc:L "tie") (pc:spt bx1 yy) (pc:spt bx2 yy))
      (setq yy (+ yy vcls))))
  (setq bx1 (+ a 2.5) bx2 (- b 2.5) ctr (/ (+ bx1 bx2) 2.0))
  ;; ---- E.G.L (broken at the column), on-grade slab, level texts
  (pc:line (pc:L "lvl") (pc:spt (- xs 16.4) yEGL) (pc:spt a yEGL))
  (pc:line (pc:L "lvl") (pc:spt b yEGL) (pc:spt (- xe 7.4) yEGL))
  (pc:line (pc:L "slab") (pc:spt a yPL) (pc:spt sl_l yPL))
  (pc:line (pc:L "slab") (pc:spt a (- yPL vslab)) (pc:spt sl_l (- yPL vslab)))
  (pc:line (pc:L "slab") (pc:spt b yPL) (pc:spt sl_r yPL))
  (pc:line (pc:L "slab") (pc:spt b (- yPL vslab)) (pc:spt sl_r (- yPL vslab)))
  (pc:brk sl_l (- yPL 0.5))
  (pc:brk sl_r (- yPL 0.5))
  (pc:mtext (pc:L "lvl") (pc:spt (- a 16.1) (+ yEGL 3.5)) "E.G.L. =  (0'-0\")" (pc:U (* 4.2 ts)) 0.0 6)
  (pc:mtext (pc:L "lvl") (pc:spt (- xe 17.8) (+ yEGL 3.5)) "E.G.L. =  (0'-0\")" (pc:U (* 4.2 ts)) 0.0 6)
  (setq txt1 (strcat "PC TOP =  (-" (pc:ftin vbegl) ")"))
  (pc:mtext (pc:L "lvl") (pc:spt (- a 9.2) (+ vT 3.7)) txt1 (pc:U (* 4.2 ts)) 0.0 6)
  (setq txtm (strcat "P.L =+ " (pc:ftin vplh)))
  (pc:mtext (pc:L "lvl") (pc:spt (- a 17.5) (+ yPL 3.6)) txtm (pc:U (* 4.2 ts)) 0.0 6)
  ;; register level lines / texts / slab
  (pc:oseg (- xs 16.4) yEGL a yEGL)
  (pc:oseg b yEGL (- xe 7.4) yEGL)
  (pc:oadd a (- yPL vslab) sl_l yPL)
  (pc:oadd b (- yPL vslab) sl_r yPL)
  (pc:oadd (- sl_l 2.0) (- yPL 10.0) (+ sl_l 2.0) (+ yPL 3.0))
  (pc:oadd (- sl_r 2.0) (- yPL 10.0) (+ sl_r 2.0) (+ yPL 3.0))
  (pc:otext (- a 16.1) (+ yEGL 3.5) "E.G.L. =  (0'-0\")" (* 4.2 ts) 6)
  (pc:otext (- xe 17.8) (+ yEGL 3.5) "E.G.L. =  (0'-0\")" (* 4.2 ts) 6)
  (pc:otext (- a 9.2) (+ vT 3.7) txt1 (* 4.2 ts) 6)
  (pc:otext (- a 17.5) (+ yPL 3.6) txtm (* 4.2 ts) 6)
  ;; ---- texts inside the slab / CC
  (pc:mtext (pc:L "txt") (pc:spt (- xl 8.2) (+ yb (/ vbst 2.0) -1.0)) "MAT SLAB" (pc:U (* 2.5 ts)) 0.0 6)
  (pc:mtext (pc:L "txt") (pc:spt (+ xr 8.2) (+ yb (/ vbst 2.0) -1.0)) "MAT SLAB" (pc:U (* 2.5 ts)) 0.0 4)
  (pc:mtext (pc:L "txt") (pc:spt (- xl (* 0.54 vbsl)) (+ ybrk (/ vlean 2.0)))
            (strcat (pc:dstr vlean) " CC") (pc:U (* 1.5 ts)) 0.0 6)
  (pc:mtext (pc:L "txt") (pc:spt (+ xr (* 0.54 vbsl)) (+ ybrk (/ vlean 2.0)))
            (strcat (pc:dstr vlean) " CC") (pc:U (* 1.5 ts)) 0.0 6)
  ;; ---- dimensions
  (setq cl (- xs 9.74) cr (+ xe 7.2))
  (pc:dim (pc:spt (- xl vbrk) 0.0) (pc:spt xs yb) (pc:spt cl (/ yb 2.0)) nil)
  (pc:dim (pc:spt xs yb) (pc:spt xs vT) (pc:spt cl (/ (+ yb vT) 2.0)) nil)
  (pc:dim (pc:spt xs vT) (pc:spt xs yEGL) (pc:spt cl (/ (+ vT yEGL) 2.0)) nil)
  (pc:dim (pc:spt xs yEGL) (pc:spt xs yPL) (pc:spt cl (/ (+ yEGL yPL) 2.0)) nil)
  (pc:dim (pc:spt (+ xr vlext) (- vlean)) (pc:spt (+ xr vlext) 0.0) (pc:spt cr (/ (- vlean) 2.0))
          (pc:dstr vlean))
  (pc:dim (pc:spt (+ xr vlext) 0.0) (pc:spt xe vT) (pc:spt cr (/ vT 2.0)) nil)
  (pc:dim (pc:spt xe vT) (pc:spt xe yPL) (pc:spt cr (/ (+ vT yPL) 2.0)) nil)
  ;; mat bar embedment into the cap
  (pc:dim (pc:spt xl yb) (pc:spt (+ xl vemb) (+ yb scov)) (pc:spt (+ xl (/ vemb 2.0)) (- ybrk 0.4)) nil)
  (pc:dim (pc:spt (- xr vemb) (+ yb scov)) (pc:spt xr yb) (pc:spt (- xr (/ vemb 2.0)) (- ybrk 0.4)) nil)
  ;; pile embed in cap / cover above pile head : on the elevation pile when there is one
  (setq epile nil)
  (foreach p pls (if (and (not epile) (not (caddr p))) (setq epile p)))
  (if epile
    (setq dxE (- (car epile) (cadr epile)) dxC dxE)
    (setq dxE (- (car (car cutpls)) (cadr (car cutpls)))
          dxC (- (car (last cutpls)) (cadr (last cutpls)))))
  (pc:dim (pc:spt dxE 0.0) (pc:spt dxE vpcov) (pc:spt (- dxE 3.2) (/ vpcov 2.0)) nil)
  (if (> vcb vpcov)
    (pc:dim (pc:spt dxC vpcov) (pc:spt dxC vcb) (pc:spt (- dxC 3.2) (/ (+ vpcov vcb) 2.0)) nil))
  ;; column bar legs
  (pc:dim (pc:spt bx1 ybb) (pc:spt (- bx1 vleg) ybb) (pc:spt (- bx1 (/ vleg 2.0)) (+ ybb 4.2)) nil)
  (pc:dim (pc:spt bx2 ybb) (pc:spt (+ bx2 vleg) ybb) (pc:spt (+ bx2 (/ vleg 2.0)) (+ ybb 4.2)) nil)
  ;; register the dimensions
  (pc:oadd (- cl 0.3) -1.0 (+ cl 0.3) (+ yPL 1.0))
  (setq mids (list (/ yb 2.0) (/ (+ yb vT) 2.0) (/ (+ vT yEGL) 2.0) (/ (+ yEGL yPL) 2.0)))
  (foreach mid mids (pc:oadd (- cl 5.0) (- mid 4.5) cl (+ mid 4.5)))
  (foreach y0 (list 0.0 yb vT yEGL yPL) (pc:oadd cl (- y0 0.3) xs (+ y0 0.3)))
  (pc:oadd (- cr 0.3) (- vlean) (+ cr 0.3) (+ yPL 1.0))
  (foreach mid (list (/ (- vlean) 2.0) (/ vT 2.0) (/ (+ vT yPL) 2.0))
    (pc:oadd (- cr 5.0) (- mid 4.5) cr (+ mid 4.5)))
  (pc:oadd (+ xr vlext) (- (- vlean) 0.3) cr (+ (- vlean) 0.3))
  (pc:oadd (+ xr vlext) -0.3 cr 0.3)
  (pc:oadd xe (- vT 0.3) cr (+ vT 0.3))
  (pc:oadd xe (- yPL 0.3) cr (+ yPL 0.3))
  (pc:oadd (- dxE 8.0) -0.3 (+ dxE 0.3) (+ vcb 1.0))
  (if (/= dxC dxE) (pc:oadd (- dxC 8.0) -0.3 (+ dxC 0.3) (+ vcb 1.0)))
  (pc:oadd (- bx1 vleg 0.3) (+ ybb 2.0) (+ bx1 0.3) (+ ybb 9.0))
  (pc:oadd (- bx2 0.3) (+ ybb 2.0) (+ bx2 vleg 0.3) (+ ybb 9.0))
  ;; ---- leaders / callouts
  (setq oldtad (getvar "DIMTAD") oldasz (getvar "DIMASZ") oldtxt (getvar "DIMTXT"))
  (setvar "DIMTAD" 0) (setvar "DIMASZ" (pc:U (* 1.5 ts)))
  ;; binder (2 dots inside rings, one text)
  (setvar "DIMTXT" (pc:U (* 2.4 ts)))
  (setq oldldr (getvar "DIMLDRBLK") txtB (strcat (pc:s "bind") "mm%%C binder"))
  (setq ex (- xl 10.15) ey (+ vT 9.3))
  (setvar "DIMLDRBLK" ".")
  (foreach yy (list yd1 yd2)
    (pc:bring xd1 yy)
    (pc:oadd (- xd1 rr) (- yy rr) (+ xd1 rr) (+ yy rr))
    (setq pe (pc:bedge xd1 yy ex ey rr))
    (pc:oseg (car pe) (cadr pe) ex ey)
    (pc:defldr (list (pc:spt (car pe) (cadr pe)) (pc:spt ex ey) (pc:spt (- xl 14.3) ey))
               (if (= yy yd1) txtB nil)))
  (pc:oseg ex ey (- xl 14.3) ey)
  (pc:otext (- xl 15.3) ey txtB (* 2.4 ts) 6)
  (pc:ldrset oldldr)
  ;; brick walls (normal arrow)
  (setvar "DIMTXT" (pc:U (* 2.5 ts)))
  (pc:defldr (list (pc:spt (- xl vbrk) (* 0.43 ybrk)) (pc:spt (- xl vbrk 4.1) (* 0.68 ybrk))
                   (pc:spt (- xl vbrk 6.9) (* 0.68 ybrk)))
             (strcat (pc:dstr vbrk) " brick wall"))
  (pc:oseg (- xl vbrk) (* 0.43 ybrk) (- xl vbrk 4.1) (* 0.68 ybrk))
  (pc:oseg (- xl vbrk 4.1) (* 0.68 ybrk) (- xl vbrk 6.9) (* 0.68 ybrk))
  (pc:otext (- xl vbrk 7.9) (* 0.68 ybrk) (strcat (pc:dstr vbrk) " brick wall") (* 2.5 ts) 6)
  (pc:defldr (list (pc:spt (+ xr vbrk) (* 0.41 ybrk)) (pc:spt (+ xr vbrk 4.1) (* 0.66 ybrk))
                   (pc:spt (+ xr vbrk 6.9) (* 0.66 ybrk)))
             (strcat (pc:dstr vbrk) " brick wall"))
  (pc:oseg (+ xr vbrk) (* 0.41 ybrk) (+ xr vbrk 4.1) (* 0.66 ybrk))
  (pc:oseg (+ xr vbrk 4.1) (* 0.66 ybrk) (+ xr vbrk 6.9) (* 0.66 ybrk))
  (pc:otext (+ xr vbrk 7.9) (* 0.66 ybrk) (strcat (pc:dstr vbrk) " brick wall") (* 2.5 ts) 4)
  (setvar "DIMTAD" oldtad) (setvar "DIMASZ" oldasz) (setvar "DIMTXT" oldtxt)
  ;; column schedule : two arrows on two tie lines, text in the first free place
  (setq yt0 (+ ybb vcls 1.5)
        yt1 (+ yt0 (* vcls (fix (+ 0.5 (/ (- (+ vT 27.0) yt0) vcls)))))
        yt2 (+ yt1 vcls)
        xcs (+ ctr (* 0.38 (- bx2 ctr))))
  (if (> yt2 (- ytc 3.0)) (setq yt2 yt1))
  (setq done nil i 0)
  (while (and (not done) (< i 10))
    (setq rowv (+ vT 42.04 (* 6.2 ts i)))
    (foreach runv (list 20.3 14.0 26.0)
      (foreach sv (list 1 -1)
        (if (not done)
          (progn
            (setq lx (+ xcs (* sv runv)))
            (if (pc:btry (list (list xcs yt1) (list xcs yt2)) lx rowv "AS PER COLUMN SCHEDULE" ths3 sv)
              (setq done (list lx rowv)))))))
    (setq i (1+ i)))
  (if (not done) (setq done (list (+ xcs 20.3) (+ vT 42.04))))
  (pc:bfix (list (list xcs yt1) (list xcs yt2)) (car done) (cadr done) "AS PER COLUMN SCHEDULE" ths3)
  (pc:bfix (list (list b (+ vT 58.0))) (+ b 14.8) (+ vT 58.0) "COLUMN" ths3)
  ;; the column itself is an obstacle for everything that comes later
  (foreach iv ivs (pc:oadd (- (car iv) 0.3) vT (+ (cdr iv) 0.3) (+ ytc 3.0)))
  ;; on-grade slab
  (pc:bfix (list (list (+ b 35.3) yPL)) (+ b 38.8) (+ yPL 11.2)
           (strcat (pc:dstr vslab) " On Grade Slab") ths4)
  ;; piles
  (setq y0 (- (+ vlean vsand 7.8)))
  (setq lo (- (car (car cutpls)) (cadr (car cutpls))) hi (+ (car (last cutpls)) (cadr (last cutpls))))
  (pc:bfix (list (list lo y0)) (- lo 9.2) y0 "PILE" ths3)
  (pc:bfix (list (list hi y0)) (+ hi 9.2) y0 "PILE" ths3)
  ;; ---- top mat rebar : callouts on round top-bar dots (ring head), nearest overlap-free place
  (setq dotsT (vl-remove-if '(lambda (x) (pc:bincol x ivs)) dotsT))
  (setq rowsT nil i 0)
  (repeat 16 (setq rowsT (append rowsT (list (+ vT (* 7.5 ts) (* 6.2 ts i)))) i (1+ i)))
  (setq runs (list 6.0 11.0 17.5) sides (list 1 -1))
  (setq oldldr (getvar "DIMLDRBLK"))
  (setvar "DIMLDRBLK" ".")
  (setq txt1 (strcat vmd "mm%%C@" vms "\"c/c"))
  (setq i 0)
  (foreach q (list (list (+ xs 4.35) "(MAT REBAR)")
                   (list (max (+ b 6.0) (- xr 38.8)) txt1)
                   (list (max (+ b 14.0) (- xr 30.2)) txt1))
    (if dotsT
      (progn
        (setq res (pc:bsearch (pc:bsortx dotsT (car q)) yTd 1 rowsT runs sides (cadr q) 1 0.0 ths3))
        (if (not res)
          (progn
            (princ "\nPCAP: no overlap-free place found for a mat callout.")
            (setq res (list (list (list (car (pc:bsortx dotsT (car q))) (+ yTd rr)))
                            (+ (car (pc:bsortx dotsT (car q))) 11.0) (car rowsT) 1))))
        (if (= i 1)
          (progn
            ;; long horizontal top mat rebar: normal arrow, NO circle
            (setq dx (car (car (nth 0 res)))
                  lx (nth 1 res)
                  ly (nth 2 res)
                  side (nth 3 res)
                  hx (+ dx (/ spt1 2.0)))
            (if (> hx (- xe 1.5)) (setq hx (- dx (/ spt1 2.0))))
            (pc:ldrset oldldr)
            (pc:call (list (pc:spt hx (- vT scov))) (pc:spt lx ly) (cadr q) (pc:U ths3))
            (pc:breg (list (list hx (- vT scov))) lx ly (cadr q) ths3 side)
            (setvar "DIMLDRBLK" "."))
          (pc:bcommit res yTd (cadr q) ths3))))
    (setq i (1+ i)))
  (pc:ldrset oldldr)
  ;; ---- cap bottom bars : callouts on round bottom dots, text lands below the piles
  (setq rowsB nil i 0)
  (repeat 10 (setq rowsB (append rowsB (list (- ybot (* 6.0 ts) (* 6.2 ts i)))) i (1+ i)))
  (setq runs (list 8.0 14.0 20.0) sides (list 1 -1) ylow (car rowsB))
  (setq txt1 (strcat vbbd "mm%%C@" vbbs "\"c/c"))
  (setq oldldr (getvar "DIMLDRBLK"))
  (setvar "DIMLDRBLK" ".")
  (setq i 0)
  (foreach q (append (list (list txt1 1))
                     (if (> vbbb 0.0)
                       (list (list (strcat (pc:s "bbb") "mm%%C+" vbbd "mm%%C@" vbbs "\"c/c[Bundle]") 2))
                       nil)
                     (list (list txt1 1)))
    (if dotsB
      (progn
        (setq res (pc:bsearch (pc:bsortx dotsB (* 0.3 xer)) yBd -1 rowsB runs sides (car q) (cadr q) spb ths3))
        (if (not res)
          (progn
            (princ "\nPCAP: no overlap-free place found for a cap bottom callout.")
            (setq res (list (list (list (car (pc:bsortx dotsB (* 0.3 xer))) (- yBd rr)))
                            (+ (car (pc:bsortx dotsB (* 0.3 xer))) 12.0) (car rowsB) 1))))
        (cond
          ((= (cadr q) 2)
           ;; Bundle: 1 circle ring on dot rebar (no arrow) + 1 normal arrow on long horizontal rebar (no circle)
           (setq dx (car (car (nth 0 res)))
                 lx (nth 1 res)
                 ly (nth 2 res)
                 side (nth 3 res)
                 hx (+ dx (/ spb 2.0)))
           (if (> hx (- xer 1.5)) (setq hx (- dx (/ spb 2.0))))
           (pc:bring dx yBd)
           (pc:oadd (- dx rr) (- yBd rr) (+ dx rr) (+ yBd rr))
           (setvar "DIMLDRBLK" ".")
           (pc:call (list (pc:spt dx (- yBd rr))) (pc:spt lx ly) (car q) (pc:U ths3))
           (pc:ldrset oldldr)
           (pc:call (list (pc:spt hx vcb)) (pc:spt lx ly) nil (pc:U ths3))
           (pc:breg (list (list dx (- yBd rr)) (list hx vcb)) lx ly (car q) ths3 side)
           (setvar "DIMLDRBLK" "."))
          ((= i 0)
           ;; 1st bottom bar callout: normal arrow on LONG horizontal bottom rebar (no circle)
           (setq dx (car (car (nth 0 res)))
                 lx (nth 1 res)
                 ly (nth 2 res)
                 side (nth 3 res)
                 hx (+ dx (/ spb 2.0)))
           (if (> hx (- xer 1.5)) (setq hx (- dx (/ spb 2.0))))
           (pc:ldrset oldldr)
           (pc:call (list (pc:spt hx vcb)) (pc:spt lx ly) (car q) (pc:U ths3))
           (pc:breg (list (list hx vcb)) lx ly (car q) ths3 side)
           (setvar "DIMLDRBLK" "."))
          (T
           ;; 2nd bottom bar callout: circle ring on transverse dot rebar (no arrow)
           (pc:bcommit res yBd (car q) ths3)))
        (setq ylow (min ylow (nth 2 res)))))
    (setq i (1+ i)))
  (pc:ldrset oldldr)
  ;; ---- title (below the lowest callout)
  (pc:mtext (pc:L "ttl") (pc:spt 0.0 (- ylow (* 8.0 ts))) "SECTION (D-D)" (pc:U (* 4.18 ts)) 0.0 2)
  (setq *pc:sp* sp0 *pc:ob* nil)
  (princ "\nPCAP v19: basement slab section (D-D) drawn (replaces section X-X).")
  (princ))

;; ============================================================
;;  MAIN (bulletproof CAD state preservation)
;; ============================================================
(defun pc:sv ()
  ;; always refresh: a stale snapshot from an aborted run must never be reused
  (setq *pc:sv*
    (mapcar '(lambda (v) (cons v (getvar v)))
            '("CMDECHO" "OSMODE" "ORTHOMODE" "CLAYER" "FILLMODE" "AUTOSNAP" "DIMTAD" "DIMASZ" "DIMTXT" "DIMLDRBLK" "NOMUTT")))
  (setq *pc:od* (getvar "DIMSTYLE")))

(defun pc:rest ( / x)
  (if *pc:od*
    (progn
      (if (tblsearch "DIMSTYLE" *pc:od*)
        (vl-catch-all-apply
          '(lambda () (command "_.-dimstyle" "_Restore" *pc:od*))))
      (setq *pc:od* nil)))
  (if *pc:sv*
    (progn
      (foreach x *pc:sv*
        (vl-catch-all-apply 'setvar (list (car x) (cdr x))))
      (setq *pc:sv* nil))))

(defun pc:err (m)
  (if *pc:ug*
    (progn
      (vl-catch-all-apply '(lambda () (command "_.undo" "_End")))
      (setq *pc:ug* nil)))
  (pc:rest)
  (if (and m (not (wcmatch (strcase m) "*CANCEL*,*QUIT*,*EXIT*")))
    (princ (strcat "\nPCAP error: " m)))
  (if *pc:olderr* (setq *error* *pc:olderr* *pc:olderr* nil))
  (princ))

;; ############################################################################
;; METER MODE  (same method as FBS)
;;  geometry stays in INCH.  After drawing, new dimensions and texts are converted:
;;   inch -> mm (x25)       feet-inch -> m (1 ft = chosen value)
;; ############################################################################
(defun pc:m-numch (c) (member c '("0" "1" "2" "3" "4" "5" "6" "7" "8" "9" ".")))
(defun pc:m-numstart (s e)
  (while (and (> e 0) (pc:m-numch (substr s e 1))) (setq e (1- e)))
  (1+ e))
(defun pc:m-2dec (v / sg n r)
  (setq sg (if (< v 0.0) "-" "") v (abs v))
  (setq n (fix (+ (* v 100.0) 0.5)) r (rem n 100))
  (strcat sg (itoa (/ n 100)) "." (if (< r 10) "0" "") (itoa r)))

;; 12" -> 300mm     4'-6" -> 1.35 m
(defun pc:m-text (s / i j k n ft out lpos nx)
  (setq i 1 out "" lpos 1)
  (while (<= i (strlen s))
    (if (= (substr s i 1) "\"")
      (progn
        (setq j (pc:m-numstart s (1- i)))
        (if (< j i)
          (progn
            (setq n (atof (substr s j (- i j))) ft nil)
            (if (and (> j 3) (= (substr s (- j 2) 2) "'-"))
              (progn
                (setq k (pc:m-numstart s (- j 3)))
                (if (< k (- j 2)) (setq ft (atof (substr s k (- j 2 k))) j k))))
            (setq nx (strcase (substr s (1+ i) 3))
                  out (strcat out (substr s lpos (- j lpos))
                              (if ft
                                (strcat (pc:m-2dec (* (+ ft (/ n 12.0)) (pc:mper))) " m")
                                (strcat (itoa (fix (+ (* n 25.0) 0.5))) "mm"))
                              (if (= nx "C/C") " " ""))
                  lpos (1+ i))))))
    (setq i (1+ i)))
  (strcat out (substr s lpos)))

;; metric dimension style, copy of PCAP_F  (m style : f/12 per inch ; mm style : x25)
(defun pc:m-style (name lfac post dec / cur v)
  (if (not (tblsearch "DIMSTYLE" name))
    (progn
      (setq cur (getvar "DIMSTYLE"))
      (command "_.-dimstyle" "_Restore" "PCAP_F")
      (foreach v (list (list "DIMLUNIT" 2) (list "DIMDEC" dec) (list "DIMZIN" (if (> dec 0) 0 8))
                       (list "DIMRND" 0.0) (list "DIMLFAC" lfac) (list "DIMPOST" post))
        (setvar (car v) (cadr v)))
      (command "_.-dimstyle" "_Save" name)
      (command "_.-dimstyle" "_Restore" cur)))
  name)

(defun pc:ents-since (e0 / e lst)
  (setq e (if e0 (entnext e0) (entnext)) lst nil)
  (while e
    (if (and (entget e)
             (not (member (cdr (assoc 0 (entget e))) '("ATTRIB" "SEQEND" "VERTEX"))))
      (setq lst (cons e lst)))
    (setq e (entnext e)))
  (reverse lst))

(defun pc:metric-convert (lst / e d ty old new obj f nm ss done cur v meas)
  (setq cur (getvar "DIMSTYLE") f (pc:mper))
  ;; --- dimensions : text overrides are converted as text, measured ones get a metric style
  (foreach e lst
    (if (and (setq d (entget e)) (= (cdr (assoc 0 d)) "DIMENSION"))
      (progn
        (setq old (cdr (assoc 1 d)))
        (if (and old (/= old "") (/= old "<>"))
          nil
          (progn
            (setq meas (cdr (assoc 42 d)))
            (setq nm (if (and meas (>= (/ meas *pc:k*) 11.999))
                       (pc:m-style (strcat "PCAP_M_M" (itoa (fix (+ (* f 10000.0) 0.5)))) (/ f 12.0) "<> m" 2)
                       (pc:m-style "PCAP_M_MM" 25.0 "<>mm" 0)))
            (if (not (setq ss (cadr (assoc nm done))))
              (setq ss (ssadd) done (cons (list nm ss) done)))
            (ssadd e ss))))))
  (foreach v done
    (command "_.-dimstyle" "_Restore" (car v))
    (command "_.-dimstyle" "_Apply" (cadr v) ""))
  (command "_.-dimstyle" "_Restore" cur)
  ;; --- texts / mtexts / dimension overrides / multileaders
  (foreach e lst
    (if (setq d (entget e))
      (progn
        (setq ty (cdr (assoc 0 d)))
        (cond
          ((member ty '("TEXT" "MTEXT" "DIMENSION"))
           (if (and (setq old (cdr (assoc 1 d))) (/= (setq new (pc:m-text old)) old))
             (progn (entmod (subst (cons 1 new) (assoc 1 d) d)) (entupd e))))
          ((= ty "MULTILEADER")
           (setq obj (vlax-ename->vla-object e) old (vla-get-textstring obj) new (pc:m-text old))
           (if (/= new old) (vla-put-textstring obj new)))))))
  (princ))

(defun pc:autopos ( / ts vlean vplen xc)
  ;; Section is placed automatically: same centre-line (X) as the plan,
  ;; lifted ABOVE the plan so that it can never overlap it.
  (setq ts (pc:n "ts") vlean (pc:n "lean") vplen (pc:n "plen")
        xc (/ (+ (nth 0 *pc:bb*) (nth 2 *pc:bb*)) 2.0))
  (setq *pc:sp*
    (list xc
          (+ (nth 3 *pc:bb*)
             (pc:U (+ vlean vplen 12.0 (* 4.18 ts) 45.0
                      (if (= "1" (pc:s "bmode")) (* 45.0 ts) 0.0))))
          0.0)))

(defun pc:safe (name fn / r)
  ;; one failing stage must not kill the other stages
  (setq r (vl-catch-all-apply fn nil))
  (if (vl-catch-all-error-p r)
    (progn
      (repeat 3 (if (> (getvar "CMDACTIVE") 0) (command)))
      (princ (strcat "\nPCAP: " name " stage problem - " (vl-catch-all-error-message r)))))
  (princ))

(defun pc:draw ( / e0 vT vcb vct vcs vlean vplen)
  (if (<= (pc:n "ts") 0.0) (setq *pc:v* (pc:put "ts" "1" *pc:v*)))
  (setq vT (pc:n "T") vcb (pc:n "cbot") vct (pc:n "ctop") vcs (pc:n "cside")
        vlean (pc:n "lean") vplen (pc:n "plen"))
  (if (< vT 6.0) (progn (setq vT 36.0 *pc:v* (pc:put "T" "36" *pc:v*))
                        (princ "\n[PCAP] Invalid cap thickness, reset to 36 in.")))
  (if (< vlean 0.0) (setq vlean 0.0 *pc:v* (pc:put "lean" "0" *pc:v*)))
  (if (< vplen 6.0) (setq vplen 30.0 *pc:v* (pc:put "plen" "30" *pc:v*)))
  (if (< vcb 0.0) (setq vcb 0.0 *pc:v* (pc:put "cbot" "0" *pc:v*)))
  (if (< vct 0.0) (setq vct 0.0 *pc:v* (pc:put "ctop" "0" *pc:v*)))
  (if (< vcs 0.0) (setq vcs 0.0 *pc:v* (pc:put "cside" "0" *pc:v*)))
  (if (>= (+ vcb vct) (- vT 2.0))
    (progn
      (setq vcb (min 6.0 (* 0.25 vT)) vct (min 3.0 (* 0.15 vT)))
      (setq *pc:v* (pc:put "cbot" (pc:num vcb) *pc:v*)
            *pc:v* (pc:put "ctop" (pc:num vct) *pc:v*))
      (princ "\n[PCAP] Cover exceeded cap thickness; reset to safe defaults.")))
  (setq *pc:k* (nth (atoi (pc:s "unit")) *pc:kf*))
  (setq *pc:yc*
    (if (= "0" (pc:s "cutat"))
      (cadr (car (vl-sort *pc:piles* '(lambda (a b) (> (cadr a) (cadr b))))))
      (cadr (car *pc:cols*))))
  (pc:autopos)
  (setvar "CMDECHO" 0)
  (setvar "OSMODE" 0)
  (setvar "ORTHOMODE" 0)
  (setvar "FILLMODE" 1)
  (command "_.undo" "_Begin")
  (setq *pc:ug* T)
  (pc:dimstyle)
  (setq e0 (entlast))
  (setq *pc:lb* nil)
  (pc:safe "PLAN" 'pc:plan)
  (setq *pc:lb* nil)
  (if (/= "1" (pc:s "bmode")) (pc:safe "SECTION" 'pc:section))
  (if (= "1" (pc:s "notes")) (pc:safe "NOTES" 'pc:notes))
  (if (= "1" (pc:s "bmode")) (pc:safe "BASEMENT" 'pc:bsection))
  (if (pc:metric) (pc:safe "METER" '(lambda () (pc:metric-convert (pc:ents-since e0)))))
  (command "_.undo" "_End")
  (setq *pc:ug* nil)
  (princ (strcat "\nPCAP v19: pile cap " (pc:s "mark") " drawn (plan + " (if (= "1" (pc:s "bmode")) "basement section D-D" "section X-X") " above plan, auto-aligned)."))
  (princ))

(defun c:FCAPS ()
  (setq *pc:olderr* *error* *error* pc:err)
  (pc:sv)
  (pc:init)
  (if (and (pc:select) (pc:dialog))
    (pc:draw))
  (pc:rest)
  (if *pc:olderr* (setq *error* *pc:olderr* *pc:olderr* nil))
  (princ))

(princ "\nPCAP v20 loaded.  Commands: FCAPS (draw pile cap)   FCAPL (layer settings)")
(princ)
