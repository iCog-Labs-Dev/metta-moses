!(import! &self ../../deme/demeSpaceName.py)
!(import! &self ../../moses-imports)

(= (regressionCSV $target)
   (parse (py-call (csv_helper.load_table_result "scoring/test/fixtures/regression.csv" $target))))

(= (regressionFeatureTree) (mkTree (mkNode feature_name) ()))
(= (regressionConstant $value) (mkTree (mkNode $value) ()))

!(assertEqual (regressionCSV "target") (mkITable ((2.0 5.0) (3.0 3.0)) (feature_name target)))

;; Classic contin_bscore gives one negative loss per row, then sums the losses.
!(assertEqual (continScoreDetails (regressionFeatureTree) (regressionCSV "target") squared_error 0.5)
              (mkContinScore (mkCscore -5.0 1 0.5 0.0 -5.5) (mkBScore (-1.0 -4.0))))
!(assertEqual (continScoreDetails (regressionFeatureTree) (regressionCSV "target") abs_error 0.0)
              (mkContinScore (mkCscore -3.0 1 0.0 0.0 -3.0) (mkBScore (-1.0 -2.0))))
!(assertEqual (continScoreTree (regressionConstant 3) (regressionCSV "target") squared_error 0.0)
              (mkCscore 0.0 1 0.0 0.0 0.0))
!(assertEqual (size-atom (collapse (continScoreDetails (regressionFeatureTree) (regressionCSV "target") squared_error 0.0))) 1)

!(assertEqual (continScoreTree (mkTree (mkNode "target") ()) (regressionCSV "target") squared_error 0.0)
              (mkCEvalError "UnknownLabel"))
!(assertEqual (continScoreTree (mkTree (mkNode c_div) ((regressionConstant 1) (regressionConstant 0)))
                              (regressionCSV "target") squared_error 0.0)
              (mkCEvalError "DivisionByZero"))
;; A finite prediction can overflow when squared. Classic keeps its infinite loss.
!(assertEqual (continScoreTree (regressionConstant 1e200) (regressionCSV "target") squared_error 0.0)
              (mkCscore (py-call (float -inf)) 1 0.0 0.0 (py-call (float -inf))))
!(assertEqual (continScoreTree (regressionFeatureTree) (regressionCSV "target") abs_error -1)
              (mkCEvalError "InvalidContext"))
!(assertEqual (continScoreTree (regressionConstant 3) (mkITable ((2) (3 3)) (x y)) squared_error 0.0)
              (mkCEvalError "InvalidTable"))
!(assertEqual (continScoreTree (regressionConstant 3) (mkITable (bad (3)) (x y)) squared_error 0.0)
              (mkCEvalError "InvalidTable"))
!(assertEqual (continScoreTree (regressionConstant 3) (mkITable ((2) bad) (x y)) squared_error 0.0)
              (mkCEvalError "InvalidTable"))
!(assertEqual (continScoreTree (regressionConstant 3) (mkITable ((3)) bad) squared_error 0.0)
              (mkCEvalError "InvalidTable"))
!(assertEqual (continScoreTree (regressionConstant 1e308) (regressionCSV "target") abs_error 0.0)
              (mkCscore (py-call (float -inf)) 1 0.0 0.0 (py-call (float -inf))))
!(assertEqual (continScoreTree (regressionConstant 1e308) (mkITable ((0)) (y)) abs_error 1e308)
              (mkCscore (py-call (float -inf)) 1 (py-call (float inf)) 0.0 (py-call (float -inf))))
!(assertEqual (continScoreTree (regressionConstant 3) (mkITable ((3 3)) (y)) squared_error 0.0)
              (mkCscore 0.0 1 0.0 0.0 0.0))

(= (malformedRegressionCSV)
   (parse (py-call (csv_helper.load_table_result "scoring/test/fixtures/malformed-regression.csv" "target"))))

!(assertEqual (isCEvalOk (malformedRegressionCSV)) False)
!(assertEqual (continScoreTree (regressionFeatureTree) (malformedRegressionCSV) squared_error 0.0)
              (malformedRegressionCSV))

;; Classic charges one for division and each leaf, while a first-factor zero
;; makes the product subtree cost zero.
!(assertEqual (continScoreTree
                (mkTree (mkNode c_add)
                  ((mkTree (mkNode c_div) ((regressionConstant 6) (regressionConstant 2)))
                   (mkTree (mkNode c_mul) ((regressionConstant 0) (regressionFeatureTree)))))
                (regressionCSV "target") squared_error 1.0)
              (mkCscore 0.0 3 3.0 0.0 -3.0))

;; complexity.cc:74-109 counts each leaf unless the first factor is a literal zero.
!(assertEqual (continScoreDetails
    (mkTree (mkNode c_mul) ((regressionConstant 2) (regressionFeatureTree)))
    (regressionCSV "target") squared_error 0.5)
    (mkContinScore (mkCscore -50.0 2 1.0 0.0 -51.0) (mkBScore (-1.0 -49.0))))
