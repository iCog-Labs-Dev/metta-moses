;; enum-reduction.metta — dispatcher for cond / enum reduction.
;;
;; Mirrors the structure of action-reduction.metta.
;;
;; Execution order (from contin_reduction.cc oracle):
;;   reduce_cond_const → reduce_cond_else → reduce_cond_adjacent → reduce_cond_arg
;; in an iterative fixed-point loop.
;;
;; Public entry points:
;;   (condReduce $expr)   → reduced flat expression
;;   (cleanCondTree $tree)→ (Tree $a): convert tree → expression → reduce → tree
;;
;; No !(import! ...) headers: test files and moses-imports load all dependencies.

;; applyCondRuleDownwards: apply one reduction rule recursively through the tree.
;; Mirrors applyActionRuleDownwards from action-reduction.metta.
;; $rule is a function name (symbol); we call ($rule $node) at each node.
;; We skip recursing into mkEnum leaves (they have no cond sub-expressions).
;; We also skip bare atoms and empty expressions.
(= (applyCondRuleDownwards $rule $expr)
   (let $node ($rule $expr)
     (if (== (get-metatype $node) Expression)
         (if (== $node ())
             $node
             (if (isEnumLeaf $node)
                 ;; mkEnum leaf: nothing inside to reduce further.
                 $node
                 (let* ((($op $args) (decons-atom $node))
                        ($newArgs    (map-atom $args $a
                                       (applyCondRuleDownwards $rule $a))))
                   (cons-atom $op $newArgs))))
         ;; Bare atom: return as-is.
         $node)))

;; condReducePass: one full pass through all four rules, applied downwards.
(= (condReducePass $expr)
   (let* (($e1 (applyCondRuleDownwards reduceCondConst    $expr))
          ($e2 (applyCondRuleDownwards reduceCondElse     $e1))
          ($e3 (applyCondRuleDownwards reduceCondAdjacent $e2))
          ($e4 (applyCondRuleDownwards reduceCondArgs     $e3)))
     $e4))

;; condFixedPoint: iterate condReducePass until no change (inner loop).
(= (condFixedPoint $expr)
   (let $next (condReducePass $expr)
     (if (== $next $expr)
         $expr
         (condFixedPoint $next))))

;; condReduce: public entry point.
;; Validates that $expr is a cond head. Runs the fixed-point loop.
;; Returns an Error atom for a malformed cond (even-arity children).
;; Passes non-cond expressions through unchanged (they may appear as
;; sub-expressions in a larger tree that contains both cond and other nodes).
(= (condReduce $expr)
   (if (isCondHead $expr)
       (if (isWellFormedCond $expr)
           (condFixedPoint $expr)
           (Error $expr "cond needs predicate/answer pairs plus an else clause"))
       ;; Not a cond node: pass through.
       $expr))

;; cleanCondTree: tree-level entry point (mirrors cleanActionTree).
;; Converts the candidate tree to a flat expression with preOrder,
;; runs condReduce, and rebuilds the tree with buildTree only when reduction succeeds.
(= (cleanCondTree $tree)
   (let* (($expr    (preOrder $tree))
          ($reduced (condReduce $expr)))
     (case $reduced
       (((Error $e $msg) (Error $e $msg))
        ($other (buildTree $other))))))
