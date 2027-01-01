!(import! &self ../../../deme/demeSpaceName.py)
!(import! &self ../../../moses-imports)
!(import! &self ../../../representation/tests/contin-test-helpers)

;; Quote input and expected expressions so live operator heads stay inert.
;; Expected forms follow the basic pass sequence in C++ contin_reduction.cc.
(= (arithmeticTestTree $expr)
   (if (isExpression $expr)
       (let (cons $operator $children) $expr
         (mkTree (mkNode $operator) (map-atom $children $child (arithmeticTestTree $child))))
       (continLeafTree $expr)))

(= (arithmeticTestReduce $expr)
   (continReduce (arithmeticTestTree $expr) (x y z w)))

;; MeTTa deliberately returns infinity instead of the C++ classification code 1.
!(assertEqual (arithmeticTestReduce (quote (c_div x 0))) (continLeafTree (py-call (float inf))))
!(assertEqual (arithmeticTestReduce (quote (c_div x (c_mul 0 y)))) (continLeafTree (py-call (float inf))))
!(assertEqual (arithmeticTestReduce (quote (c_div x (c_mul y 0)))) (continLeafTree (py-call (float inf))))
!(assertEqual (reduceContinTree (arithmeticTestTree (quote (c_div x (c_mul y 0)))))
              (continLeafTree (py-call (float inf))))

;; Measured with MOSES f88ccd327, CogUtil f8c209b49. The local rule preserves operand order.
!(assertEqual (reduceInvertConstant (mkTree (mkNode c_div) ((continLeafTree x) (arithmeticTestTree (quote (c_mul z 2 y 0.5))))))
              (arithmeticTestTree (quote (c_div x (c_mul z y)))))
!(assertEqual (reduceInvertConstant (mkTree (mkNode c_div) ((continLeafTree x) (arithmeticTestTree (quote (c_mul 2 0.5))))))
              (arithmeticTestTree (quote (c_div x 1.0))))
!(assertEqual (reduceInvertConstant (mkTree (mkNode c_div) ((continLeafTree x) (arithmeticTestTree (quote (c_mul y 2 0.5))))))
              (arithmeticTestTree (quote (c_div x (c_mul y)))))
!(assertEqual (reduceInvertConstant (mkTree (mkNode c_div) ((continLeafTree x) (arithmeticTestTree (quote (c_mul 2 4))))))
              (arithmeticTestTree (quote (c_mul x 0.125))))
!(assertEqual (reduceInvertConstant (mkTree (mkNode c_div) ((continLeafTree x) (continLeafTree (py-call (float inf))))))
              (arithmeticTestTree (quote (c_mul x 0.0))))
!(assertEqual (reduceInvertConstant (mkTree (mkNode c_div) ((continLeafTree x) (arithmeticTestTree (quote (c_mul y 1e308 1e308))))))
              (arithmeticTestTree (quote (c_mul (c_div x y) 0.0))))

;; Classic contin_reduce at effort 2 also reorders factors and removes identities.
!(assertEqual (arithmeticTestReduce (quote (c_div x (c_mul z 2 y 0.5))))
              (arithmeticTestTree (quote (c_div x (c_mul y z)))))
!(assertEqual (arithmeticTestReduce (quote (c_div x (c_mul y 2 0.5))))
              (arithmeticTestTree (quote (c_div x y))))
!(assertEqual (arithmeticTestReduce (quote (c_div x (c_mul 2 0.5)))) (continLeafTree x))
!(assertEqual (arithmeticTestReduce (quote (c_div x (c_mul 2 y 4))))
              (arithmeticTestTree (quote (c_div (c_mul 0.125 x) y))))
;; The constant product overflows. The reciprocal is zero in reduceInvertConstant.
!(assertEqual (arithmeticTestReduce (quote (c_div x (c_mul 1e308 1e308 y)))) (continLeafTree 0.0))

;; Classic eval_constants retains signed overflow leaves before the next identity pass.
!(assertEqual (arithmeticTestReduce (quote (c_add 1e308 1e308))) (continLeafTree (py-call (float inf))))
!(assertEqual (arithmeticTestReduce (quote (c_mul 1e308 -1e308))) (continLeafTree (py-call (float -inf))))
!(assertEqual (arithmeticTestReduce (quote (c_div -1 0))) (continLeafTree (py-call (float -inf))))
!(assertEqual (arithmeticTestReduce (quote (c_div 1e308 1e-308))) (continLeafTree (py-call (float inf))))
!(assertEqual (arithmeticTestReduce (quote (c_log 0))) (continLeafTree (py-call (float -inf))))
!(assertEqual (arithmeticTestReduce (quote (c_exp 1000))) (continLeafTree (py-call (float inf))))
!(assertEqual (arithmeticTestReduce (quote (c_log (c_div 0 x)))) (continLeafTree (py-call (float -inf))))
!(assertEqual (arithmeticTestReduce (quote (c_add 1e308 1e308 x))) (continLeafTree (py-call (float inf))))
!(assertEqual (arithmeticTestReduce (quote (c_mul 1e308 1e308 x))) (arithmeticTestTree (quote (c_mul 1e308 1e308 x))))
!(assertEqual (arithmeticTestReduce (quote (c_mul (c_exp 1000) x))) (mkTree (mkNode c_mul) ((continLeafTree (py-call (float inf))) (continLeafTree x))))

;; Use numeric results for overflow. Opposite infinities sum to NaN.
!(assertEqual (arithmeticTestReduce (quote (c_add 2 (c_exp 1000)))) (continLeafTree (py-call (float inf))))
!(assertEqual (arithmeticTestReduce (quote (c_mul 2 (c_exp 1000)))) (continLeafTree (py-call (float inf))))
!(assertEqual (arithmeticTestReduce (quote (c_add (c_exp 1000) 2))) (continLeafTree (py-call (float inf))))
!(assertEqual (arithmeticTestReduce (quote (c_mul 2 (c_log 0)))) (continLeafTree (py-call (float -inf))))
!(assertEqual (isnan-math (leafValue (arithmeticTestReduce (quote (c_add (c_exp 1000) (c_log 0)))))) True)
!(assertEqual (isnan-math (leafValue (arithmeticTestReduce (quote (c_add (c_log 0) (c_exp 1000)))))) True)

;; Preserve nonfinite results instead of the FP_NAN and FP_INFINITE codes in classic f88ccd327.
!(assertEqual (arithmeticTestReduce (quote (c_add x (c_exp 1000)))) (continLeafTree (py-call (float inf))))
!(assertEqual (arithmeticTestReduce (quote (c_mul x (c_exp 1000)))) (mkTree (mkNode c_mul) ((continLeafTree x) (continLeafTree (py-call (float inf))))))
!(assertEqual (arithmeticTestReduce (quote (c_add x 2 (c_exp 1000)))) (continLeafTree (py-call (float inf))))
!(assertEqual (arithmeticTestReduce (quote (c_mul x 2 (c_exp 1000)))) (mkTree (mkNode c_mul) ((continLeafTree x) (continLeafTree 2) (continLeafTree (py-call (float inf))))))

