;; Check for input-independent subtrees before attempting constant evaluation.
;; $op -- Operator or leaf value.
;; $children -- Operands of this node.
;; Returns: True for numeric constants and closed arithmetic applications.
(= (isClosedArithmetic (mkTree (mkNode $op) $children))
   (if (== $children ())
       (== (get-type $op) Number)
       (if (isContinOperator $op)
           (foldl-atom $children True $closed $child
             (if $closed (isClosedArithmetic $child) False))
           False)))

;; Fold direct constants and retain the overflow vertex as in general_rules.cc:93–98.
;; $tree -- Arithmetic node after the bottom-up constant pass.
;; Returns: The folded leaf or the unchanged tree when an operand is symbolic.
;; Example -- (c_exp 1000) -> inf
(= (evalConstants $tree)
   (let (mkTree (mkNode $op) $args) $tree
     (if (foldl-atom $args True $ok $arg (if $ok (isContinConstant $arg) False))
         (case (continEval $tree ())
           (((mkCEvalOk $value) (continLeafTree $value))
            ((mkCEvalError $reason) (foldOverflow $tree $args))))
         $tree)))

;; Recover the signed result hidden by the evaluator's error tag (eval.cc:179–267).
;; $tree -- Closed expression to retain for unsupported errors.
;; $args -- Direct numeric leaves in evaluation order.
;; Returns: The overflow leaf or the original expression for an invalid domain.
;; Example -- (c_log 0) -> -inf
(= (foldOverflow $tree $args)
   (let $nonfinite (filter-atom $args $arg (isNonFiniteLeaf $arg))
     (if (!= $nonfinite ()) (car-atom $nonfinite)
         (case $tree
           (((mkTree (mkNode c_add) $terms)
             (continLeafTree (foldl-atom $terms 0.0 $sum $term (py-call (operator.add $sum (leafValue $term))))))
            ((mkTree (mkNode c_mul) $terms)
             (continLeafTree (foldl-atom $terms 1.0 $product $term (py-call (operator.mul $product (leafValue $term))))))
            ((mkTree (mkNode c_div) ($num $den))
             (let $n (leafValue $num)
               (if (isLeafValue $den 0)
                   (let $sign (* (py-call (math.copysign 1.0 $n)) (py-call (math.copysign 1.0 (leafValue $den))))
                     (continLeafTree (py-call (math.copysign (py-call (float inf)) $sign))))
                   (continLeafTree (py-call (operator.truediv $n (leafValue $den)))))))
            ((mkTree (mkNode c_exp) ($arg)) (continLeafTree (py-call (float inf))))
            ((mkTree (mkNode c_log) ($arg)) (if (isLeafValue $arg 0) (continLeafTree (py-call (float -inf))) $tree))
            ($other $tree))))))

;; Evaluate a closed tree with the shared numeric interpreter.
;; $tree -- Candidate constant expression.
;; Returns: A finite leaf or the intact tree so a parent can still skip an error.
;; Example -- (c_div 6 2) -> 3.0
(= (evalClosedConstants $tree)
   (if (isClosedArithmetic $tree)
       (case (continEval $tree ())
         (((mkCEvalOk $value) (continLeafTree $value))
          ($failed $tree)))
       $tree))
