!(import! &self ../../deme/demeSpaceName.py)
!(import! &self ../../moses-imports)
!(import! &self ../../representation/tests/contin-test-helpers)

;; Build an input or expected tree without evaluating the arithmetic heads.
;; $expr -- Quoted arithmetic expression or leaf.
;; Returns: A continuous expression tree.
(= (canonTestTree $expr)
   (if (isExpression $expr)
       (let (cons $op $children) $expr
         (mkTree (mkNode $op) (map-atom $children $child (canonTestTree $child))))
       (continLeafTree $expr)))

;; Classic build_knobs.cc:704–1009, measured with representation::exemplar at f88ccd327.
;; Linear regression adds a bias, a scale and one inactive coefficient per input.
!(change-state! &savedLinearRegression (param linearRegression))
!(change-state! &savedCanonIgnoreOps (param ignoreOps))
!(set-param linearRegression True)
!(assertEqual (continCanonize (continLeafTree 0) (x y))
   (canonTestTree (quote (c_add (c_mul (c_add 0.0 (c_mul 0.0 x) (c_mul 0.0 y)) 1.0) 0.0))))
!(assertEqual (continCanonize (mkTree (mkNode c_add) ()) (x y))
              (continCanonize (continLeafTree 0) (x y)))
!(assertEqual (continCanonize (canonTestTree (quote (c_add (c_mul 2 x) 1))) (x y))
   (canonTestTree (quote (c_add (c_mul (c_add (c_mul x 2) 0.0 (c_mul 0.0 x) (c_mul 0.0 y)) 1.0) 1))))
;; The first constant swaps with the last term. The input order for new weights stays fixed.
!(assertEqual (continCanonize (canonTestTree (quote (c_add 3 x y))) (x y))
   (canonTestTree (quote (c_add (c_mul (c_add (c_mul y 1.0) (c_mul x 1.0) 0.0
                                              (c_mul 0.0 x) (c_mul 0.0 y)) 1.0) 3))))
!(assertEqual (continCanonize (canonTestTree (quote (c_mul 2 x y))) (x y))
   (canonTestTree (quote (c_add (c_mul (c_add (c_mul x y 1.0) 0.0 (c_mul 0.0 x) (c_mul 0.0 y)) 2) 0.0))))
;; Classic add_constant_child swaps the first constant with the last term.
;; canonize_times extracts the same constant and keeps the remaining factors in order.
!(assertEqual (addConstantChild (map-atom (x 3 7 y) $term (continLeafTree $term)))
              (((continLeafTree x) (continLeafTree y) (continLeafTree 7)) (continLeafTree 3)))
!(assertEqual (canonizeTimes (canonTestTree (quote (c_mul x 3 7 y))))
              ((canonTestTree (quote (c_mul x 7 y))) (continLeafTree 3)))

;; Ignored operators already in the tree remain. Linear mode introduces no additional division.
!(assertEqual (continCanonize (canonTestTree (quote (c_div x y))) (x y))
   (canonTestTree
     (quote (c_add (c_div (c_mul (c_add (c_mul x 1.0) 0.0 (c_mul 0.0 x) (c_mul 0.0 y)) 1.0)
                           (c_add (c_mul y 1.0) 0.0 (c_mul 0.0 x) (c_mul 0.0 y))) 0.0))))
!(assertEqual (continReduce (canonTestTree (quote (c_div x 2))) (x))
              (canonTestTree (quote (c_div x 2))))
!(set-param ignoreOps (y))
!(assertEqual (continCanonize (continLeafTree 0) (x y))
              (canonTestTree (quote (c_add (c_mul (c_add 0.0 (c_mul 0.0 x)) 1.0) 0.0))))
!(set-param ignoreOps ())

;; Use the feature labels from the scoring context. Only the two inputs receive new terms.
!(assertEqual
  (let* (($seed (mkExemplar (continLeafTree 0) seed (worstCscore) (mkBScore ())))
         ($context (mkContinCtx (mkITable ((4) (2) (9)) (y x target)) squared_error 0.0))
         (($deme) (createSelectedDemes $seed 0 1 (prepareScoringContext $context)))
         ($rep (getDemeRep $deme))
         ($inst (let (mkRep (mkKbMap $map) $annotated) $rep (mkInst (createInitialInstance $map)))))
    (getCandidate $rep $inst))
  (canonTestTree (quote (c_add (c_mul (c_add 0.0 (c_mul 0.0 y) (c_mul 0.0 x)) 1.0) 0.0))))

