;; Read one knob from the full instance, using its first raw index.
;; $instance -- Full instance of raw settings.
;; $spec -- Continuous search parameters.
;; $start -- First raw index of the knob.
;; Returns: A decoded number or mkCEvalError.
(= (getContin $instance $spec $start)
   (case $instance
     (((mkInst $values)
       (if (and (isContinSpecValid $spec) (isFiniteNatural $start))
           (if (== (get-metatype $values) Expression)
               (continStepper $spec (List.takeNFrom $start (getContinDepth $spec) $values))
               (mkCEvalError "InvalidInstance"))
           (mkCEvalError "InvalidContinSpec")))
      ($bad (mkCEvalError "InvalidInstance")))))

;; Decode a standalone slice with no extra settings.
;; $spec -- Continuous search parameters.
;; $trits -- All settings for one knob.
;; Returns: A decoded number or mkCEvalError.
(= (getContin $spec $trits)
   (if (isContinSpecValid $spec)
       (continStepper $spec $trits)
       (mkCEvalError "InvalidContinSpec")))

;; Check all trits, including those after Stop.
;; $trits -- Trits in slice order.
;; Returns: True if every trit is Stop, Left or Right.
(= (areContinTritsValid $trits)
   (all (map-atom $trits $trit (once (is-member $trit (0 1 2))))))

;; Check the whole slice, including trits after Stop, then start at the mean.
;; $spec -- Continuous search parameters validated by the caller.
;; $trits -- Raw settings for one knob.
;; Returns: A decoded number or mkCEvalError.
(= (continStepper $spec $trits)
   (if (== (List.checkedLength $trits) (getContinDepth $spec))
       (if (areContinTritsValid $trits)
           (continCheckedNumber (catch
             (continStepper (py-call (builtins.float (getContinMean $spec)))
               (py-call (builtins.float (getContinStepSize $spec))) True True
               (py-call (builtins.float (getContinExpansion $spec))) $trits)))
           (mkCEvalError "InvalidTrit"))
       (mkCEvalError "InvalidSliceLength")))

;; Follow the trits until Stop. Expand the step until the first reversal, then refine the value.
;; As in classic MOSES, an unused next step can overflow while the final value stays finite.
;; $val -- Current decoded value.
;; $step -- Current step size.
;; $allLeft -- True if every move so far went left.
;; $allRight -- True if every move so far went right.
;; $exp -- Step multiplier before the first reversal.
;; $trits -- Remaining validated trits.
;; Returns: The numeric value at Stop or the end of the slice.
(= (continStepper $val $step $allLeft $allRight $exp $trits)
   (case $trits
     (
      (() $val)
      ((cons $head $tail)
       (if (== $head 0)
            $val
            (if (== $head 1)
                (if $allLeft
                    (continStepper (py-call (operator.sub $val $step))
                      (py-call (operator.mul $step $exp)) True False $exp $tail)
                    (let $s (if $allRight (py-call (operator.truediv $step (py-call (operator.mul $exp 2.0)))) $step)
                      (continStepper (py-call (operator.sub $val $s))
                        (py-call (operator.truediv $s 2.0)) False False $exp $tail)))
                (if $allRight
                    (continStepper (py-call (operator.add $val $step))
                      (py-call (operator.mul $step $exp)) False True $exp $tail)
                    (let $r (if $allLeft (py-call (operator.truediv $step (py-call (operator.mul $exp 2.0)))) $step)
                      (continStepper (py-call (operator.add $val $r))
                        (py-call (operator.truediv $r 2.0)) False False $exp $tail)))))))))

;; Reset inactive trits to Stop without changing the slice length.
;; $trits -- Trits in slice order.
;; $active -- True while no earlier trit in this slice is Stop.
;; Returns: The remaining trits with inactive positions set to zero.
(= (canonicalizeContinTail $trits $active)
   (case $trits
     ((() ())
      ((cons $head $tail)
       (cons (if $active $head 0) (canonicalizeContinTail $tail (and $active (not (== $head 0)))))))))

;; Check the entire slice before clearing inactive trits.
;; $spec -- Continuous search parameters.
;; $trits -- Trits in slice order.
;; Returns: The canonical trit list or mkCEvalError.
(= (canonicalizeContin $spec $trits)
   (if (isContinSpecValid $spec)
       (if (== (List.checkedLength $trits) (getContinDepth $spec))
           (if (areContinTritsValid $trits) (canonicalizeContinTail $trits True) (mkCEvalError "InvalidTrit"))
           (mkCEvalError "InvalidSliceLength"))
       (mkCEvalError "InvalidContinSpec")))

;; A Stop disables the rest of one knob. The next knob starts a new slice.
;; Reuse the offsets that the builder assigned to numeric leaves.
(= (canonicalContinValues $entries $values)
   (List.flatten
     (map-atom $entries ($spec (mkCTK $spec $start))
       (canonicalizeContinTail (List.takeNFrom $start (getContinDepth $spec) $values) True))))

;; Check external settings once before enumeration or hill climbing.
(= (canonicalContinInstance (mkContinMp $entries) $instance)
   (case $instance
     (((mkInst $values)
       (if (== (List.checkedLength $values) (getContinWidth (mkContinMp $entries)))
           (if (areContinTritsValid $values)
               (mkInst (canonicalContinValues $entries $values))
               (mkCEvalError "InvalidInstance"))
           (mkCEvalError "InvalidInstance")))
      ($bad (mkCEvalError "InvalidInstance")))))