;; Multiplication stops at zero only if it precedes the nonfinite factor.
!(assertEqual (isnan-math (leafValue (reduceTimesOneZero (mkTree (mkNode c_mul) ((continLeafTree (py-call (float nan))) (continLeafTree 0)))))) True)
!(assertEqual (reduceTimesOneZero (mkTree (mkNode c_mul) ((continLeafTree 0) (continLeafTree (py-call (float nan)))))) (continLeafTree 0.0))
!(assertEqual (isnan-math (leafValue (reduceSin (mkTree (mkNode c_sin) ((continLeafTree (py-call (float inf)))))))) True)
!(assertEqual (reduceLogDivTimes (mkTree (mkNode c_log) ((arithmeticTestTree (quote (c_div 0 x)))))) (continLeafTree (py-call (float -inf))))

;; Classic keeps the zero scale and the trailing -1 until later passes (contin_rules.cc:805-819).
!(assertEqual (reduceLogDivTimes (mkTree (mkNode c_log) ((mkTree (mkNode c_div) ((continLeafTree (py-call (float inf))) (continLeafTree x))))))
              (arithmeticTestTree (quote (c_mul (c_log (c_mul 0.0 x)) -1.0))))

;; An infinite addend keeps its sign. NaN propagates through sums and products.
!(assertEqual (reducePlusZero (mkTree (mkNode c_add) ((continLeafTree x) (continLeafTree (py-call (float inf)))))) (continLeafTree (py-call (float inf))))

!(assertEqual (isnan-math (leafValue (reducePlusZero
                (mkTree (mkNode c_add) ((continLeafTree x) (continLeafTree (py-call (float nan)))))))) True)
!(assertEqual (isnan-math (leafValue (reduceTimesOneZero
                (mkTree (mkNode c_mul) ((continLeafTree x) (continLeafTree (py-call (float nan)))))))) True)
!(assertEqual (arithmeticTestReduce (quote (c_add x (c_log 0)))) (continLeafTree (py-call (float -inf))))
!(assertEqual (arithmeticTestReduce (quote (c_mul -2 (c_exp 1000)))) (continLeafTree (py-call (float -inf))))
;; A nonfinite input to sine produces NaN, including after constant folding.
!(assertEqual (isnan-math (leafValue (arithmeticTestReduce (quote (c_sin (c_exp 1000)))))) True)
;; Scoring rejects a nonfinite leaf as a prediction.
!(assertEqual (continEval (cleanContinTree (arithmeticTestTree (quote (c_add x (c_exp 1000)))) (x)) ((x 3)))
              (mkCEvalError "NonFinite"))
;; A zero input can skip overflow on its right. A nonfinite leaf on its left fails first.
!(assertEqual (continEval (arithmeticTestReduce (quote (c_mul x (c_exp 1000)))) ((x 0))) 0.0)
!(assertEqual (continEval (arithmeticTestReduce (quote (c_mul (c_exp 1000) x))) ((x 0)))
              (mkCEvalError "NonFinite"))
!(assertEqual (continReduce
                (mkTree (mkNode c_div) ((continLeafTree x) (continLeafTree (py-call (float inf))))) (x))
              (continLeafTree 0.0))
!(assertEqual (arithmeticTestReduce (quote (c_div 1 (c_exp 1000)))) (continLeafTree (py-call (float inf))))
!(assertEqual (isnan-math (leafValue (arithmeticTestReduce (quote (c_sin (c_add 1e308 1e308 x)))))) True)
!(assertEqual (arithmeticTestReduce (quote (c_div 0 0))) (continLeafTree 0.0))
!(assertEqual (arithmeticTestReduce (quote (c_div 1 0))) (continLeafTree (py-call (float inf))))

;; Local simplification uses constant inversion. Scoring preserves a symbolic dividend over zero.
!(assertEqual (reduceContinTree (arithmeticTestTree (quote (c_add x 0))))
              (arithmeticTestTree x))
!(assertEqual (reduceContinTree (arithmeticTestTree (quote (c_add 1 2))))
              (continLeafTree 3.0))
!(assertEqual (reduceContinTree (arithmeticTestTree (quote (c_div x 3))))
              (arithmeticTestTree (quote (c_mul 0.3333333333333333 x))))
!(assertEqual (reduceContinTree (arithmeticTestTree (quote (c_div x 0))))
              (continLeafTree (py-call (float inf))))
!(assertEqual (reduceContinTree (arithmeticTestTree (quote (c_div 0 0))))
              (continLeafTree 0.0))
!(assertEqual (reduceContinTree (arithmeticTestTree (quote (c_div x (c_mul 2 y)))))
              (arithmeticTestTree (quote (c_mul (c_div x y) 0.5))))
!(assertEqual (reduceContinTree (arithmeticTestTree (quote (c_div x (c_mul 2 3 y)))))
              (arithmeticTestTree (quote (c_mul (c_div x y) 0.16666666666666666))))
;; Classic reduce_invert_constant keeps symbolic factors in their original order.
!(assertEqual (reduceContinTree (arithmeticTestTree (quote (c_div x (c_mul z 2 y 4)))))
              (arithmeticTestTree (quote (c_mul (c_div x (c_mul z y)) 0.125))))
!(assertEqual (reduceContinTree (arithmeticTestTree (quote (c_div x (c_mul 0 y)))))
              (continLeafTree (py-call (float inf))))

!(assertEqual (arithmeticTestReduce (quote (c_add))) (continLeafTree 0.0))
!(assertEqual (arithmeticTestReduce (quote (c_mul))) (continLeafTree 1.0))
!(assertEqual (arithmeticTestReduce (quote (c_add 0 x 0))) (continLeafTree x))
!(assertEqual (arithmeticTestReduce (quote (c_mul 1 y 1))) (continLeafTree y))
!(assertEqual (arithmeticTestReduce (quote (c_mul (c_log -1) x 0))) (continLeafTree 0.0))
!(assertEqual (arithmeticTestReduce (quote (c_mul (c_add 1 -1) x))) (continLeafTree 0.0))
!(assertEqual (arithmeticTestReduce (quote (c_add w (c_add z (c_add y x)))))
              (arithmeticTestTree (quote (c_add x y z w))))
!(assertEqual (arithmeticTestReduce (quote (c_mul w (c_mul z (c_mul y x)))))
              (arithmeticTestTree (quote (c_mul x y z w))))
