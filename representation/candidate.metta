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
     (((mkCEvalError $reason) (mkCEvalError $reason))
      ($value (mkTree (mkNode $value) ())))))

;; Dispatch on the map because a continuous tree can have a numeric root.
;; $map -- Map of knobs and specifications.
;; $tree -- Annotated tree to rebuild.
;; $inst -- Instance containing the knob settings.
;; Returns: The candidate tree or mkCEvalError.
(= (getCandidate (mkRep $map $tree) $inst)
   (case $map
     (((mkKbMap (mkContinMp $entries))
       (let $width (getContinWidth (mkContinMp $entries))
         (getContinCandidate ($tree $width) $inst)))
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

;; Read a knob at its absolute offset. A standalone slice can start after other knobs.
(= (getCandidateHelper $inst (mkTree (mkCTK $spec $start) ()))
   (getCandidate (mkTree (mkCTK $spec $start) ()) $inst))

;; Rebuild ordinary nodes in all domains. Keep the first child error outside the tree.
(= (getCandidateHelper $inst (mkTree (mkNode $op) $children))
   (let $built (map-atom $children $child (getCandidateHelper $inst $child))
     (if (once (is-member (mkCEvalError $reason) $built))
         (mkCEvalError $reason)
         (mkTree (mkNode $op) (filter-atom $built (!= ()))))))

;; Reject missing and extra trits before decoding the individual slices.
(= (getContinCandidate ($tree $width) $instance)
   (case $instance
     (((mkInst $values)
       (if (== (List.checkedLength $values) $width)
           (case (getCandidateHelper $instance $tree)
             (((mkCEvalError "InvalidTrit") (mkCEvalError "InvalidInstance"))
              ($result $result)))
           (mkCEvalError "InvalidInstance")))
      ($bad (mkCEvalError "InvalidInstance")))))

;; Use the scorer's feature order. Prepared tables omit the target column.
;; Action knobs remain available after the optimizer clears the tree cache.
(= (getCandidate $rep $id $inst $context)
   (case $context
     (((mkContinCtx $table $loss $coefficient)
       (case (continInputLabels $table)
         (((mkCEvalError $reason) (mkCEvalError $reason))
          ($labels (cleanContinTree (getCandidate $rep $inst) $labels)))))
      ((mkActionScoreContext $ratio $trials) (cleanActionTree (getCandidateHelper $inst (getRepTree $rep))))
      ((mkActionCtx $trials $ratio $target) (cleanActionTree (getCandidateHelper $inst (getRepTree $rep))))
      ((mkActionCtx $trials) (cleanActionTree (getCandidateHelper $inst (getRepTree $rep))))
      ($other (getCandidate $rep $id $inst)))))
