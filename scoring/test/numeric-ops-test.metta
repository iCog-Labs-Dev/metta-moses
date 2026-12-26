!(import! &self ../../moses-imports)

;; Petal lengths below, at, and above the boundary at 1.4.
(= (numericTable)
   (mkITable ((1.3 1.4 1.5)) (petal_length)))

(= (numericRow $exp)
   (evalTableRow $exp (numericTable) 0))

;; Addition returns exactly one sum.
!(assertEqual
  (collapse (numericRow (quote (plus (1 2 3)))))
  (6.0))

;; Multiplication combines all three factors.
!(assertEqual (numericRow (quote (times (2 3 4)))) 24.0)

;; A zero product stays zero when a later factor is missing.
!(assertEqual (numericRow (quote (times (0.0 Missing)))) 0.0)

;; Only the length below 1.4 makes the difference positive.
!(assertEqual
  (evalSubtree
    (quote (greater_than_zero ((plus (1.4 (times (-1 petal_length)))))))
    (numericTable) 3)
  (True False False))

;; The Iris rule predicts setosa for 50 rows and versicolor for the other 100.
!(resetSubtreeCache)
!(assertEqual
  (evalSubtree
    (preOrderExp
      (buildTree
        (quote (cond (greater_than_zero (plus 2.5 (times -1 petal_length)))
                     (mkEnum "Iris-setosa") (mkEnum "Iris-versicolor")))))
    (let $sexpr (py-call (csv_helper.load_enum_table "examples/iris/iris.csv" "class"))
      (parse $sexpr))
    150)
  (append (List.repeat 50 (mkEnum "Iris-setosa"))
          (List.repeat 100 (mkEnum "Iris-versicolor"))))

;; The sign test can use a floating-point result that overflowed.
!(assertEqual
  (numericRow (quote (greater_than_zero ((times (1.0e308 2.0))))))
  True)

;; Summing opposite infinities produces NaN, which is not greater than zero.
!(assertEqual
  (numericRow
    (quote (greater_than_zero ((plus ((times (1.0e308 2.0)) (times (-1.0e308 2.0))))))))
  False)
