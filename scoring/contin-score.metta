;; Score a continuous tree against a column-major numeric table.
;; The last column is the target. Each row contributes a negative prediction error.
;; Sum the row scores and subtract the tree complexity times its coefficient.
;; Return mkCEvalError for invalid inputs or failed evaluation.
;;
;; Classic MOSES reference: opencog/moses at f88ccd327.
;;   moses/moses/scoring/bscores.h and bscores.cc: contin_bscore.
;;   moses/moses/scoring/behave_cscore.cc: composite scoring.
;;   moses/moses/moses/complexity.cc: tree_complexity.
;;   moses/comboreduct/table/table_io.cc: table parsing and shape checks.

;; A context keeps the table, loss and coefficient together in the shared score cache.
(: ContinCtx Type)
(: mkContinCtx (-> Atom Atom Number ContinCtx))
(: ContinData Type)
(: mkContinData (-> Atom Atom Number ContinData))

;; Score a regression tree without returning its row vector.
;; $tree -- Candidate expression tree.
;; $table -- Raw or prepared regression data, or a loader error.
;; $loss -- squared_error or abs_error.
;; $coefficient -- Complexity penalty per unit.
;; Returns: The composite score or the first error.
(= (continScoreTree $tree $table $loss $coefficient)
   (case (continScoreDetails $tree $table $loss $coefficient)
     (((mkContinScore $score $behavior) $score)
      ($error $error))))

;; Apply the complexity penalty once after scoring the rows (behave_cscore.cc:87-97).
;; $tree -- Materialized candidate.
;; $table -- Raw or prepared regression data, or a loader error.
;; $loss -- squared_error or abs_error.
;; $coefficient -- Complexity penalty per unit.
;; Returns: The composite and behavioral scores or a tagged error.
(= (continScoreDetails $tree $table $loss $coefficient)
   (case (continBscore $tree (mkContinCtx $table $loss $coefficient))
     ((($total (mkBScore $rows))
       (let* (($cost (continTreeComplexity $tree))
              ($raw (toScore $total))
              ($coef (toScore $coefficient))
              ($penalty (toScore (py-call (operator.mul $cost $coef))))
              ($net (toScore (py-call (operator.sub $raw $penalty)))))
         (mkContinScore (mkCscore $raw $cost $penalty 0.0 $net) (mkBScore $rows))))
      ($error $error))))

;; Split the fixed table once, as classic contin_bscore stores its inputs and targets separately.
;; $table -- Raw table with the target last, prepared data or a loader error.
;; Returns: Validated features, targets and row count, or the first table error.
(= (prepareContinTable $table)
   (case $table
     (((mkContinData $features $targets $rows) $table)
      ((mkCEvalError $reason) $table)
      ((mkITable (cons $first $rest) $labels)
       (let* (($inputs (List.length $rest))
              ($rows (List.checkedLength $first))
              ($columns (cons $first $rest))
              ($shape (and (> $rows 0) (== (List.checkedLength $labels) (+ $inputs 1))))
              ($valid (if $shape
                          (foldl-atom $columns (areContinLabelsValid $labels ()) $ok $column
                            (if $ok (isFiniteNumericColumn $column $rows) False))
                          False)))
         (if $valid
             (mkContinData (mkITable (List.takeN $inputs $columns) (List.takeN $inputs $labels))
                           (index-atom $columns $inputs) $rows)
             (mkCEvalError "InvalidTable"))))
      ($bad (mkCEvalError "InvalidTable")))))

