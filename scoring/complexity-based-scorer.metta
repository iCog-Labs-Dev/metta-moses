;; Decode and reduce each instance in the context that supplies its score.
(= (complexityBasedScorer $rep $id $inst $context $complexityRatio)
   (let $tree (getCandidate $rep $id $inst $context)
     (getCscore $context $tree $complexityRatio &bscoreCache)))
