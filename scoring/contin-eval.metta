;; A row adapter preserves the original ordered label bindings, including lookup errors.
(: Bindings Type)
(: mkBindings (-> Atom Bindings))

;; Evaluate a standalone expression without reading or replacing the run's cached columns.
;; $tree -- Continuous candidate tree.
;; $table -- Standalone input table or a single row of bindings.
;; $n -- Number of input rows.
;; Returns: The tagged results in input order.
(= (evalContinOnce $tree $table $n)
   (let* (($_start (emptySpace &continEvalCache))
          ($context (mkEvalContext $table (genList 0 (- $n 1)) &continEvalCache continColumn))
          ($values (evalSubtree (preOrderExp $tree continLeaf) $context))
          ($_clear (emptySpace &continEvalCache)))
     $values))

;; Evaluate a single row of label bindings through the same column engine as a table.
;; $tree -- Continuous candidate tree.
;; $env -- Ordered label and value pairs for one row.
;; Returns: One mkCEvalOk value or mkCEvalError.
(= (continEval $tree $env)
   (car-atom (evalContinOnce $tree (mkBindings $env) 1)))

;; Validate a standalone table before indexing. Only active rows need numeric conversion.
;; $tree -- Continuous candidate tree.
;; $columns -- Input values grouped by column.
;; $labels -- Column labels in table order.
;; Returns: One tagged result per row, or InvalidEnvironment for a malformed table.
(= (evalContinTable $tree (mkITable $columns $labels))
   (if (and (== (get-metatype $columns) Expression) (== (get-metatype $labels) Expression))
       (let $sizes (List.map List.checkedLength $columns)
         (if (and (== (List.length $sizes) (List.length $labels))
                  (and (not (List.contains -1 $sizes)) (<= (size-atom (unique-atom $sizes)) 1)))
             (evalContinOnce $tree (mkITable $columns $labels) (ITable.rowCount $columns))
             (mkCEvalError "InvalidEnvironment")))
       (mkCEvalError "InvalidEnvironment")))

;; Reuse cached columns across candidates on a validated feature table.
;; Outside runMoses, call resetContinSubtreeCache before switching tables.
;; $tree -- Continuous candidate tree.
;; $table -- Fixed feature table for scoring.
;; $n -- Number of input rows.
;; Returns: The tagged results in input order.
(= (evalContinTable $tree $table $n)
   (let $context (continContext $table (genList 0 (- $n 1)))
     (evalSubtree (preOrderExp $tree continLeaf) $context)))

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

;; Use the run's subtree cache for the selected rows of one fixed table.
;; $table -- Fixed feature table for scoring.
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
     ((($op $children)
       (let $column (evalNode $op $children $context (continPolicy $op $children))
         ;; Classic adds from +0.0. A fold over only negative zeros keeps their sign.
         ;; Preserve classic equality without changing the signs of shared operand columns.
         (if (== $op c_add)
             (if (once (is-member (mkCEvalOk -0.0) $column))
                 (map-atom $column $result
                   (if (== $result (mkCEvalOk -0.0)) (mkCEvalOk 0.0) $result))
                 $column)
             $column)))
      ($value
       (let (mkEvalContext $table $rows $cache $columnEval) $context
         (if (== (get-type $value) Number)
             (List.repeat (List.length $rows) (continLiteral $value))
             (case (varColumn $table $value)
               (((Error $label $message) (List.repeat (List.length $rows) (mkCEvalError "UnknownLabel")))
                ((mkCEvalError $reason) (List.repeat (List.length $rows) (mkCEvalError $reason)))
                ($column (map-atom $rows $i (continLiteral (index-atom $column $i))))))))))))
