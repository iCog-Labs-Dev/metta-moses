;; Simplify a tree locally while retaining the order of operands that can fail.
;; $tree -- Materialized arithmetic tree.
;; Returns: The simplified tree or a validation error.
;; Example -- (c_div x 4) -> (c_mul 0.25 x)
(= (reduceContinTree $tree)
   (if (isContinTreeWellFormed $tree)
       (let $div (operatorAllowed c_div (continIgnoreOps))
         (rewriteArithmeticUp $tree (quote (orderedArithmetic $div))))
       (mkCEvalError "InvalidMaterializedTree")))

;; Decode and reduce the same candidate for scoring, caching and merging (representation.cc:330-337).
;; $source -- A supplied representation or the annotated tree from a built deme.
;; $instance -- Raw knob settings.
;; $labels -- Feature labels in table order, excluding the target.
;; Returns: The reduced scoring tree or the first decoding or reduction error.
;; Example -- After decoding, (c_div x 2) -> (c_mul 0.5 x).
(= (finalizeContinCandidate $source $instance $labels)
   (let $candidate
     (case $source
       (((mkRep $map $annotated) (getCandidate $source $instance))
        ((mkTree $node $children) (getContinCandidate $source $instance))
        ($bad (mkCEvalError "InvalidContinuousRepresentation"))))
     (case $candidate
       (((mkCEvalError $reason) $candidate)
        ($tree (continReduce $tree $labels reduceScoringDivision))))))
