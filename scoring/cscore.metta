;; The probability parameter p in the scoring represents the assumed probability that the model makes an error on any given data point.
;; If p is small (close to 0), it means the model is expected to be very accurate, making mistakes rarely.
;; If p is large (approaching 0.5), it means the model is expected to be less accurate, making mistakes more often (but still better than random guessing).

;; Composite score from a behavioral-score sum and a complexity. Shared by
;; getCscore (boolean trees) and getActionCscore (action trees); only the
;; complexity function differs between them.
;; (: penalizedCscore (-> Number Number Number Cscore))
(= (penalizedCscore $bsum $cpxy $complexityRatio)
   (let $cCoef (getComplexityCoef $complexityRatio)
     ;; ($_ (println! (updatePenalizedScore: $res)))
     (updatePenalizedScore (mkCscore $bsum $cpxy (* $cpxy $cCoef) 0.0 (* -1 (pow-math 10 308))) False)))

;; (: getCscore (-> (Tree $a) Number BehavioralScore Cscore))
(= (getCscore $tree $complexityRatio $bs)
       (if-error $bs ;; return worst possible composite score
                (worstCscore)
                (let* (
                       ($bsum (sumBScore $bs))
                       ;; ($_ (println! (Score: $bsum)))
                       ;; ($_ (println! ""))
                       ($cpxy (treeComplexity $tree))
                       ;; ($_ (println! (Complexity: $cpxy)))
                    )
                    (penalizedCscore $bsum $cpxy $complexityRatio))))

;; Boolean version - uses scoreTree
;; (: getCscore (-> (ITable $a) (Tree $a) Number $space Cscore))
(= (getCscore (mkITable $rows $labels) $tree $complexityRatio $scoreSpace)
   (getCscore $tree $complexityRatio (scoreTree (mkITable $rows $labels) $tree $scoreSpace)))

;; Compressed table version - uses compressed scoreTree
;; (: getCscore (-> (CTable $a) (Tree $a) Number $space Cscore))
(= (getCscore (mkCTable $map $labels $totalWeight) $tree $complexityRatio $scoreSpace)
   (getCscore $tree $complexityRatio (scoreTree (mkCTable $map $labels $totalWeight) $tree $scoreSpace)))

;; Score an AdaBoost candidate with the current training weights.
;;
;; Scoring
;; Compute Boolean losses on the original table, then sum them with the training weights.
;; The saved pattern losses stay raw so another round can sum them with new weights.
;;
;; Parameters
;;   mkAdaBoostScorer - Original CTable and one training weight per pattern.
;;   $tree - Candidate program. $complexityRatio is the run's complexity setting.
;;   $scoreSpace - Existing scoreTree cache argument.
;; Returns the weighted Boolean loss with the tree's complexity penalty in a Cscore.
(= (getCscore (mkAdaBoostScorer $table (mkEnsemble $members $weights $tolerance))
              $tree $complexityRatio $scoreSpace)
   (let $bscore (scoreTree $table $tree $scoreSpace)
     (if-error $bscore (worstCscore)
       (penalizedCscore (sumBScore $bscore $weights) (treeComplexity $tree) $complexityRatio))))

;; Score a candidate exact expert under the current training weights.
;;
;; Scoring
;; The precision vector uses a weighted selected-mass divisor. sumBScore applies the
;; same training weights to the pattern entries, then adds the correction directly.
;;
;; Parameters
;;   mkExactExpertScorer - CTable, precision settings, and current weight vector.
;;   $tree - Candidate selector. $complexityRatio gives the tree's complexity penalty.
;;   $scoreSpace - Common getCscore argument. This overload calls scorePrecisionTree directly.
;; Returns weighted precision with its complexity penalty in a Cscore.
(= (getCscore (mkExactExpertScorer $table $activationParams
                (mkEnsemble $members $weights $tolerance) $wnorm)
              $tree $complexityRatio $scoreSpace)
   (let $bscore (scorePrecisionTree $tree $table $activationParams (Weighted $weights))
     (if-error $bscore (worstCscore)
       (penalizedCscore (sumBScore $bscore $weights) (treeComplexity $tree) $complexityRatio))))

