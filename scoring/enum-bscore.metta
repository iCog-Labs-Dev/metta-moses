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

;; Graded Enum Scorer
;; Stores a basic enum scorer and a grading factor.
(: EnumGradedBScore Type)
(: mkEnumGradedBScore (-> EnumTableBScore Number EnumGradedBScore))

;; Start each input group at weight 1. Multiply by the grading factor
;; for each false condition, then weight the score of the selected answer.
(= (scoreTree (mkEnumGradedBScore (mkEnumTableBScore $compressed $labels) $grading) $tree $_)
   (let (mkTree (mkNode $root) $_) $tree
     (case $root
       (((mkEnum $_)
          (scoreTree (mkEnumTableBScore $compressed $labels) $tree ()))
        (cond
          (let ($_ $children) (preOrderExp $tree)
            (mkBScore
              (map-atom $compressed ($inputs $answers)
                (let $itable (mkITable (map-atom $inputs $value ($value)) $labels)
                  ;; Start each group at the first condition.
                  (gradedRowScore $children $itable $answers $grading 1.0))))))
        ($other (Error $tree "Expected an enum constant or cond"))))))

;; Score the first matching answer or the fallback.
(= (gradedRowScore () $itable $answers $grading $weight)
   (Error cond "Expected condition-answer pairs and an enum fallback"))
(= (gradedRowScore ($answer) $itable $answers $grading $weight)
   (* $weight (- (Table.answerCount $answer $answers) (List.sum (Map.values $answers)))))
(= (gradedRowScore (cons $condition (cons $answer $rest)) $itable $answers $grading $weight)
   (if (== (evalTableRow $condition $itable 0) True)
       (gradedRowScore ($answer) $itable $answers $grading $weight)
       (gradedRowScore $rest $itable $answers $grading (* $weight $grading))))

;; Divide the complexity weight by the grading factor after each branch.
(= (gradedComplexity (mkTree $_ $children) $grading)
   (let ($complexity $_ $_)
     (foldl-atom $children (0.0 1.0 True) ($total $weight $isPredicate) $child
       (if $isPredicate
           ((+ $total (* $weight (treeComplexity $child))) $weight False)
           ($total (/ $weight $grading) True)))
     $complexity))

;; Truncate the nonnegative weighted complexity to an integer.
(= (getComplexity (mkEnumGradedBScore $_ $grading) $tree)
   (floor-math (gradedComplexity $tree $grading)))
(= (bestPossibleScore (mkEnumGradedBScore $base $_)) (bestPossibleScore $base))
(= (minImprove (mkEnumGradedBScore $_ $_)) -0.05)

;; Effective Enum Scorer
;; Stores a graded enum scorer.
(: EnumEffectiveBScore Type)
(: mkEnumEffectiveBScore (-> EnumGradedBScore EnumEffectiveBScore))

;; Return one score per compressed group.
;; A matching branch marks the group done even when its answer is wrong.
;; Multiply the next weight by the grading factor after any branch with a correct prediction.
(= (scoreTree (mkEnumEffectiveBScore (mkEnumGradedBScore (mkEnumTableBScore $compressed $labels) $grading)) $tree $_)
   (let (mkTree (mkNode $root) $_) $tree
     (case $root
       (((mkEnum $_)
          (scoreTree (mkEnumTableBScore $compressed $labels) $tree ()))
        (cond
          (let* (
             (($_ $children) (preOrderExp $tree))
             ($groups
               (map-atom $compressed ($inputs $answers)
                 ((mkITable (map-atom $inputs $value ($value)) $labels) $answers False 0.0))))
            (mkBScore (effectiveScores $children $groups $grading 1.0))))
        ($other (Error $tree "Expected an enum constant or cond"))))))

;; The fallback scores groups that are still unanswered.
(= (effectiveScores () $groups $grading $weight)
   (Error cond "Expected condition-answer pairs and an enum fallback"))
(= (effectiveScores ($answer) $groups $grading $weight)
   (map-atom $groups ($_ $answers $done $score)
     (if $done
         $score
         (* $weight (- (Table.answerCount $answer $answers) (List.sum (Map.values $answers)))))))
(= (effectiveScores (cons $condition (cons $answer $rest)) $groups $grading $weight)
   (let ($updated $effective) (effectiveBranch $condition $answer $groups $weight)
     (effectiveScores $rest $updated $grading (if $effective (* $weight $grading) $weight))))

;; Score one branch across unanswered groups and record whether it got any answer right.
(= (effectiveBranch $condition $answer $groups $weight)
   (foldl-atom (reverse $groups) (() False) ($updated $effective) ($itable $answers $done $score)
     (if $done
         ((cons ($itable $answers $done $score) $updated) $effective)
         (if (== (evalTableRow $condition $itable 0) True)
             (let* (
                ($correct (Table.answerCount $answer $answers))
                ($newScore (* $weight (- $correct (List.sum (Map.values $answers))))))
               ((cons ($itable $answers True $newScore) $updated) (or $effective (> $correct 0))))
             ((cons ($itable $answers False $score) $updated) $effective)))))

(= (getComplexity (mkEnumEffectiveBScore $base) $tree) (getComplexity $base $tree))
(= (bestPossibleScore (mkEnumEffectiveBScore $base)) (bestPossibleScore $base))
(= (minImprove (mkEnumEffectiveBScore $base)) (minImprove $base))
