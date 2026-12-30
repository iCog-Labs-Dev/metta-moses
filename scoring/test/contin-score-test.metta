!(import! &self ../../deme/demeSpaceName.py)
!(import! &self ../../moses-imports)
!(import! &self ../../representation/tests/contin-test-helpers)

(= (regressionCSV $target)
   (parse (py-call (csv_helper.load_table_result "scoring/test/fixtures/regression.csv" $target))))

(= (regressionFeatureTree) (mkTree (mkNode feature_name) ()))
(= (regressionConstant $value) (mkTree (mkNode $value) ()))

!(assertEqual (regressionCSV "target") (mkITable ((2.0 5.0) (3.0 3.0)) (feature_name target)))

;; Classic contin_bscore gives one negative loss per row, then sums the losses.
!(assertEqual
   (continScoreTree (regressionFeatureTree)
                    (regressionCSV "target") squared_error 0.5)
   (mkCscore -5.0 1 0.5 0.0 -5.5))
!(assertEqual
   (second (continBscore (regressionFeatureTree)
                         (mkContinCtx (regressionCSV "target") squared_error 0.5)))
   (mkBScore (-1.0 -4.0)))
!(assertEqual
   (continScoreTree (regressionFeatureTree)
                    (regressionCSV "target") abs_error 0.0)
   (mkCscore -3.0 1 0.0 0.0 -3.0))
!(assertEqual
   (second (continBscore (regressionFeatureTree)
                         (mkContinCtx (regressionCSV "target") abs_error 0.0)))
   (mkBScore (-1.0 -2.0)))
!(assertEqual (continScoreTree (regressionConstant 3) (regressionCSV "target") squared_error 0.0)
              (mkCscore 0.0 1 0.0 0.0 0.0))
!(assertEqual (size-atom (collapse (continScoreTree (regressionFeatureTree) (regressionCSV "target") squared_error 0.0))) 1)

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

;; Direct scoring uses one cache per feature table. Reset it when the fixture changes.
!(resetContinSubtreeCache)
!(assertEqual (continScoreTree (regressionConstant 1e308) (mkITable ((0)) (y)) abs_error 1e308)
              (mkCscore (py-call (float -inf)) 1 (py-call (float inf)) 0.0 (py-call (float -inf))))
!(resetContinSubtreeCache)
!(assertEqual (continScoreTree (regressionConstant 3) (mkITable ((3 3)) (y)) squared_error 0.0)
              (mkCscore 0.0 1 0.0 0.0 0.0))

(= (malformedRegressionCSV)
   (parse (py-call (csv_helper.load_table_result "scoring/test/fixtures/malformed-regression.csv" "target"))))

!(assertEqual (case (malformedRegressionCSV) (((mkCEvalError $reason) False) ($table True))) False)
!(assertEqual (continScoreTree (regressionFeatureTree) (malformedRegressionCSV) squared_error 0.0)
              (malformedRegressionCSV))

!(resetContinSubtreeCache)
;; Classic charges one for division and each leaf, while a first-factor zero
;; makes the product subtree cost zero.
!(assertEqual (continScoreTree
                (mkTree (mkNode c_add)
                  ((mkTree (mkNode c_div) ((regressionConstant 6) (regressionConstant 2)))
                   (mkTree (mkNode c_mul) ((regressionConstant 0) (regressionFeatureTree)))))
                (regressionCSV "target") squared_error 1.0)
              (mkCscore 0.0 3 3.0 0.0 -3.0))

;; complexity.cc:74-109 counts each leaf unless the first factor is a literal zero.
!(assertEqual
   (continScoreTree (mkTree (mkNode c_mul) ((regressionConstant 2) (regressionFeatureTree)))
                    (regressionCSV "target") squared_error 0.5)
   (mkCscore -50.0 2 1.0 0.0 -51.0))
!(assertEqual
   (second (continBscore (mkTree (mkNode c_mul) ((regressionConstant 2) (regressionFeatureTree)))
                         (mkContinCtx (regressionCSV "target") squared_error 0.5)))
   (mkBScore (-1.0 -49.0)))
