;; Arithmetic for enum predicates uses the floating-point results of Classic.
!(callPredicate (Predicate (set_prolog_flag float_overflow infinity)))
!(callPredicate (Predicate (set_prolog_flag float_zero_div infinity)))
!(callPredicate (Predicate (set_prolog_flag float_undefined nan)))

!(add-atom &self (tableRowOperator plus))
!(add-atom &self (tableRowOperator times))
!(add-atom &self (tableRowOperator greater_than_zero))

(= (plus $operands)
   (if (== $operands ())
       plus
       (foldl-atom $operands 0.0 $total $operand (+ $total $operand))))

(= (times $operands)
   (if (== $operands ())
       times
       (foldl-atom $operands 1.0 $total $operand
         (if (== $total 0.0) $total (* $total $operand)))))

(= (greater_than_zero ($value)) (> $value 0.0))
