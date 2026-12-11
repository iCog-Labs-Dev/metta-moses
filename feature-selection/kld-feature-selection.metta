;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; KLD Feature Selector for Continuous Variables (MeTTa Port & Extension)
;;
;; Based on:
;; 1. OpenCog C++ KLD implementation:
;;    `opencog/util/KLD.h` (Author: Nil Geisweiller, based on Fernando Perez-Cruz:
;;    "Kullback-Leibler Divergence Estimation of Continuous Distributions")
;;
;; Table representation: Column-major table (mkITable $table $labels)
;; where:
;;   $table  - list of columns (cons col0 (cons col1 ... (cons targetCol ())))
;;   $labels - list of column names (cons lbl0 (cons lbl1 ... (cons targetLbl ())))
;;   The last column in $table is the continuous target variable Y.
;;   Columns 0 .. (N - 2) are candidate continuous feature variables X.
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Section 1: Fundamental Mathematical Helper
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; Natural logarithm with safety guard for non-positive values
(= (kldLn $x)
    (if (<= $x 0.0)
        -100000.0
        (log-math 2.718281828 $x)))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Section 2: Phase 1 & 2 Modular Density Estimation Functions
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; Step 2.1: Frequency counter (countValues)
;; Converts a sorted list of numbers into a list of distinct (value count) pairs.
;; Produces sorted ascending entries: (cons ($val $count) ...)

(= (countSortedAsc () $currVal $currCount)
    (cons ($currVal $currCount) ()))
(= (countSortedAsc (cons $x $xs) $currVal $currCount)
    (if (== $x $currVal)
        ;; Same value encountered: increment count
        (countSortedAsc $xs $currVal (+ $currCount 1.0))
        ;; Distinct value reached: emit previous pair and start count for next
        (cons ($currVal $currCount) (countSortedAsc $xs $x 1.0))))

;; countValues: Sorts raw continuous list and aggregates into distinct pairs
(= (countValues ()) ())
(= (countValues (cons $x $xs))
    (let (cons $first $rest) (msort (cons $x $xs))
      (countSortedAsc $rest $first 1.0)))

;; Step 2.2: P density estimates (pDensityEstimates)
;; For each distinct input value p_x, divide its count by the gap from previous distinct value:
;;   delta_p = count / (p_x - p_x_prev)
;; For the very first point, the boundary is reproduced from C++:
;;   x_very_first = min(xs) - margin (default margin = 1.0)
;;   delta_p_0 = count_0 / (p_0 - (p_0 - margin)) = count_0 / margin.

(= (pDensitiesHelper () $prevX) ())
(= (pDensitiesHelper (cons ($px $c) $rest) $prevX)
    (let* (
        ($deltaPx (- $px $prevX))
        ;; Guard against zero width gap
        ($safeDelta (if (<= $deltaPx 0.0) 0.000001 $deltaPx))
        ($deltaP (/ $c $safeDelta))
    )
    (cons ($px $c $deltaP) (pDensitiesHelper $rest $px))))

(= (pDensityEstimates $pPdf $margin)
    (if (== $pPdf ())
        ()
        (let* (
                ((cons ($p0 $c0) $rest) $pPdf)
                ($xVeryFirst (- $p0 $margin)))
              (pDensitiesHelper $pPdf $xVeryFirst))))

;; Step 2.3: Q density bracket advancement (advanceQBracket)
;; Exactly reproduces C++ `KLDS::next`:
;; Advances the iterator over sorted Q pairs while q_x < p_x.
;; Tracks q_x_pre (initialized to x_very_first = min(xs) - margin).
;; When cit_q reaches the end of Q, q_x is bounded by x_very_last = max(xs) + margin,
;; and n_duplicates defaults to 1.0.
;; Returns: ($currQx $currQxPre $nDup $remQ)
(= (advanceQBracket $px () $qxPre $xVeryLast)
    ;; Q is exhausted: bracket against x_very_last with duplicate count 1.0
    ($xVeryLast $qxPre 1.0 ()))

