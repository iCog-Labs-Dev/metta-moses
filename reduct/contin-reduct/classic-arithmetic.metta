;; Apply the classic rules for the six arithmetic operators registered in scoring/contin-ops.
;; Supply labels in input-column order to match classic's positional argument order.
;; Reference: opencog/moses f88ccd327, contin_reduction.cc and general_rules.cc.
;; Keep overflow vertices during classic reduction (general_rules.cc:93–98).

;; Apply classic algebraic rewrites, including cancellation. Use finalizeContinCandidate for scoring.
;; $tree -- Materialized numeric tree with declared feature labels.
;; $labels -- Feature labels in classic argument order.
;; Returns: The reduced tree or a validation error.
;; Example -- With labels (x y), (c_add y 0 x) -> (c_add x y)
(= (continReduce $tree $labels)
   (continReduce $tree $labels reduceInvertConstant))

;; Validate the tree and its inputs before applying the same schedule in every pass.
;; $tree -- Decoded arithmetic tree.
;; $labels -- Feature labels in table order, excluding the target.
;; $division -- Inversion rule for standalone reduction or candidate scoring.
;; Returns: The reduced tree or a validation error.
;; Example -- With reduceScoringDivision, (c_div x 2) -> (c_mul 0.5 x).
(= (continReduce $tree $labels $division)
   (if (isContinTreeWellFormed $tree)
       (if (if (areContinLabelsValid $labels ()) (hasDeclaredInputs $tree $labels) False)
           (continReduction $tree (continReductionRules $labels $division (param ignoreOps)))
           (mkCEvalError "InvalidClassicContinLabels"))
       (mkCEvalError "InvalidMaterializedTree")))

;; Select the numeric passes once per tree. Keep the order from contin_reduction.cc:74–117.
;; $labels -- Feature labels in table order.
;; $division -- Inversion rule for standalone reduction or scoring.
;; $ignored -- Operators excluded by ignoreOps.
;; Returns: Feature labels, enabled numeric passes and the flag for fraction rules.
;; Example -- Ignoring c_div preserves (c_div x 2) while (c_div 6 2) still folds to 3.0.
(= (continReductionRules $labels $division $ignored)
   (let* (($sin (operatorAllowed c_sin $ignored))
          ($div (operatorAllowed c_div $ignored))
          ($log (operatorAllowed c_log $ignored))
          ($exp (operatorAllowed c_exp $ignored))
          ($expDiv (and $exp $div))
          ;; Classic checks sin and log for reduce_exp_log (contin_reduction.cc:87–91).
          ($expLog (and $sin $log))
          ($schedule (quote ((reduceSin $sin) ($division $div) (reduceLogDivTimes $log)
                             (reduceExpTimes $exp) (reduceExpDiv $expDiv) (reduceExpLog $expLog)
                             (reduceTimesDiv $div) (reduceSumLog $log))))
          ($enabled (filter-atom $schedule ($rule $allowed) $allowed))
          ($passes (map-atom $enabled ($rule $allowed) $rule)))
     ($labels $passes $div)))

;; Validate leaves before assigning positional keys. Missing names would share index -1.
;; $value -- Operator, constant or feature name.
;; $children -- Direct subtrees.
;; $labels -- Declared inputs in argument order.
;; Returns: True when every symbolic leaf has an argument index or names an operator.
(= (hasDeclaredInputs (mkTree (mkNode $value) $children) $labels)
   (if (== $children ())
       (or (== (get-type $value) Number) (or (isContinOperator $value) (List.contains $value $labels)))
       (if (isContinOperator $value)
           (foldl-atom $children True $ok $child (if $ok (hasDeclaredInputs $child $labels) False))
           False)))

