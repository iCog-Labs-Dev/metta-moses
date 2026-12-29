;; Ensemble implementation used by the optimizer, archive, and final model.
;;
;; Constructors
;;   mkEnsembleMember takes an exemplar and its member weight. AdaBoost uses alpha for voting.
;;                    Exact experts combine by OR and store unit weights for the complexity calculation.
;;   mkEnsemble takes the members, one training weight per CTable pattern, and an error tolerance.
;;              Training weights control which patterns the next expansion emphasizes.
;;   mkAdaBoostScorer pairs the original CTable with the current ensemble state.
;;
;; (: EnsembleMember (-> $a Type))
;; (: mkEnsembleMember (-> (Exemplar $a) Number (EnsembleMember $a)))
;; (: Ensemble (-> $a Type))
;; (: mkEnsemble (-> (List (EnsembleMember $a)) (List Number) Number (Ensemble $a)))
;; (: AdaBoostScorer (-> $a Type))
;; (: mkAdaBoostScorer (-> (CTable $a) (Ensemble $a) (AdaBoostScorer $a)))

;; Initialize a Boolean AdaBoost run.
;; Classic reference: ensemble.cc, ensemble constructor.
;;
;; Table requirements
;; Each unique pattern must have (1 0) or (0 1) as its outcome counts.
;; This keeps the saved 0/-1 losses aligned with one training weight per original input.
;;
;; Parameters
;;   (mkCTable $map $labels $totalWeight) - Original Boolean training table.
;;   $map pairs each input pattern with (positive mass, negative mass).
;;   $labels lists the features followed by the target. $totalWeight is the overall sample mass.
;; Returns a scorer with no members and unit training weights, or a table error.
(= (createAdaBoostScorer (mkCTable $map $labels $totalWeight))
   (let $size (Map.length $map)
     (if (and (> $size 0)
              (all (map-atom (Map.items $map) ($pattern ($positive $negative))
                     (or (and (== $positive 1) (== $negative 0))
                         (and (== $positive 0) (== $negative 1))))))
         ;; The perfect-score tolerance is 2 * FLT_EPSILON * sqrt(pattern count).
         (mkAdaBoostScorer (mkCTable $map $labels $totalWeight)
           (mkEnsemble () (List.repeat $size 1.0) (* (* 2.0 (pow-math 2 -23)) (sqrt-math $size))))
         (Error AdaBoost "AdaBoost requires unique Boolean rows with unit weights"))))

;; (: ExactExpertScorer (-> $a Type))
;; (: mkExactExpertScorer (-> (CTable $a) Expression (Ensemble $a) Number (ExactExpertScorer $a)))
;; Initialize the precision scorer for exact-expert boosting.
;; Classic reference: precision_bscore constructor and reset_weights, then the ensemble constructor.
;;
;; Behavior
;; Precision uses the positive and negative outcome mass of each pattern. It can therefore
;; score a pattern that represents several samples. The activation bounds are clamped to [0, 1].
;; Positive penalty pressure requires a positive minimum and a maximum at least as large.
;;
;; Parameters
;;   (mkCTable $map $labels $totalWeight) - Original Boolean table and its outcome masses.
;;   $minAct and $maxAct - Lower and upper limits on the selected fraction of the table.
;;   $pressure - Strength of the activation penalty.
;; Returns the scorer with no members, unit training weights and wnorm = 1.0, or a setup error.
;; The fourth field of mkExactExpertScorer stores wnorm, which reverses the previous normalization.
(= (createExactExpertScorer (mkCTable $map $labels $totalWeight) ($minAct $maxAct $pressure))
   (let* (($minBound (clamp $minAct 0.0 1.0))
          ($maxBound (clamp $maxAct 0.0 1.0))
          ($size (Map.length $map)))
     (if (< $pressure 0.0)
         (Error $pressure "activation pressure must be non-negative")
         (if (and (> $pressure 0.0) (or (<= $minBound 0.0) (> $minBound $maxBound)))
             (Error ($minBound $maxBound)
               "Precision scorer, invalid activation bounds. The minimum activation must be greater than zero, and the maximum activation must be greater than or equal to the minimum activation.")
             (mkExactExpertScorer (mkCTable $map $labels $totalWeight)
               ($minBound $maxBound $pressure)
               (mkEnsemble () (List.repeat $size 1.0) (* (* 2.0 (pow-math 2 -23)) (sqrt-math $size)))
               1.0)))))

