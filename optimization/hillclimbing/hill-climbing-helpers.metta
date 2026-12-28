;; A negative value means that a direct hill-climbing caller has not supplied
;; a share of the complete-run evaluation allowance. Counted deme expansion
;; temporarily replaces it with the budget allocated to that deme.
!(bind! &localEvalLimit (new-state -1))

;; Verbatim port of the Information theoretic bits function from C++.
;; Params: $knobMap: A map of knobs with their multiplicities
;; Returns: Sum of log2(multiplicity) for the knobs in the map.
;; (: informationTheoreticBits (-> (MultiMap (DiscSpec $knob)) Number))
;; C++ measures the information carried by a discrete field, rather than the
;; number of values in that field.  A seven-way ant action knob therefore adds
;; log2(7) bits, not seven bits.
(= (knobInformationBits $knob)
   (let (mkMultip $multiplicity) (getKnobMultip $knob)
     (log-math 2 $multiplicity)))

;; Classic optimization.cc:38 counts log2(5) bits per continuous knob, independent of depth.
;; $knobMap -- Compact continuous map or discrete specification and knob pairs.
;; Returns: Whole information bits used by estimateNeighborhood.
(= (informationTheoreticBits $knobMap)
   (floor-math
     (case $knobMap
       (((mkContinMp $entries) (* (size-atom $entries) (log-math 2 5)))
        ($pairs (foldl-atom (MultiMap.values $pairs) 0 $bits $knob
                  (+ $bits (knobInformationBits $knob))))))))

;; feature selection version of the informationTheoreticBits function
;; In the case of feature selection, the information theoretic bits is simply the number of features we have
;; (: informationTheoreticBitsFs (-> (List Symbol) Number))
(= (informationTheoreticBitsFs $labels)
   (- (List.length $labels) 1))

;; Verbatim port of the Estimate neighborhood function from c++
;; Params: $distance: The hamming distance from the current knob
;;         $knobMap: A map of knobs with their multiplicities
;; Returns: twice the truncated information-bit estimate at distance one, or
;;          its binomial coefficient at greater distances.
;; (: estimateNeighborhood (-> Number (MultiMap (DiscSpec $knob)) Number))
(= (estimateNeighborhood $distance $knobMap)
   (if (== $distance 0)
       1
       ;; C++ stores the floating-point information sum in size_t before using
       ;; it as a neighborhood dimension. `floor-math` is the exact
       ;; nonnegative truncation and remains grounded inside this `let`.
       ;; Match hill_climbing::estimate_neighborhood: an approximate field
       ;; dimension smaller than the requested Hamming distance still has
       ;; one maximally distant combination; it is not an empty neighborhood.
       (let* (($nnEstimate (informationTheoreticBits $knobMap))
              ($clampedDistance (min $distance $nnEstimate)))
          (if (== $clampedDistance 1)
              (* 2 $nnEstimate)
              (binomial $nnEstimate $clampedDistance))))) ;; INFO: Could use a safe binomial coefficient here if the estimate starts becoming very large.

;; similar to the above 'estimateNeighborhood' but this one uses the informationTheoreticBitsFs which is for feature selection
;; (: estimateNeighborhoodFs (-> Number (List Symbol) Number))
(= (estimateNeighborhoodFs $distance $labels)
   (if (== $distance 0)
       1
       (let $nnEstimate (informationTheoreticBitsFs $labels)
        (if (== $distance 1)
             (* 2 $nnEstimate)
             (binomial $nnEstimate $distance))))) ;; INFO: Could use a safe binomial coefficient here if the estimate starts becoming very large.

;; Return an estimate of the number of new instances to search
(= (nNewInstances $distance $maxEvals $currentEvals $totalNeighbors)
   (if (== $distance 0)
       1
       (let*
           (
             ;; TODO: Most of the clamping logic here depends on the usage of number of evals and max number of evals. So best to do it after those are integrated into the system. For now we will be returning the total neighborhood clamped to the max_evals only.
             ;; ($_ (println! (Inside newInstances: $distance $maxEvals $currentEvals $totalNeighbors)))
             ($fractionOfNN (param hcFractionOfNN))
             ($numberOfNewInstances (int (* $totalNeighbors (pow-math $fractionOfNN $distance))))
             ($nLeft (- $maxEvals $currentEvals))
             ($minDemeSize (param hcMinDemeSize))
           )
           (if (< $numberOfNewInstances $minDemeSize)
               (min $nLeft $minDemeSize)
               (min $nLeft $numberOfNewInstances)))))

;; Counts the number of instances at a specific distance from a given instance.
;; Params:
;;   $kbMap: (mkKbMap (mkDscMp $dscMp))
;;   $inst: Reference instance
;;   $dist: Distance to measure
;;   $startIdx: Starting index
;;   $maxCount: Maximum count to return (e.g., 20).
;; Returns:
;;   Count of instances at distance $dist from $inst

;; Count combinations at one exact distance from the current instance.
;; The distance-zero result represents the unchanged instance and the index
;; guard prevents recursive calls from reading beyond the final knob.
;; For each knob, skip it or change it, and add the counts from the
;; remaining knobs.
;; (: countNeighborhoodFromIdx (-> KnobMap Instance Number Number Number Number))
(= (countNeighborhoodFromIdx (mkKbMap (mkDscMp $dscMp)) $inst $dist $startIdx $maxCount)
   (if (== $dist 0)
       1
       (if (>= $startIdx (MultiMap.length $dscMp))
           0
           (let*
             (
               (($kbSpec $knob) (MultiMap.getByIdx $startIdx $dscMp))
               ((mkMultip $multip) (getKnobMultip $knob))
               ($updatedNumInstances
                 (countNeighborhoodFromIdx
                   (mkKbMap (mkDscMp $dscMp)) $inst $dist
                   (+ $startIdx 1) $maxCount))
             )
             (if (> $updatedNumInstances $maxCount)
                 $updatedNumInstances
                 (+ $updatedNumInstances
                    (* (- $multip 1)
                       (countNeighborhoodFromIdx
                         (mkKbMap (mkDscMp $dscMp)) $inst
                         (- $dist 1) (+ $startIdx 1) $maxCount))))))))