;; Repeat the classic arithmetic schedule with size-limited factoring and distribution.
;; Reference: classic contin_reduction.cc and meta_rules.cc, ignore_size_increase.
;; $tree -- Tree before this reduction round.
;; $rules -- Feature labels, enabled numeric passes and the flag for fraction rules.
;; Returns: The reduced tree after the rules reach a fixed point.
;; Example -- (c_add (c_mul x y) (c_mul x z)) -> (c_mul (c_add y z) x)
(= (continReduction $tree $rules)
   (let* (($basic (classicArithmeticPasses $tree $rules))
          ($factored (factorClassicArithmetic $basic $rules))
          ($kept (if (< (treeNodeCount $factored) (treeNodeCount $basic)) $factored $basic))
          ($distributed (rewriteArithmeticDown $kept (quote (reduceDistribute $rules))))
          ($refactored (factorClassicArithmetic $distributed $rules))
          ($result (if (< (treeNodeCount $refactored) (treeNodeCount $kept)) $refactored $kept)))
     (if (== $tree $result) $result (continReduction $result $rules))))

;; Apply the classic downward factoring pass, then one basic pass sequence.
;; $tree -- Current arithmetic tree.
;; $labels -- Feature labels in table order.
;; $passes -- Enabled numeric rules in classic order.
;; $div -- Whether division rewrites are enabled.
;; Returns: The tree after factoring and one basic pass.
;; Example -- (c_add (c_div x z) (c_div y z)) -> (c_div (c_add x y) z)
(= (factorClassicArithmetic $tree ($labels $passes $div))
   (let* (($factored (rewriteArithmeticDown $tree (quote (reduceFactorize $labels))))
          ($result (if $div (rewriteArithmeticDown $factored (quote (reduceFactorizeFraction $labels))) $factored)))
     (classicArithmeticPasses $result ($labels $passes $div))))

;; Repeat the basic pass sequence until the tree is stable.
;; Reference: classic contin_reduction.cc, iter_without_factorize_distribute.
;; $tree -- Tree before the next reduction round.
;; $rules -- Feature labels, enabled numeric passes and the flag for fraction rules.
;; Returns: The stable tree after the basic passes.
;; Example -- (c_mul 0.5 2 y) -> y
(= (repeatClassicArithmetic $tree $rules)
   (let $ordered (classicArithmeticPasses $tree $rules)
     (if (== $tree $ordered) $ordered (repeatClassicArithmetic $ordered $rules))))

;; Run one sequence of the basic rules. Quote pass descriptors so live operators stay inert.
;; $tree -- Current arithmetic tree.
;; $labels -- Feature labels in table order.
;; $passes -- Enabled numeric rules in classic order.
;; $div -- Whether division rewrites are enabled.
;; Returns: The tree after one sequence of basic passes.
;; Example -- (c_add 0 (c_mul 1 x)) -> (c_mul x)
(= (classicArithmeticPasses $tree ($labels $passes $div))
   (let* (($products (rewriteArithmeticDown $tree (quote (reduceTimesOneZero $labels))))
          ($sums (rewriteArithmeticDown $products (quote (reducePlusZero $labels))))
          ($leveled (rewriteArithmeticDown $sums (quote (level $labels))))
          ($folded (rewriteArithmeticUp $leveled (quote (evalConstants $labels))))
          ($collapsed (rewriteArithmeticDown $folded (quote (reducePlusTimesOneChild $labels))))
          ($cleanSums (rewriteArithmeticDown $collapsed (quote (reducePlusZero $labels))))
          ($cleanProducts (rewriteArithmeticDown $cleanSums (quote (reduceTimesOneZero $labels))))
          ($expanded (foldl-atom $passes $cleanProducts $acc $rule
                       (rewriteArithmeticDown $acc (numericRule $rule))))
          ($ordered (rewriteArithmeticUp $expanded (quote (reorderCommutative $labels)))))
     (if $div (rewriteArithmeticDown $ordered (numericRule reduceFraction)) $ordered)))

;; Apply a pass before visiting the resulting node's children.
;;   $tree: Current subtree.
;;   $pass: Rule and ordered input labels.
(= (rewriteArithmeticDown $tree $pass)
   (let (mkTree (mkNode $operator) $children) (applyArithmeticPass $tree $pass)
     (mkTree (mkNode $operator) (List.mapOverArg rewriteArithmeticDown $children $pass))))

