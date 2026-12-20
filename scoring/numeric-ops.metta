;; Finite arithmetic and predicates for enum programs.
;; Using these definitions until the continuous evaluator is ready.
!(add-atom &self (tableRowOperator plus))
!(add-atom &self (tableRowOperator times))
!(add-atom &self (tableRowOperator greater_than_zero))

(= (plus $children $itable $row)
   (if (== $children ())
       plus
       (foldl-atom $children 0.0 $total $child
         (numericStep + $total $child $itable $row))))

(= (times $children $itable $row)
   (if (== $children ())
       times
       (foldl-atom $children 1.0 $total $child
         (if (== $total 0.0)
             $total
             (numericStep * $total $child $itable $row)))))

(= (greater_than_zero ($child) $itable $row)
   (let $value (evalTableRow $child $itable $row)
     (case $value
       (((Error $_ $_) $value)
        ($number (> $number 0.0))))))

;; Evaluate one operand at a time and propagate errors through the fold.
(= (numericStep $operator $total $child $itable $row)
   (case $total
     (((Error $_ $_) $total)
      ($number
        (let $value (evalTableRow $child $itable $row)
          (case $value
            (((Error $_ $_) $value)
             ($operand
               (case $operator
                 ((+ (catch (+ $number $operand)))
                  (* (catch (* $number $operand)))))))))))))
