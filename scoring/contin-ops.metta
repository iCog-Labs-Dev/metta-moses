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

;; Add operands from left to right. Quote live operator heads until combineNode dispatches them.
;; Returns: A fold from zero that stops on error.
(= (continOperator c_add) (mkContinOperator oneOrMore (mkFold (mkCEvalOk 0.0) isCEvalOk)))

;; Add the next summand and check for overflow.
;; $acc -- Running sum.
;; $value -- Next summand.
;; Returns: The checked sum.
(= (c_add ((mkCEvalOk $acc) (mkCEvalOk $value))) (continCheckedNumber (catch (+ $acc $value))))

;; Pass a failed summand back to the caller.
;; $acc -- Running sum.
;; $reason -- Error from the operand.
;; Returns: The original mkCEvalError.
(= (c_add ((mkCEvalOk $acc) (mkCEvalError $reason))) (mkCEvalError $reason))

;; Multiply operands from left to right.
;; Returns: A fold from one that stops on zero or error.
(= (continOperator c_mul) (mkContinOperator oneOrMore (mkFold (mkCEvalOk 1.0) isNonZeroResult)))

;; Check the product before reading another factor.
;; $acc -- Running product.
;; $value -- Next factor.
;; Returns: The checked product.
(= (c_mul ((mkCEvalOk $acc) (mkCEvalOk $value))) (continCheckedNumber (catch (* $acc $value))))

;; Propagate a failed factor before considering any later zeros.
;; $acc -- Running product.
;; $reason -- Error from the operand.
;; Returns: The original mkCEvalError.
(= (c_mul ((mkCEvalOk $acc) (mkCEvalError $reason))) (mkCEvalError $reason))

;; Evaluate the numerator first.
;; Returns: A two-operand fold that skips the denominator on zero or error.
(= (continOperator c_div) (mkContinOperator 2 (mkFoldFirst isNonZeroResult)))

;; Report division by zero for a nonzero numerator.
;; $num -- Nonzero numerator.
;; $den -- Denominator.
;; Returns: The checked quotient or a DivisionByZero or NonFinite error.
(= (c_div ((mkCEvalOk $num) (mkCEvalOk $den)))
   (if (isNumericZero $den) (mkCEvalError "DivisionByZero")
       (continCheckedNumber (catch (/ $num $den)))))

;; Preserve an error from the denominator.
;; $num -- Nonzero numerator.
;; $reason -- Error from the operand.
;; Returns: The original mkCEvalError.
(= (c_div ((mkCEvalOk $num) (mkCEvalError $reason))) (mkCEvalError $reason))

;; Evaluate the argument before taking its logarithm.
;; Returns: An eager unary rule.
(= (continOperator c_log) (mkContinOperator 1 mkEager))

;; Compute the natural logarithm for positive values.
;; $value -- Logarithm argument.
;; Returns: The checked logarithm or a LogNonPositive error.
(= (c_log ((mkCEvalOk $value)))
   (if (<= $value 0) (mkCEvalError "LogNonPositive")
       (continCheckedNumber (catch (py-call (math.log $value))))))

;; Preserve an argument error before checking the logarithm domain.
;; $reason -- Error from the operand.
;; Returns: The original mkCEvalError.
(= (c_log ((mkCEvalError $reason))) (mkCEvalError $reason))

;; Evaluate the exponent before computing the exponential.
;; Returns: An eager unary rule.
(= (continOperator c_exp) (mkContinOperator 1 mkEager))

;; Check that the exponential is finite.
;; $value -- Exponent.
;; Returns: The checked exponential or a NonFinite error.
(= (c_exp ((mkCEvalOk $value))) (continCheckedNumber (catch (py-call (math.exp $value)))))

;; Propagate an argument error without calling the exponential.
;; $reason -- Error from the operand.
;; Returns: The original mkCEvalError.
(= (c_exp ((mkCEvalError $reason))) (mkCEvalError $reason))

;; Evaluate the angle before computing its sine.
;; Returns: An eager unary rule.
(= (continOperator c_sin) (mkContinOperator 1 mkEager))

;; Check the sine result before returning it.
;; $value -- Angle in radians.
;; Returns: The checked sine.
(= (c_sin ((mkCEvalOk $value))) (continCheckedNumber (catch (py-call (math.sin $value)))))

;; Propagate an argument error without calling sine.
;; $reason -- Error from the operand.
;; Returns: The original mkCEvalError.
(= (c_sin ((mkCEvalError $reason))) (mkCEvalError $reason))
