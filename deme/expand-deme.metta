;; Invoke the shared optimizer with the argument shape required by the
;; domain scorer. Action scoring carries its raw target separately because
;; hill climbing optimizes the penalized score while terminating on raw score.
;;
;; Exact-expert scoring also supplies a raw target. Its Boolean optimizer branch
;; passes that target in mkParams alongside the usual scoring object.
(= (optimizeDeme $demeSpace $context $inst $optimize)
   (case $context
      (
        ((mkOptimizerContext (mkActionCtx $nTrials $complexityRatio $actionTarget) $targetScore)
         ($optimize $demeSpace $targetScore $inst (mkParams applyActionBasedScore ($nTrials $complexityRatio))))
        ((mkOptimizerContext (mkTruthTableBScore $ratio $size $scorer) $targetScore)
         ($optimize $demeSpace (mkTruthTableBScore $ratio $size $scorer) $inst
           (mkParams applyComplexityBasedScore $targetScore)))
        ($other ($optimize $demeSpace $context $inst))
      )))

;; Representation construction is the principal domain-specific expansion
;; operation. Deme IDs, budgeting, optimization, and merging remain shared.
(= (createSelectedDemes $exemplar $nExpansion $nDeme $context)
   (let* (
          ($tree (getExemplarTree $exemplar))
          ($demeIds (createDemeIds $nExpansion $nDeme))
         )
     (case $context
       (((mkActionCtx $nTrials $cpxRatio $targetScore) (createDeme $nDeme $demeIds $tree (param actions) (param perceptions)))
        (($prune $fsAlgo $truthTableBScore $itable) (createDeme $nDeme $demeIds $tree $itable $fsAlgo $prune () (param fsScorerType)))))))

(= (createSelectedDemes $exemplar $nExpansion $nDeme (mkActionCtx $nTrials $cpxRatio))
   (createSelectedDemes $exemplar $nExpansion $nDeme
      (mkActionCtx $nTrials $cpxRatio 0)))

;; Adapt the public problem context to the optimizer's existing input shape.
;;
;; For exact experts, mkOptimizerContext carries $maxScore with the scorer.
;; This lets the deme optimizer stop at the precision target supplied by the run.
(= (optimizerContextFor $context $maxScore)
   (case $context
     (((mkActionCtx $nTrials $cpxRatio $targetScore) (mkOptimizerContext $context $maxScore))
      (($prune $fsAlgo
        (mkTruthTableBScore $ratio $size (mkExactExpertScorer $table $activationParams $ensemble $wnorm))
        $itable)
       (mkOptimizerContext (mkTruthTableBScore $ratio $size
                             (mkExactExpertScorer $table $activationParams $ensemble $wnorm)) $maxScore))
      (($prune $fsAlgo $truthTableBScore $itable) $truthTableBScore))))

(= (optimizerContextFor (mkActionCtx $nTrials $cpxRatio) $maxScore)
   (optimizerContextFor (mkActionCtx $nTrials $cpxRatio $maxScore) $maxScore))

;; Adapt the public problem context to the candidate materializer used by
;; `demeToTrees` during the shared merge.
;;
;; For boosting, pass the full scorer with its training weights. The scorer tag
;; selects the batch merge and the behavioral score to save for each tree.
(= (mergeContextFor $context)
   (case $context
     (((mkActionCtx $nTrials $cpxRatio $targetScore) (mkActionCtx $nTrials $cpxRatio $targetScore))
      ;; Carry both the compressed table and the current training weights into the merge.
      (($prune $fsAlgo (mkTruthTableBScore $cpx $sz (mkAdaBoostScorer $table $ensemble)) $itable)
       (mkAdaBoostScorer $table $ensemble))
      (($prune $fsAlgo
        (mkTruthTableBScore $cpx $sz (mkExactExpertScorer $table $activationParams $ensemble $wnorm))
        $itable)
       (mkExactExpertScorer $table $activationParams $ensemble $wnorm))
      ;; Explicitly match when the scoring table is a compressed table (mkCTable)
      (($prune $fsAlgo (mkTruthTableBScore $cpx $sz (mkCTable $map $labels $totalWeight)) $itable)
       (mkCTable $map $labels $totalWeight))
      ;; Fallback for uncompressed table problems: return the canonical input table ($itable)
      (($prune $fsAlgo $truthTableBScore $itable) $itable))))

(= (mergeContextFor (mkActionCtx $nTrials $cpxRatio))
   (mkActionCtx $nTrials $cpxRatio 0))

