;; Pass the raw stopping score to hill climbing separately from the penalized score.
;; $demeSpace -- Deme to optimize.
;; $context -- Domain scorer with an optional raw target.
;; $inst -- Initial knob settings.
;; $optimize -- Optimizer selected by the caller.
;; Returns: The selected instance, updated deme and optimizer state.
(= (optimizeDeme $demeSpace $context $inst $optimize)
   (case $context
      (
        ((mkOptimizerContext (mkContinCtx $table $loss $coefficient) $targetScore)
         ;; Custom optimizers keep the original three-argument regression interface.
         (let $scoring (mkContinCtx $table $loss $coefficient)
           (if (== $optimize hillClimbing)
               ($optimize $demeSpace $scoring $inst (mkParams continScoreTree $targetScore))
               ($optimize $demeSpace $scoring $inst))))
        ((mkOptimizerContext (mkActionCtx $nTrials $complexityRatio $actionTarget) $targetScore)
         ($optimize $demeSpace $targetScore $inst (mkParams applyActionBasedScore ($nTrials $complexityRatio))))
        ($other ($optimize $demeSpace $context $inst))
      )))

;; Representation construction is the principal domain-specific expansion
;; operation. Deme IDs, budgeting, optimization, and merging remain shared.
(= (createSelectedDemes $exemplar $nExpansion $nDeme $context)
   (let* (
          ($tree (getExemplarTree $exemplar))
          ($demeIds (createDemeIds $nExpansion $nDeme))
         )
     ;; A label can represent either domain. Use the scoring context to choose the knob builder.
     (case $context
       (((mkActionCtx $nTrials $cpxRatio $targetScore) (createDeme $nDeme $demeIds $tree (param actions) (param perceptions)))
        ((mkContinCtx $table $loss $coefficient)
         (createDeme contin $nDeme $demeIds $tree (prepareContinTable $table) None False () None))
        (($prune $fsAlgo $truthTableBScore $itable) (createDeme boolean $nDeme $demeIds $tree $itable $fsAlgo $prune () (param fsScorerType)))))))

(= (createSelectedDemes $exemplar $nExpansion $nDeme (mkActionCtx $nTrials $cpxRatio))
   (createSelectedDemes $exemplar $nExpansion $nDeme
      (mkActionCtx $nTrials $cpxRatio 0)))

;; Adapt the public problem context to the optimizer's existing input shape.
(= (optimizerContextFor $context $maxScore)
   (case $context
     (((mkContinCtx $table $loss $coefficient) (mkOptimizerContext $context $maxScore))
      ((mkActionCtx $nTrials $cpxRatio $targetScore) (mkOptimizerContext $context $maxScore))
      (($prune $fsAlgo $truthTableBScore $itable) $truthTableBScore))))

(= (optimizerContextFor (mkActionCtx $nTrials $cpxRatio) $maxScore)
   (optimizerContextFor (mkActionCtx $nTrials $cpxRatio $maxScore) $maxScore))

;; Adapt the public problem context to the candidate materializer used by
;; `demeToTrees` during the shared merge.
(= (mergeContextFor $context)
   (case $context
     (((mkContinCtx $table $loss $coefficient) $context)
      ((mkActionCtx $nTrials $cpxRatio $targetScore) (mkActionCtx $nTrials $cpxRatio $targetScore))
      (($prune $fsAlgo $truthTableBScore $itable) $itable))))

(= (mergeContextFor (mkActionCtx $nTrials $cpxRatio))
   (mkActionCtx $nTrials $cpxRatio 0))

;; The run starts with no counted scorer calls: seed setup is not charged.
(= (initialEvaluationCount $context) 0)

;; Clear materialized trees and table-specific columns before the first generation.
;; $context -- Scoring context for the new run.
;; Returns: The reset result, which runMoses ignores.
(= (resetDomainRunCaches $context)
   (let $_trees (clearSpace &treeSpace)
     (case $context
       (((mkContinCtx $table $loss $coefficient) (resetContinSubtreeCache))
        (($prune $fsAlgo $truthTableBScore (mkITable $rows $labels)) (resetSubtreeCache))
        ($other True)))))

;; Reserve one Stop trit per coordinate of a continuous knob.
;; $entries -- Knob map in instance order, with one specification per knob.
;; Returns: The all-Stop settings for the original numeric constants.
(= (createInitialInstance (mkContinMp $entries))
   (let $width (getContinWidth (mkContinMp $entries))
     (List.generate $width 0)))

;; Read the default setting of each discrete knob.
;; $dscMp -- Discrete knob entries in instance order.
;; Returns: One setting per discrete knob.
(= (createInitialInstance (mkDscMp $dscMp))
   (let $knobs (MultiMap.values $dscMp) (map-atom $knobs $knob (second (getKnobDefault $knob)))))

