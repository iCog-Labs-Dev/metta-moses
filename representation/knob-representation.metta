;; Knob representation.
;; A knob sits inside the tree as (mkKnob $controlledSubtree $knob $idx):
;; $knob is an mkLSK or mkASK, $idx is the knob's position in the instance.

;; Discrete knob representation
;;      Multiplicity: number of possible distinct states/settings a knob can have
;;      DiscSpec: Disc specification containing the states
;; (: DiscreteKnob Type)
;; (: Multiplicity Type)
;; (: mkMultip (-> Number Multiplicity))
;;
;; (: DiscSpec Type)
;; (: mkDiscSpec (-> Number DiscSpec))

;; Fields: multiplicity, current setting, default setting, disallowed settings.
;; (: mkDiscKnob (-> Multiplicity DiscSpec DiscSpec (List DiscSpec) DiscreteKnob))

;; Logical subtree knob representation
;; (: LogicalSubtreeKnob Type)
;; (: mkLSK (-> DiscreteKnob LogicalSubtreeKnob))

;; Action subtree knob representation
;; (: ActionSubtreeKnob Type)
;; (: mkASK (-> DiscreteKnob (List (Tree $a)) ActionSubtreeKnob))

;; Classic field_set::contin_spec anchors the all-Stop setting at the mean.
(: ContinSpec Type)
(: mkContinSpec (-> Number Number Number Number ContinSpec))

;; Use the configured step, expansion and depth for this constant.
;; $mean -- Original constant for the all-Stop setting.
;; Returns: A continuous specification centered on the constant.
(= (defaultContinSpec $mean)
   (mkContinSpec $mean (param continStepSize) (param continExpansion) (param continDepth)))

;; Read the value preserved by an all-Stop slice.
;; $mean -- Original constant for the all-Stop setting.
;; $step -- Initial step size.
;; $exp -- Step multiplier before the first reversal.
;; $depth -- Number of trits per knob.
;; Returns: The mean.
(= (getContinMean (mkContinSpec $mean $step $exp $depth)) $mean)

(= (getContinStepSize (mkContinSpec $mean $step $exp $depth)) $step)

(= (getContinExpansion (mkContinSpec $mean $step $exp $depth)) $exp)

(= (getContinDepth (mkContinSpec $mean $step $exp $depth)) $depth)

;; The raw offset distinguishes equal constants at different tree positions.
(: ContinTreeKnob Type)
(: mkCTK (-> ContinSpec Number ContinTreeKnob))
(: ContinMap Type)
(: mkContinMp (-> (List Atom) ContinMap))

;; Locate the first trit of this knob in the instance.
;; $spec -- Continuous search parameters.
;; $start -- First raw index of the knob.
;; Returns: The zero-based start index.
(= (getKnobIndex (mkCTK $spec $start)) $start)

;; The builder orders contiguous slices by start index. Stop still reserves the full slice.
(= (getContinWidth (mkContinMp $entries))
   (if (== $entries ())
       0
       (let ($spec $knob) (index-atom $entries (- (size-atom $entries) 1))
         (+ (getKnobIndex $knob) (getContinDepth $spec)))))

;; Require finite parameters, a positive step and expansion, and a positive integer depth.
;; Check numeric types before comparisons because and evaluates both arguments.
;; $spec -- Continuous search parameters.
;; Returns: True if all search parameters are valid.
(= (isContinSpecValid $spec)
   (case $spec
     (
      ((mkContinSpec $mean $step $exp $depth)
       (if (and (isFiniteNumber $mean) (and (isFiniteNumber $step) (isFiniteNumber $exp)))
           (and (and (> $step 0) (> $exp 0)) (if (isFiniteInteger $depth) (> $depth 0) False))
           False))
      ($bad False))))

;; Structural action operators are never domain actions.
;; The operator list now lives in scoring/action-registry.metta (seeded with
;; the identical 14 symbols -- behavior-preserving); delegating to the
;; registry lets later-loaded packages extend the set without editing this
;; file. action-registry must load BEFORE this file.
(= (isActionOperator $rootSymbol)
   (isRegisteredActionOperator $rootSymbol))

