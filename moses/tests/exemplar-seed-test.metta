!(import! &self utilities/general-helpers)
!(import! &self utilities/list-methods)
!(import! &self feature-selection/feature-selection-helpers)
!(import! &self moses/exemplar-seed)
!(import! &self moses/demo-problems)

;; ------------------------------------------------------------
;; Test helpers
;; ------------------------------------------------------------

(= (validTestAction $expr)
   (validActionTree $expr
      (quote (tttWin tttBlock tttCenter tttCorner tttSide))
      (quote (tttCanWin tttCanBlock tttCenterFree))))

(= (tableLabels)
   (let $itable (parity3)
     (let (mkITable $columns $tableLabels) $itable
       (getInputLabels $tableLabels))))


;; ------------------------------------------------------------
;; Boolean exemplar validation
;; ------------------------------------------------------------

;; Valid operators and input features
!(assertEqual (validBooleanTree (quote (AND X1 X2)) (tableLabels)) True)
!(assertEqual (validBooleanTree (quote (OR X1 X2 X3)) (tableLabels)) True)
!(assertEqual (validBooleanTree (quote (NOT X1)) (tableLabels)) True)
!(assertEqual (validBooleanTree (quote (AND X1 (OR X2 X3))) (tableLabels)) True)

;; Constants
!(assertEqual (validBooleanTree True (tableLabels)) True)
!(assertEqual (validBooleanTree False (tableLabels)) True)
!(assertEqual (validBooleanTree (quote TRUE) (tableLabels)) True)
!(assertEqual (validBooleanTree (quote FALSE) (tableLabels)) True)

;; Variadic operators
!(assertEqual (validBooleanTree (quote (AND)) (tableLabels)) True)
!(assertEqual (validBooleanTree (quote (OR)) (tableLabels)) True)

;; Invalid expressions
!(assertEqual (validBooleanTree (quote (NOT X1 X2)) (tableLabels)) False)
!(assertEqual (validBooleanTree (quote (AND Z9)) (tableLabels)) False)
!(assertEqual (validBooleanTree (quote (AND Out)) (tableLabels)) False)
!(assertEqual (validBooleanTree (quote (XOR X1 X2)) (tableLabels)) False)


;; ------------------------------------------------------------
;; Action exemplar validation
;; ------------------------------------------------------------

;; Valid action leaves and sequences
!(assertEqual (validTestAction tttWin) True)
!(assertEqual (validTestAction (quote (and_seq tttWin tttBlock))) True)
!(assertEqual (validTestAction (quote (or_seq tttWin tttBlock))) True)
!(assertEqual (validTestAction (quote (seq_exec tttWin tttBlock))) True)
!(assertEqual (validTestAction (quote (and_seq tttWin (or_seq tttBlock tttCenter)))) True)

;; Valid conditional and control-flow operators
!(assertEqual (validTestAction (quote (action_bool_if tttCanWin tttWin tttBlock))) True)
!(assertEqual (validTestAction (quote (action_bool_if (action_not tttCanWin) tttWin tttBlock))) True)
!(assertEqual (validTestAction (quote (action_bool_if (action_not (action_not tttCanWin)) tttWin tttBlock))) True)
!(assertEqual (validTestAction (quote (action_not tttWin))) True)
!(assertEqual (validTestAction (quote (return_success tttWin))) True)
!(assertEqual (validTestAction (quote (action_while tttWin))) True)
!(assertEqual (validTestAction (quote (bool_while tttCanWin tttWin))) True)
!(assertEqual (validTestAction (quote (repeat_n 4 tttWin))) True)
!(assertEqual (validTestAction (quote (action_success))) True)
!(assertEqual (validTestAction (quote (action_failure))) True)

;; Invalid perception placement and conditions
!(assertEqual (validTestAction tttCanWin) False)
!(assertEqual (validTestAction (quote (and_seq tttCanWin tttWin))) False)
!(assertEqual (validTestAction (quote (action_not tttCanWin))) False)
!(assertEqual (validTestAction (quote (action_bool_if tttWin tttWin tttBlock))) False)
!(assertEqual (validTestAction (quote (action_bool_if (unknown_condition) tttWin tttBlock))) False)

;; Invalid argument counts
!(assertEqual (validTestAction (quote (and_seq tttCanWin))) False)
!(assertEqual (validTestAction (quote (action_bool_if tttWin tttBlock))) False)
!(assertEqual (validTestAction (quote (action_bool_if tttCanWin tttWin tttBlock tttCorner))) False)
!(assertEqual (validTestAction (quote (action_not))) False)
!(assertEqual (validTestAction (quote (action_not tttWin tttBlock))) False)
!(assertEqual (validTestAction (quote (return_success))) False)
!(assertEqual (validTestAction (quote (return_success tttWin tttBlock))) False)
!(assertEqual (validTestAction (quote (action_while))) False)
!(assertEqual (validTestAction (quote (action_while tttWin tttBlock))) False)
!(assertEqual (validTestAction (quote (bool_while tttCanWin))) False)
!(assertEqual (validTestAction (quote (bool_while tttCanWin tttWin tttBlock))) False)
!(assertEqual (validTestAction (quote (bool_while tttWin tttWin))) False)
!(assertEqual (validTestAction (quote (repeat_n 4))) False)
!(assertEqual (validTestAction (quote (repeat_n 4 tttWin tttBlock))) False)
!(assertEqual (validTestAction (quote (repeat_n True tttWin))) False)
!(assertEqual (validTestAction (quote (action_success tttWin))) False)
!(assertEqual (validTestAction (quote (action_failure tttWin))) False)

;; Unsupported operators
!(assertEqual (validTestAction (quote (bool_action_if tttCanWin tttWin tttBlock))) False)
!(assertEqual (validTestAction (quote (contin_action_if tttCanWin tttWin tttBlock))) False)
!(assertEqual (validTestAction (quote (action_action_if tttCanWin tttWin tttBlock))) False)
!(assertEqual (validTestAction (quote (unknown_action tttWin))) False)

;; Invalid nested action
!(assertEqual (validTestAction (quote (repeat_n 4 unknown_action))) False)
