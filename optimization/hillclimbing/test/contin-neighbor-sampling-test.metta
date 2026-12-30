!(import! &self ../../../deme/demeSpaceName.py)
!(import! &self ../../../moses-imports)
!(import! &self ../../../representation/tests/contin-test-helpers)

;; The sampler needs only the compact knob map.
(= (neighborTestMap (mkRep (mkKbMap $map) $tree)) $map)

;; Build a zero coefficient for a single regression feature.
;; $depth -- Number of trits reserved for the coefficient.
;; Returns: The representation of 0 * x.
(= (neighborTestRep $depth)
   (testContinRep (mkTree (mkNode c_mul) ((continLeafTree 0) (continLeafTree x))) 1.0 2.0 $depth))

;; Classic vary_n_knobs at f88ccd327. Extend, flip or remove the last move.
!(assertEqual (generateAllInNeighborhoodForContin (neighborTestMap (neighborTestRep 3)) (mkInst (0 2 1)) 1)
              ((mkInst (1 0 0)) (mkInst (2 0 0))))
!(assertEqual (generateAllInNeighborhoodForContin (neighborTestMap (neighborTestRep 3)) (mkInst (2 1 0)) 1)
              ((mkInst (2 1 1)) (mkInst (2 1 2)) (mkInst (2 2 0)) (mkInst (2 0 0)) (mkInst (1 1 0))))
!(assertEqual (generateAllInNeighborhoodForContin (neighborTestMap (neighborTestRep 3)) (mkInst (2 1 2)) 1)
              ((mkInst (2 1 1)) (mkInst (2 1 0)) (mkInst (2 2 2)) (mkInst (1 1 2))))
!(assertEqual (generateAllInNeighborhoodForContin (neighborTestMap (neighborTestRep 3)) (mkInst (3 0 0)) 1)
              (mkCEvalError "InvalidInstance"))

;; Classic counts four information bits for two continuous knobs of any depth.
;; Returns: A two-knob sum with two trits per knob.
(= (twoKnobRep)
   (testContinRep (mkTree (mkNode c_add) ((continLeafTree 0) (continLeafTree 1))) 1.0 2.0 2))

!(assertEqual (let (mkRep (mkKbMap $map) $tree) (twoKnobRep)
                ((estimateNeighborhood 1 $map) (estimateNeighborhood 2 $map)))
              (8 6))

;; Measured with classic vary_n_knobs at f88ccd327, including removal of both moves.
!(assertEqual (generateAllInNeighborhoodForContin (neighborTestMap (neighborTestRep 3)) (mkInst (2 1 0)) 2)
              ((mkInst (2 2 1)) (mkInst (2 2 2)) (mkInst (1 1 1)) (mkInst (1 1 2))
               (mkInst (1 2 0)) (mkInst (1 0 0)) (mkInst (0 0 0))))
!(assertEqual (generateAllInNeighborhoodForContin (neighborTestMap (twoKnobRep)) (mkInst (0 0 0 0)) 1)
              ((mkInst (0 0 1 0)) (mkInst (0 0 2 0)) (mkInst (1 0 0 0)) (mkInst (2 0 0 0))))

;; Moves after Stop have no effect. Store both offspring as one canonical instance.
!(assertEqual
   (let* (($deme (createDemeSpace (neighborTestRep 3) (mkDemeId "continuous-crossover")))
          ($a (initInstScore (mkInst (2 0 1))))
          ($b (initInstScore (mkInst (2 0 2)))))
     (mergeOffspring $deme ($a) ($b) ()))
   ((mkSInstSet ((initInstScore (mkInst (2 0 0))))) 1))

;; Classic contin_bscore uses a relative gain of 0.0001 even for small errors.
!(assertEqual ((scoreImproved -0.001 -0.002 (param continMinImprovement))
               (scoreImproved -9999.5 -10000 (param continMinImprovement)))
              (True False))

;; Run the shared optimizer with one input row and a finite scorer budget.
;; $target -- Desired coefficient when x is one.
;; $budget -- Maximum new scorer calls for this deme.
;; $id -- Distinct space name for the test.
;; Returns: The selected center, best raw score and actual evaluation count.
(= (checkContinuousHillClimb $target $budget $id)
   (let* (($_cache (resetCandidateScoreCache))
          ($_columns (resetContinSubtreeCache))
          ($previous (get-state &localEvalLimit))
          ($_set (change-state! &localEvalLimit $budget))
          ($deme (createDemeSpace (neighborTestRep 2) (mkDemeId $id)))
          ($context (mkContinCtx (mkITable ((1) ($target)) (x y)) squared_error 0.0))
          (($center $done $state) (hillClimbing $deme $context (mkInst (0 0))))
          ($_restore (change-state! &localEvalLimit $previous)))
     ($center (bestRawDeme $done) (hillStateEvaluationCount $state))))

