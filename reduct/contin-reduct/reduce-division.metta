;; Invert constant divisors with the MeTTa zero-divisor policy.
;; $tree -- Subtree to check for a quotient with a constant divisor.
;; Returns: The rewritten quotient, infinity for a zero divisor, or the original division.
;; Example -- (c_div x 4) -> (c_mul x 0.25)
(= (reduceInvertConstant $tree)
   (case $tree
     (((mkTree (mkNode c_div) $children)
       (case $children
         ((($num $den)
           (if (isLeafValue $num 0) (continLeafTree 0.0) (invertDenominator $num $den)))
          ($bad (mkTree (mkNode c_div) $children)))))
      ($other $tree))))

;; Keep a symbolic dividend over zero so the evaluator can test the dividend first.
;; $tree -- Subtree to check for a quotient after constant folding.
;; Returns: The original division for a zero divisor, otherwise the classic rewrite.
;; Example -- (c_div x 0) stays intact. At x = 0 the evaluator returns 0.0.
(= (reduceScoringDivision $tree)
   (case $tree
     (((mkTree (mkNode c_div) $children)
       (case $children
         ((($num $den)
           (if (isLeafValue $den 0) (mkTree (mkNode c_div) $children)
               (reduceInvertConstant $tree)))
          ($bad (mkTree (mkNode c_div) $children)))))
      ($other $tree))))

;; Remove numeric factors in order, even when they cancel (contin_rules.cc:531–563).
;; $numerator -- Dividend subtree.
;; $denominator -- Divisor subtree.
;; Returns: The classic quotient or reciprocal product.
;; Example -- (c_div x (c_mul z 2 y 0.5)) -> (c_div x (c_mul z y))
(= (invertDenominator $numerator $denominator)
   (case $denominator
     (((mkTree (mkNode c_mul) $factors)
       (let* ((($divisor $reversed)
               (foldl-atom $factors (1.0 ()) $state $factor
                 (let ($product $others) $state
                   (if (isContinConstant $factor)
                       ((py-call (operator.mul $product (leafValue $factor))) $others)
                       ($product (cons $factor $others))))))
              ($remaining (reverse $reversed)))
         (if (== $divisor 1.0)
             (let $den (if (== $remaining ()) (continLeafTree 1.0) (mkTree (mkNode c_mul) $remaining))
               (mkTree (mkNode c_div) ($numerator $den)))
             (invertDivisor $numerator $divisor $remaining))))
      ($other
       (if (isContinConstant $denominator)
           (invertDivisor $numerator (leafValue $denominator) ())
           (mkTree (mkNode c_div) ($numerator $denominator)))))))

;; Preserve MeTTa infinity for a zero divisor. Classic f88ccd327 assigns the numeric classification code 1.
;; $numerator -- Dividend subtree.
;; $divisor -- Product of numeric factors.
;; $remaining -- Symbolic factors in their original order.
;; Returns: The replacement vertex or a product with the reciprocal last.
;; Example -- (c_div x (c_mul 2 y)) -> (c_mul (c_div x y) 0.5)
(= (invertDivisor $numerator $divisor $remaining)
   (if (if (isFiniteNumber $divisor) (isNumericZero $divisor) False)
       (continLeafTree (py-call (float inf)))
       (let $quotient (if (== $remaining ()) $numerator
                          (mkTree (mkNode c_div) ($numerator (groupOperands c_mul $remaining))))
         (mkTree (mkNode c_mul) ($quotient (continLeafTree (py-call (operator.truediv 1.0 $divisor))))))))

;; Split a fraction or treat an ordinary factor as a numerator.
;; $factor -- Product operand.
;; Returns: The numerator and a list containing the optional denominator.
;; Example -- (c_div x y) -> (x (y))
(= (fractionParts $factor)
   (case $factor
     (((mkTree (mkNode c_div) ($num $den)) ($num ($den)))
      ($other ($factor ())))))

;; Flatten nested quotients and combine products of fractions (contin_rules.cc:640).
;; $tree -- Current subtree.
;; Returns: A single fraction or the unchanged subtree.
;; Example -- (c_mul x (c_div y z)) -> (c_div (c_mul x y) z)
(= (reduceTimesDiv $tree)
   (case $tree
     (((mkTree (mkNode c_div) ((mkTree (mkNode c_div) ($x $y)) $z))
            (mkTree (mkNode c_div) ($x (mkTree (mkNode c_mul) ($z $y)))))
      ((mkTree (mkNode c_div) ($x (mkTree (mkNode c_div) ($y $z))))
            (mkTree (mkNode c_div) ((mkTree (mkNode c_mul) ($x $z)) $y)))
      ((mkTree (mkNode c_mul) $terms)
       (let* (($parts (List.map fractionParts $terms))
              ($dens (List.foldr List.concat () (map-atom $parts ($n $d) $d))))
         (if (== $dens ()) $tree
             (let $num (mkTree (mkNode c_mul) (map-atom $parts ($n $d) $n))
               (mkTree (mkNode c_div) ($num (groupOperands c_mul (moveAfterFirst $dens))))))))
      ($other $tree))))

;; Keep a product node until the one-child pass. An empty product becomes one.
;; $original -- Numerator or denominator before removing factors.
;; $left -- Remaining factors in their original order.
;; Returns: The residual operand with its original product structure.
;; Example -- Removing x from (c_mul x y) leaves (c_mul y).
(= (remainingProduct $original $left)
   (if (== $left ()) (continLeafTree 1.0)
       (case $original
         (((mkTree (mkNode c_mul) $factors) (mkTree (mkNode c_mul) $left))
          ($other $original)))))

;; Cancel one copy of each distinct common factor per pass (contin_rules.cc:570–634).
;; $tree -- Subtree to check for a quotient with common factors.
;; Returns: The quotient with unit operands and one-child products left for the next pass.
;; Example -- (c_div (c_mul x x y) (c_mul x x z)) -> (c_div (c_mul x y) (c_mul x z))
(= (reduceFraction $tree)
   (case $tree
     (((mkTree (mkNode c_div) $args)
       (case $args
         ((($num $den)
           (let* (($top (arithmeticFactors $num))
                  ($bottom (arithmeticFactors $den))
                  ($topKeys (List.mapOverArg subtreeOrderKey $top byName))
                  ($bottomKeys (List.mapOverArg subtreeOrderKey $bottom byName))
                  ($common (filter-atom (unique-atom $bottomKeys) $key (List.contains $key $topKeys)))
                  ($numerator (cancelFactors $num $top $topKeys $common))
                  ($denominator (cancelFactors $den $bottom $bottomKeys $common)))
             (mkTree (mkNode c_div) ($numerator $denominator))))
          ($bad (mkTree (mkNode c_div) $args)))))
      ($other $tree))))

;; Remove only the first matching occurrence of each key on one side of a quotient.
;; $original -- Operand before cancellation.
;; $factors -- Factors of the operand.
;; $keys -- Classic keys aligned with the factors.
;; $common -- Distinct keys shared by the numerator and denominator.
;; Returns: The operand after this cancellation pass.
;; Example -- Cancelling x and y from (c_mul x y x) leaves (c_mul x).
(= (cancelFactors $original $factors $keys $common)
   ;; Remove higher positions first so the remaining indices stay valid.
   (let $indices (map-atom $common $key (List.index $keys $key))
     (remainingProduct $original
       (foldl-atom (List.sort $indices >) $factors $left $index (List.removeAtIdx $left $index)))))
