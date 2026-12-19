# shellcheck shell=bash
# ─────────────────────────────────────────────
# v0.4.0 — HDL automation and code generation
# ─────────────────────────────────────────────

run_codegen() {
  local kind="$1"; shift
  require_project
  load_config
  require_command python3
  python3 - "$SOURCE_DIR" "$TESTBENCH_DIR" "$STD" "$kind" "$@" <<'PY'
import argparse
import re
import sys
from pathlib import Path

source_dir, tb_dir, standard, kind = sys.argv[1:5]
argv = sys.argv[5:]
IDENT = re.compile(r"^[A-Za-z][A-Za-z0-9_]*$")

def check_ident(value, what="identifier"):
    if not IDENT.fullmatch(value) or "__" in value or value.endswith("_"):
        raise SystemExit(f"mqvhdl: invalid VHDL {what}: {value!r}")

def write_new(path, content, force=False):
    path.parent.mkdir(parents=True, exist_ok=True)
    if path.exists() and not force:
        raise SystemExit(f"mqvhdl: refusing to overwrite {path} (use --force)")
    tmp = path.with_name(path.name + ".mqvhdl.tmp")
    tmp.write_text(content, encoding="utf-8")
    tmp.replace(path)
    print(f"✓ Generated {path}")

def uncomment(text):
    return re.sub(r"--[^\n]*", "", text)

def balanced_clause(text, keyword):
    m = re.search(r"\b" + re.escape(keyword) + r"\s*\(", text, re.I)
    if not m: return ""
    start = text.find("(", m.start())
    depth, quoted, i = 0, False, start
    while i < len(text):
        ch = text[i]
        if ch == '"':
            if quoted and i + 1 < len(text) and text[i + 1] == '"':
                i += 2; continue
            quoted = not quoted
        elif not quoted:
            if ch == "(": depth += 1
            elif ch == ")":
                depth -= 1
                if depth == 0: return text[start + 1:i]
        i += 1
    raise SystemExit(f"mqvhdl: unterminated {keyword} clause")

def split_top(text, delimiter):
    parts, start, depth, quoted, i = [], 0, 0, False, 0
    while i < len(text):
        ch = text[i]
        if ch == '"':
            if quoted and i + 1 < len(text) and text[i + 1] == '"':
                i += 2; continue
            quoted = not quoted
        elif not quoted:
            if ch == "(": depth += 1
            elif ch == ")": depth -= 1
            elif ch == delimiter and depth == 0:
                parts.append(text[start:i].strip()); start = i + 1
        i += 1
    if text[start:].strip(): parts.append(text[start:].strip())
    return parts

def split_default(rest):
    depth, quoted, i = 0, False, 0
    while i < len(rest) - 1:
        ch = rest[i]
        if ch == '"':
            if quoted and i + 1 < len(rest) and rest[i + 1] == '"':
                i += 2; continue
            quoted = not quoted
        elif not quoted:
            if ch == "(": depth += 1
            elif ch == ")": depth -= 1
            elif ch == ":" and rest[i + 1] == "=" and depth == 0:
                return rest[:i].strip(), rest[i + 2:].strip()
        i += 1
    return rest.strip(), ""

def parse_declarations(clause, what):
    found = []
    for decl in split_top(clause, ";"):
        if not decl: continue
        m = re.match(r"\s*([A-Za-z][A-Za-z0-9_]*(?:\s*,\s*[A-Za-z][A-Za-z0-9_]*)*)\s*:\s*(.*)$", decl, re.S)
        if not m: raise SystemExit(f"mqvhdl: cannot parse {what} declaration: {decl!r}")
        rest, default = split_default(m.group(2))
        mode = "in"
        if what == "port":
            mm = re.match(r"^(inout|in|out|buffer|linkage)\s+(.+)$", rest, re.I | re.S)
            if mm: mode, rest = mm.group(1).lower(), mm.group(2).strip()
        for name in [x.strip() for x in m.group(1).split(",")]:
            check_ident(name, what + " name")
            found.append({"name": name, "mode": mode, "type": rest, "default": default})
    return found

def find_entity(name, roots):
    check_ident(name, "entity name")
    pat = re.compile(r"\bentity\s+" + re.escape(name) + r"\s+is\b", re.I)
    for root in roots:
        root = Path(root)
        if not root.exists(): continue
        paths = sorted([*root.rglob("*.vhd"), *root.rglob("*.vhdl")]) if root.is_dir() else [root]
        for path in paths:
            if any(x in {".git", "build", ".mqvhdl_modules"} for x in path.parts): continue
            text = uncomment(path.read_text(encoding="utf-8", errors="replace"))
            m = pat.search(text)
            if m:
                rest = text[m.end():]
                return path, parse_declarations(balanced_clause(rest, "generic"), "generic"), parse_declarations(balanced_clause(rest, "port"), "port")
    raise SystemExit(f"mqvhdl: entity '{name}' not found in {', '.join(map(str, roots))}")

def extract_context(path, unit_name):
    source = uncomment(Path(path).read_text(encoding="utf-8", errors="replace"))
    match = re.search(r"\bentity\s+" + re.escape(unit_name) + r"\s+is\b", source, re.I)
    prefix = source[:match.start()] if match else ""
    clauses = []
    pending = []
    for line in reversed(prefix.splitlines()):
        stripped = line.strip()
        if not stripped:
            if pending:
                pending.insert(0, "")
            continue
        if re.match(r"^(?:entity|architecture|package|configuration|end)\b", stripped, re.I):
            break
        if re.match(r"^context\s+.+\s+is\b", stripped, re.I):
            break
        pending.insert(0, stripped)
        candidate = " ".join(part for part in pending if part)
        if re.match(r"^(?:library|use|context)\s+", candidate, re.I) and candidate.rstrip().endswith(";"):
            clauses.append(candidate)
            pending = []
            continue
        if not re.match(r"^(?:library|use|context)\s+", candidate, re.I):
            continue
    clauses.reverse()
    result = []
    seen = set()
    for clause in clauses + ["library ieee;", "use ieee.std_logic_1164.all;"]:
        clause = re.sub(r"\s+", " ", clause.strip())
        clause = re.sub(r"\s*\.\s*", ".", clause)
        clause = re.sub(r"\s*;\s*", ";", clause)
        key = clause.lower()
        if key not in seen:
            result.append(clause)
            seen.add(key)
    return result

def default_expr(typ, declared=""):
    if declared: return declared
    t = typ.lower().strip()
    if re.search(r"\b(std_logic|std_ulogic|bit)\b", t) and "vector" not in t: return "'0'"
    if any(x in t for x in ("std_logic_vector", "std_ulogic_vector", "bit_vector", "unsigned", "signed")): return "(others => '0')"
    if re.search(r"\bboolean\b", t): return "false"
    if re.search(r"\bpositive\b", t): return "1"
    if re.search(r"\b(natural|integer)\b", t): return "0"
    if re.search(r"\breal\b", t): return "0.0"
    return ""

def generic_expr(typ):
    t = typ.lower().strip()
    if re.search(r"\bpositive\b", t): return "1"
    if re.search(r"\b(natural|integer)\b", t): return "0"
    if re.search(r"\bboolean\b", t): return "false"
    if re.search(r"\b(std_logic|std_ulogic|bit)\b", t) and "vector" not in t: return "'0'"
    if any(x in t for x in ("std_logic_vector", "std_ulogic_vector", "bit_vector", "unsigned", "signed")):
        if "(" in t and ")" in t: return "(others => '0')"
        return None
    if re.search(r"\breal\b", t): return "0.0"
    return None

def half_period(period):
    m = re.fullmatch(r"\s*(\d+(?:\.\d+)?)\s*(fs|ps|ns|us|ms|sec|min|hr)\s*", period, re.I)
    if not m: raise SystemExit("mqvhdl: --clock-period must be a VHDL time such as 10ns, 20 ns, or 1us")
    value, unit = float(m.group(1)), m.group(2).lower()
    if value <= 0: raise SystemExit("mqvhdl: clock period must be positive")
    seconds = value * {"fs":1e-15,"ps":1e-12,"ns":1e-9,"us":1e-6,"ms":1e-3,"sec":1,"min":60,"hr":3600}[unit] / 2
    for u, scale in (("hr",3600),("min",60),("sec",1),("ms",1e-3),("us",1e-6),("ns",1e-9),("ps",1e-12),("fs",1e-15)):
        n = seconds / scale
        if n >= 1 and abs(n-round(n)) < 1e-8: return f"{int(round(n))} {u}"
    return f"{seconds/1e-15:g} fs"

def double_period(period):
    m = re.fullmatch(r"\s*(\d+(?:\.\d+)?)\s*(fs|ps|ns|us|ms|sec|min|hr)\s*", period, re.I)
    val, unit = float(m.group(1)), m.group(2).lower()
    return f"{val*2:g} {unit}"

def parse_port_spec(spec):
    bits = spec.split(":", 3)
    if len(bits) < 3: raise SystemExit("mqvhdl: --port must be name:mode:type[:default]")
    name, mode, typ = bits[:3]; default = bits[3] if len(bits) == 4 else ""
    check_ident(name, "port name")
    if mode.lower() not in {"in", "out", "inout", "buffer", "linkage"}: raise SystemExit(f"mqvhdl: invalid port mode: {mode}")
    if not typ.strip(): raise SystemExit("mqvhdl: port type cannot be empty")
    return {"name":name, "mode":mode.lower(), "type":typ.strip(), "default":default.strip()}

def parse_generic_spec(spec):
    bits = spec.split(":", 2)
    if len(bits) < 2: raise SystemExit("mqvhdl: entity --generic must be name:type[:default]")
    name, typ = bits[:2]; default = bits[2] if len(bits) == 3 else ""
    check_ident(name, "generic name")
    if not typ.strip(): raise SystemExit("mqvhdl: generic type cannot be empty")
    return {"name":name, "type":typ.strip(), "default":default.strip()}

def main():
    ap = argparse.ArgumentParser(prog="mqvhdl generate")
    ap.add_argument("target", nargs="?")
    ap.add_argument("--name")
    ap.add_argument("--dir")
    ap.add_argument("--file")
    ap.add_argument("--append", action="store_true")
    ap.add_argument("--force", action="store_true")
    ap.add_argument("--port", "--ports", action="append", default=[],
                    help="Port specification(s): name:mode:type[:default];... (repeatable)")
    ap.add_argument("--generic", action="append", default=[])
    ap.add_argument("--use", action="append", default=[])
    ap.add_argument("--duration", default="1us")
    ap.add_argument("--clock-period", default="10ns")
    ap.add_argument("--no-clock", action="store_true")
    args = ap.parse_args(argv)
    if not args.target: ap.error("a target name is required")

    if kind == "entity":
        name = args.target; check_ident(name, "entity name")
        port_specs = [part.strip() for group in args.port for part in group.split(";") if part.strip()]
        ports = [parse_port_spec(x) for x in port_specs]
        entity_generics = [parse_generic_spec(x) for x in args.generic]
        for label, declarations in (("port", ports), ("generic", entity_generics)):
            names = [item["name"].lower() for item in declarations]
            if len(names) != len(set(names)):
                raise SystemExit(f"mqvhdl: duplicate {label} name in generated entity")
        lines = ["library ieee;", "use ieee.std_logic_1164.all;"]
        if any(re.search(r"\b(unsigned|signed)\b", x["type"], re.I) for x in ports + entity_generics):
            lines.append("use ieee.numeric_std.all;")
        for clause in args.use:
            clause = clause.strip().rstrip(";")
            if not clause: raise SystemExit("mqvhdl: --use clause cannot be empty")
            if not re.match(r"^(library|use|context)\s+", clause, re.I): clause = "use " + clause
            if not clause.endswith(";"): clause += ";"
            if clause.lower() not in {x.lower() for x in lines}: lines.append(clause)
        lines += ["", f"entity {name} is"]
        if entity_generics:
            lines.append("  generic (")
            for i, x in enumerate(entity_generics):
                default = f" := {x['default']}" if x["default"] else ""
                lines.append(f"    {x['name']} : {x['type']}{default}{';' if i < len(entity_generics)-1 else ''}")
            lines.append("  );")
        if ports:
            lines.append("  port (")
            for i, x in enumerate(ports):
                default = f" := {x['default']}" if x["default"] else ""
                lines.append(f"    {x['name']} : {x['mode']} {x['type']}{default}{';' if i < len(ports)-1 else ''}")
            lines.append("  );")
        lines += [f"end entity {name};", ""]
        write_new(Path(args.dir or source_dir) / f"{name}.vhd", "\n".join(lines), args.force)
        print(f"  Next: mqvhdl generate architecture {name} --name rtl")
        return

    if kind == "architecture":
        entity, arch = args.target, args.name or "rtl"; check_ident(arch, "architecture name")
        entity_file, _, _ = find_entity(entity, [args.file] if args.file else [source_dir])
        context = "\n".join(extract_context(entity_file, entity))
        arch_unit = f"""architecture {arch} of {entity} is
  -- mqvhdl:declarations-begin
  -- Add signals, constants and types above this marker.
  -- mqvhdl:declarations-end
begin
  -- mqvhdl:concurrent-begin
  -- Add instances, processes and concurrent assignments above this marker.
  -- mqvhdl:concurrent-end
end architecture {arch};
"""
        if args.append:
            original = entity_file.read_text(encoding="utf-8")
            if re.search(r"\barchitecture\s+"+re.escape(arch)+r"\s+of\s+"+re.escape(entity)+r"\s+is\b", uncomment(original), re.I):
                raise SystemExit(f"mqvhdl: architecture {arch} of {entity} already exists")
            entity_file.write_text(original.rstrip()+"\n\n"+context+"\n\n"+arch_unit, encoding="utf-8")
            print(f"✓ Appended architecture {arch} to {entity_file}")
        else:
            out = Path(args.dir or source_dir) / f"{entity}_{arch}.vhd"
            if args.file and not args.dir: out = entity_file.with_name(f"{entity}_{arch}.vhd")
            write_new(out, context+"\n\n"+arch_unit, args.force)
        return

    if kind in ("tb", "testbench"):
        entity = args.target
        entity_file, generics, ports = find_entity(entity, [args.file] if args.file else [source_dir])
        tb_name = args.name or f"{entity}_tb"; check_ident(tb_name, "testbench name")
        clock_half = half_period(args.clock_period)
        duration_re = r"\s*\d+(?:\.\d+)?\s*(?:fs|ps|ns|us|ms|sec|min|hr)\s*"
        if not re.fullmatch(duration_re, args.duration, re.I): raise SystemExit("mqvhdl: --duration must be a VHDL time such as 1us or 500ns")
        duration = re.sub(r"\s+", "", args.duration)
        generic_overrides = {}
        for item in args.generic:
            if "=" not in item: raise SystemExit("mqvhdl: --generic must be NAME=VALUE")
            k,v = item.split("=",1); generic_overrides[k.lower()] = v
        generic_map=[]
        tb_generic_decls=[]
        for g in generics:
            key=g["name"].lower()
            if key in generic_overrides:
                value=generic_overrides.pop(key)
            elif g["default"]:
                value=g["default"]
            else:
                value=generic_expr(g["type"])
                if value is None: raise SystemExit(f"mqvhdl: cannot infer generic {g['name']} ({g['type']}); pass --generic {g['name']}=VALUE")
            tb_generic_decls.append(f"    {g['name']} : {g['type']} := {value}")
            generic_map.append((g["name"],g["name"]))
        if generic_overrides: raise SystemExit("mqvhdl: unknown generic(s): "+", ".join(generic_overrides))

        signal_decls=[]; maps=[]; clocks=[]; reset_drivers=[]; stimulus=[]; todo=[]
        clock_names={"clk","clock","clk_i","clock_i","i_clk","sys_clk","ref_clk","clock_in"}
        reset_names={"rst","reset","rst_n","reset_n","rstn","resetn","reset_b","rst_b"}
        for port in ports:
            n, sig, typ, mode = port["name"], "s_"+port["name"], port["type"], port["mode"]
            t=typ.lower().strip()
            scalar=bool(re.search(r"\b(std_logic|std_ulogic|bit)\b",t)) and "vector" not in t
            is_clock=mode in {"in","buffer"} and scalar and (n.lower() in clock_names or n.lower().endswith("_clk"))
            is_reset=mode in {"in","buffer"} and scalar and n.lower() in reset_names
            if any(x in t for x in ("std_logic_vector", "std_ulogic_vector", "bit_vector", "unsigned", "signed")) and not ("(" in t and ")" in t):
                raise SystemExit(f"mqvhdl: port {n} has an unconstrained array type ({typ}). Add a range to the DUT port subtype before generating a testbench.")
            init=default_expr(typ,port["default"])
            if is_clock: init="'0'"
            if is_reset: init="'0'" if n.lower().endswith(("_n","n","_b")) else "'1'"
            signal_decls.append(f"  signal {sig} : {typ}{' := '+init if init else ''};")
            maps.append((n,sig))
            if is_clock:
                if not args.no_clock:
                    clocks.append(f"  {sig} <= not {sig} after {clock_half};")
            elif is_reset:
                inactive="'1'" if init=="'0'" else "'0'"
                reset_drivers.append((sig,inactive))
            elif mode=="in":
                pair=None
                if scalar: pair=("'0'","'1'")
                elif any(x in t for x in ("std_logic_vector","std_ulogic_vector","bit_vector","unsigned","signed")): pair=("(others => '0')","(others => '1')")
                elif re.search(r"\bboolean\b",t): pair=("false","true")
                elif re.search(r"\bpositive\b",t): pair=("1","2")
                elif re.search(r"\b(natural|integer)\b",t): pair=("0","1")
                elif re.search(r"\breal\b",t): pair=("0.0","1.0")
                if pair: stimulus.append((sig,*pair))
                else: todo.append(f"    -- TODO: drive {n} ({typ}) with a valid value.")

        lines=["-- Generated by mqvhdl 0.5.0. Edit to add directed tests and assertions.",f"-- mqvhdl:stop-time={duration}"]+extract_context(entity_file, entity)
        if any(any(x in p["type"].lower() for x in ("unsigned","signed")) for p in ports) and "use ieee.numeric_std.all;" not in {x.lower() for x in lines}:
            lines.append("use ieee.numeric_std.all;")
        lines += ["",f"entity {tb_name} is"]
        if tb_generic_decls:
            lines.append("  generic (")
            for i,gdecl in enumerate(tb_generic_decls): lines.append(gdecl+(';' if i<len(tb_generic_decls)-1 else ''))
            lines.append("  );")
        lines += [f"end entity {tb_name};","",f"architecture sim of {tb_name} is"]
        lines += signal_decls or ["  -- DUT has no ports."]
        lines += ["begin"]
        if not generic_map and not maps:
            lines.append(f"  dut_i : entity work.{entity};")
        else:
            lines.append(f"  dut_i : entity work.{entity}")
            if generic_map:
                lines.append("    generic map (")
                for i,(n,v) in enumerate(generic_map): lines.append(f"      {n} => {v}{',' if i<len(generic_map)-1 else ''}")
                lines.append("    )")
            if maps:
                lines.append("    port map (")
                for i,(n,sig) in enumerate(maps): lines.append(f"      {n} => {sig}{',' if i<len(maps)-1 else ''}")
                lines.append("    );")
            else:
                lines[-1] += ";"
        lines.append("")
        lines += clocks
        if clocks: lines.append("")
        if reset_drivers:
            lines += ["  reset_driver : process","  begin",f"    wait for {double_period(args.clock_period)};"]
            lines += [f"    {sig} <= {inactive};" for sig,inactive in reset_drivers]
            lines += ["    wait;","  end process;",""]
        if stimulus or todo:
            lines += ["  stimulus : process","  begin"]+todo+["    wait for 20 ns;"]
            lines += [f"    {sig} <= {hi};" for sig,lo,hi in stimulus]
            lines += ["    wait for 20 ns;"]+[f"    {sig} <= {lo};" for sig,lo,hi in stimulus]
            lines += ["    -- TODO: add directed test vectors and expected-output assertions.","    wait;","  end process;",""]
        lines += ["  -- mqvhdl passes the duration above to GHDL as --stop-time.","end architecture sim;",""]
        write_new(Path(args.dir or tb_dir)/f"{tb_name}.vhd","\n".join(lines),args.force)
        print(f"  DUT        : {entity} ({entity_file})")
        print(f"  Ports      : {len(ports)}")
        print(f"  Generics   : {len(generics)}")
        print(f"  Clock      : {'disabled' if args.no_clock else args.clock_period+' (auto-detected clock ports)'}")
        print(f"  Stop time  : {args.duration}")
        print("  Note       : this is a stimulus scaffold, not a self-checking verification bench.")
        return

    if kind == "package":
        name=args.target; check_ident(name,"package name")
        content=f"""library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

package {name} is
  -- TODO: shared types, constants and subprogram declarations.
end package {name};

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

package body {name} is
  -- TODO: implement declared subprograms here.
end package body {name};
"""
        write_new(Path(args.dir or source_dir)/f"{name}.vhd",content,args.force)
        return
    raise SystemExit(f"mqvhdl: unsupported generator: {kind}")

try: main()
except BrokenPipeError: raise SystemExit(1)
PY
}

