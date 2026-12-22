;; importing constants -- a suitable value for each of these has to be determined based on experiment
; !(bind! MIN-POOL-SIZE 250) ;; this is copied from the c++ implementation -- XXX a values that works best for the current implementation should be found by experrimentation??
; !(bind! COMP-TEMP 6.0)
; !(bind! CAP-COEF 50)

;; Exemplar type
(: Exemplar (-> $a Type))
(: mkExemplar (-> (Tree $a) DemeId Cscore BehavioralScore (Exemplar $a)))

;; resizeMetapop -- resizes the metapopulation. It reads these params:
;;      nToKeep               -- the number of top exemplars that are exempt from removal
;;      minPoolSize           -- protects the metapopulation against excessive trimming
;;      complexityTemperature -- gives the range of scores that the selection is likely to keep
;;      capCoef, genCount     -- give the maximum population size (capSize), so that RAM use stays bounded

;; Compute the useful score range
;; (: usefulScoreRange (-> Number Number))
(= (usefulScoreRange $compTemp) (/ (* $compTemp 30.0) 100.0))

;; Identifies culled candidates by filtering out surviving individuals
;; from the pre-resize metapopulation.
(= (findCulledCandidates () $surviving) ())
(= (findCulledCandidates (cons $cand $rest) $surviving)
   (if (once (is-member $cand $surviving))
       (findCulledCandidates $rest $surviving)
       (cons $cand (findCulledCandidates $rest $surviving))))

;; (: resizeMetapop (-> (OS (Exemplar $a)) (OS (Exemplar $a))))
(= (resizeMetapop (cons $exemplar $rest))
    (let ($size $capSize) ((OS.length (cons $exemplar $rest)) (int (capSize (param capCoef) (param genCount)))) ;; bind two variables with two function calls
        (if (<= $size (param minPoolSize))
            (cons $exemplar $rest)
            (let*
              (
               ((mkExemplar $tree $demeId $cScore $bScore) $exemplar) ;; exemplar with the best score

               ($topScore (getPenScore $cScore))
               ($worstScore (- $topScore (usefulScoreRange (param complexityTemperature))))
               ;; ($_ (println! (TopScore: $topScore)))
               ;; ($_ (println! (WorstScore: $worstScore)))

               ($reducedMetapop (getBetterCandidates (cons $exemplar $rest) $worstScore))
               ($popSize (OS.length $reducedMetapop))
               ($surviving (if (<= $popSize $capSize)
                               $reducedMetapop
                               (cullAtRandom $reducedMetapop (param nToKeep) (- $popSize $capSize))))
               ;; Identify culled candidates and evict their pairwise distance entries
               ;; from &dstCache when caching is enabled to prevent unbounded cache growth.
               ($culled (if (== (param diversityCache) True)
                            (findCulledCandidates (cons $exemplar $rest) $surviving)
                            ()))
               ($_ (if (== (param diversityCache) True)
                       (eraseCandidateSeqFromDstCache $culled)
                       ()))
              )
              $surviving
           ))))
;;TODO: for large minPoolSize if the returned resizedMetapop size is less than minPoolSize we may still need to add random candidates to reach minPoolSize

;; Calculates the cap size from the number of generations, as the C++ code does.
;; (: capSize (-> Number Number Number))
(= (capSize $capCoef $genCount)
    (* (* $capCoef (+ $genCount 250)) (+ 1 (* 2 (exp (/ (* -1 $genCount) 500))))))

;; getBetterCandidates -- returns the leading members whose penalized score is at least $worstScore.
;; The input is sorted, so the recursion stops at the first worse member.
;; (: getBetterCandidates (-> (OS (Exemplar $a)) Number (OS (Exemplar $a))))
(= (getBetterCandidates () $score) ())
(= (getBetterCandidates (cons (mkExemplar $tree $demeId $cScore $bScore) $rest) $worstScore)
    (if (>= (getPenScore $cScore) $worstScore)
        (cons (mkExemplar $tree $demeId $cScore $bScore) (getBetterCandidates $rest $worstScore))
        ()))

;; cullAtRandom -- keeps the top $offset exemplars and removes $nToRemove of the others at random.
;; This gives poor candidates a chance to survive.
;; (: cullAtRandom (-> (OS (Exemplar $a)) Number Number (OS (Exemplar $a))))
(= (cullAtRandom (cons $exemplar $rest) $offset $nToRemove)
   (let $popSize (OS.length (cons $exemplar $rest))
    (if (and (> $popSize $offset) (> $nToRemove 0))
        (let*
          (
           ;; ($_ (println! (NToRemove: $nToRemove)))
           ;; ($_ (println! (Offset: $offset Popsize: $popSize)))
           ($index (- (py-call (random.randint $offset $popSize)) 1))
           ($newPop (OS.removeByIdx (cons $exemplar $rest) $index))
          )
          (cullAtRandom $newPop $offset (- $nToRemove 1))
        )
        (cons $exemplar $rest))))

;; Compares two exemplars based on their Cscores, returning L if the first is less, E if equal, or G if greater.
;; Params:
;;   (Exemplar $a): First exemplar 
;;   (Exemplar $a): Second exemplar 
;; Return: L (less), E (equal), or G (greater)
;; (: compareExemplar (-> (Exemplar $a) (Exemplar $a) Atom))
(= (compareExemplar 
        (mkExemplar $tree1 $demeId1 $cscore1 $bscr1)
        (mkExemplar $tree2 $demeId2 $cscore2 $bscr2))
   (if (apply < $cscore1 $cscore2) L
       (if (== $tree1 $tree2) E G))) ;; If they are the same tree, they will have the same $cscore

;; Extract BScore from Exemplar
;; Params:
;;   (Exemplar $a): exemplar 
;; Return: $bscore
;; (: getExemplarBScore (-> (Exemplar $a) BehavioralScore))
(= (getExemplarBScore (mkExemplar $tree $demeId $cscore $bscore)) $bscore)

;; Recompute the archive scores after promotion without rerunning the trees.
;; Classic reference: moses/metapopulation/merging.cc, metapopulation::rescore.
;;
;; Parameters
;;   $metaPop - Archive of exemplars with saved behavioral vectors and composite scores.
;;   $weights - Updated training weights in the same CTable order as those vectors.
;; Returns exemplars in input order with new raw and penalized scores. Each tree, deme ID,
;; and vector is preserved. The boosted merge puts the results in score order before resizing.
(= (rescoreMetapop $metaPop $weights)
   (map-atom $metaPop (mkExemplar $tree $demeId $cscore $bscore)
     (let $score (setRawScore $cscore (sumBScore $bscore $weights))
       (mkExemplar $tree $demeId $score $bscore))))

;; Extract PenScore from Exemplar
;; Params:
;;   (Exemplar $a): exemplar 
;; Return: $penScore
;; (: getExemplarPenScore (-> (Exemplar $a) Number))
(= (getExemplarPenScore (mkExemplar $tree $demeId $cscore $bscore)) (getPenScore $cscore))

;; Extract Cscore from Exemplar
;; Params:
;;   (Exemplar $a): exemplar 
;; Return: $cscore
;; (: getExemplarCscore (-> (Exemplar $a) Cscore))
(= (getExemplarCscore (mkExemplar $tree $demeId $cscore $bscore)) $cscore)

;; Extract Tree from Exemplar
;; Params:
;;   (Exemplar $a): exemplar 
;; Return: $tree
;; (: getExemplarTree (-> (Exemplar $a) (Tree $a)))
(= (getExemplarTree (mkExemplar $tree $demeId $cscore $bscore)) $tree)
