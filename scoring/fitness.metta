;; Evaluate a resolved Boolean expression for one row.
;; $expr -- Boolean expression with resolved inputs.
;; Returns: A Boolean value or ERROR for an unknown operator.
(= (evaluate $expr)
    (if (== (get-metatype $expr) Grounded) ;; T / F
        $expr
        (if (== (cdr-atom $expr) ())  ;;  Handle (True) or (False)
            (evaluate (car-atom $expr))  ;; Extract the actual boolean value
            (case (car-atom $expr) 
                (
                    (AND (evaluateAnd (cdr-atom $expr)))
                    (OR (evaluateOr (cdr-atom $expr)))
                    (NOT (not (evaluate (cdr-atom $expr)))) 
                    ($_ ERROR)
                )
            )
        )
    )
)

;; Use the identity for an empty disjunction.
;; Returns: False.
(= (evaluateOr ()) False)

;; Stop the disjunction at the first true operand.
;; $first -- Next Boolean expression.
;; $rest -- Remaining operands.
;; Returns: True if any operand evaluates to True.
(= (evaluateOr (cons $first $rest))
   (if (== (evaluate $first) True)
       True
       (evaluateOr $rest)))

;; Use the identity for an empty conjunction.
;; Returns: True.
(= (evaluateAnd ()) True)

;; Stop the conjunction at the first false operand.
;; $first -- Next Boolean expression.
;; $rest -- Remaining operands.
;; Returns: True if all operands evaluate to True.
(= (evaluateAnd (cons $first $rest))
   (if (== (evaluate $first) False)
       False
       (evaluateAnd $rest)))


;; Convert a candidate to the wrapped expression that the column evaluator consumes.
;; $tree -- Boolean candidate tree.
;; Returns: A wrapped Boolean expression.
(= (preOrderExp $tree) (preOrderExp $tree booleanLeaf))

;; Recurse only through operator nodes. Each domain handles its own leaves and placeholders.
;; $tree -- Candidate subtree.
;; $leaf -- Function that converts a terminal tree.
;; Returns: A wrapped expression or a converted leaf.
(= (preOrderExp $tree $leaf)
   (case $tree
     (((mkTree (mkNode $op) (cons $first $rest))
       (let $args (childrenExp (cons $first $rest) $leaf)
         ;; A bare operator would run before the child columns are available.
         (quote ($op $args))))
      ($terminal ($leaf $terminal)))))

;; Keep the Boolean entry point for callers that convert a list of subtrees.
;; $children -- Child trees in evaluation order.
;; Returns: The retained Boolean child expressions.
(= (childrenExp $children) (childrenExp $children booleanLeaf))

;; Drop empty knob placeholders while preserving the order of the remaining children.
;; $children -- Child trees in evaluation order.
;; $leaf -- Function that converts a terminal tree.
;; Returns: The nonempty child expressions in tree order.
(= (childrenExp $children $leaf)
   (filter-atom (map-atom $children $child (preOrderExp $child $leaf)) $exp (!= $exp ())))

;; Find the column at the position of a label.
;; $columns -- Input values grouped by column.
;; $labels -- Column labels in table order.
;; $label -- Input label to look up.
;; Returns: The matching column or a missing-label error.
(= (varColumn (mkITable $columns $labels) $label)
   (let $idx (List.index $labels $label)
        (if (== $idx -1)
            (Error $label "varColumn: label not found in table")
            (index-atom $columns $idx))))

;; Create one variable per child. Use cons to keep the operator inert until row evaluation.
;; $op -- Operator at the current node.
;; $cvs -- Evaluated child columns in operand order.
;; Returns: A pair of variables and an inert operator call.
(= (mkNodeTemplate $op $cvs)
   (let* (($vars (map-atom $cvs $c $v))
          ($e    (cons $op (cons $vars ()))))
     ($vars $e)))

;; Bind a fresh copy of the template so later rows can reuse it.
;; $template -- Shared variables and operator call.
;; $row -- Operand values for one row.
;; Returns: The operator result for this row.
(= (evalRow $template $row)
   (let ($vars $e) $template
        (sealed $vars (let $vars $row (reduce $e)))))

;; Group corresponding cells from the child columns.
;; $cols -- Nonempty list of equal-length columns.
;; Returns: One operand list per row.
(= (transposeCols $cols)
   (if (== (car-atom $cols) ())
       ()
       (cons (map-atom $cols $c (car-atom $c))
             (transposeCols (map-atom $cols $c (cdr-atom $c))))))

;; Apply one template to all rows. Repeat the identity for a childless AND or OR.
;; $op -- Operator at the current node.
;; $cvs -- Evaluated child columns in operand order.
;; $n -- Number of rows to produce.
;; Returns: The result column in row order.
(= (combineNode $op $cvs $n)
   (if (== $cvs ())
       (List.repeat $n (let $e (cons $op (cons () ())) (reduce $e)))
       (let $t (mkNodeTemplate $op $cvs)
         (map evalRow $t (transposeCols $cvs)))))

;; A full table uses a row count. A selection keeps original row indices for cache keys.
(: EvalContext Type)
(: mkEvalContext (-> Atom Atom Atom Atom Atom EvalContext))
(: RowSelection Type)
(: mkRowSelection (-> Atom (List Number) RowSelection))

