;; Generate all possible combination of neighbors at a given distance.
;; Given a center instance, which is a list of numbers, we generate all
;;  variations of that instance at a specified distance.
;;
;; For example for a center instance of (0 0 0 1), a possible neighbor
;;  at distance 1 would be (0 0 0 0) or (0 0 1 1). The distance used is
;;  a hamming distance of bits.
;;
;; All knobs have the same multiplicity $m, so every position has the
;;  spec list (1 .. m-1). See neighborsBySpecLists.
;;
;; Params:
;;    (mkMultip $m) - The multiplicity of the knobs
;;    (mkInst (cons $x $xs)) - The center instance. It doesn't handle () case because
;;                              it doesn't make sense to have an empty instance.
;;    $dist - The hamming distance from the center instance to search for neighbors
;;
;; Returns: List of instances.
;; (: generateAllInNeighborhood (-> Multiplicity Instance Number (List Instance)))
(= (generateAllInNeighborhood (mkMultip $m) (mkInst $instExp) $dist)
   (let $specLists (List.repeat (size-atom $instExp) (genList 1 (- $m 1)))
     (neighborsBySpecLists $specLists (mkInst $instExp) $dist)))

;; Disc-aware exhaustive neighborhood generation. Each knob can expose a
;; different effective multiplicity after discprobe.
(= (effectiveSpecValues (mkMultip $m))
   (if (<= $m 1)
       ()
       (genList 1 (- $m 1))))

(= (discEffectiveSpecLists (mkDscMp ())) ())
(= (discEffectiveSpecLists (mkDscMp (cons ($spec $knob) $tail)))
   (cons (effectiveSpecValues (getKnobMultip $knob))
         (discEffectiveSpecLists (mkDscMp $tail))))

;; varyNKnobsBySpecLists matches C++ vary_n_knobs: it generates instances at
;; EXACTLY the target distance. It returns the instance at dist == 0, and the
;; dead end (startI >= length) returns (). $specLists holds the allowed
;; non-zero values of each position.
(= (varyNKnobsBySpecLists $specLists $instExp $dist)
   (varyNKnobsBySpecLists $specLists $instExp $dist 0))
(= (varyNKnobsBySpecLists $specLists $instExp $dist $startI)
   (case ($dist (>= $startI (length $instExp)))
     (
       ((0 $_) ($instExp))
       ((1 $_) (varyNKnobsBySpecListsDist1 $specLists $instExp $startI))
       (($dist True) ())
       (($dist False)
        (let*
          (
            ($specs (List.getByIdx $specLists $startI))
            ($changeRest (varyNKnobsBySpecLists $specLists $instExp $dist (+ $startI 1)))
            ($changeDs (map-atom $specs $m (varyNKnobsBySpecLists $specLists (changeAt $m $startI $instExp) (- $dist 1) (+ $startI 1))))
            ($flatDs (foldl-atom $changeDs () $acc $changeD (append $changeD $acc)))
            ($final (append $changeRest $flatDs))
          )
          (filter-atom $final isNotUnit))))))

;; Fast path for dist=1: flat iteration over positions, no recursive
;; list-of-lists construction. Analogous to C++ UNROLL_TAIL_CALL /
;; UNROLL_TAIL_CALL_DISC macros (neighborhood_sampling.h:359-389,417-434).
(= (varyNKnobsBySpecListsDist1 $specLists $instExp $startI)
   (if (>= $startI (length $instExp))
       ()
       (let*
         (
           ($specs (List.getByIdx $specLists $startI))
           ($currentVariations (map-atom $specs $m (changeAt $m $startI $instExp)))
           ($restVariations (varyNKnobsBySpecListsDist1 $specLists $instExp (+ $startI 1)))
           ($final (append $currentVariations $restVariations))
         )
         (filter-atom $final isNotUnit))))

(= (generateAllInNeighborhoodForDisc (mkDscMp $disc) $inst $dist)
   (let $specLists (discEffectiveSpecLists (mkDscMp $disc))
     (neighborsBySpecLists $specLists $inst $dist)))