;; The ninth hill-climbing state field is the number of actual scorer calls.
(= (hillStateEvaluationCount ($alreadyXover $lastChance $hasImproved $prevCenter $prevStart
       $prevSize $bestCscore $bestScore $actualEvaluations $distance $iteration))
   $actualEvaluations)

;; Optimize one deme under its fair share of the remaining complete-run
;; allowance. The temporary state is restored for direct optimizer callers.
(= (optimizeDemeCounted $demeSpace $optimizerContext $optimize $localLimit)
   (let* (
          ((mkRep (mkKbMap $map) $tree) (getDemeRep $demeSpace))
          ($generatedList (createInitialInstance $map))
          ($_generated
            (if (param diagnostics)
                (println! (GeneratedList: $generatedList))
                ()))
          ($_setLocalLimit (change-state! &localEvalLimit $localLimit))
          (($inst $optimizedDeme $state) (optimizeDeme $demeSpace $optimizerContext (mkInst $generatedList) $optimize))
          ($_restoreLocalLimit (change-state! &localEvalLimit -1))
         )
     ($optimizedDeme (hillStateEvaluationCount $state))))

;; Divide a finite allowance evenly, assigning remainder calls to the earliest
;; demes. The sum of local shares never exceeds the remaining global budget.
(= (expandDemesWithShares () $optimizerContext $optimize $baseLimit $extraSlots) (() 0))
(= (expandDemesWithShares (cons $demeSpace $rest) $optimizerContext $optimize $baseLimit $extraSlots)
   (let* (
          ($hasExtra (> $extraSlots 0))
          ($localLimit (+ $baseLimit (if $hasExtra 1 0)))
          ($nextExtra (if $hasExtra (- $extraSlots 1) 0))
         )
     (if (<= $localLimit 0)
         (() 0)
         (let* (
                (($optimizedDeme $used) (optimizeDemeCounted $demeSpace $optimizerContext $optimize $localLimit))
                (($optimizedRest $restUsed) (expandDemesWithShares $rest $optimizerContext $optimize $baseLimit $nextExtra))
               )
           ((cons $optimizedDeme $optimizedRest) (+ $used $restUsed))))))

;; Allocate the remaining complete-run budget across all demes in this
;; expansion. A negative budget represents unlimited evaluation.
(= (expandDemesCounted () $optimizerContext $optimize $remainingBudget) (() 0))
(= (expandDemesCounted (cons $firstDeme $restDemes) $optimizerContext $optimize $remainingBudget)
   (let* (
          ($demeCount (List.length (cons $firstDeme $restDemes)))
          ($baseLimit
            (if (< $remainingBudget 0)
                (pow-math 10 18)
                (floor-math (/ $remainingBudget $demeCount))))
          ($extraSlots
            (if (< $remainingBudget 0)
                0
                (% $remainingBudget $demeCount)))
         )
     (expandDemesWithShares (cons $firstDeme $restDemes) $optimizerContext $optimize $baseLimit $extraSlots)))

;; Build and optimize every deme for an already selected exemplar, returning
;; both the optimized demes and the number of actual scorer calls they used.
(= (expandSelectedExemplarCounted $exemplar $nExpansion $nDeme $context $maxScore $optimize $remainingBudget)
   (let* (
          ($_selected
            (if (param diagnostics)
                (println! (SelectedTree: (preOrder (getExemplarTree $exemplar))))
                ()))
          ($demes (createSelectedDemes $exemplar $nExpansion $nDeme $context))
          ($optimizerContext (optimizerContextFor $context $maxScore))
         )
     (expandDemesCounted $demes $optimizerContext $optimize $remainingBudget)))

;; Count the same reduced trees that the score cache and merge use.
(= (diagnosticDemeTrees $demes $context)
   (List.flatten
     (map-atom $demes $demeSpace
       (let* (
              ($rep (getDemeRep $demeSpace))
              ($demeId (getDemeId $demeSpace))
              ($instances (getDemeInstances $demeSpace))
             )
         (map-atom $instances $scoredInst
           (getCandidate $rep $demeId (getInst $scoredInst) $context))))))

;; Breaks raw-score ties by lower complexity; an exact tie retains the earlier candidate.
(= (betterRawExemplar () $candidate) $candidate)
(= (betterRawExemplar $best ()) $best)
(= (betterRawExemplar $best $candidate)
   (bestRawExemplar ($best $candidate)))

