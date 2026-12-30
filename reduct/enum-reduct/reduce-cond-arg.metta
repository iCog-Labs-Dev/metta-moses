;; reduce-cond-arg: boolean-reduce each predicate inside a cond expression.
;;
;; Classic oracle: branch_rules.cc reduce_cond_arg.
;; Rule: apply boolean reduction to each predicate (the even-indexed children
;;   after stripping cond: positions 0, 2, 4, … in the children tuple).
;;   Consequents and the else clause are left untouched.
;;
;; Blocker note: the existing boolean reducer (cleanTree / reduce-to) calls
;;   n-ary-propagate-not, which errors on unknown operators such as numerical
;;   comparisons (> petal_length 2.5). Until contin reduction is implemented
;;   by a teammate, we guard: apply boolean reduction only to predicates that
;;   contain exclusively AND / OR / NOT and leaf atoms. Mixed predicates that
;;   contain other operators (e.g. >) are left unchanged.
;;
;; Note on quote: adjacent-merge produces (quote (OR $p1 $p2)) as data.
;;   isPureBoolTree handles a (quote ...) wrapper by treating it as opaque
;;   (car-atom returns quote, which is not AND/OR/NOT → returns False).
;;   That means a quoted OR predicate is NOT reduced here, which is intentional:
;;   reduce-to on a bare OR returns (AND (OR ...)), changing the structure.
;;   The outer fixed-point loop will re-run const/else after arg, cleaning up.
;;
;; Input:  a flat MeTTa expression (cond p1 l1 p2 l2 ... else).
;; Output: the reduced expression.
;;
;; No !(import! ...) headers: callers import this file.

;; isPureBoolTree: True when the expression has only AND / OR / NOT and leaf atoms.
;; An empty expression () is not a valid predicate: return False.
;; A bare atom (non-Expression) is a safe leaf: return True.
(= (isPureBoolTree $expr)
   (if (== (get-metatype $expr) Expression)
       (if (== $expr ())
           ;; Empty expression is not a valid boolean tree.
           False
           (let $head (car-atom $expr)
             (if (once (is-member $head (quote (AND OR NOT))))
                 ;; Head is a boolean operator: check all children recursively.
                 (foldl-atom (cdr-atom $expr) True $acc $child
                   (and $acc (isPureBoolTree $child)))
                 ;; Head is something else (e.g. >, greaterThan, quote): not pure bool.
                 False)))
       ;; Bare atom (leaf): always safe.
       True))

;; safeBoolReduce: reduce $pred if it is a pure boolean expression.
;; Skip bare atoms (they are already in normal form; reduce-to on a bare atom
;; works, but we avoid an unnecessary call).
;; Skip expressions that are not pure boolean (e.g. contain > or greaterThan).
(= (safeBoolReduce $pred)
   (if (== (get-metatype $pred) Expression)
       (if (isPureBoolTree $pred)
           (reduce-to $pred)
           ;; Mixed predicate: leave unchanged to avoid propagateNot errors.
           $pred)
       ;; Bare atom: return unchanged.
       $pred))

;; Helper: reduce predicates in the children tuple (cond stripped).
;; $isPred alternates True (predicate position) / False (label position).
;; The else clause (last singleton) is at a "predicate" position but is a label;
;; size == 1 catches it before the alternation logic runs.
(= (reduceCondArgCh $children $isPred)
   (let $n (size-atom $children)
     (if (== $n 1)
         ;; Singleton (else clause): return unchanged.
         $children
         ;; At least 2 elements.
         (let* ((($child $rest) (decons-atom $children))
                ($newChild (if $isPred
                               (safeBoolReduce $child)
                               $child)))
           (cons-atom $newChild (reduceCondArgCh $rest (not $isPred)))))))

;; Entry point.
(= (reduceCondArgs $expr)
   (if (isWellFormedCond $expr)
       (let* (($children (cdr-atom $expr))
              ($reduced  (reduceCondArgCh $children True)))
         (cons-atom cond $reduced))
       ;; Not a well-formed cond: pass through unchanged.
       $expr))