;; Enumerate canonical neighbors in classic vary_n_knobs order (neighborhood_sampling.h:289–348).
;; $map -- Continuous knobs in tree order.
;; $center -- Raw settings. Stop clears the remaining trits of each knob.
;; $dist -- Exact Hamming distance from the canonical center.
;; Returns: Neighbor instances, or the input error.
(= (generateAllInNeighborhoodForContin (mkContinMp $entries) $center $dist)
   (case (canonicalContinInstance (mkContinMp $entries) $center)
     (((mkCEvalError $reason) (mkCEvalError $reason))
      ((mkInst $values)
       (if (or (not (isFiniteNatural $dist)) (> $dist (size-atom $values))) ()
           (varyContinKnobs $entries 0 $values $dist True -1))))))

;; Walk the unchanged branch first. Recursion lets a Stop constrain the rest of this knob.
;; $entries -- Current knob and all following knobs.
;; $offset -- Position within the current knob.
;; $values -- Complete instance with earlier choices applied.
;; $dist -- Number of trits that still need to change.
;; $active -- Whether the previous choice allows another move in this knob.
;; $limit -- Maximum results to collect. A negative value allows all results.
;; Returns: Instances at the requested distance, in classic traversal order.
(= (varyContinKnobs () $offset $values $dist $active $limit)
   (if (== $dist 0) ((mkInst $values)) ()))
(= (varyContinKnobs (cons ($spec (mkCTK $spec $start)) $rest) $offset $values $dist $active $limit)
   (let* (($index (+ $start $offset))
          ($last (== (+ $offset 1) (getContinDepth $spec)))
          ($old (index-atom $values $index))
          ($enabled (or $active (== $offset 0))))
     (if (== $dist 0)
         ;; A new Stop must also clear any following moves before this slice ends.
         (if (or $enabled (== $old 0)) ((mkInst $values)) ())
         (let $choices (if $enabled (if (== $old 0) (0 1 2) ($old (- 3 $old) 0)) (0))
           (foldl-atom $choices () $rows $choice
             (if (== (size-atom $rows) $limit) $rows
                 (let* (($same (== $choice $old))
                        ($next (if $same $values (List.replaceAt $values $index $choice)))
                        ($left (if $same $dist (- $dist 1)))
                        ($remaining (if $last $rest (cons ($spec (mkCTK $spec $start)) $rest)))
                        ($more (varyContinKnobs $remaining (if $last 0 (+ $offset 1)) $next $left (!= $choice 0)
                                                (- $limit (size-atom $rows)))))
                   (List.concat $rows $more))))))))

;; Sample distinct knobs, then change one trit per knob (neighborhood_sampling.h:134–180).
;; $n -- Sample index supplied by sampleFromNeighborhood.
;; $dist -- Number of distinct knobs to change.
;; $entries -- Compact map in instance order.
;; $values -- Canonical center trits.
;; Returns: A sampled instance at the requested distance.
(= (sampleNeighbor $n $dist (mkKbMap (mkContinMp $entries)) (mkInst $values))
   (let $indices (lazyRandomSelector 0 (- (size-atom $entries) 1) $dist)
     (mkInst (foldl-atom $indices $values $current $index
               (generateContinNeighbor (index-atom $entries $index) $current)))))

;; Change the last move or the first Stop, as in neighborhood_sampling.cc:38–85.
;; $spec -- Search parameters of the selected knob.
;; $start -- First raw trit of the knob.
;; $values -- Canonical trits of the sampled instance.
;; Returns: The trits after extending, shortening or flipping the active prefix.
(= (generateContinNeighbor ($spec (mkCTK $spec $start)) $values)
   (let* (($depth (getContinDepth $spec))
          ($stop (List.index (List.takeNFrom $start $depth $values) 0))
          ($length (if (< $stop 0) $depth $stop))
          ($low (max 0 (- $length 1)))
          ($high (min $length (- $depth 1)))
          ($index (+ $start (py-call (random.randint $low $high))))
          ($move (py-call (random.randint 1 2))))
     (changeAt $move $index $values)))

;; The neighbors of a center instance at exactly $dist, as unique mkInst
;; instances without the center. $specLists holds the allowed non-zero
;; values of each position.
(= (neighborsBySpecLists $specLists (mkInst ()) $dist) ())
(= (neighborsBySpecLists $specLists (mkInst (cons $x $xs)) $dist)
   (if (== $dist 0)
       ((mkInst (cons $x $xs)))
       (let*
          (
            ($instExp (cons $x $xs))
            ($neighbors (varyNKnobsBySpecLists $specLists $instExp $dist))
            ($listNeighbors (map-atom $neighbors $neighbor (mkInst $neighbor)))
            ($uniqueNeighbors (unique-atom $listNeighbors))
          )
          (subtraction-atom $uniqueNeighbors ((mkInst (cons $x $xs)))))))


