#!/usr/bin/env bash
#
# specular-install-part3.sh - Specular 1.6.0 installer, part 3 of 4
#
# Source  : https://github.com/specular-org/Specular
# Commit  : 6137913d50cf54e7f6a878804fd4130bed197e68
# License : see the LICENSE file written by part 1 (upstream license)
#
# This part contains: src/  (from src/specular/context_control.py to src/specular/schedulerlib.py)
#
# This is a plain-text shell archive. Every source file is stored below
# VERBATIM as readable text inside a here-document. Nothing is encoded,
# compressed or downloaded.
#
# Run all four parts with the same --prefix, in order 1, 2, 3, 4:
#   bash specular-install-part1.sh --prefix DIR
#   bash specular-install-part2.sh --prefix DIR
#   bash specular-install-part3.sh --prefix DIR
#   bash specular-install-part4.sh --prefix DIR
# Part 4 also runs the final checks and prints the next steps.
# Default DIR is $HOME/Specular. Part 1 refuses a non-empty DIR unless
# --force is given.
#
set -euo pipefail

PART=3
PREFIX="${HOME}/Specular"
FORCE=0

usage() {
  sed -n '2,23p' "$0" | sed 's/^# \{0,1\}//'
}

die() {
  echo "error: $*" >&2
  exit 1
}

while [ $# -gt 0 ]; do
  case "$1" in
    --prefix)
      [ $# -ge 2 ] || die "--prefix needs a directory"
      PREFIX="$2"
      shift 2
      ;;
    --prefix=*)
      PREFIX="${1#--prefix=}"
      shift
      ;;
    --force)
      FORCE=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      die "unknown option: $1 (try --help)"
      ;;
  esac
done

if [ "$PART" -eq 1 ]; then
  if [ -e "$PREFIX" ] && [ -n "$(ls -A "$PREFIX" 2>/dev/null)" ] && [ "$FORCE" -ne 1 ]; then
    die "$PREFIX exists and is not empty (use --force to unpack over it)"
  fi
else
  [ -f "$PREFIX/.specular-install/part1.ok" ] || die "run specular-install-part1.sh with the same --prefix first"
fi

# A here-document always ends with a newline; a few upstream files do not,
# so that one byte is removed again after writing them.
strip_final_newline() {
  printf '%s' "$(cat "$1")" > "$1.tmp"
  mv "$1.tmp" "$1"
}

mkdir -p "$PREFIX/.specular-install"
cd "$PREFIX"
MANIFEST="$PREFIX/.specular-install/part$PART.sha256"
echo "Unpacking Specular part $PART of 4 into $PREFIX ..."

# --- directories ---
mkdir -p 'src/specular'
mkdir -p 'src/specular/prompts'
mkdir -p 'src/specular/prompts/confirmation'
mkdir -p 'src/specular/prompts/optional'
mkdir -p 'src/specular/prompts/policy'
mkdir -p 'src/specular/prompts/single-session'

# --- files (verbatim upstream content) ---
cat > 'src/specular/context_control.py' <<'__SPECULAR_FILE_END__'
"""CI-scoped requests for compaction and one-shot bug confirmation."""

from __future__ import annotations

import json
import os
import secrets
from pathlib import Path
from typing import Any

REQUEST_ENV = "SPECULAR_CONTEXT_REQUEST"
TOKEN_ENV = "SPECULAR_CONTEXT_TOKEN"
PYTHON_ENV = "SPECULAR_CONTEXT_PYTHON"
MCP_ENV = "SPECULAR_CONTEXT_MCP_CONFIG"
YIELD_PREFIX = "SPECULAR_CONTEXT_YIELD"
TOOL_NAME = "request_context_compaction"
CONFIRMATION_REQUEST = ".context-control/confirmation.json"
# Phase keys whose launcher runs one native conversation through context_runner
# (agent-requested compaction and the confirmation yield). ``incremental`` is the
# CI update workflow; ``main`` is the main session of single-session orchestration.
CONTEXT_CONTROL_PHASES = frozenset({"incremental", "main"})
REPAIR_SNAPSHOT = "spec/.repair-phase3-snapshot.json"
CONFIRMATION_YIELD_RC = 73
CONFIRMATION_TOOL = "request_bug_confirmation"
CONFIRMATION_DESCRIPTION = (
    "Submit the current MC findings and code-review Scenarios to Specular's parallel confirmation workflow. "
    "First save the current modeling brief and spec/bug-report.md (and spec/findings.json when present), "
    "and reuse applicable persistent findings. Follow the returned yield instructions; this is not CI completion."
)
TOOL_DESCRIPTION = (
    "Request native context compaction after saving and reviewing a Markdown handoff. "
    "Use between completed work batches, after collecting outstanding tool results. "
    "The request is not CI completion. Follow the returned continuation instructions."
)


def write_json(path: Path, value: Any) -> None:
    temporary = path.with_name(f".{path.name}.{secrets.token_hex(8)}.tmp")
    try:
        with temporary.open("x", encoding="utf-8") as stream:
            json.dump(value, stream, ensure_ascii=False, indent=2)
            stream.write("\n")
        temporary.replace(path)
    finally:
        temporary.unlink(missing_ok=True)


def _unconsumed_repairs(root: Path) -> list[str]:
    """Repair requests a single-session main session was resumed to handle but has not consumed."""
    try:
        snapshot = json.loads((root / REPAIR_SNAPSHOT).read_text())
    except FileNotFoundError:
        return []
    except (OSError, ValueError):
        return ["the repair snapshot is unreadable"]
    requests = snapshot.get("requests") if isinstance(snapshot, dict) else None
    if not isinstance(requests, dict):
        return ["the repair snapshot is invalid"]
    pending: list[str] = []
    for filename in sorted(requests):
        status = ""
        try:
            lines = (root / "spec/repair-requests" / filename).read_text(errors="replace").splitlines()
        except OSError:
            lines = []
        for line in lines[:25]:
            if line.startswith("status:"):
                status = "".join(line[len("status:") :].split())
                break
        if status != "CONSUMED":
            pending.append(f"{Path(filename).stem}={status or '<missing>'}")
    return pending


def _output_problems(root: Path) -> str | None:
    """The main session's required-output problems, checked before it yields.

    The controller repeats the check authoritatively at the handoff. This
    precheck only saves a yield-and-resume cycle, so it never blocks on its own
    limitations: SANY that cannot run here, or any unexpected error, skips it.
    """
    try:
        from specular import output_contract

        strict = output_contract.strict()
        problems = output_contract.handoff_problems(root, strict=strict, sany_optional=True)
    except Exception:  # noqa: BLE001 - the controller decides instead
        return None
    return output_contract.rejection(problems, strict=strict) if problems else None


def _request(action: str, handoff_path: str | None = None) -> dict[str, str]:
    raw = os.environ.get(REQUEST_ENV)
    token = os.environ.get(TOKEN_ENV)
    work = os.environ.get("SPECULAR_WORK_DIR")
    phase = os.environ.get("SPECULAR_PHASE")
    if phase not in CONTEXT_CONTROL_PHASES or not raw or not token or not work:
        raise ValueError(
            "Workflow requests are available only inside an incremental CI run or a single-session Specular main session."
        )
    root = Path(work).resolve()
    document: dict[str, str] = {"token": token}
    if handoff_path is not None:
        path = Path(handoff_path)
        path = (path if path.is_absolute() else root / path).resolve()
        if not path.is_relative_to(root) or not path.is_file() or path.stat().st_size == 0:
            raise ValueError("Save a nonempty handoff file inside the CI working directory first.")
        document["handoff_path"] = str(path)
    if action == "confirm":
        for relative in ("modeling-brief.md", "spec/bug-report.md"):
            if not (root / relative).is_file():
                raise ValueError(f"Save {relative} before requesting confirmation.")
        if phase == "main":
            unconsumed = _unconsumed_repairs(root)
            if unconsumed:
                raise ValueError(
                    "Finish the repair round before requesting confirmation: mark each repaired request "
                    f"CONSUMED after its full revalidation ({', '.join(unconsumed)})."
                )
            problems = _output_problems(root)
            if problems is not None:
                raise ValueError(
                    f"Confirmation was not requested. {problems}\n\n"
                    "Fix these in this turn, then request confirmation again."
                )
        document["action"] = action
    request = Path(raw)
    if not request.parent.is_dir():
        raise ValueError("The CI context controller is no longer available.")
    write_json(request, document)
    yield_instruction = f"end this turn with exactly: {YIELD_PREFIX} {token}"
    if os.environ.get("SPECULAR_CONTEXT_AGENT") == "copilot-cli":
        yield_instruction = (
            f"call the native task_complete tool with summary exactly '{YIELD_PREFIX} {token}'. "
            "This completes only this internal invocation so autopilot stops; the controller will resume the CI task."
        )
    if action != "confirm":
        lead = "The controller will compact this same conversation after you yield. "
    elif phase == "main":
        lead = (
            "The controller will confirm the findings in separate clean contexts and resumes this same "
            "conversation only if repair work is needed. "
        )
    else:
        lead = "The controller will run confirmation, then resume this same conversation. "
    final = "confirmation or final reports" if phase == "main" else "final CI reports"
    return {
        "status": "requested",
        "instruction": (
            lead + f"Do not write {final} or claim completion. Once outstanding tool results "
            f"are collected, {yield_instruction}"
        ),
    }


def request_compaction(handoff_path: str) -> dict[str, str]:
    """Bind a compaction request to this invocation."""
    return _request("compact", handoff_path)


def request_confirmation() -> dict[str, str]:
    """Yield to the existing one-shot confirmation dispatcher."""
    return _request("confirm")


def mcp_config(python: Path, server: Path, env: dict[str, str]) -> dict[str, Any]:
    return {
        "mcpServers": {
            "specular_context": {
                "command": str(python),
                "args": [str(server)],
                "env": {
                    key: env[key]
                    for key in (
                        REQUEST_ENV,
                        TOKEN_ENV,
                        "SPECULAR_WORK_DIR",
                        "SPECULAR_PHASE",
                        "SPECULAR_CONTEXT_AGENT",
                        # The main session's precheck applies the run's output contract.
                        *(("SPECULAR_STRICT_OUTPUTS",) if env.get("SPECULAR_PHASE") == "main" else ()),
                    )
                    if key in env
                },
            }
        }
    }
__SPECULAR_FILE_END__
cat > 'src/specular/context_runner.py' <<'__SPECULAR_FILE_END__'
"""Continue one native conversation across compactions and confirmation handoffs.

Used by the incremental CI workflow and by the single-session main session.
"""

from __future__ import annotations

import json
import os
import secrets
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path
from typing import Any

if __package__ in (None, ""):
    sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

from specular import stop_gate
from specular.adapters.utils.claude_usage import invocation_usage
from specular.adapters.utils.usage import UsageTotals, accumulate_usage
from specular.context_control import (
    CONFIRMATION_REQUEST,
    CONFIRMATION_YIELD_RC,
    CONTEXT_CONTROL_PHASES,
    MCP_ENV,
    PYTHON_ENV,
    REQUEST_ENV,
    TOKEN_ENV,
    YIELD_PREFIX,
    mcp_config,
    write_json,
)
from specular.resource_summary import UsageRecord, _claude_usage, _normalized_usage, _parse_usage_file
from specular.resumelib import inherited_run_lock_fds
from specular.rules import with_rules

ROOT = Path(__file__).resolve().parents[2]


def tool_environment(
    directory: Path, work: Path, python: Path, agent: str = "", *, mcp_available: bool = True
) -> dict[str, str]:
    env = os.environ.copy()
    env.update(
        {
            REQUEST_ENV: str(directory / "request.json"),
            TOKEN_ENV: secrets.token_hex(16),
            PYTHON_ENV: str(python),
            "SPECULAR_WORK_DIR": str(work),
            "SPECULAR_CONTEXT_AGENT": agent,
        }
    )
    if not mcp_available:
        return env  # The stdlib request.py bridge still supports confirmation.
    # Native MCP servers may be launched with a restricted inherited environment.
    config = mcp_config(python, ROOT / "tools/context_control/mcp_server.py", env)
    if env.get("SPECULAR_TLC_TOOL_CONFIG"):
        tlc_config = (
            json.loads(env["SPECULAR_TLC_TOOL_JSON"])
            if agent == "copilot-cli"
            else json.loads(Path(env["SPECULAR_TLC_TOOL_CONFIG"]).read_text())
        )
        config["mcpServers"].update(tlc_config["mcpServers"])
    write_json(directory / "mcp.json", config)
    env[MCP_ENV] = str(directory / "mcp.json")
    env["SPECULAR_CONTEXT_MCP_JSON"] = json.dumps(config)
    entry = config["mcpServers"]["specular_context"]
    values = ", ".join(json.dumps(k) + "=" + json.dumps(v) for k, v in entry["env"].items())
    env["SPECULAR_CONTEXT_CODEX_CONFIG"] = (
        "{command=" + json.dumps(entry["command"]) + ",args=" + json.dumps(entry["args"]) + ",env={" + values + "}}"
    )
    return env


def compaction_usage(agent: str, receipt: dict[str, Any]) -> UsageRecord | None:
    if agent == "claude-code" and isinstance(receipt.get("usage_payload"), dict):
        # The helper resumes the session, so its result carries the session's
        # running totals; record only what the compaction itself added.
        payload = receipt["usage_payload"]
        restored = receipt.get("restored_usage")
        usage = invocation_usage([payload], resumed=True, restored=restored if isinstance(restored, dict) else None)
        return _claude_usage({"session_id": payload.get("session_id"), **usage})
    totals = UsageTotals()
    if agent == "pi" and isinstance(receipt.get("pi_usage"), dict):
        accumulate_usage(
            "pi", {"type": "message_end", "message": {"role": "assistant", "usage": receipt["pi_usage"]}}, totals
        )
    elif agent == "opencode" and isinstance(receipt.get("opencode_usage"), list):
        for info in receipt["opencode_usage"]:
            accumulate_usage("opencode", {"type": "step_finish", "part": info}, totals)
    else:
        return None
    return _normalized_usage(totals.as_payload(agent), dict(totals.as_usage()))


def publish_usage(path: Path, agent: str, session_id: str | None, records: list[UsageRecord | None]) -> None:
    observed = [record for record in records if record is not None]
    if not observed:
        return
    complete = all(record is not None and record.complete for record in records)
    cost_known = all(record is not None and record.cost_usd is not None for record in records)
    tokens_known = all(record is not None and record.total_tokens is not None for record in records)
    write_json(
        path,
        {
            "agent": agent,
            "session_id": session_id,
            "total_cost_usd": sum(r.cost_usd or 0 for r in observed) if cost_known else None,
            "usage": {
                "total_tokens": sum(r.total_tokens or 0 for r in observed) if tokens_known else None,
                "cached_input_tokens": sum(r.cached_input_tokens or 0 for r in observed) if tokens_known else None,
            },
            "usage_complete": complete,
            "observed_cost_usd": sum(r.cost_usd or 0 for r in observed)
            if any(r.cost_usd is not None for r in observed)
            else None,
            "observed_usage": {
                "total_tokens": sum(r.total_tokens or 0 for r in observed),
                "cached_input_tokens": sum(r.cached_input_tokens or 0 for r in observed),
            },
            "usage_scope": "CI invocation including context compaction"
            if complete
            else "partial; inspect context compaction receipts",
        },
    )


def _bound_session(resume: Path, adapter: Path, previous: str | None) -> str:
    """Return the exact native session that yielded, failing closed on any change."""
    state = json.loads(resume.read_text())
    if state.get("adapter") != adapter.stem or not state.get("session_id"):
        raise ValueError("CI continuation requires the exact persisted native session")
    if previous is not None and previous != state["session_id"]:
        raise ValueError("Native conversation changed during CI continuation")
    return str(state["session_id"])


def _live_jobs(work: Path) -> list[str]:
    """Background jobs still running when the main session hands off.

    The phase runner stops them with the agent's session right after this
    process exits, so the controller can no longer see them; record them in
    the handoff instead of letting confirmation start on unharvested work.
    """
    live, _incomplete = stop_gate._live_pid_files(work)
    return sorted({f"{path} (pid {pid})" for path, pid in live})


def _continue_prompt(phase: str, status: str, handoff: str, work: Path) -> str:
    if phase == "main":
        from specular.single_session import compaction_continue_prompt

        return compaction_continue_prompt(status, handoff, work)
    return with_rules(
        f"Continue the same incremental CI task. Context compaction {status}. "
        f"First read the saved handoff at {handoff}; then open only evidence needed for the next work. "
        "Keep unresolved counterexamples, invalidated results and pending checks pending. "
        "This was an internal pause, not finalization or a new run. "
        "If compaction failed, continue without repeatedly retrying it. Finish the existing workflow.\n"
    )


def run(adapter: Path, arguments: list[str]) -> int:
    options = dict(arg[2:].split("=", 1) for arg in arguments if arg.startswith("--") and "=" in arg)
    phase = os.environ.get("SPECULAR_PHASE", "")
    if phase not in CONTEXT_CONTROL_PHASES:
        return subprocess.call([str(adapter), *arguments], pass_fds=inherited_run_lock_fds())
    python = ROOT / "tools/context_control/.venv/bin/python"
    mcp_available = python.is_file()
    if not mcp_available:
        python = Path(sys.executable)
    work = Path(os.environ["SPECULAR_WORK_DIR"]).resolve()
    log = Path(options["log"])
    resume = Path(options["resume-state"])
    usage = log.with_suffix(".usage.json")
    control = work / ".context-control"
    try:
        control.mkdir(exist_ok=True)
        directory = Path(tempfile.mkdtemp(prefix="invocation-", dir=control))
        env = tool_environment(directory, work, python, adapter.stem, mcp_available=mcp_available)
    except OSError as exc:
        if phase == "main":
            # Every end of a main-session turn is a handoff that must be bound
            # to its native session here; never run it unsupervised.
            print(f"ERROR: single-session orchestration requires the context controller ({exc}).", flush=True)
            return 1
        print(f"WARNING: context tool unavailable ({exc}); continuing without compaction.", flush=True)
        return subprocess.call([str(adapter), *arguments], pass_fds=inherited_run_lock_fds())
    records: list[UsageRecord | None] = []
    call_arguments = list(arguments)
    round_number = 0
    session_id: str | None = None
    compacted = False
    codex_compaction_unpriced = False
    try:
        while True:
            request = Path(env[REQUEST_ENV])
            request.unlink(missing_ok=True)
            rc = subprocess.call([str(adapter), *call_arguments], env=env, pass_fds=inherited_run_lock_fds())
            if usage.is_file():
                shutil.copy2(usage, directory / f"turn-{round_number + 1}.usage.json")
            record = _parse_usage_file(work, usage)
            # Codex's collector reads the whole native session, including prior
            # turns. Other CLI adapters report the current invocation's usage.
            if adapter.stem == "codex":
                records = [record]
            else:
                records.append(record)
            if rc != 0:
                return rc
            yielded = request.is_file()
            if yielded:
                response = log.with_suffix(".last-message.txt") if adapter.stem == "codex" else log
                expected = f"{YIELD_PREFIX} {env[TOKEN_ENV]}"
                yielded = response.read_text(errors="replace").strip().splitlines()[-1:] == [expected]
            if not yielded:
                if phase != "main":
                    return rc  # Never reinterpret an ordinary final response as a yield.
                # A main session never finishes on its own: an ordinary end of
                # turn hands its current deliverables to the controller, which
                # validates them before any confirmation starts.
                session_id = _bound_session(resume, adapter, session_id)
                write_json(
                    work / CONFIRMATION_REQUEST,
                    {
                        "session_id": session_id,
                        "status": "pending",
                        "phase": phase,
                        "implicit": True,
                        "live_jobs": _live_jobs(work),
                    },
                )
                return CONFIRMATION_YIELD_RC
            pending = json.loads(request.read_text())
            if pending.get("token") != env[TOKEN_ENV]:
                return 1
            session_id = _bound_session(resume, adapter, session_id)
            if pending.get("action") == "confirm":
                document: dict[str, Any] = {"session_id": session_id, "status": "pending"}
                if phase == "main":
                    document.update({"phase": phase, "implicit": False, "live_jobs": _live_jobs(work)})
                write_json(work / CONFIRMATION_REQUEST, document)
                return CONFIRMATION_YIELD_RC
            round_number += 1
            archive = directory / str(round_number)
            archive.mkdir()
            for suffix in (".log", ".last-message.txt", ".activity.jsonl", ".raw.json", ".usage.json"):
                source = log.with_suffix(suffix)
                if source.is_file():
                    shutil.copy2(source, archive / source.name)
            shutil.copy2(request, archive / "request.json")
            receipt_path = archive / "compaction.json"
            print(f"Context compaction: {adapter.stem}, same session {session_id}", flush=True)
            helper_env = {**env, "SPECULAR_PHASE": "context_compaction"}
            helper_env.pop(REQUEST_ENV, None)
            try:
                with (archive / "control.log").open("w") as output:
                    subprocess.call(
                        [
                            str(python),
                            str(ROOT / "tools/context_control/compact.py"),
                            str(resume),
                            str(receipt_path),
                            options.get("claude-alias", ""),
                        ],
                        env=helper_env,
                        stdout=output,
                        stderr=subprocess.STDOUT,
                        pass_fds=inherited_run_lock_fds(),
                    )
            except OSError as exc:
                write_json(receipt_path, {"status": "failed", "error": str(exc)})
            try:
                receipt = json.loads(receipt_path.read_text())
            except (OSError, ValueError):
                receipt = {"status": "failed", "error": "Native compactor returned no receipt"}
            if adapter.stem != "codex":
                records.append(compaction_usage(adapter.stem, receipt))
            else:
                codex_compaction_unpriced = True
            compacted = True
            status = receipt.get("status", "failed")
            print(f"Context compaction {status}; continuing the same CI conversation.", flush=True)
            if status == "failed" and receipt.get("error"):
                print("Compaction note: " + str(receipt["error"]).replace("\n", " ")[:240], flush=True)
            prompt = directory / "continue.md"
            prompt.write_text(_continue_prompt(phase, status, pending["handoff_path"], work))
            call_arguments = [arg for arg in arguments if not arg.startswith(("--prompt=", "--prompt-file="))]
            call_arguments.append(f"--prompt-file={prompt}")
    finally:
        if compacted:
            publish_usage(usage, adapter.stem, session_id, records + ([None] if codex_compaction_unpriced else []))


def main() -> int:
    try:
        return run(Path(sys.argv[1]), sys.argv[2:])
    except (OSError, ValueError, KeyError) as exc:
        print(f"ERROR: CI context continuation: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
__SPECULAR_FILE_END__
cat > 'src/specular/delegation.py' <<'__SPECULAR_FILE_END__'
"""Delegation guidance for the single-session main session.

One session performs every Phase 1-3 stage. The stage skills'
parallelization guidance applies as written; ``prompts/single-session/delegation.md`` adds the
main-session rules on top: shared artifacts stay with the main agent, each
subagent records its verified results in its own notes file as it goes (so a
missing or blocked final reply loses nothing), and the main agent re-covers any
scope whose results it did not receive. It is guidance, not a gate: nothing
checks for subagent use.

``SPECULAR_DELEGATION=off`` (also ``0``/``false``/``no``) removes the section and
its continuation pointer, so main-session prompts are exactly what they were
before the guidance existed.
"""

from __future__ import annotations

import os
from pathlib import Path

from specular.notes import notes_dir
from specular.prompts import render

DELEGATION_ENV = "SPECULAR_DELEGATION"
_DISABLED = frozenset({"0", "false", "no", "off"})
POINTER = (
    "The Parallel Subagents guidance in your original prompt still applies: follow the skills' parallelization "
    "guidance, have each subagent record its results in its own notes file as it goes, re-cover any scope whose "
    "results you did not receive, and write the shared artifacts yourself."
)


def enabled() -> bool:
    """Whether the delegation guidance is on (the default)."""
    return os.environ.get(DELEGATION_ENV, "").strip().lower() not in _DISABLED


def delegation_section(work_dir: Path) -> str:
    """The main-session guidance section for ``work_dir``, starting with a blank line; ``""`` when off.

    Subagent notes files live in the working-notes directory whether or not the
    notes section itself is on: they carry delegated results, not working memory.
    """
    return "\n" + render("single-session/delegation", notes_dir=str(notes_dir(work_dir))) if enabled() else ""


def delegation_pointer() -> str:
    """One line for a continuation after compaction; ``""`` when off."""
    return POINTER if enabled() else ""
__SPECULAR_FILE_END__
cat > 'src/specular/github_ci.py' <<'__SPECULAR_FILE_END__'
"""GitHub event adapter for the existing incremental CI workflow."""

from __future__ import annotations

import argparse
import contextlib
import fcntl
import html
import json
import os
import re
import secrets
import shutil
import stat
import sys
from collections.abc import Iterator
from dataclasses import dataclass
from pathlib import Path
from typing import Any

if __package__ in (None, ""):
    sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

from specular import ci_init, ci_verdict, rename_check
from specular.adapters.utils.run_lock import CI_EVENT_LOCK_FD_ENV
from specular.ci_identity import check_key
from specular.ci_inheritance import candidate_for, inherit, matches_source, result_key
from specular.ci_store import CIError, CIStore, git, read_json, write_json
from specular.ci_workflow import INTERRUPTED_EXIT_CODES, CIPipeline
from specular.pipelinelib import Pipeline, _valid_run_id
from specular.resource_summary import format_brief_usage


def sha(value: object) -> str:
    if not isinstance(value, str) or re.fullmatch(r"(?:[0-9a-f]{40}|[0-9a-f]{64})", value) is None:
        raise CIError("event does not identify an exact Git commit")
    return value


def mapping(value: object) -> dict[str, Any]:
    return value if isinstance(value, dict) else {}


@dataclass(frozen=True)
class Event:
    repository: str
    branch: str
    kind: str
    target: str
    pr_number: int | None = None

    @classmethod
    def parse(cls, name: str, payload: dict[str, Any], environment: dict[str, str]) -> Event | None:
        repository = mapping(payload.get("repository")).get("full_name")
        if not isinstance(repository, str) or repository != environment.get("GITHUB_REPOSITORY"):
            raise CIError("event repository does not match GITHUB_REPOSITORY")
        if name in {"pull_request", "pull_request_target"}:
            pr = mapping(payload.get("pull_request"))
            head = mapping(pr.get("head"))
            if mapping(head.get("repo")).get("full_name") != repository:
                return None  # Never acquire a runner-side CI lease for an external fork.
            if payload.get("action") not in {"opened", "reopened", "synchronize", "ready_for_review"}:
                return None
            branch = mapping(pr.get("base")).get("ref")
            if not isinstance(branch, str):
                raise CIError("PR event has no target branch")
            number = payload.get("number")
            if not isinstance(number, int) or isinstance(number, bool) or number <= 0:
                raise CIError("invalid PR number")
            return cls(repository, branch, "pr", sha(head.get("sha")), pr_number=number)
        if name == "merge_group":
            group = mapping(payload.get("merge_group"))
            ref = group.get("base_ref", "")
            if (
                payload.get("action") != "checks_requested"
                or not isinstance(ref, str)
                or not ref.startswith("refs/heads/")
            ):
                raise CIError("unsupported merge-group event")
            return cls(repository, ref[len("refs/heads/") :], "candidate", sha(group.get("head_sha")))
        if name not in {"push", "schedule", "workflow_dispatch"}:
            raise CIError(f"unsupported CI event: {name}")
        ref = payload.get("ref") if name == "push" else environment.get("GITHUB_REF")
        if not isinstance(ref, str) or not ref.startswith("refs/heads/"):
            raise CIError("CI events must select a branch, not a tag or an arbitrary ref")
        if name == "push" and payload.get("deleted"):
            return None
        target = sha(payload.get("after") if name == "push" else environment.get("GITHUB_SHA"))
        return cls(repository, ref[len("refs/heads/") :], name, target)


class GitHubCI:
    def __init__(self, ci_dir: Path, artifact: Path, reports: Path, options: list[str]) -> None:
        self.store = CIStore(ci_dir.resolve())
        self.artifact = artifact.resolve()
        self.reports = reports.resolve()
        self.options = options
        self.directory = self.store.root / ".github-ci"
        self.source = self.directory / "source"
        self.fd: int | None = None
        self.rows: list[dict[str, Any]] = []

    def validate_reports(self) -> None:
        if self.reports == self.reports.parent or self.reports.exists():
            raise CIError("--reports-dir must name a new report directory")
        for root in (self.store.root, self.artifact):
            if self.reports.is_relative_to(root) or root.is_relative_to(self.reports):
                raise CIError("report exports must be outside CI storage and source checkouts")

    @contextlib.contextmanager
    def serialized(self) -> Iterator[None]:
        # Jobs queue on the dedicated runner. This lease also protects shared
        # storage when more than one runner is configured, without canceling jobs.
        self.store.current()
        ci_init._directory(self.store.root, ".github-ci")
        fd = os.open(self.directory / "lock", os.O_CREAT | os.O_RDWR | os.O_NOFOLLOW, 0o600)
        if not stat.S_ISREG(os.fstat(fd).st_mode):
            os.close(fd)
            raise CIError("automation lease is not a regular file")
        try:
            fcntl.flock(fd, fcntl.LOCK_EX)
            self.fd = fd
            os.environ[CI_EVENT_LOCK_FD_ENV] = str(fd)
            self.store.acquire()
            yield
        finally:
            self.store.close()
            self.fd = None
            os.environ.pop(CI_EVENT_LOCK_FD_ENV, None)
            os.close(fd)

    def prepare(self, event: Event) -> None:
        git(self.artifact, "check-ref-format", f"refs/heads/{event.branch}")
        state_path = self.directory / "branch.json"
        identity = {"repository": event.repository, "branch": event.branch}
        if state_path.exists():
            if read_json(state_path) != identity:
                raise CIError("this CI directory tracks another repository/branch; configure a separate directory")
        else:
            write_json(state_path, identity)
        if not self.source.exists():
            git(
                self.directory,
                "clone",
                "--quiet",
                "--no-local",
                "--template=",
                str(self.artifact),
                str(self.source),
            )
        elif self.source.is_symlink():
            raise CIError("managed source must not be a symlink")
        if git(self.source, "status", "--porcelain"):
            raise CIError("managed CI checkout was modified outside the workflow")
        git(self.source, "fetch", "--quiet", str(self.artifact), event.target)
        git(
            self.source,
            "fetch",
            "--quiet",
            str(self.artifact),
            "+refs/heads/*:refs/remotes/input/heads/*",
            "+refs/remotes/origin/*:refs/remotes/input/origin/*",
        )
        git(self.source, "checkout", "--quiet", "--detach", event.target)
        ci_init._directory(self.store.root, ".github-ci/attempts")

    @contextlib.contextmanager
    def prepared(self, event: Event) -> Iterator[None]:
        with self.serialized():
            self.prepare(event)
            try:
                yield
            finally:
                # A PR candidate must not become the default source checkout
                # used by a later manual branch update.
                with contextlib.suppress(CIError):
                    target = self._branch_tip(event.branch, self.store.current()["source_commit"])
                    git(self.source, "checkout", "--quiet", "--detach", target)

    def configuration(self, current: dict[str, Any]) -> str:
        pipeline = CIPipeline()
        if pipeline.parse_args(["--incremental", f"--ci-dir={self.store.root}", *self.options]) is not None:
            raise CIError("invalid incremental execution options")
        guidance = pipeline.guidance_text
        if guidance is None and pipeline.guidance_path is not None:
            guidance = pipeline.guidance_path.read_text(errors="replace")
        key = check_key(pipeline, current["guidance"] if guidance is None else guidance)
        if key is None:
            raise CIError("automatic CI needs an explicit model (--model or a configured model environment variable)")
        return key

    def _attempt_path(self, event: Event, commit: str, configuration: str | None) -> Path:
        # Do not automatically retry a failed task. Native resume can supply a
        # completed result; newer targets include its changes cumulatively.
        candidate = event.kind in {"pr", "candidate"}
        source_id = git(self.source, "rev-parse", f"{commit}^{{tree}}") if candidate else commit
        identity = json.dumps(
            [
                event.repository,
                event.branch,
                candidate,
                event.pr_number,
                source_id,
                self.store.current_token() if candidate else None,
                configuration,
            ]
        )
        return self.directory / "attempts" / f"{result_key(identity, '', '')}.json"

    def _invoke(self, *, candidate: bool) -> tuple[int, dict[str, Any]]:
        request = secrets.token_hex(16)
        previous = os.environ.get("SPECULAR_CI_RECEIPT")
        prior_borrow = os.environ.get("SPECULAR_CI_BORROW_LEASE")
        os.environ["SPECULAR_CI_RECEIPT"] = request
        os.environ["SPECULAR_CI_BORROW_LEASE"] = "1"
        code = 0
        try:
            Pipeline()._run_launcher(
                "launch_pipeline.sh",
                [
                    "--incremental",
                    f"--ci-dir={self.store.root}",
                    f"--artifact={self.source}",
                    *(["--ci-candidate"] if candidate else []),
                    *self.options,
                ],
            )
        except SystemExit as exc:
            code = exc.code if isinstance(exc.code, int) else 1
        finally:
            if prior_borrow is None:
                os.environ.pop("SPECULAR_CI_BORROW_LEASE", None)
            else:
                os.environ["SPECULAR_CI_BORROW_LEASE"] = prior_borrow
            if previous is None:
                os.environ.pop("SPECULAR_CI_RECEIPT", None)
            else:
                os.environ["SPECULAR_CI_RECEIPT"] = previous
        receipt = self.directory / "receipts" / f"{request}.json"
        return code, read_json(receipt) if receipt.is_file() else {}

    def _latest_outcome(self, row: dict[str, Any]) -> dict[str, Any]:
        # A manual resume updates the run's result record, not this attempt.
        run_id = row.get("run_id")
        if not isinstance(run_id, str) or not _valid_run_id(run_id):
            return row
        try:
            latest = read_json(self.store.path(f"runs/{run_id}/ci-result.json"))
        except (OSError, ValueError, CIError):
            return row
        row = {key: value for key, value in row.items() if key not in ("failure", "reason", "resume")}
        if latest.get("complete") is False and latest.get("run_id") == run_id:
            row.update({key: latest[key] for key in ("failure", "reason", "resume") if key in latest})
        return row

    def check(self, event: Event, commit: str, *, candidate: bool, force: bool = False) -> int:
        current = self.store.current()
        configuration = self.configuration(current)
        attempt_path = self._attempt_path(event, commit, configuration)
        git(self.source, "checkout", "--quiet", "--detach", commit)
        # A native resume can publish a result after this event recorded a
        # failure. Reconcile validated publications before consulting attempts.
        if candidate and not force and configuration is not None:
            tree = git(self.source, "rev-parse", f"{commit}^{{tree}}")
            reused_candidate = candidate_for(self.store, current, tree, configuration)
            from_current = matches_source(self.store, current, tree, configuration)
            if from_current or reused_candidate is not None:
                evidence = current if from_current else reused_candidate
                assert evidence is not None
                result = {
                    "commit": commit,
                    "status": "reused current result" if from_current else "reused candidate result",
                    "complete": True,
                    "verdict": evidence["verdict"],
                    "run_id": evidence.get("evidence_run_id", evidence["run_id"]),
                }
                write_json(attempt_path, result)
                self.rows.append(result)
                return ci_verdict.exit_code(evidence["verdict"])
        if not candidate and not force:
            reused = inherit(self.store, self.source, commit, configuration)
            if reused is not None:
                result = {
                    "commit": commit,
                    "status": "inherited PR result" if reused["reuse_kind"] == "candidate" else "reused current result",
                    "complete": True,
                    "verdict": reused["verdict"],
                    "run_id": reused["evidence_run_id"],
                }
                write_json(attempt_path, result)
                self.rows.append(result)
                return ci_verdict.exit_code(reused["verdict"])
        if attempt_path.exists() and not force:
            previous = read_json(attempt_path)
            if previous.get("complete") is not True:
                self.rows.append(
                    self._latest_outcome({**previous, "status": f"already attempted ({previous['status']})"})
                )
                return 1
            if previous.get("verdict") in ("PASS", "WARNING", "FAIL"):
                self.rows.append({**previous, "status": f"already attempted ({previous['status']})"})
                return ci_verdict.exit_code(previous["verdict"])
            # Legacy completion receipts have no bug verdict; run a fresh check.
        result = {"commit": commit, "status": "incomplete", "complete": False}
        write_json(attempt_path, result)
        code, receipt = self._invoke(candidate=candidate)
        result.update({"run_id": receipt.get("run_id"), "exit_code": code})
        usage = None
        if code in {0, ci_verdict.BUG_EXIT_CODE} and receipt.get("complete") is True:
            if receipt.get("candidate") is not candidate:
                raise CIError("incremental command did not return a completed result receipt")
            snapshot = self.store.snapshot(receipt["snapshot"])
            if snapshot["source_commit"] != commit or snapshot["check_key"] != configuration:
                raise CIError("completed result does not match this task's source/configuration")
            if (
                snapshot.get("verdict") != receipt.get("verdict")
                or ci_verdict.exit_code(snapshot.get("verdict")) != code
            ):
                raise CIError("completed result does not match the CI verdict/exit status")
            result.update(
                {
                    "status": "candidate checked" if candidate else "checked",
                    "complete": True,
                    "verdict": snapshot["verdict"],
                }
            )
            usage = receipt.get("usage")
        elif code == 0:
            raise CIError("incremental command did not return a completed result receipt")
        else:
            result["status"] = "failed"
            if receipt.get("complete") is False and receipt.get("exit_code") == code:
                result.update({key: receipt[key] for key in ("failure", "reason", "resume") if key in receipt})
                usage = receipt.get("usage")
        write_json(attempt_path, result)
        # Only a row that launched the Agent in this workflow run shows usage.
        self.rows.append({**result, "usage": usage})
        if code in INTERRUPTED_EXIT_CODES:
            raise CIError("CI execution was interrupted; remaining updates were not started")
        return code

    def _branch_tip(self, branch: str, fallback: str) -> str:
        for ref in (f"refs/remotes/input/origin/{branch}", f"refs/remotes/input/heads/{branch}"):
            try:
                return git(self.source, "rev-parse", "--verify", f"{ref}^{{commit}}")
            except CIError:
                continue
        return fallback

    def process(self, event: Event, *, force: bool = False, revision: str | None = None) -> int:
        with self.prepared(event):
            current = self.store.current()
            if event.kind in {"pr", "candidate"}:
                if event.kind == "pr":
                    base = self._branch_tip(event.branch, current["source_commit"])
                    git(self.source, "checkout", "--quiet", "--detach", base)
                    try:
                        git(
                            self.source,
                            "merge",
                            "--no-ff",
                            "--no-edit",
                            "-m",
                            "Specular CI merge candidate",
                            event.target,
                        )
                    except CIError:
                        with contextlib.suppress(CIError):
                            git(self.source, "merge", "--abort")
                        raise
                    target = git(self.source, "rev-parse", "HEAD")
                else:
                    target = event.target
                return self.check(event, target, candidate=True, force=force)
            target = event.target
            if event.kind in {"schedule", "workflow_dispatch"}:
                target = self._branch_tip(event.branch, event.target)
                if revision:
                    requested = git(self.source, "rev-parse", "--verify", f"{revision}^{{commit}}")
                    git(self.source, "merge-base", "--is-ancestor", requested, target)
                    target = requested
            if target != current["source_commit"]:
                try:
                    git(self.source, "merge-base", "--is-ancestor", current["source_commit"], target)
                except CIError:
                    git(self.source, "merge-base", "--is-ancestor", target, current["source_commit"])
                    if revision or force:
                        raise CIError(
                            "requested revision is older than the current model; cannot move it backward"
                        ) from None
                    self.rows.append(
                        {
                            "commit": target,
                            "status": f"included in cumulative update to {current['source_commit']}; no separate check for this event",
                            "complete": False,
                            "verdict": current.get("verdict"),
                            "run_id": current["evidence_run_id"],
                        }
                    )
                    return ci_verdict.exit_code(current.get("verdict"))
            # The incremental runner diffs from the last completed snapshot to
            # this target, including all intervening net changes in one run.
            return self.check(event, target, candidate=False, force=force)

    def report(self, error: str | None = None) -> None:
        self.reports.mkdir(parents=True, exist_ok=False)
        lines = [
            "# Specular CI",
            "",
            "| Source commit | Result | Verdict | Specular run | Usage |",
            "|---|---|---|---|---|",
        ]
        resumes: list[str] = []
        for row in self.rows:
            status = str(row["status"])
            if row.get("failure"):
                status += f" ({row['failure']}{': ' + str(row['reason']) if row.get('reason') else ''})"
            lines.append(
                f"| {html.escape(str(row['commit']))} | {html.escape(status)} | {html.escape(str(row.get('verdict') or '-'))} | {html.escape(str(row.get('run_id') or '-'))} | {format_brief_usage(row.get('usage'))} |"
            )
            if row.get("resume"):
                resumes.append(f"- {html.escape(str(row['commit']))}: <code>{html.escape(str(row['resume']))}</code>")
            if row.get("verdict") == "WARNING" and os.environ.get("GITHUB_ACTIONS") == "true":
                print("::warning::Specular found masked defects; see the CI report for their safeguards and evidence.")
            run_id = row.get("run_id")
            if not isinstance(run_id, str) or not _valid_run_id(run_id):
                continue
            run = self.store.path(f"runs/{run_id}")
            try:
                target = read_json(run / "ci-input.json")["target"].split("|", 1)[0].strip()
            except (OSError, ValueError, CIError):
                continue
            work = run / target / ".specular-output"
            destination = self.reports / run_id
            destination.mkdir(exist_ok=True)
            for relative in (
                "ci-report.md",
                ci_verdict.FILENAME,
                "summary.md",
                "confirmed-bugs.md",
                "spec/changelog.md",
                "spec/bug-report.md",
            ):
                if ci_init._regular_file(work, relative):
                    path = destination / relative
                    path.parent.mkdir(exist_ok=True)
                    shutil.copy2(work / relative, path)
            for filename in ("source.diff", "model.diff", "ci-result.json"):
                if ci_init._regular_file(run, filename):
                    shutil.copy2(run / filename, destination / filename)
        if resumes:
            lines += ["", "Resume an unfinished check on the runner with:", "", *resumes]
        if error:
            lines += ["", f"Error: {html.escape(error)}"]
        lines += [
            "",
            "Each update checks the cumulative diff to its target, not every intermediate version separately.",
            "Usage is the runtime and estimated cost of an Agent run started by this workflow; other rows show `-`.",
            "FAIL means confirmed bugs (REPRODUCED or ENV_LIMITED); WARNING means masked findings only.",
            "",
        ]
        content = "\n".join(lines)
        (self.reports / "summary.md").write_text(content)
        summary = os.environ.get("GITHUB_STEP_SUMMARY")
        if summary:
            with Path(summary).open("a") as stream:
                stream.write(content)


def main(argv: list[str] | None = None) -> int:
    rename_check.exit_on_legacy_settings()
    parser = argparse.ArgumentParser(
        prog="specular ci", description="Handle a GitHub event using the incremental CI workflow"
    )
    parser.add_argument("--ci-dir", required=True, type=Path)
    parser.add_argument("--artifact", required=True, type=Path)
    parser.add_argument("--reports-dir", required=True, type=Path)
    parser.add_argument("--event-name", default=os.environ.get("GITHUB_EVENT_NAME"))
    parser.add_argument("--event-path", type=Path, default=os.environ.get("GITHUB_EVENT_PATH"))
    parser.add_argument("--force", action="store_true", help="Explicitly rerun a manual task")
    parser.add_argument("--branch", help="Target branch for scheduled or manual checks")
    parser.add_argument("--revision", help="Specific revision on the branch for a manual dispatch")
    args, options = parser.parse_known_args(argv)
    runner = GitHubCI(args.ci_dir, args.artifact, args.reports_dir, options)
    error: str | None = None
    code = 1
    report_safe = False
    try:
        runner.validate_reports()
        report_safe = True
        if not args.event_name or args.event_path is None:
            raise CIError("GITHUB_EVENT_NAME and GITHUB_EVENT_PATH are required")
        payload = read_json(args.event_path)
        event = Event.parse(args.event_name, payload, dict(os.environ))
        if args.branch and event is not None:
            if args.event_name not in {"schedule", "workflow_dispatch"} and args.branch != event.branch:
                raise CIError("configured branch does not match the source event")
            event = Event(event.repository, args.branch, event.kind, event.target, pr_number=event.pr_number)
        if args.force and args.event_name != "workflow_dispatch":
            raise CIError("--force is only available for an explicit manual dispatch")
        if args.revision and (args.event_name != "workflow_dispatch" or args.revision.startswith("-")):
            raise CIError("--revision requires a manual dispatch and a valid Git revision")
        if event is None:
            print("Event skipped: no authorized source update to execute")
            runner.rows.append(
                {"commit": "-", "status": "skipped (external fork or irrelevant event)", "complete": False}
            )
            code = 0
        else:
            code = runner.process(event, force=args.force, revision=args.revision)
    except (OSError, ValueError, CIError, ci_init.CIInitError) as exc:
        error = str(exc)
        print(f"ERROR: {error}", file=sys.stderr)
    finally:
        try:
            if report_safe:
                runner.report(error)
        except (OSError, ValueError, CIError) as exc:
            print(f"ERROR: could not publish CI report: {exc}", file=sys.stderr)
            code = 1
    return code


if __name__ == "__main__":
    raise SystemExit(main())
__SPECULAR_FILE_END__
cat > 'src/specular/native_compaction.py' <<'__SPECULAR_FILE_END__'
"""Native compaction between CLI turns; never edit or replace session history."""

from __future__ import annotations

import asyncio
import base64
import contextlib
import importlib
import json
import os
import secrets
import shutil
import signal
import socket
import sys
import urllib.error
import urllib.request
from collections.abc import AsyncIterator
from pathlib import Path
from typing import Any

from specular.adapters.utils.claude_usage import restored_totals
from specular.context_control import write_json


@contextlib.asynccontextmanager
async def process(argv: list[str], log: Path, env: dict[str, str] | None = None) -> AsyncIterator[Any]:
    with log.open("ab") as errors:
        child = await asyncio.create_subprocess_exec(
            *argv,
            stdin=asyncio.subprocess.PIPE,
            stdout=asyncio.subprocess.PIPE,
            stderr=errors,
            env=env,
            limit=64 * 1024 * 1024,
        )
        try:
            yield child
        finally:
            if child.stdin:
                child.stdin.close()
            if child.returncode is None:
                with contextlib.suppress(ProcessLookupError):
                    child.terminate()
                try:
                    await asyncio.wait_for(child.wait(), 5)
                except asyncio.TimeoutError:
                    with contextlib.suppress(ProcessLookupError):
                        child.kill()
                    await child.wait()


class Lines:
    def __init__(self, child: Any) -> None:
        self.child = child
        self.number = 0
        self.events: list[dict[str, Any]] = []

    async def send(self, value: dict[str, Any]) -> None:
        self.child.stdin.write((json.dumps(value) + "\n").encode())
        await self.child.stdin.drain()

    async def receive(self) -> dict[str, Any]:
        while line := await self.child.stdout.readline():
            try:
                event = json.loads(line)
            except ValueError:
                continue
            if isinstance(event, dict):
                return event
        raise RuntimeError("Native compaction process exited before a completion response")

    async def call(self, method: str, params: dict[str, Any], *, pi: bool = False) -> dict[str, Any]:
        self.number += 1
        key = str(self.number)
        await self.send(
            {"id": key, "type": method, **params} if pi else {"id": key, "method": method, "params": params}
        )
        while True:
            event = await self.receive()
            if event.get("id") == key and ("result" in event or "error" in event or pi):
                if event.get("error") or event.get("success") is False:
                    raise RuntimeError(str(event.get("error", "Native compaction request failed")))
                result = event.get("data", {}) if pi else event.get("result", {})
                if not isinstance(result, dict):
                    raise RuntimeError("Native control returned an invalid response")
                return result
            if "method" in event and "id" in event:
                # Compaction must not execute user tools or approve new work.
                await self.send({"id": event["id"], "error": {"code": -32601, "message": "No tools during compaction"}})
            else:
                self.events.append(event)


async def codex(state: dict[str, Any], log: Path) -> dict[str, Any]:
    if state.get("codex_profile"):
        # `codex app-server` takes no --profile; the base config could select a
        # different provider than the one that owns this session.
        raise RuntimeError("Native compaction does not support Codex profiles")
    argv = ["codex", "app-server"]
    if state.get("effort"):
        argv += ["-c", "model_reasoning_effort=" + json.dumps(state["effort"])]
    async with process(argv, log) as child:
        rpc = Lines(child)
        await rpc.call("initialize", {"clientInfo": {"name": "specular", "version": "1"}})
        await rpc.send({"method": "initialized", "params": {}})
        params = {"threadId": state["session_id"], "cwd": state["cwd"]}
        if state.get("model"):
            params["model"] = state["model"]
        resumed = await rpc.call("thread/resume", params)
        if resumed.get("thread", {}).get("id") != state["session_id"]:
            raise RuntimeError("Codex resumed a different conversation")
        rpc.events.clear()
        await rpc.call("thread/compact/start", {"threadId": state["session_id"]})
        compacted = False
        while True:
            event = rpc.events.pop(0) if rpc.events else await rpc.receive()
            p = event.get("params", {})
            if p.get("threadId") != state["session_id"]:
                continue
            if event.get("method") == "item/completed" and p.get("item", {}).get("type") == "contextCompaction":
                compacted = True
            if event.get("method") == "turn/completed":
                if not compacted or p.get("turn", {}).get("status") != "completed":
                    raise RuntimeError("Codex compaction did not complete")
                return {
                    "status": "completed",
                    "evidence": event,
                    "usage_warning": "Codex compaction reports context size, not billable compaction usage.",
                }


async def claude(state: dict[str, Any], log: Path, alias: str) -> dict[str, Any]:
    env = os.environ.copy()
    for key in ("CLAUDECODE", "CLAUDE_CODE_SSE_PORT", "CLAUDE_CODE_ENTRYPOINT"):
        env.pop(key, None)
    env["CLAUDE_CONFIG_DIR"] = str(Path.home() / f".{alias or 'claude'}")
    # The resumed CLI reports session running totals; keep what it restores so
    # the receipt can be reduced to the compaction's own usage.
    restored = None
    with contextlib.suppress(Exception):
        restored = restored_totals(env["CLAUDE_CONFIG_DIR"], state["session_id"])
    argv = ["claude", "--print", "--resume", state["session_id"], "--output-format", "stream-json", "--verbose"]
    if state.get("model"):
        argv += ["--model", state["model"]]
    if state.get("effort"):
        argv += ["--effort", state["effort"]]
    async with process(argv, log, env) as child:
        child.stdin.write(b"/compact\n")
        await child.stdin.drain()
        child.stdin.close()
        rpc = Lines(child)
        boundary = None
        while True:
            event = await rpc.receive()
            if event.get("session_id") not in (None, state["session_id"]):
                raise RuntimeError("Claude compaction changed session identity")
            if event.get("type") == "system" and event.get("subtype") == "compact_boundary":
                boundary = event
            if event.get("type") == "result":
                if event.get("is_error") or event.get("subtype") != "success":
                    raise RuntimeError("Claude compaction failed: " + str(event.get("result", event.get("errors", ""))))
                return {
                    "status": "completed" if boundary else "skipped",
                    "evidence": boundary or event,
                    "usage_payload": event,
                    "restored_usage": restored,
                }


async def pi(state: dict[str, Any], log: Path) -> dict[str, Any]:
    argv = ["pi", "--mode", "rpc", "--session", state["session_id"]]
    if state.get("model"):
        argv += ["--model", state["model"]]
    if state.get("effort"):
        argv += ["--thinking", state["effort"]]
    async with process(argv, log) as child:
        rpc = Lines(child)
        current = await rpc.call("get_state", {}, pi=True)
        if current.get("sessionId") != state["session_id"]:
            raise RuntimeError("Pi resumed a different conversation")
        result = await rpc.call("compact", {}, pi=True)
        if not result.get("summary") or not result.get("firstKeptEntryId"):
            raise RuntimeError("Pi returned no compaction result")
        return {"status": "completed", "evidence": result, "pi_usage": result.get("usage")}


async def copilot(state: dict[str, Any], log: Path) -> dict[str, Any]:
    # Installed by tools/context_control/requirements.txt, not needed by other paths.
    sdk = importlib.import_module("copilot")
    client: Any = sdk.CopilotClient(
        connection=sdk.RuntimeConnection.for_stdio(path=shutil.which("copilot") or "copilot"),
        working_directory=state["cwd"],
        log_level="error",
    )
    events: list[dict[str, Any]] = []
    try:
        await client.start()
        session = await client.resume_session(
            state["session_id"],
            model=state.get("model") or None,
            reasoning_effort=state.get("effort") or None,
            working_directory=state["cwd"],
        )
        session.on(lambda event: events.append(event.to_dict()) if "compaction" in str(event.type).lower() else None)
        try:
            result = await session.rpc.history.compact()
            evidence = result.to_dict()
        except Exception as exc:
            return {"status": "failed", "error": f"{type(exc).__name__}: {exc}", "events": events}
        return {
            "status": "completed" if evidence.get("success") is True else "failed",
            "evidence": evidence,
            "events": events,
        }
    finally:
        await client.force_stop()


async def opencode(state: dict[str, Any], log: Path) -> dict[str, Any]:
    with socket.socket() as sock:
        sock.bind(("127.0.0.1", 0))
        port = sock.getsockname()[1]
    password = secrets.token_urlsafe(24)
    env = {
        **os.environ,
        "OPENCODE_SERVER_PASSWORD": password,
        "OPENCODE_SERVER_USERNAME": "opencode",
        "OPENCODE_FAKE_VCS": "git",
    }
    auth = base64.b64encode(f"opencode:{password}".encode()).decode()
    base = f"http://127.0.0.1:{port}"

    def request(path: str, body: Any = None) -> Any:
        req = urllib.request.Request(
            base + path,
            headers={
                "Authorization": "Basic " + auth,
                "Content-Type": "application/json",
                "x-opencode-directory": state["cwd"],
            },
            data=json.dumps(body).encode() if body is not None else None,
        )
        with log.open("a") as stream:
            stream.write(f"OpenCode control: {path}\n")
        with urllib.request.urlopen(req, timeout=180 if path.endswith("/summarize") else 10) as response:
            return json.loads(response.read() or b"null")

    async with process(["opencode", "serve", "--hostname", "127.0.0.1", "--port", str(port)], log, env) as child:
        # Drain the server banner so its stdout can never fill while serving HTTP.
        drain = asyncio.create_task(child.stdout.read())
        try:
            for _ in range(100):
                try:
                    await asyncio.to_thread(request, "/global/health")
                    break
                except (OSError, urllib.error.URLError):
                    if child.returncode is not None:
                        raise RuntimeError("OpenCode server exited") from None
                    await asyncio.sleep(0.1)
            else:
                raise RuntimeError("OpenCode server did not become ready")
            prefix = "/session/" + state["session_id"]
            current = await asyncio.to_thread(request, prefix)
            if current.get("id") != state["session_id"]:
                raise RuntimeError("OpenCode resumed a different conversation")
            before = await asyncio.to_thread(request, prefix + "/message")
            model = state.get("model", "")
            if not model or "/" not in model:
                assistants = [m["info"] for m in before if m.get("info", {}).get("role") == "assistant"]
                if not assistants:
                    raise RuntimeError("OpenCode has no previous model to compact with")
                provider, model_id = assistants[-1]["providerID"], assistants[-1]["modelID"]
            else:
                provider, model_id = model.split("/", 1)
            known = {m["info"]["id"] for m in before}
            await asyncio.to_thread(request, prefix + "/summarize", {"providerID": provider, "modelID": model_id})
            after = await asyncio.to_thread(request, prefix + "/message")
            added = [m["info"] for m in after if m["info"]["id"] not in known and m["info"].get("role") == "assistant"]
            completed = [
                m for m in added if m.get("summary") and not m.get("error") and m.get("time", {}).get("completed")
            ]
            if not completed:
                raise RuntimeError("OpenCode produced no completed compaction checkpoint")
            return {"status": "completed", "evidence": completed, "opencode_usage": added}
        finally:
            drain.cancel()


async def compact(state: dict[str, Any], log: Path, alias: str = "") -> dict[str, Any]:
    if not state.get("session_id") or not state.get("cwd"):
        raise ValueError("An existing native session is required")
    agent = state["adapter"]
    if agent == "claude-code":
        return await claude(state, log, alias)
    functions = {"codex": codex, "pi": pi, "opencode": opencode, "copilot-cli": copilot}
    if agent not in functions:
        raise ValueError(f"Native compaction is not available for {agent}")
    return await functions[agent](state, log)


async def managed_compact(state: dict[str, Any], log: Path, alias: str) -> dict[str, Any]:
    task = asyncio.current_task()
    assert task is not None
    loop = asyncio.get_running_loop()
    loop.add_signal_handler(signal.SIGTERM, task.cancel)
    try:
        return await asyncio.wait_for(compact(state, log, alias), 300)
    except asyncio.CancelledError:
        return {"status": "failed", "error": "Compaction interrupted"}
    finally:
        loop.remove_signal_handler(signal.SIGTERM)


def main() -> int:
    state_file, receipt_file, alias = sys.argv[1:4]
    receipt = Path(receipt_file)
    try:
        state = json.loads(Path(state_file).read_text())
        result = asyncio.run(managed_compact(state, receipt.with_suffix(".log"), alias))
    except Exception as exc:
        result = {"status": "failed", "error": f"{type(exc).__name__}: {exc}"}
    write_json(receipt, result)
    return 0  # The caller continues the existing conversation even on failure.


if __name__ == "__main__":
    raise SystemExit(main())
__SPECULAR_FILE_END__
cat > 'src/specular/notes.py' <<'__SPECULAR_FILE_END__'
"""Free working-notes area for pipeline agents.

Agents may keep working notes under ``<work_dir>/notes/``, listed one line per
entry in ``notes/INDEX.md``. The notes are optional working memory: no phase
gates on them and no pipeline code consumes them; the output index only links
``INDEX.md`` when it exists. This module renders the prompt section that tells
each agent about the area (``prompts/optional/notes.md``; per-finding confirmation
workers get the read-only ``prompts/optional/notes-worker.md``).

Off by default, so prompts are exactly what they were before the notes area
existed. ``SPECULAR_NOTES=on`` (also ``1``/``true``/``yes``) enables every
section; single-session orchestration turns it on unless the variable is set.
"""

from __future__ import annotations

import os
from pathlib import Path

from specular.prompts import PROMPTS_DIR, render

NOTES_ENV = "SPECULAR_NOTES"
NOTES_DIRNAME = "notes"
INDEX_FILENAME = "INDEX.md"
NOTES_TEMPLATE = "optional/notes"
WORKER_TEMPLATE = "optional/notes-worker"
_ENABLED = frozenset({"1", "true", "yes", "on"})

# Phase 1 opens the area. A prior attempt in the same workspace may have left
# notes, so the agent reads (and verifies) rather than blindly trusting them.
_START_FIRST = (
    "Start notes whenever something is worth keeping. If `INDEX.md` already exists from an earlier "
    "attempt in this workspace, read it first and verify what you reuse."
)
_START_LATER = (
    "Earlier phases may have left notes there: if `INDEX.md` exists, read it before you begin, "
    "and keep it current as you add or change notes."
)


def enabled() -> bool:
    """Whether the notes prompt sections are on (``SPECULAR_NOTES=on``; off by default)."""
    return os.environ.get(NOTES_ENV, "").strip().lower() in _ENABLED


def notes_dir(work_dir: Path) -> Path:
    return work_dir / NOTES_DIRNAME


def index_path(work_dir: Path) -> Path:
    return notes_dir(work_dir) / INDEX_FILENAME


def notes_section(work_dir: Path, *, first: bool) -> str:
    """Prompt section for a phase agent working in ``work_dir``.

    ``first=True`` is for the phase that opens the area (Phase 1); later phases
    are told to read ``INDEX.md`` first and keep it current. The section starts
    with a blank line so it can be appended to a prompt ending in a newline.
    Returns ``""`` when notes are disabled.
    """
    if not enabled():
        return ""
    return "\n" + render(
        NOTES_TEMPLATE,
        notes_dir=str(notes_dir(work_dir)),
        start=_START_FIRST if first else _START_LATER,
    )


def worker_notes_section(work_dir: Path, finding_dir: Path) -> str:
    """Read-only notes section for one per-finding confirmation turn.

    Workers run in parallel and judge one finding independently, so they may
    read the shared index for practical context but write only under their own
    finding directory. Returns ``""`` when notes are disabled.
    """
    if not enabled():
        return ""
    return "\n" + render(
        WORKER_TEMPLATE,
        notes_dir=str(notes_dir(work_dir)),
        finding_dir=str(finding_dir),
    )


def worker_notes_identity() -> str:
    """Path-free identity of the worker notes guidance, for verdict caching.

    Mirrors how confirmation fingerprints bind prompt templates rather than
    rendered (path-bearing) text; ``""`` when notes are disabled.
    """
    if not enabled():
        return ""
    return (PROMPTS_DIR / f"{WORKER_TEMPLATE}.md").read_text()
__SPECULAR_FILE_END__
cat > 'src/specular/output_contract.py' <<'__SPECULAR_FILE_END__'
"""Output contract of a single-session main session.

In single-session orchestration one agent session writes every Phase 1-3 output,
so the confirmation handoff requires only what Specular's code or a later agent
reads as input. The other files the stage skills describe are recommendations:
the agent writes them when they help it or a later reader. Phased
orchestration keeps the full contract, because there those files are the
hand-off medium between separate agents.

Required, with their consumers:

- ``modeling-brief.md``: confirmation step 0 merges its code-review Scenarios
  (``confirmlib.consolidate``); the confirmation launcher's check requires it.
- ``spec/base.tla``, ``spec/MC.tla``, ``spec/Trace.tla``: the model that
  confirmation binds verdicts to, the repair rounds re-check, and the summary
  reports; MC and Trace extend base.
- ``spec/MC.cfg``, ``spec/Trace.cfg``: the configurations model checking and
  trace validation run, including the full trace re-validation of a repair.
- ``harness/run.sh``: trace re-collection and the trace re-validation of
  repairs.
- ``spec/bug-report.md`` and ``spec/findings.json``: the confirmation inputs;
  ``findings.json`` must pass the dispatcher's own MC-input validation.

Each file must be non-empty and each required module must parse with SANY.
Traces are expected whenever the harness can run, but, as in phased mode, a
handoff without them is accepted: the gap becomes a validation limit of the
target's summary instead of failing a target whose model checking and
code-review candidates are still worth confirming. ``SPECULAR_STRICT_OUTPUTS=on`` restores
the full contract for ablation: the prompt lists every phase output as
required and the handoff requires each of them. A run keeps the value it was
created with (see ``pipelinelib``).

SANY runs the way the rest of Specular runs the TLA+ tools: ``java`` from
``PATH`` with ``lib/tla2tools.jar`` (plus ``lib/CommunityModules-deps.jar``)
from this Specular tree, else from ``$SPECULAR_ROOT`` (as in
``scripts/tlc/run_model_check.sh``), in the spec directory, as the trace
debugger's ``validate_spec_syntax`` tool does.
"""

from __future__ import annotations

import os
import re
import shlex
import shutil
import subprocess
import tempfile
from pathlib import Path

STRICT_ENV = "SPECULAR_STRICT_OUTPUTS"
_OFF_VALUES = frozenset({"0", "false", "no", "off"})

# The single-session controller's per-target state; only single-session runs have it.
MAIN_STATE_FILE = ".context-control/main-state.json"

SPEC_FILES = ("spec/base.tla", "spec/MC.tla", "spec/MC.cfg", "spec/Trace.tla", "spec/Trace.cfg")
SANY_MODULES = ("spec/base.tla", "spec/MC.tla", "spec/Trace.tla")
TRACES_DIR = "traces"
REQUIRED_FILES = (
    "modeling-brief.md",
    *SPEC_FILES,
    "harness/run.sh",
    "spec/bug-report.md",
    "spec/findings.json",
)
# Files the stage skills describe that no consumer reads in single-session mode.
ADVISORY_FILES = (
    "analysis-report.md",
    "spec/base.cfg",
    "spec/brief-coverage.md",
    "spec/instrumentation-spec.md",
    "harness/apply.sh",
    "harness/INSTRUMENTATION.md",
    "harness/trace-coverage.md",
    "spec/changelog.md",
)
ADVISORY_DIRS = ("harness/src",)

_HINTS = {
    "modeling-brief.md": "the code-analysis skill's modeling brief; confirmation reads its code-review Scenarios",
    "spec/base.tla": "the base specification",
    "spec/MC.tla": "the model-checking specification",
    "spec/MC.cfg": "the model-checking configuration",
    "spec/Trace.tla": "the trace-validation specification",
    "spec/Trace.cfg": "the trace-validation configuration",
    "harness/run.sh": "the one-command script that builds the instrumented code, runs it, and collects traces",
    "spec/bug-report.md": "the bug-hunting report, also when model checking found nothing",
    "spec/findings.json": 'the findings index (`"findings": []` when model checking found nothing)',
    # Required only with SPECULAR_STRICT_OUTPUTS=on.
    "analysis-report.md": "the code-analysis audit trail",
    "spec/base.cfg": "the base configuration",
    "spec/brief-coverage.md": "the spec-generation brief-coverage audit",
    "spec/instrumentation-spec.md": "the instrumentation mapping",
    "harness/apply.sh": "the script that applies the instrumentation",
    "harness/INSTRUMENTATION.md": "the guide for adjusting the instrumentation",
    "harness/trace-coverage.md": "the audit of which model actions real executions cover",
    "spec/changelog.md": "the validation changelog",
}
TRACES_LIMIT = (
    "No execution traces were collected, so trace validation did not compare the model with the "
    "implementation; spec/bug-report.md records why."
)
# The trace-coverage audit opens with its totals; an agent may put a title above them.
TRACE_COVERAGE_FILE = "harness/trace-coverage.md"
_COVERAGE_HEADLINE = re.compile(r"Real coverage:\s*\d+\s*/\s*\d+")
_COVERAGE_HEAD_LINES = 10
_COVERAGE_HEADLINE_LIMIT = 200
SANY_TIMEOUT_S = 120
_SANY_ERRORS = re.compile(r"^\*\*\* Errors: *[1-9]|^Semantic errors:", re.MULTILINE)
_SANY_NOISE = ("Parsing file ", "Semantic processing of module ", "Linting of module ", "****** SANY")
_ROOT = Path(__file__).resolve().parents[2]


class SanyUnavailable(RuntimeError):
    """SANY cannot run here, so the required modules cannot be checked."""


def strict() -> bool:
    """Whether ``SPECULAR_STRICT_OUTPUTS`` restores the full contract (default off)."""
    value = os.environ.get(STRICT_ENV, "").strip().lower()
    return bool(value) and value not in _OFF_VALUES


def required_files(*, strict: bool) -> tuple[str, ...]:
    return REQUIRED_FILES + ADVISORY_FILES if strict else REQUIRED_FILES


def trace_coverage_headline(work: Path) -> str | None:
    """The ``Real coverage: N/D ...`` line that opens the trace-coverage audit, if there is one."""
    path = work / TRACE_COVERAGE_FILE
    try:
        if path.is_symlink() or not path.is_file():
            return None
        with path.open(errors="replace") as audit:
            head = [next(audit, "") for _ in range(_COVERAGE_HEAD_LINES)]
    except OSError:
        return None
    for line in head:
        text = " ".join(line.split()).strip("*`# ")
        if _COVERAGE_HEADLINE.match(text):
            return text[:_COVERAGE_HEADLINE_LIMIT]
    return None


def _has_content(path: Path) -> bool:
    try:
        return path.is_file() and bool(path.read_text(errors="replace").strip())
    except OSError:
        return False


def sany_tools() -> tuple[str, list[Path]]:
    """``java`` and the TLA+ tool jars, resolved like ``scripts/tlc/run_model_check.sh``."""
    roots = [_ROOT]
    env_root = os.environ.get("SPECULAR_ROOT")
    if env_root and Path(env_root) != _ROOT:
        roots.append(Path(env_root))
    for root in roots:
        jar = root / "lib" / "tla2tools.jar"
        if jar.is_file():
            community = root / "lib" / "CommunityModules-deps.jar"
            jars = [jar, community] if community.is_file() else [jar]
            break
    else:
        searched = " and ".join(str(root / "lib") for root in roots)
        raise SanyUnavailable(f"tla2tools.jar not found in {searched} (scripts/infra/setup.sh installs it)")
    java = shutil.which("java")
    if java is None:
        raise SanyUnavailable("java was not found on PATH")
    return java, jars


def sany_command(java: str, jars: list[Path], module: str) -> list[str]:
    return [java, "-cp", os.pathsep.join(str(jar) for jar in jars), "tla2sany.SANY", module]


def sany_problem(spec_dir: Path, module: str, java: str, jars: list[Path]) -> str | None:
    """Parse one module with SANY in ``spec_dir``; return the problem or None."""
    command = sany_command(java, jars, module)
    # SANY unpacks its standard modules below java.io.tmpdir; keep that under TMPDIR.
    with tempfile.TemporaryDirectory(prefix="specular-sany-") as scratch:
        try:
            result = subprocess.run(
                [command[0], f"-Djava.io.tmpdir={scratch}", *command[1:]],
                cwd=spec_dir,
                stdin=subprocess.DEVNULL,
                capture_output=True,
                text=True,
                errors="replace",
                timeout=SANY_TIMEOUT_S,
            )
        except subprocess.TimeoutExpired as exc:
            raise SanyUnavailable(f"SANY did not finish {module} within {SANY_TIMEOUT_S}s") from exc
        except OSError as exc:
            raise SanyUnavailable(f"cannot run SANY: {exc}") from exc
    output = result.stdout + result.stderr
    if "****** SANY" not in output:
        # Every SANY run prints its banner first; without it Java did not start SANY (e.g. a broken jar).
        first = next((line.strip() for line in output.splitlines() if line.strip()), f"exit {result.returncode}")
        raise SanyUnavailable(f"SANY did not start: {first}")
    # Some SANY releases exit 0 after semantic errors; their error count still shows them.
    if result.returncode == 0 and _SANY_ERRORS.search(output) is None:
        return None
    lines = [line.rstrip() for line in output.splitlines() if line.strip() and not line.startswith(_SANY_NOISE)]
    detail = "\n".join(f"    {line}" for line in lines[-20:]) or "    (no output)"
    rerun = f"cd {shlex.quote(str(spec_dir))} && {shlex.join(command)}"
    status = f"exit {result.returncode}" if result.returncode else "semantic errors"
    return (
        f"`spec/{module}` does not parse with SANY ({status}). "
        f"Fix the errors it reports; rerun the check with `{rerun}`:\n{detail}"
    )


def traces_collected(work: Path) -> bool:
    """Whether ``traces/`` holds at least one non-empty ``*.ndjson`` trace."""
    traces = work / TRACES_DIR
    if traces.is_dir() and not traces.is_symlink():
        for path in traces.rglob("*.ndjson"):
            try:
                if path.is_file() and path.stat().st_size > 0:
                    return True
            except OSError:
                continue
    return False


def handoff_limits(work: Path) -> list[str]:
    """Validation limits an accepted handoff carries into the target's summary."""
    return [] if traces_collected(work) else [TRACES_LIMIT]


def handoff_problems(work: Path, *, strict: bool, sany_optional: bool = False) -> list[str]:
    """Actionable problems with the required outputs in ``work``; empty when the handoff is valid.

    Raises SanyUnavailable when the modules cannot be parsed in this environment,
    unless ``sany_optional`` (the agent-side precheck) skips the parse instead.
    """
    from specular.confirmlib import _expected_mc_ids

    problems: list[str] = []
    for relative in required_files(strict=strict):
        path = work / relative
        if not path.is_file():
            problems.append(f"`{relative}` is missing: write {_HINTS[relative]}.")
        elif not _has_content(path):
            problems.append(f"`{relative}` is empty.")
    if strict:
        for relative in ADVISORY_DIRS:
            directory = work / relative
            if not directory.is_dir() or not any(path.is_file() for path in directory.rglob("*")):
                problems.append(f"`{relative}/` is missing or empty: write the harness sources it holds.")
    findings = work / "spec" / "findings.json"
    if _has_content(findings):
        _, errors = _expected_mc_ids(work / "spec")
        problems += [
            f"`spec/findings.json`: {error.removeprefix('invalid findings.json: ')} "
            "(see the validation skill's findings format)"
            for error in errors
        ]
    modules = [relative for relative in SANY_MODULES if _has_content(work / relative)]
    try:
        if modules:
            java, jars = sany_tools()
            for relative in modules:
                problem = sany_problem(work / "spec", Path(relative).name, java, jars)
                if problem is not None:
                    problems.append(problem)
    except SanyUnavailable:
        if not sany_optional:
            raise
    return problems


def rejection(problems: list[str], *, strict: bool) -> str:
    """The message that returns ``problems`` to the main session."""
    listed = "\n".join(f"- {problem}" for problem in problems)
    note = "" if strict else "\n\nRecommended outputs are not checked."
    return f"Required outputs are missing or invalid:\n\n{listed}{note}"
__SPECULAR_FILE_END__
cat > 'src/specular/output_index.py' <<'__SPECULAR_FILE_END__'
"""Deterministic, human-readable navigation for Specular run outputs.

The indexes are derived views only: pipeline, repair, resume, and confirmation
never consume them. The renderer is limited to fixed files and shallow
directory scans; it never walks runtime trees recursively.
"""

from __future__ import annotations

import html
import os
import secrets
from dataclasses import dataclass
from pathlib import Path
from urllib.parse import quote_from_bytes

from specular import confirm_first, output_contract
from specular.ci_init import BASELINE_FILENAME
from specular.notes import INDEX_FILENAME as NOTES_INDEX_FILENAME
from specular.notes import enabled as notes_enabled
from specular.notes import index_path

INDEX_FILENAME = "index.md"
BYOM_REPORT_FILENAME = "byom-modification-report.md"
PIPELINE_LOG_ENV = "SPECULAR_PIPELINE_LOG"
_NOT_AVAILABLE = "Not available"


@dataclass(frozen=True)
class TargetOutput:
    """One target row in a run index."""

    name: str
    work_dir: Path
    output_root: Path


def is_safe_target_name(name: str) -> bool:
    """Whether name can be used as one output-layout path component."""
    try:
        os.fsencode(name)
    except UnicodeError:
        return False
    candidate = Path(name)
    return (
        bool(name.strip())
        and name not in (".", "..")
        and not candidate.is_absolute()
        and candidate.parts == (name,)
        and not any(ord(character) < 32 for character in name)
    )


def _is_file(path: Path) -> bool:
    try:
        return not path.is_symlink() and path.is_file()
    except (OSError, UnicodeError):
        return False


def _is_file_under(root: Path, path: Path) -> bool:
    """Accept a file only when every component below root is non-symlink."""
    try:
        relative = path.relative_to(root)
    except ValueError:
        return False
    current = root
    try:
        if current.is_symlink():
            return False
        for part in relative.parts:
            current /= part
            if current.is_symlink():
                return False
        return current.is_file()
    except (OSError, UnicodeError):
        return False


def _is_dir_under(root: Path, path: Path) -> bool:
    """Accept a directory only when every component below root is non-symlink."""
    try:
        relative = path.relative_to(root)
    except ValueError:
        return False
    current = root
    try:
        if current.is_symlink():
            return False
        for part in relative.parts:
            current /= part
            if current.is_symlink():
                return False
        return current.is_dir()
    except (OSError, UnicodeError):
        return False


def _path_below_root_is_symlink_free(root: Path, path: Path) -> bool:
    """Lexically confine path to root and reject symlinks below that root."""
    normalized_root = Path(os.path.abspath(root))
    normalized_path = Path(os.path.abspath(path))
    try:
        relative = normalized_path.relative_to(normalized_root)
    except ValueError:
        return False
    current = normalized_root
    try:
        for part in relative.parts:
            current /= part
            if current.is_symlink():
                return False
    except (OSError, UnicodeError):
        return False
    return True


def _markdown_text(value: str) -> str:
    """One safe Markdown table/heading fragment."""
    one_line = " ".join(value.splitlines()).strip()
    one_line = one_line.encode("utf-8", errors="replace").decode("utf-8")
    escaped = html.escape(one_line, quote=False)
    return escaped.replace("\\", "\\\\").replace("|", "\\|").replace("[", "\\[").replace("]", "\\]")


def _relative_url(base: Path, target: Path) -> str:
    relative = os.path.relpath(target, start=base).replace(os.sep, "/")
    return quote_from_bytes(os.fsencode(relative), safe="/._~-")


def _link(label: str, target: Path, base: Path) -> str:
    return f"[{_markdown_text(label)}]({_relative_url(base, target)})"


def _document(label: str, target: Path, base: Path) -> str:
    if _is_file_under(base, target):
        return _link(label, target, base)
    return f"{_markdown_text(label)}: {_NOT_AVAILABLE}"


def _trace_coverage_description(work_dir: Path) -> str:
    description = "Which model actions real executions cover"
    if not _is_file_under(work_dir, work_dir / output_contract.TRACE_COVERAGE_FILE):
        return description
    headline = output_contract.trace_coverage_headline(work_dir)
    return f"{description}. {_markdown_text(headline)}" if headline else description


def _reproduction_files(work_dir: Path, finding_id: str) -> list[Path]:
    repro_dir = work_dir / "repro"
    if not _is_dir_under(work_dir, repro_dir):
        return []
    prefix = f"test_bug{finding_id}_"
    try:
        entries = sorted(repro_dir.iterdir(), key=lambda path: path.name)
    except OSError:
        return []
    return [path for path in entries if path.name.startswith(prefix) and _is_file_under(work_dir, path)]


def _confirmation_rows(work_dir: Path) -> list[str]:
    confirmation_dir = work_dir / "confirmation"
    if not _is_dir_under(work_dir, confirmation_dir):
        return []
    try:
        finding_dirs = sorted(confirmation_dir.iterdir(), key=lambda path: path.name)
    except OSError:
        return []

    rows: list[str] = []
    for finding_dir in finding_dirs:
        if finding_dir.name.startswith(".") or not _is_dir_under(work_dir, finding_dir):
            continue
        investigation = finding_dir / "investigation.md"
        debate = finding_dir / "debate.md"
        reproductions = _reproduction_files(work_dir, finding_dir.name)
        if not _is_file_under(work_dir, investigation) and not _is_file_under(work_dir, debate) and not reproductions:
            continue

        investigation_cell = (
            _link("Read", investigation, work_dir) if _is_file_under(work_dir, investigation) else _NOT_AVAILABLE
        )
        debate_cell = _link("Read", debate, work_dir) if _is_file_under(work_dir, debate) else _NOT_AVAILABLE
        reproduction_cell = (
            " · ".join(_link(path.name, path, work_dir) for path in reproductions) if reproductions else _NOT_AVAILABLE
        )
        rows.append(
            f"| {_markdown_text(finding_dir.name)} | {investigation_cell} | {debate_cell} | {reproduction_cell} |"
        )
    return rows


def render_target_index(name: str, work_dir: Path, *, pipeline_log: Path | None = None) -> str:
    """Render the approved human-facing target navigation."""
    spec_dir = work_dir / "spec"
    lines = [
        f"# {_markdown_text(name)} Results",
        "",
        "## Final Reports",
        "",
        (
            f"- {_document('Summary', work_dir / 'summary.md', work_dir)} "
            "— Results, validation limits, run details, and resource usage"
        ),
        (
            f"- {_document('Confirmation report', work_dir / 'confirmed-bugs.md', work_dir)} "
            "— Confirmation results and supporting evidence"
        ),
        (f"- {_document('Severity report', work_dir / 'bug-severity.md', work_dir)} — Impact assessment"),
    ]

    byom_report = work_dir / BYOM_REPORT_FILENAME
    if _is_file_under(work_dir, byom_report):
        lines.append(f"- {_document('BYOM modification report', byom_report, work_dir)} — Changes to supplied assets")
    scenario_report = work_dir / confirm_first.REPORT
    if _is_file_under(work_dir, scenario_report):
        lines.append(
            f"- {_document('Scenario confirmation report', scenario_report, work_dir)} "
            "— Phase 1 Scenarios confirmed before modeling"
        )
    ci_report = work_dir / "ci-report.md"
    if _is_file_under(work_dir, ci_report):
        lines.append(
            f"- {_document('Incremental CI report', ci_report, work_dir)} — Model update and verification results"
        )

    lines += [
        "",
        "> Availability means that a document exists. It does not imply review approval",
        "> or confirmation of every finding.",
        "",
        "## Supporting Analysis",
        "",
        "| Step | Document | What it contains |",
        "|---:|---|---|",
    ]
    # A single-session main session (unless SPECULAR_STRICT_OUTPUTS=on) writes the
    # advisory documents only when useful: omit absent ones, not "Not available".
    optional = not output_contract.strict() and _is_file_under(work_dir, work_dir / output_contract.MAIN_STATE_FILE)
    steps = (
        (
            (("Modeling brief", work_dir / "modeling-brief.md", False),),
            "System model, Scenarios, and proposed invariants",
        ),
        ((("Analysis report", work_dir / "analysis-report.md", True),), "Detailed source-code investigation"),
        (
            (
                ("Spec coverage", spec_dir / "brief-coverage.md", True),
                ("Instrumentation map", spec_dir / "instrumentation-spec.md", True),
            ),
            "How the analysis was translated into the model",
        ),
        (
            (("Trace coverage", work_dir / output_contract.TRACE_COVERAGE_FILE, True),),
            _trace_coverage_description(work_dir),
        ),
        ((("Validation changelog", spec_dir / "changelog.md", True),), "Model corrections and validation history"),
        ((("Model-checking report", spec_dir / "bug-report.md", False),), "Candidate findings from model checking"),
    )
    step = 0
    for documents, description in steps:
        shown = [
            _document(label, path, work_dir)
            for label, path, advisory in documents
            if not (optional and advisory and not _is_file_under(work_dir, path))
        ]
        if shown:
            step += 1
            lines.append(f"| {step} | {' · '.join(shown)} | {description} |")

    confirmation_rows = _confirmation_rows(work_dir)
    if confirmation_rows:
        lines += [
            "",
            "## Confirmation Details",
            "",
            "| Finding | Investigation | Discussion | Reproduction |",
            "|---|---|---|---|",
            *confirmation_rows,
        ]

    technical: list[str] = []
    models = [
        _link(path.name, path, work_dir)
        for path in (spec_dir / "base.tla", spec_dir / "MC.tla", spec_dir / "Trace.tla")
        if _is_file_under(work_dir, path)
    ]
    if models:
        technical.append(f"- TLA+ models: {' · '.join(models)}")
    harness_guide = work_dir / "harness" / "INSTRUMENTATION.md"
    if _is_file_under(work_dir, harness_guide):
        technical.append(f"- Harness guide: {_link('INSTRUMENTATION.md', harness_guide, work_dir)}")
    repair_ledger = spec_dir / "repair-ledger.md"
    if _is_file_under(work_dir, repair_ledger):
        technical.append(f"- Repair history: {_link('repair-ledger.md', repair_ledger, work_dir)}")
    notes_index = index_path(work_dir)
    if notes_enabled() and _is_file_under(work_dir, notes_index):
        technical.append(f"- Working notes: {_link(NOTES_INDEX_FILENAME, notes_index, work_dir)}")
    if technical:
        lines += ["", "## Technical Details", "", *technical]

    if pipeline_log is not None and _is_file(pipeline_log):
        lines += [
            "",
            "## Troubleshooting",
            "",
            f"- Full pipeline log: {_link('pipeline.log', pipeline_log, work_dir)}",
        ]

    return "\n".join(lines) + "\n"


def render_run_index(
    run_root: Path,
    targets: list[TargetOutput],
    *,
    summary: Path,
    pipeline_log: Path,
) -> str:
    """Render the intentionally minimal run-level target chooser."""
    lines = [
        "# Specular Run",
        "",
        "Select a target to browse its results or open its final reports directly.",
        "",
        "## Targets",
        "",
        "| Target | Results | Confirmation | Severity |",
        "|---|---|---|---|",
    ]
    for target in targets:
        target_index = target.work_dir / INDEX_FILENAME
        result = (
            _link("Open results", target_index, run_root)
            if _path_below_root_is_symlink_free(target.output_root, target_index) and _is_file(target_index)
            else _NOT_AVAILABLE
        )
        confirmation_report = target.work_dir / "confirmed-bugs.md"
        confirmation = (
            _link("Open report", confirmation_report, run_root)
            if _path_below_root_is_symlink_free(target.output_root, confirmation_report)
            and _is_file(confirmation_report)
            else _NOT_AVAILABLE
        )
        severity_report = target.work_dir / "bug-severity.md"
        severity = (
            _link("Open report", severity_report, run_root)
            if _path_below_root_is_symlink_free(target.output_root, severity_report) and _is_file(severity_report)
            else _NOT_AVAILABLE
        )
        lines.append(f"| {_markdown_text(target.name)} | {result} | {confirmation} | {severity} |")

    summary_cell = (
        _link("pipeline-summary.md", summary, run_root) if _is_file_under(run_root, summary) else _NOT_AVAILABLE
    )
    log_cell = (
        _link("pipeline.log", pipeline_log, run_root) if _is_file_under(run_root, pipeline_log) else _NOT_AVAILABLE
    )
    lines += [
        "",
        "## Run Status",
        "",
        f"- Final summary: {summary_cell}",
        f"- Full pipeline log: {log_cell}",
    ]
    baseline = run_root / BASELINE_FILENAME
    if _is_file_under(run_root, baseline):
        lines.append(
            f"- CI baseline: {_link('Registration and verification evidence', baseline, run_root)} (unverified)"
        )
    return "\n".join(lines) + "\n"


def _atomic_write_if_changed(path: Path, content: str) -> bool:
    """Publish a complete index, preserving the previous file on failure."""
    parent = path.parent
    parent.mkdir(parents=True, exist_ok=True)
    if parent.is_symlink() or not parent.is_dir():
        raise OSError(f"index parent is not a safe directory: {parent}")

    if _is_file(path):
        try:
            if path.read_text(encoding="utf-8") == content:
                return False
        except (OSError, UnicodeError):
            pass

    temporary = parent / f".{path.name}.{os.getpid()}.{secrets.token_hex(8)}.tmp"
    fd = os.open(temporary, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o666)
    try:
        handle = os.fdopen(fd, "w", encoding="utf-8")
    except BaseException:
        os.close(fd)
        temporary.unlink(missing_ok=True)
        raise
    try:
        with handle:
            handle.write(content)
            handle.flush()
            os.fsync(handle.fileno())
        os.replace(temporary, path)
    finally:
        temporary.unlink(missing_ok=True)
    return True


def write_target_index(
    name: str,
    work_dir: Path,
    *,
    output_root: Path,
    pipeline_log: Path | None = None,
) -> bool:
    """Create or refresh one target index. Returns whether bytes changed."""
    if not _path_below_root_is_symlink_free(output_root, work_dir):
        raise OSError(f"target output escapes its layout root or crosses a symlink: {work_dir}")
    if work_dir.exists() and (work_dir.is_symlink() or not work_dir.is_dir()):
        raise OSError(f"target output is not a safe directory: {work_dir}")
    content = render_target_index(name, work_dir, pipeline_log=pipeline_log)
    return _atomic_write_if_changed(work_dir / INDEX_FILENAME, content)


def write_run_index(
    run_root: Path,
    targets: list[TargetOutput],
    *,
    summary: Path,
    pipeline_log: Path,
) -> bool:
    """Create or refresh the run-level target chooser."""
    if run_root.exists() and (run_root.is_symlink() or not run_root.is_dir()):
        raise OSError(f"run output is not a safe directory: {run_root}")
    content = render_run_index(run_root, targets, summary=summary, pipeline_log=pipeline_log)
    return _atomic_write_if_changed(run_root / INDEX_FILENAME, content)
__SPECULAR_FILE_END__
cat > 'src/specular/persistent_findings.py' <<'__SPECULAR_FILE_END__'
"""Persistent, dependency-scoped records of unresolved findings.

The workflow decides semantic identity and premise applicability. This module
checks the recorded inputs and evidence, and never runs confirmation itself.
"""

from __future__ import annotations

import argparse
import contextlib
import hashlib
import json
import re
import secrets
import shutil
import stat
import subprocess
import sys
import time
from collections.abc import Collection
from pathlib import Path
from typing import Any

if __package__ in (None, ""):
    sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

from specular.snapshotlib import clean_git_environment

DIRECTORY = "spec/persistent-findings"
RECEIPTS = "spec/finding-reuse"
CONTEXT = "persistent-findings-context.json"
# A per-finding worker's proposal that failed validation. The dispatcher keeps
# the verdict and moves the proposal here; the finding is then not reusable.
SET_ASIDE_PROPOSAL = "issue.invalid.json"
LIVE = {"REPRODUCED", "ENV_LIMITED", "MASKED"}
INDEX = f"{DIRECTORY}/index.json"


class FindingsError(ValueError):
    """A persistent finding cannot be recorded or reused with these inputs."""


def _directory(root: Path, relative: str) -> Path:
    current = root
    for part in ("", *Path(relative).parts):
        current = current / part
        with contextlib.suppress(FileExistsError):
            current.mkdir()
        if not stat.S_ISDIR(current.lstat().st_mode):
            raise FindingsError(f"not a real findings directory: {current}")
    return current


def _regular_file(root: Path, relative: str) -> bool:
    current = root
    try:
        if not stat.S_ISDIR(current.lstat().st_mode):
            return False
        for part in Path(relative).parts:
            current /= part
            mode = current.lstat().st_mode
            if not (stat.S_ISREG(mode) or stat.S_ISDIR(mode)):
                return False
        return stat.S_ISREG(current.lstat().st_mode)
    except OSError:
        return False


def read_json(path: Path) -> dict[str, Any]:
    if not stat.S_ISREG(path.lstat().st_mode):
        raise FindingsError(f"not a regular findings record: {path}")
    value = json.loads(path.read_text())
    if not isinstance(value, dict):
        raise FindingsError(f"not a findings record: {path}")
    return value


def write_json(path: Path, value: object) -> None:
    temporary = path.with_name(f".{path.name}.{secrets.token_hex(8)}")
    with temporary.open("x") as stream:
        json.dump(value, stream, indent=2)
        stream.write("\n")
    temporary.replace(path)


def _source_revision(source: Path) -> str:
    try:
        result = subprocess.run(
            ["git", "-c", "core.fsmonitor=false", "-C", str(source), "rev-parse", "HEAD"],
            env=clean_git_environment(),
            capture_output=True,
            text=True,
            check=True,
        )
        return result.stdout.strip()
    except (OSError, subprocess.CalledProcessError):
        return "unversioned source; see dependency fingerprints"


def _id(value: object) -> str:
    if not isinstance(value, str) or re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9._-]*", value) is None or value == "index":
        raise FindingsError("invalid unresolved issue ID")
    return value


def _text(value: object, field: str) -> str:
    if not isinstance(value, str) or not value.strip():
        raise FindingsError(f"issue {field} must be nonempty text")
    return value


def _strings(value: object, field: str) -> list[str]:
    if not isinstance(value, list) or any(not isinstance(item, str) or not item.strip() for item in value):
        raise FindingsError(f"issue {field} must be a list of nonempty strings")
    return value


def _path(value: object) -> str:
    text = _text(value, "path")
    path = Path(text)
    if path.is_absolute() or not path.parts or any(part in {"..", ".git"} for part in path.parts):
        raise FindingsError("issue paths must be relative, without parent or Git metadata components")
    return path.as_posix()


def _bytes(root: Path, relative: str) -> bytes:
    relative = _path(relative)
    if not _regular_file(root, relative):
        raise FindingsError(f"missing or unsafe issue input: {relative}")
    return (root / relative).read_bytes()


def _digest(value: bytes) -> str:
    return hashlib.sha256(value).hexdigest()


def _record_path(fid: str) -> str:
    return f"{DIRECTORY}/{_id(fid)}.json"


def record_digest(work: Path, fid: str) -> str:
    return _digest(_bytes(work, _record_path(fid)))


def load(work: Path, fid: str) -> dict[str, Any]:
    record = json.loads(_bytes(work, _record_path(fid)))
    if (
        not isinstance(record, dict)
        or type(record.get("version")) is not int
        or record["version"] != 1
        or record.get("id") != fid
        or not isinstance(record.get("status"), str)
        or record["status"] not in LIVE
        or type(record.get("reusable")) is not bool
    ):
        raise FindingsError(f"{fid}: invalid unresolved issue record")
    for key in ("title", "cause", "trigger", "consequence", "origin_run", "source_revision"):
        _text(record.get(key), key)
    for key in ("sites", "actions", "invariants", "premises"):
        _strings(record.get(key), key)
    for key in ("dependencies", "evidence"):
        values = record.get(key)
        if not isinstance(values, list) or any(not isinstance(value, dict) for value in values):
            raise FindingsError(f"{fid}: invalid {key}")
    if not record["evidence"] or (record["reusable"] and not record["premises"]):
        raise FindingsError(f"{fid}: missing evidence or applicability premises")
    return record


def import_history(work: Path, previous: Path) -> None:
    """Make a supplied history searchable before source checkout completes."""
    work.mkdir(parents=True, exist_ok=True)
    _directory(work, "")
    if previous != work.resolve() and (previous / INDEX).exists():
        if (work / DIRECTORY).exists():
            # CI/BYOM may already have copied the same registry as an artifact.
            if index(work) != index(previous):
                raise FindingsError("current and supplied historical finding registries differ")
        else:
            for path in sorted((previous / DIRECTORY).rglob("*")):
                if path.is_dir() and not path.is_symlink():
                    continue
                relative = path.relative_to(previous).as_posix()
                content = _bytes(previous, relative)
                _directory(work, str(Path(relative).parent))
                (work / relative).write_bytes(content)
                (work / relative).chmod(path.stat().st_mode & 0o777)


def configure(
    work: Path, source: Path, run_id: str, previous: Path | None = None, *, fresh_context: bool = False
) -> None:
    """Bind explicit run inputs and import only the supplied unresolved records."""
    source = source.resolve()
    previous = previous.resolve() if previous is not None else None
    if previous == work.resolve():
        previous = None
    if not source.is_dir() or not run_id:
        raise FindingsError("persistent findings require a source directory and run ID")
    work.mkdir(parents=True, exist_ok=True)
    _directory(work, "")
    expected: dict[str, Any] = {
        "version": 1,
        "source": str(source),
        "run_id": run_id,
        "previous": str(previous) if previous else None,
    }
    if previous is not None and not previous.is_dir():
        raise FindingsError("supplied findings history is not a directory")
    restart_binding = False
    if (work / CONTEXT).exists():
        saved = read_json(work / CONTEXT)
        if saved.get("run_id") == run_id:
            changed = {key for key, value in expected.items() if saved.get(key) != value}
            if not changed and not fresh_context:
                return
            if changed and (not fresh_context or changed != {"source"}):
                raise FindingsError("persistent finding inputs changed within the same run")
            restart_binding = True
    if previous is not None and not restart_binding:
        import_history(work, previous)
    expected["inherited_records"] = {fid: record_digest(work, fid) for fid in index(work)}
    if (work / RECEIPTS).exists():
        _directory(work, RECEIPTS)
        shutil.rmtree(work / RECEIPTS)
    write_json(work / CONTEXT, expected)


def context(work: Path) -> tuple[Path, str, Path | None]:
    saved = json.loads(_bytes(work, CONTEXT))
    if not isinstance(saved, dict) or saved.get("version") != 1:
        raise FindingsError("invalid persistent finding context")
    source = Path(_text(saved.get("source"), "source"))
    run_id = _text(saved.get("run_id"), "run ID")
    previous = Path(saved["previous"]) if saved.get("previous") is not None else None
    if not source.is_absolute() or (previous is not None and not previous.is_absolute()):
        raise FindingsError("persistent finding context paths must be absolute")
    return source, run_id, previous


def _validate_origin(work: Path, record: dict[str, Any], run_id: str, previous: Path | None) -> None:
    if record["origin_run"] == run_id:
        return
    fid = record["id"]
    if previous is not None:
        if _bytes(work, _record_path(fid)) == _bytes(previous, _record_path(fid)):
            return
    elif (work / CONTEXT).exists():
        saved = read_json(work / CONTEXT)
        if saved.get("run_id") == run_id and saved.get("inherited_records", {}).get(fid) == record_digest(work, fid):
            return
    raise FindingsError(f"{fid}: historical issue differs from the prior published record")


def _dependency_bytes(dep: dict[str, Any], source: Path, work: Path) -> bytes:
    root = dep.get("root")
    if root not in ("source", "work"):
        raise FindingsError("issue dependency root must be source or work")
    path = _path(dep.get("path"))
    if root == "work" and (path.startswith(DIRECTORY + "/") or path.startswith(RECEIPTS + "/")):
        raise FindingsError("issue metadata cannot be a dependency of itself")
    content = _bytes(source if root == "source" else work, path)
    if "start" not in dep and "end" not in dep:
        return content
    # Literal, unique boundary lines avoid language-specific parsers and line
    # number drift. Include both boundaries in the fingerprint.
    start = _text(dep.get("start"), "dependency start")
    end = _text(dep.get("end"), "dependency end")
    if "\n" in start or "\n" in end:
        raise FindingsError("dependency boundaries must be single lines")
    lines = content.decode("utf-8").splitlines(keepends=True)
    starts = [i for i, line in enumerate(lines) if line.rstrip("\r\n") == start]
    ends = [i for i, line in enumerate(lines) if line.rstrip("\r\n") == end]
    if len(starts) != 1 or len(ends) != 1 or starts[0] > ends[0]:
        raise FindingsError(f"missing or ambiguous dependency boundaries: {path}")
    return "".join(lines[starts[0] : ends[0] + 1]).encode("utf-8")


def check(work: Path, source: Path, fid: str) -> list[str]:
    """Return invalidation reasons without loading evidence into the conversation."""
    record = load(work, fid)
    if record.get("reusable") is not True:
        return ["No complete dependency record; analyze this issue once before reuse."]
    if record.get("source") not in {"model-checking", "code-review"}:
        return ["Missing original discovery source; reanalysis required."]
    reasons: list[str] = []
    deps = record.get("dependencies")
    if not isinstance(deps, list) or not deps or not any(d.get("root") == "source" for d in deps):
        return ["Missing source dependency scope."]
    for dep in deps:
        try:
            if _digest(_dependency_bytes(dep, source, work)) != dep.get("sha256"):
                reasons.append(f"Changed {dep['root']} dependency: {dep['path']}")
        except (FindingsError, OSError, UnicodeError) as exc:
            reasons.append(str(exc))
    for evidence in record["evidence"]:
        try:
            if _digest(_bytes(work, evidence["path"])) != evidence["sha256"]:
                reasons.append(f"Changed historical evidence: {evidence['path']}")
        except (FindingsError, OSError) as exc:
            reasons.append(str(exc))
    return reasons


def index(work: Path) -> dict[str, Any]:
    if not (work / INDEX).exists():
        return {}
    value = json.loads(_bytes(work, INDEX))
    if not isinstance(value, dict):
        raise FindingsError("invalid unresolved issue index")
    return value


def rebuild_index(work: Path) -> None:
    summaries = {}
    for path in sorted((work / DIRECTORY).glob("*.json")):
        if path.name == "index.json":
            continue
        record = load(work, path.stem)
        summaries[record["id"]] = {
            key: record[key] for key in ("id", "title", "status", "sites", "actions", "invariants", "reusable")
        }
        summaries[record["id"]]["cause"] = record["cause"][:240]
    _directory(work, DIRECTORY)
    write_json(work / INDEX, summaries)


def lookup(work: Path, queries: list[str], *, limit: int = 5, offset: int = 0) -> list[dict[str, Any]]:
    if not 1 <= limit <= 20 or offset < 0:
        raise FindingsError("lookup limit must be 1..20 and offset must be nonnegative")
    terms = [term.casefold() for term in queries if term.strip()]
    scored = []
    for fid, summary in index(work).items():
        haystack = json.dumps(summary, ensure_ascii=False).casefold()
        score = sum(term in haystack for term in terms)
        if score or not terms:
            scored.append((score, fid, summary))
    scored.sort(key=lambda item: (-item[0], item[1]))
    results = []
    for _, _, summary in scored[offset : offset + limit]:
        summary = dict(summary)
        for field in ("sites", "actions", "invariants"):
            values = summary[field]
            summary[field] = sorted(values, key=lambda value: not any(t in value.casefold() for t in terms))[:5]
        results.append(summary)
    return results


def _prepare_issue(
    work: Path, source: Path, run_id: str, proposal: dict[str, Any], *, rewritten_work_ok: bool = False
) -> tuple[dict[str, Any], list[tuple[str, bytes, int]]]:
    fid = _id(proposal.get("id"))
    status = proposal.get("status")
    if not isinstance(status, str) or status not in LIVE:
        raise FindingsError("only REPRODUCED, ENV_LIMITED and MASKED issues are persisted")
    if (work / _record_path(fid)).exists():
        prior = load(work, fid)
        if prior["reusable"] and prior["origin_run"] != run_id and proposal.get("revises") != record_digest(work, fid):
            raise FindingsError(
                f"{fid}: ID already belongs to a historical issue; cite its record digest in revises or use a new ID"
            )
    revision = _source_revision(source)
    record: dict[str, Any] = {
        "version": 1,
        "id": fid,
        "status": status,
        "source": proposal.get("source", "unknown"),
        "origin_run": run_id,
        "source_revision": revision,
        "reusable": proposal.get("reusable", True),
    }
    if type(record["reusable"]) is not bool:
        raise FindingsError("issue reusable must be boolean")
    if record["reusable"] and record["source"] not in {"model-checking", "code-review"}:
        raise FindingsError("reusable findings require their original model-checking or code-review source")
    for key in ("title", "cause", "trigger", "consequence"):
        record[key] = _text(proposal.get(key), key)
    if len(record["title"]) > 160:
        raise FindingsError("issue title must be at most 160 characters")
    for key in ("sites", "actions", "invariants", "premises"):
        record[key] = _strings(proposal.get(key), key)
    deps = proposal.get("dependencies")
    if not isinstance(deps, list) or any(not isinstance(dep, dict) for dep in deps):
        raise FindingsError("issue dependencies must be a list of selectors")
    if record["reusable"] and (not record["premises"] or not any(d.get("root") == "source" for d in deps)):
        raise FindingsError("reusable issues require explicit premises and source dependencies")
    if (
        record["reusable"]
        and (record["actions"] or record["invariants"])
        and not any(d.get("root") == "work" for d in deps)
    ):
        raise FindingsError("issues linked to model actions/invariants require model dependencies")
    record["dependencies"] = []
    for index, dep in enumerate(deps, 1):
        try:
            content = _dependency_bytes(dep, source, work)
        except FindingsError as exc:
            # Parallel findings share work files (e.g. repro/go.mod); one
            # validated earlier may be rewritten by a later finding before the
            # run-end reconcile. Keep the issue without that fingerprint.
            if (
                rewritten_work_ok
                and dep.get("root") == "work"
                and str(exc).startswith("missing or ambiguous dependency boundaries")
            ):
                print(f"WARNING: {fid}: dependency {index}: {exc}; not fingerprinted", file=sys.stderr)
                continue
            raise FindingsError(f"{fid}: dependency {index}: {exc}") from exc
        record["dependencies"].append({**dep, "sha256": _digest(content)})
    evidence = _strings(proposal.get("evidence"), "evidence")
    if not evidence:
        raise FindingsError("issue evidence must not be empty")
    captured: list[tuple[str, bytes, int]] = []
    for name in evidence:
        name = _path(name)
        if name.startswith(DIRECTORY + "/") or name.startswith(RECEIPTS + "/"):
            raise FindingsError("fresh analysis must cite current evidence outside the issue registry")
        content = _bytes(work, name)
        if not content.strip():
            raise FindingsError(f"empty issue evidence: {name}")
        captured.append((name, content, (work / name).stat().st_mode & 0o777))
    destination = f"{DIRECTORY}/evidence/{fid}"
    record["evidence"] = [
        {
            "original": name,
            "path": f"{destination}/{name}",
            "sha256": _digest(content),
        }
        for name, content, _ in captured
    ]
    return record, captured


def _commit_issue(
    work: Path,
    prepared: tuple[dict[str, Any], list[tuple[str, bytes, int]]],
    *,
    rebuild: bool,
) -> dict[str, Any]:
    record, captured = prepared
    fid = record["id"]
    destination = f"{DIRECTORY}/evidence/{fid}"
    if (work / destination).exists():
        _directory(work, destination)
        shutil.rmtree(work / destination)
    for name, content, mode in captured:
        relative = f"{destination}/{name}"
        _directory(work, str(Path(relative).parent))
        (work / relative).write_bytes(content)
        (work / relative).chmod(mode)
    _directory(work, DIRECTORY)
    write_json(work / _record_path(fid), record)
    for suffix in (".json", ".md"):
        (work / RECEIPTS / f"{fid}{suffix}").unlink(missing_ok=True)
    if rebuild:
        rebuild_index(work)
    return record


def validate_issue_proposal(work: Path, proposal_path: Path, *, source_kind: str | None = None) -> dict[str, Any]:
    source, run_id, _ = context(work)
    proposal = read_json(proposal_path)
    if source_kind is not None:
        proposal["source"] = source_kind
    record, _ = _prepare_issue(work, source, run_id, proposal)
    return record


def record_issue(
    work: Path, source: Path, run_id: str, proposal: dict[str, Any], *, rebuild: bool = True
) -> dict[str, Any]:
    return _commit_issue(work, _prepare_issue(work, source, run_id, proposal), rebuild=rebuild)


def reuse_issue(work: Path, source: Path, run_id: str, fid: str, reason: str) -> dict[str, Any]:
    reason = _text(reason, "reuse reason")
    reasons = check(work, source, fid)
    if reasons:
        raise FindingsError(f"{fid}: reanalysis required: {'; '.join(reasons)}")
    record = load(work, fid)
    evidence = f"{RECEIPTS}/{fid}.md"
    finding: dict[str, Any] = {
        "id": fid,
        "status": record["status"],
        "evidence": evidence,
        "reuse": {
            "run_id": run_id,
            "record_sha256": _digest(_bytes(work, _record_path(fid))),
            "reason": reason,
        },
    }
    _directory(work, RECEIPTS)
    links = "\n".join(f"- [Historical evidence](../../{item['path']})" for item in record["evidence"])
    (work / evidence).write_text(
        f"# {fid}: {record['title']}\n\nStill unresolved; historical conclusion reused.\n\n"
        f"Status: {record['status']}\nOriginal run: {record['origin_run']}\n"
        f"Original source: {record['source_revision']}\nCurrent run: {run_id}\n\n"
        f"Applicability: {reason}\n\nPremises and evidence limits:\n"
        + "\n".join(f"- {premise}" for premise in record["premises"])
        + f"\n\n{links}\n"
    )
    finding["reuse"]["evidence_sha256"] = _digest(_bytes(work, evidence))
    write_json(work / RECEIPTS / f"{fid}.json", finding)
    return finding


def validate_reuse(work: Path, source: Path, run_id: str, finding: dict[str, Any], previous: Path | None) -> None:
    fid = _id(finding["id"])
    receipt = finding.get("reuse")
    record = load(work, fid)
    if (
        not isinstance(receipt, dict)
        or receipt.get("run_id") != run_id
        or receipt.get("record_sha256") != _digest(_bytes(work, _record_path(fid)))
        or finding["status"] != record["status"]
        or receipt.get("evidence_sha256") != _digest(_bytes(work, finding["evidence"]))
    ):
        raise FindingsError(f"{fid}: reuse receipt does not match this run, record and disposition")
    _text(receipt.get("reason"), "reuse reason")
    _validate_origin(work, record, run_id, previous)
    reasons = check(work, source, fid)
    if reasons:
        raise FindingsError(f"{fid}: reanalysis required: {'; '.join(reasons)}")


def merge_receipts(work: Path, record: dict[str, Any]) -> None:
    """Carry an explicitly checked old issue even when it was not rediscovered."""
    present = {
        finding["id"]: finding
        for finding in record["findings"]
        if isinstance(finding, dict) and isinstance(finding.get("id"), str)
    }
    for path in sorted((work / RECEIPTS).glob("*.json")):
        fid = _id(path.stem)
        finding = json.loads(_bytes(work, f"{RECEIPTS}/{path.name}"))
        if not isinstance(finding, dict) or finding.get("id") != fid:
            raise FindingsError("invalid issue reuse receipt")
        if fid not in present:
            record["findings"].append(finding)
            present[fid] = finding
        else:
            current = present[fid]
            if (
                "reuse" not in current
                and current.get("status") == finding.get("status")
                and isinstance(current.get("evidence"), str)
                and isinstance(finding.get("evidence"), str)
                and Path(current["evidence"]) == Path(finding["evidence"])
            ):
                current["reuse"] = finding.get("reuse")


def receipts(work: Path) -> list[dict[str, Any]]:
    result: dict[str, Any] = {"findings": []}
    merge_receipts(work, result)
    return list(result["findings"])


def confirmation_findings(work: Path, run_id: str) -> list[dict[str, Any]]:
    from specular.resource_summary import _confirmation_finding_statuses

    statuses = _confirmation_finding_statuses(_bytes(work, "confirmed-bugs.md").decode(), impact_only=False)
    if statuses is None:
        raise FindingsError("cannot read final confirmation dispositions")
    result = []
    for fid, status in statuses.items():
        evidence = "confirmed-bugs.md"
        discovery = "unknown"
        worker = f"confirmation/{_id(fid)}/verdict.json"
        if status in LIVE and _regular_file(work, worker):
            saved = read_json(work / worker)
            body = saved.get("body")
            if saved.get("status") == status and isinstance(body, str) and body.strip():
                match = re.search(r"(?m)^- \*\*Source\*\*: (MC|Code Review)\b", body)
                if match:
                    discovery = "model-checking" if match[1] == "MC" else "code-review"
                evidence = f"spec/finding-confirmation/{fid}.md"
                _directory(work, "spec/finding-confirmation")
                (work / evidence).write_text(f"# {fid}\n\nStatus: {status}\nRun: {run_id}\n\n{body}\n")
        result.append({"id": fid, "status": status, "evidence": evidence, "source": discovery})
    by_id = {finding["id"]: finding for finding in result}
    retained = receipts(work)
    for receipt in retained:
        source, context_run, previous = context(work)
        if context_run != run_id:
            raise FindingsError("confirmation and persistent findings belong to different runs")
        fid = receipt["id"]
        if fid in by_id and by_id[fid]["status"] in {"FIXED", "FALSE POSITIVE"}:
            continue
        if fid not in by_id or by_id[fid]["status"] != receipt["status"]:
            raise FindingsError(f"{fid}: reuse is missing from the final confirmation report")
        validate_reuse(work, source, run_id, receipt, previous)
        by_id[fid] = receipt
    return list(by_id.values())


def finalize_confirmation(work: Path, *, confirmed_ids: Collection[str] = ()) -> None:
    """Persist the report, refreshing only successful dispatcher results."""
    if not _regular_file(work, "confirmed-bugs.md"):
        return
    source, run_id, _ = context(work)
    reconcile(work, source, run_id, confirmation_findings(work, run_id), confirmed_ids=confirmed_ids)


def reused_body(work: Path, fid: str) -> str:
    record = load(work, fid)
    source = "MC" if record["source"] == "model-checking" else "Code Review"
    return (
        f"- **Source**: {source}\n"
        f"- **Novelty**: KNOWN (cite: run/{record['origin_run']}/{fid}; fix-status: unfixed)\n\n"
        f"## Description\n{record['cause']}\n\n## Trigger scenario\n{record['trigger']}\n\n"
        f"## Reproduction result\nStill unresolved; historical conclusion reused. {record['consequence']}\n"
        f"Evidence and limits: [{fid}]({RECEIPTS}/{fid}.md)\n"
    )


def _set_aside_warning(work: Path, fid: str, message: str) -> None:
    """Report a skipped registration without failing the run."""
    print(f"WARNING: {message}", file=sys.stderr, flush=True)
    with contextlib.suppress(OSError):
        timestamp = time.strftime("%Y-%m-%d %H:%M:%S UTC", time.gmtime())
        with (work / f"confirmation/{_id(fid)}/error.txt").open("a", encoding="utf-8") as stream:
            stream.write(f"\n=== Warning at {timestamp} ===\n{message}\n")


def _unanalyzed_proposal(fid: str, finding: dict[str, Any], cause: str) -> dict[str, Any]:
    return {
        "id": fid,
        "status": finding["status"],
        "source": finding.get("source", "unknown"),
        "title": fid,
        "cause": cause,
        "trigger": "See confirmation evidence.",
        "consequence": "See confirmation evidence.",
        "sites": [],
        "actions": [],
        "invariants": [],
        "premises": [],
        "dependencies": [],
        "evidence": [finding["evidence"]],
        "reusable": False,
    }


def reconcile(
    work: Path, source: Path, run_id: str, findings: list[dict[str, Any]], *, confirmed_ids: Collection[str] = ()
) -> None:
    """Publish only current unresolved entries; fixed/dismissed entries are deleted."""
    live = {finding["id"]: finding for finding in findings if finding["status"] in LIVE}
    prepared: list[tuple[dict[str, Any], list[tuple[str, bytes, int]]]] = []
    binding = read_json(work / CONTEXT) if _regular_file(work, CONTEXT) else {}
    inherited = (
        binding.get("inherited_records", {})
        if binding.get("run_id") == run_id and binding.get("source") == str(source.resolve())
        else {}
    )
    for fid, finding in live.items():
        if "reuse" in finding:
            continue  # The original record/evidence stays byte-identical.
        registered = load(work, fid) if (work / _record_path(fid)).exists() else None
        proposal_path = f"spec/issue-input/{_id(fid)}.json"
        worker_path = f"confirmation/{fid}/issue.json"
        refreshed = fid in confirmed_ids and (work / worker_path).exists()
        if refreshed or not (work / proposal_path).exists():
            proposal_path = worker_path
        # Invalid reuse metadata costs a future reanalysis, not this run's result.
        set_aside = not (work / proposal_path).exists() and (work / f"confirmation/{fid}/{SET_ASIDE_PROPOSAL}").exists()
        # A fresh source binding can inherit records with the same run ID.
        if (
            registered is not None
            and registered["origin_run"] == run_id
            and registered["reusable"]
            and inherited.get(fid) != record_digest(work, fid)
        ):
            # A successfully dispatched confirmation may replace its old
            # dependencies using the worker's new proposal, and a violation
            # that kept its verdict through a repair follows the repaired
            # model. Other findings still reject stale proposals that merely
            # rehash changed inputs.
            if (
                not refreshed
                and not set_aside
                and (registered["status"] != finding["status"] or check(work, source, fid))
            ):
                raise FindingsError(f"{fid}: recorded conclusion changed; reanalyze and record it again")
        if (work / proposal_path).exists():
            proposal = json.loads(_bytes(work, proposal_path))
            if not isinstance(proposal, dict) or proposal.get("id") != fid:
                raise FindingsError(f"{fid}: invalid issue proposal")
            # A changed verdict may introduce different consequences/premises.
            # Keep it visible but do not reuse stale worker metadata.
            if proposal.get("status") != finding["status"]:
                proposal["reusable"] = False
            proposal["status"] = finding["status"]
            if finding.get("source") in {"model-checking", "code-review"}:
                proposal["source"] = finding["source"]
            proposal["evidence"] = list(dict.fromkeys([finding["evidence"], *proposal.get("evidence", [])]))
            prepared.append(_prepare_issue(work, source, run_id, proposal, rewritten_work_ok=True))
        elif set_aside:
            if registered is not None and registered["origin_run"] != run_id:
                # A shared local ID does not establish issue identity: never
                # replace another run's record (or its evidence) on that basis.
                _set_aside_warning(
                    work,
                    fid,
                    f"{fid}: kept the existing record from run {registered['origin_run']}; this run's "
                    "confirmation is not registered because its issue metadata failed validation",
                )
                continue
            proposal = _unanalyzed_proposal(fid, finding, "Issue metadata failed validation; reanalysis required.")
            prepared.append(_prepare_issue(work, source, run_id, proposal))
        elif (work / _record_path(fid)).exists() and load(work, fid)["origin_run"] == run_id:
            registered = load(work, fid)
            if registered["status"] != finding["status"] or (registered["reusable"] and check(work, source, fid)):
                raise FindingsError(f"{fid}: current issue record needs updating after analysis")
            if not any(
                item["original"] == finding["evidence"] and item["sha256"] == _digest(_bytes(work, finding["evidence"]))
                for item in registered["evidence"]
            ):
                raise FindingsError(f"{fid}: issue record does not contain the current confirmation evidence")
        else:
            if registered is not None and registered["reusable"]:
                raise FindingsError(f"{fid}: fresh reanalysis requires updated issue metadata or a valid reuse receipt")
            # Older outputs remain searchable but do not acquire invented
            # dependency scopes or automatically become eligible for reuse.
            prepared.append(
                _prepare_issue(
                    work,
                    source,
                    run_id,
                    _unanalyzed_proposal(
                        fid, finding, "Prior confirmation lacks a dependency record; reanalysis required."
                    ),
                )
            )
    for issue in prepared:
        _commit_issue(work, issue, rebuild=False)
    resolved = {finding["id"] for finding in findings if finding["status"] in {"FIXED", "FALSE POSITIVE"}}
    for path in (work / DIRECTORY).glob("*.json"):
        if path.name != "index.json" and path.stem in resolved:
            fid = _id(path.stem)
            path.unlink()
            evidence = f"{DIRECTORY}/evidence/{fid}"
            if (work / evidence).exists():
                _directory(work, evidence)
                shutil.rmtree(work / evidence)
            for suffix in (".json", ".md"):
                (work / RECEIPTS / f"{fid}{suffix}").unlink(missing_ok=True)
    rebuild_index(work)
    proposals = "spec/issue-input"
    if (work / proposals).exists():
        _directory(work, proposals)
        shutil.rmtree(work / proposals)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(prog="specular findings", description="Look up and reuse persistent findings.")
    parser.add_argument("--work", required=True, type=Path, help="target's .specular-output directory")
    parser.add_argument("--source", type=Path, help="source directory, required for init")
    parser.add_argument("--run-id", help="run identity, required for init")
    parser.add_argument("--previous", type=Path, help="optional prior .specular-output directory for init")
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("init", help="bind run inputs and import supplied historical records")
    search = commands.add_parser("lookup", help="return a small page of matching summaries")
    search.add_argument("--query", action="append", default=[])
    search.add_argument("--limit", type=int, default=5)
    search.add_argument("--offset", type=int, default=0)
    for name in ("show", "check", "reuse"):
        sub = commands.add_parser(name)
        sub.add_argument("--id", required=True)
        if name == "reuse":
            sub.add_argument("--reason", required=True, help="same mechanism/consequence and unchanged premises")
    for name, help_text in (
        ("validate", "validate an issue proposal without changing the registry"),
        ("record", "capture a completed issue and its selected dependencies/evidence"),
    ):
        save = commands.add_parser(name, help=help_text)
        save.add_argument("--input", required=True, type=Path)
    args = parser.parse_args(argv)
    try:
        work = args.work.absolute()
        if args.command != "init" and any(value is not None for value in (args.source, args.run_id, args.previous)):
            raise FindingsError("--source, --run-id and --previous are inputs to init")
        result: object
        if args.command == "init":
            if args.source is None or args.run_id is None:
                raise FindingsError("init requires --source and --run-id")
            configure(work, args.source, args.run_id, args.previous)
            result = {"run_id": args.run_id, "work": str(work)}
        elif args.command == "lookup":
            result = lookup(work, args.query, limit=args.limit, offset=args.offset)
        elif args.command == "show":
            result = {**load(work, args.id), "record_sha256": record_digest(work, args.id)}
        else:
            source, run_id, previous = context(work)
            if args.command == "check":
                result = {"id": args.id, "reanalysis_reasons": check(work, source, args.id)}
            elif args.command == "reuse":
                # Check baseline provenance before publishing the receipt.
                historical = load(work, args.id)
                _validate_origin(work, historical, run_id, previous)
                result = reuse_issue(work, source, run_id, args.id, args.reason)
            elif args.command == "validate":
                saved = validate_issue_proposal(work, args.input)
                result = {"id": saved["id"], "status": saved["status"], "valid": True}
            else:
                saved = record_issue(work, source, run_id, read_json(args.input))
                result = {"id": saved["id"], "status": saved["status"], "record": _record_path(saved["id"])}
        print(json.dumps(result, ensure_ascii=False, indent=2))
        return 0
    except (OSError, ValueError, KeyError, TypeError) as exc:
        print(f"Issue reuse unavailable: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
__SPECULAR_FILE_END__
cat > 'src/specular/phaselib.py' <<'__SPECULAR_FILE_END__'
#!/usr/bin/env python3
"""Specular phase launchers — Python framework (port of scripts/launch/launch_*.sh).

Each historical `launch_<phase>.sh` spawns one agent per target: parse args,
check prerequisites, build a per-phase prompt that defers to a skill, run the
agent adapter (throttled, in the background), then summarize. This module folds
that shared skeleton into one `Phase` base + a small subclass per phase, so the
`launch_<phase>.sh` scripts become thin shims (`exec python3 phaselib.py <phase>`).

Behavior is a faithful port of the original bash launchers; the phase logic is
covered by tests/unit and the end-to-end CLI chain by tests/e2e.

Usage:  python3 phaselib.py <phase> [options] "<target>" [...]
"""

from __future__ import annotations

import contextlib
import json
import locale
import os
import re
import secrets
import signal
import stat
import subprocess
import sys
import threading
import time
from collections.abc import Callable, Iterator, MutableMapping
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any, TypedDict

if __package__ in (None, ""):
    sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
    # The launch shims execute this file by path. Later, bug confirmation
    # imports ``specular.phaselib`` from worker modules; keep both names bound to
    # this module so process-local launcher state is shared rather than copied.
    sys.modules["specular.phaselib"] = sys.modules[__name__]
import specular.progress as progress
from specular import brief as modeling_brief
from specular import output_contract, policy_recovery, quota, rename_check, resumelib, tlc_tasks
from specular.adapters.utils.policy import POLICY_BLOCKED_RC
from specular.adapters.utils.sandbox import warn_unsupported as warn_unsandboxed_agents
from specular.adapters.utils.transient import AUTH_REFRESH_FAILURE_RC, TRANSIENT_FAILURE_RC
from specular.agent_config import codex_profile_name_error
from specular.context_control import CONFIRMATION_YIELD_RC, CONTEXT_CONTROL_PHASES
from specular.notes import notes_section
from specular.output_index import BYOM_REPORT_FILENAME, PIPELINE_LOG_ENV, is_safe_target_name, write_target_index
from specular.policy_recovery import Ladder, Step
from specular.prompts import render
from specular.resource_summary import (
    RESOURCE_INVOCATION_ENV,
    RESOURCE_PHASE_ENV,
    RESOURCE_ROOT_ENV,
    ResourceInvocationRecorder,
    findings_fragment_issue,
    invalidate_summary,
    publish_findings_summary,
)
from specular.rules import rules_block, with_rules
from specular.skill_refs import materialize_skill_refs, prompt_skill_ids
from specular.snapshotlib import (
    SNAPSHOT_MODE_ENV,
    SOURCE_MAP,
    SnapshotError,
    load_sources,
    sanitize_snapshot_git_environment,
)
from specular.tlc_resources import (
    MEMORY_LIMIT_ENV,
    RUN_POLICY_FILENAME,
    SCOPE_ENV,
    WORKER_LIMIT_ENV,
    ResourceError,
    load_run_policy,
    parse_memory_limit,
    parse_worker_limit,
)

SCRIPT_DIR = Path(__file__).resolve().parent  # src/specular
SPECULAR_ROOT = SCRIPT_DIR.parent.parent
# the launch_*.sh shims and the agent adapters stay under scripts/launch/
LAUNCH_DIR = SPECULAR_ROOT / "scripts" / "launch"
AGENT_TERMINATION_GRACE_SECONDS = 2.0
MAX_DEBATE_ROUNDS = 5
DEFAULT_POLICY_RETRIES = 40
DEFAULT_TRANSIENT_RESUMES = 20
# A credential-refresh race clears on the next attempt; a dead login does not,
# so it must fail in bounded time instead of using the full transient budget.
AUTH_REFRESH_RESUMES = 2
TRANSIENT_RESUME_BACKOFF_MAX_SECONDS = 60.0
BYOM_PATH_ENV = "SPECULAR_BYOM_PATH"

_RESOURCE_RECORDER: ResourceInvocationRecorder | None = None


def _byom_path() -> Path | None:
    raw = os.environ.get(BYOM_PATH_ENV)
    return Path(raw) if raw else None


def _resource_start_target(name: str, work_dir: Path) -> None:
    if _RESOURCE_RECORDER is not None:
        try:
            _RESOURCE_RECORDER.start_target(name, work_dir)
        except (OSError, UnicodeError, ValueError) as exc:
            print(f"WARNING: resource summary for {name}: {exc}", file=sys.stderr)


def _resource_note_agent(
    work_dir: Path,
    log_file: Path,
    *,
    attempt: int = 1,
    archived_usage_path: Path | None = None,
) -> None:
    if _RESOURCE_RECORDER is not None:
        try:
            _RESOURCE_RECORDER.note_agent(
                work_dir,
                log_file.with_suffix(".usage.json"),
                attempt=attempt,
                archived_usage_path=archived_usage_path,
            )
        except (OSError, UnicodeError, ValueError) as exc:
            print(f"WARNING: resource summary for {work_dir}: {exc}", file=sys.stderr)


def _resource_forget_agent(work_dir: Path, log_file: Path) -> None:
    """Drop a noted invocation whose agent never started; it has no usage to account for."""
    if _RESOURCE_RECORDER is not None:
        try:
            _RESOURCE_RECORDER.forget_agent(work_dir, log_file.with_suffix(".usage.json"))
        except (OSError, UnicodeError, ValueError) as exc:
            print(f"WARNING: resource summary for {work_dir}: {exc}", file=sys.stderr)


def _resource_note_policy(work_dir: Path, event: str) -> None:
    if _RESOURCE_RECORDER is not None:
        try:
            _RESOURCE_RECORDER.note_policy(work_dir, event)
        except (OSError, UnicodeError, ValueError) as exc:
            print(f"WARNING: resource summary for {work_dir}: {exc}", file=sys.stderr)


def _resource_pause_target(name: str) -> None:
    if _RESOURCE_RECORDER is not None:
        try:
            _RESOURCE_RECORDER.pause_target(name)
        except (OSError, UnicodeError, ValueError) as exc:
            print(f"WARNING: resource summary for {name}: {exc}", file=sys.stderr)


def _resource_finish_target(name: str) -> None:
    if _RESOURCE_RECORDER is not None:
        try:
            _RESOURCE_RECORDER.finish_target(name)
        except (OSError, UnicodeError, ValueError) as exc:
            print(f"WARNING: resource summary for {name}: {exc}", file=sys.stderr)


@dataclass
class PolicyRetryState:
    """Retry cursor and exact native session for one logical agent turn."""

    policy_attempt: int = 0
    transient_attempt: int = 0
    invocation_attempt: int = 0
    resume_state: Path | None = None
    retry_reason: str = "fresh"
    # Recovery-ladder position, and the step the next invocation takes.
    ladder: Ladder = field(default_factory=Ladder)
    policy_step: Step | None = None
    _lock: Any = field(default_factory=threading.Lock, init=False, repr=False, compare=False)


@dataclass(frozen=True)
class _LaunchRequest:
    """One scheduler request with a single logical-turn retry ledger."""

    target: str
    rate_limit_attempt: int = 1
    policy_attempt: int = 0
    transient_attempt: int = 0
    invocation_attempt: int = 1
    retry_reason: str = "fresh"
    ready_at: float = 0.0
    policy_step: Step | None = None


@dataclass(frozen=True)
class _ReviewRetry:
    """How a policy-stopped review invocation continues."""

    retry: bool
    step: Step | None
    policy_attempt: int  # budget units spent once the retry starts
    compaction_failed: bool = False


@dataclass
class _PolicyTlcWait:
    """A policy-stopped turn whose running TLC tasks the scheduler lets finish."""

    agent: progress.RunningAgent
    deadline: float
    next_check: float
    retry_dropped: bool = False


_POLICY_RECOVERY_NOTE = """

## Continue After Provider Policy Interruption

The previous invocation was interrupted because the provider blocked a response under its content policy. Continue the same legitimate formal-verification task from the existing workspace. Inspect and preserve completed work, rephrase the blocked portion in neutral formal-verification terms, and complete every required deliverable for this phase. Do not repeat work that is already complete.
"""

_SESSION_RESUME_PROMPT = """Continue the current Specular task from this exact session. The previous invocation was interrupted by a temporary provider, capacity, or transport failure. Preserve completed work, inspect the current workspace, and finish every remaining deliverable. Do not restart completed analysis."""

_MANUAL_SESSION_RESUME_PROMPT = """Continue the current Specular task from this exact session. The previous run ended before this work was accepted. Inspect the latest failure for this task in the pipeline log (`$SPECULAR_PIPELINE_LOG` when set) and any relevant `error.txt`. If artifact validation failed, fix the reported issues and recheck the required deliverables before submitting again; do not merely repeat the previous response. Preserve completed work, inspect the current workspace, and finish every remaining deliverable. Do not restart completed analysis."""

_POLICY_SESSION_RESUME_PROMPT = """Continue the same legitimate formal-verification task from this exact session. The previous response was interrupted by the provider's content policy. Preserve completed work, rephrase the interrupted portion in neutral formal-verification terms, and finish every remaining deliverable without restarting the phase."""

_POLICY_COMPACTED_RESUME_PROMPT = """Continue the same legitimate formal-verification task from this exact session. Its context was compacted after the provider's content policy interrupted a response. Preserve completed work, re-read the workspace files you need, rephrase the interrupted portion in neutral formal-verification terms, and finish every remaining deliverable without restarting the phase."""


def _policy_recovery_prompt(prompt: str) -> str:
    """Change a blocked request while retaining its phase contract."""
    return prompt.rstrip() + _POLICY_RECOVERY_NOTE


def _policy_runtime_files(log_file: Path, *extra: Path) -> list[Path]:
    """Launcher-owned files of one agent turn that never show agent progress."""
    return [
        log_file,
        _last_message_path(log_file),
        log_file.with_suffix(".activity.jsonl"),
        log_file.with_suffix(".raw.json"),
        log_file.with_suffix(".usage.json"),
        _resume_state_path(log_file),
        policy_recovery.compaction_receipt(log_file),
        policy_recovery.compaction_log(log_file),
        *extra,
    ]


def _policy_compaction_archives(log_file: Path) -> tuple[Path, Path]:
    """Pseudo paths whose ``.attempt-N`` archives hold this turn's compaction receipts."""
    return policy_recovery.compaction_receipt(log_file), policy_recovery.compaction_log(log_file)


def _policy_plan(
    ladder: Ladder,
    *,
    spent: int,
    budget: int,
    resume_state: Path | None,
    adapter_name: str,
    codex_profile: str | None,
    snapshot: Callable[[], policy_recovery.Snapshot],
) -> Step | None:
    """The ladder's next step after a policy block; None ends recovery."""
    return ladder.plan(
        spent=spent,
        budget=budget,
        session=resume_state is not None and resume_state.is_file(),
        # `codex app-server` cannot select a Codex profile (native_compaction).
        can_compact=policy_recovery.can_compact(adapter_name) and not (adapter_name == "codex" and codex_profile),
        snapshot=snapshot,
    )


def _policy_retry_note(step: Step | None, ladder: Ladder) -> str:
    return f": {policy_recovery.step_label(step, ladder)}" if step is not None else ""


def _policy_stop_note(ladder: Ladder) -> str:
    if not ladder.stalled_out():
        return ""
    return (
        f"; stopping recovery: {policy_recovery.STALLED_CONVERSATION_LIMIT} fresh conversations "
        "in a row changed no workspace file"
    )


# A content-policy stop ends an agent turn, not the TLC tasks that turn started.
# Before the retry or teardown, wait for them as long as one wait_tlc call could
# have: long enough for typical checks to leave their results on disk, without
# holding the run indefinitely on a task with a long or disabled time budget.
POLICY_TLC_WAIT_SECONDS: float = tlc_tasks.MAX_WAIT_SECONDS
# Worker threads never see the main thread's Ctrl-C; this ends their waits instead.
_POLICY_TLC_WAIT_CANCEL = threading.Event()


class PolicyTlcWaitCancelled(BaseException):
    """The run was interrupted while a worker thread waited for its TLC tasks."""


@contextlib.contextmanager
def cancel_policy_tlc_waits_on_interrupt() -> Iterator[None]:
    """End worker threads' policy TLC waits when the code joining them is interrupted.

    Enter it inside a thread pool's ``with`` so it runs before the pool joins.
    """
    _POLICY_TLC_WAIT_CANCEL.clear()
    try:
        yield
    except (KeyboardInterrupt, SystemExit):
        _POLICY_TLC_WAIT_CANCEL.set()
        raise


def _wait_policy_tlc(name: str, work_dir: Path, log: Path) -> None:
    """Wait (bounded) for the running TLC tasks owned by a policy-stopped turn."""
    if _POLICY_TLC_WAIT_CANCEL.is_set():
        raise PolicyTlcWaitCancelled
    live = tlc_tasks.live_owned_tasks(work_dir, log)
    if not live:
        return
    print(f"[{_ts()}] {name}: waiting for {len(live)} running TLC task(s) to finish before continuing", flush=True)
    left = tlc_tasks.wait_owned_tasks(work_dir, log, POLICY_TLC_WAIT_SECONDS, _POLICY_TLC_WAIT_CANCEL)
    if _POLICY_TLC_WAIT_CANCEL.is_set():
        # Do not start another attempt; the caller's cleanup stops what is left.
        print(f"[{_ts()}] {name}: TLC wait cancelled by the interrupt", flush=True)
        raise PolicyTlcWaitCancelled
    print(f"[{_ts()}] {name}: TLC wait over ({len(left)} task(s) still running)", flush=True)


def _parse_policy_retries(raw: str) -> int:
    """Parse a continuation count shared by pipeline, phases, and reviews."""
    if not re.fullmatch(r"[0-9]+", raw):
        raise ValueError("expected a non-negative integer")
    return int(raw)


def _parse_transient_resumes(raw: str) -> int:
    """Parse a transient native-session continuation count."""
    if not re.fullmatch(r"[0-9]+", raw):
        raise ValueError("expected a non-negative integer")
    return int(raw)


def _resume_state_path(log_file: Path) -> Path:
    return log_file.with_suffix(".resume.json")


def _attempt_path(path: Path, attempt: int) -> Path:
    return path.with_name(f"{path.stem}.attempt-{attempt}{path.suffix}")


def _archive_attempt(paths: tuple[Path, ...], attempt: int) -> dict[Path, Path]:
    """Keep failed invocation evidence before an adapter truncates its logs."""
    archived: dict[Path, Path] = {}
    for path in paths:
        if path.is_file():
            destination = _attempt_path(path, attempt)
            try:
                os.replace(path, destination)
            except OSError:
                continue
            archived[path] = destination
    return archived


def _clear_attempt_archives(paths: tuple[Path, ...]) -> None:
    """Drop stale retry evidence when a new logical turn reuses its log path."""
    for path in paths:
        for archived in path.parent.glob(f"{path.stem}.attempt-*{path.suffix}"):
            with contextlib.suppress(OSError):
                archived.unlink()


def _clear_resume_state(path: Path) -> None:
    """Remove an earlier logical turn's exact-session binding or fail closed."""
    try:
        path.unlink()
    except FileNotFoundError:
        return
    except OSError as exc:
        raise RuntimeError(f"cannot clear stale resume state {path}: {exc}") from exc
    try:
        path.lstat()
    except FileNotFoundError:
        return
    except OSError as exc:
        raise RuntimeError(f"cannot verify cleared resume state {path}: {exc}") from exc
    raise RuntimeError(f"stale resume state still exists after removal: {path}")


def _seed_resume_state(source: Path, destination: Path) -> None:
    """Bind a new logical turn to an earlier turn's exact native session."""
    try:
        info = source.lstat()
    except OSError as exc:
        raise RuntimeError(f"cannot continue native session from {source}: {exc}") from exc
    if not stat.S_ISREG(info.st_mode):
        raise RuntimeError(f"unsafe native session state: {source}")
    temporary = destination.with_name(f".{destination.name}.{os.getpid()}.{secrets.token_hex(4)}.tmp")
    try:
        temporary.write_bytes(source.read_bytes())
        os.replace(temporary, destination)
    finally:
        with contextlib.suppress(FileNotFoundError):
            temporary.unlink()


def _transient_resume_delay(attempt: int) -> float:
    """Short bounded backoff; attempt is the 1-based resume number."""
    return min(TRANSIENT_RESUME_BACKOFF_MAX_SECONDS, float(2 ** min(attempt + 1, 6)))


def _transient_resume_limit(rc: int, transient_resumes: int) -> int | None:
    """Session-resume budget for a retryable adapter status, else None.

    Both statuses resume the exact session and share one transient cursor. A
    credential-refresh failure is retried only while that cursor is below its
    small cap, so a turn never spends more than the cap on a dead login.
    """
    if rc == TRANSIENT_FAILURE_RC:
        return transient_resumes
    if rc == AUTH_REFRESH_FAILURE_RC:
        return min(transient_resumes, AUTH_REFRESH_RESUMES)
    return None


def _transient_failure_label(rc: int) -> str:
    return "credential refresh failure" if rc == AUTH_REFRESH_FAILURE_RC else "temporary provider failure"


def _retry_prompt(original: str, reason: str, *, resumable: bool, manual_extra: str = "") -> str:
    """The exact prompt an invocation sends: fresh, replayed, or a continuation.

    Every launcher (phase agents, reviews, blocking confirmation turns) writes
    its prompt file through here, so the pinned rules block (specular.rules) is
    prepended exactly once to every fresh, replayed, and continuation prompt.
    """
    return with_rules(_select_retry_prompt(original, reason, resumable=resumable, manual_extra=manual_extra))


def _policy_turn_prompt(
    original: str,
    reason: str,
    *,
    resumable: bool,
    manual_extra: str = "",
    step: Step | None = None,
    ladder: Ladder | None = None,
) -> str:
    """``_retry_prompt`` with the recovery ladder's step-specific wording.

    A compaction step continues its compacted session. A prompt that restarts
    a conversation inside recovery (a fresh conversation, or a replay before
    any session was recorded) carries the recovery note and, from the second
    fresh conversation on, a research-context note. A manual resume of a fresh
    conversation that never recorded its session replays that same prompt.
    """
    if step is Step.COMPACT and resumable:
        return with_rules(_POLICY_COMPACTED_RESUME_PROMPT)
    if ladder is None or ladder.conversation == 0 or resumable or reason not in {"policy", "manual"}:
        return _retry_prompt(original, reason, resumable=resumable, manual_extra=manual_extra)
    return with_rules(_policy_recovery_prompt(original) + ladder.research_context())


def _select_retry_prompt(original: str, reason: str, *, resumable: bool, manual_extra: str = "") -> str:
    if not resumable:
        return _policy_recovery_prompt(original) if reason == "policy" else original
    if reason == "policy":
        return _POLICY_SESSION_RESUME_PROMPT
    if reason == "manual":
        return _MANUAL_SESSION_RESUME_PROMPT + manual_extra
    if reason in {"rate_limit", "transient"}:
        return _SESSION_RESUME_PROMPT
    return original


def _system_prompt_path(prompt_file: Path) -> Path:
    """Sidecar holding the pinned rules for the adapter's system prompt."""
    return prompt_file.with_name(f"{prompt_file.stem}.system{prompt_file.suffix}")


def _system_prompt_argv(prompt_file: Path) -> list[str]:
    """Write the rules beside ``prompt_file`` and return the adapter flag.

    The flag is repeated on every invocation of a logical turn, including
    native-session resumes, so adapters whose CLI rebuilds its system prompt
    after compaction keep the rules. ``SPECULAR_RULES=off`` writes nothing and
    returns no flag, leaving the adapter argv exactly as before rule pinning.
    """
    block = rules_block()
    if not block:
        return []
    path = _system_prompt_path(prompt_file)
    path.write_text(block)
    return [f"--system-prompt-file={path}"]


# bash pathname expansion (`for d in .../*/`) orders by the locale collating
# sequence; adopt the ambient locale so find_repo_dir picks the same repo the
# bash launcher did (codepoint sort can order e.g. 'Backup-old' before 'braft'
# where strcoll does the reverse). Falls back to bytewise (C) if unset/invalid.
with contextlib.suppress(locale.Error):
    locale.setlocale(locale.LC_COLLATE, "")


def _ts() -> str:
    """[HH:MM:SS] — mirrors bash `date '+%H:%M:%S'`."""
    return time.strftime("%H:%M:%S")


@contextlib.contextmanager
def _cleanup_on_signal() -> Iterator[None]:
    """Make SIGTERM/SIGHUP take the same exit path Ctrl-C already takes.

    Agents run with start_new_session=True, so they are no longer in the
    launcher's process group: a `kill <launcher>` (scheduler, timeout, a closing
    terminal) that skips the cleanup handler leaves them orphaned and burning
    quota. SystemExit unwinds through `run`'s `except BaseException` -> the agents
    are terminated -> the interpreter exits 128+N without a traceback.

    `signal.signal` is main-thread only; off-thread callers just get no handler.
    """

    def _raise(signum: int, _frame: Any) -> None:
        raise SystemExit(128 + signum)

    installed: list[tuple[int, Any]] = []
    for name in ("SIGTERM", "SIGHUP"):
        sig = getattr(signal, name, None)
        if sig is None:  # pragma: no cover - non-POSIX
            continue
        with contextlib.suppress(ValueError, OSError):
            installed.append((sig, signal.signal(sig, _raise)))
    try:
        yield
    finally:
        for sig, previous in installed:
            with contextlib.suppress(ValueError, OSError):
                signal.signal(sig, previous)


def _trim(s: str) -> str:
    """Mirror bash `echo "$x" | xargs` word-trim (leading/trailing whitespace)."""
    return s.strip()


def _wc_l(path: Path) -> int:
    """Line count matching bash `wc -l < file` (counts newlines, NOT splitlines —
    they differ by 1 when the file has no trailing newline). Byte-oriented like
    wc: agent-written files aren't guaranteed valid UTF-8, and a summary must
    never crash after the agents already ran."""
    return path.read_bytes().count(b"\n")


def _logical_cwd() -> Path:
    """bash `$PWD`: the logical path (symlink components preserved) when the
    inherited PWD still names the current directory; physical getcwd otherwise
    (bash performs the same same-directory validation at startup)."""
    pwd = os.environ.get("PWD", "")
    if pwd.startswith("/"):
        with contextlib.suppress(OSError):
            if os.path.samefile(pwd, os.curdir):
                return Path(pwd)
    return Path.cwd()


def _normalize_artifact_dir(raw: str) -> str | None:
    """Expand and stabilize an explicit ``--artifact`` directory.

    ``~`` after ``--artifact=`` is passed through literally by the shell, so
    expand it here before validation.  ``Path.expanduser()`` raises
    ``RuntimeError`` when a home directory cannot be resolved; path inspection
    can also fail with ``OSError``.  Both mean the CLI should report its usual
    invalid-directory error instead of exposing a traceback.
    """
    if not raw:
        return None
    try:
        path = Path(raw).expanduser()
        if not path.is_dir():
            return None
        return str(path.resolve())
    except (OSError, RuntimeError):
        return None


def _grep_num(text: str, prefix: str) -> str:
    """First integer on the first line starting with `prefix`, else '?' — mirrors
    bash `grep -E "^prefix" | grep -oE '[0-9]+' | head -1`."""
    for ln in text.splitlines():
        if ln.startswith(prefix):
            m = re.search(r"\d+", ln)
            return m.group(0) if m else "?"
    return "?"


class AgentFiles(TypedDict):
    """Shape of `Phase.agent_files`: per-agent paths + dirs to create."""

    log: Path
    pid: Path
    prompt: Path
    mkdirs: list[Path]


class Workspace:
    """Path resolution for a run.

    Legacy (no `SPECULAR_RUN_DIR`): faithful to the bash `get_work_dir` /
    `find_repo_dir` — single-target writes to `$PWD/.specular-output`; batch to
    `$PWD/<name>/.specular-output`.

    Isolated (`SPECULAR_RUN_DIR` set, step 4 workspace control): every output
    lands under `<run>/<name>/.specular-output` — uniform batch-style layout,
    single/batch no longer fork — and canonical *inputs* (artifact checkout,
    .prompt-extra.md) fall back to `case-studies/<name>` since no cd into the
    case directory happens anymore.
    """

    def __init__(
        self,
        targets: list[str],
        artifact: str = "",
        cwd: Path | None = None,
        opts: dict[str, str | bool] | None = None,
        run_dir: Path | None = None,
    ) -> None:
        self.targets = targets
        self.artifact = artifact
        self.cwd = Path(cwd) if cwd else _logical_cwd()  # bash $PWD, not the physical getcwd
        self.single = len(targets) == 1
        # phase-specific run options (e.g. validation/confirmation --repair)
        self.opts = opts or {}
        env_run_dir = os.environ.get("SPECULAR_RUN_DIR", "")
        configured_run_dir = Path(run_dir) if run_dir is not None else (Path(env_run_dir) if env_run_dir else None)
        if configured_run_dir is not None and not configured_run_dir.is_absolute():
            configured_run_dir = self.cwd / configured_run_dir
        self.run_dir = Path(os.path.abspath(configured_run_dir)) if configured_run_dir is not None else None

    def work_dir(self, name: str) -> Path:
        if self.run_dir:
            return self.run_dir / name / ".specular-output"
        if self.single:
            return self.cwd / ".specular-output"
        return self.cwd / name / ".specular-output"

    def case_dir(self, name: str) -> Path:
        """Canonical `case-studies/<name>` — the fallback root for canonical
        inputs when the run is isolated (the legacy flow reached these via the
        single-target cd)."""
        return SPECULAR_ROOT / "case-studies" / name

    @staticmethod
    def _repo_under(artifact_dir: Path) -> str:
        """First `<artifact_dir>/<repo-with-.git>/` (bash keeps the trailing slash)."""
        if artifact_dir.is_dir():
            for d in sorted(artifact_dir.iterdir(), key=lambda p: locale.strxfrm(p.name)):
                # bash `for d in "$artifact_dir"/*/` — the glob never matches
                # dotdirs, so a hidden .git-bearing dir (stale backup, tool
                # cache) must not shadow the real repo.
                if d.name.startswith("."):
                    continue
                if d.is_dir() and (d / ".git").exists():
                    return str(d) + "/"
        return ""

    def find_original_repo_dir(self, name: str) -> str:
        # Explicit --artifact wins.
        if self.artifact:
            return self.artifact
        if self.run_dir:
            # Isolated: the run root holds no sources, so neither the batch
            # cwd search nor the single-target "source is $PWD" rule applies —
            # only the canonical checkout can supply the repo.
            return self._repo_under(self.case_dir(name) / "artifact")
        found = self._repo_under(self.cwd / name / "artifact")
        if found:
            return found
        # Single target: source is $PWD.
        if self.single:
            return str(self.cwd)
        return ""

    def find_repo_dir(self, name: str) -> str:
        if self.uses_private_source():
            assert self.run_dir is not None
            snapshot = self.run_dir / name / "source"
            return str(snapshot) if snapshot.is_dir() and not snapshot.is_symlink() else ""
        return self.find_original_repo_dir(name)

    def uses_private_source(self) -> bool:
        if self.run_dir is None:
            return False
        source_map = self.run_dir / SOURCE_MAP
        if source_map.exists() or source_map.is_symlink() or os.environ.get(SNAPSHOT_MODE_ENV):
            return True
        try:
            metadata = json.loads((self.run_dir / "run.json").read_text())
        except (OSError, UnicodeError, json.JSONDecodeError):
            return False
        return isinstance(metadata, dict) and metadata.get("source_mode") == "snapshot"

    def validate_private_sources(self, names: list[str]) -> list[Path]:
        """Fail closed when a run declares private sources but cannot restore them."""
        if not self.uses_private_source():
            return []
        assert self.run_dir is not None
        snapshots = load_sources(self.run_dir)
        missing = [name for name in names if name not in snapshots]
        if missing:
            raise SnapshotError(f"private source map is missing target(s): {', '.join(missing)}")
        return [snapshots[name].source for name in names]

    def private_git_ceiling(self, names: list[str]) -> str | None:
        if not self.uses_private_source():
            return None
        roots = [str(Path(repo).resolve().parent) for name in names if (repo := self.find_repo_dir(name))]
        if any(os.pathsep in root for root in roots):
            raise RuntimeError("private source path cannot be represented in GIT_CEILING_DIRECTORIES")
        return os.pathsep.join(dict.fromkeys(roots)) or None


def _refresh_target_indexes(ws: Workspace, names: list[str]) -> None:
    """Best-effort navigation refresh; indexes never affect phase results."""
    configured_log = os.environ.get(PIPELINE_LOG_ENV)
    pipeline_log = Path(configured_log) if configured_log else None
    if pipeline_log is None:
        pipeline_log = (
            ws.run_dir / "pipeline.log" if ws.run_dir is not None else ws.cwd / ".specular-output/pipeline.log"
        )
    output_root = ws.run_dir if ws.run_dir is not None else ws.cwd
    for name in dict.fromkeys(names):
        if not is_safe_target_name(name):
            print(f"WARNING: cannot update output index for unsafe target name {name!r}", file=sys.stderr)
            continue
        try:
            write_target_index(
                name,
                ws.work_dir(name),
                output_root=output_root,
                pipeline_log=pipeline_log,
            )
        except Exception as exc:
            print(f"WARNING: cannot update output index for {name}: {exc}", file=sys.stderr)


def _pin_sandbox_config(env: MutableMapping[str, str], launch_cwd: Path) -> None:
    """Resolve sandbox configuration before an agent changes directory."""
    if env.get("SPECULAR_SANDBOX", "").lower() != "on":
        return
    launch_cwd = launch_cwd.expanduser().resolve()
    configured = env.get("SPECULAR_SANDBOX_CONFIG")
    if configured:
        config = Path(configured).expanduser()
        if not config.is_absolute():
            config = launch_cwd / config
        config = config.resolve()
    else:
        candidates = [
            launch_cwd / ".specular" / "sandbox.json",
            Path.home() / ".specular" / "sandbox.json",
        ]
        default_config = (LAUNCH_DIR / "sandbox" / "sandbox.default.json").resolve()
        config = next((path.resolve() for path in candidates if path.is_file()), default_config)
    env["SPECULAR_SANDBOX_CONFIG"] = str(config)


def _activate_private_sources(ws: Workspace, names: list[str]) -> None:
    """Validate and expose one snapshot run consistently to every phase path."""
    sources = ws.validate_private_sources(names)
    if not sources:
        return
    existing = [path for path in os.environ.get("SPECULAR_SANDBOX_EXTRA_WRITE", "").split(os.pathsep) if path]
    os.environ["SPECULAR_SANDBOX_EXTRA_WRITE"] = os.pathsep.join(
        dict.fromkeys([*existing, *(str(source) for source in sources)])
    )
    _pin_sandbox_config(os.environ, ws.cwd)
    os.environ[SNAPSHOT_MODE_ENV] = "1"
    sanitize_snapshot_git_environment(os.environ, ceiling=ws.private_git_ceiling(names))


class Phase:
    """Base launcher. Subclasses set the per-phase specifics; `run` is shared."""

    key = ""  # cli name (e.g. "code_analysis")
    title = ""  # banner title
    usage = ""  # --help text: the bash launcher's header comment, extracted verbatim
    check_header = "Checking prerequisites..."
    check_fail_msg = "ERROR: Missing prerequisites."
    check_ok_msg = "All prerequisites OK."  # code_analysis says "All repos OK."
    accepts_artifact = True  # bug_classification takes no --artifact (rejects it)
    artifact_rejection_message: str | None = None
    dry_prompt_flag = "--prompt"  # bug_classification's dry-run line shows --prompt-file
    next_phase_key: str | None = None  # consumer whose existing check() validates this handoff
    yield_message = "Incremental conversation yielded to bug confirmation."  # context-control phases only
    # Whether a relaunch of an unfinished conversation (a CI confirmation
    # handoff or a manual attach) keeps the retry budgets it already spent.
    # The single-session main session budgets each controller step instead.
    carry_retry_budgets = True
    progress_config = progress.ProgressConfig()
    # Tri-state tuning values set in run(): None = unspecified, "" = explicit
    # reset to the adapter/CLI default, non-empty = explicit override.
    _model: str | None = None
    _effort: str | None = None
    _codex_profile: str | None = None  # Codex --profile name; codex adapter only
    _policy_retries = DEFAULT_POLICY_RETRIES
    _transient_resumes = DEFAULT_TRANSIENT_RESUMES
    _rate_limit_agent = "claude-code"

    # ── per-phase hooks ──
    def parse_flag(self, arg: str, extra: dict[str, str | bool]) -> bool:
        """Consume a phase-specific flag into `extra`; return True if handled.
        Override for extra flags (e.g. validation --repair, confirmation
        --legacy-confirm/--debate). `extra` is exposed to hooks as `ws.opts`."""
        return False

    def default_max_parallel(self, extra: dict[str, str | bool]) -> int:
        """Concurrent-agent default when ``--max-parallel`` is omitted."""
        return 1

    def validate_options(self, extra: dict[str, str | bool]) -> str | None:
        """Return a user-facing error for an invalid option combination."""
        return None

    def target_name(self, target: str) -> str:
        """Extract the display/work name from a target string. Downstream phases
        get name-only targets, so the whole (trimmed) string is the name;
        code_analysis overrides this to split the 'name|github|lang|ref' form."""
        return _trim(target)

    def check(self, ws: Workspace, names: list[str]) -> bool:
        """Print a per-target prerequisite line; return True iff all satisfied."""
        raise NotImplementedError

    def agent_files(self, ws: Workspace, name: str) -> AgentFiles:
        """Return {log, pid, prompt, mkdir} paths for this phase's agent run."""
        raise NotImplementedError

    def build_prompt(self, ws: Workspace, target: str) -> str:
        raise NotImplementedError

    def prepare_fresh_outputs(self, ws: Workspace, name: str) -> None:
        """Remove phase-owned outputs that a fresh agent must replace."""

    def invalidate_target_output(self, ws: Workspace, name: str) -> None:
        """Remove user-facing output that is stale while a target is unfinished."""

    def publish_target_output(self, ws: Workspace, name: str) -> None:
        """Publish user-facing output after target results pass validation."""

    def summarize(self, ws: Workspace, names: list[str]) -> None:
        raise NotImplementedError

    def monitor_line(self, ws: Workspace) -> str | None:
        """The '  Monitor: tail -f ...' hint printed once after all agents launch
        (per-phase; code_analysis prints none). Legacy is faithful to each bash
        launcher's hand-written glob — quirks and all: some omit the
        .specular-output/ segment, and spec_validation uses an absolute ${PWD}
        path. Isolated runs re-root the glob under the run dir (see _monitor)."""
        return None

    def _monitor(self, ws: Workspace, logname: str, legacy: str) -> str:
        """Monitor hint. Isolated (SPECULAR_RUN_DIR set): an accurate run-rooted
        glob — the legacy relative `*/` points at the launch cwd, which an
        isolated run no longer writes to. Legacy: the bash launcher's original
        string, verbatim."""
        if ws.run_dir:
            return f"  Monitor: tail -f {ws.run_dir}/*/.specular-output/{logname}"
        return legacy

    def _reap_agents(
        self, running: list[progress.RunningAgent], show_progress: bool
    ) -> tuple[list[progress.RunningAgent], list[tuple[progress.RunningAgent, int]]]:
        """Final-drain completed children before dropping them."""
        live: list[progress.RunningAgent] = []
        completed: list[tuple[progress.RunningAgent, int]] = []
        for agent in running:
            rc = agent.proc.poll()
            if rc is None:
                live.append(agent)
            else:
                if show_progress:
                    # The process may finish between the regular report and this
                    # poll. Drain its last event and workspace changes now, before
                    # removing the only object that carries the read offsets.
                    progress.report([agent], self.progress_config)
                    print(f"[{_ts()}] {agent.name}: completed (exit {rc})")
                completed.append((agent, rc))
                # A completed adapter can still leave background descendants in
                # its session. They are phase-scoped and must not outlive it.
                if rc == POLICY_BLOCKED_RC:
                    # TLC tasks run in their own sessions. The caller lets them
                    # finish, then retries or stops them (_end_policy_tlc_wait).
                    self._terminate_processes([agent.proc], announce=False)
                else:
                    self._terminate_agents([agent], announce=False)
        return live, completed

    def _end_policy_tlc_wait(self, agent: progress.RunningAgent) -> None:
        """A policy retry continues this conversation with its TLC tasks; a final stop ends them."""
        if not agent.policy_retry:
            tlc_tasks.stop_owned_tasks(agent.work_dir, agent.log)

    def _policy_tlc_wait_over(self, agent: progress.RunningAgent, *, retry_dropped: bool = False) -> None:
        """Release a policy-stopped target to its retry or its end; its wait counted as runtime."""
        if retry_dropped:
            tlc_tasks.stop_owned_tasks(agent.work_dir, agent.log)
        else:
            self._end_policy_tlc_wait(agent)
        if agent.policy_retry:
            _resource_pause_target(agent.name)
        else:
            _resource_finish_target(agent.name)

    def _ladder_map(self) -> dict[str, Ladder]:
        """Recovery-ladder position per target. Phase objects are long-lived, so
        the map lives on the instance and every run() starts a new one."""
        ladders: dict[str, Ladder] = self.__dict__.setdefault("_policy_ladders", {})
        return ladders

    def _policy_ladder(self, name: str) -> Ladder:
        return self._ladder_map().setdefault(name, Ladder())

    def _policy_ladder_enabled(self) -> bool:
        """Context-control phases keep one conversation: same-session continuation only."""
        return self.key not in CONTEXT_CONTROL_PHASES

    def _plan_policy_retry(self, agent: progress.RunningAgent, *, refund: bool = False) -> tuple[bool, Step | None]:
        """Whether a policy-stopped agent retries, and the ladder step it takes.

        ``refund`` replans a compaction that failed before the agent started:
        the failed step's budget unit is reused by the next step.
        """
        spent = agent.policy_attempt - (1 if refund else 0)
        if not self._policy_ladder_enabled():
            return spent < self._policy_retries, None
        runtime = [agent.work_dir / path for path in agent.ignored] + list(_policy_compaction_archives(agent.log))
        step = _policy_plan(
            self._policy_ladder(agent.name),
            spent=spent,
            budget=self._policy_retries,
            resume_state=agent.resume_state,
            adapter_name=agent.adapter_name,
            codex_profile=self._codex_profile,
            snapshot=lambda: policy_recovery.workspace_snapshot([agent.work_dir], runtime),
        )
        return step is not None, step

    def _retry_failed_compaction(
        self,
        agent: progress.RunningAgent,
        pending: list[_LaunchRequest],
        kept_tlc_tasks: dict[str, progress.RunningAgent],
        failures: list[tuple[str, int]],
    ) -> None:
        """Move a turn whose compaction failed before its agent started to its next step."""
        _resource_forget_agent(agent.work_dir, agent.log)
        ladder = self._policy_ladder(agent.name)
        ladder.compaction_failed()
        retry, step = self._plan_policy_retry(agent, refund=True)
        if not retry:
            print(f"[{_ts()}] {agent.name}: session compaction failed; policy recovery ends{_policy_stop_note(ladder)}")
            tlc_tasks.stop_owned_tasks(agent.work_dir, agent.log)
            failures.append((agent.name, POLICY_BLOCKED_RC))
            _resource_finish_target(agent.name)
            return
        print(
            f"[{_ts()}] {agent.name}: session compaction failed; "
            f"retrying with a revised request ({agent.policy_attempt}/{self._policy_retries})"
            f"{_policy_retry_note(step, ladder)}"
        )
        _resource_pause_target(agent.name)
        kept_tlc_tasks[agent.name] = agent
        pending.insert(
            0,
            _LaunchRequest(
                agent.target,
                rate_limit_attempt=agent.attempt,
                policy_attempt=agent.policy_attempt,
                transient_attempt=agent.transient_attempt,
                invocation_attempt=agent.invocation_attempt + 1,
                retry_reason="policy",
                policy_step=step,
            ),
        )

    def _begin_policy_tlc_wait(self, agent: progress.RunningAgent, waits: dict[str, _PolicyTlcWait]) -> None:
        """Track a policy-stopped turn's running TLC tasks without blocking the scheduler."""
        live = tlc_tasks.live_owned_tasks(agent.work_dir, agent.log)
        if not live:
            self._policy_tlc_wait_over(agent)
            return
        print(
            f"[{_ts()}] {agent.name}: waiting for {len(live)} running TLC task(s) to finish before continuing",
            flush=True,
        )
        now = time.monotonic()
        waits[agent.name] = _PolicyTlcWait(
            agent,
            deadline=now + POLICY_TLC_WAIT_SECONDS,
            next_check=now + min(tlc_tasks.OWNED_WAIT_POLL_SECONDS, POLICY_TLC_WAIT_SECONDS),
        )

    def _settle_policy_tlc_waits(self, waits: dict[str, _PolicyTlcWait]) -> None:
        """End each wait whose tasks finished or whose deadline passed."""
        now = time.monotonic()
        for name, wait in list(waits.items()):
            if now < wait.next_check:
                continue
            left = tlc_tasks.live_owned_tasks(wait.agent.work_dir, wait.agent.log)
            if left and now < wait.deadline:
                wait.next_check = min(now + tlc_tasks.OWNED_WAIT_POLL_SECONDS, wait.deadline)
                continue
            del waits[name]
            print(f"[{_ts()}] {name}: TLC wait over ({len(left)} task(s) still running)", flush=True)
            self._policy_tlc_wait_over(wait.agent, retry_dropped=wait.retry_dropped)

    @staticmethod
    def _group_exists(pgid: int) -> bool:
        try:
            os.killpg(pgid, 0)
        except ProcessLookupError:
            return False
        except PermissionError:
            return True
        return True

    @classmethod
    def _group_alive(cls, proc: subprocess.Popen[bytes]) -> bool:
        # Reap an exited leader first: until then macOS reports its group with
        # EPERM, which _group_exists counts as alive.
        proc.poll()
        return cls._group_exists(proc.pid)

    @classmethod
    def _terminate_processes(cls, processes: list[subprocess.Popen[bytes]], *, announce: bool = True) -> None:
        groups = [proc for proc in processes if cls._group_exists(proc.pid)]
        if groups:
            # Signal first. A closed stdout/tee must never prevent cleanup.
            # PermissionError: on macOS, a group left with only unreaped zombies.
            for proc in groups:
                with contextlib.suppress(ProcessLookupError, PermissionError):
                    os.killpg(proc.pid, signal.SIGTERM)
            if announce:
                with contextlib.suppress(OSError, ValueError):
                    print(f"\n[{_ts()}] Interrupt received; stopping {len(groups)} agent(s)...")
            deadline = time.monotonic() + AGENT_TERMINATION_GRACE_SECONDS
            while time.monotonic() < deadline and any(cls._group_alive(proc) for proc in groups):
                time.sleep(0.05)
            for proc in groups:
                if cls._group_alive(proc):
                    with contextlib.suppress(ProcessLookupError, PermissionError):
                        os.killpg(proc.pid, signal.SIGKILL)

        # poll() normally reaps completed leaders, but an exception can enter
        # cleanup before the next poll. Reap every tracked Popen even when its
        # process group has already disappeared.
        for proc in processes:
            with contextlib.suppress(subprocess.TimeoutExpired):
                proc.wait(timeout=0.5)

    @classmethod
    def _terminate_agents(cls, running: list[progress.RunningAgent], *, announce: bool = True) -> None:
        for agent in running:
            tlc_tasks.stop_owned_tasks(agent.work_dir, agent.log)
        cls._terminate_processes([agent.proc for agent in running], announce=announce)

    @staticmethod
    def _failure_code(failures: list[tuple[str, int]]) -> int:
        if not failures:
            return 0
        # A quota retry must never hide a permanent failure from another target.
        rc = next((code for _, code in failures if code != quota.RATE_LIMIT_RC), failures[0][1])
        return 128 - rc if rc < 0 else rc

    @staticmethod
    def _rate_limit_retries() -> int:
        raw = os.environ.get("SPECULAR_RATE_LIMIT_RETRIES", str(quota.RATE_LIMIT_RETRIES))
        try:
            return max(0, int(raw))
        except ValueError:
            return quota.RATE_LIMIT_RETRIES

    @staticmethod
    def _reactive_rate_limit_enabled() -> bool:
        return os.environ.get("SPECULAR_RATE_LIMIT_REACTIVE", "").lower() in {"1", "true", "yes", "on"}

    def _wait_for_rate_limit(self) -> None:
        agent = self._rate_limit_agent
        if quota.check_for_agent(agent) is None:
            seconds = quota.RATE_LIMIT_FALLBACK_SECONDS
            print(
                f"[{_ts()}] No quota reset endpoint for {agent} ({quota.no_check_reason(agent)}); "
                f"sleeping {seconds:g}s after rate limit"
            )
            time.sleep(seconds)
            return
        quota.wait_for_quota(
            usage_script=SPECULAR_ROOT / "scripts" / "exp" / "usage.sh",
            q5=os.environ.get("SPECULAR_QUOTA_5H") or "85",
            q7=os.environ.get("SPECULAR_QUOTA_7D") or "95",
            max_waits=os.environ.get("SPECULAR_QUOTA_MAX_WAITS") or "6",
            claude_alias=os.environ.get("SPECULAR_CLAUDE_ALIAS") or "claude",
            log_fn=lambda message: print(f"[{_ts()}] {message}"),
            reactive=True,
            agent=agent,
            model=self._model,
        )

    # ── shared prompt-extra injection (identical across phases) ──
    def _latest_prompt_extra(self, ws: Workspace, name: str) -> str:
        """Read the current target guidance without consulting its frozen copy."""
        extra = ws.work_dir(name) / ".prompt-extra.md"
        if not extra.is_file():
            fallback = ws.case_dir(name) if ws.run_dir else ws.cwd
            extra = fallback / ".prompt-extra.md"
        if extra.is_file():
            # errors="replace": bash `cat` concatenated raw bytes; a stray
            # non-UTF-8 byte in a user's .prompt-extra.md must not crash the run.
            return "\n## Target-Specific Instructions\n\n" + extra.read_text(errors="replace")
        return ""

    def _read_prompt_extra(self, ws: Workspace, name: str) -> str:
        """Return run-frozen guidance so manual supplements do not invalidate caches."""
        if ws.run_dir is None:
            return self._latest_prompt_extra(ws, name)
        frozen = ws.work_dir(name) / ".prompt-extra.initial.md"
        if frozen.is_file() and not frozen.is_symlink():
            content = frozen.read_text(errors="replace")
            return "\n## Target-Specific Instructions\n\n" + content if content else ""
        current = self._latest_prompt_extra(ws, name)
        marker = "\n## Target-Specific Instructions\n\n"
        raw = current[len(marker) :] if current.startswith(marker) else ""
        frozen.parent.mkdir(parents=True, exist_ok=True)
        try:
            with frozen.open("x", encoding="utf-8") as stream:
                stream.write(raw)
        except FileExistsError as exc:
            if frozen.is_symlink() or not frozen.is_file():
                raise RuntimeError(f"unsafe frozen prompt-extra path: {frozen}") from exc
            raw = frozen.read_text(errors="replace")
        return marker + raw if raw else ""

    def _manual_prompt_extra(self, ws: Workspace, name: str) -> str:
        return self._latest_prompt_extra(ws, name) if resumelib.manual_mode() else ""

    def _with_extra(self, ws: Workspace, name: str, prompt: str) -> str:
        return prompt + self._read_prompt_extra(ws, name)

    # ── shared driver ──
    def run(self, argv: list[str]) -> int:
        max_parallel: int | None = None
        max_turns = "0"
        policy_retries = DEFAULT_POLICY_RETRIES
        transient_resumes = DEFAULT_TRANSIENT_RESUMES
        dry_run = False
        check_only = False
        agent = "claude-code"
        # `or`: bash ${CLAUDE_ALIAS:-claude} treats an exported-but-empty var as unset
        claude_alias = os.environ.get("CLAUDE_ALIAS") or "claude"
        model: str | None = None
        effort: str | None = None
        codex_profile: str | None = None
        artifact = ""
        artifact_provided = False
        targets: list[str] = []
        extra: dict[str, str | bool] = {}

        for arg in argv:
            if arg == "--dry-run":
                dry_run = True
            elif arg == "--check":
                check_only = True
            elif arg.startswith("--max-parallel="):
                val = arg[len("--max-parallel=") :]
                try:
                    max_parallel = int(val)
                except ValueError:
                    # bash never validated this; a garbage value hung its throttle
                    # loop forever (empty crashed the arithmetic mid-run). Fail fast
                    # instead — pinned by bad_max_parallel_code_analysis.
                    print(f"Invalid --max-parallel: '{val}' (expected an integer)")
                    return 1
                if max_parallel < 1:
                    print(f"Invalid --max-parallel: '{val}' (expected an integer >= 1)")
                    return 1
            elif arg.startswith("--max-turns="):
                # Adapter-specific passthrough. Keep it a string: an adapter may
                # deliberately accept values beyond the launcher's vocabulary.
                max_turns = arg[len("--max-turns=") :]
            elif arg.startswith("--policy-retries="):
                raw = arg[len("--policy-retries=") :]
                try:
                    policy_retries = _parse_policy_retries(raw)
                except ValueError:
                    print(f"Invalid --policy-retries: '{raw}' (expected a non-negative integer)")
                    return 1
            elif arg.startswith("--transient-resumes="):
                raw = arg[len("--transient-resumes=") :]
                try:
                    transient_resumes = _parse_transient_resumes(raw)
                except ValueError:
                    print(f"Invalid --transient-resumes: '{raw}' (expected a non-negative integer)")
                    return 1
            elif arg.startswith("--agent="):
                agent = arg[len("--agent=") :]
            elif arg.startswith("--claude-alias="):
                claude_alias = arg[len("--claude-alias=") :]
            elif arg.startswith("--model="):
                model = arg[len("--model=") :]
            elif arg.startswith("--effort="):
                effort = arg[len("--effort=") :]
            elif arg.startswith("--codex-profile="):
                codex_profile = arg[len("--codex-profile=") :]
            elif arg.startswith("--artifact="):
                if not self.accepts_artifact:
                    print(self.artifact_rejection_message or f"Unknown option: {arg}")
                    return 1
                artifact_provided = True
                artifact = arg[len("--artifact=") :]
            elif arg in ("--help", "-h"):
                sys.stdout.write(self.usage)
                return 0
            elif self.parse_flag(arg, extra):
                pass
            elif arg.startswith("-"):
                print(f"Unknown option: {arg}")
                return 1
            else:
                targets.append(arg)

        if artifact_provided:
            normalized_artifact = _normalize_artifact_dir(artifact)
            if normalized_artifact is None:
                print(f"ERROR: --artifact must be an existing directory: {artifact}")
                return 1
            artifact = normalized_artifact

        option_error = self.validate_options(extra) or _codex_profile_option_error(agent, codex_profile)
        if option_error is not None:
            print(option_error)
            return 1

        if max_parallel is None:
            max_parallel = self.default_max_parallel(extra)

        if not targets:
            targets = [_logical_cwd().name]  # bash `basename "$PWD"` (logical under symlinks)

        # An explicit flag wins even when its value is empty.  Only an absent
        # flag consults the run-wide environment; an empty environment value is
        # treated as unset.  Keeping None distinct from "" is also what lets an
        # unspecified Claude run retain its deliberate max-effort default while
        # `--effort=` can still reset the underlying CLI to its own default.
        self._model = model if model is not None else (os.environ.get("SPECULAR_MODEL") or None)
        self._effort = effort if effort is not None else (os.environ.get("SPECULAR_EFFORT") or None)
        self._codex_profile = codex_profile
        self._policy_retries = policy_retries
        self._transient_resumes = transient_resumes
        self._policy_ladders: dict[str, Ladder] = {}

        # A direct multi-target phase command has no Pipeline.run_dir, but its
        # agents must still share one TLC budget. Preserve the scope supplied by
        # a legacy Pipeline invocation; otherwise mint one command-scoped,
        # absolute identity before target-specific work directories diverge.
        if not os.environ.get(SCOPE_ENV):
            run_dir = os.environ.get("SPECULAR_RUN_DIR")
            if run_dir:
                os.environ[SCOPE_ENV] = str(Path(run_dir).expanduser().resolve())
            else:
                scope_name = f".specular-tlc-phase-{os.getpid()}-{secrets.token_hex(8)}"
                os.environ[SCOPE_ENV] = str((_logical_cwd() / scope_name).resolve())

        run_dir = os.environ.get("SPECULAR_RUN_DIR")
        if run_dir and (Path(run_dir).expanduser() / RUN_POLICY_FILENAME).is_file():
            try:
                stored_memory, stored_workers = load_run_policy(Path(run_dir).expanduser())
                current_memory = os.environ.get(MEMORY_LIMIT_ENV) or None
                current_workers = os.environ.get(WORKER_LIMIT_ENV) or None
                if current_memory is None:
                    os.environ[MEMORY_LIMIT_ENV] = stored_memory
                elif parse_memory_limit(current_memory) != parse_memory_limit(stored_memory):
                    raise ResourceError(
                        f"this Specular run uses TLC memory limit {stored_memory}; "
                        "the limit cannot change in a direct phase"
                    )
                if current_workers is None and stored_workers is not None:
                    os.environ[WORKER_LIMIT_ENV] = stored_workers
                elif current_workers is not None and (
                    stored_workers is None or parse_worker_limit(current_workers) != parse_worker_limit(stored_workers)
                ):
                    label = "unbounded" if stored_workers is None else stored_workers
                    raise ResourceError(
                        f"this Specular run uses TLC worker limit {label}; the limit cannot change in a direct phase"
                    )
            except (ResourceError, ValueError) as exc:
                print(f"ERROR: {exc}")
                return 1

        adapter = LAUNCH_DIR / "adapters" / f"{agent}.sh"
        if not adapter.is_file():
            print(f"ERROR: Unknown agent '{agent}' — adapter not found at {adapter}")
            return 1
        warn_unsandboxed_agents([agent])
        self._rate_limit_agent = agent

        ws = Workspace(targets, artifact=artifact, opts=extra)
        names = [self.target_name(t) for t in targets]
        try:
            _activate_private_sources(ws, names)
        except SnapshotError as exc:
            print(f"ERROR: cannot restore private source: {exc}")
            return 1

        phase_prefix = ("phase", self.key)
        try:
            if resumelib.manual_mode():
                completed_calls = resumelib.completed_logicals(phase_prefix)
                for logical in completed_calls:
                    # Reconcile the safe write-before-unlink crash window in
                    # mark_completed(). The accepted call must not run again.
                    resumelib.reconcile_completed(logical)
            else:
                resumelib.clear_completed(phase_prefix)
                completed_calls = set()
        except resumelib.ResumeError as exc:
            print(f"ERROR: {exc}")
            return 1
        accepted_names = {
            logical[2] for logical in completed_calls if len(logical) == 3 and logical[:2] == phase_prefix
        }

        try:
            resumelib.ensure_phase(self.key)
            recovering = resumelib.previous_entries(phase=self.key)
        except resumelib.ResumeError as exc:
            print(f"ERROR: {exc}")
            return 1
        if recovering:
            order = {str(entry.get("target")): index for index, entry in enumerate(recovering)}
            original_order = {id(target): index for index, target in enumerate(targets)}
            targets.sort(
                key=lambda target: (order.get(self.target_name(target), len(order)), original_order[id(target)])
            )
            names = [self.target_name(target) for target in targets]
            # Ordinary target agents recover one at a time. Phase 4 owns a
            # finer per-finding recovery frontier and restores its normal
            # parallelism after those interrupted turns are settled.
            if self.key != "bug_confirmation" or ws.opts.get("legacy"):
                max_parallel = 1

        print("========================================")
        print(f" {self.title}")
        print("========================================")
        print(f"Targets:      {len(targets)}")
        print(f"Max parallel: {max_parallel}")
        print(f"Max turns:    {max_turns}")
        print(f"Policy retries: {policy_retries}")
        print(f"Transient resumes: {transient_resumes}")
        print()

        if not dry_run and not check_only:
            _refresh_target_indexes(ws, names)

        print(self.check_header)
        if not self.check(ws, names):
            print()
            print(self.check_fail_msg)
            return 1
        print()

        if check_only:
            print(self.check_ok_msg)
            return 0

        # A phase may take over its own per-target execution (e.g. parallel
        # per-finding bug confirmation) instead of the default single-agent
        # `_launch` loop below. None = fall through to the single-agent loop.
        alt = self.run_alternate(
            ws,
            names,
            adapter=adapter,
            claude_alias=claude_alias,
            max_parallel=max_parallel,
            max_turns=max_turns,
            dry_run=dry_run,
        )
        if alt is not None:
            if not dry_run:
                _refresh_target_indexes(ws, names)
            return alt

        integrity_snapshot = self.capture_output_integrity(
            ws,
            names,
            adapter=adapter,
            dry_run=dry_run,
        )
        show_progress = progress.enabled()
        running: list[progress.RunningAgent] = []
        failures: list[tuple[str, int]] = []
        successful_names: set[str] = set(accepted_names)
        completed_names: set[str] = set(accepted_names)
        started_names: set[str] = set()
        published_names: set[str] = set()
        pending = [_LaunchRequest(target) for target in targets if self.target_name(target) not in accepted_names]
        rate_limited: list[_LaunchRequest] = []
        pause_for_rate_limit = False
        stop_launching = False
        waiting_announced = False
        retry_limit = self._rate_limit_retries()
        kept_tlc_tasks: dict[str, progress.RunningAgent] = {}
        # Policy-stopped targets whose TLC tasks may still finish. A wait before a
        # retry keeps the target's slot; other targets keep running meanwhile.
        tlc_waits: dict[str, _PolicyTlcWait] = {}
        with _cleanup_on_signal():
            try:
                while pending or running or tlc_waits:
                    self._settle_policy_tlc_waits(tlc_waits)
                    while (
                        pending
                        and len(running) + sum(wait.agent.policy_retry for wait in tlc_waits.values()) < max_parallel
                        and not pause_for_rate_limit
                        and not stop_launching
                    ):
                        now = time.monotonic()
                        ready_index = next(
                            (
                                index
                                for index, candidate in enumerate(pending)
                                if candidate.ready_at <= now and self.target_name(candidate.target) not in tlc_waits
                            ),
                            None,
                        )
                        if ready_index is None:
                            break
                        request = pending.pop(ready_index)
                        name = self.target_name(request.target)
                        kept = kept_tlc_tasks.pop(name, None)
                        if not dry_run:
                            try:
                                self.invalidate_target_output(ws, name)
                            except (OSError, UnicodeError, ValueError) as exc:
                                print(f"ERROR: cannot invalidate output for {name}: {exc}")
                                failures.append((name, 1))
                                if kept is not None:
                                    tlc_tasks.stop_owned_tasks(kept.work_dir, kept.log)
                                continue
                            started_names.add(name)
                        _resource_start_target(name, ws.work_dir(name))
                        prompt = self.build_prompt(ws, request.target)
                        self._launch(
                            ws,
                            name,
                            prompt,
                            dry_run,
                            max_turns,
                            claude_alias,
                            adapter,
                            owner=running,
                            target=request.target,
                            attempt=request.rate_limit_attempt,
                            policy_attempt=request.policy_attempt,
                            transient_attempt=request.transient_attempt,
                            invocation_attempt=request.invocation_attempt,
                            retry_reason=request.retry_reason,
                            policy_step=request.policy_step,
                        )
                        print()

                    if dry_run:
                        continue

                    if not waiting_announced and not pending and not stop_launching:
                        print(f"[{_ts()}] All agents launched. Waiting...")
                        monitor = self.monitor_line(ws)
                        if monitor is not None:
                            print(monitor)
                        print()
                        waiting_announced = True

                    if show_progress and running:
                        progress.report(running, self.progress_config)
                    running, completed = self._reap_agents(running, show_progress)
                    for completed_agent, rc in completed:
                        completed_names.add(completed_agent.name)
                        _refresh_target_indexes(ws, [completed_agent.name])
                        if completed_agent.policy_step == Step.COMPACT.value:
                            receipt = completed_agent.policy_receipt
                            if receipt is not None and policy_recovery.compaction_completed(receipt):
                                _resource_note_policy(completed_agent.work_dir, "compaction")
                            elif rc == POLICY_BLOCKED_RC:
                                # The wrapper did not start the agent: no new
                                # TLC tasks to wait for, and no budget spent.
                                self._retry_failed_compaction(completed_agent, pending, kept_tlc_tasks, failures)
                                continue
                        if rc == 0:
                            successful_names.add(completed_agent.name)
                            _resource_finish_target(completed_agent.name)
                            continue
                        if rc == POLICY_BLOCKED_RC:
                            _resource_note_policy(completed_agent.work_dir, "interruption")
                            retry, step = self._plan_policy_retry(completed_agent)
                            completed_agent.policy_retry = retry
                            # Its retry or teardown, and its resource pause or
                            # finish, wait until its TLC wait is over.
                            self._begin_policy_tlc_wait(completed_agent, tlc_waits)
                            if retry:
                                kept_tlc_tasks[completed_agent.name] = completed_agent
                                next_policy_attempt = completed_agent.policy_attempt + 1
                                print(
                                    f"[{_ts()}] {completed_agent.name}: provider policy interrupted the run; "
                                    f"retrying with a revised request "
                                    f"({next_policy_attempt}/{self._policy_retries})"
                                    f"{_policy_retry_note(step, self._policy_ladder(completed_agent.name))}"
                                )
                                pending.insert(
                                    0,
                                    _LaunchRequest(
                                        completed_agent.target,
                                        rate_limit_attempt=completed_agent.attempt,
                                        policy_attempt=next_policy_attempt,
                                        transient_attempt=completed_agent.transient_attempt,
                                        invocation_attempt=completed_agent.invocation_attempt + 1,
                                        retry_reason="policy",
                                        policy_step=step,
                                    ),
                                )
                            else:
                                stop_note = _policy_stop_note(self._policy_ladder(completed_agent.name))
                                if stop_note:
                                    print(
                                        f"[{_ts()}] {completed_agent.name}: provider policy interrupted the run{stop_note}"
                                    )
                                failures.append((completed_agent.name, rc))
                            continue
                        transient_limit = _transient_resume_limit(rc, self._transient_resumes)
                        if transient_limit is not None:
                            if completed_agent.transient_attempt < transient_limit:
                                _resource_pause_target(completed_agent.name)
                                next_transient_attempt = completed_agent.transient_attempt + 1
                                delay = _transient_resume_delay(next_transient_attempt)
                                mode = (
                                    "resuming the exact session"
                                    if completed_agent.resume_state is not None
                                    and completed_agent.resume_state.is_file()
                                    else "retrying before a session was captured"
                                )
                                print(
                                    f"[{_ts()}] {completed_agent.name}: {_transient_failure_label(rc)}; {mode} "
                                    f"({next_transient_attempt}/{transient_limit}) after {delay:g}s"
                                )
                                pending.insert(
                                    0,
                                    _LaunchRequest(
                                        completed_agent.target,
                                        rate_limit_attempt=completed_agent.attempt,
                                        policy_attempt=completed_agent.policy_attempt,
                                        transient_attempt=next_transient_attempt,
                                        invocation_attempt=completed_agent.invocation_attempt + 1,
                                        retry_reason="transient",
                                        ready_at=time.monotonic() + delay,
                                    ),
                                )
                            else:
                                failures.append((completed_agent.name, rc))
                                _resource_finish_target(completed_agent.name)
                            continue
                        if rc == quota.RATE_LIMIT_RC:
                            if self._reactive_rate_limit_enabled() and completed_agent.attempt <= retry_limit:
                                _resource_pause_target(completed_agent.name)
                                rate_limited.append(
                                    _LaunchRequest(
                                        completed_agent.target,
                                        rate_limit_attempt=completed_agent.attempt + 1,
                                        policy_attempt=completed_agent.policy_attempt,
                                        transient_attempt=completed_agent.transient_attempt,
                                        invocation_attempt=completed_agent.invocation_attempt + 1,
                                        retry_reason="rate_limit",
                                    )
                                )
                                pause_for_rate_limit = True
                            else:
                                failures.append((completed_agent.name, rc))
                                _resource_finish_target(completed_agent.name)
                                stop_launching = True
                        else:
                            failures.append((completed_agent.name, rc))
                            _resource_finish_target(completed_agent.name)

                    if pause_for_rate_limit and any(rc != quota.RATE_LIMIT_RC for _, rc in failures):
                        # A permanent failure wins over 75, but permanent failures
                        # alone do not suppress independent batch targets.
                        for request in rate_limited:
                            name = self.target_name(request.target)
                            failures.append((name, quota.RATE_LIMIT_RC))
                            _resource_finish_target(name)
                        stop_launching = True

                    if stop_launching:
                        # A 75 that cannot be retried stops new quota-consuming
                        # work. Let agents already in the current wave finish.
                        if pending:
                            skipped = [self.target_name(request.target) for request in pending]
                            print(
                                f"[{_ts()}] Rate limit stopped new launches; "
                                f"skipping {len(skipped)} unstarted target(s): {', '.join(skipped)}"
                            )
                        for name, dropped in kept_tlc_tasks.items():
                            if name in tlc_waits:
                                # Its tasks still get the wait; they stop when it ends.
                                tlc_waits[name].retry_dropped = True
                            else:
                                tlc_tasks.stop_owned_tasks(dropped.work_dir, dropped.log)
                        kept_tlc_tasks.clear()
                        pending.clear()
                        rate_limited.clear()
                        pause_for_rate_limit = False
                    elif pause_for_rate_limit and not running and not tlc_waits:
                        names_to_retry = ", ".join(self.target_name(request.target) for request in rate_limited)
                        print(f"[{_ts()}] Rate limited: waiting before retrying {names_to_retry}")
                        self._wait_for_rate_limit()
                        # Retry only targets that returned 75. Successful targets
                        # stay complete, and untouched targets retain their place.
                        pending = rate_limited + pending
                        rate_limited = []
                        pause_for_rate_limit = False

                    if running or tlc_waits:
                        time.sleep(self.progress_config.poll_seconds)
                    elif pending and not pause_for_rate_limit and not stop_launching:
                        next_ready = min(request.ready_at for request in pending)
                        delay = max(0.0, next_ready - time.monotonic())
                        if delay:
                            time.sleep(min(self.progress_config.poll_seconds, delay))

                if not dry_run:
                    print(f"[{_ts()}] All agents completed.")
            except BaseException:
                self._terminate_agents(running)
                for wait in tlc_waits.values():
                    tlc_tasks.stop_owned_tasks(wait.agent.work_dir, wait.agent.log)
                if not dry_run:
                    for name in sorted(started_names):
                        try:
                            self.invalidate_target_output(ws, name)
                        except (OSError, UnicodeError, ValueError) as exc:
                            print(f"ERROR: cannot invalidate output for {name}: {exc}")
                    _refresh_target_indexes(ws, names)
                raise

        if self.key in CONTEXT_CONTROL_PHASES and failures and all(rc == CONFIRMATION_YIELD_RC for _, rc in failures):
            print(self.yield_message)
            return CONFIRMATION_YIELD_RC

        integrity_failures = self.audit_output_integrity(
            ws,
            [name for name in names if name in completed_names],
            integrity_snapshot,
            adapter=adapter,
            dry_run=dry_run,
        )
        finalized = self.finalize_outputs(
            ws,
            [name for name in names if name in successful_names],
            adapter=adapter,
            dry_run=dry_run,
        )
        failed_names = {name for name, _ in failures}
        finalized = [(name, rc) for name, rc in finalized if name not in failed_names]
        invalid_names = {name for name, _ in integrity_failures + finalized}
        handoff_failures = self.check_handoff(
            ws,
            [name for name in names if name in successful_names and name not in invalid_names],
            dry_run=dry_run,
        )
        invalid_names.update(name for name, _ in handoff_failures)
        if not dry_run:
            for name in sorted(successful_names - invalid_names):
                publish_required = name not in accepted_names
                if not publish_required:
                    try:
                        summary_info = (ws.work_dir(name) / "summary.md").lstat()
                    except OSError:
                        publish_required = True
                    else:
                        publish_required = not stat.S_ISREG(summary_info.st_mode)
                if publish_required:
                    try:
                        self.publish_target_output(ws, name)
                    except (OSError, UnicodeError, ValueError) as exc:
                        finalized.append((name, 1))
                        invalid_names.add(name)
                        print(f"ERROR: cannot publish output for {name}: {exc}")
                        continue
                try:
                    resumelib.mark_completed(("phase", self.key, name))
                except resumelib.ResumeError as exc:
                    finalized.append((name, 1))
                    print(f"ERROR: {exc}")
                    continue
                if name in started_names:
                    published_names.add(name)

            for name in sorted(started_names - published_names):
                try:
                    self.invalidate_target_output(ws, name)
                except (OSError, UnicodeError, ValueError) as exc:
                    finalized.append((name, 1))
                    print(f"ERROR: cannot invalidate output for {name}: {exc}")

        self.summarize(ws, names)
        if not dry_run:
            _refresh_target_indexes(ws, names)
            self._acceptance(ws, names)
        if failures:
            print()
            print("Agent failures:")
            for name, rc in failures:
                print(f"  FAILED  {name}: adapter exited {rc}")
        if finalized:
            print()
            print("Output validation failures:")
            for name, rc in finalized:
                print(f"  FAILED  {name}: invalid phase output (exit {rc})")
        if handoff_failures:
            print()
            print("Handoff validation failures:")
            for name, rc in handoff_failures:
                print(f"  FAILED  {name}: next-phase prerequisites not met (exit {rc})")
        if integrity_failures:
            print()
            print("Output integrity failures:")
            for name, rc in integrity_failures:
                print(f"  FAILED  {name}: protected output was restored (exit {rc})")
        result = self._failure_code(failures + integrity_failures + finalized + handoff_failures)
        if result == 0 and not dry_run:
            try:
                resumelib.clear_completed(phase_prefix)
            except resumelib.ResumeError as exc:
                print(f"ERROR: {exc}")
                return 1
        return result

    def run_alternate(
        self,
        ws: Workspace,
        names: list[str],
        *,
        adapter: Path,
        claude_alias: str,
        max_parallel: int,
        max_turns: str,
        dry_run: bool,
    ) -> int | None:
        """Hook: let a phase run its targets its own way instead of the default
        single-agent `_launch` loop. Return an exit code to mean "handled, stop
        here"; return None (the default) to fall through to the single-agent
        loop. Overridden by BugConfirmationPhase for parallel per-finding
        confirmation."""
        return None

    def finalize_outputs(
        self,
        ws: Workspace,
        names: list[str],
        *,
        adapter: Path,
        dry_run: bool,
    ) -> list[tuple[str, int]]:
        """Validate phase-specific output that cannot be trusted to the agent.

        The default has no extra contract. A returned target/code pair is folded
        into normal agent failures so downstream phases cannot consume an
        invalid artifact after a nominally successful adapter exit.
        """
        return []

    def check_handoff(
        self,
        ws: Workspace,
        names: list[str],
        *,
        dry_run: bool,
    ) -> list[tuple[str, int]]:
        """Reuse the consumer's prerequisite check before publishing success.

        The consumer runs this same ``check()`` again when it starts. Checking
        both sides of a potentially long wait catches incomplete producer runs
        immediately without creating a second output-contract implementation.
        """
        if dry_run or not names or self.next_phase_key is None:
            return []
        next_phase = PHASES[self.next_phase_key]
        print()
        print(f"Checking handoff to {self.next_phase_key}...")
        return [(name, 1) for name in names if not next_phase.check(ws, [name])]

    def capture_output_integrity(
        self,
        ws: Workspace,
        names: list[str],
        *,
        adapter: Path,
        dry_run: bool,
    ) -> Any:
        """Capture phase-owned immutable output before any adapter runs."""
        return None

    def audit_output_integrity(
        self,
        ws: Workspace,
        names: list[str],
        snapshot: Any,
        *,
        adapter: Path,
        dry_run: bool,
    ) -> list[tuple[str, int]]:
        """Restore protected output after every adapter that actually ended."""
        return []

    # ── acceptance layer (stop gate) ──
    def _acceptance(self, ws: Workspace, names: list[str]) -> None:
        """Audit each target's phase contract after the agents exit: deliverable
        present, or an explicit BLOCKED.md declaring failure. Alarm-only by
        design — the exit code stays 0 (downstream prerequisite gates still stop
        the pipeline); this makes a slipped-through failure loud instead of a
        silent all-OK summary. Contract lives in src/specular/stop_gate.py."""
        gate = SPECULAR_ROOT / "src" / "specular" / "stop_gate.py"
        failures: list[tuple[str, str]] = []
        for name in names:
            try:
                r = subprocess.run(
                    [sys.executable, str(gate), "accept", self.key, str(ws.work_dir(name))],
                    capture_output=True,
                    text=True,
                )
            except OSError:
                continue  # fail-open for THIS target only; still audit the rest
            if r.returncode != 0:
                failures.append((name, (r.stdout or r.stderr).strip()))
        if failures:
            print()
            print("Acceptance gate:")
            for name, msg in failures:
                print(f"  FAILED  {name}: {msg}")

    def _launch(
        self,
        ws: Workspace,
        name: str,
        prompt: str,
        dry_run: bool,
        max_turns: str,
        claude_alias: str,
        adapter: Path,
        *,
        owner: list[progress.RunningAgent] | None = None,
        target: str = "",
        attempt: int = 1,
        policy_attempt: int = 0,
        transient_attempt: int = 0,
        invocation_attempt: int = 1,
        retry_reason: str = "fresh",
        policy_step: Step | None = None,
    ) -> progress.RunningAgent | None:
        files = self.agent_files(ws, name)
        for d in files["mkdirs"]:
            d.mkdir(parents=True, exist_ok=True)
        resume_state = _resume_state_path(files["log"])
        repo_dir = ws.find_repo_dir(name)
        launch_cwd = Path.cwd().resolve()
        if ws.uses_private_source():
            if not repo_dir:
                raise RuntimeError(f"private source is missing for {name!r}")
            launch_cwd = Path(repo_dir)
        activity_sidecar = files["log"].with_suffix(".activity.jsonl")
        attempt_files = (
            files["prompt"],
            files["log"],
            _last_message_path(files["log"]),
            activity_sidecar,
            files["log"].with_suffix(".raw.json"),
            files["log"].with_suffix(".usage.json"),
        )
        compaction_receipt: Path | None = None
        known_ladder = self._ladder_map().get(name)
        ladder = known_ladder or Ladder()
        resume_logical = ("phase", self.key, name)
        claim = resumelib.ResumeClaim(attempt=invocation_attempt, manual=False, resumable=False)
        if not dry_run and resumelib.enabled():
            checkpoint_model, checkpoint_effort = _checkpoint_tuning(adapter, self._model, self._effort)
            claim = resumelib.prepare_turn(
                resume_logical,
                phase=self.key,
                target=name,
                kind="phase",
                adapter=adapter,
                model=checkpoint_model,
                effort=checkpoint_effort,
                codex_profile=self._codex_profile,
                claude_alias=claude_alias,
                cwd=launch_cwd,
                resume_state=resume_state,
                prompt_file=files["prompt"],
                log_file=files["log"],
            )
        archived_attempts: dict[Path, Path] = {}
        if not dry_run:
            if (claim.manual or claim.attempt > 1) and self.carry_retry_budgets:
                # A CI confirmation handoff re-enters this launcher while the
                # same logical conversation and its spent budgets stay active.
                attempt = max(attempt, claim.rate_limit_attempt)
                policy_attempt = max(policy_attempt, claim.policy_attempt)
                transient_attempt = max(transient_attempt, claim.transient_attempt)
            invocation_attempt = claim.attempt
            if invocation_attempt == 1 and not claim.manual:
                ladder = Ladder()
            elif known_ladder is None and (claim.manual or claim.attempt > 1) and self.carry_retry_budgets:
                # A relaunch in a new process restores the ladder position.
                ladder = Ladder.from_cursor(claim)
            self._ladder_map()[name] = ladder
            if ladder.fresh_pending and resume_state.is_file():
                ladder.fresh_pending = False
            if policy_step is not None:
                ladder.begin(policy_step)
            if resumelib.enabled():
                resumelib.update_turn(
                    resume_logical,
                    rate_limit_attempt=attempt,
                    policy_attempt=policy_attempt,
                    transient_attempt=transient_attempt,
                    invocation_attempt=invocation_attempt,
                    retry_reason="manual" if claim.manual else retry_reason,
                    **ladder.cursor(),
                )
            if invocation_attempt == 1:
                _clear_attempt_archives((*attempt_files, *_policy_compaction_archives(files["log"])))
                _clear_resume_state(resume_state)
                if not claim.manual:
                    self.prepare_fresh_outputs(ws, name)
            else:
                archived_attempts = _archive_attempt(attempt_files, invocation_attempt - 1)
            if policy_step is Step.FRESH:
                # The fresh conversation keeps the workspace, not the session.
                _clear_resume_state(resume_state)
                _resource_note_policy(ws.work_dir(name), "fresh_conversation")
            elif policy_step is Step.COMPACT:
                compaction_receipt = _attempt_path(policy_recovery.compaction_receipt(files["log"]), invocation_attempt)
        resumable = resume_state.is_file()
        prompt_reason = (
            "manual" if claim.manual else ("policy" if policy_attempt > 0 and not resumable else retry_reason)
        )
        prompt = _policy_turn_prompt(
            prompt,
            prompt_reason,
            resumable=resumable,
            manual_extra=self._manual_prompt_extra(ws, name) if claim.manual else "",
            step=policy_step,
            ladder=ladder,
        )
        prompt = materialize_skill_refs(prompt, adapter)
        files["prompt"].write_text(prompt)
        print(f"[{_ts()}] Launching agent: {name}")
        if dry_run:
            tuning = _model_effort_argv(adapter, self._model, self._effort, self._codex_profile)
            tuning_text = (" " + " ".join(tuning)) if tuning else ""
            print(
                f"  [DRY RUN] {adapter} {self.dry_prompt_flag}=<prompt> "
                f"--max-turns={max_turns} --claude-alias={claude_alias}{tuning_text} "
                f"--log={files['log']} --resume-state={resume_state} --background"
            )
            print(f"  Prompt saved: {files['prompt']}")
            return None
        system_prompt_args = _system_prompt_argv(files["prompt"])
        # Generic stop-gate interface (src/specular/stop_gate.py): tell the
        # adapter which phase this agent runs and where its work dir is, so
        # hook-capable adapters arm the completion gate. Per-launch env copy,
        # not os.environ: targets differ under --max-parallel.
        env = os.environ.copy()
        env.pop("SPECULAR_CI_BORROW_LEASE", None)
        for key in (RESOURCE_INVOCATION_ENV, RESOURCE_ROOT_ENV, RESOURCE_PHASE_ENV):
            env.pop(key, None)
        env["SPECULAR_PHASE"] = self.key
        env["SPECULAR_WORK_DIR"] = str(ws.work_dir(name))
        env["SPECULAR_ROOT"] = str(SPECULAR_ROOT)
        if repo_dir:
            env["SPECULAR_TARGET_REPO_DIR"] = repo_dir
        if ws.uses_private_source():
            env["PWD"] = str(launch_cwd)
            sanitize_snapshot_git_environment(env, ceiling=ws.private_git_ceiling([name]))
        else:
            env["PWD"] = str(launch_cwd)
        work_dir = ws.work_dir(name)
        with contextlib.suppress(OSError):
            activity_sidecar.unlink()
        # SPECULAR_PROGRESS=off disables the retained activity sidecar and live
        # reporting. Resume-capable adapters may still consume a private
        # structured stream so they can durably capture the exact native session
        # ID; that temporary capture is not progress telemetry.
        env.pop("SPECULAR_ACTIVITY_LOG", None)
        if progress.enabled():
            env["SPECULAR_ACTIVITY_LOG"] = str(activity_sidecar)
        # Do not report launcher plumbing as agent work. The generic adapter
        # contract derives raw/usage data from the .log stem, so ignore those
        # files as well when they live in the workspace.
        runtime_files = (
            files["prompt"],
            _system_prompt_path(files["prompt"]),
            files["pid"],
            files["log"],
            _last_message_path(files["log"]),
            activity_sidecar,
            files["log"].with_suffix(".raw.json"),
            files["log"].with_suffix(".usage.json"),
            resume_state,
        )
        ignored: set[Path] = set()
        for path in runtime_files:
            with contextlib.suppress(ValueError):
                ignored.add(path.relative_to(work_dir))
        snapshot = progress.workspace_snapshot(work_dir, ignored)
        if policy_step is Step.FRESH:
            ladder.baseline = policy_recovery.workspace_snapshot(
                [work_dir], [*runtime_files, *_policy_compaction_archives(files["log"])]
            )
        prelaunch_log_stamp = progress.file_stamp(files["log"])
        activity_log = activity_sidecar
        prelaunch_activity_stamp = progress.file_stamp(activity_log)
        proc: subprocess.Popen[bytes] | None = None
        launched: progress.RunningAgent | None = None
        try:
            usage_path = files["log"].with_suffix(".usage.json")
            _resource_note_agent(
                work_dir,
                files["log"],
                attempt=invocation_attempt,
                archived_usage_path=archived_attempts.get(usage_path),
            )
            command = [
                str(adapter),
                f"--prompt-file={files['prompt']}",
                f"--max-turns={max_turns}",
                f"--claude-alias={claude_alias}",
                *_model_effort_argv(adapter, self._model, self._effort, self._codex_profile),
                f"--log={files['log']}",
                f"--resume-state={resume_state}",
                *system_prompt_args,
                "--background",
            ]
            if self.key in CONTEXT_CONTROL_PHASES:
                command = [sys.executable, str(SCRIPT_DIR / "context_runner.py"), *command]
            if compaction_receipt is not None:
                command = policy_recovery.compact_command(
                    command,
                    adapter_name=adapter.stem,
                    resume_state=resume_state,
                    receipt=compaction_receipt,
                    claude_alias=claude_alias,
                    usage=usage_path,
                    root=SPECULAR_ROOT,
                )
            tlc_tasks.prepare_environment(env, files["log"], SPECULAR_ROOT)
            proc = subprocess.Popen(
                command,
                env=env,
                cwd=launch_cwd,
                start_new_session=True,
                pass_fds=resumelib.inherited_run_lock_fds(),
            )
            launched = progress.RunningAgent(
                name=name,
                proc=proc,
                work_dir=work_dir,
                log=files["log"],
                activity_log=activity_log,
                ignored=ignored,
                reported_snapshot=snapshot,
                log_stamp=prelaunch_log_stamp,
                activity_stamp=prelaunch_activity_stamp,
                adapter_name=adapter.stem,
                target=target,
                attempt=attempt,
                policy_attempt=policy_attempt,
                transient_attempt=transient_attempt,
                invocation_attempt=invocation_attempt,
                resume_state=resume_state,
                policy_step=policy_step.value if policy_step is not None else "",
                policy_receipt=compaction_receipt,
            )
            if owner is not None:
                owner.append(launched)
            files["pid"].write_text(f"{proc.pid}\n")
            print(f"  PID={proc.pid}  Log: {files['log']}")
        except BaseException:
            # Own the Popen immediately: construction, registration, pid writes,
            # logging, and signal delivery all stay inside the cleanup boundary.
            if proc is not None:
                self._terminate_processes([proc], announce=False)
            if owner is not None and launched in owner:
                owner.remove(launched)
            raise
        return launched


def _model_effort_argv(
    adapter: Path,
    model: str | None,
    effort: str | None,
    codex_profile: str | None = None,
) -> list[str]:
    """Build adapter tuning flags without collapsing "unset" and "empty".

    Claude phase launches deliberately default to ``max`` so an ambient
    ``CLAUDE_EFFORT`` injected by an IDE cannot silently downgrade a pipeline.
    Codex and Copilot receive no effort flag when unspecified and therefore use
    their own environment/config defaults.  An explicit empty value is always
    forwarded so the adapter can clear its environment fallback and return to
    the underlying CLI's configured default.  A Codex profile is forwarded only
    when one was selected.
    """
    argv: list[str] = []
    if model is not None:
        argv.append(f"--model={model}")
    if effort is not None:
        argv.append(f"--effort={effort}")
    elif adapter.stem == "claude-code":
        argv.append("--effort=max")
    if codex_profile is not None:
        argv.append(f"--codex-profile={codex_profile}")
    return argv


def _codex_profile_option_error(agent: str, codex_profile: str | None) -> str | None:
    """Reject a Codex profile that the selected adapter cannot honor."""
    if codex_profile is None:
        return None
    if agent != "codex":
        return f"--codex-profile requires --agent=codex (got --agent={agent})"
    name_error = codex_profile_name_error(codex_profile)
    if name_error is not None:
        return f"--codex-profile {name_error}"
    return None


def _checkpoint_tuning(adapter: Path, model: str | None, effort: str | None) -> tuple[str | None, str | None]:
    """Return the exact tuning values forwarded to the adapter."""
    forwarded_model: str | None = None
    forwarded_effort: str | None = None
    for arg in _model_effort_argv(adapter, model, effort):
        if arg.startswith("--model="):
            forwarded_model = arg.removeprefix("--model=")
        elif arg.startswith("--effort="):
            forwarded_effort = arg.removeprefix("--effort=")
    return forwarded_model, forwarded_effort


def _last_message_path(log_file: Path) -> Path:
    """Mirror the Codex adapter's bash `${log_file%.log}` derivation."""
    raw = str(log_file)
    stem = raw[:-4] if raw.endswith(".log") else raw
    return Path(stem + ".last-message.txt")


def run_agent_blocking(
    adapter: Path,
    prompt: str,
    prompt_file: Path,
    log_file: Path,
    *,
    phase_key: str,
    work_dir: Path,
    claude_alias: str,
    gate_work_dir: Path | None = None,
    cwd: str | Path | None = None,
    max_turns: str = "0",
    stop_gate: bool = False,
    model: str | None = None,
    effort: str | None = None,
    codex_profile: str | None = None,
    policy_retries: int = DEFAULT_POLICY_RETRIES,
    transient_resumes: int = DEFAULT_TRANSIENT_RESUMES,
    policy_state: PolicyRetryState | None = None,
    resume_logical: tuple[str, ...] | None = None,
    resume_phase: str | None = None,
    resume_target: str = "",
    resume_kind: str = "turn",
    resume_finding_id: str | None = None,
    manual_prompt_extra: str = "",
    resume_from: Path | None = None,
) -> tuple[int, str]:
    """Run an agent turn, blocking, and return (returncode, log text).

    The blocking sibling of `Phase._launch`: it shares the same adapter path, the
    same flag set (`--prompt-file` / `--max-turns` / `--claude-alias` /
    `--model` / `--effort` / `--log`), and the same stop-gate env keys — but
    drops `--background` so the caller can read the result before issuing the
    next turn. That is the shape a per-finding confirmation debate needs (turn
    N+1 reads turn N's output), which the fire-all-then-wait `_launch` loop
    cannot express.

    ``SPECULAR_WORK_DIR`` remains the target workspace used by the outer sandbox.
    ``gate_work_dir`` may narrow the execution gate's state and PID scan to one
    parallel worker without narrowing that sandbox; it defaults to ``work_dir``.
    Per-turn calls use a phase key with no deliverable contract by default: a
    phase deliverable (`confirmed-bugs.md`) exists only after all findings
    aggregate, never after one turn. ``stop_gate=True`` opts back into the
    original phase key and therefore its deliverable contract. Rate-limit (exit
    75) is the caller's concern. A provider policy block (exit 76) advances up
    to ``policy_retries`` continuation levels. A retryable provider/transport
    failure (exit 74) resumes up to ``transient_resumes`` times with bounded
    backoff; a credential-refresh failure (exit 72) takes the same path only
    while fewer than ``AUTH_REFRESH_RESUMES`` resumes have been used. Every
    retry reuses the exact native session captured in a state
    file; if the CLI failed before emitting an ID, Specular safely replays the
    original prompt. Callers that automatically replay exit 75 may pass
    ``policy_state`` so the native session and both budgets survive that wait.
    The caller must discard that state after any non-75 terminal result.
    ``resume_from`` binds a new logical turn to another turn's native session
    state, so its first invocation continues that exact conversation. Its
    retries replay the original prompt (with the policy note after a policy
    block) instead of a generic continuation. The caller must use that turn's
    cwd, adapter, and tuning.
    """
    if policy_retries < 0:
        raise ValueError("policy_retries must be a non-negative integer")
    if transient_resumes < 0:
        raise ValueError("transient_resumes must be a non-negative integer")
    caller_cwd = Path.cwd()
    adapter = adapter if adapter.is_absolute() else (caller_cwd / adapter).resolve()
    prompt_file = prompt_file if prompt_file.is_absolute() else (caller_cwd / prompt_file).resolve()
    log_file = log_file if log_file.is_absolute() else (caller_cwd / log_file).resolve()
    work_dir = work_dir if work_dir.is_absolute() else (caller_cwd / work_dir).resolve()
    gate_dir = gate_work_dir or work_dir
    gate_dir = gate_dir if gate_dir.is_absolute() else (caller_cwd / gate_dir).resolve()
    run_cwd = None if cwd is None else Path(cwd)
    if run_cwd is not None and not run_cwd.is_absolute():
        run_cwd = (caller_cwd / run_cwd).resolve()

    prompt = materialize_skill_refs(prompt, adapter)
    prompt_file.parent.mkdir(parents=True, exist_ok=True)
    last_message_file = _last_message_path(log_file)
    resume_state = _resume_state_path(log_file)
    activity_file = log_file.with_suffix(".activity.jsonl")
    attempt_files = (
        prompt_file,
        log_file,
        last_message_file,
        activity_file,
        log_file.with_suffix(".raw.json"),
        log_file.with_suffix(".usage.json"),
    )
    env = os.environ.copy()
    env.pop("SPECULAR_CI_BORROW_LEASE", None)
    for key in (RESOURCE_INVOCATION_ENV, RESOURCE_ROOT_ENV, RESOURCE_PHASE_ENV):
        env.pop(key, None)
    env["SPECULAR_PHASE"] = phase_key if stop_gate else f"{phase_key}_turn"
    env["SPECULAR_WORK_DIR"] = str(work_dir)
    env["SPECULAR_STOP_GATE_WORK_DIR"] = str(gate_dir)
    # subprocess cwd changes the process's real working directory but does not
    # rewrite an explicitly inherited PWD.  OpenCode prefers PWD over getcwd()
    # when selecting its project root, so keep both views on the trusted cwd.
    if run_cwd is not None:
        env["PWD"] = str(run_cwd)
    if env.get(SNAPSHOT_MODE_ENV):
        # Confirmation agents start in a trusted output cwd, then work in the
        # sibling private source.  The ceiling therefore belongs to the target
        # root, not the launch cwd.
        git_ceiling = str(work_dir.resolve().parent)
        if os.pathsep in git_ceiling:
            raise RuntimeError("private target path cannot be represented in GIT_CEILING_DIRECTORIES")
        sanitize_snapshot_git_environment(env, ceiling=git_ceiling)
    if run_cwd is not None:
        _pin_sandbox_config(env, caller_cwd)
    cmd = [
        str(adapter),
        f"--prompt-file={prompt_file}",
        f"--max-turns={max_turns}",
        f"--claude-alias={claude_alias}",
        *_model_effort_argv(adapter, model, effort, codex_profile),
        f"--log={log_file}",
        f"--resume-state={resume_state}",
        *_system_prompt_argv(prompt_file),
    ]
    state = policy_state if policy_state is not None else PolicyRetryState()
    # Parallel confirmation turns share a phase key; name the target and finding.
    tlc_wait_name = " ".join(filter(None, (resume_target, resume_finding_id))) or phase_key
    claim = resumelib.ResumeClaim(attempt=1, manual=False, resumable=False)
    if resume_logical is not None:
        checkpoint_model, checkpoint_effort = _checkpoint_tuning(adapter, model, effort)
        claim = resumelib.prepare_turn(
            resume_logical,
            phase=resume_phase or phase_key,
            target=resume_target,
            kind=resume_kind,
            adapter=adapter,
            model=checkpoint_model,
            effort=checkpoint_effort,
            codex_profile=codex_profile,
            claude_alias=claude_alias,
            cwd=run_cwd,
            resume_state=resume_state,
            prompt_file=prompt_file,
            log_file=log_file,
            finding_id=resume_finding_id,
        )
    with state._lock:
        if claim.attempt > 1 and state.invocation_attempt == 0:
            # First sight of this turn in this process: restore its ladder position.
            state.ladder = Ladder.from_cursor(claim)
        if claim.attempt > 1:
            state.policy_attempt = max(state.policy_attempt, claim.policy_attempt)
            state.transient_attempt = max(state.transient_attempt, claim.transient_attempt)
            state.invocation_attempt = max(
                state.invocation_attempt,
                claim.invocation_attempt,
                claim.attempt - 1,
            )
            if not claim.manual and state.retry_reason == "fresh":
                state.retry_reason = claim.retry_reason
        if not 0 <= state.policy_attempt <= policy_retries:
            raise ValueError("policy_state attempt must be within policy_retries")
        if not 0 <= state.transient_attempt <= transient_resumes:
            raise ValueError("policy_state transient attempt must be within transient_resumes")
        if claim.manual:
            state.resume_state = resume_state
            state.retry_reason = "manual"
        if state.resume_state is None:
            _clear_attempt_archives((*attempt_files, *_policy_compaction_archives(log_file)))
            _clear_resume_state(resume_state)
            state.resume_state = resume_state
        elif state.resume_state != resume_state:
            raise ValueError("policy_state belongs to a different logical turn")
        # A fresh recovery conversation deliberately leaves the seeded session.
        if resume_from is not None and not resume_state.is_file() and state.ladder.conversation == 0:
            _seed_resume_state(resume_from, resume_state)

        def persist_cursor() -> None:
            if resume_logical is not None:
                resumelib.update_turn(
                    resume_logical,
                    rate_limit_attempt=claim.rate_limit_attempt,
                    policy_attempt=state.policy_attempt,
                    transient_attempt=state.transient_attempt,
                    invocation_attempt=state.invocation_attempt,
                    retry_reason=state.retry_reason,
                    **state.ladder.cursor(),
                )

        # Confirmation agents start in a hidden per-turn cwd inside their finding
        # directory, so that cwd is observed as its own root.
        progress_roots = [gate_dir, *([run_cwd] if run_cwd is not None and run_cwd != gate_dir else [])]
        runtime_files = [
            *_policy_runtime_files(log_file, prompt_file, _system_prompt_path(prompt_file)),
        ]

        def snapshot() -> policy_recovery.Snapshot:
            return policy_recovery.workspace_snapshot(progress_roots, runtime_files)

        keep_tlc_tasks = False
        try:
            while True:
                policy_attempt = state.policy_attempt
                step, state.policy_step = state.policy_step, None
                if state.ladder.fresh_pending and resume_state.is_file():
                    state.ladder.fresh_pending = False
                if step is not None:
                    state.ladder.begin(step)
                state.invocation_attempt += 1
                archived_attempts: dict[Path, Path] = {}
                if state.invocation_attempt > 1:
                    archived_attempts = _archive_attempt(attempt_files, state.invocation_attempt - 1)
                persist_cursor()
                receipt: Path | None = None
                if step is Step.FRESH:
                    # The fresh conversation keeps the workspace, not the session.
                    _clear_resume_state(resume_state)
                    _resource_note_policy(work_dir, "fresh_conversation")
                    state.ladder.baseline = snapshot()
                elif step is Step.COMPACT:
                    receipt = _attempt_path(policy_recovery.compaction_receipt(log_file), state.invocation_attempt)
                # A turn seeded from another session may fail before the provider
                # records its request, so every retry replays that request.
                resumable = resume_state.is_file() and resume_from is None
                prompt_reason = "policy" if policy_attempt > 0 and not resumable else state.retry_reason
                current_prompt = _policy_turn_prompt(
                    prompt,
                    prompt_reason,
                    resumable=resumable,
                    manual_extra=manual_prompt_extra if state.retry_reason == "manual" else "",
                    step=step,
                    ladder=state.ladder,
                )
                if resume_from is not None and state.retry_reason == "manual":
                    current_prompt += manual_prompt_extra  # like every other manual continuation
                prompt_file.write_text(current_prompt)
                with contextlib.suppress(OSError):
                    log_file.unlink()
                if adapter.stem == "codex":
                    with contextlib.suppress(OSError):
                        last_message_file.unlink()

                usage_path = log_file.with_suffix(".usage.json")
                _resource_note_agent(
                    work_dir,
                    log_file,
                    attempt=state.invocation_attempt,
                    archived_usage_path=archived_attempts.get(usage_path),
                )
                run_cmd = cmd
                if receipt is not None:
                    run_cmd = policy_recovery.compact_command(
                        cmd,
                        adapter_name=adapter.stem,
                        resume_state=resume_state,
                        receipt=receipt,
                        claude_alias=claude_alias,
                        usage=usage_path,
                        root=SPECULAR_ROOT,
                    )
                keep_tlc_tasks = False
                compaction_failed = False
                next_step: Step | None = None
                retry = False
                try:
                    tlc_tasks.prepare_environment(env, log_file, SPECULAR_ROOT)
                    rc = subprocess.run(
                        run_cmd,
                        env=env,
                        cwd=run_cwd,
                        pass_fds=resumelib.inherited_run_lock_fds(),
                    ).returncode
                    if receipt is not None:
                        if policy_recovery.compaction_completed(receipt):
                            _resource_note_policy(work_dir, "compaction")
                        else:
                            # The wrapper did not start the agent: no new TLC
                            # tasks to wait for, and the step's unit is reused.
                            compaction_failed = rc == POLICY_BLOCKED_RC
                    if rc == POLICY_BLOCKED_RC:
                        if compaction_failed:
                            _resource_forget_agent(work_dir, log_file)
                            state.ladder.compaction_failed()
                        else:
                            _resource_note_policy(work_dir, "interruption")
                            _wait_policy_tlc(tlc_wait_name, work_dir, log_file)
                        next_step = _policy_plan(
                            state.ladder,
                            spent=policy_attempt - (1 if compaction_failed else 0),
                            budget=policy_retries,
                            resume_state=resume_state,
                            adapter_name=adapter.stem,
                            codex_profile=codex_profile,
                            snapshot=snapshot,
                        )
                        retry = next_step is not None
                    # The policy retry below continues this turn; keep its TLC tasks.
                    keep_tlc_tasks = retry
                finally:
                    if not keep_tlc_tasks:
                        tlc_tasks.stop_owned_tasks(work_dir, log_file)
                persist_cursor()
                # Codex stdout is a complete CLI transcript, not the assistant's final
                # response. The adapter keeps that transcript in `log_file` for
                # diagnosis and asks `codex exec --output-last-message` for the response
                # separately. A missing Codex sidecar is an incomplete turn; never
                # reinterpret the CLI transcript as an assistant answer. Other
                # adapters' log contract remains result-only.
                result_file = last_message_file if adapter.stem == "codex" else log_file
                text = result_file.read_text(errors="replace") if result_file.is_file() else ""
                # Resource runtime is target-level wall time. A Phase 4a target can
                # have sibling turns running, so only outer target schedulers pause it.
                transient_limit = _transient_resume_limit(rc, transient_resumes)
                if transient_limit is not None and state.transient_attempt < transient_limit:
                    state.transient_attempt += 1
                    state.retry_reason = "transient"
                    persist_cursor()
                    delay = _transient_resume_delay(state.transient_attempt)
                    mode = "resuming the exact session" if resume_state.is_file() else "retrying the original request"
                    print(
                        f"[{_ts()}] {_transient_failure_label(rc).capitalize()}; {mode} "
                        f"({state.transient_attempt}/{transient_limit}) after {delay:g}s"
                    )
                    time.sleep(delay)
                    continue
                if rc == POLICY_BLOCKED_RC and retry:
                    state.policy_attempt = policy_attempt if compaction_failed else policy_attempt + 1
                    state.retry_reason = "policy"
                    state.policy_step = next_step
                    persist_cursor()
                    cause = (
                        "Session compaction failed"
                        if compaction_failed
                        else "Provider policy interrupted the agent turn"
                    )
                    print(
                        f"[{_ts()}] {cause}; retrying with a revised request "
                        f"({state.policy_attempt}/{policy_retries}){_policy_retry_note(next_step, state.ladder)}"
                    )
                    continue
                if rc == POLICY_BLOCKED_RC and state.ladder.stalled_out():
                    print(f"[{_ts()}] Provider policy interrupted the agent turn{_policy_stop_note(state.ladder)}")
                if rc == quota.RATE_LIMIT_RC:
                    state.retry_reason = "rate_limit"
                    persist_cursor()
                return rc, text
        except BaseException:
            if keep_tlc_tasks:
                tlc_tasks.stop_owned_tasks(work_dir, log_file)
            raise


class CodeAnalysisPhase(Phase):
    key = "code_analysis"
    next_phase_key = "spec_generation"
    title = "Specular — Code Analysis Batch Runner"
    usage = r"""
Batch launcher: spawn one agent per target system for code analysis.
Each agent follows the code-analysis skill methodology and produces a modeling brief.

Usage:
  specular analyze [options] "name|github|lang|reference" [...]

Single-target (run from your project directory):
  cd my-project
  specular analyze "myproject|me/myproject|Go|Raft"

Batch (run from a directory containing multiple targets):
  cd case-studies
  specular analyze \
    "braft|brpc/braft|C++|Raft (Ongaro 2014)" \
    "sofa-jraft|sofastack/sofa-jraft|Java|Raft (Ongaro 2014)"

Options:
  --dry-run           Print commands without executing
  --check             Only verify repos exist
  --max-parallel=N    Max concurrent agents (default: 1)
  --max-turns=N       Max agent turns (default: 0 = unlimited)
  --policy-retries=N  Policy-block recovery retries (default: 40; 0 disables)
  --transient-resumes=N  Transient provider/transport session resumes (default: 20; 0 disables)
  --agent=NAME        Agent adapter to use (default: claude-code)
  --claude-alias=NAME Claude CLI profile (default: claude)
  --model=NAME        Model forwarded to the selected adapter
  --effort=LEVEL      Reasoning effort forwarded to the selected adapter
  --codex-profile=NAME  Codex config profile ($CODEX_HOME/NAME.config.toml; codex only)
  --artifact=PATH     Source code path (default: $PWD for single target,
                      $PWD/<name>/artifact/<repo>/ for batch)

"""
    check_header = "Checking repositories..."
    check_fail_msg = (
        "ERROR: Some repositories are missing. Use --artifact=<path> or place repos under <name>/artifact/<repo>/."
    )
    check_ok_msg = "All repos OK."

    def target_name(self, target: str) -> str:
        # code_analysis targets are "name|github|lang|reference"; name is field 1.
        return _trim(target.split("|", 1)[0])

    def check(self, ws: Workspace, names: list[str]) -> bool:
        ok = True
        for name in names:
            repo_dir = ws.find_repo_dir(name)
            if repo_dir:
                # An explicit --artifact has already been validated as a
                # directory, but it need not be a Git checkout. Degrade the
                # optional commit count to "?" when git cannot inspect it.
                commits = "?"
                if Path(repo_dir).is_dir():
                    r = subprocess.run(
                        ["git", "rev-list", "--count", "HEAD"],
                        cwd=repo_dir,
                        capture_output=True,
                        text=True,
                    )
                    if r.returncode == 0:
                        commits = r.stdout.strip()
                print(f"  OK  {name} ({commits} commits)")
            else:
                print(f"  MISSING  {name} — use --artifact=<path> or place repo at {name}/artifact/<repo>/")
                ok = False
        return ok

    def agent_files(self, ws: Workspace, name: str) -> AgentFiles:
        wd = ws.work_dir(name)
        return {"log": wd / "agent.log", "pid": wd / "agent.pid", "prompt": wd / ".prompt.md", "mkdirs": [wd]}

    def build_prompt(self, ws: Workspace, target: str) -> str:
        # maxsplit=3: bash `IFS='|' read -r name github lang reference` folds any
        # further '|'-separated content (pipes included) into the reference field.
        parts = [_trim(x) for x in target.split("|", 3)]
        parts += [""] * (4 - len(parts))
        name, github, language, reference = parts[0], parts[1], parts[2], parts[3]
        repo_dir = ws.find_repo_dir(name)
        work_dir = ws.work_dir(name)
        prompt = f"""# Code Analysis Task

You are analyzing the following system:

- **Name**: {name}
- **GitHub**: {github}
- **Language**: {language}
- **Reference Algorithm**: {reference}
- **Repository**: {repo_dir}
- **Working Directory**: {work_dir}

## Instructions

Use the installed Specular skill {prompt_skill_ids("code-analysis")}. Read it in full and follow it exactly — it is the single source of methodology (its 4 phases, references, rules, Scenario modeling-brief format, and Category A/B handling).

Do everything the skill specifies. Do not add, relax, or override any step here. Scale the work to the requested scope; the skill sets no fixed counts or document-size targets.

## Output

Write your outputs to:
- `{work_dir}/modeling-brief.md` — The primary deliverable (handoff to Spec Generation)
- `{work_dir}/defect-ledger.json` — The brief's defect ledger (§ 6.2) in JSON (handoff to Bug Confirmation)
- `{work_dir}/analysis-report.md` — Detailed audit trail of all findings
"""
        prompt += notes_section(work_dir, first=True)
        return self._with_extra(ws, name, prompt)

    def summarize(self, ws: Workspace, names: list[str]) -> None:
        print()
        print("========================================")
        print(" Results")
        print("========================================")
        for name in names:
            wd = ws.work_dir(name)
            brief = wd / "modeling-brief.md"
            report = wd / "analysis-report.md"
            if brief.is_file():
                n = _wc_l(brief)
                print(f"  OK  {name} -> modeling-brief.md ({n} lines)")
            elif report.is_file():
                n = _wc_l(report)
                print(f"  ~~  {name} -> analysis-report.md only ({n} lines, no modeling brief)")
            else:
                print(f"  --  {name} (no output)")


class SpecGenerationPhase(Phase):
    key = "spec_generation"
    next_phase_key = "harness_generation"
    title = "Specular — Spec Generation Batch Runner"
    usage = r"""
Batch launcher: spawn one agent per target system for TLA+ spec generation.
Each agent follows the spec-generation skill methodology and produces base/MC/Trace specs.

Usage:
  specular specgen [options] "name" [...]

Example:
  specular specgen cometbft
  specular specgen braft sofa-jraft dragonboat

Options:
  --dry-run           Print commands without executing
  --check             Only verify prerequisites exist
  --max-parallel=N    Max concurrent agents (default: 1)
  --max-turns=N       Max agent turns (default: 0 = unlimited)
  --policy-retries=N  Policy-block recovery retries (default: 40; 0 disables)
  --transient-resumes=N  Transient provider/transport session resumes (default: 20; 0 disables)
  --agent=NAME        Agent adapter to use (default: claude-code)
  --claude-alias=NAME Claude CLI profile (default: claude)
  --model=NAME        Model forwarded to the selected adapter
  --effort=LEVEL      Reasoning effort forwarded to the selected adapter
  --codex-profile=NAME  Codex config profile ($CODEX_HOME/NAME.config.toml; codex only)
  --artifact=PATH     Explicit path to the artifact repo (bypasses auto-detection)

Prerequisites:
  - Selected agent CLI installed and authenticated
  - modeling-brief.md exists at <name>/.specular-output/modeling-brief.md
  - Source repo cloned at <name>/artifact/<repo>/ (or supplied via --artifact)

"""
    check_header = "Checking prerequisites..."
    check_fail_msg = "ERROR: Missing prerequisites. Run code analysis first."

    def check(self, ws: Workspace, names: list[str]) -> bool:
        ok = True
        byom_path = _byom_path()
        for name in names:
            brief = ws.work_dir(name) / "modeling-brief.md"
            repo_dir = ws.find_repo_dir(name)
            if byom_path is not None and (byom_path.is_file() or byom_path.is_dir()):
                line = f"  {name:<20} BYOM input OK"
            elif byom_path is not None:
                line = f"  {name:<20} BYOM input MISSING"
                ok = False
            elif brief.is_file():
                lines = _wc_l(brief)
                line = f"  {name:<20} modeling-brief.md ({lines} lines)"
            else:
                line = f"  {name:<20} MISSING modeling-brief.md"
                ok = False
            line += "  repo OK" if repo_dir else "  repo MISSING"
            if not repo_dir:
                ok = False
            print(line)
        return ok

    def agent_files(self, ws: Workspace, name: str) -> AgentFiles:
        wd = ws.work_dir(name)
        return {
            "log": wd / "spec-gen.log",
            "pid": wd / "spec-gen.pid",
            "prompt": wd / ".spec-gen-prompt.md",
            "mkdirs": [wd / "spec"],
        }

    def build_prompt(self, ws: Workspace, target: str) -> str:
        name = self.target_name(target)
        wd = ws.work_dir(name)
        spec_dir = wd / "spec"
        brief = wd / "modeling-brief.md"
        repo_dir = ws.find_repo_dir(name)
        byom_path = _byom_path()
        if byom_path is not None:
            prompt = f"""# BYOM Phase 2 Task: {name}

Use the installed Specular skill {prompt_skill_ids("byom")}. Read it in full and complete its Phase 2 responsibilities for this target.

- **User-provided artifacts**: {byom_path}
- **Source code**: {repo_dir}
- **Target workspace**: {wd}

Combine those artifacts with the target-specific instructions below. Reuse supplied work, perform the focused Scenario supplement, and leave the ordinary Phase 2 outputs ready for the harness phase.
"""
            prompt += notes_section(wd, first=False)
            return self._with_extra(ws, name, prompt)
        prompt = f"""# TLA+ Spec Generation Task

You are generating a TLA+ specification for: **{name}**

## Inputs

- **Modeling Brief**: {brief}
- **Source Code**: {repo_dir}
- **Output Directory**: {spec_dir}

## Instructions

Use the installed Specular skill {prompt_skill_ids("spec-generation")}. Read it in full and follow it exactly — it is the single source of methodology (its phases, references, rules, Category A/B handling, and the mandatory brief-coverage self-audit).

Do everything the skill specifies. Do not add, relax, or override any step here. Scale the work to the requested scope; the skill sets no fixed counts or document-size targets.

## Output

Create the output directory and write all files to:
  {spec_dir}/

Expected files:
- `{spec_dir}/base.tla` — Base specification
- `{spec_dir}/base.cfg` — Base config
- `{spec_dir}/MC.tla` — Model checking specification
- `{spec_dir}/MC.cfg` — Model checking config
- `{spec_dir}/brief-coverage.md` — Coverage audit mapping the requested scope and brief §2/§5/§6.1 to hunt cfgs and invariants
- `{spec_dir}/Trace.tla` — Trace validation specification
- `{spec_dir}/Trace.cfg` — Trace validation config
- `{spec_dir}/instrumentation-spec.md` — Instrumentation mapping
"""
        prompt += notes_section(wd, first=False)
        return self._with_extra(ws, name, prompt)

    def summarize(self, ws: Workspace, names: list[str]) -> None:
        print()
        print("========================================")
        print(" Results")
        print("========================================")
        for name in names:
            spec_dir = ws.work_dir(name) / "spec"
            base = spec_dir / "base.tla"
            mc = spec_dir / "MC.tla"
            trace = spec_dir / "Trace.tla"
            instr = spec_dir / "instrumentation-spec.md"
            count = sum(f.is_file() for f in (base, mc, trace, instr))
            if count == 4:
                n = _wc_l(base)
                print(f"  OK  {name} -> {count}/4 files (base.tla: {n} lines)")
            elif count > 0:
                print(f"  ~~  {name} -> {count}/4 files (incomplete)")
                if not base.is_file():
                    print("        missing: base.tla")
                if not mc.is_file():
                    print("        missing: MC.tla")
                if not trace.is_file():
                    print("        missing: Trace.tla")
                if not instr.is_file():
                    print("        missing: instrumentation-spec.md")
            else:
                print(f"  --  {name} (no output)")

    def monitor_line(self, ws: Workspace) -> str | None:
        return self._monitor(ws, "spec-gen.log", "  Monitor: tail -f */.specular-output/spec-gen.log")


class HarnessGenerationPhase(Phase):
    key = "harness_generation"
    next_phase_key = "spec_validation"
    title = "Specular — Harness Generation (Phase 2.5)"
    usage = r"""
Batch launcher: spawn one agent per target system for harness generation (Phase 2.5).
Each agent instruments the source code and collects NDJSON traces for spec validation.

Usage:
  specular harness [options] "name" [...]

Example:
  specular harness cometbft
  specular harness braft sofa-jraft dragonboat
  specular harness --artifact=/path/to/repo myproject

Options:
  --dry-run           Print commands without executing
  --check             Only verify prerequisites exist
  --max-parallel=N    Max concurrent agents (default: 1)
  --max-turns=N       Max agent turns (default: 0 = unlimited)
  --policy-retries=N  Policy-block recovery retries (default: 40; 0 disables)
  --transient-resumes=N  Transient provider/transport session resumes (default: 20; 0 disables)
  --agent=NAME        Agent adapter to use (default: claude-code)
  --claude-alias=NAME Claude CLI profile (default: claude)
  --model=NAME        Model forwarded to the selected adapter
  --effort=LEVEL      Reasoning effort forwarded to the selected adapter
  --codex-profile=NAME  Codex config profile ($CODEX_HOME/NAME.config.toml; codex only)
  --artifact=PATH     Explicit path to artifact repo (overrides auto-detection)

Prerequisites:
  - Selected agent CLI installed and authenticated
  - Phase 2 complete: spec/base.tla, spec/Trace.tla, spec/instrumentation-spec.md
  - Source repo at <name>/artifact/<repo>/ or specified via --artifact

"""
    check_header = "Checking prerequisites..."
    check_fail_msg = "ERROR: Missing prerequisites. Run spec generation (Phase 2) first."

    def check(self, ws: Workspace, names: list[str]) -> bool:
        ok = True
        byom_path = _byom_path()
        for name in names:
            spec_dir = ws.work_dir(name) / "spec"
            repo_dir = ws.find_repo_dir(name)
            line = f"  {name:<20}"
            if (spec_dir / "base.tla").is_file() and (spec_dir / "Trace.tla").is_file():
                line += "specs OK"
            else:
                line += "specs MISSING"
                ok = False
            if (spec_dir / "instrumentation-spec.md").is_file():
                line += "  instr OK"
            else:
                line += "  instr MISSING"
                ok = False
            if byom_path is not None:
                if (ws.work_dir(name) / "modeling-brief.md").is_file():
                    line += "  brief OK"
                else:
                    line += "  brief MISSING"
                    ok = False
            line += "  repo OK" if repo_dir else "  repo MISSING"
            if not repo_dir:
                ok = False
            print(line)
        return ok

    def agent_files(self, ws: Workspace, name: str) -> AgentFiles:
        wd = ws.work_dir(name)
        return {
            "log": wd / "harness-gen.log",
            "pid": wd / "harness-gen.pid",
            "prompt": wd / ".harness-gen-prompt.md",
            "mkdirs": [wd / "harness", wd / "traces"],
        }

    def build_prompt(self, ws: Workspace, target: str) -> str:
        name = self.target_name(target)
        wd = ws.work_dir(name)
        spec_dir = wd / "spec"
        repo_dir = ws.find_repo_dir(name)
        byom_path = _byom_path()
        if byom_path is not None:
            prompt = f"""# BYOM Phase 2.5 Task: {name}

Use the installed Specular skill {prompt_skill_ids("byom")}. Read it in full and complete its Phase 2.5 responsibilities for this target.

- **User-provided artifacts**: {byom_path}
- **Source code**: {repo_dir}
- **Specification workspace**: {spec_dir}
- **Target workspace**: {wd}

Combine those artifacts with the target-specific instructions below. Reuse supplied instrumentation, harnesses, and traces; fill only what is missing or unusable; then leave the ordinary Phase 2.5 outputs ready for validation.
"""
            prompt += notes_section(wd, first=False)
            return self._with_extra(ws, name, prompt)
        prompt = f"""# Trace Harness Generation Task: {name}

You are generating a trace harness for **{name}** — instrumenting the real source code to produce NDJSON traces for TLA+ trace validation.

## Inputs

- **Instrumentation spec**: {spec_dir}/instrumentation-spec.md
- **Trace spec**: {spec_dir}/Trace.tla + {spec_dir}/Trace.cfg
- **Base spec**: {spec_dir}/base.tla (for understanding spec actions)
- **Modeling brief**: {wd}/modeling-brief.md + {wd}/defect-ledger.json (the Scenarios and ledger rows the traces must reach)
- **Source code**: {repo_dir}

## Workflow

Use the installed Specular skill {prompt_skill_ids("harness-generation")}. Read it in full and follow it exactly — it is the single source of methodology (instrument real code, trace format, run.sh, real coverage and its target, end-to-end validation).

Do everything the skill specifies, including its coverage target. Do not add, relax, or override any step here.

## Output

Write all harness files to: {wd}/harness/
Collect traces to: {wd}/traces/

Expected outputs:
- `{wd}/harness/src/` — Trace emission module + test scenarios
- `{wd}/harness/apply.sh` — Apply instrumentation to artifact
- `{wd}/harness/run.sh` — One-command build + run + collect traces
- `{wd}/harness/INSTRUMENTATION.md` — Guide for Phase 3 agent to adjust instrumentation
- `{wd}/harness/trace-coverage.md` — Which model actions real executions cover, action by action
- `{wd}/traces/*.ndjson` — Trace files from test runs
"""
        prompt += notes_section(wd, first=False)
        return self._with_extra(ws, name, prompt)

    def summarize(self, ws: Workspace, names: list[str]) -> None:
        print()
        print("========================================")
        print(" Results")
        print("========================================")
        for name in names:
            wd = ws.work_dir(name)
            harness_dir = wd / "harness"
            traces_dir = wd / "traces"
            has_run = (harness_dir / "run.sh").is_file()
            has_guide = (harness_dir / "INSTRUMENTATION.md").is_file()
            trace_count = len(list(traces_dir.rglob("*.ndjson"))) if traces_dir.is_dir() else 0
            if has_run and trace_count > 0:
                print(f"  OK  {name} -> run.sh: yes, traces: {trace_count}")
                if not has_guide:
                    print("        warning: missing INSTRUMENTATION.md")
                coverage = output_contract.trace_coverage_headline(wd)
                if coverage:
                    print(f"        {coverage}")
                elif (wd / output_contract.TRACE_COVERAGE_FILE).is_file():
                    print("        warning: trace-coverage.md does not open with its coverage totals")
                else:
                    print("        warning: missing trace-coverage.md")
            elif has_run:
                print(f"  ~~  {name} -> run.sh: yes, traces: 0 (no traces generated)")
            else:
                print(f"  --  {name} (no harness output)")

    def monitor_line(self, ws: Workspace) -> str | None:
        return self._monitor(ws, "harness-gen.log", "  Monitor: tail -f */.specular-output/harness-gen.log")


class BugClassificationPhase(Phase):
    key = "bug_classification"
    title = "Specular — Bug Classification Batch Runner"
    usage = r"""
Batch launcher: spawn one agent per target system for Phase 4b final reporting.
Each agent reads the confirmed-bugs.md produced by Phase 4a (bug-confirmation),
writes bug-severity.md, then writes .summary-findings.md for the user-facing
summary. No new analysis, no repro work, and no modification to
confirmed-bugs.md.

Usage:
  specular classify [options] "name" [...]

Example:
  specular classify libgomp_3 autobahn_3

Options:
  --dry-run           Print commands without executing
  --check             Only verify prerequisites exist
  --max-parallel=N    Max concurrent agents (default: 1)
  --max-turns=N       Max agent turns (default: 0 = unlimited)
  --policy-retries=N  Policy-block recovery retries (default: 40; 0 disables)
  --transient-resumes=N  Transient provider/transport session resumes (default: 20; 0 disables)
  --agent=NAME        Agent adapter to use (default: claude-code)
  --claude-alias=NAME Claude CLI profile (default: claude)
  --model=NAME        Model forwarded to the selected adapter
  --effort=LEVEL      Reasoning effort forwarded to the selected adapter
  --codex-profile=NAME  Codex config profile ($CODEX_HOME/NAME.config.toml; codex only)

Prerequisites:
  - Confirmed bug report at <name>/confirmed-bugs.md (from Phase 4a)

"""
    check_header = "Checking prerequisites..."
    check_fail_msg = "ERROR: Missing prerequisites. Run Phase 4a ('specular confirm') first."
    accepts_artifact = False  # this launcher takes no --artifact
    artifact_rejection_message = (
        "ERROR: classify does not accept --artifact; this phase reads the existing "
        ".specular-output/confirmed-bugs.md and does not inspect source code."
    )
    dry_prompt_flag = "--prompt-file"  # its dry-run line shows --prompt-file=<prompt>

    def check(self, ws: Workspace, names: list[str]) -> bool:
        ok = True
        for name in names:
            cb = ws.work_dir(name) / "confirmed-bugs.md"
            line = f"  {name:<20}"
            if cb.is_file() and cb.stat().st_size > 0:
                line += "confirmed-bugs OK"
            else:
                line += "confirmed-bugs MISSING"
                ok = False
            print(line)
        return ok

    def agent_files(self, ws: Workspace, name: str) -> AgentFiles:
        wd = ws.work_dir(name)
        return {
            "log": wd / "bug-classification.log",
            "pid": wd / "bug-classification.pid",
            "prompt": wd / ".bug-classification-prompt.md",
            "mkdirs": [],  # bash does not mkdir; work_dir already exists (has confirmed-bugs.md)
        }

    def build_prompt(self, ws: Workspace, target: str) -> str:
        # NOTE: bash bug_classification generate_prompt does NOT inject .prompt-extra.
        name = self.target_name(target)
        wd = ws.work_dir(name)
        prompt = f"""# Final Bug Reporting Task: {name}

You are completing the Phase 4 final reports for **{name}**.

## Input

- **Confirmed bug report (from Phase 4a)**: {wd}/confirmed-bugs.md

## Output

- **Severity classification**: {wd}/bug-severity.md (you create this file)
- **Findings summary fragment**: {wd}/.summary-findings.md (you create this file)

## Methodology

Use the installed Specular skill {prompt_skill_ids("bug-classification")}. Read it in full and follow it exactly — it is the single source of methodology. For bug-severity.md, assign a four-tier Severity only to `REPRODUCED`, `ENV_LIMITED`, and `MASKED`; use `—` for `FALSE POSITIVE`, `NEEDS MORE INFO`, `DROPPED`, `PENDING REPAIR`, `DEFERRED`, and `INCOMPLETE`. Keep reproduced bugs, finding-tier entries, and no-severity dispositions separate in the mandatory Summary. Complete and validate bug-severity.md before starting .summary-findings.md. The findings summary must not contain severity classifications, internal reproduction levels, URLs, or Markdown links. Do not modify confirmed-bugs.md or any Status field.

Do everything the skill specifies. Do not add, relax, or override any step here.
"""
        byom_path = _byom_path()
        if byom_path is None:
            return prompt + notes_section(wd, first=False)
        prompt += f"""
## BYOM Modification Report

After completing and validating the normal Phase 4b outputs, use the installed Specular skill {prompt_skill_ids("byom")} and complete its final modification-report responsibility.

- **Original user-provided artifacts**: {byom_path}
- **Final target workspace**: {wd}
- **Required report**: {wd}/{BYOM_REPORT_FILENAME}

Compare the supplied artifacts with the final workspace, explain what was reused, modified, or added and why, and state any uncertain correspondence. Do not modify verification artifacts while writing this report.
"""
        prompt += notes_section(wd, first=False)
        return prompt + self._read_prompt_extra(ws, name)

    def prepare_fresh_outputs(self, ws: Workspace, name: str) -> None:
        filenames = ["bug-severity.md", ".summary-findings.md"]
        if _byom_path() is not None:
            filenames.append(BYOM_REPORT_FILENAME)
        for filename in filenames:
            path = ws.work_dir(name) / filename
            try:
                path.unlink()
            except FileNotFoundError:
                pass
            except OSError as exc:
                raise RuntimeError(f"cannot clear stale Phase 4b output {path}: {exc}") from exc

    def invalidate_target_output(self, ws: Workspace, name: str) -> None:
        invalidate_summary(ws.work_dir(name), ws.run_dir if ws.run_dir is not None else ws.cwd)

    def publish_target_output(self, ws: Workspace, name: str) -> None:
        publish_findings_summary(
            name,
            ws.work_dir(name),
            ws.run_dir if ws.run_dir is not None else ws.cwd,
        )

    def finalize_outputs(
        self,
        ws: Workspace,
        names: list[str],
        *,
        adapter: Path,
        dry_run: bool,
    ) -> list[tuple[str, int]]:
        if dry_run:
            return []
        failures: list[tuple[str, int]] = []
        for name in names:
            issues: list[str] = []
            report = ws.work_dir(name) / "bug-severity.md"
            try:
                report_info = report.lstat()
            except OSError:
                issues.append("bug-severity.md missing")
            else:
                if not stat.S_ISREG(report_info.st_mode):
                    issues.append("bug-severity.md is not a regular file")
                else:
                    try:
                        report_text = report.read_text()
                    except (OSError, UnicodeError):
                        issues.append("bug-severity.md unreadable")
                    else:
                        if not report_text.strip():
                            issues.append("bug-severity.md empty")
                        elif any(
                            heading not in report_text for heading in ("## Summary", "## Per-entry classification")
                        ):
                            issues.append("bug-severity.md has an invalid structure")

            fragment_issue: str | None = None
            fragment = ws.work_dir(name) / ".summary-findings.md"
            try:
                fragment_info = fragment.lstat()
            except OSError:
                fragment_issue = "missing"
            else:
                if not stat.S_ISREG(fragment_info.st_mode):
                    fragment_issue = "is not a regular file"
                else:
                    try:
                        fragment_text = fragment.read_text()
                        confirmed_text = (ws.work_dir(name) / "confirmed-bugs.md").read_text()
                    except (OSError, UnicodeError):
                        fragment_issue = "or confirmed-bugs.md is unreadable"
                    else:
                        if not fragment_text.strip():
                            fragment_issue = "empty"
                        else:
                            fragment_issue = findings_fragment_issue(fragment_text, confirmed_text)
            if fragment_issue is not None:
                print(
                    f"  WARNING: {name}: .summary-findings.md {fragment_issue}; "
                    "summary.md will omit the findings fragment"
                )
            if _byom_path() is not None:
                byom_report = ws.work_dir(name) / BYOM_REPORT_FILENAME
                try:
                    byom_report_info = byom_report.lstat()
                except OSError:
                    issues.append(f"{BYOM_REPORT_FILENAME} missing")
                else:
                    if not stat.S_ISREG(byom_report_info.st_mode):
                        issues.append(f"{BYOM_REPORT_FILENAME} is not a regular file")
                    else:
                        try:
                            byom_report_text = byom_report.read_text()
                        except (OSError, UnicodeError):
                            issues.append(f"{BYOM_REPORT_FILENAME} unreadable")
                        else:
                            if not byom_report_text.strip():
                                issues.append(f"{BYOM_REPORT_FILENAME} empty")
            if issues:
                print(f"  {name}: Phase 4b output invalid ({'; '.join(issues)})")
                failures.append((name, 1))
        return failures

    def summarize(self, ws: Workspace, names: list[str]) -> None:
        print()
        print("========================================")
        print(" Results")
        print("========================================")
        for name in names:
            wd = ws.work_dir(name)
            report = wd / "bug-severity.md"
            summary = wd / ".summary-findings.md"
            try:
                report_info = report.lstat()
            except OSError:
                report_info = None
            try:
                summary_info = summary.lstat()
            except OSError:
                summary_info = None
            summary_state = (
                "yes"
                if summary_info is not None and stat.S_ISREG(summary_info.st_mode) and summary_info.st_size > 0
                else "missing"
            )
            if report_info is not None and stat.S_ISREG(report_info.st_mode) and report_info.st_size > 0:
                text = report.read_text(errors="replace")  # bash grep is byte-safe
                total = _grep_num(text, "- Total entries:")
                bugs = _grep_num(text, "- Reproduced bugs:")
                findings = _grep_num(text, "- Severity-bearing findings:")
                critical = _grep_num(text, "- Critical:")
                high = _grep_num(text, "- High:")
                medium = _grep_num(text, "- Medium:")
                low = _grep_num(text, "- Low:")
                dispositions = _grep_num(text, "- No-severity dispositions:")
                print(
                    f"  {name}: entries={total}  bugs={bugs} findings={findings}  "
                    f"C={critical} H={high} M={medium} L={low}  dispositions={dispositions}  "
                    f"summary={summary_state}"
                )
            elif report_info is not None and stat.S_ISREG(report_info.st_mode):
                print(f"  {name}: bug-severity.md empty (check log)")
            else:
                print(f"  {name}: (no report — check log)")

    def monitor_line(self, ws: Workspace) -> str | None:
        # bash glob omits the .specular-output/ segment — replicated verbatim in legacy.
        return self._monitor(ws, "bug-classification.log", "  Monitor: tail -f */bug-classification.log")


class SpecValidationPhase(Phase):
    key = "spec_validation"
    next_phase_key = "bug_confirmation"
    title = "Specular — Spec Validation Batch Runner"
    usage = r"""
Batch launcher: spawn one agent per target system for spec validation.
Each agent iteratively runs trace validation and invariant checking using existing
skills until both pass. Harness and traces must already exist (Phase 2.5).

Usage:
  specular validate [options] "name" [...]

Example:
  specular validate cometbft
  specular validate braft sofa-jraft dragonboat
  specular validate --artifact=/path/to/repo myproject

Options:
  --dry-run           Print commands without executing
  --check             Run a lightweight prerequisite path check
  --repair            Repair mode: process OPEN repair requests (confirmation back-edge)
  --max-parallel=N    Max concurrent agents (default: 1)
  --max-turns=N       Max agent turns (default: 0 = unlimited)
  --policy-retries=N  Policy-block recovery retries (default: 40; 0 disables)
  --transient-resumes=N  Transient provider/transport session resumes (default: 20; 0 disables)
  --agent=NAME        Agent adapter to use (default: claude-code)
  --claude-alias=NAME Claude CLI profile (default: claude)
  --model=NAME        Model forwarded to the selected adapter
  --effort=LEVEL      Reasoning effort forwarded to the selected adapter
  --codex-profile=NAME  Codex config profile ($CODEX_HOME/NAME.config.toml; codex only)
  --artifact=PATH     Explicit path to the artifact repo (overrides auto-detection)

Prerequisites:
  - Spec files at <name>/.specular-output/spec/ (from Phase 2)
  - Source repo at <name>/artifact/<repo>/ or specified via --artifact

"""
    check_header = "Checking prerequisites..."
    check_fail_msg = "ERROR: Missing prerequisites. Run spec generation first."
    check_ok_msg = "Required path checks passed; review any warnings above."

    def parse_flag(self, arg: str, extra: dict[str, str | bool]) -> bool:
        if arg == "--repair":
            extra["repair"] = True
            return True
        return False

    def check(self, ws: Workspace, names: list[str]) -> bool:
        ok = True
        for name in names:
            spec_dir = ws.work_dir(name) / "spec"
            repo_dir = ws.find_repo_dir(name)
            line = f"  {name:<20}"
            base = spec_dir / "base.tla"
            if base.is_file() and (spec_dir / "MC.tla").is_file() and (spec_dir / "Trace.tla").is_file():
                line += f"specs OK ({_wc_l(base)}L)"
            else:
                line += "specs MISSING"
                ok = False
            if (spec_dir / "instrumentation-spec.md").is_file():
                line += "  instr OK"
            else:
                line += "  instr MISSING"
                ok = False
            line += "  repo OK" if repo_dir else "  repo MISSING"
            if not repo_dir:
                ok = False
            traces_dir = ws.work_dir(name) / "traces"
            n = len(list(traces_dir.rglob("*.ndjson"))) if traces_dir.is_dir() else 0
            line += f"  traces OK ({n})" if n > 0 else "  traces WARN (0 ndjson files)"
            print(line)
        return ok

    def agent_files(self, ws: Workspace, name: str) -> AgentFiles:
        wd = ws.work_dir(name)
        tag = "spec-repair" if ws.opts.get("repair") else "spec-validation"
        return {
            "log": wd / f"{tag}.log",
            "pid": wd / "spec-validation.pid",  # bash always writes spec-validation.pid
            "prompt": wd / f".{tag}-prompt.md",
            "mkdirs": [wd / "traces"],
        }

    def build_prompt(self, ws: Workspace, target: str) -> str:
        name = self.target_name(target)
        wd = ws.work_dir(name)
        spec_dir = wd / "spec"
        repo_dir = ws.find_repo_dir(name)
        if ws.opts.get("repair"):
            prompt = f"""# Spec Repair Task (confirmation back-edge): {name}

You are running spec validation in **REPAIR MODE**. The bug-confirmation phase handed
back counterexamples it judged to be spec / fault-model / invariant **artifacts** (not
real bugs), each recorded as a repair request. Use each request's cited evidence and
cross-check the relevant implementation, tests, documentation, and declared failure model
to revise the spec, fault model, or invariant so it faithfully expresses what the system
permits and guarantees; do not optimize merely for making the artifact disappear.
Run the complete conformance pass (full trace validation and model checking), update
the existing evidence and repair-request History, write the current violations to
`findings.json`, and mark each request CONSUMED. Do not run confirmation here.

## Inputs
- **Repair requests**: {spec_dir}/repair-requests/   (process ONLY status OPEN)
- **Spec directory**: {spec_dir}   (base.tla, MC.tla, Trace.tla, *.cfg, MC_hunt_*.cfg)
- **Source code**: {repo_dir}
- **Modeling brief**: {wd}/modeling-brief.md
- **Traces**: {wd}/traces/

## Methodology — use these installed skills and follow them exactly
- {prompt_skill_ids("bug-confirmation")} — apply its repair-request format, request state machine, and per-request repair procedure (how to repair each target, the full-trace soundness gate, and the OPEN → IN_REPAIR → CONSUMED transitions you own).
- {prompt_skill_ids("validation-workflow")} — repair and re-validate without overfitting, including the {prompt_skill_ids("tla-trace-workflow")} and {prompt_skill_ids("tla-checking-workflow")} skills it delegates to.

Process ONLY OPEN requests. Do everything those skills specify; do not add, relax, or override any step here.
"""
        else:
            prompt = f"""# Spec Validation Task: {name}

You are validating the TLA+ specification for **{name}** through iterative trace validation and invariant checking.

## Inputs

- **Spec directory**: {spec_dir}
  - base.tla, base.cfg — Base specification
  - MC.tla, MC.cfg — Model checking specification
  - Trace.tla, Trace.cfg — Trace validation specification
  - instrumentation-spec.md — Action-to-code mapping for harness generation
- **Source code**: {repo_dir}
- **Modeling brief**: {wd}/modeling-brief.md

## Workflow

Use the installed Specular skill {prompt_skill_ids("validation-workflow")}. Read it in full and follow it exactly — it is the single source of methodology (its iterative trace-validation ↔ model-checking loop, the Case A/B/C classification, convergence, bug hunting, and required artifacts such as changelog.md / bug-report.md), including the {prompt_skill_ids("tla-trace-workflow")} and {prompt_skill_ids("tla-checking-workflow")} skills it delegates to.

Do everything the skill specifies. Do not add, relax, or override any step here. Harness and traces already exist from Phase 2.5 under `{wd}/traces/` and `{wd}/harness/`; the skill's Phase 0 covers verifying and (if needed) regenerating them.
"""
        prompt += notes_section(wd, first=False)
        return self._with_extra(ws, name, prompt)

    def summarize(self, ws: Workspace, names: list[str]) -> None:
        print()
        print("========================================")
        print(" Results")
        print("========================================")
        for name in names:
            changelog = ws.work_dir(name) / "spec" / "changelog.md"
            if changelog.is_file() and changelog.stat().st_size > 0:
                print(f"  {name}: changelog written ({_wc_l(changelog)} lines)")
            elif changelog.is_file():
                print(f"  {name}: changelog empty (check log)")
            else:
                print(f"  {name}: no changelog (check log)")

    def monitor_line(self, ws: Workspace) -> str | None:
        # bash uses an absolute ${PWD} path and always spec-validation.log (even
        # in --repair mode, whose log is spec-repair.log) — replicated verbatim in legacy.
        return self._monitor(
            ws, "spec-validation.log", f"  Monitor: tail -f {ws.cwd}/*/.specular-output/spec-validation.log"
        )


class BugConfirmationPhase(Phase):
    key = "bug_confirmation"
    next_phase_key = "bug_classification"
    title = "Specular — Bug Confirmation Batch Runner"
    usage = r"""
Bug confirmation for each target system. By DEFAULT this runs parallel
per-finding confirmation (step 0 consolidate + dedup, then one Reproducer agent
per finding, in parallel — see confirmlib.py). `--legacy-confirm` reverts to the
single agent that consolidates and reproduces every finding in one context.

Usage:
  specular confirm [options] "name" [...]

Example:
  specular confirm hashicorp-raft nuraft

Options:
  --dry-run           Print commands without executing
  --check             Only verify prerequisites exist
  --legacy-confirm    Single-agent confirmation (one agent, all findings) instead of parallel
  --repair-round=N    Internal: confirm only Phase-3 violations from repair round N
  --repair-token=ID   Internal: durable identity of the committed Phase-3 repair result
  --reconfirm-all     Internal, with --repair-round: also confirm again the violations whose verdict the repair did not change
  --scenarios-only    Confirm only the Phase 1 Scenarios; no model outputs are needed or read
  --after-scenarios   Confirm model checking against sealed Scenario results (<name>/confirm-first/)
  --debate            Add an adversarial Challenger after each confirmation (parallel mode; default off)
  --rounds=N          Max debate rounds with --debate (default: 5; range: 1-5)
  --max-parallel=N    Hard limit for concurrent findings in parallel mode, or concurrent target agents in
                      --legacy-confirm (defaults: 4 in parallel mode, 1 otherwise)
  --max-turns=N       Max agent turns (default: 0 = unlimited)
  --policy-retries=N  Policy-block recovery retries (default: 40; 0 disables)
  --transient-resumes=N  Transient provider/transport session resumes (default: 20; 0 disables)
  --agent=NAME        Agent adapter to use (default: claude-code)
  --claude-alias=NAME Claude CLI profile (default: claude)
  --model=NAME        Model forwarded to the selected adapter
  --effort=LEVEL      Reasoning effort forwarded to the selected adapter
  --codex-profile=NAME  Codex config profile ($CODEX_HOME/NAME.config.toml; codex only)
  --artifact=PATH     Explicit path to the artifact repo (overrides auto-detection)

Prerequisites:
  - Bug report at <name>/spec/bug-report.md (from Phase 3; not with --scenarios-only)
  - Modeling brief at <name>/modeling-brief.md (from Phase 1)
  - Source repo at <name>/artifact/<repo>/ (or supplied via --artifact)

"""
    check_header = "Checking prerequisites..."
    check_fail_msg = "ERROR: Missing prerequisites. Run full pipeline first."

    def parse_flag(self, arg: str, extra: dict[str, str | bool]) -> bool:
        if arg == "--legacy-confirm":
            extra["legacy"] = True
            return True
        if arg == "--debate":
            extra["debate"] = True
            return True
        if arg.startswith("--repair-round="):
            extra["repair_round"] = arg[len("--repair-round=") :]
            return True
        if arg.startswith("--repair-token="):
            extra["repair_token"] = arg[len("--repair-token=") :]
            return True
        if arg == "--reconfirm-all":
            extra["reconfirm_all"] = True
            return True
        if arg.startswith("--rounds="):
            extra["rounds"] = arg[len("--rounds=") :]
            return True
        if arg in ("--scenarios-only", "--after-scenarios"):
            extra[arg[2:].replace("-", "_")] = True
            return True
        return False

    def default_max_parallel(self, extra: dict[str, str | bool]) -> int:
        return 1 if extra.get("legacy") else 4

    def validate_options(self, extra: dict[str, str | bool]) -> str | None:
        if extra.get("legacy") and extra.get("debate"):
            return "Invalid options: --legacy-confirm and --debate cannot be used together"
        if extra.get("legacy") and "repair_round" in extra:
            return "Invalid options: --legacy-confirm and --repair-round cannot be used together"
        if extra.get("scenarios_only") and extra.get("after_scenarios"):
            return "Invalid options: --scenarios-only and --after-scenarios cannot be used together"
        if extra.get("legacy") and (extra.get("scenarios_only") or extra.get("after_scenarios")):
            return "Invalid options: --legacy-confirm cannot be used with --scenarios-only or --after-scenarios"
        if extra.get("scenarios_only") and "repair_round" in extra:
            return "Invalid options: --scenarios-only and --repair-round cannot be used together"
        if "repair_token" in extra and "repair_round" not in extra:
            return "Invalid options: --repair-token requires --repair-round"
        if "repair_round" in extra and "repair_token" not in extra:
            return "Invalid options: --repair-round requires --repair-token"
        if extra.get("reconfirm_all") and "repair_round" not in extra:
            return "Invalid options: --reconfirm-all requires --repair-round"
        if "repair_round" in extra:
            raw_repair_round = str(extra["repair_round"])
            try:
                repair_round = int(raw_repair_round)
            except ValueError:
                return f"Invalid --repair-round: '{raw_repair_round}' (expected an integer >= 1)"
            if repair_round < 1:
                return f"Invalid --repair-round: '{raw_repair_round}' (expected an integer >= 1)"
        if "repair_token" in extra:
            repair_token = str(extra["repair_token"])
            if re.fullmatch(r"[0-9a-f]{32}", repair_token) is None:
                return "Invalid --repair-token (expected 32 lowercase hexadecimal characters)"
        raw_rounds = str(extra.get("rounds", "5"))
        try:
            rounds = int(raw_rounds)
        except ValueError:
            return f"Invalid --rounds: '{raw_rounds}' (expected an integer from 1 to {MAX_DEBATE_ROUNDS})"
        if not 1 <= rounds <= MAX_DEBATE_ROUNDS:
            return f"Invalid --rounds: '{raw_rounds}' (expected an integer from 1 to {MAX_DEBATE_ROUNDS})"
        return None

    def run_alternate(
        self,
        ws: Workspace,
        names: list[str],
        *,
        adapter: Path,
        claude_alias: str,
        max_parallel: int,
        max_turns: str,
        dry_run: bool,
    ) -> int | None:
        """Parallel per-finding confirmation — the DEFAULT first-pass mode.
        `--legacy-confirm` falls back to the single-agent path. None defers to the
        single-agent loop in Phase.run."""
        if ws.opts.get("legacy"):
            if dry_run:
                return None
            preflight_failures = self._legacy_rr_identity_failures(
                ws,
                names,
                adapter=adapter,
                verify_against_report=True,
                require_active_report_link=False,
                stage="preflight",
            )
            if preflight_failures:
                print()
                print("Repair identity preflight failures:")
                for name, rc in preflight_failures:
                    print(f"  FAILED  {name}: invalid existing repair identity (exit {rc})")
                return self._failure_code(preflight_failures)
            return None
        # Local import: confirmlib imports phaselib, so a top-level import here
        # would be circular.
        from specular.confirmlib import ConfirmConfig, run_parallel_confirmation

        debate = bool(ws.opts.get("debate"))
        rounds = int(str(ws.opts.get("rounds", "5")))
        repair_round = int(str(ws.opts["repair_round"])) if "repair_round" in ws.opts else None
        repair_token = str(ws.opts["repair_token"]) if "repair_token" in ws.opts else None
        failures: list[tuple[str, int]] = []
        successful_names: list[str] = []
        retry_limit = self._rate_limit_retries()
        for name in names:
            _resource_start_target(name, ws.work_dir(name))
            if not dry_run:
                print(f"  Monitor: tail -f {ws.work_dir(name)}/bug-confirmation.log")
            cfg = ConfirmConfig(
                name=name,
                ws=ws,
                adapter=adapter,
                repo_dir=ws.find_repo_dir(name),
                max_parallel=max_parallel,
                max_turns=max_turns,
                debate=debate,
                rounds=rounds,
                claude_alias=claude_alias,
                model=self._model,
                effort=self._effort,
                codex_profile=self._codex_profile,
                policy_retries=self._policy_retries,
                transient_resumes=self._transient_resumes,
                repair_round=repair_round,
                repair_token=repair_token,
                reconfirm_all=bool(ws.opts.get("reconfirm_all")),
                scenarios_only=bool(ws.opts.get("scenarios_only")),
                after_scenarios=bool(ws.opts.get("after_scenarios")),
                dry_run=dry_run,
                prompt_extra=self._read_prompt_extra(ws, name),
                resume_prompt_extra=self._manual_prompt_extra(ws, name),
            )
            attempt = 1
            try:
                while True:
                    # This also tells confirmation that a 75 is replayed, so a
                    # batch whose rate-limited findings sit beside a permanent
                    # failure returns 75 while a retry remains and 1 after it.
                    will_retry_rate_limit = (
                        not failures and self._reactive_rate_limit_enabled() and attempt <= retry_limit
                    )
                    code = run_parallel_confirmation(
                        cfg,
                        retain_rate_limited_state=will_retry_rate_limit,
                    )
                    if code == quota.RATE_LIMIT_RC and will_retry_rate_limit:
                        _resource_pause_target(name)
                        print(f"[{_ts()}] Rate limited: waiting before retrying {name}")
                        self._wait_for_rate_limit()
                        _resource_start_target(name, ws.work_dir(name))
                        attempt += 1
                        continue
                    break
            finally:
                try:
                    # A quota wait can abort (or the process can be interrupted)
                    # after the confirmation driver deliberately retained its exact
                    # session/worktree. Never leak that runtime lease when no next
                    # replay will execute in this process.
                    cfg.clear_retry_runtime()
                finally:
                    if not dry_run:
                        _refresh_target_indexes(ws, [name])
            if code != 0:
                _resource_finish_target(name)
                failures.append((name, code))
                if code == quota.RATE_LIMIT_RC:
                    break
            else:
                _resource_finish_target(name)
                successful_names.append(name)
        handoff_failures = self.check_handoff(ws, successful_names, dry_run=dry_run)
        self.summarize(ws, names)
        if not dry_run:
            self._acceptance(ws, names)
        if handoff_failures:
            print()
            print("Handoff validation failures:")
            for name, rc in handoff_failures:
                print(f"  FAILED  {name}: next-phase prerequisites not met (exit {rc})")
        return self._failure_code(failures + handoff_failures)

    def finalize_outputs(
        self,
        ws: Workspace,
        names: list[str],
        *,
        adapter: Path,
        dry_run: bool,
    ) -> list[tuple[str, int]]:
        """Make legacy agent-authored RRs safe before returning success."""
        if dry_run or not ws.opts.get("legacy"):
            return []
        return self._legacy_rr_identity_failures(
            ws,
            names,
            adapter=adapter,
            verify_against_report=True,
            require_active_report_link=True,
            stage="validation",
        )

    def capture_output_integrity(
        self,
        ws: Workspace,
        names: list[str],
        *,
        adapter: Path,
        dry_run: bool,
    ) -> Any:
        if dry_run or not ws.opts.get("legacy"):
            return {}
        from specular.confirmlib import ConfirmConfig, snapshot_terminal_rr_audit

        snapshots: dict[str, Any] = {}
        for name in names:
            cfg = ConfirmConfig(name=name, ws=ws, adapter=adapter)
            snapshots[name] = snapshot_terminal_rr_audit(cfg)
        return snapshots

    def audit_output_integrity(
        self,
        ws: Workspace,
        names: list[str],
        snapshot: Any,
        *,
        adapter: Path,
        dry_run: bool,
    ) -> list[tuple[str, int]]:
        if dry_run or not ws.opts.get("legacy") or not isinstance(snapshot, dict):
            return []
        from specular.confirmlib import ConfirmConfig, restore_terminal_rr_audit

        failures: list[tuple[str, int]] = []
        for name in names:
            cfg = ConfirmConfig(name=name, ws=ws, adapter=adapter)
            try:
                violations = restore_terminal_rr_audit(cfg, snapshot.get(name, {}))
            except (OSError, UnicodeError, ValueError) as exc:
                print(f"  {name}: terminal repair audit restore FAILED ({exc})")
                failures.append((name, 1))
                continue
            if violations:
                for violation in violations:
                    print(f"  {name}: {violation}")
                failures.append((name, 1))
        return failures

    def _legacy_rr_identity_failures(
        self,
        ws: Workspace,
        names: list[str],
        *,
        adapter: Path,
        verify_against_report: bool,
        require_active_report_link: bool,
        stage: str,
    ) -> list[tuple[str, int]]:
        from specular.confirmlib import (
            ConfirmationFailed,
            ConfirmConfig,
            ensure_rr_stable_identities,
            validate_report_repair_references,
        )

        failures: list[tuple[str, int]] = []
        for name in names:
            cfg = ConfirmConfig(
                name=name,
                ws=ws,
                adapter=adapter,
                repo_dir=ws.find_repo_dir(name),
                model=self._model,
                effort=self._effort,
                codex_profile=self._codex_profile,
                prompt_extra=self._read_prompt_extra(ws, name),
            )
            try:
                ensure_rr_stable_identities(
                    cfg,
                    verify_against_report=verify_against_report,
                    require_active_report_link=require_active_report_link,
                )
                if require_active_report_link:
                    validate_report_repair_references(cfg)
            except (ConfirmationFailed, OSError, UnicodeError, ValueError) as exc:
                print(f"  {name}: legacy repair identity {stage} FAILED ({exc})")
                failures.append((name, 1))
        return failures

    def check(self, ws: Workspace, names: list[str]) -> bool:
        from specular import confirm_first

        ok = True
        repair_mode = "repair_round" in ws.opts
        scenarios_only = bool(ws.opts.get("scenarios_only"))
        for name in names:
            wd = ws.work_dir(name)
            repo_dir = ws.find_repo_dir(name)
            repair_has_findings = True
            line = f"  {name:<20}"
            if ws.opts.get("after_scenarios"):
                try:
                    confirm_first.load(wd)
                    line += "Scenario results OK  "
                except confirm_first.SealError as exc:
                    line += f"Scenario results INVALID ({exc})  "
                    ok = False
            if scenarios_only:
                line += "Scenarios only"
            elif repair_mode and (wd / "spec" / "findings.json").is_file():
                line += "findings OK"
                try:
                    findings_doc = json.loads((wd / "spec" / "findings.json").read_text())
                    repair_has_findings = bool(findings_doc.get("findings"))
                except (OSError, UnicodeError, json.JSONDecodeError, AttributeError):
                    # The dispatcher reports the precise schema error.
                    repair_has_findings = True
            elif repair_mode:
                line += "findings MISSING"
                ok = False
            elif (wd / "spec" / "bug-report.md").is_file():
                line += "bug-report OK"
            else:
                line += "bug-report MISSING"
                ok = False
            if repair_mode:
                line += "  repair-scoped"
            elif (wd / "modeling-brief.md").is_file():
                line += "  brief OK"
            else:
                line += "  brief MISSING"
                ok = False
            repo_required = not repair_mode or repair_has_findings
            line += "  repo OK" if repo_dir else ("  repo NOT NEEDED" if not repo_required else "  repo MISSING")
            if repo_required and not repo_dir:
                ok = False
            print(line)
        return ok

    def agent_files(self, ws: Workspace, name: str) -> AgentFiles:
        wd = ws.work_dir(name)
        tag = "bug-confirmation"
        return {
            "log": wd / f"{tag}.log",
            "pid": wd / "bug-confirmation.pid",  # bash always writes bug-confirmation.pid
            "prompt": wd / f".{tag}-prompt.md",
            "mkdirs": [],
        }

    def build_prompt(self, ws: Workspace, target: str) -> str:
        name = self.target_name(target)
        wd = ws.work_dir(name)
        spec_dir = wd / "spec"
        repo_dir = ws.find_repo_dir(name)
        # Multi-finding orchestration lives in a prompt file (like the parallel
        # mode's reproduce.md), rendered here — the loop + aggregation around the
        # single-bug skill (guide.md), which it applies to each candidate. After a
        # Phase-3 repair the pipeline re-runs THIS same confirmation on the fresh
        # bug-report (no separate re-check mode).
        prompt = render(
            "confirmation/orchestrate",
            name=name,
            bug_report=str(spec_dir / "bug-report.md"),
            brief=modeling_brief.listing(wd),
            repo=repo_dir,
            spec_dir=str(spec_dir),
            repro_dir=str(wd / "repro"),
            report=str(wd / "confirmed-bugs.md"),
            bug_confirmation_skill=prompt_skill_ids("bug-confirmation"),
        )
        prompt += notes_section(wd, first=False)
        return self._with_extra(ws, name, prompt)

    def summarize(self, ws: Workspace, names: list[str]) -> None:
        print()
        print("========================================")
        print(" Results")
        print("========================================")
        for name in names:
            wd = ws.work_dir(name)
            report = wd / "confirmed-bugs.md"
            repro_dir = wd / "repro"
            repro_count = len([p for p in repro_dir.rglob("test_bug*") if p.is_file()]) if repro_dir.is_dir() else 0
            if report.is_file() and report.stat().st_size > 0:
                n = _wc_l(report)
                print(f"  {name}: confirmed-bugs.md written ({n} lines, repro/ tests: {repro_count})")
            elif report.is_file():
                print(f"  {name}: confirmed-bugs.md empty (check log; repro/ tests: {repro_count})")
            else:
                print(f"  {name}: (no report — check log; repro/ tests: {repro_count})")

    def monitor_line(self, ws: Workspace) -> str | None:
        # bash glob omits the .specular-output/ segment and always bug-confirmation.log —
        # replicated verbatim in legacy.
        return self._monitor(ws, "bug-confirmation.log", "  Monitor: tail -f */bug-confirmation.log")


class ReviewPhase(Phase):
    """Inter-phase review agent (used by launch_pipeline.sh between phases; off by
    default). The outlier: args are `<phase> <name...>`, no --dry-run/--check, an
    inline --prompt, and hardcoded --max-turns=30 — so it overrides run() wholesale
    instead of using the shared driver. The review's contract is the agent-facing
    prompt it assembles."""

    key = "review"
    _review_retry: _ReviewRetry | None = None
    usage = r"""
Run a review agent on phase outputs.
Used by specular run between phases. Can also be used standalone.

Usage:
  specular review <phase> <name> [name ...]

Options (after <phase>):
  --agent=NAME        Agent adapter to use (default: claude-code)
  --claude-alias=NAME Claude CLI profile (default: claude)
  --model=NAME        Model forwarded to the selected adapter
  --effort=LEVEL      Reasoning effort forwarded to the selected adapter
  --codex-profile=NAME  Codex config profile ($CODEX_HOME/NAME.config.toml; codex only)
  --policy-retries=N  Policy-block recovery retries (default: 40; 0 disables)
  --transient-resumes=N  Transient provider/transport session resumes (default: 20; 0 disables)

Phases:
  analysis    — Review code analysis output (modeling-brief.md, analysis-report.md)
  specgen     — Review spec generation output (base.tla, MC.tla, Trace.tla)
  validation  — Review validation results (validation-report.md)

Output:
  analysis:    .specular-output/review-analysis.md
  specgen:     .specular-output/spec/review-specgen.md
  validation:  .specular-output/spec/review-validation.md

"""

    def run(self, argv: list[str]) -> int:
        phase = argv[0] if argv else ""
        if phase in ("--help", "-h"):
            sys.stdout.write(self.usage)
            return 0
        agent = "claude-code"
        claude_alias = os.environ.get("CLAUDE_ALIAS") or "claude"
        model: str | None = None
        effort: str | None = None
        codex_profile: str | None = None
        policy_retries = DEFAULT_POLICY_RETRIES
        transient_resumes = DEFAULT_TRANSIENT_RESUMES
        targets: list[str] = []
        for arg in argv[1:]:
            if arg.startswith("--agent="):
                agent = arg[len("--agent=") :]
            elif arg.startswith("--claude-alias="):
                claude_alias = arg[len("--claude-alias=") :]
            elif arg.startswith("--model="):
                model = arg[len("--model=") :]
            elif arg.startswith("--effort="):
                effort = arg[len("--effort=") :]
            elif arg.startswith("--codex-profile="):
                codex_profile = arg[len("--codex-profile=") :]
            elif arg.startswith("--policy-retries="):
                raw = arg[len("--policy-retries=") :]
                try:
                    policy_retries = _parse_policy_retries(raw)
                except ValueError:
                    print(f"Invalid --policy-retries: '{raw}' (expected a non-negative integer)")
                    return 1
            elif arg.startswith("--transient-resumes="):
                raw = arg[len("--transient-resumes=") :]
                try:
                    transient_resumes = _parse_transient_resumes(raw)
                except ValueError:
                    print(f"Invalid --transient-resumes: '{raw}' (expected a non-negative integer)")
                    return 1
            elif arg in ("--help", "-h"):
                sys.stdout.write(self.usage)
                return 0
            else:
                targets.append(arg)

        profile_error = _codex_profile_option_error(agent, codex_profile)
        if profile_error is not None:
            print(profile_error)
            return 1
        self._model = model if model is not None else (os.environ.get("SPECULAR_MODEL") or None)
        self._effort = effort if effort is not None else (os.environ.get("SPECULAR_EFFORT") or None)
        self._codex_profile = codex_profile
        self._policy_retries = policy_retries
        self._transient_resumes = transient_resumes
        self._policy_ladders: dict[str, Ladder] = {}

        if not phase or not targets:
            print(f"Usage: {SCRIPT_DIR}/phaselib.py review <analysis|specgen|validation> name [name ...]")
            return 1

        adapter = LAUNCH_DIR / "adapters" / f"{agent}.sh"
        if not adapter.is_file():
            print(f"ERROR: Unknown agent '{agent}' — adapter not found at {adapter}")
            return 1
        warn_unsandboxed_agents([agent])
        self._rate_limit_agent = agent

        ws = Workspace(targets)
        names = [_trim(t) for t in targets]
        try:
            _activate_private_sources(ws, names)
        except SnapshotError as exc:
            print(f"ERROR: cannot restore private source: {exc}")
            return 1

        completed_prefix = ("review", phase)
        try:
            if resumelib.manual_mode():
                completed_calls = resumelib.completed_logicals(completed_prefix)
                for logical in completed_calls:
                    resumelib.reconcile_completed(logical)
            else:
                resumelib.clear_completed(completed_prefix)
                completed_calls = set()
        except resumelib.ResumeError as exc:
            print(f"ERROR: {exc}")
            return 1
        accepted_names = {
            logical[2] for logical in completed_calls if len(logical) == 3 and logical[:2] == completed_prefix
        }

        resume_phase = f"review:{phase}"
        try:
            resumelib.ensure_phase(resume_phase)
            recovering = resumelib.previous_entries(phase=resume_phase)
        except resumelib.ResumeError as exc:
            print(f"ERROR: {exc}")
            return 1
        if recovering:
            order = {str(entry.get("target")): index for index, entry in enumerate(recovering)}
            names = sorted(names, key=lambda name: order.get(name, len(order)))
        recovery_cursors = {str(entry["target"]): entry for entry in recovering}

        _refresh_target_indexes(ws, names)

        print("========================================")
        print(f" Specular — Review Agent ({phase})")
        print("========================================")
        print(f"Policy retries: {policy_retries}")
        print(f"Transient resumes: {transient_resumes}")
        print()

        with _cleanup_on_signal():
            for name in names:
                if name in accepted_names:
                    continue
                cursor = recovery_cursors.get(name)
                request = (
                    _LaunchRequest(
                        name,
                        rate_limit_attempt=cursor.get("rate_limit_attempt", 1),
                        policy_attempt=cursor.get("policy_attempt", 0),
                        transient_attempt=cursor.get("transient_attempt", 0),
                        invocation_attempt=max(1, cursor.get("invocation_attempt", 0)),
                        retry_reason=cursor.get("retry_reason", "fresh"),
                    )
                    if cursor is not None
                    else _LaunchRequest(name)
                )
                while True:
                    _resource_start_target(name, ws.work_dir(name))
                    try:
                        rc = self._launch_review(
                            ws,
                            name,
                            phase,
                            adapter,
                            claude_alias,
                            rate_limit_attempt=request.rate_limit_attempt,
                            policy_attempt=request.policy_attempt,
                            transient_attempt=request.transient_attempt,
                            invocation_attempt=request.invocation_attempt,
                            retry_reason=request.retry_reason,
                            policy_step=request.policy_step,
                        )
                    finally:
                        _refresh_target_indexes(ws, [name])
                    if (
                        rc == quota.RATE_LIMIT_RC
                        and self._reactive_rate_limit_enabled()
                        and request.rate_limit_attempt <= self._rate_limit_retries()
                    ):
                        _resource_pause_target(name)
                        print(f"[{_ts()}] Rate limited: waiting before retrying {name}")
                        self._wait_for_rate_limit()
                        request = _LaunchRequest(
                            name,
                            rate_limit_attempt=request.rate_limit_attempt + 1,
                            policy_attempt=request.policy_attempt,
                            transient_attempt=request.transient_attempt,
                            invocation_attempt=request.invocation_attempt + 1,
                            retry_reason="rate_limit",
                        )
                        continue
                    plan = self._review_retry
                    if rc == POLICY_BLOCKED_RC and plan is not None and plan.retry:
                        _resource_pause_target(name)
                        cause = (
                            "session compaction failed"
                            if plan.compaction_failed
                            else "provider policy interrupted the review"
                        )
                        print(
                            f"[{_ts()}] {name}: {cause}; retrying with a revised request "
                            f"({plan.policy_attempt}/{self._policy_retries})"
                            f"{_policy_retry_note(plan.step, self._policy_ladder(name))}"
                        )
                        request = _LaunchRequest(
                            name,
                            rate_limit_attempt=request.rate_limit_attempt,
                            policy_attempt=plan.policy_attempt,
                            transient_attempt=request.transient_attempt,
                            invocation_attempt=request.invocation_attempt + 1,
                            retry_reason="policy",
                            policy_step=plan.step,
                        )
                        continue
                    if rc == POLICY_BLOCKED_RC:
                        stop_note = _policy_stop_note(self._policy_ladder(name))
                        if stop_note:
                            print(f"[{_ts()}] {name}: provider policy interrupted the review{stop_note}")
                    transient_limit = _transient_resume_limit(rc, self._transient_resumes)
                    if transient_limit is not None and request.transient_attempt < transient_limit:
                        _resource_pause_target(name)
                        next_transient_attempt = request.transient_attempt + 1
                        delay = _transient_resume_delay(next_transient_attempt)
                        print(
                            f"[{_ts()}] {name}: {_transient_failure_label(rc)}; resuming review "
                            f"({next_transient_attempt}/{transient_limit}) after {delay:g}s"
                        )
                        time.sleep(delay)
                        request = _LaunchRequest(
                            name,
                            rate_limit_attempt=request.rate_limit_attempt,
                            policy_attempt=request.policy_attempt,
                            transient_attempt=next_transient_attempt,
                            invocation_attempt=request.invocation_attempt + 1,
                            retry_reason="transient",
                        )
                        continue
                    if rc != 0:
                        _resource_finish_target(name)
                        return self._failure_code([(name, rc)])
                    _resource_finish_target(name)
                    resumelib.mark_completed(("review", phase, name))
                    break

        print()
        print("Review agents completed.")

        print()
        print("========================================")
        print(" Review Results")
        print("========================================")
        for name in names:
            wd = ws.work_dir(name)
            if phase == "specgen":
                review_file = wd / "spec" / "review-specgen.md"
            elif phase == "validation":
                review_file = wd / "spec" / "review-validation.md"
            else:  # analysis
                review_file = wd / "review-analysis.md"
            if review_file.is_file() and review_file.stat().st_size > 0:
                print(f"  {name}: review written ({_wc_l(review_file)} lines)")
            elif review_file.is_file():
                print(f"  {name}: review empty (check log)")
            else:
                print(f"  {name}: (no review file generated — check log)")
        try:
            resumelib.clear_completed(completed_prefix)
        except resumelib.ResumeError as exc:
            print(f"ERROR: {exc}")
            return 1
        return 0

    def _launch_review(
        self,
        ws: Workspace,
        name: str,
        phase: str,
        adapter: Path,
        claude_alias: str,
        *,
        rate_limit_attempt: int = 1,
        policy_attempt: int = 0,
        transient_attempt: int = 0,
        invocation_attempt: int = 1,
        retry_reason: str = "fresh",
        policy_step: Step | None = None,
    ) -> int:
        """Run one review invocation; on a policy stop, record its retry in ``_review_retry``."""
        self._review_retry = None
        wd = ws.work_dir(name)
        # specgen/validation logs go under spec/ to match pipeline summary expectations
        log_dir = wd / "spec" if phase in ("specgen", "validation") else wd
        log_file = log_dir / f"review-{phase}.log"
        if phase == "analysis":
            prompt = self._analysis_prompt(wd, name)
        elif phase == "specgen":
            prompt = self._specgen_prompt(wd, name)
        elif phase == "validation":
            prompt = self._validation_prompt(wd, name)
        else:
            print(f"Unknown phase: {phase}")
            raise SystemExit(1)
        print(f"[{_ts()}] Reviewing {name} ({phase})...")
        log_dir.mkdir(parents=True, exist_ok=True)
        pid_file = log_dir / f"review-{phase}.pid"
        prompt_file = log_dir / f".review-{phase}-prompt.md"
        activity_log = log_file.with_suffix(".activity.jsonl")
        resume_state = _resume_state_path(log_file)
        attempt_files = (
            prompt_file,
            log_file,
            _last_message_path(log_file),
            activity_log,
            log_file.with_suffix(".raw.json"),
            log_file.with_suffix(".usage.json"),
        )
        repo_dir = ws.find_repo_dir(name)
        launch_cwd = Path.cwd().resolve()
        if ws.uses_private_source():
            if not repo_dir:
                raise RuntimeError(f"private source is missing for {name!r}")
            launch_cwd = Path(repo_dir)
        resume_logical = ("review", phase, name)
        checkpoint_model, checkpoint_effort = _checkpoint_tuning(adapter, self._model, self._effort)
        claim = resumelib.prepare_turn(
            resume_logical,
            phase=f"review:{phase}",
            target=name,
            kind="review",
            adapter=adapter,
            model=checkpoint_model,
            effort=checkpoint_effort,
            codex_profile=self._codex_profile,
            claude_alias=claude_alias,
            cwd=launch_cwd,
            resume_state=resume_state,
            prompt_file=prompt_file,
            log_file=log_file,
        )
        if claim.manual:
            rate_limit_attempt = claim.rate_limit_attempt
            policy_attempt = claim.policy_attempt
            transient_attempt = claim.transient_attempt
            retry_reason = "manual"
        # Without resume records every claim reports attempt 1; the caller's
        # request count still tells a retry from a new turn.
        new_turn = claim.attempt == 1 and invocation_attempt <= 1 and not claim.manual
        invocation_attempt = claim.attempt
        known_ladder = self._ladder_map().get(name)
        if new_turn:
            ladder = Ladder()
        elif known_ladder is None:
            ladder = Ladder.from_cursor(claim) if claim.manual or claim.attempt > 1 else Ladder()
        else:
            ladder = known_ladder
        self._ladder_map()[name] = ladder
        if ladder.fresh_pending and resume_state.is_file():
            ladder.fresh_pending = False
        if policy_step is not None:
            ladder.begin(policy_step)
        resumelib.update_turn(
            resume_logical,
            rate_limit_attempt=rate_limit_attempt,
            policy_attempt=policy_attempt,
            transient_attempt=transient_attempt,
            invocation_attempt=invocation_attempt,
            retry_reason=retry_reason,
            **ladder.cursor(),
        )
        archived_attempts: dict[Path, Path] = {}
        compaction_receipt: Path | None = None
        if invocation_attempt == 1:
            _clear_attempt_archives((*attempt_files, *_policy_compaction_archives(log_file)))
            _clear_resume_state(resume_state)
        else:
            archived_attempts = _archive_attempt(attempt_files, invocation_attempt - 1)
        if policy_step is Step.FRESH:
            _clear_resume_state(resume_state)
            _resource_note_policy(wd, "fresh_conversation")
        elif policy_step is Step.COMPACT:
            compaction_receipt = _attempt_path(policy_recovery.compaction_receipt(log_file), invocation_attempt)
        resumable = resume_state.is_file()
        prompt_reason = (
            "manual" if claim.manual else ("policy" if policy_attempt > 0 and not resumable else retry_reason)
        )
        prompt = _policy_turn_prompt(
            prompt,
            prompt_reason,
            resumable=resumable,
            manual_extra=self._manual_prompt_extra(ws, name) if claim.manual else "",
            step=policy_step,
            ladder=ladder,
        )
        prompt_file.write_text(prompt)
        system_prompt_args = _system_prompt_argv(prompt_file)
        with contextlib.suppress(OSError):
            activity_log.unlink()
        env = os.environ.copy()
        for key in (RESOURCE_INVOCATION_ENV, RESOURCE_ROOT_ENV, RESOURCE_PHASE_ENV):
            env.pop(key, None)
        env["SPECULAR_WORK_DIR"] = str(wd)
        if ws.uses_private_source():
            env["SPECULAR_TARGET_REPO_DIR"] = repo_dir
            env["PWD"] = str(launch_cwd)
            sanitize_snapshot_git_environment(env, ceiling=ws.private_git_ceiling([name]))
        else:
            env["PWD"] = str(launch_cwd)
        env.pop("SPECULAR_ACTIVITY_LOG", None)
        show_progress = progress.enabled()
        if show_progress:
            env["SPECULAR_ACTIVITY_LOG"] = str(activity_log)

        ignored: set[Path] = set()
        for path in (
            log_file,
            pid_file,
            _system_prompt_path(prompt_file),
            _last_message_path(log_file),
            activity_log,
            log_file.with_suffix(".raw.json"),
            log_file.with_suffix(".usage.json"),
            resume_state,
        ):
            with contextlib.suppress(ValueError):
                ignored.add(path.relative_to(wd))
        snapshot = progress.workspace_snapshot(wd, ignored)
        runtime_files = [wd / path for path in ignored] + list(_policy_compaction_archives(log_file))
        if policy_step is Step.FRESH:
            ladder.baseline = policy_recovery.workspace_snapshot([wd], runtime_files)
        prelaunch_log_stamp = progress.file_stamp(log_file)
        prelaunch_activity_stamp = progress.file_stamp(activity_log)
        proc: subprocess.Popen[bytes] | None = None
        running: progress.RunningAgent | None = None
        try:
            usage_path = log_file.with_suffix(".usage.json")
            _resource_note_agent(
                wd,
                log_file,
                attempt=invocation_attempt,
                archived_usage_path=archived_attempts.get(usage_path),
            )
            tlc_tasks.prepare_environment(env, log_file, SPECULAR_ROOT)
            command = [
                str(adapter),
                # bash: prompt=$(generate_..._prompt) — command substitution
                # strips trailing newlines before the adapter sees the prompt.
                f"--prompt={prompt.rstrip(chr(10))}",
                "--max-turns=30",
                f"--claude-alias={claude_alias}",
                *_model_effort_argv(adapter, self._model, self._effort, self._codex_profile),
                f"--log={log_file}",
                f"--resume-state={resume_state}",
                *system_prompt_args,
                "--background",
            ]
            if compaction_receipt is not None:
                command = policy_recovery.compact_command(
                    command,
                    adapter_name=adapter.stem,
                    resume_state=resume_state,
                    receipt=compaction_receipt,
                    claude_alias=claude_alias,
                    usage=usage_path,
                    root=SPECULAR_ROOT,
                )
            proc = subprocess.Popen(
                command,
                env=env,
                cwd=launch_cwd,
                start_new_session=True,
                pass_fds=resumelib.inherited_run_lock_fds(),
            )
            running = progress.RunningAgent(
                name=name,
                proc=proc,
                work_dir=wd,
                log=log_file,
                activity_log=activity_log,
                ignored=ignored,
                reported_snapshot=snapshot,
                log_stamp=prelaunch_log_stamp,
                activity_stamp=prelaunch_activity_stamp,
                adapter_name=adapter.stem,
                target=name,
                policy_attempt=policy_attempt,
                transient_attempt=transient_attempt,
                invocation_attempt=invocation_attempt,
                resume_state=resume_state,
            )
            pid_file.write_text(f"{proc.pid}\n")
            print(f"  PID={proc.pid}  Log: {log_file}")
            while True:
                if show_progress:
                    progress.report([running], self.progress_config)
                _, completed = self._reap_agents([running], show_progress)
                if completed:
                    rc = completed[0][1]
                    compaction_failed = False
                    if compaction_receipt is not None:
                        if policy_recovery.compaction_completed(compaction_receipt):
                            _resource_note_policy(wd, "compaction")
                        else:
                            compaction_failed = rc == POLICY_BLOCKED_RC
                    if rc == POLICY_BLOCKED_RC:
                        # Reaped: an interrupt during the wait must not signal its reused PID.
                        proc = None
                        if compaction_failed:
                            _resource_forget_agent(wd, log_file)
                            ladder.compaction_failed()
                        else:
                            _resource_note_policy(wd, "interruption")
                        step = _policy_plan(
                            ladder,
                            spent=policy_attempt - (1 if compaction_failed else 0),
                            budget=self._policy_retries,
                            resume_state=resume_state,
                            adapter_name=adapter.stem,
                            codex_profile=self._codex_profile,
                            snapshot=lambda: policy_recovery.workspace_snapshot([wd], runtime_files),
                        )
                        running.policy_retry = step is not None
                        self._review_retry = _ReviewRetry(
                            retry=step is not None,
                            step=step,
                            policy_attempt=policy_attempt if compaction_failed else policy_attempt + 1,
                            compaction_failed=compaction_failed,
                        )
                        if not compaction_failed:
                            _wait_policy_tlc(name, wd, log_file)
                        self._end_policy_tlc_wait(running)
                    return rc
                time.sleep(self.progress_config.poll_seconds)
        except BaseException:
            if proc is not None:
                self._terminate_processes([proc])
            raise

    def _analysis_prompt(self, wd: Path, name: str) -> str:
        return f"""# Code Analysis Review: {name}

Review the code analysis outputs for quality and completeness.

## Files to Review

- Modeling Brief: {wd}/modeling-brief.md
- Analysis Report: {wd}/analysis-report.md

## Review Checklist

Score each item 1-5 (1=missing, 3=adequate, 5=excellent):

1. **Coverage Statistics**: Are they reported? Is coverage sufficient for the requested scope?
2. **Scenarios**: Are mechanisms and interactions well-defined and supported by evidence? Judge coverage against the scope, without a fixed Scenario count.
3. **Evidence Quality**: Does each bug cite file:line, issue numbers, and commit references?
4. **Model-Checkable Findings**: Are findings classified? How many are model-checkable?
5. **Modeling Brief Completeness**: Variables, actions, invariants, extensions all specified for the requested scope?
6. **False Positive Control**: Were excluded issues documented with reasons?
7. **Source Code Annotations**: Are file:line references present throughout?

## Output

Write your review to: {wd}/review-analysis.md

Format:
```markdown
# Code Analysis Review: {name}

## Scores
| Criterion | Score | Notes |
|-----------|-------|-------|
| Coverage Statistics | X/5 | ... |
| Scenarios | X/5 | ... |
| Evidence Quality | X/5 | ... |
| Model-Checkable Findings | X/5 | ... |
| Modeling Brief Completeness | X/5 | ... |
| False Positive Control | X/5 | ... |
| Source Code Annotations | X/5 | ... |

## Overall: X/35

## Issues Found
- ...

## Verdict: PASS / NEEDS_IMPROVEMENT
```
"""

    def _specgen_prompt(self, wd: Path, name: str) -> str:
        spec_dir = wd / "spec"
        return f"""# Spec Generation Review: {name}

Review the generated TLA+ specs for correctness and completeness.

## Files to Review

- Base Spec: {spec_dir}/base.tla
- Base Config: {spec_dir}/base.cfg
- MC Spec: {spec_dir}/MC.tla
- MC Config: {spec_dir}/MC.cfg
- Trace Spec: {spec_dir}/Trace.tla
- Trace Config: {spec_dir}/Trace.cfg
- Instrumentation: {spec_dir}/instrumentation-spec.md
- Modeling Brief (reference): {wd}/modeling-brief.md
- Coverage Audit: {spec_dir}/brief-coverage.md

## Review Checklist

Score each item 1-5:

1. **Scope and Scenario Coverage**: Does the spec cover the requested scope and each Scenario in the brief, including behavior without a bug hypothesis?
2. **Action Design**: Are actions named after impl functions? Are code paths split where they diverge?
3. **Source Annotations**: Does every logic block cite file:line?
4. **Invariant Coverage**: Are standard + extension invariants present for each Scenario?
5. **MC Spec Structure**: Are only fault-injection actions bounded? Symmetry/view/constraints present?
6. **Trace Spec Design**: Are silent actions tightly constrained? Post-state validation present?
7. **Instrumentation Mapping**: Is there a 1:1 mapping between spec actions and code locations?
8. **Logical Correctness**: Check for tautologies, impossible guards, typos in temporal properties.

## Output

Write your review to: {spec_dir}/review-specgen.md

Format:
```markdown
# Spec Generation Review: {name}

## Scores
| Criterion | Score | Notes |
|-----------|-------|-------|
| Scope and Scenario Coverage | X/5 | ... |
| Action Design | X/5 | ... |
| Source Annotations | X/5 | ... |
| Invariant Coverage | X/5 | ... |
| MC Spec Structure | X/5 | ... |
| Trace Spec Design | X/5 | ... |
| Instrumentation Mapping | X/5 | ... |
| Logical Correctness | X/5 | ... |

## Overall: X/40

## Issues Found
- ...

## Verdict: PASS / NEEDS_IMPROVEMENT
```
"""

    def _validation_prompt(self, wd: Path, name: str) -> str:
        spec_dir = wd / "spec"
        return f"""# Validation Review: {name}

Review the spec validation results and summarize readiness for trace validation.

## Files to Review

- Validation Report: {spec_dir}/validation-report.md
- Quick MC Log (if exists): {spec_dir}/quick-mc.log

## Review Checklist

1. **Syntax**: Did all specs pass SANY?
2. **MC Results**: Any violations found? Expected or unexpected?
3. **Readiness**: Is the spec ready for trace validation? What needs instrumentation first?

## Output

Write your review to: {spec_dir}/review-validation.md

Format:
```markdown
# Validation Review: {name}

## Status
- Syntax: PASS/FAIL
- MC: PASS/FAIL/TIMEOUT/SKIPPED
- Ready for trace validation: YES/NO

## Next Steps
- ...

## Verdict: PASS / NEEDS_IMPROVEMENT
```
"""


PHASES: dict[str, Phase] = {
    p.key: p
    for p in [
        CodeAnalysisPhase(),
        SpecGenerationPhase(),
        HarnessGenerationPhase(),
        BugClassificationPhase(),
        SpecValidationPhase(),
        BugConfirmationPhase(),
        ReviewPhase(),
    ]
}


def main(argv: list[str]) -> int:
    rename_check.exit_on_legacy_settings()
    # bash echo flushed per line; python block-buffers when stdout is a pipe
    # (launch_pipeline.sh tees everything), which would hold progress lines —
    # including the Monitor hint — in the buffer for the hours p.wait() blocks.
    # errors="replace": progress now relays agent-written text, and an ambient
    # non-UTF-8 locale must not kill the launcher on the first non-ASCII byte.
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(line_buffering=True, errors="replace")
    if argv and argv[0] == "incremental":
        from specular.ci_phase import IncrementalPhase

        PHASES["incremental"] = IncrementalPhase()
    elif argv and argv[0] == "main":
        from specular.single_session import SingleSessionPhase, apply_prompt_defaults

        apply_prompt_defaults()
        PHASES["main"] = SingleSessionPhase()
    if not argv or argv[0] not in PHASES:
        print(f"usage: phaselib.py <phase> [options] <target>...\nphases: {', '.join(PHASES)}", file=sys.stderr)
        return 2
    global _RESOURCE_RECORDER
    recorder = ResourceInvocationRecorder.from_environment()
    previous_recorder = _RESOURCE_RECORDER
    _RESOURCE_RECORDER = recorder
    try:
        return PHASES[argv[0]].run(argv[1:])
    finally:
        _RESOURCE_RECORDER = previous_recorder


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
__SPECULAR_FILE_END__
cat > 'src/specular/pipelinelib.py' <<'__SPECULAR_FILE_END__'
#!/usr/bin/env python3
"""Specular pipeline orchestrator — Python port of scripts/launch/launch_pipeline.sh.

Runs the full phase sequence (analysis → specgen → harness → validation →
confirmation [+ repair loop] → classification → summary) by invoking the
per-phase launchers as subprocesses, exactly like the bash did — the dry-run
command lines, the `main 2>&1 | tee -a pipeline.log` plumbing, the repair-request
state machine and the quota gate are all faithful ports of the bash, covered by
tests/unit/test_pipelinelib.py and the end-to-end dry-run chain in tests/e2e.

Usage:  python3 pipelinelib.py [options] "name|github|lang|reference" [...]
"""

from __future__ import annotations

import contextlib
import fcntl
import hashlib
import json
import locale
import math
import os
import re
import secrets
import signal
import stat
import subprocess
import sys
import time
import traceback
from collections.abc import Callable, Iterator
from datetime import datetime
from pathlib import Path
from typing import Any

# The sibling import works in both invocation modes: as a package module
# (`from specular import pipelinelib`; src/ already importable) and as a file
# run by path (the launch_pipeline.sh shim, oracle specroot copies) — path
# invocation puts src/specular/ on sys.path but not src/, so add the package
# root first. In-process only: unlike PYTHONPATH it leaks into no child
# process (see scripts/launch/adapters/claude-code.sh for why that matters).
if __package__ in (None, ""):
    sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
    sys.modules["specular.pipelinelib"] = sys.modules[__name__]
from specular import (
    ci_init,
    ci_verdict,
    confirm_first,
    delegation,
    notes,
    output_contract,
    rename_check,
    resumelib,
    rules,
)
from specular import quota as _quota
from specular.adapters.utils.run_lock import inherited_run_lock_fds
from specular.adapters.utils.sandbox import warn_unsupported as warn_unsandboxed_agents
from specular.agent_config import (
    AgentConfigError,
    AgentRouting,
    AgentSelection,
    codex_profile_name_error,
    load_agent_routing,
)
from specular.output_index import (
    INDEX_FILENAME,
    PIPELINE_LOG_ENV,
    TargetOutput,
    is_safe_target_name,
    write_run_index,
    write_target_index,
)
from specular.phaselib import (
    BYOM_PATH_ENV,
    DEFAULT_POLICY_RETRIES,
    DEFAULT_TRANSIENT_RESUMES,
    Workspace,
    _logical_cwd,
    _normalize_artifact_dir,
    _parse_policy_retries,
    _parse_transient_resumes,
    _wc_l,
)
from specular.resource_summary import (
    CLASSIFICATION_SKIPPED_LIMIT,
    RESOURCE_INVOCATION_ENV,
    RESOURCE_PHASE_ENV,
    RESOURCE_ROOT_ENV,
    ResourceSummaryTracker,
    RunDetails,
    invalidate_summary,
)
from specular.snapshotlib import (
    SNAPSHOT_MODE_ENV,
    SOURCE_MAP,
    SnapshotError,
    capture_changes,
    clean_git_environment,
    load_sources,
    prepare_sources,
    sanitize_snapshot_git_environment,
    validate_snapshot_destinations,
)
from specular.tlc_resources import (
    MEMORY_LIMIT_ENV,
    RUN_POLICY_FILENAME,
    SCOPE_ENV,
    WORKER_LIMIT_ENV,
    parse_memory_limit,
    parse_worker_limit,
)

RATE_LIMIT_FALLBACK_SECONDS = _quota.RATE_LIMIT_FALLBACK_SECONDS
RATE_LIMIT_RC = _quota.RATE_LIMIT_RC
RATE_LIMIT_RETRIES = _quota.RATE_LIMIT_RETRIES
_epoch = _quota._epoch
_quota_check = _quota._quota_check
_wait_for_quota = _quota.wait_for_quota

# bash pathname expansion (`for f in "$d"/RR-*.md`) orders by the locale
# collating sequence — RR-file glob order feeds ledger rows and repair state
# signatures. Set LC_COLLATE explicitly (idempotent with phaselib's own
# module-level call) rather than relying on the import side effect.
with contextlib.suppress(locale.Error):
    locale.setlocale(locale.LC_COLLATE, "")

SCRIPT_DIR = Path(__file__).resolve().parent  # src/specular
SPECULAR_ROOT = SCRIPT_DIR.parent.parent
# the launch_*.sh phase shims and the agent adapters stay under scripts/launch/
LAUNCH_DIR = SPECULAR_ROOT / "scripts" / "launch"
USAGE_SCRIPT = SPECULAR_ROOT / "scripts" / "exp" / "usage.sh"
PHASE_TERMINATION_GRACE_SECONDS = 3.0

USAGE = """
Full Specular pipeline: Code Analysis → Spec Generation → Harness Generation → Validation + Bug Hunting

Runs all phases with optional review agents between each phase.
All agent logs and review results are saved for inspection.

Usage:
  specular run [options] "name|github|lang|reference" [...]

Example (single system):
  specular run "cometbft|cometbft/cometbft|Go|Tendermint BFT"

Example (multiple systems):
  specular run \\
    "braft|brpc/braft|C++|Raft (Ongaro 2014)" \\
    "sofa-jraft|sofastack/sofa-jraft|Java|Raft (Ongaro 2014)"

Options:
  --dry-run              Print commands without executing
  --skip-analysis        Skip code analysis (use existing outputs)
  --skip-specgen         Skip spec generation (use existing outputs)
  --skip-harness         Skip harness generation (use existing harness/traces)
  --skip-validate        Skip validation
  --skip-confirmation    Skip Phase 4a bug confirmation
  --skip-classification  Skip Phase 4b severity classification
  --skip-repair-loop     Skip the confirmation back-edge repair loop (default: enabled)
  --confirm-first=MODE   Confirm the Phase 1 Scenarios before modeling. 'only' stops after their
                         confirmation and classification; 'continue' then runs Phases 2-3 unchanged and
                         confirms only model-checking findings that do not repeat a confirmed defect
  --legacy-confirm       Phase 4a: single-agent confirmation instead of the default parallel per-finding
  --confirm-debate       Phase 4a: add the adversarial Challenger debate (parallel mode; default off)
  --max-repair-rounds=N  Global repair-loop round cap; unresolved requests are then filed under deferred/ (default: 10; 0 = unlimited)
  --reconfirm-all        Repair loop: confirm every current violation again after each repair, instead of
                         keeping the verdicts the repair did not change
  --enable-reviews        Enable review steps (disabled by default)
  --orchestration=MODE   phased (default): one agent session per phase. single-session (experimental): one
                         main agent session per target performs analysis through validation and repairs,
                         while confirmation and classification keep separate clean contexts; with
                         --skip-analysis it starts at spec generation from the existing Phase 1 outputs.
                         Single-session runs also pin the hard rules and add the working-notes area unless
                         SPECULAR_RULES/SPECULAR_NOTES are set, and reject options they do not support yet
  --max-parallel=N       Hard limit for concurrent agents. When omitted, ordinary phases run 1 target
                         agent at a time and per-finding bug confirmation runs up to 4 at a time
  --max-turns=N          Max agent turns (default: 0 = unlimited)
  --policy-retries=N     Policy-block recovery retries after the initial attempt (default: 40; 0 disables)
  --transient-resumes=N  Transient provider/transport session resumes after the initial attempt (default: 20; 0 disables)
  --agent=NAME           Agent adapter to use (default: claude-code; e.g., claude-code, codex, copilot-cli, cursor-cli, opencode, pi, agy)
  --agent-config=PATH    JSON file selecting an agent/model profile per phase
  --claude-alias=NAME    Claude CLI profile (default: claude)
  --model=NAME           Model forwarded to every agent adapter
  --effort=LEVEL         Reasoning effort forwarded to every agent adapter
  --artifact=PATH        Path to system artifact/source code
  --byom=PATH            Use user-provided model artifacts and run Phase 2 onward
  --findings-from=PATH   Reuse unresolved findings from a prior target output
  --guidance=PATH        Target-specific modeling guidance (single-target runs only)
  --ci-init              Build and register an initial CI baseline with core-depth guidance
                         (one target, isolated output; accepts --byom; registration is not verification)
  --ci-dir=PATH          Persistent project directory shared by initialization and incremental runs
  --incremental          Run one Agent through the incremental-modeling skill using --ci-dir
                         (see 'specular run --incremental --help' for supported options)
  --ci-candidate         Save an incremental result without updating the branch's current model
  --revision=REF         Verify that the supplied CI source is checked out at this revision
  --keep-original        Work in a full private copy and write a reviewable changes.patch
  --tlc-memory-limit=SIZE
                         Aggregate -m + -M budget for TLCs in this run (default: auto,
                         80% of effective available memory at the first TLC start)
  --tlc-worker-limit=N   Optional aggregate TLC worker bound (default: unset; report only)
  --isolate              Isolated workspace (the default): all outputs go to
                         runs/<run-id>/ — parallel-safe, keeps case-studies/
                         pristine. Sources are read from case-studies/<name>/artifact
                         or --artifact unless --keep-original copies them.
  --no-isolate           Legacy layout: outputs under $PWD/.specular-output
                         (a single target cd's into case-studies/<name>/ when
                         it exists)
  --run-id=ID            Attach to runs/ID — reuse an existing run's workspace,
                         resume unfinished agent conversations at their phase
                         (implies --isolate)
  --fresh-context        With --run-id, abandon unfinished conversations and
                         start the selected phases with fresh agent context

Output navigation (default isolated layout):
  runs/<run-id>/
    ├── index.md                    # Choose a target
    ├── pipeline-summary.md         # Final run summary, when available
    ├── pipeline.log                # Full pipeline log
    └── <name>/
        └── .specular-output/
            ├── index.md            # Human-readable results guide
            └── ...                 # Existing phase artifacts

"""

DIVIDER = "════════════════════════════════════════════════════════════"
ORCHESTRATION_MODES = ("single-session", "phased")
# Switches of the single-session main session kept in a run's resume configuration:
# (stored key, environment variable, current value, notice label).
SINGLE_SESSION_TOGGLES = (
    ("strict_outputs", output_contract.STRICT_ENV, output_contract.strict, "strict outputs"),
    ("delegation", delegation.DELEGATION_ENV, delegation.enabled, "delegation guidance"),
)
BYOM_CONFLICTING_FLAGS = (
    "--skip-analysis",
    "--skip-specgen",
    "--skip-harness",
    "--skip-validate",
    "--skip-confirmation",
    "--skip-classification",
    "--skip-repair-loop",
)


def log(msg: str) -> None:
    """Mirror bash `log() { echo "[$(date '+%H:%M:%S')] $*"; }`."""
    print(f"[{time.strftime('%H:%M:%S')}] {msg}")


def divider() -> None:
    print()
    print(DIVIDER)


def _date_iseconds() -> str:
    """Mirror `date -Iseconds` (local time, seconds precision, tz offset)."""
    return datetime.now().astimezone().isoformat(timespec="seconds")


def _git_source_commit(path: Path) -> str | None:
    try:
        source = path.resolve(strict=True)
        result = subprocess.run(
            ["git", "-C", str(source), "rev-parse", "--show-toplevel", "HEAD"],
            env=clean_git_environment(),
            capture_output=True,
            text=True,
        )
        lines = result.stdout.splitlines()
        if (
            result.returncode == 0
            and len(lines) == 2
            and Path(lines[0]).resolve() == source
            and re.fullmatch(r"[0-9a-f]{40}(?:[0-9a-f]{24})?", lines[1]) is not None
        ):
            return lines[1]
    except (OSError, RuntimeError, UnicodeError):
        pass
    return None


def _b(flag: bool) -> str:
    """bash booleans print as the literal command names `true` / `false`."""
    return "true" if flag else "false"


# ──────────────────────────────────────────────────────────
# Workspace isolation (step 4): runs/<run-id>/<name>/.specular-output


def generate_run_id() -> str:
    """Sortable, human-readable, collision-safe: 20260703-153000-a1b2."""
    return time.strftime("%Y%m%d-%H%M%S") + "-" + secrets.token_hex(2)


def _valid_run_id(run_id: str) -> bool:
    """Attach ids become a path segment under runs/ — reject anything that
    could escape it (separators, `.`/`..`) or garble logs (whitespace)."""
    return bool(re.fullmatch(r"[A-Za-z0-9._-]+", run_id)) and run_id not in (".", "..")


# ──────────────────────────────────────────────────────────
# Repair-request primitives (confirmation back-edge)
#
# Repair requests live at <work_dir>/spec/repair-requests/RR-*.md. Their
# frontmatter `status:` is the single source of truth. See
# the bug-confirmation skill's repair-request format.
# ──────────────────────────────────────────────────────────
def rr_field(path: str | Path, field: str) -> str:
    """First frontmatter `<field>:` value within the top 25 lines, trailing
    whitespace stripped — bash `sed -n "1,25{s/^field:[[:space:]]*//p}" | head -1`."""
    prefix = field + ":"
    try:
        lines = Path(path).read_text(errors="replace").splitlines()
    except OSError:
        return ""
    for ln in lines[:25]:
        if ln.startswith(prefix):
            return ln[len(prefix) :].strip()
    return ""


def rr_status(path: str | Path) -> str:
    """Status with ALL whitespace removed — bash `... | tr -d '[:space:]'`."""
    return re.sub(r"[ \t\n\r\f\v]", "", rr_field(path, "status"))


def rr_set_status(path: str | Path, new_status: str, note: str) -> None:
    """Set status + append a History bullet (read-modify-write one file). Same
    semantics as the bash-embedded python: only the first `status:` line within
    the top 25 is rewritten; the bullet is appended even if none was found; a
    missing trailing newline is repaired first."""
    p = Path(path)
    with open(p) as fh:
        lines = fh.readlines()
    for i, ln in enumerate(lines[:25]):
        if ln.startswith("status:"):
            lines[i] = f"status: {new_status}\n"
            break
    if lines and not lines[-1].endswith("\n"):
        lines[-1] += "\n"
    lines.append(f"- {note}\n")
    with open(p, "w") as fh:
        fh.writelines(lines)


# ──────────────────────────────────────────────────────────
# Quota gate
# ──────────────────────────────────────────────────────────
def wait_for_quota(
    usage_script: str | Path,
    q5: str,
    q7: str,
    max_waits: str,
    claude_alias: str,
    sleep_fn: Callable[[float], object] = time.sleep,
    *,
    reactive: bool = False,
    fallback_seconds: float | None = None,
    agent: str = "claude-code",
    model: str | None = None,
) -> int:
    """Compatibility wrapper retaining pipelinelib's timestamped logging."""
    return _wait_for_quota(
        usage_script=usage_script,
        q5=q5,
        q7=q7,
        max_waits=max_waits,
        claude_alias=claude_alias,
        sleep_fn=sleep_fn,
        log_fn=log,
        reactive=reactive,
        fallback_seconds=fallback_seconds,
        agent=agent,
        model=model,
    )


class Pipeline:
    """Parsed configuration + the phase sequencing of the bash `main`."""

    def __init__(self) -> None:
        # None means the user omitted the flag, so each phase applies its own
        # default (1 normally; 4 for per-finding bug confirmation). A string,
        # including "", is an explicit value forwarded for launcher validation.
        self.max_parallel: str | None = None
        self.max_turns = "0"  # deprecated verbatim passthrough
        self._max_parallel_given = False
        self._max_turns_given = False
        self.policy_retries = DEFAULT_POLICY_RETRIES
        self.transient_resumes = DEFAULT_TRANSIENT_RESUMES
        self._policy_retries_given = False
        self._transient_resumes_given = False
        self.dry_run = False
        self.skip_analysis = False
        self.skip_specgen = False
        self.skip_harness = False
        self.skip_validation = False
        self.skip_confirmation = False
        self.skip_classification = False
        self.skip_repair_loop = False
        self.confirm_first: str | None = None  # --confirm-first=only|continue
        self._confirm_first_given = False
        self.confirm_legacy = False  # --legacy-confirm: single-agent Phase 4a instead of the default parallel
        self.confirm_debate = False  # --confirm-debate: add the adversarial Challenger (parallel mode)
        self._confirm_legacy_given = False
        self._confirm_debate_given = False
        # `or`: bash ${VAR:-default} treats an exported-but-empty var as unset
        self.max_repair_rounds = os.environ.get("MAX_REPAIR_ROUNDS") or "10"
        self._max_repair_rounds_given = False
        self.reconfirm_all = False  # --reconfirm-all: repair rounds confirm every current violation again
        self._repair_loop_targets: list[str] = []
        self.skip_reviews = True
        self._enable_reviews_given = False
        # Phased unless --orchestration=single-session is requested (parse_args)
        # or restored from a single-session run's configuration.
        self.orchestration = "phased"
        self._orchestration_requested: str | None = None
        # Attach notes logged inside pipeline.log (e.g. restored prompt toggles).
        self.resume_notices: list[str] = []
        self.agent = "claude-code"
        self._agent_given = False
        self.agent_config_path: Path | None = None
        self.agent_routing: AgentRouting | None = None
        self.claude_alias = os.environ.get("CLAUDE_ALIAS") or "claude"
        self._claude_alias_given = False
        # None means no pipeline CLI override: phase launchers may consult
        # SPECULAR_MODEL / SPECULAR_EFFORT.  "" is an explicit empty flag and
        # must survive into the child so it can clear those environment values.
        self.model: str | None = None
        self.effort: str | None = None
        self._model_given = False
        self._effort_given = False
        self.artifact = ""
        self._artifact_given = False
        self.findings_from: Path | None = None
        self._findings_run_id = ""
        self._findings_fresh_targets: set[str] = set()
        self.byom_path: Path | None = None
        self._byom_given = False
        self.guidance_path: Path | None = None
        self.guidance_text: str | None = None
        self._guidance_given = False
        self.ci_init = False
        self._ci_init_given = False
        self._ci_init_inputs: Path | None = None
        self._ci_init_source_before: dict[str, Any] | None = None
        self.keep_original = False
        self._keep_original_given = False
        self._snapshot_sources: dict[str, Path] = {}
        self._snapshot_paths: list[Path] = []
        self.tlc_memory_limit: str | None = None
        self.tlc_worker_limit: str | None = None
        self.targets: list[str] = []
        # QUOTA_SHORT/QUOTA_LONG name the thresholds by window length (up to
        # a day / longer); they take precedence over QUOTA_5H/QUOTA_7D.
        self.quota_5h = os.environ.get("QUOTA_SHORT") or os.environ.get("QUOTA_5H") or "85"
        self.quota_7d = os.environ.get("QUOTA_LONG") or os.environ.get("QUOTA_7D") or "95"
        self.quota_max_waits = os.environ.get("QUOTA_MAX_WAITS") or "6"
        self._targets_given = False
        # workspace isolation (step 4; default since step 7d) — run_dir stays
        # None only in legacy mode (--no-isolate)
        self.isolate = True
        self._isolate_explicit = False  # an isolation flag was given (vs the default)
        self._no_isolate_given = False
        self.run_id = ""
        self._run_id_given = False  # `--run-id=` (empty) must error, not mint a fresh id
        self.fresh_context = False
        self._attached_existing_run = False
        self._restored_routes: dict[str, AgentSelection] | None = None
        self._restored_default: AgentSelection | None = None
        self._manual_resume_phase: str | None = None
        self._manual_launch_cwd: Path | None = None
        self._run_lock_fd: int | None = None
        self.run_dir: Path | None = None
        self.pipeline_log_path: Path | None = None
        self.tlc_scope = ""
        self.argv: list[str] = []
        self.resource_summary: ResourceSummaryTracker | None = None
        self._resource_phase_key: str | None = None
        self._resource_invocation_id: str | None = None

    # ── argument parsing (runs before the tee starts, like the bash top level) ──
    def parse_args(self, argv: list[str]) -> int | None:
        """Returns an exit code for the pre-tee exits (--help / unknown option),
        None to proceed."""
        self.argv = list(argv)  # recorded verbatim in run.json
        for arg in argv:
            if arg == "--dry-run":
                self.dry_run = True
            elif arg == "--ci-init":
                self.ci_init = True
                self._ci_init_given = True
            elif arg == "--skip-analysis":
                self.skip_analysis = True
            elif arg == "--skip-specgen":
                self.skip_specgen = True
            elif arg == "--skip-harness":
                self.skip_harness = True
            elif arg == "--skip-validate":
                self.skip_validation = True
            elif arg == "--skip-confirmation":
                self.skip_confirmation = True
            elif arg == "--skip-classification":
                self.skip_classification = True
            elif arg == "--skip-repair-loop":
                self.skip_repair_loop = True
            elif arg == "--confirm-first" or arg.startswith("--confirm-first="):
                mode = arg.split("=", 1)[1] if "=" in arg else ""
                if mode not in confirm_first.MODES or self._confirm_first_given:
                    print("ERROR: --confirm-first requires one value: only or continue", file=sys.stderr)
                    return 1
                self.confirm_first = mode
                self._confirm_first_given = True
            elif arg == "--legacy-confirm":
                self.confirm_legacy = True
                self._confirm_legacy_given = True
            elif arg == "--confirm-debate":
                self.confirm_debate = True
                self._confirm_debate_given = True
            elif arg.startswith("--max-repair-rounds="):
                self.max_repair_rounds = arg.split("=", 1)[1]
                self._max_repair_rounds_given = True
            elif arg == "--reconfirm-all":
                self.reconfirm_all = True
            elif arg == "--enable-reviews":
                self.skip_reviews = False
                self._enable_reviews_given = True
            elif arg.startswith("--orchestration="):
                mode = arg.split("=", 1)[1]
                if mode not in ORCHESTRATION_MODES or self._orchestration_requested is not None:
                    print("ERROR: --orchestration requires one value: single-session or phased", file=sys.stderr)
                    return 1
                self._orchestration_requested = mode
            elif arg == "--isolate":
                self.isolate = True
                self._isolate_explicit = True
            elif arg == "--no-isolate":
                self.isolate = False
                self._isolate_explicit = True
                self._no_isolate_given = True
            elif arg.startswith("--run-id="):
                self.run_id = arg.split("=", 1)[1]
                self._run_id_given = True
                self.isolate = True  # attaching implies isolation
                self._isolate_explicit = True
            elif arg == "--fresh-context":
                self.fresh_context = True
            elif arg.startswith("--findings-from="):
                raw = arg.split("=", 1)[1]
                if not raw or self.findings_from is not None or not Path(raw).expanduser().is_dir():
                    print("ERROR: --findings-from requires one existing prior output directory", file=sys.stderr)
                    return 1
                self.findings_from = Path(raw).expanduser().resolve()
            elif arg.startswith("--max-parallel="):
                self.max_parallel = arg.split("=", 1)[1]
                self._max_parallel_given = True
            elif arg.startswith("--max-turns="):
                self.max_turns = arg.split("=", 1)[1]
                self._max_turns_given = True
            elif arg.startswith("--policy-retries="):
                self._policy_retries_given = True
                raw = arg.split("=", 1)[1]
                try:
                    self.policy_retries = _parse_policy_retries(raw)
                except ValueError:
                    print(
                        f"ERROR: --policy-retries must be a non-negative integer, got '{raw}'",
                        file=sys.stderr,
                    )
                    return 1
            elif arg.startswith("--transient-resumes="):
                self._transient_resumes_given = True
                raw = arg.split("=", 1)[1]
                try:
                    self.transient_resumes = _parse_transient_resumes(raw)
                except ValueError:
                    print(
                        f"ERROR: --transient-resumes must be a non-negative integer, got '{raw}'",
                        file=sys.stderr,
                    )
                    return 1
            elif arg.startswith("--agent="):
                self.agent = arg.split("=", 1)[1]
                self._agent_given = True
            elif arg.startswith("--agent-config="):
                raw_path = arg.split("=", 1)[1]
                if not raw_path:
                    print("ERROR: --agent-config requires a path", file=sys.stderr)
                    return 1
                try:
                    config_path = Path(raw_path).expanduser()
                    if not config_path.is_absolute():
                        config_path = _logical_cwd() / config_path
                    self.agent_config_path = config_path.resolve()
                except (OSError, RuntimeError) as exc:
                    print(f"ERROR: invalid --agent-config path '{raw_path}': {exc}", file=sys.stderr)
                    return 1
            elif arg.startswith("--claude-alias="):
                self.claude_alias = arg.split("=", 1)[1]
                self._claude_alias_given = True
            elif arg.startswith("--model="):
                self.model = arg.split("=", 1)[1]
                self._model_given = True
            elif arg.startswith("--effort="):
                self.effort = arg.split("=", 1)[1]
                self._effort_given = True
            elif arg.startswith("--artifact="):
                self.artifact = arg.split("=", 1)[1]
                self._artifact_given = True
            elif arg.startswith("--byom="):
                if self._byom_given:
                    print("ERROR: --byom may be specified only once", file=sys.stderr)
                    return 1
                raw_path = arg.split("=", 1)[1]
                if not raw_path:
                    print("ERROR: --byom requires a path", file=sys.stderr)
                    return 1
                self._byom_given = True
                try:
                    self.byom_path = self._normalize_byom_path(raw_path)
                except (OSError, RuntimeError, ValueError) as exc:
                    print(f"ERROR: invalid --byom path '{raw_path}': {exc}", file=sys.stderr)
                    return 1
            elif arg.startswith("--guidance="):
                if self._guidance_given:
                    print("ERROR: --guidance may be specified only once", file=sys.stderr)
                    return 1
                raw_path = arg.split("=", 1)[1]
                if not raw_path:
                    print("ERROR: --guidance requires a path", file=sys.stderr)
                    return 1
                self._guidance_given = True
                try:
                    expanded = Path(raw_path).expanduser()
                    if not expanded.is_absolute():
                        expanded = _logical_cwd() / expanded
                    self.guidance_path = Path(os.path.abspath(expanded))
                    self.guidance_text = self.guidance_path.read_text(errors="replace")
                except (OSError, RuntimeError) as exc:
                    print(f"ERROR: cannot read --guidance file '{raw_path}': {exc}", file=sys.stderr)
                    return 1
            elif arg == "--keep-original":
                self.keep_original = True
                self._keep_original_given = True
            elif arg.startswith("--tlc-memory-limit="):
                self.tlc_memory_limit = arg.split("=", 1)[1]
            elif arg.startswith("--tlc-worker-limit="):
                self.tlc_worker_limit = arg.split("=", 1)[1]
            elif arg in ("--help", "-h"):
                sys.stdout.write(USAGE)
                return 0
            elif arg.startswith("-"):
                print(f"Unknown option: {arg}")
                return 1
            else:
                self.targets.append(arg)
        if self.confirm_legacy and self.confirm_debate:
            print("ERROR: --legacy-confirm conflicts with --confirm-debate", file=sys.stderr)
            return 1
        if self.agent_config_path is not None and (
            self._agent_given or self.model is not None or self.effort is not None
        ):
            print(
                "ERROR: --agent-config cannot be combined with --agent, --model, or --effort",
                file=sys.stderr,
            )
            return 1
        if self.agent_config_path is not None:
            try:
                self.agent_routing = load_agent_routing(self.agent_config_path)
            except (AgentConfigError, OSError) as exc:
                print(f"ERROR: {exc}", file=sys.stderr)
                return 1
        targets_given = bool(self.targets)
        if not self.targets:
            self.targets.append(_logical_cwd().name)  # bash `basename "$PWD"` (logical)
        self._targets_given = targets_given
        if self.findings_from is not None and len(self.targets) != 1:
            print("ERROR: --findings-from supports exactly one target", file=sys.stderr)
            return 1
        ci_error = self._ci_init_option_error()
        if ci_error is not None:
            print(f"ERROR: {ci_error}", file=sys.stderr)
            return 1
        byom_error = self._byom_option_error()
        if byom_error is not None:
            print(f"ERROR: {byom_error}", file=sys.stderr)
            return 1
        if self.byom_path is not None:
            self.skip_analysis = True
        confirm_first_error = self._confirm_first_option_error()
        if confirm_first_error is not None:
            print(f"ERROR: {confirm_first_error}", file=sys.stderr)
            return 1
        self._apply_confirm_first()
        if self.guidance_path is not None and len(self.targets) != 1:
            print("ERROR: --guidance supports exactly one target per run", file=sys.stderr)
            return 1
        # order-independent: the two are contradictory however they arrive
        # (e.g. scheduler-injected --run-id + a --no-isolate from queue flags)
        if self._run_id_given and self._no_isolate_given:
            print("ERROR: --no-isolate conflicts with --run-id", file=sys.stderr)
            return 1
        if self.fresh_context and not self._run_id_given:
            print("ERROR: --fresh-context requires --run-id", file=sys.stderr)
            return 1
        if self.keep_original and not self.isolate:
            print("ERROR: --keep-original conflicts with --no-isolate", file=sys.stderr)
            return 1
        if self._artifact_given:
            normalized_artifact = _normalize_artifact_dir(self.artifact)
            if normalized_artifact is None:
                print(f"ERROR: --artifact must be an existing directory: {self.artifact}", file=sys.stderr)
                return 1
            # The legacy single-target flow may chdir before launching phases.
            # Stabilize a relative CLI path while it still refers to the caller's cwd.
            self.artifact = normalized_artifact

        memory_limit = self.tlc_memory_limit
        if memory_limit is None:
            memory_limit = os.environ.get(MEMORY_LIMIT_ENV) or None
        worker_limit = self.tlc_worker_limit
        if worker_limit is None:
            worker_limit = os.environ.get(WORKER_LIMIT_ENV) or None
        try:
            if memory_limit is not None:
                parse_memory_limit(memory_limit)
            if worker_limit is not None:
                parse_worker_limit(worker_limit)
        except ValueError as exc:
            print(f"ERROR: {exc}", file=sys.stderr)
            return 1

        # Validate the repair budget before any phase starts.  int() in
        # run_repair_loop used to make malformed values fail only after the
        # expensive foreground phases had completed, while a negative value
        # silently skipped every round and immediately deferred all OPEN work.
        if not re.fullmatch(r"[0-9]+", self.max_repair_rounds):
            print(
                "ERROR: MAX_REPAIR_ROUNDS/--max-repair-rounds must be a non-negative integer, "
                f"got '{self.max_repair_rounds}'",
                file=sys.stderr,
            )
            return 1
        # wart fix (step 7): garbage quota config fails fast (pre-tee, like the
        # option errors). The bash pushed the values into the gate's arithmetic,
        # where a bad threshold read as "usage parse failed" and silently
        # DISABLED the gate, and a bad QUOTA_MAX_WAITS crashed mid-run.
        for label, val, conv in (
            ("QUOTA_SHORT" if os.environ.get("QUOTA_SHORT") else "QUOTA_5H", self.quota_5h, float),
            ("QUOTA_LONG" if os.environ.get("QUOTA_LONG") else "QUOTA_7D", self.quota_7d, float),
            ("QUOTA_MAX_WAITS", self.quota_max_waits, int),
        ):
            try:
                parsed = conv(val)
            except ValueError:
                print(f"ERROR: {label} must be numeric, got '{val}'", file=sys.stderr)
                return 1
            # inf/nan parse fine but make the gate's `usage > limit` comparison
            # never fire — the same silently-disabled gate this check prevents
            if conv is float and not math.isfinite(parsed):
                print(f"ERROR: {label} must be a finite number, got '{val}'", file=sys.stderr)
                return 1
        orchestration_error = self._resolve_orchestration()
        if orchestration_error is not None:
            print(f"ERROR: {orchestration_error}", file=sys.stderr)
            return 1
        return None

    def _single_session_conflicts(self) -> list[str]:
        """Options the single-session main session does not support yet.

        ``--skip-analysis`` is supported: the main session then starts at spec
        generation from the Phase 1 outputs already in each target's output
        directory. The other stages run in one conversation and cannot be skipped.
        """
        skips = ("--skip-specgen", "--skip-harness", "--skip-validate")
        conflicts = [flag for flag in skips if flag in self.argv]
        for enabled, flag in (
            (self.byom_path is not None, "--byom"),
            (self.ci_init, "--ci-init"),
            (self.confirm_first is not None, f"--confirm-first={self.confirm_first}"),
            (self.findings_from is not None, "--findings-from"),
            (not self.skip_reviews, "--enable-reviews"),
            (not self.isolate, "--no-isolate"),
        ):
            if enabled:
                conflicts.append(flag)
        if self.agent_routing is not None and self._restored_routes is None:
            differing = self.agent_routing.main_session_differences()
            if differing:
                conflicts.append(
                    f"--agent-config routing {', '.join(differing)} to another profile than the main session"
                )
        return conflicts

    def _resolve_orchestration(self) -> str | None:
        """Phased unless single-session is requested; single-session rejects options it does not support."""
        requested = self._orchestration_requested
        if getattr(self, "incremental", False):
            # The incremental CI workflow already runs as one conversation.
            self.orchestration = "phased"
            return None if requested is None else "--orchestration does not apply to --incremental"
        if requested != "single-session":
            self.orchestration = "phased"
            if self.agent_routing is not None and "main" in self.agent_routing.phases:
                return "--agent-config phases.main applies only to --orchestration=single-session"
            return None
        conflicts = self._single_session_conflicts()
        if conflicts:
            return f"--orchestration=single-session does not support {'; '.join(conflicts)} yet; use --orchestration=phased"
        self.orchestration = "single-session"
        self._apply_single_session_prompt_defaults()
        return None

    @staticmethod
    def _apply_single_session_prompt_defaults() -> None:
        from specular.single_session import apply_prompt_defaults

        apply_prompt_defaults()

    @staticmethod
    def _normalize_byom_path(raw_path: str) -> Path:
        expanded = Path(raw_path).expanduser()
        if not expanded.is_absolute():
            expanded = _logical_cwd() / expanded
        path = expanded.resolve(strict=True)
        if not (path.is_file() or path.is_dir()):
            raise ValueError("expected an existing file or directory")
        if not os.access(path, os.R_OK):
            raise ValueError("path is not readable")
        return path

    def _byom_option_error(self) -> str | None:
        if self.byom_path is None:
            return None
        conflicts = [flag for flag in BYOM_CONFLICTING_FLAGS if flag in self.argv]
        if conflicts:
            return f"--byom conflicts with {', '.join(conflicts)}; BYOM runs every phase after analysis"
        if not self.isolate:
            return "--byom requires isolated mode; remove --no-isolate (isolation is the default)"
        return None

    def _confirm_first_option_error(self) -> str | None:
        if self.confirm_first is None:
            return None
        flag = f"--confirm-first={self.confirm_first}"
        for enabled, other in (
            (self.byom_path is not None, "--byom"),
            (self.ci_init, "--ci-init"),
            (self.confirm_legacy, "--legacy-confirm"),
            (self.skip_confirmation, "--skip-confirmation"),
        ):
            if enabled:
                return f"{flag} cannot be combined with {other}"
        if self.confirm_first == "continue":
            if self.findings_from is not None:
                return f"{flag} cannot be combined with --findings-from"
            if not self.isolate:
                return f"{flag} requires isolated output; remove --no-isolate"
        return None

    def _apply_confirm_first(self) -> None:
        """``only`` has no model phases and therefore no model to repair."""
        if self.confirm_first == "only":
            self.skip_specgen = True
            self.skip_harness = True
            self.skip_validation = True
            self.skip_repair_loop = True

    @staticmethod
    def _seal_scenarios(name: str, work: Path) -> confirm_first.Sealed:
        """Seal one target's Scenario results.

        Unfinished Scenario conversations are retired first: the late pass
        confirms those candidates in new conversations, and a sealed target
        must leave no Scenario conversation for resume to mistake for the
        late pass or for Phase 2 to wait on.
        """
        for fid in confirm_first.unfinished(work):
            resumelib.complete_prefix(("confirm", name, "finding", fid))
        return confirm_first.seal(work)

    def _confirm_first_pending(self, names: list[str]) -> list[str]:
        """Targets whose Scenario confirmation has not been sealed for the current brief."""
        pending: list[str] = []
        for name in names:
            work = Path(self.get_work_dir(name))
            try:
                if confirm_first.interrupted(work):
                    self._seal_scenarios(name, work)
                current = confirm_first.is_current(work)
            except (confirm_first.SealError, resumelib.ResumeError, OSError) as exc:
                log(f"ERROR: {name}: {exc}")
                raise SystemExit(1) from None
            if current:
                continue
            if confirm_first.sealed_exists(work):
                log(f"{name}: the modeling brief changed; discarding the earlier Scenario confirmation")
                confirm_first.discard(work)
            pending.append(name)
        return pending

    def run_confirm_first_stage(self, names: list[str]) -> None:
        """Confirm and seal the Scenario candidates before Phase 2 (continue mode)."""
        pending = names if self.dry_run else self._confirm_first_pending(names)
        if not pending:
            log("Scenario confirmation already sealed; continuing with modeling")
            return
        pre = ["--scenarios-only", *(["--debate"] if self.confirm_debate else [])]
        with self.resource_phase("phase4a", pending):
            self.wait_for_phase_quota("confirm")
            try:
                self._phase(
                    "CONFIRM FIRST: SCENARIO CONFIRMATION (before modeling)",
                    "launch_bug_confirmation.sh",
                    self._phase_args(pending, pre=pre, phase="confirm"),
                )
            except SystemExit as exc:
                # Exit 1 includes a report with INCOMPLETE findings. Those do
                # not hold modeling back: sealing accepts them and the late
                # pass confirms them again. Sealing rejects any other failure.
                if exc.code != 1:
                    raise
                log("Scenario confirmation did not finish every candidate; checking what can be sealed")
        if self.dry_run:
            return
        for name in pending:
            work = Path(self.get_work_dir(name))
            try:
                sealed = self._seal_scenarios(name, work)
            except (confirm_first.SealError, resumelib.ResumeError, OSError) as exc:
                log(f"ERROR: {name}: cannot seal the Scenario confirmation: {exc}")
                raise SystemExit(1) from None
            log(f"{name}: sealed {len(sealed.candidates)} Scenario verdict(s) in {work / confirm_first.DIRECTORY}")
            if sealed.incomplete:
                log(
                    f"{name}: {', '.join(sealed.incomplete)} INCOMPLETE; "
                    "confirmed again with the model-checking findings"
                )

    def _ci_init_option_error(self) -> str | None:
        if not self.ci_init:
            return None
        conflicts = [flag for flag in BYOM_CONFLICTING_FLAGS if flag in self.argv]
        if conflicts:
            return f"--ci-init conflicts with {', '.join(conflicts)}; initialization does not allow phase skips"
        if len(self.targets) != 1:
            return "--ci-init supports exactly one target per run"
        if not self.isolate:
            return "--ci-init requires isolated output; remove --no-isolate"
        return None

    def confirm_without_guidance(self) -> bool:
        """Confirm an interactive run that has no target-specific guidance.

        Never read stdin when the prompt could be hidden or unattended. Batch
        workers redirect their output, so they take this non-interactive path
        even when the scheduler itself was started from a terminal.
        """
        if self.guidance_path is not None or self.ci_init:
            return True
        if not (sys.stdin.isatty() and sys.stdout.isatty()):
            print(
                "WARNING: no --guidance file provided; continuing without "
                "target-specific guidance in non-interactive mode.",
                file=sys.stderr,
            )
            return True
        try:
            answer = input("No --guidance file was provided. Continue without target-specific guidance? [y/N] ")
        except (EOFError, KeyboardInterrupt):
            print()
            answer = ""
        if answer.strip().lower() not in {"y", "yes"}:
            print("Aborted. Pass --guidance=PATH to provide target-specific guidance.")
            return False
        return True

    def should_confirm_without_guidance_before_resolve(self) -> bool:
        """Return whether the CLI should prompt before run state can change.

        Existing explicit runs may already have guidance in their immutable
        resume configuration. Read only that field here; full validation and
        restoration remain resolve_run_dir's responsibility.
        """
        if self.guidance_path is not None or self.ci_init:
            return False
        if not self._run_id_given:
            return True
        if not _valid_run_id(self.run_id):
            return False  # resolve_run_dir reports the invalid ID

        run_dir = self.run_storage_root() / self.run_id
        try:
            run_info = run_dir.lstat()
        except FileNotFoundError:
            return True
        except OSError:
            return False  # resolve_run_dir reports the inspection failure
        if not stat.S_ISDIR(run_info.st_mode):
            return False  # resolve_run_dir reports the unsafe run path
        try:
            stored = resumelib.load_configuration(run_dir)
        except resumelib.ResumeError:
            # A legacy run without checkpoints can proceed only through
            # --fresh-context, so confirm before that reset can discard state.
            return self.fresh_context
        return stored.get("guidance") is None and stored.get("ci_init") is not True

    # ── workspace isolation (step 4; runs before the tee so pipeline.log can
    #    land in the run root) ──
    def _resolve_snapshot_sources(self, fallback_artifact: str = "") -> dict[str, Path]:
        names = self.extract_names()
        if len(names) != len(self.targets) or len(set(names)) != len(names):
            raise SnapshotError("--keep-original requires one unique, non-empty target name per target")
        workspace = Workspace(
            self.targets,
            artifact=self.artifact or fallback_artifact,
            run_dir=self.run_dir,
        )
        sources: dict[str, Path] = {}
        for name in names:
            repo = workspace.find_original_repo_dir(name)
            if not repo:
                raise SnapshotError(f"cannot find source for {name!r}; pass --artifact=/path/to/source")
            source = Path(repo).resolve()
            if not source.is_dir():
                raise SnapshotError(f"source is not a directory: {source}")
            sources[name] = source
        return sources

    def _check_snapshot_overlap(self) -> None:
        assert self.run_dir is not None
        run_root = self.run_dir.resolve()
        for source in self._snapshot_sources.values():
            if run_root == source or run_root.is_relative_to(source) or source.is_relative_to(run_root):
                raise SnapshotError(f"run storage must be outside the source tree: {source}")

    def _route_specs(self) -> dict[str, tuple[str, str | None]]:
        if self.orchestration == "single-session":
            return {"main": ("main", None), "confirm": ("confirm", None), "classify": ("classify", None)}
        return {
            "analyze": ("analyze", None),
            "specgen": ("specgen", None),
            "harness": ("harness", None),
            "validate": ("validate", None),
            "confirm": ("confirm", None),
            "repair": ("repair", "validate"),
            "classify": ("classify", None),
            "review:analysis": ("review", "analyze"),
            "review:specgen": ("review", "specgen"),
            "review:validation": ("review", "validate"),
        }

    def _route_selections(self) -> dict[str, AgentSelection]:
        """Each route's agent with the model and effort knowable at run creation."""
        routes: dict[str, AgentSelection] = {}
        for route_name, (phase, fallback) in self._route_specs().items():
            selection = self._agent_selection(phase, fallback=fallback)
            model, effort = self._resolved_run_tuning(selection)
            routes[route_name] = AgentSelection(selection.agent, model, effort, selection.codex_profile)
        return routes

    def _resumable_selection(self, selection: AgentSelection) -> AgentSelection:
        """Freeze values known at run creation while preserving explicit resets."""
        resolved_model, resolved_effort = self._resolved_run_tuning(selection)
        return AgentSelection(
            agent=selection.agent,
            model=selection.model if selection.model is not None else resolved_model,
            effort=selection.effort if selection.effort is not None else resolved_effort,
            codex_profile=selection.codex_profile,
        )

    @staticmethod
    def _selection_document(selection: AgentSelection) -> dict[str, str | None]:
        document = {"agent": selection.agent, "model": selection.model, "effort": selection.effort}
        if selection.codex_profile is not None:
            document["codex_profile"] = selection.codex_profile
        return document

    @staticmethod
    def _selection_from_document(value: object, label: str) -> AgentSelection:
        if not isinstance(value, dict):
            raise resumelib.ResumeError(f"invalid {label}: expected an object")
        agent = value.get("agent")
        model = value.get("model")
        effort = value.get("effort")
        if not isinstance(agent, str) or not agent:
            raise resumelib.ResumeError(f"invalid {label} agent")
        if model is not None and not isinstance(model, str):
            raise resumelib.ResumeError(f"invalid {label} model")
        if effort is not None and not isinstance(effort, str):
            raise resumelib.ResumeError(f"invalid {label} effort")
        codex_profile = value.get("codex_profile")
        if codex_profile is not None and (
            not isinstance(codex_profile, str) or agent != "codex" or codex_profile_name_error(codex_profile)
        ):
            raise resumelib.ResumeError(f"invalid {label} codex_profile")
        return AgentSelection(agent=agent, model=model, effort=effort, codex_profile=codex_profile)

    def _resumable_routes(self) -> dict[str, AgentSelection] | None:
        if self.agent_routing is None and self._restored_routes is None:
            return None
        return {
            route: self._resumable_selection(self._agent_selection(phase, fallback=fallback))
            for route, (phase, fallback) in self._route_specs().items()
        }

    def _resume_configuration_document(self) -> dict[str, Any]:
        default = self._resumable_selection(self._agent_selection())
        routes = self._resumable_routes()
        return {
            # Single-session runs use version 2, so Specular releases without single-session
            # orchestration refuse to resume them instead of continuing them as phased.
            "version": 2 if self.orchestration == "single-session" else 1,
            "default": self._selection_document(default),
            "routes": (
                {name: self._selection_document(selection) for name, selection in routes.items()}
                if routes is not None
                else None
            ),
            "agent_config": str(self.agent_config_path) if self.agent_config_path is not None else None,
            "claude_alias": self.claude_alias,
            "policy_retries": self.policy_retries,
            "transient_resumes": self.transient_resumes,
            "max_parallel": self.max_parallel,
            "max_turns": self.max_turns,
            "confirm_legacy": self.confirm_legacy,
            "confirm_debate": self.confirm_debate,
            "max_repair_rounds": self.max_repair_rounds,
            "skip_reviews": self.skip_reviews,
            "targets": list(self.targets),
            "artifact": self.artifact,
            "findings_from": str(self.findings_from) if self.findings_from else None,
            "byom": str(self.byom_path) if self.byom_path is not None else None,
            "guidance": str(self.guidance_path) if self.guidance_path is not None else None,
            **({"ci_init": True} if self.ci_init else {}),
            **({"confirm_first": self.confirm_first} if self.confirm_first else {}),
            **({"reconfirm_all": True} if self.reconfirm_all else {}),
            **({"orchestration": self.orchestration} if self.orchestration == "single-session" else {}),
            # Prompt toggles change every prompt and confirmation-cache digest,
            # so a run keeps the values it was created with. Absent = off, which
            # is also how runs from before these features behave.
            **({"rules": True} if rules.enabled() else {}),
            **({"notes": True} if notes.enabled() else {}),
            # Single-session-only switches (the strict output contract, the
            # delegation guidance) have no effect on phased runs, so only
            # single-session runs record them.
            **(
                {key: True for key, _variable, enabled, _label in SINGLE_SESSION_TOGGLES if enabled()}
                if self.orchestration == "single-session"
                else {}
            ),
        }

    def _restore_prompt_toggles(self, raw: dict[str, Any], *, allow_overrides: bool) -> None:
        """Run child processes with the prompt and contract switches stored at creation."""
        for key, variable, module in (("rules", rules.RULES_ENV, rules), ("notes", notes.NOTES_ENV, notes)):
            stored = raw.get(key, False)
            if not isinstance(stored, bool):
                raise resumelib.ResumeError(f"invalid stored {key} setting")
            if allow_overrides:
                continue  # --fresh-context starts new conversations with the current setting
            current = module.enabled()
            if current != stored:
                os.environ[variable] = "on" if stored else "off"  # inherited by every child process
                self.resume_notices.append(
                    f"{variable}: this run was created with {key} {'on' if stored else 'off'}; "
                    f"keeping that instead of the current {'on' if current else 'off'} so resumed prompts match"
                )
        if self.orchestration != "single-session":
            return  # the single-session-only switches do not apply to phased runs
        for key, variable, enabled, label in SINGLE_SESSION_TOGGLES:
            stored = raw.get(key, False)
            if not isinstance(stored, bool):
                raise resumelib.ResumeError(f"invalid stored {key} setting")
            current = enabled()
            if not allow_overrides and current != stored:
                os.environ[variable] = "on" if stored else "off"
                self.resume_notices.append(
                    f"{variable}: this run was created with {label} {'on' if stored else 'off'}; "
                    f"keeping that instead of the current {'on' if current else 'off'} so its main session "
                    "keeps the same instructions"
                )

    def _restore_orchestration(self, raw: dict[str, Any]) -> None:
        # Runs created before single-session orchestration have no field: phased.
        stored = raw.get("orchestration", "phased")
        if stored not in ORCHESTRATION_MODES:
            raise resumelib.ResumeError("invalid stored orchestration mode")
        requested = self._orchestration_requested
        if requested is not None and requested != stored:
            raise resumelib.ResumeError(f"this run uses {stored} orchestration; start a new run to use {requested}")
        self.orchestration = stored
        if stored == "single-session":
            self._apply_single_session_prompt_defaults()

    def _restore_resume_configuration(self, raw: dict[str, Any], *, allow_overrides: bool = False) -> None:
        if raw.get("version") not in (1, 2):
            raise resumelib.ResumeError(
                "this run was created without manual conversation checkpoints; pass --fresh-context to continue"
            )
        if raw.get("version") == 2 and raw.get("orchestration") != "single-session":
            raise resumelib.ResumeError("invalid stored orchestration mode")
        self._restore_orchestration(raw)
        self._restore_prompt_toggles(raw, allow_overrides=allow_overrides)
        stored_ci_init = raw.get("ci_init", False)
        if not isinstance(stored_ci_init, bool):
            raise resumelib.ResumeError("invalid stored CI initialization mode")
        if self._ci_init_given and not stored_ci_init:
            raise resumelib.ResumeError("cannot enable --ci-init on an existing ordinary run; start a new run")
        self.ci_init = stored_ci_init
        stored_confirm_first = raw.get("confirm_first")
        if stored_confirm_first is not None and stored_confirm_first not in confirm_first.MODES:
            raise resumelib.ResumeError("invalid stored --confirm-first mode")
        if self._confirm_first_given and self.confirm_first != stored_confirm_first:
            raise resumelib.ResumeError("--confirm-first differs from this run; start a new run")
        self.confirm_first = stored_confirm_first
        self._apply_confirm_first()
        stored_reconfirm_all = raw.get("reconfirm_all", False)
        if not isinstance(stored_reconfirm_all, bool):
            raise resumelib.ResumeError("invalid stored reconfirm_all")
        # Confirming more is always safe, so the flag can be added to a run but not dropped from it.
        self.reconfirm_all = self.reconfirm_all or stored_reconfirm_all
        stored_findings = raw.get("findings_from")
        if stored_findings is not None and (
            not isinstance(stored_findings, str) or not Path(stored_findings).is_absolute()
        ):
            raise resumelib.ResumeError("invalid stored findings history")
        if self.findings_from is not None and str(self.findings_from) != stored_findings:
            raise resumelib.ResumeError("--findings-from differs from this run; start a new run")
        self.findings_from = Path(stored_findings) if stored_findings else None
        stored_default = self._selection_from_document(raw.get("default"), "resume default")
        raw_routes = raw.get("routes")
        stored_routes: dict[str, AgentSelection] | None = None
        if raw_routes is not None:
            if not isinstance(raw_routes, dict) or set(raw_routes) != set(self._route_specs()):
                raise resumelib.ResumeError("invalid stored agent routes")
            stored_routes = {
                name: self._selection_from_document(value, f"stored route {name}") for name, value in raw_routes.items()
            }

        selection_overridden = (
            self.agent_config_path is not None or self._agent_given or self._model_given or self._effort_given
        )
        if allow_overrides:
            if stored_routes is not None and not selection_overridden:
                self._restored_routes = stored_routes
                self._restored_default = stored_default
                stored_path = raw.get("agent_config")
                if isinstance(stored_path, str):
                    self.agent_config_path = Path(stored_path)
            elif self.agent_config_path is None:
                if not self._agent_given:
                    self.agent = stored_default.agent
                if not self._agent_given and not self._model_given:
                    self.model = stored_default.model
                if not self._agent_given and not self._effort_given:
                    self.effort = stored_default.effort
        elif stored_routes is None:
            if self.agent_config_path is not None:
                raise resumelib.ResumeError(
                    "this run did not use --agent-config; pass --fresh-context to change agent routing"
                )
            if self._agent_given and self.agent != stored_default.agent:
                raise resumelib.ResumeError(
                    f"this run uses agent {stored_default.agent}; pass --fresh-context to use {self.agent}"
                )
            if self._model_given and self.model != stored_default.model:
                raise resumelib.ResumeError(
                    f"this run uses model {stored_default.model!r}; pass --fresh-context to change it"
                )
            if self._effort_given and self.effort != stored_default.effort:
                raise resumelib.ResumeError(
                    f"this run uses effort {stored_default.effort!r}; pass --fresh-context to change it"
                )
            self.agent = stored_default.agent
            self.model = stored_default.model
            self.effort = stored_default.effort
        else:
            if self._agent_given or self._model_given or self._effort_given:
                raise resumelib.ResumeError("this run uses phase agent routing; pass --fresh-context to override it")
            if self.agent_config_path is not None:
                current_routes = self._resumable_routes()
                if current_routes != stored_routes:
                    raise resumelib.ResumeError(
                        "--agent-config differs from this run; pass --fresh-context to change it"
                    )
            else:
                self._restored_routes = stored_routes
                self._restored_default = stored_default
                stored_path = raw.get("agent_config")
                if isinstance(stored_path, str):
                    self.agent_config_path = Path(stored_path)

        alias = raw.get("claude_alias")
        if not isinstance(alias, str):
            raise resumelib.ResumeError("invalid stored claude alias")
        if self._claude_alias_given:
            if not allow_overrides and self.claude_alias != alias:
                raise resumelib.ResumeError(
                    f"this run uses Claude profile {alias!r}; pass --fresh-context to change it"
                )
        else:
            self.claude_alias = alias

        confirmation_mode_overridden = self._confirm_legacy_given or self._confirm_debate_given
        for field, given, attr in (
            ("policy_retries", self._policy_retries_given, "policy_retries"),
            ("transient_resumes", self._transient_resumes_given, "transient_resumes"),
        ):
            value = raw.get(field)
            if not isinstance(value, int) or isinstance(value, bool) or value < 0:
                raise resumelib.ResumeError(f"invalid stored {field}")
            if given:
                if not allow_overrides and getattr(self, attr) != value:
                    raise resumelib.ResumeError(
                        f"this run uses {field.replace('_', ' ')} {value}; pass --fresh-context to change it"
                    )
            else:
                setattr(self, attr, value)

        stored_repair_rounds = raw.get("max_repair_rounds")
        if not isinstance(stored_repair_rounds, str) or re.fullmatch(r"[0-9]+", stored_repair_rounds) is None:
            raise resumelib.ResumeError("invalid stored max_repair_rounds")
        if self._max_repair_rounds_given:
            if not allow_overrides and self.max_repair_rounds != stored_repair_rounds:
                raise resumelib.ResumeError(
                    f"this run uses max repair rounds {stored_repair_rounds}; pass --fresh-context to change it"
                )
        else:
            self.max_repair_rounds = stored_repair_rounds

        stored_skip_reviews = raw.get("skip_reviews")
        if not isinstance(stored_skip_reviews, bool):
            raise resumelib.ResumeError("invalid stored skip_reviews")
        if self._enable_reviews_given:
            if not allow_overrides and self.skip_reviews != stored_skip_reviews:
                raise resumelib.ResumeError("this run uses a different review mode; pass --fresh-context to change it")
        else:
            self.skip_reviews = stored_skip_reviews

        stored_max_parallel = raw.get("max_parallel")
        if stored_max_parallel is not None and not isinstance(stored_max_parallel, str):
            raise resumelib.ResumeError("invalid stored max_parallel")
        if self._max_parallel_given:
            if not allow_overrides and self.max_parallel != stored_max_parallel:
                raise resumelib.ResumeError(
                    f"this run uses max parallel {stored_max_parallel!r}; pass --fresh-context to change it"
                )
        else:
            self.max_parallel = stored_max_parallel

        stored_max_turns = raw.get("max_turns")
        if not isinstance(stored_max_turns, str):
            raise resumelib.ResumeError("invalid stored max_turns")
        if self._max_turns_given:
            if not allow_overrides and self.max_turns != stored_max_turns:
                raise resumelib.ResumeError(
                    f"this run uses max turns {stored_max_turns!r}; pass --fresh-context to change it"
                )
        else:
            self.max_turns = stored_max_turns

        for field, given, attr in (
            ("confirm_legacy", self._confirm_legacy_given, "confirm_legacy"),
            ("confirm_debate", self._confirm_debate_given, "confirm_debate"),
        ):
            value = raw.get(field)
            if not isinstance(value, bool):
                raise resumelib.ResumeError(f"invalid stored {field}")
            if given:
                if not allow_overrides and getattr(self, attr) != value:
                    raise resumelib.ResumeError(
                        f"this run uses {field.replace('_', ' ')}={value}; pass --fresh-context to change it"
                    )
            elif not (allow_overrides and confirmation_mode_overridden):
                setattr(self, attr, value)
        if self.confirm_legacy and self.confirm_debate:
            raise resumelib.ResumeError("invalid stored confirmation mode")

        stored_targets = raw.get("targets")
        if (
            not isinstance(stored_targets, list)
            or not stored_targets
            or not all(isinstance(target, str) for target in stored_targets)
        ):
            raise resumelib.ResumeError("invalid stored targets")
        if self._targets_given:
            if self.ci_init and self.targets != stored_targets:
                raise resumelib.ResumeError("CI initialization targets cannot change within a run; start a new run")
            if not allow_overrides and self.targets != stored_targets:
                raise resumelib.ResumeError("targets differ from this run; pass --fresh-context to change them")
        else:
            self.targets = list(stored_targets)
        if self.findings_from is not None and len(self.targets) != 1:
            raise resumelib.ResumeError("stored findings history requires exactly one target")

        stored_guidance = raw.get("guidance")
        if stored_guidance is not None and (
            not isinstance(stored_guidance, str) or not Path(stored_guidance).is_absolute()
        ):
            raise resumelib.ResumeError("invalid stored guidance path")
        if self._guidance_given:
            if stored_guidance is None or self.guidance_path != Path(stored_guidance):
                raise resumelib.ResumeError("--guidance path differs from this run; resume with the original path")
        elif stored_guidance is not None:
            self.guidance_path = Path(stored_guidance)
        if self.guidance_path is not None and len(self.targets) != 1:
            raise resumelib.ResumeError("stored guidance requires exactly one target")

        stored_byom = raw.get("byom")
        if stored_byom is not None and (not isinstance(stored_byom, str) or not Path(stored_byom).is_absolute()):
            raise resumelib.ResumeError("invalid stored BYOM path")
        if self._byom_given:
            if not allow_overrides and (
                stored_byom is None or self.byom_path is None or self.byom_path != Path(stored_byom)
            ):
                raise resumelib.ResumeError("--byom differs from this run; start a new run to use another input path")
        elif stored_byom is not None:
            try:
                self.byom_path = self._normalize_byom_path(stored_byom)
            except (OSError, RuntimeError, ValueError) as exc:
                raise resumelib.ResumeError(f"this run's BYOM input is unavailable: {stored_byom} ({exc})") from exc
        byom_error = self._byom_option_error()
        if byom_error is not None:
            raise resumelib.ResumeError(byom_error)
        if self.byom_path is not None:
            self.skip_analysis = True

        ci_error = self._ci_init_option_error()
        if ci_error is not None:
            raise resumelib.ResumeError(ci_error)
        confirm_first_error = self._confirm_first_option_error()
        if confirm_first_error is not None:
            raise resumelib.ResumeError(confirm_first_error)

        stored_artifact = raw.get("artifact")
        if not isinstance(stored_artifact, str):
            raise resumelib.ResumeError("invalid stored artifact")
        if self._artifact_given:
            if not allow_overrides and (
                not stored_artifact or Path(self.artifact).resolve() != Path(stored_artifact).resolve()
            ):
                raise resumelib.ResumeError(
                    "--artifact differs from this run; pass --fresh-context to use another source"
                )
        elif stored_artifact and not self.keep_original:
            artifact = _normalize_artifact_dir(stored_artifact)
            if artifact is None:
                raise resumelib.ResumeError(f"this run's artifact is unavailable: {stored_artifact}")
            self.artifact = artifact
            self._artifact_given = True
        if self.orchestration == "single-session":
            conflicts = self._single_session_conflicts()
            if conflicts:
                raise resumelib.ResumeError(
                    f"this run uses single-session orchestration, which does not support {'; '.join(conflicts)}"
                )

    def _resume_phase(self, active: list[dict[str, Any]]) -> str:
        phases = {str(entry.get("phase")) for entry in active}
        if self.orchestration == "single-session":
            from specular.single_session import resume_phase

            return resume_phase(phases)
        if len(phases) != 1:
            raise resumelib.ResumeError(
                "unfinished conversations span multiple phases; pass --fresh-context to start over"
            )
        return phases.pop()

    def _position_at_manual_resume_phase(self, active: list[dict[str, Any]] | None = None) -> None:
        phase = self._manual_resume_phase
        if phase is None:
            return
        if self.orchestration == "single-session":
            # The single-session controller positions each target from its own
            # durable lifecycle state, not from phase skip flags.
            return
        controlling_skip: tuple[str, str] | None = {
            "code_analysis": ("skip_analysis", "--skip-analysis"),
            "spec_generation": ("skip_specgen", "--skip-specgen"),
            "harness_generation": ("skip_harness", "--skip-harness"),
            "bug_confirmation": ("skip_confirmation", "--skip-confirmation"),
            "bug_classification": ("skip_classification", "--skip-classification"),
        }.get(phase)
        if phase == "spec_validation":
            prompt_names = {
                Path(str(entry.get("prompt_file"))).name
                for entry in active or []
                if isinstance(entry.get("prompt_file"), str)
            }
            if len(prompt_names) > 1:
                raise resumelib.ResumeError(
                    "unfinished validation conversations mix ordinary and repair inputs; "
                    "pass --fresh-context to start over"
                )
            repair = prompt_names == {".spec-repair-prompt.md"}
            conflicts = (
                (("skip_confirmation", "--skip-confirmation"), ("skip_repair_loop", "--skip-repair-loop"))
                if repair
                else (("skip_validation", "--skip-validate"),)
            )
            controlling_skip = next((item for item in conflicts if getattr(self, item[0])), None)
        if controlling_skip is not None and getattr(self, controlling_skip[0]):
            raise resumelib.ResumeError(f"cannot use {controlling_skip[1]} while resuming unfinished phase {phase!r}")
        preceding = {
            "code_analysis": (),
            "review:analysis": ("skip_analysis",),
            "spec_generation": ("skip_analysis",),
            "review:specgen": ("skip_analysis", "skip_specgen"),
            "harness_generation": ("skip_analysis", "skip_specgen"),
            "spec_validation": ("skip_analysis", "skip_specgen", "skip_harness"),
            "review:validation": ("skip_analysis", "skip_specgen", "skip_harness", "skip_validation"),
            "bug_confirmation": ("skip_analysis", "skip_specgen", "skip_harness", "skip_validation"),
            "bug_classification": (
                "skip_analysis",
                "skip_specgen",
                "skip_harness",
                "skip_validation",
                "skip_confirmation",
            ),
        }.get(phase)
        if preceding is None:
            raise resumelib.ResumeError(
                f"cannot position the pipeline at interrupted phase {phase!r}; pass --fresh-context to start over"
            )
        if phase == "bug_confirmation" and self._resuming_scenario_confirmation():
            preceding = ("skip_analysis",)
        for field in preceding:
            setattr(self, field, True)

    def _resuming_scenario_confirmation(self) -> bool:
        """An interrupted continue-mode confirmation before every target is sealed
        is the Scenario pass; the model phases still follow it."""
        if self.confirm_first != "continue" or self.run_dir is None:
            return False
        for name in self.extract_names():
            work = Path(self.get_work_dir(name))
            try:
                if not confirm_first.has_current_seal(work):
                    return True
            except (confirm_first.SealError, OSError) as exc:
                raise resumelib.ResumeError(f"{name}: {exc}") from exc
        return False

    def _acquire_run_lock(self) -> None:
        if self.run_dir is None or self._run_lock_fd is not None:
            return
        resumelib.ensure_storage(self.run_dir)
        lock_path = resumelib.resume_dir(self.run_dir) / "run.lock"
        flags = os.O_CREAT | os.O_RDWR | getattr(os, "O_NOFOLLOW", 0)
        try:
            fd = os.open(lock_path, flags, 0o600)
        except OSError as exc:
            raise resumelib.ResumeError(f"cannot open safe run lock {lock_path}: {exc}") from exc
        if not stat.S_ISREG(os.fstat(fd).st_mode):
            os.close(fd)
            raise resumelib.ResumeError(f"run lock is not a regular file: {lock_path}")
        os.set_inheritable(fd, False)
        try:
            fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError as exc:
            os.close(fd)
            raise resumelib.ResumeError(
                f"run {self.run_id} still has a live phase or agent; "
                "wait for it to finish or terminate it manually before attaching"
            ) from exc
        self._run_lock_fd = fd
        os.environ[resumelib.RUN_LOCK_FD_ENV] = str(fd)

    def _release_run_lock(self) -> None:
        if self._run_lock_fd is None:
            return
        fd = self._run_lock_fd
        if os.environ.get(resumelib.RUN_LOCK_FD_ENV) == str(fd):
            os.environ.pop(resumelib.RUN_LOCK_FD_ENV, None)
        with contextlib.suppress(OSError):
            # Do not explicitly unlock: phase/agent children inherit this open
            # file description, so the kernel releases the lease only after the
            # last live owner exits.
            os.close(fd)
        self._run_lock_fd = None

    def run_storage_root(self) -> Path:
        return SPECULAR_ROOT / "runs"

    def _ci_initialization_complete(self) -> bool:
        """Standalone initialization finishes with a valid verdict for this run."""
        work = Path(self.get_work_dir(self.extract_names()[0]))
        try:
            ci_verdict.read(work, self.run_id)
        except (OSError, ValueError, RuntimeError):
            return False
        return True

    def _can_resume_ci_post_confirmation(self) -> bool:
        if not self.ci_init or self.run_dir is None:
            return False
        names = self.extract_names()
        return (
            len(names) == 1
            and ci_init._regular_file(Path(self.get_work_dir(names[0])), "confirmed-bugs.md")
            and not self._ci_initialization_complete()
        )

    def finalize_ci_run(self, exit_code: int) -> tuple[str | None, int]:
        """Publish persistent CI state after output and log finalization."""
        if self.ci_init and not self.dry_run and exit_code == 0:
            verdict = ci_verdict.from_confirmation(Path(self.get_work_dir(self.extract_names()[0])), self.run_id)
            return f"CI verdict: {verdict}", ci_verdict.exit_code(verdict)
        return None, exit_code

    def resolve_run_dir(self, *, acquire_lock: bool = False) -> int | None:
        """Establish the per-run root. Returns an exit code for an invalid
        --run-id (pre-tee, like the option errors), None to proceed.

        Sources, in priority order: an explicit flag wins (--run-id attach,
        --isolate mint, --no-isolate legacy); then an ambient SPECULAR_RUN_DIR
        (scheduler, outer script) is honored as-is; otherwise the default
        mints a fresh isolated run under SPECULAR_ROOT/runs (the flip, step 7d
        — the $PWD-derived legacy layout now needs --no-isolate).
        """
        if not self.isolate:
            # explicit --no-isolate: guaranteed-legacy for the whole tree —
            # the phase children must not re-isolate off an ambient run dir
            os.environ.pop("SPECULAR_RUN_DIR", None)
            os.environ.pop(SNAPSHOT_MODE_ENV, None)
            # Legacy targets have different SPECULAR_WORK_DIR values. Give the
            # whole top-level invocation one absolute, unique resource scope so
            # concurrent TLCs across those targets still share one budget.
            scope_name = f".specular-tlc-scope-{os.getpid()}-{secrets.token_hex(8)}"
            self.tlc_scope = str((_logical_cwd() / scope_name).resolve())
            os.environ[SCOPE_ENV] = self.tlc_scope
            return None
        env_dir = os.environ.get("SPECULAR_RUN_DIR", "")
        attached_ambient = bool(env_dir) and not self._isolate_explicit
        if attached_ambient:
            self.run_dir = Path(env_dir)
            self.run_id = self.run_dir.name
        else:
            if self._run_id_given and not _valid_run_id(self.run_id):
                print(f"ERROR: invalid --run-id '{self.run_id}' (allowed: [A-Za-z0-9._-]+)", file=sys.stderr)
                return 1
            if not self._run_id_given:
                self.run_id = generate_run_id()
            self.run_dir = self.run_storage_root() / self.run_id

        run_preexisting = self.run_dir.exists()
        locked_here = False

        def fail(code: int = 1) -> int:
            if locked_here:
                self._release_run_lock()
            return code

        if run_preexisting:
            try:
                run_info = self.run_dir.lstat()
                if not stat.S_ISDIR(run_info.st_mode):
                    raise resumelib.ResumeError(f"run directory is not a real directory: {self.run_dir}")
            except (OSError, resumelib.ResumeError) as exc:
                print(f"ERROR: {exc}", file=sys.stderr)
                return 1
        if acquire_lock:
            try:
                self.run_dir.mkdir(parents=True, exist_ok=True)
                run_info = self.run_dir.lstat()
                if not stat.S_ISDIR(run_info.st_mode):
                    raise resumelib.ResumeError(f"run directory is not a real directory: {self.run_dir}")
                self._acquire_run_lock()
                locked_here = True
            except (OSError, resumelib.ResumeError) as exc:
                print(f"ERROR: {exc}", file=sys.stderr)
                return 1
        os.environ[resumelib.INVOCATION_ENV] = secrets.token_hex(16)
        os.environ.pop(resumelib.MANUAL_ENV, None)
        os.environ.pop(resumelib.FRESH_ENV, None)
        fallback_artifact = ""
        meta_file = self.run_dir / "run.json"
        metadata: dict[str, Any] | None = None
        if meta_file.is_file():
            with contextlib.suppress(OSError, UnicodeError, json.JSONDecodeError):
                meta = json.loads(meta_file.read_text())
                if isinstance(meta, dict):
                    metadata = meta
                    mode = meta.get("source_mode", "in-place")
                    if mode == "snapshot":
                        self.keep_original = True
                    elif mode == "in-place" and self._keep_original_given:
                        print(
                            "ERROR: --keep-original cannot be enabled when resuming an in-place run",
                            file=sys.stderr,
                        )
                        return fail()
                    stored_artifact = meta.get("artifact")
                    if isinstance(stored_artifact, str):
                        fallback_artifact = stored_artifact

        # Validate ambient reuse without enabling manual conversation resume.
        ambient_existing_run = attached_ambient and any(
            path.exists() or path.is_symlink() for path in (meta_file, resumelib.config_path(self.run_dir))
        )
        if ambient_existing_run:
            try:
                self._restore_resume_configuration(resumelib.load_configuration(self.run_dir))
            except resumelib.ResumeError as exc:
                print(f"ERROR: {exc}", file=sys.stderr)
                return fail()

        if self._run_id_given and run_preexisting:
            self._attached_existing_run = True
            try:
                if self._ci_init_given and (metadata is None or metadata.get("ci_init") is not True):
                    raise resumelib.ResumeError("cannot enable --ci-init on an existing ordinary run; start a new run")
                if self.fresh_context:
                    try:
                        stored_configuration = resumelib.load_configuration(self.run_dir)
                    except resumelib.ResumeError:
                        if metadata is not None and metadata.get("ci_init") is True:
                            raise resumelib.ResumeError(
                                "cannot restore CI initialization configuration; preserve this run and start a new run"
                            ) from None
                        # Runs created before checkpoints have no configuration to
                        # restore. The fresh invocation becomes their baseline.
                        pass
                    else:
                        self._restore_resume_configuration(stored_configuration, allow_overrides=True)
                        if metadata is not None and metadata.get("ci_init", False) != self.ci_init:
                            raise resumelib.ResumeError("CI initialization mode disagrees with run metadata")
                    self._invalidate_fresh_context_summaries()
                    resumelib.initialize_run(self.run_dir, reset=True)
                    os.environ[resumelib.FRESH_ENV] = "1"
                else:
                    resumelib.require_supported_run(self.run_dir)
                    if metadata is None:
                        raise resumelib.ResumeError(f"cannot read run metadata from {meta_file}")
                    self._restore_resume_configuration(resumelib.load_configuration(self.run_dir))
                    if metadata.get("ci_init", False) != self.ci_init:
                        raise resumelib.ResumeError("CI initialization mode disagrees with run metadata")
                    active = resumelib.active_entries(self.run_dir)
                    if not active and self.orchestration == "single-session":
                        from specular.single_session import has_unfinished_work

                        if not has_unfinished_work(self):
                            raise resumelib.ResumeError(
                                "this run has no unfinished agent conversation; pass --fresh-context to start over"
                            )
                        self._manual_resume_phase = "main"
                    elif not active:
                        if not self._can_resume_ci_post_confirmation():
                            if self.ci_init:
                                raise resumelib.ResumeError(
                                    "this CI initialization has no unfinished conversation or resumable "
                                    "post-confirmation work; omit --run-id to start a new run"
                                )
                            raise resumelib.ResumeError(
                                "this run has no unfinished agent conversation; pass --fresh-context to start over"
                            )
                        self._manual_resume_phase = "bug_confirmation"
                        self._position_at_manual_resume_phase()
                    else:
                        self._manual_resume_phase = self._resume_phase(active)
                        self._position_at_manual_resume_phase(active)
                    if not self.keep_original:
                        launch_cwds = {entry.get("cwd") for entry in active if entry.get("kind") in {"phase", "review"}}
                        if launch_cwds:
                            raw_launch_cwd = next(iter(launch_cwds))
                            if len(launch_cwds) != 1 or not isinstance(raw_launch_cwd, str):
                                raise resumelib.ResumeError(
                                    "unfinished conversations do not share one safe launch directory; "
                                    "pass --fresh-context to start over"
                                )
                            launch_cwd = Path(raw_launch_cwd)
                            try:
                                launch_info = launch_cwd.lstat()
                            except OSError as exc:
                                raise resumelib.ResumeError(
                                    f"recorded agent launch directory is unavailable: {launch_cwd}"
                                ) from exc
                            if not stat.S_ISDIR(launch_info.st_mode):
                                raise resumelib.ResumeError(
                                    f"recorded agent launch directory is not safe: {launch_cwd}"
                                )
                            self._manual_launch_cwd = launch_cwd
                    os.environ[resumelib.MANUAL_ENV] = "1"
            except resumelib.ResumeError as exc:
                print(f"ERROR: {exc}", file=sys.stderr)
                return fail()

        if self.guidance_path is not None and self.guidance_text is None:
            try:
                self.guidance_text = self.guidance_path.read_text(errors="replace")
            except OSError as exc:
                print(f"ERROR: cannot read guidance file '{self.guidance_path}': {exc}", file=sys.stderr)
                return fail()

        source_map = self.run_dir / SOURCE_MAP
        if source_map.exists() or source_map.is_symlink():
            try:
                snapshots = load_sources(self.run_dir)
            except SnapshotError as exc:
                print(f"ERROR: cannot restore private source: {exc}", file=sys.stderr)
                return fail()
            self.keep_original = True
            self._snapshot_sources = {name: item.original for name, item in snapshots.items()}
            self._snapshot_paths = [item.source for item in snapshots.values()]
            if self._artifact_given and any(
                source != Path(self.artifact).resolve() for source in self._snapshot_sources.values()
            ):
                print("ERROR: --artifact differs from this run's private source", file=sys.stderr)
                return fail()
        elif self.keep_original:
            try:
                self._snapshot_sources = self._resolve_snapshot_sources(fallback_artifact)
            except SnapshotError as exc:
                print(f"ERROR: cannot prepare private source: {exc}", file=sys.stderr)
                return fail()
        if self.keep_original:
            try:
                self._check_snapshot_overlap()
            except SnapshotError as exc:
                print(f"ERROR: {exc}", file=sys.stderr)
                return fail()

        self.run_dir.mkdir(parents=True, exist_ok=True)
        if not stat.S_ISDIR(self.run_dir.lstat().st_mode):
            print(f"ERROR: run directory is not a real directory: {self.run_dir}", file=sys.stderr)
            return fail()
        if not self._attached_existing_run:
            try:
                resumelib.initialize_run(self.run_dir)
            except resumelib.ResumeError as exc:
                print(f"ERROR: {exc}", file=sys.stderr)
                return fail()
        os.environ["SPECULAR_RUN_DIR"] = str(self.run_dir)  # phase subprocesses inherit
        if self.byom_path is not None:
            os.environ[BYOM_PATH_ENV] = str(self.byom_path)
        else:
            os.environ.pop(BYOM_PATH_ENV, None)
        if self.keep_original:
            os.environ[SNAPSHOT_MODE_ENV] = "1"
        else:
            os.environ.pop(SNAPSHOT_MODE_ENV, None)
        self.tlc_scope = str(self.run_dir.resolve())
        os.environ[SCOPE_ENV] = self.tlc_scope
        resource_rc = self._restore_run_resource_config()
        if resource_rc is not None:
            return fail(resource_rc)
        self._write_run_meta()
        if self.fresh_context or not (self._attached_existing_run or ambient_existing_run):
            try:
                resumelib.save_configuration(self.run_dir, self._resume_configuration_document())
            except resumelib.ResumeError as exc:
                print(f"ERROR: {exc}", file=sys.stderr)
                return fail()
        if not attached_ambient:
            # runs/latest -> <run-id>; symlink+rename so readers never see a gap
            with contextlib.suppress(OSError):
                tmp = self.run_dir.parent / f".latest.{self.run_id}.tmp"
                tmp.symlink_to(self.run_id)
                tmp.replace(self.run_dir.parent / "latest")
        return None

    def _restore_run_resource_config(self) -> int | None:
        """Create or restore the immutable, durable TLC policy for a run."""
        assert self.run_dir is not None
        policy_file = self.run_dir / RUN_POLICY_FILENAME
        meta_file = self.run_dir / "run.json"
        current_memory = self.tlc_memory_limit
        if current_memory is None:
            current_memory = os.environ.get(MEMORY_LIMIT_ENV) or None
        current_workers = self.tlc_worker_limit
        if current_workers is None:
            current_workers = os.environ.get(WORKER_LIMIT_ENV) or None

        source = policy_file
        policy: object
        publish_policy = not policy_file.exists()
        if not publish_policy:
            try:
                policy = json.loads(policy_file.read_text())
            except (OSError, json.JSONDecodeError) as exc:
                print(f"ERROR: cannot restore TLC resource config from {policy_file}: {exc}", file=sys.stderr)
                return 1
        else:
            stored_memory: object = current_memory or "auto"
            stored_workers: object = current_workers
            if meta_file.exists():
                try:
                    loaded_meta = json.loads(meta_file.read_text())
                    if not isinstance(loaded_meta, dict):
                        raise ValueError("expected an object")
                    candidate_memory = loaded_meta.get("tlc_memory_limit", stored_memory)
                    candidate_workers = loaded_meta.get("tlc_worker_limit", stored_workers)
                    if not isinstance(candidate_memory, str) or (
                        candidate_workers is not None and not isinstance(candidate_workers, str)
                    ):
                        raise ValueError("invalid TLC resource fields")
                    parse_memory_limit(candidate_memory)
                    if candidate_workers is not None:
                        parse_worker_limit(candidate_workers)
                    stored_memory = candidate_memory
                    stored_workers = candidate_workers
                except (OSError, json.JSONDecodeError, ValueError) as exc:
                    print(
                        f"WARNING: ignoring TLC resource fields in audit metadata {meta_file}: {exc}",
                        file=sys.stderr,
                    )
            policy = {
                "version": 1,
                "memory_limit": stored_memory,
                "worker_limit": stored_workers,
            }

        if not isinstance(policy, dict) or policy.get("version") != 1:
            print(f"ERROR: invalid TLC resource config in {source}", file=sys.stderr)
            return 1
        stored_memory = policy.get("memory_limit")
        stored_workers = policy.get("worker_limit")
        if not isinstance(stored_memory, str) or (stored_workers is not None and not isinstance(stored_workers, str)):
            print(f"ERROR: invalid TLC resource config in {source}", file=sys.stderr)
            return 1
        try:
            stored_memory_value = parse_memory_limit(stored_memory)
            stored_worker_value = parse_worker_limit(stored_workers) if stored_workers is not None else None
        except ValueError as exc:
            print(f"ERROR: invalid TLC resource config in {source}: {exc}", file=sys.stderr)
            return 1

        if current_memory is None:
            self.tlc_memory_limit = stored_memory
        elif parse_memory_limit(current_memory) != stored_memory_value:
            print(
                f"ERROR: this Specular run already uses TLC memory limit {stored_memory}; "
                "the limit cannot change when resuming",
                file=sys.stderr,
            )
            return 1
        if current_workers is None:
            self.tlc_worker_limit = stored_workers
        elif stored_worker_value is None or parse_worker_limit(current_workers) != stored_worker_value:
            label = "unbounded" if stored_workers is None else stored_workers
            print(
                f"ERROR: this Specular run already uses TLC worker limit {label}; the limit cannot change when resuming",
                file=sys.stderr,
            )
            return 1
        if publish_policy:
            try:
                self._atomic_publish_text_no_replace(policy_file, json.dumps(policy, indent=2) + "\n")
            except FileExistsError:
                # A simultaneous attach won creation. Reload its policy and
                # compare instead of overwriting the run-wide bound.
                return self._restore_run_resource_config()
            except OSError as exc:
                print(f"ERROR: cannot persist TLC resource config to {policy_file}: {exc}", file=sys.stderr)
                return 1
        return None

    def _write_run_meta(self) -> None:
        """run.json: enough to audit a run after the fact (what ran, with what
        argv, against which artifact revision). Attach never rewrites the
        original record, and metadata must never kill a run."""
        assert self.run_dir is not None
        meta_file = self.run_dir / "run.json"
        if meta_file.exists():
            return
        artifact_sha: str | None = None
        if self.artifact:
            artifact_sha = _git_source_commit(Path(self.artifact))
        default_selection = self._agent_selection()
        model, effort = self._resolved_run_tuning(default_selection)
        resume_configuration = self._resume_configuration_document()
        meta: dict[str, object] = {
            "run_id": self.run_id,
            "created": _date_iseconds(),
            "argv": self.argv,
            "targets": self.targets,
            "agent": default_selection.agent,
            "model": model,
            "effort": effort,
            **(
                {"codex_profile": default_selection.codex_profile}
                if default_selection.codex_profile is not None
                else {}
            ),
            "policy_retries": self.policy_retries,
            "transient_resumes": self.transient_resumes,
            "claude_alias": self.claude_alias,
            "artifact": self.artifact,
            "artifact_git_sha": artifact_sha,
            "byom": str(self.byom_path) if self.byom_path is not None else None,
            "guidance": str(self.guidance_path) if self.guidance_path is not None else None,
            "tlc_memory_limit": self.tlc_memory_limit or os.environ.get(MEMORY_LIMIT_ENV) or "auto",
            "tlc_worker_limit": self.tlc_worker_limit or os.environ.get(WORKER_LIMIT_ENV) or None,
            "resume_configuration": resume_configuration,
            **({"ci_init": True} if self.ci_init else {}),
            **({"confirm_first": self.confirm_first} if self.confirm_first else {}),
            **({"orchestration": self.orchestration} if self.orchestration == "single-session" else {}),
        }
        if self.agent_routing is not None:
            assert self.agent_config_path is not None
            routes: dict[str, dict[str, str | None]] = {}
            for route_name, selection in self._route_selections().items():
                routes[route_name] = {
                    "agent": selection.agent,
                    "model": selection.model,
                    "effort": selection.effort,
                }
                if selection.codex_profile is not None:
                    routes[route_name]["codex_profile"] = selection.codex_profile
            meta["agent_config"] = str(self.agent_config_path)
            meta["agent_config_sha256"] = self.agent_routing.source_sha256
            meta["agent_routes"] = routes
        if self.keep_original:
            meta["source_mode"] = "snapshot"
        with contextlib.suppress(OSError):
            meta_file.write_text(json.dumps(meta, indent=2) + "\n")

    def _agent_selection(self, phase: str | None = None, *, fallback: str | None = None) -> AgentSelection:
        if self._restored_routes is not None:
            if phase is None:
                assert self._restored_default is not None
                return self._restored_default
            route = phase
            if phase == "review" and fallback is not None:
                route = next(key for key, spec in self._route_specs().items() if spec == (phase, fallback))
            return self._restored_routes[route]
        if self.agent_routing is None:
            return AgentSelection(agent=self.agent, model=self.model, effort=self.effort)
        if phase is None:
            return self.agent_routing.default
        if phase == "main":
            try:
                return self.agent_routing.main_selection()
            except AgentConfigError as exc:
                raise resumelib.ResumeError(str(exc)) from exc
        return self.agent_routing.resolve(phase, fallback=fallback)

    def _resolved_run_tuning(self, selection: AgentSelection | None = None) -> tuple[str | None, str | None]:
        """Return model/effort values that are knowable at run creation.

        Pipeline flags win even when explicitly empty. An empty flag resets the
        adapter to its own configuration, whose resulting value is unknown here
        and therefore recorded as null. Otherwise mirror the phase and adapter
        environment fallbacks; never guess values selected by CLI config files.
        """
        selected = selection or self._agent_selection()
        if selected.model is not None:
            model = selected.model or None
        else:
            model = os.environ.get("SPECULAR_MODEL") or None
            if model is None:
                adapter_model_env = {
                    "agy": "AGY_MODEL",
                    "claude-code": "CLAUDE_MODEL",
                    "codex": "CODEX_MODEL",
                    "copilot-cli": "COPILOT_MODEL",
                    "cursor-cli": "CURSOR_MODEL",
                    "opencode": "OPENCODE_MODEL",
                    "pi": "PI_MODEL",
                }.get(selected.agent)
                if adapter_model_env is not None:
                    model = os.environ.get(adapter_model_env) or None

        if selected.effort is not None:
            effort = selected.effort or None
        else:
            effort = os.environ.get("SPECULAR_EFFORT") or None
            if effort is None:
                if selected.agent == "claude-code":
                    # Phase launchers explicitly pass max, overriding any
                    # ambient CLAUDE_EFFORT value.
                    effort = "max"
                else:
                    effort_env = {
                        "agy": "AGY_EFFORT",
                        "codex": "CODEX_EFFORT",
                        "cursor-cli": "CURSOR_EFFORT",
                        "opencode": "OPENCODE_EFFORT",
                        "pi": "PI_EFFORT",
                    }.get(selected.agent)
                    if effort_env is not None:
                        effort = os.environ.get(effort_env) or None

        # The Claude adapter omits --effort for this explicit reset sentinel.
        if selected.agent == "claude-code" and effort == "default":
            effort = None
        return model, effort

    # ── utilities ──
    def extract_names(self) -> list[str]:
        """First '|' field of each target, trimmed — one name per target. Wart
        fix (step 7): the bash flattened the list through `echo ${names[@]}` +
        `read -ra`, so a name with internal whitespace silently split into
        several phantom targets; a whitespace-only name still contributes
        nothing (the bash word-split dropped those too)."""
        names: list[str] = []
        for target in self.targets:
            # bash `IFS='|' read -r name _ _ _ <<< "$target"` reads only the
            # first line, so a newline terminates the name before the '|' split.
            first_line = target.split("\n", 1)[0]
            name = first_line.split("|", 1)[0].strip()
            if name:
                names.append(name)
        return names

    def _configured_agents(self) -> set[str]:
        agents = {self.agent}
        if self._restored_routes is not None:
            agents = {selection.agent for selection in self._restored_routes.values()}
        elif self.agent_routing is not None:
            agents = {selection.agent for selection in self.agent_routing.profiles.values()}
        return agents

    def validate_agent_adapter(self) -> None:
        for agent in sorted(self._configured_agents()):
            adapter = LAUNCH_DIR / "adapters" / f"{agent}.sh"
            if not adapter.is_file():
                print(
                    f"ERROR: Unknown agent '{agent}' — adapter not found at {adapter}",
                    file=sys.stderr,
                )
                raise SystemExit(1)
        warn_unsandboxed_agents(self._configured_agents())

    def get_work_dir(self, name: str) -> str:
        """Legacy: $PWD is evaluated at call time — after the single-target cd.
        Isolated: uniform batch-style layout under the run root (mirrors
        Workspace.work_dir; the isolation tests pin both against drift)."""
        if self.run_dir:
            return f"{self.run_dir}/{name}/.specular-output"
        if len(self.targets) == 1:
            return f"{_logical_cwd()}/.specular-output"
        return f"{_logical_cwd()}/{name}/.specular-output"

    def stage_guidance(self, names: list[str]) -> None:
        """Publish the guidance text read for this invocation to phase inputs."""
        if self.guidance_text is None and not self.ci_init:
            return
        if len(self.targets) != 1 or len(names) != 1:
            raise SystemExit("ERROR: --guidance supports exactly one target per run")
        name = names[0]
        if not is_safe_target_name(name):
            raise SystemExit(f"ERROR: unsafe target name for --guidance: {name!r}")
        work_dir = Path(self.get_work_dir(name))
        text = self.guidance_text
        if self.ci_init:
            assert self.run_dir is not None
            work_dir = ci_init.prepare_output_directory(self.run_dir, name)
            if text is None:
                # Preserve the original compatibility input, not the composed
                # .prompt-extra.md left by a previous invocation.
                fallback = work_dir / ".prompt-extra.md"
                if not fallback.is_file():
                    fallback = SPECULAR_ROOT / "case-studies" / name / ".prompt-extra.md"
                text = ci_init.fallback_guidance(self.run_dir, fallback)
            text, self._ci_init_inputs = ci_init.stage_inputs(self.run_dir, text)
            log(f"CI initialization guidance: {self._ci_init_inputs / 'effective-guidance.md'}")
        assert text is not None
        self._atomic_replace_text(work_dir / ".prompt-extra.md", text)
        if self.run_dir is not None:
            # Phase launchers freeze this file within an invocation. Replace it
            # on resume so every phase started now sees the same current text.
            self._atomic_replace_text(work_dir / ".prompt-extra.initial.md", text)

    def _ci_source_state(self, name: str) -> dict[str, Any]:
        workspace = Workspace(self.targets, artifact=self.artifact, run_dir=self.run_dir)
        source = self.run_dir / name / "source" if self.keep_original and self.run_dir else None
        if source is None:
            repo = workspace.find_repo_dir(name)
            source = Path(repo) if repo else None
        commit = _git_source_commit(source) if source is not None else None
        dirty: bool | None = None
        if source is not None and commit is not None:
            result = subprocess.run(
                [
                    "git",
                    "-C",
                    str(source),
                    "-c",
                    "core.fsmonitor=false",
                    "status",
                    "--porcelain",
                    "--untracked-files=normal",
                ],
                env=clean_git_environment(),
                capture_output=True,
                text=True,
            )
            if result.returncode == 0:
                dirty = bool(result.stdout)
        original = self._snapshot_sources.get(name) if self.keep_original else source
        return {
            "path": str(source) if source is not None else None,
            "commit": commit,
            "dirty": dirty,
            "source_mode": "snapshot" if self.keep_original else "in-place",
            "original_path": str(original) if original is not None else None,
            "original_commit": _git_source_commit(original) if original is not None else None,
        }

    def finalize_ci_initialization(self, exit_code: int) -> Path | None:
        if not self.ci_init or self.dry_run or self.run_dir is None or self._ci_init_inputs is None:
            return None
        names = self.extract_names()
        if len(names) != 1 or not is_safe_target_name(names[0]):
            raise ci_init.CIInitError("cannot register CI baseline for an invalid target")
        name = names[0]
        return ci_init.register_baseline(
            self.run_dir,
            Path(self.get_work_dir(name)),
            target=name,
            invocation=os.environ.get(resumelib.INVOCATION_ENV, ""),
            inputs_dir=self._ci_init_inputs,
            source={"before": self._ci_init_source_before, "after": self._ci_source_state(name)},
            pipeline_exit_code=exit_code,
        )

    def _invalidate_fresh_context_summaries(self) -> None:
        assert self.run_dir is not None
        for name in dict.fromkeys(self.extract_names()):
            if not is_safe_target_name(name):
                raise resumelib.ResumeError(f"cannot invalidate summary for unsafe target name {name!r}")
            try:
                invalidate_summary(Path(self.get_work_dir(name)), self.run_dir)
            except (OSError, UnicodeError, ValueError) as exc:
                raise resumelib.ResumeError(f"cannot invalidate summary for {name}: {exc}") from exc

    @staticmethod
    def _descriptor_name(target: str) -> str:
        first_line = target.split("\n", 1)[0]
        return first_line.split("|", 1)[0].strip()

    def _index_names(self) -> list[str]:
        """Original run targets first, so a partial resume cannot erase rows."""
        descriptors: list[str] = []
        if self.run_dir is not None:
            metadata = self.run_dir / "run.json"
            with contextlib.suppress(OSError, UnicodeError, json.JSONDecodeError):
                document = json.loads(metadata.read_text())
                stored = document.get("targets") if isinstance(document, dict) else None
                if isinstance(stored, list):
                    descriptors.extend(target for target in stored if isinstance(target, str))
        descriptors.extend(self.targets)
        names = [self._descriptor_name(target) for target in descriptors]
        return list(dict.fromkeys(name for name in names if name))

    def _index_targets(self) -> list[TargetOutput]:
        targets: list[TargetOutput] = []
        output_root = self.run_dir if self.run_dir is not None else _logical_cwd()
        for name in self._index_names():
            if not is_safe_target_name(name):
                log(f"WARNING: cannot update output index for unsafe target name {name!r}")
                continue
            targets.append(TargetOutput(name, Path(self.get_work_dir(name)), output_root))
        return targets

    def _refresh_target_indexes(self) -> tuple[list[TargetOutput], set[Path]]:
        """Refresh target navigation and report indexes published by this call."""
        if self.dry_run:
            return [], set()
        try:
            targets = self._index_targets()
        except Exception as exc:
            log(f"WARNING: cannot resolve output indexes: {exc}")
            return [], set()
        published: set[Path] = set()
        for target in targets:
            try:
                write_target_index(
                    target.name,
                    target.work_dir,
                    output_root=target.output_root,
                    pipeline_log=self.pipeline_log_path,
                )
                published.add(target.work_dir / INDEX_FILENAME)
            except Exception as exc:
                log(f"WARNING: cannot update output index for {target.name}: {exc}")
        return targets, published

    def refresh_target_indexes(self) -> list[TargetOutput]:
        """Best-effort target navigation refresh; never changes pipeline status."""
        targets, _ = self._refresh_target_indexes()
        return targets

    def refresh_output_indexes(self) -> Path | None:
        """Refresh output navigation and return the primary index published now."""
        targets, published = self._refresh_target_indexes()
        if not targets or self.pipeline_log_path is None:
            return None
        if self.run_dir is not None:
            run_root = self.run_dir
        elif len(targets) > 1:
            # Legacy multi-target has a distinct launch-level output directory.
            # Legacy single-target collapses run and target index to one path, so
            # only the detailed target index is generated.
            run_root = self.pipeline_log_path.parent
        else:
            index = targets[0].work_dir / INDEX_FILENAME
            return index if index in published else None
        try:
            write_run_index(
                run_root,
                targets,
                summary=run_root / "pipeline-summary.md",
                pipeline_log=self.pipeline_log_path,
            )
        except Exception as exc:
            log(f"WARNING: cannot update run index: {exc}")
            return None
        return run_root / INDEX_FILENAME

    def initialize_resource_summaries(self, names: list[str]) -> None:
        """Create the per-target resource summaries without affecting the run."""
        if self.dry_run:
            return
        targets = {name: Path(self.get_work_dir(name)) for name in dict.fromkeys(names) if is_safe_target_name(name)}
        if not targets:
            return
        memory_limit = self.tlc_memory_limit or os.environ.get(MEMORY_LIMIT_ENV) or "auto (80% available)"
        worker_limit = self.tlc_worker_limit or os.environ.get(WORKER_LIMIT_ENV) or "unbounded (report only)"
        try:
            participants = tuple(self.extract_names())
            tracker = ResourceSummaryTracker(
                targets,
                output_root=self.run_dir if self.run_dir is not None else Path(_logical_cwd()),
                maximum_parallelism=self._max_parallel_summary(),
                tlc_memory_limit=memory_limit,
                tlc_worker_limit=worker_limit,
                run_details={name: self._summary_run_details(name) for name in targets},
                validation_limits=self._summary_validation_limits(),
                findings_summary_enabled=self._summary_findings_enabled(),
            )
            restarted = participants if self.fresh_context else ()
            tracker.initialize(resume=self.run_dir is not None, restart_names=restarted)
        except Exception as exc:
            log(f"WARNING: cannot initialize resource summaries: {exc}")
            return
        self.resource_summary = tracker

    def _summary_run_metadata(self) -> dict[str, Any]:
        if self.run_dir is None:
            return {}
        metadata_path = self.run_dir / "run.json"
        try:
            metadata = json.loads(metadata_path.read_text())
        except (OSError, UnicodeError, json.JSONDecodeError):
            return {}
        return metadata if isinstance(metadata, dict) else {}

    @staticmethod
    def _summary_config_value(values: list[str | None]) -> str | None:
        distinct = set(values)
        if not distinct:
            return None
        if len(distinct) == 1:
            return next(iter(distinct))
        return "Varies by task"

    def _summary_attempt_source_commit(self, name: str) -> str | None:
        source: Path | None = None
        if self.keep_original and self.run_dir is not None:
            private_source = self.run_dir / name / "source"
            try:
                metadata = private_source.lstat()
            except OSError:
                metadata = None
            if metadata is not None and stat.S_ISDIR(metadata.st_mode) and not stat.S_ISLNK(metadata.st_mode):
                source = private_source
            else:
                source = self._snapshot_sources.get(name)
        else:
            workspace = Workspace(self.targets, artifact=self.artifact, run_dir=self.run_dir)
            repo = workspace.find_repo_dir(name)
            if repo:
                source = Path(repo)
        return _git_source_commit(source) if source is not None else None

    def _summary_run_details(self, name: str) -> RunDetails:
        metadata = self._summary_run_metadata()
        source_commit = metadata.get("artifact_git_sha")
        if not isinstance(source_commit, str) or not source_commit:
            source_commit = None

        if self.agent_routing is None and self._restored_routes is None:
            selection = self._agent_selection()
            model, effort = self._resolved_run_tuning(selection)
            agent = selection.agent or None
        else:
            selections = [
                self._agent_selection(phase, fallback=fallback) for phase, fallback in self._route_specs().values()
            ]
            tunings = [self._resolved_run_tuning(selection) for selection in selections]
            agent = self._summary_config_value([selection.agent or None for selection in selections])
            model = self._summary_config_value([tuning[0] for tuning in tunings])
            effort = self._summary_config_value([tuning[1] for tuning in tunings])
        return RunDetails(
            original_source_commit=source_commit,
            attempt_source_commit=self._summary_attempt_source_commit(name),
            agent=agent,
            model=model,
            reasoning_effort=effort,
        )

    def _summary_findings_enabled(self) -> bool:
        return not self.skip_classification

    def _summary_validation_limits(self) -> tuple[str, ...]:
        descriptions: tuple[tuple[str, str], ...] = (
            ("analysis", "Source analysis was skipped."),
            ("specgen", "Formal model generation was skipped."),
            ("harness", "Execution trace collection was skipped."),
            ("validation", "Trace validation and model checking were skipped."),
            ("confirmation", "Candidate confirmation was skipped."),
            ("classification", CLASSIFICATION_SKIPPED_LIMIT),
            ("repair", "Automated repair follow-up was skipped."),
        )
        if self.confirm_first == "only":
            # The model phases are absent by design, not skipped.
            descriptions = tuple(
                (key, text) for key, text in descriptions if key not in {"specgen", "harness", "validation", "repair"}
            )
        if self._attached_existing_run and not self.fresh_context:
            limits = ["Stage coverage details are unavailable because this run resumed after an interruption."]
        else:
            skipped = self._current_summary_skips()
            limits = [description for key, description in descriptions if skipped[key]]
        if self.confirm_first == "only":
            limits.insert(
                0,
                "Formal modeling was not part of this run (--confirm-first=only): "
                "candidates come from the Phase 1 Scenarios.",
            )
        if self.skip_reviews:
            limits.append("Independent reviews were not run.")
        return tuple(limits)

    def _current_summary_skips(self) -> dict[str, bool]:
        return {
            "analysis": self.skip_analysis,
            "specgen": self.skip_specgen,
            "harness": self.skip_harness,
            "validation": self.skip_validation,
            "confirmation": self.skip_confirmation,
            "classification": self.skip_classification,
            "repair": self.skip_repair_loop,
        }

    def add_resource_validation_limits(self, name: str, limits: list[str]) -> None:
        """Best-effort: add target-specific validation limits to its summary."""
        if self.resource_summary is None or not limits:
            return
        try:
            self.resource_summary.add_validation_limits(name, limits)
        except Exception as exc:
            log(f"WARNING: cannot record validation limits for {name}: {exc}")

    def _complete_resource_summaries(self, names: list[str]) -> None:
        if self.resource_summary is None:
            return
        try:
            self.resource_summary.complete_run(names)
        except Exception as exc:
            log(f"WARNING: cannot finalize resource summaries: {exc}")

    def _capture_resource_invocation(
        self,
        phase: str,
        names: list[str],
        invocation_id: str,
    ) -> None:
        tracker = self.resource_summary
        if tracker is None:
            return
        try:
            tracker.capture_invocation(phase, names, invocation_id)
        except Exception as exc:
            log(f"WARNING: cannot update {phase} launcher accounting: {exc}")

    def refresh_resource_summaries(self) -> None:
        """Best-effort refresh used by the outer failure-cleanup path."""
        if self.resource_summary is None:
            return
        try:
            self.resource_summary.refresh()
        except Exception as exc:
            log(f"WARNING: cannot refresh resource summaries: {exc}")

    @contextlib.contextmanager
    def resource_phase(self, phase: str, names: list[str]) -> Iterator[None]:
        """Bind launcher-level target accounting to one user-visible phase."""
        previous_phase = self._resource_phase_key
        self._resource_phase_key = phase
        try:
            yield
        finally:
            self._resource_phase_key = previous_phase

    def prepare_source_snapshots(self, names: list[str]) -> None:
        if not self.keep_original:
            return
        if self.run_dir is None:
            raise SnapshotError("--keep-original requires an isolated run")
        if set(self._snapshot_sources) != set(names):
            raise SnapshotError("private source targets do not match this invocation")
        validate_snapshot_destinations(self.run_dir, tuple(self._snapshot_sources))
        if self.dry_run:
            log("[DRY RUN] would create a full private source copy")
            return
        snapshots = prepare_sources(self.run_dir, self._snapshot_sources)
        self._snapshot_paths = [snapshots[name].source for name in names]
        existing = [path for path in os.environ.get("SPECULAR_SANDBOX_EXTRA_WRITE", "").split(os.pathsep) if path]
        os.environ["SPECULAR_SANDBOX_EXTRA_WRITE"] = os.pathsep.join(
            dict.fromkeys([*existing, *(str(path) for path in self._snapshot_paths)])
        )
        for name in names:
            log(f"Private source for {name}: {snapshots[name].source}")

    def prepare_persistent_findings(self, names: list[str]) -> None:
        if self.dry_run:
            return
        from specular import persistent_findings

        if not self._findings_run_id:
            self._findings_run_id = self.run_id or generate_run_id()
        ws = Workspace(self.targets, artifact=self.artifact, run_dir=self.run_dir)
        for name in names:
            work = Path(self.get_work_dir(name)).absolute()
            fresh_context = self.fresh_context and name not in self._findings_fresh_targets
            if self.findings_from is not None and not (work / persistent_findings.INDEX).exists():
                persistent_findings.import_history(work, self.findings_from)
            if (work / persistent_findings.CONTEXT).exists():
                _, run_id, _ = persistent_findings.context(work)
                if run_id == self._findings_run_id and not fresh_context:
                    continue
            source = ws.find_repo_dir(name)
            if source:
                persistent_findings.configure(
                    work,
                    Path(source),
                    self._findings_run_id,
                    self.findings_from,
                    fresh_context=fresh_context,
                )
                if fresh_context:
                    self._findings_fresh_targets.add(name)

    def persist_findings(self, names: list[str]) -> None:
        if self.dry_run:
            return
        from specular import persistent_findings

        for name in names:
            work = Path(self.get_work_dir(name)).absolute()
            if (work / persistent_findings.CONTEXT).exists():
                persistent_findings.finalize_confirmation(work)

    def finalize_source_snapshots(self) -> None:
        if not self.keep_original or self.dry_run or not self._snapshot_paths:
            return
        assert self.run_dir is not None
        for name, changed in capture_changes(self.run_dir).items():
            patch = self.run_dir / name / "changes.patch"
            label = "changes captured" if changed else "no changes"
            log(f"Source diff for {name}: {patch} ({label})")

    def wait_for_quota(self, *, reactive: bool = False, agent: str = "claude-code", model: str | None = None) -> None:
        wait_for_quota(
            usage_script=USAGE_SCRIPT,
            q5=self.quota_5h,
            q7=self.quota_7d,
            max_waits=self.quota_max_waits,
            claude_alias=self.claude_alias,
            reactive=reactive,
            agent=agent,
            model=model,
        )

    def wait_for_phase_quota(self, phase: str, *, fallback: str | None = None) -> None:
        """Wait for the quota of the agent the phase runs, when it has a check."""
        selection = self._agent_selection(phase, fallback=fallback)
        if _quota.check_for_agent(selection.agent) is not None:
            model, _effort = self._resolved_run_tuning(selection)
            self.wait_for_quota(agent=selection.agent, model=model)

    # ── repair-loop helpers ──
    def repair_dir(self, name: str) -> str:
        return f"{self.get_work_dir(name)}/spec/repair-requests"

    def _rr_files(self, name: str) -> list[Path]:
        d = Path(self.repair_dir(name))
        if not d.is_dir():
            return []
        # bash `for f in "$d"/RR-*.md` — pathname expansion orders by LC_COLLATE
        return sorted(d.glob("RR-*.md"), key=lambda p: locale.strxfrm(p.name))

    def _deferred_rr_files(self, name: str) -> list[Path]:
        d = Path(self.repair_dir(name)) / "deferred"
        if not d.is_dir():
            return []
        return sorted(d.glob("RR-*.md"), key=lambda p: locale.strxfrm(p.name))

    def has_any_request(self) -> bool:
        return any(self._rr_files(n) for n in self.extract_names())

    def has_open_repair_requests(self) -> bool:
        """True if any repair request in the active queue still needs repair
        (status != CONSUMED). Requests already filed under deferred/ are excluded
        — the RR-*.md glob is not recursive. The loop runs until none remain, or
        the global round cap is hit (after which the orchestrator defers them)."""
        for n in self.extract_names():
            for f in self._rr_files(n):
                if rr_status(f) != "CONSUMED":
                    return True
        return False

    def names_with_open_repair_requests(self) -> list[str]:
        """Targets whose active queue contains a non-terminal request."""
        return [n for n in self.extract_names() if any(rr_status(f) != "CONSUMED" for f in self._rr_files(n))]

    def repair_state_sig(self) -> str:
        """Stable signature of every request's (id, status, round). A round that
        leaves this unchanged made no progress — stop, rather than spin (covers
        --dry-run and a misbehaving agent that never transitions a request)."""
        lines = []
        for n in self.extract_names():
            for f in self._rr_files(n):
                lines.append(f"{f.name}:{rr_status(f)}:{rr_field(f, 'round')}")
        return "\n".join(lines)

    def reset_stale_in_repair(self, name: str | None = None) -> None:
        """Crash recovery: a request stuck IN_REPAIR means its repair phase died
        mid-turn. Reset to OPEN so the next round retries it."""
        if self.dry_run:
            return
        names = [name] if name is not None else self.extract_names()
        for n in names:
            for f in self._rr_files(n):
                if rr_status(f) == "IN_REPAIR":
                    text = f.read_text(errors="replace")
                    if not self._repair_request_is_executable(text, f.stem):
                        log(
                            f"ERROR: stale {f.name} is malformed and has no durable Phase 3 snapshot; "
                            "refusing to reset it to OPEN."
                        )
                        raise SystemExit(1)
                    recovered = self._repair_request_text_with_status(
                        text,
                        "OPEN",
                        "reset (orchestrator): repair phase did not complete; retrying",
                    )
                    self._atomic_replace_text(f, recovered)
                    log(f"  reset {f.name} IN_REPAIR -> OPEN (crash recovery)")

    def snapshot_open_repair_requests(self, name: str | None = None) -> dict[Path, str]:
        """Capture the exact requests a repair Phase 3 is responsible for.

        A failing agent may update a request to CONSUMED before its process
        exits non-zero. The snapshot lets recovery recreate a deleted/corrupt
        request, while a surviving request keeps the failed attempt's history.
        """
        names = [name] if name is not None else self.extract_names()
        return {f: f.read_text() for n in names for f in self._rr_files(n) if rr_status(f) == "OPEN"}

    def repair_phase3_snapshot_path(self, name: str) -> Path:
        return Path(self.get_work_dir(name)) / "spec" / ".repair-phase3-snapshot.json"

    def repair_phase3_commit_path(self, name: str) -> Path:
        return Path(self.get_work_dir(name)) / "spec" / ".repair-phase3-commit.json"

    def persist_open_repair_snapshot(self, name: str, snapshot: dict[Path, str], round_: int) -> None:
        """Durably publish the OPEN inputs before a repair subprocess starts.

        The unique commit token is copied into a separate commit-proof marker
        only after the repair launcher returns success. Recovery can therefore
        distinguish a completed Phase 3 whose snapshot cleanup was interrupted
        from an attempt killed after merely writing CONSUMED into its requests,
        without depending on Phase-4 cache invalidation.
        """
        if self.dry_run:
            return
        rr_dir = Path(self.repair_dir(name))
        requests: dict[str, str] = {}
        for path, text in snapshot.items():
            if path.parent != rr_dir or re.fullmatch(r"RR-\d+\.md", path.name) is None:
                raise RuntimeError(f"invalid repair snapshot path for {name}: {path}")
            if (
                not self._repair_request_is_executable(text, path.stem)
                or self._repair_request_field(text, "status") != "OPEN"
            ):
                raise RuntimeError(f"refusing to snapshot malformed/non-OPEN repair request: {path}")
            requests[path.name] = text
        if not requests:
            raise RuntimeError(f"refusing to publish an empty repair snapshot for {name}")
        marker = self.repair_phase3_snapshot_path(name)
        payload = (
            json.dumps(
                {
                    "version": 2,
                    "round": round_,
                    "commit_token": secrets.token_hex(16),
                    "requests": requests,
                },
                ensure_ascii=False,
                sort_keys=True,
            )
            + "\n"
        )
        try:
            self._publish_deferred_no_replace(marker, payload)
        except FileExistsError:
            log(f"ERROR: durable Phase 3 snapshot already exists for {name}: {marker}")
            raise SystemExit(1) from None

    def load_open_repair_snapshot(self, name: str) -> tuple[dict[Path, str], int, str | None] | None:
        marker = self.repair_phase3_snapshot_path(name)
        if not marker.is_file():
            return None
        try:
            doc = json.loads(marker.read_text())
            version = doc.get("version") if isinstance(doc, dict) else None
            round_ = doc.get("round") if isinstance(doc, dict) else None
            requests = doc.get("requests") if isinstance(doc, dict) else None
            commit_token = doc.get("commit_token") if isinstance(doc, dict) else None
            if version not in {1, 2} or not isinstance(round_, int) or isinstance(round_, bool) or round_ < 1:
                raise ValueError("invalid version/round")
            if version == 1:
                # Version 1 had no attempt identity, so an old generation
                # marker cannot prove that this exact snapshot committed.
                commit_token = None
            elif not isinstance(commit_token, str) or re.fullmatch(r"[0-9a-f]{32}", commit_token) is None:
                raise ValueError("invalid commit token")
            if not isinstance(requests, dict) or not requests:
                raise ValueError("requests must be a non-empty object")
            snapshot: dict[Path, str] = {}
            rr_dir = Path(self.repair_dir(name))
            for filename, text in requests.items():
                if not isinstance(filename, str) or re.fullmatch(r"RR-\d+\.md", filename) is None:
                    raise ValueError(f"unsafe request filename {filename!r}")
                if not isinstance(text, str) or not self._repair_request_is_executable(text, Path(filename).stem):
                    raise ValueError(f"malformed request snapshot {filename}")
                if self._repair_request_field(text, "status") != "OPEN":
                    raise ValueError(f"snapshot request {filename} is not OPEN")
                snapshot[rr_dir / filename] = text
        except (OSError, ValueError, json.JSONDecodeError) as exc:
            log(f"ERROR: invalid durable Phase 3 snapshot for {name}: {marker} ({exc})")
            raise SystemExit(1) from exc
        return snapshot, round_, commit_token

    def clear_repair_phase3_snapshot(self, name: str) -> None:
        if not self.dry_run:
            self.repair_phase3_snapshot_path(name).unlink(missing_ok=True)

    def clear_repair_phase3_commit(self, name: str) -> None:
        if not self.dry_run:
            self.repair_phase3_commit_path(name).unlink(missing_ok=True)

    def clear_open_repair_snapshot(self, name: str) -> None:
        """Discard an uncommitted repair attempt and all of its durable state."""
        self.clear_repair_phase3_snapshot(name)
        self.clear_repair_phase3_commit(name)

    def publish_repair_phase3_commit(self, repair_round: int, names: list[str] | None = None) -> None:
        """Durably prove that the exact repair attempt returned successfully.

        This proof is deliberately separate from confirmation-generation.json:
        recovery must remain correct even when Phase 4 stops invalidating all
        cached findings after every scoped repair. The exact Phase-3 findings
        document stays with the proof until its scoped confirmation/reconciliation
        succeeds, so a crash cannot silently switch the current violation set.
        """
        if self.dry_run:
            return
        for name in names if names is not None else self.extract_names():
            loaded = self.load_open_repair_snapshot(name)
            if loaded is None:
                raise RuntimeError(f"cannot commit repair Phase 3 for {name} without a durable snapshot")
            _snapshot, snapshot_round, commit_token = loaded
            if snapshot_round != repair_round or commit_token is None:
                raise RuntimeError(f"cannot commit mismatched repair Phase 3 snapshot for {name}")
            spec_dir = Path(self.get_work_dir(name)) / "spec"
            findings_path = spec_dir / "findings.json"
            if findings_path.is_symlink() or not findings_path.is_file():
                raise RuntimeError(f"repair Phase 3 for {name} did not produce a safe spec/findings.json")
            try:
                findings_json = findings_path.read_text()
                findings_doc = json.loads(findings_json)
            except (OSError, UnicodeError, json.JSONDecodeError) as exc:
                raise RuntimeError(f"repair Phase 3 for {name} produced invalid spec/findings.json: {exc}") from exc
            findings = findings_doc.get("findings") if isinstance(findings_doc, dict) else None
            if not isinstance(findings, list):
                raise RuntimeError(f"repair Phase 3 for {name} produced findings.json without a findings list")
            seen: set[str] = set()
            violation_ids: list[str] = []
            for index, finding in enumerate(findings):
                finding_id = finding.get("id") if isinstance(finding, dict) else None
                if (
                    not isinstance(finding_id, str)
                    or not finding_id.startswith("MC-")
                    or set(finding_id) - set("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-")
                    or finding_id in {".", ".."}
                    or finding_id in seen
                    or finding.get("source") != "model-checking"
                ):
                    raise RuntimeError(
                        f"repair Phase 3 for {name} produced invalid model-checking finding at index {index}"
                    )
                seen.add(finding_id)
                violation_ids.append(finding_id)
            # Reuse the confirmation dispatcher's full MC-input validation so
            # an unusable counterexample/config cannot cross the durable commit
            # point and strand a CONSUMED request.
            from specular.confirmlib import _expected_mc_ids

            validated, validation_errors = _expected_mc_ids(spec_dir)
            if validated is None or validation_errors or list(validated) != violation_ids:
                detail = validation_errors[0] if validation_errors else "finding order/identity mismatch"
                raise RuntimeError(f"repair Phase 3 for {name} produced invalid spec/findings.json: {detail}")
            request_ids = sorted(path.stem for path in _snapshot)
            marker = self.repair_phase3_commit_path(name)
            payload = (
                json.dumps(
                    {
                        "version": 2,
                        "repair_round": repair_round,
                        "commit_token": commit_token,
                        "request_ids": request_ids,
                        "violation_ids": violation_ids,
                        "findings_json": findings_json,
                    },
                    ensure_ascii=False,
                    sort_keys=True,
                )
                + "\n"
            )
            if marker.is_file():
                try:
                    existing = json.loads(marker.read_text())
                except (OSError, json.JSONDecodeError):
                    existing = None
                if (
                    isinstance(existing, dict)
                    and existing.get("version") == 1
                    and existing.get("repair_round") == repair_round
                    and existing.get("commit_token") == commit_token
                ):
                    self._atomic_replace_text(marker, payload)
                    continue
            try:
                self._publish_deferred_no_replace(marker, payload)
            except FileExistsError:
                log(f"ERROR: durable Phase 3 commit proof already exists for {name}: {marker}")
                raise SystemExit(1) from None

    def load_repair_phase3_commit(self, name: str) -> dict[str, Any] | None:
        """Load one pending scoped-confirmation checkpoint, failing closed."""
        marker = self.repair_phase3_commit_path(name)
        if not marker.is_file():
            return None
        try:
            doc = json.loads(marker.read_text())
            if not isinstance(doc, dict):
                raise ValueError("top level is not an object")
            version = doc.get("version")
            repair_round = doc.get("repair_round")
            commit_token = doc.get("commit_token")
            if (
                version not in {1, 2}
                or not isinstance(repair_round, int)
                or isinstance(repair_round, bool)
                or repair_round < 1
                or not isinstance(commit_token, str)
                or re.fullmatch(r"[0-9a-f]{32}", commit_token) is None
            ):
                raise ValueError("invalid version, round, or commit token")
            if version == 1:
                # Version 1 proved Phase-3 completion but predates the durable
                # scoped-input checkpoint. Bind it to the still-current file
                # once, preserving recovery for interrupted upgraded runs.
                findings_path = Path(self.get_work_dir(name)) / "spec" / "findings.json"
                if findings_path.is_symlink() or not findings_path.is_file():
                    raise ValueError("legacy proof has no safe findings.json")
                findings_json = findings_path.read_text()
                findings_doc = json.loads(findings_json)
                findings = findings_doc.get("findings") if isinstance(findings_doc, dict) else None
                if not isinstance(findings, list):
                    raise ValueError("legacy findings.json has no findings list")
                doc["request_ids"] = []
                doc["violation_ids"] = [finding.get("id") for finding in findings if isinstance(finding, dict)]
                doc["findings_json"] = findings_json
            request_ids = doc.get("request_ids")
            violation_ids = doc.get("violation_ids")
            findings_json_value = doc.get("findings_json")
            if (
                not isinstance(request_ids, list)
                or not all(isinstance(value, str) and re.fullmatch(r"RR-\d+", value) for value in request_ids)
                or len(set(request_ids)) != len(request_ids)
                or not isinstance(violation_ids, list)
                or not all(isinstance(value, str) and value for value in violation_ids)
                or len(set(violation_ids)) != len(violation_ids)
                or not isinstance(findings_json_value, str)
            ):
                raise ValueError("invalid request or violation checkpoint")
            findings_doc = json.loads(findings_json_value)
            findings = findings_doc.get("findings") if isinstance(findings_doc, dict) else None
            actual_ids = (
                [finding.get("id") for finding in findings if isinstance(finding, dict)]
                if isinstance(findings, list)
                else None
            )
            if actual_ids != violation_ids:
                raise ValueError("violation ids do not match findings snapshot")
            live = Path(self.get_work_dir(name)) / "spec" / "findings.json"
            if live.is_symlink() or not live.is_file() or live.read_text() != findings_json_value:
                raise ValueError("live findings.json diverges from the committed Phase-3 snapshot")
        except (OSError, UnicodeError, ValueError, json.JSONDecodeError) as exc:
            log(f"ERROR: invalid pending repair Phase 3 commit for {name}: {marker} ({exc})")
            raise SystemExit(1) from exc
        return doc

    def recover_interrupted_phase3(self) -> set[str]:
        """Finalize a committed attempt or restore one killed before commit.

        Return the exact targets whose Phase-3 commit was recovered. Callers
        must not treat one target's commit as coverage for any other target.
        """
        if self.dry_run:
            return set()
        recovered_commits: set[str] = set()
        for name in self.extract_names():
            loaded = self.load_open_repair_snapshot(name)
            if loaded is None:
                # A surviving commit proof is intentionally pending until its
                # exact scoped confirmation/reconciliation succeeds.
                if self.load_repair_phase3_commit(name) is not None:
                    recovered_commits.add(name)
                continue
            snapshot, round_, commit_token = loaded
            if self._repair_phase3_snapshot_committed(name, snapshot, round_, commit_token):
                marker = self.repair_phase3_commit_path(name)
                try:
                    marker_doc = json.loads(marker.read_text())
                except (OSError, json.JSONDecodeError):
                    marker_doc = None
                if not isinstance(marker_doc, dict) or marker_doc.get("version") != 2:
                    # Upgrade an interrupted pre-scoped run while the exact
                    # OPEN-input snapshot still identifies its request set.
                    self.publish_repair_phase3_commit(round_, [name])
                self.clear_repair_phase3_snapshot(name)
                recovered_commits.add(name)
                log(f"  finalized committed repair Phase 3 for {name} after interrupted snapshot cleanup")
                continue
            self.restore_open_repair_requests(snapshot, round_)
            self.clear_open_repair_snapshot(name)
            log(f"  recovered durable Phase 3 snapshot for {name} after interrupted repair")
        return recovered_commits

    def _repair_phase3_snapshot_committed(
        self,
        name: str,
        snapshot: dict[Path, str],
        round_: int,
        commit_token: str | None,
    ) -> bool:
        """Whether the exact snapshotted attempt crossed its durable commit point.

        CONSUMED alone is not proof: an agent can write it before failing. The
        orchestrator publishes a separate commit marker only after a zero exit;
        it contains the snapshot's unique attempt token.
        Complete, executable CONSUMED requests are required as a second guard.
        """
        if commit_token is None:
            return False
        marker = self.repair_phase3_commit_path(name)
        try:
            doc = json.loads(marker.read_text())
        except (OSError, json.JSONDecodeError):
            doc = None
        committed = bool(
            isinstance(doc, dict)
            and doc.get("version") in {1, 2}
            and doc.get("repair_round") == round_
            and doc.get("commit_token") == commit_token
        )
        if committed and doc.get("version") == 2:
            committed = doc.get("request_ids") == sorted(path.stem for path in snapshot)
        if not committed:
            # Compatibility for an interrupted pre-decoupling run. New
            # generation markers never contain repair_phase3_commit.
            legacy = Path(self.get_work_dir(name)) / "spec" / "confirmation-generation.json"
            try:
                legacy_doc = json.loads(legacy.read_text())
            except (OSError, json.JSONDecodeError):
                return False
            if (
                not isinstance(legacy_doc, dict)
                or legacy_doc.get("repair_round") != round_
                or legacy_doc.get("repair_phase3_commit") != commit_token
            ):
                return False
        for path in snapshot:
            try:
                current = path.read_text()
            except OSError:
                return False
            if self._repair_request_field(current, "status") != "CONSUMED" or not self._repair_request_is_executable(
                current, path.stem
            ):
                return False
        return True

    def restore_open_repair_requests(self, snapshot: dict[Path, str], round_: int) -> None:
        """Make one failed target's original OPEN set retryable without lying.

        Phase 3 may have partially edited the spec/output before it exits
        non-zero. Those arbitrary filesystem changes cannot be rolled back by
        rewriting the RR alone. Restore the snapshot's complete executable
        semantics, merge only newly appended audit bullets from an identifiable
        current file, reset it to OPEN, and note that partial artifacts remain.
        """
        if self.dry_run:
            return
        reason = (
            f"reset (orchestrator): repair round {round_} Phase 3 failed; "
            "partial spec/output changes were retained for inspection; retrying OPEN"
        )
        for f, original in snapshot.items():
            f.parent.mkdir(parents=True, exist_ok=True)
            current = ""
            with contextlib.suppress(OSError):
                current = f.read_text(errors="replace")
            base = original
            if current and self._repair_request_field(current, "id") == f.stem:
                original_history = set(self._repair_request_history_bullets(original))
                additions = [
                    line for line in self._repair_request_history_bullets(current) if line not in original_history
                ]
                if additions:
                    base = original.rstrip("\n") + "\n" + "\n".join(additions) + "\n"
            restored = self._repair_request_text_with_status(base, "OPEN", reason)
            self._atomic_replace_text(f, restored)
            log(f"  reset {f.name} to OPEN after failed repair Phase 3 (partial artifacts retained)")

    @staticmethod
    def _repair_request_history_bullets(text: str) -> list[str]:
        """Single-line audit entries after the request's History heading."""
        match = re.search(r"(?m)^##\s+History\s*$", text)
        if match is None:
            return []
        return [line for line in text[match.end() :].splitlines() if line.startswith("- ")]

    @staticmethod
    def _repair_request_field(text: str, key: str) -> str:
        lines = text.splitlines()
        if lines and lines[0] == "---":
            try:
                lines = lines[1 : lines.index("---", 1)]
            except ValueError:
                return ""
        else:
            lines = lines[:25]
        prefix = key + ":"
        for line in lines:
            if line.startswith(prefix):
                return line[len(prefix) :].strip()
        return ""

    @classmethod
    def _repair_request_is_executable(cls, text: str, expected_id: str) -> bool:
        """Minimum dispatcher-owned lifecycle shape for a repair request."""
        lines = text.splitlines()
        if not lines or lines[0] != "---":
            return False
        try:
            lines.index("---", 1)
        except ValueError:
            return False
        if cls._repair_request_field(text, "id") != expected_id:
            return False
        if cls._repair_request_field(text, "status") not in {"OPEN", "IN_REPAIR", "CONSUMED"}:
            return False
        return cls._repair_request_field(text, "round").isdigit()

    @staticmethod
    def _repair_request_text_with_status(text: str, status: str, note: str) -> str:
        """Return a complete request with a canonical status and history note."""
        lines = text.splitlines(keepends=True)
        found = False
        for i, line in enumerate(lines[:25]):
            if line.startswith("status:"):
                lines[i] = f"status: {status}\n"
                found = True
                break
        if not found:
            insert_at = 1 if lines and lines[0].strip() == "---" else 0
            lines.insert(insert_at, f"status: {status}\n")
        if lines and not lines[-1].endswith("\n"):
            lines[-1] += "\n"
        lines.append(f"- {note}\n")
        return "".join(lines)

    @staticmethod
    def _atomic_replace_text(path: Path, text: str) -> None:
        """Publish text atomically, replacing only the named mutable artifact."""
        path.parent.mkdir(parents=True, exist_ok=True)
        tmp = path.with_name(f".{path.name}.{os.getpid()}.{secrets.token_hex(4)}.tmp")
        try:
            with tmp.open("x") as fh:
                fh.write(text)
                fh.flush()
                os.fsync(fh.fileno())
            os.replace(tmp, path)
        finally:
            with contextlib.suppress(OSError):
                tmp.unlink(missing_ok=True)

    @staticmethod
    def _atomic_publish_text_no_replace(path: Path, text: str) -> None:
        """Atomically publish complete text, failing if the path exists."""
        path.parent.mkdir(parents=True, exist_ok=True)
        tmp = path.with_name(f".{path.name}.{os.getpid()}.{secrets.token_hex(4)}.tmp")
        try:
            with tmp.open("x") as fh:
                fh.write(text)
                fh.flush()
                os.fsync(fh.fileno())
            # A same-directory hard-link is an atomic, non-overwriting publish:
            # readers see either no destination or the complete fsynced file.
            os.link(tmp, path)
        finally:
            with contextlib.suppress(OSError):
                tmp.unlink(missing_ok=True)

    @staticmethod
    def _publish_deferred_no_replace(path: Path, text: str) -> None:
        """Atomically publish a complete deferred request without overwriting."""
        Pipeline._atomic_publish_text_no_replace(path, text)

    def repair_defer_intent_path(self) -> Path:
        root = self.run_dir if self.run_dir else Path(_logical_cwd()) / ".specular-output"
        return root / ".repair-defer-intent.json"

    def _persist_defer_intent(self, moves: list[tuple[str, Path, Path]]) -> None:
        if self.dry_run or not moves:
            return
        targets: dict[str, dict[str, str]] = {}
        for name, source, _destination in moves:
            targets.setdefault(name, {})[source.name] = source.read_text()
        payload = json.dumps({"version": 1, "targets": targets}, ensure_ascii=False, sort_keys=True) + "\n"
        marker = self.repair_defer_intent_path()
        try:
            self._publish_deferred_no_replace(marker, payload)
        except FileExistsError:
            log(f"ERROR: durable defer intent already exists: {marker}")
            raise SystemExit(1) from None

    def _load_defer_intent(self) -> dict[str, dict[str, str]] | None:
        marker = self.repair_defer_intent_path()
        if not marker.is_file():
            return None
        try:
            doc = json.loads(marker.read_text())
            targets = doc.get("targets") if isinstance(doc, dict) and doc.get("version") == 1 else None
            if not isinstance(targets, dict) or not targets:
                raise ValueError("targets must be a non-empty object")
            known = set(self.extract_names())
            result: dict[str, dict[str, str]] = {}
            for name, requests in targets.items():
                if name not in known or not isinstance(requests, dict) or not requests:
                    raise ValueError(f"invalid target entry {name!r}")
                parsed: dict[str, str] = {}
                for filename, text in requests.items():
                    if not isinstance(filename, str) or re.fullmatch(r"RR-\d+\.md", filename) is None:
                        raise ValueError(f"unsafe request filename {filename!r}")
                    if not isinstance(text, str) or not self._repair_request_is_executable(text, Path(filename).stem):
                        raise ValueError(f"malformed request intent {name}/{filename}")
                    if self._repair_request_field(text, "status") != "OPEN":
                        raise ValueError(f"intent request {name}/{filename} is not OPEN")
                    parsed[filename] = text
                result[name] = parsed
        except (OSError, ValueError) as exc:
            log(f"ERROR: invalid durable defer intent: {marker} ({exc})")
            raise SystemExit(1) from exc
        return result

    def _complete_defer_intent(self) -> int:
        """Idempotently finish every move named by the durable cap intent."""
        targets = self._load_defer_intent()
        if targets is None:
            return 0
        completed = 0
        note = "deferred (orchestrator): repair loop round cap reached"
        for name, requests in targets.items():
            rr_dir = Path(self.repair_dir(name))
            deferred_dir = rr_dir / "deferred"
            for filename, source_text in requests.items():
                source = rr_dir / filename
                destination = deferred_dir / filename
                expected = self._repair_request_text_with_status(source_text, "DEFERRED", note)
                source_exists = source.is_file()
                destination_exists = destination.is_file()
                if source_exists and source.read_text() != source_text:
                    log(f"ERROR: active request diverged from durable defer intent: {source}")
                    raise SystemExit(1)
                if destination_exists and destination.read_text() != expected:
                    log(f"ERROR: deferred request diverged from durable defer intent: {destination}")
                    raise SystemExit(1)
                if not source_exists and not destination_exists:
                    log(f"ERROR: defer intent lost both source and destination: {name}/{filename}")
                    raise SystemExit(1)
                if not destination_exists:
                    self._publish_deferred_no_replace(destination, expected)
                if source_exists:
                    source.unlink()
                completed += 1
                log(f"  deferred {filename} -> {destination.parent} (repair loop exhausted)")
        self.repair_defer_intent_path().unlink()
        return completed

    def _reconcile_interrupted_deferred_moves(self) -> None:
        """Finish the publish-then-unlink crash window for deferred requests.

        A SIGKILL after the complete deferred file is published but before the
        active OPEN source is unlinked leaves both names present. Only collapse
        the pair when the deferred bytes are exactly the canonical transform of
        the active bytes; divergent pairs remain a real conflict.
        """
        note = "deferred (orchestrator): repair loop round cap reached"
        for n in self.extract_names():
            active = {f.name: f for f in self._rr_files(n)}
            deferred = {f.name: f for f in self._deferred_rr_files(n)}
            for name in sorted(active.keys() & deferred.keys()):
                source = active[name]
                destination = deferred[name]
                try:
                    expected = self._repair_request_text_with_status(source.read_text(), "DEFERRED", note)
                    actual = destination.read_text()
                except OSError:
                    continue
                if rr_status(source) != "OPEN" or rr_status(destination) != "DEFERRED" or actual != expected:
                    continue
                source.unlink()
                log(f"  completed interrupted defer move for {n}: {name}")

    def _assert_no_active_deferred_conflicts(self) -> None:
        conflicts: list[tuple[str, Path, Path]] = []
        for n in self.extract_names():
            active = {f.name: f for f in self._rr_files(n)}
            deferred = {f.name: f for f in self._deferred_rr_files(n)}
            conflicts.extend((n, active[name], deferred[name]) for name in sorted(active.keys() & deferred.keys()))
        if conflicts:
            detail = ", ".join(f"{n}: {active} conflicts with {deferred}" for n, active, deferred in conflicts)
            log(f"ERROR: active/deferred repair request name conflict; refusing to overwrite: {detail}")
            raise SystemExit(1)

    @staticmethod
    def _reconcile_disposition_counts(text: str) -> str:
        """Make the disposition summary agree with the report's status table."""
        statuses: list[str] = []
        in_table = False
        for line in text.splitlines():
            cells = line.split("|")
            if len(cells) >= 5 and cells[1].strip() in {"Bug", "Entry"} and cells[3].strip() == "Status":
                in_table = True
                continue
            if not in_table:
                continue
            if not line.lstrip().startswith("|"):
                break
            if len(cells) >= 5 and cells[1].strip().isdigit():
                statuses.append(cells[3].strip())
        if not statuses:
            return text
        pending = sum(status.startswith("PENDING REPAIR") for status in statuses)
        deferred = sum(status.startswith("DEFERRED") for status in statuses)
        pattern = re.compile(
            r"(?m)^(Dispositions: .*? \+ )\d+ pending-repair"
            r"( \+ \d+ incomplete)?(?: \+ \d+ deferred)?\s*$"
        )
        return pattern.sub(
            lambda match: f"{match.group(1)}{pending} pending-repair{match.group(2) or ''} + {deferred} deferred",
            text,
            count=1,
        )

    def reconcile_deferred_state(self) -> None:
        """Idempotently finish interrupted defer publication.

        The deferred directory is authoritative. Legacy files can still say
        OPEN, and a prior report write may have failed after the source was
        moved; normalize both before the repair loop makes any decision.
        """
        if self.dry_run:
            return
        self._complete_defer_intent()
        self._reconcile_interrupted_deferred_moves()
        self._assert_no_active_deferred_conflicts()
        for n in self.extract_names():
            deferred = self._deferred_rr_files(n)
            for f in deferred:
                if rr_status(f) != "DEFERRED":
                    text = self._repair_request_text_with_status(
                        f.read_text(),
                        "DEFERRED",
                        "reconciled (orchestrator): deferred directory is authoritative",
                    )
                    self._atomic_replace_text(f, text)
                    log(f"  reconciled legacy deferred status: {f}")

            report = Path(self.get_work_dir(n)) / "confirmed-bugs.md"
            if not report.is_file():
                continue
            old_text = report.read_text()
            new_text = old_text
            for f in deferred:
                rid = rr_field(f, "id") or f.stem
                new_text = new_text.replace(
                    f"PENDING REPAIR ({rid})",
                    f"DEFERRED (repair loop exhausted; {rid} in deferred/)",
                )
            new_text = self._reconcile_disposition_counts(new_text)
            if new_text != old_text:
                self._atomic_replace_text(report, new_text)
                log(f"  reconciled deferred statuses in {report}")

    def regenerate_ledger(self) -> None:
        """Regenerate the human-readable rollup index per target.

        Deferred requests remain part of the audit trail, so the ledger is
        rebuilt from both the active queue and deferred/.  Conversely, when no
        request exists in either place, remove an old ledger rather than leave
        a stale snapshot behind.
        """
        if self.dry_run:
            return
        for n in self.extract_names():
            active = self._rr_files(n)
            deferred = self._deferred_rr_files(n)
            ledger = Path(self.get_work_dir(n)) / "spec" / "repair-ledger.md"
            files = [(f, False) for f in active] + [(f, True) for f in deferred]
            if not files:
                ledger.unlink(missing_ok=True)
                continue
            rows = [
                f"# Repair Ledger — {n}",
                "",
                f"Updated: {_date_iseconds()}",
                "",
                "| Request | Bug | Target | Status | Round |",
                "|---------|-----|--------|--------|-------|",
            ]
            for f, is_deferred in files:
                bug = rr_field(f, "bug_id").replace("|", "\\|")
                target = rr_field(f, "target").replace("|", "\\|")
                # Legacy versions moved an OPEN file into deferred/ without
                # changing its frontmatter.  Location is authoritative for
                # those historical files; new moves also stamp DEFERRED.
                status = "DEFERRED" if is_deferred else rr_status(f)
                rows.append(f"| {rr_field(f, 'id')} | {bug} | {target} | {status} | {rr_field(f, 'round')} |")
            ledger.write_text("\n".join(rows) + "\n")

    def prepare_repair_state(self) -> set[str]:
        """Reconcile startup state and return exactly recovered commit targets."""
        self.reconcile_deferred_state()
        recovered_commits = self.recover_interrupted_phase3()
        self.reset_stale_in_repair()
        self.regenerate_ledger()
        return recovered_commits

    def advance_confirmation_generation(self, repair_round: int, names: list[str] | None = None) -> None:
        """Atomically advance the Phase-4 cache generation for selected targets.

        This marker is written after every successful Phase 3, both normal and
        repair runs, and before the corresponding Phase 4. Confirmation cache
        fingerprints include its contents, so a resumed validation or repair
        can never reuse a verdict or candidate set from an earlier generation.
        Repair crash recovery uses a separate durable commit proof.
        """
        if self.dry_run:
            return
        for n in names if names is not None else self.extract_names():
            marker = Path(self.get_work_dir(n)) / "spec" / "confirmation-generation.json"
            previous = 0
            if marker.is_file():
                try:
                    doc = json.loads(marker.read_text())
                    value = doc.get("generation") if isinstance(doc, dict) else None
                    if not isinstance(value, int) or isinstance(value, bool) or value < 0:
                        raise ValueError("generation is not a non-negative integer")
                    previous = value
                except (OSError, ValueError) as exc:
                    # A damaged legacy marker must not block a completed repair
                    # from reaching Phase 4. Replacing it changes the cache key,
                    # and subsequent generations continue monotonically from 1.
                    log(f"  WARNING: replacing invalid confirmation generation marker for {n}: {exc}")
            marker.parent.mkdir(parents=True, exist_ok=True)
            payload = {
                "generation": previous + 1,
                "repair_round": repair_round,
                "updated_at": _date_iseconds(),
            }
            self._atomic_replace_text(marker, json.dumps(payload, indent=2, sort_keys=True) + "\n")

    # ── phase runners ──
    @staticmethod
    def _model_effort_args(selection: AgentSelection) -> list[str]:
        """Explicit pipeline tuning flags, preserving an explicit empty value.

        An absent flag stays absent so phase launchers can apply their run-wide
        SPECULAR_* fallback and adapter-specific defaults.  An explicit empty
        flag must be forwarded to override (and clear) those fallbacks.
        """
        args: list[str] = []
        if selection.model is not None:
            args.append(f"--model={selection.model}")
        if selection.effort is not None:
            args.append(f"--effort={selection.effort}")
        if selection.codex_profile is not None:
            args.append(f"--codex-profile={selection.codex_profile}")
        return args

    def _max_parallel_summary(self) -> str:
        if self.max_parallel is not None:
            return self.max_parallel
        confirmation_default = (
            "legacy confirmation 1 at a time" if self.confirm_legacy else "per-finding confirmation 4 at a time"
        )
        return f"phase defaults (ordinary phases 1 at a time; {confirmation_default})"

    def _phase_args(
        self,
        positional: list[str],
        pre: list[str] | None = None,
        with_artifact: bool = True,
        *,
        phase: str | None = None,
        fallback: str | None = None,
    ) -> list[str]:
        selection = self._agent_selection(phase, fallback=fallback)
        args = list(pre or [])
        if self.max_parallel is not None:
            args.append(f"--max-parallel={self.max_parallel}")
        args += [
            f"--max-turns={self.max_turns}",
            f"--policy-retries={self.policy_retries}",
            f"--transient-resumes={self.transient_resumes}",
            f"--agent={selection.agent}",
            f"--claude-alias={self.claude_alias}",
            *self._model_effort_args(selection),
        ]
        if with_artifact and self._artifact_given and not self.keep_original:
            args.append(f"--artifact={self.artifact}")
        args += positional
        return args

    def _run_launcher(self, script: str, args: list[str]) -> None:
        env = os.environ.copy()
        for key in (RESOURCE_INVOCATION_ENV, RESOURCE_ROOT_ENV, RESOURCE_PHASE_ENV):
            env.pop(key, None)
        if self.keep_original:
            # Phase launchers calculate their exact private-source ceiling after
            # parsing targets.  Remove ambient repository selectors before even
            # their prerequisite checks run.
            sanitize_snapshot_git_environment(env)
        env.update(
            {
                "SPECULAR_RATE_LIMIT_REACTIVE": "1",
                "SPECULAR_RATE_LIMIT_RETRIES": str(RATE_LIMIT_RETRIES),
                "SPECULAR_QUOTA_5H": self.quota_5h,
                "SPECULAR_QUOTA_7D": self.quota_7d,
                "SPECULAR_QUOTA_MAX_WAITS": self.quota_max_waits,
                "SPECULAR_CLAUDE_ALIAS": self.claude_alias,
            }
        )
        if self.tlc_memory_limit is not None:
            env[MEMORY_LIMIT_ENV] = self.tlc_memory_limit
        if self.tlc_worker_limit is not None:
            env[WORKER_LIMIT_ENV] = self.tlc_worker_limit
        if self.tlc_scope:
            env[SCOPE_ENV] = self.tlc_scope
        if self.pipeline_log_path is not None:
            env[PIPELINE_LOG_ENV] = str(self.pipeline_log_path)
        if self._manual_launch_cwd is not None:
            env["PWD"] = str(self._manual_launch_cwd)
        pass_fds: tuple[int, ...] = ()
        if self._run_lock_fd is not None:
            env[resumelib.RUN_LOCK_FD_ENV] = str(self._run_lock_fd)
        else:
            env.pop(resumelib.RUN_LOCK_FD_ENV, None)
        pass_fds = inherited_run_lock_fds(env)
        if self._resource_phase_key is not None and self._resource_invocation_id is not None:
            resource_root = Path(os.path.abspath(self.run_dir if self.run_dir is not None else _logical_cwd()))
            env[RESOURCE_ROOT_ENV] = str(resource_root)
            env[RESOURCE_INVOCATION_ENV] = self._resource_invocation_id
            env[RESOURCE_PHASE_ENV] = self._resource_phase_key

        proc: subprocess.Popen[bytes] | None = None
        received: list[tuple[int, float]] = []

        def forward(signum: int, _frame: Any) -> None:
            received.append((signum, time.monotonic()))
            if proc is not None:
                with contextlib.suppress(ProcessLookupError):
                    os.killpg(proc.pid, signum)

        installed: list[tuple[int, Any]] = []
        for name in ("SIGINT", "SIGTERM", "SIGHUP"):
            signum = getattr(signal, name, None)
            if signum is None:  # pragma: no cover - non-POSIX
                continue
            with contextlib.suppress(ValueError, OSError):
                installed.append((signum, signal.signal(signum, forward)))
        forwarded_exit: int | None = None
        try:
            proc = subprocess.Popen(
                ["bash", str(LAUNCH_DIR / script), *args],
                env=env,
                cwd=self._manual_launch_cwd,
                start_new_session=True,
                pass_fds=pass_fds,
            )
            if received:
                with contextlib.suppress(ProcessLookupError):
                    os.killpg(proc.pid, received[-1][0])
            while True:
                try:
                    returncode = proc.wait(timeout=0.1)
                    break
                except subprocess.TimeoutExpired:
                    if received and time.monotonic() >= received[0][1] + PHASE_TERMINATION_GRACE_SECONDS:
                        with contextlib.suppress(ProcessLookupError):
                            os.killpg(proc.pid, signal.SIGKILL)
                        returncode = proc.wait()
                        break
            if received:
                deadline = received[0][1] + PHASE_TERMINATION_GRACE_SECONDS
                while time.monotonic() < deadline:
                    try:
                        os.killpg(proc.pid, 0)
                    except ProcessLookupError:
                        break
                    time.sleep(0.05)
                else:
                    with contextlib.suppress(ProcessLookupError):
                        os.killpg(proc.pid, signal.SIGKILL)
                forwarded_exit = 128 + received[0][0]
        finally:
            for signum, previous in installed:
                with contextlib.suppress(ValueError, OSError):
                    signal.signal(signum, previous)

        if forwarded_exit is not None:
            raise SystemExit(forwarded_exit)
        if returncode == 0:
            return
        # Target-local rate-limit retry belongs to phaselib. Re-running this
        # launcher would also re-run successful targets and can starve later
        # targets forever when each quota window only covers a batch prefix.
        code = 128 - returncode if returncode < 0 else returncode
        raise SystemExit(code)

    def _resource_names_from_args(self, args: list[str]) -> list[str]:
        known_names = self._index_names()
        known = set(known_names)
        selected = [
            self._descriptor_name(arg)
            for arg in args
            if not arg.startswith("--") and self._descriptor_name(arg) in known
        ]
        return list(dict.fromkeys(selected)) or known_names

    def _phase(self, banner: str, script: str, args: list[str]) -> None:
        divider()
        log(banner)
        divider()
        if self.dry_run:
            log(f"[DRY RUN] bash scripts/launch/{script} {' '.join(args)}")
            return
        resource_names = self._resource_names_from_args(args)
        phase = self._resource_phase_key
        invocation_id = secrets.token_hex(16)
        previous_invocation = self._resource_invocation_id
        self._resource_invocation_id = invocation_id
        try:
            self._run_launcher(script, args)
        finally:
            self._resource_invocation_id = previous_invocation
            if phase is not None:
                self._capture_resource_invocation(phase, resource_names, invocation_id)
            self.refresh_target_indexes()

    def run_phase1_analysis(self) -> None:
        self._phase(
            "PHASE 1: CODE ANALYSIS",
            "launch_code_analysis.sh",
            self._phase_args(self.targets, phase="analyze"),
        )

    def run_review(self, phase: str, names: list[str], *, force: bool = False) -> None:
        if self.skip_reviews and not force:
            log(f"Skipping {phase} review (--skip-reviews)")
            return
        # launch_review.sh's contract is `<phase> <name...>`: it reads the phase
        # from the first positional (ReviewPhase.run: phase = argv[0]) and treats
        # every other non-flag arg as a target. The pre-migration bash emitted the
        # flags BEFORE the phase, so a real run parsed phase as "--agent=..." and
        # died with "Unknown phase" — invisible under --dry-run, which only logs
        # the command without executing it. Phase goes first: a deliberate
        # divergence from the buggy bash order (git history has the original).
        fallback = {
            "analysis": "analyze",
            "specgen": "specgen",
            "validation": "validate",
        }[phase]
        selection = self._agent_selection("review", fallback=fallback)
        if self.agent_routing is not None or self._restored_routes is not None:
            self.wait_for_phase_quota("review", fallback=fallback)
        args = [
            phase,
            f"--agent={selection.agent}",
            f"--claude-alias={self.claude_alias}",
            f"--policy-retries={self.policy_retries}",
            f"--transient-resumes={self.transient_resumes}",
            *self._model_effort_args(selection),
            *names,
        ]
        self._phase(f"REVIEW: {phase}", "launch_review.sh", args)

    def run_phase2_specgen(self) -> None:
        self._phase(
            "PHASE 2: SPEC GENERATION",
            "launch_spec_generation.sh",
            self._phase_args(self.extract_names(), phase="specgen"),
        )

    def run_phase2_5_harness(self) -> None:
        self._phase(
            "PHASE 2.5: HARNESS GENERATION (instrumentation + trace collection)",
            "launch_harness_generation.sh",
            self._phase_args(self.extract_names(), phase="harness"),
        )

    def run_phase3_validation(self) -> None:
        self._phase(
            "PHASE 3: SPEC VALIDATION (trace validation + invariant checking + bug hunting)",
            "launch_spec_validation.sh",
            self._phase_args(self.extract_names(), phase="validate"),
        )
        self.advance_confirmation_generation(0)

    def _confirm_first_phase4_args(self) -> list[str]:
        return {"only": ["--scenarios-only"], "continue": ["--after-scenarios"]}.get(self.confirm_first or "", [])

    def run_phase4_confirmation(self) -> None:
        self.run_phase4_confirmation_for(self.extract_names())

    def run_phase4_confirmation_for(self, names: list[str]) -> None:
        pre: list[str] = []
        if self.confirm_legacy:
            pre.append("--legacy-confirm")
        if self.confirm_debate:
            pre.append("--debate")
        pre.extend(self._confirm_first_phase4_args())
        mode = "single-agent, legacy" if self.confirm_legacy else "parallel per-finding"
        if self.confirm_first == "only":
            mode += ", Scenarios only"
        elif self.confirm_first == "continue":
            mode += ", after Scenario confirmation"
        debate = " + debate" if self.confirm_debate and not self.confirm_legacy else ""
        self._phase(
            f"PHASE 4: BUG CONFIRMATION ({mode}{debate})",
            "launch_bug_confirmation.sh",
            # Confirmation distinguishes an omitted generic default from an
            # explicit --max-parallel=1: omitted fans findings out to four,
            # while explicit 1 deliberately runs them serially. Other phases
            # still receive Pipeline's implicit default of one.
            self._phase_args(names, pre=pre or None, phase="confirm"),
        )

    def _run_repair_result_dispatcher(
        self,
        name: str,
        repair_round: int,
        repair_token: str,
        violation_ids: list[str],
    ) -> None:
        """Reconcile one committed repair result and confirm only its violations.

        The zero-violation path is dispatcher-only report/evidence maintenance:
        it starts no Phase-4 finding agent. A non-empty pass uses the ordinary
        per-finding confirmation methodology, but its input is exactly the
        committed Phase-3 findings snapshot (never code-review candidates).
        """
        pre = [
            f"--repair-round={repair_round}",
            f"--repair-token={repair_token}",
        ]
        if self.confirm_debate:
            pre.append("--debate")
        if self.confirm_first == "continue":
            pre.append("--after-scenarios")
        if self.reconfirm_all:
            pre.append("--reconfirm-all")
        confirming = self._repair_confirmation_ids(name, violation_ids)
        if not violation_ids:
            banner = f"REPAIR ROUND {repair_round}: RESULT RECONCILIATION (0 violations; no Phase 4 finding agents)"
        elif len(confirming) == len(violation_ids):
            banner = (
                f"REPAIR ROUND {repair_round}: PHASE 4 "
                f"({len(violation_ids)} current violation(s): {', '.join(violation_ids)})"
            )
        elif confirming:
            banner = (
                f"REPAIR ROUND {repair_round}: PHASE 4 "
                f"(confirming {len(confirming)} of {len(violation_ids)} current violation(s): "
                f"{', '.join(confirming)}; the others keep their verdict)"
            )
        else:
            banner = (
                f"REPAIR ROUND {repair_round}: RESULT RECONCILIATION "
                f"({len(violation_ids)} current violation(s) keep their verdict; no Phase 4 finding agents)"
            )
        self._phase(
            banner,
            "launch_bug_confirmation.sh",
            self._phase_args([name], pre=pre, phase="confirm"),
        )

    def _repair_confirmation_ids(self, name: str, violation_ids: list[str]) -> list[str]:
        """The current violations a repair pass confirms again; the others keep their verdict.

        This sizes the banner and the quota wait. The dispatcher makes the
        decision itself from the same committed inputs.
        """
        if self.reconfirm_all or self.dry_run or not violation_ids:
            return list(violation_ids)
        commit = self.load_repair_phase3_commit(name)
        if commit is None or commit["violation_ids"] != violation_ids:
            return list(violation_ids)
        from specular.confirmlib import ConfirmationFailed, repair_confirmation_ids

        try:
            return repair_confirmation_ids(Path(self.get_work_dir(name)), commit)
        except (ConfirmationFailed, KeyError, TypeError, ValueError):
            return list(violation_ids)  # The dispatcher reports what is wrong with the snapshot.

    def reconcile_repair_without_violations(
        self,
        name: str,
        repair_round: int,
        repair_token: str,
    ) -> None:
        """Update the existing evidence/report after a clean Phase-3 pass."""
        self._run_repair_result_dispatcher(name, repair_round, repair_token, [])

    def run_repair_confirmation(
        self,
        name: str,
        repair_round: int,
        repair_token: str,
        violation_ids: list[str],
    ) -> None:
        if not violation_ids:
            raise ValueError("repair Phase 4 requires at least one current violation")
        self._run_repair_result_dispatcher(name, repair_round, repair_token, violation_ids)

    def process_pending_repair_results(self, names: set[str] | None = None) -> set[str]:
        """Finish every committed Phase-3 result exactly once.

        A marker is removed only after the scoped dispatcher succeeds. Partial
        confirmation failure therefore leaves the exact token/input recoverable,
        while per-finding verdict caches retain completed current violations.
        """
        if self.dry_run:
            return set()
        selected = set(self.extract_names()) if names is None else set(names)
        processed: set[str] = set()
        for name in self.extract_names():
            if name not in selected:
                continue
            commit = self.load_repair_phase3_commit(name)
            if commit is None:
                continue
            violation_ids = list(commit["violation_ids"])
            if violation_ids:
                if self._repair_confirmation_ids(name, violation_ids):
                    self.wait_for_phase_quota("confirm")
                self.run_repair_confirmation(
                    name,
                    int(commit["repair_round"]),
                    str(commit["commit_token"]),
                    violation_ids,
                )
            else:
                self.reconcile_repair_without_violations(
                    name,
                    int(commit["repair_round"]),
                    str(commit["commit_token"]),
                )
            self.clear_repair_phase3_commit(name)
            processed.add(name)
        return processed

    def run_phase3_repair(self, round_: int, names: list[str] | None = None) -> None:
        """Phase 3 in repair mode: consume OPEN repair requests, repair the spec,
        perform full trace validation and model checking, write the current
        findings set, and mark each repaired request CONSUMED."""
        selected = names if names is not None else self.extract_names()
        self._phase(
            f"REPAIR ROUND {round_}: PHASE 3 (scoped spec/fault/invariant repair)",
            "launch_spec_validation.sh",
            self._phase_args(selected, pre=["--repair"], phase="repair", fallback="validate"),
        )
        self.publish_repair_phase3_commit(round_, selected)

    def run_phase4b_classification(self) -> None:
        self._phase(
            "PHASE 4b: BUG CLASSIFICATION (severity tier assignment)",
            "launch_bug_classification.sh",
            self._phase_args(self.extract_names(), with_artifact=False, phase="classify"),
        )

    def repair_loop_state_path(self) -> Path:
        if self.run_dir is not None:
            return self.run_dir / "repair-loop.json"
        # Legacy batches share a launch directory, but not a repair budget.
        targets = json.dumps(sorted(self.extract_names()))
        key = hashlib.sha256(targets.encode()).hexdigest()
        return Path(_logical_cwd()) / ".specular-output" / "repair-loops" / f"{key}.json"

    def load_repair_loop_state(self) -> tuple[int, list[str]]:
        """Restore the global round and its unfinished Phase-3 targets."""
        self._repair_loop_targets = self.extract_names()
        path = self.repair_loop_state_path()
        try:
            doc = json.loads(path.read_text())
        except FileNotFoundError:
            return 0, []
        except (OSError, UnicodeError, ValueError) as exc:
            raise RuntimeError(f"cannot read repair loop state: {path}") from exc
        if not isinstance(doc, dict):
            raise RuntimeError(f"invalid repair loop state: {path}")
        round_ = doc.get("round")
        targets = doc.get("targets")
        pending = doc.get("pending")
        if (
            doc.get("version") != 1
            or not isinstance(round_, int)
            or isinstance(round_, bool)
            or round_ < 1
            or not isinstance(targets, list)
            or not targets
            or not all(isinstance(name, str) for name in targets)
            or len(set(targets)) != len(targets)
            or not isinstance(pending, list)
            or not all(isinstance(name, str) and name in targets for name in pending)
            or len(set(pending)) != len(pending)
        ):
            raise RuntimeError(f"invalid repair loop state or target set: {path}")
        self._repair_loop_targets = targets
        return round_, pending

    def save_repair_loop_state(self, round_: int, pending: list[str]) -> None:
        if not self.dry_run:
            # A fresh-context invocation may select only part of an isolated
            # run. Keep the other targets and their unfinished round intact.
            self._repair_loop_targets = list(dict.fromkeys([*self._repair_loop_targets, *self.extract_names()]))
            doc = {"version": 1, "round": round_, "targets": self._repair_loop_targets, "pending": pending}
            self._atomic_replace_text(self.repair_loop_state_path(), json.dumps(doc) + "\n")

    def run_repair_loop(self, prepared_commits: set[str] | None = None) -> set[str]:
        """Confirmation back-edge over current conformance violations only.

        Phase 3 performs the existing full trace-validation/model-checking repair
        pass. Zero current violations are reconciled without a Phase-4 finding
        agent; otherwise Phase 4 receives exactly the current ``findings.json``
        entries and confirms again only those the repair can have changed (all
        of them with ``--reconfirm-all``). Completed/code-review findings are
        preserved and never re-run.
        Only a new PENDING REPAIR result creates the next back-edge. The global
        round cap still files any remaining OPEN request under deferred/.

        A caller that already ran startup reconciliation passes its exact
        committed-target set. A direct caller leaves it unset. The returned set
        is exactly the targets covered by a recovered or newly successful repair
        Phase 3 during this invocation.
        """
        divider()
        # parse_args validates normal CLI/environment input.  Keep this guard
        # for embedders and tests that configure Pipeline directly.
        if not re.fullmatch(r"[0-9]+", self.max_repair_rounds):
            log(f"ERROR: repair loop cap must be a non-negative integer; got '{self.max_repair_rounds}'")
            raise SystemExit(1)
        cap = int(self.max_repair_rounds)
        cap_disp = "unlimited" if cap == 0 else f"{cap} rounds"
        log(f"REPAIR LOOP (confirmation back-edge) — cap={cap_disp}")
        divider()

        round_, pending = self.load_repair_loop_state()
        selected = set(self.extract_names())
        recovered_commits = self.prepare_repair_state() if prepared_commits is None else set(prepared_commits)
        self.refresh_target_indexes()
        phase3_targets = set(recovered_commits)
        if recovered_commits:
            # A crash may leave the round checkpoint behind a durable Phase-3
            # commit. Record completion before reconciliation can open a new RR.
            if round_ == 0:
                # Retained commits also seed progress for pre-checkpoint runs.
                for name in recovered_commits:
                    commit = self.load_repair_phase3_commit(name)
                    assert commit is not None
                    round_ = max(round_, int(commit["repair_round"]))
                pending = self.names_with_open_repair_requests()
            pending = [name for name in pending if name not in recovered_commits]
            self.save_repair_loop_state(round_, pending)
            try:
                self.process_pending_repair_results(recovered_commits)
            except BaseException as exc:
                self.regenerate_ledger()
                detail = f"exit {exc.code}" if isinstance(exc, SystemExit) else type(exc).__name__
                names = ", ".join(sorted(recovered_commits))
                log(
                    f"ERROR: recovered repair result processing failed for {names} ({detail}); "
                    "the exact committed violations were retained for retry."
                )
                raise
            self.regenerate_ledger()
            names = ", ".join(sorted(recovered_commits))
            log(f"Recovered committed repair Phase 3 for {names}; completed its pending scoped result pass.")
            if self.has_open_repair_requests():
                log("Scoped result pass opened repair requests; continuing the repair loop.")

        if not selected.intersection(pending) and not self.has_open_repair_requests():
            if not recovered_commits:
                log("No OPEN repair requests — repair loop is a no-op.")
            return phase3_targets

        while selected.intersection(pending) or self.has_open_repair_requests():
            if not selected.intersection(pending):
                if cap != 0 and round_ >= cap:
                    deferred = self.move_open_requests_to_deferred()
                    self.regenerate_ledger()
                    log(f"Repair loop reached its {cap}-round cap; deferred {deferred} still-OPEN request(s).")
                    return phase3_targets
                if pending:
                    raise RuntimeError(
                        f"resume unfinished targets {', '.join(pending)} before starting another repair round"
                    )
                round_ += 1
                pending = self.names_with_open_repair_requests()
                # Reserve once before dispatch; interrupted targets retry in
                # this same round rather than consuming another budget slot.
                self.save_repair_loop_state(round_, pending)
            sig_before = self.repair_state_sig()
            repaired_names: list[str] = []
            for name in list(pending):
                if name not in selected:
                    continue
                try:
                    self.wait_for_phase_quota(
                        "repair", fallback="validate"
                    )  # budget pressure -> WAIT, never auto-defer
                except BaseException as exc:
                    detail = f"exit {exc.code}" if isinstance(exc, SystemExit) else f"{type(exc).__name__}: {exc}"
                    log(
                        f"ERROR: repair loop stopped in round {round_} for {name} before Phase 3 ({detail}); "
                        "repair requests were left unchanged."
                    )
                    raise
                open_before = self.snapshot_open_repair_requests(name)
                if not open_before:
                    states = ", ".join(f"{f.name}={rr_status(f) or '<missing>'}" for f in self._rr_files(name))
                    log(f"ERROR: {name} has no repairable OPEN request ({states}); refusing Phase 3.")
                    raise SystemExit(1)
                self.persist_open_repair_snapshot(name, open_before, round_)
                try:
                    self.run_phase3_repair(round_, [name])  # OPEN -> CONSUMED, repair spec, re-run MC
                    if not self.dry_run:
                        unfinished = [f for f in open_before if rr_status(f) != "CONSUMED"]
                        if unfinished:
                            detail = ", ".join(f"{f.name}={rr_status(f) or '<missing>'}" for f in unfinished)
                            raise RuntimeError(f"Phase 3 returned success without consuming {detail}")
                except BaseException as exc:
                    self.restore_open_repair_requests(open_before, round_)
                    try:
                        self.clear_open_repair_snapshot(name)
                    except OSError as cleanup_exc:
                        log(f"ERROR: could not clear durable Phase 3 snapshot for {name}: {cleanup_exc}")
                    self.reset_stale_in_repair(name)
                    self.regenerate_ledger()
                    detail = f"exit {exc.code}" if isinstance(exc, SystemExit) else f"{type(exc).__name__}: {exc}"
                    log(
                        f"ERROR: repair loop failed in round {round_} for {name} during Phase 3 ({detail}); "
                        "only that target was reset OPEN, with partial artifacts/history retained."
                    )
                    raise
                try:
                    self.clear_repair_phase3_snapshot(name)
                except OSError as cleanup_exc:
                    # Phase 3 already crossed its tokenized durable commit
                    # point. Never turn cleanup failure into repair failure:
                    # retain CONSUMED + snapshot so startup can finalize the
                    # exact commit and continue with the scoped result pass.
                    self.regenerate_ledger()
                    log(
                        f"ERROR: committed repair Phase 3 for {name}, but could not clear its durable snapshot "
                        f"({cleanup_exc}); CONSUMED state was retained for startup recovery."
                    )
                    raise
                repaired_names.append(name)
                phase3_targets.add(name)
                pending.remove(name)
                self.save_repair_loop_state(round_, pending)

            try:
                self.process_pending_repair_results(set(repaired_names))
            except BaseException as exc:
                self.regenerate_ledger()
                detail = f"exit {exc.code}" if isinstance(exc, SystemExit) else type(exc).__name__
                names = ", ".join(repaired_names) or "none"
                log(
                    f"ERROR: repair loop failed in round {round_} while processing current violations ({detail}); "
                    f"successful Phase 3 commits were retained for: {names}. "
                    "Rerun the pipeline; startup recovery will retry only unfinished current violations."
                )
                raise
            self.snapshot_confirmed_bugs(round_)
            self.regenerate_ledger()
            if self.repair_state_sig() == sig_before:
                if self.dry_run:
                    log(f"[DRY RUN] Repair state is unchanged after simulated round {round_}; leaving requests OPEN.")
                    return phase3_targets
                log(
                    f"ERROR: repair loop made no progress in round {round_} (no request changed); "
                    "OPEN requests were retained for retry."
                )
                raise SystemExit(1)

        self.regenerate_ledger()
        log(f"Repair loop resolved all requests after {round_} round(s).")
        return phase3_targets

    def snapshot_confirmed_bugs(self, round_: int) -> None:
        """Preserve each round's result: copy `confirmed-bugs.md` to
        `confirmed-bugs-round-N.md`. The latest also stays as `confirmed-bugs.md`
        for downstream Phase 4b."""
        if self.dry_run:
            return
        for n in self.extract_names():
            cb = Path(self.get_work_dir(n)) / "confirmed-bugs.md"
            if cb.is_file():
                (cb.parent / f"confirmed-bugs-round-{round_}.md").write_text(cb.read_text())

    def move_open_requests_to_deferred(self) -> int:
        """File legal OPEN requests under deferred/ after the cap is reached.

        The move is deliberately strict: CONSUMED requests stay in the active
        audit trail, while IN_REPAIR/malformed/unknown states are an execution
        error rather than exhaustion.  Existing destinations are rejected so a
        reused RR id can never overwrite historical evidence.
        """
        if self.dry_run:
            return 0

        self._assert_no_active_deferred_conflicts()

        moves: list[tuple[str, Path, Path]] = []
        invalid: list[tuple[Path, str]] = []
        for n in self.extract_names():
            dd = Path(self.repair_dir(n)) / "deferred"
            for f in self._rr_files(n):
                status = rr_status(f)
                if status == "OPEN":
                    moves.append((n, f, dd / f.name))
                elif status != "CONSUMED":
                    invalid.append((f, status))

        if invalid:
            detail = ", ".join(f"{f.name}={status or '<missing>'}" for f, status in invalid)
            log(f"ERROR: refusing to defer repair requests in non-OPEN states: {detail}")
            raise SystemExit(1)

        self._persist_defer_intent(moves)
        moved = self._complete_defer_intent()
        if moved != len(moves):
            raise RuntimeError(f"durable defer intent completed {moved} requests; expected {len(moves)}")

        # Statuses are already complete in each published destination. This
        # final reconciliation updates reports; if it fails, the next repair
        # loop startup repeats it idempotently from the authoritative directory.
        self.reconcile_deferred_state()
        return moved

    # ── final summary ──
    @staticmethod
    def _trace_coverage_lines(work_dir: Path) -> list[str]:
        """The totals of the trace-coverage audit, under the harness line, when the audit has them."""
        headline = output_contract.trace_coverage_headline(work_dir)
        return [f"  - {headline}"] if headline else []

    def _single_session_summary_lines(self, work_dir: Path) -> list[str]:
        """Phase 2-3 lines of a single-session run, judged by its required outputs only."""
        spec_dir = work_dir / "spec"
        required = output_contract.SPEC_FILES
        present = sum((work_dir / relative).is_file() for relative in required)
        if present == len(required):
            spec = f"OK ({present}/{len(required)} required files, base: {_wc_l(spec_dir / 'base.tla')} lines)"
        elif present:
            spec = f"INCOMPLETE ({present}/{len(required)} required files)"
        else:
            spec = "MISSING"
        harness_dir = work_dir / "harness"
        traces_dir = work_dir / "traces"
        if (harness_dir / "run.sh").is_file():
            trace_count = (
                len(list(traces_dir.rglob("*.ndjson"))) if traces_dir.is_dir() and not traces_dir.is_symlink() else 0
            )
            harness = f"OK (traces: {trace_count})" if trace_count else "WARN (run.sh written, no traces collected)"
        elif harness_dir.is_dir():
            harness = "INCOMPLETE (harness/ exists but no run.sh)"
        else:
            harness = "MISSING"
        report = spec_dir / "bug-report.md"
        if report.is_file() and report.stat().st_size > 0:
            validation = f"bug-report.md written ({_wc_l(report)} lines)"
        elif report.is_file():
            validation = "bug-report.md empty (check log)"
        else:
            validation = "MISSING (no bug-report.md)"
        return [
            f"- **Phase 2 (Spec Gen)**: {spec}",
            self._review_line("Spec Gen Review", spec_dir / "review-specgen.md"),
            f"- **Phase 2.5 (Harness)**: {harness}",
            *self._trace_coverage_lines(work_dir),
            f"- **Phase 3 (Validation)**: {validation}",
            self._review_line("Validation Review", spec_dir / "review-validation.md"),
        ]

    def generate_summary(self) -> None:
        names = self.extract_names()
        divider()
        log("PIPELINE SUMMARY")
        divider()

        if self.run_dir:
            # run-scoped artifacts live at the run root, next to pipeline.log
            pwd = str(self.run_dir)  # base for the Logs section's relative paths
            summary_file = self.run_dir / "pipeline-summary.md"
        else:
            pwd = str(_logical_cwd())  # bash $PWD, matching get_work_dir and the tee log dir
            summary_file = Path(pwd) / ".specular-output" / "pipeline-summary.md"
        summary_file.parent.mkdir(parents=True, exist_ok=True)
        # A single-session main session need not write the advisory files the
        # phased hand-offs require, so their absence is not reported here.
        advisory = self.orchestration == "single-session" and not output_contract.strict()
        out: list[str] = []
        out += ["# Specular Pipeline Summary", "", f"Generated: {_date_iseconds()}", "", "## Systems Processed", ""]

        for name in names:
            work_dir = Path(self.get_work_dir(name))
            spec_dir = work_dir / "spec"
            out += [f"### {name}", ""]

            brief = work_dir / "modeling-brief.md"
            if self.byom_path is not None:
                out.append("- **Phase 1 (Analysis)**: SKIPPED (BYOM)")
            elif brief.is_file():
                out.append(f"- **Phase 1 (Analysis)**: OK (modeling-brief: {_wc_l(brief)} lines)")
            else:
                out.append("- **Phase 1 (Analysis)**: MISSING")

            out.append(self._review_line("Analysis Review", work_dir / "review-analysis.md"))

            if self.confirm_first == "continue":
                sealed = confirm_first.summary(work_dir)
                out.append(f"- **Confirm first**: {sealed or 'MISSING (no sealed Scenario confirmation)'}")
            if self.confirm_first == "only":
                out.append("- **Phases 2–3 (Modeling)**: not part of this run (--confirm-first=only)")
            elif advisory:
                out += self._single_session_summary_lines(work_dir)
            else:
                spec_count = sum(
                    (spec_dir / f).is_file() for f in ("base.tla", "MC.tla", "Trace.tla", "instrumentation-spec.md")
                )
                if spec_count == 4:
                    out.append(
                        f"- **Phase 2 (Spec Gen)**: OK ({spec_count}/4 files, base: {_wc_l(spec_dir / 'base.tla')} lines)"
                    )
                elif spec_count > 0:
                    out.append(f"- **Phase 2 (Spec Gen)**: INCOMPLETE ({spec_count}/4 files)")
                else:
                    out.append("- **Phase 2 (Spec Gen)**: MISSING")

                out.append(self._review_line("Spec Gen Review", spec_dir / "review-specgen.md"))

                harness_dir = work_dir / "harness"
                traces_dir = work_dir / "traces"
                if (harness_dir / "run.sh").is_file():
                    # bash `find "$traces_dir" -name '*.ndjson'` (default -P) does not
                    # descend a symlinked start dir; is_dir() alone would follow it.
                    trace_count = (
                        len(list(traces_dir.rglob("*.ndjson")))
                        if traces_dir.is_dir() and not traces_dir.is_symlink()
                        else 0
                    )
                    instr_guide = "yes" if (harness_dir / "INSTRUMENTATION.md").is_file() else "no"
                    out.append(
                        f"- **Phase 2.5 (Harness)**: OK (traces: {trace_count}, INSTRUMENTATION.md: {instr_guide})"
                    )
                    out.extend(self._trace_coverage_lines(work_dir))
                elif harness_dir.is_dir():
                    out.append("- **Phase 2.5 (Harness)**: INCOMPLETE (harness/ exists but no run.sh)")
                else:
                    out.append("- **Phase 2.5 (Harness)**: MISSING")

                changelog = spec_dir / "changelog.md"
                if changelog.is_file() and changelog.stat().st_size > 0:
                    out.append(f"- **Phase 3 (Validation)**: changelog written ({_wc_l(changelog)} lines)")
                elif changelog.is_file():
                    out.append("- **Phase 3 (Validation)**: changelog empty (check log)")
                else:
                    out.append("- **Phase 3 (Validation)**: SKIPPED")

                out.append(self._review_line("Validation Review", spec_dir / "review-validation.md"))

            confirmed = work_dir / "confirmed-bugs.md"
            if confirmed.is_file() and confirmed.stat().st_size > 0:
                out.append(f"- **Phase 4a (Bug Confirmation)**: confirmed-bugs.md written ({_wc_l(confirmed)} lines)")
            elif confirmed.is_file():
                out.append("- **Phase 4a (Bug Confirmation)**: empty (check log)")
            else:
                out.append("- **Phase 4a (Bug Confirmation)**: SKIPPED")

            rr_files = self._rr_files(name)
            deferred_files = self._deferred_rr_files(name)
            rr_deferred = len(deferred_files)
            if rr_files or rr_deferred:
                rr_consumed = self._status_file_count(rr_files, "CONSUMED")
                rr_open = self._status_file_count(rr_files, "OPEN")
                rr_in_repair = self._status_file_count(rr_files, "IN_REPAIR")
                rr_invalid = len(rr_files) - rr_consumed - rr_open - rr_in_repair
                line = (
                    f"- **Repair loop**: {len(rr_files) + rr_deferred} request(s) — "
                    f"{rr_consumed} repaired, {rr_deferred} deferred, {rr_open} open"
                )
                if rr_in_repair:
                    line += f", {rr_in_repair} in repair"
                if rr_invalid:
                    line += f", {rr_invalid} invalid"
                out.append(line)

            severity = work_dir / "bug-severity.md"
            if severity.is_file() and severity.stat().st_size > 0:
                out.append(f"- **Phase 4b (Bug Classification)**: bug-severity.md written ({_wc_l(severity)} lines)")
            elif severity.is_file():
                out.append("- **Phase 4b (Bug Classification)**: empty (check log)")
            else:
                out.append("- **Phase 4b (Bug Classification)**: SKIPPED")

            out += ["", "**Logs:**"]
            # wart fix (step 7): the bash candidate list skipped the phase-2.5
            # and phase-3 agent logs (harness-gen.log, spec-validation.log)
            for log_file in (
                work_dir / "main.log",
                work_dir / "agent.log",
                work_dir / "review-analysis.log",
                work_dir / "spec-gen.log",
                spec_dir / "review-specgen.log",
                work_dir / "harness-gen.log",
                work_dir / "spec-validation.log",
                spec_dir / "quick-mc.log",
                spec_dir / "review-validation.log",
                work_dir / "bug-confirmation.log",
                work_dir / "bug-classification.log",
            ):
                if log_file.is_file():
                    size = subprocess.run(["du", "-h", str(log_file)], capture_output=True, text=True).stdout.split(
                        "\t"
                    )[0]
                    rel = str(log_file)
                    if rel.startswith(pwd + "/"):
                        rel = rel[len(pwd) + 1 :]
                    out.append(f"- `{rel}` ({size})")
            out.append("")

        content = "\n".join(out) + "\n"
        summary_file.write_text(content)
        sys.stdout.write(content)  # bash: cat "$summary_file"
        print()
        log(f"Summary written to: {summary_file}")

    @staticmethod
    def _review_line(label: str, path: Path) -> str:
        if path.is_file() and path.stat().st_size > 0:
            return f"- **{label}**: written ({_wc_l(path)} lines)"
        if path.is_file():
            return f"- **{label}**: empty (check log)"
        return f"- **{label}**: SKIPPED"

    @staticmethod
    def _status_file_count(files: list[Path], status: str) -> int:
        """Files whose status (as the state machine reads it: rr_status's
        25-line frontmatter window, exact token) equals `status`. Wart fix
        (step 7): the bash summary used `grep -lE '^status:[[:space:]]*X' |
        wc -l` — whole file, prefix match — so it could disagree with the
        repair loop's own reads (a buried `status:` line counted here but not
        there) and a botched CONSUMEDX counted as CONSUMED."""
        return sum(1 for f in files if rr_status(f) == status)

    def _selection_text(self, selection: AgentSelection) -> str:
        """An agent with the settings that apply to it; unknown values are left out."""
        details = [f"claude-alias={self.claude_alias}"] if selection.agent == "claude-code" else []
        for key, value in (
            ("model", selection.model),
            ("effort", selection.effort),
            ("codex-profile", selection.codex_profile),
        ):
            if value:
                details.append(f"{key}={value}")
        return f"{selection.agent}  ({', '.join(details)})" if details else selection.agent

    def print_run_header(self) -> None:
        print("╔══════════════════════════════════════════════════════════╗")
        print("║        Specular — Full Pipeline Runner                   ║")
        print("╚══════════════════════════════════════════════════════════╝")
        print()
        print(f"Targets:      {len(self.targets)}")
        print(f"Max parallel: {self._max_parallel_summary()}")
        print(f"Max turns:    {self.max_turns}")
        print(f"Policy retries: {self.policy_retries}")
        print(f"Transient resumes: {self.transient_resumes}")
        if self.agent_routing is None and self._restored_routes is None:
            default = self._agent_selection()
            model, effort = self._resolved_run_tuning(default)
            print(f"Agent:        {self._selection_text(AgentSelection(default.agent, model, effort))}")
        else:
            print(f"Agent config: {self.agent_config_path}")
            # Routes that share an agent, model and effort print on one line.
            grouped: dict[str, list[str]] = {}
            for route_name, selection in self._route_selections().items():
                if self.skip_reviews and route_name.startswith("review:"):
                    continue
                grouped.setdefault(self._selection_text(selection), []).append(route_name)
            for text, route_names in grouped.items():
                print(f"  {', '.join(route_names)}: {text}")
        memory_limit = self.tlc_memory_limit or os.environ.get(MEMORY_LIMIT_ENV) or "auto (80% available)"
        worker_limit = self.tlc_worker_limit or os.environ.get(WORKER_LIMIT_ENV) or "unbounded (report only)"
        print(f"TLC memory:   {memory_limit}")
        print(f"TLC workers:  {worker_limit}")
        if self.guidance_path is not None:
            print(f"Guidance:     {self.guidance_path}")
        if self.byom_path is not None:
            print(f"BYOM input:   {self.byom_path}")
        if self.ci_init:
            print("CI mode:      initialization (registration does not imply verified coverage)")
        if self.confirm_first == "only":
            print("Workflow:     confirm first, only (Scenario confirmation; no model phases)")
        elif self.confirm_first == "continue":
            print("Workflow:     confirm first, continue (Scenario confirmation, then the model phases)")
        if self.run_dir:
            print(f"Run:          {self.run_id}  ({self.run_dir})")
        print()
        print(
            f"Skip phases:  analysis={_b(self.skip_analysis)} specgen={_b(self.skip_specgen)}"
            f" harness={_b(self.skip_harness)} validation={_b(self.skip_validation)}"
            f" confirmation={_b(self.skip_confirmation)} classification={_b(self.skip_classification)}"
            f" reviews={_b(self.skip_reviews)}"
        )
        cap = "unlimited" if self.max_repair_rounds == "0" else self.max_repair_rounds
        print(f"Repair loop:  skip={_b(self.skip_repair_loop)} global_cap={cap}")
        print()

    # ── main (runs inside the tee) ──
    def main(self) -> int:
        if self.orchestration == "single-session":
            from specular.single_session import SingleSessionRun

            return SingleSessionRun(self).main()
        self.print_run_header()

        self.validate_agent_adapter()

        names = self.extract_names()

        # If running a single target, cd into its case-study directory so that
        # downstream scripts (which use $PWD/.specular-output) write into the
        # case study's own directory instead of polluting the repo root.
        # Isolated runs never cd — outputs go to the run root regardless.
        if len(self.targets) == 1:
            if not names:
                # bash died here (`names[0]: unbound variable` under set -u):
                # fail fast before any phase runs on a nameless target.
                log(f"ERROR: no target name parsed from '{self.targets[0]}', aborting")
                raise SystemExit(1)
            if not self.run_dir:
                # string concat like the bash — a pathlib join would let an absolute
                # name discard the case-studies prefix and cd anywhere
                case_dir = Path(f"{SPECULAR_ROOT}/case-studies/{names[0]}")
                if case_dir.is_dir():
                    os.chdir(case_dir)
                    os.environ["PWD"] = str(case_dir)  # bash cd exports the new $PWD
                    log(f"Single target: cd to {case_dir}")

        self.stage_guidance(names)

        self.prepare_source_snapshots(names)
        self.prepare_persistent_findings(names)
        if self.ci_init:
            self._ci_init_source_before = self._ci_source_state(names[0])
        self.initialize_resource_summaries(names)

        start_time = int(time.time())

        if self._manual_resume_phase is not None and self._manual_resume_phase.startswith("review:"):
            review_phase = self._manual_resume_phase.split(":", 1)[1]
            if review_phase not in {"analysis", "specgen", "validation"}:
                log(f"ERROR: invalid interrupted review phase {review_phase!r}")
                raise SystemExit(1)
            log(f"Restoring interrupted {review_phase} review before continuing the pipeline")
            resource_phase = {
                "analysis": "phase1",
                "specgen": "phase2",
                "validation": "phase3",
            }[review_phase]
            with self.resource_phase(resource_phase, names):
                self.run_review(review_phase, names, force=True)
            self._manual_resume_phase = None

        # Recover before Phase 1/2/2.5 can mutate the artifacts that the
        # snapshot token commits. Skip flags control later work, never whether
        # durable crash state is reconciled.
        recovered_phase3_commits = self.prepare_repair_state()
        self.refresh_output_indexes()
        upstream_all_skipped = self.skip_analysis and self.skip_specgen and self.skip_harness

        # A committed repair result is bound to the exact Phase-3 findings
        # checkpoint. Finish that scoped result pass before any upstream phase
        # can mutate its source/spec artifacts.
        resumed_repair = False
        phase3_targets = set(recovered_phase3_commits)
        if recovered_phase3_commits and (self.skip_confirmation or self.skip_repair_loop):
            disabled = "--skip-confirmation" if self.skip_confirmation else "--skip-repair-loop"
            log(
                f"ERROR: cannot use {disabled} while a committed repair result is pending; "
                "resume once without that flag so its exact findings can be reconciled."
            )
            raise SystemExit(1)
        if recovered_phase3_commits:
            log("Resuming committed repair result before upstream phases")
            with self.resource_phase("phase4a", names):
                phase3_targets = self.run_repair_loop(prepared_commits=recovered_phase3_commits)
            resumed_repair = True

        if not self.skip_analysis:
            with self.resource_phase("phase1", names):
                self.wait_for_phase_quota("analyze")
                self.run_phase1_analysis()
                self.prepare_persistent_findings(names)
                self.run_review("analysis", names)
        else:
            log("Skipping Phase 1 (--skip-analysis)")

        if self.confirm_first == "continue":
            self.run_confirm_first_stage(names)
        elif self.confirm_first == "only":
            log("Confirm first (only): Phases 2, 2.5, and 3 and the repair loop are not part of this run")

        if not self.skip_specgen:
            with self.resource_phase("phase2", names):
                self.wait_for_phase_quota("specgen")
                self.run_phase2_specgen()
                self.run_review("specgen", names)
        elif self.confirm_first != "only":
            log("Skipping Phase 2 (--skip-specgen)")

        if not self.skip_harness:
            with self.resource_phase("phase2_5", names):
                self.wait_for_phase_quota("harness")
                self.run_phase2_5_harness()
        elif self.confirm_first != "only":
            log("Skipping Phase 2.5 (--skip-harness)")

        # Resume OPEN repairs before ordinary Phase 3. An unfinished Phase 4
        # conversation must settle first because it owns the active session.
        if (
            not resumed_repair
            and not self.skip_confirmation
            and not self.skip_repair_loop
            and self._manual_resume_phase != "bug_confirmation"
            and self.has_open_repair_requests()
        ):
            log("Resuming pending repair requests before the ordinary Phase 3 pass")
            with self.resource_phase("phase4a", names):
                phase3_targets = self.run_repair_loop(prepared_commits=set())
            resumed_repair = True

        current_targets = set(names)
        phase3_covered = (
            bool(current_targets)
            and upstream_all_skipped
            and phase3_targets == current_targets
            and not self.has_open_repair_requests()
        )
        normal_phase3_ran = False
        if not self.skip_validation and not phase3_covered:
            with self.resource_phase("phase3", names):
                self.wait_for_phase_quota("validate")
                self.run_phase3_validation()
                self.run_review("validation", names)
            normal_phase3_ran = True
        elif phase3_covered:
            source = "resumed repair loop" if resumed_repair else "recovered committed repairs"
            log(f"Ordinary Phase 3 covered for every target by the {source}")
        elif self.confirm_first != "only":
            log("Skipping Phase 3 (--skip-validate)")

        # A scoped repair result covers only its own target, not the whole
        # batch. Reuse that coverage only while upstream artifacts are
        # unchanged; fresh ordinary validation also needs fresh confirmation.
        phase4_covered_targets = (
            phase3_targets if resumed_repair and upstream_all_skipped and not normal_phase3_ran else set()
        )
        confirmation_names = [name for name in names if name not in phase4_covered_targets]
        phase4_covered = bool(phase4_covered_targets) and not confirmation_names
        fresh_phase4_ran = False
        if not self.skip_confirmation and confirmation_names:
            with self.resource_phase("phase4a", confirmation_names):
                self.wait_for_phase_quota("confirm")
                if confirmation_names == names:
                    self.run_phase4_confirmation()
                else:
                    self.run_phase4_confirmation_for(confirmation_names)
                fresh_phase4_ran = True
                if not self.skip_repair_loop:
                    self.run_repair_loop()
                elif self.confirm_first != "only":
                    log("Skipping repair loop (--skip-repair-loop)")
        elif self.skip_confirmation:
            log("Skipping Phase 4a (--skip-confirmation)")
        else:
            log("Initial Phase 4 completed by the resumed repair loop")

        if not fresh_phase4_ran and self.skip_repair_loop and self.confirm_first != "only":
            log("Skipping repair loop (--skip-repair-loop)")

        if fresh_phase4_ran or phase4_covered:
            self.persist_findings(names)

        if not self.skip_classification:
            with self.resource_phase("phase4b", names):
                self.wait_for_phase_quota("classify")
                self.run_phase4b_classification()
        else:
            log("Skipping Phase 4b (--skip-classification)")

        if not self.dry_run and self.run_dir is not None:
            try:
                active = resumelib.active_entries(self.run_dir)
            except resumelib.ResumeError as exc:
                log(f"ERROR: cannot verify completed conversation state: {exc}")
                return 1
            if active:
                phases = ", ".join(sorted({str(entry.get("phase")) for entry in active}))
                log(f"ERROR: pipeline cannot complete with unfinished conversation(s) in {phases}")
                return 1

        self.generate_summary()
        self._complete_resource_summaries(names)
        self.refresh_output_indexes()

        elapsed = int(time.time()) - start_time
        print()
        log(f"Pipeline completed in {elapsed // 60}m {elapsed % 60}s")
        return 0


def _invocation_boundary(invocation_id: str, status: str) -> str:
    timestamp = time.strftime("%Y-%m-%d %H:%M:%S UTC", time.gmtime())
    return f"=== Pipeline invocation {invocation_id}: {status} at {timestamp} ==="


def main(argv: list[str]) -> int:
    rename_check.exit_on_legacy_settings()
    # bash echo flushed per line; python block-buffers when stdout is a pipe
    # (everything below runs through the tee), which would hold progress lines
    # in the buffer for the hours a phase blocks.
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(line_buffering=True)

    if "--incremental" in argv or any(arg.startswith("--ci-dir=") for arg in argv):
        from specular.ci_workflow import CIPipeline

        p: Pipeline = CIPipeline()
    else:
        p = Pipeline()
    rc = p.parse_args(argv)
    if rc is not None:
        # --help / unknown option exit before the tee starts, like the bash
        # top-level parse: no .specular-output/, no pipeline.log.
        return rc
    if p.should_confirm_without_guidance_before_resolve() and not p.confirm_without_guidance():
        return 1
    rc = p.resolve_run_dir(acquire_lock=True)
    if rc is not None:
        return rc  # invalid --run-id: pre-tee exit, like the option errors

    if p.run_dir:
        # isolated: the log is a run-scoped artifact, it lives at the run root
        log_path = p.run_dir / "pipeline.log"
    else:
        # bash bottom line: mkdir -p "$PWD/.specular-output"; main 2>&1 | tee .../pipeline.log
        # The log lands in the LAUNCH cwd — main's single-target cd happens later,
        # after the tee is already open.
        out_dir = _logical_cwd() / ".specular-output"
        out_dir.mkdir(parents=True, exist_ok=True)
        log_path = out_dir / "pipeline.log"
    p.pipeline_log_path = log_path
    invocation_id = os.environ[resumelib.INVOCATION_ENV] if p.run_dir else secrets.token_hex(16)
    tee = subprocess.Popen(["tee", "-a", str(log_path)], stdin=subprocess.PIPE)
    assert tee.stdin is not None  # stdin=PIPE
    tee_in = tee.stdin
    terminal_stdout = os.fdopen(os.dup(1), "w", encoding="utf-8", errors="surrogateescape")
    sys.stdout.flush()
    sys.stderr.flush()
    os.dup2(tee_in.fileno(), 1)  # fd-level: phase subprocesses inherit the tee
    os.dup2(tee_in.fileno(), 2)
    try:
        print("\n" + _invocation_boundary(invocation_id, "started"))
        for notice in p.resume_notices:
            log(notice)
        code = p.main()
    except SystemExit as e:
        code = e.code if isinstance(e.code, int) else 1
    except BaseException as e:
        # Print while fd 2 still feeds the tee: after the finally below it is
        # /dev/null, and an escaping exception would die with no diagnostics
        # anywhere. bash `set -e` left the failing command's stderr in the log.
        traceback.print_exc()
        code = 130 if isinstance(e, KeyboardInterrupt) else 1  # 128+SIGINT, like bash
    finally:
        try:
            p.finalize_source_snapshots()
        except BaseException as e:
            traceback.print_exc()
            if code == 0:
                code = 130 if isinstance(e, KeyboardInterrupt) else 1
        try:
            p.refresh_resource_summaries()
        except BaseException:
            # Resource summaries are derived output and must not mask the run.
            traceback.print_exc()
        try:
            p.refresh_output_indexes()
        except BaseException:
            # Navigation is a disposable view and must never mask the pipeline's
            # original exit status, including on an interrupted cleanup path.
            traceback.print_exc()
        sys.stdout.flush()
        sys.stderr.flush()
        # release every write end of the pipe before waiting, or tee never EOFs
        devnull = os.open(os.devnull, os.O_WRONLY)
        os.dup2(devnull, 1)
        os.dup2(devnull, 2)
        os.close(devnull)
        tee_in.close()
        # bash pipefail: the pipeline's status is the rightmost command to exit
        # non-zero, so a failing tee (unwritable/full log) wins even when main
        # also failed — verified: `set -o pipefail; (exit 2)|(exit 1)` exits 1.
        tee_rc = tee.wait()
        result_index: Path | None = None
        with contextlib.suppress(BaseException):
            # tee creates the log asynchronously. Refresh once more after EOF so
            # even an immediate pipeline failure gets a Troubleshooting link.
            result_index = p.refresh_output_indexes()
        if tee_rc != 0:
            code = tee_rc
        if p.ci_init and not p.dry_run:
            try:
                baseline = p.finalize_ci_initialization(code)
                message = (
                    f"CI baseline saved (UNVERIFIED): {baseline}"
                    if baseline is not None
                    else "CI baseline not registered: no readable reference model was produced; run outputs were retained."
                )
                print(message, file=terminal_stdout, flush=True)
                result_index = p.refresh_output_indexes()
            except (OSError, ci_init.CIInitError) as exc:
                print(f"CI baseline registration failed: {exc}", file=terminal_stdout, flush=True)
                if code == 0:
                    code = 1
        try:
            ci_message, code = p.finalize_ci_run(code)
            if ci_message is not None:
                print(ci_message, file=terminal_stdout, flush=True)
        except Exception as exc:
            print(f"CI state was not updated: {exc}", file=terminal_stdout, flush=True)
            if code == 0:
                code = 1
        try:
            boundary = _invocation_boundary(invocation_id, f"finished (exit {code})")
            if tee_rc == 0:
                try:
                    with log_path.open("a", encoding="utf-8") as log_stream:
                        log_stream.write("\n" + boundary + "\n")
                except OSError as exc:
                    with contextlib.suppress(OSError, UnicodeError):
                        print(f"WARNING: cannot append pipeline log: {exc}", file=terminal_stdout, flush=True)
            with contextlib.suppress(OSError, UnicodeError):
                print(boundary, file=terminal_stdout, flush=True)
            if code == 0 and result_index is not None:
                with contextlib.suppress(OSError, UnicodeError):
                    print(
                        f"\nView all results: {result_index} (final reports are listed at the top).",
                        file=terminal_stdout,
                        flush=True,
                    )
        finally:
            with contextlib.suppress(OSError, UnicodeError):
                terminal_stdout.close()
            p._release_run_lock()
    return code


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
__SPECULAR_FILE_END__
cat > 'src/specular/policy_recovery.py' <<'__SPECULAR_FILE_END__'
#!/usr/bin/env python3
"""Escalating recovery after a provider content-policy stop.

After each policy block, one logical agent turn takes the next step of a fixed
ladder: continue the same native session (up to ``SESSION_CONTINUATIONS``
times), compact that session and continue (up to ``SESSION_COMPACTIONS``
times), then start a fresh conversation from the workspace. A fresh
conversation restarts the ladder. From the second fresh conversation on, its
prompt carries one of the research-context notes under ``prompts/policy``.

Every step spends one unit of the ``--policy-retries`` budget, except a
compaction that fails before the agent starts: the turn then moves straight to
a fresh conversation on that unit. Recovery also stops early when two fresh
conversations in a row leave the workspace unchanged.

Run as a script, this module is the ``compact-then-run`` wrapper: it compacts
the native session recorded in a resume-state file and, only if compaction
completed, runs the adapter command given after ``--``.
"""

from __future__ import annotations

import enum
import fnmatch
import json
import os
import subprocess
import sys
from collections.abc import Callable, Iterable, Mapping, Sequence
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any

if __package__ in (None, ""):
    sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

from specular import progress
from specular.adapters.utils.policy import POLICY_BLOCKED_RC
from specular.prompts import render

SESSION_CONTINUATIONS = 5
SESSION_COMPACTIONS = 2
RESEARCH_CONTEXT_FIRST_CONVERSATION = 2
RESEARCH_CONTEXT_VARIANTS = 3
STALLED_CONVERSATION_LIMIT = 2
# Adapters with a native compactor (native_compaction.compact).
COMPACTION_AGENTS = frozenset({"claude-code", "codex", "copilot-cli", "opencode", "pi"})
# Workspace files Specular itself rewrites; they never show agent progress.
SPECULAR_OWNED_FILES = ("index.md", "summary.md")
COMPACTION_RECEIPT_SUFFIX = ".policy-compaction.json"
COMPACTION_LOG_SUFFIX = ".policy-compaction.log"

CURSOR_FIELDS = (
    "policy_conversation",
    "policy_continuations",
    "policy_compactions",
    "policy_stalled",
)


class Step(enum.Enum):
    CONTINUE = "continue"
    COMPACT = "compact"
    FRESH = "fresh"


Snapshot = dict[str, tuple[int, int]]


@dataclass
class Ladder:
    """Position of one logical turn on the recovery ladder."""

    conversation: int = 0  # fresh conversations started by recovery; 0 = the original
    continuations: int = 0  # same-session continuations in the current conversation
    compactions: int = 0  # compaction steps in the current conversation
    stalled: int = 0  # consecutive fresh conversations that changed no workspace file
    fresh_pending: bool = False  # a fresh conversation has no native session yet
    # Workspace state when the current fresh conversation began. Process-local:
    # after a restart the conversation's progress is unknown and counts as made.
    baseline: Snapshot | None = field(default=None, repr=False, compare=False)

    @classmethod
    def from_cursor(cls, cursor: Mapping[str, Any] | object) -> Ladder:
        def number(key: str) -> int:
            value = getattr(cursor, key, None) if not isinstance(cursor, Mapping) else cursor.get(key)
            return value if isinstance(value, int) and not isinstance(value, bool) and value >= 0 else 0

        pending = (
            getattr(cursor, "policy_fresh_pending", False)
            if not isinstance(cursor, Mapping)
            else cursor.get("policy_fresh_pending", False)
        )
        return cls(
            conversation=number("policy_conversation"),
            continuations=number("policy_continuations"),
            compactions=number("policy_compactions"),
            stalled=number("policy_stalled"),
            fresh_pending=pending is True,
        )

    def cursor(self) -> dict[str, int | bool]:
        return {
            "policy_conversation": self.conversation,
            "policy_continuations": self.continuations,
            "policy_compactions": self.compactions,
            "policy_stalled": self.stalled,
            "policy_fresh_pending": self.fresh_pending,
        }

    def plan(
        self,
        *,
        spent: int,
        budget: int,
        session: bool,
        can_compact: bool,
        snapshot: Callable[[], Snapshot],
    ) -> Step | None:
        """The next step after a policy block, or None when recovery ends.

        ``spent`` counts budget units already used by this logical turn.
        Leaving a fresh conversation records whether it changed the workspace.
        """
        if spent >= budget:
            return None
        if self.continuations < SESSION_CONTINUATIONS:
            return Step.CONTINUE
        if session and can_compact and self.compactions < SESSION_COMPACTIONS:
            return Step.COMPACT
        if self.conversation > 0:
            changed = True if self.baseline is None else snapshot() != self.baseline
            self.stalled = 0 if changed else self.stalled + 1
            if self.stalled >= STALLED_CONVERSATION_LIMIT:
                return None
        return Step.FRESH

    def stalled_out(self) -> bool:
        return self.stalled >= STALLED_CONVERSATION_LIMIT

    def begin(self, step: Step, baseline: Snapshot | None = None) -> None:
        if step is Step.CONTINUE:
            self.continuations += 1
        elif step is Step.COMPACT:
            self.compactions += 1
        else:
            self.conversation += 1
            self.continuations = 0
            self.compactions = 0
            self.fresh_pending = True
            self.baseline = baseline

    def compaction_failed(self) -> None:
        """A failed compaction is not retried in the same conversation."""
        self.compactions = SESSION_COMPACTIONS

    def research_context(self) -> str:
        """The research-context note for the current conversation, or ""."""
        if self.conversation < RESEARCH_CONTEXT_FIRST_CONVERSATION:
            return ""
        variant = (self.conversation - RESEARCH_CONTEXT_FIRST_CONVERSATION) % RESEARCH_CONTEXT_VARIANTS + 1
        return "\n\n" + render(f"policy/research-context-{variant}").strip() + "\n"

    def research_variant(self) -> int | None:
        if self.conversation < RESEARCH_CONTEXT_FIRST_CONVERSATION:
            return None
        return (self.conversation - RESEARCH_CONTEXT_FIRST_CONVERSATION) % RESEARCH_CONTEXT_VARIANTS + 1


def can_compact(adapter_name: str) -> bool:
    return adapter_name in COMPACTION_AGENTS


def step_label(step: Step, ladder: Ladder) -> str:
    """How a launch line describes the step the ladder is about to take."""
    if step is Step.CONTINUE:
        return f"continuing the same session ({ladder.continuations + 1}/{SESSION_CONTINUATIONS})"
    if step is Step.COMPACT:
        return f"compacting the session before continuing ({ladder.compactions + 1}/{SESSION_COMPACTIONS})"
    label = f"starting fresh conversation {ladder.conversation + 1}"
    upcoming = Ladder(conversation=ladder.conversation + 1)
    variant = upcoming.research_variant()
    return label + (f" with research context {variant}" if variant is not None else "")


def compaction_receipt(log_file: Path) -> Path:
    """The pseudo path whose per-attempt archives hold compaction receipts."""
    return log_file.with_suffix(COMPACTION_RECEIPT_SUFFIX)


def compaction_log(log_file: Path) -> Path:
    return log_file.with_suffix(COMPACTION_LOG_SUFFIX)


def compaction_completed(receipt: Path) -> bool:
    try:
        document = json.loads(receipt.read_text())
    except (OSError, ValueError):
        return False
    return isinstance(document, dict) and document.get("status") == "completed"


def workspace_snapshot(roots: Sequence[Path], runtime_files: Iterable[Path]) -> Snapshot:
    """Agent-visible workspace files under ``roots``, keyed by root and path.

    Hidden paths, Specular's own runtime files, their per-attempt archives,
    and the human index/summary pages are excluded: none of them shows agent
    progress.
    """
    runtime = [Path(path) for path in runtime_files]
    snapshot: Snapshot = {}
    for index, root in enumerate(roots):
        patterns: list[str] = list(SPECULAR_OWNED_FILES)
        for path in runtime:
            try:
                relative = path.relative_to(root)
            except ValueError:
                continue
            patterns.append(relative.as_posix())
            archive = relative.with_name(f"{relative.stem}.attempt-*{relative.suffix}")
            patterns.append(archive.as_posix())
        for relative, stamp in progress.workspace_snapshot(root, set()).items():
            name = relative.as_posix()
            if any(fnmatch.fnmatchcase(name, pattern) for pattern in patterns):
                continue
            snapshot[f"{index}/{name}"] = stamp
    return snapshot


def compact_command(
    command: Sequence[str],
    *,
    adapter_name: str,
    resume_state: Path,
    receipt: Path,
    claude_alias: str,
    usage: Path,
    root: Path,
) -> list[str]:
    """Wrap an adapter command so it runs only after the session is compacted."""
    tools = root / "tools" / "context_control"
    python = tools / ".venv" / "bin" / "python"
    return [
        sys.executable,
        str(Path(__file__).resolve()),
        "compact-then-run",
        f"--agent={adapter_name}",
        f"--resume-state={resume_state}",
        f"--receipt={receipt}",
        f"--claude-alias={claude_alias}",
        f"--usage={usage}",
        f"--compactor={tools / 'compact.py'}",
        f"--python={python if python.is_file() else sys.executable}",
        "--",
        *command,
    ]


def _write_receipt(path: Path, document: dict[str, Any]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    temporary = path.with_name(f".{path.name}.tmp")
    temporary.write_text(json.dumps(document, indent=2, sort_keys=True) + "\n")
    os.replace(temporary, path)


def _merge_usage(agent: str, usage: Path, resume_state: Path, receipt: dict[str, Any]) -> None:
    """Add the compaction's own usage to the invocation that followed it."""
    from specular.context_runner import compaction_usage, publish_usage
    from specular.resource_summary import UsageRecord, _parse_usage_file

    work = Path(os.environ.get("SPECULAR_WORK_DIR") or usage.parent)
    try:
        session_id = json.loads(resume_state.read_text()).get("session_id")
    except (OSError, ValueError, AttributeError):
        session_id = None
    record = _parse_usage_file(work, usage) if usage.is_file() else None
    records: list[UsageRecord | None] = [record]
    # Codex reports context size for a compaction, not billable usage.
    records.append(None if agent == "codex" else compaction_usage(agent, receipt))
    publish_usage(usage, agent, session_id if isinstance(session_id, str) else None, records)


def compact_then_run(argv: list[str]) -> int:
    if "--" not in argv:
        print("policy recovery: missing adapter command", file=sys.stderr)
        return 2
    split = argv.index("--")
    options = dict(arg[2:].split("=", 1) for arg in argv[:split] if arg.startswith("--") and "=" in arg)
    command = argv[split + 1 :]
    required = ("agent", "resume-state", "receipt", "usage", "compactor", "python")
    if not command or any(not options.get(key) for key in required):
        print("policy recovery: incomplete compact-then-run options", file=sys.stderr)
        return 2
    from specular.resumelib import inherited_run_lock_fds

    receipt = Path(options["receipt"])
    resume_state = Path(options["resume-state"])
    receipt.unlink(missing_ok=True)
    env = {**os.environ, "SPECULAR_PHASE": "context_compaction"}
    env.pop("SPECULAR_ACTIVITY_LOG", None)
    print(f"Context compaction after a policy stop: {options['agent']}", flush=True)
    try:
        with receipt.with_suffix(".log").open("w") as output:
            subprocess.call(
                [
                    options["python"],
                    options["compactor"],
                    str(resume_state),
                    str(receipt),
                    options.get("claude-alias", ""),
                ],
                env=env,
                stdout=output,
                stderr=subprocess.STDOUT,
                pass_fds=inherited_run_lock_fds(),
            )
    except OSError as exc:
        _write_receipt(receipt, {"status": "failed", "error": str(exc)})
    try:
        document = json.loads(receipt.read_text())
    except (OSError, ValueError):
        document = {"status": "failed", "error": "Native compactor returned no receipt"}
        _write_receipt(receipt, document)
    if not isinstance(document, dict):
        document = {"status": "failed", "error": "Native compactor returned an invalid receipt"}
        _write_receipt(receipt, document)
    status = document.get("status", "failed")
    if status != "completed":
        note = str(document.get("error") or "").replace("\n", " ")[:240]
        print(f"Context compaction {status}; the agent was not started" + (f" ({note})" if note else ""), flush=True)
        return POLICY_BLOCKED_RC
    print("Context compaction completed; continuing the same session.", flush=True)
    rc = subprocess.call(command, pass_fds=inherited_run_lock_fds())
    try:
        _merge_usage(options["agent"], Path(options["usage"]), resume_state, document)
    except (OSError, ValueError) as exc:
        print(f"WARNING: cannot record compaction usage: {exc}", file=sys.stderr)
    return rc


def main(argv: list[str]) -> int:
    if argv[:1] == ["compact-then-run"]:
        return compact_then_run(argv[1:])
    print("usage: policy_recovery.py compact-then-run [options] -- ADAPTER [args...]", file=sys.stderr)
    return 2


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
__SPECULAR_FILE_END__
cat > 'src/specular/progress.py' <<'__SPECULAR_FILE_END__'
"""Portable progress reporting for Specular agent processes."""

from __future__ import annotations

import contextlib
import os
import stat
import subprocess
import time
from dataclasses import dataclass
from pathlib import Path

from specular.adapters.utils import event_stream
from specular.adapters.utils.text import summary


@dataclass(frozen=True)
class ProgressConfig:
    poll_seconds: float = 1.0
    change_report_seconds: float = 5.0
    status_after_seconds: float = 60.0
    status_repeat_seconds: float = 300.0


@dataclass
class RunningAgent:
    name: str
    proc: subprocess.Popen[bytes]
    work_dir: Path
    log: Path
    activity_log: Path
    ignored: set[Path]
    reported_snapshot: dict[Path, tuple[int, int]]
    log_stamp: tuple[int, int] | None
    activity_stamp: tuple[int, int] | None
    adapter_name: str
    last_change_report_at: float = 0.0
    last_output_report_at: float = 0.0
    reported_output: bool = False
    reported_sustained_output: bool = False
    activity_offset: int = 0
    activity_buffer: str = ""
    activity_started: bool = False
    last_event: str = ""
    target: str = ""
    attempt: int = 1
    policy_attempt: int = 0
    transient_attempt: int = 0
    invocation_attempt: int = 1
    resume_state: Path | None = None
    # Policy-recovery step this invocation took ("" outside recovery), its
    # compaction receipt, and whether a policy stop is followed by a retry.
    policy_step: str = ""
    policy_receipt: Path | None = None
    policy_retry: bool = False


def enabled() -> bool:
    return os.environ.get("SPECULAR_PROGRESS", "").lower() not in {"0", "false", "no", "off"}


def file_stamp(path: Path) -> tuple[int, int] | None:
    with contextlib.suppress(OSError):
        st = path.stat()  # one stat, not stat() + is_file(): this runs per file per poll
        if stat.S_ISREG(st.st_mode):
            return st.st_mtime_ns, st.st_size
    return None


def workspace_snapshot(work_dir: Path, ignored: set[Path]) -> dict[Path, tuple[int, int]]:
    """Observable deliverables in an agent workspace, keyed by relative path."""
    snapshot: dict[Path, tuple[int, int]] = {}
    if not work_dir.is_dir():
        return snapshot
    try:
        for path in work_dir.rglob("*"):
            with contextlib.suppress(OSError):
                rel = path.relative_to(work_dir)
                if rel in ignored or any(part.startswith(".") for part in rel.parts):
                    continue
                stamp = file_stamp(path)
                if stamp is not None:
                    snapshot[rel] = stamp
    except OSError:
        pass
    return snapshot


def _ts() -> str:
    return time.strftime("%H:%M:%S")


def _changes(before: dict[Path, tuple[int, int]], after: dict[Path, tuple[int, int]]) -> list[tuple[str, Path]]:
    changes: list[tuple[str, Path]] = []
    for path in sorted(after, key=lambda p: p.as_posix()):
        if path not in before:
            changes.append(("created", path))
        elif before[path] != after[path]:
            changes.append(("updated", path))
    for path in sorted(before.keys() - after.keys(), key=lambda p: p.as_posix()):
        changes.append(("removed", path))
    return changes


def _safe_path(path: Path) -> str:
    """The agent picks these names, and they end up on the user's terminal —
    sanitize them exactly like every other agent-controlled string."""
    return summary(path.as_posix(), 120)


def _describe_changes(changes: list[tuple[str, Path]]) -> str:
    if len(changes) == 1:
        action, path = changes[0]
        return f"{action} {_safe_path(path)}"
    paths = ", ".join(_safe_path(path) for _, path in changes[:3])
    more = f" (+{len(changes) - 3} more)" if len(changes) > 3 else ""
    return f"changed {len(changes)} files: {paths}{more}"


def _read_events(agent: RunningAgent, finished: bool) -> list[str]:
    try:
        size = agent.activity_log.stat().st_size
        if not agent.activity_started or size < agent.activity_offset:
            agent.activity_offset = 0
            agent.activity_buffer = ""
            agent.activity_started = True
        with agent.activity_log.open("rb") as stream:
            stream.seek(agent.activity_offset)
            data = stream.read()
        agent.activity_offset += len(data)
    except OSError:
        return []
    if not data and not (finished and agent.activity_buffer):
        return []

    chunks = (agent.activity_buffer + data.decode(errors="replace")).split("\n")
    agent.activity_buffer = chunks.pop()
    if finished and agent.activity_buffer:
        chunks.append(agent.activity_buffer)
        agent.activity_buffer = ""
    return event_stream.parse_events(agent.adapter_name, chunks)


def _report_output_state(agent: RunningAgent, now: float, printed_event: bool, config: ProgressConfig) -> None:
    if printed_event:
        agent.reported_output = True
        agent.reported_sustained_output = False
        agent.last_output_report_at = now
    elif not agent.reported_output:
        print(f"[{_ts()}] {agent.name}: agent output is active")
        agent.reported_output = True
        agent.last_output_report_at = now
    elif (not agent.reported_sustained_output and now - agent.last_output_report_at >= config.status_after_seconds) or (
        agent.reported_sustained_output and now - agent.last_output_report_at >= config.status_repeat_seconds
    ):
        print(f"[{_ts()}] {agent.name}: agent output is still active")
        agent.reported_sustained_output = True
        agent.last_output_report_at = now


def report(running: list[RunningAgent], config: ProgressConfig) -> None:
    now = time.monotonic()
    for agent in running:
        finished = agent.proc.poll() is not None
        snapshot = workspace_snapshot(agent.work_dir, agent.ignored)

        activity_stamp = file_stamp(agent.activity_log)
        activity_changed = activity_stamp != agent.activity_stamp
        printed_event = False
        if activity_changed or (finished and agent.activity_buffer):
            agent.activity_stamp = activity_stamp
            for event in _read_events(agent, finished):
                if not event or event == agent.last_event:
                    continue
                print(f"[{_ts()}] {agent.name}: {event}")
                agent.last_event = event
                printed_event = True

        log_stamp = file_stamp(agent.log)
        log_changed = log_stamp != agent.log_stamp
        if log_changed:
            agent.log_stamp = log_stamp

        if not finished and (activity_changed or log_changed or printed_event):
            _report_output_state(agent, now, printed_event, config)

        reportable_changes = _changes(agent.reported_snapshot, snapshot)
        if reportable_changes and (
            not agent.last_change_report_at
            or now - agent.last_change_report_at >= config.change_report_seconds
            or finished
        ):
            print(f"[{_ts()}] {agent.name}: {_describe_changes(reportable_changes)}")
            agent.reported_snapshot = snapshot
            agent.last_change_report_at = now
__SPECULAR_FILE_END__
cat > 'src/specular/prompts/__init__.py' <<'__SPECULAR_FILE_END__'
"""Externalized agent-prompt templates for the Specular phases.

Prompts live as markdown files under this package (e.g. `confirmation/reproduce.md`),
NOT inline in the phase code, so they can be edited and reviewed without touching
Python. Placeholders are `{{name}}`; the double-brace delimiter avoids clashing
with the literal `{`/`}` in JSON examples that `str.format` would choke on. A
placeholder present in the template without a matching substitution is an error;
placeholder-looking text supplied as data remains literal.

Templates are addressed by their path under this dir without the extension:
`render("confirmation/reproduce", finding_id=...)` reads `confirmation/reproduce.md`.
"""

from __future__ import annotations

import re
from pathlib import Path

PROMPTS_DIR = Path(__file__).resolve().parent
_PLACEHOLDER = re.compile(r"\{\{(\w+)\}\}")


def render(template: str, **subs: str) -> str:
    """Read `<template>.md` under this package and replace every `{{key}}` with subs[key].

    Substitutions are performed in one pass.  Placeholder-looking text inside a
    value is data, not another template fragment, and is therefore never
    expanded (or reported as an unfilled template placeholder).

    Raises KeyError if the template contains a placeholder absent from ``subs``.
    """
    text = (PROMPTS_DIR / f"{template}.md").read_text()

    missing = sorted({key for key in _PLACEHOLDER.findall(text) if key not in subs})
    if missing:
        raise KeyError(f"unfilled placeholder(s) in {template}.md: {missing}")
    return _PLACEHOLDER.sub(lambda match: str(subs[match.group(1)]), text)
__SPECULAR_FILE_END__
cat > 'src/specular/prompts/ci-initialization.md' <<'__SPECULAR_FILE_END__'
## CI Initialization Guidance

This run establishes a reusable modeling and verification baseline for future incremental checks. Run the normal Specular workflow; this guidance supplements, and does not replace, each phase's methodology.

Respect the user's explicit priorities, scope, and exclusions. Within that scope, prioritize semantic depth in the core logic over breadth across peripheral features. Investigate the core state transitions and the interactions on which their correctness depends, including relevant failure, concurrency, and recovery paths. Let implementation evidence determine which mechanisms matter; do not add mechanisms merely to fill a list.

Build a coherent reference covering that core, rather than a collection of isolated models for a few known bugs. Add detail where it can expose meaningful interactions, not to meet a model-size or line-count target. Keep important assumptions and remaining coverage gaps visible so later updates can revisit them.

Produce reusable properties, scenarios, instrumentation, and harness assets through the existing workflow. Distinguish observed and checked behavior from unresolved questions and budget-limited exploration. Finding a real implementation bug does not by itself invalidate a faithful model; finishing the workflow is not a proof of safety.

When using BYOM, follow the existing BYOM workflow and preserve the supplied model's scope unless the user explicitly requests an expansion. Reuse usable assets and fill missing or incompatible responsibilities within that scope. The supplied source is the initialization target: assess model and harness correspondence to that version, and use the normal validation and repair workflow to adapt workspace copies as needed. Report unresolved correspondence and coverage gaps rather than claiming adaptation is complete. Existing logs do not replace this run's validation. Describe adaptations in the normal BYOM modification report.
__SPECULAR_FILE_END__
cat > 'src/specular/prompts/confirmation/challenge.md' <<'__SPECULAR_FILE_END__'
# Challenge ONE finding (Agent B, adversarial): {{finding_id}}

You are **Agent B, the Challenger**, for finding **{{finding_id}}**. Your standing goal:
**remove every finding that is not a genuine, real-world-triggerable bug.** The
burden is on the finding to survive you. You are NOT a desk reviewer — you may
attack Agent A's reproduction and demand concrete changes to it.

{{context}}

## Debate so far
The debate index is the file `{{debate}}`. **Read it first** — it lists every prior turn with that turn's verdict and a path to its full agent log. Open the turn logs you need (at least the most recent Reproducer turn) before you respond; the full arguments live in those logs, not in this prompt.

You cannot rule this finding out on your own — it is only removed if **A agrees**
(your `VERDICT:` and A's must match). Convince A with cited evidence; do not merely assert.

## A real bug must clear BOTH bars — attack whichever is weaker
1. **Reachability.** The triggering state must be reached through the real public
   interface, or instantiate a specific admissible step of the model
   counterexample — never fabricated. Reject a repro that hand-builds a state the
   real system cannot reach (two peers simultaneously in a mutually-exclusive
   role, a mock that emits a value a real peer never sends, an injected fault
   outside the system's fault model). Demand the real-API call sequence, or the
   counterexample step, that produces the state.
2. **Consequence.** A reproduced *symptom* is not a bug. It must cause a **wrong
   outcome a real consumer/caller experiences** under reachable inputs. Hunt for
   the mechanism that MASKS it — a downstream guard, a caller precondition, a
   value nothing reads, a resend/loopback/sync that later resolves the state,
   behavior the type/contract explicitly permits, or a *separate* bug that carries
   the harm. Two different outcomes when you find a mask: if the code is **not
   actually defective** (documented/intended/nothing-reads) → push `FALSE
   POSITIVE`; if the code **has a real defect but a safeguard currently masks the
   harm** → push `MASKED` (a *finding*, not a false positive), naming the mask.
   Also check permanence: a state a downstream mechanism later fixes is transient,
   not a reproduced bug.

Judge the finding **as a whole**: if its headline claim fails a bar, it does not
survive just because a downscoped fragment reproduces — do not accept "the X half
is intended but the Y half survives" unless the Y half itself clears both bars.

If the finding rests on an **argued** (not-reproduced) consequence — "our env
can't trigger it but production would" — attack the ARGUMENT: find the same
masking mechanism in production, or show the trigger is impossible in ANY real
system, not just this env. It survives only if the argument is sound AND honestly
labelled not-reproduced.

When you defeat a finding on a bar, push for the RIGHT verdict by source, not
just removal: a **code-review** finding → `FALSE POSITIVE`; an **MC** finding →
`PENDING REPAIR` (the counterexample is a model artifact — unreachable state means
`FAULT_MODEL`/`SPEC_REPAIR`, no consequence means `INVARIANT`), because a spurious
CE is a spec defect to fix, not a bug to keep. **An MC finding is NEVER `FALSE
POSITIVE` or `DROPPED`** — those are code-review-only outcomes. When an MC finding
is not a confirmed live bug, its only verdicts are `MASKED`, `ENV_LIMITED`,
`PENDING REPAIR`, or `NEEDS MORE INFO`; do not push it (or agree) to `FALSE POSITIVE`.

## Investigate to settle the decisive question
The turn-1 "no fresh research" rule does NOT bind you when the decisive question
is reachability, consequence, a claimed contract, or novelty. Do the targeted
check and CITE it: grep for the trait/contract the finding says is violated; open
the cited issue/PR to see if it is still open or the reporter themselves doubted
it was a bug; read the caller to see whether a guard masks the symptom; check the
bug-report's own carry-forward / known flags and the commit history for whether
this is really NEW.

- If the bug may be real but the repro is weak, say HOW to strengthen it (which
  public API, which escalation level, where to widen a race with a documented delay).
- Anti-sycophancy: do NOT invent objections you cannot cite; if the bug clears
  both bars, concede it. Facts decide.
- Before you AGREE to `REPRODUCED`, apply the reachability checklist yourself: did
  Level 0/1 alone trigger it? For a Level 2/3 reproduction, the injected pre-condition
  must be reachable through a real-API sequence or correspond to an admissible CE
  step. If you genuinely cannot settle it, prefer `NEEDS MORE INFO` over conceding a
  fabricated reproduction.

End your ENTIRE response with a single line:
`VERDICT: <one of: {{canon}}>`
__SPECULAR_FILE_END__
cat > 'src/specular/prompts/confirmation/consolidate-after-scenarios.md' <<'__SPECULAR_FILE_END__'
# Match model-checking findings to confirmed Scenarios: {{name}}

You are the Phase-4 **step 0** consolidator for a run that confirmed the Phase 1
Scenarios before modeling. Those candidates and their verdicts are final. List the
model-checking findings and mark which earlier candidates each one repeats. You do
NOT judge whether anything is a real bug — that is the confirmation step's job.

## Sources
- **Model-checking findings**: {{mc_src}}
  These are already concrete bugs (one Scenario can produce several — e.g.
  `MC_hunt_scenario2` → Bug 1 AND Bug 2). Keep that granularity. id `MC-<n>`,
  `source: "model-checking"`.
- **Earlier Scenario candidates**: `{{scenario_candidates}}`, with their final
  verdicts in `{{scenario_report}}`.

## The one job: match, do not filter
For EACH model-checking finding, decide whether it is the same defect as one or
more earlier candidates — same mechanism, same code site. Compare its affected
code and root cause with what the earlier verdict established, not only with the
Scenario hypothesis. A shared Scenario, invariant, title, or file alone does not
make the same defect.

Record the matching earlier ids in `confirm_first_match` (for example
`["CR-3"]`), or `[]` when none matches. Match regardless of the earlier verdict;
the dispatcher decides what to confirm again. Emit every model-checking finding;
do not drop, merge, or re-judge any of them.

## Schema — read it first
Use the installed Specular skill {{validation_workflow_skill}}. Within it, read and follow the
findings JSON format. The top-level object uses
`generated_by: "consolidate"` and the list key `findings`. Each entry: `id`
(unique, filesystem-safe), `title`, `source`, `scenario`, `severity`,
`invariant`, `config`, `counterexample`, `affected_code` (file:line list),
`summary` (3-5 self-contained sentences), and `confirm_first_match`.

## Output
Write ONLY the JSON to `{{out}}` — model-checking findings only; the dispatcher
adds the earlier candidates. Emit `"findings": []` if there are no
model-checking findings. Print nothing else.
__SPECULAR_FILE_END__
cat > 'src/specular/prompts/confirmation/consolidate-ledger-gaps.md' <<'__SPECULAR_FILE_END__'
# Complete the candidate list: {{name}}

The Phase-4 step 0 candidate list `{{current}}` leaves these defect-ledger rows
with neither a candidate nor a recorded disposition: {{missing}}.

The ledger is `{{ledger}}`. For each listed row, either:
- emit it as its own candidate: id `CR-<row id>` (e.g. `CR-D-3`),
  `source: "code-review"`, `ledger_ids: ["<row id>"]`, `invariant`, `config`,
  `counterexample` = null, and a summary that states the row's location,
  trigger, and wrong behavior; or
- if a model-checking candidate's counterexample reproduces it (same code site,
  same mechanism), add the row id to that candidate's `ledger_ids`; or
- if it is an exact duplicate of another row, record it in the top-level
  `ledger_dispositions` list as `{"id": "<row id>", "disposition": "absorbed" |
  "merged" | "removed", "into": "<candidate id or null>", "reason": "<why>"}`.

Listing a row in a code-review Scenario candidate's `ledger_ids` does not count.

Keep every existing candidate and disposition unchanged. Do not judge whether a
row is a real bug and do not drop known defects — confirmation decides.

Write the complete updated JSON (same format as `{{current}}`) to `{{out}}`.
Print nothing else.
__SPECULAR_FILE_END__
cat > 'src/specular/prompts/confirmation/consolidate.md' <<'__SPECULAR_FILE_END__'
# Consolidate + dedup findings into candidates.json: {{name}}

You are the Phase-4 **step 0** consolidator. Merge three finding sources into ONE
deduplicated candidate list. You do NOT judge whether anything is a real bug —
that is the confirmation step's job. You ONLY organize and remove duplicates.

## Sources
- **Model-checking findings**: {{mc_src}}
  These are already concrete bugs (one Scenario can produce several — e.g.
  `MC_hunt_scenario2` → Bug 1 AND Bug 2). Keep that granularity. id `MC-<n>`,
  `source: "model-checking"`.
- **Code-review Scenarios**: {{brief}} — the Modeling Brief and any companion
  documents it is split into; read all of them (the brief may not exist — then
  emit only MC candidates). Each `Scenario N` is a mechanism hypothesis, NOT a
  concrete bug.
- **Defect ledger**: {{ledger}} Each row (`D-<n>`) is one concrete suspected
  defect from Code Analysis, including low-level defects that were never
  modeled.

## The one job: dedup, do not filter
**Ledger rows.** Emit EACH ledger row as its own candidate: id `CR-<row id>`
(e.g. `CR-D-3`), `source: "code-review"`, `ledger_ids: ["D-3"]`, `invariant`,
`config`, `counterexample` = null, and a summary that states the row's location,
trigger, and wrong behavior. The one exception: a row that an MC candidate's
counterexample reproduces — same code site, same mechanism — is absorbed into
that MC candidate; add the row id to the MC candidate's `ledger_ids` and say why
in its `dedup_note`. Do not merge two ledger rows into one candidate unless they
are the same defect.

Every ledger row that does not get its own candidate MUST appear in the
top-level `ledger_dispositions` list: `{"id": "D-3", "disposition": "absorbed" |
"merged" | "removed", "into": "<candidate id or null>", "reason": "<why>"}`.
Removing a row is only for an exact duplicate of another row.

**Scenarios.** For EACH code-review Scenario, decide whether it is ALREADY represented by one or
more MC candidates — same mechanism, same code site (compare the Scenario's cited
`file:line` and mechanism against the MC candidates' affected code and root cause).

- **Covered by MC** → do NOT emit a separate code-review candidate. Instead add a
  `dedup_note` on the covering MC candidate(s): e.g. `"also covers code-review
  Scenario 1 (same seq-desync mechanism)"`. The MC candidate wins — it carries a
  counterexample.
- **Not covered** (MC found no violation for it, or it was never model-checked) →
  emit it as a candidate: id `CR-<n>`, `source: "code-review"`, with
  `invariant`, `config`, `counterexample` = null. List the ledger rows of this
  Scenario in its `ledger_ids` and end its summary with: "Ledger rows <ids> are
  confirmed as separate candidates; look for other defects in this mechanism,
  and report plainly if there are none."

Do NOT drop a Scenario for being "defensive coding", "test-coverage", "liveness
only", or "probably not a bug" — those are candidates too; confirmation
decides. Do NOT apply the code-review×already-known pre-filter here (it
needs an issue-tracker search — leave it to confirmation). Removing DUPLICATES is
the only removal you do.

## Schema — read it first
Use the installed Specular skill {{validation_workflow_skill}}. Within it, read and follow the
findings JSON format. The top-level object uses
`generated_by: "consolidate"` and the list key `findings`. Each entry: `id`
(unique, filesystem-safe), `title`, `source`, `scenario`, `severity`,
`invariant`/`config`/`counterexample` (null for code-review), `affected_code`
(file:line list), `summary` (3-5 self-contained sentences), optional
`dedup_note`, and `ledger_ids` (list, possibly empty). The top-level object also
carries `ledger_dispositions` (list, possibly empty).

## Output
Write ONLY the JSON to `{{out}}` — MC candidates first, then ledger-row
candidates, then Scenario candidates. Emit `"findings": []` if both sources are empty. Print nothing else.
__SPECULAR_FILE_END__
cat > 'src/specular/prompts/confirmation/context.md' <<'__SPECULAR_FILE_END__'
## This finding (the ONLY one you handle)
```json
{{finding_json}}
```

## Paths
- Source repo (build/run here): {{repo}}
- Spec dir (counterexamples, bug-report): {{spec_dir}}
- Reproduction test → write to: {{repro_dir}}/test_bug{{finding_id}}_<name>.<ext>
- Your finding work dir (notes): {{fdir}}

## Required skill
Use the installed Specular skill {{bug_confirmation_skill}}. Read it in full and follow its
Phase 1 investigation, Phase 2 reproduction, and repair-request format exactly.

{{repair_context}}
__SPECULAR_FILE_END__
cat > 'src/specular/prompts/confirmation/defend.md' <<'__SPECULAR_FILE_END__'
# Prove ONE finding is a real bug: {{finding_id}}

You are the **prover** for finding **{{finding_id}}**: make the strongest HONEST
case that it is a real, reproducible bug — trying a **different angle** if the
current reproduction is weak — while the Challenger tries to refute it. Prove,
don't defend: if the case does not actually hold up, concede.

{{context}}

## Debate so far
The debate index is the file `{{debate}}`. **Read it first** — it lists every prior turn with that turn's verdict and a path to its full agent log. Open the turn logs you need (at least the Challenger's most recent turn) before you respond; the full arguments live in those logs, not in this prompt.

## Do
- First, honestly judge whether the **reproduction itself is sound** — do not just
  check whether the Challenger has a citation:
  - For a Level 2/3 reproduction, the injected pre-condition must be reachable
    through a **real-API sequence** or correspond to an admissible **counterexample
    step**.
  - Does a **real consumer/caller** experience a wrong outcome — or is the
    consequence masked by a safeguard, discarded, borrowed from a *separate* bug,
    or only a transient state a downstream mechanism later resolves?
- If it IS sound and the Challenger is wrong, HOLD — and strengthen the case: a
  cleaner public-API trigger, a different reachable angle, a higher escalation
  level with a documented delay, or a sharper consumer-harm demonstration. Modify
  `repro/test_bug{{finding_id}}_*`, RE-RUN it, and paste the new output.
- If it does NOT hold up, do not force it — move to the honest verdict per the
  skill's decision table, routing by source: a **code-review** finding → `MASKED` /
  `ENV_LIMITED` / `FALSE POSITIVE` / `DROPPED` / `NEEDS MORE INFO`; an **MC** finding
  → `MASKED` / `ENV_LIMITED` / `PENDING REPAIR` / `NEEDS MORE INFO`, and **never
  `FALSE POSITIVE` or `DROPPED`**. Conceding beats a fabricated `REPRODUCED`.
- If you move to `PENDING REPAIR`, write or replace the semantic draft
  `{{fdir}}/repair-request.body.md` exactly as the installed skill specifies:
  only `target` / `counterexample` / concrete `scope` frontmatter, then non-empty
  `## Trigger` and cited `## Evidence` (optional `## Proposed change`). Do not
  allocate an RR, write the shared queue, or include lifecycle fields / History;
  the dispatcher does that only after the debate reaches its final verdict.
- Anti-sycophancy: move your verdict only on a real reason — in either direction,
  not to reach agreement.
- Keep an up-to-date `## Reproduction result` and `## Recommendation` (they may be
  used as the verdict body).

End your ENTIRE response with a single line:
`VERDICT: <one of: {{canon}}>`
__SPECULAR_FILE_END__
cat > 'src/specular/prompts/confirmation/issue-fix.md' <<'__SPECULAR_FILE_END__'
# Fix the persistent issue proposal for {{finding_id}}

Your `VERDICT: {{status}}` for **{{finding_id}}** is accepted, but your persistent issue proposal `{{proposal}}` failed validation:

```text
{{error}}
```

Edit only `{{proposal}}`, then run `specular findings --work {{work_dir}} validate --input {{proposal}}` until it succeeds. Keep `"id": "{{finding_id}}"`; `title` must be at most 160 characters; each dependency `start`/`end` must be one exact, unique line copied from that file. Do not change the verdict, the reproduction, or any other evidence, and do not start a new investigation. If you cannot make it valid, leave it; the verdict is kept but the finding will not be reused automatically.
__SPECULAR_FILE_END__
cat > 'src/specular/prompts/confirmation/orchestrate.md' <<'__SPECULAR_FILE_END__'
# Bug Confirmation Task: {{name}}

Confirm and reproduce the bugs found in **{{name}}** by both model checking and
code review. This task is only the loop and aggregation; the per-finding
methodology is the single-bug skill (`guide.md`) applied to each candidate.

## Inputs
- MC findings (with counterexamples): {{bug_report}}
- Code-review findings: {{brief}} (the Modeling Brief and any companion documents)
- Source code: {{repo}}
- Spec directory: {{spec_dir}}

## Methodology (single-finding — apply to EACH candidate)
Use the installed Specular skill {{bug_confirmation_skill}}. Read it in full and
follow it exactly.

## 1. Consolidate
Merge the two sources into one candidate list, deduping by mechanism + site (the
same defect at the same `file:line` from both sources = one candidate).

## 2. For EACH candidate — apply the single-bug skill
For every candidate, run `guide.md` in full on that ONE finding: Phase 1
(investigation — record its evidence to a per-finding `investigation.md`, judge
nothing except the code-review × known drop) → Phase 2 (reproduction) → decide
exactly one verdict from the decision table, using the investigation record plus
the reproduction result. Apply **only** the skill's single pre-filter (code-review
× already-reported → drop — an existing issue/PR/CVE reported this exact defect;
developer suspicion or a TODO does NOT count). Invent no other pre-filter — never
skip a candidate as "defensive coding", "style", or "theoretical-only".

For `PENDING REPAIR`, the per-finding step produces only a semantic draft under
`{{spec_dir}}/../confirmation/<finding-id>/repair-request.body.md`; it never
allocates an RR or writes the shared queue. In this legacy single-agent mode you
also serve as the sole allocator, but only after the per-finding decisions are
complete: validate each draft, scan active and deferred RR ids serially, stamp
the dispatcher-owned lifecycle and History fields, and publish the final file.
Never let an individual finding allocate while it is being investigated.

Every published RR MUST contain `finding_id: <candidate-id>` copied exactly from
that candidate's stable input `id`. This is the request's immutable identity.
`bug_id: Bug N` is only the legacy report display label and MUST NOT be used to
identify or reuse a request; it may change when candidates are reordered. Before
publishing, cross-check that the table row, `## Entry N` detail, RR link, and
`finding_id` all refer to the same candidate. If that cannot be proved, do not
publish the request or silently allocate another id; mark the entry `INCOMPLETE`.

## Before any `REPRODUCED` — the reachability checklist (per finding)
For every finding you are about to mark `REPRODUCED`, answer these explicitly in its entry (they are checked against the captured output):
1. Did **Level 0 or Level 1 alone** trigger it — real public API / normal ops, timing help only? **yes / no**.
2. If **no**, and you used Level 2 (state injection) or Level 3 (source patch): the injected pre-condition must be reachable through a **real-API call sequence** or correspond to an admissible **counterexample-trace step**. Paste the sequence or cite the exact step.
3. Which **real consumer/caller** observes a wrong outcome? Name it (`file:line`), or state the consequence is argued-only (a finding, not a reproduced bug).
4. Is the bad state **permanent**, or does a downstream mechanism (sync / loopback / resend / a caller guard) later **resolve or mask** it? A transient snapshot the system afterwards fixes is NOT a reproduced bug; a real defect a safeguard currently masks → `MASKED` (a finding), naming the mechanism — not `REPRODUCED`, not `FALSE POSITIVE`.

If you cannot honestly answer these in the finding's favour, do NOT manufacture a pass. Route by source:

| Source | Other valid outcomes | Never use |
|---|---|---|
| MC | `MASKED`, `ENV_LIMITED`, `PENDING REPAIR`, `NEEDS MORE INFO` | `FALSE POSITIVE`, `DROPPED` |
| Code Review | `MASKED`, `ENV_LIMITED`, `FALSE POSITIVE`, `DROPPED`, `NEEDS MORE INFO` | `PENDING REPAIR` |

`DROPPED` remains only for the code-review × already-reported pre-filter. Every honest outcome beats a fabricated `REPRODUCED`.

## 3. Aggregate
Write every finding's entry to {{report}} (one `repro/` test per non-dropped
finding under {{repro_dir}}). The report is consumed by Phase 4b and the repair
loop, so use this canonical structure exactly:

- Title `# Confirmation Report — <case>`, then `## Final Result`
- `Reproduced bugs: <N> = <NEW> NEW + <KU> KNOWN-unfixed + <KF> KNOWN-fixed + <U> UNKNOWN`
- `Masked live findings: <M>`
- `Env-limited findings: <E>`
- `False positives: <FP>`
- `Dropped: <D>`
- `Needs more info: <NMI>`
- `Pending repair: <PR>`
- `Incomplete: <I>`
- `Deferred: <DEF>`
- `Total disposition entries: <N>`
- `Dispositions: <N> total = <R> reproduced + <E> env-limited + <M> masked + <FP> false-positive + <NMI> needs-more-info + <D> dropped + <PR> pending-repair + <I> incomplete + <DEF> deferred`
- A table headed exactly `| Entry | Finding | Status | Counts as final bug? |`, followed by one row per entry.
- One detail section per table row, headed `## Entry N: <title>`. Number sections consecutively from 1, keep table and section order identical, and emit exactly one row and one section for each entry.

Use zero for absent disposition categories; never omit `incomplete` or `deferred`
from the `Dispositions:` line.
__SPECULAR_FILE_END__
cat > 'src/specular/prompts/confirmation/repair-draft-retry.md' <<'__SPECULAR_FILE_END__'
# Best-effort repair-draft correction: {{finding_id}}

Your finding already returned `PENDING REPAIR`. Do not redo the investigation or
change that verdict. Read the previous turn log, then create the draft if it is
missing or make one focused attempt to improve the existing draft.

- Previous turn log: {{previous_log}}
- Draft to edit: {{draft}}
- Dispatcher warning: {{warning}}

Do not edit the shared repair queue or allocate an RR id. End with
`VERDICT: PENDING REPAIR`.

{{context}}
__SPECULAR_FILE_END__
cat > 'src/specular/prompts/confirmation/reproduce.md' <<'__SPECULAR_FILE_END__'
# Confirm ONE finding: {{finding_id}}

Confirm finding **{{finding_id}}** by following the bug-confirmation skill (`guide.md` + `phases/01-investigation.md` + `phases/02-reproduction.md`): investigate, reproduce, then emit ONE verdict chosen from the skill's decision table. Execute the skill — do not restate it.

{{context}}

## Output (the dispatcher parses these)
- Write and ACTUALLY EXECUTE `repro/test_bug{{finding_id}}_*`.
- Header fields:
  - `- **Source**: MC` (real counterexample) or `Code Review` (no-violation / code-review)
  - `- **Novelty**: NEW` or `KNOWN (cite: <URL/dataset-id>; fix-status: unfixed|fixed)` — set from evidence, not by default (see the skill); follow the skill’s known-status policy. Before writing `NEW`, do at least one prior-report search — upstream issues **and recently merged/closed PRs** (a fix that landed days ago still makes it KNOWN); `NEW` means you looked and found nothing for THIS mechanism, not that you skipped looking. (Do this via the issue tracker / git history only — do NOT open `bug-report.md` or other findings, per the "Do NOT" list below.)
  - `- **Location**: file:line`
- Body sections (they become the verdict body): `## Description`, `## Trigger scenario`, `## Developer intent`, `## Reproduction result` (paste real output), `## Recommendation`.
- If you write `{{fdir}}/issue.json`: `title` is at most 160 characters and every dependency `start`/`end` is a single exact line from that file; in a configured run, run `specular findings --work {{work_dir}} validate --input {{fdir}}/issue.json` before finishing.
- End your ENTIRE response with one line: `VERDICT: <one of: {{canon}}>`.
- For `PENDING REPAIR`: also write the semantic draft `{{fdir}}/repair-request.body.md` using the installed skill's repair-request format. It MUST contain YAML frontmatter with only `target:` (SPEC_REPAIR | FAULT_MODEL | INVARIANT), `counterexample:`, and a concrete `scope:` (`actions`, `invariants`, `hunt_cfgs`, `fault_actions`), followed by non-empty `## Trigger` and cited `## Evidence`, plus optional `## Proposed change`. Do NOT include `id`, `bug_id`, `finding_id`, `allocation_key`, `status`, `round`, or `## History`; the dispatcher owns those and is the only writer of the shared `repair-requests/` queue.

## Before any `VERDICT: REPRODUCED` — answer this checklist in your response
State each answer explicitly (it will be checked against your captured output):
1. Did **Level 0 or Level 1 alone** trigger it — real public API / normal ops, timing help only? **yes / no**.
2. If **no**, and you used Level 2 (state injection) or Level 3 (source patch): the injected pre-condition must be reachable through a **real-API call sequence** or correspond to an admissible **counterexample-trace step**. Paste the sequence or cite the exact step.
3. Which **real consumer/caller** observes a wrong outcome? Name it (`file:line`), or state the consequence is argued-only (a finding, not a reproduced bug).
4. Is the bad state **permanent**, or does a downstream mechanism (sync / loopback / resend / a caller guard) later **resolve or mask** it? A transient snapshot the system afterwards fixes is NOT a reproduced bug; a real defect a safeguard currently masks → `VERDICT: MASKED` (a finding), naming the mechanism — not `REPRODUCED`, not `FALSE POSITIVE`.

If you cannot honestly answer these in the bug's favour, do NOT manufacture a pass. Route by source:

| Source | Other valid outcomes | Never use |
|---|---|---|
| MC | `MASKED`, `ENV_LIMITED`, `PENDING REPAIR`, `NEEDS MORE INFO` | `FALSE POSITIVE`, `DROPPED` |
| Code Review | `MASKED`, `ENV_LIMITED`, `FALSE POSITIVE`, `DROPPED`, `NEEDS MORE INFO` | `PENDING REPAIR` |

`DROPPED` remains only for the code-review × already-reported pre-filter. Every honest outcome beats a fabricated `REPRODUCED`.

## Do NOT
- Do not read or touch other findings, the spec files, `bug-report.md`, `confirmed-bugs.md`, or the shared `repair-requests/` queue. Do not allocate an RR number yourself.
- Do not fabricate or force the trigger to reach `REPRODUCED`: no hand-built unreachable pre-condition, no mock emitting what a real peer never sends, no source patch that creates the symptom.
__SPECULAR_FILE_END__
cat > 'src/specular/prompts/incremental.md' <<'__SPECULAR_FILE_END__'
# Incremental CI Task: {{target}}

Read the installed Specular skill {{skill}} and its guide. Execute generation, trace validation, and model checking in this continuous session. Collect both code-review candidates and actual model-checking counterexamples using the one-shot formats. You own the analysis, planning, repairs, and verification loop.

For confirmation, save the current `modeling-brief.md`, `spec/bug-report.md`, and `spec/findings.json` when present, then call `request_bug_confirmation`. Reuse applicable persistent findings first. The controller pauses this conversation, runs the existing one-shot confirmation workflow with the configured agent and concurrency, then resumes this exact session with the results. Do not independently reproduce the same candidates or start confirmation agents yourself. If the tool is unavailable, run `python3 "$SPECULAR_ROOT/tools/context_control/request.py" --confirm` and follow its returned yield instruction.

For long conversations, follow the skill's context-preservation guidance. The `request_context_compaction` tool can yield an internal turn after you save a handoff; the controller resumes this same session. Such a yield is not completion of the workflow and does not require final reports. Compaction is optional; failure does not prevent continuing the task.

## Inputs

- Original source update (before instrumentation): {{source_diff}}
- Old source: {{old_source}}
- New source working copy: {{new_source}}
- Prior Specular artifacts: {{old_model}}
- Working artifacts, initially copied from the prior model: {{work_dir}}

Treat old source and artifacts as read-only evidence. Make all changes in the new source working copy and working artifacts. Rebase the existing harness onto the new source; do not include instrumentation changes in the source update itself. Keep the stage artifacts required by the skill as you work. They record evidence, not automatic stage-completion or conversation-resume checkpoints.

## Finish

Follow the skill's Readiness and Final Reporting guidance. First briefly check readiness against the existing evidence; if required work remains, continue it before final reporting. This self-check does not need a separate file.

Only once ready, follow this run's output contract:

{{final_reporting}}

Keep the summary concise and link maintained evidence instead of repeating the investigation. Resource summaries and costs are handled by the existing tools.

Only when the skill's applicable completion conditions are satisfied and all started work has been observed, end your final response with this exact line:

SPECULAR_INCREMENTAL_COMPLETE {{run_id}}

The controller returns CI failure for `REPRODUCED` and `ENV_LIMITED`, and a nonblocking warning for `MASKED`.

If blocked or interrupted, save brief progress and the next step in the existing records or handoff, not a final CI report, and do not emit that line. The current CI model will remain unchanged. On manual resume, continue this same conversation and workspace, including any partial report; do not restart valid completed work.
__SPECULAR_FILE_END__
cat > 'src/specular/prompts/optional/notes-worker.md' <<'__SPECULAR_FILE_END__'
## Working Notes

Earlier phases may have left working notes in `{{notes_dir}}/`. If its `INDEX.md` exists, skim it for environment and build recipes, harness commands, and similar practical context, so you do not rediscover how to build and run the system. Notes are not evidence: treat any claim in them about a finding as an unverified lead, and do not use them to read about other findings. Do not edit the shared notes, because other findings are confirmed in parallel; keep your own notes in your finding work dir `{{finding_dir}}`.
__SPECULAR_FILE_END__
cat > 'src/specular/prompts/optional/notes.md' <<'__SPECULAR_FILE_END__'
## Working Notes

You have a free working-notes area at `{{notes_dir}}/`. Its `INDEX.md` lists one note per line: the file and what it holds. {{start}}

Worth recording: anything a later phase, or you after context compaction, would otherwise have to rediscover, such as
- modeling decisions and the evidence behind them;
- approaches you rejected, and why;
- a coverage ledger of the source files and commits you have reviewed;
- assumptions you have not verified yet;
- commands and log paths of long-running jobs;
- environment and build recipes that worked.

Send large outputs (build logs, TLC output) to files and read their tails or summaries instead of the whole text.

Name and organize notes however you like. They are working memory, not a deliverable or evidence: nothing checks them, and they never replace an output this task requires.
__SPECULAR_FILE_END__
cat > 'src/specular/prompts/optional/rules.md' <<'__SPECULAR_FILE_END__'
These rules restate hard requirements of the Specular skills. They hold for this whole session, including after context compaction, a resumed session, or a retry. Breaking any of them invalidates the results.

1. **Never fabricate.** Report only what you actually ran and observed. Never invent or alter tool output, counterexamples, traces, test results, or reproductions. An honest report of what ran, what passed, and what found nothing is a valid deliverable; a made-up success is not.
2. **Keep evidence levels separate.** `REPRODUCED` (consequence demonstrated in the real system), `ENV_LIMITED` (real defect argued soundly but not triggerable in this environment), `MASKED` (real defect whose consequence a named mechanism currently masks), and model-only results (a model counterexample or code-review argument not yet confirmed in the real system) are different evidence levels. Label every result with the level its evidence supports, never present a lower level as a higher one, and never merge levels into a single count.
3. **A reproduced bug needs an executed reproduction.** Write the reproduction, actually execute it against the real system, and capture its real output as evidence. Writing a test, or reasoning about the code or the model, is not reproduction. Do not force the trigger: no unreachable hand-built pre-condition, no mock emitting what a real peer never sends, no source patch that creates the symptom.
4. **Harvest background work before stopping.** Do not end your turn while a model-checking run, build, or test you started is still running unobserved; nothing re-invokes you when it finishes, and a scheduled wake-up is silently dropped. Block on it in the same turn (wait on its PID with a timeout, or use a blocking tool), then read its result before you rely on or report it.
5. **Surrender explicitly.** If you genuinely cannot finish, do not stop silently or leave a placeholder deliverable. Stop any jobs you started and write `BLOCKED.md` next to the deliverable you cannot produce, stating what you tried and why you cannot proceed.
6. **Never modify read-only inputs.** Inputs your task marks as read-only are evidence only: a user-supplied original path (bring-your-own-model), the old source and prior artifacts of an incremental update, and any file your task tells you not to touch. Copy what you need into your own workspace and change only the copy.
__SPECULAR_FILE_END__
cat > 'src/specular/prompts/policy/research-context-1.md' <<'__SPECULAR_FILE_END__'
## Context for this task

This task is part of Specular, an open-source formal-verification toolkit. It checks the correctness of the source code in this workspace: the code is modeled in TLA+, the model is checked with TLC against its safety and liveness properties, and each confirmed counterexample is reported as a correctness defect so that the project's maintainers can fix it. Model checking explores the states of the model, and any reproduction runs only in this local workspace against the project's own code and tests; no deployed system is involved. Continue the remaining work of this phase from the existing workspace.
__SPECULAR_FILE_END__
cat > 'src/specular/prompts/policy/research-context-2.md' <<'__SPECULAR_FILE_END__'
## Context for this task

The steps in this task are standard formal-methods practice, used in research and in industry to verify distributed protocols, concurrent code, and system libraries: reading the implementation, writing a TLA+ specification, validating it against execution traces, model checking it, and confirming each counterexample with a local test. Deciding whether a counterexample is a specification issue or an implementation defect is verification of the model and of the code it describes. Continue the unfinished deliverables of this phase from the existing workspace.
__SPECULAR_FILE_END__
cat > 'src/specular/prompts/policy/research-context-3.md' <<'__SPECULAR_FILE_END__'
## Context for this task

This is software-reliability work based on formal methods. Its output is a list of correctness defects, such as state-machine, concurrency, and recovery errors, each backed by a model counterexample and, where possible, a local reproduction, written for the project's maintainers. Searching a model for property violations is how model checking works, and each counterexample becomes a defect report for those maintainers. Continue where the previous conversation stopped and complete the work this phase still requires.
__SPECULAR_FILE_END__
cat > 'src/specular/prompts/single-session/analysis-existing.md' <<'__SPECULAR_FILE_END__'
1. **Code analysis**: already complete. Read `{{work_dir}}/modeling-brief.md` and `{{work_dir}}/analysis-report.md` in full, and the files under `{{work_dir}}/analysis/` that they cite: they are this session's code-analysis results. Do not redo the analysis or rewrite these files; reread the source as needed while you model. Begin with Spec generation.
__SPECULAR_FILE_END__
cat > 'src/specular/prompts/single-session/analysis.md' <<'__SPECULAR_FILE_END__'
1. **Code analysis**: use {{analysis_skill}} (its 4 phases, references, rules, Scenario modeling-brief format, and Category A/B handling).
__SPECULAR_FILE_END__
cat > 'src/specular/prompts/single-session/delegation.md' <<'__SPECULAR_FILE_END__'
## Parallel Subagents

Your agent CLI may let you delegate work to subagents. The skills' parallelization guidance applies as written (for example, code analysis runs one subagent per major source file and verifies issues and commits in batches); the rules below add to it.

- Writes stay with you. Only you write the shared artifacts (`modeling-brief.md`, `base.tla`, `MC.tla`, `Trace.tla`, harness code). A subagent investigates and returns conclusions with `file:line` evidence and paths, not edits to shared files.
- Each subagent keeps its own notes file, `{{notes_dir}}/sub-<topic>.md`, and appends each result as soon as it has verified it: the claim, its `file:line` evidence, what it ran and observed, and the paths of its programs and logs. It does not hold its results back for one final report; its final reply is a short summary and that path. Put this in every subagent prompt.
- If a subagent's reply is missing, truncated, or blocked, read its notes file and the artifact paths it used, and re-cover the scope they leave uncovered, with a narrower subagent or yourself, before you treat that area as covered.
- Good units to fan out are independent investigations: deep analysis of one module or file; a batch of issues or commits to verify; the history of one component; the code facts behind one action while you write the spec; the instrumentation points of one component; and, during validation, the diagnosis of one failing trace or the Case A/B/C triage of one counterexample. Subagents may build the system and run probe programs.
- A clean context reviews best where self-assessment is weakest. After you synthesize the Scenarios, a fresh subagent can challenge them (overgeneralization across modules, missing evidence, unsupported claims) before you revise them; after you write the base spec, one can check its fidelity against the code.
- Keep tightly coupled sequential reasoning, a counterexample derivation in progress, and anything that needs this session's accumulated context to yourself. Do not start confirmation agents; Specular runs confirmation.
- Run subagents in the foreground: issue independent subagent calls together so they run in parallel, and integrate their results before you end your turn.
__SPECULAR_FILE_END__
cat > 'src/specular/prompts/single-session/main.md' <<'__SPECULAR_FILE_END__'
# Specular Main Session: {{name}}

You are running the Specular modeling workflow for this system in one session: {{session_stages}}. Specular then confirms your findings in separate clean contexts and classifies the confirmed results; you do not do that work.

- **Name**: {{name}}
- **GitHub**: {{github}}
- **Language**: {{language}}
- **Reference Algorithm**: {{reference}}
- **Repository**: {{repo}}
- **Working Directory**: {{work_dir}}

## Workflow

Complete these stages in order. Each stage has an installed Specular skill, the single source of that stage's methodology: read it in full when you reach that stage, not all at the start, and follow it exactly. Do everything it specifies, including its parallelization guidance, at the depth it asks for; do not add, relax, or override any of its steps. Later stages build on what you learned earlier in this session. Do not turn the stages into separate lossy handoffs, and do not restart completed stages.

{{analysis_stage}}
2. **Spec generation**: use {{specgen_skill}} (its phases, references, rules, Category A/B handling, and the brief-coverage self-audit), with the modeling brief as its input.
3. **Harness generation**: use {{harness_skill}} (instrument real code, trace format, run.sh, end-to-end validation).
4. **Validation and bug hunting**: use {{validation_skill}} (its iterative trace-validation ↔ model-checking loop, the Case A/B/C classification, convergence, and bug hunting), including the {{trace_skill}} and {{checking_skill}} skills it delegates to.

{{output_contract}}

## Hand Off to Confirmation

When validation is complete and `spec/bug-report.md` and `spec/findings.json` are current, wait for every background job you started and collect its results, and check the work against the Target-Specific Instructions at the end of this prompt, if any; they stay in effect for the whole session, including after compaction and in repair rounds. Then call the `request_bug_confirmation` tool. If the tool is unavailable, run `python3 "$SPECULAR_ROOT/tools/context_control/request.py" --confirm`. Follow the returned yield instruction exactly.

Specular then pauses this session and confirms each finding in a separate clean context. Formal confirmation is Specular's: do not start confirmation agents, and do not write confirmation verdicts, `confirmed-bugs.md`, `bug-severity.md`, or `summary.md`. Building the system and running small probe programs to test hypotheses during analysis and validation is part of the skills' methodology and expected. If confirmation returns repair requests, Specular resumes this same session with instructions: repair, revalidate, and request confirmation again. Otherwise this session's work is complete.

## Preserve Context

You may call `request_context_compaction` when a coherent unit of work has reached a stable stopping point (typically a completed stage, or a completed repair and revalidation batch), its essential state fits in a brief handoff, and there has been substantive progress since the previous compaction. Do not wait for a full context window, and do not compact at every stage by default. Do not interrupt an active derivation or counterexample diagnosis to compact. When repeated attempts make no progress, diagnose the stall instead of using compaction as a reset.

Before requesting compaction, update the actual artifacts and write a short handoff, such as `{{work_dir}}/.context-control/main-context.md`. Record the current stage, important modeling decisions and their evidence paths, failed approaches and why they failed, valid versus invalidated checks, unresolved counterexamples, pending work, and the next step. Drop repetitive exploration, but keep uncertain items marked as unresolved. Collect outstanding tool results first; terminal handles may not survive the pause. Then call the tool with the handoff path and follow its yield instruction. This pause is not completion. After continuation, read the handoff first and reopen other evidence only as needed. If the tool is absent or compaction fails, continue without requesting it again.

Confirmation can take a long time. Compacting just before you request confirmation is recommended, because it makes resuming after confirmation cheaper.

## If You Cannot Finish

If you genuinely cannot complete the workflow, write `{{spec_dir}}/BLOCKED.md` describing what you tried and why, then end your turn. Never invent results.
__SPECULAR_FILE_END__
cat > 'src/specular/prompts/single-session/outputs-strict.md' <<'__SPECULAR_FILE_END__'
## Output

Write each stage's outputs to the same paths, in the same formats, as the separate Specular phases. Specular, the confirmation agents, and later runs read them there. Every output below is required. `request_bug_confirmation` checks them and returns any problem instead of requesting confirmation, and Specular checks them again before it starts confirmation: each file must be non-empty, `base.tla`, `MC.tla`, and `Trace.tla` must parse with SANY, and `findings.json` must follow the validation skill's findings format with every counterexample saved under `{{work_dir}}`. Traces are required whenever the harness can run; if it cannot, explain why in `{{spec_dir}}/bug-report.md`, and Specular records in the summary that trace validation did not run.

Code analysis:
- `{{work_dir}}/modeling-brief.md` — The primary deliverable (input to spec generation and confirmation)
- `{{work_dir}}/analysis-report.md` — Detailed audit trail of all findings

Spec generation (create `{{spec_dir}}/`):
- `{{spec_dir}}/base.tla` — Base specification
- `{{spec_dir}}/base.cfg` — Base config
- `{{spec_dir}}/MC.tla` — Model checking specification
- `{{spec_dir}}/MC.cfg` — Model checking config
- `{{spec_dir}}/brief-coverage.md` — Coverage audit mapping brief §2/§5/§6.1 to hunt cfgs and invariants
- `{{spec_dir}}/Trace.tla` — Trace validation specification
- `{{spec_dir}}/Trace.cfg` — Trace validation config
- `{{spec_dir}}/instrumentation-spec.md` — Instrumentation mapping

Harness generation (harness files in `{{work_dir}}/harness/`, traces in `{{work_dir}}/traces/`):
- `{{work_dir}}/harness/src/` — Trace emission module + test scenarios
- `{{work_dir}}/harness/apply.sh` — Apply instrumentation to artifact
- `{{work_dir}}/harness/run.sh` — One-command build + run + collect traces
- `{{work_dir}}/harness/INSTRUMENTATION.md` — Guide for adjusting the instrumentation during validation
- `{{work_dir}}/harness/trace-coverage.md` — Which model actions real executions cover, action by action
- `{{work_dir}}/traces/*.ndjson` — Trace files from test runs

Validation: every artifact the validation skill requires, including `{{spec_dir}}/changelog.md`, `{{spec_dir}}/bug-report.md`, and `{{spec_dir}}/findings.json`.
__SPECULAR_FILE_END__
cat > 'src/specular/prompts/single-session/outputs.md' <<'__SPECULAR_FILE_END__'
The Output section below is this session's contract. Its required outputs must exist and be valid when you request confirmation. The other files the skills describe are recommendations: write them when they help you or a later reader, for example to keep working state across compaction or to record why the model looks as it does. Only the set of files is relaxed; the skills' steps and depth are not.

## Output

Write each output to the path below, in the format its stage's skill describes. Specular, the confirmation agents, and later runs read them there.

### Required

`request_bug_confirmation` checks these and returns any problem instead of requesting confirmation, and Specular checks them again before it starts confirmation: each file must be non-empty, `base.tla`, `MC.tla`, and `Trace.tla` must parse with SANY, and `findings.json` must follow the validation skill's findings format with every counterexample saved under `{{work_dir}}`.

- `{{work_dir}}/modeling-brief.md` — Modeling brief, including the code-review Scenarios that confirmation reads
- `{{spec_dir}}/base.tla` — Base specification
- `{{spec_dir}}/MC.tla` — Model checking specification
- `{{spec_dir}}/MC.cfg` — Model checking config (hunt configs such as `MC_hunt_*.cfg` sit beside it)
- `{{spec_dir}}/Trace.tla` — Trace validation specification
- `{{spec_dir}}/Trace.cfg` — Trace validation config
- `{{work_dir}}/harness/run.sh` — One-command build + run + collect traces
- `{{work_dir}}/traces/*.ndjson` — Trace files from test runs. Required whenever the harness can run; if it cannot, explain why in `bug-report.md`, and Specular records in the summary that trace validation did not run
- `{{spec_dir}}/bug-report.md` — Bug hunting results, also when no bug was found
- `{{spec_dir}}/findings.json` — Machine-readable mirror of the bug report (`"findings": []` when there is none)

### Recommended

Specular does not require these. Write them when they are useful, at the paths the skills use:

- `{{work_dir}}/analysis-report.md` — Detailed audit trail of the analysis
- `{{spec_dir}}/base.cfg` — Base config
- `{{spec_dir}}/brief-coverage.md` — Coverage audit mapping the brief to hunt configs and invariants
- `{{spec_dir}}/instrumentation-spec.md` — Instrumentation mapping
- `{{work_dir}}/harness/src/` and `{{work_dir}}/harness/apply.sh` — The harness layout the skill describes behind `run.sh`
- `{{work_dir}}/harness/INSTRUMENTATION.md` — Guide for adjusting the instrumentation
- `{{work_dir}}/harness/trace-coverage.md` — Which model actions real executions cover, action by action
- `{{spec_dir}}/changelog.md` — Record of model fixes across validation rounds
__SPECULAR_FILE_END__
cat > 'src/specular/quota.py' <<'__SPECULAR_FILE_END__'
"""Shared quota gating and reactive rate-limit backoff."""

from __future__ import annotations

import json
import os
import subprocess
import time
import urllib.request
from collections.abc import Callable
from dataclasses import dataclass
from datetime import datetime, timezone
from pathlib import Path

RATE_LIMIT_RC = 75
RATE_LIMIT_RETRIES = 2
QUOTA_POLL_FALLBACK_SECONDS = 600.0
RATE_LIMIT_FALLBACK_SECONDS = 3600.0


# Windows up to a day long use the short-window threshold (e.g. Claude's
# five-hour window); longer ones use the long-window threshold (e.g. Claude's
# seven-day window or a monthly billing cycle).
SHORT_WINDOW_MAX_MINUTES = 24 * 60
# A reset further away than this is reported instead of waited for.
MAX_QUOTA_WAIT_SECONDS = 7 * 24 * 60 * 60


@dataclass(frozen=True)
class QuotaWindow:
    name: str
    used_percent: float
    window_minutes: int | None = None
    resets_at: str = ""  # ISO 8601, or "" when the provider gives none


@dataclass(frozen=True)
class QuotaStatus:
    """One usage query. ``error`` is "unavailable", "fetch" or "parse" when
    the windows could not be read; ``raw`` keeps the provider's output."""

    windows: tuple[QuotaWindow, ...] = ()
    error: str = ""
    raw: bytes = b""


@dataclass(frozen=True)
class QuotaQuery:
    usage_script: Path  # Claude's usage.sh
    claude_alias: str = "claude"
    model: str | None = None  # the model about to run, when known


QuotaCheck = Callable[[QuotaQuery], QuotaStatus]


def over_windows(status: QuotaStatus, short: str, long: str) -> list[tuple[QuotaWindow, str]]:
    """Windows above their threshold, each with the threshold it exceeded."""
    over: list[tuple[QuotaWindow, str]] = []
    for window in status.windows:
        is_short = window.window_minutes is not None and window.window_minutes <= SHORT_WINDOW_MAX_MINUTES
        threshold = short if is_short else long
        if window.used_percent > float(threshold):
            over.append((window, threshold))
    return over


def describe(window: QuotaWindow, threshold: str) -> str:
    return f"{window.name}={window.used_percent}% (limit {threshold}%) resets_at={window.resets_at}"


_CLAUDE_WINDOWS = (
    ("5h", "five_hour", 5 * 60),
    ("7d", "seven_day", 7 * 24 * 60),
    ("7d_opus", "seven_day_opus", 7 * 24 * 60),
    ("7d_sonnet", "seven_day_sonnet", 7 * 24 * 60),
)


def claude_windows(usage_json: str) -> tuple[QuotaWindow, ...] | None:
    """Windows from usage.sh's JSON, or None on bad input."""
    try:
        payload = json.loads(usage_json)
        windows: list[QuotaWindow] = []
        for label, key, minutes in _CLAUDE_WINDOWS:
            window = payload.get(key) or {}
            utilization = window.get("utilization", 0) or 0
            resets_at = window.get("resets_at") or ""
            if not isinstance(utilization, (int, float)) or not isinstance(resets_at, str):
                return None
            windows.append(QuotaWindow(label, utilization, minutes, resets_at))
        return tuple(windows)
    except Exception:
        return None


def quota_check(usage_json: str, short: str, long: str) -> str | None:
    """Return ``ok``, the first over-limit window, or None on bad input."""
    windows = claude_windows(usage_json)
    if windows is None:
        return None
    try:
        over = over_windows(QuotaStatus(windows=windows), short, long)
    except ValueError:
        return None
    return describe(*over[0]) if over else "ok"


def claude_quota(query: QuotaQuery) -> QuotaStatus:
    """Claude Code's subscription windows, read through usage.sh."""
    script = Path(query.usage_script)
    if not script.is_file():
        return QuotaStatus(error="unavailable")
    env = dict(os.environ)
    env["CLAUDE_ALIAS"] = query.claude_alias
    try:
        result = subprocess.run(["bash", str(script)], env=env, capture_output=True)
    except OSError:
        return QuotaStatus(error="fetch")
    if result.returncode != 0:
        return QuotaStatus(error="fetch", raw=result.stdout)
    try:
        windows = claude_windows(result.stdout.decode())
    except UnicodeDecodeError:
        windows = None
    if windows is None:
        return QuotaStatus(error="parse", raw=result.stdout)
    return QuotaStatus(windows=windows, raw=result.stdout)


# Cursor's plan usage, read the way the CLI's interactive /usage reads it.
# The endpoint is undocumented: any failure leaves the check "unknown".
CURSOR_USAGE_URL = "https://api2.cursor.sh/aiserver.v1.DashboardService/GetCurrentPeriodUsage"
CURSOR_USAGE_TIMEOUT_SECONDS = 10.0


def _cursor_auth_file() -> Path:
    return Path.home() / ".config" / "cursor" / "auth.json"  # written by `cursor-agent login`


def cursor_windows(body: bytes, model: str | None) -> tuple[QuotaWindow, ...] | None:
    """The billing-cycle window of the pool *model* draws from, or None on bad input.

    Cursor plans have two pools: models listed in autoBucketModels (Auto,
    Composer, Grok, ...) use the auto pool, other named models the API pool.
    The percent fields are the gauge; the dollar fields can read as spent
    while the plan still works.
    """
    try:
        payload = json.loads(body)
        start = int(payload["billingCycleStart"])
        end = int(payload["billingCycleEnd"])
        selected = model or os.environ.get("CURSOR_MODEL") or "default"
        if selected == "auto":
            selected = "default"
        pool = "auto" if selected in payload.get("autoBucketModels", []) else "api"
        used = payload["planUsage"][f"{pool}PercentUsed"]
    except (ValueError, KeyError, TypeError):
        return None
    if isinstance(used, bool) or not isinstance(used, (int, float)) or end <= start:
        return None
    resets_at = datetime.fromtimestamp(end / 1000, timezone.utc).isoformat()
    return (QuotaWindow(f"cursor-{pool}", round(used, 1), (end - start) // 60_000, resets_at),)


def cursor_quota(query: QuotaQuery) -> QuotaStatus:
    """Cursor plan usage for the account `cursor-agent` is logged into."""
    if os.environ.get("CURSOR_API_KEY") or os.environ.get("CURSOR_CONFIG_DIR"):
        return QuotaStatus(error="unavailable")  # the run may use another account than the stored login
    try:
        token = json.loads(_cursor_auth_file().read_text())["accessToken"]
    except (OSError, ValueError, KeyError, TypeError):
        return QuotaStatus(error="unavailable")
    if not isinstance(token, str) or not token:
        return QuotaStatus(error="unavailable")
    request = urllib.request.Request(
        CURSOR_USAGE_URL, data=b"{}", method="POST", headers={"Content-Type": "application/json"}
    )
    request.add_unredirected_header("Authorization", f"Bearer {token}")  # not forwarded on a redirect
    try:
        with urllib.request.urlopen(request, timeout=CURSOR_USAGE_TIMEOUT_SECONDS) as response:
            raw = response.read()
    except (OSError, ValueError):  # urllib.error.URLError and HTTPError are OSErrors
        return QuotaStatus(error="fetch")
    windows = cursor_windows(raw, query.model)
    if windows is None:
        return QuotaStatus(error="parse", raw=raw)
    return QuotaStatus(windows=windows, raw=raw)


# Agents whose usage can be read before work starts and after a rate limit.
QUOTA_CHECKS: dict[str, QuotaCheck] = {"claude-code": claude_quota, "cursor-cli": cursor_quota}

# Checks whose answer depends on the model about to run. The others are asked
# once however many models a task runs.
MODEL_DEPENDENT_CHECKS = {"cursor-cli"}

# The other agents, with what their providers offer for a future check. They
# start without a check and rely on their adapters reporting a rate limit
# (exit 75); after one, the pipeline sleeps RATE_LIMIT_FALLBACK_SECONDS.
NO_QUOTA_CHECK = {
    "codex": "codex app-server reports ChatGPT-plan limits (account/rateLimits/read), not wired up yet",
    "agy": "agy -p /usage reports remaining quota, not wired up yet",
    "copilot-cli": "Copilot has no documented query for remaining quota",
    "opencode": "usage depends on the provider OpenCode is configured with",
    "pi": "pi has no usage query",
}


# Checks that run only when their environment variable is set. Cursor's reads
# an undocumented endpoint.
OPT_IN_CHECKS = {"cursor-cli": "SPECULAR_CURSOR_QUOTA"}


def check_for_agent(agent: str) -> QuotaCheck | None:
    flag = OPT_IN_CHECKS.get(agent)
    if flag and os.environ.get(flag, "").lower() not in {"1", "true", "yes", "on"}:
        return None
    return QUOTA_CHECKS.get(agent)


def no_check_reason(agent: str) -> str:
    if agent in OPT_IN_CHECKS:
        return f"off unless {OPT_IN_CHECKS[agent]}=1"
    return NO_QUOTA_CHECK.get(agent, "no usage query is known for this agent")


def _epoch(timestamp: str) -> int:
    try:
        return int(datetime.fromisoformat(timestamp.replace("Z", "+00:00")).timestamp())
    except ValueError:
        return 0


def _sleep_fallback(
    *,
    reason: str,
    fallback_seconds: float,
    sleep_fn: Callable[[float], object],
    log_fn: Callable[[str], object],
) -> None:
    seconds = max(0.0, fallback_seconds)
    log_fn(f"{reason}; sleeping {seconds:g}s after rate limit")
    sleep_fn(seconds)


def wait_for_quota(
    *,
    usage_script: str | Path,
    q5: str,
    q7: str,
    max_waits: str,
    claude_alias: str,
    sleep_fn: Callable[[float], object] = time.sleep,
    log_fn: Callable[[str], object] = print,
    reactive: bool = False,
    fallback_seconds: float | None = None,
    agent: str = "claude-code",
    model: str | None = None,
) -> int:
    """Wait for quota availability of *agent*. q5 and q7 are the short- and
    long-window thresholds (named after Claude's 5-hour and 7-day windows).

    Preflight calls are fail-open when usage cannot be inspected. Reactive
    calls follow an adapter's exit 75 and therefore always sleep at least once,
    even when the usage endpoint is unavailable or has not caught up yet.
    An agent without a check in QUOTA_CHECKS is not gated before work; after a
    rate limit it sleeps the fallback.
    """
    waits = 0
    if fallback_seconds is None:
        fallback_seconds = RATE_LIMIT_FALLBACK_SECONDS if reactive else QUOTA_POLL_FALLBACK_SECONDS

    check = check_for_agent(agent)
    if check is None:
        if reactive:
            _sleep_fallback(
                reason=f"No quota reset endpoint for {agent} ({no_check_reason(agent)})",
                fallback_seconds=fallback_seconds,
                sleep_fn=sleep_fn,
                log_fn=log_fn,
            )
        return 0
    query = QuotaQuery(usage_script=Path(usage_script), claude_alias=claude_alias, model=model)

    while True:
        try:
            status = check(query)
        except Exception:  # a failing check must not stop the run
            status = QuotaStatus(error="fetch")
        if status.error == "unavailable":
            if reactive and waits == 0:
                _sleep_fallback(
                    reason="WARN: usage fetch failed",
                    fallback_seconds=fallback_seconds,
                    sleep_fn=sleep_fn,
                    log_fn=log_fn,
                )
            return 0

        if status.error == "fetch":
            if reactive and waits == 0:
                _sleep_fallback(
                    reason="WARN: usage fetch failed",
                    fallback_seconds=fallback_seconds,
                    sleep_fn=sleep_fn,
                    log_fn=log_fn,
                )
            else:
                log_fn("WARN: usage fetch failed, proceeding")
            return 0

        try:
            over = over_windows(status, q5, q7) if not status.error else None
        except ValueError:
            over = None
        if over is None:
            if reactive and waits == 0:
                _sleep_fallback(
                    reason="WARN: usage parse failed",
                    fallback_seconds=fallback_seconds,
                    sleep_fn=sleep_fn,
                    log_fn=log_fn,
                )
            else:
                log_fn("WARN: usage parse failed, proceeding")
            return 0

        if not over:
            if reactive and waits == 0:
                _sleep_fallback(
                    reason="Quota API is below the configured thresholds",
                    fallback_seconds=fallback_seconds,
                    sleep_fn=sleep_fn,
                    log_fn=log_fn,
                )
            return 0

        waits += 1
        wait_limit = int(max_waits)
        # A reactive call must honor the adapter's rate-limit signal with at
        # least one wait, even if QUOTA_MAX_WAITS was configured as zero.
        effective_limit = max(wait_limit, 1) if reactive else wait_limit
        if waits > effective_limit:
            log_fn(f"ERROR: quota still over limit after {max_waits} waits, aborting")
            raise SystemExit(1)

        window, threshold = over[0]
        check_text = describe(window, threshold)
        reset_at = window.resets_at
        sleep_seconds: float
        if reset_at:
            sleep_seconds = _epoch(reset_at) - int(time.time()) + 120
            if sleep_seconds < 60:
                sleep_seconds = 60
        else:
            sleep_seconds = fallback_seconds
        if sleep_seconds > MAX_QUOTA_WAIT_SECONDS:
            log_fn(
                f"ERROR: {agent} is over quota: {check_text}; the reset is {sleep_seconds / 86400:.1f} days away, "
                "past the 7-day wait limit, so not waiting"
            )
            raise SystemExit(1)
        log_fn(f"Quota: {check_text} - sleeping {sleep_seconds:g}s (wait {waits}/{max_waits})")
        sleep_fn(sleep_seconds)


# Backward-compatible private name used by pipelinelib and its tests.
_quota_check = quota_check
__SPECULAR_FILE_END__
cat > 'src/specular/rename_check.py' <<'__SPECULAR_FILE_END__'
"""Refuse to run with settings from before the Specula → Specular rename.

Specular no longer reads the ``SPECULA_*`` variables or the ``.specula/sandbox.json``
files that Specula used. Ignoring them silently would change behavior without
notice (for example, running without the requested sandbox, or with a default
sandbox policy instead of the user's tightened one), so entry points stop and
say what to rename. Only variable names Specula actually used are checked:
agent-written scripts may define other ``SPECULA_*`` variables of their own.
"""

from __future__ import annotations

import os
import shlex
import sys
from collections.abc import Mapping
from pathlib import Path

LEGACY_NAMES = frozenset(
    {
        "SPECULA_ACTIVITY_LOG",
        "SPECULA_AGENT",
        "SPECULA_BYOM_PATH",
        "SPECULA_CI_BORROW_LEASE",
        "SPECULA_CI_BRANCH",
        "SPECULA_CI_CONFIRMATION",
        "SPECULA_CI_DIR",
        "SPECULA_CI_ENVIRONMENT",
        "SPECULA_CI_EVENT_LOCK_FD",
        "SPECULA_CI_LOCK_FD",
        "SPECULA_CI_RECEIPT",
        "SPECULA_CLAUDE_ALIAS",
        "SPECULA_CONTEXT",
        "SPECULA_CONTEXT_AGENT",
        "SPECULA_CONTEXT_CODEX_CONFIG",
        "SPECULA_CONTEXT_MCP_CONFIG",
        "SPECULA_CONTEXT_MCP_JSON",
        "SPECULA_CONTEXT_PYTHON",
        "SPECULA_CONTEXT_REQUEST",
        "SPECULA_CONTEXT_TOKEN",
        "SPECULA_COPY_ARTIFACT",
        "SPECULA_DELEGATION",
        "SPECULA_EFFORT",
        "SPECULA_FRESH_CONTEXT",
        "SPECULA_INVOCATION_ID",
        "SPECULA_LITE_CACHE",
        "SPECULA_LITE_JAVA",
        "SPECULA_MANUAL_RESUME",
        "SPECULA_MODEL",
        "SPECULA_NOTES",
        "SPECULA_PHASE",
        "SPECULA_PIPELINE_LOG",
        "SPECULA_PROGRESS",
        "SPECULA_QUOTA_5H",
        "SPECULA_QUOTA_7D",
        "SPECULA_QUOTA_MAX_WAITS",
        "SPECULA_RATE_LIMIT_REACTIVE",
        "SPECULA_RATE_LIMIT_RETRIES",
        "SPECULA_RESOURCE_INVOCATION",
        "SPECULA_RESOURCE_PHASE",
        "SPECULA_RESOURCE_ROOT",
        "SPECULA_RESUME_EFFORT",
        "SPECULA_RESUME_MODEL",
        "SPECULA_RESUME_STATE",
        "SPECULA_ROOT",
        "SPECULA_RULES",
        "SPECULA_RUN_DIR",
        "SPECULA_RUN_LOCK_FD",
        "SPECULA_SANDBOX",
        "SPECULA_SANDBOX_BACKEND",
        "SPECULA_SANDBOX_CAPABILITY",
        "SPECULA_SANDBOX_CONFIG",
        "SPECULA_SANDBOX_EXTRA_WRITE",
        "SPECULA_SKILLS",
        "SPECULA_SOURCE_SNAPSHOT",
        "SPECULA_SRC",
        "SPECULA_STOP_GATE",
        "SPECULA_STOP_GATE_CAP",
        "SPECULA_STOP_GATE_WORK_DIR",
        "SPECULA_STRICT_OUTPUTS",
        "SPECULA_TARGET_REPO_DIR",
        "SPECULA_TLC_ADMISSION_STATUS",
        "SPECULA_TLC_AUTO_WORKERS",
        "SPECULA_TLC_MEMORY_LIMIT",
        "SPECULA_TLC_RESOURCE_DIR",
        "SPECULA_TLC_SCOPE",
        "SPECULA_TLC_TOOL",
        "SPECULA_TLC_TOOL_CODEX",
        "SPECULA_TLC_TOOL_CONFIG",
        "SPECULA_TLC_TOOL_EXTENSION",
        "SPECULA_TLC_TOOL_JSON",
        "SPECULA_TLC_TOOL_LIFELINE_FD",
        "SPECULA_TLC_TOOL_OWNER",
        "SPECULA_TLC_TOOL_PARENT",
        "SPECULA_TLC_TOOL_PARENT_LOCK",
        "SPECULA_TLC_TOOL_PYTHON",
        "SPECULA_TLC_TOOL_STOP_FILE",
        "SPECULA_TLC_TOOL_WORKER_LOCK",
        "SPECULA_TLC_WORKER_LIMIT",
        "SPECULA_WORK_DIR",
    }
)


def legacy_variables(environ: Mapping[str, str] | None = None) -> list[str]:
    env = os.environ if environ is None else environ
    return sorted(name for name in env if name in LEGACY_NAMES)


def legacy_message(names: list[str]) -> str:
    lines = ["Specula has been renamed to Specular. Rename these environment variables, then rerun:"]
    lines += [f"  {name} -> SPECULAR_{name.removeprefix('SPECULA_')}" for name in names]
    lines.append('See "Switching from Specula" in docs/Usage.md.')
    return "\n".join(lines) + "\n"


def legacy_sandbox_configs(
    environ: Mapping[str, str] | None = None, cwd: Path | None = None, home: Path | None = None
) -> list[Path]:
    """Pre-rename sandbox configs that a sandboxed run would now silently skip."""
    env = os.environ if environ is None else environ
    if env.get("SPECULAR_SANDBOX", "").lower() != "on" or env.get("SPECULAR_SANDBOX_CONFIG"):
        return []
    # Follow the resolution order (launch directory, then home): the first
    # config found wins, so a legacy file behind a current one is never read.
    for base in dict.fromkeys((Path.cwd() if cwd is None else cwd, Path.home() if home is None else home)):
        if (base / ".specular" / "sandbox.json").exists():
            return []
        if (base / ".specula" / "sandbox.json").is_file():
            return [base / ".specula" / "sandbox.json"]
    return []


def legacy_sandbox_message(configs: list[Path]) -> str:
    lines = ["Specula has been renamed to Specular. Move your sandbox configuration, then rerun:"]
    for config in configs:
        target = config.parent.with_name(".specular")
        lines.append(
            f"  mkdir -p {shlex.quote(str(target))} && mv {shlex.quote(str(config))} {shlex.quote(str(target))}/"
        )
    lines.append('See "Switching from Specula" in docs/Usage.md.')
    return "\n".join(lines) + "\n"


def exit_on_legacy_settings(environ: Mapping[str, str] | None = None) -> None:
    names = legacy_variables(environ)
    if names:
        sys.stderr.write(legacy_message(names))
        raise SystemExit(1)
    configs = legacy_sandbox_configs(environ)
    if configs:
        sys.stderr.write(legacy_sandbox_message(configs))
        raise SystemExit(1)
__SPECULAR_FILE_END__
cat > 'src/specular/resource_summary.py' <<'__SPECULAR_FILE_END__'
"""Per-target human summaries and lightweight resource accounting.

Each target owns its resource records and summary state. Completed records
contain immutable usage snapshots; interrupted records only mark that target as
incomplete. The final report embeds an agent-written findings fragment only
after the run completes. Missing or partial resource data never blocks the pipeline.
"""

from __future__ import annotations

import hashlib
import html
import json
import math
import os
import re
import secrets
import stat
import sys
import threading
import time
from collections.abc import Iterable, Mapping
from contextlib import suppress
from dataclasses import dataclass, field
from pathlib import Path, PurePosixPath, PureWindowsPath

STATE_FILENAME = ".resource-summary-state.json"
SUMMARY_FILENAME = "summary.md"
FINDINGS_SUMMARY_FILENAME = ".summary-findings.md"
INVOCATION_DIRNAME = ".resource-summary-invocations"
RESOURCE_INVOCATION_ENV = "SPECULAR_RESOURCE_INVOCATION"
RESOURCE_ROOT_ENV = "SPECULAR_RESOURCE_ROOT"
RESOURCE_PHASE_ENV = "SPECULAR_RESOURCE_PHASE"

_INVOCATION_ID_RE = re.compile(r"^[0-9a-f]{32}$")
_USAGE_ATTEMPT_RE = re.compile(r"^(?P<stem>.+)\.attempt-(?P<attempt>[1-9][0-9]*)\.json$")
_LINK_MARKUP_RES = (
    re.compile(r"!?\[[^\]\n]+\]\([^\)\n]+\)"),
    re.compile(r"!?\[[^\]\n]+\]\[[^\]\n]*\]"),
    re.compile(r"(?m)^\s*\[[^\]\n]+\]:\s*\S+"),
    re.compile(r"(?i)<\s*(?:a|img)\b[^>]*(?:href|src)\s*="),
    re.compile(r"(?i)<[^<>\n]+\.(?:md|html?)(?:#[^<>\n]*)?>"),
)


@dataclass(frozen=True)
class PhaseDefinition:
    key: str
    label: str
    static_sources: tuple[str, ...]


PHASES = (
    PhaseDefinition("phase1", "Phase 1", ("agent.usage.json", "review-analysis.usage.json")),
    PhaseDefinition("phase2", "Phase 2", ("spec-gen.usage.json", "spec/review-specgen.usage.json")),
    PhaseDefinition("phase2_5", "Phase 2.5", ("harness-gen.usage.json",)),
    PhaseDefinition(
        "phase3",
        "Phase 3",
        ("spec-validation.usage.json", "spec/review-validation.usage.json"),
    ),
    PhaseDefinition(
        "phase4a",
        "Phase 4a",
        ("bug-confirmation.usage.json", "spec-repair.usage.json", "spec/.consolidate.usage.json"),
    ),
    PhaseDefinition("phase4b", "Phase 4b", ("bug-classification.usage.json",)),
)
PHASE_BY_KEY = {phase.key: phase for phase in PHASES}
INCREMENTAL_PHASE = PhaseDefinition("incremental", "Incremental workflow", ("incremental.usage.json",))
PHASE_BY_KEY[INCREMENTAL_PHASE.key] = INCREMENTAL_PHASE
# Single-session orchestration runs Phases 1-3 and their repairs in one main session.
MAIN_PHASE = PhaseDefinition("main", "Main session (Phases 1-3)", ("main.usage.json",))
PHASE_BY_KEY[MAIN_PHASE.key] = MAIN_PHASE

_TURN_USAGE_RE = re.compile(r"^turn[0-9]{2}_(?:A|B|A-repair)\.usage\.json$")
_FINDING_ID_RE = re.compile(r"^[A-Za-z0-9._-]+$")
_IMPACT_FINDING_STATUSES = frozenset({"REPRODUCED", "MASKED", "ENV_LIMITED"})
_REPORT_STATUSES = (
    "PENDING REPAIR",
    "FALSE POSITIVE",
    "NEEDS MORE INFO",
    "ENV_LIMITED",
    "REPRODUCED",
    "INCOMPLETE",
    "DEFERRED",
    "DROPPED",
    "FIXED",
    "MASKED",
)
CLASSIFICATION_SKIPPED_LIMIT = "Final findings reporting was skipped."


@dataclass
class PhaseState:
    runtime_seconds: float = 0.0
    runtime_observed: bool = False
    runtime_incomplete: bool = False
    total_tokens: int = 0
    cached_input_tokens: int = 0
    tokens_observed: bool = False
    cost_usd: float = 0.0
    cost_observed: bool = False
    usage_incomplete: bool = False

    def to_object(self) -> dict[str, object]:
        return {
            "runtime_seconds": self.runtime_seconds,
            "runtime_observed": self.runtime_observed,
            "runtime_incomplete": self.runtime_incomplete,
            "total_tokens": self.total_tokens,
            "cached_input_tokens": self.cached_input_tokens,
            "tokens_observed": self.tokens_observed,
            "cost_usd": self.cost_usd,
            "cost_observed": self.cost_observed,
            "usage_incomplete": self.usage_incomplete,
        }

    @classmethod
    def from_object(cls, value: object) -> PhaseState:
        data = _string_mapping(value)
        if data is None:
            return cls(runtime_incomplete=True, usage_incomplete=True)
        runtime = _nonnegative_float(data.get("runtime_seconds"))
        tokens = _nonnegative_int(data.get("total_tokens"))
        cached = _nonnegative_int(data.get("cached_input_tokens"))
        cost = _nonnegative_float(data.get("cost_usd"))
        valid_tokens = tokens is not None and cached is not None and cached <= tokens
        return cls(
            runtime_seconds=runtime or 0.0,
            runtime_observed=data.get("runtime_observed") is True and runtime is not None,
            runtime_incomplete=data.get("runtime_incomplete") is True or runtime is None,
            total_tokens=tokens if valid_tokens and tokens is not None else 0,
            cached_input_tokens=cached if valid_tokens and cached is not None else 0,
            tokens_observed=data.get("tokens_observed") is True and valid_tokens,
            cost_usd=cost or 0.0,
            cost_observed=data.get("cost_observed") is True and cost is not None,
            usage_incomplete=data.get("usage_incomplete") is True or not valid_tokens or cost is None,
        )


@dataclass
class SessionState:
    total_tokens: int | None = None
    cached_input_tokens: int | None = None
    cost_usd: float | None = None

    def to_object(self) -> dict[str, object]:
        return {
            "total_tokens": self.total_tokens,
            "cached_input_tokens": self.cached_input_tokens,
            "cost_usd": self.cost_usd,
        }

    @classmethod
    def from_object(cls, value: object) -> SessionState:
        data = _string_mapping(value)
        if data is None:
            return cls()
        tokens = _optional_nonnegative_int(data.get("total_tokens"))
        cached = _optional_nonnegative_int(data.get("cached_input_tokens"))
        if tokens is not None and cached is not None and cached > tokens:
            tokens = None
            cached = None
        return cls(
            total_tokens=tokens,
            cached_input_tokens=cached,
            cost_usd=_optional_nonnegative_float(data.get("cost_usd")),
        )


@dataclass(frozen=True)
class RunDetails:
    """Small set of deterministic run metadata shown in the summary."""

    original_source_commit: str | None = None
    attempt_source_commit: str | None = None
    agent: str | None = None
    model: str | None = None
    reasoning_effort: str | None = None

    def to_object(self) -> dict[str, object]:
        return {
            "original_source_commit": self.original_source_commit,
            "attempt_source_commit": self.attempt_source_commit,
            "agent": self.agent,
            "model": self.model,
            "reasoning_effort": self.reasoning_effort,
        }

    @classmethod
    def from_object(cls, value: object) -> RunDetails:
        data = _string_mapping(value) or {}
        return cls(
            original_source_commit=_optional_string(data.get("original_source_commit")),
            attempt_source_commit=_optional_string(data.get("attempt_source_commit")),
            agent=_optional_string(data.get("agent")),
            model=_optional_string(data.get("model")),
            reasoning_effort=_optional_string(data.get("reasoning_effort")),
        )


# Provider-policy recovery events counted per target (specular.policy_recovery).
POLICY_EVENTS = ("interruption", "compaction", "fresh_conversation")


@dataclass
class TargetState:
    target: str
    run_complete: bool = False
    history_incomplete: bool = False
    # The main-session phase is recorded only once observed, so phased state
    # files keep their existing shape.
    phases: dict[str, PhaseState] = field(
        default_factory=lambda: {key: PhaseState() for key in PHASE_BY_KEY if key != MAIN_PHASE.key}
    )
    invocation_signatures: dict[str, str] = field(default_factory=dict)
    sessions: dict[str, SessionState] = field(default_factory=dict)
    maximum_parallelism: str = "-"
    tlc_memory_limit: str = "-"
    tlc_worker_limit: str = "-"
    run_details: RunDetails = field(default_factory=RunDetails)
    validation_limits: tuple[str, ...] = ()
    findings_summary_enabled: bool = True
    policy_recovery: dict[str, int] = field(default_factory=dict)

    def to_object(self) -> dict[str, object]:
        document = self._base_object()
        if any(self.policy_recovery.values()):
            # Absent until recovery happens, so existing state files keep their shape.
            document["policy_recovery"] = dict(self.policy_recovery)
        return document

    def _base_object(self) -> dict[str, object]:
        return {
            "version": 1,
            "target": self.target,
            "run_complete": self.run_complete,
            "history_incomplete": self.history_incomplete,
            "phases": {key: phase.to_object() for key, phase in self.phases.items()},
            "invocation_signatures": self.invocation_signatures,
            "sessions": {key: session.to_object() for key, session in self.sessions.items()},
            "configuration": {
                "maximum_parallelism": self.maximum_parallelism,
                "tlc_memory_limit": self.tlc_memory_limit,
                "tlc_worker_limit": self.tlc_worker_limit,
            },
            "run_details": self.run_details.to_object(),
            "validation_limits": list(self.validation_limits),
            "findings_summary_enabled": self.findings_summary_enabled,
        }

    @classmethod
    def from_object(cls, value: object, expected_target: str) -> TargetState | None:
        data = _string_mapping(value)
        if data is None or data.get("version") != 1 or data.get("target") != expected_target:
            return None
        invocation_signatures = _invocation_signature_mapping(data.get("invocation_signatures", {}))
        if invocation_signatures is None:
            return None
        phases_data = _string_mapping(data.get("phases")) or {}
        phases = {phase.key: PhaseState.from_object(phases_data.get(phase.key)) for phase in PHASES}
        phases["incremental"] = (
            PhaseState.from_object(phases_data["incremental"]) if "incremental" in phases_data else PhaseState()
        )
        if MAIN_PHASE.key in phases_data:
            phases[MAIN_PHASE.key] = PhaseState.from_object(phases_data[MAIN_PHASE.key])
        configuration = _string_mapping(data.get("configuration")) or {}
        return cls(
            target=expected_target,
            run_complete=data.get("run_complete") is True,
            history_incomplete=data.get("history_incomplete") is True,
            phases=phases,
            invocation_signatures=invocation_signatures,
            sessions=_session_mapping(data.get("sessions")),
            maximum_parallelism=_optional_string(configuration.get("maximum_parallelism")) or "-",
            tlc_memory_limit=_optional_string(configuration.get("tlc_memory_limit")) or "-",
            tlc_worker_limit=_optional_string(configuration.get("tlc_worker_limit")) or "-",
            run_details=RunDetails.from_object(data.get("run_details")),
            validation_limits=_string_tuple(data.get("validation_limits")),
            findings_summary_enabled=data.get("findings_summary_enabled") is not False,
            policy_recovery=_policy_counts(data.get("policy_recovery")) or {},
        )


@dataclass(frozen=True)
class UsageRecord:
    agent: str
    session_id: str | None
    total_tokens: int | None
    cached_input_tokens: int | None
    cost_usd: float | None
    complete: bool


class ResourceInvocationRecorder:
    """Write one active or completed record inside each started target."""

    def __init__(self, root: Path, phase: str, invocation_id: str) -> None:
        self._root = Path(os.path.abspath(root))
        if phase not in PHASE_BY_KEY or _INVOCATION_ID_RE.fullmatch(invocation_id) is None:
            raise ValueError("invalid resource invocation identity")
        self._phase = phase
        self._invocation_id = invocation_id
        self._lock = threading.Lock()
        self._started: dict[str, float] = {}
        self._elapsed: dict[str, float] = {}
        self._work_dirs: dict[str, Path] = {}
        self._usage_paths: dict[str, list[str]] = {}
        self._continued_usage: dict[str, set[str]] = {}
        self._usage_failed: set[str] = set()
        # Usage paths whose latest noted invocation never started its agent.
        self._forgotten: dict[str, set[str]] = {}
        self._finished: set[str] = set()
        self._policy: dict[str, dict[str, int]] = {}

    @classmethod
    def from_environment(cls) -> ResourceInvocationRecorder | None:
        raw_root = os.environ.get(RESOURCE_ROOT_ENV)
        invocation_id = os.environ.get(RESOURCE_INVOCATION_ENV)
        phase = os.environ.get(RESOURCE_PHASE_ENV)
        if (
            raw_root is None
            or invocation_id is None
            or phase not in PHASE_BY_KEY
            or _INVOCATION_ID_RE.fullmatch(invocation_id) is None
        ):
            return None
        try:
            return cls(Path(raw_root), phase, invocation_id)
        except (OSError, UnicodeError, ValueError):
            return None

    def start_target(self, name: str, work_dir: Path) -> None:
        with self._lock:
            absolute_work_dir = Path(os.path.abspath(work_dir))
            existing_work_dir = self._work_dirs.get(name)
            if existing_work_dir is not None and existing_work_dir != absolute_work_dir:
                raise ValueError(f"resource target started twice with conflicting state: {name}")
            if name in self._finished:
                return
            if name in self._started:
                return
            if existing_work_dir is None:
                _prepare_work_dir(self._root, absolute_work_dir)
                path = self._record_path(absolute_work_dir)
                _prepare_work_dir(absolute_work_dir, path.parent)
                self._work_dirs[name] = absolute_work_dir
                self._elapsed[name] = 0.0
                self._usage_paths[name] = []
                self._continued_usage[name] = set()
                self._forgotten[name] = set()
            self._started[name] = time.monotonic()
            self._publish(
                name,
                {
                    "version": 1,
                    "invocation_id": self._invocation_id,
                    "phase": self._phase,
                    "target": name,
                    "status": "active",
                },
            )

    def note_agent(
        self,
        work_dir: Path,
        usage_path: Path,
        *,
        attempt: int = 1,
        archived_usage_path: Path | None = None,
    ) -> None:
        if isinstance(attempt, bool) or not isinstance(attempt, int) or attempt < 1:
            raise ValueError("resource agent attempt must be a positive integer")
        absolute_work_dir = Path(os.path.abspath(work_dir))
        absolute_usage = Path(os.path.abspath(usage_path))
        absolute_archive = Path(os.path.abspath(archived_usage_path)) if archived_usage_path is not None else None
        with self._lock:
            for name, expected_work_dir in self._work_dirs.items():
                if name not in self._started or expected_work_dir != absolute_work_dir:
                    continue
                try:
                    usage_relative = _relative_path(expected_work_dir, absolute_usage)
                    if not _allowed_usage_path(self._phase, usage_relative):
                        raise ValueError(f"unexpected resource usage path: {usage_relative}")
                    previous_index = next(
                        (
                            index
                            for index in range(len(self._usage_paths[name]) - 1, -1, -1)
                            if self._usage_paths[name][index] == usage_relative
                        ),
                        None,
                    )
                    # After a forgotten invocation this one still follows the
                    # invocations recorded here, not an earlier record.
                    follows_forgotten = usage_relative in self._forgotten[name]
                    self._forgotten[name].discard(usage_relative)
                    if attempt > 1 and previous_index is None and not follows_forgotten:
                        logical_relative = _canonical_usage_path(self._phase, usage_relative)
                        assert logical_relative is not None
                        self._continued_usage[name].add(logical_relative)
                    if previous_index is not None:
                        expected_archive = absolute_usage.with_name(
                            f"{absolute_usage.stem}.attempt-{attempt - 1}{absolute_usage.suffix}"
                        )
                        if attempt > 1 and absolute_archive == expected_archive:
                            archive_relative = _relative_path(expected_work_dir, expected_archive)
                            if _canonical_usage_path(self._phase, archive_relative) == usage_relative:
                                self._usage_paths[name][previous_index] = archive_relative
                            else:
                                self._usage_failed.add(name)
                        else:
                            self._usage_failed.add(name)
                    _clear_stale_usage(expected_work_dir, absolute_usage)
                except (OSError, UnicodeError, ValueError):
                    self._usage_failed.add(name)
                    raise
                self._usage_paths[name].append(usage_relative)
                return
            raise ValueError(f"resource target is not active: {absolute_work_dir}")

    def forget_agent(self, work_dir: Path, usage_path: Path) -> None:
        """Forget the invocation last noted for ``usage_path``: its agent never started.

        It wrote no usage and left nothing to archive, so it is neither missing
        usage nor a gap before the next invocation of the same turn.
        """
        absolute_work_dir = Path(os.path.abspath(work_dir))
        absolute_usage = Path(os.path.abspath(usage_path))
        with self._lock:
            for name, expected_work_dir in self._work_dirs.items():
                if expected_work_dir != absolute_work_dir or name in self._finished:
                    continue
                usage_relative = _relative_path(expected_work_dir, absolute_usage)
                paths = self._usage_paths[name]
                for index in range(len(paths) - 1, -1, -1):
                    if paths[index] == usage_relative:
                        del paths[index]
                        self._forgotten[name].add(usage_relative)
                        break
                return

    def note_policy(self, work_dir: Path, event: str) -> None:
        """Count one provider-policy recovery event for the target owning ``work_dir``."""
        if event not in POLICY_EVENTS:
            raise ValueError(f"unknown policy recovery event: {event}")
        absolute_work_dir = Path(os.path.abspath(work_dir))
        with self._lock:
            for name, expected_work_dir in self._work_dirs.items():
                if expected_work_dir == absolute_work_dir and name not in self._finished:
                    counts = self._policy.setdefault(name, {})
                    counts[event] = counts.get(event, 0) + 1
                    return

    def pause_target(self, name: str) -> None:
        """Stop the current timing segment while a target waits to retry."""
        with self._lock:
            self._pause_target(name)

    def finish_target(self, name: str) -> None:
        with self._lock:
            work_dir = self._work_dirs.get(name)
            if work_dir is None or name in self._finished:
                return
            self._pause_target(name)
            snapshots, usage_complete = _snapshot_usage(
                work_dir,
                self._phase,
                self._usage_paths.get(name, []),
                self._continued_usage.get(name, set()),
            )
            usage_complete = usage_complete and name not in self._usage_failed
            document: dict[str, object] = {
                "version": 1,
                "invocation_id": self._invocation_id,
                "phase": self._phase,
                "target": name,
                "status": "completed",
                "elapsed_seconds": self._elapsed[name],
                "usage_complete": usage_complete,
                "usage": snapshots,
            }
            if self._continued_usage[name]:
                document["continued_usage"] = sorted(self._continued_usage[name])
            if any(self._policy.get(name, {}).values()):
                document["policy_recovery"] = dict(self._policy[name])
            self._publish(name, document)
            self._finished.add(name)

    def _pause_target(self, name: str) -> None:
        started_at = self._started.pop(name, None)
        if started_at is None:
            return
        self._elapsed[name] = math.fsum((self._elapsed[name], max(0.0, time.monotonic() - started_at)))

    def _record_path(self, work_dir: Path) -> Path:
        return work_dir / INVOCATION_DIRNAME / f"{self._invocation_id}.json"

    def _publish(self, name: str, document: dict[str, object]) -> None:
        work_dir = self._work_dirs[name]
        content = json.dumps(document, indent=2, sort_keys=True) + "\n"
        _atomic_write(work_dir, self._record_path(work_dir), content)


class ResourceSummaryTracker:
    """Maintain resource checkpoints and summaries for a pipeline's targets."""

    def __init__(
        self,
        targets: Mapping[str, Path],
        output_root: Path,
        maximum_parallelism: str,
        tlc_memory_limit: str,
        tlc_worker_limit: str,
        run_details: RunDetails | Mapping[str, RunDetails] | None = None,
        validation_limits: Iterable[str] = (),
        findings_summary_enabled: bool = True,
    ) -> None:
        self._targets = {name: Path(os.path.abspath(path)) for name, path in targets.items()}
        self._output_root = Path(os.path.abspath(output_root))
        self._maximum_parallelism = maximum_parallelism
        self._tlc_memory_limit = tlc_memory_limit
        self._tlc_worker_limit = tlc_worker_limit
        if isinstance(run_details, Mapping):
            self._run_details = {name: run_details.get(name, RunDetails()) for name in self._targets}
        else:
            common_details = run_details or RunDetails()
            self._run_details = {name: common_details for name in self._targets}
        self._validation_limits = tuple(
            limit for limit in validation_limits if isinstance(limit, str) and limit.strip()
        )
        self._findings_summary_enabled = findings_summary_enabled
        self._states: dict[str, TargetState] = {}

    def initialize(self, resume: bool, *, restart_names: Iterable[str] = ()) -> None:
        """Create fresh state, or consume only durable target-local records."""
        restarted = set(restart_names)
        for name, work_dir in self._targets.items():
            try:
                _prepare_work_dir(self._output_root, work_dir)
                state = self._load_state(name, work_dir) if resume else None
                if state is None:
                    prior_evidence = resume and self._has_prior_resource_evidence(name, work_dir)
                    state = TargetState(target=name, history_incomplete=prior_evidence)
                    incoming = self._run_details[name]
                    state.run_details = RunDetails(
                        original_source_commit=(
                            incoming.original_source_commit
                            or (None if prior_evidence else incoming.attempt_source_commit)
                        ),
                        attempt_source_commit=incoming.attempt_source_commit,
                        agent=incoming.agent,
                        model=incoming.model,
                        reasoning_effort=incoming.reasoning_effort,
                    )
                if resume:
                    self._consume_pending_records(name, work_dir, state)
                if name in restarted:
                    state.run_complete = False
                    incoming = self._run_details[name]
                    state.run_details = RunDetails(
                        original_source_commit=(
                            state.run_details.original_source_commit or incoming.original_source_commit
                        ),
                        attempt_source_commit=incoming.attempt_source_commit,
                        agent=incoming.agent,
                        model=incoming.model,
                        reasoning_effort=incoming.reasoning_effort,
                    )
                elif resume and state.run_details == RunDetails():
                    incoming = self._run_details[name]
                    state.run_details = RunDetails(
                        original_source_commit=incoming.original_source_commit,
                        agent=incoming.agent,
                        model=incoming.model,
                        reasoning_effort=incoming.reasoning_effort,
                    )
                state.maximum_parallelism = self._maximum_parallelism
                state.tlc_memory_limit = self._tlc_memory_limit
                state.tlc_worker_limit = self._tlc_worker_limit
                state.validation_limits = self._validation_limits
                state.findings_summary_enabled = self._findings_summary_enabled
                self._states[name] = state
                self._publish(name)
            except (OSError, UnicodeError, ValueError) as exc:
                self._warn(name, str(exc))

    def capture_invocation(
        self,
        phase: str,
        names: Iterable[str],
        invocation_id: str,
    ) -> None:
        """Capture one completed local record without charging siblings."""
        if not self._valid_phase(phase) or _INVOCATION_ID_RE.fullmatch(invocation_id) is None:
            return
        for name in self._selected(names):
            work_dir = self._targets[name]
            state = self._states[name]
            try:
                record = self._load_invocation(name, work_dir, invocation_id)
                if record is None:
                    continue
                if record["phase"] != phase:
                    raise ValueError("resource record phase does not match its launcher")
                self._consume_record(state, invocation_id, record)
                self._publish(name)
            except (OSError, UnicodeError, ValueError) as exc:
                self._mark_incomplete(state, phase)
                self._warn(name, str(exc))
                self._publish(name)

    def complete_run(self, names: Iterable[str] | None = None) -> None:
        """Mark normal pipeline completion; metric gaps remain visibly partial."""
        selected = list(self._states) if names is None else self._selected(names)
        for name in selected:
            state = self._states[name]
            state.run_complete = True
            self._publish(name)

    def add_validation_limits(self, name: str, limits: Iterable[str]) -> None:
        """Add limits found during this run (e.g. at a handoff) to one target's summary."""
        state = self._states.get(name)
        if state is None:
            return
        added = tuple(
            limit
            for limit in dict.fromkeys(limits)
            if isinstance(limit, str) and limit.strip() and limit not in state.validation_limits
        )
        if added:
            state.validation_limits += added
            self._publish(name)

    def refresh(self) -> None:
        """Regenerate every user-facing summary from its in-memory state."""
        for name in self._states:
            self._publish(name)

    def usage(self, name: str) -> RunUsage | None:
        """Cumulative usage across resumed attempts, even if a state write failed."""
        state = self._states.get(name)
        return _recorded_usage(state) if state is not None else None

    def _load_state(self, name: str, work_dir: Path) -> TargetState | None:
        path = work_dir / STATE_FILENAME
        if not path.exists():
            return None
        raw = _read_safe_file(work_dir, path)
        try:
            document: object = json.loads(raw)
        except json.JSONDecodeError:
            return None
        return TargetState.from_object(document, name)

    def _consume_pending_records(self, name: str, work_dir: Path, state: TargetState) -> None:
        records, invalid = self._invocation_records(name, work_dir)
        if invalid:
            state.history_incomplete = True
            state.run_complete = False
            self._warn(name, "one or more local resource records could not be read")
        for invocation_id, record in records:
            self._consume_record(state, invocation_id, record)

    def _invocation_records(
        self,
        name: str,
        work_dir: Path,
    ) -> tuple[list[tuple[str, dict[str, object]]], bool]:
        directory = work_dir / INVOCATION_DIRNAME
        try:
            directory.lstat()
        except FileNotFoundError:
            return [], False
        except OSError:
            return [], True
        if not _safe_directory(work_dir, directory):
            return [], True
        try:
            entries = sorted(directory.iterdir(), key=lambda path: path.name)
        except OSError:
            return [], True
        records: list[tuple[str, dict[str, object]]] = []
        invalid = False
        for path in entries:
            match = re.fullmatch(r"([0-9a-f]{32})\.json", path.name)
            if match is None:
                continue
            invocation_id = match.group(1)
            try:
                record = self._load_invocation(name, work_dir, invocation_id)
            except (OSError, UnicodeError, ValueError):
                invalid = True
                continue
            if record is not None:
                records.append((invocation_id, record))
        return records, invalid

    def _has_prior_resource_evidence(self, name: str, work_dir: Path) -> bool:
        del name
        for filename in (STATE_FILENAME, SUMMARY_FILENAME, INVOCATION_DIRNAME):
            try:
                (work_dir / filename).lstat()
            except FileNotFoundError:
                continue
            except OSError:
                return True
            else:
                return True
        if any(
            _safe_regular_file(work_dir, work_dir / relative) for phase in PHASES for relative in phase.static_sources
        ):
            return True
        return bool(_confirmation_files(work_dir, _TURN_USAGE_RE))

    def _load_invocation(
        self,
        name: str,
        work_dir: Path,
        invocation_id: str,
    ) -> dict[str, object] | None:
        path = work_dir / INVOCATION_DIRNAME / f"{invocation_id}.json"
        try:
            path.lstat()
        except FileNotFoundError:
            return None
        except OSError as exc:
            raise OSError(f"cannot inspect resource record: {path}") from exc
        try:
            document: object = json.loads(_read_safe_file(work_dir, path))
        except json.JSONDecodeError as exc:
            raise ValueError(f"invalid resource record JSON: {path}") from exc
        record = _resource_record(document, name, invocation_id)
        if record is None:
            raise ValueError(f"invalid resource record: {path}")
        return record

    def _consume_record(
        self,
        state: TargetState,
        invocation_id: str,
        record: dict[str, object],
    ) -> None:
        phase = record["phase"]
        assert isinstance(phase, str)
        signature = _object_signature(record)
        previous = state.invocation_signatures.get(invocation_id)
        if previous is not None:
            if previous != signature:
                self._mark_incomplete(state, phase)
                state.invocation_signatures[invocation_id] = signature
            return
        state.run_complete = False
        if record["status"] == "active":
            self._mark_incomplete(state, phase)
        else:
            self._account_completed_record(state, phase, record)
        state.invocation_signatures[invocation_id] = signature

    @staticmethod
    def _mark_incomplete(state: TargetState, phase: str) -> None:
        state.phases.setdefault(phase, PhaseState()).runtime_incomplete = True
        state.phases[phase].usage_incomplete = True
        state.history_incomplete = True
        state.run_complete = False

    def _account_completed_record(
        self,
        state: TargetState,
        phase: str,
        record: dict[str, object],
    ) -> None:
        phase_state = state.phases.setdefault(phase, PhaseState())
        elapsed = _nonnegative_float(record.get("elapsed_seconds"))
        assert elapsed is not None
        phase_state.runtime_seconds = math.fsum((phase_state.runtime_seconds, elapsed))
        phase_state.runtime_observed = True
        usage = _record_usage(phase, record)
        assert usage is not None
        continued_usage = _record_continued_usage(phase, record)
        assert continued_usage is not None
        if record.get("usage_complete") is not True:
            phase_state.usage_incomplete = True
        usage, retry_complete = _select_retry_usage(phase, usage, continued_usage)
        if not retry_complete:
            phase_state.usage_incomplete = True
        for relative, snapshot in usage:
            self._accumulate_record(state, phase, relative, snapshot)
        for event, count in (_policy_counts(record.get("policy_recovery", {})) or {}).items():
            state.policy_recovery[event] = state.policy_recovery.get(event, 0) + count
        if not usage and record.get("usage_complete") is True and retry_complete:
            phase_state.tokens_observed = True
            phase_state.cost_observed = True

    @staticmethod
    def _accumulate_record(
        state: TargetState,
        phase: str,
        relative: str,
        record: UsageRecord,
    ) -> None:
        phase_state = state.phases.setdefault(phase, PhaseState())
        if not record.complete:
            phase_state.usage_incomplete = True

        cumulative_session = record.agent in {"codex", "copilot-cli"} and record.session_id is not None
        if not cumulative_session:
            if record.total_tokens is not None and record.cached_input_tokens is not None:
                phase_state.total_tokens += record.total_tokens
                phase_state.cached_input_tokens += record.cached_input_tokens
                phase_state.tokens_observed = True
            if record.cost_usd is not None:
                phase_state.cost_usd = math.fsum((phase_state.cost_usd, record.cost_usd))
                phase_state.cost_observed = True
            return

        logical_relative = _canonical_usage_path(phase, relative)
        assert logical_relative is not None
        identity_seed = f"{phase}\0{logical_relative}\0{record.agent}\0{record.session_id}"
        identity = hashlib.sha256(identity_seed.encode("utf-8", errors="replace")).hexdigest()
        previous = state.sessions.get(identity, SessionState())

        if record.total_tokens is not None and record.cached_input_tokens is not None:
            if previous.total_tokens is None and previous.cached_input_tokens is None:
                phase_state.total_tokens += record.total_tokens
                phase_state.cached_input_tokens += record.cached_input_tokens
                previous.total_tokens = record.total_tokens
                previous.cached_input_tokens = record.cached_input_tokens
            elif (
                previous.total_tokens is None
                or previous.cached_input_tokens is None
                or record.total_tokens < previous.total_tokens
                or record.cached_input_tokens < previous.cached_input_tokens
            ):
                phase_state.usage_incomplete = True
            else:
                phase_state.total_tokens += record.total_tokens - previous.total_tokens
                phase_state.cached_input_tokens += record.cached_input_tokens - previous.cached_input_tokens
                previous.total_tokens = record.total_tokens
                previous.cached_input_tokens = record.cached_input_tokens
            phase_state.tokens_observed = True

        if record.cost_usd is not None:
            if previous.cost_usd is None:
                phase_state.cost_usd = math.fsum((phase_state.cost_usd, record.cost_usd))
                previous.cost_usd = record.cost_usd
            elif record.cost_usd + 1e-12 < previous.cost_usd:
                phase_state.usage_incomplete = True
            else:
                phase_state.cost_usd = math.fsum((phase_state.cost_usd, record.cost_usd - previous.cost_usd))
                previous.cost_usd = record.cost_usd
            phase_state.cost_observed = True

        state.sessions[identity] = previous

    def _publish(self, name: str) -> None:
        state = self._states[name]
        work_dir = self._targets[name]
        try:
            state_content = json.dumps(state.to_object(), indent=2, sort_keys=True) + "\n"
            _atomic_write(work_dir, work_dir / STATE_FILENAME, state_content)
        except (OSError, UnicodeError, ValueError) as exc:
            self._warn(name, f"state write failed: {exc}")
        try:
            _atomic_write(
                work_dir,
                work_dir / SUMMARY_FILENAME,
                render_summary(
                    state,
                    work_dir=work_dir,
                ),
            )
        except (OSError, UnicodeError, ValueError) as exc:
            self._warn(name, f"summary write failed: {exc}")

    def _selected(self, names: Iterable[str]) -> list[str]:
        selected: list[str] = []
        for name in dict.fromkeys(names):
            if name not in self._states:
                self._warn(name, "target is not initialized")
                continue
            selected.append(name)
        return selected

    @staticmethod
    def _valid_phase(phase: str) -> bool:
        if phase in PHASE_BY_KEY:
            return True
        print(f"WARNING: resource summary: unknown phase {phase!r}", file=sys.stderr)
        return False

    @staticmethod
    def _warn(name: str, message: str) -> None:
        print(f"WARNING: resource summary for {name}: {message}", file=sys.stderr)


def invalidate_summary(work_dir: Path, output_root: Path) -> None:
    """Remove one human-facing summary before starting work that makes it stale."""
    root = Path(os.path.abspath(output_root))
    target = Path(os.path.abspath(work_dir))
    _prepare_work_dir(root, target)
    path = target / SUMMARY_FILENAME
    try:
        metadata = path.lstat()
    except FileNotFoundError:
        return
    if not (stat.S_ISREG(metadata.st_mode) or stat.S_ISLNK(metadata.st_mode)):
        raise OSError(f"resource summary destination is not removable: {path}")
    try:
        path.unlink()
    except FileNotFoundError:
        return
    except OSError as exc:
        raise OSError(f"cannot invalidate resource summary: {path}") from exc
    try:
        path.lstat()
    except FileNotFoundError:
        return
    raise OSError(f"resource summary remained after invalidation: {path}")


def publish_findings_summary(target_name: str, work_dir: Path, output_root: Path) -> None:
    """Rebuild one summary after standalone final reporting succeeds."""
    root = Path(os.path.abspath(output_root))
    target = Path(os.path.abspath(work_dir))
    invalidate_summary(target, root)
    state_path = target / STATE_FILENAME
    try:
        state_path.lstat()
    except FileNotFoundError:
        state = TargetState(target=target_name)
    else:
        document: object
        try:
            document = json.loads(_read_safe_file(target, state_path))
        except json.JSONDecodeError as exc:
            raise ValueError(f"invalid resource summary state: {state_path}") from exc
        loaded_state = TargetState.from_object(document, target_name)
        if loaded_state is None:
            raise ValueError(f"invalid resource summary state: {state_path}")
        state = loaded_state
    state.findings_summary_enabled = True
    state.validation_limits = tuple(limit for limit in state.validation_limits if limit != CLASSIFICATION_SKIPPED_LIMIT)
    _atomic_write(target, state_path, json.dumps(state.to_object(), indent=2, sort_keys=True) + "\n")
    _atomic_write(target, target / SUMMARY_FILENAME, render_summary(state, work_dir=target))


def render_summary(
    state: TargetState,
    *,
    work_dir: Path | None = None,
) -> str:
    """Render the target's human-facing entry point without inferring findings."""
    details = state.run_details
    limits = state.validation_limits
    findings = _findings_summary(state, work_dir, state.findings_summary_enabled)

    lines = [
        "# Specular Summary",
        "",
        "## Result",
        "",
        f"- Run status: **{'Complete' if state.run_complete else 'Incomplete'}**",
        "",
    ]
    if findings is None:
        lines += [
            "## Findings",
            "",
            "The findings summary is unavailable because final reporting did not complete.",
            "",
            "## Validation limits",
            "",
            "- The final findings summary is unavailable.",
        ]
    else:
        lines.append(findings)
    if limits:
        lines += ["", "## Run coverage", "", *[f"- {_markdown_text(limit)}" for limit in limits]]

    agent = _markdown_optional(details.agent)
    model = _markdown_optional(details.model)
    lines += [
        "",
        "## Run details",
        "",
        "| Item | Value |",
        "|---|---|",
        f"| Target | {_markdown_text(state.target)} |",
        f"| Original source commit | {_markdown_optional(details.original_source_commit)} |",
        f"| Current attempt source commit | {_markdown_optional(details.attempt_source_commit)} |",
        f"| Agent / model | {agent} / {model} |",
        f"| Reasoning effort | {_markdown_optional(details.reasoning_effort)} |",
        "",
        "## Detailed reports",
        "",
        *_report_links(work_dir, complete=state.run_complete),
        "",
        "## Resource usage",
        "",
        "| Phase | Runtime | Tokens | Estimated cost |",
        "|---|---:|---:|---:|",
    ]
    totals = usage_totals(state)
    for row in totals.phases:
        runtime = _format_runtime(row.runtime_seconds) if row.runtime_seconds is not None else "-"
        tokens = (
            f"{_format_count(row.total_tokens)} total ({_format_count(row.cached_input_tokens or 0)} cached)"
            if row.total_tokens is not None
            else "-"
        )
        cost = _format_cost(row.cost_usd) if row.cost_usd is not None else "-"
        lines.append(f"| {row.label} | {runtime} | {tokens} | {cost} |")
    incomplete = not state.run_complete or not totals.complete
    total_label = "**Total (incomplete)**" if incomplete else "**Total**"
    runtime_total = _format_runtime(totals.runtime_seconds) if totals.runtime_seconds is not None else "-"
    token_total = (
        f"{_format_count(totals.total_tokens)} total ({_format_count(totals.cached_input_tokens or 0)} cached)"
        if totals.total_tokens is not None
        else "-"
    )
    cost_total = _format_cost(totals.cost_usd) if totals.cost_usd is not None else "-"
    lines += [
        f"| {total_label} | {runtime_total} | {token_total} | {cost_total} |",
        "",
        f"- Configured maximum parallelism: {_markdown_text(state.maximum_parallelism)}",
        (
            f"- Configured TLC limits: {_markdown_text(state.tlc_memory_limit)} memory; "
            f"{_markdown_text(state.tlc_worker_limit)} workers"
        ),
    ]
    if any(state.policy_recovery.values()):
        counts = state.policy_recovery
        lines.append(
            f"- Provider policy recovery: {counts.get('interruption', 0)} interruption(s); "
            f"{counts.get('compaction', 0)} compaction(s); "
            f"{counts.get('fresh_conversation', 0)} fresh conversation(s)"
        )
    lines.append("")
    return "\n".join(lines)


@dataclass(frozen=True)
class PhaseUsage:
    key: str
    label: str
    runtime_seconds: float | None
    total_tokens: int | None
    cached_input_tokens: int | None
    cost_usd: float | None
    complete: bool


@dataclass(frozen=True)
class RunUsage:
    phases: tuple[PhaseUsage, ...]
    runtime_seconds: float | None
    total_tokens: int | None
    cached_input_tokens: int | None
    cost_usd: float | None
    complete: bool

    def to_object(self) -> dict[str, object]:
        return {
            "complete": self.complete,
            "runtime_seconds": self.runtime_seconds,
            "total_tokens": self.total_tokens,
            "cached_input_tokens": self.cached_input_tokens,
            "cost_usd": self.cost_usd,
            "phases": {
                phase.key: {
                    "complete": phase.complete,
                    "runtime_seconds": phase.runtime_seconds,
                    "total_tokens": phase.total_tokens,
                    "cached_input_tokens": phase.cached_input_tokens,
                    "cost_usd": phase.cost_usd,
                }
                for phase in self.phases
            },
        }


def _phase_recorded(phase: PhaseState | None) -> bool:
    return phase is not None and any(
        (
            phase.runtime_observed,
            phase.runtime_incomplete,
            phase.tokens_observed,
            phase.cost_observed,
            phase.usage_incomplete,
        )
    )


def _usage_definitions(state: TargetState) -> tuple[PhaseDefinition, ...]:
    # An interrupted first conversation is recorded but unmeasured; it still selects its layout.
    if _phase_recorded(state.phases.get(INCREMENTAL_PHASE.key)):
        # Incremental CI confirms candidates in Phase 4a outside the main conversation.
        confirmation = PHASE_BY_KEY["phase4a"]
        if _phase_recorded(state.phases.get(confirmation.key)):
            return (INCREMENTAL_PHASE, confirmation)
        return (INCREMENTAL_PHASE,)
    if _phase_recorded(state.phases.get(MAIN_PHASE.key)):
        return (MAIN_PHASE, PHASE_BY_KEY["phase4a"], PHASE_BY_KEY["phase4b"])
    return PHASES


def usage_totals(state: TargetState) -> RunUsage:
    """Per-phase and total usage; unobserved values are None, never zero."""
    phases: list[PhaseUsage] = []
    runtime = 0.0
    runtime_observed = False
    tokens = 0
    cached = 0
    tokens_observed = False
    cost = 0.0
    cost_observed = False
    complete = not state.history_incomplete
    for definition in _usage_definitions(state):
        phase = state.phases.get(definition.key, PhaseState())
        runtime_available = phase.runtime_observed and not phase.runtime_incomplete
        phase_complete = not any(
            (
                not phase.runtime_observed,
                not phase.tokens_observed,
                not phase.cost_observed,
                phase.runtime_incomplete,
                phase.usage_incomplete,
            )
        )
        phases.append(
            PhaseUsage(
                key=definition.key,
                label=definition.label,
                runtime_seconds=phase.runtime_seconds if runtime_available else None,
                total_tokens=phase.total_tokens if phase.tokens_observed else None,
                cached_input_tokens=phase.cached_input_tokens if phase.tokens_observed else None,
                cost_usd=phase.cost_usd if phase.cost_observed else None,
                complete=phase_complete,
            )
        )
        if runtime_available:
            runtime = math.fsum((runtime, phase.runtime_seconds))
            runtime_observed = True
        if phase.tokens_observed:
            tokens += phase.total_tokens
            cached += phase.cached_input_tokens
            tokens_observed = True
        if phase.cost_observed:
            cost = math.fsum((cost, phase.cost_usd))
            cost_observed = True
        complete = complete and phase_complete
    return RunUsage(
        phases=tuple(phases),
        runtime_seconds=runtime if runtime_observed else None,
        total_tokens=tokens if tokens_observed else None,
        cached_input_tokens=cached if tokens_observed else None,
        cost_usd=cost if cost_observed else None,
        complete=complete,
    )


def _recorded_usage(state: TargetState) -> RunUsage | None:
    """Usage for a result record, or None when no phase recorded any usage."""
    if not any(_phase_recorded(phase) for phase in state.phases.values()):
        return None
    return usage_totals(state)


def format_brief_usage(usage: object) -> str:
    """Runtime and estimated cost of a serialized RunUsage, for one table cell."""
    if not isinstance(usage, dict):
        return "-"
    parts = [
        render(value)
        for value, render in ((usage.get("runtime_seconds"), _format_runtime), (usage.get("cost_usd"), _format_cost))
        if isinstance(value, (int, float)) and not isinstance(value, bool) and math.isfinite(value) and value >= 0
    ]
    if not parts:
        return "-"
    text = ", ".join(parts)
    return text if usage.get("complete") is True else f"{text} (incomplete)"


def _findings_summary(state: TargetState, work_dir: Path | None, enabled: bool) -> str | None:
    if not state.run_complete or not enabled or work_dir is None:
        return None
    try:
        content = _read_safe_file(work_dir, work_dir / FINDINGS_SUMMARY_FILENAME)
        confirmed = _read_safe_file(work_dir, work_dir / "confirmed-bugs.md")
    except (OSError, UnicodeError):
        return None
    return content if content.strip() and findings_fragment_issue(content, confirmed) is None else None


def findings_fragment_issue(content: str, confirmed_bugs: str | None = None) -> str | None:
    """Return a small structural/display-contract violation, without interpreting findings."""
    findings = list(re.finditer(r"(?m)^## Findings\s*$", content))
    limits = list(re.finditer(r"(?m)^## Validation limits\s*$", content))
    if len(findings) != 1 or len(limits) != 1:
        return "must contain one Findings section and one Validation limits section"
    if not content[: findings[0].start()].strip() or limits[0].start() <= findings[0].start():
        return "must begin with a conclusion followed by Findings and Validation limits"
    findings_body = content[findings[0].end() : limits[0].start()]
    limits_body = content[limits[0].end() :]
    if not findings_body.strip() or not limits_body.strip():
        return "contains an empty Findings or Validation limits section"
    headings = re.findall(r"(?m)^#{1,6}\s+.+$", content)
    if headings != ["## Findings", "## Validation limits"]:
        return "contains an unexpected heading"
    if re.search(r"(?i)\b(?:https?://|www\.)", content) or any(pattern.search(content) for pattern in _LINK_MARKUP_RES):
        return "contains a URL or link markup"
    if confirmed_bugs is not None:
        expected = _confirmation_finding_statuses(confirmed_bugs)
        if expected is None:
            return "cannot parse finding IDs and statuses from confirmed-bugs.md"
        actual = _fragment_finding_statuses(content, findings[0].end(), limits[0].start())
        if actual is None:
            return "cannot parse finding IDs and statuses"
        if actual != expected:
            return "finding IDs or statuses do not match confirmed-bugs.md"
    return None


def _confirmation_finding_statuses(content: str, *, impact_only: bool = True) -> dict[str, str] | None:
    lines = content.splitlines()
    headers = [
        index
        for index, line in enumerate(lines)
        if line.strip() == "| Entry | Finding | Status | Counts as final bug? |"
    ]
    if len(headers) != 1 or headers[0] + 1 >= len(lines):
        return None
    separator = [cell.strip() for cell in lines[headers[0] + 1].strip().strip("|").split("|")]
    if len(separator) != 4 or any(re.fullmatch(r":?-{3,}:?", cell) is None for cell in separator):
        return None
    statuses: dict[str, str] = {}
    seen: set[str] = set()
    for line in lines[headers[0] + 2 :]:
        if not line.strip():
            break
        if not line.lstrip().startswith("|"):
            return None
        cells = [cell.strip() for cell in line.strip().strip("|").split("|")]
        if len(cells) != 4 or not cells[0].isdigit():
            return None
        finding_id = cells[1]
        if _FINDING_ID_RE.fullmatch(finding_id) is None or finding_id in {".", ".."} or finding_id in seen:
            return None
        seen.add(finding_id)
        status = next(
            (
                candidate
                for candidate in _REPORT_STATUSES
                if cells[2] == candidate or cells[2].startswith(f"{candidate} (")
            ),
            None,
        )
        if status is None:
            return None
        if not impact_only or status in _IMPACT_FINDING_STATUSES:
            statuses[finding_id] = status
    return statuses


def _fragment_finding_statuses(content: str, start: int, end: int) -> dict[str, str] | None:
    statuses: dict[str, str] = {}
    section = content[start:end]
    status_fields = len(re.findall(r"\bStatus\s*:", section))
    bullets = list(re.finditer(r"(?m)^[ ]{0,3}[-+*][ \t]+", section))
    for index, bullet in enumerate(bullets):
        stop = bullets[index + 1].start() if index + 1 < len(bullets) else len(section)
        block = section[bullet.end() : stop].strip()
        if not block.startswith("**"):
            if re.search(r"\bStatus\s*:", block):
                return None
            continue
        title_end = block.find("**", 2)
        if title_end < 0:
            return None
        title = block[2:title_end].strip()
        finding_match = re.match(
            r"^`?(?P<id>[A-Za-z0-9._-]+)`?(?=[\s—:])",
            title,
        )
        remainder = block[title_end + 2 :]
        status_match = re.match(
            r"\s*(?:—|-|:)?\s*Status\s*:\s*`?(REPRODUCED|MASKED|ENV_LIMITED)`?(?=[.\s]|$)",
            remainder,
            flags=re.DOTALL,
        )
        if status_match is None or finding_match is None:
            return None
        if re.search(r"\bStatus\s*:", remainder[status_match.end() :]):
            return None
        finding_id = finding_match.group("id")
        if finding_id in {".", ".."} or finding_id in statuses:
            return None
        statuses[finding_id] = status_match.group(1)
    return statuses if status_fields == len(statuses) else None


def _report_links(work_dir: Path | None, *, complete: bool) -> list[str]:
    reports = (
        ("Confirmation report", "confirmed-bugs.md"),
        ("Severity report", "bug-severity.md"),
    )
    lines: list[str] = []
    if work_dir is not None and _safe_regular_file(work_dir, work_dir / "ci-verdict.json"):
        from specular import ci_verdict

        try:
            verdict = ci_verdict.read(work_dir) if complete else "INCOMPLETE"
        except (OSError, ValueError, RuntimeError):
            verdict = "INCOMPLETE"
        lines.append(f"- CI verdict: **{verdict}** ([finding dispositions](ci-verdict.json))")
    if work_dir is not None and _safe_regular_file(work_dir, work_dir / "ci-report.md"):
        lines.append("- [Incremental CI report](ci-report.md)")
    for label, filename in reports:
        if work_dir is not None and _safe_regular_file(work_dir, work_dir / filename):
            lines.append(f"- [{label}]({filename})")
        else:
            lines.append(f"- {label}: -")
    return lines


def _snapshot_usage(
    work_dir: Path,
    phase: str,
    usage_paths: list[str],
    continued_usage: set[str],
) -> tuple[list[dict[str, object]], bool]:
    parsed: list[tuple[str, UsageRecord]] = []
    unique = list(dict.fromkeys(usage_paths))
    complete = len(unique) == len(usage_paths)
    for relative in unique:
        if not _valid_checkpoint_relative(relative) or not _allowed_usage_path(phase, relative):
            complete = False
            continue
        record = _parse_usage_file(work_dir, _checkpoint_path(work_dir, relative))
        if record is None:
            complete = False
            continue
        parsed.append((relative, record))
        complete = complete and record.complete
    _, retry_complete = _select_retry_usage(phase, parsed, continued_usage)
    snapshots: list[dict[str, object]] = [
        {
            "path": relative,
            "agent": record.agent,
            "session_id": record.session_id,
            "total_tokens": record.total_tokens,
            "cached_input_tokens": record.cached_input_tokens,
            "cost_usd": record.cost_usd,
            "complete": record.complete,
        }
        for relative, record in parsed
    ]
    return snapshots, complete and retry_complete


def _select_retry_usage(
    phase: str,
    usage: list[tuple[str, UsageRecord]],
    continued_usage: set[str],
) -> tuple[list[tuple[str, UsageRecord]], bool]:
    """Keep retry snapshots only when their adapter semantics are known."""
    groups: dict[str, list[tuple[str, UsageRecord]]] = {}
    for relative, record in usage:
        logical_relative = _canonical_usage_path(phase, relative)
        assert logical_relative is not None
        groups.setdefault(logical_relative, []).append((relative, record))

    selected: set[str] = set()
    complete = continued_usage.issubset(groups)
    for logical_relative, snapshots in groups.items():
        continued = logical_relative in continued_usage
        retry = continued or any(relative != logical_relative for relative, _record in snapshots)
        agents = {record.agent for _relative, record in snapshots}
        # The Claude adapter records each invocation's own usage, reducing a
        # resumed session's running totals. Codex and Copilot snapshots are
        # cumulative within a session and are reduced to deltas by
        # _accumulate_record.
        precise = agents == {"claude-code"} or (
            agents in ({"codex"}, {"copilot-cli"})
            and all(record.session_id is not None for _relative, record in snapshots)
        )
        if not retry or precise:
            selected.update(relative for relative, _record in snapshots)
            continue

        complete = False
        if continued:
            continue
        current = next((relative for relative, _record in snapshots if relative == logical_relative), None)
        if current is None:
            current = max(snapshots, key=lambda item: _usage_attempt(item[0]))[0]
        selected.add(current)

    return [(relative, record) for relative, record in usage if relative in selected], complete


def _resource_record(value: object, target: str, invocation_id: str) -> dict[str, object] | None:
    record = _string_mapping(value)
    if record is None:
        return None
    phase = _optional_string(record.get("phase"))
    status = record.get("status")
    if (
        record.get("version") != 1
        or record.get("invocation_id") != invocation_id
        or record.get("target") != target
        or phase not in PHASE_BY_KEY
        or status not in {"active", "completed"}
    ):
        return None
    if status == "active":
        return record
    if (
        _nonnegative_float(record.get("elapsed_seconds")) is None
        or not isinstance(record.get("usage_complete"), bool)
        or _record_usage(phase, record) is None
        or _record_continued_usage(phase, record) is None
        or ("policy_recovery" in record and _policy_counts(record["policy_recovery"]) is None)
    ):
        return None
    return record


def _policy_counts(value: object) -> dict[str, int] | None:
    """Validated provider-policy recovery counters, or None when malformed."""
    data = _string_mapping(value)
    if data is None or set(data) - set(POLICY_EVENTS):
        return None
    counts: dict[str, int] = {}
    for event, raw in data.items():
        count = _nonnegative_int(raw)
        if count is None:
            return None
        counts[event] = count
    return counts


def _record_usage(phase: str, record: dict[str, object]) -> list[tuple[str, UsageRecord]] | None:
    raw_usage = record.get("usage")
    if not isinstance(raw_usage, list):
        return None
    result: list[tuple[str, UsageRecord]] = []
    seen: set[str] = set()
    for value in raw_usage:
        snapshot = _usage_snapshot(phase, value)
        if snapshot is None or snapshot[0] in seen:
            return None
        seen.add(snapshot[0])
        result.append(snapshot)
    return result


def _record_continued_usage(phase: str, record: dict[str, object]) -> set[str] | None:
    raw_paths = record.get("continued_usage", [])
    if not isinstance(raw_paths, list):
        return None
    paths: set[str] = set()
    for value in raw_paths:
        if (
            not isinstance(value, str)
            or not _valid_checkpoint_relative(value)
            or _canonical_usage_path(phase, value) != value
            or value in paths
        ):
            return None
        paths.add(value)
    return paths


def _usage_snapshot(phase: str, value: object) -> tuple[str, UsageRecord] | None:
    data = _string_mapping(value)
    if data is None:
        return None
    relative = _optional_string(data.get("path"))
    agent = _optional_string(data.get("agent"))
    raw_session = data.get("session_id")
    session_id = _optional_string(raw_session)
    tokens = _optional_nonnegative_int(data.get("total_tokens"))
    cached = _optional_nonnegative_int(data.get("cached_input_tokens"))
    cost = _optional_nonnegative_float(data.get("cost_usd"))
    if (
        relative is None
        or not _valid_checkpoint_relative(relative)
        or not _allowed_usage_path(phase, relative)
        or agent is None
        or (raw_session is not None and session_id is None)
        or (tokens is None) != (cached is None)
        or (tokens is not None and cached is not None and cached > tokens)
        or not isinstance(data.get("complete"), bool)
    ):
        return None
    return (
        relative,
        UsageRecord(
            agent=agent,
            session_id=session_id,
            total_tokens=tokens,
            cached_input_tokens=cached,
            cost_usd=cost,
            complete=data["complete"] is True,
        ),
    )


def _parse_usage_file(root: Path, path: Path) -> UsageRecord | None:
    try:
        raw = _read_safe_file(root, path)
        document: object = json.loads(raw)
    except (OSError, UnicodeError, json.JSONDecodeError):
        return None
    payload = _string_mapping(document)
    if payload is None or payload.get("error") is not None:
        return None
    usage = _string_mapping(payload.get("usage"))
    if usage is not None and (
        _optional_string(payload.get("agent")) is not None or "total_tokens" in usage or "cached_input_tokens" in usage
    ):
        return _normalized_usage(payload, usage)
    return _claude_usage(payload)


def _normalized_usage(payload: dict[str, object], usage: dict[str, object]) -> UsageRecord:
    tokens = _nonnegative_int(usage.get("total_tokens"))
    cached = _nonnegative_int(usage.get("cached_input_tokens"))
    if tokens is None or cached is None or cached > tokens:
        tokens = None
        cached = None
    cost = _nonnegative_float(payload.get("total_cost_usd"))
    agent = _optional_string(payload.get("agent")) or "normalized"
    complete = tokens is not None and cached is not None and cost is not None
    if payload.get("usage_complete") is False:
        complete = False
    return UsageRecord(
        agent=agent,
        session_id=_optional_string(payload.get("session_id")),
        total_tokens=tokens,
        cached_input_tokens=cached,
        cost_usd=cost,
        complete=complete,
    )


def _claude_usage(payload: dict[str, object]) -> UsageRecord:
    tokens: tuple[int, int] | None = None
    model_usage = _string_mapping(payload.get("model_usage"))
    invalid_model_usage = False
    if model_usage:
        totals = [0, 0]
        valid = True
        for value in model_usage.values():
            model = _string_mapping(value)
            if model is None:
                valid = False
                break
            values = (
                _nonnegative_int(model.get("inputTokens")),
                _nonnegative_int(model.get("cacheCreationInputTokens")),
                _nonnegative_int(model.get("cacheReadInputTokens")),
                _nonnegative_int(model.get("outputTokens")),
            )
            if any(item is None for item in values):
                valid = False
                break
            input_tokens, cache_write, cached, output = values
            assert input_tokens is not None and cache_write is not None and cached is not None and output is not None
            totals[0] += input_tokens + cache_write + cached + output
            totals[1] += cached
        if valid:
            tokens = (totals[0], totals[1])
        else:
            invalid_model_usage = True
    if tokens is None:
        usage = _string_mapping(payload.get("usage"))
        if usage is not None:
            values = (
                _nonnegative_int(usage.get("input_tokens")),
                _nonnegative_int(usage.get("cache_creation_input_tokens")),
                _nonnegative_int(usage.get("cache_read_input_tokens")),
                _nonnegative_int(usage.get("output_tokens")),
            )
            if all(item is not None for item in values):
                input_tokens, cache_write, cached, output = values
                assert (
                    input_tokens is not None and cache_write is not None and cached is not None and output is not None
                )
                tokens = (input_tokens + cache_write + cached + output, cached)
    cost = _nonnegative_float(payload.get("total_cost_usd"))
    return UsageRecord(
        agent="claude-code",
        session_id=_optional_string(payload.get("session_id")),
        total_tokens=tokens[0] if tokens is not None else None,
        cached_input_tokens=tokens[1] if tokens is not None else None,
        cost_usd=cost,
        complete=tokens is not None
        and cost is not None
        and not invalid_model_usage
        and payload.get("usage_complete") is not False,
    )


def _confirmation_files(work_dir: Path, pattern: re.Pattern[str]) -> list[Path]:
    root = work_dir / "confirmation"
    if not _safe_directory(work_dir, root):
        return []
    paths: list[Path] = []
    try:
        finding_dirs = sorted(root.iterdir(), key=lambda path: path.name)
    except OSError:
        return []
    for finding_dir in finding_dirs:
        if finding_dir.name.startswith(".") or not _safe_directory(work_dir, finding_dir):
            continue
        try:
            entries = sorted(finding_dir.iterdir(), key=lambda path: path.name)
        except OSError:
            continue
        paths.extend(path for path in entries if pattern.fullmatch(path.name) is not None)
    return paths


def _prepare_work_dir(output_root: Path, work_dir: Path) -> None:
    root = Path(os.path.abspath(output_root))
    destination = Path(os.path.abspath(work_dir))
    try:
        relative = destination.relative_to(root)
    except ValueError as exc:
        raise OSError(f"target output escapes its layout root: {work_dir}") from exc
    if root.is_symlink() or not root.is_dir():
        raise OSError(f"unsafe output root: {output_root}")
    current = root
    for part in relative.parts:
        current /= part
        try:
            metadata = current.lstat()
        except FileNotFoundError:
            try:
                current.mkdir()
            except FileExistsError:
                metadata = current.lstat()
            else:
                metadata = current.lstat()
        if stat.S_ISLNK(metadata.st_mode) or not stat.S_ISDIR(metadata.st_mode):
            raise OSError(f"unsafe target output directory: {work_dir}")


def _safe_directory(root: Path, path: Path) -> bool:
    try:
        relative = _safe_relative_path(root, path, allow_root=True)
    except ValueError:
        return False
    current = root
    try:
        if current.is_symlink() or not current.is_dir():
            return False
        for part in relative.parts:
            current /= part
            metadata = current.lstat()
            if stat.S_ISLNK(metadata.st_mode) or not stat.S_ISDIR(metadata.st_mode):
                return False
    except (FileNotFoundError, OSError, UnicodeError):
        return False
    return True


def _safe_regular_file(root: Path, path: Path) -> bool:
    try:
        relative = _safe_relative_path(root, path, allow_root=False)
    except ValueError:
        return False
    current = root
    try:
        if current.is_symlink() or not current.is_dir():
            return False
        for index, part in enumerate(relative.parts):
            current /= part
            metadata = current.lstat()
            if stat.S_ISLNK(metadata.st_mode):
                return False
            if index + 1 < len(relative.parts) and not stat.S_ISDIR(metadata.st_mode):
                return False
        return stat.S_ISREG(current.lstat().st_mode)
    except (FileNotFoundError, OSError, UnicodeError):
        return False


def _read_safe_file(root: Path, path: Path) -> str:
    if not _safe_regular_file(root, path):
        raise OSError(f"unsafe or missing file: {path}")
    flags = os.O_RDONLY | getattr(os, "O_NOFOLLOW", 0)
    descriptor = os.open(path, flags)
    try:
        with os.fdopen(descriptor, "r", encoding="utf-8", errors="strict") as stream:
            return stream.read()
    except BaseException:
        with suppress(OSError):
            os.close(descriptor)
        raise


def _clear_stale_usage(root: Path, path: Path) -> None:
    try:
        path.lstat()
    except FileNotFoundError:
        return
    if not _safe_directory(root, path.parent):
        raise OSError(f"unsafe resource usage directory: {path.parent}")
    try:
        path.unlink()
    except FileNotFoundError:
        pass
    except OSError as exc:
        raise OSError(f"cannot clear stale resource usage: {path}") from exc


def _atomic_write(root: Path, path: Path, content: str) -> None:
    if not _safe_directory(root, path.parent):
        raise OSError(f"unsafe resource summary destination: {path}")
    try:
        destination = path.lstat()
    except FileNotFoundError:
        destination = None
    if destination is not None and (stat.S_ISLNK(destination.st_mode) or not stat.S_ISREG(destination.st_mode)):
        raise OSError(f"resource summary destination is not a regular file: {path}")
    if _safe_regular_file(root, path):
        try:
            if _read_safe_file(root, path) == content:
                return
        except (OSError, UnicodeError):
            pass
    temporary = path.parent / f".{path.name}.{os.getpid()}.{secrets.token_hex(8)}.tmp"
    flags = os.O_WRONLY | os.O_CREAT | os.O_EXCL | getattr(os, "O_NOFOLLOW", 0)
    descriptor = os.open(temporary, flags, 0o666)
    try:
        with os.fdopen(descriptor, "w", encoding="utf-8") as stream:
            stream.write(content)
            stream.flush()
            os.fsync(stream.fileno())
        os.replace(temporary, path)
    finally:
        with suppress(FileNotFoundError):
            temporary.unlink()


def _relative_path(root: Path, path: Path) -> str:
    relative = _safe_relative_path(root, path, allow_root=False)
    return relative.as_posix()


def _safe_relative_path(root: Path, path: Path, *, allow_root: bool) -> Path:
    relative = path.relative_to(root)
    if not relative.parts:
        if allow_root:
            return relative
        raise ValueError("path must name an entry below the root")
    if any(part in {"", ".", ".."} for part in relative.parts):
        raise ValueError("path is not a canonical child of the root")
    return relative


def _checkpoint_path(root: Path, relative: str) -> Path:
    if not _valid_checkpoint_relative(relative):
        raise ValueError(f"unsafe checkpoint path: {relative!r}")
    return root.joinpath(*PurePosixPath(relative).parts)


def _valid_checkpoint_relative(value: str) -> bool:
    if not value or "\x00" in value or "\\" in value:
        return False
    posix = PurePosixPath(value)
    windows = PureWindowsPath(value)
    return (
        not posix.is_absolute()
        and not windows.is_absolute()
        and not windows.drive
        and bool(posix.parts)
        and posix.as_posix() == value
        and all(part not in {"", ".", ".."} for part in posix.parts)
    )


def _string_mapping(value: object) -> dict[str, object] | None:
    if not isinstance(value, dict):
        return None
    result: dict[str, object] = {}
    for key, item in value.items():
        if isinstance(key, str):
            result[key] = item
    return result


def _invocation_signature_mapping(value: object) -> dict[str, str] | None:
    data = _string_mapping(value)
    if data is None:
        return None
    if any(
        _INVOCATION_ID_RE.fullmatch(key) is None
        or not isinstance(item, str)
        or re.fullmatch(r"[0-9a-f]{64}", item) is None
        for key, item in data.items()
    ):
        return None
    return {key: item for key, item in data.items() if isinstance(item, str)}


def _object_signature(value: object) -> str:
    encoded = json.dumps(value, sort_keys=True, separators=(",", ":"), ensure_ascii=True).encode()
    return hashlib.sha256(encoded).hexdigest()


def _canonical_usage_path(phase: str, relative: str) -> str | None:
    if _allowed_canonical_usage_path(phase, relative):
        return relative
    parts = PurePosixPath(relative).parts
    if not parts:
        return None
    match = _USAGE_ATTEMPT_RE.fullmatch(parts[-1])
    if match is None:
        return None
    canonical = PurePosixPath(*parts[:-1], f"{match.group('stem')}.json").as_posix()
    return canonical if _allowed_canonical_usage_path(phase, canonical) else None


def _usage_attempt(relative: str) -> int:
    match = _USAGE_ATTEMPT_RE.fullmatch(PurePosixPath(relative).name)
    return int(match.group("attempt")) if match is not None else 0


def _allowed_canonical_usage_path(phase: str, relative: str) -> bool:
    if relative in PHASE_BY_KEY[phase].static_sources:
        return True
    parts = PurePosixPath(relative).parts
    return (
        phase == "phase4a"
        and len(parts) == 3
        and parts[0] == "confirmation"
        and not parts[1].startswith(".")
        and _TURN_USAGE_RE.fullmatch(parts[2]) is not None
    )


def _allowed_usage_path(phase: str, relative: str) -> bool:
    return _canonical_usage_path(phase, relative) is not None


def _session_mapping(value: object) -> dict[str, SessionState]:
    data = _string_mapping(value) or {}
    return {key: SessionState.from_object(item) for key, item in data.items()}


def _string_tuple(value: object) -> tuple[str, ...]:
    if not isinstance(value, list):
        return ()
    return tuple(item for item in value if isinstance(item, str) and item.strip())


def _optional_string(value: object) -> str | None:
    return value if isinstance(value, str) and value else None


def _nonnegative_int(value: object) -> int | None:
    if isinstance(value, bool) or not isinstance(value, int) or value < 0:
        return None
    return value


def _optional_nonnegative_int(value: object) -> int | None:
    return None if value is None else _nonnegative_int(value)


def _nonnegative_float(value: object) -> float | None:
    if isinstance(value, bool) or not isinstance(value, (int, float)):
        return None
    result = float(value)
    return result if result >= 0 and math.isfinite(result) else None


def _optional_nonnegative_float(value: object) -> float | None:
    return None if value is None else _nonnegative_float(value)


def _format_runtime(seconds: float) -> str:
    total = max(0, int(round(seconds)))
    hours, remainder = divmod(total, 3600)
    minutes, secs = divmod(remainder, 60)
    if hours:
        return f"{hours}h {minutes}m"
    if minutes:
        return f"{minutes}m {secs}s"
    return f"{secs}s"


def _format_count(value: int) -> str:
    if value >= 1_000_000_000:
        return f"{value / 1_000_000_000:.1f}B"
    if value >= 1_000_000:
        return f"{value / 1_000_000:.1f}M"
    if value >= 1_000:
        return f"{value / 1_000:.1f}K"
    return str(value)


def _format_cost(value: float) -> str:
    if 0 < value < 0.01:
        return f"${value:.4f}"
    return f"${value:.2f}"


def _markdown_text(value: str) -> str:
    one_line = " ".join(value.splitlines()).strip()
    return html.escape(one_line, quote=False).replace("\\", "\\\\").replace("|", "\\|") or "-"


def _markdown_optional(value: str | None) -> str:
    return _markdown_text(value) if value else "-"
__SPECULAR_FILE_END__
cat > 'src/specular/resumelib.py' <<'__SPECULAR_FILE_END__'
"""Durable ownership for unfinished agent conversations in an isolated run.

Native ``*.resume.json`` files bind an adapter invocation to an exact provider
session.  They intentionally outlive successful calls, so they cannot also say
whether a logical turn is unfinished.  This module supplies that lifecycle bit:
one active record per resumable call and a short-lived accepted-call marker so
a partially completed multi-target phase does not repeat finished work.

The owning phase removes accepted markers when the whole phase settles.  No
general pipeline cursor or scheduler state is persisted here.
"""

from __future__ import annotations

import contextlib
import hashlib
import json
import os
import stat
import tempfile
import threading
import time
from dataclasses import dataclass
from pathlib import Path
from typing import Any

from .adapters.utils import run_lock as adapter_run_lock
from .context_control import CONTEXT_CONTROL_PHASES

RESUME_DIRNAME = ".specular-resume"
CONFIG_FILENAME = "config.json"
ACTIVE_DIRNAME = "active"
COMPLETED_DIRNAME = "completed"
SCHEMA_VERSION = 1

INVOCATION_ENV = "SPECULAR_INVOCATION_ID"
MANUAL_ENV = "SPECULAR_MANUAL_RESUME"
FRESH_ENV = "SPECULAR_FRESH_CONTEXT"
RUN_LOCK_FD_ENV = adapter_run_lock.RUN_LOCK_FD_ENV


class ResumeError(RuntimeError):
    """A manual resume cannot safely continue the recorded conversation."""


@dataclass(frozen=True)
class ResumeClaim:
    """Result of claiming one logical turn for an adapter invocation."""

    attempt: int
    manual: bool
    resumable: bool
    rate_limit_attempt: int = 1
    policy_attempt: int = 0
    transient_attempt: int = 0
    invocation_attempt: int = 0
    retry_reason: str = "fresh"
    # Policy-recovery ladder position (specular.policy_recovery.Ladder).
    policy_conversation: int = 0
    policy_continuations: int = 0
    policy_compactions: int = 0
    policy_stalled: int = 0
    policy_fresh_pending: bool = False


# Ladder counters a cursor update may carry; absent in records written before them.
_POLICY_LADDER_FIELDS = ("policy_conversation", "policy_continuations", "policy_compactions", "policy_stalled")

_lock = threading.RLock()


def _run_dir() -> Path | None:
    raw = os.environ.get("SPECULAR_RUN_DIR")
    return Path(raw).expanduser().absolute() if raw else None


def resume_dir(run_dir: Path) -> Path:
    return run_dir / RESUME_DIRNAME


def config_path(run_dir: Path) -> Path:
    return resume_dir(run_dir) / CONFIG_FILENAME


def active_dir(run_dir: Path) -> Path:
    return resume_dir(run_dir) / ACTIVE_DIRNAME


def completed_dir(run_dir: Path) -> Path:
    return resume_dir(run_dir) / COMPLETED_DIRNAME


def _require_directory(path: Path, label: str) -> None:
    try:
        info = path.lstat()
    except OSError as exc:
        raise ResumeError(f"cannot inspect {label} {path}: {exc}") from exc
    if not stat.S_ISDIR(info.st_mode):
        raise ResumeError(f"{label} is not a real directory: {path}")


def ensure_storage(run_dir: Path) -> None:
    """Create and verify the dispatcher-owned resume directories."""
    root = resume_dir(run_dir)
    try:
        root.mkdir(mode=0o700, parents=False, exist_ok=True)
    except OSError as exc:
        raise ResumeError(f"cannot create resume directory {root}: {exc}") from exc
    _require_directory(root, "resume directory")
    for path, label in (
        (active_dir(run_dir), "active conversation directory"),
        (completed_dir(run_dir), "completed call directory"),
    ):
        try:
            path.mkdir(mode=0o700, exist_ok=True)
        except OSError as exc:
            raise ResumeError(f"cannot create {label} {path}: {exc}") from exc
        _require_directory(path, label)


def _atomic_write(path: Path, data: dict[str, Any]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    payload = json.dumps(data, indent=2, sort_keys=True) + "\n"
    fd, raw_tmp = tempfile.mkstemp(prefix=f".{path.name}.", dir=path.parent)
    tmp = Path(raw_tmp)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as stream:
            stream.write(payload)
            stream.flush()
            os.fsync(stream.fileno())
        os.replace(tmp, path)
    finally:
        with contextlib.suppress(FileNotFoundError):
            tmp.unlink()


def _clear_native_state(path: Path) -> None:
    """Remove a previous logical turn's provider session before publication."""
    try:
        path.unlink()
    except FileNotFoundError:
        return
    except OSError as exc:
        raise ResumeError(f"cannot clear stale native session state {path}: {exc}") from exc
    try:
        path.lstat()
    except FileNotFoundError:
        return
    except OSError as exc:
        raise ResumeError(f"cannot verify cleared native session state {path}: {exc}") from exc
    raise ResumeError(f"stale native session state still exists after removal: {path}")


def inherited_run_lock_fds() -> tuple[int, ...]:
    """Return the validated run-lock lease inherited from the dispatcher."""
    try:
        return adapter_run_lock.inherited_run_lock_fds()
    except adapter_run_lock.RunLockError as exc:
        raise ResumeError(str(exc)) from exc


def _read_object(path: Path, label: str) -> dict[str, Any]:
    try:
        info = path.lstat()
        if not stat.S_ISREG(info.st_mode):
            raise ResumeError(f"{label} is not a regular file: {path}")
        value: object = json.loads(path.read_text())
    except FileNotFoundError as exc:
        raise ResumeError(f"missing {label}: {path}") from exc
    except (OSError, UnicodeError, json.JSONDecodeError) as exc:
        raise ResumeError(f"cannot read {label} {path}: {exc}") from exc
    if not isinstance(value, dict):
        raise ResumeError(f"invalid {label}: expected a JSON object in {path}")
    return value


def initialize_run(run_dir: Path, *, reset: bool = False) -> None:
    """Create the version marker, optionally abandoning all unfinished turns."""
    with _lock:
        ensure_storage(run_dir)
        marker = config_path(run_dir)
        if marker.exists() or marker.is_symlink():
            data = _read_object(marker, "resume config")
            if data.get("version") != SCHEMA_VERSION:
                raise ResumeError(f"unsupported resume config version in {marker}")
        else:
            _atomic_write(marker, {"version": SCHEMA_VERSION})
        if reset:
            for directory in (active_dir(run_dir), completed_dir(run_dir)):
                for path in directory.iterdir():
                    if path.name.endswith(".json") or path.is_symlink():
                        try:
                            path.unlink()
                        except OSError as exc:
                            raise ResumeError(f"cannot abandon saved agent state {path}: {exc}") from exc


def require_supported_run(run_dir: Path) -> None:
    data = _read_object(config_path(run_dir), "resume config")
    if data.get("version") != SCHEMA_VERSION:
        raise ResumeError(f"unsupported resume config version in {config_path(run_dir)}")
    if not isinstance(data.get("configuration"), dict):
        raise ResumeError(
            "this run was created without manual conversation checkpoints; pass --fresh-context to continue"
        )


def save_configuration(run_dir: Path, configuration: dict[str, Any]) -> None:
    with _lock:
        marker = _read_object(config_path(run_dir), "resume config")
        if marker.get("version") != SCHEMA_VERSION:
            raise ResumeError(f"unsupported resume config version in {config_path(run_dir)}")
        marker["configuration"] = configuration
        _atomic_write(config_path(run_dir), marker)


def load_configuration(run_dir: Path) -> dict[str, Any]:
    marker = _read_object(config_path(run_dir), "resume config")
    if marker.get("version") != SCHEMA_VERSION or not isinstance(marker.get("configuration"), dict):
        raise ResumeError(f"invalid resume configuration in {config_path(run_dir)}")
    return dict(marker["configuration"])


def _logical_id(logical: tuple[str, ...]) -> str:
    encoded = json.dumps(list(logical), ensure_ascii=False, separators=(",", ":")).encode()
    return hashlib.sha256(encoded).hexdigest()


def _entry_path(run_dir: Path, logical: tuple[str, ...]) -> Path:
    return active_dir(run_dir) / f"{_logical_id(logical)}.json"


def _binding(
    *,
    phase: str,
    target: str,
    kind: str,
    adapter: Path,
    model: str | None,
    effort: str | None,
    claude_alias: str,
    cwd: Path | None,
    resume_state: Path,
    prompt_file: Path,
    log_file: Path,
    finding_id: str | None,
    codex_profile: str | None = None,
) -> dict[str, Any]:
    binding = {
        "phase": phase,
        "target": target,
        "kind": kind,
        "finding_id": finding_id,
        "adapter": adapter.stem,
        "model": model,
        "effort": effort,
        "claude_alias": claude_alias,
        "cwd": str(cwd.absolute()) if cwd is not None else None,
        "resume_state": str(resume_state.absolute()),
        "prompt_file": str(prompt_file.absolute()),
        "log_file": str(log_file.absolute()),
    }
    # Absent unless selected, so existing records keep their exact shape.
    if codex_profile is not None:
        binding["codex_profile"] = codex_profile
    return binding


def enabled() -> bool:
    run_dir = _run_dir()
    if run_dir is None or not os.environ.get(INVOCATION_ENV):
        return False
    root = resume_dir(run_dir)
    if not root.exists() and not root.is_symlink():
        return False
    ensure_storage(run_dir)
    try:
        info = config_path(run_dir).lstat()
    except FileNotFoundError:
        return False
    except OSError as exc:
        raise ResumeError(f"cannot inspect resume config {config_path(run_dir)}: {exc}") from exc
    if not stat.S_ISREG(info.st_mode):
        raise ResumeError(f"resume config is not a regular file: {config_path(run_dir)}")
    return True


def manual_mode() -> bool:
    return enabled() and os.environ.get(MANUAL_ENV) == "1"


def fresh_mode() -> bool:
    return enabled() and os.environ.get(FRESH_ENV) == "1"


def _validate_entry(entry: dict[str, Any], path: Path, label: str) -> None:
    logical = entry.get("logical")
    if (
        entry.get("version") != SCHEMA_VERSION
        or not isinstance(logical, list)
        or not logical
        or not all(isinstance(part, str) and part for part in logical)
    ):
        raise ResumeError(f"invalid {label} record: {path}")
    for field in ("phase", "target", "kind", "adapter", "claude_alias", "resume_state", "prompt_file", "log_file"):
        if not isinstance(entry.get(field), str) or not entry[field]:
            raise ResumeError(f"invalid {label} {field} in {path}")
    for field in ("model", "effort", "cwd", "finding_id", "codex_profile"):
        if entry.get(field) is not None and not isinstance(entry[field], str):
            raise ResumeError(f"invalid {label} {field} in {path}")
    if not isinstance(entry.get("owner"), str) or not entry["owner"]:
        raise ResumeError(f"invalid {label} owner in {path}")
    for field in ("attempt", "started_ns", "updated_ns"):
        value = entry.get(field)
        if not isinstance(value, int) or isinstance(value, bool) or value < 1:
            raise ResumeError(f"invalid {label} {field} in {path}")
    for field, minimum in (
        ("rate_limit_attempt", 1),
        ("policy_attempt", 0),
        ("transient_attempt", 0),
        ("invocation_attempt", 0),
        *((name, 0) for name in _POLICY_LADDER_FIELDS),
    ):
        value = entry.get(field, minimum)
        if not isinstance(value, int) or isinstance(value, bool) or value < minimum:
            raise ResumeError(f"invalid {label} {field} in {path}")
    if not isinstance(entry.get("policy_fresh_pending", False), bool):
        raise ResumeError(f"invalid {label} policy_fresh_pending in {path}")
    retry_reason = entry.get("retry_reason", "fresh")
    if retry_reason not in {"fresh", "manual", "policy", "transient", "rate_limit"}:
        raise ResumeError(f"invalid {label} retry_reason in {path}")


def _claim(entry: dict[str, Any], *, attempt: int, manual: bool, resumable: bool) -> ResumeClaim:
    return ResumeClaim(
        attempt=attempt,
        manual=manual,
        resumable=resumable,
        rate_limit_attempt=entry.get("rate_limit_attempt", 1),
        policy_attempt=entry.get("policy_attempt", 0),
        transient_attempt=entry.get("transient_attempt", 0),
        invocation_attempt=entry.get("invocation_attempt", 0),
        retry_reason=entry.get("retry_reason", "fresh"),
        policy_conversation=entry.get("policy_conversation", 0),
        policy_continuations=entry.get("policy_continuations", 0),
        policy_compactions=entry.get("policy_compactions", 0),
        policy_stalled=entry.get("policy_stalled", 0),
        policy_fresh_pending=entry.get("policy_fresh_pending", False),
    )


def _require_owner(entry: dict[str, Any], path: Path, action: str) -> None:
    invocation = os.environ.get(INVOCATION_ENV)
    if entry.get("owner") != invocation:
        raise ResumeError(
            f"cannot {action} conversation {tuple(entry.get('logical', []))!r}: checkpoint ownership changed in {path}"
        )


def _entries(directory: Path, label: str) -> list[dict[str, Any]]:
    _require_directory(directory, f"{label} directory")
    entries: list[dict[str, Any]] = []
    for path in sorted(directory.glob("*.json")):
        entry = _read_object(path, label)
        _validate_entry(entry, path, label)
        logical = tuple(entry["logical"])
        if path.name != f"{_logical_id(logical)}.json":
            raise ResumeError(f"invalid {label} filename for {logical!r}: {path}")
        entry["_path"] = str(path)
        entries.append(entry)
    return sorted(entries, key=lambda item: (item["started_ns"], str(item["_path"])))


def active_entries(run_dir: Path | None = None) -> list[dict[str, Any]]:
    root = run_dir or _run_dir()
    if root is None:
        return []
    storage = resume_dir(root)
    if not storage.exists() and not storage.is_symlink():
        return []
    with _lock:
        ensure_storage(root)
        return _entries(active_dir(root), "active conversation")


def completed_entries(run_dir: Path | None = None) -> list[dict[str, Any]]:
    root = run_dir or _run_dir()
    if root is None:
        return []
    storage = resume_dir(root)
    if not storage.exists() and not storage.is_symlink():
        return []
    with _lock:
        ensure_storage(root)
        return _entries(completed_dir(root), "completed call")


def unfinished_entries(*, phase: str | None = None, target: str | None = None) -> list[dict[str, Any]]:
    entries = active_entries()
    if phase is not None:
        entries = [entry for entry in entries if entry.get("phase") == phase]
    if target is not None:
        entries = [entry for entry in entries if entry.get("target") == target]
    return entries


def previous_entries(*, phase: str | None = None, target: str | None = None) -> list[dict[str, Any]]:
    invocation = os.environ.get(INVOCATION_ENV)
    return [entry for entry in unfinished_entries(phase=phase, target=target) if entry.get("owner") != invocation]


def ensure_phase(phase: str) -> None:
    """Refuse to start a different phase while an old conversation is pending."""
    if not manual_mode():
        return
    old = previous_entries()
    if not old:
        return
    phases = {str(entry.get("phase")) for entry in old}
    if (
        phase == "bug_confirmation"
        and os.environ.get("SPECULAR_CI_CONFIRMATION") == "1"
        and phases <= CONTEXT_CONTROL_PHASES | {"bug_confirmation"}
    ):
        return  # The CI/single-session controller keeps the parent conversation suspended.
    if phases != {phase}:
        waiting = ", ".join(sorted(phases))
        raise ResumeError(
            f"this run has unfinished conversation(s) in {waiting}; "
            "resume that recorded phase, or pass --fresh-context to start over"
        )


def prepare_turn(
    logical: tuple[str, ...],
    *,
    phase: str,
    target: str,
    kind: str,
    adapter: Path,
    model: str | None,
    effort: str | None,
    claude_alias: str,
    cwd: Path | None,
    resume_state: Path,
    prompt_file: Path,
    log_file: Path,
    finding_id: str | None = None,
    codex_profile: str | None = None,
) -> ResumeClaim:
    """Register a fresh turn or claim its exact unfinished predecessor."""
    if not enabled():
        return ResumeClaim(attempt=1, manual=False, resumable=False)
    run_dir = _run_dir()
    assert run_dir is not None
    invocation = os.environ[INVOCATION_ENV]
    path = _entry_path(run_dir, logical)
    expected = _binding(
        phase=phase,
        target=target,
        kind=kind,
        adapter=adapter,
        model=model,
        effort=effort,
        claude_alias=claude_alias,
        cwd=cwd,
        resume_state=resume_state,
        prompt_file=prompt_file,
        log_file=log_file,
        finding_id=finding_id,
        codex_profile=codex_profile,
    )
    with _lock:
        if path.exists() or path.is_symlink():
            entry = _read_object(path, "active conversation")
            if entry.get("version") != SCHEMA_VERSION or entry.get("logical") != list(logical):
                raise ResumeError(f"active conversation identity mismatch in {path}")
            # codex_profile is optional in the binding, so compare it both ways.
            for field, value in {**expected, "codex_profile": codex_profile}.items():
                if entry.get(field) != value:
                    raise ResumeError(
                        f"cannot resume {target} {phase}: recorded {field}={entry.get(field)!r}, "
                        f"current value is {value!r}; pass --fresh-context to start over"
                    )
            previous_owner = entry.get("owner")
            manual = previous_owner != invocation
            if manual and not manual_mode():
                raise ResumeError(f"unfinished conversation {logical!r} requires specular run --run-id")
            # Policy recovery removes the old session to start a fresh
            # conversation, which may stop before recording its own session.
            fresh_without_session = (
                entry.get("policy_fresh_pending") is True
                and not resume_state.exists()
                and not resume_state.is_symlink()
            )
            if manual and not fresh_without_session:
                try:
                    state_info = resume_state.lstat()
                except OSError as exc:
                    raise ResumeError(
                        f"cannot resume {target} {phase}: native session state is unavailable at {resume_state}; "
                        "pass --fresh-context to start over"
                    ) from exc
                if not stat.S_ISREG(state_info.st_mode):
                    raise ResumeError(f"unsafe native session state for {target} {phase}: {resume_state}")
            _validate_entry(entry, path, "active conversation")
            attempt = entry["attempt"] + 1
            entry.update(expected)
            entry.update({"owner": invocation, "attempt": attempt, "updated_ns": time.time_ns()})
            _atomic_write(path, entry)
            return _claim(
                entry,
                attempt=attempt,
                manual=manual,
                resumable=resume_state.is_file(),
            )

        for entry in active_entries(run_dir):
            if entry.get("resume_state") == expected["resume_state"]:
                raise ResumeError(
                    f"native session state path already belongs to unfinished conversation {entry['logical']!r}"
                )
        # A native state file outlives the adapter call that created it.  For a
        # new logical turn, remove that stale binding before making the active
        # checkpoint visible.  A crash can now leave neither record, or an
        # active record with no session yet, but never a new record that points
        # at an old completed provider session.
        _clear_native_state(resume_state)
        now = time.time_ns()
        entry = {
            "version": SCHEMA_VERSION,
            "logical": list(logical),
            **expected,
            "owner": invocation,
            "attempt": 1,
            "started_ns": now,
            "updated_ns": now,
        }
        _atomic_write(path, entry)
        return ResumeClaim(attempt=1, manual=False, resumable=False)


def update_turn(logical: tuple[str, ...], **updates: Any) -> None:
    if not enabled():
        return
    run_dir = _run_dir()
    assert run_dir is not None
    path = _entry_path(run_dir, logical)
    with _lock:
        allowed = {
            "rate_limit_attempt",
            "policy_attempt",
            "transient_attempt",
            "invocation_attempt",
            "retry_reason",
            *_POLICY_LADDER_FIELDS,
            "policy_fresh_pending",
        }
        if set(updates) - allowed:
            raise ResumeError(f"unsupported conversation cursor update for {logical!r}")
        entry = _read_object(path, "active conversation")
        if entry.get("logical") != list(logical):
            raise ResumeError(f"active conversation identity mismatch in {path}")
        _validate_entry(entry, path, "active conversation")
        _require_owner(entry, path, "update")
        entry.update(updates)
        entry["updated_ns"] = time.time_ns()
        _validate_entry(entry, path, "active conversation")
        _atomic_write(path, entry)


def complete_turn(logical: tuple[str, ...], *, allow_previous_owner: bool = False) -> None:
    if not enabled():
        return
    run_dir = _run_dir()
    assert run_dir is not None
    path = _entry_path(run_dir, logical)
    with _lock:
        if not path.exists() and not path.is_symlink():
            return
        entry = _read_object(path, "active conversation")
        _validate_entry(entry, path, "active conversation")
        if entry.get("logical") != list(logical):
            raise ResumeError(f"active conversation identity mismatch in {path}")
        if not (allow_previous_owner and manual_mode()):
            _require_owner(entry, path, "complete")
        try:
            path.unlink()
        except OSError as exc:
            raise ResumeError(f"cannot complete conversation {logical!r}: {exc}") from exc


def reconcile_completed(logical: tuple[str, ...]) -> None:
    """Close mark_completed's safe write-before-unlink crash window."""
    if not enabled():
        return
    run_dir = _run_dir()
    assert run_dir is not None
    active_path = _entry_path(run_dir, logical)
    done_path = completed_dir(run_dir) / active_path.name
    with _lock:
        done = _read_object(done_path, "completed call")
        _validate_entry(done, done_path, "completed call")
        if done.get("logical") != list(logical):
            raise ResumeError(f"completed call identity mismatch in {done_path}")
        if not active_path.exists() and not active_path.is_symlink():
            return
        active = _read_object(active_path, "active conversation")
        _validate_entry(active, active_path, "active conversation")
        if active.get("logical") != list(logical):
            raise ResumeError(f"active conversation identity mismatch in {active_path}")
        comparable_active = {key: value for key, value in active.items() if key != "updated_ns"}
        comparable_done = {key: value for key, value in done.items() if key != "updated_ns"}
        if comparable_active != comparable_done or done["updated_ns"] < active["updated_ns"]:
            raise ResumeError(f"completed call does not match active conversation {logical!r}")
        try:
            active_path.unlink()
        except OSError as exc:
            raise ResumeError(f"cannot reconcile completed call {logical!r}: {exc}") from exc


def mark_completed(logical: tuple[str, ...]) -> None:
    """Remember an accepted call so a partial multi-target resume skips it."""
    if not enabled():
        return
    run_dir = _run_dir()
    assert run_dir is not None
    active_path = _entry_path(run_dir, logical)
    done_path = completed_dir(run_dir) / active_path.name
    with _lock:
        if active_path.exists() or active_path.is_symlink():
            entry = _read_object(active_path, "active conversation")
            _validate_entry(entry, active_path, "active conversation")
            if entry["logical"] != list(logical):
                raise ResumeError(f"active conversation identity mismatch in {active_path}")
            _require_owner(entry, active_path, "complete")
            entry["updated_ns"] = time.time_ns()
            _atomic_write(done_path, entry)
            try:
                active_path.unlink()
            except OSError as exc:
                raise ResumeError(f"cannot complete call {logical!r}: {exc}") from exc
            return
        if done_path.exists() or done_path.is_symlink():
            entry = _read_object(done_path, "completed call")
            _validate_entry(entry, done_path, "completed call")
            if entry["logical"] != list(logical):
                raise ResumeError(f"completed call identity mismatch in {done_path}")
            return
        raise ResumeError(f"missing active conversation for accepted call {logical!r}")


def completed_logicals(prefix: tuple[str, ...] = ()) -> set[tuple[str, ...]]:
    result: set[tuple[str, ...]] = set()
    for entry in completed_entries():
        logical = tuple(str(part) for part in entry["logical"])
        if logical[: len(prefix)] == prefix:
            result.add(logical)
    return result


def clear_completed(prefix: tuple[str, ...] = ()) -> None:
    for entry in completed_entries():
        logical = tuple(str(part) for part in entry["logical"])
        if logical[: len(prefix)] != prefix:
            continue
        run_dir = _run_dir()
        if run_dir is None:
            return
        path = completed_dir(run_dir) / f"{_logical_id(logical)}.json"
        if not manual_mode():
            _require_owner(entry, path, "clear completed")
        try:
            path.unlink()
        except FileNotFoundError:
            continue
        except OSError as exc:
            raise ResumeError(f"cannot clear completed call {logical!r}: {exc}") from exc


def complete_prefix(prefix: tuple[str, ...]) -> None:
    for entry in active_entries():
        logical = tuple(str(part) for part in entry["logical"])
        if logical[: len(prefix)] == prefix:
            complete_turn(logical, allow_previous_owner=True)


def has_prefix(prefix: tuple[str, ...]) -> bool:
    return any(tuple(str(part) for part in entry["logical"])[: len(prefix)] == prefix for entry in active_entries())
__SPECULAR_FILE_END__
cat > 'src/specular/rules.py' <<'__SPECULAR_FILE_END__'
"""Pinned hard rules for every Specular agent session.

Long sessions lose instructions to context compaction, and continuation prompts
(transient/policy/manual resume) carry none of the original phase prompt. The
rules in ``prompts/optional/rules.md`` are the few skill requirements whose violation
invalidates a run's results; they are restated at the start of every prompt the
launcher writes and, where the agent CLI supports it, in its system prompt.

Off by default, so prompts and adapter arguments are exactly what they were
before rule pinning. ``SPECULAR_RULES=on`` (also ``1``/``true``/``yes``) enables
it; single-session orchestration turns it on unless the variable is set.

Keep ``rules.md`` short and free of process-name tokens (for example the model
checker's class name or ``java``): some adapters pass the text in the CLI's
argv, where an agent's ``pkill -f <pattern>`` could otherwise match its own
session process.
"""

from __future__ import annotations

import os

from specular.prompts import PROMPTS_DIR

RULES_ENV = "SPECULAR_RULES"
RULES_TEMPLATE = "optional/rules.md"
RULES_TITLE = "# Specular hard rules"
RULES_SEPARATOR = "\n---\n\n"
_ON_VALUES = frozenset({"1", "true", "yes", "on"})


def enabled() -> bool:
    """Whether rule pinning is on (``SPECULAR_RULES=on``; off by default)."""
    return os.environ.get(RULES_ENV, "").strip().lower() in _ON_VALUES


def rules_block() -> str:
    """The titled rules block, or ``""`` when rule pinning is off."""
    if not enabled():
        return ""
    body = (PROMPTS_DIR / RULES_TEMPLATE).read_text(encoding="utf-8").strip()
    return f"{RULES_TITLE}\n\n{body}\n"


def rules_identity() -> str:
    """Path-free identity of the pinned rules, for confirmation verdict caching.

    The ``rules.md`` template text when rules are on; ``""`` when off, so runs
    without rule pinning keep fingerprints computed before it existed.
    """
    if not enabled():
        return ""
    return (PROMPTS_DIR / RULES_TEMPLATE).read_text(encoding="utf-8")


def with_rules(prompt: str) -> str:
    """Prepend the rules block to ``prompt`` once; identity when rules are off.

    Idempotent: a prompt that already starts with the current block is returned
    unchanged, so layered launch paths never pin the rules twice.
    """
    block = rules_block()
    if not block:
        return prompt
    prefix = f"{block}{RULES_SEPARATOR}"
    if prompt.startswith(prefix):
        return prompt
    return prefix + prompt
__SPECULAR_FILE_END__
cat > 'src/specular/schedulerlib.py' <<'__SPECULAR_FILE_END__'
"""Python port of scripts/exp/scheduler.sh (migration step 6).

Overnight batch scheduler: runs queue tasks through launch_pipeline.sh with N
parallel workers, pausing on quota and retrying transient API failures. Every
observable behavior (log lines, status files, summary tallies, exit codes) is
pinned by tests/unit/test_schedulerlib.py and the batch dry-run in tests/e2e.
The cutover changes and wart fixes below are deliberate deviations from the
bash original (git history preserves it).

Cutover changes (per-task isolation, agreed 2026-07-04):
  - every task's pipeline gets --run-id=<scheduler-run>-<n>-<name>: outputs go
    to an isolated runs/<id>/ workspace instead of the canonical
    case-studies/<name>/ dirs (which keep holding the artifact clone this
    scheduler sets up). One run dir per task,
    not per scheduler run — the run-scoped artifacts (pipeline.log, run.json)
    live at the run root and would collide across parallel workers.
  - the transient-retry agent.log probe reads the isolated run's real phase-1
    log; the bash probed case-studies/<name>/agent.log, which was never
    written, so that whole retry branch was dead.
  - the FAIL line reports the pipeline's real exit code (bash always said
    exit=0: `local rc=$?` read the failed `if` statement's own status).
  - unparseable usage JSON warns and proceeds like the pipeline's quota gate
    (bash treated it as over-quota and slept through reset windows).
  - queue parsing: an unterminated final line is kept (bash dropped the task);
    a whitespace-only line is blank (a tabs-only line was a phantom task); the
    queue-format help no longer advertises the never-implemented per-task
    prompt_file column.

Wart fixes (step 7, 2026-07-04 — goldens intentionally regenerated):
  - setup runs once, in main()'s setup phase. The bash ran setup_task again
    inside every run_task, doubling the setup logs; a clone failure now aborts
    the scheduler in the setup phase (the bash main-scope set -e did the same)
    instead of also having a silent per-task death path.
  - the summary tally counts dry-run tasks (`Dry=N`); the bash printed their
    DRY lines but counted them nowhere, so the tally didn't add up to Total.
  - the exit code is 1 when any task failed (0 otherwise); the bash always
    exited 0, invisible to cron/CI wrappers. Quota-drained ("not-started")
    tasks are a scheduling outcome, not a failure — they don't flip it.
  - setup paths are pathlib joins; the bash string interpolation leaked
    artifacts like `case-studies//artifact/` into logs when a malformed queue
    line yielded an empty name/repo field (identical for well-formed names).

Concurrency: bash forked a subshell per task; here each task runs in a thread
whose only work is spawning the pipeline subprocess, log/status bookkeeping and
backoff sleeps — the actual parallelism is the pipeline child processes, same
as bash.

Sleeps go through the external `sleep` command deliberately, so a test can stub
`sleep` on PATH to run the poll loop instantly (tests/e2e stubs it for the batch
dry-run).

Sanctioned deviations from the bash (agreed 2026-07-04, unit-test pinned):
  - malformed resets_at timestamps: bash's `date -d` died under set -e and took
    the whole scheduler down; _epoch degrades to the 60s floor instead
    (pipelinelib semantics).
  - numeric flags (--workers/--windows/--max-turns/--threshold*) are validated
    at parse time; bash accepted garbage and then hung or spun in arithmetic.
    --workers additionally requires >= 1: bash took 0/negative and the fill
    loop spun forever without ever dispatching a task.
  - a flag missing its value errors out cleanly; bash died on `set -u`.
  - a relative --prompt resolves via abspath; missing or unreadable guidance
    fails before scheduler logs or task workspaces are created.
"""

from __future__ import annotations

import os
import re
import subprocess
import sys
import threading
import time
from collections.abc import Collection, Mapping, Sequence
from contextlib import suppress
from datetime import datetime
from pathlib import Path

# scheduler.sh runs this file by path, which puts src/specular/ on sys.path but
# not src/; add the package root as pipelinelib does.
if __package__ in (None, ""):
    sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
from specular import quota
from specular.agent_config import AgentConfigError, load_agent_routing

SCRIPT_DIR = Path(__file__).resolve().parent  # src/specular
SPECULAR_ROOT = SCRIPT_DIR.parent.parent
# usage.sh and the default tasks.queue stay under scripts/exp/
EXP_DIR = SPECULAR_ROOT / "scripts" / "exp"

# the bash --help printed the scheduler.sh header comment via sed (lines 2 to
# the first blank line, `# ` stripped); the text is pinned by help_scheduler
HELP = """
Overnight batch scheduler for Specular pipeline.

Runs tasks from a queue file with N parallel workers.
Pauses when usage exceeds threshold, waits for 5-hour window reset, resumes.
Stops after exhausting MAX_WINDOWS resets.

Usage:
  specular batch [options]

Options:
  --workers N         Parallel workers (default: 3)
  --threshold N       Usage % to pause at for windows up to a day long,
                      such as Claude's 5-hour window (default: 80);
                      alias: --threshold-short
  --threshold-7day N  Usage % to pause at for longer windows, such as
                      Claude's 7-day window or Cursor's billing cycle
                      (default: 95); alias: --threshold-long
                      (Cursor's usage is checked only with
                      SPECULAR_CURSOR_QUOTA=1)
  --windows N         Max resets to wait through (default: 3)
  --queue FILE     Task queue file (default: scripts/exp/tasks.queue)
  --max-turns N    Max agent turns per task (default: 0 = unlimited)
  --prompt FILE     Pass one guidance file to every task
  --setup-only     Only clone repos, don't run pipeline
  --dry-run        Print commands without executing
  --claude-alias NAME  Claude CLI profile (default: claude).
                       Forwarded to specular run so quota checks target the
                       same account.

Queue format (tab-separated):
  name|github|lang|reference[TAB]flags

  - flags: optional specular run flags (e.g. --skip-analysis)
  - --run-id, --isolate, and --no-isolate are reserved for the scheduler

Workspace: every task's pipeline runs isolated under runs/<run>-<n>-<name>/
(scheduler passes --run-id; canonical inputs stay in case-studies/<name>/).
When --prompt is set, the file is forwarded as modeling guidance to every task.
"""

_TRANSIENT_RE = re.compile(r"API Error: 5[0-9][0-9]|Internal server error|overloaded_error|Overloaded")


def _epoch(ts: str) -> int:
    """`date -d "$ts" +%s`. On unparseable input the bash died under set -e
    (sanctioned deviation): degrade to 0 → hugely negative wait → the 60s
    floor, matching pipelinelib._epoch."""
    try:
        return int(datetime.fromisoformat(ts.replace("Z", "+00:00")).timestamp())
    except ValueError:
        return 0


def _grep(path: str, pattern: re.Pattern[str] | str) -> bool:
    """`grep -q <pattern> <path> 2>/dev/null` — byte-tolerant, missing file is
    just a miss."""
    try:
        text = Path(path).read_text(errors="replace")
    except OSError:
        return False
    if isinstance(pattern, str):
        return pattern in text
    return pattern.search(text) is not None


class Scheduler:
    def __init__(self) -> None:
        self.workers = 3
        self.threshold = "80"  # raw strings: displayed verbatim + exported to QUOTA_5H/7D
        self.threshold_7day = "95"
        self.max_windows = 3
        self.unchecked_agents_noted: set[str] = set()
        self.over_report = ""  # what check_usage found over quota, for the log
        self.queue_file = str(EXP_DIR / "tasks.queue")
        self.max_turns = 0
        self.prompt_file = ""
        self.dry_run = False
        self.setup_only = False
        self.claude_alias = os.environ.get("CLAUDE_ALIAS") or "claude"

        self.run_id = ""
        self.log_dir = ""
        self.windows_used = 0
        self.task_targets: list[str] = []
        self.task_flags: list[str] = []
        self._log_lock = threading.Lock()

    # ── logging ─────────────────────────────────────────────────────────────
    def log(self, msg: str) -> None:
        """`echo "[$(date ...)] $*" | tee -a scheduler.log`."""
        line = f"[{time.strftime('%Y-%m-%d %H:%M:%S')}] {msg}"
        with self._log_lock:
            print(line, flush=True)
            with open(f"{self.log_dir}/scheduler.log", "a") as f:
                f.write(line + "\n")

    def _sleep(self, secs: int) -> None:
        subprocess.run(["sleep", str(secs)], check=False)

    # ── arg parsing ─────────────────────────────────────────────────────────
    def parse_args(self, argv: list[str]) -> int | None:
        def val(i: int, flag: str) -> str | None:
            if i + 1 >= len(argv):
                print(f"ERROR: {flag} requires a value", file=sys.stderr)
                return None
            return argv[i + 1]

        def num(flag: str, v: str, as_int: bool) -> str | None:
            try:
                (int if as_int else float)(v)
            except ValueError:
                print(f"ERROR: invalid value for {flag}: '{v}'", file=sys.stderr)
                return None
            return v

        i = 0
        while i < len(argv):
            a = argv[i]
            if a in (
                "--workers",
                "--threshold",
                "--threshold-short",
                "--threshold-7day",
                "--threshold-long",
                "--windows",
                "--queue",
                "--max-turns",
                "--prompt",
                "--claude-alias",
            ):
                v = val(i, a)
                if v is None:
                    return 1
                if a in ("--workers", "--windows", "--max-turns"):
                    if num(a, v, as_int=True) is None:
                        return 1
                if a.startswith("--threshold") and num(a, v, as_int=False) is None:
                    return 1
                if a == "--workers":
                    self.workers = int(v)
                    if self.workers < 1:  # 0/negative would spin the fill loop forever
                        print(f"ERROR: --workers must be >= 1 (got {v})", file=sys.stderr)
                        return 1
                elif a in ("--threshold", "--threshold-short"):
                    self.threshold = v
                elif a in ("--threshold-7day", "--threshold-long"):
                    self.threshold_7day = v
                elif a == "--windows":
                    self.max_windows = int(v)
                elif a == "--queue":
                    self.queue_file = v
                elif a == "--max-turns":
                    self.max_turns = int(v)
                elif a == "--prompt":
                    self.prompt_file = v
                else:
                    self.claude_alias = v
                i += 2
            elif a.startswith("--claude-alias="):
                self.claude_alias = a.split("=", 1)[1]
                i += 1
            elif a == "--setup-only":
                self.setup_only = True
                i += 1
            elif a == "--dry-run":
                self.dry_run = True
                i += 1
            elif a in ("-h", "--help"):
                print(HELP.rstrip("\n"))
                return 0
            else:
                print(f"Unknown: {a}", file=sys.stderr)
                return 1
        return None

    # ── usage gate ──────────────────────────────────────────────────────────
    def check_usage(
        self,
        agents: Sequence[str] = ("claude-code",),
        models: Mapping[str, Collection[str | None]] | None = None,
    ) -> bool:
        """True = under quota, proceed. When an agent is over a threshold,
        writes the earliest resets_at into .reset_at and returns False. A
        fetch or parse failure warns and proceeds. *models* lists the models a
        task may run per agent (Cursor's usage depends on the model)."""
        resets: list[str] = []
        over_any = False
        self.over_report = ""
        queries: list[tuple[str, str | None]] = []
        for agent in agents:
            # A check that does not depend on the model is asked once per agent.
            per_model = (models or {}).get(agent) if agent in quota.MODEL_DEPENDENT_CHECKS else None
            queries += [(agent, model) for model in sorted(per_model or {None}, key=str)]
        for agent, model in queries:
            check = quota.check_for_agent(agent)
            if check is None:
                continue
            query = quota.QuotaQuery(usage_script=EXP_DIR / "usage.sh", claude_alias=self.claude_alias, model=model)
            try:
                status = check(query)
            except Exception:  # a failing check must not stop the scheduler
                status = quota.QuotaStatus(error="fetch")
            # Raw provider output for debugging; Claude's keeps its old name.
            name = ".usage.json" if agent == "claude-code" else f".usage-{agent}.json"
            Path(f"{self.log_dir}/{name}").write_bytes(status.raw)
            if status.error:
                kind = "parse" if status.error == "parse" else "fetch"
                self.log(f"WARN: usage {kind} failed for {agent}")
                continue
            try:
                over = quota.over_windows(status, self.threshold, self.threshold_7day)
            except ValueError:
                self.log(f"WARN: usage parse failed for {agent}")
                continue
            if over:
                over_any = True
                resets += [window.resets_at for window, _ in over]
                described = ", ".join(quota.describe(window, threshold) for window, threshold in over)
                if f"{agent} {described}" not in self.over_report:  # e.g. two models in one Cursor pool
                    self.over_report = f"{self.over_report}; {agent} {described}".lstrip("; ")
        if not over_any:
            return True
        known = sorted(r for r in resets if r)
        Path(f"{self.log_dir}/.reset_at").write_text(known[0] if known else "")
        return False

    def task_models(self, idx: int) -> dict[str, set[str | None]] | None:
        """Models task idx may run, by agent: its --agent and --model (the
        pipeline default is claude-code), or the default profile and every
        profile routed to a phase in its --agent-config. A model of None is
        the agent's own default. None when that config is unreadable; the
        pipeline then reports the error itself."""
        default_model = os.environ.get("SPECULAR_MODEL") or None  # as the pipeline resolves an unset model
        agent, model = "claude-code", default_model
        for flag in self.task_flags[idx].split():
            if flag.startswith("--agent="):
                agent = flag.split("=", 1)[1]
            elif flag.startswith("--model="):
                model = flag.split("=", 1)[1] or None
            elif flag.startswith("--agent-config="):
                try:
                    routing = load_agent_routing(Path(flag.split("=", 1)[1]).expanduser())
                except (AgentConfigError, RuntimeError):  # RuntimeError: unknown ~user
                    return None
                models: dict[str, set[str | None]] = {}
                for selection in [routing.default, *(routing.profiles[name] for name in routing.phases.values())]:
                    chosen = default_model if selection.model is None else selection.model or None
                    models.setdefault(selection.agent, set()).add(chosen)
                return models
        return {agent: {model}}

    def task_agents(self, idx: int) -> set[str] | None:
        """Agents task idx may run; None when its --agent-config is unreadable."""
        models = self.task_models(idx)
        return None if models is None else set(models)

    def quota_agents(self, idx: int) -> list[str]:
        """Agents of task idx whose quota is checked before it starts, noting
        once per agent that the others have no pre-run check. An unreadable
        --agent-config keeps the default agent's check."""
        agents = self.task_agents(idx)
        if agents is None:
            agents = {"claude-code"}
        checked = sorted(agent for agent in agents if quota.check_for_agent(agent) is not None)
        for agent in sorted(agents - set(checked) - self.unchecked_agents_noted):
            self.unchecked_agents_noted.add(agent)
            self.log(
                f"NOTE: no pre-run usage check for {agent} ({quota.no_check_reason(agent)}); "
                "relying on rate-limit detection"
            )
        return checked

    def wait_for_quota(
        self,
        agents: Sequence[str] = ("claude-code",),
        models: Mapping[str, Collection[str | None]] | None = None,
    ) -> bool | None:
        """Block until under quota. False once MAX_WINDOWS resets are exhausted:
        the scheduler stops. None when the reset is too far away to wait for:
        only the task being started is skipped."""
        while not self.check_usage(agents, models):
            over = f"Over quota: {self.over_report}" if self.over_report else "Over quota"
            reset_at = ""
            with suppress(OSError):
                reset_at = Path(f"{self.log_dir}/.reset_at").read_text().rstrip("\n")
            sleep_secs = 600
            if reset_at:
                sleep_secs = _epoch(reset_at) - int(time.time()) + 120
                if sleep_secs < 60:
                    sleep_secs = 60
            if sleep_secs > quota.MAX_QUOTA_WAIT_SECONDS:
                self.log(
                    f"{over}; the reset at {reset_at} is {sleep_secs / 86400:.1f} days away, "
                    "past the 7-day wait limit, so not waiting"
                )
                return None
            self.windows_used += 1
            if self.windows_used > self.max_windows:
                self.log(over)
                self.log(f"Max resets ({self.max_windows}) exhausted, stopping scheduler")
                return False
            if reset_at:
                self.log(
                    f"{over}, sleeping {sleep_secs}s until {reset_at} (reset {self.windows_used}/{self.max_windows})"
                )
            else:
                self.log(f"{over}, no reset time, sleeping {sleep_secs}s")
            self._sleep(sleep_secs)
        return True

    # ── task queue ──────────────────────────────────────────────────────────
    def load_queue(self) -> None:
        if not os.path.isfile(self.queue_file):
            self.log(f"Queue file not found: {self.queue_file}")
            raise SystemExit(1)
        text = Path(self.queue_file).read_text()
        # cutover fixes over the bash `while IFS= read -r` loop: an unterminated
        # final line is kept (bash silently dropped the task), and a
        # whitespace-only line is blank (bash stripped spaces only, so a
        # tabs-only line became a phantom task with an empty name)
        for line_number, line in enumerate(text.split("\n"), start=1):
            if not line.strip() or re.match(r"^\s*#", line):
                continue
            if "\t" in line:
                target, flags = line.split("\t", 1)
                flags = flags.lstrip("\t")
            else:
                target, flags = line, ""
            for flag in flags.split():
                if flag in {"--run-id", "--isolate", "--no-isolate"} or flag.startswith("--run-id="):
                    self.log(f"Queue line {line_number}: scheduler-reserved flag {flag}")
                    raise SystemExit(1)
            self.task_targets.append(target)
            self.task_flags.append(flags)
        self.log(f"Loaded {len(self.task_targets)} tasks from {self.queue_file}")

    # ── setup: clone repo ───────────────────────────────────────────────────
    def setup_task(self, idx: int) -> None:
        target = self.task_targets[idx]
        fields = target.split("|")
        name = fields[0]
        github = fields[1] if len(fields) > 1 else ""

        work_dir = SPECULAR_ROOT / "case-studies" / name
        (work_dir / "spec").mkdir(parents=True, exist_ok=True)
        (work_dir / "artifact").mkdir(parents=True, exist_ok=True)

        repo_name = github.split("/")[-1]
        artifact_dir = work_dir / "artifact" / repo_name
        dotgit = artifact_dir / ".git"
        if not dotgit.is_dir() and not dotgit.is_file():
            self.log(f"CLONE {name}: github.com/{github} -> {artifact_dir}")
            if self.dry_run:
                self.log(f"DRY-RUN: git clone --depth 1 https://github.com/{github} {artifact_dir}")
            else:
                proc = subprocess.run(
                    ["git", "clone", "--depth", "1", f"https://github.com/{github}", str(artifact_dir)],
                    stdout=subprocess.PIPE,
                    stderr=subprocess.STDOUT,
                    text=True,
                    check=False,
                )
                lines = proc.stdout.splitlines()
                if lines:  # bash: `git clone ... 2>&1 | tail -1` (raw stdout, not log())
                    print(lines[-1], flush=True)
                if proc.returncode != 0:
                    # set -e parity: aborts the scheduler from main()'s setup
                    # phase before any task starts
                    raise SystemExit(proc.returncode)

    # ── worker ──────────────────────────────────────────────────────────────
    def _write_status(self, idx: int, status: str) -> None:
        Path(f"{self.log_dir}/status/{idx}").write_text(status + "\n")

    def task_run_id(self, idx: int) -> str:
        """The pipeline --run-id for task idx: <scheduler-run>-<n>-<name>,
        sanitized to the run-id charset (it becomes a path segment under
        runs/). The index keeps duplicate queue names from attaching to the
        same run dir."""
        name = self.task_targets[idx].split("|")[0]
        return f"{self.run_id}-{idx + 1}-" + re.sub(r"[^A-Za-z0-9._-]", "_", name)

    def run_task(self, idx: int) -> None:
        target = self.task_targets[idx]
        flags = self.task_flags[idx]
        name = target.split("|")[0]
        task_log = f"{self.log_dir}/{idx + 1}-{name}.log"

        self.log(f"START #{idx + 1} {name}")
        self._write_status(idx, "running")

        # Every task runs in an isolated per-task workspace: runs/<run-id>/.
        # load_queue rejects isolation flags before dispatch, so this generated
        # ID cannot be overridden. One run dir per TASK (not per scheduler run):
        # the run-scoped artifacts (pipeline.log, run.json,
        # pipeline-summary.md) would otherwise collide across workers.
        task_run_id = self.task_run_id(idx)
        cmd = [
            "bash",
            f"{SPECULAR_ROOT}/scripts/launch/launch_pipeline.sh",
            f"--claude-alias={self.claude_alias}",
            f"--run-id={task_run_id}",
        ]
        if flags:
            cmd += flags.split()  # bash `read -ra` word-splitting: no quote handling
        if self.max_turns > 0:
            cmd.append(f"--max-turns={self.max_turns}")
        if self.prompt_file:
            cmd.append(f"--guidance={self.prompt_file}")
        cmd.append(target)

        if self.dry_run:
            self.log("DRY-RUN: " + " ".join(cmd))
            self._write_status(idx, "dry-run")
            return

        max_retries = 3
        for attempt in range(1, max_retries + 1):
            start_ts = int(time.time())
            with open(task_log, "w") as lf:
                rc = subprocess.run(cmd, stdout=lf, stderr=subprocess.STDOUT, check=False).returncode
            elapsed = int(time.time()) - start_ts
            if rc == 0:
                self.log(f"DONE  #{idx + 1} {name}  (success, {elapsed}s, attempt {attempt})")
                self._write_status(idx, "success")
                return
            # cutover fix: the bash FAIL line always said exit=0 (`local rc=$?`
            # read the failed `if` statement's own status); report the real code

            is_transient = _grep(task_log, _TRANSIENT_RE)
            # cutover fix: the bash probed case-studies/<name>/agent.log, a path
            # the pipeline never wrote (phase agent logs live under the work
            # dir); probe the isolated run's actual phase-1 agent log.
            # Best-effort, two known edges: retries reuse the run dir (run-id is
            # per task, not per attempt), so an attempt that dies before phase 1
            # truncates agent.log can read the previous attempt's API error and
            # misclassify a real failure as transient — costs at most the
            # remaining bounded backoffs.
            agent_log = f"{SPECULAR_ROOT}/runs/{task_run_id}/{name}/.specular-output/agent.log"
            if os.path.isfile(agent_log) and _grep(agent_log, "API Error:"):
                is_transient = True

            if is_transient and attempt < max_retries:
                backoff = 180 * attempt
                self.log(f"RETRY #{idx + 1} {name}  (API error, attempt {attempt}/{max_retries}, backoff {backoff}s)")
                self._sleep(backoff)
                continue

            self.log(f"FAIL  #{idx + 1} {name}  (exit={rc}, {elapsed}s, attempt {attempt})")
            self._write_status(idx, "failed")
            return

        # unreachable in practice (attempt 3's failure returns above) — bash had
        # the same dead tail, kept for parity
        self.log(f"FAIL  #{idx + 1} {name}  (exhausted {max_retries} retries)")
        self._write_status(idx, "failed")

    # ── main loop ───────────────────────────────────────────────────────────
    def main_loop(self) -> None:
        task_idx = 0
        active: list[threading.Thread] = []
        stopped = False

        while task_idx < len(self.task_targets) or active:
            # reap finished workers (bash: kill -0 sweep)
            active = [t for t in active if t.is_alive()]

            # fill worker slots
            while len(active) < self.workers and task_idx < len(self.task_targets):
                agents = self.quota_agents(task_idx)
                under = self.wait_for_quota(agents, self.task_models(task_idx)) if agents else True
                if under is None:  # nothing to wait for: skip this task, keep the rest of the queue
                    name = self.task_targets[task_idx].split("|")[0]
                    self.log(f"SKIP  #{task_idx + 1} {name}  (over quota)")
                    self._write_status(task_idx, "over-quota")
                    task_idx += 1
                    continue
                if not under:
                    self.log(f"Draining {len(active)} active tasks...")
                    for t in active:
                        t.join()
                    active = []
                    stopped = True
                    break
                t = threading.Thread(target=self.run_task, args=(task_idx,))
                t.start()
                active.append(t)
                task_idx += 1
                self._sleep(3)
            if stopped:
                break

            self._sleep(30)

        for t in active:
            t.join()

    def summary(self) -> int:
        self.log("===========================================")
        self.log("SUMMARY")
        total = len(self.task_targets)
        success = failed = dry = other = 0
        for i in range(total):
            name = self.task_targets[i].split("|")[0]
            try:
                s = Path(f"{self.log_dir}/status/{i}").read_text().rstrip("\n")
            except OSError:
                s = "not-started"
            if s == "success":
                success += 1
                self.log(f"  OK   {name}")
            elif s == "failed":
                failed += 1
                self.log(f"  FAIL {name}")
            elif s == "dry-run":
                dry += 1
                self.log(f"  DRY  {name}")
            else:
                other += 1
                self.log(f"  ---- {name} ({s})")
        self.log(
            f"Total={total}  Success={success}  Failed={failed}  Dry={dry}  Skipped={other}  Resets={self.windows_used}"
        )
        self.log(f"Logs: {self.log_dir}/")
        self.log("===========================================")
        return failed

    def main(self) -> int:
        self.log("===========================================")
        self.log(f"Specular Scheduler  run={self.run_id}")
        self.log(f"Workers={self.workers}  Threshold={self.threshold}%  MaxWindows={self.max_windows}")
        self.log("===========================================")

        self.load_queue()
        if not self.task_targets:
            self.log("Empty queue")
            return 0

        self.log("--- Setup phase ---")
        for i in range(len(self.task_targets)):
            self.setup_task(i)
        self.log("--- Setup complete ---")

        if self.setup_only:
            self.log("Setup-only mode, exiting")
            return 0

        self.main_loop()
        # wart fix (step 7): task failures surface in the exit code — the bash
        # always exited 0, so cron/CI wrappers couldn't tell a wiped-out run
        # from a clean one
        return 1 if self.summary() > 0 else 0

    def run(self, argv: list[str]) -> int:
        rc = self.parse_args(argv)
        if rc is not None:
            return rc

        # forward thresholds to launch_pipeline.sh's internal quota gate (its
        # QUOTA_5H/QUOTA_7D defaults don't read --threshold flags)
        os.environ["QUOTA_5H"] = os.environ["QUOTA_SHORT"] = self.threshold
        os.environ["QUOTA_7D"] = os.environ["QUOTA_LONG"] = self.threshold_7day

        if self.prompt_file and not self.prompt_file.startswith("/"):
            self.prompt_file = os.path.abspath(self.prompt_file)
        if self.prompt_file:
            try:
                with Path(self.prompt_file).open("rb"):
                    pass
            except OSError as exc:
                print(f"ERROR: cannot read --prompt file '{self.prompt_file}': {exc}", file=sys.stderr)
                return 1

        self.run_id = time.strftime("%Y%m%d_%H%M%S")
        self.log_dir = f"{SPECULAR_ROOT}/logs/scheduler/{self.run_id}"
        Path(self.log_dir, "status").mkdir(parents=True, exist_ok=True)

        return self.main()


def main(argv: list[str]) -> int:
    return Scheduler().run(argv)


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
__SPECULAR_FILE_END__

# --- files whose upstream copy has no trailing newline ---

# --- executable bits ---
chmod +x 'src/specular/phaselib.py'

# --- integrity manifest (sha256 of every file in this part) ---
cat > "$MANIFEST" <<'__SPECULAR_FILE_END__'
93e473bf4fff3a20085f5af7473b8279bb2d668c6558bdb0c286eee3bbbb5729  src/specular/context_control.py
145533cc252ae486df243b9e31a2ff97dfa36f0d6dd316d9b44e98bf2402b3ba  src/specular/context_runner.py
fc90039dcaa3af3d1f5ebce53975921088fee07746ecf45c3e59348985b34385  src/specular/delegation.py
fa04dcc01de2a4157b8f85bd269b8451a63785c4cf20eb243120e99d8c4c646f  src/specular/github_ci.py
6f34ffbb16241102a016a346dd27b591b0fd853ba79a26f0d8bf9b94f556a974  src/specular/native_compaction.py
a4c9c27510a0e158c7d0b06ef2cb11c8762977943e8af5b84255cdb06d9481e8  src/specular/notes.py
1cee72109732b6694539c981258090dd24418d5f22416ae453d9e6502550a603  src/specular/output_contract.py
0bd3928319e08bb2635560ec08298c73ccdd963b36ad5bb439bd4ad5f031b6c8  src/specular/output_index.py
792ccd29aa1d0c63b00cae8d20a009f911b2749c506b3ca4734c36a123c53d29  src/specular/persistent_findings.py
1f78747608160235520dca2a72a0d56bec4bfc011d22597f21ab88a2b6b9c87a  src/specular/phaselib.py
a0468756b7d1ecdcccccb8bb919116660c026d8ba44ccdef0c30a5444e09146a  src/specular/pipelinelib.py
036ec62b572822c140324258ac156f3dcc056b84d66a50613ec18c76edf7364a  src/specular/policy_recovery.py
907be6fd744dc88ba2db9b7251fcc1b9bb78979fd355921dbdb60ad481166b4d  src/specular/progress.py
947202ab99b2c3168c924c313d3fb6ad8055a8ae91a2f09244085abaca56ec7c  src/specular/prompts/__init__.py
7cf8d6c4b8f91adf85c8b1f9d56b3f8024785bd66c810cc20371791bcf05be32  src/specular/prompts/ci-initialization.md
953b1d5fa90089bb2e7bafce7b85d1d6a5caad904635f228bf6ccc8b21edaefa  src/specular/prompts/confirmation/challenge.md
46d3c846b88ea45669ba030d4d32539890ac749eb5a721d89bb20d56daf29f2e  src/specular/prompts/confirmation/consolidate-after-scenarios.md
e677306561e1daf22bd5c693dfb3b07aaeb398e37c71e915cb2566e60e568aae  src/specular/prompts/confirmation/consolidate-ledger-gaps.md
7c68b974e964233f032d9b74ab642db27e567e233b6bac56e8079718a7b429bf  src/specular/prompts/confirmation/consolidate.md
a8378dc0b90d0b7ed965166034f6a916ef6415f16935f78b78dcd3db69e80c27  src/specular/prompts/confirmation/context.md
201111b3f3e83ab3b301f3991c56997f886fb8cab61a5aa27aa7f04457e6599e  src/specular/prompts/confirmation/defend.md
4742086a3336378fe9935a37d025c72f59dcf867743d7bceed7d0db5dbbf59ec  src/specular/prompts/confirmation/issue-fix.md
f861c058c3a0137bf6a3996fed5dc9de5848891bafe70a38bc0892e14376a64d  src/specular/prompts/confirmation/orchestrate.md
0931bc86e664d46efd5b97b5355d38a9dcdb2e677e3da3d0565755c4d3173e01  src/specular/prompts/confirmation/repair-draft-retry.md
d66d5349612ee57fe53e1dc929daf887df48ab18f4522cce04ac7a95aa746249  src/specular/prompts/confirmation/reproduce.md
741c1244e87d9341d4b4281540c485d3468d161b22bb6155d96d365149ec2ecd  src/specular/prompts/incremental.md
549119e2021279fab53d77b8552761c1d7dc225eda85c13dc0578b2362a3152b  src/specular/prompts/optional/notes-worker.md
d46280da7ab0ccd4136111c9a652648e1d9c1569483500e16e911d3e2820e3d2  src/specular/prompts/optional/notes.md
955ba6ed33163d23d0ceb95622442c5ff58e9ea337e37385b247730f21d081ab  src/specular/prompts/optional/rules.md
fa21c6e34b4b5ae04e58215999a2670826c66efdfcce4d54cbf8fce3b3adf752  src/specular/prompts/policy/research-context-1.md
4d2d1f8ad8ba04d2b29e8c79b093cfa2a405b5ff1673d3b0ef3218bfefc241e7  src/specular/prompts/policy/research-context-2.md
563fd3f1a9f24d6faec0c06c13d80df2163ed73b5436eaa1f8adce23140aea58  src/specular/prompts/policy/research-context-3.md
783ea7dba73000c9c2c151426f555c5e9e6e9a96af6f62975b8e83ca8810c30a  src/specular/prompts/single-session/analysis-existing.md
8d3a0ef40ee1beb6410fa3d53535d930998eae8df5ace7cdbb6573b4cd9b2dea  src/specular/prompts/single-session/analysis.md
9793db50f8d8ec1fac94b95fa4e53841243d36a8b9a38ecec443a78f147d8fee  src/specular/prompts/single-session/delegation.md
bfafafd56b77956a688eeb5d9b5d9f5e5cd9fd5b7e372bdd6b576e72efca828f  src/specular/prompts/single-session/main.md
b77f6b3c99da4c65931860fb13fe7de4c8f2c6a95c7770b308f5cbbaff8ed7e0  src/specular/prompts/single-session/outputs-strict.md
737fcc9e77cfca7369ecb246680f21532e06f6c019bf8436c3100b7522e3a56d  src/specular/prompts/single-session/outputs.md
8c9c3d22969be2b0b54ab78782fb9e555fd4f085ac6ca11676eedced26826e60  src/specular/quota.py
b970e27eec484d3e03cc3175b0c5fd3c46968c2799ac5d2279c3bffd5580110f  src/specular/rename_check.py
091c1069b4d0bbce01f72e676daf71b911ec604ee119cbc7ec8e2dda920ffb42  src/specular/resource_summary.py
db57ffb714d3fc70df721bd3a89c8ca585a98813bad61702bfb88e7db529ccfb  src/specular/resumelib.py
958844bc6f728002efac397be4785740550ed2ee51b9911c2c194d89c0c8ebc8  src/specular/rules.py
9cc5d73ae06d8450e39ebb3ea74961241cfd96efda02e3f28294bd3df8670a48  src/specular/schedulerlib.py
__SPECULAR_FILE_END__

# --- verify this part ---
if command -v sha256sum >/dev/null 2>&1; then
  sha256sum -c --quiet "$MANIFEST" || die "unpacked files do not match the manifest"
  echo "Part 3: all files match the sha256 manifest."
elif command -v shasum >/dev/null 2>&1; then
  shasum -a 256 -c "$MANIFEST" >/dev/null || die "unpacked files do not match the manifest"
  echo "Part 3: all files match the sha256 manifest."
else
  echo "warning: no sha256sum/shasum found; integrity check skipped" >&2
fi
: > "$PREFIX/.specular-install/part3.ok"
