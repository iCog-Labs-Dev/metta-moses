!(import! &self ../../moses-imports)

;; Four distinct input groups with the target column last.
(= (classicEnumScorer)
   (mkEnumTableBScore
     (cTable
       ((True True (mkEnum "high") (mkEnum "low") (mkEnum "high"))
        (False True (mkEnum "mid") (mkEnum "high") (mkEnum "mid"))
        (True True (mkEnum "mid") (mkEnum "high") (mkEnum "low"))
        (False False (mkEnum "high") (mkEnum "low") (mkEnum "high")))
       (f1 f2 f3 f4 target) row< tableValue<)
     (f1 f2 f3 f4)))

;; Predict the value in f3 when f1 or f2 is true. Otherwise, use f4.
(= (classicEnumTree)
   (mkTree (mkNode cond)
     ((mkTree (mkNode OR)
        ((mkTree (mkNode f1) ()) (mkTree (mkNode f2) ())))
      (mkTree (mkNode f3) ())
      (mkTree (mkNode f4) ()))))

;; The conditional gets the first and third groups right.
!(assertEqual
  (scoreTree (classicEnumScorer) (classicEnumTree) &bscoreCache)
  (mkBScore (0 -1 0 -1)))
;; Predicting high gets the first and fourth groups right.
!(assertEqual
  (scoreTree (classicEnumScorer) (mkTree (mkNode (mkEnum "high")) ()) &bscoreCache)
  (mkBScore (0 -1 -1 0)))

;; At x = 1, red occurs twice and blue once. At x = 2, blue occurs once.
(= (noisyEnumScorer)
   (mkEnumTableBScore
     (cTable
       ((1 (mkEnum "red")) (1 (mkEnum "blue"))
        (1 (mkEnum "red")) (2 (mkEnum "blue")))
       (x target) row< tableValue<)
     (x)))

;; Predict red when x < 1.5. Otherwise, predict blue.
(= (noisyEnumTree)
   (buildTree
     (quote (cond (greater_than_zero (plus 1.5 (times -1 x)))
                  (mkEnum "red") (mkEnum "blue")))))

;; Conflicting labels leave one unavoidable error at x = 1.
!(assertEqual (bestPossibleScore (noisyEnumScorer)) (mkBScore (-1 0)))
;; The numeric rule reaches that score and returns exactly one result.
!(assertEqual
  (collapse (scoreTree (noisyEnumScorer) (noisyEnumTree) &bscoreCache))
  ((mkBScore (-1 0))))

;; Use four inputs to exercise the first branch, a later branch, and the fallback.
(= (filterEnumScorer $punish)
   (mkEnumFilterBScore
     (mkEnumTableBScore
       (cTable
         ((4 (mkEnum "blue")) (2 (mkEnum "red"))
          (0 (mkEnum "green")) (5 (mkEnum "red")))
         (x target) row< tableValue<)
       (x))
     $punish))

(= (filterEnumTree)
   (buildTree
     (quote (cond (greater_than_zero (plus x -3)) (mkEnum "red")
                  (greater_than_zero (plus x -1)) (mkEnum "blue")
                  (mkEnum "green")))))

;; The error at x = 4 gets the extra penalty.
!(assertEqual
  (scoreTree (filterEnumScorer 1.0) (filterEnumTree) &bscoreCache)
  (mkBScore (0 -1 -2.0 0)))

;; One wrong label at x = 1 triggers a penalty for all three observations.
!(assertEqual
  (scoreTree (mkEnumFilterBScore (noisyEnumScorer) 1.0) (noisyEnumTree) &bscoreCache)
  (mkBScore (-4.0 0)))

;; The penalty lookup uses the first answer node f3 itself.
!(assertEqual
  (scoreTree (mkEnumFilterBScore (classicEnumScorer) 1.0) (classicEnumTree) &bscoreCache)
  (mkBScore (-1.0 -2.0 -1.0 -1)))

;; Use three input groups that reach the first branch, second branch, and fallback.
(= (gradedEnumScorer $grading)
   (mkEnumGradedBScore
     (mkEnumTableBScore
       (cTable
         ((True False True (mkEnum "red"))
          (True False True (mkEnum "red"))
          (True False True (mkEnum "blue"))
          (False False False (mkEnum "blue"))
          (True True False (mkEnum "blue")))
         (A B C target) row< tableValue<)
       (A B C))
     $grading))

