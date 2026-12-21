;; Tests for enum-reduction (full fixed-point pipeline).
;; Oracle: branch_rules.cc (reduce_cond_const, reduce_cond_else,
;;         reduce_cond_adjacent, reduce_cond_arg combined).
;;
;; Execution order: const → else → adjacent → arg, iterated to fixed point.
;;
;; Note on adjacent-merge in the full pipeline:
;;   reduce-cond-adjacent merges (cond p1 l p2 l else) into (cond (OR p1 p2) l else).
;;   When boolean-ops is loaded, OR is a live function. (OR p1 p2) with bare-atom
;;   arguments p1, p2 evaluates immediately (OR is called). Then reduce-cond-arg
;;   receives the OR-evaluated node; isPureBoolTree sees head=OR → pure boolean →
;;   safeBoolReduce calls reduce-to. reduce-to on (OR p1 p2) returns (AND (OR p1 p2)).
;;   That is the correct canonical form from the boolean oracle (rte7-test.metta confirms).
;;   So the expected output of test #2 is (cond (AND (OR p1 p2)) ...) not (cond (OR p1 p2) ...).

!(import! &self ../../../utilities/general-helpers)
!(import! &self ../../../utilities/enum)
!(import! &self ../../../utilities/list-methods)
!(import! &self ../../../utilities/nodeId)
!(import! &self ../../../reduct/boolean-reduct/rte-helpers)
!(import! &self ../../../reduct/boolean-reduct/cut-unnecessary-or)
!(import! &self ../../../reduct/boolean-reduct/cut-unnecessary-and)
!(import! &self ../../../reduct/boolean-reduct/n-ary-propagate-not)
!(import! &self ../../../reduct/boolean-reduct/n-ary-gather-junctors)
!(import! &self ../../../reduct/boolean-reduct/delete-inconsistent-handle)
!(import! &self ../../../reduct/boolean-reduct/zero-constraint-subsumption)
!(import! &self ../../../reduct/boolean-reduct/one-constraint-subsumption)
!(import! &self ../../../reduct/boolean-reduct/promote-common-constraints)
!(import! &self ../../../reduct/boolean-reduct/reduce-to-elegance)
!(import! &self ../../../utilities/tree)
!(import! &self ../enum-helpers)
!(import! &self ../reduce-cond-const)
!(import! &self ../reduce-cond-else)
!(import! &self ../reduce-cond-adjacent)
!(import! &self ../reduce-cond-arg)
!(import! &self ../enum-reduction)

;; --- 1. Full cascade: const → else reduction chain ---
;; Step 1 reduce-cond-arg:  (AND A (NOT A)) → FALSE
;; Step 2 reduce-cond-const: FALSE pair dropped → (cond p2 (mkEnum "versicolor") (mkEnum "versicolor"))
;; Step 3 reduce-cond-else:  last consequent equals else → (mkEnum "versicolor")
!(assertEqual (condReduce (cond (AND A (NOT A)) (mkEnum "setosa") p2 (mkEnum "versicolor") (mkEnum "versicolor")))
              (mkEnum "versicolor"))

;; --- 2. Adjacent merge: two clauses with equal consequent ---
;; reduce-cond-adjacent merges p1 and p2 under (OR p1 p2).
;; boolean-ops is loaded → OR evaluates; reduce-cond-arg then calls reduce-to on it.
;; reduce-to (OR p1 p2) → (AND (OR p1 p2)) (canonical form; source: rte7-test.metta).
!(assertEqual (condReduce (cond p1 (mkEnum "setosa") p2 (mkEnum "setosa") (mkEnum "virginica")))
              (cond (AND (OR p1 p2)) (mkEnum "setosa") (mkEnum "virginica")))

;; --- 3. Idempotence: applying condReduce twice gives the same result ---
;; The fixed-point property: condReduce(condReduce(x)) == condReduce(x).
!(assertEqual (condReduce (condReduce (cond FALSE (mkEnum "setosa") p2 (mkEnum "versicolor") (mkEnum "virginica"))))
              (condReduce (cond FALSE (mkEnum "setosa") p2 (mkEnum "versicolor") (mkEnum "virginica"))))

;; --- 4. Non-cond node: pass through unchanged ---
!(assertEqual (condReduce (AND A B)) (AND A B))

;; --- 5. Singleton cond: unwrap ---
!(assertEqual (condReduce (cond (mkEnum "setosa"))) (mkEnum "setosa"))

;; --- 6. Malformed cond (even number of children): return Error ---
;; (cond FALSE (mkEnum "setosa")) has 2 children: even → malformed.
!(assertEqual (condReduce (cond FALSE (mkEnum "setosa")))
              (Error (cond FALSE (mkEnum "setosa")) "cond needs predicate/answer pairs plus an else clause"))

;; --- 7. cleanCondTree propagates Error from condReduce without calling buildTree ---
!(assertEqual (cleanCondTree (buildTree (quote (cond FALSE (mkEnum "setosa")))))
              (Error (cond FALSE (mkEnum "setosa")) "cond needs predicate/answer pairs plus an else clause"))
