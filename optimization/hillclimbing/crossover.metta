;; Read the full sample used to select crossover parents, even when some rows were scored earlier.
;; $instSet -- Unique scored rows of the deme.
;; $sampleStart -- Offset for a contiguous batch, or its ordered instances when filtering removed rows.
;; $sampleSize -- Number of proposals before filtering.
;; Returns: Scored parents in proposal order, including repeated draws.
(= (sampleWindow $instSet $sampleStart $sampleSize)
   (case $sampleStart
     (((mkSample $instances)
       ;; Each proposal is now in the deme. Reuse its score without evaluating or appending it again.
       (let $keys (List.map getInst $instSet)
         (map-atom $instances $inst (index-atom $instSet (List.index $keys $inst)))))
      ($offset (List.takeNFrom $offset $sampleSize $instSet)))))

;; Cross the best parent with the other ranked parents from a recorded sample.
;; $demeSpace -- Deme containing scored rows.
;; $nToMake -- Maximum offspring count.
;; $sampleStart -- Sample offset or ordered instances.
;; $sampleSize -- Number of parents before filtering.
;; $baseInstance -- Center that generated the sample.
;; Returns: Proposed offspring with placeholder scores.
(= (crossTopOne $demeSpace $nToMake $sampleStart $sampleSize $baseInstance)
   (crossTopOne (sampleWindow (getDemeInstances $demeSpace) $sampleStart $sampleSize)
                $nToMake $baseInstance))

;; Cross the best sampled parent with the next best parents.
;; $sample -- All scored parents from the last batch.
;; $nToMake -- Maximum offspring count.
;; $baseInstance -- Center that generated the sample.
;; Returns: Proposed offspring with placeholder scores.
(= (crossTopOne $sample $nToMake $baseInstance)
   (let* (($count (min (- (size-atom $sample) 1) $nToMake))
          ;; Rank one reference plus the requested targets.
          ($ranked (List.partialSort instance> $sample (+ $count 1) ())))
     (case $ranked
       ((() ())
        ((cons (mkSInst (mkPair $reference $score)) $rest)
         (merger (List.takeN $count $rest) $baseInstance $reference))))))

;; Cross feature masks with the best mask in the previous sample.
;; $sample -- Scored feature masks.
;; $nToMake -- Maximum number of offspring.
;; $baseInstance -- Feature mask that generated the sample.
;; Returns: Proposed masks before duplicate removal.
(= (crossTopOneFs $sample $nToMake $baseInstance)
   (let* (($nToSort (min (- (size-atom $sample) 1) $nToMake))
          ($ranked (List.partialSort instanceFs>= $sample $nToSort ())))
     (case $ranked
       ((() ())
        ((cons (mkSInst (mkPair $reference $score)) $rest)
         (merger (List.takeN (- $nToMake 1) $rest) $baseInstance $reference 0))))))

;; Cross pairs of ranked parents from a recorded sample.
;; $demeSpace -- Deme containing scored rows.
;; $nToMake -- Maximum offspring count.
;; $sampleStart -- Sample offset or ordered instances.
;; $sampleSize -- Number of parents before filtering.
;; $baseInstance -- Center that generated the sample.
;; Returns: Proposed offspring with placeholder scores.
(= (crossTopTwo $demeSpace $nToMake $sampleStart $sampleSize $baseInstance)
   (crossTopTwo (sampleWindow (getDemeInstances $demeSpace) $sampleStart $sampleSize)
                $nToMake $baseInstance))

;; Cross pairs from the scored sample.
;; $sample -- All scored parents from the last batch.
;; $nToMake -- Maximum offspring count.
;; $baseInstance -- Center that generated the sample.
;; Returns: Proposed offspring with placeholder scores.
(= (crossTopTwo $sample $nToMake $baseInstance)
   (let* (($sampleSize (size-atom $sample))
          ($pairCount (/ (* $sampleSize (- $sampleSize 1)) 2))
          ($count (min $pairCount $nToMake))
          ;; Classic truncates sqrt(2*n)+3 and sorts only this prefix.
          ($nToSort (min $sampleSize (int (+ (sqrt-math (* 2 $count)) 3))))
          ($ranked (List.partialSort instance> $sample $nToSort ())))
     (crossPairs () $ranked $baseInstance () $count)))

;; cbrt-math -- Approximate cube root.
;;              Used to estimate how many top-ranked instances should be
;;              selected so enough triple combinations can be generated.
(= (cbrt-math $n)
   (pow-math $n (/ 1 3)))

;; Cross triples of ranked parents from a recorded sample.
;; $demeSpace -- Deme containing scored rows.
;; $nToMake -- Maximum offspring count.
;; $sampleStart -- Sample offset or ordered instances.
;; $sampleSize -- Number of parents before filtering.
;; $baseInstance -- Center that generated the sample.
;; Returns: Proposed offspring with placeholder scores.
(= (crossTopThree $demeSpace $nToMake $sampleStart $sampleSize $baseInstance)
   (crossTopThree (sampleWindow (getDemeInstances $demeSpace) $sampleStart $sampleSize)
                $nToMake $baseInstance))

;; Cross triples from the scored sample.
;; $sample -- All scored parents from the last batch.
;; $nToMake -- Maximum offspring count.
;; $baseInstance -- Center that generated the sample.
;; Returns: Proposed offspring with placeholder scores.
(= (crossTopThree $sample $nToMake $baseInstance)
   (let* (($sampleSize (size-atom $sample))
          ($tripleFactor (* (- $sampleSize 1) (- $sampleSize 2)))
          ($count (min (/ (* $sampleSize $tripleFactor) 6) $nToMake))
          ;; Classic truncates cbrt(6*n)+3 and traverses the full sample after partial sorting.
          ($nToSort (min $sampleSize (int (+ (cbrt-math (* 6 $count)) 3))))
          ($ranked (List.partialSort instance> $sample $nToSort ())))
     (crossTriples () $ranked 0 $baseInstance (makeCrossoverSlots $count) $count)))
