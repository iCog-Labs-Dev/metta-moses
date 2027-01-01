;; Order commutative operands for the continuous reducers. Requires contin-helpers.
;; Binary addition is commutative in binary64. Leaf-only ordering cannot change
;; which numerical/domain error is encountered. Symbol labels precede strings
;; when their text is identical. Longer sums retain their evaluation order.
;; Compare labels by text for the evaluation-preserving reducer.
;;   $a: First candidate label leaf.
;;   $b: Second candidate label leaf.
(= (labelBefore $a $b)
   (let* (($x (leafValue $a))
          ($y (leafValue $b))
          ($sx (py-call (builtins.str $x)))
          ($sy (py-call (builtins.str $y))))
     (if (== $sx $sy)
         (and (not (== (get-type $x) String)) (== (get-type $y) String))
         (== (py-call (builtins.int (py-call (operator.lt $sx $sy)))) 1))))

;; Order eligible binary leaf operands.
;;   $op: c_add or c_mul.
;;   $children: Ordered operands.
;; Example -- (c_mul x 3) -> (c_mul 3 x)
(= (orderLeafPair $op $children)
   (case $children
     (
      (($a $b)
            (if (and (isLabelLeaf $a) (isNumericLeaf $b))
                ;; Never move zero before an evaluated label in a product.
                (if (or (== $op c_add) (not (isLeafValue $b 0))) ($b $a) $children)
                (if (and (== $op c_add) (and (isLabelLeaf $a) (isLabelLeaf $b)))
                    (if (labelBefore $b $a) ($b $a) $children) $children)))
      ($other $children))))

;; Sort arithmetic operands by classic's recursive vertex order.
;; References: moses/comboreduct/combo/vertex.h and cogutil tree.h.
;;   $children: Operands to sort.
;;   $labels: Input labels in classic argument index order.
;; Example -- With labels (x y), (c_add y 2 x) -> (c_add 2 x y)
(= (orderOperands $children $labels)
   (if (or (== $children ()) (hasOneAtom $children))
       $children
       (let $keyed (map-atom $children $child ((subtreeOrderKey $child $labels) $child))
         (map-atom (List.sort $keyed lexicographicSubtreeOrder) ($key $child) $child))))

;; Quote the operator order because these symbols are live function heads.
;; Encode a Combo vertex and its children for sorting or equality.
;; For cancellation, byName preserves label identity when there is no column order.
;; Zero marks the end of a child list and sorts before another child.
;;   $value: Numeric constant, supported Combo operator, or feature label.
;;   $children: Child nodes in the current order.
;;   $labels: Input labels in classic argument index order, or byName for equality without a table.
;; Example -- With labels (x y), (c_mul 2 x) -> (3 0 1 2.0 0 8 0 0 0)
(= (subtreeOrderKey (mkTree (mkNode $value) $children) $labels)
   (let* (($operators (quote (c_add c_mul c_div c_exp c_log c_sin)))
          ($operatorIndex (List.index $operators $value))
          ($vertexKey (if (== (get-type $value) Number)
                          (1 (py-call (builtins.float $value)))
                          (if (>= $operatorIndex 0)
                              ((+ 2 $operatorIndex) 0)
                              ((+ 2 (List.length $operators))
                                (if (== $labels byName) $value (List.index $labels $value))))))
          ($childKeys (map-atom $children $child (subtreeOrderKey $child $labels))))
     (List.concat $vertexKey (List.foldr List.concat (0) $childKeys))))

;; Compare two trees by their precomputed keys.
;;   $leftKey: Numeric key for the left subtree.
;;   $rightKey: Numeric key for the right subtree.
;;   $leftTree: Left subtree paired with its key.
;;   $rightTree: Right subtree paired with its key.
(= (lexicographicSubtreeOrder ($leftKey $leftTree) ($rightKey $rightTree))
   (numericListBefore $leftKey $rightKey))

;; Compare numeric sequences lexicographically.
;;   $left: First numeric list.
;;   $right: Second numeric list.
(= (numericListBefore $left $right)
   (case ($left $right)
     (((() ()) False)
      ((() (cons $head $tail)) True)
      (((cons $head $tail) ()) False)
      (((cons $x $xs) (cons $y $ys))
            (if (< $x $y) True (if (> $x $y) False (numericListBefore $xs $ys)))))))

;; Preserve the evaluation order of noncommutative operators.
(= (reorderCommutative $labels (mkTree (mkNode $op) $children))
   (mkTree (mkNode $op)
     (if (List.contains $op (quote (c_add c_mul)))
         ;; Sorting a nonfinite factor before zero changes short-circuit evaluation.
         (if (and (== $op c_mul) (any (List.map isNonFiniteLeaf $children)))
             $children
             (orderOperands $children $labels))
         $children)))
