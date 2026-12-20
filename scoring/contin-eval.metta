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
;; Returns: An evaluation context with continuous leaf and operator rules.
(= (continContext $table $rows)
   (mkEvalContext $table $rows &continSubtreeCache continValue continPolicy))

;; Convert only selected values so inactive rows cannot trigger numeric errors.
;; $table -- Input table or single row of bindings.
;; $exp -- Numeric literal or input label.
;; $rows -- Original row indices to evaluate.
;; Returns: A tagged number or error for each selected row.
(= (continValue $table $exp $rows)
   (if (== (get-type $exp) Number)
       (List.repeat (List.length $rows) (continLiteral $exp))
       (case (varColumn $table $exp)
         (((Error $label $message) (List.repeat (List.length $rows) (mkCEvalError "UnknownLabel")))
          ((mkCEvalError $reason) (List.repeat (List.length $rows) (mkCEvalError $reason)))
          ($column (map-atom $rows $i (continLiteral (index-atom $column $i))))))))