;; True when every knob in the map has multiplicity 2 (boolean).
(= (allBooleanKnobs (mkKbMap (mkDscMp ()))) True)
(= (allBooleanKnobs (mkKbMap (mkDscMp (cons ($spec $knob) $tail))))
   (let (mkMultip $multip) (getKnobMultip $knob)
     (if (== $multip 2)
         (allBooleanKnobs (mkKbMap (mkDscMp $tail)))
         False)))

;; An all-Boolean map has a direct binomial count, capped for callers that
;; only need a bounded neighborhood estimate. binomial is 0 when $dist
;; exceeds the number of knobs. Other maps use the per-knob recursion.
;; (: countNeighborhood (-> KnobMap Instance Number Number Number))
(= (countNeighborhood (mkKbMap (mkDscMp $dscMp)) $inst $dist $maxCount)
   (if (== $dist 0)
       1
       (if (allBooleanKnobs (mkKbMap (mkDscMp $dscMp)))
           (min $maxCount (binomial (MultiMap.length $dscMp) $dist))
           (countNeighborhoodFromIdx (mkKbMap (mkDscMp $dscMp)) $inst $dist 0 $maxCount))))

;; factorial
;; (: factorial (-> Number Number))
(= (factorial $n)
   (if (<= $n 1) 1 (* $n (factorial (- $n 1)))))

;; binomial coefficient
;; (: binomial (-> Number Number Number))
(= (binomial $n $k)
   (if (or (< $k 0) (> $k $n))
       0
       (/ (factorial $n) (* (factorial $k) (factorial (- $n $k))))))

;; Feature selection version of countNeighborhoodFromIdx
;; uses the binomial coefficient to count the number of instances at a specific distance from a given instance.
;; (: countNeighborhoodFromIdxFs (-> Instance Number Number Number Number))
(= (countNeighborhoodFromIdxFs (mkInst $instance) $dist $startIdx $maxCount)
   (if (== $dist 0)
       1
       (min $maxCount (binomial (- (List.length $instance) $startIdx) $dist))))

;; Feature selection version of countNeighborhood
;; uses the countNeighborhoodFromIdxFs
;; (: countNeighborhoodFs (-> Instance Number Number Number))
(= (countNeighborhoodFs $instance $dist $maxCount)
   (countNeighborhoodFromIdxFs $instance $dist 0 $maxCount))

;; Exclude duplicate proposals and instances that already have a score.
;; $sampledRows -- New rows with the same initial score.
;; $existingRows -- Previously scored rows.
;; Returns: Fresh rows in first occurrence order.
(= (uniqueUnseenScoredInstances $sampledRows $existingRows)
   (let $existing (List.map getInst $existingRows)
     (filter-atom (unique-atom $sampledRows) $row
       (not (once (is-member (getInst $row) $existing))))))

;; Keep the scored prefix intact for incremental scoring after sampling or crossover.
;; $demeSpace -- Deme that owns the current rows.
;; $newInstances -- Sampled or crossed instances with placeholder scores.
;; Returns: Updated instance set and number of previously unseen instances.
(= (appendNewInstances $demeSpace $newInstances)
   (let* (($existing (getDemeInstances $demeSpace))
          ($fresh (uniqueUnseenScoredInstances $newInstances $existing))
          ($rows (List.concat $existing $fresh))
          ($_stored (setDemeInstances $demeSpace $rows)))
     ((mkSInstSet $rows) (size-atom $fresh))))

;; Combine offspring in simplex order and clear inactive continuous trits.
;; $demeSpace -- Deme that receives the new rows.
;; $newInstances1 -- One-simplex offspring.
;; $newInstances2 -- Two-simplex offspring.
;; $newInstances3 -- Three-simplex offspring.
;; Returns: The updated instance set and the number of fresh rows.
(= (mergeOffspring $demeSpace $newInstances1 $newInstances2 $newInstances3)
   (mergeOffspring $demeSpace (List.concat $newInstances1 (List.concat $newInstances2 $newInstances3))))

;; Append standalone crossover results when the caller has no prepared field schema.
;; $demeSpace -- Deme containing the representation and scored rows.
;; $offspring -- Proposals in simplex order.
;; Returns: Updated instance set and the number of new rows.
(= (mergeOffspring $demeSpace $offspring)
   (let $rows (case (getDemeRep $demeSpace)
                (((mkRep (mkKbMap (mkContinMp $entries)) $tree)
                  (canonicalizeOffspring (continFieldSchema (mkContinMp $entries)) $offspring))
                 ($other $offspring)))
     (appendNewInstances $demeSpace $rows)))

;; Clear moves after Stop before comparing offspring with stored vectors.
;; $fields -- Validated continuous coordinates.
;; $offspring -- Proposals from the simplex operators.
;; Returns: Canonical proposals in the same order.
(= (canonicalizeOffspring (mkFieldSchema $fields) $offspring)
   (map-atom $offspring (mkSInst (mkPair (mkInst $values) $score))
     (mkSInst (mkPair (mkInst (fieldCanonicalValues $fields $values True)) $score))))

;; Keep the population-based interface for simulated annealing.
;; $demeSize -- Number of rows before the step.
;; $nNewInstances -- Requested offspring count.
;; $sampleStart -- Start of the previous sample.
;; $sampleSize -- Number of parents.
;; $centerInst -- Previous center.
;; $demeSpace -- Source of the scored parents and destination of fresh rows.
;; Returns: Updated instance set and number of new rows.
(= (crossover $demeSize $nNewInstances $sampleStart $sampleSize $centerInst $demeSpace)
   (let $parents (sampleWindow (getDemeInstances $demeSpace) $sampleStart $sampleSize)
     (mergeOffspring $demeSpace (crossover $parents $nNewInstances $centerInst))))

