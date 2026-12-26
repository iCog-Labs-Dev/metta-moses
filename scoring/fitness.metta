 ;; A function to evaluate the boolean expression
 ;;     - If the input expression is a grounded value (True or False), it returns the value directly.
 ;;     - Otherwise, it extracts the operator from the expression and applies the corresponding evaluation function:
 ;;         - evaluateAnd for AND expressions
 ;;         - evaluateOr for OR expressions
 ;;         - not for NOT expressions
 ;;         - If the operator is unknown, it returns an error message.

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

 ;;  Evaluate OR subexpression
 ;;  Returns True if any argument evaluates to True, otherwise False.
(= (evaluateOr ()) False)
(= (evaluateOr (cons $first $rest))
   (if (== (evaluate $first) True)
       True
       (evaluateOr $rest)))

 ;;  Evaluate AND subexpression
 ;;  Returns False if any argument evaluates to False, otherwise True.
(= (evaluateAnd ()) True)
(= (evaluateAnd (cons $first $rest))
   (if (== (evaluate $first) False)
       False
       (evaluateAnd $rest)))


;; ---------------------------------------------------------------------------
;; Columnar subtree evaluation over the wrapped preOrderExp shape:
;;   node = (AND (c1 .. ck)) / (OR (c1 .. ck)) / (NOT (c));  leaf = label | True/False
;; Every subtree is evaluated ONCE into a boolean column over all rows and
;; memoized in &subtreeCache, keyed by its ground wrapped expr (valid for the
;; run's single fixed table). Operator semantics live solely in the AND/OR/NOT
;; clauses (scoring/boolean-ops): on a cache miss a one-level template with
;; fresh shared vars is built once and every row is scored by unification --
;; sealed freshens the vars, a positional let binds the row's child values,
;; and one let-bound `reduce` dispatches the clause. A head with no clause
;; stays unreduced and scores worst (-1), like the old ERROR column.
;; ---------------------------------------------------------------------------

;; Extract a label's column from the column-major table: the payload is the list
;; of columns, so the label's column is one index-atom away. Unknown label ->
;; loud Error (malformed input).
;; (: varColumn (-> (ITable $a) Symbol (List Bool)))
(= (varColumn (mkITable $columns $labels) $label)
   (let $idx (List.index $labels $label)
        (if (== $idx -1)
            (Error $label "varColumn: label not found in table")
            (index-atom $columns $idx))))

;; Node row-template, built once per cache miss: ($varsTerm $exprTerm) sharing
;; fresh vars, e.g. (($v1 $v2) (AND ($v1 $v2))). map-atom's per-element
;; copy_term mints the k distinct vars; `cons` keeps the node inert (a bare
;; (AND ...) literal would fire the clause at build time).
(= (mkNodeTemplate $op $cvs)
   (let* (($vars (map-atom $cvs $c $v))
          ($e    (cons $op (cons $vars ()))))
     ($vars $e)))

;; One row through the template: sealed copies vars and expr together (the
;; template stays unbound for the next row), the let unifies the row's child
;; values positionally, and `reduce` dispatches the operator clause.
(= (evalRow $template $row)
   (let ($vars $e) $template
        (sealed $vars (let $vars $row (reduce $e)))))

;; Non-empty equal-length columns -> per-row value tuples (ground data only).
(= (transposeCols $cols)
   (if (== (car-atom $cols) ())
       ()
       (cons (map-atom $cols $c (car-atom $c))
             (transposeCols (map-atom $cols $c (cdr-atom $c))))))

;; Child columns -> node column: template once, then each transposed row
;; through evalRow via the var-safe map (map-atom would copy the template
;; per row). Childless AND/OR reduce their identity once and repeat it.
(= (combineNode $op $cvs $n)
   (if (== $cvs ())
       (List.repeat $n (let $e (cons $op (cons () ())) (reduce $e)))
       (let $t (mkNodeTemplate $op $cvs)
         (map evalRow $t (transposeCols $cvs)))))

;; Wrapped (sub)expression -> value column. Nodes and label leaves are
;; memoized, so a label's table walk happens once per run.
;; Conditional branches run per row; ordinary nodes combine child columns.
;; tableRowOperator entries mark operators that must control child evaluation.
;; (: evalSubtree (-> Expression (ITable $a) Number (List Bool)))
(= (evalSubtree $exp $itable $n)
   (if (== (get-metatype $exp) Grounded)
       ;; grounded literal (True/False): constant column, not worth caching
       (List.repeat $n $exp)
       ;; operator node or label leaf: one shared memo path
       (chain (collapse (match &subtreeCache (subtree $exp $v) $v)) $hit
         (if (== $hit ())
             (let* (
                     ($col (if (== (get-metatype $exp) Expression)
                              ;; every node is uniformly ($op ($c1 .. $ck))
                              (let ($op $children) $exp
                                (case $op
                                  ((mkEnum (List.repeat $n $exp))
                                   ($other
                                     (if (!= (collapse (match &self (tableRowOperator $op) True)) ())
                                         (map-atom (genList 0 (- $n 1)) $row
                                           (evalTableRow $exp $itable $row))
                                         (let $cvs (map-atom $children $child (evalSubtree $child $itable $n))
                                           (combineNode $op $cvs $n)))))))
                              (varColumn $itable $exp)))
                    ($_   (add-atom &subtreeCache (subtree $exp $col))))
               $col)
             (car-atom $hit)))))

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
