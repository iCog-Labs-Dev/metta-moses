!(bind! &treeSpace (new-space))
;; Retained only for signature compatibility: scoreTree still accepts a cache
;; space argument, but scoring is now memoized entirely in &subtreeCache below.
;; &bscoreCache is no longer read or written.
!(bind! &bscoreCache (new-space))
;; Subtree-level (columnar) score cache: (subtree <canonicalExpr> <bool-vector>)
;; entries for operator nodes AND label leaves. Keyed by the symbolic
;; expression, so identical subtrees across candidates share an entry. Every
;; subtree — including each tree's root — is memoized here, making this the
;; sole score memo. Persists for the whole run (a run scores one fixed table);
;; it is NOT cleared per generation, mirroring the old &bscoreCache lifetime.
!(bind! &subtreeCache (new-space))

;; A run shares numeric columns across candidates on one fixed feature table.
!(bind! &continSubtreeCache (new-space))

;; Standalone tables and bindings must leave the run's columns intact.
!(bind! &continEvalCache (new-space))

;; Complete candidate scores are cached separately from Boolean subtree values
;; so actual-evaluation accounting can distinguish a new scorer call from reuse
;; of an already scored program. The scoring context is part of the key because
;; one tree can score differently for another table, horizon, or ratio.
!(bind! &candidateScoreCache (new-space))

;; Return a cached complete-program score for this context, or () on a miss.
(= (cachedCandidateScore $context $tree)
   (let $matches
        (collapse
          (match &candidateScoreCache
                 (candidateScore $context $tree $score)
                 $score))
     (if (== $matches ()) () (car-atom $matches))))

;; Store a complete-program score only when the context/tree key is new.
(= (cacheCandidateScore $context $tree $score)
   (if (== (cachedCandidateScore $context $tree) ())
       (add-atom &candidateScoreCache
                 (candidateScore $context $tree $score))
       True))

;; Remove every atom from a cache space. Collapse the matches first, then
;; remove: never change the space while match iterates it. (clearSpace in
;; general-helpers removes inside get-atoms, so it is not used here.)
(= (emptySpace $space)
   (let $entries (collapse (match $space $e $e))
     (map-atom $entries $e (remove-atom $space $e))))

;; Empty the candidate-score cache. Callers ignore the result.
(= (resetCandidateScoreCache) (emptySpace &candidateScoreCache))

;; Empty the subtree cache. A run scores ONE fixed table, and every entry is
;; valid only for that table -- call this before scoring against a DIFFERENT
;; table in the same process (e.g. a test file exercising two tables).
(= (resetSubtreeCache) (emptySpace &subtreeCache))

;; Clear numeric columns before a new run or a direct switch to another feature table.
;; Returns: The removal results, which callers ignore.
(= (resetContinSubtreeCache) (emptySpace &continSubtreeCache))
