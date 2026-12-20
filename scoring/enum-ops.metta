;; cond chooses which children to evaluate.
!(add-atom &self (tableRowOperator cond))

;; For one table row, evaluate condition-answer pairs in order.
;; Return the first matching answer or the fallback.
(= (cond () $itable $row)
   (Error cond "Expected condition-answer pairs and a fallback"))
(= (cond ($fallback) $itable $row)
   (evalTableRow $fallback $itable $row))
(= (cond (cons $condition (cons $answer $rest)) $itable $row)
   (if (== (evalTableRow $condition $itable $row) True)
       (evalTableRow $answer $itable $row)
       (cond $rest $itable $row)))