;; Promote candidates from one expansion's pool.
;; Classic reference: ensemble.cc, ensemble::add_adaboost.
;;
;; Promotion rules
;; 1. Pick the highest stored raw score. Recompute that tree's error with the latest weights.
;; 2. A perfect candidate replaces the whole ensemble. Error at least 0.5 gives no positive vote.
;; 3. Otherwise, use alpha = log((1 - error) / error) / 2 for the vote and update the training weights.
;; Later promotions keep the stored ranking scores and recalculate error with the latest weights.
;;
;; Parameters
;;   $ensemble - Current members, training weights and perfect-score tolerance.
;;   (cons $first $rest) - Retained exemplars with the scores from this expansion and raw 0/-1 losses.
;;   $limit - Number of promotions allowed from this pool.
;; Returns the updated ensemble or an error for an invalid candidate error or vector size.
(= (addAdaBoost $ensemble () $limit) $ensemble)
(= (addAdaBoost (mkEnsemble $members $weights $tolerance) (cons $first $rest) $limit)
   (let* (
          ($best
           (foldl-atom $rest $first $current $candidate
             (if (> (getScore (getExemplarCscore $candidate))
                    (getScore (getExemplarCscore $current)))
                 $candidate
                 $current)))
          ($bscore (getExemplarBScore $best))
          ($error (getError $bscore $weights))
         )
     (if-error $error $error
       (if (not (and (<= 0.0 $error) (< $error 1.0)))
           (Error $error "AdaBoost error out of range")
           ;; A perfect tree replaces the ensemble. An error of at least 0.5 gives no positive vote.
           (if (< $error $tolerance)
               (mkEnsemble ((mkEnsembleMember $best 1.0)) (List.repeat (size-atom $weights) 1.0) $tolerance)
               (if (<= 0.5 $error)
                   (mkEnsemble $members $weights $tolerance)
                   (let* (
                          ;; For a normalized error, correct rows contribute (1 - error) * exp(-alpha)
                          ;; to the exponential loss, and missed rows contribute error * exp(alpha).
                          ;; The minimum balances those terms, giving exp(2 * alpha) = (1 - error) / error.
                          ;; Taking the natural log and dividing by two gives the tree's vote weight.
                          ;; Classic uses this same formula with its fixed-divisor error. At error 1/4,
                          ;; alpha is ln(3)/2 and exp(alpha) is sqrt(3).
                          ($alpha (* 0.5 (log-math 2.718281828459045 (/ (- 1.0 $error) $error))))
                          ($expAlpha (pow-math 2.718281828459045 $alpha))
                          ($updatedWeights (updateAdaBoostWeights $weights $bscore $expAlpha)))
                     (if-error $updatedWeights $updatedWeights
                       (let* (
                              ($tree (getExemplarTree $best))
                              ($updatedMembers
                               (if (any (map-atom $members (mkEnsembleMember $member $weight)
                                          (== (getExemplarTree $member) $tree)))
                                   $members
                                   (cons (mkEnsembleMember $best $alpha) $members)))
                              ($updatedEnsemble (mkEnsemble $updatedMembers $updatedWeights $tolerance))
                             )
                         (if (<= $limit 1)
                             $updatedEnsemble
                             (addAdaBoost $updatedEnsemble
                               (filter-atom (cons $first $rest) $candidate (!= $candidate $best))
                               (- $limit 1))))))))))))

;; Update the pattern weights after an AdaBoost promotion.
;;
;; Weight calculation
;; - A missed pattern is multiplied by exp(alpha), so a later candidate has more reason to fix it.
;; - A correct pattern is multiplied by exp(-alpha), the reciprocal of exp(alpha).
;; - The active classic bscore_base::update_weights branch leaves the new weights unnormalized.
;;
;; Parameters
;;   $weights - Current training weights in CTable pattern order.
;;   (mkBScore $scores) - One raw loss per pattern, 0 for a match and -1 for a miss.
;;   $expAlpha - exp(alpha) for this promotion.
;; Returns the updated weights or an array-size error when the two lists differ in length.
(= (updateAdaBoostWeights $weights (mkBScore $scores) $expAlpha)
   (if (== (size-atom $scores) (size-atom $weights))
       (let $inverse (/ 1.0 $expAlpha)
         (map-atom (List.zip $weights $scores) ($weight $score)
           (* $weight (if (< -0.5 $score) $inverse $expAlpha))))
       (Error (mkBScore $scores) "Unexpected size of weight array!")))

;; Build the AdaBoost model tree as in classic ensemble::get_adaboost_tree.
;;
;; Vote calculation
;; impulse maps True and False to 1 and 0. Subtracting 0.5 centers the vote.
;; Each member contributes alpha * (impulse - 0.5). The tree predicts True when
;; the sum is positive. A tie or an empty ensemble predicts False.
;;
;; Parameters
;;   $members - List of (mkEnsembleMember exemplar alpha) terms.
;; Returns the single member's tree or a greaterThanZero test on the combined vote.
(= (getAdaBoostTree $members)
   (if (== (size-atom $members) 1)
       (let (mkEnsembleMember $candidate $weight) (car-atom $members)
         (getExemplarTree $candidate))
       (let $votes (map-atom $members (mkEnsembleMember $candidate $weight)
                     (mkTree (mkNode times)
                       ((mkTree (mkNode $weight) ())
                        (mkTree (mkNode plus)
                          ((mkTree (mkNode -0.5) ())
                           (mkTree (mkNode impulse) ((getExemplarTree $candidate))))))))
         (mkTree (mkNode greaterThanZero) ((mkTree (mkNode plus) $votes))))))

