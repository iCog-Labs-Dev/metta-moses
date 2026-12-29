;; Pass the problem's output type through feature selection to knob construction.
(= (createRepresentation $type $nDeme $tree (mkITable $table $labels) $algo $pruneExemplar $enforcedFts $scorerType $featureSelectionDeme)
   (representation $type $nDeme $tree (mkITable $table $labels) $algo
                   $pruneExemplar $enforcedFts $scorerType $featureSelectionDeme
                   (not (param discProbe))))

;; Action representation (4 parameters): the action and perception vocabularies
;; are arguments; expand-deme.metta reads them from the parameters.
;; The 3-ary `representation` builds one rep per call, so the per-deme loop is here.
;; Knob sampling in buildAction is random, so the demes get different representations.
;; A single action knob leaves hill climbing with only one replacement
;; coordinate. Prefer a representation with at least two coordinates when
;; randomized construction can provide one; the bounded fallback preserves
;; valid one-knob domains.
(= (actionRepresentationHasSearchDepth (mkRep (mkKbMap (mkDscMp $mmp)) $tree))
   (> (MultiMap.length $mmp) 1))

(= (actionRepresentationWithKnobs $tree $actions $perceptions $attempt)
   (let  $rep (representation $tree $actions $perceptions)
     (if (or  (actionRepresentationHasSearchDepth $rep) (>= $attempt 7))
         $rep
         (actionRepresentationWithKnobs $tree $actions $perceptions (+ $attempt 1)))))

(= (createRepresentation $nDeme $tree $actions $perceptions)
   (let $demeNumbers (range 0 1 $nDeme)
     (map-atom $demeNumbers $x
       (actionRepresentationWithKnobs $tree $actions $perceptions 0))))
