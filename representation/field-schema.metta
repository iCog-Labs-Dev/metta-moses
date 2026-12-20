;; Build and validate field metadata from an annotated representation.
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
(: ContinOwners Type)
(: mkContinOwners (-> (List ContinOwner) ContinOwners))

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
;; $i -- Zero-based instance index.
;; $card -- Number of legal settings.
;; $def -- Default setting.
;; $owner -- Knob identifier.
;; $kind -- Discrete or continuous field.
;; $offset -- Zero-based position in the slice.
;; $start -- First index of the owning slice.
;; $spec -- Continuous parameters or () for a discrete field.
;; Returns: The cardinality.
(= (fieldCardinality (mkField $i $card $def $owner $kind $offset $start $spec)) $card)

;; Read the initial setting of this coordinate.
;; $i -- Zero-based instance index.
;; $card -- Number of legal settings.
;; $def -- Default setting.
;; $owner -- Knob identifier.
;; $kind -- Discrete or continuous field.
;; $offset -- Zero-based position in the slice.
;; $start -- First index of the owning slice.
;; $spec -- Continuous parameters or () for a discrete field.
;; Returns: The default setting.
(= (fieldDefault (mkField $i $card $def $owner $kind $offset $start $spec)) $def)

;; Identify the knob that controls this coordinate.
;; $i -- Zero-based instance index.
;; $card -- Number of legal settings.
;; $def -- Default setting.
;; $owner -- Knob identifier.
;; $kind -- Discrete or continuous field.
;; $offset -- Zero-based position in the slice.
;; $start -- First index of the owning slice.
;; $spec -- Continuous parameters or () for a discrete field.
;; Returns: The owner identifier.
(= (fieldOwner (mkField $i $card $def $owner $kind $offset $start $spec)) $owner)

;; Distinguish a discrete choice from a trit in a continuous slice.
;; $i -- Zero-based instance index.
;; $card -- Number of legal settings.
;; $def -- Default setting.
;; $owner -- Knob identifier.
;; $kind -- Discrete or continuous field.
;; $offset -- Zero-based position in the slice.
;; $start -- First index of the owning slice.
;; $spec -- Continuous parameters or () for a discrete field.
;; Returns: The field kind.
(= (fieldKind (mkField $i $card $def $owner $kind $offset $start $spec)) $kind)

;; Locate this coordinate relative to the start of its slice.
;; $i -- Zero-based instance index.
;; $card -- Number of legal settings.
;; $def -- Default setting.
;; $owner -- Knob identifier.
;; $kind -- Discrete or continuous field.
;; $offset -- Zero-based position in the slice.
;; $start -- First index of the owning slice.
;; $spec -- Continuous parameters or () for a discrete field.
;; Returns: The zero-based slice offset.
(= (fieldOffset (mkField $i $card $def $owner $kind $offset $start $spec)) $offset)

;; Locate the start of the owning slice.
;; $i -- Zero-based instance index.
;; $card -- Number of legal settings.
;; $def -- Default setting.
;; $owner -- Knob identifier.
;; $kind -- Discrete or continuous field.
;; $offset -- Zero-based position in the slice.
;; $start -- First index of the owning slice.
;; $spec -- Continuous parameters or () for a discrete field.
;; Returns: The first raw index.
(= (fieldStart (mkField $i $card $def $owner $kind $offset $start $spec)) $start)

;; Read the search parameters for this coordinate.
;; $i -- Zero-based instance index.
;; $card -- Number of legal settings.
;; $def -- Default setting.
;; $owner -- Knob identifier.
;; $kind -- Discrete or continuous field.
;; $offset -- Zero-based position in the slice.
;; $start -- First index of the owning slice.
;; $spec -- Continuous parameters or () for a discrete field.
;; Returns: The continuous specification or () for a discrete field.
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
   (if (== $offset (getContinDepth $spec)) ()
       (cons (mkField (+ $start $offset) 3 0 $owner continuous $offset $start $spec)
             (continFieldSlice $owner $spec $start (+ $offset 1)))))

;; Expand the map directly for the optimizer. Check supplied trees at the representation boundary.
;; $source -- Continuous knob map or full representation.
;; Returns: The ordered field schema or mkCEvalError.
(= (continFieldSchema $source)
   (case $source
     (((mkContinMp $entries) (continMapSchema $entries 0 () False))
      ((mkRep (mkKbMap (mkContinMp $entries)) $tree)
       (case (treeKnobs $tree ())
         (((mkCEvalError $reason) (mkCEvalError $reason))
          ((mkContinOwners $owners)
           (let $expected (pairKnobWithSpec $owners)
             (case (continMapSchema $expected 0 () True)
               (((mkCEvalError $failure) (mkCEvalError $failure))
                ($schema (if (== $entries $expected) $schema (mkCEvalError "InvalidRawFieldMap"))))))))))
      ($bad (mkCEvalError "InvalidContinuousRepresentation")))))

;; Expand contiguous knob slices in map order. Reject repeated owners even when their indices are consecutive.
;; $entries -- Remaining specification and owner pairs.
;; $next -- Expected start of the next slice.
;; $seen -- Owners already visited.
;; $fromTree -- True when treeKnobs already checked every specification and start index.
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

;; Use the actual child positions to reject forged owner paths.
;; $children -- Remaining child trees.
;; $path -- Path of the parent node.
;; $index -- One-based position of the next child.
;; Returns: Child knob owners in tree order or mkCEvalError.
(= (childKnobs $children $path $index)
   (case $children
     (
      (() (mkContinOwners ()))
      ((cons $child $rest)
       (case (treeKnobs $child (List.concat $path ($index)))
         (
          ((mkCEvalError $reason) (mkCEvalError $reason))
          ((mkContinOwners $owners)
           (case (childKnobs $rest $path (+ $index 1))
             (
              ((mkCEvalError $failure) (mkCEvalError $failure))
              ((mkContinOwners $more) (mkContinOwners (List.concat $owners $more)))))))))
      ($bad (mkCEvalError "InvalidTree")))))

;; Read owners from an external tree to check the map against actual paths.
;; $tree -- Annotated subtree to inspect.
;; $path -- Path of the current node.
;; Returns: The owners found in the subtree or mkCEvalError.
(= (treeKnobs $tree $path)
   (case $tree
     (
      ((mkTree (mkCTK $spec $start) ())
        (if (and (isContinSpecValid $spec) (isFiniteNatural $start))
            (mkContinOwners ((mkContinOwner (mkNodeId $path) (mkCTK $spec $start))))
            (mkCEvalError "InvalidContinSpec")))
      ((mkTree (mkNode $value) $children) (childKnobs $children $path 1))
      ($bad (mkCEvalError "InvalidTree")))))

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
                         False)) False))
              (discrete (if (and (== $spec ()) (isDiscreteFieldValid $card $def))
                            (areFieldRowsValid $rest (+ $index 1) (cons $owner $seen)) False))
              ($badKind False))) False))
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
   (case $map (((mkDscMp $rows) (discreteSchemaRows $rows 0)) ($bad (mkCEvalError "InvalidRawFieldMap")))))
