;; Every table below is an (mkITable <columns> <labels>) in COLUMN-major form:
;; the payload's i-th sublist is the whole column of the i-th label, one cell per
;; data row, and the last sublist is the Out column.

;; 3-Bit Parity: Output is True if the number of True inputs is odd. Labels: X1, X2, X3, Out
;; Example: (XOR X1 X2 X3) => (OR (AND A (NOT B) (NOT C)) (AND (NOT A) B (NOT C)) (AND (NOT A) (NOT B) C) (AND A B C))
(= (parity3) (mkITable
              ((False False False False True True True True)
               (False False True True False False True True)
               (False True False True False True False True)
               (False True True False True False False True))
              (X1 X2 X3 Out)))

;; 3-Bit Parity with sample weights: carries sample weights (Weight column).
;; Evaluates identical logic to parity3, but each sample carries a weight.
;; Classic C++ Reference: moses/main/table-problems.cc#L79-L85 (--score-weight)
(= (weightedParity3) (mkITable
                      ((False False False False True True True True)
                       (False False True True False False True True)
                       (False True False True False True False True)
                       (1.0 1.0 1.0 1.0 2.0 2.0 2.0 2.0)
                       (False True True False True False False True))
                      (X1 X2 X3 Weight Out)))

;; Example: (XOR X1 X2 X3 X4) => (OR (AND A (NOT B) (NOT C) (NOT D)) (AND (NOT A) B (NOT C) (NOT D)) (AND (NOT A) (NOT B) C (NOT D)) (AND (NOT A) (NOT B) (NOT C) D) (AND (NOT A) B C D) (AND A (NOT B) C D) (AND A B (NOT C) D) (AND A B C (NOT D)))
(= (parity4) (mkITable
              ((False False False False False False False False True True True True True True True True)
               (False False False False True True True True False False False False True True True True)
               (False False True True False False True True False False True True False False True True)
               (False True False True False True False True False True False True False True False True)
               (False True True False True False False True True False False True False True True False))
              (X1 X2 X3 X4 Out)))

;; Logic: Output is 1 if any input is 1
;; Example: (OR X1 X2 X3)
(= (disjunction3) (mkITable
                   ((False False False False True True True True)
                    (False False True True False False True True)
                    (False True False True False True False True)
                    (False True True True True True True True))
                   (X1 X2 X3 Out)))



;; 3-Bit Majority: Output is True if more than half (2 or 3) inputs are True. Labels: A, B, C, Out
;; Example: (OR (AND A B) (AND A C) (AND B C))
(= (majority3) (mkITable
                ((False False False False True True True True)
                 (False False True True False False True True)
                 (False True False True False True False True)
                 (False False False True False True True True))
                (A B C Out)))

;;Example: (OR (AND X1 X2 X3) (AND X1 X2 X4) (AND X1 X2 X5) (AND X1 X3 X4) (AND X1 X3 X5) (AND X1 X4 X5) (AND X2 X3 X4) (AND X2 X3 X5) (AND X2 X4 X5) (AND X3 X4 X5))
(= (majority5) (mkITable
                ((False False False False False False False False False False False False False False False False True True True True True True True True True True True True True True True True)
                 (False False False False False False False False True True True True True True True True False False False False False False False False True True True True True True True True)
                 (False False False False True True True True False False False False True True True True False False False False True True True True False False False False True True True True)
                 (False False True True False False True True False False True True False False True True False False True True False False True True False False True True False False True True)
                 (False True False True False True False True False True False True False True False True False True False True False True False True False True False True False True False True)
                 (False False False False False False False True False False False True False True True True False False False True False True True True False True True True True True True True))
                (X1 X2 X3 X4 X5 Out)))

;; 3-Bit Multiplexer: - Input 1 is Address (Addr)
;;                    - Input 2 is Data 0 (D0)
;;                    - Input 3 is Data 1 (D1)
;;                  If Addr is False, Output is D0. If Addr is True, Output is D1.
;; Example: (OR (AND (NOT Addr) D0)  ;; The "Else" case (Address is 0)
;;              (AND Addr D1))        ;; The "Then" case (Address is 1)
(= (mux3) (mkITable
           ((False False False False True True True True)
            (False False True True False False True True)
            (False True False True False True False True)
            (False False True True False True False True))
           (Addr D0 D1 Out)))

