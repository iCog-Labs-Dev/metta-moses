;; Carry the next raw index across siblings. A knob consumes its full depth.
(: ContinBuild Type)
(: mkContinBuild (-> Atom (List Atom) Number ContinBuild))

;; Keep each numeric leaf in traversal order and reserve its full depth in the instance.
;; Classic sorts the collected knobs by specification. See continuous-knobs.md for the offset mapping.
;; $tree -- Continuous exemplar tree.
;; $path -- Path of the current subtree.
;; $start -- Next free raw index.
;; $step -- Initial step size.
;; $exp -- Step multiplier before the first reversal.
;; $depth -- Number of trits per knob.
;; Returns: The annotated tree, owners and next free index, or mkCEvalError.
(= (buildContin $tree $path $start $step $exp $depth)
   (case $tree
     (((mkTree (mkNode $value) $children)
       (if (== (get-type $value) Number)
           (if (and (== $children ()) (isFiniteNumber $value))
               (let $knob (mkCTK (mkContinSpec $value $step $exp $depth) $start)
                 (mkContinBuild (mkTree $knob ()) ((mkContinOwner (mkNodeId $path) $knob)) (+ $start $depth)))
               (mkCEvalError "InvalidConstant"))
           (case (buildContinChildren $children $path 1 $start $step $exp $depth () ())
             (((mkCEvalError $reason) (mkCEvalError $reason))
              ((mkContinBuild $built $owners $end) (mkContinBuild (mkTree (mkNode $value) $built) $owners $end))))))
      ($bad (mkCEvalError "InvalidTree")))))

;; Recurse in tree order to stop at the first child error.
;; Reverse accumulators avoid copying prefixes.
;; $children -- Remaining child trees.
;; $path -- Path of the parent node.
;; $childIndex -- One-based position of the next child.
;; $start -- Next free raw index.
;; $step -- Initial step size.
;; $exp -- Step multiplier before the first reversal.
;; $depth -- Number of trits per knob.
;; $treesRev -- Completed child trees in reverse order.
;; $ownersRev -- Collected owners in reverse order.
;; Returns: The ordered child trees, owners and next free index, or mkCEvalError.
(= (buildContinChildren $children $path $childIndex $start $step $exp $depth $treesRev $ownersRev)
   (case $children
     ((() (mkContinBuild (reverse $treesRev) (reverse $ownersRev) $start))
      ((cons $child $rest)
       (case (buildContin $child (List.concat $path ($childIndex)) $start $step $exp $depth)
         (((mkCEvalError $reason) (mkCEvalError $reason))
          ((mkContinBuild $built $owners $next)
           (buildContinChildren $rest $path (+ $childIndex 1) $next $step $exp $depth
             (cons $built $treesRev) (List.foldl cons-atom $ownersRev $owners))))))
      ($bad (mkCEvalError "InvalidTree")))))

;; The builder establishes this layout by construction. Check it once for a supplied representation.
(: ContinLayout Type)
(: mkContinLayout (-> (List ContinOwner) Number ContinLayout))

;; Check external knob ownership and slice positions before decoding any instance.
;; $rep -- A continuous representation with a tree and a compact knob map.
;; Returns: The reusable annotated tree or the first representation error.
(= (validatedContinTree $rep)
   (case $rep
     (((mkRep (mkKbMap (mkContinMp $entries)) $tree)
       (case (treeKnobs $tree () 0)
         (((mkCEvalError $reason) (mkCEvalError $reason))
          ((mkContinLayout $owners $end)
           (let $expected (pairKnobWithSpec $owners)
             (if (== $entries $expected) $tree (mkCEvalError "InvalidRawFieldMap")))))))
      ($bad (mkCEvalError "InvalidContinuousRepresentation")))))

;; Derive the expected owner from the actual tree position.
;; $tree -- Annotated subtree to inspect.
;; $path -- One-based child positions from the root.
;; $next -- Expected starting index of the next knob.
;; Returns: The owners and next free index, or a layout error.
(= (treeKnobs $tree $path $next)
   (case $tree
     (((mkTree (mkCTK $spec $start) ())
       (if (and (isContinSpecValid $spec) (isFiniteNatural $start))
           (if (== $start $next)
               (mkContinLayout ((mkContinOwner (mkNodeId $path) (mkCTK $spec $start)))
                               (+ $next (getContinDepth $spec)))
               (mkCEvalError "InvalidFieldSlices"))
           (mkCEvalError "InvalidContinSpec")))
      ((mkTree (mkNode $value) $children) (childKnobs $children $path 1 $next))
      ($bad (mkCEvalError "InvalidTree")))))

;; Recurse across siblings to stop at the first malformed subtree or child list.
;; $children -- Remaining subtrees in tree order.
;; $path -- Parent path.
;; $index -- One-based child position.
;; $next -- Expected starting index of the next knob.
;; Returns: The owners and next free index, or a layout error.
(= (childKnobs $children $path $index $next)
   (case $children
     ((() (mkContinLayout () $next))
      ((cons $child $rest)
       (case (treeKnobs $child (List.concat $path ($index)) $next)
         (((mkCEvalError $reason) (mkCEvalError $reason))
          ((mkContinLayout $owners $after)
           (case (childKnobs $rest $path (+ $index 1) $after)
             (((mkCEvalError $failure) (mkCEvalError $failure))
              ((mkContinLayout $more $end) (mkContinLayout (List.concat $owners $more) $end))))))))
      ($bad (mkCEvalError "InvalidTree")))))
