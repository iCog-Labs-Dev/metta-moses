!(import! &self ../../moses-imports)

(= (constantTable)
   (mkITable ((False True) (False True)) (A Out)))

(= (constantTreePredictions $tree)
   (evalSubtree (preOrderExp $tree) (constantTable) 2))

(= (reconstructedConstant $tree)
   (let* (
      ($_ (resetState &knobCount))
      (($repTree $dscMp) (buildKnobs $tree () (A) True ()))
      ($defaults (createInitialInstance $dscMp))
      ($rep (mkRep (mkKbMap (mkDscMp $dscMp)) $repTree))
      ($_ (clearSpace &treeSpace))
      ($_ (resetSubtreeCache))
      ($candidate (getCandidate $rep (mkDemeId "boolean-constant") (mkInst $defaults)))
    )
    $candidate))

;; Canonical constants retain their outputs.
!(assertEqual (constantTreePredictions (logicalCanonize (mkTree (mkNode True) ()))) (True True))
!(assertEqual (constantTreePredictions (logicalCanonize (mkTree (mkNode False) ()))) (False False))
!(assertEqual (constantTreePredictions (logicalCanonize (mkTree (mkNode true) ()))) (True True))
!(assertEqual (constantTreePredictions (logicalCanonize (mkTree (mkNode false) ()))) (False False))

;; Fix the random seed for repeatable true-seed knobs.
!(py-call (random.seed 0))
!(assertEqual (constantTreePredictions (reconstructedConstant (mkTree (mkNode True) ()))) (True True))
!(assertEqual (constantTreePredictions (reconstructedConstant (mkTree (mkNode False) ()))) (False False))
!(assertEqual (constantTreePredictions (reconstructedConstant (mkTree (mkNode true) ()))) (True True))
!(assertEqual (constantTreePredictions (reconstructedConstant (mkTree (mkNode false) ()))) (False False))

;; The table has both output values. Empty AND keeps its existing special score.
!(assertEqual (scoreTree (constantTable) (reconstructedConstant (mkTree (mkNode True) ())) &bscoreCache) (mkBScore (-1 -1)))
!(assertEqual (scoreTree (constantTable) (reconstructedConstant (mkTree (mkNode False) ())) &bscoreCache) (mkBScore (0 -1)))

;; Keep the public true seed's existing canonical form.
!(assertEqual (logicalCanonize (mkTree (mkNode true) ())) (mkTree (mkNode OR) ((mkTree (mkNode AND) ()))))