;; Two bits (A0, A1) decide which of the four data bits (D0..D3) passes through.
;; Example: (OR
;;              (AND (NOT A0) (AND (NOT A1) D0))  ;; Address 00 -> D0
;;              (AND (NOT A0) A1 D1)              ;; Address 01 -> D1
;;              (AND A0 (NOT A1) D2)              ;; Address 10 -> D2
;;              (AND A0 A1 D3))                   ;; Address 11 -> D3
(= (mux6) (mkITable
           ((False False False False False False False False False False False False False False False False False False False False False False False False False False False False False False False False True True True True True True True True True True True True True True True True True True True True True True True True True True True True True True True True)
            (False False False False False False False False False False False False False False False False True True True True True True True True True True True True True True True True False False False False False False False False False False False False False False False False True True True True True True True True True True True True True True True True)
            (False False False False False False False False True True True True True True True True False False False False False False False False True True True True True True True True False False False False False False False False True True True True True True True True False False False False False False False False True True True True True True True True)
            (False False False False True True True True False False False False True True True True False False False False True True True True False False False False True True True True False False False False True True True True False False False False True True True True False False False False True True True True False False False False True True True True)
            (False False True True False False True True False False True True False False True True False False True True False False True True False False True True False False True True False False True True False False True True False False True True False False True True False False True True False False True True False False True True False False True True)
            (False True False True False True False True False True False True False True False True False True False True False True False True False True False True False True False True False True False True False True False True False True False True False True False True False True False True False True False True False True False True False True False True)
            (False False False False False False False False True True True True True True True True False False False False True True True True False False False False True True True True False False True True False False True True False False True True False False True True False True False True False True False True False True False True False True False True))
           (A0 A1 D0 D1 D2 D3 Out)))


;; Matches classic MOSES: best_possible_score() for `logical_bscore`/clean
;; boolean truth tables is just 0 (sum of zeros, one zero per row -- no
;; misclassifications). The complexity-penalty business is per-candidate,
;; not part of the termination target. CSV input takes the same code
;; path; if the table is noisy (duplicate input rows with conflicting
;; targets), 0 will be unreachable and the algorithm will instead
;; terminate via `maxGen`.
(= (getBestPossibleScore) 0)

;; Return the ITable to evolve against. If --inputFile is set, load it from
;; a CSV via the Python helper; otherwise dispatch to the demo problem
;; function whose name is in (param problem).
;;
;; For precision, bare pre selects parity3 and (pre $demo) names another demo.
(= (resolve-itable)
   (if (== (param inputFile) "")
       (let $p (case (param problem)
                 ((pre parity3)
                  ((pre $demo) $demo)
                  ($other $other)))
         ($p))
       (let $sexpr (py-call (csv_helper.load_boolean_table (param inputFile) (param targetFeature) (param scoreWeight)))
            (parse $sexpr))))

;; ============================================================
;;  Top-level MOSES entry point.
;;
;;  Zero-argument entry point:
;;
;;      !(moses)
;;
;;  Override any knob from the command line:
;;
;;      sh run.sh moses.metta -s \
;;          --problem=parity3 --maxGen=20 --nDeme=2 \
;;          --fsAlgo=smd --optAlgo=hc --capCoef=80
;;
;;  Inspect every recognized knob:
;;
;;      sh run.sh moses.metta -s --help
;; ============================================================
;; Route by CONFIGURATION: an ACTION run is configured iff (param
;; fitness) is non-empty (set via --fitness=<fn> or an in-script
;; set-param); a TABLE run is configured iff a demo `problem` symbol or a
;; CSV `inputFile` was supplied. Exactly one of the two must hold:
;;   both    -> loud error + help (no silent precedence)
;;   neither -> help
;;   action  -> (mosesRunWith actionContext)   table -> (moses-run)
;; The action route first refuses loudly when the knob vocabulary is
;; missing: with an empty actions every deme is knobless, so the run would
;; print its generations and silently produce no result. perceptions MAY
;; legitimately be (): an experiment with no perceptions builds
;; action-only knobs (sampleActionPerms returns the bare action list,
;; representation/build-action.metta), so only actions is mandatory. The
;; error path halts the process.
(= (moses)
   (let* (($actionConfigured (!= (param fitness) ()))
          ($tableConfigured  (not (and (== (param problem)   ())
                                       (== (param inputFile) "")))))
     (if (and $actionConfigured $tableConfigured)
         (bothConfiguredErrorAndExit)
         (if $actionConfigured
             (let $_vocabGuard (if (== (param actions) ())
                                   (missingActionVocabErrorAndExit)
                                   ())
               (mosesRunWith actionContext))
             (if $tableConfigured
                 (moses-run)
                 (noProblemHelpAndExit))))))

