;; Type definitions and functions for the behavioral score, the behavioral complexity score and the truth table behavioral score.
;; Behavioral score is a list of numbers, where each number represents the score of a particular output. 
;; For boolean expressions, the score is either 0 or -1. Therefore, this behavioral score is a list of 0s and -1s.
;; In the C++ version, floating point scores and numbers different than -1 and 0 are used as a result of table compression 
;;  and weighting options. However, we don't have that yet.

;; (: BehavioralScore Type)
;; (: mkBScore (-> (List Number) BehavioralScore))

;; Sums the behavioral score to get a single number.
;; (: sumBScore (-> BehavioralScore Number))
(= (sumBScore (mkBScore $bs)) (List.sum $bs))

;; Sum a behavioral vector under the current training weights.
;; Classic reference: moses/scoring/scoring_base.cc, bscore_base::sum_bscore.
;;
;; Summation
;; Multiply each pattern contribution by its training weight. Add any trailing score terms
;; directly. For example, exact-expert precision keeps its 0.5 correction after the pattern entries.
;;
;; Parameters
;;   (mkBScore $scores) - Pattern contributions followed by any unweighted offsets or penalties.
;;   $weights - One training weight per CTable pattern, in the same order as the scores.
;; Returns the weighted sum or an error when there are fewer score entries than weights.
(= (sumBScore (mkBScore $scores) $weights)
   (if (<= (size-atom $weights) (size-atom $scores))
       (sumWeightedBScore $scores $weights 0.0)
       (Error (mkBScore $scores) "Behavioral score too small!")))

;; Accumulate weighted entries in $total. When $weights runs out, add the remaining $scores directly.
;; AdaBoost normally has no trailing scores. Exact experts still have their precision offset.
(= (sumWeightedBScore $scores () $total) (List.foldl + $total $scores))
(= (sumWeightedBScore (cons $score $scores) (cons $weight $weights) $total)
   (sumWeightedBScore $scores $weights (+ $total (* $score $weight))))

;; Calculate AdaBoost candidate error from its saved Boolean losses.
;; Classic reference: moses/scoring/bscores.cc, logical_bscore::get_error.
;;
;; Mathematical explanation
;; A correct prediction contributes 0 and a miss contributes -w[i], so negating
;; the weighted score gives the total weight of misses.
;; Classic divides by the original pattern count. With all weights initially 1,
;; this is the fraction of patterns missed. After reweighting without normalization,
;; read it as missed weight per original pattern. The fraction of current weight
;; missed would instead divide by sum(w). After a 1/4-error round, missing only
;; the upweighted pattern gives sqrt(3)/4 = 0.433013 here and a current weight share of 0.5.
;;
;; Parameters
;;   (mkBScore $scores) - Raw Boolean losses in CTable pattern order.
;;   $weights - Current AdaBoost training weights for those patterns.
;; Returns missed weight per original pattern, or a score-vector error.
(= (getError (mkBScore $scores) $weights)
   (let $total (sumBScore (mkBScore $scores) $weights)
     (if-error $total $total (/ (- 0 $total) (size-atom $weights)))))

;; Get the raw AdaBoost loss vector on the scorer's original table.
;;
;; Parameters
;;   mkAdaBoostScorer - Supplies the original unit-weight CTable.
;;   $tree - Candidate Boolean tree. $cacheSpace is the existing scoreTree argument.
;; Returns one 0/-1 loss per pattern. getCscore and getError apply the training weights later.
(= (scoreTree (mkAdaBoostScorer $table $ensemble) $tree $cacheSpace)
   (scoreTree $table $tree $cacheSpace))

;; Input table with rows, columns and labels of the columns.
;; An Input Table is just a list of lists, stored COLUMN-major: the payload is
;; the list of columns and its i-th element is the column labelled by the i-th
;; label. The last column is the output column.
;; (: ITable (-> $a Type))
;; (: mkITable (-> (List (List $a)) (List Symbol) (ITable $a)))

;; TruthTableBScore is a type that contains the complexity coefficient, size of the table and the input table itself.
;; Using this type we can get behavioral score and behavioral complexity score.
;; This table is the cTruthTableBScore in the C++. The C stands for compressed. But omitted here since the table won't be compressed during this version.
;;  It is left as future work.
;; (: TruthTableBScore (-> $a Type))
;; (: mkTruthTableBScore (-> Number Number (ITable $a) (TruthTableBScore $a)))

;; A constructor for truthTableBScore that sets the size of the table itself.
;; INFO: This could have been done by overloading the mkTruthTableBScore function, but
;;  that has shown to be problematic for certain cases. Best to avoid it whenever we can.
;; (: createTruthTableBScore (-> Number (ITable $a) (TruthTableBScore $a)))
(= (createTruthTableBScore $complexityCoeff (mkITable $itable $labels)) (mkTruthTableBScore $complexityCoeff (ITable.rowCount $itable) (mkITable $itable $labels)))
(= (createTruthTableBScore $complexityCoeff (mkCTable $map $labels $totalWeight))
   (mkTruthTableBScore $complexityCoeff (Map.length $map) (mkCTable $map $labels $totalWeight)))