;; Apply a pass after visiting the node's children.
;;   $operator: Operator or leaf value at the current node.
;;   $children: Current child subtrees.
;;   $pass: Rule and ordered input labels.
(= (rewriteArithmeticUp (mkTree (mkNode $operator) $children) $pass)
   (applyArithmeticPass
     (mkTree (mkNode $operator) (List.mapOverArg rewriteArithmeticUp $children $pass)) $pass))

;; Dispatch the selected classic rule. Quote the operator list to prevent evaluation.
;; $operator -- Operator or leaf value at the current node.
;; $children -- Current child subtrees.
;; $rule -- Pass selected by the entry point.
;; $labels -- Feature order, numeric rule, division flag or distribution settings.
;; Returns: The rewritten node or the original tree for an unrelated operator.
(= (applyArithmeticPass (mkTree (mkNode $operator) $children) ($rule $labels))
   (let $tree (mkTree (mkNode $operator) $children)
     (case $rule
       ((orderedArithmetic (reduceOrderedNode $operator $children $labels))
        (numericRule (applyNumericRule $tree $labels))
        ;; Only sums and products admit the associative and commutative passes.
        ($other
         (if (List.contains $operator (quote (c_add c_mul)))
             (case $rule
               ((level (mkTree (mkNode $operator) (level $operator $children)))
                (evalConstants (evalConstants $operator $children))
                (reducePlusTimesOneChild (reducePlusTimesOneChild $tree $children))
                (reorderCommutative (mkTree (mkNode $operator) (reorderCommutative $children $labels)))
                (reduceFactorize (if (== $operator c_add) (reduceFactorize $children $labels) $tree))
                (reduceFactorizeFraction (if (== $operator c_add) (reduceFactorizeFraction $children $labels) $tree))
                (reduceDistribute (if (== $operator c_mul) (reduceDistribute $tree $children $labels) $tree))
                (reducePlusZero (if (== $operator c_add) (reducePlusZero $children) $tree))
                (reduceTimesOneZero (if (== $operator c_mul) (reduceTimesOneZero $children) $tree))))
             (if (and (== $rule evalConstants) (!= $children ())) (evalConstants $tree) $tree)))))))

;; Collapse a unary sum or product (contin_rules.cc:703).
;; $tree -- Original arithmetic node.
;; $children -- Operands of the node.
;; Returns: The only child or the unchanged node.
;; Example -- (c_mul x) -> x
(= (reducePlusTimesOneChild $tree $children)
   (case $children ((($child) $child) ($other $tree))))

;; Remove additive zeros. Classic assigns FP_NAN as numeric 0 (contin_rules.cc:37–60).
;; $children -- Addends in expression order.
;; Returns: Zero for a nonfinite addend or empty sum, otherwise the remaining sum.
;; Example -- (c_add x 0 y) -> (c_add x y)
(= (reducePlusZero $children)
   (let $kept (removeIdentities c_add $children)
     (if (or (== $kept ()) (!= (filter-atom $kept $term (isNonFiniteLeaf $term)) ()))
         (continLeafTree 0.0)
         (mkTree (mkNode c_add) $kept))))

;; Stop at the first zero or nonfinite factor (contin_rules.cc:64–89).
;; $children -- Factors in expression order.
;; Returns: The classic replacement leaf, the identity or the remaining product.
;; Example -- (c_mul x 1 0 y) -> 0.0
(= (reduceTimesOneZero $children)
   (let* (($kept (removeIdentities c_mul $children))
          ($stop (foldl-atom $kept () $result $factor
                   (if (!= $result ()) $result
                       (if (isNonFiniteLeaf $factor) (continLeafTree 1.0)
                           (if (isLeafValue $factor 0) (continLeafTree 0.0) ()))))))
     (if (!= $stop ()) $stop
         (if (== $kept ()) (continLeafTree 1.0) (mkTree (mkNode c_mul) $kept)))))

