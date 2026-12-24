(: CEvalResult Type)
(: mkCEvalOk (-> Number CEvalResult))

(: mkCEvalError (-> String CEvalResult))

;; Check whether evaluation produced a number.
;; $val -- Number stored in mkCEvalOk.
;; Returns: True.
(= (isCEvalOk (mkCEvalOk $val))   True)

;; Treat a tagged evaluation error as a failed result.
;; $err -- Reason stored in mkCEvalError.
;; Returns: False.
(= (isCEvalOk (mkCEvalError $err)) False)

;; Extract the numeric value from a successful evaluation.
;; $val -- Number stored in mkCEvalOk.
;; Returns: The unwrapped number.
(= (getCEvalValue (mkCEvalOk $val))   $val)

;; Extract the reason for a failed evaluation.
;; $err -- Reason stored in mkCEvalError.
;; Returns: The error message.
(= (getCEvalError (mkCEvalError $err)) $err)

;; Accept a finite result or report NonFinite.
;; $value -- Result of a numeric operation.
;; Returns: mkCEvalOk for a finite value, otherwise a NonFinite error.
(= (continCheckedNumber $value)
   (if (isFiniteNumber $value) (mkCEvalOk $value) (mkCEvalError "NonFinite")))

;; Integer and floating-point zero compare equal by numeric order.
;; $value -- Number to test.
;; Returns: True for either form of zero, otherwise False.
(= (isNumericZero $value) (and (<= $value 0) (>= $value 0)))

;; Convert a numeric leaf to a finite floating-point value.
;; $value -- Raw constant or input cell.
;; Returns: A tagged float or a NonNumeric or NonFinite error.
(= (continLiteral $value)
   (if (== (get-type $value) Number)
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

;; A zero product or numerator skips the next operand. A failed row keeps its first error.
;; $reason -- Error from the operand.
;; Returns: False, which stops evaluation of this row.
(= (isNonZeroResult (mkCEvalError $reason)) False)

;; Skip the next factor or denominator when the value is zero.
;; $value -- Number to test.
;; Returns: True if this row needs the next operand.
(= (isNonZeroResult (mkCEvalOk $value)) (not (isNumericZero $value)))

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

;; Classic keeps IEEE overflow in sums and products (interpreter.cc:131–154).
;; Python arithmetic preserves infinity where PeTTa's native arithmetic throws.
;; $sum -- Running sum.
;; $value -- Next summand.
;; Returns: The tagged sum, including infinity or NaN.
(= (continArithmetic c_add ($sum $value)) (mkCEvalOk (py-call (operator.add $sum $value))))

;; Multiply by the next factor.
;; $product -- Running product.
;; $value -- Next factor.
;; Returns: The tagged product, including infinity or NaN.
(= (continArithmetic c_mul ($product $value)) (mkCEvalOk (py-call (operator.mul $product $value))))

;; Divide after evalFold has excluded rows with zero numerators.
;; $num -- Nonzero numerator.
;; $den -- Denominator.
;; Returns: A finite quotient or a DivisionByZero or NonFinite error.
(= (continArithmetic c_div ($num $den))
   (if (isNumericZero $den) (mkCEvalError "DivisionByZero") (continCheckedNumber (/ $num $den))))

;; Compute the natural logarithm.
;; $value -- Logarithm argument.
;; Returns: A finite logarithm or a LogNonPositive or NonFinite error.
(= (continArithmetic c_log ($value))
   (if (<= $value 0) (mkCEvalError "LogNonPositive") (continCheckedNumber (py-call (math.log $value)))))

;; Classic rejects an infinite exponential and propagates NaN (interpreter.cc:179–186).
;; $value -- Exponent.
;; Returns: The tagged exponential or a NonFinite error on overflow.
(= (continArithmetic c_exp ($value))
   (if (isnan-math $value) (mkCEvalOk $value) (continCheckedNumber (py-call (math.exp $value)))))

;; Return NaN for an infinite angle as in classic. Python's math.sin raises an exception there.
;; $value -- Angle in radians.
;; Returns: The tagged sine, including NaN for a nonfinite angle.
(= (continArithmetic c_sin ($value))
   (mkCEvalOk (if (isFiniteNumber $value) (py-call (math.sin $value)) (py-call (builtins.float "nan")))))

;; Preserve the first operand error. Each operator decides which nonfinite results it accepts.
;; $op -- Arithmetic operator for this row.
;; $args -- Tagged operands in evaluation order.
;; Returns: The operator's tagged result or a NonFinite error for an arithmetic exception.
(= (applyContin $op $args)
   (if (once (is-member (mkCEvalError $reason) $args))
       (mkCEvalError $reason)
       (let* (($values (map-atom $args $arg (getCEvalValue $arg)))
              ($result (catch (continArithmetic $op $values))))
         (if (== (get-type $result) CEvalResult) $result (mkCEvalError "NonFinite")))))

;; Add operands from left to right.
;; Returns: A fold from zero that stops on error.
(= (continOperator c_add) (mkContinOperator oneOrMore (mkFold (mkCEvalOk 0.0) isCEvalOk)))

;; Add one summand to the row's total.
;; $args -- Running sum and next summand as tagged results.
;; Returns: The tagged sum or a row error.
(= (c_add $args) (applyContin c_add $args))

;; Multiply operands from left to right.
;; Returns: A fold from one that stops on zero or error.
(= (continOperator c_mul) (mkContinOperator oneOrMore (mkFold (mkCEvalOk 1.0) isNonZeroResult)))

;; Apply one factor to the row's product.
;; $args -- Running product and next factor as tagged results.
;; Returns: The tagged product or a row error.
(= (c_mul $args) (applyContin c_mul $args))

;; Evaluate the numerator first.
;; Returns: A two-operand fold that skips the denominator on zero or error.
(= (continOperator c_div) (mkContinOperator 2 (mkFoldFirst isNonZeroResult)))

;; Divide the operands of an active row.
;; $args -- Nonzero numerator and denominator as tagged results.
;; Returns: The checked quotient or a row error.
(= (c_div $args) (applyContin c_div $args))

;; Evaluate the argument before taking its logarithm.
;; Returns: An eager unary rule.
(= (continOperator c_log) (mkContinOperator 1 mkEager))

;; Evaluate the logarithm for one row.
;; $args -- A single tagged argument.
;; Returns: The checked logarithm or a row error.
(= (c_log $args) (applyContin c_log $args))

;; Evaluate the exponent before computing the exponential.
;; Returns: An eager unary rule.
(= (continOperator c_exp) (mkContinOperator 1 mkEager))

;; Evaluate the exponential for one row.
;; $args -- A single tagged exponent.
;; Returns: The checked exponential or a row error.
(= (c_exp $args) (applyContin c_exp $args))

;; Evaluate the angle before computing its sine.
;; Returns: An eager unary rule.
(= (continOperator c_sin) (mkContinOperator 1 mkEager))

;; Evaluate the sine for one row.
;; $args -- A single tagged angle in radians.
;; Returns: The tagged sine or a row error.
(= (c_sin $args) (applyContin c_sin $args))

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
