;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;                 Merge Demes                       ;;
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; Removes adjacent duplicate ScoredInstances from a sorted list, keeping up to $topCnd unique instances.
;; Two neighbours are duplicates when their penalized scores are equal and
;; their materialized trees are equal.
;; Params:
;;    $rep, $id: Representation and deme id, used to materialize trees.
;;    (List (ScoredInstance Cscore)): Sorted list of scored instances.
;;    $topCnd: Maximum number of instances to keep.
;; Return: (List (ScoredInstance Cscore)): List with adjacent duplicates removed, limited by $topCnd.
;; (: removeDupInsts (-> Representation DemeId (List (ScoredInstance Cscore)) Number (List (ScoredInstance Cscore))))
(= (removeDupInsts $rep $id () $topCnd) ())
(= (removeDupInsts $rep $id (cons (mkSInst $x) $tail) $topCnd)
   (if (== $tail ())
       (if (> $topCnd 0) (cons (mkSInst $x) ()) ())
       (let* (
              (($next $rest) (decons-atom $tail))
              ((mkSInst $y) $next)
              ;; PeTTa does not reliably reduce Pair.second when it is nested
              ;; directly inside another user-defined call.  Destructure both
              ;; pairs once so score comparison and materialization receive
              ;; concrete values instead of literal Pair.second expressions.
              ((mkPair $xInst $xScore) $x)
              ((mkPair $yInst $yScore) $y)
              ($lengthOfTail (List.length $tail))
             )
         (if (> $topCnd 0)
             (if (isApproxEq (getPenScore $xScore) (getPenScore $yScore))
                 (let* (
                        ($tr1 (getCandidate $rep $id $xInst))
                        ($tr2 (getCandidate $rep $id $yInst))
                       )
                   (if (== $tr1 $tr2)
                       (removeDupInsts $rep $id (cons (mkSInst $x) $rest) (min-atom ($topCnd $lengthOfTail)))
                       (cons (mkSInst $x) (removeDupInsts $rep $id (cons (mkSInst $y) $rest) (- $topCnd 1)))))
                 (cons (mkSInst $x) (removeDupInsts $rep $id (cons (mkSInst $y) $rest) (- $topCnd 1))))
             ()))) )

;; Extracts up to (param maxCandPerDeme) unique ScoredInstances from a sorted
;; InstanceSet, limited by (param nEval).
;; Params:
;;   $rep, $id: Representation and deme id, used to materialize trees.
;;   (InstanceSet Cscore): Sorted set of scored instances.
;; Return: (List (ScoredInstance Cscore)): List of unique top-scoring instances.
;; (: keepTopUniqueCandidates (-> Representation DemeId (InstanceSet Cscore) (List (ScoredInstance Cscore))))
(= (keepTopUniqueCandidates $rep $id (mkSInstSet $sortedSInstList))
 (let*
 (
    ($nEval            (param nEval))
    ($maxCandsPerDeme  (param maxCandPerDeme))
    ($lenSInstList (List.length $sortedSInstList))
    ($_ (if (param diagnostics)
           (println! (nEval: $nEval LenSInstList: $lenSInstList))
           ()))
    ($topCnd (min-atom ($nEval $lenSInstList)))
    ($_ (if (param diagnostics) (println! (TopCnd: $topCnd)) ()))
    ($uTopCnd (if (>= $maxCandsPerDeme 0) (min-atom ($topCnd $maxCandsPerDeme)) $topCnd))
    ($_ (if (param diagnostics)
           (println! (Keep $uTopCnd Unique instances from
                           (List.length $sortedSInstList)))
           ()))
    ($uniqueTopCandidates (removeDupInsts $rep $id $sortedSInstList $uTopCnd))
 )
 $uniqueTopCandidates
 ))

