;; Exercise both domains with the same load order as moses.metta.
!(import! &self ../../deme/demeSpaceName.py)
!(import! &self ../../moses-imports)
!(import! &self ../../representation/tests/contin-test-helpers)

;; Build leaves without translating numeric values or labels.
(= (valueTree $value) (mkTree (mkNode $value) ()))
;; Keep operator names inside mkNode so live heads stay inert.
(= (opTree $op $children) (mkTree (mkNode $op) $children))
;; The same tree tests label lookup, constant broadcasting and nested arithmetic.
(= (linearTree)
   (opTree c_add ((opTree c_mul ((valueTree 2) (valueTree x))) (valueTree 1))))

;; Evaluate the same expression on two tables without resetting the Boolean cache.
!(assertEqual (evalContinTable (linearTree) (mkITable ((1 2 3)) (x)))
              (3.0 5.0 7.0))
!(assertEqual (evalContinTable (linearTree) (mkITable ((4 5 6)) (x)))
              (9.0 11.0 13.0))
!(assertEqual (evalContinTable (linearTree) (mkITable (()) (x))) ())

;; Rows with a zero numerator skip the logarithm. Other rows can fail independently.
(= (quotientTree)
   (opTree c_div ((valueTree x) (opTree c_log ((valueTree y))))))
!(assertEqual (evalContinTable (quotientTree) (mkITable ((0 1 2 0) (-1 -1 1 1)) (x y)))
              (0.0 (mkCEvalError "LogNonPositive") (mkCEvalError "DivisionByZero") 0.0))

;; Each successive factor excludes rows that have already reached zero or failed.
(= (productTree)
   (opTree c_mul ((valueTree x) (valueTree y) (valueTree z))))
;; A bad value is harmless only after a previous factor reached zero.
(= (productTable)
   (mkITable ((0 2 3 4 5) (bad 0 2 bad 3) (bad bad 2 0 2)) (x y z)))
!(assertEqual (evalContinTable (productTree) (productTable))
              (0.0 0.0 12.0 (mkCEvalError "NonNumeric") 30.0))

;; Inspect the actual reads before cache cleanup. Skipped rows must never enter the child columns.
!(assertEqual
   (let* (($_ (evalSubtree (preOrderExp (productTree) continLeaf) (continContext (productTable) (0 1 2 3 4))))
          ($ys (collapse (match &continSubtreeCache (subtree (mkRowSelection y $rows) $values) $rows)))
          ($zs (collapse (match &continSubtreeCache (subtree (mkRowSelection z $rows) $values) $rows)))
          ($_clear (resetContinSubtreeCache)))
      ($ys $zs))
   (((1 2 3 4)) ((2 4))))

;; A repeated label can serve different rows in two sibling products.
!(assertEqual
   (evalContinTable
      (opTree c_add ((opTree c_mul ((valueTree a) (valueTree x))) (opTree c_mul ((valueTree b) (valueTree x)))))
      (mkITable ((0 1) (1 0) (4 7)) (a b x)))
   (4.0 7.0))
!(assertEqual (continEval (opTree c_div ((valueTree 6) (valueTree 2))) ()) 3.0)
!(assertEqual (continEval (opTree c_mul ((valueTree 0) (opTree c_exp ((valueTree 1000))))) ()) 0.0)
!(assertEqual (continEval (opTree c_exp ((valueTree 1000))) ()) (mkCEvalError "NonFinite"))

;; Classic contin_eval keeps overflow in products and sums (interpreter.cc:131–154).
;; A zero first factor still skips the remaining operands.
!(assertEqual
   (evalContinTable (opTree c_mul ((valueTree x) (valueTree 1e308))) (mkITable ((2 -2 0)) (x)))
   ((py-call (builtins.float "inf")) (py-call (builtins.float "-inf")) 0.0))
!(assertEqual (continEval (opTree c_add ((valueTree 1e308) (valueTree 1e308))) ())
              (py-call (builtins.float "inf")))