;; Shown when BOTH an action fitness and a table problem are configured:
;; there is no meaningful precedence between them, so the run refuses loudly
;; instead of silently picking one.
(= (bothConfiguredErrorAndExit)
   (let*
      (
        ($_ (println! ""))
        ($_ (println! "Error: both an action fitness and a table problem are configured; unset one."))
        ($_ (println! "  action route: --fitness=<fn>   (or !(set-param fitness <fn>))"))
        ($_ (println! "  table route:  --problem=<name> / --inputFile=<csv>"))
        ($_ (print-help-and-exit))
      )
      ()))

;; Shown when (moses) is invoked with neither a table problem (--problem= /
;; --inputFile=) nor an action fitness (--fitness=). Falls through to
;; the standard --help dump so the user sees every knob and value.
(= (noProblemHelpAndExit)
   (let*
      (
        ($_ (println! ""))
        ($_ (println! "No problem specified."))
        ($_ (println! "For a boolean table run, pass --problem=<name>, e.g.:"))
        ($_ (println! "    sh run.sh moses.metta -s --problem=parity3"))
        ($_ (println! "or programmatically:  !(set-param problem parity3)"))
        ($_ (println! "For an action run, bind a fitness function instead:"))
        ($_ (println! "    --fitness=tttActionFitness  (or !(set-param fitness <fn>))"))
        ($_ (println! "plus the vocabulary params -- see parameters/defaults.metta."))
        ($_ (print-help-and-exit))
      )
      ()))

;; problemContext: map the configured problem to the triple
;;   (context  metaPop  bestPossibleScore)
;; that the shared runMoses entry point requires.
;;
;; `context` is the domain-specific value threaded through expand-deme.metta's
;; polymorphic dispatch (mkActionCtx for action domains; the
;; (False $fsAlgo $bscore $itable) tuple for Boolean/CSV domains).
;; `metaPop` is the singleton ordered-set seed exemplar for this run.
;; `bestPossibleScore` is the raw-score termination target.
;;
;; An action demo binds the classic `--problem=ant` here, but that is the ONLY
;; ant-specific seam: it configures the general fitness-params contract and
;; lets the shared action arms do the work. New action experiments instead
;; follow the fitness-package interface (ttt-action-registration / domain
;; files) and run via --fitness=<fn> or --domainFile=.
(= (configureAntActionParams)
   (let* (
          ($_1 (set-param fitness antFitness))
          ($_2 (set-param bestScore antBestScore))
          ($_3 (set-param actions (quote (antMoveForward antTurnLeft antTurnRight))))
          ($_4 (set-param perceptions (quote (antFoodAhead))))
          ($_5 (set-param nTrials 4))
         )
     True))

;; Load both forms of the configured Boolean table for ordinary and precision runs.
;; Classic reference: moses/main/table-problems.cc, sample-weight column handling.
;;
;; Table preparation
;; The CSV loader puts an inferred numeric weight column just before the target.
;; Use that column or the explicitly configured one as the sample mass during compression.
;; Remove it from the ITable so representation construction uses only actual features.
;;
;; Parameters read from the registry
;;   problem and inputFile - Select the demo or CSV that supplies the original rows.
;;   scoreWeight - Optional name of the sample-weight column.
;; Returns (ITable for the run, CTable for scoring) or an error from compression.
(= (resolveBooleanTables)
   (let* (($rawTable (resolve-itable))
          ($paramWeightCol (param scoreWeight))
          ((mkITable $cols $labels) $rawTable)
           ;; Use explicit --scoreWeight if set; otherwise detect an inferred numeric weight column (second-to-last).
          ($weightCol (if (!= $paramWeightCol ())
                          $paramWeightCol
                          (let $n (List.length $labels)
                            (if (>= $n 2)
                                (if (== (get-type (car-atom (index-atom $cols (- $n 2)))) Number)
                                    (index-atom $labels (- $n 2))
                                    ())
                                ()))))
          ($hasWeight (!= $weightCol ()))
          ($ctable (cTable $cols $labels $weightCol)))
     (case $ctable
       (((Error $source $message) $ctable)
        ($other ((if $hasWeight (deleteColumn $weightCol $rawTable) $rawTable) $ctable))))))