;; Filters a sorted list of ScoredInstances, removing instances with penalized scores below $botSc, starting from $lastIndex.
;; Params:
;;   (List (ScoredInstance Cscore)): Sorted list of scored instances.
;;   $lastIndex: Index to start checking from (end of list).
;;   $botSc: Minimum penalized score threshold.
;; Return: (List (ScoredInstance Cscore)): Filtered list with low-scoring instances removed.
;; (: filterDemeByScore (-> (List (ScoredInstance Cscore)) Number Number (List (ScoredInstance Cscore))))
(= (filterDemeByScore () $lastIndex $botSc) ())
(= (filterDemeByScore (cons $x $xs) $lastIndex $botSc)
(if (== $lastIndex 0) (cons $x $xs) (let*
(
   ($listOfScoredInsts (cons $x $xs))
   ($lastSInst (List.getByIdx $listOfScoredInsts $lastIndex))
   ($lastSInstScore (getSInstScore $lastSInst))
   ($lastSInstPenScore (getPenScore $lastSInstScore))
)
(if (< $lastSInstPenScore $botSc) 
    (let $lastRemovedList (List.removeAtIdx $listOfScoredInsts $lastIndex) (filterDemeByScore $lastRemovedList (- $lastIndex 1) $botSc))
    (filterDemeByScore $listOfScoredInsts (- $lastIndex 1) $botSc)
    )
)))

;; Trims a sorted list of ScoredInstances: removes the instances below a score
;; range derived from (param complexityTemperature), unless the size is at most
;; (param minPoolSize) or 1.
;; Params:
;;   (List (ScoredInstance Cscore)): Sorted list of scored instances.
;; Return: (List (ScoredInstance Cscore)): Trimmed list of instances.
;; (: trimDownDeme (-> (List (ScoredInstance Cscore)) (List (ScoredInstance Cscore))))
(= (trimDownDeme $sInstList)
(let $demeSize (List.length $sInstList)
(if (or (>= (param minPoolSize) $demeSize) (<= $demeSize 1))
    $sInstList
    (let*
      (
       ($topInst (List.head $sInstList))
       ($topScore (getSInstScore $topInst))
       ($topPenScore (getPenScore $topScore))
       ($botSc (- $topPenScore (usefulScoreRange (param complexityTemperature))))
       ($filteredSInstList (filterDemeByScore $sInstList (- $demeSize 1) $botSc)))
       $filteredSInstList))))

;; Find the strongest raw result before merge's penalized-score filters.
;; C++ `_best_candidates` breaks a raw-score tie by lower complexity; an exact
;; raw/complexity tie keeps the first evaluated instance in this single-result
;; MeTTa accumulator.
(= (bestRawScoredInstance (mkSInstSet ())) ())
(= (bestRawScoredInstance (mkSInstSet (cons $first $rest)))
   (foldl-atom $rest $first $best $candidate
     (let* (
            ($candidateScore (getSInstScore $candidate))
            ($bestScore (getSInstScore $best))
            ($candidateRaw (getScore $candidateScore))
            ($bestRaw (getScore $bestScore))
           )
       (if (> $candidateRaw $bestRaw)
           $candidate
           (if (< $candidateRaw $bestRaw)
               $best
               (if (< (getComp $candidateScore) (getComp $bestScore))
                   $candidate
                   $best))))))

;; Converts the parts of a deme into a list of Exemplars by transforming each ScoredInstance into a scored tree.
;; Params:
;;   $rep: The representation of the deme.
;;   (mkSInstSet ...): The scored instance set.
;;   $demeId: The id of the deme.
;;   $scoringContext: The input table (mkITable ...) or the action context (mkActionCtx ...).
;; Return: (List (Exemplar $a)) - List of exemplars with scored trees.
;; (: demeToTrees (-> Representation (InstanceSet $a) DemeId $scoringContext (List (Exemplar $a))))
(= (demeToTrees $rep (mkSInstSet ()) $demeId $scoringContext) ())
(= (demeToTrees $rep (mkSInstSet (cons $si $sil)) $demeId $scoringContext)
(let*
    (
        ($cscore (getSInstScore $si))
        ($inst (getInst $si))
        ($tree
          (case $scoringContext
            (((mkActionCtx $nTrials $complexityRatio $targetScore)
              (getCandidateHelper $inst (getRepTree $rep)))
             ($other (getCandidate $rep $demeId $inst)))))
        ($bscore (case $scoringContext
                    (;; Uncompressed table (ITable) scoring arm
                     ((mkITable $rows $labels) (scoreTree $scoringContext $tree &bscoreCache))
                     ;; Compressed table (CTable) scoring arm with sample weights
                     ((mkCTable $map $labels $totalWeight) (scoreTree $scoringContext $tree &bscoreCache))
                     ;; Save raw pattern losses so archive scores can be updated after promotion.
                     ((mkAdaBoostScorer $table $ensemble) (scoreTree $scoringContext $tree &bscoreCache))
                     ;; Save the precision vector with the same divisor as the candidate's score.
                     ((mkExactExpertScorer $table $activationParams
                        (mkEnsemble $members $weights $tolerance) $wnorm)
                      (scorePrecisionTree $tree $table $activationParams (Weighted $weights)))
                     ;; Action arm: tagged (mkActionCtx ...) context, disjoint from
                     ;; the boolean (mkITable ...) arm above.
                     ((mkActionCtx $nTrials $complexityRatio $targetScore) (scoreActionTree $tree $nTrials &actionScoreCache)))))
        ($scoredTree (mkExemplar $tree $demeId $cscore $bscore))
    )

    (cons $scoredTree (demeToTrees $rep (mkSInstSet $sil) $demeId $scoringContext))
    )
)

