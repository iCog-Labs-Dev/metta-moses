!(import! &self ../../parameters/registry)
!(import! &self ../../parameters/defaults)
!(import! &self ../../scoring/cacheSpace)
!(import! &self ../../utilities/general-helpers)
!(import! &self ../../utilities/list-methods)
!(import! &self ../knob-representation)
!(import! &self ../../scoring/contin-ops)
!(import! &self ../contin-spec)
!(import! &self ../contin-stepper)
!(import! &self ../add-logical-knobs)
!(import! &self ../build-contin)
!(import! &self ../build-knobs)
!(import! &self ../representation)
!(import! &self ../create-representation)
!(import! &self ../instance)
!(import! &self ../candidate)
!(import! &self ./contin-stepper-reference)

;; Use the shared constructor with the test's search settings, then restore the defaults.
(= (testContinRep $tree)
   (representation contin $tree (x) True ()))

(= (testContinRep $tree $step $exp $depth)
   (let* (($oldStep (param continStepSize))
          ($oldExp (param continExpansion))
          ($oldDepth (param continDepth))
          ($_s (set-param continStepSize $step))
          ($_e (set-param continExpansion $exp))
          ($_d (set-param continDepth $depth))
          ($rep (testContinRep $tree))
          ($_rs (set-param continStepSize $oldStep))
          ($_re (set-param continExpansion $oldExp))
          ($_rd (set-param continDepth $oldDepth)))
     $rep))

;; Build a constant or feature leaf for the test trees.
(= (leaf $x) (mkTree (mkNode $x) ()))
;; Build an operator node with its children in evaluation order.
(= (node $op $children) (mkTree (mkNode $op) $children))
;; Use 2x + 1 to test a nested coefficient and a separate bias.
(= (affine) (node c_add ((node c_mul ((leaf 2.0) (leaf x))) (leaf 1.0))))
;; Reserve two trits for each constant in the affine tree.
(= (rep2) (testContinRep (affine) 1.0 2.0 2))
!(assertEqual (getContin (defaultContinSpec 0.0) (2 1 2 0 0)) (mkCEvalOk 0.75))
!(assertEqual (getContin (defaultContinSpec 0.0) (1 2 2 0 0)) (mkCEvalOk -0.25))
!(assertEqual (getContin (defaultContinSpec 0.0) (2 2 2 2 2)) (mkCEvalOk 31.0))
!(assertEqual (getContin (defaultContinSpec 0.0) (2 0 1 2 1)) (mkCEvalOk 1.0))
;; Place constants around a nested product to check where each sibling starts reading.
(= (cursorRep)
   (testContinRep
     (node c_add ((leaf 10.0) (node c_mul ((leaf 20.0) (leaf 30.0))) (leaf 40.0)))
     1.0 2.0 1))
!(assertEqual (getCandidate (cursorRep) (mkInst (2 1 0 2)))
              (node c_add ((leaf 11.0) (node c_mul ((leaf 19.0) (leaf 30.0))) (leaf 41.0))))
!(assertEqual (getContin (defaultContinSpec 0.0) (0 0 0 0 3)) (mkCEvalError "InvalidTrit"))
!(assertEqual (canonicalizeContin (defaultContinSpec 0.0) (2 0 1 2 1)) (2 0 0 0 0))
!(assertEqual (getCandidate (rep2) (mkInst (0 0 0 0))) (affine))
!(assertEqual (getCandidate (mkTree (mkCTK (mkContinSpec 1.0 1.0 2.0 2) 2) ()) (mkInst (0 0 2 0)))
              (leaf 2.0))

;; Prefix every shorter vector with the same trit.
(= (prependTrit $t $rows)
   (case $rows ((() ()) ((cons $row $rest) (cons (cons $t $row) (prependTrit $t $rest))))))
;; Enumerate every raw vector of the requested depth, including inactive tails.
(= (allTritVectors $depth)
   (if (== $depth 0) (())
       (let $tails (allTritVectors (- $depth 1))
         (List.concat (prependTrit 0 $tails) (List.concat (prependTrit 1 $tails) (prependTrit 2 $tails))))))
