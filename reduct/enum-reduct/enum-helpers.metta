;; enum-helpers.metta — shared helpers for cond / enum reduction rules.
;;
;; Classic oracle: branch_rules.cc (OpenCog MOSES).
;;
;; No !(import! ...) headers: test files and moses-imports load dependencies.
;; This file contains only pure definitions; it has no side-effects.

;; isCondHead: True when $expr is a non-empty Expression starting with cond.
(= (isCondHead $expr)
   (if (== (get-metatype $expr) Expression)
       (if (== $expr ())
           False
           (== (car-atom $expr) cond))
       False))

;; isWellFormedCond: True when $expr is a cond with an odd number of children.
;; An odd number of children means: at least one (pred, label) pair plus an else.
;; (cond p1 l1 ... pN lN else) has 2N+1 children; 2N+1 is odd.
;; An even count means the else clause is missing (malformed).
(= (isWellFormedCond $expr)
   (if (isCondHead $expr)
       (let $childCount (size-atom (cdr-atom $expr))
         (if (== $childCount 0)
             False
             (== (% $childCount 2) 1)))
       False))

;; isEnumLeaf: True when $expr is an (mkEnum ...) expression.
;; mkEnum wraps a label string; e.g. (mkEnum "setosa").
(= (isEnumLeaf $expr)
   (if (== (get-metatype $expr) Expression)
       (if (== $expr ())
           False
           (== (car-atom $expr) mkEnum))
       False))