;; Share the same scored parents across all three simplex operators.
;; $parents -- Previous sample, including parents scored in earlier iterations.
;; $nNewInstances -- Maximum number of offspring.
;; $centerInst -- Center from which the parents were generated.
;; Returns: All offspring in simplex order, before duplicate removal.
(= (crossover $parents $nNewInstances $centerInst)
   (let* (($nToMake (min $nNewInstances (param hcCrossoverPopSize)))
          ;; Classic gives the remainder to the one-simplex operator.
          ($share (int (/ $nToMake 3)))
          ($one (crossTopOne $parents (+ $share (% $nToMake 3)) $centerInst))
          ($two (crossTopTwo $parents $share $centerInst))
          ($three (crossTopThree $parents $share $centerInst)))
     (List.concat $one (List.concat $two $three))))

;; Raw fitness is tracked independently from the penalized center score.
(= (bestRawScore $scoredInstances)
   (foldl-atom $scoredInstances () $bestRaw $scoredInst
     (let* (((mkSInst (mkPair $inst $score)) $scoredInst)
            ($raw (getScore $score)))
       (if (== $bestRaw ()) $raw (max $bestRaw $raw)))))

;; Project the raw-best score directly from a deme's attached scored rows.
(= (bestRawDeme $demeSpace)
   (bestRawScore (getDemeInstances $demeSpace)))

;; `()` is a safe cache-miss marker because real scores are constructed values.
(= (cachedScoreForTree $tree ()) ())
(= (cachedScoreForTree
      $tree
      (cons (mkTreeScore $cachedTree $cachedScore) $rest))
   (if (== $tree $cachedTree)
       $cachedScore
       (cachedScoreForTree $tree $rest)))

;; Prepare a regression table at run entry or before scoring a standalone batch.
;; $context -- Scoring context for any domain.
;; Returns: The context with prepared regression data, or the original context for other domains.
(= (prepareScoringContext $context)
   (case $context
     (((mkContinCtx (mkITable $columns $labels) $loss $coefficient)
       (mkContinCtx (prepareContinTable (mkITable $columns $labels)) $loss $coefficient))
      ($other $context))))

;; Decode each candidate with the feature order used by its scorer.
;; $rep -- Representation for the current deme.
;; $id -- Deme identifier for discrete candidates.
;; $inst -- Raw knob settings.
;; $context -- Scoring context with raw or prepared regression data.
;; Returns: The candidate for both the score cache and the scorer, or a tagged error.
(= (materializeCandidateForContext $rep $id $inst $context)
   (case $context
     (((mkContinCtx $table $loss $coefficient)
       ;; A standalone reconstruction needs only the feature labels. Leave cell checks to scoring.
       (case $table
         (((mkContinData (mkITable $columns $labels) $targets $rows)
           (finalizeContinCandidate (getRepTree $rep) $inst $labels))
          ((mkITable $columns $labels)
           (if (and (isExpression $labels) (!= $labels ()))
               (finalizeContinCandidate (getRepTree $rep) $inst (List.takeN (- (size-atom $labels) 1) $labels))
               (mkCEvalError "InvalidTable")))
          ((mkCEvalError $reason) $table)
          ($bad (mkCEvalError "InvalidTable")))))
      ;; Action knobs live in the representation even after treeSpace has been cleared.
      ((mkActionScoreContext $ratio $trials) (getCandidateHelper $inst (getRepTree $rep)))
      ((mkActionCtx $trials $ratio $target) (getCandidateHelper $inst (getRepTree $rep)))
      ($other (getCandidate $rep $id $inst)))))

;; Score a materialized program without reconstructing it through the
;; representation-specific scorer.
(= (scoreMaterializedTree $tree
                          ((mkITable $rows $labels) $complexityRatio))
   (getCscore (mkITable $rows $labels) $tree
              $complexityRatio &bscoreCache))
;; The action arm receives a tagged packed payload from the optimizer. A
;; numeric-headed tuple is interpreted as a partial application by PeTTa.
(= (scoreMaterializedTree $tree (mkActionScoreContext $complexityRatio $nTrials))
   (getActionCscore $tree (mkActionCtx $nTrials)
                    $complexityRatio &actionScoreCache))
(= (scoreMaterializedTree $tree (mkActionCtx $nTrials $complexityRatio $targetScore))
   (getActionCscore $tree (mkActionCtx $nTrials)
                    $complexityRatio &actionScoreCache))

;; Score a finalized continuous tree in the same context used by the candidate cache.
;; $tree -- Reduced candidate or a tagged construction error.
;; $table -- Raw or prepared regression data.
;; $loss -- Regression loss.
;; $coefficient -- Complexity cost per unit.
;; Returns: A composite score or worstCscore.
(= (scoreMaterializedTree $tree (mkContinCtx $table $loss $coefficient))
   (case (continScoreTree $tree $table $loss $coefficient)
     (((mkCEvalError $reason) (worstCscore))
      ($score $score))))

;; New rows are marked explicitly with worstCscore. Structural comparison
;; states that invariant directly and cannot misclassify a legitimate, very
;; poor score through an arbitrary numeric threshold.
(= (scoreNeedsEvaluation $score) (== $score (worstCscore)))