;; Splice the children of each matching associative node at its current position.
;;   $operator: Associative operator to level.
;;   $children: Operands to inspect.
;; Example -- (c_add x (c_add y z)) -> (c_add x y z)
(= (level $operator $children)
   (List.foldr List.concat () (map-atom $children $child
     (case $child
       (((mkTree (mkNode $childOp) $grandchildren)
         (if (== $operator $childOp)
             (level $operator $grandchildren)
             ($child))))))))

;; Include overflow leaves from child folds in the constant group (general_rules.cc:62–98).
;; $operator -- Addition or multiplication.
;; $children -- Operands after leveling.
;; Returns: The reordered tree with the folded constant at the end.
;; Example -- (c_add 2 x 3) -> (c_add x 5.0)
(= (evalConstants $operator $children)
   (let* (($partitioned (partitionNumericLeaves $children))
          ($constants (filter-atom $partitioned $child (isContinConstant $child)))
          ($count (List.length $constants))
          ($tree (mkTree (mkNode $operator) $partitioned)))
     (if (or (> $count 1) (and (== $count 1) (hasOneAtom $partitioned)))
         (let* (($folded (evalConstants (mkTree (mkNode $operator) $constants)))
                ($others (List.drop $count $partitioned)))
           (if (== $others ()) $folded
               (mkTree (mkNode $operator) (List.concat $others ($folded)))))
         $tree)))

;; Move numeric leaves to the front using the classic two-ended partition.
;; $children -- Remaining operands.
;; Returns: Constants followed by symbolic operands in CogUtil partition order.
(= (partitionNumericLeaves $children)
   (case $children
     ((() ())
      ((cons $first $rest)
       (if (isContinConstant $first) (cons $first (partitionNumericLeaves $rest))
           (partitionNumericLeavesFromEnd $first (reverse $rest) ()))))))

;; Swap the first nonconstant with the last constant that has yet to move.
;; $first -- First nonconstant operand.
;; $reversed -- Unprocessed operands in reverse order.
;; $suffix -- Nonconstant operands already placed at the end.
;; Returns: The partition after swapping the next constant into the first position.
(= (partitionNumericLeavesFromEnd $first $reversed $suffix)
   (case $reversed
     ((() (cons $first $suffix))
      ((cons $last $rest)
       (if (isContinConstant $last)
           (List.concat (cons $last (partitionNumericLeaves (reverse $rest))) (cons $first $suffix))
           (partitionNumericLeavesFromEnd $first $rest (cons $last $suffix)))))))

;; Extract one factor shared by numerators, including ordinary product terms (contin_rules.cc:301–455).
;; $terms -- Addends in traversal order.
;; $labels -- Input labels in classic argument order.
;; Returns: The sum with each original divisor attached to its remaining numerator.
;; Example -- (c_add (c_div x y) (c_div x z)) -> (c_add (c_mul x (c_add (c_div 1 y) (c_div 1 z))))
(= (reduceFactorize $terms $labels)
   (let $numerators (map-atom $terms $term (let ($num $den) (fractionParts $term) $num))
     (factorizeSum $terms $numerators $labels numerator)))

;; Extract a shared divisor from a sum (contin_rules.cc:97–274).
;; $terms -- Addends, including any quotients.
;; $labels -- Input labels in classic argument order.
;; Returns: The sum with the selected denominator factored out of matching quotients.
;; Example -- (c_add (c_div x z) (c_div y z)) -> (c_add (c_div (c_add x y) z))
(= (reduceFactorizeFraction $terms $labels)
   (let $denominators (map-atom $terms $term
                       (case $term (((mkTree (mkNode c_div) ($num $den)) $den) ($other ()))))
     (factorizeSum $terms $denominators $labels denominator)))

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

;; Try distributing the non-sum factors over the first sum in the product.
;; Reference: classic contin_rules.cc, reduce_distribute.
;; $tree -- Product before distribution.
;; $operands -- Its ordered factors.
;; $rules -- The same reduction settings as the outer pass.
;; Returns: The first accepted product or the original tree.
;; Example -- (c_mul -1 (c_add (c_mul -1 x) 2)) -> (c_add -2.0 x)
(= (reduceDistribute $tree $operands $rules)
   (let $sums (filter-atom $operands $operand (isArithmeticSum $operand))
     (if (== $sums ()) $tree
         (let* (($sum (car-atom $sums))
                ($factors (filter-atom $operands $operand (not (isArithmeticSum $operand)))))
           (tryArithmeticDistribution $tree $operands $sum $factors $rules (treeNodeCount $tree))))))

