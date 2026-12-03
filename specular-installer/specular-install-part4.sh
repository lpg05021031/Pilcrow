#!/usr/bin/env bash
#
# specular-install-part4.sh - Specular 1.6.0 installer, part 4 of 4
#
# Source  : https://github.com/specular-org/Specular
# Commit  : 6137913d50cf54e7f6a878804fd4130bed197e68
# License : see the LICENSE file written by part 1 (upstream license)
#
# This part contains: src/ tools/  (from src/specular/single_session.py to tools/trace_debugger/src/utils/__init__.py)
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

PART=4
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
mkdir -p 'tools/cfa'
mkdir -p 'tools/cfa/src/main/java'
mkdir -p 'tools/cfa/src/main/java/CFG'
mkdir -p 'tools/cfa/src/main/java/grammar'
mkdir -p 'tools/cfa/src/main/java/parser'
mkdir -p 'tools/cfa/src/main/java/printer'
mkdir -p 'tools/context_control'
mkdir -p 'tools/inv_checking_tool'
mkdir -p 'tools/inv_checking_tool/src'
mkdir -p 'tools/inv_checking_tool/src/mcp'
mkdir -p 'tools/inv_checking_tool/src/mcp/handlers'
mkdir -p 'tools/inv_checking_tool/src/utils'
mkdir -p 'tools/spec_analyzer'
mkdir -p 'tools/spec_analyzer/src'
mkdir -p 'tools/spec_analyzer/src/spec_mcp'
mkdir -p 'tools/spec_analyzer/src/spec_mcp/handlers'
mkdir -p 'tools/spec_analyzer/src/spec_mcp/utils'
mkdir -p 'tools/tlc_tools'
mkdir -p 'tools/trace_debugger'
mkdir -p 'tools/trace_debugger/src'
mkdir -p 'tools/trace_debugger/src/client'
mkdir -p 'tools/trace_debugger/src/debugger'
mkdir -p 'tools/trace_debugger/src/executor'
mkdir -p 'tools/trace_debugger/src/tla_mcp'
mkdir -p 'tools/trace_debugger/src/tla_mcp/handlers'
mkdir -p 'tools/trace_debugger/src/tla_mcp/utils'
mkdir -p 'tools/trace_debugger/src/utils'

# --- files (verbatim upstream content) ---
cat > 'src/specular/single_session.py' <<'__SPECULAR_FILE_END__'
"""Single-session orchestration: one native main session per target for Phases 1-3.

The main session (phase key ``main``) performs analysis, spec generation,
harness generation, and validation in one native conversation. With
``--skip-analysis`` it starts at spec generation instead, from the Phase 1
outputs already in the target's output directory. It may request
native compaction, and every end of its turn is a handoff to this controller
(``context_runner`` binds it to the exact native session, rc 73). The
controller validates the handoff, runs the unchanged one-shot confirmation in
clean contexts, resumes the same conversation for repair requests, and runs the
unchanged classification once no repair work remains.

Durable lifecycle, per target (``<work>/.context-control/``):

``main-state.json`` (controller-owned; atomic writes)
    ``stage``: ``main`` (the main conversation owns the work), ``confirm`` (it
    yielded; a confirmation batch is pending or running), ``closed`` (the
    conversation is finished; classification and summary remain),
    ``classified`` (only the summary remains), or ``complete``.
    ``repair_round`` is the round the main conversation works on (0 = initial
    pass), ``session_id`` the native session every handoff must come from,
    ``rejection`` the reason the last handoff was refused, and
    ``auto_resumes`` how many times the controller already resumed the
    current handoff with such a reason (reset when a handoff is accepted).
    ``analysis`` is ``session`` (the main session performs code analysis) or
    ``existing`` (the run started from existing Phase 1 outputs); it is fixed
    when the state is created and survives resume and ``--fresh-context``.

``abandoning.json`` (controller-owned, transient)
    A ``--fresh-context`` abandonment in progress. Until it is removed, every
    invocation finishes that abandonment before any other work.

``confirmation.json`` (written by context_runner at each yield)
    ``pending`` -> ``confirming`` (with the dispatch identity) -> ``completed``,
    or ``rejected``. A request bound to another native session fails closed.

Repair rounds reuse the phased machinery unchanged: ``repair-loop.json``
reserves each global round once, ``.repair-phase3-snapshot.json`` records the
OPEN requests handed to the main session, ``.repair-phase3-commit.json`` binds
the accepted repair result to its exact ``findings.json``, and the scoped
dispatcher confirms only those violations. Every step is idempotent, so a
restart repositions each target from these files alone.
"""

from __future__ import annotations

import contextlib
import io
import json
import os
import re
import shutil
import sys
import time
from collections.abc import Iterator
from dataclasses import dataclass, field
from datetime import datetime
from pathlib import Path
from typing import TYPE_CHECKING, Any

if __package__ in (None, ""):
    sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

from specular import output_contract, resumelib, stop_gate
from specular.context_control import CONFIRMATION_REQUEST, CONFIRMATION_YIELD_RC, REPAIR_SNAPSHOT, write_json
from specular.delegation import delegation_pointer, delegation_section
from specular.notes import NOTES_ENV, notes_section
from specular.phaselib import (
    AgentFiles,
    BugConfirmationPhase,
    Phase,
    Workspace,
    _resume_state_path,
    _trim,
    _wc_l,
)
from specular.prompts import render
from specular.rules import RULES_ENV, with_rules
from specular.skill_refs import prompt_skill_ids

if TYPE_CHECKING:
    from specular.pipelinelib import Pipeline

PHASE_KEY = "main"
# Prompt additions that are off by default and on for single-session runs unless
# the variable is set: the pinned hard rules and the working-notes area.
PROMPT_DEFAULTS = (RULES_ENV, NOTES_ENV)
LAUNCHER = "launch_single_session.sh"
STATE_FILE = output_contract.MAIN_STATE_FILE
ABANDONED_DIR = ".context-control/abandoned"
ABANDONING_FILE = ".context-control/abandoning.json"  # a --fresh-context abandonment in progress
STAGES = ("main", "confirm", "closed", "classified", "complete")
REQUEST_STATUSES = ("pending", "confirming", "completed", "rejected")
CONFIRMATION_ENV = "SPECULAR_CI_CONFIRMATION"  # lets confirmation run while main stays suspended
HISTORY_LIMIT = 100
AUTO_RESUMES = 2  # automatic resumes of one rejected handoff within a run
ANALYSIS_MODES = ("session", "existing")
ANALYSIS_OUTPUTS = ("modeling-brief.md", "analysis-report.md")  # Phase 1 outputs --skip-analysis reuses
SESSION_STAGES = {
    "session": "code analysis, TLA+ spec generation, trace harness generation, and validation with bug hunting",
    "existing": "TLA+ spec generation, trace harness generation, and validation with bug hunting, "
    "starting from a completed code analysis",
}


class SingleSessionError(RuntimeError):
    """Persisted single-session state is inconsistent; refuse to guess."""


def _guidance_file(work: Path) -> Path | None:
    """The target-specific guidance staged for this run, if it has any content."""
    for candidate in (work / ".prompt-extra.initial.md", work / ".prompt-extra.md"):
        try:
            if candidate.is_file() and not candidate.is_symlink() and candidate.read_text(errors="replace").strip():
                return candidate
        except OSError:
            continue
    return None


def _continuation_prompt(
    text: str, *, work_dir: Path | None = None, notes: bool = False, delegation: bool = False
) -> str:
    """Single hook for every continuation or resume prompt this module generates.

    It covers the compaction continue prompt (written by context_runner), the
    post-confirmation repair and rejection prompts, and the fresh-context
    restart prompt. The pinned rules are prepended here; ``with_rules`` is
    idempotent, so prompts that also pass through phaselib's generic launch
    path still carry exactly one rules block. ``notes`` appends the working-
    notes pointer for ``work_dir``, ``delegation`` a one-line reminder of the
    delegation guidance (for a context that compaction just emptied), and a
    continuation that does not inline the target-specific guidance points to
    its staged file. ``_manual_prompt_extra``
    fragments are not wrapped: phaselib appends them (and the current guidance)
    to its own rules-pinned manual-resume prompt.
    """
    guidance = _guidance_file(work_dir) if work_dir is not None else None
    if guidance is not None and "\n## Target-Specific Instructions\n" not in text:
        text = (
            text.rstrip("\n")
            + f"\n\nThe target-specific instructions in `{guidance}` remain in effect; reread them before continuing.\n"
        )
    pointer = delegation_pointer() if delegation else ""
    if pointer:
        text = text.rstrip("\n") + f"\n\n{pointer}\n"
    if notes and work_dir is not None:
        text = text.rstrip("\n") + "\n" + notes_section(work_dir, first=False)
    return with_rules(text)


def has_existing_analysis(work: Path) -> bool:
    """Whether ``work`` holds the non-empty modeling brief a main session can start from."""
    brief = work / "modeling-brief.md"
    try:
        return brief.is_file() and bool(brief.read_text(errors="replace").strip())
    except OSError:
        return False


def _now() -> str:
    return datetime.now().astimezone().isoformat(timespec="seconds")


def _log(message: str) -> None:
    print(f"[{time.strftime('%H:%M:%S')}] {message}")


def apply_prompt_defaults() -> None:
    """Turn on the single-session prompt additions for this process and its children unless set.

    An exported-but-empty variable counts as unset, as with the other Specular switches.
    """
    for variable in PROMPT_DEFAULTS:
        if not os.environ.get(variable, "").strip():
            os.environ[variable] = "on"


# ── durable state ──────────────────────────────────────────────────────────


@dataclass
class MainState:
    stage: str = "main"
    repair_round: int = 0
    session_id: str | None = None
    context: str = "original"  # "fresh" after --fresh-context abandoned a session
    rejection: str | None = None
    auto_resumes: int = 0
    analysis: str = "session"  # "existing": the run started from existing Phase 1 outputs
    history: list[dict[str, Any]] = field(default_factory=list)

    def to_object(self, target: str) -> dict[str, Any]:
        return {
            "version": 1,
            "target": target,
            "stage": self.stage,
            "repair_round": self.repair_round,
            "session_id": self.session_id,
            "context": self.context,
            "rejection": self.rejection,
            "auto_resumes": self.auto_resumes,
            "analysis": self.analysis,
            "history": self.history[-HISTORY_LIMIT:],
        }

    @classmethod
    def from_object(cls, value: object, target: str) -> MainState:
        if not isinstance(value, dict) or value.get("version") != 1 or value.get("target") != target:
            raise SingleSessionError(f"invalid single-session state for {target}")
        stage = value.get("stage")
        repair_round = value.get("repair_round")
        session_id = value.get("session_id")
        context = value.get("context")
        rejection = value.get("rejection")
        auto_resumes = value.get("auto_resumes", 0)
        analysis = value.get("analysis", "session")
        history = value.get("history")
        if (
            stage not in STAGES
            or not isinstance(repair_round, int)
            or isinstance(repair_round, bool)
            or repair_round < 0
            or (session_id is not None and (not isinstance(session_id, str) or not session_id))
            or context not in ("original", "fresh")
            or (rejection is not None and not isinstance(rejection, str))
            or not isinstance(auto_resumes, int)
            or isinstance(auto_resumes, bool)
            or auto_resumes < 0
            or analysis not in ANALYSIS_MODES
            or not isinstance(history, list)
        ):
            raise SingleSessionError(f"invalid single-session state for {target}")
        return cls(
            stage=str(stage),
            repair_round=repair_round,
            session_id=session_id,
            context=str(context),
            rejection=rejection,
            auto_resumes=auto_resumes,
            analysis=str(analysis),
            history=[entry for entry in history if isinstance(entry, dict)],
        )


def state_path(work: Path) -> Path:
    return work / STATE_FILE


def load_state(work: Path, target: str) -> MainState | None:
    path = state_path(work)
    try:
        raw = json.loads(path.read_text())
    except FileNotFoundError:
        return None
    except (OSError, ValueError) as exc:
        raise SingleSessionError(f"cannot read single-session state {path}: {exc}") from exc
    return MainState.from_object(raw, target)


def save_state(work: Path, target: str, state: MainState, event: str) -> None:
    state.history.append({"event": event, "stage": state.stage, "repair_round": state.repair_round, "at": _now()})
    path = state_path(work)
    path.parent.mkdir(parents=True, exist_ok=True)
    write_json(path, state.to_object(target))


def load_request(work: Path) -> dict[str, Any] | None:
    path = work / CONFIRMATION_REQUEST
    try:
        raw = json.loads(path.read_text())
    except FileNotFoundError:
        return None
    except (OSError, ValueError) as exc:
        raise SingleSessionError(f"cannot read confirmation request {path}: {exc}") from exc
    if (
        not isinstance(raw, dict)
        or raw.get("status") not in REQUEST_STATUSES
        or not isinstance(raw.get("session_id"), str)
        or not raw["session_id"]
    ):
        raise SingleSessionError(f"invalid confirmation request {path}")
    return raw


def save_request(work: Path, request: dict[str, Any]) -> None:
    request["updated_at"] = _now()
    write_json(work / CONFIRMATION_REQUEST, request)


def native_session(work: Path) -> str | None:
    """The native session id the adapter persisted for the main conversation."""
    path = _resume_state_path(work / "main.log")
    try:
        raw = json.loads(path.read_text())
    except FileNotFoundError:
        return None
    except (OSError, ValueError) as exc:
        raise SingleSessionError(f"cannot read native session state {path}: {exc}") from exc
    session = raw.get("session_id") if isinstance(raw, dict) else None
    return session if isinstance(session, str) and session else None


def repair_snapshot_requests(work: Path) -> list[str]:
    """Request ids handed to the main session for its current repair round."""
    try:
        raw = json.loads((work / REPAIR_SNAPSHOT).read_text())
    except (OSError, ValueError):
        return []
    requests = raw.get("requests") if isinstance(raw, dict) else None
    return sorted(Path(name).stem for name in requests) if isinstance(requests, dict) else []


def resume_phase(phases: set[str]) -> str:
    """Interrupted phase an attach resumes; the controller positions each target."""
    if PHASE_KEY in phases and phases <= {PHASE_KEY, "bug_confirmation"}:
        return PHASE_KEY
    if phases in ({"bug_confirmation"}, {"bug_classification"}):
        return next(iter(phases))
    raise resumelib.ResumeError("unfinished conversations span multiple phases; pass --fresh-context to start over")


def has_unfinished_work(pipeline: Pipeline) -> bool:
    """Whether an attach without a live conversation still has controller work."""
    for name in pipeline.extract_names():
        try:
            state = load_state(Path(pipeline.get_work_dir(name)), name)
        except SingleSessionError as exc:
            raise resumelib.ResumeError(str(exc)) from exc
        if state is not None and state.stage != "complete":
            return True
        if (Path(pipeline.get_work_dir(name)) / ABANDONING_FILE).is_file():
            return True
    return False


# ── prompts ────────────────────────────────────────────────────────────────


def compaction_continue_prompt(status: str, handoff: str, work: Path) -> str:
    return _continuation_prompt(
        f"Continue the same Specular main session. Context compaction {status}. "
        f"First read the saved handoff at {handoff}; then open only evidence needed for the next work. "
        "Keep unresolved counterexamples, invalidated results and pending checks pending. "
        "This was an internal pause, not finalization or a new run. "
        "If compaction failed, continue without repeatedly retrying it. Continue the workflow, and hand off "
        "to confirmation as instructed when validation is complete.\n",
        work_dir=work,
        notes=True,
        delegation=True,
    )


def _repair_context(name: str, work: Path, repair_round: int, requests: list[str], *, new_session: bool = False) -> str:
    spec = work / "spec"
    listed = ", ".join(requests) if requests else "every OPEN request"
    opening = (
        "Specular confirmed the findings of an earlier main session for this target, in separate clean contexts. "
        "Confirmation judged some counterexamples to be spec, fault-model, or invariant artifacts rather than real "
        "bugs, and recorded each as a repair request. This session takes over that repair; inspect the workspace "
        "instead of assuming its state."
        if new_session
        else "Specular finished the confirmation batch you requested, in separate clean contexts. Confirmation judged "
        "some counterexamples to be spec, fault-model, or invariant artifacts rather than real bugs, and recorded "
        "each as a repair request. Continue this same session; do not restart completed work."
    )
    return f"""## Repair Round {repair_round}: Confirmation Results for {name}

{opening}

Read `{work}/confirmed-bugs.md` and the OPEN repair requests in `{spec}/repair-requests/` ({listed}). Process ONLY status OPEN. Use each request's cited evidence and cross-check the relevant implementation, tests, documentation, and declared failure model to revise the spec, fault model, or invariant so it faithfully expresses what the system permits and guarantees; do not optimize merely for making the artifact disappear.

Methodology — use these installed skills and follow them exactly:
- {prompt_skill_ids("bug-confirmation")} — apply its repair-request format, request state machine, and per-request repair procedure (how to repair each target, the full-trace soundness gate, and the OPEN → IN_REPAIR → CONSUMED transitions you own).
- {prompt_skill_ids("validation-workflow")} — repair and re-validate without overfitting, including the {prompt_skill_ids("tla-trace-workflow")} and {prompt_skill_ids("tla-checking-workflow")} skills it delegates to.

Run the complete conformance pass (full trace validation and model checking), update the existing evidence and each request's History, write the current violations to `{spec}/findings.json`, and mark each processed request CONSUMED. Do not run confirmation yourself, and do not edit `confirmed-bugs.md`. Then request confirmation again and follow the yield instruction; Specular confirms the violations in `findings.json` that the repairs can have changed and keeps the other verdicts.
"""


def _rejection_context(name: str, reason: str, *, new_session: bool = False) -> str:
    handoff = "the last handoff of an earlier main session" if new_session else "your last handoff"
    return f"""## Confirmation Request Not Accepted

Specular did not start confirmation for {name} after {handoff}:

{reason}

Fix the reported problem, save the current deliverables, then request confirmation again and follow the yield instruction.
"""


def _existing_work(work: Path, *, beyond_analysis: bool = False) -> list[str]:
    """Deliverables already in ``work``; ``beyond_analysis`` leaves out the Phase 1 outputs."""
    found: list[str] = []
    for relative in (
        "notes/INDEX.md",
        "modeling-brief.md",
        "analysis-report.md",
        "spec/base.tla",
        "spec/MC.tla",
        "spec/Trace.tla",
        "spec/instrumentation-spec.md",
        "harness/run.sh",
        "spec/changelog.md",
        "spec/bug-report.md",
        "spec/findings.json",
        "confirmed-bugs.md",
    ):
        if beyond_analysis and relative in ANALYSIS_OUTPUTS:
            continue
        if (work / relative).is_file():
            found.append(f"`{work / relative}`")
    traces = work / "traces"
    if traces.is_dir() and not traces.is_symlink():
        count = len(list(traces.rglob("*.ndjson")))
        if count:
            found.append(f"{count} trace file(s) under `{traces}`")
    return found


def _fresh_context_section(name: str, work: Path) -> str:
    existing = _existing_work(work)
    listed = "\n".join(f"- {item}" for item in existing) if existing else "- (no deliverables yet)"
    return f"""## Continue From Existing Work

An earlier main session for {name} in this run was abandoned so this run can continue with fresh context. Its workspace remains:

{listed}

These are the earlier session's results, not yours. Read `notes/INDEX.md` first if it exists. Check the existing artifacts against the source and the skills instead of trusting them, keep what is valid, and continue from the first stage whose deliverables are missing or invalid. Earlier confirmation reports are not results of this session.
"""


# ── the main-session launcher phase ────────────────────────────────────────


class SingleSessionPhase(Phase):
    key = PHASE_KEY
    title = "Specular — Single-Session Main Session"
    usage = r"""
Single-session orchestration: one agent per target performs code analysis, spec
generation, harness generation, and validation in a single native conversation,
then hands its findings to the controller for confirmation. Started by
`specular run`; not a standalone phase.

Usage:
  launch_single_session.sh [options] "name|github|lang|reference" [...]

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
  --artifact=PATH     Source code path

"""
    check_header = "Checking repositories..."
    check_fail_msg = (
        "ERROR: Some repositories are missing. Use --artifact=<path> or place repos under <name>/artifact/<repo>/."
    )
    check_ok_msg = "All repos OK."
    yield_message = "Main session yielded to the single-session controller."
    # Retry budgets are per controller step (initial pass, each repair round,
    # rejection resume, or attach); retries within one step still accumulate.
    carry_retry_budgets = False

    def target_name(self, target: str) -> str:
        return _trim(target.split("|", 1)[0])

    def check(self, ws: Workspace, names: list[str]) -> bool:
        ok = True
        for name in names:
            if ws.find_repo_dir(name):
                print(f"  OK  {name}")
            else:
                print(f"  MISSING  {name} — use --artifact=<path> or place repo at {name}/artifact/<repo>/")
                ok = False
            work = ws.work_dir(name)
            try:
                analysis = self._analysis_mode(work, name)
            except SingleSessionError as exc:
                print(f"  INVALID  {name} — {exc}")
                ok = False
                continue
            if analysis == "existing" and not has_existing_analysis(work):
                print(f"  MISSING  {name} — modeling-brief.md (this run starts from existing code-analysis outputs)")
                self.check_fail_msg = "ERROR: Missing prerequisites. Run code analysis first."
                ok = False
        return ok

    @staticmethod
    def _analysis_mode(work: Path, name: str) -> str:
        state = load_state(work, name)
        return state.analysis if state is not None else "session"

    def agent_files(self, ws: Workspace, name: str) -> AgentFiles:
        wd = ws.work_dir(name)
        return {"log": wd / "main.log", "pid": wd / "main.pid", "prompt": wd / ".main-prompt.md", "mkdirs": [wd]}

    def _main_prompt(self, ws: Workspace, target: str, *, notes_first: bool = True) -> str:
        parts = [_trim(x) for x in target.split("|", 3)]
        parts += [""] * (4 - len(parts))
        name, github, language, reference = parts
        work = ws.work_dir(name)
        analysis = self._analysis_mode(work, name)
        if analysis == "existing":
            analysis_stage = render("single-session/analysis-existing", work_dir=str(work))
        else:
            analysis_stage = render("single-session/analysis", analysis_skill=prompt_skill_ids("code-analysis"))
        contract = render(
            "single-session/outputs-strict" if output_contract.strict() else "single-session/outputs",
            work_dir=str(work),
            spec_dir=str(work / "spec"),
        )
        prompt = render(
            "single-session/main",
            session_stages=SESSION_STAGES[analysis],
            analysis_stage=analysis_stage.rstrip("\n"),
            output_contract=contract.rstrip("\n"),
            name=name,
            github=github,
            language=language,
            reference=reference,
            repo=ws.find_repo_dir(name),
            work_dir=str(work),
            spec_dir=str(work / "spec"),
            specgen_skill=prompt_skill_ids("spec-generation"),
            harness_skill=prompt_skill_ids("harness-generation"),
            validation_skill=prompt_skill_ids("validation-workflow"),
            trace_skill=prompt_skill_ids("tla-trace-workflow"),
            checking_skill=prompt_skill_ids("tla-checking-workflow"),
        )
        prompt += notes_section(work, first=notes_first)
        prompt += delegation_section(work)
        return self._with_extra(ws, name, prompt)

    def _resume_context(self, ws: Workspace, name: str, *, new_session: bool = False) -> str:
        """Rejection and repair context; ``new_session`` words it for a session that did not hand off."""
        work = ws.work_dir(name)
        state = load_state(work, name)
        if state is None:
            return ""
        sections: list[str] = []
        if state.rejection:
            sections.append(_rejection_context(name, state.rejection, new_session=new_session))
        if state.repair_round > 0 and (work / REPAIR_SNAPSHOT).is_file():
            requests = repair_snapshot_requests(work)
            sections.append(_repair_context(name, work, state.repair_round, requests, new_session=new_session))
        return "\n".join(sections)

    def _resumable(self, ws: Workspace, name: str) -> bool:
        if not resumelib.enabled():
            return False
        logical = ("phase", self.key, name)
        active = any(tuple(entry.get("logical", ())) == logical for entry in resumelib.active_entries())
        return active and _resume_state_path(self.agent_files(ws, name)["log"]).is_file()

    def build_prompt(self, ws: Workspace, target: str) -> str:
        name = self.target_name(target)
        work = ws.work_dir(name)
        resumable = self._resumable(ws, name)
        context = self._resume_context(ws, name, new_session=not resumable)
        if resumable:
            return _continuation_prompt(
                context
                or (
                    f"Continue the Specular main session for {name} from where it stopped. Keep completed work, "
                    "finish the remaining stages, and hand off to confirmation as instructed."
                ),
                work_dir=work,
            )
        state = load_state(work, name)
        fresh = state is not None and state.context == "fresh"
        # A restarted session continues earlier notes rather than opening the area.
        prompt = self._main_prompt(ws, target, notes_first=not (fresh or context))
        if fresh or context:
            sections = [_fresh_context_section(name, work)] if _existing_work(work) else []
            if context:
                sections.append(context)
            return _continuation_prompt(prompt.rstrip("\n") + "\n\n" + "\n".join(sections), work_dir=work)
        return prompt

    def _manual_prompt_extra(self, ws: Workspace, name: str) -> str:
        extra = super()._manual_prompt_extra(ws, name)
        context = self._resume_context(ws, name)
        return extra + ("\n\n" + context if context else "")

    def finalize_outputs(
        self, ws: Workspace, names: list[str], *, adapter: Path, dry_run: bool
    ) -> list[tuple[str, int]]:
        if dry_run:
            return []
        for name in names:
            print(f"ERROR: {name}: the main session ended without a controller handoff")
        return [(name, 1) for name in names]

    def summarize(self, ws: Workspace, names: list[str]) -> None:
        print()
        print("========================================")
        print(" Results")
        print("========================================")
        for name in names:
            report = ws.work_dir(name) / "spec" / "bug-report.md"
            if report.is_file():
                print(f"  {name}: spec/bug-report.md ({_wc_l(report)} lines)")
            else:
                print(f"  {name}: no spec/bug-report.md (check log)")

    def monitor_line(self, ws: Workspace) -> str | None:
        return self._monitor(ws, "main.log", "  Monitor: tail -f */.specular-output/main.log")


# ── the controller ─────────────────────────────────────────────────────────


@contextlib.contextmanager
def _confirmation_environment() -> Iterator[None]:
    previous = os.environ.get(CONFIRMATION_ENV)
    os.environ[CONFIRMATION_ENV] = "1"
    try:
        yield
    finally:
        if previous is None:
            os.environ.pop(CONFIRMATION_ENV, None)
        else:
            os.environ[CONFIRMATION_ENV] = previous


class SingleSessionRun:
    """Drive every target's main session through confirmation and repair."""

    def __init__(self, pipeline: Pipeline) -> None:
        self.p = pipeline
        self.names = pipeline.extract_names()
        self.descriptors = {pipeline._descriptor_name(target): target for target in pipeline.targets}

    def work(self, name: str) -> Path:
        return Path(self.p.get_work_dir(name))

    # ── entry ──
    def main(self) -> int:
        p = self.p
        p.print_run_header()
        if p.skip_analysis:
            print("Orchestration: single-session (one main session per target for spec generation through validation,")
            print("               from existing code-analysis outputs; confirmation and classification run in")
            print("               separate clean contexts)")
        else:
            print("Orchestration: single-session (one main session per target for analysis through validation;")
            print("               confirmation and classification run in separate clean contexts)")
        if output_contract.strict():
            print(f"Outputs:       every phase output is required ({output_contract.STRICT_ENV}=on)")
        print()
        p.validate_agent_adapter()
        names = self.names
        if len(p.targets) == 1 and not names:
            _log(f"ERROR: no target name parsed from '{p.targets[0]}', aborting")
            raise SystemExit(1)
        if p.run_dir is None:
            _log("ERROR: single-session orchestration requires an isolated run directory")
            raise SystemExit(1)
        p.stage_guidance(names)
        p.prepare_source_snapshots(names)
        p.prepare_persistent_findings(names)
        p.initialize_resource_summaries(names)
        start = int(time.time())
        if p.dry_run:
            self._dry_run()
        else:
            try:
                self._drive()
            except (SingleSessionError, resumelib.ResumeError) as exc:
                _log(f"ERROR: {exc}")
                return 1
        classified = not p.dry_run and all(self._load(name).stage in ("classified", "complete") for name in names)
        if not p.skip_confirmation and not p.dry_run and not classified:
            p.persist_findings(names)
        if p.skip_classification:
            _log("Skipping Phase 4b (--skip-classification)")
        elif classified:
            _log("Phase 4b already completed for every target; continuing with the summary")
        else:
            with p.resource_phase("phase4b", names):
                p.wait_for_phase_quota("classify")
                p.run_phase4b_classification()
            if not p.dry_run:
                # Durable before the summary: an interruption now must not repeat Phase 4b.
                for name in names:
                    self._advance(name, "classified")
        if not p.dry_run and p.run_dir is not None:
            try:
                active = resumelib.active_entries(p.run_dir)
            except resumelib.ResumeError as exc:
                _log(f"ERROR: cannot verify completed conversation state: {exc}")
                return 1
            if active:
                phases = ", ".join(sorted({str(entry.get("phase")) for entry in active}))
                _log(f"ERROR: pipeline cannot complete with unfinished conversation(s) in {phases}")
                return 1
        p.generate_summary()
        if not p.dry_run:
            self._publish_validation_limits()
        p._complete_resource_summaries(names)
        p.refresh_output_indexes()
        if not p.dry_run:
            for name in names:
                self._advance(name, "complete")
        elapsed = int(time.time()) - start
        print()
        _log(f"Pipeline completed in {elapsed // 60}m {elapsed % 60}s")
        return 0

    def _dry_run(self) -> None:
        p = self.p
        with p.resource_phase("main", self.names):
            p._phase(
                self._main_banner(0, existing_analysis=p.skip_analysis),
                LAUNCHER,
                p._phase_args(p.targets, phase="main"),
            )
        if p.skip_confirmation:
            _log("Skipping Phase 4a (--skip-confirmation)")
            return
        with p.resource_phase("phase4a", self.names):
            p.run_phase4_confirmation()
        if p.skip_repair_loop:
            _log("Skipping repair loop (--skip-repair-loop)")
            return
        self._repair_loop_banner()
        _log(
            "[DRY RUN] OPEN repair requests resume the same main session; Specular then confirms its current violations"
        )

    @staticmethod
    def _main_banner(repair_round: int, *, existing_analysis: bool = False) -> str:
        if repair_round:
            return f"REPAIR ROUND {repair_round}: MAIN SESSION (resumed with confirmation results)"
        if existing_analysis:
            return "MAIN SESSION: spec → harness → validation from existing code analysis (one session per target)"
        return "MAIN SESSION: analysis → spec → harness → validation (one session per target)"

    def _repair_loop_banner(self) -> None:
        cap = int(self.p.max_repair_rounds)
        print()
        print("════════════════════════════════════════════════════════════")
        _log(f"REPAIR LOOP (main-session back-edge) — cap={'unlimited' if cap == 0 else f'{cap} rounds'}")
        print("════════════════════════════════════════════════════════════")

    # ── state helpers ──
    def _load(self, name: str) -> MainState:
        state = load_state(self.work(name), name)
        if state is None:
            raise SingleSessionError(f"{name}: missing single-session state")
        return state

    def _save(self, name: str, state: MainState, event: str) -> None:
        save_state(self.work(name), name, state, event)

    def _advance(self, name: str, stage: str) -> None:
        state = self._load(name)
        if STAGES.index(state.stage) < STAGES.index(stage):
            state.stage = stage
            self._save(name, state, stage)

    def _close_conversation(self, name: str) -> None:
        resumelib.complete_turn(("phase", PHASE_KEY, name), allow_previous_owner=True)

    def _start(self) -> None:
        """Create missing state; a fresh-context invocation abandons the old session's records."""
        p = self.p
        if p.fresh_context or any((self.work(name) / ABANDONING_FILE).is_file() for name in self.names):
            self._abandon_previous_sessions()
            return
        states = {name: load_state(self.work(name), name) for name in self.names}
        new = [name for name, state in states.items() if state is None]
        analysis = "existing" if p.skip_analysis else "session"
        if p.skip_analysis:
            self._require_existing_analysis(new)
            for name, state in states.items():
                if (
                    state is not None
                    and state.analysis == "session"
                    and state.stage == "main"
                    and not state.repair_round
                ):
                    raise SingleSessionError(
                        f"{name}: --skip-analysis does not apply to this run: its main session performs code "
                        "analysis and has not handed off yet. Resume without --skip-analysis, or pass "
                        "--fresh-context to start a new main session from the existing analysis outputs"
                    )
        for name in new:
            work = self.work(name)
            if load_request(work) is not None:
                raise SingleSessionError(f"{name}: confirmation request exists without controller state")
            self._save(name, MainState(analysis=analysis), "start")
        p.reconcile_deferred_state()
        dangling = {name for name in self.names if self._dangling_commit(name)}
        if dangling:
            # Finish it before a main session rewrites the findings it is bound to.
            self._finish_committed_repairs(dangling, "a committed repair result no confirmation request covers")
        p.regenerate_ledger()

    def _require_existing_analysis(self, names: list[str]) -> None:
        """Fail before any state is written when a target lacks the Phase 1 outputs to start from."""
        missing = [name for name in names if not has_existing_analysis(self.work(name))]
        if missing:
            listed = ", ".join(f"{name} ({self.work(name) / 'modeling-brief.md'})" for name in missing)
            raise SingleSessionError(
                "--skip-analysis starts the main session from existing code-analysis outputs, but "
                f"modeling-brief.md is missing or empty for {listed}. Run code analysis first, or place its "
                "outputs in the target's output directory"
            )

    def _prior_main_state(self, name: str) -> tuple[bool, str]:
        """Whether a main state exists to abandon (current, or archived by an interrupted
        abandonment), and the analysis mode it recorded."""
        work = self.work(name)
        candidates: list[Path] = []
        marker = work / ABANDONING_FILE
        with contextlib.suppress(OSError, ValueError, KeyError, TypeError):
            stamp = str(json.loads(marker.read_text())["stamp"])
            candidates.append(work / ABANDONED_DIR / stamp / Path(STATE_FILE).name)  # already archived
        candidates.append(state_path(work))
        for path in candidates:
            if path.is_file():
                try:
                    return True, MainState.from_object(json.loads(path.read_text()), name).analysis
                except (OSError, ValueError, SingleSessionError):
                    return True, "session"
        return False, "session"

    def _dangling_commit(self, name: str) -> bool:
        """A repair commit proof that the current handoff will not dispatch."""
        commit = self.p.load_repair_phase3_commit(name)
        if commit is None:
            return False
        work = self.work(name)
        state = load_state(work, name)
        request = load_request(work)
        if (
            state is None
            or request is None
            or state.stage not in ("main", "confirm")
            or state.repair_round != int(commit["repair_round"])
        ):
            return True
        if request.get("kind") == "scoped" and request["status"] == "confirming":
            return False  # _dispatch_scoped binds (or refuses) it by its token
        return request["status"] not in ("pending", "rejected")

    def _finish_committed_repairs(self, recovered: set[str], what: str) -> None:
        p = self.p
        if p.skip_confirmation or p.skip_repair_loop:
            disabled = "--skip-confirmation" if p.skip_confirmation else "--skip-repair-loop"
            raise SingleSessionError(
                f"cannot use {disabled} while a committed repair result is pending; "
                "resume once without that flag so its exact findings can be reconciled"
            )
        _log(f"Finishing {what}")
        with p.resource_phase("phase4a", self.names), _confirmation_environment():
            p.process_pending_repair_results(recovered)
        p.regenerate_ledger()

    def _abandon_previous_sessions(self) -> None:
        """Archive the old session's records and start fresh; resumable after a crash.

        The abandoning marker is durable before anything moves and is removed
        only once the fresh state is complete, so an interrupted abandonment is
        finished by the next invocation instead of leaving no state or the old
        session's request looking current.
        """
        p = self.p
        # A run that started from existing analysis keeps doing so; --skip-analysis also selects it now.
        prior = {name: self._prior_main_state(name) for name in self.names}
        analysis = {
            name: "existing" if p.skip_analysis or prior[name][1] == "existing" else "session" for name in self.names
        }
        self._require_existing_analysis([name for name in self.names if analysis[name] == "existing"])
        stamp = f"{time.time_ns()}"
        for name in self.names:
            work = self.work(name)
            marker = work / ABANDONING_FILE
            try:
                stamp = str(json.loads(marker.read_text())["stamp"])
            except FileNotFoundError:
                marker.parent.mkdir(parents=True, exist_ok=True)
                write_json(marker, {"stamp": stamp})
            except (OSError, ValueError, KeyError, TypeError) as exc:
                raise SingleSessionError(f"{name}: invalid fresh-context marker {marker}: {exc}") from exc
            archive = work / ABANDONED_DIR / stamp
            for relative in (STATE_FILE, CONFIRMATION_REQUEST):
                source = work / relative
                # Archived once: a file next to an archived copy is this abandonment's own output.
                if source.is_file() and not (archive / source.name).exists():
                    archive.mkdir(parents=True, exist_ok=True)
                    shutil.move(str(source), str(archive / source.name))
        # Recover like the phased pipeline: restore an uncommitted repair
        # snapshot to OPEN and finish any committed result before new work.
        recovered = p.prepare_repair_state()
        if recovered:
            self._finish_committed_repairs(
                recovered, "the committed repair result of the abandoned session before the fresh main session"
            )
        for name in self.names:
            # Nothing was abandoned when only seeded Phase 1 outputs exist: that session starts original.
            seeded = (
                analysis[name] == "existing"
                and not prior[name][0]
                and not _existing_work(self.work(name), beyond_analysis=True)
            )
            state = MainState(context="original" if seeded else "fresh", analysis=analysis[name])
            self._save(name, state, "fresh-context")
        if not p.skip_confirmation and not p.skip_repair_loop:
            needing = [name for name in self.names if self._open_requests(name)]
            if needing:
                self._reserve_repair_round(needing)
        for name in self.names:
            (self.work(name) / ABANDONING_FILE).unlink(missing_ok=True)

    def _position(self, name: str) -> MainState:
        """Reconcile one target's stage with its durable evidence (idempotent)."""
        work = self.work(name)
        state = self._load(name)
        if state.stage in ("closed", "classified", "complete"):
            self._close_conversation(name)
            return state
        request = load_request(work)
        if request is None:
            if state.stage == "confirm":
                raise SingleSessionError(f"{name}: controller state expects a confirmation request that is missing")
            return state
        session = request["session_id"]
        native = native_session(work)
        if native is not None and native != session:
            raise SingleSessionError(
                f"{name}: confirmation request belongs to native session {session}, but the main conversation "
                f"is {native}; pass --fresh-context to start over"
            )
        if state.session_id is not None and state.session_id != session:
            raise SingleSessionError(
                f"{name}: confirmation request belongs to another main conversation; pass --fresh-context to start over"
            )
        status = request["status"]
        if status in ("pending", "confirming") and (state.stage != "confirm" or state.session_id != session):
            state.stage = "confirm"
            state.session_id = session
            state.rejection = None
            self._save(name, state, "yield")
        elif status == "rejected" and state.stage != "main":
            state.stage = "main"
            state.rejection = str(request.get("reason") or "the handoff was invalid")
            self._save(name, state, "rejected")
        return state

    def _open_requests(self, name: str) -> list[Path]:
        from specular.pipelinelib import rr_status

        return [path for path in self.p._rr_files(name) if rr_status(path) == "OPEN"]

    # ── the loop ──
    def _drive(self) -> None:
        self._start()
        while True:
            states = {name: self._position(name) for name in self.names}
            stalled = self._unfinished_reservations(states)
            if stalled:
                # A crash interrupted a round reservation: finish it before any
                # main session starts, so the round is not handed out again.
                self._reserve_repair_round(stalled)
                continue
            main_names = [name for name in self.names if states[name].stage == "main"]
            if main_names:
                self._run_main(main_names, states)
                continue
            confirm_names = [name for name in self.names if states[name].stage == "confirm"]
            if not confirm_names:
                return
            self._confirm(confirm_names, states)

    def _run_main(self, names: list[str], states: dict[str, MainState]) -> None:
        p = self.p
        repair_round = max(states[name].repair_round for name in names)
        banner = self._main_banner(
            repair_round, existing_analysis=all(states[name].analysis == "existing" for name in names)
        )
        if all(states[name].rejection for name in names):
            banner = "MAIN SESSION (resumed after an unaccepted confirmation request)"
        p.wait_for_phase_quota("main")
        try:
            with p.resource_phase("main", names):
                p._phase(banner, LAUNCHER, p._phase_args([self.descriptors[name] for name in names], phase="main"))
        except SystemExit as exc:
            if exc.code != CONFIRMATION_YIELD_RC:
                raise
        else:
            raise SingleSessionError("main session launcher returned without a controller handoff")
        for name in names:
            request = load_request(self.work(name))
            if request is None or request["status"] != "pending":
                raise SingleSessionError(f"{name}: main session yielded without a pending confirmation request")

    def _confirm(self, names: list[str], states: dict[str, MainState]) -> None:
        requests = {name: load_request(self.work(name)) for name in names}
        dispatch = [name for name in names if (requests[name] or {}).get("status") in ("pending", "confirming")]
        if dispatch:
            self._dispatch(dispatch, states)
        # Rejected handoffs resume their main session; the rest are decided now.
        completed = [name for name in names if (load_request(self.work(name)) or {}).get("status") == "completed"]
        self._decide(completed, states)

    # ── confirmation dispatch ──
    def _require_sany(self) -> None:
        """Handoffs are checked with SANY; without it, stop instead of resuming an agent that cannot fix it."""
        try:
            output_contract.sany_tools()
        except output_contract.SanyUnavailable as exc:
            raise self._sany_error(exc) from exc

    def _sany_error(self, exc: Exception) -> SingleSessionError:
        return SingleSessionError(
            f"cannot check the confirmation handoff: {exc}. Make SANY available, then rerun with "
            f"--run-id={self.p.run_id} to check the same handoff again (no agent work is lost)"
        )

    def _handoff_error(self, name: str, state: MainState) -> str | None:
        """Check the confirmation prerequisites and the session's required outputs at the handoff."""
        p = self.p
        work = self.work(name)
        opts: dict[str, str | bool] = {"repair_round": str(state.repair_round)} if state.repair_round else {}
        ws = Workspace(p.targets, artifact=p.artifact, run_dir=p.run_dir, opts=opts)
        strict = output_contract.strict()
        buffer = io.StringIO()
        with contextlib.redirect_stdout(buffer):
            accepted = BugConfirmationPhase().check(ws, [name])
            try:
                problems = output_contract.handoff_problems(work, strict=strict)
            except output_contract.SanyUnavailable as exc:
                raise self._sany_error(exc) from exc
            scope = "every phase output (SPECULAR_STRICT_OUTPUTS)" if strict else "required outputs"
            if problems:
                print(f"  {name:<20}{scope} INVALID ({len(problems)} problem(s))")
            else:
                print(f"  {name:<20}{scope} OK")
            gate = stop_gate._accept_main(PHASE_KEY, str(work))
        report = buffer.getvalue()
        print()
        print("Checking handoff to bug_confirmation...")
        sys.stdout.write(report)
        for problem in problems:
            print(f"    - {problem.splitlines()[0]}")
        limits = output_contract.handoff_limits(work)
        for limit in limits:
            print(f"  WARN  {name}: {limit}")
        if gate != 0:
            print("Acceptance gate:")
            print(f"  FAILED  {name}: see the message above")
        if not accepted:
            return "Confirmation prerequisites are missing:\n" + report.rstrip()
        if problems:
            return output_contract.rejection(problems, strict=strict)
        if gate != 0:
            # Confirmation must never run beside a stray job of the main session
            # (e.g. after the stop-gate fuse opened or on an adapter without hooks).
            return (
                "The completion audit failed. Wait for every background job you started, harvest its results, "
                "and update the deliverables before requesting confirmation again:\n" + report.rstrip()
            )
        stopped = (load_request(work) or {}).get("live_jobs")
        if isinstance(stopped, list) and stopped:
            return (
                "Background job(s) were still running when this session handed off: "
                + ", ".join(map(str, stopped))
                + ". Jobs started inside the session stop with it. Restart any job whose results you need, "
                "wait for it in the foreground, harvest its results, then request confirmation again."
            )
        request = load_request(work)
        if request is not None:
            # Bound to this handoff; the next handoff writes a new request.
            request["validation_limits"] = limits
            save_request(work, request)
        return None

    def _publish_validation_limits(self) -> None:
        """Carry each target's accepted-handoff limits (e.g. no traces) into its summary."""
        for name in self.names:
            request = load_request(self.work(name)) or {}
            limits = request.get("validation_limits")
            if isinstance(limits, list):
                self.p.add_resource_validation_limits(name, [limit for limit in limits if isinstance(limit, str)])

    def _reject(self, name: str, reason: str) -> None:
        work = self.work(name)
        request = load_request(work)
        assert request is not None
        request.update({"status": "rejected", "reason": reason})
        save_request(work, request)
        state = self._load(name)
        state.stage = "main"
        state.rejection = reason
        self._save(name, state, "rejected")
        _log(f"ERROR: {name}: confirmation request not accepted: {reason.splitlines()[0]}")

    def _may_auto_resume(self, name: str) -> bool:
        """Whether a rejected handoff may resume its main session within this run."""
        blocked = stop_gate._blocked_file(self.work(name))
        if blocked is not None:
            # As in the phased pipeline, a declared failure is terminal: fail once, never loop.
            _log(f"ERROR: {name}: the main session declared that it cannot finish ({blocked})")
            return False
        if self._load(name).auto_resumes >= AUTO_RESUMES:
            _log(f"ERROR: {name}: the handoff was still not accepted after {AUTO_RESUMES} automatic resumes")
            return False
        return True

    def _reset_auto_resumes(self, name: str) -> None:
        state = self._load(name)
        if state.auto_resumes:
            state.auto_resumes = 0
            self._save(name, state, "accepted")

    def _accept_repair(self, name: str, state: MainState) -> str | None:
        """Commit a repair-round handoff with the phased snapshot/commit proofs."""
        from specular.pipelinelib import rr_status

        p = self.p
        repair_round = state.repair_round
        loaded = p.load_open_repair_snapshot(name)
        commit = p.load_repair_phase3_commit(name)
        if commit is None:
            if loaded is None:
                raise SingleSessionError(f"{name}: repair round {repair_round} has no durable repair snapshot")
            snapshot, snapshot_round, _token = loaded
            if snapshot_round != repair_round:
                raise SingleSessionError(
                    f"{name}: repair snapshot is for round {snapshot_round}, not round {repair_round}"
                )
            unfinished = [path for path in snapshot if rr_status(path) != "CONSUMED"]
            if unfinished:
                detail = ", ".join(f"{path.stem}={rr_status(path) or '<missing>'}" for path in unfinished)
                return f"Repair requests handed to this session were not consumed: {detail}."
            if p.skip_confirmation:
                # No scoped confirmation will consume a commit proof; publish none.
                p.clear_repair_phase3_snapshot(name)
                self._finish_reservation(name)
                return None
            try:
                p.publish_repair_phase3_commit(repair_round, [name])
            except RuntimeError as exc:
                return str(exc)
            commit = p.load_repair_phase3_commit(name)
            assert commit is not None
        elif int(commit["repair_round"]) != repair_round:
            raise SingleSessionError(f"{name}: committed repair result is for another round")
        if loaded is not None:
            p.clear_repair_phase3_snapshot(name)
        self._finish_reservation(name)
        work = self.work(name)
        request = load_request(work)
        assert request is not None
        request.update(
            {
                "status": "confirming",
                "kind": "scoped",
                "repair_round": repair_round,
                "commit_token": commit["commit_token"],
                "violation_ids": list(commit["violation_ids"]),
            }
        )
        save_request(work, request)
        return None

    def _finish_reservation(self, name: str) -> None:
        p = self.p
        round_, pending = p.load_repair_loop_state()
        if name in pending:
            pending.remove(name)
            p.save_repair_loop_state(round_, pending)

    def _dispatch(self, names: list[str], states: dict[str, MainState]) -> None:
        p = self.p
        full: list[str] = []
        scoped: list[str] = []
        rejected: list[str] = []
        if any((load_request(self.work(name)) or {}).get("status") == "pending" for name in names):
            self._require_sany()  # before any handoff of this batch is accepted
        for name in names:
            request = load_request(self.work(name))
            assert request is not None
            if request["status"] == "confirming":
                (scoped if request.get("kind") == "scoped" else full).append(name)
                continue
            reason = self._handoff_error(name, states[name])
            if reason is None and states[name].repair_round:
                reason = self._accept_repair(name, states[name])
                if reason is None:
                    scoped.append(name)
            elif reason is None:
                full.append(name)
            if reason is not None:
                self._reject(name, reason)
                rejected.append(name)
            else:
                self._reset_auto_resumes(name)
        if any([not self._may_auto_resume(name) for name in rejected]):
            _log(
                "ERROR: the main session will resume with the reported problem; "
                "rerun with --run-id to continue (accepted handoffs stay queued)"
            )
            raise SystemExit(1)
        for name in rejected:
            state = self._load(name)
            state.auto_resumes += 1
            self._save(name, state, "auto-resume")
            _log(f"{name}: resuming the main session with the reported problem ({state.auto_resumes}/{AUTO_RESUMES})")
        if p.skip_confirmation:
            for name in full + scoped:
                self._complete_request(name, skipped=True)
            _log("Skipping Phase 4a (--skip-confirmation)")
            return
        if full:
            self._dispatch_full(full)
        for name in scoped:
            self._dispatch_scoped(name)
        if scoped:
            for repair_round in sorted({states[name].repair_round for name in scoped}):
                p.snapshot_confirmed_bugs(repair_round)
        p.regenerate_ledger()

    def _dispatch_full(self, names: list[str]) -> None:
        p = self.p
        fresh = [name for name in names if (load_request(self.work(name)) or {}).get("status") == "pending"]
        if fresh:
            # As after a phased Phase 3: never reuse an earlier generation's cache.
            p.advance_confirmation_generation(0, fresh)
            for name in fresh:
                request = load_request(self.work(name))
                assert request is not None
                request.update({"status": "confirming", "kind": "full", "repair_round": 0})
                save_request(self.work(name), request)
        p.prepare_persistent_findings(names)
        with p.resource_phase("phase4a", names), _confirmation_environment():
            p.wait_for_phase_quota("confirm")
            p.run_phase4_confirmation_for(names)
        for name in names:
            self._complete_request(name)

    def _dispatch_scoped(self, name: str) -> None:
        p = self.p
        work = self.work(name)
        request = load_request(work)
        assert request is not None
        token = request.get("commit_token")
        if not isinstance(token, str) or re.fullmatch(r"[0-9a-f]{32}", token) is None:
            raise SingleSessionError(f"{name}: scoped confirmation request has no valid commit token")
        commit = p.load_repair_phase3_commit(name)
        if commit is not None:
            if commit["commit_token"] != token:
                raise SingleSessionError(f"{name}: committed repair result does not match its confirmation request")
            with p.resource_phase("phase4a", [name]), _confirmation_environment():
                p.process_pending_repair_results({name})
        # A missing commit proof with a matching dispatch record means the
        # scoped pass already succeeded before an interruption.
        self._complete_request(name)

    def _complete_request(self, name: str, *, skipped: bool = False) -> None:
        work = self.work(name)
        request = load_request(work)
        assert request is not None
        if request["status"] == "completed":
            return
        request["status"] = "completed"
        request.setdefault("repair_round", 0)
        if skipped:
            request["skipped"] = True
        save_request(work, request)

    # ── decisions after a completed batch ──
    def _decide(self, names: list[str], states: dict[str, MainState]) -> None:
        p = self.p
        needing: list[str] = []
        for name in names:
            request = load_request(self.work(name))
            if request is None or request["status"] != "completed":
                raise SingleSessionError(f"{name}: confirmation did not complete")
            if p.skip_confirmation or p.skip_repair_loop or not self._open_requests(name):
                continue
            needing.append(name)
        if p.skip_repair_loop and not p.skip_confirmation and any(self._open_requests(name) for name in names):
            _log("Skipping repair loop (--skip-repair-loop)")
        reserved = self._reserve_repair_round(needing) if needing else []
        for name in names:
            # Targets the reserved round did not take wait, still in "confirm", for the next round.
            if reserved is None or name not in needing:
                state = self._load(name)
                state.stage = "closed"
                state.rejection = None
                self._save(name, state, "closed")
                self._close_conversation(name)

    def _unfinished_reservations(self, states: dict[str, MainState]) -> list[str]:
        """Targets reserved for the current round whose hand-over to the main session was interrupted."""
        p = self.p
        if p.skip_confirmation or p.skip_repair_loop:
            return []
        _round, pending = p.load_repair_loop_state()
        return [
            name
            for name in self.names
            if name in pending
            and states[name].stage == "confirm"
            and (load_request(self.work(name)) or {}).get("status") == "completed"
            and self._open_requests(name)
        ]

    def _reserve_repair_round(self, needing: list[str]) -> list[str] | None:
        """Reserve one global round (once) and hand the OPEN requests to the main sessions.

        Returns the targets handed a round, or None when the round cap deferred
        every OPEN request. A target joins each round at most once: while the
        current round still has reserved targets, only those are handed over
        and the other targets wait for the next round.
        """
        p = self.p
        cap = int(p.max_repair_rounds)
        round_, pending = p.load_repair_loop_state()
        current = sorted(set(pending) & set(needing))
        if current:
            needing = current
        else:
            self._repair_loop_banner()
            if cap != 0 and round_ >= cap:
                deferred = p.move_open_requests_to_deferred()
                p.regenerate_ledger()
                _log(f"Repair loop reached its {cap}-round cap; deferred {deferred} still-OPEN request(s).")
                return None
            round_ += 1
            p.save_repair_loop_state(round_, sorted(set(pending) | set(needing)))
        for name in needing:
            existing = p.load_open_repair_snapshot(name)
            if existing is None:
                p.persist_open_repair_snapshot(name, p.snapshot_open_repair_requests(name), round_)
            elif existing[1] != round_:
                raise SingleSessionError(f"{name}: an unfinished repair snapshot belongs to round {existing[1]}")
            state = self._load(name)
            state.stage = "main"
            state.repair_round = round_
            state.rejection = None
            self._save(name, state, f"repair-round-{round_}")
            _log(f"{name}: resuming the main session for repair round {round_}")
        p.regenerate_ledger()
        return needing
__SPECULAR_FILE_END__
cat > 'src/specular/skill_install.py' <<'__SPECULAR_FILE_END__'
"""Install Specular skills alongside an agent's existing skills."""

from __future__ import annotations

import argparse
import json
import re
import sys
from dataclasses import dataclass
from pathlib import Path


@dataclass(frozen=True)
class SkillSource:
    """A skill's registered name and source directory."""

    name: str
    path: Path


@dataclass(frozen=True)
class InstallResult:
    """Summary of one skills-directory installation."""

    linked: tuple[str, ...]
    existing: tuple[str, ...]
    conflicts: tuple[Path, ...]
    migrated_legacy_root: bool = False
    migrated_links: tuple[tuple[Path, Path], ...] = ()
    updated_links: tuple[Path, ...] = ()

    @property
    def complete(self) -> bool:
        return not self.conflicts


@dataclass(frozen=True)
class ShadowCleanupPlan:
    """Safe removals needed to keep a local install from being shadowed."""

    root: Path
    removals: tuple[Path, ...]
    conflicts: tuple[Path, ...]

    @property
    def complete(self) -> bool:
        return not self.conflicts


def _same_path(path: Path, expected: Path) -> bool:
    """Whether *path* resolves to *expected*, without requiring either path."""

    try:
        return path.resolve(strict=False) == expected.resolve(strict=False)
    except (OSError, RuntimeError):
        return False


def _same_directory_entry(path: Path, expected: Path) -> bool:
    """Whether two paths name the same entry without following the final symlink."""

    try:
        return path.parent.resolve(strict=False) / path.name == expected.parent.resolve(strict=False) / expected.name
    except (OSError, RuntimeError):
        return False


def _symlink_targets_entry(path: Path, expected: Path) -> bool:
    """Whether *path* is a symlink whose immediate target names *expected*."""

    if not path.is_symlink():
        return False
    try:
        target = path.readlink()
        if not target.is_absolute():
            target = path.parent / target
        return _same_directory_entry(target, expected)
    except (OSError, RuntimeError):
        return False


def _same_root_alias(path: Path, expected: Path) -> bool:
    """Whether roots are the same entry or one directly aliases the other."""

    return (
        _same_directory_entry(path, expected)
        or _symlink_targets_entry(path, expected)
        or _symlink_targets_entry(expected, path)
    )


_SKILL_NAME = re.compile(r"[a-z0-9]+(?:-[a-z0-9]+)*")
_KNOWN_LEGACY_SKILL_NAMES = {"tla-verification-workflow"}
_HISTORICAL_CORE_SKILL_NAMES = {
    "bug-confirmation",
    "bug-recording",
    "code-analysis",
    "harness-generation",
    "spec-generation",
    "tla-checking-workflow",
    "tla-trace-workflow",
    "tla-verification-workflow",
    "validation-workflow",
}


def _yaml_name_scalar(value: str, skill_file: Path) -> str:
    """Parse the small YAML scalar subset allowed by skill names."""

    value = value.lstrip()
    if not value:
        raise ValueError(f"empty skill name in: {skill_file}")

    if value.startswith('"'):
        try:
            name, end = json.JSONDecoder().raw_decode(value)
        except (json.JSONDecodeError, TypeError) as exc:
            raise ValueError(f"invalid quoted skill name in: {skill_file}") from exc
        if not isinstance(name, str):
            raise ValueError(f"invalid skill name {name!r} in: {skill_file}")
        remainder = value[end:]
    elif value.startswith("'"):
        characters: list[str] = []
        position = 1
        while position < len(value):
            if value[position] != "'":
                characters.append(value[position])
                position += 1
                continue
            if position + 1 < len(value) and value[position + 1] == "'":
                characters.append("'")
                position += 2
                continue
            position += 1
            break
        else:
            raise ValueError(f"invalid quoted skill name in: {skill_file}")
        name = "".join(characters)
        remainder = value[position:]
    else:
        comment = re.search(r"\s+#", value)
        if comment:
            name = value[: comment.start()].rstrip()
            remainder = value[comment.start() :]
        else:
            name = value.rstrip()
            remainder = ""

    if remainder.strip() and re.fullmatch(r"\s+#.*", remainder) is None:
        raise ValueError(f"invalid trailing content in skill name in: {skill_file}")
    if not _SKILL_NAME.fullmatch(name):
        raise ValueError(f"invalid skill name {name!r} in: {skill_file}")
    return name


def _registered_name(skill_file: Path) -> str:
    lines = skill_file.read_text().splitlines()
    if not lines or lines[0].strip() != "---":
        raise ValueError(f"SKILL.md is missing YAML frontmatter: {skill_file}")
    names: list[str] = []
    closed = False
    for line in lines[1:]:
        if line.strip() == "---":
            closed = True
            break
        if not line or line[0].isspace():
            continue
        key, separator, value = line.partition(":")
        if separator and key.strip() == "name":
            names.append(_yaml_name_scalar(value, skill_file))
    if not closed:
        raise ValueError(f"SKILL.md has unclosed YAML frontmatter: {skill_file}")
    if not names:
        raise ValueError(f"SKILL.md frontmatter has no top-level name: {skill_file}")
    if len(names) != 1:
        raise ValueError(f"SKILL.md frontmatter has duplicate top-level name keys: {skill_file}")
    return names[0]


def discover_skills(source: Path) -> list[SkillSource]:
    """Return installable skill directories in deterministic order."""

    source = source.resolve()
    if not source.is_dir():
        raise ValueError(f"skills source is not a directory: {source}")
    skills = [
        SkillSource(_registered_name(entry / "SKILL.md"), entry)
        for entry in source.iterdir()
        if entry.is_dir() and (entry / "SKILL.md").is_file()
    ]
    skills.sort(key=lambda skill: skill.name)
    if not skills:
        raise ValueError(f"no skill directories containing SKILL.md found under: {source}")
    names = [skill.name for skill in skills]
    duplicates = sorted(name for name in set(names) if names.count(name) > 1)
    if duplicates:
        raise ValueError(f"duplicate registered skill name(s): {', '.join(duplicates)}")
    return skills


def _installed_skills(target: Path) -> tuple[dict[str, list[Path]], list[Path]]:
    installed: dict[str, list[Path]] = {}
    invalid: list[Path] = []
    for entry in sorted(target.iterdir(), key=lambda path: path.name):
        skill_file = entry / "SKILL.md"
        if not entry.is_dir() or not skill_file.is_file():
            continue
        try:
            name = _registered_name(skill_file)
        except (OSError, ValueError):
            invalid.append(entry)
            continue
        installed.setdefault(name, []).append(entry)
    return installed, invalid


def _duplicate_skill_paths(
    installed: dict[str, list[Path]],
    relevant_names: set[str] | None = None,
) -> list[Path]:
    return [
        entry
        for name, entries in installed.items()
        if len(entries) > 1 and (relevant_names is None or name in relevant_names)
        for entry in entries
    ]


def _is_specular_skills_root(path: Path) -> bool:
    """Conservatively identify a live ``skills`` directory in a Specular checkout."""

    try:
        resolved = path.resolve(strict=True)
    except (OSError, RuntimeError):
        return False
    if resolved.name != "skills":
        return False

    modern_root = resolved.parent
    try:
        project = (modern_root / "pyproject.toml").read_text()
        modern_setup = (modern_root / "scripts" / "infra" / "setup.sh").read_text()
    except OSError:
        project = ""
        modern_setup = ""
    project_section = re.search(r"(?ms)^\[project\]\s*$\n(.*?)(?=^\[|\Z)", project)
    modern_layout = (
        project_section is not None
        # Accept the current (specular) and pre-rename (specula) project identity.
        and re.search(r"""(?m)^\s*name\s*=\s*["']specular?["']\s*$""", project_section.group(1)) is not None
        and 'SKILLS_SOURCE="$PROJECT_ROOT/skills"' in modern_setup
        and any((modern_root / "src" / package / "__init__.py").is_file() for package in ("specular", "specula"))
    )
    if modern_layout:
        return True

    try:
        installed, _invalid = _installed_skills(resolved)
    except OSError:
        return False
    core_names = set(installed) & _HISTORICAL_CORE_SKILL_NAMES
    if len(core_names) < 3:
        return False

    legacy_candidates = [(resolved.parent, "skills")]
    if resolved.parent.name == "src":
        legacy_candidates.append((resolved.parent.parent, "src/skills"))
    for project_root, source_suffix in legacy_candidates:
        try:
            readme_lines = (project_root / "README.md").read_text().splitlines()
            setup = (project_root / "scripts" / "infra" / "setup.sh").read_text()
        except OSError:
            continue
        has_legacy_identity = bool(readme_lines) and readme_lines[0].startswith(("# Specular:", "# Specula:"))
        has_legacy_installer = f'SKILLS_SOURCE="$PROJECT_ROOT/{source_suffix}"' in setup and (
            "setup_skills_symlink" in setup
            or "setup_skills_root_symlink" in setup
            or re.search(r"(?m)^\s*ln\s+-s\b", setup) is not None
        )
        if has_legacy_identity and has_legacy_installer:
            return True
    return False


def _owned_legacy_root(source: Path, root: Path) -> bool:
    resolved_source = source.resolve(strict=False)
    historical_source = resolved_source.parent / "src" / "skills" if resolved_source.name == "skills" else None
    return root.is_symlink() and (
        _same_path(root, resolved_source)
        or (historical_source is not None and _same_path(root, historical_source))
        or _is_specular_skills_root(root)
    )


def _legacy_inventory_conflicts(source: Path, root: Path) -> tuple[Path, ...]:
    """Return entries that make removal of an owned whole-root link unsafe."""

    if not root.exists():
        return ()
    skills = discover_skills(source)
    installed, invalid = _installed_skills(root)
    conflicts = [*invalid, *_duplicate_skill_paths(installed)]
    allowed_names = {skill.name for skill in skills} | _KNOWN_LEGACY_SKILL_NAMES
    for name, entries in installed.items():
        if name not in allowed_names:
            conflicts.extend(entries)
    return tuple(dict.fromkeys(conflicts))


def remove_legacy_root(source: Path, legacy_root: Path) -> bool:
    """Remove an old whole-directory link only when Specular owns it."""

    if _owned_legacy_root(source, legacy_root) and not _legacy_inventory_conflicts(source, legacy_root):
        legacy_root.unlink()
        return True
    return False


def _owned_skill_link(path: Path, skill: SkillSource) -> bool:
    if not path.is_symlink():
        return False
    if _same_path(path, skill.path):
        return True
    try:
        resolved = path.resolve(strict=True)
        return _is_specular_skills_root(resolved.parent) and _registered_name(resolved / "SKILL.md") == skill.name
    except (OSError, RuntimeError, ValueError):
        return False


def plan_shadow_cleanup(source: Path, root: Path) -> ShadowCleanupPlan:
    """Plan removal of Specular skills that would shadow a local install.

    User-managed skills are never removed. An unreadable or ambiguous entry
    that could share a Specular name is reported as a conflict instead.
    """

    source = source.resolve()
    skills = {skill.name: skill for skill in discover_skills(source)}
    if not root.exists() and not root.is_symlink():
        return ShadowCleanupPlan(root, (), ())
    if _owned_legacy_root(source, root):
        conflicts = _legacy_inventory_conflicts(source, root)
        if conflicts:
            return ShadowCleanupPlan(root, (), conflicts)
        return ShadowCleanupPlan(root, (root,), ())
    if root.is_symlink() and not root.is_dir():
        return ShadowCleanupPlan(root, (), (root,))
    if not root.is_dir():
        return ShadowCleanupPlan(root, (), ())

    installed, invalid = _installed_skills(root)
    removals: list[Path] = []
    conflicts_list = [*invalid, *_duplicate_skill_paths(installed, set(skills))]
    for name, skill in skills.items():
        for entry in installed.get(name, []):
            if _owned_skill_link(entry, skill):
                removals.append(entry)
            else:
                conflicts_list.append(entry)
    if conflicts_list:
        removals = []
    return ShadowCleanupPlan(root, tuple(removals), tuple(dict.fromkeys(conflicts_list)))


def plan_legacy_cleanup(source: Path, root: Path) -> ShadowCleanupPlan:
    """Plan safe cleanup of an obsolete whole-root installation location."""

    if not root.exists() and not root.is_symlink():
        return ShadowCleanupPlan(root, (), ())
    if _owned_legacy_root(source, root):
        conflicts = _legacy_inventory_conflicts(source, root)
        if conflicts:
            return ShadowCleanupPlan(root, (), conflicts)
        return ShadowCleanupPlan(root, (root,), ())
    if root.is_symlink() and not root.exists():
        return ShadowCleanupPlan(root, (), (root,))
    return ShadowCleanupPlan(root, (), ())


def apply_shadow_cleanup(plan: ShadowCleanupPlan) -> None:
    """Apply a conflict-free shadow cleanup plan."""

    if not plan.complete:
        raise ValueError(f"shadow cleanup has unresolved conflicts under: {plan.root}")
    for path in plan.removals:
        path.unlink()


def install_skills(source: Path, target: Path) -> InstallResult:
    """Merge per-skill links into *target* without replacing user content.

    A legacy whole-directory link created by earlier Specular setup versions is
    migrated when it points at any identifiable live Specular checkout. A
    user-managed root symlink to a directory is merged through without replacing
    the link. Broken roots and per-skill collisions are preserved and reported
    as incomplete. Installation is preflighted before writing any skill link.
    """

    source = source.resolve()
    skills = discover_skills(source)
    migrated = False
    external_root = False

    if target.is_symlink():
        if _owned_legacy_root(source, target):
            unsafe_entries = _legacy_inventory_conflicts(source, target)
            if unsafe_entries:
                return InstallResult((), (), unsafe_entries)
            migrated = True
        elif not target.is_dir():
            return InstallResult((), (), (target,))
        else:
            external_root = True
    elif target.exists():
        if not target.is_dir():
            return InstallResult((), (), (target,))
    else:
        target.mkdir(parents=True)

    linked: list[str] = []
    existing: list[str] = []
    migrating_names: list[str] = []
    conflicts: list[Path] = []
    migrated_links: list[tuple[Path, Path]] = []
    migration_plans: list[tuple[SkillSource, Path, Path]] = []
    update_plans: list[tuple[SkillSource, Path]] = []
    root_exists = target.exists() and not migrated
    installed: dict[str, list[Path]] = {}
    if root_exists:
        installed, invalid = _installed_skills(target)
        ambiguous = [*invalid, *_duplicate_skill_paths(installed, {skill.name for skill in skills})]
        if ambiguous:
            return InstallResult((), (), tuple(dict.fromkeys(ambiguous)))
    for skill in skills:
        if not root_exists:
            linked.append(skill.name)
            continue
        destination = target / skill.name
        registered = installed.get(skill.name, [])
        if registered:
            current = registered[0]
            if not _owned_skill_link(current, skill):
                conflicts.append(current)
                continue
            if current == destination:
                if _same_path(current, skill.path):
                    existing.append(skill.name)
                else:
                    migrating_names.append(skill.name)
                    update_plans.append((skill, current))
                continue
            if current.is_symlink() and not destination.exists() and not destination.is_symlink():
                migrating_names.append(skill.name)
                migrated_links.append((current, destination))
                migration_plans.append((skill, current, destination))
            elif current.is_symlink() and (destination.exists() or destination.is_symlink()):
                conflicts.append(destination)
            else:
                conflicts.append(current)
            continue
        if destination.is_symlink():
            if _same_path(destination, skill.path):
                existing.append(skill.name)
            else:
                conflicts.append(destination)
            continue
        if destination.exists():
            conflicts.append(destination)
            continue
        linked.append(skill.name)

    if conflicts and external_root:
        return InstallResult((), tuple(existing), tuple(dict.fromkeys(conflicts)))

    if migrated:
        target.unlink()
        target.mkdir(parents=True)
    elif not target.exists():
        target.mkdir(parents=True)
    for skill, current, destination in migration_plans:
        destination.symlink_to(skill.path, target_is_directory=True)
        current.unlink()
    for skill, current in update_plans:
        current.unlink()
        current.symlink_to(skill.path, target_is_directory=True)
    for name in linked:
        skill = next(skill for skill in skills if skill.name == name)
        (target / name).symlink_to(skill.path, target_is_directory=True)
    existing = sorted([*existing, *migrating_names])

    return InstallResult(
        tuple(linked),
        tuple(existing),
        tuple(conflicts),
        migrated_legacy_root=migrated,
        migrated_links=tuple(migrated_links),
        updated_links=tuple(path for _skill, path in update_plans),
    )


def _parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", required=True, type=Path)
    parser.add_argument("--target", required=True, type=Path)
    parser.add_argument("--legacy-root", action="append", default=[], type=Path)
    parser.add_argument("--shadow-root", action="append", default=[], type=Path)
    return parser


def main(argv: list[str] | None = None) -> int:
    args = _parser().parse_args(argv)
    try:
        shadow_plans = [
            ShadowCleanupPlan(root, (), ())
            if _same_root_alias(args.target, root)
            else plan_shadow_cleanup(args.source, root)
            for root in args.shadow_root
        ]
        legacy_plans = [plan_legacy_cleanup(args.source, root) for root in args.legacy_root]
        target_is_owned_root = _owned_legacy_root(args.source, args.target)
        alias_conflicts = [
            plan.root
            for plan in shadow_plans
            if not _same_root_alias(args.target, plan.root)
            and _same_path(args.target, plan.root)
            and not target_is_owned_root
        ]
        cleanup_conflicts = list(
            dict.fromkeys(
                [
                    *alias_conflicts,
                    *(path for plan in [*shadow_plans, *legacy_plans] for path in plan.conflicts),
                ]
            )
        )
        if cleanup_conflicts:
            for path in cleanup_conflicts:
                print(f"CONFLICT: preserving unsafe skill path: {path}", file=sys.stderr)
            print(
                "ERROR: Specular skill installation incomplete; "
                f"resolve {len(cleanup_conflicts)} cleanup conflict(s) and rerun setup.",
                file=sys.stderr,
            )
            return 1
        result = install_skills(args.source, args.target)
    except (OSError, ValueError) as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        return 1

    if result.migrated_legacy_root:
        print(f"Migrated legacy Specular skills symlink: {args.target}")
    for previous, current in result.migrated_links:
        print(f"Migrated Specular skill link: {previous} -> {current}")
    for path in result.updated_links:
        print(f"Updated Specular skill link: {path}")
    for name in result.linked:
        print(f"Linked Specular skill: {args.target / name}")
    for name in result.existing:
        print(f"Specular skill already configured: {args.target / name}")
    for path in result.conflicts:
        print(f"CONFLICT: preserving existing path: {path}", file=sys.stderr)

    if not result.complete:
        print(
            f"ERROR: Specular skill installation incomplete; resolve {len(result.conflicts)} conflict(s) and rerun setup.",
            file=sys.stderr,
        )
        return 1
    try:
        for plan in shadow_plans:
            apply_shadow_cleanup(plan)
            for path in plan.removals:
                print(f"Removed shadowing Specular skill path: {path}")
        for plan in legacy_plans:
            apply_shadow_cleanup(plan)
            for path in plan.removals:
                print(f"Removed legacy Specular skills symlink: {path}")
    except (OSError, ValueError) as exc:
        print(f"ERROR: could not remove shadowing Specular skill: {exc}", file=sys.stderr)
        return 1
    for legacy_root, plan in zip(args.legacy_root, legacy_plans, strict=True):
        if not plan.removals and (legacy_root.exists() or legacy_root.is_symlink()):
            print(f"Preserving unrelated legacy path: {legacy_root}")
    print(f"Specular skills installed: {len(result.linked) + len(result.existing)} in {args.target}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
__SPECULAR_FILE_END__
cat > 'src/specular/skill_refs.py' <<'__SPECULAR_FILE_END__'
"""Stable Specular skill identifiers used in agent prompts."""

from __future__ import annotations

import functools
import json
import os
import re
import secrets
import shutil
import subprocess
import sys
from pathlib import Path

from specular.skill_install import discover_skills

CODEX_PLUGIN_NAME = "specular-codex"
SPECULAR_ROOT = Path(__file__).resolve().parents[2]
SKILLS_ROOT = SPECULAR_ROOT / "skills"
LOCAL_SKILL_ADAPTERS = {"opencode", "pi", "agy", "cursor-cli"}
_SKILL_NAME = re.compile(r"[a-z0-9]+(?:-[a-z0-9]+)*")
_SKILL_REF_PREFIX = f"<!-- specular-skill:{secrets.token_hex(16)}:"
_SKILL_REF = re.compile(rf"{re.escape(_SKILL_REF_PREFIX)}([a-z0-9]+(?:-[a-z0-9]+)*) -->")


def prompt_skill_ids(name: str) -> str:
    """Return a portable skill reference for adapter-boundary materialization."""
    if _SKILL_NAME.fullmatch(name) is None:
        raise ValueError(f"invalid skill name: {name!r}")
    return f"**{name}**{_SKILL_REF_PREFIX}{name} -->"


def stable_skill_refs(prompt: str) -> str:
    """Return ``prompt`` with skill references in a form every process shares.

    Each Specular process uses its own reference marker, so compare prompts
    across invocations (for example, on attach) in this form.
    """
    return _SKILL_REF.sub(lambda match: f"<!-- specular-skill:{match.group(1)} -->", prompt)


def _warn_codex_plugin_probe(action: str) -> None:
    print(
        f"WARNING: could not {action} enabled Codex plugins; using standalone Specular skill IDs.",
        file=sys.stderr,
    )


@functools.lru_cache(maxsize=8)
def _probe_codex_plugin(executable: str, home: str, codex_home: str, cwd: str) -> bool:
    """Probe one Codex installation/config tuple for the Specular plugin."""
    env = os.environ.copy()
    if home:
        env["HOME"] = home
    else:
        env.pop("HOME", None)
    if codex_home:
        env["CODEX_HOME"] = codex_home
    else:
        env.pop("CODEX_HOME", None)
    try:
        result = subprocess.run(
            [executable, "plugin", "list", "--json"],
            capture_output=True,
            text=True,
            timeout=5,
            check=False,
            env=env,
            cwd=cwd,
        )
    except (OSError, subprocess.TimeoutExpired):
        _warn_codex_plugin_probe("query")
        return False

    if result.returncode != 0:
        _warn_codex_plugin_probe("query")
        return False
    try:
        payload = json.loads(result.stdout)
    except json.JSONDecodeError:
        _warn_codex_plugin_probe("parse")
        return False

    if not isinstance(payload, dict):
        _warn_codex_plugin_probe("parse")
        return False
    installed = payload.get("installed", [])
    if not isinstance(installed, list):
        _warn_codex_plugin_probe("parse")
        return False
    return any(
        isinstance(plugin, dict)
        and plugin.get("name") == CODEX_PLUGIN_NAME
        and plugin.get("installed", True) is True
        and plugin.get("enabled", True) is True
        for plugin in installed
    )


def _codex_plugin_enabled() -> bool:
    """Whether the active Codex executable/config exposes Specular as a plugin."""
    executable = shutil.which("codex") or "codex"
    return _probe_codex_plugin(
        executable,
        os.environ.get("HOME", ""),
        os.environ.get("CODEX_HOME", ""),
        os.getcwd(),
    )


@functools.lru_cache(maxsize=1)
def _local_skill_files() -> dict[str, Path]:
    return {skill.name: skill.path / "SKILL.md" for skill in discover_skills(SKILLS_ROOT)}


def _local_skill_reference(name: str) -> str:
    try:
        path = _local_skill_files()[name]
    except (OSError, ValueError, KeyError) as exc:
        raise ValueError(f"unknown Specular skill reference: {name}") from exc
    return f" (read the local Specular skill file at `{path}`)"


def materialize_skill_refs(
    prompt: str,
    adapter: str | Path,
    *,
    codex_plugin_enabled: bool | None = None,
) -> str:
    """Resolve portable references to the single ID understood by an adapter."""
    if _SKILL_REF_PREFIX not in prompt:
        return prompt

    if Path(adapter).stem == "codex":
        plugin_enabled = _codex_plugin_enabled() if codex_plugin_enabled is None else codex_plugin_enabled
        prefix = f"{CODEX_PLUGIN_NAME}:" if plugin_enabled else ""
        resolved = _SKILL_REF.sub(lambda match: f" (${prefix}{match.group(1)})", prompt)
    elif Path(adapter).stem in LOCAL_SKILL_ADAPTERS:
        resolved = _SKILL_REF.sub(lambda match: _local_skill_reference(match.group(1)), prompt)
    else:
        resolved = _SKILL_REF.sub("", prompt)

    if _SKILL_REF_PREFIX in resolved:
        raise ValueError("unresolved Specular skill reference")
    return resolved
__SPECULAR_FILE_END__
cat > 'src/specular/snapshotlib.py' <<'__SPECULAR_FILE_END__'
"""Private source snapshots for ``specular run --keep-original``.

Copy the full working tree once and rebuild private Git metadata without
repository hooks or config.  New runs emit a reviewable source-change diff:
Git-visible paths are included, ignored build output is omitted, and trace and
binary payloads remain available in the private source without being inlined.
"""

from __future__ import annotations

import contextlib
import json
import os
import shutil
import stat
import subprocess
import tempfile
from collections.abc import Mapping, MutableMapping, Sequence
from dataclasses import dataclass
from pathlib import Path

SOURCE_MAP = "source-map.json"
SNAPSHOT_MODE_ENV = "SPECULAR_SOURCE_SNAPSHOT"
_SOURCE_MAP_VERSION = 4
_LEGACY_SOURCE_MAP_VERSION = 3
_BASELINE_REF = "refs/specular/baseline"
_PATHSPEC = (
    ".",
    ":(exclude).git",
    ":(exclude,glob).git/**",
    ":(exclude,glob)**/.git",
    ":(exclude,glob)**/.git/**",
)
_RAW_ATTRIBUTES = "* -filter -ident -text !eol !working-tree-encoding\ntraces/**/*.ndjson -diff\n"

# Repository-local variables reported by ``git rev-parse --local-env-vars``,
# plus the discovery/config selectors that can make a child Git process ignore
# its private cwd.  Keep authentication, identity, editor, and tracing variables
# intact for agents; those do not select another repository.
_GIT_REPOSITORY_ENV = frozenset(
    {
        "GIT_ALTERNATE_OBJECT_DIRECTORIES",
        "GIT_CEILING_DIRECTORIES",
        "GIT_COMMON_DIR",
        "GIT_DIR",
        "GIT_DISCOVERY_ACROSS_FILESYSTEM",
        "GIT_EXTERNAL_DIFF",
        "GIT_GRAFT_FILE",
        "GIT_IMPLICIT_WORK_TREE",
        "GIT_INDEX_FILE",
        "GIT_OBJECT_DIRECTORY",
        "GIT_PREFIX",
        "GIT_QUARANTINE_PATH",
        "GIT_SHALLOW_FILE",
        "GIT_WORK_TREE",
    }
)
_GIT_CONFIG_INJECTION_ENV = frozenset({"GIT_CONFIG", "GIT_CONFIG_COUNT", "GIT_CONFIG_PARAMETERS"})


class SnapshotError(RuntimeError):
    """A private source snapshot could not be created or compared."""


@dataclass(frozen=True)
class SourceSnapshot:
    original: Path
    source: Path
    baseline_git: Path
    baseline: str
    patch: Path
    is_git: bool
    reviewable_diff: bool


def sanitize_snapshot_git_environment(env: MutableMapping[str, str], *, ceiling: str | None = None) -> None:
    """Remove ambient selectors that can rebind Git outside a private source."""
    for key in tuple(env):
        if (
            key in _GIT_REPOSITORY_ENV
            or key in _GIT_CONFIG_INJECTION_ENV
            or key.startswith("GIT_CONFIG_KEY_")
            or key.startswith("GIT_CONFIG_VALUE_")
        ):
            env.pop(key, None)
    if ceiling is not None:
        env["GIT_CEILING_DIRECTORIES"] = ceiling


def clean_git_environment(extra: Mapping[str, str] | None = None) -> dict[str, str]:
    """Return a deterministic environment for Specular-owned local Git calls."""
    env = os.environ.copy()
    for key in list(env):
        if key.startswith("GIT_"):
            env.pop(key)
    env.update(
        {
            "GIT_CONFIG_NOSYSTEM": "1",
            "GIT_CONFIG_GLOBAL": os.devnull,
            "GIT_ATTR_NOSYSTEM": "1",
            "GIT_TERMINAL_PROMPT": "0",
            "GIT_AUTHOR_NAME": "Specular",
            "GIT_AUTHOR_EMAIL": "specular@localhost",
            "GIT_COMMITTER_NAME": "Specular",
            "GIT_COMMITTER_EMAIL": "specular@localhost",
        }
    )
    if extra:
        env.update(extra)
    return env


def _git_env(extra: Mapping[str, str] | None = None) -> dict[str, str]:
    return clean_git_environment(extra)


def _git(args: Sequence[str], *, cwd: Path | None = None, env: Mapping[str, str] | None = None) -> str:
    try:
        result = subprocess.run(
            ["git", *args],
            cwd=cwd,
            env=_git_env(env),
            check=True,
            capture_output=True,
            text=True,
        )
    except FileNotFoundError as exc:
        raise SnapshotError("Git is required for --keep-original") from exc
    except subprocess.CalledProcessError as exc:
        detail = (exc.stderr or exc.stdout or "Git command failed").strip()
        raise SnapshotError(f"git {' '.join(args[:3])} failed: {detail[:500]}") from exc
    return result.stdout.strip()


def _controller_env(control: Path, source: Path, index: Path) -> dict[str, str]:
    return {
        "GIT_DIR": str(control),
        "GIT_WORK_TREE": str(source),
        "GIT_INDEX_FILE": str(index),
    }


def _validate_source_tree(source: Path) -> None:
    """Reject entries that copytree cannot isolate safely or predictably."""
    root = source.resolve()
    pending = [root]
    while pending:
        directory = pending.pop()
        try:
            entries = list(os.scandir(directory))
        except OSError as exc:
            raise SnapshotError(f"cannot read source directory {directory}: {exc}") from exc
        for entry in entries:
            path = Path(entry.path)
            try:
                mode = entry.stat(follow_symlinks=False).st_mode
            except OSError as exc:
                raise SnapshotError(f"cannot inspect source path {path}: {exc}") from exc
            if entry.name == ".git":
                if path.parent != root or not stat.S_ISDIR(mode):
                    raise SnapshotError(
                        f"--keep-original does not support linked worktrees, submodules, or nested repositories: {path}"
                    )
                # Root Git metadata is rebuilt rather than copied.  Do not
                # inspect repository-owned hooks, config, or object links.
                continue
            if path.parent == root and entry.name == ".gitmodules":
                raise SnapshotError(f"--keep-original does not support submodules: {path}")
            if stat.S_ISLNK(mode):
                try:
                    raw_target = os.readlink(path)
                    target = path.resolve(strict=False)
                except (OSError, RuntimeError) as exc:
                    raise SnapshotError(f"cannot resolve source symlink {path}: {exc}") from exc
                if os.path.isabs(raw_target) or not target.is_relative_to(root):
                    raise SnapshotError(f"--keep-original does not copy symlinks outside the source tree: {path}")
            elif stat.S_ISDIR(mode):
                pending.append(path)
            elif not stat.S_ISREG(mode):
                raise SnapshotError(f"--keep-original does not support special source files: {path}")


def _copy_working_tree(original: Path, destination: Path, *, is_git: bool) -> None:
    """Copy source bytes while leaving root Git metadata to the clean clone."""

    def ignore(directory: str, _names: list[str]) -> set[str]:
        return {".git"} if is_git and Path(directory) == original else set()

    shutil.copytree(
        original,
        destination,
        symlinks=True,
        copy_function=shutil.copy2,
        ignore=ignore,
        dirs_exist_ok=destination.exists(),
    )
    _make_tree_owner_accessible(destination, skip_root_git=is_git)


def _make_tree_owner_accessible(root: Path, *, skip_root_git: bool = False) -> None:
    """Make a copied tree usable by its new owner without following symlinks."""
    pending = [root]
    while pending:
        path = pending.pop()
        mode = path.stat(follow_symlinks=False).st_mode
        if stat.S_ISDIR(mode):
            required = stat.S_IRUSR | stat.S_IWUSR | stat.S_IXUSR
        elif stat.S_ISREG(mode):
            required = stat.S_IRUSR | stat.S_IWUSR
            if stat.S_IMODE(mode) & 0o111:
                required |= stat.S_IXUSR
        else:
            continue
        os.chmod(path, stat.S_IMODE(mode) | required, follow_symlinks=False)
        if stat.S_ISDIR(mode):
            with os.scandir(path) as entries:
                pending.extend(
                    Path(entry.path)
                    for entry in entries
                    if not entry.is_symlink() and not (skip_root_git and path == root and entry.name == ".git")
                )


def _git_bool(repo: Path, key: str) -> bool:
    value = _git(["-C", str(repo), "config", "--type=bool", "--default=false", "--get", key])
    return value == "true"


def _git_refs(repo: Path, namespace: str) -> list[tuple[str, str, str | None]]:
    output = _git(["-C", str(repo), "for-each-ref", "--format=%(objectname) %(refname) %(symref)", namespace])
    refs: list[tuple[str, str, str | None]] = []
    for line in output.splitlines():
        fields = line.split()
        if len(fields) not in (2, 3):
            raise SnapshotError(f"cannot parse Git ref in {repo}: {line!r}")
        refs.append((fields[1], fields[0], fields[2] if len(fields) == 3 else None))
    return refs


def _restore_refs(original: Path, destination: Path, namespace: str, *, clear: bool = False) -> None:
    if clear:
        for ref_name, _object_name, _symbolic_target in _git_refs(destination, namespace):
            _git(["-C", str(destination), "update-ref", "--no-deref", "-d", ref_name])
    refs = _git_refs(original, namespace)
    for ref_name, object_name, symbolic_target in refs:
        if symbolic_target is None:
            _git(["-C", str(destination), "update-ref", "--no-deref", ref_name, object_name])
    for ref_name, _object_name, symbolic_target in refs:
        if symbolic_target is not None:
            _git(["-C", str(destination), "symbolic-ref", ref_name, symbolic_target])


def _restore_sparse_checkout(original: Path, destination: Path) -> None:
    if not _git_bool(original, "core.sparseCheckout"):
        return
    patterns = original / ".git" / "info" / "sparse-checkout"
    if patterns.is_symlink() or not patterns.is_file():
        raise SnapshotError(f"Git sparse-checkout patterns are unsafe: {original}")
    private_patterns = destination / ".git" / "info" / "sparse-checkout"
    private_patterns.parent.mkdir(exist_ok=True)
    shutil.copyfile(patterns, private_patterns)
    _git(["-C", str(destination), "config", "--local", "extensions.worktreeConfig", "true"])
    for key in ("core.sparseCheckout", "core.sparseCheckoutCone", "index.sparse"):
        value = "true" if _git_bool(original, key) else "false"
        _git(["-C", str(destination), "config", "--worktree", key, value])


def _create_private_git(original: Path, destination: Path) -> None:
    """Clone history without copying executable or externally linked metadata."""
    _git(
        [
            "clone",
            "--quiet",
            "--local",
            "--no-hardlinks",
            "--no-checkout",
            "--template=",
            "--",
            str(original),
            str(destination),
        ]
    )
    _restore_refs(original, destination, "refs/heads/")
    _restore_refs(original, destination, "refs/remotes/", clear=True)
    # A local clone records the source path as origin.  The private checkout
    # must not retain an active path back to the original repository.
    _git(["-C", str(destination), "config", "--local", "--remove-section", "remote.origin"])
    original_index = original / ".git" / "index"
    if original_index.exists() or original_index.is_symlink():
        if original_index.is_symlink() or not original_index.is_file():
            raise SnapshotError(f"Git index is unsafe: {original}")
        shutil.copyfile(original_index, destination / ".git" / "index")
        for shared_index in (original / ".git").glob("sharedindex.*"):
            if shared_index.is_symlink() or not shared_index.is_file():
                raise SnapshotError(f"Git shared index is unsafe: {original}")
            shutil.copyfile(shared_index, destination / ".git" / shared_index.name)
    else:
        # --no-checkout has no index.  Resetting avoids staged deletions and
        # also succeeds for an unborn repository.
        _git(["-C", str(destination), "reset", "--mixed", "--quiet"])
    _restore_sparse_checkout(original, destination)


def _git_nul_paths(args: Sequence[str], *, cwd: Path | None = None) -> list[str]:
    try:
        result = subprocess.run(
            ["git", *args],
            cwd=cwd,
            env=_git_env(),
            check=True,
            capture_output=True,
        )
    except FileNotFoundError as exc:
        raise SnapshotError("Git is required for --keep-original") from exc
    except subprocess.CalledProcessError as exc:
        detail = os.fsdecode(exc.stderr or exc.stdout or b"Git command failed").strip()
        raise SnapshotError(f"git {' '.join(args[:3])} failed: {detail[:500]}") from exc
    return [os.fsdecode(path) for path in result.stdout.split(b"\0") if path]


def _existing_tracked_paths(source: Path, *, is_git: bool) -> list[str]:
    if not is_git:
        return []
    existing: list[str] = []
    for relative in _git_nul_paths(["-C", str(source), "ls-files", "--cached", "-z"]):
        path = Path(relative)
        if path.is_absolute() or ".." in path.parts:
            raise SnapshotError(f"unsafe tracked path in private source: {relative!r}")
        candidate = source / path
        if candidate.is_file() or candidate.is_symlink():
            existing.append(relative)
    return existing


def _trace_paths(source: Path) -> list[str]:
    trace_dir = source / "traces"
    if trace_dir.is_symlink() or not trace_dir.is_dir():
        return []
    return [
        os.fspath(path.relative_to(source))
        for path in trace_dir.rglob("*.ndjson")
        if path.is_file() or path.is_symlink()
    ]


def _force_add_paths(paths: Sequence[str], *, cwd: Path, env: Mapping[str, str]) -> None:
    encoded = b"".join(os.fsencode(path) + b"\0" for path in dict.fromkeys(paths))
    if not encoded:
        return
    try:
        subprocess.run(
            [
                "git",
                "--literal-pathspecs",
                "add",
                "--all",
                "--force",
                "--pathspec-from-file=-",
                "--pathspec-file-nul",
            ],
            cwd=cwd,
            env=_git_env(env),
            check=True,
            input=encoded,
            capture_output=True,
        )
    except OSError as exc:
        raise SnapshotError(f"cannot stage protected source paths: {exc}") from exc
    except subprocess.CalledProcessError as exc:
        detail = os.fsdecode(exc.stderr or exc.stdout or b"Git command failed").strip()
        raise SnapshotError(f"cannot stage protected source paths: {detail[:500]}") from exc


def _stage_review_tree(source: Path, *, is_git: bool, env: Mapping[str, str]) -> None:
    _git(["add", "--all", "--", *_PATHSPEC], cwd=source, env=env)
    protected = [*_existing_tracked_paths(source, is_git=is_git), *_trace_paths(source)]
    _force_add_paths(protected, cwd=source, env=env)


def _create_baseline(control: Path, source: Path, index: Path, *, is_git: bool) -> str:
    _git(["init", "--quiet", "--bare", "--template=", str(control)])
    (control / "info").mkdir(exist_ok=True)
    (control / "info" / "attributes").write_text(_RAW_ATTRIBUTES)
    env = _controller_env(control, source, index)
    try:
        _git(["read-tree", "--empty"], cwd=source, env=env)
        _stage_review_tree(source, is_git=is_git, env=env)
        tree = _git(["write-tree"], cwd=source, env=env)
        baseline = _git(["commit-tree", tree, "-m", "Specular source baseline"], cwd=source, env=env)
        _git(["update-ref", _BASELINE_REF, baseline], cwd=source, env=env)
        return baseline
    finally:
        index.unlink(missing_ok=True)
        index.with_name(index.name + ".lock").unlink(missing_ok=True)


def _validate_private_git(source: Path, expected_git: bool) -> None:
    has_git = (source / ".git").is_dir()
    if has_git != expected_git:
        raise SnapshotError(f"private source Git type changed: {source}")
    if not has_git:
        return
    root = source.resolve()
    expected_git_dir = (root / ".git").resolve()
    repo_env = {"GIT_CEILING_DIRECTORIES": str(root.parent)}
    git_dir = Path(_git(["-C", str(root), "rev-parse", "--absolute-git-dir"], env=repo_env)).resolve()
    if git_dir != expected_git_dir:
        raise SnapshotError(f"private Git directory points outside the source: {source}")

    common_raw = Path(_git(["-C", str(root), "rev-parse", "--git-common-dir"], env=repo_env))
    common_dir = (root / common_raw).resolve() if not common_raw.is_absolute() else common_raw.resolve()
    if common_dir != expected_git_dir:
        raise SnapshotError(f"private Git common directory points outside the source: {source}")

    top = Path(_git(["-C", str(root), "rev-parse", "--show-toplevel"], env=repo_env)).resolve()
    if top != root:
        raise SnapshotError(f"private Git work tree points outside the source: {source}")

    for alternates_name in ("alternates", "http-alternates"):
        alternates = git_dir / "objects" / "info" / alternates_name
        if alternates.exists() or alternates.is_symlink():
            raise SnapshotError(f"--keep-original does not support Git object alternates: {source}")
    if any((git_dir / "objects" / "pack").glob("*.promisor")):
        raise SnapshotError(f"--keep-original does not support partial Git clones: {source}")


def _target_paths(run_dir: Path, name: str) -> tuple[Path, Path, Path]:
    if not name or Path(name).name != name or name in {".", "..", SOURCE_MAP}:
        raise SnapshotError(f"invalid snapshot target name: {name!r}")
    target = run_dir / name
    if os.pathsep in os.fspath(target):
        raise SnapshotError(
            f"private source path contains the environment path-list separator {os.pathsep!r}: {target}"
        )
    return target / "source", target / "baseline.git", target / "changes.patch"


def validate_snapshot_destinations(run_dir: Path, names: Sequence[str]) -> None:
    """Validate private snapshot destinations without creating any files."""
    run_root = run_dir.resolve()
    for name in names:
        _target_paths(run_root, name)


def _snapshot_document(snapshots: Mapping[str, SourceSnapshot]) -> dict[str, object]:
    return {
        "version": _SOURCE_MAP_VERSION,
        "targets": {
            name: {"original": str(item.original), "baseline": item.baseline, "is_git": item.is_git}
            for name, item in snapshots.items()
        },
    }


def _write_map(path: Path, document: Mapping[str, object]) -> None:
    fd, temporary = tempfile.mkstemp(prefix=".source-map.", suffix=".tmp", dir=path.parent)
    tmp = Path(temporary)
    try:
        with os.fdopen(fd, "w") as handle:
            json.dump(document, handle, indent=2, sort_keys=True)
            handle.write("\n")
            handle.flush()
            os.fsync(handle.fileno())
        tmp.replace(path)
    finally:
        tmp.unlink(missing_ok=True)


def load_sources(run_dir: Path) -> dict[str, SourceSnapshot]:
    run_root = run_dir.resolve()
    map_path = run_root / SOURCE_MAP
    if map_path.is_symlink() or not map_path.is_file():
        raise SnapshotError(f"private source map is missing or unsafe: {map_path}")
    try:
        document = json.loads(map_path.read_text())
    except (OSError, UnicodeError, json.JSONDecodeError) as exc:
        raise SnapshotError(f"cannot read private source map {map_path}: {exc}") from exc
    version = document.get("version") if isinstance(document, dict) else None
    targets = document.get("targets") if version in {_LEGACY_SOURCE_MAP_VERSION, _SOURCE_MAP_VERSION} else None
    if not isinstance(targets, dict):
        raise SnapshotError(f"invalid private source map: {map_path}")
    snapshots: dict[str, SourceSnapshot] = {}
    for name, raw in targets.items():
        if not isinstance(name, str) or not isinstance(raw, dict):
            raise SnapshotError(f"invalid private source map: {map_path}")
        original_raw = raw.get("original")
        baseline = raw.get("baseline")
        is_git = raw.get("is_git")
        if (
            not isinstance(original_raw, str)
            or not Path(original_raw).is_absolute()
            or not isinstance(baseline, str)
            or not isinstance(is_git, bool)
        ):
            raise SnapshotError(f"invalid private source map entry: {name!r}")
        source, control, patch = _target_paths(run_root, name)
        if (
            source.is_symlink()
            or not source.is_dir()
            or source.resolve() != source
            or control.is_symlink()
            or not control.is_dir()
            or control.resolve() != control
        ):
            raise SnapshotError(f"private source for {name!r} is incomplete")
        resolved_baseline = _git(["--git-dir", str(control), "rev-parse", "--verify", f"{_BASELINE_REF}^{{commit}}"])
        if resolved_baseline != baseline:
            raise SnapshotError(f"private source baseline for {name!r} does not match its map")
        _validate_source_tree(source)
        _validate_private_git(source, is_git)
        snapshots[name] = SourceSnapshot(
            original=Path(original_raw).resolve(),
            source=source,
            baseline_git=control,
            baseline=baseline,
            patch=patch,
            is_git=is_git,
            reviewable_diff=version == _SOURCE_MAP_VERSION,
        )
    return snapshots


def _remove_snapshot_path(path: Path) -> None:
    if path.is_symlink() or (path.exists() and not path.is_dir()):
        path.unlink(missing_ok=True)
    elif path.is_dir():
        _make_tree_owner_accessible(path, skip_root_git=True)
        shutil.rmtree(path)


def prepare_sources(run_dir: Path, sources: Mapping[str, Path]) -> dict[str, SourceSnapshot]:
    """Copy each full source tree and record a raw-byte baseline."""
    run_root = run_dir.resolve()
    map_path = run_root / SOURCE_MAP
    if map_path.exists() or map_path.is_symlink():
        snapshots = load_sources(run_root)
        expected = {name: source.resolve() for name, source in sources.items()}
        actual = {name: item.original for name, item in snapshots.items()}
        if actual != expected:
            raise SnapshotError("snapshot sources do not match this run")
        return snapshots

    # Validate every destination before copying the first source.  In addition
    # to making failure transactional, this protects both the sandbox write
    # allowlist and Git's ceiling list, neither of which has a path escaping
    # mechanism for ``os.pathsep``.
    target_paths = {name: _target_paths(run_root, name) for name in sources}
    prepared: dict[str, SourceSnapshot] = {}
    attempted: list[tuple[Path, Path, Path, Path]] = []
    created_targets: list[Path] = []
    map_attempted = False
    try:
        for name, raw_source in sources.items():
            original = raw_source.resolve()
            source, control, patch = target_paths[name]
            target = source.parent
            if not original.is_dir():
                raise SnapshotError(f"source is not a directory: {original}")
            if run_root == original or run_root.is_relative_to(original) or original.is_relative_to(run_root):
                raise SnapshotError(f"run directory and source must not overlap: {original}")
            _validate_source_tree(original)
            is_git = (original / ".git").is_dir()
            if is_git:
                top = Path(_git(["-C", str(original), "rev-parse", "--show-toplevel"])).resolve()
                if top != original:
                    raise SnapshotError(f"Git work tree does not match snapshot source: {original}")
            target_existed = target.exists() or target.is_symlink()
            target.mkdir(parents=True, exist_ok=True)
            if not target_existed:
                created_targets.append(target)
            if target.is_symlink() or target.resolve() != target:
                raise SnapshotError(f"unsafe snapshot target directory: {target}")

            if source.exists() or source.is_symlink() or control.exists() or control.is_symlink():
                raise SnapshotError(f"private source exists without {SOURCE_MAP}; refusing to reuse it")
            source_stage = target / ".source.incomplete"
            control_stage = target / ".baseline.git.incomplete"
            _remove_snapshot_path(source_stage)
            _remove_snapshot_path(control_stage)
            attempted.append((source, control, source_stage, control_stage))
            try:
                if is_git:
                    _create_private_git(original, source_stage)
                _copy_working_tree(original, source_stage, is_git=is_git)
                source_stage.replace(source)
                _validate_source_tree(source)
                _validate_private_git(source, is_git)
                index = target / ".baseline-index"
                baseline = _create_baseline(control_stage, source, index, is_git=is_git)
                control_stage.replace(control)
            finally:
                _remove_snapshot_path(source_stage)
                _remove_snapshot_path(control_stage)
            prepared[name] = SourceSnapshot(original, source, control, baseline, patch, is_git, True)

        map_attempted = True
        _write_map(map_path, _snapshot_document(prepared))
        return load_sources(run_root)
    except BaseException:
        if map_attempted:
            map_path.unlink(missing_ok=True)
        for paths in reversed(attempted):
            for path in paths:
                _remove_snapshot_path(path)
        for target in reversed(created_targets):
            with contextlib.suppress(OSError):
                target.rmdir()
        raise


def capture_changes(run_dir: Path) -> dict[str, bool]:
    """Write a source-focused Git-format review diff for every source."""
    changed: dict[str, bool] = {}
    for name, item in load_sources(run_dir).items():
        index = item.patch.parent / ".changes-index"
        env = _controller_env(item.baseline_git, item.source, index)
        fd, temporary = tempfile.mkstemp(prefix=".changes.", suffix=".patch", dir=item.patch.parent)
        tmp = Path(temporary)
        try:
            with os.fdopen(fd, "wb") as output:
                _git(["read-tree", item.baseline], cwd=item.source, env=env)
                if item.reviewable_diff:
                    _stage_review_tree(item.source, is_git=item.is_git, env=env)
                else:
                    _git(["add", "--all", "--force", "--", *_PATHSPEC], cwd=item.source, env=env)
                binary_option = [] if item.reviewable_diff else ["--binary"]
                subprocess.run(
                    [
                        "git",
                        "diff",
                        "--cached",
                        *binary_option,
                        "--full-index",
                        "--no-ext-diff",
                        "--no-textconv",
                        item.baseline,
                        "--",
                    ],
                    cwd=item.source,
                    env=_git_env(env),
                    check=True,
                    stdout=output,
                    stderr=subprocess.PIPE,
                )
                output.flush()
                os.fsync(output.fileno())
            tmp.replace(item.patch)
            changed[name] = item.patch.stat().st_size > 0
        except (OSError, subprocess.CalledProcessError) as exc:
            raise SnapshotError(f"cannot capture source changes for {name!r}: {exc}") from exc
        finally:
            tmp.unlink(missing_ok=True)
            index.unlink(missing_ok=True)
            index.with_name(index.name + ".lock").unlink(missing_ok=True)
    return changed
__SPECULAR_FILE_END__
cat > 'src/specular/stop_gate.py' <<'__SPECULAR_FILE_END__'
#!/usr/bin/env python3
"""Stop gate — completion gate for Specular phase agents.

Batch agents must not end their turn while backgrounded work (TLC, builds,
tests) is still running unobserved, and must not finish a phase without its
deliverable. The skill guides already say so (tla-checking-workflow guide,
"Batch Mode Constraints"), but a written rule cannot stop a model that ends
its turn anyway — this gate can. It enforces one contract in two places:

  execution layer  — agent-side Stop hooks (`claude` / `codex` subcommands):
                     when the agent tries to end its turn, the hook checks the
                     contract and blocks the stop with corrective instructions;
  acceptance layer — launcher-side audit (`accept` subcommand, called by
                     phaselib after the agents exit): the same contract,
                     re-checked from outside, so a run that slipped through
                     is loudly FAILED in the summary instead of silently OK.

The contract forces an ACCOUNT, never an outcome. A report documenting zero
findings is a valid deliverable; a fabricated success is not. An agent that
genuinely cannot finish writes BLOCKED.md next to the deliverable (what it
tried, why it cannot proceed) and is then allowed to stop — "no silent quit"
is the only thing being enforced.

Generic interface (adapter-independent — adapters that cannot host a stop
hook simply never read these, and the gate fails open by construction):

  SPECULAR_PHASE          phase key (phaselib Phase.key, e.g. "spec_validation")
  SPECULAR_WORK_DIR       the target's .specular-output directory
  SPECULAR_STOP_GATE_WORK_DIR
                         optional worker-local gate state/PID-scan directory;
                         defaults to SPECULAR_WORK_DIR
  SPECULAR_STOP_GATE      set to "off" to disable the gate entirely
  SPECULAR_STOP_GATE_CAP  blocks allowed per agent run before the fuse opens
                         (default 5; the fuse writes FAILED-HOOK-CAP and lets
                         the stop through so a confused agent can never loop
                         forever)

Per-run state lives under $SPECULAR_STOP_GATE_WORK_DIR/.stop-gate/ (block
counter, FAILED-HOOK-CAP marker, gate.log audit trail); adapters reset the
counter and marker when they launch a fresh agent.

Fail-open principle: an internal exception, malformed hook input, or missing
workspace allows the stop. A completed decision that cannot finish PID
discovery is different: it blocks subject to the normal fuse, because silently
assuming an unobserved job ended is the exact failure this gate prevents.

Invoked by file path, never `-m` (see adapters/claude-code.sh for why).
Stdlib-only; runs under any python3 >= 3.10.
"""

import contextlib
import json
import os
import shlex
import shutil
import subprocess
import sys
import time
from pathlib import Path
from typing import Any

SPECULAR_ROOT = Path(__file__).resolve().parents[2]
STATE_DIRNAME = ".stop-gate"

# Acceptance-layer contract: the phase's primary deliverable, relative to the
# work dir. Only phases whose deliverable is both a hard prerequisite of later
# phases AND routinely produced after long background jobs get an entry; the
# background-job check above applies to every phase regardless.
CONTRACTS: dict[str, str] = {
    "spec_validation": "spec/bug-report.md",
    "bug_confirmation": "confirmed-bugs.md",
    "main": "spec/bug-report.md",
}

# Where an agent may declare it cannot finish (checked in order).
BLOCKED_LOCATIONS = ("spec/BLOCKED.md", "BLOCKED.md")

DEFAULT_CAP = 5

# A live process whose start time postdates its pid file by more than this is
# assumed to be a reused pid, not the recorded job.
PID_REUSE_TOLERANCE_S = 300

# PID-file discovery has two sources. ``start_background.sh`` registers every
# managed job in the worker-local gate state, so a log/PID file may live outside
# the worker directory (or below a pruned TLC metadir) without becoming
# invisible.  We also scan ordinary workspace directories for ad-hoc PID files.
# Known huge/generated trees are pruned, but there is deliberately no fixed
# depth or directory-count limit: repository topology alone must never block a
# healthy stop. A real timeout/read error remains fail-closed, subject to the
# normal fuse.
SCAN_EXCLUDE_DIRS = frozenset({".git", "states", ".tlacache", "node_modules", "__pycache__", STATE_DIRNAME})
BACKGROUND_PID_DIRNAME = "background-pids"
SCAN_TIMEOUT_S = 5.0


# ──────────────────────────────────────────────────────────
# State (per-run, under <work_dir>/.stop-gate/)
# ──────────────────────────────────────────────────────────
def _state_dir(work_dir: Path) -> Path:
    return work_dir / STATE_DIRNAME


def _read_blocks(work_dir: Path) -> int:
    try:
        return int((_state_dir(work_dir) / "blocks").read_text().strip())
    except (OSError, ValueError):
        return 0


def _write_blocks(work_dir: Path, n: int) -> bool:
    """Persist the block counter; False if it couldn't be written (fuse can't
    advance, so the caller must fail open)."""
    try:
        _state_dir(work_dir).mkdir(parents=True, exist_ok=True)
        (_state_dir(work_dir) / "blocks").write_text(f"{n}\n")
        return True
    except OSError:
        return False


def _log(work_dir: Path, msg: str) -> None:
    try:
        _state_dir(work_dir).mkdir(parents=True, exist_ok=True)
        with open(_state_dir(work_dir) / "gate.log", "a") as fh:
            fh.write(f"[{time.strftime('%Y-%m-%d %H:%M:%S')}] {msg}\n")
    except OSError:
        pass


def reset_state(work_dir: Path) -> None:
    """Fresh fuse for a fresh agent run (adapters call this before launching).
    The gate.log audit trail is kept across runs."""
    for name in ("blocks", "FAILED-HOOK-CAP"):
        with contextlib.suppress(OSError):
            (_state_dir(work_dir) / name).unlink()


def _has_content(p: Path) -> bool:
    """True if p is a file with non-whitespace content. A report of only spaces
    is a silent quit, not a deliverable — st_size > 0 would wave it through.
    Raises OSError to the caller (each site handles read failure differently)."""
    return p.is_file() and bool(p.read_text(errors="replace").strip())


def _blocked_file(work_dir: Path) -> Path | None:
    for rel in BLOCKED_LOCATIONS:
        p = work_dir / rel
        try:
            if _has_content(p):
                return p
        except OSError:
            continue
    return None


# ──────────────────────────────────────────────────────────
# Live background jobs (pid files under the work dir)
# ──────────────────────────────────────────────────────────
def _proc_ppid(pid: int) -> int | None:
    """Parent of `pid` from /proc, or None where /proc is unavailable."""
    try:
        with open(f"/proc/{pid}/stat") as fh:
            stat = fh.read()
        # field 4 (ppid) sits after the parenthesized comm, which may
        # itself contain spaces/parens — split after the LAST ')'.
        return int(stat.rsplit(")", 1)[1].split()[1])
    except (OSError, ValueError, IndexError):
        return None


def _ps_executable() -> str | None:
    """`ps` from PATH, else its standard locations: a hook inherits whatever
    PATH its CLI was launched with, which need not include /bin."""
    found = shutil.which("ps")
    if found:
        return found
    return next((p for p in ("/bin/ps", "/usr/bin/ps") if os.access(p, os.X_OK)), None)


def _ps_ppid_map() -> dict[int, int]:
    """pid -> ppid for every visible process, via one `ps` call.

    Fallback for hosts without /proc (macOS, the BSDs)."""
    ps = _ps_executable()
    if ps is None:
        return {}
    try:
        result = subprocess.run(
            [ps, "-Ao", "pid=,ppid="],
            capture_output=True,
            text=True,
            timeout=10,
        )
    except (OSError, subprocess.SubprocessError):
        return {}
    if result.returncode != 0:
        return {}
    parents: dict[int, int] = {}
    for line in result.stdout.splitlines():
        fields = line.split()
        if len(fields) < 2:
            continue
        try:
            parents[int(fields[0])] = int(fields[1])
        except ValueError:
            continue
    return parents


def _ancestor_pids() -> set[int]:
    """This process's ancestor chain (the phase agent's own adapter/CLI pids
    land in work-dir pid files too — those are not orphaned background jobs).

    Reads /proc where available and falls back to one `ps` snapshot otherwise;
    on total failure, just self + parent. Runs inside a Stop hook, so it never
    raises."""
    pids = {os.getpid(), os.getppid()}
    try:
        pid = os.getpid()
        walked = {pid}
        parents: dict[int, int] | None = None
        for _ in range(32):
            ppid = _proc_ppid(pid)
            if ppid is None:
                # Snapshot once and reuse it, rather than one `ps` per generation.
                if parents is None:
                    parents = _ps_ppid_map()
                ppid = parents.get(pid)
            # `walked`, not `pids`: the latter is pre-seeded with the parent and
            # would stop the walk on its first legitimate step.
            if ppid is None or ppid <= 1 or ppid in walked:
                break
            pids.add(ppid)
            walked.add(ppid)
            pid = ppid
    except Exception:  # noqa: BLE001 - a crashed hook is worse than a short chain
        pass
    return pids


def _alive(pid: int) -> bool:
    try:
        os.kill(pid, 0)
        return True
    except ProcessLookupError:
        return False
    except PermissionError:
        return True
    except OSError:
        return False


def _started_long_after(pid: int, pid_file: Path) -> bool:
    """True iff the process started well after its pid file was written —
    i.e. the pid was reused by an unrelated process. On any failure, assume
    it IS the recorded job (block; the fuse bounds the damage)."""
    try:
        with open(f"/proc/{pid}/stat") as fh:
            starttime_ticks = int(fh.read().rsplit(")", 1)[1].split()[19])
        with open("/proc/stat") as fh:
            btime = next(int(ln.split()[1]) for ln in fh if ln.startswith("btime "))
        started = btime + starttime_ticks / os.sysconf("SC_CLK_TCK")
        return started > pid_file.stat().st_mtime + PID_REUSE_TOLERANCE_S
    except (OSError, ValueError, IndexError, StopIteration):
        return False


def _registered_pid_files(state_dir: Path) -> tuple[list[Path], bool]:
    """Return the flat, launcher-managed background PID registry."""
    registry = state_dir / BACKGROUND_PID_DIRNAME
    try:
        if not registry.exists():
            return [], False
        if registry.is_symlink() or not registry.is_dir():
            return [], True
        return sorted(path for path in registry.iterdir() if path.is_file() and path.name.endswith(".pid")), False
    except OSError:
        return [], True


def _is_registered_pid_file(pid_file: Path) -> bool:
    return pid_file.parent.name == BACKGROUND_PID_DIRNAME and pid_file.parent.parent.name == STATE_DIRNAME


def _find_pid_files(work_dir: Path) -> tuple[list[Path], bool]:
    """Find registered and ordinary PID files without topology false blocks.

    Managed background jobs are found through each worker's ``.stop-gate``
    registry even though that state directory is pruned from the ordinary walk.
    The boolean reports only an actual timeout/read failure, never merely a
    deep or broad repository.
    """
    found: list[Path] = []
    incomplete = False
    deadline = time.monotonic() + SCAN_TIMEOUT_S

    def scan_error(_error: OSError) -> None:
        nonlocal incomplete
        incomplete = True

    try:
        for dirpath, dirnames, filenames in os.walk(work_dir, onerror=scan_error):
            if time.monotonic() > deadline:
                incomplete = True
                break
            current = Path(dirpath)
            if STATE_DIRNAME in dirnames:
                registered, registry_incomplete = _registered_pid_files(current / STATE_DIRNAME)
                found.extend(registered)
                incomplete = incomplete or registry_incomplete
            dirnames[:] = sorted(d for d in dirnames if d not in SCAN_EXCLUDE_DIRS)
            found.extend(current / f for f in filenames if f.endswith(".pid"))
    except OSError:
        incomplete = True
    return sorted(set(found)), incomplete


def _live_pid_files(work_dir: Path) -> tuple[list[tuple[Path, int]], bool]:
    """Pid files under the work dir whose process is still alive.

    The gate's own state dir is pruned. Adapter/agent pid files are ignored by
    checking the actual ancestor chain, regardless of where the marker lives;
    unrelated live jobs at the finding root therefore remain visible.
    """
    ancestors = _ancestor_pids()
    live: list[tuple[Path, int]] = []
    pid_files, incomplete = _find_pid_files(work_dir)
    for pf in pid_files:
        registered = _is_registered_pid_file(pf)
        try:
            text = pf.read_text().strip().splitlines()[0].strip()
        except (OSError, IndexError):
            incomplete = incomplete or registered
            continue
        if not text.isdigit():
            incomplete = incomplete or registered
            continue
        pid = int(text)
        if pid in ancestors or not _alive(pid) or _started_long_after(pid, pf):
            continue
        live.append((pf, pid))
    return live, incomplete


def _compaction_pending(last_message: str | None = None) -> bool:
    """True while this invocation's controller holds a context-compaction request.

    A single-session main session yields mid-workflow, before its final deliverable
    exists, so the controller can compact the same native conversation. That
    pause is not phase completion; background jobs are still checked, and the
    deliverable contract applies again to every later stop. When the hook
    reports the turn's final message, only the yield marker itself is the
    pause: a turn that kept working past its request and then stopped
    ordinarily meets the contract like any other stop.
    """
    raw = os.environ.get("SPECULAR_CONTEXT_REQUEST")
    token = os.environ.get("SPECULAR_CONTEXT_TOKEN")
    if not raw or not token:
        return False
    try:
        request = json.loads(Path(raw).read_text())
    except (OSError, ValueError):
        return False
    if not (isinstance(request, dict) and request.get("token") == token and "handoff_path" in request):
        return False
    if last_message is None:
        return True
    return last_message.strip().splitlines()[-1:] == [f"SPECULAR_CONTEXT_YIELD {token}"]


# ──────────────────────────────────────────────────────────
# The decision
# ──────────────────────────────────────────────────────────
def decide(phase: str, work_dir: Path, *, last_message: str | None = None) -> tuple[bool, str]:
    """(allow, reason). Called at the moment the agent tries to end its turn.

    ``last_message`` is the turn's final assistant message when the hook
    payload carries it (``last_assistant_message``)."""
    if os.environ.get("SPECULAR_STOP_GATE", "").lower() == "off":
        return True, "gate disabled (SPECULAR_STOP_GATE=off)"
    if not phase or not work_dir.is_dir():
        return True, "no phase context (fail-open)"

    blocked = _blocked_file(work_dir)
    if blocked is not None:
        # Surrender is terminal — but never silent about what it leaves behind.
        reason = f"agent declared failure in {blocked}"
        leftovers, incomplete = _live_pid_files(work_dir)
        if leftovers:
            jobs = ", ".join(f"{pf} (pid {pid})" for pf, pid in leftovers)
            reason += f"; WARNING: live background job(s) left behind: {jobs}"
        if incomplete:
            reason += "; WARNING: background-job PID scan was incomplete"
        return True, reason

    try:
        cap = int(os.environ.get("SPECULAR_STOP_GATE_CAP", "") or DEFAULT_CAP)
    except ValueError:
        cap = DEFAULT_CAP
    blocks = _read_blocks(work_dir)
    if blocks >= cap:
        try:
            _state_dir(work_dir).mkdir(parents=True, exist_ok=True)
            (_state_dir(work_dir) / "FAILED-HOOK-CAP").write_text(
                f"gate blocked {blocks} times without the contract being met; fuse opened\n"
            )
        except OSError:
            pass
        return True, f"fuse open after {blocks} blocks (cap {cap})"

    live, incomplete = _live_pid_files(work_dir)
    if live:
        jobs = ", ".join(f"{pf} (pid {pid})" for pf, pid in live)
        waiter = SPECULAR_ROOT / "scripts" / "infra" / "wait_for_pid.sh"
        waiter_arg = shlex.quote(str(waiter))
        first_pid_file, first_pid = live[0]
        wait_target = (
            f"--pid {first_pid}"
            if _is_registered_pid_file(first_pid_file)
            else f"--pid-file {shlex.quote(str(first_pid_file))}"
        )
        return False, (
            f"Background job(s) you started are still running: {jobs}. "
            f"Do NOT stop while they run unobserved — nothing re-invokes you when they finish. "
            f"Wait on each in the foreground now, e.g. "
            f"`bash {waiter_arg} {wait_target} --timeout 45m`, "
            f"then harvest the results and finish the phase deliverables. "
            f"If you are genuinely unable to proceed, kill the jobs and write "
            f"{work_dir / BLOCKED_LOCATIONS[0]} describing what you tried and why — "
            f"then you may stop."
        )
    if incomplete:
        return False, (
            f"Background-job PID discovery under {work_dir} timed out or hit an unreadable path. "
            "The gate cannot prove that all registered jobs finished, so stopping is blocked. "
            "Wait for the job or record the failure in BLOCKED.md, then try again."
        )

    contract = CONTRACTS.get(phase)
    if contract is not None and not _compaction_pending(last_message):
        deliverable = work_dir / contract
        try:
            missing = not _has_content(deliverable)
        except OSError:
            missing = True
        if missing:
            return False, (
                f"Phase '{phase}' deliverable is missing or empty: {deliverable}. "
                f"Write it before stopping — an honest report of what ran, what passed, "
                f"and what found nothing is a valid deliverable; do NOT invent results. "
                f"If producing it is genuinely impossible, write "
                f"{work_dir / BLOCKED_LOCATIONS[0]} describing what you tried and why — "
                f"then you may stop."
            )

    return True, "contract satisfied"


# ──────────────────────────────────────────────────────────
# Entry points
# ──────────────────────────────────────────────────────────
def _hook_main(flavor: str) -> int:
    """Shared Stop-hook driver. `claude` and `codex` use the same wire contract
    ({"decision": "block", "reason": ...} on stdout, exit 0); they stay separate
    subcommands so a future protocol divergence has a seam to land in."""
    try:
        payload: Any = json.load(sys.stdin)
    except Exception:
        payload = {}
    phase = os.environ.get("SPECULAR_PHASE", "")
    target_work_dir = os.environ.get("SPECULAR_WORK_DIR") or "/nonexistent"
    work_dir = Path(os.environ.get("SPECULAR_STOP_GATE_WORK_DIR") or target_work_dir)

    last_message = payload.get("last_assistant_message") if isinstance(payload, dict) else None
    try:
        allow, reason = decide(phase, work_dir, last_message=last_message if isinstance(last_message, str) else None)
    except Exception as e:  # fail-open: a broken gate must never wedge a run
        allow, reason = True, f"gate error ({e.__class__.__name__}: {e})"

    if work_dir.is_dir():
        active = bool(payload.get("stop_hook_active")) if isinstance(payload, dict) else False
        verdict = "allow" if allow else "block"
        _log(work_dir, f"{flavor} phase={phase} {verdict} (stop_hook_active={active}) {reason}")
        if not allow:
            if not _write_blocks(work_dir, _read_blocks(work_dir) + 1):
                allow, reason = True, "gate state unwritable; failing open"

    if not allow:
        json.dump({"decision": "block", "reason": reason}, sys.stdout)
        print()
    return 0


def _orphan_note(work_dir: Path) -> str:
    leftovers, incomplete = _live_pid_files(work_dir)
    if not leftovers and not incomplete:
        return ""
    details: list[str] = []
    if leftovers:
        details.append("live background job(s) left behind: " + ", ".join(f"{pf} (pid {pid})" for pf, pid in leftovers))
    if incomplete:
        details.append("background-job PID scan was incomplete")
    return "; " + "; ".join(details)


def _accept_main(phase: str, work_dir_arg: str) -> int:
    """Acceptance layer: audit the contract after the agent exits.
    Exit 0 = contract satisfied (or no contract for this phase; silent),
    exit 1 = deliverable missing, exit 3 = agent declared failure (BLOCKED.md).
    Fail-open is deliberately narrow here — only the file checks are guarded
    (except OSError); a programming error must crash loudly in tests/CI, not
    turn the audit into a permanent silent OK."""
    work_dir = Path(work_dir_arg)
    blocked = _blocked_file(work_dir)  # swallows I/O errors internally
    contract = CONTRACTS.get(phase)
    if contract is not None:
        deliverable = work_dir / contract
        try:
            delivered = _has_content(deliverable)
        except OSError:
            delivered = True  # unreadable ≠ missing: don't false-alarm
        if delivered:
            orphan = _orphan_note(work_dir)
            if orphan:
                print(f"phase deliverable exists, but completion audit failed{orphan}")
                return 1
            return 0
        if blocked is not None:
            print(f"agent declared failure — no {contract}; see {blocked}{_orphan_note(work_dir)}")
            return 3
        try:
            capped = (_state_dir(work_dir) / "FAILED-HOOK-CAP").is_file()
        except OSError:
            capped = False
        suffix = " (stop-gate fuse opened; see .stop-gate/gate.log)" if capped else ""
        print(f"deliverable missing or empty: {contract}{suffix}")
        return 1
    if blocked is not None:
        print(f"agent declared failure; see {blocked}{_orphan_note(work_dir)}")
        return 3
    orphan = _orphan_note(work_dir)
    if orphan:
        print(f"phase left unfinished background work{orphan}")
        return 1
    return 0


def main(argv: list[str]) -> int:
    if len(argv) >= 1 and argv[0] in ("claude", "codex"):
        return _hook_main(argv[0])
    if len(argv) == 3 and argv[0] == "accept":
        return _accept_main(argv[1], argv[2])
    if len(argv) == 2 and argv[0] == "reset":
        # for adapters that are shell scripts (codex.sh) and cannot import this
        reset_state(Path(argv[1]))
        return 0
    print(
        "usage: stop_gate.py claude|codex   (Stop-hook entry; reads hook JSON on stdin)\n"
        "       stop_gate.py accept <phase> <work_dir>\n"
        "       stop_gate.py reset  <work_dir>",
        file=sys.stderr,
    )
    return 2


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
__SPECULAR_FILE_END__
cat > 'src/specular/tlc_resources.py' <<'__SPECULAR_FILE_END__'
"""Run-scoped admission control for TLC heap, direct memory, and workers.

The TLC wrapper calls this module before starting Java and releases its lease
when Java exits.  Reservations are declarations (``-m + -M`` and ``-w``), not
measurements of RSS or CPU usage.  A file lock makes concurrent admissions for
the same Specular run atomic on Linux and macOS.
"""

from __future__ import annotations

import argparse
import contextlib
import fcntl
import hashlib
import json
import os
import platform
import re
import select
import signal
import stat
import subprocess
import sys
import tempfile
import time
import uuid
from collections.abc import Callable, Iterator
from dataclasses import dataclass
from pathlib import Path
from typing import Any

AUTO_MEMORY_PERCENT = 80
MIB = 1024**2
GIB = 1024**3
LEDGER_VERSION = 2
OWNER_START_TIMEOUT_SECONDS = 30.0
OWNER_POLL_SECONDS = 0.05

MEMORY_LIMIT_ENV = "SPECULAR_TLC_MEMORY_LIMIT"
WORKER_LIMIT_ENV = "SPECULAR_TLC_WORKER_LIMIT"
STATE_DIR_ENV = "SPECULAR_TLC_RESOURCE_DIR"
SCOPE_ENV = "SPECULAR_TLC_SCOPE"
RUN_POLICY_FILENAME = "tlc-resources.json"
# Names from before the Specular -> Specular rename. Interactive sessions and
# agent-written scripts call the TLC wrappers directly, bypassing the pipeline
# entry points, so refuse them here rather than silently using the default budget.
LEGACY_ENV = ("SPECULA_TLC_MEMORY_LIMIT", "SPECULA_TLC_WORKER_LIMIT", "SPECULA_TLC_SCOPE", "SPECULA_TLC_RESOURCE_DIR")

_SIZE_RE = re.compile(r"^([1-9][0-9]*)\s*([kmgt]?i?b?)?$", re.IGNORECASE)
_TOKEN_RE = re.compile(r"^[0-9a-f]{32}$")
_SIZE_MULTIPLIERS = {
    "": 1,
    "b": 1,
    "k": 1024,
    "kb": 1024,
    "kib": 1024,
    "m": MIB,
    "mb": MIB,
    "mib": MIB,
    "g": GIB,
    "gb": GIB,
    "gib": GIB,
    "t": 1024**4,
    "tb": 1024**4,
    "tib": 1024**4,
}


class ResourceError(Exception):
    """Invalid configuration or unsafe/corrupt admission state."""


@dataclass(frozen=True)
class MemorySnapshot:
    total: int
    available: int
    source: str


@dataclass(frozen=True)
class Admission:
    admitted: bool
    report: str


@dataclass
class OwnerLock:
    """A reservation liveness lock held by the holder and inherited by Java."""

    state: Path
    token: str
    path: Path
    descriptor: int | None

    def close(self) -> None:
        if self.descriptor is None:
            return
        descriptor = self.descriptor
        self.descriptor = None
        os.close(descriptor)

    def discard(self) -> None:
        """Close and remove a candidate lock which never entered the ledger."""
        self.close()
        with contextlib.suppress(FileNotFoundError):
            self.path.unlink()


def load_run_policy(run_dir: Path) -> tuple[str, str | None]:
    """Load and validate the durable TLC policy for an isolated run."""
    policy_file = run_dir / RUN_POLICY_FILENAME
    try:
        policy = json.loads(policy_file.read_text())
    except (OSError, json.JSONDecodeError) as exc:
        raise ResourceError(f"cannot read TLC resource config {policy_file}: {exc}") from exc
    if not isinstance(policy, dict) or policy.get("version") != 1:
        raise ResourceError(f"invalid TLC resource config in {policy_file}")
    memory = policy.get("memory_limit")
    workers = policy.get("worker_limit")
    if not isinstance(memory, str) or (workers is not None and not isinstance(workers, str)):
        raise ResourceError(f"invalid TLC resource config in {policy_file}")
    try:
        parse_memory_limit(memory)
        if workers is not None:
            parse_worker_limit(workers)
    except ValueError as exc:
        raise ResourceError(f"invalid TLC resource config in {policy_file}: {exc}") from exc
    return memory, workers


def parse_memory_size(raw: str) -> int:
    """Parse a positive Java-style memory size into bytes."""
    value = raw.strip()
    match = _SIZE_RE.fullmatch(value)
    if match is None:
        raise ValueError(f"invalid memory size '{raw}' (use a positive value such as 64G)")
    number = int(match.group(1))
    suffix = (match.group(2) or "").casefold()
    multiplier = _SIZE_MULTIPLIERS.get(suffix)
    if multiplier is None:  # Defensive: the regex and table intentionally match.
        raise ValueError(f"invalid memory unit in '{raw}'")
    return number * multiplier


def parse_memory_limit(raw: str) -> int | None:
    """Return None for the automatic 80% policy, otherwise configured bytes."""
    if raw.strip().casefold() == "auto":
        return None
    return parse_memory_size(raw)


def parse_worker_limit(raw: str) -> int:
    value = raw.strip()
    if not value.isdigit() or int(value) < 1:
        raise ValueError(f"invalid TLC worker limit '{raw}' (use a positive integer)")
    return int(value)


def format_bytes(value: int) -> str:
    if value >= GIB:
        amount = f"{value / GIB:.2f}".rstrip("0").rstrip(".")
        return f"{amount} GiB"
    if value >= MIB:
        amount = f"{value / MIB:.2f}".rstrip("0").rstrip(".")
        return f"{amount} MiB"
    return f"{value} bytes"


def _read_int(path: Path) -> int | None:
    try:
        raw = path.read_text().strip()
    except OSError:
        return None
    if not raw or raw == "max":
        return None
    try:
        return int(raw)
    except ValueError:
        return None


def _unescape_mount_path(raw: str) -> str:
    return raw.replace("\\040", " ").replace("\\011", "\t").replace("\\012", "\n").replace("\\134", "\\")


def _mount_for(fs_type: str, controller: str | None = None) -> tuple[Path, Path] | None:
    try:
        lines = Path("/proc/self/mountinfo").read_text().splitlines()
    except OSError:
        return None
    for line in lines:
        left, separator, right = line.partition(" - ")
        if not separator:
            continue
        left_fields = left.split()
        right_fields = right.split()
        if len(left_fields) < 5 or not right_fields or right_fields[0] != fs_type:
            continue
        if controller is not None and controller not in ",".join(right_fields[2:]).split(","):
            continue
        return Path(_unescape_mount_path(left_fields[4])), Path(_unescape_mount_path(left_fields[3]))
    return None


def _cgroup_path(controller: str | None) -> Path | None:
    try:
        lines = Path("/proc/self/cgroup").read_text().splitlines()
    except OSError:
        return None
    for line in lines:
        hierarchy, separator, rest = line.partition(":")
        if not separator:
            continue
        controllers, separator, raw_path = rest.partition(":")
        if not separator:
            continue
        if controller is None and hierarchy == "0" and not controllers:
            return Path(raw_path)
        if controller is not None and controller in controllers.split(","):
            return Path(raw_path)
    return None


def _mounted_cgroup_dir(fs_type: str, controller: str | None) -> tuple[Path, Path] | None:
    mounted = _mount_for(fs_type, controller)
    cgroup = _cgroup_path(controller)
    if mounted is None or cgroup is None:
        return None
    mount_point, mount_root = mounted
    raw_cgroup = str(cgroup)
    raw_root = str(mount_root)
    if raw_root != "/" and (raw_cgroup == raw_root or raw_cgroup.startswith(raw_root.rstrip("/") + "/")):
        relative = raw_cgroup[len(raw_root) :].lstrip("/")
    else:
        relative = raw_cgroup.lstrip("/")
    return mount_point / relative, mount_point


def _walk_to_mount(start: Path, mount_point: Path) -> Iterator[Path]:
    current = start
    while True:
        yield current
        if current == mount_point:
            return
        parent = current.parent
        if parent == current or mount_point not in parent.parents and parent != mount_point:
            return
        current = parent


def _cgroup_memory_constraints() -> tuple[int | None, int | None]:
    """Return the smallest applicable (limit, remaining) across ancestors."""
    limits: list[int] = []
    remaining: list[int] = []
    v2 = _mounted_cgroup_dir("cgroup2", None)
    if v2 is not None:
        start, mount_point = v2
        for directory in _walk_to_mount(start, mount_point):
            limit = _read_int(directory / "memory.max")
            current = _read_int(directory / "memory.current")
            if limit is not None:
                limits.append(limit)
                if current is not None:
                    remaining.append(max(0, limit - current))

    v1 = _mounted_cgroup_dir("cgroup", "memory")
    if v1 is not None:
        start, mount_point = v1
        for directory in _walk_to_mount(start, mount_point):
            limit = _read_int(directory / "memory.limit_in_bytes")
            current = _read_int(directory / "memory.usage_in_bytes")
            if limit is not None:
                limits.append(limit)
                if current is not None:
                    remaining.append(max(0, limit - current))
    return (min(limits) if limits else None, min(remaining) if remaining else None)


def _linux_memory_snapshot() -> MemorySnapshot:
    fields: dict[str, int] = {}
    try:
        for line in Path("/proc/meminfo").read_text().splitlines():
            name, separator, rest = line.partition(":")
            if not separator:
                continue
            match = re.match(r"\s*([0-9]+)\s+kB\s*$", rest)
            if match is not None:
                fields[name] = int(match.group(1)) * 1024
    except OSError as exc:
        raise ResourceError(f"cannot read /proc/meminfo: {exc}") from exc
    total = fields.get("MemTotal")
    available = fields.get("MemAvailable")
    if total is None or available is None:
        raise ResourceError("/proc/meminfo does not provide MemTotal and MemAvailable")
    cgroup_limit, cgroup_remaining = _cgroup_memory_constraints()
    source = "/proc/meminfo"
    if cgroup_limit is not None:
        total = min(total, cgroup_limit)
        source += " + cgroup"
    if cgroup_remaining is not None:
        available = min(available, cgroup_remaining)
    return MemorySnapshot(total=total, available=min(total, available), source=source)


def _macos_memory_snapshot() -> MemorySnapshot:
    try:
        total_raw = subprocess.run(
            ["sysctl", "-n", "hw.memsize"], check=True, capture_output=True, text=True
        ).stdout.strip()
        vm_stat = subprocess.run(["vm_stat"], check=True, capture_output=True, text=True).stdout
        total = int(total_raw)
    except (OSError, subprocess.CalledProcessError, ValueError) as exc:
        raise ResourceError(f"cannot read macOS memory availability: {exc}") from exc
    page_match = re.search(r"page size of ([0-9]+) bytes", vm_stat)
    if page_match is None:
        raise ResourceError("vm_stat did not report its page size")
    page_size = int(page_match.group(1))
    pages: dict[str, int] = {}
    for line in vm_stat.splitlines():
        match = re.match(r"([^:]+):\s*([0-9]+)\.\s*$", line)
        if match is not None:
            pages[match.group(1)] = int(match.group(2))
    available_pages = sum(pages.get(name, 0) for name in ("Pages free", "Pages inactive", "Pages speculative"))
    available = min(total, available_pages * page_size)
    return MemorySnapshot(total=total, available=available, source="sysctl + vm_stat")


def _posix_memory_snapshot() -> MemorySnapshot:
    try:
        page_size = int(os.sysconf("SC_PAGE_SIZE"))
        total = int(os.sysconf("SC_PHYS_PAGES")) * page_size
        available = int(os.sysconf("SC_AVPHYS_PAGES")) * page_size
    except (OSError, ValueError) as exc:
        raise ResourceError(f"cannot determine available memory: {exc}") from exc
    return MemorySnapshot(total=total, available=min(total, available), source="sysconf")


def memory_snapshot() -> MemorySnapshot:
    system = platform.system()
    if system == "Linux":
        return _linux_memory_snapshot()
    if system == "Darwin":
        return _macos_memory_snapshot()
    return _posix_memory_snapshot()


def _scope() -> str:
    for name in (SCOPE_ENV, "SPECULAR_RUN_DIR", "SPECULAR_WORK_DIR"):
        value = os.environ.get(name)
        if value:
            return str(Path(value).expanduser().resolve())
    return str(Path.cwd().resolve())


def _agent_scope(scope: str) -> str:
    for name in ("SPECULAR_STOP_GATE_WORK_DIR", "SPECULAR_WORK_DIR"):
        value = os.environ.get(name)
        if value:
            return str(Path(value).expanduser().resolve())
    return scope


def _ensure_private_dir(path: Path) -> None:
    try:
        info = path.lstat()
    except FileNotFoundError:
        # Two first TLCs for a run can reach this simultaneously. mkdir with
        # exist_ok closes that creation race; lstat below still rejects a
        # non-directory or symlink planted at the path.
        path.mkdir(parents=True, mode=0o700, exist_ok=True)
        info = path.lstat()
    if stat.S_ISLNK(info.st_mode) or not stat.S_ISDIR(info.st_mode):
        raise ResourceError(f"unsafe TLC resource directory: {path}")
    if hasattr(os, "getuid") and info.st_uid != os.getuid():
        raise ResourceError(f"TLC resource directory is owned by another user: {path}")
    with contextlib.suppress(OSError):
        path.chmod(0o700)


def _state_dir(scope: str) -> Path:
    configured = os.environ.get(STATE_DIR_ENV)
    if configured:
        root = Path(configured).expanduser().resolve()
    else:
        uid = os.getuid() if hasattr(os, "getuid") else 0
        root = Path(tempfile.gettempdir()) / f"specular-tlc-resources-{uid}"
    _ensure_private_dir(root)
    digest = hashlib.sha256(scope.encode()).hexdigest()[:24]
    state = root / digest
    _ensure_private_dir(state)
    return state


def _reservation_lock_path(state: Path, token: str) -> Path:
    if _TOKEN_RE.fullmatch(token) is None:
        raise ResourceError("TLC resource ledger contains an invalid reservation token")
    leases = state / "leases"
    _ensure_private_dir(leases)
    return leases / f"{token}.lock"


def _open_owner_lock(scope: str) -> OwnerLock:
    """Create and exclusively lock a unique liveness file for one TLC owner."""
    state = _state_dir(scope)
    flags = os.O_RDWR | os.O_CREAT | os.O_EXCL
    if hasattr(os, "O_NOFOLLOW"):
        flags |= os.O_NOFOLLOW
    for _ in range(10):
        token = uuid.uuid4().hex
        path = _reservation_lock_path(state, token)
        try:
            descriptor = os.open(path, flags, 0o600)
        except FileExistsError:
            continue
        try:
            info = os.fstat(descriptor)
            if not stat.S_ISREG(info.st_mode):
                raise ResourceError(f"unsafe TLC reservation lock: {path}")
            fcntl.flock(descriptor, fcntl.LOCK_EX)
            return OwnerLock(state=state, token=token, path=path, descriptor=descriptor)
        except BaseException:
            os.close(descriptor)
            with contextlib.suppress(FileNotFoundError):
                path.unlink()
            raise
    raise ResourceError("cannot allocate a unique TLC reservation lock")


def _validate_owner_lock(owner_lock: OwnerLock, state: Path) -> int:
    descriptor = owner_lock.descriptor
    if descriptor is None or owner_lock.state != state:
        raise ResourceError("TLC reservation owner lock is not active for this run")
    expected = _reservation_lock_path(state, owner_lock.token)
    if owner_lock.path != expected:
        raise ResourceError("TLC reservation owner lock path mismatch")
    try:
        descriptor_info = os.fstat(descriptor)
        path_info = expected.stat()
    except OSError as exc:
        raise ResourceError(f"cannot validate TLC reservation owner lock {expected}: {exc}") from exc
    if (
        not stat.S_ISREG(descriptor_info.st_mode)
        or descriptor_info.st_dev != path_info.st_dev
        or descriptor_info.st_ino != path_info.st_ino
    ):
        raise ResourceError(f"unsafe TLC reservation owner lock: {expected}")
    return descriptor


def _reservation_is_live(state: Path, token: str) -> bool:
    """Return whether the token's lock is held, independent of PID namespaces."""
    path = _reservation_lock_path(state, token)
    flags = os.O_RDWR
    if hasattr(os, "O_CLOEXEC"):
        flags |= os.O_CLOEXEC
    if hasattr(os, "O_NOFOLLOW"):
        flags |= os.O_NOFOLLOW
    try:
        descriptor = os.open(path, flags)
    except FileNotFoundError:
        return False
    except OSError as exc:
        raise ResourceError(f"cannot inspect TLC reservation lock {path}: {exc}") from exc
    try:
        info = os.fstat(descriptor)
        if not stat.S_ISREG(info.st_mode):
            raise ResourceError(f"unsafe TLC reservation lock: {path}")
        try:
            fcntl.flock(descriptor, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            return True
        except OSError as exc:
            raise ResourceError(f"cannot inspect TLC reservation lock {path}: {exc}") from exc
        # No live owner can ever reacquire an existing token. Remove the stale
        # inode while holding its exclusive lock so another observer cannot race
        # with cleanup through the same pathname.
        try:
            path.unlink()
        except FileNotFoundError:
            pass
        except OSError as exc:
            raise ResourceError(f"cannot remove stale TLC reservation lock {path}: {exc}") from exc
        return False
    finally:
        os.close(descriptor)


def _clean_unreferenced_locks(state: Path, referenced: set[str]) -> None:
    """Remove unlocked owner candidates that died before entering the ledger."""
    leases = state / "leases"
    if not leases.exists():
        return
    _ensure_private_dir(leases)
    try:
        entries = list(leases.iterdir())
    except OSError as exc:
        raise ResourceError(f"cannot inspect TLC reservation locks in {leases}: {exc}") from exc
    for path in entries:
        match = re.fullmatch(r"([0-9a-f]{32})\.lock", path.name)
        if match is None:
            raise ResourceError(f"unsafe TLC reservation lock entry: {path}")
        token = match.group(1)
        if token not in referenced:
            # A live, not-yet-admitted owner may be waiting for the ledger lock;
            # its held flock is preserved. An unlocked inode can only be debris
            # from an owner killed before admission and is removed here.
            _reservation_is_live(state, token)


@contextlib.contextmanager
def _locked(state: Path) -> Iterator[None]:
    lock_path = state / "lock"
    descriptor = os.open(lock_path, os.O_RDWR | os.O_CREAT, 0o600)
    try:
        with os.fdopen(descriptor, "a+") as lock:
            fcntl.flock(lock.fileno(), fcntl.LOCK_EX)
            try:
                yield
            finally:
                fcntl.flock(lock.fileno(), fcntl.LOCK_UN)
    except BaseException:
        with contextlib.suppress(OSError):
            os.close(descriptor)
        raise


def _atomic_json(path: Path, payload: dict[str, Any]) -> None:
    descriptor, raw_tmp = tempfile.mkstemp(prefix=f".{path.name}.", dir=path.parent)
    tmp = Path(raw_tmp)
    try:
        with os.fdopen(descriptor, "w") as output:
            json.dump(payload, output, indent=2, sort_keys=True)
            output.write("\n")
            output.flush()
            os.fsync(output.fileno())
        tmp.chmod(0o600)
        tmp.replace(path)
    finally:
        with contextlib.suppress(FileNotFoundError):
            tmp.unlink()


def _atomic_text(path: Path, value: str) -> None:
    descriptor, raw_tmp = tempfile.mkstemp(prefix=f".{path.name}.", dir=path.parent)
    tmp = Path(raw_tmp)
    try:
        with os.fdopen(descriptor, "w") as output:
            output.write(value)
            output.flush()
            os.fsync(output.fileno())
        tmp.chmod(0o600)
        tmp.replace(path)
    finally:
        with contextlib.suppress(FileNotFoundError):
            tmp.unlink()


def _load_ledger(path: Path) -> dict[str, Any] | None:
    if not path.exists():
        return None
    try:
        value = json.loads(path.read_text())
    except (OSError, json.JSONDecodeError) as exc:
        raise ResourceError(f"cannot read TLC resource ledger {path}: {exc}") from exc
    if not isinstance(value, dict) or value.get("version") != LEDGER_VERSION:
        raise ResourceError(f"invalid TLC resource ledger: {path}")
    return value


def _process_identity(pid: int) -> str | None:
    proc_stat = Path(f"/proc/{pid}/stat")
    if proc_stat.is_file():
        try:
            raw = proc_stat.read_text()
            _before, separator, after = raw.rpartition(")")
            fields = after.split() if separator else []
            if len(fields) > 19:
                return f"linux:{fields[19]}"
        except OSError:
            return None
    try:
        result = subprocess.run(["ps", "-o", "lstart=", "-p", str(pid)], capture_output=True, text=True, check=False)
    except OSError:
        return None
    stamp = result.stdout.strip()
    return f"ps:{stamp}" if result.returncode == 0 and stamp else None


def _process_alive(pid: int, identity: str) -> bool:
    try:
        os.kill(pid, 0)
    except ProcessLookupError:
        return False
    except PermissionError:
        return True
    current = _process_identity(pid)
    return current is None or current == identity


def _clean_stale(state: Path, ledger: dict[str, Any]) -> dict[str, dict[str, Any]]:
    raw = ledger.get("reservations")
    if not isinstance(raw, dict):
        raise ResourceError("TLC resource ledger has invalid reservations")
    live: dict[str, dict[str, Any]] = {}
    for token, value in raw.items():
        if not isinstance(token, str) or not isinstance(value, dict):
            raise ResourceError("TLC resource ledger contains a malformed reservation")
        pid = value.get("pid")
        identity = value.get("identity")
        memory = value.get("memory")
        workers = value.get("workers")
        agent = value.get("agent")
        if (
            not isinstance(pid, int)
            or not isinstance(identity, str)
            or not isinstance(memory, int)
            or memory < 0
            or not isinstance(workers, int)
            or workers < 1
            or not isinstance(agent, str)
        ):
            raise ResourceError("TLC resource ledger contains a malformed reservation")
        # PIDs and process start times are namespace-local diagnostics. The
        # owner-held flock is the only shared liveness authority.
        if _reservation_is_live(state, token):
            live[token] = value
    _clean_unreferenced_locks(state, set(raw))
    ledger["reservations"] = live
    return live


def _new_policy(
    scope: str,
    memory_raw: str,
    worker_raw: str | None,
    snapshot: MemorySnapshot | None,
) -> dict[str, Any]:
    try:
        configured_memory = parse_memory_limit(memory_raw)
        worker_limit = parse_worker_limit(worker_raw) if worker_raw is not None else None
    except ValueError as exc:
        raise ResourceError(str(exc)) from exc
    if configured_memory is None:
        measured = snapshot or memory_snapshot()
        limit = measured.available * AUTO_MEMORY_PERCENT // 100
        limit -= limit % MIB
        if limit < MIB:
            raise ResourceError("automatic TLC memory budget is below 1 MiB; set an explicit limit")
        memory: dict[str, Any] = {
            "mode": "auto",
            "limit": limit,
            "configured": "auto",
            "snapshot": {
                "total": measured.total,
                "available": measured.available,
                "other": max(0, measured.total - measured.available),
                "source": measured.source,
            },
        }
    else:
        memory = {
            "mode": "configured",
            "limit": configured_memory,
            "configured": memory_raw,
        }
    return {
        "version": LEDGER_VERSION,
        "scope": scope,
        "created": int(time.time()),
        "memory": memory,
        "worker_limit": worker_limit,
        "reservations": {},
    }


def _validate_policy(ledger: dict[str, Any], scope: str, memory_raw: str, worker_raw: str | None) -> None:
    if ledger.get("scope") != scope:
        raise ResourceError("TLC resource ledger scope mismatch")
    memory = ledger.get("memory")
    if not isinstance(memory, dict):
        raise ResourceError("TLC resource ledger has an invalid memory policy")
    stored_limit = memory.get("limit")
    if not isinstance(stored_limit, int):
        raise ResourceError("TLC resource ledger has an invalid memory policy")
    try:
        requested_memory = parse_memory_limit(memory_raw)
        requested_workers = parse_worker_limit(worker_raw) if worker_raw is not None else None
    except ValueError as exc:
        raise ResourceError(str(exc)) from exc
    stored_mode = memory.get("mode")
    same_memory = (requested_memory is None and stored_mode == "auto") or (
        requested_memory is not None and stored_mode == "configured" and requested_memory == stored_limit
    )
    if not same_memory:
        raise ResourceError(
            f"this Specular run already uses a {format_bytes(stored_limit)} TLC memory budget; "
            "the budget cannot change inside the run"
        )
    if ledger.get("worker_limit") != requested_workers:
        stored_workers = ledger.get("worker_limit")
        label = "unbounded" if stored_workers is None else str(stored_workers)
        raise ResourceError(
            f"this Specular run already uses TLC worker limit {label}; the limit cannot change inside the run"
        )


def _render_report(
    ledger: dict[str, Any],
    live: dict[str, dict[str, Any]],
    *,
    scope: str,
    agent: str,
    heap: int,
    offheap: int,
    workers: int,
    workers_label: str,
    admitted: bool,
    reasons: list[str],
) -> str:
    memory = ledger["memory"]
    memory_limit = int(memory["limit"])
    active_memory = sum(int(entry["memory"]) for entry in live.values())
    agent_memory = sum(int(entry["memory"]) for entry in live.values() if entry["agent"] == agent)
    active_workers = sum(int(entry["workers"]) for entry in live.values())
    agent_workers = sum(int(entry["workers"]) for entry in live.values() if entry["agent"] == agent)
    request_memory = heap + offheap
    remaining_before = max(0, memory_limit - active_memory)
    remaining_after = max(0, remaining_before - request_memory)
    scope_label = Path(scope).name or scope
    lines = [f"TLC resource budget (Specular run {scope_label}):"]
    if memory["mode"] == "auto":
        measured = memory.get("snapshot")
        if not isinstance(measured, dict):
            raise ResourceError("TLC resource ledger has an invalid automatic memory snapshot")
        lines += [
            f"  memory source: auto ({AUTO_MEMORY_PERCENT}% of effective available memory at first TLC start)",
            f"  effective memory at start: {format_bytes(int(measured['total']))} total, "
            f"{format_bytes(int(measured['available']))} available",
            f"  other/system use at start: {format_bytes(int(measured['other']))}",
        ]
    else:
        lines += [
            f"  memory source: user config ({memory['configured']})",
            "  external memory use: not included in this configured run bound",
        ]
    lines += [
        f"  memory limit: {format_bytes(memory_limit)}",
        f"  active TLC reserved before request: {format_bytes(active_memory)} "
        f"(this agent: {format_bytes(agent_memory)})",
        f"  this request: {format_bytes(request_memory)} "
        f"(heap {format_bytes(heap)} + off-heap {format_bytes(offheap)})",
        f"  remaining before request: {format_bytes(remaining_before)}",
    ]
    if admitted:
        lines.append(f"  remaining after admission: {format_bytes(remaining_after)}")
    worker_limit = ledger.get("worker_limit")
    worker_bound = "unbounded (report only)" if worker_limit is None else str(worker_limit)
    lines += [
        f"  worker limit: {worker_bound}",
        f"  active TLC workers before request: {active_workers} (this agent: {agent_workers})",
        f"  this request workers: {workers} ({workers_label})",
    ]
    if isinstance(worker_limit, int):
        worker_remaining_before = max(0, worker_limit - active_workers)
        lines.append(f"  remaining workers before request: {worker_remaining_before}")
        if admitted:
            lines.append(f"  remaining workers after admission: {max(0, worker_remaining_before - workers)}")
    if workers_label == "auto":
        lines.append("  worker note: auto is per TLC; concurrent auto runs can oversubscribe CPUs")
    if admitted:
        lines.append("  result: admitted")
    else:
        lines.append(f"  result: rejected; {'; '.join(reasons)}")
        lines.append("  action: reduce -m/-M or -w, wait for an active TLC to finish, or change the run config")
    return "\n".join(lines)


def acquire(
    *,
    heap: int,
    offheap: int,
    workers: int,
    workers_label: str,
    owner_lock: OwnerLock,
    lease_file: Path,
    owner_pid: int | None = None,
    scope: str | None = None,
    agent: str | None = None,
    memory_limit_raw: str | None = None,
    worker_limit_raw: str | None = None,
    snapshot: MemorySnapshot | None = None,
    precommit: Callable[[], bool] | None = None,
) -> Admission:
    if heap < 1 or offheap < 1:
        raise ResourceError("TLC heap and off-heap memory must both be positive")
    if workers < 1:
        raise ResourceError("TLC workers must be a positive integer")
    resolved_scope = scope or _scope()
    resolved_agent = agent or _agent_scope(resolved_scope)
    memory_raw = memory_limit_raw if memory_limit_raw is not None else (os.environ.get(MEMORY_LIMIT_ENV) or "auto")
    worker_raw = worker_limit_raw if worker_limit_raw is not None else (os.environ.get(WORKER_LIMIT_ENV) or None)
    state = _state_dir(resolved_scope)
    _validate_owner_lock(owner_lock, state)
    ledger_path = state / "ledger.json"
    diagnostic_pid = owner_pid if owner_pid is not None else os.getpid()
    identity = _process_identity(diagnostic_pid) or "unavailable"

    with _locked(state):
        if precommit is not None and not precommit():
            raise ResourceError("TLC owner was cancelled before admission")
        _validate_owner_lock(owner_lock, state)
        ledger = _load_ledger(ledger_path)
        if ledger is None:
            ledger = _new_policy(resolved_scope, memory_raw, worker_raw, snapshot)
        else:
            _validate_policy(ledger, resolved_scope, memory_raw, worker_raw)
        live = _clean_stale(state, ledger)
        memory_policy = ledger["memory"]
        memory_limit = int(memory_policy["limit"])
        worker_limit = ledger.get("worker_limit")
        active_memory = sum(int(entry["memory"]) for entry in live.values())
        active_workers = sum(int(entry["workers"]) for entry in live.values())
        request_memory = heap + offheap
        reasons: list[str] = []
        if active_memory + request_memory > memory_limit:
            reasons.append(
                f"aggregate memory would be {format_bytes(active_memory + request_memory)}, "
                f"above {format_bytes(memory_limit)}"
            )
        if isinstance(worker_limit, int) and active_workers + workers > worker_limit:
            reasons.append(f"aggregate workers would be {active_workers + workers}, above {worker_limit}")
        admitted = not reasons
        report = _render_report(
            ledger,
            live,
            scope=resolved_scope,
            agent=resolved_agent,
            heap=heap,
            offheap=offheap,
            workers=workers,
            workers_label=workers_label,
            admitted=admitted,
            reasons=reasons,
        )
        if not admitted:
            _atomic_json(ledger_path, ledger)
            return Admission(False, report)

        token = owner_lock.token
        if token in live:
            raise ResourceError("TLC reservation owner lock is already admitted")
        live[token] = {
            "pid": diagnostic_pid,
            "identity": identity,
            "memory": request_memory,
            "heap": heap,
            "offheap": offheap,
            "workers": workers,
            "workers_label": workers_label,
            "agent": resolved_agent,
            "created": int(time.time()),
        }
        ledger["reservations"] = live
        _atomic_json(ledger_path, ledger)
        try:
            _atomic_json(lease_file, {"state": str(state), "token": token})
        except BaseException:
            live.pop(token, None)
            ledger["reservations"] = live
            _atomic_json(ledger_path, ledger)
            raise
        return Admission(True, report)


def release(lease_file: Path) -> None:
    try:
        value = json.loads(lease_file.read_text())
    except FileNotFoundError:
        return
    except (OSError, json.JSONDecodeError) as exc:
        raise ResourceError(f"cannot read TLC resource lease {lease_file}: {exc}") from exc
    if (
        not isinstance(value, dict)
        or not isinstance(value.get("state"), str)
        or not isinstance(value.get("token"), str)
    ):
        raise ResourceError(f"invalid TLC resource lease: {lease_file}")
    state = Path(value["state"])
    token = value["token"]
    ledger_path = state / "ledger.json"
    if state.is_dir():
        with _locked(state):
            ledger = _load_ledger(ledger_path)
            if ledger is not None:
                live = _clean_stale(state, ledger)
                if token in live:
                    raise ResourceError("cannot release TLC resources while the owner is still running")
                ledger["reservations"] = live
                _atomic_json(ledger_path, ledger)
    with contextlib.suppress(FileNotFoundError):
        lease_file.unlink()


def _publish_owner_status(status_file: Path, report_file: Path, status: str, report: str) -> None:
    """Publish the report first and the status commit marker last."""
    _atomic_text(report_file, f"{report.rstrip()}\n")
    _atomic_text(status_file, f"{status}\n")


def run_owner(
    *,
    heap: int,
    offheap: int,
    workers: int,
    workers_label: str,
    lease_file: Path,
    status_file: Path,
    report_file: Path,
    start_file: Path,
    stop_file: Path,
    parent_pid: int,
    command: list[str],
    identity_file: Path | None = None,
) -> int:
    """Reserve, wait for the wrapper handoff, then exec TLC with a live lock."""
    owner_lock: OwnerLock | None = None
    admitted = False
    try:
        lifeline = os.environ.pop("SPECULAR_TLC_TOOL_LIFELINE_FD", "")
        if lifeline:
            # Java does not need the wrapper's read end. The worker alone
            # retains the write end, which is never inherited by children.
            descriptor = int(lifeline)
            if descriptor < 3:
                raise ResourceError("invalid managed TLC lifeline descriptor")
            os.close(descriptor)
        if not command:
            raise ResourceError("TLC owner command is empty")
        parent_identity = _process_identity(parent_pid)
        if parent_identity is None or not _process_alive(parent_pid, parent_identity):
            raise ResourceError(f"cannot start TLC for non-running wrapper process {parent_pid}")

        def wrapper_active() -> bool:
            return (
                not stop_file.exists()
                and _process_alive(parent_pid, parent_identity)
                and _managed_cancellation() is None
            )

        if not wrapper_active():
            raise ResourceError("TLC owner was cancelled before admission")
        resolved_scope = _scope()
        owner_lock = _open_owner_lock(resolved_scope)
        result = acquire(
            heap=heap,
            offheap=offheap,
            workers=workers,
            workers_label=workers_label,
            owner_lock=owner_lock,
            lease_file=lease_file,
            owner_pid=os.getpid(),
            scope=resolved_scope,
            precommit=wrapper_active,
        )
        if not result.admitted:
            _publish_owner_status(status_file, report_file, "rejected", result.report)
            return 2
        admitted = True
        if identity_file is not None:
            identity = _process_identity(os.getpid())
            if identity is None:
                raise ResourceError("cannot identify the TLC resource owner")
            _atomic_json(identity_file, {"pid": os.getpid(), "identity": identity})
        _publish_owner_status(status_file, report_file, "admitted", result.report)

        deadline = time.monotonic() + OWNER_START_TIMEOUT_SECONDS
        while time.monotonic() < deadline:
            if not wrapper_active():
                raise ResourceError("TLC owner was cancelled before Java started")
            if start_file.exists():
                descriptor = _validate_owner_lock(owner_lock, owner_lock.state)
                os.set_inheritable(descriptor, True)
                os.execvpe(command[0], command, os.environ.copy())
            time.sleep(OWNER_POLL_SECONDS)
        raise ResourceError("TLC owner timed out waiting for the wrapper start signal")
    except (ResourceError, ValueError, OSError) as exc:
        message = f"TLC resource budget error: {exc}"
        with contextlib.suppress(OSError):
            _publish_owner_status(status_file, report_file, "error", message)
        print(message, file=sys.stderr)
        return 2
    finally:
        if owner_lock is not None:
            if admitted:
                owner_lock.close()
                try:
                    release(lease_file)
                except (ResourceError, OSError) as exc:
                    print(f"Warning: could not release TLC resource reservation: {exc}", file=sys.stderr)
            else:
                owner_lock.discard()


def _lifetime_lock_held(path: Path) -> bool:
    """Observe a lifetime lock without extending its owner's lifetime."""
    try:
        descriptor = os.open(path, os.O_RDWR | getattr(os, "O_NOFOLLOW", 0))
    except FileNotFoundError:
        return False
    try:
        try:
            fcntl.flock(descriptor, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            return True
        return False
    finally:
        os.close(descriptor)


def _managed_cancellation() -> str | None:
    worker = os.environ.get("SPECULAR_TLC_TOOL_WORKER_LOCK", "")
    stop = os.environ.get("SPECULAR_TLC_TOOL_STOP_FILE", "")
    if not worker and not stop:
        return None
    if not worker or not stop:
        raise ResourceError("managed TLC requires both a worker lock and a stop file")
    if Path(stop).exists():
        return "stop requested"
    if not _lifetime_lock_held(Path(worker)):
        return "worker lost"
    parent = os.environ.get("SPECULAR_TLC_TOOL_PARENT_LOCK", "")
    if parent and not _lifetime_lock_held(Path(parent)):
        return "launcher lost"
    return None


@dataclass
class _ManagedProcess:
    pid: int
    identity: str
    pidfd: int | None

    def running(self) -> bool:
        if self.pidfd is not None:
            return not select.select([self.pidfd], [], [], 0)[0]
        identity = _process_identity(self.pid)
        if identity is None:
            try:
                os.kill(self.pid, 0)
            except ProcessLookupError:
                return False
            raise ResourceError("cannot inspect the managed TLC process identity")
        if identity != self.identity:
            return False
        # A dead child can remain a zombie until the wrapper reaps it.
        proc = Path(f"/proc/{self.pid}/stat")
        if proc.is_file():
            try:
                return proc.read_text().rpartition(")")[2].split()[0] != "Z"
            except FileNotFoundError:
                return False
            except (OSError, IndexError) as exc:
                raise ResourceError("cannot inspect the managed TLC process state") from exc
        result = subprocess.run(["ps", "-o", "stat=", "-p", str(self.pid)], capture_output=True, text=True, check=False)
        return result.returncode == 0 and bool(result.stdout.strip()) and not result.stdout.lstrip().startswith("Z")

    def send(self, signum: int) -> None:
        try:
            if self.pidfd is not None:
                signal.pidfd_send_signal(self.pidfd, signum)
            elif self.running() and _process_identity(self.pid) == self.identity:
                # Platforms without pidfd retain the identity-checked POSIX
                # fallback. Never signal a known replacement or unknown PID.
                os.kill(self.pid, signum)
        except ProcessLookupError:
            pass


@contextlib.contextmanager
def _bind_managed_process(pid: int, identity_file: Path) -> Iterator[_ManagedProcess]:
    value = json.loads(identity_file.read_text())
    if (
        not isinstance(value, dict)
        or value.get("pid") != pid
        or not isinstance(value.get("identity"), str)
        or not value["identity"]
    ):
        raise ResourceError("invalid managed TLC owner identity")
    identity = value["identity"]
    pidfd = None
    try:
        if _process_identity(pid) != identity:
            raise ResourceError("managed TLC owner exited before cleanup binding")
        if hasattr(os, "pidfd_open") and hasattr(signal, "pidfd_send_signal"):
            with contextlib.suppress(OSError):
                pidfd = os.pidfd_open(pid)
        # Compare against the identity published by the owner itself, not an
        # identity first sampled after its PID could already have been reused.
        if _process_identity(pid) != identity:
            raise ResourceError("managed TLC owner changed during cleanup binding")
        yield _ManagedProcess(pid, identity, pidfd)
    finally:
        if pidfd is not None:
            os.close(pidfd)


def _terminate_managed_process(process: _ManagedProcess, grace_seconds: float = 5) -> None:
    process.send(signal.SIGTERM)
    deadline = time.monotonic() + grace_seconds
    while process.running() and time.monotonic() < deadline:
        time.sleep(OWNER_POLL_SECONDS)
    if process.running():
        process.send(signal.SIGKILL)
        deadline = time.monotonic() + 5
        while process.running() and time.monotonic() < deadline:
            time.sleep(OWNER_POLL_SECONDS)
    if process.running():
        raise ResourceError("managed TLC owner did not exit after termination")


def enforce_timeout(owner_pid: int, seconds: int, status_file: Path) -> bool:
    """Terminate the original owner at its deadline; return whether signalled."""
    if seconds < 1:
        raise ResourceError("TLC timeout must be a positive number of seconds")
    identity = _process_identity(owner_pid)
    if identity is None:
        raise ResourceError(f"cannot identify TLC timeout owner {owner_pid}")

    pidfd: int | None = None
    if hasattr(os, "pidfd_open"):
        with contextlib.suppress(OSError):
            pidfd = os.pidfd_open(owner_pid)
    if pidfd is not None and _process_identity(owner_pid) != identity:
        os.close(pidfd)
        raise ResourceError(f"TLC timeout owner {owner_pid} exited during watchdog startup")
    try:
        try:
            status_file.write_text("ready\n")
        except OSError as exc:
            raise ResourceError(f"cannot publish TLC timeout watchdog readiness: {exc}") from exc
        time.sleep(seconds)
        if pidfd is not None and hasattr(signal, "pidfd_send_signal"):
            with contextlib.suppress(OSError):
                status_file.write_text("timed-out\n")
            try:
                signal.pidfd_send_signal(pidfd, signal.SIGTERM)
            except ProcessLookupError:
                with contextlib.suppress(OSError):
                    status_file.write_text("owner-exited\n")
                return False
            return True

        # Without pidfd, fail safe unless the process identity is known and
        # still matches. Ledger cleanup treats an unavailable identity as live,
        # but a watchdog must never signal an unrelated reused PID.
        try:
            os.kill(owner_pid, 0)
        except (ProcessLookupError, PermissionError):
            return False
        if _process_identity(owner_pid) != identity:
            return False
        with contextlib.suppress(OSError):
            status_file.write_text("timed-out\n")
        if _process_identity(owner_pid) != identity:
            with contextlib.suppress(OSError):
                status_file.write_text("owner-exited\n")
            return False
        try:
            os.kill(owner_pid, signal.SIGTERM)
        except ProcessLookupError:
            with contextlib.suppress(OSError):
                status_file.write_text("owner-exited\n")
            return False
        return True
    finally:
        if pidfd is not None:
            os.close(pidfd)


def _build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    owner_parser = commands.add_parser("owner")
    owner_parser.add_argument("--heap", required=True)
    owner_parser.add_argument("--offheap", required=True)
    owner_parser.add_argument("--workers", required=True, type=int)
    owner_parser.add_argument("--workers-label", required=True)
    owner_parser.add_argument("--lease-file", required=True, type=Path)
    owner_parser.add_argument("--status-file", required=True, type=Path)
    owner_parser.add_argument("--report-file", required=True, type=Path)
    owner_parser.add_argument("--start-file", required=True, type=Path)
    owner_parser.add_argument("--stop-file", required=True, type=Path)
    owner_parser.add_argument("--parent-pid", required=True, type=int)
    owner_parser.add_argument("--identity-file", type=Path)
    owner_parser.add_argument("owner_command", nargs=argparse.REMAINDER)
    release_parser = commands.add_parser("release")
    release_parser.add_argument("--lease-file", required=True, type=Path)
    watchdog_parser = commands.add_parser("watchdog")
    watchdog_parser.add_argument("--pid", required=True, type=int)
    watchdog_parser.add_argument("--seconds", required=True, type=int)
    watchdog_parser.add_argument("--status-file", required=True, type=Path)
    managed_parser = commands.add_parser("stop-managed")
    managed_parser.add_argument("--pid", required=True, type=int)
    managed_parser.add_argument("--identity-file", required=True, type=Path)
    return parser


def main(argv: list[str] | None = None) -> int:
    args = _build_parser().parse_args(argv)
    try:
        if args.command == "release":
            release(args.lease_file)
            return 0
        if args.command == "watchdog":
            timed_out = enforce_timeout(args.pid, args.seconds, args.status_file)
            return 124 if timed_out else 0
        if args.command == "stop-managed":
            with _bind_managed_process(args.pid, args.identity_file) as process:
                _terminate_managed_process(process)
            return 0
        legacy = [name for name in LEGACY_ENV if name in os.environ]
        if legacy:
            renames = ", ".join(f"{name} -> SPECULAR_{name.removeprefix('SPECULA_')}" for name in legacy)
            raise ResourceError(f"Specula has been renamed to Specular; rename {renames}")
        owner_command = list(args.owner_command)
        if owner_command and owner_command[0] == "--":
            owner_command.pop(0)
        return run_owner(
            heap=parse_memory_size(args.heap),
            offheap=parse_memory_size(args.offheap),
            workers=args.workers,
            workers_label=args.workers_label,
            lease_file=args.lease_file,
            status_file=args.status_file,
            report_file=args.report_file,
            start_file=args.start_file,
            stop_file=args.stop_file,
            parent_pid=args.parent_pid,
            command=owner_command,
            identity_file=args.identity_file,
        )
    except (ResourceError, ValueError, OSError) as exc:
        message = f"TLC resource budget error: {exc}"
        if args.command == "owner":
            with contextlib.suppress(OSError):
                _publish_owner_status(args.status_file, args.report_file, "error", message)
        print(message, file=sys.stderr)
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
__SPECULAR_FILE_END__
cat > 'src/specular/tlc_tasks.py' <<'__SPECULAR_FILE_END__'
"""TLC task handles and waits, independent of an Agent's terminal sessions."""

from __future__ import annotations

import argparse
import asyncio
import contextlib
import fcntl
import json
import os
import re
import signal
import subprocess
import sys
import threading
import time
import uuid
from pathlib import Path
from typing import Any

if __package__ in (None, ""):
    sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

from specular.context_control import write_json

ROOT = Path(__file__).resolve().parents[2]
MAX_WAIT_SECONDS = 3600
# A task without a worker record is still starting for this long after its request.
START_GRACE_SECONDS = 30
OWNED_WAIT_POLL_SECONDS = 5
CLIENT_TIMEOUT_MS = (MAX_WAIT_SECONDS + 120) * 1000
# An MCP client that ends tool calls sooner than CLIENT_TIMEOUT_MS (Cursor CLI:
# a fixed 60 s) sets this in the server's environment, so each wait returns its
# normal wait_timeout result in time and the agent simply waits again.
WAIT_LIMIT_ENV = "SPECULAR_TLC_TOOL_WAIT_LIMIT"
_LAUNCHER_LOCKS: dict[tuple[Path, Path], tuple[Path, int]] = {}
_LOCK_GUARD = threading.Lock()
START_DESCRIPTION = (
    "Start TLC model checking or simulation in the background using Specular's resource-budgeted wrapper. "
    "Prefer this over starting java/tlc2.TLC in a shell. Returns a durable task ID, log paths, and waiting instructions. "
    "Pass wrapper options as separate arguments: -m heap (default 50G), -M offheap (200G), -w workers (auto), "
    "-t minutes (180); choose memory/workers within the run budget. Simulation: -S -n traces -p depth. "
    "Other options: -d depth, -k checkpoint minutes, -D check deadlocks, -C continue on errors, -A cdot, "
    "-j JSON trace path, -f simulation trace prefix. Do not pass -s, -c, or -o; logs are unique per task."
)
WAIT_DESCRIPTION = (
    "Wait inside the tool for TLC tasks returned by start_tlc; use this instead of repeated shell/status/log polling. "
    "The default waits up to one hour for any listed task to finish. Set mode=all to wait for all. "
    "Timeout or cancellation ends only this wait, not TLC; wait again with the same IDs. "
    "Returns process outcomes and evidence paths, not a verification verdict. Read logs to interpret counterexamples "
    "and coverage; a normal TLC time budget ending is not itself CI failure."
)


def _hold_lock(path: Path) -> int:
    descriptor = os.open(path, os.O_RDWR | os.O_CREAT | os.O_EXCL, 0o600)
    try:
        # Only the owner holds this descriptor, never its Agent/MCP/TLC children.
        os.set_inheritable(descriptor, False)
        fcntl.flock(descriptor, fcntl.LOCK_EX | fcntl.LOCK_NB)
        return descriptor
    except BaseException:
        os.close(descriptor)
        raise


def _lock_is_held(path: Path) -> bool:
    """Probe the shared inode, not a PID from another namespace."""
    try:
        descriptor = os.open(path, os.O_RDWR | getattr(os, "O_NOFOLLOW", 0))
    except FileNotFoundError:
        return False
    try:
        try:
            fcntl.flock(descriptor, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            return True
        return False
    finally:
        os.close(descriptor)


def _launcher_lock(work: Path, owner: Path) -> Path:
    key = (work.resolve(), owner.resolve())
    with _LOCK_GUARD:
        if key not in _LAUNCHER_LOCKS:
            directory = key[0] / ".tlc-tasks/owners"
            directory.mkdir(parents=True, exist_ok=True)
            path = directory / f"{uuid.uuid4().hex}.lock"
            _LAUNCHER_LOCKS[key] = (path, _hold_lock(path))
        return _LAUNCHER_LOCKS[key][0]


def prepare_environment(env: dict[str, str], log: Path, root: Path = ROOT) -> None:
    """Install run-local tool configuration; never change the user's Agent settings."""
    for key in list(env):
        if key.startswith("SPECULAR_TLC_TOOL_"):
            del env[key]
    python = root / "tools/tlc_tools/.venv/bin/python"
    if not python.is_file():
        print("WARNING: TLC task tools are not installed; run specular setup to enable them.", file=sys.stderr)
        return
    directory = Path(env["SPECULAR_WORK_DIR"]).resolve() / ".tlc-tasks"
    directory.mkdir(parents=True, exist_ok=True)
    tool_env = {
        key: value
        for key, value in env.items()
        if key
        in {
            "PATH",
            "JAVA_HOME",
            "JAVA_TOOL_OPTIONS",
            "TMPDIR",
            "TLC_STATE_DIR",
            "SPECULAR_RUN_DIR",
            "SPECULAR_WORK_DIR",
            "SPECULAR_STOP_GATE_WORK_DIR",
            "SPECULAR_TLC_MEMORY_LIMIT",
            "SPECULAR_TLC_WORKER_LIMIT",
            "SPECULAR_TLC_RESOURCE_DIR",
            "SPECULAR_TLC_SCOPE",
        }
    }
    tool_env.update(
        {
            "SPECULAR_ROOT": str(root),
            "SPECULAR_TLC_TOOL_OWNER": str(log.resolve()),
            "SPECULAR_TLC_TOOL_PARENT_LOCK": str(_launcher_lock(Path(env["SPECULAR_WORK_DIR"]), log)),
        }
    )
    entry = {"command": str(python), "args": [str(root / "tools/tlc_tools/mcp_server.py")], "env": tool_env}
    config_path = directory / f"connection-{uuid.uuid4().hex}.json"
    write_json(config_path, {"mcpServers": {"specular_tlc": entry}})
    env["SPECULAR_TLC_TOOL_CONFIG"] = str(config_path)
    env["SPECULAR_TLC_TOOL_JSON"] = json.dumps(
        {
            "mcpServers": {
                "specular_tlc": {
                    **entry,
                    "tools": ["*"],
                    "timeout": CLIENT_TIMEOUT_MS,
                }
            }
        }
    )
    env["SPECULAR_TLC_TOOL_CODEX"] = (
        "{command="
        + json.dumps(entry["command"])
        + ",args="
        + json.dumps(entry["args"])
        + ",env={"
        + ",".join(json.dumps(k) + "=" + json.dumps(v) for k, v in tool_env.items())
        + "},tool_timeout_sec="
        + str(CLIENT_TIMEOUT_MS // 1000)
        + "}"
    )
    env["SPECULAR_TLC_TOOL_PYTHON"] = str(python)
    env["SPECULAR_TLC_TOOL_EXTENSION"] = str(root / "tools/tlc_tools/pi-extension.js")
    # Pi invokes the same worker directly instead of using an MCP transport.
    env.update({k: v for k, v in tool_env.items() if k.startswith("SPECULAR_TLC_TOOL_")})


def tasks_root() -> Path:
    work = os.environ.get("SPECULAR_WORK_DIR")
    if not work:
        raise ValueError("TLC task tools require a Specular working directory.")
    return Path(work).resolve() / ".tlc-tasks" / "jobs"


def task_path(task_id: str) -> Path:
    if not re.fullmatch(r"[0-9a-f]{32}", task_id):
        raise ValueError("Invalid TLC task ID; use an ID returned by start_tlc.")
    path = tasks_root() / task_id
    if not (path / "request.json").is_file():
        raise ValueError(f"Unknown TLC task: {task_id}")
    return path


def status(task_id: str) -> dict[str, Any]:
    path = task_path(task_id)
    request = json.loads((path / "request.json").read_text())
    result = path / "result.json"
    if result.is_file():
        return dict(json.loads(result.read_text()))
    pid = path / "worker.json"
    state = "starting"
    if pid.is_file():
        state = "running" if _lock_is_held(path / "worker.lock") else "interrupted"
        # The result may have been committed between reading it and probing liveness.
        if result.is_file():
            return dict(json.loads(result.read_text()))
    elif time.time() - request["created_at"] > START_GRACE_SECONDS:
        state = "interrupted"
    return {
        "task_id": task_id,
        "status": state,
        "exit_code": None,
        "log_path": str(path / "tlc.log"),
        "launcher_log_path": str(path / "launcher.log"),
        "result_path": str(result),
    }


async def start_tlc(
    work_dir: str, spec_file: str, config_file: str, options: list[str] | None = None
) -> dict[str, Any]:
    work = Path(work_dir).resolve()
    allowed = Path(os.environ.get("SPECULAR_WORK_DIR", "")).resolve()
    if not work.is_relative_to(allowed) or not work.is_dir():
        raise ValueError("work_dir must be inside the Specular working directory.")
    for filename in (spec_file, config_file):
        file = (work / filename).resolve()
        if not file.is_relative_to(allowed) or not file.is_file():
            raise ValueError(f"Spec/config file is missing or outside the working directory: {filename}")
    arguments = list(options or [])
    flags = {"-S", "-D", "-C", "-A"}
    values = {"-m", "-M", "-w", "-t", "-d", "-k", "-j", "-n", "-f", "-p"}
    index = 0
    while index < len(arguments):
        option = arguments[index]
        if option in flags:
            index += 1
        elif option in values and index + 1 < len(arguments):
            if option == "-t" and not arguments[index + 1].isdigit():
                raise ValueError("TLC's time budget (-t) must be nonnegative minutes; 0 disables the deadline.")
            index += 2
        else:
            raise ValueError(f"Unsupported wrapper option: {option}. See start_tlc's tool description.")
    path = tasks_root() / uuid.uuid4().hex
    path.mkdir(parents=True)
    write_json(
        path / "request.json",
        {
            "work_dir": str(work),
            "spec_file": spec_file,
            "config_file": config_file,
            "options": arguments,
            "created_at": time.time(),
            "owner": os.environ.get("SPECULAR_TLC_TOOL_OWNER", ""),
        },
    )
    with (path / "worker.log").open("w") as log:
        process = subprocess.Popen(
            [sys.executable, str(Path(__file__).resolve()), "worker", str(path)],
            stdin=subprocess.DEVNULL,
            stdout=log,
            stderr=subprocess.STDOUT,
            start_new_session=True,
        )
    # Worker owns the long check. Reap this direct child without tying its life to this request.
    threading.Thread(target=process.wait, daemon=True).start()
    deadline = time.monotonic() + 2
    while not (path / "worker.json").exists() and process.poll() is None and time.monotonic() < deadline:
        await asyncio.sleep(0.05)
    result = status(path.name)
    if result["status"] in {"starting", "running"}:
        result["instruction"] = (
            f"TLC is running. Do independent work, or call wait_tlc(task_ids=['{path.name}']). Do not repeatedly poll shell sessions or logs."
        )
    return result


def _client_wait_limit() -> int:
    try:
        limit = int(os.environ.get(WAIT_LIMIT_ENV, ""))
    except ValueError:
        return MAX_WAIT_SECONDS
    return limit if 0 < limit < MAX_WAIT_SECONDS else MAX_WAIT_SECONDS


async def wait_tlc(task_ids: list[str], timeout_seconds: int = MAX_WAIT_SECONDS, mode: str = "any") -> dict[str, Any]:
    if not task_ids or mode not in {"any", "all"} or not 0 <= timeout_seconds <= MAX_WAIT_SECONDS:
        raise ValueError(
            f"Provide task IDs, mode any/all, and a wait timeout between 0 and {MAX_WAIT_SECONDS} seconds."
        )
    deadline = time.monotonic() + min(timeout_seconds, _client_wait_limit())
    while True:
        tasks = [status(task_id) for task_id in dict.fromkeys(task_ids)]
        terminal = [task["status"] not in {"starting", "running"} for task in tasks]
        if any(terminal) if mode == "any" else all(terminal):
            return {"outcome": "finished", "tasks": tasks}
        if time.monotonic() >= deadline:
            return {
                "outcome": "wait_timeout",
                "tasks": tasks,
                "instruction": "TLC continues with its original budget. Call wait_tlc again with the same task IDs; do not restart it.",
            }
        await asyncio.sleep(min(1, max(0, deadline - time.monotonic())))


def _stop_child(process: subprocess.Popen[bytes]) -> None:
    with contextlib.suppress(ProcessLookupError):
        os.killpg(process.pid, signal.SIGTERM)
    try:
        process.wait(timeout=5)
    except subprocess.TimeoutExpired:
        with contextlib.suppress(ProcessLookupError):
            os.killpg(process.pid, signal.SIGKILL)
        process.wait()


def worker(path: Path) -> None:
    request = json.loads((path / "request.json").read_text())
    worker_lock = _hold_lock(path / "worker.lock")
    # PID is diagnostic only; the lock is the cross-namespace liveness authority.
    write_json(path / "worker.json", {"pid": os.getpid()})
    stopped = False

    def interrupt(_signum: int, _frame: Any) -> None:
        nonlocal stopped
        stopped = True

    for sig in (signal.SIGTERM, signal.SIGINT, signal.SIGHUP):
        signal.signal(sig, interrupt)
    parent_lock = os.environ.get("SPECULAR_TLC_TOOL_PARENT_LOCK")
    result: dict[str, Any] = {
        "task_id": path.name,
        "status": "interrupted",
        "exit_code": None,
        "log_path": str(path / "tlc.log"),
        "launcher_log_path": str(path / "launcher.log"),
        "result_path": str(path / "result.json"),
    }
    process = None
    lifeline_write = None
    try:
        lifeline_read, lifeline_write = os.pipe()
        child_env = os.environ.copy()
        child_env["SPECULAR_TLC_TOOL_WORKER_LOCK"] = str(path / "worker.lock")
        child_env["SPECULAR_TLC_TOOL_STOP_FILE"] = str(path / "stop.json")
        child_env["SPECULAR_TLC_TOOL_LIFELINE_FD"] = str(lifeline_read)
        with (path / "launcher.log").open("w") as log:
            try:
                process = subprocess.Popen(
                    [
                        str(ROOT / "scripts/tlc/run_model_check.sh"),
                        "-s",
                        request["spec_file"],
                        "-c",
                        request["config_file"],
                        *request["options"],
                        "-o",
                        str(path / "tlc.log"),
                    ],
                    cwd=request["work_dir"],
                    stdin=subprocess.DEVNULL,
                    stdout=log,
                    stderr=subprocess.STDOUT,
                    start_new_session=True,
                    env=child_env,
                    # Only the read end reaches children. Worker exit must
                    # deliver EOF even if its wrapper and Java survive.
                    pass_fds=(lifeline_read,),
                )
            finally:
                os.close(lifeline_read)
            while process.poll() is None:
                if stopped or (path / "stop.json").exists() or (parent_lock and not _lock_is_held(Path(parent_lock))):
                    stopped = True
                    os.close(lifeline_write)
                    lifeline_write = None
                    _stop_child(process)
                    break
                time.sleep(0.2)
            # The independent guard can finish cleanup before this worker's
            # next poll. Cancellation is still an interruption, not an exit.
            stopped = (
                stopped or (path / "stop.json").exists() or bool(parent_lock and not _lock_is_held(Path(parent_lock)))
            )
            result.update(exit_code=process.returncode, status="interrupted" if stopped else "exited")
    except Exception as exc:
        result["error"] = str(exc)
    finally:
        try:
            if lifeline_write is not None:
                os.close(lifeline_write)
            if process is not None and process.poll() is None:
                _stop_child(process)
            result["finished_at"] = time.time()
            write_json(path / "result.json", result)
        finally:
            os.close(worker_lock)


def live_owned_tasks(work: Path, owner: Path) -> list[Path]:
    """Return this owner's unfinished tasks whose worker is running or still starting."""
    live = []
    for request_file in (work / ".tlc-tasks/jobs").glob("*/request.json"):
        path = request_file.parent
        try:
            request = json.loads(request_file.read_text())
            if request["owner"] != str(owner.resolve()) or (path / "result.json").exists():
                continue
            if (path / "worker.json").is_file():
                if not _lock_is_held(path / "worker.lock"):
                    continue
            elif time.time() - request["created_at"] > START_GRACE_SECONDS:
                continue
        except (OSError, ValueError, KeyError, TypeError):
            continue
        live.append(path)
    return live


def wait_owned_tasks(work: Path, owner: Path, timeout: float, cancel: threading.Event | None = None) -> list[Path]:
    """Let this owner's tasks end on their own budgets, for at most ``timeout`` seconds.

    Returns the tasks still running at the deadline, or when ``cancel`` is set.
    Waiting neither stops nor extends a task; the caller decides what to do with
    the ones left.
    """
    deadline = time.monotonic() + timeout
    while (live := live_owned_tasks(work, owner)) and (remaining := deadline - time.monotonic()) > 0:
        if cancel is None:
            time.sleep(min(OWNED_WAIT_POLL_SECONDS, remaining))
        elif cancel.wait(min(OWNED_WAIT_POLL_SECONDS, remaining)):
            break
    return live


def stop_owned_tasks(work: Path, owner: Path) -> None:
    """Use the existing phase teardown boundary, not a wait-call cancellation."""
    for request_file in (work / ".tlc-tasks/jobs").glob("*/request.json"):
        try:
            request = json.loads(request_file.read_text())
            if request["owner"] != str(owner.resolve()) or request_file.with_name("result.json").exists():
                continue
            write_json(request_file.with_name("stop.json"), {})
        except (OSError, ValueError, KeyError):
            continue
    with _LOCK_GUARD:
        lease = _LAUNCHER_LOCKS.pop((work.resolve(), owner.resolve()), None)
        if lease is not None:
            os.close(lease[1])


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("operation", choices=["worker", "start_tlc", "wait_tlc"])
    parser.add_argument("argument")
    args = parser.parse_args()
    if args.operation == "worker":
        worker(Path(args.argument))
    else:
        function = start_tlc if args.operation == "start_tlc" else wait_tlc
        print(json.dumps(asyncio.run(function(**json.loads(args.argument)))))


if __name__ == "__main__":
    main()
__SPECULAR_FILE_END__
cat > 'tools/cfa/PrintCFG.java' <<'__SPECULAR_FILE_END__'
import java.io.*;
import java.nio.file.Files;
import java.nio.file.Paths;
import tla2sany.drivers.SANY;
import tla2sany.modanalyzer.SpecObj;
import tla2sany.semantic.ModuleNode;
import CFG.SANYCFGBuilder;
import CFG.CFGFuncNode;

/**
 * Print CFG tree structure for a TLA+ specification
 */
public class PrintCFG {

    public static void main(String[] args) {
        if (args.length < 1) {
            System.err.println("Usage: java PrintCFG <input_file.tla>");
            System.exit(1);
        }

        String fileName = args[0];

        System.out.println("=================================");
        System.out.println("   Control Flow Graph (CFG)");
        System.out.println("=================================");
        System.out.println();

        try {
            // Step 1: Parse TLA+ file
            System.out.println("Parsing TLA+ file: " + fileName);
            SpecObj spec = new SpecObj(fileName);

            SANY.frontEndMain(spec, fileName, new PrintStream(new ByteArrayOutputStream()));

            if (spec.getErrorLevel() > 0) {
                System.err.println("Parse errors occurred");
                return;
            }

            // Step 2: Build CFG
            System.out.println("Building CFG...");
            SANYCFGBuilder builder = new SANYCFGBuilder();

            ModuleNode rootModule = spec.getRootModule();
            if (rootModule != null) {
                String sourceText = Files.readString(Paths.get(fileName));
                builder.buildCFG(rootModule, sourceText);
            }

            System.out.println("✓ CFG built successfully!");
            System.out.println();

            // Step 3: Print CFG tree structure
            if (builder.getCfgFuncNodes().isEmpty()) {
                System.out.println("No CFG functions built");
            } else {
                for (CFGFuncNode funcNode : builder.getCfgFuncNodes()) {
                    System.out.println("━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━");
                    System.out.println("Function: " + funcNode.getFuncName());
                    System.out.println("Parameters: " + funcNode.getParameters());
                    System.out.println("━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━");
                    System.out.println();
                    System.out.println(funcNode.getRoot().printTree());
                    System.out.println();
                }
            }

        } catch (Exception e) {
            System.err.println("ERROR: " + e.getMessage());
            e.printStackTrace();
        }
    }
}
__SPECULAR_FILE_END__
cat > 'tools/cfa/README.md' <<'__SPECULAR_FILE_END__'
# CFA: Control Flow Analysis for TLA+

CFA is a static analysis and transformation tool for TLA+ specifications, built on the SANY AST and a custom ANTLR4 grammar. It builds a control-flow graph (CFG) of each action — each statement is a code-block node, with edges for transfer and calling relationships — and checks or transforms the spec against TLA+'s atomic-action semantics:

1. **Single assignment** — within one action, a variable is assigned at most once.
2. **UNCHANGED requirement** — variables an action does not modify need an explicit `UNCHANGED`.
3. **State annotation** — expressions reading already-modified state must use the primed (`'`) value.

<img src="./images/CFA_example.png" alt="Control flow of an IF/THEN/ELSE block" width="300" />

## Role in the Specular pipeline

The pipeline uses CFA as the backend of the `spec_analyzer` MCP: its `run_vav_analysis` tool runs the `vav` algorithm (Variable Assignment Validation) to check that every action assigns or `UNCHANGED`s every declared variable in every branch. This catches missing and duplicate assignments that SANY and TLC do not report (see [tlaplus#677](https://github.com/tlaplus/tlaplus/issues/677)). Agents run it on generated specs before model checking (see `skills/tla-checking-workflow`).

## Build and run

`scripts/infra/setup.sh` builds CFA as part of setup. Manual build needs Java 21+, Maven, and `lib/tla2tools.jar`:

```bash
cd tools/cfa && mvn package -DskipTests
```

```bash
./run.sh <input.tla> <output.tla> [--algorithm all|sa|uc|ud|pc|vav] [--debug] [--show-tree]
```

| Algorithm | Purpose |
|-----------|---------|
| `vav` | Check only: report missing/duplicate variable assignments per action branch (the pipeline's entry point) |
| `sa` | Static analysis of variable modifications and dependencies (feeds the algorithms below) |
| `uc` | Insert `UNCHANGED` clauses at control-flow confluence points, only where necessary |
| `ud` | Rewrite reads of already-modified variables to their primed (`'`) form |
| `pc` | Process cutting: split actions with multiple assignments to one variable into sequences of atomic actions, managed by auxiliary `pc`/`stack` variables |
| `all` | Full transformation pipeline (default) |

## Standalone spec transformation

Beyond the `vav` check, CFA can rewrite a spec that violates atomic-action semantics into a TLC-accepted one (spec → CFG → transform → print). This powered Specular v1, which translated source code into TLA+ statement-by-statement and then repaired the result; it works on any input spec and does not depend on the rest of Specular.

A typical input problem — `electionElapsed` is assigned twice in one action:

```tla
tickHeartbeat(s) ==
    /\ electionElapsed' = [electionElapsed EXCEPT ![s] = electionElapsed[s] + 1]
    /\ IF electionElapsed'[s] >= 3
       THEN /\ electionElapsed' = [electionElapsed' EXCEPT ![s] = 0]
            /\ ...
       ELSE /\ UNCHANGED <<messages, leadTransferee>>
    /\ ...
```

Each transformation has a runnable example under [`input/example/`](./input/example):

- **Process cutting** (`pc`) — decomposes nested function calls and multi-assignment actions into independent atomic actions:

  <img src="./images/pc_example.png" alt="Process cutting example" width="800" />

  ```bash
  ./run.sh input/example/pc_example.tla output/pc_result.tla --algorithm pc
  ```

- **UNCHANGED convergence** (`uc`) — branches modify different variables; the algorithm adds the missing `UNCHANGED` clauses:

  <img src="./images/uc_example.png" alt="UNCHANGED convergence example" width="600" />

  ```bash
  ./run.sh input/example/uc_example.tla output/uc_result.tla --algorithm uc
  ```

- **Variable state update** (`ud`) — chained dependencies on modified variables get correct current- vs next-state annotations:

  <img src="./images/ud_example.png" alt="Variable state update example" width="500" />

  ```bash
  ./run.sh input/example/ud_example.tla output/ud_result.tla --algorithm ud
  ```

## Implementation

- Grammar: [`src/main/java/grammar/`](./src/main/java/grammar) (ANTLR4, disambiguated from the *Specifying Systems* grammar), with an indentation-sensitive lexer base in [`src/main/java/parser/TLAPlusLexerBase.java`](./src/main/java/parser/TLAPlusLexerBase.java)
- CFG construction on the SANY AST: [`src/main/java/CFG/SANYCFGBuilder.java`](./src/main/java/CFG/SANYCFGBuilder.java); transformation algorithms and the `vav` checker ([`VAVAnalyzer.java`](./src/main/java/CFG/VAVAnalyzer.java)) live in [`src/main/java/CFG/`](./src/main/java/CFG)
- TLA+ output printer: [`src/main/java/printer/`](./src/main/java/printer)
- CLI entry point: `CFG.SANYTransformerCli`, wrapped by [`run.sh`](./run.sh)
__SPECULAR_FILE_END__
cat > 'tools/cfa/pom.xml' <<'__SPECULAR_FILE_END__'
<?xml version="1.0" encoding="UTF-8"?>
<project xmlns="http://maven.apache.org/POM/4.0.0"
         xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance"
         xsi:schemaLocation="http://maven.apache.org/POM/4.0.0 http://maven.apache.org/xsd/maven-4.0.0.xsd">
    <modelVersion>4.0.0</modelVersion>

    <groupId>com.tlaplus</groupId>
    <artifactId>tlaplus-parser</artifactId>
    <version>1.0-SNAPSHOT</version>

    <properties>
        <maven.compiler.source>11</maven.compiler.source>
        <maven.compiler.target>11</maven.compiler.target>
        <antlr4.version>4.13.1</antlr4.version>
        <project.build.sourceEncoding>UTF-8</project.build.sourceEncoding>
    </properties>

   <dependencies>
       <!-- ==================================================================== -->
       <!-- MODIFICATION 1: Removed <scope>test</scope> from antlr4 dependency   -->
       <!-- This ensures the ANTLR tool is available for the build process.      -->
       <!-- ==================================================================== -->
       <dependency>
           <groupId>org.antlr</groupId>
           <artifactId>antlr4</artifactId>
           <version>${antlr4.version}</version>
       </dependency>
       
       <dependency>
           <groupId>org.antlr</groupId>
           <artifactId>antlr4-runtime</artifactId>
           <version>${antlr4.version}</version>
       </dependency>
       
       <dependency>
           <groupId>junit</groupId>
           <artifactId>junit</artifactId>
           <version>4.13.2</version>
           <scope>test</scope> <!-- JUnit is correctly scoped to 'test' -->
       </dependency>
       
       <!-- TLA2tools for SANY parser -->
       <dependency>
           <groupId>org.tlaplus</groupId>
           <artifactId>tla2tools</artifactId>
           <version>1.0</version>
           <scope>system</scope>
           <systemPath>${basedir}/../../lib/tla2tools.jar</systemPath>
       </dependency>
   </dependencies>

<build>
    <plugins>
        <!-- Your existing antlr4-maven-plugin remains unchanged. It's correct. -->
        <plugin>
            <groupId>org.antlr</groupId>
            <artifactId>antlr4-maven-plugin</artifactId>
            <version>${antlr4.version}</version>
            <configuration>
                <!-- Assuming your .g4 files are in src/main/java/grammar -->
                <!-- If they are in another location, please update this path. -->
                <sourceDirectory>${basedir}/src/main/java/grammar</sourceDirectory>
                <outputDirectory>${project.build.directory}/generated-sources/antlr4</outputDirectory>
                <listener>true</listener>
                <treatWarningsAsErrors>true</treatWarningsAsErrors>
                <arguments>
                    <argument>-visitor</argument>
                </arguments>
                <!-- Let's specify the package for the generated sources -->
                <packageName>parser.antlr</packageName>
            </configuration>
            <executions>
                <execution>
                    <id>generate-antlr-sources</id>
                    <phase>generate-sources</phase>
                    <goals>
                        <goal>antlr4</goal>
                    </goals>
                </execution>
            </executions>
        </plugin>
        
        <!-- Your existing maven-compiler-plugin remains unchanged. It's correct. -->
        <plugin>
            <groupId>org.apache.maven.plugins</groupId>
            <artifactId>maven-compiler-plugin</artifactId>
            <version>3.8.1</version>
            <configuration>
                <source>${maven.compiler.source}</source>
                <target>${maven.compiler.target}</target>
                <encoding>${project.build.sourceEncoding}</encoding>
            </configuration>
        </plugin>

        <!-- ==================================================================== -->
        <!-- MODIFICATION 2: Added maven-assembly-plugin to create a runnable JAR  -->
        <!-- This is the key change to make your project a distributable tool.    -->
        <!-- ==================================================================== -->
        <plugin>
            <groupId>org.apache.maven.plugins</groupId>
            <artifactId>maven-assembly-plugin</artifactId>
            <version>3.6.0</version> <!-- Using a recent version -->
            <configuration>
                <archive>
                    <manifest>
                        <!-- IMPORTANT: Replace 'parser.CfaTransformerCli' with the -->
                        <!-- fully qualified name of your main class if it's different. -->
                        <mainClass>CFG.SANYTransformerCli</mainClass>
                    </manifest>
                </archive>
                <descriptorRefs>
                    <descriptorRef>jar-with-dependencies</descriptorRef>
                </descriptorRefs>
            </configuration>
            <executions>
                <execution>
                    <id>make-assembly</id> <!-- this is used for inheritance merges -->
                    <phase>package</phase> <!-- bind to the packaging phase -->
                    <goals>
                        <goal>single</goal>
                    </goals>
                </execution>
            </executions>
        </plugin>
    </plugins>
</build>
</project>
__SPECULAR_FILE_END__
cat > 'tools/cfa/run.sh' <<'__SPECULAR_FILE_END__'
#!/bin/bash
#
# This script builds and runs the Phase 2: CFA Transformation tool.
# It takes an input TLA+ spec file and outputs a transformed TLA+ spec file.
# Optionally supports --show-tree parameter to display parse tree GUI.
#

# Exit immediately if a command exits with a non-zero status.
set -e

# --- 1. Parse Arguments ---
SHOW_TREE=false
ALGORITHM="all"
DEBUG_MODE=false
INPUT_FILE=""
OUTPUT_FILE=""

# Parse command line arguments
while [[ $# -gt 0 ]]; do
    case $1 in
        --show-tree|-show-tree)
            SHOW_TREE=true
            shift
            ;;
        --debug|-debug)
            DEBUG_MODE=true
            shift
            ;;
        --algorithm|-algorithm)
            if [[ -n "$2" && "$2" != --* ]]; then
                ALGORITHM="$2"
                shift 2
            else
                echo "ERROR: --algorithm requires a value"
                exit 1
            fi
            ;;
        *)
            if [ -z "$INPUT_FILE" ]; then
                INPUT_FILE="$1"
            elif [ -z "$OUTPUT_FILE" ]; then
                OUTPUT_FILE="$1"
            fi
            shift
            ;;
    esac
done

# --- 2. Argument Validation ---
if [ -z "$INPUT_FILE" ] || [ -z "$OUTPUT_FILE" ]; then
    echo "ERROR: Invalid number of arguments."
    echo "Usage: ./run.sh <input_file.tla> <output_file.tla> [--show-tree] [--algorithm <algorithm>] [--debug]"
    echo "       ./run.sh --show-tree <input_file.tla> <output_file.tla>"
    echo "       ./run.sh --algorithm sa <input_file.tla> <output_file.tla>"
    echo "       ./run.sh --algorithm pc <input_file.tla> <output_file.tla>"
    echo "       ./run.sh --debug <input_file.tla> <output_file.tla>"
    echo ""
    echo "Algorithm options:"
    echo "  --algorithm all    Run all algorithms (default)"
    echo "  --algorithm sa     Run static analysis only"
    echo "  --algorithm uc     Run unchanged variable analysis only"
    echo "  --algorithm ud     Run undefined variable analysis only"
    echo "  --algorithm pc     Run process cutting analysis only"
    echo "  --algorithm vav    Variable Assignment Validation - check for missing/duplicate assignments"
    echo ""
    echo "Debug options:"
    echo "  --debug            Print IN/OUT variables for each statement (for debugging)"
    exit 1
fi

# Validate algorithm parameter
case "$ALGORITHM" in
    all|sa|uc|ud|pc|vav)
        ;;
    *)
        echo "ERROR: Invalid algorithm: $ALGORITHM"
        echo "Valid algorithms: all, sa, uc, ud, pc, vav"
        exit 1
        ;;
esac

# Create output directory if it doesn't exist
mkdir -p "$(dirname "$OUTPUT_FILE")"

# Check script execution permission
if [ ! -x "$0" ]; then
    echo "Setting execution permission for the script..."
    chmod +x "$0"
fi

# Check if input file exists
if [ ! -f "$INPUT_FILE" ]; then
    echo "Error: Input file '$INPUT_FILE' does not exist"
    exit 1
fi

# --- 3. Path and Tool Setup ---
# Find the directory where this script is located. This is robust.
SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" &> /dev/null && pwd)
PROJECT_ROOT=$(cd "$SCRIPT_DIR/../.." && pwd) # Resolve to absolute project root

echo "=== [Phase 2] Starting CFA Transformation ==="
echo "Script directory: $SCRIPT_DIR"
echo "Input file: $INPUT_FILE"
echo "Output file: $OUTPUT_FILE"
echo "Algorithm: $ALGORITHM"
if [ "$SHOW_TREE" = true ]; then
    echo "Parse tree GUI will be displayed"
fi
if [ "$DEBUG_MODE" = true ]; then
    echo "Debug mode enabled: IN/OUT variables will be printed"
fi

# --- 4. Build the Java Project with Maven ---
echo "Building the Java project with Maven... (this may take a moment)"
# We run maven from within the script's directory to ensure it finds pom.xml
# The ( ) creates a subshell, so the 'cd' doesn't affect the rest of the script.
(cd "$SCRIPT_DIR" && mvn package -DskipTests)

# Check if Maven build was successful
if [ $? -ne 0 ]; then
    echo "Error: Maven build failed"
    exit 1
fi

# --- 5. Find the JARs ---
# The JAR file is usually in the 'target' directory. We find it dynamically.
JAR_FILE=$(find "$SCRIPT_DIR/target" -name "*-jar-with-dependencies.jar" | head -n 1)

if [ -z "$JAR_FILE" ]; then
    echo "ERROR: Executable JAR file not found. The Maven build might have failed."
    echo "Please check for a '*-jar-with-dependencies.jar' file in the '$SCRIPT_DIR/target' directory."
    exit 1
fi
echo "Found executable JAR: $JAR_FILE"

# The tla2tools.jar is also needed, should be in lib/tla2tools.jar
TLA2TOOLS_JAR="$PROJECT_ROOT/lib/tla2tools.jar"

if [ ! -f "$TLA2TOOLS_JAR" ]; then
    echo "ERROR: TLA2Tools JAR file not found. Please run scripts/infra/setup.sh."
    exit 1
fi
echo "Found TLA2Tools JAR: $TLA2TOOLS_JAR"

# --- 6. Run the Java Application ---
echo "Running the CFA transformation logic..."

# Build Java command with optional parameters
JAVA_ARGS=()
if [ "$SHOW_TREE" = true ]; then
    JAVA_ARGS+=(--show-tree)
fi
if [ "$DEBUG_MODE" = true ]; then
    JAVA_ARGS+=(--debug)
fi
if [ "$ALGORITHM" != "all" ]; then
    JAVA_ARGS+=(--algorithm "$ALGORITHM")
fi
JAVA_ARGS+=("$INPUT_FILE" "$OUTPUT_FILE")

java -cp "$TLA2TOOLS_JAR:$JAR_FILE" CFG.SANYTransformerCli "${JAVA_ARGS[@]}"

# Check if transformation was successful
if [ $? -ne 0 ]; then
    echo "Error: CFA transformation failed"
    exit 1
fi

echo "=== [Phase 2] CFA Transformation successful. ==="
echo "Output written to: $OUTPUT_FILE"
__SPECULAR_FILE_END__
cat > 'tools/cfa/src/main/java/CFG/CFGCALLEdge.java' <<'__SPECULAR_FILE_END__'
package CFG;

public class CFGCALLEdge {
    private CFGStmtNode source;  // Call point
    private CFGFuncNode sourceFunc;  // Function containing call point
    private CFGFuncNode target;  // Called function
    private String[] arguments;  // Call arguments
    private String returnTarget; // Return value assignment target

    public CFGCALLEdge(CFGStmtNode source, CFGFuncNode sourceFunc, CFGFuncNode target, String[] arguments, String returnTarget) {
        this.source = source;
        this.sourceFunc = sourceFunc;
        this.target = target;
        this.arguments = arguments;
        this.returnTarget = returnTarget;
    }

    public CFGStmtNode getSource() {
        return source;
    }

    public CFGFuncNode getSourceFunc() {
        return sourceFunc;
    }

    public CFGFuncNode getTarget() {
        return target;
    }

    public String[] getArguments() {
        return arguments;
    }

    public String getReturnTarget() {
        return returnTarget;
    }

    public void setSource(CFGStmtNode source) {
        this.source = source;
    }

    public void setSourceFunc(CFGFuncNode sourceFunc) {
        this.sourceFunc = sourceFunc;
    }

    public void setTarget(CFGFuncNode target) {
        this.target = target;
    }

    public void setArguments(String[] arguments) {
        this.arguments = arguments;
    }

    public void setReturnTarget(String returnTarget) {
        this.returnTarget = returnTarget;
    }
}
__SPECULAR_FILE_END__
cat > 'tools/cfa/src/main/java/CFG/CFGCALLGraph.java' <<'__SPECULAR_FILE_END__'
package CFG;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.HashSet;
import java.util.LinkedList;
import java.util.List;
import java.util.Map;
import java.util.Queue;
import java.util.Set;


public class CFGCALLGraph {

    // funcNodes includes all actions, funcNames only includes the first function name of undivided and divided functions
    private List<String> variables; 
    private List<String> constants;
    private List<CFGCALLEdge> callEdges;
    private List<CFGFuncNode> funcNodes;
    private Set<String> funcNames;
    // Map to store alias definitions: key is the alias name, value is the list of original variable names
    private Map<String, List<String>> aliasMap;

    public CFGCALLGraph(List<CFGFuncNode> FuncNodes, List<String> variables, List<String> constants) {
        this.funcNodes = FuncNodes;
        this.callEdges = new ArrayList<>();
        this.funcNames = setupFuncNames();
        this.variables = variables;
        this.constants = constants;
        this.aliasMap = new HashMap<>();
    }

    public List<String> getVariables() {
        return variables;
    }

    public void addVariable(String variable) {
        if (!variables.contains(variable)) {
            variables.add(variable);
        }
    }

    public List<CFGCALLEdge> getCallEdges() {
        return callEdges;
    }

    public List<String> getConstants() {
        return constants;
    }

    public Map<String, List<String>> getAliasMap() {
        return aliasMap;
    }

    public void addAlias(String alias, List<String> originalVars) {
        aliasMap.put(alias, originalVars);
    }

    public List<String> getOriginalVars(String alias) {
        return aliasMap.get(alias);
    }

    public boolean isAlias(String varName) {
        return aliasMap.containsKey(varName);
    }

    /**
     * Parse alias definitions from function nodes
     * In TLA+, alias definitions are at function level: funcname is the alias, 
     * and the first statement contains <<var1, var2, ...>>
     */
    private void parseAliasDefinitions() {
        for (CFGFuncNode funcNode : funcNodes) {
            String funcName = funcNode.getFuncName();
            CFGStmtNode root = funcNode.getRoot();
            
            // Check if this function is an alias definition
            if (root != null && root.getChildren() != null && !root.getChildren().isEmpty()) {
                CFGStmtNode firstStmt = root.getChildren().get(0);
                String content = firstStmt.getContent();
                
                // Check if the content matches alias pattern: <<var1, var2, ...>>
                if (content != null && content.trim().matches("^<<.*>>$")) {
                    List<String> originalVars = parseVariableList(content.trim());
                    if (!originalVars.isEmpty()) {
                        addAlias(funcName, originalVars);
                    }
                }
            }
        }
    }
    


    /**
     * Parse variable list from content like <<var1, var2, ...>>
     * @param content The content to parse
     * @return List of variable names
     */
    private List<String> parseVariableList(String content) {
        List<String> result = new ArrayList<>();
        
        // Remove << and >> brackets
        String innerContent = content.substring(2, content.length() - 2).trim();
        
        // Split by comma and clean up
        String[] vars = innerContent.split(",");
        for (String var : vars) {
            String cleanVar = var.trim();
            if (!cleanVar.isEmpty()) {
                result.add(cleanVar);
            }
        }
        
        return result;
    }

    /**
     * Build alias mappings by parsing function-level alias definitions
     * This method is automatically called after CFG construction in buildCallGraph()
     */
    public void buildAliasMap() {
        // Clear existing alias mappings
        aliasMap.clear();
        
        // Parse alias definitions from function nodes
        parseAliasDefinitions();
        
        // Resolve all aliases recursively
        resolveAllAliases();
    }

    /**
     * Resolve all aliases recursively and validate variables
     */
    private void resolveAllAliases() {
        // Keep resolving until no more changes
        boolean changed = true;
        int maxIterations = 100; // Prevent infinite loops
        int iterations = 0;
        
        while (changed && iterations < maxIterations) {
            changed = false;
            iterations++;
            
            // Create a copy of current alias map to avoid concurrent modification
            Map<String, List<String>> currentAliases = new HashMap<>(aliasMap);
            
            for (Map.Entry<String, List<String>> entry : currentAliases.entrySet()) {
                String aliasName = entry.getKey();
                List<String> originalVars = entry.getValue();
                List<String> resolvedVars = new ArrayList<>();
                
                for (String var : originalVars) {
                    if (isAlias(var)) {
                        // Recursive resolution
                        List<String> subVars = aliasMap.get(var);
                        if (subVars != null) {
                            resolvedVars.addAll(subVars);
                            changed = true;
                        } else {
                            resolvedVars.add(var);
                        }
                    } else {
                        resolvedVars.add(var);
                    }
                }
                
                // Update the alias map with resolved variables
                if (changed) {
                    aliasMap.put(aliasName, resolvedVars);
                }
            }
        }
        
        if (iterations >= maxIterations) {
            throw new RuntimeException("Circular alias dependencies detected or too many alias levels");
        }
        
        // Validate that all resolved variables exist in the variables list
        validateAliasVariables();
    }

    /**
     * Validate that all variables in aliases exist in the variables list
     */
    private void validateAliasVariables() {
        Set<String> variableSet = new HashSet<>(variables);
        
        for (Map.Entry<String, List<String>> entry : aliasMap.entrySet()) {
            String aliasName = entry.getKey();
            List<String> resolvedVars = entry.getValue();
            
            for (String var : resolvedVars) {
                if (!variableSet.contains(var)) {
                    throw new RuntimeException("Variable '" + var + "' in alias '" + aliasName + "' is not defined in variables list");
                }
            }
        }
    }

    /**
     * Parse alias definitions from statement content
     * Format: var == <<var1, var2, ...>>
     * @param content The statement content to parse
     */
    private void parseAliasDefinitions(String content) {
        // This method is now deprecated - keeping for backward compatibility
        // Actual alias parsing is done at function level in parseAliasDefinitions()
    }

    private Set<String> setupFuncNames(){
        Set<String> funcnames = new HashSet<>();
        for (CFGFuncNode funcNode : getAllFuncNodes()) {
            funcnames.add(funcNode.getFuncName());
        }
        return funcnames;
    }

    public Set<String> getFuncNames() {
        return this.funcNames;
    }

    public void addCallEdge(CFGCALLEdge callEdge) {
        this.callEdges.add(callEdge);
    }

    public void deleteCallEdge(CFGCALLEdge callEdge) {
        this.callEdges.remove(callEdge);
    }   

    public void buildCallGraph() {
        buildCallGraph(false);
    }
    
    public void buildCallGraph(boolean debugMode) {
        callEdges.clear();
        for (CFGFuncNode funcNode : getAllFuncNodes()) {
            // Skip alias-only functions from call graph construction
            if (funcNode.isAliasOnly()) {
                continue;
            }
            
            // Use HashSet to record visited nodes to avoid repeated traversal
            Set<CFGStmtNode> visited = new java.util.HashSet<>();
            
            // Start depth-first traversal from root node
            traverseStmtNode(funcNode.getRoot(), funcNode, visited);
        }
        
        // Automatically build alias mappings after CFG construction
        buildAliasMap();
        initializeInvocationKinds();
        
        if (debugMode) {
            printAliasMap();
        }
    }

    private void traverseStmtNode(CFGStmtNode stmtNode, CFGFuncNode funcNode, Set<CFGStmtNode> visited) {
        if (stmtNode == null || visited.contains(stmtNode)) {
            return;
        }
        visited.add(stmtNode);
        // Get current statement content
        String content = stmtNode.getContent();

        // Remove string literals from content before matching function names
        // This prevents matching function names inside strings like "AddNewServer"
        String contentWithoutStrings = removeStringLiterals(content);

        // Traverse all function names for matching
        for (String funcName : funcNames) {
            // (Recommended) Escape funcName to prevent it from containing regular expression meta characters
            String quotedFuncName = java.util.regex.Pattern.quote(funcName);

            // Build core regular expression pattern - function name cannot be alphanumeric underscore
            String innerPatternString = "(?<![\\w_])" + quotedFuncName + "(?![\\w_])";

            java.util.regex.Pattern compiledPattern = java.util.regex.Pattern.compile(innerPatternString);
            java.util.regex.Matcher matcher = compiledPattern.matcher(contentWithoutStrings);

            // Use matcher.find() to find matching
            if (matcher.find()) {
                // Find corresponding target function node
                CFGFuncNode targetFunc = null;
                for (CFGFuncNode fn : getAllFuncNodes()) {
                    if (fn.getFuncName().equals(funcName)) { // Compare original funcName
                        targetFunc = fn;
                        break;
                    }
                }
                
                if (targetFunc != null && !targetFunc.isAliasOnly()) {
                    // Create new call edge (only for non-alias functions)
                    CFGCALLEdge callEdge = new CFGCALLEdge(stmtNode, funcNode, targetFunc, new String[0], null);
                    addCallEdge(callEdge);

                    // Only set to CALL if node type is not already a structured control flow type
                    // Preserve IF_ELSE, CASE, LET, etc. types even if they contain function calls
                    CFGStmtNode.StmtType originalType = stmtNode.getType();
                    if (!isStructuredControlFlowType(originalType)) {
                        stmtNode.setType(CFGStmtNode.StmtType.CALL);
                    } else {
                        if (stmtNode.getContent() != null && stmtNode.getContent().contains("canVote")) {
                            System.err.println("DEBUG: Preserving type " + originalType + " for canVote node (not changing to CALL)");
                        }
                    }
                }
            }
        }
        
        // Recurs
        if (stmtNode.getChildren() != null) {
            for (CFGStmtNode child : stmtNode.getChildren()) {
                traverseStmtNode(child, funcNode, visited);
            }
        }
    }

    /**
     * Check if the given type is a structured control flow type that should not be overridden to CALL
     */
    private boolean isStructuredControlFlowType(CFGStmtNode.StmtType type) {
        return type == CFGStmtNode.StmtType.IF_ELSE ||
               type == CFGStmtNode.StmtType.CASE ||
               type == CFGStmtNode.StmtType.LET ||
               type == CFGStmtNode.StmtType.EXISTS ||
               type == CFGStmtNode.StmtType.FORALL ||
               type == CFGStmtNode.StmtType.CHOOSE ||
               type == CFGStmtNode.StmtType.DISJUNCTION;
    }

    /**
     * Remove string literals from content to prevent matching function names inside strings.
     * E.g., change.action = "AddNewServer" should not match AddNewServer as a function call.
     */
    private String removeStringLiterals(String content) {
        if (content == null) {
            return "";
        }
        // Replace all double-quoted strings with empty string
        // This handles strings like "AddNewServer", "RemoveServer", etc.
        return content.replaceAll("\"[^\"]*\"", "");
    }

    private void initializeInvocationKinds() {
        for (CFGFuncNode funcNode : getAllFuncNodes()) {
            if (funcNode.isAliasOnly()) {
                continue;
            }
            funcNode.setInvocationKind(CFGFuncNode.InvocationKind.ENTRY);
        }
        for (CFGCALLEdge edge : callEdges) {
            CFGFuncNode target = edge.getTarget();
            if (target != null && !target.isAliasOnly()) {
                target.setInvocationKind(CFGFuncNode.InvocationKind.CALLED);
            }
        }
    }
    // Get topological sort of function nodes (BFS)
    public List<CFGFuncNode> getTopologicalSort() {
        // Create in-degree table
        Map<CFGFuncNode, Integer> inDegree = new HashMap<>();
        // Create adjacency table
        Map<CFGFuncNode, List<CFGFuncNode>> adjList = new HashMap<>();
        
        // Initialize in-degree table and adjacency table (exclude alias-only functions)
        for (CFGFuncNode node : getAllFuncNodes()) {
            if (!node.isAliasOnly()) {
                inDegree.put(node, 0);
                adjList.put(node, new ArrayList<>());
            }
        }
        
        // Build in-degree table and adjacency table, ignoring self-recursive calls and alias-only functions
        for (CFGCALLEdge edge : callEdges) {
            CFGFuncNode source = edge.getSourceFunc();
            CFGFuncNode target = edge.getTarget();
            
            // Ignore self-recursive calls (source calling itself)
            // Also ignore edges involving alias-only functions
            if (!source.equals(target) && !source.isAliasOnly() && !target.isAliasOnly()) {
                adjList.get(source).add(target);
                inDegree.put(target, inDegree.get(target) + 1);
            }
        }
        
        // Create queue, add nodes with in-degree 0 to queue
        Queue<CFGFuncNode> queue = new LinkedList<>();
        for (Map.Entry<CFGFuncNode, Integer> entry : inDegree.entrySet()) {
            if (entry.getValue() == 0) {
                queue.offer(entry.getKey());
            }
        }
        
        // List to store results
        List<CFGFuncNode> result = new ArrayList<>();
        
        // BFS traversal
        while (!queue.isEmpty()) {
            CFGFuncNode current = queue.poll();
            result.add(current);
            
            // Traverse all adjacent nodes of current node
            for (CFGFuncNode neighbor : adjList.get(current)) {
                // Decrease in-degree of adjacent node
                inDegree.put(neighbor, inDegree.get(neighbor) - 1);
                // If in-degree becomes 0, add to queue
                if (inDegree.get(neighbor) == 0) {
                    queue.offer(neighbor);
                }
            }
        }
        // Print topological sort result
        //  System.out.println("Topological Sort:");
        // for (CFGFuncNode node : result) {
        //     System.out.println(node.getFuncName());
        // }
        
        return result;
    }

    public List<CFGStmtNode> getStmtNodes() {
        List<CFGStmtNode> result = new ArrayList<>();
        List<CFGStmtNode> stmtNodes = new ArrayList<>();
        for (CFGFuncNode funcNode : getAllFuncNodes()) {
            stmtNodes.add(funcNode.getRoot());
        }
        while (stmtNodes.size() > 0) {
            CFGStmtNode stmtNode = stmtNodes.remove(0);
            result.add(stmtNode);
            if (stmtNode.getChildren() != null) {
                stmtNodes.addAll(stmtNode.getChildren());
            }
        }
        return result;
    }

    public List<CFGFuncNode> getTargetFunc(CFGStmtNode stmtNode) {
        List<CFGFuncNode> targetFunc = new ArrayList<>();
        for (CFGCALLEdge edge : callEdges) {
            if (edge.getSource() == stmtNode) {
                targetFunc.add(edge.getTarget());
            }
        }
        return targetFunc;
    }

    public void addFuncNode(CFGFuncNode funcNode) {
        getAllFuncNodes().add(funcNode);
    }

    public void addFuncName(String funcName) {
        funcNames.add(funcName);
    }

    /**
     * Get function nodes for analysis (excludes alias-only functions by default)
     * This is the main method used by analysis components
     * @return List of function nodes excluding alias-only functions
     */
    public List<CFGFuncNode> getFuncNodes() {
        List<CFGFuncNode> result = new ArrayList<>();
        for (CFGFuncNode funcNode : funcNodes) {
            if (!funcNode.isAliasOnly()) {
                result.add(funcNode);
            }
        }
        return result;
    }

    /**
     * Get ALL function nodes including alias-only functions
     * Use this only when you specifically need alias functions
     * @return List of all function nodes including alias-only functions
     */
    public List<CFGFuncNode> getAllFuncNodes() {
        return funcNodes;
    }

    /**
     * Get only alias-only function nodes
     * @return List of alias-only function nodes
     */
    public List<CFGFuncNode> getAliasFuncNodes() {
        List<CFGFuncNode> result = new ArrayList<>();
        for (CFGFuncNode funcNode : funcNodes) {
            if (funcNode.isAliasOnly()) {
                result.add(funcNode);
            }
        }
        return result;
    }

    public CFGFuncNode getFuncNode(String funcName) {
        for (CFGFuncNode funcNode : funcNodes) {
            if (funcNode.getFuncName().equals(funcName)) {
                return funcNode;
            }
        }
        return null;
    }

    public List<CFGCALLEdge> getCallEdgesFromStmt(CFGStmtNode stmtNode){
        List<CFGCALLEdge> result = new ArrayList<>();
        for (CFGCALLEdge edge : callEdges){
            if (edge.getSource() == stmtNode){
                result.add(edge);
            }
        }
        return result;
    }

    /**
     * Resolve aliases in a given variable name
     * If the variable is an alias, return the original variables
     * Otherwise, return a list containing the original variable name
     * @param varName The variable name to resolve
     * @return List of original variable names
     */
    public List<String> resolveAlias(String varName) {
        if (isAlias(varName)) {
            return new ArrayList<>(getOriginalVars(varName));
        } else {
            List<String> result = new ArrayList<>();
            result.add(varName);
            return result;
        }
    }

    /**
     * Get all aliases that contain a specific original variable
     * @param originalVar The original variable name
     * @return List of alias names that contain this original variable
     */
    public List<String> getAliasesContaining(String originalVar) {
        List<String> result = new ArrayList<>();
        for (Map.Entry<String, List<String>> entry : aliasMap.entrySet()) {
            if (entry.getValue().contains(originalVar)) {
                result.add(entry.getKey());
            }
        }
        return result;
    }

    /**
     * Print alias mappings for debugging
     * This method prints all alias definitions and their resolved variables
     */
    public void printAliasMap() {
        System.out.println("=== Alias Mappings ===");
        if (aliasMap.isEmpty()) {
            System.out.println("No aliases found.");
            return;
        }
        
        for (Map.Entry<String, List<String>> entry : aliasMap.entrySet()) {
            String aliasName = entry.getKey();
            List<String> resolvedVars = entry.getValue();
            
            System.out.println("Alias: " + aliasName);
            System.out.print("  -> Variables: ");
            for (int i = 0; i < resolvedVars.size(); i++) {
                System.out.print(resolvedVars.get(i));
                if (i < resolvedVars.size() - 1) {
                    System.out.print(", ");
                }
            }
            System.out.println();
        }
        System.out.println("=== End of Alias Mappings ===");
    }

    /**
     * Print detailed alias parsing information for debugging
     * This method shows the parsing process step by step
     */
    public void printAliasParsingDetails() {
        System.out.println("=== Alias Parsing Details ===");
        
        for (CFGFuncNode funcNode : funcNodes) {
            String funcName = funcNode.getFuncName();
            CFGStmtNode root = funcNode.getRoot();
            
            System.out.println("Function: " + funcName + (funcNode.isAliasOnly() ? " (alias-only)" : ""));
            
            if (root != null && root.getChildren() != null && !root.getChildren().isEmpty()) {
                CFGStmtNode firstStmt = root.getChildren().get(0);
                String content = firstStmt.getContent();
                
                System.out.println("  First statement content: " + (content != null ? content.trim() : "null"));
                
                // Check pattern <<var1, var2, ...>>
                if (content != null && content.trim().matches("^<<.*>>$")) {
                    System.out.println("  -> Matches <<...>> pattern");
                    List<String> vars = parseVariableList(content.trim());
                    System.out.println("  -> Parsed variables: " + vars);
                } else {
                    System.out.println("  -> Does not match <<...>> pattern");
                }
            } else {
                System.out.println("  -> No children or empty root");
            }
            System.out.println();
        }
        
        System.out.println("=== End of Alias Parsing Details ===");
    }

}
__SPECULAR_FILE_END__
cat > 'tools/cfa/src/main/java/CFG/CFGFuncNode.java' <<'__SPECULAR_FILE_END__'
package CFG;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;

public class CFGFuncNode {
    private String funcName;  // Function name
    private List<String> parameters;  // Function parameter list
    private CFGStmtNode root;  // Function body statement node list 
    private int id;
    private Map<CFGStmtNode, Boolean> arrived;
    private boolean aliasOnly;  // Whether this function is only for alias definition
    private boolean pureExpression;
    private String originalExpression;
    public enum InvocationKind {
        ENTRY,
        CALLED
    }
    private InvocationKind invocationKind;

    // Constructor
    public CFGFuncNode(String funcName, List<String> parameters) {
        this.funcName = funcName;
        this.parameters = parameters;
        this.root = null;
        this.id = 0;
        this.arrived = new HashMap<>();
        this.aliasOnly = false;
        this.invocationKind = InvocationKind.ENTRY;
        this.pureExpression = false;
        this.originalExpression = null;
    }

    public CFGFuncNode(String funcName, List<String> parameters, int id) {
        this.funcName = funcName;
        this.parameters = parameters;
        this.root = null;
        this.id = id;
        this.arrived = new HashMap<>();
        this.aliasOnly = false;
        this.invocationKind = InvocationKind.ENTRY;
        this.pureExpression = false;
        this.originalExpression = null;
    }

    // Getters
    public String getFuncName() {
        return funcName;
    }


    public int getID() {
        return id;
    }

    public int getIDandADD(){
        id++;
        return id;
    }

    public List<String> getParameters() {
        return parameters;
    }

    public CFGStmtNode getRoot() {
        return root;
    }

    public Map<CFGStmtNode, Boolean> getArrived() {
        return arrived;
    }

    public boolean isAliasOnly() {
        return aliasOnly;
    }

    public InvocationKind getInvocationKind() {
        return invocationKind;
    }

    public boolean isPureExpression() {
        return pureExpression;
    }

    public String getOriginalExpression() {
        return originalExpression;
    }

    // Setters
    public void setFuncName(String funcName) {
        this.funcName = funcName;
    }

    public void setParameters(List<String> parameters) {
        this.parameters = parameters;
    }

    public void setArrived(CFGStmtNode stmt, boolean flag){
        this.arrived.put(stmt, flag);
    }

    public void setAliasOnly(boolean aliasOnly) {
        this.aliasOnly = aliasOnly;
    }

    public void setInvocationKind(InvocationKind invocationKind) {
        this.invocationKind = invocationKind;
    }

    public boolean isEntryPoint() {
        return invocationKind == InvocationKind.ENTRY;
    }

    public void setPureExpression(boolean pureExpression) {
        this.pureExpression = pureExpression;
    }

    public void setOriginalExpression(String originalExpression) {
        this.originalExpression = originalExpression;
    }

    // Add parameter
    public void addParameter(String parameter) {
        parameters.add(parameter);
    }

    public List<CFGStmtNode> getAllStmt(CFGStmtNode stmt){
        List<CFGStmtNode> result = new ArrayList<>();
        result.add(stmt);
        for (CFGStmtNode child : stmt.getChildren()){
            result.addAll(getAllStmt(child));
        }
        return result;
    }

    public void setRoot(CFGStmtNode root) {
        this.root = root;
    }

    public void setArrived(CFGStmtNode root){
        for (CFGStmtNode stmt : getAllStmt(root)){
            this.arrived.put(stmt, false);
        }
    }

    // Print single function
    public void printSingleFunc() {
        System.out.println("Function: " + funcName);
        System.out.println("Parameters: " + parameters);
        System.out.println("Root: \n" + root.printTree());
    }

    public Set<CFGStmtNode> getAllparents(CFGStmtNode stmt) {
        List<CFGStmtNode> list = new ArrayList<>();
        Set<CFGStmtNode> result = new HashSet<>();
        list.add(root);
        while (!list.isEmpty()) {
            CFGStmtNode node = list.remove(0);
            if (node.getChildren().contains(stmt)) {
                result.add(node);
            }
            list.addAll(node.getChildren());
        }
        return result;
    }
}
__SPECULAR_FILE_END__
cat > 'tools/cfa/src/main/java/CFG/CFGStmtNode.java' <<'__SPECULAR_FILE_END__'
package CFG;

import java.util.ArrayList;
import java.util.Collections;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;

import tla2sany.st.TreeNode; // SANY AST node for context

public class CFGStmtNode {
    private int indentation;
    private String content;
    private TreeNode ctx;
    public Set<String> InVar;
    public Set<String> OutVar;
    private List<CFGStmtNode> children;
    private StmtType type;
    private String label;
    private boolean synthetic;

    // New field for LET statements
    private List<String> temporaryVariables; // Stores names of variables declared in a LET statement

    public enum StmtType {
        NORMAL,
        IF_ELSE,
        CALL,
        ROOT,
        SKIP,
        LET,
        CASE,
        CASE_ARM,
        DISJUNCTION,
        CHOOSE,
        EXISTS,
        FORALL,
        UNCHANGED
    }

    public CFGStmtNode(int indentation, String content, TreeNode ctx, StmtType type) {
        this.indentation = indentation;
        this.content = content;
        this.ctx = ctx;
        this.type = type;
        this.InVar = new HashSet<>();
        this.OutVar = new HashSet<>();
        this.children = new ArrayList<>();
        // Initialize temporaryVariables as an empty list for all node types.
        // It will only be populated for LET nodes.
        this.temporaryVariables = new ArrayList<>();
        this.label = null;
        this.synthetic = false;
    }

    // Getters
    public int getIndentation() {
        return indentation;
    }

    public String getContent() {
        return content;
    }

    public TreeNode getCtx() {
        return ctx;
    }

    public StmtType getType() {
        return type;
    }

    public String getLabel() {
        return label;
    }

    public boolean isSynthetic() {
        return synthetic;
    }

    public void setLabel(String label) {
        if (label == null) {
            this.label = null;
        } else {
            String trimmed = label.trim();
            this.label = trimmed.isEmpty() ? null : trimmed;
        }
    }

    // Getter for temporary variables
    // Returns an unmodifiable view to prevent external modification without using dedicated methods.
    public List<String> getTemporaryVariables() {
        if (this.type != StmtType.LET && !this.temporaryVariables.isEmpty()) {
            // This case should ideally not happen if logic is correct,
            // but good for a warning during development.
            System.err.println("Warning: Accessing temporary variables for a non-LET node that unexpectedly has them.");
        }
        return Collections.unmodifiableList(temporaryVariables);
    }

    // Setters
    public void setIndentation(int indentation) {
        this.indentation = indentation;
    }

    public void setContent(String content) {
        this.content = content;
    }

    public void setCtx(TreeNode ctx) {
        this.ctx = ctx;
    }

    public void setType(StmtType type) {
        // If the type changes away from LET, we might want to clear temporary variables.
        if (this.type == StmtType.LET && type != StmtType.LET) {
            this.temporaryVariables.clear();
        }
        this.type = type;
    }

    public void setSynthetic(boolean synthetic) {
        this.synthetic = synthetic;
    }

    // Method to add a single temporary variable, for LET and other scoped nodes
    public void addTemporaryVariable(String varName) {
        if (this.type != StmtType.LET && this.type != StmtType.EXISTS && this.type != StmtType.FORALL) {
            throw new IllegalStateException("Cannot add temporary variables to a node of type: " + this.type);
        }
        if (varName == null || varName.trim().isEmpty()) {
            throw new IllegalArgumentException("Temporary variable name cannot be null or empty.");
        }
        this.temporaryVariables.add(varName);
    }

    // Method to set all temporary variables at once, for LET and other scoped nodes
    public void setTemporaryVariables(List<String> vars) {
        if (this.type != StmtType.LET && this.type != StmtType.EXISTS && this.type != StmtType.FORALL) {
            throw new IllegalStateException("Cannot set temporary variables for a node of type: " + this.type);
        }
        if (vars == null) {
            throw new IllegalArgumentException("Temporary variables list cannot be null.");
        }
        this.temporaryVariables = new ArrayList<>(vars); // Create a defensive copy
    }


    public CFGStmtNode addChild(CFGStmtNode child) {
        if (child == null) {
            throw new RuntimeException("child is null");
        }
        children.add(child);
        return this;
    }

    public CFGStmtNode addChild(int index, CFGStmtNode child) {
        if (child == null) {
            throw new RuntimeException("child is null");
        }
        if (index < 0 || index > children.size()) {
            throw new IndexOutOfBoundsException("child index out of range: " + index);
        }
        children.add(index, child);
        return this;
    }

    public CFGStmtNode replaceChild(int index, CFGStmtNode child) {
        if (child == null) {
            throw new RuntimeException("child is null");
        }
        if (index < 0 || index >= children.size()) {
            throw new IndexOutOfBoundsException("child index out of range: " + index);
        }
        children.set(index, child);
        return this;
    }

    public CFGStmtNode replaceChild(CFGStmtNode oldChild, CFGStmtNode newChild) {
        int index = children.indexOf(oldChild);
        if (index == -1) {
            throw new RuntimeException("old child not found");
        }
        replaceChild(index, newChild);
        return this;
    }

    public CFGStmtNode deleteChild(CFGStmtNode child) {
        children.remove(child);
        return this;
    }

    public CFGStmtNode deleteAllChild() {
        children.clear();
        return this;
    }

    public List<CFGStmtNode> getChildren() {
        return children; // Consider returning Collections.unmodifiableList(children) for stricter encapsulation
    }

    public String printTree() {
        StringBuilder sb = new StringBuilder();
        printTreeHelper(this, "", true, sb);
        return sb.toString();
    }

    private void printTreeHelper(CFGStmtNode node, String prefix, boolean isLast, StringBuilder sb) {
        sb.append(prefix);
        sb.append(isLast ? "└── " : "├── ");
        sb.append(node.content);

        if (node.label != null) {
            sb.append(" [LABEL: ").append(node.label).append("]");
        }
        // Optional: Display temporary variables for LET nodes
        if (node.getType() == StmtType.LET && !node.temporaryVariables.isEmpty()) {
            sb.append(" [DECLARES: ");
            sb.append(String.join(", ", node.temporaryVariables));
            sb.append("]");
        }
        // Optional: Display InVar/OutVar for debugging
        // if (!node.InVar.isEmpty()) sb.append(" In:").append(node.InVar);
        // if (!node.OutVar.isEmpty()) sb.append(" Out:").append(node.OutVar);

        sb.append("\n");

        for (int i = 0; i < node.children.size(); i++) {
            String newPrefix = prefix + (isLast ? "    " : "│   ");
            printTreeHelper(node.children.get(i), newPrefix, i == node.children.size() - 1, sb);
        }
    }

    // Public copyTree method, initialize copy process
    public CFGStmtNode copyTree(CFGCALLGraph cfg, CFGFuncNode newfuncNode) {
        // Use a Map to track copied nodes, key is original node, value is corresponding copy node
        Map<CFGStmtNode, CFGStmtNode> copiedNodes = new HashMap<>();
        return copyTreeRecursive(copiedNodes, cfg, newfuncNode);
    }

    // Private recursive helper method
    private CFGStmtNode copyTreeRecursive(Map<CFGStmtNode, CFGStmtNode> copiedNodes, CFGCALLGraph cfg, CFGFuncNode newfuncNode) {
        // 1. Check if this node has been copied
        if (copiedNodes.containsKey(this)) {
            // If so, return the existing copy to maintain shared structure
            return copiedNodes.get(this);
        }

        // 2. If not copied, create new node
        CFGStmtNode newNode = new CFGStmtNode(this.getIndentation(), this.getContent(), this.getCtx(), this.getType());
        newNode.InVar = new HashSet<>(this.InVar);
        newNode.OutVar = new HashSet<>(this.OutVar);
        newNode.setLabel(this.getLabel());
        newNode.setSynthetic(this.isSynthetic());
        
        // 3. Put the newly created copy into the map, so that subsequent references can find it
        // This step must be completed before recursively copying child nodes, to correctly handle possible loops (although tree structures usually do not) and shared
        copiedNodes.put(this, newNode);

        // 4. Copy specific type attributes
        List<String> tempVars = this.getTemporaryVariables();
        if ((this.getType() == StmtType.LET || this.getType() == StmtType.EXISTS || this.getType() == StmtType.FORALL) && !tempVars.isEmpty()) {
            newNode.setTemporaryVariables(tempVars);
        }
        // You may also need to copy other non-child node attributes here, ensure they are appropriately deep copied or shallow copied
        // Construct call edge
        if (this.getType() == StmtType.CALL) {
            List<CFGCALLEdge> edges = cfg.getCallEdgesFromStmt(this);
            for (CFGCALLEdge edge: edges){
                CFGCALLEdge newedge = new CFGCALLEdge(newNode, newfuncNode, edge.getTarget(), edge.getArguments(), edge.getReturnTarget());
                cfg.addCallEdge(newedge);
            }
        }

        // 5. Recursively copy child nodes
        for (CFGStmtNode child : this.getChildren()) {
            // Call recursive copy method for each child node
            // This ensures that if child nodes are shared, we get shared copies
            newNode.addChild(child.copyTreeRecursive(copiedNodes, cfg, newfuncNode));
        }
        
        return newNode;
    }
}
__SPECULAR_FILE_END__
cat > 'tools/cfa/src/main/java/CFG/CFGVarChangeAnalyzer.java' <<'__SPECULAR_FILE_END__'
package CFG;

import java.util.ArrayList;
import java.util.Arrays;
import java.util.Collections;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Iterator;
import java.util.Map;
import java.util.Set;
import java.util.regex.Pattern;

public class CFGVarChangeAnalyzer {
    CFGCALLGraph callGraph;
    Set<String> variables;
    Map<String, Set<String>> funcVarChange;
    Map<CFGStmtNode, List<CFGStmtNode>> parentMap;
    List<CFGFuncNode> WorkList;
    Set<CFGFuncNode> cuttedFunc;
    Set<String> tempVars;
    // Track which functions are pure (no state modifications)
    Set<String> pureFunctions;
    public CFGVarChangeAnalyzer(CFGCALLGraph callGraph) {
        this.callGraph = callGraph;
        this.funcVarChange = new HashMap<>();
        this.variables = new HashSet<>();
        this.parentMap = new HashMap<>();
        this.WorkList = new ArrayList<>();
        this.cuttedFunc = new HashSet<>();
        this.tempVars = new HashSet<>();
        this.pureFunctions = new HashSet<>();
        for (String funcName : callGraph.getFuncNames()) {
            this.funcVarChange.put(funcName, new HashSet<>());
        }
        for (String variable : callGraph.getVariables()) {
            this.variables.add(variable);
        }
    }
    public CFGVarChangeAnalyzer(CFGCALLGraph callGraph, Set<String> variables) {
        this.callGraph = callGraph;
        this.variables = variables;
        this.parentMap = new HashMap<>();
        for (String funcName : callGraph.getFuncNames()) {
            this.funcVarChange.put(funcName, new HashSet<>());
        }
        this.WorkList = new ArrayList<>();
        this.cuttedFunc = new HashSet<>();
        this.tempVars = new HashSet<>();
        this.pureFunctions = new HashSet<>();
        this.funcVarChange = new HashMap<>();
        for (String funcName : callGraph.getFuncNames()) {
            this.funcVarChange.put(funcName, new HashSet<>());
        }
    }

    public CFGCALLGraph getCallGraph() {
        return callGraph;
    }

    /**
     * Detect and mark pure functions (functions that don't modify state variables).
     * A pure function has no var' = ... assignments and no UNCHANGED statements.
     */
    private void detectPureFunctions() {
        pureFunctions.clear();
        for (CFGFuncNode funcNode : callGraph.getFuncNodes()) {
            if (!hasPrimeAssignment(funcNode.getRoot())) {
                pureFunctions.add(funcNode.getFuncName());
                funcNode.setPureExpression(true);
                // Pure functions don't modify any variables
                funcVarChange.put(funcNode.getFuncName(), new HashSet<>());
            }
        }
    }

    /**
     * Check if a statement tree contains any prime (') assignments or UNCHANGED statements.
     * Returns true if there are state modifications, false if it's a pure expression.
     */
    private boolean hasPrimeAssignment(CFGStmtNode node) {
        if (node == null) {
            return false;
        }

        String content = node.getContent();
        if (content != null && !content.isEmpty()) {
            // Check for var' = ... or var' \in ... patterns
            for (String var : variables) {
                String primePattern = "(?<![\\w_])" + Pattern.quote(var) + "'\\s*(=|\\\\in|\\\\subseteq)";
                if (Pattern.compile(primePattern).matcher(content).find()) {
                    return true;
                }
            }
            // Check for UNCHANGED statements
            if (content.contains("UNCHANGED")) {
                return true;
            }
        }

        // Recursively check children
        for (CFGStmtNode child : node.getChildren()) {
            if (hasPrimeAssignment(child)) {
                return true;
            }
        }

        return false;
    }

    /**
     * Check if a function is pure (no state modifications).
     */
    public boolean isPureFunction(String funcName) {
        return pureFunctions.contains(funcName);
    }

    public void analyze() {
        prepareForSAPass();
        // Detect pure functions before SA analysis to avoid false conflicts
        detectPureFunctions();
        // System.err.println("begin analyze");
        // Get topological sequence
        List<CFGFuncNode> topologicalSort = callGraph.getTopologicalSort();
        // Reverse
        Collections.reverse(topologicalSort);
        for (CFGFuncNode funcNode : topologicalSort) {
            // Analyze each function
            analyzeFuncSA(funcNode);
        }
        //traverseTree();
        for (CFGFuncNode funcNode : topologicalSort){
            checkCuttedFunc(funcNode);
        }

        List<CFGFuncNode> funcNodes = new ArrayList<>(callGraph.getFuncNodes());
        WorkList.addAll(funcNodes);
        while (!WorkList.isEmpty()){
            tempVars = new HashSet<>();
            CFGFuncNode funcNode = WorkList.remove(0);
            if (funcNode.isEntryPoint()){
                analyzeFuncPCUncalled(funcNode);
            } else {
                analyzeFuncPCCalled(funcNode);
            }
        }

        // Update funcVarChange
        updateFuncVarChange();
        List<CFGFuncNode> funclist = new ArrayList<>(callGraph.getFuncNodes());
        // Generate handle function
        for (CFGFuncNode funcNode : funclist){
            if (funcNode.isEntryPoint()){
                genHandleUncalledFunc(funcNode);
            } else {
                genHandleCalledFunc(funcNode);
            }
        }

        // Note: Auxiliary variables (pc, stack, info) are already added to callGraph
        // in SANYTransformerCli before constructing CFGVarChangeAnalyzer

        analyzeUC();
        // UD pass temporarily disabled pending redesign.
    }

    public void analyze_only_sa(){
        prepareForSAPass();
        // Detect pure functions before SA analysis to avoid false conflicts
        detectPureFunctions();
        List<CFGFuncNode> topologicalSort = callGraph.getTopologicalSort();
        // Reverse
        Collections.reverse(topologicalSort);
        for (CFGFuncNode funcNode : topologicalSort) {
            analyzeFuncSA(funcNode);
        }
    }

    public void analyze_only_pc(){
        prepareForSAPass();
        // Detect pure functions before SA analysis to avoid false conflicts
        detectPureFunctions();
        // Get topological sequence
        List<CFGFuncNode> topologicalSort = callGraph.getTopologicalSort();
        // Reverse
        Collections.reverse(topologicalSort);
        for (CFGFuncNode funcNode : topologicalSort) {
            // Analyze each function
            analyzeFuncSA(funcNode);
        }
        for (CFGFuncNode funcNode : topologicalSort){
            checkCuttedFunc(funcNode);
        }

        List<CFGFuncNode> funcNodes = new ArrayList<>(callGraph.getFuncNodes());
        WorkList.addAll(funcNodes);
        while (!WorkList.isEmpty()){
            tempVars = new HashSet<>();
            CFGFuncNode funcNode = WorkList.remove(0);
            if (funcNode.isEntryPoint()){
                analyzeFuncPCUncalled(funcNode);
            } else {
                analyzeFuncPCCalled(funcNode);
            }
        }

        // Update funcVarChange
        updateFuncVarChange();
        List<CFGFuncNode> funclist = new ArrayList<>(callGraph.getFuncNodes());
        // Generate handle function
        for (CFGFuncNode funcNode : funclist){
            if (funcNode.isEntryPoint()){
                genHandleUncalledFunc(funcNode);
            } else {
                genHandleCalledFunc(funcNode);
            }
        }
    }

    public void analyze_only_ud(){
        throw new UnsupportedOperationException("UD pass is temporarily disabled");
    }

    public void analyze_only_uc(){
        prepareForSAPass();
        // Detect pure functions before SA analysis to avoid false conflicts
        detectPureFunctions();
        List<CFGFuncNode> topologicalSort = callGraph.getTopologicalSort();
        // Reverse
        Collections.reverse(topologicalSort);
        for (CFGFuncNode funcNode : topologicalSort) {
            // Analyze each function
            analyzeFuncSA(funcNode);
        }
        analyzeUC();
    }

    // Static analysis build parent node mapping relationship and IN and OUT
    private void analyzeFuncSA(CFGFuncNode funcNode){
        // Skip pure functions - they don't modify any variables
        if (pureFunctions.contains(funcNode.getFuncName())) {
            return;
        }
        CFGStmtNode stmtNode = funcNode.getRoot();
        if (stmtNode == null) {
            return;
        }
        buildParentMap(stmtNode);
        for (CFGStmtNode stmt : stmtNode.getChildren()) {
            analyzeStmtSA(funcNode, stmt, stmtNode.OutVar);
        }
        // Before handling control flow convergence point, build parent relationship
        funcVarChange.put(funcNode.getFuncName(), getAllLeafVar(stmtNode));
    }


    private void analyzeStmtSA(CFGFuncNode funcNode, CFGStmtNode stmt, Set<String> OutVar){
        // Static analysis
        // Traverse called functions, record changed variables, detect conflicts
        Set<String> INVar = stmt.InVar;
        INVar.addAll(OutVar);
        Set<String> VarDecl = new HashSet<>();
        List<CFGFuncNode> targetFunc = callGraph.getTargetFunc(stmt);
        for (CFGFuncNode targetFuncNode : targetFunc){
            Set<String> VarChanged = funcVarChange.get(targetFuncNode.getFuncName());
            for (String var : VarChanged){
                if (VarDecl.contains(var)){
                    // System.err.println("var: " + var);
                    // System.err.println("VarChanged: " + VarChanged);
                    throw new RuntimeException("Multi-function call variable modification conflict: " + VarDecl + " " + targetFuncNode.getFuncName() +  "  " + stmt.getContent() + "  " + funcNode.getFuncName());
                }
            }
            VarDecl.addAll(VarChanged);
        }
        // Variables changed by Stmt, detect conflicts
        Set<String> VarChangedStmt = VarChangedOneStmt(stmt);
        Set<String> intersection = new HashSet<>(VarChangedStmt);
        intersection.retainAll(VarDecl);
        if (!intersection.isEmpty()){
            // Print VarChangedStmt and VarDecl when error
            // System.err.println("VarChangedStmt: " + VarChangedStmt);
            // System.err.println("VarDecl: " + VarDecl);
            throw new RuntimeException("Multi-function call variable modification conflict: " + intersection + " "+ stmt.getContent());
        }
        Set<String> OUTVar = new HashSet<>();
        OUTVar.addAll(VarChangedStmt);
        OUTVar.addAll(VarDecl);
        OUTVar.addAll(INVar);
        stmt.OutVar = OUTVar;
        for (CFGStmtNode child : stmt.getChildren()){
            analyzeStmtSA(funcNode, child, OUTVar);
        }
    }

    private void analyzeFuncPCCalled(CFGFuncNode funcNode){
        CFGStmtNode stmtNode = funcNode.getRoot();
        // funcNode.setArrived(stmtNode);
        List<CFGStmtNode> stmtNodes = new ArrayList<>(stmtNode.getChildren());
        for (CFGStmtNode stmt : stmtNodes){
            analyzeStmtPC(funcNode, stmt);
        }
    }

    private void analyzeFuncPCUncalled(CFGFuncNode funcNode){
        CFGStmtNode stmtNode = funcNode.getRoot();
        // funcNode.setArrived(stmtNode);
        List<CFGStmtNode> stmtNodes = new ArrayList<>(stmtNode.getChildren());
        for (CFGStmtNode stmt : stmtNodes){
            analyzeStmtPC(funcNode, stmt);
        }
    }

    private void genHandleUncalledFunc(CFGFuncNode funcNode){
        // uncalled must be root
        // HandleFunc(args) ==
        //      /\ pc = Nil
        //      /\ func(args)
        //      /\ UNCHANGED <<vars - Vars_func>>
        //      /\ info' = [args |-> <<arg1, arg2, ...>>, temp |-> <<>>]
        //      /\ stack' = <<[backsite |-> Nil, info |-> info', args |-> <<>>]>>
        CFGFuncNode newFuncNode = new CFGFuncNode("Handle" + funcNode.getFuncName(), funcNode.getParameters(),0);
        newFuncNode.setInvocationKind(CFGFuncNode.InvocationKind.ENTRY);
        CFGStmtNode root = new CFGStmtNode(0, "root", null, CFGStmtNode.StmtType.ROOT);
        newFuncNode.setRoot(root);
        funcVarChange.putIfAbsent(newFuncNode.getFuncName(), new HashSet<>());
        CFGStmtNode pc_stmt = new CFGStmtNode(1, "pc = Nil", null, CFGStmtNode.StmtType.NORMAL);
        root.addChild(pc_stmt);
        CFGStmtNode call_stmt = new CFGStmtNode(1, Call_uncalled(funcNode), null, CFGStmtNode.StmtType.NORMAL);
        pc_stmt.addChild(call_stmt);
        Set<String> unchangedVar = new HashSet<>(variables);
        unchangedVar.removeAll(funcVarChange.get(funcNode.getFuncName()));
        CFGStmtNode unchanged_stmt = new CFGStmtNode(1, getUnchangedVar(unchangedVar), null, CFGStmtNode.StmtType.NORMAL);
        call_stmt.addChild(unchanged_stmt);
        callGraph.addFuncNode(newFuncNode);
        callGraph.addFuncName(newFuncNode.getFuncName());
        CFGCALLEdge callEdge = new CFGCALLEdge(call_stmt, newFuncNode, funcNode, null, null);
        callGraph.addCallEdge(callEdge);
        // Fix: populate info' with function parameters before storing in stack
        CFGStmtNode info_stmt = new CFGStmtNode(1, setInfoStr(funcNode.getParameters(), new HashSet<>()), null, CFGStmtNode.StmtType.NORMAL);
        unchanged_stmt.addChild(info_stmt);
        CFGStmtNode stack_stmt = new CFGStmtNode(1, "stack' = <<[backsite |-> Nil, info |-> info', args |-> <<>>]>>", null, CFGStmtNode.StmtType.NORMAL);
        info_stmt.addChild(stack_stmt);
    }

    private void genHandleCalledFunc(CFGFuncNode funcNode){
        // Func not cut: return directly
        // Func cut:
        // HandleFunc(args) == 
        //      /\ pc = funcname
        //      /\ func(stack.args)
        //      /\ UNCHANGED <<vars - Vars_func>>
        if (cuttedFunc.contains(funcNode)){
            // Cut
            CFGFuncNode newFuncNode = new CFGFuncNode("Handle" + funcNode.getFuncName(), new ArrayList<>(),0);
            newFuncNode.setInvocationKind(CFGFuncNode.InvocationKind.ENTRY);
            CFGStmtNode root = new CFGStmtNode(0, "root", null, CFGStmtNode.StmtType.ROOT);
            newFuncNode.setRoot(root);
            funcVarChange.putIfAbsent(newFuncNode.getFuncName(), new HashSet<>());
            CFGStmtNode pc_stmt = new CFGStmtNode(1, "pc = \"" + funcNode.getFuncName() + "\"", null, CFGStmtNode.StmtType.NORMAL);
            root.addChild(pc_stmt);
            CFGStmtNode call_stmt;
            if (funcNode.isEntryPoint()){
                call_stmt = new CFGStmtNode(1, Call_root_called(funcNode), null, CFGStmtNode.StmtType.NORMAL);
            } else {
                call_stmt = new CFGStmtNode(1, Call_nonroot_called(funcNode), null, CFGStmtNode.StmtType.NORMAL);
            }
            pc_stmt.addChild(call_stmt);
        Set<String> unchangedVar = new HashSet<>(variables);
        unchangedVar.removeAll(funcVarChange.get(funcNode.getFuncName()));
        CFGStmtNode unchanged_stmt = new CFGStmtNode(1, getUnchangedVar(unchangedVar), null, CFGStmtNode.StmtType.NORMAL);
            call_stmt.addChild(unchanged_stmt);
            callGraph.addFuncNode(newFuncNode);
            callGraph.addFuncName(newFuncNode.getFuncName());
            CFGCALLEdge callEdge = new CFGCALLEdge(call_stmt, newFuncNode, funcNode, null, null);
            callGraph.addCallEdge(callEdge);
        }
    }

    private void analyzeStmtPC(CFGFuncNode funcNode, CFGStmtNode stmt){
        Set<String> tempVarsThisFunc = new HashSet<>(tempVars);
        // System.err.println("tempVarsThisFunc: " + tempVarsThisFunc);
        // System.err.println("stmt: " + stmt.getContent());
        if (stmt.getType() == CFGStmtNode.StmtType.LET){
            tempVarsThisFunc.addAll(stmt.getTemporaryVariables());
        }
        boolean flag = false;
        Set<String> intersection = new HashSet<>(stmt.InVar);
        Set<String> declVar = new HashSet<>();
        List<CFGFuncNode> targetFunc = Collections.emptyList();
        String targetFuncName = null;
        if (stmt.getType() == CFGStmtNode.StmtType.CALL){
            targetFunc = callGraph.getTargetFunc(stmt);
            for (CFGFuncNode targetFuncNode : targetFunc){
                declVar.addAll(funcVarChange.get(targetFuncNode.getFuncName()));
                if (cuttedFunc.contains(targetFuncNode)){
                    flag = true;
                }
            }
            if (targetFunc.size() == 1) {
                targetFuncName = targetFunc.get(0).getFuncName();
            }
        }
        declVar.addAll(VarChangedOneStmt(stmt));
        intersection.retainAll(declVar);
        // Discuss by cases:
        if (flag) {
            // If already cut, need to cut this function
            int id = funcNode.getIDandADD();
            CFGFuncNode newFuncNode = new CFGFuncNode(funcNode.getFuncName() + "_" + id, funcNode.getParameters(), id);
            newFuncNode.setInvocationKind(CFGFuncNode.InvocationKind.CALLED);
            funcVarChange.putIfAbsent(newFuncNode.getFuncName(), new HashSet<>());
            CFGStmtNode root = new CFGStmtNode(0, "root", null, CFGStmtNode.StmtType.ROOT);
            newFuncNode.setRoot(root);

            CFGStmtNode startStmt;
            if (!stmt.getChildren().isEmpty()) {
                startStmt = stmt.getChildren().get(0).copyTree(callGraph, newFuncNode);
            } else {
                startStmt = new CFGStmtNode(stmt.getIndentation(), "TRUE", null, CFGStmtNode.StmtType.NORMAL);
                startStmt.setSynthetic(true);
            }
            root.addChild(startStmt);

            Set<CFGStmtNode> parents = funcNode.getAllparents(stmt);
            CFGFuncNode pushFuncNode = null;
            String parentPcTarget;
            targetFuncName = targetFunc.size() == 1 ? targetFunc.get(0).getFuncName() : null;
            if (funcNode.isEntryPoint()) {
                if (targetFuncName == null) {
                    throw new RuntimeException("Multi-function call variable modification conflict: " + targetFunc);
                }
                pushFuncNode = createEntryPushFunction(funcNode, newFuncNode, targetFuncName, stmt, tempVarsThisFunc, targetFuncName);
                parentPcTarget = pushFuncNode.getFuncName();
            } else {
                if (targetFuncName != null){
                    parentPcTarget = targetFuncName;
                } else {
                    throw new RuntimeException("Multi-function call variable modification conflict: " + targetFunc);
                }
            }
            CFGStmtNode pc_jump = new CFGStmtNode(stmt.getIndentation(), "pc' = \"" + parentPcTarget + "\"", null, CFGStmtNode.StmtType.NORMAL);
            pc_jump.InVar = new HashSet<>(stmt.InVar);
            pc_jump.OutVar = new HashSet<>(stmt.InVar);
            pc_jump.OutVar.add("pc");
            for (CFGStmtNode parent : parents){
                int childIndex = parent.getChildren().indexOf(stmt);
                parent.replaceChild(childIndex, pc_jump);
                List<CFGStmtNode> parentList = parentMap.get(stmt);
                if (parentList != null) {
                    parentList.remove(parent);
                    if (parentList.isEmpty()) {
                        parentMap.remove(stmt);
                    }
                }
                parentMap.computeIfAbsent(pc_jump, k -> new ArrayList<>()).add(parent);
            }

            callGraph.addFuncNode(newFuncNode);
            callGraph.addFuncName(newFuncNode.getFuncName());
            updateNewFuncCallEdge(newFuncNode, root);
            resetInOutVar(root);
            analyzeFuncSA(newFuncNode);
            WorkList.add(newFuncNode);
            cuttedFunc.add(newFuncNode);

            if (!funcNode.isEntryPoint()){
                CFGStmtNode info_node = new CFGStmtNode(stmt.getIndentation(), updateInfoStr(tempVarsThisFunc), null, CFGStmtNode.StmtType.NORMAL);
                info_node.InVar = new HashSet<>(pc_jump.OutVar);
                info_node.OutVar = new HashSet<>(pc_jump.OutVar);
                info_node.OutVar.add("info");
                pc_jump.addChild(info_node);
                parentMap.computeIfAbsent(info_node, k -> new ArrayList<>()).add(pc_jump);

                CFGStmtNode stack_node = new CFGStmtNode(stmt.getIndentation(), updateStackStr(newFuncNode, stmt.getContent(), targetFuncName), null, CFGStmtNode.StmtType.NORMAL);
                stack_node.InVar = new HashSet<>(info_node.OutVar);
                stack_node.OutVar = new HashSet<>(info_node.OutVar);
                stack_node.OutVar.add("stack");
                info_node.addChild(stack_node);
                parentMap.computeIfAbsent(stack_node, k -> new ArrayList<>()).add(info_node);
            }

            updateNewFuncTempVars(newFuncNode, tempVarsThisFunc);
            if (pushFuncNode != null) {
                callGraph.addFuncNode(pushFuncNode);
                callGraph.addFuncName(pushFuncNode.getFuncName());
                updateNewFuncCallEdge(pushFuncNode, pushFuncNode.getRoot());
                resetInOutVar(pushFuncNode.getRoot());
                analyzeFuncSA(pushFuncNode);
                WorkList.add(pushFuncNode);
            }
        } else {
            // If not cut, no conflict, no need to cut
            // If conflict, still need to cut
            if (intersection.isEmpty()){
                // No conflict, no need to cut
                List<CFGStmtNode> children = new ArrayList<>(stmt.getChildren());
                if (!children.isEmpty()){
                    for (CFGStmtNode child : children){
                        tempVars = new HashSet<>(tempVarsThisFunc);
                        analyzeStmtPC(funcNode, child);
                    }
                } else {
                    // No children, is return node, then need to pop stack
                    //     pc' = stack[Len(stack)].backsite
                    //     info' = stack[Len(stack)].info
                    //     stack' = Tail(stack)
                    if ((cuttedFunc.contains(funcNode) && funcNode.getInvocationKind() == CFGFuncNode.InvocationKind.CALLED) && !stmt.getContent().contains("info' =") && !stmt.getContent().contains("stack' =")){
                        CFGStmtNode pc_stmt = new CFGStmtNode(stmt.getIndentation(), "pc' = stack[Len(stack)].backsite", null, CFGStmtNode.StmtType.NORMAL);
                        pc_stmt.InVar = new HashSet<>(stmt.OutVar);
                        pc_stmt.OutVar = new HashSet<>(stmt.OutVar);
                        pc_stmt.OutVar.add("pc");
                        stmt.addChild(pc_stmt);
                        parentMap.computeIfAbsent(pc_stmt, k -> new ArrayList<>()).add(stmt);
                        CFGStmtNode stack_node = new CFGStmtNode(stmt.getIndentation(), "stack' = Tail(stack)", null, CFGStmtNode.StmtType.NORMAL);
                        stack_node.InVar = new HashSet<>(pc_stmt.OutVar);
                        stack_node.OutVar = new HashSet<>(pc_stmt.OutVar);
                        stack_node.OutVar.add("stack");
                        pc_stmt.addChild(stack_node);
                        parentMap.computeIfAbsent(stack_node, k -> new ArrayList<>()).add(pc_stmt);
                        CFGStmtNode info_node = new CFGStmtNode(stmt.getIndentation(), "info' = stack[Len(stack)].info", null, CFGStmtNode.StmtType.NORMAL);
                        info_node.InVar = new HashSet<>(stack_node.OutVar);
                        info_node.OutVar = new HashSet<>(stack_node.OutVar);
                        info_node.OutVar.add("info");
                        stack_node.addChild(info_node);
                        parentMap.computeIfAbsent(info_node, k -> new ArrayList<>()).add(stack_node);
                    }
                }
            } else {
                // Conflict, need to cut
                // Initialize the function cut out
                int id = funcNode.getIDandADD();
                CFGFuncNode newFuncNode = new CFGFuncNode(funcNode.getFuncName() + "_" + id, funcNode.getParameters(), id);
                newFuncNode.setInvocationKind(CFGFuncNode.InvocationKind.CALLED);
                funcVarChange.putIfAbsent(newFuncNode.getFuncName(), new HashSet<>());
                CFGStmtNode root = new CFGStmtNode(0, "root", null, CFGStmtNode.StmtType.ROOT);
                newFuncNode.setRoot(root);
                // Cut
                Set<CFGStmtNode> parents = funcNode.getAllparents(stmt);
                CFGStmtNode pc_stmt_copy = stmt.copyTree(callGraph, newFuncNode);
                root.addChild(pc_stmt_copy);
                // Generate pc' target for continuation
                CFGFuncNode pushFuncNode = null;
                String parentPcTarget;
                if (funcNode.isEntryPoint()) {
                    pushFuncNode = createEntryPushFunction(funcNode, newFuncNode, targetFuncName, stmt, tempVarsThisFunc, newFuncNode.getFuncName());
                    parentPcTarget = pushFuncNode.getFuncName();
                } else {
                    parentPcTarget = funcNode.getFuncName() + "_" + id;
                }
                CFGStmtNode pc_jump = new CFGStmtNode(stmt.getIndentation(), "pc' = \"" + parentPcTarget + "\"", null, CFGStmtNode.StmtType.NORMAL);
                // Check if the OutVar of all parents is the same, otherwise error
                // for (CFGStmtNode parent : parents){
                //     if (!parent.OutVar.equals(stmt.InVar)){
                //         throw new RuntimeException("Multi-function call variable modification conflict: " + parent.OutVar + " " + stmt.InVar);
                //     }
                // }
                pc_jump.InVar = new HashSet<>(stmt.InVar);
                pc_jump.OutVar = new HashSet<>(stmt.InVar);
                pc_jump.OutVar.add("pc");
                // Add pc_jump
                for (CFGStmtNode parent : parents){
                    int childIndex = parent.getChildren().indexOf(stmt);
                    parent.replaceChild(childIndex, pc_jump);
                    List<CFGStmtNode> parentList = parentMap.get(stmt);
                    if (parentList != null) {
                        parentList.remove(parent);
                        if (parentList.isEmpty()) {
                            parentMap.remove(stmt);
                        }
                    }
                    parentMap.computeIfAbsent(pc_jump, k -> new ArrayList<>()).add(parent);
                }
                callGraph.addFuncNode(newFuncNode);
                callGraph.addFuncName(newFuncNode.getFuncName());
                updateNewFuncCallEdge(newFuncNode, root);
                // New InVar OutVar is cleared
                resetInOutVar(root);
                // Generated function also needs to be analyzed, added to subsequent Worklist
                analyzeFuncSA(newFuncNode);
                WorkList.add(newFuncNode);
                cuttedFunc.add(newFuncNode);
                if (!funcNode.isEntryPoint()){
                    CFGStmtNode info_node = new CFGStmtNode(stmt.getIndentation(), updateInfoStr(tempVarsThisFunc), null, CFGStmtNode.StmtType.NORMAL);
                    info_node.InVar = new HashSet<>(pc_jump.OutVar);
                    info_node.OutVar = new HashSet<>(pc_jump.OutVar);
                    info_node.OutVar.add("info");
                    pc_jump.addChild(info_node);
                    parentMap.computeIfAbsent(info_node, k -> new ArrayList<>()).add(pc_jump);
                    CFGStmtNode stack_node = new CFGStmtNode(stmt.getIndentation(), updateStackStr(newFuncNode, stmt.getContent(), targetFuncName), null, CFGStmtNode.StmtType.NORMAL);
                    stack_node.InVar = new HashSet<>(info_node.OutVar);
                    stack_node.OutVar = new HashSet<>(info_node.OutVar);
                    stack_node.OutVar.add("stack");
                    info_node.addChild(stack_node);
                    parentMap.computeIfAbsent(stack_node, k -> new ArrayList<>()).add(info_node);
                }
                // Change temporary variables in new function to variables in info
                updateNewFuncTempVars(newFuncNode, tempVarsThisFunc);
                if (pushFuncNode != null) {
                    callGraph.addFuncNode(pushFuncNode);
                    callGraph.addFuncName(pushFuncNode.getFuncName());
                    updateNewFuncCallEdge(pushFuncNode, pushFuncNode.getRoot());
                    resetInOutVar(pushFuncNode.getRoot());
                    analyzeFuncSA(pushFuncNode);
                    WorkList.add(pushFuncNode);
                }
            }
        }
    }

    private void analyzeUC(){
        // Traverse all functions, analyze
        for (CFGFuncNode funcNode : callGraph.getFuncNodes()){
            analyzeFuncUC(funcNode);
        }
    }
 
    private void analyzeFuncUC(CFGFuncNode funcNode){
        // Traverse nodes with multiple parents
        CFGStmtNode stmtNode = funcNode.getRoot();
        Set<CFGStmtNode> stmtSet = new HashSet<>(parentMap.keySet());
        for (CFGStmtNode stmt : stmtSet) {
            if (parentMap.get(stmt).size() <= 1) {
                continue;
            }
            List<CFGStmtNode> parents = new ArrayList<>(parentMap.get(stmt));
            Iterator<CFGStmtNode> iterator = parents.iterator();
            while (iterator.hasNext()) {
                CFGStmtNode parent = iterator.next();
                // diff = stmt.InVar - parent.OutVar
                Set<String> diff = new HashSet<>(stmt.InVar);
                diff.removeAll(parent.OutVar);
                if (!diff.isEmpty()) {
                    // Create CFGStmtNode node
                    String unchangedVar = "UNCHANGED <<";
                    boolean first = true;
                    for (String var : diff) {
                        if (!first) {
                            unchangedVar += ", ";
                        }
                        unchangedVar += var;
                        first = false;
                    }
                    unchangedVar += ">>";
                    CFGStmtNode newStmt = new CFGStmtNode(parent.getIndentation(), unchangedVar, null, CFGStmtNode.StmtType.UNCHANGED);
                    newStmt.setSynthetic(true);
                    newStmt.InVar = parent.OutVar;
                    newStmt.OutVar = stmt.InVar;
                    int childIndex = parent.getChildren().indexOf(stmt);
                    parent.replaceChild(childIndex, newStmt);
                    newStmt.addChild(stmt);
                    // Update parentMap, remove parent of stmt, add newStmt
                    parentMap.computeIfAbsent(stmt, k -> new ArrayList<>()).remove(parent);
                    parentMap.computeIfAbsent(stmt, k -> new ArrayList<>()).add(newStmt);
                    parentMap.computeIfAbsent(newStmt, k -> new ArrayList<>()).add(parent);
                }
            }
        }
        // Handle control flow end
        Set<String> LeafVar = getAllLeafVar(stmtNode);
        // System.err.println("LeafVar: " + LeafVar);
        List<CFGStmtNode> LeafNode = getAllLeafNode(stmtNode);
        // for (CFGStmtNode leafNode : LeafNode) {
        //     System.err.println("LeafNode: " + leafNode.OutVar + " " + leafNode.getContent());
        // }
        for (CFGStmtNode leafNode : LeafNode) {
            Set<String> diff = new HashSet<>(LeafVar);
            diff.removeAll(leafNode.OutVar);
            if (!diff.isEmpty()) {
                // Create CFGStmtNode node
                    String unchangedVar = "UNCHANGED <<";
                    boolean first = true;
                    for (String var : diff) {
                    if (!first) {
                        unchangedVar += ", ";
                    }
                    unchangedVar += var;
                    first = false;
                }
                unchangedVar += ">>";
                CFGStmtNode newStmt = new CFGStmtNode(leafNode.getIndentation(), unchangedVar, null, CFGStmtNode.StmtType.UNCHANGED);
                newStmt.setSynthetic(true);
                newStmt.InVar = leafNode.OutVar;
                newStmt.OutVar = LeafVar;
                leafNode.addChild(newStmt);
                parentMap.computeIfAbsent(newStmt, k -> new ArrayList<>()).add(leafNode);
            }
        }
    }   

    private void anlayzeUD(){
        for (CFGFuncNode funcNode : callGraph.getFuncNodes()){
            Map<CFGStmtNode, Boolean> stmtUD = new HashMap<>();
            analyzeFuncUD(funcNode, stmtUD);
        }
    }

    private void analyzeFuncUD(CFGFuncNode funcNode, Map<CFGStmtNode, Boolean> stmtUD){
        CFGStmtNode stmtNode = funcNode.getRoot();
        analyzeStmtUD(funcNode, stmtNode, stmtUD);
    }

    private void analyzeStmtUD(CFGFuncNode funcNode, CFGStmtNode stmtNode, Map<CFGStmtNode, Boolean> stmtUD){
        if (stmtUD.containsKey(stmtNode)) {
            return;
        }
        stmtUD.put(stmtNode, true);
        
        // Handle the content of the current node
        String content = stmtNode.getContent();
        for (String var : stmtNode.InVar) {
            Set<String> skip_set = new HashSet<String>(Arrays.asList("info", "pc", "stack"));
            if (skip_set.contains(var)) {
                continue;
            }
            // Build regular expression: variable cannot be letter, number, underscore, and cannot be followed by '
            String pattern = "(?<![\\w_])" + var + "(?!')(?![\\w_])";
            if (content.matches(".*" + pattern + ".*")) {
                // Replace variable, add ' after
                content = content.replaceAll(pattern, var + "'");
            }
        }
        stmtNode.setContent(content);
        
        // Recursively process children
        for (CFGStmtNode child : stmtNode.getChildren()) {
            analyzeStmtUD(funcNode, child, stmtUD);
        }
    }

    public Set<String> VarChangedOneStmt(CFGStmtNode stmt) {
        Set<String> result = new HashSet<>();
        String content = stmt.getContent();
        if (content == null || content.isEmpty()) {
            return result;
        }

        // Detect explicit next-state assignments such as x' = ..., x' \in ...
        for (String var : variables) {
            String primePattern = "(?s)(?<![\\w_])" + Pattern.quote(var) + "'\\s*(=|\\\\in|\\\\subseteq)";
            if (Pattern.compile(primePattern, Pattern.DOTALL).matcher(content).find()) {
                result.add(var);
            }
        }

        // Handle UNCHANGED statements (treat as writing primes for SA purposes)
        if (content.contains("UNCHANGED")) {
            // Match UNCHANGED << ... >> with possible newlines/spacing
            Pattern unchangedListPattern = Pattern.compile("(?s)UNCHANGED\\s*<<([^<>]*)>>");
            java.util.regex.Matcher listMatcher = unchangedListPattern.matcher(content);
            while (listMatcher.find()) {
                String varsSegment = listMatcher.group(1);
                for (String candidate : varsSegment.split(",")) {
                    String trimmed = candidate.trim();
                    if (trimmed.isEmpty()) {
                        continue;
                    }
                    collectUnchangedTarget(trimmed, result);
                }
            }

            // Match single-variable UNCHANGED (ensure not followed by <<)
            Pattern unchangedSinglePattern = Pattern.compile("(?s)UNCHANGED\\s+(?!<<)([^\\s]+)");
            java.util.regex.Matcher singleMatcher = unchangedSinglePattern.matcher(content);
            while (singleMatcher.find()) {
                String target = singleMatcher.group(1).trim();
                if (!target.isEmpty()) {
                    collectUnchangedTarget(target, result);
                }
            }
        }

        return result;
    }

    private void collectUnchangedTarget(String token, Set<String> result) {
        if (variables.contains(token)) {
            result.add(token);
        } else if (callGraph.isAlias(token)) {
            List<String> resolvedVars = callGraph.resolveAlias(token);
            if (resolvedVars != null) {
                result.addAll(resolvedVars);
            }
        }
    }

    private Set<String> getAllLeafVar(CFGStmtNode stmt) {
        List<CFGStmtNode> LeafNode = getAllLeafNode(stmt);
        Set<String> result = new HashSet<>();
        for (CFGStmtNode leafNode : LeafNode) {
            result.addAll(leafNode.OutVar);
        }
        return result;
    }

    private List<CFGStmtNode> getAllLeafNode(CFGStmtNode stmt) {
        // Create a helper method, use Set to track visited nodes
        Set<CFGStmtNode> visited = new HashSet<>();
        List<CFGStmtNode> result = new ArrayList<>();
        getAllLeafNodeHelper(stmt, result, visited);
        return result;
    }

    private void getAllLeafNodeHelper(CFGStmtNode stmt, List<CFGStmtNode> result, Set<CFGStmtNode> visited) {
        // If already visited this node, return
        if (visited.contains(stmt)) {
            return;
        }
        
        // Mark as visited
        visited.add(stmt);
        
        if (!stmt.getChildren().isEmpty()) {
            // Non-leaf node, recursively process its children
            for (CFGStmtNode child : stmt.getChildren()) {
                getAllLeafNodeHelper(child, result, visited);
            }
        } else {
            // Leaf node, add to result list
            result.add(stmt);
        }
    }
    

    private void buildParentMap(CFGStmtNode root) {
        if (root == null || root.getChildren() == null) {
            return;
        }
        for (CFGStmtNode child : root.getChildren()) {
            //System.err.println("child: " + child.getContent() + child);
            addParentMap(child, root);
            buildParentMap(child);
        }
    }

    private void addParentMap(CFGStmtNode stmt, CFGStmtNode parent) {
        List<CFGStmtNode> parents = parentMap.computeIfAbsent(stmt, k -> new ArrayList<>());
        if (!parents.contains(parent)) {
            parents.add(parent);
        }
    }

    private void traverseTree(){
        for (CFGFuncNode funcNode : callGraph.getFuncNodes()){
            CFGStmtNode stmtNode = funcNode.getRoot();
            traverseTreeHelper(stmtNode);
        }
    }

    private void traverseTreeHelper(CFGStmtNode stmtNode){
        // System.err.println("stmtNode: " + stmtNode.getContent());
        // System.err.println("IN: " + stmtNode.InVar);
        // System.err.println("OUT: " + stmtNode.OutVar);
        for (CFGStmtNode child : stmtNode.getChildren()){
            // Print IN and OUT
            traverseTreeHelper(child);
        }
    }

    private void updateNewFuncCallEdge(CFGFuncNode newFuncNode,CFGStmtNode stmt){
        if (stmt.getType() == CFGStmtNode.StmtType.CALL){
            // Traverse all function names for matching
            for (String funcName : callGraph.getFuncNames()) {
                // Build regular expression pattern - function name cannot be letter, number, underscore
                String pattern = "(?<![\\w_])" + funcName + "(?![\\w_])";
                // If find matching
                if (stmt.getContent().matches(".*" + pattern + ".*")) {
                    // Find corresponding target function node
                    CFGFuncNode targetFunc = null;
                    for (CFGFuncNode fn : callGraph.getFuncNodes()) {
                        if (fn.getFuncName().equals(funcName)) {
                            targetFunc = fn;
                            break;
                        }
                    }
                    if (targetFunc != null) {
                        // Check if this edge already exists
                        boolean edgeExists = false;
                        // Assume callGraph has a getCallEdges() method that returns Collection<CFGCALLEdge>
                        // And CFGCALLEdge has getSourceNode(), getCallerFunc(), getCalledFunc() method
                        if (callGraph.getCallEdges() != null) { // Defensive check
                            for (CFGCALLEdge existingEdge : callGraph.getCallEdges()) {
                                if (existingEdge.getSource() == stmt &&
                                    existingEdge.getSourceFunc() == newFuncNode &&
                                    existingEdge.getTarget() == targetFunc) {
                                    // If parameters and return values may also change and affect the uniqueness of the edge, also compare here
                                    edgeExists = true;
                                    break;
                                }
                            }
                        }

                        if (!edgeExists) {
                            // Create new call edge
                            CFGCALLEdge callEdge = new CFGCALLEdge(stmt, newFuncNode, targetFunc, new String[0], null);
                            callGraph.addCallEdge(callEdge);
                        }
                    }
                }
            }
        }
        for (CFGStmtNode child : stmt.getChildren()){
            updateNewFuncCallEdge(newFuncNode, child);
        }
    }

    public void resetInOutVar(CFGStmtNode node){
        node.InVar = new HashSet<>();
        node.OutVar = new HashSet<>();
        for (CFGStmtNode child : node.getChildren()){
            resetInOutVar(child);
        }
    }

    private void prepareForSAPass() {
        clearAllUNCHANGEDStatements();  // Remove ALL UNCHANGED (both synthetic and from source)
        parentMap.clear();
        for (CFGFuncNode funcNode : callGraph.getAllFuncNodes()) {
            CFGStmtNode root = funcNode.getRoot();
            if (root != null) {
                resetInOutVar(root);
            }
        }
    }

    public void checkCuttedFunc(CFGFuncNode funcNode){
        for (CFGStmtNode stmt : funcNode.getRoot().getChildren()){
            checkCuttedFuncHelper(funcNode, stmt);
        }
    }

    private String Call_root_called(CFGFuncNode funcNode){
        String callsite = funcNode.getFuncName();
        if (!funcNode.getParameters().isEmpty()){
            callsite += "(" + "stack.args[1]";
            for (int i = 1; i < funcNode.getParameters().size(); i++){
                callsite += ", " + "stack.args[" + (i + 1) + "]";
            }
            callsite += ")";
        }
        return callsite;
    }

    private String Call_nonroot_called(CFGFuncNode funcNode){
        String callsite = funcNode.getFuncName();
        if (!funcNode.getParameters().isEmpty()){
            callsite += "(" + "info.args[1]";
            for (int i = 1; i < funcNode.getParameters().size(); i++){
                callsite += ", " + "info.args[" + (i + 1) + "]";
            }
            callsite += ")";
        }
        return callsite;
    }

    private String Call_uncalled(CFGFuncNode funcNode){
        String callsite = funcNode.getFuncName();
        if (!funcNode.getParameters().isEmpty()){
            callsite += "(" + funcNode.getParameters().get(0);
            for (int i = 1; i < funcNode.getParameters().size(); i++){
                callsite += ", " + funcNode.getParameters().get(i);
            }
            callsite += ")";
        }
        return callsite;
    }

    private String getUnchangedVar(Set<String> vars){
        String unchangedVar = "UNCHANGED <<";
        boolean first = true;
        for (String var : vars) {
            if (!first) {
                unchangedVar += ", ";
            }
            unchangedVar += var;
            first = false;
        }
        unchangedVar += ">>";
        return unchangedVar;    
    }

    public void checkCuttedFuncHelper(CFGFuncNode funcNode, CFGStmtNode stmt){
        boolean flag = false;
        Set<String> intersection = new HashSet<>(stmt.InVar);
        Set<String> declVar = new HashSet<>();
        if (stmt.getType() == CFGStmtNode.StmtType.CALL){
            List<CFGFuncNode> targetFunc = callGraph.getTargetFunc(stmt);
            for (CFGFuncNode targetFuncNode : targetFunc){
                declVar.addAll(funcVarChange.get(targetFuncNode.getFuncName()));
                if (cuttedFunc.contains(targetFuncNode)){
                    flag = true;
                }
            }
        }
        declVar.addAll(VarChangedOneStmt(stmt));
        intersection.retainAll(declVar);
        // Discuss in different cases:
        if (flag) {
            // If already cut, need to cut this function
            cuttedFunc.add(funcNode);
        } else {
            // If not cut, no need to cut
            if (intersection.isEmpty()){
                // No conflict, no need to cut
                for (CFGStmtNode child : stmt.getChildren()){
                    checkCuttedFuncHelper(funcNode, child);
                }
            } else {
                // Conflict, need to cut
                cuttedFunc.add(funcNode);
            }
        }
    }

    private String setInfoStr(List<String> args, Set<String> temp){
        String infoStr = "info' = [";
        String argsStr = "<<";
        if (!args.isEmpty()){
            argsStr += args.get(0);
            for (int i = 1; i < args.size(); i++){
                argsStr += ", " + args.get(i);
            }
        }
        argsStr += ">>";
        infoStr += "args |-> " + argsStr + ", ";
        // tempStr = [temp1 |-> temp1, temp2 |-> temp2, ...]
        String tempStr;
        if (!temp.isEmpty()) {
            tempStr = "[";
            List<String> tempList = new ArrayList<>(temp);
            tempStr += tempList.get(0) + " |-> " + tempList.get(0);
            for (int i = 1; i < tempList.size(); i++) {
                tempStr += ", " + tempList.get(i) + " |-> " + tempList.get(i);
            }
            tempStr += "]";
        } else {
            tempStr = "<<>>";
        }
        infoStr += "temp |-> " + tempStr;
        infoStr += "]";
        return infoStr;
    }

    private String updateInfoStr(Set<String> temp){
        // If tempVars are a, b, c
        // info' = [temp |-> [a |-> a, b |-> b, c |-> c]] @@ info
        String infoStr = "info' = ";
        // tempStr = [temp |-> [a |-> a, b |-> b, c |-> c]] @@ info   OR    info
        String tempStr = "[temp |-> [";
        if (!temp.isEmpty()) {
            boolean first = true;
            for (String var: temp){
                if (first){
                    tempStr += var + " |-> " + var;
                    first = false;
                } else {
                    tempStr += ", " + var + " |-> " + var;
                }
            }
            tempStr += "]] @@ info";
        } else {
            tempStr = "info";
        }
        infoStr += tempStr;
        return infoStr;
    }

    private String updateStackStr(CFGFuncNode continuationNode, String callsite, String calleeName){
        String arguments = "<< ";
        int start = -1;
        int end = -1;
        if (calleeName != null && !calleeName.isEmpty()) {
            String pattern = calleeName + "(";
            start = callsite.indexOf(pattern);
            if (start != -1) {
                start += pattern.length() - 1; // position of '('
            }
        }
        if (start == -1) {
            start = callsite.indexOf("(");
        }
        // Check if '(' is found
        if (start != -1) {
            int depth = 0;
            for (int i = start; i < callsite.length(); i++) {
                char c = callsite.charAt(i);
                if (c == '(') {
                    depth++;
                } else if (c == ')') {
                    depth--;
                    if (depth == 0) {
                        end = i;
                        break;
                    }
                }
            }
            if (end != -1 && end > start) {
                arguments += callsite.substring(start + 1, end).trim();
            }
        }
        // If parsing failed, arguments remain empty
        arguments += ">>";
        String stackStr = "stack' = Append(stack, [backsite |-> \"" + continuationNode.getFuncName() + "\", args |-> " + arguments + ", info |-> info'])";
        return stackStr;
    }

    private CFGFuncNode createEntryPushFunction(CFGFuncNode funcNode, CFGFuncNode continuationNode, String calleeName, CFGStmtNode originalStmt, Set<String> tempVarsThisFunc, String nextPc) {
        String pushFuncName = funcNode.getFuncName() + "_push_" + continuationNode.getID();
        CFGFuncNode pushFuncNode = new CFGFuncNode(pushFuncName, funcNode.getParameters(), continuationNode.getID());
        pushFuncNode.setInvocationKind(CFGFuncNode.InvocationKind.CALLED);
        funcVarChange.putIfAbsent(pushFuncNode.getFuncName(), new HashSet<>());
        CFGStmtNode pushRoot = new CFGStmtNode(0, "root", null, CFGStmtNode.StmtType.ROOT);
        pushFuncNode.setRoot(pushRoot);

        CFGStmtNode infoStmt = new CFGStmtNode(originalStmt.getIndentation(), setInfoStr(funcNode.getParameters(), tempVarsThisFunc), null, CFGStmtNode.StmtType.NORMAL);
        CFGStmtNode stackStmt = new CFGStmtNode(originalStmt.getIndentation(), updateStackStr(continuationNode, originalStmt.getContent(), calleeName), null, CFGStmtNode.StmtType.NORMAL);
        CFGStmtNode pcStmt = new CFGStmtNode(originalStmt.getIndentation(), "pc' = \"" + nextPc + "\"", null, CFGStmtNode.StmtType.NORMAL);

        pushRoot.addChild(infoStmt);
        infoStmt.addChild(stackStmt);
        stackStmt.addChild(pcStmt);

        return pushFuncNode;
    }

    private void updateNewFuncTempVars (CFGFuncNode newFuncNode, Set<String> temp)  {
        if (temp.isEmpty()){
            return;
        }
        // Check all CFGStmtNode in newFuncNode
        // If a statement uses a variable in tempVars, replace it with a variable in info, the matching rule is that var string is not letter, number, underscore, then it is considered a match
        // Example: uses a variable, replace with info.temp.a
        List<CFGStmtNode> StmtNodelist = new ArrayList<>(newFuncNode.getRoot().getChildren());
        while (!StmtNodelist.isEmpty()){
            CFGStmtNode stmt = StmtNodelist.remove(0);
            String content = stmt.getContent();
            for (String var : temp) {
                // Pattern to match variable references but NOT record field names
                // Field names in TLA+ records look like: [field |-> value] or , field |-> value
                // We need to avoid replacing "term" in "term |->" but replace "term" in "-> term"
                String pattern = "(?<!\\w)(?<!info\\.temp\\.)" + var + "(?!\\w)(?!\\s*\\|->)";

                // System.err.println("content: " + content);
                // System.err.println("var: " + var);
                // Add (?s) flag at the beginning of the regular expression, so that . (dot) can match any character including line breaks
                if (content.matches("(?s).*" + pattern + ".*")) {
                    // System.err.println("tempVars1111: " + temp);
                    content = content.replaceAll(pattern, "info.temp." + var);
                    stmt.setContent(content);
                }
            }
            StmtNodelist.addAll(stmt.getChildren());
        }
    }
    
    private void updateFuncVarChange(){
        for (CFGFuncNode funcNode : callGraph.getFuncNodes()){
            Set<String> varChange = new HashSet<>();
            List<CFGStmtNode> leafNodes = getAllLeafNode(funcNode.getRoot());
            for (CFGStmtNode leafNode : leafNodes){
                varChange.addAll(leafNode.OutVar);
            }
            funcVarChange.put(funcNode.getFuncName(), varChange);
            funcNode.setPureExpression(varChange.isEmpty());
        }
    }

    /**
     * Print IN and OUT variable sets for each statement in each function for debugging
     */
    public void printInOutVars() {
        System.err.println("=== DEBUG: Printing IN/OUT variable sets for each statement ===");
        for (CFGFuncNode funcNode : callGraph.getFuncNodes()) {
            System.err.println("\nFunction: " + funcNode.getFuncName());
            System.err.println("Parameters: " + funcNode.getParameters());
            System.err.println("---------------------------------------");
            printStmtInOutVars(funcNode.getRoot(), 0);
        }
        System.err.println("\n=== DEBUG: Printing completed ===\n");
    }

    /**
     * Recursively print IN and OUT variable sets for statement nodes
     * @param stmt statement node
     * @param depth indentation depth
     */
    private void printStmtInOutVars(CFGStmtNode stmt, int depth) {
        // Generate indentation
        String indent = "";
        for (int i = 0; i < depth; i++) {
            indent += "  ";
        }
        
        // Print statement information
        System.err.println(indent + "Statement [" + stmt.getType() + "]: " + 
                          (stmt.getContent().length() > 80 ? 
                           stmt.getContent().substring(0, 80) + "..." : 
                           stmt.getContent()));
        
        // Print IN variable set
        System.err.println(indent + "  IN:  " + formatVarSet(stmt.InVar));
        
        // Print OUT variable set
        System.err.println(indent + "  OUT: " + formatVarSet(stmt.OutVar));
        
        // Print temporary variables if any
        if (stmt.getTemporaryVariables() != null && !stmt.getTemporaryVariables().isEmpty()) {
            Set<String> tempVarSet = new HashSet<>(stmt.getTemporaryVariables());
            System.err.println(indent + "  TEMP: " + formatVarSet(tempVarSet));
        }
        
        System.err.println(indent + "  ---");
        
        // Recursively print child nodes
        for (CFGStmtNode child : stmt.getChildren()) {
            printStmtInOutVars(child, depth + 1);
        }
    }

    /**
     * Format variable set as string for printing
     * @param varSet variable set
     * @return formatted string
     */
    private String formatVarSet(Set<String> varSet) {
        if (varSet == null || varSet.isEmpty()) {
            return "{}";
        }
        
        List<String> sortedVars = new ArrayList<>(varSet);
        Collections.sort(sortedVars);
        
        StringBuilder sb = new StringBuilder();
        sb.append("{");
        for (int i = 0; i < sortedVars.size(); i++) {
            if (i > 0) sb.append(", ");
            sb.append(sortedVars.get(i));
        }
        sb.append("}");
        
        return sb.toString();
    }

    /**
     * Print function variable change information for debugging
     */
    public void printFuncVarChange() {
        System.err.println("\n=== DEBUG: Printing function variable change information ===");
        for (String funcName : callGraph.getFuncNames()) {
            Set<String> varChange = funcVarChange.get(funcName);
            System.err.println("Function " + funcName + " changed variables: " + formatVarSet(varChange));
        }
        System.err.println("=== DEBUG: Function variable change information completed ===\n");
    }

    /**
     * Print cut function information for debugging
     */
    public void printCuttedFuncInfo() {
        System.err.println("\n=== DEBUG: Printing cut function information ===");
        System.err.println("Number of cut functions: " + cuttedFunc.size());
        for (CFGFuncNode funcNode : cuttedFunc) {
            System.err.println("  - " + funcNode.getFuncName());
        }

        int entryCount = 0;
        int calledCount = 0;
        for (CFGFuncNode funcNode : callGraph.getFuncNodes()) {
            if (funcNode.isEntryPoint()) {
                entryCount++;
            } else {
                calledCount++;
            }
        }
        System.err.println("Number of entry functions: " + entryCount);
        System.err.println("Number of called functions: " + calledCount);
        System.err.println("=== DEBUG: Cut function information completed ===\n");
    }

    /**
     * Print detected variables for debugging
     */
    public void printDetectedVariables() {
        System.err.println("\n=== DEBUG: Detected Variables ===");
        System.err.println("Total variables detected: " + variables.size());
        for (String var : variables) {
            System.err.println("  - " + var);
        }
        System.err.println("=== DEBUG: Variables list completed ===\n");
    }

    private void clearSyntheticUNCHANGED() {
        removeUNCHANGEDNodes(true);
    }

    public void clearAllUNCHANGEDStatements() {
        removeUNCHANGEDNodes(false);
    }

    private void removeUNCHANGEDNodes(boolean syntheticOnly) {
        for (CFGFuncNode funcNode : callGraph.getAllFuncNodes()) {
            removeUNCHANGEDHelper(funcNode.getRoot(), syntheticOnly);
        }
    }
    
    private void removeUNCHANGEDHelper(CFGStmtNode stmtNode, boolean syntheticOnly) {
        if (stmtNode == null) {
            return;
        }
        List<CFGStmtNode> children = stmtNode.getChildren();
        if (children == null || children.isEmpty()) {
            return;
        }

        // Check if current node is a branch statement
        boolean isBranchStatement = stmtNode.getType() == CFGStmtNode.StmtType.IF_ELSE ||
                                   stmtNode.getType() == CFGStmtNode.StmtType.CASE ||
                                   stmtNode.getType() == CFGStmtNode.StmtType.DISJUNCTION;

        for (int i = 0; i < children.size();) {
            CFGStmtNode child = children.get(i);
            boolean isTarget = child.getType() == CFGStmtNode.StmtType.UNCHANGED;
            if (isTarget && (!syntheticOnly || child.isSynthetic())) {
                if (isBranchStatement) {
                    // If parent is a branch statement, replace with empty UNCHANGED
                    child.setContent("UNCHANGED <<>>");
                    i++;
                } else {
                    // Otherwise, remove the node and promote its children
                    List<CFGStmtNode> grandChildren = new ArrayList<>(child.getChildren());
                    children.remove(i);
                    if (!grandChildren.isEmpty()) {
                        children.addAll(i, grandChildren);
                    }
                    // Do not increment i so we process newly inserted grandchildren (if any)
                    continue;
                }
            } else {
                removeUNCHANGEDHelper(child, syntheticOnly);
                i++;
            }
        }
    }
}
__SPECULAR_FILE_END__
cat > 'tools/cfa/src/main/java/CFG/SANYCFGBuilder.java' <<'__SPECULAR_FILE_END__'
package CFG;

import java.util.*;
import java.util.regex.Pattern;

import tla2sany.st.Location;
import tla2sany.st.TreeNode;
import tla2sany.parser.SyntaxTreeNode;
import tla2sany.semantic.*;

/**
 * CFG Builder using SANY AST instead of ANTLR
 * Builds control flow graph from TLA+ specifications parsed by TLC's SANY parser
 */
public class SANYCFGBuilder {
    private static final String IGNORE_OPERATORS = "^(Init|Next|Spec|TypeOK|TypeInvariant)";
    private List<String> constants = new ArrayList<>();
    private List<String> variables = new ArrayList<>();
    private List<CFGFuncNode> cfgFuncNodes = new ArrayList<>();
    private int indentationLevel = 0;
    private String originalSource;
    private int[] lineOffsets;
    private List<String> modulePrelude = new ArrayList<>();
    private List<String> modulePostlude = new ArrayList<>();
    private String moduleName;
    private static final Pattern MODULE_END_LINE_PATTERN = Pattern.compile("(?m)^\\s*====\\s*$\\R?");
    
    // SANY AST node kind constants
    private static final int N_Module = 382;
    private static final int N_Body = 334;
    private static final int N_OperatorDefinition = 389;
    private static final int N_VariableDeclaration = 426;
    private static final int N_ConstantDeclaration = 327; // Approximate
    private static final int N_ConjList = 341;
    private static final int N_DisjList = 344;
    private static final int N_ConjItem = 340;
    private static final int N_DisjItem = 343;
    private static final int N_InfixExpr = 371;
    private static final int N_GeneralId = 358;
    private static final int N_Number = 385;
    private static final int N_Identifier = 289;
    private static final int N_IdentLHS = 366;
    private static final int N_ParenExpr = 393;
    
    // Additional node types for complex expressions (corrected from AST analysis)
    private static final int N_IfThenElse = 369;
    private static final int N_Case = 336;
    private static final int N_CaseArm = 337;
    private static final int N_OtherArm = 390;
    private static final int N_LetIn = 380;
    private static final int N_LetDefinitions = 379;
    private static final int N_LetExpr = 379; // Keep for backward compatibility
    private static final int N_LetDef = 377;
    private static final int N_ChooseExpr = 338;
    private static final int N_UnBoundedOrBoundedChoose = 424;
    private static final int N_MaybeBound = 381;
    private static final int N_BoundedQuant = 335;
    private static final int N_QuantBound = 408;
    private static final int N_Except = 346;
    private static final int N_ExceptSpec = 348;
    private static final int N_ExceptComponent = 347;
    private static final int N_SetExpr = 410;
    private static final int N_ExistsExpr = 348;
    private static final int N_ForallExpr = 355;
    private static final int N_UnchangedExpr = 422;
    private static final int N_PrefixExpr = 399;
    private static final int N_PostfixExpr = 395;
    private static final int N_GenPrefixOp = 362;
    private static final int N_ParamDeclaration = 392;
    private static final int N_ConsDecl = 342;
    private static final int N_IdentDecl = 363;
    private static final int N_FunctionDefinition = 356;
    
    private static final String IMAGE_BEGIN_MODULE = "N_BeginModule";
    private static final String IMAGE_END_MODULE = "N_EndModule";
    private static final Set<String> MODULE_DIRECTIVE_IMAGES = new HashSet<>(Arrays.asList(
        "N_Extends",
        "N_ModuleDefinition",
        "N_NewSymb",
        "N_UseOrHide",
        "N_Instance",
        "N_NonLocalInstance",
        "N_StructOp",
        "N_TempDecl"
    ));

    private static final Set<String> DECLARATION_PRESERVE_IMAGES = new HashSet<>(Arrays.asList(
        "N_AssumeDecl",
        "N_Assumption",
        "N_ActDecl",
        "N_Recursive",
        "N_FunctionDefinition"
    ));

    private static final Set<String> PROOF_TOLERATED_IMAGES = new HashSet<>(Arrays.asList(
        "N_Theorem",
        "N_NumberedAssumeProve",
        "N_AssumeProve"
    ));

    private static final Set<String> PROOF_REJECT_IMAGES = new HashSet<>(Arrays.asList(
        "N_Proof",
        "N_ProofStep",
        "N_ProofStatement",
        "N_ProofLet",
        "N_ProofName",
        "N_InnerProof",
        "N_LeafProof",
        "N_TerminalProof",
        "N_QEDStep",
        "N_DefStep",
        "N_HaveStep",
        "N_TakeStep",
        "N_WitnessStep",
        "N_PickStep",
        "N_CaseStep",
        "N_NumerableStep",
        "N_AssertStep",
        "N_CaseStatement",
        "N_ChooseStatement"
    ));
    
    public List<String> getVariables() { return variables; }
    public List<String> getConstants() { return constants; }
    public List<CFGFuncNode> getCfgFuncNodes() { return cfgFuncNodes; }
    public void setCfgFuncNodes(List<CFGFuncNode> nodes) {
        this.cfgFuncNodes = new ArrayList<>(nodes);
    }
    public List<String> getModulePrelude() { return Collections.unmodifiableList(modulePrelude); }
    public List<String> getModulePostlude() { return Collections.unmodifiableList(modulePostlude); }
    public String getModuleName() { return moduleName; }
    
    /**
     * Build CFG from SANY AST root node
     */
    public void buildCFG(ModuleNode moduleNode, String sourceText) {
        // Reset state
        constants = new ArrayList<>();
        variables = new ArrayList<>();
        cfgFuncNodes = new ArrayList<>();
        modulePrelude = new ArrayList<>();
        modulePostlude = new ArrayList<>();
        indentationLevel = 0;
        moduleName = moduleNode != null ? moduleNode.getName().toString() : null;
        originalSource = sourceText;
        lineOffsets = computeLineOffsets(sourceText);

        if (moduleNode == null) {
            return;
        }

        TreeNode rootNode = moduleNode.getTreeNode();
        if (rootNode instanceof SyntaxTreeNode) {
            SyntaxTreeNode stn = (SyntaxTreeNode) rootNode;
            if (stn.getKind() == N_Module) {
                visitModule(stn);
            }
        }

        // Ensure Nil is in constants (required by CFA transformation)
        if (!constants.contains("Nil")) {
            constants.add("Nil");
        }
    }
    
    private void visitModule(SyntaxTreeNode moduleNode) {
        TreeNode[] children = moduleNode.heirs();
        if (children == null) return;
        
        for (TreeNode child : children) {
            if (!(child instanceof SyntaxTreeNode)) {
                continue;
            }
            SyntaxTreeNode stn = (SyntaxTreeNode) child;
            String image = stn.getImage();

            if (IMAGE_BEGIN_MODULE.equals(image)) {
                String snippet = sanitizeModuleBeginSnippet(extractSourceFragment(stn));
                if (snippet != null && !snippet.isEmpty()) {
                    modulePrelude.add(snippet);
                }
            } else if (IMAGE_END_MODULE.equals(image)) {
                modulePostlude.add(extractSourceFragment(stn));
            } else if (image != null && MODULE_DIRECTIVE_IMAGES.contains(image)) {
                modulePrelude.add(extractSourceFragment(stn));
            } else if (image != null && PROOF_TOLERATED_IMAGES.contains(image)) {
                ensureNoRejectedProofNodes(stn);
                modulePrelude.add(extractSourceFragment(stn));
            } else if ("N_ParamDeclaration".equals(image)) {
                handleParamDeclaration(stn);
            } else if (image != null && DECLARATION_PRESERVE_IMAGES.contains(image)) {
                modulePrelude.add(extractSourceFragment(stn));
            } else if (stn.getKind() == N_Body) {
                visitBody(stn);
            } else if (image != null && PROOF_REJECT_IMAGES.contains(image)) {
                throw new UnsupportedOperationException("Proof constructs are not supported: " + image);
            }
        }
    }
    
    /**
     * Visit module body - handles declarations (variables, constants, operators)
     */
    private void visitBody(SyntaxTreeNode bodyNode) {
        TreeNode[] children = bodyNode.heirs();
        if (children == null) return;
        
        for (TreeNode child : children) {
            if (child instanceof SyntaxTreeNode) {
                SyntaxTreeNode stn = (SyntaxTreeNode) child;
                
                String image = stn.getImage();
                if (image != null && MODULE_DIRECTIVE_IMAGES.contains(image)) {
                    modulePrelude.add(extractSourceFragment(stn));
                    continue;
                }
                if (image != null && PROOF_TOLERATED_IMAGES.contains(image)) {
                    ensureNoRejectedProofNodes(stn);
                    modulePrelude.add(extractSourceFragment(stn));
                    continue;
                }
                if (image != null && PROOF_REJECT_IMAGES.contains(image)) {
                    throw new UnsupportedOperationException("Proof constructs are not supported: " + image);
                }
                if ("N_ParamDeclaration".equals(image)) {
                    handleParamDeclaration(stn);
                    continue;
                }
                if (image != null && DECLARATION_PRESERVE_IMAGES.contains(image)) {
                    modulePrelude.add(extractSourceFragment(stn));
                    continue;
                }
                
                switch (stn.getKind()) {
                    case N_VariableDeclaration:
                        visitVariableDeclaration(stn);
                        break;
                    case N_ConstantDeclaration:
                        visitConstantDeclaration(stn);
                        break;
                    case N_OperatorDefinition:
                        visitOperatorDefinition(stn);
                        break;
                    // Add other declaration types as needed
                }
            }
        }
    }
    
    private int[] computeLineOffsets(String source) {
        if (source == null) {
            return null;
        }
        List<Integer> offsets = new ArrayList<>();
        offsets.add(0);
        int length = source.length();
        for (int i = 0; i < length; i++) {
            if (source.charAt(i) == '\n') {
                offsets.add(i + 1);
            }
        }
        if (offsets.isEmpty() || offsets.get(offsets.size() - 1) != length) {
            offsets.add(length);
        }
        return offsets.stream().mapToInt(Integer::intValue).toArray();
    }

    private String extractSourceFragment(SyntaxTreeNode node) {
        if (node == null) {
            return "";
        }
        if (originalSource == null || lineOffsets == null) {
            return node.toString();
        }
        Location location = node.getLocation();
        if (location == null) {
            return node.toString();
        }

        int beginLine = Math.max(1, location.beginLine());
        int endLine = Math.max(beginLine, location.endLine());
        int lastLineIndex = Math.max(0, lineOffsets.length - 2);

        int startIdx = lineOffsets[Math.min(lastLineIndex, Math.max(0, beginLine - 1))];
        int endIdx = lineOffsets[Math.min(lineOffsets.length - 1, Math.max(0, endLine))];

        startIdx = Math.max(0, Math.min(originalSource.length(), startIdx));
        endIdx = Math.max(startIdx, Math.min(originalSource.length(), endIdx));

        return originalSource.substring(startIdx, endIdx);
    }

    private String sanitizeModuleBeginSnippet(String snippet) {
        if (snippet == null || snippet.isEmpty()) {
            return snippet;
        }
        return MODULE_END_LINE_PATTERN.matcher(snippet).replaceAll("");
    }

    private void ensureNoRejectedProofNodes(SyntaxTreeNode node) {
        if (node == null) {
            return;
        }
        Deque<TreeNode> stack = new ArrayDeque<>();
        stack.push(node);
        while (!stack.isEmpty()) {
            TreeNode current = stack.pop();
            if (!(current instanceof SyntaxTreeNode)) {
                continue;
            }
            SyntaxTreeNode stn = (SyntaxTreeNode) current;
            String image = stn.getImage();
            if (image != null && PROOF_REJECT_IMAGES.contains(image)) {
                throw new UnsupportedOperationException("Proof constructs are not supported: " + image);
            }
            TreeNode[] children = stn.heirs();
            if (children != null) {
                for (TreeNode child : children) {
                    if (child != null) {
                        stack.push(child);
                    }
                }
            }
        }
    }

    private void handleParamDeclaration(SyntaxTreeNode paramDeclNode) {
        modulePrelude.add(extractSourceFragment(paramDeclNode));
        collectConstantsFromParamDeclaration(paramDeclNode);
    }

    private void collectConstantsFromParamDeclaration(SyntaxTreeNode paramDeclNode) {
        Deque<SyntaxTreeNode> stack = new ArrayDeque<>();
        stack.push(paramDeclNode);
        while (!stack.isEmpty()) {
            SyntaxTreeNode current = stack.pop();
            if (current.getKind() == N_IdentDecl) {
                if (!identDeclHasPlaceholder(current)) {
                    String constantName = extractFirstIdentifier(current);
                    if (constantName != null && !constantName.isEmpty() && !constants.contains(constantName)) {
                        constants.add(constantName);
                    }
                }
            }
            TreeNode[] children = current.heirs();
            if (children != null) {
                for (TreeNode child : children) {
                    if (child instanceof SyntaxTreeNode) {
                        stack.push((SyntaxTreeNode) child);
                    }
                }
            }
        }
    }

    private boolean identDeclHasPlaceholder(SyntaxTreeNode identDecl) {
        TreeNode[] children = identDecl.heirs();
        if (children == null) {
            return false;
        }
        for (TreeNode child : children) {
            if (child instanceof SyntaxTreeNode) {
                String image = ((SyntaxTreeNode) child).getImage();
                if ("(".equals(image) || ")".equals(image) || "_".equals(image)) {
                    return true;
                }
            }
        }
        return false;
    }
    
    /**
     * Visit constant declaration and extract constant names
     */
    private void visitConstantDeclaration(SyntaxTreeNode constDeclNode) {
        // Extract constant names from declaration
        List<String> constNames = extractIdentifiers(constDeclNode);
        constants.addAll(constNames);
    }
    
    private void visitVariableDeclaration(SyntaxTreeNode varDeclNode) {
        // Extract variable names from declaration
        List<String> varNames = extractIdentifiers(varDeclNode);
        variables.addAll(varNames);
    }
    
    private void visitOperatorDefinition(SyntaxTreeNode opDefNode) {
        // Extract function name and parameters
        String functionName = extractOperatorName(opDefNode);
        List<String> parameters = extractOperatorParameters(opDefNode);
        
        // Check if this is an operator we should ignore
        Pattern ignorePattern = Pattern.compile(IGNORE_OPERATORS);
        if (ignorePattern.matcher(functionName).find()) {
            return;
        }
        
        // Create root CFG node
        CFGStmtNode rootNode = new CFGStmtNode(indentationLevel, "root", null, CFGStmtNode.StmtType.ROOT);
        
        indentationLevel++;
        
        SyntaxTreeNode bodyExprNode = extractOperatorBodyNode(opDefNode);
        CFGFuncNode cfgFuncNode = new CFGFuncNode(functionName, parameters);
        if (bodyExprNode != null) {
            cfgFuncNode.setOriginalExpression(reconstructExpression(bodyExprNode));
            CFGStmtNode bodyNode = visitExpressionNode(bodyExprNode);
            if (bodyNode != null) {
                rootNode.addChild(bodyNode);
            }
        }
        
        indentationLevel--;
        
        // Create CFGFuncNode
        cfgFuncNode.setRoot(rootNode);
        cfgFuncNodes.add(cfgFuncNode);
    }
    
    /**
     * Visit operator body - handles the actual logic statements in operator definitions
     * This method looks for the expression part after the == token and processes it
     */
    private SyntaxTreeNode extractOperatorBodyNode(SyntaxTreeNode opDefNode) {
        TreeNode[] children = opDefNode.heirs();
        if (children == null) return null;
        
        // Look for the expression part (usually after == token)
        // We need to find the actual body expression, not just the operator signature
        boolean foundEquals = false;
        for (TreeNode child : children) {
            // Skip until we find the == token or equivalent
            String tokenText = child.toString();
            if ("=".equals(tokenText) || "==".equals(tokenText) || "≜".equals(tokenText)) {
                foundEquals = true;
                continue;
            }
            
            // Process the expression after ==
            if (foundEquals && child instanceof SyntaxTreeNode) {
                return (SyntaxTreeNode) child;
            }
        }
        
        // Fallback: if no == found, try to find any expression-like node
        for (TreeNode child : children) {
            if (child instanceof SyntaxTreeNode) {
                SyntaxTreeNode stn = (SyntaxTreeNode) child;
                
                // Check if this looks like a statement or expression
                if (isStatementOrExpression(stn)) {
                    return stn;
                }
            }
        }
        
        return null;
    }
    
    /**
     * Check if a node represents a statement or expression
     */
    private boolean isStatementOrExpression(SyntaxTreeNode node) {
        int kind = node.getKind();
        return kind == N_ConjList || kind == N_DisjList || 
               kind == N_IfThenElse || kind == N_Case || 
               kind == N_LetExpr || kind == N_ChooseExpr || 
               kind == N_SetExpr || kind == N_ExistsExpr || 
               kind == N_ForallExpr || kind == N_InfixExpr || 
               kind == N_ParenExpr || kind == N_GeneralId || 
               kind == N_Number || kind == N_UnchangedExpr;
    }
    
    /**
     * Visit IF-THEN-ELSE expression
     * Creates conditional branching: condition -> THEN branch, ELSE branch
     * Based on actual SANY AST structure: IF, condition, THEN, then-body, ELSE, else-body
     */
    private CFGStmtNode visitIfExpression(SyntaxTreeNode ifExprNode) {
        TreeNode[] children = ifExprNode.heirs();
        if (children == null || children.length < 6) return null;
        
        // Based on AST analysis:
        // children[0] = IF token
        // children[1] = condition expression
        // children[2] = THEN token
        // children[3] = then-body expression  
        // children[4] = ELSE token
        // children[5] = else-body expression
        
        SyntaxTreeNode conditionNode = null;
        SyntaxTreeNode thenBodyNode = null;
        SyntaxTreeNode elseBodyNode = null;
        
        if (children[1] instanceof SyntaxTreeNode) {
            conditionNode = (SyntaxTreeNode) children[1];
        }
        if (children[3] instanceof SyntaxTreeNode) {
            thenBodyNode = (SyntaxTreeNode) children[3];
        }
        if (children[5] instanceof SyntaxTreeNode) {
            elseBodyNode = (SyntaxTreeNode) children[5];
        }
        
        // Create IF statement node
        String conditionText = conditionNode != null ? reconstructExpression(conditionNode) : "unknown";
        CFGStmtNode ifStmt = new CFGStmtNode(indentationLevel, "IF " + conditionText + " THEN", ifExprNode, CFGStmtNode.StmtType.IF_ELSE);
        
        indentationLevel++;
        
        // Process THEN branch
        CFGStmtNode thenNode = new CFGStmtNode(indentationLevel, "THEN", null, CFGStmtNode.StmtType.SKIP);
        if (thenBodyNode != null) {
            CFGStmtNode thenBody = visitExpressionNode(thenBodyNode);
            if (thenBody != null) {
                thenNode.addChild(thenBody);
            }
        }
        
        // Process ELSE branch
        CFGStmtNode elseNode = new CFGStmtNode(indentationLevel, "ELSE", null, CFGStmtNode.StmtType.NORMAL);
        if (elseBodyNode != null) {
            CFGStmtNode elseBody = visitExpressionNode(elseBodyNode);
            if (elseBody != null) {
                elseNode.addChild(elseBody);
            }
        }
        
        indentationLevel--;
        
        // Connect IF statement with both branches
        ifStmt.addChild(thenNode);
        ifStmt.addChild(elseNode);
        
        return ifStmt;
    }
    
    /**
     * Visit CASE expression
     * Creates multi-way branching: condition1 -> body1, condition2 -> body2, OTHER -> default
     * Based on actual SANY AST structure: CASE, CaseArm, [], CaseArm, [], OtherArm
     */
    private CFGStmtNode visitCaseExpression(SyntaxTreeNode caseExprNode) {
        TreeNode[] children = caseExprNode.heirs();
        if (children == null || children.length == 0) return null;
        
        // Create CASE root with CASE type as container for branches (empty content)
        CFGStmtNode caseRoot = new CFGStmtNode(indentationLevel, "", null, CFGStmtNode.StmtType.CASE);
        
        indentationLevel++;
        
        // Process case arms and other arms
        boolean isFirst = true;
        for (TreeNode child : children) {
            if (child instanceof SyntaxTreeNode) {
                SyntaxTreeNode armNode = (SyntaxTreeNode) child;
                
                if (armNode.getKind() == N_CaseArm) {
                    // Regular case arm: condition -> body
                    CFGStmtNode caseArm = processCaseArm(armNode, isFirst);
                    if (caseArm != null) {
                        caseRoot.addChild(caseArm);
                    }
                    isFirst = false;
                } else if (armNode.getKind() == N_OtherArm) {
                    // OTHER arm: default case
                    CFGStmtNode otherArm = processOtherArm(armNode);
                    if (otherArm != null) {
                        caseRoot.addChild(otherArm);
                    }
                }
            }
        }
        
        indentationLevel--;
        
        return caseRoot;
    }
    
    /**
     * Process a single case arm
     * Based on AST structure: condition, ->, body
     */
    private CFGStmtNode processCaseArm(SyntaxTreeNode armNode, boolean isFirst) {
        TreeNode[] children = armNode.heirs();
        if (children == null || children.length < 3) return null;
        
        // Based on AST analysis:
        // children[0] = condition expression
        // children[1] = -> token
        // children[2] = body expression
        
        SyntaxTreeNode conditionNode = null;
        SyntaxTreeNode bodyNode = null;
        
        if (children[0] instanceof SyntaxTreeNode) {
            conditionNode = (SyntaxTreeNode) children[0];
        }
        if (children[2] instanceof SyntaxTreeNode) {
            bodyNode = (SyntaxTreeNode) children[2];
        }
        
        String conditionText = conditionNode != null ? reconstructExpression(conditionNode) : "unknown";
        String prefix = isFirst ? "CASE " : "[] ";
        
        CFGStmtNode caseNode = new CFGStmtNode(indentationLevel, prefix + conditionText + " ->", armNode, CFGStmtNode.StmtType.CASE_ARM);
        
        // Process body
        if (bodyNode != null) {
            CFGStmtNode body = visitExpressionNode(bodyNode);
            if (body != null) {
                caseNode.addChild(body);
            }
        }
        
        return caseNode;
    }
    
    /**
     * Process OTHER arm
     * Based on AST structure: OTHER, ->, body
     */
    private CFGStmtNode processOtherArm(SyntaxTreeNode otherNode) {
        TreeNode[] children = otherNode.heirs();
        if (children == null || children.length < 3) return null;
        
        // Based on AST analysis:
        // children[0] = OTHER token
        // children[1] = -> token
        // children[2] = body expression
        
        SyntaxTreeNode bodyNode = null;
        if (children[2] instanceof SyntaxTreeNode) {
            bodyNode = (SyntaxTreeNode) children[2];
        }
        
        CFGStmtNode otherArm = new CFGStmtNode(indentationLevel, "[] OTHER ->", otherNode, CFGStmtNode.StmtType.CASE_ARM);
        
        // Process body
        if (bodyNode != null) {
            CFGStmtNode body = visitExpressionNode(bodyNode);
            if (body != null) {
                otherArm.addChild(body);
            }
        }
        
        return otherArm;
    }
    
    /**
     * Visit LET-IN expression
     * Creates temporary variable scope: LET definitions IN body
     * Based on actual SANY AST structure analysis
     */
    private CFGStmtNode visitLetExpression(SyntaxTreeNode letExprNode) {
        TreeNode[] children = letExprNode.heirs();
        if (children == null || children.length < 4) return null;
        
        // Based on AST analysis:
        // children[0] = LET token
        // children[1] = N_LetDefinitions (contains all definitions)
        // children[2] = IN token
        // children[3] = body expression
        
        SyntaxTreeNode definitionsNode = null;
        SyntaxTreeNode inTokenNode = null;
        SyntaxTreeNode inBodyNode = null;

        if (children[1] instanceof SyntaxTreeNode) {
            definitionsNode = (SyntaxTreeNode) children[1];
        }
        if (children[2] instanceof SyntaxTreeNode) {
            inTokenNode = (SyntaxTreeNode) children[2];
        }
        if (children[3] instanceof SyntaxTreeNode) {
            inBodyNode = (SyntaxTreeNode) children[3];
        }
        
        // Build definitions text and extract temporary variables
        String definitionsText = "";
        List<String> tempVars = new ArrayList<>();
        
        if (definitionsNode != null) {
            definitionsText = extractSourceFragment(definitionsNode);
            if (definitionsText != null) {
                definitionsText = definitionsText.replaceAll("[ \\t\\f\\r\\n]+$", "");

                // Remove base indentation while preserving relative indentation
                String[] lines = definitionsText.split("\n", -1);
                if (lines.length > 0) {
                    // Find minimum indentation (from first line)
                    int minIndent = 0;
                    for (int i = 0; i < lines[0].length(); i++) {
                        if (lines[0].charAt(i) == ' ' || lines[0].charAt(i) == '\t') {
                            minIndent++;
                        } else {
                            break;
                        }
                    }

                    // Remove minimum indentation from all lines
                    StringBuilder normalized = new StringBuilder();
                    for (int i = 0; i < lines.length; i++) {
                        String line = lines[i];
                        if (line.length() >= minIndent) {
                            normalized.append(line.substring(minIndent));
                        } else {
                            normalized.append(line);
                        }
                        if (i < lines.length - 1) {
                            normalized.append("\n");
                        }
                    }
                    definitionsText = normalized.toString();
                }
            } else {
                definitionsText = "";
            }
            
            // Extract temporary variable names from definitions
            TreeNode[] defChildren = definitionsNode.heirs();
            if (defChildren != null) {
                for (TreeNode defChild : defChildren) {
                    if (defChild instanceof SyntaxTreeNode) {
                        SyntaxTreeNode defNode = (SyntaxTreeNode) defChild;
                        if (defNode.getKind() == N_LetDef || defNode.getKind() == N_OperatorDefinition) {
                            String tempVar = extractTempVariableFromDef(defNode);
                            if (tempVar != null && !tempVar.isEmpty()) {
                                tempVars.add(tempVar);
                            }
                        }
                    }
                }
            }
        }
        
        // Create LET node with definitions
        // Note: definitionsText already contains "LET" keyword from source (base indentation removed)
        String letContent = definitionsText;
        if (!definitionsText.endsWith("\n")) {
            letContent += "\n";
        }
        // IN should be indented 4 spaces more than LET
        letContent += "    IN";
        CFGStmtNode letNode = new CFGStmtNode(indentationLevel, letContent, letExprNode, CFGStmtNode.StmtType.LET);
        letNode.setTemporaryVariables(tempVars);

        if (letContent.contains("canVote")) {
            System.err.println("DEBUG: Created LET node with type: " + letNode.getType());
        }
        
        // Process IN body recursively
        if (inBodyNode != null) {
            CFGStmtNode inBody = visitExpressionNode(inBodyNode);
            if (inBody != null) {
                letNode.addChild(inBody);
            }
        }
        
        return letNode;
    }
    
    /**
     * Visit CHOOSE expression
     * CHOOSE expressions are treated as normal expressions (like x + y)
     * They don't need special tree structure, just text reconstruction
     */
    private CFGStmtNode visitChooseExpression(SyntaxTreeNode chooseExprNode) {
        String chooseText = reconstructExpression(chooseExprNode);
        return new CFGStmtNode(indentationLevel, chooseText, chooseExprNode, CFGStmtNode.StmtType.NORMAL);
    }
    
    /**
     * Visit set expression
     * Creates set operations: {elements} or {x \in S : P(x)}
     */
    private CFGStmtNode visitSetExpression(SyntaxTreeNode setExprNode) {
        String setText = reconstructExpression(setExprNode);
        return new CFGStmtNode(indentationLevel, setText, setExprNode, CFGStmtNode.StmtType.NORMAL);
    }
    
    /**
     * Visit quantifier expression
     * Creates quantified expressions: \E x \in S : P(x) or \A x \in S : P(x)
     * Based on mature implementation from CFGBuilderVisitor
     */
    private CFGStmtNode visitQuantifierExpression(SyntaxTreeNode quantExprNode) {
        String quantText = reconstructExpression(quantExprNode);
        CFGStmtNode.StmtType nodeType = quantExprNode.getKind() == N_ExistsExpr ? 
            CFGStmtNode.StmtType.EXISTS : CFGStmtNode.StmtType.FORALL;
        
        CFGStmtNode quantNode = new CFGStmtNode(indentationLevel, quantText, quantExprNode, nodeType);
        
        // Extract scope information from quantifier expression
        TreeNode[] children = quantExprNode.heirs();
        if (children != null && children.length > 2) {
            // Look for the condition/scope part (usually the last child)
            for (int i = children.length - 1; i >= 0; i--) {
                if (children[i] instanceof SyntaxTreeNode) {
                    SyntaxTreeNode scopeNode = (SyntaxTreeNode) children[i];
                    CFGStmtNode scopeBody = visitExpressionNode(scopeNode);
                    if (scopeBody != null) {
                        quantNode.addChild(scopeBody);
                        break;
                    }
                }
            }
        }
        
        return quantNode;
    }
    
    /**
     * Generic expression node visitor - dispatches to appropriate handler
     */
    private CFGStmtNode visitExpressionNode(SyntaxTreeNode exprNode) {
        if (exprNode == null) return null;
        
        switch (exprNode.getKind()) {
            case N_ConjList:
                return visitConjunctionList(exprNode);
            case N_DisjList:
                return visitDisjunctionList(exprNode);
            case N_IfThenElse:
                return visitIfExpression(exprNode);
            case N_Case:
                return visitCaseExpression(exprNode);
            case N_LetIn:
                return visitLetExpression(exprNode);
            case N_ChooseExpr:
                return visitChooseExpression(exprNode);
            case N_SetExpr:
                return visitSetExpression(exprNode);
            case N_ExistsExpr:
            case N_ForallExpr:
                return visitQuantifierExpression(exprNode);
            default:
                // Check for UNCHANGED statements
                String content = reconstructExpression(exprNode);
                if (content.startsWith("UNCHANGED")) {
                    return new CFGStmtNode(indentationLevel, content, exprNode, CFGStmtNode.StmtType.UNCHANGED);
                }
                
                // Default: treat as normal expression
                return new CFGStmtNode(indentationLevel, content, exprNode, CFGStmtNode.StmtType.NORMAL);
        }
    }
    
    /**
     * Extract temporary variable name from LET definition
     * Based on mature implementation from CFGBuilderVisitor
     */
    private String extractTempVariableFromDef(SyntaxTreeNode defNode) {
        TreeNode[] children = defNode.heirs();
        if (children == null || children.length == 0) return null;
        
        // For operator definitions, look for IdentLHS
        for (TreeNode child : children) {
            if (child instanceof SyntaxTreeNode) {
                SyntaxTreeNode stn = (SyntaxTreeNode) child;
                
                // Check for identifier in LHS
                if (stn.getKind() == N_IdentLHS) {
                    String identifier = extractFirstIdentifier(stn);
                    if (identifier != null && !identifier.startsWith("N_")) {
                        return identifier;
                    }
                }
                
                // Check for direct identifier
                if (stn.getKind() == N_Identifier) {
                    String identifier = stn.getImage();
                    if (identifier != null && !identifier.startsWith("N_")) {
                        return identifier;
                    }
                }
            }
        }
        
        // Fallback: extract first identifier found
        return extractFirstIdentifier(defNode);
    }
    
    /**
     * Visit conjunction list (/\\ statements)
     * Creates sequential execution: stmt1 -> stmt2 -> stmt3
     * Each item can be a nested junction list (recursive)
     */
    private CFGStmtNode visitConjunctionList(SyntaxTreeNode conjListNode) {
        TreeNode[] items = conjListNode.heirs();
        if (items == null || items.length == 0) return null;
        
        // Recursively process each conjunction item to get subtrees
        List<CFGStmtNode> subtrees = new ArrayList<>();
        
        for (TreeNode item : items) {
            if (item instanceof SyntaxTreeNode) {
                SyntaxTreeNode conjItem = (SyntaxTreeNode) item;
                if (conjItem.getKind() == N_ConjItem) {
                    CFGStmtNode subtree = visitJunctionItem(conjItem);
                    if (subtree != null) {
                        subtrees.add(subtree);
                    }
                }
            }
        }
        
        if (subtrees.isEmpty()) {
            return null;
        }
        
        // If only one subtree, return it directly
        if (subtrees.size() == 1) {
            return subtrees.get(0);
        }
        
        // Connect subtrees sequentially: leaves of tree[i] -> root of tree[i+1]
        CFGStmtNode firstTree = subtrees.get(0);
        List<CFGStmtNode> currentLeaves = new ArrayList<>();
        findLeafNodes(firstTree, currentLeaves);
        
        for (int i = 1; i < subtrees.size(); i++) {
            CFGStmtNode nextTree = subtrees.get(i);
            
            // Connect all current leaves to the root of next tree
            for (CFGStmtNode leaf : currentLeaves) {
                leaf.addChild(nextTree);
            }
            
            // Update current leaves to be the leaves of the newly connected tree
            currentLeaves.clear();
            findLeafNodes(nextTree, currentLeaves);
        }
        
        return firstTree;
    }
    
    /**
     * Visit disjunction list (\\/ statements)  
     * Creates branching execution: all branches should be parallel alternatives
     * Supports recursive junction items (each item can be a nested junction list)
     */
    private CFGStmtNode visitDisjunctionList(SyntaxTreeNode disjListNode) {
        TreeNode[] items = disjListNode.heirs();
        if (items == null || items.length == 0) return null;
        
        // Recursively process each disjunction item to get subtrees
        List<CFGStmtNode> subtrees = new ArrayList<>();
        
        for (TreeNode item : items) {
            if (item instanceof SyntaxTreeNode) {
                SyntaxTreeNode disjItem = (SyntaxTreeNode) item;
                if (disjItem.getKind() == N_DisjItem) {
                    CFGStmtNode subtree = visitJunctionItem(disjItem);
                    if (subtree != null) {
                        subtrees.add(subtree);
                    }
                }
            }
        }
        
        if (subtrees.isEmpty()) {
            return null;
        }
        
        // If only one subtree, return it directly
        if (subtrees.size() == 1) {
            return subtrees.get(0);
        }
        
        // For multiple subtrees, create a SKIP-type virtual root that branches to all subtrees
        // This represents true parallel execution branches
        CFGStmtNode disjRoot = new CFGStmtNode(indentationLevel, "DISJUNCTION_BRANCHES", null, CFGStmtNode.StmtType.DISJUNCTION);
        
        // Add all subtrees as parallel branches (no sequential connection)
        for (CFGStmtNode subtree : subtrees) {
            disjRoot.addChild(subtree);
        }
        
        return disjRoot;
    }
    
    /**
     * Visit junction item - can be either a simple expression or a nested junction list
     * This is the key recursive method that handles nested structures
     */
    private CFGStmtNode visitJunctionItem(SyntaxTreeNode itemNode) {
        TreeNode[] children = itemNode.heirs();
        if (children == null || children.length == 0) return null;

        int separatorIndex = findLabelSeparator(children);
        String labelText = null;
        List<SyntaxTreeNode> candidateExprNodes = new ArrayList<>();

        if (separatorIndex >= 0) {
            labelText = normalizeLabelText(reconstructRange(children, 0, separatorIndex));
            for (int i = separatorIndex + 1; i < children.length; i++) {
                if (children[i] instanceof SyntaxTreeNode) {
                    candidateExprNodes.add((SyntaxTreeNode) children[i]);
                }
            }
        } else {
            // Original behaviour for unlabeled items
            if (children.length < 2) return null;

            TreeNode contentNode = children[1];
            if (contentNode instanceof SyntaxTreeNode) {
                SyntaxTreeNode contentStn = (SyntaxTreeNode) contentNode;

                if (contentStn.getKind() == N_ConjList) {
                    return visitConjunctionList(contentStn);
                } else if (contentStn.getKind() == N_DisjList) {
                    return visitDisjunctionList(contentStn);
                } else {
                    CFGStmtNode complexResult = visitExpressionNode(contentStn);
                    if (complexResult != null) {
                        return complexResult;
                    } else {
                        String content = reconstructExpression(contentStn);
                        return new CFGStmtNode(indentationLevel, content, null, CFGStmtNode.StmtType.NORMAL);
                    }
                }
            }
            return null;
        }

        CFGStmtNode result = null;
        for (SyntaxTreeNode candidate : candidateExprNodes) {
            if (candidate.getKind() == N_ConjList) {
                result = visitConjunctionList(candidate);
            } else if (candidate.getKind() == N_DisjList) {
                result = visitDisjunctionList(candidate);
            } else {
                result = visitExpressionNode(candidate);
            }
            if (result != null) {
                break;
            }
        }

        if (result == null) {
            // Fallback: preserve textual content and warn for future improvement
            String rawText = reconstructExpression(itemNode);
            System.err.println("WARNING: Falling back to raw text for junction item: \"" + rawText + "\"");
            return new CFGStmtNode(indentationLevel, rawText, itemNode, CFGStmtNode.StmtType.NORMAL);
        }

        if (labelText != null) {
            result.setLabel(labelText);
        }

        return result;
    }
    
    private CFGStmtNode visitConjunctionItem(SyntaxTreeNode conjItemNode) {
        return visitJunctionItem(conjItemNode);
    }

    private CFGStmtNode visitDisjunctionItem(SyntaxTreeNode disjItemNode) {
        return visitJunctionItem(disjItemNode);
    }

    private int findLabelSeparator(TreeNode[] children) {
        for (int i = 0; i < children.length; i++) {
            if (isLabelSeparator(children[i])) {
                return i;
            }
        }
        return -1;
    }

    private boolean isLabelSeparator(TreeNode node) {
        if (node == null) {
            return false;
        }
        String text = node.toString();
        return "==".equals(text);
    }

    private String normalizeLabelText(String label) {
        if (label == null) {
            return null;
        }
        String trimmed = label.trim();
        return trimmed.isEmpty() ? null : trimmed;
    }

    private String reconstructRange(TreeNode[] nodes, int startInclusive, int endExclusive) {
        StringBuilder builder = new StringBuilder();
        for (int i = startInclusive; i < endExclusive && i < nodes.length; i++) {
            TreeNode node = nodes[i];
            String fragment;
            if (node instanceof SyntaxTreeNode) {
                fragment = reconstructExpression((SyntaxTreeNode) node);
            } else {
                fragment = node != null ? node.toString() : "";
            }
            fragment = fragment == null ? "" : fragment.trim();
            if (!fragment.isEmpty()) {
                if (builder.length() > 0) {
                    builder.append(" ");
                }
                builder.append(fragment);
            }
        }
        return builder.toString();
    }
    
    
    // Removed addOperatorPrefix method - operators are now determined by printer based on CFG structure
    
    /**
     * Reconstruct expression text from SANY AST
     */
    private String reconstructExpression(SyntaxTreeNode exprNode) {
        StringBuilder result = new StringBuilder();
        reconstructExpressionRecursive(exprNode, result);
        return result.toString().trim();
    }
    
    private void reconstructExpressionRecursive(TreeNode node, StringBuilder result) {
        if (node instanceof SyntaxTreeNode) {
            SyntaxTreeNode stn = (SyntaxTreeNode) node;
            
            // Handle different node types with precise spacing rules
            switch (stn.getKind()) {
                case N_ParenExpr:
                    result.append("(");
                    TreeNode[] parenChildren = stn.heirs();
                    if (parenChildren != null && parenChildren.length > 1) {
                        // Skip first and last children (parentheses), process middle
                        for (int i = 1; i < parenChildren.length - 1; i++) {
                            reconstructExpressionRecursive(parenChildren[i], result);
                        }
                    }
                    result.append(")");
                    break;
                    
                case N_InfixExpr:
                    TreeNode[] infixChildren = stn.heirs();
                    if (infixChildren != null && infixChildren.length >= 3) {
                        reconstructExpressionRecursive(infixChildren[0], result); // left operand
                        result.append(" ");
                        reconstructExpressionRecursive(infixChildren[1], result); // operator
                        result.append(" ");
                        reconstructExpressionRecursive(infixChildren[2], result); // right operand
                    }
                    break;
                    
                case N_UnBoundedOrBoundedChoose:
                    // CHOOSE variable N_MaybeBound : condition
                    TreeNode[] chooseChildren = stn.heirs();
                    if (chooseChildren != null && chooseChildren.length >= 5) {
                        // Child[0]: CHOOSE
                        reconstructExpressionRecursive(chooseChildren[0], result);
                        result.append(" ");
                        
                        // Child[1]: variable
                        reconstructExpressionRecursive(chooseChildren[1], result);
                        result.append(" ");
                        
                        // Child[2]: N_MaybeBound (contains \in and domain)
                        reconstructExpressionRecursive(chooseChildren[2], result);
                        result.append(" ");
                        
                        // Child[3]: :
                        reconstructExpressionRecursive(chooseChildren[3], result);
                        result.append(" ");
                        
                        // Child[4]: condition
                        reconstructExpressionRecursive(chooseChildren[4], result);
                    }
                    break;
                    
                case N_MaybeBound:
                    // \in domain
                    TreeNode[] maybeBoundChildren = stn.heirs();
                    if (maybeBoundChildren != null && maybeBoundChildren.length >= 2) {
                        // Child[0]: \in
                        reconstructExpressionRecursive(maybeBoundChildren[0], result);
                        result.append(" ");
                        
                        // Child[1]: domain
                        reconstructExpressionRecursive(maybeBoundChildren[1], result);
                    }
                    break;
                    
                case N_BoundedQuant:
                    // \A variable \in domain : condition
                    TreeNode[] boundedQuantChildren = stn.heirs();
                    if (boundedQuantChildren != null && boundedQuantChildren.length >= 4) {
                        // Child[0]: \A or \E
                        reconstructExpressionRecursive(boundedQuantChildren[0], result);
                        result.append(" ");
                        
                        // Child[1]: N_QuantBound
                        reconstructExpressionRecursive(boundedQuantChildren[1], result);
                        result.append(" ");
                        
                        // Child[2]: :
                        reconstructExpressionRecursive(boundedQuantChildren[2], result);
                        result.append(" ");
                        
                        // Child[3]: condition
                        reconstructExpressionRecursive(boundedQuantChildren[3], result);
                    }
                    break;
                    
                case N_QuantBound:
                    // variable \in domain
                    TreeNode[] quantBoundChildren = stn.heirs();
                    if (quantBoundChildren != null && quantBoundChildren.length >= 3) {
                        // Child[0]: variable
                        reconstructExpressionRecursive(quantBoundChildren[0], result);
                        result.append(" ");
                        
                        // Child[1]: \in
                        reconstructExpressionRecursive(quantBoundChildren[1], result);
                        result.append(" ");
                        
                        // Child[2]: domain
                        reconstructExpressionRecursive(quantBoundChildren[2], result);
                    }
                    break;
                    
                case N_Except:
                    // [identifier EXCEPT N_ExceptSpec]
                    TreeNode[] exceptChildren = stn.heirs();
                    if (exceptChildren != null && exceptChildren.length >= 5) {
                        // Child[0]: [
                        reconstructExpressionRecursive(exceptChildren[0], result);
                        
                        // Child[1]: identifier
                        reconstructExpressionRecursive(exceptChildren[1], result);
                        result.append(" ");
                        
                        // Child[2]: EXCEPT
                        reconstructExpressionRecursive(exceptChildren[2], result);
                        result.append(" ");
                        
                        // Child[3]: N_ExceptSpec (![index]=value)
                        reconstructExpressionRecursive(exceptChildren[3], result);
                        
                        // Child[4]: ]
                        reconstructExpressionRecursive(exceptChildren[4], result);
                    }
                    break;
                    
                case N_PrefixExpr:
                    // Handle all prefix expressions: operator operand
                    TreeNode[] prefixChildren = stn.heirs();
                    if (prefixChildren != null && prefixChildren.length >= 2) {
                        // Child[0]: prefix operator (UNCHANGED, ~, [], <>, etc.)
                        reconstructExpressionRecursive(prefixChildren[0], result);
                        result.append(" ");
                        
                        // Child[1]: operand
                        reconstructExpressionRecursive(prefixChildren[1], result);
                    }
                    break;
                    
                case N_IfThenElse:
                    // Handle IF-THEN-ELSE based on actual AST structure
                    TreeNode[] ifChildren = stn.heirs();
                    if (ifChildren != null && ifChildren.length >= 6) {
                        // Child[0]: IF, Child[1]: condition, Child[2]: THEN, 
                        // Child[3]: then-expr, Child[4]: ELSE, Child[5]: else-expr
                        for (int i = 0; i < ifChildren.length; i++) {
                            if (i > 0) result.append(" ");
                            reconstructExpressionRecursive(ifChildren[i], result);
                        }
                    }
                    break;
                    
                case N_LetIn:
                    // Handle LET-IN based on actual AST structure
                    TreeNode[] letChildren = stn.heirs();
                    if (letChildren != null && letChildren.length >= 4) {
                        // Child[0]: LET, Child[1]: N_LetDefinitions, Child[2]: IN, Child[3]: body
                        reconstructExpressionRecursive(letChildren[0], result); // LET
                        result.append(" ");
                        reconstructExpressionRecursive(letChildren[1], result); // definitions
                        result.append(" ");
                        reconstructExpressionRecursive(letChildren[2], result); // IN
                        result.append(" ");
                        reconstructExpressionRecursive(letChildren[3], result); // body
                    }
                    break;
                    
                case N_LetDefinitions:
                    // Handle LET definitions with proper spacing
                    TreeNode[] defChildren = stn.heirs();
                    if (defChildren != null) {
                        for (int i = 0; i < defChildren.length; i++) {
                            if (i > 0) result.append(" ");
                            reconstructExpressionRecursive(defChildren[i], result);
                        }
                    }
                    break;
                    
                case N_PostfixExpr:
                    // Handle postfix expressions without extra spaces (like y')
                    TreeNode[] postfixChildren = stn.heirs();
                    if (postfixChildren != null) {
                        for (TreeNode child : postfixChildren) {
                            reconstructExpressionRecursive(child, result);
                        }
                    }
                    break;
                    
                default:
                    // For leaf nodes and simple nodes, try to get the image
                    String image = stn.getImage();
                    if (image != null && !image.startsWith("N_")) {
                        result.append(image);
                    } else {
                        // Recursively process children with structure-based spacing
                        TreeNode[] children = stn.heirs();
                        if (children != null) {
                            processChildrenWithSpacing(children, result, stn.getKind());
                        }
                    }
                    break;
            }
        } else {
            // Non-SyntaxTreeNode, just get string representation
            String text = node.toString();
            if (text != null && !text.startsWith("N_")) {
                result.append(text);
            }
        }
    }
    
    /**
     * Process children with structure-based spacing rules
     * Different node types have different spacing requirements
     */
    private void processChildrenWithSpacing(TreeNode[] children, StringBuilder result, int nodeKind) {
        TreeNode lastNonEmptyChild = null;
        
        for (int i = 0; i < children.length; i++) {
            TreeNode child = children[i];
            
            // Check if child produces any content
            StringBuilder childContent = new StringBuilder();
            reconstructExpressionRecursive(child, childContent);
            String content = childContent.toString();
            
            // Skip empty children (like empty N_IdPrefix)
            if (content.isEmpty()) {
                continue;
            }
            
            // Add spacing before child based on structure
            if (lastNonEmptyChild != null && needsSpaceBeforeChild(child, lastNonEmptyChild, nodeKind)) {
                result.append(" ");
            }
            
            result.append(content);
            lastNonEmptyChild = child;
        }
    }
    
    /**
     * Determine if space is needed before a child node
     * Based on AST node types and TLA+ syntax structure
     */
    private boolean needsSpaceBeforeChild(TreeNode currentChild, TreeNode previousChild, int parentKind) {
        if (currentChild == null || previousChild == null) {
            return false;
        }
        
        // Get node kinds for structural analysis
        int currentKind = getNodeKind(currentChild);
        int previousKind = getNodeKind(previousChild);
        
        // Check images for special tokens that don't need spaces
        String currentImage = getNodeImage(currentChild);
        String previousImage = getNodeImage(previousChild);
        
        // No space after opening brackets/parentheses
        if ("(".equals(previousImage) || "[".equals(previousImage) || "{".equals(previousImage)) {
            return false;
        }
        
        // No space before closing brackets/parentheses  
        if (")".equals(currentImage) || "]".equals(currentImage) || "}".equals(currentImage)) {
            return false;
        }
        
        // No space around operators that should be tight
        if ("!".equals(previousImage) || "!".equals(currentImage)) {
            return false;
        }
        
        // No space around field access
        if (".".equals(currentImage) || ".".equals(previousImage)) {
            return false;
        }
        
        // No space before postfix operators like ' (prime)
        if ("'".equals(currentImage)) {
            return false;
        }
        
        // For IF-THEN-ELSE and LET-IN expressions, we need spaces between tokens
        if (parentKind == N_IfThenElse || parentKind == N_LetExpr) {
            return true;
        }
        
        // Default: add space between most elements
        return true;
    }
    
    /**
     * Get node kind safely
     */
    private int getNodeKind(TreeNode node) {
        if (node instanceof SyntaxTreeNode) {
            return ((SyntaxTreeNode) node).getKind();
        }
        return -1;
    }
    
    /**
     * Get node image safely
     */
    private String getNodeImage(TreeNode node) {
        if (node instanceof SyntaxTreeNode) {
            String image = ((SyntaxTreeNode) node).getImage();
            if (image != null && !image.startsWith("N_")) {
                return image;
            }
        }
        return null;
    }
    
    /**
     * Check if text represents an operator that needs spacing around it
     * This should be based on general patterns, not hardcoded lists
     */
    private boolean isOperatorNeedingSpace(String text) {
        // This method should be redesigned to use structural patterns
        // rather than hardcoded operator lists
        return false; // Temporarily disable to remove hardcoding
    }
    
    /**
     * Check if text represents an identifier or keyword
     */
    private boolean isIdentifierOrKeyword(String text) {
        if (text == null || text.isEmpty()) return false;
        
        // Keywords
        if (text.equals("IF") || text.equals("THEN") || text.equals("ELSE") || text.equals("CASE") ||
            text.equals("LET") || text.equals("IN") || text.equals("CHOOSE") || text.equals("UNCHANGED") ||
            text.equals("EXCEPT") || text.equals("DOMAIN") || text.equals("SUBSET") || text.equals("UNION")) {
            return true;
        }
        
        // Identifiers (start with letter, contain letters/digits/underscore)
        if (Character.isLetter(text.charAt(0))) {
            return text.matches("[a-zA-Z][a-zA-Z0-9_]*");
        }
        
        return false;
    }
    
    // Utility methods
    private String extractOperatorName(SyntaxTreeNode opDefNode) {
        TreeNode[] children = opDefNode.heirs();
        if (children == null) return "unknown";
        
        for (TreeNode child : children) {
            if (child instanceof SyntaxTreeNode) {
                SyntaxTreeNode stn = (SyntaxTreeNode) child;
                if (stn.getKind() == N_IdentLHS) {
                    // Find the identifier in the LHS
                    return extractFirstIdentifier(stn);
                }
            }
        }
        
        return "unknown";
    }
    
    /**
     * Extract operator parameters from operator definition
     * Based on mature implementation from CFGBuilderVisitor.visitNonFixLHS
     */
    private List<String> extractOperatorParameters(SyntaxTreeNode opDefNode) {
        List<String> parameters = new ArrayList<>();
        TreeNode[] children = opDefNode.heirs();
        if (children == null) return parameters;
        
        // Look for IdentLHS which contains function name and parameters
        for (TreeNode child : children) {
            if (child instanceof SyntaxTreeNode) {
                SyntaxTreeNode stn = (SyntaxTreeNode) child;
                
                if (stn.getKind() == N_IdentLHS) {
                    // Extract all identifiers from the LHS
                    List<String> identifiers = extractIdentifiers(stn);
                    
                    // First identifier is function name, rest are parameters
                    if (identifiers.size() > 1) {
                        parameters.addAll(identifiers.subList(1, identifiers.size()));
                    }
                    break;
                }
            }
        }
        
        return parameters;
    }
    
    private List<String> extractIdentifiers(SyntaxTreeNode node) {
        List<String> identifiers = new ArrayList<>();
        extractIdentifiersRecursive(node, identifiers);
        return identifiers;
    }
    
    private void extractIdentifiersRecursive(TreeNode node, List<String> identifiers) {
        if (node instanceof SyntaxTreeNode) {
            SyntaxTreeNode stn = (SyntaxTreeNode) node;
            
            if (stn.getKind() == N_Identifier) {
                String image = stn.getImage();
                if (image != null && !image.startsWith("N_")) {
                    identifiers.add(image);
                }
            }
            
            TreeNode[] children = stn.heirs();
            if (children != null) {
                for (TreeNode child : children) {
                    extractIdentifiersRecursive(child, identifiers);
                }
            }
        }
    }
    
    private String extractFirstIdentifier(SyntaxTreeNode node) {
        if (node instanceof SyntaxTreeNode) {
            SyntaxTreeNode stn = (SyntaxTreeNode) node;
            
            if (stn.getKind() == N_Identifier) {
                return stn.getImage();
            }
            
            TreeNode[] children = stn.heirs();
            if (children != null) {
                for (TreeNode child : children) {
                    String identifier = extractFirstIdentifier((SyntaxTreeNode) child);
                    if (identifier != null && !identifier.startsWith("N_")) {
                        return identifier;
                    }
                }
            }
        }
        
        return null;
    }
    
    private void findLeafNodes(CFGStmtNode node, List<CFGStmtNode> leaves) {
        if (node == null) return;
        
        if (node.getChildren().isEmpty()) {
            leaves.add(node);
        } else {
            for (CFGStmtNode child : node.getChildren()) {
                findLeafNodes(child, leaves);
            }
        }
    }
    
    /**
     * Visit semantic AST node (ExprNode from SANY)
     * This method bridges between SANY's semantic AST and our CFG construction
     */
    public CFGStmtNode visitExpressionNode(ExprNode exprNode, int indentLevel) {
        if (exprNode == null) return null;
        
        this.indentationLevel = indentLevel;
        
        try {
            // Handle different types of expressions
            if (exprNode instanceof OpApplNode) {
                return visitOpApplNode((OpApplNode) exprNode);
            } else if (exprNode instanceof NumeralNode) {
                return new CFGStmtNode(indentLevel, exprNode.toString(), null, CFGStmtNode.StmtType.NORMAL);
            } else if (exprNode instanceof StringNode) {
                return new CFGStmtNode(indentLevel, exprNode.toString(), null, CFGStmtNode.StmtType.NORMAL);
            } else if (exprNode instanceof DecimalNode) {
                return new CFGStmtNode(indentLevel, exprNode.toString(), null, CFGStmtNode.StmtType.NORMAL);
            } else {
                // Generic expression handling
                String content = exprNode.toString();
                return new CFGStmtNode(indentLevel, content, null, CFGStmtNode.StmtType.NORMAL);
            }
        } catch (Exception e) {
            System.err.println("Error processing expression node: " + e.getMessage());
            return new CFGStmtNode(indentLevel, "ERROR: " + exprNode.toString(), null, CFGStmtNode.StmtType.NORMAL);
        }
    }
    
    /**
     * Visit operator application node (function calls, operators, etc.)
     */
    private CFGStmtNode visitOpApplNode(OpApplNode opApplNode) {
        SymbolNode operator = opApplNode.getOperator();
        ExprOrOpArgNode[] opArgs = opApplNode.getArgs();
        
        // Convert ExprOrOpArgNode[] to ExprNode[]
        ExprNode[] args = null;
        if (opArgs != null) {
            args = new ExprNode[opArgs.length];
            for (int i = 0; i < opArgs.length; i++) {
                if (opArgs[i] instanceof ExprNode) {
                    args[i] = (ExprNode) opArgs[i];
                }
            }
        }
        
        String opName = operator.getName().toString();
        
        // Handle special operators
        switch (opName) {
            case "/\\":
                return visitConjunctionOp(args);
            case "\\/":
                return visitDisjunctionOp(args);
            case "IF":
                return visitIfThenElseOp(args);
            case "CASE":
                return visitCaseOp(args);
            case "LET":
                return visitLetOp(args);
            case "CHOOSE":
                return visitChooseOp(opApplNode);
            case "UNCHANGED":
                return visitUnchangedOp(args);
            default:
                // Regular operator application
                StringBuilder content = new StringBuilder(opName);
                if (args != null && args.length > 0) {
                    content.append("(");
                    for (int i = 0; i < args.length; i++) {
                        if (i > 0) content.append(", ");
                        content.append(args[i].toString());
                    }
                    content.append(")");
                }
                return new CFGStmtNode(indentationLevel, content.toString(), null, CFGStmtNode.StmtType.NORMAL);
        }
    }
    
    /**
     * Visit conjunction operator (/\)
     */
    private CFGStmtNode visitConjunctionOp(ExprNode[] args) {
        if (args == null || args.length == 0) return null;
        
        List<CFGStmtNode> subtrees = new ArrayList<>();
        for (ExprNode arg : args) {
            CFGStmtNode subtree = visitExpressionNode(arg, indentationLevel + 1);
            if (subtree != null) {
                // Store only pure content - printer will add /\ based on CFG structure
                subtrees.add(subtree);
            }
        }
        
        if (subtrees.isEmpty()) return null;
        if (subtrees.size() == 1) return subtrees.get(0);
        
        // Connect sequentially
        CFGStmtNode firstTree = subtrees.get(0);
        List<CFGStmtNode> currentLeaves = new ArrayList<>();
        findLeafNodes(firstTree, currentLeaves);
        
        for (int i = 1; i < subtrees.size(); i++) {
            CFGStmtNode nextTree = subtrees.get(i);
            for (CFGStmtNode leaf : currentLeaves) {
                leaf.addChild(nextTree);
            }
            currentLeaves.clear();
            findLeafNodes(nextTree, currentLeaves);
        }
        
        return firstTree;
    }
    
    /**
     * Visit disjunction operator (\/)
     */
    private CFGStmtNode visitDisjunctionOp(ExprNode[] args) {
        if (args == null || args.length == 0) return null;
        
        List<CFGStmtNode> subtrees = new ArrayList<>();
        for (ExprNode arg : args) {
            CFGStmtNode subtree = visitExpressionNode(arg, indentationLevel + 1);
            if (subtree != null) {
                // Store only pure content - printer will add \/ based on CFG structure
                subtrees.add(subtree);
            }
        }
        
        if (subtrees.isEmpty()) return null;
        if (subtrees.size() == 1) return subtrees.get(0);
        
        // Create parallel branches
        CFGStmtNode disjRoot = new CFGStmtNode(indentationLevel, "DISJUNCTION_BRANCHES", null, CFGStmtNode.StmtType.DISJUNCTION);
        for (CFGStmtNode subtree : subtrees) {
            disjRoot.addChild(subtree);
        }
        
        return disjRoot;
    }
    
    /**
     * Visit IF-THEN-ELSE operator
     */
    private CFGStmtNode visitIfThenElseOp(ExprNode[] args) {
        if (args == null || args.length < 3) return null;
        
        String condition = args[0].toString();
        CFGStmtNode ifNode = new CFGStmtNode(indentationLevel, "IF " + condition + " THEN", null, CFGStmtNode.StmtType.IF_ELSE);
        
        // THEN branch
        CFGStmtNode thenNode = new CFGStmtNode(indentationLevel + 1, "THEN", null, CFGStmtNode.StmtType.SKIP);
        CFGStmtNode thenBody = visitExpressionNode(args[1], indentationLevel + 2);
        if (thenBody != null) {
            thenNode.addChild(thenBody);
        }
        
        // ELSE branch
        CFGStmtNode elseNode = new CFGStmtNode(indentationLevel + 1, "ELSE", null, CFGStmtNode.StmtType.NORMAL);
        CFGStmtNode elseBody = visitExpressionNode(args[2], indentationLevel + 2);
        if (elseBody != null) {
            elseNode.addChild(elseBody);
        }
        
        ifNode.addChild(thenNode);
        ifNode.addChild(elseNode);
        
        return ifNode;
    }
    
    /**
     * Visit CASE operator
     */
    private CFGStmtNode visitCaseOp(ExprNode[] args) {
        System.out.println("DEBUG visitCaseOp: Creating CASE node with " + (args != null ? args.length : 0) + " args");
        CFGStmtNode caseNode = new CFGStmtNode(indentationLevel, "CASE", null, CFGStmtNode.StmtType.CASE);
        
        // Process case arms
        if (args != null) {
            for (int i = 0; i < args.length; i += 2) {
                if (i + 1 < args.length) {
                    String condition = args[i].toString();
                    System.out.println("DEBUG visitCaseOp: Creating CASE_ARM with condition: " + condition);
                    CFGStmtNode armNode = new CFGStmtNode(indentationLevel + 1, condition + " ->", null, CFGStmtNode.StmtType.CASE_ARM);
                    CFGStmtNode armBody = visitExpressionNode(args[i + 1], indentationLevel + 2);
                    if (armBody != null) {
                        armNode.addChild(armBody);
                    }
                    caseNode.addChild(armNode);
                    System.out.println("DEBUG visitCaseOp: Added CASE_ARM to caseNode, type = " + armNode.getType());
                }
            }
        }
        
        System.out.println("DEBUG visitCaseOp: Returning CASE node with " + caseNode.getChildren().size() + " children");
        return caseNode;
    }
    
    /**
     * Visit LET operator
     */
    private CFGStmtNode visitLetOp(ExprNode[] args) {
        CFGStmtNode letNode = new CFGStmtNode(indentationLevel, "LET ... IN", null, CFGStmtNode.StmtType.LET);
        
        // Process LET body (usually the last argument)
        if (args != null && args.length > 0) {
            CFGStmtNode body = visitExpressionNode(args[args.length - 1], indentationLevel + 1);
            if (body != null) {
                letNode.addChild(body);
            }
        }
        
        return letNode;
    }
    
    /**
     * Visit CHOOSE operator
     */
    private CFGStmtNode visitChooseOp(OpApplNode chooseNode) {
        String content = "CHOOSE " + chooseNode.toString();
        return new CFGStmtNode(indentationLevel, content, null, CFGStmtNode.StmtType.NORMAL);
    }
    
    /**
     * Visit UNCHANGED operator
     */
    private CFGStmtNode visitUnchangedOp(ExprNode[] args) {
        StringBuilder content = new StringBuilder("UNCHANGED");
        if (args != null && args.length > 0) {
            content.append(" ");
            for (int i = 0; i < args.length; i++) {
                if (i > 0) content.append(", ");
                content.append(args[i].toString());
            }
        }
        return new CFGStmtNode(indentationLevel, content.toString(), null, CFGStmtNode.StmtType.UNCHANGED);
    }
}
__SPECULAR_FILE_END__
cat > 'tools/cfa/src/main/java/CFG/SANYTransformerCli.java' <<'__SPECULAR_FILE_END__'
package CFG;

import java.io.*;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.util.ArrayList;
import java.util.List;

import tla2sany.drivers.SANY;
import tla2sany.modanalyzer.SpecObj;
import tla2sany.semantic.ModuleNode;
import printer.CFGFuncToStr;

/**
 * SANY-based Control Flow Analysis Transformer CLI
 * Replaces the old ANTLR-based CfaTransformerCli with SANY parser integration
 */
public class SANYTransformerCli {
    
    public static void main(String[] args) throws Exception {
        
        // --- 1. Argument Validation ---
        if (args.length < 2) {
            System.err.println("ERROR: Missing arguments.");
            System.err.println("Usage: java -jar <jar_name>.jar <input_file.tla> <output_file.tla> [--show-tree] [--algorithm <algorithm>] [--debug]");
            System.err.println("       java -jar <jar_name>.jar --show-tree <input_file.tla> <output_file.tla>");
            System.err.println("       java -jar <jar_name>.jar --algorithm sa <input_file.tla> <output_file.tla>");
            System.err.println("");
            System.err.println("Algorithm options:");
            System.err.println("  --algorithm all    Run all algorithms (default)");
            System.err.println("  --algorithm cfg    Build CFG only");
            System.err.println("  --algorithm print  Build CFG and print formatted TLA+");
            System.err.println("");
            System.err.println("Debug options:");
            System.err.println("  --debug            Print detailed parsing information");
            System.err.println("  --show-tree        Show SANY AST information");
            System.err.println("  --debug-uc         Run UC stage and dump synthesized UNCHANGED nodes");
            System.exit(1);
        }
        
        // --- 2. Parse command line arguments ---
        boolean showTree = false;
        boolean debugMode = false;
        boolean debugUC = false;
        String algorithm = "print"; // Default to CFG + print
        String inputFile = null;
        String outputFile = null;
        
        // Parse arguments
        for (int i = 0; i < args.length; i++) {
            if (args[i].equalsIgnoreCase("--show-tree") || args[i].equalsIgnoreCase("-show-tree")) {
                showTree = true;
            } else if (args[i].equalsIgnoreCase("--debug") || args[i].equalsIgnoreCase("-debug")) {
                debugMode = true;
            } else if (args[i].equalsIgnoreCase("--debug-uc")) {
                debugUC = true;
            } else if (args[i].equalsIgnoreCase("--algorithm") || args[i].equalsIgnoreCase("-algorithm")) {
                if (i + 1 < args.length) {
                    algorithm = args[i + 1].toLowerCase();
                    i++; // Skip the next argument since we've consumed it
                } else {
                    System.err.println("ERROR: --algorithm requires a value");
                    System.exit(1);
                }
            } else if (inputFile == null) {
                inputFile = args[i];
            } else if (outputFile == null) {
                outputFile = args[i];
            }
        }
        
        // Validate algorithm parameter
        if (!algorithm.equals("all") && !algorithm.equals("cfg") && !algorithm.equals("print") && !algorithm.equals("vav")) {
            System.err.println("ERROR: Invalid algorithm: " + algorithm);
            System.err.println("Valid algorithms: all, cfg, print, vav");
            System.exit(1);
        }
        
        // Validate that we have both input and output files
        if (inputFile == null || outputFile == null) {
            System.err.println("ERROR: Both input and output files must be specified.");
            System.err.println("Usage: java -jar <jar_name>.jar <input_file.tla> <output_file.tla> [options]");
            System.exit(1);
        }
        
        Path inputPath = Paths.get(inputFile);
        Path outputPath = Paths.get(outputFile);
        String sourceText = Files.readString(inputPath);
        
        System.out.println("Processing input file: " + inputPath);
        if (showTree) {
            System.out.println("SANY AST information will be displayed");
        }
        if (debugMode) {
            System.out.println("Debug mode enabled: detailed parsing information will be printed");
        }
        
        // --- 3. SANY Parsing ---
        System.out.println("Parsing TLA+ file with SANY...");
        
        // Create SpecObj and parse
        SpecObj spec = new SpecObj(inputFile);
        
        // Capture SANY output if debug mode  
        PrintStream sanyOutput = debugMode ? System.out : new PrintStream(new ByteArrayOutputStream());
        
        try {
            SANY.frontEndMain(spec, inputFile, sanyOutput);
            sanyOutput.flush();
            
            if (spec.getErrorLevel() > 0) {
                System.err.println("SANY parsing failed with errors:");
                System.err.println("Error level: " + spec.getErrorLevel());
                if (spec.getParseErrors() != null) {
                    System.err.println("Parse errors: " + spec.getParseErrors().toString());
                }
                if (spec.getSemanticErrors() != null) {
                    System.err.println("Semantic errors: " + spec.getSemanticErrors().toString());
                }
                System.exit(1);
            }
            
            System.out.println("✅ SANY parsing successful!");
            
        } catch (Exception e) {
            System.err.println("ERROR: SANY parsing failed: " + e.getMessage());
            if (debugMode) {
                e.printStackTrace();
            }
            System.exit(1);
        }
        
        // --- 4. Display SANY AST information if requested ---
        if (showTree) {
            System.out.println("\n=== SANY AST INFORMATION ===");
            ModuleNode rootModule = spec.getRootModule();
            if (rootModule != null) {
                System.out.println("Module name: " + rootModule.getName());
                System.out.println("Module location: " + rootModule.getLocation());
                System.out.println("Tree node: " + rootModule.getTreeNode());
                System.out.println("\n--- AST Tree Structure ---");
                printASTTree(rootModule.getTreeNode(), 0);
            } else {
                System.out.println("No root module found");
            }
            System.out.println("=== END SANY AST INFORMATION ===\n");
        }
        
        // --- 5. CFG Building ---
        System.out.println("Building CFG with SANYCFGBuilder...");
        
        SANYCFGBuilder cfgBuilder = new SANYCFGBuilder();
        
        CFGCALLGraph callGraph = null;
        try {
            ModuleNode rootModule = spec.getRootModule();
            if (rootModule != null) {
                // Build CFG from SANY AST
                cfgBuilder.buildCFG(rootModule, sourceText);
                
                System.out.println("✅ CFG building successful!");
                System.out.println("Found " + cfgBuilder.getCfgFuncNodes().size() + " operators");
                System.out.println("Found " + cfgBuilder.getVariables().size() + " variables");
                System.out.println("Found " + cfgBuilder.getConstants().size() + " constants");
                
                if (debugMode) {
                    System.out.println("\nVariables: " + cfgBuilder.getVariables());
                    System.out.println("Constants: " + cfgBuilder.getConstants());
                    System.out.println("Operators: ");
                    for (CFGFuncNode func : cfgBuilder.getCfgFuncNodes()) {
                        System.out.println("  - " + func.getFuncName() + "(" + String.join(", ", func.getParameters()) + ")");
                    }
                }

                // Add auxiliary variables used by PC algorithm before building call graph
                // This ensures UC algorithm will include them in UNCHANGED statements
                List<String> variables = cfgBuilder.getVariables();
                variables.add("pc");
                variables.add("stack");
                variables.add("info");

                callGraph = new CFGCALLGraph(cfgBuilder.getCfgFuncNodes(), variables, cfgBuilder.getConstants());
                callGraph.buildCallGraph(debugMode);
                
            } else {
                System.err.println("ERROR: No root module found in parsed spec");
                System.exit(1);
            }
            
        } catch (Exception e) {
            System.err.println("ERROR: CFG building failed: " + e.getMessage());
            if (debugMode) {
                e.printStackTrace();
            }
            System.exit(1);
        }
        
        // Note: Skip debug SA/UC analysis when running VAV algorithm, as VAV has its own analysis
        // and the debug analysis modifies CFG state (InVar/OutVar) which would corrupt VAV results
        if (debugMode && callGraph != null && !algorithm.equals("vav")) {
            System.out.println("\n=== SA DEBUG: IN/OUT variable sets ===");
            CFGVarChangeAnalyzer saAnalyzer = new CFGVarChangeAnalyzer(callGraph);
            saAnalyzer.analyze_only_sa();
            saAnalyzer.printInOutVars();
            System.out.println("=== END SA DEBUG ===\n");

            if (debugUC) {
                System.out.println("=== UC DEBUG: inserting UNCHANGED statements ===");
                saAnalyzer.analyze_only_uc();
                saAnalyzer.printInOutVars();
                for (CFGFuncNode func : callGraph.getFuncNodes()) {
                    System.out.println("\nFunction CFG after UC: " + func.getFuncName());
                    System.out.println(func.getRoot().printTree());
                }
                System.out.println("=== END UC DEBUG ===\n");
            }
        }

        if (!debugMode && debugUC && callGraph != null && !algorithm.equals("vav")) {
            CFGVarChangeAnalyzer ucAnalyzer = new CFGVarChangeAnalyzer(callGraph);
            ucAnalyzer.analyze_only_uc();
        }
        
        // --- 6. Run selected algorithm ---
        String resultString = "";
        CFGVarChangeAnalyzer fullAnalyzer = null;
        
        if (!algorithm.equals("cfg") && !algorithm.equals("vav")) {
            fullAnalyzer = new CFGVarChangeAnalyzer(callGraph);
            fullAnalyzer.analyze();
            cfgBuilder.setCfgFuncNodes(callGraph.getFuncNodes());
        }
        
        System.out.println("Running algorithm: " + algorithm);
        switch (algorithm) {
            case "cfg":
                System.out.println("CFG building completed. No output generated.");
                resultString = "% CFG building completed successfully\n% " + cfgBuilder.getCfgFuncNodes().size() + " operators processed\n";
                break;
                
            case "print":
                System.out.println("Building formatted TLA+ output...");
                resultString = buildFormattedOutput(cfgBuilder, debugMode);
                break;
                
            case "all":
                System.out.println("Running full analysis (CFG + formatting)...");
                resultString = buildFormattedOutput(cfgBuilder, debugMode);
                // TODO: Add more analysis algorithms here when implemented
                break;

            case "vav":
                System.out.println("Running Variable Assignment Validation...");
                VAVAnalyzer vavAnalyzer = new VAVAnalyzer(callGraph);
                vavAnalyzer.printResults(debugMode);
                resultString = "% Variable Assignment Validation completed\n";
                break;

            default:
                System.err.println("ERROR: Unknown algorithm: " + algorithm);
                System.exit(1);
        }
        
        // --- 7. Write result to file ---
        try {
            Files.writeString(outputPath, resultString);
            System.out.println("✅ Processing finished. Output written to: " + outputPath);
            
        } catch (IOException e) {
            System.err.println("ERROR: Failed to write output file: " + e.getMessage());
            System.exit(1);
        }
    }
    
    /**
     * Build formatted TLA+ output from CFG
     */
    private static String buildFormattedOutput(SANYCFGBuilder cfgBuilder, boolean debugMode) {
        StringBuilder result = new StringBuilder();

        List<String> modulePrelude = cfgBuilder.getModulePrelude();
        boolean wrotePrelude = false;
        if (!modulePrelude.isEmpty()) {
            for (String snippet : modulePrelude) {
                if (snippet == null) {
                    continue;
                }
                String trimmed = snippet.trim();
                if (trimmed.isEmpty() || "====".equals(trimmed)) {
                    continue;
                }

                // Skip CONSTANTS declaration - we'll generate it ourselves
                if (trimmed.startsWith("CONSTANTS")) {
                    continue;
                }

                appendSnippet(result, snippet);
                wrotePrelude = true;
            }
            if (wrotePrelude) {
                appendBlankLine(result);
            }
        }

        // Add CONSTANTS declaration (from cfgBuilder, which includes Nil)
        List<String> allConstants = new ArrayList<>(cfgBuilder.getConstants());
        if (!allConstants.isEmpty()) {
            result.append("CONSTANTS\n");
            for (int i = 0; i < allConstants.size(); i++) {
                result.append("    ").append(allConstants.get(i));
                if (i < allConstants.size() - 1) {
                    result.append(",");
                }
                result.append("\n");
            }
            appendBlankLine(result);
        }

        // Add VARIABLES declaration (original variables + auxiliary variables pc, stack, info)
        result.append("VARIABLES\n");
        List<String> allVariables = new ArrayList<>(cfgBuilder.getVariables());

        for (int i = 0; i < allVariables.size(); i++) {
            result.append("    ").append(allVariables.get(i));
            if (i < allVariables.size() - 1) {
                result.append(",");
            }
            result.append("\n");
        }
        appendBlankLine(result);

        // Add header comment
        result.append("\\* Generated by SANY CFG Transformer\n");
        result.append("\\* Original operators reconstructed from Control Flow Graph\n");
        appendBlankLine(result);
        
        // Process each function
        CFGFuncToStr funcToStr = new CFGFuncToStr();
        
        for (CFGFuncNode funcNode : cfgBuilder.getCfgFuncNodes()) {
            if (debugMode) {
                System.out.println("Processing function: " + funcNode.getFuncName());
            }
            
            try {
                List<String> funcLines = funcToStr.CFGFuncToStr(funcNode);
                
                // Add function to result
                for (String line : funcLines) {
                    result.append(line).append("\n");
                }
                result.append("\n"); // Add blank line between functions
                
            } catch (Exception e) {
                System.err.println("WARNING: Failed to process function " + funcNode.getFuncName() + ": " + e.getMessage());
                if (debugMode) {
                    e.printStackTrace();
                }
            }
        }
        
        // Add footer
        result.append("\\* End of generated TLA+ specification\n");

        List<String> modulePostlude = cfgBuilder.getModulePostlude();
        if (!modulePostlude.isEmpty()) {
            appendBlankLine(result);
            for (String snippet : modulePostlude) {
                appendSnippet(result, snippet);
            }
        }
        
        return result.toString();
    }
    
    private static void appendSnippet(StringBuilder builder, String snippet) {
        if (snippet == null || snippet.isEmpty()) {
            return;
        }
        builder.append(snippet);
        if (!snippet.endsWith("\n")) {
            builder.append("\n");
        }
    }

    private static void appendBlankLine(StringBuilder builder) {
        ensureTrailingNewline(builder);
        builder.append("\n");
    }

    private static void ensureTrailingNewline(StringBuilder builder) {
        if (builder.length() == 0 || builder.charAt(builder.length() - 1) != '\n') {
            builder.append("\n");
        }
    }
    
    /**
     * Print AST tree structure recursively
     */
    private static void printASTTree(tla2sany.st.TreeNode node, int depth) {
        if (node == null) return;
        
        // Print indentation
        String indent = "  ".repeat(depth);
        
        // Print current node information
        if (node instanceof tla2sany.parser.SyntaxTreeNode) {
            tla2sany.parser.SyntaxTreeNode stn = (tla2sany.parser.SyntaxTreeNode) node;
            System.out.println(indent + "SyntaxTreeNode: kind=" + stn.getKind() + 
                             ", image=" + stn.getImage() + 
                             ", toString=" + stn.toString());
        } else {
            System.out.println(indent + "TreeNode: " + node.toString());
        }
        
        // Print children recursively
        tla2sany.st.TreeNode[] children = node.heirs();
        if (children != null) {
            for (int i = 0; i < children.length; i++) {
                System.out.println(indent + "  Child[" + i + "]:");
                printASTTree(children[i], depth + 2);
            }
        }
    }
}
__SPECULAR_FILE_END__
cat > 'tools/cfa/src/main/java/CFG/VAVAnalyzer.java' <<'__SPECULAR_FILE_END__'
package CFG;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.regex.Pattern;

/**
 * Variable Assignment Validation (VAV) Analyzer
 *
 * Checks TLA+ specs for variable assignment issues:
 * 1. MISSING: A variable is not assigned in some branch
 * 2. DUPLICATE: A variable is assigned multiple times in the same path
 *
 * Uses the same dataflow analysis approach as UC algorithm:
 * - InVar: variables assigned before entering a statement
 * - OutVar: variables assigned after executing a statement
 */
public class VAVAnalyzer {
    private CFGCALLGraph callGraph;
    private Set<String> variables;
    private Set<String> pureFunctions;
    private Map<CFGStmtNode, List<CFGStmtNode>> parentMap;
    private Map<String, Set<String>> funcVarChange;
    private List<String> errors;
    private boolean debugMode;

    public VAVAnalyzer(CFGCALLGraph callGraph) {
        this.callGraph = callGraph;
        this.variables = new HashSet<>(callGraph.getVariables());
        this.pureFunctions = new HashSet<>();
        this.parentMap = new HashMap<>();
        this.funcVarChange = new HashMap<>();
        this.errors = new ArrayList<>();
        this.debugMode = false;
    }

    /**
     * Validate variable assignments for all entry-point actions.
     */
    public List<String> validate() {
        errors.clear();

        // Run SA analysis first to compute InVar/OutVar and funcVarChange
        runSAAnalysis();

        // Detect pure functions AFTER SA analysis, using funcVarChange
        // A function is pure if it doesn't change any variables (including via calls)
        detectPureFunctions();

        // Then validate using the dataflow results
        for (CFGFuncNode funcNode : callGraph.getFuncNodes()) {
            if (!funcNode.isEntryPoint()) continue;
            if (funcNode.isPureExpression()) continue;  // Skip pure expression functions
            if (pureFunctions.contains(funcNode.getFuncName())) continue;

            validateFunc(funcNode);
        }

        return errors;
    }

    /**
     * Print validation results.
     */
    public void printResults(boolean debug) {
        this.debugMode = debug;
        List<String> validationErrors = validate();

        System.out.println("\n=== Variable Assignment Validation Results ===");
        if (validationErrors.isEmpty()) {
            System.out.println("No issues found. All variables are assigned exactly once in each branch.");
        } else {
            System.out.println("Found " + validationErrors.size() + " issue(s):\n");
            for (String error : validationErrors) {
                System.out.println(error);
                System.out.println();
            }
        }
        System.out.println("=== End of Validation Results ===\n");
    }

    // ============================================================================
    // SA Analysis (same as UC algorithm)
    // ============================================================================

    private void runSAAnalysis() {
        // Initialize funcVarChange for ALL functions
        List<CFGFuncNode> allFuncs = callGraph.getAllFuncNodes();
        for (CFGFuncNode funcNode : allFuncs) {
            funcVarChange.put(funcNode.getFuncName(), new HashSet<>());
        }

        // Use iterative fixed-point algorithm to propagate funcVarChange
        // This handles cases where topological sort misses some functions (e.g., cycles)
        boolean changed = true;
        int iterations = 0;
        int maxIterations = allFuncs.size() + 10; // Prevent infinite loop

        while (changed && iterations < maxIterations) {
            changed = false;
            iterations++;

            for (CFGFuncNode funcNode : allFuncs) {
                Set<String> oldVars = new HashSet<>(funcVarChange.get(funcNode.getFuncName()));
                analyzeFuncSA(funcNode);
                Set<String> newVars = funcVarChange.get(funcNode.getFuncName());

                if (!oldVars.equals(newVars)) {
                    changed = true;
                }
            }
        }

        if (debugMode) {
            System.out.println("[VAV] SA analysis converged after " + iterations + " iterations");
        }
    }

    private void analyzeFuncSA(CFGFuncNode funcNode) {
        CFGStmtNode root = funcNode.getRoot();
        if (root == null) return;

        // Build parent map for this function
        parentMap.clear();
        buildParentMap(root);

        // Initialize root's OutVar as empty
        root.OutVar = new HashSet<>();

        // Analyze children
        for (CFGStmtNode child : root.getChildren()) {
            analyzeStmtSA(funcNode, child, root.OutVar);
        }

        // Record variables changed by this function
        Set<String> leafOutVar = getAllLeafOutVar(root);
        funcVarChange.put(funcNode.getFuncName(), leafOutVar);
    }

    private void analyzeStmtSA(CFGFuncNode funcNode, CFGStmtNode stmt, Set<String> parentOutVar) {
        // InVar = parent's OutVar
        stmt.InVar = new HashSet<>(parentOutVar);

        // Get variables changed by called functions
        Set<String> calledFuncVars = new HashSet<>();
        List<CFGFuncNode> targetFuncs = callGraph.getTargetFunc(stmt);
        for (CFGFuncNode targetFunc : targetFuncs) {
            Set<String> funcVars = funcVarChange.get(targetFunc.getFuncName());
            if (funcVars != null) {
                calledFuncVars.addAll(funcVars);
            }
        }

        // Get variables changed by this statement itself
        Set<String> stmtVars = getVarsChangedByStmt(stmt);

        // OutVar = InVar + stmtVars + calledFuncVars
        stmt.OutVar = new HashSet<>(stmt.InVar);
        stmt.OutVar.addAll(stmtVars);
        stmt.OutVar.addAll(calledFuncVars);

        // Recursively analyze children
        for (CFGStmtNode child : stmt.getChildren()) {
            analyzeStmtSA(funcNode, child, stmt.OutVar);
        }
    }

    // ============================================================================
    // VAV Validation (using SA results)
    // ============================================================================

    private void validateFunc(CFGFuncNode funcNode) {
        CFGStmtNode root = funcNode.getRoot();
        if (root == null) return;

        String funcName = funcNode.getFuncName();

        if (debugMode) {
            System.out.println("\n[DEBUG] Validating function: " + funcName);
        }

        // Rebuild parent map for this function
        parentMap.clear();
        buildParentMap(root);

        // 1. Check branch convergence points (nodes with multiple parents)
        // Different branches should have the same OutVar at convergence
        for (Map.Entry<CFGStmtNode, List<CFGStmtNode>> entry : parentMap.entrySet()) {
            CFGStmtNode stmt = entry.getKey();
            List<CFGStmtNode> parents = entry.getValue();

            if (parents.size() <= 1) continue;

            // Check if all parents have consistent OutVar
            Set<String> expectedOutVar = null;
            for (CFGStmtNode parent : parents) {
                if (expectedOutVar == null) {
                    expectedOutVar = new HashSet<>(parent.OutVar);
                } else {
                    // Check for variables in one branch but not another (MISSING)
                    Set<String> diff1 = new HashSet<>(expectedOutVar);
                    diff1.removeAll(parent.OutVar);
                    Set<String> diff2 = new HashSet<>(parent.OutVar);
                    diff2.removeAll(expectedOutVar);

                    if (!diff1.isEmpty() || !diff2.isEmpty()) {
                        // Find which branch is missing variables
                        String path = getPathDescription(root, parent);
                        if (!diff1.isEmpty()) {
                            errors.add(String.format("[MISSING] %s: Branch missing variables: %s\n  Path: %s",
                                funcName, diff1, path));
                        }
                    }
                }
            }
        }

        // 2. Check leaf nodes - should have all variables assigned
        Set<String> requiredVars = new HashSet<>(variables);
        requiredVars.remove("pc");
        requiredVars.remove("stack");
        requiredVars.remove("info");

        List<CFGStmtNode> leafNodes = getAllLeafNodes(root);
        Set<String> allLeafOutVar = getAllLeafOutVar(root);

        for (int i = 0; i < leafNodes.size(); i++) {
            CFGStmtNode leaf = leafNodes.get(i);
            Set<String> missing = new HashSet<>(requiredVars);
            missing.removeAll(leaf.OutVar);

            if (!missing.isEmpty()) {
                String path = getPathDescription(root, leaf);
                errors.add(String.format("[MISSING] %s branch %d: Variables not assigned: %s\n  Path: %s",
                    funcName, i + 1, missing, path));
            }
        }

        // 3. Check for duplicate assignments (same variable assigned twice in same path)
        checkDuplicateAssignments(funcNode, root, new HashSet<>(), new HashMap<>());
    }

    private void checkDuplicateAssignments(CFGFuncNode funcNode, CFGStmtNode node,
                                           Set<CFGStmtNode> visited,
                                           Map<String, String> varAssignLocations) {
        if (node == null || visited.contains(node)) return;
        visited.add(node);

        // Get variables assigned at this node
        Set<String> varsHere = getVarsChangedByStmt(node);

        // Check for duplicates
        for (String var : varsHere) {
            if (varAssignLocations.containsKey(var)) {
                // Duplicate found
                errors.add(String.format("[DUPLICATE] %s: Variable '%s' assigned multiple times\n  First: %s\n  Second: %s",
                    funcNode.getFuncName(), var, varAssignLocations.get(var), truncate(node.getContent(), 50)));
            } else {
                varAssignLocations.put(var, truncate(node.getContent(), 50));
            }
        }

        // Handle branching: for IF-ELSE/DISJUNCTION/CASE, each branch gets its own copy
        CFGStmtNode.StmtType type = node.getType();
        if (type == CFGStmtNode.StmtType.IF_ELSE ||
            type == CFGStmtNode.StmtType.DISJUNCTION ||
            type == CFGStmtNode.StmtType.CASE) {
            // Each child is a separate branch - use separate tracking
            for (CFGStmtNode child : node.getChildren()) {
                Map<String, String> branchLocations = new HashMap<>(varAssignLocations);
                Set<CFGStmtNode> branchVisited = new HashSet<>(visited);
                checkDuplicateAssignments(funcNode, child, branchVisited, branchLocations);
            }
        } else {
            // Sequential - continue with same tracking
            for (CFGStmtNode child : node.getChildren()) {
                checkDuplicateAssignments(funcNode, child, visited, varAssignLocations);
            }
        }
    }

    // ============================================================================
    // Helper methods
    // ============================================================================

    private void detectPureFunctions() {
        // Use funcVarChange to detect pure functions
        // A function is pure if funcVarChange is empty (no variables changed, including via calls)
        pureFunctions.clear();
        for (CFGFuncNode funcNode : callGraph.getAllFuncNodes()) {
            Set<String> changedVars = funcVarChange.get(funcNode.getFuncName());
            boolean isPure = (changedVars == null || changedVars.isEmpty());

            if (isPure) {
                pureFunctions.add(funcNode.getFuncName());
                funcNode.setPureExpression(true);
            }
        }
    }

    private void buildParentMap(CFGStmtNode node) {
        if (node == null) return;
        for (CFGStmtNode child : node.getChildren()) {
            parentMap.computeIfAbsent(child, k -> new ArrayList<>()).add(node);
            buildParentMap(child);
        }
    }

    private Set<String> getVarsChangedByStmt(CFGStmtNode stmt) {
        Set<String> result = new HashSet<>();
        String content = stmt.getContent();
        if (content == null || content.isEmpty()) return result;

        // Check for prime assignments: var' = ..., var' \in ...
        for (String var : variables) {
            String primePattern = "(?<![\\w_])" + Pattern.quote(var) + "'\\s*(=|\\\\in|\\\\subseteq)";
            if (Pattern.compile(primePattern).matcher(content).find()) {
                result.add(var);
            }
        }

        // Check for UNCHANGED
        if (content.contains("UNCHANGED")) {
            Pattern listPattern = Pattern.compile("(?s)UNCHANGED\\s*<<([^<>]*)>>");
            java.util.regex.Matcher listMatcher = listPattern.matcher(content);
            while (listMatcher.find()) {
                String varsSegment = listMatcher.group(1);
                for (String candidate : varsSegment.split(",")) {
                    String trimmed = candidate.trim();
                    if (!trimmed.isEmpty()) {
                        expandAlias(trimmed, result);
                    }
                }
            }

            Pattern singlePattern = Pattern.compile("(?s)UNCHANGED\\s+(?!<<)([^\\s,]+)");
            java.util.regex.Matcher singleMatcher = singlePattern.matcher(content);
            while (singleMatcher.find()) {
                String target = singleMatcher.group(1).trim();
                if (!target.isEmpty()) {
                    expandAlias(target, result);
                }
            }
        }

        return result;
    }

    private void expandAlias(String token, Set<String> result) {
        if (variables.contains(token)) {
            result.add(token);
        } else if (callGraph.isAlias(token)) {
            List<String> resolvedVars = callGraph.resolveAlias(token);
            if (resolvedVars != null) {
                result.addAll(resolvedVars);
            }
        }
    }

    private Set<String> getAllLeafOutVar(CFGStmtNode root) {
        Set<String> result = new HashSet<>();
        for (CFGStmtNode leaf : getAllLeafNodes(root)) {
            result.addAll(leaf.OutVar);
        }
        return result;
    }

    private List<CFGStmtNode> getAllLeafNodes(CFGStmtNode node) {
        List<CFGStmtNode> result = new ArrayList<>();
        getAllLeafNodesHelper(node, result, new HashSet<>());
        return result;
    }

    private void getAllLeafNodesHelper(CFGStmtNode node, List<CFGStmtNode> result, Set<CFGStmtNode> visited) {
        if (node == null || visited.contains(node)) return;
        visited.add(node);

        if (node.getChildren().isEmpty()) {
            result.add(node);
        } else {
            for (CFGStmtNode child : node.getChildren()) {
                getAllLeafNodesHelper(child, result, visited);
            }
        }
    }

    private String getPathDescription(CFGStmtNode root, CFGStmtNode target) {
        List<String> path = new ArrayList<>();
        findPath(root, target, path, new HashSet<>());

        StringBuilder sb = new StringBuilder();
        for (int i = 0; i < path.size() && i < 5; i++) {
            if (i > 0) sb.append(" -> ");
            sb.append(path.get(i));
        }
        if (path.size() > 5) {
            sb.append(" -> ... (").append(path.size() - 5).append(" more)");
        }
        return sb.toString();
    }

    private boolean findPath(CFGStmtNode current, CFGStmtNode target, List<String> path, Set<CFGStmtNode> visited) {
        if (current == null || visited.contains(current)) return false;
        visited.add(current);

        path.add(truncate(current.getContent(), 30));

        if (current == target) return true;

        for (CFGStmtNode child : current.getChildren()) {
            if (findPath(child, target, path, visited)) return true;
        }

        path.remove(path.size() - 1);
        return false;
    }

    private String truncate(String s, int maxLen) {
        if (s == null) return "null";
        s = s.replaceAll("\\s+", " ").trim();
        if (s.length() > maxLen) {
            return s.substring(0, maxLen) + "...";
        }
        return s;
    }
}
__SPECULAR_FILE_END__
cat > 'tools/cfa/src/main/java/RealCFGTest.java' <<'__SPECULAR_FILE_END__'
import java.io.*;
import java.nio.file.Files;
import java.nio.file.Paths;
import tla2sany.drivers.SANY;
import tla2sany.modanalyzer.SpecObj;
import tla2sany.semantic.ModuleNode;
import CFG.SANYCFGBuilder;

/**
 * Real CFG test: input spec -> build CFG -> print structure
 */
public class RealCFGTest {
    
    public static void main(String[] args) {
        System.out.println("=================================");
        System.out.println("   Control Flow Graph (CFG)");
        System.out.println("=================================");
        System.out.println();

        // Get default path relative to project structure
        String specularRoot = System.getenv("SPECULAR_ROOT");
        String defaultPath;
        if (specularRoot != null && !specularRoot.isEmpty()) {
            defaultPath = specularRoot + "/tools/cfa/input/test/SimpleCounter.tla";
        } else {
            // Assume running from project root or tools/cfa directory
            defaultPath = "tools/cfa/input/test/SimpleCounter.tla";
        }
        String fileName = args.length > 0 ? args[0] : defaultPath;
        
        try {
            // Step 1: Input spec
            System.out.println("1. Parsing TLA+ file: " + fileName);
            SpecObj spec = new SpecObj(fileName);
            
            // Parse the spec
            SANY.frontEndMain(spec, fileName, System.out);
            
            if (spec.getErrorLevel() > 0) {
                System.err.println("Parse errors occurred");
                return;
            }
            
            // Step 2: Build CFG  
            System.out.println("2. Building CFG...");
            SANYCFGBuilder builder = new SANYCFGBuilder();
            
            ModuleNode rootModule = spec.getRootModule();
            if (rootModule != null) {
                // Use the semantic tree, not parse tree
                String sourceText = Files.readString(Paths.get(fileName));
                builder.buildCFG(rootModule, sourceText);
            }
            
            // Step 3: Print structure
            System.out.println("3. CFG Structure:");
            System.out.println();
            if (builder.getCfgFuncNodes().isEmpty()) {
                System.out.println("No CFG functions built");
            } else {
                for (int i = 0; i < builder.getCfgFuncNodes().size(); i++) {
                    System.out.println("━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━");
                    System.out.println("Function: " + builder.getCfgFuncNodes().get(i).getFuncName());
                    System.out.println("Parameters: " + builder.getCfgFuncNodes().get(i).getParameters());
                    System.out.println("━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━");
                    System.out.println();
                    System.out.println(builder.getCfgFuncNodes().get(i).getRoot().printTree());
                    System.out.println();
                }
            }
            
        } catch (Exception e) {
            System.err.println("ERROR: " + e.getMessage());
            e.printStackTrace();
        }
    }
}
__SPECULAR_FILE_END__
cat > 'tools/cfa/src/main/java/grammar/TLAPlusLexer.g4' <<'__SPECULAR_FILE_END__'
lexer grammar TLAPlusLexer;

options {
    superClass = TLAPlusLexerBase;
}

@lexer::header{
package parser;
}

tokens {
}

AtLeast4Dash: '----' ('-')*;
AtLeast4Equal: '====' ('=')*;

COMMA: ',';
ASSUME: 'ASSUME';
ASSUMPTION: 'ASSUMPTION';
AXIOM: 'AXIOM';
CASE: 'CASE';
CHOOSE: 'CHOOSE';
CONSTANT: 'CONSTANT';
CONSTANTS: 'CONSTANTS';
DOMAIN: 'DOMAIN';
ELSE: 'ELSE';
ENABLED: 'ENABLED';
EXCEPT: 'EXCEPT';
EXTENDS: 'EXTENDS';
IF: 'IF';
BIGIN: 'IN';
INSTANCE: 'INSTANCE';
LET: 'LET';
LOCAL: 'LOCAL';
MODULE: 'MODULE';
OTHER: 'OTHER';
SF_: 'SF_';
SUBSET: 'SUBSET';
THEN: 'THEN';
THEOREM: 'THEOREM';
UNCHANGED: 'UNCHANGED';
UNION: 'UNION';
VARIABLE: 'VARIABLE';
VARIABLES: 'VARIABLES';
WF_: 'WF_';
WITH: 'WITH';

MINUS: '-';
TILDE: '~';
LNOT: '\\lnot';
NEG: '\\neg';
BRACKETS: '[]';
ANGLE_BRACKETS: '<>';

CARET_CARET: '^^';
BANG_BANG: '!!';
HASH: '#';
HASH_HASH: '##';
DOLLAR: '$';
DOLLAR_DOLLAR: '$$';
PERCENT: '%';
PERCENT_PERCENT: '%%';
AMPERSAND: '&';
AMPERSAND_AMPERSAND: '&&';
PAREN_PLUS: '(+)';
PAREN_MINUS: '(-)';
PAREN_DOT: '(.)';
PAREN_SLASH: '(/)';
PAREN_BACKSLASH_X: '(\\X)';
STAR: '*';
STAR_STAR: '**';
PLUS: '+';
PLUS_PLUS: '++';
MINUS_PLUS_ARROW: '-+->';
MINUS_MINUS: '--';
MINUS_BAR: '-|';
DOT_DOT: '..';
DOT_DOT_DOT: '...';
SLASH: '/';
SLASH_SLASH: '//';
SLASH_EQUAL: '/=';
SLASH_BACKSLASH: '/\\';
COLON_COLON_EQUAL: '::=';
COLON_EQUAL: ':=';
COLON_GREATER: ':>';
LESS: '<';
LESS_COLON: '<:';
LESS_EQUAL: '<=';
LESS_EQUAL_GREATER: '<=>';
EQUAL: '=';
EQUAL_GREATER: '=>';
EQUAL_LESS: '=<';
EQUAL_BAR: '=|';
GREATER: '>';
GREATER_EQUAL: '>=';
QUESTION: '?';
QUESTION_QUESTION: '??';
AT_AT: '@@';
BACKSLASH: '\\';
BACKSLASH_SLASH: '\\/';
CARET: '^';
BAR: '|';
BAR_MINUS: '|-';
BAR_EQUAL: '|=';
BAR_BAR: '||';
TILDE_GREATER: '~>';
DOT: '.';
APPROX: '\\approx';
ASYMP: '\\asymp';
BIGCIRC: '\\bigcirc';
BULLET: '\\bullet';
CAP: '\\cap';
CDOT: '\\cdot';
CIRC: '\\circ';
CONG: '\\cong';
CUP: '\\cup';
DIV: '\\div';
DOTEQ: '\\doteq';
EQUIV: '\\equiv';
GEQ: '\\geq';
GG: '\\gg';
IN: '\\in';
NOTIN: '\\notin';
INTERSECT: '\\intersect';
LAND: '\\land';
LEQ: '\\leq';
LL: '\\ll';
LOR: '\\lor';
O: '\\o';
ODOT: '\\odot';
OMINUS: '\\ominus';
OPLUS: '\\oplus';
OSLASH: '\\oslash';
OTIMES: '\\otimes';
PREC: '\\prec';
PRECEQ: '\\preceq';
PROPTO: '\\propto';
SIM: '\\sim';
SIMEQ: '\\simeq';
SQCAP: '\\sqcap';
SQCUP: '\\sqcup';
SQSQUBSET: '\\sqsubset';
SQSQUBSETEQ: '\\sqsubseteq';
SQSQUPSET: '\\sqsupset';
SQSQUPSETEQ: '\\sqsupseteq';
STAR_s: '\\star';
SUBSET_s: '\\subset';
SUBSETEQ: '\\subseteq';
SUCC: '\\succ';
SUCCEQ: '\\succeq';
SUPSET_s: '\\supset';
SUPSETEQ: '\\supseteq';
UNION_s: '\\union';
UPLUS: '\\uplus';
WR: '\\wr';

CARET_PLUS: '^+';
CARET_STAR: '^*';
CARET_HASH: '^#';
PRIME: '\'';


LPAREN: '(' {this.incParenLevel();};
RPAREN: ')' {this.decParenLevel();};
EQUALS: '==';
UNDERSCORE: '_';
ASSIGN: '<-';
BANG: '!';
LBRACKET: '[' {this.incBracketLevel();};
RBRACKET: ']' {this.decBracketLevel();};
LBRACE: '{' {this.incBraceLevel();};
RBRACE: '}' {this.decBraceLevel();};
DOUBLE_LESS: '<<' {this.incAngleLevel();};
DOUBLE_GREATER: '>>' {this.decAngleLevel();};
AT: '@';
COLON: ':';
TIMES: '\\times';


FORALL: '\\A';
EXISTS: '\\E';
AA: '\\AA';
EE: '\\EE';


MAPSTO: '|->';
ARROW: '->';



Identifier: (NameChar* Letter NameChar*)
    { !getText().startsWith("WF_") && !getText().startsWith("SF_") }?
    ;

Number: 
     Numeral+ 
    | Numeral* '.' Numeral+
    | '\\b' [0-1]+
    | '\\B' [0-1]+
    | '\\o' [0-7]+
    | '\\O' [0-7]+
    | '\\h' [0-9a-fA-F]+
    | '\\H' [0-9a-fA-F]+
    ;

String: '"' (~["])* '"' ;

fragment NameChar: Letter | Numeral | UNDERSCORE ;
fragment Letter: [a-zA-Z];
fragment Numeral: [0-9];





//NameChar: Letter | Numeral | UNDERSCORE ;
//
//Name: (NameChar* Letter NameChar*)
//    { !getText().startsWith("WF_") && !getText().startsWith("SF_") }?
//    ;
//Identifier: Name
//    { !getText().matches("ASSUME|ASSUMPTION|AXIOM|CASE|CHOOSE|CONSTANT|CONSTANTS|DOMAIN|ELSE|ENABLED|EXCEPT|EXTENDS|IF|BIGIN|INSTANCE|LET|LOCAL|MODULE|OTHER|SF_|SUBSET|THEN|THEOREM|UNCHANGED|UNION|VARIABLE|VARIABLES|WF_|WITH") }?
//    ;

// IdentifierOrTuple: Identifier | DOUBLE_LESS Identifier (COMMA Identifier)* DOUBLE_GREATER ;


NEWLINE   : RN             {this.HandleNewLine();} -> channel(HIDDEN);
WS        : [ \t]+         {this.HandleSpaces();} -> channel(HIDDEN);
COMMENT   : '\\*' ~[\r\n\f]* -> channel(HIDDEN);
fragment RN: '\r'? '\n';

//BLANKS: (SPACES|COMMENT)+ -> skip;
//
//fragment SPACES: [ \t]+;
//
//fragment COMMENT: '\\*' ~[\r\n\f]*;
__SPECULAR_FILE_END__
cat > 'tools/cfa/src/main/java/grammar/TLAPlusParser.g4' <<'__SPECULAR_FILE_END__'
parser grammar TLAPlusParser;
@header {
package parser;
}
options { tokenVocab=TLAPlusLexer; }

@parser::members {
    // Junction list context for handling indentation-sensitive /\ and \/ parsing
    private parser.JunctionListContext junctionCtx = new parser.JunctionListContext();
}

// Analysis entry
module: AtLeast4Dash MODULE Identifier AtLeast4Dash
      (EXTENDS Identifier (COMMA Identifier)*)?
      (unit)*
      AtLeast4Equal
      ;

unit: 
      variableDeclaration
    | constantDeclaration
    | operatorDefinition
    | LOCAL operatorDefinition
    | functionDefinition
    | LOCAL functionDefinition
    | instance
    | LOCAL instance
    | moduleDefinition
    | LOCAL moduleDefinition
    | assumption
    | theorem
    | module
    | AtLeast4Dash
    ;

variableDeclaration: (VARIABLE | VARIABLES) Identifier (COMMA Identifier)*;

constantDeclaration: CONSTANTS opDecl (COMMA opDecl)*;

opDecl: 
    Identifier
    | Identifier LPAREN UNDERSCORE (COMMA UNDERSCORE)* RPAREN
    | prefixOp UNDERSCORE
    | UNDERSCORE infixOp UNDERSCORE
    | UNDERSCORE postfixOp
    ;

operatorDefinition: 
    nonFixLHS EQUALS  body
    | prefixOp Identifier EQUALS body
    | Identifier infixOp Identifier EQUALS body
    | Identifier postfixOp EQUALS body
    ;

nonFixLHS: 
    Identifier  
    | Identifier LPAREN (Identifier | opDecl) (COMMA (Identifier | opDecl))* RPAREN
    ;

functionDefinition: 
    Identifier LBRACKET (quantifierBound (COMMA quantifierBound)*) RBRACKET EQUALS body
    ;

quantifierBound: 
    (identifierOrTuple | (Identifier (COMMA Identifier)*)) IN expression
    ;

instance:
    INSTANCE Identifier
    | INSTANCE Identifier WITH substitution (COMMA substitution)*
    ;

substitution:
    Identifier ASSIGN argument
    | prefixOp ASSIGN argument
    | infixOp ASSIGN argument
    | postfixOp ASSIGN argument
    ;

argument:
    expression
    | generalPrefixOp
    | generalInfixOp
    | generalPostfixOp
    ;

instancePrefix: 
    (Identifier BANG)*
    | (Identifier LPAREN expression (COMMA expression)* RPAREN BANG)*
    ;

generalIdentifier: instancePrefix Identifier;
generalPrefixOp: instancePrefix prefixOp;
generalInfixOp: instancePrefix infixOp;
generalPostfixOp: instancePrefix postfixOp;

moduleDefinition: nonFixLHS EQUALS instance;

assumption: (ASSUME | ASSUMPTION | AXIOM) body;

theorem: THEOREM body;

rightExpression:
    generalPostfixOp rightExpression
    | LBRACKET expression (COMMA expression)* RBRACKET rightExpression
    | (PAREN_BACKSLASH_X | TIMES) expression rightExpression
    | generalInfixOp expression rightExpression
    | 
    ;
expression:                                                                                               
    generalIdentifier LPAREN argument (COMMA argument)* RPAREN rightExpression  # FunctionCall
    | generalPrefixOp expression rightExpression  # PrefixOperation
    | generalIdentifier rightExpression # IdentifierExpression
    | LPAREN expression RPAREN rightExpression  # ParenthesizedExpression
    | (FORALL | EXISTS) quantifierBound (COMMA quantifierBound)* COLON body # QuantifierExpression
    | (FORALL | EXISTS | AA | EE) Identifier (COMMA Identifier)* COLON body # SimpleQuantifierExpression
    | CHOOSE identifierOrTuple COLON body # ChooseExpression
    | CHOOSE identifierOrTuple IN expression COLON body # ChooseInExpression
    | LBRACE RBRACE  # EmptySet
    | LBRACE expression (COMMA expression)* RBRACE  # SetEnumeration  
    | LBRACE identifierOrTuple IN expression COLON body RBRACE  # SetComprehension
    | LBRACE expression COLON quantifierBound (COMMA quantifierBound)* RBRACE  # SetQuantifier
    | LBRACKET quantifierBound (COMMA quantifierBound)* MAPSTO expression RBRACKET # MappingExpression
    | LBRACKET expression ARROW expression RBRACKET # ArrowExpression
    | LBRACKET (Identifier MAPSTO expression) (COMMA (Identifier MAPSTO expression))* RBRACKET  # MapstoExpression
    | LBRACKET (Identifier COLON expression) (COMMA (Identifier COLON expression))* RBRACKET  # ColonExpression
    | LBRACKET expression EXCEPT (BANG (((DOT Identifier) | (LBRACKET expression (COMMA expression)* RBRACKET )))+ EQUAL expression) (COMMA (BANG (((DOT Identifier) | (LBRACKET expression (COMMA expression)* RBRACKET )))+ EQUAL expression))* RBRACKET  # ExceptExpression
    | DOUBLE_LESS (expression (COMMA expression)*)? DOUBLE_GREATER  # DoubleLessExpression
    | LBRACKET expression RBRACKET UNDERSCORE expression rightExpression  # BracketUnderscoreExpression
    | DOUBLE_LESS expression DOUBLE_GREATER UNDERSCORE expression  # DoubleLessUnderscoreExpression
    | (WF_ | SF_) expression LPAREN expression RPAREN rightExpression  # FairnessExpression
    | IF expression thenExpression elseExpression # IfExpression
    | CASE expression ARROW body (BRACKETS expression ARROW body)* (BRACKETS OTHER ARROW body)? # CaseExpression
    | LET (operatorDefinition | functionDefinition | moduleDefinition)+ BIGIN body # LetExpression
    | Number rightExpression  # NumberExpression
    | String rightExpression  # StringExpression
    | AT rightExpression  # AtExpression
    ;

thenExpression:
    THEN body                       
    ;

elseExpression:
    ELSE body                         
    ;

identifierOrTuple: Identifier | DOUBLE_LESS Identifier (COMMA Identifier)* DOUBLE_GREATER ;


reservedWord: 
    ASSUME | ASSUMPTION | AXIOM | CASE | CHOOSE | CONSTANT | CONSTANTS | DOMAIN |
    ELSE | ENABLED | EXCEPT | EXTENDS | IF | BIGIN | INSTANCE | LET |
    LOCAL | MODULE | OTHER | SF_ | SUBSET | THEN | THEOREM | UNCHANGED |
    UNION | VARIABLE | VARIABLES | WF_ | WITH
    ;


prefixOp: 
    MINUS | TILDE | LNOT | NEG | BRACKETS | ANGLE_BRACKETS | DOMAIN | ENABLED | SUBSET | UNCHANGED | UNION
    ;


infixOp: 
    CARET_CARET | BANG_BANG | HASH | HASH_HASH | DOLLAR | DOLLAR_DOLLAR | PERCENT | PERCENT_PERCENT | AMPERSAND | AMPERSAND_AMPERSAND |
    PAREN_PLUS | PAREN_MINUS | PAREN_DOT | PAREN_SLASH | PAREN_BACKSLASH_X | STAR | STAR_STAR | PLUS | PLUS_PLUS | MINUS | MINUS_PLUS_ARROW |
    MINUS_MINUS | MINUS_BAR | DOT_DOT | DOT_DOT_DOT | SLASH | SLASH_SLASH | SLASH_EQUAL | SLASH_BACKSLASH | COLON_COLON_EQUAL | COLON_EQUAL |
    COLON_GREATER | LESS | LESS_COLON | LESS_EQUAL_GREATER | EQUAL | EQUAL_GREATER | EQUAL_LESS | EQUAL_BAR | GREATER | GREATER_EQUAL | LESS_EQUAL|
    QUESTION | QUESTION_QUESTION | AT_AT | BACKSLASH | BACKSLASH_SLASH | CARET | BAR | BAR_MINUS | BAR_EQUAL | BAR_BAR | TILDE_GREATER |
    DOT | APPROX | ASYMP | BIGCIRC | BULLET | CAP | CDOT | CIRC | CONG | CUP | DIV | DOTEQ | EQUIV | GEQ | GG | IN | INTERSECT | LAND | LEQ |
    LL | LOR | O | ODOT | OMINUS | OPLUS | OSLASH | OTIMES | PREC | PRECEQ | PROPTO | SIM | SIMEQ | SQCAP | SQCUP | SQSQUBSET | SQSQUBSETEQ |
    SQSQUPSET | SQSQUPSETEQ | STAR_s | SUBSET_s | SUBSETEQ | SUCC | SUCCEQ | SUPSET_s | SUPSETEQ | UNION_s | UPLUS | WR | NOTIN
    ;

postfixOp: 
    CARET_PLUS | CARET_STAR | CARET_HASH | PRIME
    ;

body:
    junctionList
    ;


junctionList:
    // Disjunction list: \/ items
    (
        BACKSLASH_SLASH 
        junctionList
    )+ # disjunctionList
    
    // Conjunction list: /\ items
    | 
    (
        SLASH_BACKSLASH 
        junctionList
    )+ # conjunctionList
    
    | statement # statementList
    ;


statement:
    expression
    ;

__SPECULAR_FILE_END__
cat > 'tools/cfa/src/main/java/parser/ColumnBasedJunctionContext.java' <<'__SPECULAR_FILE_END__'
package parser;

import java.util.ArrayDeque;
import java.util.Deque;
import java.util.NoSuchElementException;
import org.antlr.v4.runtime.Token;

/**
 * Enhanced column-based junction list context that integrates with ANTLR parser.
 * This class follows TLC's approach to handle TLA+ junction lists by tracking
 * column positions instead of relying on INDENT/DEDENT tokens.
 */
public class ColumnBasedJunctionContext {

    /**
     * Enumeration of junction list types.
     */
    private enum JunctionListType {
        CONJUNCTION,    // /\ lists
        DISJUNCTION     // \/ lists
    }

    /**
     * Information about a junction list.
     */
    private static class JunctionListInfo {
        public final JunctionListType type;
        public final int column;
        public final int tokenType;

        public JunctionListInfo(JunctionListType type, int column, int tokenType) {
            this.type = type;
            this.column = column;
            this.tokenType = tokenType;
        }

        @Override
        public String toString() {
            return String.format("%s at column %d (token %d)", type, column, tokenType);
        }
    }

    /**
     * Stack tracking nested junction list context.
     */
    private final Deque<JunctionListInfo> stack = new ArrayDeque<>();

    /**
     * Token type constants for junction operators.
     * These should match your lexer's generated constants.
     */
    public static class TokenTypes {
        public static final int SLASH_BACKSLASH = 69;  // /\
        public static final int BACKSLASH_SLASH = 87;  // \/
        
        // You'll need to update these based on your actual generated token constants
        // Check SimpleTLAPlusLexer.tokens after generation
    }

    /**
     * Creates an empty junction context.
     */
    public ColumnBasedJunctionContext() {}

    /**
     * Determines if the given token type is a junction bullet.
     */
    private static boolean isJunctionListBulletToken(int tokenType) {
        return tokenType == TokenTypes.SLASH_BACKSLASH 
            || tokenType == TokenTypes.BACKSLASH_SLASH;
    }

    /**
     * Converts token type to junction list type.
     */
    private static JunctionListType asJunctionListType(int tokenType) {
        switch (tokenType) {
            case TokenTypes.SLASH_BACKSLASH:
                return JunctionListType.CONJUNCTION;
            case TokenTypes.BACKSLASH_SLASH:
                return JunctionListType.DISJUNCTION;
            default:
                throw new IllegalArgumentException("Invalid junction token: " + tokenType);
        }
    }

    /**
     * Starts a new junction list at the given column.
     * This should be called when the parser encounters the first /\ or \/ in a list.
     */
    public void startNewJunctionList(int column, int tokenType) {
        if (!isJunctionListBulletToken(tokenType)) {
            throw new IllegalArgumentException("Invalid junction token: " + tokenType);
        }
        
        JunctionListType type = asJunctionListType(tokenType);
        JunctionListInfo info = new JunctionListInfo(type, column, tokenType);
        stack.push(info);
        
        System.out.println("DEBUG: Started junction list - " + info);
    }

    /**
     * Terminates the current junction list.
     */
    public void terminateCurrentJunctionList() {
        if (stack.isEmpty()) {
            throw new NoSuchElementException("No active junction list to terminate");
        }
        
        JunctionListInfo terminated = stack.pop();
        System.out.println("DEBUG: Terminated junction list - " + terminated);
    }

    /**
     * Checks if the given token represents a new bullet in the current junction list.
     * This is used to determine if we should continue parsing the same junction list.
     */
    public boolean isNewBullet(int column, int tokenType) {
        if (stack.isEmpty()) {
            return false;
        }
        
        JunctionListInfo current = stack.peek();
        boolean result = isJunctionListBulletToken(tokenType)
            && current.column == column
            && current.type == asJunctionListType(tokenType);
        
        System.out.println("DEBUG: isNewBullet - column:" + column + " tokenType:" + tokenType + 
                          " expected:" + current + " result:" + result);
        return result;
    }

    /**
     * Checks if the given column is to the right of the current junction alignment.
     * This indicates the token is contained within the junction list.
     */
    public boolean isAboveCurrent(int column) {
        if (stack.isEmpty()) {
            return true;  // No active junction list, all columns are valid
        }
        
        JunctionListInfo current = stack.peek();
        return current.column < column;
    }

    /**
     * Checks if we can start a new junction list at the given position.
     */
    public boolean canStartNewJunctionList(int column, int tokenType) {
        boolean isBullet = isJunctionListBulletToken(tokenType);
        boolean isValidPosition = isAboveCurrent(column);
        
        return isBullet && isValidPosition;
    }

    /**
     * Utility method to check junction conditions using ANTLR tokens.
     */
    public boolean isNewBullet(Token token) {
        return isNewBullet(token.getCharPositionInLine(), token.getType());
    }

    /**
     * Utility method to check if token is above current junction using ANTLR tokens.
     */
    public boolean isAboveCurrent(Token token) {
        return isAboveCurrent(token.getCharPositionInLine());
    }

    /**
     * Utility method to start junction list using ANTLR tokens.
     */
    public void startNewJunctionList(Token token) {
        startNewJunctionList(token.getCharPositionInLine(), token.getType());
    }

    /**
     * Clears all junction list state. Useful when starting a new module or action.
     */
    public void clear() {
        stack.clear();
        System.out.println("DEBUG: Cleared junction context");
    }

    /**
     * Returns the current nesting depth.
     */
    public int getDepth() {
        return stack.size();
    }

    /**
     * Returns information about the current junction list, if any.
     */
    public String getCurrentInfo() {
        if (stack.isEmpty()) {
            return "No active junction list";
        }
        return "Current: " + stack.peek();
    }
}
__SPECULAR_FILE_END__
cat > 'tools/cfa/src/main/java/parser/JunctionListContext.java' <<'__SPECULAR_FILE_END__'
package parser;

import java.util.ArrayDeque;
import java.util.Deque;
import java.util.NoSuchElementException;

/**
 * Handling vertically-aligned conjunction & disjunction lists (called
 * junction lists for short) is one of the most difficult parts of parsing
 * TLA+. This class keeps track of the current junction list parsing context
 * by storing a stack of the nested junction lists, their start columns, and
 * their types.
 * 
 * This implementation is adapted from the official TLA+ compiler (TLC) project
 * to work with ANTLR instead of JavaCC.
 */
public class JunctionListContext {

    /**
     * Enumeration of junction list types.
     */
    private enum JunctionListType {
        /**
         * Conjunction lists, which use the /\ bullet symbols.
         */
        CONJUNCTION,

        /**
         * Disjunction lists, which use the \/ bullet symbols.
         */
        DISJUNCTION
    }

    /**
     * A class holding information about a junction list.
     */
    private static class JunctionListInfo {
        /**
         * The type of the junction list, conjunction or disjunction.
         */
        public final JunctionListType type;

        /**
         * The column on which the junction list starts. This counts characters
         * from the beginning of the line, and is the number of characters before
         * the start of the bullet symbol. For example, if x denotes a space:
         * 
         * xxx/\
         * 
         * will have column value 3.
         */
        public final int column;

        /**
         * Constructs a new instance of the JunctionListInfo class.
         *
         * @param type The junction list type.
         * @param column The junction list alignment column.
         */
        public JunctionListInfo(JunctionListType type, int column) {
            this.type = type;
            this.column = column;
        }
    }

    /**
     * A stack tracking the nested junction list context.
     */
    private final Deque<JunctionListInfo> stack = new ArrayDeque<>();

    /**
     * Creates an empty JunctionListContext.
     */
    public JunctionListContext() {
    }

    /**
     * Determines whether the given token kind is a junction list bullet token.
     * In ANTLR context, we use token type constants.
     *
     * @param tokenType The token type from ANTLR lexer.
     * @return Whether the given token is a junction list bullet token.
     */
    private static boolean isJunctionListBulletToken(int tokenType) {
        // Use the generated ANTLR token constants
        return tokenType == 69 /* SLASH_BACKSLASH */ 
            || tokenType == 87 /* BACKSLASH_SLASH */;
    }

    /**
     * Resolves the given token type to either a conjunction or disjunction list type.
     *
     * @param tokenType The token type from ANTLR lexer.
     * @return Either a conjunction or disjunction list.
     * @throws IllegalArgumentException if invalid junction list token.
     */
    private static JunctionListType asJunctionListType(int tokenType) throws IllegalArgumentException {
        if (tokenType == 69 /* SLASH_BACKSLASH */) {
            return JunctionListType.CONJUNCTION;
        } else if (tokenType == 87 /* BACKSLASH_SLASH */) {
            return JunctionListType.DISJUNCTION;
        } else {
            throw new IllegalArgumentException("Invalid junction list token type: " + tokenType);
        }
    }

    /**
     * Pushes details of a new junction list onto the stack, indicating the
     * start of a new junction list.
     *
     * @param column The start column of the new junction list.
     * @param tokenType The token type from ANTLR lexer.
     * @throws IllegalArgumentException if invalid junction list token.
     */
    public void startNewJunctionList(int column, int tokenType) throws IllegalArgumentException {
        JunctionListType type = asJunctionListType(tokenType);
        System.out.println("DEBUG: Starting new junction list - column: " + column + ", type: " + type);
        this.stack.push(new JunctionListInfo(type, column));
    }

    /**
     * Removes the topmost junction list record, indicating the end of the
     * current junction list.
     *
     * @throws NoSuchElementException if not inside a junction list.
     */
    public void terminateCurrentJunctionList() throws NoSuchElementException {
        JunctionListInfo terminated = this.stack.pop();
        System.out.println("DEBUG: Terminating junction list - type: " + terminated.type + ", column: " + terminated.column);
    }

    /**
     * Returns true if the given token start column and type match the current
     * junction alignment and type, indicating it is another bullet in the
     * current junction list. If there are no currently active junction lists
     * then this is always false.
     *
     * @param column The token start column.
     * @param tokenType The token type from ANTLR lexer.
     * @return True if token is another bullet in the current junction list.
     */
    public boolean isNewBullet(int column, int tokenType) {
        JunctionListInfo headOrNull = this.stack.peekFirst();
        boolean result = headOrNull != null
            && isJunctionListBulletToken(tokenType)
            && headOrNull.column == column
            && headOrNull.type == asJunctionListType(tokenType);
        
        System.out.println("DEBUG: isNewBullet check - column: " + column + ", tokenType: " + tokenType + 
                          ", expected column: " + (headOrNull != null ? headOrNull.column : "null") + 
                          ", expected type: " + (headOrNull != null ? headOrNull.type : "null") + 
                          ", result: " + result);
        return result;
    }

    /**
     * Returns true if the given token start column is to the right of the
     * current junction list alignment, indicating it is probably contained
     * within the junction list. If there is no currently active junction list
     * then this is always true.
     *
     * @param column The start column of some token.
     * @return True if strictly greater than current junction list alignment.
     */
    public boolean isAboveCurrent(int column) {
        JunctionListInfo headOrNull = this.stack.peekFirst();
        return headOrNull == null || headOrNull.column < column;
    }

    /**
     * Returns true if we can start a new junction list at the given column
     * with the given token type. This is used to determine if we should
     * begin parsing a new junction list.
     *
     * @param column The start column of the token.
     * @param tokenType The token type from ANTLR lexer.
     * @return True if we can start a new junction list.
     */
    public boolean canStartNewJunctionList(int column, int tokenType) {
        boolean isBulletToken = isJunctionListBulletToken(tokenType);
        boolean isAbove = isAboveCurrent(column);
        boolean result = isBulletToken && isAbove;
        
        System.out.println("DEBUG: canStartNewJunctionList - column: " + column + ", tokenType: " + tokenType + 
                          ", isBulletToken: " + isBulletToken + ", isAbove: " + isAbove + 
                          ", currentStackSize: " + stack.size() + ", result: " + result);
        return result;
    }

    /**
     * Clears the junction list stack. This should be called when starting
     * to parse a new top-level construct.
     */
    public void clear() {
        this.stack.clear();
    }

    /**
     * Returns the current nesting depth of junction lists.
     *
     * @return The number of nested junction lists.
     */
    public int getDepth() {
        return this.stack.size();
    }
}
__SPECULAR_FILE_END__
cat > 'tools/cfa/src/main/java/parser/TLAPlusLexer.interp' <<'__SPECULAR_FILE_END__'
token literal names:
null
null
null
null
null
null
','
'ASSUME'
'ASSUMPTION'
'AXIOM'
'CASE'
'CHOOSE'
'CONSTANT'
'CONSTANTS'
'DOMAIN'
'ELSE'
'ENABLED'
'EXCEPT'
'EXTENDS'
'IF'
'IN'
'INSTANCE'
'LET'
'LOCAL'
'MODULE'
'OTHER'
'SF_'
'SUBSET'
'THEN'
'THEOREM'
'UNCHANGED'
'UNION'
'VARIABLE'
'VARIABLES'
'WF_'
'WITH'
'-'
'~'
'\\lnot'
'\\neg'
'[]'
'<>'
'^^'
'!!'
'#'
'##'
'$'
'$$'
'%'
'%%'
'&'
'&&'
'(+)'
'(-)'
'(.)'
'(/)'
'(\\X)'
'*'
'**'
'+'
'++'
'-+->'
'--'
'-|'
'..'
'...'
'/'
'//'
'/='
'/\\'
'::='
':='
':>'
'<'
'<:'
'<='
'<=>'
'='
'=>'
'=<'
'=|'
'>'
'>='
'?'
'??'
'@@'
'\\'
'\\/'
'^'
'|'
'|-'
'|='
'||'
'~>'
'.'
'\\approx'
'\\asymp'
'\\bigcirc'
'\\bullet'
'\\cap'
'\\cdot'
'\\circ'
'\\cong'
'\\cup'
'\\div'
'\\doteq'
'\\equiv'
'\\geq'
'\\gg'
'\\in'
'\\notin'
'\\intersect'
'\\land'
'\\leq'
'\\ll'
'\\lor'
'\\o'
'\\odot'
'\\ominus'
'\\oplus'
'\\oslash'
'\\otimes'
'\\prec'
'\\preceq'
'\\propto'
'\\sim'
'\\simeq'
'\\sqcap'
'\\sqcup'
'\\sqsubset'
'\\sqsubseteq'
'\\sqsupset'
'\\sqsupseteq'
'\\star'
'\\subset'
'\\subseteq'
'\\succ'
'\\succeq'
'\\supset'
'\\supseteq'
'\\union'
'\\uplus'
'\\wr'
'^+'
'^*'
'^#'
'\''
'('
')'
'=='
'_'
'<-'
'!'
'['
']'
'{'
'}'
'<<'
'>>'
'@'
':'
'\\times'
'\\A'
'\\E'
'\\AA'
'\\EE'
'|->'
'->'
null
null
null
null
null
null

token symbolic names:
null
INDENT
DEDENT
LINE_BREAK
AtLeast4Dash
AtLeast4Equal
COMMA
ASSUME
ASSUMPTION
AXIOM
CASE
CHOOSE
CONSTANT
CONSTANTS
DOMAIN
ELSE
ENABLED
EXCEPT
EXTENDS
IF
BIGIN
INSTANCE
LET
LOCAL
MODULE
OTHER
SF_
SUBSET
THEN
THEOREM
UNCHANGED
UNION
VARIABLE
VARIABLES
WF_
WITH
MINUS
TILDE
LNOT
NEG
BRACKETS
ANGLE_BRACKETS
CARET_CARET
BANG_BANG
HASH
HASH_HASH
DOLLAR
DOLLAR_DOLLAR
PERCENT
PERCENT_PERCENT
AMPERSAND
AMPERSAND_AMPERSAND
PAREN_PLUS
PAREN_MINUS
PAREN_DOT
PAREN_SLASH
PAREN_BACKSLASH_X
STAR
STAR_STAR
PLUS
PLUS_PLUS
MINUS_PLUS_ARROW
MINUS_MINUS
MINUS_BAR
DOT_DOT
DOT_DOT_DOT
SLASH
SLASH_SLASH
SLASH_EQUAL
SLASH_BACKSLASH
COLON_COLON_EQUAL
COLON_EQUAL
COLON_GREATER
LESS
LESS_COLON
LESS_EQUAL
LESS_EQUAL_GREATER
EQUAL
EQUAL_GREATER
EQUAL_LESS
EQUAL_BAR
GREATER
GREATER_EQUAL
QUESTION
QUESTION_QUESTION
AT_AT
BACKSLASH
BACKSLASH_SLASH
CARET
BAR
BAR_MINUS
BAR_EQUAL
BAR_BAR
TILDE_GREATER
DOT
APPROX
ASYMP
BIGCIRC
BULLET
CAP
CDOT
CIRC
CONG
CUP
DIV
DOTEQ
EQUIV
GEQ
GG
IN
NOTIN
INTERSECT
LAND
LEQ
LL
LOR
O
ODOT
OMINUS
OPLUS
OSLASH
OTIMES
PREC
PRECEQ
PROPTO
SIM
SIMEQ
SQCAP
SQCUP
SQSQUBSET
SQSQUBSETEQ
SQSQUPSET
SQSQUPSETEQ
STAR_s
SUBSET_s
SUBSETEQ
SUCC
SUCCEQ
SUPSET_s
SUPSETEQ
UNION_s
UPLUS
WR
CARET_PLUS
CARET_STAR
CARET_HASH
PRIME
LPAREN
RPAREN
EQUALS
UNDERSCORE
ASSIGN
BANG
LBRACKET
RBRACKET
LBRACE
RBRACE
DOUBLE_LESS
DOUBLE_GREATER
AT
COLON
TIMES
FORALL
EXISTS
AA
EE
MAPSTO
ARROW
Identifier
Number
String
NEWLINE
WS
COMMENT

rule names:
AtLeast4Dash
AtLeast4Equal
COMMA
ASSUME
ASSUMPTION
AXIOM
CASE
CHOOSE
CONSTANT
CONSTANTS
DOMAIN
ELSE
ENABLED
EXCEPT
EXTENDS
IF
BIGIN
INSTANCE
LET
LOCAL
MODULE
OTHER
SF_
SUBSET
THEN
THEOREM
UNCHANGED
UNION
VARIABLE
VARIABLES
WF_
WITH
MINUS
TILDE
LNOT
NEG
BRACKETS
ANGLE_BRACKETS
CARET_CARET
BANG_BANG
HASH
HASH_HASH
DOLLAR
DOLLAR_DOLLAR
PERCENT
PERCENT_PERCENT
AMPERSAND
AMPERSAND_AMPERSAND
PAREN_PLUS
PAREN_MINUS
PAREN_DOT
PAREN_SLASH
PAREN_BACKSLASH_X
STAR
STAR_STAR
PLUS
PLUS_PLUS
MINUS_PLUS_ARROW
MINUS_MINUS
MINUS_BAR
DOT_DOT
DOT_DOT_DOT
SLASH
SLASH_SLASH
SLASH_EQUAL
SLASH_BACKSLASH
COLON_COLON_EQUAL
COLON_EQUAL
COLON_GREATER
LESS
LESS_COLON
LESS_EQUAL
LESS_EQUAL_GREATER
EQUAL
EQUAL_GREATER
EQUAL_LESS
EQUAL_BAR
GREATER
GREATER_EQUAL
QUESTION
QUESTION_QUESTION
AT_AT
BACKSLASH
BACKSLASH_SLASH
CARET
BAR
BAR_MINUS
BAR_EQUAL
BAR_BAR
TILDE_GREATER
DOT
APPROX
ASYMP
BIGCIRC
BULLET
CAP
CDOT
CIRC
CONG
CUP
DIV
DOTEQ
EQUIV
GEQ
GG
IN
NOTIN
INTERSECT
LAND
LEQ
LL
LOR
O
ODOT
OMINUS
OPLUS
OSLASH
OTIMES
PREC
PRECEQ
PROPTO
SIM
SIMEQ
SQCAP
SQCUP
SQSQUBSET
SQSQUBSETEQ
SQSQUPSET
SQSQUPSETEQ
STAR_s
SUBSET_s
SUBSETEQ
SUCC
SUCCEQ
SUPSET_s
SUPSETEQ
UNION_s
UPLUS
WR
CARET_PLUS
CARET_STAR
CARET_HASH
PRIME
LPAREN
RPAREN
EQUALS
UNDERSCORE
ASSIGN
BANG
LBRACKET
RBRACKET
LBRACE
RBRACE
DOUBLE_LESS
DOUBLE_GREATER
AT
COLON
TIMES
FORALL
EXISTS
AA
EE
MAPSTO
ARROW
Identifier
Number
String
NameChar
Letter
Numeral
NEWLINE
WS
COMMENT
RN

channel names:
DEFAULT_TOKEN_CHANNEL
HIDDEN

mode names:
DEFAULT_MODE

atn:
[4, 0, 173, 1282, 6, -1, 2, 0, 7, 0, 2, 1, 7, 1, 2, 2, 7, 2, 2, 3, 7, 3, 2, 4, 7, 4, 2, 5, 7, 5, 2, 6, 7, 6, 2, 7, 7, 7, 2, 8, 7, 8, 2, 9, 7, 9, 2, 10, 7, 10, 2, 11, 7, 11, 2, 12, 7, 12, 2, 13, 7, 13, 2, 14, 7, 14, 2, 15, 7, 15, 2, 16, 7, 16, 2, 17, 7, 17, 2, 18, 7, 18, 2, 19, 7, 19, 2, 20, 7, 20, 2, 21, 7, 21, 2, 22, 7, 22, 2, 23, 7, 23, 2, 24, 7, 24, 2, 25, 7, 25, 2, 26, 7, 26, 2, 27, 7, 27, 2, 28, 7, 28, 2, 29, 7, 29, 2, 30, 7, 30, 2, 31, 7, 31, 2, 32, 7, 32, 2, 33, 7, 33, 2, 34, 7, 34, 2, 35, 7, 35, 2, 36, 7, 36, 2, 37, 7, 37, 2, 38, 7, 38, 2, 39, 7, 39, 2, 40, 7, 40, 2, 41, 7, 41, 2, 42, 7, 42, 2, 43, 7, 43, 2, 44, 7, 44, 2, 45, 7, 45, 2, 46, 7, 46, 2, 47, 7, 47, 2, 48, 7, 48, 2, 49, 7, 49, 2, 50, 7, 50, 2, 51, 7, 51, 2, 52, 7, 52, 2, 53, 7, 53, 2, 54, 7, 54, 2, 55, 7, 55, 2, 56, 7, 56, 2, 57, 7, 57, 2, 58, 7, 58, 2, 59, 7, 59, 2, 60, 7, 60, 2, 61, 7, 61, 2, 62, 7, 62, 2, 63, 7, 63, 2, 64, 7, 64, 2, 65, 7, 65, 2, 66, 7, 66, 2, 67, 7, 67, 2, 68, 7, 68, 2, 69, 7, 69, 2, 70, 7, 70, 2, 71, 7, 71, 2, 72, 7, 72, 2, 73, 7, 73, 2, 74, 7, 74, 2, 75, 7, 75, 2, 76, 7, 76, 2, 77, 7, 77, 2, 78, 7, 78, 2, 79, 7, 79, 2, 80, 7, 80, 2, 81, 7, 81, 2, 82, 7, 82, 2, 83, 7, 83, 2, 84, 7, 84, 2, 85, 7, 85, 2, 86, 7, 86, 2, 87, 7, 87, 2, 88, 7, 88, 2, 89, 7, 89, 2, 90, 7, 90, 2, 91, 7, 91, 2, 92, 7, 92, 2, 93, 7, 93, 2, 94, 7, 94, 2, 95, 7, 95, 2, 96, 7, 96, 2, 97, 7, 97, 2, 98, 7, 98, 2, 99, 7, 99, 2, 100, 7, 100, 2, 101, 7, 101, 2, 102, 7, 102, 2, 103, 7, 103, 2, 104, 7, 104, 2, 105, 7, 105, 2, 106, 7, 106, 2, 107, 7, 107, 2, 108, 7, 108, 2, 109, 7, 109, 2, 110, 7, 110, 2, 111, 7, 111, 2, 112, 7, 112, 2, 113, 7, 113, 2, 114, 7, 114, 2, 115, 7, 115, 2, 116, 7, 116, 2, 117, 7, 117, 2, 118, 7, 118, 2, 119, 7, 119, 2, 120, 7, 120, 2, 121, 7, 121, 2, 122, 7, 122, 2, 123, 7, 123, 2, 124, 7, 124, 2, 125, 7, 125, 2, 126, 7, 126, 2, 127, 7, 127, 2, 128, 7, 128, 2, 129, 7, 129, 2, 130, 7, 130, 2, 131, 7, 131, 2, 132, 7, 132, 2, 133, 7, 133, 2, 134, 7, 134, 2, 135, 7, 135, 2, 136, 7, 136, 2, 137, 7, 137, 2, 138, 7, 138, 2, 139, 7, 139, 2, 140, 7, 140, 2, 141, 7, 141, 2, 142, 7, 142, 2, 143, 7, 143, 2, 144, 7, 144, 2, 145, 7, 145, 2, 146, 7, 146, 2, 147, 7, 147, 2, 148, 7, 148, 2, 149, 7, 149, 2, 150, 7, 150, 2, 151, 7, 151, 2, 152, 7, 152, 2, 153, 7, 153, 2, 154, 7, 154, 2, 155, 7, 155, 2, 156, 7, 156, 2, 157, 7, 157, 2, 158, 7, 158, 2, 159, 7, 159, 2, 160, 7, 160, 2, 161, 7, 161, 2, 162, 7, 162, 2, 163, 7, 163, 2, 164, 7, 164, 2, 165, 7, 165, 2, 166, 7, 166, 2, 167, 7, 167, 2, 168, 7, 168, 2, 169, 7, 169, 2, 170, 7, 170, 2, 171, 7, 171, 2, 172, 7, 172, 2, 173, 7, 173, 1, 0, 1, 0, 1, 0, 1, 0, 1, 0, 1, 0, 5, 0, 356, 8, 0, 10, 0, 12, 0, 359, 9, 0, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 5, 1, 367, 8, 1, 10, 1, 12, 1, 370, 9, 1, 1, 2, 1, 2, 1, 3, 1, 3, 1, 3, 1, 3, 1, 3, 1, 3, 1, 3, 1, 4, 1, 4, 1, 4, 1, 4, 1, 4, 1, 4, 1, 4, 1, 4, 1, 4, 1, 4, 1, 4, 1, 5, 1, 5, 1, 5, 1, 5, 1, 5, 1, 5, 1, 6, 1, 6, 1, 6, 1, 6, 1, 6, 1, 7, 1, 7, 1, 7, 1, 7, 1, 7, 1, 7, 1, 7, 1, 8, 1, 8, 1, 8, 1, 8, 1, 8, 1, 8, 1, 8, 1, 8, 1, 8, 1, 9, 1, 9, 1, 9, 1, 9, 1, 9, 1, 9, 1, 9, 1, 9, 1, 9, 1, 9, 1, 10, 1, 10, 1, 10, 1, 10, 1, 10, 1, 10, 1, 10, 1, 11, 1, 11, 1, 11, 1, 11, 1, 11, 1, 12, 1, 12, 1, 12, 1, 12, 1, 12, 1, 12, 1, 12, 1, 12, 1, 13, 1, 13, 1, 13, 1, 13, 1, 13, 1, 13, 1, 13, 1, 14, 1, 14, 1, 14, 1, 14, 1, 14, 1, 14, 1, 14, 1, 14, 1, 15, 1, 15, 1, 15, 1, 16, 1, 16, 1, 16, 1, 17, 1, 17, 1, 17, 1, 17, 1, 17, 1, 17, 1, 17, 1, 17, 1, 17, 1, 18, 1, 18, 1, 18, 1, 18, 1, 19, 1, 19, 1, 19, 1, 19, 1, 19, 1, 19, 1, 20, 1, 20, 1, 20, 1, 20, 1, 20, 1, 20, 1, 20, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 22, 1, 22, 1, 22, 1, 22, 1, 23, 1, 23, 1, 23, 1, 23, 1, 23, 1, 23, 1, 23, 1, 24, 1, 24, 1, 24, 1, 24, 1, 24, 1, 25, 1, 25, 1, 25, 1, 25, 1, 25, 1, 25, 1, 25, 1, 25, 1, 26, 1, 26, 1, 26, 1, 26, 1, 26, 1, 26, 1, 26, 1, 26, 1, 26, 1, 26, 1, 27, 1, 27, 1, 27, 1, 27, 1, 27, 1, 27, 1, 28, 1, 28, 1, 28, 1, 28, 1, 28, 1, 28, 1, 28, 1, 28, 1, 28, 1, 29, 1, 29, 1, 29, 1, 29, 1, 29, 1, 29, 1, 29, 1, 29, 1, 29, 1, 29, 1, 30, 1, 30, 1, 30, 1, 30, 1, 31, 1, 31, 1, 31, 1, 31, 1, 31, 1, 32, 1, 32, 1, 33, 1, 33, 1, 34, 1, 34, 1, 34, 1, 34, 1, 34, 1, 34, 1, 35, 1, 35, 1, 35, 1, 35, 1, 35, 1, 36, 1, 36, 1, 36, 1, 37, 1, 37, 1, 37, 1, 38, 1, 38, 1, 38, 1, 39, 1, 39, 1, 39, 1, 40, 1, 40, 1, 41, 1, 41, 1, 41, 1, 42, 1, 42, 1, 43, 1, 43, 1, 43, 1, 44, 1, 44, 1, 45, 1, 45, 1, 45, 1, 46, 1, 46, 1, 47, 1, 47, 1, 47, 1, 48, 1, 48, 1, 48, 1, 48, 1, 49, 1, 49, 1, 49, 1, 49, 1, 50, 1, 50, 1, 50, 1, 50, 1, 51, 1, 51, 1, 51, 1, 51, 1, 52, 1, 52, 1, 52, 1, 52, 1, 52, 1, 53, 1, 53, 1, 54, 1, 54, 1, 54, 1, 55, 1, 55, 1, 56, 1, 56, 1, 56, 1, 57, 1, 57, 1, 57, 1, 57, 1, 57, 1, 58, 1, 58, 1, 58, 1, 59, 1, 59, 1, 59, 1, 60, 1, 60, 1, 60, 1, 61, 1, 61, 1, 61, 1, 61, 1, 62, 1, 62, 1, 63, 1, 63, 1, 63, 1, 64, 1, 64, 1, 64, 1, 65, 1, 65, 1, 65, 1, 66, 1, 66, 1, 66, 1, 66, 1, 67, 1, 67, 1, 67, 1, 68, 1, 68, 1, 68, 1, 69, 1, 69, 1, 70, 1, 70, 1, 70, 1, 71, 1, 71, 1, 71, 1, 72, 1, 72, 1, 72, 1, 72, 1, 73, 1, 73, 1, 74, 1, 74, 1, 74, 1, 75, 1, 75, 1, 75, 1, 76, 1, 76, 1, 76, 1, 77, 1, 77, 1, 78, 1, 78, 1, 78, 1, 79, 1, 79, 1, 80, 1, 80, 1, 80, 1, 81, 1, 81, 1, 81, 1, 82, 1, 82, 1, 83, 1, 83, 1, 83, 1, 84, 1, 84, 1, 85, 1, 85, 1, 86, 1, 86, 1, 86, 1, 87, 1, 87, 1, 87, 1, 88, 1, 88, 1, 88, 1, 89, 1, 89, 1, 89, 1, 90, 1, 90, 1, 91, 1, 91, 1, 91, 1, 91, 1, 91, 1, 91, 1, 91, 1, 91, 1, 92, 1, 92, 1, 92, 1, 92, 1, 92, 1, 92, 1, 92, 1, 93, 1, 93, 1, 93, 1, 93, 1, 93, 1, 93, 1, 93, 1, 93, 1, 93, 1, 94, 1, 94, 1, 94, 1, 94, 1, 94, 1, 94, 1, 94, 1, 94, 1, 95, 1, 95, 1, 95, 1, 95, 1, 95, 1, 96, 1, 96, 1, 96, 1, 96, 1, 96, 1, 96, 1, 97, 1, 97, 1, 97, 1, 97, 1, 97, 1, 97, 1, 98, 1, 98, 1, 98, 1, 98, 1, 98, 1, 98, 1, 99, 1, 99, 1, 99, 1, 99, 1, 99, 1, 100, 1, 100, 1, 100, 1, 100, 1, 100, 1, 101, 1, 101, 1, 101, 1, 101, 1, 101, 1, 101, 1, 101, 1, 102, 1, 102, 1, 102, 1, 102, 1, 102, 1, 102, 1, 102, 1, 103, 1, 103, 1, 103, 1, 103, 1, 103, 1, 104, 1, 104, 1, 104, 1, 104, 1, 105, 1, 105, 1, 105, 1, 105, 1, 106, 1, 106, 1, 106, 1, 106, 1, 106, 1, 106, 1, 106, 1, 107, 1, 107, 1, 107, 1, 107, 1, 107, 1, 107, 1, 107, 1, 107, 1, 107, 1, 107, 1, 107, 1, 108, 1, 108, 1, 108, 1, 108, 1, 108, 1, 108, 1, 109, 1, 109, 1, 109, 1, 109, 1, 109, 1, 110, 1, 110, 1, 110, 1, 110, 1, 111, 1, 111, 1, 111, 1, 111, 1, 111, 1, 112, 1, 112, 1, 112, 1, 113, 1, 113, 1, 113, 1, 113, 1, 113, 1, 113, 1, 114, 1, 114, 1, 114, 1, 114, 1, 114, 1, 114, 1, 114, 1, 114, 1, 115, 1, 115, 1, 115, 1, 115, 1, 115, 1, 115, 1, 115, 1, 116, 1, 116, 1, 116, 1, 116, 1, 116, 1, 116, 1, 116, 1, 116, 1, 117, 1, 117, 1, 117, 1, 117, 1, 117, 1, 117, 1, 117, 1, 117, 1, 118, 1, 118, 1, 118, 1, 118, 1, 118, 1, 118, 1, 119, 1, 119, 1, 119, 1, 119, 1, 119, 1, 119, 1, 119, 1, 119, 1, 120, 1, 120, 1, 120, 1, 120, 1, 120, 1, 120, 1, 120, 1, 120, 1, 121, 1, 121, 1, 121, 1, 121, 1, 121, 1, 122, 1, 122, 1, 122, 1, 122, 1, 122, 1, 122, 1, 122, 1, 123, 1, 123, 1, 123, 1, 123, 1, 123, 1, 123, 1, 123, 1, 124, 1, 124, 1, 124, 1, 124, 1, 124, 1, 124, 1, 124, 1, 125, 1, 125, 1, 125, 1, 125, 1, 125, 1, 125, 1, 125, 1, 125, 1, 125, 1, 125, 1, 126, 1, 126, 1, 126, 1, 126, 1, 126, 1, 126, 1, 126, 1, 126, 1, 126, 1, 126, 1, 126, 1, 126, 1, 127, 1, 127, 1, 127, 1, 127, 1, 127, 1, 127, 1, 127, 1, 127, 1, 127, 1, 127, 1, 128, 1, 128, 1, 128, 1, 128, 1, 128, 1, 128, 1, 128, 1, 128, 1, 128, 1, 128, 1, 128, 1, 128, 1, 129, 1, 129, 1, 129, 1, 129, 1, 129, 1, 129, 1, 130, 1, 130, 1, 130, 1, 130, 1, 130, 1, 130, 1, 130, 1, 130, 1, 131, 1, 131, 1, 131, 1, 131, 1, 131, 1, 131, 1, 131, 1, 131, 1, 131, 1, 131, 1, 132, 1, 132, 1, 132, 1, 132, 1, 132, 1, 132, 1, 133, 1, 133, 1, 133, 1, 133, 1, 133, 1, 133, 1, 133, 1, 133, 1, 134, 1, 134, 1, 134, 1, 134, 1, 134, 1, 134, 1, 134, 1, 134, 1, 135, 1, 135, 1, 135, 1, 135, 1, 135, 1, 135, 1, 135, 1, 135, 1, 135, 1, 135, 1, 136, 1, 136, 1, 136, 1, 136, 1, 136, 1, 136, 1, 136, 1, 137, 1, 137, 1, 137, 1, 137, 1, 137, 1, 137, 1, 137, 1, 138, 1, 138, 1, 138, 1, 138, 1, 139, 1, 139, 1, 139, 1, 140, 1, 140, 1, 140, 1, 141, 1, 141, 1, 141, 1, 142, 1, 142, 1, 143, 1, 143, 1, 144, 1, 144, 1, 145, 1, 145, 1, 145, 1, 146, 1, 146, 1, 147, 1, 147, 1, 147, 1, 148, 1, 148, 1, 149, 1, 149, 1, 150, 1, 150, 1, 151, 1, 151, 1, 152, 1, 152, 1, 153, 1, 153, 1, 153, 1, 154, 1, 154, 1, 154, 1, 155, 1, 155, 1, 156, 1, 156, 1, 157, 1, 157, 1, 157, 1, 157, 1, 157, 1, 157, 1, 157, 1, 158, 1, 158, 1, 158, 1, 159, 1, 159, 1, 159, 1, 160, 1, 160, 1, 160, 1, 160, 1, 161, 1, 161, 1, 161, 1, 161, 1, 162, 1, 162, 1, 162, 1, 162, 1, 163, 1, 163, 1, 163, 1, 164, 5, 164, 1154, 8, 164, 10, 164, 12, 164, 1157, 9, 164, 1, 164, 1, 164, 5, 164, 1161, 8, 164, 10, 164, 12, 164, 1164, 9, 164, 1, 164, 1, 164, 1, 165, 4, 165, 1169, 8, 165, 11, 165, 12, 165, 1170, 1, 165, 5, 165, 1174, 8, 165, 10, 165, 12, 165, 1177, 9, 165, 1, 165, 1, 165, 4, 165, 1181, 8, 165, 11, 165, 12, 165, 1182, 1, 165, 1, 165, 1, 165, 1, 165, 4, 165, 1189, 8, 165, 11, 165, 12, 165, 1190, 1, 165, 1, 165, 1, 165, 1, 165, 4, 165, 1197, 8, 165, 11, 165, 12, 165, 1198, 1, 165, 1, 165, 1, 165, 1, 165, 4, 165, 1205, 8, 165, 11, 165, 12, 165, 1206, 1, 165, 1, 165, 1, 165, 1, 165, 4, 165, 1213, 8, 165, 11, 165, 12, 165, 1214, 1, 165, 1, 165, 1, 165, 1, 165, 4, 165, 1221, 8, 165, 11, 165, 12, 165, 1222, 1, 165, 1, 165, 1, 165, 1, 165, 4, 165, 1229, 8, 165, 11, 165, 12, 165, 1230, 3, 165, 1233, 8, 165, 1, 166, 1, 166, 5, 166, 1237, 8, 166, 10, 166, 12, 166, 1240, 9, 166, 1, 166, 1, 166, 1, 167, 1, 167, 1, 167, 3, 167, 1247, 8, 167, 1, 168, 1, 168, 1, 169, 1, 169, 1, 170, 1, 170, 1, 170, 1, 170, 1, 170, 1, 171, 4, 171, 1259, 8, 171, 11, 171, 12, 171, 1260, 1, 171, 1, 171, 1, 171, 1, 171, 1, 172, 1, 172, 1, 172, 1, 172, 5, 172, 1271, 8, 172, 10, 172, 12, 172, 1274, 9, 172, 1, 172, 1, 172, 1, 173, 3, 173, 1279, 8, 173, 1, 173, 1, 173, 0, 0, 174, 1, 4, 3, 5, 5, 6, 7, 7, 9, 8, 11, 9, 13, 10, 15, 11, 17, 12, 19, 13, 21, 14, 23, 15, 25, 16, 27, 17, 29, 18, 31, 19, 33, 20, 35, 21, 37, 22, 39, 23, 41, 24, 43, 25, 45, 26, 47, 27, 49, 28, 51, 29, 53, 30, 55, 31, 57, 32, 59, 33, 61, 34, 63, 35, 65, 36, 67, 37, 69, 38, 71, 39, 73, 40, 75, 41, 77, 42, 79, 43, 81, 44, 83, 45, 85, 46, 87, 47, 89, 48, 91, 49, 93, 50, 95, 51, 97, 52, 99, 53, 101, 54, 103, 55, 105, 56, 107, 57, 109, 58, 111, 59, 113, 60, 115, 61, 117, 62, 119, 63, 121, 64, 123, 65, 125, 66, 127, 67, 129, 68, 131, 69, 133, 70, 135, 71, 137, 72, 139, 73, 141, 74, 143, 75, 145, 76, 147, 77, 149, 78, 151, 79, 153, 80, 155, 81, 157, 82, 159, 83, 161, 84, 163, 85, 165, 86, 167, 87, 169, 88, 171, 89, 173, 90, 175, 91, 177, 92, 179, 93, 181, 94, 183, 95, 185, 96, 187, 97, 189, 98, 191, 99, 193, 100, 195, 101, 197, 102, 199, 103, 201, 104, 203, 105, 205, 106, 207, 107, 209, 108, 211, 109, 213, 110, 215, 111, 217, 112, 219, 113, 221, 114, 223, 115, 225, 116, 227, 117, 229, 118, 231, 119, 233, 120, 235, 121, 237, 122, 239, 123, 241, 124, 243, 125, 245, 126, 247, 127, 249, 128, 251, 129, 253, 130, 255, 131, 257, 132, 259, 133, 261, 134, 263, 135, 265, 136, 267, 137, 269, 138, 271, 139, 273, 140, 275, 141, 277, 142, 279, 143, 281, 144, 283, 145, 285, 146, 287, 147, 289, 148, 291, 149, 293, 150, 295, 151, 297, 152, 299, 153, 301, 154, 303, 155, 305, 156, 307, 157, 309, 158, 311, 159, 313, 160, 315, 161, 317, 162, 319, 163, 321, 164, 323, 165, 325, 166, 327, 167, 329, 168, 331, 169, 333, 170, 335, 0, 337, 0, 339, 0, 341, 171, 343, 172, 345, 173, 347, 0, 1, 0, 8, 1, 0, 48, 49, 1, 0, 48, 55, 3, 0, 48, 57, 65, 70, 97, 102, 1, 0, 34, 34, 2, 0, 65, 90, 97, 122, 1, 0, 48, 57, 2, 0, 9, 9, 32, 32, 2, 0, 10, 10, 12, 13, 1303, 0, 1, 1, 0, 0, 0, 0, 3, 1, 0, 0, 0, 0, 5, 1, 0, 0, 0, 0, 7, 1, 0, 0, 0, 0, 9, 1, 0, 0, 0, 0, 11, 1, 0, 0, 0, 0, 13, 1, 0, 0, 0, 0, 15, 1, 0, 0, 0, 0, 17, 1, 0, 0, 0, 0, 19, 1, 0, 0, 0, 0, 21, 1, 0, 0, 0, 0, 23, 1, 0, 0, 0, 0, 25, 1, 0, 0, 0, 0, 27, 1, 0, 0, 0, 0, 29, 1, 0, 0, 0, 0, 31, 1, 0, 0, 0, 0, 33, 1, 0, 0, 0, 0, 35, 1, 0, 0, 0, 0, 37, 1, 0, 0, 0, 0, 39, 1, 0, 0, 0, 0, 41, 1, 0, 0, 0, 0, 43, 1, 0, 0, 0, 0, 45, 1, 0, 0, 0, 0, 47, 1, 0, 0, 0, 0, 49, 1, 0, 0, 0, 0, 51, 1, 0, 0, 0, 0, 53, 1, 0, 0, 0, 0, 55, 1, 0, 0, 0, 0, 57, 1, 0, 0, 0, 0, 59, 1, 0, 0, 0, 0, 61, 1, 0, 0, 0, 0, 63, 1, 0, 0, 0, 0, 65, 1, 0, 0, 0, 0, 67, 1, 0, 0, 0, 0, 69, 1, 0, 0, 0, 0, 71, 1, 0, 0, 0, 0, 73, 1, 0, 0, 0, 0, 75, 1, 0, 0, 0, 0, 77, 1, 0, 0, 0, 0, 79, 1, 0, 0, 0, 0, 81, 1, 0, 0, 0, 0, 83, 1, 0, 0, 0, 0, 85, 1, 0, 0, 0, 0, 87, 1, 0, 0, 0, 0, 89, 1, 0, 0, 0, 0, 91, 1, 0, 0, 0, 0, 93, 1, 0, 0, 0, 0, 95, 1, 0, 0, 0, 0, 97, 1, 0, 0, 0, 0, 99, 1, 0, 0, 0, 0, 101, 1, 0, 0, 0, 0, 103, 1, 0, 0, 0, 0, 105, 1, 0, 0, 0, 0, 107, 1, 0, 0, 0, 0, 109, 1, 0, 0, 0, 0, 111, 1, 0, 0, 0, 0, 113, 1, 0, 0, 0, 0, 115, 1, 0, 0, 0, 0, 117, 1, 0, 0, 0, 0, 119, 1, 0, 0, 0, 0, 121, 1, 0, 0, 0, 0, 123, 1, 0, 0, 0, 0, 125, 1, 0, 0, 0, 0, 127, 1, 0, 0, 0, 0, 129, 1, 0, 0, 0, 0, 131, 1, 0, 0, 0, 0, 133, 1, 0, 0, 0, 0, 135, 1, 0, 0, 0, 0, 137, 1, 0, 0, 0, 0, 139, 1, 0, 0, 0, 0, 141, 1, 0, 0, 0, 0, 143, 1, 0, 0, 0, 0, 145, 1, 0, 0, 0, 0, 147, 1, 0, 0, 0, 0, 149, 1, 0, 0, 0, 0, 151, 1, 0, 0, 0, 0, 153, 1, 0, 0, 0, 0, 155, 1, 0, 0, 0, 0, 157, 1, 0, 0, 0, 0, 159, 1, 0, 0, 0, 0, 161, 1, 0, 0, 0, 0, 163, 1, 0, 0, 0, 0, 165, 1, 0, 0, 0, 0, 167, 1, 0, 0, 0, 0, 169, 1, 0, 0, 0, 0, 171, 1, 0, 0, 0, 0, 173, 1, 0, 0, 0, 0, 175, 1, 0, 0, 0, 0, 177, 1, 0, 0, 0, 0, 179, 1, 0, 0, 0, 0, 181, 1, 0, 0, 0, 0, 183, 1, 0, 0, 0, 0, 185, 1, 0, 0, 0, 0, 187, 1, 0, 0, 0, 0, 189, 1, 0, 0, 0, 0, 191, 1, 0, 0, 0, 0, 193, 1, 0, 0, 0, 0, 195, 1, 0, 0, 0, 0, 197, 1, 0, 0, 0, 0, 199, 1, 0, 0, 0, 0, 201, 1, 0, 0, 0, 0, 203, 1, 0, 0, 0, 0, 205, 1, 0, 0, 0, 0, 207, 1, 0, 0, 0, 0, 209, 1, 0, 0, 0, 0, 211, 1, 0, 0, 0, 0, 213, 1, 0, 0, 0, 0, 215, 1, 0, 0, 0, 0, 217, 1, 0, 0, 0, 0, 219, 1, 0, 0, 0, 0, 221, 1, 0, 0, 0, 0, 223, 1, 0, 0, 0, 0, 225, 1, 0, 0, 0, 0, 227, 1, 0, 0, 0, 0, 229, 1, 0, 0, 0, 0, 231, 1, 0, 0, 0, 0, 233, 1, 0, 0, 0, 0, 235, 1, 0, 0, 0, 0, 237, 1, 0, 0, 0, 0, 239, 1, 0, 0, 0, 0, 241, 1, 0, 0, 0, 0, 243, 1, 0, 0, 0, 0, 245, 1, 0, 0, 0, 0, 247, 1, 0, 0, 0, 0, 249, 1, 0, 0, 0, 0, 251, 1, 0, 0, 0, 0, 253, 1, 0, 0, 0, 0, 255, 1, 0, 0, 0, 0, 257, 1, 0, 0, 0, 0, 259, 1, 0, 0, 0, 0, 261, 1, 0, 0, 0, 0, 263, 1, 0, 0, 0, 0, 265, 1, 0, 0, 0, 0, 267, 1, 0, 0, 0, 0, 269, 1, 0, 0, 0, 0, 271, 1, 0, 0, 0, 0, 273, 1, 0, 0, 0, 0, 275, 1, 0, 0, 0, 0, 277, 1, 0, 0, 0, 0, 279, 1, 0, 0, 0, 0, 281, 1, 0, 0, 0, 0, 283, 1, 0, 0, 0, 0, 285, 1, 0, 0, 0, 0, 287, 1, 0, 0, 0, 0, 289, 1, 0, 0, 0, 0, 291, 1, 0, 0, 0, 0, 293, 1, 0, 0, 0, 0, 295, 1, 0, 0, 0, 0, 297, 1, 0, 0, 0, 0, 299, 1, 0, 0, 0, 0, 301, 1, 0, 0, 0, 0, 303, 1, 0, 0, 0, 0, 305, 1, 0, 0, 0, 0, 307, 1, 0, 0, 0, 0, 309, 1, 0, 0, 0, 0, 311, 1, 0, 0, 0, 0, 313, 1, 0, 0, 0, 0, 315, 1, 0, 0, 0, 0, 317, 1, 0, 0, 0, 0, 319, 1, 0, 0, 0, 0, 321, 1, 0, 0, 0, 0, 323, 1, 0, 0, 0, 0, 325, 1, 0, 0, 0, 0, 327, 1, 0, 0, 0, 0, 329, 1, 0, 0, 0, 0, 331, 1, 0, 0, 0, 0, 333, 1, 0, 0, 0, 0, 341, 1, 0, 0, 0, 0, 343, 1, 0, 0, 0, 0, 345, 1, 0, 0, 0, 1, 349, 1, 0, 0, 0, 3, 360, 1, 0, 0, 0, 5, 371, 1, 0, 0, 0, 7, 373, 1, 0, 0, 0, 9, 380, 1, 0, 0, 0, 11, 391, 1, 0, 0, 0, 13, 397, 1, 0, 0, 0, 15, 402, 1, 0, 0, 0, 17, 409, 1, 0, 0, 0, 19, 418, 1, 0, 0, 0, 21, 428, 1, 0, 0, 0, 23, 435, 1, 0, 0, 0, 25, 440, 1, 0, 0, 0, 27, 448, 1, 0, 0, 0, 29, 455, 1, 0, 0, 0, 31, 463, 1, 0, 0, 0, 33, 466, 1, 0, 0, 0, 35, 469, 1, 0, 0, 0, 37, 478, 1, 0, 0, 0, 39, 482, 1, 0, 0, 0, 41, 488, 1, 0, 0, 0, 43, 495, 1, 0, 0, 0, 45, 501, 1, 0, 0, 0, 47, 505, 1, 0, 0, 0, 49, 512, 1, 0, 0, 0, 51, 517, 1, 0, 0, 0, 53, 525, 1, 0, 0, 0, 55, 535, 1, 0, 0, 0, 57, 541, 1, 0, 0, 0, 59, 550, 1, 0, 0, 0, 61, 560, 1, 0, 0, 0, 63, 564, 1, 0, 0, 0, 65, 569, 1, 0, 0, 0, 67, 571, 1, 0, 0, 0, 69, 573, 1, 0, 0, 0, 71, 579, 1, 0, 0, 0, 73, 584, 1, 0, 0, 0, 75, 587, 1, 0, 0, 0, 77, 590, 1, 0, 0, 0, 79, 593, 1, 0, 0, 0, 81, 596, 1, 0, 0, 0, 83, 598, 1, 0, 0, 0, 85, 601, 1, 0, 0, 0, 87, 603, 1, 0, 0, 0, 89, 606, 1, 0, 0, 0, 91, 608, 1, 0, 0, 0, 93, 611, 1, 0, 0, 0, 95, 613, 1, 0, 0, 0, 97, 616, 1, 0, 0, 0, 99, 620, 1, 0, 0, 0, 101, 624, 1, 0, 0, 0, 103, 628, 1, 0, 0, 0, 105, 632, 1, 0, 0, 0, 107, 637, 1, 0, 0, 0, 109, 639, 1, 0, 0, 0, 111, 642, 1, 0, 0, 0, 113, 644, 1, 0, 0, 0, 115, 647, 1, 0, 0, 0, 117, 652, 1, 0, 0, 0, 119, 655, 1, 0, 0, 0, 121, 658, 1, 0, 0, 0, 123, 661, 1, 0, 0, 0, 125, 665, 1, 0, 0, 0, 127, 667, 1, 0, 0, 0, 129, 670, 1, 0, 0, 0, 131, 673, 1, 0, 0, 0, 133, 676, 1, 0, 0, 0, 135, 680, 1, 0, 0, 0, 137, 683, 1, 0, 0, 0, 139, 686, 1, 0, 0, 0, 141, 688, 1, 0, 0, 0, 143, 691, 1, 0, 0, 0, 145, 694, 1, 0, 0, 0, 147, 698, 1, 0, 0, 0, 149, 700, 1, 0, 0, 0, 151, 703, 1, 0, 0, 0, 153, 706, 1, 0, 0, 0, 155, 709, 1, 0, 0, 0, 157, 711, 1, 0, 0, 0, 159, 714, 1, 0, 0, 0, 161, 716, 1, 0, 0, 0, 163, 719, 1, 0, 0, 0, 165, 722, 1, 0, 0, 0, 167, 724, 1, 0, 0, 0, 169, 727, 1, 0, 0, 0, 171, 729, 1, 0, 0, 0, 173, 731, 1, 0, 0, 0, 175, 734, 1, 0, 0, 0, 177, 737, 1, 0, 0, 0, 179, 740, 1, 0, 0, 0, 181, 743, 1, 0, 0, 0, 183, 745, 1, 0, 0, 0, 185, 753, 1, 0, 0, 0, 187, 760, 1, 0, 0, 0, 189, 769, 1, 0, 0, 0, 191, 777, 1, 0, 0, 0, 193, 782, 1, 0, 0, 0, 195, 788, 1, 0, 0, 0, 197, 794, 1, 0, 0, 0, 199, 800, 1, 0, 0, 0, 201, 805, 1, 0, 0, 0, 203, 810, 1, 0, 0, 0, 205, 817, 1, 0, 0, 0, 207, 824, 1, 0, 0, 0, 209, 829, 1, 0, 0, 0, 211, 833, 1, 0, 0, 0, 213, 837, 1, 0, 0, 0, 215, 844, 1, 0, 0, 0, 217, 855, 1, 0, 0, 0, 219, 861, 1, 0, 0, 0, 221, 866, 1, 0, 0, 0, 223, 870, 1, 0, 0, 0, 225, 875, 1, 0, 0, 0, 227, 878, 1, 0, 0, 0, 229, 884, 1, 0, 0, 0, 231, 892, 1, 0, 0, 0, 233, 899, 1, 0, 0, 0, 235, 907, 1, 0, 0, 0, 237, 915, 1, 0, 0, 0, 239, 921, 1, 0, 0, 0, 241, 929, 1, 0, 0, 0, 243, 937, 1, 0, 0, 0, 245, 942, 1, 0, 0, 0, 247, 949, 1, 0, 0, 0, 249, 956, 1, 0, 0, 0, 251, 963, 1, 0, 0, 0, 253, 973, 1, 0, 0, 0, 255, 985, 1, 0, 0, 0, 257, 995, 1, 0, 0, 0, 259, 1007, 1, 0, 0, 0, 261, 1013, 1, 0, 0, 0, 263, 1021, 1, 0, 0, 0, 265, 1031, 1, 0, 0, 0, 267, 1037, 1, 0, 0, 0, 269, 1045, 1, 0, 0, 0, 271, 1053, 1, 0, 0, 0, 273, 1063, 1, 0, 0, 0, 275, 1070, 1, 0, 0, 0, 277, 1077, 1, 0, 0, 0, 279, 1081, 1, 0, 0, 0, 281, 1084, 1, 0, 0, 0, 283, 1087, 1, 0, 0, 0, 285, 1090, 1, 0, 0, 0, 287, 1092, 1, 0, 0, 0, 289, 1094, 1, 0, 0, 0, 291, 1096, 1, 0, 0, 0, 293, 1099, 1, 0, 0, 0, 295, 1101, 1, 0, 0, 0, 297, 1104, 1, 0, 0, 0, 299, 1106, 1, 0, 0, 0, 301, 1108, 1, 0, 0, 0, 303, 1110, 1, 0, 0, 0, 305, 1112, 1, 0, 0, 0, 307, 1114, 1, 0, 0, 0, 309, 1117, 1, 0, 0, 0, 311, 1120, 1, 0, 0, 0, 313, 1122, 1, 0, 0, 0, 315, 1124, 1, 0, 0, 0, 317, 1131, 1, 0, 0, 0, 319, 1134, 1, 0, 0, 0, 321, 1137, 1, 0, 0, 0, 323, 1141, 1, 0, 0, 0, 325, 1145, 1, 0, 0, 0, 327, 1149, 1, 0, 0, 0, 329, 1155, 1, 0, 0, 0, 331, 1232, 1, 0, 0, 0, 333, 1234, 1, 0, 0, 0, 335, 1246, 1, 0, 0, 0, 337, 1248, 1, 0, 0, 0, 339, 1250, 1, 0, 0, 0, 341, 1252, 1, 0, 0, 0, 343, 1258, 1, 0, 0, 0, 345, 1266, 1, 0, 0, 0, 347, 1278, 1, 0, 0, 0, 349, 350, 5, 45, 0, 0, 350, 351, 5, 45, 0, 0, 351, 352, 5, 45, 0, 0, 352, 353, 5, 45, 0, 0, 353, 357, 1, 0, 0, 0, 354, 356, 5, 45, 0, 0, 355, 354, 1, 0, 0, 0, 356, 359, 1, 0, 0, 0, 357, 355, 1, 0, 0, 0, 357, 358, 1, 0, 0, 0, 358, 2, 1, 0, 0, 0, 359, 357, 1, 0, 0, 0, 360, 361, 5, 61, 0, 0, 361, 362, 5, 61, 0, 0, 362, 363, 5, 61, 0, 0, 363, 364, 5, 61, 0, 0, 364, 368, 1, 0, 0, 0, 365, 367, 5, 61, 0, 0, 366, 365, 1, 0, 0, 0, 367, 370, 1, 0, 0, 0, 368, 366, 1, 0, 0, 0, 368, 369, 1, 0, 0, 0, 369, 4, 1, 0, 0, 0, 370, 368, 1, 0, 0, 0, 371, 372, 5, 44, 0, 0, 372, 6, 1, 0, 0, 0, 373, 374, 5, 65, 0, 0, 374, 375, 5, 83, 0, 0, 375, 376, 5, 83, 0, 0, 376, 377, 5, 85, 0, 0, 377, 378, 5, 77, 0, 0, 378, 379, 5, 69, 0, 0, 379, 8, 1, 0, 0, 0, 380, 381, 5, 65, 0, 0, 381, 382, 5, 83, 0, 0, 382, 383, 5, 83, 0, 0, 383, 384, 5, 85, 0, 0, 384, 385, 5, 77, 0, 0, 385, 386, 5, 80, 0, 0, 386, 387, 5, 84, 0, 0, 387, 388, 5, 73, 0, 0, 388, 389, 5, 79, 0, 0, 389, 390, 5, 78, 0, 0, 390, 10, 1, 0, 0, 0, 391, 392, 5, 65, 0, 0, 392, 393, 5, 88, 0, 0, 393, 394, 5, 73, 0, 0, 394, 395, 5, 79, 0, 0, 395, 396, 5, 77, 0, 0, 396, 12, 1, 0, 0, 0, 397, 398, 5, 67, 0, 0, 398, 399, 5, 65, 0, 0, 399, 400, 5, 83, 0, 0, 400, 401, 5, 69, 0, 0, 401, 14, 1, 0, 0, 0, 402, 403, 5, 67, 0, 0, 403, 404, 5, 72, 0, 0, 404, 405, 5, 79, 0, 0, 405, 406, 5, 79, 0, 0, 406, 407, 5, 83, 0, 0, 407, 408, 5, 69, 0, 0, 408, 16, 1, 0, 0, 0, 409, 410, 5, 67, 0, 0, 410, 411, 5, 79, 0, 0, 411, 412, 5, 78, 0, 0, 412, 413, 5, 83, 0, 0, 413, 414, 5, 84, 0, 0, 414, 415, 5, 65, 0, 0, 415, 416, 5, 78, 0, 0, 416, 417, 5, 84, 0, 0, 417, 18, 1, 0, 0, 0, 418, 419, 5, 67, 0, 0, 419, 420, 5, 79, 0, 0, 420, 421, 5, 78, 0, 0, 421, 422, 5, 83, 0, 0, 422, 423, 5, 84, 0, 0, 423, 424, 5, 65, 0, 0, 424, 425, 5, 78, 0, 0, 425, 426, 5, 84, 0, 0, 426, 427, 5, 83, 0, 0, 427, 20, 1, 0, 0, 0, 428, 429, 5, 68, 0, 0, 429, 430, 5, 79, 0, 0, 430, 431, 5, 77, 0, 0, 431, 432, 5, 65, 0, 0, 432, 433, 5, 73, 0, 0, 433, 434, 5, 78, 0, 0, 434, 22, 1, 0, 0, 0, 435, 436, 5, 69, 0, 0, 436, 437, 5, 76, 0, 0, 437, 438, 5, 83, 0, 0, 438, 439, 5, 69, 0, 0, 439, 24, 1, 0, 0, 0, 440, 441, 5, 69, 0, 0, 441, 442, 5, 78, 0, 0, 442, 443, 5, 65, 0, 0, 443, 444, 5, 66, 0, 0, 444, 445, 5, 76, 0, 0, 445, 446, 5, 69, 0, 0, 446, 447, 5, 68, 0, 0, 447, 26, 1, 0, 0, 0, 448, 449, 5, 69, 0, 0, 449, 450, 5, 88, 0, 0, 450, 451, 5, 67, 0, 0, 451, 452, 5, 69, 0, 0, 452, 453, 5, 80, 0, 0, 453, 454, 5, 84, 0, 0, 454, 28, 1, 0, 0, 0, 455, 456, 5, 69, 0, 0, 456, 457, 5, 88, 0, 0, 457, 458, 5, 84, 0, 0, 458, 459, 5, 69, 0, 0, 459, 460, 5, 78, 0, 0, 460, 461, 5, 68, 0, 0, 461, 462, 5, 83, 0, 0, 462, 30, 1, 0, 0, 0, 463, 464, 5, 73, 0, 0, 464, 465, 5, 70, 0, 0, 465, 32, 1, 0, 0, 0, 466, 467, 5, 73, 0, 0, 467, 468, 5, 78, 0, 0, 468, 34, 1, 0, 0, 0, 469, 470, 5, 73, 0, 0, 470, 471, 5, 78, 0, 0, 471, 472, 5, 83, 0, 0, 472, 473, 5, 84, 0, 0, 473, 474, 5, 65, 0, 0, 474, 475, 5, 78, 0, 0, 475, 476, 5, 67, 0, 0, 476, 477, 5, 69, 0, 0, 477, 36, 1, 0, 0, 0, 478, 479, 5, 76, 0, 0, 479, 480, 5, 69, 0, 0, 480, 481, 5, 84, 0, 0, 481, 38, 1, 0, 0, 0, 482, 483, 5, 76, 0, 0, 483, 484, 5, 79, 0, 0, 484, 485, 5, 67, 0, 0, 485, 486, 5, 65, 0, 0, 486, 487, 5, 76, 0, 0, 487, 40, 1, 0, 0, 0, 488, 489, 5, 77, 0, 0, 489, 490, 5, 79, 0, 0, 490, 491, 5, 68, 0, 0, 491, 492, 5, 85, 0, 0, 492, 493, 5, 76, 0, 0, 493, 494, 5, 69, 0, 0, 494, 42, 1, 0, 0, 0, 495, 496, 5, 79, 0, 0, 496, 497, 5, 84, 0, 0, 497, 498, 5, 72, 0, 0, 498, 499, 5, 69, 0, 0, 499, 500, 5, 82, 0, 0, 500, 44, 1, 0, 0, 0, 501, 502, 5, 83, 0, 0, 502, 503, 5, 70, 0, 0, 503, 504, 5, 95, 0, 0, 504, 46, 1, 0, 0, 0, 505, 506, 5, 83, 0, 0, 506, 507, 5, 85, 0, 0, 507, 508, 5, 66, 0, 0, 508, 509, 5, 83, 0, 0, 509, 510, 5, 69, 0, 0, 510, 511, 5, 84, 0, 0, 511, 48, 1, 0, 0, 0, 512, 513, 5, 84, 0, 0, 513, 514, 5, 72, 0, 0, 514, 515, 5, 69, 0, 0, 515, 516, 5, 78, 0, 0, 516, 50, 1, 0, 0, 0, 517, 518, 5, 84, 0, 0, 518, 519, 5, 72, 0, 0, 519, 520, 5, 69, 0, 0, 520, 521, 5, 79, 0, 0, 521, 522, 5, 82, 0, 0, 522, 523, 5, 69, 0, 0, 523, 524, 5, 77, 0, 0, 524, 52, 1, 0, 0, 0, 525, 526, 5, 85, 0, 0, 526, 527, 5, 78, 0, 0, 527, 528, 5, 67, 0, 0, 528, 529, 5, 72, 0, 0, 529, 530, 5, 65, 0, 0, 530, 531, 5, 78, 0, 0, 531, 532, 5, 71, 0, 0, 532, 533, 5, 69, 0, 0, 533, 534, 5, 68, 0, 0, 534, 54, 1, 0, 0, 0, 535, 536, 5, 85, 0, 0, 536, 537, 5, 78, 0, 0, 537, 538, 5, 73, 0, 0, 538, 539, 5, 79, 0, 0, 539, 540, 5, 78, 0, 0, 540, 56, 1, 0, 0, 0, 541, 542, 5, 86, 0, 0, 542, 543, 5, 65, 0, 0, 543, 544, 5, 82, 0, 0, 544, 545, 5, 73, 0, 0, 545, 546, 5, 65, 0, 0, 546, 547, 5, 66, 0, 0, 547, 548, 5, 76, 0, 0, 548, 549, 5, 69, 0, 0, 549, 58, 1, 0, 0, 0, 550, 551, 5, 86, 0, 0, 551, 552, 5, 65, 0, 0, 552, 553, 5, 82, 0, 0, 553, 554, 5, 73, 0, 0, 554, 555, 5, 65, 0, 0, 555, 556, 5, 66, 0, 0, 556, 557, 5, 76, 0, 0, 557, 558, 5, 69, 0, 0, 558, 559, 5, 83, 0, 0, 559, 60, 1, 0, 0, 0, 560, 561, 5, 87, 0, 0, 561, 562, 5, 70, 0, 0, 562, 563, 5, 95, 0, 0, 563, 62, 1, 0, 0, 0, 564, 565, 5, 87, 0, 0, 565, 566, 5, 73, 0, 0, 566, 567, 5, 84, 0, 0, 567, 568, 5, 72, 0, 0, 568, 64, 1, 0, 0, 0, 569, 570, 5, 45, 0, 0, 570, 66, 1, 0, 0, 0, 571, 572, 5, 126, 0, 0, 572, 68, 1, 0, 0, 0, 573, 574, 5, 92, 0, 0, 574, 575, 5, 108, 0, 0, 575, 576, 5, 110, 0, 0, 576, 577, 5, 111, 0, 0, 577, 578, 5, 116, 0, 0, 578, 70, 1, 0, 0, 0, 579, 580, 5, 92, 0, 0, 580, 581, 5, 110, 0, 0, 581, 582, 5, 101, 0, 0, 582, 583, 5, 103, 0, 0, 583, 72, 1, 0, 0, 0, 584, 585, 5, 91, 0, 0, 585, 586, 5, 93, 0, 0, 586, 74, 1, 0, 0, 0, 587, 588, 5, 60, 0, 0, 588, 589, 5, 62, 0, 0, 589, 76, 1, 0, 0, 0, 590, 591, 5, 94, 0, 0, 591, 592, 5, 94, 0, 0, 592, 78, 1, 0, 0, 0, 593, 594, 5, 33, 0, 0, 594, 595, 5, 33, 0, 0, 595, 80, 1, 0, 0, 0, 596, 597, 5, 35, 0, 0, 597, 82, 1, 0, 0, 0, 598, 599, 5, 35, 0, 0, 599, 600, 5, 35, 0, 0, 600, 84, 1, 0, 0, 0, 601, 602, 5, 36, 0, 0, 602, 86, 1, 0, 0, 0, 603, 604, 5, 36, 0, 0, 604, 605, 5, 36, 0, 0, 605, 88, 1, 0, 0, 0, 606, 607, 5, 37, 0, 0, 607, 90, 1, 0, 0, 0, 608, 609, 5, 37, 0, 0, 609, 610, 5, 37, 0, 0, 610, 92, 1, 0, 0, 0, 611, 612, 5, 38, 0, 0, 612, 94, 1, 0, 0, 0, 613, 614, 5, 38, 0, 0, 614, 615, 5, 38, 0, 0, 615, 96, 1, 0, 0, 0, 616, 617, 5, 40, 0, 0, 617, 618, 5, 43, 0, 0, 618, 619, 5, 41, 0, 0, 619, 98, 1, 0, 0, 0, 620, 621, 5, 40, 0, 0, 621, 622, 5, 45, 0, 0, 622, 623, 5, 41, 0, 0, 623, 100, 1, 0, 0, 0, 624, 625, 5, 40, 0, 0, 625, 626, 5, 46, 0, 0, 626, 627, 5, 41, 0, 0, 627, 102, 1, 0, 0, 0, 628, 629, 5, 40, 0, 0, 629, 630, 5, 47, 0, 0, 630, 631, 5, 41, 0, 0, 631, 104, 1, 0, 0, 0, 632, 633, 5, 40, 0, 0, 633, 634, 5, 92, 0, 0, 634, 635, 5, 88, 0, 0, 635, 636, 5, 41, 0, 0, 636, 106, 1, 0, 0, 0, 637, 638, 5, 42, 0, 0, 638, 108, 1, 0, 0, 0, 639, 640, 5, 42, 0, 0, 640, 641, 5, 42, 0, 0, 641, 110, 1, 0, 0, 0, 642, 643, 5, 43, 0, 0, 643, 112, 1, 0, 0, 0, 644, 645, 5, 43, 0, 0, 645, 646, 5, 43, 0, 0, 646, 114, 1, 0, 0, 0, 647, 648, 5, 45, 0, 0, 648, 649, 5, 43, 0, 0, 649, 650, 5, 45, 0, 0, 650, 651, 5, 62, 0, 0, 651, 116, 1, 0, 0, 0, 652, 653, 5, 45, 0, 0, 653, 654, 5, 45, 0, 0, 654, 118, 1, 0, 0, 0, 655, 656, 5, 45, 0, 0, 656, 657, 5, 124, 0, 0, 657, 120, 1, 0, 0, 0, 658, 659, 5, 46, 0, 0, 659, 660, 5, 46, 0, 0, 660, 122, 1, 0, 0, 0, 661, 662, 5, 46, 0, 0, 662, 663, 5, 46, 0, 0, 663, 664, 5, 46, 0, 0, 664, 124, 1, 0, 0, 0, 665, 666, 5, 47, 0, 0, 666, 126, 1, 0, 0, 0, 667, 668, 5, 47, 0, 0, 668, 669, 5, 47, 0, 0, 669, 128, 1, 0, 0, 0, 670, 671, 5, 47, 0, 0, 671, 672, 5, 61, 0, 0, 672, 130, 1, 0, 0, 0, 673, 674, 5, 47, 0, 0, 674, 675, 5, 92, 0, 0, 675, 132, 1, 0, 0, 0, 676, 677, 5, 58, 0, 0, 677, 678, 5, 58, 0, 0, 678, 679, 5, 61, 0, 0, 679, 134, 1, 0, 0, 0, 680, 681, 5, 58, 0, 0, 681, 682, 5, 61, 0, 0, 682, 136, 1, 0, 0, 0, 683, 684, 5, 58, 0, 0, 684, 685, 5, 62, 0, 0, 685, 138, 1, 0, 0, 0, 686, 687, 5, 60, 0, 0, 687, 140, 1, 0, 0, 0, 688, 689, 5, 60, 0, 0, 689, 690, 5, 58, 0, 0, 690, 142, 1, 0, 0, 0, 691, 692, 5, 60, 0, 0, 692, 693, 5, 61, 0, 0, 693, 144, 1, 0, 0, 0, 694, 695, 5, 60, 0, 0, 695, 696, 5, 61, 0, 0, 696, 697, 5, 62, 0, 0, 697, 146, 1, 0, 0, 0, 698, 699, 5, 61, 0, 0, 699, 148, 1, 0, 0, 0, 700, 701, 5, 61, 0, 0, 701, 702, 5, 62, 0, 0, 702, 150, 1, 0, 0, 0, 703, 704, 5, 61, 0, 0, 704, 705, 5, 60, 0, 0, 705, 152, 1, 0, 0, 0, 706, 707, 5, 61, 0, 0, 707, 708, 5, 124, 0, 0, 708, 154, 1, 0, 0, 0, 709, 710, 5, 62, 0, 0, 710, 156, 1, 0, 0, 0, 711, 712, 5, 62, 0, 0, 712, 713, 5, 61, 0, 0, 713, 158, 1, 0, 0, 0, 714, 715, 5, 63, 0, 0, 715, 160, 1, 0, 0, 0, 716, 717, 5, 63, 0, 0, 717, 718, 5, 63, 0, 0, 718, 162, 1, 0, 0, 0, 719, 720, 5, 64, 0, 0, 720, 721, 5, 64, 0, 0, 721, 164, 1, 0, 0, 0, 722, 723, 5, 92, 0, 0, 723, 166, 1, 0, 0, 0, 724, 725, 5, 92, 0, 0, 725, 726, 5, 47, 0, 0, 726, 168, 1, 0, 0, 0, 727, 728, 5, 94, 0, 0, 728, 170, 1, 0, 0, 0, 729, 730, 5, 124, 0, 0, 730, 172, 1, 0, 0, 0, 731, 732, 5, 124, 0, 0, 732, 733, 5, 45, 0, 0, 733, 174, 1, 0, 0, 0, 734, 735, 5, 124, 0, 0, 735, 736, 5, 61, 0, 0, 736, 176, 1, 0, 0, 0, 737, 738, 5, 124, 0, 0, 738, 739, 5, 124, 0, 0, 739, 178, 1, 0, 0, 0, 740, 741, 5, 126, 0, 0, 741, 742, 5, 62, 0, 0, 742, 180, 1, 0, 0, 0, 743, 744, 5, 46, 0, 0, 744, 182, 1, 0, 0, 0, 745, 746, 5, 92, 0, 0, 746, 747, 5, 97, 0, 0, 747, 748, 5, 112, 0, 0, 748, 749, 5, 112, 0, 0, 749, 750, 5, 114, 0, 0, 750, 751, 5, 111, 0, 0, 751, 752, 5, 120, 0, 0, 752, 184, 1, 0, 0, 0, 753, 754, 5, 92, 0, 0, 754, 755, 5, 97, 0, 0, 755, 756, 5, 115, 0, 0, 756, 757, 5, 121, 0, 0, 757, 758, 5, 109, 0, 0, 758, 759, 5, 112, 0, 0, 759, 186, 1, 0, 0, 0, 760, 761, 5, 92, 0, 0, 761, 762, 5, 98, 0, 0, 762, 763, 5, 105, 0, 0, 763, 764, 5, 103, 0, 0, 764, 765, 5, 99, 0, 0, 765, 766, 5, 105, 0, 0, 766, 767, 5, 114, 0, 0, 767, 768, 5, 99, 0, 0, 768, 188, 1, 0, 0, 0, 769, 770, 5, 92, 0, 0, 770, 771, 5, 98, 0, 0, 771, 772, 5, 117, 0, 0, 772, 773, 5, 108, 0, 0, 773, 774, 5, 108, 0, 0, 774, 775, 5, 101, 0, 0, 775, 776, 5, 116, 0, 0, 776, 190, 1, 0, 0, 0, 777, 778, 5, 92, 0, 0, 778, 779, 5, 99, 0, 0, 779, 780, 5, 97, 0, 0, 780, 781, 5, 112, 0, 0, 781, 192, 1, 0, 0, 0, 782, 783, 5, 92, 0, 0, 783, 784, 5, 99, 0, 0, 784, 785, 5, 100, 0, 0, 785, 786, 5, 111, 0, 0, 786, 787, 5, 116, 0, 0, 787, 194, 1, 0, 0, 0, 788, 789, 5, 92, 0, 0, 789, 790, 5, 99, 0, 0, 790, 791, 5, 105, 0, 0, 791, 792, 5, 114, 0, 0, 792, 793, 5, 99, 0, 0, 793, 196, 1, 0, 0, 0, 794, 795, 5, 92, 0, 0, 795, 796, 5, 99, 0, 0, 796, 797, 5, 111, 0, 0, 797, 798, 5, 110, 0, 0, 798, 799, 5, 103, 0, 0, 799, 198, 1, 0, 0, 0, 800, 801, 5, 92, 0, 0, 801, 802, 5, 99, 0, 0, 802, 803, 5, 117, 0, 0, 803, 804, 5, 112, 0, 0, 804, 200, 1, 0, 0, 0, 805, 806, 5, 92, 0, 0, 806, 807, 5, 100, 0, 0, 807, 808, 5, 105, 0, 0, 808, 809, 5, 118, 0, 0, 809, 202, 1, 0, 0, 0, 810, 811, 5, 92, 0, 0, 811, 812, 5, 100, 0, 0, 812, 813, 5, 111, 0, 0, 813, 814, 5, 116, 0, 0, 814, 815, 5, 101, 0, 0, 815, 816, 5, 113, 0, 0, 816, 204, 1, 0, 0, 0, 817, 818, 5, 92, 0, 0, 818, 819, 5, 101, 0, 0, 819, 820, 5, 113, 0, 0, 820, 821, 5, 117, 0, 0, 821, 822, 5, 105, 0, 0, 822, 823, 5, 118, 0, 0, 823, 206, 1, 0, 0, 0, 824, 825, 5, 92, 0, 0, 825, 826, 5, 103, 0, 0, 826, 827, 5, 101, 0, 0, 827, 828, 5, 113, 0, 0, 828, 208, 1, 0, 0, 0, 829, 830, 5, 92, 0, 0, 830, 831, 5, 103, 0, 0, 831, 832, 5, 103, 0, 0, 832, 210, 1, 0, 0, 0, 833, 834, 5, 92, 0, 0, 834, 835, 5, 105, 0, 0, 835, 836, 5, 110, 0, 0, 836, 212, 1, 0, 0, 0, 837, 838, 5, 92, 0, 0, 838, 839, 5, 110, 0, 0, 839, 840, 5, 111, 0, 0, 840, 841, 5, 116, 0, 0, 841, 842, 5, 105, 0, 0, 842, 843, 5, 110, 0, 0, 843, 214, 1, 0, 0, 0, 844, 845, 5, 92, 0, 0, 845, 846, 5, 105, 0, 0, 846, 847, 5, 110, 0, 0, 847, 848, 5, 116, 0, 0, 848, 849, 5, 101, 0, 0, 849, 850, 5, 114, 0, 0, 850, 851, 5, 115, 0, 0, 851, 852, 5, 101, 0, 0, 852, 853, 5, 99, 0, 0, 853, 854, 5, 116, 0, 0, 854, 216, 1, 0, 0, 0, 855, 856, 5, 92, 0, 0, 856, 857, 5, 108, 0, 0, 857, 858, 5, 97, 0, 0, 858, 859, 5, 110, 0, 0, 859, 860, 5, 100, 0, 0, 860, 218, 1, 0, 0, 0, 861, 862, 5, 92, 0, 0, 862, 863, 5, 108, 0, 0, 863, 864, 5, 101, 0, 0, 864, 865, 5, 113, 0, 0, 865, 220, 1, 0, 0, 0, 866, 867, 5, 92, 0, 0, 867, 868, 5, 108, 0, 0, 868, 869, 5, 108, 0, 0, 869, 222, 1, 0, 0, 0, 870, 871, 5, 92, 0, 0, 871, 872, 5, 108, 0, 0, 872, 873, 5, 111, 0, 0, 873, 874, 5, 114, 0, 0, 874, 224, 1, 0, 0, 0, 875, 876, 5, 92, 0, 0, 876, 877, 5, 111, 0, 0, 877, 226, 1, 0, 0, 0, 878, 879, 5, 92, 0, 0, 879, 880, 5, 111, 0, 0, 880, 881, 5, 100, 0, 0, 881, 882, 5, 111, 0, 0, 882, 883, 5, 116, 0, 0, 883, 228, 1, 0, 0, 0, 884, 885, 5, 92, 0, 0, 885, 886, 5, 111, 0, 0, 886, 887, 5, 109, 0, 0, 887, 888, 5, 105, 0, 0, 888, 889, 5, 110, 0, 0, 889, 890, 5, 117, 0, 0, 890, 891, 5, 115, 0, 0, 891, 230, 1, 0, 0, 0, 892, 893, 5, 92, 0, 0, 893, 894, 5, 111, 0, 0, 894, 895, 5, 112, 0, 0, 895, 896, 5, 108, 0, 0, 896, 897, 5, 117, 0, 0, 897, 898, 5, 115, 0, 0, 898, 232, 1, 0, 0, 0, 899, 900, 5, 92, 0, 0, 900, 901, 5, 111, 0, 0, 901, 902, 5, 115, 0, 0, 902, 903, 5, 108, 0, 0, 903, 904, 5, 97, 0, 0, 904, 905, 5, 115, 0, 0, 905, 906, 5, 104, 0, 0, 906, 234, 1, 0, 0, 0, 907, 908, 5, 92, 0, 0, 908, 909, 5, 111, 0, 0, 909, 910, 5, 116, 0, 0, 910, 911, 5, 105, 0, 0, 911, 912, 5, 109, 0, 0, 912, 913, 5, 101, 0, 0, 913, 914, 5, 115, 0, 0, 914, 236, 1, 0, 0, 0, 915, 916, 5, 92, 0, 0, 916, 917, 5, 112, 0, 0, 917, 918, 5, 114, 0, 0, 918, 919, 5, 101, 0, 0, 919, 920, 5, 99, 0, 0, 920, 238, 1, 0, 0, 0, 921, 922, 5, 92, 0, 0, 922, 923, 5, 112, 0, 0, 923, 924, 5, 114, 0, 0, 924, 925, 5, 101, 0, 0, 925, 926, 5, 99, 0, 0, 926, 927, 5, 101, 0, 0, 927, 928, 5, 113, 0, 0, 928, 240, 1, 0, 0, 0, 929, 930, 5, 92, 0, 0, 930, 931, 5, 112, 0, 0, 931, 932, 5, 114, 0, 0, 932, 933, 5, 111, 0, 0, 933, 934, 5, 112, 0, 0, 934, 935, 5, 116, 0, 0, 935, 936, 5, 111, 0, 0, 936, 242, 1, 0, 0, 0, 937, 938, 5, 92, 0, 0, 938, 939, 5, 115, 0, 0, 939, 940, 5, 105, 0, 0, 940, 941, 5, 109, 0, 0, 941, 244, 1, 0, 0, 0, 942, 943, 5, 92, 0, 0, 943, 944, 5, 115, 0, 0, 944, 945, 5, 105, 0, 0, 945, 946, 5, 109, 0, 0, 946, 947, 5, 101, 0, 0, 947, 948, 5, 113, 0, 0, 948, 246, 1, 0, 0, 0, 949, 950, 5, 92, 0, 0, 950, 951, 5, 115, 0, 0, 951, 952, 5, 113, 0, 0, 952, 953, 5, 99, 0, 0, 953, 954, 5, 97, 0, 0, 954, 955, 5, 112, 0, 0, 955, 248, 1, 0, 0, 0, 956, 957, 5, 92, 0, 0, 957, 958, 5, 115, 0, 0, 958, 959, 5, 113, 0, 0, 959, 960, 5, 99, 0, 0, 960, 961, 5, 117, 0, 0, 961, 962, 5, 112, 0, 0, 962, 250, 1, 0, 0, 0, 963, 964, 5, 92, 0, 0, 964, 965, 5, 115, 0, 0, 965, 966, 5, 113, 0, 0, 966, 967, 5, 115, 0, 0, 967, 968, 5, 117, 0, 0, 968, 969, 5, 98, 0, 0, 969, 970, 5, 115, 0, 0, 970, 971, 5, 101, 0, 0, 971, 972, 5, 116, 0, 0, 972, 252, 1, 0, 0, 0, 973, 974, 5, 92, 0, 0, 974, 975, 5, 115, 0, 0, 975, 976, 5, 113, 0, 0, 976, 977, 5, 115, 0, 0, 977, 978, 5, 117, 0, 0, 978, 979, 5, 98, 0, 0, 979, 980, 5, 115, 0, 0, 980, 981, 5, 101, 0, 0, 981, 982, 5, 116, 0, 0, 982, 983, 5, 101, 0, 0, 983, 984, 5, 113, 0, 0, 984, 254, 1, 0, 0, 0, 985, 986, 5, 92, 0, 0, 986, 987, 5, 115, 0, 0, 987, 988, 5, 113, 0, 0, 988, 989, 5, 115, 0, 0, 989, 990, 5, 117, 0, 0, 990, 991, 5, 112, 0, 0, 991, 992, 5, 115, 0, 0, 992, 993, 5, 101, 0, 0, 993, 994, 5, 116, 0, 0, 994, 256, 1, 0, 0, 0, 995, 996, 5, 92, 0, 0, 996, 997, 5, 115, 0, 0, 997, 998, 5, 113, 0, 0, 998, 999, 5, 115, 0, 0, 999, 1000, 5, 117, 0, 0, 1000, 1001, 5, 112, 0, 0, 1001, 1002, 5, 115, 0, 0, 1002, 1003, 5, 101, 0, 0, 1003, 1004, 5, 116, 0, 0, 1004, 1005, 5, 101, 0, 0, 1005, 1006, 5, 113, 0, 0, 1006, 258, 1, 0, 0, 0, 1007, 1008, 5, 92, 0, 0, 1008, 1009, 5, 115, 0, 0, 1009, 1010, 5, 116, 0, 0, 1010, 1011, 5, 97, 0, 0, 1011, 1012, 5, 114, 0, 0, 1012, 260, 1, 0, 0, 0, 1013, 1014, 5, 92, 0, 0, 1014, 1015, 5, 115, 0, 0, 1015, 1016, 5, 117, 0, 0, 1016, 1017, 5, 98, 0, 0, 1017, 1018, 5, 115, 0, 0, 1018, 1019, 5, 101, 0, 0, 1019, 1020, 5, 116, 0, 0, 1020, 262, 1, 0, 0, 0, 1021, 1022, 5, 92, 0, 0, 1022, 1023, 5, 115, 0, 0, 1023, 1024, 5, 117, 0, 0, 1024, 1025, 5, 98, 0, 0, 1025, 1026, 5, 115, 0, 0, 1026, 1027, 5, 101, 0, 0, 1027, 1028, 5, 116, 0, 0, 1028, 1029, 5, 101, 0, 0, 1029, 1030, 5, 113, 0, 0, 1030, 264, 1, 0, 0, 0, 1031, 1032, 5, 92, 0, 0, 1032, 1033, 5, 115, 0, 0, 1033, 1034, 5, 117, 0, 0, 1034, 1035, 5, 99, 0, 0, 1035, 1036, 5, 99, 0, 0, 1036, 266, 1, 0, 0, 0, 1037, 1038, 5, 92, 0, 0, 1038, 1039, 5, 115, 0, 0, 1039, 1040, 5, 117, 0, 0, 1040, 1041, 5, 99, 0, 0, 1041, 1042, 5, 99, 0, 0, 1042, 1043, 5, 101, 0, 0, 1043, 1044, 5, 113, 0, 0, 1044, 268, 1, 0, 0, 0, 1045, 1046, 5, 92, 0, 0, 1046, 1047, 5, 115, 0, 0, 1047, 1048, 5, 117, 0, 0, 1048, 1049, 5, 112, 0, 0, 1049, 1050, 5, 115, 0, 0, 1050, 1051, 5, 101, 0, 0, 1051, 1052, 5, 116, 0, 0, 1052, 270, 1, 0, 0, 0, 1053, 1054, 5, 92, 0, 0, 1054, 1055, 5, 115, 0, 0, 1055, 1056, 5, 117, 0, 0, 1056, 1057, 5, 112, 0, 0, 1057, 1058, 5, 115, 0, 0, 1058, 1059, 5, 101, 0, 0, 1059, 1060, 5, 116, 0, 0, 1060, 1061, 5, 101, 0, 0, 1061, 1062, 5, 113, 0, 0, 1062, 272, 1, 0, 0, 0, 1063, 1064, 5, 92, 0, 0, 1064, 1065, 5, 117, 0, 0, 1065, 1066, 5, 110, 0, 0, 1066, 1067, 5, 105, 0, 0, 1067, 1068, 5, 111, 0, 0, 1068, 1069, 5, 110, 0, 0, 1069, 274, 1, 0, 0, 0, 1070, 1071, 5, 92, 0, 0, 1071, 1072, 5, 117, 0, 0, 1072, 1073, 5, 112, 0, 0, 1073, 1074, 5, 108, 0, 0, 1074, 1075, 5, 117, 0, 0, 1075, 1076, 5, 115, 0, 0, 1076, 276, 1, 0, 0, 0, 1077, 1078, 5, 92, 0, 0, 1078, 1079, 5, 119, 0, 0, 1079, 1080, 5, 114, 0, 0, 1080, 278, 1, 0, 0, 0, 1081, 1082, 5, 94, 0, 0, 1082, 1083, 5, 43, 0, 0, 1083, 280, 1, 0, 0, 0, 1084, 1085, 5, 94, 0, 0, 1085, 1086, 5, 42, 0, 0, 1086, 282, 1, 0, 0, 0, 1087, 1088, 5, 94, 0, 0, 1088, 1089, 5, 35, 0, 0, 1089, 284, 1, 0, 0, 0, 1090, 1091, 5, 39, 0, 0, 1091, 286, 1, 0, 0, 0, 1092, 1093, 5, 40, 0, 0, 1093, 288, 1, 0, 0, 0, 1094, 1095, 5, 41, 0, 0, 1095, 290, 1, 0, 0, 0, 1096, 1097, 5, 61, 0, 0, 1097, 1098, 5, 61, 0, 0, 1098, 292, 1, 0, 0, 0, 1099, 1100, 5, 95, 0, 0, 1100, 294, 1, 0, 0, 0, 1101, 1102, 5, 60, 0, 0, 1102, 1103, 5, 45, 0, 0, 1103, 296, 1, 0, 0, 0, 1104, 1105, 5, 33, 0, 0, 1105, 298, 1, 0, 0, 0, 1106, 1107, 5, 91, 0, 0, 1107, 300, 1, 0, 0, 0, 1108, 1109, 5, 93, 0, 0, 1109, 302, 1, 0, 0, 0, 1110, 1111, 5, 123, 0, 0, 1111, 304, 1, 0, 0, 0, 1112, 1113, 5, 125, 0, 0, 1113, 306, 1, 0, 0, 0, 1114, 1115, 5, 60, 0, 0, 1115, 1116, 5, 60, 0, 0, 1116, 308, 1, 0, 0, 0, 1117, 1118, 5, 62, 0, 0, 1118, 1119, 5, 62, 0, 0, 1119, 310, 1, 0, 0, 0, 1120, 1121, 5, 64, 0, 0, 1121, 312, 1, 0, 0, 0, 1122, 1123, 5, 58, 0, 0, 1123, 314, 1, 0, 0, 0, 1124, 1125, 5, 92, 0, 0, 1125, 1126, 5, 116, 0, 0, 1126, 1127, 5, 105, 0, 0, 1127, 1128, 5, 109, 0, 0, 1128, 1129, 5, 101, 0, 0, 1129, 1130, 5, 115, 0, 0, 1130, 316, 1, 0, 0, 0, 1131, 1132, 5, 92, 0, 0, 1132, 1133, 5, 65, 0, 0, 1133, 318, 1, 0, 0, 0, 1134, 1135, 5, 92, 0, 0, 1135, 1136, 5, 69, 0, 0, 1136, 320, 1, 0, 0, 0, 1137, 1138, 5, 92, 0, 0, 1138, 1139, 5, 65, 0, 0, 1139, 1140, 5, 65, 0, 0, 1140, 322, 1, 0, 0, 0, 1141, 1142, 5, 92, 0, 0, 1142, 1143, 5, 69, 0, 0, 1143, 1144, 5, 69, 0, 0, 1144, 324, 1, 0, 0, 0, 1145, 1146, 5, 124, 0, 0, 1146, 1147, 5, 45, 0, 0, 1147, 1148, 5, 62, 0, 0, 1148, 326, 1, 0, 0, 0, 1149, 1150, 5, 45, 0, 0, 1150, 1151, 5, 62, 0, 0, 1151, 328, 1, 0, 0, 0, 1152, 1154, 3, 335, 167, 0, 1153, 1152, 1, 0, 0, 0, 1154, 1157, 1, 0, 0, 0, 1155, 1153, 1, 0, 0, 0, 1155, 1156, 1, 0, 0, 0, 1156, 1158, 1, 0, 0, 0, 1157, 1155, 1, 0, 0, 0, 1158, 1162, 3, 337, 168, 0, 1159, 1161, 3, 335, 167, 0, 1160, 1159, 1, 0, 0, 0, 1161, 1164, 1, 0, 0, 0, 1162, 1160, 1, 0, 0, 0, 1162, 1163, 1, 0, 0, 0, 1163, 1165, 1, 0, 0, 0, 1164, 1162, 1, 0, 0, 0, 1165, 1166, 4, 164, 0, 0, 1166, 330, 1, 0, 0, 0, 1167, 1169, 3, 339, 169, 0, 1168, 1167, 1, 0, 0, 0, 1169, 1170, 1, 0, 0, 0, 1170, 1168, 1, 0, 0, 0, 1170, 1171, 1, 0, 0, 0, 1171, 1233, 1, 0, 0, 0, 1172, 1174, 3, 339, 169, 0, 1173, 1172, 1, 0, 0, 0, 1174, 1177, 1, 0, 0, 0, 1175, 1173, 1, 0, 0, 0, 1175, 1176, 1, 0, 0, 0, 1176, 1178, 1, 0, 0, 0, 1177, 1175, 1, 0, 0, 0, 1178, 1180, 5, 46, 0, 0, 1179, 1181, 3, 339, 169, 0, 1180, 1179, 1, 0, 0, 0, 1181, 1182, 1, 0, 0, 0, 1182, 1180, 1, 0, 0, 0, 1182, 1183, 1, 0, 0, 0, 1183, 1233, 1, 0, 0, 0, 1184, 1185, 5, 92, 0, 0, 1185, 1186, 5, 98, 0, 0, 1186, 1188, 1, 0, 0, 0, 1187, 1189, 7, 0, 0, 0, 1188, 1187, 1, 0, 0, 0, 1189, 1190, 1, 0, 0, 0, 1190, 1188, 1, 0, 0, 0, 1190, 1191, 1, 0, 0, 0, 1191, 1233, 1, 0, 0, 0, 1192, 1193, 5, 92, 0, 0, 1193, 1194, 5, 66, 0, 0, 1194, 1196, 1, 0, 0, 0, 1195, 1197, 7, 0, 0, 0, 1196, 1195, 1, 0, 0, 0, 1197, 1198, 1, 0, 0, 0, 1198, 1196, 1, 0, 0, 0, 1198, 1199, 1, 0, 0, 0, 1199, 1233, 1, 0, 0, 0, 1200, 1201, 5, 92, 0, 0, 1201, 1202, 5, 111, 0, 0, 1202, 1204, 1, 0, 0, 0, 1203, 1205, 7, 1, 0, 0, 1204, 1203, 1, 0, 0, 0, 1205, 1206, 1, 0, 0, 0, 1206, 1204, 1, 0, 0, 0, 1206, 1207, 1, 0, 0, 0, 1207, 1233, 1, 0, 0, 0, 1208, 1209, 5, 92, 0, 0, 1209, 1210, 5, 79, 0, 0, 1210, 1212, 1, 0, 0, 0, 1211, 1213, 7, 1, 0, 0, 1212, 1211, 1, 0, 0, 0, 1213, 1214, 1, 0, 0, 0, 1214, 1212, 1, 0, 0, 0, 1214, 1215, 1, 0, 0, 0, 1215, 1233, 1, 0, 0, 0, 1216, 1217, 5, 92, 0, 0, 1217, 1218, 5, 104, 0, 0, 1218, 1220, 1, 0, 0, 0, 1219, 1221, 7, 2, 0, 0, 1220, 1219, 1, 0, 0, 0, 1221, 1222, 1, 0, 0, 0, 1222, 1220, 1, 0, 0, 0, 1222, 1223, 1, 0, 0, 0, 1223, 1233, 1, 0, 0, 0, 1224, 1225, 5, 92, 0, 0, 1225, 1226, 5, 72, 0, 0, 1226, 1228, 1, 0, 0, 0, 1227, 1229, 7, 2, 0, 0, 1228, 1227, 1, 0, 0, 0, 1229, 1230, 1, 0, 0, 0, 1230, 1228, 1, 0, 0, 0, 1230, 1231, 1, 0, 0, 0, 1231, 1233, 1, 0, 0, 0, 1232, 1168, 1, 0, 0, 0, 1232, 1175, 1, 0, 0, 0, 1232, 1184, 1, 0, 0, 0, 1232, 1192, 1, 0, 0, 0, 1232, 1200, 1, 0, 0, 0, 1232, 1208, 1, 0, 0, 0, 1232, 1216, 1, 0, 0, 0, 1232, 1224, 1, 0, 0, 0, 1233, 332, 1, 0, 0, 0, 1234, 1238, 5, 34, 0, 0, 1235, 1237, 8, 3, 0, 0, 1236, 1235, 1, 0, 0, 0, 1237, 1240, 1, 0, 0, 0, 1238, 1236, 1, 0, 0, 0, 1238, 1239, 1, 0, 0, 0, 1239, 1241, 1, 0, 0, 0, 1240, 1238, 1, 0, 0, 0, 1241, 1242, 5, 34, 0, 0, 1242, 334, 1, 0, 0, 0, 1243, 1247, 3, 337, 168, 0, 1244, 1247, 3, 339, 169, 0, 1245, 1247, 3, 293, 146, 0, 1246, 1243, 1, 0, 0, 0, 1246, 1244, 1, 0, 0, 0, 1246, 1245, 1, 0, 0, 0, 1247, 336, 1, 0, 0, 0, 1248, 1249, 7, 4, 0, 0, 1249, 338, 1, 0, 0, 0, 1250, 1251, 7, 5, 0, 0, 1251, 340, 1, 0, 0, 0, 1252, 1253, 3, 347, 173, 0, 1253, 1254, 6, 170, 0, 0, 1254, 1255, 1, 0, 0, 0, 1255, 1256, 6, 170, 1, 0, 1256, 342, 1, 0, 0, 0, 1257, 1259, 7, 6, 0, 0, 1258, 1257, 1, 0, 0, 0, 1259, 1260, 1, 0, 0, 0, 1260, 1258, 1, 0, 0, 0, 1260, 1261, 1, 0, 0, 0, 1261, 1262, 1, 0, 0, 0, 1262, 1263, 6, 171, 2, 0, 1263, 1264, 1, 0, 0, 0, 1264, 1265, 6, 171, 1, 0, 1265, 344, 1, 0, 0, 0, 1266, 1267, 5, 92, 0, 0, 1267, 1268, 5, 42, 0, 0, 1268, 1272, 1, 0, 0, 0, 1269, 1271, 8, 7, 0, 0, 1270, 1269, 1, 0, 0, 0, 1271, 1274, 1, 0, 0, 0, 1272, 1270, 1, 0, 0, 0, 1272, 1273, 1, 0, 0, 0, 1273, 1275, 1, 0, 0, 0, 1274, 1272, 1, 0, 0, 0, 1275, 1276, 6, 172, 1, 0, 1276, 346, 1, 0, 0, 0, 1277, 1279, 5, 13, 0, 0, 1278, 1277, 1, 0, 0, 0, 1278, 1279, 1, 0, 0, 0, 1279, 1280, 1, 0, 0, 0, 1280, 1281, 5, 10, 0, 0, 1281, 348, 1, 0, 0, 0, 20, 0, 357, 368, 1155, 1162, 1170, 1175, 1182, 1190, 1198, 1206, 1214, 1222, 1230, 1232, 1238, 1246, 1260, 1272, 1278, 3, 1, 170, 0, 0, 1, 0, 1, 171, 1]
__SPECULAR_FILE_END__
cat > 'tools/cfa/src/main/java/parser/TLAPlusLexer.tokens' <<'__SPECULAR_FILE_END__'
INDENT=1
DEDENT=2
LINE_BREAK=3
AtLeast4Dash=4
AtLeast4Equal=5
COMMA=6
ASSUME=7
ASSUMPTION=8
AXIOM=9
CASE=10
CHOOSE=11
CONSTANT=12
CONSTANTS=13
DOMAIN=14
ELSE=15
ENABLED=16
EXCEPT=17
EXTENDS=18
IF=19
BIGIN=20
INSTANCE=21
LET=22
LOCAL=23
MODULE=24
OTHER=25
SF_=26
SUBSET=27
THEN=28
THEOREM=29
UNCHANGED=30
UNION=31
VARIABLE=32
VARIABLES=33
WF_=34
WITH=35
MINUS=36
TILDE=37
LNOT=38
NEG=39
BRACKETS=40
ANGLE_BRACKETS=41
CARET_CARET=42
BANG_BANG=43
HASH=44
HASH_HASH=45
DOLLAR=46
DOLLAR_DOLLAR=47
PERCENT=48
PERCENT_PERCENT=49
AMPERSAND=50
AMPERSAND_AMPERSAND=51
PAREN_PLUS=52
PAREN_MINUS=53
PAREN_DOT=54
PAREN_SLASH=55
PAREN_BACKSLASH_X=56
STAR=57
STAR_STAR=58
PLUS=59
PLUS_PLUS=60
MINUS_PLUS_ARROW=61
MINUS_MINUS=62
MINUS_BAR=63
DOT_DOT=64
DOT_DOT_DOT=65
SLASH=66
SLASH_SLASH=67
SLASH_EQUAL=68
SLASH_BACKSLASH=69
COLON_COLON_EQUAL=70
COLON_EQUAL=71
COLON_GREATER=72
LESS=73
LESS_COLON=74
LESS_EQUAL=75
LESS_EQUAL_GREATER=76
EQUAL=77
EQUAL_GREATER=78
EQUAL_LESS=79
EQUAL_BAR=80
GREATER=81
GREATER_EQUAL=82
QUESTION=83
QUESTION_QUESTION=84
AT_AT=85
BACKSLASH=86
BACKSLASH_SLASH=87
CARET=88
BAR=89
BAR_MINUS=90
BAR_EQUAL=91
BAR_BAR=92
TILDE_GREATER=93
DOT=94
APPROX=95
ASYMP=96
BIGCIRC=97
BULLET=98
CAP=99
CDOT=100
CIRC=101
CONG=102
CUP=103
DIV=104
DOTEQ=105
EQUIV=106
GEQ=107
GG=108
IN=109
NOTIN=110
INTERSECT=111
LAND=112
LEQ=113
LL=114
LOR=115
O=116
ODOT=117
OMINUS=118
OPLUS=119
OSLASH=120
OTIMES=121
PREC=122
PRECEQ=123
PROPTO=124
SIM=125
SIMEQ=126
SQCAP=127
SQCUP=128
SQSQUBSET=129
SQSQUBSETEQ=130
SQSQUPSET=131
SQSQUPSETEQ=132
STAR_s=133
SUBSET_s=134
SUBSETEQ=135
SUCC=136
SUCCEQ=137
SUPSET_s=138
SUPSETEQ=139
UNION_s=140
UPLUS=141
WR=142
CARET_PLUS=143
CARET_STAR=144
CARET_HASH=145
PRIME=146
LPAREN=147
RPAREN=148
EQUALS=149
UNDERSCORE=150
ASSIGN=151
BANG=152
LBRACKET=153
RBRACKET=154
LBRACE=155
RBRACE=156
DOUBLE_LESS=157
DOUBLE_GREATER=158
AT=159
COLON=160
TIMES=161
FORALL=162
EXISTS=163
AA=164
EE=165
MAPSTO=166
ARROW=167
Identifier=168
Number=169
String=170
NEWLINE=171
WS=172
COMMENT=173
','=6
'ASSUME'=7
'ASSUMPTION'=8
'AXIOM'=9
'CASE'=10
'CHOOSE'=11
'CONSTANT'=12
'CONSTANTS'=13
'DOMAIN'=14
'ELSE'=15
'ENABLED'=16
'EXCEPT'=17
'EXTENDS'=18
'IF'=19
'IN'=20
'INSTANCE'=21
'LET'=22
'LOCAL'=23
'MODULE'=24
'OTHER'=25
'SF_'=26
'SUBSET'=27
'THEN'=28
'THEOREM'=29
'UNCHANGED'=30
'UNION'=31
'VARIABLE'=32
'VARIABLES'=33
'WF_'=34
'WITH'=35
'-'=36
'~'=37
'\\lnot'=38
'\\neg'=39
'[]'=40
'<>'=41
'^^'=42
'!!'=43
'#'=44
'##'=45
'$'=46
'$$'=47
'%'=48
'%%'=49
'&'=50
'&&'=51
'(+)'=52
'(-)'=53
'(.)'=54
'(/)'=55
'(\\X)'=56
'*'=57
'**'=58
'+'=59
'++'=60
'-+->'=61
'--'=62
'-|'=63
'..'=64
'...'=65
'/'=66
'//'=67
'/='=68
'/\\'=69
'::='=70
':='=71
':>'=72
'<'=73
'<:'=74
'<='=75
'<=>'=76
'='=77
'=>'=78
'=<'=79
'=|'=80
'>'=81
'>='=82
'?'=83
'??'=84
'@@'=85
'\\'=86
'\\/'=87
'^'=88
'|'=89
'|-'=90
'|='=91
'||'=92
'~>'=93
'.'=94
'\\approx'=95
'\\asymp'=96
'\\bigcirc'=97
'\\bullet'=98
'\\cap'=99
'\\cdot'=100
'\\circ'=101
'\\cong'=102
'\\cup'=103
'\\div'=104
'\\doteq'=105
'\\equiv'=106
'\\geq'=107
'\\gg'=108
'\\in'=109
'\\notin'=110
'\\intersect'=111
'\\land'=112
'\\leq'=113
'\\ll'=114
'\\lor'=115
'\\o'=116
'\\odot'=117
'\\ominus'=118
'\\oplus'=119
'\\oslash'=120
'\\otimes'=121
'\\prec'=122
'\\preceq'=123
'\\propto'=124
'\\sim'=125
'\\simeq'=126
'\\sqcap'=127
'\\sqcup'=128
'\\sqsubset'=129
'\\sqsubseteq'=130
'\\sqsupset'=131
'\\sqsupseteq'=132
'\\star'=133
'\\subset'=134
'\\subseteq'=135
'\\succ'=136
'\\succeq'=137
'\\supset'=138
'\\supseteq'=139
'\\union'=140
'\\uplus'=141
'\\wr'=142
'^+'=143
'^*'=144
'^#'=145
'\''=146
'('=147
')'=148
'=='=149
'_'=150
'<-'=151
'!'=152
'['=153
']'=154
'{'=155
'}'=156
'<<'=157
'>>'=158
'@'=159
':'=160
'\\times'=161
'\\A'=162
'\\E'=163
'\\AA'=164
'\\EE'=165
'|->'=166
'->'=167
__SPECULAR_FILE_END__
cat > 'tools/cfa/src/main/java/parser/TLAPlusLexerBase.java' <<'__SPECULAR_FILE_END__'
package parser;

import java.util.ArrayDeque;
import java.util.ArrayList;
import java.util.Deque;
import java.util.List;

import org.antlr.v4.runtime.CharStream;
import org.antlr.v4.runtime.CommonToken;
import org.antlr.v4.runtime.Lexer;
import org.antlr.v4.runtime.Token;

public abstract class TLAPlusLexerBase extends Lexer {
    public static int TabSize = 8;

    // Enhanced bracket tracking for different bracket types
    private int _parenthesesLevel = 0;    // ()
    private int _bracketLevel = 0;        // []
    private int _braceLevel = 0;          // {}
    private int _angleLevel = 0;          // <<>>

    // The stack that keeps track of the indentation level
    private final Deque<Integer> _indents = new ArrayDeque<>();
    
    // Context-aware indentation stack
    private final Deque<IndentContext> _indentContexts = new ArrayDeque<>();
    
    // Advanced conjunction/disjunction tracking
    private final Deque<LogicalOperatorContext> _logicalOpStack = new ArrayDeque<>();
    private final List<LogicalOperatorContext> _logicalOpHistory = new ArrayList<>();
    
    // Token analysis buffer for context determination
    private final Deque<Token> _recentTokens = new ArrayDeque<>();
    private static final int MAX_RECENT_TOKENS = 10;

    // A circular buffer where extra tokens are pushed on (see the NEWLINE and WS lexer rules)
    private int _firstTokensInd;
    private int _lastTokenInd;
    private Token[] _buffer = new Token[32];
    private Token _lastToken;
    
    // Inner class for indentation context tracking
    private static class IndentContext {
        int indentLevel;
        ContextType type;
        int lineNumber;
        LogicalOperatorContext associatedLogicalOp;
        
        IndentContext(int level, ContextType contextType, int line) {
            this.indentLevel = level;
            this.type = contextType;
            this.lineNumber = line;
            this.associatedLogicalOp = null;
        }
        
        IndentContext(int level, ContextType contextType, int line, LogicalOperatorContext logicalOp) {
            this.indentLevel = level;
            this.type = contextType;
            this.lineNumber = line;
            this.associatedLogicalOp = logicalOp;
        }
        
        enum ContextType {
            GENERAL,           // General indentation
            CONJUNCTION,       // /\ context
            DISJUNCTION,       // \/ context
            STRUCTURAL         // if/then/else structures
        }
    }
    
    // Class for tracking logical operators (/\ and \/)
    private static class LogicalOperatorContext {
        OperatorType type;
        int indentLevel;
        int lineNumber;
        int charPosition;
        boolean isNested;
        LogicalOperatorContext parent;
        
        LogicalOperatorContext(OperatorType opType, int indent, int line, int charPos) {
            this.type = opType;
            this.indentLevel = indent;
            this.lineNumber = line;
            this.charPosition = charPos;
            this.isNested = false;
            this.parent = null;
        }
        
        enum OperatorType {
            CONJUNCTION,    // /\
            DISJUNCTION     // \/
        }
        
        @Override
        public String toString() {
            return String.format("%s at line %d, indent %d, char %d", 
                type, lineNumber, indentLevel, charPosition);
        }
    }

    protected TLAPlusLexerBase(CharStream input) {
        super(input);
    }

    @Override
    public void emit(Token token) {
        super.setToken(token);

        if (_buffer[_firstTokensInd] != null)
        {
            _lastTokenInd = IncTokenInd(_lastTokenInd);

            if (_lastTokenInd == _firstTokensInd)
            {
                // Enlarge buffer
                Token[] newArray = new Token[_buffer.length * 2];
                int destInd = newArray.length - (_buffer.length - _firstTokensInd);

                System.arraycopy(_buffer, 0, newArray, 0, _firstTokensInd);
                System.arraycopy(_buffer, _firstTokensInd, newArray, destInd, _buffer.length - _firstTokensInd);

                _firstTokensInd = destInd;
                _buffer = newArray;
            }
        }

        _buffer[_lastTokenInd] = token;
        _lastToken = token;
        
        // Track recent tokens for context analysis
        trackRecentToken(token);
        
        // Detect logical operators (/\ and \/)
        detectLogicalOperator(token);
    }

    @Override
    public Token nextToken() {
        // Check if the end-of-file is ahead and there are still some DEDENTS expected.
        // Simplified: no INDENT/DEDENT processing
        // if (_input.LA(1) == EOF && _indents.size() > 0) {
        //     // Previous INDENT/DEDENT logic removed
        // }

        Token next = super.nextToken();

        if (_buffer[_firstTokensInd] == null)
        {
            return next;
        }

        Token result = _buffer[_firstTokensInd];
        _buffer[_firstTokensInd] = null;

        if (_firstTokensInd != _lastTokenInd)
        {
            _firstTokensInd = IncTokenInd(_firstTokensInd);
        }

        return result;
    }

    protected void HandleNewLine() {
        emit(TLAPlusLexer.NEWLINE, HIDDEN, getText());

        char next = (char) _input.LA(1);

        // Process whitespaces in HandleSpaces
        if (next != ' ' && next != '\t' && IsNotNewLineOrComment(next))
        {
            ProcessNewLine(0);
        }
    }

    protected void HandleSpaces() {
        char next = (char) _input.LA(1);

        if ((_lastToken == null || _lastToken.getType() == TLAPlusLexer.NEWLINE) && IsNotNewLineOrComment(next))
        {
            // Calculates the indentation of the provided spaces, taking the
            // following rules into account:
            //
            // "Tabs are replaced (from left to right) by one to eight spaces
            //  such that the total number of characters up to and including
            //  the replacement is a multiple of eight [...]"
            //
            //  -- https://docs.TLAPlus.org/3.1/reference/lexical_analysis.html#indentation

            int indent = 0;
            String text = getText();

            for (int i = 0; i < text.length(); i++) {
                indent += text.charAt(i) == '\t' ? TabSize - indent % TabSize : 1;
            }

            ProcessNewLine(indent);
        }

        emit(TLAPlusLexer.WS, HIDDEN, getText());
    }

    // Legacy methods - replaced by specific bracket tracking
    protected void IncIndentLevel() {
        // Deprecated - use specific bracket level methods
    }

    protected void DecIndentLevel() {
        // Deprecated - use specific bracket level methods
    }

    // Check if we are inside any type of brackets
    private boolean isInsideBrackets() {
        return _parenthesesLevel > 0 || _bracketLevel > 0 || 
               _braceLevel > 0 || _angleLevel > 0;
    }
    
    private boolean IsNotNewLineOrComment(char next) {
        return !isInsideBrackets() && next != '\r' && next != '\n' && next != '\f' && next != '#';
    }

    private void ProcessNewLine(int indent) {
        // Simplified: no LINE_BREAK token
        // emit(TLAPlusLexer.LINE_BREAK);
        
        // Skip indentation processing if we are inside brackets
        if (isInsideBrackets()) {
            return;
        }

        int previous = _indents.size() == 0 ? 0 : _indents.peek();
        
        // Debug: print indentation info
        System.out.println("DEBUG ProcessNewLine: line=" + getLine() + ", indent=" + indent + ", previous=" + previous + ", stack=" + _indents);

        if (indent > previous) {
            _indents.push(indent);
            // Determine context for this indentation level
            IndentContext context = determineContext(indent);
            _indentContexts.push(context);
            System.out.println("DEBUG: Emitting INDENT, new stack=" + _indents);
            // Simplified: no INDENT token
            // emit(TLAPlusLexer.INDENT);
        } else if (indent < previous) {
            // Standard DEDENT processing - generate DEDENT tokens until we reach the target indent
            System.out.println("DEBUG: Standard DEDENT processing from " + previous + " to " + indent);
            while (_indents.size() != 0 && _indents.peek() > indent) {
                System.out.println("DEBUG: Emitting DEDENT, popping " + _indents.peek());
                // Simplified: no DEDENT token
                // emit(TLAPlusLexer.DEDENT);
                _indents.pop();
                
                // Also clean up context stacks
                if (!_indentContexts.isEmpty()) {
                    _indentContexts.pop();
                }
            }
            System.out.println("DEBUG: Standard DEDENT finished: final stack=" + _indents);
        }
    }
    
    // Smart dedent matching that considers logical operator contexts
    private void smartDedentMatching(int targetIndent) {
        // Find the correct indentation level to match
        int targetLevel = findMatchingIndentLevel(targetIndent);
        
        System.out.println("DEBUG smartDedentMatching: targetIndent=" + targetIndent + ", targetLevel=" + targetLevel + ", current stack=" + _indents);
        
        // Emit DEDENT tokens until we reach the target level
        while (_indents.size() != 0 && _indents.peek() > targetLevel) {
            System.out.println("DEBUG: Emitting DEDENT, popping " + _indents.peek());
            // Simplified: no DEDENT token
            // emit(TLAPlusLexer.DEDENT);
            int poppedIndent = _indents.pop();
            
            // Remove corresponding context and clean up logical operator stack
            if (!_indentContexts.isEmpty()) {
                IndentContext poppedContext = _indentContexts.pop();
                cleanupLogicalOperatorStack(poppedIndent, poppedContext);
            }
        }
        
        System.out.println("DEBUG smartDedentMatching finished: final stack=" + _indents);
    }
    
    // Find the correct indentation level to match, considering logical operators
    private int findMatchingIndentLevel(int currentIndent) {
        // Strategy: Look for the nearest matching logical operator indentation
        // or fall back to standard indentation matching
        
        // First, try to find a matching logical operator context
        LogicalOperatorContext matchingOp = findMatchingLogicalOperator(currentIndent);
        if (matchingOp != null) {
            System.out.println("DEBUG: Found matching logical operator: " + matchingOp + ", returning indentLevel=" + matchingOp.indentLevel);
            return matchingOp.indentLevel;
        }
        
        // Fallback to standard indentation matching
        // Find the largest indentation level that is <= currentIndent
        int bestMatch = 0;
        for (Integer indentLevel : _indents) {
            if (indentLevel <= currentIndent && indentLevel > bestMatch) {
                bestMatch = indentLevel;
            }
        }
        
        System.out.println("DEBUG: No logical operator match, using standard matching: bestMatch=" + bestMatch);
        return bestMatch;
    }
    
    // Find a logical operator that should match the current indentation
    private LogicalOperatorContext findMatchingLogicalOperator(int currentIndent) {
        // Look through logical operator history in reverse order
        for (int i = _logicalOpHistory.size() - 1; i >= 0; i--) {
            LogicalOperatorContext op = _logicalOpHistory.get(i);
            
            // Check if this operator's indentation matches or is a valid parent
            if (op.indentLevel == currentIndent) {
                return op; // Exact match
            }
            
            // For nested structures, check if this could be a valid parent
            if (op.indentLevel < currentIndent && 
                (op.type == LogicalOperatorContext.OperatorType.CONJUNCTION || 
                 op.type == LogicalOperatorContext.OperatorType.DISJUNCTION)) {
                
                // Check if there's a valid continuation pattern
                if (isValidLogicalOperatorContinuation(op, currentIndent)) {
                    return op;
                }
            }
        }
        
        return null;
    }
    
    // Check if the current indentation represents a valid continuation of a logical operator
    private boolean isValidLogicalOperatorContinuation(LogicalOperatorContext op, int currentIndent) {
        // This is where we implement the TLA+ specific rules for /\ and \/ continuation
        // In TLA+, logical operators can have their continuations at various indentation levels
        
        // Rule 1: Exact alignment with the operator
        if (currentIndent == op.indentLevel) {
            return true;
        }
        
        // Rule 2: Indentation that aligns with previous elements in the same logical block
        // This requires analyzing the structure more deeply
        
        // For now, accept indentations that are reasonable continuations
        return currentIndent > op.indentLevel && (currentIndent - op.indentLevel) <= 8;
    }
    
    // Clean up logical operator stack when dedenting
    private void cleanupLogicalOperatorStack(int poppedIndent, IndentContext poppedContext) {
        // Remove logical operators that are no longer relevant
        while (!_logicalOpStack.isEmpty() && 
               _logicalOpStack.peekLast().indentLevel >= poppedIndent) {
            _logicalOpStack.removeLast();
        }
    }
    
    // Track recent tokens for context analysis
    private void trackRecentToken(Token token) {
        _recentTokens.addLast(token);
        if (_recentTokens.size() > MAX_RECENT_TOKENS) {
            _recentTokens.removeFirst();
        }
    }
    
    // Detect logical operators and track their context
    private void detectLogicalOperator(Token token) {
        if (token.getType() == TLAPlusLexer.SLASH_BACKSLASH) { // /\
            int currentIndent = getCurrentIndentLevel();
            LogicalOperatorContext conjCtx = new LogicalOperatorContext(
                LogicalOperatorContext.OperatorType.CONJUNCTION,
                currentIndent,
                token.getLine(),
                token.getCharPositionInLine()
            );
            
            // Check if this is nested within another logical operator
            if (!_logicalOpStack.isEmpty()) {
                conjCtx.parent = _logicalOpStack.peekLast();
                conjCtx.isNested = true;
            }
            
            _logicalOpStack.addLast(conjCtx);
            _logicalOpHistory.add(conjCtx);
            
        } else if (token.getType() == TLAPlusLexer.BACKSLASH_SLASH) { // \/
            int currentIndent = getCurrentIndentLevel();
            LogicalOperatorContext disjCtx = new LogicalOperatorContext(
                LogicalOperatorContext.OperatorType.DISJUNCTION,
                currentIndent,
                token.getLine(),
                token.getCharPositionInLine()
            );
            
            // Check if this is nested within another logical operator
            if (!_logicalOpStack.isEmpty()) {
                disjCtx.parent = _logicalOpStack.peekLast();
                disjCtx.isNested = true;
            }
            
            _logicalOpStack.addLast(disjCtx);
            _logicalOpHistory.add(disjCtx);
        }
    }
    
    // Get current indentation level based on the current line's indentation
    private int getCurrentIndentLevel() {
        // Return the line's indentation level, not the token's character position
        // This should be the number of spaces/tabs at the beginning of the line
        
        // Use the current stack state to determine the line's indentation
        // The stack always reflects the current indentation level
        return _indents.size() == 0 ? 0 : _indents.peek();
    }
    
    // Determine the context type for a new indentation level
    private IndentContext determineContext(int indent) {
        // Analyze recent tokens to determine context
        LogicalOperatorContext recentLogicalOp = findMostRecentLogicalOperator(indent);
        
        if (recentLogicalOp != null) {
            if (recentLogicalOp.type == LogicalOperatorContext.OperatorType.CONJUNCTION) {
                return new IndentContext(indent, IndentContext.ContextType.CONJUNCTION, getLine(), recentLogicalOp);
            } else if (recentLogicalOp.type == LogicalOperatorContext.OperatorType.DISJUNCTION) {
                return new IndentContext(indent, IndentContext.ContextType.DISJUNCTION, getLine(), recentLogicalOp);
            }
        }
        
        // Check for structural keywords (IF, THEN, ELSE, etc.)
        if (hasRecentStructuralKeyword()) {
            return new IndentContext(indent, IndentContext.ContextType.STRUCTURAL, getLine());
        }
        
        return new IndentContext(indent, IndentContext.ContextType.GENERAL, getLine());
    }
    
    // Find the most recent logical operator that could affect this indentation
    private LogicalOperatorContext findMostRecentLogicalOperator(int currentIndent) {
        // Look through recent logical operators to find one that matches
        for (int i = _logicalOpHistory.size() - 1; i >= 0; i--) {
            LogicalOperatorContext op = _logicalOpHistory.get(i);
            // If we find an operator at a similar or parent indentation level
            if (op.indentLevel <= currentIndent) {
                return op;
            }
        }
        return null;
    }
    
    // Check if recent tokens contain structural keywords
    private boolean hasRecentStructuralKeyword() {
        for (Token token : _recentTokens) {
            int tokenType = token.getType();
            if (tokenType == TLAPlusLexer.IF || tokenType == TLAPlusLexer.THEN || 
                tokenType == TLAPlusLexer.ELSE || tokenType == TLAPlusLexer.CASE ||
                tokenType == TLAPlusLexer.LET || tokenType == TLAPlusLexer.BIGIN) {
                return true;
            }
        }
        return false;
    }
    
    // Bracket level management methods
    public void incParenLevel() {
        _parenthesesLevel++;
    }
    
    public void decParenLevel() {
        if (_parenthesesLevel > 0) {
            _parenthesesLevel--;
        }
    }
    
    public void incBracketLevel() {
        _bracketLevel++;
    }
    
    public void decBracketLevel() {
        if (_bracketLevel > 0) {
            _bracketLevel--;
        }
    }
    
    public void incBraceLevel() {
        _braceLevel++;
    }
    
    public void decBraceLevel() {
        if (_braceLevel > 0) {
            _braceLevel--;
        }
    }
    
    public void incAngleLevel() {
        _angleLevel++;
    }
    
    public void decAngleLevel() {
        if (_angleLevel > 0) {
            _angleLevel--;
        }
    }

    private int IncTokenInd(int ind) {
        return (ind + 1) % _buffer.length;
    }

    private void emit(int tokenType) {
        emit(tokenType, DEFAULT_TOKEN_CHANNEL, "");
    }

    private void emit(int tokenType, int channel, String text) {
        int charIndex = getCharIndex();
        CommonToken token = new CommonToken(_tokenFactorySourcePair, tokenType, channel, charIndex - text.length(), charIndex - 1);
        token.setLine(getLine());
        token.setCharPositionInLine(getCharPositionInLine());
        token.setText(text);

        emit(token);
    }
}
__SPECULAR_FILE_END__
cat > 'tools/cfa/src/main/java/parser/TLAPlusParser.interp' <<'__SPECULAR_FILE_END__'
token literal names:
null
null
null
null
null
null
','
'ASSUME'
'ASSUMPTION'
'AXIOM'
'CASE'
'CHOOSE'
'CONSTANT'
'CONSTANTS'
'DOMAIN'
'ELSE'
'ENABLED'
'EXCEPT'
'EXTENDS'
'IF'
'IN'
'INSTANCE'
'LET'
'LOCAL'
'MODULE'
'OTHER'
'SF_'
'SUBSET'
'THEN'
'THEOREM'
'UNCHANGED'
'UNION'
'VARIABLE'
'VARIABLES'
'WF_'
'WITH'
'-'
'~'
'\\lnot'
'\\neg'
'[]'
'<>'
'^^'
'!!'
'#'
'##'
'$'
'$$'
'%'
'%%'
'&'
'&&'
'(+)'
'(-)'
'(.)'
'(/)'
'(\\X)'
'*'
'**'
'+'
'++'
'-+->'
'--'
'-|'
'..'
'...'
'/'
'//'
'/='
'/\\'
'::='
':='
':>'
'<'
'<:'
'<='
'<=>'
'='
'=>'
'=<'
'=|'
'>'
'>='
'?'
'??'
'@@'
'\\'
'\\/'
'^'
'|'
'|-'
'|='
'||'
'~>'
'.'
'\\approx'
'\\asymp'
'\\bigcirc'
'\\bullet'
'\\cap'
'\\cdot'
'\\circ'
'\\cong'
'\\cup'
'\\div'
'\\doteq'
'\\equiv'
'\\geq'
'\\gg'
'\\in'
'\\notin'
'\\intersect'
'\\land'
'\\leq'
'\\ll'
'\\lor'
'\\o'
'\\odot'
'\\ominus'
'\\oplus'
'\\oslash'
'\\otimes'
'\\prec'
'\\preceq'
'\\propto'
'\\sim'
'\\simeq'
'\\sqcap'
'\\sqcup'
'\\sqsubset'
'\\sqsubseteq'
'\\sqsupset'
'\\sqsupseteq'
'\\star'
'\\subset'
'\\subseteq'
'\\succ'
'\\succeq'
'\\supset'
'\\supseteq'
'\\union'
'\\uplus'
'\\wr'
'^+'
'^*'
'^#'
'\''
'('
')'
'=='
'_'
'<-'
'!'
'['
']'
'{'
'}'
'<<'
'>>'
'@'
':'
'\\times'
'\\A'
'\\E'
'\\AA'
'\\EE'
'|->'
'->'
null
null
null
null
null
null

token symbolic names:
null
INDENT
DEDENT
LINE_BREAK
AtLeast4Dash
AtLeast4Equal
COMMA
ASSUME
ASSUMPTION
AXIOM
CASE
CHOOSE
CONSTANT
CONSTANTS
DOMAIN
ELSE
ENABLED
EXCEPT
EXTENDS
IF
BIGIN
INSTANCE
LET
LOCAL
MODULE
OTHER
SF_
SUBSET
THEN
THEOREM
UNCHANGED
UNION
VARIABLE
VARIABLES
WF_
WITH
MINUS
TILDE
LNOT
NEG
BRACKETS
ANGLE_BRACKETS
CARET_CARET
BANG_BANG
HASH
HASH_HASH
DOLLAR
DOLLAR_DOLLAR
PERCENT
PERCENT_PERCENT
AMPERSAND
AMPERSAND_AMPERSAND
PAREN_PLUS
PAREN_MINUS
PAREN_DOT
PAREN_SLASH
PAREN_BACKSLASH_X
STAR
STAR_STAR
PLUS
PLUS_PLUS
MINUS_PLUS_ARROW
MINUS_MINUS
MINUS_BAR
DOT_DOT
DOT_DOT_DOT
SLASH
SLASH_SLASH
SLASH_EQUAL
SLASH_BACKSLASH
COLON_COLON_EQUAL
COLON_EQUAL
COLON_GREATER
LESS
LESS_COLON
LESS_EQUAL
LESS_EQUAL_GREATER
EQUAL
EQUAL_GREATER
EQUAL_LESS
EQUAL_BAR
GREATER
GREATER_EQUAL
QUESTION
QUESTION_QUESTION
AT_AT
BACKSLASH
BACKSLASH_SLASH
CARET
BAR
BAR_MINUS
BAR_EQUAL
BAR_BAR
TILDE_GREATER
DOT
APPROX
ASYMP
BIGCIRC
BULLET
CAP
CDOT
CIRC
CONG
CUP
DIV
DOTEQ
EQUIV
GEQ
GG
IN
NOTIN
INTERSECT
LAND
LEQ
LL
LOR
O
ODOT
OMINUS
OPLUS
OSLASH
OTIMES
PREC
PRECEQ
PROPTO
SIM
SIMEQ
SQCAP
SQCUP
SQSQUBSET
SQSQUBSETEQ
SQSQUPSET
SQSQUPSETEQ
STAR_s
SUBSET_s
SUBSETEQ
SUCC
SUCCEQ
SUPSET_s
SUPSETEQ
UNION_s
UPLUS
WR
CARET_PLUS
CARET_STAR
CARET_HASH
PRIME
LPAREN
RPAREN
EQUALS
UNDERSCORE
ASSIGN
BANG
LBRACKET
RBRACKET
LBRACE
RBRACE
DOUBLE_LESS
DOUBLE_GREATER
AT
COLON
TIMES
FORALL
EXISTS
AA
EE
MAPSTO
ARROW
Identifier
Number
String
NEWLINE
WS
COMMENT

rule names:
module
unit
variableDeclaration
constantDeclaration
opDecl
operatorDefinition
nonFixLHS
functionDefinition
quantifierBound
instance
substitution
argument
instancePrefix
generalIdentifier
generalPrefixOp
generalInfixOp
generalPostfixOp
moduleDefinition
assumption
theorem
rightExpression
expression
thenExpression
elseExpression
identifierOrTuple
reservedWord
prefixOp
infixOp
postfixOp
body
aobody
statement


atn:
[4, 1, 173, 842, 2, 0, 7, 0, 2, 1, 7, 1, 2, 2, 7, 2, 2, 3, 7, 3, 2, 4, 7, 4, 2, 5, 7, 5, 2, 6, 7, 6, 2, 7, 7, 7, 2, 8, 7, 8, 2, 9, 7, 9, 2, 10, 7, 10, 2, 11, 7, 11, 2, 12, 7, 12, 2, 13, 7, 13, 2, 14, 7, 14, 2, 15, 7, 15, 2, 16, 7, 16, 2, 17, 7, 17, 2, 18, 7, 18, 2, 19, 7, 19, 2, 20, 7, 20, 2, 21, 7, 21, 2, 22, 7, 22, 2, 23, 7, 23, 2, 24, 7, 24, 2, 25, 7, 25, 2, 26, 7, 26, 2, 27, 7, 27, 2, 28, 7, 28, 2, 29, 7, 29, 2, 30, 7, 30, 2, 31, 7, 31, 1, 0, 1, 0, 1, 0, 1, 0, 1, 0, 1, 0, 1, 0, 1, 0, 1, 0, 5, 0, 74, 8, 0, 10, 0, 12, 0, 77, 9, 0, 1, 0, 3, 0, 80, 8, 0, 1, 0, 5, 0, 83, 8, 0, 10, 0, 12, 0, 86, 9, 0, 1, 0, 1, 0, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 3, 1, 109, 8, 1, 1, 2, 1, 2, 5, 2, 113, 8, 2, 10, 2, 12, 2, 116, 9, 2, 1, 2, 3, 2, 119, 8, 2, 1, 2, 5, 2, 122, 8, 2, 10, 2, 12, 2, 125, 9, 2, 1, 2, 1, 2, 1, 2, 5, 2, 130, 8, 2, 10, 2, 12, 2, 133, 9, 2, 1, 2, 3, 2, 136, 8, 2, 1, 2, 5, 2, 139, 8, 2, 10, 2, 12, 2, 142, 9, 2, 1, 2, 1, 2, 3, 2, 146, 8, 2, 1, 3, 1, 3, 5, 3, 150, 8, 3, 10, 3, 12, 3, 153, 9, 3, 1, 3, 3, 3, 156, 8, 3, 1, 3, 5, 3, 159, 8, 3, 10, 3, 12, 3, 162, 9, 3, 1, 3, 1, 3, 1, 3, 5, 3, 167, 8, 3, 10, 3, 12, 3, 170, 9, 3, 1, 3, 3, 3, 173, 8, 3, 1, 3, 5, 3, 176, 8, 3, 10, 3, 12, 3, 179, 9, 3, 1, 3, 5, 3, 182, 8, 3, 10, 3, 12, 3, 185, 9, 3, 1, 3, 3, 3, 188, 8, 3, 1, 4, 1, 4, 1, 4, 1, 4, 1, 4, 1, 4, 5, 4, 196, 8, 4, 10, 4, 12, 4, 199, 9, 4, 1, 4, 1, 4, 1, 4, 1, 4, 1, 4, 1, 4, 1, 4, 1, 4, 1, 4, 1, 4, 3, 4, 211, 8, 4, 1, 5, 1, 5, 1, 5, 1, 5, 1, 5, 1, 5, 1, 5, 1, 5, 1, 5, 1, 5, 1, 5, 1, 5, 1, 5, 1, 5, 1, 5, 1, 5, 1, 5, 1, 5, 1, 5, 1, 5, 3, 5, 233, 8, 5, 1, 6, 1, 6, 1, 6, 1, 6, 1, 6, 3, 6, 240, 8, 6, 1, 6, 1, 6, 1, 6, 3, 6, 245, 8, 6, 5, 6, 247, 8, 6, 10, 6, 12, 6, 250, 9, 6, 1, 6, 3, 6, 253, 8, 6, 1, 7, 1, 7, 1, 7, 1, 7, 1, 7, 5, 7, 260, 8, 7, 10, 7, 12, 7, 263, 9, 7, 1, 7, 1, 7, 1, 7, 1, 7, 1, 8, 1, 8, 1, 8, 1, 8, 5, 8, 273, 8, 8, 10, 8, 12, 8, 276, 9, 8, 3, 8, 278, 8, 8, 1, 8, 1, 8, 1, 8, 1, 9, 1, 9, 1, 9, 3, 9, 286, 8, 9, 1, 9, 1, 9, 1, 9, 1, 9, 1, 9, 1, 9, 5, 9, 294, 8, 9, 10, 9, 12, 9, 297, 9, 9, 1, 9, 3, 9, 300, 8, 9, 3, 9, 302, 8, 9, 1, 10, 1, 10, 1, 10, 1, 10, 1, 10, 1, 10, 1, 10, 1, 10, 1, 10, 1, 10, 1, 10, 1, 10, 1, 10, 1, 10, 1, 10, 3, 10, 319, 8, 10, 1, 11, 1, 11, 1, 11, 1, 11, 3, 11, 325, 8, 11, 1, 12, 1, 12, 5, 12, 329, 8, 12, 10, 12, 12, 12, 332, 9, 12, 1, 12, 1, 12, 1, 12, 1, 12, 1, 12, 5, 12, 339, 8, 12, 10, 12, 12, 12, 342, 9, 12, 1, 12, 1, 12, 1, 12, 5, 12, 347, 8, 12, 10, 12, 12, 12, 350, 9, 12, 3, 12, 352, 8, 12, 1, 13, 1, 13, 1, 13, 1, 14, 1, 14, 1, 14, 1, 15, 1, 15, 1, 15, 1, 16, 1, 16, 1, 16, 1, 17, 1, 17, 1, 17, 1, 17, 3, 17, 370, 8, 17, 1, 18, 1, 18, 1, 18, 1, 19, 1, 19, 1, 19, 1, 20, 1, 20, 1, 20, 1, 20, 1, 20, 1, 20, 1, 20, 5, 20, 385, 8, 20, 10, 20, 12, 20, 388, 9, 20, 1, 20, 1, 20, 1, 20, 1, 20, 1, 20, 1, 20, 1, 20, 1, 20, 1, 20, 1, 20, 1, 20, 1, 20, 3, 20, 402, 8, 20, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 5, 21, 409, 8, 21, 10, 21, 12, 21, 412, 9, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 5, 21, 433, 8, 21, 10, 21, 12, 21, 436, 9, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 5, 21, 445, 8, 21, 10, 21, 12, 21, 448, 9, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 5, 21, 470, 8, 21, 10, 21, 12, 21, 473, 9, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 5, 21, 491, 8, 21, 10, 21, 12, 21, 494, 9, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 5, 21, 502, 8, 21, 10, 21, 12, 21, 505, 9, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 5, 21, 526, 8, 21, 10, 21, 12, 21, 529, 9, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 5, 21, 542, 8, 21, 10, 21, 12, 21, 545, 9, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 5, 21, 559, 8, 21, 10, 21, 12, 21, 562, 9, 21, 1, 21, 1, 21, 3, 21, 566, 8, 21, 4, 21, 568, 8, 21, 11, 21, 12, 21, 569, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 5, 21, 583, 8, 21, 10, 21, 12, 21, 586, 9, 21, 1, 21, 1, 21, 3, 21, 590, 8, 21, 4, 21, 592, 8, 21, 11, 21, 12, 21, 593, 1, 21, 1, 21, 5, 21, 598, 8, 21, 10, 21, 12, 21, 601, 9, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 5, 21, 609, 8, 21, 10, 21, 12, 21, 612, 9, 21, 3, 21, 614, 8, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 3, 21, 642, 8, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 5, 21, 653, 8, 21, 10, 21, 12, 21, 656, 9, 21, 1, 21, 1, 21, 1, 21, 1, 21, 3, 21, 662, 8, 21, 1, 21, 1, 21, 3, 21, 666, 8, 21, 1, 21, 1, 21, 1, 21, 3, 21, 671, 8, 21, 1, 21, 3, 21, 674, 8, 21, 1, 21, 3, 21, 677, 8, 21, 4, 21, 679, 8, 21, 11, 21, 12, 21, 680, 1, 21, 3, 21, 684, 8, 21, 1, 21, 1, 21, 1, 21, 3, 21, 689, 8, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 1, 21, 3, 21, 701, 8, 21, 1, 22, 1, 22, 1, 22, 1, 22, 1, 22, 1, 22, 1, 22, 1, 22, 3, 22, 711, 8, 22, 1, 22, 1, 22, 1, 22, 1, 22, 1, 22, 1, 22, 5, 22, 719, 8, 22, 10, 22, 12, 22, 722, 9, 22, 1, 22, 1, 22, 3, 22, 726, 8, 22, 1, 23, 3, 23, 729, 8, 23, 1, 23, 3, 23, 732, 8, 23, 1, 23, 1, 23, 3, 23, 736, 8, 23, 1, 23, 1, 23, 1, 24, 1, 24, 1, 24, 1, 24, 1, 24, 5, 24, 745, 8, 24, 10, 24, 12, 24, 748, 9, 24, 1, 24, 3, 24, 751, 8, 24, 1, 25, 1, 25, 1, 26, 1, 26, 1, 27, 1, 27, 1, 28, 1, 28, 1, 29, 1, 29, 1, 29, 1, 29, 1, 29, 1, 29, 3, 29, 767, 8, 29, 1, 30, 1, 30, 1, 30, 3, 30, 772, 8, 30, 4, 30, 774, 8, 30, 11, 30, 12, 30, 775, 1, 30, 1, 30, 1, 30, 3, 30, 781, 8, 30, 4, 30, 783, 8, 30, 11, 30, 12, 30, 784, 1, 30, 1, 30, 1, 30, 3, 30, 790, 8, 30, 1, 30, 1, 30, 1, 30, 1, 30, 3, 30, 796, 8, 30, 4, 30, 798, 8, 30, 11, 30, 12, 30, 799, 1, 30, 1, 30, 5, 30, 804, 8, 30, 10, 30, 12, 30, 807, 9, 30, 1, 30, 1, 30, 1, 30, 3, 30, 812, 8, 30, 1, 30, 1, 30, 1, 30, 1, 30, 3, 30, 818, 8, 30, 4, 30, 820, 8, 30, 11, 30, 12, 30, 821, 1, 30, 1, 30, 5, 30, 826, 8, 30, 10, 30, 12, 30, 829, 9, 30, 1, 30, 3, 30, 832, 8, 30, 1, 31, 4, 31, 835, 8, 31, 11, 31, 12, 31, 836, 1, 31, 3, 31, 840, 8, 31, 1, 31, 0, 0, 32, 0, 2, 4, 6, 8, 10, 12, 14, 16, 18, 20, 22, 24, 26, 28, 30, 32, 34, 36, 38, 40, 42, 44, 46, 48, 50, 52, 54, 56, 58, 60, 62, 0, 10, 1, 0, 32, 33, 1, 0, 7, 9, 2, 0, 56, 56, 161, 161, 1, 0, 162, 163, 1, 0, 162, 165, 2, 0, 26, 26, 34, 34, 1, 0, 7, 35, 5, 0, 14, 14, 16, 16, 27, 27, 30, 31, 36, 41, 2, 0, 36, 36, 42, 142, 1, 0, 143, 146, 961, 0, 64, 1, 0, 0, 0, 2, 108, 1, 0, 0, 0, 4, 110, 1, 0, 0, 0, 6, 147, 1, 0, 0, 0, 8, 210, 1, 0, 0, 0, 10, 232, 1, 0, 0, 0, 12, 252, 1, 0, 0, 0, 14, 254, 1, 0, 0, 0, 16, 277, 1, 0, 0, 0, 18, 301, 1, 0, 0, 0, 20, 318, 1, 0, 0, 0, 22, 324, 1, 0, 0, 0, 24, 351, 1, 0, 0, 0, 26, 353, 1, 0, 0, 0, 28, 356, 1, 0, 0, 0, 30, 359, 1, 0, 0, 0, 32, 362, 1, 0, 0, 0, 34, 365, 1, 0, 0, 0, 36, 371, 1, 0, 0, 0, 38, 374, 1, 0, 0, 0, 40, 401, 1, 0, 0, 0, 42, 700, 1, 0, 0, 0, 44, 725, 1, 0, 0, 0, 46, 731, 1, 0, 0, 0, 48, 750, 1, 0, 0, 0, 50, 752, 1, 0, 0, 0, 52, 754, 1, 0, 0, 0, 54, 756, 1, 0, 0, 0, 56, 758, 1, 0, 0, 0, 58, 766, 1, 0, 0, 0, 60, 831, 1, 0, 0, 0, 62, 834, 1, 0, 0, 0, 64, 65, 5, 4, 0, 0, 65, 66, 5, 24, 0, 0, 66, 67, 5, 168, 0, 0, 67, 68, 5, 4, 0, 0, 68, 79, 5, 3, 0, 0, 69, 70, 5, 18, 0, 0, 70, 75, 5, 168, 0, 0, 71, 72, 5, 6, 0, 0, 72, 74, 5, 168, 0, 0, 73, 71, 1, 0, 0, 0, 74, 77, 1, 0, 0, 0, 75, 73, 1, 0, 0, 0, 75, 76, 1, 0, 0, 0, 76, 78, 1, 0, 0, 0, 77, 75, 1, 0, 0, 0, 78, 80, 5, 3, 0, 0, 79, 69, 1, 0, 0, 0, 79, 80, 1, 0, 0, 0, 80, 84, 1, 0, 0, 0, 81, 83, 3, 2, 1, 0, 82, 81, 1, 0, 0, 0, 83, 86, 1, 0, 0, 0, 84, 82, 1, 0, 0, 0, 84, 85, 1, 0, 0, 0, 85, 87, 1, 0, 0, 0, 86, 84, 1, 0, 0, 0, 87, 88, 5, 5, 0, 0, 88, 1, 1, 0, 0, 0, 89, 109, 3, 4, 2, 0, 90, 109, 3, 6, 3, 0, 91, 109, 3, 10, 5, 0, 92, 93, 5, 23, 0, 0, 93, 109, 3, 10, 5, 0, 94, 109, 3, 14, 7, 0, 95, 96, 5, 23, 0, 0, 96, 109, 3, 14, 7, 0, 97, 109, 3, 18, 9, 0, 98, 99, 5, 23, 0, 0, 99, 109, 3, 18, 9, 0, 100, 109, 3, 34, 17, 0, 101, 102, 5, 23, 0, 0, 102, 109, 3, 34, 17, 0, 103, 109, 3, 36, 18, 0, 104, 109, 3, 38, 19, 0, 105, 109, 3, 0, 0, 0, 106, 109, 5, 4, 0, 0, 107, 109, 5, 3, 0, 0, 108, 89, 1, 0, 0, 0, 108, 90, 1, 0, 0, 0, 108, 91, 1, 0, 0, 0, 108, 92, 1, 0, 0, 0, 108, 94, 1, 0, 0, 0, 108, 95, 1, 0, 0, 0, 108, 97, 1, 0, 0, 0, 108, 98, 1, 0, 0, 0, 108, 100, 1, 0, 0, 0, 108, 101, 1, 0, 0, 0, 108, 103, 1, 0, 0, 0, 108, 104, 1, 0, 0, 0, 108, 105, 1, 0, 0, 0, 108, 106, 1, 0, 0, 0, 108, 107, 1, 0, 0, 0, 109, 3, 1, 0, 0, 0, 110, 114, 7, 0, 0, 0, 111, 113, 5, 3, 0, 0, 112, 111, 1, 0, 0, 0, 113, 116, 1, 0, 0, 0, 114, 112, 1, 0, 0, 0, 114, 115, 1, 0, 0, 0, 115, 118, 1, 0, 0, 0, 116, 114, 1, 0, 0, 0, 117, 119, 5, 1, 0, 0, 118, 117, 1, 0, 0, 0, 118, 119, 1, 0, 0, 0, 119, 123, 1, 0, 0, 0, 120, 122, 5, 3, 0, 0, 121, 120, 1, 0, 0, 0, 122, 125, 1, 0, 0, 0, 123, 121, 1, 0, 0, 0, 123, 124, 1, 0, 0, 0, 124, 126, 1, 0, 0, 0, 125, 123, 1, 0, 0, 0, 126, 140, 5, 168, 0, 0, 127, 131, 5, 6, 0, 0, 128, 130, 5, 3, 0, 0, 129, 128, 1, 0, 0, 0, 130, 133, 1, 0, 0, 0, 131, 129, 1, 0, 0, 0, 131, 132, 1, 0, 0, 0, 132, 135, 1, 0, 0, 0, 133, 131, 1, 0, 0, 0, 134, 136, 5, 1, 0, 0, 135, 134, 1, 0, 0, 0, 135, 136, 1, 0, 0, 0, 136, 137, 1, 0, 0, 0, 137, 139, 5, 168, 0, 0, 138, 127, 1, 0, 0, 0, 139, 142, 1, 0, 0, 0, 140, 138, 1, 0, 0, 0, 140, 141, 1, 0, 0, 0, 141, 143, 1, 0, 0, 0, 142, 140, 1, 0, 0, 0, 143, 145, 5, 3, 0, 0, 144, 146, 5, 2, 0, 0, 145, 144, 1, 0, 0, 0, 145, 146, 1, 0, 0, 0, 146, 5, 1, 0, 0, 0, 147, 151, 5, 13, 0, 0, 148, 150, 5, 3, 0, 0, 149, 148, 1, 0, 0, 0, 150, 153, 1, 0, 0, 0, 151, 149, 1, 0, 0, 0, 151, 152, 1, 0, 0, 0, 152, 155, 1, 0, 0, 0, 153, 151, 1, 0, 0, 0, 154, 156, 5, 1, 0, 0, 155, 154, 1, 0, 0, 0, 155, 156, 1, 0, 0, 0, 156, 160, 1, 0, 0, 0, 157, 159, 5, 3, 0, 0, 158, 157, 1, 0, 0, 0, 159, 162, 1, 0, 0, 0, 160, 158, 1, 0, 0, 0, 160, 161, 1, 0, 0, 0, 161, 163, 1, 0, 0, 0, 162, 160, 1, 0, 0, 0, 163, 177, 3, 8, 4, 0, 164, 168, 5, 6, 0, 0, 165, 167, 5, 3, 0, 0, 166, 165, 1, 0, 0, 0, 167, 170, 1, 0, 0, 0, 168, 166, 1, 0, 0, 0, 168, 169, 1, 0, 0, 0, 169, 172, 1, 0, 0, 0, 170, 168, 1, 0, 0, 0, 171, 173, 5, 1, 0, 0, 172, 171, 1, 0, 0, 0, 172, 173, 1, 0, 0, 0, 173, 174, 1, 0, 0, 0, 174, 176, 3, 8, 4, 0, 175, 164, 1, 0, 0, 0, 176, 179, 1, 0, 0, 0, 177, 175, 1, 0, 0, 0, 177, 178, 1, 0, 0, 0, 178, 183, 1, 0, 0, 0, 179, 177, 1, 0, 0, 0, 180, 182, 5, 3, 0, 0, 181, 180, 1, 0, 0, 0, 182, 185, 1, 0, 0, 0, 183, 181, 1, 0, 0, 0, 183, 184, 1, 0, 0, 0, 184, 187, 1, 0, 0, 0, 185, 183, 1, 0, 0, 0, 186, 188, 5, 2, 0, 0, 187, 186, 1, 0, 0, 0, 187, 188, 1, 0, 0, 0, 188, 7, 1, 0, 0, 0, 189, 211, 5, 168, 0, 0, 190, 191, 5, 168, 0, 0, 191, 192, 5, 147, 0, 0, 192, 197, 5, 150, 0, 0, 193, 194, 5, 6, 0, 0, 194, 196, 5, 150, 0, 0, 195, 193, 1, 0, 0, 0, 196, 199, 1, 0, 0, 0, 197, 195, 1, 0, 0, 0, 197, 198, 1, 0, 0, 0, 198, 200, 1, 0, 0, 0, 199, 197, 1, 0, 0, 0, 200, 211, 5, 148, 0, 0, 201, 202, 3, 52, 26, 0, 202, 203, 5, 150, 0, 0, 203, 211, 1, 0, 0, 0, 204, 205, 5, 150, 0, 0, 205, 206, 3, 54, 27, 0, 206, 207, 5, 150, 0, 0, 207, 211, 1, 0, 0, 0, 208, 209, 5, 150, 0, 0, 209, 211, 3, 56, 28, 0, 210, 189, 1, 0, 0, 0, 210, 190, 1, 0, 0, 0, 210, 201, 1, 0, 0, 0, 210, 204, 1, 0, 0, 0, 210, 208, 1, 0, 0, 0, 211, 9, 1, 0, 0, 0, 212, 213, 3, 12, 6, 0, 213, 214, 5, 149, 0, 0, 214, 215, 3, 58, 29, 0, 215, 233, 1, 0, 0, 0, 216, 217, 3, 52, 26, 0, 217, 218, 5, 168, 0, 0, 218, 219, 5, 149, 0, 0, 219, 220, 3, 58, 29, 0, 220, 233, 1, 0, 0, 0, 221, 222, 5, 168, 0, 0, 222, 223, 3, 54, 27, 0, 223, 224, 5, 168, 0, 0, 224, 225, 5, 149, 0, 0, 225, 226, 3, 58, 29, 0, 226, 233, 1, 0, 0, 0, 227, 228, 5, 168, 0, 0, 228, 229, 3, 56, 28, 0, 229, 230, 5, 149, 0, 0, 230, 231, 3, 58, 29, 0, 231, 233, 1, 0, 0, 0, 232, 212, 1, 0, 0, 0, 232, 216, 1, 0, 0, 0, 232, 221, 1, 0, 0, 0, 232, 227, 1, 0, 0, 0, 233, 11, 1, 0, 0, 0, 234, 253, 5, 168, 0, 0, 235, 236, 5, 168, 0, 0, 236, 239, 5, 147, 0, 0, 237, 240, 5, 168, 0, 0, 238, 240, 3, 8, 4, 0, 239, 237, 1, 0, 0, 0, 239, 238, 1, 0, 0, 0, 240, 248, 1, 0, 0, 0, 241, 244, 5, 6, 0, 0, 242, 245, 5, 168, 0, 0, 243, 245, 3, 8, 4, 0, 244, 242, 1, 0, 0, 0, 244, 243, 1, 0, 0, 0, 245, 247, 1, 0, 0, 0, 246, 241, 1, 0, 0, 0, 247, 250, 1, 0, 0, 0, 248, 246, 1, 0, 0, 0, 248, 249, 1, 0, 0, 0, 249, 251, 1, 0, 0, 0, 250, 248, 1, 0, 0, 0, 251, 253, 5, 148, 0, 0, 252, 234, 1, 0, 0, 0, 252, 235, 1, 0, 0, 0, 253, 13, 1, 0, 0, 0, 254, 255, 5, 168, 0, 0, 255, 256, 5, 153, 0, 0, 256, 261, 3, 16, 8, 0, 257, 258, 5, 6, 0, 0, 258, 260, 3, 16, 8, 0, 259, 257, 1, 0, 0, 0, 260, 263, 1, 0, 0, 0, 261, 259, 1, 0, 0, 0, 261, 262, 1, 0, 0, 0, 262, 264, 1, 0, 0, 0, 263, 261, 1, 0, 0, 0, 264, 265, 5, 154, 0, 0, 265, 266, 5, 149, 0, 0, 266, 267, 3, 58, 29, 0, 267, 15, 1, 0, 0, 0, 268, 278, 3, 48, 24, 0, 269, 274, 5, 168, 0, 0, 270, 271, 5, 6, 0, 0, 271, 273, 5, 168, 0, 0, 272, 270, 1, 0, 0, 0, 273, 276, 1, 0, 0, 0, 274, 272, 1, 0, 0, 0, 274, 275, 1, 0, 0, 0, 275, 278, 1, 0, 0, 0, 276, 274, 1, 0, 0, 0, 277, 268, 1, 0, 0, 0, 277, 269, 1, 0, 0, 0, 278, 279, 1, 0, 0, 0, 279, 280, 5, 109, 0, 0, 280, 281, 3, 42, 21, 0, 281, 17, 1, 0, 0, 0, 282, 283, 5, 21, 0, 0, 283, 285, 5, 168, 0, 0, 284, 286, 5, 3, 0, 0, 285, 284, 1, 0, 0, 0, 285, 286, 1, 0, 0, 0, 286, 302, 1, 0, 0, 0, 287, 288, 5, 21, 0, 0, 288, 289, 5, 168, 0, 0, 289, 290, 5, 35, 0, 0, 290, 295, 3, 20, 10, 0, 291, 292, 5, 6, 0, 0, 292, 294, 3, 20, 10, 0, 293, 291, 1, 0, 0, 0, 294, 297, 1, 0, 0, 0, 295, 293, 1, 0, 0, 0, 295, 296, 1, 0, 0, 0, 296, 299, 1, 0, 0, 0, 297, 295, 1, 0, 0, 0, 298, 300, 5, 3, 0, 0, 299, 298, 1, 0, 0, 0, 299, 300, 1, 0, 0, 0, 300, 302, 1, 0, 0, 0, 301, 282, 1, 0, 0, 0, 301, 287, 1, 0, 0, 0, 302, 19, 1, 0, 0, 0, 303, 304, 5, 168, 0, 0, 304, 305, 5, 151, 0, 0, 305, 319, 3, 22, 11, 0, 306, 307, 3, 52, 26, 0, 307, 308, 5, 151, 0, 0, 308, 309, 3, 22, 11, 0, 309, 319, 1, 0, 0, 0, 310, 311, 3, 54, 27, 0, 311, 312, 5, 151, 0, 0, 312, 313, 3, 22, 11, 0, 313, 319, 1, 0, 0, 0, 314, 315, 3, 56, 28, 0, 315, 316, 5, 151, 0, 0, 316, 317, 3, 22, 11, 0, 317, 319, 1, 0, 0, 0, 318, 303, 1, 0, 0, 0, 318, 306, 1, 0, 0, 0, 318, 310, 1, 0, 0, 0, 318, 314, 1, 0, 0, 0, 319, 21, 1, 0, 0, 0, 320, 325, 3, 42, 21, 0, 321, 325, 3, 28, 14, 0, 322, 325, 3, 30, 15, 0, 323, 325, 3, 32, 16, 0, 324, 320, 1, 0, 0, 0, 324, 321, 1, 0, 0, 0, 324, 322, 1, 0, 0, 0, 324, 323, 1, 0, 0, 0, 325, 23, 1, 0, 0, 0, 326, 327, 5, 168, 0, 0, 327, 329, 5, 152, 0, 0, 328, 326, 1, 0, 0, 0, 329, 332, 1, 0, 0, 0, 330, 328, 1, 0, 0, 0, 330, 331, 1, 0, 0, 0, 331, 352, 1, 0, 0, 0, 332, 330, 1, 0, 0, 0, 333, 334, 5, 168, 0, 0, 334, 335, 5, 147, 0, 0, 335, 340, 3, 42, 21, 0, 336, 337, 5, 6, 0, 0, 337, 339, 3, 42, 21, 0, 338, 336, 1, 0, 0, 0, 339, 342, 1, 0, 0, 0, 340, 338, 1, 0, 0, 0, 340, 341, 1, 0, 0, 0, 341, 343, 1, 0, 0, 0, 342, 340, 1, 0, 0, 0, 343, 344, 5, 148, 0, 0, 344, 345, 5, 152, 0, 0, 345, 347, 1, 0, 0, 0, 346, 333, 1, 0, 0, 0, 347, 350, 1, 0, 0, 0, 348, 346, 1, 0, 0, 0, 348, 349, 1, 0, 0, 0, 349, 352, 1, 0, 0, 0, 350, 348, 1, 0, 0, 0, 351, 330, 1, 0, 0, 0, 351, 348, 1, 0, 0, 0, 352, 25, 1, 0, 0, 0, 353, 354, 3, 24, 12, 0, 354, 355, 5, 168, 0, 0, 355, 27, 1, 0, 0, 0, 356, 357, 3, 24, 12, 0, 357, 358, 3, 52, 26, 0, 358, 29, 1, 0, 0, 0, 359, 360, 3, 24, 12, 0, 360, 361, 3, 54, 27, 0, 361, 31, 1, 0, 0, 0, 362, 363, 3, 24, 12, 0, 363, 364, 3, 56, 28, 0, 364, 33, 1, 0, 0, 0, 365, 366, 3, 12, 6, 0, 366, 367, 5, 149, 0, 0, 367, 369, 3, 18, 9, 0, 368, 370, 5, 3, 0, 0, 369, 368, 1, 0, 0, 0, 369, 370, 1, 0, 0, 0, 370, 35, 1, 0, 0, 0, 371, 372, 7, 1, 0, 0, 372, 373, 3, 58, 29, 0, 373, 37, 1, 0, 0, 0, 374, 375, 5, 29, 0, 0, 375, 376, 3, 58, 29, 0, 376, 39, 1, 0, 0, 0, 377, 378, 3, 32, 16, 0, 378, 379, 3, 40, 20, 0, 379, 402, 1, 0, 0, 0, 380, 381, 5, 153, 0, 0, 381, 386, 3, 42, 21, 0, 382, 383, 5, 6, 0, 0, 383, 385, 3, 42, 21, 0, 384, 382, 1, 0, 0, 0, 385, 388, 1, 0, 0, 0, 386, 384, 1, 0, 0, 0, 386, 387, 1, 0, 0, 0, 387, 389, 1, 0, 0, 0, 388, 386, 1, 0, 0, 0, 389, 390, 5, 154, 0, 0, 390, 391, 3, 40, 20, 0, 391, 402, 1, 0, 0, 0, 392, 393, 7, 2, 0, 0, 393, 394, 3, 42, 21, 0, 394, 395, 3, 40, 20, 0, 395, 402, 1, 0, 0, 0, 396, 397, 3, 30, 15, 0, 397, 398, 3, 42, 21, 0, 398, 399, 3, 40, 20, 0, 399, 402, 1, 0, 0, 0, 400, 402, 1, 0, 0, 0, 401, 377, 1, 0, 0, 0, 401, 380, 1, 0, 0, 0, 401, 392, 1, 0, 0, 0, 401, 396, 1, 0, 0, 0, 401, 400, 1, 0, 0, 0, 402, 41, 1, 0, 0, 0, 403, 404, 3, 26, 13, 0, 404, 405, 5, 147, 0, 0, 405, 410, 3, 22, 11, 0, 406, 407, 5, 6, 0, 0, 407, 409, 3, 22, 11, 0, 408, 406, 1, 0, 0, 0, 409, 412, 1, 0, 0, 0, 410, 408, 1, 0, 0, 0, 410, 411, 1, 0, 0, 0, 411, 413, 1, 0, 0, 0, 412, 410, 1, 0, 0, 0, 413, 414, 5, 148, 0, 0, 414, 415, 3, 40, 20, 0, 415, 701, 1, 0, 0, 0, 416, 417, 3, 28, 14, 0, 417, 418, 3, 42, 21, 0, 418, 419, 3, 40, 20, 0, 419, 701, 1, 0, 0, 0, 420, 421, 3, 26, 13, 0, 421, 422, 3, 40, 20, 0, 422, 701, 1, 0, 0, 0, 423, 424, 5, 147, 0, 0, 424, 425, 3, 42, 21, 0, 425, 426, 5, 148, 0, 0, 426, 427, 3, 40, 20, 0, 427, 701, 1, 0, 0, 0, 428, 429, 7, 3, 0, 0, 429, 434, 3, 16, 8, 0, 430, 431, 5, 6, 0, 0, 431, 433, 3, 16, 8, 0, 432, 430, 1, 0, 0, 0, 433, 436, 1, 0, 0, 0, 434, 432, 1, 0, 0, 0, 434, 435, 1, 0, 0, 0, 435, 437, 1, 0, 0, 0, 436, 434, 1, 0, 0, 0, 437, 438, 5, 160, 0, 0, 438, 439, 3, 58, 29, 0, 439, 701, 1, 0, 0, 0, 440, 441, 7, 4, 0, 0, 441, 446, 5, 168, 0, 0, 442, 443, 5, 6, 0, 0, 443, 445, 5, 168, 0, 0, 444, 442, 1, 0, 0, 0, 445, 448, 1, 0, 0, 0, 446, 444, 1, 0, 0, 0, 446, 447, 1, 0, 0, 0, 447, 449, 1, 0, 0, 0, 448, 446, 1, 0, 0, 0, 449, 450, 5, 160, 0, 0, 450, 701, 3, 58, 29, 0, 451, 452, 5, 11, 0, 0, 452, 453, 3, 48, 24, 0, 453, 454, 5, 160, 0, 0, 454, 455, 3, 58, 29, 0, 455, 701, 1, 0, 0, 0, 456, 457, 5, 11, 0, 0, 457, 458, 3, 48, 24, 0, 458, 459, 5, 109, 0, 0, 459, 460, 3, 42, 21, 0, 460, 461, 5, 160, 0, 0, 461, 462, 3, 58, 29, 0, 462, 701, 1, 0, 0, 0, 463, 464, 5, 155, 0, 0, 464, 701, 5, 156, 0, 0, 465, 466, 5, 155, 0, 0, 466, 471, 3, 42, 21, 0, 467, 468, 5, 6, 0, 0, 468, 470, 3, 42, 21, 0, 469, 467, 1, 0, 0, 0, 470, 473, 1, 0, 0, 0, 471, 469, 1, 0, 0, 0, 471, 472, 1, 0, 0, 0, 472, 474, 1, 0, 0, 0, 473, 471, 1, 0, 0, 0, 474, 475, 5, 156, 0, 0, 475, 701, 1, 0, 0, 0, 476, 477, 5, 155, 0, 0, 477, 478, 3, 48, 24, 0, 478, 479, 5, 109, 0, 0, 479, 480, 3, 42, 21, 0, 480, 481, 5, 160, 0, 0, 481, 482, 3, 58, 29, 0, 482, 483, 5, 156, 0, 0, 483, 701, 1, 0, 0, 0, 484, 485, 5, 155, 0, 0, 485, 486, 3, 42, 21, 0, 486, 487, 5, 160, 0, 0, 487, 492, 3, 16, 8, 0, 488, 489, 5, 6, 0, 0, 489, 491, 3, 16, 8, 0, 490, 488, 1, 0, 0, 0, 491, 494, 1, 0, 0, 0, 492, 490, 1, 0, 0, 0, 492, 493, 1, 0, 0, 0, 493, 495, 1, 0, 0, 0, 494, 492, 1, 0, 0, 0, 495, 496, 5, 156, 0, 0, 496, 701, 1, 0, 0, 0, 497, 498, 5, 153, 0, 0, 498, 503, 3, 16, 8, 0, 499, 500, 5, 6, 0, 0, 500, 502, 3, 16, 8, 0, 501, 499, 1, 0, 0, 0, 502, 505, 1, 0, 0, 0, 503, 501, 1, 0, 0, 0, 503, 504, 1, 0, 0, 0, 504, 506, 1, 0, 0, 0, 505, 503, 1, 0, 0, 0, 506, 507, 5, 166, 0, 0, 507, 508, 3, 42, 21, 0, 508, 509, 5, 154, 0, 0, 509, 701, 1, 0, 0, 0, 510, 511, 5, 153, 0, 0, 511, 512, 3, 42, 21, 0, 512, 513, 5, 167, 0, 0, 513, 514, 3, 42, 21, 0, 514, 515, 5, 154, 0, 0, 515, 701, 1, 0, 0, 0, 516, 517, 5, 153, 0, 0, 517, 518, 5, 168, 0, 0, 518, 519, 5, 166, 0, 0, 519, 520, 3, 42, 21, 0, 520, 527, 1, 0, 0, 0, 521, 522, 5, 6, 0, 0, 522, 523, 5, 168, 0, 0, 523, 524, 5, 166, 0, 0, 524, 526, 3, 42, 21, 0, 525, 521, 1, 0, 0, 0, 526, 529, 1, 0, 0, 0, 527, 525, 1, 0, 0, 0, 527, 528, 1, 0, 0, 0, 528, 530, 1, 0, 0, 0, 529, 527, 1, 0, 0, 0, 530, 531, 5, 154, 0, 0, 531, 701, 1, 0, 0, 0, 532, 533, 5, 153, 0, 0, 533, 534, 5, 168, 0, 0, 534, 535, 5, 160, 0, 0, 535, 536, 3, 42, 21, 0, 536, 543, 1, 0, 0, 0, 537, 538, 5, 6, 0, 0, 538, 539, 5, 168, 0, 0, 539, 540, 5, 160, 0, 0, 540, 542, 3, 42, 21, 0, 541, 537, 1, 0, 0, 0, 542, 545, 1, 0, 0, 0, 543, 541, 1, 0, 0, 0, 543, 544, 1, 0, 0, 0, 544, 546, 1, 0, 0, 0, 545, 543, 1, 0, 0, 0, 546, 547, 5, 154, 0, 0, 547, 701, 1, 0, 0, 0, 548, 549, 5, 153, 0, 0, 549, 550, 3, 42, 21, 0, 550, 551, 5, 17, 0, 0, 551, 567, 5, 152, 0, 0, 552, 553, 5, 94, 0, 0, 553, 566, 5, 168, 0, 0, 554, 555, 5, 153, 0, 0, 555, 560, 3, 42, 21, 0, 556, 557, 5, 6, 0, 0, 557, 559, 3, 42, 21, 0, 558, 556, 1, 0, 0, 0, 559, 562, 1, 0, 0, 0, 560, 558, 1, 0, 0, 0, 560, 561, 1, 0, 0, 0, 561, 563, 1, 0, 0, 0, 562, 560, 1, 0, 0, 0, 563, 564, 5, 154, 0, 0, 564, 566, 1, 0, 0, 0, 565, 552, 1, 0, 0, 0, 565, 554, 1, 0, 0, 0, 566, 568, 1, 0, 0, 0, 567, 565, 1, 0, 0, 0, 568, 569, 1, 0, 0, 0, 569, 567, 1, 0, 0, 0, 569, 570, 1, 0, 0, 0, 570, 571, 1, 0, 0, 0, 571, 572, 5, 77, 0, 0, 572, 573, 3, 42, 21, 0, 573, 599, 1, 0, 0, 0, 574, 575, 5, 6, 0, 0, 575, 591, 5, 152, 0, 0, 576, 577, 5, 94, 0, 0, 577, 590, 5, 168, 0, 0, 578, 579, 5, 153, 0, 0, 579, 584, 3, 42, 21, 0, 580, 581, 5, 6, 0, 0, 581, 583, 3, 42, 21, 0, 582, 580, 1, 0, 0, 0, 583, 586, 1, 0, 0, 0, 584, 582, 1, 0, 0, 0, 584, 585, 1, 0, 0, 0, 585, 587, 1, 0, 0, 0, 586, 584, 1, 0, 0, 0, 587, 588, 5, 154, 0, 0, 588, 590, 1, 0, 0, 0, 589, 576, 1, 0, 0, 0, 589, 578, 1, 0, 0, 0, 590, 592, 1, 0, 0, 0, 591, 589, 1, 0, 0, 0, 592, 593, 1, 0, 0, 0, 593, 591, 1, 0, 0, 0, 593, 594, 1, 0, 0, 0, 594, 595, 1, 0, 0, 0, 595, 596, 5, 77, 0, 0, 596, 598, 3, 42, 21, 0, 597, 574, 1, 0, 0, 0, 598, 601, 1, 0, 0, 0, 599, 597, 1, 0, 0, 0, 599, 600, 1, 0, 0, 0, 600, 602, 1, 0, 0, 0, 601, 599, 1, 0, 0, 0, 602, 603, 5, 154, 0, 0, 603, 701, 1, 0, 0, 0, 604, 613, 5, 157, 0, 0, 605, 610, 3, 42, 21, 0, 606, 607, 5, 6, 0, 0, 607, 609, 3, 42, 21, 0, 608, 606, 1, 0, 0, 0, 609, 612, 1, 0, 0, 0, 610, 608, 1, 0, 0, 0, 610, 611, 1, 0, 0, 0, 611, 614, 1, 0, 0, 0, 612, 610, 1, 0, 0, 0, 613, 605, 1, 0, 0, 0, 613, 614, 1, 0, 0, 0, 614, 615, 1, 0, 0, 0, 615, 701, 5, 158, 0, 0, 616, 617, 5, 153, 0, 0, 617, 618, 3, 42, 21, 0, 618, 619, 5, 154, 0, 0, 619, 620, 5, 150, 0, 0, 620, 621, 3, 42, 21, 0, 621, 622, 3, 40, 20, 0, 622, 701, 1, 0, 0, 0, 623, 624, 5, 157, 0, 0, 624, 625, 3, 42, 21, 0, 625, 626, 5, 158, 0, 0, 626, 627, 5, 150, 0, 0, 627, 628, 3, 42, 21, 0, 628, 701, 1, 0, 0, 0, 629, 630, 7, 5, 0, 0, 630, 631, 3, 42, 21, 0, 631, 632, 5, 147, 0, 0, 632, 633, 3, 42, 21, 0, 633, 634, 5, 148, 0, 0, 634, 635, 3, 40, 20, 0, 635, 701, 1, 0, 0, 0, 636, 637, 5, 19, 0, 0, 637, 638, 3, 42, 21, 0, 638, 639, 3, 44, 22, 0, 639, 641, 3, 46, 23, 0, 640, 642, 5, 2, 0, 0, 641, 640, 1, 0, 0, 0, 641, 642, 1, 0, 0, 0, 642, 701, 1, 0, 0, 0, 643, 644, 5, 10, 0, 0, 644, 645, 3, 42, 21, 0, 645, 646, 5, 167, 0, 0, 646, 654, 3, 58, 29, 0, 647, 648, 5, 40, 0, 0, 648, 649, 3, 42, 21, 0, 649, 650, 5, 167, 0, 0, 650, 651, 3, 58, 29, 0, 651, 653, 1, 0, 0, 0, 652, 647, 1, 0, 0, 0, 653, 656, 1, 0, 0, 0, 654, 652, 1, 0, 0, 0, 654, 655, 1, 0, 0, 0, 655, 661, 1, 0, 0, 0, 656, 654, 1, 0, 0, 0, 657, 658, 5, 40, 0, 0, 658, 659, 5, 25, 0, 0, 659, 660, 5, 167, 0, 0, 660, 662, 3, 58, 29, 0, 661, 657, 1, 0, 0, 0, 661, 662, 1, 0, 0, 0, 662, 701, 1, 0, 0, 0, 663, 678, 5, 22, 0, 0, 664, 666, 5, 1, 0, 0, 665, 664, 1, 0, 0, 0, 665, 666, 1, 0, 0, 0, 666, 667, 1, 0, 0, 0, 667, 671, 3, 10, 5, 0, 668, 671, 3, 14, 7, 0, 669, 671, 3, 34, 17, 0, 670, 665, 1, 0, 0, 0, 670, 668, 1, 0, 0, 0, 670, 669, 1, 0, 0, 0, 671, 673, 1, 0, 0, 0, 672, 674, 5, 3, 0, 0, 673, 672, 1, 0, 0, 0, 673, 674, 1, 0, 0, 0, 674, 676, 1, 0, 0, 0, 675, 677, 5, 2, 0, 0, 676, 675, 1, 0, 0, 0, 676, 677, 1, 0, 0, 0, 677, 679, 1, 0, 0, 0, 678, 670, 1, 0, 0, 0, 679, 680, 1, 0, 0, 0, 680, 678, 1, 0, 0, 0, 680, 681, 1, 0, 0, 0, 681, 683, 1, 0, 0, 0, 682, 684, 5, 1, 0, 0, 683, 682, 1, 0, 0, 0, 683, 684, 1, 0, 0, 0, 684, 685, 1, 0, 0, 0, 685, 686, 5, 20, 0, 0, 686, 688, 3, 58, 29, 0, 687, 689, 5, 2, 0, 0, 688, 687, 1, 0, 0, 0, 688, 689, 1, 0, 0, 0, 689, 701, 1, 0, 0, 0, 690, 691, 5, 69, 0, 0, 691, 701, 3, 60, 30, 0, 692, 693, 5, 87, 0, 0, 693, 701, 3, 60, 30, 0, 694, 695, 5, 169, 0, 0, 695, 701, 3, 40, 20, 0, 696, 697, 5, 170, 0, 0, 697, 701, 3, 40, 20, 0, 698, 699, 5, 159, 0, 0, 699, 701, 3, 40, 20, 0, 700, 403, 1, 0, 0, 0, 700, 416, 1, 0, 0, 0, 700, 420, 1, 0, 0, 0, 700, 423, 1, 0, 0, 0, 700, 428, 1, 0, 0, 0, 700, 440, 1, 0, 0, 0, 700, 451, 1, 0, 0, 0, 700, 456, 1, 0, 0, 0, 700, 463, 1, 0, 0, 0, 700, 465, 1, 0, 0, 0, 700, 476, 1, 0, 0, 0, 700, 484, 1, 0, 0, 0, 700, 497, 1, 0, 0, 0, 700, 510, 1, 0, 0, 0, 700, 516, 1, 0, 0, 0, 700, 532, 1, 0, 0, 0, 700, 548, 1, 0, 0, 0, 700, 604, 1, 0, 0, 0, 700, 616, 1, 0, 0, 0, 700, 623, 1, 0, 0, 0, 700, 629, 1, 0, 0, 0, 700, 636, 1, 0, 0, 0, 700, 643, 1, 0, 0, 0, 700, 663, 1, 0, 0, 0, 700, 690, 1, 0, 0, 0, 700, 692, 1, 0, 0, 0, 700, 694, 1, 0, 0, 0, 700, 696, 1, 0, 0, 0, 700, 698, 1, 0, 0, 0, 701, 43, 1, 0, 0, 0, 702, 703, 5, 28, 0, 0, 703, 704, 5, 3, 0, 0, 704, 705, 5, 1, 0, 0, 705, 726, 3, 60, 30, 0, 706, 707, 5, 3, 0, 0, 707, 708, 5, 1, 0, 0, 708, 710, 5, 28, 0, 0, 709, 711, 5, 3, 0, 0, 710, 709, 1, 0, 0, 0, 710, 711, 1, 0, 0, 0, 711, 712, 1, 0, 0, 0, 712, 720, 3, 60, 30, 0, 713, 714, 5, 1, 0, 0, 714, 715, 3, 60, 30, 0, 715, 716, 5, 2, 0, 0, 716, 719, 1, 0, 0, 0, 717, 719, 3, 60, 30, 0, 718, 713, 1, 0, 0, 0, 718, 717, 1, 0, 0, 0, 719, 722, 1, 0, 0, 0, 720, 718, 1, 0, 0, 0, 720, 721, 1, 0, 0, 0, 721, 726, 1, 0, 0, 0, 722, 720, 1, 0, 0, 0, 723, 724, 5, 28, 0, 0, 724, 726, 3, 60, 30, 0, 725, 702, 1, 0, 0, 0, 725, 706, 1, 0, 0, 0, 725, 723, 1, 0, 0, 0, 726, 45, 1, 0, 0, 0, 727, 729, 5, 3, 0, 0, 728, 727, 1, 0, 0, 0, 728, 729, 1, 0, 0, 0, 729, 730, 1, 0, 0, 0, 730, 732, 5, 1, 0, 0, 731, 728, 1, 0, 0, 0, 731, 732, 1, 0, 0, 0, 732, 733, 1, 0, 0, 0, 733, 735, 5, 15, 0, 0, 734, 736, 5, 3, 0, 0, 735, 734, 1, 0, 0, 0, 735, 736, 1, 0, 0, 0, 736, 737, 1, 0, 0, 0, 737, 738, 3, 60, 30, 0, 738, 47, 1, 0, 0, 0, 739, 751, 5, 168, 0, 0, 740, 741, 5, 157, 0, 0, 741, 746, 5, 168, 0, 0, 742, 743, 5, 6, 0, 0, 743, 745, 5, 168, 0, 0, 744, 742, 1, 0, 0, 0, 745, 748, 1, 0, 0, 0, 746, 744, 1, 0, 0, 0, 746, 747, 1, 0, 0, 0, 747, 749, 1, 0, 0, 0, 748, 746, 1, 0, 0, 0, 749, 751, 5, 158, 0, 0, 750, 739, 1, 0, 0, 0, 750, 740, 1, 0, 0, 0, 751, 49, 1, 0, 0, 0, 752, 753, 7, 6, 0, 0, 753, 51, 1, 0, 0, 0, 754, 755, 7, 7, 0, 0, 755, 53, 1, 0, 0, 0, 756, 757, 7, 8, 0, 0, 757, 55, 1, 0, 0, 0, 758, 759, 7, 9, 0, 0, 759, 57, 1, 0, 0, 0, 760, 761, 5, 3, 0, 0, 761, 762, 5, 1, 0, 0, 762, 763, 3, 60, 30, 0, 763, 764, 5, 2, 0, 0, 764, 767, 1, 0, 0, 0, 765, 767, 3, 60, 30, 0, 766, 760, 1, 0, 0, 0, 766, 765, 1, 0, 0, 0, 767, 59, 1, 0, 0, 0, 768, 769, 5, 69, 0, 0, 769, 771, 3, 60, 30, 0, 770, 772, 5, 3, 0, 0, 771, 770, 1, 0, 0, 0, 771, 772, 1, 0, 0, 0, 772, 774, 1, 0, 0, 0, 773, 768, 1, 0, 0, 0, 774, 775, 1, 0, 0, 0, 775, 773, 1, 0, 0, 0, 775, 776, 1, 0, 0, 0, 776, 832, 1, 0, 0, 0, 777, 778, 5, 87, 0, 0, 778, 780, 3, 60, 30, 0, 779, 781, 5, 3, 0, 0, 780, 779, 1, 0, 0, 0, 780, 781, 1, 0, 0, 0, 781, 783, 1, 0, 0, 0, 782, 777, 1, 0, 0, 0, 783, 784, 1, 0, 0, 0, 784, 782, 1, 0, 0, 0, 784, 785, 1, 0, 0, 0, 785, 832, 1, 0, 0, 0, 786, 787, 5, 69, 0, 0, 787, 789, 3, 60, 30, 0, 788, 790, 5, 3, 0, 0, 789, 788, 1, 0, 0, 0, 789, 790, 1, 0, 0, 0, 790, 805, 1, 0, 0, 0, 791, 797, 5, 1, 0, 0, 792, 793, 5, 69, 0, 0, 793, 795, 3, 60, 30, 0, 794, 796, 5, 3, 0, 0, 795, 794, 1, 0, 0, 0, 795, 796, 1, 0, 0, 0, 796, 798, 1, 0, 0, 0, 797, 792, 1, 0, 0, 0, 798, 799, 1, 0, 0, 0, 799, 797, 1, 0, 0, 0, 799, 800, 1, 0, 0, 0, 800, 801, 1, 0, 0, 0, 801, 802, 5, 2, 0, 0, 802, 804, 1, 0, 0, 0, 803, 791, 1, 0, 0, 0, 804, 807, 1, 0, 0, 0, 805, 803, 1, 0, 0, 0, 805, 806, 1, 0, 0, 0, 806, 832, 1, 0, 0, 0, 807, 805, 1, 0, 0, 0, 808, 809, 5, 87, 0, 0, 809, 811, 3, 60, 30, 0, 810, 812, 5, 3, 0, 0, 811, 810, 1, 0, 0, 0, 811, 812, 1, 0, 0, 0, 812, 827, 1, 0, 0, 0, 813, 819, 5, 1, 0, 0, 814, 815, 5, 87, 0, 0, 815, 817, 3, 60, 30, 0, 816, 818, 5, 3, 0, 0, 817, 816, 1, 0, 0, 0, 817, 818, 1, 0, 0, 0, 818, 820, 1, 0, 0, 0, 819, 814, 1, 0, 0, 0, 820, 821, 1, 0, 0, 0, 821, 819, 1, 0, 0, 0, 821, 822, 1, 0, 0, 0, 822, 823, 1, 0, 0, 0, 823, 824, 5, 2, 0, 0, 824, 826, 1, 0, 0, 0, 825, 813, 1, 0, 0, 0, 826, 829, 1, 0, 0, 0, 827, 825, 1, 0, 0, 0, 827, 828, 1, 0, 0, 0, 828, 832, 1, 0, 0, 0, 829, 827, 1, 0, 0, 0, 830, 832, 3, 62, 31, 0, 831, 773, 1, 0, 0, 0, 831, 782, 1, 0, 0, 0, 831, 786, 1, 0, 0, 0, 831, 808, 1, 0, 0, 0, 831, 830, 1, 0, 0, 0, 832, 61, 1, 0, 0, 0, 833, 835, 3, 42, 21, 0, 834, 833, 1, 0, 0, 0, 835, 836, 1, 0, 0, 0, 836, 834, 1, 0, 0, 0, 836, 837, 1, 0, 0, 0, 837, 839, 1, 0, 0, 0, 838, 840, 5, 3, 0, 0, 839, 838, 1, 0, 0, 0, 839, 840, 1, 0, 0, 0, 840, 63, 1, 0, 0, 0, 95, 75, 79, 84, 108, 114, 118, 123, 131, 135, 140, 145, 151, 155, 160, 168, 172, 177, 183, 187, 197, 210, 232, 239, 244, 248, 252, 261, 274, 277, 285, 295, 299, 301, 318, 324, 330, 340, 348, 351, 369, 386, 401, 410, 434, 446, 471, 492, 503, 527, 543, 560, 565, 569, 584, 589, 593, 599, 610, 613, 641, 654, 661, 665, 670, 673, 676, 680, 683, 688, 700, 710, 718, 720, 725, 728, 731, 735, 746, 750, 766, 771, 775, 780, 784, 789, 795, 799, 805, 811, 817, 821, 827, 831, 836, 839]
__SPECULAR_FILE_END__
cat > 'tools/cfa/src/main/java/parser/TLAPlusParser.tokens' <<'__SPECULAR_FILE_END__'
INDENT=1
DEDENT=2
LINE_BREAK=3
AtLeast4Dash=4
AtLeast4Equal=5
COMMA=6
ASSUME=7
ASSUMPTION=8
AXIOM=9
CASE=10
CHOOSE=11
CONSTANT=12
CONSTANTS=13
DOMAIN=14
ELSE=15
ENABLED=16
EXCEPT=17
EXTENDS=18
IF=19
BIGIN=20
INSTANCE=21
LET=22
LOCAL=23
MODULE=24
OTHER=25
SF_=26
SUBSET=27
THEN=28
THEOREM=29
UNCHANGED=30
UNION=31
VARIABLE=32
VARIABLES=33
WF_=34
WITH=35
MINUS=36
TILDE=37
LNOT=38
NEG=39
BRACKETS=40
ANGLE_BRACKETS=41
CARET_CARET=42
BANG_BANG=43
HASH=44
HASH_HASH=45
DOLLAR=46
DOLLAR_DOLLAR=47
PERCENT=48
PERCENT_PERCENT=49
AMPERSAND=50
AMPERSAND_AMPERSAND=51
PAREN_PLUS=52
PAREN_MINUS=53
PAREN_DOT=54
PAREN_SLASH=55
PAREN_BACKSLASH_X=56
STAR=57
STAR_STAR=58
PLUS=59
PLUS_PLUS=60
MINUS_PLUS_ARROW=61
MINUS_MINUS=62
MINUS_BAR=63
DOT_DOT=64
DOT_DOT_DOT=65
SLASH=66
SLASH_SLASH=67
SLASH_EQUAL=68
SLASH_BACKSLASH=69
COLON_COLON_EQUAL=70
COLON_EQUAL=71
COLON_GREATER=72
LESS=73
LESS_COLON=74
LESS_EQUAL=75
LESS_EQUAL_GREATER=76
EQUAL=77
EQUAL_GREATER=78
EQUAL_LESS=79
EQUAL_BAR=80
GREATER=81
GREATER_EQUAL=82
QUESTION=83
QUESTION_QUESTION=84
AT_AT=85
BACKSLASH=86
BACKSLASH_SLASH=87
CARET=88
BAR=89
BAR_MINUS=90
BAR_EQUAL=91
BAR_BAR=92
TILDE_GREATER=93
DOT=94
APPROX=95
ASYMP=96
BIGCIRC=97
BULLET=98
CAP=99
CDOT=100
CIRC=101
CONG=102
CUP=103
DIV=104
DOTEQ=105
EQUIV=106
GEQ=107
GG=108
IN=109
NOTIN=110
INTERSECT=111
LAND=112
LEQ=113
LL=114
LOR=115
O=116
ODOT=117
OMINUS=118
OPLUS=119
OSLASH=120
OTIMES=121
PREC=122
PRECEQ=123
PROPTO=124
SIM=125
SIMEQ=126
SQCAP=127
SQCUP=128
SQSQUBSET=129
SQSQUBSETEQ=130
SQSQUPSET=131
SQSQUPSETEQ=132
STAR_s=133
SUBSET_s=134
SUBSETEQ=135
SUCC=136
SUCCEQ=137
SUPSET_s=138
SUPSETEQ=139
UNION_s=140
UPLUS=141
WR=142
CARET_PLUS=143
CARET_STAR=144
CARET_HASH=145
PRIME=146
LPAREN=147
RPAREN=148
EQUALS=149
UNDERSCORE=150
ASSIGN=151
BANG=152
LBRACKET=153
RBRACKET=154
LBRACE=155
RBRACE=156
DOUBLE_LESS=157
DOUBLE_GREATER=158
AT=159
COLON=160
TIMES=161
FORALL=162
EXISTS=163
AA=164
EE=165
MAPSTO=166
ARROW=167
Identifier=168
Number=169
String=170
NEWLINE=171
WS=172
COMMENT=173
','=6
'ASSUME'=7
'ASSUMPTION'=8
'AXIOM'=9
'CASE'=10
'CHOOSE'=11
'CONSTANT'=12
'CONSTANTS'=13
'DOMAIN'=14
'ELSE'=15
'ENABLED'=16
'EXCEPT'=17
'EXTENDS'=18
'IF'=19
'IN'=20
'INSTANCE'=21
'LET'=22
'LOCAL'=23
'MODULE'=24
'OTHER'=25
'SF_'=26
'SUBSET'=27
'THEN'=28
'THEOREM'=29
'UNCHANGED'=30
'UNION'=31
'VARIABLE'=32
'VARIABLES'=33
'WF_'=34
'WITH'=35
'-'=36
'~'=37
'\\lnot'=38
'\\neg'=39
'[]'=40
'<>'=41
'^^'=42
'!!'=43
'#'=44
'##'=45
'$'=46
'$$'=47
'%'=48
'%%'=49
'&'=50
'&&'=51
'(+)'=52
'(-)'=53
'(.)'=54
'(/)'=55
'(\\X)'=56
'*'=57
'**'=58
'+'=59
'++'=60
'-+->'=61
'--'=62
'-|'=63
'..'=64
'...'=65
'/'=66
'//'=67
'/='=68
'/\\'=69
'::='=70
':='=71
':>'=72
'<'=73
'<:'=74
'<='=75
'<=>'=76
'='=77
'=>'=78
'=<'=79
'=|'=80
'>'=81
'>='=82
'?'=83
'??'=84
'@@'=85
'\\'=86
'\\/'=87
'^'=88
'|'=89
'|-'=90
'|='=91
'||'=92
'~>'=93
'.'=94
'\\approx'=95
'\\asymp'=96
'\\bigcirc'=97
'\\bullet'=98
'\\cap'=99
'\\cdot'=100
'\\circ'=101
'\\cong'=102
'\\cup'=103
'\\div'=104
'\\doteq'=105
'\\equiv'=106
'\\geq'=107
'\\gg'=108
'\\in'=109
'\\notin'=110
'\\intersect'=111
'\\land'=112
'\\leq'=113
'\\ll'=114
'\\lor'=115
'\\o'=116
'\\odot'=117
'\\ominus'=118
'\\oplus'=119
'\\oslash'=120
'\\otimes'=121
'\\prec'=122
'\\preceq'=123
'\\propto'=124
'\\sim'=125
'\\simeq'=126
'\\sqcap'=127
'\\sqcup'=128
'\\sqsubset'=129
'\\sqsubseteq'=130
'\\sqsupset'=131
'\\sqsupseteq'=132
'\\star'=133
'\\subset'=134
'\\subseteq'=135
'\\succ'=136
'\\succeq'=137
'\\supset'=138
'\\supseteq'=139
'\\union'=140
'\\uplus'=141
'\\wr'=142
'^+'=143
'^*'=144
'^#'=145
'\''=146
'('=147
')'=148
'=='=149
'_'=150
'<-'=151
'!'=152
'['=153
']'=154
'{'=155
'}'=156
'<<'=157
'>>'=158
'@'=159
':'=160
'\\times'=161
'\\A'=162
'\\E'=163
'\\AA'=164
'\\EE'=165
'|->'=166
'->'=167
__SPECULAR_FILE_END__
cat > 'tools/cfa/src/main/java/printer/CFGFuncToStr.java' <<'__SPECULAR_FILE_END__'
package printer;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;

import CFG.CFGFuncNode;
import CFG.CFGStmtNode;

public class CFGFuncToStr {

    private CFGFuncNode currentFunc;
    private static final CFGStmtNode EXIT = null; // Special marker for end of action

    public List<String> CFGFuncToStr(CFGFuncNode node) {
        this.currentFunc = node;
        
        List<String> res = new ArrayList<>();
        
        // Print function header: name(args) ==
        String funcname = node.getFuncName();
        List<String> argsname = node.getParameters();
        String funchead = funcname;
        if (!argsname.isEmpty()){
            funchead += "(";
            for (int i = 0; i < argsname.size(); i++) {
                funchead += argsname.get(i);
                if (i < argsname.size() - 1) {
                    funchead += ", ";
                }
            }
            funchead += ")";
        }
        funchead += " ==";
        res.add(funchead);
        
        if (node.isPureExpression() && node.getOriginalExpression() != null) {
            String expr = node.getOriginalExpression();
            String[] lines = expr.split("\n", -1);
            for (String line : lines) {
                res.add("    " + line);
            }
            return res;
        }

        // Call DFS to process function body and add 4-space indentation to each line
        CFGStmtNode root = node.getRoot();
        List<String> bodyLines = DFS(root, EXIT);
        for (String line : bodyLines) {
            res.add("    " + line);
        }
        
        return res;
    }

    /**
     * Core DFS algorithm implementation
     * @param entry Entry node
     * @param exit Exit node (EXIT represents end of action)
     * @return List of code lines
     */
    private List<String> DFS(CFGStmtNode entry, CFGStmtNode exit) {
        List<String> result = new ArrayList<>();

        if (entry == null || entry == exit) {
            return result;
        }


        // Handle different node types
        switch (entry.getType()) {
            case ROOT:
            case SKIP:
                // ROOT and SKIP nodes don't output content, process children directly
                return handleChildren(entry, exit);
                
            case NORMAL:
                return handleNormalStatement(entry, exit);
                
            case LET:
            case EXISTS:
            case FORALL:
                return handleBlockStatement(entry, exit);
                
            case IF_ELSE:
            case CASE:
            case DISJUNCTION:
                return handleBranchStatement(entry, exit);
                
            case CASE_ARM:
                return handleCaseArmStatement(entry, exit);
                
            default:
                // Default: handle as NORMAL
                return handleNormalStatement(entry, exit);
        }
    }

    /**
     * Handle NORMAL statements (base case)
     */
    private List<String> handleNormalStatement(CFGStmtNode node, CFGStmtNode exit) {
        List<String> result = new ArrayList<>();

        // Add current statement content with /\ prefix
        String content = normalizeContent(CFGNodeToStr.CFGStmtNodeToStr(node));
        if (!content.isEmpty()) {
            // Split multi-line content to handle each line separately
            String[] contentLines = content.split("\n", -1);
            for (int i = 0; i < contentLines.length; i++) {
                if (i < contentLines.length - 1 || !contentLines[i].isEmpty()) {
                    result.add(contentLines[i]);
                }
            }
        }

        // Recursively process children
        List<String> childResult = handleChildren(node, exit);
        result.addAll(childResult);

        return result;
    }

    /**
     * Handle block statements (EXISTS/FORALL/LET etc.)
     * Need to add indentation to recursive code blocks
     */
    private List<String> handleBlockStatement(CFGStmtNode node, CFGStmtNode exit) {
        List<String> result = new ArrayList<>();

        // Add block statement header with /\ prefix
        String content = normalizeContent(CFGNodeToStr.CFGStmtNodeToStr(node));
        if (!content.isEmpty()) {
            // Split multi-line content to handle each line separately
            String[] contentLines = content.split("\n", -1);
            for (int i = 0; i < contentLines.length; i++) {
                if (i < contentLines.length - 1 || !contentLines[i].isEmpty()) {
                    result.add(contentLines[i]);
                }
            }
        }

        // Recursively process code block and add indentation
        List<String> blockResult = handleChildren(node, exit);
        for (String line : blockResult) {
            result.add("    " + line);
        }

        return result;
    }

    /**
     * Handle branch statements (IF/CASE/\/)
     * Uniformly add /\ prefix to the first line of all branch statements
     */
    private List<String> handleBranchStatement(CFGStmtNode node, CFGStmtNode exit) {
        List<String> result = new ArrayList<>();
        
        // Get branch content from specific handlers (without /\ prefix)
        List<String> branchResult;
        if (node.getType() == CFGStmtNode.StmtType.IF_ELSE) {
            branchResult = handleIfStatement(node, exit);
        } else if (node.getType() == CFGStmtNode.StmtType.CASE) {
            branchResult = handleCaseStatement(node, exit);
        } else if (node.getType() == CFGStmtNode.StmtType.DISJUNCTION) {
            branchResult = handleGenericBranchStatement(node, exit);
        } else {
            branchResult = handleGenericBranchStatement(node, exit);
        }
        
        // Uniformly add /\ prefix to the first line
        if (!branchResult.isEmpty()) {
            String firstLine = normalizeContent(branchResult.get(0));
            result.add(firstLine);
            // Add remaining lines without modification
            for (int i = 1; i < branchResult.size(); i++) {
                result.add(branchResult.get(i));
            }
        }
        
        return result;
    }

    // Keywords that should not have /\ prefix
    private static final java.util.Set<String> NO_PREFIX_KEYWORDS = new java.util.HashSet<>(
        java.util.Arrays.asList("ELSE", "THEN", "IN")
    );

    private String normalizeContent(String raw) {
        if (raw == null) {
            return "";
        }
        String content = raw.trim();
        if (content.isEmpty()) {
            return "";
        }
        // Check if starts with already-prefixed operators or special keywords
        if (content.startsWith("/\\") ||
            content.startsWith("CASE") || content.startsWith("LET") ||
            content.startsWith("EXISTS") || content.startsWith("FORALL")) {
            return content;
        }
        // Check if starts with keywords that should not have /\ prefix
        for (String keyword : NO_PREFIX_KEYWORDS) {
            if (content.equals(keyword) || content.startsWith(keyword + " ")) {
                return content;
            }
        }
        return "/\\ " + content;
    }
    
    /**
     * Handle CASE statements with proper formatting:
     * CASE exp ->
     *     body
     * [] exp ->
     *     body
     * [] OTHER ->
     *     body
     * Note: /\ prefix will be added by handleBranchStatement for the first CASE line
     */
    private List<String> handleCaseStatement(CFGStmtNode caseNode, CFGStmtNode exit) {
        List<String> result = new ArrayList<>();
        
        // Find convergence point for all case branches
        CFGStmtNode convergencePoint = findConvergencePoint(caseNode, exit);
        
        // CASE root node should have empty content, process children directly
        List<CFGStmtNode> children = caseNode.getChildren();
        for (int i = 0; i < children.size(); i++) {
            CFGStmtNode child = children.get(i);
            List<String> branchResult = DFS(child, convergencePoint);
            if (i == 0) {
                result.add(branchResult.get(0));
            } else{
                result.add("   " + branchResult.get(0));
            }
            for (int j = 1; j < branchResult.size(); j++) {
                result.add("   " + branchResult.get(j));
            }
        }
        
        // Continue from convergence point
        if (convergencePoint != null && convergencePoint != exit) {
            List<String> afterConvergence = DFS(convergencePoint, exit);
            result.addAll(afterConvergence);
        }
        
        return result;
    }

    /**
     * Handle CASE_ARM statements (CASE condition -> or [] condition ->)
     * These should not have /\ prefix as they are branch headers
     */
    private List<String> handleCaseArmStatement(CFGStmtNode node, CFGStmtNode exit) {
        List<String> result = new ArrayList<>();
        
        // Add the case arm content (e.g., "CASE x \in {1, 2} ->" or "[] x \in {3, 4} ->")
        String content = CFGNodeToStr.CFGStmtNodeToStr(node);
        if (!content.isEmpty()) {
            result.add(content);
        }
        
        // Recursively process children (case arm body) with indentation
        List<String> childResult = handleChildren(node, exit);
        for (String line : childResult) {
            result.add("   " + line);
        }
        
        return result;
    }
    
    /**
     * Handle generic branch statements (disjunctions, etc.)
     * Format with \/ for each branch:
     * \/ stmt
     * \/ stmt
     * Note: /\ prefix will be added by handleBranchStatement for the first line
     */
    private List<String> handleGenericBranchStatement(CFGStmtNode node, CFGStmtNode exit) {
        List<String> result = new ArrayList<>();
        
        // Find convergence point
        CFGStmtNode convergencePoint = findConvergencePoint(node, exit);
        
        List<CFGStmtNode> children = node.getChildren();
        if (children.size() > 1) {
            // Handle multiple branches with \/ formatting for each branch
            for (int i = 0; i < children.size(); i++) {
                List<String> branchResult = DFS(children.get(i), convergencePoint);
                
                if (!branchResult.isEmpty()) {
                    String firstLine = branchResult.get(0);
                    result.add("\\/ " + firstLine);
                    
                    // Add remaining lines from this branch with proper indentation
                    for (int j = 1; j < branchResult.size(); j++) {
                        result.add("   " + branchResult.get(j));
                    }
                }
            }
        } else {
            // Single branch, handle normally
            List<String> childResult = handleChildren(node, convergencePoint);
            result.addAll(childResult);
        }

        for (int i = 1; i < result.size(); i++) {
            result.set(i, "   " + result.get(i));
        }
        // Continue from convergence point
        if (convergencePoint != null && convergencePoint != exit) {
            List<String> afterConvergence = DFS(convergencePoint, exit);
            result.addAll(afterConvergence);
        }
        
        return result;
    }

    /**
     * Handle IF-THEN-ELSE statement with proper formatting:
     * IF exp THEN
     *    body
     *    ELSE
     *    body
     * Note: /\ prefix will be added by handleBranchStatement
     */
    private List<String> handleIfStatement(CFGStmtNode ifNode, CFGStmtNode exit) {
        List<String> result = new ArrayList<>();
        
        // Get IF statement content (should be "IF condition THEN") without /\ prefix
        String ifContent = CFGNodeToStr.CFGStmtNodeToStr(ifNode);
        if (!ifContent.isEmpty()) {
            result.add(ifContent);
        }
        
        // Find convergence point
        CFGStmtNode convergencePoint = findConvergencePoint(ifNode, exit);
        
        List<CFGStmtNode> children = ifNode.getChildren();
        if (children.size() >= 2) {
            // First child should be THEN branch
            CFGStmtNode thenNode = children.get(0);
            List<String> thenResult = DFS(thenNode, convergencePoint);
            for (String line : thenResult) {
                result.add("    " + line);  // 4 spaces: THEN body indented relative to IF
            }

            // Second child should be ELSE branch
            CFGStmtNode elseNode = children.get(1);

            // Check if ELSE node already contains "ELSE" keyword
            String elseContent = CFGNodeToStr.CFGStmtNodeToStr(elseNode);
            if (elseContent.equals("ELSE")) {
                // ELSE node is just the keyword, add it and process its children
                result.add("    ELSE");  // 4 spaces: ELSE at same level as THEN body
                List<String> elseResult = handleChildren(elseNode, convergencePoint);
                for (String line : elseResult) {
                    result.add("    " + line);  // 4 spaces: ELSE body indented relative to IF
                }
            } else {
                // ELSE node has content, add ELSE keyword separately
                result.add("    ELSE");  // 4 spaces: ELSE at same level as THEN body
                List<String> elseResult = DFS(elseNode, convergencePoint);
                for (String line : elseResult) {
                    result.add("    " + line);  // 4 spaces: ELSE body indented relative to IF
                }
            }
        }

        if (convergencePoint != null && convergencePoint != exit) {
            List<String> afterConvergence = DFS(convergencePoint, exit);
            result.addAll(afterConvergence);
        }
        
        return result;
    }

    /**
     * Common method to handle children nodes
     */
    private List<String> handleChildren(CFGStmtNode node, CFGStmtNode exit) {
        List<String> result = new ArrayList<>();
        
        List<CFGStmtNode> children = node.getChildren();
        if (children.isEmpty()) {
            return result;
        }
        
        // If only one child, recurse directly
        if (children.size() == 1) {
            return DFS(children.get(0), exit);
        }
        
        // Multiple children need special handling
        // TODO: Implement multi-branch processing logic
        for (CFGStmtNode child : children) {
            List<String> childResult = DFS(child, exit);
            result.addAll(childResult);
        }
        
        return result;
    }

    /**
     * Find convergence point using post-order traversal
     * The convergence point is where all branches of a conditional statement meet again
     */
    private CFGStmtNode findConvergencePoint(CFGStmtNode branchNode, CFGStmtNode exit) {
        List<CFGStmtNode> children = branchNode.getChildren();
        if (children.size() < 2) {
            return exit; // No branching, no convergence needed
        }
        
        // Collect all reachable nodes from each branch
        Set<CFGStmtNode> firstBranchNodes = collectReachableNodes(children.get(0), exit);
        Set<CFGStmtNode> secondBranchNodes = collectReachableNodes(children.get(1), exit);
        
        // Find the first common node that both branches can reach
        // We traverse from the branch node outward to find the nearest convergence
        return findNearestCommonNode(firstBranchNodes, secondBranchNodes, exit);
    }
    
    /**
     * Collect all nodes reachable from a given node using DFS
     */
    private Set<CFGStmtNode> collectReachableNodes(CFGStmtNode start, CFGStmtNode exit) {
        Set<CFGStmtNode> reachable = new HashSet<>();
        Set<CFGStmtNode> visited = new HashSet<>();
        collectReachableNodesHelper(start, exit, reachable, visited);
        return reachable;
    }
    
    /**
     * Helper method for collecting reachable nodes
     */
    private void collectReachableNodesHelper(CFGStmtNode current, CFGStmtNode exit, 
                                           Set<CFGStmtNode> reachable, Set<CFGStmtNode> visited) {
        if (current == null || current == exit || visited.contains(current)) {
            return;
        }
        
        visited.add(current);
        reachable.add(current);
        
        List<CFGStmtNode> children = current.getChildren();
        for (CFGStmtNode child : children) {
            collectReachableNodesHelper(child, exit, reachable, visited);
        }
    }
    
    /**
     * Find the nearest common node that both sets contain
     */
    private CFGStmtNode findNearestCommonNode(Set<CFGStmtNode> firstBranch, 
                                            Set<CFGStmtNode> secondBranch, 
                                            CFGStmtNode exit) {
        // Find intersection of both sets
        Set<CFGStmtNode> commonNodes = new HashSet<>(firstBranch);
        commonNodes.retainAll(secondBranch);
        
        if (commonNodes.isEmpty()) {
            return exit; // No common nodes found, use exit
        }
        
        // For now, return the first common node found
        // In a more sophisticated implementation, we would find the "nearest" one
        // based on graph distance or control flow order
        return commonNodes.iterator().next();
    }
}
__SPECULAR_FILE_END__
cat > 'tools/cfa/src/main/java/printer/CFGGraphToStr.java' <<'__SPECULAR_FILE_END__'
package printer;
import java.util.List;
import java.util.ArrayList;
import java.util.Map;
import java.util.HashMap;
import java.util.Queue;
import java.util.LinkedList;
import java.util.Collections;
import CFG.CFGCALLGraph;
import CFG.CFGFuncNode;
import CFG.CFGCALLEdge;

public class CFGGraphToStr {
    public static String CFGGraphToStr(CFGCALLGraph cfg) {
        String result = "";
        List<CFGFuncNode> funcNodes = sortNodeList(cfg);
        for(CFGFuncNode node: funcNodes) {
            CFGFuncToStr funcToStr = new CFGFuncToStr();
            List<String> res = funcToStr.CFGFuncToStr(node);
            result += String.join("\n", res);
            result += "\n";
        }
        return result;
    }

    private static List<CFGFuncNode> sortNodeList(CFGCALLGraph cfg) {
        List<CFGFuncNode> sortedNodes = new ArrayList<>();
        // Use topological sort to ensure correct call relationship
        Map<CFGFuncNode, Integer> inDegree = new HashMap<>();
        Map<CFGFuncNode, List<CFGFuncNode>> adjList = new HashMap<>();
        
        // Initialize in-degree table and adjacency table
        for (CFGFuncNode node : cfg.getFuncNodes()) {
            inDegree.put(node, 0);
            adjList.put(node, new ArrayList<>());
        }
        
        // Build in-degree table and adjacency table
        for (CFGCALLEdge edge : cfg.getCallEdges()) {
            CFGFuncNode source = edge.getSourceFunc();
            CFGFuncNode target = edge.getTarget();
            adjList.get(source).add(target);
            inDegree.put(target, inDegree.get(target) + 1);
        }
        
        // Use queue for topological sort
        Queue<CFGFuncNode> queue = new LinkedList<>();
        for (CFGFuncNode node : cfg.getFuncNodes()) {
            if (inDegree.get(node) == 0) {
                queue.offer(node);
            }
        }
        
        // Execute topological sort
        while (!queue.isEmpty()) {
            CFGFuncNode current = queue.poll();
            sortedNodes.add(current);
            
            for (CFGFuncNode neighbor : adjList.get(current)) {
                inDegree.put(neighbor, inDegree.get(neighbor) - 1);
                if (inDegree.get(neighbor) == 0) {
                    queue.offer(neighbor);
                }
            }
        }
        
        // If there is a cycle, add the remaining nodes
        for (CFGFuncNode node : cfg.getFuncNodes()) {
            if (!sortedNodes.contains(node)) {
                sortedNodes.add(node);
            }
        }
        // Reverse sortedNodes
        Collections.reverse(sortedNodes);
        return sortedNodes;
    }
}
__SPECULAR_FILE_END__
cat > 'tools/cfa/src/main/java/printer/CFGNodeToStr.java' <<'__SPECULAR_FILE_END__'
package printer;
import CFG.CFGStmtNode;

public class CFGNodeToStr {
    public static String CFGStmtNodeToStr(CFGStmtNode node) {
        if (node == null) return "";
        switch (node.getType()) {
            case NORMAL:
                return NORMALCFGStmtNodeToStr(node);
            case IF_ELSE:
                return IF_ELSECFGStmtNodeToStr(node);
            case CALL:
                return CALLCFGStmtNodeToStr(node);
            case ROOT:
                return ROOTCFGStmtNodeToStr(node);
            case SKIP:
                return SKIPCFGStmtNodeToStr(node);
            case LET: 
                return LETCFGStmtNodeToStr(node);
            case UNCHANGED:
                return UNCHANGEDCFGStmtNodeToStr(node);
            case CASE:
                return CASECFGStmtNodeToStr(node);
            case CASE_ARM:
                return CASE_ARMCFGStmtNodeToStr(node);
            case DISJUNCTION:
                return DISJUNCTIONCFGStmtNodeToStr(node);
            case CHOOSE:
                return CHOOSECFGStmtNodeToStr(node);
            case EXISTS:
                return EXISTSCFGStmtNodeToStr(node);
            case FORALL:
                return FORALLCFGStmtNodeToStr(node);
            default:
                System.err.println("Unsupported statement type: " + node.getType());
                return "";
        }
    }

    private static String NORMALCFGStmtNodeToStr(CFGStmtNode node){
        return applyLabel(node, node.getContent());
    }

    private static String IF_ELSECFGStmtNodeToStr(CFGStmtNode node){
        return applyLabel(node, node.getContent());
    }

    private static String CALLCFGStmtNodeToStr(CFGStmtNode node){
        return applyLabel(node, node.getContent());
    }   

    private static String LETCFGStmtNodeToStr(CFGStmtNode node){
        return applyLabel(node, node.getContent());
    }

    private static String ROOTCFGStmtNodeToStr(CFGStmtNode node){
        return "";
    }

    private static String SKIPCFGStmtNodeToStr(CFGStmtNode node){
        return "";
    }
    
    private static String UNCHANGEDCFGStmtNodeToStr(CFGStmtNode node){
        return applyLabel(node, node.getContent());
    }
    
    private static String CASECFGStmtNodeToStr(CFGStmtNode node){
        return applyLabel(node, node.getContent());
    }
    
    private static String CHOOSECFGStmtNodeToStr(CFGStmtNode node){
        return applyLabel(node, node.getContent());
    }
    
    private static String EXISTSCFGStmtNodeToStr(CFGStmtNode node){
        return applyLabel(node, node.getContent());
    }
    
    private static String FORALLCFGStmtNodeToStr(CFGStmtNode node){
        return applyLabel(node, node.getContent());
    }
    
    private static String CASE_ARMCFGStmtNodeToStr(CFGStmtNode node){
        return applyLabel(node, node.getContent());
    }
    
    private static String DISJUNCTIONCFGStmtNodeToStr(CFGStmtNode node){
        return ""; // DISJUNCTION nodes don't have content, only branches
    }

    private static String applyLabel(CFGStmtNode node, String baseContent) {
        String content = baseContent == null ? "" : baseContent.trim();
        String label = node.getLabel();
        if (label == null || label.isEmpty()) {
            return content;
        }

        String prefix = label + " ==";
        if (content.startsWith(prefix)) {
            return content;
        }

        if (content.isEmpty()) {
            return prefix;
        }

        return prefix + " " + content;
    }
}
__SPECULAR_FILE_END__
cat > 'tools/context_control/compact.py' <<'__SPECULAR_FILE_END__'
#!/usr/bin/env python3
"""Run the selected native compactor with the installed context-tool dependencies."""

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "src"))

from specular.native_compaction import main

if __name__ == "__main__":
    raise SystemExit(main())
__SPECULAR_FILE_END__
cat > 'tools/context_control/mcp_server.py' <<'__SPECULAR_FILE_END__'
#!/usr/bin/env python3
"""Expose the CI context request without taking ownership of the native session."""

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "src"))

from mcp.server.fastmcp import FastMCP

from specular.context_control import (
    CONFIRMATION_DESCRIPTION,
    TOOL_DESCRIPTION,
    request_compaction,
    request_confirmation,
)

server = FastMCP("specular_context")


@server.tool(description=TOOL_DESCRIPTION)
def request_context_compaction(handoff_path: str) -> dict[str, str]:
    return request_compaction(handoff_path)


@server.tool(description=CONFIRMATION_DESCRIPTION)
def request_bug_confirmation() -> dict[str, str]:
    return request_confirmation()


if __name__ == "__main__":
    server.run()
__SPECULAR_FILE_END__
cat > 'tools/context_control/pi-extension.js' <<'__SPECULAR_FILE_END__'
import { execFileSync } from "node:child_process";
import { fileURLToPath } from "node:url";

export default function (pi) {
  // Context-control phases (specular.context_control.CONTEXT_CONTROL_PHASES) get the context tools.
  if (!["incremental", "main"].includes(process.env.SPECULAR_PHASE) || !process.env.SPECULAR_CONTEXT_REQUEST) return;
  pi.registerTool({
    name: "request_bug_confirmation",
    label: "Request bug confirmation",
    description: "After saving current MC findings and code-review Scenarios, request Specular's parallel confirmation. Follow the returned yield instructions; this is not CI completion.",
    parameters: { type: "object", properties: {}, additionalProperties: false },
    async execute() {
      const output = execFileSync(process.env.SPECULAR_CONTEXT_PYTHON, [
        fileURLToPath(new URL("request.py", import.meta.url)), "--confirm",
      ], { encoding: "utf8" });
      return { content: [{ type: "text", text: output }], details: {} };
    },
  });
  pi.registerTool({
    name: "request_context_compaction",
    label: "Request context compaction",
    description: "After saving a Markdown handoff and collecting outstanding tool results, request compaction of this CI conversation. Follow the returned yield instructions; this is not CI completion.",
    parameters: {
      type: "object",
      properties: { handoff_path: { type: "string" } },
      required: ["handoff_path"],
      additionalProperties: false,
    },
    async execute(_id, params) {
      const output = execFileSync(process.env.SPECULAR_CONTEXT_PYTHON, [
        fileURLToPath(new URL("request.py", import.meta.url)), params.handoff_path,
      ], { encoding: "utf8" });
      return { content: [{ type: "text", text: output }], details: {} };
    },
  });
}
__SPECULAR_FILE_END__
cat > 'tools/context_control/request.py' <<'__SPECULAR_FILE_END__'
#!/usr/bin/env python3
"""Pi's tool bridge to the same CI-scoped request handler as MCP."""

import json
import os
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "src"))

from specular.context_control import request_compaction, request_confirmation

if __name__ == "__main__":
    try:
        result = request_confirmation() if sys.argv[1:] == ["--confirm"] else request_compaction(sys.argv[1])
    except ValueError as exc:
        if os.environ.get("SPECULAR_PHASE") != "main":
            raise  # the incremental CI workflow keeps its original failure output
        # Refused without writing a request: report why, as the MCP tool's error does.
        print(json.dumps({"status": "refused", "reason": str(exc)}))
        print(exc, file=sys.stderr)
        raise SystemExit(1) from None
    print(json.dumps(result))
__SPECULAR_FILE_END__
cat > 'tools/context_control/requirements.txt' <<'__SPECULAR_FILE_END__'
mcp>=1.28.1,<2
github-copilot-sdk==1.0.13; python_version >= "3.11"
__SPECULAR_FILE_END__
cat > 'tools/inv_checking_tool/README.md' <<'__SPECULAR_FILE_END__'
# TLC Output Reader

A tool for parsing and analyzing TLC model checker output, designed to help AI agents debug invariant violations efficiently.

## Features

- **Parse TLC Output**: Handles various formats including raw TLC output, simulation logs, and wrapped output with ANSI codes
- **State Navigation**: Access states by index (1-indexed, negative, "first"/"last")
- **Nested Path Query**: Query nested values using dot notation (e.g., `log.s1.entries[0].term`)
- **State Comparison**: Find differences between any two states
- **Variable Tracking**: Track changes to a variable across the entire trace
- **MCP Integration**: Expose functionality as MCP tools for AI agents

## Directory Structure

```
tools/inv_checking_tool/
├── __init__.py                    # Package exports
├── __main__.py                    # CLI entry (python -m)
├── mcp_server.py                  # MCP server entry point
├── README.md
├── src/
│   ├── tlc_output_reader.py       # Main TLCOutputReader class
│   ├── trace_reader.py            # Text-mode TLA+ trace parser
│   ├── cli.py                     # Command-line interface
│   ├── utils/
│   │   ├── preprocessing.py       # File preprocessing
│   │   └── path_parser.py         # Path parsing utilities
│   └── mcp/
│       ├── server.py              # MCP server implementation
│       └── handlers/              # MCP tool handlers
│           ├── summary.py         # get_tlc_summary
│           ├── state.py           # get_tlc_state
│           └── compare.py         # compare_tlc_states
└── tests/
    ├── test_tlc_output_reader.py  # 50 core tests
    └── test_mcp_handlers.py       # 14 MCP handler tests
```

## Installation

No additional dependencies required beyond the standard library and `mcp` package.

## Usage

### Command Line Interface

```bash
# Show summary
python -m tools.inv_checking_tool nohup.out --summary

# Show specific state
python -m tools.inv_checking_tool nohup.out --state 1
python -m tools.inv_checking_tool nohup.out --state last
python -m tools.inv_checking_tool nohup.out --state -1

# Show multiple states
python -m tools.inv_checking_tool nohup.out --states 1:5
python -m tools.inv_checking_tool nohup.out --states="-3:"

# Query nested variable
python -m tools.inv_checking_tool nohup.out --state last --var currentTerm.s1

# Compare states
python -m tools.inv_checking_tool nohup.out --diff -2 -1

# Track variable changes
python -m tools.inv_checking_tool nohup.out --track state.s1

# JSON output
python -m tools.inv_checking_tool nohup.out --summary --json
```

### Python API

```python
from tools.inv_checking_tool import TLCOutputReader

# Auto-detect format (default) — tries JSON first, falls back to text
reader = TLCOutputReader("path/to/nohup.out")

# Force a specific parsing mode
reader = TLCOutputReader("path/to/nohup.out", mode="json")   # JSON only
reader = TLCOutputReader("path/to/nohup.out", mode="text")   # text only

# Get summary
summary = reader.get_summary()
print(f"Violated: {summary.violation_name}")
print(f"Trace length: {summary.trace_length}")

# Get state (1-indexed, supports negative indexing)
first_state = reader.get_state(1)
last_state = reader.get_state(-1)
last_state = reader.get_state("last")

# Query nested value
term = reader.get_variable_at_path(-1, "currentTerm.s1")
entry = reader.get_variable_at_path(1, "log.s1.entries[0].term")

# Compare states
diff = reader.compare_states(-2, -1)
print(diff["changed_variables"])

# Track variable changes
changes = reader.find_variable_changes("currentTerm")

# Search states with predicate
leader_states = reader.search_states(
    lambda s: s.get("state", {}).get("s1") == "Leader"
)
```

### MCP Server

Start the MCP server:

```bash
python tools/inv_checking_tool/mcp_server.py
```

Add to your MCP client configuration (e.g., Claude Desktop):

```json
{
  "mcpServers": {
    "tlc-output-reader": {
      "command": "python3",
      "args": ["/path/to/tools/inv_checking_tool/mcp_server.py"],
      "env": {
        "SPECULAR_ROOT": "/path/to/Specular"
      }
    }
  }
}
```

## MCP Tools

### 1. `get_tlc_summary`

Get a high-level overview of TLC model checking results.

**Input:**
```json
{
  "file_path": "/path/to/nohup.out"
}
```

**Output:**
```json
{
  "success": true,
  "violation_type": "invariant",
  "violation_name": "QuorumLogInv",
  "trace_length": 76,
  "actions": ["MCInit", "MCRestart(s1)", ...],
  "action_frequency": {"MCNextAsync": 49, "MCNextDynamic": 19, ...},
  "statistics": {"states_generated": 148265621, ...},
  "lasso": null,
  "variables": ["currentTerm", "state", "log", ...]
}
```

`violation_type` is `invariant`, `action_property`, `temporal_property`, or `deadlock`. TLC does not name the property when a liveness check fails, so `violation_name` is `null` in that case. For a liveness counterexample, `lasso` describes how the behavior continues after the last printed state:

```json
"lasso": {"kind": "back_to_state", "loop_start": 3, "action": "<Step line 6, col 9 to line 6, col 42 of module Lasso>"}
"lasso": {"kind": "stuttering", "loop_start": 15, "action": null}
```

`back_to_state` means states `loop_start` through the last state repeat forever. `stuttering` means the behavior stays in state `loop_start` forever; if the spec has no fairness for the action that should make progress, this counterexample is expected and says nothing about the implementation.

### 2. `get_tlc_state`

Get state information from a TLC error trace.

**Examples:**

```json
// Get last state
{"file_path": "nohup.out", "index": -1}

// Get last 3 states
{"file_path": "nohup.out", "indices": "-3:"}

// Query nested value
{"file_path": "nohup.out", "index": "last", "path": "currentTerm.s1"}

// Filter to specific variables
{"file_path": "nohup.out", "index": 1, "variables": ["currentTerm", "state"]}
```

### 3. `compare_tlc_states`

Compare states or track variable changes.

**Compare mode:**
```json
{
  "file_path": "nohup.out",
  "index1": -2,
  "index2": -1
}
```

**Track mode:**
```json
{
  "file_path": "nohup.out",
  "track_variable": "currentTerm"
}
```

## Testing

```bash
# Run all tests
python -m pytest tools/inv_checking_tool/tests/ -v

# Run specific test file
python -m pytest tools/inv_checking_tool/tests/test_tlc_output_reader.py -v
python -m pytest tools/inv_checking_tool/tests/test_mcp_handlers.py -v
```

## Supported Input Formats

The tool supports two parsing modes, selected automatically by default:

### JSON mode (preferred)

Used when TLC is run with `-dumptrace json <file>`. The TLC output will contain a
`CounterExample written: <path>` line pointing to a JSON file with `state` and `action`
arrays. This mode is more reliable and preserves richer action metadata (location, parameters).

### Text mode (fallback)

Parses raw TLC text output directly using `TraceReader`. Supports:

1. **Raw TLC output** — starting with `@!`
2. **Wrapped output** — with script headers and ANSI color codes
3. **Simulation logs** — from `tlc -simulate`
4. **Direct trace files** — starting with `--`

### Auto-detection (default)

When `mode="auto"` (the default), the reader checks:
1. If a `CounterExample written:` path is found → JSON mode
2. If `The behavior up to this point is:` marker is found → text mode
3. Otherwise → raises `ValueError`

## Path Syntax

Nested values can be accessed using dot notation with optional array indices:

| Path | Description |
|------|-------------|
| `currentTerm` | Top-level variable |
| `currentTerm.s1` | Nested access |
| `log.s1.entries[0]` | Array index |
| `log.s1.entries[0].term` | Deep nested |

## License

Part of the Specular project.
__SPECULAR_FILE_END__
cat > 'tools/inv_checking_tool/__init__.py' <<'__SPECULAR_FILE_END__'
"""TLC Model Checking Output Analysis Tools.

This package provides tools for parsing and analyzing TLC model checker output,
making it easier for agents and users to debug invariant violations.

Example usage:
    from tools.inv_checking_tool import TLCOutputReader

    reader = TLCOutputReader("path/to/tlc_output.log")
    summary = reader.get_summary()
    print(f"Violated: {summary.violation_name}")
"""

from .src.tlc_output_reader import TLCOutputReader

__all__ = ["TLCOutputReader"]
__SPECULAR_FILE_END__
cat > 'tools/inv_checking_tool/__main__.py' <<'__SPECULAR_FILE_END__'
"""Allow running the inv_checking_tool as a module.

Usage:
    python -m tools.inv_checking_tool <file> [options]
"""

from .src.cli import main

if __name__ == "__main__":
    main()
__SPECULAR_FILE_END__
cat > 'tools/inv_checking_tool/mcp_server.py' <<'__SPECULAR_FILE_END__'
#!/usr/bin/env python3
"""TLC Output Reader MCP Server - Entry point.

This script starts the MCP server that exposes TLC output analysis
capabilities to AI agents via the Model Context Protocol.

Usage:
    python mcp_server.py

    or add to your MCP client config:
    {
      "mcpServers": {
        "tlc-output-reader": {
          "command": "python",
          "args": ["/path/to/tools/inv_checking_tool/mcp_server.py"],
          "env": {}
        }
      }
    }

Available tools:
    1. get_tlc_summary - Get overview of TLC model checking results
    2. get_tlc_state - Get specific states and variable values
    3. compare_tlc_states - Compare states and track variable changes
"""

import asyncio
import os
import sys

# Add package to path
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from src.mcp import TLCOutputReaderMCPServer


async def main():
    """Main entry point."""
    server = TLCOutputReaderMCPServer()

    try:
        await server.run()
    except KeyboardInterrupt:
        print("Server stopped by user", file=sys.stderr)
    except Exception as e:
        print(f"Server error: {e}", file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    asyncio.run(main())
__SPECULAR_FILE_END__
cat > 'tools/inv_checking_tool/src/__init__.py' <<'__SPECULAR_FILE_END__'
"""Source modules for TLC Output Reader."""

from .tlc_output_reader import TLCOutputReader

__all__ = ["TLCOutputReader"]
__SPECULAR_FILE_END__
cat > 'tools/inv_checking_tool/src/cli.py' <<'__SPECULAR_FILE_END__'
#!/usr/bin/env python3
"""Command-line interface for TLC Output Reader.

This CLI provides convenient access to TLC model checking results,
allowing users to inspect invariant violations, view states, and
compare execution traces.

Usage:
    python -m tools.inv_checking_tool <file> [options]

Examples:
    # Show summary
    python cli.py output.log --summary

    # Show specific state
    python cli.py output.log --state 1
    python cli.py output.log --state last
    python cli.py output.log --state -1

    # Show multiple states
    python cli.py output.log --states 1:5
    python cli.py output.log --states -3:
    python cli.py output.log --states 1,5,10

    # Show specific variable
    python cli.py output.log --state 1 --var currentTerm
    python cli.py output.log --state last --var log.s1.entries

    # Compare states
    python cli.py output.log --diff -2 -1

    # Track variable changes
    python cli.py output.log --track currentTerm

    # Show all actions
    python cli.py output.log --actions
"""

import argparse
import json
import sys
from pathlib import Path

# Handle both direct execution and module execution
try:
    from .tlc_output_reader import TLCOutputReader
    from .utils.path_parser import format_value
except ImportError:
    # Direct execution - add parent directories to path
    import os

    current_dir = os.path.dirname(os.path.abspath(__file__))
    parent_dir = os.path.dirname(current_dir)  # inv_checking_tool
    tools_dir = os.path.dirname(parent_dir)  # tools
    sys.path.insert(0, tools_dir)
    from inv_checking_tool.src.tlc_output_reader import TLCOutputReader
    from inv_checking_tool.src.utils.path_parser import format_value


def create_parser() -> argparse.ArgumentParser:
    """Create the argument parser."""
    parser = argparse.ArgumentParser(
        description="TLC Output Reader - Analyze TLC model checking results",
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog="""
Examples:
  # Show summary of the trace
  %(prog)s output.log --summary

  # Show first and last states
  %(prog)s output.log --state 1
  %(prog)s output.log --state last

  # Show a range of states
  %(prog)s output.log --states 1:5
  %(prog)s output.log --states -3:

  # Show specific variable in a state
  %(prog)s output.log --state 10 --var currentTerm
  %(prog)s output.log --state last --var log.s1.entries[0]

  # Compare two states
  %(prog)s output.log --diff -2 -1

  # Track variable changes across trace
  %(prog)s output.log --track state

  # Show action sequence
  %(prog)s output.log --actions
        """,
    )

    parser.add_argument(
        "file",
        type=str,
        help="Path to TLC output file",
    )

    # Main operation modes (mutually exclusive)
    mode_group = parser.add_mutually_exclusive_group()

    mode_group.add_argument(
        "--summary",
        "-s",
        action="store_true",
        help="Show trace summary (violated invariant, trace length, etc.)",
    )

    mode_group.add_argument(
        "--state",
        type=str,
        metavar="INDEX",
        help="Show a specific state (1-indexed, negative for from-end, or 'first'/'last')",
    )

    mode_group.add_argument(
        "--states",
        type=str,
        metavar="RANGE",
        help="Show multiple states (e.g., '1:5', '-3:', '1,5,10')",
    )

    mode_group.add_argument(
        "--diff",
        nargs=2,
        metavar=("STATE1", "STATE2"),
        help="Compare two states and show differences",
    )

    mode_group.add_argument(
        "--track",
        type=str,
        metavar="VARIABLE",
        help="Track changes to a variable across the trace",
    )

    mode_group.add_argument(
        "--actions",
        action="store_true",
        help="Show the sequence of actions in the trace",
    )

    mode_group.add_argument(
        "--variables",
        action="store_true",
        help="List all variables in the trace",
    )

    # Options that modify output
    parser.add_argument(
        "--var",
        "-v",
        type=str,
        metavar="PATH",
        action="append",
        dest="var_paths",
        help="Variable path to show (can be used multiple times). Supports dot notation: 'log.s1.entries[0]'",
    )

    parser.add_argument(
        "--json",
        "-j",
        action="store_true",
        help="Output in JSON format",
    )

    parser.add_argument(
        "--compact",
        "-c",
        action="store_true",
        help="Compact output (less whitespace)",
    )

    parser.add_argument(
        "--max-depth",
        type=int,
        default=4,
        metavar="N",
        help="Maximum depth for nested structure display (default: 4)",
    )

    return parser


def output_json(data, compact: bool = False) -> None:
    """Output data as JSON."""
    indent = None if compact else 2
    print(json.dumps(data, indent=indent, default=str))


def handle_summary(reader: TLCOutputReader, args) -> None:
    """Handle --summary command."""
    if args.json:
        summary = reader.get_summary()
        output_json(
            {
                "violation_type": summary.violation_type,
                "violation_name": summary.violation_name,
                "trace_length": summary.trace_length,
                "actions": summary.actions,
                "statistics": summary.statistics,
                "lasso": summary.lasso,
            },
            args.compact,
        )
    else:
        print(reader.format_summary())


def handle_state(reader: TLCOutputReader, args) -> None:
    """Handle --state command."""
    # Parse the index
    try:
        index = args.state.lower() if args.state.lower() in ("first", "last") else int(args.state)
    except ValueError:
        print(f"Error: Invalid state index: {args.state}", file=sys.stderr)
        sys.exit(1)

    # Determine which variables to show
    variables = args.var_paths if args.var_paths else None

    try:
        if args.var_paths and len(args.var_paths) == 1 and "." in args.var_paths[0]:
            # Single path query - get just that value
            value = reader.get_variable_at_path(index, args.var_paths[0])
            if args.json:
                output_json({"path": args.var_paths[0], "value": value}, args.compact)
            else:
                print(format_value(value, max_depth=args.max_depth))
        else:
            # Get full state or filtered state
            state = reader.get_state(index, variables)
            if args.json:
                output_json(
                    {
                        "index": state.index,
                        "action": state.action,
                        "action_detail": state.action_detail,
                        "variables": state.variables,
                    },
                    args.compact,
                )
            else:
                print(reader.format_state(index, variables, max_depth=args.max_depth))
    except (IndexError, ValueError) as e:
        print(f"Error: {e}", file=sys.stderr)
        sys.exit(1)


def handle_states(reader: TLCOutputReader, args) -> None:
    """Handle --states command."""
    variables = args.var_paths if args.var_paths else None

    try:
        states = reader.get_states(args.states, variables)

        if args.json:
            output_json(
                [
                    {
                        "index": s.index,
                        "action": s.action,
                        "variables": s.variables,
                    }
                    for s in states
                ],
                args.compact,
            )
        else:
            for state in states:
                print(reader.format_state(state.index, variables, max_depth=args.max_depth))
                print()
    except (IndexError, ValueError) as e:
        print(f"Error: {e}", file=sys.stderr)
        sys.exit(1)


def handle_diff(reader: TLCOutputReader, args) -> None:
    """Handle --diff command."""
    try:
        index1 = int(args.diff[0]) if args.diff[0].lstrip("-").isdigit() else args.diff[0]
        index2 = int(args.diff[1]) if args.diff[1].lstrip("-").isdigit() else args.diff[1]
    except ValueError:
        print(f"Error: Invalid state indices: {args.diff}", file=sys.stderr)
        sys.exit(1)

    try:
        diff = reader.compare_states(index1, index2)

        if args.json:
            output_json(diff, args.compact)
        else:
            print(f"Comparing State {diff['state1_index']} -> State {diff['state2_index']}")
            print(f"Actions: {diff['state1_action']} -> {diff['state2_action']}")
            print()

            if not diff["changed_variables"]:
                print("No changes detected.")
            else:
                print(f"Changed variables ({len(diff['changed_variables'])}):")
                for var_name in diff["changed_variables"]:
                    change = diff["changes"][var_name]
                    print(f"\n  {var_name}:")
                    print(f"    Before: {format_value(change['before'], max_depth=2)}")
                    print(f"    After:  {format_value(change['after'], max_depth=2)}")
    except (IndexError, ValueError) as e:
        print(f"Error: {e}", file=sys.stderr)
        sys.exit(1)


def handle_track(reader: TLCOutputReader, args) -> None:
    """Handle --track command."""
    # Check if tracking a path
    if "." in args.track:
        parts = args.track.split(".", 1)
        var_name, path = parts[0], parts[1]
    else:
        var_name, path = args.track, None

    changes = reader.find_variable_changes(var_name, path)

    if args.json:
        output_json(changes, args.compact)
    else:
        print(f"Tracking: {args.track}")
        print(f"Total changes: {len(changes)}")
        print()

        if not changes:
            print("No changes detected.")
        else:
            for i, change in enumerate(changes, 1):
                print(f"Change {i}: State {change['from_state']} -> {change['to_state']} ({change['action']})")
                if not args.compact:
                    print(f"  Before: {format_value(change['before'], max_depth=2)}")
                    print(f"  After:  {format_value(change['after'], max_depth=2)}")
                    print()


def handle_actions(reader: TLCOutputReader, args) -> None:
    """Handle --actions command."""
    actions = reader.get_actions_list()

    if args.json:
        output_json(actions, args.compact)
    else:
        print(f"Action Sequence ({len(actions)} states):")
        print()
        for action_info in actions:
            if args.compact:
                print(f"{action_info['index']:3d}. {action_info['action']}")
            else:
                print(f"State {action_info['index']:3d}: {action_info['action']}")
                if action_info["detail"]:
                    print(f"            {action_info['detail']}")


def handle_variables(reader: TLCOutputReader, args) -> None:
    """Handle --variables command."""
    variables = reader.get_all_variables()

    if args.json:
        output_json(variables, args.compact)
    else:
        print(f"Variables ({len(variables)}):")
        for var in variables:
            print(f"  - {var}")


def main() -> None:
    """Main entry point."""
    parser = create_parser()
    args = parser.parse_args()

    # Validate file exists
    if not Path(args.file).exists():
        print(f"Error: File not found: {args.file}", file=sys.stderr)
        sys.exit(1)

    # Load the TLC output
    try:
        reader = TLCOutputReader(args.file)
    except ValueError as e:
        print(f"Error: Failed to parse TLC output: {e}", file=sys.stderr)
        sys.exit(1)
    except Exception as e:
        print(f"Error: {e}", file=sys.stderr)
        sys.exit(1)

    # Default to summary if no operation specified
    if not any([args.summary, args.state, args.states, args.diff, args.track, args.actions, args.variables]):
        args.summary = True

    # Dispatch to appropriate handler
    if args.summary:
        handle_summary(reader, args)
    elif args.state:
        handle_state(reader, args)
    elif args.states:
        handle_states(reader, args)
    elif args.diff:
        handle_diff(reader, args)
    elif args.track:
        handle_track(reader, args)
    elif args.actions:
        handle_actions(reader, args)
    elif args.variables:
        handle_variables(reader, args)


if __name__ == "__main__":
    main()
__SPECULAR_FILE_END__
cat > 'tools/inv_checking_tool/src/mcp/__init__.py' <<'__SPECULAR_FILE_END__'
"""MCP server for TLC Output Reader."""

from .server import TLCOutputReaderMCPServer

__all__ = ["TLCOutputReaderMCPServer"]
__SPECULAR_FILE_END__
cat > 'tools/inv_checking_tool/src/mcp/handlers/__init__.py' <<'__SPECULAR_FILE_END__'
"""MCP tool handlers."""

from .compare import CompareHandler
from .state import StateHandler
from .summary import SummaryHandler
from .trace_replay import TraceReplayHandler

__all__ = ["SummaryHandler", "StateHandler", "CompareHandler", "TraceReplayHandler"]
__SPECULAR_FILE_END__
cat > 'tools/inv_checking_tool/src/mcp/handlers/base.py' <<'__SPECULAR_FILE_END__'
"""Base handler for MCP tools."""

import json
import logging
import traceback
from abc import ABC, abstractmethod
from typing import Any

logger = logging.getLogger(__name__)


class HandlerError(Exception):
    """Base error for handler operations."""

    def __init__(self, message: str, details: dict[str, Any] = None):
        super().__init__(message)
        self.details = details or {}


class ValidationError(HandlerError):
    """Error during argument validation."""

    pass


class ExecutionError(HandlerError):
    """Error during tool execution."""

    pass


class BaseHandler(ABC):
    """Base class for all tool handlers.

    Subclasses must implement:
    - tool_name: Property returning the tool name
    - execute: Method that implements the tool logic
    """

    @property
    @abstractmethod
    def tool_name(self) -> str:
        """Tool name."""
        pass

    @abstractmethod
    async def execute(self, arguments: dict[str, Any]) -> dict[str, Any]:
        """Execute the tool logic.

        Args:
            arguments: Validated arguments

        Returns:
            Tool execution result as a dict.

        Raises:
            ExecutionError: If execution fails
        """
        pass

    def _format_error(self, error_type: str, error_message: str, details: dict[str, Any] = None) -> str:
        """Format an error response as JSON."""
        response = {
            "success": False,
            "error": {
                "type": error_type,
                "message": error_message,
                "tool": self.tool_name,
            },
        }
        if details:
            response["error"]["details"] = details
        return json.dumps(response, indent=2)

    async def handle(self, arguments: dict[str, Any]) -> str:
        """Handle tool call with error handling.

        Args:
            arguments: Raw arguments from MCP

        Returns:
            JSON string of the result
        """
        try:
            logger.info(f"[{self.tool_name}] Executing with args: {list(arguments.keys())}")
            result = await self.execute(arguments)
            result["success"] = True
            logger.info(f"[{self.tool_name}] Success")
            return json.dumps(result, indent=2, default=str)

        except ValidationError as e:
            logger.error(f"[{self.tool_name}] Validation error: {e}")
            return self._format_error("ValidationError", str(e), e.details)

        except ExecutionError as e:
            logger.error(f"[{self.tool_name}] Execution error: {e}")
            return self._format_error("ExecutionError", str(e), e.details)

        except FileNotFoundError as e:
            logger.error(f"[{self.tool_name}] File not found: {e}")
            return self._format_error("FileNotFoundError", str(e))

        except Exception as e:
            logger.error(f"[{self.tool_name}] Unexpected error: {e}")
            logger.error(traceback.format_exc())
            return self._format_error("UnexpectedError", str(e), {"traceback": traceback.format_exc()})
__SPECULAR_FILE_END__
cat > 'tools/inv_checking_tool/src/mcp/handlers/compare.py' <<'__SPECULAR_FILE_END__'
"""Handler for compare_tlc_states tool."""

from typing import Any

from ...tlc_output_reader import TLCOutputReader
from .base import BaseHandler, ExecutionError, ValidationError


class CompareHandler(BaseHandler):
    """Handler for compare_tlc_states tool.

    This tool compares states and tracks variable changes. It supports:
    - Comparing two states to find differences
    - Tracking changes to a specific variable across the trace
    """

    @property
    def tool_name(self) -> str:
        return "compare_tlc_states"

    async def execute(self, arguments: dict[str, Any]) -> dict[str, Any]:
        """Execute the compare_tlc_states tool.

        Args:
            arguments: Must contain:
                - file_path: Path to TLC output file

            For comparison mode (compare two states):
                - index1: First state index
                - index2: Second state index

            For tracking mode (track variable changes):
                - track_variable: Variable name to track
                - track_path: (optional) Sub-path within the variable

        Returns:
            For comparison mode:
                - state1_index, state2_index: State numbers
                - state1_action, state2_action: Action names
                - changed_variables: List of variable names that changed
                - changes: Dict mapping variable name to {before, after}

            For tracking mode:
                - variable: Variable being tracked
                - total_changes: Number of changes found
                - changes: List of {from_state, to_state, action, before, after}
        """
        # Validate required arguments
        file_path = arguments.get("file_path")
        if not file_path:
            raise ValidationError("Missing required argument: file_path")

        index1 = arguments.get("index1")
        index2 = arguments.get("index2")
        track_variable = arguments.get("track_variable")

        # Determine mode
        if track_variable:
            return await self._track_variable(arguments)
        elif index1 is not None and index2 is not None:
            return await self._compare_states(arguments)
        else:
            raise ValidationError(
                "Must provide either:\n"
                "  - 'index1' and 'index2' to compare two states\n"
                "  - 'track_variable' to track variable changes"
            )

    async def _compare_states(self, arguments: dict[str, Any]) -> dict[str, Any]:
        """Compare two states."""
        file_path = arguments["file_path"]
        index1 = arguments["index1"]
        index2 = arguments["index2"]

        try:
            reader = TLCOutputReader(file_path)
            diff = reader.compare_states(index1, index2)

            return {
                "mode": "compare",
                "state1_index": diff["state1_index"],
                "state2_index": diff["state2_index"],
                "state1_action": diff["state1_action"],
                "state2_action": diff["state2_action"],
                "changed_variables": diff["changed_variables"],
                "num_changes": len(diff["changed_variables"]),
                "changes": diff["changes"],
            }

        except FileNotFoundError:
            raise
        except (IndexError, ValueError) as e:
            raise ExecutionError(f"Invalid index: {e}") from e
        except Exception as e:
            raise ExecutionError(f"Error comparing states: {e}") from e

    async def _track_variable(self, arguments: dict[str, Any]) -> dict[str, Any]:
        """Track changes to a variable."""
        file_path = arguments["file_path"]
        variable = arguments["track_variable"]
        path = arguments.get("track_path")

        try:
            reader = TLCOutputReader(file_path)
            changes = reader.find_variable_changes(variable, path)

            full_path = f"{variable}.{path}" if path else variable

            return {
                "mode": "track",
                "variable": full_path,
                "total_changes": len(changes),
                "changes": changes,
            }

        except FileNotFoundError:
            raise
        except Exception as e:
            raise ExecutionError(f"Error tracking variable: {e}") from e
__SPECULAR_FILE_END__
cat > 'tools/inv_checking_tool/src/mcp/handlers/state.py' <<'__SPECULAR_FILE_END__'
"""Handler for get_tlc_state tool."""

from typing import Any

from ...tlc_output_reader import TLCOutputReader
from ...utils.path_parser import PathAccessError
from .base import BaseHandler, ExecutionError, ValidationError


class StateHandler(BaseHandler):
    """Handler for get_tlc_state tool.

    This tool retrieves state information from a TLC trace. It supports:
    - Getting a single state by index
    - Getting multiple states by range
    - Filtering to specific variables
    - Querying nested values via path syntax
    """

    @property
    def tool_name(self) -> str:
        return "get_tlc_state"

    async def execute(self, arguments: dict[str, Any]) -> dict[str, Any]:
        """Execute the get_tlc_state tool.

        Args:
            arguments: Must contain:
                - file_path: Path to TLC output file
                - index: State index (1-indexed, negative, "first", "last")
                    OR
                - indices: Range string ("1:5", "-3:", "1,5,10") or list [1, 5, 10]

            Optional:
                - variables: List of variable names to include
                - path: Dot-separated path to query nested value (e.g., "log.s1.entries[0]")

        Returns:
            If querying single state:
                - index: State number
                - action: Action name
                - variables: State variables (filtered if specified)

            If querying path:
                - index: State number
                - path: The queried path
                - value: Value at the path

            If querying multiple states:
                - states: List of state objects
        """
        # Validate required arguments
        file_path = arguments.get("file_path")
        if not file_path:
            raise ValidationError("Missing required argument: file_path")

        index = arguments.get("index")
        indices = arguments.get("indices")
        variables = arguments.get("variables")
        path = arguments.get("path")

        if index is None and indices is None:
            raise ValidationError("Must provide either 'index' (single state) or 'indices' (multiple states)")

        try:
            reader = TLCOutputReader(file_path)

            # Case 1: Query path on a single state
            if path and index is not None:
                return self._query_path(reader, index, path)

            # Case 2: Get single state
            if index is not None:
                return self._get_single_state(reader, index, variables)

            # Case 3: Get multiple states
            return self._get_multiple_states(reader, indices, variables)

        except FileNotFoundError:
            raise
        except PathAccessError as e:
            raise ExecutionError(f"Path access error: {e}") from e
        except (IndexError, ValueError) as e:
            raise ExecutionError(f"Invalid index: {e}") from e
        except Exception as e:
            raise ExecutionError(f"Error reading state: {e}") from e

    def _query_path(self, reader: TLCOutputReader, index: int | str, path: str) -> dict[str, Any]:
        """Query a nested value at a path."""
        value = reader.get_variable_at_path(index, path)
        state = reader.get_state(index)

        return {
            "index": state.index,
            "action": state.action,
            "path": path,
            "value": value,
        }

    def _get_single_state(
        self, reader: TLCOutputReader, index: int | str, variables: list[str] | None
    ) -> dict[str, Any]:
        """Get a single state."""
        state = reader.get_state(index, variables)

        return {
            "index": state.index,
            "action": state.action,
            "action_detail": state.action_detail,
            "variables": state.variables,
        }

    def _get_multiple_states(
        self, reader: TLCOutputReader, indices: str | list, variables: list[str] | None
    ) -> dict[str, Any]:
        """Get multiple states."""
        states = reader.get_states(indices, variables)

        return {
            "count": len(states),
            "states": [
                {
                    "index": s.index,
                    "action": s.action,
                    "variables": s.variables,
                }
                for s in states
            ],
        }
__SPECULAR_FILE_END__
cat > 'tools/inv_checking_tool/src/mcp/handlers/summary.py' <<'__SPECULAR_FILE_END__'
"""Handler for get_tlc_summary tool."""

from typing import Any

from ...tlc_output_reader import TLCOutputReader
from .base import BaseHandler, ExecutionError, ValidationError


class SummaryHandler(BaseHandler):
    """Handler for get_tlc_summary tool.

    This tool provides a high-level overview of TLC model checking results,
    including the violated invariant, trace length, action sequence, and
    execution statistics.
    """

    @property
    def tool_name(self) -> str:
        return "get_tlc_summary"

    async def execute(self, arguments: dict[str, Any]) -> dict[str, Any]:
        """Execute the get_tlc_summary tool.

        Args:
            arguments: Must contain:
                - file_path: Path to TLC output file

        Returns:
            Summary information including:
            - violation_type: "invariant", "action_property", "temporal_property", or "deadlock"
            - violation_name: Violated name; None when TLC does not report one
            - trace_length: Number of states in the trace
            - actions: List of action names in order
            - action_frequency: Count of each action type
            - statistics: TLC execution statistics
            - lasso: For a liveness counterexample, how the behavior loops
        """
        # Validate required arguments
        file_path = arguments.get("file_path")
        if not file_path:
            raise ValidationError("Missing required argument: file_path")

        try:
            reader = TLCOutputReader(file_path)
            summary = reader.get_summary()

            # Calculate action frequency
            action_freq = {}
            for action in summary.actions:
                action_freq[action] = action_freq.get(action, 0) + 1

            return {
                "violation_type": summary.violation_type,
                "violation_name": summary.violation_name,
                "trace_length": summary.trace_length,
                "actions": summary.actions,
                "action_frequency": action_freq,
                "statistics": summary.statistics,
                "lasso": summary.lasso,
                "variables": reader.get_all_variables(),
            }

        except FileNotFoundError:
            raise
        except ValueError as e:
            raise ExecutionError(f"Failed to parse TLC output: {e}") from e
        except Exception as e:
            raise ExecutionError(f"Error reading TLC output: {e}") from e
__SPECULAR_FILE_END__
cat > 'tools/inv_checking_tool/src/mcp/handlers/trace_replay.py' <<'__SPECULAR_FILE_END__'
"""Handler for run_trace_replay tool."""

import os
from typing import Any

from ...trace_replay_tool import TraceFormat, TraceReplayer
from .base import BaseHandler, ExecutionError, ValidationError


class TraceReplayHandler(BaseHandler):
    """Handler for run_trace_replay tool.

    Replays a TLC trace using -loadTrace + -dumpTrace json.
    When ALIAS is defined in the config, the output will contain
    ALIAS-defined expressions instead of raw state variables.
    """

    @property
    def tool_name(self) -> str:
        return "run_trace_replay"

    async def execute(self, arguments: dict[str, Any]) -> dict[str, Any]:
        """Execute trace replay.

        Args:
            arguments: Must contain:
                - spec_file: TLA+ spec file name
                - trace_file: Input trace file path
                - work_dir: Working directory
              Optional:
                - config_file: Config file (can contain ALIAS)
                - output_file: Output JSON path (auto-generated if omitted)
                - trace_format: "json" (default) or "tlc"
                - tla_jar: Path to tla2tools.jar
                - community_jar: Path to CommunityModules-deps.jar
                - timeout: Timeout in seconds (default 300)
        """
        # Validate required arguments
        spec_file = arguments.get("spec_file")
        if not spec_file:
            raise ValidationError("Missing required argument: spec_file")

        trace_file = arguments.get("trace_file")
        if not trace_file:
            raise ValidationError("Missing required argument: trace_file")

        work_dir = arguments.get("work_dir")
        if not work_dir:
            raise ValidationError("Missing required argument: work_dir")

        # Optional arguments
        config_file = arguments.get("config_file")
        timeout = arguments.get("timeout", 300)
        tla_jar = arguments.get("tla_jar")
        community_jar = arguments.get("community_jar")

        # Determine trace format
        fmt_str = arguments.get("trace_format", "json")
        try:
            trace_format = TraceFormat(fmt_str)
        except ValueError as e:
            raise ValidationError(f"Invalid trace_format: {fmt_str}. Must be 'json' or 'tlc'.") from e

        # Determine output file path
        output_file = arguments.get("output_file")
        if not output_file:
            base = os.path.splitext(os.path.basename(spec_file))[0]
            output_file = os.path.join(work_dir, f"{base}_replay.json")

        try:
            replayer = TraceReplayer(tla_jar=tla_jar, community_jar=community_jar)
            tlc_output_path, json_output_path = await replayer.replay(
                spec_file=spec_file,
                trace_file=trace_file,
                work_dir=work_dir,
                output_file=output_file,
                config_file=config_file,
                trace_format=trace_format,
                timeout=timeout,
            )

            return {
                "output_file": tlc_output_path,
                "json_output_file": json_output_path,
                "message": (
                    f"Trace replay complete. "
                    f"Use get_tlc_summary/get_tlc_state/compare_tlc_states "
                    f'with file_path="{tlc_output_path}" to analyze the result.'
                ),
            }

        except RuntimeError as e:
            raise ExecutionError(str(e)) from e
        except Exception as e:
            raise ExecutionError(f"Trace replay failed: {e}") from e
__SPECULAR_FILE_END__
cat > 'tools/inv_checking_tool/src/mcp/server.py' <<'__SPECULAR_FILE_END__'
"""TLC Output Reader MCP Server."""

import logging
import sys

from mcp import types
from mcp.server import Server
from mcp.server.stdio import stdio_server

from .handlers import CompareHandler, StateHandler, SummaryHandler, TraceReplayHandler

# Setup logging
logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s - %(name)s - %(levelname)s - %(message)s",
    stream=sys.stderr,
)
logger = logging.getLogger(__name__)


class TLCOutputReaderMCPServer:
    """MCP Server for TLC Output Reader.

    This server exposes 4 tools for analyzing TLC model checking output:
    1. get_tlc_summary - Get high-level overview of the trace
    2. get_tlc_state - Get specific states and variable values
    3. compare_tlc_states - Compare states and track variable changes
    4. run_trace_replay - Replay a trace with optional ALIAS to observe details
    """

    def __init__(self):
        """Initialize the MCP server."""
        self.server = Server("tlc-output-reader")
        self.handlers = {}
        self._register_tools()

    def _register_tools(self):
        """Register all MCP tools."""
        # Initialize handlers
        self.handlers = {
            "get_tlc_summary": SummaryHandler(),
            "get_tlc_state": StateHandler(),
            "compare_tlc_states": CompareHandler(),
            "run_trace_replay": TraceReplayHandler(),
        }

        # Register list_tools handler
        @self.server.list_tools()
        async def list_tools() -> list[types.Tool]:
            """List available tools."""
            return [
                types.Tool(
                    name="get_tlc_summary",
                    description=(
                        "Get a summary of TLC model checking results. "
                        "Use this FIRST to understand what was violated and "
                        "get an overview of the error trace.\n\n"
                        "Returns:\n"
                        "- violation_type: invariant, action_property, temporal_property, or deadlock\n"
                        "- violation_name: The violated name (null when TLC does not report one, "
                        "e.g. for liveness violations)\n"
                        "- trace_length: Number of states in the error trace\n"
                        "- actions: Sequence of actions leading to the violation\n"
                        "- action_frequency: Count of each action type\n"
                        "- statistics: TLC execution statistics\n"
                        "- lasso: For a liveness counterexample, how the behavior loops: "
                        "kind (back_to_state or stuttering), loop_start (1-indexed state), "
                        "and the closing action\n"
                        "- variables: List of all state variables"
                    ),
                    inputSchema={
                        "type": "object",
                        "properties": {
                            "file_path": {
                                "type": "string",
                                "description": "Path to TLC output file (e.g., 'nohup.out' or simulation log)",
                            }
                        },
                        "required": ["file_path"],
                    },
                ),
                types.Tool(
                    name="get_tlc_state",
                    description=(
                        "Get state information from a TLC error trace. "
                        "Use this to inspect specific states and variable values.\n\n"
                        "Supports:\n"
                        "- Single state: index=1, index=-1 (last), index='last'\n"
                        "- Multiple states: indices='1:5', indices='-3:', indices=[1,5,10]\n"
                        "- Variable filtering: variables=['currentTerm', 'state']\n"
                        "- Nested path query: path='log.s1.entries[0].term'\n\n"
                        "Examples:\n"
                        "- Get last state: {index: -1}\n"
                        "- Get last 3 states: {indices: '-3:'}\n"
                        "- Get specific value: {index: 'last', path: 'currentTerm.s1'}"
                    ),
                    inputSchema={
                        "type": "object",
                        "properties": {
                            "file_path": {"type": "string", "description": "Path to TLC output file"},
                            "index": {
                                "type": ["integer", "string"],
                                "description": "State index: positive (1-indexed), negative (-1=last), or 'first'/'last'",
                            },
                            "indices": {
                                "type": ["string", "array"],
                                "description": "Multiple states: range '1:5', '-3:', or list [1,5,10]",
                            },
                            "variables": {
                                "type": "array",
                                "items": {"type": "string"},
                                "description": "Filter to these variables only",
                            },
                            "path": {
                                "type": "string",
                                "description": "Dot-separated path for nested access: 'log.s1.entries[0]'",
                            },
                        },
                        "required": ["file_path"],
                    },
                ),
                types.Tool(
                    name="compare_tlc_states",
                    description=(
                        "Compare states or track variable changes in a TLC trace. "
                        "Use this to understand what changed between states.\n\n"
                        "Two modes:\n\n"
                        "1. Compare mode - Find differences between two states:\n"
                        "   {index1: -2, index2: -1} compares last two states\n"
                        "   Returns: changed_variables, before/after values\n\n"
                        "2. Track mode - Find all changes to a variable:\n"
                        "   {track_variable: 'currentTerm'}\n"
                        "   {track_variable: 'state', track_path: 's1'}\n"
                        "   Returns: list of all state transitions where variable changed"
                    ),
                    inputSchema={
                        "type": "object",
                        "properties": {
                            "file_path": {"type": "string", "description": "Path to TLC output file"},
                            "index1": {
                                "type": ["integer", "string"],
                                "description": "First state index (for compare mode)",
                            },
                            "index2": {
                                "type": ["integer", "string"],
                                "description": "Second state index (for compare mode)",
                            },
                            "track_variable": {
                                "type": "string",
                                "description": "Variable name to track (for track mode)",
                            },
                            "track_path": {
                                "type": "string",
                                "description": "Sub-path within variable: 's1' for 'state.s1'",
                            },
                        },
                        "required": ["file_path"],
                    },
                ),
                types.Tool(
                    name="run_trace_replay",
                    description=(
                        "Replay a TLC trace using -loadTrace + -dumpTrace json. "
                        "Returns a JSON file that can be analyzed with "
                        "get_tlc_summary/get_tlc_state/compare_tlc_states.\n\n"
                        "Use this when you need to observe additional details from an "
                        "existing trace. Define an ALIAS operator in the spec to "
                        "filter variables, evaluate expressions, or rename variables "
                        "during replay. Reference the ALIAS in the config file.\n\n"
                        "Example workflow:\n"
                        "1. Define ALIAS in spec: MyAlias == [x |-> x, sum |-> x + y]\n"
                        "2. Add to config: ALIAS\\nMyAlias\n"
                        "3. Call run_trace_replay with that config\n"
                        "4. Use get_tlc_summary on the output to analyze results"
                    ),
                    inputSchema={
                        "type": "object",
                        "properties": {
                            "spec_file": {"type": "string", "description": "TLA+ spec file name (e.g., 'Spec.tla')"},
                            "trace_file": {
                                "type": "string",
                                "description": "Input trace file path (relative to work_dir or absolute)",
                            },
                            "work_dir": {"type": "string", "description": "Working directory containing the spec"},
                            "config_file": {
                                "type": "string",
                                "description": "Config file name (can contain ALIAS definition)",
                            },
                            "output_file": {
                                "type": "string",
                                "description": "Output JSON file path (auto-generated if omitted)",
                            },
                            "trace_format": {
                                "type": "string",
                                "description": "Input trace format: 'json' (default) or 'tlc'",
                                "enum": ["json", "tlc"],
                            },
                            "tla_jar": {"type": "string", "description": "Path to tla2tools.jar (optional)"},
                            "community_jar": {
                                "type": "string",
                                "description": "Path to CommunityModules-deps.jar (optional)",
                            },
                            "timeout": {"type": "integer", "description": "Timeout in seconds (default: 300)"},
                        },
                        "required": ["spec_file", "trace_file", "work_dir"],
                    },
                ),
            ]

        # Register call_tool handler
        @self.server.call_tool()
        async def call_tool(name: str, arguments: dict) -> list[types.TextContent]:
            """Handle tool calls."""
            logger.info(f"Tool called: {name}")

            if name not in self.handlers:
                error_msg = f"Unknown tool: {name}"
                logger.error(error_msg)
                return [types.TextContent(type="text", text=f'{{"success": false, "error": "{error_msg}"}}')]

            handler = self.handlers[name]
            result = await handler.handle(arguments)

            return [types.TextContent(type="text", text=result)]

    async def run(self):
        """Run the MCP server using stdio transport."""
        logger.info("Starting TLC Output Reader MCP Server...")
        logger.info(f"Registered {len(self.handlers)} tools")

        async with stdio_server() as (read_stream, write_stream):
            await self.server.run(read_stream, write_stream, self.server.create_initialization_options())
__SPECULAR_FILE_END__
cat > 'tools/inv_checking_tool/src/tlc_output_reader.py' <<'__SPECULAR_FILE_END__'
"""TLC Output Reader - Agent-friendly interface for TLC model checking results.

This module provides the TLCOutputReader class, which offers a convenient
interface for reading and analyzing TLC model checker output, particularly
for debugging invariant violations.

Example usage:
    reader = TLCOutputReader("path/to/tlc_output.log")

    # Get summary
    summary = reader.get_summary()
    print(f"Violated: {summary['violation_name']}")
    print(f"Trace length: {summary['trace_length']}")

    # Get specific states
    first_state = reader.get_state(1)      # First state (1-indexed)
    last_state = reader.get_state(-1)      # Last state
    last_state = reader.get_state("last")  # Also last state

    # Get variable at path
    term = reader.get_variable_at_path(1, "currentTerm.s1")

    # Compare states
    diff = reader.compare_states(-2, -1)  # Compare last two states
"""

import io
import json
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any

from .trace_reader import TraceReader
from .utils.path_parser import PathAccessError, format_value, get_value_at_path
from .utils.preprocessing import (
    ERROR_BEHAVIOR_MARKERS,
    convert_to_trace_format,
    extract_counterexample_path,
    extract_lasso_info,
    extract_statistics,
    extract_violation_info,
    has_error_trace,
    strip_ansi_codes,
)

# TLC's JSON trace marks a stuttering step with an action from this pseudo-module.
_BUILTIN_ACTION_MODULE = "--TLA+ BUILTINS--"


@dataclass
class StateInfo:
    """Information about a single state in the trace."""

    index: int  # 1-indexed state number
    action: str | None  # Action name (e.g., "MCInit", "HandleRequestVoteRequest")
    action_detail: str | None  # Full action string with location
    variables: dict[str, Any]  # State variables


@dataclass
class TraceSummary:
    """Summary information about the TLC trace."""

    violation_type: str | None  # "invariant", "action_property", "temporal_property", or "deadlock"
    violation_name: str | None  # Violated name; None when TLC does not report one
    trace_length: int  # Number of states in the trace
    actions: list[str]  # List of action names
    statistics: dict[str, Any] = field(default_factory=dict)  # TLC statistics
    lasso: dict[str, Any] | None = None  # Loop of a liveness counterexample (kind, loop_start, action)


class TLCOutputReader:
    """Agent-friendly interface for reading TLC model checking output.

    This class provides methods to:
    - Get summary information about invariant violations
    - Access individual states by index (supports negative indexing)
    - Access nested variables using path syntax
    - Compare states to find differences
    - Search for states where specific variables change

    Attributes:
        file_path: Path to the TLC output file.
        states: List of parsed states.
        metadata: Metadata extracted from the output (violation info, stats).
    """

    def __init__(self, file_path: str, save_action_name: bool = True, mode: str = "auto"):
        """Initialize the reader with a TLC output file.

        Args:
            file_path: Path to the TLC output file.
            save_action_name: Whether to extract action names from states.
            mode: Parsing mode. One of:
                - "auto": Auto-detect format. Tries JSON first, falls back to text.
                - "json": Force JSON mode (requires -dumptrace json output).
                - "text": Force text mode (parses raw TLC output directly).

        Raises:
            FileNotFoundError: If the file does not exist.
            ValueError: If the file does not contain a valid TLC trace.
        """
        if mode not in ("auto", "json", "text"):
            raise ValueError(f"Invalid mode: {mode!r}. Must be 'auto', 'json', or 'text'.")

        self.file_path = file_path
        self.mode = mode
        self._states: list[dict[str, Any]] = []
        self._metadata: dict[str, Any] = {}
        self._action_details: list[str] = []

        self._load_and_parse(save_action_name)

    def _load_and_parse(self, save_action_name: bool) -> None:
        """Load and parse the TLC output file.

        Auto-detection logic:
        1. If a counterexample JSON path is found in the output, use JSON mode.
        2. Otherwise, if the error behavior marker is present, use text mode.
        3. Otherwise, raise ValueError.

        Args:
            save_action_name: Whether to save action names.
        """
        content = Path(self.file_path).read_text(encoding="utf-8", errors="replace")
        content = strip_ansi_codes(content)

        violation_type, violation_name = extract_violation_info(content)
        self._metadata = {"statistics": extract_statistics(content)}
        if violation_type:
            self._metadata["violation_type"] = violation_type
            self._metadata["violation_name"] = violation_name

        counterexample_path = extract_counterexample_path(content)
        text_trace = has_error_trace(content)

        # Determine effective mode
        if self.mode == "json":
            effective_mode = "json"
        elif self.mode == "text":
            effective_mode = "text"
        else:  # auto
            if counterexample_path:
                effective_mode = "json"
            elif text_trace:
                effective_mode = "text"
            else:
                raise ValueError(
                    "Could not auto-detect trace format. "
                    "No JSON counterexample path or text error trace found in TLC output."
                )

        self._metadata["parse_mode"] = effective_mode

        if effective_mode == "json":
            self._load_json(counterexample_path, save_action_name)
        else:
            self._load_text(content, save_action_name)

    def _load_json(self, counterexample_path: str | None, save_action_name: bool) -> None:
        """Load trace from a JSON counterexample file."""
        if not counterexample_path:
            raise ValueError(
                "JSON mode requires a counterexample path in TLC output. Expected 'CounterExample written: <file>'."
            )

        trace_path = Path(counterexample_path)
        if not trace_path.is_absolute():
            trace_path = Path(self.file_path).parent / trace_path
        self._metadata["counterexample_path"] = str(trace_path)

        with trace_path.open(encoding="utf-8", errors="replace") as f:
            trace = json.load(f)

        # -dumpTrace json wraps data under "counterexample" key; unwrap if present.
        if "counterexample" in trace and isinstance(trace["counterexample"], dict):
            trace = trace["counterexample"]

        self._states, self._action_details = self._parse_trace(trace, save_action_name)
        lasso = self._json_lasso(trace)
        if lasso:
            self._metadata["lasso"] = lasso

    def _load_text(self, content: str, save_action_name: bool) -> None:
        """Load trace by parsing raw TLC text output using TraceReader."""
        if not has_error_trace(content):
            expected = " or ".join(f"'{marker}'" for marker in ERROR_BEHAVIOR_MARKERS)
            raise ValueError(f"Text mode requires an error trace in TLC output. Expected {expected} marker.")

        lasso = extract_lasso_info(content)
        if lasso:
            self._metadata["lasso"] = lasso

        trace_content = convert_to_trace_format(content)

        tr = TraceReader(save_action_name=save_action_name)
        f = io.StringIO(trace_content)

        for state, state_str in tr.trace_reader_with_state_str(f):
            self._states.append(state)

            action_detail = None
            for line in state_str.split("\n"):
                if line.startswith("\\*") and "<" in line:
                    action_detail = line.strip()[2:].strip()
                    break
            self._action_details.append(action_detail)

        if not self._states:
            raise ValueError("No states found in TLC text output.")

    def _parse_trace(
        self,
        trace: dict[str, Any],
        save_action_name: bool,
    ) -> tuple[list[dict[str, Any]], list[str | None]]:
        action_by_state = {}
        detail_by_state = {}
        for from_id, action, state_id in self._json_steps(trace):
            if self._is_loop_step(from_id, state_id):
                # The step that closes a liveness lasso does not lead to a new state.
                continue
            name = action.get("name")
            if name:
                action_by_state[state_id] = name
            detail_by_state[state_id] = self._format_action_detail(action)

        states = []
        details = []
        for entry in trace.get("state", []):
            if not isinstance(entry, list) or len(entry) < 2:
                continue
            state_id, variables = entry[0], entry[1] or {}
            state = dict(variables)
            if save_action_name:
                state["_action"] = action_by_state.get(state_id, "Unknown")
            states.append(state)
            details.append(detail_by_state.get(state_id))

        if not states:
            raise ValueError("No states found in trace JSON.")

        return states, details

    @staticmethod
    def _json_steps(trace: dict[str, Any]):
        """Yield (from_id, action, to_id) for each well-formed step of a JSON trace."""
        for entry in trace.get("action", []):
            if not isinstance(entry, list) or len(entry) < 3:
                continue
            from_state, action, to_state = entry[0], entry[1], entry[2]
            if not isinstance(action, dict) or not isinstance(to_state, list) or not to_state:
                continue
            from_id = from_state[0] if isinstance(from_state, list) and from_state else None
            yield from_id, action, to_state[0]

    @staticmethod
    def _is_loop_step(from_id: Any, to_id: Any) -> bool:
        """Return whether a step goes back to an earlier or the same state."""
        return isinstance(from_id, int) and isinstance(to_id, int) and to_id <= from_id

    @classmethod
    def _json_lasso(cls, trace: dict[str, Any]) -> dict[str, Any] | None:
        """Describe the loop that closes a liveness counterexample in a JSON trace."""
        for from_id, action, to_id in cls._json_steps(trace):
            if not cls._is_loop_step(from_id, to_id):
                continue
            location = action.get("location") or {}
            if to_id == from_id and location.get("module") == _BUILTIN_ACTION_MODULE:
                return {"kind": "stuttering", "loop_start": to_id, "action": None}
            return {"kind": "back_to_state", "loop_start": to_id, "action": cls._format_action_detail(action)}
        return None

    @staticmethod
    def _format_action_detail(action: dict[str, Any]) -> str | None:
        name = action.get("name")
        if not name:
            return None
        location = action.get("location") or {}
        if location:
            return (
                f"<{name} line {location.get('beginLine')}, col {location.get('beginColumn')} "
                f"to line {location.get('endLine')}, col {location.get('endColumn')} "
                f"of module {location.get('module')}>"
            )
        return f"<{name}>"

    @property
    def trace_length(self) -> int:
        """Return the number of states in the trace."""
        return len(self._states)

    def _normalize_index(self, index: int | str) -> int:
        """Convert various index formats to a 0-based index.

        Args:
            index: State index. Can be:
                - Positive int: 1-indexed (TLC convention)
                - Negative int: From end (-1 = last)
                - "first": First state
                - "last": Last state

        Returns:
            0-based index into self._states.

        Raises:
            ValueError: If the index is invalid.
            IndexError: If the index is out of range.
        """
        if isinstance(index, str):
            index_lower = index.lower()
            if index_lower == "first":
                return 0
            elif index_lower == "last":
                return len(self._states) - 1
            else:
                try:
                    index = int(index)
                except ValueError as e:
                    raise ValueError(
                        f"Invalid index: {index}. Use positive int, negative int, 'first', or 'last'."
                    ) from e

        if not self._states:
            raise IndexError("Trace is empty")

        # Convert 1-indexed to 0-indexed for positive numbers
        if index > 0:
            idx = index - 1
        elif index < 0:
            idx = len(self._states) + index
        else:
            raise ValueError("State index must be non-zero (1-indexed)")

        if idx < 0 or idx >= len(self._states):
            raise IndexError(
                f"State index {index} out of range. Valid range: 1 to {len(self._states)} or -1 to -{len(self._states)}"
            )

        return idx

    def _parse_range(self, range_str: str) -> list[int]:
        """Parse a range string into a list of 0-based indices.

        Args:
            range_str: Range string like "1:5", "-3:", ":5", "1,5,10"

        Returns:
            List of 0-based indices.
        """
        range_str = range_str.strip()

        # Handle comma-separated list
        if "," in range_str:
            indices = []
            for part in range_str.split(","):
                idx = self._normalize_index(part.strip())
                indices.append(idx)
            return indices

        # Handle range with colon
        if ":" not in range_str:
            return [self._normalize_index(range_str)]

        parts = range_str.split(":")
        if len(parts) != 2:
            raise ValueError(f"Invalid range format: {range_str}")

        start_str, end_str = parts

        # Parse start
        start = 0 if start_str.strip() == "" else self._normalize_index(start_str.strip())

        # Parse end (end is inclusive in our API)
        end = len(self._states) if end_str.strip() == "" else self._normalize_index(end_str.strip()) + 1

        return list(range(start, end))

    def get_summary(self) -> TraceSummary:
        """Get a summary of the TLC trace.

        Returns:
            TraceSummary object containing:
            - violation_type: "invariant", "action_property", "temporal_property", or "deadlock"
            - violation_name: Violated name; None when TLC does not report one
            - trace_length: Number of states
            - actions: List of action names in order
            - statistics: TLC statistics (states generated, etc.)
            - lasso: For a liveness counterexample, how the behavior loops
        """
        actions = []
        for state in self._states:
            action = state.get("_action", "Unknown")
            actions.append(action)

        return TraceSummary(
            violation_type=self._metadata.get("violation_type"),
            violation_name=self._metadata.get("violation_name"),
            trace_length=len(self._states),
            actions=actions,
            statistics=self._metadata.get("statistics", {}),
            lasso=self._metadata.get("lasso"),
        )

    def get_state(
        self,
        index: int | str,
        variables: list[str] | None = None,
    ) -> StateInfo:
        """Get a single state by index.

        Args:
            index: State index. Supports:
                - Positive int: 1-indexed (State 1, State 2, etc.)
                - Negative int: From end (-1 = last state)
                - "first" or "last"
            variables: Optional list of variable names to include.
                      If None, includes all variables.

        Returns:
            StateInfo object with state data.

        Examples:
            >>> reader.get_state(1)  # First state
            >>> reader.get_state(-1)  # Last state
            >>> reader.get_state("last")  # Also last state
            >>> reader.get_state(5, variables=["currentTerm", "state"])
        """
        idx = self._normalize_index(index)
        state = self._states[idx]
        action_detail = self._action_details[idx] if idx < len(self._action_details) else None

        # Filter variables if specified
        if variables is not None:
            filtered = {}
            for var in variables:
                if var in state:
                    filtered[var] = state[var]
                elif not var.startswith("_"):
                    # Try to find case-insensitive match
                    for k, v in state.items():
                        if k.lower() == var.lower():
                            filtered[var] = v
                            break
            vars_dict = filtered
        else:
            # Exclude internal keys
            vars_dict = {k: v for k, v in state.items() if not k.startswith("_")}

        return StateInfo(
            index=idx + 1,  # Return 1-indexed
            action=state.get("_action"),
            action_detail=action_detail,
            variables=vars_dict,
        )

    def get_states(
        self,
        indices: str | list[int | str],
        variables: list[str] | None = None,
    ) -> list[StateInfo]:
        """Get multiple states.

        Args:
            indices: Can be:
                - List of indices: [1, 5, 10] or [1, -1]
                - Range string: "1:5" (states 1-5), "-3:" (last 3), ":5" (first 5)
                - Comma-separated: "1,5,10"
            variables: Optional list of variable names to include.

        Returns:
            List of StateInfo objects.

        Examples:
            >>> reader.get_states([1, -1])  # First and last
            >>> reader.get_states("1:5")  # States 1-5
            >>> reader.get_states("-3:")  # Last 3 states
            >>> reader.get_states("1,5,10")  # States 1, 5, 10
        """
        if isinstance(indices, str):
            idx_list = self._parse_range(indices)
        else:
            idx_list = [self._normalize_index(i) for i in indices]

        return [self.get_state(idx + 1, variables) for idx in idx_list]

    def get_variable(
        self,
        state_index: int | str,
        variable_name: str,
    ) -> Any:
        """Get a specific variable from a state.

        Args:
            state_index: State index (1-indexed, negative, or "first"/"last").
            variable_name: Name of the variable.

        Returns:
            The variable's value.

        Raises:
            KeyError: If the variable is not found.
        """
        idx = self._normalize_index(state_index)
        state = self._states[idx]

        if variable_name in state:
            return state[variable_name]

        # Try case-insensitive match
        for k, v in state.items():
            if k.lower() == variable_name.lower():
                return v

        raise KeyError(
            f"Variable '{variable_name}' not found in state {state_index}. "
            f"Available: {[k for k in state if not k.startswith('_')]}"
        )

    def get_variable_at_path(
        self,
        state_index: int | str,
        path: str,
    ) -> Any:
        """Get a nested variable value using path syntax.

        Args:
            state_index: State index (1-indexed, negative, or "first"/"last").
            path: Dot-separated path to the value.
                  Supports array indexing: "log.s1.entries[0].term"

        Returns:
            The value at the specified path.

        Raises:
            PathAccessError: If the path cannot be traversed.

        Examples:
            >>> reader.get_variable_at_path(1, "currentTerm.s1")
            1
            >>> reader.get_variable_at_path(-1, "log.s1.entries[0].term")
            1
        """
        idx = self._normalize_index(state_index)
        state = self._states[idx]

        # Remove internal keys for cleaner access
        clean_state = {k: v for k, v in state.items() if not k.startswith("_")}

        return get_value_at_path(clean_state, path)

    def get_all_variables(self) -> list[str]:
        """Get list of all variable names in the trace.

        Returns:
            Sorted list of variable names (excluding internal _-prefixed keys).
        """
        if not self._states:
            return []

        # Get from first state (all states should have same variables)
        return sorted([k for k in self._states[0] if not k.startswith("_")])

    def get_actions_list(self) -> list[dict[str, Any]]:
        """Get the sequence of actions in the trace.

        Returns:
            List of dicts with index, action name, and action detail.

        Example:
            [
                {"index": 1, "action": "MCInit", "detail": "<MCInit line 250...>"},
                {"index": 2, "action": "MCRestart", "detail": "<MCRestart(s1) ...>"},
                ...
            ]
        """
        result = []
        for i, state in enumerate(self._states):
            result.append(
                {
                    "index": i + 1,
                    "action": state.get("_action", "Unknown"),
                    "detail": self._action_details[i] if i < len(self._action_details) else None,
                }
            )
        return result

    def compare_states(
        self,
        index1: int | str,
        index2: int | str,
        ignore_vars: list[str] | None = None,
    ) -> dict[str, Any]:
        """Compare two states and find differences.

        Args:
            index1: First state index.
            index2: Second state index.
            ignore_vars: Variables to ignore in comparison.

        Returns:
            Dict with:
            - changed_variables: List of variable names that changed
            - changes: Dict mapping variable name to {before, after}
            - state1_index: 1-indexed state number
            - state2_index: 1-indexed state number
            - state1_action: Action of first state
            - state2_action: Action of second state

        Examples:
            >>> diff = reader.compare_states(-2, -1)
            >>> print(diff["changed_variables"])
            ["currentTerm", "state"]
        """
        idx1 = self._normalize_index(index1)
        idx2 = self._normalize_index(index2)
        state1 = self._states[idx1]
        state2 = self._states[idx2]

        ignore_vars = set(ignore_vars or [])
        ignore_vars.add("_action")  # Always ignore internal keys

        changed_variables = []
        changes = {}

        # Compare all variables
        all_keys = set(state1.keys()) | set(state2.keys())
        for key in sorted(all_keys):
            if key.startswith("_") or key in ignore_vars:
                continue

            val1 = state1.get(key)
            val2 = state2.get(key)

            if val1 != val2:
                changed_variables.append(key)
                changes[key] = {
                    "before": val1,
                    "after": val2,
                }

        return {
            "changed_variables": changed_variables,
            "changes": changes,
            "state1_index": idx1 + 1,
            "state2_index": idx2 + 1,
            "state1_action": state1.get("_action"),
            "state2_action": state2.get("_action"),
        }

    def find_variable_changes(
        self,
        variable_name: str,
        path: str | None = None,
    ) -> list[dict[str, Any]]:
        """Find all states where a variable changes.

        Args:
            variable_name: Name of the variable to track.
            path: Optional path within the variable (e.g., "s1" for "currentTerm.s1").

        Returns:
            List of change records:
            [
                {
                    "from_state": 5,
                    "to_state": 6,
                    "action": "HandleRequestVote",
                    "before": ...,
                    "after": ...
                },
                ...
            ]
        """
        if not self._states:
            return []

        changes = []
        full_path = f"{variable_name}.{path}" if path else variable_name

        prev_value = None
        for i, state in enumerate(self._states):
            try:
                if path:
                    current_value = get_value_at_path(
                        {k: v for k, v in state.items() if not k.startswith("_")}, full_path
                    )
                else:
                    current_value = state.get(variable_name)
            except PathAccessError:
                current_value = None

            if i > 0 and current_value != prev_value:
                changes.append(
                    {
                        "from_state": i,  # 1-indexed
                        "to_state": i + 1,
                        "action": state.get("_action"),
                        "before": prev_value,
                        "after": current_value,
                    }
                )

            prev_value = current_value

        return changes

    def search_states(
        self,
        predicate: callable,
    ) -> list[int]:
        """Search for states matching a predicate.

        Args:
            predicate: A function that takes a state dict and returns bool.

        Returns:
            List of 1-indexed state numbers matching the predicate.

        Examples:
            >>> # Find states where s1 is Leader
            >>> reader.search_states(lambda s: s.get("state", {}).get("s1") == "Leader")
            [5, 6, 7]
        """
        matching = []
        for i, state in enumerate(self._states):
            # Create clean state without internal keys
            clean_state = {k: v for k, v in state.items() if not k.startswith("_")}
            if predicate(clean_state):
                matching.append(i + 1)
        return matching

    def format_state(
        self,
        index: int | str,
        variables: list[str] | None = None,
        max_depth: int = 4,
    ) -> str:
        """Format a state for display.

        Args:
            index: State index.
            variables: Optional list of variables to include.
            max_depth: Maximum nesting depth for formatting.

        Returns:
            Formatted string representation of the state.
        """
        state_info = self.get_state(index, variables)

        lines = [
            f"State {state_info.index}: <{state_info.action}>",
        ]

        if state_info.action_detail:
            lines.append(f"  Detail: {state_info.action_detail}")

        lines.append("")

        for var_name, var_value in sorted(state_info.variables.items()):
            formatted = format_value(var_value, max_depth=max_depth)
            # Indent multi-line values
            if "\n" in formatted:
                formatted = formatted.replace("\n", "\n    ")
            lines.append(f"  {var_name} = {formatted}")

        return "\n".join(lines)

    def format_summary(self) -> str:
        """Format the trace summary for display.

        Returns:
            Formatted string with summary information.
        """
        summary = self.get_summary()

        lines = [
            "=" * 60,
            "TLC Trace Summary",
            "=" * 60,
            "",
        ]

        if summary.violation_type:
            lines.append(f"Violation Type: {summary.violation_type}")
            if summary.violation_name:
                lines.append(f"Violated: {summary.violation_name}")
            elif summary.violation_type == "temporal_property":
                lines.append("Violated: not named by TLC; one of the cfg's PROPERTIES")
            if summary.lasso:
                lines.append(f"Loop: {self._describe_lasso(summary.lasso, summary.trace_length)}")
            lines.append("")

        lines.append(f"Trace Length: {summary.trace_length} states")
        lines.append("")

        if summary.statistics:
            lines.append("Statistics:")
            for key, value in summary.statistics.items():
                lines.append(f"  {key}: {value}")
            lines.append("")

        # Show action sequence (condensed)
        lines.append("Action Sequence:")
        action_counts = {}
        for action in summary.actions:
            action_counts[action] = action_counts.get(action, 0) + 1

        for i, action in enumerate(summary.actions[:10], 1):
            lines.append(f"  {i}. {action}")

        if len(summary.actions) > 10:
            lines.append(f"  ... ({len(summary.actions) - 10} more)")

        lines.append("")
        lines.append("Action Frequency:")
        for action, count in sorted(action_counts.items(), key=lambda x: -x[1]):
            lines.append(f"  {action}: {count}")

        lines.append("")
        lines.append("=" * 60)

        return "\n".join(lines)

    @staticmethod
    def _describe_lasso(lasso: dict[str, Any], trace_length: int) -> str:
        """Describe how a liveness counterexample continues after its last printed state."""
        start = lasso["loop_start"]
        if lasso["kind"] == "stuttering":
            return f"stays in state {start} forever (stuttering: no further step is taken)"
        via = f" via {lasso['action']}" if lasso.get("action") else ""
        return f"returns to state {start}{via}; states {start}-{trace_length} repeat forever"

    def __repr__(self) -> str:
        """Return string representation."""
        return (
            f"TLCOutputReader(file='{self.file_path}', "
            f"states={len(self._states)}, "
            f"violation={self._metadata.get('violation_name', 'None')})"
        )
__SPECULAR_FILE_END__
cat > 'tools/inv_checking_tool/src/trace_reader.py' <<'__SPECULAR_FILE_END__'
#!/usr/bin/python3

# usage: python3 trace_reader.py -h

import os
import re
import sys
from collections import OrderedDict, defaultdict


class TraceReader:
    LIST_IS_SEQ = "seq"
    LIST_IS_SET = "set"

    def __init__(self, save_action_name=False, hashable=False, sort_dict=False, handler_py=None):
        self._matching = {
            "{": ("}", self._braces),
            "<": ("$", self._chevrons),
            "[": ("]", self._brackets),
            "(": (")", self._parentheses),
        }

        self._string_dict = {"TRUE": True, "FALSE": False}
        self._user_dict = dict()
        self._kv_outside_handler = lambda k, v: (k, v)
        self._kv_inside_handler = lambda k, v: (k, v)
        self._list_handler = lambda s, k: s
        self.set_handlers(handler_py)
        self.save_action_name = save_action_name
        self.sort_dict = sort_dict
        self.hashable = hashable
        if self.hashable:
            self.sort_dict = True

    # set callback handlers from ENV 'HANDLER_PY'
    def set_handlers(self, handler_py=None):
        if handler_py is None:
            handler_py = os.getenv("HANDLER_PY")
            if handler_py is None:
                return
        try:
            sys.path.insert(0, os.path.dirname(handler_py))
            handler_module = __import__(os.path.basename(handler_py).replace(".py", ""))
            sys.path.pop(0)
        except ModuleNotFoundError:
            print(f"Warning: cannot import module '{handler_py}'", file=sys.stderr)
            handler_module = None

        if hasattr(handler_module, "user_dict"):
            self.set_user_dict(handler_module.user_dict)
        if hasattr(handler_module, "list_handler"):
            self.set_list_handler(handler_module.list_handler)
        if hasattr(handler_module, "outside_kv_handler"):
            self.set_kv_handler(handler_module.outside_kv_handler, inside=False)
        if hasattr(handler_module, "inside_kv_handler"):
            self.set_kv_handler(handler_module.inside_kv_handler, inside=True)

    # find '}$])' for '{<[('
    def _find_next_match(self, string):
        level = 0
        char = string[0]
        match_char = self._matching[char][0]
        for i, c in enumerate(string):
            if c == char:
                level += 1
            elif c == match_char:
                level -= 1
                if level == 0:
                    return i
        raise AssertionError("unbalanced delimiters: no matching close found")

    def _post_process_list(self, items, kind):
        items = self._list_handler(items, kind)
        if self.hashable:
            if kind is self.LIST_IS_SET:
                items = frozenset(items)
            elif kind is self.LIST_IS_SEQ:
                items = tuple(items)
        return items

    # return a list
    def _lists(self, string, kind):
        items = list()
        if not string:
            return self._post_process_list(items, kind)
        processed, pos, length = 0, 0, len(string)
        while pos < length:
            if string[pos] in self._matching or string[pos] == ",":
                if string[pos] != ",":
                    pos = pos + self._find_next_match(string[pos:]) + 1
                items.append(self._variable_converter(string[processed:pos]))
                processed = pos + 2
                pos += 1
            pos += 1
        if pos != processed:
            items.append(self._variable_converter(string[processed:pos]))
        return self._post_process_list(items, kind)

    # < string $
    def _chevrons(self, string):
        return self._lists(string, kind=self.LIST_IS_SEQ)

    # { string } (we treat set as list)
    def _braces(self, string):
        return self._lists(string, kind=self.LIST_IS_SET)

    # make dicts hashable if hash_data is True
    class HashableDict(OrderedDict):
        def __hash__(self):
            return hash(frozenset(self.items()))

    # sort dict or make dict hashable
    def _post_process_dict(self, d):
        if self.hashable:
            return self.HashableDict(sorted(d.items()))
        elif self.sort_dict:
            return OrderedDict(sorted(d.items()))
        else:
            return d

    # return a dict
    def _dict_common(self, string, arrow, sep, value_seq_len):
        d = dict() if not self.hashable else self.HashableDict()
        processed, pos, length = 0, 0, len(string)
        key, value = "", ""
        while True:
            if string[pos] == arrow[0]:
                key = string[processed : pos - 1]
                pos += len(arrow)
                processed = pos + 1
            if string[pos] == sep[0]:
                value = string[processed : pos - value_seq_len]
                pos += len(sep)
                processed = pos + 1
                key, value = self._kv_inside_handler(key, self._variable_converter(value))
                d[key] = value
            pos += 1
            if pos >= length:
                break
            if string[pos] in self._matching:
                pos = pos + self._find_next_match(string[pos:])
        value = string[processed:]
        key, value = self._kv_inside_handler(key, self._variable_converter(value))
        d[key] = value
        return self._post_process_dict(d)

    # [ string ]
    def _brackets(self, string):
        return self._dict_common(string, "|->", ",", 0)

    # ( string )
    def _parentheses(self, string):
        return self._dict_common(string, ":>", "@@", 1)

    # convert string to python variable
    def _variable_converter(self, string):
        if string[0] in self._matching:
            return self._matching[string[0]][1](string[1:-1].strip())
        if string in self._user_dict:
            return self._user_dict[string]
        if string in self._string_dict:
            return self._string_dict[string]
        if string[0] == '"':
            return string[1:-1]
        try:
            return int(string)
        except ValueError:
            return string

    # callback handlers
    def set_user_dict(self, user_dict):
        self._user_dict = user_dict

    def set_kv_handler(self, kv_handler, inside=False):
        if inside:
            self._kv_inside_handler = kv_handler
        else:
            self._kv_outside_handler = kv_handler

    def set_list_handler(self, list_handler):
        self._list_handler = list_handler

    # convert MC.out to trace file
    @staticmethod
    def get_out_converted_string(file):
        f = open(file) if not hasattr(file, "read") else file

        n_state = 0
        # Safety violations and liveness violations introduce the trace differently.
        start_msgs = ("The behavior up to this point is:", "The following behavior constitutes a counter-example:")
        end_msg = ["Progress", "The number of states generated", "Worker: rmi"]
        # A liveness trace ends with the line that closes its loop; that line is not a state.
        lasso_end = re.compile(r"^(?:Back to state \d+|\d+: Back to state|(?:State )?\d+:\s*Stuttering)")
        for line in f:
            if "TLC Server" in line:
                continue
            if line[0] != "@":
                start_msgs = tuple("Error: " + msg for msg in start_msgs)
            break
        for line in f:
            if line.startswith(start_msgs):
                yield "-" * 16 + " MODULE MC_trace " + "-" * 16 + "\n"
                break
        for line in f:
            if line[0] in "/ ":
                yield line
            elif lasso_end.match(line):
                yield "=" * 49 + "\n"
                break
            elif line.startswith("State") or line[0].isdigit():
                yield r"\*" + line[line.find(":") + 1 :]
                n_state = n_state + 1
                yield f"STATE_{n_state} == \n"
            elif line == "\n":
                yield "\n" * 2
            elif any(line.startswith(x) for x in end_msg):
                yield "=" * 49 + "\n"
                break
            else:
                if line[0] != "@":
                    pass

        f.close()

    @staticmethod
    def get_dot_label_string(line):
        space_idx = line.find(" ")
        state_hash = line[:space_idx]
        label_end_idx = 1 if line[-2] == ";" else 0
        label_end_idx += 2 if line[-label_end_idx - 3] == '"' else 17
        label = eval(line[space_idx + 8 : -label_end_idx]) + "\n"
        return int(state_hash), label

    @staticmethod
    def get_dot_converted_string(file):
        f = open(file) if not hasattr(file, "read") else file
        yield "-" * 16 + " MODULE MC_dot " + "-" * 16 + "\n"
        for line in f:
            if ' [label="' in line:
                state_hash, label = TraceReader.get_dot_label_string(line)
                yield f"STATE_{state_hash} == \n"
                yield from label.splitlines(keepends=True)
                yield "\n" * 2
        yield "=" * 49 + "\n"
        f.close()

    def get_dot_graph(self, file):
        f = open(file) if not hasattr(file, "read") else file
        g = defaultdict(lambda: [])
        for line in f:
            if " -> " in line:
                a, b = map(int, line.rstrip(";\n").split(" -> "))
                g[a].append(b)
        return self._post_process_dict(g)

    @staticmethod
    def get_action_name(line):
        start = line.find("<")
        end = line.find(" ", start)
        if end > start > 0:
            return line[start + 1 : end]
        return None

    # read trace file and yield states as python objects
    def trace_reader_with_state_str(self, file):
        f = open(file) if not hasattr(file, "read") else file

        starting_chars = f.read(2)
        is_dot_file = False
        if starting_chars != "--":
            if starting_chars == "@!":
                f = self.get_out_converted_string(f)
            elif starting_chars == "st":
                f = self.get_dot_converted_string(f)
                is_dot_file = True
            else:
                return

        state = dict()
        variable = ""
        lines = []
        cur_action = None
        cur_action_line = None
        for line in f:
            if line.startswith(r"\*"):
                cur_action_line = line
                if self.save_action_name:
                    cur_action = self.get_action_name(line)
            elif line[0] in "-=S":
                if state:
                    state = self._post_process_dict(state)
                    yield state, "".join(lines).strip()
                    state = dict()
                if cur_action is not None:
                    state["_action"] = cur_action
                if is_dot_file and line[0] == "S":
                    state["_hash"] = int(line[6:-4])
                lines = [] if cur_action_line is None else [cur_action_line]
            elif line[0] in "/\n":
                if variable:
                    k, v = variable.split("=")
                    k, v = k.rstrip(), v.lstrip()
                    # replace to 1-char keywords, replace '>' to a uniq key
                    k, v = self._kv_outside_handler(
                        k, self._variable_converter(v.replace("<<", "<").replace(">>", "$"))
                    )
                    state[k] = v
                variable = line.strip()[3:]
                lines.append(line)
            else:
                variable += " " + line.strip()
                lines.append(line)

        f.close()

    def trace_reader(self, file):
        for state, _ in self.trace_reader_with_state_str(file):
            yield state


get_dot_label_string = TraceReader.get_dot_label_string
get_out_converted_string = TraceReader.get_out_converted_string
get_dot_converted_string = TraceReader.get_dot_converted_string


if __name__ == "__main__":
    import argparse
    import json

    # arg parser
    parser = argparse.ArgumentParser(description="Read TLA traces into Python objects")

    parser.add_argument(dest="trace_file", action="store", help="TLA trace file")
    parser.add_argument("-o", dest="json_file", action="store", required=False, help="output to json file")
    parser.add_argument("-i", dest="indent", action="store", required=False, type=int, help="json file indent")
    parser.add_argument(
        "-p", dest="handler", action="store", required=False, help="python user_dict and list/kv handers"
    )
    parser.add_argument(
        "-a", dest="action", action="store_true", required=False, help="save action name in '_action' key if available"
    )
    parser.add_argument(
        "-d", dest="hash_data", action="store_true", required=False, help="make data structures hashable"
    )
    parser.add_argument(
        "-s", dest="sort_keys", action="store_true", required=False, help="sort dict by keys, true if -d is defined"
    )
    parser.add_argument("-g", dest="graph", action="store_true", required=False, help="get dot file graph")
    args = parser.parse_args()

    tr = TraceReader(
        save_action_name=args.action, hashable=args.hash_data, sort_dict=args.sort_keys, handler_py=args.handler
    )

    states = list(tr.trace_reader(args.trace_file)) if not args.graph else tr.get_dot_graph(args.trace_file)

    def serialize_sets(obj):
        if isinstance(obj, frozenset):
            return tuple(obj)
        return obj

    if args.json_file:
        with open(args.json_file, "w") as f:
            json.dump(states, f, indent=args.indent, default=serialize_sets)
            f.write("\n")
    else:
        print(json.dumps(states, indent=args.indent, default=serialize_sets))
__SPECULAR_FILE_END__
cat > 'tools/inv_checking_tool/src/trace_replay_tool.py' <<'__SPECULAR_FILE_END__'
"""Trace replay module using TLC's -loadTrace + -dumpTrace json.

This module provides a simple wrapper around TLC for replaying traces.
It runs TLC with -loadTrace to load an existing trace and -dumpTrace json
to output the result as JSON, which can then be parsed by
inv_checking_tool's TLCOutputReader.

Usage with ALIAS:
    ALIAS is a TLC config feature that customizes trace output. When defined,
    TLC replaces state variables with ALIAS-defined expressions in the output.
    This is useful for:
    - Filtering variables: show only a subset of state variables
    - Evaluating expressions: compute derived values at each state
    - Renaming variables: use different names in the output

    To use ALIAS with trace replay:
    1. Define an ALIAS operator in your TLA+ spec:
           MyAlias == [x |-> x, sum |-> x + y, valid |-> x > 0]
    2. Reference it in your config file (.cfg):
           ALIAS
           MyAlias
    3. Call TraceReplayer with that config file.

    The output JSON will contain ALIAS variables instead of spec variables.
    TLCOutputReader parses this correctly without any special handling.

Example:
    from tla_mcp.trace_replay import TraceReplayer

    replayer = TraceReplayer()
    output_path = await replayer.replay(
        spec_file="Spec.tla",
        trace_file="trace.json",
        config_file="Spec.cfg",   # may contain ALIAS
        work_dir="/path/to/spec",
        output_file="/tmp/output.json"
    )

    # Parse with existing TLCOutputReader
    from tlc_output_reader import TLCOutputReader
    reader = TLCOutputReader(output_path, mode="json")
"""

import asyncio
import os
from enum import Enum


class TraceFormat(Enum):
    """Supported trace input formats."""

    TLC = "tlc"  # Binary .bin format
    JSON = "json"  # JSON format


class TraceReplayer:
    """TLC trace replay wrapper.

    Runs TLC with -loadTrace and -dumpTrace json to replay a trace
    and output the result as a JSON file for further processing.
    """

    def __init__(self, tla_jar: str | None = None, community_jar: str | None = None):
        self.tla_jar, self.community_jar = self._resolve_jar_paths(tla_jar, community_jar)

    def _resolve_jar_paths(self, tla_jar: str | None, community_jar: str | None) -> tuple[str, str]:
        """Resolve JAR paths, using defaults if not provided."""
        if tla_jar is None or community_jar is None:
            specular_root = os.environ.get("SPECULAR_ROOT")
            if specular_root:
                default_lib = os.path.join(specular_root, "lib")
            else:
                this_file = os.path.abspath(__file__)
                tla_mcp_dir = os.path.dirname(this_file)
                src_dir = os.path.dirname(tla_mcp_dir)
                tool_dir = os.path.dirname(src_dir)
                tools_dir = os.path.dirname(tool_dir)
                specular_root = os.path.dirname(tools_dir)
                default_lib = os.path.join(specular_root, "lib")

            tla_jar = tla_jar or os.path.join(default_lib, "tla2tools.jar")
            community_jar = community_jar or os.path.join(default_lib, "CommunityModules-deps.jar")

        return tla_jar, community_jar

    def _build_command(
        self,
        spec_file: str,
        input_trace: str,
        output_trace: str,
        config_file: str | None,
        trace_format: TraceFormat,
        java_opts: list[str] | None = None,
    ) -> list[str]:
        """Build the TLC command for trace replay."""
        classpath = f"{self.tla_jar}:{self.community_jar}"

        cmd = ["java"]
        cmd.extend(java_opts or ["-XX:+UseParallelGC", "-Xmx4G"])
        cmd.extend(["-cp", classpath, "tlc2.TLC"])

        if config_file:
            cmd.extend(["-config", config_file])

        cmd.extend(["-loadTrace", trace_format.value, input_trace])
        cmd.extend(["-dumpTrace", "json", output_trace])

        cmd.append(spec_file)
        return cmd

    async def replay(
        self,
        spec_file: str,
        trace_file: str,
        work_dir: str,
        output_file: str,
        config_file: str | None = None,
        trace_format: TraceFormat = TraceFormat.JSON,
        java_opts: list[str] | None = None,
        timeout: int = 300,
        tlc_output_file: str | None = None,
    ) -> tuple[str, str]:
        """Replay a trace file and save the result as JSON.

        Args:
            spec_file: TLA+ spec file name (relative to work_dir)
            trace_file: Input trace file path
            work_dir: Working directory containing the spec
            output_file: Path for the output JSON file
            config_file: Optional config file (can contain ALIAS)
            trace_format: Format of input trace file
            java_opts: Additional JVM options
            timeout: Timeout in seconds
            tlc_output_file: Path to save TLC text output. If omitted,
                derived from output_file by replacing extension with
                _tlc_output.txt.

        Returns:
            Tuple of (tlc_output_file, json_output_file).
            tlc_output_file contains TLC's text output (for TLCOutputReader).
            json_output_file is the -dumpTrace json result.

        Raises:
            RuntimeError: If TLC fails or times out
        """
        cmd = self._build_command(
            spec_file=spec_file,
            input_trace=trace_file,
            output_trace=output_file,
            config_file=config_file,
            trace_format=trace_format,
            java_opts=java_opts,
        )

        process = await asyncio.create_subprocess_exec(
            *cmd, cwd=work_dir, stdout=asyncio.subprocess.PIPE, stderr=asyncio.subprocess.STDOUT
        )

        try:
            stdout, _ = await asyncio.wait_for(process.communicate(), timeout=timeout)
        except asyncio.TimeoutError as e:
            process.kill()
            raise RuntimeError(f"Trace replay timed out after {timeout}s") from e

        output = stdout.decode("utf-8", errors="replace")

        # TLC exits with non-zero codes for invariant/property violations
        # (e.g. 12 for invariant violation). This is expected when replaying
        # a counterexample trace. We only fail if the output file wasn't written.
        if not os.path.exists(output_file):
            raise RuntimeError(f"TLC trace replay failed (exit {process.returncode}):\n{output}")

        # Save TLC text output so TLCOutputReader can parse it.
        if not tlc_output_file:
            tlc_output_file = output_file.rsplit(".", 1)[0] + "_tlc_output.txt"
        with open(tlc_output_file, "w") as f:
            f.write(output)

        return tlc_output_file, output_file

    def replay_sync(self, **kwargs) -> str:
        """Synchronous version of replay."""
        return asyncio.run(self.replay(**kwargs))
__SPECULAR_FILE_END__
cat > 'tools/inv_checking_tool/src/utils/__init__.py' <<'__SPECULAR_FILE_END__'
"""Utility modules for TLC output processing."""

from .path_parser import get_value_at_path, parse_variable_path
from .preprocessing import preprocess_tlc_output, strip_ansi_codes

__all__ = [
    "preprocess_tlc_output",
    "strip_ansi_codes",
    "parse_variable_path",
    "get_value_at_path",
]
__SPECULAR_FILE_END__
cat > 'tools/inv_checking_tool/src/utils/path_parser.py' <<'__SPECULAR_FILE_END__'
"""Path parsing utilities for accessing nested TLA+ state variables.

This module provides utilities to parse path expressions like:
- "log.s1.entries[0].term"
- "currentTerm.s1"
- "config[s1].jointConfig[0]"

And retrieve values from nested Python data structures.
"""

import re
from typing import Any

# Pattern to match path segments with optional array index
# Matches: "name", "name[0]", "name[key]"
PATH_SEGMENT_PATTERN = re.compile(
    r"([a-zA-Z_][a-zA-Z0-9_]*)"  # Variable name
    r"(?:\[([^\]]+)\])?"  # Optional index in brackets
)


class PathParseError(Exception):
    """Exception raised when path parsing fails."""

    pass


class PathAccessError(Exception):
    """Exception raised when path access fails."""

    pass


def parse_variable_path(path: str) -> list[str | int]:
    """Parse a dot-separated path into a list of keys/indices.

    Supports the following path formats:
    - "variable" -> ["variable"]
    - "a.b.c" -> ["a", "b", "c"]
    - "a[0].b" -> ["a", 0, "b"]
    - "a[key].b" -> ["a", "key", "b"]
    - "a.b[0][1]" -> ["a", "b", 0, 1]

    Args:
        path: A dot-separated path string.

    Returns:
        A list of string keys and integer indices.

    Raises:
        PathParseError: If the path format is invalid.

    Examples:
        >>> parse_variable_path("log.s1.entries[0].term")
        ['log', 's1', 'entries', 0, 'term']
        >>> parse_variable_path("currentTerm.s1")
        ['currentTerm', 's1']
    """
    if not path:
        raise PathParseError("Empty path")

    parts = []

    # Split by dots, but handle brackets specially
    segments = path.split(".")

    for segment in segments:
        if not segment:
            raise PathParseError(f"Empty segment in path: {path}")

        # Handle multiple brackets in one segment: a[0][1]
        remaining = segment

        while remaining:
            # Check for leading bracket (for subsequent indices)
            if remaining.startswith("["):
                bracket_end = remaining.find("]")
                if bracket_end == -1:
                    raise PathParseError(f"Unclosed bracket in path: {path}")

                index_str = remaining[1:bracket_end]
                remaining = remaining[bracket_end + 1 :]

                # Try to parse as integer
                try:
                    parts.append(int(index_str))
                except ValueError:
                    # Keep as string key
                    parts.append(index_str)
                continue

            # Match variable name with optional index
            match = PATH_SEGMENT_PATTERN.match(remaining)
            if not match:
                raise PathParseError(f"Invalid path segment: {remaining}")

            name, index = match.groups()
            parts.append(name)

            if index is not None:
                # Try to parse as integer
                try:
                    parts.append(int(index))
                except ValueError:
                    # Keep as string key
                    parts.append(index)

            remaining = remaining[match.end() :]

    return parts


def get_value_at_path(data: Any, path: str | list[str | int]) -> Any:
    """Get a value from nested data structure using a path.

    Args:
        data: The root data structure (dict, list, or nested combination).
        path: Either a path string or a pre-parsed list of keys/indices.

    Returns:
        The value at the specified path.

    Raises:
        PathAccessError: If the path cannot be traversed.

    Examples:
        >>> data = {"log": {"s1": {"entries": [{"term": 1}]}}}
        >>> get_value_at_path(data, "log.s1.entries[0].term")
        1
    """
    if isinstance(path, str):
        path = parse_variable_path(path)

    current = data
    traversed = []

    for part in path:
        traversed.append(str(part))
        try:
            if isinstance(current, dict):
                if part not in current:
                    # Try string conversion for integer keys
                    str_part = str(part)
                    if str_part in current:
                        current = current[str_part]
                    else:
                        available = list(current.keys())[:10]
                        raise PathAccessError(
                            f"Key '{part}' not found at path '{'.'.join(traversed[:-1])}'. Available keys: {available}"
                        )
                else:
                    current = current[part]
            elif isinstance(current, (list, tuple)):
                if not isinstance(part, int):
                    raise PathAccessError(
                        f"Cannot use non-integer key '{part}' to index list at path '{'.'.join(traversed[:-1])}'"
                    )
                if part < 0 or part >= len(current):
                    raise PathAccessError(
                        f"Index {part} out of range (length={len(current)}) at path '{'.'.join(traversed[:-1])}'"
                    )
                current = current[part]
            else:
                raise PathAccessError(
                    f"Cannot traverse into {type(current).__name__} at path '{'.'.join(traversed[:-1])}'"
                )
        except (KeyError, IndexError, TypeError) as e:
            raise PathAccessError(f"Failed to access path '{'.'.join(traversed)}': {e}") from e

    return current


def format_value(value: Any, max_depth: int = 3, max_items: int = 10) -> str:
    """Format a value for display, with truncation for large structures.

    Args:
        value: The value to format.
        max_depth: Maximum nesting depth to show.
        max_items: Maximum items to show in lists/dicts.

    Returns:
        A formatted string representation.
    """
    import json

    def truncate(obj, depth=0):
        if depth >= max_depth:
            if isinstance(obj, dict):
                return f"{{...{len(obj)} items}}"
            elif isinstance(obj, (list, tuple)):
                return f"[...{len(obj)} items]"
            return obj

        if isinstance(obj, dict):
            if len(obj) > max_items:
                items = list(obj.items())[:max_items]
                result = {k: truncate(v, depth + 1) for k, v in items}
                result["..."] = f"({len(obj) - max_items} more)"
                return result
            return {k: truncate(v, depth + 1) for k, v in obj.items()}

        elif isinstance(obj, (list, tuple)):
            if len(obj) > max_items:
                items = [truncate(x, depth + 1) for x in obj[:max_items]]
                items.append(f"...({len(obj) - max_items} more)")
                return items
            return [truncate(x, depth + 1) for x in obj]

        return obj

    truncated = truncate(value)
    return json.dumps(truncated, indent=2, default=str)
__SPECULAR_FILE_END__
cat > 'tools/inv_checking_tool/src/utils/preprocessing.py' <<'__SPECULAR_FILE_END__'
"""Preprocessing utilities for TLC output files.

This module handles various input formats including:
- Raw TLC output (starting with @!)
- Wrapped TLC output (with script headers, ANSI codes, etc.)
- Direct trace files (starting with --)
- JSON trace files (from -dumptrace json)
"""

import io
import re

# Pattern to match ANSI escape codes
ANSI_ESCAPE_PATTERN = re.compile(r"\x1B(?:[@-Z\\-_]|\[[0-?]*[ -/]*[@-~])")

# Markers that introduce a TLC error trace. Invariant, action-property, and deadlock
# violations print the first; liveness (temporal property) violations print the second.
ERROR_BEHAVIOR_MARKER = "The behavior up to this point is:"
LIVENESS_BEHAVIOR_MARKER = "The following behavior constitutes a counter-example:"
ERROR_BEHAVIOR_MARKERS = (ERROR_BEHAVIOR_MARKER, LIVENESS_BEHAVIOR_MARKER)

# TLC prints violations with an "Error: " prefix in raw output and without it in tool mode.
# Each entry is (violation_type, pattern); group 1, when present, is the violated name.
# TLC does not say which temporal property failed when a liveness check fails.
VIOLATION_PATTERNS = (
    ("invariant", re.compile(r"(?:Error:\s*)?Invariant\s+(\S+)\s+is violated")),
    ("action_property", re.compile(r"(?:Error:\s*)?Action property\s+(\S+)\s+is violated")),
    ("temporal_property", re.compile(r"^(?:Error:\s*)?Property\s+(\S+)\s+is violated by the initial state", re.M)),
    ("temporal_property", re.compile(r"^(?:Error:\s*)?Temporal properties were violated\.", re.M)),
    ("deadlock", re.compile(r"^(?:Error:\s*)?Deadlock reached\.", re.M)),
)

# A liveness counterexample is a lasso: the printed states followed by a loop. TLC closes it
# with "Back to state N[: <action>]" ("N: Back to state[: <action>]" in tool mode), or with
# "State N: Stuttering" ("N: Stuttering" in tool mode) when the behavior stays in the last
# printed state forever.
BACK_TO_STATE_PATTERN = re.compile(r"^(?:Back to state (\d+)|(\d+): Back to state)(?::\s*(.*?))?\s*$", re.M)
STUTTERING_PATTERN = re.compile(r"^(?:State )?(\d+):\s*Stuttering\s*$", re.M)


def strip_ansi_codes(text: str) -> str:
    """Remove ANSI escape codes from text.

    Args:
        text: Input text possibly containing ANSI codes.

    Returns:
        Text with all ANSI escape codes removed.
    """
    return ANSI_ESCAPE_PATTERN.sub("", text)


def extract_violation_info(content: str) -> tuple[str | None, str | None]:
    """Extract the kind of violation and the violated name from TLC output.

    Args:
        content: The TLC output content.

    Returns:
        A tuple of (violation_type, violation_name). violation_type is one of
        "invariant", "action_property", "temporal_property", or "deadlock".
        violation_name is None when TLC does not report a name, which is the
        case for deadlocks and for liveness violations found after the initial state.
    """
    for violation_type, pattern in VIOLATION_PATTERNS:
        match = pattern.search(content)
        if match:
            name = match.group(1) if pattern.groups else None
            return (violation_type, name)

    return (None, None)


def has_error_trace(content: str) -> bool:
    """Return whether the TLC output contains a printed error trace."""
    return any(marker in content for marker in ERROR_BEHAVIOR_MARKERS)


def extract_lasso_info(content: str) -> dict | None:
    """Describe the loop that closes a liveness counterexample in TLC text output.

    Returns:
        None when the output has no liveness counterexample. Otherwise a dict with:
        - kind: "back_to_state" (the behavior returns to an earlier state and repeats
          from there) or "stuttering" (the behavior takes no further step).
        - loop_start: 1-indexed state where the repeating suffix begins; for
          stuttering, the last printed state.
        - action: the step that closes the loop, or None for stuttering.
    """
    start = content.find(LIVENESS_BEHAVIOR_MARKER)
    if start < 0:
        return None
    trace = content[start:]

    match = STUTTERING_PATTERN.search(trace)
    if match:
        return {"kind": "stuttering", "loop_start": int(match.group(1)) - 1, "action": None}

    match = BACK_TO_STATE_PATTERN.search(trace)
    if match:
        return {
            "kind": "back_to_state",
            "loop_start": int(match.group(1) or match.group(2)),
            "action": match.group(3) or None,
        }

    return None


def extract_statistics(content: str) -> dict:
    """Extract TLC statistics from the output.

    Args:
        content: The TLC output content.

    Returns:
        A dictionary containing statistics like states generated, time, etc.
    """
    stats = {}

    # States generated
    match = re.search(r"The number of states generated:\s*(\d+)", content)
    if match:
        stats["states_generated"] = int(match.group(1))

    # Simulation seed
    match = re.search(r"Simulation using seed\s+(-?\d+)", content)
    if match:
        stats["simulation_seed"] = int(match.group(1))

    # Progress info
    match = re.search(r"Progress:\s*(\d+)\s*states checked", content)
    if match:
        stats["states_checked"] = int(match.group(1))

    # Traces generated
    match = re.search(r"(\d+)\s*traces generated", content)
    if match:
        stats["traces_generated"] = int(match.group(1))

    # Finished time
    match = re.search(r"Finished in\s+(.+?)\s+at", content)
    if match:
        stats["duration"] = match.group(1)

    return stats


def extract_counterexample_path(content: str) -> str | None:
    """Extract the counterexample file path from TLC output."""
    match = None
    for line in content.splitlines():
        if "CounterExample written:" in line:
            line = line.strip().strip('"')
            _, _, path = line.partition("CounterExample written:")
            path = path.strip()
            if path:
                match = path
    return match


def preprocess_tlc_output(file_path: str) -> tuple[str, dict]:
    """Preprocess a TLC output file for parsing.

    This function handles various input formats:
    - Raw TLC output
    - Wrapped output with ANSI codes and script headers
    - Direct trace files

    Args:
        file_path: Path to the TLC output file.

    Returns:
        A tuple of (preprocessed_content, metadata).
    The metadata contains violation info, statistics, and counterexample path.

    Raises:
        FileNotFoundError: If the file does not exist.
        ValueError: If the file does not contain a valid TLC trace.
    """
    with open(file_path, encoding="utf-8", errors="replace") as f:
        content = f.read()

    # Strip ANSI codes
    content = strip_ansi_codes(content)

    # Extract metadata before processing
    metadata = {}

    # Get violation info
    violation_type, violation_name = extract_violation_info(content)
    if violation_type:
        metadata["violation_type"] = violation_type
        metadata["violation_name"] = violation_name

    lasso = extract_lasso_info(content)
    if lasso:
        metadata["lasso"] = lasso

    # Get statistics
    metadata["statistics"] = extract_statistics(content)

    # Counterexample path if present
    counterexample_path = extract_counterexample_path(content)
    if counterexample_path:
        metadata["counterexample_path"] = counterexample_path

    return content, metadata


def convert_to_trace_format(content: str) -> str:
    """Convert preprocessed content to TLA+ trace format.

    This function uses TraceReader's get_out_converted_string to convert
    TLC output format to the standard trace format that can be parsed.

    Args:
        content: Preprocessed TLC output content.

    Returns:
        Content in TLA+ trace format (starting with --).
    """
    from ..trace_reader import TraceReader

    # If already in trace format, return as-is
    if content.lstrip().startswith("--"):
        return content

    f = io.StringIO(content)
    converted_lines = list(TraceReader.get_out_converted_string(f))

    if not converted_lines:
        raise ValueError("Failed to convert TLC output to trace format.")

    return "".join(converted_lines)
__SPECULAR_FILE_END__
cat > 'tools/spec_analyzer/mcp_server.py' <<'__SPECULAR_FILE_END__'
#!/usr/bin/env python3
"""TLA+ Spec Analyzer MCP Server - Entry point.

This script starts the MCP server that exposes TLA+ spec analysis
capabilities to AI agents via the Model Context Protocol.

Usage:
    python mcp_server.py [--log-level LEVEL]

    or add to your MCP client config:
    {
      "mcpServers": {
        "tla-spec-analyzer": {
          "command": "python",
          "args": ["/path/to/mcp_server.py"],
          "env": {}
        }
      }
    }
"""

import argparse
import asyncio
import os
import sys

# Add src to path
sys.path.insert(0, os.path.join(os.path.dirname(__file__), "src"))

from spec_mcp import SpecAnalyzerMCPServer
from spec_mcp.utils.logger import logger


def parse_args():
    """Parse command line arguments."""
    parser = argparse.ArgumentParser(
        description="TLA+ Spec Analyzer MCP Server",
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog="""
Examples:
  # Start server with INFO logging
  python mcp_server.py

  # Start server with DEBUG logging
  python mcp_server.py --log-level DEBUG

  # Use in MCP client config (Claude Desktop, Cline, etc.)
  {
    "mcpServers": {
      "tla-spec-analyzer": {
        "command": "python",
        "args": ["/absolute/path/to/mcp_server.py"]
      }
    }
  }
        """,
    )
    parser.add_argument(
        "--log-level",
        choices=["DEBUG", "INFO", "WARNING", "ERROR"],
        default="INFO",
        help="Logging level (default: INFO)",
    )
    return parser.parse_args()


async def main():
    """Main entry point."""
    args = parse_args()

    # Configure logging
    logger.setLevel(args.log_level)

    # Create and run server
    logger.info("=" * 60)
    logger.info("TLA+ Spec Analyzer MCP Server")
    logger.info("=" * 60)
    logger.info(f"Log level: {args.log_level}")
    logger.info(f"Working directory: {os.getcwd()}")
    logger.info(f"Python: {sys.version}")
    logger.info("=" * 60)

    server = SpecAnalyzerMCPServer()

    try:
        await server.run()
    except KeyboardInterrupt:
        logger.info("Server stopped by user")
    except Exception as e:
        logger.error(f"Server error: {e}", exc_info=True)
        sys.exit(1)


if __name__ == "__main__":
    asyncio.run(main())
__SPECULAR_FILE_END__
cat > 'tools/spec_analyzer/requirements.txt' <<'__SPECULAR_FILE_END__'
mcp>=1.0.0,<2
jsonschema>=4.0.0
__SPECULAR_FILE_END__
cat > 'tools/spec_analyzer/src/__init__.py' <<'__SPECULAR_FILE_END__'
"""TLA+ Spec Analyzer package."""
__SPECULAR_FILE_END__
cat > 'tools/spec_analyzer/src/spec_mcp/__init__.py' <<'__SPECULAR_FILE_END__'
"""TLA+ Spec Analyzer MCP Server package."""

from .mcp_server import SpecAnalyzerMCPServer

__all__ = ["SpecAnalyzerMCPServer"]
__SPECULAR_FILE_END__
cat > 'tools/spec_analyzer/src/spec_mcp/handlers/__init__.py' <<'__SPECULAR_FILE_END__'
"""Handler modules."""
__SPECULAR_FILE_END__
cat > 'tools/spec_analyzer/src/spec_mcp/handlers/base.py' <<'__SPECULAR_FILE_END__'
"""Base handler for MCP tools."""

import json
import traceback
from abc import ABC, abstractmethod
from typing import Any

from ..utils.errors import ExecutionError, ValidationError
from ..utils.formatters import format_error_response
from ..utils.logger import logger
from ..utils.validators import validate_arguments


class BaseHandler(ABC):
    """Base class for all tool handlers.

    Subclasses must implement:
    - tool_name: Property returning the tool name
    - argument_schema: Property returning JSON schema for arguments
    - execute: Method that implements the tool logic
    """

    @property
    @abstractmethod
    def tool_name(self) -> str:
        """Tool name."""
        pass

    @property
    @abstractmethod
    def argument_schema(self) -> dict[str, Any]:
        """JSON schema for arguments validation."""
        pass

    @abstractmethod
    async def execute(self, arguments: dict[str, Any]) -> dict[str, Any]:
        """Execute the tool logic.

        Args:
            arguments: Validated arguments (with defaults applied)

        Returns:
            Tool execution result as a dict.

        Raises:
            ExecutionError: If execution fails
        """
        pass

    async def handle(self, arguments: dict[str, Any]) -> str:
        """Handle tool call with validation and error handling.

        Args:
            arguments: Raw arguments from MCP

        Returns:
            JSON string of the result
        """
        try:
            # 1. Validate arguments
            logger.info(f"[{self.tool_name}] Validating arguments...")
            validated_args = validate_arguments(arguments, self.argument_schema)

            # 2. Execute tool logic
            logger.info(f"[{self.tool_name}] Executing...")
            result = await self.execute(validated_args)

            # 3. Add success flag and return formatted result
            result["success"] = True
            logger.info(f"[{self.tool_name}] Success")
            return json.dumps(result, indent=2)

        except ValidationError as e:
            logger.error(f"[{self.tool_name}] Validation error: {e}")
            return format_error_response(tool_name=self.tool_name, error_type="ValidationError", error_message=str(e))
        except ExecutionError as e:
            logger.error(f"[{self.tool_name}] Execution error: {e}")
            return format_error_response(
                tool_name=self.tool_name,
                error_type="ExecutionError",
                error_message=str(e),
                details=e.details if hasattr(e, "details") else None,
            )
        except Exception as e:
            logger.error(f"[{self.tool_name}] Unexpected error: {e}")
            logger.error(traceback.format_exc())
            return format_error_response(
                tool_name=self.tool_name,
                error_type="UnexpectedError",
                error_message=str(e),
                traceback=traceback.format_exc(),
            )
__SPECULAR_FILE_END__
cat > 'tools/spec_analyzer/src/spec_mcp/handlers/vav_handler.py' <<'__SPECULAR_FILE_END__'
"""Handler for Variable Assignment Validation (VAV) tool."""

import os
import re
import subprocess
from typing import Any

from ..utils.errors import ExecutionError
from ..utils.logger import logger
from .base import BaseHandler


class VAVHandler(BaseHandler):
    """Handler for run_vav_analysis tool.

    This tool validates TLA+ specs for variable assignment issues:
    - MISSING: A variable is not assigned in some branch
    - DUPLICATE: A variable is assigned multiple times in the same path
    """

    @property
    def tool_name(self) -> str:
        return "run_vav_analysis"

    @property
    def argument_schema(self) -> dict[str, Any]:
        return {
            "type": "object",
            "properties": {
                "spec_file": {"type": "string", "description": "Path to TLA+ spec file (absolute path)"},
                "timeout": {"type": "integer", "description": "Timeout in seconds (default: 60)", "default": 60},
                "debug": {"type": "boolean", "description": "Enable debug output (default: false)", "default": False},
            },
            "required": ["spec_file"],
        }

    async def execute(self, arguments: dict[str, Any]) -> dict[str, Any]:
        """Run VAV analysis on a TLA+ spec.

        Args:
            arguments: Validated arguments

        Returns:
            Dict with analysis result:
            - issues: List of issues found
            - issue_count: Total number of issues
            - summary: Human-readable summary
            - raw_output: Raw output from the tool

        Raises:
            ExecutionError: If analysis fails to run
        """
        spec_file = arguments["spec_file"]
        timeout = arguments.get("timeout", 60)
        debug = arguments.get("debug", False)

        # Validate spec file exists
        if not os.path.exists(spec_file):
            raise ExecutionError(f"Spec file not found: {spec_file}", details={"spec_file": spec_file, "exists": False})

        # Find CFA jar
        cfa_jar = self._find_cfa_jar()
        if not cfa_jar:
            raise ExecutionError(
                "CFA tool JAR not found. Please ensure the CFA tool is built.",
                details={"searched_paths": self._get_search_paths()},
            )

        # Find TLA tools jar (needed for SANY parser)
        tla_jar = self._find_tla_jar()
        if not tla_jar:
            raise ExecutionError("TLA+ tools JAR not found.", details={"searched_paths": self._get_tla_search_paths()})

        # Build command
        # The CFA tool expects: input.tla output.tla --algorithm vav
        output_file = "/tmp/vav_output.tla"
        cmd = [
            "java",
            "-cp",
            f"{cfa_jar}:{tla_jar}",
            "CFG.SANYTransformerCli",
            spec_file,
            output_file,
            "--algorithm",
            "vav",
        ]

        if debug:
            cmd.append("--debug")

        logger.info(f"Running VAV analysis: {' '.join(cmd)}")

        try:
            result = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)

            output = result.stdout + result.stderr
            logger.info(f"VAV output:\n{output}")

            # Parse the output to extract issues
            issues = self._parse_vav_output(output)

            return {
                "issues": issues,
                "issue_count": len(issues),
                "summary": self._generate_summary(issues),
                "raw_output": output,
                "spec_file": spec_file,
            }

        except subprocess.TimeoutExpired as e:
            raise ExecutionError(
                f"VAV analysis timed out after {timeout} seconds", details={"spec_file": spec_file, "timeout": timeout}
            ) from e
        except FileNotFoundError as e:
            raise ExecutionError(
                "Java not found. Please ensure Java is installed and in PATH", details={"command": "java"}
            ) from e
        except Exception as e:
            raise ExecutionError(f"Failed to run VAV analysis: {e}", details={"error": str(e)}) from e

    def _find_cfa_jar(self) -> str:
        """Find the CFA tool JAR file."""
        for path in self._get_search_paths():
            if os.path.exists(path):
                return path
        return None

    def _get_search_paths(self) -> list[str]:
        """Get list of paths to search for CFA JAR."""
        specular_root = os.environ.get("SPECULAR_ROOT")
        if not specular_root:
            # Calculate relative to this file
            this_file = os.path.abspath(__file__)
            handlers_dir = os.path.dirname(this_file)
            spec_mcp_dir = os.path.dirname(handlers_dir)
            src_dir = os.path.dirname(spec_mcp_dir)
            tool_dir = os.path.dirname(src_dir)
            tools_dir = os.path.dirname(tool_dir)
            specular_root = os.path.dirname(tools_dir)

        return [
            os.path.join(
                specular_root, "tools", "cfa", "target", "tlaplus-parser-1.0-SNAPSHOT-jar-with-dependencies.jar"
            ),
            os.path.join(specular_root, "tools", "cfa", "target", "tlaplus-parser-1.0-SNAPSHOT.jar"),
        ]

    def _find_tla_jar(self) -> str:
        """Find the TLA+ tools JAR file."""
        for path in self._get_tla_search_paths():
            if os.path.exists(path):
                return path
        return None

    def _get_tla_search_paths(self) -> list[str]:
        """Get list of paths to search for TLA JAR."""
        specular_root = os.environ.get("SPECULAR_ROOT")
        if not specular_root:
            this_file = os.path.abspath(__file__)
            handlers_dir = os.path.dirname(this_file)
            spec_mcp_dir = os.path.dirname(handlers_dir)
            src_dir = os.path.dirname(spec_mcp_dir)
            tool_dir = os.path.dirname(src_dir)
            tools_dir = os.path.dirname(tool_dir)
            specular_root = os.path.dirname(tools_dir)

        return [
            os.path.join(specular_root, "lib", "tla2tools.jar"),
        ]

    def _parse_vav_output(self, output: str) -> list[dict[str, Any]]:
        """Parse VAV output to extract issues.

        Args:
            output: Raw output from VAV tool

        Returns:
            List of issue dictionaries
        """
        issues = []

        # Pattern for MISSING issues
        # [MISSING] FuncName branch N: Variables not assigned: [var1, var2]
        #   Path: ...
        missing_pattern = re.compile(
            r"\[MISSING\]\s+(\w+)(?:\s+branch\s+(\d+))?:\s*"
            r"(?:Variables not assigned|Branch missing variables):\s*\[([^\]]+)\]\s*"
            r"(?:\n\s*Path:\s*(.+))?",
            re.MULTILINE,
        )

        for match in missing_pattern.finditer(output):
            func_name = match.group(1)
            branch = match.group(2)
            variables = [v.strip() for v in match.group(3).split(",")]
            path = match.group(4).strip() if match.group(4) else None

            issue = {
                "type": "MISSING",
                "function": func_name,
                "variables": variables,
                "message": f"Variables {variables} not assigned in {func_name}",
            }
            if branch:
                issue["branch"] = int(branch)
                issue["message"] = f"Variables {variables} not assigned in {func_name} branch {branch}"
            if path:
                issue["path"] = path

            issues.append(issue)

        # Pattern for DUPLICATE issues
        # [DUPLICATE] FuncName: Variable 'var' assigned multiple times
        #   First: ...
        #   Second: ...
        duplicate_pattern = re.compile(
            r"\[DUPLICATE\]\s+(\w+):\s*Variable\s+\'(\w+)\'\s+assigned multiple times\s*"
            r"(?:\n\s*First:\s*(.+))?\s*"
            r"(?:\n\s*Second:\s*(.+))?",
            re.MULTILINE,
        )

        for match in duplicate_pattern.finditer(output):
            func_name = match.group(1)
            variable = match.group(2)
            first_loc = match.group(3).strip() if match.group(3) else None
            second_loc = match.group(4).strip() if match.group(4) else None

            issue = {
                "type": "DUPLICATE",
                "function": func_name,
                "variable": variable,
                "message": f"Variable '{variable}' assigned multiple times in {func_name}",
            }
            if first_loc:
                issue["first_assignment"] = first_loc
            if second_loc:
                issue["second_assignment"] = second_loc

            issues.append(issue)

        return issues

    def _generate_summary(self, issues: list[dict[str, Any]]) -> str:
        """Generate a human-readable summary of issues.

        Args:
            issues: List of issues

        Returns:
            Summary string
        """
        if not issues:
            return "No variable assignment issues found. All variables are assigned exactly once in each branch."

        missing_count = sum(1 for i in issues if i["type"] == "MISSING")
        duplicate_count = sum(1 for i in issues if i["type"] == "DUPLICATE")

        parts = []
        if missing_count > 0:
            parts.append(f"{missing_count} MISSING variable(s)")
        if duplicate_count > 0:
            parts.append(f"{duplicate_count} DUPLICATE assignment(s)")

        summary = f"Found {len(issues)} issue(s): " + ", ".join(parts)

        # Add details about affected functions
        affected_funcs = set(i["function"] for i in issues)
        summary += f"\nAffected functions: {', '.join(sorted(affected_funcs))}"

        return summary
__SPECULAR_FILE_END__
cat > 'tools/spec_analyzer/src/spec_mcp/mcp_server.py' <<'__SPECULAR_FILE_END__'
"""TLA+ Spec Analyzer MCP Server."""

from mcp import types
from mcp.server import Server
from mcp.server.stdio import stdio_server

from .utils.logger import logger, setup_logging


class SpecAnalyzerMCPServer:
    """MCP Server for TLA+ Spec Analyzer.

    This server exposes TLA+ spec analysis capabilities as MCP tools.
    Currently supports:
    - VAV (Variable Assignment Validation): Check for missing/duplicate variable assignments
    """

    def __init__(self):
        """Initialize the MCP server."""
        # Initialize logging
        setup_logging()

        self.server = Server("tla-spec-analyzer")
        self.handlers = {}
        self._register_tools()

    def _register_tools(self):
        """Register all MCP tools."""
        from .handlers.vav_handler import VAVHandler

        # Initialize handlers
        self.handlers = {
            "run_vav_analysis": VAVHandler(),
        }

        # Register list_tools handler
        @self.server.list_tools()
        async def list_tools() -> list[types.Tool]:
            """List available tools."""
            return [
                types.Tool(
                    name="run_vav_analysis",
                    description=(
                        "Run Variable Assignment Validation (VAV) on a TLA+ spec. "
                        "Checks for two types of issues:\n"
                        "1. MISSING: A variable is not assigned in some branch of an action\n"
                        "2. DUPLICATE: A variable is assigned multiple times in the same execution path\n\n"
                        "Use this tool to validate that TLA+ actions correctly assign all state variables "
                        "exactly once in each branch. This helps catch common spec bugs where variables "
                        "are forgotten in some IF/CASE branches or accidentally assigned twice."
                    ),
                    inputSchema={
                        "type": "object",
                        "properties": {
                            "spec_file": {"type": "string", "description": "Path to TLA+ spec file (absolute path)"},
                            "timeout": {"type": "integer", "description": "Timeout in seconds (default: 60)"},
                            "debug": {"type": "boolean", "description": "Enable debug output (default: false)"},
                        },
                        "required": ["spec_file"],
                    },
                )
            ]

        # Register call_tool handler
        @self.server.call_tool()
        async def call_tool(name: str, arguments: dict) -> list[types.TextContent]:
            """Handle tool calls."""
            logger.info(f"========== MCP TOOL CALLED: {name} ==========")
            logger.info(f"Arguments: {arguments}")

            # Force flush to ensure log is written immediately
            for handler in logger.handlers:
                handler.flush()

            if name not in self.handlers:
                error_msg = f"Unknown tool: {name}"
                logger.error(error_msg)
                return [types.TextContent(type="text", text=f'{{"success": false, "error": "{error_msg}"}}')]

            # Call the handler
            handler = self.handlers[name]
            result = await handler.handle(arguments)

            logger.info(f"Handler returned result, length: {len(result)} chars")

            # Force flush before return
            for h in logger.handlers:
                h.flush()

            return [types.TextContent(type="text", text=result)]

    async def run(self):
        """Run the MCP server using stdio transport."""
        logger.info("Starting TLA+ Spec Analyzer MCP Server...")
        logger.info(f"Registered {len(self.handlers)} tools")

        async with stdio_server() as (read_stream, write_stream):
            await self.server.run(read_stream, write_stream, self.server.create_initialization_options())
__SPECULAR_FILE_END__
cat > 'tools/spec_analyzer/src/spec_mcp/utils/__init__.py' <<'__SPECULAR_FILE_END__'
"""Utility modules."""
__SPECULAR_FILE_END__
cat > 'tools/spec_analyzer/src/spec_mcp/utils/errors.py' <<'__SPECULAR_FILE_END__'
"""Custom exceptions for MCP server."""


class MCPError(Exception):
    """Base exception for MCP errors."""

    pass


class ValidationError(MCPError):
    """Argument validation error."""

    pass


class ExecutionError(MCPError):
    """Tool execution error."""

    def __init__(self, message: str, details: dict = None):
        super().__init__(message)
        self.details = details or {}
__SPECULAR_FILE_END__
cat > 'tools/spec_analyzer/src/spec_mcp/utils/formatters.py' <<'__SPECULAR_FILE_END__'
"""Response formatting utilities."""

import json
from typing import Any


def format_error_response(tool_name: str, error_type: str, error_message: str, **kwargs) -> str:
    """Format error response as JSON string.

    Args:
        tool_name: Name of the tool that failed
        error_type: Type of error (ValidationError, ExecutionError, etc.)
        error_message: Error message
        **kwargs: Additional fields to include in response

    Returns:
        JSON string of error response
    """
    result = {"success": False, "tool": tool_name, "error_type": error_type, "error_message": error_message}
    result.update(kwargs)
    return json.dumps(result, indent=2)


def format_success_response(data: dict[str, Any]) -> str:
    """Format success response as JSON string.

    Args:
        data: Response data

    Returns:
        JSON string of success response
    """
    result = {"success": True}
    result.update(data)
    return json.dumps(result, indent=2)
__SPECULAR_FILE_END__
cat > 'tools/spec_analyzer/src/spec_mcp/utils/logger.py' <<'__SPECULAR_FILE_END__'
"""Logging utilities for MCP server.

This module provides centralized logging configuration, ensuring that:
1. Logs are persisted to files with rotation.
2. No logs leak to stdout (which corrupts MCP protocol).
3. Logs are formatted consistently with timestamps and context.
"""

import logging
import logging.handlers
import os
import sys

# Default log directory
DEFAULT_LOG_DIR = os.path.join(os.path.expanduser("~"), ".specular", "logs", "spec_analyzer")


def setup_logging(
    name: str = "spec-analyzer-mcp", log_dir: str = DEFAULT_LOG_DIR, level: int = logging.INFO
) -> logging.Logger:
    """Configure and return the root logger.

    Args:
        name: Logger name.
        log_dir: Directory to store log files.
        level: Logging level.

    Returns:
        Configured logger instance.
    """
    # Create log directory
    os.makedirs(log_dir, exist_ok=True)
    log_file = os.path.join(log_dir, "mcp_server.log")

    # Get root logger
    root_logger = logging.getLogger()
    root_logger.setLevel(level)

    # Remove existing handlers to avoid duplication
    if root_logger.hasHandlers():
        root_logger.handlers.clear()

    # Formatter
    formatter = logging.Formatter("[%(asctime)s] [%(levelname)s] [%(name)s] [%(threadName)s] %(message)s")

    # 1. Rotating File Handler
    # Max size 10MB, keep 5 backups
    file_handler = logging.handlers.RotatingFileHandler(
        log_file, maxBytes=10 * 1024 * 1024, backupCount=5, encoding="utf-8"
    )
    file_handler.setFormatter(formatter)
    file_handler.setLevel(level)
    root_logger.addHandler(file_handler)

    # 2. Stderr Handler
    # Strictly use stderr to avoid polluting stdout (MCP channel)
    stderr_handler = logging.StreamHandler(sys.stderr)
    stderr_handler.setFormatter(formatter)
    stderr_handler.setLevel(level)
    root_logger.addHandler(stderr_handler)

    # Log startup info
    log = logging.getLogger(name)
    log.info(f"Logging initialized. Writing to {log_file}")
    log.info(f"Log level: {logging.getLevelName(level)}")

    return log


# Initialize a default logger instance for modules that import 'logger' directly
logger = logging.getLogger("spec-analyzer-mcp")
__SPECULAR_FILE_END__
cat > 'tools/spec_analyzer/src/spec_mcp/utils/validators.py' <<'__SPECULAR_FILE_END__'
"""Argument validation utilities."""

from typing import Any

import jsonschema

from .errors import ValidationError


def validate_arguments(arguments: dict[str, Any], schema: dict[str, Any]) -> dict[str, Any]:
    """Validate arguments against JSON schema.

    Args:
        arguments: Arguments to validate
        schema: JSON schema

    Returns:
        Validated arguments (with defaults applied)

    Raises:
        ValidationError: If validation fails
    """
    try:
        # Validate against schema
        jsonschema.validate(instance=arguments, schema=schema)

        # Apply defaults
        validated = _apply_defaults(arguments, schema)

        return validated

    except jsonschema.ValidationError as e:
        raise ValidationError(f"Invalid arguments: {e.message}") from e
    except jsonschema.SchemaError as e:
        raise ValidationError(f"Invalid schema: {e.message}") from e


def _apply_defaults(arguments: dict[str, Any], schema: dict[str, Any]) -> dict[str, Any]:
    """Apply default values from schema to arguments.

    Args:
        arguments: Input arguments
        schema: JSON schema with defaults

    Returns:
        Arguments with defaults applied
    """
    result = arguments.copy()

    if "properties" in schema:
        for prop_name, prop_schema in schema["properties"].items():
            if prop_name not in result and "default" in prop_schema:
                result[prop_name] = prop_schema["default"]

    return result
__SPECULAR_FILE_END__
cat > 'tools/tlc_tools/README.md' <<'__SPECULAR_FILE_END__'
# TLC task tools

After `specular setup`, these tools are available to all supported agents in one-shot and incremental runs.

- `start_tlc(work_dir, spec_file, config_file, options)` starts TLC model checking or simulation and returns a task ID and log paths. Pass existing wrapper flags as an argument list in `options`.
- `wait_tlc(task_ids, timeout_seconds=3600, mode="any")` waits up to one hour for any listed task to finish. Use `mode="all"` to wait for all tasks. Reuse the same IDs to continue waiting.

Task records, logs and exit codes are saved under `.tlc-tasks/jobs/` in the run's working directory.

## Tests

```bash
uv run pytest tests/unit/test_tlc_tasks.py -q
```
__SPECULAR_FILE_END__
cat > 'tools/tlc_tools/mcp_server.py' <<'__SPECULAR_FILE_END__'
#!/usr/bin/env python3
"""TLC startup and blocking waits for Specular Agent clients."""

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "src"))

from mcp.server.fastmcp import FastMCP

from specular.tlc_tasks import START_DESCRIPTION, WAIT_DESCRIPTION, start_tlc, wait_tlc

server = FastMCP("specular_tlc")
server.tool(description=START_DESCRIPTION)(start_tlc)
server.tool(description=WAIT_DESCRIPTION)(wait_tlc)

if __name__ == "__main__":
    server.run()
__SPECULAR_FILE_END__
cat > 'tools/tlc_tools/pi-extension.js' <<'__SPECULAR_FILE_END__'
import { execFile } from "node:child_process";
import { fileURLToPath } from "node:url";

export default function (pi) {
  const python = process.env.SPECULAR_TLC_TOOL_PYTHON;
  if (!python) return;
  const script = fileURLToPath(new URL("../../src/specular/tlc_tasks.py", import.meta.url));
  const definitions = [
    {
      name: "start_tlc",
      description: "Start resource-budgeted TLC model checking or simulation. Prefer this over shell java commands. Pass work_dir, spec_file, config_file and wrapper options: -m heap, -M offheap, -w workers, -t minutes; -S -n traces -p depth for simulation. Follow the returned waiting instructions.",
      properties: {
        work_dir: { type: "string" }, spec_file: { type: "string" }, config_file: { type: "string" },
        options: { type: "array", items: { type: "string" } },
      },
      required: ["work_dir", "spec_file", "config_file"],
    },
    {
      name: "wait_tlc",
      description: "Wait inside the tool for TLC tasks, without repeated shell/log polling. Default: up to one hour, returning when any task finishes. Timeout/cancellation stops only waiting, not TLC. Reuse the same task IDs. Process exit is not a verification verdict; inspect evidence.",
      properties: {
        task_ids: { type: "array", items: { type: "string" }, minItems: 1 },
        timeout_seconds: { type: "integer", minimum: 0, maximum: 3600 },
        mode: { type: "string", enum: ["any", "all"] },
      },
      required: ["task_ids"],
    },
  ];
  for (const definition of definitions) {
    pi.registerTool({
      name: definition.name,
      label: definition.name,
      description: definition.description,
      parameters: { type: "object", properties: definition.properties, required: definition.required, additionalProperties: false },
      async execute(_id, params, signal) {
        const output = await new Promise((resolve, reject) => {
          execFile(python, [script, definition.name, JSON.stringify(params)], { signal, encoding: "utf8" }, (error, stdout) => {
            if (error) reject(error);
            else resolve(stdout);
          });
        });
        return { content: [{ type: "text", text: output }], details: {} };
      },
    });
  }
}
__SPECULAR_FILE_END__
cat > 'tools/tlc_tools/requirements.txt' <<'__SPECULAR_FILE_END__'
mcp>=1.28.1,<2
__SPECULAR_FILE_END__
cat > 'tools/trace_debugger/README.md' <<'__SPECULAR_FILE_END__'
# TLA+ Trace Debugger - Systematic Debugging for TLA+ Trace Validation Failures

A comprehensive debugging toolkit for diagnosing TLA+ trace validation failures using the TLC debugger and Debug Adapter Protocol (DAP). This tool enables AI agents and developers to systematically identify and fix trace validation issues through breakpoint statistics, variable inspection, and expression evaluation.

## Table of Contents
- [Overview](#overview)
- [Features](#features)
- [Installation](#installation)
- [Quick Start](#quick-start)
- [Tools Reference](#tools-reference)
- [Debug Best Practices](#debug-best-practices)
- [Examples](#examples)
- [Requirements](#requirements)

## Overview

The TLA+ Trace Debugger provides a systematic approach to debugging trace validation failures. When TLC reports "N states generated" and stops, it means validation failed at TraceLog[N]. This tool helps you pinpoint exactly which condition failed and why, using breakpoint statistics and variable inspection.

**Key Capabilities:**
- Set conditional breakpoints in TLA+ specs
- Collect statistics on which breakpoints were hit (and how many times)
- Evaluate TLA+ expressions at breakpoints
- Inspect variable values during execution
- Quick syntax validation
- Trace file information retrieval

## Features

### Tools

| Tool | Description | Required Parameters | Optional Parameters | Example Request |
|------|-------------|---------------------|---------------------|-----------------|
| **run_trace_validation** | Run TLC trace validation directly (without debugger). Returns concise feedback: success, trace mismatch with debugging suggestion, or error. **Use this first** before debugging. | `spec_file` (string): TLA+ spec file name<br>`config_file` (string): TLC config file name<br>`trace_file` (string): Trace file path (relative or absolute)<br>`work_dir` (string): Working directory (absolute path) | `timeout` (integer, default: 300): Timeout in seconds<br>`tla_jar` (string): Path to tla2tools.jar<br>`community_jar` (string): Path to CommunityModules-deps.jar<br>`include_last_state` (boolean, default: false): Include full last matched state (rarely needed) | Quick validation check before detailed debugging |
| **run_trace_debugging** | Run trace validation with breakpoints and collect hit statistics. This is the core debugging tool. | `spec_file` (string): TLA+ spec file name<br>`config_file` (string): TLC config file name<br>`trace_file` (string): Trace file path (relative or absolute)<br>`work_dir` (string): Working directory (absolute path)<br>`breakpoints` (array): List of breakpoint objects | `timeout` (integer, default: 300): Timeout in seconds<br>`tla_jar` (string): Path to tla2tools.jar<br>`community_jar` (string): Path to CommunityModules-deps.jar<br>`host` (string, default: "127.0.0.1"): DAP server host<br>`port` (integer, default: 4712): DAP server port<br>`evaluate` (object): Expression evaluation config<br>`collect_variables` (object): Variable collection config | Run validation with breakpoints at lines 522, 489, 323 with condition `TLCGet("level") = 29` to debug trace line 29 |
| **validate_spec_syntax** | Validate TLA+ spec syntax without running full trace validation. Fast syntax check. | `spec_file` (string): TLA+ spec file name<br>`config_file` (string): TLC config file name<br>`work_dir` (string): Working directory (absolute path) | `tla_jar` (string): Path to tla2tools.jar | Validate syntax of Traceetcdraft_progress.tla before running full validation |
| **get_trace_info** | Get basic information about a trace file (line count, size, first/last lines) without running TLC. | `trace_file` (string): Path to trace file (absolute or relative) | None | Check how many lines are in the trace file to understand validation scope |

### Breakpoint Object Schema

Each breakpoint in the `breakpoints` array must have:

| Field | Type | Required | Description |
|-------|------|----------|-------------|
| `line` | integer | **Yes** | Line number for the breakpoint |
| `file` | string | No | Source file name (defaults to spec_file if not specified) |
| `condition` | string | No | TLA+ expression to conditionally trigger breakpoint (e.g., `TLCGet("level") = 29`) |
| `description` | string | No | Human-readable description for reporting |

**Example breakpoint:**
```json
{
  "line": 522,
  "file": "Traceetcdraft_progress.tla",
  "condition": "TLCGet(\"level\") = 29",
  "description": "TraceNext entry point"
}
```

### Evaluate Object Schema (Optional)

Used with `run_trace_debugging` to evaluate expressions when a specific breakpoint is hit:

| Field | Type | Required | Description |
|-------|------|----------|-------------|
| `breakpoint_line` | integer | **Yes** | Line number of the breakpoint where evaluation happens |
| `breakpoint_file` | string | No | File name (optional, matches any if not specified) |
| `expressions` | array of strings | **Yes** | List of TLA+ expressions to evaluate |

**Example:**
```json
{
  "breakpoint_line": 323,
  "breakpoint_file": "Traceetcdraft_progress.tla",
  "expressions": ["l", "i", "j", "logline.event.msg.type"]
}
```

### Collect Variables Object Schema (Optional)

Used with `run_trace_debugging` to collect variable values when a specific breakpoint is hit:

| Field | Type | Required | Description |
|-------|------|----------|-------------|
| `breakpoint_line` | integer | **Yes** | Line number of the breakpoint where collection happens |
| `breakpoint_file` | string | No | File name (optional, matches any if not specified) |
| `variables` | array of strings | **Yes** | List of variable names or expressions to collect |
| `max_samples` | integer | No | Maximum number of samples to collect (default: 10) |

**Example:**
```json
{
  "breakpoint_line": 327,
  "variables": ["i", "j", "state[i].currentTerm", "logline.event.msg.index"],
  "max_samples": 5
}
```

### Tool Responses

#### run_trace_validation Response

**Success:**
```json
{
  "status": "success",
  "states_generated": 40,
  "message": "Trace validation passed",
  "success": true
}
```

**Trace Mismatch:**
```json
{
  "status": "trace_mismatch",
  "last_state_number": 112,
  "failed_trace_line": 107,
  "states_generated": 116,
  "suggestion": "Trace validation failed at trace line 107. Use run_trace_debugging with breakpoint condition 'TLCGet(\"level\") = 112' to debug.",
  "success": true
}
```

*Note: Set `include_last_state=true` to include full `last_state` content. Rarely needed since it's the last successful match, not the failure point.*

**Error:**
```json
{
  "status": "error",
  "message": "TLC reported an error",
  "raw_output": "... full TLC output ...",
  "success": true
}
```

#### run_trace_debugging Response

```json
{
  "statistics": {
    "total_hits": 150,
    "breakpoints": [
      {
        "file": "Traceetcdraft_progress.tla",
        "line": 522,
        "description": "TraceNext entry",
        "hit_count": 100,
        "was_hit": true
      },
      {
        "file": "Traceetcdraft_progress.tla",
        "line": 327,
        "description": "AppendEntries call",
        "hit_count": 0,
        "was_hit": false
      }
    ],
    "never_hit": [
      {
        "file": "Traceetcdraft_progress.tla",
        "line": 327,
        "description": "AppendEntries call"
      }
    ]
  },
  "execution_time": 45.2,
  "evaluated_expressions": [
    {
      "expression": "l",
      "result": "29",
      "file": "Traceetcdraft_progress.tla",
      "line": 323
    }
  ],
  "collected_variables": [
    {
      "sample_index": 0,
      "file": "Traceetcdraft_progress.tla",
      "line": 327,
      "variables": {
        "i": "1",
        "j": "2",
        "state[i].currentTerm": "3"
      }
    }
  ]
}
```

#### validate_spec_syntax Response

```json
{
  "syntax_valid": false,
  "output": "Error: Unknown operator: AppendEntriesx\n...",
  "errors": [
    "Error: Unknown operator: AppendEntriesx at line 327"
  ],
  "spec_file": "Traceetcdraft_progress.tla",
  "config_file": "Traceetcdraft_progress.cfg",
  "work_dir": "/path/to/spec"
}
```

#### get_trace_info Response

```json
{
  "line_count": 100,
  "file_size_bytes": 45678,
  "first_lines": [
    "{\"event\": \"Init\", ...}",
    "{\"event\": \"SendAppendEntriesRequest\", ...}",
    "..."
  ],
  "last_lines": [
    "{\"event\": \"HandleAppendEntriesResponse\", ...}",
    "..."
  ],
  "trace_file": "/path/to/trace.ndjson"
}
```

## Debug Best Practices

The TLA+ Trace Debugger follows systematic debugging practices based on the **layered debugging methodology** (from coarse-grained to fine-grained localization).

**For AI Agents:** See the [Agent Skill](skills/tla-trace-workflow/SKILL.md) for structured guidance on the complete workflow (Validation → Debugging → Fix).

### Core Debugging Methodology

#### 1. Understand the Failure Context

**Before setting any breakpoints, understand WHAT failed:**

- TLC reports "N states generated" means validation **failed at TraceLog[N]** (not N+1)
- Variable `l=N` means "currently validating TraceLog[N]"
- Use `get_trace_info` to check trace file size and content
- Read TraceLog[N] to understand what event should be validated

**Example:**
```
TLC Output: "29 states generated, 0 states left on queue"
→ This means: Failed to validate TraceLog[29]
→ Current state: l=29
→ Next step: Find which action/condition failed for this trace line
```

#### 2. Start with Entry Points (Coarse-Grained Localization)

**Set breakpoints at major branch points to identify which path the execution takes:**

- Set breakpoints at the top-level action (e.g., `TraceNext`) and all major branches
- **Always use conditional breakpoints** with `TLCGet("level") = N` to focus on the failing trace line
- Use `TLCGet("level")` instead of `l` because it works in all contexts (even in base spec files where `l` may not be in scope)
- Examine hit counts to see which branches were attempted and which succeeded

**Why use `TLCGet("level") = N` instead of `l = N`?**
- `l` is only defined in the Trace wrapper spec (e.g., `Traceetcdraft_progress.tla`)
- When breakpoints are in the base spec (e.g., `etcdraft_progress.tla`), `l` may not be in scope
- `TLCGet("level")` is a TLC built-in function, accessible everywhere
- During validation of TraceLog[N] (when l=N), `TLCGet("level") = N`

**Example:**
```json
{
  "breakpoints": [
    {
      "line": 522,
      "condition": "TLCGet(\"level\") = 29",
      "description": "TraceNext main entry"
    },
    {
      "line": 489,
      "condition": "TLCGet(\"level\") = 29",
      "description": "SendAppendEntriesRequest branch"
    },
    {
      "line": 476,
      "condition": "TLCGet(\"level\") = 29",
      "description": "HandleAppendEntriesResponse branch"
    }
  ]
}
```

**Interpreting Results:**
- Line 522 hit 100 times, Line 489 hit 18 times, Line 476 hit 0 times
- → Execution went through SendAppendEntriesRequest branch
- → Need to debug deeper inside line 489's path

#### 3. Narrow Down to Specific Conditions (Fine-Grained Localization)

**Once you know which branch failed, set breakpoints at each condition in that branch:**

- Set breakpoints at every conjunct (`/\`) in the failing action
- Use the **same condition** (`TLCGet("level") = N`) on all breakpoints
- Analyze hit count **patterns**:
  - **Decreasing hit counts** indicate short-circuit evaluation filtering
  - **First line with 0 hits** is where the failure occurs
  - **If last hit is an action call**, the action was entered but failed internally → debug inside that action

**Example:**
```json
{
  "breakpoints": [
    {
      "line": 323,
      "condition": "TLCGet(\"level\") = 29",
      "description": "LoglineIsMessageEvent check"
    },
    {
      "line": 324,
      "condition": "TLCGet(\"level\") = 29",
      "description": "Message type check"
    },
    {
      "line": 325,
      "condition": "TLCGet(\"level\") = 29",
      "description": "Range check"
    },
    {
      "line": 327,
      "condition": "TLCGet(\"level\") = 29",
      "description": "AppendEntries action call"
    }
  ]
}
```

**Hit Pattern Analysis:**
```
Line 323: 18 hits  → Tried 18 different (i,j,range) combinations
Line 324: 18 hits  → All 18 passed message event check
Line 325: 18 hits  → All 18 passed message type check
Line 327: 1 hit    → AppendEntries was called (entered)
Line 328: 0 hits   → AppendEntries returned FALSE
```

**Conclusion:** AppendEntries action was called but failed internally. Next step: Set breakpoints **inside** AppendEntries.

#### 4. Inspect Variables at Failure Point

**Use `evaluate` or `collect_variables` to understand WHY a condition failed:**

- Evaluate key variables at the last successful breakpoint
- Check if variable values match expectations
- Compare with trace file content (TraceLog[N])

**Example with evaluate:**
```json
{
  "evaluate": {
    "breakpoint_line": 327,
    "expressions": [
      "i",
      "j",
      "logline.event.msg.index",
      "state[i].log",
      "Len(state[i].log)"
    ]
  }
}
```

**Example with collect_variables:**
```json
{
  "collect_variables": {
    "breakpoint_line": 327,
    "variables": ["i", "j", "state[i].currentTerm", "state[j].currentTerm"],
    "max_samples": 5
  }
}
```

#### 5. Iterative Refinement

**Repeat the process:**
- If an action call failed, set breakpoints inside that action
- Use the same conditional breakpoint pattern (`TLCGet("level") = N`)
- Continue until you find the specific condition that evaluates to FALSE
- Verify your hypothesis by inspecting variable values

### Essential Background Knowledge

Before debugging, agents should understand these core concepts (see [background.md](docs/background.md) for details):

- **State Numbering**: TLC states start at 1, not 0
- **Variable `l` Semantics**: `l=N` means "currently validating TraceLog[N]", not "validated N lines"
- **Conjunction Evaluation**: All conditions in `/\` must be TRUE; TLC uses short-circuit evaluation (typically top to bottom)
- **Breakpoint Hit Semantics**: Hitting a breakpoint means "attempting to evaluate", not "condition is TRUE"
- **Action Calls**: Action calls count as "hit" even when they return FALSE; must check inside the action
- **TLCGet("level") Timing**: During validation of TraceLog[N] (l=N), `TLCGet("level") = N`

### Common Pitfalls to Avoid

❌ **WRONG:** Setting breakpoints without conditions → Too many hits, hard to analyze

✅ **CORRECT:** Always use `TLCGet("level") = N` to focus on specific trace line

---

❌ **WRONG:** Using `l = N` in breakpoint conditions for all files

✅ **CORRECT:** Use `TLCGet("level") = N` which works in all contexts

---

❌ **WRONG:** Assuming a breakpoint hit means the condition is TRUE

✅ **CORRECT:** Inspect variable values to verify if conditions are satisfied

---

❌ **WRONG:** Stopping analysis when an action is called (last hit)

✅ **CORRECT:** If last hit is an action call, debug inside that action to find internal failure

---

❌ **WRONG:** Misinterpreting "N states generated" as "validated N lines, failed at N+1"

✅ **CORRECT:** "N states generated" means "failed to validate TraceLog[N]"

### Systematic Debugging Checklist

Before starting:
- [ ] Understand which trace line failed (from TLC output: "N states generated" → TraceLog[N])
- [ ] Read the trace file to see what event TraceLog[N] contains
- [ ] Verify spec syntax is valid using `validate_spec_syntax`

Step 1 - Coarse localization:
- [ ] Set breakpoints at major branches with `TLCGet("level") = N`
- [ ] Run and analyze which branch was taken
- [ ] Identify the specific action that failed

Step 2 - Fine localization:
- [ ] Set breakpoints at each condition inside the failing action
- [ ] Use the same condition `TLCGet("level") = N` on all breakpoints
- [ ] Analyze hit count pattern (decreasing counts show filtering)
- [ ] Find the first line with 0 hits (the failing condition)

Step 3 - Root cause analysis:
- [ ] If last hit is an action call, repeat Step 2 inside that action
- [ ] Use `evaluate` or `collect_variables` to inspect values at failure point
- [ ] Compare variable values with trace file expectations
- [ ] Determine WHY the condition is FALSE (spec bug vs trace bug)

### Fix Phase

After identifying the root cause, you need to fix the issue. **First, classify the error type:**

| Error Type | Description | Fix Strategy |
|------------|-------------|--------------|
| **Inconsistency Error** | Spec is objectively wrong about system behavior | Fix the spec based on system code evidence |
| **Abstraction Gap** | Spec is correct but at different abstraction level | Requires design decision - ask for guidance |

#### Fixing Inconsistency Errors

1. **Read system source code** to understand the actual behavior
2. **Find the corresponding code location** as evidence for your fix
3. **Fix the base spec** (e.g., `etcdraft.tla`) - avoid modifying trace comparison logic (`Trace*.tla`) as this may cause false positives
4. **Verify** with `run_trace_validation`
5. **Document** in `fix_log.md` in the spec directory

#### Handling Abstraction Gaps

When you identify an abstraction gap (spec models behavior at a different level than the system), multiple fix strategies exist:
- Modify spec logic to support system's behavior
- Modify trace comparison logic to bridge the gap
- Modify system instrumentation to change trace generation

**This requires a design decision** about abstraction granularity. Consult with the user before proceeding.

#### fix_log.md Format

Document each fix in `fix_log.md`:

```markdown
## [YYYY-MM-DD] - [Brief Title]

**Trace:** `path/to/trace.ndjson`
**Error Type:** Inconsistency Error / Abstraction Gap

**Issue:**
[Brief description of what was inconsistent]

**Root Cause:**
[What caused the inconsistency - reference system code if applicable]

**Fix:**
[What was changed and why]

**Files Modified:**
- `filename.tla`: [brief description of change]
```

## Installation

### Prerequisites

- **Java 11+**: Required to run TLC
- **Python 3.10+**: Required for the debugger tool
- **TLA+ Tools**: `tla2tools.jar` and `CommunityModules-deps.jar`

### Setup

1. **Install Dependencies:**
   ```bash
   cd tools/trace_debugger
   pip install -r requirements.txt
   ```

2. **Verify TLA+ JAR Files:**
   ```bash
   # Default location: specular/lib/
   ls $SPECULAR_ROOT/lib/tla2tools.jar
   ls $SPECULAR_ROOT/lib/CommunityModules-deps.jar
   ```

   If not present, download from:
   - [TLA+ Tools](https://github.com/tlaplus/tlaplus/releases)
   - [CommunityModules](https://github.com/tlaplus/CommunityModules/releases)

3. **Set Environment Variable (Optional):**
   ```bash
   export SPECULAR_ROOT=/path/to/specular
   ```

## Quick Start

### Example 1: Basic Debugging with Breakpoint Statistics

**Scenario:** TLC reports "29 states generated", need to find why validation failed at TraceLog[29].

```python
import asyncio
from tla_mcp.handlers.trace_debugging import TraceDebuggingHandler

async def debug_trace_line_29():
    handler = TraceDebuggingHandler()

    result = await handler.execute({
        "spec_file": "Traceetcdraft_progress.tla",
        "config_file": "Traceetcdraft_progress.cfg",
        "trace_file": "../traces/confchange_disable_validation.ndjson",
        "work_dir": "/path/to/spec",
        "breakpoints": [
            {
                "line": 522,
                "condition": "TLCGet(\"level\") = 29",
                "description": "TraceNext entry"
            },
            {
                "line": 489,
                "condition": "TLCGet(\"level\") = 29",
                "description": "SendAppendEntriesRequest branch"
            },
            {
                "line": 323,
                "condition": "TLCGet(\"level\") = 29",
                "description": "AppendEntriesIfLogged entry"
            }
        ],
        "timeout": 120
    })

    # Analyze results
    stats = result["statistics"]
    print(f"Total hits: {stats['total_hits']}")
    for bp in stats["breakpoints"]:
        print(f"Line {bp['line']}: {bp['hit_count']} hits - {bp['description']}")

asyncio.run(debug_trace_line_29())
```

### Example 2: Variable Inspection

**Scenario:** Need to understand why AppendEntries fails by inspecting variable values.

```python
result = await handler.execute({
    "spec_file": "Traceetcdraft_progress.tla",
    "config_file": "Traceetcdraft_progress.cfg",
    "trace_file": "../traces/confchange_disable_validation.ndjson",
    "work_dir": "/path/to/spec",
    "breakpoints": [
        {
            "line": 327,
            "condition": "TLCGet(\"level\") = 29",
            "description": "AppendEntries call"
        }
    ],
    "collect_variables": {
        "breakpoint_line": 327,
        "variables": ["i", "j", "state[i].currentTerm", "state[j].currentTerm"],
        "max_samples": 3
    },
    "timeout": 120
})

# Check collected samples
for sample in result["collected_variables"]:
    print(f"Sample {sample['sample_index']}:")
    for var, value in sample["variables"].items():
        print(f"  {var} = {value}")
```

### Example 3: Expression Evaluation

**Scenario:** Evaluate complex expressions to understand state.

```python
result = await handler.execute({
    "spec_file": "Traceetcdraft_progress.tla",
    "config_file": "Traceetcdraft_progress.cfg",
    "trace_file": "../traces/confchange_disable_validation.ndjson",
    "work_dir": "/path/to/spec",
    "breakpoints": [
        {
            "line": 323,
            "condition": "TLCGet(\"level\") = 29",
            "description": "Check point"
        }
    ],
    "evaluate": {
        "breakpoint_line": 323,
        "expressions": [
            "l",
            "logline.event.msg.type",
            "Len(state[i].log)",
            "state[i].log[Len(state[i].log)]"
        ]
    },
    "timeout": 120
})

# Check evaluation results
for eval_result in result["evaluated_expressions"]:
    print(f"{eval_result['expression']} = {eval_result['result']}")
```

## Examples

The `examples/demo/` directory contains complete demonstrations:

1. **coarse_grained_localization.py**: Shows how to identify which major branch failed
2. **fine_grained_localization.py**: Shows how to narrow down to specific failing condition
3. **variable_inspection.py**: Shows how to inspect variables and evaluate expressions

## Requirements

### System Requirements

- **Operating System**: Linux, macOS, Windows (with WSL recommended)
- **Memory**: 4GB+ RAM (for TLC model checking)
- **Disk Space**: 1GB for tools and temporary files

### Software Requirements

- **Java**: JDK 11 or higher
- **Python**: 3.10 or higher
- **TLA+ Tools**: tla2tools.jar (version 1.7.1+)
- **CommunityModules**: CommunityModules-deps.jar (for JSON support)

### Python Dependencies

See `requirements.txt`:
```
# Core dependencies are minimal - mainly for MCP server integration
```

## Documentation

**For AI Agents:**
- **[SKILL.md](skills/tla-trace-workflow/SKILL.md)**: Core concepts and workflow overview
- **[validation.md](skills/tla-trace-workflow/references/validation.md)**: Phase 1 - Trace validation guidance
- **[debugging.md](skills/tla-trace-workflow/references/debugging.md)**: Phase 2 - Debugging methodology
- **[fix.md](skills/tla-trace-workflow/references/fix.md)**: Phase 3 - Fix strategies and documentation

## Architecture

The trace debugger consists of three main components:

1. **TLC Executor** (`executor/tlc_process.py`): Manages TLC process with debugger enabled
2. **DAP Client** (`client/dap_client.py`): Implements Debug Adapter Protocol client
3. **Debug Session** (`debugger/session.py`): High-level API for debugging sessions
4. **MCP Handlers** (`tla_mcp/handlers/`): Tool handlers for MCP server integration

## Troubleshooting

### Issue: "Failed to connect DAP client"

**Symptoms:** Debugger cannot connect to TLC

**Solutions:**
- Verify TLC started with debugger enabled (check for "Debugger is listening" message)
- Ensure port 4712 (default) is not in use
- Check firewall settings

### Issue: "Breakpoint never hit"

**Symptoms:** All breakpoints show 0 hits

**Solutions:**
- Verify the condition is correct (e.g., `TLCGet("level") = 29` matches the failing trace line)
- Check if the line number is correct (corresponds to actual TLA+ code, not comments)
- Ensure the file name matches (use `TLCGet("level")` instead of `l` to avoid scope issues)

### Issue: "Timeout after 300 seconds"

**Symptoms:** Validation times out before completion

**Solutions:**
- Increase timeout parameter
- Reduce number of breakpoints
- Use conditional breakpoints to limit hits
- Check if TLC is stuck (memory issues)


## Contributing

Contributions are welcome! Please see the main repository's contributing guidelines.
__SPECULAR_FILE_END__
cat > 'tools/trace_debugger/mcp_server.py' <<'__SPECULAR_FILE_END__'
#!/usr/bin/env python3
"""TLA+ Trace Debugger MCP Server - Entry point.

This script starts the MCP server that exposes TLA+ trace debugging
capabilities to AI agents via the Model Context Protocol.

Usage:
    python mcp_server.py [--log-level LEVEL]

    or add to your MCP client config:
    {
      "mcpServers": {
        "tla-debugger": {
          "command": "python",
          "args": ["/path/to/mcp_server.py"],
          "env": {}
        }
      }
    }
"""

import argparse
import asyncio
import os
import sys

# Add src to path
sys.path.insert(0, os.path.join(os.path.dirname(__file__), "src"))

from tla_mcp import TLADebuggerMCPServer
from tla_mcp.utils.logger import logger


def parse_args():
    """Parse command line arguments."""
    parser = argparse.ArgumentParser(
        description="TLA+ Trace Debugger MCP Server",
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog="""
Examples:
  # Start server with INFO logging
  python mcp_server.py

  # Start server with DEBUG logging
  python mcp_server.py --log-level DEBUG

  # Use in MCP client config (Claude Desktop, Cline, etc.)
  {
    "mcpServers": {
      "tla-debugger": {
        "command": "python",
        "args": ["/absolute/path/to/mcp_server.py"]
      }
    }
  }
        """,
    )
    parser.add_argument(
        "--log-level",
        choices=["DEBUG", "INFO", "WARNING", "ERROR"],
        default="INFO",
        help="Logging level (default: INFO)",
    )
    return parser.parse_args()


async def main():
    """Main entry point."""
    args = parse_args()

    # Configure logging
    logger.setLevel(args.log_level)

    # Create and run server
    logger.info("=" * 60)
    logger.info("TLA+ Trace Debugger MCP Server")
    logger.info("=" * 60)
    logger.info(f"Log level: {args.log_level}")
    logger.info(f"Working directory: {os.getcwd()}")
    logger.info(f"Python: {sys.version}")
    logger.info("=" * 60)

    server = TLADebuggerMCPServer()

    try:
        await server.run()
    except KeyboardInterrupt:
        logger.info("Server stopped by user")
    except Exception as e:
        logger.error(f"Server error: {e}", exc_info=True)
        sys.exit(1)


if __name__ == "__main__":
    asyncio.run(main())
__SPECULAR_FILE_END__
cat > 'tools/trace_debugger/requirements.txt' <<'__SPECULAR_FILE_END__'
# TLA+ Trace Debugger Dependencies
# Minimal dependencies for running the MCP server and debugging tools

# MCP SDK - required for MCP server functionality
mcp>=1.0.0,<2

# Note: All other dependencies are from Python standard library:
# - socket, json, subprocess, threading, logging, time, os, sys
# - dataclasses, typing, abc, collections
__SPECULAR_FILE_END__
cat > 'tools/trace_debugger/src/__init__.py' <<'__SPECULAR_FILE_END__'
"""TLA+ Trace Validation Debugger."""

from .debugger import (
    Breakpoint,
    BreakpointHit,
    BreakpointStatistics,
    DebugSession,
    check_conditions_at_breakpoint,
    collect_variable_values,
)

__all__ = [
    "DebugSession",
    "Breakpoint",
    "BreakpointHit",
    "BreakpointStatistics",
    "collect_variable_values",
    "check_conditions_at_breakpoint",
]
__SPECULAR_FILE_END__
: > 'tools/trace_debugger/src/client/__init__.py'
cat > 'tools/trace_debugger/src/client/dap_client.py' <<'__SPECULAR_FILE_END__'
import json
import logging
import socket
import time
from collections import deque

logger = logging.getLogger(__name__)


class DAPClient:
    """
    High-performance DAP client with an internal event queue.
    Ensures no events are lost while waiting for responses.
    """

    def __init__(self, host="127.0.0.1", port=4712, timeout=30):
        self.host = host
        self.port = port
        self.timeout = timeout
        self.sock = None
        self.seq = 1
        self.connected = False
        self._buffer = b""
        self.event_queue = deque()
        self.pending_responses = {}

    def connect(self):
        start_time = time.time()
        while time.time() - start_time < self.timeout:
            try:
                self.sock = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
                self.sock.connect((self.host, self.port))
                self.connected = True
                return True
            except ConnectionRefusedError:
                time.sleep(0.5)
        return False

    def disconnect(self):
        if self.sock:
            self.sock.close()
        self.connected = False

    def send(self, type_, command=None, args=None):
        msg = {"seq": self.seq, "type": type_}
        if command:
            msg["command"] = command
        if args:
            msg["arguments"] = args
        body = json.dumps(msg)
        full = f"Content-Length: {len(body)}\r\n\r\n{body}"
        try:
            self.sock.sendall(full.encode("utf-8"))
        except (BrokenPipeError, OSError) as e:
            logger.info(f"Connection lost while sending '{command}': {e}")
            self.connected = False
            return None
        self.seq += 1
        return self.seq - 1

    def _read_once(self, timeout=None):
        """Reads one message and dispatches it to the appropriate queue."""
        if not self.connected:
            return None
        if timeout:
            self.sock.settimeout(timeout)
        else:
            self.sock.settimeout(None)

        try:
            while b"\r\n\r\n" not in self._buffer:
                chunk = self.sock.recv(4096)
                if not chunk:
                    return None
                self._buffer += chunk

            header_part, self._buffer = self._buffer.split(b"\r\n\r\n", 1)
            content_length = 0
            for line in header_part.decode("utf-8").split("\r\n"):
                if line.startswith("Content-Length:"):
                    content_length = int(line.split(":")[1].strip())

            while len(self._buffer) < content_length:
                chunk = self.sock.recv(4096)
                if not chunk:
                    return None
                self._buffer += chunk

            body = self._buffer[:content_length]
            self._buffer = self._buffer[content_length:]
            msg = json.loads(body.decode("utf-8"))

            if msg.get("type") == "event":
                self.event_queue.append(msg)
                # Heartbeat for UI
                if msg.get("event") == "output":
                    pass
            elif msg.get("type") == "response":
                self.pending_responses[msg.get("request_seq")] = msg

            return msg
        except TimeoutError:
            return None
        except Exception:
            self.connected = False
            return None

    def request(self, command, args=None):
        """Synchronous request that processes events while waiting."""
        req_seq = self.send("request", command, args)
        if req_seq is None:
            return None
        start_time = time.time()
        while time.time() - start_time < 10:  # 10s timeout per request
            if req_seq in self.pending_responses:
                return self.pending_responses.pop(req_seq)
            self._read_once(timeout=0.1)
        return None

    def get_event(self):
        """Non-blocking pop from event queue."""
        if self.event_queue:
            return self.event_queue.popleft()
        self._read_once(timeout=0.1)
        return self.event_queue.popleft() if self.event_queue else None
__SPECULAR_FILE_END__
cat > 'tools/trace_debugger/src/debugger/__init__.py' <<'__SPECULAR_FILE_END__'
"""TLA+ Trace Validation Debugger.

This package provides a systematic debugging framework for TLA+ trace validation failures.
It supports agent-driven, layered debugging using breakpoint statistics and variable inspection.

Quick Start:
    >>> from trace_debugger import DebugSession, Breakpoint
    >>>
    >>> session = DebugSession(
    ...     spec_file="Traceetcdraft_progress.tla",
    ...     config_file="Traceetcdraft_progress.cfg",
    ...     trace_file="../traces/confchange_disable_validation.ndjson",
    ...     work_dir="/path/to/spec",
    ... )
    >>>
    >>> session.start()
    >>> session.set_breakpoints(
    ...     [
    ...         Breakpoint(line=522, condition='TLCGet("level") = 29', description="TraceNext entry"),
    ...         Breakpoint(line=489, condition='TLCGet("level") = 29', description="SendAppendEntriesRequest"),
    ...     ]
    ... )
    >>>
    >>> stats = session.run_until_done(timeout=120)
    >>> stats.print_summary()
    >>> session.close()

See Also:
    - docs/background.md: Background knowledge on TLA+ trace validation
    - docs/debugging_guide.md: Systematic debugging methodology
    - docs/TRACE_DEBUGGER_PLAN.md: Implementation design and rationale
    - examples/: Example debugging scripts
"""

import os
import sys

# Add parent directory to path for imports
_src_dir = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
if _src_dir not in sys.path:
    sys.path.insert(0, _src_dir)

from debugger.breakpoint import Breakpoint, BreakpointHit, BreakpointStatistics  # noqa: E402
from debugger.session import DebugSession  # noqa: E402
from debugger.utils import check_conditions_at_breakpoint, collect_variable_values  # noqa: E402

__all__ = [
    # Core classes
    "DebugSession",
    # Breakpoint data structures
    "Breakpoint",
    "BreakpointHit",
    "BreakpointStatistics",
    # Utility functions
    "collect_variable_values",
    "check_conditions_at_breakpoint",
]

__version__ = "0.1.0"
__SPECULAR_FILE_END__
cat > 'tools/trace_debugger/src/debugger/breakpoint.py' <<'__SPECULAR_FILE_END__'
"""Breakpoint data structures and statistics."""

from dataclasses import dataclass, field


@dataclass
class Breakpoint:
    """Represents a source breakpoint.

    Attributes:
        line: Line number for the breakpoint
        file: Source file name (None = use default spec file)
        condition: Optional TLA+ expression to conditionally break
        description: Human-readable description for reporting
    """

    line: int
    file: str | None = None
    condition: str | None = None
    description: str = ""


@dataclass
class BreakpointHit:
    """Statistics for a single breakpoint.

    Attributes:
        file: Source file name
        line: Line number
        description: Breakpoint description
        hit_count: Number of times this breakpoint was hit
    """

    file: str
    line: int
    description: str
    hit_count: int = 0


@dataclass
class BreakpointStatistics:
    """Collected statistics from a debugging session.

    Attributes:
        hits: List of breakpoint hit statistics
        total_hits: Total number of breakpoint hits across all breakpoints
    """

    hits: list[BreakpointHit] = field(default_factory=list)
    total_hits: int = 0

    def get_hit_count(self, line: int, file: str | None = None) -> int:
        """Get hit count for a specific breakpoint.

        Args:
            line: Line number
            file: File name (None matches any file)

        Returns:
            Number of times this breakpoint was hit
        """
        for hit in self.hits:
            if hit.line == line and (file is None or hit.file == file):
                return hit.hit_count
        return 0

    def get_never_hit(self) -> list[BreakpointHit]:
        """Get breakpoints that were never hit.

        Returns:
            List of breakpoints with hit_count == 0
        """
        return [hit for hit in self.hits if hit.hit_count == 0]

    def get_hit_breakpoints(self) -> list[BreakpointHit]:
        """Get breakpoints that were hit at least once.

        Returns:
            List of breakpoints with hit_count > 0
        """
        return [hit for hit in self.hits if hit.hit_count > 0]

    def print_summary(self, show_all: bool = True):
        """Print statistics summary with visual indicators.

        Args:
            show_all: If True, show all breakpoints. If False, only show hit breakpoints.
        """
        print(f"\n{'=' * 70}")
        print("Breakpoint Statistics Summary")
        print(f"{'=' * 70}")
        print(f"Total hits: {self.total_hits}")
        print(f"Breakpoints hit: {len(self.get_hit_breakpoints())}/{len(self.hits)}")
        print("\nDetailed breakdown:")

        for hit in self.hits:
            if not show_all and hit.hit_count == 0:
                continue

            status = "✅" if hit.hit_count > 0 else "❌"
            file_display = hit.file if hit.file else "(default)"
            print(f"  {status} {file_display:30s} Line {hit.line:3d}: {hit.hit_count:3d} hits - {hit.description}")

        # Summary of never-hit breakpoints
        never_hit = self.get_never_hit()
        if never_hit:
            print(f"\n💡 {len(never_hit)} breakpoint(s) were never hit:")
            for hit in never_hit:
                file_display = hit.file if hit.file else "(default)"
                print(f"     {file_display}:{hit.line} - {hit.description}")
__SPECULAR_FILE_END__
cat > 'tools/trace_debugger/src/debugger/session.py' <<'__SPECULAR_FILE_END__'
"""Debug session management for TLA+ trace validation."""

import logging
import os
import sys

# Add parent directory to path for imports
_src_dir = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
if _src_dir not in sys.path:
    sys.path.insert(0, _src_dir)

from client.dap_client import DAPClient  # noqa: E402
from debugger.breakpoint import Breakpoint, BreakpointHit, BreakpointStatistics  # noqa: E402
from executor.tlc_process import TLCExecutor  # noqa: E402

logger = logging.getLogger(__name__)


class DebugSession:
    """Manages a TLA+ trace validation debugging session.

    This class provides a high-level interface for debugging TLA+ trace
    validation failures using the TLC debugger and DAP protocol.

    Example:
        >>> session = DebugSession(
        ...     spec_file="Traceetcdraft_progress.tla",
        ...     config_file="Traceetcdraft_progress.cfg",
        ...     trace_file="../traces/confchange_disable_validation.ndjson",
        ...     work_dir="/path/to/spec",
        ... )
        >>> session.start()
        >>> session.set_breakpoints(
        ...     [Breakpoint(line=522, condition='TLCGet("level") = 29', description="TraceNext entry")]
        ... )
        >>> stats = session.run_until_done(timeout=120)
        >>> stats.print_summary()
        >>> session.close()
    """

    def __init__(
        self,
        spec_file: str,
        config_file: str,
        trace_file: str,
        work_dir: str,
        tla_jar: str | None = None,
        community_jar: str | None = None,
        port: int = 4712,
        host: str = "127.0.0.1",
    ):
        """Initialize debug session.

        Args:
            spec_file: TLA+ spec file name (e.g., "Traceetcdraft_progress.tla")
            config_file: TLC config file name
            trace_file: Path to trace file (relative to work_dir or absolute)
            work_dir: Working directory (absolute path)
            tla_jar: Path to tla2tools.jar (optional, uses default if None)
            community_jar: Path to CommunityModules-deps.jar (optional)
            port: DAP server port (default: 4712)
            host: DAP server host (default: '127.0.0.1')
        """
        self.spec_file = spec_file
        self.config_file = config_file
        self.trace_file = trace_file
        self.work_dir = os.path.abspath(work_dir)
        self.port = port
        self.host = host

        # Use default JAR paths if not provided
        # Try to find lib directory relative to this file or use environment variable
        if tla_jar is None or community_jar is None:
            # Try environment variable first
            specular_root = os.environ.get("SPECULAR_ROOT")
            if specular_root:
                default_lib = os.path.join(specular_root, "lib")
            else:
                # Calculate relative to this file: tools/trace_debugger/src/debugger/session.py
                # Go up to specular root: ../../../../lib
                this_file = os.path.abspath(__file__)
                debugger_src_dir = os.path.dirname(this_file)  # .../src/debugger
                src_dir = os.path.dirname(debugger_src_dir)  # .../src
                tool_dir = os.path.dirname(src_dir)  # .../trace_debugger
                tools_dir = os.path.dirname(tool_dir)  # .../tools
                specular_root = os.path.dirname(tools_dir)  # .../specular
                default_lib = os.path.join(specular_root, "lib")

        self.tla_jar = tla_jar or os.path.join(default_lib, "tla2tools.jar")
        self.community_jar = community_jar or os.path.join(default_lib, "CommunityModules-deps.jar")

        # Initialize components
        self.executor = TLCExecutor(self.tla_jar, self.community_jar)
        self.client = DAPClient(host=host, port=port)

        # Session state
        self.is_running = False
        self.breakpoints: list[Breakpoint] = []
        self.breakpoint_hits: dict[tuple, BreakpointHit] = {}  # (file, line) -> BreakpointHit

    def start(self) -> bool:
        """Start TLC debugger and establish connection.

        Returns:
            bool: True if successful, False otherwise
        """
        try:
            # Start TLC debugger process
            logger.info("Starting TLC debugger...")
            if not self.executor.start(
                spec_file=self.spec_file,
                config_file=self.config_file,
                trace_file=self.trace_file,
                cwd=self.work_dir,
                port=self.port,
            ):
                logger.error("Failed to start TLC executor")
                return False

            # Connect DAP client
            logger.info("Connecting to debugger...")
            if not self.client.connect():
                logger.error("Failed to connect DAP client")
                self.executor.stop()
                return False

            # Initialize DAP session
            self.client.request("initialize", {"adapterID": "tlc"})
            self.is_running = True
            logger.info("Debug session started successfully")
            return True

        except Exception as e:
            logger.error(f"Error starting debug session: {e}")
            return False

    def set_breakpoints(self, breakpoints: list[Breakpoint]):
        """Set breakpoints.

        Args:
            breakpoints: List of breakpoints to set. Each breakpoint contains:
                - line: Line number
                - file: File name (optional, defaults to spec_file)
                - condition: Condition (optional, TLA+ expression)
                - description: Description (for reporting)
        """
        self.breakpoints = breakpoints

        # Group breakpoints by file
        breakpoints_by_file = {}
        for bp in breakpoints:
            file_name = bp.file if bp.file else self.spec_file
            if file_name not in breakpoints_by_file:
                breakpoints_by_file[file_name] = []
            breakpoints_by_file[file_name].append(bp)

        # Set breakpoints for each file
        for file_name, bps in breakpoints_by_file.items():
            file_path = os.path.join(self.work_dir, file_name)

            bp_list = []
            for bp in bps:
                bp_dict = {"line": bp.line}
                if bp.condition:
                    bp_dict["condition"] = bp.condition
                bp_list.append(bp_dict)

            # DEBUG: Log what we're sending
            logger.info(f"DEBUG: Setting breakpoints on file: {file_name}")
            logger.info(f"DEBUG: file_path: {file_path}")
            logger.info(f"DEBUG: breakpoints: {bp_list}")

            self.client.request(
                "setBreakpoints", {"source": {"name": file_name, "path": file_path}, "breakpoints": bp_list}
            )

            # Initialize statistics tracking
            for bp in bps:
                key = (file_name, bp.line)
                self.breakpoint_hits[key] = BreakpointHit(
                    file=file_name, line=bp.line, description=bp.description, hit_count=0
                )

        logger.info(f"Set {len(breakpoints)} breakpoint(s) across {len(breakpoints_by_file)} file(s)")

    def run_until_done(self, timeout: int | None = None, on_breakpoint_hit=None) -> BreakpointStatistics:
        """Run until termination or timeout.

        Args:
            timeout: Timeout in seconds (None = no timeout)
            on_breakpoint_hit: Optional callback when breakpoint is hit.
                Signature: on_breakpoint_hit(file_name, line, frame_id) -> None
                Called after updating statistics, before continuing execution.

        Returns:
            BreakpointStatistics: Collected statistics
        """
        # Start execution
        self.client.request("configurationDone", {})
        self.client.request("continue", {})

        total_hits = 0
        import time

        start_time = time.time()

        while True:
            # Check timeout
            if timeout and (time.time() - start_time) > timeout:
                logger.warning(f"Timeout reached after {timeout}s")
                break

            # Check if TLC is still connected
            if not self.client.connected:
                logger.info("TLC connection lost, ending debug loop")
                break

            # Get next event
            event = self.client.get_event()
            if not event:
                time.sleep(0.01)
                continue

            event_type = event.get("event")

            # Only log important events to avoid flooding MCP stdio with massive state dumps
            if event_type in ["stopped", "terminated", "initialized", "breakpoint"]:
                logger.info(f"DEBUG: Received DAP event: {event_type}")
                logger.info(f"DEBUG: Full event data: {event}")
            # Skip logging verbose "output" events that contain massive state dumps

            # Check for TLC completion in output events
            # TLC doesn't send "terminated" event, but sends "Finished in Xs at" message
            if event_type == "output":
                output_text = event.get("body", {}).get("output", "")
                # Look for final completion message (not intermediate "Finished checking")
                if "Finished in" in output_text and " at " in output_text:
                    logger.info("TLC execution finished (detected from output)")
                    # Give TLC a moment to send any remaining events
                    time.sleep(0.1)
                    break

            if event_type == "stopped":
                # Get stack frame to find which breakpoint was hit
                stack_resp = self.client.request("stackTrace", {"threadId": 0})
                if stack_resp and stack_resp.get("success"):
                    frames = stack_resp["body"].get("stackFrames", [])
                    if frames:
                        frame = frames[0]
                        frame_id = frame.get("id", 0)
                        file_name = frame.get("source", {}).get("name", self.spec_file)
                        line = frame.get("line")

                        logger.info(f"DEBUG: Stack frame: id={frame_id}, file={file_name}, line={line}")

                        # Update hit count (only for our breakpoints)
                        # Try exact match first, then with .tla extension
                        key = (file_name, line)
                        if key not in self.breakpoint_hits and not file_name.endswith(".tla"):
                            key = (file_name + ".tla", line)

                        if key in self.breakpoint_hits:
                            self.breakpoint_hits[key].hit_count += 1
                            total_hits += 1

                        # Call user callback if provided
                        if on_breakpoint_hit:
                            try:
                                on_breakpoint_hit(file_name, line, frame_id=frame_id)
                            except Exception as e:
                                logger.error(f"Error in breakpoint callback: {e}")

                # Continue execution after stopped
                self.client.request("continue", {})

                # If TLC closed the connection (finished), stop the loop
                if not self.client.connected:
                    logger.info("TLC connection lost after continue, execution finished")
                    break

            elif event_type == "terminated":
                logger.info("TLC execution terminated")
                break

        # Build statistics
        stats = BreakpointStatistics(hits=list(self.breakpoint_hits.values()), total_hits=total_hits)

        return stats

    def evaluate_at_breakpoint(self, expression: str, frame_id: int = 0) -> str | None:
        """Evaluate expression at current breakpoint.

        Called when breakpoint is hit. Evaluates a TLA+ expression.

        Args:
            expression: TLA+ expression to evaluate
            frame_id: Stack frame ID (default 0 = top frame)

        Returns:
            str: Evaluation result, or None if failed
        """
        resp = self.client.request("evaluate", {"expression": expression, "frameId": frame_id, "context": "watch"})

        if resp and resp.get("success"):
            return resp["body"].get("result")
        return None

    def get_variables_at_breakpoint(self, var_names: list[str], frame_id: int = 0) -> dict[str, str]:
        """Get variable values at current breakpoint.

        Supports:
        - Simple variables: "l", "pl"
        - Complex variables: "state" (returns string representation)
        - Field access: "data.log" (accesses record field)
        - Index access: "state[i]", "state[\"1\"]" (array/function indexing)

        Args:
            var_names: List of variable names or expressions
            frame_id: Stack frame ID

        Returns:
            Dict mapping variable names to values
        """
        result = {}

        # Separate simple variables from complex expressions
        simple_vars = []
        complex_exprs = []

        # Expressions contain: operators, function calls, field access, indexing
        expression_indicators = [".", "[", "+", "-", "*", "/", "(", ")", "=", "<", ">", "\\"]

        for var_name in var_names:
            # Check if it's a complex expression
            is_expr = any(char in var_name for char in expression_indicators)
            # Also check if it has spaces (likely an expression like "l + 1")
            is_expr = is_expr or " " in var_name

            if is_expr:
                complex_exprs.append(var_name)
            else:
                simple_vars.append(var_name)

        # Handle complex expressions using evaluate API
        if complex_exprs:
            logger.info(f"DEBUG: Evaluating complex expressions: {complex_exprs}")
            for expr in complex_exprs:
                value = self.evaluate_at_breakpoint(expr, frame_id)
                if value is not None:
                    result[expr] = value
                    logger.info(f"DEBUG: Evaluated '{expr}' = '{value}'")

        # Handle simple variables using variables API (with one level of nesting)
        if simple_vars:
            logger.info(f"DEBUG: Looking for simple variables: {simple_vars}")
            logger.info(f"DEBUG: Requesting scopes for frameId={frame_id}")

            scopes_resp = self.client.request("scopes", {"frameId": frame_id})

            if not scopes_resp or not scopes_resp.get("success"):
                logger.warning("DEBUG: Failed to get scopes or request unsuccessful")
                return result

            logger.info(f"DEBUG: Available scopes: {[s['name'] for s in scopes_resp['body']['scopes']]}")

            # Search through scopes for requested variables
            for scope in scopes_resp["body"]["scopes"]:
                scope_name = scope["name"]
                vref = scope["variablesReference"]
                logger.info(f"DEBUG: Checking scope '{scope_name}' (vref={vref})")

                if vref > 0:
                    vars_resp = self.client.request("variables", {"variablesReference": vref})
                    if vars_resp and vars_resp.get("success"):
                        variables = vars_resp["body"]["variables"]
                        logger.info(f"DEBUG: Scope '{scope_name}' has {len(variables)} variable(s) at first level")

                        for v in variables:
                            var_ref = v.get("variablesReference", 0)

                            # Only query containers (vref > 0), skip leaf nodes
                            if var_ref > 0:
                                logger.info(f"DEBUG:   Querying container '{v['name']}' (vref={var_ref})")
                                nested_resp = self.client.request("variables", {"variablesReference": var_ref})

                                if nested_resp and nested_resp.get("success"):
                                    nested_vars = nested_resp["body"]["variables"]
                                    logger.info(f"DEBUG:   Container has {len(nested_vars)} nested variable(s)")

                                    for nested_v in nested_vars:
                                        nested_name = nested_v["name"]
                                        nested_value = nested_v.get("value", "")

                                        # Match against simple variable names
                                        if nested_name in simple_vars:
                                            result[nested_name] = nested_value
                                            logger.info(f"DEBUG:   ✓ Found '{nested_name}' = '{nested_value}'")

        logger.info(f"DEBUG: get_variables_at_breakpoint - Found {len(result)} variable(s): {list(result.keys())}")
        return result

    def step_over(self) -> dict[str, str] | None:
        """Execute next line (step over function calls).

        This executes the current TLA+ expression/statement and stops at the next line,
        without entering any action/function calls.

        Returns:
            Dict with current location after step:
            - file: File name
            - line: Line number (as string)
            - frame_id: Stack frame ID (as string)
            Returns None if timeout or error.

        Example:
            >>> location = session.step_over()
            >>> print(f"Now at {location['file']}:{location['line']}")
        """
        logger.info("Executing step over...")
        self.client.request("next", {"threadId": 0})
        location = self._wait_for_stop_event(timeout=10)
        if location:
            logger.info(f"Stepped to {location['file']}:{location['line']}")
        return location

    def step_into(self) -> dict[str, str] | None:
        """Step into action/function calls.

        In TLA+, this enters the definition of an action when it's called.
        For example, if the current line calls AppendEntries(i, j, range),
        this will step into the AppendEntries action definition.

        Returns:
            Dict with current location after step:
            - file: File name
            - line: Line number (as string)
            - frame_id: Stack frame ID (as string)
            Returns None if timeout or error.

        Example:
            >>> location = session.step_into()
            >>> print(f"Inside action at {location['file']}:{location['line']}")
        """
        logger.info("Executing step into...")
        self.client.request("stepIn", {"threadId": 0})
        location = self._wait_for_stop_event(timeout=10)
        if location:
            logger.info(f"Stepped into {location['file']}:{location['line']}")
        return location

    def step_out(self) -> dict[str, str] | None:
        """Step out of current action/function.

        Returns to the caller of the current action. Useful when you've stepped
        into an action and want to return to the calling context.

        Returns:
            Dict with current location after step:
            - file: File name
            - line: Line number (as string)
            - frame_id: Stack frame ID (as string)
            Returns None if timeout or error.

        Example:
            >>> location = session.step_out()
            >>> print(f"Back to caller at {location['file']}:{location['line']}")
        """
        logger.info("Executing step out...")
        self.client.request("stepOut", {"threadId": 0})
        location = self._wait_for_stop_event(timeout=10)
        if location:
            logger.info(f"Stepped out to {location['file']}:{location['line']}")
        return location

    def _wait_for_stop_event(self, timeout: int = 10) -> dict[str, str] | None:
        """Wait for stopped event and return current location.

        This is a helper method for step operations. After sending a step request
        (next, stepIn, stepOut), we need to wait for TLC to send a "stopped" event.

        Args:
            timeout: Timeout in seconds (default: 10)

        Returns:
            Dict with file, line, frame_id (all as strings), or None if timeout
        """
        import time

        start_time = time.time()

        while (time.time() - start_time) < timeout:
            event = self.client.get_event()
            if not event:
                time.sleep(0.01)
                continue

            event_type = event.get("event")

            # We're waiting for a "stopped" event
            if event_type == "stopped":
                reason = event.get("body", {}).get("reason", "")
                logger.info(f"Stopped event received (reason: {reason})")

                # Get current location from stack trace
                stack_resp = self.client.request("stackTrace", {"threadId": 0})
                if stack_resp and stack_resp.get("success"):
                    frames = stack_resp["body"].get("stackFrames", [])
                    if frames:
                        frame = frames[0]
                        return {
                            "file": frame.get("source", {}).get("name", ""),
                            "line": str(frame.get("line", 0)),
                            "frame_id": str(frame.get("id", 0)),
                        }

            # If TLC terminates during stepping, return None
            elif event_type == "terminated":
                logger.warning("TLC terminated during step operation")
                return None

        logger.warning(f"Timeout waiting for stopped event after {timeout}s")
        return None

    def close(self):
        """Close connection and terminate TLC process."""
        try:
            if self.client.connected:
                self.client.request("disconnect", {})
                self.client.disconnect()
        except Exception as e:
            logger.warning(f"Error disconnecting client: {e}")

        try:
            self.executor.stop()
        except Exception as e:
            logger.warning(f"Error stopping executor: {e}")

        self.is_running = False
        logger.info("Debug session closed")
__SPECULAR_FILE_END__
cat > 'tools/trace_debugger/src/debugger/utils.py' <<'__SPECULAR_FILE_END__'
"""Utility functions for advanced debugging scenarios."""

import logging
import os
import sys
import time
from typing import Any

# Add parent directory to path for imports
_src_dir = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
if _src_dir not in sys.path:
    sys.path.insert(0, _src_dir)

from debugger.breakpoint import Breakpoint  # noqa: E402
from debugger.session import DebugSession  # noqa: E402

logger = logging.getLogger(__name__)


def collect_variable_values(
    session: DebugSession,
    breakpoint_line: int,
    condition: str,
    variables: list[str],
    max_samples: int = 10,
    breakpoint_file: str | None = None,
) -> list[dict[str, Any]]:
    """Collect variable values across multiple breakpoint hits.

    This is useful for understanding why a condition fails by examining
    the actual values at that location across multiple executions.

    Args:
        session: Debug session (must be started but not yet running)
        breakpoint_line: Line number for breakpoint
        condition: Breakpoint condition (TLA+ expression)
        variables: List of variable names or expressions to collect
        max_samples: Maximum samples to collect
        breakpoint_file: File name (None = use session's spec_file)

    Returns:
        List of dicts, each containing variable values for one hit

    Example:
        >>> session = DebugSession(...)
        >>> session.start()
        >>> values = collect_variable_values(
        ...     session,
        ...     breakpoint_line=438,
        ...     condition='TLCGet("level") = 29',
        ...     variables=["i", "j", "GetConfig(i)"],
        ...     max_samples=10,
        ... )
        >>> for v in values:
        ...     print(f"i={v['i']}, j={v['j']}, GetConfig(i)={v['GetConfig(i)']}")
        >>> session.close()
    """
    samples = []

    # Set the breakpoint
    bp = Breakpoint(
        line=breakpoint_line,
        file=breakpoint_file,
        condition=condition,
        description=f"Collecting variables: {', '.join(variables)}",
    )
    session.set_breakpoints([bp])

    # Start execution
    session.client.request("configurationDone", {})
    session.client.request("continue", {})

    while len(samples) < max_samples:
        event = session.client.get_event()
        if not event:
            time.sleep(0.01)
            continue

        event_type = event.get("event")

        if event_type == "stopped":
            reason = event.get("body", {}).get("reason", "")

            if reason == "breakpoint":
                # Get stack frame
                stack_resp = session.client.request("stackTrace", {"threadId": 0})
                if not stack_resp or not stack_resp.get("success"):
                    session.client.request("continue", {})
                    continue

                frames = stack_resp["body"].get("stackFrames", [])
                if not frames:
                    session.client.request("continue", {})
                    continue

                frame_id = frames[0]["id"]

                # Collect variable values
                sample = {}
                for var in variables:
                    # Try to get as variable first
                    var_values = session.get_variables_at_breakpoint([var], frame_id)
                    if var in var_values:
                        sample[var] = var_values[var]
                    else:
                        # Try to evaluate as expression
                        result = session.evaluate_at_breakpoint(var, frame_id)
                        sample[var] = result if result else "N/A"

                samples.append(sample)
                logger.info(f"Collected sample {len(samples)}/{max_samples}")

                # Continue to next hit
                session.client.request("continue", {})

        elif event_type == "terminated":
            logger.info(f"TLC terminated after collecting {len(samples)} samples")
            break

    return samples


def check_conditions_at_breakpoint(session: DebugSession, conditions: dict[str, str]) -> dict[str, Any]:
    """Check multiple conditions at current breakpoint.

    This assumes the debugger is already stopped at a breakpoint.
    Useful for inspecting why certain conditions fail.

    Args:
        session: Debug session (must be at a stopped state)
        conditions: Dictionary mapping description to TLA+ expression
                   Example: {"i != j": "i /= j", "Leader check": "state[i] = Leader"}

    Returns:
        Dictionary mapping description to evaluation result

    Example:
        >>> # Assume we're stopped at a breakpoint
        >>> results = check_conditions_at_breakpoint(
        ...     session, {"i != j": "i /= j", "range valid": "range[1] <= range[2]", "is leader": "state[i] = Leader"}
        ... )
        >>> for desc, result in results.items():
        ...     print(f"{desc}: {result}")
    """
    # Get current stack frame
    stack_resp = session.client.request("stackTrace", {"threadId": 0})
    if not stack_resp or not stack_resp.get("success"):
        logger.error("Failed to get stack trace")
        return {}

    frames = stack_resp["body"].get("stackFrames", [])
    if not frames:
        logger.error("No stack frames available")
        return {}

    frame_id = frames[0]["id"]

    # Evaluate each condition
    results = {}
    for description, expression in conditions.items():
        result = session.evaluate_at_breakpoint(expression, frame_id)
        results[description] = result

    return results
__SPECULAR_FILE_END__
: > 'tools/trace_debugger/src/executor/__init__.py'
cat > 'tools/trace_debugger/src/executor/tlc_process.py' <<'__SPECULAR_FILE_END__'
import logging
import os
import subprocess
import threading
import time

logger = logging.getLogger(__name__)


class TLCExecutor:
    def __init__(self, tla_jar_path=None, community_jar_path=None):
        self.process = None
        self.tla_jar_path = tla_jar_path
        self.community_jar_path = community_jar_path
        self.ready_event = threading.Event()
        # Signal when TLC exits before debugger readiness
        self.failed_event = threading.Event()
        self.exit_code = None

    def _cleanup_zombie_processes(self, port=4712):
        """Kill any existing TLC debugger processes to prevent port conflicts."""
        try:
            # Find and kill processes matching: java + tlc2.TLC + -debugger + port=<port>
            import psutil

            killed_count = 0
            for proc in psutil.process_iter(["pid", "name", "cmdline"]):
                try:
                    cmdline = proc.info.get("cmdline", [])
                    if not cmdline:
                        continue

                    cmdline_str = " ".join(cmdline)
                    # Check if it's a TLC debugger process on our port
                    if "tlc2.TLC" in cmdline_str and "-debugger" in cmdline_str and f"port={port}" in cmdline_str:
                        logger.warning(f"Found zombie TLC process (PID {proc.pid}), killing...")
                        proc.kill()
                        proc.wait(timeout=3)
                        killed_count += 1
                except (psutil.NoSuchProcess, psutil.AccessDenied, psutil.TimeoutExpired):
                    pass

            if killed_count > 0:
                logger.info(f"Killed {killed_count} zombie TLC process(es)")
                time.sleep(0.5)  # Brief pause to let OS release the port

        except ImportError:
            # If psutil is not available, fall back to pkill
            logger.warning("psutil not available, using pkill fallback")
            try:
                subprocess.run(
                    ["pkill", "-9", "-f", f"tlc2.TLC.*-debugger.*port={port}"], stderr=subprocess.DEVNULL, check=False
                )
                time.sleep(0.5)
            except Exception as e:
                logger.warning(f"Could not cleanup zombie processes: {e}")

    def start(self, spec_file, config_file, trace_file=None, cwd=None, port=4712):
        # Clean up any zombie TLC processes before starting
        self._cleanup_zombie_processes(port)

        classpath = f"{self.tla_jar_path}:{self.community_jar_path}"
        env = os.environ.copy()
        if trace_file:
            env["JSON"] = trace_file

        cmd = [
            "java",
            "-XX:+UseParallelGC",
            "-Xmx4G",
            "-cp",
            classpath,
            "tlc2.TLC",
            "-debugger",
            f"port={port}",
            "-config",
            config_file,
            spec_file,
        ]

        logger.info(f"Launching TLC: {' '.join(cmd)}")
        self.process = subprocess.Popen(
            cmd, cwd=cwd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, env=env
        )

        def drain_and_watch():
            """Drain TLC stdout and signal readiness or failure.

            - Sets ready_event when debugger announces readiness.
            - If the process terminates before readiness, sets failed_event
              and records the exit_code to allow the main thread to react
              immediately instead of timing out.
            """
            while True:
                line = self.process.stdout.readline()
                if not line:
                    break

                # REAL-TIME LOGGING: See exactly what TLC is doing
                logger.debug(f"  [TLC] {line.strip()}")

                if "Debugger is listening" in line:
                    logger.info(">>> SUCCESS: TLC Debugger is now listening.")
                    self.ready_event.set()

            # EOF reached, capture exit status and signal failure if not ready
            try:
                self.exit_code = self.process.poll()
            except Exception:
                self.exit_code = None

            self.process.stdout.close()

            if not self.ready_event.is_set():
                logger.error("TLC process terminated before debugger became ready")
                self.failed_event.set()

        t = threading.Thread(target=drain_and_watch, daemon=True)
        t.start()

        # Robust wait loop: respond to readiness or immediate failure
        start_time = time.time()
        timeout = 60

        while time.time() - start_time < timeout:
            if self.ready_event.is_set():
                return True

            # If drain thread detected premature termination, fail fast
            if self.failed_event.is_set():
                if self.exit_code is not None:
                    logger.error(f"TLC process exited prematurely with code {self.exit_code}")
                else:
                    logger.error("TLC process exited prematurely before debugger was ready")
                return False

            # Defensive: also check process status in case drain thread hasn't signaled yet
            if self.process.poll() is not None:
                self.exit_code = self.process.returncode
                self.failed_event.set()

            time.sleep(0.1)

        logger.error(f"Timed out waiting for TLC debugger readiness after {timeout}s")
        return False

    def stop(self):
        if self.process:
            self.process.terminate()
            try:
                # Wait up to 1 second for graceful termination
                self.process.wait(timeout=1)
                logger.info("TLC process terminated gracefully")
            except subprocess.TimeoutExpired:
                # Force kill if process doesn't respond
                logger.warning("Process didn't terminate gracefully, killing forcefully...")
                self.process.kill()
                self.process.wait()
            self.process = None
__SPECULAR_FILE_END__
cat > 'tools/trace_debugger/src/tla_mcp/__init__.py' <<'__SPECULAR_FILE_END__'
"""TLA+ Trace Debugger MCP Server."""

from .mcp_server import TLADebuggerMCPServer

__all__ = [
    "TLADebuggerMCPServer",
]

__version__ = "0.1.0"
__SPECULAR_FILE_END__
cat > 'tools/trace_debugger/src/tla_mcp/handlers/__init__.py' <<'__SPECULAR_FILE_END__'
"""MCP tool handlers."""

from .base import BaseHandler

__all__ = [
    "BaseHandler",
]
__SPECULAR_FILE_END__
cat > 'tools/trace_debugger/src/tla_mcp/handlers/base.py' <<'__SPECULAR_FILE_END__'
"""Base handler for MCP tools."""

import json
import traceback
from abc import ABC, abstractmethod
from typing import Any

from ..utils.errors import ExecutionError, ValidationError
from ..utils.formatters import format_error_response
from ..utils.logger import logger
from ..utils.validators import validate_arguments


class BaseHandler(ABC):
    """Base class for all tool handlers.

    Subclasses must implement:
    - tool_name: Property returning the tool name
    - argument_schema: Property returning JSON schema for arguments
    - execute: Method that implements the tool logic
    """

    @property
    @abstractmethod
    def tool_name(self) -> str:
        """Tool name."""
        pass

    @property
    @abstractmethod
    def argument_schema(self) -> dict[str, Any]:
        """JSON schema for arguments validation.

        Should be a valid JSON Schema (draft 7) object with:
        - type: "object"
        - properties: dict of property schemas
        - required: list of required property names

        Example:
            {
                "type": "object",
                "properties": {
                    "spec_file": {"type": "string"},
                    "timeout": {"type": "integer", "default": 300}
                },
                "required": ["spec_file"]
            }
        """
        pass

    @abstractmethod
    async def execute(self, arguments: dict[str, Any]) -> dict[str, Any]:
        """Execute the tool logic.

        Args:
            arguments: Validated arguments (with defaults applied)

        Returns:
            Tool execution result as a dict. Should NOT include "success" field
            as it will be added automatically.

        Raises:
            ExecutionError: If execution fails
        """
        pass

    async def handle(self, arguments: dict[str, Any]) -> str:
        """Handle tool call with validation and error handling.

        This is the main entry point for tool execution. It:
        1. Validates arguments against schema
        2. Calls execute() with validated arguments
        3. Formats the result as JSON
        4. Handles errors gracefully

        Args:
            arguments: Raw arguments from MCP

        Returns:
            JSON string of the result (always includes "success" field)
        """
        try:
            # 1. Validate arguments
            logger.info(f"[{self.tool_name}] Validating arguments...")
            validated_args = validate_arguments(arguments, self.argument_schema)

            # 2. Execute tool logic
            logger.info(f"[{self.tool_name}] Executing...")
            result = await self.execute(validated_args)

            # 3. Add success flag and return formatted result
            result["success"] = True
            logger.info(f"[{self.tool_name}] Success")
            return json.dumps(result, indent=2)

        except ValidationError as e:
            logger.error(f"[{self.tool_name}] Validation error: {e}")
            return format_error_response(tool_name=self.tool_name, error_type="ValidationError", error_message=str(e))
        except ExecutionError as e:
            logger.error(f"[{self.tool_name}] Execution error: {e}")
            return format_error_response(
                tool_name=self.tool_name,
                error_type="ExecutionError",
                error_message=str(e),
                details=e.details if hasattr(e, "details") else None,
            )
        except Exception as e:
            logger.error(f"[{self.tool_name}] Unexpected error: {e}")
            logger.error(traceback.format_exc())
            return format_error_response(
                tool_name=self.tool_name,
                error_type="UnexpectedError",
                error_message=str(e),
                traceback=traceback.format_exc(),
            )
__SPECULAR_FILE_END__
cat > 'tools/trace_debugger/src/tla_mcp/handlers/clean_traces.py' <<'__SPECULAR_FILE_END__'
"""Handler for clean_traces tool."""

import glob
import os
from typing import Any

from ..utils.errors import ExecutionError
from ..utils.logger import logger
from .base import BaseHandler


class CleanTracesHandler(BaseHandler):
    """Handler for clean_traces tool.

    Deletes TTrace output files (.tla/.bin) generated by validating a spec file.
    """

    @property
    def tool_name(self) -> str:
        return "clean_traces"

    @property
    def argument_schema(self) -> dict[str, Any]:
        return {
            "type": "object",
            "properties": {
                "spec_file": {"type": "string", "description": "Path to the TLA+ spec file (e.g., Traceetcdraft.tla)"},
            },
            "required": ["spec_file"],
        }

    async def execute(self, arguments: dict[str, Any]) -> dict[str, Any]:
        """Delete TTrace output files for a spec file.

        Args:
            arguments: Validated arguments

        Raises:
            ExecutionError: If spec file is missing or file operations fail
        """
        spec_file = arguments["spec_file"]

        if not os.path.exists(spec_file):
            raise ExecutionError(f"Spec file not found: {spec_file}", details={"spec_file": spec_file, "exists": False})

        if not os.path.isfile(spec_file):
            raise ExecutionError(
                f"Spec path is not a file: {spec_file}", details={"spec_file": spec_file, "is_file": False}
            )

        spec_dir = os.path.dirname(spec_file) or "."
        spec_basename = os.path.splitext(os.path.basename(spec_file))[0]

        pattern = os.path.join(spec_dir, f"{spec_basename}_TTrace_*")
        matched_files = sorted(glob.glob(pattern))

        deleted_files: list[str] = []
        failed_files: list[str] = []

        for file_path in matched_files:
            try:
                os.remove(file_path)
                deleted_files.append(os.path.basename(file_path))
                logger.info(f"Deleted: {file_path}")
            except OSError as e:
                failed_files.append(os.path.basename(file_path))
                logger.warning(f"Failed to delete {file_path}: {e}")

        result = {
            "deleted_count": len(deleted_files),
            "deleted_files": deleted_files,
        }

        if failed_files:
            result["failed_count"] = len(failed_files)
            result["failed_files"] = failed_files

        return result
__SPECULAR_FILE_END__
cat > 'tools/trace_debugger/src/tla_mcp/handlers/spec_validation.py' <<'__SPECULAR_FILE_END__'
"""Handler for validate_spec_syntax tool."""

import os
import subprocess
from typing import Any

from ..utils.errors import ExecutionError
from .base import BaseHandler


class SpecValidationHandler(BaseHandler):
    """Handler for validate_spec_syntax tool.

    This tool validates TLA+ spec syntax by running TLC in parse-only mode.
    It's faster than full trace validation and useful for quick syntax checks.
    """

    @property
    def tool_name(self) -> str:
        return "validate_spec_syntax"

    @property
    def argument_schema(self) -> dict[str, Any]:
        return {
            "type": "object",
            "properties": {
                "spec_file": {"type": "string", "description": "TLA+ spec file name"},
                "config_file": {"type": "string", "description": "TLC config file name"},
                "work_dir": {"type": "string", "description": "Working directory (absolute path)"},
                "tla_jar": {"type": "string", "description": "Path to tla2tools.jar (optional)"},
            },
            "required": ["spec_file", "config_file", "work_dir"],
        }

    async def execute(self, arguments: dict[str, Any]) -> dict[str, Any]:
        """Validate TLA+ spec syntax.

        Args:
            arguments: Validated arguments

        Returns:
            Dict with validation result:
            - syntax_valid: Whether syntax is valid
            - output: TLC output
            - errors: List of error messages (if any)

        Raises:
            ExecutionError: If validation fails to run
        """
        spec_file = arguments["spec_file"]
        config_file = arguments["config_file"]
        work_dir = arguments["work_dir"]
        tla_jar = arguments.get("tla_jar")

        # Determine JAR path
        if not tla_jar:
            # Use default path (same logic as DebugSession)
            specular_root = os.environ.get("SPECULAR_ROOT")
            if specular_root:
                tla_jar = os.path.join(specular_root, "lib", "tla2tools.jar")
            else:
                # Calculate relative to this file
                this_file = os.path.abspath(__file__)
                handlers_dir = os.path.dirname(this_file)
                tla_mcp_dir = os.path.dirname(handlers_dir)
                src_dir = os.path.dirname(tla_mcp_dir)
                tool_dir = os.path.dirname(src_dir)
                tools_dir = os.path.dirname(tool_dir)
                specular_root = os.path.dirname(tools_dir)
                tla_jar = os.path.join(specular_root, "lib", "tla2tools.jar")

        # Check if JAR exists
        if not os.path.exists(tla_jar):
            raise ExecutionError(f"TLA+ tools JAR not found: {tla_jar}", details={"tla_jar": tla_jar, "exists": False})

        # Check if work_dir exists
        if not os.path.isdir(work_dir):
            raise ExecutionError(
                f"Working directory not found: {work_dir}", details={"work_dir": work_dir, "exists": False}
            )

        # Build SANY command for syntax check
        # SANY is the TLA+ syntax analyzer - it only parses and checks semantics,
        # without doing any state exploration (much faster than TLC)
        cmd = ["java", "-cp", tla_jar, "tla2sany.SANY", spec_file]

        try:
            # Run SANY with short timeout (syntax check should be very fast, < 1 second)
            result = subprocess.run(
                cmd,
                cwd=work_dir,
                capture_output=True,
                text=True,
                timeout=10,  # 10 seconds is more than enough for syntax check
            )

            output = result.stdout + result.stderr
            syntax_valid = result.returncode == 0

            # Extract error messages if validation failed
            errors = []
            if not syntax_valid:
                for line in output.split("\n"):
                    line = line.strip()
                    if "Error:" in line or "error" in line.lower():
                        errors.append(line)

            return {
                "syntax_valid": syntax_valid,
                "output": output,
                "errors": errors,
                "spec_file": spec_file,
                "config_file": config_file,
                "work_dir": work_dir,
            }

        except subprocess.TimeoutExpired as e:
            raise ExecutionError(
                "Syntax validation timed out after 10 seconds", details={"spec_file": spec_file, "timeout": 10}
            ) from e
        except FileNotFoundError as e:
            raise ExecutionError(
                "Java not found. Please ensure Java is installed and in PATH", details={"command": "java"}
            ) from e
        except Exception as e:
            raise ExecutionError(f"Failed to run syntax validation: {e}", details={"error": str(e)}) from e
__SPECULAR_FILE_END__
cat > 'tools/trace_debugger/src/tla_mcp/handlers/trace_debugging.py' <<'__SPECULAR_FILE_END__'
"""Handler for run_trace_debugging tool."""

import asyncio
import os
import sys
import time
from typing import Any

from ..utils.errors import ExecutionError
from ..utils.logger import logger
from .base import BaseHandler

# Add debugger to path
_src_dir = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
if _src_dir not in sys.path:
    sys.path.insert(0, _src_dir)

from debugger import Breakpoint, DebugSession  # noqa: E402


class TraceDebuggingHandler(BaseHandler):
    """Handler for run_trace_debugging tool.

    This is the core tool for TLA+ trace debugging. It runs trace validation
    with breakpoints and collects statistics about which breakpoints were hit.
    """

    @property
    def tool_name(self) -> str:
        return "run_trace_debugging"

    @property
    def argument_schema(self) -> dict[str, Any]:
        return {
            "type": "object",
            "properties": {
                "spec_file": {"type": "string", "description": "TLA+ spec file name"},
                "config_file": {"type": "string", "description": "TLC config file name"},
                "trace_file": {"type": "string", "description": "Trace file path (relative to work_dir or absolute)"},
                "work_dir": {"type": "string", "description": "Working directory (absolute path)"},
                "breakpoints": {
                    "type": "array",
                    "description": "List of breakpoints to set",
                    "items": {
                        "type": "object",
                        "properties": {
                            "line": {"type": "integer"},
                            "file": {"type": "string"},
                            "condition": {"type": "string"},
                            "description": {"type": "string"},
                        },
                        "required": ["line"],
                    },
                },
                "timeout": {"type": "integer", "default": 300, "description": "Timeout in seconds"},
                "tla_jar": {"type": "string", "description": "Path to tla2tools.jar (optional)"},
                "community_jar": {"type": "string", "description": "Path to CommunityModules-deps.jar (optional)"},
                "host": {"type": "string", "default": "127.0.0.1", "description": "DAP server host"},
                "port": {"type": "integer", "default": 4712, "description": "DAP server port"},
                # Phase 3: evaluate and collect_variables will be added here
            },
            "required": ["spec_file", "config_file", "trace_file", "work_dir", "breakpoints"],
        }

    async def execute(self, arguments: dict[str, Any]) -> dict[str, Any]:
        """Execute trace validation with breakpoints.

        Args:
            arguments: Validated arguments

        Returns:
            Dict with results:
            - statistics: Breakpoint statistics
            - execution_time: Time taken in seconds
            - evaluated_expressions: (if evaluate specified) List of evaluation results
            - collected_variables: (if collect_variables specified) List of variable samples

        Raises:
            ExecutionError: If validation fails
        """
        start_time = time.time()

        # 1. Create DebugSession
        logger.info("Creating DebugSession...")
        session = self._create_session(arguments)

        try:
            # 2. Start TLC debugger
            logger.info("Starting TLC debugger...")
            if not session.start():
                raise ExecutionError("Failed to start TLC debugger", details={"spec_file": arguments["spec_file"]})

            # 3. Set breakpoints
            breakpoints = self._parse_breakpoints(arguments["breakpoints"])
            logger.info(f"Setting {len(breakpoints)} breakpoint(s)...")
            session.set_breakpoints(breakpoints)

            # 4. Prepare callback for evaluate/collect_variables (Phase 3)
            evaluated_results = []
            collected_vars = []

            def normalize_filename(name: str) -> str:
                """Normalize filename by removing .tla extension if present.

                This allows flexible matching - users can specify filenames with
                or without .tla extension, and it will match correctly.
                """
                if not name:
                    return name
                return name.replace(".tla", "")

            def files_match(file1: str, file2: str) -> bool:
                """Check if two filenames match, ignoring .tla extension."""
                if file2 is None:
                    return True
                norm1 = normalize_filename(file1)
                norm2 = normalize_filename(file2)
                # Try exact match or endswith match (for cases like "etcdraft_progress" matching "Traceetcdraft_progress")
                return norm1 == norm2 or norm1.endswith(norm2) or norm2.endswith(norm1)

            def on_breakpoint_hit(file_name: str, line: int, frame_id: int):
                """Called when any breakpoint is hit."""
                # Handle evaluate
                if "evaluate" in arguments:
                    eval_config = arguments["evaluate"]
                    target_file = eval_config.get("breakpoint_file")
                    target_line = eval_config["breakpoint_line"]

                    # Check if this is the target breakpoint
                    if line == target_line and files_match(file_name, target_file):
                        logger.info(f"Evaluating expressions at {file_name}:{line}")
                        for expr in eval_config["expressions"]:
                            result = session.evaluate_at_breakpoint(expr, frame_id)
                            evaluated_results.append(
                                {"expression": expr, "result": result, "file": file_name, "line": line}
                            )

                # Handle collect_variables
                if "collect_variables" in arguments:
                    collect_config = arguments["collect_variables"]
                    target_file = collect_config.get("breakpoint_file")
                    target_line = collect_config["breakpoint_line"]
                    max_samples = collect_config.get("max_samples", 10)

                    # Check if this is the target breakpoint and we haven't collected enough samples
                    if (
                        line == target_line
                        and len(collected_vars) < max_samples
                        and files_match(file_name, target_file)
                    ):
                        logger.info(
                            f"Collecting variables at {file_name}:{line} (sample {len(collected_vars) + 1}/{max_samples})"
                        )
                        vars_dict = session.get_variables_at_breakpoint(collect_config["variables"], frame_id)
                        collected_vars.append(
                            {
                                "sample_index": len(collected_vars),
                                "file": file_name,
                                "line": line,
                                "variables": vars_dict,
                            }
                        )

            # 5. Run trace validation with callback
            timeout = arguments.get("timeout", 300)
            logger.info(f"Running trace validation (timeout: {timeout}s)...")

            # Only pass callback if evaluate or collect_variables is specified
            # Use asyncio.to_thread to avoid blocking the event loop
            if "evaluate" in arguments or "collect_variables" in arguments:
                stats = await asyncio.to_thread(
                    session.run_until_done, timeout=timeout, on_breakpoint_hit=on_breakpoint_hit
                )
            else:
                stats = await asyncio.to_thread(session.run_until_done, timeout=timeout)

            # 6. Build result
            execution_time = time.time() - start_time

            result = {"statistics": self._format_statistics(stats), "execution_time": execution_time}

            # Add Phase 3 results if available
            if evaluated_results:
                result["evaluated_expressions"] = evaluated_results
                logger.info(f"Evaluated {len(evaluated_results)} expression(s)")

            if collected_vars:
                result["collected_variables"] = collected_vars
                logger.info(f"Collected {len(collected_vars)} variable sample(s)")

            logger.info(f"Trace validation completed in {execution_time:.2f}s")
            logger.info(f"Total hits: {stats.total_hits}")

            return result

        finally:
            # Always close session
            logger.info("Closing debug session...")
            session.close()

    def _create_session(self, args: dict[str, Any]) -> DebugSession:
        """Create DebugSession from arguments."""
        return DebugSession(
            spec_file=args["spec_file"],
            config_file=args["config_file"],
            trace_file=args["trace_file"],
            work_dir=args["work_dir"],
            tla_jar=args.get("tla_jar"),
            community_jar=args.get("community_jar"),
            host=args.get("host", "127.0.0.1"),
            port=args.get("port", 4712),
        )

    def _parse_breakpoints(self, bp_list: list[dict]) -> list[Breakpoint]:
        """Parse breakpoint list from arguments."""
        breakpoints = []
        for bp in bp_list:
            breakpoints.append(
                Breakpoint(
                    line=bp["line"],
                    file=bp.get("file"),
                    condition=bp.get("condition"),
                    description=bp.get("description", f"Line {bp['line']}"),
                )
            )
        return breakpoints

    def _format_statistics(self, stats) -> dict[str, Any]:
        """Format BreakpointStatistics to dict."""
        return {
            "total_hits": stats.total_hits,
            "breakpoints": [
                {
                    "file": hit.file,
                    "line": hit.line,
                    "description": hit.description,
                    "hit_count": hit.hit_count,
                    "was_hit": hit.hit_count > 0,
                }
                for hit in stats.hits
            ],
            "never_hit": [
                {"file": hit.file, "line": hit.line, "description": hit.description} for hit in stats.get_never_hit()
            ],
        }
__SPECULAR_FILE_END__
cat > 'tools/trace_debugger/src/tla_mcp/handlers/trace_info.py' <<'__SPECULAR_FILE_END__'
"""Handler for get_trace_info tool."""

import os
from typing import Any

from ..utils.errors import ExecutionError
from .base import BaseHandler


class TraceInfoHandler(BaseHandler):
    """Handler for get_trace_info tool.

    This tool reads basic information about a trace file without
    running TLC. Useful for quickly checking trace size and content.
    """

    @property
    def tool_name(self) -> str:
        return "get_trace_info"

    @property
    def argument_schema(self) -> dict[str, Any]:
        return {
            "type": "object",
            "properties": {
                "trace_file": {"type": "string", "description": "Path to trace file (absolute or relative)"}
            },
            "required": ["trace_file"],
        }

    async def execute(self, arguments: dict[str, Any]) -> dict[str, Any]:
        """Get trace file information.

        Args:
            arguments: Validated arguments with trace_file

        Returns:
            Dict with trace file information:
            - line_count: Number of lines in trace
            - file_size_bytes: File size in bytes
            - first_lines: First 5 lines
            - last_lines: Last 5 lines

        Raises:
            ExecutionError: If file doesn't exist or can't be read
        """
        trace_file = arguments["trace_file"]

        # Check if file exists
        if not os.path.exists(trace_file):
            raise ExecutionError(
                f"Trace file not found: {trace_file}", details={"trace_file": trace_file, "exists": False}
            )

        # Check if it's a file (not directory)
        if not os.path.isfile(trace_file):
            raise ExecutionError(
                f"Path is not a file: {trace_file}", details={"trace_file": trace_file, "is_file": False}
            )

        try:
            # Read file
            with open(trace_file, encoding="utf-8") as f:
                lines = f.readlines()

            # Get file size
            file_size = os.path.getsize(trace_file)

            # Prepare sample lines
            num_lines = len(lines)
            first_lines = [line.strip() for line in lines[:5]]
            last_lines = [line.strip() for line in lines[-5:]] if num_lines > 5 else []

            return {
                "line_count": num_lines,
                "file_size_bytes": file_size,
                "first_lines": first_lines,
                "last_lines": last_lines,
                "trace_file": trace_file,
            }

        except UnicodeDecodeError as e:
            raise ExecutionError(
                f"Failed to read trace file (encoding error): {e}", details={"trace_file": trace_file, "error": str(e)}
            ) from e
        except OSError as e:
            raise ExecutionError(
                f"Failed to read trace file: {e}", details={"trace_file": trace_file, "error": str(e)}
            ) from e
__SPECULAR_FILE_END__
cat > 'tools/trace_debugger/src/tla_mcp/handlers/trace_validation.py' <<'__SPECULAR_FILE_END__'
"""Handler for run_trace_validation tool.

This tool runs TLC directly (without debugger mode) for simple trace validation.
It provides concise feedback suitable for AI agents.
"""

import asyncio
import os
import re
from typing import Any

from ..utils.errors import ExecutionError
from ..utils.logger import logger
from .base import BaseHandler


class TraceValidationHandler(BaseHandler):
    """Handler for run_trace_validation tool.

    Runs TLC trace validation directly and provides concise, actionable feedback.
    """

    @property
    def tool_name(self) -> str:
        return "run_trace_validation"

    @property
    def argument_schema(self) -> dict[str, Any]:
        return {
            "type": "object",
            "properties": {
                "spec_file": {"type": "string", "description": "TLA+ spec file name (e.g., 'Traceetcdraft.tla')"},
                "config_file": {"type": "string", "description": "TLC config file name (e.g., 'Traceetcdraft.cfg')"},
                "trace_file": {"type": "string", "description": "Trace file path (relative to work_dir or absolute)"},
                "work_dir": {"type": "string", "description": "Working directory (absolute path)"},
                "timeout": {"type": "integer", "default": 300, "description": "Timeout in seconds (default: 300)"},
                "tla_jar": {"type": "string", "description": "Path to tla2tools.jar (optional)"},
                "community_jar": {"type": "string", "description": "Path to CommunityModules-deps.jar (optional)"},
                "include_last_state": {
                    "type": "boolean",
                    "default": False,
                    "description": "Include full content of the last matched state (default: false). This state is rarely useful for debugging since it's the last SUCCESSFUL match before failure.",
                },
            },
            "required": ["spec_file", "config_file", "trace_file", "work_dir"],
        }

    async def execute(self, arguments: dict[str, Any]) -> dict[str, Any]:
        """Execute trace validation.

        Returns:
            Dict with validation result:
            - status: "success" | "trace_mismatch" | "error"
            - For trace_mismatch:
              - last_state_number: The last state number in counterexample
              - failed_trace_line: The l value (trace line that failed)
              - last_state: Content of the last state
              - suggestion: Debugging suggestion
            - For error:
              - raw_output: Full TLC output
        """
        # Get JAR paths
        tla_jar, community_jar = self._get_jar_paths(arguments)

        # Build command
        cmd = self._build_command(arguments, tla_jar, community_jar)

        # Run TLC
        logger.info(f"Running TLC: {' '.join(cmd)}")
        output = await self._run_tlc(cmd, arguments)

        # Parse output
        include_last_state = arguments.get("include_last_state", False)
        return self._parse_output(output, include_last_state)

    def _get_jar_paths(self, args: dict[str, Any]) -> tuple[str, str]:
        """Get TLA+ JAR paths."""
        tla_jar = args.get("tla_jar")
        community_jar = args.get("community_jar")

        if tla_jar is None or community_jar is None:
            specular_root = os.environ.get("SPECULAR_ROOT")
            if specular_root:
                default_lib = os.path.join(specular_root, "lib")
            else:
                # Calculate relative to this file
                this_file = os.path.abspath(__file__)
                handlers_dir = os.path.dirname(this_file)
                tla_mcp_dir = os.path.dirname(handlers_dir)
                src_dir = os.path.dirname(tla_mcp_dir)
                tool_dir = os.path.dirname(src_dir)
                tools_dir = os.path.dirname(tool_dir)
                specular_root = os.path.dirname(tools_dir)
                default_lib = os.path.join(specular_root, "lib")

            tla_jar = tla_jar or os.path.join(default_lib, "tla2tools.jar")
            community_jar = community_jar or os.path.join(default_lib, "CommunityModules-deps.jar")

        return tla_jar, community_jar

    def _build_command(self, args: dict[str, Any], tla_jar: str, community_jar: str) -> list:
        """Build TLC command."""
        classpath = f"{tla_jar}:{community_jar}"
        metadir = args.get("metadir", "/tmp/tlc_validation")
        return [
            "java",
            "-XX:+UseParallelGC",
            "-Xmx4G",
            "-cp",
            classpath,
            "tlc2.TLC",
            "-config",
            args["config_file"],
            args["spec_file"],
            "-lncheck",
            "final",
            "-metadir",
            metadir,
            "-fpmem",
            "0.9",
        ]

    async def _run_tlc(self, cmd: list, args: dict[str, Any]) -> str:
        """Run TLC and return output."""
        env = os.environ.copy()
        env["JSON"] = args["trace_file"]

        timeout = args.get("timeout", 300)

        try:
            process = await asyncio.create_subprocess_exec(
                *cmd, cwd=args["work_dir"], stdout=asyncio.subprocess.PIPE, stderr=asyncio.subprocess.STDOUT, env=env
            )

            stdout, _ = await asyncio.wait_for(process.communicate(), timeout=timeout)

            return stdout.decode("utf-8", errors="replace")

        except asyncio.TimeoutError as e:
            process.kill()
            raise ExecutionError(f"TLC timed out after {timeout} seconds", details={"timeout": timeout}) from e
        except Exception as e:
            raise ExecutionError(f"Failed to run TLC: {e}", details={"command": " ".join(cmd)}) from e

    def _parse_output(self, output: str, include_last_state: bool = False) -> dict[str, Any]:
        """Parse TLC output and return structured result."""
        # Check for success
        if "Model checking completed. No error has been found." in output:
            # The last count is the final total; earlier ones are progress lines.
            state_counts = re.findall(r"(\d+) states generated", output)
            states = int(state_counts[-1]) if state_counts else 0

            # With no initial state TLC has no behavior to check, so every property holds.
            no_initial_state = re.search(r"Finished computing initial states: 0 distinct states? generated", output)
            if no_initial_state or (state_counts and states == 0):
                return {
                    "status": "trace_mismatch",
                    "failed_trace_line": 0,
                    "last_state_number": 0,
                    "states_generated": 0,
                    "message": "TLC found no initial state, so no trace event was checked",
                    "suggestion": (
                        "TLC found no initial state, so no trace event was checked. Compare TraceInit, and the "
                        "constants and assumptions the trace spec reads from the trace, with the start of the trace."
                    ),
                }

            return {"status": "success", "states_generated": states, "message": "Trace validation passed"}

        # Check for temporal property violation (trace mismatch)
        if "Error: Temporal properties were violated." in output:
            return self._parse_trace_mismatch(output, include_last_state)

        # Other error - return raw output
        return {"status": "error", "message": "TLC reported an error", "raw_output": output}

    def _parse_trace_mismatch(self, output: str, include_last_state: bool = False) -> dict[str, Any]:
        """Parse trace mismatch output."""
        # Find all states with their l values
        # Pattern: "State N: <...>" followed by "/\ l = M"
        state_pattern = re.compile(r"State (\d+):.*?/\\ l = (\d+)", re.DOTALL)
        states = state_pattern.findall(output)

        if not states:
            return {
                "status": "trace_mismatch",
                "message": "Trace validation failed but could not parse state info",
                "raw_output": output,
            }

        # Get last state info
        last_state_number = int(states[-1][0])
        failed_trace_line = int(states[-1][1])

        # Extract states generated
        states_match = re.search(r"(\d+) states generated", output)
        states_generated = int(states_match.group(1)) if states_match else last_state_number

        result = {
            "status": "trace_mismatch",
            "last_state_number": last_state_number,
            "failed_trace_line": failed_trace_line,
            "states_generated": states_generated,
            "suggestion": (
                f"Trace validation failed at trace line {failed_trace_line}. "
                f"Use run_trace_debugging with breakpoint condition "
                f"'TLCGet(\"level\") = {last_state_number}' to debug."
            ),
        }

        # Only include last_state if explicitly requested
        if include_last_state:
            result["last_state"] = self._extract_last_state(output, last_state_number)

        return result

    def _extract_last_state(self, output: str, state_number: int) -> str:
        """Extract the content of the last state."""
        # Find the start of the last state
        pattern = f"State {state_number}:"
        start_idx = output.rfind(pattern)
        if start_idx == -1:
            return ""

        # Find the end (next State or stats line)
        end_patterns = [f"\nState {state_number + 1}:", f"\n{state_number} states generated", "\nFinished in"]

        end_idx = len(output)
        for end_pattern in end_patterns:
            idx = output.find(end_pattern, start_idx)
            if idx != -1 and idx < end_idx:
                end_idx = idx

        # Also look for any number of "N states generated"
        stats_match = re.search(r"\n\d+ states generated", output[start_idx:])
        if stats_match:
            idx = start_idx + stats_match.start()
            if idx < end_idx:
                end_idx = idx

        return output[start_idx:end_idx].strip()
__SPECULAR_FILE_END__
cat > 'tools/trace_debugger/src/tla_mcp/handlers/trace_validation_parallel.py' <<'__SPECULAR_FILE_END__'
"""Handler for run_trace_validation_parallel tool."""

import asyncio
import os
import shutil
import tempfile
from typing import Any

from ..utils.errors import ExecutionError
from ..utils.logger import logger
from .trace_validation import TraceValidationHandler


class ParallelTraceValidationHandler(TraceValidationHandler):
    """Handler for run_trace_validation_parallel tool.

    Runs TLC trace validation for multiple traces concurrently and returns
    a concise summary.
    """

    @property
    def tool_name(self) -> str:
        return "run_trace_validation_parallel"

    @property
    def argument_schema(self) -> dict[str, Any]:
        return {
            "type": "object",
            "properties": {
                "spec_file": {"type": "string", "description": "TLA+ spec file name (e.g., 'Traceetcdraft.tla')"},
                "config_file": {"type": "string", "description": "TLC config file name (e.g., 'Traceetcdraft.cfg')"},
                "trace_files": {
                    "type": "array",
                    "description": "List of trace file paths (relative to work_dir or absolute)",
                    "items": {"type": "string"},
                },
                "work_dir": {"type": "string", "description": "Working directory (absolute path)"},
                "timeout": {"type": "integer", "default": 300, "description": "Timeout in seconds (default: 300)"},
                "tla_jar": {"type": "string", "description": "Path to tla2tools.jar (optional)"},
                "community_jar": {"type": "string", "description": "Path to CommunityModules-deps.jar (optional)"},
            },
            "required": ["spec_file", "config_file", "trace_files", "work_dir"],
        }

    async def execute(self, arguments: dict[str, Any]) -> dict[str, Any]:
        """Execute trace validation for multiple traces in parallel."""
        trace_files = arguments["trace_files"]
        if not trace_files:
            raise ExecutionError("No trace files provided", details={"trace_files": trace_files})

        max_parallel = min(len(trace_files), os.cpu_count() or 1)
        semaphore = asyncio.Semaphore(max_parallel)

        logger.info("Running TLC validation for %d trace(s) with parallelism=%d", len(trace_files), max_parallel)

        async def run_one(trace_file: str) -> dict[str, Any]:
            async with semaphore:
                args = dict(arguments)
                args["trace_file"] = trace_file
                metadir = tempfile.mkdtemp(prefix="tlc_validation_")
                args["metadir"] = metadir

                try:
                    result = await TraceValidationHandler.execute(self, args)
                    condensed = self._condense_result(result)
                except Exception as e:
                    logger.error(f"Validation failed for {trace_file}: {e}")
                    condensed = {
                        "status": "error",
                        "suggestion": f"Validation error: {e}. Run run_trace_validation on this trace for details.",
                    }
                finally:
                    shutil.rmtree(metadir, ignore_errors=True)

                condensed["trace_file"] = trace_file
                return condensed

        results = await asyncio.gather(*[run_one(trace_file) for trace_file in trace_files])

        passed = sum(1 for result in results if result["status"] == "success")
        failed = len(results) - passed

        response = {"status": "success" if not failed else "trace_mismatch", "passed": passed, "failed": failed}

        if failed:
            response["failures"] = self._summarize_status(results)

        return response

    def _condense_result(self, result: dict[str, Any]) -> dict[str, Any]:
        condensed = {"status": result.get("status", "error")}
        suggestion = result.get("suggestion")
        if suggestion:
            condensed["suggestion"] = suggestion
        return condensed

    def _summarize_status(self, results: list[dict[str, Any]]) -> dict[str, str]:
        summary = {}
        for result in results:
            if result["status"] == "success":
                continue
            trace_file = os.path.basename(result["trace_file"])
            summary[trace_file] = result.get(
                "suggestion", "Trace validation failed. Run run_trace_validation on this trace for detailed output."
            )
        return summary
__SPECULAR_FILE_END__
cat > 'tools/trace_debugger/src/tla_mcp/mcp_server.py' <<'__SPECULAR_FILE_END__'
"""TLA+ Trace Debugger MCP Server."""

from mcp import types
from mcp.server import Server
from mcp.server.stdio import stdio_server

from .utils.logger import logger, setup_logging


class TLADebuggerMCPServer:
    """MCP Server for TLA+ Trace Debugger.

    This server exposes TLA+ trace debugging capabilities as MCP tools.
    Tools are registered dynamically and handlers are imported lazily
    to avoid circular dependencies.
    """

    def __init__(self):
        """Initialize the MCP server."""
        # Initialize logging
        setup_logging()

        self.server = Server("tla-trace-debugger")
        self.handlers = {}
        self._register_tools()

    def _register_tools(self):
        """Register all MCP tools.

        Tools are registered using decorators. Handlers are imported
        lazily when needed to avoid import-time dependencies.
        """
        from .handlers.clean_traces import CleanTracesHandler
        from .handlers.spec_validation import SpecValidationHandler
        from .handlers.trace_debugging import TraceDebuggingHandler
        from .handlers.trace_info import TraceInfoHandler
        from .handlers.trace_validation import TraceValidationHandler
        from .handlers.trace_validation_parallel import ParallelTraceValidationHandler

        # Initialize handlers
        self.handlers = {
            "run_trace_validation": TraceValidationHandler(),
            "run_trace_validation_parallel": ParallelTraceValidationHandler(),
            "run_trace_debugging": TraceDebuggingHandler(),
            "get_trace_info": TraceInfoHandler(),
            "validate_spec_syntax": SpecValidationHandler(),
            "clean_traces": CleanTracesHandler(),
        }

        # Register list_tools handler
        @self.server.list_tools()
        async def list_tools() -> list[types.Tool]:
            """List available tools."""
            return [
                types.Tool(
                    name="run_trace_validation",
                    description=(
                        "Run TLC trace validation directly (without debugger). "
                        "Returns concise feedback: success, trace mismatch with debugging suggestion, or error. "
                        "\n\nUse this for initial validation. If it fails, use run_trace_debugging for detailed debugging."
                    ),
                    inputSchema={
                        "type": "object",
                        "properties": {
                            "spec_file": {
                                "type": "string",
                                "description": "TLA+ spec file name (e.g., 'Traceetcdraft.tla')",
                            },
                            "config_file": {
                                "type": "string",
                                "description": "TLC config file name (e.g., 'Traceetcdraft.cfg')",
                            },
                            "trace_file": {
                                "type": "string",
                                "description": "Trace file path (relative to work_dir or absolute)",
                            },
                            "work_dir": {"type": "string", "description": "Working directory (absolute path)"},
                            "timeout": {"type": "integer", "description": "Timeout in seconds (default: 300)"},
                            "tla_jar": {"type": "string", "description": "Path to tla2tools.jar (optional)"},
                            "community_jar": {
                                "type": "string",
                                "description": "Path to CommunityModules-deps.jar (optional)",
                            },
                        },
                        "required": ["spec_file", "config_file", "trace_file", "work_dir"],
                    },
                ),
                types.Tool(
                    name="run_trace_debugging",
                    description=(
                        "Run TLC trace validation with breakpoints and collect statistics. "
                        "Supports optional expression evaluation and variable collection at breakpoints. "
                        "\n\nBasic usage: Set breakpoints and get hit counts to localize issues. "
                        "\n\nAdvanced: Add 'evaluate' to evaluate TLA+ expressions, or 'collect_variables' "
                        "to collect variable values at specific breakpoints."
                    ),
                    inputSchema={
                        "type": "object",
                        "properties": {
                            "spec_file": {"type": "string", "description": "TLA+ spec file name (e.g., 'Raft.tla')"},
                            "config_file": {"type": "string", "description": "TLC config file name (e.g., 'Raft.cfg')"},
                            "trace_file": {
                                "type": "string",
                                "description": "Trace file path (relative to work_dir or absolute)",
                            },
                            "work_dir": {"type": "string", "description": "Working directory (absolute path)"},
                            "breakpoints": {
                                "type": "array",
                                "description": "List of breakpoints to set",
                                "items": {
                                    "type": "object",
                                    "properties": {
                                        "line": {"type": "integer"},
                                        "file": {"type": "string"},
                                        "condition": {"type": "string"},
                                        "description": {"type": "string"},
                                    },
                                    "required": ["line"],
                                },
                            },
                            "timeout": {"type": "integer", "description": "Timeout in seconds (default: 300)"},
                            "tla_jar": {"type": "string", "description": "Path to tla2tools.jar (optional)"},
                            "community_jar": {
                                "type": "string",
                                "description": "Path to CommunityModules-deps.jar (optional)",
                            },
                            "host": {"type": "string", "description": "DAP server host (default: 127.0.0.1)"},
                            "port": {"type": "integer", "description": "DAP server port (default: 4712)"},
                            "evaluate": {
                                "type": "object",
                                "description": "Optional: Evaluate expressions at a breakpoint",
                                "properties": {
                                    "breakpoint_line": {"type": "integer"},
                                    "breakpoint_file": {"type": "string"},
                                    "expressions": {"type": "array", "items": {"type": "string"}},
                                },
                                "required": ["breakpoint_line", "expressions"],
                            },
                            "collect_variables": {
                                "type": "object",
                                "description": "Optional: Collect variable values at a breakpoint",
                                "properties": {
                                    "breakpoint_line": {"type": "integer"},
                                    "breakpoint_file": {"type": "string"},
                                    "variables": {"type": "array", "items": {"type": "string"}},
                                    "max_samples": {"type": "integer"},
                                },
                                "required": ["breakpoint_line", "variables"],
                            },
                        },
                        "required": ["spec_file", "config_file", "trace_file", "work_dir", "breakpoints"],
                    },
                ),
                types.Tool(
                    name="run_trace_validation_parallel",
                    description=(
                        "Run TLC trace validation for **multiple traces**. "
                        "Returns a concise summary of pass/fail counts and failing traces for further debugging. "
                        "\n\nUse this only when finalizing a fix after debugging."
                    ),
                    inputSchema={
                        "type": "object",
                        "properties": {
                            "spec_file": {
                                "type": "string",
                                "description": "TLA+ spec file name (e.g., 'Traceetcdraft.tla')",
                            },
                            "config_file": {
                                "type": "string",
                                "description": "TLC config file name (e.g., 'Traceetcdraft.cfg')",
                            },
                            "trace_files": {
                                "type": "array",
                                "description": "List of trace file paths (relative to work_dir or absolute)",
                                "items": {"type": "string"},
                            },
                            "work_dir": {"type": "string", "description": "Working directory (absolute path)"},
                            "timeout": {"type": "integer", "description": "Timeout in seconds (default: 300)"},
                            "tla_jar": {"type": "string", "description": "Path to tla2tools.jar (optional)"},
                            "community_jar": {
                                "type": "string",
                                "description": "Path to CommunityModules-deps.jar (optional)",
                            },
                        },
                        "required": ["spec_file", "config_file", "trace_files", "work_dir"],
                    },
                ),
                types.Tool(
                    name="get_trace_info",
                    description="Get basic information about a trace file (line count, size, sample lines)",
                    inputSchema={
                        "type": "object",
                        "properties": {"trace_file": {"type": "string", "description": "Path to trace file"}},
                        "required": ["trace_file"],
                    },
                ),
                types.Tool(
                    name="validate_spec_syntax",
                    description="Validate TLA+ spec syntax without running trace validation (quick syntax check)",
                    inputSchema={
                        "type": "object",
                        "properties": {
                            "spec_file": {"type": "string", "description": "TLA+ spec file name"},
                            "config_file": {"type": "string", "description": "TLC config file name"},
                            "work_dir": {"type": "string", "description": "Working directory"},
                            "tla_jar": {"type": "string", "description": "Path to tla2tools.jar (optional)"},
                        },
                        "required": ["spec_file", "config_file", "work_dir"],
                    },
                ),
                types.Tool(
                    name="clean_traces",
                    description=("Delete TTrace output files (.tla/.bin) generated by validating a spec file. "),
                    inputSchema={
                        "type": "object",
                        "properties": {
                            "spec_file": {"type": "string", "description": "Path to the TLA+ spec file"},
                        },
                        "required": ["spec_file"],
                    },
                ),
            ]

        # Register call_tool handler
        @self.server.call_tool()
        async def call_tool(name: str, arguments: dict) -> list[types.TextContent]:
            """Handle tool calls."""
            logger.info(f"========== MCP TOOL CALLED: {name} ==========")
            logger.info(f"Arguments keys: {list(arguments.keys())}")

            # Force flush to ensure log is written immediately
            for handler in logger.handlers:
                handler.flush()

            if name not in self.handlers:
                error_msg = f"Unknown tool: {name}"
                logger.error(error_msg)
                return [types.TextContent(type="text", text=f'{{"success": false, "error": "{error_msg}"}}')]

            # Call the handler
            handler = self.handlers[name]
            result = await handler.handle(arguments)

            logger.info(f"Handler returned result, length: {len(result)} chars")
            logger.info("About to return TextContent to MCP client...")

            # Force flush before return
            for h in logger.handlers:
                h.flush()

            return_value = [types.TextContent(type="text", text=result)]
            logger.info(f"Returning {len(return_value)} TextContent item(s)")

            # Force flush after creating return value
            for h in logger.handlers:
                h.flush()

            return return_value

    async def run(self):
        """Run the MCP server using stdio transport."""
        logger.info("Starting TLA+ Trace Debugger MCP Server...")
        logger.info(f"Registered {len(self.handlers)} tools")

        async with stdio_server() as (read_stream, write_stream):
            await self.server.run(read_stream, write_stream, self.server.create_initialization_options())
__SPECULAR_FILE_END__
cat > 'tools/trace_debugger/src/tla_mcp/utils/__init__.py' <<'__SPECULAR_FILE_END__'
"""MCP utilities."""

from .errors import ExecutionError, MCPError, ValidationError
from .formatters import format_error_response
from .logger import logger
from .validators import validate_arguments

__all__ = [
    "MCPError",
    "ValidationError",
    "ExecutionError",
    "logger",
    "validate_arguments",
    "format_error_response",
]
__SPECULAR_FILE_END__
cat > 'tools/trace_debugger/src/tla_mcp/utils/errors.py' <<'__SPECULAR_FILE_END__'
"""Custom exceptions for MCP server."""


class MCPError(Exception):
    """Base exception for MCP errors."""

    pass


class ValidationError(MCPError):
    """Argument validation error."""

    pass


class ExecutionError(MCPError):
    """Tool execution error."""

    def __init__(self, message: str, details: dict = None):
        super().__init__(message)
        self.details = details or {}
__SPECULAR_FILE_END__
cat > 'tools/trace_debugger/src/tla_mcp/utils/formatters.py' <<'__SPECULAR_FILE_END__'
"""Response formatting utilities."""

import json
from typing import Any


def format_error_response(tool_name: str, error_type: str, error_message: str, **kwargs) -> str:
    """Format error response as JSON string.

    Args:
        tool_name: Name of the tool that failed
        error_type: Type of error (ValidationError, ExecutionError, etc.)
        error_message: Error message
        **kwargs: Additional fields to include in response

    Returns:
        JSON string of error response
    """
    result = {"success": False, "tool": tool_name, "error_type": error_type, "error_message": error_message}
    result.update(kwargs)
    return json.dumps(result, indent=2)


def format_success_response(data: dict[str, Any]) -> str:
    """Format success response as JSON string.

    Args:
        data: Response data

    Returns:
        JSON string of success response
    """
    result = {"success": True}
    result.update(data)
    return json.dumps(result, indent=2)
__SPECULAR_FILE_END__
cat > 'tools/trace_debugger/src/tla_mcp/utils/logger.py' <<'__SPECULAR_FILE_END__'
"""Logging utilities for MCP server.

This module provides centralized logging configuration, ensuring that:
1. Logs are persisted to files with rotation.
2. No logs leak to stdout (which corrupts MCP protocol).
3. Logs are formatted consistently with timestamps and context.
"""

import logging
import logging.handlers
import os
import sys

# Default log directory
DEFAULT_LOG_DIR = os.path.join(os.path.expanduser("~"), ".specular", "logs", "trace_debugger")


def setup_logging(
    name: str = "tla-debugger-mcp", log_dir: str = DEFAULT_LOG_DIR, level: int = logging.INFO
) -> logging.Logger:
    """Configure and return the root logger.

    Args:
        name: Logger name.
        log_dir: Directory to store log files.
        level: Logging level.

    Returns:
        Configured logger instance.
    """
    # Create log directory
    os.makedirs(log_dir, exist_ok=True)
    log_file = os.path.join(log_dir, "mcp_server.log")

    # Get root logger
    root_logger = logging.getLogger()
    root_logger.setLevel(level)

    # Remove existing handlers to avoid duplication
    if root_logger.hasHandlers():
        root_logger.handlers.clear()

    # Formatter
    formatter = logging.Formatter("[%(asctime)s] [%(levelname)s] [%(name)s] [%(threadName)s] %(message)s")

    # 1. Rotating File Handler
    # Max size 10MB, keep 5 backups
    file_handler = logging.handlers.RotatingFileHandler(
        log_file, maxBytes=10 * 1024 * 1024, backupCount=5, encoding="utf-8"
    )
    file_handler.setFormatter(formatter)
    file_handler.setLevel(level)
    root_logger.addHandler(file_handler)

    # 2. Stderr Handler
    # Strictly use stderr to avoid polluting stdout (MCP channel)
    stderr_handler = logging.StreamHandler(sys.stderr)
    stderr_handler.setFormatter(formatter)
    stderr_handler.setLevel(level)
    root_logger.addHandler(stderr_handler)

    # Log startup info
    logger = logging.getLogger(name)
    logger.info(f"Logging initialized. Writing to {log_file}")
    logger.info(f"Log level: {logging.getLevelName(level)}")

    return logger


class StdoutGuard:
    """Context manager to guard against accidental stdout writes."""

    class DevNull:
        def write(self, msg):
            pass

        def flush(self):
            pass

    def __enter__(self):
        self.original_stdout = sys.stdout
        # We can't actually replace stdout if we want the MCP server to work,
        # because the MCP server WRITES to stdout.
        # So this guard is tricky.
        # Instead of replacing it globally, we rely on the fact that
        # the MCP library writes to the original stdout.
        # If we redirect sys.stdout to stderr, then 'print()' calls will go to stderr,
        # which is safe.
        # BUT we must ensure the MCP writer still has access to the real stdout.
        # Since we are using the 'mcp' library, we need to check how it writes.

        # Strategy: Redirect sys.stdout to sys.stderr so that 'print()' is safe.
        # We assume the MCP server explicitly uses the transport's output stream,
        # or we might break it if it relies on sys.stdout directly.

        # Let's check mcp_server.py first before implementing this aggressively.
        pass

    def __exit__(self, exc_type, exc_val, exc_tb):
        pass


# Initialize a default logger instance for modules that import 'logger' directly
# This ensures they have something to use even if setup_logging isn't called yet
logger = logging.getLogger("tla-debugger-mcp")
__SPECULAR_FILE_END__
cat > 'tools/trace_debugger/src/tla_mcp/utils/validators.py' <<'__SPECULAR_FILE_END__'
"""Argument validation utilities."""

from typing import Any

import jsonschema

from .errors import ValidationError


def validate_arguments(arguments: dict[str, Any], schema: dict[str, Any]) -> dict[str, Any]:
    """Validate arguments against JSON schema.

    Args:
        arguments: Arguments to validate
        schema: JSON schema

    Returns:
        Validated arguments (with defaults applied)

    Raises:
        ValidationError: If validation fails
    """
    try:
        # Validate against schema
        jsonschema.validate(instance=arguments, schema=schema)

        # Apply defaults
        validated = _apply_defaults(arguments, schema)

        return validated

    except jsonschema.ValidationError as e:
        raise ValidationError(f"Invalid arguments: {e.message}") from e
    except jsonschema.SchemaError as e:
        raise ValidationError(f"Invalid schema: {e.message}") from e


def _apply_defaults(arguments: dict[str, Any], schema: dict[str, Any]) -> dict[str, Any]:
    """Apply default values from schema to arguments.

    Args:
        arguments: Input arguments
        schema: JSON schema with defaults

    Returns:
        Arguments with defaults applied
    """
    result = arguments.copy()

    if "properties" in schema:
        for prop_name, prop_schema in schema["properties"].items():
            if prop_name not in result and "default" in prop_schema:
                result[prop_name] = prop_schema["default"]

    return result
__SPECULAR_FILE_END__
: > 'tools/trace_debugger/src/utils/__init__.py'

# --- files whose upstream copy has no trailing newline ---
strip_final_newline 'tools/cfa/src/main/java/grammar/TLAPlusLexer.g4'
strip_final_newline 'tools/cfa/src/main/java/parser/ColumnBasedJunctionContext.java'
strip_final_newline 'tools/cfa/src/main/java/parser/JunctionListContext.java'
strip_final_newline 'tools/cfa/src/main/java/parser/TLAPlusLexer.interp'
strip_final_newline 'tools/cfa/src/main/java/parser/TLAPlusLexerBase.java'
strip_final_newline 'tools/cfa/src/main/java/parser/TLAPlusParser.interp'

# --- executable bits ---
chmod +x 'tools/cfa/run.sh'
chmod +x 'tools/trace_debugger/mcp_server.py'

# --- integrity manifest (sha256 of every file in this part) ---
cat > "$MANIFEST" <<'__SPECULAR_FILE_END__'
8f0089f51005367a51625886b82c7e8d00515736eef66fc2044bb2f4d0cb46cf  src/specular/single_session.py
3326f87c78381de15460cfc1ae32b2754ea91f4119197e23f64c7362dc44d68b  src/specular/skill_install.py
c4c93455b87772338a60bd5bd81480b74551da3eeff6847e4137c1c31d00ae41  src/specular/skill_refs.py
5c769e28ea0ee155cffb2bc48371280aa247927603fbb5632a7e7dd326265ea3  src/specular/snapshotlib.py
7abbde62195e794fda9a7062ec73ff9710770fc0d27297791175a5849b6135b6  src/specular/stop_gate.py
eda7ddddd7d0b7046e2f495ca82f651208229efcb811fae74aa277dcb2e5da55  src/specular/tlc_resources.py
0108a89ae95fb5bc7b94c6d6374fd179b7aa014208a9820d746a96ed581924f2  src/specular/tlc_tasks.py
d72e5514e9f310036ca329e43827d113ef489be442fccaa94148bfaf2fd3f7ec  tools/cfa/PrintCFG.java
724454738cbe1f637c0a5075f35f16b494dc5b75cd73224dbbdf534875629bef  tools/cfa/README.md
6579ff052c7b3a7649c2ecc5783314646eb8a673cd7ed0edc8c70a1d36b89a31  tools/cfa/pom.xml
b2a31e4574ff526482014f7b9c197b400c97646c682b38b3a310ae607164ebd6  tools/cfa/run.sh
6f550cf459e63127b73b684aa52d87b13ee5f89a6d3f8c3d39ef156e040c1f2a  tools/cfa/src/main/java/CFG/CFGCALLEdge.java
d729740fbb4099dda878e29f70ec907a55c666e0494899e6e58498ddcbde91c9  tools/cfa/src/main/java/CFG/CFGCALLGraph.java
bbd2a4f2372f3ecf9d1f6216889c6cc6207508f25d307486c1f497ddeb404ce6  tools/cfa/src/main/java/CFG/CFGFuncNode.java
2cd0aea3f65bddf428655cbd5abffc7089b89f27ddb313fb93584e32f7493554  tools/cfa/src/main/java/CFG/CFGStmtNode.java
a590832bcb6d5fc68654f27096d271b346937cbed759f36afce28c4cb786d269  tools/cfa/src/main/java/CFG/CFGVarChangeAnalyzer.java
3706b411c4f5d33eb3922b1ad700516dd0f307aa14127215ae07cb265bd7377f  tools/cfa/src/main/java/CFG/SANYCFGBuilder.java
82e1e692ee777529b249f15c80dbcb66f693c90b179b050a2702ffd3893efd39  tools/cfa/src/main/java/CFG/SANYTransformerCli.java
1c3e1fb04346a2899a6854a8c9c5ff07fdf0e3a2eae2b42f5abf3e6fc1a78728  tools/cfa/src/main/java/CFG/VAVAnalyzer.java
737ca22f178131e03a75bba6a1217500f4e27386fc4029e42c2526dadfece070  tools/cfa/src/main/java/RealCFGTest.java
15de481391e49fa638d2c1b61effbc6034aa1a2183f274701d0955de6de2c826  tools/cfa/src/main/java/grammar/TLAPlusLexer.g4
1b2f8f0450cf2c4ac55b750e02a85997870aaef0c5143da4fef0cd8cbfeae5e8  tools/cfa/src/main/java/grammar/TLAPlusParser.g4
f02481c76642f7258f441db4c608f5318ed541b20d00f56bd7be2e96c1e365af  tools/cfa/src/main/java/parser/ColumnBasedJunctionContext.java
40fcab9ccdf656ced456f3ebf72f432b021c4fb758bddfe266291c206f7aa107  tools/cfa/src/main/java/parser/JunctionListContext.java
4b6da0940f3a26a91519cc5d15bfe0571223ab2d16f2e53a93bfa9511832e071  tools/cfa/src/main/java/parser/TLAPlusLexer.interp
021f29c9dbf57bc468daec9fe35ff6b9687d411a26d459abfd7a925a73222385  tools/cfa/src/main/java/parser/TLAPlusLexer.tokens
2dc10f8c24120b0a855fef3d7f8b1185e1a6c17efd6b306614930d85ab1fb3f0  tools/cfa/src/main/java/parser/TLAPlusLexerBase.java
9dfd413b751d1e202c332f3c6aacc02a944c2e32cd308d5669459a20ce53c0cd  tools/cfa/src/main/java/parser/TLAPlusParser.interp
021f29c9dbf57bc468daec9fe35ff6b9687d411a26d459abfd7a925a73222385  tools/cfa/src/main/java/parser/TLAPlusParser.tokens
4d0410dc5df6d32c1b4140bdf1ca57f35c9b7d07d7b24f9377a03881038b3423  tools/cfa/src/main/java/printer/CFGFuncToStr.java
4c5cbb0d9381ee127ee69cf52c78d77000031ad72a648fc57a1739ded64c3d17  tools/cfa/src/main/java/printer/CFGGraphToStr.java
2184f6969e25d512bb284733f0de24695797a186e8b55b6bcd4c9034ef060b4e  tools/cfa/src/main/java/printer/CFGNodeToStr.java
448d076d8fad10e35e86f08bcbdd25c5f51cf980123641d102bf29bc52eb2ec8  tools/context_control/compact.py
865878bff90304f4edcaa9b2494652604536ef5f02f1ba2f108ea6446829784d  tools/context_control/mcp_server.py
9142b4537f1ff2f8832af358d8ab4d0274350c8dd94bd9b61b1d9d996bf6cec8  tools/context_control/pi-extension.js
fe789209b56cf26754379758ea66cb3ec627d360af087434faed9b4ccc262a47  tools/context_control/request.py
027c01fc48d951d56e5a5a3588231916bb5f4bbe0ef69b4dca9fd5d2acffc141  tools/context_control/requirements.txt
62d8b2f774a0626bf20a9594f9ec2a707b873e4089b91f5fb1bb6ed6027c97e1  tools/inv_checking_tool/README.md
0b9d438d65ac21a7e4808c440fb2cfa776dd82dc760cddf45491c22645692f5b  tools/inv_checking_tool/__init__.py
c5c3c9d587a543acf6e007dc6e953ecaa4300b6581dd0d81b8e92adbc4194615  tools/inv_checking_tool/__main__.py
e966e52403388a4da65e32ec5b1f551bd22cb13c8b0b29397aa62f684adfa0a0  tools/inv_checking_tool/mcp_server.py
63f6169f1b1691dfba0b5572da4176eac980bba52704fdfb5f34049b358c1f89  tools/inv_checking_tool/src/__init__.py
c2fad4caf6111a70087f45c400982147f7f8fab6f574e211721733ee98d7fc88  tools/inv_checking_tool/src/cli.py
406d655600716d53024234e685605ed3e44c5058023309c0514db190cb25526f  tools/inv_checking_tool/src/mcp/__init__.py
5b77ca844f7649e8d048c6cd64a531814b19df65af3a8aa59eaa0d1f52844871  tools/inv_checking_tool/src/mcp/handlers/__init__.py
57ad3486decf322aa284d9aa6ef8dac181aee93c43540c9b8ee5d0aa57ffbcf9  tools/inv_checking_tool/src/mcp/handlers/base.py
9e9cca6c8bdb2c894df21f2edcf3aaa7c2e5fc64fa4f0607ca72b2ae088d80db  tools/inv_checking_tool/src/mcp/handlers/compare.py
7a7ca89f0a9b2d422bb77feb93a48000e57dd2320ffb8d3efc9510702fa0e88c  tools/inv_checking_tool/src/mcp/handlers/state.py
c925bb56df895af2a265e64aa48469d58848c9ba4adee48d0277650728ab3344  tools/inv_checking_tool/src/mcp/handlers/summary.py
de3320d1c3bbe33a8e0a30c9898e926f53e9b9141bb41c2a6e8e708115d86ab6  tools/inv_checking_tool/src/mcp/handlers/trace_replay.py
69bc8ea0d21cccf74308e12fb39fe56ce6c5c108783db0aea55d4ad74116b899  tools/inv_checking_tool/src/mcp/server.py
53826eba2ee41ef62d4cb464448639ee2e4d19d584c77be6af6b77c926fa8f3d  tools/inv_checking_tool/src/tlc_output_reader.py
d55b715ec52c766212f851382828c328e2378307bb34cc391db2c47ff8ab2eec  tools/inv_checking_tool/src/trace_reader.py
2469ceca05386e2a50645bda6156807640a3235a04734bf3ff424782a6906f9c  tools/inv_checking_tool/src/trace_replay_tool.py
2faba72bc867a015a25b2a3891733009af09c263840885039e1fc0039e00e19d  tools/inv_checking_tool/src/utils/__init__.py
cd5ca1b4246c2a4bf405dbacc48882883d847b3bbd64e7d7ca9d05c1a0d2c2f4  tools/inv_checking_tool/src/utils/path_parser.py
07dfd90b68e4537773096b360187a1f677a7a40edfa6ad2a60b57c134416b1e8  tools/inv_checking_tool/src/utils/preprocessing.py
c8e413d8324ef0f9f1e2238efd78b43278c81c69b979d7ea042f6cbf015b8525  tools/spec_analyzer/mcp_server.py
4affb1f1c7619980462072982c027479b18f290faee8b5a2806bb5c1b794c61e  tools/spec_analyzer/requirements.txt
391824184d2573ab46b4bf424686218d4b033fdf72b0c671358ea85bc7b27d58  tools/spec_analyzer/src/__init__.py
9ae8925ecea64f3135ebd48c9d2f4ca3c4319d6411f4f37c6e81ff630f00e331  tools/spec_analyzer/src/spec_mcp/__init__.py
4e1c70d76263277c1ca8075ae4db7df72d14b151cf1268c3c906cf3bd083e23c  tools/spec_analyzer/src/spec_mcp/handlers/__init__.py
e5f30f4a06eb91a71abbd61030a2f1203650e2fb9cffa61037ca5186f1b964f8  tools/spec_analyzer/src/spec_mcp/handlers/base.py
78fe06fccc432832c3131621cb3def607d05b27edb104d0ddfd2ac36a7209a84  tools/spec_analyzer/src/spec_mcp/handlers/vav_handler.py
3bafb3d8419702d2f51ed2a7c2729f5606b569dafca06fe67ad47407f5629a0c  tools/spec_analyzer/src/spec_mcp/mcp_server.py
ed29dbc69c4a10d2bed9e7142f935f9d9f6890623b08e298c38585e3ad7bd873  tools/spec_analyzer/src/spec_mcp/utils/__init__.py
d60d7ea6747fb63ab18f9a6c7d1b2cf5890f880836ed607094f7456033ef7d1e  tools/spec_analyzer/src/spec_mcp/utils/errors.py
f48ab39cfe70c2590165e657fdf0019105d860b21a04add94ebbe6338f2c25ca  tools/spec_analyzer/src/spec_mcp/utils/formatters.py
df286a020cdbf5cfef7a5ca0a087fef438ecdf6561d7657582de47aac7a56949  tools/spec_analyzer/src/spec_mcp/utils/logger.py
eb7c9f760f217cd8f2a4336ad2fe415c14548791bcb1c83d9af1476b4a8ca443  tools/spec_analyzer/src/spec_mcp/utils/validators.py
8bdb6aa098481445abbf068cdaf6cea018c09c3f2f7e370466eab213106023fa  tools/tlc_tools/README.md
4b5d73298c59179cd4005744e8f9fc9ad3b2f03bc5c9bf5fdd9c4a2ac1c20b6f  tools/tlc_tools/mcp_server.py
93cfc82a5a90e63c6c6a343c6365243be134d6e46bb4e4b57a6a96c13cc9eb5b  tools/tlc_tools/pi-extension.js
b02645fea29e5a4ae752a455c792ca1ed7e731183766acd6786c6021eaf44f93  tools/tlc_tools/requirements.txt
4b043f36558b2706217920022418f321666fe5aa2f0c02a92db1c698a1c38972  tools/trace_debugger/README.md
793faff2d1e4572e96a689a8c5618d5a0e62d9cb989e4a4155d0c040252d2f8d  tools/trace_debugger/mcp_server.py
63b7d7d74ed0af619b307ec387f5468067fc0f3edc6657d0db5c526a87408e30  tools/trace_debugger/requirements.txt
8031c8bc4d47a90941a6b93607aff963b43477bb1953df0b07c5145df5e2e795  tools/trace_debugger/src/__init__.py
e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855  tools/trace_debugger/src/client/__init__.py
099336e1b5dbf77bf2b27d4fb46e869f10996cfc7b0956e3d14db6fc33403835  tools/trace_debugger/src/client/dap_client.py
70d4e7d99e6ade9b996829cd9f7accae06c6d946c45c5ae42c2c15b611c4b8ef  tools/trace_debugger/src/debugger/__init__.py
1d5a91e983ae73f58245dd97f87355b50811d49cb406db52a11dabe1db1f71b2  tools/trace_debugger/src/debugger/breakpoint.py
e232dc62c6a9baf399c7c1e8fd0e9a347242d1721c0bce14e74cfb6b8507cab0  tools/trace_debugger/src/debugger/session.py
cf386fad31430f69cb7eabca81d35953f10348a23c1a2f70a384c4a9b1c3cc64  tools/trace_debugger/src/debugger/utils.py
e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855  tools/trace_debugger/src/executor/__init__.py
c8e358a54acad45246bd0a04abcc97c30c60aade00a67cdec5e7b0c5baebd101  tools/trace_debugger/src/executor/tlc_process.py
1277003ea71ae103819352467e12f4147138139170d5c941a6ccb409deb60141  tools/trace_debugger/src/tla_mcp/__init__.py
a4135fb479302cd87697c403215ad712f9c4ec89c53b87fb3ccdb71ec808a523  tools/trace_debugger/src/tla_mcp/handlers/__init__.py
543ad449cb8f124774f90a021b81599d4837d09e7fcca87bc2ea5239386d7b51  tools/trace_debugger/src/tla_mcp/handlers/base.py
5362ba8201e0f4f4b418fa981d925871c1046a611476c0023eb8b94f2922e0bd  tools/trace_debugger/src/tla_mcp/handlers/clean_traces.py
115e13889556bc940e8153cd6782f04ba84dac3914136cfc2d3642abba742402  tools/trace_debugger/src/tla_mcp/handlers/spec_validation.py
7367221bc02f2a8d5dde3cfea6acbe35f07b3258edbf4d6fa3141657d0cd2743  tools/trace_debugger/src/tla_mcp/handlers/trace_debugging.py
3fc24f8e726e77dc8805e3c98ba9df8793401dfa3f50a240198feadf3953521e  tools/trace_debugger/src/tla_mcp/handlers/trace_info.py
644eb15ed7d11efea5a8a220554f51485bebcdad993a49dbb91d7f93901c5a8e  tools/trace_debugger/src/tla_mcp/handlers/trace_validation.py
49fd863b62ee0e58ac7b1c788d370734d30c1afff5fa0e245086757bcb78f821  tools/trace_debugger/src/tla_mcp/handlers/trace_validation_parallel.py
6efacd02956e462bfa629b2d316123227e53c75c08535a44dd862444c7b26d0f  tools/trace_debugger/src/tla_mcp/mcp_server.py
a608b01fd56001b6218cba8975f0dc4b107762cf26250c26b7ed11b2345a556c  tools/trace_debugger/src/tla_mcp/utils/__init__.py
d60d7ea6747fb63ab18f9a6c7d1b2cf5890f880836ed607094f7456033ef7d1e  tools/trace_debugger/src/tla_mcp/utils/errors.py
f48ab39cfe70c2590165e657fdf0019105d860b21a04add94ebbe6338f2c25ca  tools/trace_debugger/src/tla_mcp/utils/formatters.py
9c1e7366267328df7624d63d401ad421c319cdd29434f9f7d6e340da37646feb  tools/trace_debugger/src/tla_mcp/utils/logger.py
eb7c9f760f217cd8f2a4336ad2fe415c14548791bcb1c83d9af1476b4a8ca443  tools/trace_debugger/src/tla_mcp/utils/validators.py
e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855  tools/trace_debugger/src/utils/__init__.py
__SPECULAR_FILE_END__

# --- verify this part ---
if command -v sha256sum >/dev/null 2>&1; then
  sha256sum -c --quiet "$MANIFEST" || die "unpacked files do not match the manifest"
  echo "Part 4: all files match the sha256 manifest."
elif command -v shasum >/dev/null 2>&1; then
  shasum -a 256 -c "$MANIFEST" >/dev/null || die "unpacked files do not match the manifest"
  echo "Part 4: all files match the sha256 manifest."
else
  echo "warning: no sha256sum/shasum found; integrity check skipped" >&2
fi
: > "$PREFIX/.specular-install/part4.ok"

# --- finish (part 4 only) ---
for p in 1 2 3; do
  [ -f "$PREFIX/.specular-install/part$p.ok" ] || die "run specular-install-part$p.sh with the same --prefix, then re-run part 4"
done

mkdir -p lib case-studies

# skills/specular-lite/assets/shared.zip is a generated bundle of files that
# are already unpacked by parts 1-4. Rebuild it with the upstream generator.
if command -v python3 >/dev/null 2>&1; then
  mkdir -p skills/specular-lite/assets
  python3 scripts/infra/bundle_lite.py || echo "warning: could not build shared.zip (only the specular-lite skill needs it)" >&2
else
  echo "warning: python3 not found; run 'python3 scripts/infra/bundle_lite.py' later" >&2
fi

echo ""
echo "Specular unpacked to: $PREFIX"
echo ""
echo "Next steps (need Python 3.10+, Java, Maven, network access):"
echo "  cd \"$PREFIX\""
echo "  uv tool install -e .      # or: python3 -m pip install -e ."
echo "  specular setup            # fetches the TLA+ jars, builds venvs and the CFA jar"
echo ""
echo "To supply the jars yourself, put them in $PREFIX/lib/ before 'specular setup':"
echo "  tla2tools.jar  CommunityModules-deps.jar"
