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

;; Classic keeps IEEE overflow in sums and products (interpreter.cc:131–154).
;; Python arithmetic preserves infinity where PeTTa's native arithmetic throws.
;; $sum -- Running sum.
;; $value -- Next summand.
;; Returns: The sum, including infinity or NaN.
(= (continArithmetic c_add ($sum $value)) (py-call (operator.add $sum $value)))

;; Multiply by the next factor.
;; $product -- Running product.
;; $value -- Next factor.
;; Returns: The product, including infinity or NaN.
(= (continArithmetic c_mul ($product $value)) (py-call (operator.mul $product $value)))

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
;; Returns: The exponential or a NonFinite error on overflow.
(= (continArithmetic c_exp ($value))
   (if (isnan-math $value) $value (continCheckedNumber (py-call (math.exp $value)))))

;; Return NaN for an infinite angle as in classic. Python's math.sin raises an exception there.
;; $value -- Angle in radians.
;; Returns: The sine, including NaN for a nonfinite angle.
(= (continArithmetic c_sin ($value))
   (if (isFiniteNumber $value) (py-call (math.sin $value)) (py-call (builtins.float "nan"))))

;; Preserve the first operand error. Each operator decides which nonfinite results it accepts.
;; $op -- Arithmetic operator for this row.
;; $args -- operands in evaluation order.
;; Returns: The operator's result or a NonFinite error for an arithmetic exception.
(= (applyContin $op $args)
   (if (once (is-member (mkCEvalError $reason) $args))
       (mkCEvalError $reason)
       (let $result (catch (continArithmetic $op $args))
         (if (or (isContinNumber $result) (== (get-type $result) CEvalError))
             $result
             (mkCEvalError "NonFinite")))))

;; Add operands from left to right.
;; Returns: A fold from the first summand that stops on error.
(= (continOperator c_add) (mkContinOperator oneOrMore (mkFoldFirst isContinNumber)))

;; Add one summand to the row's total.
;; $args -- Running sum and next summand.
;; Returns: The sum or a row error.
(= (c_add $args) (applyContin c_add $args))

;; Multiply operands from left to right.
;; Returns: A fold from the first factor that stops on zero or error.
(= (continOperator c_mul) (mkContinOperator oneOrMore (mkFoldFirst isNonZeroResult)))

;; Apply one factor to the row's product.
;; $args -- Running product and next factor.
;; Returns: The product or a row error.
(= (c_mul $args) (applyContin c_mul $args))

;; Evaluate the numerator first.
;; Returns: A two-operand fold that skips the denominator on zero or error.
(= (continOperator c_div) (mkContinOperator 2 (mkFoldFirst isNonZeroResult)))

;; Divide the operands of an active row.
;; $args -- Nonzero numerator and denominator.
;; Returns: The checked quotient or a row error.
(= (c_div $args) (applyContin c_div $args))

;; Evaluate the argument before taking its logarithm.
;; Returns: An eager unary rule.
(= (continOperator c_log) (mkContinOperator 1 mkEager))

;; Evaluate the logarithm for one row.
;; $args -- A single argument.
;; Returns: The checked logarithm or a row error.
(= (c_log $args) (applyContin c_log $args))

;; Evaluate the exponent before computing the exponential.
;; Returns: An eager unary rule.
(= (continOperator c_exp) (mkContinOperator 1 mkEager))

;; Evaluate the exponential for one row.
;; $args -- A single exponent.
;; Returns: The checked exponential or a row error.
(= (c_exp $args) (applyContin c_exp $args))

;; Evaluate the angle before computing its sine.
;; Returns: An eager unary rule.
(= (continOperator c_sin) (mkContinOperator 1 mkEager))

;; Evaluate the sine for one row.
;; $args -- A single angle in radians.
;; Returns: The sine or a row error.
(= (c_sin $args) (applyContin c_sin $args))
