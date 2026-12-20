;; Candidate reconstruction: builds the program tree for one instance of a
;; representation (getCandidate and its helpers).
;;
;; These functions are in their own file, apart from the representation
;; constructor, because of the import order. hill-climbing-helpers calls them,
;; and the representation constructor calls featureSelector, whose hc selector
;; calls hillClimbing. So moses.metta loads this file before the optimizer and
;; representation.metta after it.

;; Helper function to extract tree from representation
(= (getRepTree (mkRep $knobMapObj $tree)) $tree)

;; Extract the root operator that selects the discrete candidate reducer.
(= (candidateRootSymbol $tree)
   (let $rootValue (getNodeValue $tree)
      (if (== (get-metatype $rootValue) Expression)
          (car-atom (cdr-atom $rootValue))
          $rootValue)))

;; Apply the action or Boolean reducer to a discrete candidate.
(= (finalizeCandidateTree $rootSymbol $candidate)
   (if (isActionOperator $rootSymbol)
       (cleanActionTree $candidate)
       (cleanTree $candidate)))

;; Cache only successful candidates. Continuous trees bypass logical cleanup.
;; $rep -- Representation to instantiate.
;; $id -- Identifier used for the cache lookup.
;; $inst -- Instance containing the knob settings.
;; Returns: The candidate tree or mkCEvalError.
(= (getCandidate $rep $id $inst)
   (case (match &treeSpace ($id $inst $tree) $tree)
     (($tree $tree)
      (Empty
       (let $built (getCandidate $rep $inst)
         (unify $built (mkCEvalError $reason)
            $built
            (let $_ (add-atom &treeSpace ($id $inst $built)) $built)))))))

;; A standalone knob can start inside the full instance.
;; $spec -- Continuous search parameters.
;; $start -- First raw index of the knob.
;; $inst -- Instance containing the knob settings.
;; Returns: A numeric leaf or mkCEvalError.
(= (getCandidate (mkTree (mkCTK $spec $start) ()) $inst)
   (case (getContin $inst $spec $start)
     (((mkCEvalOk $value) (mkTree (mkNode $value) ()))
      ((mkCEvalError $reason) (mkCEvalError $reason)))))

;; Dispatch on the map because a continuous tree can have a numeric root.
;; $map -- Map of knobs and specifications.
;; $tree -- Annotated tree to rebuild.
;; $inst -- Instance containing the knob settings.
;; Returns: The candidate tree or mkCEvalError.
(= (getCandidate (mkRep $map $tree) $inst)
   (case $map
     (((mkKbMap (mkContinMp $entries))
       (case $inst
         (((mkInst $values)
           (if (== (get-metatype $values) Expression)
               (case (getCandidateHelper $tree () (mkCandidateCursor 0 $values $entries))
                 (((mkCEvalError $reason) (mkCEvalError $reason))
                  ((mkCandidateResult $candidate (mkCandidateCursor $end () ())) $candidate)
                  ((mkCandidateResult $candidate (mkCandidateCursor $end $more ())) (mkCEvalError "InvalidInstance"))
                  ($extra (mkCEvalError "InvalidRawFieldMap"))))
               (mkCEvalError "InvalidInstance")))
          ($bad (mkCEvalError "InvalidInstance")))))
      ($other
       (let $candidate (getCandidateHelper $inst $tree)
         (finalizeCandidateTree (candidateRootSymbol $tree) $candidate))))))

;; getCandidateHelper builds the program tree of an instance from the knob tree.
;; ASK knob: setting 0 drops it. Default 0 selects perm (setting - 1);
;; default 1 keeps the controlled subtree.
(= (getCandidateHelper (mkInst $inst) (mkKnob $controlledSubtree (mkASK $discKnob $perms) $i))
   (let*
      (
         ($ask (mkASK $discKnob $perms))
         ((mkDiscSpec $defaultSetting) (getKnobDefault $ask))
         ($setting (if (!= (getDisallowedSpecs $ask) ())
                     (mapEffectiveDiscSpec $ask (index-atom $inst $i))
                     (index-atom $inst $i)))
      )
      (if (== $setting 0)
         ()
         (if (== $defaultSetting 0)
             (getCandidateHelper (mkInst $inst) (List.getByIdx $perms (- $setting 1)))
             (getCandidateHelper (mkInst $inst) $controlledSubtree)))))

;; Null-vertex unwrapping for LSK knobs only.
;; mkASK knobs go only to the ASK clause above. A generic pattern here
;; gave two solutions for (mkKnob (mkNullVex ...) (mkASK ...) $i).
(= (getCandidateHelper $inst (mkKnob (mkNullVex ($child)) (mkLSK $discKnob) $i))
   (getCandidateHelper $inst (mkKnob $child (mkLSK $discKnob) $i)))

