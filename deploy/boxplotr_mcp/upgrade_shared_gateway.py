"""Prepare a targeted BoxPlotR upgrade without replacing shared tools or analytics.

Writes a reviewable candidate; installation and service restart are separate steps.
"""
import argparse
import ast
from pathlib import Path


FUNCTIONS = {"validate_data", "generate_boxplot", "health"}


def selected(node):
    return ((isinstance(node, (ast.FunctionDef, ast.AsyncFunctionDef)) and node.name in FUNCTIONS)
            or (isinstance(node, ast.ImportFrom) and node.module == "boxplotr_mcp_server"))


def prepare(shared: str, template: str) -> str:
    tree, new_tree = ast.parse(shared), ast.parse(template)
    old_nodes = [n for n in tree.body if selected(n)]
    new_nodes = [n for n in new_tree.body if selected(n)]
    if len(old_nodes) != 4 or len(new_nodes) != 4:
        raise ValueError("Expected one worker import and three BoxPlotR functions")
    lines, template_lines = shared.splitlines(keepends=True), template.splitlines(keepends=True)
    replacements = {}
    for node in new_nodes:
        start = min([node.lineno] + [d.lineno for d in getattr(node, "decorator_list", [])]) - 1
        key = node.name if hasattr(node, "name") else "worker_import"
        replacements[key] = template_lines[start:node.end_lineno]
    for node in reversed(old_nodes):
        start = min([node.lineno] + [d.lineno for d in getattr(node, "decorator_list", [])]) - 1
        key = node.name if hasattr(node, "name") else "worker_import"
        lines[start:node.end_lineno] = replacements[key]
    result = "".join(lines)
    # Everything outside the explicitly selected nodes must retain its AST.
    protected = lambda t: [ast.dump(n, include_attributes=False) for n in t.body if not selected(n)]
    if protected(tree) != protected(ast.parse(result)):
        raise ValueError("Shared gateway behavior changed outside BoxPlotR functions")
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--shared", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    template = Path(__file__).with_name("app.py")
    args.output.write_text(prepare(args.shared.read_text(), template.read_text()))


if __name__ == "__main__":
    main()
