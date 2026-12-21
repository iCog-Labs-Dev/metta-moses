;; Tests for reduce-cond-adjacent.
;; Oracle: branch_rules.cc reduce_cond_adjacent.
;;
;; Rule: adjacent pairs (p1, l, p2, l) with equal consequents merge into
;; ((OR p1 p2), l).
;;
;; Note: boolean-ops is NOT imported here, so OR is treated as data.
;; The resulting (OR p1 p2) or (quote (OR p1 p2)) both appear as data.
;; In the full pipeline (enum-reduction), reduce-cond-arg reduces it later.

!(import! &self ../../../utilities/general-helpers)
!(import! &self ../../../utilities/enum)
!(import! &self ../enum-helpers)
!(import! &self ../reduce-cond-adjacent)

;; --- 1. Basic merge: two adjacent pairs with equal consequent ---
;; (cond p1 (mkEnum "setosa") p2 (mkEnum "setosa") (mkEnum "virginica")) → (cond (OR p1 p2) (mkEnum "setosa") (mkEnum "virginica"))
!(assertEqual (reduceCondAdjacent (cond p1 (mkEnum "setosa") p2 (mkEnum "setosa") (mkEnum "virginica")))
              (cond (OR p1 p2) (mkEnum "setosa") (mkEnum "virginica")))

;; --- 2. No adjacent match: expression is unchanged ---
!(assertEqual (reduceCondAdjacent (cond p1 (mkEnum "setosa") p2 (mkEnum "versicolor") (mkEnum "virginica")))
              (cond p1 (mkEnum "setosa") p2 (mkEnum "versicolor") (mkEnum "virginica")))

;; --- 3. Three clauses, first two match, third differs ---
;; (cond p1 v p2 v p3 s s) → (cond (OR p1 p2) v p3 s s)
!(assertEqual (reduceCondAdjacent (cond p1 (mkEnum "virginica") p2 (mkEnum "virginica") p3 (mkEnum "setosa") (mkEnum "setosa")))
              (cond (OR p1 p2) (mkEnum "virginica") p3 (mkEnum "setosa") (mkEnum "setosa")))

;; --- 4. All three pairs have same consequent ---
;; (cond p1 v p2 v p3 v v) → (cond (OR (OR p1 p2) p3) v v)
!(assertEqual (reduceCondAdjacent (cond p1 (mkEnum "virginica") p2 (mkEnum "virginica") p3 (mkEnum "virginica") (mkEnum "virginica")))
              (cond (OR (OR p1 p2) p3) (mkEnum "virginica") (mkEnum "virginica")))

;; --- 5. Only first and third match (non-adjacent): no merge ---
;; (cond p1 s p2 v p3 s s): p1 and p3 have consequent s but are not adjacent.
!(assertEqual (reduceCondAdjacent (cond p1 (mkEnum "setosa") p2 (mkEnum "versicolor") p3 (mkEnum "setosa") (mkEnum "setosa")))
              (cond p1 (mkEnum "setosa") p2 (mkEnum "versicolor") p3 (mkEnum "setosa") (mkEnum "setosa")))

;; --- 6. Non-cond expression: pass through unchanged ---
!(assertEqual (reduceCondAdjacent (AND A B)) (AND A B))
