;; Apply the classic rules for the six arithmetic operators registered in scoring/contin-ops.
;; Supply labels in input-column order to match classic's positional argument order.
;; Reference: opencog/moses f88ccd327, contin_reduction.cc and general_rules.cc.
;; Keep overflow vertices during classic reduction (general_rules.cc:93–98).

;; Apply classic algebraic rewrites, including cancellation. Use cleanContinTree for scoring.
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
   (let* (($basic (reduceWithoutFactorizeDistribute $tree $rules))
          ($factored (factorizeContin $basic $rules))
          ($kept (if (< (treeNodeCount $factored) (treeNodeCount $basic)) $factored $basic))
          ($distributed (rewriteArithmeticDown $kept (reduceDistribute $rules)))
          ($refactored (factorizeContin $distributed $rules))
          ($result (if (< (treeNodeCount $refactored) (treeNodeCount $kept)) $refactored $kept)))
     (if (== $tree $result) $result (continReduction $result $rules))))

;; Apply the classic downward factoring pass, then one basic pass sequence.
;; $tree -- Current arithmetic tree.
;; $labels -- Feature labels in table order.
;; $passes -- Enabled numeric rules in classic order.
;; $div -- Whether division rewrites are enabled.
;; Returns: The tree after factoring and one basic pass.
;; Example -- (c_add (c_div x z) (c_div y z)) -> (c_div (c_add x y) z)
(= (factorizeContin $tree ($labels $passes $div))
   (let* (($factored (rewriteArithmeticDown $tree (reduceFactorize $labels)))
          ($result (if $div (rewriteArithmeticDown $factored (reduceFactorizeFraction $labels)) $factored)))
     (reduceWithoutFactorizeDistribute $result ($labels $passes $div))))

;; Repeat the basic pass sequence until the tree is stable.
;; Reference: classic contin_reduction.cc, iter_without_factorize_distribute.
;; $tree -- Tree before the next reduction round.
;; $rules -- Feature labels, enabled numeric passes and the flag for fraction rules.
;; Returns: The stable tree after the basic passes.
;; Example -- (c_mul 0.5 2 y) -> y
(= (iterWithoutFactorizeDistribute $tree $rules)
   (let $ordered (reduceWithoutFactorizeDistribute $tree $rules)
     (if (== $tree $ordered) $ordered (iterWithoutFactorizeDistribute $ordered $rules))))

;; Run one sequence of the basic rules. Quote pass descriptors so live operators stay inert.
;; $tree -- Current arithmetic tree.
;; $labels -- Feature labels in table order.
;; $passes -- Enabled numeric rules in classic order.
;; $div -- Whether division rewrites are enabled.
;; Returns: The tree after one sequence of basic passes.
;; Example -- (c_add 0 (c_mul 1 x)) -> (c_mul x)
(= (reduceWithoutFactorizeDistribute $tree ($labels $passes $div))
   (let* (($products (rewriteArithmeticDown $tree reduceTimesOneZero))
          ($sums (rewriteArithmeticDown $products reducePlusZero))
          ($leveled (rewriteArithmeticDown $sums level))
          ($folded (rewriteArithmeticUp $leveled evalConstants))
          ($collapsed (rewriteArithmeticDown $folded reducePlusTimesOneChild))
          ($cleanSums (rewriteArithmeticDown $collapsed reducePlusZero))
          ($cleanProducts (rewriteArithmeticDown $cleanSums reduceTimesOneZero))
          ($expanded (foldl-atom $passes $cleanProducts $acc $rule
                       (rewriteArithmeticDown $acc $rule)))
          ($ordered (rewriteArithmeticUp $expanded (reorderCommutative $labels))))
     (if $div (rewriteArithmeticDown $ordered reduceFraction) $ordered)))

;; Each rule checks its own operator. Bind any settings before the walk.
(= (rewriteArithmeticDown $tree $rule)
   (let (mkTree $node $children) ($rule $tree)
     (mkTree $node (List.mapOverArg rewriteArithmeticDown $children $rule))))

;; Fold children before the parent when a rule needs their reduced values.
(= (rewriteArithmeticUp (mkTree $node $children) $rule)
   (let $tree (mkTree $node (List.mapOverArg rewriteArithmeticUp $children $rule))
     ($rule $tree)))

;; Apply the ordered arithmetic rules after the shared bottom-up walk.
;; $op -- Operator or terminal value.
;; $children -- Already reduced children.
;; $div -- Whether to invert constant denominators.
;; Returns: A simplified subtree with failed constant folds intact.
;; Example -- (c_add (c_sin x) (c_sin x)) -> (c_mul 2.0 (c_sin x))
(= (reduceOrderedNode $div (mkTree (mkNode $op) $children))
   ;; Quote the operator names to avoid calling the live arithmetic heads.
   (let $tree (if (List.contains $op (quote (c_add c_mul)))
                   (if (== $children ()) (continLeafTree $op) (reduceOrderedNary $op $children))
                   (if (and $div (== $op c_div))
                       (case (reduceInvertConstant (mkTree (mkNode $op) $children))
                         (((mkTree (mkNode c_mul) $factors) (reduceOrderedNary c_mul $factors))
                          ($result $result)))
                       (mkTree (mkNode $op) $children)))
     (evalClosedConstants (reduceRepeatedAddends $tree))))

;; Simplify a tree locally while retaining the order of operands that can fail.
;; $tree -- Materialized arithmetic tree.
;; Returns: The simplified tree or a validation error.
;; Example -- (c_div x 4) -> (c_mul 0.25 x)
(= (reduceContinTree $tree)
   (if (isContinTreeWellFormed $tree)
       (let $div (operatorAllowed c_div (param ignoreOps))
         (rewriteArithmeticUp $tree (reduceOrderedNode $div)))
       (mkCEvalError "InvalidMaterializedTree")))

;; Keep a symbolic numerator over zero until evaluation can check its value.
;; Use this same reduced tree for the score, the cache key and the merge.
(= (cleanContinTree $tree $labels)
   (case $tree
     (((mkCEvalError $reason) $tree)
      ($candidate (continReduce $candidate $labels reduceScoringDivision)))))

;; Try distributing the non-sum factors over the first sum in the product.
;; Reference: classic contin_rules.cc, reduce_distribute.
;; $tree -- Product before distribution.
;; $operands -- Its ordered factors.
;; $rules -- The same reduction settings as the outer pass.
;; Returns: The first accepted product or the original tree.
;; Example -- (c_mul -1 (c_add (c_mul -1 x) 2)) -> (c_add -2.0 x)
(= (reduceDistribute $rules $tree)
   (case $tree
     (((mkTree (mkNode c_mul) $operands)
       (let $sums (filter-atom $operands $operand (isArithmeticSum $operand))
         (if (== $sums ()) $tree
             (let* (($sum (car-atom $sums))
                    ($factors (filter-atom $operands $operand (not (isArithmeticSum $operand)))))
               (tryArithmeticDistribution $tree $operands $sum $factors $rules (treeNodeCount $tree))))))
      ($other $tree))))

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
              ($trial (iterWithoutFactorizeDistribute (mkTree (mkNode c_mul) (subtraction-atom $replaced ($factor))) $rules)))
         (if (<= (treeNodeCount $trial) $size) $trial
             (tryArithmeticDistribution $tree $operands $sum $rest $rules $size)))))))
