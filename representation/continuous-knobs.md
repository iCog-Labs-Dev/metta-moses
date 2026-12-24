# Continuous knob order

MeTTa MOSES keeps numeric leaves in tree order. Classic C++ MOSES sorts their specifications before assigning instance positions.
Both can produce the same canonical tree and still interpret a given instance differently.

## How the two layouts work

[Canonicalization](contin-canonize.metta) expands the exemplar before [buildContin](build-contin.metta) visits each numeric leaf from left to right.
Each knob owns a tree path and a consecutive group of trits. A trit selects Stop, Left or Right.
Each group occupies the full knob depth, even when the first trit is Stop.

MeTTa keeps that order in the annotated tree and the compact knob map.
[Candidate reconstruction](candidate.metta) consumes the groups in sequence.
The [field schema](field-schema.metta) expands the map on demand. The builder stores no separate field set.

Classic visits leaves in the same order, then inserts the knobs into a multimap.
It sorts by descending depth, expansion, step size and mean, in that priority order.
Equal specifications retain insertion order. This lets classic assign indices in the same order as its field set.

## Example with one input

In linear mode, both implementations expand `x + 0` to `(x × 1 + 0 + 0 × x) × 1 + 0`.
Each knob has depth 5, step size 1 and expansion 2. Offsets count trits from zero.

| Numeric leaf | MeTTa offset | C++ offset |
| --- | ---: | ---: |
| Original coefficient of x | 0 | 0 |
| Inner bias | 5 | 10 |
| Added coefficient of x | 10 | 15 |
| Outer scale | 15 | 5 |
| Outer bias | 20 | 20 |

With every trit at Stop, both candidates reduce to `x`.
Set only trit 5 to Right. MeTTa increases the inner bias and gives `x + 1`. Classic increases the outer scale and gives `2x`.

For a parity check, match knobs by tree path and copy each complete group to the corresponding offset.
Equal means can occur at several paths. Compare the reconstructed candidates after this mapping.

## References

- [MeTTa regression example](tests/contin-canonize-test.metta) moves each of the five knobs separately.
- Classic MOSES `f88ccd327`, under `moses/moses/representation/`, defines the order in `field_set.h` (`contin_spec::operator<`).
  See `build_knobs.cc` (`build_contin`), `knob_mapper.h` (`contin_map`) and `representation.cc` (`it_contin_idx`) for the mapping.