!(assertEqual (continTreeComplexity
    (mkTree (mkNode c_mul) ((regressionFeatureTree) (regressionConstant 0)))) 2)
!(assertEqual (continTreeComplexity
    (mkTree (mkNode c_mul) ((regressionConstant 0) (regressionFeatureTree)))) 0)
!(assertEqual (continTreeComplexity
    (mkTree (mkNode c_mul) ((mkTree (mkNode c_sin) ((regressionFeatureTree))) (regressionConstant 3)))) 3)

!(resetContinSubtreeCache)
;; The local C++ loss probe at f88ccd327 returned this binary32 contribution.
!(assertEqual
   (continScoreTree (regressionConstant 3.1)
                    (mkITable ((3.0)) (target)) squared_error 0.0)
   (mkCscore -0.009999999776482582 1 0.0 0.0 -0.009999999776482582))
!(assertEqual
   (second (continBscore (regressionConstant 3.1)
                         (mkContinCtx (mkITable ((3.0)) (target)) squared_error 0.0)))
   (mkBScore (-0.009999999776482582)))
!(assertEqual (continScoreTree (regressionConstant 1e20) (mkITable ((3.0)) (target)) squared_error 0.0)
              (mkCscore (py-call (float -inf)) 1 0.0 0.0 (py-call (float -inf))))
;; Zero numerators skip the denominator independently for each row.
(= (regressionQuotient)
   (mkTree (mkNode c_div) ((regressionFeatureTree) (mkTree (mkNode y) ()))))
!(resetContinSubtreeCache)
!(assertEqual
   (continScoreTree (regressionQuotient)
                    (mkITable ((0 6) (0 3) (1 2)) (feature_name y target)) squared_error 0.0)
   (mkCscore -1.0 3 0.0 0.0 -1.0))
!(assertEqual
   (second (continBscore (regressionQuotient)
                         (mkContinCtx (mkITable ((0 6) (0 3) (1 2)) (feature_name y target)) squared_error 0.0)))
   (mkBScore (-1.0 0.0)))
!(resetContinSubtreeCache)
;; The first loss overflows. Scoring continues until the second prediction divides by zero.
!(assertEqual (continScoreTree (regressionQuotient)
   (mkITable ((1e20 6) (1 0) (0 2)) (feature_name y target)) squared_error 0.0)
   (mkCEvalError "DivisionByZero"))

!(resetContinSubtreeCache)
;; Measured with MOSES f88ccd327 (contin_bscore, sum_bscore and behave_cscore).
;; Each row fits binary32. Only the final conversion of the accumulated sum overflows.
!(assertEqual
   (continScoreTree (regressionFeatureTree)
                    (mkITable ((2e38 2e38) (0 0)) (feature_name target)) abs_error 0.0)
   (mkCscore (py-call (float -inf)) 1 0.0 0.0 (py-call (float -inf))))
!(assertEqual
   (second (continBscore (regressionFeatureTree)
                         (mkContinCtx (mkITable ((2e38 2e38) (0 0)) (feature_name target)) abs_error 0.0)))
   (mkBScore (-1.9999999360571385e+38 -1.9999999360571385e+38)))

!(resetContinSubtreeCache)
;; Double accumulation preserves the two unit losses at the binary32 precision boundary.
!(assertEqual
  (continScoreTree (regressionFeatureTree)
    (mkITable ((16777216 1 1) (0 0 0)) (feature_name target)) abs_error 0.0)
  (mkCscore -16777218.0 1 0.0 0.0 -16777218.0))

!(resetContinSubtreeCache)
;; An infinite loss does not discard subsequent row scores or the complexity penalty.
!(assertEqual
   (continScoreTree (regressionFeatureTree)
                    (mkITable ((1e20 2) (0 3)) (feature_name target)) squared_error 0.5)
   (mkCscore (py-call (float -inf)) 1 0.5 0.0 (py-call (float -inf))))
