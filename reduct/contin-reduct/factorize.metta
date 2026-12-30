;; Extract one factor shared by numerators, including ordinary product terms (contin_rules.cc:301–455).
;; $terms -- Addends in traversal order.
;; $labels -- Input labels in classic argument order.
;; Returns: The sum with each original divisor attached to its remaining numerator.
;; Example -- (c_add (c_div x y) (c_div x z)) -> (c_add (c_mul x (c_add (c_div 1 y) (c_div 1 z))))
(= (reduceFactorize $labels $tree)
   (case $tree
     (((mkTree (mkNode c_add) $terms)
       (let $numerators (map-atom $terms $term (let ($num $den) (fractionParts $term) $num))
         (factorizeSum $terms $numerators $labels numerator)))
      ($other $tree))))

;; Extract a shared divisor from a sum (contin_rules.cc:97–274).
;; $terms -- Addends, including any quotients.
;; $labels -- Input labels in classic argument order.
;; Returns: The sum with the selected denominator factored out of matching quotients.
;; Example -- (c_add (c_div x z) (c_div y z)) -> (c_add (c_div (c_add x y) z))
(= (reduceFactorizeFraction $labels $tree)
   (case $tree
     (((mkTree (mkNode c_add) $terms)
       (let $denominators (map-atom $terms $term
                           (case $term (((mkTree (mkNode c_div) ($num $den)) $den) ($other ()))))
         (factorizeSum $terms $denominators $labels denominator)))
      ($other $tree))))

;; Stop at the first standalone one and count each factor once per addend.
;; $terms -- Original addends.
;; $bases -- Numerators or denominators aligned with the addends. An empty entry has no divisor.
;; $labels -- Input labels in classic argument order.
;; $side -- numerator or denominator.
;; Returns: The sum after extracting the first factor with the greatest size saving.
;; Example -- For x/y + x/z, scan (x x) for numerators and (y z) for denominators.
(= (factorizeSum $terms $bases $labels $side)
   (let* (($stop (List.index (map-atom $bases $base (isLeafValue $base 1)) True))
          ($count (if (< $stop 0) (List.length $bases) $stop))
          ($groups (map-atom (List.takeN $count $bases) $base
                     (if (== $base ()) () (arithmeticFactors $base))))
          (($keys $counts $best $saving)
           (foldl-atom $groups (() () () 0) $state $group
             (let* (($eligible (filter-atom $group $factor (not (isLeafValue $factor 1))))
                    ($keyed (map-atom $eligible $factor
                              ((classicTreeOrderKey $factor $labels) (treeNodeCount $factor)))))
               (foldl-atom (unique-atom $keyed) $state $acc $item (countArithmeticFactor $item $acc))))))
     (if (> $saving 0)
         (extractArithmeticFactor $terms $groups $best $labels $side)
         (mkTree (mkNode c_add) $terms))))

;; Record one occurrence and retain the first factor to reach a given saving.
;; $key -- Classic ordering key of the factor.
;; $size -- Number of nodes in the factor.
;; $keys -- Previously seen factor keys.
;; $counts -- Addend counts aligned with $keys.
;; $best -- Factor key with the greatest saving so far.
;; $saving -- Greatest saving so far.
;; Returns: Updated counts, the selected factor key and its saving.
(= (countArithmeticFactor ($key $size) ($keys $counts $best $saving))
   (let $index (List.index $keys $key)
     (if (< $index 0)
         ((cons $key $keys) (cons 1 $counts) $best $saving)
         (let* (($previous (index-atom $counts $index))
                ($nextCounts (List.replaceAt $counts $index (+ $previous 1)))
                ($potential (* $previous $size)))
           (if (> $potential $saving)
               ($keys $nextCounts $key $potential)
               ($keys $nextCounts $best $saving))))))

;; Keep a direct factor in place. Move a nested factor to the end of the sum.
;; $terms -- Original addends, including those after the scan stopped.
;; $groups -- Candidate factors for each scanned addend.
;; $key -- Selected factor key.
;; $labels -- Input labels in classic argument order.
;; $side -- numerator or denominator.
;; Returns: A sum with the common product or quotient inserted at its classic position.
;; Example -- Extracting x from x*y/z + x*w + v puts v before the new product.
(= (extractArithmeticFactor $terms $groups $key $labels $side)
   (let* (($indexed (map-atom (List.zip $terms $groups) ($term $group)
                     ($term $group (List.index (List.mapOverArg classicTreeOrderKey $group $labels) $key))))
          ($matches (filter-atom $indexed ($term $group $index) (>= $index 0)))
          ($otherTerms (List.concat
                        (map-atom (filter-atom $indexed ($term $group $index) (< $index 0))
                                  ($term $group $index) $term)
                        (List.drop (List.length $groups) $terms)))
          (($first $factors $index) (car-atom $matches))
          ($factor (index-atom $factors $index))
          ($sum (mkTree (mkNode c_add) (arithmeticRemainders $matches $side)))
          ($combined (if (== $side numerator) (mkTree (mkNode c_mul) ($factor $sum))
                                              (mkTree (mkNode c_div) ($sum $factor))))
          ($direct (if (== $side numerator) (== $first $factor)
                       (let (mkTree (mkNode c_div) ($num $den)) $first (== $den $factor))))
          ($position (if $direct (List.index $terms $first) (List.length $otherTerms))))
     (mkTree (mkNode c_add)
       (List.concat (List.takeN $position $otherTerms) (cons $combined (List.drop $position $otherTerms))))))

;; Remove one occurrence per term. Only standalone copies contribute to the count of ones.
;; $matches -- Addends paired with their factor lists and selected indices.
;; $side -- numerator or denominator.
;; Returns: Residual addends with standalone ones combined at the first such position.
;; Example -- Taking x from x + x/y + x leaves 2 + 1/y.
(= (arithmeticRemainders $matches $side)
   (let* (($rest (map-atom $matches ($term $factors $index)
                   (let $left (List.removeAtIdx $factors $index)
                     (case $term
                       (((mkTree (mkNode c_div) ($num $den))
                         (if (== $side denominator)
                             (if (== $left ()) $num (mkTree (mkNode c_div) ($num (mkTree (mkNode c_mul) $left))))
                             (mkTree (mkNode c_div) ((remainingProduct $num $left) $den))))
                        ($other (if (== $left ()) () (mkTree (mkNode c_mul) $left))))))))
          ($first (List.index $rest ())))
     (if (< $first 0) $rest
         (let* (($others (filter-atom $rest $term (!= $term ())))
                ($ones (- (List.length $rest) (List.length $others))))
           (List.concat (List.takeN $first $others)
             (cons (continLeafTree (py-call (builtins.float $ones))) (List.drop $first $others)))))))