!(assertEqual (arithmeticTestReduce (quote (c_add x 1 y 2))) (arithmeticTestTree (quote (c_add 3.0 x y))))
!(assertEqual (arithmeticTestReduce (quote (c_mul x 2 y 3))) (arithmeticTestTree (quote (c_mul 6.0 x y))))
;; CogUtil partitions with swaps, so the constants fold in order (-1e16 1e16 1).
!(assertEqual (arithmeticTestReduce (quote (c_add x 1e16 y 1 z -1e16)))
              (arithmeticTestTree (quote (c_add 1.0 x y z))))
!(assertEqual (arithmeticTestReduce (quote (c_add (c_sin y) z (c_mul 2 y) (c_sin x) (c_exp x) (c_div y x))))
              (arithmeticTestTree (quote (c_add (c_mul 2 y) (c_div y x) (c_exp x) (c_sin x) (c_sin y) z))))
!(assertEqual (arithmeticTestReduce (quote (c_add y x x)))
              (arithmeticTestTree (quote (c_add x x y))))
!(assertEqual (continReduce (arithmeticTestTree (quote (c_add x y))) (y x))
              (arithmeticTestTree (quote (c_add y x))))
!(assertEqual (continReduce malformed ()) (mkCEvalError "InvalidMaterializedTree"))
!(assertEqual (continReduce (continLeafTree 1) (x x)) (mkCEvalError "InvalidContinLabels"))

;; Folding the numeric factors yields an identity. Another pass collapses its product.
!(assertEqual (arithmeticTestReduce (quote (c_add x (c_mul 0.5 2 y)))) (arithmeticTestTree (quote (c_add x y))))
!(assertEqual (arithmeticTestReduce (quote (c_mul 1e308 1e308 0))) (continLeafTree 0.0))
;; The shared evaluator reports NonFinite for the overflow leaf.
!(assertEqual (continEval (arithmeticTestReduce (quote (c_add 1e308 1e308))) ()) (mkCEvalError "NonFinite"))

;; Classic reduce_factorize, reduce_distribute, and ignore_size_increase.
!(assertEqual (arithmeticTestReduce (quote (c_add (c_mul x y) (c_mul x z))))
              (arithmeticTestTree (quote (c_mul (c_add y z) x))))
!(assertEqual (arithmeticTestReduce (quote (c_add x (c_mul x y) x)))
              (arithmeticTestTree (quote (c_mul (c_add 2.0 y) x))))
!(assertEqual (arithmeticTestReduce (quote (c_add (c_mul x x y) z)))
              (arithmeticTestTree (quote (c_add (c_mul x x y) z))))
!(assertEqual (arithmeticTestReduce (quote (c_add (c_mul 2 x) (c_mul 2 y) z)))
              (arithmeticTestTree (quote (c_add (c_mul 2 (c_add x y)) z))))
;; Equal-size factoring is rolled back by ignore_size_increase.
!(assertEqual (arithmeticTestReduce (quote (c_add x x))) (arithmeticTestTree (quote (c_add x x))))
;; Distributing -1 exposes constants and leaves a smaller tree.
!(assertEqual (arithmeticTestReduce (quote (c_mul -1 (c_add (c_mul -1 (c_add 1 x y)) 1))))
              (arithmeticTestTree (quote (c_add x y))))
;; A trial that only expands the tree is rejected.
!(assertEqual (arithmeticTestReduce (quote (c_mul x (c_add y z))))
              (arithmeticTestTree (quote (c_mul (c_add y z) x))))
;; Standalone and repeated product factors keep their multiplicity.
!(assertEqual (arithmeticTestReduce (quote (c_add (c_mul x x y) (c_mul x z))))
              (arithmeticTestTree (quote (c_mul (c_add (c_mul x y) z) x))))

;; Tied savings retain the factor that first reached the score during traversal.
!(assertEqual (arithmeticTestReduce (quote (c_add (c_mul x y) (c_mul x z) (c_mul y w))))
              (arithmeticTestTree (quote (c_add (c_mul (c_add y z) x) (c_mul y w)))))
;; The classic factor scan stops at a standalone 1 even when a match follows it.
!(assertEqual (reduceFactorize (x y z w) (mkTree (mkNode c_add) (map-atom (quote ((c_mul x y) (c_mul x z) 1 (c_mul x w))) $term
                                     (arithmeticTestTree $term))))
              (arithmeticTestTree (quote (c_add 1 (c_mul x w) (c_mul x (c_add (c_mul y) (c_mul z)))))))


;; Undeclared labels once shared the ordering key -1 and merged a*x+b*y into a*(x+y).
!(assertEqual (arithmeticTestReduce (quote (c_add (c_mul a x) (c_mul b y))))
              (mkCEvalError "InvalidContinLabels"))

;; Classic inversion, fraction cancellation and product rules (contin_rules.cc:503-702).
!(assertEqual (arithmeticTestReduce (quote (c_div x 2)))
              (arithmeticTestTree (quote (c_mul 0.5 x))))
!(assertEqual (arithmeticTestReduce (quote (c_div (c_mul x y) x)))
              (continLeafTree y))
!(assertEqual (arithmeticTestReduce (quote (c_div (c_mul x x y) (c_mul x z))))
              (arithmeticTestTree (quote (c_div (c_mul x y) z))))
!(assertEqual (arithmeticTestReduce (quote (c_div (c_div x y) z)))
              (arithmeticTestTree (quote (c_div x (c_mul y z)))))
!(assertEqual (arithmeticTestReduce (quote (c_div x (c_div y z))))
              (arithmeticTestTree (quote (c_div (c_mul x z) y))))
!(assertEqual (arithmeticTestReduce (quote (c_mul x (c_div y z))))
              (arithmeticTestTree (quote (c_div (c_mul x y) z))))

;; Common denominator extraction (contin_rules.cc:97-274).
!(assertEqual (arithmeticTestReduce (quote (c_add (c_div x z) (c_div y z))))
              (arithmeticTestTree (quote (c_div (c_add x y) z))))
!(assertEqual (arithmeticTestReduce (quote (c_add (c_div x (c_mul w z)) (c_div y (c_mul w z)))))
              (arithmeticTestTree (quote (c_div (c_add x y) (c_mul z w)))))

;; Measured with classic MOSES f88ccd327 and CogUtil f8c209b49 on Ubuntu. Full reduction uses effort 2.
;; The numerator pass leaves the original divisor on each residual product.
!(assertEqual (reduceFactorize (x y z w u v) (arithmeticTestTree (quote (c_add (c_div (c_mul x y) z) (c_div (c_mul x w) u)))))
              (arithmeticTestTree (quote (c_add (c_mul x (c_add (c_div (c_mul y) z) (c_div (c_mul w) u)))))))