!(assertEqual
   (second (continBscore (regressionFeatureTree)
                         (mkContinCtx (mkITable ((1e20 2) (0 3)) (feature_name target)) squared_error 0.5)))
   (mkBScore ((py-call (float -inf)) -1.0)))

!(resetContinSubtreeCache)
;; Two finite binary64 values can overflow during subtraction.
!(assertEqual
  (continScoreTree (regressionFeatureTree)
    (mkITable ((1e308) (-1e308)) (feature_name target)) abs_error 0.0)
  (mkCscore (py-call (float -inf)) 1 0.0 0.0 (py-call (float -inf))))

!(resetContinSubtreeCache)
;; Isolate overflow in the coefficient, the penalty product and the final subtraction.
!(assertEqual
  (continScoreTree (regressionFeatureTree)
    (mkITable ((1) (3)) (feature_name target)) squared_error 1e308)
  (mkCscore -4.0 1 (py-call (float inf)) 0.0 (py-call (float -inf))))
!(resetContinSubtreeCache)
!(assertEqual
  (continScoreTree (mkTree (mkNode c_add) ((regressionFeatureTree) (regressionFeatureTree)))
    (mkITable ((2) (3)) (feature_name target)) squared_error 2e38)
  (mkCscore -1.0 2 (py-call (float inf)) 0.0 (py-call (float -inf))))
!(resetContinSubtreeCache)
!(assertEqual
  (continScoreTree (regressionFeatureTree)
    (mkITable ((2e38) (0)) (feature_name target)) abs_error 2e38)
  (mkCscore -1.9999999360571385e+38 1 1.9999999360571385e+38 0.0 (py-call (float -inf))))

!(resetContinSubtreeCache)
;; Classic multiplies zero complexity by the rounded infinite coefficient, giving NaN.
!(assertEqual
  (let (mkCscore $raw $cost $penalty $diversity $net)
       (continScoreTree (mkTree (mkNode c_mul) ((regressionConstant 0) (regressionFeatureTree)))
         (mkITable ((1) (3)) (feature_name target)) squared_error 1e308)
    ($raw $cost (isnan-math $penalty) (isnan-math $net)))
  (-9.0 0 True True))

;; The initial instance reserves complete slices, including knobs with different depths.
!(assertEqual
  (let* (($a (mkContinSpec 10.0 2.0 1.0 1))
         ($b (mkContinSpec -2.0 1.0 2.0 3)))
    (createInitialInstance
      (mkContinMp (($a (mkCTK $a 0))
                   ($b (mkCTK $b 1))))))
  (0 0 0 0))

!(resetContinSubtreeCache)
;; The optimizer keeps infinite scores. Evaluation errors still receive the worst score.
!(assertEqual
  (getCscore (regressionFeatureTree)
    (mkContinCtx (mkITable ((1e20 2) (0 3)) (feature_name target)) squared_error 0.5))
  (mkCscore (py-call (float -inf)) 1 0.5 0.0 (py-call (float -inf))))
!(resetContinSubtreeCache)
!(assertEqual
  (getCscore (mkTree (mkNode c_exp) ((regressionFeatureTree)))
    (mkContinCtx (mkITable ((1000) (0)) (feature_name target)) squared_error 0.0))
  (worstCscore))

!(resetContinSubtreeCache)
;; Test the optimizer boundary with a decoded x+0. The scored tree reduces to x.
(= (scoreTestRep)
   (testContinRep (mkTree (mkNode c_add) ((regressionFeatureTree) (regressionConstant 0))) 1 2 2))
;; Use the same target and loss as the fixture at the top of this file.
(= (scoreTestContext) (mkContinCtx (regressionCSV "target") squared_error 0.5))

;; The shared entry point must return the fixture's continuous score exactly once.
!(assertEqual
   (collapse (getCscore (scoreTestContext) (regressionFeatureTree) 0.0 &bscoreCache))
   ((mkCscore -5.0 1 0.5 0.0 -5.5)))

