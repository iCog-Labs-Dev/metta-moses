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

;; Preserve empty logical operators and translate reduct constants to Boolean values.
;; $value -- Logical operator, constant or input label.
;; Returns: A quoted empty operator, Boolean constant or label.
(= (booleanLeaf (mkTree (mkNode $value) ()))
   (if (once (is-member $value (quote (AND OR))))
       ;; The operator must remain data until evalRow supplies its arguments.
       (quote ($value ()))
       (if (== $value TRUE) True (if (== $value FALSE) False $value))))

;; Convert the controlled subtree using the same Boolean leaf rules.
;; $tree -- Controlled subtree or null vertex.
;; $knob -- Logical knob metadata.
;; $index -- Knob position in the instance.
;; Returns: A wrapped subtree or an empty placeholder.
(= (booleanLeaf (mkKnob $tree $knob $index)) (knobExp $tree booleanLeaf))

;; Evaluate a Boolean operator eagerly or read a label from the fixed table.
;; $exp -- Wrapped operator or label.
;; $context -- Full-table evaluation context.
;; Returns: The Boolean column or a missing-label error.
(= (booleanColumn $exp $context)
   (case $exp
     ((($op $children) (evalNode $op $children $context mkEager))
      ($label (let (mkEvalContext $table $n $cache $eval) $context
                (varColumn $table $label))))))