(= (advanceQBracket $px (cons ($qx $nq) $qRest) $qxPre $xVeryLast)
    (if (< $qx $px)
        ;; Target point is below current p_x: advance q_x_pre to this point and continue
        (advanceQBracket $px $qRest $qx $xVeryLast)
        ;; Found bracket point with q_x >= p_x: return current target and remaining stream
        ($qx $qxPre $nq (cons ($qx $nq) $qRest))))

;; Step 2.4: Sum of log(delta_p / delta_q) terms across distinct P points
;; Evaluates: sum log(delta_p / delta_q)
;; where:
;;   delta_q = (p_s / q_s) * n_duplicates / (q_x - q_x_pre)
(= (legacySumTerms () $qList $qxPre $pS $qS $xVeryLast) 0.0)
(= (legacySumTerms (cons ($px $c $deltaP) $pRest) $qList $qxPre $pS $qS $xVeryLast)
    (let ($currQx $currQxPre $nDup $remQ) (advanceQBracket $px $qList $qxPre $xVeryLast)
        (let* (
            ($deltaQx (- $currQx $currQxPre))
            ($safeDeltaQx (if (<= $deltaQx 0.0) 0.000001 $deltaQx))
            ($deltaQ (/ (* (/ $pS $qS) $nDup) $safeDeltaQx))
            ($ratio (if (<= $deltaQ 0.0) 1.0 (/ $deltaP $deltaQ)))
            ($term (kldLn $ratio))
            ($restSum (legacySumTerms $pRest $remQ $currQxPre $pS $qS $xVeryLast))
        )
        (+ $term $restSum))))

;; Weighted sum: weights each log contribution by count c(p_x)
;; Implements improvement option: E_P[log(P/Q)]
(= (weightedSumTerms () $qList $qxPre $pS $qS $xVeryLast) 0.0)
(= (weightedSumTerms (cons ($px $c $deltaP) $pRest) $qList $qxPre $pS $qS $xVeryLast)
    (let ($currQx $currQxPre $nDup $remQ) (advanceQBracket $px $qList $qxPre $xVeryLast)
        (let* (
            ($deltaQx (- $currQx $currQxPre))
            ($safeDeltaQx (if (<= $deltaQx 0.0) 0.000001 $deltaQx))
            ($deltaQ (/ (* (/ $pS $qS) $nDup) $safeDeltaQx))
            ($ratio (if (<= $deltaQ 0.0) 1.0 (/ $deltaP $deltaQ)))
            ($term (* $c (kldLn $ratio)))
            ($restSum (weightedSumTerms $pRest $remQ $currQxPre $pS $qS $xVeryLast))
        )
        (+ $term $restSum))))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Section 3: Input Validation and Score Computation Pipelines
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; Validate input columns before scoring
;; Returns: True for valid pairs and False otherwise
(= (validateColumnPair $xs $ys)
  (and (and (!= $xs ()) (!= $ys ()))
    (and (== (List.length $xs) (List.length $ys))
      (and (allFinite $xs) (allFinite $ys)))))

;; Legacy KLD calculation directly porting C++ KLDS::operator():
;;   KLD = (sum / p_s) - 1.0
;;   Score = - KLD
(= (rawLegacyKld $xs $ys $margin)
    (let* (
        ($pPdf (countValues $xs))
        ($qPdf (countValues $ys))
        ($pS (List.length $xs))
        ($qS (List.length $ys))
        ($minX (min-atom $xs))
        ($maxX (max-atom $xs))
        ($xVeryFirst (- $minX $margin))
        ($xVeryLast (+ $maxX $margin))
        ($pEst (pDensityEstimates $pPdf $margin))
        ($sum (legacySumTerms $pEst $qPdf $xVeryFirst $pS $qS $xVeryLast))
    )
    (- (/ $sum $pS) 1.0)))

;; Legacy KLD feature score: returns negative of KLD
(= (legacyKldScore $xs $ys)
    (if (validateColumnPair $xs $ys)
        (- 0.0 (rawLegacyKld $xs $ys 1.0))
        -999999.0))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Section 4: Improvement Options
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; Improvement Option 1: Scale-Adaptive Boundary Margin
;; Derives margin from data spread: margin = (max(xs) - min(xs)) / distinct_count
;; Eliminates sensitivity to unit changes (e.g. meters vs millimeters)
(= (computeAdaptiveMargin $xs $pPdf)
    (let* (
            ($minX (min-atom $xs))
            ($maxX (max-atom $xs))
            ($range (- $maxX $minX))
            ($numDistinct (size-atom $pPdf)))
          (if (<= $range 0.0)
              1.0
              (/ $range (max 1.0 $numDistinct)))))