;; For x + 0, move one knob Right and keep the other four at Stop.
;; Classic f88ccd327 gives these candidates at offsets 0, 10, 15, 5 and 20 respectively.
;; Canonicalization leaves knob sorting unchanged. MeTTa assigns offsets in stable tree order.
!(assertEqual
   (let* (($tree (continCanonize (canonTestTree (quote (c_add x 0))) (x)))
          ($rep (testContinRep $tree 1.0 2.0 5))
          ((mkInst $stops) (let (mkRep (mkKbMap $map) $annotated) $rep (mkInst (createInitialInstance $map)))))
     (map-atom (0 5 10 15 20) $start
       (getCandidate $rep regression (mkInst (List.replaceAt $stops $start 2)) (mkContinCtx (mkContinData (mkITable () (x)) () 0) squared_error 0))))
   (map-atom (quote ((c_mul 2.0 x) (c_add 1.0 x) (c_add x x) (c_mul 2.0 x) (c_add 1.0 x)))
             $expr (canonTestTree $expr)))

;; Standalone labels, invalid tables and undeclared inputs fail at their respective boundaries.
!(assertEqual (createRepresentation contin 1 (continLeafTree x) (mkContinData (mkITable () (x x)) () 0) None False () None ())
              (mkCEvalError "InvalidClassicContinLabels"))
!(assertEqual (createRepresentation contin 1 (continLeafTree x) (prepareContinTable (mkITable ((1) (3)) (x x))) None False () None ())
              (mkCEvalError "InvalidTable"))
!(assertEqual (createRepresentation contin 1 (continLeafTree target) (prepareContinTable (mkITable ((1) (3)) (x target))) None False () None ())
              (mkCEvalError "InvalidTree"))

;; Rebuild the original port's affine and nonlinear fixtures at the default instance.
;; $expr -- Quoted exemplar.
;; $labels -- Ordered feature names.
;; Returns: The reduced candidate with every trit set to Stop.
(= (defaultCanonCandidate $expr $labels)
   (let* ((($rep) (createRepresentation contin 1 (canonTestTree $expr) (mkContinData (mkITable () $labels) () 0) None False () None ()))
          ($inst (let (mkRep (mkKbMap $map) $annotated) $rep (mkInst (createInitialInstance $map)))))
     (getCandidate $rep regression $inst (mkContinCtx (mkContinData (mkITable () $labels) () 0) squared_error 0))))

;; Original affine fixtures include string labels, a missing feature and a constant-only table.
!(assertEqual (defaultCanonCandidate "feature name" ("feature name")) (continLeafTree "feature name"))
!(assertEqual (defaultCanonCandidate (quote (c_add 1 (c_mul 2 x))) (x z))
              (canonTestTree (quote (c_add 1.0 (c_mul 2.0 x)))))
!(assertEqual (defaultCanonCandidate 0 ()) (continLeafTree 0.0))

;; Nonlinear mode expands the coefficient even if the four nonlinear operators are disabled.
!(set-param linearRegression False)
!(set-param ignoreOps (quote (c_sin c_log c_exp c_div)))
!(assertEqual (continCanonize (continLeafTree x) (x))
  (canonTestTree (quote (c_add (c_mul (c_add (c_mul x (c_add 1.0 (c_mul 0.0 x)))
                                              0.0 (c_mul 0.0 x)) 1.0) 0.0))))
;; Expand the argument of an existing sine, but leave each newly appended input alone.
!(assertEqual (continCanonize (canonTestTree (quote (c_sin x))) (x))
  (canonTestTree
    (quote (c_add (c_mul (c_add (c_mul (c_sin (c_add (c_mul x (c_add 1.0 (c_mul 0.0 x)))
                                                      0.0 (c_mul 0.0 x)))
                                       (c_add 1.0 (c_mul 0.0 x))) 0.0 (c_mul 0.0 x)) 1.0) 0.0))))
