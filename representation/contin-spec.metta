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

;; The tree stores the first raw index. The map also records the node path.
(: ContinTreeKnob Type)
(: mkCTK (-> ContinSpec Number ContinTreeKnob))
(: ContinOwner Type)
(: mkContinOwner (-> NodeId ContinTreeKnob ContinOwner))
(: ContinMap Type)
(: mkContinMp (-> (List Atom) ContinMap))

;; Read the search parameters from the knob in the tree.
;; $spec -- Continuous search parameters.
;; $start -- First raw index of the knob.
;; Returns: The continuous specification.
(= (getKnobSpec (mkCTK $spec $start)) $spec)

;; Expose the same specification when pairing an owner with its map key.
;; $owner -- Identifier of the owning node.
;; $knob -- Continuous tree knob.
;; Returns: The specification of the owned knob.
(= (getKnobSpec (mkContinOwner $owner $knob)) (getKnobSpec $knob))

;; Locate the first trit of this knob in the instance.
;; $spec -- Continuous search parameters.
;; $start -- First raw index of the knob.
;; Returns: The zero-based start index.
(= (getKnobIndex (mkCTK $spec $start)) $start)

;; Each expanded trit has three settings. Stop is the default.
(: ContinTritField Type)
(: mkContinTritField (-> Atom Number ContinTritField))

;; Count the three choices for one trit, Stop, Left and Right.
;; $owner -- Identifier of the owning node.
;; $offset -- Zero-based position in the slice.
;; Returns: mkMultip with cardinality three.
(= (getKnobMultip (mkContinTritField $owner $offset)) (mkMultip 3))

;; Use Stop as the initial setting for each trit.
;; $owner -- Identifier of the owning node.
;; $offset -- Zero-based position in the slice.
;; Returns: mkDiscSpec with setting zero.
(= (getKnobDefault (mkContinTritField $owner $offset)) (mkDiscSpec 0))

;; Describe a single trit as a discrete field with three choices.
;; $owner -- Identifier of the owning node.
;; $offset -- Zero-based position in the slice.
;; Returns: mkDiscSpec with cardinality three.
(= (getKnobSpec (mkContinTritField $owner $offset)) (mkDiscSpec 3))
