!(import! &self ../../utilities/general-helpers)
!(import! &self ../../utilities/list-methods)
!(import! &self ../../utilities/tree)
!(import! &self ../cacheSpace)
!(import! &self ../fitness)
!(import! &self ../boolean-ops)
!(import! &self ../contin-ops)
!(import! &self ../contin-eval)

;; Use the same tree shape as a reconstructed numeric candidate.
(= (valueTree $value) (mkTree (mkNode $value) ()))
;; Keep operator names inside mkNode so live heads stay inert.
(= (opTree $op $children) (mkTree (mkNode $op) $children))
;; The same tree tests label lookup, constant broadcasting and nested arithmetic.
(= (linearTree)
   (opTree c_add ((opTree c_mul ((valueTree 2) (valueTree x))) (valueTree 1))))

;; Leaves have empty child lists. Reject malformed lists and invalid children at any depth.
!(assertEqual (isContinTreeWellFormed (valueTree x)) True)
!(assertEqual (isContinTreeWellFormed (linearTree)) True)
!(assertEqual (isContinTreeWellFormed (opTree c_add bad)) False)
!(assertEqual (isContinTreeWellFormed (opTree c_add (bad (valueTree 1)))) False)
!(assertEqual (isContinTreeWellFormed (opTree c_mul ((valueTree 0) (opTree c_add (bad))))) False)

;; Classic contin_eval skips later factors and denominators after a zero.
!(assertEqual (continEval (linearTree) ((x 3))) 7.0)
!(assertEqual (continEval (valueTree "x") (("x" 4))) 4.0)
!(assertEqual (continEval (valueTree x) ()) (mkCEvalError "UnknownLabel"))
!(assertEqual (continEval (valueTree x) (bad)) (mkCEvalError "InvalidEnvironment"))
!(assertEqual (continEval (valueTree x) ((x False))) (mkCEvalError "NonNumeric"))
!(assertEqual (continEval (opTree c_mul ((valueTree 2) (valueTree 0) (valueTree missing))) ()) 0.0)
!(assertEqual (continEval (opTree c_mul ((valueTree missing) (valueTree 0))) ()) (mkCEvalError "UnknownLabel"))
!(assertEqual (continEval (opTree c_div ((valueTree 0) (valueTree 0))) ()) 0.0)
!(assertEqual (continEval (opTree c_div ((valueTree 0) bad)) ()) 0.0)
!(assertEqual (continEval (opTree c_div ((valueTree 1) (valueTree 0))) ()) (mkCEvalError "DivisionByZero"))
!(assertEqual (continEval (opTree c_log ((valueTree 0))) ()) (mkCEvalError "LogNonPositive"))
!(assertEqual (continEval (opTree c_sin ((valueTree 0))) ()) 0.0)
!(assertEqual (continEval (opTree c_exp ((valueTree 0))) ()) 1.0)
!(assertEqual (continEval (opTree c_add ((valueTree 1) (valueTree 2) (valueTree 3))) ()) 6.0)
;; Classic starts the sum at positive zero (interpreter.cc:131–140).
!(assertEqual (continEval (opTree c_add ((valueTree -0.0))) ()) 0.0)
!(assertEqual (continEval (opTree c_add ((valueTree -0.0) (valueTree -0.0))) ()) 0.0)
;; Classic multiplies infinity by the last zero and returns NaN (interpreter.cc:144–154).
!(assertEqual
   (let $product (continEval (opTree c_mul ((valueTree 1e308) (valueTree 2) (valueTree 0))) ())
     (isnan-math $product))
   True)
!(assertEqual (continEval (opTree c_add ()) ()) (mkCEvalError "ArityMismatch"))
!(assertEqual (continEval (opTree c_sin ((valueTree 1) (valueTree 2))) ()) (mkCEvalError "ArityMismatch"))
!(assertEqual (continEval (opTree c_div ((valueTree x))) ()) (mkCEvalError "ArityMismatch"))
!(assertEqual (continEval (opTree mystery ((valueTree x))) ()) (mkCEvalError "UnknownOperator"))
!(assertEqual (continEval bad ()) (mkCEvalError "InvalidTree"))
!(assertEqual (continEval (opTree c_mul ((valueTree 1) bad)) ()) (mkCEvalError "InvalidTree"))
!(assertEqual (continEval (opTree c_add bad) ()) (mkCEvalError "InvalidTree"))

!(assertEqual (continEval (opTree c_div bad) ()) (mkCEvalError "ArityMismatch"))
!(assertEqual (continEval (opTree mystery bad) ()) (mkCEvalError "UnknownOperator"))
!(assertEqual (continEval (opTree c_add ((mkKnob (mkNullVex ()) k 0) (valueTree 1))) ())
              (mkCEvalError "InvalidTree"))
!(assertEqual (continEval (opTree c_log ((valueTree missing))) ()) (mkCEvalError "UnknownLabel"))
!(assertEqual (continEval (opTree c_div ((valueTree 1) (valueTree missing))) ()) (mkCEvalError "UnknownLabel"))
!(assertEqual (continEval (opTree c_add ((valueTree 0) (valueTree 2))) ()) 2.0)

;; Empty labels retain their operand positions. Only active rows report the lookup error.
!(assertEqual (continEval (opTree c_add ((valueTree ()) (valueTree 1))) ()) (mkCEvalError "UnknownLabel"))
!(assertEqual (continEval (valueTree ()) ()) (mkCEvalError "UnknownLabel"))
!(assertEqual (evalContinTable (opTree c_mul ((valueTree x) (valueTree ()))) (mkITable ((0 1)) (x)))
              (0.0 (mkCEvalError "UnknownLabel")))
!(assertEqual (evalContinTable (opTree c_div ((valueTree x) (valueTree ()))) (mkITable ((0 1)) (x)))
              (0.0 (mkCEvalError "UnknownLabel")))

;; A test operator with two eager operands distinguishes arity from evaluation order.
;; Returns: The rule for two inputs with no short-circuit condition.
(= (continOperator eagerDifference) (mkContinOperator 2 mkEager))

;; Subtract the right operand from the left to expose any reversal of the children.
;; $left -- First numeric input.
;; $right -- Second numeric input.
;; Returns: The signed difference for one row.
(= (eagerDifference ($left $right))
   (- $left $right))

!(assertEqual (evalContinTable (opTree eagerDifference ((valueTree x) (valueTree 3)))
                               (mkITable ((5 1)) (x)))
              (2.0 -2.0))
;; Check arity before looking up the missing label.
!(assertEqual (continEval (opTree eagerDifference ((valueTree missing))) ())
              (mkCEvalError "ArityMismatch"))
!(assertEqual (continEval (opTree eagerDifference ()) ())
              (mkCEvalError "ArityMismatch"))

;; Direct operator calls must preserve the first failed operand, just like column evaluation.
!(assertEqual (c_add ((mkCEvalError "UnknownLabel") 2.0)) (mkCEvalError "UnknownLabel"))
!(assertEqual (c_mul ((mkCEvalError "NonNumeric") (mkCEvalError "UnknownLabel"))) (mkCEvalError "NonNumeric"))
!(assertEqual (c_div ((mkCEvalError "NonFinite") 0.0)) (mkCEvalError "NonFinite"))
!(assertEqual (c_sin ((mkCEvalError "UnknownLabel"))) (mkCEvalError "UnknownLabel"))
