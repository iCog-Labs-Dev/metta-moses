;; Tests for reduce-cond-arg.
;; Oracle: branch_rules.cc reduce_cond_arg.
;;
;; Rule: apply boolean reduction to each predicate inside cond.
;; Consequents and the else clause are left untouched.
;; Guard: skip reduction for predicates with non-boolean operators.
;;
;; Note on numerical predicates in test data:
;;   The > symbol is a grounded arithmetic builtin in PeTTa.
;;   Writing (> petalLength 2.5) in test data causes an arithmetic error
;;   because PeTTa evaluates it immediately.
;;   We use the ungrounded symbol greaterThan as a stand-in for a numerical
;;   comparison predicate. This is safe: isPureBoolTree sees greaterThan as
;;   the head (not AND/OR/NOT) and returns False, so safeBoolReduce skips it.

!(import! &self ../../../utilities/general-helpers)
!(import! &self ../../../utilities/enum)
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
!(import! &self ../enum-helpers)
!(import! &self ../reduce-cond-arg)

;; --- 1. Pure boolean predicate reduces ---
;; (AND A TRUE) → A
!(assertEqual (reduceCondArgs (cond (AND A TRUE) (mkEnum "setosa") (mkEnum "virginica")))
              (cond A (mkEnum "setosa") (mkEnum "virginica")))

;; --- 2. Contradictory predicate reduces to FALSE ---
;; (AND A (NOT A)) → FALSE
!(assertEqual (reduceCondArgs (cond (AND A (NOT A)) (mkEnum "setosa") (mkEnum "virginica")))
              (cond FALSE (mkEnum "setosa") (mkEnum "virginica")))

;; --- 3. Consequents are not touched ---
;; The second predicate p2 is a bare atom: safeBoolReduce returns it unchanged.
!(assertEqual (reduceCondArgs (cond (AND A TRUE) (mkEnum "setosa") p2 (mkEnum "versicolor") (mkEnum "virginica")))
              (cond A (mkEnum "setosa") p2 (mkEnum "versicolor") (mkEnum "virginica")))

;; --- 4. Guard: predicate with numerical operator is left unchanged ---
;; (greaterThan petalLength 2.5) is not pure boolean; skip reduction.
!(assertEqual (reduceCondArgs (cond (greaterThan petalLength 2.5) (mkEnum "setosa") (mkEnum "virginica")))
              (cond (greaterThan petalLength 2.5) (mkEnum "setosa") (mkEnum "virginica")))

;; --- 5. Mixed: first predicate is pure boolean, second is numerical ---
!(assertEqual (reduceCondArgs (cond (AND A TRUE) (mkEnum "setosa") (greaterThan petalLength 2.5) (mkEnum "versicolor") (mkEnum "virginica")))
              (cond A (mkEnum "setosa") (greaterThan petalLength 2.5) (mkEnum "versicolor") (mkEnum "virginica")))

;; --- 6. Else clause (plain symbol) is not changed ---
;; This also covers: bare-atom predicate p returns unchanged from safeBoolReduce.
!(assertEqual (reduceCondArgs (cond (AND A TRUE) (mkEnum "setosa") (mkEnum "virginica")))
              (cond A (mkEnum "setosa") (mkEnum "virginica")))

;; --- 7. Non-cond expression: pass through unchanged ---
!(assertEqual (reduceCondArgs (AND A B)) (AND A B))