;; Replace the raw score after an archive weight update, as in classic composite_score::set_score.
;;
;; Parameters
;;   mkCscore - Current raw score, complexity, both penalties, and penalized total.
;;   $score - New behavioral sum calculated with the updated training weights.
;; Returns a Cscore with the same complexity and penalty fields and a recalculated penalized total.
(= (setRawScore (mkCscore $raw $complexity $complexityPenalty $diversityPenalty $penalizedScore) $score)
   (updatePenalizedScore
     (mkCscore $score $complexity $complexityPenalty $diversityPenalty $penalizedScore)
     False))

;; Build the composite score for the combined model in either boosting mode.
;;
;; Complexity calculation
;; Classic bscore_base::get_complexity rounds the member-weighted mean to the nearest integer.
;; AdaBoost uses vote weights. Exact experts use unit weights. An empty model has zero complexity.
;;
;; Parameters
;;   Ensemble member list - Exemplars with their member weights.
;;   $bscore - Flat behavioral vector for the combined model on the original table.
;;   $complexityRatio - Run setting that converts complexity into a penalty.
;; Returns a Cscore with the flat behavioral sum and the combined model's complexity penalty.
(= (getEnsembleCscore () $bscore $complexityRatio)
   (penalizedCscore (sumBScore $bscore) 0 $complexityRatio))
(= (getEnsembleCscore (cons $first $rest) $bscore $complexityRatio)
   (let* (
          (($weightedComplexity $weightSum)
           (foldl-atom (cons $first $rest) (0.0 0.0) ($total $weightTotal)
                       (mkEnsembleMember (mkExemplar $tree $id $cscore $score) $weight)
             ((+ $total (* $weight (treeComplexity $tree)))
              (+ $weightTotal $weight))))
          ($complexity (floor-math (+ (/ $weightedComplexity $weightSum) 0.5)))
         )
     (penalizedCscore (sumBScore $bscore) $complexity $complexityRatio)))
;; getComplexityCoef -- calculates the complexity coefficient of a tree   
;; takes complexity ratio as input and returns complexity coefficient
;; complexity ratio, unless set by the user, has 3.5 for a default value

;; (: getComplexityCoef (-> Number Number))
(= (getComplexityCoef $complexityRatio)
    (if (> $complexityRatio 0)
        (/ 1.0 $complexityRatio)
        0.0))           

;; updatePenalizedScore            
;; by default the worst possible score is set as the penalized score for a tree
;; there is a bool multiply_diversity parameter if set to true the penalized score has to be multiplied with the uniform penalty
;; if not the uniformity penalty is instead subtracted
;; the default thing is to set the parameter to False

;; (: Cscore Type)
;; (: mkCscore (-> Number Number Number Number Number Cscore))

;; (: updatePenalizedScore (-> Cscore Bool Cscore))
(= (updatePenalizedScore (mkCscore $scor $cpxy $cpxyPenalty $uniformityPenalty $penalizedScore) $multiplyDiversity)
    (let* (($temp (- $scor $cpxyPenalty))
           ($updatedPScore (if $multiplyDiversity (* $temp $uniformityPenalty) (- $temp $uniformityPenalty)))
           ;; ($_ (println! (PenalizedScore: $updatedPScore)))
           )
        
            (mkCscore $scor $cpxy $cpxyPenalty $uniformityPenalty $updatedPScore)))
;; Convert a composite score to an expression.
;; (: cScoreToExpr (-> Cscore Expression))
(= (cScoreToExpr (mkCscore $scor $cpxy $complexityPenalty $uniformityPenalty $penalizedScore))
    (let* (
        ($e1 (cons-atom $penalizedScore ()))
        ($e2 (cons-atom $uniformityPenalty $e1))
        ($e3 (cons-atom $complexityPenalty $e2))
        ($e4 (cons-atom $cpxy $e3))
        ($e5 (cons-atom $scor $e4))
    )
        ($e5)
    )
)

