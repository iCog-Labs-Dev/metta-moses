!(import! &self ../../moses-imports)

;; Classic tests/moses/scoring/enum.ctable, with the target moved to the last column.
(= (classicEnumScorer)
   (mkEnumTableBScore
     (cTable
       ((True True (mkEnum "high") (mkEnum "low") (mkEnum "high"))
        (False True (mkEnum "mid") (mkEnum "high") (mkEnum "mid"))
        (True True (mkEnum "mid") (mkEnum "high") (mkEnum "low"))
        (False False (mkEnum "high") (mkEnum "low") (mkEnum "high")))
       (f1 f2 f3 f4 target) row< tableValue<)
     (f1 f2 f3 f4)))

;; Classic enum_bscoreUTest: cond(or(f1, f2), f3, f4).
(= (classicEnumTree)
   (mkTree (mkNode cond)
     ((mkTree (mkNode OR)
        ((mkTree (mkNode f1) ()) (mkTree (mkNode f2) ())))
      (mkTree (mkNode f3) ())
      (mkTree (mkNode f4) ()))))

!(assertEqual
  (scoreTree (classicEnumScorer) (classicEnumTree) &bscoreCache)
  (mkBScore (0 -1 0 -1)))
!(assertEqual
  (scoreTree (classicEnumScorer) (mkTree (mkNode (mkEnum "high")) ()) &bscoreCache)
  (mkBScore (0 -1 -1 0)))

;; Input 1 has red twice and blue once; input 2 has blue once.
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

;; The numeric rule reaches the best possible score for both groups.
!(assertEqual (bestPossibleScore (noisyEnumScorer)) (mkBScore (-1 0)))
!(assertEqual
  (collapse (scoreTree (noisyEnumScorer) (noisyEnumTree) &bscoreCache))
  ((mkBScore (-1 0))))
