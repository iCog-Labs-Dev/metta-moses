;; Quote rule: these clause names double as data constructors. A bare arity-1
;; (AND ...)/(OR ...) tuple or singleton-argument (NOT (...)) in any module
;; loaded after this one compiles as a CALL -- quote such data sites.

;; Compute the conjunction for one row. Keep operator heads quoted until dispatch.
;; $args -- Boolean values for one row.
;; Returns: True if all arguments are true, including the empty case.
(= (AND $args) (all $args))

;; Compute the disjunction for one row.
;; $args -- Boolean values for one row.
;; Returns: True if any argument is true.
(= (OR  $args) (any $args))

;; Negate the single argument in the wrapped list.
;; $x -- Boolean operand.
;; Returns: The opposite Boolean value.
(= (NOT ($x))  (not $x))

;; Keep empty AND, OR and cond nodes wrapped. Convert TRUE and FALSE to Boolean values.
;; $value -- Logical operator, constant or input label.
;; Returns: A quoted empty operator, Boolean constant or label.
(= (booleanLeaf (mkTree (mkNode $value) ()))
   (if (once (is-member $value (quote (AND OR cond))))
       ;; The operator must remain data until evalRow supplies its arguments.
       (quote ($value ()))
       (if (== $value TRUE) True (if (== $value FALSE) False $value))))

;; Enum constants fill the column. Registered row operators use compiled rules
;; so cond reads only the selected branch. Other operators combine columns.
(= (booleanColumn $exp (mkEvalContext $table $n $cache $eval))
   (case $exp
     (((mkEnum $value) (List.repeat $n $exp))
      (($op $children)
       (if (!= (collapse (match &self (tableRowOperator $op) True)) ())
           (map-atom (genList 0 (- $n 1)) $row (evalTableRow $exp $table $row))
           (evalNode $op $children (mkEvalContext $table $n $cache $eval) mkEager)))
      ($label (varColumn $table $label)))))
