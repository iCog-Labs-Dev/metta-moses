;; Remove additive and multiplicative identities from numeric tree operands.
;; Reference: classic contin_rules.cc, reduce_plus_zero and reduce_times_one_zero.

;; Return the identity value for the operator.
;;   $op: c_add or c_mul.
;; Example -- c_add -> 0.0 and c_mul -> 1.0.
(= (arithmeticIdentity $op) (if (== $op c_add) 0.0 1.0))

;; Return the operands other than the identity leaves.
;;   $op: c_add or c_mul.
;;   $children: Ordered list of operands.
;; Example -- With c_mul, (1 x 1 y) -> (x y).
(= (removeIdentities $op $children)
   (let $identity (arithmeticIdentity $op)
     (filter-atom $children $child (not (isLeafValue $child $identity)))))

;; Collapse a unary sum or product (contin_rules.cc:703).
;; $tree -- Subtree to check for a sum or product with one operand.
;; Returns: The only child or the unchanged node.
;; Example -- (c_mul x) -> x
(= (reducePlusTimesOneChild $tree)
   (case $tree
     (((mkTree (mkNode $operator) $children)
       (if (List.contains $operator (quote (c_add c_mul)))
        (case $children ((($child) $child) ($other $tree)))
        $tree))
      ($other $tree))))

;; Classic f88ccd327 assigns FP_NAN and FP_INFINITE as numbers here.
;; Propagate the arithmetic values instead. Opposite infinities sum to NaN.
;; $tree -- Candidate sum. Remove zeros and return zero for an empty sum.
(= (reducePlusZero $tree)
   (case $tree
     (((mkTree (mkNode c_add) $children)
       (let* (($kept (removeIdentities c_add $children))
              ($nonfinite (filter-atom $kept $term (isNonFiniteLeaf $term))))
         (if (== $kept ()) (continLeafTree 0.0)
             (if (== $nonfinite ()) (mkTree (mkNode c_add) $kept)
                 (continLeafTree (foldl-atom $nonfinite 0.0 $sum $term
                                   (py-call (operator.add $sum (leafValue $term)))))))))
      ($other $tree))))

;; A leading zero skips later errors. Keep infinite products in operand order
;; because an earlier input can be zero and the remaining signs can vary.
;; $tree -- Candidate product. Remove units and return one for an empty product.
(= (reduceTimesOneZero $tree)
   (case $tree
     (((mkTree (mkNode c_mul) $children)
       (let* (($kept (removeIdentities c_mul $children))
              ($product (mkTree (mkNode c_mul) $kept))
              ($stop (foldl-atom $kept () $result $factor
                       (if (!= $result ()) $result
                           (if (isNonFiniteLeaf $factor)
                               (if (isnan-math (leafValue $factor)) $factor $product)
                               (if (isLeafValue $factor 0) (continLeafTree 0.0) ()))))))
         (if (!= $stop ()) $stop
             (if (== $kept ()) (continLeafTree 1.0) $product))))
      ($other $tree))))

;; Splice the children of each matching associative node at its current position.
;;   $operator: Associative operator to level.
;;   $children: Operands to inspect.
;; Example -- (c_add x (c_add y z)) -> (c_add x y z)
(= (levelChildren $operator $children)
   (List.foldr List.concat () (map-atom $children $child
     (case $child
       (((mkTree (mkNode $childOp) $grandchildren)
         (if (== $operator $childOp)
             (levelChildren $operator $grandchildren)
             ($child))))))))

;; Only sums and products are associative.
(= (level (mkTree (mkNode $op) $children))
   (mkTree (mkNode $op)
     (if (List.contains $op (quote (c_add c_mul)))
         (levelChildren $op $children)
         $children)))