;; varyNKnobs returns the instances at exactly the given distance from
;; $instExp, as plain expressions, with the same values $multips at every
;; position. See varyNKnobsBySpecLists.
;;   $multips: The possible values of each knob. For a discrete knob with 3
;;     values, $multips is (1 2). changeAt encodes the value 0, so it is not in the list.
(= (varyNKnobs $multips $instExp $dist)
   (let $specLists (List.repeat (size-atom $instExp) $multips)
     (varyNKnobsBySpecLists $specLists $instExp $dist)))

(= (isNotUnit $x) (!= () $x))

(= (changeAt $new $i $list)
   (if (== $list ())
       ()
       (let ($h $t) (decons-atom $list)
       (if (== $i 0)
           (let $newValue (if (== $h $new) 0 $new) (cons-atom $newValue $t))
           (let $t' (changeAt $new (- $i 1) $t)
             (cons-atom $h $t'))))))


;; This function generates one instance within a distance (difference in knob specifications)
;; of $dist from the central instance. It uses the knob map to get the multiplicity of each knob,
;; because the central instance only contains the list of specifications.
;; Parameters:
;;      $n: Not used (the sample index).
;;      $dist: The distance from the central instance.
;;      $kbMp: The knob map used to get the multiplicity of the knob.
;;      $centralInst: The instance from which the new instance is generated.
;; (: sampleNeighbor (-> Number Number KnobMap Instance Instance))
(= (sampleNeighbor $n $dist (mkKbMap (mkDscMp $disc)) (mkInst $centralInst))
        (let* 
            (
              ($knobLen (MultiMap.length $disc))
              ($instLen (List.length $centralInst))
              )
              (if (== $knobLen $instLen)
                  (let* (
                    ($selectedIndices (lazyRandomSelector 0 (- $instLen 1) $dist))
                    ($updatedInst (foldl-atom $selectedIndices $centralInst $updated $rand (updateInst $rand $disc $updated)))
                    ($inst (mkInst $updatedInst))
                  )
                  $inst) 
                  (Error ($knobLen $instLen) "Not Equal"))))

;; Similar to sampleNeighbor above, but for feature selection.
;; It caps the distance at the instance length, because lazyRandomSelector fails for a larger distance.
;; (: sampleNeighborFs (-> Number Number (ITable Bool) Instance Instance))
(= (sampleNeighborFs $n $dist (mkITable (cons $column $columns) $labels) (mkInst $centralInst))
        (let* 
            (
              ($featureLen (- (List.length $labels) 1)) 
              ($instLen (List.length $centralInst))
              ($cappedDist (min-atom ($dist $instLen)))
              ) 
              (if (== $featureLen $instLen) 
                  (let* (
                    ($selectedIndices (lazyRandomSelector 0 (- $instLen 1) $cappedDist))
                    ($updatedInst (foldl-atom $selectedIndices $centralInst $updated $rand (updateInstFs $rand $updated)))
                  )
                  (mkInst $updatedInst)) 
                  (Error ($featureLen $instLen) "Not Equal"))))
;; A helper of sampleNeighbor that updates the central instance.
;;
;; Parameters:
;;      $rand: A random index from lazyRandomSelector. The position to update in $newInst
;;      $disc: A multi-map (extracted from the knob mapper) of DiscSpec LogicalSubtreeKnob or ActionSubtreeKnob,
;;             used to retrieve the lsk/ask from which the knob multiplicity can be obtained.
;;      $newInst: The original central instance.
;; (: updateInst (-> Number (MultiMap (DiscSpec $knob)) Instance Instance))
(= (updateInst $rand $disc $newInst)
        (let*
          (
            (($decSpec $knob) (MultiMap.getByIdx $rand $disc))
            ((mkMultip $multi) (getKnobMultip $knob))
            ($curSpec (List.getByIdx $newInst $rand))
          )
          (if (<= $multi 1)
              $newInst
              (let*
                (
                  ($upper (- $multi 1))
                  ($randomSpec (+ (py-call (random.randint 0 (- $upper 1))) 1))
                )
                (if (== $randomSpec $curSpec)
                    (List.replaceAt $newInst $rand 0)
                    (List.replaceAt $newInst $rand $randomSpec))))))

;; Similar to updateInst above, but for feature selection: the new value is 0 or 1.
;; (: updateInstFs (-> Number Instance Instance))
(= (updateInstFs $rand $newInst)
        (let*
          (
            ($curSpec (List.getByIdx $newInst $rand))
            ($randomSpec (py-call (random.randint 0 1)))
          )
          (if (== $randomSpec $curSpec)
                              (List.replaceAt $newInst $rand 0)
                              (List.replaceAt $newInst $rand $randomSpec))))

;; Samples $sampleSize instances at the given distance with sampleNeighbor.
;; The samples are not necessarily unique.
;; Parameters:
;;      $sampleSize: Number of instances to generate
;;      $dist: Distance from the center instance
;;      $kbMp: Knob map for variations
;;      $inst: Center instance
;; Returns: A list of $sampleSize instances.

;; (: sampleFromNeighborhood (-> Number Number KnobMap Instance (List Instance)))
(= (sampleFromNeighborhood $sampleSize $dist $kbMp $inst)
   (let $indices (genList (- $sampleSize 1))
     (map-atom $indices $i (sampleNeighbor $i $dist $kbMp $inst))))

;; Similar to sampleFromNeighborhood above, but for feature selection.
;; It uses sampleNeighborFs to sample from the neighborhood.
;; (: sampleFromNeighborhoodFs (-> Number Number (ITable Bool) Instance (List Instance)))
(= (sampleFromNeighborhoodFs $sampleSize $dist $itable $inst)
   (let* (
          ($indices (genList (- $sampleSize 1)))
          ($samples (map-atom $indices $i (sampleNeighborFs $i $dist $itable $inst)))
         )
     (exprToList $samples)))

;; Computes the hamming distance between two instances.
;; Example: inst1: (0 0 0 1), inst2: (0 0 0 0) => distance: 1
;;          inst1: (0 1 0 1), inst2: (0 0 0 0) => distance: 2
(: distance (-> Expression Expression Number) )
(= (distance $inst1 $inst2)
   (if (~= (size-atom $inst1) (size-atom $inst2))
       (Error (Inst: $inst1 and Inst: $inst2) (Instances are not equal length))
   (if (== $inst1 ())
       0
       (let* ((($h1 $t1) (decons-atom $inst1))
              (($h2 $t2) (decons-atom $inst2)))
          (+ (if (== $h1 $h2) 0 1) (distance $t1 $t2))))))

;; The hamming distance between two mkInst instances of equal length.
;; (: distance` (-> Instance Instance Number) )
(= (distance` (mkInst ()) (mkInst ())) 0)
(= (distance` (mkInst (cons $x $xs)) (mkInst (cons $y $ys)))
      (+ (if (== $x $y) 0 1) (distance` (mkInst $xs) (mkInst $ys))))

;; An alias of distance` with a different name, so that it does not
;;  collide with the typed distance function above.
;; (: distance' (-> Instance Instance Number))
(= (distance' $inst1 $inst2) (distance` $inst1 $inst2))

;; Assigns an initial large negative score to an instance.
;; Params:
;;   $inst: The instance to be scored.
;; Returns:
;;   (ScoredInstance $score): Scored instance with an initial large negative score -10^37.
;; (: initInstScore (-> Instance (ScoredInstance $score)))
(= (initInstScore $inst)
(mkSInst (mkPair $inst (worstCscore))))

;; similar to the above 'initInstScore' but for feature selection to make the initial score 0 (the minimum Mutual Information score)
;; (: initInstScoreFs (-> Instance (ScoredInstance $score)))
(= (initInstScoreFs $inst)
(mkSInst (mkPair $inst 0)))

;; Converts a Scored Instance back to a plain Instance.
;; Param: scored instance
;; Returns:a normal instance without any score
;; (: removeInstScore (-> (ScoredInstance $score) Instance))
(= (removeInstScore (mkSInst (mkPair $inst $score))) $inst)

;; Samples or generates new instances at a specified distance from a center instance,
;; gives them the worst score, and updates the DemeSpace by appending the new scored instances.
;; Params:
;;   $totalNeighbors: Estimated number of neighbors at distance $dist.
;;   $numNewInstances: Desired number of new instances to add.
;;   $centerInst: Reference instance for distance calculations.
;;   $demeSpace: DemeSpace containing the representation and instance set.
;;   $dist: Distance from $centerInst for sampling/generating instances.
;; Returns:
;;   (InstanceSet Number) - Updated instance set and the number of genuinely new instances added.
(= (sampleNewInstances $totalNeighbors $numNewInstances $centerInst $demeSpace $dist)
   (appendNewInstances $demeSpace
     (sampleNeighborhood $totalNeighbors $numNewInstances $centerInst $demeSpace $dist)))

;; Generate the complete discrete sample before checking which rows already have scores.
;; $totalNeighbors -- Neighborhood size estimate.
;; $numNewInstances -- Maximum number of proposals.
;; $centerInst -- Current settings.
;; $demeSpace -- Source of the discrete knob map.
;; $dist -- Search distance.
;; Returns: Proposals in generation order with placeholder scores.
(= (sampleNeighborhood $totalNeighbors $numNewInstances $centerInst $demeSpace $dist)
   (let*
     (
       ((mkRep $kbMp $tree) (getDemeRep $demeSpace))
       ((mkKbMap (mkDscMp $disc)) $kbMp)
       ($updatedTotalNeighbors
         (if (> (* 2 $numNewInstances) $totalNeighbors)
             (countNeighborhood $kbMp $centerInst $dist $numNewInstances)
             $totalNeighbors))
       ($newInstances
         (if (< $numNewInstances $updatedTotalNeighbors)
             (sampleFromNeighborhood $numNewInstances $dist $kbMp $centerInst)
             (generateAllInNeighborhoodForDisc (mkDscMp $disc) $centerInst $dist)))
     )
     (List.map initInstScore $newInstances)))

;; Enumerate only when the requested budget could cover the neighborhood.
;; $estimate -- Estimated size of this neighborhood.
;; $limit -- Remaining allowance for new instances.
;; $center -- Canonical instance from the optimizer.
;; $entries -- Knobs shared by all iterations.
;; $demeSpace -- Source of the continuous knob map.
;; $dist -- Exact distance to explore.
;; Returns: Proposals in generation order, including previous visits.
(= (sampleNeighborhood $estimate $limit (mkInst $values) (mkContinMp $entries) $demeSpace $dist)
   (let* (
          ;; One extra row distinguishes a complete neighborhood from a truncated prefix.
          ($enumerate (> (* 2 $limit) $estimate))
          ($rows (if $enumerate (varyContinKnobs $entries 0 $values $dist True (+ $limit 1)) ()))
          ($neighbors
            (if (and $enumerate (<= (size-atom $rows) $limit)) $rows
                ;; Sampling needs a different knob for each move.
                (if (or (<= $limit 0) (> $dist (size-atom $entries))) ()
                    (sampleFromNeighborhood $limit $dist (mkKbMap (mkContinMp $entries)) (mkInst $values))))))
     (List.map initInstScore $neighbors)))

;; Similar to sampleNewInstances above, but for feature selection.
;; It uses countNeighborhoodFs, sampleFromNeighborhoodFs and initInstScoreFs.
;; The multiplicity is 2 (the values 0 and 1). The DemeSpace update is the same.

;; (: sampleNewInstancesFs (-> Number Number Instance (ITable Bool) DemeSpace Number ((InstanceSet $a) Number)))
(= (sampleNewInstancesFs $totalNeighbors $numNewInstances $centerInst $itable $demeSpace $dist)
   (appendNewInstances $demeSpace
     (sampleNeighborhoodFs $totalNeighbors $numNewInstances $centerInst $itable $dist)))

;; Generate feature selections before the shared optimizer filters previously scored choices.
;; $totalNeighbors -- Neighborhood size estimate.
;; $numNewInstances -- Maximum number of proposals.
;; $centerInst -- Current feature mask.
;; $itable -- Table of candidate features.
;; $dist -- Number of bits to change.
;; Returns: Proposed feature masks with initial scores.
(= (sampleNeighborhoodFs $totalNeighbors $numNewInstances $centerInst $itable $dist)
   (let*
     (
       ($updatedTotalNeighbors
         (if (> (* 2 $numNewInstances) $totalNeighbors)
             (countNeighborhoodFs $centerInst $dist $numNewInstances)
             $totalNeighbors))
       ($newInstances
         (if (< $numNewInstances $updatedTotalNeighbors)
             (sampleFromNeighborhoodFs $numNewInstances $dist $itable $centerInst)
             (generateAllInNeighborhood (mkMultip 2) $centerInst $dist)))
     )
     (List.map initInstScoreFs $newInstances)))