;; Compare every decoded value with the independent stepper for this specification.
(= (allStepperParity $rows $spec)
   (case $rows
     ((() True)
      ((cons $row $rest)
       (if (== (getContin $spec $row)
               (mkCEvalOk (decodeTritList (getContinMean $spec) (getContinStepSize $spec) True True (getContinExpansion $spec) $row)))
           (allStepperParity $rest $spec) False)))))
;; Check that canonicalization preserves the decoded value and leaves canonical slices unchanged.
(= (allCanonicalParity $rows $spec)
   (case $rows
     ((() True)
      ((cons $row $rest)
       (let $canonical (canonicalizeContin $spec $row)
         (if (and (== $canonical (canonicalizeContin $spec $canonical))
                  (== (getContin $spec $row) (getContin $spec $canonical)))
             (allCanonicalParity $rest $spec) False))))))
!(assertEqual (List.checkedLength (allTritVectors 5)) 243)
!(assertEqual (allStepperParity (allTritVectors 5) (defaultContinSpec 0.0)) True)
!(assertEqual (allStepperParity (allTritVectors 5) (mkContinSpec 17.5 0.5 2.0 5)) True)
!(assertEqual (allStepperParity (allTritVectors 5) (mkContinSpec -4.0 1.0 1.0 5)) True)
!(assertEqual (allStepperParity (allTritVectors 5) (mkContinSpec 0.0 1.0 3.0 5)) True)
!(assertEqual (allStepperParity (allTritVectors 5) (mkContinSpec 0.0 1.0 0.5 5)) True)
!(assertEqual (allCanonicalParity (allTritVectors 5) (defaultContinSpec 0.0)) True)
!(assertEqual (getContin (mkContinSpec 0.0 1e308 2.0 1) (2)) (mkCEvalOk 1e308))
!(assertEqual (getContin (mkContinSpec 0.0 1e308 2.0 2) (2 0)) (mkCEvalOk 1e308))
!(assertEqual (getContin (mkContinSpec 0.0 1e308 2.0 2) (2 2)) (mkCEvalError "NonFinite"))
!(assertEqual (getContin (defaultContinSpec 3) (0 0 0 0 0)) (mkCEvalOk 3.0))
!(assertEqual (getContin (defaultContinSpec 0) (2 1)) (mkCEvalError "InvalidSliceLength"))
!(assertEqual (getContin (defaultContinSpec 0) (0 0 0 0 0 0)) (mkCEvalError "InvalidSliceLength"))
!(assertEqual (getContin (defaultContinSpec 0) badList) (mkCEvalError "InvalidSliceLength"))
!(assertEqual (getContin (defaultContinSpec 0) (0 0 0 0 -1)) (mkCEvalError "InvalidTrit"))
!(assertEqual (getContin (defaultContinSpec 0) (0 0 0 0 1.0)) (mkCEvalError "InvalidTrit"))
!(assertEqual (getContin (defaultContinSpec 0) (0 0 0 0 True)) (mkCEvalError "InvalidTrit"))
!(assertEqual (getContin (mkContinSpec 0 0 2 5) (0 0 0 0 0)) (mkCEvalError "InvalidContinSpec"))
!(assertEqual (getContin (mkContinSpec 0 1 0 5) (0 0 0 0 0)) (mkCEvalError "InvalidContinSpec"))
!(assertEqual (getContin (mkContinSpec 0 1 2 0) ()) (mkCEvalError "InvalidContinSpec"))
!(assertEqual (getContin (mkContinSpec 0 1 2 2.5) (0 0)) (mkCEvalError "InvalidContinSpec"))
!(assertEqual (isContinSpecValid (mkContinSpec (py-call (builtins.float "nan")) 1 2 5)) False)
!(assertEqual (isContinSpecValid (mkContinSpec 0 (py-call (builtins.float "inf")) 2 5)) False)
!(assertEqual (isContinSpecValid (mkContinSpec 0 1 (py-call (builtins.float "inf")) 5)) False)
!(assertEqual (isContinSpecValid malformed) False)
!(assertEqual (canonicalizeContin (defaultContinSpec 0) (0 0 0 0 4)) (mkCEvalError "InvalidTrit"))