generate_project() {
  local kind="${1:-}"
  if [[ -z "$kind" || "$kind" == "--help" || "$kind" == "-h" ]]; then show_generate_help; return 0; fi
  shift
  if [[ "${1:-}" == -h || "${1:-}" == --help ]]; then show_generate_help; return 0; fi
  case "$kind" in
    entity|architecture|tb|testbench|package) run_codegen "$kind" "$@" ;;
    *) error "Unknown generator: $kind"; hint "Run 'mqvhdl generate --help'."; exit 1 ;;
  esac
}

add_to_design() {
  local kind="${1:-}"
  if [[ -z "$kind" || "$kind" == "--help" || "$kind" == "-h" ]]; then show_add_help; return 0; fi
  shift
  if [[ "${1:-}" == -h || "${1:-}" == --help ]]; then show_add_help; return 0; fi
  require_project
  load_config
  require_command python3
  python3 - "$kind" "$@" <<'PY'
import argparse, re, sys
from pathlib import Path
kind=sys.argv[1]
ap=argparse.ArgumentParser(prog="mqvhdl add")
ap.add_argument("file")
ap.add_argument("value",nargs="?")
ap.add_argument("--name",default="custom")
ap.add_argument("--sensitivity",default="")
a=ap.parse_args(sys.argv[2:])
p=Path(a.file)
if not p.is_file(): raise SystemExit(f"mqvhdl: file not found: {p}")
t=p.read_text(encoding="utf-8")
if kind=="signal":
    if not a.value: raise SystemExit("mqvhdl: add signal requires a declaration")
    marker="  -- mqvhdl:declarations-end"
    declaration=a.value.strip().rstrip(";")
    if not re.match(r"^(signal|constant|shared\s+variable)\b",declaration,re.I):
        declaration="signal "+declaration
    snippet="  "+declaration+";\n"
    if re.search(r"\b(unsigned|signed)\b",declaration,re.I) and "use ieee.numeric_std.all;" not in t.lower():
        arch_match=re.search(r"(?im)^architecture\b",t)
        if arch_match: t=t[:arch_match.start()] + "use ieee.numeric_std.all;\n" + t[arch_match.start():]
elif kind=="process":
    if not re.fullmatch(r"[A-Za-z][A-Za-z0-9_]*",a.name): raise SystemExit("mqvhdl: invalid process name")
    marker="  -- mqvhdl:concurrent-end"; label=a.name+"_proc"
    if a.sensitivity.strip():
        snippet=f"  {label}: process({a.sensitivity.strip()})\n  begin\n    -- TODO: implement {a.name}.\n  end process {label};\n"
    else:
        snippet=f"  {label}: process\n  begin\n    -- TODO: implement {a.name}; add wait statements to avoid a zero-time loop.\n    wait;\n  end process {label};\n"
else: raise SystemExit("mqvhdl: add supports 'signal' and 'process'")
if marker not in t: raise SystemExit(f"mqvhdl: {p} is not a mqvhdl-managed architecture (missing {marker})")
if kind=="process" and re.search(r"\b"+re.escape(label)+r"\s*:\s*process\b",t,re.I): raise SystemExit(f"mqvhdl: process {label} already exists")
t=t.replace(marker,snippet+marker,1); p.write_text(t,encoding="utf-8")
print(f"✓ Added {kind} to {p}")
PY
}

