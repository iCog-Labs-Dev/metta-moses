;; Check for input-independent subtrees before attempting constant evaluation.
;; $op -- Operator or leaf value.
;; $children -- Operands of this node.
;; Returns: True for numeric constants and closed arithmetic applications.
(= (isClosedArithmetic (mkTree (mkNode $op) $children))
   (if (== $children ())
       (== (get-type $op) Number)
       (if (isContinOperator $op)
           (all (List.map isClosedArithmetic $children))
           False)))

;; Fold direct constants and retain the overflow vertex as in general_rules.cc:93–98.
;; $tree -- Arithmetic node after the bottom-up constant pass.
;; Returns: The folded leaf or the unchanged tree when an operand is symbolic.
;; Example -- (c_exp 1000) -> inf
(= (foldConstantNode $tree)
   (let (mkTree (mkNode $op) $args) $tree
     (if (all (List.map isContinConstant $args))
         (case (continEval $tree ())
           (((mkCEvalError $reason) (foldOverflow $tree $args))
            ($value (continLeafTree $value))))
         $tree)))

;; Recover the signed result hidden by the evaluator's error tag (eval.cc:179–267).
;; $tree -- Closed expression to retain for unsupported errors.
;; $args -- Direct numeric leaves in evaluation order.
;; Returns: The overflow leaf or the original expression for an invalid domain.
;; Example -- (c_log 0) -> -inf
(= (foldOverflow $tree $args)
   ;; A nonfinite literal fails validation before its parent runs. Preserve
   ;; arithmetic for sums, products and sine instead of copying the first error.
   (let* (((mkTree (mkNode $op) $children) $tree)
          ($nonfinite (filter-atom $args $arg (isNonFiniteLeaf $arg))))
     (if (and (!= $nonfinite ()) (not (List.contains $op (quote (c_add c_mul c_sin)))))
         (car-atom $nonfinite)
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
            ((mkTree (mkNode c_sin) ($arg)) (continLeafTree (c_sin ((leafValue $arg)))))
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
         (((mkCEvalError $reason) $tree)
          ($value (continLeafTree $value))))
       $tree))

;; Include overflow leaves from child folds in the constant group (general_rules.cc:62–98).
;; $operator -- Addition or multiplication.
;; $children -- Operands after leveling.
;; Returns: The reordered tree with the folded constant at the end.
;; Example -- (c_add 2 x 3) -> (c_add x 5.0)
(= (foldAssociativeConstants $operator $children)
   (let* ((($constants $others) (partitionOperands isContinConstant $children))
          ($count (List.length $constants))
          ($symbolicProduct (and (== $operator c_mul) (!= $others ()))))
     ;; Keep the original order when a zero input can skip a nonfinite factor.
     (if (and $symbolicProduct (any (List.map isNonFiniteLeaf $constants)))
         (mkTree (mkNode $operator) $children)
         (if (or (> $count 1) (and (== $count 1) (hasOneAtom $children)))
             (let $folded (foldConstantNode (mkTree (mkNode $operator) $constants))
               (if (and $symbolicProduct (isNonFiniteLeaf $folded))
                   (mkTree (mkNode $operator) $children)
                   (if (== $others ()) $folded
                       (mkTree (mkNode $operator) (List.concat $others ($folded))))))
             (mkTree (mkNode $operator) (List.concat $constants $others))))))

;; Combine constants in sums and products even when some operands are symbolic.
(= (evalConstants $tree)
   (let (mkTree (mkNode $op) $children) $tree
     (if (List.contains $op (quote (c_add c_mul)))
         (foldAssociativeConstants $op $children)
         (if (== $children ()) $tree (foldConstantNode $tree)))))
