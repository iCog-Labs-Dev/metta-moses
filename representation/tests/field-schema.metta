;; Only the field tests need expanded coordinates. Candidate decoding uses the compact knob map.
;; Schema rows:
;; (mkField index cardinality default owner kind offset start spec)
;; kind = continuous | discrete; discrete fields use offset=0,start=index,spec=().

(: Field Type)
(: mkField (-> Number Number Number Atom Atom Number Number Atom Field))
(: FieldSchema Type)
(: mkFieldSchema (-> (List Field) FieldSchema))
(: DiscreteOwner Type)
(: mkDiscreteOwner (-> Number DiscreteOwner))
(: FieldActivation Type)
(: alwaysActive FieldActivation)
(: afterNonStop (-> Number Number FieldActivation))
(: FieldObservation Type)
(: mkActiveField (-> Number Number FieldObservation))
(: mkInactiveField (-> Number FieldObservation))

;; Locate this coordinate in the full instance.
;; $i -- Zero-based instance index.
;; $card -- Number of legal settings.
;; $def -- Default setting.
;; $owner -- Knob identifier.
;; $kind -- Discrete or continuous field.
;; $offset -- Zero-based position in the slice.
;; $start -- First index of the owning slice.
;; $spec -- Continuous parameters or () for a discrete field.
;; Returns: The raw index.
(= (fieldIndex (mkField $i $card $def $owner $kind $offset $start $spec)) $i)

;; Determine the range of legal settings.
(= (fieldCardinality (mkField $i $card $def $owner $kind $offset $start $spec)) $card)

;; Read the initial setting of this coordinate.
(= (fieldDefault (mkField $i $card $def $owner $kind $offset $start $spec)) $def)

;; Identify the knob that controls this coordinate.
(= (fieldOwner (mkField $i $card $def $owner $kind $offset $start $spec)) $owner)

;; Distinguish a discrete choice from a trit in a continuous slice.
(= (fieldKind (mkField $i $card $def $owner $kind $offset $start $spec)) $kind)

;; Locate this coordinate relative to the start of its slice.
(= (fieldOffset (mkField $i $card $def $owner $kind $offset $start $spec)) $offset)

;; Locate the start of the owning slice.
(= (fieldStart (mkField $i $card $def $owner $kind $offset $start $spec)) $start)

;; Read the search parameters for this coordinate.
(= (fieldSpec (mkField $i $card $def $owner $kind $offset $start $spec)) $spec)

;; Count the coordinates in the owning slice. A discrete field occupies one coordinate.
;; $field -- Field whose slice to inspect.
;; Returns: The continuous depth or one for a discrete field.
(= (fieldDepth $field) (if (== (fieldKind $field) continuous) (getContinDepth (fieldSpec $field)) 1))

;; Only the first coordinate of a slice is always active.
;; $field -- Field whose slice to inspect.
;; Returns: alwaysActive or an afterNonStop condition.
(= (fieldActivation $field)
   (if (== (fieldOffset $field) 0) alwaysActive (afterNonStop (fieldStart $field) (fieldIndex $field))))

;; A Stop in any previous coordinate deactivates this field.
;; $field -- Field whose slice to inspect.
;; Returns: The indices of earlier trits in the same slice.
(= (fieldActivationParents $field)
   (genList (fieldStart $field) (- (fieldIndex $field) 1)))

;; Extract the ordered schema rows.
;; $fields -- Ordered field records.
;; Returns: The fields in instance order.
(= (schemaFields (mkFieldSchema $fields)) $fields)

;; Expand a knob into consecutive ternary coordinates.
;; $owner -- Knob identifier.
;; $spec -- Continuous search parameters.
;; $start -- First index of the owning slice.
;; $offset -- First trit offset to expand.
;; Returns: The remaining ternary fields in slice order.
(= (continFieldSlice $owner $spec $start $offset)
   (if (== $offset (getContinDepth $spec))
       ()
       (cons (mkField (+ $start $offset) 3 0 $owner continuous $offset $start $spec)
             (continFieldSlice $owner $spec $start (+ $offset 1)))))

;; Expand the map directly for the optimizer. Check supplied trees at the representation boundary.
;; $source -- Continuous knob map or full representation.
;; Returns: The ordered field schema or mkCEvalError.
(= (continFieldSchema $source)
   (case $source
     (((mkContinMp $entries) (continMapSchema $entries 0 () False))
      ((mkRep (mkKbMap (mkContinMp $entries)) $tree)
       (case (validatedContinTree $source)
         (((mkCEvalError $reason) (mkCEvalError $reason))
          ($checked (continMapSchema $entries 0 () True)))))
      ($bad (mkCEvalError "InvalidContinuousRepresentation")))))

