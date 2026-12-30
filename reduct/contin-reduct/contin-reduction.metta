;; Simplify a tree locally while retaining the order of operands that can fail.
;; $tree -- Materialized arithmetic tree.
;; Returns: The simplified tree or a validation error.
;; Example -- (c_div x 4) -> (c_mul 0.25 x)
(= (reduceContinTree $tree)
   (if (isContinTreeWellFormed $tree)
       (let $div (operatorAllowed c_div (param ignoreOps))
         (rewriteArithmeticUp $tree (quote (orderedArithmetic $div))))
       (mkCEvalError "InvalidMaterializedTree")))

;; Keep a symbolic numerator over zero until evaluation can check its value.
;; Use this same reduced tree for the score, the cache key and the merge.
(= (cleanContinTree $tree $labels)
   (case $tree
     (((mkCEvalError $reason) $tree)
      ($candidate (continReduce $candidate $labels reduceScoringDivision)))))
