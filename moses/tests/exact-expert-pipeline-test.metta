!(import! &self ../../deme/demeSpaceName.py)
!(import! &self ../../moses-imports)

!(try-apply-flag --problem=pre)
!(try-apply-flag --inputFile=input.csv)
!(try-apply-flag --boost=1)
!(try-apply-flag --min-rand-input=0.5)

;; The CLI uses plain registry overrides for activation and the update factor.
;; input.csv is XOR. Its best precision at half activation is 1, and
;; classic subtracts one improvement (1/4) from the stopping target.
!(assertEqual
   (let* ((($context ($seed) $target) (problemContext))
          ($scorer (mergeContextFor $context)))
     (case $scorer
       (((mkExactExpertScorer $table $params (mkEnsemble () $weights $tolerance) $wnorm)
         ($target $params $weights $wnorm (param hcScoreImprovedThreshold)
          (getExemplarBScore $seed)))
        ($other BadContext))))
   (0.75 (0.5 1.0 1.0) (1.0 1.0 1.0 1.0) 1.0 0.25
    (mkBScore (0.0 0.0 0.0 0.0 0.0))))

;; Admission ignores the activation penalty on a narrow but exact selector.
;; The all-row selector misses two of the four input.csv targets.
!(assertEqual
   (let* ((($context $seed $target) (problemContext))
          ($scorer (mergeContextFor $context))
          ($exact (buildTree (quote (AND a (NOT b))))))
     ((getExactExpertError $scorer $exact)
      (getExactExpertError $scorer (mkTree (mkNode TRUE) ()))
      (getExactExpertError $scorer (mkTree (mkNode OR) ()))))
   (0.0 0.5 0.5))

!(assertEqual
   (let* ((($context $seed $target) (problemContext))
          ($scorer (mergeContextFor $context))
          ($tree (buildTree (quote (AND a (NOT b)))))
          ($score (scoreMaterializedTree $tree ($scorer 0)))
          ($_ (cacheCandidateScore ($scorer 0) $tree $score)))
     ((getScore $score) (cachedCandidateScore ($scorer 0) $tree)))
   (1.0 ()))

;; Build an optimized deme fixture for one selector on the supplied precision scorer.
;; $label names the leaf, and $name gives the fixture its own deme ID.
(= (exactExpertFixtureDeme $label $name $scorer)
   (let* (($tree (mkTree (mkNode $label) ()))
          ($rep (mkRep (mkKbMap (mkDscMp ())) $tree))
          ($deme (createDemeSpace $rep (mkDemeId $name)))
          ($score (getCscore $scorer $tree 0 &bscoreCache))
          ($_ (setDemeInstances $deme ((mkSInst (mkPair (mkInst ()) $score))))))
     $deme))

!(resetSubtreeCache)
!(try-apply-flag --boost-promote=2)
!(try-apply-flag --boost-expalpha=4)
;; Both rules select only positive rows and can overlap. For these tied scores,
;; compareExemplar inserts the later distinct tree B ahead of A in the shared batch.
!(assertEqual
   (let* (($itable (mkITable ((False False True True) (False True False True) (False True True True))
                             (A B Out)))
          ($table (cTable $itable))
          ($scorer (createExactExpertScorer $table (0.5 1.0 1.0)))
          ($context (False (param fsAlgo) (mkTruthTableBScore 0 4 $scorer) $itable))
          ($demes ((exactExpertFixtureDeme A "expert1" $scorer)
                   (exactExpertFixtureDeme B "expert2" $scorer)))
          (($nextContext $archive $model) (mergeExpansion $demes $context () ())))
     (case (mergeContextFor $nextContext)
       (((mkExactExpertScorer $nextTable $activationParams
          (mkEnsemble $members $weights $tolerance) $wnorm)
         (let $rescored (map-atom $archive $candidate
                            (< (abs-math (- (getScore (getExemplarCscore $candidate)) 0.7)) 0.000001))
           ((size-atom $members) $rescored (cleanedExemplar $model))))
        ($failure $failure))))
   (quote (2 (True True) ((OR B A) 1.0))))

;; One promotion slot is shared across all demes. B outranks A and its duplicate
;; from a different deme must leave the archive with only two distinct trees.
!(set-param boostPromote 1)
!(assertEqual
   (let* (($table (cTable ((False False True True) (False True False True) (False True True True)) (A B Out)))
          ($scorer (createExactExpertScorer $table (0.5 1.0 1.0)))
          ($a (exactExpertFixtureDeme A "lower-expert" $scorer))
          ($_ (setDemeInstances $a ((mkSInst (mkPair (mkInst ()) (mkCscore 1.0 1 0.0 0.25 0.75))))))
          ($b (exactExpertFixtureDeme B "higher-expert" $scorer))
          ($duplicate (exactExpertFixtureDeme B "duplicate-expert" $scorer))
          (($updated $archive) (mergeBoostedDemes ($a $b $duplicate) $scorer () metapopContainsTree)))
     ((size-atom $archive) (preOrder (getExemplarTree (getExactExpertModel $updated 0)))))
   (2 B))
!(set-param boostPromote 2)

;; Start from the empty ensemble. With zero expansions its OR selects nothing,
;; which yields the port's worst-score floor when minimum activation is positive.
!(set-param maxGen 0)
!(assertEqual
   (let (FinalResult (($tree $score))) (moses)
     ($tree (< $score -1.0e307)))
   (quote ((OR) True)))

;; A full boosted precision run uses the same CSV route, seed and hill climber.
!(set-param seed 3)
!(set-param maxGen 8)
!(set-param maxEvals 300)
!(assertEqual (let (FinalResult (($tree $score))) (moses) (>= $score 0.75)) True)

;; The classic constructor rejects positive pressure with zero minimum
;; activation, and the top-level run returns that error as-is.
!(set-param min-rand-input 0.0)
!(assertEqual
   (case (moses)
     (((Error $source $message) $message)
      ($other UnexpectedResult)))
   "Precision scorer, invalid activation bounds. The minimum activation must be greater than zero, and the maximum activation must be greater than or equal to the minimum activation.")

;; A named demo reaches the CTable check for an invalid sample-weight column.
;; The CSV loader validates its own weight header before compression.
!(set-param min-rand-input 0.5)
!(set-param inputFile "")
!(set-param scoreWeight Unknown)
!(assertEqual (moses) (Error Unknown "Unknown weight column"))