;; Build the precision problem context for the exact-expert ensemble.
;;
;; How to select it
;; - Use --problem=pre --boost=1 --min-rand-input=0.5 for the default parity3 demo.
;; - Add --inputFile=data.csv to use a CSV, or use --problem='(pre disjunction3)' for another demo.
;; - min-rand-input and max-rand-input set the coverage range. alpha gives the penalty strength.
;; - boostPromote limits admissions per expansion. boost-expalpha controls training-weight updates.
;;
;; Setup and stopping
;; 1. Load the Boolean tables and create the precision scorer, as in classic pre_table_problem.
;; 2. Put a scored childless AND seed in the archive. Start the ensemble with no promoted members.
;; 3. Use the precision scorer's best possible score or the numeric bestScore override.
;;    The final target is one minimum improvement below that value.
;;
;; Returns (context metaPop target) or a setup error. The context is
;; (False fsAlgo (mkTruthTableBScore ratio size scorer) ITable). Its scorer carries
;; the CTable, activation parameters, current ensemble, and normalization state.
(= (precisionProblemContext)
   (if (param boost)
       (case (resolveBooleanTables)
         (((Error $source $message) (Error $source $message))
          (($itable $table)
           (let* (($activationParams ((param min-rand-input) (param max-rand-input) (param alpha)))
                  ($scorer (createExactExpertScorer $table $activationParams)))
             (case $scorer
               (((mkExactExpertScorer $ctable $params (mkEnsemble $members $weights $tolerance) $wnorm)
                 (let* (($ratio (param complexityRatio))
                        ($size (Map.length (getCTableMap $ctable)))
                        ($seed (mkTree (mkNode AND) ()))
                        ($seedBscore (scorePrecisionTree $seed $ctable $params (Weighted $weights)))
                        ($seedCscore (getCscore $scorer $seed $ratio &bscoreCache))
                        ($worst (worstPossibleScore (mkBCScore $scorer)))
                        ($minImprovement (minImprove $scorer))
                        ($_ (set-param hcScoreImprovedThreshold $minImprovement))
                        ($bsParam (param bestScore))
                        ($bestPossibleScore (if (== (get-type $bsParam) Number)
                                                $bsParam
                                                (bestPossibleScore (mkBCScore $scorer))))
                        ;; Diversity scales to the scorer's range, even with a stopping override.
                        ($_ (autoscaleDiversity (if (== (get-type $bsParam) Number)
                                                    (bestPossibleScore (mkBCScore $scorer))
                                                    $bestPossibleScore)
                                                $worst)))
                   ;; Classic moses_main.cc subtracts one positive minimum improvement
                   ;; for both the optimizer and the complete run. The ordinary Boolean
                   ;; MeTTa path still uses its full target, so it can search for longer.
                   ((False (param fsAlgo) (mkTruthTableBScore $ratio $size $scorer) $itable)
                    ((mkExemplar $seed (mkDemeId "1") $seedCscore $seedBscore))
                    (- $bestPossibleScore $minImprovement))))
                ($failure $failure)))))))
       (Error pre "The exact-expert precision problem requires --boost=1")))

(= (problem-context) (problemContext))

