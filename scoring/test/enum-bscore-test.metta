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
