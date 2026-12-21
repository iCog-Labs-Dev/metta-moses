;; Simplify a tree locally while retaining the order of operands that can fail.
;; $tree -- Materialized arithmetic tree.
;; Returns: The simplified tree or a validation error.
;; Example -- (c_div x 4) -> (c_mul 0.25 x)
(= (reduceContinTree $tree)
   (if (isContinTreeWellFormed $tree)
       (rewriteArithmeticUp $tree (quote (orderedArithmetic ())))
       (mkCEvalError "InvalidMaterializedTree")))

;; Decode and reduce the same candidate for scoring, caching and merging (representation.cc:330-337).
;; $rep -- Continuous representation.
;; $instance -- Raw knob settings.
;; $labels -- Feature labels in table order, excluding the target.
;; Returns: The reduced scoring tree or the first decoding or reduction error.
;; Example -- After decoding, (c_div x 2) -> (c_mul 0.5 x).
(= (finalizeContinCandidate $rep $instance $labels)
   (case (getCandidate $rep $instance)
     (((mkCEvalError $reason) (mkCEvalError $reason))
      ($tree (continReduce $tree $labels reduceScoringDivision)))))