(= (rawAdaptiveKldScore $xs $ys)
    (let* (
        ($pPdf (countValues $xs))
        ($qPdf (countValues $ys))
        ($pS (size-atom $xs))
        ($qS (size-atom $ys))
        ($minX (min-atom $xs))
        ($maxX (max-atom $xs))
        ($margin (computeAdaptiveMargin $xs $pPdf))
        ($xVeryFirst (- $minX $margin))
        ($xVeryLast (+ $maxX $margin))
        ($pEst (pDensityEstimates $pPdf $margin))
        ($sum (legacySumTerms $pEst $qPdf $xVeryFirst $pS $qS $xVeryLast))
        ($kld (- (/ $sum $pS) 1.0))
    )
    (- 0.0 $kld)))

(= (adaptiveKldScore $xs $ys)
    (if (validateColumnPair $xs $ys)
        (rawAdaptiveKldScore $xs $ys)
        -999999.0))

;; Improvement Option 2: Count-Weighted Contributions
;; Weights log-ratio by each distinct input point's count c(p_x)
(= (rawWeightedKldScore $xs $ys)
    (let* (
        ($pPdf (countValues $xs))
        ($qPdf (countValues $ys))
        ($pS (size-atom $xs))
        ($qS (size-atom $ys))
        ($minX (min-atom $xs))
        ($maxX (max-atom $xs))
        ($margin 1.0)
        ($xVeryFirst (- $minX $margin))
        ($xVeryLast (+ $maxX $margin))
        ($pEst (pDensityEstimates $pPdf $margin))
        ($sum (weightedSumTerms $pEst $qPdf $xVeryFirst $pS $qS $xVeryLast))
        ($kld (- (/ $sum $pS) 1.0))
    )
    (- 0.0 $kld)))

(= (weightedKldScore $xs $ys)
    (if (validateColumnPair $xs $ys)
        (rawWeightedKldScore $xs $ys)
        -999999.0))

;; Improvement Option 3: Proper KL Divergence Estimator
;; Removes the unexplained -1.0 offset and weights by sample frequency:
;; KL(P || Q) = (1 / |xs|) * sum_{distinct} c(p_x) * log(delta_p / delta_q)
;; Under this estimator, identical distributions yield KL ~ 0.0.
;; Score is defined as 1 / (1 + max(0, KL)) so scores are bounded in (0, 1].
(= (rawProperKldScore $xs $ys)
    (let* (
        ($pPdf (countValues $xs))
        ($qPdf (countValues $ys))
        ($pS (size-atom $xs))
        ($qS (size-atom $ys))
        ($minX (min-atom $xs))
        ($maxX (max-atom $xs))
        ($margin (computeAdaptiveMargin $xs $pPdf))
        ($xVeryFirst (- $minX $margin))
        ($xVeryLast (+ $maxX $margin))
        ($pEst (pDensityEstimates $pPdf $margin))
        ($sum (weightedSumTerms $pEst $qPdf $xVeryFirst $pS $qS $xVeryLast))
        ($properKld (/ $sum $pS))
        ($nonNegKld (max 0.0 $properKld))
    )
    (/ 1.0 (+ 1.0 $nonNegKld))))

(= (properKldScore $xs $ys)
    (if (validateColumnPair $xs $ys)
        (rawProperKldScore $xs $ys)
        -999999.0))

;; Improvement Option 4: Paired Continuous Mutual Information via Binning
;; Preserves paired row relationships (x_i, y_i) to detect true dependency
;; and distinguish genuine correlation from shuffled targets.

;; Bin continuous scalar into bin index 0 .. (numBins - 1)
(= (continuousToBin $val $minVal $maxVal $numBins)
    (let $range (- $maxVal $minVal)
        (if (<= $range 0.0)
            0
            (let* (
                    ($norm (/ (- $val $minVal) $range))
                    ($rawBin (py-call (builtins.int (* $norm $numBins)))))
                  (if (>= $rawBin $numBins)
                      (- $numBins 1)
                      (if (< $rawBin 0) 0 $rawBin))))))

