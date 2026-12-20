;; Carry the next raw index across siblings. A knob consumes its full depth.
(: ContinBuild Type)
(: mkContinBuild (-> Atom (List Atom) Number ContinBuild))

;; Replace each numeric leaf with one knob in classic build_contin order.
;; Record its tree path and reserve its full depth in the instance.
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