;; Build a shared input for the parent operators in classic contin_eval (interpreter.cc:157–192).
;; Returns: A product that overflows before its parent evaluates it.
(= (overflowProduct) (opTree c_mul ((valueTree 1e308) (valueTree 2))))
!(assertEqual (continEval (opTree c_div ((valueTree 1) (overflowProduct))) ()) 0.0)
!(assertEqual (continEval (opTree c_div ((overflowProduct) (valueTree 2))) ()) (mkCEvalError "NonFinite"))
!(assertEqual (continEval (opTree c_log ((overflowProduct))) ()) (mkCEvalError "NonFinite"))
!(assertEqual (continEval (opTree c_exp ((overflowProduct))) ()) (mkCEvalError "NonFinite"))
!(assertEqual (isnan-math (continEval (opTree c_sin ((overflowProduct))) ())) True)
;; An infinite product times zero yields NaN. Only a zero product stops the fold.
!(assertEqual
   (let $product (opTree c_mul ((valueTree 1e308) (valueTree 2) (valueTree 0)))
     (isnan-math (continEval (opTree c_exp ($product)) ())))
   True)
!(assertEqual
   (continEval (opTree c_mul ((valueTree 1e308) (valueTree 2) (valueTree 0) (opTree c_log ((valueTree 0))))) ())
   (mkCEvalError "LogNonPositive"))

!(assertEqual (continEval (opTree c_add ((valueTree 0) (valueTree missing))) ()) (mkCEvalError "UnknownLabel"))
!(assertEqual (evalContinTable (valueTree missing) (mkITable ((1 2)) (x)))
              ((mkCEvalError "UnknownLabel") (mkCEvalError "UnknownLabel")))
!(assertEqual (collapse (match &continSubtreeCache (subtree $key $values) $values)) ())

;; The numeric cache must never consume a Boolean column with the same label.
!(assertEqual (evalSubtree x (mkITable ((True False)) (x)) 2) (True False))
!(assertEqual (evalContinTable (valueTree x) (mkITable ((3 4)) (x))) (3.0 4.0))
!(assertEqual (collapse (match &subtreeCache (subtree x $values) $values)) ((True False)))

;; Reconstruct a numeric candidate before scoring its columns.
!(assertEqual
   ;; The two settings address the original slope and bias only.
   (let* (($rep (testContinRep (linearTree) 1.0 2.0 1))
          ($tree (getCandidate $rep (mkInst (2 1)))))
      (evalContinTable $tree (mkITable ((1 2)) (x))))
   (3.0 6.0))

;; Missing or short columns previously made index-atom return no solution.
!(assertEqual (evalContinTable (valueTree y) (mkITable ((1 2) (9)) (x y))) (mkCEvalError "InvalidEnvironment"))
!(assertEqual (evalContinTable (valueTree y) (mkITable ((1 2)) (x y))) (mkCEvalError "InvalidEnvironment"))

;; No denominator column should be read when every numerator is zero.
!(assertEqual
   (let* (($_ (evalSubtree (preOrderExp (quotientTree) continLeaf)
                            (continContext (mkITable ((0 0) (bad bad)) (x y)) (0 1))))
          ($reads (collapse (match &continSubtreeCache (subtree (mkRowSelection y $rows) $values) $rows)))
          ($_clear (resetContinSubtreeCache)))
     $reads)
   ())

;; The denominator is active only for the two nonzero numerators (classic contin_eval, interpreter.cc:157-168).
!(assertEqual
   (let* (($table (mkITable ((0 1 2 0) (-1 -1 1 1)) (x y)))
          ($_ (evalSubtree (preOrderExp (quotientTree) continLeaf) (continContext $table (0 1 2 3))))
          ($reads (collapse (match &continSubtreeCache (subtree (mkRowSelection y $rows) $values) $rows)))
          ($_clear (resetContinSubtreeCache)))
     $reads)
   ((1 2)))

;; A failed exponential must pass through log without losing either neighboring row.
;; Classic contin_eval throws on exp(1000). The column evaluator reports NonFinite for that row.
!(assertEqual
   (evalContinTable (opTree c_log ((opTree c_exp ((valueTree x)))))
                    (mkITable ((0 1000 0)) (x)))
   (0.0 (mkCEvalError "NonFinite") 0.0))