;; Predict blue for AND(A, B), then red for C, with green as the fallback.
(= (gradedEnumTree)
   (buildTree (quote (cond (AND A B) (mkEnum "blue") C (mkEnum "red") (mkEnum "green")))))

;; One error in the second branch and fallback gives -0.9 and -0.81.
!(assertEqual
  (collapse (scoreTree (gradedEnumScorer 0.9) (gradedEnumTree) &bscoreCache))
  ((mkBScore (0.0 -0.9 -0.81))))

;; After one group reaches the fallback, the next starts at the first condition.
!(assertEqual
  (scoreTree
    (mkEnumGradedBScore
      (mkEnumTableBScore
        (cTable ((0.0 (mkEnum "blue")) (1.0 (mkEnum "red"))) (x target) row< tableValue<)
        (x))
      0.9)
    (buildTree (quote (cond (greater_than_zero x) (mkEnum "red") (mkEnum "blue"))))
    &bscoreCache)
  (mkBScore (0.0 0.0)))

;; The scorer reports a relative improvement threshold of 5%.
!(assertEqual (minImprove (gradedEnumScorer 0.9)) -0.05)

;; Weighted predicate costs give integer complexity 3.
;; With ratio 2, the penalty is 1.5 and the final score is -3.21.
!(assertEqual
  (getCscore (gradedEnumScorer 0.9) (gradedEnumTree) 2.0 &bscoreCache)
  (mkCscore -1.71 3 1.5 0.0 -3.21))

;; Use five input groups to check when a branch changes the grading weight.
(= (effectiveEnumScorer $grading)
   (mkEnumEffectiveBScore
     (mkEnumGradedBScore
       (mkEnumTableBScore
         (cTable
           ((1 (mkEnum "red")) (2 (mkEnum "red")) (3 (mkEnum "blue"))
            (4 (mkEnum "green")) (5 (mkEnum "red")))
           (x target) row< tableValue<)
         (x))
       $grading)))

(= (effectiveEnumTree)
   (buildTree
     (quote (cond (greater_than_zero (times -1 x)) (mkEnum "yellow")
                  (greater_than_zero (plus 2.5 (times -1 x))) (mkEnum "red")
                  (greater_than_zero (plus 4.5 (times -1 x))) (mkEnum "green")
                  (mkEnum "blue")))))

;; The first branch matches nothing. The two successful branches lower the weight once each.
!(assertEqual
  (collapse (scoreTree (effectiveEnumScorer 0.9) (effectiveEnumTree) &bscoreCache))
  ((mkBScore (0.0 0.0 -0.9 0.0 -0.81))))

;; Weighted complexity truncates to 9. At ratio 2, the penalty is 4.5.
!(assertEqual
  (getCscore (effectiveEnumScorer 0.9) (effectiveEnumTree) 2.0 &bscoreCache)
  (mkCscore -1.71 9 4.5 0.0 -6.21))

;; A branch with only wrong predictions leaves the next weight at 1.
!(assertEqual
  (scoreTree (effectiveEnumScorer 0.9)
    (buildTree (quote (cond (greater_than_zero (plus 2.5 (times -1 x))) (mkEnum "yellow")
                           (greater_than_zero (plus 4.5 (times -1 x))) (mkEnum "green")
                           (mkEnum "blue"))))
    &bscoreCache)
  (mkBScore (-1.0 -1.0 -1.0 0.0 -0.9)))

;; A partly correct group lowers the fallback weight to 0.9.
!(assertEqual
  (scoreTree (mkEnumEffectiveBScore (mkEnumGradedBScore (noisyEnumScorer) 0.9))
    (buildTree (quote (cond (greater_than_zero (plus 1.5 (times -1 x)))
                           (mkEnum "red") (mkEnum "green"))))
    &bscoreCache)
  (mkBScore (-1.0 -0.9)))

;; A fallback-only candidate scores all five groups at weight 1.
!(assertEqual
  (scoreTree (effectiveEnumScorer 0.9)
    (buildTree (quote (cond (mkEnum "red")))) &bscoreCache)
  (mkBScore (0.0 0.0 -1.0 -1.0 0.0)))