;; Seed both the batch cache and run cache from rows that already carry real
;; scores. A new vector that reduces to an old program then reuses that score.
(= (seedTreeScoreCache () $rep $id $context $cache) $cache)
(= (seedTreeScoreCache
      (cons (mkSInst (mkPair $inst $score)) $rest)
      $rep $id $context $cache)
   (let $nextCache
        (if (scoreNeedsEvaluation $score)
            $cache
            (let* (
                   ($tree
                     (materializeCandidateForContext
                       $rep $id $inst $context))
                   ($_global
                     (cacheCandidateScore $context $tree $score))
                  )
              (if (== (cachedScoreForTree $tree $cache) ())
                  (cons (mkTreeScore $tree $score) $cache)
                  $cache)))
     (seedTreeScoreCache
       $rest $rep $id $context $nextCache)))

;; Preserve input order and count only a genuinely new scorer invocation.
(= (scoreNewInstancesCachedCounted
      () $rep $id $context $treeScoreCache)
   (() 0 $treeScoreCache))
(= (scoreNewInstancesCachedCounted
      (cons (mkSInst (mkPair $inst $score)) $rest)
      $rep $id $context $treeScoreCache)
   (if (scoreNeedsEvaluation $score)
       (let* (
              ($tree
                (materializeCandidateForContext
                  $rep $id $inst $context))
              ($batchScore
                (cachedScoreForTree $tree $treeScoreCache))
              ($runScore
                (if (== $batchScore ())
                    (cachedCandidateScore $context $tree)
                    $batchScore))
              (($resolvedScore $didEvaluate $updatedCache)
                (if (== $runScore ())
                    (let* (($newScore (scoreMaterializedTree $tree $context))
                           ($_cached
                             (cacheCandidateScore $context $tree $newScore)))
                      ($newScore
                       1
                       (cons (mkTreeScore $tree $newScore)
                             $treeScoreCache)))
                    ($runScore
                     0
                     (if (== $batchScore ())
                         (cons (mkTreeScore $tree $runScore)
                               $treeScoreCache)
                         $treeScoreCache))))
              (($scoredRest $restCount $finalCache)
                (scoreNewInstancesCachedCounted
                  $rest $rep $id $context $updatedCache))
             )
         ((cons (mkSInst (mkPair $inst $resolvedScore)) $scoredRest)
          (+ $didEvaluate $restCount)
          $finalCache))
       (let ($scoredRest $restCount $finalCache)
            (scoreNewInstancesCachedCounted
              $rest $rep $id $context $treeScoreCache)
         ((cons (mkSInst (mkPair $inst $score)) $scoredRest)
          $restCount
          $finalCache))))

;; Seed local deduplication from attached scores, score every unresolved row at
;; most once, and return the exact number of newly invoked scorers.
(= (scoreNewInstancesCounted $instances $rep $id $scoringContext)
   (let* (
          ($context (prepareScoringContext $scoringContext))
          ($initialCache
            (seedTreeScoreCache $instances $rep $id $context ()))
          (($scored $count $finalCache)
            (scoreNewInstancesCachedCounted
              $instances $rep $id $context $initialCache))
         )
     ($scored $count)))

;; Incrementally score a complete instance set while preserving its wrapper.
(= (transformIncremental (mkSInstSet $instances) $rep $id $context)
   (let ($scored $count)
        (scoreNewInstancesCounted $instances $rep $id $context)
     ((mkSInstSet $scored) $count)))

;; Sampling and crossover both append new rows after the existing scored
;; population. Preserve that prefix byte-for-byte and traverse only the suffix
;; that can need work. This avoids rematerializing an ever-growing deme twice
;; on every hill-climbing iteration.
(= (transformAppendedIncremental
      (mkSInstSet $instances) $prefixSize $rep $id $scoringContext)
   (let* (
          ($context (prepareScoringContext $scoringContext))
          ($prefix (List.takeN $prefixSize $instances))
          ($suffix (List.drop $prefixSize $instances))
          (($scoredSuffix $count $finalCache)
            (scoreNewInstancesCachedCounted
              $suffix $rep $id $context ()))
         )
     ((mkSInstSet (List.concat $prefix $scoredSuffix)) $count)))

;; Feature-selection hill climbing has no representation/id pair, but it still
;; appends new rows after an already-scored prefix. Score only that suffix and
;; report its real row count instead of rescoring the accumulated population.
(= (transformAppendedFeatureSelection
      (mkSInstSet $instances) $prefixSize $transformFunction $itable
      $miConfidence $prePenalty $preMinActivation $preMaxActivation
      $prePositive $scorerType)
   (let* (
          ($prefix (List.takeN $prefixSize $instances))
          ($suffix (List.drop $prefixSize $instances))
          ($scoredSuffix
            ($transformFunction
              (mkSInstSet $suffix) $itable
              $miConfidence $prePenalty $preMinActivation
              $preMaxActivation $prePositive $scorerType))
          ((mkSInstSet $scoredRows) $scoredSuffix)
         )
     ((mkSInstSet (List.concat $prefix $scoredRows))
      (List.length $suffix))))

;; Direct hill-climbing callers may provide an already-scored initial deme.
;; Seed those attached scores once at the public boundary; recursive iterations
;; then use the run cache and the suffix-only path above.
(= (seedAttachedCandidateScores $demeSpace $context)
   (let* (
          ($rep (getDemeRep $demeSpace))
          ($id (getDemeId $demeSpace))
          ($instances (getDemeInstances $demeSpace))
         )
     (seedTreeScoreCache $instances $rep $id (prepareScoringContext $context) ())))
;; Return a feature-selection population without changing the caller's stored rows.
;; $size -- Population size before the step.
;; $nNewInstances -- Requested offspring count.
;; $sampleStart -- Start of the previous sample.
;; $sampleSize -- Number of parents.
;; $centerInst -- Center used to generate the sample.
;; $demeSpace -- Deme containing scored feature masks.
;; Returns: Updated instance set and number of fresh masks.
(= (crossoverFs $size $nNewInstances $sampleStart $sampleSize $centerInst $demeSpace)
   (let* (($before (getDemeInstances $demeSpace))
          ($parents (sampleWindow $before $sampleStart $sampleSize))
          ($offspring (crossTopOneFs $parents $nNewInstances $centerInst))
          ($fresh (uniqueUnseenScoredInstances $offspring $before)))
     ((mkSInstSet (List.concat $before $fresh)) (size-atom $fresh))))

