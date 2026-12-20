!(import! &self ../../moses-imports)

;; A and B hold Boolean inputs. X and Y hold enum inputs.
(= (enumEvalTable)
   (mkITable
     ((True False False True)
      (True True False False)
      ((mkEnum "red") (mkEnum "blue") (mkEnum "red") (mkEnum "blue"))
      ((mkEnum "blue") (mkEnum "red") (mkEnum "blue") (mkEnum "red")))
     (A B X Y)))

(= (runCond $exp)
   (let (mkITable $columns $labels) (enumEvalTable)
     (evalSubtree $exp (mkITable $columns $labels) (ITable.rowCount $columns))))

;; The first row matches two conditions. The last row takes the fallback.
!(assertEqual
  (collapse
    (runCond
      (preOrderExp
        (buildTree
          (quote (cond (AND A B) (mkEnum "red")
                       B (mkEnum "blue")
                       (NOT A) (mkEnum "green")
                       (mkEnum "yellow")))))))
  (((mkEnum "red") (mkEnum "blue") (mkEnum "green") (mkEnum "yellow"))))

;; The nested conditional reads X or Y from the current row.
!(assertEqual
  (runCond (quote (cond (A (cond (B X Y)) (mkEnum "green")))))
  ((mkEnum "red") (mkEnum "green") (mkEnum "green") (mkEnum "red")))

;; A match skips the remaining condition and fallback.
!(assertEqual
  (runCond (quote (cond (True (mkEnum "red") Missing (mkEnum "green") Missing))))
  ((mkEnum "red") (mkEnum "red") (mkEnum "red") (mkEnum "red")))

;; A false condition skips its answer.
!(assertEqual
  (runCond (quote (cond (False Missing (mkEnum "blue")))))
  ((mkEnum "blue") (mkEnum "blue") (mkEnum "blue") (mkEnum "blue")))

;; A fallback-only program predicts the same label on every row.
!(assertEqual
  (runCond (quote (cond ((mkEnum "green")))))
  ((mkEnum "green") (mkEnum "green") (mkEnum "green") (mkEnum "green")))

;; A true final condition returns its answer before reaching the missing fallback.
!(assertEqual
  (evalTableRow (quote (cond (A (mkEnum "red")))) (enumEvalTable) 0)
  (mkEnum "red"))