!(set-param ignoreOps (quote (c_log c_exp c_div)))
!(assertEqual (continCanonize (continLeafTree 0) (x))
  (canonTestTree (quote (c_add (c_mul (c_add 0.0 (c_mul 0.0 (c_sin (c_add (c_mul 0.0 x))))
                                              (c_mul 0.0 x)) 1.0) 0.0))))
!(set-param ignoreOps ())
;; A new denominator starts at one. Both sums get sin, log, exp and the input in this order.
!(assertEqual (continCanonize (continLeafTree 0) (x))
  (canonTestTree
    (quote (c_add (c_div (c_mul (c_add 0.0 (c_mul 0.0 (c_sin (c_add (c_mul 0.0 x))))
                                            (c_mul 0.0 (c_log (c_add (c_mul 0.0 x))))
                                            (c_mul 0.0 (c_exp (c_add (c_mul 0.0 x))))
                                            (c_mul 0.0 x)) 1.0)
                         (c_add 1.0 (c_mul 0.0 (c_sin (c_add (c_mul 0.0 x))))
                                    (c_mul 0.0 (c_log (c_add (c_mul 0.0 x))))
                                    (c_mul 0.0 (c_exp (c_add (c_mul 0.0 x))))
                                    (c_mul 0.0 x))) 0.0))))
;; With all knobs at Stop, inactive log(0) terms stay unread. The candidate still evaluates to 2x + 1.
!(assertEqual
   (let* (($seed (canonTestTree (quote (c_add (c_mul 2 x) 1))))
          (($rep $same) (createRepresentation contin 2 $seed (mkContinData (mkITable () (x)) () 0) None False () None ()))
          ($inst (let (mkRep (mkKbMap $map) $annotated) $rep (mkInst (createInitialInstance $map))))
          ($tree (getCandidate $rep $inst))
          ($reduced (getCandidate $same regression $inst (mkContinCtx (mkContinData (mkITable () (x)) () 0) squared_error 0))))
     ((== $rep $same) (continEval $tree ((x 3))) (continEval $reduced ((x 3)))))
   (True 7.0 7.0))

;; The original nonlinear fixtures must survive reconstruction with all the added terms inactive.
!(assertEqual (defaultCanonCandidate 0 (x)) (continLeafTree 0.0))
!(assertEqual (defaultCanonCandidate (quote (c_sin x)) (x)) (canonTestTree (quote (c_sin x))))
!(assertEqual (defaultCanonCandidate (quote (c_log x)) (x)) (canonTestTree (quote (c_log x))))
!(assertEqual (defaultCanonCandidate (quote (c_exp x)) (x)) (canonTestTree (quote (c_exp x))))
!(assertEqual (defaultCanonCandidate (quote (c_div x (c_add 1 x))) (x))
              (canonTestTree (quote (c_div x (c_add 1.0 x)))))
!(assertEqual (continCanonize (canonTestTree (quote (c_mul 0 missing))) (x)) (mkCEvalError "InvalidTree"))

;; Malformed inputs produce a single tagged error before the builder can drop a term.
!(assertEqual (continCanonize (continLeafTree x) (x x)) (mkCEvalError "InvalidClassicContinLabels"))
!(assertEqual (continCanonize (continLeafTree missing) (x)) (mkCEvalError "InvalidTree"))
!(assertEqual (continCanonize (canonTestTree (quote (c_div x))) (x)) (mkCEvalError "InvalidTree"))
!(assertEqual (continCanonize (canonTestTree (quote (c_add x (c_div y)))) (x y)) (mkCEvalError "InvalidTree"))
!(assertEqual (continCanonize (canonTestTree (quote (c_sin x y))) (x y)) (mkCEvalError "InvalidTree"))
!(assertEqual (continCanonize bad (x)) (mkCEvalError "InvalidTree"))
!(set-param linearRegression (get-state &savedLinearRegression))
!(set-param ignoreOps (get-state &savedCanonIgnoreOps))
