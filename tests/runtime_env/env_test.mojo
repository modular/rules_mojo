from std.os import getenv
from std.sys import argv
from std.testing import assert_equal


def main() raises:
    assert_equal(getenv("RULES_MOJO_TEST_VALUE"), String(argv()[1]))