;; Validate raw widths and the annotated tree without expanding the knob map.
(= (rawWidth $rep) (let ($tree $width) (validatedContinTree $rep) $width))
!(assertEqual (rawWidth (rep2)) 4)
!(assertEqual (rawWidth (testContinRep (affine))) 10)
!(assertEqual (rawWidth (testContinRep (leaf x))) 0)
!(assertEqual (getRepTree (rep2))
    (node c_add ((node c_mul ((mkTree (mkCTK (mkContinSpec 2.0 1.0 2.0 2) 0) ()) (leaf x)))
                 (mkTree (mkCTK (mkContinSpec 1.0 1.0 2.0 2) 2) ()))))
!(assertEqual (testContinRep malformed 1 2 2) (mkCEvalError "InvalidTree"))
!(assertEqual (testContinRep (leaf 1) -1 2 2) (mkCEvalError "InvalidContinSpec"))
!(assertEqual (testContinRep (leaf (py-call (builtins.float "inf"))) 1 2 2) (mkCEvalError "InvalidConstant"))
!(assertEqual (testContinRep (node 2 ((leaf x))) 1 2 2) (mkCEvalError "InvalidConstant"))
!(assertEqual (getCandidate (testContinRep (leaf x)) (mkInst ())) (leaf x))
;; Combine depths one and three to test the boundary between unequal slices.
(= (heteroRep)
   (mkRep (mkKbMap (mkContinMp
       (((mkContinSpec 10.0 2.0 1.0 1) (mkContinOwner (mkNodeId (1)) (mkCTK (mkContinSpec 10.0 2.0 1.0 1) 0)))
        ((mkContinSpec -2.0 1.0 2.0 3) (mkContinOwner (mkNodeId (2)) (mkCTK (mkContinSpec -2.0 1.0 2.0 3) 1))))))
     (node c_add ((mkTree (mkCTK (mkContinSpec 10.0 2.0 1.0 1) 0) ())
                  (mkTree (mkCTK (mkContinSpec -2.0 1.0 2.0 3) 1) ())))))
!(assertEqual (rawWidth (heteroRep)) 4)
!(assertEqual (getCandidate (heteroRep) (mkInst (2 1 2 2)))
              (node c_add ((leaf 12.0) (leaf -2.25))))

;; Change only the map so the original tree can expose mismatched entries.
(= (replaceKnobs (mkRep $map $tree) $entries) (mkRep (mkKbMap (mkContinMp $entries)) $tree))
;; Extract the ordered entries for map layout and validation tests.
(= (repKnobs (mkRep (mkKbMap (mkContinMp $entries)) $tree)) $entries)
;; Keep the first knob and its index but give it an incorrect owner.
(= (bogusEntry) ((mkContinSpec 2.0 1.0 2.0 2) (mkContinOwner bogus (mkCTK (mkContinSpec 2.0 1.0 2.0 2) 0))))
!(assertEqual (validatedContinTree (replaceKnobs (rep2) ())) (mkCEvalError "InvalidRawFieldMap"))
!(assertEqual (validatedContinTree (replaceKnobs (rep2) (List.concat (repKnobs (rep2)) ((bogusEntry))))) (mkCEvalError "InvalidRawFieldMap"))
!(assertEqual (validatedContinTree (replaceKnobs (rep2) ((bogusEntry) (index-atom (repKnobs (rep2)) 1)))) (mkCEvalError "InvalidRawFieldMap"))
!(assertEqual (validatedContinTree (mkRep (mkKbMap (mkContinMp ())) (mkTree (mkCTK (defaultContinSpec 0) 1) ()))) (mkCEvalError "InvalidFieldSlices"))
!(assertEqual (validatedContinTree (mkRep (mkKbMap (mkContinMp ())) (mkTree (mkCTK (defaultContinSpec 0) -1) ()))) (mkCEvalError "InvalidContinSpec"))
!(assertEqual (validatedContinTree (mkRep (mkKbMap (mkContinMp ())) (mkTree (mkCTK (defaultContinSpec 0) 0) ((leaf x))))) (mkCEvalError "InvalidTree"))
!(assertEqual (validatedContinTree (mkRep (mkKbMap (mkContinMp ()))
                (node c_add ((mkTree (mkCTK (mkContinSpec 0 1 2 1) 0) ()) (mkTree (mkCTK (mkContinSpec 0 1 2 1) 0) ())))))
              (mkCEvalError "InvalidFieldSlices"))