;; Remove x and 2*x so recomputing 2*x+1 would read x again.
!(assertEqual
   (let* (($table (mkITable ((3)) (x)))
          ($_first (evalContinTable (linearTree) $table 1))
          ($firstRead (collapse (match &continSubtreeCache (subtree (mkRowSelection x (0)) $xs) $xs)))
          ((mkTree $root ($product $one)) (linearTree))
          ($productKey (mkRowSelection (preOrderExp $product continLeaf) (0)))
          ($_removeX (remove-atom &continSubtreeCache (subtree (mkRowSelection x (0)) $column)))
          ($_removeProduct (remove-atom &continSubtreeCache (subtree $productKey $productColumn)))
          ($tree (opTree c_add ((linearTree) (valueTree 1))))
          ($second (evalContinTable $tree $table 1))
          ($reads (collapse (match &continSubtreeCache (subtree (mkRowSelection x (0)) $values) $values))))
     ($firstRead $second $reads))
   (((3.0)) (8.0) ()))

;; Standalone bindings and tables can use the same label and row index as the fixed table.
!(assertEqual (continEval (linearTree) ((x 5))) 11.0)
!(assertEqual (continEval (linearTree) ()) (mkCEvalError "UnknownLabel"))
!(assertEqual (evalContinTable (linearTree) (mkITable ((4)) (x))) (9.0))
!(assertEqual (collapse (match &continEvalCache (subtree $key $values) $values)) ())
!(assertEqual
   (let $exp (preOrderExp (linearTree) continLeaf)
     (collapse (match &continSubtreeCache (subtree (mkRowSelection $exp (0)) $values) $values)))
   ((7.0)))

;; Direct scoring callers reset the cache before switching to another table of the same size.
!(resetContinSubtreeCache)
!(assertEqual (evalContinTable (linearTree) (mkITable ((6)) (x)) 1) (13.0))

;; The next optimization run starts without numeric subtree entries.
!(assertEqual
   (let $_ (resetDomainRunCaches (mkContinCtx (mkITable ((6) (13)) (x target)) squared_error 0))
     (collapse (match &continSubtreeCache (subtree $key $values) $values)))
   ())

;; A continuous instance must ignore an unrelated discrete cache entry.
;; With one Right step of size 1, the classic stepper moves 2 to 3.
!(assertEqual
   (let* (($spec (mkContinSpec 2.0 1.0 2.0 1))
          ($knob (mkCTK $spec 0))
          ($rep (mkRep (mkKbMap (mkContinMp (($spec $knob)))) (mkTree $knob ())))
          ($ctx (mkContinCtx (mkITable ((3.0)) (target)) squared_error 0))
          ($stale (quote (continCacheProbe (mkInst (2)) stale)))
          ($_add (add-atom &treeSpace $stale))
          ($built (collapse (getCandidate $rep continCacheProbe (mkInst (2)) $ctx)))
          ($_remove (remove-atom &treeSpace $stale)))
     $built)
   ((valueTree 3.0)))

;; A single factor supplies the whole product. A zero first factor skips the missing label.
!(assertEqual (continEval (opTree c_mul ((valueTree 3))) ()) 3.0)
!(assertEqual (continEval (opTree c_mul ((valueTree 0) (valueTree missing))) ()) 0.0)

;; A target-only table has no inputs. Every added coefficient starts at Stop.
!(assertEqual
   (let* (($root (valueTree 2.0))
          ($exemplar (mkExemplar $root (mkDemeId "1") () ()))
          ($context (mkContinCtx (mkITable ((2.0)) (target)) squared_error 0))
          ($demes (createSelectedDemes $exemplar 1 2 $context)))
     (map-atom $demes $deme
       (let* (($rep (getDemeRep $deme))
              ((mkRep (mkKbMap $map) $tree) $rep)
              ($inst (mkInst (createInitialInstance $map))))
         (getCandidate $rep (getDemeId $deme) $inst $context))))
   ((valueTree 2.0) (valueTree 2.0)))
