"""Reject declarations containing more than one variable declarator."""

import subprocess
import sys
from pathlib import Path

from tree_sitter import Language, Parser
import tree_sitter_cpp


def main():
    parser = Parser(Language(tree_sitter_cpp.language()))
    paths = subprocess.check_output(
        [
            "git", "ls-files", "-z", "--",
            "*.cpp", "*.hpp", "*.c", "*.h", "*.cc", "*.hh", "*.cxx", "*.hxx",
        ]
    ).decode().split("\0")
    violations = 0
    for name in filter(None, paths):
        source = Path(name).read_bytes()
        root = parser.parse(source).root_node
        pending = [root]
        while pending:
            node = pending.pop()
            if node.type in ("declaration", "field_declaration"):
                declarators = node.children_by_field_name("declarator")
                if len(declarators) > 1:
                    line, column = node.start_point
                    print(
                        f"{name}:{line + 1}:{column + 1}: "
                        "declare each variable separately"
                    )
                    violations += 1
            pending.extend(reversed(node.named_children))
    if violations:
        print(f"{violations} grouped declarations found.")
    else:
        print("All tracked C/C++ files use individual variable declarations.")
    return int(violations != 0)


if __name__ == "__main__":
    sys.exit(main())