;; Convert only a deme's raw-best scored row into an exemplar. This reuses its
;; attached score and does not invoke the problem scorer during diagnostics.
(= (rawBestExemplarFromDeme $demeSpace $mergeContext)
   (let* (
          ($rep (getDemeRep $demeSpace))
          ($demeId (getDemeId $demeSpace))
          ($scoredInstances (getDemeInstSet $demeSpace))
          ($rawBest (bestRawScoredInstance $scoredInstances))
         )
     (if (== $rawBest ())
         ()
         (case (demeToTrees $rep (mkSInstSet ($rawBest)) $demeId $mergeContext)
           ((() ())
            ((cons $best $rest) $best))))))

;; Fold the per-deme raw champions into one expansion-wide raw champion.
(= (bestRawExemplarFromDemes $demes $mergeContext)
   (foldl-atom $demes () $best $demeSpace
     (betterRawExemplar $best (rawBestExemplarFromDeme $demeSpace $mergeContext))))

;; Emit one generation record using already-computed selection, evaluation,
;; archive, raw-score, and penalized-score information.
(= (printGenerationDiagnostics
      $remainingGen $nExpansion $selectedExemplar $selectedVisitCount
      $optimizedDemes $mergeContext $updatedMetaPop ($bestRaw $bestPenalized)
      $actualEvaluations $cumulativeEvaluations)
   (let $candidateTrees (diagnosticDemeTrees $optimizedDemes $mergeContext)
     (println! (GenerationDiagnostics
                 (remaining $remainingGen)
                 (expansion $nExpansion)
                 (selected
                   (preOrder (getExemplarTree $selectedExemplar)))
                 (selectedVisits $selectedVisitCount)
                 (actualNewEvaluations $actualEvaluations)
                 (cumulativeEvaluations $cumulativeEvaluations)
                 (uniqueCandidates
                   (length (unique-atom $candidateTrees)))
                 (retainedCandidates (OS.length $updatedMetaPop))
                 (bestRaw $bestRaw)
                 (bestPenalized $bestPenalized)))))

;; Penalized order governs the selectable archive, while one output slot is
;; reserved for the independently tracked raw champion.
(= (metapopContainsTree $metaPop $tree)
   (foldl-atom $metaPop False $contains $candidate
     (or $contains (== (getExemplarTree $candidate) $tree))))

;; Limit final output by penalized order while ensuring the independently
;; tracked raw champion is not lost.
(= (finishMetapop $metaPop $rawBest)
   (let $limit (param maxCandOutput)
     (if (<= $limit 0)
         ()
         (let $topCandidates
                      (if (<= $limit (OS.length $metaPop))
                          (OS.getTopN $limit $metaPop)
                          $metaPop)
           (if (== $rawBest ())
               $topCandidates
               (let $rawTree (getExemplarTree $rawBest)
                 (if (metapopContainsTree $topCandidates $rawTree)
                     $topCandidates
                     (cons $rawBest (OS.takeN (- $limit 1) $topCandidates)))))))))

;; Compatibility overload derives the raw champion from a non-empty archive.
(= (finishMetapop $metaPop)
   (if (== $metaPop ())
       ()
       (finishMetapop $metaPop (bestRawExemplar $metaPop))))

;; Test whether the complete-run scorer-call allowance has been exhausted.
;; A negative configured allowance is unlimited.
(= (evaluationBudgetReached $actualEvaluations)
   (let $budget (param maxEvals) (if (< $budget 0) False (>= $actualEvaluations $budget))))

;; Return the unspent complete-run allowance, preserving -1 as the unlimited
;; sentinel expected by counted expansion.
(= (remainingEvaluationBudget $actualEvaluations)
   (let $budget (param maxEvals)
     (if (< $budget 0) -1 (max 0 (- $budget $actualEvaluations)))))

;; Termination uses raw fitness, not the complexity-penalized archive order.
(= (rawTargetReached () $maxScore) False)
(= (rawTargetReached (mkExemplar $tree $demeId
                      (mkCscore $raw $complexity $complexityPenalty
                            $diversityPenalty $penalizedScore)
                  $bscore)
      $maxScore)
   (>= $raw $maxScore))

;; A zero-deme configuration intentionally disables expansion.
(= (expansionEnabled $nDeme) (> $nDeme 0))

;; One shared loop handles visits, budgets, expansion, merging, raw-target
;; termination, and finalization for every problem family. The entry resets
;; the run caches, then starts the counted loop with no visits and the
;; initial evaluation count.
(= (runMoses $maxGen $maxScore $metaPop $nExpansion $nDeme $context $optimize)
   (let* (
          ($_reset (resetCandidateScoreCache))
          ($_domainReset (resetDomainRunCaches $context))
          ($initialEvaluations (initialEvaluationCount $context))
         )
     (runMosesCounted $maxGen $maxScore $metaPop $nExpansion $nDeme (prepareScoringContext $context) $optimize
                      () $initialEvaluations)))