;; Stop scores -1 and Right scores 0 for target x. Two Right moves produce 1 + 2.
!(assertEqual (checkContinuousHillClimb 1 3 "continuous-search") ((mkInst (2 0)) 0.0 3))
!(assertEqual (checkContinuousHillClimb 1 1 "continuous-budget") ((mkInst (0 0)) -1.0 1))
!(assertEqual (checkContinuousHillClimb 1 0 "continuous-zero-budget") ((mkInst (0 0)) () 0))
!(assertEqual (checkContinuousHillClimb 3 10 "continuous-second-step") ((mkInst (2 2)) 0.0 5))

;; The gain from coefficient 1 to 0.5 is smaller than the Boolean cutoff. The winner remains (2 1).
;; Classic f88ccd327 also visits (1 2). Crossover reaches it by combining the earlier (2 2) with (1 1).
;; Dropping the earlier parent stopped the search at six calls. Only the new (1 2) costs a seventh call.
!(assertEqual (let ($center $raw $count) (checkContinuousHillClimb 0.6 20 "continuous-small-gain")
                ($center $count))
              ((mkInst (2 1)) 7))

;; The requested score of -4 stops the search after it finds coefficient 1.
!(assertEqual
   (let* (($_cache (resetCandidateScoreCache))
          ($deme (createDemeSpace (neighborTestRep 2) (mkDemeId "continuous-target")))
          ($context (mkContinCtx (mkITable ((1) (3)) (x y)) squared_error 0.0))
          (($done $count) (optimizeDemeCounted $deme (optimizerContextFor $context -4) hillClimbing 10)))
     ((bestRawDeme $done) $count (get-state &localEvalLimit)))
   (-4.0 3 -1))

;; A feature without numeric constants has no neighbors.
!(assertEqual
   (let* (($_cache (resetCandidateScoreCache))
          ($rep (testContinRep (continLeafTree x) 1 2 2))
          ($deme (createDemeSpace $rep (mkDemeId "continuous-fixed")))
          ($context (mkContinCtx (mkITable ((1) (3)) (x y)) squared_error 0.0))
          (($center $done $state) (hillClimbing $deme $context (mkInst ()))))
     ($center (bestRawDeme $done) (hillStateEvaluationCount $state)))
   ((mkInst ()) -4.0 1))

;; Reject a starting trit outside the range 0 through 2 before scoring.
!(assertEqual
   (let* (($deme (createDemeSpace (neighborTestRep 2) (mkDemeId "continuous-invalid")))
          ($context (mkContinCtx (mkITable ((1) (3)) (x y)) squared_error 0.0)))
     (hillClimbing $deme $context (mkInst (1 5))))
   (mkCEvalError "InvalidInstance"))

;; The center and four neighbors cost five calls. One crossover combines x and y into x + y.
!(change-state! &savedMinXover (param minXoverNeighbors))
!(set-param minXoverNeighbors 1)
!(assertEqual
   (let* (($_cache (resetCandidateScoreCache))
          ($left (mkTree (mkNode c_mul) ((continLeafTree 0) (continLeafTree x))))
          ($right (mkTree (mkNode c_mul) ((continLeafTree 0) (continLeafTree y))))
          ($rep (testContinRep (mkTree (mkNode c_add) ($left $right)) 1 2 1))
          ($deme (createDemeSpace $rep (mkDemeId "continuous-sum")))
          ($context (mkContinCtx (mkITable ((0 1) (1 0) (1 1)) (x y target)) squared_error 0.0))
          (($done $count) (optimizeDemeCounted $deme (optimizerContextFor $context 0) hillClimbing 6)))
     ((bestRawDeme $done) $count (size-atom (getDemeInstances $done))))
   (0.0 6 6))
!(set-param minXoverNeighbors (get-state &savedMinXover))

!(change-state! &savedCrossover (param hcCrossover))
!(change-state! &savedWiden (param hcWidenSearch))
!(set-param hcCrossover False)
!(set-param hcWidenSearch True)

