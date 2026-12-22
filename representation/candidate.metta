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
       (case (validatedContinTree (mkRep $map $tree))
         (((mkCEvalError $reason) (mkCEvalError $reason))
          ($checked (getContinCandidate $checked $inst)))))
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

;; Decode one instance of a tree from the builder or validatedContinTree.
;; $tree -- Annotated tree with contiguous knob slices in traversal order.
;; $instance -- Complete set of raw trits for this candidate.
;; Returns: The candidate or a decoding error. Extra trits invalidate the instance.
(= (getContinCandidate $tree $instance)
   (case $instance
     (((mkInst $values)
       (if (isExpression $values)
           (case (getCandidateHelper $tree $instance)
             (((mkCandidateResult $candidate ()) $candidate)
              ((mkCEvalError $reason) (mkCEvalError $reason))
              ($extra (mkCEvalError "InvalidInstance"))))
           (mkCEvalError "InvalidInstance")))
      ($bad (mkCEvalError "InvalidInstance")))))

(: CandidateResult Type)
(: mkCandidateResult (-> Atom (List Number) CandidateResult))

;; Consume a complete slice even when Stop ends the numeric calculation early.
;; $spec -- Validated search parameters for this knob.
;; $start -- Slice index already established by the tree layout.
;; $values -- Trit suffix that starts at this knob.
;; Returns: The decoded leaf and unused trits, or the first decoding error.
(= (getCandidateHelper (mkTree (mkCTK $spec $start) ()) (mkInst $values))
   (let ($slice $rest) (List.splitAt (getContinDepth $spec) $values)
     (case (continStepper $spec $slice)
       (((mkCEvalOk $value) (mkCandidateResult (mkTree (mkNode $value) ()) $rest))
        ((mkCEvalError "NonFinite") (mkCEvalError "NonFinite"))
        ($bad (mkCEvalError "InvalidInstance"))))))

;; Pass the unused suffix from each child to its next sibling.
;; $op -- Operator or feature to preserve.
;; $children -- Annotated subtrees in evaluation order.
;; $values -- Remaining trits at the start of this subtree.
;; Returns: The rebuilt subtree and unused trits, or the first decoding error.
(= (getCandidateHelper (mkTree (mkNode $op) $children) (mkInst $values))
   (let $result
     (foldl-atom $children (mkCandidateResult () $values) $state $child
       (case $state
         (((mkCEvalError $reason) $state)
          ((mkCandidateResult $built $remaining)
           (case (getCandidateHelper $child (mkInst $remaining))
             (((mkCEvalError $failure) (mkCEvalError $failure))
              ((mkCandidateResult $tree $next) (mkCandidateResult (cons $tree $built) $next))))))))
     (case $result
       (((mkCEvalError $reason) $result)
        ((mkCandidateResult $reversed $rest)
         (mkCandidateResult (mkTree (mkNode $op) (reverse $reversed)) $rest))))))