;; Expand contiguous knob slices in map order. Reject repeated owners even when their indices are consecutive.
;; $entries -- Remaining specification and owner pairs.
;; $next -- Expected start of the next slice.
;; $seen -- Owners already visited.
;; $fromTree -- True when validatedContinTree already checked the layout.
;; Returns: The ordered field schema or mkCEvalError.
(= (continMapSchema $entries $next $seen $fromTree)
   (case $entries
     ((() (mkFieldSchema ()))
      ((cons ($spec (mkContinOwner $owner (mkCTK $spec $start))) $rest)
       (if (if $fromTree True (and (isContinSpecValid $spec) (isFiniteNatural $start)))
           (if (== $start $next)
               (if (List.contains $owner $seen)
                   (mkCEvalError "InvalidRawFieldMap")
                   (case (continMapSchema $rest (+ $next (getContinDepth $spec)) (cons $owner $seen) $fromTree)
                     (((mkCEvalError $reason) (mkCEvalError $reason))
                      ((mkFieldSchema $more)
                       (mkFieldSchema (List.concat (continFieldSlice $owner $spec $start 0) $more))))))
               (mkCEvalError "InvalidFieldSlices"))
           (mkCEvalError "InvalidContinSpec")))
      ($bad (mkCEvalError "InvalidRawFieldMap")))))

;; A discrete default must lie within its cardinality.
;; $card -- Number of legal settings.
;; $def -- Default setting.
;; Returns: True if the default is a legal index for a positive cardinality.
(= (isDiscreteFieldValid $card $def)
   (if (and (isFiniteInteger $card) (isFiniteNatural $def))
       (and (> $card 0) (< $def $card)) False))

;; Check each complete slice and reject duplicate owners.
;; $fields -- Ordered field records.
;; $index -- Expected raw field index.
;; $seen -- Owners already visited.
;; Returns: True if all remaining slices are valid and have distinct owners.
(= (areFieldRowsValid $fields $index $seen)
   (case $fields
     ((() True)
      ((cons (mkField $i $card $def $owner $kind $offset $start $spec) $rest)
       (if (and (== $i $index) (and (== $offset 0) (and (== $start $index) (not (List.contains $owner $seen)))))
           (case $kind
             ((continuous
               (if (isContinSpecValid $spec)
                   (let $depth (getContinDepth $spec)
                     (if (== (List.takeN $depth $fields) (continFieldSlice $owner $spec $index 0))
                         (areFieldRowsValid (List.drop $depth $fields) (+ $index $depth) (cons $owner $seen))
                         False))
                False))
              (discrete (if (and (== $spec ()) (isDiscreteFieldValid $card $def))
                            (areFieldRowsValid $rest (+ $index 1) (cons $owner $seen)) False))
              ($badKind False)))
        False))
      ($badRows False))))

;; Reject malformed field lists before checking their slices.
;; $schema -- Field schema to validate.
;; Returns: True for a valid schema, including an empty one.
(= (isFieldSchemaValid $schema)
   (case $schema
     (((mkFieldSchema $fields)
       (if (>= (List.checkedLength $fields) 0)
           (areFieldRowsValid $fields 0 ())
           False))
      ($bad False))))

;; Check effective cardinalities and translate pruned defaults to coordinate zero.
;; $rows -- Remaining discrete map entries.
;; $index -- Expected raw field index.
;; Returns: The ordered field schema or mkCEvalError.
(= (discreteSchemaRows $rows $index)
   (case $rows
     (
      (() (mkFieldSchema ()))
      ((cons ((mkDiscSpec $card) $knob) $rest)
       (case (collapse ((getKnobMultip $knob) (getKnobDefault $knob)
                        (getRawKnobMultip $knob) (getDisallowedSpecs $knob)))
         (((((mkMultip $effective) (mkDiscSpec $actualDefault) (mkMultip $rawCard) $disallowed))
           (let $def (if (== $disallowed ()) $actualDefault 0)
           (if (and (== $card $effective) (and (isDiscreteFieldValid $rawCard $actualDefault) (isDiscreteFieldValid $card $def)))
               (case (discreteSchemaRows $rest (+ $index 1))
                 (((mkCEvalError $reason) (mkCEvalError $reason))
                  ((mkFieldSchema $fields)
                   (mkFieldSchema (cons (mkField $index $card $def (mkDiscreteOwner $index) discrete 0 $index ()) $fields)))))
               (mkCEvalError "InvalidDiscreteField"))))
          ($badKnob (mkCEvalError "InvalidDiscreteField")))))
      ($badRows (mkCEvalError "InvalidDiscreteField")))))

