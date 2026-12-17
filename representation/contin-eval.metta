;; Evaluate continuous trees and validate their input labels.
;; Tree operators: c_add and c_mul (variadic), c_div (binary), and
;; c_sin, c_log, and c_exp (unary).

(: CEvalResult Type)
(: mkCEvalOk (-> Number CEvalResult))

(: mkCEvalError (-> String CEvalResult))

;; isCEvalOk: $result is a tagged evaluation result. Returns True for
;; mkCEvalOk and False for mkCEvalError.
;; getCEvalValue: $result is a successful mkCEvalOk record. Returns its number.
;; getCEvalError: $result is a failed mkCEvalError record. Returns its reason.
;; Predicates and extractors

(= (isCEvalOk (mkCEvalOk $val))   True)
(= (isCEvalOk (mkCEvalError $err)) False)

(= (getCEvalValue (mkCEvalOk $val))   $val)
(= (getCEvalError (mkCEvalError $err)) $err)

;; continCheckedNumber: $value is the result of a numeric operation. Returns
;; mkCEvalOk with the unchanged value when finite, otherwise NonFinite error.
(= (continCheckedNumber $value)
   (if (isFiniteNumber $value) (mkCEvalOk $value) (mkCEvalError "NonFinite")))

;; Integer and floating-point zero compare equal by numeric order.
(= (isNumericZero $value) (and (<= $value 0) (>= $value 0)))

;; continLiteral: $value is an AST leaf value. Converts numeric values to
;; finite float evaluation results; returns NonNumeric for other types.

(= (continLiteral $value)
   (if (== (get-type $value) Number)
       (continCheckedNumber (catch (py-call (builtins.float $value))))
       (mkCEvalError "NonNumeric")))

(= (isContinOperator $op) (List.contains $op (c_add c_mul c_div c_sin c_log c_exp)))

;; Look up a feature in a list of (label value) pairs.
;; Quote a pair when its label is a live function head.

(= (continLookup $label $env)
   (case $env
     (
      (() (mkCEvalError "UnknownLabel"))
      ((cons ($key $value) $rest)
       (if (== $label $key) (continLiteral $value) (continLookup $label $rest)))
      ($badEnv (mkCEvalError "InvalidEnvironment")))))

;; Fold addition or multiplication in tree order. Stop multiplying at zero.

(= (continEvalFold $op $children $env $acc)
   (case $children
     (
      (() (mkCEvalOk $acc))
      ((cons $child $rest)
        (case (continEval $child $env)
         (
          ((mkCEvalError $reason) (mkCEvalError $reason))
          ((mkCEvalOk $value)
           (let $next (continCheckedNumber
                       (catch (if (== $op c_add) (+ $acc $value) (* $acc $value))))
             (case $next
               (
                ((mkCEvalError $failure) (mkCEvalError $failure))
                ((mkCEvalOk $result)
                 (if (and (== $op c_mul) (isNumericZero $result))
                     (mkCEvalOk $result)
                     (continEvalFold $op $rest $env $result))))))))))
      ($badChildren (mkCEvalError "InvalidTree")))))

;; continEvalUnary: $op is c_log, c_exp, or c_sin; $children is the operator's
;; child list and $env is the row environment. Returns the computed finite
;; mkCEvalOk value, a propagated child error, LogNonPositive/NonFinite, or
;; ArityMismatch when the list does not contain exactly one child.

(= (continEvalUnary $op $children $env)
   (case $children
     (
      (($child)
       (case (continEval $child $env)
         (
          ((mkCEvalError $reason) (mkCEvalError $reason))
          ((mkCEvalOk $value)
           (case $op
             (
              (c_log (if (<= $value 0) (mkCEvalError "LogNonPositive")
                         (continCheckedNumber (catch (py-call (math.log $value))))))
              (c_exp (continCheckedNumber (catch (py-call (math.exp $value)))))
              (c_sin (continCheckedNumber (catch (py-call (math.sin $value)))))))))))
      ($wrongArity (mkCEvalError "ArityMismatch")))))

;; continEvalDivision: $children is the numerator/denominator pair and $env is
;; the row environment. Returns their finite quotient, propagates evaluation
;; errors, or returns DivisionByZero / ArityMismatch. A zero numerator returns
;; zero without evaluating the denominator.

(= (continEvalDivision $children $env)
   (case $children
     (
      (($numerator $denominator)
       (case (continEval $numerator $env)
         (
          ((mkCEvalError $reason) (mkCEvalError $reason))
          ((mkCEvalOk $num)
           (if (isNumericZero $num) (mkCEvalOk $num)
               (case (continEval $denominator $env)
                 (
                  ((mkCEvalError $denError) (mkCEvalError $denError))
                  ((mkCEvalOk $den)
                   (if (isNumericZero $den) (mkCEvalError "DivisionByZero")
                       (continCheckedNumber (catch (/ $num $den))))))))))))
      ($wrongArity (mkCEvalError "ArityMismatch")))))

;; continEval: $tree is a continuous AST and $env is the input-row binding
;; list. Returns a tagged number or error. The reducer normalizes empty sums
;; and products before evaluation.

(= (continEval $tree $env)
   (case $tree
     (
      ((mkTree (mkNode $op) $children)
       (case $op
         ((c_add (if (== $children ())
                     (mkCEvalError "ArityMismatch")
                     (continEvalFold c_add $children $env 0.0)))
          (c_mul (if (== $children ())
                     (mkCEvalError "ArityMismatch")
                     (continEvalFold c_mul $children $env 1.0)))
          (c_div (continEvalDivision $children $env))
          (c_log (continEvalUnary c_log $children $env))
          (c_exp (continEvalUnary c_exp $children $env))
          (c_sin (continEvalUnary c_sin $children $env))
          ($leaf (if (== $children ())
                     (if (== (get-type $op) Number)
                         (continLiteral $op)
                         (continLookup $op $env))
                     (mkCEvalError "UnknownOperator"))))))
      ($malformed (mkCEvalError "InvalidTree")))))

;; continTreeWellFormed: $tree is a candidate AST. Returns True if it and all
;; descendants have valid tree structure; it does not evaluate labels,
;; arithmetic, or operator arity.
;; Structural validation prevents malformed dead subtrees breaking complexity.
;; It does not eagerly check their labels, numerical operations, or arities.

(= (continTreeWellFormed $tree)
   (case $tree
     (((mkTree (mkNode $op) $children)
       (continChildrenWellFormed $children))
      ($badTree False))))

;; continChildrenWellFormed: $children is a proper list of AST children.
;; Returns True only when every child subtree passes continTreeWellFormed.

(= (continChildrenWellFormed $children)
   (case $children
     (
      (() True)
      ((cons $child $rest) (if (continTreeWellFormed $child) (continChildrenWellFormed $rest) False))
      ($badChildren False))))

;; continListLength: $xs is expected to be a proper list. Returns its length,
;; or -1 for a value that is not a proper list.
(= (continListLength $xs)
   (case $xs
     (
      (() 0)
      ((cons $head $tail) (let $n (continListLength $tail) (if (< $n 0) -1 (+ 1 $n))))
      ($notAList -1))))

;; Accept unique symbol and string labels outside the operator vocabulary.
(= (continValidLabels $labels $seen)
   (case $labels
     (
      (() True)
      ((cons $label $rest)
       (if (and (or (== (get-metatype $label) Symbol) (== (get-type $label) String))
                (and (not (isContinOperator $label))
                     (not (List.contains $label $seen))))
           (continValidLabels $rest (cons $label $seen)) False))
      ($badLabels False))))
