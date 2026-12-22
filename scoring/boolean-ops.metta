;; Native boolean evaluation: the three operator clauses are the SINGLE source
;; of AND/OR/NOT semantics; preOrderExp turns a candidate Tree into the wrapped
;; eval shape that evalSubtree (scoring/fitness) scores columnar-ly,
;; reduce-dispatching the clauses per row. Depends on general-helpers (all/any).
;;
;; Quote rule: these clause names double as data constructors. A bare arity-1
;; (AND ...)/(OR ...) tuple or singleton-argument (NOT (...)) in any module
;; loaded after this one compiles as a CALL -- quote such data sites.

;; One arity-1 clause each = n-ary; NOT takes the same wrapped argument list,
;; so every node is uniformly (Op (children)) and children arrive fully
;; evaluated. Only the wrapped (NOT (x)) fires; flat (NOT A) matches no clause.
(= (AND $args) (all $args))
(= (OR  $args) (any $args))
(= (NOT ($x))  (not $x))

;; Evaluate the Combo vote operators emitted by getAdaBoostTree.
;;
;; Operators and inputs
;; - impulse takes one Boolean child and maps True/False to 1.0/0.0.
;; - times takes two numeric children, usually the member weight and centered impulse.
;; - plus sums its numeric children. The empty list gives a zero vote.
;; - greaterThanZero takes a numeric sum and returns True only for a positive vote.
;; All arguments follow the wrapped child-list shape used by evalSubtree.
(= (greaterThanZero ($value)) (> $value 0))
(= (plus $args) (List.sum $args))
(= (times ($left $right)) (* $left $right))
(= (impulse ($value)) (if $value 1.0 0.0))

;; preOrderExp: Tree -> wrapped shape. Every operator node becomes
;; (Op (children)). Leaves stay label symbols. Nullary AND, OR and plus use
;; (Op ()) to preserve their identity, including the sum for an empty ensemble.
;; Emissions are quote-protected so the clauses cannot fire here.
(= (preOrderExp (mkTree (mkNode $r) ()))
   (if (once (is-member $r (quote (AND OR plus))))
       (quote ($r ()))
       ;; A TRUE/FALSE leaf is not a column label: emit the Bool, which evalSubtree
       ;; short-circuits to a constant column (evalSubtree in scoring/fitness) with no &subtreeCache
       ;; traffic, and which needs no quote guard. One clause, not three: a separate
       ;; (mkNode TRUE) clause would OVERLAP this one and give two solutions per leaf.
       (if (== $r TRUE)
           True
           (if (== $r FALSE)
               False
               $r))))
(= (preOrderExp (mkKnob (mkNullVex $tree) $lsk $i)) ())
(= (preOrderExp (mkKnob (mkTree $node $children) $lsk $i))
   (preOrderExp (mkTree $node $children)))
(= (preOrderExp (mkTree (mkNode $r) (cons $x $xs)))
   (let $childrenExp (childrenExp (cons $x $xs))
        (quote ($r $childrenExp))))

;; childrenExp: preOrderExp over child Trees, dropping empty knob passthroughs.
(= (childrenExp $children)
   (filter-atom (map-atom $children $c (preOrderExp $c)) $x (!= $x ())))
