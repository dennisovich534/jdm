"""jdm - the command-line client of the jdm daemon.

Subcommands are declared with `argparse` and dispatched from `main`.
Phase 0 has `version`; add, list, pause and resume arrive in Phase 3.

    jac run cli -- version
"""

import argparse;
import sys;
import from core.version { VERSION }

def build_parser -> argparse.ArgumentParser {
    parser = argparse.ArgumentParser(prog="jdm", description="JDM download manager");
    commands = parser.add_subparsers(dest="command", required=True);
    commands.add_parser("version", help="Print the JDM version");
    return parser;
}

def main(argv: list[str] | None = None) -> int {
    args = build_parser().parse_args(argv);
    if args.command == "version" {
        print(f"jdm {VERSION}");
        return 0;
    }
    return 2;
}

with entry:__main__ {
    sys.`exit(main());
}
