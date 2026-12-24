;; Remove additive and multiplicative identities from numeric tree operands.
;; Reference: classic contin_rules.cc, reduce_plus_zero and reduce_times_one_zero.

;; Return the identity value for the operator.
;;   $op: c_add or c_mul.
;; Example -- c_add -> 0.0 and c_mul -> 1.0.
(= (arithmeticIdentity $op) (if (== $op c_add) 0.0 1.0))

;; Return the operands other than the identity leaves.
;;   $op: c_add or c_mul.
;;   $children: Ordered list of operands.
;; Example -- With c_mul, (1 x 1 y) -> (x y).
(= (removeIdentities $op $children)
   (let $identity (arithmeticIdentity $op)
     (filter-atom $children $child (not (isLeafValue $child $identity)))))
