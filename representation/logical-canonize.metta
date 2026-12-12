(= (logicalCanonize (mkTree (mkNode $it) $children))
   (case $it
         (
           (AND (mkTree (mkNode OR) ((mkTree (mkNode $it) $children))))
           (OR  (mkTree (mkNode AND) ((mkTree (mkNode $it) $children))))
           (NOT (mkTree (mkNode AND) ((mkTree (mkNode $it) $children))))
           ;; Preserve FALSE; OR(AND()) evaluates to TRUE.
           ($_ (if (isFalse $it)
                   (mkTree (mkNode $it) ())
                   (if (isAnArgument $it)
                       (mkTree (mkNode AND) ((mkTree (mkNode $it) $children)))
                       (if (isBoolean $it)
                           (mkTree (mkNode OR) ((mkTree (mkNode AND) ())))
                           (Error InvalidTreeValueInsideLogicalCanonize))))))))


;; quote: bare (AND OR NOT) would compile as an AND call once
;; scoring/boolean-ops' eval clauses are registered
(= (isAnArgument $it) (and (not (once (is-member $it (quote (AND OR NOT TRUE FALSE))))) (== (get-metatype $it) Symbol)))

;; TRUE/FALSE are booleans, not arguments: a reduced exemplar can now BE a constant, and
;; canonizing one as an argument would build knobs over it like a data column.
(= (isBoolean $it) (once (is-member $it (True False TRUE FALSE))))

(= (isFalse $it) (once (is-member $it (False false FALSE))))
