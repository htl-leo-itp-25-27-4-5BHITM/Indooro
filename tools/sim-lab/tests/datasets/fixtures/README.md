# Synthetic test fixtures

Everything here was written by hand/script for the tests of EP-10. These are **synthetic test fixtures**, not data from
any real dataset: they copy only file names and column layouts. Files carry the suffix `.fixture` so that no path matches the
dataset patterns that `test_git_hygiene.py` forbids in git; the tests copy them to the real names in a temporary directory.
