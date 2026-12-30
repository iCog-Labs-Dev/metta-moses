;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;                 Merge Demes                       ;;
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; Compare adjacent instances without a regression context.
;; $rep -- Representation for this deme.
;; $id -- Deme identifier.
;; $instances -- Instances sorted by penalized score.
;; $limit -- Maximum number of distinct neighbors to retain.
;; Returns: The first instance of each adjacent group, up to the limit.
(= (removeDupInsts $rep $id $instances $limit)
   (removeDupInsts $rep $id $instances $limit ()))

;; Action programs can match across score groups. Compare their reduced forms.
(= (isActionMerge $context)
   (case $context
     (((mkActionCtx $trials) True)
      ((mkActionCtx $trials $ratio $target) True)
      ($other False))))

(= (removeDupInsts $rep $id $instances $limit $context)
   (if (isActionMerge $context)
       (uniqueActionInstances $rep $id $instances $limit $context ())
       (uniqueAdjacentInstances $rep $id $instances $limit $context)))

;; Equivalent action programs can have different penalties. Keep the first
;; occurrence in score order, even when another program separates the two.
(= (uniqueActionInstances $rep $id $instances $limit $context $seen)
   (if (or (<= $limit 0) (== $instances ())) ()
       (let* ((($first $rest) (decons-atom $instances))
              ($tree (getCandidate $rep $id (getInst $first) $context)))
         (if (List.contains $tree $seen)
             (uniqueActionInstances $rep $id $rest $limit $context $seen)
             (cons $first (uniqueActionInstances $rep $id $rest (- $limit 1) $context (cons $tree $seen)))))))

(= (uniqueAdjacentInstances $rep $id $instances $limit $context)
   (if (<= $limit 0)
       ()
       (case $instances
         (((cons $first (cons $next $rest))
           (if (== $limit 1)
               ($first)
               (let* (($left (getPenScore (getSInstScore $first)))
                      ($right (getPenScore (getSInstScore $next)))
                      ;; SWI-Prolog cannot subtract infinities in isApproxEq.
                      ($tied (if (and (isFiniteNumber $left) (isFiniteNumber $right))
                                 (isApproxEq $left $right)
                                 False))
                      ($duplicate
                        (if $tied
                            (== (getCandidate $rep $id (getInst $first) $context)
                                (getCandidate $rep $id (getInst $next) $context))
                            False)))
                 (if $duplicate
                     (uniqueAdjacentInstances $rep $id (cons $first $rest) $limit $context)
                     (cons $first (uniqueAdjacentInstances $rep $id (cons $next $rest) (- $limit 1) $context))))))
          ($short $instances)))))

;; Extracts up to (param maxCandPerDeme) unique ScoredInstances from a sorted
;; InstanceSet, limited by (param nEval).
;; Params:
;;   $rep, $id: Representation and deme id, used to materialize trees.
;;   (InstanceSet Cscore): Sorted set of scored instances.
;; Return: (List (ScoredInstance Cscore)): List of unique top-scoring instances.
;; (: keepTopUniqueCandidates (-> Representation DemeId (InstanceSet Cscore) (List (ScoredInstance Cscore))))
(= (keepTopUniqueCandidates $rep $id $sorted)
   (keepTopUniqueCandidates $rep $id $sorted ()))

;; Apply the evaluation and candidate limits to distinct neighbors.
;; $rep -- Representation for this deme.
;; $id -- Deme identifier.
;; $sortedSInstList -- Instances sorted by penalized score.
;; $context -- Scoring context for candidate reconstruction.
;; Returns: The top instances after adjacent duplicate removal.
(= (keepTopUniqueCandidates $rep $id (mkSInstSet $sortedSInstList) $context)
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
    ;; Only remove adjacent ties here. The pool size controls score trimming.
    ($uniqueTopCandidates (uniqueAdjacentInstances $rep $id $sortedSInstList $uTopCnd $context))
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
       ($botSc (worstUsefulScore $topPenScore))
       ($filteredSInstList (filterDemeByScore $sInstList (- $demeSize 1) $botSc)))
       $filteredSInstList))))

;; Trim by score before comparing nonadjacent actions. Otherwise duplicate
;; removal can take the pool below minPoolSize and disable score trimming.
(= (trimDemeForMerge $rep $id $instances $context $metapop)
   (let $trimmed (trimDownDeme $instances)
     (if (isActionMerge $context)
         (uniqueActionInstances $rep $id $trimmed (List.length $trimmed) $context
           (map-atom $metapop $ex (cleanActionTree (getExemplarTree $ex))))
         $trimmed)))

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
       (if (betterScore $candidateRaw (getComp $candidateScore) $bestRaw (getComp $bestScore)) $candidate $best))))