;; (: returnBest (-> (ScoredInstance Number) (ScoredInstance Number) (ScoredInstance Number)))
(= (returnBest (mkSInst $inst1) (mkSInst $inst2)) (returnBest < (mkSInst $inst1) (mkSInst $inst2)) )

;; (: returnBest (-> (-> $score $score Bool) (ScoredInstance $score) (ScoredInstance $score) (ScoredInstance $score)))
(= (returnBest $lessFn (mkSInst $inst1) (mkSInst $inst2))
   (if (apply $lessFn (Pair.second $inst1) (Pair.second $inst2))
       (mkSInst $inst2)
       (mkSInst $inst1)))

(= (getDiscMap (mkRep (mkKbMap (mkDscMp $disc)) $tree)) $disc)

(= (getTTableParams (mkTruthTableBScore $cpxCoeff $size $iTable))
    ($cpxCoeff $size $iTable)
)
(= (getITableParams (mkITable $rows $labels))
    ($rows $labels)
)

;; The configured feature selection hyper parameters, in the order the scorers read them.
(= (defaultFsHyperparams)
   ((param fsMiConfi) (param fsPrePenalty) (param fsPreMinActivation) (param fsPreMaxActivation) (param fsPrePositive)))

;; Appends the scorer name, which is what the scorers expect in the last slot.
;; The name is quoted because `mi` is also a similarity scorer, so an unquoted
;; ($scorerType) would be evaluated as a call to it.
(= (withFsScorer $fsHyperparams $scorerType)
   (union-atom $fsHyperparams (quote ($scorerType))))

;; Shapes accepted for the second `mkParams` slot:
;;   ()                              -- defaults, scored by mutual information
;;   a scorer symbol, mi or pre      -- defaults, scored by that scorer
;;   the full hyper parameter tuple  -- used as is
;; A scorer name is matched on metatype rather than on Symbol: `mi` is also the
;; name of a similarity scorer, which makes it Grounded instead of Symbol.
(= (normalizeFsHyperparams $fsScorer)
   (if (== (get-metatype $fsScorer) Expression)
       (if (== $fsScorer ())
           (withFsScorer (defaultFsHyperparams) mi)
           $fsScorer)
       (withFsScorer (defaultFsHyperparams) $fsScorer)))

;; Hillclimbing implementation
;;
;; Algorithm:
;; Takes the maximum distance and best possible scores.
;; Takes the number of iteration under consideration.
;; Tracks the best score found so far as well.
;; Start with center instance and previous center as the same instance
;; Iterates until a certain criterion is met.
;;    Criteria: If either the best possible score is found or the maximum distance has reached.
;;    Steps:
;;      Estimate neighborhood
;;      Number of new instances
;;      Cross over if iteration is > 1 and (either minimum in a deme is greater than 3 or last chance) and not already crossed over. Set the already cross over as true.
;;      Sample new instances if not cross over
;;      Change the prevCenter with centerInstance
;;      Score every instance in the deme using the scorer
;;      Get the best instance in the deme and make sure it is greater than the best instance so far.
;;      Check if the score has improve, if so update the center instance by the best instance found. Set the distance to 1. and change already xover to false.
;;      If not, check if no crossover was made and if so increase the distance by 1.
;;      If it is the first time through the loop, we should not exit but we should set the distance to 1 and retry the iteration.

;; Select the regression scorer for a continuous context. Both domains share the recursive loop.
;; $demeSpace -- Deme and its representation.
;; $context -- Continuous regression context or Boolean truth-table scorer.
;; $centerInst -- Initial settings.
;; Returns: Best instance, updated deme and search state.
(= (hillClimbing $demeSpace $context $centerInst)
   (case $context
     (((mkContinCtx $table $loss $coefficient)
       (hillClimbing $demeSpace $context $centerInst (mkParams continScoreTree 0)))
      ($other (hillClimbing $demeSpace $context $centerInst (mkParams applyComplexityBasedScore ()))))))

;; Apply the scorer's minimum improvement as in optim_parameters::score_improved.
;; $score -- New penalized score.
;; $best -- Previous penalized score.
;; $minimum -- Absolute gain, or a negative fraction for a relative gain.
;; Returns: True when the new score clears the required gain.
(= (scoreImproved $score $best $minimum)
   (> $score (+ $best (if (< $minimum 0) (* (- 0 $minimum) (abs-math $best)) $minimum))))

