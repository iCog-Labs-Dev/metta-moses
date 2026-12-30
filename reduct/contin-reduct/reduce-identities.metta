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

;; Remove additive zeros. Classic assigns FP_NAN as numeric 0 (contin_rules.cc:37–60).
;; $tree -- Subtree to check for a sum with zero or nonfinite addends.
;; Returns: Zero for a nonfinite addend or empty sum, otherwise the remaining sum.
;; Example -- (c_add x 0 y) -> (c_add x y)
(= (reducePlusZero $tree)
   (case $tree
     (((mkTree (mkNode c_add) $children)
       (let $kept (removeIdentities c_add $children)
         (if (or (== $kept ()) (!= (filter-atom $kept $term (isNonFiniteLeaf $term)) ()))
             (continLeafTree 0.0)
             (mkTree (mkNode c_add) $kept))))
      ($other $tree))))

;; Stop at the first zero or nonfinite factor (contin_rules.cc:64–89).
;; $tree -- Subtree to check for a product with zero, unit or nonfinite factors.
;; Returns: The classic replacement leaf, the identity or the remaining product.
;; Example -- (c_mul x 1 0 y) -> 0.0
(= (reduceTimesOneZero $tree)
   (case $tree
     (((mkTree (mkNode c_mul) $children)
       (let* (($kept (removeIdentities c_mul $children))
              ($stop (foldl-atom $kept () $result $factor
                       (if (!= $result ()) $result
                           (if (isNonFiniteLeaf $factor) (continLeafTree 1.0)
                               (if (isLeafValue $factor 0) (continLeafTree 0.0) ()))))))
         (if (!= $stop ()) $stop
             (if (== $kept ()) (continLeafTree 1.0) (mkTree (mkNode c_mul) $kept)))))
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