;; Check the raw score before reconstruction, as in MOSES deme_to_trees.
;; $score -- Composite score assigned by the optimizer.
;; $context -- Scoring context for this deme.
;; Returns: False for nonfinite regression scores or scores at or below very_worst_score (float::lowest).
(= (isMergeScoreValid $score $context)
   (case $context
     (((mkContinCtx $table $loss $coefficient)
       (let $raw (getScore $score)
         (if (isFiniteNumber $raw) (> $raw -3.4028234663852886e38) False)))
      ($other True))))

;; Reconstruct candidates in score order and retain the composite scores attached by the optimizer.
;; $rep -- Deme representation.
;; $instances -- Scored instances in their original order.
;; $demeId -- Identifier of the source deme.
;; $scoringContext -- Boolean table, continuous regression context or action context.
;; Returns: Exemplars with valid behavioral vectors in input order.
(= (demeToTrees $rep (mkSInstSet $instances) $demeId $scoringContext)
   (let $context (case $scoringContext
                   (((mkActionCtx $trials) (mkActionCtx $trials 0 0))
                    ($other (prepareScoringContext $scoringContext))))
     (reverse
       (foldl-atom $instances () $trees $si
         (let $score (getSInstScore $si)
           (if (isMergeScoreValid $score $context)
               (let* (;; Keep the action layout for expansion. Score its reduced form.
                      ($tree (if (isActionMerge $context)
                                 (getCandidateHelper (getInst $si) (getRepTree $rep))
                                 (getCandidate $rep $demeId (getInst $si) $context)))
                      ($behavior
                        (case $context
                          (((mkContinCtx $table $loss $coefficient)
                            (case (continBscore $tree $context)
                              ((($total (mkBScore $rows)) (mkBScore $rows))
                               ($error $error))))
                           ((mkITable $columns $labels) (scoreTree $context $tree &bscoreCache))
                           ((mkActionCtx $trials $ratio $target) (scoreActionTree (cleanActionTree $tree) $trials &actionScoreCache))))))
                 (case $behavior
                   (((mkCEvalError $reason) $trees)
                    ($valid (cons (mkExemplar $tree $demeId $score $valid) $trees)))))
               $trees))))))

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
;; The hyperparameters come from &params.
;; Params:
;;   $demes: List of demes to process.
;;   $scoringContext -- Boolean table, continuous regression context or action context.
;;   $metapop: Ordered set of existing exemplars.
;; Return: Updated and resized metapopulation.
;; (: mergeDemes (-> Expression $scoringContext (OS (Exemplar $a)) (OS (Exemplar $a))))
(= (mergeDemes $demes $scoringContext $metapop)
    (if (== $demes ()) $metapop
        (let*
        (
            (($demeSpace $restDemes) (decons-atom $demes))
            ($rep (getDemeRep $demeSpace))
            ($sInstList (getDemeInstSet $demeSpace))
            ($demeId (getDemeId $demeSpace))
            ($sortedSInstList (sortDeme $sInstList)) ;; sorting the instances inside the deme by decreasing order
            ($_ (if (param diagnostics)
                   (println! (Demesize:
                               (List.length (second $sortedSInstList))))
                   ()))
            ($unqCandidates (keepTopUniqueCandidates $rep $demeId $sortedSInstList $scoringContext))  ;;remove duplicates and limits the size by keeping the top scoring
            ($_ (if (param diagnostics)
                   (println! (KeptUniqueTopCandidates NewSize:
                               (List.length $unqCandidates)))
                   ()))
            ($trimmedDeme (trimDemeForMerge $rep $demeId $unqCandidates $scoringContext $metapop))  ;; further trims the deme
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
            ($candidates (getNewCandidates $potCandidates $metapop)) ;;which aren't found in the meta pop
            ;; Retain dominated stepping stones by default for every problem,
            ;; matching the shared C++ metapopulation policy.
            ($retainedCandidates (candidatesAfterDominance $candidates))
            ($_ (if (param diagnostics)
                   (println! (Going to merge
                               (List.length $retainedCandidates) Instances))
                   ()))
            ($updatedMetaPop (mergeCandidates $retainedCandidates $metapop))  ;;merge candidates into metapop
            ($_ (if (param diagnostics)
                   (println! (Metapop size before resize:
                               (OS.length $updatedMetaPop)))
                   ()))
            ;; The all-time raw champion is tracked outside the selectable
            ;; archive, so normal resize semantics apply to every domain.
            ;; Classic skips resizing when there are no new candidates.
            ($resizedMetapop (if (== $retainedCandidates ()) $metapop (resizeMetapop $updatedMetaPop)))
            ($_ (if (param diagnostics)
                   (println! (Metapop size after resize:
                               (OS.length $resizedMetapop)))
                   ()))
        )
            (if (== $restDemes ()) $resizedMetapop
                (mergeDemes $restDemes $scoringContext $resizedMetapop)
            )
        )
    )
)
