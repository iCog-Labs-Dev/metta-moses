;; Check shape, arity and input names together. Classic accepts an empty sum as the initial exemplar.
;; $tree -- Exemplar or one of its subtrees.
;; $labels -- Declared numeric features.
;; Returns: True for a numeric expression that can be expanded safely.
(= (isContinExemplar $tree $labels)
   (case $tree
     (((mkTree (mkNode $value) ())
       (or (== $value c_add) (or (isNumericLeaf $tree) (List.contains $value $labels))))
      ((mkTree (mkNode $op) $children)
       (if (isExpression $children)
           (case (continPolicy $op $children)
             (((mkConstant $error) False)
              ($policy (foldl-atom $children True $valid $child
                         (if $valid (isContinExemplar $child $labels) False)))))
           False))
      ($bad False))))

;; Validate standalone feature labels before expanding the exemplar.
;; $tree -- Reduced numeric exemplar.
;; $labels -- Feature labels in table order, without the target.
;; Returns: The expanded tree or an input error.
(= (continCanonize $tree $labels)
   (if (areContinLabelsValid $labels ())
       (canonizeContinExemplar $tree $labels)
       (mkCEvalError "InvalidClassicContinLabels")))

;; Check each exemplar against the validated features before buildContin assigns knobs.
;; Reference: classic build_knobs.cc:704–1009.
;; $tree -- Reduced numeric exemplar.
;; $labels -- Validated feature labels in table order.
;; Returns: The expanded tree or InvalidTree.
(= (canonizeContinExemplar $tree $labels)
   (if (isContinExemplar $tree $labels)
       (let* (($ignored (continIgnoreOps))
              ($features (filter-atom $labels $label (operatorAllowed $label $ignored)))
              ($functions (filter-atom (continUnaryOps) $op (operatorAllowed $op $ignored)))
              ($terms (map-atom $features $label (multAdd (continLeafTree $label))))
              ($args (mkTree (mkNode c_add) $terms))
              ($unary (map-atom $functions $op (multAdd (mkTree (mkNode $op) ($args)))))
              ($settings ((param linearRegression) (List.concat $unary $terms))))
         (continCanonize $tree $settings (operatorAllowed c_div $ignored)))
       (mkCEvalError "InvalidTree")))

;; Quote the arithmetic heads to keep them as data. Only new terms use the ignore list.
;; Returns: Unary operators in classic rec_canonize order.
(= (continUnaryOps) (quote (c_sin c_log c_exp)))

;; Add an inactive term. Its leading zero becomes a knob and short-circuits the initial evaluation.
;; $tree -- Feature or unary function to introduce.
;; Returns: A product of zero and the given tree.
(= (multAdd $tree)
   (mkTree (mkNode c_mul) ((continLeafTree 0.0) $tree)))

;; Stop at the first numeric leaf. A fold would visit the remaining operands.
;; $terms -- Remaining operands in tree order.
;; $index -- Zero-based position of the next operand.
;; Returns: The index and constant tree, or () if no constant exists.
(= (firstContinConstant () $index) ())
(= (firstContinConstant (cons $term $rest) $index)
   (if (isContinConstant $term)
       ($index $term)
       (firstContinConstant $rest (+ $index 1))))

;; Separate the first numeric child, swapping it with the last child as in add_constant_child.
;; $terms -- Summands in exemplar order.
;; Returns: The remaining terms and the constant, which defaults to zero.
(= (addConstantChild $terms)
   (case (firstContinConstant $terms 0)
     ((() ($terms (continLeafTree 0.0)))
      (($index $constant)
       (let ($prefix ($last)) (List.splitAt (- (size-atom $terms) 1) $terms)
         ((List.replaceAt $prefix $index $last) $constant))))))

;; Place the scale last. Keep a multi-factor product together when it already has a coefficient.
;; $tree -- Input term, with or without a scale.
;; Returns: The factors in classic canonize_times order.
(= (canonizeTimes $tree)
   (case $tree
     (((mkTree (mkNode c_mul) $factors)
       (case (firstContinConstant $factors 0)
         ((() (List.concat $factors ((continLeafTree 1.0))))
          (($index $constant)
           ((groupOperands c_mul (List.removeAtIdx $factors $index)) $constant)))))
      ($other ($tree (continLeafTree 1.0))))))

;; Expand the first factor while retaining the outer scale (linear_canonize_times).
;; $tree -- Term to scale.
;; $settings -- Linear mode and the inactive terms to append to each sum.
;; Returns: A product whose first factor is a canonical sum.
(= (linearCanonizeTimes $tree $settings)
   (let (cons $first $rest) (canonizeTimes $tree)
     (mkTree (mkNode c_mul) (cons (linearCanonize $first $settings) $rest))))