!(assertEqual (getCandidate (rep2) (mkInst (0 0 0))) (mkCEvalError "InvalidInstance"))
!(assertEqual (getCandidate (rep2) (mkInst (0 0 0 0 0))) (mkCEvalError "InvalidInstance"))
!(assertEqual (getCandidate (rep2) (mkInst (0 3 0 0))) (mkCEvalError "InvalidInstance"))
!(assertEqual (getCandidate (rep2) (mkInst (0 1.0 0 0))) (mkCEvalError "InvalidInstance"))
!(assertEqual (getCandidate (rep2) (mkInst (0 True 0 0))) (mkCEvalError "InvalidInstance"))
!(assertEqual (getCandidate (rep2) malformed) (mkCEvalError "InvalidInstance"))
!(assertEqual (getCandidate (rep2) (mkInst (0 0 9 0))) (mkCEvalError "InvalidInstance"))
!(assertEqual (getCandidate (testContinRep (leaf 0) 1e308 2 2) (mkInst (2 2))) (mkCEvalError "NonFinite"))

;; Stop must ignore the rest of its own slice without shifting the next knob.
(= (canonicalPair $values)
   (let* ((($first $second) (List.splitAt 2 $values))
          ($spec (mkContinSpec 0 1 2 2)))
     (mkInst (List.concat (canonicalizeContin $spec $first) (canonicalizeContin $spec $second)))))

!(assertEqual (canonicalPair (0 2 2 1)) (mkInst (0 0 2 1)))
!(assertEqual (size-atom (unique-atom (List.map canonicalPair (allTritVectors 4)))) 49)
!(assertEqual
   (foldl-atom (allTritVectors 4) True $ok $values
     (and $ok (== (getCandidate (rep2) (mkInst $values)) (getCandidate (rep2) (canonicalPair $values)))))
   True)

;; Two constants occupy two map entries and four raw coordinates.
!(assertEqual (repKnobs (rep2))
   (((mkContinSpec 2.0 1.0 2.0 2) (mkContinOwner (mkNodeId (1 1)) (mkCTK (mkContinSpec 2.0 1.0 2.0 2) 0)))
    ((mkContinSpec 1.0 1.0 2.0 2) (mkContinOwner (mkNodeId (2)) (mkCTK (mkContinSpec 1.0 1.0 2.0 2) 2)))))
!(assertEqual (getContin (mkInst (0 0 2 0)) (mkContinSpec 1.0 1.0 2.0 2) 2) (mkCEvalOk 2.0))
;; A knob reads only its own slice. A standalone slice must match the depth exactly.
!(assertEqual (getContin (mkInst (2 0 1)) (mkContinSpec 1 1 2 2) 0) (mkCEvalOk 2.0))
!(assertEqual (getContin (mkContinSpec 1 1 2 2) (2 0 1)) (mkCEvalError "InvalidSliceLength"))
;; Reject invalid specifications before reading the depth or reporting a missing map entry.
!(assertEqual (getContin (mkInst (0)) malformed 0) (mkCEvalError "InvalidContinSpec"))
!(assertEqual (getCandidate (mkRep (mkKbMap (mkContinMp ())) (mkTree (mkCTK (mkContinSpec 1 1 2 -1) 0) ()))
                            (mkInst (0)))
              (mkCEvalError "InvalidContinSpec"))
