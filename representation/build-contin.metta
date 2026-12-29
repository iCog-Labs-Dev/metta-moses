;; Carry the next raw index across siblings. A knob consumes its full depth.
(: ContinBuild Type)
(: mkContinBuild (-> Atom (List ContinTreeKnob) Number ContinBuild))

;; Replace each numeric leaf with one knob in classic build_contin order.
;; Reserve its full depth in the instance.
;; $tree -- Continuous exemplar tree.
;; $start -- Next free raw index.
;; $step -- Initial step size.
;; $exp -- Step multiplier before the first reversal.
;; $depth -- Number of trits per knob.
;; Returns: The annotated tree, knobs and next free index, or mkCEvalError.
(= (buildContin $tree $start $step $exp $depth)
   (case $tree
     (((mkTree (mkNode $value) $children)
       (if (== (get-type $value) Number)
           (if (and (== $children ()) (isFiniteNumber $value))
               (let $knob (mkCTK (mkContinSpec $value $step $exp $depth) $start)
                 (mkContinBuild (mkTree $knob ()) ($knob) (+ $start $depth)))
               (mkCEvalError "InvalidConstant"))
           (case (buildContinChildren $children $start $step $exp $depth () ())
             (((mkCEvalError $reason) (mkCEvalError $reason))
              ((mkContinBuild $built $knobs $end) (mkContinBuild (mkTree (mkNode $value) $built) $knobs $end))))))
      ($bad (mkCEvalError "InvalidTree")))))

;; Recurse in tree order to stop at the first child error.
;; Reverse accumulators avoid copying prefixes.
;; $children -- Remaining child trees.
;; $start -- Next free raw index.
;; $step -- Initial step size.
;; $exp -- Step multiplier before the first reversal.
;; $depth -- Number of trits per knob.
;; $treesRev -- Completed child trees in reverse order.
;; $knobsRev -- Collected knobs in reverse order.
;; Returns: The ordered child trees, knobs and next free index, or mkCEvalError.
(= (buildContinChildren $children $start $step $exp $depth $treesRev $knobsRev)
   (case $children
     ((() (mkContinBuild (reverse $treesRev) (reverse $knobsRev) $start))
      ((cons $child $rest)
       (case (buildContin $child $start $step $exp $depth)
         (((mkCEvalError $reason) (mkCEvalError $reason))
          ((mkContinBuild $built $knobs $next)
           (buildContinChildren $rest $next $step $exp $depth
             (cons $built $treesRev) (List.foldl cons-atom $knobsRev $knobs))))))
      ($bad (mkCEvalError "InvalidTree")))))

;; The builder establishes this layout by construction. Check it once for a supplied representation.
(: ContinLayout Type)
(: mkContinLayout (-> (List ContinTreeKnob) Number ContinLayout))

;; Keep the final offset to check instance length without scanning the knobs again.
;; $rep -- A continuous representation with a tree and a compact knob map.
;; Returns: The reusable annotated tree and its raw width or the first representation error.
(= (validatedContinTree $rep)
   (case $rep
     (((mkRep (mkKbMap (mkContinMp $entries)) $tree)
       (case (treeKnobs $tree 0)
         (((mkCEvalError $reason) (mkCEvalError $reason))
          ((mkContinLayout $knobs $end)
           (let $expected (pairKnobWithSpec $knobs)
             (if (== $entries $expected) ($tree $end) (mkCEvalError "InvalidRawFieldMap")))))))
      ($bad (mkCEvalError "InvalidContinuousRepresentation")))))

;; Check the slice offset before collecting each knob in tree order.
;; $tree -- Annotated subtree to inspect.
;; $next -- Expected starting index of the next knob.
;; Returns: The knobs and next free index, or a layout error.
(= (treeKnobs $tree $next)
   (case $tree
     (((mkTree (mkCTK $spec $start) ())
       (if (and (isContinSpecValid $spec) (isFiniteNatural $start))
           (if (== $start $next)
               (mkContinLayout ((mkCTK $spec $start))
                               (+ $next (getContinDepth $spec)))
               (mkCEvalError "InvalidFieldSlices"))
           (mkCEvalError "InvalidContinSpec")))
      ((mkTree (mkNode $value) $children) (childKnobs $children $next))
      ($bad (mkCEvalError "InvalidTree")))))

;; Recurse across siblings to stop at the first malformed subtree or child list.
;; $children -- Remaining subtrees in tree order.
;; $next -- Expected starting index of the next knob.
;; Returns: The knobs and next free index, or a layout error.
(= (childKnobs $children $next)
   (case $children
     ((() (mkContinLayout () $next))
      ((cons $child $rest)
       (case (treeKnobs $child $next)
         (((mkCEvalError $reason) (mkCEvalError $reason))
          ((mkContinLayout $knobs $after)
           (case (childKnobs $rest $after)
             (((mkCEvalError $failure) (mkCEvalError $failure))
              ((mkContinLayout $more $end) (mkContinLayout (List.concat $knobs $more) $end))))))))
      ($bad (mkCEvalError "InvalidTree")))))
