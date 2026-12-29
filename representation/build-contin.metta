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