;; Map paired row values (xs, ys) into joint bin pairs: (cons (bx by) ...)
(= (mapToBinPairs () () $minX $maxX $minY $maxY $numBins) ())
(= (mapToBinPairs (cons $x $xs) (cons $y $ys) $minX $maxX $minY $maxY $numBins)
    (let* (
        ($bx (continuousToBin $x $minX $maxX $numBins))
        ($by (continuousToBin $y $minY $maxY $numBins))
    )
    (cons ($bx $by) (mapToBinPairs $xs $ys $minX $maxX $minY $maxY $numBins))))

;; Count occurrences in a list of items using associative accumulator
(= (countOccurrences () $acc) $acc)
(= (countOccurrences (cons $x $xs) $acc)
    (if (patternExists ($x $c) $acc)
        (let $updated (updateCount $x $acc)
            (countOccurrences $xs $updated))
        (let $added (union-atom $acc (($x 1.0)))
            (countOccurrences $xs $added))))

;; Helper to extract marginal counts from joint bin counts
(= (extractXCounts () $acc) $acc)
(= (extractXCounts (cons (($bx $by) $c) $rest) $acc)
    (if (patternExists ($bx $curCount) $acc)
        (let $updated (collapse (let $entry (superpose $acc)
                    (if (= $entry ($bx $curCount)) ($bx (+ $curCount $c)) $entry)))
            (extractXCounts $rest $updated))
        (let $added (union-atom $acc (($bx $c)))
            (extractXCounts $rest $added))))

(= (extractYCounts () $acc) $acc)
(= (extractYCounts (cons (($bx $by) $c) $rest) $acc)
    (if (patternExists ($by $curCount) $acc)
        (let $updated (collapse (let $entry (superpose $acc)
                    (if (= $entry ($by $curCount)) ($by (+ $curCount $c)) $entry)))
            (extractYCounts $rest $updated))
        (let $added (union-atom $acc (($by $c)))
            (extractYCounts $rest $added))))

;; Find count for a key in a tuple of (Key Count) pairs
(= (lookupCount $targetKey $counts)
    (foldl-atom $counts 0.0 $acc ($k $c)
        (if (== $k $targetKey) $c $acc)))

;; Compute I(X; Y) = sum_{x,y} p(x, y) * log(p(x,y) / (p(x) * p(y)))
(= (computeMiSum () $xCounts $yCounts $nTotal) 0.0)
(= (computeMiSum (cons (($bx $by) $jointC) $rest) $xCounts $yCounts $nTotal)
    (let* (
        ($cx (lookupCount $bx $xCounts))
        ($cy (lookupCount $by $yCounts))
        ($pxy (/ $jointC $nTotal))
        ($px (/ $cx $nTotal))
        ($py (/ $cy $nTotal))
        ($denom (* $px $py))
        ($ratio (if (<= $denom 0.0) 1.0 (/ $pxy $denom)))
        ($term (* $pxy (kldLn $ratio)))
        ($restSum (computeMiSum $rest $xCounts $yCounts $nTotal))
    )
    (+ $term $restSum)))

;; Binned mutual information feature score for continuous paired columns
(= (rawBinnedMiScore $xs $ys $numBins)
    (let* (
        ($minX (min-atom $xs))
        ($maxX (max-atom $xs))
        ($minY (min-atom $ys))
        ($maxY (max-atom $ys))
        ($nTotal (size-atom $xs))
        ($binPairs (mapToBinPairs $xs $ys $minX $maxX $minY $maxY $numBins))
        ($jointCounts (countOccurrences $binPairs ()))
        ($xCounts (extractXCounts $jointCounts ()))
        ($yCounts (extractYCounts $jointCounts ()))
    )
    (computeMiSum $jointCounts $xCounts $yCounts $nTotal)))

