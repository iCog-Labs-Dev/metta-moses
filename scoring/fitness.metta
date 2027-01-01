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
;; $tree -- Boolean or enum candidate tree.
;; Returns: A wrapped table expression.
(= (preOrderExp $tree) (preOrderExp $tree booleanLeaf))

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
(: mkEvalContext (-> Atom Atom Atom Atom EvalContext))
(: RowSelection Type)
(: mkRowSelection (-> Atom (List Number) RowSelection))

;; Operators choose eager evaluation or an ordered fold with a continuation predicate.
(: EvalPolicy Type)
(: mkEager EvalPolicy)
(: mkFoldFirst (-> Atom EvalPolicy))
(: mkConstant (-> Atom EvalPolicy))

;; Boolean and enum expressions share the full-table cache.
;; $exp -- Expression for this subtree.
;; $table -- Fixed input table.
;; $n -- Number of rows to produce.
;; Returns: The result column in input row order.
(= (evalSubtree $exp $table $n)
   (evalSubtree $exp (mkEvalContext $table $n &subtreeCache booleanColumn)))

;; Evaluate a column once for the requested rows. Full-table literals bypass the cache.
;; $exp -- Wrapped subtree, label or literal.
;; $context -- Table, row count or selected indices, cache and column evaluator.
;; Returns: The cached or computed column in the requested row order.
(= (evalSubtree $exp $context)
   (let* (((mkEvalContext $table $rows $cache $columnEval) $context)
          ($full (== (get-type $rows) Number)))
     (if (== $rows ())
         ()
         (if (and $full (== (get-metatype $exp) Grounded))
             (List.repeat $rows $exp)
             (let* (($key (if $full $exp (mkRowSelection $exp $rows)))
                    ($hit (collapse (match $cache (subtree $key $column) $column))))
               (if (== $hit ())
                   (let* (($values ($columnEval $exp $context))
                          ($_ (add-atom $cache (subtree $key $values))))
                     $values)
                   (car-atom $hit)))))))

;; Start each ordered fold with its first operand after the arity check.
;; $op -- Operator to dispatch through combineNode.
;; $children -- Ordered operand expressions.
;; $context -- Table, rows, cache and column evaluator.
;; $policy -- Evaluation order or deferred result.
;; Returns: One result per requested row.
(= (evalNode $op $children $context $policy)
   (let* (((mkEvalContext $table $rows $cache $columnEval) $context)
          ($n (if (== (get-type $rows) Number) $rows (List.length $rows))))
     (case $policy
       ((mkEager
         (let $columns (map-atom $children $child (evalSubtree $child $context))
           (combineNode $op $columns $n)))
        ((mkConstant $value) (List.repeat $n $value))
        ((mkFoldFirst $continue)
          (let (cons $first $rest) $children
            (evalFold $op $rest $context (evalSubtree $first $context) $continue)))))))

;; Finish the fold when no operands remain.
;; $op -- Operator at the current node.
;; $context -- Table, rows, cache and column evaluator.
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
;; $columnEval -- Compute a column on a cache miss.
;; $acc -- Current result for each selected row.
;; $continue -- Predicate that selects rows needing another operand.
;; Returns: The updated results in the original selection order.
(= (evalFold $op (cons $child $rest) (mkEvalContext $table $rows $cache $columnEval) $acc $continue)
   (let $active (filter-atom (List.zip $rows $acc) ($i $result) ($continue $result))
     (if (== $active ())
         $acc
         (let* (($indices (map-atom $active ($i $result) $i))
                ($left (map-atom $active ($i $result) $result))
                ($context (mkEvalContext $table $indices $cache $columnEval))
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

;; Compile column references to shared variables, then run the rule on one row.
(= (evalTableRow $exp (mkITable $columns $labels) $row)
   (let* (($key (rowFunctionKey $exp $labels))
          ($values (map-atom $columns $column (index-atom $column $row)))
          ;; This rule is registered at run time.
          ($function rowFunction)
          ($results (collapse (catch ($function $key $values)))))
     (if (== $results ())
         (Error $exp "Row evaluation produced no result")
         (if (== (size-atom $results) 1)
             (car-atom $results)
             (Error $exp "Row evaluation produced more than one result")))))

(= (rowFunctionKey $exp $labels)
   (let $keys (collapse (match &rowFunctionCache (rowFunctionFor $exp $labels $key) $key))
     (if (== $keys ())
         (compileRowFunction $exp $labels)
         (car-atom $keys))))

(= (compileRowFunction $exp $labels)
   (let* (($vars (map-atom $labels $_ $var))
          ($body (compileRowTerm $labels $vars $exp))
          ($key (incrementState &rowFunctionCounter 1))
          ($clause (quote (= (rowFunction $key $vars) $body)))
          ($_ (add-atom &self $clause))
          ($_ (add-atom &rowFunctionCache (rowFunctionFor $exp $labels $key))))
     $key))

;; Compile the expression into a row rule body with variables for column references.
(= (compileRowTerm $labels $vars $exp)
   (case $exp
     (((mkEnum $_) (quote (quote $exp)))
      ($other
       (if (== (get-metatype $exp) Grounded)
           $exp
           (if (== (get-metatype $exp) Expression)
               (let* ((($op $children) $exp)
                      ($terms (map compileRowTerm $labels $vars $children)))
                 (if (== (collapse (match &self (rewriteRule $op) True)) ())
                     (let $operands (compileRowOperands $terms)
                       (quote ($op $operands)))
                     ;; Operator rewrites load after fitness.
                     (let $rewrite rewrite ($rewrite $op $terms))))
               (let $position (List.index $labels $exp)
                 (if (== $position -1)
                     (quote (quote (Error $exp "varColumn: label not found in table")))
                     (index-atom $vars $position)))))))))

;; Generate code that assembles the operator's argument tuple at run time.
(= (compileRowOperands ()) ())
(= (compileRowOperands (cons $first $rest))
   (let $tail (compileRowOperands $rest)
     (quote (cons-atom $first $tail))))