!(assertEqual (continTreeComplexity
    (mkTree (mkNode c_mul) ((regressionFeatureTree) (regressionConstant 0)))) 2)
!(assertEqual (continTreeComplexity
    (mkTree (mkNode c_mul) ((regressionConstant 0) (regressionFeatureTree)))) 0)
!(assertEqual (continTreeComplexity
    (mkTree (mkNode c_mul) ((mkTree (mkNode c_sin) ((regressionFeatureTree))) (regressionConstant 3)))) 3)

;; The local C++ loss probe at f88ccd327 returned this binary32 contribution.
!(assertEqual (continScoreDetails (regressionConstant 3.1) (mkITable ((3.0)) (target)) squared_error 0.0)
    (mkContinScore (mkCscore -0.009999999776482582 1 0.0 0.0 -0.009999999776482582)
                   (mkBScore (-0.009999999776482582))))
!(assertEqual (continScoreTree (regressionConstant 1e20) (mkITable ((3.0)) (target)) squared_error 0.0)
              (mkCscore (py-call (float -inf)) 1 0.0 0.0 (py-call (float -inf))))
;; Zero numerators skip the denominator independently for each row.
(= (regressionQuotient)
   (mkTree (mkNode c_div) ((regressionFeatureTree) (mkTree (mkNode y) ()))))
!(assertEqual (continScoreDetails (regressionQuotient)
   (mkITable ((0 6) (0 3) (1 2)) (feature_name y target)) squared_error 0.0)
   (mkContinScore (mkCscore -1.0 3 0.0 0.0 -1.0) (mkBScore (-1.0 0.0))))
;; The first loss overflows. Scoring continues until the second prediction divides by zero.
!(assertEqual (continScoreTree (regressionQuotient)
   (mkITable ((1e20 6) (1 0) (0 2)) (feature_name y target)) squared_error 0.0)
   (mkCEvalError "DivisionByZero"))

;; Measured with MOSES f88ccd327 (contin_bscore, sum_bscore and behave_cscore).
;; Each row fits binary32. Only the final conversion of the accumulated sum overflows.
!(assertEqual
  (continScoreDetails (regressionFeatureTree)
    (mkITable ((2e38 2e38) (0 0)) (feature_name target)) abs_error 0.0)
  (mkContinScore (mkCscore (py-call (float -inf)) 1 0.0 0.0 (py-call (float -inf)))
                 (mkBScore (-1.9999999360571385e+38 -1.9999999360571385e+38))))

;; Double accumulation preserves the two unit losses at the binary32 precision boundary.
!(assertEqual
  (continScoreTree (regressionFeatureTree)
    (mkITable ((16777216 1 1) (0 0 0)) (feature_name target)) abs_error 0.0)
  (mkCscore -16777218.0 1 0.0 0.0 -16777218.0))

;; An infinite loss does not discard subsequent row scores or the complexity penalty.
!(assertEqual
  (continScoreDetails (regressionFeatureTree)
    (mkITable ((1e20 2) (0 3)) (feature_name target)) squared_error 0.5)
  (mkContinScore (mkCscore (py-call (float -inf)) 1 0.5 0.0 (py-call (float -inf)))
                 (mkBScore ((py-call (float -inf)) -1.0))))

;; Two finite binary64 values can overflow during subtraction.
!(assertEqual
  (continScoreTree (regressionFeatureTree)
    (mkITable ((1e308) (-1e308)) (feature_name target)) abs_error 0.0)
  (mkCscore (py-call (float -inf)) 1 0.0 0.0 (py-call (float -inf))))

;; Isolate overflow in the coefficient, the penalty product and the final subtraction.
!(assertEqual
  (continScoreTree (regressionFeatureTree)
    (mkITable ((1) (3)) (feature_name target)) squared_error 1e308)
  (mkCscore -4.0 1 (py-call (float inf)) 0.0 (py-call (float -inf))))
!(assertEqual
  (continScoreTree (mkTree (mkNode c_add) ((regressionFeatureTree) (regressionFeatureTree)))
    (mkITable ((2) (3)) (feature_name target)) squared_error 2e38)
  (mkCscore -1.0 2 (py-call (float inf)) 0.0 (py-call (float -inf))))
!(assertEqual
  (continScoreTree (regressionFeatureTree)
    (mkITable ((2e38) (0)) (feature_name target)) abs_error 2e38)
  (mkCscore -1.9999999360571385e+38 1 1.9999999360571385e+38 0.0 (py-call (float -inf))))

;; Classic multiplies zero complexity by the rounded infinite coefficient, giving NaN.
!(assertEqual
  (let (mkCscore $raw $cost $penalty $diversity $net)
       (continScoreTree (mkTree (mkNode c_mul) ((regressionConstant 0) (regressionFeatureTree)))
         (mkITable ((1) (3)) (feature_name target)) squared_error 1e308)
    ($raw $cost (isnan-math $penalty) (isnan-math $net)))
  (-9.0 0 True True))
