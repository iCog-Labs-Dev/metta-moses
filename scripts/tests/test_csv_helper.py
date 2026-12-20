import csv
from pathlib import Path
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import csv_helper


class GeneralisedTableTests(unittest.TestCase):
    """Tests for the generalised load_table / load_table_result functions.

    The generalised loader performs two passes over the CSV:
      Pass 1 - infer per-column types (BOOLEAN < CONTIN < ENUM widening).
      Pass 2 - convert cells to MeTTa literals and build the column-major table.

    Output format:
        (mkITable (<col0-vals> <col1-vals> ...) (lbl0 lbl1 ...))
    with the target column last.
    """

    def setUp(self):
        self.directory = tempfile.TemporaryDirectory()
        self.addCleanup(self.directory.cleanup)
        self.path = Path(self.directory.name) / "input.csv"

    def _write(self, text):
        self.path.write_text(text, encoding="utf-8")

    def _load(self, text, target=""):
        self._write(text)
        return csv_helper.load_table(self.path, target)

    # ------------------------------------------------------------------
    # Type-inference and serialisation
    # ------------------------------------------------------------------

    def test_boolean_only_column_major(self):
        """Pure-boolean CSV produces column-major True/False literals."""
        result = self._load("x,y\n1,0\nt,f\n")
        self.assertEqual(result,
                         '(mkITable ((True True) (False False)) (x y))')

    def test_continuous_only_column_major(self):
        """Pure-float CSV produces column-major repr(float) literals."""
        result = self._load("a,b\n1.5,2.0\n3.0,4.5\n")
        self.assertEqual(result,
                         '(mkITable ((1.5 3.0) (2.0 4.5)) (a b))')

    def test_mixed_bool_widens_to_contin(self):
        """A column that starts 0/1 then sees a float widens to CONTIN."""
        result = self._load("x,y\n1,0\n0.5,1\n")
        self.assertEqual(result,
                         '(mkITable ((1.0 0.5) (False True)) (x y))')

    def test_enum_column(self):
        """String-valued column is preserved as bare MeTTa atoms."""
        result = self._load("label,score\nspam,1\nham,0\n")
        self.assertEqual(result,
                         '(mkITable ((spam ham) (True False)) (label score))')

    def test_enum_values_as_target(self):
        """Enum column can be the named target; it moves to last position."""
        result = self._load("score,label\n1,spam\n0,ham\n", target="label")
        self.assertEqual(result,
                         '(mkITable ((True False) (spam ham)) (score label))')
        self.assertEqual(
            csv_helper.load_enum_table(self.path, "label"),
            '(mkITable ((True False) ((mkEnum "spam") (mkEnum "ham"))) (score label))',
        )

    # ------------------------------------------------------------------
    # Target-column reordering
    # ------------------------------------------------------------------

    def test_target_last_by_default(self):
        """With no target specified, the last column stays last."""
        result = self._load("x,y,z\n1,0,1\n0,1,0\n")
        self.assertEqual(result,
                         '(mkITable ((True False) (False True) (True False)) (x y z))')

    def test_target_reorder_named(self):
        """Named target column is moved to last position in both data and labels."""
        result = self._load("out,a,b\n1,0,1\n0,1,0\n", target="out")
        self.assertEqual(result,
                         '(mkITable ((False True) (True False) (True False)) (a b out))')

    def test_target_already_last(self):
        """Naming the last column explicitly still produces correct output."""
        result = self._load("x,y\n1,0\n0,1\n", target="y")
        self.assertEqual(result,
                         '(mkITable ((True False) (False True)) (x y))')

    # ------------------------------------------------------------------
    # Comment-line skipping
    # ------------------------------------------------------------------

    def test_comment_hash_skipped(self):
        """Lines starting with # are ignored (C++ get_data_line behaviour)."""
        result = self._load("x,y\n# this is a comment\n1,0\n0,1\n")
        self.assertEqual(result,
                         '(mkITable ((True False) (False True)) (x y))')

    def test_comment_semicolon_skipped(self):
        result = self._load("x,y\n; comment\n1,0\n")
        self.assertEqual(result,
                         '(mkITable ((True) (False)) (x y))')

    def test_comment_bang_skipped(self):
        result = self._load("x,y\n! comment\n0,1\n")
        self.assertEqual(result,
                         '(mkITable ((False) (True)) (x y))')

    # ------------------------------------------------------------------
    # UTF-8 BOM
    # ------------------------------------------------------------------

    def test_bom_stripped(self):
        """A leading UTF-8 BOM does not appear in the first column label."""
        self.path.write_bytes(b"\xef\xbb\xbfx,y\r\n1,0\r\n")
        result = csv_helper.load_table(self.path)
        self.assertEqual(result, '(mkITable ((True) (False)) (x y))')
        self.assertNotIn("\ufeff", result)

    # ------------------------------------------------------------------
    # Error handling
    # ------------------------------------------------------------------

    def test_empty_file_raises(self):
        with self.assertRaisesRegex(ValueError, "empty CSV"):
            self._load("")

    def test_header_only_raises(self):
        with self.assertRaisesRegex(ValueError, "header only"):
            self._load("x,y\n")

    def test_ragged_row_raises(self):
        with self.assertRaisesRegex(ValueError, "row 3"):
            self._load("x,y\n1,0\n1\n")

    def test_unknown_target_raises(self):
        with self.assertRaisesRegex(ValueError, "target feature"):
            self._load("x,y\n1,0\n", target="z")

    def test_duplicate_header_raises(self):
        with self.assertRaisesRegex(ValueError, "duplicate header"):
            self._load("x,x\n1,0\n")

    def test_empty_header_cell_raises(self):
        with self.assertRaisesRegex(ValueError, "empty header"):
            self._load("x, \n1,0\n")

    def test_unsafe_header_labels_raise(self):
        for header in ('"a b"', '"(a)"', '"a;b"', '"$a"'):
            with self.subTest(header=header):
                with self.assertRaisesRegex(ValueError, "unsafe header label"):
                    self._load(f"{header},y\n1,0\n")

    def test_unsafe_enum_cells_raise(self):
        cells = ('', '   ', '"a b"', '"(a)"', '"a;b"', '"""a"""', '"$a"')
        for cell in cells:
            with self.subTest(cell=cell):
                with self.assertRaisesRegex(
                    ValueError, r"row 2, column 2 \('label'\): .*enum"
                ):
                    self._load(f"score,label\n1,{cell}\n", target="score")

    def test_quoted_semicolon_in_first_column_is_data(self):
        with self.assertRaisesRegex(
            ValueError, r"row 3, column 1 \('label'\): .*enum"
        ):
            self._load('label,score\n; comment\n";label",1\nham,0\n')

    def test_non_finite_cells_raise_in_numeric_and_enum_columns(self):
        tokens = ("inf", "-inf", "+inf", "Infinity", "nan", "-nan", "+nan", "1e309")
        for token in tokens:
            for previous in ("1.5", "spam"):
                with self.subTest(token=token, previous=previous):
                    with self.assertRaisesRegex(
                        ValueError, r"row 3, column 2 \('value'\): .*finite"
                    ):
                        self._load(f"score,value\n1,{previous}\n0,{token}\n")

    # ------------------------------------------------------------------
    # Error bridge
    # ------------------------------------------------------------------

    def test_bridge_missing_file(self):
        result = csv_helper.load_table_result(self.path)   # file not written
        self.assertTrue(result.startswith("(mkCEvalError "))

    def test_bridge_bad_file(self):
        self._write("x,y\n1,0\n1\n")
        result = csv_helper.load_table_result(self.path)
        self.assertTrue(result.startswith('(mkCEvalError "'))
        self.assertIn("row 3", result)

    def test_malformed_csv_raises(self):
        with self.assertRaisesRegex(csv.Error, "row 2"):
            self._load('x,y\n"unterminated,2\n')
        result = csv_helper.load_table_result(self.path)
        self.assertTrue(result.startswith('(mkCEvalError "'))
        self.assertIn("row 2", result)

    def test_comment_before_header_skipped_and_line_numbers_preserved(self):
        result = self._load("# leading comment\n; second comment\nx,y\n1,0\n0,1\n")
        self.assertEqual(result,
                         '(mkITable ((True False) (False True)) (x y))')
        with self.assertRaisesRegex(ValueError, "row 5"):
            self._load("# leading comment\n; second comment\nx,y\n1,0\n1\n")

    def test_boolean_aliases_classified_as_enum(self):
        result = self._load("x,y\ntrue,yes\nfalse,no\n")
        self.assertEqual(result,
                         '(mkITable ((true false) (yes no)) (x y))')

    def test_bridge_on_success(self):
        self._write("x,y\n1,0\n")
        result = csv_helper.load_table_result(self.path)
        self.assertTrue(result.startswith("(mkITable "))

    # ------------------------------------------------------------------
    # Consistency with the specialised loaders
    # ------------------------------------------------------------------

    def test_pure_boolean_consistent_with_load_boolean_table(self):
        """For a pure-boolean CSV, load_table and load_boolean_table agree
        on data values and label ordering (though label quoting differs:
        load_boolean_table uses bare symbols, load_table uses JSON strings).
        """
        self._write("x,y\n1,0\nt,f\nT,F\n")
        gen = csv_helper.load_table(self.path)
        import re
        data_gen = re.search(r"mkITable (\(.*?\)) \(", gen).group(1)
        bool_ref = csv_helper.load_boolean_table(self.path)
        data_ref = re.search(r"mkITable (\(.*?\)) \(", bool_ref).group(1)
        self.assertEqual(data_gen, data_ref)


class BooleanTableTests(unittest.TestCase):
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory()
        self.addCleanup(self.directory.cleanup)
        self.path = Path(self.directory.name) / "input.csv"

    def test_boolean_aliases_and_target_reorder(self):
        self.path.write_text("out,x,y\nYES,0,t\nf,True,no\n", encoding="utf-8")
        self.assertEqual(
            csv_helper.load_boolean_table(self.path, "out"),
            "(mkITable ((False True) (True False) (True False)) (x y out))",
        )

    def test_non_boolean_cell_raises(self):
        self.path.write_text("x,y\n0.5,1\n", encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "as boolean"):
            csv_helper.load_boolean_table(self.path)


if __name__ == "__main__":
    unittest.main()