(= (demeToTrees $rep (mkSInstSet ()) $demeId (mkActionCtx $nTrials))
   ())
(= (demeToTrees $rep (mkSInstSet (cons $si $sil)) $demeId (mkActionCtx $nTrials))
   (demeToTrees $rep (mkSInstSet (cons $si $sil)) $demeId
      (mkActionCtx $nTrials 0 0)))
;; Filters a list of Exemplars, keeping only those not already in the metaPop (ordered set).
;; Params:
;;   (List (Exemplar $a)): List of exemplars to filter.
;;   $metaPop: Ordered set of existing exemplars.
;; Return: (List (Exemplar $a)): List of new exemplars not in metaPop.
;; (: getNewCandidates (-> (List (Exemplar $a)) (OS (Exemplar $a)) (List (Exemplar $a))))
(= (getNewCandidates () $metaPop) ())
(= (getNewCandidates (cons $xmp $xmpl) $metaPop)
     (if (OS.contains $metaPop $xmp)
        (getNewCandidates $xmpl $metaPop)
        (let $updatedMetaPop (OS.insert compareExemplar $xmp $metaPop) (cons $xmp (getNewCandidates $xmpl $updatedMetaPop))))
)

;; Determines if one BehavioralScore dominates another by comparing their score lists.
;; Params:
;;   $bscore1: First bscore 
;;   $bscore2: Second score
;; Return: True if $bscore1 dominates, 
;;         False if $bscore2 dominates, 
;;         Indeterminate otherwise.
;; x dominates y if:
;; for all i x_i >= y_i and there exists i such that x_i > y_i
;; (: dominates (-> BehavioralScore BehavioralScore Atom))
(= (dominates (mkBScore ()) (mkBScore ())) Indeterminate)
(= (dominates (mkBScore ()) (mkBScore (cons $by $bys))) False)
(= (dominates (mkBScore (cons $bx $bxs)) (mkBScore ())) True)
(= (dominates (mkBScore (cons $bx $bxs)) (mkBScore (cons $by $bys)))
   (dominatesRec (mkBScore (cons $bx $bxs)) (mkBScore (cons $by $bys)) Indeterminate))

;; helper function for dominates
;; (: dominatesRec (-> BehavioralScore BehavioralScore Atom Atom))
(= (dominatesRec (mkBScore ()) (mkBScore ()) $res) $res)
(= (dominatesRec (mkBScore (cons $bx $bxs)) (mkBScore (cons $by $bys)) $res)
   (if (> $bx $by)
       (if (== $res False) 
           Indeterminate
           (dominatesRec (mkBScore $bxs) (mkBScore $bys) True))
       (if (> $by $bx)
           (if (== $res True)
               Indeterminate
               (dominatesRec (mkBScore $bxs) (mkBScore $bys) False))
           (dominatesRec (mkBScore $bxs) (mkBScore $bys) $res))))

;; Removes dominated exemplars from a list based on their BehavioralScores.
;; Params:
;;   (List (Exemplar $a)): List of exemplars to filter.
;; Return: (List (Exemplar $a)): List of non-dominated exemplars.
;; (: removeDominated (-> (List (Exemplar $a)) (List (Exemplar $a))))
(= (removeDominated ()) ())
(= (removeDominated (cons $exemplar ())) (cons $exemplar ()))
(= (removeDominated (cons $exemplar (cons $next $rest)))
   (removeDominatedRec $exemplar (cons $next $rest) ()))

;; Dominance retention is a search policy, not a scoring-domain property.
;; Keeping it as a pure helper lets Boolean and action problems use the same
;; C++-compatible default while still allowing pruning as an explicit option.
(= (candidatesAfterDominance $candidates)
   (if (param discardDominated)
       (removeDominated $candidates)
       $candidates))

