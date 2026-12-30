;; (: Tree (-> $a Type))
;; (: mkTree (-> (Node $a) (List (Tree $a)) (Tree $a)))
;; (: Node (-> $a Type))
;; (: mkNode (-> $a (Node $a)))

;; (: NullVertex (Tree $a))
;; (: mkNullVex (-> (List (Tree $a)) (Tree $a)))


;; (: getNodeValue (-> (Tree $a) (Node $a)))
(= (getNodeValue (mkNullVex $xs)) (Error (mkNullVex $xs) "Null Vertex has no value"))
(= (getNodeValue (mkTree $nodeValue $chl)) $nodeValue)

;; (: getChildren (-> (Tree $a) (List (Tree $a))))
(= (getChildren (mkTree (mkNode $r) $children)) $children)
(= (getChildren (mkNullVex $children)) $children)

;; (: updateChildren (-> (Tree $a) (List (Tree $a)) (Tree $a)))

(= (updateChildren (mkTree (mkNode $r) $oldChildren) $newChildren)
   (mkTree (mkNode $r) $newChildren))
(= (updateChildren (mkNullVex $oldChildren) $newChildren)
   (mkNullVex $newChildren))


;; (: preOrder (-> (Tree $a) $a))

;; quote guards: with the AND/OR/NOT eval clauses registered
;; (scoring/boolean-ops), bare (AND OR ...) tuples and var-headed ($r)
;; emissions would compile as calls in any file loaded after them.
(= (preOrder (mkTree (mkNode $r) ())) (if (once (is-member $r (quote (AND OR)))) (quote ($r)) $r))
(= (preOrder (mkKnob (mkNullVex $tree) $lsk $i)) ())
(= (preOrder (mkKnob (mkTree $node $children) $lsk $i)) (preOrder (mkTree $node $children)))
(= (preOrder (mkTree (mkNode $r) (cons $x $xs)))
     (let*
         (
           ($lc  (List.map preOrder (cons $x $xs)))
           ($lc' (List.filter (compose not isUnit) $lc))
           ;; (()   (println! (Root: $r Children: $lc Children': $lc')))
           ($exp (cons-atom $r $lc'))
         )
         $exp)
)

;; Unwrap discrete knobs here so the leaf converters receive only terminal nodes.
;; $tree -- Candidate subtree.
;; $leaf -- Function that converts a terminal tree.
;; Returns: A wrapped expression or a converted leaf.
(= (preOrderExp $tree $leaf)
   (case $tree
     (((mkTree (mkNode $op) (cons $first $rest))
       (let $args (childrenExp (cons $first $rest) $leaf)
         ;; A bare operator would run before the child columns are available.
         (quote ($op $args))))
      ((mkKnob $controlled $knob $index)
       ;; A continuous candidate must have resolved every knob before evaluation.
       (if (== $leaf continLeaf)
           (mkCEvalError "InvalidTree")
           (case $controlled
             (((mkNullVex $hidden) ())
              ((mkTree $node $children) (preOrderExp $controlled $leaf))))))
      ($terminal ($leaf $terminal)))))

;; Drop empty knob placeholders while preserving the order of the remaining children.
;; $children -- Child trees in evaluation order.
;; $leaf -- Function that converts a terminal tree.
;; Returns: The nonempty child expressions in tree order.
(= (childrenExp $children $leaf)
   (filter-atom (map-atom $children $child (preOrderExp $child $leaf)) $exp (!= $exp ())))

(= (preOrderDebug (mkTree (mkNode $r) ())) (if (once (is-member $r (quote (AND OR)))) (quote ($r)) $r))
(= (preOrderDebug (mkNullVex $knobs))
   (let*
     (
      ($lc (List.map preOrderDebug $knobs))
      ($lcE (List.listToExpr $lc))
      ($exp (map-atom $lcE $l $l))
      ($expn (union-atom $exp (-|)))
     )
     (cons-atom |- $expn)
   )
)
(= (preOrderDebug (mkTree (mkNode $r) (cons $x $xs)))
     (let*
         (
           ($lc  (List.map preOrderDebug (cons $x $xs)))
           ($lcE (List.listToExpr $lc))
           ;; (()   (println! (Root: $r Children: $lc Children': $lc' Expression: $lcE)))
           ($exp (cons-atom $r $lcE))
         )
         $exp)
)


;; (: buildTree (-> $a (Tree $a)))

(= (buildTree $expr)
        (if (== (get-metatype $expr) Expression)
            (let* ((($head $tail) (decons-atom $expr))
                   ($isEnum (and (== $head mkEnum) (== (size-atom $tail) 1))))
              (if $isEnum
                  (mkTree (mkNode $expr) ())
                  (mkTree (mkNode $head) (map buildTree $tail))))
            ;; A natural True/False is a constant, but as a Grounded atom it matches neither
            ;; arm of the reduct's classifiers and gets dropped -- (AND A False) reduced to A.
            ;; Normalise here, the one place an expression becomes a Tree. Inlined because
            ;; tree.metta imports nothing: a call to general-helpers would compile as data.
            (mkTree (mkNode (if (== $expr True) TRUE (if (== $expr False) FALSE $expr))) ())
        )
            )


;; (: cleanTree (-> (Tree $a) (Tree $a)))

(= (cleanTree $tree)
    (let*
        (
          ($preordered (preOrder $tree))
          ;; ($_ (println! (Preordered: $preordered)))
          ($reduced (reduce-to $preordered))
          ;; ($_ (println! "After Reduce"))
          ;; ($_ (println! (Reduced: $reduced)))
          )
        (buildTree $reduced))
    )

;; Get an id of a certain node. And (0) if the root node.
;; Example:
;;    Id of A in the (AND (OR (AND A B))) => (1 1 1)
;;    Id of (AND A B) in the (AND (OR (AND A B))) => (1 1)
;; Params:
;;   $tree: The full tree to search
;;   $targetTree: The target tree to find the ID of.
;; Returns:
;;   NodeId: The id of the targetTree if found.

;; (: getNodeId (-> (Tree $a) (Tree $a) NodeId))
;; (: getNodeId (-> (Tree $a) (Tree $a) NodeId NodeId))
(= (getNodeId $tree $targetTree) (getNodeId $tree $targetTree (mkNodeId (0))))

(= (getNodeId $tree $targetTree (mkNodeId $parentIdx))
    (if (== $tree $targetTree)
        (mkNodeId $parentIdx)
        (chain (getChildren $tree) $children
        (chain (List.index $children $targetTree) $targetIdx
        (if (== $targetIdx -1)
            (chain (List.foldl applyGetNodeId ($targetTree (mkNodeId $parentIdx) (mkNodeId (-1)) 1) $children) $state
              (let ($_ $__ $nodeId $iter) $state $nodeId))
            (if (== $parentIdx (0)) ;; If parentIdx is (0) don't include it in the index.
                (mkNodeId ((+ 1 $targetIdx)))
                (mkNodeId (concatT $parentIdx ((+ 1 $targetIdx))))))))))

;; Fold step of getNodeId (used with List.foldl over the children).
;; State: ($targetTree (mkNodeId $parentIdx) $accId $iter); $accId stays (mkNodeId (-1)) until a match.

;; (: applyGetNodeId (-> (Tree $a) ((Tree $a) NodeId NodeId Number) ((Tree $a) NodeId NodeId Number)))

(= (applyGetNodeId $currTree ($targetTree (mkNodeId $parentIdx) $accId $iter))
    (if (== $accId (mkNodeId (-1)))
        (chain (getNodeId $currTree $targetTree (mkNodeId ($iter))) $nodeId
        (chain (if (== $parentIdx (0)) (mkNodeId $idx) (mkNodeId (concatT $parentIdx $idx))) $newId ;; If parentIdx (0) don't include it in the index.
          (let (mkNodeId $idx) $nodeId
            (if (== $idx (-1))
                ($targetTree (mkNodeId $parentIdx) $nodeId (+ 1 $iter))
                ($targetTree $nodeId $newId (+ 1 $iter))))))
        ($targetTree (mkNodeId $parentIdx) $accId (+ 1 $iter))))

;; Finds the NodeId of a subtree within the children of a target node.
;; Params:
;;   $tree: - The full tree to search.
;;   $targetId: - ID of the target node.
;;   $subtree: - The subtree to locate among the target node's children.
;;   $iter: - index to check children, increments recursively.
;; Returns:
;;   NodeId - The NodeId of the Subtree

;; (: getSubtreeId (-> (Tree $a) NodeId (Tree $a) Number NodeId))

(= (getSubtreeId $tree (mkNodeId $targetId) $subtree $iter)
   (let*
     (
       ($targetNode (getNodeById $tree (mkNodeId $targetId)))
       ($children   (getChildren $targetNode))
       ($currNode   (List.getByIdx $children $iter))
     )
     (if (== $currNode $subtree)
         (let*
           (
             ($index (+ $iter 1))
             ($idOfSubtree (concatT $targetId ($index)))
           )
           (mkNodeId $idOfSubtree))
         (getSubtreeId $tree (mkNodeId $targetId) $subtree (+ $iter 1)))))

;; Retrieves the children list of a node identified by its NodeId.
;; Params:
;;   $tree: - The full tree to search.
;;   $id: - ID of the target node.
;; Returns:
;;   (List (Tree $a)) - The list of children of the target node.

;; (: getChildrenById (-> (Tree $a) NodeId (List (Tree $a))))

(= (getChildrenById $tree (mkNodeId $id))
   (let $targetNode (getNodeById $tree (mkNodeId $id))
     (getChildren $targetNode)))

;; Creates a new tree with a node inserted above the given tree as its parent.
;; Params:
;;   $tree: - The original tree to be placed as a child.
;;   $node: - The new node to become the root, wrapping $tree.
;; Returns:
;;   (Tree $a) - A new mkTree with $node as the root and $tree as its only child.

;; (: insertAbove (-> (Tree $a) (Node $n) (Tree $a)))

(= (insertAbove $tree $node)
   (mkTree $node (cons $tree ()))
)

;; Replaces a subtree at a specific NodeId with a new subtree.
;; Params:
;;   $tree: - The tree to modify.
;;   $id: - ID of the node to be replace.
;;   $newSubtree: - The new subtree to insert.
;; Returns:
;;   (Tree $a) - The updated tree with $newSubtree at $id.
;;(: replaceNodeById (-> (Tree $a) NodeId (Tree $a) (Tree $a)))
(= (replaceNodeById $tree (mkNodeId $id) $newSubtree)

   ;; If no more id or targetTree is root.
   (if (or (== $id ()) (== (mkNodeId $id) (mkNodeId (0)))) ;; Without the mkNodeId constructor the interpreter treats the () and (0) as different types.
       $newSubtree
       (let* ((($headId $tailId) (decons-atom $id))
              ($children (getChildren $tree))
              ($childToUpdate (List.getByIdx $children (- $headId 1)) )
              ($updatedChild
                 (if (== $tailId ())
                     $newSubtree
                     (replaceNodeById $childToUpdate (mkNodeId $tailId) $newSubtree)))
              ($newChildren
                 (List.replaceAt $children (- $headId 1) $updatedChild)))
         
         (updateChildren $tree $newChildren))))

;; Appends a child to a target node's children and returns the updated tree and child's NodeId.
;; Parameters:
;;   $tree: - The tree to modify.
;;   $target: - ID of the target node
;;   $child: - The new child to append.
;; Returns:
;;   ((Tree $a) NodeId) - Tuple of updated tree and NodeId of the new child.
;;(: appendChild (-> (Tree $a) NodeId (Tree $a) ((Tree $a) NodeId)))
(= (appendChild (mkNullVex ()) $targetId $child) ($child (mkNodeId (0))))
(= (appendChild (mkNullVex (cons $x $xs)) $targetId $child) (Error (mkNullVex (cons $x $xs)) "Null vertex can't have more than one child"))
(= (appendChild (mkTree $node $children) (mkNodeId $target) $child)
   (let*
      (
        ( $tree (mkTree $node $children))
        ( $targetNode (getNodeById $tree (mkNodeId $target)))
        ( $childrenTgt (getChildren $targetNode))
        ( $updatedChildrenTgt (List.append $child $childrenTgt))
        ( $childIndex (List.length $updatedChildrenTgt))

        ;; Comparison has to be in mkNodeId constructor because if not,
        ;;    when the expression size is different so will the type and
        ;;    cause bad type error sometimes. For example, (2 3) 's type
        ;;    is (Number Number) and (0) 's type is (Number) hence the
        ;;    interpreter throws a bad type error.
        ( $idOfChild (if (== (mkNodeId $target) (mkNodeId (0))) ($childIndex) (concatT $target ($childIndex))))
        ( $newTargetSubtree (updateChildren $targetNode $updatedChildrenTgt))
        ( $updatedTree (replaceNodeById $tree (mkNodeId $target) $newTargetSubtree))
      )
    ($updatedTree (mkNodeId $idOfChild))))

;; getChildrenByIdx -- retrieve children of a tree using index values

;; (: getChildrenByIdx (-> (Tree $a) Number (List (Tree $a))))

(= (getChildrenByIdx $tree $idx)
        (case $tree
            (((mkTree (mkNode $r) $childrenTgt) (List.getByIdx $childrenTgt $idx))
              ((mkNullVex $childrenTgt) (List.getByIdx $childrenTgt $idx))
              ($else (Error (Node not found or invalid))))))


;; (: insertNodeAtPosition (-> (Tree $a) NodeId (Node $n) (Tree $a)))

(= (insertNodeAtPosition $tree (mkNodeId $id) $newNode)
   (if (or (== $id ()) (== (mkNodeId $id) (mkNodeId (0))))
       (mkTree $newNode (cons $tree ()))
       (let* (
               ($oldNode (getNodeById $tree (mkNodeId $id)))
               ($newSubtree (mkTree $newNode (cons $oldNode ())))
             )
             (replaceNodeById $tree (mkNodeId $id) $newSubtree))))
;; check if tree is empty

;; (: isEmpty (-> (Tree $a) Bool))

(= (isEmpty $tree)
    (case $tree
        (((mkNullVex ()) True)
        ($else False))))
        
;; check if tree is null vertex 

;; (: isNullVertex (-> (Tree $a) Bool))

(= (isNullVertex $tree)
    (case $tree
        (((mkNullVex $children) True)
         ($else False))))

;; Takes a tree and decides if the node is an argument or not.
;; An argument is anything that's not an operator or a null vertex.

;; (: isArgument (-> (Tree $a) Bool))

(= (isArgument (mkNullVex $x)) False)
(= (isArgument (mkTree (mkNode $x) $children))
   ;; TRUE/FALSE are constants, not data columns, and must carry NO complexity: it feeds
   ;; the penalised score, the cScoreExpr< tie-break, removeDominated and resizeMetapop, so
   ;; counting one silently steers the search. Measured: parity3 lost two of three seeds.
   (and (not (once (is-member $x (quote (AND OR NOT TRUE FALSE)))))
        (== $children ())))

;; A function to calculate the complexity of a tree.
;;  The complexity of a tree is the number of arguments it contains.
;;  That means, ANDs, ORs and NOTs have no complexity. 
;; Knobs, or null vertices aren't included in the complexity calculation.

;; (: treeComplexity (-> (Tree $a) Number))

(= (treeComplexity (mkNullVex $x)) 0)
;; A probed root can carry an embedded knob; without this clause the call
;; fails silently and the representation build dies downstream.
(= (treeComplexity (mkKnob $inner $lsk $i)) (treeComplexity $inner))
(= (treeComplexity (mkTree (mkNode $a) $children)) ;; AND, OR and NOT have no complexity
   (let $zeroProduct
     (if (and (== $a times) (!= $children ()))
         (let (cons $first $_) $children
           (unify $first (mkTree (mkNode $factor) ())
             (if (== (get-type $factor) Number) (<= (abs-math $factor) 0.0) False)
             False))
         False)
     (if (or (unify $a (mkEnum $_) True False) $zeroProduct)
         0
         (+ (case $a
              ((True 0) (False 0)
               (div 1) (log 1) (exp 1) (sin 1) (rand 1) (equ 1) (cond 1)
               ($other (if (isArgument (mkTree (mkNode $a) $children)) 1 0))))
            (List.sum (List.map treeComplexity $children))))))

;; NOTE: for future use -- a function to determine the alphabet size of a given tree for computation of complexity ratio
;; takes a truth table and adds 3 (for AND,. OR and NOT) to the number of input labels

;; (: alphabetSize (-> (ITable $a) Number))

(= (alphabetSize (mkITable $rows $labels)) 
    (+ 3 (- (List.length $labels) 1)))                   

;; extract labels from a tree structure as list of symbols

;; (: extractArgs (-> (Tree $a) (List Symbol)))

(= (extractArgs (mkTree (mkNode $node) $children))
    (if (once (is-member $node (quote (AND OR NOT))))
        (extractArgsFromList $children)         ;; if it's an operator, collect args from children
        (cons $node ())))                       ;; else it's a literal, return it in a singleton list
    

;; apply the above function recursively across the tree's children

;; (: extractArgsFromList (-> (List (Tree $a)) (List Symbol)))

(= (extractArgsFromList $children)
    (let $argLists (List.map extractArgs $children)
        (List.flatten $argLists)))

;; treeFtsIndices -- extract integer indices of literals used in a tree
(= (treeFtsIndices $exemplar $labels)
    (let $exemplarLabels (extractArgs $exemplar)
        (map-atom $exemplarLabels $arg (List.index $labels $arg))))


(= (pruneExemplar $exemplar $argSet)
    (foldl-atom $argSet $exemplar $acc $arg (removeLiteral $acc $arg)))   
    

;; (: removeLiteral (-> (Tree $a) Symbol (Tree $a)))

(= (removeLiteral (mkTree (mkNode $node) $children) $symbol)
    (if (once (is-member $node (quote (AND OR NOT))))
        (mkTree (mkNode $node) (List.mapOverArg removeLiteral $children $symbol))
        (if (== $node $symbol)
            ()
            (mkTree (mkNode $node) ()))))