;; The run starts with no counted scorer calls: seed setup is not charged.
(= (initialEvaluationCount $context) 0)

;; Tree materialization is keyed by deme ID and instance. Boolean subtree
;; scores are additionally keyed only by expression, so a new table run must
;; clear that domain cache before scoring starts.
(= (resetDomainRunCaches $context)
   (let $_trees (clearSpace &treeSpace)
     (case $context
       ((($prune $fsAlgo $truthTableBScore (mkITable $rows $labels)) (resetSubtreeCache))
        ($other True)))))

(= (createInitialInstance $dscMp)
   (let $knobs (MultiMap.values $dscMp) (map-atom $knobs $knob (second (getKnobDefault $knob)))))

;; The ninth hill-climbing state field is the number of actual scorer calls.
(= (hillStateEvaluationCount ($alreadyXover $lastChance $hasImproved $prevCenter $prevStart
       $prevSize $bestCscore $bestScore $actualEvaluations $distance $iteration))
   $actualEvaluations)

;; Optimize one deme under its fair share of the remaining complete-run
;; allowance. The temporary state is restored for direct optimizer callers.
(= (optimizeDemeCounted $demeSpace $optimizerContext $optimize $localLimit)
   (let* (
          ((mkRep (mkKbMap (mkDscMp $dscKbMp)) $tree)
            (getDemeRep $demeSpace))
          ($generatedList (createInitialInstance $dscKbMp))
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

;; Diagnostics materialize each candidate once before treeSpace is cleared.
(= (diagnosticDemeTrees $demes)
   (List.flatten
     (map-atom $demes $demeSpace
       (let* (
              ($rep (getDemeRep $demeSpace))
              ($demeId (getDemeId $demeSpace))
              ($instances (getDemeInstances $demeSpace))
             )
         (map-atom $instances $scoredInst
           (getCandidate $rep $demeId (getInst $scoredInst)))))))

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
         (List.head
           (demeToTrees $rep (mkSInstSet ($rawBest)) $demeId $mergeContext)))))

;; Fold the per-deme raw champions into one expansion-wide raw champion.
(= (bestRawExemplarFromDemes $demes $mergeContext)
   (foldl-atom $demes () $best $demeSpace
     (betterRawExemplar $best (rawBestExemplarFromDeme $demeSpace $mergeContext))))

