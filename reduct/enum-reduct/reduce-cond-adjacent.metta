;; reduce-cond-adjacent: merge adjacent cond clauses with equal consequents.
;;
;; Classic oracle: branch_rules.cc reduce_cond_adjacent.
;; Rule: for adjacent pairs (p1, l1, p2, l2) where l1 == l2, merge into
;;   ((OR p1 p2), l1). Scan left to right; a merged pair may then be
;;   adjacent to the next pair and trigger another merge (the outer fixed-point
;;   loop in the dispatcher handles this).
;;
;; Note on OR in the merge step:
;;   In this rule file's own test, boolean-ops is not loaded, so (OR $p1 $p2)
;;   stays as data. In the full pipeline (enum-reduction), boolean-ops IS loaded
;;   and OR evaluates immediately; reduce-cond-arg then receives the OR-evaluated
;;   result. For pure-boolean p1/p2, reduce-to returns (AND (OR p1 p2)).
;;   That is the correct canonical form from the boolean oracle.
;;
;; Input:  a flat MeTTa expression (cond p1 l1 p2 l2 ... else).
;; Output: the reduced expression.
;;
;; No !(import! ...) headers: callers import this file.

;; Helper: works on the children tuple (cond already stripped).
;; Returns the reduced children tuple.
;; We use size-atom and decons-atom, not cons patterns, because
;; cdr-atom returns an expression tuple, not a cons list.
(= (reduceCondAdjacentCh $children)
   (let $n (size-atom $children)
     (if (< $n 5)
         ;; Fewer than 5 elements: at most one (pred, label, else) triple.
         ;; Nothing to merge.
         $children
         ;; At least 5 elements: check if we have two adjacent pairs.
         (let* ((($p1 $p1Tail) (decons-atom $children))
                (($l1 $rest1)  (decons-atom $p1Tail)))
           (if (< (size-atom $rest1) 3)
               ;; Only one pair remains after $p1 $l1 (i.e. $rest1 is the else).
               ;; No adjacent pair to compare: return unchanged.
               $children
               ;; Two or more pairs remain: check adjacent consequents.
               (let* ((($p2 $p2Tail) (decons-atom $rest1))
                      (($l2 $rest2)  (decons-atom $p2Tail)))
                 (if (== $l1 $l2)
                     ;; Adjacent consequents match: merge predicates under OR.
                     ;; (OR $p1 $p2) stays as data when boolean-ops is not loaded.
                     ;; When boolean-ops is loaded (full pipeline), it evaluates;
                     ;; reduce-cond-arg will normalize the result via reduce-to.
                     (reduceCondAdjacentCh
                       (cons-atom (OR $p1 $p2) (cons-atom $l1 $rest2)))
                     ;; No match: keep the first pair; recurse on the rest.
                     (let $reducedRest (reduceCondAdjacentCh $rest1)
                       (cons-atom $p1 (cons-atom $l1 $reducedRest))))))))))

;; Entry point.
(= (reduceCondAdjacent $expr)
   (if (isWellFormedCond $expr)
       (let* (($children (cdr-atom $expr))
              ($reduced  (reduceCondAdjacentCh $children)))
         (cons-atom cond $reduced))
       ;; Not a well-formed cond: pass through unchanged.
       $expr))