;; Score one candidate against the run's prepared table. Standalone calls can supply a raw table.
;; $tree -- Materialized candidate.
;; $table -- Regression data or a loader error.
;; $loss -- squared_error or abs_error.
;; $coefficient -- Nonnegative multiplier in the scoring context.
;; Returns: The raw total and ordered row scores, or the first error.
(= (continBscore $tree (mkContinCtx $table $loss $coefficient))
   (case (prepareContinTable $table)
     (((mkContinData $features $targets $rows)
       (if (and (List.contains $loss (squared_error abs_error))
                (if (isFiniteNumber $coefficient) (>= $coefficient 0) False))
           (if (isContinTreeWellFormed $tree)
               (let $predictions (evalContinTable $tree $features $rows)
                 (scoreRegressionRows $predictions $targets $loss 0.0 ()))
               (mkCEvalError "InvalidTree"))
           (mkCEvalError "InvalidContext")))
      ($error $error))))

;; Check each column before the evaluator indexes it.
;; $column -- Candidate list of numeric values.
;; $rowCount -- Required column length.
;; Returns: True when every row contains a finite number.
(= (isFiniteNumericColumn $column $rowCount)
   (if (== (List.checkedLength $column) $rowCount)
       (foldl-atom $column True $valid $value (if $valid (isFiniteNumber $value) False))
       False))

;; Round a score to classic score_t (types.h:63). Overflow keeps its IEEE sign.
;; $value -- Row contribution, accumulated score, coefficient, penalty or net score.
;; Returns: The binary32 value represented as a MeTTa number.
(= (toScore $value)
   (py-call (builtins.getattr (py-call (ctypes.c_float $value)) "value")))

;; Accumulate binary32 row contributions in double precision (scoring_base.cc:135-140).
;; A loss can overflow before a later prediction fails. Only evaluation errors stop scoring.
;; Recurse over both lists to stop at the first prediction error without allocating pairs.
;; $predictions -- Remaining tagged column values.
;; $targets -- Observations in the same row order.
;; $loss -- squared_error or abs_error.
;; $total -- Running double-precision sum.
;; $scoresRev -- Completed row scores in reverse order.
;; Returns: The total and ordered row scores or a tagged error.
(= (scoreRegressionRows $predictions $targets $loss $total $scoresRev)
   (case ($predictions $targets)
     (((() ()) ($total (mkBScore (reverse $scoresRev))))
      (((cons (mkCEvalError $reason) $more) $remaining) (mkCEvalError $reason))
      (((cons (mkCEvalOk $prediction) $more) (cons $target $rest))
       (let $score (regressionRowScore $loss $prediction $target)
         (scoreRegressionRows $more $rest $loss
                              (py-call (operator.add $total $score)) (cons $score $scoresRev))))
      ($bad (mkCEvalError "InvalidTable")))))

;; Compute the error in double precision before rounding (contin_bscore::init in bscores.h).
;; Python arithmetic preserves IEEE overflow when the difference or its square exceeds binary64.
;; $loss -- Validated squared_error or abs_error.
;; $prediction -- Finite model output.
;; $target -- Finite observation for this row.
;; Returns: The negative binary32 loss, including negative infinity on overflow.
(= (regressionRowScore $loss $prediction $target)
   (let* (($difference (py-call (operator.sub $prediction $target)))
          ($error (case $loss
                    ((squared_error (py-call (operator.mul $difference $difference)))
                     (abs_error (py-call (builtins.abs $difference)))))))
     ;; Subtract from zero to keep exact matches at the existing MeTTa value 0.0.
     (toScore (py-call (operator.sub 0.0 $error)))))

;; Count leaves and weighted operators as in complexity.cc:74-109.
;; $tree -- Materialized numeric tree.
;; Returns: Zero for a leading literal-zero product, otherwise the recursive cost.
(= (continTreeComplexity $tree)
   (case $tree
     (((mkTree (mkNode $leaf) ()) (if (List.contains $leaf (quote (c_add c_mul))) 0 1))
      ((mkTree (mkNode $op) $args)
       (if (and (== $op c_mul) (isLeafValue (car-atom $args) 0))
           0
           (let $cost (if (List.contains $op (quote (c_div c_exp c_log c_sin))) 1 0)
             (foldl-atom $args $cost $total $child (+ $total (continTreeComplexity $child)))))))))
