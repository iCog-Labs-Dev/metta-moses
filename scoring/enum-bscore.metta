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