!(assertEqual (reduceFactorize (x y z w u v) (arithmeticTestTree (quote (c_add (c_div x y) (c_div x z)))))
              (arithmeticTestTree (quote (c_add (c_mul x (c_add (c_div 1.0 y) (c_div 1.0 z)))))))
!(assertEqual (reduceFactorize (x y z w u v) (arithmeticTestTree (quote (c_add (c_div x y) (c_div (c_mul x z) w) x))))
              (arithmeticTestTree (quote (c_add (c_mul x (c_add (c_div 1.0 y) (c_div (c_mul z) w) 1.0))))))
!(assertEqual (reduceFactorize (x y z w u v) (arithmeticTestTree (quote (c_add (c_div 1 y) (c_mul x z) (c_mul x w)))))
              (arithmeticTestTree (quote (c_add (c_div 1 y) (c_mul x z) (c_mul x w)))))
!(assertEqual (reduceFactorize (x y z w u v) (arithmeticTestTree (quote (c_add x x (c_div x z) x))))
              (arithmeticTestTree (quote (c_add (c_mul x (c_add 3.0 (c_div 1.0 z)))))))

;; Full reduction keeps only smaller factorizations. The trial for x/y + x/z is larger.
!(assertEqual (continReduce
                (arithmeticTestTree (quote (c_add (c_div (c_mul x y) z) (c_div (c_mul x w) u)))) (x y z w u v))
              (arithmeticTestTree (quote (c_mul (c_add (c_div y z) (c_div w u)) x))))
!(assertEqual (arithmeticTestReduce (quote (c_add (c_div x y) (c_div x z))))
              (arithmeticTestTree (quote (c_add (c_div x y) (c_div x z)))))
!(assertEqual (arithmeticTestReduce (quote (c_add (c_div (c_mul x y) z) (c_mul x w))))
              (arithmeticTestTree (quote (c_mul (c_add (c_div y z) w) x))))
!(assertEqual (continReduce
                (arithmeticTestTree (quote (c_add (c_div (c_mul x x y) z) (c_div (c_mul x w) u)))) (x y z w u v))
              (arithmeticTestTree (quote (c_mul (c_add (c_div (c_mul x y) z) (c_div w u)) x))))
!(assertEqual (arithmeticTestReduce (quote (c_add (c_div (c_mul x y) z) (c_div (c_mul x w) z))))
              (arithmeticTestTree (quote (c_div (c_mul (c_add y w) x) z))))
!(assertEqual (continReduce
                (arithmeticTestTree (quote (c_add (c_div (c_mul x y) (c_mul z w)) (c_div (c_mul x u) (c_mul z v))))) (x y z w u v))
              (arithmeticTestTree (quote (c_div (c_mul (c_add (c_div y w) (c_div u v)) x) z))))
!(assertEqual (arithmeticTestReduce (quote (c_add (c_div x y) (c_div x y))))
              (arithmeticTestTree (quote (c_div (c_mul 2.0 x) y))))

;; The divisor pass preserves direct positions, nested products and the stop at a unit divisor.
!(assertEqual (reduceFactorizeFraction (x y z w u v) (arithmeticTestTree (quote (c_add w (c_div x z) (c_div y z)))))
              (arithmeticTestTree (quote (c_add w (c_div (c_add x y) z)))))
!(assertEqual (reduceFactorizeFraction (x y z w u v) (arithmeticTestTree (quote (c_add (c_div x (c_mul z z)) (c_div y z)))))
              (arithmeticTestTree (quote (c_add (c_div (c_add (c_div x (c_mul z)) y) z)))))
!(assertEqual (reduceFactorizeFraction (x y z w u v) (arithmeticTestTree (quote (c_add (c_div x (c_mul z w)) (c_div y (c_mul z u)) v))))
              (arithmeticTestTree (quote (c_add v (c_div (c_add (c_div x (c_mul w)) (c_div y (c_mul u))) z)))))
!(assertEqual (reduceFactorizeFraction (x y z w u v) (arithmeticTestTree (quote (c_add (c_div x z) (c_div y z) (c_div w 1) (c_div u z)))))
              (arithmeticTestTree (quote (c_add (c_div (c_add x y) z) (c_div w 1) (c_div u z)))))
!(assertEqual (arithmeticTestReduce (quote (c_add (c_div x (c_mul z z)) (c_div y z))))
              (arithmeticTestTree (quote (c_div (c_add (c_div x z) y) z))))

;; One cancellation pass removes one copy per distinct key. It retains unary products and the quotient.
!(assertEqual (reduceFraction (arithmeticTestTree (quote (c_div (c_mul x x y) (c_mul x x z)))))
              (arithmeticTestTree (quote (c_div (c_mul x y) (c_mul x z)))))
!(assertEqual (reduceFraction (arithmeticTestTree (quote (c_div x (c_mul x x)))))
              (arithmeticTestTree (quote (c_div 1.0 (c_mul x)))))
!(assertEqual (reduceFraction (arithmeticTestTree (quote (c_div (c_mul x y) (c_mul y x)))))
              (arithmeticTestTree (quote (c_div 1.0 1.0))))
!(assertEqual (reduceFraction (arithmeticTestTree (quote (c_div (c_mul x y x) (c_mul x x x)))))
              (arithmeticTestTree (quote (c_div (c_mul y x) (c_mul x x)))))
!(assertEqual (reduceFraction (arithmeticTestTree (quote (c_div (c_mul x x y y) (c_mul x y y)))))
              (arithmeticTestTree (quote (c_div (c_mul x y) (c_mul y)))))
!(assertEqual (reduceFraction (arithmeticTestTree (quote (c_div (c_mul 2 x) (c_mul 2.0 y)))))
              (arithmeticTestTree (quote (c_div (c_mul x) (c_mul y)))))
!(assertEqual (reduceFraction (arithmeticTestTree (quote (c_div (c_mul (c_sin x) x) (c_mul (c_sin y) x)))))
              (arithmeticTestTree (quote (c_div (c_mul (c_sin x)) (c_mul (c_sin y))))))

;; Later passes remove the remaining copies and collapse unit products.
!(assertEqual (arithmeticTestReduce (quote (c_div (c_mul x x y) (c_mul x x z))))
              (arithmeticTestTree (quote (c_div y z))))
!(assertEqual (arithmeticTestReduce (quote (c_div (c_mul x x x) (c_mul x x))))
              (arithmeticTestTree (quote x)))
!(assertEqual (arithmeticTestReduce (quote (c_div x (c_mul x x))))
              (arithmeticTestTree (quote (c_div 1.0 x))))
!(assertEqual (arithmeticTestReduce (quote (c_div (c_mul (c_sin x) (c_sin x) y) (c_mul (c_sin x) z))))
              (arithmeticTestTree (quote (c_div (c_mul (c_sin x) y) z))))