;; Function to give a behavioral score for a given tree.
;; It takes the Input table and the tree then scores the input table on each row. After which it builds the behavioral score.
;;
;; Params: $table - Input table
;;         $labels - Column labels
;;         $tree - The tree to be scored
;;
;; Returns: Behavioral score for the given tree.
;; (: scoreTree (-> (ITable $a) (Tree $a) $cacheSpace BehavioralScore))
;; The score is derived entirely from the columnar subtree cache: evalSubtree
;; evaluates the tree once into a per-row boolean vector, memoizing every
;; subtree — including the root expression — in &subtreeCache. The root entry
;; therefore serves as the whole-tree memo, so no separate whole-tree cache
;; read/write is needed. $cacheSpace is kept for signature compatibility with
;; existing callers but is no longer used.
(= (scoreTree (mkITable $columns $labels) $tree $cacheSpace)
   (if (== $tree (mkTree (mkNode AND) ()))
       ;; the empty AND tree scores worst (-1) on every row
       (mkBScore (List.repeat (ITable.rowCount $columns) -1))
       (let* (
           ($expTree (preOrderExp $tree))
           ($rowCount (ITable.rowCount $columns))
           ($scoreList (evalSubtree $expTree (mkITable $columns $labels) $rowCount))
           ($length (List.length $labels))
           ;; the output column is the last element of the column-major payload
           ($outputs (index-atom $columns (- $length 1)))
           ($bScore (List.zipWith compareAndScore $scoreList $outputs))
       )
       (mkBScore $bScore))))

;; Score tree on compressed table (CTable)
;; Classic C++ Reference: moses/scoring/bscores.cc#L276-L297 (ctruth_table_bscore::operator())
;; For each unique pattern in cTable:
;;   Evaluate candidate tree on pattern.
;;   If prediction is True, error is negative weight.
;;   If prediction is False, error is positive weight.
;;   bscore component is (- error).
(= (scoreTree (mkCTable $map $labels $totalWeight) $tree $cacheSpace)
   (if (== $tree (mkTree (mkNode AND) ()))
       ;; empty AND tree penalizes every row weight (-(pos + neg)), matching mkITable's -1-per-row convention
       (let $items (Map.items $map)
         (mkBScore (map-atom $items ($pat ($pos $neg)) (- 0 (+ $pos $neg)))))
       (let* (
              ($expTree (preOrderExp $tree))
              ($targetIdx (- (List.length $labels) 1))
              ($featureLabels (List.removeAtIdx $labels $targetIdx))
              ($patterns (Map.keys $map))
              ($patternCount (size-atom $patterns))
              ($patternCols (if (== $patterns ()) () (transposeCols $patterns)))
              ($preds (evalSubtree $expTree (mkITable $patternCols $featureLabels) $patternCount))
              ($items (Map.items $map))
              ($bScore (List.zipWith compareAndScoreCTable $preds $items))
             )
         (mkBScore $bScore))))

;; Evaluate an expression on one row: put the row's truth values in place of the labels, then evaluate.
(= (scoreTreeHelper $labels $expTree $row) (let $a (replaceVarsWithTruth ($labels $expTree) $row) (evaluate $a)))
;; Return the best possible BehavioralScore given the size of the table.
;;  Although the whole table is given for consistency and to distinguish 
;;  from the same function that works on BehavioralCScore, it uses only the size of the table.
;; Classic C++ Reference: moses/scoring/bscores.cc#L350-L375
;; (: bestPossibleScore (-> (TruthTableBScore $a) BehavioralScore))
(= (bestPossibleScore (mkTruthTableBScore $compCoeff $size (mkITable $itable $labels)))
   (mkBScore (List.repeat $size 0)))
(= (bestPossibleScore (mkTruthTableBScore $compCoeff $size (mkCTable $map $labels $totalWeight)))
   (let $items (Map.items $map)
     (mkBScore (map-atom $items ($pat ($pos $neg)) (- 0 (min $pos $neg))))))

;; Return the worst possible BehavioralScore given the size of the table.
;;  Although the whole table is given for consistency and to distinguish 
;;  from the same function that works on BehavioralCScore, it uses only the size of the table.
;; Classic C++ Reference: moses/scoring/bscores.cc#L389-L404
;; (: worstPossibleScore (-> (TruthTableBScore $a) BehavioralScore))
(= (worstPossibleScore (mkTruthTableBScore $compCoeff $size (mkITable $itable $labels)))
   (mkBScore (List.repeat $size -1)))
(= (worstPossibleScore (mkTruthTableBScore $compCoeff $size (mkCTable $map $labels $totalWeight)))
   (let $items (Map.items $map)
     (mkBScore (map-atom $items ($pat ($pos $neg)) (- 0 (abs-math (- $pos $neg)))))))