;; Operators choose eager evaluation or an ordered fold with a continuation predicate.
(: EvalPolicy Type)
(: mkEager EvalPolicy)
(: mkFold (-> Atom Atom EvalPolicy))
(: mkBinary (-> Atom EvalPolicy))
(: mkConstant (-> Atom EvalPolicy))

;; Preserve the Boolean entry point and the cache keys for a fixed table.
;; $exp -- Expression for this subtree.
;; $table -- Fixed Boolean input table.
;; $n -- Number of rows to produce.
;; Returns: The Boolean result column.
(= (evalSubtree $exp $table $n)
   (evalSubtree $exp (mkEvalContext $table $n &subtreeCache booleanValue booleanPolicy)))

;; Evaluate a subtree for the requested rows. Full-table literals bypass the cache.
;; $exp -- Expression for this subtree.
;; $table -- Input table or single row of bindings.
;; $rows -- Full row count or selected original indices.
;; $cache -- Space for computed subtree columns.
;; $leaf -- Function that reads a leaf column.
;; $policy -- Function that selects the operator rule.
;; Returns: The cached or computed column in the requested row order.
(= (evalSubtree $exp (mkEvalContext $table $rows $cache $leaf $policy))
   (if (== $rows ()) ()
       (let $full (== (get-type $rows) Number)
         (if (and $full (== (get-metatype $exp) Grounded))
             (List.repeat $rows $exp)
             (let* (($key (if $full $exp (mkRowSelection $exp $rows)))
                    ($hit (collapse (match $cache (subtree $key $column) $column))))
               (if (== $hit ())
                   (let* (($values (if (== (get-metatype $exp) Expression)
                                       (evalNode $exp (mkEvalContext $table $rows $cache $leaf $policy))
                                       ($leaf $table $exp $rows)))
                          ($_ (add-atom $cache (subtree $key $values))))
                     $values)
                   (car-atom $hit)))))))

;; Ask the operator how to consume its children before evaluating any child.
;; $op -- Operator at the current node.
;; $children -- Operand expressions or a deferred error reason.
;; $context -- Table, rows, cache and domain functions.
;; Returns: One result per requested row.
(= (evalNode ($op $children) $context)
   (let* (((mkEvalContext $table $rows $cache $leaf $policy) $context)
          ($n (if (== (get-type $rows) Number) $rows (List.length $rows))))
     (case ($policy $op $children)
       ((mkEager (evalChildren $op $children $context $n))
        ((mkConstant $value) (List.repeat $n $value))
        ((mkFold $initial $continue)
         (evalFold $op $children $context (List.repeat $n $initial) $continue))
        ((mkBinary $continue)
         (let ($left $right) $children
           (evalFold $op ($right) $context (evalSubtree $left $context) $continue)))))))

;; Eager operators consume every child column in tree order.
;; $op -- Operator at the current node.
;; $children -- Operand expressions in tree order.
;; $context -- Table, rows, cache and domain functions.
;; $n -- Number of rows to produce.
;; Returns: The combined result column.
(= (evalChildren $op $children $context $n)
   (let $columns (map-atom $children $child (evalSubtree $child $context))
     (combineNode $op $columns $n)))

;; Finish the fold when no operands remain.
;; $op -- Operator at the current node.
;; $context -- Table, rows, cache and domain functions.
;; $acc -- Current result for each selected row.
;; $continue -- Predicate that selects rows needing another operand.
;; Returns: The final accumulator column.
(= (evalFold $op () $context $acc $continue) $acc)

;; Narrow the row selection for each child. Recursion preserves earlier selections for restoring row order.
;; $op -- Operator at the current node.
;; $child -- Next operand expression.
;; $rest -- Remaining operand expressions.
;; $table -- Input table or single row of bindings.
;; $rows -- Original indices of the selected rows.
;; $cache -- Space for computed subtree columns.
;; $leaf -- Function that reads a leaf column.
;; $policy -- Function that selects the operator rule.
;; $acc -- Current result for each selected row.
;; $continue -- Predicate that selects rows needing another operand.
;; Returns: The updated results in the original selection order.
(= (evalFold $op (cons $child $rest) (mkEvalContext $table $rows $cache $leaf $policy) $acc $continue)
   (let $active (filter-atom (List.zip $rows $acc) ($i $result) ($continue $result))
     (if (== $active ()) $acc
         (let* (($indices (map-atom $active ($i $result) $i))
                ($left (map-atom $active ($i $result) $result))
                ($context (mkEvalContext $table $indices $cache $leaf $policy))
                ($right (evalSubtree $child $context))
                ($next (combineNode $op ($left $right) (List.length $indices)))
                ($done (evalFold $op $rest $context $next $continue)))
           (if (== $indices $rows) $done (restoreRows $continue $acc $done))))))

;; Finish when no original rows remain.
;; $continue -- Predicate that selects rows needing another operand.
;; $values -- Replacement results for active rows.
;; Returns: An empty list.
(= (restoreRows $continue () $values) ())

;; A skipped row keeps its previous value and consumes no replacement.
;; $continue -- Predicate that selects rows needing another operand.
;; $result -- Previous result for this row.
;; $rest -- Remaining original results.
;; $values -- Replacement results for active rows.
;; Returns: The merged column in original row order.
(= (restoreRows $continue (cons $result $rest) $values)
   (if ($continue $result)
       (let (cons $value $tail) $values
         (cons $value (restoreRows $continue $rest $tail)))
       (cons $result (restoreRows $continue $rest $values))))