(= (binnedMiScore $xs $ys $numBins)
    (if (validateColumnPair $xs $ys)
        (rawBinnedMiScore $xs $ys $numBins)
        -999999.0))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Section 5: Column-Major Table Integration and Feature Selection
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; Dispatches scoring method based on algorithm mode symbol (assumes valid inputs):
;;   adaptive -> Adaptive margin KLD score
;;   weighted -> Count-weighted KLD score
;;   proper   -> Proper continuous KL score
;;   mi       -> Continuous binned Mutual Information score
;;   if none of the above are specified use the Legacy scorer
(= (dispatchFeatureScore $mode $xs $ys)
    (case $mode (
        (adaptive (rawAdaptiveKldScore $xs $ys))
        (weighted (rawWeightedKldScore $xs $ys))
        (proper (rawProperKldScore $xs $ys))
        (mi (rawBinnedMiScore $xs $ys (param fsKldNumBins)))
        ($_ (- 0.0 (rawLegacyKld $xs $ys 1.0)))
    )))

;; Score all candidate features in a column-major table
;; Emits diagnostic list: (cons (Label ColIdx Score) ...)
;; Invalid column pairs carry the reserved score -999999.0.
;; $colIdx: current candidate index (0 .. N-2)
(= (scoreAllFeaturesHelper () () $targetCol $mode $colIdx) ())
(= (scoreAllFeaturesHelper (cons $col $colsRest) (cons $lbl $lblsRest) $targetCol $mode $colIdx)
    (let* (
        ($score (if (validateColumnPair $col $targetCol)
                    (dispatchFeatureScore $mode $col $targetCol)
                    -999999.0))
        ($rest (scoreAllFeaturesHelper $colsRest $lblsRest $targetCol $mode (+ $colIdx 1)))
    )
    (cons ($lbl $colIdx $score) $rest)))


(= (kldScoreAllFeatures (mkITable $table $labels) $mode)
    (let* (
        ($numCols (size-atom $labels))
        ($targetIdx (- $numCols 1))
        ($targetCol (Table.getColumn $targetIdx $table))
        ;; Candidate columns are all columns except the last
        ($candidateCols (List.takeN $targetIdx $table))
        ($candidateLabels (List.takeN $targetIdx $labels))
    )
    (scoreAllFeaturesHelper $candidateCols $candidateLabels $targetCol $mode 0)))

;; Insert scored feature entry in descending order of score
(= (insertDescending $entry ()) (cons $entry ()))
(= (insertDescending ($lbl $idx $score) (cons ($hLbl $hIdx $hScore) $t))
    (if (>= $score $hScore)
        (cons ($lbl $idx $score) (cons ($hLbl $hIdx $hScore) $t))
        (cons ($hLbl $hIdx $hScore) (insertDescending ($lbl $idx $score) $t))))

(= (sortScoredDescending ()) ())
(= (sortScoredDescending (cons $x $xs))
    (insertDescending $x (sortScoredDescending $xs)))

;; kldSelectTopFeatures: Full selection returning top-k feature indices
(= (kldSelectTopFeatures (mkITable $table $labels) $th $numDesired $mode)
    (let* (
        ($scored (kldScoreAllFeatures (mkITable $table $labels) $mode))
        ($filtered (filter-atom $scored ($lbl $idx $score) (and (!= $score -999999.0) (>= $score $th))))
        ($sorted (sortScoredDescending $filtered))
        ($top (List.takeN $numDesired $sorted))
    )
    (map-atom $top ($lbl $idx $score) $idx)))

;; kldFeatureSelector: Drop-in compatibility interface matching simpleFeatureSelector
;; Parameters:
;;   $th          - Score threshold
;;   $numDesired  - Desired number of features (0 means return all candidate indices)
;;   $mode        - Scoring mode ('legacy', 'adaptive', 'weighted', 'proper', 'mi')
;;   (mkITable)   - Column-major table
;;   $acc         - Accumulator (kept for signature parity)

(= (kldFeatureSelector $th $numDesired $mode (mkITable $table $labels) $acc)
    (let $numCols (size-atom $labels)
        (if (== $numDesired 0)
            ;; Default fallback: return all candidate feature indices
            ((0 (genList 0 (- $numCols 2))))
            (let $selected (kldSelectTopFeatures (mkITable $table $labels) $th $numDesired $mode)
                ((0 $selected))))))
!(max 1 5)
!(max 4 3)