!(assertEqual (arithmeticTestReduce (quote (c_div (c_mul x x y y) (c_mul x y y))))
              (arithmeticTestTree (quote x)))
!(assertEqual (arithmeticTestReduce (quote (c_div (c_mul x x) (c_mul x x))))
              (arithmeticTestTree (quote 1.0)))

;; Odd symmetry is a TODO in classic contin_rules.cc:963-964.
!(assertEqual (reduceSin (arithmeticTestTree (quote (c_sin (c_mul -1 x)))))
              (arithmeticTestTree (quote (c_mul -1.0 (c_sin x)))))
!(assertEqual (reduceSin (arithmeticTestTree (quote (c_sin (c_mul y -1.0 x)))))
              (arithmeticTestTree (quote (c_mul -1.0 (c_sin (c_mul y x))))))
!(assertEqual (reduceSin (arithmeticTestTree (quote (c_sin (c_mul -2 x)))))
              (arithmeticTestTree (quote (c_sin (c_mul -2 x)))))
!(assertEqual (arithmeticTestReduce (quote (c_sin (c_mul x -1.0))))
              (arithmeticTestTree (quote (c_mul -1.0 (c_sin x)))))
!(assertEqual (arithmeticTestReduce (quote (c_add (c_sin x) (c_sin (c_mul -1 x)))))
              (continLeafTree 0.0))

;; Measured with MOSES f88ccd327 and CogUtil f8c209b49. Check individual rule outputs before cleanup.
;; Combine the sine constants before the signed remainder. Keep the position of the first constant.
!(assertEqual (reduceSin (arithmeticTestTree (quote (c_sin 7))))
              (arithmeticTestTree (quote (c_sin 0.71681469282041377))))
!(assertEqual (reduceSin (arithmeticTestTree (quote (c_sin (c_add x 2 y 5)))))
              (arithmeticTestTree (quote (c_sin (c_add x 0.71681469282041377 y)))))
!(assertEqual (reduceSin (arithmeticTestTree (quote (c_sin (c_add 3 x -3)))))
              (arithmeticTestTree (quote (c_sin (c_add 0.0 x)))))
!(assertEqual (isnan-math (leafValue (reduceSin (arithmeticTestTree (quote (c_sin (c_add x 1e308 1e308)))))))
              True)
!(assertEqual (reduceSin (arithmeticTestTree (quote (c_sin (c_add x -12.566370614359172)))))
              (arithmeticTestTree (quote (c_sin (c_add x -6.2831853071795862)))))

;; Preserve one-child operators until the next pass. Keep the scale after the log.
!(assertEqual (reduceLogDivTimes (arithmeticTestTree (quote (c_log (c_div 2 x)))))
              (arithmeticTestTree (quote (c_mul (c_log (c_mul 0.5 x)) -1.0))))
!(assertEqual (reduceLogDivTimes (arithmeticTestTree (quote (c_log (c_mul (c_exp x) y)))))
              (arithmeticTestTree (quote (c_add (c_log (c_mul y)) x))))
!(assertEqual (reduceLogDivTimes (arithmeticTestTree (quote (c_log (c_mul (c_exp x))))))
              (arithmeticTestTree (quote (c_add x))))

;; Insert each new exponent after the first exponent. Keep the product in place.
!(assertEqual (reduceExpTimes (arithmeticTestTree (quote (c_mul (c_exp x) (c_exp y)))))
              (arithmeticTestTree (quote (c_mul (c_exp (c_add x y))))))
!(assertEqual (reduceExpTimes (arithmeticTestTree (quote (c_mul x (c_exp y) z (c_exp w)))))
              (arithmeticTestTree (quote (c_mul x (c_exp (c_add y w)) z))))
!(assertEqual (reduceExpTimes (arithmeticTestTree (quote (c_mul (c_exp x) (c_exp y) (c_exp z) (c_exp w)))))
              (arithmeticTestTree (quote (c_mul (c_exp (c_add x w z y))))))

;; Insert the negative coefficient after the first factor of the exponent.
!(assertEqual (reduceExpDiv (arithmeticTestTree (quote (c_div x (c_exp y)))))
              (arithmeticTestTree (quote (c_mul x (c_exp (c_mul y -1.0))))))
!(assertEqual (reduceExpDiv (arithmeticTestTree (quote (c_div x (c_exp (c_mul y z))))))
              (arithmeticTestTree (quote (c_mul x (c_exp (c_mul y -1.0 z))))))

;; Keep the residual sum and insert later log arguments after the first argument.
!(assertEqual (reduceExpLog (arithmeticTestTree (quote (c_exp (c_add (c_log x) y)))))
              (arithmeticTestTree (quote (c_mul (c_exp (c_add y)) x))))
!(assertEqual (reduceExpLog (arithmeticTestTree (quote (c_exp (c_add (c_log x) (c_log y) (c_log z) (c_log w))))))
              (arithmeticTestTree (quote (c_mul x w z y))))
!(assertEqual (reduceExpLog (arithmeticTestTree (quote (c_exp (c_add (c_log x) y (c_log z) w (c_log u))))))
              (arithmeticTestTree (quote (c_mul (c_exp (c_add y w)) x u z))))

;; Preserve the numerator product and the order of the divisors.
!(assertEqual (reduceTimesDiv (arithmeticTestTree (quote (c_div (c_div x y) z))))
              (arithmeticTestTree (quote (c_div x (c_mul z y)))))
!(assertEqual (reduceTimesDiv (arithmeticTestTree (quote (c_mul (c_div x y) (c_div z w) (c_div u v)))))
              (arithmeticTestTree (quote (c_div (c_mul x z u) (c_mul y v w)))))
!(assertEqual (reduceTimesDiv (arithmeticTestTree (quote (c_mul (c_div x y)))))
              (arithmeticTestTree (quote (c_div (c_mul x) y))))

;; Combine logs at the first positive log. Keep negative logs alone if no positive log exists.
!(assertEqual (reduceSumLog (arithmeticTestTree (quote (c_add x (c_log y) z (c_log w)))))
              (arithmeticTestTree (quote (c_add x (c_log (c_mul y w)) z))))
!(assertEqual (reduceSumLog (arithmeticTestTree (quote (c_add (c_log x) (c_mul -1 (c_log y))))))
              (arithmeticTestTree (quote (c_add (c_log (c_div x y))))))
!(assertEqual (reduceSumLog (arithmeticTestTree (quote (c_add x (c_mul -1 (c_log y)) z (c_log w)))))
              (arithmeticTestTree (quote (c_add x z (c_log (c_div w y))))))
!(assertEqual (reduceSumLog (arithmeticTestTree (quote (c_add (c_log x) (c_mul (c_log y) -1)))))
              (arithmeticTestTree (quote (c_add (c_log (c_div x y))))))