;; Checks if a DiscreteKnob is considered part of the exemplar based on its default specifier.
;; Params:
;;   $discKnob: DiscreteKnob
;; Return: True if the default specifier is non-zero (the subtree is in the exemplar), False otherwise.
;; (: inExemplar (-> DiscreteKnob Bool))
;; The 5-field (node-id) clauses of inExemplar and getKnobMultip stay for tests:
;; knob-representation-test and moses/tests/neighborhood-sampling-test.
(= (inExemplar (mkDiscKnob $knob $multiplicity (mkDiscSpec $curr) (mkDiscSpec $def) $dis))
   (!= $def 0))
(= (inExemplar (mkDiscKnob $multiplicity (mkDiscSpec $curr) (mkDiscSpec $def) $dis))
   (!= $def 0))

;; Extracts the DiscreteKnob component from a LogicalSubtreeKnob (mkLSK) or ActionSubtreeKnob (mkASK).
;; Params:
;;   $lsk: LogicalSubtreeKnob or ActionSubtreeKnob
;; Return: The extracted DiscKnob
;; (: getDiscKnob (-> LogicalSubtreeKnob DiscreteKnob))
;; (: getDiscKnob (-> ActionSubtreeKnob DiscreteKnob))
(= (getDiscKnob (mkLSK $discKnob)) $discKnob)
(= (getDiscKnob (mkASK $discKnob $perms)) $discKnob)


;; Extracts the raw multiplicity stored on a discrete, logical, or action subtree knob.
;; The effective multiplicity below subtracts disallowed non-default settings.
;; Params:
;;  $knob: Either discrete, logical subtree, or action subtree knob
;; Returns: The unpruned multiplicity of the knob.
;; (: getRawKnobMultip (-> DiscreteKnob Multiplicity))
;; (: getRawKnobMultip (-> LogicalSubtreeKnob Multiplicity))
;; (: getRawKnobMultip (-> ActionSubtreeKnob Multiplicity))

(= (getRawKnobMultip (mkDiscKnob $multiplicity $curr $def $disAll)) $multiplicity)
(= (getRawKnobMultip (mkLSK $discKnob )) (getRawKnobMultip $discKnob))
(= (getRawKnobMultip (mkASK $discKnob $perms)) (getRawKnobMultip $discKnob))

;; Extracts the default setting and disallowed settings from a knob.
;; (: getKnobDefault (-> DiscreteKnob DiscSpec))
;; (: getKnobDefault (-> LogicalSubtreeKnob DiscSpec))
;; (: getKnobDefault (-> ActionSubtreeKnob DiscSpec))
(= (getKnobDefault (mkDiscKnob $multiplicity $current $default $disAll)) $default)
(= (getKnobDefault (mkLSK $discKnob )) (getKnobDefault $discKnob))
(= (getKnobDefault (mkASK $discKnob $perms)) (getKnobDefault $discKnob))

;; (: getDisallowedSpecs (-> DiscreteKnob (List DiscSpec)))
;; (: getDisallowedSpecs (-> LogicalSubtreeKnob (List DiscSpec)))
;; (: getDisallowedSpecs (-> ActionSubtreeKnob (List DiscSpec)))
(= (getDisallowedSpecs (mkDiscKnob $multiplicity $current $default $disAll)) $disAll)
(= (getDisallowedSpecs (mkLSK $discKnob )) (getDisallowedSpecs $discKnob))
(= (getDisallowedSpecs (mkASK $discKnob $perms)) (getDisallowedSpecs $discKnob))

;; Number of disallowed settings that are not the default setting.
(= (countNonDefaultDisallowed (mkDiscSpec $default) $disAll)
   (size-atom (filter-atom $disAll $spec (!= $spec (mkDiscSpec $default)))))

;; Extracts the effective multiplicity from a discrete, logical, or action subtree knob.
;; Params:
;;  $knob: Either discrete, logical subtree, or action subtree knob
;; Returns: The multiplicity after removing disallowed non-default settings.
;; (: getKnobMultip (-> DiscreteKnob Multiplicity))
;; (: getKnobMultip (-> LogicalSubtreeKnob Multiplicity))
;; (: getKnobMultip (-> ActionSubtreeKnob Multiplicity))
(= (getKnobMultip (mkDiscKnob (mkMultip $multiplicity) $current $default $disAll))
   (mkMultip (- $multiplicity (countNonDefaultDisallowed $default $disAll))))