regress_project() {
  local selected="" format="" stop_time="" assert_level="" no_wave=false keep_going=true
  while [[ $# -gt 0 ]]; do
    case "$1" in
      -t|--tb) [[ -n "${2:-}" ]] || { error "Missing entity for --tb"; exit 1; }; selected="$2"; shift 2 ;;
      --format) [[ -n "${2:-}" ]] || { error "Missing format"; exit 1; }; format="$2"; shift 2 ;;
      --stop-time) [[ -n "${2:-}" ]] || { error "Missing stop time"; exit 1; }; stop_time="$2"; shift 2 ;;
      --assert-level) [[ -n "${2:-}" ]] || { error "Missing assertion level"; exit 1; }; assert_level="$2"; shift 2 ;;
      --no-wave) no_wave=true; shift ;;
      --fail-fast) keep_going=false; shift ;;
      -h|--help) show_test_help; exit 0 ;;
      *) error "Unknown test option: $1"; exit 1 ;;
    esac
  done
  require_project
  load_config
  scan_project
  collect_tb_entities
  if (( ${#TB_ENTITIES[@]} == 0 )); then error "No testbench entities found in $TESTBENCH_DIR/"; exit 1; fi
  local -a targets=()
  if [[ -n "$selected" ]]; then
    local found=false tb
    for tb in "${TB_ENTITIES[@]}"; do [[ "${tb,,}" == "${selected,,}" ]] && { targets+=("$tb"); found=true; }; done
    [[ "$found" == true ]] || { error "Testbench not found: $selected"; exit 1; }
  else targets=("${TB_ENTITIES[@]}"); fi

  mkdir -p "$BUILD_LOG" "$BUILD_REGRESSION"
  local report="$BUILD_REGRESSION/last.tsv" start_ns end_ns elapsed tb log code=0 passed=0 failed=0
  start_ns="$(now_ns)"
  printf 'status\ttestbench\tlog\twaveform\n' > "$report"
  header "mqvhdl regression"
  info "Testbenches   : ${#targets[@]}"
  info "Waveform      : $([[ "$no_wave" == true ]] && printf disabled || printf '%s' "${format:-$WAVE_FORMAT}")"
  echo
  for tb in "${targets[@]}"; do
    log="$BUILD_LOG/${tb}.log"
    local -a args=(run --tb "$tb" --no-open)
    [[ -z "$format" ]] || args+=(--format "$format")
    [[ -z "$stop_time" ]] || args+=(--stop-time "$stop_time")
    [[ -z "$assert_level" ]] || args+=(--assert-level "$assert_level")
    [[ "$no_wave" == false ]] || args+=(--no-wave)
    printf '  %s▶%s %-28s ' "$CYAN" "$RESET" "$tb"
    if "${SCRIPT_PATH}" "${args[@]}" > "$log" 2>&1; then
      passed=$((passed+1)); printf '%sPASS%s\n' "$GREEN" "$RESET"
      printf 'PASS\t%s\t%s\t%s\n' "$tb" "$log" "$([[ "$no_wave" == true ]] && printf '-' || printf '%s/%s.%s' "$BUILD_WAVE" "$tb" "${format:-$WAVE_FORMAT}")" >> "$report"
    else
      code=$?; failed=$((failed+1)); printf '%sFAIL%s\n' "$RED" "$RESET"
      printf 'FAIL\t%s\t%s\t%s\n' "$tb" "$log" "-" >> "$report"
      sed 's/^/    /' "$log" >&2
      [[ "$keep_going" == true ]] || break
    fi
  done
  end_ns="$(now_ns)"; elapsed="$(fmt_duration "$((end_ns-start_ns))")"
  echo
  header "regression summary"
  success "Passed: $passed"
  (( failed == 0 )) || error "Failed: $failed"
  info "Total:   ${#targets[@]}"
  info "Time:    $elapsed"
  info "Report:  $report"
  info "Logs:    $BUILD_LOG/"
  (( failed == 0 ))
}


# ─────────────────────────────────────────────