(= (problemContext)
   (case (param problem)
     ((ant
        (let* (
               ($_        (configureAntActionParams))
               ($nTrials  (param nTrials))
               ($cpxPen   (param complexityRatio))
               ($ctx      (mkActionCtx $nTrials $cpxPen (antBestScore $nTrials)))
               ($tree     (ant-exemplar))
               ($seedCscore (getActionCscore $tree (mkActionCtx $nTrials) $cpxPen &actionScoreCache))
               ($seedBscore (scoreActionTree $tree $nTrials &actionScoreCache))
               ($metaPop  ((mkExemplar $tree (mkDemeId "1") $seedCscore $seedBscore))))
           ($ctx $metaPop (antBestScore $nTrials))))
       (pre (precisionProblemContext))
       ((pre $demo) (precisionProblemContext))
       ($other
        (let* (
               ($cpxPen           (param complexityRatio))
               (($itable $scoringTable) (resolveBooleanTables))
               ($truthTableBScore (createTruthTableBScore $cpxPen $scoringTable))
               ;; Keep the plain table for the Boolean score bounds. The returned run
               ;; context carries the AdaBoost scorer when boost is enabled.
               ($scorer (if (param boost) (createAdaBoostScorer $scoringTable) $scoringTable))
               (($ctor $worstB)   (worstPossibleScore $truthTableBScore))
               ($worstScore       (List.sum $worstB))
               ;; Dynamic minimum score improvement threshold
               ;; Classic C++ Reference: moses/moses/moses_main.cc#L100
               ($_ (set-param hcScoreImprovedThreshold (minImprove $truthTableBScore)))
               ;; Termination target: explicit override or dynamic best possible score
               ;; Classic C++ Reference: moses/moses/moses_main.cc#L79
               ($bsParam            (param bestScore))
               ($bestPossibleScore (if (== (get-type $bsParam) Number)
                                        $bsParam
                                        (bestPossibleScore (mkBCScore $truthTableBScore))))
               ;; Rescale diversity pressure to problem score range if diversityAutoscale is enabled
               ($_ (autoscaleDiversity $bestPossibleScore $worstScore))
               ;; Score the initial constant-true seed against the scoring table instead of
               ;; seeding with worstPossibleScore, which can tie or beat bestPossibleScore on noisy tables.
               ($seedBscore       (scoreTree $scoringTable (mkTree (mkNode TRUE) ()) &bscoreCache))
               ($seedCscore       (getCscore (mkTree (mkNode TRUE) ()) $cpxPen $seedBscore))
               ($metaPop
                  ((mkExemplar (mkTree (mkNode true) ())
                               (mkDemeId "1")
                               $seedCscore
                               $seedBscore)))
              )
          (if-error $scorer $scorer
            ;; Reuse the complexity ratio and pattern count. The third field of
            ;; mkTruthTableBScore carries the scorer that optimization will dispatch on.
            (let (mkTruthTableBScore $ratio $size $table) $truthTableBScore
              ((False (param fsAlgo) (mkTruthTableBScore $ratio $size $scorer) $itable)
               $metaPop
               $bestPossibleScore))))))))

;; actionContext: the (context metaPop bestPossibleScore) triple for an
;; action run. The experiment's fitness arrives through the global params
;; ((param fitness) is consumed inside scoring/action-score; (param
;; bestScore) is consumed here). The metapop seed is the empty and_seq
;; exemplar (the action analog of the Boolean `true` tree) at the
;; defined-worst score: every one of the $nTrials episodes forfeits at -1.0
;; (see the empty-exemplar loophole note in the episode runner), so raw
;; score = complexity-penalized score = -1.0*nTrials.
(= (actionContext)
   (let* (
          ($cpxPen  (param complexityRatio))
          ($nTrials (param nTrials))
          ;; Best reachable raw score is experiment knowledge: the fitness
          ;; package declares it as (param bestScore), a function symbol
          ;; called ($bsFn $nTrials). Collapse-guarded: unset ((), a symbol
          ;; with no clause, a failing call, or a non-Number result -- the
          ;; termination compare needs arithmetic, and e.g. True is Grounded
          ;; but not a Number, so the test is (get-type ...) == Number) ->
          ;; a never-reached target ((pow-math 10 308)), so the run
          ;; terminates via maxGen instead.
          ($bsFn (param bestScore))
          ($bsRs (collapse ($bsFn $nTrials)))
          ($bestPossibleScore
             (if (== $bsRs ())
                 (pow-math 10 308)
                 (let $bsV (car-atom $bsRs)
                   (if (== (get-type $bsV) Number) $bsV (pow-math 10 308)))))
          ($ctx (mkActionCtx $nTrials $cpxPen $bestPossibleScore))
          ($worst (* -1.0 $nTrials))
          ($metaPop ((mkExemplar (mkTree (mkNode and_seq) ()) (mkDemeId "1") (mkCscore $worst 0 $cpxPen 0 $worst) (mkBScore (List.repeat $nTrials -1.0)))))
         )
     ($ctx $metaPop $bestPossibleScore)))