;; Derive the field schema of a discrete map.
;; $map -- Discrete knob map.
;; Returns: The ordered field schema or mkCEvalError.
(= (discreteFieldSchema $map)
   (case $map
    (
      ((mkDscMp $rows) (discreteSchemaRows $rows 0))
      ($bad (mkCEvalError "InvalidRawFieldMap")))))

;; Check each coordinate against its cardinality, including inactive values.
;; $fields -- Ordered field records.
;; $values -- Raw settings in field order.
;; Returns: True if each field has exactly one legal setting.
(= (areFieldValuesValid $fields $values)
   (case ($fields $values)
     (
      ((() ()) True)
      (((cons $field $more) (cons $value $rest))
       (if (isFiniteNatural $value)
           (if (< $value (fieldCardinality $field)) (areFieldValuesValid $more $rest) False) False))
      ($bad False))))

;; Reset activation at each knob and zero the remaining values after Stop.
;; $fields -- Ordered field records.
;; $values -- Raw settings in field order.
;; $active -- True while no earlier trit in this slice is Stop.
;; Returns: The settings with inactive values set to zero.
(= (fieldCanonicalValues $fields $values $active)
   (case ($fields $values)
     (
      ((() ()) ())
      (((cons $field $more) (cons $value $rest))
       (let $now (if (== (fieldOffset $field) 0) True $active)
         (cons (if $now $value 0)
               (fieldCanonicalValues $more $rest (and $now (not (== $value 0))))))))))

;; Validate the schema before canonicalizing an external instance.
;; $schema -- Field schema to validate.
;; $instance -- Full instance of raw settings.
;; Returns: A canonical instance or a schema or instance error.
(= (canonicalizeInstance $schema $instance)
   (if (isFieldSchemaValid $schema)
       (canonicalizeValidatedInstance $schema $instance)
       (mkCEvalError "InvalidFieldSchema")))

;; Check the settings against a validated schema.
;; $schema -- Previously validated field schema.
;; $instance -- Full instance of raw settings.
;; Returns: A canonical instance or an InvalidInstance error.
(= (canonicalizeValidatedInstance $schema $instance)
   (case $instance
     (((mkInst $values)
       (if (areFieldValuesValid (schemaFields $schema) $values)
           (mkInst (fieldCanonicalValues (schemaFields $schema) $values True))
           (mkCEvalError "InvalidInstance")))
      ($bad (mkCEvalError "InvalidInstance")))))

;; Read the declared default of each coordinate.
;; $fields -- Ordered field records.
;; Returns: The default settings in field order.
(= (fieldDefaults $fields) (List.map fieldDefault $fields))

;; Construct the initial instance from a valid schema.
;; $schema -- Field schema to validate.
;; Returns: An instance of field defaults or an InvalidFieldSchema error.
(= (schemaDefaultInstance $schema)
   (if (isFieldSchemaValid $schema) (mkInst (fieldDefaults (schemaFields $schema))) (mkCEvalError "InvalidFieldSchema")))

;; Distinguish inactive children from active Stop values for the model.
;; $fields -- Ordered field records.
;; $values -- Raw settings in field order.
;; $active -- True while no earlier trit in this slice is Stop.
;; Returns: One active or inactive observation per field.
(= (fieldObservationRows $fields $values $active)
   (case ($fields $values)
     (((() ()) ())
      (((cons $field $more) (cons $value $rest))
       (let $now (if (== (fieldOffset $field) 0) True $active)
         (cons (if $now (mkActiveField (fieldIndex $field) $value) (mkInactiveField (fieldIndex $field)))
               (fieldObservationRows $more $rest (and $now (not (== $value 0))))))))))

;; Expose active values and inactive positions to the model.
;; $schema -- Field schema to validate.
;; $instance -- Full instance of raw settings.
;; Returns: The ordered observations or a validation error.
(= (instanceModelView $schema $instance)
   (case (canonicalizeInstance $schema $instance)
     (((mkCEvalError $reason) (mkCEvalError $reason))
      ((mkInst $values) (fieldObservationRows (schemaFields $schema) $values True)))))