;; Classic behave_cscore.cc:63-85 assigns the worst score to failed candidates.
!(assertEqual (getCscore
                (mkTree (mkNode c_div) ((regressionConstant 1) (regressionConstant 0)))
                (scoreTestContext))
              (worstCscore))
!(assertEqual (getCscore (mkCEvalError "InvalidInstance") (scoreTestContext))
              (worstCscore))
!(assertEqual (getCandidate (scoreTestRep) regression (mkInst (0 0)) (scoreTestContext))
              (regressionFeatureTree))
!(assertEqual (transform (mkSInstSet ((mkSInst (mkPair (mkInst (0 0)) (worstCscore)))))
                         (scoreTestRep) regression (scoreTestContext) 0.0)
              (mkSInstSet ((mkSInst (mkPair (mkInst (0 0)) (mkCscore -5.0 1 0.5 0.0 -5.5))))))
;; Distinct inactive tails produce the same tree. The shared cache charges one evaluation.
!(assertEqual
  (let* (($_clear (resetCandidateScoreCache))
         ($batch (mkSInstSet ((mkSInst (mkPair (mkInst (0 0)) (worstCscore)))
                              (mkSInst (mkPair (mkInst (0 1)) (worstCscore))))))
         ($result (transformIncremental $batch (scoreTestRep) regression (scoreTestContext)))
         ($_reset (resetCandidateScoreCache)))
    $result)
  ((mkSInstSet ((mkSInst (mkPair (mkInst (0 0)) (mkCscore -5.0 1 0.5 0.0 -5.5)))
                (mkSInst (mkPair (mkInst (0 1)) (mkCscore -5.0 1 0.5 0.0 -5.5))))) 1))
;; Merge only scored programs with a valid behavioral vector.
!(assertEqual
  (demeToTrees (scoreTestRep)
    (mkSInstSet ((mkSInst (mkPair (mkInst (0 9)) (worstCscore)))
                 (mkSInst (mkPair (mkInst (0 0)) (mkCscore -5.0 1 0.5 0.0 -5.5)))))
    regression (scoreTestContext))
  ((mkExemplar (regressionFeatureTree) regression (mkCscore -5.0 1 0.5 0.0 -5.5) (mkBScore (-1.0 -4.0)))))

;; Check the optimizer parameters and reuse the three-argument scoring probe.
(= (scoreInitialProbe $deme $context $initial (mkParams continScoreTree $target))
   (scoreInitialProbe $deme $context $initial))

;; Score only the default instance through the production incremental dispatcher.
;; $deme -- Test deme prepared by shared expansion.
;; $context -- Continuous scoring context.
;; $initial -- Initial instance from the knob map.
;; Returns: The optimizer result with the measured evaluation count.
(= (scoreInitialProbe $deme $context $initial)
   (let* (($set (mkSInstSet ((mkSInst (mkPair $initial (worstCscore))))))
          (((mkSInstSet $rows) $count)
           (transformIncremental $set (getDemeRep $deme) (getDemeId $deme) $context))
          ($_ (setDemeInstances $deme $rows)))
     ($initial $deme (False False False $initial 0 0 (worstCscore) 0 $count 0 1))))

;; Use numStr for the ID as in deme-id-creation-test.metta. Score x+0 once and return x with both scores.
!(assertEqual
   (let* (($_clear (resetCandidateScoreCache))
          ($ctx (scoreTestContext))
          ($seed (mkTree (mkNode c_add) ((regressionFeatureTree) (regressionConstant 0))))
          ($exemplar (mkExemplar $seed seed (worstCscore) (mkBScore ())))
          ((($deme) $count) (expandSelectedExemplarCounted $exemplar 0 1 $ctx 0 scoreInitialProbe 1))
          ($best (rawBestExemplarFromDeme $deme (mergeContextFor $ctx)))
          ($_reset (resetCandidateScoreCache)))
     ($count $best))
   (1 (mkExemplar (regressionFeatureTree) (mkDemeId (numStr 1)) (mkCscore -5.0 1 0.5 0.0 -5.5) (mkBScore (-1.0 -4.0)))))

