;; Successful evaluations return numbers. Overflow can produce infinity or NaN.
(: CEvalError Type)
(: mkCEvalError (-> String CEvalError))

(= (isContinNumber $value) (== (get-type $value) Number))

;; Accept a finite result or report NonFinite.
;; $value -- Result of a numeric operation.
;; Returns: The finite value, otherwise a NonFinite error.
(= (continCheckedNumber $value)
   (if (isFiniteNumber $value) $value (mkCEvalError "NonFinite")))

;; Integer and floating-point zero compare equal by numeric order.
;; $value -- Number to test.
;; Returns: True for either form of zero, otherwise False.
(= (isNumericZero $value) (and (<= $value 0) (>= $value 0)))

;; Convert a numeric leaf to a finite floating-point value.
;; $value -- Raw constant or input cell.
;; Returns: A float or a NonNumeric or NonFinite error.
(= (continLiteral $value)
   (if (isContinNumber $value)
       (continCheckedNumber (catch (py-call (builtins.float $value))))
       (mkCEvalError "NonNumeric")))

;; An operator accepts a fixed number of children or a nonempty list.
;; The evaluation policy determines when to read those children.
(: ContinOperator Type)
(: mkContinOperator (-> Atom EvalPolicy ContinOperator))

;; Check the operator before passing its head to reduce.
;; $op -- Operator at the current node.
;; Returns: True if the operator has an evaluation rule.
(= (isContinOperator $op) (!= (collapse (continOperator $op)) ()))

;; Stop at either sign of zero or the first operand error.
(= (isNonZeroResult $value)
   (if (isContinNumber $value) (not (isNumericZero $value)) False))

;; Check the number of operands before reading them. Preserve deferred leaf errors.
;; $op -- Operator at the current node.
;; $children -- Operand expressions or a deferred error reason.
;; Returns: The evaluation rule or a constant error for this node.
(= (continPolicy $op $children)
   (if (== $op mkCEvalError)
       (mkConstant (mkCEvalError $children))
       (case (collapse (continOperator $op))
         ((() (mkConstant (mkCEvalError "UnknownOperator")))
          (((mkContinOperator $arity $policy))
           (let $valid (if (== $arity oneOrMore)
                           (!= $children ())
                           (== (List.length $children) $arity))
             (if $valid $policy (mkConstant (mkCEvalError "ArityMismatch")))))))))

;; Keep errors as data during conversion. A skipped child must never raise its error.
;; An empty label must survive the shared filter for absent Boolean knobs.
;; $tree -- Terminal node or malformed subtree.
;; Returns: A literal, label, quoted operator expression or deferred error.
(= (continLeaf $tree)
   (case $tree
     (((mkTree (mkNode ()) ()) (mkCEvalError "UnknownLabel"))
      ((mkTree (mkNode $value) ())
       ;; Quote nullary operators until the evaluator can check their arity.
       (if (isContinOperator $value) (quote ($value ())) $value))
      ((mkTree (mkNode $op) $badChildren)
       (case (collapse (continOperator $op))
         ((() (mkCEvalError "UnknownOperator"))
          (((mkContinOperator oneOrMore $policy)) (mkCEvalError "InvalidTree"))
          ($fixed (mkCEvalError "ArityMismatch")))))
      ($bad (mkCEvalError "InvalidTree")))))

;; Direct calls can receive two errors. Keep the first one in operand order.
;; Python preserves IEEE overflow in sums and products (classic interpreter.cc:131–154).
(= (continOperator c_add) (mkContinOperator oneOrMore (mkFoldFirst isContinNumber)))
(= (c_add ($sum $value))
   (if (once (is-member (mkCEvalError $reason) ($sum $value)))
       (mkCEvalError $reason)
       (py-call (operator.add $sum $value))))

(= (continOperator c_mul) (mkContinOperator oneOrMore (mkFoldFirst isNonZeroResult)))
(= (c_mul ($product $value))
   (if (once (is-member (mkCEvalError $reason) ($product $value)))
       (mkCEvalError $reason)
       (py-call (operator.mul $product $value))))

;; A zero numerator skips the denominator before this operator runs.
(= (continOperator c_div) (mkContinOperator 2 (mkFoldFirst isNonZeroResult)))
(= (c_div ($num $den))
   (if (once (is-member (mkCEvalError $reason) ($num $den)))
       (mkCEvalError $reason)
       (if (isNumericZero $den)
           (mkCEvalError "DivisionByZero")
           (continCheckedNumber (catch (/ $num $den))))))

;; Keep operand errors and arithmetic exceptions local to the current row.
(= (continOperator c_log) (mkContinOperator 1 mkEager))
(= (c_log ($value))
   (if (isContinNumber $value)
       (if (<= $value 0)
           (mkCEvalError "LogNonPositive")
           (continCheckedNumber (catch (py-call (math.log $value)))))
       $value))

;; Classic rejects an infinite exponential and propagates NaN (interpreter.cc:179–186).
(= (continOperator c_exp) (mkContinOperator 1 mkEager))
(= (c_exp ($value))
   (if (isContinNumber $value)
       (if (isnan-math $value) $value (continCheckedNumber (catch (py-call (math.exp $value)))))
       $value))

;; Classic returns NaN for an infinite angle. Python raises an exception instead.
(= (continOperator c_sin) (mkContinOperator 1 mkEager))
(= (c_sin ($value))
   (if (isContinNumber $value)
       (if (isFiniteNumber $value) (py-call (math.sin $value)) (py-call (builtins.float "nan")))
       $value))

;; Check tree structure without evaluating inactive subtrees.
;; $tree -- Continuous candidate tree.
;; Returns: True if every node has a valid child list.
(= (isContinTreeWellFormed $tree)
   (case $tree
     (((mkTree (mkNode $op) $children)
       (areContinChildrenWellFormed $children))
      ($badTree False))))

;; Reject non-lists and skip subtree checks after the first invalid child.
;; $children -- Child trees to check.
;; Returns: True for an empty list or a list of well-formed trees.
(= (areContinChildrenWellFormed $children)
   (if (== (get-metatype $children) Expression)
       (foldl-atom $children True $valid $child
         (if $valid (isContinTreeWellFormed $child) False))
       False))

;; Accept unique symbol and string labels outside the operator vocabulary.
;; $labels -- Remaining input labels.
;; $seen -- Labels already accepted.
;; Returns: True if every label is valid and unique.
(= (areContinLabelsValid $labels $seen)
   (case $labels
     (
      (() True)
      ((cons $label $rest)
       (if (and (or (== (get-metatype $label) Symbol) (== (get-type $label) String))
                (and (not (isContinOperator $label))
                     (not (List.contains $label $seen))))
           (areContinLabelsValid $rest (cons $label $seen)) False))
      ($badLabels False))))

;; A raw table ends with the target. A prepared table already separates it.
(= (continInputLabels $data)
   (case $data
     (((mkContinData (mkITable $columns $labels) $targets $rows) $labels)
      ((mkITable $columns $labels)
       (if (and (isExpression $labels) (!= $labels ()))
           (List.takeN (- (size-atom $labels) 1) $labels)
           (mkCEvalError "InvalidTable")))
      ((mkCEvalError $reason) $data)
      ($bad (mkCEvalError "InvalidTable")))))