;; (: exprToCScore (-> Expression Cscore))
(= (exprToCScore $exp)
    (let* (
        ($expr (car-atom $exp))
        (($scor $rest1) (decons-atom $expr))
        (($cpxy $rest2) (decons-atom $rest1))
        (($complexityPenalty $rest3) (decons-atom $rest2))
        (($uniformityPenalty $rest4) (decons-atom $rest3))
        (($penalizedScore $_) (decons-atom $rest4))
    )
        (mkCscore $scor $cpxy $complexityPenalty $uniformityPenalty $penalizedScore)
    )
)


;; worstCscore
;; (: worstCscore (-> Cscore))
(= (worstCscore)
    (mkCscore (* -1 (pow-math 10 100)) 0 0.0 0.0 (* -1 (pow-math 10 100))))

;; score getters

;; (: getPenScore (-> Cscore Number))
(= (getPenScore (mkCscore $scor $cpxy $complexityPenalty $uniformityPenalty $penalizedScore)) $penalizedScore)

;; (: getScore (-> Cscore Number))
(= (getScore (mkCscore $scor $cpxy $complexityPenalty $uniformityPenalty $penalizedScore)) $scor)
;; (: getComp (-> Cscore Number))
(= (getComp (mkCscore $scor $cpxy $complexityPenalty $uniformityPenalty $penalizedScore)) $cpxy)

;; (: getUniPen (-> Cscore Number))
(= (getUniPen (mkCscore $scor $cpxy $complexityPenalty $uniformityPenalty $penalizedScore)) $uniformityPenalty)

;; cScoreExpr< -- composite score less than operator for expressions
;; works directly with expressions using index-atom to extract scores
;; index 4 = penalized score, index 1 = complexity score
;; (: cScoreExpr< (-> Expression Expression Bool))
(= (cScoreExpr< (($scor $cpxy $complexityPenalty $uniformityPenalty $penalizedScore)) 
                    (($scor2 $cpxy2 $complexityPenalty2 $uniformityPenalty2 $penalizedScore2)))
    
        (if (isnan-math $penalizedScore)
            (not (isnan-math $penalizedScore2))
            (or (< $penalizedScore $penalizedScore2) (and (== $penalizedScore $penalizedScore2) (> $cpxy $cpxy2)))))
            
;; (: cScore>= (-> Cscore Cscore Bool)) 
(= (cScore>= $cs1 $cs2)
    (let ($pl $pr $cl $cr) ((getPenScore $cs1) (getPenScore $cs2) (getComp $cs1) (getComp $cs2))
        (if (isnan-math $pl)
            False
            (or (> $pl $pr) (and (== $pl $pr) (< $cl $cr))))))

;; Overloaded version accepting tree structures to break further ties via tree size
; (: cScore>= (-> Cscore Cscore (Tree $a) (Tree $a) Bool))
(= (cScore>= $cs1 $cs2 $tree1 $tree2)
    (let ($pl $pr $cl $cr $sl $sr $sz1 $sz2)
         ((getPenScore $cs1) (getPenScore $cs2) (getComp $cs1) (getComp $cs2) (getScore $cs1) (getScore $cs2) (treeSize $tree1) (treeSize $tree2))
        (if (isnan-math $pl)
            False
            (or (> $pl $pr)
                (and (== $pl $pr)
                     (or (< $cl $cr)
                         (and (== $cl $cr)
                              (or (> $sl $sr)
                                  (and (== $sl $sr) (< $sz1 $sz2))))))))))

(= (setUniPen (mkCscore $scor $cpxy $complexityPenalty $uniformityPenalty $penalizedScore) $newUniPen)
    (mkCscore $scor $cpxy $complexityPenalty $newUniPen $penalizedScore))
