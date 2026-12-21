;; Tests for reduce-cond-else.
;; Oracle: branch_rules.cc reduce_cond_else.
;;
;; Rule: when the last predicate's consequent equals the else clause, drop
;; that (pred, consequent) pair. Repeat until stable.

!(import! &self ../../../utilities/general-helpers)
!(import! &self ../../../utilities/enum)
!(import! &self ../enum-helpers)
!(import! &self ../reduce-cond-else)

;; --- 1. Last consequent equals else: drop that pair ---
;; (cond p (mkEnum "setosa") (mkEnum "setosa")) → (cond (mkEnum "setosa")) → (mkEnum "setosa")
!(assertEqual (reduceCondElse (cond p (mkEnum "setosa") (mkEnum "setosa")))
              (mkEnum "setosa"))

;; --- 2. Last consequent equals else with leading clause retained ---
;; (cond p1 (mkEnum "setosa") p2 (mkEnum "versicolor") (mkEnum "versicolor")) → (cond p1 (mkEnum "setosa") (mkEnum "versicolor"))
!(assertEqual (reduceCondElse (cond p1 (mkEnum "setosa") p2 (mkEnum "versicolor") (mkEnum "versicolor")))
              (cond p1 (mkEnum "setosa") (mkEnum "versicolor")))

;; --- 3. Chained reduction: two adjacent redundant pairs ---
;; (cond p1 v p2 v v) → (cond p1 v v) → (cond v) → v
!(assertEqual (reduceCondElse (cond p1 (mkEnum "virginica") p2 (mkEnum "virginica") (mkEnum "virginica")))
              (mkEnum "virginica"))

;; --- 4. No redundancy: expression is unchanged ---
!(assertEqual (reduceCondElse (cond p1 (mkEnum "setosa") p2 (mkEnum "versicolor") (mkEnum "virginica")))
              (cond p1 (mkEnum "setosa") p2 (mkEnum "versicolor") (mkEnum "virginica")))

;; --- 5. Singleton: (cond v) → v ---
!(assertEqual (reduceCondElse (cond (mkEnum "setosa"))) (mkEnum "setosa"))

;; --- 6. Last consequent differs from else: no change ---
!(assertEqual (reduceCondElse (cond p (mkEnum "setosa") (mkEnum "versicolor")))
              (cond p (mkEnum "setosa") (mkEnum "versicolor")))

;; --- 7. Non-cond expression: pass through unchanged ---
!(assertEqual (reduceCondElse (AND A B)) (AND A B))
