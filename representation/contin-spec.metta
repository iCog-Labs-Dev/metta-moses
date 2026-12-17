;; ==============================================================================
;; Module: representation/contin-spec.metta
;; Purpose: continuous knob specifications and raw trit fields
;;
;; Reference (commit f88ccd3279f3dd853e8c23103be5376a0e7eafc1):
;;   - moses/moses/representation/field_set.h
;;       struct contin_spec  (L180-231) — mean, step_size, expansion, depth
;;       struct contin_stepper (L233-275) — left/right state machine
;;   - moses/moses/representation/knobs.h — knob attachment
;;   - moses/moses/main/problem-params.cc — production defaults
;; ==============================================================================

;; ------------------------------------------------------------------------------
;; Continuous Knob Specification: mkContinSpec
;; ------------------------------------------------------------------------------
;; Records the geometric search-space parameters of one continuous constant.
;;
;; Fields:
;;   $mean      : Number — anchor value; all-STOP instance decodes to exactly $mean
;;   $step      : Number — initial step size (production default: 1.0)
;;   $expansion : Number — step multiplier while moving in a single direction (default: 2.0)
;;   $depth     : Number — number of raw trit fields allocated (production default: 5)
;;
;; Example: (mkContinSpec 0.0 1.0 2.0 5)
(: ContinSpec Type)
(: mkContinSpec (-> Number Number Number Number ContinSpec))

;; Fixed production defaults; configured builders take explicit CLI values.
;;   $mean: Anchor value decoded by an all-STOP trit sequence.
;;   Returns: A specification with production step, expansion, and depth defaults.
(= (defaultContinSpec $mean) (mkContinSpec $mean 1.0 2.0 5))

;; Accessors expose one stored parameter without changing the specification.
;;   Argument: one mkContinSpec record. Results: continSpecMean returns $mean,
;;   continSpecStep returns $step, continSpecExpansion returns $exp, and
;;   continSpecDepth returns $depth.
(= (continSpecMean     (mkContinSpec $mean $step $exp $depth)) $mean)
(= (continSpecStep     (mkContinSpec $mean $step $exp $depth)) $step)
(= (continSpecExpansion (mkContinSpec $mean $step $exp $depth)) $exp)
(= (continSpecDepth    (mkContinSpec $mean $step $exp $depth)) $depth)

;; ------------------------------------------------------------------------------
;; Continuous Tree Knob Annotation: mkCTK
;; ------------------------------------------------------------------------------
;; Attached to numeric constant leaf nodes in the AST during representation
;; construction.  Associates a knob's spec with its starting index in the flat
;; raw discrete map, so the stepper knows which trit slice to read.
;;
;; Fields:
;;   $spec     : ContinSpec — search-space parameters for this constant
;;   $startIdx : Number     — 0-based index of the first trit field owned by this knob
;;
;; Invariant: a knob with depth D owns indices [$startIdx, $startIdx + D - 1]
;;            in the flat raw map.  Slices across knobs must not overlap.
;;
;; Example: (mkCTK (mkContinSpec 0.0 1.0 2.0 5) 0)
;;          This knob owns raw indices 0..4.
(: ContinTreeKnob Type)
(: mkCTK (-> ContinSpec Number ContinTreeKnob))

;;   Argument: one mkCTK record. ctkSpec returns its search specification;
;;   ctkStartIdx returns the first flat-field index owned by the knob.
(= (ctkSpec     (mkCTK $spec $startIdx)) $spec)
(= (ctkStartIdx (mkCTK $spec $startIdx)) $startIdx)

;; ------------------------------------------------------------------------------
;; Raw Continuous Trit Field: mkContinTritField
;; ------------------------------------------------------------------------------
;; Represents a single coordinate in the flat discrete map (mkDscMp).
;; A continuous knob of depth D produces exactly D of these, at consecutive offsets.
;;
;; Fields:
;;   $ownerId : Atom   — identifier of the owning knob (e.g. a NodeId)
;;   $offset  : Number — 0-based position within the knob's slice (0 <= offset < depth)
;;
;; Example for a bias knob at depth 5:
;;   (mkContinTritField bias 0) ... (mkContinTritField bias 4)
(: ContinTritField Type)
(: mkContinTritField (-> Atom Number ContinTritField))

;;   Argument: one mkContinTritField. continFieldOwner returns the owning
;;   knob/node identity; continFieldOffset returns this trit's local position.
(= (continFieldOwner  (mkContinTritField $owner $offset)) $owner)
(= (continFieldOffset (mkContinTritField $owner $offset)) $offset)

;; ------------------------------------------------------------------------------
;; Discrete map interface — getKnobMultip / getKnobDefault
;; ------------------------------------------------------------------------------
;; The generic representation layer (knob-representation.metta) queries any knob
;; through `getKnobMultip` and `getKnobDefault`.  Adding clauses here for
;; `mkContinTritField` supplies the multiplicity and default interface.
;; The stepper, builder, and schema modules provide decoding and validation.

;; Multiplicity is always 3: a trit takes values 0 (STOP), 1 (LEFT), 2 (RIGHT).
;;   $knob: continuous trit field; returns mkMultip 3.
(= (getKnobMultip (mkContinTritField $owner $offset))
   (mkMultip 3))

;; Default is 0 (STOP).
;; Consequence: the all-default instance decodes every knob to its exact mean.
;;   $knob: continuous trit field; returns its STOP default as mkDiscSpec 0.
(= (getKnobDefault (mkContinTritField $owner $offset))
   (mkDiscSpec 0))

;; Raw map key stores the field cardinality, not the default trit.
;;   $knob: continuous trit field; returns raw-map cardinality mkDiscSpec 3.
(= (getKnobSpec (mkContinTritField $owner $offset)) (mkDiscSpec 3))