;; Score the combined vote on the original CTable for termination and output.
;;
;; Parameters
;;   mkAdaBoostScorer - Holds the original table and the members with their vote weights.
;;   $complexityRatio - Run setting that converts the combined complexity to a penalty.
;; Returns an ensemble exemplar with its behavioral vector and composite score.
;; Model evaluation uses the original sample masses and leaves out the training weights.
(= (getAdaBoostModel (mkAdaBoostScorer $table (mkEnsemble $members $weights $tolerance)) $complexityRatio)
   (let* (
          ($tree (getAdaBoostTree $members))
          ($bscore (scoreTree $table $tree &bscoreCache))
         )
     (mkExemplar $tree (mkDemeId "ensemble")
       (getEnsembleCscore $members $bscore $complexityRatio) $bscore)))

;; Promote exact selectors from the prepared candidate list in its supplied order.
;; Classic reference: ensemble.cc, ensemble::add_expert, exact branch.
;;
;; Admission and reweighting
;; 1. Check the candidate's flat selection error against the tolerance. Leave out the activation
;;    penalty so a narrow rule can join other exact rules and cover more of the table.
;; 2. Give the admitted tree unit member weight. Use its own selection to prepare the pattern factors.
;; 3. Lower the weights of correctly selected patterns and save the new normalization for the next update.
;;
;; Parameters
;;   $scorer - Boolean CTable, activation bounds, current ensemble and prior normalization.
;;   (cons $candidate $rest) - Retained exemplars in promotion order.
;;   $limit - Remaining admissions. A rejected candidate consumes no slot.
;;   $expAlpha - Training-weight factor. Its reciprocal reduces correctly selected pattern weights.
;; Returns the updated scorer with its weights and normalization, or an error from training.
(= (addExactExperts $scorer () $limit $expAlpha) $scorer)
(= (addExactExperts (mkExactExpertScorer $table $activationParams
                        (mkEnsemble $members $weights $tolerance) $wnorm)
                    (cons $candidate $rest) $limit $expAlpha)
   (let* (($scorer (mkExactExpertScorer $table $activationParams
                      (mkEnsemble $members $weights $tolerance) $wnorm))
          ($tree (getExemplarTree $candidate))
          ($error (getExactExpertError $scorer $tree)))
     (if (or (< (+ $error $tolerance) 0.0) (> (- $error $tolerance) 1.0))
         (Error $error "boosting score out of range")
         (if (> $error $tolerance)
             (addExactExperts $scorer $rest $limit $expAlpha)
             (let* (((mkBScore $entries) (scorePrecisionTree $tree $table $activationParams Flat))
                    ($patternScores (List.takeN (Map.length (getCTableMap $table)) $entries))
                    ($inverse (/ 1.0 $expAlpha))
                    ;; Use the accepted tree alone. The final vector slots
                    ;; hold offsets and penalties, not pattern selections.
                    ($factors (map-atom $patternScores $score
                                (if (> $score 0.0) $inverse $expAlpha))))
               (case (updatePrecisionWeights $weights $wnorm $factors)
                 ((($updatedWeights $updatedNorm)
                   (let* (($updatedMembers
                           (if (any (map-atom $members (mkEnsembleMember $member $weight)
                                      (== (getExemplarTree $member) $tree)))
                               $members
                               (List.append (mkEnsembleMember $candidate 1.0) $members)))
                          ($updatedScorer (mkExactExpertScorer $table $activationParams
                                            (mkEnsemble $updatedMembers $updatedWeights $tolerance)
                                            $updatedNorm)))
                     (if (<= $limit 1)
                         $updatedScorer
                         (addExactExperts $updatedScorer $rest (- $limit 1) $expAlpha))))
                  ($failure $failure))))))))

;; Combine exact selections as in classic ensemble::get_exact_tree.
;; Any expert can select a pattern for the whole model.
;;
;; Parameters
;;   $members - List of unit-weight exact experts in promotion order.
;; Returns the single expert's tree or an OR of all expert trees. An empty OR selects nothing.
(= (getExactExpertTree ((mkEnsembleMember $candidate $weight)))
   (getExemplarTree $candidate))
(= (getExactExpertTree ())
   (mkTree (mkNode OR) ()))
(= (getExactExpertTree (cons $first (cons $second $rest)))
   (mkTree (mkNode OR)
     (map-atom (cons $first (cons $second $rest)) (mkEnsembleMember $candidate $weight)
       (getExemplarTree $candidate))))

;; Evaluate the combined exact model for termination and output.
;;
;; Scoring
;; Flat mode measures precision and coverage for the union of the experts' selections.
;; The activation penalty now applies to the combined tree. Unit member weights make
;; its complexity the rounded mean of the experts' complexities.
;;
;; Parameters
;;   mkExactExpertScorer - Original table, activation parameters and current exact members.
;;   $complexityRatio - Run setting for the complexity penalty.
;; Returns the model exemplar with its flat behavioral vector and composite score.
(= (getExactExpertModel (mkExactExpertScorer $table $activationParams
                         (mkEnsemble $members $weights $tolerance) $wnorm) $complexityRatio)
   (let* (($tree (getExactExpertTree $members))
          ($bscore (scorePrecisionTree $tree $table $activationParams Flat)))
     (mkExemplar $tree (mkDemeId "ensemble")
       (getEnsembleCscore $members $bscore $complexityRatio) $bscore)))
