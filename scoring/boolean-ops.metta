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

;; Omit a disabled knob from the expression.
;; $tree -- Subtree hidden by the null knob.
;; $knob -- Logical knob metadata.
;; $index -- Knob position in the instance.
;; Returns: An empty expression.
(= (booleanLeaf (mkKnob (mkNullVex $tree) $knob $index)) ())

;; Convert the subtree of an active logical knob.
;; $node -- Root of the controlled subtree.
;; $children -- Child trees of the controlled node.
;; $knob -- Logical knob metadata.
;; $index -- Knob position in the instance.
;; Returns: The wrapped expression for the controlled subtree.
(= (booleanLeaf (mkKnob (mkTree $node $children) $knob $index))
   (preOrderExp (mkTree $node $children)))

;; Boolean labels use the entire column of the fixed input table.
;; $table -- Fixed Boolean input table.
;; $label -- Input label to look up.
;; $rows -- Full row count, unused for column lookup.
;; Returns: The complete column or a missing-label error.
(= (booleanValue $table $label $rows) (varColumn $table $label))

;; Boolean operators receive every child column, including the empty AND and OR identities.
;; $op -- Operator at the current node.
;; $children -- Child expressions in tree order.
;; Returns: mkEager for every Boolean operator.
(= (booleanPolicy $op $children) mkEager)
