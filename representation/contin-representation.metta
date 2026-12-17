;; Annotate numeric constant leaves and build their raw trit fields.
;; Load contin-spec and contin-stepper first.
;; Shape: (mkRep (mkKbMap (mkDscMp entries)) annotatedTree).
;; A knob leaf is (mkTree (mkCTK spec startIndex) ()).
;; Owners are canonical NodeId paths: root (), children 1,2,... recursively.
;; All fields are append-only in depth-first, left-to-right constant order.
;;   $owner: stable NodeId assigned to a constant; $offset: current trit offset;
;;   $depth: number of trits allocated. Returns raw-map entries for the remaining slice.

(: ContinBuild Type)
(: mkContinBuild (-> Atom (List Atom) Number ContinBuild))

(= (continRawSlice $owner $offset $depth)
   (if (== $offset $depth)
       ()
       (cons ((mkDiscSpec 3) (mkContinTritField $owner $offset))
             (continRawSlice $owner (+ $offset 1) $depth))))

(= (continBuildNext (mkCEvalError $reason) $rest $path $index $step $exp $depth $treesRev $fieldsRev)
   (mkCEvalError $reason))
(= (continBuildNext (mkContinBuild $tree $fields $next) $rest $path $index $step $exp $depth $treesRev $fieldsRev)
     (continBuildChildren $rest $path (+ $index 1) $next $step $exp $depth
       (cons $tree $treesRev) (List.foldl cons-atom $fieldsRev $fields)))

;; Walk siblings in tree order. Reverse accumulators avoid copying prefixes.
(= (continBuildChildren $children $path $childIndex $start $step $exp $depth $treesRev $fieldsRev)
   (case $children
     ((() (mkContinBuild (reverse $treesRev) (reverse $fieldsRev) $start))
      ((cons $child $rest)
         (continBuildNext (continBuildTree $child (List.concat $path ($childIndex)) $start $step $exp $depth)
           $rest $path $childIndex $step $exp $depth $treesRev $fieldsRev))
      ($bad (mkCEvalError "InvalidTree")))))

;;    $tree: subtree to annotate;
;;    $path: current node path;
;;    $start: next flat index;
;;    $step/$exp/$depth: geometric trit-decoding parameters.
;;    Returns the annotated subtree, its raw map fields, and next index.

(= (continBuildNode $value (mkCEvalError $reason)) (mkCEvalError $reason))
(= (continBuildNode $value (mkContinBuild $children $fields $end))
   (mkContinBuild (mkTree (mkNode $value) $children) $fields $end))

(= (continBuildTree $tree $path $start $step $exp $depth)
   (case $tree
     (
      ((mkTree (mkNode $value) $children)
        (if (== (get-type $value) Number)
            (if (and (== $children ()) (isFiniteNumber $value))
                (mkContinBuild (mkTree (mkCTK (mkContinSpec $value $step $exp $depth) $start) ())
                  (continRawSlice (mkNodeId $path) 0 $depth) (+ $start $depth))
                (mkCEvalError "InvalidConstant"))
            (case (continBuildChildren $children $path 1 $start $step $exp $depth () ())
              (
                ((mkCEvalError $reason) (mkCEvalError $reason))
                ((mkContinBuild $builtChildren $fields $end)
                 (mkContinBuild (mkTree (mkNode $value) $builtChildren) $fields $end))
              )
            )
        )
      )
      ($bad (mkCEvalError "InvalidTree")))))

;;    $tree: numeric AST;
;;    $step: initial move size;
;;    $exp: same-direction step expansion;
;;    $depth: trit count per constant.
;;    Returns a complete mkRep or error.

(= (continBuildResult (mkCEvalError $reason)) (mkCEvalError $reason))
(= (continBuildResult (mkContinBuild $tree $fields $end))
   (mkRep (mkKbMap (mkDscMp $fields)) $tree))

(= (buildContinRepresentation $tree $step $exp $depth)
   (if (continSpecValid (mkContinSpec 0 $step $exp $depth))
       (case (continBuildTree $tree () 0 $step $exp $depth)
        (
          ((mkContinBuild $builtTree $fields $end) (mkRep (mkKbMap (mkDscMp $fields)) $builtTree))
          ((mkCEvalError $reason) (mkCEvalError $reason))
        )
       )
       (mkCEvalError "InvalidContinSpec")))

;; Canonicalizers return an ordinary tree or a tagged failure.
(= (buildContinScaffold (mkCEvalError $reason) $step $exp $depth)
   (mkCEvalError $reason))
(= (buildContinScaffold (mkTree $node $children) $step $exp $depth)
   (buildContinRepresentation (mkTree $node $children) $step $exp $depth))

;;   $tree: numeric AST. Returns a representation using defaults 1.0, 2.0, and 5.
(= (defaultContinRepresentation $tree) (buildContinRepresentation $tree 1.0 2.0 5))
