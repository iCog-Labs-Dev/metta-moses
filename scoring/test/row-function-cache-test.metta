!(import! &self ../../moses-imports)

;; Reuse one rule across rows. Repeated references bind to the same column.
(= (rowCacheExpression) (quote (plus (petal_length petal_length))))

!(assertEqual
   (let* (($expression (rowCacheExpression))
          ($table (mkITable ((1 2) (10 20)) (petal_length sepal_length)))
          ($first (evalTableRow $expression $table 0))
          ($second (evalTableRow $expression $table 1))
          ($keys (collapse (match &rowFunctionCache
                            (rowFunctionFor $expression (petal_length sepal_length) $key) $key))))
     ($first $second (size-atom $keys)))
   (2.0 4.0 1))

;; Reversing the columns requires a separate rule.
!(assertEqual
   (let* (($expression (rowCacheExpression))
          ($result (evalTableRow $expression (mkITable ((10) (1)) (sepal_length petal_length)) 0))
          ($keys (collapse (match &rowFunctionCache
                            (rowFunctionFor $expression $labels $key) $key))))
     ($result (size-atom $keys)))
   (2.0 2))

;; Reset removes both the lookup entries and the callable rules.
!(resetSubtreeCache)
!(assertEqual
   (let* (($keys (collapse (match &rowFunctionCache (rowFunctionFor $_ $_ $key) $key)))
          ($rules (collapse (match &self (= (rowFunction $key $_) $_) $key)))
          ($result (evalTableRow (rowCacheExpression) (mkITable ((3) (6)) (petal_length sepal_length)) 0)))
     ($keys $rules $result))
   (() () 6.0))
