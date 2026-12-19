#!/usr/bin/env python3
"""Keyboard-first terminal interface for mqvhdl."""

from __future__ import annotations

import argparse
import curses
import os
import shlex
import subprocess
import sys
import textwrap
from pathlib import Path


class App:
    def __init__(self, screen: curses.window, engine: Path) -> None:
        self.screen = screen
        self.engine = engine
        self.selected = 0
        self.message = "↑/↓ Navigate  Enter Select  g Generate  b Build  r Run  t Test  w Waves  q Quit"
        self.accent = curses.A_BOLD
        self.muted = curses.A_DIM
        self.descriptions = [
            "Inspect the current project's configuration, design units, testbenches and build state.",
            "Create a new project with configurable source and testbench directories and VHDL standard.",
            "Review or edit the project's .mqvhdl settings with your preferred terminal editor.",
            "Generate an entity, architecture, package or DUT-aware testbench with guided prompts.",
            "Insert managed signal declarations and process templates into a generated architecture.",
            "Analyze the selected dependency closure, build all files or elaborate a testbench.",
            "Build and simulate a testbench, with optional waveform capture and GTKWave viewing.",
            "Run the project's testbenches and collect individual logs and a regression report.",
            "Inspect captures, create sessions, edit signal profiles, compare and prune waveforms.",
            "Remove generated caches, binaries, logs and waveform output after confirmation.",
            "Open the complete command-line help and option reference.",
        ]
        self.items = [
            ("Project overview", self.overview),
            ("Initialize project", self.initialize),
            ("Project configuration", self.edit_config),
            ("Generate design unit", self.generate_menu),
            ("Add to architecture", self.add_menu),
            ("Build project", self.build),
            ("Run simulation", self.run_simulation),
            ("Run regression", self.regression),
            ("Waveform manager", self.waveforms),
            ("Project cleanup", self.clean),
            ("CLI help", lambda: self.run_command("help")),
        ]

    def write(self, y: int, x: int, value: str, attr: int = 0) -> None:
        height, width = self.screen.getmaxyx()
        if 0 <= y < height and x < width:
            self.screen.addnstr(y, max(0, x), value, max(0, width - max(0, x) - 1), attr)

    def draw(self) -> None:
        self.screen.erase()
        height, width = self.screen.getmaxyx()
        self.write(0, 2, "◆ mqvhdl", self.accent)
        self.write(0, max(2, width - 26), "VHDL WORKSPACE  /  0.5.0", self.muted)
        self.write(1, 2, "━" * max(0, width - 4), self.muted)
        root = self.project_root()
        self.write(2, 2, "PROJECT", self.accent)
        self.write(3, 2, str(root) if root else "No project detected · initialize one to begin", self.muted)
        compact = height < 17 or width < 60
        start_y = 5 if compact else 7
        self.write(start_y - 2, 2, "WORKSPACE", self.accent)
        visible = max(1, height - start_y - 3)
        first = max(0, min(self.selected - visible + 1, len(self.items) - visible))
        for index in range(first, min(len(self.items), first + visible)):
            y = start_y + index - first
            marker = "› " if index == self.selected else "  "
            attr = curses.A_REVERSE | curses.A_BOLD if index == self.selected else curses.A_NORMAL
            self.write(y, 3, marker + self.items[index][0], attr)
        if not compact:
            panel_x = min(37, max(30, width // 3))
            for y in range(5, height - 3):
                self.write(y, panel_x, "│", self.muted)
            self.write(5, panel_x + 3, "OVERVIEW", self.accent)
            self.write(7, panel_x + 3, self.items[self.selected][0], curses.A_BOLD)
            wrapped = textwrap.wrap(self.descriptions[self.selected], width=max(12, width - panel_x - 8))
            for offset, line in enumerate(wrapped[:4]):
                self.write(9 + offset, panel_x + 3, line)
            self.write(15, panel_x + 3, "KEYBOARD", self.accent)
            for offset, line in enumerate(("↑ ↓ / j k   Navigate", "Enter       Select", "?           Key reference", "q / Esc     Quit")):
                self.write(17 + offset, panel_x + 3, line, self.muted)
            self.write(height - 4, panel_x + 3, "CLI and TUI share the same engine.", self.muted)
        if compact:
            self.write(height - 3, 2, "Resize terminal for the full workspace layout.", curses.A_DIM)
        self.write(height - 2, 2, self.message[: max(0, width - 4)], curses.A_DIM)
        self.screen.refresh()

    @staticmethod
    def project_root() -> Path | None:
        for directory in (Path.cwd(), *Path.cwd().parents):
            if (directory / ".mqvhdl").is_file():
                return directory
        return None

    def prompt(self, label: str, default: str = "") -> str | None:
        value = ""
        try:
            try:
                curses.curs_set(1)
            except curses.error:
                pass
            while True:
                height, width = self.screen.getmaxyx()
                label_y = max(0, height - 4)
                input_y = max(0, height - 3)
                prompt_label = f"{label} [{default}]: " if default else f"{label}: "
                self.write(label_y, 2, " " * max(0, width - 4))
                self.write(label_y, 2, prompt_label, curses.A_BOLD)
                self.write(input_y, 2, " " * max(0, width - 4))
                self.write(input_y, 2, value[-max(1, width - 5):])
                try:
                    self.screen.move(input_y, min(width - 1, 2 + len(value[-max(1, width - 5):])))
                except curses.error:
                    pass
                self.screen.refresh()
                try:
                    key = self.screen.get_wch()
                except curses.error:
                    continue
                if key == curses.KEY_RESIZE:
                    continue
                if key in (10, 13, curses.KEY_ENTER, "\n", "\r"):
                    return value.strip() or default
                if key in (27, "\x1b"):
                    return None
                if key in (curses.KEY_BACKSPACE, "\x7f", "\b"):
                    value = value[:-1]
                elif isinstance(key, str) and key.isprintable():
                    value += key
        finally:
            try:
                curses.curs_set(0)
            except curses.error:
                pass

    def execute(self, args: list[str]) -> None:
        self.screen.clear()
        self.screen.refresh()
        curses.endwin()
        print(f"\n$ mqvhdl {' '.join(args)}\n")
        try:
            result = subprocess.run([str(self.engine), *args], check=False)
            code = result.returncode
        except OSError as exc:
            print(f"mqvhdl: could not execute command: {exc}", file=sys.stderr)
            code = 127
        input("\nPress Enter to return to mqvhdl...")
        curses.reset_prog_mode()
        self.screen.keypad(True)
        self.screen.refresh()
        self.message = f"Last command exited with status {code}"

    def run_external(self, args: list[str], label: str) -> None:
        self.screen.clear()
        self.screen.refresh()
        curses.endwin()
        print(f"\n$ {label}\n")
        try:
            result = subprocess.run(args, check=False)
            code = result.returncode
        except OSError as exc:
            print(f"mqvhdl: could not execute program: {exc}", file=sys.stderr)
            code = 127
        input("\nPress Enter to return to mqvhdl...")
        curses.reset_prog_mode()
        self.screen.keypad(True)
        self.screen.refresh()
        self.message = f"Last action exited with status {code}"

    def run_command(self, command: str) -> None:
        self.execute(command.split())

    def select_menu(self, title: str, entries: list[tuple[str, object]]) -> object | None:
        selected = 0
        while True:
            self.screen.erase()
            height, width = self.screen.getmaxyx()
            self.write(1, 2, "mqvhdl  /  " + title, curses.A_BOLD)
            self.write(2, 2, "━" * max(0, width - 4), curses.A_DIM)
            visible = max(1, height - 8)
            first = max(0, min(selected - visible + 1, len(entries) - visible))
            for index in range(first, min(len(entries), first + visible)):
                y = 4 + index - first
                label = entries[index][0]
                attr = curses.A_REVERSE | curses.A_BOLD if index == selected else curses.A_NORMAL
                self.write(y, 3, ("› " if index == selected else "  ") + label, attr)
            self.write(height - 2, 2, "↑/↓ Navigate  Enter Select  Esc Back", curses.A_DIM)
            self.screen.refresh()
            key = self.screen.getch()
            if key == curses.KEY_RESIZE:
                continue
            if key in (27, ord("q"), curses.KEY_LEFT, curses.KEY_BACKSPACE):
                return None
            if key in (curses.KEY_UP, ord("k")):
                selected = (selected - 1) % len(entries)
            elif key in (curses.KEY_DOWN, ord("j")):
                selected = (selected + 1) % len(entries)
            elif key in (curses.KEY_ENTER, 10, 13):
                return entries[selected][1]

    def generate_menu(self) -> None:
        action = self.select_menu("Generate", [
            ("Entity", self.entity),
            ("Architecture", self.architecture),
            ("Package", self.package),
            ("Testbench", self.testbench),
        ])
        if callable(action):
            action()

    def add_menu(self) -> None:
        action = self.select_menu("Add to architecture", [
            ("Signal", self.add_signal),
            ("Process", self.add_process),
        ])
        if callable(action):
            action()

    def overview(self) -> None:
        self.execute(["list"])

    def initialize(self) -> None:
        source = self.prompt("Source directory", "src")
        if not source:
            return
        testbench = self.prompt("Testbench directory", "tb")
        if not testbench:
            return
        standard = self.prompt("VHDL standard (87/93/00/02/08/19)", "93")
        if standard:
            self.execute(["init", "--source-dir", source, "--testbench-dir", testbench, "--std", standard])

    def edit_config(self) -> None:
        root = self.project_root()
        if not root:
            self.message = "No project configuration found. Initialize a project first."
            return
        editor = shlex.split(os.environ.get("EDITOR", "vi"))
        self.run_external([*editor, str(root / ".mqvhdl")], f"{shlex.join(editor)} {root / '.mqvhdl'}")

    def build(self) -> None:
        action = self.select_menu("Build", [
            ("Build selected/default testbench dependencies", ["build"]),
            ("Build all VHDL files", ["build", "--all"]),
            ("Build and elaborate a testbench", self.build_elaborate),
        ])
        if isinstance(action, list):
            self.execute(action)
        elif callable(action):
            action()

    def build_elaborate(self) -> None:
        testbench = self.prompt("Testbench entity")
        if testbench:
            self.execute(["build", "--elaborate", "--tb", testbench])

    def entity(self) -> None:
        name = self.prompt("Entity name")
        if not name:
            return
        ports = self.prompt("Ports (semicolon separated name:mode:type)", "clk:in:std_logic")
        if ports is None:
            return
        generics = self.prompt("Generics (semicolon separated name:type[:default])")
        if generics is None:
            return
        contexts = self.prompt("Context clauses (semicolon separated)")
        if contexts is None:
            return
        output_dir = self.prompt("Output directory (blank = configured source directory)")
        if output_dir is None:
            return
        force = self.prompt("Overwrite entity file? (y/N)", "n")
        if force is None:
            return
        args = ["generate", "entity", name]
        if ports:
            args.extend(["--ports", ports])
        if generics:
            for generic in generics.split(";"):
                if generic.strip():
                    args.extend(["--generic", generic.strip()])
        if contexts:
            for clause in contexts.split(";"):
                if clause.strip():
                    args.extend(["--use", clause.strip()])
        if output_dir:
            args.extend(["--dir", output_dir])
        if force.lower() in {"y", "yes"}:
            args.append("--force")
        self.execute(args)

    def architecture(self) -> None:
        entity = self.prompt("Entity name")
        if not entity:
            return
        name = self.prompt("Architecture name", "rtl")
        if not name:
            return
        append = self.prompt("Append to the entity file? (y/N)", "n")
        args = ["generate", "architecture", entity, "--name", name]
        if append and append.lower() in {"y", "yes"}:
            args.append("--append")
        else:
            output_dir = self.prompt("Output directory (blank = configured source directory)")
            if output_dir is None:
                return
            if output_dir:
                args.extend(["--dir", output_dir])
        entity_file = self.prompt("Entity source file (blank = automatic discovery)")
        if entity_file is None:
            return
        if entity_file:
            args.extend(["--file", entity_file])
        force = self.prompt("Overwrite an existing architecture file? (y/N)", "n")
        if force is None:
            return
        if force.lower() in {"y", "yes"}:
            args.append("--force")
        self.execute(args)

    def testbench(self) -> None:
        entity = self.prompt("DUT entity")
        if not entity:
            return
        duration = self.prompt("Simulation duration", "1us")
        period = self.prompt("Clock period", "10ns")
        generics = self.prompt("Generic overrides (semicolon separated NAME=VALUE)")
        if generics is None:
            return
        no_clock = self.prompt("Disable automatic clock generation? (y/N)", "n")
        if duration and period and no_clock is not None:
            args = ["generate", "tb", entity, "--duration", duration, "--clock-period", period]
            if generics:
                for item in generics.split(";"):
                    if item.strip():
                        args.extend(["--generic", item.strip()])
            if no_clock.lower() in {"y", "yes"}:
                args.append("--no-clock")
            output_dir = self.prompt("Output directory (blank = configured testbench directory)")
            if output_dir is None:
                return
            force = self.prompt("Overwrite an existing testbench file? (y/N)", "n")
            if force is None:
                return
            if output_dir:
                args.extend(["--dir", output_dir])
            if force.lower() in {"y", "yes"}:
                args.append("--force")
            self.execute(args)

    def package(self) -> None:
        name = self.prompt("Package name")
        if not name:
            return
        output_dir = self.prompt("Output directory (blank = configured source directory)")
        if output_dir is None:
            return
        force = self.prompt("Overwrite an existing package file? (y/N)", "n")
        if force is None:
            return
        args = ["generate", "package", name]
        if output_dir:
            args.extend(["--dir", output_dir])
        if force.lower() in {"y", "yes"}:
            args.append("--force")
        self.execute(args)

    def add_signal(self) -> None:
        path = self.prompt("Architecture file", "src/entity_rtl.vhd")
        if not path:
            return
        declaration = self.prompt("Signal declaration", "count : integer := 0")
        if declaration:
            self.execute(["add", "signal", path, declaration])

    def add_process(self) -> None:
        path = self.prompt("Architecture file", "src/entity_rtl.vhd")
        if not path:
            return
        name = self.prompt("Process name", "worker")
        if not name:
            return
        sensitivity = self.prompt("Sensitivity list (blank = process with wait)")
        if sensitivity is None:
            return
        args = ["add", "process", path, "--name", name]
        if sensitivity:
            args.extend(["--sensitivity", sensitivity])
        self.execute(args)

    def run_simulation(self) -> None:
        testbench = self.prompt("Testbench entity (blank = interactive selection)")
        if testbench is None:
            return
        format_name = self.prompt("Waveform format (ghw/vcd/fst)", "ghw")
        if format_name is None:
            return
        stop_time = self.prompt("Stop time (blank = testbench default)")
        if stop_time is None:
            return
        output_name = self.prompt("Waveform output name (blank = testbench name)")
        if output_name is None:
            return
        assert_level = self.prompt("Assertion level (note/warning/error/failure/none)", "failure")
        if assert_level is None:
            return
        generics = self.prompt("Generic overrides (semicolon separated NAME=VALUE)")
        if generics is None:
            return
        waveform = self.prompt("Generate waveform? (Y/n)", "y")
        if waveform is None:
            return
        open_viewer = self.prompt("Open GTKWave after simulation? (Y/n)", "y")
        if open_viewer is None:
            return
        wave_profile = self.prompt("Disable saved signal profile? (y/N)", "n")
        if wave_profile is None:
            return
        args = ["run"]
        if testbench:
            args.extend(["--tb", testbench])
        if format_name:
            args.extend(["--format", format_name])
        if stop_time:
            args.extend(["--stop-time", stop_time])
        if output_name:
            args.extend(["--output", output_name])
        if assert_level:
            args.extend(["--assert-level", assert_level])
        if generics:
            for item in generics.split(";"):
                if item.strip():
                    args.extend(["--generic", item.strip()])
        if waveform.lower() in {"n", "no"}:
            args.append("--no-wave")
        elif open_viewer.lower() in {"n", "no"}:
            args.append("--no-open")
        else:
            args.append("--open")
        if wave_profile.lower() in {"y", "yes"}:
            args.append("--no-wave-opt")
        self.execute(args)

    def regression(self) -> None:
        testbench = self.prompt("Testbench entity (blank = all)")
        if testbench is None:
            return
        format_name = self.prompt("Waveform format (ghw/vcd/fst)", "ghw")
        if format_name is None:
            return
        stop_time = self.prompt("Stop time override (blank = testbench default)")
        if stop_time is None:
            return
        fail_fast = self.prompt("Stop on first failure? (y/N)", "n")
        if fail_fast is None:
            return
        assert_level = self.prompt("Assertion level (note/warning/error/failure/none)", "failure")
        if assert_level is None:
            return
        waveform = self.prompt("Generate waveforms for testbenches? (y/N)", "n")
        if waveform is None:
            return
        args = ["test"]
        if testbench:
            args.extend(["--tb", testbench])
        if format_name:
            args.extend(["--format", format_name])
        if stop_time:
            args.extend(["--stop-time", stop_time])
        if assert_level:
            args.extend(["--assert-level", assert_level])
        if waveform.lower() not in {"y", "yes"}:
            args.append("--no-wave")
        if fail_fast.lower() in {"y", "yes"}:
            args.append("--fail-fast")
        self.execute(args)

    def waveforms(self) -> None:
        action = self.select_menu("Waveform manager", [
            ("List captures and sessions", ["wave", "list"]),
            ("Inspect a capture", self.inspect_capture),
            ("Open a capture", self.open_capture),
            ("List GTKWave sessions", ["wave", "session", "list"]),
            ("Create GTKWave session", self.create_session),
            ("Remove GTKWave session", self.remove_session),
            ("Manage GHDL signal profile", self.signal_profile_menu),
            ("Compare two captures", self.compare_waveforms),
            ("Preview waveform pruning", self.prune_waveforms),
        ])
        if isinstance(action, list):
            self.execute(action)
        elif callable(action):
            action()

    def create_session(self) -> None:
        wave = self.prompt("Capture name", "latest")
        if not wave:
            return
        name = self.prompt("Session name", "debug")
        if not name:
            return
        signals = self.prompt("Initial signals (semicolon separated)")
        if signals is None:
            return
        force = self.prompt("Replace an existing session? (y/N)", "n")
        if force is None:
            return
        args = ["wave", "session", "create", wave, "--name", name]
        if signals:
            for signal in signals.split(";"):
                if signal.strip():
                    args.extend(["--signal", signal.strip()])
        if force.lower() in {"y", "yes"}:
            args.append("--force")
        self.execute(args)

    def inspect_capture(self) -> None:
        capture = self.prompt("Capture name", "latest")
        if capture:
            self.execute(["wave", "info", capture])

    def open_capture(self) -> None:
        capture = self.prompt("Capture name", "latest")
        if not capture:
            return
        session = self.prompt("GTKWave session (blank = matching/default session)")
        if session is None:
            return
        args = ["wave", "open", capture]
        if session:
            args.extend(["--session", session])
        self.execute(args)

    def remove_session(self) -> None:
        name = self.prompt("Session name to remove")
        confirmation = self.prompt(f"Type REMOVE to delete session '{name}'") if name else None
        if name and confirmation == "REMOVE":
            self.execute(["wave", "session", "remove", name])

    def signal_profile_menu(self) -> None:
        action = self.select_menu("Signal profile", [
            ("Show profile", self.show_signal_profile),
            ("Edit profile", self.edit_signal_profile),
            ("Reset profile", self.reset_signal_profile),
        ])
        if callable(action):
            action()

    def show_signal_profile(self) -> None:
        testbench = self.prompt("Testbench entity")
        if testbench:
            self.execute(["wave", "options", testbench])

    def edit_signal_profile(self) -> None:
        testbench = self.prompt("Testbench entity")
        if testbench:
            self.execute(["wave", "options", testbench, "--edit"])

    def reset_signal_profile(self) -> None:
        testbench = self.prompt("Testbench entity")
        confirmation = self.prompt(f"Type RESET to delete the profile for '{testbench}'") if testbench else None
        if testbench and confirmation == "RESET":
            self.execute(["wave", "options", testbench, "--reset"])

    def compare_waveforms(self) -> None:
        left = self.prompt("First capture")
        if not left:
            return
        right = self.prompt("Second capture")
        if not right:
            return
        separate = self.prompt("Use separate viewer windows? (y/N)", "n")
        if separate is not None:
            args = ["wave", "compare", left, right]
            if separate.lower() in {"y", "yes"}:
                args.append("--separate")
            self.execute(args)

    def prune_waveforms(self) -> None:
        keep = self.prompt("Number of captures to keep", "20")
        if not keep or not keep.isdigit():
            return
        self.execute(["wave", "prune", "--keep", keep])
        confirm = self.prompt("Delete the older captures now? (y/N)", "n")
        if confirm and confirm.lower() in {"y", "yes"}:
            self.execute(["wave", "prune", "--keep", keep, "--yes"])

    def clean(self) -> None:
        confirmation = self.prompt("Type CLEAN to remove this project's cache and build outputs")
        if confirmation == "CLEAN":
            self.execute(["clean"])

    def loop(self) -> None:
        try:
            curses.curs_set(0)
        except curses.error:
            pass
        self.screen.keypad(True)
        if curses.has_colors():
            curses.start_color()
            try:
                curses.use_default_colors()
            except curses.error:
                pass
            try:
                curses.init_pair(1, curses.COLOR_CYAN, -1)
                self.accent = curses.color_pair(1) | curses.A_BOLD
            except curses.error:
                self.accent = curses.A_BOLD
        while True:
            self.draw()
            key = self.screen.getch()
            if key == curses.KEY_RESIZE:
                continue
            if key in (ord("q"), 27):
                return
            if key in (curses.KEY_UP, ord("k")):
                self.selected = (self.selected - 1) % len(self.items)
            elif key in (curses.KEY_DOWN, ord("j")):
                self.selected = (self.selected + 1) % len(self.items)
            elif key in (curses.KEY_ENTER, 10, 13):
                self.items[self.selected][1]()
            elif key == ord("g"):
                self.generate_menu()
            elif key == ord("b"):
                self.build()
            elif key == ord("r"):
                self.run_simulation()
            elif key == ord("t"):
                self.regression()
            elif key == ord("w"):
                self.waveforms()
            elif key == ord("s"):
                self.edit_config()
            elif key == ord("?"):
                self.message = "↑/↓ or j/k move · g Generate · b Build · r Run · t Test · w Waves · s Settings · q Quit"


def main() -> int:
    parser = argparse.ArgumentParser(description="mqvhdl keyboard-first terminal interface")
    parser.add_argument("--engine", type=Path, required=True)
    args = parser.parse_args()
    engine = args.engine.resolve()
    if not engine.is_file():
        parser.error(f"mqvhdl engine not found: {engine}")
    if not sys.stdin.isatty() or not sys.stdout.isatty():
        print("mqvhdl: the interactive interface requires a terminal. Use 'mqvhdl --help' for CLI commands.", file=sys.stderr)
        return 2
    try:
        curses.wrapper(lambda screen: App(screen, engine).loop())
    except KeyboardInterrupt:
        return 130
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