;; Minimum score improvement threshold for a table.
;; Classic C++ Reference: moses/scoring/bscores.cc#L406-L425 (ctruth_table_bscore::min_improv())
;; Returns 0.5 * smallest non-zero abs(pos - neg) weight difference across patterns.
;; (: minImprove (-> (TruthTableBScore $a) Number))
(= (minImprove (mkBCScore $truthTableBScore))
   (minImprove $truthTableBScore))
(= (minImprove (mkTruthTableBScore $compCoeff $size (mkITable $itable $labels)))
   0.5)
(= (minImprove (mkTruthTableBScore $compCoeff $size (mkCTable $map $labels $totalWeight)))
   (let* (($diffs   (map-atom (Map.items $map) ($pat ($pos $neg)) (abs-math (- $pos $neg))))
          ($nonZero (filter-atom $diffs $d (> $d 0))))
     (if (== $nonZero ()) 0.5
         (* 0.5 (foldl-atom $nonZero (car-atom $nonZero) $m $d (min $m $d))))))

;; Score tree helper function that compares two values and returns a number instead of a bool.
;; It returns 0 if the values are equal, -1 they're not equal.
;; (: compareAndScore (-> $a $a Number))
(= (compareAndScore $a $b) (if (== $a $b) 0 -1))

;; Score tree helper function for compressed table (CTable) that compares a prediction
;; against an item ($pat ($pos $neg)) of a pattern and returns the penalty.
;; If prediction is True, error is negative weight (false positive penalty: - neg_weight).
;; If prediction is False, error is positive weight (false negative penalty: - pos_weight).
;; Classic C++ Reference: moses/scoring/bscores.cc#L276-L297
;; (: compareAndScoreCTable (-> Bool ($a (Number Number)) Number))
(= (compareAndScoreCTable $pred ($pat ($pos $neg)))
   (- 0 (if $pred $neg $pos)))


;; Replace every occurrence of a label inside an expression with a truth value.
;;
;; Params: $boolExpr - The expression to be modified
;;         $b - The truth value to replace with
;;         $l - The variable to be replaced
;;
;; Returns: Modified version of the boolean expression.
;; (: replaceVarWithTruth (-> (Bool Symbol) $a $a))
(= (replaceVarWithTruth ($b $l) $boolExpr)
   (if (== (get-metatype $boolExpr) Expression) ;; If not symbol or Grounded
       (let ($h $t) (decons-atom $boolExpr)
            (if (== $t ())
                (replaceVarWithTruth ($b $l) $h)
                (let $t' (map-atom $t $ts (replaceVarWithTruth ($b $l) $ts))
                  (if (== $h $l)
                      (cons-atom $b $t')
                      (cons-atom $h $t')))))
       (if (== $boolExpr $l) $b (if (once (is-member $boolExpr (AND OR))) ($boolExpr) $boolExpr))))

;; Replace every occurrence of all labels (boolean variables) 
;;  inside an expression with their corresponding truth values.
;;
;; Params: $boolExpr - The expression to be modified
;;         $lList - list of variables to be replaced
;;         $bList - list of the corresponding truth values to replace the variables with
;;
;; Returns: Modified version of the boolean expression.
;; (: replaceVarsWithTruth (-> ((List Symbol) Expression) (List Bool) Expression))
(= (replaceVarsWithTruth ($lList $boolExpr) $bList)
   (let $blList (List.zip $bList $lList) (List.foldl replaceVarWithTruth $boolExpr $blList)))

;; Behavioral complexity score. Although this type adds no additional attributes to the truth table bscore,
;;  It is used to distinguish between the two types. The behavioral complexity score is treated differently than the latter one.
;;  Instead of a list of scores in the BehavioralScore this type deals with a single score values.
;; (: BehavioralCScore (-> $a Type))
;; (: mkBCScore (-> (TruthTableBScore $a) (BehavioralCScore $a)))

;; Return the best possible Behavioral composite score given the table. 
;;  Although the whole table is given for consistency and to distinguish 
;;  from the same function that works on BehavioralScore, it only needs the size of the table.
;; (: bestPossibleScore (-> (BehavioralCScore $a) Number))
(= (bestPossibleScore (mkBCScore $truthTableBScore)) (let (mkBScore $bscore) (bestPossibleScore $truthTableBScore) (List.sum $bscore)))

;; Return the worst possible Behavioral composite score given the table.
;;  Although the whole table is given for consistency and to distinguish
;;  from the same function that works on BehavioralScore, it only needs the size of the table.
;; (: worstPossibleScore (-> (BehavioralCScore $a) Number))
(= (worstPossibleScore (mkBCScore $truthTableBScore)) (let (mkBScore $bscore) (worstPossibleScore $truthTableBScore) (List.sum $bscore)))