;; Recognize a sum node.
;;   $tree: Candidate factor.
(= (isArithmeticSum (mkTree (mkNode $op) $children)) (== $op c_add))

;; Accept the first distributed trial whose basic reduction fits the original size.
;; $tree -- Original product.
;; $operands -- All of its factors.
;; $terms -- Addends of the first sum.
;; $factors -- Remaining factors to try.
;; $rules -- The same reduction settings as the outer pass.
;; $size -- Node count of the original product.
;; Returns: The first trial within the size limit or the original tree.
(= (tryArithmeticDistribution $tree $operands (mkTree (mkNode c_add) $terms) $factors $rules $size)
   (case $factors
     ((() $tree)
      ((cons $factor $rest)
       (let* (($sum (mkTree (mkNode c_add) $terms))
              ($expanded (mkTree (mkNode c_add) (map-atom $terms $term
                           (mkTree (mkNode c_mul) (List.concat (arithmeticFactors $term) ($factor))))))
              ($replaced (List.replaceAt $operands (List.index $operands $sum) $expanded))
              ($trial (repeatClassicArithmetic (mkTree (mkNode c_mul) (subtraction-atom $replaced ($factor))) $rules)))
         (if (<= (treeNodeCount $trial) $size) $trial
             (tryArithmeticDistribution $tree $operands $sum $rest $rules $size)))))))

;; Numeric rules follow the schedule in contin_reduction.cc:74-106.
;; Skip unrelated heads before calling each rule.
;; $op -- Operator or constant.
;; $args -- Direct operands.
;; $rule -- Function for the current downward pass.
;; Returns: The rewritten node or the original node.
(= (applyNumericRule (mkTree (mkNode $op) $args) $rule)
   (let $tree (mkTree (mkNode $op) $args)
     (case $rule
       ((reduceSin (if (== $op c_sin) (reduceSin $args) $tree))
        (reduceInvertConstant (if (== $op c_div) (reduceInvertConstant $args) $tree))
        (reduceScoringDivision (if (== $op c_div) (reduceScoringDivision $args) $tree))
        (reduceLogDivTimes (if (== $op c_log) (reduceLogDivTimes $args) $tree))
        (reduceExpTimes (if (== $op c_mul) (reduceExpTimes $args) $tree))
        (reduceExpDiv (if (== $op c_div) (reduceExpDiv $args) $tree))
        (reduceExpLog (if (== $op c_exp) (reduceExpLog $args) $tree))
        (reduceTimesDiv (reduceTimesDiv $tree))
        (reduceSumLog (if (== $op c_add) (reduceSumLog $args) $tree))
        (reduceFraction (if (== $op c_div) (reduceFraction $args) $tree))))))

;; Apply the ordered arithmetic rules after the shared bottom-up walk.
;; $op -- Operator or terminal value.
;; $children -- Already reduced children.
;; $div -- Whether to invert constant denominators.
;; Returns: A simplified subtree with failed constant folds intact.
;; Example -- (c_add (c_sin x) (c_sin x)) -> (c_mul 2.0 (c_sin x))
(= (reduceOrderedNode $op $children $div)
   ;; Quote the operator names to avoid calling the live arithmetic heads.
   (let $tree (if (List.contains $op (quote (c_add c_mul)))
                   (if (== $children ()) (continLeafTree $op) (reduceOrderedNary $op $children))
                   (if (and $div (== $op c_div))
                       (case (reduceInvertConstant $children)
                         (((mkTree (mkNode c_mul) $factors) (reduceOrderedNary c_mul $factors))
                          ($result $result)))
                       (mkTree (mkNode $op) $children)))
     (evalClosedConstants (reduceRepeatedAddends $tree))))