!(assertEqual (getCandidate (rep2) continTest (mkInst (0 0 0 0))) (affine))
!(assertEqual (getCandidate (rep2) continTest (mkInst (0 0 0 0))) (affine))
!(assertEqual (getCandidate (rep2) badTest (mkInst (0 0 9 0))) (mkCEvalError "InvalidInstance"))
!(assertEqual (collapse (match &treeSpace (badTest $inst $tree) $tree)) ())
!(assertEqual
   (let* (($previous (param continDepth))
          ($_set (set-param continDepth 2))
          ($reps (createRepresentation contin 2 (affine) (mkITable () (x target)) None False () None ()))
          ($_restore (set-param continDepth $previous)))
     $reps)
   ((rep2) (rep2)))

!(assertEqual (getCandidate (replaceKnobs (rep2) (reverse (repKnobs (rep2)))) (mkInst (0 0 0 0)))
              (mkCEvalError "InvalidRawFieldMap"))
!(assertEqual (getCandidate (rep2) (mkInst (0 0 0))) (mkCEvalError "InvalidInstance"))
!(assertEqual (getCandidate (rep2) (mkInst (0 0 0 0 0))) (mkCEvalError "InvalidInstance"))
!(assertEqual (getCandidate (rep2) (mkInst (0 9 0 0))) (mkCEvalError "InvalidInstance"))

!(assertEqual (getCandidate (rep2) (mkInst (0 1.0 0 0))) (mkCEvalError "InvalidInstance"))
!(assertEqual (getCandidate (rep2) (mkInst (0 True 0 0))) (mkCEvalError "InvalidInstance"))
!(assertEqual (getCandidate (rep2) malformed) (mkCEvalError "InvalidInstance"))
!(assertEqual (getContin (mkInst malformed) (defaultContinSpec 0) 0) (mkCEvalError "InvalidInstance"))

;; Equal constants share a specification but consume separate slices.
!(assertEqual
   (getCandidate (testContinRep (node c_add ((leaf 3.0) (leaf 3.0))) 1.0 2.0 1) (mkInst (1 2)))
   (node c_add ((leaf 2.0) (leaf 4.0))))

;; Reject malformed representations before reading any instance trits.
!(assertEqual (getCandidate (replaceKnobs (rep2) ((index-atom (repKnobs (rep2)) 0)))
                            (mkInst (9 0 0 0)))
              (mkCEvalError "InvalidRawFieldMap"))
!(assertEqual (getCandidate (replaceKnobs (rep2) ((bogusEntry) (index-atom (repKnobs (rep2)) 1)))
                            (mkInst (0 0 0 0)))
              (mkCEvalError "InvalidRawFieldMap"))
!(assertEqual (getCandidate (mkRep (mkKbMap (mkContinMp ())) (mkTree (mkCTK (defaultContinSpec 0) 1) ()))
                            (mkInst (0)))
              (mkCEvalError "InvalidFieldSlices"))

;; Reuse one checked tree. Stop skips the rest of a slice but still reserves its full depth.
!(assertEqual
  (let $tree (validatedContinTree (rep2))
    (map-atom ((0 2 2 0) (0 0 0 0) (0 9 0 0) (0 0 0) (0 0 0 0 0)) $values
      (getContinCandidate $tree (mkInst $values))))
  ((node c_add ((node c_mul ((leaf 2.0) (leaf x))) (leaf 2.0)))
   (affine) (mkCEvalError "InvalidInstance") (mkCEvalError "InvalidInstance") (mkCEvalError "InvalidInstance")))

;; One indexed knob yields one solution even when the first trit belongs to another knob.
!(assertEqual (collapse (getCandidateHelper (mkInst (0 2)) (mkTree (mkCTK (mkContinSpec 1.0 1.0 2.0 1) 1) ())))
              ((leaf 2.0)))
;; A malformed child must fail the complete candidate.
!(assertEqual (getCandidate (rep2) (mkInst (0 0 0 9))) (mkCEvalError "InvalidInstance"))
;; A constant needs no input labels.
!(assertEqual (createRepresentation contin 1 (leaf 1) (mkITable ((1)) (target)) None False () None ())
              ((testContinRep (leaf 1))))
