;; Construct a product or sum after removing or grouping operands.
;; $op -- Associative operator.
;; $terms -- Remaining operands.
;; Returns: The identity, the only operand or an n-ary node.
;; Example -- With c_mul, (x) -> x and () -> 1.0.
(= (groupOperands $op $terms)
   (case $terms
     ((() (continLeafTree (arithmeticIdentity $op)))
      (($only) $only)
      ($many (mkTree (mkNode $op) $many)))))

;; Separate unary calls from the other operands without changing their order.
;; $op -- Unary operator to extract.
;; $terms -- Direct operands of a sum or product.
;; Returns: The extracted arguments and untouched operands.
;; Example -- With c_exp, ((c_exp x) y (c_exp z)) -> ((x z) (y)).
(= (splitUnary $op $terms)
   (foldl-atom (reverse $terms) (() ()) ($args $others) $term
     (case $term
       (((mkTree (mkNode $head) ($arg))
         (if (== $head $op) ((cons $arg $args) $others) ($args (cons $term $others))))
        ($other ($args (cons $term $others)))))))

;; Classic repeatedly inserts each new operand after the same first child.
;; $terms -- Operands in encounter order.
;; Returns: The first operand followed by the remaining operands in reverse order.
;; Example -- (x y z w) -> (x w z y)
(= (moveAfterFirst $terms)
   (case $terms
     ((() ())
      ((cons $first $rest) (cons $first (reverse $rest))))))

;; Replace a group of operands at the position of its first member.
;; $terms -- Original operands.
;; $first -- First operand in the group.
;; $others -- Operands outside the group, in order.
;; $combined -- Replacement subtree.
;; Returns: The operands with the replacement in its original position.
;; Example -- Combining 2 and 3 in (x 2 y 3) gives (x 5 y).
(= (replaceOperandGroup $terms $first $others $combined)
   (let ($before $after) (List.splitAt (List.index $terms $first) $others)
     (List.concat $before (cons $combined $after))))

;; Apply the signed remainder from reduce_sin (contin_rules.cc:1003).
;; $phase -- Finite sum of the constant terms.
;; Returns: The phase after the classic range check.
;; Example -- 6.283185307179586 -> 0.0
(= (normalizeSinPhase $phase)
   (let $pi (py-call (math.acos -1.0))
     (if (or (<= $phase (- 0 $pi)) (> $phase $pi))
         (- (py-call (math.fmod (+ $phase $pi) (* 2.0 $pi))) $pi)
         $phase)))

;; Normalize the phase and implement the odd-symmetry TODO in classic f88ccd327, contin_rules.cc:963-1006.
;; $tree -- Sine subtree to check for a constant phase or an explicit -1 factor.
;; Returns: The reduced sine, its negation or NaN for a nonfinite phase.
;; Example -- (c_sin (c_mul -1 x)) -> (c_mul -1.0 (c_sin x))
;; Example -- (c_sin (c_add 3 x -3)) -> (c_sin (c_add 0.0 x))
(= (reduceSin $tree)
   (case $tree
     (((mkTree (mkNode c_sin) $args)
       (case $args
         ((((mkTree (mkNode c_mul) $factors))
           (let $index (List.index (map-atom $factors $factor (isLeafValue $factor -1)) True)
             (if (< $index 0) $tree
                 (let $inner (groupOperands c_mul (List.removeAtIdx $factors $index))
                   (mkTree (mkNode c_mul) ((continLeafTree -1.0) (mkTree (mkNode c_sin) ($inner))))))))
          (($arg)
           (let* ((($terms $isSum) (case $arg (((mkTree (mkNode c_add) $xs) ($xs True)) ($other ($args False)))))
                  ($constants (filter-atom $terms $term (isContinConstant $term))))
             (if (== $constants ()) (mkTree (mkNode c_sin) $args)
                 (let $phase (foldl-atom $constants 0.0 $acc $term (py-call (operator.add $acc (leafValue $term))))
                   (if (isFiniteNumber $phase)
                       (let $leaf (continLeafTree (normalizeSinPhase $phase))
                         (if $isSum
                             (let* (($others (filter-atom $terms $term (not (isContinConstant $term))))
                                    ($sum (replaceOperandGroup $terms (car-atom $constants) $others $leaf)))
                               (mkTree (mkNode c_sin) ((mkTree (mkNode c_add) $sum))))
                             (mkTree (mkNode c_sin) ($leaf))))
                       (continLeafTree (c_sin ($phase))))))))
          ($other (mkTree (mkNode c_sin) $args)))))
      ($other $tree))))

;; Extract exponentials from a logarithm or invert a constant numerator (contin_rules.cc:793-857).
;; Classic accepts nonfinite constants here. The reciprocal of positive infinity is zero.
;; $tree -- Subtree to check for a logarithm of a quotient or product.
;; Returns: The classic sum, negative logarithm or negative infinity for log(0/x).
;; Example -- (c_log (c_mul (c_exp x) y)) -> (c_add (c_log (c_mul y)) x)
(= (reduceLogDivTimes $tree)
   (case $tree
     (((mkTree (mkNode c_log) $args)
       (case $args
         ((((mkTree (mkNode c_exp) ($x))) $x)
          (((mkTree (mkNode c_mul) $terms))
           (let ($xs $rest) (splitUnary c_exp $terms)
             (if (== $xs ()) (mkTree (mkNode c_log) $args)
                 (mkTree (mkNode c_add)
                   (if (== $rest ()) $xs
                       (cons (mkTree (mkNode c_log) ((mkTree (mkNode c_mul) $rest))) $xs))))))
          (((mkTree (mkNode c_div) ($num $den)))
           (if (isLeafValue $num 0) (continLeafTree (py-call (float -inf)))
               (if (isContinConstant $num)
                   (let $scale (continLeafTree (py-call (operator.truediv 1.0 (leafValue $num))))
                     (mkTree (mkNode c_mul)
                       ((mkTree (mkNode c_log) ((mkTree (mkNode c_mul) ($scale $den)))) (continLeafTree -1.0))))
                   (mkTree (mkNode c_log) $args))))
          ($other (mkTree (mkNode c_log) $args)))))
      ($other $tree))))