!(assertEqual (reduceSumLog (arithmeticTestTree (quote (c_add (c_log x) (c_mul -1 (c_log y)) (c_mul -1 (c_log z)) (c_mul -1 (c_log w))))))
              (arithmeticTestTree (quote (c_add (c_log (c_div x (c_mul y w z)))))))
!(assertEqual (reduceSumLog (arithmeticTestTree (quote (c_add (c_mul -1 (c_log x)) (c_mul -1 (c_log y))))))
              (arithmeticTestTree (quote (c_add (c_mul -1 (c_log x)) (c_mul -1 (c_log y))))))
!(assertEqual (reduceSumLog (arithmeticTestTree (quote (c_add (c_log x) (c_mul -1 (c_log y)) (c_log z) (c_mul -1 (c_log w))))))
              (arithmeticTestTree (quote (c_add (c_log (c_div (c_mul x z) (c_mul y w)))))))

;; Distribute one factor and reduce both quotients before comparing tree sizes.
!(assertEqual (let $rules (continReductionRules (x y z w u v) reduceInvertConstant ())
                (reduceDistribute iterWithoutFactorizeDistribute $rules (arithmeticTestTree (quote (c_mul x x (c_add (c_div y x) (c_div z x)))))))
              (arithmeticTestTree (quote (c_mul (c_add y z) x))))

;; Check the full effort-2 reduction after the individual rules.
!(assertEqual (continReduce (arithmeticTestTree (quote (c_mul (c_div x y) (c_div z w) (c_div u v)))) (x y z w u v))
              (arithmeticTestTree (quote (c_div (c_mul x z u) (c_mul y w v)))))
!(assertEqual (continReduce (arithmeticTestTree (quote (c_add x (c_log y) (c_mul -1 (c_log z)) w (c_log u)))) (x y z w u v))
              (arithmeticTestTree (quote (c_add (c_log (c_div (c_mul y u) z)) x w))))

;; Classic log and exponential identities with ABS_LOG disabled (contin_rules.cc:793-959).
!(assertEqual (arithmeticTestReduce (quote (c_log (c_exp x))))
              (continLeafTree x))
!(assertEqual (arithmeticTestReduce (quote (c_exp (c_log x))))
              (continLeafTree x))
!(assertEqual (arithmeticTestReduce (quote (c_log (c_mul (c_exp x) y))))
              (arithmeticTestTree (quote (c_add (c_log y) x))))
!(assertEqual (arithmeticTestReduce (quote (c_mul (c_exp x) (c_exp y))))
              (arithmeticTestTree (quote (c_exp (c_add x y)))))
!(assertEqual (arithmeticTestReduce (quote (c_exp (c_add (c_log x) y))))
              (arithmeticTestTree (quote (c_mul (c_exp y) x))))
!(assertEqual (arithmeticTestReduce (quote (c_div x (c_exp y))))
              (arithmeticTestTree (quote (c_mul (c_exp (c_mul -1.0 y)) x))))

;; Combine sums and differences of logs (contin_rules.cc:718-786).
!(assertEqual (arithmeticTestReduce (quote (c_add (c_log x) (c_log y))))
              (arithmeticTestTree (quote (c_log (c_mul x y)))))
!(assertEqual (arithmeticTestReduce (quote (c_add (c_log x) (c_mul -1 (c_log y)))))
              (arithmeticTestTree (quote (c_log (c_div x y)))))

;; Reduce the phase by one whole period (contin_rules.cc:965-1008).
!(assertEqual (arithmeticTestReduce (quote (c_sin (c_add x 6.283185307179586))))
              (arithmeticTestTree (quote (c_sin x))))

;; Check rule composition through the fixed point in contin_reduction.cc:108-130.
!(assertEqual (arithmeticTestReduce (quote (c_log (c_div 2 x))))
              (arithmeticTestTree (quote (c_mul -1.0 (c_log (c_mul 0.5 x))))))
!(assertEqual (arithmeticTestReduce (quote (c_mul x (c_div y 2))))
              (arithmeticTestTree (quote (c_mul 0.5 x y))))
!(assertEqual (arithmeticTestReduce (quote (c_add (c_div x z) (c_div y z) w)))
              (arithmeticTestTree (quote (c_add (c_div (c_add x y) z) w))))

;; The scoring path preserves the interpreter's zero numerator shortcut (interpreter.cc:157-168).
;; $x -- Input value for the reconstructed x/0 tree.
;; Returns: The tagged result from the finalized tree.
(= (finalDivision $x)
   (let $rep (testContinRep (arithmeticTestTree (quote (c_div x 0))) 1 2 2)
     (continEval (getCandidate $rep regression (mkInst (0 0)) (mkContinCtx (mkContinData (mkITable () (x)) () 0) squared_error 0)) ((x $x)))))
!(assertEqual (finalDivision 0) 0.0)
!(assertEqual (finalDivision 2) (mkCEvalError "DivisionByZero"))
!(assertEqual (getCandidate (testContinRep (continLeafTree 1) 1 2 2) regression (mkInst (0 9)) (mkContinCtx (mkContinData (mkITable () ()) () 0) squared_error 0))
              (mkCEvalError "InvalidInstance"))

;; Ordered reduction retains an invalid operand before a zero and skips it after a zero.
!(assertEqual (continEval (reduceContinTree (arithmeticTestTree (quote (c_mul (c_log -1) x 0)))) ((x 1)))
              (mkCEvalError "LogNonPositive"))
!(assertEqual (continEval (reduceContinTree (arithmeticTestTree (quote (c_mul 0 (c_log -1))))) ())
              0.0)
!(assertEqual (continEval (reduceContinTree (arithmeticTestTree (quote (c_mul (c_mul) 0)))) ())
              (mkCEvalError "ArityMismatch"))

;; Score the default instance and recover its reduced tree and row losses through the shared merge.
;; $expr -- Quoted input using x, z and y in classic argument order.
;; $xs -- Values for the first feature in the two reference rows.
;; Returns: The merged exemplars with their composite and behavioral scores.
(= (scoreArithmeticCandidate $expr $xs)
   (let* (($rep (testContinRep (arithmeticTestTree $expr) 1 2 2))
          ($inst (let (mkRep (mkKbMap $map) $tree) $rep (mkInst (createInitialInstance $map))))
          ($batch (mkSInstSet ((mkSInst (mkPair $inst (worstCscore))))))
          ($context (mkContinCtx (mkITable ($xs (3 4) (1 2) (3 3)) (x z y target)) squared_error 0.5))
          ($_resetColumns (resetContinSubtreeCache))
          ($scored (transform $batch $rep regression $context 0.0)))
     (demeToTrees $rep $scored regression $context)))

