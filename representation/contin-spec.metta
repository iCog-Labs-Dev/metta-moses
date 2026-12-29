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

;; Read the search parameters from the knob in the tree.
;; $spec -- Continuous search parameters.
;; $start -- First raw index of the knob.
;; Returns: The continuous specification.
(= (getKnobSpec (mkCTK $spec $start)) $spec)

;; Locate the first trit of this knob in the instance.
;; $spec -- Continuous search parameters.
;; $start -- First raw index of the knob.
;; Returns: The zero-based start index.
(= (getKnobIndex (mkCTK $spec $start)) $start)