;; (: hillClimbing (-> DemeSpace (TruthTableBScore $a) Instance $Scorer (Instance DemeSpace $state)))
;; The second slot of `mkParams` carries the arguments the chosen scorer needs:
;;   continScoreTree                  -- raw regression score target
;;   applyComplexityBasedScore        -- ()
;;   applyMutualInformationBasedScore -- ($miConfi $prePenalty $preMinActivation
;;                                        $preMaxActivation $prePositive $scorerType),
;;                                       or () to fall back to the defaults
;;   applyActionBasedScore            -- ($nTrials $complexityRatio)
;; ($optimize $demeSpace $targetScore $inst (mkParams applyActionBasedScore ($nTrials $complexityRatio)))
(= (hillClimbing $demeSpace $tTableBscorer $centerInst (mkParams $scorer $scorerArgs))
  (case (mkParams $scorer)
    (
      ;; Validate the layout at entry. Reuse the schema and prepared data across iterations.
      ((mkParams continScoreTree)
       (let* (($rep (getDemeRep $demeSpace))
              ($schema (continFieldSchema $rep))
              ($initial (case $schema
                          (((mkCEvalError $reason) $schema)
                           ($valid (canonicalizeValidatedInstance $valid $centerInst))))))
         (case $initial
           (((mkCEvalError $reason) $initial)
            ($center
             (let* (((mkRep (mkKbMap (mkContinMp $entries)) $tree) $rep)
                    ($context (prepareScoringContext $tTableBscorer))
                    ($_seed (seedAttachedCandidateScores $demeSpace $context))
                    ($maxDist (min (param maxDist) (size-atom $entries))))
               (hillClimbing ($maxDist (param minXoverNeighbors) $scorerArgs)
                 (False False False $center 0 0 (worstCscore) (* -1 (pow-math 10 308)) 0 0 1)
                 $demeSpace ((mkContinMp $entries) 0 $schema $context)
                 $center () estimateNeighborhood crossover sampleNeighborhood transform)))))))
      ((mkParams applyComplexityBasedScore)
        (let*
          (
            ($representation (getDemeRep $demeSpace))
            ($disc (getDiscMap $representation))
            (($cpxCoeff $size $iTable) (getTTableParams $tTableBscorer))
            ($_seedAttached
              (seedAttachedCandidateScores $demeSpace ($iTable $cpxCoeff)))
          )
          (hillClimbing ((min (param maxDist) (List.length (second $centerInst))) (param minXoverNeighbors) 0)
                        (False False False $centerInst 0 0 (worstCscore) (* -1 (pow-math 10 308)) 0 0 1)
                        $demeSpace
                        ($disc $cpxCoeff $size $iTable)
                        $centerInst
                        ()
                        estimateNeighborhood crossover
                        sampleNeighborhood transform)))
      ((mkParams applyMutualInformationBasedScore)
        (let*
          (
            ;; ($_ (println! $tTableBscorer))
            (($rows $labels) (getITableParams $tTableBscorer))
            ;; ($_ (println! (iTable: $tTableBscorer)))
            ;; ($_ (println! (Rows: $rows)))
            ;; ($_ (println! (Labels: $labels)))
            ;; ($miConfi $prePenalty $preMinActivation $preMaxActivation $prePositive $scorerType)
            ($fsHyperparams (normalizeFsHyperparams $scorerArgs))
          )
          ;; Mutual information and precision both peak at 1.0, unlike the deme
          ;; scores which peak at 0.
          (hillClimbing ((min (param maxDist) (List.length (second $centerInst))) (param minXoverNeighbors) 1.0) (False False False $centerInst 0 0 0 0 0 0 1)
              $demeSpace
              ($labels $rows () ())
              $centerInst
              $fsHyperparams
              estimateNeighborhoodFs crossTopOneFs
              sampleNeighborhoodFs transformFs
          )))
      ((mkParams applyActionBasedScore)
        (let*
          (
            ($representation (getDemeRep $demeSpace))
            ($disc (getDiscMap $representation))
            (($nTrials $complexityRatio) $scorerArgs)
            ;; $tTableBscorer is the scalar target score for this action arm.
            ($targetPenScore $tTableBscorer)
          )
          ;; Action runs reuse $rowOCoeff for the trial count, $size for mkActionCtx
          ;; and $iTable for the complexity ratio.
          ;; TODO Pass a scoring context to hillClimbing so the loop need not reconstruct it.
          (hillClimbing ((param maxDist) (param minXoverNeighbors) $targetPenScore)
                        (False False False $centerInst 0 0 (worstCscore) (* -1 (pow-math 10 308)) 0 0 1)
                        $demeSpace
                        ($disc $nTrials mkActionCtx $complexityRatio)
                        $centerInst
                        ()
                        estimateNeighborhood crossover
                        sampleNeighborhood transform)))
    )))

