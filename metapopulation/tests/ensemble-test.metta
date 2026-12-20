!(import! &self ../../deme/demeSpaceName.py)
!(import! &self ../../moses-imports)

;; Make an exemplar for a leaf. $score is its raw composite score and $bscore is the vector payload.
(= (boostCandidate $label $score $bscore)
   (mkExemplar (mkTree (mkNode $label) ()) (mkDemeId "test")
     (mkCscore $score 0 0 0 $score) (mkBScore $bscore)))

;; One wrong assignment starts with error 1/4. Classic boosts it by sqrt(3).
!(assertEqual
   (let* (($candidate (boostCandidate A -1 (0 0 0 -1)))
          ((mkEnsemble $members $weights $tol)
           (addAdaBoost (mkEnsemble () (1.0 1.0 1.0 1.0) 0.000001) ($candidate) 1))
          ($error (getError (getExemplarBScore $candidate) $weights)))
     ((size-atom $members) (< (abs-math (- $error 0.4330127)) 0.000001)))
   (1 True))

;; Updating weights requires exactly one loss per weight.
!(assertEqual
   (map-atom ((0) (0 -1 0)) $scores
     (case (updateAdaBoostWeights (1.0 1.0) (mkBScore $scores) 2.0)
       (((Error $source $message) $message) ($other UnexpectedResult))))
   ("Unexpected size of weight array!" "Unexpected size of weight array!"))

;; Promotion returns the array error if the loss vector has trailing entries.
!(assertEqual
   (case (addAdaBoost (mkEnsemble () (1.0 1.0 1.0 1.0) 0.000001)
           ((boostCandidate A -1 (0 0 0 -1 0))) 1)
     (((Error $source $message) $message) ($other UnexpectedResult)))
   "Unexpected size of weight array!")

;; A perfect candidate replaces the entire ensemble and resets its weights.
!(assertEqual
   (let* (($old (boostCandidate A -1 (0 0 0 -1)))
          ($perfect (boostCandidate B 0 (0 0 0 0))))
     (addAdaBoost (mkEnsemble ((mkEnsembleMember $old 0.5)) (1.0 2.0 3.0 4.0) 0.000001)
       ($old $perfect) 2))
   (mkEnsemble ((mkEnsembleMember (boostCandidate B 0 (0 0 0 0)) 1.0))
     (1.0 1.0 1.0 1.0) 0.000001))

!(assertEqual
   (let $ensemble (mkEnsemble () (1.0 1.0) 0.000001)
     (== $ensemble (addAdaBoost $ensemble ((boostCandidate A -1 (0 -1))) 1)))
   True)

!(assertEqual
   (let $result (addAdaBoost (mkEnsemble () (1.0 1.0) 0.000001)
                   ((boostCandidate A -2 (-1 -1))) 1)
     (if-error $result True False))
   True)

;; Equal initial scores let the first candidate's update change only the error.
!(assertEqual
   (let* (($candidates ((boostCandidate A -1 (0 0 0 -1))
                       (boostCandidate B -1 (0 0 -1 0))))
          ($ensemble (mkEnsemble () (1.0 1.0 1.0 1.0) 0.000001))
          ((mkEnsemble $one $weights1 $tol1) (addAdaBoost $ensemble $candidates 1))
          ((mkEnsemble $two $weights2 $tol2) (addAdaBoost $ensemble $candidates 2)))
     ((size-atom $one) (size-atom $two)))
   (1 2))

;; Equal votes yield false wherever A and B disagree.
!(assertEqual
   (let* (($a (boostCandidate A 0 ()))
          ($b (boostCandidate B 0 ()))
          ($tree (getAdaBoostTree ((mkEnsembleMember $a 1.0) (mkEnsembleMember $b 1.0)))))
     (evalSubtree (preOrderExp $tree)
       (mkITable ((False False True True) (False True False True)) (A B)) 4))
   (False False False True))