(= (getKnobMultip (mkDiscKnob $knob (mkMultip $multiplicity) $current $default $disAll))
   (mkMultip (- $multiplicity (countNonDefaultDisallowed $default $disAll))))
(= (getKnobMultip (mkLSK $discKnob )) (getKnobMultip $discKnob))
(= (getKnobMultip (mkASK $discKnob $perms)) (getKnobMultip $discKnob))

;; Return the map key for each kind of knob.
;; (: getKnobSpec (-> LogicalSubtreeKnob DiscSpec))
;; (: getKnobSpec (-> ActionSubtreeKnob DiscSpec))
(= (getKnobSpec (mkLSK $discKnob))
   (let (mkMultip $multip) (getKnobMultip (mkLSK $discKnob)) (mkDiscSpec $multip)))
(= (getKnobSpec (mkASK $discKnob $perms))
   (let (mkMultip $multip) (getKnobMultip (mkASK $discKnob $perms)) (mkDiscSpec $multip)))

(= (getKnobSpec (mkCTK $spec $start)) $spec)

(= (allDisallowed $knob)
   (let (mkMultip $effectiveMultip) (getKnobMultip $knob)
      (<= $effectiveMultip 1)))

(= (settingDisallowed $setting $disAll)
   (List.contains (mkDiscSpec $setting) $disAll))

(= (allowedNonDefaultSetting $setting $default $disAll)
   (and (!= $setting $default)
        (not (settingDisallowed $setting $disAll))))

(= (nthAllowedActualSetting $candidate $remaining $default $disAll)
   (if (allowedNonDefaultSetting $candidate $default $disAll)
       (if (== $remaining 1)
           $candidate
           (nthAllowedActualSetting (+ $candidate 1) (- $remaining 1) $default $disAll))
       (nthAllowedActualSetting (+ $candidate 1) $remaining $default $disAll)))
       
;; mapEffectiveDiscSpec acts as a translator between two numbering systems for knob settings: 
;; the effective index and the actual logical setting.
;; Existing tests and hand-built instances use raw settings when nothing has
;; been pruned. Once discprobe disallows settings, non-zero effective settings
;; compactly enumerate the remaining actual settings.
(= (mapEffectiveDiscSpec $knob $effectiveSetting)
   (let*
      (
        ((mkDiscSpec $default) (getKnobDefault $knob))
        ($disAll (getDisallowedSpecs $knob))
      )
      (if (== $disAll ())
          $effectiveSetting
          (if (or (== $effectiveSetting 0) (allDisallowed $knob))
              $default
              (nthAllowedActualSetting 0 $effectiveSetting $default $disAll)))))

;; Validates an effective discrete setting and maps it to the actual setting
;; represented by embedded knob metadata.
(= (resolveDiscreteSetting $knob $effectiveSetting)
   (let (mkMultip $effectiveMultip) (getKnobMultip $knob)
      (if (>= $effectiveSetting $effectiveMultip)
          (Error $effectiveSetting "Invalid effective disc specification.")
          (mapEffectiveDiscSpec $knob $effectiveSetting))))

;; Comparator for inserting (knobSpec knob) pairs into a multimap.
;; It is always False, so an insert keeps the insertion order.
;; (: discSpec< (-> DiscSpec DiscSpec Bool))
(= (discSpec< (mkDiscSpec $newKey) (mkDiscSpec $currKey)) False)

;; Checks of nodeId1 is lessthan nodeId2.
;; Params: $id1 & $id2
;; Returns: True/False
;; (: nodeId< (-> NodeId NodeId Bool))
;; FIX: Non-deterministic logic if nodeId is both () or either is empty.
(= (nodeId< (mkNodeId ()) (mkNodeId $id2)) True)
(= (nodeId< (mkNodeId $id1) (mkNodeId ())) False)
(= (nodeId< (mkNodeId $id1) (mkNodeId $id2)) 
(if (== (mkNodeId $id1) (mkNodeId $id2)) False
    (let* 
       (
          (($headId1 $tailId1) (decons-atom $id1))
          (($headId2 $tailId2) (decons-atom $id2)))
       (if (== $headId1 $headId2) 
           (nodeId< (mkNodeId $tailId1) (mkNodeId $tailId2))
           (< $headId1 $headId2)))))
