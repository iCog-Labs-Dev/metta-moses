;; ============================================================
;;  Default hyperparameter values for metta-moses.
;;
;;  Every tunable parameter consumed by the MOSES algorithm is
;;  registered here as an atom of the form ($name $value) inside
;;  the shared &params atomspace. Callers look values up via
;;  (param $name); overrides arrive from the command line via
;;  parameters/cli.metta or from tests via (set-param $name $val).
;;
;;  Adding a new hyperparameter:
;;    1. Append a `!(add-atom &params ($name $defaultValue))`
;;       line in the appropriate section below.
;;    2. Replace its hardcoded use in the codebase with
;;       (param $name).
;;
;;  Notes:
;;    - Parameters describe algorithm behavior, not problem families.
;;      Boolean, strategy, feature-selection, and action problems therefore
;;      read the same keys and may override them for a particular run.
;; ============================================================

!(bind! &params (new-space))

;; ---- Run identity / inputs ----
;; These describe *what* to run; everything below describes *how*.
;;
;; `problem` deliberately has NO default: invoking (moses) without an
;; explicit problem (via --problem=<name> on the CLI or via
;; (set-param problem <name>) in the script) prints --help and exits.
;; This makes "run with no args" show help instead of silently running
;; whatever sample problem was last chosen.
!(add-atom &params (seed     0))
!(add-atom &params (maxGen   50))
!(add-atom &params (nDeme    1))

;; ---- Input table (boolean CSV path) ----
;; inputFile: filesystem path to a CSV with boolean-valued columns. When
;;   non-empty, (moses) loads the table from this file instead of
;;   dispatching to the demo problem function named by `problem`.
;;   Accepted cell formats: True/False, 1/0, yes/no, t/f (case-insensitive).
;; targetFeature: name of the output column. Empty -> last column.
;; Best-possible raw score is 0 for clean (non-noisy) data; noisy tables
;; (duplicate input rows with conflicting outputs) will terminate via
;; maxGen rather than by hitting the perfect-classifier target.
!(add-atom &params (inputFile     ""))
!(add-atom &params (targetFeature ""))
;; scoreWeight: name of the weight column (symbol). When non-(), table rows
;;   accumulate continuous sample weights and the weight column is stripped
;;   from input features before knob mapping.
;;   Classic C++ Reference: moses/moses/main/table-problems.cc#L79-L85 (--score-weight)
!(add-atom &params (scoreWeight   ()))

;; ---- Action-run binding (the params-based fitness contract) ----
;; An ACTION experiment binds its fitness through these four params instead
;; of a table problem; (moses) routes on them (action configured <=>
;; fitness is non-()). All four default to the empty value () --
;; the same "never set" convention (param problem) relies on -- so unset
;; detection is (== (param fitness) ()).
;;
;; fitness: a function SYMBOL. The scorer calls ($fn $exp $i) per
;;   episode -- $exp is the compiled wrapped expression, $i the episode
;;   ordinal 0..n-1 -- and expects a Number back (higher = better; any
;;   non-Number result -- True, a string, an unreduced term -- scores the
;;   defined-worst -1.0 for that episode instead of entering the bscore).
;;   How the ordinal maps to opponents/trails/start-worlds is PRIVATE to
;;   that function. Symbols pass through the CLI:
;;   --fitness=tttActionFitness.
;; bestScore: the termination target, with one convention per runner:
;;   * ACTION runs: a function SYMBOL, called ($fn $n) -> Number, the
;;     target for n episodes (the experiment knows its own per-episode
;;     maximum). Unset -> the run exits via maxGen.
;;   * TABLE runs: optionally a plain NUMBER used directly as the target
;;     instead of (getBestPossibleScore)'s hardcoded 0 (useful for noisy
;;     tables that can never reach 0). Numeric CLI values arrive as real
;;     Numbers (--bestScore=2 parses to Number 2, probe-verified), so
;;     both --bestScore=<num> and an in-script
;;     !(set-param bestScore <num>) work. Any non-Number value (incl.
;;     the () default) leaves table behavior unchanged.
;; actions / perceptions: TUPLES of primitive symbols (the knob
;;   vocabulary read by representation building). actions is
;;   MANDATORY for a run ((moses) refuses loudly when it is unset
;;   -- without it every deme is knobless and the run silently produces
;;   nothing); perceptions may legitimately be () (an experiment
;;   with no perceptions builds action-only knobs). Tuples cannot ride the
;;   CLI, so experiments set them in-script; quote-wrap at the set-param
;;   site -- !(set-param actions (quote (act1 act2 ...))) -- because
;;   the primitives are live bare-head clauses and an unquoted tuple headed
;;   by one curries into a `partial` term (probe-verified). quote strips on
;;   evaluation, so (param actions) returns the plain tuple.
!(add-atom &params (fitness     ()))
!(add-atom &params (bestScore   ()))
!(add-atom &params (actions     ()))
!(add-atom &params (perceptions ()))

!(add-atom &params (domainFile ""))

;; Operators excluded from candidate generation.
;; Existing exemplar operators are preserved.
!(add-atom &params (ignoreOps ()))

;; ---- Algorithm selection ----
;; optAlgo: which deme-local optimizer to dispatch to inside runMoses.
;;   Recognized values: hc (hill climbing).
;;   sa / univariate exist in the tree but are not integration-tested;
;;   passing them will halt with a clear error.
;; fsAlgo: which feature-selection algorithm the deme expansion uses.
;;   Recognized values include: None, smd, sim, inc, rd, hc.
;; fsScorerType: the score the hc feature selector maximizes: mi or pre.
;;   The other selectors score by mutual information directly and ignore it.
!(add-atom &params (optAlgo hc))
!(add-atom &params (fsAlgo  None))
!(add-atom &params (fsScorerType mi))