;; Supply a constant before inserting the inactive terms of a linear combination.
;; $tree -- Existing sum or a single term.
;; $settings -- Linear mode and the inactive terms.
;; Returns: The expanded sum.
(= (linearCanonize $tree $settings)
   (let* (($terms (case $tree (((mkTree (mkNode c_add) $children) $children) ($other ($tree)))))
          (($others $constant) (addConstantChild $terms)))
     (recCanonize (mkTree (mkNode c_add) (List.concat $others ($constant))) $settings)))

;; Recurse only into existing terms. Newly inserted functions must not expand again.
;; $tree -- Existing sum, unary call or other factor.
;; $settings -- Linear mode and the inactive terms.
;; Returns: The expanded term in classic rec_canonize order.
(= (recCanonize $tree $settings)
   (case $tree
     (((mkTree (mkNode c_add) $terms)
       (let* ((($linear $basis) $settings)
              ($scaled (map-atom $terms $term (canonizeSummand $term $settings))))
         (mkTree (mkNode c_add) (List.concat $scaled $basis))))
      ((mkTree (mkNode $op) ($arg))
       (if (List.contains $op (continUnaryOps))
           (mkTree (mkNode $op) ((linearCanonize $arg $settings))) $tree))
      ($other $tree))))

;; Give each nonconstant summand a coefficient. Nonlinear mode lets that coefficient depend on the inputs.
;; $term -- Existing summand.
;; $settings -- Linear mode and the inactive terms.
;; Returns: A constant or a scaled term.
(= (canonizeSummand $term $settings)
   (if (isContinConstant $term) $term
       (let* ((($linear $basis) $settings)
              ($factors (canonizeTimes $term)))
         (mkTree (mkNode c_mul)
           (if $linear $factors
               (let* (((cons $first $rest) $factors)
                      (($middle ($scale)) (List.splitAt (- (size-atom $rest) 1) $rest))
                      ($weight (mkTree (mkNode c_add) (cons $scale $basis))))
                 (cons (recCanonize $first $settings) (List.concat $middle ($weight)))))))))

;; Expand both parts of an existing fraction, preserving its denominator.
;; $num -- Numerator to scale.
;; $den -- Denominator to expand as a sum.
;; $settings -- Linear mode and the inactive terms.
;; Returns: A quotient of the expanded numerator and denominator.
(= (canonizeDiv (mkTree (mkNode c_div) ($num $den)) $settings)
   (mkTree (mkNode c_div) ((linearCanonizeTimes $num $settings) (linearCanonize $den $settings))))

;; Keep existing quotients separate and place the bias last (contin_canonize).
;; $tree -- Validated exemplar, including the empty sum or zero seed.
;; $settings -- Linear mode and the inactive terms.
;; $divide -- Whether to introduce a new denominator.
;; Returns: A sum of the scaled expression, existing fractions and the bias.
(= (continCanonize $tree $settings $divide)
   (case $tree
     (((mkTree (mkNode c_div) $args)
       (mkTree (mkNode c_add) ((canonizeDiv $tree $settings) (continLeafTree 0.0))))

      ((mkTree (mkNode c_add) $terms)
       (let* ((($rest $bias) (addConstantChild $terms))
              (($plain $fractions) (partitionOperands isNotDivision $rest))
              ($body (mkTree (mkNode c_add) $plain))
              ($first (canonizeContinTerm $body $settings $divide))
              ;; Each move_after in classic inserts a quotient at the same position.
              ($expanded (map-atom (reverse $fractions) $fraction (canonizeDiv $fraction $settings))))
         (mkTree (mkNode c_add) (cons $first (List.concat $expanded ($bias))))))

      ($term
       (let* (($body (if (isLeafValue $term 0) (mkTree (mkNode c_add) ()) $term))
              ($first (canonizeContinTerm $body $settings $divide)))
         (mkTree (mkNode c_add) ($first (continLeafTree 0.0))))))))

;; Expand the leading term and give it a denominator of one when division is enabled.
;; $tree -- Sum without its bias and quotients, or a standalone term.
;; $settings -- Linear mode and the inactive terms.
;; $divide -- Whether to introduce a new denominator.
;; Returns: A scaled term or a quotient with an initial denominator of one.
(= (canonizeContinTerm $tree $settings $divide)
   (if $divide
       (canonizeDiv (mkTree (mkNode c_div) ($tree (continLeafTree 1.0))) $settings)
       (linearCanonizeTimes $tree $settings)))

;; Identify summands that stay in the first term of the canonical sum.
;; $op -- Operator or leaf value.
;; $children -- Operands of the summand.
;; Returns: True for every term except a quotient.
(= (isNotDivision (mkTree (mkNode $op) $children)) (!= $op c_div))