;; The last label always identifies the target, including tables with no features.
!(assertEqual (getCandidate (testContinRep (regressionConstant 3) 1 2 2)
                regression (mkInst (0 0)) (mkContinCtx (mkITable ((3 3)) (target)) squared_error 0.0))
              (regressionConstant 3.0))
!(assertEqual (getCandidate (scoreTestRep) regression (mkInst (0 0))
                (mkContinCtx (malformedRegressionCSV) squared_error 0.0))
              (malformedRegressionCSV))

;; Classic reduces exp(log(x)) and x+0 to the same tree. The second batch reuses the first score.
!(assertEqual
  (let* (($_clear (resetCandidateScoreCache))
         ($ctx (scoreTestContext))
         ($seed (mkTree (mkNode c_exp) ((mkTree (mkNode c_log) ((regressionFeatureTree))))))
         ($rep (testContinRep $seed 1 2 2))
         ($first (mkSInstSet ((mkSInst (mkPair (mkInst ()) (worstCscore))))))
         ($next (mkSInstSet ((mkSInst (mkPair (mkInst (0 0)) (worstCscore))))))
         (($scored $count) (transformIncremental $first $rep regression $ctx))
         (($cached $extra) (transformIncremental $next (scoreTestRep) regression $ctx))
         ($_reset (resetCandidateScoreCache)))
    ($count $extra $cached))
  (1 0 (mkSInstSet ((mkSInst (mkPair (mkInst (0 0)) (mkCscore -5.0 1 0.5 0.0 -5.5)))))))

;; A counted batch shares the prepared feature table and targets with the merge.
;; Classic contin_bscore stores these separately (bscores.h).
!(assertEqual
   (let* (($_clear (resetCandidateScoreCache))
          ($batch (mkSInstSet ((mkSInst (mkPair (mkInst (0 0)) (worstCscore))))))
          (($scored $count) (transformIncremental $batch (scoreTestRep) regression (scoreTestContext)))
          ($prepared (mkContinCtx (mkContinData (mkITable ((2.0 5.0)) (feature_name)) (3.0 3.0) 2) squared_error 0.5))
          ($cached (cachedCandidateScore $prepared (regressionFeatureTree)))
          ($trees (demeToTrees (scoreTestRep) $scored regression $prepared))
          ($_reset (resetCandidateScoreCache)))
     ($count $cached $trees))
   (1 (mkCscore -5.0 1 0.5 0.0 -5.5)
      ((mkExemplar (regressionFeatureTree) regression (mkCscore -5.0 1 0.5 0.0 -5.5) (mkBScore (-1.0 -4.0))))))

;; With no features, the target column still determines the number of rows.
!(assertEqual (prepareContinTable (mkITable ((3 3)) (target)))
              (mkContinData (mkITable () ()) (3 3) 2))
;; Reject a bad target before evaluating even a constant candidate.
!(assertEqual (prepareContinTable (mkITable ((1 2) (3 bad)) (x target))) (mkCEvalError "InvalidTable"))

;; The fast sorter must follow composite_score::operator< even at negative infinity.
!(assertEqual
   (let* (($bad (mkSInst (mkPair (mkInst (0)) (mkCscore 0 0 0 0 (py-call (float nan))))))
          ($low (mkSInst (mkPair (mkInst (1)) (mkCscore 0 1 0 0 (py-call (float -inf))))))
          ((mkSInstSet $sorted) (sortDeme (mkSInstSet ($bad $low)))))
     (List.map getInst $sorted))
   ((mkInst (1)) (mkInst (0))))

;; Diagnostics count x + 0 as x, just like the score cache and the merge.
!(assertEqual
   (let* (($deme (createDemeSpace (scoreTestRep) (mkDemeId "diagnostic")))
          ($_ (setDemeInstances $deme ((mkSInst (mkPair (mkInst (0 0)) (worstCscore)))))))
     (diagnosticDemeTrees ($deme) (scoreTestContext)))
   ((regressionFeatureTree)))