;; Merge exponentials at the first exponential factor (contin_rules.cc:861–884).
;; $tree -- Subtree to check for a product of exponentials.
;; Returns: The product with the combined exponential in place.
;; Example -- (c_mul (c_exp x) (c_exp y)) -> (c_mul (c_exp (c_add x y)))
(= (reduceExpTimes $tree)
   (case $tree
     (((mkTree (mkNode c_mul) $terms)
       (let ($xs $rest) (splitUnary c_exp $terms)
         (if (> (List.length $xs) 1)
             (let* (($first (mkTree (mkNode c_exp) ((car-atom $xs))))
                    ($combined (mkTree (mkNode c_exp) ((mkTree (mkNode c_add) (moveAfterFirst $xs))))))
               (mkTree (mkNode c_mul) (replaceOperandGroup $terms $first $rest $combined)))
             (mkTree (mkNode c_mul) $terms))))
      ($other $tree))))

;; Insert -1 after the first factor of the exponent (contin_rules.cc:888–915).
;; $tree -- Subtree to check for a quotient with an exponential divisor.
;; Returns: A product with the negated exponent or the unchanged division.
;; Example -- (c_div x (c_exp (c_mul y z))) -> (c_mul x (c_exp (c_mul y -1.0 z)))
(= (reduceExpDiv $tree)
   (case $tree
     (((mkTree (mkNode c_div) $args)
       (case $args
         ((($num (mkTree (mkNode c_exp) ($x)))
           (case (arithmeticFactors $x)
             (((cons $first $rest)
               (let $negated (mkTree (mkNode c_mul) (cons $first (cons (continLeafTree -1.0) $rest)))
                 (mkTree (mkNode c_mul) ($num (mkTree (mkNode c_exp) ($negated))))))
              (() (mkTree (mkNode c_div) $args)))))
          ($other (mkTree (mkNode c_div) $args)))))
      ($other $tree))))

;; Extract logarithms from an exponent when ABS_LOG is disabled (contin_rules.cc:919).
;; $tree -- Subtree to check for an exponential with logarithmic terms.
;; Returns: The product of the log arguments and any remaining exponential.
;; Example -- (c_exp (c_add (c_log x) y)) -> (c_mul (c_exp (c_add y)) x)
(= (reduceExpLog $tree)
   (case $tree
     (((mkTree (mkNode c_exp) $args)
       (case $args
         ((((mkTree (mkNode c_log) ($x))) $x)
          (((mkTree (mkNode c_add) $terms))
           (let ($xs $rest) (splitUnary c_log $terms)
             (if (== $xs ()) (mkTree (mkNode c_exp) $args)
                 (let $factors (moveAfterFirst $xs)
                   (mkTree (mkNode c_mul)
                     (if (== $rest ()) $factors
                         (cons (mkTree (mkNode c_exp) ((mkTree (mkNode c_add) $rest))) $factors)))))))
          ($other (mkTree (mkNode c_exp) $args)))))
      ($other $tree))))

;; Separate negative logarithms while keeping all other terms in their original order.
;; $terms -- Addends before the logarithm rule.
;; Returns: The arguments of negative logs and the remaining addends.
;; Example -- (x (c_mul -1 (c_log y)) z) -> ((y) (x z))
(= (splitNegativeLogs $terms)
   (foldl-atom (reverse $terms) (() ()) ($negative $rest) $term
     (let $keep ($negative (cons $term $rest))
       (case $term
         (((mkTree (mkNode c_mul) ($a $b))
           (case (splitUnary c_log ($a $b))
             (((($arg) ($scale)) (if (isLeafValue $scale -1) ((cons $arg $negative) $rest) $keep))
              ($other $keep))))
          ($other $keep))))))

;; Combine logs at the first positive logarithm (contin_rules.cc:718–786).
;; $tree -- Subtree to check for a sum of logarithms.
;; Returns: The sum with the combined log, or the original sum if no positive log exists.
;; Example -- (c_add (c_log x) (c_mul -1 (c_log y))) -> (c_add (c_log (c_div x y)))
(= (reduceSumLog $tree)
   (case $tree
     (((mkTree (mkNode c_add) $terms)
       (let* ((($negative $remaining) (splitNegativeLogs $terms))
              (($positive $other) (splitUnary c_log $remaining)))
         (if (== $positive ()) (mkTree (mkNode c_add) $terms)
             (let* (($first (mkTree (mkNode c_log) ((car-atom $positive))))
                    ($num (groupOperands c_mul (moveAfterFirst $positive)))
                    ($arg (if (== $negative ()) $num
                              (mkTree (mkNode c_div) ($num (groupOperands c_mul (moveAfterFirst $negative))))))
                    ($combined (mkTree (mkNode c_log) ($arg))))
               (mkTree (mkNode c_add) (replaceOperandGroup $remaining $first $other $combined))))))
      ($other $tree))))
