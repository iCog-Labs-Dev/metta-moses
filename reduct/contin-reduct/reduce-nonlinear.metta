;; Combine identical nonleaf addends without changing the first evaluation error.
;; $tree -- Candidate sum.
;; Returns: Twice the repeated subtree or the original tree.
;; Example -- (c_add (c_sin x) (c_sin x)) -> (c_mul 2.0 (c_sin x))
(= (reduceRepeatedAddends $tree)
   (case $tree
     (((mkTree (mkNode c_add) ($first $second))
       (if (== $first $second)
           (case $first
             (((mkTree (mkNode $op) (cons $head $tail))
               (mkTree (mkNode c_mul) ((continLeafTree 2.0) $first)))
              ($leaf $tree))) $tree))
      ($other $other))))