(= (hillClimbing ($maxDist $minXoverNeighbors $bestPossibleScore) ;; Constant parameters
                 ($alreadyXover $lastChance $prevHasImproved $prevCenter $prevStart $prevSize $bestSscore $bestScore $currentNInstances $d $i)
                 $demeSpace
                 ($neighborhood $rowOCoeff $size $iTable)
                 $centerInst
                 $fsHyperparams
                 $estimateFunction $crossoverFunction $samplingFunction $transformFunction) ;; Helper functions
   (let*
      (
        ;; Long searches can execute thousands of iterations, so progress
        ;; output is controlled uniformly for every problem.
        ($progressEnabled (param diagnostics))
        ($_blank (if $progressEnabled (println! "") ()))
        ($_iteration (if $progressEnabled (println! (Iteration $i running)) ()))

        ($totalNNeighbors ($estimateFunction $d $neighborhood))
        ($_neighborhoodEstimate
          (if $progressEnabled
              (println! (HillClimbingNeighborhoodEstimate
                           (distance $d) (neighbors $totalNNeighbors)))
              ()))

        ($rep (getDemeRep $demeSpace))
        ($id (getDemeId $demeSpace))
        ;; A feature-selection DemeSpace holds an empty rep and an empty id.
        ($isFeatureSelection (or (== $rep (mkRep () ())) (== $id (mkDemeId ()))))

        ;; Counted expansion installs this deme's fair share of the remaining
        ;; complete-run budget. Direct calls fall back to maxEvals. A large
        ;; numeric allowance represents the documented negative/unlimited mode.
        ($outerLimit (get-state &localEvalLimit))
        ($configuredLimit
          (if (< $outerLimit 0) (param maxEvals) $outerLimit))
        ($maxEvals
          (if (< $configuredLimit 0)
              (pow-math 10 18)
              $configuredLimit))
        ($continuous (case $size (((mkFieldSchema $fields) True) ($other False))))
        ($nNewNeighbors (if (and $continuous (>= $currentNInstances $maxEvals)) 0
                            (nNewInstances $d $maxEvals $currentNInstances $totalNNeighbors)))

        ;; Evaluation count and population index are different quantities.
        ($currentDemeSize
          (if $isFeatureSelection
              $currentNInstances
              (List.length (getDemeInstances $demeSpace))))

        ($largeNbh (>= $totalNNeighbors $minXoverNeighbors))
        ;; Honor the C++ crossover switch.
        ($xOver (and (param hcCrossover)
                     (and (> $i 2)
                          (and (>= $currentDemeSize 3)
                               (and (not $alreadyXover) (or $largeNbh $lastChance)))))) ;; INFO: Has to be greater than 2 minimum.
        ($_crossover (if $progressEnabled (println! (Crossover: $xOver)) ()))
        ($_center
          (if $progressEnabled
              (println! (CenterInst: (second $centerInst)))
              ()))
        ($_size (if $progressEnabled (println! (size: $size)) ()))
        ($_neighborhood
          (if $progressEnabled
              (println! ($totalNNeighbors : $nNewNeighbors : $d))
              ()))
        ;; Classic samples parents from the entire previous batch. Resolve their scores only on crossover.
        ($proposals
          (if $xOver
              (let* (($parents (sampleWindow (getDemeInstances $demeSpace) $prevStart $prevSize))
                     ($offspring ($crossoverFunction $parents $nNewNeighbors $prevCenter)))
                (if $continuous (canonicalizeOffspring $size $offspring) $offspring))
              (case $size
                ((() ($samplingFunction $totalNNeighbors $nNewNeighbors $centerInst
                                        (mkITable $rowOCoeff $neighborhood) $d))
                 ((mkFieldSchema $fields)
                  ($samplingFunction $totalNNeighbors $nNewNeighbors $centerInst $size $demeSpace $d))
                 ($other ($samplingFunction $totalNNeighbors $nNewNeighbors $centerInst $demeSpace $d))))))
        ;; Store each vector once. Filtering changes the scoring queue, never the next parent pool.
        (($updatedInstSet $freshCount) (appendNewInstances $demeSpace $proposals))
        ($sampleSize (size-atom $proposals))
        ;; An entirely fresh sample occupies one range. Otherwise keep this batch's instance keys in draw order.
        ;; At center (2 1), crossover needs (2 2) and (2 0) from earlier steps alongside the new (1 1).
        ;; Only the next iteration reads these keys. The deme still stores one row per instance.
        ($sampleStart (if (or (== $freshCount $sampleSize) (not (param hcCrossover)))
                          $currentDemeSize
                          (mkSample (List.map getInst $proposals))))
        ;; deconstruct the hyper params for fs function
        (($miConfi $prePenalty $preMinActivation $preMaxActivation $prePositive $scorerType) (if (== () $fsHyperparams) (() () () () () ()) $fsHyperparams))

        ;; The $continuous check binds $other to mkActionCtx for action runs.
        ;; Reusing $other here would make the numeric complexity ratio fail to match.
        ($incrementalContext
          (case $iTable
            (((mkContinCtx $table $loss $coefficient) $iTable)
             ((mkITable $rows $labels) ($iTable $rowOCoeff))
             ($complexityRatio (mkActionScoreContext $complexityRatio $rowOCoeff)))))
        ($scoreBatch
          (if $isFeatureSelection
              (transformAppendedFeatureSelection
                $updatedInstSet $currentDemeSize $transformFunction
                (mkITable $rowOCoeff $neighborhood)
                $miConfi $prePenalty $preMinActivation
                $preMaxActivation $prePositive $scorerType)
              (transformAppendedIncremental
                $updatedInstSet $currentDemeSize
                $rep $id $incrementalContext)))
        (($scoredSet $actualNewEvals) $scoreBatch)
        ((mkSInstSet $scoredInstances) $scoredSet)
        ($updatedEvalCount (+ $currentNInstances $actualNewEvals))
        ($_evalDiagnostics
          (if $progressEnabled
              (println! (HillClimbingEvaluations
                           (actualNew $actualNewEvals)
                           (cumulativeLocal $updatedEvalCount)))
              ()))

        ($_stored (setDemeInstances $demeSpace $scoredInstances))


        ;; ($sExprList (List.listToExpr $scoredInstances))
        ;; ($amr (map-atom $sExprList $inst (let (mkSInst $x) $inst (println! (Inst: (List.listToExpr (second (Pair.first $x))) Tree: (preOrder (getCandidate $rep $id (Pair.first $x))) Score: (getPenScore (Pair.second $x)))))))
        ;; ($_ (println! ""))
        ;; ($_ (println! (Scored instances: $scoredInstances)))
        ;; ($_ (println! (Scored instances....)))
        ;; ($_ (println! ""))

        ((mkSInst $newBestInstPair) (List.foldl hillScoreHelper (mkSInst (mkPair $centerInst $bestSscore)) $scoredInstances))
        ($newBestScore (if $isFeatureSelection 
                          (Pair.second $newBestInstPair)
                          (getPenScore (Pair.second $newBestInstPair)))) ;; This could be the original best candidate or a new one.
        ($hasImproved (if $continuous
                          (scoreImproved $newBestScore $bestScore (param continMinImprovement))
                          (> $newBestScore (+ $bestScore (param hcScoreImprovedThreshold)))))

        ;; ($_ (println! (Best instance: (Pair.first $newBestInstPair))))
        ;; ($_ (println! (Best candidate: (preOrder (getCandidate $rep (Pair.first $newBestInstPair))))))
        ($_best
          (if $progressEnabled
              (println! (New best score: $newBestScore))
              ()))
        ;; ($_ (println! ""))

        ($nextCenterInst (if $hasImproved (Pair.first $newBestInstPair) $centerInst))
        ($nextBestScore (if $hasImproved $newBestScore $bestScore))
        ($nextBestSscore (if $hasImproved (Pair.second $newBestInstPair) $bestSscore))
        ($nextDistance (if $hasImproved 1 (if (not $xOver) (+ 1 $d) $d)))

        ;; ($_ (println! (NextDistance: $nextDistance)))

        ;; Continuous distance counts knobs. Do not expand a zero-width or exhausted deme.
        ($scanFirstNeighbors
          (if $continuous
              (and (== $d 0) (and (> $maxDist 0) (< $updatedEvalCount $maxEvals)))
              (and (== $totalNNeighbors 1) (== $nextDistance 1))))
        ($hillStepResult (if $scanFirstNeighbors
                                  (hillClimbing ($maxDist $minXoverNeighbors $bestPossibleScore)
                                                ((and $xOver (not $hasImproved)) $lastChance $hasImproved $centerInst $prevStart $prevSize $nextBestSscore $nextBestScore $updatedEvalCount $nextDistance (+ 1 $i)) ;; Updated state
                                                $demeSpace
                                                ($neighborhood $rowOCoeff $size $iTable)
                                                $nextCenterInst
                                                $fsHyperparams
                                                $estimateFunction $crossoverFunction $samplingFunction $transformFunction)
                                  ($nextCenterInst $demeSpace ((and $xOver (not $hasImproved)) $lastChance $hasImproved $centerInst $sampleStart $sampleSize $nextBestSscore $nextBestScore $updatedEvalCount $nextDistance $i))))
        (($newCenter $demeSpace ($newXover $newLastChance $newHasImproved $newPrevCenter $newPrevStart $newPrevSize $newBestSscore $nextNewBestScore $newCurrentNInstance $newDistance $newI)) $hillStepResult)

        ;; Termination check compares against the scalar `$bestPossibleScore`,
        ;; which carries the *raw* best score (matching classic MOSES). So we
        ;; must extract the raw-score field from the candidate's Cscore here,
        ;; not the penalty-adjusted one -- comparing penScore against a raw
        ;; target would mix the complexity penalty into the threshold.
        ($scoreToCompareBelow
          (if $isFeatureSelection
              $newBestSscore
              (bestRawDeme $demeSpace)))
        ($_bestDiagnostics
          (if $progressEnabled
              (println! (HillClimbingBest
                           (bestRaw $scoreToCompareBelow)
                           (bestPenalized $newBestScore)))
              ()))
        ;; ($_ (println! (Found newBestSscore After (+ 1 $i) iteration is: $newBestSscore $scoreToCompareBelow)))
        ;; ($_ (println! ""))
        ($_ (cut)) ;; Commit choice points before the tail call, as in runMoses.
    )
    (if (<= (- $maxEvals $newCurrentNInstance) 0)
        ;; (trace! (Terminating because of maxEval ending) ...)
        $hillStepResult
        (if (<= $bestPossibleScore $scoreToCompareBelow)
            ;; (trace! (Terminating because of best possible score: $bestPossibleScore found $scoreToCompareBelow) ...)
            $hillStepResult
            (let ($finalCenter $demeSpace ($finalXover $finalLastChance $finalHasImproved $finalPrevCenter $finalPrevStart $finalPrevSize $finalBestCscore $finalNewBestScore $finalCurrentNInstance $finalDistance $finalI))
              ;; Match the C++ "last chance" rule: simplex crossover is tried
              ;; after a stalled nearest-neighbor scan when widening is off,
              ;; or only after widened search has exhausted maxDist.
              (if (and (param hcCrossover)
                       (and (and (not $newHasImproved) (not $newLastChance))
                            (and (not $newXover)
                                 (or (not (param hcWidenSearch))
                                     (< $maxDist $newDistance)))))
                  ;; If we just did the nearest neighbors and found no improvement,
                  ;;  then try again one last time, we may get lucky.
                  (hillClimbing ($maxDist $minXoverNeighbors $bestPossibleScore)
                                ($newXover True $newHasImproved $newPrevCenter $newPrevStart $newPrevSize $newBestSscore $nextNewBestScore $newCurrentNInstance $newDistance (+ 1 $newI)) ;; Updated state
                                $demeSpace
                                ($neighborhood $rowOCoeff $size $iTable)
                                $newCenter
                                $fsHyperparams
                                $estimateFunction $crossoverFunction $samplingFunction $transformFunction)
                  ;; (trace! (Continue to next iteration because of no more last chance)
                          $hillStepResult
                  ;; )
                  )

              (if (< $maxDist $finalDistance)
                  ;; (trace! (Terminating because of maximum distance reached) ...)
                  ($finalCenter $demeSpace ($finalXover False $finalHasImproved $finalPrevCenter $finalPrevStart $finalPrevSize $finalBestCscore $finalNewBestScore $finalCurrentNInstance $finalDistance $finalI))
                  ;; With widening disabled, stop at the local optimum exactly
                  ;; as C++ does.  When enabled, continue at the wider distance.
                  (if (and (not $finalHasImproved) (not (param hcWidenSearch)))
                      ;; (trace! (Terminating because score hasn't improved) ...)
                      ($finalCenter $demeSpace ($finalXover False $finalHasImproved $finalPrevCenter $finalPrevStart $finalPrevSize $finalBestCscore $finalNewBestScore $finalCurrentNInstance $finalDistance $finalI))
                      (hillClimbing ($maxDist $minXoverNeighbors $bestPossibleScore)
                                ($finalXover False $finalHasImproved $finalPrevCenter $finalPrevStart $finalPrevSize $finalBestCscore $finalNewBestScore $finalCurrentNInstance $finalDistance (+ 1 $finalI)) ;; Updated state
                                $demeSpace
                                ($neighborhood $rowOCoeff $size $iTable)
                                $finalCenter
                                $fsHyperparams
                                $estimateFunction $crossoverFunction $samplingFunction $transformFunction)
                    )
                  )
            )
            )

                    )


    )          
)

(= (hillScoreHelper $inst1 $inst2) (returnBest < $inst1 $inst2))
