;; Basic Enum Scorer
;; Stores compressed input groups and input column labels.
(: EnumTableBScore Type)
(: mkEnumTableBScore (-> Expression Expression EnumTableBScore))

;; Evaluate the candidate once per input group.
;; Each score is the count for the predicted label minus the group size.
(= (scoreTree (mkEnumTableBScore $compressed $labels) $tree $_)
   (let $exp (preOrderExp $tree)
     (mkBScore
       (map-atom $compressed ($inputs $answers)
         (let $itable (mkITable (map-atom $inputs $value ($value)) $labels)
           (enumTableRowScore $exp $itable $answers))))))

;; scores a group
(= (enumTableRowScore $exp $itable $answers)
   (let $prediction (evalTableRow $exp $itable 0)
     (- (Table.answerCount $prediction $answers)
        (List.sum (Map.values $answers)))))

;; Conflicting answers for identical inputs prevent a perfect zero score.
(= (bestPossibleScore (mkEnumTableBScore $compressed $labels))
   (mkBScore
     (map-atom $compressed ($_ $answers)
       (let* (
          ($counts (Map.values $answers))
          ($most (List.foldl max 0 $counts)))
         (- $most (List.sum $counts))))))

(= (getComplexity (mkEnumTableBScore $_ $_) $tree) (treeComplexity $tree))
(= (minImprove (mkEnumTableBScore $_ $_)) 0.5)

;; Filter Enum Scorer
;; Stores a basic enum scorer and a penalty multiplier.
(: EnumFilterBScore Type)
(: mkEnumFilterBScore (-> EnumTableBScore Number EnumFilterBScore))

;; Start with the basic score for each input group.
;; When the first condition matches and its answer misses any observation,
;; subtract the penalty multiplier times the group size.
(= (scoreTree (mkEnumFilterBScore (mkEnumTableBScore $compressed $labels) $punish) $tree $_)
   (let (mkTree (mkNode $root) $children) $tree
     (case $root
       (((mkEnum $_)
          (scoreTree (mkEnumTableBScore $compressed $labels) $tree ()))
        (cond
          (let* (
             ((cons $predicate (cons (mkTree (mkNode $answer) $_) $_)) $children)
             ($exp (preOrderExp $tree))
             ($condition (preOrderExp $predicate)))
            (mkBScore
              (map-atom $compressed ($inputs $answers)
                (let* (
                   ($itable (mkITable (map-atom $inputs $value ($value)) $labels))
                   ($score (enumTableRowScore $exp $itable $answers))
                   ($total (List.sum (Map.values $answers)))
                   ($matches (evalTableRow $condition $itable 0)))
                  (if (and (== $matches True)
                           (!= $total (Table.answerCount $answer $answers)))
                      (- $score (* $punish $total))
                      $score))))))
        ($other (Error $tree "Expected an enum constant or cond"))))))

(= (bestPossibleScore (mkEnumFilterBScore $base $punish))
   (bestPossibleScore $base))

(= (getComplexity (mkEnumFilterBScore $base $_) $tree) (getComplexity $base $tree))
(= (minImprove (mkEnumFilterBScore $base $_)) (minImprove $base))