;; Helper: Compares an exemplar with others, accumulating non-dominated exemplars.
;; Params:
;;   $exemplar: Current exemplar to compare.
;;   (List (Exemplar $a)): Remaining exemplars to process.
;;   $acc: Accumulator for non-dominated exemplars.
;; Return: List including $exemplar and non-dominated others.
;; (: removeDominatedRec (-> (Exemplar $a) (List (Exemplar $a)) (List (Exemplar $a)) (List (Exemplar $a))))
(= (removeDominatedRec $exemplar () $acc)
   (cons $exemplar $acc))
(= (removeDominatedRec $exemplar (cons $other $rest) $acc)
   (let $domResult (dominates (getExemplarBScore $exemplar) (getExemplarBScore $other))
      (if (== $domResult True) ;; Could also be Indeterminate that's why we use explicit == comparison
          (removeDominatedRec $exemplar $rest $acc)
          (if (== $domResult False)
              (removeDominated (cons $other $rest))
              (removeDominatedRec $exemplar $rest (cons $other $acc))))
      ))

;; Merges a list of exemplars into the metapopulation, maintaining order based on exemplar comparison.
;; Assumes the exemplars are already filtered so it directly inserts them to the metapopulation
;; Params:
;;   (List (Exemplar $a)): List of exemplars to merge 
;;   $metapop: Ordered set to merge into.
;; Return: $updatedMetaPop: Updated ordered set with merged exemplars.
;; (: mergeCandidates (-> (List (Exemplar $a)) (OS (Exemplar $a)) (OS (Exemplar $a))))
(= (mergeCandidates () $metapop) $metapop)
(= (mergeCandidates (cons $x $xs) $metapop)
   (let $updatedMetaPop (OS.insert compareExemplar $x $metapop)
      (mergeCandidates $xs $updatedMetaPop)))

;; Merges a deme's candidates into a metapopulation, processing through sorting, deduplication, trimming, tree conversion, filtering, dominance removal, merging, and resizing.
;; The ordinary path finalizes each deme before recursing. The boost path
;; reuses the candidate preparation and archive finalization steps below.
;; The hyperparameters come from &params.
;; Params:
;;   $demes: List of demes to process.
;;   $scoringContext: (mkITable $columns $labels) for a Boolean run, (mkActionCtx ...) for an action run.
;;   $metapop: Ordered set of existing exemplars.
;; Return: Updated and resized metapopulation.
;; (: mergeDemes (-> Expression $scoringContext (OS (Exemplar $a)) (OS (Exemplar $a))))
(= (mergeDemes $demes $scoringContext $metapop)
    (if (== $demes ()) $metapop
        (let*
        (
            (($demeSpace $restDemes) (decons-atom $demes))
            ($potCandidates (prepareDemeCandidates $demeSpace $scoringContext))
            ($candidates (getNewCandidates $potCandidates $metapop)) ;;which aren't found in the meta pop
            ;; Retain dominated stepping stones by default for every problem,
            ;; matching the shared C++ metapopulation policy.
            ($retainedCandidates (candidatesAfterDominance $candidates))
            ($_ (if (param diagnostics)
                   (println! (Going to merge
                               (List.length $retainedCandidates) Instances))
                   ()))
            ($updatedMetaPop (mergeCandidates $retainedCandidates $metapop))  ;;merge candidates into metapop
            ($resizedMetapop (finalizeMergedMetapop $updatedMetaPop))
        )
            (if (== $restDemes ()) $resizedMetapop
                (mergeDemes $restDemes $scoringContext $resizedMetapop)
            )
        )
    )
)

