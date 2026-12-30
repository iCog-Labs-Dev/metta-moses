;; Simplify only the left prefix so later factors cannot hide an earlier error.
;; Each recursive step removes a leftmost operator or folds two leading constants.
;; $op -- c_add or c_mul.
;; $children -- Operands in evaluation order.
;; Returns: A leaf, a single subtree or an ordered sum or product.
;; Example -- (c_add 2 3 x) -> (c_add 5.0 x)
(= (reduceOrderedNary $op $children)
   (let $terms (removeIdentities $op $children)
     (case $terms
       ((() (continLeafTree (arithmeticIdentity $op)))
        (($only) $only)
        ((cons $first (cons $second $tail))
         (let (mkTree (mkNode $head) $inner) $first
           (if (and (== $op c_mul) (isLeafValue $first 0))
               (continLeafTree 0.0)
               (if (and (== $head $op) (!= $inner ()))
                   (reduceOrderedNary $op (List.concat $inner (cons $second $tail)))
                   (if (and (isNumericLeaf $first) (isNumericLeaf $second))
                       (case (continEval (mkTree (mkNode $op) ($first $second)) ())
                         (((mkCEvalError $reason) (mkTree (mkNode $op) $terms))
                          ($value (reduceOrderedNary $op (cons (continLeafTree $value) $tail)))))
                       (mkTree (mkNode $op) (orderLeafPair $op $terms)))))))))))
