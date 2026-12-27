;; ============================================================
;; Optional exemplar validation and construction.
;;
;; An empty exemplar is handled by the existing domain-specific
;; initialization code. This module handles explicit seeds only.
;;
;; Boolean seeds:
;;   - AND / OR: variadic
;;   - NOT: exactly one child
;;   - TRUE / FALSE: constants
;;   - Other leaves must be input-feature labels.
;;
;; Action seeds:
;;   - Only operators with evaluator clauses are accepted.
;;   - Action leaves must be configured in (param actions).
;;   - Perceptions are allowed only in condition positions.
;;   - repeat_n requires a numeric first argument.
;; ============================================================



;; Shared helpers
(= (exemplarListContains $items $item)
   (!= (List.index $items $item) -1))



;; Boolean validation
(= (validBooleanChildren () $labels)  True)

(= (validBooleanChildren (cons $child $rest) $labels)
   (and
      (validBooleanTree $child $labels)
      (validBooleanChildren $rest $labels)))


(= (validBooleanTree $expr $labels)
   (if (== (get-metatype $expr) Expression)
       (let ($op $args) (decons-atom $expr)
         (case $op
           ((AND (validBooleanChildren $args $labels))
            (OR (validBooleanChildren $args $labels))
            (NOT (case $args
                   (((cons $child ()) (validBooleanTree $child $labels))
                    ($other False))))
            ($other False))))
       (if (== $expr True)
           True
           (if (== $expr False)
               True
               (if (== $expr TRUE)
                   True
                   (if (== $expr FALSE)
                       True
                       (exemplarListContains $labels $expr)))))))



;; Action validation
;; Perceptions are valid only in condition positions.
(= (validActionCondition $expr $perceptions)
   (if (== (get-metatype $expr) Expression)
       (validActionConditionExpression $expr $perceptions)
       (once (is-member $expr $perceptions))))


(= (validActionConditionExpression $expr $perceptions)
   (if (== $expr ())
       False
       (let ($op $args) (decons-atom $expr)
         (case $op
           ((action_not
             (case $args
               ((($condition)
                 (validActionCondition $condition $perceptions))
                ($other False))))
            ($other False))))))


(= (validActionChildren () $actions $perceptions) True)
(= (validActionChildren (cons $child $rest) $actions $perceptions)
   (and
      (validActionTree $child $actions $perceptions)
      (validActionChildren $rest $actions $perceptions)))


(= (validActionTree $expr $actions $perceptions)
   (if (== (get-metatype $expr) Expression)
       (if (== $expr ())
           False
           (let ($op $args) (decons-atom $expr)
             (case $op
               ((and_seq (validActionChildren $args $actions $perceptions))
                (or_seq (validActionChildren $args $actions $perceptions))
                (seq_exec (validActionChildren $args $actions $perceptions))

                (action_bool_if
                 (case $args
                   ((($condition $then $else)
                     (and
                        (validActionCondition $condition $perceptions)
                        (and
                           (validActionTree $then $actions $perceptions)
                           (validActionTree $else $actions $perceptions))))
                    ($other False))))

                (action_not
                 (case $args
                   ((($child) (validActionTree $child $actions $perceptions))
                    ($other False))))
                (return_success
                 (case $args
                   ((($child) (validActionTree $child $actions $perceptions))
                    ($other False))))
                (action_while
                 (case $args
                   ((($child) (validActionTree $child $actions $perceptions))
                    ($other False))))
                (bool_while
                 (case $args
                   ((($condition $body)
                     (and
                        (validActionCondition $condition $perceptions)
                        (validActionTree $body $actions $perceptions)))
                    ($other False))))

                (repeat_n
                 (case $args
                   ((($count $body)
                     (and
                        (== (get-type $count) Number)
                        (validActionTree $body $actions $perceptions)))
                    ($other False))))

                (action_success
                 (case $args
                   ( (() True)
                    ($other False))))

                (action_failure
                 (case $args
                   ((() True)
                    ($other False))))

                ($other False)))))
       (once (is-member $expr $actions))))



;; Exemplar construction
(= (buildBooleanExemplar $expr $itable)
   (let* (
          ($labels
           (let (mkITable $columns $tableLabels) $itable (getInputLabels $tableLabels)))
          ($valid (validBooleanTree $expr $labels)))
     (if $valid
         (logicalCanonize (buildTree $expr))
         (invalidExemplarErrorAndExit table $expr))))


(= (buildActionExemplar $expr)
   (let* (
          ($actions     (param actions))
          ($perceptions (param perceptions))
          ($valid       (validActionTree $expr $actions $perceptions))
         )
     (if $valid
         (actionCanonize (buildTree $expr))
         (invalidExemplarErrorAndExit action $expr))))



;; Invalid exemplar handling
;; Invalid explicit seeds must terminate with a non-zero status.
;; The print-help-and-exit path returns status 0.
(= (invalidExemplarErrorAndExit $route $expr)
   (let* (
          ($_1 (println! ""))
          ($_2 (println! (Error: invalid --exemplar for a $route run: $expr)))
          ($_4 (callPredicate (Predicate (halt 1))))
         )
     ()))