;; ---- Representation building ----
;; discProbe: prune complexity-reducing knob settings during logical-probe
;; pass. Default False; set --discProbe=True to turn it on.
!(add-atom &params (discProbe False))

;; ---- Metapopulation management ----
!(add-atom &params (capCoef 50))
!(add-atom &params (complexityTemperature 6))
!(add-atom &params (maxCandPerDeme 100))
!(add-atom &params (minPoolSize 20))
!(add-atom &params (nToKeep 50))
;; Classic MOSES keeps dominated stepping stones by default and expands an
;; exemplar once unless the user explicitly permits revisits.
!(add-atom &params (discardDominated False))
!(add-atom &params (revisit 0))
;; Detailed per-expansion telemetry is opt-in for every problem family.
!(add-atom &params (diagnostics False))

;; ---- Deme expansion ----
!(add-atom &params (maxCandOutput 10))
;; maxEvals is the complete-run budget of actual new scorer calls, including
;; initialization. Zero disables expansion; a negative value is unlimited.
!(add-atom &params (maxEvals 25000))
;; nEval currently limits retained merge candidates. Despite its historical
;; name, it is not an evaluator-call budget and must not be conflated with
;; maxEvals until that interface is renamed.
!(add-atom &params (nEval 10000))
;; genCount feeds capSize() inside resizeMetapop. Callers normally seed it
;; with the initial $maxGen of the run; this default is a safety floor so
;; that a forgotten seed doesn't make (param genCount) collapse to ().
!(add-atom &params (genCount 1000))

;; ---- Hill climbing ----
;; maxDist: maximum Hamming distance from the center instance the
;; neighborhood search explores (classic optim_parameters::max_dist).
;; minXoverNeighbors: neighborhood-size threshold above which the
;; crossover path engages (classic hc_params::crossover_min_neighbors,
;; classic default 400). One value each for every problem kind; tune
;; per run with --maxDist=N / --minXoverNeighbors=N or in-script set-param.
!(add-atom &params (maxDist 4))
!(add-atom &params (minXoverNeighbors 400))
;; These switches mirror hc_parameters.  Keeping widening off and crossover on
;; matches the successful Santa Fe configuration and the C++ defaults.
!(add-atom &params (hcWidenSearch False))
!(add-atom &params (hcCrossover True))
!(add-atom &params (hcCrossoverPopSize 120))
!(add-atom &params (hcFractionOfNN 2.0))
!(add-atom &params (hcMinDemeSize 50))
!(add-atom &params (hcScoreImprovedThreshold 0.5))

;; ---- Feature-selection scorers ----
;; Hyperparameters handed to the scorer named by fsScorerType.
!(add-atom &params (fsMiConfi          50.0))
!(add-atom &params (fsPrePenalty       1.0))
!(add-atom &params (fsPreMinActivation 0.5))
!(add-atom &params (fsPreMaxActivation 1.0))
!(add-atom &params (fsPrePositive      True))

;; ---- Scoring ----
!(add-atom &params (complexityRatio 3.5))
;; nTrials: episodes per candidate evaluation in ACTION domains (the
;; per-episode trial count). Override via --nTrials=N.
!(add-atom &params (nTrials 12))

;; ---- Caching ----
!(add-atom &params (defaultCacheSize 60))

;; ---- Diversity & Uniformity Penalty ----
;; Behavioral diversity re-ranking across the metapopulation.
;; When diversityPressure > 0.0, candidates are penalized for behavioral redundancy.
;; Defaults use Lp-norm (p=2 Euclidean) distance with inverse penalty conversion.
;; When diversityCache is True, pairwise distances are cached to avoid recomputation across generations, currently disabled since they slow things down and need optimization
!(add-atom &params (diversityPressure 0.0))
!(add-atom &params (diversityAutoscale False))
!(add-atom &params (diversityDst p_norm))
!(add-atom &params (diversityPNorm 2.0))
!(add-atom &params (diversityDst2dp inverse))
!(add-atom &params (diversityExponent -1.0))
!(add-atom &params (diversityNormalize True))
!(add-atom &params (diversityCache False))

;; ---- Ensemble Boosting ----
;; Classic: moses/main/problem-params.cc, boost and boost-promote.
;;
;; Ensemble settings
;;   boost - Enables AdaBoost for Boolean classification or exact experts for problem pre.
;;   boostPromote - Limits admissions across all demes produced by one expansion.
!(add-atom &params (boost False))
!(add-atom &params (boostPromote 1))

;; Classic pre problem. These names can be set directly through the CLI.
;;
;; Exact-expert settings
;;   boost-expalpha - Factor for reweighting exact-expert training patterns. The 2 is ad-hoc in classic too:
;;                    an exact expert has zero error, so AdaBoost's formula gives no finite factor.
;;   min-rand-input and max-rand-input - Bounds on the selected fraction of the table.
;;   alpha - Activation penalty strength. Use a positive minimum when alpha is positive.
!(add-atom &params (boost-expalpha 2.0))
!(add-atom &params (min-rand-input 0.0))
!(add-atom &params (max-rand-input 1.0))
!(add-atom &params (alpha 1.0))
