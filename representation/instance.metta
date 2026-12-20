;; ============================================================
;; Types, constructors and functions related to instance.
;; ============================================================

;;------------------------------------------------------------
;;  Instance
;;------------------------------------------------------------
;;  +-------------+
;;  | List Number |  -->  Instance
;;  +-------------+
;;  Represents a vector of numbers as an Instance.
;; (: Instance Type)
;; (: mkInst (-> (List Number) Instance))

;;------------------------------------------------------------
;;  ScoredInstance
;;------------------------------------------------------------
;;  +---------------------+
;;  | Pair Instance Score |  -->  ScoredInstance<Score>
;;  +---------------------+
;;  Combines an Instance with a score value.
;; (: ScoredInstance (-> $score Type))
;; (: mkSInst (-> (Pair Instance $score) (ScoredInstance $score)))

;;------------------------------------------------------------
;;  InstanceSet
;;------------------------------------------------------------
;;  +-----------------------------------------+
;;  | List of ScoredInstance<Score>           |  -->  InstanceSet<Score>
;;  +-----------------------------------------+
;;  Represents a list of scored instances.
;; (: InstanceSet (-> $score Type))
;; (: mkSInstSet (-> (List (ScoredInstance $score)) (InstanceSet $score)))

;; ============================================================
;; Conversion Helpers
;; ============================================================

;;------------------------------------------------------------
;; instToExpr
;;------------------------------------------------------------
;;  Instance  -->  Expression
;;  Converts an Instance into an Expression form.
;; (: instToExpr (-> Instance Expression))
(= (instToExpr (mkInst $lst)) $lst)

;;------------------------------------------------------------
;; exprToInst
;;------------------------------------------------------------
;;  Expression  -->  Instance
;;  Parses an Expression into an Instance.
;; (: exprToInst (-> Expression Instance))
(= (exprToInst $expr) (mkInst (exprToList $expr)))

;;------------------------------------------------------------
;; sInstToExpr
;;------------------------------------------------------------
;;  ScoredInstance<Score>  -->  Expression
;;  Converts a scored instance into an Expression
;;  combining instance and score.
;; (: sInstToExpr (-> (ScoredInstance $score) Expression))
(= (sInstToExpr (mkSInst (mkPair $inst $score)))
    (let* (
      ($instExpr (instToExpr $inst))
      ($scoreExpr (cScoreToExpr $score))
    )
      (cons-atom $instExpr $scoreExpr)))

;;------------------------------------------------------------
;; exprToSInst
;;------------------------------------------------------------
;;  Expression  -->  ScoredInstance<Score>
;;  Parses an Expression into a scored instance.
;; (: exprToSInst (-> Expression ScoredInstance))
(= (exprToSInst $expr)
    (let* (
      (($instExpr $scoreExpr) (decons-atom $expr))
      ($inst (exprToInst $instExpr))
      ($score (exprToCScore $scoreExpr))
    )
      (mkSInst (mkPair $inst $score))))

;;------------------------------------------------------------
;; sInstSetToExpr
;;------------------------------------------------------------
;;  InstanceSet<Score>  -->  Expression
;;  Converts a scored instance set into Expression form.
;;
;;  It maps sInstToExpr over the scored instances of the set.
;;
;;  Example input:
;;    (cons (mkSInst (mkPair (mkInst (cons 1 (cons 2 ()))) (mkCscore 100.0 5.0 10.0 2.0 88.0))) ())
;;
;;  Output Expression:
;;    ((1 2) (100.0 5.0 10.0 2.0 88.0))
;;
;; (: sInstSetToExpr (-> (InstanceSet $score) Expression))
(= (sInstSetToExpr (mkSInstSet $lst)) (List.map sInstToExpr $lst))

;;------------------------------------------------------------
;; exprToSInstSet
;;------------------------------------------------------------
;;  Expression  -->  InstanceSet<Cscore>
;;  Parses Expression into a scored instance set.
;; (: exprToSInstSet (-> Expression (InstanceSet Cscore)))
(= (exprToSInstSet $expr)
    (mkSInstSet (List.map exprToSInst (exprToList $expr))))

;; Sorting
;; ============================================================
;; ============================================================

;;------------------------------------------------------------
;; sortDeme
;;------------------------------------------------------------
;;  InstanceSet<Cscore>  -->  InstanceSet<Cscore>
;;  Sorts a scored instance set in descending score order.
;;  (Replaces need for sortSInst and insertSInst helpers.)
;; (: sortDeme (-> (InstanceSet Cscore) (InstanceSet Cscore)))
(= (sortDeme $set)
    (let* (
      ($expr (sInstSetToExpr $set))
      ($n (size-atom $expr))
      ($sortedExpr (selectionSort $expr $n sInstComparator))
    )
      (exprToSInstSet $sortedExpr)))

;; ============================================================
;; Comparators and Accessors
;; ============================================================

;;------------------------------------------------------------
;; sInstComparator
;;------------------------------------------------------------
;;  Expression, Expression  -->  Bool
;;  Compares two scored instance expressions by score
;;  (descending: highest score first).
;; (: sInstComparator (-> Expression Expression Bool))
(= (sInstComparator $a $b)
    (let* (
      (($instA $scoreA) (decons-atom $a))
      (($instB $scoreB) (decons-atom $b))
    )
      (cScoreExpr< $scoreB $scoreA)))

;;------------------------------------------------------------
;; getSInstScore
;;------------------------------------------------------------
;;  ScoredInstance<Score>  -->  Score
;;  Extracts score from a scored instance.
;; (: getSInstScore (-> (ScoredInstance $score) $score))
(= (getSInstScore (mkSInst (mkPair $inst $score))) $score)

