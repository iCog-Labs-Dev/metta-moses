;; Rewrite cond as nested if expressions so each row evaluates only the selected answer.
!(add-atom &self (tableRowOperator cond))
!(add-atom &self (rewriteRule cond))

(= (rewrite cond ())
   (quote (quote (Error cond "Expected condition-answer pairs and a fallback"))))
(= (rewrite cond ($fallback)) $fallback)
(= (rewrite cond (cons $test (cons $answer $rest)))
   (let $else (rewrite cond $rest)
     (quote (if (== $test True) $answer $else))))