;; Single run entry point for every domain family. $problemContext is a
;; zero-argument function (problemContext or actionContext) that returns
;; the (context metaPop bestPossibleScore) triple. It runs after the seed
;; and genCount are set, because it may call a scorer. All other
;; hyperparameters come from &params.
;;
;; A boosted setup or merge can also return an Error. Check it separately from the exemplar list.
(= (mosesRunWith $problemContext)
   (let*
      (
        ($seed      (param seed))
        ($maxGen    (param maxGen))
        ($nDeme     (param nDeme))
        ($optAlgo   (param optAlgo))
        ($optimizer (optimizerFor $optAlgo))

        ($srp (py-call (random.seed $seed)))
        ;; genCount feeds the cap-size formula inside resizeMetapop; it
        ;; is conceptually the initial $maxGen and stays constant across
        ;; the recursion, so we seed it once here before $problemContext
        ;; may invoke any scorer that depends on it.
        ($_  (set-param genCount $maxGen))
        ($setup ($problemContext))
      )
      (case $setup
        ;; An Error also has three fields. Check its tag before unpacking the setup triple.
        (((Error $source $message) $setup)
         (($context $metaPop $bestPossibleScore)
          (let* (($_ (println! (BestPossibleScore: $bestPossibleScore)))
                 ;; The scoring context is the only domain-specific input.
                 ($result (runMoses $maxGen $bestPossibleScore $metaPop 0 $nDeme
                                    $context $optimizer)))
            (if-error $result $result
              (let* (($newR (List.map cleanedExemplar $result))
                     ($_ (cut))) ;; Keep the shared result-path cut.
                (FinalResult $newR)))))
         ($failure $failure)))))

;; The table route (and --problem=ant).
(= (moses-run) (mosesRunWith problemContext))

;; Shown when an action run is configured (fitness set) but the knob
;; vocabulary is not: same loud-refusal style as
;; bothConfiguredErrorAndExit -- no silent knobless run.
(= (missingActionVocabErrorAndExit)
   (let*
      (
        ($_ (println! ""))
        ($_ (println! "Error: fitness is configured but actions is unset."))
        ($_ (println! "Without an action vocabulary every deme is knobless and the run produces nothing."))
        ($_ (println! "Bind it in-script before !(moses), quote-wrapped:"))
        ($_ (println! "    !(set-param actions (quote (act1 act2 ...)))"))
        ($_ (println! "(perceptions may stay () -- that builds action-only knobs.)"))
        ($_ (print-help-and-exit))
      )
      ()))

;; Maps the optAlgo symbol to the concrete optimizer function used by
;; runMoses. Only hill climbing is integration-tested today; the SA and
;; univariate implementations under optimization/ exist but have never
;; been wired into the deme-expansion path. Add a clause here when a new
;; algorithm becomes ready.
(= (optimizerFor hc)
     (case $optimizer
          (
            (hc hillClimbing)
            ($other (let*
                      (
                        ($_ (println! ""))
                        ($_ (println! (Error: unsupported optAlgo $other)))
                        ($_ (println! "Recognized optAlgo values: hc"))
                        ($_ (println! "(simulated annealing and univariate exist in the tree but are not integration-tested.)"))
                        ($_ (callPredicate (Predicate (halt 1))))
                      )
                      ())))))

;; Backward-compat shim. Existing test_moses.py templates substitute
;; placeholders into a (runDemoProblem $seed $maxGen $nDeme $fsAlgo $problem)
;; call; we keep that signature working by writing the arguments into
;; &params and then dispatching to (moses).
(= (runDemoProblem $seed $maxGen $nDeme $fsAlgo $problem)
   (let*
      (
        ($_1 (set-param seed    $seed))
        ($_2 (set-param maxGen  $maxGen))
        ($_3 (set-param nDeme   $nDeme))
        ($_4 (set-param fsAlgo  $fsAlgo))
        ($_5 (set-param problem $problem))
      )
      (moses)))
