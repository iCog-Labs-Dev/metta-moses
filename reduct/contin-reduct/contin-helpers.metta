;; Shared continuous tree predicates and constructors.
;; See classic general_rules.cc and contin_rules.cc for leaf checks.
;; Requires scoring/contin-eval.

;; Recognize a numeric constant, including a nonfinite C++ contin_t.
;; $tree -- Candidate operand.
;; Returns: True for a numeric leaf.
(= (isContinConstant $tree)
   (case $tree
     (((mkTree (mkNode $value) ()) (== (get-type $value) Number))
      ($other False))))

;; Check whether a numeric constant can enter finite arithmetic.
;; $tree -- Candidate operand.
;; Returns: True for a finite numeric leaf.
(= (isNumericLeaf $tree)
   (if (isContinConstant $tree) (isFiniteNumber (leafValue $tree)) False))

;; Detect the nonfinite vertices used by the classic arithmetic rules.
;; $tree -- Candidate operand.
;; Returns: True for either infinity or NaN.
(= (isNonFiniteLeaf $tree)
   (if (isContinConstant $tree) (not (isFiniteNumber (leafValue $tree))) False))

;; Extract a leaf value.
;; $value -- Payload of the given leaf.
;; Returns: The leaf value.
(= (leafValue (mkTree (mkNode $value) ())) $value)

;; Create a leaf tree.
;; $value -- Payload of the new leaf.
;; Returns: A tree with no children.
(= (continLeafTree $value) (mkTree (mkNode $value) ()))

;; Compare finite leaf values across integer and floating-point representations.
;; $tree -- Candidate leaf.
;; $value -- Number to compare with the leaf.
;; Returns: True for an equal finite numeric leaf.
(= (isLeafValue $tree $value)
   (if (isNumericLeaf $tree)
       (and (<= (leafValue $tree) $value) (>= (leafValue $tree) $value))
       False))

;; Check whether a leaf is a symbol or string feature label.
;; $tree -- Candidate leaf.
;; Returns: True for a non-operator symbol or string leaf.
(= (isLabelLeaf $tree)
   (case $tree
     (
      ((mkTree (mkNode $label) ())
       (and (not (isContinOperator $label))
            (or (== (get-metatype $label) Symbol) (== (get-type $label) String))))
      ($other False))))

;; Count every node of a materialized tree.
;; $value -- Operator or leaf payload.
;; $children -- Direct children of the node.
;; Returns: The root plus the node count of each subtree.
(= (treeNodeCount (mkTree (mkNode $value) $children))
   (foldl-atom $children 1 $count $child (+ $count (treeNodeCount $child))))

;; Expose an addend's direct factors.
;; $term -- Product or standalone addend.
;; Returns: The product factors or a singleton list.
;; Example -- (c_mul x y z) -> (x y z)
(= (arithmeticFactors $term)
   (case $term
     (((mkTree (mkNode c_mul) $children) $children)
      ($other ($term)))))

;; Split operands with CogUtil's two-ended swaps. A stable filter would change the tree order.
;; $keep -- Predicate for the first group.
;; $terms -- Remaining operands.
;; Returns: Both groups in classic partition order.
(= (partitionOperands $keep $terms)
   (case $terms
     ((() (() ()))
      ((cons $first $rest)
       (if ($keep $first)
           (let ($left $right) (partitionOperands $keep $rest)
             ((cons $first $left) $right))
           (partitionOperandsFromEnd $keep $first (reverse $rest) ()))))))

;; Swap the first rejected operand with the last accepted one.
;; $keep -- Predicate for the first group.
;; $first -- Rejected operand at the front.
;; $reversed -- Remaining operands in reverse order.
;; $suffix -- Rejected operands already placed at the end.
;; Returns: Both groups after this swap and the remaining partition steps.
(= (partitionOperandsFromEnd $keep $first $reversed $suffix)
   (case $reversed
     ((() (() (cons $first $suffix)))
      ((cons $last $rest)
       (if ($keep $last)
           (let ($left $right) (partitionOperands $keep (reverse $rest))
             ((cons $last $left) (List.concat $right (cons $first $suffix))))
           (partitionOperandsFromEnd $keep $first $rest (cons $last $suffix)))))))
