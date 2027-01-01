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
   (let* (($partitioned (partitionNumericLeaves $children))
          ($constants (filter-atom $partitioned $child (isContinConstant $child)))
          ($count (List.length $constants))
          ($tree (mkTree (mkNode $operator) $partitioned)))
     ;; Keep symbolic products in their original order when a factor is
     ;; nonfinite. A zero input can skip a later factor.
     (if (and (== $operator c_mul) (and (< $count (size-atom $children))
                                       (any (List.map isNonFiniteLeaf $constants))))
         (mkTree (mkNode c_mul) $children)
         (if (or (> $count 1) (and (== $count 1) (hasOneAtom $partitioned)))
             (let* (($folded (foldConstantNode (mkTree (mkNode $operator) $constants)))
                    ($others (List.drop $count $partitioned)))
               (if (== $others ()) $folded
                   (if (and (== $operator c_mul) (isNonFiniteLeaf $folded))
                       (mkTree (mkNode c_mul) $children)
                       (mkTree (mkNode $operator) (List.concat $others ($folded))))))
             $tree))))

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

;; Combine constants in sums and products even when some operands are symbolic.
(= (evalConstants $tree)
   (let (mkTree (mkNode $op) $children) $tree
     (if (List.contains $op (quote (c_add c_mul)))
         (foldAssociativeConstants $op $children)
         (if (== $children ()) $tree (foldConstantNode $tree)))))
