;; Tests for reduce-cond-const.
;; Oracle: branch_rules.cc reduce_cond_const.
;;
;; Import order: no dependency on tree or boolean-ops needed here because
;; these tests work directly on flat MeTTa expressions.

!(import! &self ../../../utilities/general-helpers)
!(import! &self ../../../utilities/enum)
!(import! &self ../enum-helpers)
!(import! &self ../reduce-cond-const)

;; --- 1. Singleton: (cond v) → v ---
!(assertEqual (reduceCondConst (cond (mkEnum "setosa"))) (mkEnum "setosa"))

;; --- 2. TRUE first predicate: truncate everything after ---
;; (cond TRUE l1 p2 l2 else) → l1
!(assertEqual (reduceCondConst (cond TRUE (mkEnum "setosa") p2 (mkEnum "versicolor") (mkEnum "virginica")))
              (mkEnum "setosa"))

;; --- 3. TRUE middle predicate: truncate from that point ---
;; (cond p1 l1 TRUE l2 else) → (cond p1 l1 l2)
!(assertEqual (reduceCondConst (cond p1 (mkEnum "setosa") TRUE (mkEnum "versicolor") (mkEnum "virginica")))
              (cond p1 (mkEnum "setosa") (mkEnum "versicolor")))

;; --- 4. FALSE first predicate: drop that pair ---
;; (cond FALSE l1 p2 l2 else) → (cond p2 l2 else)
!(assertEqual (reduceCondConst (cond FALSE (mkEnum "setosa") p2 (mkEnum "versicolor") (mkEnum "virginica")))
              (cond p2 (mkEnum "versicolor") (mkEnum "virginica")))

;; --- 5. FALSE middle predicate: drop that pair ---
;; (cond p1 l1 FALSE l2 else) → (cond p1 l1 else)
!(assertEqual (reduceCondConst (cond p1 (mkEnum "setosa") FALSE (mkEnum "versicolor") (mkEnum "virginica")))
              (cond p1 (mkEnum "setosa") (mkEnum "virginica")))

;; --- 6. No constant predicates: expression is unchanged ---
!(assertEqual (reduceCondConst (cond p1 (mkEnum "setosa") p2 (mkEnum "versicolor") (mkEnum "virginica")))
              (cond p1 (mkEnum "setosa") p2 (mkEnum "versicolor") (mkEnum "virginica")))

;; --- 7. All FALSE predicates: return the else clause ---
!(assertEqual (reduceCondConst (cond FALSE (mkEnum "setosa") FALSE (mkEnum "versicolor") (mkEnum "virginica")))
              (mkEnum "virginica"))

;; --- 8. Non-cond expression: pass through unchanged ---
!(assertEqual (reduceCondConst (AND A B)) (AND A B))