;; LSK knob: setting 0 drops the subtree, 1 keeps it, 2 negates it.
;; With an empty disallowed list the effective setting is the actual setting.
(= (getCandidateHelper (mkInst $inst) (mkKnob (mkTree $node $children) (mkLSK (mkDiscKnob $m $c $d $disAllowed)) $i))
   (let*
     (
       ($setting (if (!= $disAllowed ())
                     (mapEffectiveDiscSpec (mkLSK (mkDiscKnob $m $c $d $disAllowed)) (index-atom $inst $i))
                     (index-atom $inst $i)))
     )
     (if (== $setting 0)
         ()
         (let $newChildren (filter-atom (map-atom $children $ch (getCandidateHelper (mkInst $inst) $ch)) (!= ()))
              (case $setting
                 (
                   (1 (mkTree $node $newChildren))
                   (2 (mkTree (mkNode NOT) ((mkTree $node $newChildren))))))))))

;; Rebuild an ordinary node and omit children that the instance removes.
(= (getCandidateHelper $inst (mkTree $node $children))
   (let $newChildren (map-atom $children $ch (getCandidateHelper $inst $ch))
        (mkTree $node (filter-atom $newChildren (!= ())))))

;; Consume the compact map and instance together. Candidate construction needs no field schema.
(: CandidateCursor Type)
(: mkCandidateCursor (-> Number (List Number) (List Atom) CandidateCursor))
(: CandidateResult Type)
(: mkCandidateResult (-> Atom CandidateCursor CandidateResult))

;; The path identifies each knob even when several constants have the same specification.
;; $tree -- Annotated tree to rebuild.
;; $path -- Path of the current node.
;; $cursor -- Next raw index, remaining settings and map entries.
;; Returns: The rebuilt subtree and updated cursor, or mkCEvalError.
(= (getCandidateHelper $tree $path $cursor)
   (case $tree
     (((mkTree (mkCTK $spec $start) ())
       (getCandidateKnob (mkCTK $spec $start) (mkNodeId $path) $cursor))
      ((mkTree (mkNode $op) $children)
       (case (getCandidateChildren $children $path 1 $cursor ())
         (((mkCEvalError $failure) (mkCEvalError $failure))
          ((mkCandidateResult $built $next)
           (mkCandidateResult (mkTree (mkNode $op) $built) $next)))))
      ($bad (mkCEvalError "InvalidTree")))))

;; Consume the full slice even when a Stop terminates decoding early.
;; $knob -- Continuous tree knob.
;; $owner -- Identifier of the owning node.
;; $index -- Next raw index to read.
;; $values -- Remaining instance settings.
;; $entries -- Remaining knob map entries.
;; Returns: The decoded leaf and updated cursor, or mkCEvalError.
(= (getCandidateKnob $knob $owner (mkCandidateCursor $index $values $entries))
   (let* (($spec (getKnobSpec $knob))
          ($start (getKnobIndex $knob))
          ;; The cursor already points to the first trit of this knob.
          ($result (getContin $spec $values 0 False)))
     (if (or (== $result (mkCEvalError "InvalidContinSpec")) (not (isFiniteNatural $start)))
         (mkCEvalError "InvalidContinSpec")
         (if (== $index $start)
             (case $entries
               (((cons ($spec (mkContinOwner $owner $knob)) $rest)
                 (case $result
                   (((mkCEvalOk $value)
                     (let $depth (getContinDepth $spec)
                       (mkCandidateResult (mkTree (mkNode $value) ())
                         (mkCandidateCursor (+ $index $depth) (List.drop $depth $values) $rest))))
                    ((mkCEvalError "NonFinite") (mkCEvalError "NonFinite"))
                    ($badValue (mkCEvalError "InvalidInstance")))))
                ($badMap (mkCEvalError "InvalidRawFieldMap"))))
             (mkCEvalError "InvalidFieldSlices")))))

;; Siblings consume the remaining settings in order. Stop at the first error.
;; $children -- Unprocessed child trees.
;; $path -- Path of the parent node.
;; $childIndex -- One-based position of the next child.
;; $cursor -- Next raw index, remaining settings and map entries.
;; $built -- Completed children in reverse order.
;; Returns: The rebuilt children and updated cursor, or mkCEvalError.
(= (getCandidateChildren $children $path $childIndex $cursor $built)
   (case $children
     ((() (mkCandidateResult (reverse $built) $cursor))
      ((cons $child $rest)
       (case (getCandidateHelper $child (List.concat $path ($childIndex)) $cursor)
         (((mkCEvalError $reason) (mkCEvalError $reason))
          ((mkCandidateResult $tree $next)
           (getCandidateChildren $rest $path (+ $childIndex 1) $next (cons $tree $built))))))
      ($bad (mkCEvalError "InvalidTree")))))