!(assertEqual
   (preOrder (getAdaBoostTree ((mkEnsembleMember (boostCandidate A 0 ()) 1.0))))
   A)

;; The empty vote has the sum identity, so the model predicts false.
!(assertEqual (preOrder (getAdaBoostTree ())) (quote (greaterThanZero (plus))))

;; Export the weighted tree with its flat score on the original CTable.
!(resetSubtreeCache)
!(assertEqual
   (let* (($table (cTable ((False False True True) (False True False True) (False True True True)) (A B Out)))
          ($members ((mkEnsembleMember (boostCandidate A -1 (0 -1 0 0)) 1.0)
                     (mkEnsembleMember (boostCandidate B -1 (0 0 -1 0)) 1.0)))
          ($scorer (mkAdaBoostScorer $table (mkEnsemble $members (1.0 2.0 3.0 4.0) 0.000001))))
     (cleanedExemplar (getAdaBoostModel $scorer 0)))
   (quote ((greaterThanZero
             (plus (times 1.0 (plus -0.5 (impulse A)))
                   (times 1.0 (plus -0.5 (impulse B)))))
           -2)))

;; Rescoring keeps the tree, deme ID and behavioral vector. The merge restores archive order afterward.
!(assertEqual
   (let $archive (rescoreMetapop
          ((boostCandidate A -1 (-1 0)) (boostCandidate B -1 (0 -1))) (2.0 1.0))
     (map-atom $archive $candidate
       ((preOrder (getExemplarTree $candidate))
        (getScore (getExemplarCscore $candidate))
        (getExemplarBScore $candidate))))
   ((A -2.0 (mkBScore (-1 0))) (B -1.0 (mkBScore (0 -1)))))

;; For this OR table, either input alone selects two positive patterns.
(= (exactExpertTable)
   (cTable ((False False True True) (False True False True) (False True True True))
           (A B Out)))

;; Exact experts start with an empty ensemble, one weight per pattern and unit normalization.
!(assertEqual
   (let (mkExactExpertScorer $table $activationParams (mkEnsemble $members $weights $tolerance) $wnorm)
        (createExactExpertScorer (exactExpertTable) (0.5 1.0 1.0))
     ($activationParams $members $weights $wnorm))
   ((0.5 1.0 1.0) () (1.0 1.0 1.0 1.0) 1.0))

;; TRUE selects a negative and is skipped. A is exact even below 75% activation.
;; Dividing its two selected weights by 4 leaves raw mass 2.5 before normalization.
!(resetSubtreeCache)
!(assertEqual
   (let* (($scorer (createExactExpertScorer (exactExpertTable) (0.75 1.0 1.0)))
          ($candidate (boostCandidate A 0 ()))
          ((mkExactExpertScorer $table $params (mkEnsemble $members $weights $tolerance) $wnorm)
           (addExactExperts $scorer ((boostCandidate TRUE 1 ()) $candidate (boostCandidate B 0 ())) 1 4.0)))
     ($members (sort-atom $weights) $wnorm))
   (((mkEnsembleMember (boostCandidate A 0 ()) 1.0)) (0.4 0.4 1.6 1.6) 0.625))

;; An accepted selector needs one training weight per compressed pattern.
!(assertEqual
   (case (addExactExperts
           (mkExactExpertScorer (exactExpertTable) (0.5 1.0 1.0)
             (mkEnsemble () (1.0) 0.000001) 1.0)
           ((boostCandidate A 0 ())) 1 4.0)
     (((Error $source $message) $message) ($other UnexpectedResult)))
   "Unexpected size of weight array!")

;; Overlapping experts form an OR. Model scoring uses the original table and both unit weights.
!(assertEqual
   (let* (($scorer (createExactExpertScorer (exactExpertTable) (0.5 1.0 1.0)))
          ($updated (addExactExperts $scorer ((boostCandidate A 0 ()) (boostCandidate B 0 ())) 2 4.0)))
     (cleanedExemplar (getExactExpertModel $updated 0)))
   (quote ((OR A B) 1.0)))