;; Prepare one optimized deme for either merge path. Sort and trim its instances,
;; then materialize the survivors as exemplars. Store the trimmed instances for diagnostics.
(= (prepareDemeCandidates $demeSpace $scoringContext)
        (let*
        (
            ($rep (getDemeRep $demeSpace))
            ($sInstList (getDemeInstSet $demeSpace))
            ($demeId (getDemeId $demeSpace))
            ($sortedSInstList (sortDeme $sInstList)) ;; sorting the instances inside the deme by decreasing order
            ($_ (if (param diagnostics)
                   (println! (Demesize:
                               (List.length (second $sortedSInstList))))
                   ()))
            ($unqCandidates (keepTopUniqueCandidates $rep $demeId $sortedSInstList))  ;;remove duplicates and limits the size by keeping the top scoring
            ($_ (if (param diagnostics)
                   (println! (KeptUniqueTopCandidates NewSize:
                               (List.length $unqCandidates)))
                   ()))
            ($trimmedDeme (trimDownDeme $unqCandidates))  ;; further trims the deme
            ($_ (if (param diagnostics)
                   (println! (TrimmedDownDeme:
                               (List.length $trimmedDeme)))
                   ()))
            ($_stored (setDemeInstances $demeSpace $trimmedDeme))
            ($potCandidates
              (demeToTrees $rep (mkSInstSet $trimmedDeme) $demeId
                $scoringContext)) ;;convert instances to trees
            ($_ (if (param diagnostics)
                   (println! (Before getNewCandidates:
                               (List.length $potCandidates)))
                   ()))
        )
          $potCandidates))

;; Classic collects candidates from all demes in one expansion, then merges,
;; promotes, and rescores before it applies diversity and resizes the archive.
;; See moses/moses/metapopulation/merging.cc, metapopulation::merge_demes.
;; The caller supplies its tree lookup because expand-deme loads after this module.
;; Return: (updated scorer, updated archive).
(= (mergeBoostedDemes $demes $scorer $metaPop $containsTree)
   (let* (
          ($batch (List.flatten (map-atom $demes $deme (prepareDemeCandidates $deme $scorer))))
          ;; A changed score or deme ID still represents the same program.
          ($newCandidates
           (foldl-atom $batch () $acc $candidate
             (let $tree (getExemplarTree $candidate)
               (if (or ($containsTree $metaPop $tree) ($containsTree $acc $tree))
                   $acc
                   (cons $candidate $acc)))))
          ($retained (candidatesAfterDominance (reverse $newCandidates)))
         )
     (if (== $retained ())
         ($scorer $metaPop)
         (let* (($merged (mergeCandidates $retained $metaPop))
                ($limit (param boostPromote))
                ($training
                 (case $scorer
                   (((mkAdaBoostScorer $table $ensemble)
                     (case (addAdaBoost $ensemble $retained $limit)
                       (((mkEnsemble $members $weights $tolerance)
                         ((mkAdaBoostScorer $table (mkEnsemble $members $weights $tolerance)) $weights))
                        ($failure $failure))))
                    ((mkExactExpertScorer $table $activationParams $ensemble $wnorm)
                     (let $updated (addExactExperts $scorer $retained $limit (param boost-expalpha))
                       (case $updated
                         (((mkExactExpertScorer $nextTable $nextParams
                            (mkEnsemble $members $weights $tolerance) $nextNorm)
                           ($updated $weights))
                          ($failure $failure)))))))))
           (case $training
             ((($nextScorer $weights)
               ;; Classic rescores the saved vectors. Restore their score order
               ;; before diversity and resizing use the archive.
               ($nextScorer (finalizeMergedMetapop
                              (mergeCandidates (rescoreMetapop $merged $weights) ()))))
              ($failure $failure)))))))

;; Apply the existing diversity, diagnostics, and resize steps to a merged archive.
(= (finalizeMergedMetapop $updatedMetaPop)
        (let*
        (
            ($diversifiedMetaPop (setDiversity $updatedMetaPop))  ;;apply uniformity penalty diversification
            ($_ (if (and (> (param diversityPressure) 0.0) (param diagnostics)) 
                   (let* (($_1 (println! ("=== [Diversity Enabled] Pressure:" (param diversityPressure) "Candidates:" (OS.length $diversifiedMetaPop) "==="))) 
                          ($_2 (logTopDiversity $diversifiedMetaPop 3)) 
                          ($_3 (println! ("===========================================================")))) 
                         ()) 
                   ()))
            ($_ (if (param diagnostics)
                   (println! (Metapop size before resize:
                               (OS.length $diversifiedMetaPop)))
                   ()))
            ;; The all-time raw champion is tracked outside the selectable
            ;; archive, so normal resize semantics apply to every domain.
            ($resizedMetapop (resizeMetapop $diversifiedMetaPop))
            ($_ (if (param diagnostics)
                   (println! (Metapop size after resize:
                               (OS.length $resizedMetapop)))
                   ()))
        )
          $resizedMetapop))