(= (runMosesCounted $maxGen $maxScore $metaPop $nExpansion $nDeme $context $optimize $visits $cumulativeEvaluations)
   (let $rawChampion (if (== $metaPop ()) () (bestRawExemplar $metaPop))
     (if (or (<= $maxGen 0)
           (or (rawTargetReached $rawChampion $maxScore)
             (or (not (expansionEnabled $nDeme))
               (evaluationBudgetReached $cumulativeEvaluations))))
         (finishMetapop $metaPop $rawChampion)
         (let $eligible (eligibleExemplars $metaPop $visits (param revisit))
           (if (== $eligible ())
               (finishMetapop $metaPop $rawChampion)
               (runMosesCountedWithBestSelected $maxGen $maxScore $metaPop $nExpansion $nDeme $context $optimize $visits $cumulativeEvaluations $rawChampion $eligible))))))

(= (runMosesCountedWithBestSelected $maxGen $maxScore $metaPop $nExpansion $nDeme
                                    $context $optimize $visits $cumulativeEvaluations $rawChampion
                                    $eligible)
   (let* (
          ($exemplar (selectExemplar $eligible))
          ($tree (getExemplarTree $exemplar))
          ($updatedVisits (recordVisit $tree $visits))
          ($selectedVisitCount (visitCount $tree $updatedVisits))
          ($_selection
            (if (param diagnostics)
                (println! (ExemplarSelection
                  (expansion $nExpansion)
                  (selectedRaw (getScore (getExemplarCscore $exemplar)))
                  (selectedPenalized (getExemplarPenScore $exemplar))
                  (eligibleCandidates (List.length $eligible))))
                ()))
          (($optimizedDemes $actualEvaluations)
            (expandSelectedExemplarCounted $exemplar $nExpansion $nDeme $context $maxScore $optimize (remainingEvaluationBudget $cumulativeEvaluations)))
          )
      (if (== $optimizedDemes ())
          (let* (
                ($_skipped
                  (if (param diagnostics)
                      (println! (RepresentationSkipped (expansion $nExpansion) (selected (preOrder $tree)) (reason emptyKnobMap)))
                      ()))
                ($_clear (clearSpace &treeSpace))
                ($_cut (cut))
                )
            ;; A failed representation consumes one generation and one
            ;; expansion, but no evaluation. Without this, `revisit < 0` could
            ;; select an unexpandable tree forever without spending budget.
            (runMosesCounted (- $maxGen 1) $maxScore $metaPop (+ $nExpansion 1) $nDeme $context $optimize $updatedVisits $cumulativeEvaluations))
          (let* (
                ($updatedEvaluations (+ $cumulativeEvaluations $actualEvaluations))
                ($mergeContext (mergeContextFor $context))
                ($generationRawBest (bestRawExemplarFromDemes $optimizedDemes $mergeContext))
                ($updatedRawBest (betterRawExemplar $rawChampion $generationRawBest))
                ($updatedMetaPop (mergeDemes $optimizedDemes $mergeContext $metaPop))
                ($bestRaw (getScore (getExemplarCscore $updatedRawBest)))
                ($bestPenalized
                  (if (== $updatedMetaPop ())
                      ()
                      (getExemplarPenScore (OS.getByIdx 0 $updatedMetaPop))))
                ($_diagnostics
                  (if (param diagnostics)
                      (printGenerationDiagnostics $maxGen $nExpansion $exemplar $selectedVisitCount $optimizedDemes $mergeContext $updatedMetaPop ($bestRaw $bestPenalized) $actualEvaluations $updatedEvaluations)
                      ()))
                ($_clear (clearSpace &treeSpace))
                ($_cut (cut))
                )
            (if (or (>= $bestRaw $maxScore) (evaluationBudgetReached $updatedEvaluations))
                (finishMetapop $updatedMetaPop $updatedRawBest)
                (runMosesCounted (- $maxGen 1) $maxScore $updatedMetaPop (+ $nExpansion 1) $nDeme $context $optimize $updatedVisits $updatedEvaluations))))))

;; Final-result conversion helper.
;; The (tree score) pair is quote-built: preOrder of a childless exemplar
;; is a bare operator symbol (e.g. and_seq), and an unquoted ($p $s) pair
;; headed by it would curry into a partial term now that action operators
;; are bare clause heads. quote substitutes the bound values and strips
;; once, yielding the plain pair.
(= (cleanedExemplar (mkExemplar $tree $demeId $cscore (mkBScore $bscore)))
   (let* (($p (preOrder $tree))
          ($s (List.sum $bscore)))
     (quote ($p $s))))
