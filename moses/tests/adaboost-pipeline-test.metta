!(import! &self ../../deme/demeSpaceName.py)
!(import! &self ../../moses-imports)

;; Use four distinct inputs with unit mass. Each single-column predictor misses one input.
(= (boostFixtureTable)
   (mkITable ((False False True True) (False True False True) (False True True True)) (A B Out)))

;; Params: $label names the candidate leaf, $name gives it a deme ID, and $scorer supplies the weights.
;; Return: An optimized deme fixture with one scored instance for the given candidate.
(= (boostFixtureDeme $label $name $scorer)
   (let* (
          ($tree (mkTree (mkNode $label) ()))
          ($rep (mkRep (mkKbMap (mkDscMp ())) $tree))
          ($deme (createDemeSpace $rep (mkDemeId $name)))
          ($score (getCscore $scorer $tree 0 &bscoreCache))
          ($_ (setDemeInstances $deme ((mkSInst (mkPair (mkInst ()) $score)))))
         )
     $deme))

!(set-param problem boostFixtureTable)
!(set-param boost True)

;; The run uses the original compressed table and a row-aligned raw loss vector.
!(assertEqual
   (let* ((($context $archive $target) (problemContext))
          ($scorer (mergeContextFor $context))
          ($table (cTable (boostFixtureTable))))
     (case $scorer
       (((mkAdaBoostScorer $table (mkEnsemble () $weights $tolerance))
         ($target $weights (scoreTree $scorer (mkTree (mkNode A) ()) &bscoreCache)))
        ($other BadContext))))
   (0 (1.0 1.0 1.0 1.0) (mkBScore (0 -1 0 0))))

;; Equal composite scores put the later distinct tree B first in the shared batch.
;; Promote B once and check that A's different missed pattern is downweighted by 1/sqrt(3).
!(assertEqual
   (let* ((($context $seed $target) (problemContext))
          ($scorer (mergeContextFor $context))
          ($demes ((boostFixtureDeme A "boost101" $scorer) (boostFixtureDeme B "boost102" $scorer)))
          (($updatedScorer $archive) (mergeBoostedDemes $demes $scorer () metapopContainsTree))
          ((mkAdaBoostScorer $table (mkEnsemble $members $weights $tolerance)) $updatedScorer)
          ($other (List.head (filter-atom $archive $candidate (== (preOrder (getExemplarTree $candidate)) A))))
          ($raw (getScore (getExemplarCscore $other)))
          ($model (getAdaBoostModel $updatedScorer 0)))
     ((size-atom $members) (< (abs-math (- $raw -0.5773503)) 0.000001) (cleanedExemplar $model)))
   (1 True (B -1)))

;; The next expansion receives the previous promotion and its row weights.
!(assertEqual
   (let* ((($context $seed $target) (problemContext))
          ($first (boostFixtureDeme A "boost103" (mergeContextFor $context)))
          (($nextContext $archive $firstModel) (mergeExpansion ($first) $context () ()))
          ($second (boostFixtureDeme B "boost104" (mergeContextFor $nextContext)))
          (($finalContext $finalArchive $model) (mergeExpansion ($second) $nextContext $archive $firstModel))
          ((mkAdaBoostScorer $table (mkEnsemble $members $weights $tolerance)) (mergeContextFor $finalContext)))
     ((size-atom $members) (getExemplarBScore $model)))
   (2 (mkBScore (0 0 -1 0))))

;; Weighted scoring bypasses the run cache while the stored bscore stays raw.
!(assertEqual
   (let* (($table (cTable (boostFixtureTable)))
          ($scorer (mkAdaBoostScorer $table (mkEnsemble () (1.0 2.0 1.0 1.0) 0.000001)))
          ($context ($scorer 0))
          ($tree (mkTree (mkNode A) ()))
          ($score (getCscore $scorer $tree 0 &bscoreCache))
          ($_ (cacheCandidateScore $context $tree $score)))
     ((getScore $score) (cachedCandidateScore $context $tree)
      (scoreTree $scorer $tree &bscoreCache)))
   (-2.0 () (mkBScore (0 -1 0 0))))

;; No budget yields the current ensemble. Its empty vote predicts false.
!(set-param maxGen 0)
!(assertEqual (moses) (quote (FinalResult (((greaterThanZero (plus)) -3)))))

;; A real expansion from the default seed can return a perfect single-tree ensemble.
!(set-param problem disjunction3)
!(set-param maxGen 2)
!(set-param maxEvals 150)
!(assertEqual (let (FinalResult (($tree $score))) (moses) $score) 0)

!(assertEqual
   (let $scorer (createAdaBoostScorer (mkCTable (((True) (2 0))) (A Out) 2))
     (if-error $scorer True False))
   True)