;; Both factors must move to make 0 * 0 equal 1. The nine rows reduce to 0, 1 and -1.
!(assertEqual
   (let* (($_cache (resetCandidateScoreCache))
          ($rep (testContinRep (mkTree (mkNode c_mul) ((continLeafTree 0) (continLeafTree 0))) 1 2 1))
          ($deme (createDemeSpace $rep (mkDemeId "continuous-wider")))
          ($context (mkContinCtx (mkITable ((1)) (target)) squared_error 0.0))
          (($center $done $state) (hillClimbing $deme $context (mkInst (0 0)))))
     ((bestRawDeme $done) (hillStateEvaluationCount $state) (size-atom (getDemeInstances $done))))
   (0.0 3 9))

!(set-param hcWidenSearch False)
!(change-state! &savedLinear (param linearRegression))
!(change-state! &savedIgnore (param ignoreOps))
!(change-state! &savedDepth (param continDepth))
!(set-param linearRegression False)
!(set-param ignoreOps (quote (c_sin c_log c_exp c_div)))
!(set-param continDepth 2)

;; Measured on PeTTa. Starting at x finds x * (x + 1) in seven calls. Check an unseen input.
!(assertEqual
   (let* (($_cache (resetCandidateScoreCache))
          ($_cols (resetContinSubtreeCache))
          ($seed (mkExemplar (continLeafTree x) seed (worstCscore) (mkBScore ())))
          ($context (mkContinCtx (mkITable ((3 4) (12 20)) (x target)) squared_error 0.0))
          ((($deme) $count) (expandSelectedExemplarCounted $seed 0 1 $context 0 hillClimbing 20))
          ((mkExemplar $best $id $score $bscore) (rawBestExemplarFromDeme $deme $context)))
     ($count (bestRawDeme $deme) (continEval $best ((x 5)))))
   (7 0.0 30.0))

!(set-param continDepth (get-state &savedDepth))
!(set-param ignoreOps (get-state &savedIgnore))
!(set-param linearRegression (get-state &savedLinear))
!(set-param hcWidenSearch (get-state &savedWiden))
!(set-param hcCrossover (get-state &savedCrossover))

;; Classic f88ccd327 finds a = -0.5 for sin(a * x + z) = sin(3.45).
;; At center 21, crossover needs 22 and 20 from earlier steps as well as the new parent 11.
;; Classic visits 16 rows. MeTTa stores seven distinct vectors and calls the scorer seven times.
!(assertEqual
   (let* (($_cache (resetCandidateScoreCache))
          ($_cols (resetContinSubtreeCache))
          ($term (mkTree (mkNode c_mul) ((continLeafTree 0) (continLeafTree x))))
          ($sum (mkTree (mkNode c_add) ($term (continLeafTree z))))
          ($rep (testContinRep (mkTree (mkNode c_sin) ($sum)) 1.0 2.0 2))
          ($deme (createDemeSpace $rep (mkDemeId "continuous-revisited-parents")))
          ($context (mkContinCtx (mkITable ((2.1) (4.5) (-0.30354151270842933)) (x z y)) squared_error 0.0))
          ($previous (get-state &localEvalLimit))
          ($_limit (change-state! &localEvalLimit 20))
          (($center $done $state) (hillClimbing $deme $context (mkInst (0 0))))
          ($_restore (change-state! &localEvalLimit $previous))
          ($instances (List.map getInst (getDemeInstances $done))))
     ($center (bestRawDeme $done) (hillStateEvaluationCount $state)
      (size-atom $instances) (size-atom (unique-atom $instances))))
   ((mkInst (1 2)) 0.0 7 7 7))

;; A one-row allowance after the center samples one neighbor in either direction.
!(assertEqual (let ($center $raw $count) (checkContinuousHillClimb 1 2 "continuous-sampled") $count) 2)

;; Each draw extends the first knob and flips or removes the last move of the second.
!(assertEqual
   (let* (((mkRep $map $tree) (twoKnobRep))
          ($samples (sampleFromNeighborhood 6 2 $map (mkInst (0 0 1 2))))
          ($allowed ((mkInst (1 0 1 0)) (mkInst (2 0 1 0)) (mkInst (1 0 1 1)) (mkInst (2 0 1 1)))))
     ((size-atom $samples) (filter-atom $samples $row (not (once (is-member $row $allowed))))))
   (6 ()))

;; The first valid score must replace NaN, including a loss that overflowed.
;; Follow the ordering from composite_score::operator< in types.cc.
!(assertEqual
   (let $nan (py-call (float nan))
     ((scoreImproved (py-call (float -inf)) $nan (param continMinImprovement))
      (scoreImproved $nan 0 (param continMinImprovement))
      (scoreImproved 0 (py-call (float -inf)) (param continMinImprovement))))
   (True False True))
