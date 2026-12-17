;; reduce-cond-const: constant-predicate folding for cond expressions.
;;
;; Classic oracle: branch_rules.cc reduce_cond_const.
;; Rules (applied left to right across the predicate/label pairs):
;;   1. TRUE  predicate → truncate; return the consequent label.
;;   2. FALSE predicate → remove that (pred, consequent) pair; recurse.
;;   3. Singleton cond → unwrap: (cond v) → v.
;;
;; Input:  a flat MeTTa expression (cond p1 l1 p2 l2 ... else).
;; Output: the reduced expression (may no longer start with cond).
;;
;; No !(import! ...) headers: callers import this file.

;; reduceCondConstCh: works on the children tuple (cond already stripped).
;; Returns the reduced children tuple.
;; Precondition: children has an odd number of elements ≥ 1.
(= (reduceCondConstCh $children)
   (let $n (size-atom $children)
     (if (== $n 1)
         ;; Singleton else clause: nothing to fold.
         $children
         ;; Decons the first (pred, label) pair.
         (let* ((($pred $afterPred) (decons-atom $children))
                (($label $rest)    (decons-atom $afterPred)))
           (if (== $pred TRUE)
               ;; TRUE pred → truncate; return just the label as a singleton.
               ;; Use cons-atom instead of ($label) to avoid calling $label
               ;; as a function when $label is a live head (e.g. OR).
               (cons-atom $label ())
               (if (== $pred FALSE)
                   ;; FALSE pred → drop pair; recurse on rest.
                   (reduceCondConstCh $rest)
                   ;; Normal pred → keep pair; recurse on rest.
                   (let $reducedRest (reduceCondConstCh $rest)
                     (cons-atom $pred (cons-atom $label $reducedRest)))))))))

;; Entry point.
(= (reduceCondConst $expr)
   (if (isWellFormedCond $expr)
       (let* (($children (cdr-atom $expr))
              ($reduced  (reduceCondConstCh $children)))
         (if (== (size-atom $reduced) 1)
             ;; Singleton result → unwrap bare label.
             (car-atom $reduced)
             ;; Multi-child → rebuild as (cond ...).
             (cons-atom cond $reduced)))
       ;; Not a well-formed cond: pass through unchanged.
       $expr))