;; Measured with MOSES f88ccd327, effort 2 and complexity ratio 2. The penalty uses the reduced tree.
!(assertEqual (scoreArithmeticCandidate (quote (c_add x x)) (2 5))
              ((mkExemplar (arithmeticTestTree (quote (c_add x x))) regression
                           (mkCscore -50.0 2 1.0 0.0 -51.0) (mkBScore (-1.0 -49.0)))))
!(assertEqual (scoreArithmeticCandidate (quote (c_add (c_mul x z) (c_mul x y))) (2 5))
              ((mkExemplar (arithmeticTestTree (quote (c_mul (c_add z y) x))) regression
                           (mkCscore -754.0 3 1.5 0.0 -755.5) (mkBScore (-25.0 -729.0)))))
!(assertEqual (scoreArithmeticCandidate (quote (c_div x 2)) (2 5))
              ((mkExemplar (arithmeticTestTree (quote (c_mul 0.5 x))) regression
                           (mkCscore -4.25 2 1.0 0.0 -5.25) (mkBScore (-4.0 -0.25)))))
;; Classic simplifies before evaluation, including at zero and negative inputs.
!(assertEqual (scoreArithmeticCandidate (quote (c_exp (c_log x))) (0 -2))
              ((mkExemplar (continLeafTree x) regression
                           (mkCscore -34.0 1 0.5 0.0 -34.5) (mkBScore (-9.0 -25.0)))))
!(assertEqual (scoreArithmeticCandidate (quote (c_div x x)) (0 -2))
              ((mkExemplar (continLeafTree 1.0) regression
                           (mkCscore -8.0 1 0.5 0.0 -8.5) (mkBScore (-4.0 -4.0)))))
;; A target used as an input must fail before cancellation can hide the invalid label.
!(assertEqual (scoreArithmeticCandidate (quote (c_div target target)) (2 5)) ())
;; MeTTa retains the zero-numerator shortcut for a zero divisor. Failed rows exclude the candidate.
!(assertEqual (scoreArithmeticCandidate (quote (c_div x (c_mul 0 y))) (0 0))
              ((mkExemplar (arithmeticTestTree (quote (c_div x 0.0))) regression
                           (mkCscore -18.0 3 1.5 0.0 -19.5) (mkBScore (-9.0 -9.0)))))
!(assertEqual (scoreArithmeticCandidate (quote (c_div x 0)) (0 2)) ())

;; Exercise the canonical linear tree measured from MOSES f88ccd327 for x+0.
;; Classic sorts equal-depth knobs by descending mean. MeTTa stores them in tree order.
;; The five groups below follow MeTTa order and change the same constants as the C++ probe.
;; $xs -- Feature values for the two reference rows.
;; Returns: The cache miss count and the merged trees with their raw and penalized scores.
(= (mergeRegressionDeme $xs)
   (let ($count $kept $merged) (mergeRegressionDeme $xs (3 3) 0.5)
     ($count $merged)))

;; Measure the retained instances separately from the final set of trees.
;; $xs -- Feature values for the two reference rows.
;; $targets -- Expected values for the two rows.
;; $coefficient -- Complexity cost per node.
;; Returns: Cache misses, retained instance count and merged trees with raw and penalized scores.
(= (mergeRegressionDeme $xs $targets $coefficient)
   (let* (($_clear (resetCandidateScoreCache))
          ($tree (arithmeticTestTree (quote (c_add (c_mul (c_add (c_mul x 1) 0 (c_mul 0 x)) 1) 0))))
          ($rep (testContinRep $tree 1 2 5))
          ($context (mkContinCtx (mkITable ($xs $targets) (x target)) squared_error $coefficient))
          ($_resetColumns (resetContinSubtreeCache))
          ($id (mkDemeId (numStr 1)))
          ($space (createDemeSpace $rep $id))
          ($trits
                 ((0 0 0 0 0  0 0 0 0 0  0 0 0 0 0  0 0 0 0 0  0 0 0 0 0)
                  (0 1 0 0 0  0 0 0 0 0  0 0 0 0 0  0 0 0 0 0  0 0 0 0 0)
                  (1 0 0 0 0  0 0 0 0 0  0 0 0 0 0  0 0 0 0 0  0 0 0 0 0)
                  (2 0 0 0 0  0 0 0 0 0  0 0 0 0 0  0 0 0 0 0  0 0 0 0 0)
                  (2 1 0 0 0  0 0 0 0 0  0 0 0 0 0  0 0 0 0 0  0 0 0 0 0)
                  (2 2 0 0 0  0 0 0 0 0  0 0 0 0 0  0 0 0 0 0  0 0 0 0 0)
                  (0 0 0 0 0  0 0 0 0 0  0 0 0 0 0  2 0 0 0 0  0 0 0 0 0)
                  (0 0 0 0 0  0 0 0 0 0  0 0 0 0 0  1 0 0 0 0  0 0 0 0 0)
                  (2 0 0 0 0  0 0 0 0 0  0 0 0 0 0  1 0 0 0 0  0 0 0 0 0)
                  (0 0 0 0 0  2 0 0 0 0  0 0 0 0 0  0 0 0 0 0  0 0 0 0 0)
                  (2 0 0 0 0  2 0 0 0 0  0 0 0 0 0  0 0 0 0 0  0 0 0 0 0)))
          ($batch (map-atom $trits $values (mkSInst (mkPair (mkInst $values) (worstCscore)))))
          (((mkSInstSet $scored) $count) (transformIncremental (mkSInstSet $batch) $rep $id $context))
          ($_stored (setDemeInstances $space $scored))
          ($merged (mergeDemes ($space) $context ()))
          ((mkSInstSet $kept) (getDemeInstSet $space))
          ($_reset (resetCandidateScoreCache)))
     ($count (size-atom $kept) (map-atom $merged (mkExemplar $candidate $source $score $behavior)
               ((preOrder $candidate) (getScore $score) (getPenScore $score))))))

;; Quote the expected prefix expressions because arithmetic heads are live.
;; Eleven instances produce seven distinct reduced trees and four cache hits.
!(assertEqual (mergeRegressionDeme (2 5))
              (quote (7 ((x -5.0 -5.5)
                         ((c_add 1.0 x) -9.0 -10.0)
                         (0.0 -18.0 -18.5)
                         ((c_mul 1.5 x) -20.25 -21.25)
                         ((c_mul 2.0 x) -50.0 -51.0)
                         ((c_add 1.0 (c_mul 2.0 x)) -68.0 -69.5)
                         ((c_mul 4.0 x) -314.0 -315.0)))))