;;------------------------------------------------------------
;; getInst
;;------------------------------------------------------------
;;  ScoredInstance<Score>  -->  Instance
;;  Extracts the instance from a scored instance.
;; (: getInst (-> (ScoredInstance $score) Instance))
(= (getInst (mkSInst (mkPair $inst $score))) $inst)

;;------------------------------------------------------------
;; instance>
;;------------------------------------------------------------
;;  ScoredInstance<Score>, ScoredInstance<Score>  -->  Bool
;;  True if first scored instance has a score > second.
;; (: instance> (-> (ScoredInstance $score) (ScoredInstance $score) Bool))
(= (instance> (mkSInst (mkPair $inst1 $score1))
               (mkSInst (mkPair $inst2 $score2)))
    (apply > $score1 $score2))

;; (: instanceFs>= (-> (ScoredInstance $score) (ScoredInstance $score) Bool))
(= (instanceFs>= (mkSInst (mkPair $inst1 $score1))
               (mkSInst (mkPair $inst2 $score2)))
    (=> $score1 $score2))

;; Generates a single random instance of the given length.
;; Each element is produced by biasedRandomInt.
;; Params:
;;   $instLength — number of elements in the instance.
;; Returns: List of integers (0–2) representing one instance.
;; (: generateRandomInstance (-> Number List))
(= (generateRandomInstance $instLength)
   (if (== $instLength 0)
       ()
       (cons (biasedRandomInt) (generateRandomInstance (- $instLength 1)))))

;; Converts a list of scored instances (mkSInst) into a list of expressions.
;; Each scored instance is transformed using sInstToExpr and accumulated.
;; Params:
;;   $sInsts — list of scored instances.
;;   $acc — accumulator (initially ()).
;; Returns: List of instance expressions ((inst score) ...).
;; (: sInstsToExp (-> (List $a) Expression Expression))
(= (sInstsToExp () $acc) $acc)
(= (sInstsToExp (cons $scoredInst $rest) $acc)
(let $instExp (sInstToExpr $scoredInst)
     (sInstsToExp $rest (cons-atom $instExp $acc))))

;; Check each coordinate against its cardinality, including inactive values.
;; $fields -- Ordered field records.
;; $values -- Raw settings in field order.
;; Returns: True if each field has exactly one legal setting.
(= (areFieldValuesValid $fields $values)
   (case ($fields $values)
     (
      ((() ()) True)
      (((cons $field $more) (cons $value $rest))
       (if (isFiniteNatural $value)
           (if (< $value (fieldCardinality $field)) (areFieldValuesValid $more $rest) False) False))
      ($bad False))))

;; Reset activation at each knob and zero the remaining values after Stop.
;; $fields -- Ordered field records.
;; $values -- Raw settings in field order.
;; $active -- True while no earlier trit in this slice is Stop.
;; Returns: The settings with inactive values set to zero.
(= (fieldCanonicalValues $fields $values $active)
   (case ($fields $values)
     (
      ((() ()) ())
      (((cons $field $more) (cons $value $rest))
       (let $now (if (== (fieldOffset $field) 0) True $active)
         (cons (if $now $value 0)
               (fieldCanonicalValues $more $rest (and $now (not (== $value 0))))))))))

;; Validate the schema before canonicalizing an external instance.
;; $schema -- Field schema to validate.
;; $instance -- Full instance of raw settings.
;; Returns: A canonical instance or a schema or instance error.
(= (canonicalizeInstance $schema $instance)
   (if (isFieldSchemaValid $schema)
       (canonicalizeValidatedInstance $schema $instance)
       (mkCEvalError "InvalidFieldSchema")))

;; Check the settings against a validated schema.
;; $schema -- Previously validated field schema.
;; $instance -- Full instance of raw settings.
;; Returns: A canonical instance or an InvalidInstance error.
(= (canonicalizeValidatedInstance $schema $instance)
   (case $instance
     (((mkInst $values)
       (if (areFieldValuesValid (schemaFields $schema) $values)
           (mkInst (fieldCanonicalValues (schemaFields $schema) $values True))
           (mkCEvalError "InvalidInstance")))
      ($bad (mkCEvalError "InvalidInstance")))))

;; Read the declared default of each coordinate.
;; $fields -- Ordered field records.
;; Returns: The default settings in field order.
(= (fieldDefaults $fields) (List.map fieldDefault $fields))

;; Construct the initial instance from a valid schema.
;; $schema -- Field schema to validate.
;; Returns: An instance of field defaults or an InvalidFieldSchema error.
(= (schemaDefaultInstance $schema)
   (if (isFieldSchemaValid $schema) (mkInst (fieldDefaults (schemaFields $schema))) (mkCEvalError "InvalidFieldSchema")))

;; Distinguish inactive children from active Stop values for the model.
;; $fields -- Ordered field records.
;; $values -- Raw settings in field order.
;; $active -- True while no earlier trit in this slice is Stop.
;; Returns: One active or inactive observation per field.
(= (fieldObservationRows $fields $values $active)
   (case ($fields $values)
     (((() ()) ())
      (((cons $field $more) (cons $value $rest))
       (let $now (if (== (fieldOffset $field) 0) True $active)
         (cons (if $now (mkActiveField (fieldIndex $field) $value) (mkInactiveField (fieldIndex $field)))
               (fieldObservationRows $more $rest (and $now (not (== $value 0))))))))))

;; Expose active values and inactive positions to the model.
;; $schema -- Field schema to validate.
;; $instance -- Full instance of raw settings.
;; Returns: The ordered observations or a validation error.
(= (instanceModelView $schema $instance)
   (case (canonicalizeInstance $schema $instance)
     (((mkCEvalError $reason) (mkCEvalError $reason))
      ((mkInst $values) (fieldObservationRows (schemaFields $schema) $values True)))))
