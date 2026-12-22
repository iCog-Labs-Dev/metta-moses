;; A row adapter preserves the original ordered label bindings, including lookup errors.
(: Bindings Type)
(: mkBindings (-> Atom Bindings))

;; Evaluate a single row of label bindings through the same column engine as a table.
;; $tree -- Continuous candidate tree.
;; $env -- Ordered label and value pairs for one row.
;; Returns: One mkCEvalOk value or mkCEvalError.
(= (continEval $tree $env)
   (car-atom (evalContinTable $tree (mkBindings $env) 1)))

;; Reject missing or uneven columns before indexing. Only active rows need numeric conversion.
;; $tree -- Continuous candidate tree.
;; $columns -- Input values grouped by column.
;; $labels -- Column labels in table order.
;; Returns: One tagged result per row, or InvalidEnvironment for a malformed table.
(= (evalContinTable $tree (mkITable $columns $labels))
   (if (and (== (get-metatype $columns) Expression) (== (get-metatype $labels) Expression))
       (let $sizes (List.map List.checkedLength $columns)
         (if (and (== (List.length $sizes) (List.length $labels))
                  (and (not (List.contains -1 $sizes)) (<= (size-atom (unique-atom $sizes)) 1)))
             (evalContinTable $tree (mkITable $columns $labels) (ITable.rowCount $columns))
             (mkCEvalError "InvalidEnvironment")))
       (mkCEvalError "InvalidEnvironment")))

;; Scope the cache to this evaluation so a label cannot reuse another table's column.
;; $tree -- Continuous candidate tree.
;; $table -- Input table or single row of bindings.
;; $n -- Number of input rows.
;; Returns: The tagged results in input order.
(= (evalContinTable $tree $table $n)
   (let* (($_start (emptySpace &continSubtreeCache))
          ($exp (preOrderExp $tree continLeaf))
          ($values (evalSubtree $exp (continContext $table (genList 0 (- $n 1)))))
          ($_ (emptySpace &continSubtreeCache)))
     $values))

;; Resolve a row binding only when evaluation reaches its label.
;; $env -- Ordered label and value pairs for one row.
;; $label -- Input label to look up.
;; Returns: The first matching value as a one-element column, or a lookup error.
(= (varColumn (mkBindings $env) $label)
   (case $env
     ((() (Error $label "UnknownLabel"))
      ((cons ($key $value) $rest)
       (if (== $label $key) ($value) (varColumn (mkBindings $rest) $label)))
      ($bad (mkCEvalError "InvalidEnvironment")))))

;; Keep row indices stable across all subtrees of this table.
;; $table -- Input table or single row of bindings.
;; $rows -- Original row indices to evaluate.
;; Returns: The context for evaluating selected numeric rows.
(= (continContext $table $rows)
   (mkEvalContext $table $rows &continSubtreeCache continColumn))

;; Evaluate a numeric expression only for active rows. Skipped cells cannot raise errors.
;; $exp -- Wrapped operator, deferred error, numeric literal or label.
;; $context -- Input table, selected row indices, cache and column evaluator.
;; Returns: A checked number or error for each active row.
(= (continColumn $exp $context)
   (case $exp
     ((($op $children) (evalNode $op $children $context (continPolicy $op $children)))
      ($value
       (let (mkEvalContext $table $rows $cache $columnEval) $context
         (if (== (get-type $value) Number)
             (List.repeat (List.length $rows) (continLiteral $value))
             (case (varColumn $table $value)
               (((Error $label $message) (List.repeat (List.length $rows) (mkCEvalError "UnknownLabel")))
                ((mkCEvalError $reason) (List.repeat (List.length $rows) (mkCEvalError $reason)))
                ($column (map-atom $rows $i (continLiteral (index-atom $column $i))))))))))))