;; MOSES f88ccd327 keeps four distinct reduced neighbors even when several instances reduce to x.
!(assertEqual
  (let* (($old (param maxCandPerDeme))
         ($_limit (set-param maxCandPerDeme 4))
         ($result (mergeRegressionDeme (2 5) (3 3) 0.5))
         ($_restore (set-param maxCandPerDeme $old)))
    $result)
  (quote (7 4 ((x -5.0 -5.5)
               ((c_add 1.0 x) -9.0 -10.0)
               (0.0 -18.0 -18.5)
               ((c_mul 1.5 x) -20.25 -21.25)))))

;; MOSES retains nine instances before the raw score check. Only the constant zero has a finite loss.
!(assertEqual (mergeRegressionDeme (1e20 5) (3 3) 0.5)
              (7 9 ((0.0 -18.0 -18.5))))

;; Force trimming when all scores overflow. The raw score check excludes every tree.
!(assertEqual
  (let* (($old (param minPoolSize))
         ($_trim (set-param minPoolSize 0))
         ($result (mergeRegressionDeme (2 5) (1e20 3) 0.5))
         ($_restore (set-param minPoolSize $old)))
    $result)
  (7 11 ()))

;; An infinite complexity penalty leaves the finite raw score eligible in MOSES.
!(assertEqual
  (let ($count $kept $merged) (mergeRegressionDeme (2 5) (3 3) 2.0000001388812345e38)
    ($kept (size-atom $merged)
           (size-atom (filter-atom $merged ($tree $raw $penalized) (== $penalized (py-call (float -inf)))))))
  (8 7 5))

;; MOSES keeps all seven trees when every penalized score is negative infinity.
;; A small pool exercises both trimming bounds. Tied trees can appear in a different order.
!(assertEqual
  (let* (($old (param minPoolSize))
         ($_trim (set-param minPoolSize 1))
         (($count $kept $merged) (mergeRegressionDeme (2 5) (3 3) 1e308))
         ($_restore (set-param minPoolSize $old)))
    ($kept (size-atom $merged)))
  (11 7))

;; MOSES merging.cc rejects the lowest binary32 score and all nonfinite raw scores.
!(assertEqual
  (let $context (mkContinCtx (mkITable ((2 5) (3 3)) (x target)) squared_error 0.5)
    (map-atom (-3.4028234663852886e38 (py-call (float nan)) (py-call (float inf)) (py-call (float -inf)))
              $raw (isMergeScoreValid (mkCscore $raw 1 0.5 0.0 $raw) $context)))
  (False False False False))

;; MOSES f88ccd327, contin_reduction.cc:74–117. Ignore a rewrite, but still fold closed constants.
;; Save the caller's configuration so later tests use the original rules.
!(change-state! &savedContinIgnoreOps (param ignoreOps))
!(set-param ignoreOps (quote (c_div)))
!(assertEqual (arithmeticTestReduce (quote (c_div x 2))) (arithmeticTestTree (quote (c_div x 2))))
!(assertEqual (arithmeticTestReduce (quote (c_div x x))) (arithmeticTestTree (quote (c_div x x))))
!(assertEqual (arithmeticTestReduce (quote (c_div x (c_exp y)))) (arithmeticTestTree (quote (c_div x (c_exp y)))))
!(assertEqual (arithmeticTestReduce (quote (c_div 6 2))) (continLeafTree 3.0))
!(assertEqual (arithmeticTestReduce (quote (c_mul x (c_div y z))))
              (arithmeticTestTree (quote (c_mul (c_div y z) x))))
!(assertEqual (arithmeticTestReduce (quote (c_add (c_div x z) (c_div y z))))
              (arithmeticTestTree (quote (c_add (c_div x z) (c_div y z)))))
;; Distribution trials must use the same rules as the outer pass.
!(assertEqual (arithmeticTestReduce (quote (c_mul x x (c_add (c_div y x) (c_div z x)))))
              (arithmeticTestTree (quote (c_mul (c_add (c_div y x) (c_div z x)) x x))))
;; The ordered pass and the representation both convert numeric leaves to floats.
!(assertEqual (reduceContinTree (arithmeticTestTree (quote (c_div x 2))))
              (arithmeticTestTree (quote (c_div x 2.0))))
!(assertEqual (let* (($rep (testContinRep (arithmeticTestTree (quote (c_div x 2))) 1 2 2))
                     ($inst (let (mkRep (mkKbMap $map) $tree) $rep (mkInst (createInitialInstance $map)))))
                (getCandidate $rep regression $inst (mkContinCtx (mkContinData (mkITable () (x)) () 0) squared_error 0)))
              (arithmeticTestTree (quote (c_div x 2.0))))

;; Classic gates reduce_exp_log on sin and log, even when exp is ignored.
!(set-param ignoreOps (quote (c_sin)))
!(assertEqual (arithmeticTestReduce (quote (c_sin (c_mul -1.0 x))))
              (arithmeticTestTree (quote (c_sin (c_mul -1.0 x)))))
!(assertEqual (arithmeticTestReduce (quote (c_sin (c_add 6.283185307179586 x))))
              (arithmeticTestTree (quote (c_sin (c_add 6.283185307179586 x)))))
!(assertEqual (arithmeticTestReduce (quote (c_exp (c_log x)))) (arithmeticTestTree (quote (c_exp (c_log x)))))
!(set-param ignoreOps (quote (c_exp)))
!(assertEqual (arithmeticTestReduce (quote (c_exp (c_log x)))) (continLeafTree x))
!(assertEqual (arithmeticTestReduce (quote (c_mul (c_exp x) (c_exp y))))
              (arithmeticTestTree (quote (c_mul (c_exp x) (c_exp y)))))
!(assertEqual (arithmeticTestReduce (quote (c_div x (c_exp y)))) (arithmeticTestTree (quote (c_div x (c_exp y)))))
!(set-param ignoreOps (quote (c_log)))
!(assertEqual (arithmeticTestReduce (quote (c_exp (c_log x)))) (arithmeticTestTree (quote (c_exp (c_log x)))))
!(assertEqual (arithmeticTestReduce (quote (c_log (c_exp x)))) (arithmeticTestTree (quote (c_log (c_exp x)))))
!(assertEqual (arithmeticTestReduce (quote (c_add (c_log x) (c_log y))))
              (arithmeticTestTree (quote (c_add (c_log x) (c_log y)))))

;; A disabled numeric sequence still permits basic identity removal.
!(set-param ignoreOps (quote (c_sin c_div c_exp c_log)))
!(assertEqual (arithmeticTestReduce (quote (c_add 0 (c_mul 1 x)))) (continLeafTree x))
!(assertEqual (arithmeticTestReduce (quote (c_div x 2))) (arithmeticTestTree (quote (c_div x 2))))
!(set-param ignoreOps (get-state &savedContinIgnoreOps))
!(assertEqual (arithmeticTestReduce (quote (c_div x 2))) (arithmeticTestTree (quote (c_mul 0.5 x))))
