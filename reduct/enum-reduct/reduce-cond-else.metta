;; reduce-cond-else: redundant-last-clause folding for cond expressions.
;;
;; Classic oracle: branch_rules.cc reduce_cond_else.
;; Rule: if the last predicate's consequent equals the else clause, drop that
;;   (pred, consequent) pair. Repeat until stable or only one child remains.
;;   Special case: (cond v) → v.
;;
;; Input:  a flat MeTTa expression (cond p1 l1 p2 l2 ... else).
;; Output: the reduced expression.
;;
;; No !(import! ...) headers: callers import this file.

;; reduceCondElseCh: works on the children tuple (cond stripped).
;; Returns the reduced children tuple.
;; Precondition: children has an odd number of elements ≥ 1.
(= (reduceCondElseCh $children)
   (let $n (size-atom $children)
     (if (== $n 1)
         ;; Singleton else clause: nothing to drop.
         $children
         ;; At least 3 elements.
         (let* ((($pred $afterPred) (decons-atom $children))
                (($label $rest)    (decons-atom $afterPred)))
           (if (== (% (size-atom $rest) 2) 0)
               ;; Malformed (even arity after removing pred+label): return as-is.
               $children
               (if (== (size-atom $rest) 1)
                   ;; This is the last (pred, label, else) triple.
                   ;; $rest is a singleton containing the else value.
                   (let $else (car-atom $rest)
                     (if (== $label $else)
                         ;; Last label matches else → drop this pair; return just else.
                         ;; Use cons-atom $else () instead of ($else) to avoid calling
                         ;; $else as a function when it is a live head symbol.
                         (cons-atom $else ())
                         ;; No match → keep as-is; rebuild with cons-atom.
                         (cons-atom $pred (cons-atom $label (cons-atom $else ())))))
                   ;; More pairs remain: keep this pair; recurse on rest.
                   (let $reducedRest (reduceCondElseCh $rest)
                     (cons-atom $pred (cons-atom $label $reducedRest)))))))))

;; Entry point.
(= (reduceCondElse $expr)
   (if (isWellFormedCond $expr)
       (let* (($children (cdr-atom $expr))
              ($reduced  (reduceCondElseCh $children)))
         (if (== (size-atom $reduced) 1)
             ;; (cond v) → v
             (car-atom $reduced)
             (let $newExpr (cons-atom cond $reduced)
               ;; Recurse if a pair was dropped (the outer fixed-point loop also
               ;; catches this, but an extra pass handles chained redundancies).
               (if (== $newExpr $expr)
                   $expr
                   (reduceCondElse $newExpr)))))
       ;; Not a well-formed cond: pass through unchanged.
       $expr))