;; Emit one generation record using already-computed selection, evaluation,
;; archive, raw-score, and penalized-score information.
(= (printGenerationDiagnostics
      $remainingGen $nExpansion $selectedExemplar $selectedVisitCount
      $optimizedDemes $updatedMetaPop ($bestRaw $bestPenalized)
      $actualEvaluations $cumulativeEvaluations)
   (let $candidateTrees (diagnosticDemeTrees $optimizedDemes)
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

;; Choose the exemplar whose raw score is compared with the complete-run target.
;;
;; Selection rules
;; - AdaBoost uses the combined vote. Exact experts use the OR of their selectors.
;; - Both ensembles score the resulting tree on the original table, as in classic MOSES.
;; - Ordinary runs use the archive exemplar with the highest raw score.
;;
;; Parameters
;;   $context - Run context containing the current scorer and complexity ratio.
;;   $metaPop - Archive of selectable exemplars in composite-score order.
;; Returns the model exemplar for the stopping check, or () for an empty ordinary archive.
(= (runChampion $context $metaPop)
   (case $context
     ((($prune $fsAlgo (mkTruthTableBScore $ratio $size (mkAdaBoostScorer $table $ensemble)) $itable)
       (getAdaBoostModel (mkAdaBoostScorer $table $ensemble) $ratio))
      (($prune $fsAlgo
        (mkTruthTableBScore $ratio $size (mkExactExpertScorer $table $activationParams $ensemble $wnorm))
        $itable)
       (getExactExpertModel (mkExactExpertScorer $table $activationParams $ensemble $wnorm) $ratio))
      ($other (if (== $metaPop ()) () (bestRawExemplar $metaPop))))))

;; Package the final result for the caller.
;;
;; Parameters
;;   $context - Run context whose scorer identifies the output mode.
;;   $metaPop - Archive used to assemble the ordinary result list.
;;   $champion - Combined model in boosted runs, or best raw exemplar in ordinary runs.
;; Returns a singleton list for a boosted run or the usual finishMetapop result.
(= (finishRun $context $metaPop $champion)
   (case $context
     ((($prune $fsAlgo (mkTruthTableBScore $ratio $size (mkAdaBoostScorer $table $ensemble)) $itable)
        ($champion))
       (($prune $fsAlgo
         (mkTruthTableBScore $ratio $size (mkExactExpertScorer $table $activationParams $ensemble $wnorm))
         $itable)
        ($champion))
       ($other (finishMetapop $metaPop $champion)))))

;; Merge the optimized demes produced by one expansion.
;;
;; Flow
;; - Ordinary runs merge the demes and update their best raw exemplar.
;; - Boosted runs merge one batch and replace the scorer inside the run context.
;; - The next expansion trains with the updated weights. Stopping uses the flat score
;;   of the combined model returned by runChampion.
;;
;; Parameters
;;   $demes - Optimized deme spaces from this expansion.
;;   $context - Run configuration and the scorer used to optimize those demes.
;;   $metaPop - Archive before the expansion.
;;   $champion - Previously tracked raw best exemplar or ensemble model.
;; Returns (next context, updated archive, champion) or a merge error.
(= (mergeExpansion $demes $context $metaPop $champion)
   (let* (($scorer (mergeContextFor $context))
          ($boosted
           (case $scorer
             (((mkAdaBoostScorer $table $ensemble) True)
              ((mkExactExpertScorer $table $activationParams $ensemble $wnorm) True)
              ($other False)))))
     (if $boosted
         (let* ((($prune $fsAlgo (mkTruthTableBScore $ratio $size $oldScorer) $itable) $context)
                ($merged (mergeBoostedDemes $demes $scorer $metaPop metapopContainsTree)))
           (if-error $merged $merged
             (let* ((($updatedScorer $archive) $merged)
                    ($updatedContext ($prune $fsAlgo (mkTruthTableBScore $ratio $size $updatedScorer) $itable)))
               ($updatedContext $archive (runChampion $updatedContext $archive)))))
         (let $generationBest (bestRawExemplarFromDemes $demes $scorer)
           ($context (mergeDemes $demes $scorer $metaPop)
                     (betterRawExemplar $champion $generationBest))))))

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
     (runMosesCounted $maxGen $maxScore $metaPop $nExpansion $nDeme $context $optimize
                      () $initialEvaluations)))

(= (runMosesCounted $maxGen $maxScore $metaPop $nExpansion $nDeme $context $optimize $visits $cumulativeEvaluations)
   ;; This pre-expansion check can return the initial model without evaluating a deme.
   (let $rawChampion (runChampion $context $metaPop)
     (if (or (<= $maxGen 0)
           (or (rawTargetReached $rawChampion $maxScore)
             (or (not (expansionEnabled $nDeme))
               (evaluationBudgetReached $cumulativeEvaluations))))
          (finishRun $context $metaPop $rawChampion)
         (let $eligible (eligibleExemplars $metaPop $visits (param revisit))
           (if (== $eligible ())
                (finishRun $context $metaPop $rawChampion)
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
           (let $merged (mergeExpansion $optimizedDemes $context $metaPop $rawChampion)
             (if-error $merged $merged
               (let* (
                      ($updatedEvaluations (+ $cumulativeEvaluations $actualEvaluations))
                      ;; The next expansion scores candidates with the weights from this merge.
                      (($updatedContext $updatedMetaPop $updatedRawBest) $merged)
                      ($bestRaw (getScore (getExemplarCscore $updatedRawBest)))
                      ($bestPenalized
                        (if (== $updatedMetaPop ())
                            ()
                            (getExemplarPenScore (OS.getByIdx 0 $updatedMetaPop))))
                      ($_diagnostics
                        (if (param diagnostics)
                            (printGenerationDiagnostics $maxGen $nExpansion $exemplar $selectedVisitCount
                              $optimizedDemes $updatedMetaPop ($bestRaw $bestPenalized) $actualEvaluations $updatedEvaluations)
                            ()))
                      ($_clear (clearSpace &treeSpace))
                      ($_cut (cut))
                     )
                 (if (or (>= $bestRaw $maxScore) (evaluationBudgetReached $updatedEvaluations))
                     (finishRun $updatedContext $updatedMetaPop $updatedRawBest)
                     (runMosesCounted (- $maxGen 1) $maxScore $updatedMetaPop (+ $nExpansion 1)
                       $nDeme $updatedContext $optimize $updatedVisits $updatedEvaluations))))))))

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
