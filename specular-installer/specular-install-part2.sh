#!/usr/bin/env bash
#
# specular-install-part2.sh - Specular 1.6.0 installer, part 2 of 4
#
# Source  : https://github.com/specular-org/Specular
# Commit  : 6137913d50cf54e7f6a878804fd4130bed197e68
# License : see the LICENSE file written by part 1 (upstream license)
#
# This part contains: skills/ specular src/  (from skills/spec_generation/examples/cometbft/instrumentation-spec.md to src/specular/confirmlib.py)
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

PART=2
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
mkdir -p 'skills'
mkdir -p 'skills/spec_generation'
mkdir -p 'skills/spec_generation/examples'
mkdir -p 'skills/spec_generation/examples/cometbft'
mkdir -p 'skills/spec_generation/examples/dpdk-ring'
mkdir -p 'skills/spec_generation/references'
mkdir -p 'skills/specular-lite'
mkdir -p 'skills/specular-lite/references'
mkdir -p 'skills/specular-lite/scripts'
mkdir -p 'skills/tla-checking-workflow'
mkdir -p 'skills/tla-checking-workflow/references'
mkdir -p 'skills/tla-trace-workflow'
mkdir -p 'skills/tla-trace-workflow/references'
mkdir -p 'skills/validation-workflow'
mkdir -p 'skills/validation-workflow/examples'
mkdir -p 'skills/validation-workflow/references'
mkdir -p 'skills/writing-modeling-guidance'
mkdir -p 'src/specula'
mkdir -p 'src/specular'
mkdir -p 'src/specular/adapters'
mkdir -p 'src/specular/adapters/utils'

# --- files (verbatim upstream content) ---
cat > 'skills/spec_generation/examples/cometbft/instrumentation-spec.md' <<'__SPECULAR_FILE_END__'
# Instrumentation Spec: CometBFT Consensus

Maps TLA+ spec actions to source code locations for trace generation.

## Section 1: Trace Event Schema

### Event Envelope

```json
{
  "tag": "trace",
  "timestamp": "<ISO8601>",
  "event": {
    "name": "<action_name>",
    "nid": "<server_id>",
    "state": {
      "height": <int>,
      "round": <int>,
      "step": "<StepName>",
      "lockedRound": <int>,
      "lockedValue": "<value_or_nil>",
      "validRound": <int>,
      "validValue": "<value_or_nil>"
    },
    "msg": {  // optional, for message events
      "source": "<sender_id>",
      "dest": "<receiver_id>",
      "type": "<msg_type>",
      "value": "<value_or_nil>",
      "round": <int>,
      "ve": "<vote_extension_value>"
    }
  }
}
```

### State Fields

| Implementation Field | TLA+ Variable | Access Method |
|---------------------|---------------|---------------|
| `cs.Height` | `height` | `RoundState.Height` |
| `cs.Round` | `round` | `RoundState.Round` |
| `cs.Step` | `step` | `RoundState.Step.String()` |
| `cs.LockedRound` | `lockedRound` | `RoundState.LockedRound` |
| `cs.LockedBlock.Hash()` | `lockedValue` | `RoundState.LockedBlock.Hash().String()` or `"nil"` |
| `cs.ValidRound` | `validRound` | `RoundState.ValidRound` |
| `cs.ValidBlock.Hash()` | `validValue` | `RoundState.ValidBlock.Hash().String()` or `"nil"` |

### Message Fields

| Implementation Field | TLA+ Field | Notes |
|---------------------|------------|-------|
| `vote.ValidatorAddress` | `msg.source` | Hex-encoded address |
| `proposal.Signature signer` | `msg.source` | Proposer address |
| Receiving node | `msg.dest` | Node emitting the event |
| `vote.BlockID.Hash` | `msg.value` | Hex or `"nil"` for nil votes |
| `vote.Round` | `msg.round` | Vote round |
| `vote.Extension` | `msg.ve` | Base64 or `"NoVE"` for nil precommits |

## Section 2: Action-to-Code Mapping

### 1. EnterNewRound

- **Spec action**: `EnterNewRound(i, r)`
- **Code location**: `consensus/state.go:1066-1131`
- **Trigger point**: After step transition at line 1114 (`cs.Step = RoundStepNewRound`)
- **Trace event name**: `"EnterNewRound"`
- **Fields**: State snapshot (height, round, step)
- **Notes**: Fires after validators updated (line 1084-1088). Round 0 may be delayed by `CreateEmptyBlocksInterval`.

### 2. EnterPropose

- **Spec action**: `EnterPropose(i)`
- **Code location**: `consensus/state.go:1157-1214`
- **Trigger point**: After step transition at line 1172 (`cs.Step = RoundStepPropose`)
- **Trace event name**: `"EnterPropose"`
- **Fields**: State snapshot
- **Notes**: If proposer, `defaultDecideProposal` (line 1209) creates proposal before this event. Capture after step set but before proposal broadcast.

### 3. ReceiveProposal

- **Spec action**: `ReceiveProposal(i, m)`
- **Code location**: `consensus/state.go:1920-1967` (`defaultSetProposal`)
- **Trigger point**: After proposal accepted at line 1957 (`cs.Proposal = proposal`)
- **Trace event name**: `"ReceiveProposal"`
- **Fields**: State snapshot + msg (source=proposer, value=proposal block hash, round=proposal.Round, polRound=proposal.POLRound)
- **Notes**: Proposals rejected by validation (lines 1932-1953) should NOT emit events. Only emit on successful acceptance.

### 4. EnterPrevote

- **Spec action**: `EnterPrevote(i)`
- **Code location**: `consensus/state.go:1334-1360` (enterPrevote) + `1362-1420` (defaultDoPrevote)
- **Trigger point**: After step transition at line 1345 (`cs.Step = RoundStepPrevote`), after `signAddVote` returns
- **Trace event name**: `"EnterPrevote"`
- **Fields**: State snapshot + msg (source=self, value=prevoted block hash or nil)
- **Notes**: The vote value depends on which of the 5 paths in `defaultDoPrevote` was taken. Capture the actual vote sent.

### 5. ReceivePrevote

- **Spec action**: `ReceivePrevote(i, m)`
- **Code location**: `consensus/state.go:2269-2346` (addVote prevote handler)
- **Trigger point**: After vote added at line 2246 (`cs.Votes.AddVote`)
- **Trace event name**: `"ReceivePrevote"`
- **Fields**: State snapshot + msg (source=vote sender, dest=self, value=vote value, round=vote round)
- **Notes**: Must capture lock/unlock changes. If unlock occurs (lines 2279-2290), the state snapshot will show updated lockedRound/lockedValue. If ValidBlock updated (lines 2299-2310), show updated validRound/validValue.

### 6. EnterPrevoteWait

- **Spec action**: `EnterPrevoteWait(i)`
- **Code location**: `consensus/state.go:1423-1440`
- **Trigger point**: After step transition at line 1445 (`cs.Step = RoundStepPrevoteWait`)
- **Trace event name**: `"EnterPrevoteWait"`
- **Fields**: State snapshot
- **Notes**: Only entered when `HasTwoThirdsAny()` prevotes. Panic at line 1434 if precondition fails.

### 7. EnterPrecommit (5 paths)

- **Spec actions**: `EnterPrecommitNoPolka`, `EnterPrecommitNilPolka`, `EnterPrecommitRelockPolka`, `EnterPrecommitNewLockPolka`, `EnterPrecommitUnknownPolka`
- **Code location**: `consensus/state.go:1459-1578`
- **Trigger point**: After step transition and precommit vote sent
- **Trace event name**: `"EnterPrecommit"`
- **Fields**: State snapshot (including updated lock state) + msg (source=self, value=precommit value, ve=vote extension)
- **Notes**:
  - All 5 paths emit the same event name. The trace spec disambiguates by checking post-state lock values.
  - Path 1 (no polka, line 1479): lockedRound unchanged, precommit nil
  - Path 2 (nil polka, line 1505): lockedRound=-1, lockedValue=nil, precommit nil
  - Path 3 (relock, line 1525): lockedRound=current round, lockedValue=same block, precommit block
  - Path 4 (new lock, line 1538): lockedRound=current round, lockedValue=NEW block, precommit block
  - Path 5 (unknown, line 1559): lockedRound=-1, lockedValue=nil, precommit nil
  - Vote extensions attached only for non-nil precommits (state.go:2413-2423, Scenario 1)

### 8. ReceivePrecommit

- **Spec action**: `ReceivePrecommit(i, m)`
- **Code location**: `consensus/state.go:2348-2374` (addVote precommit handler)
- **Trigger point**: After vote added at line 2246
- **Trace event name**: `"ReceivePrecommit"`
- **Fields**: State snapshot + msg (source=vote sender, dest=self, value=vote value, round=vote round, ve=vote extension)
- **Notes**: VE verification happens at lines 2196-2244 BEFORE vote addition. Capture `veVerified` status in event. Proposer skips self-verification (Bug #5204).

### 9. EnterPrecommitWait

- **Spec action**: `EnterPrecommitWait(i)`
- **Code location**: `consensus/state.go:1584-1610`
- **Trigger point**: After `TriggeredTimeoutPrecommit = true` at line 1604
- **Trace event name**: `"EnterPrecommitWait"`
- **Fields**: State snapshot
- **Notes**: Precondition: `HasTwoThirdsAny()` precommits (line 1593). Only fires once per round due to `TriggeredTimeoutPrecommit` flag.

### 10. HandleTimeoutPropose

- **Spec action**: `HandleTimeoutPropose(i)`
- **Code location**: `consensus/state.go:1003-1009` (handleTimeout, RoundStepPropose case)
- **Trigger point**: After timeout handler fires, after prevote sent
- **Trace event name**: `"HandleTimeoutPropose"`
- **Fields**: State snapshot
- **Notes**: Triggers `enterPrevote(height, round)` which prevotes nil.

### 11. HandleTimeoutPrevote

- **Spec action**: `HandleTimeoutPrevote(i)`
- **Code location**: `consensus/state.go:1011-1016` (handleTimeout, RoundStepPrevoteWait case)
- **Trigger point**: After timeout handler fires
- **Trace event name**: `"HandleTimeoutPrevote"`
- **Fields**: State snapshot
- **Notes**: Triggers `enterPrecommit(height, round)`.

### 12. HandleTimeoutPrecommit

- **Spec action**: `HandleTimeoutPrecommit(i)`
- **Code location**: `consensus/state.go:1018-1022` (handleTimeout, RoundStepPrecommitWait case)
- **Trigger point**: After timeout handler fires, after entering new round
- **Trace event name**: `"HandleTimeoutPrecommit"`
- **Fields**: State snapshot (new round/step after advancement)
- **Notes**: Triggers `enterNewRound(height, round+1)`. Scenario 2: Bug #1431 — +2/3 nil precommits should advance immediately but implementation waits for this timeout.

### 13. EnterCommit

- **Spec action**: `EnterCommit(i)`
- **Code location**: `consensus/state.go:1620-1673`
- **Trigger point**: After step transition at line 1629 (`cs.Step = RoundStepCommit`)
- **Trace event name**: `"EnterCommit"`
- **Fields**: State snapshot + decision value
- **Notes**: `CommitRound` set at line 1630. Block may not be available yet (lines 1652-1671).

### 14. FinalizeCommit

- **Spec action**: `FinalizeCommit(i)`
- **Code location**: `consensus/state.go:1704-1827`
- **Trigger point**: After `updateToState` at line 1800 (height incremented)
- **Trace event name**: `"FinalizeCommit"`
- **Fields**: State snapshot (new height, round=0, step=NewHeight)
- **Notes**:
  - 4 crash points: lines 1744, 1761, 1784, 1812 (Scenario 3)
  - Evidence in block marked as committed during `blockExec.ApplyVerifiedBlock` (Scenario 4)
  - EndHeightMessage written to WAL at line 1776 (Scenario 3)

### 15. RoundSkip

- **Spec actions**: `RoundSkipPrevote(i)`, `RoundSkipPrecommit(i)`
- **Code locations**:
  - Prevote: `consensus/state.go:2329-2331` (addVote prevote handler, +2/3 any)
  - Precommit: `consensus/state.go:2371-2373` (addVote precommit handler, +2/3 any)
- **Trigger point**: After `enterNewRound` called from addVote
- **Trace event name**: `"RoundSkip"`
- **Fields**: State snapshot (new round)
- **Notes**: Scenario 2: round synchronization mechanism. May be triggered by either prevote or precommit +2/3 any detection.

### 16. Crash

- **Spec action**: `Crash(i)`
- **Code location**: N/A (external event — process kill or panic)
- **Trigger point**: Detected by peer via connection loss, or injected via `fail.Fail()` points
- **Trace event name**: `"Crash"`
- **Fields**: Node ID only
- **Notes**: Scenario 3. WAL may lose last async entry. 6 crash injection points in `finalizeCommit` (state.go:862, 1744, 1761, 1784, 1804, 1812) and 4 in `applyBlock` (execution.go:264, 271, 306, 314).

### 17. Recover

- **Spec action**: `Recover(i)`
- **Code location**: `consensus/replay.go:93-170` (catchupReplay) + `replay.go:240-470` (ReplayBlocks)
- **Trigger point**: After WAL replay completes and consensus restarts
- **Trace event name**: `"Recover"`
- **Fields**: State snapshot (recovered height, round=0)
- **Notes**: Scenario 3. Recovery uses EndHeightMessage as boundary. ABCI Handshake determines recovery strategy (replay.go:416-470).

## Section 3: Special Considerations

### 3.1 Vote Extensions (Scenario 1)

- **ExtendVote** is called inside `signVote` (state.go:2413-2423) only for precommit + non-nil block
- **VerifyVoteExtension** is called inside `addVote` (state.go:2196-2244) for remote precommits on non-nil blocks
- The asymmetry: `ExtendVote` receives full block context (txs, last commit, misbehavior) but `VerifyVoteExtension` only gets hash+height+address
- **Bug #5204**: Proposer does NOT call `VerifyVoteExtension` on its own VE. If >1/3 produce invalid VEs, other validators reject them but proposer counts its own, potentially causing deadlock.
- Instrumentation should capture both the VE value attached and the verification result.

### 3.2 Concurrent Goroutines

- Only `receiveRoutine` modifies `RoundState` (single-writer design)
- All input arrives via channels: `peerMsgQueue`, `internalMsgQueue`, `timeoutTicker`
- Trace events should be emitted from within `receiveRoutine` to maintain causal ordering
- Gossip goroutines (`gossipDataRoutine`, `gossipVotesRoutine`) read snapshots with TOCTOU races — do NOT instrument these for trace events

### 3.3 WAL Interaction (Scenario 3)

- `WriteSync` (fsync) used for own votes: state.go:849
- `Write` (async) used for peer messages and timeouts: state.go:838, 869
- On crash, async writes may be lost but sync writes survive
- Instrumentation should NOT emit trace events for WAL writes themselves — WAL state is modeled implicitly

### 3.4 Evidence Pool (Scenario 4)

- `ReportConflictingVotes` buffers evidence until next `Update` call (pool.go:181-188)
- `processConsensusBuffer` runs during `Update` (pool.go:461-538), not during consensus
- Evidence detection events should be emitted from `processConsensusBuffer`, not `ReportConflictingVotes`
- `CheckEvidence` (pool.go:194-232) validates evidence in proposed blocks — emit event for evidence verification failures

### 3.5 Bootstrap / Initial State

- Consensus starts at `height = state.LastBlockHeight + 1`
- Initial `round = 0`, `step = NewHeight`
- `lockedRound = -1`, `validRound = -1`
- All vote maps empty
- If recovering from state sync, initial height may differ from 1

### 3.6 Serialization Quirks

- Block hashes are hex-encoded strings; use consistent encoding
- Nil votes: `BlockID.Hash` is empty bytes, serialize as `"nil"` or `""`
- Vote extensions: base64-encode the raw bytes; `"NoVE"` for nil precommits
- Proposal `POLRound`: -1 when no POL, serialize as integer
- Server IDs: use validator address (hex) as the node identifier for trace events
__SPECULAR_FILE_END__
cat > 'skills/spec_generation/examples/dpdk-ring/MC.cfg' <<'__SPECULAR_FILE_END__'
SPECIFICATION MCSpec

CONSTANTS
    Thread = {t1, t2, t3}
    Capacity = 3
    Mode = "MPMC"
    MaxBatch = 1
    HTDMax = 2
    CntMax = 4
    StallLimit = 2
    StaleLimit = 2
    StaleHeadLimit = 0
    EnqueueBound = 6

CONSTRAINT StateConstraint

\* ========================================================================
\* Standard safety invariants
\* ========================================================================
INVARIANTS
    MCRingSafety
    MCCapacityBound
    MCHeadTailOrder
    MCValidPhases

\* ========================================================================
\* Extension invariants (scenario-specific — enable for hunting)
\* ========================================================================
\* INVARIANT MCCounterConsistency
\* INVARIANT MCNoABA
\* INVARIANT MCHTSSingleInFlight
__SPECULAR_FILE_END__
cat > 'skills/spec_generation/examples/dpdk-ring/MC.tla' <<'__SPECULAR_FILE_END__'
---- MODULE MC ----
(***************************************************************************)
(* Model checking wrapper for DPDK rte_ring specification.                 *)
(* Counter-bounds fault-injection actions (Stall, StaleRead, CaptureHead). *)
(* Reactive actions (Reserve, WriteData, PublishTail, PeekStart/Finish)    *)
(* are NOT bounded — they react to existing state.                         *)
(***************************************************************************)

EXTENDS base

\* ========================================================================
\* Constants (counter limits and state space bounds)
\* ========================================================================

CONSTANTS
    StallLimit,     \* Max number of thread stalls
    StaleLimit,     \* Max number of stale-read events
    StaleHeadLimit, \* Max number of stale head captures (RTS update_tail)
    EnqueueBound    \* Max total enqueued elements (state constraint)

\* ========================================================================
\* Counter-bounded fault injection
\* ========================================================================

VARIABLES
    stallCount,     \* Number of Stall actions fired so far
    staleCount,     \* Number of StaleRead actions fired so far
    staleHeadCount  \* Number of RTSCaptureHead actions fired so far

mcVars == <<stallCount, staleCount, staleHeadCount>>

\* --- Bounded Stall (Scenario 1) ---
MCStall(t) ==
    /\ stallCount < StallLimit
    /\ Stall(t)
    /\ stallCount' = stallCount + 1
    /\ UNCHANGED <<staleCount, staleHeadCount>>

\* --- Bounded StaleRead (Scenario 2) ---
MCStaleRead(t) ==
    /\ staleCount < StaleLimit
    /\ StaleRead(t)
    /\ staleCount' = staleCount + 1
    /\ UNCHANGED <<stallCount, staleHeadCount>>

\* --- Bounded RTSCaptureHead (Scenario 4: stale RELAXED head in update_tail) ---
MCRTSCaptureHead(t) ==
    /\ staleHeadCount < StaleHeadLimit
    /\ RTSCaptureHead(t)
    /\ staleHeadCount' = staleHeadCount + 1
    /\ UNCHANGED <<stallCount, staleCount>>

\* ========================================================================
\* Unconstrained reactive actions (pass-through with UNCHANGED mcVars)
\* ========================================================================

MCReserveProd(t) == ReserveProd(t) /\ UNCHANGED mcVars
MCReserveCons(t) == ReserveCons(t) /\ UNCHANGED mcVars
MCWriteData(t) == WriteData(t) /\ UNCHANGED mcVars
MCPublishTail(t) == PublishTail(t) /\ UNCHANGED mcVars
MCPeekStart(t) == PeekStart(t) /\ UNCHANGED mcVars
MCPeekFinish(t) == PeekFinishAction(t) /\ UNCHANGED mcVars

\* ========================================================================
\* Init and Next
\* ========================================================================

MCInit ==
    /\ Init
    /\ stallCount = 0
    /\ staleCount = 0
    /\ staleHeadCount = 0

MCNext ==
    \E t \in Thread :
        \/ MCReserveProd(t)
        \/ MCReserveCons(t)
        \/ MCWriteData(t)
        \/ MCPublishTail(t)
        \/ MCStall(t)
        \/ MCStaleRead(t)
        \/ MCPeekStart(t)
        \/ MCPeekFinish(t)
        \/ MCRTSCaptureHead(t)

MCSpec == MCInit /\ [][MCNext]_<<allVars, mcVars>>

\* ========================================================================
\* State constraint (prune state space)
\* ========================================================================

StateConstraint ==
    /\ Len(enqueued) <= EnqueueBound
    /\ Len(dequeued) <= EnqueueBound

\* ========================================================================
\* Structural Invariants (always checked)
\* ========================================================================

MCHeadTailOrder == HeadTailOrder
MCValidPhases == ValidPhases

\* ========================================================================
\* Safety Invariants
\* ========================================================================

MCRingSafety == RingSafety
MCCapacityBound == CapacityBound
MCCounterConsistency == CounterConsistency
MCNoABA == NoABA
MCNoGarbageEnqueued == NoGarbageEnqueued

\* ========================================================================
\* Extension Invariants (scenario-specific, commented out in MC.cfg)
\* ========================================================================

MCHTSSingleInFlight == HTSSingleInFlight

====
__SPECULAR_FILE_END__
cat > 'skills/spec_generation/examples/dpdk-ring/Trace.cfg' <<'__SPECULAR_FILE_END__'
\* Trace validation config for DPDK rte_ring
\* Uses INIT/NEXT (not SPECIFICATION) for deadlock-based completion checking

INIT TraceInit
NEXT TraceNext

CONSTANTS
    Thread = {"t1", "t2", "t3"}
    Capacity = 3
    Mode = "MPMC"
    MaxBatch = 1
    HTDMax = 2
    CntMax = 4

INVARIANTS
    RingSafety
    CapacityBound

\* Deadlock checking is ENABLED (no -deadlock flag)
\* TLC will report deadlock when trace is fully consumed — this is expected success
__SPECULAR_FILE_END__
cat > 'skills/spec_generation/examples/dpdk-ring/Trace.tla' <<'__SPECULAR_FILE_END__'
---- MODULE Trace ----
(***************************************************************************)
(* Trace validation spec for DPDK rte_ring.                                *)
(* Replays NDJSON traces from instrumented rte_ring against the base spec. *)
(***************************************************************************)

EXTENDS base, Json, IOUtils, Sequences, TLC

\* ========================================================================
\* Trace Loading
\* ========================================================================

JsonFile ==
    IF "JSON" \in DOMAIN IOEnv THEN IOEnv.JSON
    ELSE "../traces/trace.ndjson"

TraceLog ==
    ndJsonDeserialize(JsonFile)

\* ========================================================================
\* Cursor variable
\* ========================================================================

VARIABLE l
traceVars == <<l>>

\* ========================================================================
\* Helpers
\* ========================================================================

logline == TraceLog[l]

IsEvent(name) == l <= Len(TraceLog) /\ logline.event = name

\* Map thread ID string from trace to Thread constant
ThreadOf == logline.thread

\* Map mode string from trace to Mode constant
ModeOf(m) ==
    CASE m = "MPMC" -> "MPMC"
      [] m = "HTS"  -> "HTS"
      [] m = "RTS"  -> "RTS"

\* ========================================================================
\* Post-state validation
\* ========================================================================

\* Strong validation: check all ring positions after an action (primed state)
ValidatePostState ==
    /\ prodHead'  = logline.state.prodHead
    /\ prodTail'  = logline.state.prodTail
    /\ consHead'  = logline.state.consHead
    /\ consTail'  = logline.state.consTail

\* Weak validation: check only heads (for async/partial-state traces)
ValidatePostStateWeak ==
    /\ prodHead'  = logline.state.prodHead
    /\ consHead'  = logline.state.consHead

\* ========================================================================
\* Trace Action Wrappers
\* ========================================================================

\* --- ReserveProd: thread reserves producer slots ---
TraceReserveProd ==
    /\ IsEvent("ReserveProd")
    /\ LET t == ThreadOf
           n == logline.n
       IN
       /\ ReserveProd(t)
       /\ reservedN'[t] = n
       /\ ValidatePostStateWeak
    /\ l' = l + 1

\* --- ReserveCons: thread reserves consumer slots ---
TraceReserveCons ==
    /\ IsEvent("ReserveCons")
    /\ LET t == ThreadOf
           n == logline.n
       IN
       /\ ReserveCons(t)
       /\ reservedN'[t] = n
       /\ ValidatePostStateWeak
    /\ l' = l + 1

\* --- WriteData: thread copies data to/from ring ---
TraceWriteData ==
    /\ IsEvent("WriteData")
    /\ LET t == ThreadOf
       IN
       /\ WriteData(t)
    /\ l' = l + 1

\* --- PublishTail: thread updates tail ---
TracePublishTail ==
    /\ IsEvent("PublishTail")
    /\ LET t == ThreadOf
       IN
       /\ PublishTail(t)
       /\ ValidatePostState
    /\ l' = l + 1

\* --- PeekStart: thread starts peek operation ---
TracePeekStart ==
    /\ IsEvent("PeekStart")
    /\ LET t == ThreadOf
           n == logline.n
       IN
       /\ PeekStart(t)
       /\ reservedN'[t] = n
       /\ ValidatePostStateWeak
    /\ l' = l + 1

\* --- PeekFinish: thread finishes peek operation ---
TracePeekFinish ==
    /\ IsEvent("PeekFinish")
    /\ LET t == ThreadOf
           n == logline.commitN
       IN
       /\ PeekFinish(t, n)
       /\ ValidatePostState
    /\ l' = l + 1

\* --- Stall: thread stalls between phases ---
TraceStall ==
    /\ IsEvent("Stall")
    /\ LET t == ThreadOf
       IN
       /\ Stall(t)
    /\ l' = l + 1

\* ========================================================================
\* Silent Actions
\* ========================================================================

\* StaleRead can happen between any traced events, but must be constrained
\* to avoid state explosion. Only fire if the next event requires a different
\* visible tail than what the thread currently has.
SilentStaleRead ==
    /\ l <= Len(TraceLog)
    \* Only fire if the next event is a Reserve that needs updated visibility
    /\ logline.event \in {"ReserveProd", "ReserveCons"}
    /\ \E t \in Thread :
        /\ StaleRead(t)
    /\ UNCHANGED traceVars

\* ========================================================================
\* Trace Init and Next
\* ========================================================================

TraceInit ==
    /\ Init
    /\ l = 1
    \* Override initial state from trace if present
    \* (trace event 0 may contain initial ring state)

TraceNext ==
    \/ TraceReserveProd
    \/ TraceReserveCons
    \/ TraceWriteData
    \/ TracePublishTail
    \/ TracePeekStart
    \/ TracePeekFinish
    \/ TraceStall
    \/ SilentStaleRead

TraceSpec == TraceInit /\ [][TraceNext]_<<allVars, traceVars>>

\* ========================================================================
\* Trace completion check
\* ========================================================================

\* Deadlock-based: TLC finds deadlock when l > Len(TraceLog) and no action
\* is enabled. If trace is fully consumed, that's success (not a real deadlock).
TraceFinished == l > Len(TraceLog)

\* Alternatively, as a temporal property (requires fairness):
TraceMatched == <>(l > Len(TraceLog))

====
__SPECULAR_FILE_END__
cat > 'skills/spec_generation/examples/dpdk-ring/base.tla' <<'__SPECULAR_FILE_END__'
---- MODULE base ----
(***************************************************************************)
(* TLA+ specification of DPDK rte_ring — a lock-free multi-producer /     *)
(* multi-consumer ring buffer.                                             *)
(*                                                                         *)
(* Source: dpdk/lib/ring/                                                  *)
(*   rte_ring_core.h          — data structures                            *)
(*   rte_ring_c11_pvt.h       — MP/MC CAS + tail update                   *)
(*   rte_ring_elem_pvt.h      — top-level enqueue / dequeue               *)
(*   rte_ring_rts_elem_pvt.h  — RTS counter mechanism                     *)
(*   rte_ring_hts_elem_pvt.h  — HTS serialized mode                       *)
(*   rte_ring_peek_elem_pvt.h — Peek START / FINISH                       *)
(*                                                                         *)
(* Scenarios:                                                              *)
(*   Scenario 1 — Two-phase commit stall / liveness                        *)
(*   Scenario 2 — Memory ordering / stale-read vulnerabilities             *)
(*   Scenario 3 — Peek mode atomicity gaps                                 *)
(*   Scenario 4 — RTS counter overflow / ABA                               *)
(***************************************************************************)

EXTENDS Integers, Sequences, FiniteSets, TLC

\* ========================================================================
\* Constants
\* ========================================================================

CONSTANTS
    Thread,         \* Set of thread IDs (both producers and consumers)
    Capacity,       \* Ring usable capacity (rte_ring_core.h:124)
    Mode,           \* Ring sync mode: "MPMC", "HTS", or "RTS"
    MaxBatch,       \* Maximum elements per enqueue/dequeue batch
    HTDMax,         \* RTS: max head-tail distance (rte_ring_rts_elem_pvt.h:73)
    CntMax          \* RTS: counter wraps at this value (Scenario 4 — small for ABA)

ASSUME Capacity \in Nat \ {0}
ASSUME Mode \in {"MPMC", "HTS", "RTS"}
ASSUME MaxBatch \in 1..Capacity
ASSUME HTDMax \in 1..Capacity
ASSUME CntMax \in Nat \ {0}

\* ========================================================================
\* Variables
\* ========================================================================

\* --- Ring state (rte_ring_core.h:65-98) ---
VARIABLES
    prodHead,       \* Producer head position (uint32_t, rte_ring_core.h:66)
    prodTail,       \* Producer tail position (uint32_t, rte_ring_core.h:67)
    consHead,       \* Consumer head position (uint32_t, rte_ring_core.h:66)
    consTail,       \* Consumer tail position (uint32_t, rte_ring_core.h:67)
    ring            \* Ring buffer: slot index -> value (abstract)

\* --- Per-thread state (Scenario 1: two-phase commit window) ---
VARIABLES
    phase,          \* Thread phase: "Idle", "Reserved", "Writing", "Done"
                    \* Models the window between CAS-reserve and tail-publish
    reservedOH,     \* old_head captured by thread at CAS (rte_ring_c11_pvt.h:92)
    reservedN,      \* Number of slots reserved by thread
    side,           \* Which side thread is operating on: "prod" or "cons"
    reservedVals    \* Values thread will write (producers only)

\* --- RTS counters (Scenario 1, 4: rte_ring_rts_elem_pvt.h:76-83) ---
VARIABLES
    prodCnt,        \* Producer head counter (rte_ring_core.h:81)
    consCnt,        \* Consumer head counter (same)
    prodTailCnt,    \* Producer tail counter (rte_ring_core.h:86, tail.val.cnt)
    consTailCnt     \* Consumer tail counter

\* --- Stale read model (Scenario 2: memory ordering bugs) ---
VARIABLES
    visibleConsTail,    \* visibleConsTail[t] = producer t's view of consTail
    visibleProdTail     \* visibleProdTail[t] = consumer t's view of prodTail

\* --- Thread stall (Scenario 1: stall/crash between phases) ---
VARIABLES
    stalled         \* stalled[t] = TRUE if thread t is stalled/crashed

\* --- Peek mode (Scenario 3: START/FINISH split) ---
VARIABLES
    peekActive      \* peekActive[t] = TRUE if thread t is in peek START..FINISH

\* --- RTS stale head model (Scenario 4: stale RELAXED head read in update_tail) ---
VARIABLES
    rtsStaleHead    \* rtsStaleHead[t] = [valid |-> BOOLEAN, cnt |-> Nat, pos |-> Nat]
                    \* Thread t's possibly-stale view of head (cnt, pos) during publish

\* --- Dequeued values for correctness checking ---
VARIABLES
    enqueued,       \* Sequence of all values enqueued (in order of tail publish)
    dequeued        \* Sequence of all values dequeued (in order of tail publish)

\* Variable groups for UNCHANGED
ringVars    == <<prodHead, prodTail, consHead, consTail, ring>>
threadVars  == <<phase, reservedOH, reservedN, side, reservedVals>>
rtsVars     == <<prodCnt, consCnt, prodTailCnt, consTailCnt>>
staleVars   == <<visibleConsTail, visibleProdTail>>
stallVars   == <<stalled>>
peekVars    == <<peekActive>>
rtsStaleHeadVars == <<rtsStaleHead>>
historyVars == <<enqueued, dequeued>>

allVars == <<ringVars, threadVars, rtsVars, staleVars, stallVars, peekVars, rtsStaleHeadVars, historyVars>>

\* ========================================================================
\* Helpers
\* ========================================================================

\* Modular position arithmetic. In the real code, positions are uint32_t
\* and wrap at 2^32. We model a smaller domain: positions modulo
\* (2 * Capacity) which is sufficient because the ring size is always a
\* power of 2 and capacity < size.
PosRange == 0..(2 * Capacity - 1)
WrapPos(x) == x % (2 * Capacity)

\* Slot index from position (rte_ring_elem_pvt.h:161 — prod_head & r->mask)
SlotOf(pos) == pos % Capacity

\* Number of items in the ring: (prodTail - consTail) mod wrap
\* (rte_ring_c11_pvt.h:112 — capacity + stail - *old_head, for consumer: capacity=0)
ItemCount == WrapPos(prodTail - consTail + 2 * Capacity)

\* Free space: capacity - items
FreeSpace == Capacity - ItemCount

\* RTS counter increment with wraparound (Scenario 4)
IncCnt(c) == IF c + 1 >= CntMax THEN 0 ELSE c + 1

\* Value domain for ring elements (abstract integers starting from 1)
\* Each enqueue gets a fresh value from a global counter
VARIABLES nextVal
freshVars == <<nextVal>>

\* ========================================================================
\* Init
\* ========================================================================

Init ==
    \* Ring state: all positions start at 0 (rte_ring_core.h:66-67 after init)
    /\ prodHead = 0
    /\ prodTail = 0
    /\ consHead = 0
    /\ consTail = 0
    /\ ring = [i \in 0..(Capacity - 1) |-> 0]  \* slots initially empty (0 = no value)
    \* Thread state
    /\ phase = [t \in Thread |-> "Idle"]
    /\ reservedOH = [t \in Thread |-> 0]
    /\ reservedN = [t \in Thread |-> 0]
    /\ side = [t \in Thread |-> "none"]
    /\ reservedVals = [t \in Thread |-> <<>>]
    \* RTS counters (rte_ring_rts_elem_pvt.h — start at 0)
    /\ prodCnt = 0
    /\ consCnt = 0
    /\ prodTailCnt = 0
    /\ consTailCnt = 0
    \* Stale reads — initially accurate (Scenario 2)
    /\ visibleConsTail = [t \in Thread |-> 0]
    /\ visibleProdTail = [t \in Thread |-> 0]
    \* Stall (Scenario 1)
    /\ stalled = [t \in Thread |-> FALSE]
    \* Peek (Scenario 3)
    /\ peekActive = [t \in Thread |-> FALSE]
    \* RTS stale head — not captured (Scenario 4)
    /\ rtsStaleHead = [t \in Thread |-> [valid |-> FALSE, cnt |-> 0, pos |-> 0]]
    \* History
    /\ enqueued = <<>>
    /\ dequeued = <<>>
    /\ nextVal = 1

\* ========================================================================
\* MPMC Mode Actions (rte_ring_c11_pvt.h, rte_ring_elem_pvt.h)
\* ========================================================================

\* --- MPMC Producer: Reserve slots via CAS on prodHead ---
\* Models __rte_ring_headtail_move_head (rte_ring_c11_pvt.h:74-143)
\* called from __rte_ring_move_prod_head (rte_ring_elem_pvt.h:338-346)
\* then __rte_ring_do_enqueue_elem (rte_ring_elem_pvt.h:406-426)
MPMCReserveProd(t, n) ==
    /\ Mode = "MPMC"
    /\ phase[t] = "Idle"
    /\ stalled[t] = FALSE
    /\ n \in 1..MaxBatch
    \* Acquire load of cons tail inside CAS loop (rte_ring_c11_pvt.h:104)
    /\ LET stail == consTail
           free  == WrapPos(Capacity + stail - prodHead + 2 * Capacity)
           actual_n == IF n > free THEN 0 ELSE n
       IN
       /\ actual_n > 0
       \* CAS on prodHead (rte_ring_c11_pvt.h:137-140)
       /\ prodHead' = WrapPos(prodHead + actual_n)
       /\ phase' = [phase EXCEPT ![t] = "Reserved"]
       /\ reservedOH' = [reservedOH EXCEPT ![t] = prodHead]
       /\ reservedN' = [reservedN EXCEPT ![t] = actual_n]
       /\ side' = [side EXCEPT ![t] = "prod"]
       \* Allocate fresh values for this batch
       /\ reservedVals' = [reservedVals EXCEPT ![t] =
            [i \in 1..actual_n |-> nextVal + i - 1]]
       /\ nextVal' = nextVal + actual_n
       \* Acquire load refreshes visible opposing tail
       /\ visibleConsTail' = [visibleConsTail EXCEPT ![t] = consTail]
    /\ UNCHANGED <<prodTail, consHead, consTail, ring>>
    /\ UNCHANGED rtsVars
    /\ UNCHANGED visibleProdTail
    /\ UNCHANGED stallVars
    /\ UNCHANGED peekVars
    /\ UNCHANGED rtsStaleHeadVars
    /\ UNCHANGED historyVars

\* --- MPMC Consumer: Reserve slots via CAS on consHead ---
\* Models __rte_ring_headtail_move_head (rte_ring_c11_pvt.h:74-143)
\* called from __rte_ring_move_cons_head (rte_ring_elem_pvt.h:371-379)
\* capacity=0 for consumer (rte_ring_elem_pvt.h:377)
MPMCReserveCons(t, n) ==
    /\ Mode = "MPMC"
    /\ phase[t] = "Idle"
    /\ stalled[t] = FALSE
    /\ n \in 1..MaxBatch
    \* Acquire load of prod tail inside CAS loop (rte_ring_c11_pvt.h:104)
    /\ LET stail == prodTail
           entries == WrapPos(stail - consHead + 2 * Capacity)
           actual_n == IF n > entries THEN 0 ELSE n
       IN
       /\ actual_n > 0
       \* CAS on consHead (rte_ring_c11_pvt.h:137-140)
       /\ consHead' = WrapPos(consHead + actual_n)
       /\ phase' = [phase EXCEPT ![t] = "Reserved"]
       /\ reservedOH' = [reservedOH EXCEPT ![t] = consHead]
       /\ reservedN' = [reservedN EXCEPT ![t] = actual_n]
       /\ side' = [side EXCEPT ![t] = "cons"]
       /\ reservedVals' = [reservedVals EXCEPT ![t] = <<>>]
       \* Acquire load refreshes visible opposing tail
       /\ visibleProdTail' = [visibleProdTail EXCEPT ![t] = prodTail]
    /\ UNCHANGED <<prodHead, prodTail, consTail, ring>>
    /\ UNCHANGED rtsVars
    /\ UNCHANGED visibleConsTail
    /\ UNCHANGED stallVars
    /\ UNCHANGED peekVars
    /\ UNCHANGED rtsStaleHeadVars
    /\ UNCHANGED historyVars
    /\ UNCHANGED freshVars

\* --- Write Data: Copy elements into ring buffer ---
\* Models __rte_ring_enqueue_elems (rte_ring_elem_pvt.h:157-162)
\* or __rte_ring_dequeue_elems (rte_ring_elem_pvt.h:294-300)
WriteData(t) ==
    /\ phase[t] = "Reserved"
    /\ stalled[t] = FALSE
    /\ IF side[t] = "prod" THEN
         \* Producer writes values to ring slots (rte_ring_elem_pvt.h:419)
         /\ ring' = [i \in 0..(Capacity - 1) |->
              IF \E j \in 1..reservedN[t] :
                   SlotOf(WrapPos(reservedOH[t] + j - 1)) = i
              THEN reservedVals[t][
                   CHOOSE j \in 1..reservedN[t] :
                        SlotOf(WrapPos(reservedOH[t] + j - 1)) = i]
              ELSE ring[i]]
         /\ UNCHANGED reservedVals
       ELSE
         \* Consumer reads values from ring slots (rte_ring_elem_pvt.h:466)
         /\ reservedVals' = [reservedVals EXCEPT ![t] =
              [j \in 1..reservedN[t] |->
                   ring[SlotOf(WrapPos(reservedOH[t] + j - 1))]]]
         /\ UNCHANGED ring
    /\ phase' = [phase EXCEPT ![t] = "Writing"]
    /\ UNCHANGED <<prodHead, prodTail, consHead, consTail>>
    /\ UNCHANGED <<reservedOH, reservedN, side>>
    /\ UNCHANGED rtsVars
    /\ UNCHANGED staleVars
    /\ UNCHANGED stallVars
    /\ UNCHANGED peekVars
    /\ UNCHANGED rtsStaleHeadVars
    /\ UNCHANGED historyVars
    /\ UNCHANGED freshVars

\* --- MPMC Publish Tail: spin-wait then store-release ---
\* Models __rte_ring_update_tail (rte_ring_c11_pvt.h:25-45)
\* The spin-wait at line 36-37 blocks until tail == old_head
MPMCPublishTail(t) ==
    /\ Mode = "MPMC"
    /\ phase[t] = "Writing"
    /\ stalled[t] = FALSE
    /\ IF side[t] = "prod" THEN
         \* Spin-wait: prodTail must equal our old_head (rte_ring_c11_pvt.h:36)
         /\ prodTail = reservedOH[t]
         \* Store-release new tail (rte_ring_c11_pvt.h:44)
         /\ prodTail' = WrapPos(reservedOH[t] + reservedN[t])
         /\ enqueued' = enqueued \o reservedVals[t]
         /\ UNCHANGED <<prodHead, consHead, consTail, ring, dequeued>>
       ELSE
         \* Spin-wait: consTail must equal our old_head (rte_ring_c11_pvt.h:36)
         /\ consTail = reservedOH[t]
         \* Store-release new tail
         /\ consTail' = WrapPos(reservedOH[t] + reservedN[t])
         /\ dequeued' = dequeued \o reservedVals[t]
         /\ UNCHANGED <<prodHead, prodTail, consHead, ring, enqueued>>
    /\ phase' = [phase EXCEPT ![t] = "Idle"]
    /\ reservedN' = [reservedN EXCEPT ![t] = 0]
    /\ reservedVals' = [reservedVals EXCEPT ![t] = <<>>]
    /\ UNCHANGED <<reservedOH, side>>
    /\ UNCHANGED rtsVars
    /\ UNCHANGED staleVars
    /\ UNCHANGED stallVars
    /\ UNCHANGED peekVars
    /\ UNCHANGED rtsStaleHeadVars
    /\ UNCHANGED freshVars

\* ========================================================================
\* HTS Mode Actions (rte_ring_hts_elem_pvt.h)
\* ========================================================================

\* --- HTS Reserve: wait for head==tail, then CAS 64-bit (head, tail) ---
\* Models __rte_ring_hts_move_head (rte_ring_hts_elem_pvt.h:95-162)
\* The head_wait at line 119 spins until head == tail (serialization)
HTSReserveProd(t, n) ==
    /\ Mode = "HTS"
    /\ phase[t] = "Idle"
    /\ stalled[t] = FALSE
    /\ n \in 1..MaxBatch
    \* HTS gate: head == tail (rte_ring_hts_elem_pvt.h:63 — head_wait)
    /\ prodHead = prodTail
    \* Acquire load of opposing tail (rte_ring_hts_elem_pvt.h:126)
    /\ LET stail == consTail
           free  == WrapPos(Capacity + stail - prodHead + 2 * Capacity)
           actual_n == IF n > free THEN 0 ELSE n
       IN
       /\ actual_n > 0
       \* 64-bit CAS: move head, keep tail (rte_ring_hts_elem_pvt.h:144-145,155-158)
       /\ prodHead' = WrapPos(prodHead + actual_n)
       \* prodTail stays at old value (np.pos.tail = op.pos.tail, line 144)
       /\ phase' = [phase EXCEPT ![t] = "Reserved"]
       /\ reservedOH' = [reservedOH EXCEPT ![t] = prodHead]
       /\ reservedN' = [reservedN EXCEPT ![t] = actual_n]
       /\ side' = [side EXCEPT ![t] = "prod"]
       /\ reservedVals' = [reservedVals EXCEPT ![t] =
            [i \in 1..actual_n |-> nextVal + i - 1]]
       /\ nextVal' = nextVal + actual_n
       /\ visibleConsTail' = [visibleConsTail EXCEPT ![t] = consTail]
    /\ UNCHANGED <<prodTail, consHead, consTail, ring>>
    /\ UNCHANGED rtsVars
    /\ UNCHANGED visibleProdTail
    /\ UNCHANGED stallVars
    /\ UNCHANGED peekVars
    /\ UNCHANGED rtsStaleHeadVars
    /\ UNCHANGED historyVars

HTSReserveCons(t, n) ==
    /\ Mode = "HTS"
    /\ phase[t] = "Idle"
    /\ stalled[t] = FALSE
    /\ n \in 1..MaxBatch
    \* HTS gate: head == tail (rte_ring_hts_elem_pvt.h:63)
    /\ consHead = consTail
    \* Acquire load of opposing tail (rte_ring_hts_elem_pvt.h:126)
    /\ LET stail == prodTail
           entries == WrapPos(stail - consHead + 2 * Capacity)
           actual_n == IF n > entries THEN 0 ELSE n
       IN
       /\ actual_n > 0
       /\ consHead' = WrapPos(consHead + actual_n)
       /\ phase' = [phase EXCEPT ![t] = "Reserved"]
       /\ reservedOH' = [reservedOH EXCEPT ![t] = consHead]
       /\ reservedN' = [reservedN EXCEPT ![t] = actual_n]
       /\ side' = [side EXCEPT ![t] = "cons"]
       /\ reservedVals' = [reservedVals EXCEPT ![t] = <<>>]
       /\ visibleProdTail' = [visibleProdTail EXCEPT ![t] = prodTail]
    /\ UNCHANGED <<prodHead, prodTail, consTail, ring>>
    /\ UNCHANGED rtsVars
    /\ UNCHANGED visibleConsTail
    /\ UNCHANGED stallVars
    /\ UNCHANGED peekVars
    /\ UNCHANGED rtsStaleHeadVars
    /\ UNCHANGED historyVars
    /\ UNCHANGED freshVars

\* --- HTS Publish Tail: direct store (no spin-wait needed) ---
\* Models __rte_ring_hts_update_tail (rte_ring_hts_elem_pvt.h:26-43)
\* Simple: tail = old_tail + num (no ordering dependency since HTS serializes)
HTSPublishTail(t) ==
    /\ Mode = "HTS"
    /\ phase[t] = "Writing"
    /\ stalled[t] = FALSE
    /\ IF side[t] = "prod" THEN
         \* rte_ring_hts_elem_pvt.h:34,42 — tail = old_tail + num
         /\ prodTail' = WrapPos(reservedOH[t] + reservedN[t])
         /\ enqueued' = enqueued \o reservedVals[t]
         /\ UNCHANGED <<prodHead, consHead, consTail, ring, dequeued>>
       ELSE
         /\ consTail' = WrapPos(reservedOH[t] + reservedN[t])
         /\ dequeued' = dequeued \o reservedVals[t]
         /\ UNCHANGED <<prodHead, prodTail, consHead, ring, enqueued>>
    /\ phase' = [phase EXCEPT ![t] = "Idle"]
    /\ reservedN' = [reservedN EXCEPT ![t] = 0]
    /\ reservedVals' = [reservedVals EXCEPT ![t] = <<>>]
    /\ UNCHANGED <<reservedOH, side>>
    /\ UNCHANGED rtsVars
    /\ UNCHANGED staleVars
    /\ UNCHANGED stallVars
    /\ UNCHANGED peekVars
    /\ UNCHANGED rtsStaleHeadVars
    /\ UNCHANGED freshVars

\* ========================================================================
\* RTS Mode Actions (rte_ring_rts_elem_pvt.h)
\* ========================================================================

\* --- RTS Reserve: CAS on 64-bit (cnt, pos) pair ---
\* Models __rte_ring_rts_move_head (rte_ring_rts_elem_pvt.h:109-176)
\* Includes HTD wait at line 133 and counter increment at line 159
RTSReserveProd(t, n) ==
    /\ Mode = "RTS"
    /\ phase[t] = "Idle"
    /\ stalled[t] = FALSE
    /\ n \in 1..MaxBatch
    \* HTD throttle: head - tail.pos <= htd_max (rte_ring_rts_elem_pvt.h:77)
    /\ WrapPos(prodHead - prodTail + 2 * Capacity) <= HTDMax
    \* Acquire load of opposing tail (rte_ring_rts_elem_pvt.h:140)
    /\ LET stail == consTail
           free  == WrapPos(Capacity + stail - prodHead + 2 * Capacity)
           actual_n == IF n > free THEN 0 ELSE n
       IN
       /\ actual_n > 0
       \* CAS on (cnt, pos): pos += n, cnt += 1 (rte_ring_rts_elem_pvt.h:158-159,169-172)
       /\ prodHead' = WrapPos(prodHead + actual_n)
       /\ prodCnt' = IncCnt(prodCnt)
       /\ phase' = [phase EXCEPT ![t] = "Reserved"]
       /\ reservedOH' = [reservedOH EXCEPT ![t] = prodHead]
       /\ reservedN' = [reservedN EXCEPT ![t] = actual_n]
       /\ side' = [side EXCEPT ![t] = "prod"]
       /\ reservedVals' = [reservedVals EXCEPT ![t] =
            [i \in 1..actual_n |-> nextVal + i - 1]]
       /\ nextVal' = nextVal + actual_n
       /\ visibleConsTail' = [visibleConsTail EXCEPT ![t] = consTail]
    /\ UNCHANGED <<prodTail, consHead, consTail, ring>>
    /\ UNCHANGED <<consCnt, prodTailCnt, consTailCnt>>
    /\ UNCHANGED visibleProdTail
    /\ UNCHANGED stallVars
    /\ UNCHANGED peekVars
    /\ UNCHANGED rtsStaleHeadVars
    /\ UNCHANGED historyVars

RTSReserveCons(t, n) ==
    /\ Mode = "RTS"
    /\ phase[t] = "Idle"
    /\ stalled[t] = FALSE
    /\ n \in 1..MaxBatch
    \* HTD throttle (rte_ring_rts_elem_pvt.h:77)
    /\ WrapPos(consHead - consTail + 2 * Capacity) <= HTDMax
    \* Acquire load of opposing tail
    /\ LET stail == prodTail
           entries == WrapPos(stail - consHead + 2 * Capacity)
           actual_n == IF n > entries THEN 0 ELSE n
       IN
       /\ actual_n > 0
       /\ consHead' = WrapPos(consHead + actual_n)
       /\ consCnt' = IncCnt(consCnt)
       /\ phase' = [phase EXCEPT ![t] = "Reserved"]
       /\ reservedOH' = [reservedOH EXCEPT ![t] = consHead]
       /\ reservedN' = [reservedN EXCEPT ![t] = actual_n]
       /\ side' = [side EXCEPT ![t] = "cons"]
       /\ reservedVals' = [reservedVals EXCEPT ![t] = <<>>]
       /\ visibleProdTail' = [visibleProdTail EXCEPT ![t] = prodTail]
    /\ UNCHANGED <<prodHead, prodTail, consTail, ring>>
    /\ UNCHANGED <<prodCnt, prodTailCnt, consTailCnt>>
    /\ UNCHANGED visibleConsTail
    /\ UNCHANGED stallVars
    /\ UNCHANGED peekVars
    /\ UNCHANGED rtsStaleHeadVars
    /\ UNCHANGED historyVars
    /\ UNCHANGED freshVars

\* --- RTS Publish Tail: counter-based CAS ---
\* Models __rte_ring_rts_update_tail (rte_ring_rts_elem_pvt.h:24-62)
\* Key insight: only the LAST thread (whose incremented tail.cnt == head.cnt)
\* actually advances tail.pos to head.pos. Others just bump tail.cnt.
\*
\* The head is loaded with RELAXED ordering (rte_ring_rts_elem_pvt.h:49),
\* so it may be stale. If RTSCaptureHead was taken, rtsStaleHead[t].valid
\* is TRUE and we use the captured (possibly stale) values.
RTSPublishTail(t) ==
    /\ Mode = "RTS"
    /\ phase[t] = "Writing"
    /\ stalled[t] = FALSE
    /\ IF side[t] = "prod" THEN
         \* Read head — may be stale if captured (rte_ring_rts_elem_pvt.h:49)
         LET headCnt == IF rtsStaleHead[t].valid THEN rtsStaleHead[t].cnt ELSE prodCnt
             headPos == IF rtsStaleHead[t].valid THEN rtsStaleHead[t].pos ELSE prodHead
             newTailCnt == IncCnt(prodTailCnt)
         IN
         /\ prodTailCnt' = newTailCnt
         /\ UNCHANGED consTailCnt
         /\ IF newTailCnt = headCnt THEN
              \* Last thread (or thinks it is): advance tail to head position
              \* Collect ALL values from ring in [oldTail, newTail)
              LET numAdvanced == WrapPos(headPos - prodTail + 2 * Capacity)
                  advancedVals == [i \in 1..numAdvanced |->
                       ring[SlotOf(WrapPos(prodTail + i - 1))]]
              IN
              /\ prodTail' = headPos
              /\ enqueued' = enqueued \o advancedVals
              /\ UNCHANGED <<prodHead, consHead, consTail, ring, dequeued>>
            ELSE
              \* Not last: just bump counter (line 52 — cnt incremented but pos unchanged)
              /\ UNCHANGED <<prodHead, prodTail, consHead, consTail, ring>>
              /\ UNCHANGED historyVars
       ELSE
         LET headCnt == IF rtsStaleHead[t].valid THEN rtsStaleHead[t].cnt ELSE consCnt
             headPos == IF rtsStaleHead[t].valid THEN rtsStaleHead[t].pos ELSE consHead
             newTailCnt == IncCnt(consTailCnt)
         IN
         /\ consTailCnt' = newTailCnt
         /\ UNCHANGED prodTailCnt
         /\ IF newTailCnt = headCnt THEN
              \* Last thread: advance tail position
              LET numAdvanced == WrapPos(headPos - consTail + 2 * Capacity)
                  advancedVals == [i \in 1..numAdvanced |->
                       ring[SlotOf(WrapPos(consTail + i - 1))]]
              IN
              /\ consTail' = headPos
              /\ dequeued' = dequeued \o advancedVals
              /\ UNCHANGED <<prodHead, prodTail, consHead, ring, enqueued>>
            ELSE
              /\ UNCHANGED <<prodHead, prodTail, consHead, consTail, ring>>
              /\ UNCHANGED historyVars
    /\ phase' = [phase EXCEPT ![t] = "Idle"]
    /\ reservedN' = [reservedN EXCEPT ![t] = 0]
    /\ reservedVals' = [reservedVals EXCEPT ![t] = <<>>]
    \* Clear stale head after publish
    /\ rtsStaleHead' = [rtsStaleHead EXCEPT ![t] = [valid |-> FALSE, cnt |-> 0, pos |-> 0]]
    /\ UNCHANGED <<reservedOH, side>>
    /\ UNCHANGED <<prodCnt, consCnt>>
    /\ UNCHANGED staleVars
    /\ UNCHANGED stallVars
    /\ UNCHANGED peekVars
    /\ UNCHANGED freshVars

\* ========================================================================
\* RTS Stale Head Capture (Scenario 4: rte_ring_rts_elem_pvt.h:49)
\* ========================================================================

\* Models a RELAXED load of head (cnt, pos) during update_tail.
\* The stale value must be a (cnt, pos) pair that head.raw has actually held.
\* Since head advances monotonically (pos += n, cnt += 1 per reserve),
\* valid stale values are: (tailCnt + k, WrapPos(tail + k)) for some k.
\*
\* Critical constraint: C11 same-thread ordering guarantees that the
\* RELAXED load sees at least the thread's OWN CAS result. The thread's
\* CAS stored head = (tailCnt + k_own, WrapPos(tail + k_own)) where
\* k_own corresponds to the thread's reservation end position.
\* So k >= k_own (thread can't see a value older than its own CAS).
RTSCaptureHead(t) ==
    /\ Mode = "RTS"
    /\ phase[t] = "Writing"
    /\ stalled[t] = FALSE
    /\ rtsStaleHead[t].valid = FALSE
    /\ IF side[t] = "prod" THEN
         \* k_min: thread's own CAS advanced head TO reservedOH + reservedN
         \* k_max: current head position
         LET kMin == WrapPos(WrapPos(reservedOH[t] + reservedN[t]) - prodTail + 2 * Capacity)
             kMax == WrapPos(prodHead - prodTail + 2 * Capacity)
         IN \E k \in kMin..kMax :
              LET stalePos == WrapPos(prodTail + k)
                  staleCnt == (prodTailCnt + k) % CntMax
              IN rtsStaleHead' = [rtsStaleHead EXCEPT ![t] =
                   [valid |-> TRUE, cnt |-> staleCnt, pos |-> stalePos]]
       ELSE
         LET kMin == WrapPos(WrapPos(reservedOH[t] + reservedN[t]) - consTail + 2 * Capacity)
             kMax == WrapPos(consHead - consTail + 2 * Capacity)
         IN \E k \in kMin..kMax :
              LET stalePos == WrapPos(consTail + k)
                  staleCnt == (consTailCnt + k) % CntMax
              IN rtsStaleHead' = [rtsStaleHead EXCEPT ![t] =
                   [valid |-> TRUE, cnt |-> staleCnt, pos |-> stalePos]]
    /\ UNCHANGED ringVars
    /\ UNCHANGED threadVars
    /\ UNCHANGED rtsVars
    /\ UNCHANGED staleVars
    /\ UNCHANGED stallVars
    /\ UNCHANGED peekVars
    /\ UNCHANGED historyVars
    /\ UNCHANGED freshVars

\* ========================================================================
\* Stale Read Action (Scenario 2: rte_ring_c11_pvt.h:104-105)
\* ========================================================================

\* A thread's view of the opposing tail may lag behind the actual value.
\* This models weak memory ordering: the acquire-load of s->tail may return
\* any value between the thread's last observation and the current actual.
StaleRead(t) ==
    /\ stalled[t] = FALSE
    \* Update visible tails to any value between current view and actual
    /\ \E newVisCons \in {v \in PosRange :
            \* Between current view and actual consTail
            LET lo == visibleConsTail[t]
                hi == consTail
            IN WrapPos(v - lo + 2 * Capacity) <= WrapPos(hi - lo + 2 * Capacity)} :
       visibleConsTail' = [visibleConsTail EXCEPT ![t] = newVisCons]
    /\ \E newVisProd \in {v \in PosRange :
            LET lo == visibleProdTail[t]
                hi == prodTail
            IN WrapPos(v - lo + 2 * Capacity) <= WrapPos(hi - lo + 2 * Capacity)} :
       visibleProdTail' = [visibleProdTail EXCEPT ![t] = newVisProd]
    /\ UNCHANGED ringVars
    /\ UNCHANGED threadVars
    /\ UNCHANGED rtsVars
    /\ UNCHANGED stallVars
    /\ UNCHANGED peekVars
    /\ UNCHANGED rtsStaleHeadVars
    /\ UNCHANGED historyVars
    /\ UNCHANGED freshVars

\* ========================================================================
\* Thread Stall / Crash (Scenario 1: rte_ring_c11_pvt.h:35-37 window)
\* ========================================================================

\* A thread stalls between Reserve and PublishTail, blocking tail progress
Stall(t) ==
    /\ phase[t] \in {"Reserved", "Writing"}
    /\ stalled[t] = FALSE
    /\ stalled' = [stalled EXCEPT ![t] = TRUE]
    /\ UNCHANGED ringVars
    /\ UNCHANGED threadVars
    /\ UNCHANGED rtsVars
    /\ UNCHANGED staleVars
    /\ UNCHANGED peekVars
    /\ UNCHANGED rtsStaleHeadVars
    /\ UNCHANGED historyVars
    /\ UNCHANGED freshVars

\* ========================================================================
\* Peek Mode Actions (Scenario 3: rte_ring_peek_elem_pvt.h)
\* ========================================================================

\* --- Peek Start: reserve slots but don't write data yet ---
\* Models __rte_ring_do_enqueue_start (rte_ring_peek_elem_pvt.h:113-140)
\* Only supports ST and HTS modes (line 128-134: MPMC/RTS assert-fail)
PeekStartProd(t, n) ==
    /\ Mode \in {"HTS"}  \* Only HTS supports MT peek (ST not modeled)
    /\ phase[t] = "Idle"
    /\ stalled[t] = FALSE
    /\ peekActive[t] = FALSE
    /\ n \in 1..MaxBatch
    \* HTS gate (rte_ring_peek_elem_pvt.h:124-126 calls hts_move_prod_head)
    /\ prodHead = prodTail
    /\ LET stail == consTail
           free  == WrapPos(Capacity + stail - prodHead + 2 * Capacity)
           actual_n == IF n > free THEN 0 ELSE n
       IN
       /\ actual_n > 0
       /\ prodHead' = WrapPos(prodHead + actual_n)
       /\ phase' = [phase EXCEPT ![t] = "Reserved"]
       /\ reservedOH' = [reservedOH EXCEPT ![t] = prodHead]
       /\ reservedN' = [reservedN EXCEPT ![t] = actual_n]
       /\ side' = [side EXCEPT ![t] = "prod"]
       /\ peekActive' = [peekActive EXCEPT ![t] = TRUE]
       /\ reservedVals' = [reservedVals EXCEPT ![t] =
            [i \in 1..actual_n |-> nextVal + i - 1]]
       /\ nextVal' = nextVal + actual_n
       /\ visibleConsTail' = [visibleConsTail EXCEPT ![t] = consTail]
    /\ UNCHANGED <<prodTail, consHead, consTail, ring>>
    /\ UNCHANGED rtsVars
    /\ UNCHANGED visibleProdTail
    /\ UNCHANGED stallVars
    /\ UNCHANGED rtsStaleHeadVars
    /\ UNCHANGED historyVars

PeekStartCons(t, n) ==
    /\ Mode \in {"HTS"}
    /\ phase[t] = "Idle"
    /\ stalled[t] = FALSE
    /\ peekActive[t] = FALSE
    /\ n \in 1..MaxBatch
    /\ consHead = consTail
    /\ LET stail == prodTail
           entries == WrapPos(stail - consHead + 2 * Capacity)
           actual_n == IF n > entries THEN 0 ELSE n
       IN
       /\ actual_n > 0
       /\ consHead' = WrapPos(consHead + actual_n)
       /\ phase' = [phase EXCEPT ![t] = "Reserved"]
       /\ reservedOH' = [reservedOH EXCEPT ![t] = consHead]
       /\ reservedN' = [reservedN EXCEPT ![t] = actual_n]
       /\ side' = [side EXCEPT ![t] = "cons"]
       /\ peekActive' = [peekActive EXCEPT ![t] = TRUE]
       /\ reservedVals' = [reservedVals EXCEPT ![t] = <<>>]
       /\ visibleProdTail' = [visibleProdTail EXCEPT ![t] = prodTail]
    /\ UNCHANGED <<prodHead, prodTail, consTail, ring>>
    /\ UNCHANGED rtsVars
    /\ UNCHANGED visibleConsTail
    /\ UNCHANGED stallVars
    /\ UNCHANGED rtsStaleHeadVars
    /\ UNCHANGED historyVars
    /\ UNCHANGED freshVars

\* --- Peek Finish: commit n slots (n=0 aborts) ---
\* Models rte_ring_enqueue_elem_finish via __rte_ring_hts_set_head_tail
\* (rte_ring_peek_elem_pvt.h:96-108)
\* n=0 abort: head reverts to tail (line 104-105: pos = tail + 0 = tail)
PeekFinish(t, commitN) ==
    /\ peekActive[t] = TRUE
    /\ phase[t] \in {"Reserved", "Writing"}
    /\ stalled[t] = FALSE
    /\ commitN \in 0..reservedN[t]
    /\ IF side[t] = "prod" THEN
         \* __rte_ring_hts_set_head_tail (rte_ring_peek_elem_pvt.h:104-105)
         \* pos = tail + num; head = pos; tail = pos
         LET newPos == WrapPos(reservedOH[t] + commitN)
         IN
         /\ prodHead' = newPos
         /\ prodTail' = newPos
         /\ IF commitN > 0 THEN
              \* Write committed values to ring
              /\ ring' = [i \in 0..(Capacity - 1) |->
                   IF \E j \in 1..commitN :
                        SlotOf(WrapPos(reservedOH[t] + j - 1)) = i
                   THEN reservedVals[t][
                        CHOOSE j \in 1..commitN :
                             SlotOf(WrapPos(reservedOH[t] + j - 1)) = i]
                   ELSE ring[i]]
              /\ enqueued' = enqueued \o SubSeq(reservedVals[t], 1, commitN)
              /\ UNCHANGED dequeued
            ELSE
              /\ UNCHANGED <<ring, enqueued, dequeued>>
         /\ UNCHANGED <<consHead, consTail>>
       ELSE
         LET newPos == WrapPos(reservedOH[t] + commitN)
         IN
         /\ consHead' = newPos
         /\ consTail' = newPos
         /\ IF commitN > 0 THEN
              \* Read committed values from ring
              LET vals == [j \in 1..commitN |->
                   ring[SlotOf(WrapPos(reservedOH[t] + j - 1))]]
              IN
              /\ dequeued' = dequeued \o vals
              /\ UNCHANGED enqueued
            ELSE
              /\ UNCHANGED <<enqueued, dequeued>>
         /\ UNCHANGED <<prodHead, prodTail, ring>>
    /\ phase' = [phase EXCEPT ![t] = "Idle"]
    /\ peekActive' = [peekActive EXCEPT ![t] = FALSE]
    /\ reservedN' = [reservedN EXCEPT ![t] = 0]
    /\ reservedVals' = [reservedVals EXCEPT ![t] = <<>>]
    /\ UNCHANGED <<reservedOH, side>>
    /\ UNCHANGED rtsVars
    /\ UNCHANGED staleVars
    /\ UNCHANGED stallVars
    /\ UNCHANGED rtsStaleHeadVars
    /\ UNCHANGED freshVars

\* ========================================================================
\* Next State Relation
\* ========================================================================

ReserveProd(t) == \E n \in 1..MaxBatch :
    \/ MPMCReserveProd(t, n)
    \/ HTSReserveProd(t, n)
    \/ RTSReserveProd(t, n)

ReserveCons(t) == \E n \in 1..MaxBatch :
    \/ MPMCReserveCons(t, n)
    \/ HTSReserveCons(t, n)
    \/ RTSReserveCons(t, n)

PublishTail(t) ==
    \/ MPMCPublishTail(t)
    \/ HTSPublishTail(t)
    \/ RTSPublishTail(t)

PeekStart(t) == \E n \in 1..MaxBatch :
    \/ PeekStartProd(t, n)
    \/ PeekStartCons(t, n)

PeekFinishAction(t) == \E n \in 0..MaxBatch :
    PeekFinish(t, n)

Next ==
    \E t \in Thread :
        \/ ReserveProd(t)
        \/ ReserveCons(t)
        \/ WriteData(t)
        \/ PublishTail(t)
        \/ StaleRead(t)
        \/ Stall(t)
        \/ PeekStart(t)
        \/ PeekFinishAction(t)
        \/ RTSCaptureHead(t)

Spec == Init /\ [][Next]_allVars

\* ========================================================================
\* Invariants
\* ========================================================================

\* --- Standard Safety ---

\* RingSafety: every dequeued value was enqueued, in FIFO order
\* The dequeued sequence must be a prefix of enqueued
RingSafety ==
    /\ Len(dequeued) <= Len(enqueued)
    /\ \A i \in 1..Len(dequeued) : dequeued[i] = enqueued[i]

\* CapacityBound: in-flight elements never exceed capacity (Scenario 2)
\* In-flight = prodTail - consTail (elements visible to consumers but not yet consumed)
\* Plus reserved-but-not-published elements
CapacityBound ==
    WrapPos(prodHead - consTail + 2 * Capacity) <= Capacity

\* NoOverwrite: producer doesn't write to slot consumer hasn't finished reading
\* Encoded as: prodHead - consTail <= capacity (head never passes cons tail by > capacity)
NoOverwrite == CapacityBound

\* TailMonotonicity: tails only advance (within modular arithmetic)
\* This is structural — enforced by the actions, checked as a sanity invariant
\* (Checked via temporal property instead — see below)

\* --- Extension Invariants (Scenarios) ---

\* CounterConsistency (Scenario 1, 4): the actual in-flight thread count per
\* side must be < CntMax. If violated, the counter domain is too small and
\* ABA wraparound can occur.
CounterConsistency ==
    Mode = "RTS" =>
    LET prodInFlight == Cardinality({t \in Thread : phase[t] /= "Idle" /\ side[t] = "prod"})
        consInFlight == Cardinality({t \in Thread : phase[t] /= "Idle" /\ side[t] = "cons"})
    IN
    /\ prodInFlight < CntMax
    /\ consInFlight < CntMax

\* NoABA (Scenario 4): the modular counter difference must equal the actual
\* in-flight thread count. If they diverge, a counter has wrapped (ABA)
\* and the last-thread check in update_tail may misfire.
NoABA ==
    Mode = "RTS" =>
    LET prodInFlight == Cardinality({t \in Thread : phase[t] /= "Idle" /\ side[t] = "prod"})
        consInFlight == Cardinality({t \in Thread : phase[t] /= "Idle" /\ side[t] = "cons"})
    IN
    /\ (prodCnt - prodTailCnt + CntMax) % CntMax = prodInFlight
    /\ (consCnt - consTailCnt + CntMax) % CntMax = consInFlight

\* NoGarbageEnqueued: every enqueued value was written by a producer
\* (fresh values start at 1, ring slots initialized to 0). If a 0
\* appears in enqueued, an unwritten slot was exposed to consumers.
NoGarbageEnqueued == \A i \in 1..Len(enqueued) : enqueued[i] > 0

\* --- Structural Invariants ---

\* Head is always >= tail (modular)
HeadTailOrder ==
    /\ WrapPos(prodHead - prodTail + 2 * Capacity) >= 0
    /\ WrapPos(consHead - consTail + 2 * Capacity) >= 0

\* All thread phases are valid
ValidPhases ==
    \A t \in Thread : phase[t] \in {"Idle", "Reserved", "Writing"}

\* HTS mode: at most one thread in-flight PER SIDE
\* HTS serializes prod and cons independently (separate ht structures)
HTSSingleInFlight ==
    Mode = "HTS" =>
    /\ Cardinality({t \in Thread : phase[t] # "Idle" /\ stalled[t] = FALSE /\ side[t] = "prod"}) <= 1
    /\ Cardinality({t \in Thread : phase[t] # "Idle" /\ stalled[t] = FALSE /\ side[t] = "cons"}) <= 1

\* ========================================================================
\* Liveness / Temporal Properties
\* ========================================================================

\* TailProgress (Scenario 1): if no thread is stalled and ring is non-empty,
\* tail eventually advances
NoStalls == \A t \in Thread : stalled[t] = FALSE
TailProgress ==
    \A t \in Thread :
        (phase[t] = "Writing" /\ NoStalls) ~> (phase[t] = "Idle")

\* MPMCStallBlocks (Scenario 1, negative): one stalled producer blocks all
\* producer tail progress. This should FAIL for MPMC mode.
\* Simplified: if any thread is stalled, some Writing thread stays Writing forever.
MPMCStallBlocks ==
    \A t \in Thread :
        ((stalled[t] = TRUE /\ phase[t] # "Idle" /\ side[t] = "prod") =>
         [](\E t2 \in Thread : phase[t2] = "Writing" /\ side[t2] = "prod"))

\* RTSBoundedStall (Scenario 1): in RTS mode, if one thread stalls,
\* other threads can still make progress (up to htd_max slots).
\* Non-stalled Writing threads eventually become Idle.
RTSBoundedStall ==
    \A t \in Thread :
        ((stalled[t] = FALSE /\ phase[t] = "Writing") ~> (phase[t] = "Idle"))

====
__SPECULAR_FILE_END__
cat > 'skills/spec_generation/examples/dpdk-ring/instrumentation-spec.md' <<'__SPECULAR_FILE_END__'
# Instrumentation Spec: DPDK rte_ring

Maps TLA+ spec actions to source code locations for trace harness generation.

## Section 1: Trace Event Schema

### Event Envelope

```json
{
  "event": "<action_name>",
  "thread": "<thread_id>",
  "n": <batch_size>,
  "commitN": <peek_commit_count>,
  "state": {
    "prodHead": <uint32>,
    "prodTail": <uint32>,
    "consHead": <uint32>,
    "consTail": <uint32>
  }
}
```

### State Fields

| Implementation field | TLA+ variable | Access |
|---------------------|---------------|--------|
| `r->prod.head` | `prodHead` | `rte_atomic_load(&r->prod.head)` |
| `r->prod.tail` | `prodTail` | `rte_atomic_load(&r->prod.tail)` |
| `r->cons.head` | `consHead` | `rte_atomic_load(&r->cons.head)` |
| `r->cons.tail` | `consTail` | `rte_atomic_load(&r->cons.tail)` |

For RTS mode, also capture:
| `r->rts_prod.head.val.cnt` | `prodCnt` | 64-bit atomic load, extract upper 32 bits |
| `r->rts_prod.tail.val.cnt` | `prodTailCnt` | 64-bit atomic load, extract upper 32 bits |

### Thread ID

Use `rte_lcore_id()` as the thread identifier string.

## Section 2: Action-to-Code Mapping

### ReserveProd

- **Spec action**: `MPMCReserveProd` / `HTSReserveProd` / `RTSReserveProd`
- **Code locations**:
  - MPMC: `rte_ring_elem_pvt.h:414-415` (`__rte_ring_move_prod_head`)
  - HTS: `rte_ring_hts_elem_pvt.h:216` (`__rte_ring_hts_move_prod_head`)
  - RTS: `rte_ring_rts_elem_pvt.h:231` (`__rte_ring_rts_move_prod_head`)
- **Trigger**: AFTER the move_head function returns (CAS succeeded)
- **Event name**: `"ReserveProd"`
- **Fields**: `thread`, `n` (return value from move_head), `state` (weak: prodHead, consHead)
- **Notes**: For MPMC, `n` comes from the return value. `old_head` is captured in `prod_head` local. State snapshot must be taken AFTER CAS succeeds.

### ReserveCons

- **Spec action**: `MPMCReserveCons` / `HTSReserveCons` / `RTSReserveCons`
- **Code locations**:
  - MPMC: `rte_ring_elem_pvt.h:461-462` (`__rte_ring_move_cons_head`)
  - HTS: `rte_ring_hts_elem_pvt.h:257` (`__rte_ring_hts_move_cons_head`)
  - RTS: `rte_ring_rts_elem_pvt.h:272` (`__rte_ring_rts_move_cons_head`)
- **Trigger**: AFTER the move_head function returns
- **Event name**: `"ReserveCons"`
- **Fields**: `thread`, `n`, `state` (weak: prodHead, consHead)

### WriteData

- **Spec action**: `WriteData`
- **Code locations**:
  - Enqueue: `rte_ring_elem_pvt.h:419` (`__rte_ring_enqueue_elems`)
  - Dequeue: `rte_ring_elem_pvt.h:466` (`__rte_ring_dequeue_elems`)
- **Trigger**: AFTER the copy function returns
- **Event name**: `"WriteData"`
- **Fields**: `thread`
- **Notes**: No state snapshot needed (ring positions unchanged during copy). The side (prod/cons) is inferred from the preceding Reserve event.

### PublishTail

- **Spec action**: `MPMCPublishTail` / `HTSPublishTail` / `RTSPublishTail`
- **Code locations**:
  - MPMC: `rte_ring_elem_pvt.h:421` → `rte_ring_c11_pvt.h:25-45` (`__rte_ring_update_tail`)
  - HTS: `rte_ring_hts_elem_pvt.h:220` → `rte_ring_hts_elem_pvt.h:26-43` (`__rte_ring_hts_update_tail`)
  - RTS: `rte_ring_rts_elem_pvt.h:235` → `rte_ring_rts_elem_pvt.h:24-62` (`__rte_ring_rts_update_tail`)
- **Trigger**: AFTER the update_tail function returns
- **Event name**: `"PublishTail"`
- **Fields**: `thread`, `state` (strong: all four positions)
- **Notes**: This is the linearization point. Full state snapshot is critical here.

### PeekStart

- **Spec action**: `PeekStartProd` / `PeekStartCons`
- **Code locations**:
  - Enqueue: `rte_ring_peek_elem_pvt.h:113-140` (`__rte_ring_do_enqueue_start`)
  - Dequeue: `rte_ring_peek_elem_pvt.h:146-177` (`__rte_ring_do_dequeue_start`)
- **Trigger**: AFTER the start function returns
- **Event name**: `"PeekStart"`
- **Fields**: `thread`, `n`, `state` (weak: prodHead, consHead)

### PeekFinish

- **Spec action**: `PeekFinish`
- **Code locations**:
  - ST: `rte_ring_peek_elem_pvt.h:52-63` (`__rte_ring_st_set_head_tail`)
  - HTS: `rte_ring_peek_elem_pvt.h:96-108` (`__rte_ring_hts_set_head_tail`)
- **Trigger**: AFTER the set_head_tail function returns
- **Event name**: `"PeekFinish"`
- **Fields**: `thread`, `commitN` (the `num` parameter), `state` (strong: all four positions)

### Stall

- **Spec action**: `Stall`
- **Code locations**: N/A (injected by test harness, not from application code)
- **Trigger**: Test harness injects a sleep/pause between Reserve and PublishTail
- **Event name**: `"Stall"`
- **Fields**: `thread`
- **Notes**: This is a fault-injection event. The test harness must emit this event when it deliberately stalls a thread (e.g., via `usleep()` or signal-based suspension).

## Section 3: Special Considerations

### Thread Interleaving

DPDK uses pinned-core polling, so each lcore runs one thread. Events from different lcores will interleave in the trace. The trace file must be written with proper synchronization (e.g., per-thread buffering + flush, or a global lock on the trace writer).

### Initial State

The trace should start after `rte_ring_create()` completes. The initial state is:
- `prodHead = prodTail = consHead = consTail = 0`
- All ring slots are empty

If the ring has been pre-populated, the first trace event should include the initial state in a special `"Init"` event.

### Mode Selection

The ring's sync mode is determined at creation time and doesn't change. The trace should include the mode in the first event or as a separate metadata event:
```json
{"event": "Init", "mode": "MPMC", "capacity": 3}
```

The Trace.cfg constants (Mode, Capacity) must match the actual ring configuration.

### RTS Counter Domain

For RTS mode traces, the counter values will be real uint32_t values that can grow very large. The Trace.tla should either:
1. Use the actual counter values (set CntMax high enough), or
2. Map counters modulo CntMax in the trace post-processing step

### Batch Size

The `n` field in Reserve events is the ACTUAL number of slots reserved (the return value), not the requested number. For `RTE_RING_QUEUE_VARIABLE` behavior, this may be less than requested.

### WriteData Elision

In high-performance scenarios, the WriteData event may be elided since it doesn't change ring metadata. The Trace.tla handles this by making WriteData a non-validating action (no post-state check). If elided, the base spec's WriteData action will fire as a silent action between Reserve and PublishTail.
__SPECULAR_FILE_END__
cat > 'skills/spec_generation/examples/etcdraft.tla' <<'__SPECULAR_FILE_END__'
--------------------------------- MODULE etcdraft ---------------------------------
\* Copyright 2024 The etcd Authors
\*
\* Licensed under the Apache License, Version 2.0 (the "License");
\* you may not use this file except in compliance with the License.
\* You may obtain a copy of the License at
\*
\*     http://www.apache.org/licenses/LICENSE-2.0
\*
\* Unless required by applicable law or agreed to in writing, software
\* distributed under the License is distributed on an "AS IS" BASIS,
\* WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
\* See the License for the specific language governing permissions and
\* limitations under the License.
\*
\*
\* This is the formal specification for the Raft consensus algorithm.
\*
\* Copyright 2014 Diego Ongaro, 2015 Brandon Amos and Huanchen Zhang,
\* 2016 Daniel Ricketts, 2021 George Pîrlea and Darius Foo.
\*
\* This work is licensed under the Creative Commons Attribution-4.0
\* International License https://creativecommons.org/licenses/by/4.0/

EXTENDS Naturals, Integers, Bags, FiniteSets, Sequences, SequencesExt, FiniteSetsExt, BagsExt, TLC

\* The initial and global set of server IDs.
CONSTANTS InitServer, Server

\* Log metadata to distinguish values from configuration changes.
CONSTANT ValueEntry, ConfigEntry

\* Server states.
CONSTANTS 
    \* @type: Str;
    Follower,
    \* @type: Str;
    Candidate,
    \* @type: Str;
    Leader

\* A reserved value.
CONSTANTS 
    \* @type: Int;
    Nil

\* Message types:
CONSTANTS 
    \* @type: Str;
    RequestVoteRequest,
    \* @type: Str;
    RequestVoteResponse,
    \* @type: Str;
    AppendEntriesRequest,
    \* @type: Str;
    AppendEntriesResponse


----
\* Global variables

\* A bag of records representing requests and responses sent from one server
\* to another. We differentiate between the message types to support Apalache.
VARIABLE
    \* @typeAlias: ENTRY = [term: Int, value: Int];
    \* @typeAlias: LOGT = Seq(ENTRY);
    \* @typeAlias: RVREQT = [mtype: Str, mterm: Int, mlastLogTerm: Int, mlastLogIndex: Int, msource: Int, mdest: Int];
    \* @typeAlias: RVRESPT = [mtype: Str, mterm: Int, mvoteGranted: Bool, msource: Int, mdest: Int ];
    \* @typeAlias: AEREQT = [mtype: Str, mterm: Int, mprevLogIndex: Int, mprevLogTerm: Int, mentries: LOGT, mcommitIndex: Int, msource: Int, mdest: Int ];
    \* @typeAlias: AERESPT = [mtype: Str, mterm: Int, msuccess: Bool, mmatchIndex: Int, msource: Int, mdest: Int ];
    \* @typeAlias: MSG = [ wrapped: Bool, mtype: Str, mterm: Int, msource: Int, mdest: Int, RVReq: RVREQT, RVResp: RVRESPT, AEReq: AEREQT, AEResp: AERESPT ];
    \* @type: MSG -> Int;
    messages
VARIABLE 
    pendingMessages
messageVars == <<messages, pendingMessages>>

----
\* The following variables are all per server (functions with domain Server).

\* The server's term number.
VARIABLE 
    \* @type: Int -> Int;
    currentTerm
\* The server's state (Follower, Candidate, or Leader).
VARIABLE 
    \* @type: Int -> Str;
    state
\* The candidate the server voted for in its current term, or
\* Nil if it hasn't voted for any.
VARIABLE 
    \* @type: Int -> Int;
    votedFor
serverVars == <<currentTerm, state, votedFor>>

\* A Sequence of log entries. The index into this sequence is the index of the
\* log entry. Unfortunately, the Sequence module defines Head(s) as the entry
\* with index 1, so be careful not to use that!
VARIABLE 
    \* @type: Int -> [ entries: LOGT, len: Int ];
    log
\* The index of the latest entry in the log the state machine may apply.
VARIABLE 
    \* @type: Int -> Int;
    commitIndex
logVars == <<log, commitIndex>>

\* The following variables are used only on candidates:
\* The set of servers from which the candidate has received a RequestVote
\* response in its currentTerm.
VARIABLE 
    \* @type: Int -> Set(Int);
    votesResponded
\* The set of servers from which the candidate has received a vote in its
\* currentTerm.
VARIABLE 
    \* @type: Int -> Set(Int);
    votesGranted
\* @type: Seq(Int -> Set(Int));
candidateVars == <<votesResponded, votesGranted>>

\* The following variables are used only on leaders:
\* The latest entry that each follower has acknowledged is the same as the
\* leader's. This is used to calculate commitIndex on the leader.
VARIABLE 
    \* @type: Int -> (Int -> Int);
    matchIndex
VARIABLE
    pendingConfChangeIndex
leaderVars == <<matchIndex, pendingConfChangeIndex>>

\* @type: Int -> [jointConfig: Seq(Set(int)), learners: Set(int)]
VARIABLE 
    config
VARIABLE 
    reconfigCount

configVars == <<config, reconfigCount>>

VARIABLE 
    durableState

\* End of per server variables.
----

\* All variables; used for stuttering (asserting state hasn't changed).
vars == <<messageVars, serverVars, candidateVars, leaderVars, logVars, configVars, durableState>>


----
\* Helpers

\* The set of all quorums. This just calculates simple majorities, but the only
\* important property is that every quorum overlaps with every other.
Quorum(c) == {i \in SUBSET(c) : Cardinality(i) * 2 > Cardinality(c)}

\* The term of the last entry in a log, or 0 if the log is empty.
\* @type: LOGT => Int;
LastTerm(xlog) == IF xlog = <<>> THEN 0 ELSE xlog[Len(xlog)].term

\* Helper for Send and Reply. Given a message m and bag of messages, return a
\* new bag of messages with one more m in it.
\* @type: (MSG, MSG -> Int) => MSG -> Int;
WithMessage(m, msgs) == msgs (+) SetToBag({m})

\* Helper for Discard and Reply. Given a message m and bag of messages, return
\* a new bag of messages with one less m in it.
\* @type: (MSG, MSG -> Int) => MSG -> Int;
WithoutMessage(m, msgs) == msgs (-) SetToBag({m})

\* Add a message to the bag of pendingMessages.
SendDirect(m) == 
    pendingMessages' = WithMessage(m, pendingMessages)

\* All pending messages sent from node i
PendingMessages(i) ==
    FoldBag(LAMBDA x, y: IF y.msource = i THEN BagAdd(x,y) ELSE x, EmptyBag, pendingMessages)

\* Remove all messages in pendingMessages that were sent from node i
ClearPendingMessages(i) ==
    pendingMessages (-) PendingMessages(i)

\* Move all messages which was sent from node i in pendingMessages to messages
SendPendingMessages(i) ==
    LET msgs == PendingMessages(i)
    IN /\ messages' = msgs (+) messages
       /\ pendingMessages' = pendingMessages (-) msgs

\* Remove a message from the bag of messages. Used when a server is done
DiscardDirect(m) ==
    messages' = WithoutMessage(m, messages)

\* Combination of Send and Discard
ReplyDirect(response, request) ==
    /\ pendingMessages' = WithMessage(response, pendingMessages)
    /\ messages' = WithoutMessage(request, messages)

\* Default: change when needed
 Send(m) == SendDirect(m)
 Reply(response, request) == ReplyDirect(response, request) 
 Discard(m) == DiscardDirect(m)
     
MaxOrZero(s) == IF s = {} THEN 0 ELSE Max(s)

GetJointConfig(i) == 
    config[i].jointConfig

GetConfig(i) == 
    GetJointConfig(i)[1]

GetOutgoingConfig(i) ==
    GetJointConfig(i)[2]

IsJointConfig(i) ==
    /\ GetJointConfig(i)[2] # {}

GetLearners(i) ==
    config[i].learners

\* Apply conf change log entry to configuration
ApplyConfigUpdate(i, k) ==
    [config EXCEPT ![i]= [jointConfig |-> << log[i][k].value.newconf, {} >>, learners |-> log[i][k].value.learners]]

CommitTo(i, c) ==
    commitIndex' = [commitIndex EXCEPT ![i] = Max({@, c})]

CurrentLeaders == {i \in Server : state[i] = Leader}

PersistState(i) == 
    durableState' = [durableState EXCEPT ![i] = [
        currentTerm |-> currentTerm[i],
        votedFor |-> votedFor[i],
        log |-> Len(log[i]),
        commitIndex |-> commitIndex[i],
        config |-> config[i]
    ]]

----
\* Define initial values for all variables
InitMessageVars == /\ messages = EmptyBag
                   /\ pendingMessages = EmptyBag
InitServerVars == /\ currentTerm = [i \in Server |-> 0]
                  /\ state       = [i \in Server |-> Follower]
                  /\ votedFor    = [i \in Server |-> Nil]
InitCandidateVars == /\ votesResponded = [i \in Server |-> {}]
                     /\ votesGranted   = [i \in Server |-> {}]
InitLeaderVars == /\ matchIndex = [i \in Server |-> [j \in Server |-> 0]]
                  /\ pendingConfChangeIndex = [i \in Server |-> 0]
InitLogVars == /\ log          = [i \in Server |-> <<>>]
               /\ commitIndex  = [i \in Server |-> 0]
InitConfigVars == /\ config = [i \in Server |-> [ jointConfig |-> <<InitServer, {}>>, learners |-> {}]]
                  /\ reconfigCount = 0 
InitDurableState == 
    durableState = [ i \in Server |-> [
        currentTerm |-> currentTerm[i],
        votedFor |-> votedFor[i],
        log |-> Len(log[i]),
        commitIndex |-> commitIndex[i],
        config |-> config[i]
    ]]

Init == /\ InitMessageVars
        /\ InitServerVars
        /\ InitCandidateVars
        /\ InitLeaderVars
        /\ InitLogVars
        /\ InitConfigVars
        /\ InitDurableState

----
\* Define state transitions

\* Server i restarts from stable storage.
\* It loses everything but its currentTerm, commitIndex, votedFor, log, and config in durable state.
\* @type: Int => Bool;
Restart(i) ==
    /\ state'          = [state EXCEPT ![i] = Follower]
    /\ votesResponded' = [votesResponded EXCEPT ![i] = {}]
    /\ votesGranted'   = [votesGranted EXCEPT ![i] = {}]
    /\ matchIndex'     = [matchIndex EXCEPT ![i] = [j \in Server |-> 0]]
    /\ pendingConfChangeIndex' = [pendingConfChangeIndex EXCEPT ![i] = 0]
    /\ pendingMessages' = ClearPendingMessages(i)
    /\ currentTerm' = [currentTerm EXCEPT ![i] = durableState[i].currentTerm]
    /\ commitIndex' = [commitIndex EXCEPT ![i] = durableState[i].commitIndex]
    /\ votedFor' = [votedFor EXCEPT ![i] = durableState[i].votedFor]
    /\ log' = [log EXCEPT ![i] = SubSeq(@, 1, durableState[i].log)]
    /\ config' = [config EXCEPT ![i] = durableState[i].config]
    /\ UNCHANGED <<messages, durableState, reconfigCount>>

\* Server i times out and starts a new election.
\* @type: Int => Bool;
Timeout(i) == /\ state[i] \in {Follower, Candidate}
              /\ i \in GetConfig(i)
              /\ state' = [state EXCEPT ![i] = Candidate]
              /\ currentTerm' = [currentTerm EXCEPT ![i] = currentTerm[i] + 1]
              /\ votedFor' = [votedFor EXCEPT ![i] = i]
              /\ votesResponded' = [votesResponded EXCEPT ![i] = {}]
              /\ votesGranted'   = [votesGranted EXCEPT ![i] = {}]
              /\ UNCHANGED <<messageVars, leaderVars, logVars, configVars, durableState>>

\* Candidate i sends j a RequestVote request.
\* @type: (Int, Int) => Bool;
RequestVote(i, j) ==
    /\ state[i] = Candidate
    /\ j \in ((GetConfig(i) \union GetLearners(i)) \ votesResponded[i])
    /\ IF i # j 
        THEN Send([mtype            |-> RequestVoteRequest,
                   mterm            |-> currentTerm[i],
                   mlastLogTerm     |-> LastTerm(log[i]),
                   mlastLogIndex    |-> Len(log[i]),
                   msource          |-> i,
                   mdest            |-> j])
        ELSE Send([mtype            |-> RequestVoteResponse,
                   mterm            |-> currentTerm[i],
                   mvoteGranted     |-> TRUE,
                   msource          |-> i,
                   mdest            |-> i])
    /\ UNCHANGED <<messages, serverVars, candidateVars, leaderVars, logVars, configVars, durableState>>

\* Leader i sends j an AppendEntries request containing entries in [b,e) range.
\* N.B. range is right open
\* @type: (Int, Int, <<Int, Int>>, Int) => Bool;
AppendEntriesInRangeToPeer(subtype, i, j, range) ==
    /\ i /= j
    /\ range[1] <= range[2]
    /\ state[i] = Leader
    /\ j \in GetConfig(i) \union GetLearners(i)
    /\ LET 
        prevLogIndex == range[1] - 1
        \* The following upper bound on prevLogIndex is unnecessary
        \* but makes verification substantially simpler.
        prevLogTerm == IF prevLogIndex > 0 /\ prevLogIndex <= Len(log[i]) THEN
                            log[i][prevLogIndex].term
                        ELSE
                            0
        \* Send the entries
        lastEntry == Min({Len(log[i]), range[2]-1})
        entries == SubSeq(log[i], range[1], lastEntry)
        commit == IF subtype = "heartbeat" THEN Min({commitIndex[i], matchIndex[i][j]}) ELSE Min({commitIndex[i], lastEntry})
       IN /\ Send( [mtype          |-> AppendEntriesRequest,
                    msubtype       |-> subtype,
                    mterm          |-> currentTerm[i],
                    mprevLogIndex  |-> prevLogIndex,
                    mprevLogTerm   |-> prevLogTerm,
                    mentries       |-> entries,
                    mcommitIndex   |-> commit,
                    msource        |-> i,
                    mdest          |-> j])
          /\ UNCHANGED <<messages, serverVars, candidateVars, leaderVars, logVars, configVars, durableState>> 

\* etcd leader sends MsgAppResp to itself immediately after appending log entry 
AppendEntriesToSelf(i) ==
    /\ state[i] = Leader
    /\ Send([mtype           |-> AppendEntriesResponse,
             msubtype        |-> "app",
             mterm           |-> currentTerm[i],
             msuccess        |-> TRUE,
             mmatchIndex     |-> Len(log[i]),
             msource         |-> i,
             mdest           |-> i])
    /\ UNCHANGED <<messages, serverVars, candidateVars, leaderVars, logVars, configVars, durableState>>

AppendEntries(i, j, range) ==
    AppendEntriesInRangeToPeer("app", i, j, range)

Heartbeat(i, j) ==
    \* heartbeat is equivalent to an append-entry request with 0 entry index 1
    AppendEntriesInRangeToPeer("heartbeat", i, j, <<1,1>>)

SendSnapshot(i, j, index) ==
    AppendEntriesInRangeToPeer("snapshot", i, j, <<1,index+1>>)
 
\* Candidate i transitions to leader.
\* @type: Int => Bool;
BecomeLeader(i) ==
    /\ state[i] = Candidate
    /\ votesGranted[i] \in Quorum(GetConfig(i))
    /\ state'      = [state EXCEPT ![i] = Leader]
    /\ matchIndex' = [matchIndex EXCEPT ![i] =
                         [j \in Server |-> IF j = i THEN Len(log[i]) ELSE 0]]
    /\ UNCHANGED <<messageVars, currentTerm, votedFor, pendingConfChangeIndex, candidateVars, logVars, configVars, durableState>>
    
Replicate(i, v, t) == 
    /\ t \in {ValueEntry, ConfigEntry}
    /\ state[i] = Leader
    /\ LET entry == [term  |-> currentTerm[i],
                     type  |-> t,
                     value |-> v]
           newLog == Append(log[i], entry)
       IN  /\ log' = [log EXCEPT ![i] = newLog]

\* Leader i receives a client request to add v to the log.
\* @type: (Int, Int) => Bool;
ClientRequest(i, v) ==
    /\ Replicate(i, [val |-> v], ValueEntry)
    /\ UNCHANGED <<messageVars, serverVars, candidateVars, leaderVars, commitIndex, configVars, durableState>>

\* Leader i advances its commitIndex.
\* This is done as a separate step from handling AppendEntries responses,
\* in part to minimize atomic regions, and in part so that leaders of
\* single-server clusters are able to mark entries committed.
\* @type: Int => Bool;
AdvanceCommitIndex(i) ==
    /\ state[i] = Leader
    /\ LET \* The set of servers that agree up through index.
           Agree(index) == {k \in GetConfig(i) : matchIndex[i][k] >= index}
           logSize == Len(log[i])
           \* logSize == MaxLogLength
           \* The maximum indexes for which a quorum agrees
           agreeIndexes == {index \in 1..logSize :
                                Agree(index) \in Quorum(GetConfig(i))}
           \* New value for commitIndex'[i]
           newCommitIndex ==
              IF /\ agreeIndexes /= {}
                 /\ log[i][Max(agreeIndexes)].term = currentTerm[i]
              THEN
                  Max(agreeIndexes)
              ELSE
                  commitIndex[i]
       IN
        /\ CommitTo(i, newCommitIndex)
    /\ UNCHANGED <<messageVars, serverVars, candidateVars, leaderVars, log, configVars, durableState>>

    
\* Leader i adds a new server j or promote learner j
AddNewServer(i, j) ==
    /\ state[i] = Leader
    /\ j \notin GetConfig(i)
    /\ ~IsJointConfig(i)
    /\ IF pendingConfChangeIndex[i] = 0 THEN
            /\ Replicate(i, [newconf |-> GetConfig(i) \union {j}, learners |-> GetLearners(i)], ConfigEntry)
            /\ pendingConfChangeIndex' = [pendingConfChangeIndex EXCEPT ![i]=Len(log'[i])]
       ELSE 
            /\ Replicate(i, <<>>, ValueEntry)
            /\ UNCHANGED <<pendingConfChangeIndex>>
    /\ UNCHANGED <<messageVars, serverVars, candidateVars, matchIndex, commitIndex, configVars, durableState>>

\* Leader i adds a leaner j to the cluster.
AddLearner(i, j) ==
    /\ state[i] = Leader
    /\ j \notin GetConfig(i) \union GetLearners(i)
    /\ ~IsJointConfig(i)
    /\ IF pendingConfChangeIndex[i] = 0 THEN 
            /\ Replicate(i, [newconf |-> GetConfig(i), learners |-> GetLearners(i) \union {j}], ConfigEntry)
            /\ pendingConfChangeIndex' = [pendingConfChangeIndex EXCEPT ![i]=Len(log'[i])]
       ELSE 
            /\ Replicate(i, <<>>, ValueEntry)
            /\ UNCHANGED <<pendingConfChangeIndex>>
    /\ UNCHANGED <<messageVars, serverVars, candidateVars, matchIndex, commitIndex, configVars, durableState>>

\* Leader i removes a server j (possibly itself) from the cluster.
DeleteServer(i, j) ==
    /\ state[i] = Leader
    /\ j \in GetConfig(i) \union GetLearners(i)
    /\ ~IsJointConfig(i)
    /\ IF pendingConfChangeIndex[i] = 0 THEN
            /\ Replicate(i, [newconf |-> GetConfig(i) \ {j}, learners |-> GetLearners(i) \ {j}], ConfigEntry)
            /\ pendingConfChangeIndex' = [pendingConfChangeIndex EXCEPT ![i]=Len(log'[i])]
       ELSE 
            /\ Replicate(i, <<>>, ValueEntry)
            /\ UNCHANGED <<pendingConfChangeIndex>>
    /\ UNCHANGED <<messageVars, serverVars, candidateVars, matchIndex, commitIndex, configVars, durableState>>

ApplySimpleConfChange(i) ==
    /\ ~IsJointConfig(i)
    /\ LET k == SelectLastInSubSeq(log[i], 1, commitIndex[i], LAMBDA x: x.type = ConfigEntry)
       IN 
            /\ k > 0
            /\ k <= commitIndex[i]
            /\ config' = ApplyConfigUpdate(i, k)
            /\ IF state[i] = Leader /\ pendingConfChangeIndex[i] >= k THEN 
                /\ reconfigCount' = reconfigCount + 1
                /\ pendingConfChangeIndex' = [pendingConfChangeIndex EXCEPT ![i] = 0]
               ELSE UNCHANGED <<reconfigCount, pendingConfChangeIndex>>
            /\ UNCHANGED <<messageVars, serverVars, candidateVars, matchIndex, logVars, durableState>>
    
Ready(i) ==
    /\ PersistState(i)
    /\ SendPendingMessages(i)
    /\ UNCHANGED <<serverVars, leaderVars, candidateVars, logVars, configVars, logVars>>

BecomeFollowerOfTerm(i, t) ==
    /\ currentTerm'    = [currentTerm EXCEPT ![i] = t]
    /\ state'          = [state       EXCEPT ![i] = Follower]
    /\ IF currentTerm[i] # t THEN  
            votedFor' = [votedFor    EXCEPT ![i] = Nil]
       ELSE 
            UNCHANGED <<votedFor>>

StepDownToFollower(i) ==
    /\ state[i] \in {Leader, Candidate}
    /\ BecomeFollowerOfTerm(i, currentTerm[i])
    /\ UNCHANGED <<messageVars, candidateVars, leaderVars, logVars, configVars, durableState>>

----
\* Message handlers
\* i = recipient, j = sender, m = message

\* Server i receives a RequestVote request from server j with
\* m.mterm <= currentTerm[i].
\* @type: (Int, Int, RVREQT) => Bool;
HandleRequestVoteRequest(i, j, m) ==
    LET logOk == \/ m.mlastLogTerm > LastTerm(log[i])
                 \/ /\ m.mlastLogTerm = LastTerm(log[i])
                    /\ m.mlastLogIndex >= Len(log[i])
        grant == /\ m.mterm = currentTerm[i]
                 /\ logOk
                 /\ votedFor[i] \in {Nil, j}
    IN /\ m.mterm <= currentTerm[i]
       /\ \/ grant  /\ votedFor' = [votedFor EXCEPT ![i] = j]
          \/ ~grant /\ UNCHANGED votedFor
       /\ Reply([mtype        |-> RequestVoteResponse,
                 mterm        |-> currentTerm[i],
                 mvoteGranted |-> grant,
                 msource      |-> i,
                 mdest        |-> j],
                 m)
       /\ UNCHANGED <<state, currentTerm, candidateVars, leaderVars, logVars, configVars, durableState>>

\* Server i receives a RequestVote response from server j with
\* m.mterm = currentTerm[i].
\* @type: (Int, Int, RVRESPT) => Bool;
HandleRequestVoteResponse(i, j, m) ==
    \* This tallies votes even when the current state is not Candidate, but
    \* they won't be looked at, so it doesn't matter.
    /\ m.mterm = currentTerm[i]
    /\ votesResponded' = [votesResponded EXCEPT ![i] =
                              votesResponded[i] \cup {j}]
    /\ \/ /\ m.mvoteGranted
          /\ votesGranted' = [votesGranted EXCEPT ![i] =
                                  votesGranted[i] \cup {j}]
       \/ /\ ~m.mvoteGranted
          /\ UNCHANGED <<votesGranted>>
    /\ Discard(m)
    /\ UNCHANGED <<pendingMessages, serverVars, votedFor, leaderVars, logVars, configVars, durableState>>

\* @type: (Int, Int, AEREQT, Bool) => Bool;
RejectAppendEntriesRequest(i, j, m, logOk) ==
    /\ \/ m.mterm < currentTerm[i]
       \/ /\ m.mterm = currentTerm[i]
          /\ state[i] = Follower
          /\ \lnot logOk
    /\ Reply([mtype           |-> AppendEntriesResponse,
              msubtype        |-> "app",
              mterm           |-> currentTerm[i],
              msuccess        |-> FALSE,
              mmatchIndex     |-> 0,
              msource         |-> i,
              mdest           |-> j],
              m)
    /\ UNCHANGED <<serverVars, logVars, configVars, durableState>>

\* @type: (Int, MSG) => Bool;
ReturnToFollowerState(i, m) ==
    /\ m.mterm = currentTerm[i]
    /\ state[i] = Candidate
    /\ state' = [state EXCEPT ![i] = Follower]
    /\ UNCHANGED <<messageVars, currentTerm, votedFor, logVars, configVars, durableState>> 

HasNoConflict(i, index, ents) ==
    /\ index <= Len(log[i]) + 1
    /\ \A k \in 1..Len(ents): index + k - 1 <= Len(log[i]) => log[i][index+k-1].term = ents[k].term

\* @type: (Int, Int, Int, AEREQT) => Bool;
AppendEntriesAlreadyDone(i, j, index, m) ==
    /\ \/ index <= commitIndex[i]
       \/ /\ index > commitIndex[i]
          /\ \/ m.mentries = << >>
             \/ /\ m.mentries /= << >>
                /\ m.mprevLogIndex + Len(m.mentries) <= Len(log[i])
                /\ HasNoConflict(i, index, m.mentries)          
    /\ IF index <= commitIndex[i] THEN 
            IF m.msubtype = "heartbeat" THEN CommitTo(i, m.mcommitIndex) ELSE UNCHANGED commitIndex
       ELSE 
            CommitTo(i, Min({m.mcommitIndex, m.mprevLogIndex+Len(m.mentries)}))
    /\ Reply([  mtype           |-> AppendEntriesResponse,
                msubtype        |-> m.msubtype,
                mterm           |-> currentTerm[i],
                msuccess        |-> TRUE,
                mmatchIndex     |-> IF m.msubtype = "heartbeat" \/ index > commitIndex[i] THEN m.mprevLogIndex+Len(m.mentries) ELSE commitIndex[i],
                msource         |-> i,
                mdest           |-> j],
                m)
    /\ UNCHANGED <<serverVars, log, configVars, durableState>>

\* @type: (Int, Int, AEREQT) => Bool;
ConflictAppendEntriesRequest(i, index, m) ==
    /\ m.mentries /= << >>
    /\ index > commitIndex[i]
    /\ ~HasNoConflict(i, index, m.mentries)
    /\ log' = [log EXCEPT ![i] = SubSeq(@, 1, Len(@) - 1)]
    /\ UNCHANGED <<messageVars, serverVars, commitIndex, durableState>>

\* @type: (Int, AEREQT) => Bool;
NoConflictAppendEntriesRequest(i, index, m) ==
    /\ m.mentries /= << >>
    /\ index > commitIndex[i]
    /\ HasNoConflict(i, index, m.mentries)
    /\ log' = [log EXCEPT ![i] = @ \o SubSeq(m.mentries, Len(@)-index+2, Len(m.mentries))]
    /\ UNCHANGED <<messageVars, serverVars, commitIndex, durableState>>

\* @type: (Int, Int, Bool, AEREQT) => Bool;
AcceptAppendEntriesRequest(i, j, logOk, m) ==
    \* accept request
    /\ m.mterm = currentTerm[i]
    /\ state[i] = Follower
    /\ logOk
    /\ LET index == m.mprevLogIndex + 1
       IN \/ AppendEntriesAlreadyDone(i, j, index, m)
          \/ ConflictAppendEntriesRequest(i, index, m)
          \/ NoConflictAppendEntriesRequest(i, index, m)

\* Server i receives an AppendEntries request from server j with
\* m.mterm <= currentTerm[i]. This just handles m.entries of length 0 or 1, but
\* implementations could safely accept more by treating them the same as
\* multiple independent requests of 1 entry.
\* @type: (Int, Int, AEREQT) => Bool;
HandleAppendEntriesRequest(i, j, m) ==
    LET logOk == \/ m.mprevLogIndex = 0
                 \/ /\ m.mprevLogIndex > 0
                    /\ m.mprevLogIndex <= Len(log[i])
                    /\ m.mprevLogTerm = log[i][m.mprevLogIndex].term
    IN 
       /\ m.mterm <= currentTerm[i]
       /\ \/ RejectAppendEntriesRequest(i, j, m, logOk)
          \/ ReturnToFollowerState(i, m)
          \/ AcceptAppendEntriesRequest(i, j, logOk, m)
       /\ UNCHANGED <<candidateVars, leaderVars, configVars, durableState>>

\* Server i receives an AppendEntries response from server j with
\* m.mterm = currentTerm[i].
\* @type: (Int, Int, AERESPT) => Bool;
HandleAppendEntriesResponse(i, j, m) ==
    /\ m.mterm = currentTerm[i]
    /\ \/ /\ m.msuccess \* successful
          /\ matchIndex' = [matchIndex EXCEPT ![i][j] = Max({@, m.mmatchIndex})]
          /\ UNCHANGED <<pendingConfChangeIndex>>
       \/ /\ \lnot m.msuccess \* not successful
          /\ UNCHANGED <<leaderVars>>
    /\ Discard(m)
    /\ UNCHANGED <<pendingMessages, serverVars, candidateVars, logVars, configVars, durableState>>

\* Any RPC with a newer term causes the recipient to advance its term first.
\* @type: (Int, Int, MSG) => Bool;
UpdateTerm(i, j, m) ==
    /\ m.mterm > currentTerm[i]
    /\ BecomeFollowerOfTerm(i, m.mterm)
       \* messages is unchanged so m can be processed further.
    /\ UNCHANGED <<messageVars, candidateVars, leaderVars, logVars, configVars, durableState>>

\* Responses with stale terms are ignored.
\* @type: (Int, Int, MSG) => Bool;
DropStaleResponse(i, j, m) ==
    /\ m.mterm < currentTerm[i]
    /\ Discard(m)
    /\ UNCHANGED <<pendingMessages, serverVars, candidateVars, leaderVars, logVars, configVars, durableState>>

\* Receive a message.
ReceiveDirect(m) ==
    LET i == m.mdest
        j == m.msource
    IN \* Any RPC with a newer term causes the recipient to advance
       \* its term first. Responses with stale terms are ignored.
    \/ UpdateTerm(i, j, m)
    \/  /\ m.mtype = RequestVoteRequest
        /\ HandleRequestVoteRequest(i, j, m)
    \/  /\ m.mtype = RequestVoteResponse
        /\  \/ DropStaleResponse(i, j, m)
            \/ HandleRequestVoteResponse(i, j, m)
    \/  /\ m.mtype = AppendEntriesRequest
        /\ HandleAppendEntriesRequest(i, j, m)
    \/  /\ m.mtype = AppendEntriesResponse
        /\ \/ DropStaleResponse(i, j, m)
           \/ HandleAppendEntriesResponse(i, j, m)

Receive(m) == ReceiveDirect(m)

NextRequestVoteRequest == \E m \in DOMAIN messages : m.mtype = RequestVoteRequest /\ Receive(m)
NextRequestVoteResponse == \E m \in DOMAIN messages : m.mtype = RequestVoteResponse /\ Receive(m)
NextAppendEntriesRequest == \E m \in DOMAIN messages : m.mtype = AppendEntriesRequest /\ Receive(m)
NextAppendEntriesResponse == \E m \in DOMAIN messages : m.mtype = AppendEntriesResponse /\ Receive(m)

\* End of message handlers.
----
\* Network state transitions

\* The network duplicates a message
\* @type: MSG => Bool;
DuplicateMessage(m) ==
    /\ m \in DOMAIN messages
    /\ messages' = WithMessage(m, messages)
    /\ UNCHANGED <<pendingMessages, serverVars, candidateVars, leaderVars, logVars, configVars, durableState>>

\* The network drops a message
\* @type: MSG => Bool;
DropMessage(m) ==
    \* Do not drop loopback messages
    \* /\ m.msource /= m.mdest
    /\ Discard(m)
    /\ UNCHANGED <<pendingMessages, serverVars, candidateVars, leaderVars, logVars, configVars, durableState>>

----

\* Defines how the variables may transition.
NextAsync == 
    \/ \E i,j \in Server : RequestVote(i, j)
    \/ \E i \in Server : BecomeLeader(i)
    \/ \E i \in Server: ClientRequest(i, 0)
    \/ \E i \in Server : AdvanceCommitIndex(i)
    \/ \E i,j \in Server : \E b,e \in matchIndex[i][j]+1..Len(log[i])+1 : AppendEntries(i, j, <<b,e>>)
    \/ \E i \in Server : AppendEntriesToSelf(i)
    \/ \E i,j \in Server : Heartbeat(i, j)
    \/ \E i,j \in Server : \E index \in 1..commitIndex[i] : SendSnapshot(i, j, index)
    \/ \E m \in DOMAIN messages : Receive(m)
    \/ \E i \in Server : Timeout(i)
    \/ \E i \in Server : Ready(i)
    \/ \E i \in Server : StepDownToFollower(i)
        
NextCrash == \E i \in Server : Restart(i)

NextAsyncCrash ==
    \/ NextAsync
    \/ NextCrash

NextUnreliable ==    
    \* Only duplicate once
    \/ \E m \in DOMAIN messages : 
        /\ messages[m] = 1
        /\ DuplicateMessage(m)
    \* Only drop if it makes a difference            
    \/ \E m \in DOMAIN messages : 
        /\ messages[m] = 1
        /\ DropMessage(m)

\* Most pessimistic network model
Next == \/ NextAsync
        \/ NextCrash
        \/ NextUnreliable

\* Membership changes
NextDynamic ==
    \/ Next
    \/ \E i, j \in Server : AddNewServer(i, j)
    \/ \E i, j \in Server : AddLearner(i, j)
    \/ \E i, j \in Server : DeleteServer(i, j)
    \/ \E i \in Server : ApplySimpleConfChange(i)

\* The specification must start with the initial state and transition according
\* to Next.
Spec == Init /\ [][Next]_vars

(***************************************************************************)
(* The main safety properties are below                                    *)
(***************************************************************************)
----

ASSUME DistinctRoles == /\ Leader /= Candidate
                        /\ Candidate /= Follower
                        /\ Follower /= Leader

ASSUME DistinctMessageTypes == /\ RequestVoteRequest /= AppendEntriesRequest
                               /\ RequestVoteRequest /= RequestVoteResponse
                               /\ RequestVoteRequest /= AppendEntriesResponse
                               /\ AppendEntriesRequest /= RequestVoteResponse
                               /\ AppendEntriesRequest /= AppendEntriesResponse
                               /\ RequestVoteResponse /= AppendEntriesResponse

----
\* Correctness invariants

\* The prefix of the log of server i that has been committed
Committed(i) == SubSeq(log[i],1,commitIndex[i])

\* The current term of any server is at least the term
\* of any message sent by that server
\* @type: MSG => Bool;
MessageTermsLtCurrentTerm(m) ==
    m.mterm <= currentTerm[m.msource]

\* Committed log entries should never conflict between servers
LogInv ==
    \A i, j \in Server :
        \/ IsPrefix(Committed(i),Committed(j)) 
        \/ IsPrefix(Committed(j),Committed(i))

\* Note that LogInv checks for safety violations across space
\* This is a key safety invariant and should always be checked
THEOREM Spec => []LogInv

\* There should not be more than one leader per term at the same time
\* Note that this does not rule out multiple leaders in the same term at different times
MoreThanOneLeaderInv ==
    \A i,j \in Server :
        (/\ currentTerm[i] = currentTerm[j]
         /\ state[i] = Leader
         /\ state[j] = Leader)
        => i = j

\* A leader always has the greatest index for its current term
ElectionSafetyInv ==
    \A i \in Server :
        state[i] = Leader =>
        \A j \in Server :
            MaxOrZero({n \in DOMAIN log[i] : log[i][n].term = currentTerm[i]}) >=
            MaxOrZero({n \in DOMAIN log[j] : log[j][n].term = currentTerm[i]})

\* Every (index, term) pair determines a log prefix
LogMatchingInv ==
    \A i, j \in Server :
        \A n \in (1..Len(log[i])) \cap (1..Len(log[j])) :
            log[i][n].term = log[j][n].term =>
            SubSeq(log[i],1,n) = SubSeq(log[j],1,n)

\* When two candidates competes in a campaign, if a follower voted to
\* a candidate that did not win in the end, the follower's votedFor will 
\* not reset nor change to the winner (the other candidate) because its 
\* term remains same. This will violate this invariant.
\*
\* This invariant can be false because a server's votedFor is not reset
\* for messages with same term. Refer to the case below.
\* 1. This is a 3 node cluster with nodes A, B, and C. Let's assume they are all followers with same term 1 and log at beginning.
\* 2. Now B and C starts compaign and both become candidates of term 2.
\* 3. B requests vote to A and A grant it. Now A is a term 2 follower whose votedFor is B.
\* 4. A's response to B is lost.
\* 5. C requests vote to B and B grant it. Now B is a term 2 follower whose votedFor is C. 
\* 6. C becomes leader of term 2.
\* 7. C replicates logs to A but not B. 
\* 8. A's votedFor is not changed because the incoming messages has same term (see UpdateTerm and ReturnToFollowerState)
\* 9. Now the commited log in A will exceed B's log. The invariant is violated.
\* VotesGrantedInv ==
\*     \A i, j \in Server :
\*         \* if i has voted for j
\*         votedFor[i] = j =>
\*             IsPrefix(Committed(i), log[j])

\* All committed entries are contained in the log
\* of at least one server in every quorum
QuorumLogInv ==
    \A i \in Server :
    \A S \in Quorum(GetConfig(i)) :
        \E j \in S :
            IsPrefix(Committed(i), log[j])

\* The "up-to-date" check performed by servers
\* before issuing a vote implies that i receives
\* a vote from j only if i has all of j's committed
\* entries
MoreUpToDateCorrectInv ==
    \A i, j \in Server :
       (\/ LastTerm(log[i]) > LastTerm(log[j])
        \/ /\ LastTerm(log[i]) = LastTerm(log[j])
           /\ Len(log[i]) >= Len(log[j])) =>
       IsPrefix(Committed(j), log[i])

\* If a log entry is committed in a given term, then that
\* entry will be present in the logs of the leaders
\* for all higher-numbered terms
\* See: https://github.com/uwplse/verdi-raft/blob/master/raft/LeaderCompletenessInterface.v
LeaderCompletenessInv == 
    \A i \in Server :
        LET committed == Committed(i) IN
        \A idx \in 1..Len(committed) :
            LET entry == log[i][idx] IN 
            \* if the entry is committed 
            \A l \in CurrentLeaders :
                \* all leaders with higher-number terms
                currentTerm[l] > entry.term =>
                \* have the entry at the same log position
                log[l][idx] = entry

\* Any entry committed by leader shall be persisted already
CommittedIsDurableInv ==
    \A i \in Server :
        state[i] = Leader => commitIndex[i] <= durableState[i].log

-----


===============================================================================



\* Changelog:
\* 
\* 2023-11-23:
\* - Replace configuration actions by those in etcd implementation.
\* - Refactor spec structure to decouple core spec and model checker spec for 
\*   better readness and future update
\* - Remove unused actions and properties, e.g. wrapper
\*  
\* 2021-04-??:
\* - Abandoned Apalache due to slowness and went back to TLC. There are remains
\*   of the Apalache-specific annotations and message wrapping/unwrapping, but
\*   those are not actually used. The annotations are no longer up-to-date. 
\*
\* 2021-04-09:
\* - Added type annotations for Apalache symbolic model checker. As part of
\*   this change, the message format was changed to a tagged union.
\* 
\* 2016-09-09:
\* - Daniel Ricketts added the major safety invariants and proved them in
\*   TLAPS.
\*
\* 2015-05-10:
\* - Add cluster membership changes as described in Section 4 of
\*     Diego Ongaro. Consensus: Bridging theory and practice.
\*     PhD thesis, Stanford University, 2014.
\*   This introduces: InitServer, ValueEntry, ConfigEntry, CatchupRequest,
\*     CatchupResponse, CheckOldConfig, GetMaxConfigIndex,
\*     GetConfig (parameterized), AddNewServer, DeleteServer,
\*     HandleCatchupRequest, HandleCatchupResponse,
\*     HandleCheckOldConfig 
\*
\* 
\* 2014-12-02:
\* - Fix AppendEntries to only send one entry at a time, as originally
\*   intended. Since SubSeq is inclusive, the upper bound of the range should
\*   have been nextIndex, not nextIndex + 1. Thanks to Igor Kovalenko for
\*   reporting the issue.
\* - Change matchIndex' to matchIndex (without the apostrophe) in
\*   AdvanceCommitIndex. This apostrophe was not intentional and perhaps
\*   confusing, though it makes no practical difference (matchIndex' equals
\*   matchIndex). Thanks to Hugues Evrard for reporting the issue.
\*
\* 2014-07-06:
\* - Version from PhD dissertation
__SPECULAR_FILE_END__
cat > 'skills/spec_generation/examples/hashicorp-raft-spec-generation.md' <<'__SPECULAR_FILE_END__'
# Example: hashicorp/raft Spec Generation

A complete worked example showing how the Modeling Brief drove spec design decisions.

## Input: Modeling Brief Summary

The Modeling Brief identified 5 Scenarios. The top 3 for TLA+ modeling:

| Scenario                            | Mechanism                                             | Priority |
| --------------------------------- | ----------------------------------------------------- | -------- |
| Leader Cannot Self-Detect Failure | Heartbeat runs independently, doesn't check resp.Term | HIGH     |
| Configuration Change Safety       | Inconsistent committed vs latest config usage         | HIGH     |
| Non-Atomic Persistence            | persistVote writes term and votedFor separately       | MEDIUM   |

## Spec Design Decisions

### Extension 1: Separate Heartbeat Path (Scenario 1)

**What the brief said**: Three code paths handle AppendEntries responses — `replicateTo()` (line 239), `pipelineDecode()` (line 548), and `heartbeat()` (line 423). Only heartbeat skips `resp.Term` check.

**Spec design**:

- Split `AppendEntriesRequest` send into `ReplicateEntries` and `SendHeartbeat`
- Split response handling into `HandleReplicateResponse` and `HandleHeartbeatResponse`
- `SendHeartbeat` has no `~diskBlocked[i]` guard (heartbeat works when disk is blocked)
- `HandleHeartbeatResponse` has no term check (models the bug)
- Use `msubtype` field ("heartbeat" vs "replicate") to distinguish

### Extension 2: Leader Lease (Scenario 1)

**What the brief said**: `checkLeaderLease()` uses `latestConfig` (not `committedConfig`) and counts `setLastContact()` calls toward quorum.

**Spec design**:

- `leaseContact` variable tracks which followers the leader believes it has contacted
- `HandleReplicateResponse` adds to `leaseContact` on success
- `HandleHeartbeatResponse` adds to `leaseContact` unconditionally (models the bug)
- `CheckLeaderLease` checks quorum using `latestConfig` (not `committedConfig`)

### Extension 3: Disk Blocking (Scenario 1)

**What the brief said**: Heartbeat's raison d'etre is to run when disk IO blocks replicate.

**Spec design**:

- `diskBlocked` boolean per server
- `ReplicateEntries` and `ClientRequest` require `~diskBlocked[i]`
- `SendHeartbeat` has NO disk guard (this is the key difference)
- `DiskBlock`/`DiskUnblock` toggle the flag

### Extension 4: Dual Configuration (Scenario 2)

**What the brief said**: Different code paths use different config versions:

- `quorumSize()`, `checkLeaderLease()`, `electSelf()` use `latestConfig`
- Leader step-down check uses `committedConfig`

**Spec design**:

- `committedConfig` and `latestConfig` per server
- `ProposeConfigChange` updates `latestConfig` only
- `AdvanceCommitIndex` updates `committedConfig` when config entry is committed
- `HandleAppendEntriesRequest` updates both from received log entries
- `BecomeLeader` quorum check uses `latestConfig` (matching code)
- `Crash` recomputes: `latestConfig` from full log, `committedConfig` from empty (conservative)

### Extension 5: Non-Atomic persistVote (Scenario 3)

**What the brief said**: `persistVote` (raft.go:1135-1141) writes term then votedFor. Crash between leaves term bumped but votedFor stale.

**Spec design**:

- `persistedTerm`, `persistedVotedFor` track on-disk state
- `pendingVote` holds the deferred vote response
- `HandleRequestVoteRequest` Case 3 (higher term + grant): persists term only, defers votedFor
- `CompletePersistVote`: persists votedFor and sends response
- `Crash`: recovers from `persistedTerm`/`persistedVotedFor`, NOT from `currentTerm`/`votedFor`
- Also included `HandleRequestVoteRequestAtomic` for trace validation (impl doesn't crash between persists during normal trace)

## Output Files

### base spec: `hashiraft.tla` (822 lines)

```
Variables (17):
  Standard:  currentTerm, votedFor, log, state, commitIndex,
             nextIndex, matchIndex, votesGranted, messages
  Ext 1+2:   leaseContact
  Ext 3:     diskBlocked
  Ext 4:     committedConfig, latestConfig
  Ext 5:     persistedTerm, persistedVotedFor, pendingVote

Actions (20):
  Election:  Timeout, HandleRequestVoteRequest, HandleRequestVoteRequestAtomic,
             HandleRequestVoteResponse, BecomeLeader, CompletePersistVote
  Replication: ClientRequest, ReplicateEntries, SendHeartbeat,
               HandleAppendEntriesRequest, HandleReplicateResponse,
               HandleHeartbeatResponse, AdvanceCommitIndex
  Config:    ProposeConfigChange
  Lease:     CheckLeaderLease
  Faults:    DiskBlock, DiskUnblock, Crash, LoseMessage, DropStaleMessage

Invariants (6):
  Standard:  ElectionSafety, LogMatching, LeaderCompleteness
  Bug detection: NoPhantomContact, LeaseImpliesLoyalty, ConfigSafety
```

### MC spec: `MChashiraft.tla` + `MChashiraft.cfg`

- 7 counter-bounded actions (timeout, request, crash, lose, heartbeat, diskBlock, configChange)
- 8 structural invariants
- 4 temporal properties
- Symmetry reduction over Server set
- Message buffer constraint

### Trace spec: `Tracehashiraft.tla` + `Tracehashiraft.cfg`

- 11 action wrappers
- 3 silent actions (SilentTimeout, SilentHandleReplicateResponse, FillLogGap)
- Bootstrap state: term=1, config log entry at index 1
- Uses HandleRequestVoteRequestAtomic (not the non-atomic variant)
- ValidatePostStateWeak for async events (heartbeat responses)

### Instrumentation: `instrumentation.patch`

- 14 trace event insertion points across `raft.go` and `replication.go`
- TraceLogger interface + TraceEvent/TraceState/TraceMsg structs in `trace_logger.go`
- `traceVotedFor` field for votedFor tracking

## Reference Files

- Base spec: `cometbft/base.tla`
- MC spec: `cometbft/MC.tla`
- Trace spec: `cometbft/Trace.tla`
- Instrumentation: `cometbft/instrumentation-spec.md`
- Modeling Brief: `skills/code_analysis/examples/hashicorp-raft-modeling-brief.md`
__SPECULAR_FILE_END__
cat > 'skills/spec_generation/guide.md' <<'__SPECULAR_FILE_END__'
# TLA+ Spec Generation

Model the requested system behavior and contracts, using the Modeling Brief and its Scenarios to guide verification. Baseline behavior and component interactions do not require a prior bug hypothesis. The spec logic within each action MUST faithfully follow the implementation's control flow, with every logic block annotated to its source code location.

## Input / Output

**Input**: `modeling-brief.md`, its companion `modeling-brief-*.md` documents, target-specific scope guidance when provided, and source code access

**Output** (written to files):

| Phase | Output | Description |
|-------|--------|-------------|
| 1 | `base.tla` + `base.cfg` | Base spec with all extensions |
| 2 | `MC.tla` + `MC.cfg` + `MC_hunt_*.cfg` | Model checking spec + hunting configs per Scenario |
| 2.5 | `brief-coverage.md` | **Mandatory** self-audit mapping scope, baseline behavior, Scenarios, and properties to spec/MC artifacts (see Phase 2.5 below) |
| 3 | `Trace.tla` + `Trace.cfg` | Trace validation spec |
| 4 | `instrumentation-spec.md` | Action-to-code mapping for harness generation |

This `brief-coverage.md` self-audit is part of spec generation. It is separate from the pipeline's harness-generation phase, which is also sometimes called Phase 2.5.

Subagents may be used for independent source analysis, module construction, or review; integrate their results into one consistent suite. Each phase writes output to files; if context is compressed mid-session, re-read your own output files to recover. There is no fixed spec size or number of modules; keep the entry-point files above and add supporting modules when useful.

---

## Step 0: Determine System Category

Before writing any spec files, read `modeling-brief.md` and determine whether the target is:

- **Category A (Distributed / Message-Passing)**
- **Category B (Concurrent / Lock-Free / Runtime)**

This should already be recorded in the brief. If it is missing, infer it from the source code and write the answer down before proceeding.

For **Category B** systems, do **not** force a message-passing template onto the code. The spec should usually center on:

- per-thread / per-task program counters
- cached snapshots vs current shared state
- linearization points
- memory-visibility bridges across variables
- retire / reclaim state
- ownership transfer and wakeup paths

---

## Phase 1: Base Spec

**Goal**: Write the TLA+ specification for the requested scope, including baseline behavior, component interactions, and Scenario-driven extensions.

1. **Read the modeling handoff and scope guidance** — read its companion `modeling-brief-*.md` documents too; identify baseline contracts, component interactions, and each Scenario's mechanism, suggested variables/actions, and priority
2. **Read source code as needed** — start with the cited functions, then follow callers, callees, shared state, configuration, and failure paths needed to establish in-scope behavior. Brief references are starting points, not a file allowlist
3. **Design variables** — standard protocol variables (Category A) or concurrency variables (Category B: thread-local snapshots, reclamation state, handoff flags, cached views) + state needed for the requested behavior, contracts, and Scenarios
4. **Write actions** — name after implementation functions, follow code's control flow faithfully, annotate every logic block with `file:line`
5. **Write invariants** — standard safety properties + extension invariants targeting Scenarios + structural invariants
6. **Write Init and Next**

**Read `references/base-spec-methodology.md`** for patterns, annotation style, and action design.

---

## Phase 2: MC Spec

**Goal**: Wrap the base spec with counter-bounded actions for exhaustive model checking.

Counter-bound fault-injection actions (timeout, crash, message loss, etc.). Do NOT bound deterministic/reactive actions. Add symmetry reduction, message buffer constraints, structural invariants, and temporal properties.

**Generate these configs**:
- **`MC.cfg`** — standard safety + structural invariants. Used during spec validation (convergence). Extension invariants (scenario-specific) should be listed but **commented out**.
- **`MC_hunt_<scenario>.cfg`** — configurations targeting Scenarios and relevant cross-component interactions. Bound unrelated actions only when the target behavior remains reachable. Enable the target properties together with the other safety and structural invariants; do not narrow a hunt cfg to the target invariant alone. Used during bug hunting after spec converges.
- **`MC_hunt_<scenario>_live.cfg`** — one per Liveness property in brief §5, checked against a `LiveSpec` with justified fairness. **Read `references/liveness-pattern.md`** before writing one.

**Read `references/mc-spec-pattern.md`** for the full template and hunting config pattern.

---

## Phase 2.5: Brief Coverage Self-Audit

**Goal**: Catch the easy-to-miss failure mode — invariants *defined* but never *enabled* in any hunt cfg, scenarios with no targeting hunt cfg, or findings no hunt cfg can reach.

This is a self-check, not a grading rubric. Glance over the requested scope and brief §2 / §5 / §6.1 while finalizing Phase 2, identify any obvious gaps, and either close them or note honestly why something is out of scope. The audit is scope-driven, not taxonomy-driven; omission from the brief does not remove a user-requested behavior from scope. Fill the audit by reading actual spec and cfg files, not from memory of what you intended.

When target-specific guidance is provided, preserve its intent while translating the Modeling Brief into the spec. Make it clear in `brief-coverage.md` how the user's priorities are represented or why another verification route is more appropriate, using whatever form and level of detail fit the target. Do not distort implementation evidence or modeling decisions merely to echo the guidance.

See `references/brief-coverage-checklist.md` for table sketches and a worked failure example.

---

## Phase 3: Trace Spec

**Goal**: Replay implementation traces against the base spec to verify consistency.

Key concepts: cursor variable `l` walks through trace events; action wrappers match events, call base actions, validate post-state, advance cursor; silent actions handle impl state changes without trace events (must be tightly constrained).

**ValidatePostState must be implemented, not a stub.** For each action wrapper, write field checks based on what `instrumentation-spec.md` defines as captured fields. The base spec tells you which variables each action modifies; the instrumentation spec tells you which fields will be in the trace. Match them. Do not leave `ValidatePostState == TRUE` — Phase 2.5 and Phase 3 will reject it.

**Trace file location**: Trace files (`.ndjson`) are stored in `traces/` (sibling to `spec/`). The `JsonFile` operator in `Trace.tla` must default to `../traces/<name>.ndjson`, with an `IOEnv.JSON` override for per-run selection:
```tla
JsonFile ==
    IF "JSON" \in DOMAIN IOEnv THEN IOEnv.JSON
    ELSE "../traces/trace.ndjson"
```

**Read `references/trace-spec-pattern.md`** for the full template and silent action patterns.

---

## Phase 4: Instrumentation Spec

**Goal**: Produce a mapping document (`instrumentation-spec.md`) describing how to instrument the source code to produce traces compatible with the trace spec.

For each spec action, specify: spec action name, code location (`file:line`), trigger point (before/after which operation), and event fields to capture.

**Read `references/instrumentation-spec-format.md`** for the full format.

---

## Critical Rules

1. **Every extension has a source-grounded purpose.** Trace it to the requested scope, a system contract, or a Scenario.
2. **Model the implementation, not the paper.** Deviations from the reference algorithm are where bugs live.
3. **Follow the code's control flow faithfully.** Do not simplify, reorder, or merge logic that the code keeps separate.
4. **Annotate every logic block with source lines.** Every condition, branch, and state update must cite `file:line`. Not optional.
5. **Write to files early and often.** Insurance against context loss.
6. **Split actions where code paths diverge.** Merging hides bugs.
7. **Name actions after implementation functions.** Enables cross-referencing with code.
8. **Silent actions must be tightly constrained.** Unconstrained silent actions cause state space explosion.
9. **MC spec bounds fault-injection, not normal operations.**
10. **For Category B, split operations at real semantic boundaries.** If code has separate read/confirm, reserve/publish, retire/reclaim, or signal/complete windows, do not collapse them into one action just because the public API looks atomic.
11. **`brief-coverage.md` is a mandatory phase output.** Every Safety invariant in brief §5 must end up enabled in ≥1 hunt cfg, every Liveness property in its own `_live` cfg, every brief §2 scenario must have a targeting hunt cfg (or an explicit, written-out merger), every §6.1 finding must have a hunt cfg whose fault setup makes it reachable. Use the checklist as a self-check before writing the final audit doc — see Phase 2.5 and `references/brief-coverage-checklist.md`.

---

## Reference Files

- **`references/base-spec-methodology.md`** — Variable design, action design, annotation style, invariants, helpers
- **`references/mc-spec-pattern.md`** — MC spec template with counter-bounded actions
- **`references/liveness-pattern.md`** — Fairness, bounds, and cfg shape for Liveness properties
- **`references/brief-coverage-checklist.md`** — Self-audit mapping brief §2/§5/§6.1 → spec/MC artifacts (Phase 2.5)
- **`references/trace-spec-pattern.md`** — Trace spec template with event matching and silent actions
- **`references/instrumentation-spec-format.md`** — Format for the action-to-code mapping document
- **`examples/hashicorp-raft-spec-generation.md`** — Complete worked example

## Related Skills

- **code_analysis** — Previous phase: produces the Modeling Brief
- **harness-generation** — Next phase (2.5): instruments the system and collects traces using `instrumentation-spec.md`
- **validation-workflow** — Phase 3: validates the spec using traces and model checking

## Additional References

For additional examples beyond the built-in ones, see the [Specular case-studies repository](https://github.com/specular-org/specula-case-studies) which contains 60+ completed case studies across distributed systems, consensus protocols, and concurrent data structures.
__SPECULAR_FILE_END__
cat > 'skills/spec_generation/references/base-spec-methodology.md' <<'__SPECULAR_FILE_END__'
# Base Spec Methodology

How to write a TLA+ base spec from a Modeling Brief.

> **On examples**: any examples below (Raft, hashicorp/raft, cometbft, etc.) are historical instances illustrating mechanics. They are not models to imitate. Adapt to your target system; for Category B targets the right shape is usually thread-local state + shared memory windows rather than messages and roles.

> **Category vocabulary** — fault-category vocabulary lives in `code_analysis/references/distributed-analysis.md`, `concurrent-analysis.md`, and (for BFT) `bft-analysis.md`. Use it as shorthand when it helps; do not treat any category list as a checklist that every target must cover.

## Principle: Scope-Driven, Code-Faithful

The spec's **scope** follows the requested behavior, system contracts, and Scenarios in the modeling handoff. Include the state and interactions needed for that scope even without a suspected defect. The **logic** within each action must faithfully follow the implementation's actual control flow. For the code paths we model, the spec must match the implementation's conditions, branches, and state updates precisely.

**Every logic block within an action must be annotated with source code line references.**

## Variable Design

Start from the system's actors, identities, state, and interfaces. Every extension variable must cite the scope requirement, contract, or Scenario motivating it and the code it models.

Group variables for UNCHANGED clauses (e.g., `serverVars`, `logVars`, `leaderVars`).

For **Category B** systems, common extension variables include:

- per-thread / per-task PC state
- cached snapshots of shared pointers / indices / counters
- reservation vs publication state
- retire / reclaim queues or epochs
- ownership-transfer flags
- helping / fallback / wakeup state

## Action Design

### Naming

Name actions after implementation functions (e.g., `HandleRequestVoteRequest`, not `HandleRV`).

### When to Split

Split a single implementation function into multiple spec actions when:
1. **Different code paths have different checks** — e.g., one response path checks `resp.Term` while another skips it
2. **Non-atomic operations have crash windows** — e.g., persistence writes term then votedFor separately
3. **Independent threads/goroutines have different properties** — e.g., heartbeat runs without disk access while replicate requires disk
4. **A lock-free operation has separate visibility stages** — e.g., read snapshot -> confirm -> dereference, reserve -> write -> publish, retire -> reclaim
5. **Ownership transfers across threads** — e.g., enqueue wakeup -> decrement counter -> complete, detach -> fulfill -> bottom-half finish

### Granularity for Concurrent Specs — *the headline fault category*

For concurrent / lock-free targets, action granularity is the most important faithfulness decision in the entire spec. Production concurrent bugs are overwhelmingly pure interleaving bugs — two correct-looking operations run in an order the author did not consider — and TLC is uniquely good at exposing them by exhaustively exploring all interleavings. A spec that collapses a multi-step protocol into one atomic action makes those bugs invisible, no matter how careful the rest of the spec is.

The adversary here is **already present** in TLA+'s default interleaving semantics. You do not add it with an `MCPreempt` action — you express it through how you split actions in the first place.

**Wrong (collapsed)** — `load → check → CAS` as one action:

```tla
PushNode(t, n) ==
    /\ shared.head /= NULL_PTR
    /\ shared' = [shared EXCEPT !.head =
                    IF @ = pcLocal[t].observed THEN n ELSE @]
```

Every interleaving where another thread mutates `shared.head` between the load and the CAS is hidden.

**Right (split)** — three actions, one per atomic step:

```tla
PushLoad(t) ==
    /\ pcLocal[t].step = "ready"
    /\ pcLocal' = [pcLocal EXCEPT ![t] = [step |-> "loaded",
                                          observed |-> shared.head]]
    /\ UNCHANGED shared

PushCheck(t) ==
    /\ pcLocal[t].step = "loaded"
    /\ ... \* validation logic
    /\ pcLocal' = [pcLocal EXCEPT ![t].step = "ready_to_cas"]

PushCAS(t) ==
    /\ pcLocal[t].step = "ready_to_cas"
    /\ shared.head = pcLocal[t].observed   \* CAS expected check
    /\ shared' = [shared EXCEPT !.head = pcLocal[t].newNode]
    /\ pcLocal' = [pcLocal EXCEPT ![t].step = "ready"]
```

Each action boundary is an interleaving point. TLC explores every order across these boundaries.

**Granularity audit** — when reviewing or generating a base spec, walk every action and ask:

| Question | If "yes" → split the action |
|---|---|
| Does it contain more than one atomic operation that another thread can observe between? | Yes |
| Does the implementation release a lock or yield within this action? | Yes |
| Does it span an `await` / `co_await` / `.await` point? | Yes |
| Does it perform `load → conditional → store` where the load result feeds the store? | Yes |
| Is it a single CAS, single atomic load, or single atomic store? | No (already correct) |
| Does the implementation hold a single lock across the whole action with no release? | No (atomic by construction) |

State-space cost is real, but control it through **counter bounds, hunting configs, and symmetry reduction in the MC layer** — not by collapsing actions in the base spec. Collapsing for state-space reasons is a faithfulness regression that silently kills bug-finding power and is much harder to detect than an explicit bound.

See `code_analysis/references/concurrent-analysis.md` § 5.1 for the bug-class reasoning that motivates this.

### Action Structure

Each action follows this pattern:
- Action-level comment cites the overall function (`file:line-range`)
- Every logic block inside (branches, LET bindings, conditions) cites specific source lines
- Each case in a disjunction has a descriptive comment

### Message Types

Use descriptive constants. Include a `msubtype` field when the same RPC type has different code paths (e.g., "heartbeat" vs "replicate" for AppendEntries).

## Invariant Design

Three categories:
1. **Standard protocol invariants** — fundamental safety properties
2. **Extension invariants** — target specific Scenarios (primary bug-detection tools)
3. **Structural invariants** — sanity checks that hold in all correct states

## Helpers

Common patterns: log entry records with type fields, message bags (Send/Discard/Reply using Bags module), configuration helpers for dual-config modeling.

## Fault Injection

This section defines the fault **actions** — state transitions the adversary can take. The MC spec wraps these with counter bounds (see `mc-spec-pattern.md`). The base spec describes what the adversary can do; the MC spec bounds how often.

**Derive fault-injection actions from the implementation and the failure assumptions of the requested scope and Scenarios.** System-specific fault actions take priority — disk IO blocking, non-atomic persist windows, mid-election config change, NIC packet reorder, signal-during-RMW, JIT barrier reordering, etc. A supported failure does not need a prior bug hypothesis to be represented. The fault-category vocabularies in `distributed-analysis.md`, `concurrent-analysis.md`, and `bft-analysis.md` are starting points for naming, not a constraint on design.

Preserve current fixes and guards. A fault action that removes them describes a modified implementation, so keep any historical regression or mutation experiment separate from the current reference model and its findings. See `mc-spec-pattern.md` § "Fault Category Wrappers — Guidance, Not Templates".

## Crash and Recovery

For non-atomic persistence: after crash, in-memory state reverts to persisted state (which may differ if a non-atomic persist was interrupted).

## Example

See `../examples/cometbft/base.tla` for a complete base spec with extensions, full source line annotations, and action splitting.
__SPECULAR_FILE_END__
cat > 'skills/spec_generation/references/brief-coverage-checklist.md' <<'__SPECULAR_FILE_END__'
# Brief Coverage Checklist

## What this is

A **gentle self-audit reminder** for the spec generation phase. Its only purpose is to help you notice if the spec you produced silently dropped something the requested scope or the modeling brief asked for — most commonly at the MC config level, where coverage tends to fall through the cracks.

This is **not** a grading rubric or a mandatory ritual. It is a hand-rail you can reach for when finishing up the spec. The rough workflow:

1. Before locking in the final hunt cfgs, glance over the requested scope and brief §2 / §5 / §6.1 and sketch where each entry shows up in the spec (mentally or in scratch is fine).
2. Notice any obvious gaps — invariants defined but not enabled in any cfg, Scenarios with no hunt cfg, §6.1 findings nothing targets.
3. Either close the gap, or note honestly why it's intentionally out of scope.

If something is genuinely not worth modeling, say so plainly. The point is to avoid the silent gap, not to inflate coverage.

## A real failure mode this catches

The kind of thing easy to miss: a spec defines all the Scenario invariants in `base.tla`, wires them through `MC.tla`, then comments them out of `MC.cfg` with a TODO ("re-enable in hunt cfgs") — and the TODO never gets done. The hunt cfgs run, but only check `MCTypeOK`. The spec spends hours of compute and could not have found any bug.

That's not lack of effort; it's just losing track of the last assembly step. Glancing at the cfg files with the brief open catches it.

## What the brief gives you

The requested scope and the modeling brief are the sources for what to cover. Do **not** consult fault-category vocabularies (in `code_analysis/references/`) when filling the audit — those exist as shorthand during brief writing, not as a required slate during spec generation. If neither raised it, you do not have to cover it.

Worth glancing at:

| Brief section | What it gives you | Where it should show up |
|---|---|---|
| Requested scope | in-scope components and their interactions, including baseline behavior with no Scenario | corresponding state and actions in the spec |
| §2 Scenarios | named Scenarios with mechanism + suggested invariants/actions | usually one `MC_hunt_<scenario>.cfg` per Scenario, or an explicit merger |
| §5 Proposed Invariants | named invariants with type + targets | each Safety invariant defined, wired, and enabled in ≥1 hunt cfg; each Liveness property defined and checked by its own `MC_hunt_<scenario>_live.cfg` |
| §6.1 Model-Checkable Findings | concrete mechanism questions with expected violated invariant | each finding has a hunt cfg whose fault setup makes the trigger reachable |

§6.2 Defect Ledger rows with verification `CR` are out of scope for this audit (Bug Confirmation takes them directly); rows with verification `MC` belong to the Scenario that models them.

## What to glance at

Three loose tables — these are useful as scratch, and you can promote them to `spec/brief-coverage.md` if you want a durable artifact. The audit document is supposed to be boring; "—" rows mean go fix the spec, not fill in apologetic prose.

**Scenarios (brief §2)** — for each named Scenario, which hunt cfg covers it? Mergers are fine if explicit.

**Invariants (brief §5)** — for each Safety invariant: defined where, wired in MC.tla, enabled in which hunt cfg(s)? **The "enabled in cfg" column is the one that breaks most often** — fill it by reading the actual cfg files, not from memory of what you intended to write. For each Liveness property: defined where, which `_live` cfg checks it, and which fairness assumptions that cfg's spec adds (see `liveness-pattern.md`).

**Findings (brief §6.1)** — for each finding: trigger mechanism, expected violated invariant, hunt cfg targeting it. A finding with no targeting cfg won't be hunted — if you genuinely can't reach the trigger, say so plainly.

## What this checklist does NOT require

- It does **not** require covering any fault-category vocabulary. The requested scope and the brief are the source.
- It does **not** require a minimum number of invariants, hunt cfgs, or findings. If the brief proposed three, three is the right answer.
- It does **not** require one hunt cfg per Scenario if mergers are honest and written down.
- It does **not** care about action granularity, instrumentation mapping, or trace spec — those have their own discussions elsewhere.

The one thing it tries to catch: the gap between *defining* coverage and *enabling* it.
__SPECULAR_FILE_END__
cat > 'skills/spec_generation/references/instrumentation-spec-format.md' <<'__SPECULAR_FILE_END__'
# Instrumentation Spec Format

The instrumentation spec captures the mapping between TLA+ spec actions and source code locations. It serves as a "context handoff" — the spec generation agent's knowledge distilled into a document that an instrumentation agent (or human) can use to generate the actual code patches.

> **Note**: Adapt to your target system. See `../examples/cometbft/instrumentation-spec.md` for a complete real-world example.

## Document Structure

The instrumentation spec has three sections:

### Section 1: Trace Event Schema

Define the common event envelope and fields:
- **Event envelope** — event name, node ID, state snapshot, message fields (if applicable)
- **State fields** — mapping from implementation getter/field to TLA+ variable (captured at every event)
- **Message fields** — mapping from implementation message fields to TLA+ message fields (event-specific)

### Section 2: Action-to-Code Mapping

One entry per spec action, each specifying:
1. **Spec action name** — what the trace spec expects
2. **Code location** — `file:line` where to insert instrumentation (list all locations if a spec action maps to multiple code paths)
3. **Trigger point** — "before X" or "after Y" (state snapshot timing matters for pre/post-action correctness)
4. **Trace event name** — the string used in trace JSON
5. **Fields** — which state/message fields to capture for this event
6. **Notes** — non-obvious details (e.g., self-vote handling, atomic vs non-atomic variant choice)

List separately the spec actions that have no code counterpart (the behavior of something outside the system, the passing of time, model-only bookkeeping) and the variables or fields that exist only in the model. Trace coverage leaves the former out of its count and the latter out of the post-state comparison; later phases correct both lists against the code.

### Section 3: Special Considerations

Document implementation-specific details that affect instrumentation:
- State that's hard to access for tracing (e.g., values in stable store that need shadow fields)
- Concurrent threads/goroutines whose events may interleave
- Bootstrap/initial state differences from the base spec
- Serialization quirks (e.g., zero-value field omission)

## Principles

1. **Instrumentation must match spec granularity.** Every spec action needs exactly one trace event type; every trace event type must correspond to exactly one spec action. Read the base spec and trace spec to ensure 1:1 correspondence — mismatched granularity causes trace validation failures.
2. **One entry per spec action.** List all code locations if a spec action maps to multiple places.
3. **Trigger point precision matters.** Pre-action vs post-action snapshot timing determines correctness.
4. **Document the non-obvious.** Edge cases in instrumentation cause most trace validation failures.
5. **Match field names between trace and spec.** This document is the single source of truth for the mapping.
__SPECULAR_FILE_END__
cat > 'skills/spec_generation/references/liveness-pattern.md' <<'__SPECULAR_FILE_END__'
# Liveness Pattern

How to check a Liveness property from modeling brief §5. Safety invariants remain the main target. Each liveness property gets its own hunt cfg, and all liveness cfgs together should take no more than about 30% of the bug-hunting time (see `validation-workflow/guide.md`).

## Choose a checkable property

Check a property whose progress follows from the system's own actions eventually running: a handler processing a delivered message, a worker draining its queue, a retry loop resending, a waiter being woken after a signal. Typical shapes:

```tla
RequestServed == \A r \in Request : Pending(r) ~> Done(r)
WaiterWoken   == \A t \in Thread : (Waiting(t) /\ Signaled) ~> Running(t)
```

Do not check properties that only hold with favorable timing or randomization, such as "eventually a leader is elected" when candidates can split the vote forever. The model allows those behaviors, so the property fails without telling you anything about the implementation.

## Add fairness: `LiveSpec`

Without fairness, liveness properties fail by stuttering. Decide the fairness when you write `LiveSpec`, before any liveness run, from what the implementation's scheduling guarantees.

The default is weak fairness per process or thread on all of its non-fault steps: a running node or thread keeps taking steps while it has one to take. Most implementations guarantee this through an event loop, a worker thread, or the OS scheduler; cite that code.

```tla
\* node.go:210 - a running node's event loop handles every queued message
\* and every fired timer
NodeStep(s) ==
    \/ MCHandleMessage(s)
    \/ MCHandleTimeout(s)
    \/ ...                       \* every non-fault action of s

Fairness == \A s \in Server : WF_mc_vars(NodeStep(s))

LiveSpec == MCSpec /\ Fairness
```

- Quantify over processes or threads. `WF_mc_vars(\E s \in Server : NodeStep(s))` only guarantees that some server takes a step; `\A s \in Server : WF_mc_vars(NodeStep(s))` guarantees it for each server.
- Fairness on a single action, and any `SF`, are stronger claims. Use them only when the code guarantees that specific action (for example, a dedicated timer that always fires, or a lock that hands off in FIFO order so a waiter is not starved), cite it, and keep them few.
- Never put fairness on fault actions.
- Fairness is a claim about the implementation that trace validation cannot check. Never add or strengthen fairness to make a property hold. After a liveness counterexample, change fairness only with a code citation showing that the implementation guarantees the action runs, and log the change as `[fix-fairness]` in `changelog.md`.

## Bounds: faults stop, progress does not

- Keep the counters on fault actions (crash, message loss, injected errors). Once they run out, faults stop, and the property asks whether the system makes progress after that.
- Bound the workload (client requests, operations per thread) as usual.
- Do not let actions the property depends on run out. If progress needs a timer, retry, or heartbeat that the MC spec bounds, remove its bound in the liveness model when the state space stays finite without it. Otherwise make the property conditional, for example `Pending(r) ~> (Done(r) \/ retries = MaxRetry)`, and note in the bug report that behaviors which use up the bound are not checked.
- Make the liveness model much smaller than the safety model. TLC explores far fewer states per minute when it checks a liveness property, and BFS has to finish within the run's time budget. Use the fewest processes, threads, and values the mechanism needs, keeping enough for any quorum or threshold it depends on; this is often one process fewer than in the safety cfgs. Shrink constants unrelated to the property first.

## The `_live` cfg

Name it `MC_hunt_<scenario>_live.cfg`, after the Scenario the property targets.

```
SPECIFICATION LiveSpec
CONSTANTS
    Server = {s1, s2}
    MaxCrashLimit = 1
    ...
INVARIANT TypeOK
PROPERTY RequestServed
```

- One `PROPERTY` per cfg. TLC does not report which temporal property failed.
- No `SYMMETRY`, `VIEW`, or `CONSTRAINT`. Each one can hide liveness violations or report ones that do not exist (see `tla-checking-workflow/references/tlc-gotchas.md`).
- Operator overrides (`<-`) work as in the other cfgs. Other invariants are optional; the safety cfgs already check them.

Run `_live` cfgs with BFS and with deadlock checking off; `tla-checking-workflow/guide.md` covers running them and reading their counterexamples.

## Check the result

- **Violation**: classify it with the "Liveness Counterexamples" section of `tla-checking-workflow/guide.md`. Before calling it Case C, raise by one the bound closest to where the behavior gets stuck (rounds, retries, workload) and rerun. A real progress failure stays; one caused by the bound disappears or moves to the new bound.
- **No violation**: this counts only if BFS finished and the property's premise is reachable. To check the premise, define an invariant saying it never holds and run the same cfg with that `INVARIANT` instead of the `PROPERTY`; TLC must report the invariant violated. If the premise is never true, the property holds vacuously and the run says nothing.

## Example

`../examples/cometbft/` checks Scenario 1 (CometBFT #5204) this way. `MC.tla` defines `Fairness`, `LiveSpecVE`, `DecisionSpreadsLive`, and the premise check `NoDecisionInv`; `MC_hunt_ve_live.cfg` checks the property with 2 servers, one of which starts with an invalid vote extension. TLC reports a violation: that server counts its own precommit and decides, while the other server drops it, never has +2/3 precommits of any kind, and so never schedules the precommit timeout. None of its actions is enabled and no bound is used up, and the violation stays with `MaxRound = 1`, so it is Case C. Without the invalid vote extension (`LiveSpec`, `MaxInvalidVELimit = 0`), BFS finishes without a violation and `NoDecisionInv` is violated, so that pass is not vacuous.
__SPECULAR_FILE_END__
cat > 'skills/spec_generation/references/mc-spec-pattern.md' <<'__SPECULAR_FILE_END__'
# MC Spec Pattern

Template and methodology for writing model checking specs that wrap the base spec with counter-bounded actions.

> **On examples**: any examples below are historical instances from specific case studies. They illustrate mechanics, not models to imitate. Your target's wrappers should come from your target's code, not from copying these.

> **Category vocabulary** — fault-category vocabulary is in `code_analysis/references/distributed-analysis.md`, `concurrent-analysis.md`, and `bft-analysis.md`. Use it as shorthand in the modeling brief; do not treat the category lists as a checklist that every target must cover.

## Purpose

The MC spec enables exhaustive state space exploration by bounding non-deterministic actions, adding symmetry reduction, and defining structural invariants and temporal properties.

## Structure

1. **EXTENDS base spec** + `INSTANCE base` for original operator access (needed because cfg overrides operators)
2. **Counter variables** — one counter per fault-injection action, stored in a single record
3. **Constrained wrappers** — guard + original action + counter increment
4. **Unconstrained actions** — deterministic/reactive actions pass through with `UNCHANGED faultVars`
5. **MCInit** — base Init + counter initialization
6. **MCNext** — all wrappers grouped (async per-server actions, crash actions, message actions)
7. **Symmetry and view** — `Permutations(Server)`, exclude counters from view
8. **State space pruning** — message buffer constraint
9. **Invariants and temporal properties**

## Which Actions to Bound

**Bound**: actions that *introduce* non-determinism (timeout, client request, crash, message loss, heartbeat, disk block, config change).

**Don't bound**: actions that *react* to existing state (message handlers, become leader, advance commit index, complete persist, drop stale message).

For **Category B** systems:

- **Bound** the injected bug mechanism: stale snapshot capture, skipped re-check, premature reclaim, wrong wakeup, weakened ordering bridge, buggy fallback path
- **Do not bound away** the normal reactive steps that make the bug reachable: publish, confirm, help-transfer, reclaim scan, wakeup completion
- Start small (e.g., 2-3 threads, small capacities / buffer sizes / key sets) and expand when the target interaction needs more actors or lifecycle stages; bound unrelated actions only where the target interleaving remains reachable

## Fault Category Wrappers — Guidance, Not Templates

Fault-category vocabulary (e.g., "crash / loss / timeout / cancellation / OOM / caller misuse") lives in `code_analysis/references/*-analysis.md`. Those names are available as shorthand for organising the modeling brief — use them when they help; ignore them when they don't fit.

**Wrapper design is case-specific.** Derive each adversary action from concrete code evidence in YOUR target — what is the actual mechanism, what state can the implementation reach, what observable effect does it produce? Do **not** copy wrapper names, counter shapes, or schematic templates verbatim from existing case studies; their design decisions reflect those targets' specific code, and mechanical reuse propagates problems. (Concrete example we've seen go wrong: a wrapper named `MCSkipReaderFence` in one of the older specs models removing an existing SeqCst fence — that's `git revert` in spec form, which produces no information beyond what the closed PR already records.)

A few mechanics that are usually universal:

- Each fault-injection action takes a per-action counter to bound its firing rate. Counter must be checked AND incremented on the same transition; otherwise the "bounded" fault fires forever.
- Reactive actions (message handlers, state advancement, completion of in-flight operations) should not be bounded — only the actions that *introduce* non-determinism are.
- The base spec's action granularity is decided in `base.tla`; the MC layer should not silently merge or split actions to manage state space.

Choose wrappers to explore the supported failure assumptions and contracts of the requested model as well as specific Scenario questions. Historical evidence may explain why a current guard or failure path belongs in that model; a prior bug hypothesis is not required. Preserve current fixes and distinguish baseline verification from claims of a new defect. See `bug-archaeology.md` § 1.4 and `modeling-brief-format.md` § 6.1 for classifying findings.

If a target has a domain-specific fault that isn't named in any taxonomy file, model it directly. The taxonomy is a vocabulary, not a definition of "fault model".

## Config Pattern

Use operator overrides (`<-`) to inject counter constraints:

```
Timeout       <- MCTimeout
Crash         <- MCCrash
ClientRequest <- MCClientRequest
...
```

## Tuning Constants

Choose finite bounds that admit the behavior being investigated. The values below are examples from small protocol models, not limits. Increase bounds when lifecycle length, topology, or reachability requires it. State space grows exponentially.

| Constant | Recommended | Notes |
|----------|-------------|-------|
| MaxTermLimit | 4 | Most bugs manifest within 3-4 terms |
| MaxTimeoutLimit | 5 | Multiple elections needed for some bugs |
| RequestLimit | 3 | Log entries for commit advancement |
| CrashLimit | 2 | Crash-recovery bugs need at least 1 |
| LoseLimit | 3 | Network partition simulation |
| HeartbeatLimit | 6 | Lease/contact bugs need multiple heartbeats |
| MaxMsgBufferLimit | 8-12 | Too low prunes valid states |

## Hunting Configs

Generate one `MC_hunt_<scenario>.cfg` per Scenario from the modeling brief. These are used **after spec convergence** to find real bugs.

**Naming**: `MC_hunt_<scenario>.cfg` (match the Scenario name/number from the brief).

**Pattern** — differ from `MC.cfg` in two ways:

1. **Focused bounds**: reduce unrelated action limits when justified, preserving the mechanism and its enabling interactions
2. **Invariants**: enable the Scenario properties together with the other safety, structural, and interaction invariants. Do not narrow a hunt cfg to the target invariant alone — the other properties catch bugs the Scenario did not anticipate. If an already-analyzed violation keeps stopping the run before the target behavior is explored, continue exploring: rerun with `-C` (TLC `-continue`), disable that one property, or filter the known counterexample (e.g., with a state constraint) in a follow-up run, and note what was turned off

**Liveness properties** from brief §5 get their own `MC_hunt_<scenario>_live.cfg`, one property per cfg, without `SYMMETRY`, `VIEW`, or `CONSTRAINT`. See `liveness-pattern.md`.

**MC.cfg invariant organization**: group invariants by category with comments, and **comment out** extension (scenario) invariants.

**Examples**:
- Standard MC.cfg: `../examples/braft/MC.cfg` (standard + structural invariants, bug-detection commented out)
- Hunting cfg (tight bounds): `../examples/braft/MC.cfg` (crash-recovery Scenario, minimal bounds)
- Hunting cfg (targeted invariant): `../examples/cometbft/MC.cfg` (VE liveness, zeroed irrelevant limits)
- Liveness cfg: `../examples/cometbft/MC_hunt_ve_live.cfg` (`LiveSpecVE`, one `PROPERTY`, 2 servers)

### Category B Hunting Pattern

For concurrent / lock-free systems, a good hunting config usually has:

1. **A defined mechanism or interaction** — e.g. stale head, premature reclaim, skipped re-check, or their composition across shared state
2. **Finite structure bounds** — start with small instances where sufficient, then expand to admit the required actors, identities, and lifecycle stages
3. **Real bad-state invariants** — no use-after-free, no double-consume, no lost element, no over-capacity, no parked-on-aborted
4. **Irrelevant actions near zero** — but keep the target mechanism and its enabling interleavings alive

Do **not** make BFS deeper by shrinking the target mechanism itself. Shrink unrelated actions first.

## Example

See `../examples/cometbft/MC.tla` and `../examples/cometbft/MC.cfg` for a complete MC spec with counter-bounded actions, structural invariants, and temporal properties.
__SPECULAR_FILE_END__
cat > 'skills/spec_generation/references/trace-spec-pattern.md' <<'__SPECULAR_FILE_END__'
# Trace Spec Pattern

Template and methodology for writing trace validation specs.

> **Note**: Examples reference Raft (hashicorp/raft) as an illustrative case study. Adapt event names, state fields, and action wrappers to your target system.

> **Important**: There are two trace spec patterns depending on system category. The category should already be recorded in `modeling-brief.md`; do not wait until harness generation to decide it.
> - **Category A (Distributed/Message-Passing)**: Single-file linear trace. Use the standard pattern below.
> - **Category B (Concurrent/Lock-Free)**: Per-thread timebox trace. Use the timebox pattern at the end of this document.

---

## Category A: Standard Trace Spec (Distributed Systems)

## Purpose

The trace spec drives TLC through a recorded execution trace from the real implementation, verifying that the base spec can reproduce every observed state transition.

**The trace spec validates ALL base spec logic.** Do not skip or weaken action logic based on its predicted bug-finding value. Every action wrapper should call the full base spec action and validate the complete post-state. Skipping checks defeats the purpose of trace validation — finding where the spec and implementation disagree.

## Structure

1. **Trace loading** — `ndJsonDeserialize` from JSON file, filter by tag
2. **Cursor variable** `l` — walks through trace events; `logline == TraceLog[l]`
3. **Role/type mapping** — implementation strings to spec constants
4. **Server extraction** — derive Server set from trace
5. **Event predicates** — `IsEvent(name)`, `IsNodeEvent(name, i)`, `IsMsgEvent(name, from, to)`
6. **Post-state validation** — verify spec state matches trace after each action
7. **Action wrappers** — match event → call base action → validate → `l' = l + 1`
8. **Silent actions** — fire base actions without consuming a trace event
9. **TraceNext** — all wrappers + silent actions
10. **TraceMatched** — temporal property checking entire trace was consumed

## Silent Actions

Silent actions handle impl state changes without trace events (e.g., leader noop append, concurrent timeouts). **Unconstrained silent actions cause state space explosion.** Always add preconditions:
- Check `l <= Len(TraceLog)`
- Match against the *next* trace event that would require this silent action
- Restrict to specific nodes/states

## Granularity Mismatch: One Trace Event, Multiple Spec Steps

Sometimes the base spec models an operation as N sequential steps (each with its own PC state), but the trace can only observe the operation's start/end — not the intermediate steps.

**Always instrument each step separately so the trace has N events.** This gives full precondition checking at every intermediate state. Do not skip steps or combine them — the intermediate states are where subtle bugs hide.

If instrumenting individual steps is truly impossible (e.g., the code path is in an opaque library with no hook points), two weaker alternatives exist, but exhaust all instrumentation options first:

- Use N-1 silent actions for intermediate steps, with only the boundary step consuming the trace event
- Combine into a composite action, but document why each skipped precondition is not valuable to check

## Post-State Validation (MANDATORY)

Every trace action wrapper must include post-state field checks. `ValidatePostState == TRUE` is not acceptable — it disables state validation entirely, reducing trace validation to just action sequence feasibility.

**Requirements**:
- Every action wrapper must validate the **key fields** that the action modifies. Key fields are the spec variables that change as a result of this action (e.g., `currentTerm`, `role`, `commitIndex` for a Raft vote handler).
- If the trace captures a field, validate it. Do not capture a field and then skip checking it.
- If ValidatePostState checks a field, the harness must capture it. Do not write a check for a field that the harness never emits — this creates a conditional that is always vacuously true and provides no real validation.
- If a field check causes validation failure, fix the root cause (spec bug, capture timing, mapping error). Do not remove the check to make validation pass, and do not remove the field from the harness to make the check vacuous.
- For Category B systems, do not skip capturing a field because it is "racy" or "concurrently modified." The timebox approach (ViablePIDs) handles concurrent state — TLC searches for the interleaving where the captured value is consistent.

**Strong validation**: check every field the action writes that the code can show — the default for most actions. Fields that exist only in the model are listed as unobservable in `instrumentation-spec.md` and left out.

**Weak validation**: check only a subset of fields — allowed only when the thread genuinely cannot access certain fields (e.g., braft replicator threads that lack access to commitIndex). Document the reason. Weak validation is a last resort, not a convenience.

## Bootstrap State

TraceInit must match the implementation's initial state, which may differ from the base spec's Init (e.g., initial term, bootstrap log entries).

## Trace.cfg Must Include TraceMatched

`Trace.cfg` must have `PROPERTIES TraceMatched` (uncommented). Without it, TLC reports "no errors" even when `l` never advances — trace validation becomes a false positive. Define `TraceMatched == <>(l > Len(TraceLog))` in `Trace.tla` and include `PROPERTIES TraceMatched` in `Trace.cfg`.

## Common Issues

| Issue | Solution |
|-------|----------|
| TraceMatched violated at line N | Event N cannot match any base spec action |
| Deadlock at line N | No enabled action for event N |
| TLC never finishes | Unconstrained silent action causing infinite branching |
| State mismatch after action | Post-state validation failed — spec and impl disagree |
| Message not found in bag | Already consumed by silent action or prior event |

## Example

See `../examples/cometbft/Trace.tla` for a complete trace spec with action wrappers, silent actions, bootstrap state, and strong/weak validation.

---

## Category B: Timebox Trace Spec (Concurrent/Lock-Free Systems)

For concurrent and lock-free data structures (DPDK ring, arc-swap, libomp, crossbeam-epoch) where operations are ns-level. Uses per-thread traces with `[start, end]` intervals instead of a single global trace sequence.

### Key Differences from Category A

| Aspect | Category A | Category B |
|--------|-----------|-----------|
| Trace variable | `l` (single cursor) | `pc` (per-thread cursor: `[Thread -> Nat]`) |
| Logline access | `TraceLog[l]` | `traces[tid][pc[tid]]` |
| Advance | `l' = l + 1` | `pc' = [pc EXCEPT ![tid] = pc[tid] + 1]` |
| Event ordering | Fixed (file order) | Partial order (TLC searches via `ViablePIDs`) |
| Completion check | `l > Len(TraceLog)` | `ThreadsWithEvents = {}` |
| Trace format | Single NDJSON file | Preprocessed JSON with per-thread arrays |

### Structure

1. **Trace loading** — `JsonDeserialize` from preprocessed JSON (per-thread arrays with compressed timestamps)
2. **Per-thread cursor** `pc` — `[Thread -> Nat]`, each thread's index into its trace
3. **ThreadsWithEvents** — threads that still have unconsumed events
4. **ViablePIDs** — partial order constraint: thread can step iff no other thread has a pending event that completed before this thread's next event started
5. **Event matching** — `MatchEvent(tid, logline)`: dispatch by event name, validate state, call base action
6. **Silent actions** — same as Category A, fire without advancing any `pc`
7. **TraceNext** — `\E tid \in ViablePIDs : MatchEvent(...)` + silent actions + stuttering
8. **TraceFullyConsumed** — temporal property `<>(ThreadsWithEvents = {})`

### ViablePIDs (Core Concept)

```tla
ViablePIDs ==
    { tid \in ThreadsWithEvents :
        ~ \E tid2 \in ThreadsWithEvents :
            /\ tid2 /= tid
            /\ traces[tid2][pc[tid2]].end < traces[tid][pc[tid]].start }
```

If thread A's pending event **ended before** thread B's next event **started**, then A must go first (B is not viable yet). If intervals overlap, both are viable — TLC explores both orderings.

### State Validation

State is still captured and validated (unlike pure OmniLink which drops state). State is captured **outside** the `[start, end]` interval to keep it tight. The captured state corresponds to the real execution ordering, so at least one TLC-explored interleaving will match.

State mismatches on non-real orderings cause those branches to die — this is pruning, not a problem.

### TraceNext Pattern

```tla
TraceNext ==
    \/ /\ ThreadsWithEvents /= {}
       /\ \E tid \in ViablePIDs :
            LET logline == traces[tid][pc[tid]] IN
            /\ MatchEvent(tid, logline)
            /\ pc' = [pc EXCEPT ![tid] = pc[tid] + 1]
    \/ /\ ThreadsWithEvents /= {}
       /\ SilentActions
       /\ UNCHANGED pc
    \/ /\ ThreadsWithEvents = {}
       /\ UNCHANGED <<vars, pc>>
```

### Do NOT Bypass Base Spec Actions

In Category B, TLC explores multiple interleavings. Some interleavings will cause a base spec action's precondition to fail (e.g., another thread modified shared state in this interleaving). This is **expected and correct** — those branches die, and TLC continues searching other interleavings.

**Always call the base spec action directly.** The real execution ordering is always among the viable orderings (because real execution times fall within the recorded intervals). In the real ordering, the spec state matches what the thread observed, so the base spec action will succeed. TLC is guaranteed to find this path.

Bypassing the base spec action (manually setting variables instead of calling the action) is **harmful**:
- It skips the base spec's precondition checks, weakening validation
- It allows dead branches to survive longer (dying at a later action instead of earlier), wasting TLC search time
- It risks accepting invalid traces that violate the spec

**Lesson from crossbeam-deque**: The initial implementation bypassed `StealBegin(tid)` with manual variable assignments. Review showed this was unnecessary — TLC's exhaustive search finds the correct interleaving where the base spec action succeeds. The bypass should be removed.

### Invariant Selection for Trace Validation

Not all MC invariants belong in Trace.cfg. Choose based on what trace validation can meaningfully check:

| Include in Trace.cfg | Reason |
|---|---|
| **Safety invariants** (ConsumedWasPushed, NoDoublePop, AgreementSafety) | Core correctness — should hold on every real execution |
| **Structural invariants** (DequeConsistency, CurrentBufferAlive, PushedDistinct) | Catches spec modeling errors early, before MC |

| Exclude from Trace.cfg | Reason |
|---|---|
| **Fault-injection invariants** (NoUseAfterFree with prematureReclaim) | Only meaningful when fault injection is active; traces run without faults |
| **Liveness/temporal properties** | Trace validation uses deadlock-based completion, not fairness |

**Rule of thumb**: If an invariant can be violated by a correct execution (e.g., requires fault injection to trigger), don't check it during trace validation. If it should hold on every real execution, check it.

### Search Space Control

Timebox traces create branching at every overlapping interval pair. Control via:
- **Tight intervals** (use `refine_op_start/end` around critical section)
- **Short traces** (50-300 events per trace, run many traces)
- **State validation** (prunes impossible orderings early)
- **Timestamp compression** (preprocessor maps raw rdtsc to dense integers)

### Example

See `harness-generation` skill's `references/concurrent-timebox-guide.md` for the full Trace.tla template, preprocessor script, and instrumentation patterns.

See `../examples/dpdk-ring/` for a complete Category B case study with ViablePIDs and validated traces.

### Related Work

- **OmniLink** (Hackett et al., 2026): Timebox + linearizability, no state capture
- **CONVEROS** (Tang et al., ATC'25): Missing event markers, alternative for OS kernel modules
__SPECULAR_FILE_END__
cat > 'skills/specular-lite/SKILL.md' <<'__SPECULAR_FILE_END__'
---
name: specular-lite
description: Find bugs in concurrent or distributed code using TLA+ modeling, model checking, and code-level reproduction. Use for a focused investigation with one coding agent, without trace validation or the full Specular pipeline.
---

# Specular Lite

Investigate the user's code, model its behavior, check properties, attempt code-level reproduction, and deliver an evidence-backed report. This is a long task conducted by the current agent.

## Start with the user

First ask which repository or code they want investigated and what problems they care about. Reflect any details already supplied in the question. Wait for their answer before investigating. A broad answer such as "concurrency bugs in this repository" is sufficient: scan the code, choose a coherent focus, explain the choice, and proceed without another approval round.

## Prepare

Resolve this skill's installed directory as `SKILL_DIR`; it is not the target repository. Run:

```bash
python3 "$SKILL_DIR/scripts/prepare.py"
```

The helper unpacks the bundled Specular references and output reader, reuses Java 21+ when available, and downloads missing tools into the user's cache. It prints JSON with the `guides` directory and tool paths. No Specular installation, agent adapter, MCP registration, Maven, or Python packages are needed. Python 3.10+ is the bootstrap prerequisite; if unavailable, help prepare it using the user's existing environment tooling. Explain a failed prerequisite concretely rather than presenting an unexecuted check as a result.

Create a fresh investigation directory under the target's `.specular-lite/`, keeping models, logs, reproduction tests, and `report.md` together. Record the source revision and local changes relevant to the investigation. Preserve the user's existing work; use a separate source copy/worktree for reproduction changes when necessary. Keep brief progress notes so the same agent can continue after context compaction.

## Rules for using the shared skills

Read the bundled guides as methodology, in the sequence below. `guides` is the directory returned by preparation; paths such as `code_analysis/guide.md` are relative to it. Relative links inside a guide resolve from that guide's directory. Read relevant supporting references as needed, not the entire bundle up front.

**These Lite rules govern the workflow when a shared guide describes the standard pipeline:**

- Use one agent throughout. Perform referenced subagent/Task work yourself, sequentially; do not launch other agents or Specular's pipeline/confirmation dispatchers. The only exception is [delegated reproduction](#delegated-reproduction), when the user names a reproduction command.
- Skip trace-validation instrumentation, execution-trace collection, harness generation, `Trace.tla`/`Trace.cfg`, and instrumentation specifications. Do not invoke `validation-workflow` or `tla-trace-workflow`. TLC counterexample traces remain essential evidence and are different from implementation traces.
- Use the scripts below and the host's file/shell tools instead of MCP tools, `specular` commands, background-run wrappers, or agent-specific launchers. VAV is optional if already available; do not install the full CFA/Maven stack as a prerequisite for Lite.
- Continue autonomously after the opening answer. Do not wait for the user between phases or stop at the first model counterexample. Investigate and reproduce candidates before completing the report.
- There is no default task deadline or fixed repair-round limit. The shared guides' fixed timeouts, giant simulation counts, and machine-sized resource examples are not Lite defaults. Choose finite model configurations and finite simulation campaigns appropriate to the question; record their bounds and coverage. Investigate hangs and resource failures without treating them as successful checks or confirmed bugs.
- Repair inaccurate models, fault assumptions, or properties in this same session, then recheck. Preserve valid requirements and source correspondence; never weaken a property merely to make TLC pass. No repair-request queue, CI baseline, persistent-finding registry, telemetry service, or external tracker is required. Use the local evidence and report to record dispositions.
- Do not repair the target implementation. Test fixtures and scheduling controls for reproduction must preserve the behavior under investigation. Keep unresolved candidates, including environmental limitations, clearly separate from reproduced bugs. Suggestions in a report are allowed; applying a fix requires the user's later request.

## Investigation

1. **Analyze the code.** Read `code_analysis/guide.md`, then the references relevant to the target's distributed/concurrent/BFT category. Follow the user's scope, inspect relevant history and known reports, and write `modeling-brief.md` with mechanisms, source locations, proposed properties, assumptions, and exclusions. Apply the guide's investigative methods to this scope; repository-wide issue quotas are not prerequisites.
2. **Build the model.** Read `spec_generation/guide.md`, especially `references/base-spec-methodology.md`, `mc-spec-pattern.md`, and `brief-coverage-checklist.md`. Produce the base and model-checking modules/configurations, with source correspondence and a coverage audit of the chosen brief. Skip its trace and instrumentation outputs. Include implementation guards and atomicity boundaries, not just the reference algorithm.
3. **Check and investigate counterexamples.** Read `tla-checking-workflow/guide.md`, especially its counterexample classifications, fidelity checklist, and TLC gotchas. Parse the model, check structural and substantive properties, then investigate the relevant fault/interleaving scenarios. Use actual tool results to distinguish property mismatch, model error, and a candidate implementation defect. A clean finite check only covers the recorded model/configuration; it does not certify the implementation.
4. **Attempt reproduction.** Read `bug-confirmation/guide.md` and its investigation/reproduction phases. Handle candidates sequentially, including code-review candidates without a model counterexample. Establish reachable preconditions and observable harm in the real implementation. Execute tests and retain commands and outputs. When reproduction exposes a model artifact, correct the model and return to checking directly. A failure to reproduce alone does not establish that a candidate is false. If the user named a reproduction command, follow [delegated reproduction](#delegated-reproduction) instead.
5. **Report.** Use `bug-classification/guide.md` for impact/severity reasoning, writing the final result directly to `report.md`; its pipeline-specific intermediate report formats are not required. Finish when the selected scope has been investigated, relevant checks have completed or have an explained blocker, and every candidate has an evidence-backed disposition. An external blocker may leave an explicitly incomplete result; do not manufacture successful completion.

## Delegated reproduction

Use this only when the user's request names a command that starts a reproduction agent. It replaces your own work in step 4; the rest of the investigation stays yours.

- Hand every candidate that reaches step 4 to a fresh child started with that command, one candidate at a time. Observe each child until it exits before starting the next.
- For each candidate, create `delegated/<candidate-id>/` in the investigation directory and write `handoff.md` there. Run the command from that directory with `handoff.md` on standard input, never as a command-line argument. Save its output to `child.log` and record its exit status.
- Make `handoff.md` self-contained. It states:
  - the candidate: description, source location, and origin (the TLC log and counterexample for a model counterexample, or the code-review evidence);
  - the target source path and revision; any reproduction change goes into a separate copy or worktree under the candidate directory;
  - the paths to `bug-confirmation/guide.md` and `read_tlc.py`; the child follows the guide's investigation and reproduction phases for this one candidate;
  - the rules: launch no other agents, do not repair the target implementation, run every test and build under an outer timeout, and keep tests, commands, and outputs in the candidate directory. The guide's pipeline parts (repair-request ids and queue, persistent records, `confirmed-bugs.md`, background-run wrappers) do not apply;
  - the required output: `verdict.md` in the candidate directory, starting with a `Status:` line holding one of the guide's statuses (`REPRODUCED`, `MASKED`, `ENV_LIMITED`, `PENDING REPAIR`, `DROPPED`, `FALSE POSITIVE`, `NEEDS MORE INFO`), followed by the guide's per-finding fields. A `PENDING REPAIR` verdict cites the model, fault-model, or property artifact and the correction it needs.
- The child's status is the candidate's final verdict. Do not rerun, re-argue, or reclassify it. Report `REPRODUCED` under reproduced bugs; `MASKED`, `ENV_LIMITED`, and `NEEDS MORE INFO` under unconfirmed findings; `DROPPED` and `FALSE POSITIVE` under other dispositions.
- On `PENDING REPAIR`, record the candidate as a corrected model/property artifact, apply the cited correction, and recheck. Any counterexample the recheck still produces is a new candidate for a new child.
- If a child exits without a valid `verdict.md`, record the candidate as unresolved with the exit status and log. After an evident transient failure, such as a network or quota error, you may start a new child for it. Never substitute your own verdict.
- The report states that reproduction was delegated, names the command, and links each candidate's `handoff.md`, `verdict.md`, and `child.log`.

## Tool calls

See [scripts.md](references/scripts.md) for optional arguments. Run these from the directory containing the model. Use a fresh log name for each invocation. Use `read_tlc.py` when the log contains a counterexample; for other outcomes, inspect the log and execution receipt directly:

```bash
python3 "$SKILL_DIR/scripts/tlc.py" parse base.tla --log output/parse.log
python3 "$SKILL_DIR/scripts/tlc.py" check MC.tla --config MC.cfg --log output/check.log
python3 "$SKILL_DIR/scripts/read_tlc.py" output/check.log --summary --json
python3 "$SKILL_DIR/scripts/read_tlc.py" output/check.log --state last
python3 "$SKILL_DIR/scripts/read_tlc.py" output/check.log --diff -2 -1
```

The runner has no default timeout. If the host returns a running command/session handle, keep observing that same process until it exits; a host wait interval is not a reason to relaunch TLC. Read the saved log for progress. Observe reproduction/build processes as well, and retain their actual exit status. The `.run.json` sidecar records execution, not a verification verdict. Inspect TLC's diagnostic output; absence of a parsed counterexample does not imply success.

## Deliver the report

Include the investigated source/revision and scope; model assumptions and checked configurations; completed checks and their coverage/limits; and paths to models, logs, and executed reproduction tests. Explicitly state that trace validation was not performed.

Separate:

- **Reproduced bugs:** source, location, trigger, observable consequence, actual reproduction command/result, novelty evidence where available, and severity supported by the demonstrated impact.
- **Unconfirmed findings:** model/source evidence, attempted reproduction, what remains unknown or blocked, and useful next steps. Preserve distinctions such as environment-limited, masked, and needs-more-information; do not count them as reproduced bugs.
- **Other dispositions:** known duplicates, ruled-out candidates, and corrected model/property artifacts, with reasons. Do not silently lose candidates.

If no bug is reproduced, say so without claiming the code is correct. Link the report and important artifacts in the final response. End by asking whether the user wants help fixing any reported issue, and wait for their answer before making repairs.
__SPECULAR_FILE_END__
cat > 'skills/specular-lite/references/scripts.md' <<'__SPECULAR_FILE_END__'
# Lite scripts

These helpers use Python 3.10+ and its standard library. Run them by their absolute installed paths; no working copy of Specular is needed.

## Preparation

`python3 scripts/prepare.py` prints JSON containing `java`, `jars`, `guides`, and `shared`. It reuses a working Java 21+ from `JAVA_HOME` or `PATH`, or prepares a pinned Temurin JRE in the user cache. The CommunityModules JAR is pinned and checksum-verified. The TLA+ tools JAR is downloaded once and then reused; delete the cached `tla2tools-1.8.0.jar` to update TLC. Downloads need network access only on first use. The downloaded JRE supports Linux (glibc), macOS, and Windows on x64/arm64; an existing compatible Java also works on other platforms.

`SPECULAR_LITE_CACHE` overrides the cache directory. `SPECULAR_LITE_JAVA` selects an existing Java executable. Neither helper edits shell profiles, agent settings, or the system Java installation. Preparation never starts a model check.

## Parsing and checking

```bash
python3 scripts/tlc.py parse base.tla --log output/parse.log
python3 scripts/tlc.py check MC.tla --config MC.cfg --log output/check.log
python3 scripts/tlc.py check MC.tla --config MC.cfg --log output/simulation.log -- -simulate num=10000 -depth 100
```

`--heap` defaults to `1g`; `--workers` defaults to `1`. Adjust these to the available machine. Arguments after `--` go directly to TLC (or SANY in parse mode). There is no automatic wall-clock deadline. Choose finite model bounds or finite simulation campaigns, and record them with the result.

The model's parent directory is the process working directory. Relative config paths resolve there; relative log paths resolve from the caller's working directory. Existing logs, receipts, and counterexample dumps are not overwritten. All process output goes to the log; its neighboring `.run.json` records the command, start/end times, and exit code. Model checks also save JSON counterexamples to `.trace.json` beside the log when a violation occurs; do not pass another `-dumptrace` option. The runner returns the underlying process exit status. An invariant violation is normally a nonzero exit and requires inspecting the log, not retrying blindly. Interrupting the runner terminates its child and records interruption.

## Reading results

`read_tlc.py` exposes the standard Specular TLC Output Reader CLI, with no MCP dependency:

```bash
python3 scripts/read_tlc.py output/check.log --summary --json
python3 scripts/read_tlc.py output/check.log --states 1:5
python3 scripts/read_tlc.py output/check.log --state last --var currentTerm.s1
python3 scripts/read_tlc.py output/check.log --diff -2 -1
python3 scripts/read_tlc.py output/check.log --track currentTerm
```

Supply a log containing a text counterexample or a `CounterExample written:` reference to a JSON dump. Logs without a counterexample are not accepted by this reader. This helper only unpacks local shared resources; it does not download Java or JARs. Consult the original log and process result for syntax errors, evaluation errors, interrupted exploration, and completion status.
__SPECULAR_FILE_END__
cat > 'skills/specular-lite/scripts/prepare.py' <<'__SPECULAR_FILE_END__'
#!/usr/bin/env python3
"""Prepare Specular Lite's local resources and user-local TLA+ runtime."""

from __future__ import annotations

import hashlib
import json
import os
import platform
import re
import shutil
import subprocess
import sys
import tarfile
import tempfile
import urllib.request
import zipfile
from collections.abc import Callable
from pathlib import Path, PurePosixPath

SKILL = Path(__file__).resolve().parents[1]
JAVA_RELEASE = "21.0.12.1_1"
JAVA_BASE = "https://github.com/adoptium/temurin21-binaries/releases/download/jdk-21.0.12.1%2B1"
JAVA_HASHES = {
    ("linux", "x64"): "2413149700df0f7d440500a84a8f764c535f21e5a5e87d38328b64eec2c5b500",
    ("linux", "aarch64"): "14be1f35ebdbd1f6e8d57eb911a3ffb74d6d9aa255abc5daf2b1302002cf2cf2",
    ("mac", "x64"): "6717ec641fd9ce0bb209ca083ee23b42202ac68cb6fcc5753496e0e4a0f41989",
    ("mac", "aarch64"): "dec50fc6f9fcd4fe3ae8cabf5a5fa68f6afc48841f7698e468e9aa5d54beed84",
    ("windows", "x64"): "d35f31e712f0fcf6ac5a093edc90204fbff22f720ba3950bd09d331d5e621636",
    ("windows", "aarch64"): "e82cc17e0bf89a25b0b0ed106d072f2ea420587d0a6870534b71b1dce3ae28c3",
}
# Upstream rebuilds this release asset in place, so it cannot be pinned. It is
# downloaded once and the cached copy is reused; delete the cached jar to update TLC.
TLA2TOOLS = ("tla2tools-1.8.0.jar", "https://github.com/tlaplus/tlaplus/releases/download/v1.8.0/tla2tools.jar")
JARS = (
    (
        "CommunityModules-202505152026.jar",
        "https://github.com/tlaplus/CommunityModules/releases/download/202505152026/CommunityModules-deps.jar",
        "044e8ecdfbca92d51d7eb4469422c2a7da1fe25dc8ad39c4a90e6622d6da4d99",
    ),
)


def cache_dir() -> Path:
    override = os.environ.get("SPECULAR_LITE_CACHE")
    if override:
        return Path(override).expanduser().resolve()
    base = Path(os.environ.get("XDG_CACHE_HOME", str(Path.home() / ".cache")))
    return (base / "specular-lite").expanduser().resolve()


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def fetch(url: str, destination: Path, accept: Callable[[Path], bool], rejection: str) -> Path:
    """Download url and install it at destination only if accept() approves it."""
    destination.parent.mkdir(parents=True, exist_ok=True)
    print(f"Preparing {destination.name}...", file=sys.stderr, flush=True)
    request = urllib.request.Request(url, headers={"User-Agent": "Specular-Lite"})
    with tempfile.NamedTemporaryFile(dir=destination.parent, delete=False) as stream:
        temporary = Path(stream.name)
        try:
            with urllib.request.urlopen(request, timeout=60) as response:
                shutil.copyfileobj(response, stream)
        except BaseException:
            stream.close()
            temporary.unlink(missing_ok=True)
            raise
    try:
        if not accept(temporary):
            raise RuntimeError(rejection)
        temporary.replace(destination)
    finally:
        temporary.unlink(missing_ok=True)
    return destination


def download(url: str, destination: Path, expected_hash: str) -> Path:
    if destination.is_file() and sha256(destination) == expected_hash:
        return destination
    return fetch(
        url,
        destination,
        lambda path: sha256(path) == expected_hash,
        f"Checksum mismatch for {destination.name}; download was not installed",
    )


def is_tla2tools(path: Path) -> bool:
    try:
        with zipfile.ZipFile(path) as jar:
            jar.getinfo("tlc2/TLC.class")
    except (OSError, KeyError, zipfile.BadZipFile):
        return False
    return True


def ensure_tla2tools() -> Path:
    name, url = TLA2TOOLS
    destination = cache_dir() / name
    if is_tla2tools(destination):
        return destination
    return fetch(url, destination, is_tla2tools, f"{name} download is not a TLA+ tools jar; it was not installed")


def archive_path(root: Path, name: str) -> Path:
    relative = PurePosixPath(name)
    if relative.is_absolute() or ".." in relative.parts or "\\" in name or ":" in name:
        raise ValueError(f"Unsafe archive path: {name}")
    target = root.joinpath(*relative.parts)
    if not target.resolve().is_relative_to(root.resolve()):
        raise ValueError(f"Archive path escapes destination: {name}")
    return target


def extract_archive(archive: Path, destination: Path) -> None:
    """Extract regular files and safe JRE links, including on Python 3.10."""
    if zipfile.is_zipfile(archive):
        with zipfile.ZipFile(archive) as bundle:
            for member in bundle.infolist():
                target = archive_path(destination, member.filename)
                if member.is_dir():
                    target.mkdir(parents=True, exist_ok=True)
                else:
                    target.parent.mkdir(parents=True, exist_ok=True)
                    with bundle.open(member) as source, target.open("xb") as output:
                        shutil.copyfileobj(source, output)
        return
    with tarfile.open(archive) as bundle:
        links = []
        for member in bundle:
            target = archive_path(destination, member.name)
            if member.isdir():
                target.mkdir(parents=True, exist_ok=True)
            elif member.isfile():
                target.parent.mkdir(parents=True, exist_ok=True)
                source = bundle.extractfile(member)
                if source is None:
                    raise ValueError(f"Missing archive content: {member.name}")
                with source, target.open("xb") as output:
                    shutil.copyfileobj(source, output)
                target.chmod(member.mode & 0o777)
            elif member.issym():
                links.append((target, member.linkname))
            else:
                raise ValueError(f"Unsupported archive member: {member.name}")
        # Defer links so file writes never traverse an archive-created symlink.
        for target, link in links:
            if Path(link).is_absolute() or not (target.parent / link).resolve().is_relative_to(destination.resolve()):
                raise ValueError(f"Unsafe archive link: {link}")
            target.parent.mkdir(parents=True, exist_ok=True)
            target.symlink_to(link)


def unpack(archive: Path, destination: Path) -> Path:
    if (destination / ".complete").is_file():
        return destination
    destination.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=destination.parent) as temporary:
        staged = Path(temporary) / "content"
        staged.mkdir()
        extract_archive(archive, staged)
        (staged / ".complete").write_text("ready\n")
        try:
            staged.rename(destination)
        except OSError:
            # Concurrent first use may have installed the same immutable bundle.
            if not (destination / ".complete").is_file():
                raise
    return destination


def ensure_shared() -> Path:
    archive = SKILL / "assets/shared.zip"
    if not archive.is_file():
        raise RuntimeError("Missing assets/shared.zip; install the complete specular-lite skill directory")
    return unpack(archive, cache_dir() / f"shared-{sha256(archive)}")


def java_works(executable: str) -> bool:
    try:
        result = subprocess.run([executable, "-version"], capture_output=True, text=True, timeout=15)
    except (OSError, subprocess.TimeoutExpired):
        return False
    version = re.search(r'version\s+"(\d+)', result.stdout + result.stderr)
    return result.returncode == 0 and version is not None and int(version.group(1)) >= 21


def ensure_java() -> str:
    override = os.environ.get("SPECULAR_LITE_JAVA")
    if override:
        resolved = shutil.which(override)
        if resolved is not None:
            resolved = str(Path(resolved).resolve())
        if resolved is None or not java_works(resolved):
            raise RuntimeError(f"SPECULAR_LITE_JAVA is not a working Java 21+: {override}")
        return resolved
    candidates = []
    executable = "java.exe" if os.name == "nt" else "java"
    if os.environ.get("JAVA_HOME"):
        candidates.append(str(Path(os.environ["JAVA_HOME"]) / "bin" / executable))
    system_java = shutil.which("java")
    if system_java:
        candidates.append(system_java)
    for candidate in candidates:
        if java_works(candidate):
            return str(Path(candidate).resolve())
    system = {"Linux": "linux", "Darwin": "mac", "Windows": "windows"}.get(platform.system())
    machine = platform.machine().lower()
    architecture = {"x86_64": "x64", "amd64": "x64", "aarch64": "aarch64", "arm64": "aarch64"}.get(machine)
    checksum = JAVA_HASHES.get((system, architecture))
    if checksum is None:
        raise RuntimeError("No bundled JRE for this platform; prepare Java 21+ and set SPECULAR_LITE_JAVA")
    suffix = "zip" if system == "windows" else "tar.gz"
    filename = f"OpenJDK21U-jre_{architecture}_{system}_hotspot_{JAVA_RELEASE}.{suffix}"
    archive = download(f"{JAVA_BASE}/{filename}", cache_dir() / "downloads" / filename, checksum)
    root = unpack(archive, cache_dir() / f"java-{JAVA_RELEASE}-{system}-{architecture}")
    for candidate in root.rglob(executable):
        if candidate.parent.name == "bin" and java_works(str(candidate)):
            return str(candidate)
    raise RuntimeError(f"Downloaded Java could not run on this system; inspect {root}")


def prepare() -> dict[str, object]:
    shared = ensure_shared()
    java = ensure_java()
    jars = [str(ensure_tla2tools())]
    jars += [str(download(url, cache_dir() / name, checksum)) for name, url, checksum in JARS]
    return {"java": java, "jars": jars, "shared": str(shared), "guides": str(shared / "skills")}


if __name__ == "__main__":
    try:
        print(json.dumps(prepare(), indent=2))
    except (OSError, RuntimeError, ValueError, tarfile.TarError, zipfile.BadZipFile) as error:
        print(f"Specular Lite preparation failed: {error}", file=sys.stderr)
        raise SystemExit(1) from error
__SPECULAR_FILE_END__
cat > 'skills/specular-lite/scripts/read_tlc.py' <<'__SPECULAR_FILE_END__'
#!/usr/bin/env python3
"""Use Specular's unchanged output reader without installing an MCP server."""

import sys

from prepare import ensure_shared

if __name__ == "__main__":
    sys.path.insert(0, str(ensure_shared()))
    from reader.cli import main

    main()
__SPECULAR_FILE_END__
cat > 'skills/specular-lite/scripts/tlc.py' <<'__SPECULAR_FILE_END__'
#!/usr/bin/env python3
"""Run SANY or TLC, preserving output and exit status without a task deadline."""

from __future__ import annotations

import argparse
import json
import os
import signal
import subprocess
import sys
from datetime import datetime, timezone
from pathlib import Path

from prepare import prepare


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mode", choices=("parse", "check"))
    parser.add_argument("spec", type=Path)
    parser.add_argument("--config", type=Path)
    parser.add_argument("--log", type=Path, required=True)
    parser.add_argument("--heap", default="1g")
    parser.add_argument("--workers", type=int, default=1)
    # Keep flags for the underlying tool separate from the small runner interface.
    arguments = sys.argv[1:]
    separator = arguments.index("--") if "--" in arguments else len(arguments)
    args = parser.parse_args(arguments[:separator])
    extra = arguments[separator + 1 :]
    spec = args.spec.resolve()
    if not spec.is_file():
        parser.error(f"Model not found: {spec}")
    if args.workers < 1:
        parser.error("--workers must be positive")
    if args.config and not (spec.parent / args.config).is_file():
        parser.error(f"Config not found: {spec.parent / args.config}")
    log = args.log.resolve()
    receipt = log.with_name(log.name + ".run.json")
    trace = log.with_name(log.name + ".trace.json")
    if log.exists() or receipt.exists() or trace.exists():
        parser.error(f"Use a fresh log path; preserving existing artifacts: {log}")
    if any(argument.lower() == "-dumptrace" for argument in extra):
        parser.error("The runner already saves JSON counterexamples beside the log; omit -dumptrace")
    environment = prepare()
    command = [str(environment["java"]), f"-Xmx{args.heap}", "-cp", os.pathsep.join(environment["jars"])]
    command += ["tla2sany.SANY"] if args.mode == "parse" else ["tlc2.TLC", "-workers", str(args.workers)]
    if args.mode == "check":
        command += ["-dumptrace", "json", str(trace)]
    if args.config and args.mode == "check":
        command += ["-config", str(args.config)]
    command += [*extra, spec.name]
    record = {"command": command, "cwd": str(spec.parent), "started_at": datetime.now(timezone.utc).isoformat()}
    log.parent.mkdir(parents=True, exist_ok=True)
    interrupted_signal = signal.SIGINT

    def interrupt(signum: int, _frame: object) -> None:
        nonlocal interrupted_signal
        interrupted_signal = signum
        raise KeyboardInterrupt

    previous_term = signal.signal(signal.SIGTERM, interrupt)
    with log.open("x") as output:
        with receipt.open("x") as metadata:
            json.dump(record, metadata, indent=2)
        print(json.dumps({"log": str(log), "receipt": str(receipt)}), flush=True)
        process = None
        try:
            process = subprocess.Popen(command, cwd=spec.parent, stdout=output, stderr=subprocess.STDOUT)
            record["pid"] = process.pid
            receipt.write_text(json.dumps(record, indent=2) + "\n")
            code = process.wait()
        except KeyboardInterrupt:
            if process is not None:
                if process.poll() is None:
                    process.terminate()
                try:
                    process.wait(timeout=10)
                except subprocess.TimeoutExpired:
                    process.kill()
                    process.wait()
            record["interrupted"] = True
            code = 128 + interrupted_signal
        except OSError as error:
            record["error"] = str(error)
            code = 1
        record.update(exit_code=code, finished_at=datetime.now(timezone.utc).isoformat())
        receipt.write_text(json.dumps(record, indent=2) + "\n")
    signal.signal(signal.SIGTERM, previous_term)
    print(json.dumps({"exit_code": code, "log": str(log), "receipt": str(receipt)}), flush=True)
    return code if code >= 0 else 128 - code


if __name__ == "__main__":
    raise SystemExit(main())
__SPECULAR_FILE_END__
cat > 'skills/tla-checking-workflow/SKILL.md' <<'__SPECULAR_FILE_END__'
---
name: tla-checking-workflow
description: "TLA+ Model Checking workflow. Use when: (1) running TLC model checking or simulation on a TLA+ spec, (2) analyzing counterexamples from invariant violations, (3) determining whether a violation is an invariant mismatch, a spec issue, or a real bug in the system implementation."
---

Read `guide.md` for the full workflow methodology.
__SPECULAR_FILE_END__
cat > 'skills/tla-checking-workflow/guide.md' <<'__SPECULAR_FILE_END__'
# TLA+ Model Checking Workflow

Run TLC model checking, monitor execution, analyze counterexamples, and determine whether violations stem from invariant mismatches, spec modeling issues, or real system bugs.

When a candidate defect appears, follow [Persistent Findings](../bug-confirmation/references/persistent-findings.md) for a lightweight history match before deeper analysis or reproduction.

## Input / Output

**Input**: Model checking spec (`MC.tla` + `MC.cfg`), system implementation source code (ground truth), run command

**Output**: Verified spec (no violations) or classified counterexamples

**By default, execute autonomously.** Only pause for user confirmation if the prompt explicitly requests human-in-the-loop.

---

## Core Concepts (MUST REMEMBER)

### Implementation is Ground Truth

The system implementation is the single source of truth for determining:
- Whether a behavior is **possible** in the real system
- Whether the spec **correctly models** the implementation
- Whether an invariant violation represents a **real bug**

You MUST cross-reference counterexamples against implementation code before making any judgment.

### Three Counterexample Classifications

Every counterexample falls into exactly one category:

| Case | Meaning | Who is Wrong | Action |
|------|---------|-------------|--------|
| **Case A** | Invariant Mismatch | Invariant | Revise the invariant to match the implementation-backed safety property |
| **Case B** | Spec Modeling Issue | Spec | Fix the spec to match implementation |
| **Case C** | Real Bug | Implementation | STOP — report to user immediately |

### Autonomous by Default

Apply fixes directly without waiting for user confirmation. If the prompt explicitly requests human-in-the-loop, pause before each modification for approval.

---

## Phase 1: Start Model Checking

**Goal**: Launch TLC and confirm it is running correctly.

**Steps**:

1. Navigate to the working directory specified by the user
2. Execute the run command provided by the user. Typical form:
   ```bash
   /path/to/start_background.sh -s MCSpec.tla -c MCSpec.cfg [options]
   ```
3. Verify the process started by checking the log file (typically `nohup.out`). **Save all TLC output files to `spec/output/`** — rename from `nohup.out` to a descriptive name (e.g., `output/MC_run1.out`, `output/MC_ve_bfs.out`).
4. Confirm TLC is initializing (look for spec parsing, constant initialization, state space exploration starting)

### Runtime Parameters

These parameters apply to **all** model checking runs — convergence and bug hunting alike. The run duration is the primary constraint; do not constrain state space size.

| Parameter | Rule | Notes |
|-----------|------|-------|
| **Timeout** | **30 minutes** per run (`-t 30`) | The single hard constraint. If TLC hasn't found a violation in 30 min, the run ends. A safety run that reaches the timeout without a violation is a completed, budget-limited check: record its coverage (distinct states, depth, queue) and proceed; do not describe it as exhaustive. |
| **Workers** | Prefer `-w auto` for one TLC; use an explicit count when running several TLCs concurrently | `auto` uses every CPU visible to that JVM. It does not coordinate with other TLC processes. |
| **Heap memory** | Choose together with off-heap (e.g., `-m 50G`) | The wrapper accounts for the declared heap and off-heap as one request. |
| **Off-heap memory** | Give `OffHeapDiskFPSet` the larger share when useful (e.g., `-M 200G`) | The sum of `-m + -M` must fit the remaining Specular-run budget. |
| **Simulation depth** | Enough transitions to reach and exercise the target interactions | Values such as `-p 50` or `-p 100` suit some small protocols; longer lifecycles may require substantially greater depth. |
| **Simulation traces** | As many as possible (`-n 999999999`) | Let the timeout be the stopping condition, not trace count. |
| **State space size** | **Do not constrain.** | Let TLC explore as much as possible within the 30-min window. |

**Liveness cfgs** (`MC_hunt_<scenario>_live.cfg`) run in BFS mode only; simulation does not report most liveness violations. Keep deadlock checking off (the `run_model_check.sh` default, so do not pass `-D`; plain TLC needs `-deadlock`), so that states where the bounded model stops are checked as stuttering instead of ending the run. If BFS does not finish within the timeout, TLC has not completed the liveness check: treat "no violation" as inconclusive for that bound, not as a pass.

**Common run script options**:
| Flag | Purpose | Example |
|------|---------|---------|
| `-s` | Spec file | `-s MCetcdraft.tla` |
| `-c` | Config file | `-c MCetcdraft.cfg` |
| `-S` | Simulation mode | `-S` |
| `-n` | Number of simulation traces | `-n 999999999` |
| `-p` | Simulation depth | `-p 100` |
| `-m` | Heap memory | `-m 50G` |
| `-M` | Off-heap memory | `-M 200G` |
| `-w` | Worker threads | `-w auto` |
| `-t` | Timeout (minutes) | `-t 30` |
| `-j` | JSON trace dump file | `-j counterexample.json` |
| `-D` | Enable deadlock checking | `-D` |
| `-C` | Continue after errors | `-C` |

---

## Phase 2: Monitor Running Status

**Goal**: Track progress and detect violations early.

**Method**: Periodically (every 30-60 seconds) read the tail of the log file.

**What to look for**:
- **Progress**: Number of states generated/explored, queue depth
- **Violations**: Lines containing `Error:`, `Invariant`, `violated`, `Counterexample`
- **Completion**: `Model checking completed` or similar
- **Resource issues**: `OutOfMemoryError`, `GC overhead`, timeout messages

**When a violation is found**: Proceed to Phase 3.

**When model checking completes with no violations**: Report success to user. No further action needed.

### How to wait — Batch Mode Constraints (CRITICAL)

This pipeline runs `claude --print` (non-interactive batch mode). The harness exits the moment you `end_turn`; any timer, wakeup, or cron registration made before that is silently discarded along with it. The phase will appear to succeed (exit 0) but the work after `end_turn` simply never happens.

- ❌ **Do NOT use `ScheduleWakeup`, `CronCreate`,** or any tool whose semantics is "schedule me to be re-invoked after delay X." These rely on the harness staying alive across turns; in batch mode it does not.
- ❌ **Do NOT end your turn** while a background TLC / build / test is still running and unobserved.
- ✅ **Block in the same turn**: foreground `Bash` with `wait $PID`, `timeout 30m ...`, or — for any backgrounded long-running job launched via `scripts/infra/start_background.sh` — use the **`wait_for_pid.sh` helper**, which blocks on the PID itself (immune to SIGTERM-on-budget):
  ```bash
  scripts/infra/start_background.sh -s MC.tla -c MC.cfg -o out.log -t 30 ...
  # start_background.sh prints the exact wait command, including --pid-file path. Use it.
  scripts/infra/wait_for_pid.sh --pid-file out.log.pid --timeout 40m --log out.log
  ```
- ✅ **MCP tools are blocking and safe**: `get_tlc_summary`, `run_trace_validation`, etc. return when the work is done — use these in preference to manual polling whenever applicable.

**Wrap any potentially-deadlocking command in `timeout`.** Concurrent test suites, build steps that take locks, network calls, anything that might hang under bug conditions — give it an outer `timeout N` so the agent isn't held hostage by a deadlock in the system under test:

```bash
timeout 10m cargo test --test foo            # not just `cargo test --test foo`
timeout 5m  make build                       # not just `make build`
timeout 30m java tlc2.TLC ...                # TLC has its own -t flag too; outer timeout is belt-and-suspenders
```

Pick `N` from the expected runtime and available budget, allowing enough time for large builds or long tests. Investigate an unexpected timeout before retrying: distinguish slow progress, resource exhaustion, and a possible deadlock. A timeout alone does not establish a bug.

**Block on the PID, not on a log marker.** A subprocess killed by SIGTERM (e.g. TLC hitting its own `-t` budget) exits without writing any natural-termination marker, so any wait that watches for a log token can spin forever on a static file. The `wait_for_pid.sh` helper blocks via `tail --pid` and unblocks on any exit (natural, SIGTERM, SIGKILL, OOM):

```bash
scripts/infra/wait_for_pid.sh --pid-file out.log.pid --timeout 40m --log out.log
#   --timeout is the outer cap; recommend inner TLC -t + 5–10m grace.
#   default is 1h if omitted; pass `--timeout none` to wait indefinitely.
```

If you absolutely must write your own loop (e.g. no PID available), wrap the whole thing in `timeout` so it self-terminates even when the marker never appears.

Only `end_turn` after the current piece of work is fully observed and recorded.

---

## Phase 3: Counterexample Analysis (Core Task)

**Goal**: Analyze counterexample traces, classify each violation, and propose fixes.

### Step 1: Read the Counterexample

Use the MCP tools to understand the violation:

1. **`get_tlc_summary`** — Get an overview: which invariant was violated, trace length, action sequence, statistics
2. **`get_tlc_state`** — Inspect specific states. Start with the last state (where the violation occurs), then work backwards
3. **`compare_tlc_states`** — Compare consecutive states to understand what changed, or track a variable across the entire trace

Typical analysis sequence:
```
get_tlc_summary          → understand what was violated and the overall trace shape
get_tlc_state (last)     → see the violating state
compare_tlc_states       → diff last two states to see what transition triggered the violation
get_tlc_state (range)    → read the full trace for context
```

### Step 2: Understand the Violated Property

Read the invariant definition in the spec. Understand exactly what condition was violated and why the final state fails to satisfy it.

### Step 3: Cross-Reference with Implementation (CRITICAL)

This is the most important step. Read the relevant implementation source code to determine:
- Can this sequence of events actually happen in the real system?
- Does the spec correctly model the implementation's behavior?
- Is the invariant capturing a genuine safety requirement?

Code is not the only evidence for these questions: the project's comments, tests, documentation, and issue history, and the fault model and assumptions in the modeling brief (§ 3.3–3.4), also say what the system promises and which failures it is expected to survive.

If the counterexample's preconditions look implausible in the real system (e.g., the violation requires a state combination you suspect the implementation prevents), run the procedure in `references/spec-fidelity-checklist.md` before classifying. The most common false positive is a Case C that's actually a Case B — the spec under-models a guard the implementation has.

### Step 4: Classify the Counterexample

#### Case A: Invariant Mismatch

**Signs**:
- The behavior in the counterexample is reasonable and expected in the real system
- The implementation intentionally allows this state
- The invariant encodes a requirement the implementation does not promise — often it is too restrictive, incomplete, or stated at the wrong level

**Action**:
1. Explain to the user why the behavior is reasonable (cite implementation code)
2. Identify the exact false requirement in the old invariant and separate it from the constraints the implementation still guarantees
3. Revise the invariant to express the implementation-backed safety property, preserving every still-valid constraint; weakening may be a consequence, but it is not the objective
4. Make the smallest evidence-backed revision and restart model checking. Treat every further counterexample as fresh evidence: return to Step 1 and classify it independently before making another change
5. Confirm that the revised invariant remains a falsifiable oracle in the affected cfgs: identify modeled behavior that could make its predicate false when the prohibited behavior occurs. Do not accept `TRUE`, a type predicate already implied by `TypeOK`, an antecedent that is unreachable or always false in every affected cfg, an oracle flag that no modeled transition ever assigns its violating value, or a feature/config guard that disables the check in every affected cfg. If another enabled invariant fully subsumes it, record that fact and do not count it as independent coverage. If the implementation genuinely promises no safety property in this area, remove the invariant from the affected cfg wiring instead of counting it as coverage; when the current workflow uses `brief-coverage.md` and per-cfg `bug-report.md` entries, mark the property not applicable there

#### Case B: Spec Modeling Issue

**Signs**:
- The counterexample shows behavior that cannot happen in the real system
- The spec allows state transitions that the implementation prevents
- There is a gap between the spec's model and the implementation

**Action**:
1. Identify the problematic Action or state transition in the spec
2. Show the corresponding implementation code as evidence
3. Propose a spec modification that correctly models the implementation
4. Apply the modification
5. Restart model checking

#### Case C: Real Bug Found

**Signs**:
- The counterexample shows a realistically possible execution sequence
- The spec accurately reflects the implementation
- The invariant correctly captures a safety requirement
- Yet the system can reach a state that violates the invariant

**Action** (depends on context):

*During spec validation (convergence):*
1. Describe the execution path in detail, state by state
2. Show confirming implementation code that proves this path is possible
3. Analyze impact and severity
4. Record as `[bug]` in `changelog.md`, save TLC output to `spec/output/`
5. **Continue convergence** — do not stop the validation loop

*During bug hunting (post-convergence):*
1. Describe the execution path in detail, state by state
2. Show confirming implementation code that proves this path is possible
3. Analyze impact and severity
4. Record in `spec/bug-report.md` with full details (counterexample summary, root cause, affected code)

**Case C is the most valuable outcome** — prioritize its discovery.

### Liveness Counterexamples

A counterexample from a `_live` cfg is a lasso: a prefix followed by a part that repeats forever. `get_tlc_summary` reports `violation_type: temporal_property` without a name (the violated property is the cfg's single `PROPERTY`) and a `lasso`: `stuttering` means the behavior stays in state `loop_start` forever; `back_to_state` means states `loop_start` to the last state repeat forever.

Inspect the repeating part: which actions are enabled there, and which of them have fairness in `LiveSpec`. Then classify:

- **Case B** — the behavior stops or loops only because of the model: an action the implementation would take is disabled because its counter ran out, or the loop needs a fault to fire forever. Fix the bounds as described in `spec_generation/references/liveness-pattern.md`. If the behavior needs an action without fairness to be skipped forever, it is Case B only when you can cite code guaranteeing that the action runs; then add that fairness and log it as `[fix-fairness]` in `changelog.md`. A counterexample alone is never a reason to add fairness: if the code does not guarantee the action, consider Case C. If a fair action looks enabled throughout the repeating part yet is never taken, check that the fairness is stated on the action `MCNext` actually takes (the MC wrapper, not the base action) and that the cfg has no `SYMMETRY` or `VIEW`.
- **Case A** — the implementation does not promise this progress under these faults (for example, it documents that recovery needs an operator). Revise or remove the property and cite the evidence.
- **Case C** — every fairness assumption cites code, the repeating part only uses behaviors the implementation allows, and the implementation promises the progress. Describe the prefix that reaches the repeating part, what repeats, which progress never happens, and why the fair actions do not lead to it. Before reporting it, rerun with the bound closest to the stuck state raised by one (see "Check the result" in `spec_generation/references/liveness-pattern.md`).

### Advanced Analysis with Trace Replay

When the standard tools don't provide enough detail, use `run_trace_replay` to re-execute the trace with custom ALIAS operators:

1. Define an ALIAS operator in the spec to expose computed expressions:
   ```tla
   DebugAlias == [
     currentTerm |-> currentTerm,
     state |-> state,
     quorum |-> {Q \in SUBSET Server : IsQuorum(Q)}
   ]
   ```
2. Add `ALIAS DebugAlias` to the config file
3. Run `run_trace_replay` to generate a JSON trace with the extra information
4. Analyze the replayed trace with `get_tlc_summary` / `get_tlc_state` / `compare_tlc_states`

---

## Critical Rules

1. **Implementation is ground truth.** Never judge a counterexample without reading the relevant implementation code.
2. **Classify before fixing.** Determine Case A / B / C before proposing any change.
3. **Autonomous by default.** Apply fixes directly unless the prompt requests human-in-the-loop.
4. **Prioritize Case C.** Real bug discovery is the most valuable outcome of model checking.
5. **Document everything.** Record every counterexample analysis and modification.
6. **Use tools systematically.** Start with `get_tlc_summary` for overview, then drill into states. Don't guess from raw log text when structured tools are available.
7. **Restart after fixes.** After modifying spec or invariants, restart model checking from Phase 1 to verify the fix and continue checking.
8. **Never use `ScheduleWakeup` / `CronCreate` to wait.** This pipeline runs `claude --print` — any cross-turn timer is silently dropped. Block within the turn (`Bash` with `wait` / `timeout`) or use blocking MCP tools. See Phase 2 "Batch Mode Constraints."
9. **Wrap any potentially-deadlocking command in `timeout N`.** Concurrent tests, build steps, TLC runs, network calls — anything that might hang under bug conditions. A deadlock in the system under test must not silently consume the entire run. **For any backgrounded long-running job, use `scripts/infra/wait_for_pid.sh`** (blocks on PID, immune to SIGTERM-without-marker). See Phase 2 "Batch Mode Constraints."

---

## When TLC behaves unexpectedly

If TLC reports "no errors" when you expected a violation, hangs, errors out on cfg parsing, or otherwise behaves counterintuitively, scan `references/tlc-gotchas.md` before debugging the spec. Most non-obvious failures (unfaithful temporal properties, silent action explosion, `-deadlock` flag inversion, action substitution arity, string comparison) are listed there.

## Available Tools

| Tool | Purpose | When to Use |
|------|---------|-------------|
| `get_tlc_summary` | Overview of TLC results: violation, trace length, actions | First step after finding a violation |
| `get_tlc_state` | Inspect specific states by index, range, or nested path | Drill into the counterexample trace |
| `compare_tlc_states` | Diff two states or track a variable across the trace | Understand what changed between states |
| `run_trace_replay` | Re-execute trace with ALIAS for extra computed values | When standard tools don't provide enough detail |
| `run_vav_analysis` | Variable Assignment Validation on spec | Check that all actions assign all variables in every branch |

## Reference: Tool Usage Patterns

### get_tlc_summary
```json
{"file_path": "nohup.out"}
```
Returns: `violation_name`, `trace_length`, `actions`, `action_frequency`, `statistics`, `variables`

### get_tlc_state
```json
{"file_path": "nohup.out", "index": -1}
{"file_path": "nohup.out", "indices": "-3:"}
{"file_path": "nohup.out", "index": "last", "path": "currentTerm.s1"}
{"file_path": "nohup.out", "index": 5, "variables": ["currentTerm", "state"]}
```

### compare_tlc_states
```json
{"file_path": "nohup.out", "index1": -2, "index2": -1}
{"file_path": "nohup.out", "track_variable": "currentTerm"}
{"file_path": "nohup.out", "track_variable": "state", "track_path": "s1"}
```

### run_trace_replay
```json
{
  "spec_file": "MCetcdraft.tla",
  "trace_file": "counterexample.json",
  "work_dir": "/path/to/spec",
  "config_file": "MCetcdraft.cfg",
  "trace_format": "json"
}
```

---

## Related Skills

- **tla-trace-workflow** — Validates implementation traces against TLA+ specs (complementary to model checking)
- **spec-generation** — Produces the TLA+ specs that this workflow checks
- **code-analysis** — Analyzes system implementation to produce modeling briefs

## Additional References

For additional examples beyond the built-in ones, see the [Specular case-studies repository](https://github.com/specular-org/specula-case-studies) which contains 60+ completed case studies across distributed systems, consensus protocols, and concurrent data structures.
__SPECULAR_FILE_END__
cat > 'skills/tla-checking-workflow/references/spec-fidelity-checklist.md' <<'__SPECULAR_FILE_END__'
# Spec Fidelity Checklist

Use this checklist before classifying a counterexample as Case C (real bug). The most common false-positive shape in formal verification is a counterexample whose preconditions look implausible in the real system — usually because the spec under-models a guard or suppression mechanism the implementation has.

## When to use

Run this checklist when, after reading the counterexample, you find yourself thinking *"this couldn't actually happen because…"*. That instinct is a flag: either the spec is missing a mechanism, or the bug is so subtle the implementation seems immune to it. The checklist helps you tell which.

## Procedure

### Step 1. Extract the preconditions

Read the counterexample and write down the set of conditions the violating state requires. Be specific — "node A had property X *while* receiving message Y from B" is a precondition; "node A misbehaved" is not.

### Step 2. For each precondition, ask "what stops this in the real system?"

For every precondition, search the implementation for any guard, gate, check, or reactive update that prevents that condition. Look for:

| Mechanism category | What it looks like in code |
|---|---|
| **Reactive suppression** | Receiving X resets/clears state Y (e.g., a message resets a timer, a successful response clears a flag) |
| **Conditional acceptance** | An incoming message is only acted on if a field passes a check (term, view, sequence number, signature) |
| **Mutual exclusion / leases** | State X locks out action Y for a duration or until a condition holds |
| **Reentrancy / in-progress guards** | Action only fires if a "not currently doing this" flag holds |
| **Authentication / quorum proofs** | Message only acted on if signed / certified / quorum-attested |
| **Rate limits / counters / budgets** | Action only fires within a finite budget that the system tracks |

The implementation's choice to put a guard somewhere is itself information. If the developers wrote `if !x { return }` at the top of a function, they believed `x` could happen — and the spec should let it happen too, while modeling the guard.

### Step 3. Compare to the spec

For each guard you found in the implementation, check whether the spec models it:

- **Spec models the guard with the same precondition** → guard is faithful, move on.
- **Spec models the guard with a weaker precondition** → spec lets behavior through that the impl blocks. This is **Case B**.
- **Spec doesn't model the guard at all** → spec explores states the impl can't reach. This is **Case B**.
- **Impl has no guard for this precondition** → the precondition really can occur. The counterexample is Case C-eligible. Continue verification.

### Step 4. Re-run with the spec fix

If you found Case B, fix the spec (add the guard, tighten the precondition, model the reactive update) and re-run TLC. If the violation persists, repeat from Step 1 — there may be a second under-modeled mechanism. If the violation disappears, the original counterexample was a fidelity gap, not a bug.

## What to write down

When you classify a counterexample as Case B via this procedure, record in `changelog.md`:

- The precondition that looked implausible
- The implementation guard you found, with `file:line`
- The spec change made to model it

This trail matters for two reasons. First, it documents that you didn't dismiss the counterexample arbitrarily. Second, if the same precondition shows up in a later counterexample, you'll know whether you're seeing the same gap or a new one.

## Heuristic: if you can name the bug class, double-check fidelity

Bug classes that have a known fidelity trap:

- **Heartbeat-driven leader election** — does the spec model heartbeats *suppressing* the follower's election timer, not just resetting a leader-side counter?
- **Lease-based reads / Byzantine fast paths** — does the spec model the lease/ticket condition that gates the fast path, or does it allow the fast path unconditionally?
- **View / term advancement** — does the spec require the same evidence (quorum certificate, signed timeout, etc.) to advance that the impl requires, or can it advance freely?
- **Garbage collection / reclamation** — does the spec model the same hazard-pointer / epoch / reference-count check that the impl uses to decide reclaim safety?

A spec that models the action but not the *condition under which the action is allowed* will report violations that aren't in the real system.

## See also

- `case-studies/` contains worked examples where this checklist's pattern applied. Search for `retracted` in `bug-report.md` files to find counterexamples that were ultimately classified as fidelity gaps after this kind of analysis.
- `tla-checking-workflow/guide.md` Step 3 — this checklist is the detailed version of "Cross-Reference with Implementation".
__SPECULAR_FILE_END__
cat > 'skills/tla-checking-workflow/references/tlc-gotchas.md' <<'__SPECULAR_FILE_END__'
# TLC Gotchas

Quick reference for non-obvious TLC behaviors that produce silent false positives or confusing failures. If TLC gives a result that doesn't match what you expected, scan this list before debugging the spec.

## `-deadlock` flag DISABLES deadlock checking

Counterintuitive: the `-deadlock` flag turns deadlock detection **off**, not on. Deadlock checking is enabled by default.

| Want to check for deadlocks? | Want to suppress deadlock errors? |
|---|---|
| Don't pass `-deadlock`. (Default behavior.) | Pass `-deadlock`. |

Common case: trace validation specs use `-deadlock` because trace exhaustion is detected via the `TraceMatched` temporal property, not via deadlock. Model-checking specs almost always want deadlock checking ON, so omit the flag.

## Simulation mode does not check deadlocks

`-simulate` (random-walk mode) cannot detect deadlocks. If you need to check for deadlock states, use BFS (omit `-simulate`). Simulation is only valid for invariant violations and action properties along the sampled path; it misses most liveness violations (see below).

If your bug hunting depends on deadlock detection, configure a BFS run, not simulation.

## Liveness without fairness fails trivially by stuttering

`Spec == Init /\ [][Next]_vars` allows behaviors that stop taking steps forever. A liveness property such as `A ~> B` or `<>P` is therefore violated as soon as TLC reaches a state where the property is still waiting for something to happen (for `A ~> B`, a state where `A` holds but `B` does not): the behavior can simply stutter there. TLC warns that temporal properties are being verified without a fairness constraint, and the counterexample ends with `State N: Stuttering`.

Symptom: a liveness counterexample that ends in `Stuttering`, usually right after its premise becomes true.

Such a counterexample only shows that the model is allowed to stop; it says nothing about the implementation. Check liveness against a spec with fairness for the steps the implementation guarantees will eventually run (`WF_vars(A)` when `A` stays enabled until it is taken, `SF_vars(A)` when `A` is enabled repeatedly but not continuously); see `spec_generation/references/liveness-pattern.md`. Each fairness assumption is a claim about the implementation, so cite the code that justifies it; fairness on an action the implementation does not guarantee hides real progress failures. With justified fairness in place, a remaining counterexample either loops (`Back to state N`) or stutters in a state where no fair action is enabled. Run liveness checks in BFS mode.

## `SYMMETRY` makes liveness results unreliable

TLC warns "Declaring symmetry during liveness checking is dangerous. It might cause TLC to miss violations of the stated liveness properties." It can also go the other way: with symmetry, TLC can print a counterexample that does not violate the property at all, while the same cfg without `SYMMETRY` passes. Check liveness properties with a cfg that has no `SYMMETRY`; keep symmetry for invariant-only cfgs.

## Simulation mode misses most liveness violations

`-simulate` reports a liveness violation only when a random trace happens to revisit a state and close a loop. It does not report counterexamples that end in stuttering. Check liveness properties with BFS.

## `CONSTRAINT` removes behaviors from liveness checking

States that fail a `CONSTRAINT` are not explored further. A progress failure that only happens in such states is not reported: the run ends with "No error has been found" and no warning. Bound liveness models with counters in action guards instead.

## `VIEW` can fabricate liveness loops

A `VIEW` merges states that differ only in the variables it leaves out. For safety that is usually harmless, but liveness checking runs on the merged graph. If the view drops fault counters, a bounded fault looks unbounded: TLC can report a loop in which the fault fires forever, although the counter stops it after a few steps. If the view drops a variable the property depends on, TLC can report a violation that does not exist. Check liveness properties with a cfg that has no `VIEW`.

## Bounded progress actions make liveness fail

MC specs often bound every action with a counter (`MaxTimeoutLimit`, `HeartbeatLimit`, `RequestLimit`). Once the counter of an action that is needed for progress runs out, that action is disabled forever; fairness cannot help, and the liveness property fails with a counterexample that ends in `Stuttering`. This says nothing about the implementation. In a liveness model, bound fault actions only, or state the property so that it only requires progress while the bound has not been reached.

## `SYMMETRY` in cfg must reference a named operator

This fails:

```
SYMMETRY Permutations(Server)
```

This works:

```
\* in MC.tla
ModelSymmetry == Permutations(Server)
```

```
\* in MC.cfg
SYMMETRY ModelSymmetry
```

The cfg parser only accepts a single identifier as the symmetry operand. Inline expressions silently fail or report a parse error depending on TLC version.

## Action substitution in cfg requires matching arity

```
\* in MC.cfg
ScheduleTask <- MCScheduleTask
```

This works only if both actions have the same number of arguments. If `MCScheduleTask` adds parameters (e.g., a counter to fault-bound it), substitution fails with an arity mismatch.

Workaround: don't use action substitution. Define a separate `MCNext` and `MCSpec` in the MC module:

```
MCNext == MCScheduleTask(...) \/ ... \/ Next
MCSpec == Init /\ [][MCNext]_vars
```

Then `SPECIFICATION MCSpec` in the cfg.

## TLA+ string comparison with `<` `>` is unreliable

String values in TLA+ are atoms; lexicographic comparison via `<` or `>` does not work portably. Sorting `"s1" > "s2"` may give different results than expected, and TLC may not even reject the expression.

Fix: define an explicit integer ordering and compare integers.

```
ServerOrder == [s1 |-> 1, s2 |-> 2, s3 |-> 3]
\* compare ServerOrder[s1] < ServerOrder[s2]  instead of  s1 < s2
```

## `Trace.cfg` without `PROPERTIES TraceMatched` reports false-positive success

A trace validation cfg that omits `PROPERTIES TraceMatched` will report "no errors" even if the trace cursor never advances — TLC has nothing to check, so it trivially succeeds.

Fix: in `Trace.tla` define `TraceMatched == <>(l > Len(TraceLog))`, and in `Trace.cfg` include `PROPERTIES TraceMatched`. Without this, validation success is meaningless.

(See also `tla-trace-workflow/references/validation.md` for the full trace validation prerequisites.)

## Unconstrained silent actions cause infinite branching

Trace specs use silent actions to handle implementation state changes that don't emit trace events. If a silent action has no precondition, TLC will fire it at every state and never terminate — appearing as "TLC hangs" or "depth grows without bound".

Fix: every silent action must have a tight precondition that limits when it fires (e.g., bound by a counter, gate on the next-event type, gate on a specific state condition). If you can't articulate the precondition, the action probably shouldn't be a silent action.

(See also `spec_generation/references/trace-spec-pattern.md` for silent-action design.)

## Heap exhaustion vs off-heap exhaustion

`-m` controls Java heap; `-M` controls off-heap (used by `OffHeapDiskFPSet`). Symptoms differ:

- **`OutOfMemoryError: Java heap space`** — increase `-m`, not `-M`.
- **`Cannot allocate native memory` / process killed by OOM killer** — off-heap or system memory pressure; reduce `-M` or free system RAM.
- **GC overhead warnings, slowdowns** — heap is undersized for the working set; increase `-m` or reduce state space.

Rule of thumb on a dedicated machine: `-m` = 25-30% of system RAM, `-M` = 50-60% of system RAM, leaving ~15% for OS and Java overhead.

## Symptom → likely cause

| Symptom | First thing to check |
|---|---|
| TLC reports success but you expected a violation | `Trace.cfg` without `PROPERTIES TraceMatched`; for liveness, `SYMMETRY`, `CONSTRAINT`, or `-simulate` |
| Liveness counterexample ends in `Stuttering` | No fairness for the action that should make progress, or its counter bound ran out |
| Liveness counterexample does not violate the property, or loops through a bounded fault | `SYMMETRY` or `VIEW` in the cfg |
| TLC hangs / depth grows without bound | Unconstrained silent action |
| TLC errors with arity mismatch on `<-` | cfg action substitution; switch to `SPECIFICATION MCSpec` |
| TLC parses but no symmetry reduction observed | `SYMMETRY` references inline expression instead of named operator |
| Comparisons between server identifiers behave wrong | TLA+ string `<` / `>` — use integer mapping |
| No deadlock detected when one should exist | `-deadlock` flag was passed (it disables detection), or running in `-simulate` mode |
| `OutOfMemoryError` mid-run | Distinguish heap (`-m`) vs off-heap (`-M`) before increasing |
__SPECULAR_FILE_END__
cat > 'skills/tla-trace-workflow/SKILL.md' <<'__SPECULAR_FILE_END__'
---
name: tla-trace-workflow
description: "TLA+ Trace Validation workflow. Use when: (1) validating if a trace matches a TLA+ spec, (2) debugging trace validation failures (TLC reports 'Temporal properties were violated' or validation stops unexpectedly), (3) fixing spec/trace inconsistencies after root cause is identified."
---

Read `guide.md` for the full workflow methodology.
__SPECULAR_FILE_END__
cat > 'skills/tla-trace-workflow/guide.md' <<'__SPECULAR_FILE_END__'
# TLA+ Trace Validation Workflow

Validate implementation traces against TLA+ specifications. Diagnose and fix validation failures through layered debugging.

## Input / Output

**Input**: Trace spec (`Trace.tla` + `Trace.cfg`) + trace file (`.ndjson`) + base spec

**Output**: Validated spec (trace passes) or corrected spec

**By default, execute autonomously.** Only pause for user confirmation if the prompt explicitly requests human-in-the-loop.

---

## System Category

Before debugging, determine which trace pattern is in use:

- **Category A (Distributed)**: Single-file trace, cursor variable `l`, linear matching. This is the standard case described below.
- **Category B (Concurrent/Lock-Free)**: Per-thread traces, cursor variable `pc` (per-thread), `ViablePIDs` partial-order search. See note at the end of each phase for Category B differences.

Determine the category from `modeling-brief.md`, `instrumentation-spec.md`, and the trace file layout. Do **not** assume Category A just because the workflow historically focused on distributed systems. Category B applies to DPDK, arc-swap, libomp, crossbeam-epoch, papaya, and similar ns-level concurrent systems. See `harness-generation` skill's `guide.md` Step 0 for classification.

---

## Core Concepts (MUST REMEMBER)

### Variable `l` Semantics (Category A)

`l = N` means "currently validating TraceLog[N]", NOT "already validated N lines". TraceLog is 1-indexed.

**Category B equivalent**: `pc[tid] = N` means "thread `tid` is about to process its Nth event". There is no single global cursor.

### TLCGet("level") vs `l`

**ALWAYS use `TLCGet("level")` in breakpoint conditions, NOT `l`.** `l` only works in the Trace wrapper spec; `TLCGet("level")` works everywhere including the base spec. This applies to both Category A and B.

### Breakpoint Hit Semantics

A breakpoint hit means TLC is **attempting** to evaluate that line — it does NOT mean the condition is TRUE. To know if a condition is TRUE, you must inspect variable values.

### Conjunction Short-Circuit Evaluation

TLC evaluates `/\` conditions top to bottom. If a condition is FALSE, subsequent conditions are not evaluated. Decreasing hit counts indicate filtering.

### Category B: Multiple Branches per Step

In Category B, TLC may explore multiple thread choices at each step (`\E tid \in ViablePIDs`). A single TLC level may have multiple branches. Hit counts will be higher than Category A because TLC tries every viable thread. This is normal — branches that fail preconditions or state validation are pruned automatically.

---

## Phase 1: Validation

**Goal**: Determine if trace matches spec.

**Tool**: `run_trace_validation`

**Prerequisites** (check before running validation):
1. `Trace.cfg` has `PROPERTIES TraceMatched` (uncommented). Without this, TLC reports "no errors" even when the trace is never consumed — a false positive.
2. `ValidatePostState` in `Trace.tla` is NOT a stub (`TRUE`). If it is, trace validation only checks action sequence feasibility without verifying state — this is insufficient. Go back and implement real field checks before proceeding. Every action wrapper should validate the key fields that the action modifies.

Three outcomes:
- `success` — trace is valid, done
- `trace_mismatch` — go to Phase 2
- `error` — check syntax with `validate_spec_syntax`

Key fields for `trace_mismatch`: `failed_trace_line` (which trace line failed), `last_state_number` (use for breakpoint condition), `suggestion` (ready-to-use debugging hint).

**Read `references/validation.md`** for detailed guidance.

---

## Phase 2: Debugging

**Goal**: Locate the exact condition that failed.

**Tool**: `run_trace_debugging`

**Methodology: Layered Debugging (Coarse -> Fine)**

1. **Coarse-grained localization**: Set breakpoints at major branches to identify which code path is relevant
2. **Fine-grained localization**: Set breakpoints at each condition in the relevant branch
3. **Variable inspection**: Use `evaluate` or `collect_variables` to understand WHY a condition failed

Key patterns:
- Decreasing hit counts show short-circuit filtering
- First line with 0 hits is where failure occurs
- If last hit is an action call, the action failed internally -> debug inside that action

**Read `references/debugging.md`** for detailed methodology.

---

## Phase 3: Fix

**Goal**: Fix the spec or trace to resolve inconsistency.

**First, classify the error type:**

| Error Type | Description | Action |
|------------|-------------|--------|
| **Inconsistency Error** | Spec is objectively wrong about system behavior: too narrow (it cannot take a step the code took) or wrong effect (the step exists but leaves a different state) | Fix spec, read system code for evidence |
| **Abstraction Gap** | Spec is correct but at different abstraction level | Judge based on modeling goals (see `references/fix.md`) |
| **Harness Error** | The trace misreports the execution: wrong trigger point, a value that was derived instead of read, a missing or misnamed event | Fix the harness and collect the trace again |
| **Code Defect** | The trace is accurate and shows the implementation breaking something it promises | Model what the code does, state the promise as an invariant, and report it (see `references/fix.md`) |

For Inconsistency Errors: read system source code -> find evidence -> fix **base spec** (not trace comparison logic) -> verify with `run_trace_validation_parallel`.

For Abstraction Gaps: understand the gap -> judge whether bridging it helps find more bugs or is just cosmetic -> choose fix strategy accordingly.

Whatever the type, do not drop or loosen a post-state comparison to make a trace pass. After a fix that changes the spec, the harness, or the traces, update `harness/trace-coverage.md` (see the harness-generation skill's `references/trace-coverage.md`).

**Read `references/fix.md`** for detailed workflow.

---

## Phase 4: Cleanup

The user may request not to clean up the generated files. Otherwise, run `clean_traces`.

---

## Critical Rules

1. **Always start with `run_trace_validation`.** It's faster and gives exact failure point.
2. **Use `TLCGet("level")` in all breakpoint conditions**, never `l`.
3. **Debug layer by layer.** Coarse -> fine -> variable inspection. Don't skip layers.
4. **If last hit is an action call, debug INSIDE that action.** The problem is internal.
5. **Classify error type before fixing.** Inconsistency Error vs Abstraction Gap require different strategies.
6. **Fix the base spec, not the trace comparison logic.** Unless there is no other option. Never remove the comparison of an observable field the action writes.
7. **Trace.cfg must have `PROPERTIES TraceMatched`.** Without it, validation silently produces false positives. See Phase 1 prerequisite above.
8. **Never use `ScheduleWakeup` / `CronCreate` to wait for trace validation runs.** This pipeline runs `claude --print` — any cross-turn timer is silently dropped at `end_turn` and the run is left half-done with exit 0. The MCP trace tools (`run_trace_validation`, `run_trace_debugging`) are blocking and safe; use them. See `../tla-checking-workflow/guide.md` Phase 2 "Batch Mode Constraints."
9. **Wrap any non-MCP TLC invocation in `timeout N`.** If you shell out to TLC directly via `Bash` (not through MCP tools), use `timeout 30m java tlc2.TLC ...`. Build/test steps invoked from this skill follow the same rule. **For any backgrounded long-running job, use `scripts/infra/wait_for_pid.sh --pid-file ... --timeout ...`** — it blocks on the PID via `tail --pid`, so a SIGTERM'd subprocess still unblocks the wait.

---

## Available Tools

| Tool | Purpose | When to Use |
|------|---------|-------------|
| `run_trace_validation` | Quick validation check | First step, always |
| `run_trace_debugging` | Set breakpoints, collect statistics | After validation fails |
| `get_trace_info` | Check trace file info | Before validation |
| `validate_spec_syntax` | Check spec syntax | If TLC reports syntax errors |
| `run_trace_validation_parallel` | Check against multiple traces | After proposed fix |
| `clean_traces` | Delete generated files | Final cleanup |

## Reference Files

- **`references/validation.md`** — Validation tool parameters, response types, usage examples
- **`references/debugging.md`** — Layered debugging methodology, hit pattern analysis, variable inspection
- **`references/fix.md`** — Error classification, fix workflow

## Related Skills

- **spec-generation** — Previous phase: produces the TLA+ specs
- **code-analysis** — First phase: produces the Modeling Brief

## Additional References

For additional examples beyond the built-in ones, see the [Specular case-studies repository](https://github.com/specular-org/specula-case-studies) which contains 60+ completed case studies across distributed systems, consensus protocols, and concurrent data structures.
__SPECULAR_FILE_END__
cat > 'skills/tla-trace-workflow/references/debugging.md' <<'__SPECULAR_FILE_END__'
# Phase 2: Debugging Trace Validation Failures

This document provides detailed methodology for debugging trace validation failures.

## Core Principle: Layered Debugging

**Don't try to find the root cause all at once.**

1. **Coarse-grained localization** - Identify which branch/function is relevant
2. **Fine-grained localization** - Find the specific failing condition
3. **Variable inspection** - Understand WHY the condition failed

Each layer answers a specific question. Decide the next layer based on current findings.

---

## Tool: run_trace_debugging

### Parameters

| Parameter | Required | Description |
|-----------|----------|-------------|
| `spec_file` | Yes | TLA+ spec file name |
| `config_file` | Yes | TLC config file name |
| `trace_file` | Yes | Trace file path |
| `work_dir` | Yes | Working directory (absolute path) |
| `breakpoints` | Yes | List of breakpoints |
| `timeout` | No | Timeout in seconds (default: 300) |
| `evaluate` | No | Expression evaluation config |
| `collect_variables` | No | Variable collection config |

### Breakpoint Object

```python
{
    "line": 522,                              # Required: line number
    "file": "etcdraft_progress.tla",          # Optional: defaults to spec_file
    "condition": 'TLCGet("level") = 29',      # Optional: when to trigger
    "description": "TraceNext entry"          # Optional: for reporting
}
```

### Evaluate Object

```python
{
    "breakpoint_line": 327,                   # Required: which breakpoint
    "breakpoint_file": "Traceetcdraft.tla",   # Optional: match specific file
    "expressions": ["i", "j", "logline.event.msg.type"]  # Required: what to evaluate
}
```

### Collect Variables Object

```python
{
    "breakpoint_line": 327,
    "breakpoint_file": "Traceetcdraft.tla",   # Optional
    "variables": ["i", "j", "state[i].currentTerm"],
    "max_samples": 5                          # Optional: default 10
}
```

### Response

```json
{
  "statistics": {
    "total_hits": 150,
    "breakpoints": [
      {"file": "Trace.tla", "line": 522, "description": "...", "hit_count": 100, "was_hit": true},
      {"file": "Trace.tla", "line": 327, "description": "...", "hit_count": 0, "was_hit": false}
    ],
    "never_hit": [{"file": "Trace.tla", "line": 327, "description": "..."}]
  },
  "execution_time": 45.2,
  "evaluated_expressions": [
    {"expression": "i", "result": "1", "file": "Trace.tla", "line": 327}
  ],
  "collected_variables": [
    {"sample_index": 0, "file": "Trace.tla", "line": 327, "variables": {"i": "1", "j": "2"}}
  ]
}
```

---

## Step 1: Coarse-Grained Localization

### Goal

Answer: **Which branch/function in the spec is responsible for validating this trace line?**

### Method

Set breakpoints at key entry points and major branches:

```python
# From validation: failed_trace_line=107, last_state_number=112
breakpoints = [
    {"line": 522, "condition": 'TLCGet("level") = 112', "description": "TraceNext entry"},
    {"line": 480, "condition": 'TLCGet("level") = 112', "description": "TraceNextNonReceiveActions"},
    {"line": 512, "condition": 'TLCGet("level") = 112', "description": "TraceNextReceiveActions"},
    {"line": 489, "condition": 'TLCGet("level") = 112', "description": "SendAppendEntriesRequest branch"},
    {"line": 487, "condition": 'TLCGet("level") = 112', "description": "Commit branch"},
    {"line": 483, "condition": 'TLCGet("level") = 112', "description": "BecomeLeader branch"},
]
```

**CRITICAL:** Always use `TLCGet("level") = N` (not `l = N`) - it works in all files.

### Analyze Results

```
Results:
  Line 522 (TraceNext entry):              1 hit  ✓
  Line 480 (TraceNextNonReceiveActions):   1 hit  ✓
  Line 489 (SendAppendEntriesRequest):     1 hit  ✓  ← This branch was taken
  Line 487 (Commit branch):                0 hits ✗
  Line 512 (TraceNextReceiveActions):      0 hits ✗

Conclusion: Problem is in the SendAppendEntriesRequest branch
```

- **Hit branches** = relevant code paths
- **Unhit branches** = irrelevant, can ignore

---

## Step 2: Fine-Grained Localization

### Goal

Answer: **Within the relevant branch, which specific condition failed?**

### Method

Set breakpoints at each condition in the identified branch:

```tla
\* Example: AppendEntriesIfLogged function (Lines 323-328)
AppendEntriesIfLogged(i, j, range) ==
    /\ LoglineIsMessageEvent("SendAppendEntriesRequest", i, j)  \* 323
    /\ logline.event.msg.type = "MsgApp"                        \* 324
    /\ range[1] = logline.event.msg.index + 1                   \* 325
    /\ range[2] = range[1] + logline.event.msg.entries          \* 326
    /\ AppendEntries(i, j, range)                               \* 327
    /\ ValidateAfterAppendEntries(i, j)                         \* 328
```

```python
breakpoints = [
    {"line": 323, "condition": 'TLCGet("level") = 112', "description": "LoglineIsMessageEvent check"},
    {"line": 324, "condition": 'TLCGet("level") = 112', "description": "msg.type check"},
    {"line": 325, "condition": 'TLCGet("level") = 112', "description": "range[1] check"},
    {"line": 326, "condition": 'TLCGet("level") = 112', "description": "range[2] check"},
    {"line": 327, "condition": 'TLCGet("level") = 112', "description": "AppendEntries call"},
    {"line": 328, "condition": 'TLCGet("level") = 112', "description": "ValidateAfter call"},
]
```

### Analyze Hit Pattern

```
Results:
  Line 323: 18 hits  ← Tried 18 different (i,j,range) combinations
  Line 324: 18 hits  ← All 18 passed message event check
  Line 325: 18 hits  ← All 18 passed type check
  Line 326: 18 hits  ← All 18 passed range[1] check
  Line 327: 1 hit    ← AppendEntries was called (entered)
  Line 328: 0 hits   ← AppendEntries returned FALSE
```

### Identify Failure Point

**Pattern: Decreasing hit counts (short-circuit evaluation)**

```
Line A: 100 hits
Line B: 50 hits   ← 50 failed at A
Line C: 20 hits   ← LAST LINE WITH HITS
Line D: 0 hits    ← FIRST LINE WITH ZERO HITS
Line E: 0 hits
```

**Key: Identify two lines**
- **Line N**: The last line with hits (Line C in example above)
- **Line N+1**: The first line with zero hits (Line D in example above)

**Then determine what type Line N is:**

---

**Case 1: Line N is an ACTION CALL**

```tla
/\ SomeCondition        -- Line B: 50 hits
/\ SomeAction(i, j)     -- Line C: 20 hits  ← Last with hits, is ACTION CALL
/\ AnotherCondition     -- Line D: 0 hits   ← First with 0 hits
```

**Meaning:**
- `SomeAction` was called 20 times
- Every call failed **internally** (returned FALSE)
- Line D was not executed because Line C's action failed

**Next step: Go INSIDE `SomeAction` and set breakpoints there to find internal failure**

```
Do NOT inspect variables at Line D!
The problem is inside SomeAction, not in Line D's condition.
```

---

**Case 2: Line N is a CONDITION (not an action call)**

```tla
/\ SomeCondition        -- Line B: 50 hits
/\ i /= j               -- Line C: 20 hits  ← Last with hits, is CONDITION
/\ AnotherCondition     -- Line D: 0 hits   ← First with 0 hits = ERROR POINT
```

**Meaning:**
- Line C's condition was satisfied 20 times
- All 20 attempts failed at Line D's condition
- **Line D is where the error occurs**

**Next step: Set breakpoint at Line C, inspect variables to understand why Line D's condition fails**

```
Set breakpoint at Line C (last line with hits) + use evaluate
Check the variable values involved in Line D's condition
```

---

### How to Distinguish Action Calls from Conditions

| Type | Examples |
|------|----------|
| **Condition** | `i /= j`, `range[1] <= range[2]`, `state[i] = Leader`, `x \in S` |
| **Action call** | `AppendEntries(i, j, range)`, `Send([type \|-> ...])`, `LET ... IN ...` |

General rule: Capitalized operators or obvious function calls are actions.

---

## Step 3: Dive Into Action Internals

### When to Use

If Step 2 finds that an **action call** is the last hit (i.e., entered but failed), you need to debug inside that action.

### Method

Set breakpoints inside the called action:

```tla
\* AppendEntriesInRangeToPeer in etcdraft_progress.tla
AppendEntriesInRangeToPeer(subtype, i, j, range) ==
    /\ i /= j                                                   \* 436
    /\ range[1] <= range[2]                                     \* 437
    /\ state[i] = Leader                                        \* 438
    /\ j \in GetConfig(i) \union GetOutgoingConfig(i) \union ...  \* 439
    /\ (subtype = "heartbeat" \/ ~IsPaused(i, j))               \* 443
    /\ LET ... IN /\ Send(...) /\ ...                           \* 444+
```

```python
# Note: Different file! Must specify file parameter
# Use TLCGet("level") because l is not visible in this file
condition = 'i = 1 /\\ j = 2 /\\ TLCGet("level") = 112'

breakpoints = [
    {"file": "etcdraft_progress.tla", "line": 436, "condition": condition, "description": "i /= j"},
    {"file": "etcdraft_progress.tla", "line": 437, "condition": condition, "description": "range check"},
    {"file": "etcdraft_progress.tla", "line": 438, "condition": condition, "description": "state = Leader"},
    {"file": "etcdraft_progress.tla", "line": 439, "condition": condition, "description": "j in Config"},
    {"file": "etcdraft_progress.tla", "line": 443, "condition": condition, "description": "heartbeat/pause"},
]
```

### Analyze Results

```
Results:
  Line 436: 204 hits  ← All attempts check i /= j
  Line 437: 136 hits  ← 68 failed at i /= j
  Line 438: 106 hits  ← 30 failed at range check
  Line 439: 0 hits    ← All 106 failed at state = Leader

Conclusion: state[i] != Leader when expected
```

---

## Step 4: Variable Inspection

### Goal

Answer: **WHY did this condition fail? What are the actual variable values?**

### Using `evaluate`

More powerful - can evaluate arbitrary expressions including operator parameters.

```python
result = run_trace_debugging(
    ...,
    breakpoints=[
        {"line": 438, "condition": 'i = 1 /\\ TLCGet("level") = 112', "description": "Before config check"}
    ],
    evaluate={
        "breakpoint_line": 438,
        "expressions": [
            "i",
            "j",
            "state[i]",                    # Check actual state
            "GetConfig(i)",                # Check config set
            "j \\in GetConfig(i)",         # Verify the failing condition
            "GetOutgoingConfig(i)",
            "GetLearners(i)"
        ]
    }
)
```

**Output:**

```json
{
  "evaluated_expressions": [
    {"expression": "i", "result": "1"},
    {"expression": "j", "result": "2"},
    {"expression": "state[i]", "result": "StateFollower"},
    {"expression": "GetConfig(i)", "result": "{\"1\"}"},
    {"expression": "j \\in GetConfig(i)", "result": "FALSE"},
    {"expression": "GetOutgoingConfig(i)", "result": "{}"},
    {"expression": "GetLearners(i)", "result": "{}"}
  ]
}
```

**Root cause found:** `state[i] = StateFollower` (expected Leader), and `j=2` is not in `GetConfig(i)`.

### Using `collect_variables`

Simpler - collects values of specified variables at each breakpoint hit.

```python
result = run_trace_debugging(
    ...,
    breakpoints=[
        {"line": 438, "condition": 'TLCGet("level") = 112'}
    ],
    collect_variables={
        "breakpoint_line": 438,
        "variables": ["i", "j", "state[i].currentTerm"],
        "max_samples": 5
    }
)
```

### evaluate vs collect_variables

| Feature | `collect_variables` | `evaluate` |
|---------|---------------------|------------|
| Global variables | Yes | Yes |
| Operator parameters (i, j) | No | Yes |
| Arbitrary expressions | No | Yes |
| Complex conditions | No | Yes |

**Recommendation:** Use `evaluate` for debugging. It's more powerful.

---

## Hit Pattern Analysis

### Pattern 1: Gradual Decrease

```
Line A: 100 hits
Line B: 80 hits
Line C: 50 hits
Line D: 20 hits
Line E: 0 hits   ← Failure point
```

**Meaning:** Each condition filters out some attempts. Failure is at Line E.

### Pattern 2: Sudden Drop to Zero

```
Line A: 100 hits
Line B: 100 hits
Line C: 100 hits
Line D: 0 hits   ← All 100 failed here
```

**Meaning:** All attempts pass A, B, C but fail at D.

### Pattern 3: Action Call Then Zero

```
Line A: 100 hits
Line B: 50 hits
Line C (action call): 10 hits
Line D: 0 hits
```

**Meaning:** Action at Line C was called 10 times, all returned FALSE.

**Next step:** Debug INSIDE the action.

### Pattern 4: Single Hit Then Zero

```
Line A: 1 hit
Line B: 0 hits
```

**Meaning:** Only one attempt, failed at Line B.

---

## Debugging Checklist

### Before Starting

- [ ] Have validation result with `failed_trace_line` and `last_state_number`
- [ ] Checked trace file at `failed_trace_line` to understand the event
- [ ] Will use `TLCGet("level") = {last_state_number}` in all breakpoint conditions

### For Each Layer

- [ ] Clear question this layer should answer
- [ ] Breakpoints set at relevant locations with conditions
- [ ] Analyzed hit count pattern
- [ ] Identified "last success" and "first failure" positions
- [ ] If last hit is action call → need to debug inside that action
- [ ] If last hit is condition → inspect variables to understand why next condition fails

### Variable Inspection

- [ ] Used `evaluate` to check relevant expressions
- [ ] Compared actual values with expected values
- [ ] Identified root cause (spec bug vs trace bug)

---

## Common Debugging Scenarios

### Scenario 1: Wrong Branch Taken

**Symptom:** Expected action has 0 hits, unexpected action has hits.

**Investigation:**
1. Check trace file - what event should this be?
2. Check event type matching in spec
3. May be a mapping issue between trace event names and spec action names

### Scenario 2: All Conditions Hit, Action Fails

**Symptom:**
```
Line 323: 18 hits
Line 324: 18 hits
Line 325: 18 hits
Line 327 (action): 1 hit
Line 328: 0 hits
```

**Investigation:**
1. Action was called but failed internally
2. Set breakpoints inside the action
3. Find which internal condition failed

### Scenario 3: Parameter Mismatch

**Symptom:** Condition checking parameters has 0 hits.

**Investigation:**
1. Use `evaluate` to check actual parameter values
2. Compare with trace file values
3. May be index/field name mismatch

### Scenario 4: State Inconsistency

**Symptom:** State check (like `state[i] = Leader`) fails unexpectedly.

**Investigation:**
1. Check `state[i]` actual value
2. Check trace history - when should this have changed?
3. May be missing state update in earlier trace lines

---

## Iterative Refinement

**Key principle:** Debug layer by layer, not all at once.

```
Round 1: Coarse localization
    → Found: Problem in SendAppendEntriesRequest branch

Round 2: Fine localization in that branch
    → Found: AppendEntries action fails

Round 3: Inside AppendEntries
    → Found: Line 439 (j in Config) fails

Round 4: Variable inspection at Line 438
    → Found: GetConfig(i) = {"1"}, but j = 2

Root cause: Node 2 not in config when expected
```

Each round narrows down the problem. Don't skip layers.
__SPECULAR_FILE_END__
cat > 'skills/tla-trace-workflow/references/fix.md' <<'__SPECULAR_FILE_END__'
# Phase 3: Fixing Spec/Trace Inconsistencies

This document provides guidance for fixing issues identified during debugging.

## Overview

After Phase 2 (Debugging), you should know:
1. Which trace line failed validation
2. Which specific condition in the spec failed
3. What the actual variable values were vs expected values

**Before fixing, you must first identify the error type.** Different error types require different fix strategies.

---

## Error Classification

### Type 1: Inconsistency Error (Spec Bug)

**Definition:** The spec and the system are genuinely inconsistent. The spec has incorrect modeling.

**Examples:**
- A condition uses `< 1` but the system uses `<= 1`
- An action branch is missing or incorrectly structured
- State transitions don't match system behavior
- Field mappings are wrong

**Characteristics:**
- The spec is objectively wrong about how the system works
- The spec needs to be fixed to match the system's actual behavior

### Type 2: Abstraction Gap

**Definition:** The spec is not wrong, but there's a gap between the abstraction level of the spec and the system, making trace validation fail.

**Examples:**
- System supports multi-node config changes in one log entry; spec only supports one node at a time
- System has optimizations that combine multiple operations; spec models them separately
- System has implementation details not modeled in spec
- Timing or ordering differences due to abstraction

**Characteristics:**
- The spec is correct at its abstraction level
- The gap exists because spec and system operate at different granularities
- Multiple valid fix strategies exist

### Type 3: Harness Error

**Definition:** The spec is right and the trace is wrong about what the system did.

**Examples:**
- The state was captured before the write it should follow, or after a later one
- A field holds a value the harness derived or kept itself instead of one read from the code
- An event is missing, duplicated, or emitted under the wrong action name

**Fix:** correct the harness (see `harness/INSTRUMENTATION.md`) and collect the trace again. Do not change the spec to fit a trace that misreports the execution.

### Type 4: Code Defect

**Definition:** The trace is accurate, and it shows the implementation breaking something it promises: a guarantee from the modeling brief, a documented contract, or a property the model already states.

**Fix:**
1. Make the spec accept what the code really does, as for an Inconsistency Error. The model describes the implementation, including its defects.
2. State the broken promise as an invariant in the model, unless one already covers it, and enable it in the hunt config for that Scenario.
3. Let model checking report the violation. If it does not reach it in its run, check the invariant on this trace with the trace spec and save that TLC output as the counterexample.
4. Record it in `spec/bug-report.md` and `spec/findings.json` like any other model-checking finding, and name the trace in its summary.

---

## Fix Principles

### Principle 1: Identify Error Type First

Before making any changes, determine which type of error you're dealing with:

1. **Ask yourself:** Is the spec objectively wrong about system behavior, is it just at a different abstraction level, does the trace misreport the execution, or is the code itself wrong?
2. **If uncertain:** Read the system code to understand the actual behavior
3. **Classify correctly** before proceeding - wrong classification leads to wrong fixes

**If still uncertain about error type:** Treat it as an Abstraction Gap and ask the user for clarification.

### Principle 2: For Inconsistency Errors - Fix the Spec

**Fix location priority:**
1. **Base spec** (e.g., `etcdraft.tla`) - modeling logic
2. **Trace comparison logic** (e.g., `Traceetcdraft.tla`) - only when absolutely necessary

**Why avoid modifying trace comparison logic?**
- Modifying comparison logic may cause **false positives** (validation passes but spec is still wrong)
- Our goal is to get a **high-quality spec** that can find bugs
- The spec itself should accurately model the system

**Only modify trace comparison logic when there is no other option.** When you do, document the reason clearly.

**Before modifying:**
1. **Read the system source code** to understand the actual behavior
2. **Find the corresponding code location** that proves your fix is correct
3. **Document the evidence** (file path, line number, code snippet)

### Principle 3: For Abstraction Gaps - Judge Based on Modeling Goals

**When you identify an abstraction gap, decide how to handle it based on the modeling goals in the modeling brief / bug report.**

**Decision criteria — does bridging this gap help find more bugs?**

- **Yes, it matters for bug finding**: The gap hides real behavioral differences that could mask bugs. Bridge it by modifying the spec to support the system's actual behavior, preserving the ability to detect issues.
- **No, it's cosmetic / optimization detail**: The gap is about implementation optimizations, batching, or performance details that don't affect correctness. Bridge it minimally — modify the trace comparison logic to tolerate the difference without changing core spec logic. Bridging may change how a value is mapped, not whether an observable field the action writes is compared.

**Available strategies (choose based on above):**
1. Modify spec logic to support the system's behavior (when the gap matters)
2. Modify trace comparison logic to bridge the gap (when the gap is cosmetic)
3. Add a constrained silent action to absorb the difference (when the system has intermediate states not in the trace)

---

## Fix Workflow

### For Inconsistency Errors

```
1. Identify Error Type
   └── Confirm it's an inconsistency error (spec is objectively wrong)

2. Understand Root Cause
   ├── Which spec condition/action is wrong?
   └── What is the correct behavior?

3. Read System Code
   ├── Find the corresponding system code
   ├── Understand the actual implementation
   └── Identify evidence for your fix

4. Make the Fix
   ├── Modify base spec (preferred) or trace comparison logic (if necessary)
   ├── Make minimal, focused changes
   └── Don't refactor unrelated code

5. Verify
   ├── Run validate_spec_syntax
   ├── Run run_trace_validation on failing trace
   └── Run run_trace_validation_parallel on other traces for regression
```

### For Abstraction Gaps

```
1. Identify Error Type
   └── Confirm it's an abstraction gap (spec is correct but at different level)

2. Understand the Gap
   ├── What does the spec model?
   ├── What does the system do?
   └── Why is there a gap?

3. Read System Code
   ├── Understand the system's actual behavior
   └── Identify what creates the gap

4. Judge: Does This Gap Matter for Bug Finding?
   ├── Review the modeling brief / bug report for modeling goals
   ├── YES (matters) → modify spec logic to support the behavior
   └── NO (cosmetic) → modify trace comparison logic to tolerate it

5. Apply Fix and Verify
```

---

## Summary

| Error Type | Fix Location | Action |
|------------|--------------|--------|
| Inconsistency Error | Base spec (preferred) | Fix spec to match system, document evidence |
| Abstraction Gap | Depends on modeling goals | Judge if gap matters for bug finding, then choose strategy |
| Harness Error | Harness | Fix the capture, collect the trace again |
| Code Defect | Base spec + invariant | Model the real behavior, state the promise as an invariant, report the finding |

**Remember:**
- Always identify error type first
- For inconsistency errors: read system code, fix spec
- For abstraction gaps: judge based on modeling goals, then choose strategy
__SPECULAR_FILE_END__
cat > 'skills/tla-trace-workflow/references/validation.md' <<'__SPECULAR_FILE_END__'
# Phase 1: Trace Validation

This document provides detailed guidance for the validation phase.

## Overview

`run_trace_validation` runs TLC directly (without debugger) to validate a trace against a TLA+ specification. It provides concise, actionable feedback.

**Always start here.** This is faster than debugging and tells you exactly where validation failed.

## Tool Parameters

| Parameter | Required | Description |
|-----------|----------|-------------|
| `spec_file` | Yes | TLA+ spec file name (e.g., `Traceetcdraft.tla`) |
| `config_file` | Yes | TLC config file name (e.g., `Traceetcdraft.cfg`) |
| `trace_file` | Yes | Trace file path (relative to work_dir or absolute) |
| `work_dir` | Yes | Working directory (absolute path) |
| `timeout` | No | Timeout in seconds (default: 300) |
| `tla_jar` | No | Path to tla2tools.jar (auto-detected) |
| `community_jar` | No | Path to CommunityModules-deps.jar (auto-detected) |
| `include_last_state` | No | Include full last matched state in output (default: false). Rarely needed since it's the last successful match before failure. |

## Response Types

### 1. Success

```json
{
  "status": "success",
  "states_generated": 40,
  "message": "Trace validation passed"
}
```

**Action:** Done. The trace is valid.

### 2. Trace Mismatch

```json
{
  "status": "trace_mismatch",
  "last_state_number": 112,
  "failed_trace_line": 107,
  "states_generated": 116,
  "suggestion": "Trace validation failed at trace line 107. Use run_trace_debugging with breakpoint condition 'TLCGet(\"level\") = 112' to debug."
}
```

**Key fields:**
- `failed_trace_line`: The `l` value - the trace line that failed validation
- `last_state_number`: Use this for breakpoint condition
- `suggestion`: Ready-to-use debugging instruction

**Note:** Set `include_last_state=true` to include full `last_state` content (all variable values). This is rarely needed since it's the last successful match, not the failure point.

**Important:** `last_state_number` and `failed_trace_line` may differ because TLC can generate multiple states for the same trace line (e.g., when processing pending messages).

**Action:** Proceed to Phase 2 (Debugging).

**No initial state.** When `TraceInit` admits no state, TLC has nothing to check and reports no error. The tool returns a mismatch at line 0 instead:

```json
{
  "status": "trace_mismatch",
  "failed_trace_line": 0,
  "last_state_number": 0,
  "states_generated": 0,
  "suggestion": "TLC found no initial state, so no trace event was checked. Compare TraceInit, and the constants and assumptions the trace spec reads from the trace, with the start of the trace."
}
```

**Action:** Fix `TraceInit` (or the trace's first lines) so the starting state of the trace is an initial state; there is no state to set a breakpoint on.

### 3. Error

```json
{
  "status": "error",
  "message": "TLC reported an error",
  "raw_output": "... full TLC output ..."
}
```

**Action:** Check `raw_output` for error details. Common causes:
- Syntax error → Use `validate_spec_syntax` to check
- Missing file → Verify paths
- Configuration error → Check .cfg file

## Usage Examples

### Basic Validation

```python
result = run_trace_validation(
    spec_file="Traceetcdraft.tla",
    config_file="Traceetcdraft.cfg",
    trace_file="../traces/basic.ndjson",
    work_dir="/path/to/spec"
)
```

### With Custom Timeout (for long traces)

```python
result = run_trace_validation(
    spec_file="Traceetcdraft.tla",
    config_file="Traceetcdraft.cfg",
    trace_file="../traces/long_trace.ndjson",
    work_dir="/path/to/spec",
    timeout=600  # 10 minutes
)
```

## After Validation Fails

### Step 1: Understand the Failure

From the `trace_mismatch` response:
1. Note `failed_trace_line` - this is which line in the trace file failed
2. Note `last_state_number` - use this for breakpoint conditions
3. Use `suggestion` to proceed to debugging

### Step 2: Check the Trace File

```bash
# View the failing line (e.g., line 107)
sed -n '107p' trace.ndjson | jq .

# View context (5 lines before and after)
sed -n '102,112p' trace.ndjson | jq -c .
```

Or use `get_trace_info` tool:

```python
info = get_trace_info(trace_file="/path/to/trace.ndjson")
# Returns: line_count, file_size_bytes, first_lines, last_lines
```

**Understand:**
- What event is this line? (SendAppendEntriesRequest, Commit, etc.)
- Which nodes are involved? (from, to)
- What are the key parameters? (index, entries, term)

### Step 3: Use the Suggestion

The `suggestion` field tells you exactly how to proceed:

```
"Trace validation failed at trace line 107. Use run_trace_debugging
with breakpoint condition 'TLCGet(\"level\") = 112' to debug."
```

Use this condition for all breakpoints in Phase 2.

### Step 4: Proceed to Phase 2

Go to `references/debugging.md` for detailed debugging methodology.

## Syntax Check

If `status == "error"` with syntax errors:

```python
result = validate_spec_syntax(
    spec_file="Traceetcdraft.tla",
    config_file="Traceetcdraft.cfg",
    work_dir="/path/to/spec"
)

if result["syntax_valid"]:
    print("Syntax is OK, error is something else")
else:
    print("Syntax errors found:")
    for error in result["errors"]:
        print(f"  {error}")
```

## Common Issues

### Timeout

Increase timeout for long traces:

```python
result = run_trace_validation(
    ...,
    timeout=600  # Increase from default 300
)
```

### JAR Files Not Found

Specify paths explicitly:

```python
result = run_trace_validation(
    ...,
    tla_jar="/path/to/tla2tools.jar",
    community_jar="/path/to/CommunityModules-deps.jar"
)
```

### Trace File Issues

Use `get_trace_info` to verify:

```python
info = get_trace_info(trace_file="/path/to/trace.ndjson")
print(f"Trace has {info['line_count']} lines")
print(f"First line: {info['first_lines'][0]}")
```

## Category B (Concurrent/Lock-Free) Differences

For Category B systems (DPDK, arc-swap, libomp, crossbeam-epoch), trace validation works differently:

### Trace Format
- Input is a **preprocessed JSON** file (not raw NDJSON) with per-thread arrays and compressed timestamps
- Preprocessor merges per-thread files and compresses rdtsc timestamps to dense integers
- Run the preprocessor before validation (see `harness-generation` skill's `concurrent-timebox-guide.md`)

### Validation Behavior
- TLC explores **multiple interleavings** of concurrent events (overlapping `[start, end]` intervals)
- A trace mismatch at one interleaving doesn't mean failure — TLC tries all viable orderings
- Validation fails only if **no** interleaving can fully consume all events
- Expect **higher state counts** than Category A (branching at each overlap point)
- **Longer TLC runtimes** are normal — the search space is inherently larger

### Debugging Differences
- `failed_trace_line` may not be meaningful in the same way — failure could be at different points across different interleavings
- State mismatches may indicate TLC is exploring a non-real interleaving (normal pruning)
- If validation fails, check: (1) are intervals too wide (creating too much apparent concurrency)? (2) is state captured at the wrong time? (3) is a silent action missing?

### Timeout Considerations
- Category B traces may need longer timeouts (600-1200s) due to interleaving search
- Short traces (50-300 events) are strongly recommended to keep search tractable

## Best Practices

1. **Always start with `run_trace_validation`** - It's faster and gives you the exact failure point
2. **Use the `suggestion` field** - It provides ready-to-use debugging instructions
3. **Check the trace file** - Understand what event failed before debugging
4. **Proceed to debugging** - Use `run_trace_debugging` to inspect variable values at failure point
5. **Check `Trace.cfg` has `PROPERTIES TraceMatched`** before your first run — without it, `success` is a false positive.
6. **(Category B) Use short traces** - 50-300 events per trace, run many traces for coverage

## Decision Tree

```
run_trace_validation
    │
    ├─ status == "success"
    │      └─ Done! Trace is valid.
    │
    ├─ status == "trace_mismatch"
    │      ├─ Note failed_trace_line and last_state_number
    │      ├─ Check trace file at failed_trace_line
    │      └─ Proceed to Phase 2 (debugging.md)
    │
    └─ status == "error"
           ├─ Check raw_output for details
           ├─ If syntax error → use validate_spec_syntax
           ├─ If file not found → verify paths
           └─ Fix error and retry validation
```
__SPECULAR_FILE_END__
cat > 'skills/validation-workflow/SKILL.md' <<'__SPECULAR_FILE_END__'
---
name: validation-workflow
description: "TLA+ Verification workflow (orchestration). Use when: running the full verification loop — iterating between trace validation and model checking until both pass, ensuring spec faithfully models the system."
---

Read `guide.md` for the full workflow methodology.
__SPECULAR_FILE_END__
cat > 'skills/validation-workflow/examples/cometbft-bug-report.md' <<'__SPECULAR_FILE_END__'
# CometBFT Bug Hunting Report

## Summary

- Hypotheses tested: 10 (MC-1 through MC-10)
- Bugs found: 2
- Known bugs reproduced: 2 (B1/#5204, B6/#1431)
- Not reproduced: 8 (3 infeasible without spec extension, 5 hold within tested bounds)

### Model Checking Coverage

| Config | Mode | States | Traces | Invariants | Result |
|--------|------|--------|--------|------------|--------|
| MC_ve_ultra.cfg | BFS | 26.2M | - | ElectionSafety, Validity, VELivenessInv | **VELivenessInv violated** |
| MC_ve.cfg | BFS | 58.5M | - | ElectionSafety, Validity, VELivenessInv + structural | **VELivenessInv violated** (23 states) |
| MC_liveness.cfg | BFS | 889K | - | 16 safety + 4 temporal | **NilPrecommitAdvance violated** (15 states) |
| MC.cfg | BFS | 793M | - | 16 safety + 3 temporal (deadlock off) | All hold |
| MC.cfg | Simulation | 66K | 523 | 16 safety + 3 temporal | All hold |
| MC_safety_extended.cfg | Simulation (4 servers) | 152M | 490K | 18 safety | All hold |
| MC_hunt_crash_ve.cfg | Simulation | 1.9K | 14 | 18 safety + VE + crash recovery | All hold (deadlock = Bug #2) |
| MC_hunt_ve_crash_targeted.cfg | BFS | 366M | - | ElectionSafety, VELivenessInv, VEConsistency, CrashRecoveryConsistency + 6 | All hold |
| MC.cfg (inv_log Run#1) | Simulation | 19.6M | 246K | 16 safety + 3 temporal | All hold |

### Trace Validation Coverage

| Trace | States | Result |
|-------|--------|--------|
| basic_consensus_mapped.ndjson | 829 | Pass |
| lock_and_relock_mapped.ndjson | 1,483 | Pass |
| timeout_propose_mapped.ndjson | 27,407 | Pass |
| two_heights_mapped.ndjson | 1,676 | Pass |

---

## Bugs Found

### Bug #1: Vote Extension Deadlock (B1 / Issue #5204)

- **Hypothesis**: MC-1
- **Scenario**: Scenario 1 (Vote Extensions)
- **Severity**: Critical
- **Status**: Known (issue #5204, OPEN, unfixed)
- **Invariant violated**: `VELivenessInv`
- **Counterexample**: 22 states (file: `counterexample_MC1_VEDeadlock.out`)

#### Trace Summary

The counterexample demonstrates a consensus deadlock caused by the proposer skipping vote extension self-verification:

| State | Action | Key Change |
|-------|--------|------------|
| 1 | Initial | s2 has `InvalidVE` (pre-injected) |
| 2-3 | s2 enters round 0, proposes v1 | s2 is proposer for (h=1, r=0) |
| 4 | s2 prevotes v1 | s2 sends prevotes |
| 5-9 | s1, s3 enter round, receive proposal + prevotes | All servers have proposal for v1 |
| 10-13 | s1, s3 prevote v1, deliver prevotes | All see 3/3 prevotes for v1 (polka) |
| 14-15 | s3, s1 precommit v1 (NewLockPolka) | s1, s3 lock on v1, send precommits with `ValidVE` |
| 16-19 | s2 receives s3's precommit (ValidVE, accepted); s2 precommits v1 with `InvalidVE` | s2 sends precommits with `InvalidVE` to s1, s3 |
| 20-21 | s2 receives s1's precommit (ValidVE, accepted) | s2 now has 3/3 precommits: self(no VE check) + s1(ValidVE) + s3(ValidVE) |
| **22** | **s2 commits v1** | **`decision[s2][1] = v1`, but s1 and s3 still have only 1/3 precommits** |

#### Violation State (State 22)

```
decision = (s1 :> <<Nil, Nil>> @@ s2 :> <<v1, Nil>> @@ s3 :> <<Nil, Nil>>)
precommits[s1][0] = (s1 :> v1 @@ s2 :> Nil @@ s3 :> Nil)   \* 1/3 - NOT quorum
precommits[s2][0] = (s1 :> v1 @@ s2 :> v1 @@ s3 :> v1)     \* 3/3 - quorum (self-skip!)
precommits[s3][0] = (s1 :> Nil @@ s2 :> Nil @@ s3 :> v1)    \* 1/3 - NOT quorum
```

- s2 committed because it counted its own precommit (proposer self-verification skip) plus 2 valid precommits from s1, s3
- s1 and s3 will **never** reach quorum: s2's precommits carry `InvalidVE` and are **dropped** by the VE verification check in `ReceivePrecommit` (state.go:2331-2333)
- Even in subsequent rounds, s2 has advanced to height 2 and its height-1 messages are ignored

#### Root Cause

**Implementation code**: `state.go:2196-2244` (vote extension verification)

The proposer skips `VerifyVoteExtension` on its own precommit vote. When the proposer has an invalid vote extension:

1. **Proposer's view** (`state.go:2413-2423`): Signs precommit with its VE. Self-vote is always accepted (no VE check). Receives others' precommits with `ValidVE` → counts them. Reaches 3/3 → commits.

2. **Others' view** (`state.go:2196-2244`, `state.go:2331-2333`): Receive proposer's precommit, run `VerifyVoteExtension`. VE is invalid → `tryAddVote` returns false → vote is NOT added to vote set. Only see 2/3 precommits → below quorum threshold (need >2/3) → cannot commit.

3. **Permanent deadlock**: Proposer advances to next height. Non-proposer servers are stuck at the old height forever, unable to reach quorum because the proposer's votes are always invalid.

#### Affected Code

- `state.go:2196-2244`: `VerifyVoteExtension` — proposer self-verification skip
- `state.go:2331-2333`: `tryAddVote` — drops votes with invalid VEs
- `state.go:2413-2423`: `signAddVote` — signs precommit with VE (no self-check)
- `execution.go:364-384`: `VerifyVoteExtension` RPC — only receives hash+height+address, not full block context

#### Recommendation

Remove the proposer self-verification skip. All precommit votes, including the proposer's own, should pass `VerifyVoteExtension`. Alternatively, ensure the proposer's VE is always valid before signing.

---

### Bug #2: Nil Precommit Advance Requires Timeout (B6 / Issue #1431)

- **Hypothesis**: MC-3
- **Scenario**: Scenario 2 (Liveness / Round Progression)
- **Severity**: High
- **Status**: Known (issue #1431, OPEN)
- **Property violated**: `NilPrecommitAdvance` (temporal, leads-to)
- **Counterexample**: 16 states (file: `counterexample_MC3_NilPrecommitAdvance.out`)

#### Trace Summary

The counterexample demonstrates that after +2/3 nil precommits, the system cannot advance without an explicit timeout:

| State | Action | Key Change |
|-------|--------|------------|
| 1 | Initial | All servers at StepNewHeight, no VE faults |
| 2-5 | s1: EnterNewRound → EnterPropose → EnterPrevote (NilVote) → EnterPrecommitNoPolka (NilVote) | s1 prevotes nil (no proposal received), precommits nil (no polka) |
| 6-8 | s2: EnterNewRound → EnterPrevote (NilVote) → EnterPrecommitNoPolka (NilVote) | s2 also prevotes and precommits nil |
| 9-13 | Message delivery, s3: EnterNewRound → EnterPrevote (NilVote) → EnterPrecommitNoPolka (NilVote) | s3 also prevotes and precommits nil |
| 14-15 | Message delivery | s1 sees 3/3 nil precommits: `{s1:NilVote, s2:NilVote, s3:NilVote}` |
| **16** | **Stuttering** | **System halts — no further progress without timeout** |

#### Violation State (State 15)

```
step = (s1 :> "StepPrecommit" @@ s2 :> "StepPrecommit" @@ s3 :> "StepPrecommit")
precommits[s1][0] = (s1 :> NilVote @@ s2 :> NilVote @@ s3 :> NilVote)  \* 3/3 nil
timeoutScheduled[s1] = {"propose"}  \* Only propose timeout, no precommitWait
```

- `HasPrecommitQuorum(s1, 0, NilVote) = TRUE` — s1 sees +2/3 nil precommits
- But `NilPrecommitAdvance` requires `round[s1] > 0 \/ decision[s1][1] /= Nil` to eventually hold
- The system **stutters**: without a `precommitWait` timeout firing, there is no mechanism to advance to round 1
- The spec correctly models the implementation: advancement requires `EnterPrecommitWait` → `HandleTimeoutPrecommit`

#### Root Cause

**Implementation code**: `state.go:1584-1610` (`enterPrecommitWait`) and `state.go:1018-1022` (precommit timeout handler)

The Tendermint/CometBFT implementation does NOT detect +2/3 nil precommits as a special case for immediate round advancement. Instead, it follows the general path:

1. `enterPrecommitWait` (`state.go:1593-1598`): Requires `HasTwoThirdsAny` to schedule `timeout_precommit`
2. `handleTimeout` (`state.go:1018-1022`): Only fires after `timeout_precommit` expires
3. `enterNewRound` (`state.go:1066`): Advances to next round

The correct behavior (per Tendermint paper) would be to immediately advance to the next round when +2/3 nil precommits are observed, without waiting for the timeout. This adds unnecessary latency to rounds where no block can be committed.

#### Affected Code

- `state.go:1584-1610`: `enterPrecommitWait` — schedules timeout instead of immediate advance
- `state.go:1018-1022`: `handleTimeout` — waits for timeout_precommit to expire
- `state.go:2348-2374`: `addVote` precommit handler — checks `HasTwoThirdsAny` but doesn't check for nil quorum specifically

#### Recommendation

Add a fast path: when +2/3 nil precommits are observed (not just +2/3 "any"), immediately call `enterNewRound(height, round+1)` without scheduling `timeout_precommit`. This preserves the timeout path as a fallback while enabling faster round progression in the common nil-precommit case.

---

## Spec Fixes Applied During Bug Hunting

### Fix 1: NilVote Encoding (Case B — Spec Bug)

**Problem**: The spec used `Nil` for both "not yet voted" and "voted nil" in the prevote/precommit arrays. This made `HasPrecommitTwoThirdsAny` (which checks `/= Nil`) unable to detect nil precommits, causing spurious deadlocks unrelated to the VE bug.

**Fix**: Added `CONSTANT NilVote` to distinguish "voted nil" from "not voted yet":
- `prevotes[i][r][j] = Nil` → server j has not prevoted (from i's perspective)
- `prevotes[i][r][j] = NilVote` → server j prevoted nil
- `precommits[i][r][j] = NilVote` → server j precommitted nil

Updated all nil-vote assignments in: `EnterPrevote`, `HandleTimeoutPropose`, `EnterPrecommitNoPolka`, `EnterPrecommitNilPolka`, `EnterPrecommitUnknownPolka`, quorum checks, temporal properties, and all `.cfg` files.

### Fix 2: ReceivePrecommit VE Verification (Case B — Spec Modeling)

**Problem**: The original spec's `ReceivePrecommit` always added precommit votes regardless of VE verification result. The real implementation drops votes with invalid VEs (`state.go:2331-2333`).

**Fix**: Updated `ReceivePrecommit` to drop precommits when `m.ve /= ValidVE` (for non-self, non-nil precommits). This accurately models the implementation's `tryAddVote` behavior and is required for the VE deadlock (MC-1) to manifest.

### Fix 3: VEConsistency Invariant (Enhancement)

Replaced the placeholder `TRUE` body of `VEConsistency` with a meaningful check: every non-self precommit in a quorum must have been VE-verified as valid. This invariant holds because Fix 2 ensures only valid-VE votes are added.

### Fix 4: CrashRecoveryConsistency Invariant (Case A — Invariant Bug)

**Problem**: The invariant used `\A v \in Values \cup {Nil} : prevotes[s][r][s] = v \/ v = Nil` which requires the prevote to equal ALL values simultaneously — unsatisfiable when `|Values| > 1`. Also did not account for `NilVote` constant.

**Fix**: Rewrote to check that all cast prevotes and precommits are legitimate values (`\in Values \cup {NilVote}`). Verified with 366M states (BFS, MC_hunt_ve_crash_targeted.cfg) — invariant holds.

---

## Not Reproduced

| ID | Hypothesis | States Checked | Notes |
|----|-----------|----------------|-------|
| MC-2 | Late precommits during timeout_commit have unverified VEs | N/A | **Not testable**: Spec does not model `timeout_commit` or `LastCommit` reuse across heights. Would require extending the spec with a cross-height vote propagation model. Corresponds to B15/#2361. |
| MC-4 | Prevotes arriving before proposal under Byzantine strategy | 152M (4-server sim) + 66K (3-server sim) | No specific invariant violation. The spec already handles async message delivery correctly. Prevotes before proposals simply result in nil prevotes (timeout path), which is the expected behavior. |
| MC-5 | Crash between privval signing and WAL WriteSync | N/A | **Not testable**: Spec's `signAddVote` is atomic (sign + WAL write + send in one action). Reproducing this requires splitting into sub-steps with crash points between them. |
| MC-6 | Crash after Commit but before evpool.Update | N/A | **Not testable**: Evidence lifecycle in the spec is trivial (single-step add/commit). The real implementation's multi-step evidence processing is not modeled. |
| MC-7 | POLRound >= Round in proposal | 152M + 66K + 19.6M | `POLRoundValidity` holds. The spec's `EnterPropose` correctly sets `polRound < round` (from `validRound`). All 5 enterPrecommit paths preserve locking invariant. |
| MC-8 | All 5 enterPrecommit paths preserve locking invariant | 152M + 66K + 19.6M | `LockSafety` holds across all configurations including 4-server, MaxRound=3. The 5 precommit paths (NoPolka, NilPolka, RelockPolka, NewLockPolka, UnknownPolka) correctly maintain lock consistency. |
| MC-9 | Crash after block save but before EndHeightMessage | N/A | **Not testable**: Same as MC-5 — `FinalizeCommit` is atomic in the spec. Would need sub-step crash modeling. |
| MC-10 | Round skip on +2/3 any precommits with concurrent height advance | 152M + 66K + 19.6M | `ElectionSafety` holds. The round-skip mechanism (`RoundSkipPrecommit`) correctly handles concurrent height advances. No safety violation found even with 4 servers and MaxRound=3. |
__SPECULAR_FILE_END__
cat > 'skills/validation-workflow/examples/libgomp-bug-report.md' <<'__SPECULAR_FILE_END__'
# libgomp Bug Report

## Summary

- **Target**: GCC's libgomp OpenMP runtime (bugs affect stock GCC, not specific to any patch)
- **Bugs found**: 2
  - Bug #28: BAR_CANCELLED overwrite in `gomp_barrier_handle_tasks` (NVIDIA flat barrier patch)
  - Bug #29: Missing BAR_TASK_PENDING in `omp_fulfill_event` unshackled thread path (stock GCC, all versions since GCC 11)
- **Legitimate reproduction**: Yes (standard OpenMP 5.0 API only, zero invasiveness)

### Model Checking Coverage

| Config | Mode | States | Result |
|--------|------|--------|--------|
| MC.cfg | BFS | 434K | All 5 invariants hold |
| MC_hunt_cross_cancel_task.cfg | BFS | ~22K | **BarrierSafety violated** |
| MC_stress.cfg | BFS | 434K | All hold |
| MC_hunt_scenario1.cfg | BFS | ~15K | All hold |
| MC_hunt_scenario2.cfg | BFS | ~18K | All hold |
| MC_hunt_scenario3.cfg | BFS | ~12K | All hold |
| MC_hunt_scenario4.cfg | BFS | ~20K | All hold |
| MC_hunt_detach_deadlock.cfg | BFS | 492 | **DetachFulfillNoDeadlock violated** |

---

## Bug #28: BAR_CANCELLED Overwrite in gomp_barrier_handle_tasks

- **Severity**: Medium (code defect; checking builds: assertion failure at bar.c:521; production builds: no observable impact due to `team_cancelled` fallback)
- **Status**: Not yet reported upstream
- **Root cause**: `gomp_increment_gen` unconditionally strips all flag bits including BAR_CANCELLED

### Root Cause

In `config/linux/bar.h`, `gomp_increment_gen` computes the new barrier generation:

```c
static unsigned gomp_increment_gen(gomp_barrier_state_t gen, unsigned increment)
{
    unsigned gens = (gen & BAR_BOTH_GENS_MASK);  // strips ALL flags (bits 0-5)
    switch (increment) {
    case BAR_CANCEL_INCR:
        return BAR_INCREMENT_CANCEL(gens);
    case BAR_HOLDING_SECONDARIES:
        return gens | BAR_HOLDING_SECONDARIES;   // BAR_CANCELLED lost!
    // ...
    }
}
```

`BAR_BOTH_GENS_MASK` covers bits 6+ (generation counters). Bits 0-5 are flags:
- Bit 0: BAR_WAS_LAST
- Bit 1: BAR_WAITING_FOR_TASK
- Bit 2: **BAR_CANCELLED**
- Bit 3: BAR_TASK_PENDING
- Bit 5: BAR_HOLDING_SECONDARIES

`gomp_increment_gen` strips ALL of them, then only restores the increment-specific flag. BAR_CANCELLED is never preserved.

`gomp_team_barrier_done` calls `gomp_increment_gen` and performs an `__atomic_store_n` on `bar->generation`, unconditionally overwriting any BAR_CANCELLED that was set by `gomp_team_barrier_cancel`.

There are two call sites in `gomp_barrier_handle_tasks` (task.c) that trigger this:

1. **Line 1612-1614**: Primary enters handle_tasks, task_count is already 0
2. **Line 1648-1667**: All tasks finished/cancelled during the while(1) loop

Neither site checks BAR_CANCELLED before calling `gomp_team_barrier_done`.

### Trigger Path: Final Barrier (Legitimate OpenMP)

**File**: `repro/final_barrier_cancel_task.c`

This path uses only standard OpenMP constructs:

```
1. Thread 0 creates 500 deferred tasks (#pragma omp task)
2. Threads 0,2,3 reach implicit barrier at end of parallel region
3. Primary enters handle_tasks(BAR_HOLDING_SECONDARIES), starts executing tasks
4. Thread 1 issues #pragma omp cancel parallel (after 5ms delay)
   → gomp_team_barrier_cancel sets BAR_CANCELLED on bar->generation
5. Subsequent gomp_task_run_pre calls see BAR_CANCELLED → cancel remaining tasks
6. task_count drops to 0
7. gomp_team_barrier_done(state, BAR_HOLDING_SECONDARIES)
   → gomp_increment_gen strips BAR_CANCELLED
   → atomic_store overwrites bar->generation → BAR_CANCELLED LOST
```

**Consequences** (final barrier path):
- Checking builds (`_LIBGOMP_CHECKING_=1`): Assertion at bar.c:521 fires → abort
- Non-checking builds: BAR_CANCELLED inconsistency in bar->generation, but `team_cancelled` (independent field) handles cleanup correctly. Limited observable impact.

### Why NVIDIA's Tests Miss This

NVIDIA has three cancel-parallel tests in the testsuite:

| Test | Has cancel? | Has tasks? | Has final barrier + tasks? |
|------|-------------|------------|---------------------------|
| cancel-parallel-1.c | Yes | No | No |
| cancel-parallel-2.c | Yes | Yes | Tasks pending at explicit barrier, but `gomp_team_barrier_wait_cancel` returns early (line 860-861) before entering handle_tasks |
| cancel-parallel-3.c | Yes | No | Cancel during final barrier, but no tasks → handle_tasks not called |

The bug requires **cancel + pending tasks + handle_tasks at a barrier** — a combination none of their tests exercise.

NVIDIA's own comment at bar.c:526-533 acknowledges that BAR_CANCELLED can be set during the final barrier (the cancel-parallel-3.c scenario), but the interaction with handle_tasks was not tested.

### Suggested Fix

Option A — Preserve BAR_CANCELLED in `gomp_increment_gen`:
```c
case BAR_HOLDING_SECONDARIES:
    return gens | BAR_HOLDING_SECONDARIES | (gen & BAR_CANCELLED);
```

Option B — Check BAR_CANCELLED before calling `gomp_team_barrier_done` in handle_tasks:
```c
if (team->task_count == 0
    && gomp_team_barrier_waiting_for_tasks (&team->barrier))
{
    if (gomp_team_barrier_cancelled (&team->barrier))
        /* handle cancellation instead of overwriting */;
    gomp_team_barrier_done (&team->barrier, state, increment);
    ...
}
```

Option A is simpler and fixes the root cause for all barrier types at once.

### TLA+ Model

The bug was discovered through TLA+ model checking of the flat barrier protocol. The specification models:
- 4 threads, 4 barriers, 2 tasks, 3 cancellations
- Barrier lifecycle: arrival → ensure_last → handle_tasks → barrier_done
- Cancel semantics: BAR_CANCELLED flag set via atomic fetch_or
- Task scheduling: dequeue, execute, cancel interactions

Key invariant violated: `BarrierSafety` — asserts that no secondary thread proceeds past the barrier before all secondaries have arrived (`threadGen` ordering). The violation is indirect: `PrimaryHandleTaskLast` completes the barrier (increments generation) without checking BAR_CANCELLED, causing a split-brain where one secondary sees the cancel (undoes its arrival) while another sees the generation increment (passes normally). This creates inconsistent `threadGen` values among secondaries at "done".

Note: The model found this violation on the cancel barrier path (`BAR_CANCEL_INCR`). Investigation of the real code shows this path is blocked in practice by an early return at bar.c:860-861. However, the same root cause (`gomp_increment_gen` stripping BAR_CANCELLED) is reachable via the final barrier path (`BAR_HOLDING_SECONDARIES`), where it triggers the checking assertion at bar.c:521-534.

---

## Bug #29: Missing BAR_TASK_PENDING in omp_fulfill_event (Deadlock)

- **Severity**: Critical (deterministic deadlock in production builds)
- **Affects**: All GCC versions since 11 (commit d656bfda, Feb 2021). Unfixed in GCC trunk as of March 2026.
- **Affects all barrier implementations**: centralized (Linux), flat (NVIDIA patch), POSIX — all use identical BAR_TASK_PENDING gating
- **Status**: Reported upstream — https://gcc.gnu.org/bugzilla/show_bug.cgi?id=124620
- **Root cause**: `omp_fulfill_event` from unshackled thread wakes a barrier thread without setting BAR_TASK_PENDING

### Root Cause

In `libgomp/task.c`, the `omp_fulfill_event` function has two wake paths:

**Path 1 — dependent tasks exist (`new_tasks > 0`)**: Correctly sets BAR_TASK_PENDING before waking (fixed in [commit ba886d0c](https://github.com/gcc-mirror/gcc/commit/ba886d0c488ebea2eb2df95c2069a3e207704dac), May 2021):
```c
if (new_tasks > 0)
  {
    gomp_team_barrier_set_task_pending (&team->barrier);  // ← correct
    do_wake = team->nthreads - team->task_running_count;
  }
```

**Path 2 — no dependent tasks, unshackled thread (`!shackled_thread_p`)**: Only wakes, does NOT set BAR_TASK_PENDING (introduced in [commit d656bfda](https://github.com/gcc-mirror/gcc/commit/d656bfda2d8316627d0bbb18b10954e6aaf3c88c), Feb 2021):
```c
if (!shackled_thread_p
    && !do_wake
    && team->task_detach_count == 0
    && gomp_team_barrier_waiting_for_tasks (&team->barrier))
  do_wake = 1;  // ← BUG: no gomp_team_barrier_set_task_pending
```

### Why This Causes Deadlock

The barrier wait loop (same pattern in all 3 barrier implementations) uses BAR_TASK_PENDING as the **sole gate** for entering `gomp_barrier_handle_tasks`:

```c
// config/linux/bar.c (centralized barrier, lines 113-125):
do {
    do_wait ((int *) &bar->generation, generation);
    gen = __atomic_load_n (&bar->generation, MEMMODEL_ACQUIRE);
    if (__builtin_expect (gen & BAR_TASK_PENDING, 0))  // ← gate
        gomp_barrier_handle_tasks (state);
    generation |= gen & BAR_WAITING_FOR_TASK;
} while (!gomp_barrier_state_is_incremented (gen, state));
```

`gomp_barrier_handle_tasks` is not just "run tasks" — it is also responsible for calling `gomp_team_barrier_done` when `task_count == 0`, which is the **only** path to complete a barrier when tasks are involved.

The deadlock sequence:
1. Detached task body completes → task becomes `GOMP_TASK_DETACHED`, `task_count > 0`
2. All team threads enter barrier wait loop, see no tasks to run, enter `futex_wait`
3. External thread calls `omp_fulfill_event` → `task_count` drops to 0
4. `gomp_team_barrier_wake` wakes one thread via `futex_wake`
5. **BUG**: BAR_TASK_PENDING is NOT set, so `bar->generation` is unchanged
6. Woken thread loads `bar->generation`, sees no change, loops back to `futex_wait`
7. **DEADLOCK** — no thread ever calls `gomp_team_barrier_done`

Key insight: `futex_wake` only wakes threads from `futex_wait`; it does **not** change `bar->generation`. Without BAR_TASK_PENDING modifying `bar->generation`, the wake is a no-op from the woken thread's perspective.

### Reproduction

**File**: `repro/detach_fulfill_deadlock.c`

The reproduction is **100% non-invasive** — uses only standard OpenMP 5.0 `detach` clause and POSIX `pthread_create`. Its structure is nearly identical to GCC's own test case `task-detach-13.c` ([commit ba886d0c](https://github.com/gcc-mirror/gcc/commit/ba886d0c488ebea2eb2df95c2069a3e207704dac)), except without `depend` clauses (to trigger the `new_tasks == 0` path).

```bash
gcc -fopenmp -O2 -lpthread -o detach_repro detach_fulfill_deadlock.c

# Deadlocks with any GCC (system or NVIDIA-patched):
timeout 5 ./detach_repro
echo $?  # 124 = deadlock

# Succeeds with patched libgomp:
timeout 5 LD_LIBRARY_PATH=/path/to/patched/.libs ./detach_repro
echo $?  # 0 = success
```

**Tested**: 5/5 deadlock (unpatched) vs 5/5 success (patched), using identical source/compiler/flags builds differing only by the one-line fix.

### Suggested Fix

Add `gomp_team_barrier_set_task_pending` before `do_wake = 1` in the unshackled thread path:

```c
if (!shackled_thread_p
    && !do_wake
    && team->task_detach_count == 0
    && gomp_team_barrier_waiting_for_tasks (&team->barrier))
  {
    gomp_team_barrier_set_task_pending (&team->barrier);
    do_wake = 1;
  }
```

This is the same pattern used in:
- The `new_tasks > 0` path (task.c, same function, 3 lines above)
- `gomp_target_task_completion` (task.c:835)

### Patch

See `repro/patches/bug29-fulfill-event-set-task-pending.patch`

### TLA+ Model

The bug was discovered through TLA+ model checking. The specification extends the flat barrier model with detached task lifecycle:
- `ScheduleDetachTask`: models `#pragma omp task detach(ev)` — task enters the queue
- `DetachTaskBodyComplete`: task body finishes, task becomes `GOMP_TASK_DETACHED` (`taskDetachCount++`, `taskPending` cleared)
- `FulfillEvent`: external thread calls `omp_fulfill_event` — `taskCount--`, `taskDetachCount--`, but **`taskPending` stays unchanged** (the bug)
- `WaitingPrimaryCompleteBarrier`: primary re-enters `gomp_barrier_handle_tasks` from wait loop when `taskPending` is set

Key invariant violated: `DetachFulfillNoDeadlock` — asserts that the system never reaches a state where all threads are in the barrier wait loop (`pc[t] = "waiting"`), `taskCount = 0`, `waitingForTask = TRUE`, and `~taskPending`. This state is a deadlock because no thread will enter `gomp_barrier_handle_tasks` to call `gomp_team_barrier_done`.

The counterexample trace (13 states) shows the exact deadlock sequence:
1. Detach task scheduled → `taskCount=1`, `taskPending=TRUE`
2. All threads enter barrier, primary scans, all arrived
3. Primary enters `handle_tasks` (`waitingForTask=TRUE`)
4. Task body completes → `taskDetachCount=1`, `taskPending=FALSE` (queue empty)
5. Primary sees no runnable tasks, exits to wait loop (`pc[Primary]="waiting"`)
6. `FulfillEvent`: `taskCount→0`, but `taskPending` stays `FALSE`
7. **Deadlock**: all threads waiting, `taskCount=0`, `~taskPending` — invariant violated

Applying the fix (`taskPending' = TRUE` in `FulfillEvent`) eliminates the violation: TLC explores 662 states with no errors.

### Why This Bug Survived

1. **Test gap**: GCC's test `task-detach-13.c` uses `depend(out/in)` → triggers `new_tasks > 0` path (correctly fixed by ba886d0c). No test covers the `new_tasks == 0` + unshackled thread combination.
2. **Subtle mechanism**: The developer (Kwok Cheung Yeung) correctly identified the need for `do_wake = 1` but missed that `futex_wake` alone doesn't change `bar->generation`, making the wake invisible to the woken thread.
3. **Same-author oversight**: The `set_task_pending` fix (ba886d0c, May 2021) was applied 3 months after the original code (d656bfda, Feb 2021) but only to the `new_tasks > 0` path, not the symmetric `!shackled_thread_p` path.

---

## Reproduction Instructions

See `repro/README.md` for step-by-step reproduction instructions.
__SPECULAR_FILE_END__
cat > 'skills/validation-workflow/guide.md' <<'__SPECULAR_FILE_END__'
# TLA+ Verification Workflow (Orchestration)

Iteratively refine a TLA+ spec by alternating between trace validation and model checking until both pass, then hunt for real bugs using the converged spec. This ensures the spec faithfully models the system — covering all real behaviors while excluding illegal states — and then uses the trusted spec to find implementation bugs.

## Why Iteration is Necessary

- **Trace validation** ensures: spec covers all observed system behaviors (spec ⊇ system)
- **Model checking** ensures: spec doesn't allow illegal states (spec ⊆ legal states)

These pull in opposite directions. Fixing trace failures may loosen the spec (introducing illegal states). Fixing invariant violations may tighten the spec (breaking trace validation). Convergence happens when both pass simultaneously.

## Input

| Item | Description |
|------|-------------|
| Base spec | `base.tla` + `base.cfg` — core specification |
| Trace spec | `Trace.tla` + `Trace.cfg` — trace replay wrapper |
| MC spec | `MC.tla` + `MC.cfg` — model checking wrapper (standard + structural invariants) |
| Hunting configs | `MC_hunt_*.cfg` — Scenario-specific configs (for bug hunting) |
| Trace files | `.ndjson` files from instrumented test runs |
| Instrumentation spec | `instrumentation-spec.md` — maps spec actions to source code locations |
| Coverage audit | `harness/trace-coverage.md` — which model actions real executions cover |
| Run command | Command to launch TLC for model checking |

## Output

- Verified spec: all traces pass AND no invariant violations
- `harness/trace-coverage.md` brought up to date with the verified spec

### Required Artifacts

All artifacts are relative to `.specular-output/`:

| Artifact | Path | Description |
|----------|------|-------------|
| Changelog | `spec/changelog.md` | Unified record of all modifications across iterations (format below) |
| MC output | `spec/output/` | TLC model checking output files (counterexamples, statistics) |
| Bug report | `spec/bug-report.md` | Bug hunting results — produced after convergence (even if no bugs found) |
| Findings index | `spec/findings.json` | Machine-readable mirror of the bug report for per-finding orchestration (see `references/findings-json-format.md`) |

---

## Phase 0: Initialization

1. **Verify all files exist**: base spec, trace spec, MC spec, trace files, instrumentation-spec, hunting configs
2. **Read `instrumentation-spec.md`**: understand the mapping between spec actions and source code locations — you'll need this when analyzing failures and making fixes
3. **Read `harness/INSTRUMENTATION.md`**: understand how to adjust instrumentation if trace validation reveals capture timing or field issues
4. **Read `harness/trace-coverage.md`** and the harness-generation skill's `references/trace-coverage.md`: know which actions real executions cover and how coverage is counted. If the audit is missing, write it before validating
5. **Check `Trace.cfg` has `PROPERTIES TraceMatched`** (uncommented). If missing, add it — without it validation reports false positives.
6. **Create `spec/changelog.md`** (or open existing one)

---

## Phase 1: Trace Validation Round

**Goal**: Ensure all traces pass validation, and that they cover the model as `harness/trace-coverage.md` records.

**Delegate to sub-skill**: Follow the methodology in `../tla-trace-workflow/guide.md`.

**Steps**:
1. Run `run_trace_validation_parallel` on all trace files
2. For each failing trace: debug and fix following the trace workflow
3. After each fix, re-run `run_trace_validation_parallel` to check for regressions
4. Record each fix in `changelog.md` (see format below)
5. Continue until all traces pass
6. Recount coverage on the current spec and update `harness/trace-coverage.md`. A trace the spec no longer accepts covers nothing. If coverage is below the target, or a Scenario or `MC` ledger row has no trace reaching its trigger path, and no reason is recorded, add the scenario or the fault injection, collect the traces, and validate them
7. Do not reach "all traces pass" by dropping a trace, loosening a post-state comparison, or declaring an observable field unobservable

**When all traces pass and the audit is current**: proceed to Phase 2.

---

## Phase 2: Model Checking Round

**Goal**: Ensure no invariant violations in the spec's state space.

**Config**: Use **`MC.cfg` only** — standard safety + structural invariants. Do NOT use hunting configs (`MC_hunt_*.cfg`) in this phase; those are for bug hunting after convergence.

**Run duration**: 30 minutes per run. See `../tla-checking-workflow/guide.md` Phase 1 "Runtime Parameters" for worker, memory, and simulation depth settings.

**Delegate to sub-skill**: Follow the methodology in `../tla-checking-workflow/guide.md`.

**Steps**:
1. Launch TLC model checking with `MC.cfg`
2. Monitor for violations
3. For each violation: analyze counterexample, classify (Case A/B/C), and fix following the checking workflow
4. Record each fix in `changelog.md`
5. **Case C (real bug)**: record as `[bug]` in changelog, save TLC output to `spec/output/`, then **continue** model checking — do not stop convergence
6. After fixing Case A/B, restart model checking to verify fix and find more violations
7. Continue until model checking completes with no violations

**When model checking passes**: proceed to Phase 3.

---

## Phase 3: Convergence Check

**Decision logic**:

- If Phase 2 **modified the spec** → go back to Phase 1 (spec changes may break trace validation)
- If Phase 2 **did not modify the spec** (only invariant changes or no changes) → **converged**, proceed to Bug Hunting
- If Phase 1 **modified the spec** in a new round → Phase 2 must re-run after

**Tracking regressions**: If a trace that passed in a previous round now fails, mark it as `[regression]` in changelog. This is informational — handle it the same way as any other failure.

**Convergence**: Both phases pass in the same round with no spec modifications needed, and `harness/trace-coverage.md` describes this spec. The spec is now trusted. Proceed to Bug Hunting.

---

## Bug Hunting

**Precondition**: Spec has converged (Phase 3 passed). The spec is trusted to faithfully model the implementation.

**Goal**: Use the converged spec to find real implementation bugs via targeted model checking with hunting configs.

### BFS + Simulation Strategy

For each hunting config, alternate between BFS and simulation to maximize coverage:

1. **BFS first** (30 min) — check in TLC output whether it exhausted the state space, and the depth reached.
2. **If BFS did not exhaust the state space** — follow up with a **simulation run** (30 min) on the same config, with enough depth to reach the target interactions. Only an exhaustive BFS makes the simulation follow-up unnecessary.

**Do NOT shrink config bounds to make BFS go deeper.** Counter bounds (timeout limits, crash limits, etc.) directly control which bug-triggering executions are reachable. Reducing them to fit BFS eliminates the very interleavings where bugs hide. When BFS is too shallow, use simulation for depth — not tighter bounds.

### Liveness Configs

Safety hunting comes first. Run the `MC_hunt_<scenario>_live.cfg` configs after the safety configs, and keep all liveness runs together to no more than about 30% of the bug-hunting time and compute. This is a guideline, not a gate: a liveness run cut off by its budget is recorded as inconclusive, not as a blocker.

Liveness configs run BFS only, without the simulation follow-up, because simulation does not report most liveness violations. BFS has to finish before a liveness run can show that the property holds, so shrink constants unrelated to the property rather than the faults the property is about. A run without violation also needs a reachable premise (see "Check the result" in `spec_generation/references/liveness-pattern.md`). Read violations with the "Liveness Counterexamples" section of `tla-checking-workflow`.

### Defects Seen in Real Traces

A real trace can show the implementation breaking a promise before model checking does (the trace workflow's Code Defect case). Such a defect joins the findings through the model: the spec accepts what the code does, the promise is an invariant enabled in the hunt config for that Scenario, and the violation is reported with a TLC counterexample — from model checking, or from checking the invariant on that trace when model checking does not reach it in its run. It is then a model-checking finding like the others.

### Steps

1. Collect any `[bug]` entries already recorded in `changelog.md` during Phase 2 (Case C found during convergence) — these will be included in the final report
2. For each `MC_hunt_*.cfg`:
   - **Run 1 (BFS)**: Launch TLC model checking (30 min). Record whether it exhausted the state space, the depth, and the state count from output.
   - If violation found → **Case C** (real bug). Analyze counterexample: describe execution path, cross-reference with implementation code, identify root cause and affected code locations. Then keep exploring the same config: rerun with `-C` (TLC `-continue`), or disable that property or filter the known counterexample, keeping the other properties enabled.
   - If BFS did not exhaust the state space → **Run 2 (Simulation)**: Launch TLC simulation (30 min, `-S -n 999999999`) on the same config with enough depth to reach the target interactions. Skip this for liveness configs.
   - Save all TLC output to `spec/output/`
3. Produce `spec/bug-report.md` with all findings — **read `references/bug-report-format.md`** for the template
4. Produce `spec/findings.json` — a structured mirror of the same findings — **read `references/findings-json-format.md`** for the schema. Every `## Bug N` in the report gets exactly one entry; emit `"findings": []` (present, not missing) when no bugs are found.
5. If no bugs found across all configs: still write the report (state space coverage, diameter achieved per config, whether each liveness config's BFS finished, + "no violations found")

---

## changelog.md Format

Maintain a single `spec/changelog.md`. One line per fix, grouped by round.

```markdown
## Round N - Trace Validation
- [fix] ActionName: brief description of what was wrong and how it was fixed (Trace: filename.ndjson)
- [regression] ActionName: brief description (Trace: filename.ndjson, was passing in Round M)
- [fix-harness] ActionName: what the trace misreported and how the capture was corrected (Trace: filename.ndjson)
- [bug] ActionName: the trace shows the code breaking a promise; invariant added (Trace: filename.ndjson)

## Round N - Model Checking
- [fix-inv] InvariantName: brief description of invariant change (Case A)
- [fix-spec] ActionName: brief description of spec change (Case B)
- [fix-fairness] LiveSpec: fairness added or strengthened, with the `file:line` guaranteeing the action runs (Case B)
- [bug] ActionName: brief description of real bug found (Case C)

## Result
Converged in N rounds. Bug hunting: M bugs found / no bugs found.
```

**Keep entries concise** — a few sentences per fix is enough.

---

## Critical Rules

1. **Always start with trace validation.** Ensure spec covers real behavior first, then tighten.
2. **Complete each phase fully before switching.** Don't interleave — finish all traces, then finish model checking.
3. **Delegate to sub-skills.** This layer decides WHAT to run; sub-skills decide HOW to debug and fix.
4. **Record every fix in changelog.** This is the single source of truth for the iteration history.
5. **Autonomous by default.** Apply fixes directly. Only pause for user confirmation if the prompt explicitly requests human-in-the-loop.
6. **Read instrumentation-spec before fixing.** Always know the code location mapping when analyzing failures.
7. **Never use `ScheduleWakeup` / `CronCreate` to wait between TLC runs.** This pipeline runs `claude --print` — the harness exits at `end_turn` and any cross-turn timer is silently dropped, leaving the round half-done with exit code 0. Always block within the turn (`Bash` with `wait` / `timeout`, or blocking MCP tools). See `../tla-checking-workflow/guide.md` Phase 2 "Batch Mode Constraints."
8. **Wrap potentially-deadlocking commands in `timeout N`.** TLC has `-t 30` but applies it inside the JVM; an outer `timeout` protects against JVM hangs. Build steps, test harnesses, anything in the system-under-test — same rule. A deadlocked subprocess silently consumes the entire phase otherwise. **For any backgrounded long-running job, use `scripts/infra/wait_for_pid.sh --pid-file ... --timeout ...`** — it blocks on the PID, so SIGTERM-on-budget exits unblock it cleanly.

---

## Sub-Skills

- **`../tla-trace-workflow/guide.md`** — Trace validation: validate, debug, fix
- **`../tla-checking-workflow/guide.md`** — Model checking: run, analyze counterexamples, fix

## Related Skills

- **harness-generation** — Previous phase (2.5): produces harness, traces, and `INSTRUMENTATION.md` for adjusting instrumentation during validation
- **spec-generation** — Produces the TLA+ specs that this workflow verifies
- **code-analysis** — Analyzes system implementation to produce modeling briefs

## Additional References

For additional examples beyond the built-in ones, see the [Specular case-studies repository](https://github.com/specular-org/specula-case-studies) which contains 60+ completed case studies across distributed systems, consensus protocols, and concurrent data structures.
__SPECULAR_FILE_END__
cat > 'skills/validation-workflow/references/bug-report-format.md' <<'__SPECULAR_FILE_END__'
# Bug Report Format

Template for `spec/bug-report.md`, produced after spec convergence during bug hunting.

See `../examples/cometbft-bug-report.md` for a complete real-world example.

## Template

```markdown
# Bug Report — <System Name>

## Summary

- Scenarios tested: N
- Bugs found: N
- Configs run: MC_hunt_<scenario>.cfg, ...

## Bug N: <Title>

- **Scenario**: <scenario name/number>
- **Severity**: Critical / High / Medium
- **Invariant violated**: <name> (for a liveness config, the cfg's `PROPERTY`)
- **Config**: <cfg file>
- **Counterexample**: <N states, output file in spec/output/>

### Trace Summary

<Step-by-step description of the counterexample — what happens at each key state>

### Root Cause

<Why this happens in the implementation, with code references (file:line)>

### Affected Code

- `file:line`: <brief description>

### Recommendation

<Suggested fix>

---

## Not Reproduced

| Scenario | Config | States Explored | Result |
|------------|--------|-----------------|--------|
| ... | ... | ... | No violation / Not testable (reason) |
```

## Guidelines

- **Every bug**: trace summary + root cause + affected code. Without these it's just a TLC output, not a bug report.
- **Not reproduced**: always include. "Not testable" with a reason is valid (e.g., spec doesn't model that mechanism).
- **No bugs found**: still write the report with Summary showing 0 bugs and the full Not Reproduced table.
- **Spec fixes during hunting**: if the spec was adjusted during bug hunting (Case A/B), document them briefly at the end.
__SPECULAR_FILE_END__
cat > 'skills/validation-workflow/references/findings-json-format.md' <<'__SPECULAR_FILE_END__'
# findings.json Format

Machine-readable companion to `spec/bug-report.md`, emitted at the end of Bug
Hunting. `bug-report.md` stays the human-facing narrative; `findings.json` is a
structured mirror of the same findings so a downstream orchestrator can enumerate
them deterministically (one work item per finding) instead of regex-splitting
prose.

Path: `spec/findings.json` (relative to `.specular-output/`).

## Scope

`findings.json` produced by this skill (Phase 3) covers **model-checking
findings only** — the same set written to `bug-report.md`. Code-review findings
live in `modeling-brief.md` (Phase 1) and are **not** in this skill's scope. The
full Phase-4 candidate set is `findings.json` (MC) **plus** the code-review
findings; consolidating the two is the consumer's job (the bug-confirmation
dispatcher, or the splitter for historical runs). Keeping each producer honest
about what it knows avoids a P3 agent inventing code-review entries it never saw.

## Schema

```json
{
  "schema_version": "2",
  "system": "<system name>",
  "generated_by": "validation-workflow",
  "findings": [
    {
      "id": "MC-1",
      "title": "<one-line title, matches the bug-report heading>",
      "source": "model-checking",
      "scenario": "<scenario name/number>",
      "severity": "Critical | High | Medium",
      "invariant": "<invariant violated>",
      "config": "MC_hunt_xxx.cfg",
      "counterexample": "spec/output/MC_hunt_xxx_violation.out",
      "affected_code": ["src/foo.go:812", "src/bar.go:44"],
      "summary": "3-5 sentences: the mechanism, mirroring the bug-report Root Cause."
    }
  ]
}
```

## Consolidated candidates

Phase 4 step 0 writes `spec/candidates.json` in this format with `generated_by: "consolidate"`. Each candidate may list the defect-ledger rows it confirms in `ledger_ids` (for example `["D-3"]`). A ledger row that is not confirmed by its own candidate — absorbed by a model-checking candidate, merged into another candidate, or removed — is listed in the top-level `ledger_dispositions`, each entry `{"id": "D-3", "disposition": "absorbed" | "merged" | "removed", "into": "MC-2" | null, "reason": "..."}`.

## Field rules

- **id** — stable within a run. Model-checking findings use `MC-<n>`; the
  splitter uses `CR-<n>` for code-review findings it pulls from the brief. The
  id is what the dispatcher names each per-finding work item, so it must be
  filesystem-safe (`[A-Za-z0-9._-]`) and unique.
- **source** — always `"model-checking"` for entries this skill emits.
- **invariant / config / counterexample** — required for model-checking
  findings. For a liveness config, `invariant` is the cfg's `PROPERTY` name,
  since TLC does not name the violated temporal property. The
  `counterexample` path is relative to `.specular-output/` and must point at a
  real file saved under `spec/output/`.
- **affected_code** — list of `file:line` strings, same references cited in the
  bug-report Affected Code section. May be empty if hunting produced no code
  mapping yet, but prefer at least one anchor.
- **summary** — self-contained enough that a fresh agent with no other context
  can start investigating; do not assume the reader has `bug-report.md` open.
- **affected_by_repair** — optional, repair mode only: the ids of the repair
  requests processed in this pass whose repair changed this finding, for
  example `"affected_by_repair": ["RR-003"]`. A repair changes a finding when
  its counterexample no longer takes the same steps or the property it violates
  was revised, so that its earlier confirmation may no longer describe the
  current violation. After a repair pass, a marked finding is confirmed again
  and every other finding keeps the verdict it already has. Do not mark the
  finding a request was filed for; it is confirmed again whenever it still
  violates. Marking a `REPRODUCED` finding has no effect.

## Consistency with bug-report.md

Every `## Bug N` heading in `bug-report.md` MUST have exactly one entry in
`findings.json` with the matching title, and vice versa. The `Not Reproduced`
table is **not** included — those are non-findings by definition. If a run finds
zero bugs, emit `"findings": []` (a valid, present file), not a missing file.

## Why a present-but-empty file over a missing one

Consumers treat a missing `findings.json` as "this run predates the contract"
and fall back to the splitter. An empty `findings.json` means "P3 ran under the
contract and genuinely found nothing" — a different, cheaper signal. Always
write the file.
__SPECULAR_FILE_END__
cat > 'skills/workflow-overview.md' <<'__SPECULAR_FILE_END__'
# Specular Workflow: Finding Bugs in System Implementations

## What This Is

Specular is a workflow for finding bugs in distributed system and concurrent data structure implementations using TLA+ formal verification. It combines code analysis, TLA+ modeling, trace validation, and bug reproduction into a systematic pipeline.

The core idea: the most critical bugs — protocol safety violations, data loss, deadlocks — have extremely tricky trigger paths. Manual code review can suspect they exist, but cannot prove it. TLA+ model checking can explore the full state space and either confirm the bug with a concrete counterexample or provide confidence that it doesn't exist.

## The Five Phases

```
Phase 1           Phase 2              Phase 2.5            Phase 3                    Phase 4
Code Analysis ──> Spec Generation ──> Harness Generation ──> Validation & Hunting ──> Bug Confirmation
      │                │                    │                      │                       │
 modeling-brief   base.tla, MC.tla     traces/*.ndjson        bug-report.md         confirmed-bugs.md
 (handoff)        Trace.tla            harness/run.sh         spec/output/          repro/test_bug*
```

Each phase has a dedicated skill. The pipeline can be run automatically via `scripts/launch/launch_pipeline.sh` or phase-by-phase interactively.

## System Categories

Specular handles two categories of systems with different trace strategies:

| | Category A: Distributed Systems | Category B: Concurrent/Lock-Free |
|---|---|---|
| Examples | CometBFT, braft, MongoDB, hashicorp-raft | DPDK rte_ring, arc-swap, libomp, papaya |
| Operation timescale | ms (network I/O, disk) | ns (CAS, atomic ops, spin) |
| Trace approach | Single NDJSON file, mutex writer | Per-thread files, rdtsc timebox intervals |
| TLC search | Linear (cursor `l`) | Partial order (`ViablePIDs`) |

This category should be decided in **Phase 1** and written into `modeling-brief.md`, then reused by every later phase. Do not wait until harness generation to discover that a target is Category B.

See `harness-generation` skill's `guide.md` Step 0 for classification details.

---

## Phase 1: Code Analysis

**Skill**: `skills/code_analysis/`

**Goal**: Find bug-prone areas and produce a Modeling Brief that guides spec generation.

### What Happens

1. **Reconnaissance** — Map the codebase: core modules, concurrency model, atomicity boundaries.
   Also classify the target as Category A or B and identify the semantic boundaries that matter (crash windows vs linearization / reclamation windows).
2. **Bug Archaeology** — Mine git history and issue tracker for historical bugs. Group into **Scenarios** by shared mechanism.
3. **Deep Analysis** — Systematic code reading guided by Scenarios. Look for: code path inconsistencies, non-atomic persistence with crash windows, missing guards, deviations from the reference algorithm.
4. **Modeling Brief** — Describe the requested baseline behavior, contracts, interfaces, abstractions, and findings in enough detail for spec generation. For large scopes, add linked companion documents named `modeling-brief-<topic>.md` beside the brief. For each Scenario: mechanism, evidence, modeling approach, invariants.

### Key Principle

Group findings into Scenarios by mechanism ("non-atomic persistence with crash window", "missing migrationId filter"). Model the requested behavior and component interactions even where no bug hypothesis exists. Document length and Scenario count follow the scope.

### Output

- `modeling-brief.md` — Handoff to Phase 2
- `analysis-report.md` — Full audit trail

---

## Phase 2: Spec Generation

**Skill**: `skills/spec_generation/`

**Goal**: Translate the Modeling Brief into a TLA+ specification suite.

### What Happens

1. **Base Spec** (`base.tla` and supporting modules as needed) — Core TLA+ specification. Scope follows the requested behavior, contracts, and Scenarios; logic is faithful to implementation code. Every logic block is annotated with `file:line`.
2. **MC Spec** (`MC.tla` + `MC.cfg` + `MC_hunt_*.cfg`) — Counter-bounded fault injection for model checking. Hunting configs target specific scenarios.
3. **Trace Spec** (`Trace.tla` + `Trace.cfg`) — Drives TLC through recorded traces to verify spec-implementation consistency.
4. **Instrumentation Spec** (`instrumentation-spec.md`) — Maps spec actions to code locations for harness generation.

### Key Principles

- **Scope-driven modeling**: Every extension traces to requested behavior, a system contract, or a Scenario
- **Code-faithful logic**: Model the implementation, not the paper
- **Source line annotations**: Every condition cites `file:line`
- **Split actions where code paths diverge**

---

## Phase 2.5: Harness Generation

**Skill**: `skills/harness-generation/`

**Goal**: Instrument the real system to emit NDJSON traces, write test scenarios, collect traces.

### Output

| File | Purpose |
|------|---------|
| `harness/src/` | Trace module + test scenarios |
| `harness/run.sh` | One-command: build, run tests, collect traces |
| `traces/*.ndjson` | Recorded execution traces |
| `harness/INSTRUMENTATION.md` | Guide for adjusting instrumentation |
| `harness/trace-coverage.md` | Which model actions real executions cover |

For MongoDB targets: log parsing approach (no C++ recompilation needed). See the [Specular case-studies repository](https://github.com/specular-org/specula-case-studies) for a MongoDB shared harness example.

---

## Phase 3: Validation & Bug Hunting

**Skill**: `skills/validation-workflow/` (orchestration), `skills/tla-trace-workflow/` (trace), `skills/tla-checking-workflow/` (MC)

### 3A: Trace Validation

Verify spec reproduces every state transition in real traces. Catches spec-implementation inconsistencies before hunting.

### 3B: Model Checking — Convergence

Run `MC.cfg` (0 faults) to verify structural invariants hold. Fix fidelity issues (Case A: invariant mismatch, Case B: spec modeling issue).

### 3C: Bug Hunting

Run `MC_hunt_*.cfg` with fault injection. BFS + Simulation strategy:
1. BFS first (30 min)
2. If BFS did not exhaust the state space, follow up with simulation (30 min) at a depth that reaches the target interactions
3. Violation = **Case C** (real bug) — analyze counterexample, cross-reference with code

### Output

- `spec/bug-report.md` — All findings with counterexamples
- `spec/changelog.md` — Spec modifications during validation
- `spec/output/` — TLC output files

---

## Phase 4: Bug Confirmation

**Skill**: `skills/bug-confirmation/`

**Goal**: Confirm MC-found bugs are real and reproduce them.

### Sub-Phases (see `skills/bug-confirmation/phases/` for each)

1. **Investigation** — Five steps, cheap-first: triage filters (path ≠ bug, name observable harm) → code audit → developer intent investigation → prerequisite verification (code-level + protocol-semantic) → precedent re-check. Bias toward continuing investigation when uncertain rather than rejecting at triage.
2. **Counterfactual Fix Check (system-property findings, advisory)** — For findings whose violated property is system-wide (availability, exhaustion, eventual consistency), re-run TLC with a one-line fix in spec; if property still violates, reframe before proceeding.
3. **Reproduction (MANDATORY for new bugs)** — Write and execute reproduction test.

After all applicable phases have run, assign a Report Tier (A/B/C) based on the accumulated evidence; see `skills/bug-confirmation/guide.md`.

### Key Rules

- **New bugs MUST have reproduction tests** in `repro/test_bug<N>_*.py`
- Known/historical bugs (matching existing JIRA) don't require reproduction
- "Code audit only" is NOT acceptable for new bugs
- Tests must be actually executed, results recorded
- Tier C findings are recorded in `confirmed-bugs.md` but excluded from the maintainer-facing submission by default

### Output

- `confirmed-bugs.md` — Final confirmation report with reproduction results and dispositions
- `bug-severity.md` — Severity classification for the confirmation report
- `summary.md` — Concise per-target results, validation limits, run details, and resource usage
- `repro/test_bug*` — Executable reproduction tests

---

## Pipeline Automation

### Full Pipeline

```bash
bash scripts/launch/launch_pipeline.sh "system-name|github/repo|Lang|Reference description"
```

Options: `--skip-analysis`, `--skip-specgen`, `--skip-harness`, `--skip-validate`, `--max-parallel=N`, `--policy-retries=N`

### Scheduler (with quota monitoring)

```bash
bash scripts/exp/scheduler.sh --workers 3 --threshold 80 --queue tasks.queue
```

Pauses when API usage exceeds threshold, waits for reset, resumes automatically.

---

## Directory Structure (per case study)

```
.specular-output/
├── analysis-report.md           # Phase 1
├── modeling-brief.md            # Phase 1 → Phase 2 handoff
├── confirmed-bugs.md            # Phase 4 final confirmation report
├── bug-severity.md              # Phase 4b severity classification
├── summary.md                   # Final per-target summary
├── spec/
│   ├── base.tla + base.cfg     # Phase 2
│   ├── MC.tla + MC.cfg         # Phase 2
│   ├── MC_hunt_*.cfg           # Phase 2 (per Scenario)
│   ├── Trace.tla + Trace.cfg   # Phase 2
│   ├── instrumentation-spec.md # Phase 2
│   ├── bug-report.md           # Phase 3
│   ├── changelog.md            # Phase 3
│   └── output/                 # TLC output files
├── harness/
│   ├── src/                    # Trace module + test scenarios
│   ├── run.sh                  # Build + run + collect traces
│   ├── INSTRUMENTATION.md      # Adjustment guide
│   └── trace-coverage.md       # Real coverage, action by action
├── traces/                     # NDJSON trace files
│   └── *.ndjson
└── repro/                      # Bug reproduction tests
    └── test_bug*.py
```

---

## Available Skills

| Skill | Phase | Location |
|-------|-------|----------|
| `byom` | 2–4 | `skills/byom/` |
| `code_analysis` | 1 | `skills/code_analysis/` |
| `spec_generation` | 2 | `skills/spec_generation/` |
| `harness-generation` | 2.5 | `skills/harness-generation/` |
| `validation-workflow` | 3 (orchestration) | `skills/validation-workflow/` |
| `tla-trace-workflow` | 3A | `skills/tla-trace-workflow/` |
| `tla-checking-workflow` | 3B | `skills/tla-checking-workflow/` |
| `bug-confirmation` | 4 | `skills/bug-confirmation/` |

## MCP Tools

| Tool | Purpose |
|------|---------|
| `run_trace_validation` | Quick trace-spec consistency check |
| `run_trace_debugging` | Breakpoint-based debugging with hit statistics |
| `run_trace_validation_parallel` | Batch validation of multiple traces |
| `validate_spec_syntax` | Quick TLA+ syntax check |
| `get_tlc_summary` | TLC model checking result overview |
| `get_tlc_state` | Inspect specific states in error trace |
| `compare_tlc_states` | Diff states or track variable changes |
| `run_trace_replay` | Replay trace with custom ALIAS |
| `run_vav_analysis` | Variable assignment validation |
__SPECULAR_FILE_END__
cat > 'skills/writing-modeling-guidance/SKILL.md' <<'__SPECULAR_FILE_END__'
---
name: writing-modeling-guidance
description: "Writing target-specific modeling guidance for Specular. Use when: (1) the user is setting up Specular on a new target system, (2) the user asks to write or revise a guidance file, (3) the user wants to add scenario hypotheses, scope guidance, or production-incident context to a target's pipeline runs."
---

Read `guide.md` for the full methodology, hard rules, and procedure.
__SPECULAR_FILE_END__
cat > 'skills/writing-modeling-guidance/guide.md' <<'__SPECULAR_FILE_END__'
# Writing Modeling Guidance

Read this when the user asks you to set up Specular for a new target, or to write or revise a modeling guidance file for them.

## What this file is

Modeling guidance is an optional text file supplied to a single-target run with `--guidance=/absolute/path/to/file`. Specular adds the same guidance to analysis, specification generation, harness generation, validation and repair, and bug confirmation. Severity classification does not use it.

The file may live anywhere and may use any filename. Specular records its absolute path when the run is created. A resumed run reuses that path and reads its current contents, so the user may edit the file between invocations without selecting a new path.

## When to write one

Write guidance if at least one of these is true:

- The user has hypotheses about specific scenarios they want investigated.
- There are known production incidents or upstream issues that phase agents should consider.
- Default phase behavior would over-scope a large target.
- The user wants to include or exclude specific subsystems.

If none apply, explain that guidance is optional and Specular can determine the modeling scope automatically. Avoid generic boilerplate that would weaken the agents' decisions.

## Hard rules

1. **State WHAT to verify, not HOW to model it.** Specification generation decides modeling abstractions.
2. **Phrase hypotheses as questions.** Ask whether an event can cause an outcome instead of declaring a formal invariant.
3. **Use real `file:line` locations or symbols when the user supplies them or asks for help locating relevant code.** Source anchors are optional and must not replace user intent.
4. **Keep it focused.** Include every genuine priority; there is no line or question-count limit.
5. **Do not repeat what source analysis can discover.** Prioritize user intent, incidents, risks, and exclusions.
6. **Do not invent or silently complete user intent.** Ask a focused question when a missing priority, expected behavior, or assumption would materially change what gets verified. Resolving a user-selected question to code locations is useful; adding a new priority or contract is not.
7. **Treat expected behavior as a contract to test.** Do not assume it is implemented correctly or encode it into a model guard or assumption so that violations become unreachable.

## Keep / Remove

| Keep | Remove |
|---|---|
| Subsystem scope | TLA+ variable names, types, or operators |
| Scenario hypotheses phrased as questions | Predefined invariants with formal conditions |
| Key files and entry points | Prescribed action structure |
| Known incidents and design references | State-space bounds |
| Explicit exclusions and their reasons | Symmetry, fairness, or TLC configuration choices |

Self-test before writing: would the guidance still make sense if Specular switched modeling languages? If not, remove the modeling-specific prescription.

## Recommended structure

Start from `docs/modeling-guidance-template.md`. Complete every Required section and include only relevant Optional sections:

Required sections:

1. Goal: the decision or confidence the run should support.
2. Scope and boundary.
3. Prioritized questions, each pairing a trigger or condition with an observable outcome and the intended contract. Include every genuine priority without a count target or filler.
4. Module or component interactions that must be followed.
5. Non-obvious caller, environment, or fault assumptions; write `None` when there are none.

Optional sections:

1. Known incidents and references.
2. Suggested source locations or symbols.
3. Additional exploration after the priority questions.

Priority questions are a coverage floor, not an exploration ceiling. Agents should address every priority question without treating it as a known bug, then remain free to investigate adjacent risks derived from the code.

## Procedure

1. Confirm the target system, the user's priorities, and any hypotheses or exclusions.
2. If the user supplies source locations or requests help finding them, verify enough source to cite real paths, lines, or symbols. Research incidents when requested or needed to ground user-provided context; do not mine either as a substitute for missing intent.
3. Draft guidance using the template and hard rules, with enough detail for the requested scope.
4. Show the draft to the user before writing it, including any sections intentionally omitted.
5. Write the approved text to a user-chosen path and show the corresponding `specular run --guidance=/absolute/path/to/file ...` command.

## Anti-patterns

- Formal variable, operator, invariant, or action definitions.
- State-space bounds selected by the guidance author.
- Hypotheses presented as established bugs without evidence.
- Expected behavior encoded as an action guard or assumption instead of a property that may be violated.
- AI-generated priorities, contracts, or assumptions presented as if the user supplied them.
- README summaries or generic correctness advice.
- Long protocol background that source analysis can recover.

If the user requests modeling-specific prescriptions, explain the tradeoff and ask before including them. The user owns the guidance and the final decision.
__SPECULAR_FILE_END__
cat > 'specular' <<'__SPECULAR_FILE_END__'
#!/usr/bin/env bash
#
# specular — unified command-line entrypoint for the Specular pipeline.
# Thin shim → Python dispatcher (src/specular/cli.py); after `pip install -e .`
# the same dispatcher is on PATH as the `specular` console script. Every
# argument is forwarded verbatim and the exit code propagates via exec.
set -euo pipefail

# Resolve this script's real directory, following symlinks so it keeps working
# when symlinked onto PATH. Kept portable (no `readlink -f`, which is non-POSIX).
SOURCE="${BASH_SOURCE[0]}"
while [ -h "$SOURCE" ]; do
  src_dir="$(cd -P "$(dirname "$SOURCE")" && pwd)"
  SOURCE="$(readlink "$SOURCE")"
  if [[ "$SOURCE" != /* ]]; then SOURCE="$src_dir/$SOURCE"; fi
done
SPECULAR_ROOT="$(cd -P "$(dirname "$SOURCE")" && pwd)"

exec python3 "$SPECULAR_ROOT/src/specular/cli.py" "$@"
__SPECULAR_FILE_END__
cat > 'src/specula/__init__.py' <<'__SPECULAR_FILE_END__'
"""Specula was renamed to Specular.

Installs made before the rename run ``specula.cli:main`` with ``src/`` on
``sys.path``; importing this package tells them how to switch instead of
failing with an ImportError.
"""

import sys

sys.stderr.write(
    "Specula has been renamed to Specular. Switch once by running this in your checkout:\n"
    "\n"
    "    uv tool uninstall specula && uv tool install -e .\n"
    "\n"
    "Then use `specular` instead of `specula`. For the remaining steps, see\n"
    '"Switching from Specula" in docs/Usage.md.\n'
)
raise SystemExit(1)
__SPECULAR_FILE_END__
cat > 'src/specular/__init__.py' <<'__SPECULAR_FILE_END__'
"""Specular package."""
__SPECULAR_FILE_END__
cat > 'src/specular/adapters/__init__.py' <<'__SPECULAR_FILE_END__'
"""Agent adapters (Python ports of the bash adapters)."""
__SPECULAR_FILE_END__
cat > 'src/specular/adapters/agy.py' <<'__SPECULAR_FILE_END__'
"""Adapter: agy (Google Antigravity CLI).

Options:
  --prompt=...          Task prompt (mutually exclusive with --prompt-file)
  --prompt-file=FILE    Read prompt from file (mutually exclusive with --prompt)
  --max-turns=N         Accepted for launcher compatibility; ignored
  --claude-alias=NAME   Accepted for launcher compatibility; ignored
  --effort=LEVEL        Antigravity reasoning effort (default: AGY_EFFORT)
  --model=NAME          Antigravity model slug (default: AGY_MODEL)
  --log=FILE            Log file path (required)
  --resume-state=PATH   Persist/resume the exact native Antigravity conversation
  --system-prompt-file=FILE
                        Prepend FILE to the initial prompt if not already included
  --background          Accepted; caller handles backgrounding
  --help                Show this help
"""

from __future__ import annotations

import contextlib
import json
import os
import sys
import tempfile
from dataclasses import replace
from pathlib import Path

if __package__:
    from .utils.json_cli import AdapterArgumentError, AdapterOptions, parse_options, run_json_cli
    from .utils.resume import ResumeStateError, read_session_id
else:
    from utils.json_cli import (  # type: ignore[import-not-found, no-redef]
        AdapterArgumentError,
        AdapterOptions,
        parse_options,
        run_json_cli,
    )
    from utils.resume import ResumeStateError, read_session_id  # type: ignore[import-not-found, no-redef]

HELP = __doc__
SPECULAR_ROOT = Path(__file__).resolve().parents[3]


def _extra_workspace_dirs(env: dict[str, str], cwd: Path) -> list[str]:
    """Return existing Specular/target directories outside cwd for --add-dir."""
    candidates = [
        env.get("SPECULAR_ROOT") or str(SPECULAR_ROOT),
        env.get("SPECULAR_TARGET_REPO_DIR", ""),
        env.get("SPECULAR_WORK_DIR", ""),
    ]
    resolved_cwd = cwd.resolve()
    dirs: list[str] = []
    seen: set[Path] = {resolved_cwd}
    for candidate in candidates:
        if not candidate:
            continue
        try:
            path = Path(candidate).expanduser().resolve()
        except OSError:
            continue
        if path.is_dir() and path not in seen:
            dirs.append(str(path))
            seen.add(path)
    return dirs


def _write_stream_json_prompt(options: AdapterOptions) -> Path:
    """Wrap the task prompt as a single NDJSON user event for agy stdin."""
    prompt_text = options.prompt_path.read_text(encoding="utf-8", errors="replace")
    if options.system_prompt_file is not None:
        system_text = options.system_prompt_file.read_text(encoding="utf-8", errors="replace").strip()
        if system_text and system_text not in prompt_text:
            prompt_text = f"{system_text}\n\n---\n\n{prompt_text}"

    payload = {"event": "user", "message": {"content": prompt_text}}
    fd, raw_path = tempfile.mkstemp(prefix="specular-agy-stdin-", suffix=".jsonl", text=True)
    stdin_path = Path(raw_path)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as stream:
            stream.write(json.dumps(payload, ensure_ascii=False))
            stream.write("\n")
    except BaseException:
        with contextlib.suppress(OSError):
            os.close(fd)
        with contextlib.suppress(OSError):
            stdin_path.unlink()
        raise
    return stdin_path


def main(argv: list[str]) -> int:
    if len(argv) == 1 and argv[0] in {"--help", "-h"}:
        print(HELP)
        return 0
    try:
        options = parse_options(
            argv,
            adapter_name="agy",
            model_env="AGY_MODEL",
            effort_env="AGY_EFFORT",
        )
    except AdapterArgumentError as exc:
        print(exc, file=sys.stderr)
        return 1

    try:
        session_id = read_session_id(
            options.resume_state,
            adapter="agy",
            cwd=os.getcwd(),
            model=options.model,
            effort=options.effort,
        )
    except ResumeStateError as exc:
        options.cleanup()
        print(f"agy adapter: {exc}", file=sys.stderr)
        return 1

    child_env = os.environ.copy()
    command = [
        "agy",
        "--input-format",
        "stream-json",
        "--output-format",
        "stream-json",
        "--dangerously-skip-permissions",
        "--disable-slash-commands",
        "--settings",
        json.dumps({"allowNonWorkspaceAccess": True}, separators=(",", ":")),
    ]
    if session_id is not None:
        command += ["--conversation", session_id]
    if options.model:
        command += ["--model", options.model]
    if options.effort:
        command += ["--effort", options.effort]
    for directory in _extra_workspace_dirs(child_env, Path.cwd()):
        command += ["--add-dir", directory]

    try:
        stdin_path = _write_stream_json_prompt(options)
    except OSError as exc:
        options.cleanup()
        print(f"agy adapter: failed to stage prompt: {exc}", file=sys.stderr)
        return 1

    stream_options = replace(options, prompt_path=stdin_path, temporary_prompt=True)
    try:
        return run_json_cli("agy", command, stream_options, child_env=child_env)
    finally:
        options.cleanup()


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
__SPECULAR_FILE_END__
cat > 'src/specular/adapters/claude_code.py' <<'__SPECULAR_FILE_END__'
"""Adapter: claude-code (Python port of claude-code.sh).

Unified interface for invoking the Claude Code CLI. The command-construction
contract (argv assembly, config-dir from the alias, exit codes incl. the
rate-limit 75, the num_turns session fixup) is pinned by
tests/unit/adapters/test_claude_code.py.

Options:
  --prompt=...          Task prompt (mutually exclusive with --prompt-file)
  --prompt-file=FILE    Read prompt from file (mutually exclusive with --prompt)
  --max-turns=N         (DEPRECATED, ignored — use --max-budget)
  --max-budget=N        Max dollar budget for API calls (optional)
  --claude-alias=NAME   Claude CLI alias/profile (default: claude). Selects
                        CLAUDE_CONFIG_DIR=$HOME/.<NAME>. Also via CLAUDE_ALIAS env.
  --effort=LEVEL        low|medium|high|xhigh|max (default: max; via CLAUDE_EFFORT)
  --model=NAME          Model alias/name (default: profile default; via CLAUDE_MODEL)
  --resume-state=FILE   Persist or resume the exact Claude session for this logical turn
  --system-prompt-file=FILE
                        Append FILE to Claude's system prompt (--append-system-prompt-file)
  --log=FILE            Log file path (required)
  --background          Run in background (accepted; caller handles backgrounding)
  --help                Show this help
"""

import contextlib
import json
import os
import shlex
import subprocess
import sys
import tempfile
from collections.abc import Callable
from pathlib import Path
from typing import IO, Any

if __package__:
    from .utils.claude_usage import invocation_usage, restored_totals
    from .utils.event_stream import stream_events
    from .utils.policy import (
        POLICY_BLOCKED_RC,
        final_diagnostic_has_policy_block,
        looks_claude_safeguard_block,
        looks_policy_blocked,
        refusal_policy_block,
    )
    from .utils.resume import ResumeStateError, capture_session_id, read_session_id
    from .utils.run_lock import inherited_run_lock_fds
    from .utils.sandbox import wrap as _maybe_wrap_sandbox
    from .utils.text import failure_reason
    from .utils.transient import (
        AUTH_REFRESH_FAILURE_RC,
        TRANSIENT_FAILURE_RC,
        final_diagnostic_has_auth_refresh_failure,
        final_diagnostic_has_transient_failure,
        looks_auth_refresh_failure,
        looks_transient,
    )
else:
    from utils.claude_usage import (  # type: ignore[import-not-found, no-redef]
        invocation_usage,
        restored_totals,
    )
    from utils.event_stream import stream_events  # type: ignore[import-not-found, no-redef]
    from utils.policy import (  # type: ignore[import-not-found, no-redef]
        POLICY_BLOCKED_RC,
        final_diagnostic_has_policy_block,
        looks_claude_safeguard_block,
        looks_policy_blocked,
        refusal_policy_block,
    )
    from utils.resume import (  # type: ignore[import-not-found, no-redef]
        ResumeStateError,
        capture_session_id,
        read_session_id,
    )
    from utils.run_lock import inherited_run_lock_fds  # type: ignore[import-not-found, no-redef]
    from utils.sandbox import wrap as _maybe_wrap_sandbox  # type: ignore[import-not-found, no-redef]
    from utils.text import failure_reason  # type: ignore[import-not-found, no-redef]
    from utils.transient import (  # type: ignore[import-not-found, no-redef]
        AUTH_REFRESH_FAILURE_RC,
        TRANSIENT_FAILURE_RC,
        final_diagnostic_has_auth_refresh_failure,
        final_diagnostic_has_transient_failure,
        looks_auth_refresh_failure,
        looks_transient,
    )

HELP = __doc__

# Nested-session markers stripped before spawning claude, so the child CLI does
# not believe it is running inside another Claude Code session.
SESSION_ENV_VARS = ("CLAUDECODE", "CLAUDE_CODE_SSE_PORT", "CLAUDE_CODE_ENTRYPOINT")

_RATE_LIMIT_MARKERS = ("hit your limit", "hit your session limit")


def _derived_path(log_file: str, suffix: str) -> str:
    """Mirror bash `${LOG_FILE%.log}<suffix>`."""
    stem = log_file[:-4] if log_file.endswith(".log") else log_file
    return stem + suffix


def _parse_result(raw_text: str) -> dict[str, Any] | None:
    """Find the Claude result in single-result JSON or a stream-json capture."""
    try:
        d = json.loads(raw_text)
    except Exception:
        d = None
    if isinstance(d, dict):
        return d
    for line in reversed(raw_text.splitlines()):
        try:
            candidate = json.loads(line)
        except Exception:
            continue
        if isinstance(candidate, dict) and (candidate.get("type") == "result" or "result" in candidate):
            return candidate
    return None


def _result_records(raw_text: str, final: dict[str, Any]) -> list[dict[str, Any]]:
    """Every result record of the invocation, ending with *final*.

    A stream-json run writes one result per turn; usage stated per result must
    be summed over all of them. Anything else has only its final result."""
    records: list[dict[str, Any]] = []
    for line in raw_text.splitlines():
        if '"result"' not in line:
            continue
        try:
            candidate = json.loads(line)
        except Exception:
            continue
        if isinstance(candidate, dict) and candidate.get("type") == "result":
            records.append(candidate)
    return records if records and records[-1] == final else [final]


def _rate_limited(raw_text: str, streaming: bool) -> bool:
    """Did *claude* say it is rate limited?

    It announces that either as a plain-text banner (no JSON at all) or inside
    its final result record. A stream-json capture additionally holds every
    assistant message and CLI diagnostic, so scanning it whole would turn a log
    the agent merely *read* into a spurious EX_TEMPFAIL — and callers treat 75 as
    "stop everything and wait for the quota to reset". Keep the scan on claude's
    own verdict."""

    def error_result(record: object) -> bool:
        if not isinstance(record, dict):
            return False
        # Recent Claude CLI versions return a structurally successful `result`
        # envelope for API failures.  The payload is still unambiguous: HTTP
        # 429 plus terminal_reason=api_error.  Prefer that machine-readable
        # signal over wording, which changes between CLI releases.
        api_status = record.get("api_error_status")
        if api_status == 429 or api_status == "429":
            return True
        verdict = record.get("is_error")
        subtype = record.get("subtype")
        terminal_reason = record.get("terminal_reason")
        subtype_is_error = isinstance(subtype, str) and subtype.startswith("error")
        if verdict is not True and not subtype_is_error and terminal_reason != "api_error":
            return False
        result = record.get("result")
        return isinstance(result, str) and any(marker in result.casefold() for marker in _RATE_LIMIT_MARKERS)

    # Non-streaming output is one JSON result. A successful result can quote an
    # old rate-limit message in its report, so the phrase alone is not a verdict.
    try:
        record = json.loads(raw_text)
    except Exception:
        record = None
    if isinstance(record, dict):
        return error_result(record)
    if not streaming:
        # A CLI diagnostic may precede the otherwise valid final JSON record.
        # Prefer that structured verdict to scanning the entire capture: the
        # successful assistant response may legitimately quote an old limit.
        record = _parse_result(raw_text)
        if record is not None:
            return error_result(record)
        folded = raw_text.casefold()
        return any(marker in folded for marker in _RATE_LIMIT_MARKERS)

    for line in raw_text.splitlines():
        try:
            record = json.loads(line)
        except Exception:
            folded = line.casefold()
            # Claude's plain-text banner (as opposed to an assistant event).
            if any(marker in folded for marker in _RATE_LIMIT_MARKERS):
                return True
            continue
        if isinstance(record, dict) and record.get("type") == "result" and error_result(record):
            return True
    return False


def _failed_result(record: object) -> bool:
    """Whether a terminal result envelope declares that the invocation failed."""
    if not isinstance(record, dict):
        return False
    subtype = record.get("subtype")
    return (
        record.get("is_error") is True
        or (isinstance(subtype, str) and subtype.startswith("error"))
        or record.get("terminal_reason") == "api_error"
        or record.get("api_error_status") not in (None, "", 0, "0")
    )


def _result_policy_blocked(record: object) -> bool:
    """Whether Claude's terminal result is an unresolved provider policy block.

    Inspect the result only after the terminal envelope declares an error.
    Successful agents may legitimately quote a policy-block diagnostic while
    explaining or repairing an earlier run. A failed result that stopped on a
    safety refusal is a block regardless of its (release-specific) wording.
    """
    if not isinstance(record, dict) or not _failed_result(record):
        return False
    result = record.get("result")
    return (
        refusal_policy_block(record)
        or looks_policy_blocked(record)
        or looks_policy_blocked(result)
        or looks_claude_safeguard_block(result)
    )


def _result_transient_failure(record: object) -> bool:
    """Whether Claude's terminal result is a retryable provider failure.

    The failed-envelope gate is essential: a successful report may quote the
    same capacity or transport diagnostic while describing earlier work.
    """
    if not isinstance(record, dict) or not _failed_result(record):
        return False
    if record.get("api_error_status") in (500, 502, 503, 504, 529, "500", "502", "503", "504", "529"):
        return True
    # Claude Code's label for a request that never reached the API: DNS,
    # refused, unreachable, dropped or timed-out connections.
    if record.get("api_error") == "connection_failed":
        return True
    return looks_transient(record) or looks_transient(record.get("result"))


def _result_auth_refresh_failure(record: object) -> bool:
    """Whether the terminal result is a failed OAuth credential refresh.

    Only a failed envelope whose result text *is* the CLI's refresh diagnostic
    qualifies; a report that mentions such a failure never does.
    """
    return isinstance(record, dict) and _failed_result(record) and looks_auth_refresh_failure(record.get("result"))


def _failure_reason(
    result: dict[str, Any] | None, plain_tail: str, plain_lines: int, log_file: str, raw_json: str
) -> str:
    """One line on why a failed claude stopped, or "" when it gave no reason.

    The reason is the message of a failed result record, else the last line
    of the plain output claude printed after its final JSON (or instead of it).
    The phase log keeps a result's `result` text but not its `errors`, so a
    shortened `errors` message names the raw result file instead.
    """
    if result is not None and _failed_result(result):
        if str(result.get("result") or "").strip():
            return failure_reason(str(result["result"]), 1, Path(log_file))
        errors = result.get("errors")
        message = "; ".join(map(str, errors)) if isinstance(errors, list) else ""
        if message.strip():
            return failure_reason(message, 1, Path(raw_json))
    return failure_reason(plain_tail, plain_lines, Path(log_file)) if plain_tail.strip() else ""


def _drain(stream: IO[bytes]) -> None:
    """Read a pipe to EOF and discard it, so the child never blocks writing."""
    with contextlib.suppress(OSError):
        while stream.read(1 << 16):
            pass


def _read_capture(path: str) -> str:
    """The captured claude output, or "" when it could not be written/read.

    errors="replace" is a deliberate deviation from the bash, which died on
    non-UTF-8 claude output (UnicodeDecodeError under set -e: non-zero exit,
    empty .log, no .usage.json — and a rate-limit hit lost its exit-75 retry
    signal). Degrade to U+FFFD + parse_failed on the normal exit-code path
    instead (adapters/test_claude_code.py::test_nonutf8_output_degrades_gracefully)."""
    with contextlib.suppress(OSError), open(path, errors="replace") as fh:
        return fh.read()
    return ""


def _extract_log(d: dict[str, Any] | None, raw_text: str, log_file: str) -> None:
    """Result text -> .log; on JSON-parse failure, fall back to the raw output."""
    with open(log_file, "w") as fh:
        if d is not None:
            print(d.get("result", ""), file=fh)
        else:
            print(raw_text, file=fh)


def _extract_usage(
    d: dict[str, Any] | None,
    usage_path: str,
    fallback_session_id: str = "",
    *,
    results: list[dict[str, Any]] | None = None,
    resumed: bool = False,
    restored: dict[str, object] | None = None,
) -> None:
    """Usage stats -> .usage.json, fixing num_turns from the session JSONL when a
    session_id is present. Any failure reports ``parse_failed`` and retains a
    known session ID so a resumable failed turn stays attributable.

    Cost and token fields describe this invocation only: a resumed session's
    running totals are reduced by what the CLI restored (see claude_usage)."""
    session_id = fallback_session_id
    if isinstance(d, dict):
        result_session_id = d.get("session_id")
        if isinstance(result_session_id, str) and result_session_id:
            session_id = result_session_id
    try:
        if d is None:
            raise ValueError("result JSON unparseable")
        invocation = invocation_usage(results or [d], resumed=resumed, restored=restored)
        usage = {
            "session_id": session_id,
            "total_cost_usd": invocation.pop("total_cost_usd"),
            "num_turns": d.get("num_turns", 0),
            "duration_ms": d.get("duration_ms", 0),
            "stop_reason": d.get("stop_reason", ""),
            "usage": invocation.pop("usage"),
            "model_usage": invocation.pop("model_usage"),
            **invocation,
        }
        if session_id:
            cwd = os.getcwd()
            proj_key = cwd.replace("/", "-").lstrip("-")
            config_dir = os.environ.get("CLAUDE_CONFIG_DIR") or os.path.expanduser("~/.claude")
            proj_dir = os.path.join(config_dir, "projects", f"-{proj_key}")
            jsonl_path = os.path.join(proj_dir, f"{session_id}.jsonl")
            if os.path.exists(jsonl_path):
                assistant_count = 0
                tool_count = 0
                with open(jsonl_path) as f:
                    for line in f:
                        # Session transcripts are dominated by huge tool-result
                        # lines; skip the full JSON parse for anything that can't
                        # be an assistant turn (cheap superset substring test).
                        if '"assistant"' not in line:
                            continue
                        try:
                            msg = json.loads(line)
                            if msg.get("type") == "assistant":
                                assistant_count += 1
                                content = msg.get("message", {}).get("content", [])
                                if isinstance(content, list):
                                    tool_count += sum(
                                        1 for c in content if isinstance(c, dict) and c.get("type") == "tool_use"
                                    )
                        except Exception:
                            pass
                usage["num_turns_reported"] = usage["num_turns"]
                usage["num_turns"] = assistant_count
                usage["num_tool_uses"] = tool_count
        with open(usage_path, "w") as uf:
            json.dump(usage, uf, indent=2)
            uf.write("\n")
    except Exception:
        with open(usage_path, "w") as uf:
            failure: dict[str, Any] = {"error": "parse_failed"}
            if session_id:
                failure["session_id"] = session_id
            json.dump(failure, uf)
            uf.write("\n")


def _die(msg: str) -> int:
    print(msg, file=sys.stderr)
    return 1


def main(argv: list[str]) -> int:
    prompt = ""
    prompt_file = ""
    max_budget = ""
    resume_state = ""
    resume_state_set = False
    system_prompt_file = ""
    system_prompt_file_set = False
    log_file = ""
    _background = False  # accepted; caller does the backgrounding, as in bash
    # `or`: bash ${VAR:-default} treats an exported-but-empty var as unset — an
    # empty CLAUDE_EFFORT must still mean "max", not "skip the --effort flag".
    claude_alias = os.environ.get("CLAUDE_ALIAS") or "claude"
    effort = os.environ.get("CLAUDE_EFFORT") or "max"
    model = os.environ.get("CLAUDE_MODEL", "")

    for arg in argv:
        if arg.startswith("--prompt="):
            prompt = arg[len("--prompt=") :]
        elif arg.startswith("--prompt-file="):
            prompt_file = arg[len("--prompt-file=") :]
        elif arg.startswith("--max-turns="):
            pass  # deprecated, ignored
        elif arg.startswith("--max-budget="):
            max_budget = arg[len("--max-budget=") :]
        elif arg.startswith("--claude-alias="):
            claude_alias = arg[len("--claude-alias=") :]
        elif arg.startswith("--effort="):
            effort = arg[len("--effort=") :]
        elif arg.startswith("--model="):
            model = arg[len("--model=") :]
        elif arg.startswith("--resume-state="):
            resume_state = arg[len("--resume-state=") :]
            resume_state_set = True
        elif arg.startswith("--system-prompt-file="):
            system_prompt_file = arg[len("--system-prompt-file=") :]
            system_prompt_file_set = True
        elif arg.startswith("--log="):
            log_file = arg[len("--log=") :]
        elif arg == "--background":
            _background = True
        elif arg in ("--help", "-h"):
            print(HELP)
            return 0
        else:
            return _die(f"claude-code adapter: unknown option: {arg}")

    # Environment variables are wrapper fallbacks, not a second input channel
    # for the child process.  The resolved values are expressed through argv;
    # removing them here makes an explicit empty flag a real reset.
    os.environ.pop("CLAUDE_MODEL", None)
    os.environ.pop("CLAUDE_EFFORT", None)
    for name in ("SPECULAR_RESUME_STATE", "SPECULAR_RESUME_MODEL", "SPECULAR_RESUME_EFFORT"):
        os.environ.pop(name, None)

    # ── Validate arguments ──
    if prompt and prompt_file:
        return _die("claude-code adapter: --prompt and --prompt-file are mutually exclusive")
    if not prompt and not prompt_file:
        return _die("claude-code adapter: one of --prompt or --prompt-file is required")
    if not log_file:
        return _die("claude-code adapter: --log is required")
    if resume_state_set and not resume_state:
        return _die("claude-code adapter: --resume-state requires a path")
    if system_prompt_file_set and not system_prompt_file:
        return _die("claude-code adapter: --system-prompt-file requires a path")
    if system_prompt_file:
        if not os.path.isfile(system_prompt_file):
            return _die(f"claude-code adapter: system prompt file not found: {system_prompt_file}")
        system_prompt_file = os.path.abspath(system_prompt_file)

    # A resume state belongs to one exact logical turn.  Refuse mismatched or
    # malformed state rather than silently starting a fresh session and
    # repeating work that Claude may already have completed.
    resume_session_id = ""
    if resume_state:
        resume_state = os.path.abspath(resume_state)
        try:
            resume_session_id = (
                read_session_id(
                    resume_state,
                    adapter="claude-code",
                    cwd=os.getcwd(),
                    model=model,
                    effort=effort,
                )
                or ""
            )
        except (OSError, ResumeStateError) as e:
            return _die(f"claude-code adapter: invalid resume state: {e}")

    # ── Resolve prompt ──
    # Feed prompt via stdin (not -p) to keep the process cmdline clean, so
    # `pkill -f` can't collateral-kill on strings like "tlc2.TLC".
    tmp_prompt = None
    hidden_activity_log: str | None = None
    if prompt_file:
        if not os.path.isfile(prompt_file):
            return _die(f"claude-code adapter: prompt file not found: {prompt_file}")
        prompt_input = prompt_file
    else:
        fd, tmp_prompt = tempfile.mkstemp()
        with os.fdopen(fd, "w") as f:
            f.write(prompt + "\n")
        prompt_input = tmp_prompt

    try:
        # ── Environment setup ──
        for var in SESSION_ENV_VARS:
            os.environ.pop(var, None)
        # Alias determines the config dir authoritatively (do NOT inherit an
        # ambient CLAUDE_CONFIG_DIR, which would redirect quota-sensitive runs).
        os.environ["CLAUDE_CONFIG_DIR"] = os.environ.get("HOME", "") + "/." + (claude_alias or "claude")
        # Headless `claude -p` kills subagents that are still running in the
        # background when the main turn ends, so an agent that backgrounds its
        # subagents and ends its turn loses their work. Keep subagents and shell
        # commands in the foreground; parallel foreground subagents still run
        # concurrently. An explicit caller setting wins.
        os.environ.setdefault("CLAUDE_CODE_DISABLE_BACKGROUND_TASKS", "1")
        # ── Stop gate (execution layer) ──
        # Generic gate interface: the phase launcher exports SPECULAR_PHASE +
        # SPECULAR_WORK_DIR (see src/specular/stop_gate.py). Parallel workers may
        # additionally narrow gate state/PID scanning with
        # SPECULAR_STOP_GATE_WORK_DIR while retaining the target workspace for the
        # outer sandbox. When the required context is present, register a Stop
        # hook so the agent cannot end its turn while background jobs it started
        # run unobserved, or without the phase deliverable.
        # Without them (interactive use, tests, other callers) nothing is
        # injected and the claude argv is unchanged.
        settings_args: list[str] = []
        work_dir = os.environ.get("SPECULAR_WORK_DIR", "")
        gate_work_dir = os.environ.get("SPECULAR_STOP_GATE_WORK_DIR", "") or work_dir
        if (
            work_dir
            and gate_work_dir
            and os.environ.get("SPECULAR_PHASE")
            and os.environ.get("SPECULAR_STOP_GATE", "").lower() != "off"
            and os.path.isdir(work_dir)
            and os.path.isdir(gate_work_dir)
        ):
            try:
                gate = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "stop_gate.py"))
                state_dir = os.path.join(gate_work_dir, ".stop-gate")
                os.makedirs(state_dir, exist_ok=True)
                # Fresh fuse per agent run — via the gate's own CLI (like
                # codex.sh) so the state-file list has exactly one owner.
                subprocess.run([sys.executable, gate, "reset", gate_work_dir], check=False)
                hook = {"type": "command", "command": f"python3 {shlex.quote(gate)} claude", "timeout": 60}
                settings_path = os.path.join(state_dir, "claude-settings.json")
                with open(settings_path, "w") as sf:
                    json.dump({"hooks": {"Stop": [{"hooks": [hook]}]}}, sf, indent=2)
                    sf.write("\n")
                settings_args = ["--settings", settings_path]
            except OSError as e:  # fail-open: a broken gate must never wedge the run
                settings_args = []
                print(
                    f"claude-code adapter: stop-gate setup failed ({e}); continuing without the gate", file=sys.stderr
                )

        # ── Build command ──
        activity_log = os.environ.get("SPECULAR_ACTIVITY_LOG", "")
        stream_activity_log = activity_log
        if resume_state and not stream_activity_log:
            # Exact resume state requires Claude's early system/init event even
            # when progress display is disabled. Keep the structured stream in
            # a private sidecar and remove it after post-processing.
            try:
                fd, hidden_activity_log = tempfile.mkstemp(prefix="specular-claude-activity-", suffix=".jsonl")
            except OSError as exc:
                return _die(f"claude-code adapter: unable to create session-capture stream: {exc}")
            os.close(fd)
            stream_activity_log = hidden_activity_log
        streaming = bool(stream_activity_log)
        output_format = "stream-json" if streaming else "json"
        # A resumed session reports running totals that include its earlier
        # invocations; keep what the CLI will restore to subtract it afterwards.
        restored: dict[str, object] | None = None
        if resume_session_id:
            with contextlib.suppress(Exception):  # accounting must never block the turn
                restored = restored_totals(os.environ["CLAUDE_CONFIG_DIR"], resume_session_id)
        cmd = ["claude", "--print", "--dangerously-skip-permissions", "--output-format", output_format]
        # Context-control phases (specular.context_control.CONTEXT_CONTROL_PHASES) get the context tools.
        if os.environ.get("SPECULAR_PHASE") in {"incremental", "main"} and os.environ.get(
            "SPECULAR_CONTEXT_MCP_CONFIG"
        ):
            cmd += ["--mcp-config", os.environ["SPECULAR_CONTEXT_MCP_CONFIG"]]
        elif os.environ.get("SPECULAR_TLC_TOOL_CONFIG"):
            cmd += ["--mcp-config", os.environ["SPECULAR_TLC_TOOL_CONFIG"]]
        if resume_session_id:
            cmd += ["--resume", resume_session_id]
        if streaming:
            cmd += ["--verbose"]
        if effort and effort != "default":
            cmd += ["--effort", effort]
        if max_budget and max_budget != "0":
            cmd += ["--max-budget-usd", max_budget]
        if model:
            cmd += ["--model", model]
        if system_prompt_file:
            # Print-mode option (hidden from `claude --help`, present in the CLI's
            # option table): appended to the default system prompt, so the pinned
            # rules survive compaction. Passed on --resume invocations too: Claude
            # re-renders its system prompt after a compaction from the current
            # launch's flags. A path, not the text, keeps the cmdline clean.
            cmd += ["--append-system-prompt-file", system_prompt_file]
        cmd += settings_args
        cmd = _maybe_wrap_sandbox(cmd, work_dir)

        # ── Run ──
        raw_json = _derived_path(log_file, ".raw.json")
        capture_path = stream_activity_log or raw_json
        cli_rc = 127
        proc: subprocess.Popen[bytes] | None = None
        activity_failed = False
        stream_failed = False
        stream_resume_failed = False
        stream_terminal_record: object | None = None
        stream_policy_block_error: str | None = None
        stream_plain_policy_block_error: str | None = None
        stream_transient_error: str | None = None
        stream_plain_transient_error: str | None = None
        stream_plain_diagnostics: tuple[str, ...] = ()
        plain_tail = ""
        plain_tail_lines = 0
        spawn_failed = False
        # This `try` covers the spawn ONLY. An OSError here means no agent work
        # has happened (claude missing / not executable / unreadable prompt), so
        # a conventional command-not-found status is the honest answer.
        try:
            if streaming:
                with open(prompt_input) as pin:
                    proc = subprocess.Popen(
                        cmd,
                        stdin=pin,
                        stdout=subprocess.PIPE,
                        stderr=subprocess.STDOUT,
                        pass_fds=inherited_run_lock_fds(),
                    )
            else:
                with open(prompt_input) as pin, open(capture_path, "w") as out:
                    cli_rc = subprocess.run(
                        cmd,
                        stdin=pin,
                        stdout=out,
                        stderr=subprocess.STDOUT,
                        pass_fds=inherited_run_lock_fds(),
                    ).returncode
        except OSError as e:
            spawn_failed = True
            error = f"claude-code adapter: failed to run claude: {e}\n"
            for path in (capture_path, log_file) if streaming else (capture_path,):
                with contextlib.suppress(OSError), open(path, "w") as out:
                    out.write(error)
            print(error, end="", file=sys.stderr)

        if proc is not None:
            if proc.stdout is not None:  # always, given stdout=PIPE
                try:
                    session_capture: Callable[[str], None] | None = None
                    if resume_state:

                        def explicit_capture(session_id: str) -> None:
                            capture_session_id(
                                resume_state,
                                adapter="claude-code",
                                session_id=session_id,
                                cwd=os.getcwd(),
                                model=model,
                                effort=effort,
                            )

                        session_capture = explicit_capture
                    stream_status = stream_events(
                        "claude-code",
                        Path(stream_activity_log),
                        Path(log_file),
                        proc.stdout,
                        session_capture=session_capture,
                    )
                    activity_failed = not stream_status.activity_ok
                    stream_failed = not stream_status.log_ok
                    stream_resume_failed = not stream_status.resume_ok
                    stream_terminal_record = stream_status.terminal_record
                    stream_policy_block_error = stream_status.policy_block_error
                    stream_plain_policy_block_error = stream_status.plain_policy_block_error
                    stream_transient_error = stream_status.transient_error
                    stream_plain_transient_error = stream_status.plain_transient_error
                    stream_plain_diagnostics = stream_status.plain_diagnostics
                    plain_tail = stream_status.final_plain_diagnostic
                    plain_tail_lines = stream_status.final_plain_line_count
                except OSError as e:
                    # Sink failures are returned after a full drain. An exception
                    # here means the source pipe itself failed and neither output
                    # can be trusted as a complete capture.
                    activity_failed = True
                    stream_failed = True
                    print(f"claude-code adapter: event stream failed: {e}", file=sys.stderr)
                    _drain(proc.stdout)
            cli_rc = proc.wait()

        # A failed activity sink may still point at stale data (or a
        # non-terminating device such as /dev/full). Reconstruct the terminal
        # result/CLI diagnostics retained by stream_events instead of reopening
        # it; activity telemetry is never the only source of result semantics.
        if activity_failed:
            raw_text = (
                json.dumps(stream_terminal_record)
                if stream_terminal_record is not None
                else "".join(stream_plain_diagnostics)
            )
        else:
            raw_text = _read_capture(capture_path)

        # ── Detect rate limit → exit 75 (EX_TEMPFAIL) so callers can wait/retry ──
        rate_limited = cli_rc == 75 or _rate_limited(raw_text, streaming)
        if rate_limited:
            print("claude-code adapter: rate limit hit", file=sys.stderr)

        postprocess_failed = False
        resume_postprocess_failed = False
        result = _parse_result(raw_text)
        usage_session_id = resume_session_id
        if resume_state and result is not None:
            result_session_id = result.get("session_id")
            if isinstance(result_session_id, str) and result_session_id:
                usage_session_id = result_session_id
                try:
                    capture_session_id(
                        resume_state,
                        adapter="claude-code",
                        session_id=result_session_id,
                        cwd=os.getcwd(),
                        model=model,
                        effort=effort,
                    )
                except (OSError, ResumeStateError) as e:
                    postprocess_failed = True
                    resume_postprocess_failed = True
                    print(f"claude-code adapter: resume state write failed: {e}", file=sys.stderr)
        if resume_state and not usage_session_id:
            # In stream-json mode Claude exposes the session in `system/init`
            # before the terminal result. event_stream persists it immediately;
            # read it back so usage remains tied to the same exact session even
            # when a CLI version omits session_id from its result envelope.
            try:
                usage_session_id = (
                    read_session_id(
                        resume_state,
                        adapter="claude-code",
                        cwd=os.getcwd(),
                        model=model,
                        effort=effort,
                    )
                    or ""
                )
            except (OSError, ResumeStateError) as e:
                postprocess_failed = True
                resume_postprocess_failed = True
                print(f"claude-code adapter: resume state read failed: {e}", file=sys.stderr)
        policy_blocked = stream_policy_block_error is not None or _result_policy_blocked(result)
        if streaming and cli_rc != 0 and stream_plain_policy_block_error is not None:
            policy_blocked = True
        if not streaming and cli_rc != 0 and result is None:
            # A failed pre-stream CLI may emit only a plain provider diagnostic.
            # Never apply this scan to a successful run or to arbitrary streamed
            # assistant history, where quoting an old block is normal task text.
            policy_blocked = final_diagnostic_has_policy_block(raw_text, claude=True)
        transient_failure = stream_transient_error is not None or _result_transient_failure(result)
        if streaming and cli_rc != 0 and stream_plain_transient_error is not None:
            transient_failure = True
        if not streaming and cli_rc != 0 and result is None:
            # As with policy diagnostics, the plain fallback is restricted to a
            # failed CLI with no structured terminal result. Agent-authored text
            # and successful reports are never retry signals.
            transient_failure = final_diagnostic_has_transient_failure(raw_text)
        auth_refresh_failure = _result_auth_refresh_failure(result)
        if cli_rc != 0 and result is None and not activity_failed:
            # The same failed-CLI-only plain fallback. A stream capture keeps
            # the CLI's own non-JSON lines in order, so its final line is the
            # final diagnostic; a reconstructed capture is not, so skip it.
            auth_refresh_failure = final_diagnostic_has_auth_refresh_failure(raw_text)
        if streaming:
            try:
                with open(raw_json, "w") as out:
                    if result is not None:
                        json.dump(result, out)
                        out.write("\n")
                    else:
                        out.write(raw_text)
            except OSError as e:
                postprocess_failed = True
                print(f"claude-code adapter: raw result write failed: {e}", file=sys.stderr)
        if not streaming:
            try:
                _extract_log(result, raw_text, log_file)
            except OSError as e:
                postprocess_failed = True
                print(f"claude-code adapter: readable log write failed: {e}", file=sys.stderr)
        try:
            _extract_usage(
                result,
                _derived_path(log_file, ".usage.json"),
                usage_session_id,
                results=_result_records(raw_text, result) if result is not None else None,
                resumed=bool(resume_session_id),
                restored=restored,
            )
        except OSError as e:
            postprocess_failed = True
            print(f"claude-code adapter: usage write failed: {e}", file=sys.stderr)

        if stream_resume_failed or resume_postprocess_failed:
            return 1
        if rate_limited:
            return 75
        if policy_blocked or cli_rc == POLICY_BLOCKED_RC:
            print("claude-code adapter: provider policy block", file=sys.stderr)
            return POLICY_BLOCKED_RC
        if transient_failure:
            print("claude-code adapter: transient provider failure", file=sys.stderr)
            return TRANSIENT_FAILURE_RC
        if auth_refresh_failure:
            print("claude-code adapter: credential refresh failure", file=sys.stderr)
            return AUTH_REFRESH_FAILURE_RC
        if cli_rc != 0:
            # Not logged in, an unknown model, and similar CLI failures
            # otherwise reach only the phase log; show the reason where the
            # phase failure is reported. A claude that never started has
            # already printed why.
            if not streaming and result is None:
                plain_output = [line for line in raw_text.splitlines() if line.strip()]
                plain_tail = plain_output[-1] if plain_output else ""
                plain_tail_lines = len(plain_output)
            reason = "" if spawn_failed else _failure_reason(result, plain_tail, plain_tail_lines, log_file, raw_json)
            if reason:
                print(f"claude-code adapter: CLI exited with status {cli_rc}: {reason}", file=sys.stderr)
            # Both are Specular retry contracts, never native CLI passthroughs.
            return 1 if cli_rc in (TRANSIENT_FAILURE_RC, AUTH_REFRESH_FAILURE_RC) else cli_rc
        return 1 if stream_failed or postprocess_failed else 0
    finally:
        if hidden_activity_log is not None:
            with contextlib.suppress(OSError):
                os.remove(hidden_activity_log)
        if tmp_prompt is not None:
            with contextlib.suppress(OSError):
                os.remove(tmp_prompt)


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
__SPECULAR_FILE_END__
cat > 'src/specular/adapters/cursor_cli.py' <<'__SPECULAR_FILE_END__'
"""Adapter: cursor-cli (Cursor CLI, ``cursor-agent``).

Options:
  --prompt=...          Task prompt (mutually exclusive with --prompt-file)
  --prompt-file=FILE    Read prompt from file (mutually exclusive with --prompt)
  --max-turns=N         Accepted for launcher compatibility; ignored
  --claude-alias=NAME   Accepted for launcher compatibility; ignored
  --effort=LEVEL        Accepted; ignored with a warning. Cursor has no effort
                        option: choose the effort in the model slug instead
                        (default: CURSOR_EFFORT)
  --model=NAME          Cursor model slug, e.g. grok-4.7-low; list them with
                        `cursor-agent models` (default: CURSOR_MODEL)
  --log=FILE            Log file path (required)
  --resume-state=PATH   Persist/resume the exact native Cursor chat
  --system-prompt-file=FILE
                        Prepend FILE to the prompt if not already included
  --background          Accepted; caller handles backgrounding
  --help                Show this help

Authenticate first with `cursor-agent login` or set CURSOR_API_KEY.
"""

from __future__ import annotations

import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from dataclasses import replace
from pathlib import Path

if __package__:
    from .utils.json_cli import AdapterArgumentError, AdapterOptions, parse_options, run_json_cli
    from .utils.resume import ResumeStateError, read_session_id
    from .utils.sandbox import wrap as wrap_in_sandbox
else:
    from utils.json_cli import (  # type: ignore[import-not-found, no-redef]
        AdapterArgumentError,
        AdapterOptions,
        parse_options,
        run_json_cli,
    )
    from utils.resume import ResumeStateError, read_session_id  # type: ignore[import-not-found, no-redef]
    from utils.sandbox import wrap as wrap_in_sandbox  # type: ignore[import-not-found, no-redef]

HELP = __doc__
SPECULAR_ROOT = Path(__file__).resolve().parents[3]
# Oldest Cursor CLI build this adapter has been tested with. Older builds are
# still attempted; the adapter only warns.
MIN_TESTED_VERSION = "2026.11.22"
_VERSION_RE = re.compile(r"^(\d{4})\.(\d{1,2})\.(\d{1,2})\b")


def _warn_if_untested_version(executable: str) -> None:
    try:
        result = subprocess.run([executable, "--version"], capture_output=True, text=True, timeout=15, check=False)
    except (OSError, subprocess.TimeoutExpired):
        return  # a missing/hung CLI is reported by the real launch
    match = _VERSION_RE.match(result.stdout.strip())
    minimum = _VERSION_RE.match(MIN_TESTED_VERSION)
    if match is None or minimum is None:
        return
    if tuple(map(int, match.groups())) < tuple(map(int, minimum.groups())):
        print(
            f"cursor-cli adapter: Cursor CLI {result.stdout.strip()} is older than the oldest tested version "
            f"{MIN_TESTED_VERSION}; continuing",
            file=sys.stderr,
        )


def _chats_root(env: dict[str, str]) -> Path:
    """Where Cursor keeps chats: ``<config dir>/chats/<md5 of workspace>/<chat id>/``."""
    configured = env.get("CURSOR_CONFIG_DIR", "").strip()
    if configured:
        return Path(configured).expanduser() / "chats"
    xdg = env.get("XDG_CONFIG_HOME", "").strip()
    if xdg and (Path(xdg) / "cursor" / "chats").is_dir():
        return Path(xdg) / "cursor" / "chats"
    return Path(env.get("HOME") or Path.home()) / ".cursor" / "chats"


# Cursor writes meta.json when it creates a chat and keeps the messages in store.db.
_CHAT_FILES = ("meta.json", "store.db")


def _chat_exists(env: dict[str, str], session_id: str) -> bool | None:
    """Whether Cursor still stores chat ``session_id``; None when that cannot be told.

    Cursor does not reject ``--resume`` of an unknown ID: it silently starts a
    new chat under that ID. Resuming must therefore verify the chat first, or a
    lost or cleaned-up chat would continue with no history while looking resumed.
    """
    root = _chats_root(env)
    if not root.is_dir():
        return None  # unknown storage layout: do not block resume on a guess
    try:
        return any((workspace / session_id / name).is_file() for workspace in root.iterdir() for name in _CHAT_FILES)
    except OSError:
        return None


def _cursor_slug(path: str) -> str:
    """Cursor's name for a directory under projects: every run of other characters becomes one '-'."""
    return re.sub(r"[^a-zA-Z0-9]+", "-", path).strip("-")


def _cursor_project_root(cwd: Path) -> Path:
    """The directory Cursor keeps per-project data for: the nearest one up from cwd holding .git, else cwd."""
    return next((directory for directory in (cwd, *cwd.parents[:-1]) if (directory / ".git").exists()), cwd)


def _cursor_worker_dir(env: dict[str, str], data: Path, root: Path) -> Path:
    """Where Cursor puts the project's worker socket: under projects, shortened to fit a socket path."""
    base = str(data / "projects")
    if len(base) > 83:
        base = str(data)
        if len(base) > 83:
            tmp = (env.get("TMPDIR") or env.get("TMP") or env.get("TEMP") or "/tmp").rstrip("/") or "/"
            base = os.path.join(tmp, ".cursor") if len(os.path.join(tmp, ".cursor")) <= 83 else "/tmp/.cursor"
    path = os.path.join(base, _cursor_slug(str(root)))
    if len(path) > 91:
        path = f"{path[:83]}-{hashlib.sha256(path.encode()).hexdigest()[:7]}"
    return Path(path)


def _sandbox_state_dirs(env: dict[str, str], cwd: Path, extra_dirs: list[str]) -> list[str]:
    """This workspace's Cursor state directories, which a launch may write under SPECULAR_SANDBOX=on.

    Cursor exits unless it can write them. They follow the naming of Cursor CLI
    2026.12.01: its chats, ``chats/<MD5 of cwd>`` in the configuration directory
    (the layout _chat_exists reads), and in ``projects`` under CURSOR_DATA_DIR
    (not the configuration directory) the entries named after cwd (workspace
    trust, transcripts), after its Git root (worker log, MCP approvals), after
    each --add-dir directory (workspace trust), and the worker socket
    directory. Other workspaces' entries stay read-only. The
    directories are created first because srt ignores a write path that does
    not exist.
    """
    data = Path(env.get("CURSOR_DATA_DIR", "").strip() or Path(env.get("HOME") or Path.home()) / ".cursor")
    root = _cursor_project_root(cwd)
    paths = dict.fromkeys(
        [
            _chats_root(env) / hashlib.md5(str(cwd).encode()).hexdigest(),
            data / "projects" / _cursor_slug(str(cwd)),
            data / "projects" / _cursor_slug(str(root)),
            _cursor_worker_dir(env, data, root),
            *(data / "projects" / _cursor_slug(directory) for directory in extra_dirs),
        ]
    )
    for path in paths:
        path.mkdir(parents=True, exist_ok=True)
    return [str(path) for path in paths]


def _extra_workspace_dirs(env: dict[str, str], cwd: Path) -> list[str]:
    """Return existing Specular/target directories outside cwd for --add-dir."""
    candidates = [
        env.get("SPECULAR_ROOT") or str(SPECULAR_ROOT),
        env.get("SPECULAR_TARGET_REPO_DIR", ""),
        env.get("SPECULAR_WORK_DIR", ""),
    ]
    resolved_cwd = cwd.resolve()
    dirs: list[str] = []
    seen: set[Path] = {resolved_cwd}
    for candidate in candidates:
        if not candidate:
            continue
        try:
            path = Path(candidate).expanduser().resolve()
        except OSError:
            continue
        if path.is_dir() and path not in seen:
            dirs.append(str(path))
            seen.add(path)
    return dirs


def _stage_prompt(options: AdapterOptions) -> AdapterOptions:
    """Prepend the pinned rules to the stdin prompt unless the prompt already holds them.

    Cursor has no system-prompt option, and it reads rule files (AGENTS.md,
    .cursor/rules) only from the workspace, which Specular must not modify.
    """
    if options.system_prompt_file is None:
        return options
    system_text = options.system_prompt_file.read_text(encoding="utf-8", errors="replace").strip()
    prompt_text = options.prompt_path.read_text(encoding="utf-8", errors="replace")
    if not system_text or system_text in prompt_text:
        return options
    fd, raw_path = tempfile.mkstemp(prefix="specular-cursor-cli-stdin-", suffix=".txt", text=True)
    staged = Path(raw_path)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as stream:
            stream.write(f"{system_text}\n\n---\n\n{prompt_text}")
    except BaseException:
        staged.unlink(missing_ok=True)
        raise
    return replace(options, prompt_path=staged, temporary_prompt=True)


# The TLC task tools and context tools exist only for one run. Cursor loads a
# plugin directory for a single invocation with --plugin-dir, and the MCP
# servers in the plugin's mcp.json need no approval and are not written to any
# Cursor configuration. Each invocation, including a resume, therefore gets a
# temporary plugin holding the run's servers, and concurrent runs do not
# interact. Cursor names the servers plugin-<directory name>-<server>, so the
# directory name is fixed: a resumed chat then finds the tools under the names
# it used before. The plugin is created next to the run's own TLC tool
# configuration, which holds the same entry: Specular stops an interrupted
# agent with SIGKILL after a short grace period, before the adapter can remove
# the plugin, and a plugin left behind then stays inside the run directory.
PLUGIN_NAME = "specular"
TLC_WAIT_LIMIT_SECONDS = 45
# server name -> Specular's per-run MCP JSON variable
_MCP_SOURCES = {"specular_tlc": "SPECULAR_TLC_TOOL_JSON", "specular_context": "SPECULAR_CONTEXT_MCP_JSON"}
# Context-control phases (specular.context_control.CONTEXT_CONTROL_PHASES) get the context tools.
_CONTEXT_PHASES = {"incremental", "main"}


def _run_servers(env: dict[str, str]) -> dict[str, dict[str, object]]:
    """The Specular MCP server entries this run gets, from Specular's per-run JSON."""
    servers: dict[str, dict[str, object]] = {}
    for server, source in _MCP_SOURCES.items():
        if server == "specular_context" and env.get("SPECULAR_PHASE") not in _CONTEXT_PHASES:
            continue
        try:
            entry = dict(json.loads(env.get(source) or "null")["mcpServers"][server])
        except (ValueError, KeyError, TypeError):
            continue
        if server == "specular_tlc":
            # Cursor ends every MCP tool call after a fixed 60 s; keep each wait_tlc below it.
            server_env = entry.get("env")
            entry["env"] = {
                **(server_env if isinstance(server_env, dict) else {}),
                "SPECULAR_TLC_TOOL_WAIT_LIMIT": str(TLC_WAIT_LIMIT_SECONDS),
            }
        servers[server] = entry
    return servers


def _plugin_location(env: dict[str, str]) -> str | None:
    """The run's TLC tool directory when it exists, else the system temporary directory."""
    config = env.get("SPECULAR_TLC_TOOL_CONFIG", "")
    if config and Path(config).parent.is_dir():
        return str(Path(config).parent)
    return None


def _write_plugin(parent: Path, servers: dict[str, dict[str, object]]) -> Path:
    """Write a Cursor plugin that provides ``servers`` under ``parent``; return its directory."""
    plugin = parent / PLUGIN_NAME
    (plugin / ".cursor-plugin").mkdir(parents=True)
    (plugin / ".cursor-plugin" / "plugin.json").write_text(json.dumps({"name": PLUGIN_NAME}), encoding="utf-8")
    # The context server's entry carries the run's request token.
    fd = os.open(plugin / "mcp.json", os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
    with os.fdopen(fd, "w", encoding="utf-8") as stream:
        json.dump({"mcpServers": servers}, stream, indent=2)
    return plugin


def main(argv: list[str]) -> int:
    if len(argv) == 1 and argv[0] in {"--help", "-h"}:
        print(HELP)
        return 0
    try:
        options = parse_options(
            argv,
            adapter_name="cursor-cli",
            model_env="CURSOR_MODEL",
            effort_env="CURSOR_EFFORT",
        )
    except AdapterArgumentError as exc:
        print(exc, file=sys.stderr)
        return 1

    child_env = os.environ.copy()
    try:
        session_id = read_session_id(
            options.resume_state,
            adapter="cursor-cli",
            cwd=os.getcwd(),
            model=options.model,
            effort=options.effort,
        )
    except ResumeStateError as exc:
        options.cleanup()
        print(f"cursor-cli adapter: {exc}", file=sys.stderr)
        return 1
    if session_id is not None and _chat_exists(child_env, session_id) is False:
        options.cleanup()
        print(
            f"cursor-cli adapter: resume state names Cursor chat {session_id}, but Cursor no longer stores it "
            f"under {_chats_root(child_env)}; refusing to start an empty chat under that ID",
            file=sys.stderr,
        )
        return 1

    if options.effort:
        print(
            f"cursor-cli adapter: Cursor CLI has no effort option, so effort={options.effort!r} is ignored. "
            "Cursor selects the effort with the model name: pass a name that includes it as the model "
            "(--model, CURSOR_MODEL, or the model of a profile), for example grok-4.7-low; "
            "`cursor-agent models` lists the available names",
            file=sys.stderr,
        )
    executable = "cursor-agent"
    _warn_if_untested_version(executable)

    # -p: headless. --trust: skip the workspace-trust prompt. --force: without it
    # Cursor silently rejects shell commands (the run still exits 0).
    # --stream-partial-output: in whole-message mode Cursor joins the text the
    # agent writes after a background command finishes onto its previous
    # message without a separator, hiding the boundary (and a final VERDICT line).
    command = [
        executable,
        "-p",
        "--output-format",
        "stream-json",
        "--stream-partial-output",
        "--trust",
        "--force",
    ]
    if session_id is not None:
        # The exact chat ID captured from this logical turn; never --continue.
        command += ["--resume", session_id]
    if options.model:
        command += ["--model", options.model]
    extra_dirs = _extra_workspace_dirs(child_env, Path.cwd())
    for directory in extra_dirs:
        command += ["--add-dir", directory]

    try:
        stream_options = _stage_prompt(options)
    except OSError as exc:
        options.cleanup()
        print(f"cursor-cli adapter: failed to stage prompt: {exc}", file=sys.stderr)
        return 1
    servers = _run_servers(child_env)
    plugin_parent: Path | None = None
    policy_dir: Path | None = None
    try:
        if servers:
            plugin_parent = Path(tempfile.mkdtemp(prefix="cursor-plugin-", dir=_plugin_location(child_env)))
            command += ["--plugin-dir", str(_write_plugin(plugin_parent, servers))]
        if child_env.get("SPECULAR_SANDBOX", "").lower() == "on":
            # On every launch, even with its own sandbox off, Cursor checks that sandbox
            # with a temporary policy file in CURSOR_SANDBOX_POLICY_DIR and exits if it
            # cannot write it. A directory private to this launch keeps the default,
            # ~/.cursor/sandbox-policies, which also holds the walk cache of Cursor's
            # sandbox, read-only.
            policy_dir = Path(tempfile.mkdtemp(prefix="cursor-sandbox-policies-", dir=_plugin_location(child_env)))
            child_env["CURSOR_SANDBOX_POLICY_DIR"] = str(policy_dir)
            command = wrap_in_sandbox(
                command,
                child_env.get("SPECULAR_WORK_DIR") or os.getcwd(),
                write=[*_sandbox_state_dirs(child_env, Path.cwd(), extra_dirs), str(policy_dir)],
            )
        return run_json_cli("cursor-cli", command, stream_options, child_env=child_env)
    finally:
        options.cleanup()
        stream_options.cleanup()
        if plugin_parent is not None:
            shutil.rmtree(plugin_parent, ignore_errors=True)
        if policy_dir is not None:
            shutil.rmtree(policy_dir, ignore_errors=True)


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
__SPECULAR_FILE_END__
cat > 'src/specular/adapters/opencode.py' <<'__SPECULAR_FILE_END__'
"""Adapter: opencode.

Options:
  --prompt=...          Task prompt (mutually exclusive with --prompt-file)
  --prompt-file=FILE    Read prompt from file (mutually exclusive with --prompt)
  --max-turns=N         Accepted for launcher compatibility; ignored
  --claude-alias=NAME   Accepted for launcher compatibility; ignored
  --effort=LEVEL        OpenCode variant (default: OPENCODE_EFFORT)
  --model=NAME          Provider/model (default: OPENCODE_MODEL)
  --log=FILE            Log file path (required)
  --resume-state=PATH   Persist/resume the exact native OpenCode session
  --system-prompt-file=FILE
                        Add FILE to OpenCode's system prompt (config `instructions`)
  --background          Accepted; caller handles backgrounding
  --help                Show this help
"""

from __future__ import annotations

import json
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

if __package__:
    from .utils.json_cli import AdapterArgumentError, parse_options, run_json_cli
    from .utils.resume import ResumeStateError, read_session_id
else:
    from utils.json_cli import (  # type: ignore[import-not-found, no-redef]
        AdapterArgumentError,
        parse_options,
        run_json_cli,
    )
    from utils.resume import ResumeStateError, read_session_id  # type: ignore[import-not-found, no-redef]

HELP = __doc__
SPECULAR_ROOT = Path(__file__).resolve().parents[3]


def _allow_external_directories(env: dict[str, str]) -> None:
    candidates = [
        env.get("SPECULAR_ROOT") or str(SPECULAR_ROOT),
        env.get("SPECULAR_TARGET_REPO_DIR", ""),
        env.get("SPECULAR_WORK_DIR", ""),
    ]
    directories: list[Path] = []
    seen: set[Path] = set()
    for candidate in candidates:
        if not candidate:
            continue
        try:
            path = Path(candidate).expanduser().resolve()
        except OSError:
            continue
        if path not in seen:
            directories.append(path)
            seen.add(path)
    if not directories:
        return

    raw_permission = env.get("OPENCODE_PERMISSION", "")
    if raw_permission:
        try:
            loaded = json.loads(raw_permission)
        except json.JSONDecodeError:
            # Preserve invalid native configuration so OpenCode reports it
            # instead of silently running with different permissions.
            return
        if isinstance(loaded, str) and loaded == "allow":
            return
        if isinstance(loaded, str) and loaded in {"ask", "deny"}:
            permission: dict[str, object] = {"*": loaded}
        elif isinstance(loaded, dict):
            permission = dict(loaded)
        else:
            return
    else:
        permission = {}

    external = permission.get("external_directory")
    if external == "allow":
        return
    native_rules = (
        dict(external)
        if isinstance(external, dict)
        else {"*": external}
        if isinstance(external, str) and external in {"ask", "deny"}
        else {}
    )
    generated_rules: dict[str, str] = {}
    for directory in directories:
        raw = str(directory)
        if raw not in native_rules:
            generated_rules[raw] = "allow"
        if f"{raw}/**" not in native_rules:
            generated_rules[f"{raw}/**"] = "allow"

    # OpenCode applies the last matching pattern.  Keep every native rule in
    # its original relative position, inserting Specular's paths after the
    # native catch-all (or before all native rules when there is no catch-all).
    # That lets the generated paths override only a default, while later native
    # path-specific denies/asks still win.
    rules: dict[str, object] = {}
    if "*" not in native_rules:
        rules.update(generated_rules)
    for pattern, action in native_rules.items():
        rules[pattern] = action
        if pattern == "*":
            rules.update(generated_rules)
    permission["external_directory"] = rules
    env["OPENCODE_PERMISSION"] = json.dumps(permission, separators=(",", ":"))


def _stage_system_prompt(env: dict[str, str], system_prompt_file: Path | None) -> Path | None:
    """Expose ``system_prompt_file`` through OpenCode's ``instructions`` config.

    OpenCode has no system-prompt flag. Its config ``instructions`` list (paths or
    globs) is read into the system prompt of every request, so the rules survive
    compaction and ``--session`` resumes; config layers concatenate the list, so
    user instruction files are kept. OpenCode globs each path's basename, so the
    file is copied under a fixed, metacharacter-free name into a private
    directory, which the caller removes after the CLI exits. Invalid native
    ``OPENCODE_CONFIG_CONTENT`` is left untouched for OpenCode to report.
    """
    if system_prompt_file is None:
        return None
    try:
        config = json.loads(env.get("OPENCODE_CONFIG_CONTENT") or "{}")
    except json.JSONDecodeError:
        return None
    instructions = config.get("instructions", []) if isinstance(config, dict) else None
    if not isinstance(config, dict) or not isinstance(instructions, list):
        return None
    directory = Path(tempfile.mkdtemp(prefix="specular-opencode-rules-"))
    try:
        copy = directory / "specular-rules.md"
        shutil.copyfile(system_prompt_file, copy)
    except BaseException:
        shutil.rmtree(directory, ignore_errors=True)
        raise
    config["instructions"] = [*instructions, str(copy)]
    env["OPENCODE_CONFIG_CONTENT"] = json.dumps(config)
    return directory


def main(argv: list[str]) -> int:
    if len(argv) == 1 and argv[0] in {"--help", "-h"}:
        print(HELP)
        return 0
    try:
        options = parse_options(
            argv,
            adapter_name="opencode",
            model_env="OPENCODE_MODEL",
            effort_env="OPENCODE_EFFORT",
        )
    except AdapterArgumentError as exc:
        print(exc, file=sys.stderr)
        return 1

    try:
        session_id = read_session_id(
            options.resume_state,
            adapter="opencode",
            cwd=os.getcwd(),
            model=options.model,
            effort=options.effort,
        )
    except ResumeStateError as exc:
        options.cleanup()
        print(f"opencode adapter: {exc}", file=sys.stderr)
        return 1

    # OpenCode auto-rejects permission prompts in non-interactive runs unless
    # this auto-approval flag is present.
    command = ["opencode", "run", "--format=json", "--thinking", "--dangerously-skip-permissions"]
    if session_id is not None:
        # A full stream-emitted ID is exact. Never use OpenCode's --continue,
        # whose "last session" resolution is unsafe under parallel runs.
        command += ["--session", session_id]
    if options.model:
        command += ["--model", options.model]
    if options.effort:
        command += ["--variant", options.effort]
    child_env = os.environ.copy()
    context_config = child_env.get("SPECULAR_CONTEXT_MCP_JSON")
    # Context-control phases (specular.context_control.CONTEXT_CONTROL_PHASES) get the context tools.
    if child_env.get("SPECULAR_PHASE") in {"incremental", "main"} and context_config:
        # Newer OpenCode releases renamed the non-interactive approval flag.
        try:
            help_result = subprocess.run(["opencode", "run", "--help"], capture_output=True, text=True, timeout=10)
            if help_result.returncode == 0 and "--auto" in help_result.stdout + help_result.stderr:
                command[command.index("--dangerously-skip-permissions")] = "--auto"
        except (OSError, subprocess.TimeoutExpired):
            pass  # Keep the existing adapter behavior if help is unavailable.
        entry = json.loads(context_config)["mcpServers"]["specular_context"]
        config = json.loads(child_env.get("OPENCODE_CONFIG_CONTENT") or "{}")
        config.setdefault("mcp", {})["specular_context"] = {
            "type": "local",
            "command": [entry["command"], *entry["args"]],
            "environment": entry["env"],
            "enabled": True,
        }
        child_env["OPENCODE_CONFIG_CONTENT"] = json.dumps(config)
    child_env["OPENCODE_FAKE_VCS"] = "git"
    if child_env.get("SPECULAR_TLC_TOOL_JSON"):
        entry = json.loads(child_env["SPECULAR_TLC_TOOL_JSON"])["mcpServers"]["specular_tlc"]
        config = json.loads(child_env.get("OPENCODE_CONFIG_CONTENT") or "{}")
        config.setdefault("mcp", {})["specular_tlc"] = {
            "type": "local",
            "command": [entry["command"], *entry["args"]],
            "environment": entry["env"],
            "enabled": True,
            "timeout": entry["timeout"],
        }
        child_env["OPENCODE_CONFIG_CONTENT"] = json.dumps(config)
    _allow_external_directories(child_env)
    staged: Path | None = None
    try:
        staged = _stage_system_prompt(child_env, options.system_prompt_file)
    except OSError as exc:
        # The rules still lead the task prompt; only the system-prompt copy is lost.
        print(f"opencode adapter: system prompt not staged ({exc}); continuing without it", file=sys.stderr)
    try:
        return run_json_cli("opencode", command, options, child_env=child_env)
    finally:
        if staged is not None:
            shutil.rmtree(staged, ignore_errors=True)


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
__SPECULAR_FILE_END__
cat > 'src/specular/adapters/pi.py' <<'__SPECULAR_FILE_END__'
"""Adapter: pi.

Options:
  --prompt=...          Task prompt (mutually exclusive with --prompt-file)
  --prompt-file=FILE    Read prompt from file (mutually exclusive with --prompt)
  --max-turns=N         Accepted for launcher compatibility; ignored
  --claude-alias=NAME   Accepted for launcher compatibility; ignored
  --effort=LEVEL        Pi thinking level (default: PI_EFFORT)
  --model=NAME          Provider/model (default: PI_MODEL)
  --log=FILE            Log file path (required)
  --resume-state=PATH   Persist/resume the exact native Pi session
  --system-prompt-file=FILE
                        Append FILE to Pi's system prompt (--append-system-prompt)
  --background          Accepted; caller handles backgrounding
  --help                Show this help
"""

from __future__ import annotations

import os
import sys
from pathlib import Path

if __package__:
    from .utils.json_cli import AdapterArgumentError, parse_options, run_json_cli
    from .utils.resume import ResumeStateError, read_session_id
else:
    from utils.json_cli import (  # type: ignore[import-not-found, no-redef]
        AdapterArgumentError,
        parse_options,
        run_json_cli,
    )
    from utils.resume import ResumeStateError, read_session_id  # type: ignore[import-not-found, no-redef]

HELP = __doc__


def main(argv: list[str]) -> int:
    if len(argv) == 1 and argv[0] in {"--help", "-h"}:
        print(HELP)
        return 0
    try:
        options = parse_options(
            argv,
            adapter_name="pi",
            model_env="PI_MODEL",
            effort_env="PI_EFFORT",
        )
    except AdapterArgumentError as exc:
        print(exc, file=sys.stderr)
        return 1

    try:
        session_id = read_session_id(
            options.resume_state,
            adapter="pi",
            cwd=os.getcwd(),
            model=options.model,
            effort=options.effort,
        )
    except ResumeStateError as exc:
        options.cleanup()
        print(f"pi adapter: {exc}", file=sys.stderr)
        return 1

    command = ["pi", "--print", "--mode", "json"]
    if os.environ.get("SPECULAR_TLC_TOOL_EXTENSION"):
        command += ["--extension", os.environ["SPECULAR_TLC_TOOL_EXTENSION"]]
    # Context-control phases (specular.context_control.CONTEXT_CONTROL_PHASES) get the context tools.
    if os.environ.get("SPECULAR_PHASE") in {"incremental", "main"} and os.environ.get("SPECULAR_CONTEXT_REQUEST"):
        command += ["--extension", str(Path(__file__).resolve().parents[3] / "tools/context_control/pi-extension.js")]
    if options.resume_state is None:
        # Preserve the standalone adapter's historical ephemeral behavior.
        command.append("--no-session")
    elif session_id is not None:
        # Pi accepts either a session path or ID. The full ID captured from
        # this logical turn avoids its unsafe --continue/latest selection.
        command += ["--session", session_id]
    command.append("--approve")
    if options.model:
        command += ["--model", options.model]
    if options.effort:
        command += ["--thinking", options.effort]
    if options.system_prompt_file is not None:
        # Pi's documented `--append-system-prompt <text|path>` appends an existing
        # file's contents. Pi rebuilds its system prompt on every launch, including
        # `--session` resumes, so passing it each time keeps the rules after compaction.
        command += ["--append-system-prompt", str(options.system_prompt_file)]
    return run_json_cli("pi", command, options)


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
__SPECULAR_FILE_END__
cat > 'src/specular/adapters/utils/__init__.py' <<'__SPECULAR_FILE_END__'
"""Shared implementation details for Specular agent adapters."""
__SPECULAR_FILE_END__
cat > 'src/specular/adapters/utils/claude_usage.py' <<'__SPECULAR_FILE_END__'
"""Reduce Claude Code session totals to the usage of one invocation.

On ``--resume`` Claude Code restores the running totals saved in the session
transcript (its last ``cost-state`` record), so the ``total_cost_usd`` and
``modelUsage`` of a resumed invocation also count every earlier invocation of
the session. Specular records usage per invocation, so a result is reduced to
what its own process added:

1. A fresh session's totals are already per invocation; its final result's
   running total is exact.
2. For a resumed session, ``model_usage_since_last_result`` (stream-json
   results of recent CLI versions) states what the process counted since its
   previous result; summed over every result from ``result_index`` 0 it is the
   invocation's usage. A missing result (a gap in ``result_index``) loses usage.
3. Otherwise a resumed result is reduced by the totals the CLI restored, read
   from the transcript before launch.

A resumed result with neither source has no known per-invocation cost.
Stdlib only: the adapter runs under any python3 without an install.
"""

from __future__ import annotations

import glob
import json
import math
import unicodedata
from collections.abc import Mapping, Sequence
from pathlib import Path

# Running-total fields of a modelUsage entry. Other fields (context window,
# pricing basis, canonical model) describe the latest request and are copied.
_ADDITIVE_FIELDS = (
    "inputTokens",
    "outputTokens",
    "thinkingTokens",
    "cacheReadInputTokens",
    "cacheCreationInputTokens",
    "cacheCreationEphemeral5mInputTokens",
    "cacheCreationEphemeral1hInputTokens",
    "webSearchRequests",
    "costUSD",
)
# Float noise in the CLI's cost sums; anything below this is not a reset.
_COST_TOLERANCE = 1e-9
# The fields and bounds Claude Code requires of a ``cost-state`` record before
# restoring it on resume (2.1.316 transcript schema); it skips any other record.
_STATE_LIMIT = 1e15
_STATE_COST_LIMIT = 1e9
_STATE_FIELDS = (
    "totalAPIDuration",
    "totalAPIDurationWithoutRetries",
    "totalToolDuration",
    "totalLinesAdded",
    "totalLinesRemoved",
    "totalDuration",
    "startTime",
)
_STATE_MODEL_FIELDS = (
    "inputTokens",
    "outputTokens",
    "cacheReadInputTokens",
    "cacheCreationInputTokens",
    "webSearchRequests",
    "costUSD",
)
_STATE_OPTIONAL_MODEL_FIELDS = (
    "thinkingTokens",
    "cacheCreationEphemeral5mInputTokens",
    "cacheCreationEphemeral1hInputTokens",
)
_STATE_SUMMED_FIELDS = ("inputTokens", "outputTokens", "cacheReadInputTokens", "cacheCreationInputTokens")


def _number(value: object) -> float | None:
    if isinstance(value, bool) or not isinstance(value, (int, float)):
        return None
    number = float(value)
    return number if math.isfinite(number) and number >= 0 else None


def session_transcript(config_dir: str | Path, session_id: str) -> Path | None:
    """The single native transcript of *session_id* under *config_dir*, if any."""
    if not session_id or "/" in session_id or session_id in {".", ".."}:
        return None
    try:
        matches = [path for path in (Path(config_dir) / "projects").glob(f"*/{glob.escape(session_id)}.jsonl")]
        files = [path for path in matches if path.is_file()]
    except OSError:
        return None
    return files[0] if len(files) == 1 else None


def _bounded(value: object, limit: float = _STATE_LIMIT) -> bool:
    number = _number(value)
    return number is not None and number <= limit


def _restorable_cost_state(record: Mapping[str, object], session_id: str) -> bool:
    """Whether the CLI would restore *record* (mirrors its cost-state schema)."""
    if record.get("type") != "cost-state" or record.get("sessionId") != session_id:
        return False
    if not _bounded(record.get("totalCostUSD"), _STATE_COST_LIMIT):
        return False
    if not all(_bounded(record.get(field)) for field in _STATE_FIELDS):
        return False
    if "hasUnknownModelCost" in record and not isinstance(record["hasUnknownModelCost"], bool):
        return False
    models = record.get("modelUsage")
    if not isinstance(models, dict):
        return False
    for model, entry in models.items():
        if not model or any(unicodedata.category(char) in {"Cc", "Cf"} for char in model):
            return False
        if not isinstance(entry, dict) or not all(_bounded(entry.get(field)) for field in _STATE_MODEL_FIELDS):
            return False
        if not all(field not in entry or _bounded(entry[field]) for field in _STATE_OPTIONAL_MODEL_FIELDS):
            return False
    return all(
        math.fsum(_number(entry[field]) or 0.0 for entry in models.values()) <= _STATE_LIMIT
        for field in _STATE_SUMMED_FIELDS
    )


def restored_totals(config_dir: str | Path, session_id: str) -> dict[str, object] | None:
    """Totals ``claude --resume <session_id>`` starts from, or None when unknown.

    The CLI restores the transcript's last ``cost-state`` record for the session
    that satisfies its schema, skipping malformed ones; a transcript without one
    restores nothing (zero totals).
    """
    transcript = session_transcript(config_dir, session_id)
    if transcript is None:
        return None
    restored: dict[str, object] = {"total_cost_usd": 0.0, "model_usage": {}}
    try:
        with transcript.open(encoding="utf-8", errors="replace") as source:
            for line in source:
                if '"cost-state"' not in line:
                    continue
                try:
                    record = json.loads(line)
                except ValueError:
                    continue
                if isinstance(record, dict) and _restorable_cost_state(record, session_id):
                    restored = {"total_cost_usd": float(record["totalCostUSD"]), "model_usage": record["modelUsage"]}
    except (OSError, UnicodeError):
        return None
    return restored


def _combine(left: object, right: object, sign: int) -> int | float | None:
    """left + sign * right for two valid counts, keeping integer counts integral."""
    first = _number(left)
    second = _number(right)
    if first is None or second is None:
        return None
    if isinstance(left, int) and isinstance(right, int):
        return left + sign * right
    return first + sign * second


def _sum_models(snapshots: Sequence[Mapping[str, object]]) -> dict[str, dict[str, object]] | None:
    total: dict[str, dict[str, object]] = {}
    for snapshot in snapshots:
        for model, entry in snapshot.items():
            if not isinstance(entry, dict):
                return None
            merged = total.setdefault(model, {})
            for key, value in entry.items():
                if key not in _ADDITIVE_FIELDS:
                    merged[key] = value
                    continue
                combined = _combine(merged.get(key, 0), value, 1)
                if combined is None:
                    return None
                merged[key] = combined
    return total


def _subtract_models(
    current: Mapping[str, object], restored: Mapping[str, object]
) -> dict[str, dict[str, object]] | None:
    added: dict[str, dict[str, object]] = {}
    for model, entry in current.items():
        if not isinstance(entry, dict):
            return None
        before = restored.get(model, {})
        if not isinstance(before, dict):
            return None
        delta: dict[str, object] = {}
        changed = False
        for key, value in entry.items():
            if key not in _ADDITIVE_FIELDS:
                delta[key] = value
                continue
            difference = _combine(value, before.get(key, 0), -1)
            if difference is None:
                return None
            tolerance = _COST_TOLERANCE if key == "costUSD" else 0
            if difference < -tolerance:
                return None  # The running total was reset; the restore point is unknown.
            difference = max(difference, 0)
            changed = changed or difference > 0
            delta[key] = difference
        if changed:
            added[model] = delta
    for model in restored:
        if model not in current:
            return None  # A restored model vanished, so these totals are not a continuation.
    return added


def _token_usage(models: Mapping[str, dict[str, object]]) -> dict[str, int]:
    def total(key: str) -> int:
        return sum(int(_number(entry.get(key, 0)) or 0) for entry in models.values())

    return {
        "input_tokens": total("inputTokens"),
        "cache_creation_input_tokens": total("cacheCreationInputTokens"),
        "cache_read_input_tokens": total("cacheReadInputTokens"),
        "output_tokens": total("outputTokens"),
    }


def _model_cost(models: Mapping[str, dict[str, object]]) -> float | None:
    costs = [_number(entry.get("costUSD")) for entry in models.values()]
    if any(cost is None for cost in costs):
        return None
    return math.fsum(cost for cost in costs if cost is not None)


def invocation_usage(
    results: Sequence[Mapping[str, object]],
    *,
    resumed: bool,
    restored: Mapping[str, object] | None,
) -> dict[str, object]:
    """Usage fields for one invocation from its result records (last = final).

    Returns ``total_cost_usd``, ``usage`` and ``model_usage`` for this
    invocation, plus ``usage_scope``, ``cost_basis`` and, for a resumed session,
    the CLI's ``session_total_cost_usd``. ``total_cost_usd`` is None when the
    invocation's own cost cannot be determined.
    """
    final = results[-1]
    reported_models = final.get("modelUsage")
    fields: dict[str, object] = {"usage_scope": "invocation"}
    if resumed:
        fields["session_total_cost_usd"] = final.get("total_cost_usd")

    if not resumed:
        return {
            "total_cost_usd": final.get("total_cost_usd", 0),
            "usage": final.get("usage", {}),
            "model_usage": reported_models if reported_models is not None else {},
            **fields,
            "cost_basis": "new_session",
        }

    since = [result.get("model_usage_since_last_result") for result in results]
    # Each result states only the usage since the previous one, so the sum is
    # complete only when every result of the process was observed.
    numbered = [result.get("result_index") for result in results] == list(range(len(results))) and all(
        type(result.get("result_index")) is int for result in results
    )
    if numbered and all(isinstance(snapshot, dict) for snapshot in since):
        models = _sum_models([snapshot for snapshot in since if isinstance(snapshot, dict)])
        if models is not None:
            return {
                "total_cost_usd": _model_cost(models),
                "usage": _token_usage(models),
                "model_usage": models,
                **fields,
                "cost_basis": "model_usage_since_last_result",
            }

    reported_cost = _number(final.get("total_cost_usd"))
    restored_cost = _number(restored.get("total_cost_usd")) if restored is not None else None
    restored_models = restored.get("model_usage") if restored is not None else None
    if (
        reported_cost is not None
        and restored_cost is not None
        and isinstance(reported_models, dict)
        and isinstance(restored_models, dict)
        and reported_cost + _COST_TOLERANCE >= restored_cost
    ):
        models = _subtract_models(reported_models, restored_models)
        if models is not None:
            return {
                "total_cost_usd": max(reported_cost - restored_cost, 0.0),
                "usage": _token_usage(models),
                "model_usage": models,
                **fields,
                "cost_basis": "restored_session_totals",
            }

    return {
        "total_cost_usd": None,
        "usage": {},
        "model_usage": {},
        **fields,
        "cost_basis": "unavailable",
        "usage_complete": False,
    }
__SPECULAR_FILE_END__
cat > 'src/specular/adapters/utils/copilot_usage.py' <<'__SPECULAR_FILE_END__'
"""Read cumulative Copilot CLI token usage without exporting session content."""

from __future__ import annotations

import contextlib
import json
import os
import sqlite3
import sys
import tempfile
from collections.abc import Mapping
from pathlib import Path

from .text import summary

_REQUIRED_COLUMNS = frozenset(
    {
        "session_id",
        "model",
        "copilot_usage_model",
        "input_tokens",
        "output_tokens",
        "cache_read_tokens",
        "cache_write_tokens",
        "reasoning_tokens",
        "total_nano_aiu",
        "duration_ms",
    }
)
_NANO_AIU_PER_AI_CREDIT = 1_000_000_000
_NANO_AIU_PER_USD = 100_000_000_000


def database_path(environment: Mapping[str, str]) -> Path | None:
    root = environment.get("COPILOT_HOME")
    if not root:
        home = environment.get("HOME")
        if not home:
            return None
        root = str(Path(home) / ".copilot")
    return Path(root) / "session-store.db"


def _empty_payload(session_id: str | None, warning: str) -> dict[str, object]:
    return {
        "agent": "copilot-cli",
        "session_id": session_id,
        "total_cost_usd": None,
        "usage": {},
        "usage_complete": False,
        "usage_scope": "unavailable",
        "usage_warning": warning,
    }


def _nonnegative(value: object) -> int:
    if isinstance(value, bool) or not isinstance(value, int) or value < 0:
        raise ValueError("Copilot usage database contains an invalid token count")
    return value


def _open_read_only(path: Path) -> sqlite3.Connection:
    resolved = path.resolve(strict=True)
    connection = sqlite3.connect(f"{resolved.as_uri()}?mode=ro", uri=True)
    connection.execute("PRAGMA query_only = ON")
    connection.execute("PRAGMA busy_timeout = 5000")
    return connection


def collect_usage(session_id: str | None, path: Path | None) -> dict[str, object]:
    if not session_id:
        return _empty_payload(None, "Copilot session ID unavailable; token usage was not collected")
    if path is None:
        return _empty_payload(session_id, "Copilot home directory unavailable; token usage was not collected")
    try:
        with _open_read_only(path) as connection:
            columns = {str(row[1]) for row in connection.execute("PRAGMA table_info(assistant_usage_events)")}
            if not _REQUIRED_COLUMNS.issubset(columns):
                return _empty_payload(session_id, "Copilot usage database schema is unsupported")
            rows = list(
                connection.execute(
                    """
                    SELECT
                        COALESCE(copilot_usage_model, model) AS usage_model,
                        COUNT(*) AS request_count,
                        SUM(input_tokens) AS input_tokens,
                        SUM(output_tokens) AS output_tokens,
                        SUM(cache_read_tokens) AS cache_read_tokens,
                        SUM(cache_write_tokens) AS cache_write_tokens,
                        SUM(COALESCE(reasoning_tokens, 0)) AS reasoning_tokens,
                        SUM(COALESCE(total_nano_aiu, 0)) AS total_nano_aiu,
                        SUM(COALESCE(duration_ms, 0)) AS duration_ms,
                        SUM(
                            CASE
                                WHEN input_tokens IS NULL
                                  OR output_tokens IS NULL
                                  OR cache_read_tokens IS NULL
                                  OR cache_write_tokens IS NULL
                                  OR total_nano_aiu IS NULL
                                  OR input_tokens < 0
                                  OR output_tokens < 0
                                  OR cache_read_tokens < 0
                                  OR cache_write_tokens < 0
                                  OR COALESCE(reasoning_tokens, 0) < 0
                                  OR total_nano_aiu < 0
                                  OR input_tokens < cache_read_tokens + cache_write_tokens
                                THEN 1 ELSE 0
                            END
                        ) AS invalid_rows,
                        SUM(CASE WHEN reasoning_tokens IS NULL THEN 1 ELSE 0 END) AS missing_reasoning_rows
                    FROM assistant_usage_events
                    WHERE session_id = ?
                    GROUP BY COALESCE(copilot_usage_model, model)
                    ORDER BY usage_model
                    """,
                    (session_id,),
                )
            )
    except (OSError, sqlite3.Error) as exc:
        return _empty_payload(session_id, f"Copilot usage database unavailable: {summary(str(exc), None)}")

    if not rows:
        return _empty_payload(session_id, "Copilot usage database has no events for this session")

    input_tokens = 0
    cached_input_tokens = 0
    cache_write_input_tokens = 0
    output_tokens = 0
    reasoning_output_tokens = 0
    total_nano_aiu = 0
    duration_ms = 0
    request_count = 0
    missing_reasoning_rows = 0
    model_usage: dict[str, object] = {}
    for row in rows:
        model = row[0]
        if not isinstance(model, str) or not model:
            return _empty_payload(session_id, "Copilot usage database contains an invalid model identifier")
        try:
            (
                model_requests,
                model_input,
                model_output,
                model_cached,
                model_cache_write,
                model_reasoning,
                model_nano_aiu,
                model_duration,
                invalid_rows,
                model_missing_reasoning,
            ) = (_nonnegative(value) for value in row[1:])
        except ValueError as exc:
            return _empty_payload(session_id, str(exc))
        if invalid_rows:
            return _empty_payload(session_id, "Copilot usage database contains incomplete or inconsistent billing data")
        model_uncached = model_input - model_cached - model_cache_write
        model_ai_credits = model_nano_aiu / _NANO_AIU_PER_AI_CREDIT
        request_count += model_requests
        input_tokens += model_uncached
        cached_input_tokens += model_cached
        cache_write_input_tokens += model_cache_write
        output_tokens += model_output
        reasoning_output_tokens += model_reasoning
        total_nano_aiu += model_nano_aiu
        duration_ms += model_duration
        missing_reasoning_rows += model_missing_reasoning
        model_usage[model] = {
            "request_count": model_requests,
            "input_tokens": model_uncached,
            "cached_input_tokens": model_cached,
            "cache_write_input_tokens": model_cache_write,
            "output_tokens": model_output,
            "reasoning_output_tokens": model_reasoning,
            "total_tokens": model_input + model_output,
            "total_nano_aiu": model_nano_aiu,
            "ai_credits": model_ai_credits,
            "total_cost_usd": model_nano_aiu / _NANO_AIU_PER_USD,
            "duration_ms": model_duration,
        }

    ai_credits = total_nano_aiu / _NANO_AIU_PER_AI_CREDIT
    payload: dict[str, object] = {
        "agent": "copilot-cli",
        "session_id": session_id,
        "total_cost_usd": total_nano_aiu / _NANO_AIU_PER_USD,
        "usage": {
            "input_tokens": input_tokens,
            "cached_input_tokens": cached_input_tokens,
            "cache_write_input_tokens": cache_write_input_tokens,
            "output_tokens": output_tokens,
            "reasoning_output_tokens": reasoning_output_tokens,
            "total_tokens": input_tokens + cached_input_tokens + cache_write_input_tokens + output_tokens,
        },
        "usage_complete": True,
        "usage_scope": "session_cumulative",
        "request_count": request_count,
        "total_nano_aiu": total_nano_aiu,
        "ai_credits": ai_credits,
        "duration_ms": duration_ms,
        "model_usage": model_usage,
    }
    if missing_reasoning_rows:
        payload["reasoning_usage_complete"] = False
        payload["usage_warning"] = (
            f"{missing_reasoning_rows} Copilot usage event(s) omitted reasoning-token telemetry; "
            "total tokens remain complete because Copilot output tokens include reasoning"
        )
    else:
        payload["reasoning_usage_complete"] = True
    return payload


def write_usage(path: Path, payload: dict[str, object]) -> None:
    temporary: Path | None = None
    try:
        path.parent.mkdir(parents=True, exist_ok=True)
        fd, raw_path = tempfile.mkstemp(prefix=f".{path.name}.", suffix=".tmp", dir=path.parent)
        temporary = Path(raw_path)
        with os.fdopen(fd, "w", encoding="utf-8") as stream:
            json.dump(payload, stream, indent=2, sort_keys=True)
            stream.write("\n")
        os.replace(temporary, path)
        temporary = None
    finally:
        if temporary is not None:
            with contextlib.suppress(OSError):
                temporary.unlink()


def main(argv: list[str]) -> int:
    if len(argv) != 2:
        print("usage: python -m specular.adapters.utils.copilot_usage SESSION_ID LOG_FILE", file=sys.stderr)
        return 2
    session_id = argv[0] or None
    usage_path = Path(argv[1]).with_suffix(".usage.json")
    payload = collect_usage(session_id, database_path(os.environ))
    try:
        write_usage(usage_path, payload)
    except OSError as exc:
        print(f"copilot-cli adapter: usage write failed: {summary(str(exc), None)}", file=sys.stderr)
        return 1
    warning = payload.get("usage_warning")
    if isinstance(warning, str):
        print(f"copilot-cli adapter: usage warning: {warning}", file=sys.stderr)
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
__SPECULAR_FILE_END__
cat > 'src/specular/adapters/utils/event_stream.py' <<'__SPECULAR_FILE_END__'
"""Tee adapter JSONL into activity, readable, and usage logs.

The `.activity.jsonl` sidecar holds the useful adapter event stream, minus
tool-result echo records (see `_is_tool_echo`). Pi's cumulative
`message_update` snapshots are reduced to their incremental event before they
are persisted. Non-JSON diagnostics still reach the sidecar and readable log.
"""

from __future__ import annotations

import contextlib
import json
import re
import sys
from collections import deque
from collections.abc import Callable, Iterable
from dataclasses import dataclass
from pathlib import Path
from typing import BinaryIO, TextIO, cast

from .policy import (
    PLAIN_POLICY_DIAGNOSTIC_RC,
    POLICY_BLOCKED_RC,
    final_diagnostic_has_policy_block,
    looks_claude_safeguard_block,
    looks_policy_blocked,
    refusal_policy_block,
)
from .resume import RESUME_STATE_FAILURE_RC, ResumeStateError, capture_session_id
from .text import SUMMARY_LIMIT, readable, readable_fragment, summary, tool_summary
from .transient import (
    PLAIN_TRANSIENT_DIAGNOSTIC_RC,
    TRANSIENT_FAILURE_RC,
    final_diagnostic_has_transient_failure,
    looks_transient,
)
from .usage import PiSubagentResult, UsageTotals, accumulate_usage, pi_subagent_results


@dataclass(frozen=True)
class StreamStatus:
    activity_ok: bool
    log_ok: bool
    resume_ok: bool
    terminal_record: object | None
    structured_error: str | None
    rate_limit_error: str | None
    policy_block_error: str | None
    plain_policy_block_error: str | None
    transient_error: str | None
    plain_transient_error: str | None
    session_id: str | None
    successful_terminal: bool
    terminal_error: str | None
    plain_diagnostics: tuple[str, ...]
    # The CLI's last non-JSON line after its final JSON event, and how many
    # non-blank lines that trailing run has.
    final_plain_diagnostic: str
    final_plain_line_count: int
    subagent_results: tuple[PiSubagentResult, ...]
    usage: dict[str, object]


@dataclass(frozen=True)
class _LogEvent:
    text: str = ""
    fragment: bool = False
    message_end: bool = False


_INVALID_RECORD = object()
# Enough trailing non-JSON lines to reach a diagnostic past its ID trailers.
_PLAIN_DIAGNOSTIC_TAIL_LINES = 8


def _line_event(text: str) -> _LogEvent:
    return _LogEvent(text=text)


def _text_event(text: str, concise: bool) -> _LogEvent:
    return _line_event(summary(text) if concise else readable(text))


def _diagnostic_message(value: object) -> str:
    """Extract the human-readable part of a structured adapter error."""
    if isinstance(value, str):
        return value
    if isinstance(value, dict):
        message = value.get("message")
        if isinstance(message, str):
            return message
    return ""


def _diagnostic_event(kind: str, message: str, concise: bool) -> list[_LogEvent]:
    text = _text_event(message, concise).text
    return [_line_event(f"adapter {kind}: {text}")] if text else []


def _claude_events(record: object, concise: bool) -> list[_LogEvent]:
    if not isinstance(record, dict):
        return []
    if record.get("type") == "result":
        result = record.get("result")
        return [_text_event(result, concise)] if isinstance(result, str) else []
    if record.get("type") != "assistant":
        return []
    message = record.get("message")
    content = message.get("content") if isinstance(message, dict) else None
    if not isinstance(content, list):
        return []
    events: list[_LogEvent] = []
    for block in content:
        if not isinstance(block, dict):
            continue
        text = block.get("text")
        name = block.get("name")
        if block.get("type") == "text" and isinstance(text, str):
            events.append(_text_event(text, concise))
        elif block.get("type") == "tool_use" and isinstance(name, str):
            events.append(_line_event(tool_summary(name, block.get("input"))))
    return events


def _copilot_events(record: object, concise: bool) -> list[_LogEvent]:
    if not isinstance(record, dict):
        return []
    if record.get("type") == "session.task_complete":
        data = record.get("data")
        if isinstance(data, dict) and data.get("success") is True and isinstance(data.get("summary"), str):
            return [_text_event(data["summary"], concise)]
    data = record.get("data")
    if record.get("type") == "session.error":
        if not isinstance(data, dict):
            return _diagnostic_event("error", _diagnostic_message(record), concise)
        message = _diagnostic_message(data)
        error_type = data.get("errorType")
        status_code = data.get("statusCode")
        details: list[str] = []
        if isinstance(error_type, str) and error_type:
            details.append(summary(error_type, 60))
        if isinstance(status_code, int):
            details.append(f"HTTP {status_code}")
        if details:
            message = f"{' / '.join(details)}: {message}" if message else " / ".join(details)
        return _diagnostic_event("error", message, concise)
    if not isinstance(data, dict):
        return []
    content = data.get("content")
    tool_name = data.get("toolName")
    if record.get("type") == "assistant.message" and isinstance(content, str):
        return [_text_event(content, concise)]
    if record.get("type") == "tool.execution_start" and isinstance(tool_name, str):
        if tool_name == "report_intent":
            return []
        return [_line_event(tool_summary(tool_name, data.get("arguments")))]
    return []


def _codex_events(record: object, concise: bool) -> list[_LogEvent]:
    if not isinstance(record, dict):
        return []
    record_type = record.get("type")
    if record_type == "error":
        return _diagnostic_event("error", _diagnostic_message(record), concise)
    if record_type == "turn.failed":
        return _diagnostic_event("error", _diagnostic_message(record.get("error")), concise)
    if record_type not in {"item.started", "item.updated", "item.completed"}:
        return []
    item = record.get("item")
    if not isinstance(item, dict):
        return []
    item_type = item.get("type")
    if item_type == "error":
        # Codex explicitly defines error items as non-fatal notifications. They
        # still belong in agent.log, but only a terminal turn.failed event should
        # turn an otherwise successful CLI invocation into a failure.
        return _diagnostic_event("warning", _diagnostic_message(item), concise)
    if record_type == "item.completed" and item_type == "agent_message":
        text = item.get("text")
        return [_text_event(text, concise)] if isinstance(text, str) else []
    if record_type != "item.started" or not isinstance(item_type, str):
        return []
    if item_type == "command_execution":
        return [_line_event(tool_summary(item_type, {"command": item.get("command")}))]
    if item_type in {"mcp_tool_call", "web_search"}:
        name = item.get("tool") or item_type
        return [_line_event(tool_summary(str(name), item.get("arguments")))]
    return []


def _opencode_events(record: object, concise: bool) -> list[_LogEvent]:
    if not isinstance(record, dict):
        return []
    if record.get("type") == "error":
        error = record.get("error")
        message = _diagnostic_message(error)
        if isinstance(error, dict):
            message = _diagnostic_message(error.get("data")) or message
            name = error.get("name")
            if not message and isinstance(name, str):
                message = name
        return _diagnostic_event("error", message, concise)
    part = record.get("part")
    if not isinstance(part, dict):
        return []
    if part.get("type") == "text":
        text = part.get("text")
        return [_text_event(text, concise)] if isinstance(text, str) else []
    if part.get("type") != "tool":
        return []
    name = part.get("tool")
    state = part.get("state")
    arguments = state.get("input") if isinstance(state, dict) else None
    events = [_line_event(tool_summary(name, arguments))] if isinstance(name, str) else []
    if isinstance(state, dict) and state.get("status") == "error":
        error = _diagnostic_message(state.get("error"))
        if error:
            tool_name = summary(name, 60) if isinstance(name, str) else "tool"
            events.extend(_diagnostic_event("tool error", f"{tool_name}: {error}", concise))
    return events


def _pi_message_text(message: object) -> str:
    if not isinstance(message, dict) or message.get("role") != "assistant":
        return ""
    content = message.get("content")
    if isinstance(content, str):
        return content
    if not isinstance(content, list):
        return ""
    return "".join(
        text
        for block in content
        if isinstance(block, dict) and block.get("type") == "text" and isinstance((text := block.get("text")), str)
    )


def _pi_terminal_error(record: object) -> str | None:
    if not isinstance(record, dict) or record.get("type") != "message_end":
        return None
    message = record.get("message")
    if not isinstance(message, dict) or message.get("role") != "assistant":
        return None
    reason = message.get("stopReason")
    if not isinstance(reason, str) or reason.casefold() not in {"error", "aborted"}:
        return None
    detail = message.get("errorMessage")
    if not isinstance(detail, str) or not detail.strip():
        detail = f"assistant stopped with stopReason {reason}"
    return summary(detail, None)


def _pi_successful_terminating_tool(record: object) -> bool:
    """Whether Pi completed a tool that explicitly ends the agent loop."""
    if not isinstance(record, dict) or record.get("type") != "tool_execution_end":
        return False
    if record.get("isError") is not False:
        return False
    result = record.get("result")
    return isinstance(result, dict) and result.get("terminate") is True


def _pi_tool_result_text(result: object) -> str:
    if not isinstance(result, dict):
        return ""
    content = result.get("content")
    if isinstance(content, str):
        return content
    if not isinstance(content, list):
        return ""
    return "".join(
        text
        for block in content
        if isinstance(block, dict) and block.get("type") == "text" and isinstance((text := block.get("text")), str)
    )


# Plan usage limits that reset on their own count as rate limits: Codex's
# "You've hit your usage limit. ... Try again at <time>." (usage_limit_reached)
# and OpenCode Go's "5-hour usage limit reached" carry no 429 or "rate limit"
# in the text. Exhausted credits and spend caps need someone to act, so they
# stay ordinary failures.
_RATE_LIMIT_RE = re.compile(
    r"(?:\b429\b|rate[\s_-]*limit|too many requests|quota|resource[\s_-]*exhausted|"
    r"insufficient[\s_-]*quota|usage[\s_-]*limit)",
    re.IGNORECASE,
)


def _looks_rate_limited(value: object, depth: int = 0) -> bool:
    """Inspect only fields inside a structured provider error."""
    if depth > 3:
        return False
    if isinstance(value, str):
        return bool(_RATE_LIMIT_RE.search(value))
    if not isinstance(value, dict):
        return False
    for key in ("statusCode", "status_code", "status"):
        status_code = value.get(key)
        if status_code == 429 or status_code == "429":
            return True
    # errorType/errorCode: Copilot's session.error (e.g. "rate_limit",
    # "user_weekly_rate_limited"), whose message need not name the limit.
    for key in ("name", "type", "code", "errorType", "errorCode", "message", "errorMessage", "responseBody"):
        if _looks_rate_limited(value.get(key), depth + 1):
            return True
    return any(_looks_rate_limited(value.get(key), depth + 1) for key in ("data", "error"))


def _policy_diagnostic(value: object, depth: int = 0) -> str:
    """Extract a readable diagnostic from an already classified error payload."""
    if depth > 4:
        return ""
    if isinstance(value, str):
        return summary(value, None)
    if not isinstance(value, dict):
        return ""
    for key in ("message", "errorMessage", "error_message", "result", "responseBody", "response_body"):
        message = value.get(key)
        if isinstance(message, str) and message.strip():
            return summary(message, None)
    for key in ("data", "error", "cause", "body", "response"):
        diagnostic = _policy_diagnostic(value.get(key), depth + 1)
        if diagnostic:
            return diagnostic
    for key in ("code", "errorCode", "error_code", "errorType", "error_type", "name", "type"):
        code = value.get(key)
        if isinstance(code, str) and looks_policy_blocked(code):
            return summary(code, None)
    return ""


def _claude_result_failed(record: dict[str, object]) -> bool:
    if record.get("type") != "result":
        return False
    subtype = record.get("subtype")
    api_status = record.get("api_error_status")
    return (
        record.get("is_error") is True
        or (isinstance(subtype, str) and subtype.casefold().startswith("error"))
        or record.get("terminal_reason") == "api_error"
        or api_status not in (None, "", 0, "0")
    )


def _structured_policy_block_error(adapter_name: str, record: object) -> str | None:
    """Classify policy blocks only inside explicit provider-error envelopes."""
    if not isinstance(record, dict):
        return None

    payload: object | None = None
    if adapter_name == "claude-code":
        if not _claude_result_failed(record):
            return None
        # Claude commonly stores the provider diagnostic in the terminal
        # result string, which is deliberately not a generic recursive field in
        # looks_policy_blocked: successful reports may quote an old error.
        result = record.get("result")
        if refusal_policy_block(record):
            # Real-time safeguard blocks: a failed envelope's refusal stop
            # (without an API status) is authoritative even when the wording is
            # not recognized.
            return _policy_diagnostic(result) or "provider safeguards refused the request"
        if looks_claude_safeguard_block(result):
            return _policy_diagnostic(result)
        if looks_policy_blocked(record):
            payload = record
        elif looks_policy_blocked(result):
            payload = result
    elif adapter_name == "codex":
        if record.get("type") == "turn.failed":
            payload = record.get("error")
    elif adapter_name == "copilot-cli":
        if record.get("type") == "session.error":
            payload = record.get("data") if record.get("data") is not None else record
        elif record.get("type") == "result" and record.get("exitCode") not in (None, 0, "0"):
            result = record.get("result")
            payload = result if looks_policy_blocked(result) else record
    elif adapter_name == "opencode" and record.get("type") == "error":
        payload = record.get("error") if record.get("error") is not None else record
    elif adapter_name == "pi":
        if _pi_terminal_error(record) is not None:
            payload = record.get("message")
        elif record.get("type") == "error":
            payload = record
    elif adapter_name == "agy":
        payload = _agy_result_error(record)
    elif adapter_name == "cursor-cli":
        payload = _cursor_cli_result_error(record)

    if payload is None or not looks_policy_blocked(payload):
        return None
    return _policy_diagnostic(payload) or "provider content policy blocked the request"


# agy reports provider failures only in a failed result's ``error`` string,
# after its own in-process retries are exhausted, e.g.
# "API error (attempt 1): UNAVAILABLE (code 503): The service is currently unavailable."
_AGY_TRANSIENT_ERROR_RE = re.compile(
    r"\(code (?:500|502|503|504)\)|\bMODEL_CAPACITY_EXHAUSTED\b|"
    r"^API error \(attempt \d+\): request failed: .*: (?:unexpected )?EOF$|"
    r"^The stream was interrupted\. Please continue the task you were working on\.$"
)


def _agy_result_error(record: dict[str, object]) -> str | None:
    """The CLI's own error text of a failed agy result, never the agent's response."""
    if record.get("event") != "result":
        return None
    res = record.get("result")
    if not isinstance(res, dict) or res.get("status") == "SUCCESS":
        return None
    error = res.get("error")
    return error if isinstance(error, str) and error.strip() else None


def _cursor_cli_result_error(record: dict[str, object]) -> str | None:
    """The CLI's own error text of a failed Cursor result, never the agent's response.

    Cursor reports provider/CLI failures on stderr and exits non-zero without an
    error event, so a failed ``result`` record is rare; when one is present its
    ``result`` string is the CLI's text.
    """
    if record.get("type") != "result" or not _cursor_cli_result_failed(record):
        return None
    text = record.get("result")
    return text if isinstance(text, str) and text.strip() else None


def _cursor_cli_result_failed(record: dict[str, object]) -> bool:
    return record.get("is_error") is True or record.get("subtype") not in (None, "success")


def _structured_rate_limit_error(adapter_name: str, record: object) -> str | None:
    """Return a diagnostic only for an explicit provider-error record."""
    if not isinstance(record, dict):
        return None

    payload: object | None = None
    if adapter_name == "claude-code" and _claude_result_failed(record):
        payload = record
    elif adapter_name == "codex" and record.get("type") == "turn.failed":
        payload = record.get("error")
    elif adapter_name == "copilot-cli":
        if record.get("type") == "session.error":
            payload = record.get("data") if record.get("data") is not None else record
        elif record.get("type") == "result" and record.get("exitCode") not in (None, 0, "0"):
            payload = record.get("result") if record.get("result") is not None else record
    elif adapter_name == "opencode" and record.get("type") == "error":
        payload = record.get("error") if record.get("error") is not None else record
    elif adapter_name == "pi":
        terminal_error = _pi_terminal_error(record)
        if terminal_error is not None:
            payload = record.get("message")
        elif record.get("type") == "error":
            payload = record
    elif adapter_name == "agy":
        payload = _agy_result_error(record)
    elif adapter_name == "cursor-cli":
        payload = _cursor_cli_result_error(record)

    if payload is None or not _looks_rate_limited(payload):
        return None
    return _policy_diagnostic(payload) or "provider rate limit"


def _structured_transient_error(adapter_name: str, record: object) -> str | None:
    """Return a diagnostic only for an explicit failed provider envelope."""
    if not isinstance(record, dict):
        return None

    payload: object | None = None
    if adapter_name == "claude-code" and _claude_result_failed(record):
        payload = record
    elif adapter_name == "codex" and record.get("type") == "turn.failed":
        payload = record.get("error")
    elif adapter_name == "copilot-cli":
        if record.get("type") == "session.error":
            payload = record.get("data") if record.get("data") is not None else record
        elif record.get("type") == "result" and record.get("exitCode") not in (None, 0, "0"):
            payload = record.get("result") if record.get("result") is not None else record
    elif adapter_name == "opencode" and record.get("type") == "error":
        payload = record.get("error") if record.get("error") is not None else record
    elif adapter_name == "pi":
        if _pi_terminal_error(record) is not None:
            payload = record.get("message")
        elif record.get("type") == "error":
            payload = record
    elif adapter_name == "agy":
        payload = _agy_result_error(record)
    elif adapter_name == "cursor-cli":
        payload = _cursor_cli_result_error(record)

    if payload is None:
        return None
    agy_transient = (
        adapter_name == "agy" and isinstance(payload, str) and _AGY_TRANSIENT_ERROR_RE.search(payload.strip())
    )
    if not agy_transient and not looks_transient(payload):
        return None
    return _policy_diagnostic(payload) or "provider reported a transient failure"


def _session_id(adapter_name: str, record: object) -> str | None:
    """Extract only documented, unambiguous native session identifiers."""
    if not isinstance(record, dict):
        return None
    value: object | None = None
    if adapter_name == "claude-code":
        value = record.get("session_id")
    elif adapter_name == "codex" and record.get("type") == "thread.started":
        value = record.get("thread_id")
    elif adapter_name == "copilot-cli":
        if record.get("type") == "session.start":
            data = record.get("data")
            if isinstance(data, dict):
                value = data.get("sessionId")
        elif record.get("type") == "result":
            # Copilot prompt mode may attach its JSON listener after creating
            # the session, so session.start is not guaranteed to be observed.
            # The terminal result always carries the same ID at top level.
            value = record.get("sessionId")
    elif adapter_name == "opencode":
        value = record.get("sessionID")
    elif adapter_name == "pi" and record.get("type") == "session":
        value = record.get("id")
    elif adapter_name == "cursor-cli":
        # Every Cursor event carries the chat ID, and `init` is first.
        value = record.get("session_id")
    elif adapter_name == "agy":
        value = record.get("conversation_id")
        if not value:
            for key in ("result", "step_update"):
                nested = record.get(key)
                if isinstance(nested, dict) and nested.get("conversation_id"):
                    value = nested.get("conversation_id")
                    break
    return value if isinstance(value, str) and value else None


def _terminal_error(
    adapter_name: str,
    record: object | None,
    *,
    pi_agent_ended: bool = False,
    pi_terminating_tool_completed: bool = False,
) -> str | None:
    """Reject streams that end between agent turns instead of completing."""
    if adapter_name == "opencode":
        if not isinstance(record, dict):
            return "stream ended without an OpenCode step_finish event"
        part = record.get("part")
        reason = part.get("reason") if isinstance(part, dict) else None
        if not isinstance(reason, str) or reason.casefold() != "stop":
            detail = summary(str(reason), 60) if reason is not None else "missing"
            return f"final OpenCode step_finish reason was {detail}; expected stop"
    elif adapter_name == "pi":
        if not isinstance(record, dict):
            return "stream ended without a Pi assistant message_end event"
        message = record.get("message")
        reason = message.get("stopReason") if isinstance(message, dict) else None
        normalized_reason = reason.casefold() if isinstance(reason, str) else None
        if normalized_reason == "tooluse":
            if pi_agent_ended and pi_terminating_tool_completed:
                return None
            missing: list[str] = []
            if not pi_terminating_tool_completed:
                missing.append("a completed terminating tool")
            if not pi_agent_ended:
                missing.append("an agent_end event")
            return f"final Pi assistant stopReason was toolUse without {' and '.join(missing)}"
        if normalized_reason != "stop":
            detail = summary(str(reason), 60) if reason is not None else "missing"
            return f"final Pi assistant stopReason was {detail}; expected stop"
    elif adapter_name == "cursor-cli":
        if not isinstance(record, dict) or record.get("type") != "result":
            return "stream ended without a Cursor result event"
        if _cursor_cli_result_failed(record):
            detail = summary(str(record.get("result") or record.get("subtype")), 120)
            return f"final Cursor result was {record.get('subtype')!r} (is_error={record.get('is_error')!r}): {detail}"
    elif adapter_name == "agy":
        if not isinstance(record, dict) or record.get("event") != "result":
            return "stream ended without an agy result event"
        res = record.get("result")
        status = res.get("status") if isinstance(res, dict) else None
        if status != "SUCCESS":
            detail = summary(str(res.get("error") or status), 120) if isinstance(res, dict) else "missing"
            return f"final agy status was {status!r}: {detail}"
    return None


def _pi_events(record: object, concise: bool) -> list[_LogEvent]:
    if not isinstance(record, dict):
        return []
    record_type = record.get("type")
    if record_type == "error" or record_type == "warning":
        nested = record.get(record_type)
        diagnostic = _diagnostic_message(nested) or _diagnostic_message(record)
        return _diagnostic_event(record_type, diagnostic, concise)
    if record_type == "message_update":
        update = record.get("assistantMessageEvent")
        if isinstance(update, dict) and update.get("type") == "text_delta":
            delta = update.get("delta")
            if not isinstance(delta, str) or concise:
                return []
            return [_LogEvent(text=readable_fragment(delta), fragment=True)]
        return []
    if record_type == "message_end":
        message = record.get("message")
        if not isinstance(message, dict) or message.get("role") != "assistant":
            return []
        terminal_error = _pi_terminal_error(record)
        if terminal_error:
            events = _diagnostic_event("error", terminal_error, concise)
            if not concise:
                events.append(_LogEvent(message_end=True))
            return events
        if not concise:
            # Pi usually streams text_delta records first, but some providers
            # populate only the terminal message. The stream handler uses this
            # full text strictly as a fallback when it saw no deltas.
            text = _pi_message_text(message)
            return [_LogEvent(text=readable(text) if text else "", message_end=True)]
        text = _pi_message_text(message)
        return [_text_event(text, concise=True)] if text else []
    if record_type == "tool_execution_start":
        name = record.get("toolName")
        return [_line_event(tool_summary(name, record.get("args")))] if isinstance(name, str) else []
    if _pi_successful_terminating_tool(record):
        text = _pi_tool_result_text(record.get("result"))
        return [_text_event(text, concise)] if text else []
    return []


def _agy_events(record: object, concise: bool) -> list[_LogEvent]:
    if not isinstance(record, dict):
        return []
    event_type = record.get("event")
    if event_type == "step_update":
        update = record.get("step_update")
        if not isinstance(update, dict):
            return []
        step_type = update.get("step_type")
        state = update.get("state")
        if step_type == "agent_response":
            delta = update.get("text_delta")
            if concise:
                return [_text_event(delta, concise=True)] if isinstance(delta, str) and delta else []
            events: list[_LogEvent] = []
            if isinstance(delta, str) and delta:
                events.append(_LogEvent(text=readable_fragment(delta), fragment=True))
            if state == "DONE":
                events.append(_LogEvent(message_end=True))
            return events
        if step_type == "tool":
            tool_name = update.get("tool_name")
            tool_info = update.get("tool_info")
            if not isinstance(tool_name, str) and isinstance(tool_info, dict):
                tool_name = tool_info.get("name")
            if state == "ACTIVE" and isinstance(tool_name, str):
                params = tool_info.get("parameters") if isinstance(tool_info, dict) else None
                return [_line_event(tool_summary(tool_name, params))]
            if state == "DONE" and isinstance(tool_info, dict) and tool_info.get("error"):
                error = _diagnostic_message(tool_info.get("error"))
                if error:
                    label = summary(tool_name, 60) if isinstance(tool_name, str) else "tool"
                    return _diagnostic_event("tool error", f"{label}: {error}", concise)
        return []
    if event_type == "result":
        res = record.get("result")
        if not isinstance(res, dict):
            return []
        status = res.get("status")
        if status != "SUCCESS":
            message = _diagnostic_message(res.get("error")) or f"agy status={status}"
            return _diagnostic_event("error", message, concise)
        if concise:
            response = res.get("response")
            return [_text_event(response, concise=True)] if isinstance(response, str) and response else []
    return []


def _cursor_cli_tool(record: dict[str, object]) -> tuple[str, dict[str, object]] | None:
    """Return Cursor's ``(tool, call body)``; the call's key is ``<tool>ToolCall``."""
    call = record.get("tool_call")
    if not isinstance(call, dict):
        return None
    for key, body in call.items():
        if key.endswith("ToolCall") and len(key) > len("ToolCall") and isinstance(body, dict):
            return key[: -len("ToolCall")], body
    return None


def _cursor_cli_tool_failure(body: dict[str, object]) -> str | None:
    """Why a completed Cursor tool call failed, from the CLI's own result.

    ``rejected``: Cursor's permissions refused it; ``error``: the tool failed;
    ``failure``: it ran unsuccessfully (a shell command's non-zero exit).
    """
    result = body.get("result")
    if not isinstance(result, dict):
        return None
    for key in ("rejected", "error", "failure"):
        detail = result.get(key)
        if detail is None:
            continue
        if isinstance(detail, dict):
            if key == "failure" and isinstance(detail.get("exitCode"), int):
                return f"exit code {detail['exitCode']}"
            reason = detail.get("reason") or detail.get("message") or detail.get("error")
        else:
            reason = detail
        if key == "rejected":
            return f"{key} by Cursor permissions" + (f": {reason}" if isinstance(reason, str) and reason else "")
        return f"{key}: {reason}" if isinstance(reason, str) and reason else key
    return None


def _cursor_cli_tool_line(name: str, args: object) -> str | None:
    """One log line for a started Cursor tool call, in the shared tool_summary style."""
    args = args if isinstance(args, dict) else {}
    if name == "getMcpTools":
        return None  # Cursor's own tool-schema lookup before a deferred tool; not agent work
    if name == "mcp":
        server, tool_name = args.get("providerIdentifier"), args.get("toolName")
        if isinstance(server, str) and isinstance(tool_name, str):
            return tool_summary(f"{server}.{tool_name}", args)
    if name == "glob":
        return tool_summary("glob", {"pattern": args.get("globPattern")})
    if name == "delete" and isinstance(args.get("path"), str):
        return f"deleting {summary(args['path'])}"
    if name == "await":
        return "waiting for a background shell command"
    if name == "webFetch":
        return tool_summary(name, {"description": args.get("url")})
    return tool_summary(name, args)


def _cursor_cli_events(record: object, concise: bool) -> list[_LogEvent]:
    if not isinstance(record, dict):
        return []
    event_type = record.get("type")
    if event_type == "assistant":
        message = record.get("message")
        content = message.get("content") if isinstance(message, dict) else None
        if not isinstance(content, list):
            return []
        text = "".join(
            block["text"]
            for block in content
            if isinstance(block, dict) and block.get("type") == "text" and isinstance(block.get("text"), str)
        )
        # With --stream-partial-output, a streamed delta carries timestamp_ms but no
        # model_call_id; every other assistant event repeats a whole message.
        if "timestamp_ms" in record and "model_call_id" not in record:
            return [] if concise or not text else [_LogEvent(text=readable_fragment(text), fragment=True)]
        if concise:
            return [_text_event(text, concise=True)] if text else []
        # The full text is only a fallback for a message that streamed no deltas.
        return [_LogEvent(text=readable(text) if text else "", message_end=True)]
    if event_type == "system" and record.get("subtype") == "task_notification":
        # A background command finished. Cursor resumes the agent and appends
        # to the same message without a separator, so end the line here: a
        # final "VERDICT: ..." must stay on its own line. Cursor repeats that
        # message afterwards, so this only breaks the line (a newline fragment)
        # and does not end the message whose repeat must stay suppressed.
        return [] if concise else [_LogEvent(text="\n", fragment=True)]
    if event_type == "tool_call":
        tool = _cursor_cli_tool(record)
        if tool is None:
            return []
        name, body = tool
        if record.get("subtype") == "started":
            line = _cursor_cli_tool_line(name, body.get("args"))
            return [_line_event(line)] if line else []
        if record.get("subtype") == "completed":
            failure = _cursor_cli_tool_failure(body)
            if failure:
                return _diagnostic_event("tool error", f"{name}: {failure}", concise)
        return []
    if event_type == "result" and _cursor_cli_result_failed(record):
        message = _diagnostic_message(record.get("result")) or f"cursor-cli result {record.get('subtype')}"
        return _diagnostic_event("error", message, concise)
    return []


_PARSERS: dict[str, Callable[[object, bool], list[_LogEvent]]] = {
    "agy": _agy_events,
    "cursor-cli": _cursor_cli_events,
    "claude-code": _claude_events,
    "codex": _codex_events,
    "copilot-cli": _copilot_events,
    "opencode": _opencode_events,
    "pi": _pi_events,
}


def _is_tool_echo(adapter_name: str, record: object) -> bool:
    """True for records that only replay a tool's output back to the model.

    Nothing downstream reads them — not the parsers above, not the adapter's
    result lookup — yet they carry the full text of every file the agent opened,
    which is the bulk of a long phase's stream. Claude keeps its own complete
    session JSONL under `CLAUDE_CONFIG_DIR/projects/`, so dropping them from our
    sidecar costs no information that cannot be recovered."""
    if not isinstance(record, dict):
        return False
    if adapter_name == "claude-code":
        return record.get("type") == "user"
    if adapter_name == "codex":
        item = record.get("item")
        return (
            record.get("type") == "item.completed"
            and isinstance(item, dict)
            and item.get("type") == "command_execution"
        )
    if adapter_name == "cursor-cli" and record.get("type") == "tool_call" and record.get("subtype") == "completed":
        # Completed calls replay whole files and command output; keep only
        # the ones that did not run (rejected/error), which the log reports.
        tool = _cursor_cli_tool(record)
        return tool is not None and _cursor_cli_tool_failure(tool[1]) is None
    if adapter_name == "agy" and record.get("event") == "step_update":
        update = record.get("step_update")
        if isinstance(update, dict) and update.get("step_type") == "tool" and update.get("state") == "DONE":
            tool_info = update.get("tool_info")
            return isinstance(tool_info, dict) and not tool_info.get("error")
    return False  # copilot-cli: no pinned event for command output, keep it whole


def _compact_activity_line(adapter_name: str, record: object, raw_line: bytes) -> bytes:
    """Drop Pi's repeated cumulative message while retaining live deltas."""
    if not isinstance(record, dict) or adapter_name != "pi" or record.get("type") != "message_update":
        return raw_line
    compact: dict[str, object] = {"type": "message_update"}
    update = record.get("assistantMessageEvent")
    if isinstance(update, dict):
        compact_update = {
            key: value
            for key in ("type", "contentIndex", "delta")
            if (value := update.get(key)) is not None and isinstance(value, (str, int, float, bool))
        }
        if compact_update:
            compact["assistantMessageEvent"] = compact_update
    newline = b"\n" if raw_line.endswith(b"\n") else b""
    return json.dumps(compact, ensure_ascii=False, separators=(",", ":")).encode() + newline


def _read_line(
    adapter_name: str, line: str, concise: bool, *, structured: bool = True
) -> tuple[bool, list[_LogEvent], object]:
    """One line -> (persist raw?, readable events, parsed record or sentinel).

    Never raises on malformed input: a line that is not JSON is the CLI's own
    diagnostic, and losing it is worse than showing it."""
    if adapter_name == "copilot-cli" and not structured:
        # Pre-JSON Copilot output is arbitrary agent text. Even a line that
        # happens to be valid JSON must remain text rather than masquerading as
        # a provider event envelope.
        text = summary(line, SUMMARY_LIMIT if concise else None)
        return True, [_line_event(text)] if text else [], _INVALID_RECORD
    try:
        record = json.loads(line)
    except (TypeError, ValueError):
        text = summary(line, SUMMARY_LIMIT if concise else None)
        if adapter_name == "copilot-cli":
            # Pre-JSON Copilot output is the agent's response, not a diagnostic
            # channel. Preserve wording such as "tests failed before the fix"
            # and literal "API Error:" markers without guessing their meaning.
            return True, [_line_event(text)] if text else [], _INVALID_RECORD
        is_error = any(term in text.casefold() for term in ("error", "failed", "require", "invalid", "unknown"))
        if text and (is_error or not concise):
            return True, [_line_event(f"adapter error: {text}" if is_error else text)], _INVALID_RECORD
        return True, [], _INVALID_RECORD
    if _is_tool_echo(adapter_name, record):
        return False, [], record
    return True, _PARSERS[adapter_name](record, concise), record


def parse_events(adapter_name: str, lines: list[str], *, concise: bool = True) -> list[str]:
    """Convert raw JSONL records into readable activity without raising on malformed input."""
    if adapter_name not in _PARSERS:
        return []
    events: list[str] = []
    for line in lines:
        events.extend(event.text for event in _read_line(adapter_name, line, concise)[1] if event.text)
    return events


_ADAPTER_NAMES = {
    "agy": "agy",
    "claude": "claude-code",
    "claude-code": "claude-code",
    "codex": "codex",
    "copilot": "copilot-cli",
    "copilot-cli": "copilot-cli",
    # Copilot versions before JSON output emit arbitrary agent text on stdout.
    # The wrapper uses this internal alias only after capability probing proves
    # that non-JSON lines are out-of-band CLI diagnostics.
    "copilot-json": "copilot-cli",
    "cursor-cli": "cursor-cli",
    "opencode": "opencode",
    "pi": "pi",
}

_STRUCTURED_STREAM_ADAPTERS = frozenset(
    {"agy", "claude", "claude-code", "codex", "copilot-json", "cursor-cli", "opencode", "pi"}
)


def stream_events(
    adapter: str,
    activity_path: Path,
    log_path: Path,
    source: Iterable[bytes] | None = None,
    *,
    session_capture: Callable[[str], None] | None = None,
) -> StreamStatus:
    """Persist both views independently and report sink health.

    A sink can fail after hours of work (disk full, revoked mount, broken pipe).
    Keep consuming the source and writing the other sink, then report all sink
    failures at EOF so the underlying CLI never receives SIGPIPE from us. The
    activity sidecar is progress telemetry; agent.log is the scheduler-facing
    durable result and therefore the only sink that affects helper status.
    """
    source = source if source is not None else sys.stdin.buffer
    adapter_name = _ADAPTER_NAMES[adapter]
    structured_stream = adapter in _STRUCTURED_STREAM_ADAPTERS
    usage_totals = UsageTotals()
    last_event = ""
    fragment_active = False
    pi_message_had_fragments = False
    line_open = False
    terminal_record: object | None = None
    pi_agent_ended = False
    pi_terminating_tool_completed = False
    opencode_recovery_activity = False
    structured_error: str | None = None
    rate_limit_error: str | None = None
    policy_block_error: str | None = None
    transient_error: str | None = None
    successful_terminal = False
    captured_session_id: str | None = None
    seen_session_ids: set[str] = set()
    final_plain_diagnostic = ""
    # The trailing run of non-JSON lines, so Claude Code's policy fallback can
    # look past the correlation-ID lines that follow its diagnostic.
    final_plain_block: deque[str] = deque(maxlen=_PLAIN_DIAGNOSTIC_TAIL_LINES)
    final_plain_line_count = 0
    plain_diagnostics: list[str] = []
    subagent_results: list[PiSubagentResult] = []
    raw_failures: list[str] = []
    readable_failures: list[str] = []
    resume_failures: list[str] = []
    raw_log: BinaryIO | None = None
    log: TextIO | None = None

    # encoding/errors explicitly: the agent writes whatever it likes, and the
    # ambient locale must not be able to kill a run with a UnicodeEncodeError.
    try:
        raw_log = activity_path.open("wb")
    except OSError as exc:
        raw_failures.append(f"activity log {activity_path}: {exc}")
    try:
        log = log_path.open("w", encoding="utf-8", errors="replace")
    except OSError as exc:
        readable_failures.append(f"readable log {log_path}: {exc}")

    def write_raw(data: bytes) -> None:
        nonlocal raw_log
        if not data or raw_log is None:
            return
        try:
            raw_log.write(data)
            raw_log.flush()
        except OSError as exc:
            raw_failures.append(f"activity log {activity_path}: {exc}")
            with contextlib.suppress(OSError):
                raw_log.close()
            raw_log = None

    def write_readable(data: str) -> None:
        nonlocal log
        if not data or log is None:
            return
        try:
            log.write(data)
            log.flush()
        except OSError as exc:
            readable_failures.append(f"readable log {log_path}: {exc}")
            with contextlib.suppress(OSError):
                log.close()
            log = None

    def handle_line(raw_line: bytes, *, raw_already_written: bool) -> None:
        nonlocal fragment_active, last_event, line_open, pi_message_had_fragments
        nonlocal pi_agent_ended, pi_terminating_tool_completed
        nonlocal opencode_recovery_activity
        nonlocal captured_session_id, final_plain_diagnostic, final_plain_line_count
        nonlocal policy_block_error, rate_limit_error
        nonlocal transient_error
        nonlocal structured_error, successful_terminal, terminal_record
        decoded = raw_line.decode(errors="replace")
        keep, events, record = _read_line(adapter_name, decoded, concise=False, structured=structured_stream)
        if structured_stream and decoded.strip():
            if record is _INVALID_RECORD:
                # In a promised JSON stream, non-JSON output belongs to the CLI
                # rather than the agent. Retain it separately from rendered
                # agent.log content so quoted policy text cannot be mistaken
                # for a provider diagnostic.
                plain_diagnostics.append(decoded)
                final_plain_diagnostic = decoded
                final_plain_block.append(decoded)
                final_plain_line_count += 1
            else:
                # Only the final non-JSON stream output may serve as the
                # out-of-band fallback: its last line (Claude Code's policy
                # check skips trailing ID lines). A later JSON event supersedes it.
                final_plain_diagnostic = ""
                final_plain_block.clear()
                final_plain_line_count = 0
        detected_session_id = _session_id(adapter_name, record)
        if detected_session_id is not None and detected_session_id not in seen_session_ids:
            seen_session_ids.add(detected_session_id)
            # A best-effort caller must never guess between distinct native
            # sessions observed in one stream. Resume-state callbacks below
            # additionally turn the mismatch into an integrity failure.
            captured_session_id = detected_session_id if len(seen_session_ids) == 1 else None
            if session_capture is not None:
                try:
                    session_capture(detected_session_id)
                except ResumeStateError as exc:
                    # Keep draining the native process. Raising here would
                    # close the pipe early and can turn a useful diagnostic
                    # into SIGPIPE.
                    resume_failures.append(str(exc))

        accumulate_usage(adapter_name, record, usage_totals)
        detected_rate_limit = _structured_rate_limit_error(adapter_name, record)
        detected_policy_block = _structured_policy_block_error(adapter_name, record)
        detected_transient = _structured_transient_error(adapter_name, record)
        if detected_rate_limit is not None:
            rate_limit_error = detected_rate_limit
            transient_error = None
            if adapter_name == "opencode":
                opencode_recovery_activity = False
        elif detected_policy_block is not None:
            policy_block_error = detected_policy_block
            transient_error = None
            if adapter_name == "opencode":
                opencode_recovery_activity = False
        elif detected_transient is not None:
            transient_error = detected_transient
            if adapter_name == "opencode":
                opencode_recovery_activity = False
        if adapter_name == "claude-code":
            if isinstance(record, dict) and record.get("type") == "result":
                terminal_record = record
                successful_terminal = not _claude_result_failed(record)
                if successful_terminal:
                    rate_limit_error = None
                    policy_block_error = None
                    transient_error = None
        elif adapter_name == "codex":
            if isinstance(record, dict) and record.get("type") in {"turn.completed", "turn.failed"}:
                terminal_record = record
                successful_terminal = record.get("type") == "turn.completed"
                if successful_terminal:
                    rate_limit_error = None
                    policy_block_error = None
                    transient_error = None
        elif adapter_name == "copilot-cli":
            if isinstance(record, dict) and record.get("type") == "result":
                terminal_record = record
                successful_terminal = record.get("exitCode") in (0, "0")
                if successful_terminal:
                    rate_limit_error = None
                    policy_block_error = None
                    transient_error = None
        elif adapter_name == "opencode":
            if any(
                error is not None for error in (rate_limit_error, policy_block_error, transient_error)
            ) and isinstance(record, dict):
                part = record.get("part")
                # OpenCode may retry a failed provider request internally. A
                # new step is sufficient recovery evidence even when the
                # successful response is empty; text/tool activity is the
                # equivalent evidence for older stream formats.
                if record.get("type") == "step_start" or (
                    isinstance(part, dict) and part.get("type") in {"text", "tool"}
                ):
                    opencode_recovery_activity = True
            if isinstance(record, dict) and record.get("type") == "step_finish":
                terminal_record = record
                part = record.get("part")
                reason = part.get("reason") if isinstance(part, dict) else None
                successful_terminal = isinstance(reason, str) and reason.casefold() == "stop"
                if opencode_recovery_activity and isinstance(reason, str) and reason.casefold() == "stop":
                    rate_limit_error = None
                    policy_block_error = None
                    transient_error = None
        elif adapter_name == "pi":
            if (
                isinstance(record, dict)
                and record.get("type") == "message_end"
                and isinstance(record.get("message"), dict)
                and record["message"].get("role") == "assistant"
            ):
                terminal_record = record
                pi_agent_ended = False
                pi_terminating_tool_completed = False
                structured_error = _pi_terminal_error(record)
                reason = record["message"].get("stopReason")
                successful_terminal = isinstance(reason, str) and reason.casefold() == "stop"
                if successful_terminal:
                    rate_limit_error = None
                    policy_block_error = None
                    transient_error = None
            elif _pi_successful_terminating_tool(record):
                pi_terminating_tool_completed = True
            elif isinstance(record, dict) and record.get("type") == "agent_end":
                pi_agent_ended = True
                if pi_terminating_tool_completed:
                    successful_terminal = True
                    rate_limit_error = None
                    policy_block_error = None
                    transient_error = None
            child_results = pi_subagent_results(record)
            subagent_results.extend(child_results)
        elif adapter_name == "cursor-cli":
            if isinstance(record, dict) and record.get("type") == "result":
                terminal_record = record
                successful_terminal = not _cursor_cli_result_failed(record)
                if successful_terminal:
                    rate_limit_error = None
                    policy_block_error = None
                    transient_error = None
                else:
                    structured_error = summary(str(record.get("result") or record.get("subtype")), None)
        elif adapter_name == "agy":
            if isinstance(record, dict) and record.get("event") == "result":
                res = record.get("result")
                if isinstance(res, dict):
                    terminal_record = record
                    successful_terminal = res.get("status") == "SUCCESS"
                    if successful_terminal:
                        rate_limit_error = None
                        policy_block_error = None
                        transient_error = None
                    else:
                        detail = res.get("error") or f"agy status={res.get('status')}"
                        structured_error = summary(str(detail), None)
        if keep and not raw_already_written:
            write_raw(_compact_activity_line(adapter_name, record, raw_line))
        for event in events:
            if event.message_end:
                if fragment_active:
                    if line_open:
                        write_readable("\n")
                if not pi_message_had_fragments and event.text:
                    last_event = event.text
                    write_readable(event.text.rstrip("\n") + "\n")
                fragment_active = False
                pi_message_had_fragments = False
                line_open = False
                continue
            if event.fragment:
                if not event.text:
                    continue
                last_event = ""
                fragment_active = True
                if adapter_name in {"pi", "cursor-cli"}:
                    pi_message_had_fragments = True
                write_readable(event.text)
                line_open = not event.text.endswith("\n")
                continue
            if not event.text or event.text == last_event:
                continue
            if fragment_active and line_open:
                write_readable("\n")
            fragment_active = False
            line_open = False
            last_event = event.text
            write_readable(event.text.rstrip("\n") + "\n")

    try:
        read1 = getattr(source, "read1", None)
        if callable(read1):
            read_chunk = cast(Callable[[int], bytes], read1)
            pending = bytearray()
            while chunk := read_chunk(1 << 16):
                raw_already_written = adapter_name == "copilot-cli"
                if raw_already_written:
                    # Copilot has no filtered tool-echo records. Writing each
                    # chunk immediately preserves liveness for pre-JSON CLIs,
                    # whose text mode emits token-by-token without newlines.
                    write_raw(chunk)
                parts = chunk.split(b"\n")
                pending.extend(parts[0])
                for part in parts[1:]:
                    handle_line(bytes(pending) + b"\n", raw_already_written=raw_already_written)
                    pending = bytearray(part)
            if pending:
                handle_line(bytes(pending), raw_already_written=adapter_name == "copilot-cli")
        else:
            # Tests and library callers historically pass an iterable of complete
            # lines. Preserve that contract while real pipe readers use chunks.
            for raw_line in source:
                raw_already_written = adapter_name == "copilot-cli"
                if raw_already_written:
                    write_raw(raw_line)
                handle_line(raw_line, raw_already_written=raw_already_written)
    finally:
        for sink_name, path, sink in (
            ("activity log", activity_path, raw_log),
            ("readable log", log_path, log),
        ):
            if sink is None:
                continue
            try:
                sink.close()
            except OSError as exc:
                target = raw_failures if sink_name == "activity log" else readable_failures
                target.append(f"{sink_name} {path}: {exc}")

    for failure in raw_failures:
        print(f"adapter event stream warning: {failure}", file=sys.stderr)
    for failure in readable_failures:
        print(f"adapter event stream failed: {failure}", file=sys.stderr)
    for failure in resume_failures:
        print(f"adapter resume state failed: {failure}", file=sys.stderr)
    plain_policy_block_error = None
    claude = adapter_name == "claude-code"
    # Library callers may pass lines without terminators; never merge two
    # physical lines into one diagnostic. Other adapters keep the final line.
    plain_policy = "\n".join(line.rstrip("\r\n") for line in final_plain_block) if claude else final_plain_diagnostic
    if structured_stream and not successful_terminal and final_diagnostic_has_policy_block(plain_policy, claude=claude):
        plain_policy_block_error = summary(plain_policy, None)
    plain_transient_error = None
    if structured_stream and not successful_terminal and final_diagnostic_has_transient_failure(final_plain_diagnostic):
        plain_transient_error = summary(final_plain_diagnostic, None)
    if (
        adapter_name == "cursor-cli"
        and structured_stream
        and not successful_terminal
        and rate_limit_error is None
        and final_plain_diagnostic
        and _looks_rate_limited(final_plain_diagnostic)
    ):
        # Cursor reports a rate/usage limit only as the CLI's own stderr text
        # (no error event), which stream_events sees as the final non-JSON line.
        rate_limit_error = summary(final_plain_diagnostic, None)
    return StreamStatus(
        activity_ok=not raw_failures,
        log_ok=not readable_failures and not resume_failures,
        resume_ok=not resume_failures,
        terminal_record=terminal_record,
        structured_error=structured_error,
        rate_limit_error=rate_limit_error,
        policy_block_error=policy_block_error,
        plain_policy_block_error=plain_policy_block_error,
        transient_error=transient_error,
        plain_transient_error=plain_transient_error,
        session_id=captured_session_id,
        successful_terminal=successful_terminal,
        terminal_error=_terminal_error(
            adapter_name,
            terminal_record,
            pi_agent_ended=pi_agent_ended,
            pi_terminating_tool_completed=pi_terminating_tool_completed,
        ),
        plain_diagnostics=tuple(plain_diagnostics),
        final_plain_diagnostic=final_plain_diagnostic,
        final_plain_line_count=final_plain_line_count,
        subagent_results=tuple(subagent_results),
        usage=usage_totals.as_payload(adapter_name),
    )


def main(argv: list[str]) -> int:
    # An optional trailing ``--codex-profile=NAME`` binds the resume state to
    # that Codex config profile; it is never positional.
    codex_profile = ""
    if argv and argv[-1].startswith("--codex-profile="):
        codex_profile = argv[-1].removeprefix("--codex-profile=")
        argv = argv[:-1]
    if len(argv) not in {3, 4, 7, 8} or argv[0] not in _ADAPTER_NAMES or (codex_profile and len(argv) < 7):
        print(
            "usage: python -m specular.adapters.utils.event_stream "
            "{agy|claude|codex|copilot|cursor-cli|opencode|pi} ACTIVITY_JSONL LOG_FILE "
            "[SESSION_ID_FILE] [RESUME_STATE CWD MODEL EFFORT [--codex-profile=NAME]]",
            file=sys.stderr,
        )
        return 2
    session_id_path = Path(argv[3]) if len(argv) in {4, 8} else None
    session_capture: Callable[[str], None] | None = None
    if len(argv) in {7, 8}:
        adapter_name = _ADAPTER_NAMES[argv[0]]
        offset = 4 if len(argv) == 8 else 3

        def explicit_capture(session_id: str) -> None:
            capture_session_id(
                argv[offset],
                adapter=adapter_name,
                session_id=session_id,
                cwd=argv[offset + 1],
                model=argv[offset + 2],
                effort=argv[offset + 3],
                codex_profile=codex_profile,
            )

        session_capture = explicit_capture
    try:
        status = stream_events(
            argv[0],
            Path(argv[1]),
            Path(argv[2]),
            session_capture=session_capture,
        )
    except OSError as exc:
        print(f"adapter event stream failed: {exc}", file=sys.stderr)
        return 1
    if session_id_path is not None:
        try:
            session_id_path.write_text(
                f"{status.session_id}\n" if status.session_id is not None else "",
                encoding="utf-8",
            )
        except OSError as exc:
            # This sidecar only supports best-effort usage collection. Losing it
            # must not turn an otherwise successful native agent run into a
            # failure; resume-state persistence remains fail-closed above.
            print(f"adapter event stream warning: session ID file {session_id_path}: {exc}", file=sys.stderr)
    if not status.resume_ok:
        return RESUME_STATE_FAILURE_RC
    if status.rate_limit_error is not None:
        print(
            f"adapter event stream rate limited: {summary(status.rate_limit_error, None)}",
            file=sys.stderr,
        )
        return 75
    if status.policy_block_error is not None:
        print(
            f"adapter event stream policy blocked: {summary(status.policy_block_error, None)}",
            file=sys.stderr,
        )
        return POLICY_BLOCKED_RC
    if status.transient_error is not None:
        print(
            f"adapter event stream transient failure: {summary(status.transient_error, None)}",
            file=sys.stderr,
        )
        return TRANSIENT_FAILURE_RC
    if not status.log_ok:
        return 1
    if status.plain_policy_block_error is not None:
        print(
            f"adapter event stream plain policy diagnostic: {summary(status.plain_policy_block_error, None)}",
            file=sys.stderr,
        )
        return PLAIN_POLICY_DIAGNOSTIC_RC
    if status.plain_transient_error is not None:
        print(
            f"adapter event stream plain transient diagnostic: {summary(status.plain_transient_error, None)}",
            file=sys.stderr,
        )
        return PLAIN_TRANSIENT_DIAGNOSTIC_RC
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
__SPECULAR_FILE_END__
cat > 'src/specular/adapters/utils/json_cli.py' <<'__SPECULAR_FILE_END__'
"""Shared runtime for stdin-driven agent CLIs that emit JSONL."""

from __future__ import annotations

import contextlib
import json
import os
import shutil
import signal
import subprocess
import sys
import tempfile
from collections.abc import Callable, Iterator, Mapping
from dataclasses import dataclass
from pathlib import Path
from types import FrameType
from typing import Any

from .event_stream import StreamStatus, stream_events
from .policy import POLICY_BLOCKED_RC
from .resume import capture_session_id
from .run_lock import inherited_run_lock_fds
from .text import failure_reason, summary
from .transient import AUTH_REFRESH_FAILURE_RC, TRANSIENT_FAILURE_RC
from .usage import augment_opencode_usage, augment_pi_usage

RATE_LIMIT_RC = 75  # EX_TEMPFAIL; this is the scheduler contract in specular.quota.


class AdapterArgumentError(ValueError):
    """Invalid launcher-facing adapter arguments."""

    def __init__(self, adapter_name: str, message: str) -> None:
        super().__init__(f"{adapter_name} adapter: {message}")


@dataclass
class AdapterOptions:
    prompt_path: Path
    temporary_prompt: bool
    log_path: Path
    model: str
    effort: str
    resume_state: Path | None
    # Absolute path from --system-prompt-file; each adapter maps it to its
    # CLI's own system-prompt mechanism.
    system_prompt_file: Path | None = None

    def cleanup(self) -> None:
        if self.temporary_prompt:
            with contextlib.suppress(OSError):
                self.prompt_path.unlink()


def parse_options(
    argv: list[str],
    *,
    adapter_name: str,
    model_env: str,
    effort_env: str,
) -> AdapterOptions:
    """Parse the common Specular adapter options without reading prompt files."""
    prompt: str | None = None
    prompt_file: str | None = None
    log_file: str | None = None
    model: str | None = None
    effort: str | None = None
    resume_state: str | None = None
    system_prompt_file: str | None = None

    for arg in argv:
        if arg.startswith("--prompt="):
            prompt = arg.removeprefix("--prompt=")
        elif arg.startswith("--prompt-file="):
            prompt_file = arg.removeprefix("--prompt-file=")
        elif arg.startswith("--log="):
            log_file = arg.removeprefix("--log=")
        elif arg.startswith("--model="):
            model = arg.removeprefix("--model=")
        elif arg.startswith("--effort="):
            effort = arg.removeprefix("--effort=")
        elif arg.startswith("--resume-state="):
            resume_state = arg.removeprefix("--resume-state=")
        elif arg.startswith("--system-prompt-file="):
            system_prompt_file = arg.removeprefix("--system-prompt-file=")
        elif arg.startswith("--max-turns=") or arg.startswith("--claude-alias=") or arg == "--background":
            pass
        else:
            raise AdapterArgumentError(adapter_name, f"unknown option: {arg}")

    resolved_model = os.environ.get(model_env, "") if model is None else model
    resolved_effort = os.environ.get(effort_env, "") if effort is None else effort
    os.environ.pop(model_env, None)
    os.environ.pop(effort_env, None)

    if prompt and prompt_file:
        raise AdapterArgumentError(adapter_name, "--prompt and --prompt-file are mutually exclusive")
    if not prompt and not prompt_file:
        raise AdapterArgumentError(adapter_name, "one of --prompt or --prompt-file is required")
    if not log_file:
        raise AdapterArgumentError(adapter_name, "--log is required")
    if resume_state == "":
        raise AdapterArgumentError(adapter_name, "--resume-state requires a path")
    if system_prompt_file == "":
        raise AdapterArgumentError(adapter_name, "--system-prompt-file requires a path")
    system_prompt_path: Path | None = None
    if system_prompt_file is not None:
        system_prompt_path = Path(system_prompt_file).resolve()
        if not system_prompt_path.is_file():
            raise AdapterArgumentError(adapter_name, f"system prompt file not found: {system_prompt_file}")

    if prompt_file:
        prompt_path = Path(prompt_file).resolve()
        if not prompt_path.is_file():
            raise AdapterArgumentError(adapter_name, f"prompt file not found: {prompt_file}")
        temporary_prompt = False
    else:
        fd, raw_path = tempfile.mkstemp(prefix=f"specular-{adapter_name}-prompt-", suffix=".txt", text=True)
        prompt_path = Path(raw_path)
        try:
            with os.fdopen(fd, "w", encoding="utf-8") as prompt_stream:
                prompt_stream.write(prompt or "")
        except BaseException:
            with contextlib.suppress(OSError):
                os.close(fd)
            with contextlib.suppress(OSError):
                prompt_path.unlink()
            raise
        temporary_prompt = True

    return AdapterOptions(
        prompt_path=prompt_path,
        temporary_prompt=temporary_prompt,
        log_path=Path(log_file),
        model=resolved_model,
        effort=resolved_effort,
        # Do not resolve this path: resume.py deliberately uses lstat so a
        # symlink state file is rejected rather than silently following it.
        resume_state=Path(resume_state) if resume_state is not None else None,
        system_prompt_file=system_prompt_path,
    )


def _empty_usage(adapter_name: str) -> dict[str, object]:
    return {
        "agent": adapter_name,
        "session_id": None,
        "session_file": None,
        "total_cost_usd": None,
        "usage": {
            "input_tokens": 0,
            "cached_input_tokens": 0,
            "cache_write_input_tokens": 0,
            "output_tokens": 0,
            "reasoning_output_tokens": 0,
            "total_tokens": 0,
        },
    }


def _write_usage(path: Path, payload: dict[str, object]) -> bool:
    temporary_path: Path | None = None
    try:
        fd, raw_path = tempfile.mkstemp(prefix=f".{path.name}.", suffix=".tmp", dir=path.parent)
        temporary_path = Path(raw_path)
        with os.fdopen(fd, "w", encoding="utf-8") as stream:
            json.dump(payload, stream, indent=2, sort_keys=True)
            stream.write("\n")
        os.replace(temporary_path, path)
        temporary_path = None
        return True
    except OSError as exc:
        print(f"adapter usage write failed: {summary(str(exc), None)}", file=sys.stderr)
        return False
    finally:
        if temporary_path is not None:
            with contextlib.suppress(OSError):
                temporary_path.unlink()


def _write_spawn_failure(adapter_name: str, command: list[str], options: AdapterOptions, exc: OSError) -> None:
    executable = command[0] if command else "command"
    diagnostic = summary(f"{adapter_name} adapter: failed to launch {executable}: {exc}", None)
    try:
        options.log_path.write_text(diagnostic + "\n", encoding="utf-8", errors="replace")
    except OSError as log_exc:
        print(f"{adapter_name} adapter: readable log write failed: {summary(str(log_exc), None)}", file=sys.stderr)
    _write_usage(options.log_path.with_suffix(".usage.json"), _empty_usage(adapter_name))
    print(diagnostic, file=sys.stderr)


def _failure_reason(status: StreamStatus | None, log_path: Path) -> str:
    """One line on why a failed CLI stopped, or "" when it gave no reason.

    The reason is the CLI's structured error, else the last line of the
    non-JSON output it printed after its final JSON event, else Specular's
    note about its terminal record. When that output has more lines, or the
    reason is shortened, the line names the phase log that keeps it in full.
    """
    if status is None:
        return ""
    lines = 1
    if status.structured_error:
        reason = status.structured_error
    elif status.final_plain_diagnostic.strip():
        reason = status.final_plain_diagnostic
        lines = status.final_plain_line_count
    elif status.terminal_error:
        reason = status.terminal_error
    else:
        return ""
    return failure_reason(reason, lines, log_path)


def _opencode_database_path(env: Mapping[str, str]) -> Path | None:
    data_home = env.get("XDG_DATA_HOME")
    if data_home:
        return Path(data_home) / "opencode" / "opencode.db"
    home = env.get("HOME")
    if home:
        return Path(home) / ".local" / "share" / "opencode" / "opencode.db"
    return None


@contextlib.contextmanager
def _cleanup_on_signal(
    process_ref: Callable[[], subprocess.Popen[bytes] | None],
) -> Iterator[None]:
    """Turn termination signals into an unwinding exit and stop the native CLI."""

    def _cancel(signum: int, _frame: FrameType | None) -> None:
        process = process_ref()
        if process is not None and process.poll() is None:
            with contextlib.suppress(OSError, ProcessLookupError):
                process.send_signal(signum)
        raise SystemExit(128 + signum)

    installed: list[tuple[int, Callable[[int, FrameType | None], Any] | int | None]] = []
    for name in ("SIGTERM", "SIGHUP"):
        signum = getattr(signal, name, None)
        if signum is None:  # pragma: no cover - non-POSIX
            continue
        with contextlib.suppress(ValueError, OSError):
            installed.append((signum, signal.signal(signum, _cancel)))
    try:
        yield
    finally:
        for signum, previous in installed:
            with contextlib.suppress(ValueError, OSError):
                handler = signal.Handlers(previous) if isinstance(previous, int) else previous
                signal.signal(signum, handler)


def run_json_cli(
    adapter_name: str,
    command: list[str],
    options: AdapterOptions,
    child_env: dict[str, str] | None = None,
) -> int:
    """Run a JSONL CLI and persist its raw, readable, and usage sidecars."""
    inherited_env = dict(child_env if child_env is not None else os.environ)
    for key in ("SPECULAR_RESUME_STATE", "SPECULAR_RESUME_MODEL", "SPECULAR_RESUME_EFFORT"):
        inherited_env.pop(key, None)
    effective_env = inherited_env
    pi_session_root: Path | None = None
    activity_path: Path | None = None
    temporary_activity = False
    process: subprocess.Popen[bytes] | None = None
    with _cleanup_on_signal(lambda: process):
        try:
            if adapter_name == "pi":
                try:
                    raw_root = tempfile.mkdtemp(
                        prefix="specular-pi-sessions-",
                        dir=inherited_env.get("TMPDIR") or None,
                    )
                    pi_session_root = Path(raw_root)
                    effective_env = dict(inherited_env)
                    effective_env["TMPDIR"] = raw_root
                except OSError as exc:
                    print(
                        f"adapter usage warning: isolated Pi session directory: {summary(str(exc), None)}",
                        file=sys.stderr,
                    )

            activity_value = inherited_env.get("SPECULAR_ACTIVITY_LOG", "")
            if activity_value:
                activity_path = Path(activity_value)
            else:
                try:
                    fd, raw_path = tempfile.mkstemp(prefix=f"specular-{adapter_name}-activity-", suffix=".jsonl")
                    os.close(fd)
                    activity_path = Path(raw_path)
                    temporary_activity = True
                except OSError as exc:
                    print(
                        f"adapter event stream warning: temporary activity log: {summary(str(exc), None)}",
                        file=sys.stderr,
                    )
                    activity_path = Path(os.devnull)

            try:
                prompt_stream = options.prompt_path.open("rb")
                try:
                    process = subprocess.Popen(
                        command,
                        stdin=prompt_stream,
                        stdout=subprocess.PIPE,
                        stderr=subprocess.STDOUT,
                        env=effective_env,
                        pass_fds=inherited_run_lock_fds(effective_env),
                    )
                finally:
                    prompt_stream.close()
            except OSError as exc:
                _write_spawn_failure(adapter_name, command, options, exc)
                return 127

            status: StreamStatus | None = None
            stream_failed = False
            try:
                if process.stdout is None:
                    raise OSError("child stdout pipe unavailable")
                session_capture: Callable[[str], None] | None = None
                if options.resume_state is not None:

                    def explicit_capture(session_id: str) -> None:
                        capture_session_id(
                            options.resume_state,
                            adapter=adapter_name,
                            session_id=session_id,
                            cwd=os.getcwd(),
                            model=options.model,
                            effort=options.effort,
                        )

                    session_capture = explicit_capture
                status = stream_events(
                    adapter_name,
                    activity_path,
                    options.log_path,
                    process.stdout,
                    session_capture=session_capture,
                )
            except OSError as exc:
                stream_failed = True
                print(f"{adapter_name} adapter: event stream failed: {summary(str(exc), None)}", file=sys.stderr)
            finally:
                if process.stdout is not None:
                    with contextlib.suppress(OSError):
                        process.stdout.close()
                native_status = process.wait()

            usage = status.usage if status is not None else _empty_usage(adapter_name)
            if status is not None:
                if adapter_name == "pi":
                    usage = augment_pi_usage(usage, status.subagent_results, pi_session_root)
                elif adapter_name == "opencode":
                    usage = augment_opencode_usage(usage, _opencode_database_path(inherited_env))
            usage_ok = _write_usage(options.log_path.with_suffix(".usage.json"), usage)
            if status is not None and not status.resume_ok:
                return 1
            if native_status == RATE_LIMIT_RC:
                return RATE_LIMIT_RC
            if status is not None and status.rate_limit_error is not None:
                print(
                    f"{adapter_name} adapter: rate limit hit: {summary(status.rate_limit_error, None)}", file=sys.stderr
                )
                return RATE_LIMIT_RC
            if native_status == POLICY_BLOCKED_RC:
                return POLICY_BLOCKED_RC
            if status is not None and status.policy_block_error is not None:
                print(
                    f"{adapter_name} adapter: policy block: {summary(status.policy_block_error, None)}",
                    file=sys.stderr,
                )
                return POLICY_BLOCKED_RC
            if native_status != 0 and status is not None and status.plain_policy_block_error is not None:
                print(
                    f"{adapter_name} adapter: plain policy diagnostic: "
                    f"{summary(status.plain_policy_block_error, None)}",
                    file=sys.stderr,
                )
                return POLICY_BLOCKED_RC
            if status is not None and status.transient_error is not None:
                print(
                    f"{adapter_name} adapter: transient failure: {summary(status.transient_error, None)}",
                    file=sys.stderr,
                )
                return TRANSIENT_FAILURE_RC
            if native_status != 0 and status is not None and status.plain_transient_error is not None:
                print(
                    f"{adapter_name} adapter: plain transient diagnostic: "
                    f"{summary(status.plain_transient_error, None)}",
                    file=sys.stderr,
                )
                return TRANSIENT_FAILURE_RC
            if native_status != 0:
                # Not logged in, an unknown model, and similar CLI failures
                # otherwise reach only the phase log; show the reason where the
                # phase failure is reported.
                reason = _failure_reason(status, options.log_path)
                if reason:
                    print(f"{adapter_name} adapter: CLI exited with status {native_status}: {reason}", file=sys.stderr)
                # 74 is Specular's normalized transient contract, not a native
                # CLI passthrough. An unrelated EX_IOERR must not trigger twenty
                # session resumes without a classified provider diagnostic, nor
                # a native 72 the credential-refresh resumes.
                return 1 if native_status in (TRANSIENT_FAILURE_RC, AUTH_REFRESH_FAILURE_RC) else native_status
            if stream_failed or status is None or not status.log_ok or not usage_ok:
                return 1
            failure = status.structured_error or status.terminal_error
            if failure:
                print(f"{adapter_name} adapter: {summary(failure, None)}", file=sys.stderr)
                return 1
            return 0
        finally:
            if temporary_activity and activity_path is not None:
                with contextlib.suppress(OSError):
                    activity_path.unlink()
            if pi_session_root is not None:
                with contextlib.suppress(OSError):
                    shutil.rmtree(pi_session_root)
            options.cleanup()
__SPECULAR_FILE_END__
cat > 'src/specular/adapters/utils/policy.py' <<'__SPECULAR_FILE_END__'
"""Provider-policy error classification shared by every agent adapter."""

from __future__ import annotations

import json
import re
from collections.abc import Mapping
from pathlib import Path

from .transient import looks_transient

# Dedicated adapter outcome consumed by the common phase runner. Keep it
# distinct from quota's EX_TEMPFAIL (75): a policy block needs a changed
# request immediately, not backoff followed by a replay.
POLICY_BLOCKED_RC = 76
# Internal event-stream outcome: a final out-of-band diagnostic looks like a
# policy block, but the wrapper must still confirm that the CLI itself failed.
# Adapters normalize this to POLICY_BLOCKED_RC; the phase runner never sees it.
PLAIN_POLICY_DIAGNOSTIC_RC = 77
_FAILED_LOG_SCAN_BYTES = 256 * 1024

_POLICY_CODES = {
    "content_filter",
    "content_filtering",
    "content_policy",
    "content_policy_violation",
    "content_policy_violation_error",
    "cyber_policy",
}
_POLICY_TEXT_RE = re.compile(
    r"(?:cyber[_\s-]*policy|content[_\s-]*policy|content filtering policy|"
    r"output blocked by content filtering|blocked by (?:the )?(?:model(?:'s)? )?content filter|"
    r"flagged for possible cybersecurity risk)",
    re.IGNORECASE,
)
# Claude Code's real-time safeguard diagnostic: "API Error: <model>'s
# safeguards flagged this message. ..." followed by a "Details: `[cyber]`"
# category line. Applied only on Claude Code paths.
_CLAUDE_SAFEGUARD_TEXT_RE = re.compile(r"safeguards flagged this message|details:\s*`?\[cyber\]`?", re.IGNORECASE)
# Correlation identifiers that Claude Code appends after that diagnostic
# ("Request ID: req_...", "Message ID: msg_..."). They carry no failure class,
# so the Claude Code fallback looks past them; any other trailing line still
# ends the backward scan.
_DIAGNOSTIC_ID_TRAILER_RE = re.compile(r"(?:request|message)[ _-]?id\s*[:=]\s*\S+", re.IGNORECASE)


def _normalized_code(value: str) -> str:
    return re.sub(r"[^a-z0-9]+", "_", value.casefold()).strip("_")


def looks_policy_blocked(value: object, depth: int = 0) -> bool:
    """Recognize a policy block inside an already identified error payload.

    Callers must first establish that ``value`` came from a provider/terminal
    error envelope. This intentionally does not decide whether arbitrary agent
    output is an error: an agent may quote an old policy message while fixing
    exactly this failure.
    """
    if depth > 4:
        return False
    if isinstance(value, str):
        return _normalized_code(value) in _POLICY_CODES or bool(_POLICY_TEXT_RE.search(value))
    if not isinstance(value, dict):
        return False

    for key in ("code", "errorCode", "error_code", "errorType", "error_type", "name", "type"):
        code = value.get(key)
        if isinstance(code, str) and _normalized_code(code) in _POLICY_CODES:
            return True
    for key in ("message", "errorMessage", "error_message", "responseBody", "response_body"):
        if looks_policy_blocked(value.get(key), depth + 1):
            return True
    return any(
        looks_policy_blocked(value.get(key), depth + 1) for key in ("data", "error", "cause", "body", "response")
    )


def looks_claude_safeguard_block(value: object) -> bool:
    """Recognize Claude Code's safeguard diagnostic in an identified error.

    Like ``looks_policy_blocked``, callers must first establish that ``value``
    is a failed Claude Code result or its failed CLI's final diagnostic.
    """
    return isinstance(value, str) and bool(_CLAUDE_SAFEGUARD_TEXT_RE.search(value))


def refusal_policy_block(record: Mapping[str, object]) -> bool:
    """Whether a failed Claude result is a provider safety refusal.

    Claude Code reports real-time safeguard blocks as a terminal ``result``
    whose ``stop_reason`` is ``"refusal"`` and which carries no API status; the
    accompanying text varies by model and CLI release. A refusal stop next to
    an API status (429, 5xx) or a transient transport diagnostic belongs to
    that failure instead, so rate-limit waits and transient backoff keep
    precedence and do not spend the policy budget. Callers must first establish
    that the result envelope itself failed: a successful turn is never
    reclassified.
    """
    stop_reason = record.get("stop_reason")
    if not isinstance(stop_reason, str) or stop_reason.casefold() != "refusal":
        return False
    if record.get("api_error_status") not in (None, "", 0, "0"):
        return False
    return not (looks_transient(record) or looks_transient(record.get("result")))


def _final_diagnostic_line(text: str, *, skip_id_trailers: bool) -> str:
    """The final non-empty line of ``text``, optionally past correlation IDs."""
    for line in reversed(text.splitlines()):
        line = line.strip()
        if line and not (skip_id_trailers and _DIAGNOSTIC_ID_TRAILER_RE.fullmatch(line)):
            return line
    return ""


def final_diagnostic_has_policy_block(text: str, *, claude: bool = False) -> bool:
    """Classify only a failed CLI's final non-empty diagnostic line.

    ``claude=True`` is for Claude Code's own out-of-band output: it also
    recognizes the safeguard diagnostic and looks past the Request ID /
    Message ID lines that follow it. Other fallbacks may scan an agent's
    transcript (Copilot text mode), where an ID line is not a CLI trailer.
    """
    diagnostic = _final_diagnostic_line(text, skip_id_trailers=claude)
    if not diagnostic:
        return False
    try:
        json.loads(diagnostic)
    except (TypeError, ValueError):
        pass
    else:
        # A valid JSON line belongs to an agent/event channel. Structured error
        # envelopes are classified by the adapter parser, not this fallback.
        return False
    return looks_policy_blocked(diagnostic) or (claude and looks_claude_safeguard_block(diagnostic))


def failed_log_has_policy_block(path: Path) -> bool:
    """Narrow fallback for a failed CLI run that could not emit JSON events."""
    try:
        with path.open("rb") as stream:
            stream.seek(0, 2)
            stream.seek(max(0, stream.tell() - _FAILED_LOG_SCAN_BYTES))
            text = stream.read(_FAILED_LOG_SCAN_BYTES).decode("utf-8", errors="replace")
    except OSError:
        return False
    return final_diagnostic_has_policy_block(text)
__SPECULAR_FILE_END__
cat > 'src/specular/adapters/utils/resume.py' <<'__SPECULAR_FILE_END__'
"""Durable native-session identity for adapter retries and resumes.

The phase runner owns the state-file path for one logical agent turn.  An
adapter records the exact native session ID emitted by that invocation and
loads it again only when the runner deliberately reuses the same path.  The
binding fields prevent a stale or cross-adapter state file from silently
resuming the wrong conversation.
"""

from __future__ import annotations

import contextlib
import json
import os
import stat
import sys
import tempfile
from pathlib import Path
from typing import Any

SCHEMA_VERSION = 1
MAX_STATE_BYTES = 64 * 1024
MAX_SESSION_ID_CHARS = 1024
# Private event-stream status. Shell adapters normalize this to a generic
# failure before returning to the phase runner; it must never be confused with
# native rate-limit (75) or policy (76) statuses.
RESUME_STATE_FAILURE_RC = 79


class ResumeStateError(ValueError):
    """A resume-state file is unsafe, corrupt, or belongs to another run."""


def _text(value: str | None) -> str:
    return value or ""


def _cwd(value: str) -> str:
    if not value:
        raise ResumeStateError("cwd is empty")
    return os.path.realpath(value)


def _validate_session_id(value: object) -> str:
    if not isinstance(value, str) or not value or value != value.strip():
        raise ResumeStateError("session_id must be a non-empty trimmed string")
    if len(value) > MAX_SESSION_ID_CHARS or any(ord(char) < 32 for char in value):
        raise ResumeStateError("session_id contains invalid characters")
    if value.startswith("-"):
        # Every supported CLI receives this value as the operand of a resume
        # option. Refuse option-like IDs even though wrappers use argv arrays:
        # native parsers are not consistent about accepting them as values.
        raise ResumeStateError("session_id must not begin with '-'")
    return value


def _load_payload(path: Path) -> dict[str, Any] | None:
    try:
        metadata = path.lstat()
    except FileNotFoundError:
        return None
    except OSError as exc:
        raise ResumeStateError(f"cannot inspect {path}: {exc}") from exc
    if not stat.S_ISREG(metadata.st_mode) or path.is_symlink():
        raise ResumeStateError(f"resume state is not a regular file: {path}")
    if metadata.st_size > MAX_STATE_BYTES:
        raise ResumeStateError(f"resume state is too large: {path}")
    try:
        payload = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, UnicodeError, json.JSONDecodeError) as exc:
        raise ResumeStateError(f"cannot read {path}: {exc}") from exc
    if not isinstance(payload, dict):
        raise ResumeStateError(f"resume state must be a JSON object: {path}")
    return payload


def _validate_binding(
    payload: dict[str, Any],
    *,
    path: Path,
    adapter: str,
    cwd: str,
    model: str,
    effort: str,
    codex_profile: str = "",
) -> str:
    expected = {
        "version": SCHEMA_VERSION,
        "adapter": adapter,
        "cwd": _cwd(cwd),
        "model": _text(model),
        "effort": _text(effort),
    }
    for key, value in expected.items():
        if payload.get(key) != value:
            raise ResumeStateError(f"resume state {path} has {key}={payload.get(key)!r}; expected {value!r}")
    # Recorded only when set; a missing key means the base Codex config.
    recorded_profile = payload.get("codex_profile", "")
    if recorded_profile != _text(codex_profile):
        raise ResumeStateError(
            f"resume state {path} has codex_profile={recorded_profile!r}; expected {_text(codex_profile)!r}"
        )
    return _validate_session_id(payload.get("session_id"))


def read_session_id(
    path: str | Path | None,
    *,
    adapter: str,
    cwd: str,
    model: str = "",
    effort: str = "",
    codex_profile: str = "",
) -> str | None:
    """Return the bound native session ID, or ``None`` for a fresh turn."""
    if path is None or not str(path):
        return None
    state_path = Path(path)
    payload = _load_payload(state_path)
    if payload is None:
        return None
    return _validate_binding(
        payload,
        path=state_path,
        adapter=adapter,
        cwd=cwd,
        model=model,
        effort=effort,
        codex_profile=codex_profile,
    )


def capture_session_id(
    path: str | Path | None,
    *,
    adapter: str,
    session_id: str,
    cwd: str,
    model: str = "",
    effort: str = "",
    codex_profile: str = "",
) -> None:
    """Atomically bind ``path`` to one exact native session.

    Re-observing the same ID is harmless.  A different ID is an integrity
    failure: continuing would merge independent agent histories.
    """
    if path is None or not str(path):
        return
    state_path = Path(path)
    session_id = _validate_session_id(session_id)

    def accept_existing() -> bool:
        existing = _load_payload(state_path)
        if existing is None:
            return False
        bound = _validate_binding(
            existing,
            path=state_path,
            adapter=adapter,
            cwd=cwd,
            model=model,
            effort=effort,
            codex_profile=codex_profile,
        )
        if bound != session_id:
            raise ResumeStateError(f"resume state {state_path} changed session ID from {bound!r} to {session_id!r}")
        return True

    if accept_existing():
        return

    payload = {
        "version": SCHEMA_VERSION,
        "adapter": adapter,
        "session_id": session_id,
        "cwd": _cwd(cwd),
        "model": _text(model),
        "effort": _text(effort),
    }
    if _text(codex_profile):
        payload["codex_profile"] = _text(codex_profile)
    try:
        state_path.parent.mkdir(parents=True, exist_ok=True)
        fd, raw_temporary = tempfile.mkstemp(prefix=f".{state_path.name}.", suffix=".tmp", dir=state_path.parent)
        temporary = Path(raw_temporary)
        try:
            with os.fdopen(fd, "w", encoding="utf-8") as stream:
                json.dump(payload, stream, indent=2, sort_keys=True)
                stream.write("\n")
                stream.flush()
                os.fsync(stream.fileno())
            # `replace` would let two simultaneous first events silently
            # overwrite each other. A same-directory hard-link publishes the
            # fully fsynced temporary inode with create-if-absent semantics.
            # The loser then validates the winner's exact binding below.
            try:
                os.link(temporary, state_path, follow_symlinks=False)
            except FileExistsError:
                if not accept_existing():  # pragma: no cover - EEXIST guarantees an entry
                    raise ResumeStateError(f"resume state disappeared during capture: {state_path}") from None
            else:
                directory_fd = os.open(
                    state_path.parent,
                    os.O_RDONLY | getattr(os, "O_DIRECTORY", 0),
                )
                try:
                    os.fsync(directory_fd)
                finally:
                    os.close(directory_fd)
        finally:
            with contextlib.suppress(FileNotFoundError):
                temporary.unlink()
    except OSError as exc:
        raise ResumeStateError(f"cannot write {state_path}: {exc}") from exc


def _main(argv: list[str]) -> int:
    if len(argv) not in {6, 7} or argv[0] != "read":
        print("usage: resume.py read PATH ADAPTER CWD MODEL EFFORT [CODEX_PROFILE]", file=sys.stderr)
        return 2
    _, path, adapter, cwd, model, effort = argv[:6]
    codex_profile = argv[6] if len(argv) == 7 else ""
    try:
        session_id = read_session_id(
            path,
            adapter=adapter,
            cwd=cwd,
            model=model,
            effort=effort,
            codex_profile=codex_profile,
        )
    except ResumeStateError as exc:
        print(f"adapter resume state failed: {exc}", file=sys.stderr)
        return 1
    if session_id is not None:
        print(session_id)
    return 0


if __name__ == "__main__":
    raise SystemExit(_main(sys.argv[1:]))
__SPECULAR_FILE_END__
cat > 'src/specular/adapters/utils/run_lock.py' <<'__SPECULAR_FILE_END__'
"""Run-lock lease propagation for native provider processes."""

from __future__ import annotations

import os
import stat
from collections.abc import Mapping

RUN_LOCK_FD_ENV = "SPECULAR_RUN_LOCK_FD"
CI_LOCK_FD_ENV = "SPECULAR_CI_LOCK_FD"
CI_EVENT_LOCK_FD_ENV = "SPECULAR_CI_EVENT_LOCK_FD"


class RunLockError(OSError):
    """The inherited run-lock lease is missing or unsafe to propagate."""


def inherited_run_lock_fds(env: Mapping[str, str] | None = None) -> tuple[int, ...]:
    """Return the validated run-lock lease inherited from the dispatcher."""
    source = os.environ if env is None else env
    descriptors: list[int] = []
    for key in (RUN_LOCK_FD_ENV, CI_LOCK_FD_ENV, CI_EVENT_LOCK_FD_ENV):
        raw = source.get(key)
        if raw is None:
            continue
        try:
            fd = int(raw)
            info = os.fstat(fd)
        except (OSError, ValueError) as exc:
            raise RunLockError("inherited Specular run lock is unavailable") from exc
        if fd < 3 or not stat.S_ISREG(info.st_mode):
            raise RunLockError("inherited Specular run lock is invalid")
        descriptors.append(fd)
    return tuple(dict.fromkeys(descriptors))
__SPECULAR_FILE_END__
cat > 'src/specular/adapters/utils/sandbox.py' <<'__SPECULAR_FILE_END__'
"""Optional outer srt sandbox shared by the agent adapters."""

from __future__ import annotations

import os
import sys
from collections.abc import Iterable


def wrap(cmd: list[str], work_dir: str, *, write: Iterable[str] = ()) -> list[str]:
    """Optionally wrap the agent command in the outer srt sandbox (M1.3).

    Opt-in via ``SPECULAR_SANDBOX=on``; additive — when off/unset the command is
    returned byte-for-byte (legacy). One outer srt layer wraps the agent and every
    descendant it spawns (TLC / MCP / build); the agent's own approval bypass
    stays, so there is no nested second sandbox. Backend path is repo-relative but
    overridable via ``SPECULAR_SANDBOX_BACKEND`` (e.g. an installed layout).
    ``write`` adds paths the agent itself must write for this run.
    """
    if os.environ.get("SPECULAR_SANDBOX", "").lower() != "on":
        return cmd
    backend = os.environ.get("SPECULAR_SANDBOX_BACKEND") or os.path.normpath(
        os.path.join(
            os.path.dirname(os.path.abspath(__file__)),
            "..",
            "..",
            "..",
            "..",
            "scripts",
            "launch",
            "sandbox",
            "backend.mjs",
        )
    )
    workspace = work_dir or os.getcwd()
    wrapped = ["node", backend, "--workspace", workspace]
    config = os.environ.get("SPECULAR_SANDBOX_CONFIG", "")
    if config:
        wrapped += ["--config", config]
    for path in write:
        wrapped += ["--write", path]
    return [*wrapped, "--", *cmd]


# The agents whose adapter runs them in the sandbox.
SUPPORTED_AGENTS = ("claude-code", "codex", "cursor-cli")


def warn_unsupported(agents: Iterable[str]) -> None:
    """Warn about each agent that runs without the sandbox although ``SPECULAR_SANDBOX=on``."""
    if os.environ.get("SPECULAR_SANDBOX", "").lower() != "on":
        return
    for agent in sorted(set(agents) - set(SUPPORTED_AGENTS)):
        print(
            f"WARNING: SPECULAR_SANDBOX=on, but agent '{agent}' does not support the sandbox; "
            f"running it without the sandbox (supported: {', '.join(SUPPORTED_AGENTS)})",
            file=sys.stderr,
        )
__SPECULAR_FILE_END__
cat > 'src/specular/adapters/utils/text.py' <<'__SPECULAR_FILE_END__'
"""Terminal-safe rendering helpers shared by adapter runtimes."""

from __future__ import annotations

import re
from pathlib import Path

_ESCAPE_RE = re.compile(r"\x1b(?:\][^\x07]*(?:\x07|\x1b\\)|\[[0-?]*[ -/]*[@-~])")
_CONTROL_RE = re.compile(r"[\x00-\x1f\x7f-\x9f]")
_CONTROL_KEEP_NL_RE = re.compile(r"[\x00-\x09\x0b-\x1f\x7f-\x9f]")
SUMMARY_LIMIT = 180


def _strip_escapes(text: str) -> str:
    return _ESCAPE_RE.sub("", text)


def summary(text: str, limit: int | None = SUMMARY_LIMIT) -> str:
    """Flatten agent-controlled text to one terminal-safe line."""
    text = _CONTROL_RE.sub(" ", _strip_escapes(text))
    result = " ".join(text.split())
    if limit is not None and len(result) > limit:
        return result[: limit - 3].rstrip() + "..."
    return result


def failure_reason(reason: str, lines: int, log_path: Path) -> str:
    """*reason* as one terminal line, naming *log_path* for the full message
    when the CLI printed *lines* > 1 lines or the reason is shortened."""
    shown = summary(reason)
    if lines > 1:
        return f"{shown} ({lines} lines; full message in {log_path.absolute()})"
    if shown != summary(reason, None):
        return f"{shown} (full message in {log_path.absolute()})"
    return shown


def readable(text: str) -> str:
    """Preserve line structure while removing terminal control sequences."""
    text = _CONTROL_KEEP_NL_RE.sub(" ", _strip_escapes(text))
    return "\n".join(line.rstrip() for line in text.split("\n")).strip("\n")


def readable_fragment(text: str) -> str:
    """Sanitize streamed text without changing its spacing or line breaks."""
    return _CONTROL_KEEP_NL_RE.sub(" ", _strip_escapes(text))


def _string_arg(arguments: object, *keys: str) -> str:
    if not isinstance(arguments, dict):
        return ""
    for key in keys:
        value = arguments.get(key)
        if isinstance(value, str) and value.strip():
            return value
    return ""


def tool_summary(name: str, arguments: object) -> str:
    """Render one safe, concise description of an agent tool invocation."""
    name = summary(name, 60) or "tool"
    lowered = name.casefold()
    command = _string_arg(arguments, "command", "cmd")
    path = _string_arg(arguments, "file_path", "path")
    pattern = _string_arg(arguments, "pattern", "query")
    description = _string_arg(arguments, "description", "intent", "prompt")
    if lowered in {"bash", "shell", "powershell", "command_execution"} and command:
        command = command.removeprefix("/bin/bash -lc ").removeprefix("/bin/sh -lc ")
        if len(command) >= 2 and command[0] == command[-1] and command[0] in {'"', "'"}:
            command = command[1:-1]
        return f"running {summary(command, 160)}"
    if lowered in {"read", "view", "read_file"} and path:
        return f"reading {summary(path)}"
    if lowered in {"edit", "write", "write_file", "notebookedit"} and path:
        return f"editing {summary(path)}"
    if lowered in {"grep", "glob", "search", "websearch", "web_search"} and pattern:
        return f"searching for {summary(pattern)}"
    if lowered in {"task", "spawnagent", "spawn_agent"}:
        detail = f": {summary(description)}" if description else ""
        return f"spawning subagent{detail}"
    if lowered in {"taskoutput", "wait"}:
        return "waiting for subagents"
    detail = f": {summary(description)}" if description else ""
    return f"using {name}{detail}"
__SPECULAR_FILE_END__
cat > 'src/specular/adapters/utils/transient.py' <<'__SPECULAR_FILE_END__'
"""Narrow classification for retryable provider and transport failures.

Adapters use a dedicated result code so the phase runner can resume the exact
native session instead of replaying an entire phase.  Arbitrary agent text is
never classified here: callers must first establish that the value came from a
provider error envelope, or that it is the final diagnostic of a failed CLI.
"""

from __future__ import annotations

import json
import re
from pathlib import Path

TRANSIENT_FAILURE_RC = 74
# A failed OAuth credential refresh. Sessions that share one login can race on
# the rotating refresh token; the loser fails although the next attempt reads
# the winner's fresh credentials. A login that is genuinely dead fails the same
# way, so the phase runner resumes this status only a few times.
AUTH_REFRESH_FAILURE_RC = 72
# Like policy's plain-diagnostic code, this is private to an adapter wrapper.
# The wrapper may normalize it only after confirming that the native CLI failed.
PLAIN_TRANSIENT_DIAGNOSTIC_RC = 78
_FAILED_LOG_SCAN_BYTES = 256 * 1024

_TRANSIENT_CODES = {
    "api_connection_error",
    "api_timeout_error",
    "connection_error",
    "eai_again",
    "econnaborted",
    "econnrefused",
    "econnreset",
    "ehostunreach",
    "enetdown",
    "enetreset",
    "enetunreach",
    "enotfound",
    "epipe",
    "etimedout",
    "engine_overloaded",
    "fetch_failed",
    "internal_server_error",
    "model_at_capacity",
    "network_error",
    "overloaded",
    "overloaded_error",
    "request_timeout",
    "server_error",
    "service_unavailable",
    "socket_hang_up",
    "temporarily_unavailable",
    "timeout",
    "transport_error",
    "und_err_connect_timeout",
    "und_err_socket",
}
_TRANSIENT_TEXT_RE = re.compile(
    r"(?:\bhttp(?:\s+status)?\s*[:=]?\s*(?:500|502|503|504|529)\b|"
    r"\bstatus(?:\s+code)?\s*[:=]?\s*(?:500|502|503|504|529)\b|"
    r"\bapi\s+error\s*[:=-]?\s*(?:500|502|503|504|529)\b|"
    r"selected model is at capacity|model (?:is )?at capacity|"
    r"(?:server|service|provider|model) (?:is )?(?:temporarily )?unavailable|"
    r"internal server error|overloaded[_\s-]*error|(?:server|model) overloaded|"
    r"upstream (?:request )?(?:timed out|timeout|connect error)|"
    r"request (?:timed out|timeout)|gateway (?:timed out|timeout)|"
    r"connection (?:reset|closed|refused|terminated)|"
    r"transport (?:error|closed)|network error|socket hang up|fetch failed|"
    r"\b(?:eai_again|econnaborted|econnrefused|econnreset|ehostunreach|"
    r"enetdown|enetreset|enetunreach|enotfound|epipe|etimedout|und_err_connect_timeout|und_err_socket)\b)",
    re.IGNORECASE,
)

# Plain output lacks the trusted provider-error envelope available to
# ``looks_transient``. Require the final CLI diagnostic to start like an
# operational error, so agent prose such as "the test expects HTTP 503" cannot
# turn an unrelated native failure into repeated resume attempts.
_PLAIN_TRANSIENT_DIAGNOSTIC_RE = re.compile(
    r"^\s*(?:(?:error|fatal)(?:\[[^\]]+\])?\s*[:=-]\s*)?(?:"
    r"(?:http(?:\s+status)?|status(?:\s+code)?|api\s+error)\s*[:=]?\s*(?:500|502|503|504|529)\b|"
    r"selected model is at capacity\b|model (?:is )?at capacity\b|"
    r"(?:server|service|provider|model) (?:is )?(?:temporarily )?unavailable\b|"
    r"internal server error\b|overloaded[_\s-]*error\b|(?:server|model) overloaded\b|"
    r"upstream (?:request )?(?:timed out|timeout|connect error)\b|"
    r"request (?:timed out|timeout)\b|gateway (?:timed out|timeout)\b|"
    r"connection (?:reset|closed|refused|terminated)\b|"
    r"transport (?:error|closed)\b|network error\b|socket hang up\b|"
    r"typeerror\s*:\s*fetch failed\s*\Z|fetch failed\b|"
    r"(?:(?:read|write|connect|getaddrinfo)\s+)?(?:eai_again|econnaborted|econnrefused|econnreset|ehostunreach|"
    r"enetdown|enetreset|enetunreach|enotfound|epipe|etimedout|und_err_connect_timeout|und_err_socket)\b"
    r")",
    re.IGNORECASE,
)

# The CLI's non-interactive diagnostics for a failed credential refresh, and
# the underlying error messages: the refresh token was rejected (typically
# because a concurrent session already rotated it) or another session held the
# refresh lock. A revoked token, an invalid API key, or a full config disk is
# not a race and is deliberately absent. The message must start the diagnostic,
# so a longer text that merely mentions one of them never matches.
_AUTH_REFRESH_DIAGNOSTIC_RE = re.compile(
    r"^\s*(?:(?:error|fatal)(?:\[[^\]]+\])?\s*[:=-]\s*)?(?:"
    r"(?:failed to authenticate\s*:\s*)?oauth session expired and could not be refreshed\b|"
    r"oauth refresh token is no longer valid\b|"
    r"(?:failed to refresh oauth token|oauth access token could not be refreshed)\s*:\s*"
    r"another claude code process is (?:refreshing it|holding the refresh lock)\b"
    r")",
    re.IGNORECASE,
)


def _normalized_code(value: str) -> str:
    value = re.sub(r"([A-Z]+)([A-Z][a-z])", r"\1_\2", value)
    value = re.sub(r"([a-z0-9])([A-Z])", r"\1_\2", value)
    return re.sub(r"[^a-z0-9]+", "_", value.casefold()).strip("_")


def _is_transient_code(value: str) -> bool:
    normalized = _normalized_code(value)
    return normalized in _TRANSIENT_CODES or normalized.removesuffix("_error") in _TRANSIENT_CODES


def looks_transient(value: object, depth: int = 0) -> bool:
    """Recognize a transient failure inside an identified error payload."""
    if depth > 4:
        return False
    if isinstance(value, str):
        return _is_transient_code(value) or bool(_TRANSIENT_TEXT_RE.search(value))
    if not isinstance(value, dict):
        return False

    for key in ("statusCode", "status_code", "status"):
        status = value.get(key)
        if status in {500, 502, 503, 504, 529, "500", "502", "503", "504", "529"}:
            return True
    for key in ("code", "errorCode", "error_code", "errorType", "error_type", "name", "type"):
        code = value.get(key)
        if isinstance(code, str) and _is_transient_code(code):
            return True
    for key in ("message", "errorMessage", "error_message", "responseBody", "response_body"):
        if looks_transient(value.get(key), depth + 1):
            return True
    return any(looks_transient(value.get(key), depth + 1) for key in ("data", "error", "cause", "body", "response"))


def _final_plain_diagnostic(text: str) -> str:
    """The final non-empty line of a CLI capture, or "" when it is JSON."""
    diagnostic = next((line.strip() for line in reversed(text.splitlines()) if line.strip()), "")
    if not diagnostic:
        return ""
    try:
        json.loads(diagnostic)
    except (TypeError, ValueError):
        return diagnostic
    return ""


def final_diagnostic_has_transient_failure(text: str) -> bool:
    """Classify only a failed CLI's final non-empty, non-JSON diagnostic."""
    diagnostic = _final_plain_diagnostic(text)
    return bool(diagnostic) and bool(_PLAIN_TRANSIENT_DIAGNOSTIC_RE.search(diagnostic))


def looks_auth_refresh_failure(value: object) -> bool:
    """Recognize a credential-refresh failure as an identified error's text.

    Like ``looks_transient``, callers must first establish that ``value`` is
    the message of a failed terminal envelope, never agent-authored output.
    """
    return isinstance(value, str) and bool(_AUTH_REFRESH_DIAGNOSTIC_RE.match(value))


def final_diagnostic_has_auth_refresh_failure(text: str) -> bool:
    """Classify only a failed CLI's final non-empty, non-JSON diagnostic."""
    diagnostic = _final_plain_diagnostic(text)
    return bool(diagnostic) and looks_auth_refresh_failure(diagnostic)


def failed_log_has_transient_failure(path: Path) -> bool:
    """Narrow fallback for a failed CLI run that could not emit JSON events."""
    try:
        with path.open("rb") as stream:
            stream.seek(0, 2)
            stream.seek(max(0, stream.tell() - _FAILED_LOG_SCAN_BYTES))
            text = stream.read(_FAILED_LOG_SCAN_BYTES).decode("utf-8", errors="replace")
    except OSError:
        return False
    return final_diagnostic_has_transient_failure(text)
__SPECULAR_FILE_END__
cat > 'src/specular/adapters/utils/usage.py' <<'__SPECULAR_FILE_END__'
"""Normalized usage accounting and provider-specific child-session collection."""

from __future__ import annotations

import contextlib
import json
import math
import sqlite3
import stat
import sys
from collections.abc import Iterable
from dataclasses import dataclass
from pathlib import Path

from .text import summary


@dataclass
class UsageTotals:
    session_id: str | None = None
    total_cost_usd: float | None = None
    input_tokens: int = 0
    cached_input_tokens: int = 0
    cache_write_input_tokens: int = 0
    output_tokens: int = 0
    reasoning_output_tokens: int = 0
    output_includes_reasoning: bool = False

    def add(self, other: UsageTotals) -> None:
        self.input_tokens += other.input_tokens
        self.cached_input_tokens += other.cached_input_tokens
        self.cache_write_input_tokens += other.cache_write_input_tokens
        self.output_tokens += other.output_tokens
        self.reasoning_output_tokens += other.reasoning_output_tokens
        self.output_includes_reasoning = self.output_includes_reasoning or other.output_includes_reasoning
        if other.total_cost_usd is not None:
            self.total_cost_usd = (self.total_cost_usd or 0.0) + other.total_cost_usd

    def add_cost(self, value: object) -> None:
        if isinstance(value, (int, float)) and not isinstance(value, bool):
            try:
                cost = float(value)
            except OverflowError:
                return
            if cost >= 0 and math.isfinite(cost):
                self.total_cost_usd = (self.total_cost_usd or 0.0) + cost

    def as_payload(self, agent: str) -> dict[str, object]:
        return {
            "agent": agent,
            "session_id": self.session_id,
            "session_file": None,
            "total_cost_usd": self.total_cost_usd,
            "usage": self.as_usage(),
        }

    def as_usage(self) -> dict[str, int]:
        total = self.input_tokens + self.cached_input_tokens + self.cache_write_input_tokens + self.output_tokens
        if not self.output_includes_reasoning:
            total += self.reasoning_output_tokens
        return {
            "input_tokens": self.input_tokens,
            "cached_input_tokens": self.cached_input_tokens,
            "cache_write_input_tokens": self.cache_write_input_tokens,
            "output_tokens": self.output_tokens,
            "reasoning_output_tokens": self.reasoning_output_tokens,
            "total_tokens": total,
        }

    @classmethod
    def from_payload(cls, payload: dict[str, object]) -> UsageTotals:
        session_id = payload.get("session_id")
        totals = cls(
            session_id=session_id if isinstance(session_id, str) else None,
            output_includes_reasoning=payload.get("agent") in {"opencode", "agy", "cursor-cli"},
        )
        totals.add_cost(payload.get("total_cost_usd"))
        usage = payload.get("usage")
        if isinstance(usage, dict):
            totals.input_tokens = token_count(usage.get("input_tokens"))
            totals.cached_input_tokens = token_count(usage.get("cached_input_tokens"))
            totals.cache_write_input_tokens = token_count(usage.get("cache_write_input_tokens"))
            totals.output_tokens = token_count(usage.get("output_tokens"))
            totals.reasoning_output_tokens = token_count(usage.get("reasoning_output_tokens"))
        return totals


def token_count(value: object) -> int:
    if isinstance(value, bool):
        return 0
    if isinstance(value, int):
        return value if value >= 0 else 0
    if not isinstance(value, float):
        return 0
    if value < 0 or not math.isfinite(value) or not value.is_integer():
        return 0
    return int(value)


def accumulate_usage(adapter_name: str, record: object, totals: UsageTotals) -> None:
    """Accumulate one provider event into normalized counters."""
    if not isinstance(record, dict):
        return
    if adapter_name == "cursor-cli":
        # Cursor's output token count already includes its reasoning tokens
        # and it reports no cost, so total_cost_usd stays None (incomplete).
        totals.output_includes_reasoning = True
        session_id = record.get("session_id")
        if totals.session_id is None and isinstance(session_id, str) and session_id:
            totals.session_id = session_id
        if record.get("type") != "result":
            return
        usage = record.get("usage")
        if not isinstance(usage, dict):
            return
        totals.input_tokens += token_count(usage.get("inputTokens"))
        totals.output_tokens += token_count(usage.get("outputTokens"))
        totals.reasoning_output_tokens += token_count(usage.get("reasoningTokens"))
        totals.cached_input_tokens += token_count(usage.get("cacheReadTokens"))
        totals.cache_write_input_tokens += token_count(usage.get("cacheWriteTokens"))
        return
    if adapter_name == "agy":
        totals.output_includes_reasoning = True
        conversation_id = record.get("conversation_id")
        if totals.session_id is None and isinstance(conversation_id, str) and conversation_id:
            totals.session_id = conversation_id
        if record.get("event") != "step_update":
            return
        update = record.get("step_update")
        if not isinstance(update, dict):
            return
        if totals.session_id is None and isinstance(update.get("conversation_id"), str) and update["conversation_id"]:
            totals.session_id = update["conversation_id"]
        if update.get("state") != "DONE":
            return
        usage = update.get("usage")
        if not isinstance(usage, dict):
            return
        totals.input_tokens += token_count(usage.get("input_tokens"))
        totals.output_tokens += token_count(usage.get("output_tokens"))
        totals.reasoning_output_tokens += token_count(usage.get("thinking_tokens"))
        totals.cached_input_tokens += token_count(usage.get("cache_read_tokens"))
        return
    if adapter_name == "opencode":
        totals.output_includes_reasoning = True
        session_id = record.get("sessionID")
        if totals.session_id is None and isinstance(session_id, str):
            totals.session_id = session_id
        if record.get("type") != "step_finish":
            return
        part = record.get("part")
        if not isinstance(part, dict):
            return
        totals.add_cost(part.get("cost"))
        tokens = part.get("tokens")
        if not isinstance(tokens, dict):
            return
        cache = tokens.get("cache")
        totals.input_tokens += token_count(tokens.get("input"))
        totals.output_tokens += token_count(tokens.get("output"))
        totals.reasoning_output_tokens += token_count(tokens.get("reasoning"))
        if isinstance(cache, dict):
            totals.cached_input_tokens += token_count(cache.get("read"))
            totals.cache_write_input_tokens += token_count(cache.get("write"))
        return
    if adapter_name != "pi":
        return
    if record.get("type") == "session":
        session_id = record.get("id")
        if totals.session_id is None and isinstance(session_id, str):
            totals.session_id = session_id
        return
    if record.get("type") != "message_end":
        return
    message = record.get("message")
    if not isinstance(message, dict) or message.get("role") != "assistant":
        return
    usage = message.get("usage")
    if not isinstance(usage, dict):
        return
    totals.input_tokens += token_count(usage.get("input"))
    totals.output_tokens += token_count(usage.get("output"))
    totals.cached_input_tokens += token_count(usage.get("cacheRead"))
    totals.cache_write_input_tokens += token_count(usage.get("cacheWrite"))
    cost = usage.get("cost")
    if isinstance(cost, dict):
        totals.add_cost(cost.get("total"))


@dataclass(frozen=True)
class PiSubagentResult:
    """One Pi subagent result and either of its available usage sources."""

    totals: UsageTotals | None
    session_file: str | None
    session_id: str | None
    agent: str | None
    model: str | None


def _pi_usage_totals(value: object) -> UsageTotals | None:
    """Normalize the compact usage object emitted by pi-subagents."""
    if not isinstance(value, dict) or not any(
        key in value for key in ("input", "inputTokens", "output", "outputTokens", "cacheRead", "cacheWrite", "cost")
    ):
        return None
    totals = UsageTotals(
        input_tokens=token_count(value.get("input", value.get("inputTokens"))),
        output_tokens=token_count(value.get("output", value.get("outputTokens"))),
        cached_input_tokens=token_count(value.get("cacheRead")),
        cache_write_input_tokens=token_count(value.get("cacheWrite")),
    )
    cost = value.get("cost")
    totals.add_cost(cost.get("total") if isinstance(cost, dict) else cost)
    return totals


def _optional_string(value: object) -> str | None:
    return value if isinstance(value, str) and value else None


def _pi_results_from_details(details: object) -> list[PiSubagentResult]:
    if not isinstance(details, dict) or not isinstance(details.get("results"), list):
        return []
    found: list[PiSubagentResult] = []

    def visit(result: object) -> None:
        if not isinstance(result, dict):
            return
        found.append(
            PiSubagentResult(
                totals=_pi_usage_totals(result.get("usage")),
                session_file=_optional_string(result.get("sessionFile")) or _optional_string(result.get("sessionPath")),
                session_id=_optional_string(result.get("sessionId")),
                agent=_optional_string(result.get("agent")),
                model=_optional_string(result.get("model")),
            )
        )
        for key in ("results", "children"):
            nested = result.get(key)
            if isinstance(nested, list):
                for child in nested:
                    visit(child)
        nested_details = result.get("details")
        if isinstance(nested_details, dict) and isinstance(nested_details.get("results"), list):
            for child in nested_details["results"]:
                visit(child)
        messages = result.get("messages")
        if isinstance(messages, list):
            for message in messages:
                if not isinstance(message, dict):
                    continue
                message_details = message.get("details")
                if isinstance(message_details, dict) and isinstance(message_details.get("results"), list):
                    for child in message_details["results"]:
                        visit(child)

    for result in details["results"]:
        visit(result)
    return found


def pi_subagent_results(record: object) -> list[PiSubagentResult]:
    """Extract inline usage and session fallbacks from a Pi subagent result."""
    if (
        not isinstance(record, dict)
        or record.get("type") != "tool_execution_end"
        or record.get("toolName") != "subagent"
    ):
        return []
    result = record.get("result")
    details = result.get("details") if isinstance(result, dict) else None
    return _pi_results_from_details(details)


def _read_pi_session_usage(path: Path) -> tuple[UsageTotals, list[PiSubagentResult]] | None:
    try:
        metadata = path.lstat()
        if not stat.S_ISREG(metadata.st_mode) or path.is_symlink():
            return None
        stream = path.open(encoding="utf-8", errors="replace")
    except OSError as exc:
        print(f"adapter usage warning: {summary(str(exc), None)}", file=sys.stderr)
        return None

    totals = UsageTotals()
    nested_results: list[PiSubagentResult] = []
    header_seen = False
    try:
        with stream:
            for line in stream:
                try:
                    record = json.loads(line)
                except (TypeError, ValueError):
                    continue
                if not header_seen:
                    if not isinstance(record, dict) or record.get("type") != "session":
                        return None
                    header_seen = True
                    session_id = record.get("id")
                    if isinstance(session_id, str):
                        totals.session_id = session_id
                    continue
                if not isinstance(record, dict) or record.get("type") != "message":
                    continue
                message = record.get("message")
                if not isinstance(message, dict):
                    continue
                if message.get("role") == "assistant":
                    accumulate_usage("pi", {"type": "message_end", "message": message}, totals)
                elif message.get("role") == "toolResult" and message.get("toolName") == "subagent":
                    nested_results.extend(_pi_results_from_details(message.get("details")))
    except OSError as exc:
        print(f"adapter usage warning: {summary(str(exc), None)}", file=sys.stderr)
        return None
    return (totals, nested_results) if header_seen else None


def _combined_usage_payload(
    agent: str,
    parent_payload: dict[str, object],
    subagent_totals: UsageTotals,
    sessions: list[dict[str, object]],
    *,
    complete: bool,
    warning: str | None = None,
) -> dict[str, object]:
    sessions.sort(key=lambda item: str(item.get("session_id") or ""))
    parent_totals = UsageTotals.from_payload(parent_payload)
    combined_totals = UsageTotals(
        session_id=parent_totals.session_id,
        output_includes_reasoning=parent_totals.output_includes_reasoning,
    )
    combined_totals.add(parent_totals)
    combined_totals.add(subagent_totals)
    combined_payload = combined_totals.as_payload(agent)
    combined_payload.update(
        {
            "usage_scope": "combined" if complete else "partial",
            "usage_complete": complete,
            "parent": {
                "session_id": parent_totals.session_id,
                "total_cost_usd": parent_totals.total_cost_usd,
                "usage": parent_totals.as_usage(),
            },
            "subagents": {
                "complete": complete,
                "session_count": len(sessions),
                "total_cost_usd": subagent_totals.total_cost_usd,
                "usage": subagent_totals.as_usage(),
                "sessions": sessions,
            },
            "combined": {
                "complete": complete,
                "total_cost_usd": combined_totals.total_cost_usd,
                "usage": combined_totals.as_usage(),
            },
        }
    )
    if warning is not None:
        combined_payload["usage_warning"] = warning
    return combined_payload


def augment_pi_usage(
    parent_payload: dict[str, object],
    subagent_results: Iterable[PiSubagentResult],
    session_root: Path | None = None,
) -> dict[str, object]:
    """Combine inline Pi child usage with session-file fallbacks."""
    complete = session_root is not None
    warnings: list[str] = []
    pending: list[Path] = []
    result_queue = list(subagent_results)
    inline_by_path: dict[Path, PiSubagentResult] = {}
    inline_without_path: list[PiSubagentResult] = []
    sessions_by_path: dict[Path, UsageTotals] = {}
    seen: set[Path] = set()

    def resolve(candidate: str | Path) -> Path | None:
        nonlocal complete
        try:
            return Path(candidate).expanduser().resolve()
        except OSError as exc:
            complete = False
            warnings.append(summary(str(exc), None))
            return None

    if session_root is None:
        warnings.append("isolated Pi session directory unavailable")
    else:
        try:
            pending.extend(session_root.rglob("session.jsonl"))
        except OSError as exc:
            complete = False
            warnings.append(summary(str(exc), None))

    while result_queue or pending:
        while result_queue:
            child = result_queue.pop()
            resolved = resolve(child.session_file) if child.session_file is not None else None
            if resolved is not None:
                pending.append(resolved)
            if child.totals is not None:
                if resolved is None:
                    inline_without_path.append(child)
                else:
                    inline_by_path.setdefault(resolved, child)
            elif resolved is None:
                complete = False
                label = f" for {child.agent}" if child.agent is not None else ""
                warnings.append(f"Pi subagent result usage unavailable{label}")

        if not pending:
            break
        candidate = pending.pop()
        resolved = resolve(candidate)
        if resolved is None or resolved in seen:
            continue
        seen.add(resolved)
        session_result = _read_pi_session_usage(resolved)
        if session_result is None:
            complete = False
            warnings.append(f"could not read Pi session {resolved.name}")
            continue
        totals, nested_results = session_result
        sessions_by_path[resolved] = totals
        result_queue.extend(nested_results)

    sessions: list[dict[str, object]] = []
    subagent_totals = UsageTotals()
    for child in [*inline_by_path.values(), *inline_without_path]:
        assert child.totals is not None
        subagent_totals.add(child.totals)
        session_payload = child.totals.as_payload("pi")
        session_payload.pop("agent", None)
        session_payload.pop("session_file", None)
        session_payload["session_id"] = child.session_id
        session_payload["source"] = "inline"
        if child.agent is not None:
            session_payload["agent"] = child.agent
        if child.model is not None:
            session_payload["model"] = child.model
        sessions.append(session_payload)

    for path, totals in sessions_by_path.items():
        if path in inline_by_path:
            continue
        subagent_totals.add(totals)
        session_payload = totals.as_payload("pi")
        session_payload.pop("agent", None)
        session_payload.pop("session_file", None)
        sessions.append(session_payload)

    warning = "; ".join(dict.fromkeys(warnings)) or None
    return _combined_usage_payload(
        "pi",
        parent_payload,
        subagent_totals,
        sessions,
        complete=complete,
        warning=warning,
    )


def augment_opencode_usage(
    parent_payload: dict[str, object],
    database_path: Path | None,
) -> dict[str, object]:
    """Aggregate persisted descendants of the streamed OpenCode session."""
    parent_totals = UsageTotals.from_payload(parent_payload)
    subagent_totals = UsageTotals(output_includes_reasoning=True)
    sessions: list[dict[str, object]] = []
    if parent_totals.session_id is None:
        return _combined_usage_payload(
            "opencode",
            parent_payload,
            subagent_totals,
            sessions,
            complete=False,
            warning="OpenCode parent session ID unavailable",
        )
    if database_path is None or not database_path.is_file():
        return _combined_usage_payload(
            "opencode",
            parent_payload,
            subagent_totals,
            sessions,
            complete=False,
            warning="OpenCode session database unavailable",
        )

    by_session: dict[str, UsageTotals] = {}
    try:
        resolved = database_path.expanduser().resolve(strict=True)
        uri = f"{resolved.as_uri()}?mode=ro"
        with contextlib.closing(sqlite3.connect(uri, uri=True)) as database:
            if (
                database.execute(
                    "SELECT 1 FROM session WHERE id = ?",
                    (parent_totals.session_id,),
                ).fetchone()
                is None
            ):
                return _combined_usage_payload(
                    "opencode",
                    parent_payload,
                    subagent_totals,
                    sessions,
                    complete=False,
                    warning="OpenCode parent session not found in session database",
                )
            rows = database.execute(
                """
                WITH RECURSIVE descendants(id) AS (
                    SELECT id FROM session WHERE parent_id = ?
                    UNION
                    SELECT child.id
                    FROM session AS child
                    JOIN descendants AS parent ON child.parent_id = parent.id
                )
                SELECT descendants.id, part.data
                FROM descendants
                LEFT JOIN part
                  ON part.session_id = descendants.id
                 AND json_valid(part.data)
                 AND json_extract(part.data, '$.type') = 'step-finish'
                ORDER BY descendants.id, part.time_created, part.id
                """,
                (parent_totals.session_id,),
            )
            for session_id, raw_part in rows:
                if not isinstance(session_id, str):
                    continue
                totals = by_session.setdefault(
                    session_id,
                    UsageTotals(session_id=session_id, output_includes_reasoning=True),
                )
                if not isinstance(raw_part, str):
                    continue
                try:
                    part = json.loads(raw_part)
                except (TypeError, ValueError):
                    continue
                accumulate_usage(
                    "opencode",
                    {"type": "step_finish", "sessionID": session_id, "part": part},
                    totals,
                )
    except (OSError, sqlite3.Error) as exc:
        warning = f"OpenCode session database: {summary(str(exc), None)}"
        print(f"adapter usage warning: {warning}", file=sys.stderr)
        return _combined_usage_payload(
            "opencode",
            parent_payload,
            subagent_totals,
            sessions,
            complete=False,
            warning=warning,
        )

    for totals in by_session.values():
        subagent_totals.add(totals)
        session_payload = totals.as_payload("opencode")
        session_payload.pop("agent", None)
        session_payload.pop("session_file", None)
        sessions.append(session_payload)
    return _combined_usage_payload(
        "opencode",
        parent_payload,
        subagent_totals,
        sessions,
        complete=True,
    )
__SPECULAR_FILE_END__
cat > 'src/specular/agent_config.py' <<'__SPECULAR_FILE_END__'
"""Strict loading and phase routing for agent configuration files."""

from __future__ import annotations

import hashlib
import json
from collections.abc import Mapping
from dataclasses import dataclass
from pathlib import Path
from types import MappingProxyType
from typing import cast

PHASES = frozenset(
    {
        "analyze",
        "specgen",
        "harness",
        "validate",
        "confirm",
        "repair",
        "classify",
        "review",
    }
)
# Route keys that only --orchestration=single-session reads; phased runs reject them.
SINGLE_SESSION_ONLY_PHASES = frozenset({"main"})
# Phased routes whose work one single-session main session performs.
MAIN_SESSION_PHASES = ("analyze", "specgen", "harness", "validate", "repair")
_TOP_LEVEL_FIELDS = frozenset({"version", "default_profile", "profiles", "phases"})
_PROFILE_FIELDS = frozenset({"agent", "model", "effort", "codex_profile"})


class AgentConfigError(Exception):
    """An agent configuration file is unreadable or invalid."""


@dataclass(frozen=True)
class AgentSelection:
    agent: str
    model: str | None = None
    effort: str | None = None
    # Codex `--profile` name: layers $CODEX_HOME/<name>.config.toml (codex only).
    codex_profile: str | None = None


@dataclass(frozen=True)
class AgentRouting:
    default: AgentSelection
    profiles: Mapping[str, AgentSelection]
    phases: Mapping[str, str]
    source_sha256: str

    def resolve(self, phase: str, fallback: str | None = None) -> AgentSelection:
        """Resolve an explicit phase, then a fallback phase, then the default."""
        profile = self.phases.get(phase)
        if profile is None and fallback is not None:
            profile = self.phases.get(fallback)
        if profile is None:
            return self.default
        return self.profiles[profile]

    def _main_session(self) -> tuple[AgentSelection, list[str]]:
        explicit = self.phases.get("main")
        if explicit is not None:
            main = self.profiles[explicit]
            routes = [phase for phase in MAIN_SESSION_PHASES if phase in self.phases]
        else:
            main = self.resolve("analyze")
            # An unlisted repair route follows validate, exactly as in phased runs.
            routes = [phase for phase in MAIN_SESSION_PHASES if phase != "repair" or phase in self.phases]
        differing = [
            phase for phase in routes if self.resolve(phase, fallback="validate" if phase == "repair" else None) != main
        ]
        return main, differing

    def main_selection(self) -> AgentSelection:
        """Selection for the single-session main session (analysis through repair)."""
        main, differing = self._main_session()
        if differing:
            raise AgentConfigError(
                f"agent config routes {', '.join(differing)} to a different profile than the main session; "
                "one single-session main session uses a single profile"
            )
        return main

    def main_session_differences(self) -> list[str]:
        """Phased routes that one single-session main session cannot honor."""
        return self._main_session()[1]


def _as_object(value: object, location: str) -> dict[str, object]:
    if not isinstance(value, dict):
        raise AgentConfigError(f"{location} must be a JSON object")
    return cast(dict[str, object], value)


def _reject_unknown_fields(
    value: Mapping[str, object],
    allowed: frozenset[str],
    location: str,
) -> None:
    unknown = sorted(value.keys() - allowed)
    if unknown:
        raise AgentConfigError(f"{location} contains unknown field '{unknown[0]}'")


def codex_profile_name_error(name: str) -> str | None:
    """Why ``name`` cannot select ``$CODEX_HOME/<name>.config.toml``, or None."""
    if not name:
        return "must be a non-empty string"
    if "/" in name or "\x00" in name or name in {".", ".."}:
        return "must be a profile name, not a path"
    return None


def _optional_string(profile: Mapping[str, object], field: str, profile_name: str) -> str | None:
    if field not in profile:
        return None
    value = profile[field]
    if not isinstance(value, str):
        raise AgentConfigError(f"profile '{profile_name}' field '{field}' must be a string")
    return value


def load_agent_routing(path: Path) -> AgentRouting:
    """Read and strictly validate an agent routing JSON file."""
    try:
        source = path.read_bytes()
    except OSError as exc:
        raise AgentConfigError(f"cannot read agent config {path}: {exc}") from exc
    try:
        text = source.decode("utf-8")
    except UnicodeDecodeError as exc:
        raise AgentConfigError(f"cannot read agent config {path}: {exc}") from exc
    try:
        loaded: object = json.loads(text)
    except json.JSONDecodeError as exc:
        raise AgentConfigError(
            f"invalid JSON in agent config {path} at line {exc.lineno}, column {exc.colno}: {exc.msg}"
        ) from exc

    document = _as_object(loaded, "agent config")
    _reject_unknown_fields(document, _TOP_LEVEL_FIELDS, "agent config")

    version = document.get("version")
    if not isinstance(version, int) or isinstance(version, bool) or version != 1:
        raise AgentConfigError("agent config field 'version' must be the integer 1")

    default_profile = document.get("default_profile")
    if not isinstance(default_profile, str):
        raise AgentConfigError("agent config field 'default_profile' must be a string")

    raw_profiles = _as_object(document.get("profiles"), "agent config field 'profiles'")
    profiles: dict[str, AgentSelection] = {}
    for name, raw_profile in raw_profiles.items():
        profile = _as_object(raw_profile, f"profile '{name}'")
        _reject_unknown_fields(profile, _PROFILE_FIELDS, f"profile '{name}'")
        agent = profile.get("agent")
        if not isinstance(agent, str) or not agent:
            raise AgentConfigError(f"profile '{name}' field 'agent' must be a non-empty string")
        codex_profile = _optional_string(profile, "codex_profile", name)
        if codex_profile is not None:
            if agent != "codex":
                raise AgentConfigError(f"profile '{name}' field 'codex_profile' requires agent 'codex'")
            codex_profile_error = codex_profile_name_error(codex_profile)
            if codex_profile_error is not None:
                raise AgentConfigError(f"profile '{name}' field 'codex_profile' {codex_profile_error}")
        profiles[name] = AgentSelection(
            agent=agent,
            model=_optional_string(profile, "model", name),
            effort=_optional_string(profile, "effort", name),
            codex_profile=codex_profile,
        )

    if default_profile not in profiles:
        raise AgentConfigError(f"default profile '{default_profile}' does not exist")

    raw_phases_value = document.get("phases", {})
    raw_phases = _as_object(raw_phases_value, "agent config field 'phases'")
    phases: dict[str, str] = {}
    for phase, raw_profile_name in raw_phases.items():
        if phase not in PHASES and phase not in SINGLE_SESSION_ONLY_PHASES:
            raise AgentConfigError(f"agent config contains unknown phase '{phase}'")
        if not isinstance(raw_profile_name, str):
            raise AgentConfigError(f"phase '{phase}' must reference a profile by name")
        if raw_profile_name not in profiles:
            raise AgentConfigError(f"phase '{phase}' references unknown profile '{raw_profile_name}'")
        phases[phase] = raw_profile_name

    return AgentRouting(
        default=profiles[default_profile],
        profiles=MappingProxyType(profiles),
        phases=MappingProxyType(phases),
        source_sha256=hashlib.sha256(source).hexdigest(),
    )
__SPECULAR_FILE_END__
cat > 'src/specular/brief.py' <<'__SPECULAR_FILE_END__'
"""The Modeling Brief handoff: ``modeling-brief.md`` and its companion documents.

Code analysis may split a large brief into companion documents named
``modeling-brief-<topic>.md`` beside the brief. Later readers take the whole set.
"""

from __future__ import annotations

from pathlib import Path

BRIEF = "modeling-brief.md"
COMPANIONS = "modeling-brief-*.md"
LEDGER = "defect-ledger.json"


def companions(work: Path) -> list[Path]:
    """The brief's companion documents in name order."""
    return [path for path in sorted(work.glob(COMPANIONS)) if path.is_file()]


def documents(work: Path) -> list[Path]:
    """The brief, when present, followed by its companion documents."""
    brief = work / BRIEF
    return [brief, *companions(work)] if brief.is_file() else companions(work)


def ledger(work: Path) -> Path:
    """The brief's defect ledger in JSON (one entry per suspected defect)."""
    return work / LEDGER


def listing(work: Path) -> str:
    """Backquoted paths of the brief and its companions; the brief path alone when none exists."""
    return ", ".join(f"`{path}`" for path in documents(work) or [work / BRIEF])
__SPECULAR_FILE_END__
cat > 'src/specular/ci_identity.py' <<'__SPECULAR_FILE_END__'
"""Content identities used to reuse a completed CI result, not semantic grading."""

from __future__ import annotations

import hashlib
import json
import os
from functools import lru_cache
from pathlib import Path
from typing import TYPE_CHECKING

if TYPE_CHECKING:
    from specular.ci_workflow import CIPipeline

SPECULAR_ROOT = Path(__file__).resolve().parents[2]


@lru_cache(maxsize=1)
def method_digest() -> str:
    digest = hashlib.sha256()
    for folder in ("src/specular", "skills", "scripts/launch"):
        for path in sorted((SPECULAR_ROOT / folder).rglob("*")):
            if path.is_file() and "__pycache__" not in path.parts and path.suffix in {".py", ".md", ".sh", ".yaml"}:
                digest.update(path.relative_to(SPECULAR_ROOT).as_posix().encode())
                digest.update(b"\0")
                digest.update(path.read_bytes())
                digest.update(b"\0")
    return digest.hexdigest()


def check_key(pipeline: CIPipeline, guidance: str) -> str | None:
    selection = pipeline._agent_selection()
    model, effort = pipeline._resolved_run_tuning(selection)
    # Unspecified native model defaults can change outside Specular's control,
    # and so can a Codex profile file's provider/model.
    if not model or selection.codex_profile is not None:
        return None
    document = {
        "method": method_digest(),
        "agent": selection.agent,
        "model": model,
        "effort": effort,
        "profile": pipeline.claude_alias,
        "max_turns": pipeline.max_turns,
        "guidance": guidance,
        "memory": pipeline.tlc_memory_limit or os.environ.get("SPECULAR_TLC_MEMORY_LIMIT") or "auto",
        "workers": pipeline.tlc_worker_limit or os.environ.get("SPECULAR_TLC_WORKER_LIMIT"),
        "environment": os.environ.get("SPECULAR_CI_ENVIRONMENT", ""),
    }
    return hashlib.sha256(json.dumps(document, sort_keys=True).encode()).hexdigest()
__SPECULAR_FILE_END__
cat > 'src/specular/ci_inheritance.py' <<'__SPECULAR_FILE_END__'
"""Reuse completed PR results when the merged source and check inputs match."""

from __future__ import annotations

import hashlib
import json
import secrets
from pathlib import Path
from typing import Any

from specular import ci_init
from specular.ci_store import CIError, CIStore, git, read_json, write_json


def result_key(base: str, tree: str, configuration: str) -> str:
    return hashlib.sha256(json.dumps([base, tree, configuration]).encode()).hexdigest()


def matches_source(store: CIStore, checked: dict[str, Any], tree: str, configuration: str) -> bool:
    """Match the frozen, pre-instrumentation source, not just its original HEAD."""
    return (
        checked.get("verdict") in ("PASS", "WARNING", "FAIL")
        and checked.get("source_tree") == tree
        and checked.get("check_key") == configuration
        and checked.get("dirty") is False
        and git(store.path(checked["source"]), "rev-parse", f"{checked['snapshot_commit']}^{{tree}}") == tree
    )


def register_candidate(store: CIStore, token: str) -> None:
    candidate = store.snapshot(token)
    configuration = candidate.get("check_key")
    if not configuration or candidate.get("dirty") is not False:
        return
    directory = ci_init._directory(store.root, ".github-ci/candidates")
    key = result_key(candidate["previous"], candidate["source_tree"], configuration)
    write_json(directory / f"{key}.json", {"snapshot": token})


def candidate_for(store: CIStore, current: dict[str, Any], tree: str, configuration: str) -> dict[str, Any] | None:
    key = result_key(current["token"], tree, configuration)
    path = store.path(f".github-ci/candidates/{key}.json")
    if not path.exists():
        return None
    candidate = store.snapshot(read_json(path)["snapshot"])
    if (candidate.get("previous"), candidate.get("source_tree"), candidate.get("check_key")) != (
        current["token"],
        tree,
        configuration,
    ):
        raise CIError("candidate index does not match its immutable check inputs")
    if not matches_source(store, candidate, tree, configuration):
        return None
    return candidate


def inherit(store: CIStore, source: Path, commit: str, configuration: str | None) -> dict[str, Any] | None:
    """Caller holds the ordinary CI store lease; no Agent or TLC is launched."""
    if configuration is None:
        return None
    current = store.current()
    tree = git(source, "rev-parse", f"{commit}^{{tree}}")
    from_current = matches_source(store, current, tree, configuration)
    if from_current:
        candidate = current
    else:
        found = candidate_for(store, current, tree, configuration)
        if found is None:
            return None
        candidate = found
    git(source, "merge-base", "--is-ancestor", current["source_commit"], commit)
    if from_current and current["source_commit"] == commit:
        return {**current, "reuse_kind": "current"}
    destination = ci_init._directory(store.root, f"inheritances/{secrets.token_hex(16)}")
    inputs = {
        **candidate,
        "previous": current["token"],
        "artifact": str(source),
        "source_commit": commit,
        "checked_source_commit": candidate.get("checked_source_commit", candidate["source_commit"]),
        "evidence_run_id": candidate.get("evidence_run_id", candidate["run_id"]),
    }
    store.publish(destination, Path(candidate["model_path"]), inputs)
    return {**store.current(), "reuse_kind": "current" if from_current else "candidate"}
__SPECULAR_FILE_END__
cat > 'src/specular/ci_init.py' <<'__SPECULAR_FILE_END__'
"""Guidance composition and run-scoped baseline registration for CI initialization."""

from __future__ import annotations

import contextlib
import hashlib
import json
import os
import shutil
import stat
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

from specular.prompts import render

BASELINE_FILENAME = "ci-baseline.json"
INPUTS_DIR = "ci-init/inputs"
SNAPSHOTS_DIR = "ci-init/baselines"
ASSET_DIRS = ("spec", "harness", "traces")
# Generated execution state and source/build trees are not baseline inputs.
_SCRATCH_DIRS = frozenset({".git", ".cache", "__pycache__", "states", "target", "node_modules"})


class CIInitError(RuntimeError):
    """CI initialization metadata cannot safely be recorded."""


def _directory(root: Path, relative: str) -> Path:
    current = root
    for part in ("", *Path(relative).parts):
        current = current / part
        with contextlib.suppress(FileExistsError):
            current.mkdir()
        if not stat.S_ISDIR(current.lstat().st_mode):
            raise CIInitError(f"not a real CI initialization directory: {current}")
    return current


def _write_once(path: Path, content: bytes) -> None:
    try:
        with path.open("xb") as stream:
            stream.write(content)
    except FileExistsError:
        if not stat.S_ISREG(path.lstat().st_mode) or path.read_bytes() != content:
            raise CIInitError(f"CI initialization input changed: {path}") from None


def _json_bytes(value: object) -> bytes:
    return (json.dumps(value, indent=2, ensure_ascii=False) + "\n").encode("utf-8")


def prepare_output_directory(run_dir: Path, target: str) -> Path:
    """Keep guidance publication inside the real target output directory."""
    return _directory(run_dir, f"{target}/.specular-output")


def stage_inputs(run_dir: Path, user_text: str) -> tuple[str, Path]:
    """Save original and effective guidance without reinterpreting user text."""
    custom = render("ci-initialization")
    effective = custom + ("\n## User-Provided Guidance\n\n" + user_text if user_text else "")
    digest = hashlib.sha256(effective.encode("utf-8")).hexdigest()
    destination = _directory(run_dir, f"{INPUTS_DIR}/{digest}")
    for name, text in (
        ("user-guidance.md", user_text),
        ("ci-guidance.md", custom),
        ("effective-guidance.md", effective),
    ):
        _write_once(destination / name, text.encode("utf-8"))
    return effective, destination


def fallback_guidance(run_dir: Path, candidate: Path) -> str:
    """Freeze a legacy .prompt-extra input before publishing composed guidance."""
    directory = _directory(run_dir, "ci-init")
    original = directory / "user-guidance.md"
    if original.exists() or original.is_symlink():
        if not stat.S_ISREG(original.lstat().st_mode):
            raise CIInitError(f"unsafe saved user guidance: {original}")
        return original.read_text(encoding="utf-8")
    text = candidate.read_text(errors="replace") if candidate.is_file() else ""
    _write_once(original, text.encode("utf-8"))
    return text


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
        return stat.S_ISREG(mode)
    except OSError:
        return False


def _copy_assets(work_dir: Path, destination: Path) -> tuple[dict[str, str], list[str]]:
    """Copy verification inputs without following source/cache/secret symlinks."""
    files: dict[str, str] = {}
    omitted: list[str] = []

    def copy(path: Path) -> None:
        relative = path.relative_to(work_dir)
        mode = path.lstat().st_mode
        if stat.S_ISDIR(mode):
            if path.name in _SCRATCH_DIRS:
                omitted.append(relative.as_posix())
                return
            for child in sorted(path.iterdir()):
                copy(child)
        elif stat.S_ISREG(mode):
            target = destination / relative
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(path, target)
            digest = hashlib.sha256()
            with target.open("rb") as stream:
                for block in iter(lambda: stream.read(1024 * 1024), b""):
                    digest.update(block)
            files[relative.as_posix()] = digest.hexdigest()
        else:
            omitted.append(relative.as_posix())

    for path in sorted(work_dir.iterdir()):
        if path.name in ASSET_DIRS or path.suffix == ".md" or path.name == "ci-verdict.json":
            copy(path)
    return files, omitted


def register_baseline(
    run_dir: Path,
    work_dir: Path,
    *,
    target: str,
    invocation: str,
    inputs_dir: Path,
    source: dict[str, Any],
    pipeline_exit_code: int,
) -> Path | None:
    """Register the first available reference, retaining later resume snapshots.

    A failed/incomplete validation does not prevent registration. Absence of a
    readable, nonempty reference does. Existing registration is never replaced.
    """
    try:
        relative_work = work_dir.relative_to(run_dir)
    except ValueError as exc:
        raise CIInitError("CI baseline outputs must be inside the run") from exc
    if ".." in relative_work.parts:
        raise CIInitError("CI baseline outputs must be inside the run")
    if not _regular_file(run_dir, (relative_work / "spec/base.tla").as_posix()):
        return None
    if (work_dir / "spec/base.tla").stat().st_size == 0:
        return None
    if not invocation or not invocation.isalnum():
        raise CIInitError("invalid CI initialization invocation identity")
    parent = _directory(run_dir, SNAPSHOTS_DIR)
    destination = parent / invocation
    destination.mkdir()  # a resume gets its own identity; never overwrite a snapshot
    assets = destination / ".specular-output"
    assets.mkdir()
    files, omitted = _copy_assets(work_dir, assets)
    required = (
        "modeling-brief.md",
        "spec/MC.tla",
        "spec/MC.cfg",
        "spec/Trace.tla",
        "spec/Trace.cfg",
        "spec/instrumentation-spec.md",
        "harness/run.sh",
    )
    record = {
        "version": 1,
        "kind": "ci-initialization",
        "target": target,
        "run_id": run_dir.name,
        "run_root": str(run_dir.absolute()),
        "created_at": datetime.now(timezone.utc).isoformat(),
        "source": source,
        "pipeline_exit_code": pipeline_exit_code,
        "validation_status": "UNVERIFIED",
        "validation_note": "See the retained validation reports for results.",
        "assets": str(assets.relative_to(run_dir)),
        "guidance": str(inputs_dir.relative_to(run_dir)),
        "run_output": str(work_dir.relative_to(run_dir)),
        "files_sha256": files,
        "missing_artifacts": [name for name in required if name not in files],
        "omitted_paths": omitted,
    }
    payload = _json_bytes(record)
    manifest = destination / BASELINE_FILENAME
    _write_once(manifest, payload)
    # link publishes a complete file atomically, without replacing an earlier
    # registered baseline (including when a later resume has better coverage).
    registered = run_dir / BASELINE_FILENAME
    try:
        os.link(manifest, registered)
    except FileExistsError:
        if not _regular_file(run_dir, BASELINE_FILENAME):
            raise CIInitError(f"unsafe existing baseline registration: {registered}") from None
        try:
            existing = json.loads(registered.read_text(encoding="utf-8"))
            if (
                not isinstance(existing, dict)
                or existing.get("version") != 1
                or existing.get("kind") != "ci-initialization"
                or existing.get("target") != target
                or existing.get("run_id") != run_dir.name
            ):
                raise ValueError("registration does not match this run")
        except (ValueError, UnicodeError) as exc:
            raise CIInitError(f"invalid existing baseline registration: {registered}") from exc
        return manifest
    return registered
__SPECULAR_FILE_END__
cat > 'src/specular/ci_phase.py' <<'__SPECULAR_FILE_END__'
"""One native Agent conversation for the entire incremental skill."""

from __future__ import annotations

import shlex
from pathlib import Path

from specular import ci_init, ci_result, ci_verdict, stop_gate
from specular.ci_store import CIError, read_json
from specular.context_control import CONFIRMATION_REQUEST
from specular.phaselib import AgentFiles, Phase, Workspace, _last_message_path
from specular.prompts import render
from specular.skill_refs import prompt_skill_ids


class IncrementalPhase(Phase):
    key = "incremental"
    title = "Specular — Incremental CI"

    @staticmethod
    def _rate_limit_retries() -> int:
        return 0

    def check(self, ws: Workspace, names: list[str]) -> bool:
        return ws.run_dir is not None and (ws.run_dir / "ci-input.json").is_file()

    def agent_files(self, ws: Workspace, name: str) -> AgentFiles:
        work = ws.work_dir(name)
        return {
            "log": work / "incremental.log",
            "pid": work / "incremental.pid",
            "prompt": work / ".incremental-prompt.md",
            "mkdirs": [work],
        }

    def build_prompt(self, ws: Workspace, target: str) -> str:
        assert ws.run_dir is not None
        inputs = read_json(ws.run_dir / "ci-input.json")
        if ci_result.enabled(inputs):
            final_reporting = (
                f"Write only `{ws.work_dir(target) / ci_result.FILENAME}` using the final-result reference in the skill. "
                f"Use run ID `{ws.run_dir.name}`. Run `specular ci-result --work={shlex.quote(str(ws.work_dir(target)))}` "
                "before finishing; fix reported errors in that file. This generates the reports, verdict, and persistent "
                "records. Do not maintain those generated outputs separately. Missing reuse metadata only disables "
                "automatic reuse; missing core confirmation evidence prevents completion."
            )
        else:
            final_reporting = (
                f"This retained run uses the legacy output contract: write `{ws.work_dir(target) / 'ci-report.md'}` "
                f"and `ci-verdict.json` with version 1, run_id `{ws.run_dir.name}`, and findings containing "
                "id, status, and evidence. Include all prior unresolved findings. Update persistent findings through "
                "the existing record/reuse commands. Do not switch this run to final-result.json."
            )
        prompt = render(
            "incremental",
            skill=prompt_skill_ids("incremental-modeling"),
            target=target,
            old_source=inputs["old_source"],
            new_source=str(ws.find_repo_dir(target)),
            source_diff=str(ws.run_dir / "source.diff"),
            old_model=inputs["old_model"],
            work_dir=str(ws.work_dir(target)),
            run_id=ws.run_dir.name,
            final_reporting=final_reporting,
        )
        return self._with_extra(ws, target, prompt + self._confirmation_context(ws, target))

    @staticmethod
    def _confirmation_context(ws: Workspace, target: str) -> str:
        request = ws.work_dir(target) / CONFIRMATION_REQUEST
        if request.is_file() and read_json(request).get("status") == "completed":
            return (
                "\nThe requested confirmation batch has completed. Continue this same conversation. "
                "Read spec/confirmation-report.md and the referenced per-finding evidence. "
                "Handle any repair requests, revalidate affected behavior, then request another confirmation "
                "batch only if needed. Use the completed results in the final result; do not repeat confirmation.\n"
            )
        return ""

    def _manual_prompt_extra(self, ws: Workspace, name: str) -> str:
        return super()._manual_prompt_extra(ws, name) + self._confirmation_context(ws, name)

    def finalize_outputs(
        self, ws: Workspace, names: list[str], *, adapter: Path, dry_run: bool
    ) -> list[tuple[str, int]]:
        if dry_run:
            return []
        assert ws.run_dir is not None
        failures: list[tuple[str, int]] = []
        for name in names:
            work = ws.work_dir(name)
            log = self.agent_files(ws, name)["log"]
            response = _last_message_path(log) if adapter.stem == "codex" else log
            try:
                if not ci_init._regular_file(work, response.name):
                    raise CIError("missing current Agent final response")
                expected = f"SPECULAR_INCREMENTAL_COMPLETE {ws.run_dir.name}"
                if response.read_text(errors="replace").strip().splitlines()[-1:] != [expected]:
                    raise CIError("Agent did not report completion of the incremental workflow")
                if any(
                    (work / "spec" / filename).exists()
                    for filename in (
                        ".repair-phase3-snapshot.json",
                        ".repair-phase3-commit.json",
                    )
                ):
                    raise CIError("confirmation repair is unfinished; request confirmation after revalidation")
                inputs = read_json(ws.run_dir / "ci-input.json")
                if ci_result.enabled(inputs):
                    ci_result.generate(work, ws.run_dir / "ci-source", ws.run_dir.name, Path(inputs["old_model"]))
                for required in ("ci-report.md", "spec/base.tla", "harness/run.sh"):
                    if not ci_init._regular_file(work, required) or not (work / required).read_bytes().strip():
                        raise CIError(f"missing required result: {required}")
                if stop_gate._accept_main(self.key, str(work)) != 0:
                    raise CIError("incremental run left blocked or unfinished work")
                ci_verdict.finalize(work, ws.run_dir / "ci-source", ws.run_dir.name, previous=Path(inputs["old_model"]))
            except (OSError, ValueError, CIError) as exc:
                print(f"ERROR: {exc}; current model will not be updated")
                failures.append((name, 1))
        return failures

    def summarize(self, ws: Workspace, names: list[str]) -> None:
        for name in names:
            print(f"Incremental report: {ws.work_dir(name) / 'ci-report.md'}")
__SPECULAR_FILE_END__
cat > 'src/specular/ci_result.py' <<'__SPECULAR_FILE_END__'
"""Render incremental CI deliverables from one final result, using the existing issue store."""

from __future__ import annotations

import argparse
import re
import sys
import tempfile
from pathlib import Path
from typing import Any

from specular import ci_init, ci_verdict
from specular import persistent_findings as issues
from specular.ci_store import CIError, read_json, write_json

FILENAME = "spec/final-result.json"
VERSION_KEY = "final_result_version"
REPORTS = ("ci-report.md", "confirmed-bugs.md", "bug-severity.md", ".summary-findings.md")
SEVERITIES = ("Critical", "High", "Medium", "Low")


def enabled(inputs: dict[str, Any]) -> bool:
    if VERSION_KEY not in inputs:
        return False  # Runs created before this format keep their original contract.
    version = inputs[VERSION_KEY]
    if type(version) is not int or version != 1:
        raise CIError("unsupported incremental final-result version")
    return True


def _text(value: Any, field: str) -> str:
    if not isinstance(value, str) or not value.strip():
        raise CIError(f"final result requires nonempty {field}")
    return " ".join(value.split())


def _evidence(work: Path, value: Any) -> list[str]:
    if not isinstance(value, list) or not value:
        raise CIError("each current finding requires evidence paths")
    result = []
    for item in value:
        if not isinstance(item, str):
            raise CIError("evidence paths must be strings")
        path = Path(item)
        if (
            path.is_absolute()
            or not path.parts
            or ".." in path.parts
            or not (path.parts[0] in ci_init.ASSET_DIRS or (len(path.parts) == 1 and path.suffix == ".md"))
            or path.as_posix() in (*REPORTS, FILENAME, ci_verdict.FILENAME)
            or path.as_posix().startswith((issues.DIRECTORY + "/", issues.RECEIPTS + "/"))
            or not ci_init._regular_file(work, item)
            or not (work / item).read_bytes().strip()
        ):
            raise CIError(f"invalid current confirmation evidence: {item}")
        result.append(path.as_posix())
    return list(dict.fromkeys(result))


def _proposal(work: Path, source: Path, run_id: str, finding: dict[str, Any]) -> dict[str, Any]:
    proposal = {
        key: finding[key] for key in ("id", "title", "status", "source", "cause", "trigger", "consequence", "evidence")
    }
    metadata = finding.get("persistence", {})
    proposal.update(reusable=False, sites=[], actions=[], invariants=[], premises=[], dependencies=[])
    # Missing or invalid reuse metadata costs a future recheck, not this run's result.
    try:
        if not isinstance(metadata, dict):
            raise ValueError("persistence must be an object")
        for key in ("sites", "actions", "invariants", "premises"):
            proposal[key] = issues._strings(metadata.get(key, []), key)
        deps = metadata.get("dependencies", [])
        if not isinstance(deps, list) or any(not isinstance(dep, dict) for dep in deps):
            raise ValueError("dependencies must be selectors")
        for dep in deps:
            issues._dependency_bytes(dep, source, work)
        proposal["dependencies"] = deps
        proposal["reusable"] = bool(
            proposal["premises"]
            and any(dep.get("root") == "source" for dep in deps)
            and (not (proposal["actions"] or proposal["invariants"]) or any(dep.get("root") == "work" for dep in deps))
        )
    except (ValueError, TypeError, OSError):
        proposal.update(reusable=False, sites=[], actions=[], invariants=[], premises=[], dependencies=[])
    if (work / issues._record_path(finding["id"])).exists():
        prior = issues.load(work, finding["id"])
        if prior["origin_run"] != run_id:
            proposal["revises"] = issues.record_digest(work, finding["id"])
    return proposal


def _read(work: Path, source: Path, run_id: str, previous: Path | None) -> dict[str, Any]:
    if not ci_init._regular_file(work, FILENAME):
        raise CIError(f"missing current {FILENAME}")
    document = read_json(work / FILENAME)
    if type(document.get("version")) is not int or document["version"] != 1 or document.get("run_id") != run_id:
        raise CIError("final result must identify version 1 and the current run")
    document["summary"] = _text(document.get("summary"), "summary")
    limits = document.get("validation_limits", [])
    if not isinstance(limits, list):
        raise CIError("validation_limits must be a list")
    document["validation_limits"] = [_text(value, "validation limit") for value in limits]
    findings = document.get("findings")
    if not isinstance(findings, list):
        raise CIError("final result requires a findings list (empty when there are no findings)")
    seen: set[str] = set()
    for finding in findings:
        if not isinstance(finding, dict):
            raise CIError("each finding must be an object")
        fid = finding.get("id")
        if (
            not isinstance(fid, str)
            or re.fullmatch(r"[A-Za-z0-9._-]+", fid) is None
            or fid in {".", ".."}
            or fid in seen
        ):
            raise CIError("finding IDs must be unique and nonempty")
        seen.add(fid)
        if "reuse" in finding:
            reason = _text(finding["reuse"], f"{fid} reuse reason")
            prior = issues.load(work, fid)
            issues._validate_origin(work, prior, run_id, previous)
            invalid = issues.check(work, source, fid)
            if invalid:
                raise CIError(f"{fid}: reanalysis required: {'; '.join(invalid)}")
            # A reuse decision inherits the original conclusion; it is not a fresh confirmation.
            if "status" in finding and finding["status"] != prior["status"]:
                raise CIError(f"{fid}: reuse cannot change the historical status")
            for key in ("title", "status", "source", "cause", "trigger", "consequence"):
                finding[key] = prior[key]
            finding["reuse"] = reason
        else:
            status = finding.get("status")
            if not isinstance(status, str) or status not in ci_verdict.TERMINAL_STATUSES:
                raise CIError(f"{fid}: unresolved or invalid final status: {status}")
            if finding.get("source") not in ("model-checking", "code-review"):
                raise CIError(f"{fid}: source must be model-checking or code-review")
            for key in ("title", "cause", "trigger", "consequence"):
                finding[key] = _text(finding.get(key), f"{fid} {key}")
            if len(finding["title"]) > 160:
                raise CIError(f"{fid}: title must be at most 160 characters")
            finding["evidence"] = _evidence(work, finding.get("evidence"))
        severity = finding.get("severity")
        if severity is not None and severity not in SEVERITIES:
            raise CIError(f"{fid}: invalid severity")
        if finding["status"] not in issues.LIVE:
            finding["severity"] = None

    required = set(issues.index(work))
    if previous is not None:
        required.update(fid for fid, status in ci_verdict.prior_findings(previous).items() if status in issues.LIVE)
    missing = required - seen
    if missing:
        raise CIError(f"prior findings need current confirmation: {', '.join(sorted(missing))}")
    for finding in findings:
        if finding["id"] in required and finding["status"] in {"DROPPED", "NEEDS MORE INFO", "DEFERRED"}:
            raise CIError(
                f"{finding['id']}: prior unresolved defect requires confirmation, reuse, or a supported repair"
            )
    return document


def _reports(document: dict[str, Any]) -> dict[str, str]:
    findings = document["findings"]
    live = [f for f in findings if f["status"] in issues.LIVE]
    counts = {status: sum(f["status"] == status for f in findings) for status in ci_verdict.TERMINAL_STATUSES}
    totals = f"Reproduced bugs: {counts['REPRODUCED']}; other unresolved findings: {len(live) - counts['REPRODUCED']}; other dispositions: {len(findings) - len(live)}."
    limits = document["validation_limits"] or ["No additional validation limits were recorded."]
    confirmed = [
        "# Confirmation Report",
        "",
        totals,
        "",
        "| Entry | Finding | Status | Counts as final bug? |",
        "|---|---|---|---|",
    ]
    for number, finding in enumerate(findings, 1):
        confirmed.append(
            f"| {number} | {finding['id']} | {finding['status']} | {'yes' if finding['status'] == 'REPRODUCED' else 'no'} |"
        )
    confirmed.append("")
    severity = ["# Severity Classification", "", "## Summary", "", f"- Total entries: {len(findings)}"]
    severity.extend(f"- {level}: {sum(f.get('severity') == level for f in findings)}" for level in SEVERITIES)
    severity.extend(
        [
            f"- Unassessed unresolved findings: {sum(not f.get('severity') for f in live)}",
            "",
            "## Per-entry classification",
            "",
            "| Entry | Finding | Status | Severity | Reasoning |",
            "|---|---|---|---|---|",
        ]
    )
    fragment = [totals, "", "## Findings", ""]
    for number, finding in enumerate(findings, 1):
        fid, status = finding["id"], finding["status"]
        kind = "Still unresolved; historical conclusion reused" if "reuse" in finding else "Current confirmation"
        links = ", ".join(f"[evidence {i}](<{path}>)" for i, path in enumerate(finding["evidence"], 1))
        confirmed.extend(
            [
                f"## Entry {number}: {finding['title']}",
                "",
                f"- **Finding ID**: {fid}",
                f"- **Status**: {status}",
                f"- **Source**: {'MC' if finding['source'] == 'model-checking' else 'Code Review'}",
                f"- **Confirmation**: {kind}.",
                f"- **Description**: {finding['cause']}",
                f"- **Trigger scenario**: {finding['trigger']}",
                f"- **Impact**: {finding['consequence']}",
                f"- **Evidence**: {links}",
            ]
        )
        if finding.get("not_reusable"):
            confirmed.append("- **Persistence**: Not automatically reusable; reuse metadata is incomplete or invalid.")
        confirmed.append("")
        impact = finding["consequence"].replace("|", "\\|")
        severity.append(f"| {number} | {fid} | {status} | {finding.get('severity') or '—'} | {impact} |")
        if status in issues.LIVE:
            fragment.append(f"- **{fid} — {finding['title']}** — Status: `{status}`. Impact: {finding['consequence']}.")
    fragment.extend(
        [
            f"- Other dispositions: {len(findings) - len(live)}.",
            "",
            "## Validation limits",
            "",
            *(f"- {limit}" for limit in limits),
        ]
    )
    confirmed.extend(["## Validation limits", "", *(f"- {limit}" for limit in limits)])
    report = [
        "# Incremental CI report",
        "",
        document["summary"],
        "",
        f"CI verdict: **{ci_verdict.conclusion(findings)}**. {totals}",
        "",
        "[Findings and evidence](confirmed-bugs.md) · [Severity](bug-severity.md)",
        "",
        "## Validation limits",
        "",
        *(f"- {limit}" for limit in limits),
    ]
    return dict(
        zip(REPORTS, ("\n".join(lines) + "\n" for lines in (report, confirmed, severity, fragment)), strict=True)
    )


def generate(work: Path, source: Path, run_id: str, previous: Path | None) -> str:
    """Generate and validate the same outputs used by publication; never advance the CI baseline."""
    document = _read(work, source, run_id, previous)
    verdict_findings = []
    for finding in document["findings"]:
        fid = finding["id"]
        if "reuse" in finding:
            receipt = issues.reuse_issue(work, source, run_id, fid, finding["reuse"])
            verdict_findings.append(receipt)
            finding["evidence"] = [receipt["evidence"]]
        else:
            # A changed final decision supersedes an earlier preview's reuse receipt.
            for suffix in (".json", ".md"):
                path = f"{issues.RECEIPTS}/{fid}{suffix}"
                if ci_init._regular_file(work, path):
                    (work / path).unlink()
            if finding["status"] in issues.LIVE:
                proposal = _proposal(work, source, run_id, finding)
                directory = ci_init._directory(work, "spec/issue-input")
                write_json(directory / f"{fid}.json", proposal)
                issues.record_issue(work, source, run_id, proposal)
                finding["not_reusable"] = not proposal["reusable"]
            verdict_findings.append(
                {
                    "id": fid,
                    "status": finding["status"],
                    "evidence": finding["evidence"][0],
                    "source": finding["source"],
                }
            )
    for filename, content in _reports(document).items():
        # Replace the directory entry rather than following an output symlink.
        with tempfile.NamedTemporaryFile(mode="w", dir=work, prefix=".ci-result-", delete=False) as stream:
            temporary = Path(stream.name)
            stream.write(content)
        try:
            temporary.replace(work / filename)
        finally:
            temporary.unlink(missing_ok=True)
    write_json(work / ci_verdict.FILENAME, {"version": 1, "run_id": run_id, "findings": verdict_findings})
    return ci_verdict.finalize(work, source, run_id, previous=previous)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        prog="specular ci-result", description="Generate incremental CI reports from spec/final-result.json."
    )
    parser.add_argument("--work", required=True, type=Path, help="the incremental run's .specular-output directory")
    args = parser.parse_args(argv)
    try:
        work = args.work.absolute()
        source, run_id, previous = issues.context(work)
        inputs = read_json(source.parent / "ci-input.json")
        if not enabled(inputs) or "old_model" not in inputs:
            raise CIError("this command is only for incremental runs using the final-result format")
        verdict = generate(work, source, run_id, previous)
        print(f"Generated and validated CI results: {verdict}. The current baseline has not been advanced.")
        return 0  # A valid bug result is not a generation error.
    except (OSError, ValueError, KeyError, CIError) as exc:
        print(f"Cannot generate CI results: {exc}. Correct {FILENAME} and rerun, or resume the run.", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
__SPECULAR_FILE_END__
cat > 'src/specular/ci_store.py' <<'__SPECULAR_FILE_END__'
"""Persistent project state and immutable inputs for incremental CI runs."""

from __future__ import annotations

import difflib
import fcntl
import hashlib
import json
import os
import secrets
import stat
import subprocess
from pathlib import Path
from typing import Any

from specular import ci_init
from specular.adapters.utils.run_lock import CI_LOCK_FD_ENV
from specular.snapshotlib import SourceSnapshot, clean_git_environment


class CIError(RuntimeError):
    """A CI run cannot safely prepare or publish its inputs."""


def read_json(path: Path) -> dict[str, Any]:
    if not stat.S_ISREG(path.lstat().st_mode):
        raise CIError(f"not a regular CI record: {path}")
    value = json.loads(path.read_text())
    if not isinstance(value, dict):
        raise CIError(f"not a CI record: {path}")
    return value


def write_json(path: Path, value: object) -> None:
    temporary = path.with_name(f".{path.name}.{secrets.token_hex(8)}")
    with temporary.open("x") as stream:
        json.dump(value, stream, indent=2)
        stream.write("\n")
    temporary.replace(path)


def git(repo: Path, *args: str, output: Path | None = None) -> str:
    command = ["git", "-c", "core.hooksPath=/dev/null", "-c", "core.fsmonitor=false", "-C", str(repo), *args]
    if output is not None:
        with output.open("xb") as stream:
            result = subprocess.run(command, env=clean_git_environment(), stdout=stream, stderr=subprocess.PIPE)
        text = ""
        error = result.stderr.decode(errors="replace")
    else:
        completed = subprocess.run(command, env=clean_git_environment(), capture_output=True, text=True)
        result = completed  # type: ignore[assignment]
        text, error = completed.stdout, completed.stderr
    if result.returncode:
        raise CIError(f"git {args[0]} failed: {error.strip()[:500]}")
    return text.strip()


def freeze_source(snapshot: SourceSnapshot, destination: Path) -> None:
    """Keep history and the exact pre-instrumentation tree, including dirty source."""
    if not snapshot.is_git:
        raise CIError("persistent CI requires a Git source repository")
    git(
        destination.parent,
        "clone",
        "--quiet",
        "--no-local",
        "--no-checkout",
        "--template=",
        str(snapshot.source),
        str(destination),
    )
    git(destination, "fetch", "--quiet", str(snapshot.baseline_git), snapshot.baseline)
    # The baseline contains raw bytes; do not apply checkout text conversions.
    (destination / ".git/info").mkdir(exist_ok=True)
    (destination / ".git/info/attributes").write_text("* -filter -ident -text !eol !working-tree-encoding\n")
    git(destination, "checkout", "--quiet", "--detach", snapshot.baseline)


def asset_hashes(root: Path) -> dict[str, str]:
    if not stat.S_ISDIR(root.lstat().st_mode):
        raise CIError(f"model assets are not a real directory: {root}")
    result: dict[str, str] = {}
    for path in root.rglob("*"):
        mode = path.lstat().st_mode
        if stat.S_ISDIR(mode):
            continue
        if not stat.S_ISREG(mode):
            raise CIError(f"unsupported persistent model asset: {path}")
        result[path.relative_to(root).as_posix()] = hashlib.sha256(path.read_bytes()).hexdigest()
    return result


class CIStore:
    def __init__(self, root: Path) -> None:
        self.root = root
        self.fd: int | None = None

    def acquire(self, *, allow_inherited: bool = False) -> None:
        self.root.mkdir(parents=True, exist_ok=True)
        if self.root.is_symlink() or not self.root.is_dir():
            raise CIError(f"CI directory is not a real directory: {self.root}")
        inherited = os.environ.get(CI_LOCK_FD_ENV) if allow_inherited else None
        if inherited is not None:
            try:
                descriptor = int(inherited)
                info = os.fstat(descriptor)
                expected = (self.root / ".lock").lstat()
            except (ValueError, OSError) as exc:
                raise CIError("inherited CI lease is unavailable") from exc
            if (
                not stat.S_ISREG(info.st_mode)
                or not stat.S_ISREG(expected.st_mode)
                or (info.st_dev, info.st_ino) != (expected.st_dev, expected.st_ino)
            ):
                raise CIError("inherited CI lease belongs to another directory")
            self.fd = os.dup(descriptor)
            os.environ[CI_LOCK_FD_ENV] = str(self.fd)
            return
        fd = os.open(self.root / ".lock", os.O_CREAT | os.O_RDWR | os.O_NOFOLLOW, 0o600)
        try:
            if not stat.S_ISREG(os.fstat(fd).st_mode):
                raise CIError("CI lock is not a regular file")
            fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BaseException:
            os.close(fd)
            raise
        self.fd = fd
        os.environ[CI_LOCK_FD_ENV] = str(fd)
        ci_init._directory(self.root, "runs")

    def close(self) -> None:
        if self.fd is not None:
            if os.environ.get(CI_LOCK_FD_ENV) == str(self.fd):
                os.environ.pop(CI_LOCK_FD_ENV, None)
            # Native Agent descendants inherit this lease, as with the run lock.
            os.close(self.fd)
            self.fd = None

    def current_token(self) -> str | None:
        path = self.root / "current"
        try:
            mode = path.lstat().st_mode
        except FileNotFoundError:
            return None
        if not stat.S_ISLNK(mode):
            raise CIError(f"refusing to replace a non-CI current path: {path}")
        token = os.readlink(path)
        self.path(token)
        return token

    def path(self, relative: str) -> Path:
        path = Path(relative)
        if path.is_absolute() or not path.parts or ".." in path.parts:
            raise CIError(f"unsafe CI path: {relative}")
        result = self.root
        for part in path.parts:
            result /= part
            if result.is_symlink():
                raise CIError(f"unexpected symlink in CI state: {result}")
        return result

    def current(self) -> dict[str, Any]:
        token = self.current_token()
        if token is None:
            raise CIError("CI directory has no current model; run --ci-init --ci-dir=PATH first")
        return self.snapshot(token)

    def snapshot(self, token: str) -> dict[str, Any]:
        """Load a completed model publication without assuming it is current."""
        directory = self.path(token)
        state = read_json(directory / "state.json")
        if state.get("version") != 1:
            raise CIError("unsupported CI state version")
        if asset_hashes(directory / "model") != state.get("files_sha256"):
            raise CIError(
                "current model assets changed outside CI; preserve them and reinitialize in a new CI directory"
            )
        source = self.path(state["source"])
        if git(source, "rev-parse", "HEAD") != state["snapshot_commit"] or git(source, "status", "--porcelain"):
            raise CIError("current model's saved source was modified outside CI")
        state["token"] = token
        state["model_path"] = str(directory / "model")
        return state

    def publish(self, run_dir: Path, work: Path, inputs: dict[str, Any], *, advance: bool = True) -> Path:
        if self.current_token() != inputs["previous"]:
            raise CIError("current model advanced since this run started; start a new incremental run")
        for required in ("spec/base.tla", "harness/run.sh"):
            if not ci_init._regular_file(work, required) or not (work / required).read_bytes().strip():
                raise CIError(f"cannot publish without {required}")
        # Verify the old input was not edited by the run.
        previous = self.current() if inputs["previous"] is not None else None
        destination = ci_init._directory(run_dir, f"ci-published/{secrets.token_hex(16)}")
        assets = destination / "model"
        assets.mkdir()
        files, omitted = ci_init._copy_assets(work, assets)
        for filename in ("summary.md", ".summary-findings.md", "index.md"):
            if filename in files:
                (assets / filename).unlink()
                del files[filename]
        unsafe = [p for p in omitted if Path(p).name not in ci_init._SCRATCH_DIRS]
        if unsafe:
            raise CIError(f"model contains unsupported assets: {unsafe[:5]}")
        if previous is not None:
            # Diff only model/configuration text, never TLC states or run logs.
            prior = Path(previous["model_path"])
            names = set(files) | set(previous["files_sha256"])
            with (run_dir / "model.diff").open("w") as stream:
                for name in sorted(names):
                    if Path(name).suffix not in {".tla", ".cfg"}:
                        continue
                    before = (
                        (prior / name).read_text().splitlines(keepends=True) if name in previous["files_sha256"] else []
                    )
                    after = (assets / name).read_text().splitlines(keepends=True) if name in files else []
                    stream.writelines(difflib.unified_diff(before, after, fromfile=f"a/{name}", tofile=f"b/{name}"))
        state = {
            "version": 1,
            "target": inputs["target"],
            "artifact": inputs["artifact"],
            "source": inputs["source"],
            "source_commit": inputs["source_commit"],
            "snapshot_commit": inputs["snapshot_commit"],
            "dirty": inputs["dirty"],
            "guidance": inputs["guidance"],
            "run_id": run_dir.name,
            "files_sha256": files,
            "verification": "Completed verification workflow.",
            "verdict": inputs.get("verdict"),
            "previous": inputs["previous"],
            "check_key": inputs.get("check_key"),
            "source_tree": inputs.get("source_tree")
            or git(self.path(inputs["source"]), "rev-parse", f"{inputs['source_commit']}^{{tree}}"),
            "checked_source_commit": inputs.get("checked_source_commit", inputs["source_commit"]),
            "evidence_run_id": inputs.get("evidence_run_id", run_dir.name),
        }
        write_json(destination / "state.json", state)
        token = destination.relative_to(self.root).as_posix()
        if not advance:
            return destination
        return self.advance(token)

    def advance(self, token: str) -> Path:
        self.path(token)
        temporary = self.root / f".current-{secrets.token_hex(8)}"
        temporary.symlink_to(token)
        temporary.replace(self.root / "current")
        return self.root / "current"
__SPECULAR_FILE_END__
cat > 'src/specular/ci_verdict.py' <<'__SPECULAR_FILE_END__'
"""Compute CI verdicts from current finding dispositions."""

from __future__ import annotations

import re
from pathlib import Path
from typing import Any

from specular import ci_init, persistent_findings
from specular.ci_store import CIError, read_json, write_json
from specular.resource_summary import _confirmation_finding_statuses

FILENAME = "ci-verdict.json"
BUG_EXIT_CODE = 2
VERDICTS = {"PASS", "WARNING", "FAIL"}
BUG_STATUSES = {"REPRODUCED", "ENV_LIMITED"}
LIVE_STATUSES = BUG_STATUSES | {"MASKED"}
TERMINAL_STATUSES = LIVE_STATUSES | {"FALSE POSITIVE", "DROPPED", "FIXED", "NEEDS MORE INFO", "DEFERRED"}


def conclusion(findings: list[dict[str, Any]]) -> str:
    statuses = {finding["status"] for finding in findings}
    if statuses & BUG_STATUSES:
        return "FAIL"
    return "WARNING" if "MASKED" in statuses else "PASS"


def exit_code(verdict: object) -> int:
    if not isinstance(verdict, str) or verdict not in VERDICTS:
        raise CIError("missing or invalid CI verdict")
    return BUG_EXIT_CODE if verdict == "FAIL" else 0


def _read(work: Path, run_id: str | None = None, *, merge_reuse: bool = False) -> dict[str, Any]:
    if not ci_init._regular_file(work, FILENAME):
        raise CIError(f"missing current {FILENAME}")
    record = read_json(work / FILENAME)
    if type(record.get("version")) is not int or record["version"] != 1:
        raise CIError("unsupported CI verdict version")
    if not isinstance(record.get("run_id"), str) or not record["run_id"]:
        raise CIError("CI verdict must identify its run")
    if run_id is not None and record["run_id"] != run_id:
        raise CIError("CI verdict belongs to another run")
    findings = record.get("findings")
    if not isinstance(findings, list):
        raise CIError("CI verdict must contain a findings list, including when empty")
    if merge_reuse:
        persistent_findings.merge_receipts(work, record)
    seen: set[str] = set()
    for finding in findings:
        if not isinstance(finding, dict):
            raise CIError("invalid CI finding")
        fid, status, evidence = (finding.get(key) for key in ("id", "status", "evidence"))
        if (
            not isinstance(fid, str)
            or re.fullmatch(r"[A-Za-z0-9._-]+", fid) is None
            or fid in {".", ".."}
            or fid in seen
        ):
            raise CIError("CI finding IDs must be unique and nonempty")
        seen.add(fid)
        if status == "PENDING REPAIR":
            raise CIError(f"{fid}: CI workflow did not converge (PENDING REPAIR)")
        if not isinstance(status, str) or status not in TERMINAL_STATUSES:
            raise CIError(f"{fid}: unresolved or invalid CI finding status: {status}")
        if not isinstance(evidence, str) or not evidence:
            raise CIError(f"{fid}: missing current confirmation evidence")
        path = Path(evidence)
        if "reuse" not in finding and path.as_posix().startswith(
            (persistent_findings.DIRECTORY + "/", persistent_findings.RECEIPTS + "/")
        ):
            raise CIError(f"{fid}: historical evidence requires a checked reuse receipt")
        if (
            path.is_absolute()
            or ".." in path.parts
            or evidence == FILENAME
            or not path.parts
            or not (path.parts[0] in ci_init.ASSET_DIRS or (len(path.parts) == 1 and path.suffix == ".md"))
            or not ci_init._regular_file(work, evidence)
            or not (work / evidence).read_bytes().strip()
        ):
            raise CIError(f"{fid}: confirmation evidence must be a retained, nonempty file inside the work directory")
    return record


def prior_findings(work: Path) -> dict[str, str]:
    """Read prior finding IDs and dispositions for rechecking."""
    if (work / FILENAME).exists() or (work / FILENAME).is_symlink():
        return {finding["id"]: finding["status"] for finding in _read(work)["findings"]}
    if ci_init._regular_file(work, "confirmed-bugs.md"):
        statuses = _confirmation_finding_statuses((work / "confirmed-bugs.md").read_text(), impact_only=False)
        if statuses is not None:
            return statuses
    return {}


def read(work: Path, run_id: str | None = None, *, previous: Path | None = None, source: Path | None = None) -> str:
    record = _read(work, run_id)
    reused = [finding for finding in record["findings"] if "reuse" in finding]
    if reused:
        if source is None:
            source, _, context_previous = persistent_findings.context(work)
            previous = previous or context_previous
        for finding in reused:
            persistent_findings.validate_reuse(work, source, record["run_id"], finding, previous)
    required = set(persistent_findings.index(work))
    if previous is not None:
        required.update(fid for fid, status in prior_findings(previous).items() if status in LIVE_STATUSES)
    if required:
        current = {finding["id"]: finding["status"] for finding in record["findings"]}
        missing = required - current.keys()
        if missing:
            raise CIError(f"prior findings need current confirmation: {', '.join(sorted(missing))}")
        if any(current[fid] == "DROPPED" for fid in required):
            raise CIError("prior confirmed findings cannot be dropped; record a current confirmation or repair verdict")
        if any(current[fid] in {"NEEDS MORE INFO", "DEFERRED"} for fid in required):
            raise CIError("prior unresolved defects require a completed recheck or applicable historical conclusion")
    return conclusion(record["findings"])


def finalize(work: Path, source: Path, run_id: str, *, previous: Path | None = None) -> str:
    """Accept checked reuse receipts, then publish the small active issue set."""
    record = _read(work, run_id, merge_reuse=True)
    # Validate before updating the registry or removing any resolved issue.
    for finding in record["findings"]:
        if "reuse" in finding:
            persistent_findings.validate_reuse(work, source, run_id, finding, previous)
    write_json(work / FILENAME, record)
    verdict = read(work, run_id, previous=previous, source=source)
    persistent_findings.reconcile(work, source, run_id, record["findings"])
    if (work / "ci-report.md").is_file():
        _report_reuse(work, record["findings"])
    return verdict


def seed_issues(work: Path, old_source: Path, previous: Path) -> None:
    """Give legacy baselines a small index without claiming they are reusable."""
    if (work / persistent_findings.INDEX).exists():
        return
    if (previous / FILENAME).exists():
        record = _read(previous)
        findings = record["findings"]
        run_id = record["run_id"]
    else:
        findings = [
            {"id": fid, "status": status, "evidence": "confirmed-bugs.md"}
            for fid, status in prior_findings(previous).items()
        ]
        run_id = "legacy"
    persistent_findings.reconcile(work, old_source, run_id, findings)


def from_confirmation(work: Path, run_id: str) -> str:
    """Build the initialization verdict from the canonical confirmation report."""
    if not ci_init._regular_file(work, "confirmed-bugs.md"):
        raise CIError("missing CI initialization confirmation report")
    statuses = _confirmation_finding_statuses((work / "confirmed-bugs.md").read_text(), impact_only=False)
    if statuses is None:
        raise CIError("cannot read CI initialization finding dispositions")
    findings = persistent_findings.confirmation_findings(work, run_id)
    record = {
        "version": 1,
        "run_id": run_id,
        "findings": findings,
    }
    write_json(work / FILENAME, record)
    return read(work, run_id)


def _report_reuse(work: Path, findings: list[dict[str, Any]]) -> None:
    reused = [finding for finding in findings if "reuse" in finding]
    report = work / "ci-report.md"
    start, end = "<!-- issue-reuse:start -->", "<!-- issue-reuse:end -->"
    content = report.read_text()
    content = re.sub(re.escape(start) + r".*?" + re.escape(end) + r"\n?", "", content, flags=re.S)
    if not reused:
        report.write_text(content.rstrip() + "\n")
        return
    rows = "\n".join(
        f"- **{finding['id']}** ({finding['status']}): still unresolved; historical conclusion reused. "
        f"[Evidence and limits]({finding['evidence']})."
        for finding in reused
    )
    report.write_text(content.rstrip() + f"\n\n{start}\n## Reused unresolved findings\n\n{rows}\n{end}\n")
__SPECULAR_FILE_END__
cat > 'src/specular/ci_workflow.py' <<'__SPECULAR_FILE_END__'
"""CI CLI scaffolding; the incremental skill owns the verification workflow."""

from __future__ import annotations

import contextlib
import os
import re
import shlex
import shutil
import signal
import stat
import sys
from pathlib import Path
from typing import Any

from specular import ci_init, ci_result, ci_verdict, persistent_findings, quota, resumelib
from specular.adapters.utils.policy import POLICY_BLOCKED_RC
from specular.adapters.utils.transient import AUTH_REFRESH_FAILURE_RC, TRANSIENT_FAILURE_RC
from specular.ci_identity import check_key
from specular.ci_inheritance import register_candidate
from specular.ci_store import CIError, CIStore, freeze_source, git, read_json, write_json
from specular.context_control import CONFIRMATION_REQUEST, CONFIRMATION_YIELD_RC
from specular.output_index import BYOM_REPORT_FILENAME
from specular.pipelinelib import Pipeline, _valid_run_id
from specular.snapshotlib import load_sources

INCREMENTAL_PHASE_OPTIONS = frozenset({"--legacy-confirm", "--max-repair-rounds"})

PROVIDER_FAILURES = {
    quota.RATE_LIMIT_RC: "rate_limit",
    TRANSIENT_FAILURE_RC: "temporary",
    AUTH_REFRESH_FAILURE_RC: "credentials",
    POLICY_BLOCKED_RC: "policy",
}
INTERRUPTED_EXIT_CODES = frozenset(128 + signum for signum in (signal.SIGHUP, signal.SIGINT, signal.SIGTERM))


def failure_result(
    run_id: str,
    exit_code: int,
    *,
    candidate: bool,
    resume: str | None,
    usage: dict[str, Any] | None = None,
) -> dict[str, Any]:
    reason = PROVIDER_FAILURES.get(exit_code)
    if reason is not None:
        failure = "provider"
    elif exit_code in INTERRUPTED_EXIT_CODES:
        failure = "interrupted"
    else:
        failure = "incomplete" if resume is not None else "error"
    result: dict[str, Any] = {
        "run_id": run_id,
        "complete": False,
        "candidate": candidate,
        "exit_code": exit_code,
        "failure": failure,
    }
    if reason is not None:
        result["reason"] = reason
    result["resume"] = resume
    result["usage"] = usage
    return result


INCREMENTAL_USAGE = """
Incremental Specular CI: one update conversation with parallel bug confirmation.

Usage:
  specular run --incremental --ci-dir=PATH [options]
  specular run --ci-dir=PATH --run-id=ID [options]

Options:
  --ci-dir=PATH          Persistent CI directory, previously initialized with --ci-init
  --incremental          Check the source update using the current model and harness
  --ci-candidate         Save the result without updating the current model
  --revision=REF         Require the source checkout to be at this Git revision
  --run-id=ID            Resume an unfinished conversation with its saved configuration
  --agent=NAME           Agent adapter (default: claude-code)
  --model=NAME           Default model for the workflow and confirmation
  --effort=LEVEL         Default reasoning effort
  --agent-config=PATH    Use default_profile for the update conversation; phases.confirm
                         optionally selects the confirmation agent/model/effort
                         (and codex_profile for a codex agent).
                         Cannot combine with --agent, --model, or --effort.
  --max-parallel=N      Concurrent confirmation tasks (default: 4)
  --confirm-debate      Enable the one-shot confirmation debate (default: off)
  --claude-alias=NAME    Claude CLI profile (default: claude)
  --max-turns=N          Adapter-specific turn limit (default: 0 = unlimited)
  --policy-retries=N     Policy continuation budget for the conversation (default: 40)
  --transient-resumes=N  Transient session recovery budget for the conversation (default: 20)
  --artifact=PATH        Source checkout (default: reuse the initialized path)
  --guidance=PATH        Modeling guidance (default: reuse the current CI guidance)
  --tlc-memory-limit=SIZE
                         Aggregate TLC heap + direct-memory budget (default: auto)
  --tlc-worker-limit=N   Aggregate TLC worker limit (default: unset)
  --dry-run              Print the workflow command without starting the Agent
  --help, -h             Show this help

CI uses one target and an isolated private source copy. The update conversation
waits for each confirmation batch. Only the confirm phase can override the default.
Initialization uses the full pipeline; see 'specular run --help' for its options.
"""


class CIPipeline(Pipeline):
    def __init__(self) -> None:
        super().__init__()
        self.incremental = False
        self.ci_dir: Path | None = None
        self.revision: str | None = None
        self.store: CIStore | None = None
        self.inputs: dict[str, Any] | None = None
        self.candidate = False
        self._candidate_given = False
        self.receipt: Path | None = None

    def parse_args(self, argv: list[str]) -> int | None:
        ordinary: list[str] = []
        for arg in argv:
            if arg == "--incremental":
                self.incremental = True
            elif arg == "--ci-candidate":
                self.candidate = self._candidate_given = True
            elif arg.startswith("--ci-dir="):
                raw = arg.split("=", 1)[1]
                if not raw or self.ci_dir is not None:
                    print("ERROR: specify --ci-dir=PATH exactly once", file=sys.stderr)
                    return 1
                self.ci_dir = Path(raw).expanduser().absolute()
                if self.ci_dir.is_symlink():
                    print("ERROR: --ci-dir must not be a symlink", file=sys.stderr)
                    return 1
                self.ci_dir = self.ci_dir.resolve()
            elif arg.startswith("--revision="):
                self.revision = arg.split("=", 1)[1]
                if not self.revision or self.revision.startswith("-"):
                    print("ERROR: --revision requires a Git revision", file=sys.stderr)
                    return 1
            else:
                ordinary.append(arg)
        if self.incremental and any(arg in ("--help", "-h") for arg in ordinary):
            sys.stdout.write(INCREMENTAL_USAGE)
            return 0
        self.argv = list(argv)
        error = self._incremental_option_error()
        if error is not None:
            print(f"ERROR: {error}", file=sys.stderr)
            return 1
        rc = super().parse_args(ordinary)
        if rc is not None:
            return rc
        error = self._incremental_option_error()
        if error is not None:
            print(f"ERROR: {error}", file=sys.stderr)
            return 1
        if self.findings_from is not None and self.incremental:
            print("ERROR: CI selects prior findings from its current baseline", file=sys.stderr)
            return 1
        self.argv = list(argv)
        if self.ci_dir is None:
            print("ERROR: --incremental requires --ci-dir=PATH", file=sys.stderr)
            return 1
        if self.candidate and (self.ci_init or not (self.incremental or self._run_id_given)):
            print("ERROR: --ci-candidate requires an incremental run", file=sys.stderr)
            return 1
        if (self.ci_init and self.incremental) or not (self.ci_init or self.incremental or self._run_id_given):
            print("ERROR: choose --ci-init, --incremental, or --run-id with --ci-dir", file=sys.stderr)
            return 1
        if not self.isolate or len(self.targets) != 1:
            print("ERROR: persistent CI requires one target and isolated output", file=sys.stderr)
            return 1
        if any(arg.startswith("--skip-") for arg in argv) or self._enable_reviews_given:
            print("ERROR: CI runs the complete workflow; skip and review flags are not supported", file=sys.stderr)
            return 1
        if self.fresh_context:
            print("ERROR: resume the original conversation, or omit --run-id to start a new CI run", file=sys.stderr)
            return 1
        if self.incremental:
            self.skip_classification = True  # The incremental workflow owns final reporting.
        self.keep_original = True
        self._isolate_explicit = True
        self.store = CIStore(self.ci_dir)
        return None

    def _incremental_option_error(self) -> str | None:
        if not self.incremental:
            return None
        unsupported = sorted({arg.split("=", 1)[0] for arg in self.argv} & INCREMENTAL_PHASE_OPTIONS)
        if unsupported:
            return f"{', '.join(unsupported)} not supported for incremental CI; it runs one Agent conversation"
        if self.agent_routing is not None and set(self.agent_routing.phases) - {"confirm"}:
            return "incremental CI supports only phases.confirm; other phases use default_profile"
        return None

    def _route_specs(self) -> dict[str, tuple[str, str | None]]:
        if self.incremental:
            return {"incremental": ("incremental", None), "confirm": ("confirm", None)}
        return super()._route_specs()

    def _configured_agents(self) -> set[str]:
        if self.incremental:
            return {self._agent_selection().agent, self._agent_selection("confirm").agent}
        return super()._configured_agents()

    def _byom_option_error(self) -> str | None:
        error = super()._byom_option_error()
        if error is None and self.byom_path is not None and self.incremental:
            return "--byom cannot be used with --incremental; initialize a new CI directory with --ci-init"
        return error

    def run_storage_root(self) -> Path:
        assert self.ci_dir is not None
        return self.ci_dir / "runs"

    def should_confirm_without_guidance_before_resolve(self) -> bool:
        return False  # CI reuses its persisted user guidance when none is supplied.

    def _resume_configuration_document(self) -> dict[str, Any]:
        return {
            **super()._resume_configuration_document(),
            "ci_directory": str(self.ci_dir),
            "incremental": self.incremental,
            "revision": self.revision,
            "candidate": self.candidate,
        }

    def _restore_resume_configuration(self, raw: dict[str, Any], *, allow_overrides: bool = False) -> None:
        if raw.get("ci_directory") != str(self.ci_dir):
            raise resumelib.ResumeError("CI directory differs from the original conversation")
        mode = raw.get("incremental")
        if not isinstance(mode, bool) or (self.incremental and not mode):
            raise resumelib.ResumeError("CI run mode differs from the original conversation")
        if self.revision is not None and self.revision != raw.get("revision"):
            raise resumelib.ResumeError("target revision cannot change on resume; start a new run")
        self.incremental = mode
        error = self._incremental_option_error()
        if error is not None:
            raise resumelib.ResumeError(error)
        candidate = raw.get("candidate", False)
        if not isinstance(candidate, bool) or (self._candidate_given and not candidate):
            raise resumelib.ResumeError("candidate publication mode cannot change on resume")
        self.candidate = candidate
        self.revision = raw.get("revision")
        super()._restore_resume_configuration(raw, allow_overrides=allow_overrides)
        if self.ci_init == self.incremental:
            raise resumelib.ResumeError("invalid stored CI run mode; expected initialization or incremental checking")
        if self.incremental:
            self.skip_classification = True

    def _resume_phase(self, active: list[dict[str, Any]]) -> str:
        phases = {str(entry.get("phase")) for entry in active}
        if self.incremental and "incremental" in phases and phases <= {"incremental", "bug_confirmation"}:
            return "incremental"
        return super()._resume_phase(active)

    def _position_at_manual_resume_phase(self, active: list[dict[str, Any]] | None = None) -> None:
        if self.incremental:
            if self._manual_resume_phase != "incremental":
                raise resumelib.ResumeError("expected the original incremental Agent conversation")
            return
        super()._position_at_manual_resume_phase(active)

    def _require_resume_run(self) -> None:
        if not self._run_id_given:
            return
        assert self.store is not None
        if not _valid_run_id(self.run_id):
            raise CIError(f"invalid --run-id '{self.run_id}' (allowed: [A-Za-z0-9._-]+)")
        run_dir = self.store.path(f"runs/{self.run_id}")
        try:
            mode = run_dir.lstat().st_mode
        except FileNotFoundError as exc:
            raise CIError(
                f"CI run '{self.run_id}' does not exist; cannot resume. Omit --run-id to start a new run."
            ) from exc
        if not stat.S_ISDIR(mode):
            raise CIError(f"CI run '{self.run_id}' is not a real run directory; cannot resume")

    def resolve_run_dir(self, *, acquire_lock: bool = False) -> int | None:
        assert self.store is not None
        try:
            # A CI --run-id only resumes: reject typos before creating storage.
            self._require_resume_run()
            self.store.acquire(allow_inherited=os.environ.get("SPECULAR_CI_BORROW_LEASE") == "1")
            # Recheck under the project lease before the ordinary resolver,
            # whose non-CI semantics also allow naming a new run.
            self._require_resume_run()
            attaching = self._run_id_given
            if self.incremental and not attaching:
                current = self.store.current()
                if self._targets_given and self.targets != [current["target"]]:
                    raise CIError("CI directory belongs to another target")
                self.targets = [current["target"]]
                if not self._artifact_given:
                    self.artifact = current["artifact"]
                if not self._guidance_given:
                    self.guidance_text = current["guidance"]
            elif self.ci_init and not attaching and self.store.current_token() is not None:
                raise CIError("CI directory is already initialized; use --incremental or choose a new directory")
            rc = super().resolve_run_dir(acquire_lock=acquire_lock)
            if rc is not None:
                self.store.close()
            elif not self.dry_run:
                request = os.environ.get("SPECULAR_CI_RECEIPT")
                if request:
                    if re.fullmatch(r"[0-9a-f]{32}", request) is None:
                        raise CIError("invalid CI receipt identity")
                    directory = ci_init._directory(self.store.root, ".github-ci/receipts")
                    self.receipt = directory / f"{request}.json"
                    write_json(self.receipt, {"run_id": self.run_id, "complete": False})
            return rc
        except BlockingIOError:
            print("ERROR: another run is using this CI directory; retry after it finishes", file=sys.stderr)
        except (OSError, ValueError, CIError, ci_init.CIInitError) as exc:
            print(f"ERROR: {exc}", file=sys.stderr)
        self._release_run_lock()
        return 1

    def _release_run_lock(self) -> None:
        super()._release_run_lock()
        if self.store is not None:
            self.store.close()

    def prepare_source_snapshots(self, names: list[str]) -> None:
        super().prepare_source_snapshots(names)
        if self.dry_run:
            return
        assert self.run_dir is not None and self.store is not None and self.ci_dir is not None
        record = self.run_dir / "ci-input.json"
        if record.exists():
            self.inputs = read_json(record)
            if self.store.current_token() != self.inputs["previous"]:
                raise CIError("current model advanced since this run started; start a new incremental run")
            persistent_findings.configure(
                Path(self.get_work_dir(names[0])),
                self.run_dir / "ci-source",
                self.run_id,
                Path(self.inputs["old_model"]) if "old_model" in self.inputs else self.findings_from,
            )
            return
        name = names[0]
        snapshot = load_sources(self.run_dir)[name]
        source_commit = git(snapshot.source, "rev-parse", "HEAD")
        if (
            self.revision is not None
            and git(snapshot.source, "rev-parse", f"{self.revision}^{{commit}}") != source_commit
        ):
            raise CIError("--artifact is not checked out at --revision; check out the intended commit first")
        dirty = bool(git(snapshot.source, "status", "--porcelain", "--untracked-files=normal"))
        source = self.run_dir / "ci-source"
        freeze_source(snapshot, source)
        previous = self.store.current_token()
        inputs: dict[str, Any] = {
            "version": 1,
            "target": self.targets[0],
            "artifact": str(snapshot.original),
            "source": source.relative_to(self.ci_dir).as_posix(),
            "source_commit": source_commit,
            "snapshot_commit": snapshot.baseline,
            "dirty": dirty,
            "guidance": self.guidance_text or "",
            "previous": previous,
        }
        if self.ci_init:
            assert self._ci_init_inputs is not None
            inputs["guidance"] = (self._ci_init_inputs / "user-guidance.md").read_text()
        else:
            inputs[ci_result.VERSION_KEY] = 1
            current = self.store.current()
            old_source = self.store.path(current["source"])
            git(source, "merge-base", "--is-ancestor", current["source_commit"], source_commit)
            git(source, "fetch", "--quiet", str(old_source), current["snapshot_commit"])
            git(
                source,
                "diff",
                "--binary",
                "--no-ext-diff",
                "--no-textconv",
                current["snapshot_commit"],
                snapshot.baseline,
                "--",
                output=self.run_dir / "source.diff",
            )
            inputs["old_source"] = str(old_source)
            inputs["old_model"] = current["model_path"]
            work = ci_init.prepare_output_directory(self.run_dir, name)
            ci_init._copy_assets(Path(current["model_path"]), work)
            ci_verdict.seed_issues(work, old_source, Path(current["model_path"]))
            # Applicability receipts and fresh-analysis proposals belong only
            # to their original run. The active issue records cross updates.
            for relative in (persistent_findings.RECEIPTS, "spec/issue-input"):
                if (work / relative).exists():
                    shutil.rmtree(work / relative)
            # Prior run summaries remain available in old_model; they are not
            # this run's findings, completion evidence, or resource history.
            for filename in (
                "summary.md",
                ".summary-findings.md",
                "ci-report.md",
                ci_verdict.FILENAME,
                ci_result.FILENAME,
                BYOM_REPORT_FILENAME,
            ):
                (work / filename).unlink(missing_ok=True)
        write_json(record, inputs)
        self.inputs = inputs
        persistent_findings.configure(
            Path(self.get_work_dir(name)),
            source,
            self.run_id,
            Path(inputs["old_model"]) if "old_model" in inputs else self.findings_from,
        )

    def _max_parallel_summary(self) -> str:
        return (
            f"1 workflow Agent; up to {self.max_parallel or '4'} confirmation tasks"
            if self.incremental
            else super()._max_parallel_summary()
        )

    def _summary_findings_enabled(self) -> bool:
        if self.incremental:
            return self.inputs is not None and ci_result.enabled(self.inputs)
        return super()._summary_findings_enabled()

    def _summary_validation_limits(self) -> tuple[str, ...]:
        if self.incremental:
            return ()
        return super()._summary_validation_limits()

    def main(self) -> int:
        if not self.incremental:
            return super().main()
        self.validate_agent_adapter()
        names = self.extract_names()
        self.prepare_source_snapshots(names)
        if self._attached_existing_run and self.guidance_path is None and self.inputs is not None:
            self.guidance_text = self.inputs["guidance"]
        self.stage_guidance(names)
        self.initialize_resource_summaries(names)
        print(f"CI directory: {self.ci_dir}\nRun: {self.run_id}\nSource update: {self.run_dir}/source.diff")
        work = Path(self.get_work_dir(names[0]))
        request_path = work / CONFIRMATION_REQUEST
        while True:
            if request_path.exists():
                request = read_json(request_path)
                state = read_json(work / "incremental.resume.json")
                if not request.get("session_id") or request["session_id"] != state.get("session_id"):
                    raise CIError("confirmation request belongs to another incremental conversation")
                if request.get("status") == "pending":
                    repair = self.load_open_repair_snapshot(names[0])
                    commit = self.load_repair_phase3_commit(names[0])
                    if repair is not None and commit is None:
                        self.publish_repair_phase3_commit(repair[1], names)
                        commit = self.load_repair_phase3_commit(names[0])
                    previous = os.environ.get("SPECULAR_CI_CONFIRMATION")
                    os.environ["SPECULAR_CI_CONFIRMATION"] = "1"
                    try:
                        self.wait_for_phase_quota("confirm")
                        with self.resource_phase("phase4a", names):
                            if commit is None:
                                self.run_phase4_confirmation()
                            else:
                                self._run_repair_result_dispatcher(
                                    names[0], commit["repair_round"], commit["commit_token"], commit["violation_ids"]
                                )
                    finally:
                        if previous is None:
                            os.environ.pop("SPECULAR_CI_CONFIRMATION", None)
                        else:
                            os.environ["SPECULAR_CI_CONFIRMATION"] = previous
                    # Keep the one-shot result as evidence when ci-result later
                    # replaces the public report. No second report format.
                    report = work / "confirmed-bugs.md"
                    (work / "spec/confirmation-report.md").write_text(report.read_text())
                    if not self.dry_run:
                        # After a repair this includes the violations that kept their
                        # verdict: it stands on the repaired model, so their records follow it.
                        confirmed_ids = (
                            commit["violation_ids"]
                            if commit is not None
                            else [finding["id"] for finding in read_json(work / "spec/candidates.json")["findings"]]
                        )
                        persistent_findings.finalize_confirmation(work, confirmed_ids=confirmed_ids)
                    request["status"] = "completed"
                    request["repair_round"] = commit["repair_round"] if commit is not None else 0
                    write_json(request_path, request)
                elif request.get("status") != "completed":
                    raise CIError("invalid confirmation request status")
                # Keep the existing scoped repair checkpoint until the batch is
                # durably accepted, then snapshot any new requests before the
                # main conversation can change their status or model evidence.
                if self.load_repair_phase3_commit(names[0]) is not None:
                    self.clear_open_repair_snapshot(names[0])
                snapshot = self.snapshot_open_repair_requests(names[0])
                if snapshot and self.load_open_repair_snapshot(names[0]) is None:
                    self.persist_open_repair_snapshot(names[0], snapshot, int(request.get("repair_round", 0)) + 1)
            try:
                with self.resource_phase("incremental", names):
                    self._phase("INCREMENTAL WORKFLOW", "launch_incremental.sh", self._phase_args(names))
                return 0
            except SystemExit as exc:
                if exc.code != CONFIRMATION_YIELD_RC:
                    raise
                if not request_path.is_file() or read_json(request_path).get("status") != "pending":
                    raise CIError("incremental conversation yielded without a confirmation request") from exc

    def _ci_initialization_complete(self) -> bool:
        # Initialization starts without a current model. A verdict can precede
        # publication; only advancing current closes recovery.
        assert self.store is not None
        return self.store.current_token() is not None

    def _resume_command(self) -> tuple[str, str] | None:
        resume = f"specular run --ci-dir={shlex.quote(str(self.ci_dir))} --run-id={self.run_id}"
        if self.run_dir is not None and resumelib.active_entries(self.run_dir):
            return "the conversation", resume
        if self._can_resume_ci_post_confirmation():
            return "post-confirmation processing", resume
        return None

    def _usage(self) -> dict[str, Any] | None:
        # Only this invocation's tracker has every invocation it launched; the
        # state file can be stale when tracking failed to start or to write.
        with contextlib.suppress(Exception):
            names = self.extract_names()
            if self.resource_summary is not None and len(names) == 1:
                usage = self.resource_summary.usage(names[0])
                if usage is not None:
                    return usage.to_object()
        return None

    def _record_failure(self, exit_code: int, resume: tuple[str, str] | None) -> None:
        if self.run_dir is None:
            return
        record = failure_result(
            self.run_id,
            exit_code,
            candidate=self.candidate,
            resume=resume[1] if resume else None,
            usage=self._usage(),
        )
        for path in (self.run_dir / "ci-result.json", self.receipt):
            if path is None:
                continue
            with contextlib.suppress(OSError, ValueError, CIError):
                if read_json(path).get("complete") is True:
                    continue
            with contextlib.suppress(OSError):
                write_json(path, record)

    def finalize_ci_run(self, exit_code: int) -> tuple[str | None, int]:
        if self.dry_run:
            return None, exit_code
        if exit_code:
            resume = self._resume_command()
            self._record_failure(exit_code, resume)
            if resume is not None:
                return f"Current CI model unchanged. To resume {resume[0]}: {resume[1]}", exit_code
            return (
                "Current CI model unchanged. No unfinished conversation is available; fix the error and start a new run.",
                exit_code,
            )
        try:
            return self._publish_completed_run()
        except Exception:
            with contextlib.suppress(Exception):
                self._record_failure(1, self._resume_command())
            raise

    def _publish_completed_run(self) -> tuple[str, int]:
        if self.inputs is None or self.store is None or self.run_dir is None:
            raise CIError("no frozen CI inputs; current model unchanged")
        source = self.store.path(self.inputs["source"])
        if git(source, "rev-parse", "HEAD") != self.inputs["snapshot_commit"] or git(source, "status", "--porcelain"):
            raise CIError("pre-instrumentation source was modified during the run")
        name = self.extract_names()[0]
        work = Path(self.get_work_dir(name))
        if not self.incremental:
            ci_verdict.from_confirmation(work, self.run_id)
        verdict = ci_verdict.finalize(
            work,
            source,
            self.run_id,
            previous=Path(self.inputs["old_model"]) if self.incremental else None,
        )
        publication = dict(self.inputs)
        publication["verdict"] = verdict
        if self.incremental and self.guidance_text is not None:
            publication["guidance"] = self.guidance_text
        publication["check_key"] = check_key(self, publication["guidance"])
        current = self.store.publish(self.run_dir, work, publication, advance=False)
        token = current.relative_to(self.store.root).as_posix()
        if not self.candidate:
            current = self.store.advance(token)
        else:
            register_candidate(self.store, token)
        # Report completion only after the result is published.
        result = {
            "run_id": self.run_id,
            "complete": True,
            "verdict": verdict,
            "candidate": self.candidate,
            "snapshot": token,
            "usage": self._usage(),
        }
        write_json(self.run_dir / "ci-result.json", result)
        if self.receipt is not None:
            write_json(self.receipt, result)
        if self.resource_summary is not None:
            with contextlib.suppress(OSError, ValueError):
                self.resource_summary.complete_run([name])
        label = "CI candidate saved; current model unchanged" if self.candidate else "Current CI model updated"
        return (
            f"CI verdict: {verdict}\n{label}: {current}/model\nResults and usage: {work}/summary.md",
            ci_verdict.exit_code(verdict),
        )
__SPECULAR_FILE_END__
cat > 'src/specular/cli.py' <<'__SPECULAR_FILE_END__'
#!/usr/bin/env python3
"""specular — unified command-line entrypoint for the Specular pipeline.

Python port of the repo-root `specular` bash dispatcher (now a thin shim to
this file); also installed as the `specular` console script by `pip install
-e .`. It is a thin passthrough: every argument after <command> is forwarded
verbatim to the underlying launch script via exec, so per-phase flags
(--agent, --artifact, --max-parallel, --dry-run, ...) behave exactly as
before and `specular <command> --help` shows that script's own help.

Dispatch targets are the bash launch scripts under scripts/ — they need a
repo checkout, so the console script works from an editable install (or the
shim from any checkout), not from a plain wheel install.
"""

from __future__ import annotations

import os
import sys
from pathlib import Path

if __package__ in (None, ""):  # run by path (the repo-root launcher)
    sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
from specular import rename_check

PROG = "specular"
VERSION = "1.6.0"

SPECULAR_ROOT = Path(__file__).resolve().parents[2]
SCRIPTS_DIR = SPECULAR_ROOT / "scripts"

# command | script (relative to scripts/) | one-line help.
# The order here is the order shown in `specular --help`.
COMMANDS: list[tuple[str, str, str]] = [
    ("run", "launch/launch_pipeline.sh", "Run the full pipeline (all phases: analysis -> classification)"),
    ("ci", "launch/launch_github_ci.sh", "Handle a GitHub event using a persistent CI model"),
    ("ci-result", "launch/launch_ci_result.sh", "Generate incremental CI deliverables from one final result"),
    ("findings", "launch/launch_persistent_findings.sh", "Look up and reuse persistent findings"),
    ("batch", "exp/scheduler.sh", "Batch-run the pipeline over a task queue (workers, quota gate, retries)"),
    ("analyze", "launch/launch_code_analysis.sh", "Phase 1 - static code analysis -> modeling brief"),
    ("specgen", "launch/launch_spec_generation.sh", "Phase 2 - generate TLA+ specs from the modeling brief"),
    ("harness", "launch/launch_harness_generation.sh", "Phase 2.5 - instrument the system + collect traces"),
    ("validate", "launch/launch_spec_validation.sh", "Phase 3 - trace validation + model checking (bug hunting)"),
    ("confirm", "launch/launch_bug_confirmation.sh", "Phase 4a - confirm & reproduce model-checking bugs"),
    ("classify", "launch/launch_bug_classification.sh", "Phase 4b - assign severity tiers to confirmed bugs"),
    ("review", "launch/launch_review.sh", "Run an inter-phase review agent"),
    ("setup", "infra/setup.sh", "Install Specular agent skills + MCP tools"),
]


def help_text() -> str:
    width = max(len(cmd) for cmd, _, _ in COMMANDS)
    lines = [
        f'usage: {PROG} <command> [options] "name|github|lang|reference" [...]',
        "",
        "A framework for finding deep bugs in system code using TLA+.",
        "",
        "commands:",
    ]
    lines += [f"  {cmd:<{width}}  {desc}" for cmd, _, desc in COMMANDS]
    lines += [
        "",
        "Every argument after <command> is forwarded verbatim to the underlying",
        f"launch script. Run '{PROG} <command> --help' for a command's full flag set.",
    ]
    return "\n".join(lines) + "\n"


def _exec(argv: list[str]) -> int:
    """Replace this process with the launch script, like the bash `exec`.
    Split out so tests can capture the dispatch without leaving the process."""
    os.execvp(argv[0], argv)  # noqa: S606  # never returns


def main(argv: list[str] | None = None) -> int:
    rename_check.exit_on_legacy_settings()
    args = sys.argv[1:] if argv is None else argv
    if args == ["--version"]:
        sys.stdout.write(f"{PROG} {VERSION}\n")
        return 0
    if not args or args[0] in ("-h", "--help", "help"):
        sys.stdout.write(help_text())
        return 0
    sub, rest = args[0], args[1:]
    for cmd, script, _ in COMMANDS:
        if sub == cmd:
            return _exec(["bash", str(SCRIPTS_DIR / script), *rest])
    sys.stderr.write(f"{PROG}: unknown command '{sub}'\n\n")
    sys.stderr.write(help_text())
    return 2


if __name__ == "__main__":
    sys.exit(main())
__SPECULAR_FILE_END__
cat > 'src/specular/confirm_first.py' <<'__SPECULAR_FILE_END__'
"""Confirm Phase 1 Scenarios before modeling (``specular run --confirm-first``).

``only`` confirms the Scenario candidates and stops. ``continue`` confirms them,
seals the results under ``confirm-first/``, runs the model phases unchanged, and
then confirms only the model-checking findings that do not repeat an earlier
confirmed defect, together with any Scenario candidate whose confirmation could
not finish. This module owns the sealed record and the candidate merge;
confirmation itself stays in confirmlib.
"""

from __future__ import annotations

import hashlib
import json
import os
import re
import shutil
from dataclasses import dataclass
from pathlib import Path
from typing import Any

from specular import brief as modeling_brief

MODES = ("only", "continue")
DIRECTORY = "confirm-first"
STATE = f"{DIRECTORY}/state.json"
CANDIDATES = f"{DIRECTORY}/candidates.json"
REPORT = f"{DIRECTORY}/confirmed-bugs.md"
# Raw output of the model-checking consolidation, before the dispatcher merges
# the sealed Scenario candidates into spec/candidates.json.
MODEL_CANDIDATES = "spec/model-candidates.json"
MATCH_KEY = "confirm_first_match"
DOC_KEY = "confirm_first"
# Earlier verdicts that already establish a real defect. A model-checking
# finding that repeats one reuses it; any other earlier verdict is confirmed
# again with the counterexample.
REUSED = frozenset({"REPRODUCED", "ENV_LIMITED", "MASKED"})
# A candidate whose confirmation could not finish (for example, a provider kept
# refusing the turn). It is sealed without a verdict and confirmed again after
# modeling instead of holding the model phases back.
INCOMPLETE = "INCOMPLETE"
_INCOMPLETE_ROW = re.compile(r"^\|\s*\d+\s*\|\s*(\S+?)\s*\|\s*INCOMPLETE\s*\|", re.MULTILINE)

_VERSION = 1
_STAGING = ".confirm-first.tmp"
# (work-relative source, name inside the sealed directory)
_MOVED = (
    ("spec/candidates.json", "candidates.json"),
    ("confirmed-bugs.md", "confirmed-bugs.md"),
    ("spec/.candidates-cache.json", ".candidates-cache.json"),
)


class SealError(RuntimeError):
    """The sealed Scenario results are missing, incomplete, or changed."""


@dataclass(frozen=True)
class Sealed:
    candidates: list[dict[str, Any]]
    statuses: dict[str, str]
    brief_sha256: str

    @property
    def ids(self) -> list[str]:
        return [str(candidate["id"]) for candidate in self.candidates]

    @property
    def incomplete(self) -> list[str]:
        return [fid for fid in self.ids if self.statuses.get(fid) == INCOMPLETE]


def _sha(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def _regular(path: Path) -> bool:
    return path.is_file() and not path.is_symlink()


def _brief_digest(work: Path) -> str:
    brief = work / modeling_brief.BRIEF
    digest = _sha(brief) if _regular(brief) else ""
    companions = [path for path in modeling_brief.companions(work) if _regular(path)]
    if not companions:
        return digest
    lines = [digest, *(f"{path.name} {_sha(path)}" for path in companions)]
    return hashlib.sha256("\n".join(lines).encode()).hexdigest()


def _read_findings(path: Path) -> list[dict[str, Any]]:
    try:
        doc = json.loads(path.read_text())
    except (OSError, UnicodeError, ValueError) as exc:
        raise SealError(f"cannot read {path}: {exc}") from exc
    findings = doc.get("findings") if isinstance(doc, dict) else None
    if not isinstance(findings, list) or not all(
        isinstance(item, dict) and isinstance(item.get("id"), str) for item in findings
    ):
        raise SealError(f"{path} has no valid findings list")
    return findings


def _remove(path: Path) -> None:
    if path.is_symlink() or path.is_file():
        path.unlink()
    elif path.exists():
        shutil.rmtree(path)


def sealed_exists(work: Path) -> bool:
    return (work / DIRECTORY).exists() or (work / DIRECTORY).is_symlink()


def interrupted(work: Path) -> bool:
    """A seal started but did not finish; :func:`seal` completes it."""
    return (work / _STAGING).exists() or (work / _STAGING).is_symlink()


def unfinished(work: Path) -> list[str]:
    """Candidates the unsealed Scenario report lists as INCOMPLETE."""
    if sealed_exists(work):
        return []
    for report in (work / "confirmed-bugs.md", work / _STAGING / "confirmed-bugs.md"):
        if _regular(report):
            try:
                return sorted(set(_INCOMPLETE_ROW.findall(report.read_text())))
            except (OSError, UnicodeError) as exc:
                raise SealError(f"cannot read {report}: {exc}") from exc
    return []


def seal(work: Path) -> Sealed:
    """Move the Scenario confirmation results out of the model phases' way.

    Per-finding evidence stays under ``confirmation/`` and ``repro/``; the
    record binds each verdict by digest. Moves go through a staging directory
    renamed into place last, so an interrupted seal is completed, not repeated.
    """
    if sealed_exists(work):
        return load(work)
    staging = work / _STAGING
    if staging.is_symlink() or (staging.exists() and not staging.is_dir()):
        raise SealError(f"unsafe staging path: {staging}")

    def current(source: str, name: str) -> Path:
        original = work / source
        if original.is_symlink():
            raise SealError(f"refusing to seal a symlink: {original}")
        return original if original.exists() else staging / name

    # Validate before moving anything: a failed seal must leave the Scenario
    # confirmation outputs where a rerun of that confirmation expects them.
    candidates, report = (current(source, name) for source, name in _MOVED[:2])
    for path in (candidates, report):
        if not _regular(path):
            raise SealError(f"Scenario confirmation did not produce {path.name}")
    verdicts: dict[str, dict[str, str]] = {}
    try:
        incomplete = set(_INCOMPLETE_ROW.findall(report.read_text()))
    except (OSError, UnicodeError) as exc:
        raise SealError(f"cannot read {report}: {exc}") from exc
    for finding in _read_findings(candidates):
        fid = finding["id"]
        verdict = work / "confirmation" / fid / "verdict.json"
        if fid in incomplete:
            verdicts[fid] = {"status": INCOMPLETE}
            continue
        if not _regular(verdict):
            raise SealError(f"{fid} has no final verdict; resume the Scenario confirmation")
        try:
            status = json.loads(verdict.read_text()).get("status")
        except (OSError, UnicodeError, ValueError, AttributeError) as exc:
            raise SealError(f"{fid}: unreadable verdict: {exc}") from exc
        if not isinstance(status, str) or not status:
            raise SealError(f"{fid}: verdict has no status")
        verdicts[fid] = {"status": status, "sha256": _sha(verdict)}
    staging.mkdir(exist_ok=True)
    for source, name in _MOVED:
        original = work / source
        if original.exists() and not original.is_symlink():
            os.replace(original, staging / name)
    candidates = staging / "candidates.json"
    report = staging / "confirmed-bugs.md"
    log = work / "bug-confirmation.log"
    if _regular(log):
        shutil.copy2(log, staging / "bug-confirmation.log")
    state = {
        "version": _VERSION,
        "brief_sha256": _brief_digest(work),
        "candidates_sha256": _sha(candidates),
        "report_sha256": _sha(report),
        "verdicts": verdicts,
    }
    tmp = staging / "state.json.tmp"
    tmp.write_text(json.dumps(state, indent=2, sort_keys=True) + "\n")
    tmp.replace(staging / "state.json")
    os.replace(staging, work / DIRECTORY)
    return load(work)


def load(work: Path) -> Sealed:
    """Return the sealed results after checking every bound file."""
    state_path = work / STATE
    if not _regular(state_path) or (work / DIRECTORY).is_symlink():
        raise SealError(f"no sealed Scenario confirmation at {work / DIRECTORY}")
    try:
        state = json.loads(state_path.read_text())
    except (OSError, UnicodeError, ValueError) as exc:
        raise SealError(f"cannot read {state_path}: {exc}") from exc
    verdicts = state.get("verdicts") if isinstance(state, dict) else None
    if state.get("version") != _VERSION or not isinstance(verdicts, dict):
        raise SealError(f"unsupported Scenario confirmation record: {state_path}")
    for relative, key in ((CANDIDATES, "candidates_sha256"), (REPORT, "report_sha256")):
        path = work / relative
        if not _regular(path) or _sha(path) != state.get(key):
            raise SealError(f"{path} changed after the Scenario confirmation was sealed")
    candidates = _read_findings(work / CANDIDATES)
    statuses: dict[str, str] = {}
    for candidate in candidates:
        fid = candidate["id"]
        entry = verdicts.get(fid)
        if isinstance(entry, dict) and entry.get("status") == INCOMPLETE:
            # No verdict was bound; the late confirmation may write one.
            statuses[fid] = INCOMPLETE
            continue
        verdict = work / "confirmation" / fid / "verdict.json"
        if not isinstance(entry, dict) or not _regular(verdict) or _sha(verdict) != entry.get("sha256"):
            raise SealError(f"{fid}: verdict changed after the Scenario confirmation was sealed")
        statuses[fid] = str(entry["status"])
    brief = state.get("brief_sha256")
    return Sealed(candidates, statuses, brief if isinstance(brief, str) else "")


def has_current_seal(work: Path) -> bool:
    """Whether a finished, valid seal exists for the current modeling brief."""
    if interrupted(work) or not sealed_exists(work):
        return False
    return load(work).brief_sha256 == _brief_digest(work)


def is_current(work: Path) -> bool:
    """Like :func:`has_current_seal`, after completing an interrupted seal."""
    if interrupted(work):
        seal(work)
    return has_current_seal(work)


def discard(work: Path) -> None:
    """Drop a seal made for an earlier modeling brief."""
    _remove(work / DIRECTORY)


def merge(model_findings: list[Any], sealed: Sealed) -> tuple[dict[str, Any], list[str]]:
    """Build the Phase-4 candidate list from model checking and the seal.

    A model-checking finding that repeats an earlier defect with a reused
    verdict moves to ``covered`` and is not confirmed again. The others are
    confirmed normally, followed by the sealed Scenario candidates, whose
    verdicts are carried. Returns the document and warnings for ignored input.
    """
    early = set(sealed.ids)
    kept: list[dict[str, Any]] = []
    covered: list[dict[str, Any]] = []
    warnings: list[str] = []
    for index, item in enumerate(model_findings):
        if not isinstance(item, dict):
            warnings.append(f"findings[{index}] is not an object; ignored")
            continue
        fid = item.get("id")
        if item.get("source") != "model-checking":
            warnings.append(f"{fid!r} is not a model-checking finding; ignored")
            continue
        raw = item.get(MATCH_KEY)
        values = raw if isinstance(raw, list) else []
        matches = list(dict.fromkeys(value for value in values if isinstance(value, str) and value in early))
        unknown = [value for value in values if value not in early]
        if unknown or (raw is not None and not isinstance(raw, list)):
            warnings.append(f"{fid}: ignored unknown {MATCH_KEY} value(s): {unknown or raw!r}")
        entry = {**item, MATCH_KEY: matches}
        if any(sealed.statuses.get(match) in REUSED for match in matches):
            covered.append(entry)
        else:
            kept.append(entry)
    doc = {
        "generated_by": "consolidate",
        "findings": kept + list(sealed.candidates),
        DOC_KEY: {"scenario_candidates": sealed.ids, "covered": covered},
    }
    return doc, warnings


def covered_ids(doc: dict[str, Any]) -> set[str]:
    section = doc.get(DOC_KEY)
    covered = section.get("covered") if isinstance(section, dict) else None
    if not isinstance(covered, list):
        return set()
    return {str(item["id"]) for item in covered if isinstance(item, dict) and "id" in item}


def report_notes(doc: dict[str, Any]) -> dict[str, str]:
    """Report text for each sealed candidate that model checking matched."""
    section = doc.get(DOC_KEY)
    if not isinstance(section, dict):
        return {}
    covered = section.get("covered")
    findings = doc.get("findings")
    lines: dict[str, list[str]] = {}
    groups: tuple[tuple[list[Any], str], ...] = (
        (covered if isinstance(covered, list) else [], "Same defect; this earlier verdict is reused."),
        (findings if isinstance(findings, list) else [], "Confirmed separately with its counterexample."),
    )
    for items, note in groups:
        for item in items:
            if not isinstance(item, dict) or item.get("source") != "model-checking":
                continue
            title = " ".join(str(item.get("title", "")).split())
            for match in item.get(MATCH_KEY) or []:
                lines.setdefault(str(match), []).append(f"- {item.get('id')}: {title}. {note}")
    return {fid: "## Model checking\n" + "\n".join(entries) for fid, entries in lines.items()}


def summary(work: Path) -> str | None:
    """One pipeline-summary line for a ``continue`` run, or None without a seal."""
    try:
        sealed = load(work)
    except SealError:
        return None
    reproduced = sum(status == "REPRODUCED" for status in sealed.statuses.values())
    incomplete = len(sealed.incomplete)
    retried = f", {incomplete} incomplete and confirmed again after modeling" if incomplete else ""
    line = (
        f"{len(sealed.candidates)} Scenario candidate(s) confirmed before modeling "
        f"({reproduced} reproduced{retried}; report: {REPORT})"
    )
    try:
        doc = json.loads((work / "spec" / "candidates.json").read_text())
    except (OSError, UnicodeError, ValueError):
        return line
    if not isinstance(doc, dict) or not isinstance(doc.get(DOC_KEY), dict):
        return line
    findings = doc.get("findings")
    model = [
        item
        for item in (findings if isinstance(findings, list) else [])
        if isinstance(item, dict) and item.get("source") == "model-checking"
    ]
    reused = len(covered_ids(doc))
    rematched = sum(bool(item.get(MATCH_KEY)) for item in model)
    return (
        f"{line}; model checking: {len(model) + reused} finding(s) — {reused} repeated an earlier "
        f"confirmed defect, {rematched} matched an unconfirmed Scenario candidate, "
        f"{len(model) - rematched} new"
    )
__SPECULAR_FILE_END__
cat > 'src/specular/confirmlib.py' <<'__SPECULAR_FILE_END__'
"""Parallel per-finding bug confirmation (Phase 4), with an optional debate.

The default Phase-4 mode: instead of one agent confirming every finding in one
context (the legacy single-agent path, still reachable via ``--legacy-confirm``),
this fans out one Reproducer agent per finding, in parallel. With debate enabled
(``--debate``), a confirmation is then stress-tested by an adversarial Challenger
to consensus. Roles, debate rules, and the verdict vocabulary follow the
bug-confirmation skill (``guide.md`` + the challenge/defend prompts); this module
is the dispatcher (the group-chat manager): it owns turn order, the shared
``debate.md``, the round cap, VERDICT comparison, serial RR-NNN allocation, and
aggregation into ``confirmed-bugs.md``.

Every agent turn goes through :func:`specular.phaselib.run_agent_blocking` — the
same adapter path, flags, and stop-gate env as ``Phase._launch``. A finding that
cannot finish — rate limit (adapter exit 75), infrastructure error, or malformed
output — never discards the whole target. It becomes an ``INCOMPLETE`` row in the
report (clearly marked, and NOT persisted as a business verdict — that failure is
never cached), and every *completed* finding is still delivered. This is partial
delivery over total loss: a single blip no longer withholds ``confirmed-bugs.md``.
A later retry skips findings whose fingerprinted terminal verdict and artifacts
are still valid and re-attempts only the INCOMPLETE ones. (Consolidate is the one
prerequisite that still withholds when it yields no candidates: there is simply
nothing to deliver.)
"""

from __future__ import annotations

import contextlib
import hashlib
import json
import os
import re
import secrets
import shutil
import stat
import subprocess
import threading
import time
import traceback
from collections.abc import Callable, Iterator
from concurrent.futures import FIRST_COMPLETED, Future, ThreadPoolExecutor, wait
from dataclasses import dataclass, field, replace
from pathlib import Path
from typing import Any

from specular import brief as modeling_brief
from specular import confirm_first, persistent_findings, quota, resumelib
from specular.notes import worker_notes_identity, worker_notes_section
from specular.phaselib import (
    DEFAULT_POLICY_RETRIES,
    DEFAULT_TRANSIENT_RESUMES,
    SPECULAR_ROOT,
    PolicyRetryState,
    Workspace,
    cancel_policy_tlc_waits_on_interrupt,
    run_agent_blocking,
)
from specular.prompts import render
from specular.rules import rules_identity
from specular.skill_refs import prompt_skill_ids, stable_skill_refs
from specular.snapshotlib import SNAPSHOT_MODE_ENV, clean_git_environment

SKILLS = SPECULAR_ROOT / "skills"
PHASE_KEY = "bug_confirmation"

# Framework terminal/loop statuses (skills/bug-confirmation/guide.md).
CANON = [
    "REPRODUCED",
    "ENV_LIMITED",
    "MASKED",
    "FALSE POSITIVE",
    "NEEDS MORE INFO",
    "DROPPED",
    "PENDING REPAIR",
]
# A verdict asserting a real defect — opens a debate so it is stress-tested.
CONFIRM = {"REPRODUCED", "ENV_LIMITED", "MASKED"}
# The "finding" tier: a real code defect that is NOT a confirmed live bug — either
# argued-but-unreproduced (ENV_LIMITED) or real-defect-whose-consequence-is
# currently-masked by a safeguard/downstream mechanism (MASKED). Surfaced
# separately from confirmed bugs (REPRODUCED), never dropped as FALSE POSITIVE.
FINDING = {"ENV_LIMITED", "MASKED"}
# Not a verdict: a finding whose confirmation could not finish (infra error, rate
# limit, malformed output). Recorded so the target still delivers, marked clearly,
# and NOT cached so a retry re-attempts it. Deliberately outside CANON.
INCOMPLETE = "INCOMPLETE"
# A repair changes the model, not the system. After one, a current violation
# with one of these verdicts keeps it unless the repair changed that finding.
REPAIR_KEPT = frozenset(CANON) - {"PENDING REPAIR"}
# findings.json key in which Phase 3 names the repair requests that changed a finding.
REPAIR_AFFECTED_KEY = "affected_by_repair"
VALID_SOURCES = {"model-checking", "code-review"}
ID_CHARS = set("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-")
_CACHE_VERSION = 3
_VERDICT_FINGERPRINT_VERSION = 4  # Invalidate verdicts saved before snapshot binding.
# Default `git diff` abbreviation lengths (repositories below 2**24 objects) that
# repository identities stored before full index names may have used.
_LEGACY_DIFF_ABBREVS = range(7, 13)
_CANDIDATE_CACHE = ".candidates-cache.json"

_VERDICT_RE = re.compile(r"^\s*VERDICT:\s*(.+?)\s*$", re.MULTILINE)
_rr_lock = threading.RLock()
_print_lock = threading.Lock()
_log_file: Path | None = None  # when set, _log also tees here (the phase's bug-confirmation.log)


def _dispatcher_git_env(path: str | Path | None = None) -> dict[str, str] | None:
    """Use deterministic Git context for Specular-owned snapshot operations."""
    if not os.environ.get(SNAPSHOT_MODE_ENV):
        return None
    extra: dict[str, str] = {}
    if path is not None:
        ceiling = str(Path(path).resolve().parent)
        if os.pathsep in ceiling:
            raise RuntimeError("private dispatcher path cannot be represented in GIT_CEILING_DIRECTORIES")
        extra["GIT_CEILING_DIRECTORIES"] = ceiling
    return clean_git_environment(extra)


def _set_log_file(path: Path | None) -> None:
    global _log_file
    _log_file = path


class RateLimited(Exception):
    """A turn hit adapter exit 75 (rate limit). An internal control-flow signal:
    run_finding_safe catches it and marks that one finding INCOMPLETE (never a
    per-finding NEEDS MORE INFO, which is terminal and never revisited, and never
    cached — so a retry re-attempts it). It does not withhold the target; the
    completed findings still deliver."""


class ConsolidateFailed(Exception):
    """Consolidate ran (not rate-limited) but produced no valid candidates.json.
    The driver withholds the deliverable and returns a permanent nonzero status."""


class ConfirmationFailed(Exception):
    """Infrastructure or invalid-agent-output failure.

    Unlike a genuine ``NEEDS MORE INFO`` verdict, this is retryable and must not
    be persisted as a business conclusion.
    """


class InvalidAgentOutput(ConfirmationFailed):
    """An agent returned success but violated the dispatcher's stable contract."""


class InvalidRepairRequest(InvalidAgentOutput):
    """A PENDING REPAIR verdict did not include an executable repair request."""


def _log(msg: str) -> None:
    with _print_lock:
        print(msg, flush=True)
        if _log_file is not None:
            with _log_file.open("a") as fh:
                fh.write(msg + "\n")


def parse_verdict(text: str) -> str | None:
    """Last ``VERDICT:`` line, normalized to a canonical status (or None)."""
    matches = _VERDICT_RE.findall(text or "")
    if not matches:
        return None
    raw = matches[-1].strip().upper()
    raw = re.sub(r"\s*\(.*\)\s*$", "", raw)  # drop a trailing "(RR-001)" etc.
    raw = re.sub(r"\s+", " ", raw)
    return raw if raw in CANON else None


@dataclass
class Finding:
    data: dict[str, Any]
    fdir: Path  # per-finding work dir: <wd>/confirmation/<id>/
    # Repair mode continues the same finding evidence instead of starting from
    # an empty confirmation context. Runtime-only: never serialized or hashed.
    repair_context: str = ""

    @property
    def id(self) -> str:
        return str(self.data["id"])


@dataclass(frozen=True)
class _CompletedTurn:
    prompt_digest: str
    cwd: str | None
    verdict: str | None
    text: str
    result_path: Path | None = None
    result_digest: str = ""


@dataclass
class _RepairTurn:
    turn_no: int
    prompt: str
    original: str | None = None
    verdict: str | None = None
    disabled: bool = False


@dataclass
class _IssueFix:
    """The one best-effort correction of a final verdict's persistent issue proposal."""

    worker_turn: int  # the A turn whose native session is continued
    prompt: str | None  # None when that session cannot be resumed
    attempted: bool = False
    dropped: str | None = None  # validator error once the proposal is set aside
    # Repro name -> digest of the judged evidence, durably copied before the
    # correction turn; None once that turn's evidence has been restored.
    evidence: dict[str, str] | None = None


@dataclass
class _FindingLease:
    """Per-finding state retained until a terminal verdict is durably saved."""

    finding_dir: Path
    repo_for_agent: str
    cleanup: Callable[[], None]
    source_repo: str = ""
    fingerprint: str = ""
    state_path: Path | None = None
    initialized: bool = False
    repair_retry_used: bool = False
    completed_turns: dict[tuple[int, str], _CompletedTurn] = field(default_factory=dict)
    turn_cwds: dict[tuple[int, str], Path] = field(default_factory=dict)
    repair_turns: dict[tuple[int, str], _RepairTurn] = field(default_factory=dict)
    no_correction_drafts: dict[tuple[int, str], str] = field(default_factory=dict)
    issue_fix: _IssueFix | None = None
    _run_lock: Any = field(default_factory=threading.RLock, repr=False, compare=False)
    _closed: bool = False


_LEASE_VERSION = 2


def _lease_file(f: Finding) -> Path:
    return f.fdir / ".resume-lease.json"


def _lease_atomic_write(path: Path, value: dict[str, Any]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_name(f".{path.name}.{os.getpid()}.{threading.get_ident()}.{secrets.token_hex(4)}")
    try:
        tmp.write_text(json.dumps(value, indent=2, sort_keys=True) + "\n")
        tmp.replace(path)
    finally:
        with contextlib.suppress(FileNotFoundError):
            tmp.unlink()


def _turn_result_file(cfg: ConfirmConfig, f: Finding, turn_no: int, role: str, text: str) -> Path:
    log = f.fdir / f"turn{turn_no:02d}_{role}.log"
    result = log.with_name(f"{log.stem}.last-message.txt") if cfg.adapter.stem == "codex" else log
    if result.is_file() and result.read_text(errors="replace") == text:
        return result
    # Unit embedders may replace the adapter primitive without creating its
    # normal result file. Keep one uniform durable result in that case.
    result = f.fdir / f"turn{turn_no:02d}_{role}.accepted.txt"
    result.write_text(text)
    return result


def _persist_lease(cfg: ConfirmConfig, f: Finding, lease: _FindingLease) -> None:
    if not resumelib.enabled():
        return
    completed: list[dict[str, Any]] = []
    for (turn_no, role), item in sorted(lease.completed_turns.items()):
        result_path = item.result_path or _turn_result_file(cfg, f, turn_no, role, item.text)
        try:
            relative = result_path.absolute().relative_to(f.fdir.absolute())
        except ValueError as exc:
            raise ConfirmationFailed(f"{f.id}: completed turn result escapes its finding directory") from exc
        body = result_path.read_bytes()
        digest = hashlib.sha256(body).hexdigest()
        completed.append(
            {
                "turn": turn_no,
                "role": role,
                "prompt_digest": item.prompt_digest,
                "cwd": item.cwd,
                "verdict": item.verdict,
                "result": relative.as_posix(),
                "result_digest": digest,
            }
        )
    repair_turns = [
        {
            "previous_turn": previous_turn,
            "previous_role": previous_role,
            "turn": item.turn_no,
            "prompt": item.prompt,
            "original": item.original,
            "verdict": item.verdict,
            "disabled": item.disabled,
        }
        for (previous_turn, previous_role), item in sorted(lease.repair_turns.items())
    ]
    path = _lease_file(f)
    value = {
        "version": _LEASE_VERSION,
        "finding_id": f.id,
        "fingerprint": lease.fingerprint,
        "source_repo": lease.source_repo or (str(Path(cfg.repo_dir).absolute()) if cfg.repo_dir else ""),
        "repo_for_agent": lease.repo_for_agent,
        "worktree": bool(cfg.worktree and cfg.repo_dir),
        "initialized": lease.initialized,
        "repair_retry_used": lease.repair_retry_used,
        "completed_turns": completed,
        "turn_cwds": [
            {"turn": turn, "role": role, "path": str(path.absolute())}
            for (turn, role), path in sorted(lease.turn_cwds.items())
        ],
        "repair_turns": repair_turns,
        "no_correction_drafts": [
            {
                "previous_turn": previous_turn,
                "previous_role": previous_role,
                "draft_digest": draft_digest,
            }
            for (previous_turn, previous_role), draft_digest in sorted(lease.no_correction_drafts.items())
        ],
        "issue_fix": (
            None
            if lease.issue_fix is None
            else {
                "worker_turn": lease.issue_fix.worker_turn,
                "prompt": lease.issue_fix.prompt,
                "attempted": lease.issue_fix.attempted,
                "dropped": lease.issue_fix.dropped,
                "evidence": lease.issue_fix.evidence,
            }
        ),
    }
    _lease_atomic_write(path, value)
    lease.state_path = path


def _safe_retained_path(path: Path, root: Path, label: str) -> Path:
    if path.is_symlink():
        raise ConfirmationFailed(f"unsafe retained {label} symlink: {path}")
    try:
        path.resolve().relative_to(root.resolve())
    except (OSError, ValueError) as exc:
        raise ConfirmationFailed(f"retained {label} escapes {root}: {path}") from exc
    return path


def _load_lease(cfg: ConfirmConfig, f: Finding) -> _FindingLease:
    path = _lease_file(f)
    try:
        if path.is_symlink() or not path.is_file():
            raise ConfirmationFailed(f"{f.id}: missing safe Phase 4 resume checkpoint")
        value = json.loads(path.read_text())
    except (OSError, UnicodeError, json.JSONDecodeError) as exc:
        raise ConfirmationFailed(f"{f.id}: cannot read Phase 4 resume checkpoint: {exc}") from exc
    if not isinstance(value, dict) or value.get("version") != _LEASE_VERSION or value.get("finding_id") != f.id:
        raise ConfirmationFailed(f"{f.id}: invalid Phase 4 resume checkpoint")
    fingerprint = value.get("fingerprint")
    if not isinstance(fingerprint, str) or not _matches_verdict_fingerprint(cfg, f, fingerprint):
        raise ConfirmationFailed(f"{f.id}: Phase 4 inputs changed; pass --fresh-context to start over")

    source_repo = value.get("source_repo")
    repo_for_agent = value.get("repo_for_agent")
    retained_worktree = value.get("worktree")
    initialized = value.get("initialized")
    repair_retry_used = value.get("repair_retry_used")
    if (
        not isinstance(source_repo, str)
        or not isinstance(repo_for_agent, str)
        or not isinstance(retained_worktree, bool)
        or not isinstance(initialized, bool)
        or not isinstance(repair_retry_used, bool)
    ):
        raise ConfirmationFailed(f"{f.id}: invalid Phase 4 resume checkpoint fields")
    current_source = str(Path(cfg.repo_dir).absolute()) if cfg.repo_dir else ""
    if source_repo != current_source:
        raise ConfirmationFailed(f"{f.id}: retained source repository no longer matches")
    if retained_worktree != bool(cfg.worktree and cfg.repo_dir):
        raise ConfirmationFailed(f"{f.id}: retained worktree mode no longer matches")
    if retained_worktree:
        repo_path = _safe_retained_path(Path(repo_for_agent), f.fdir.absolute(), "worktree")
        probe = subprocess.run(
            ["git", "-C", str(repo_path), "rev-parse", "--is-inside-work-tree"],
            env=_dispatcher_git_env(repo_path),
            capture_output=True,
            text=True,
        )
        if probe.returncode != 0 or probe.stdout.strip() != "true":
            raise ConfirmationFailed(f"{f.id}: retained worktree is unavailable")
        cleanup = _retained_worktree_cleanup(Path(source_repo), repo_path, f.id)
    else:
        if repo_for_agent != current_source:
            raise ConfirmationFailed(f"{f.id}: retained repository no longer matches")

        def cleanup() -> None:
            return None

    lease = _FindingLease(
        f.fdir.absolute(),
        repo_for_agent,
        cleanup,
        source_repo=source_repo,
        fingerprint=fingerprint,
        state_path=path,
    )
    lease.initialized = initialized
    lease.repair_retry_used = repair_retry_used
    raw_cwds = value.get("turn_cwds", [])
    raw_completed = value.get("completed_turns", [])
    raw_repairs = value.get("repair_turns", [])
    raw_no_corrections = value.get("no_correction_drafts")
    if (
        not isinstance(raw_cwds, list)
        or not isinstance(raw_completed, list)
        or not isinstance(raw_repairs, list)
        or not isinstance(raw_no_corrections, list)
    ):
        raise ConfirmationFailed(f"{f.id}: invalid Phase 4 resume checkpoint lists")
    for item in raw_cwds:
        if not isinstance(item, dict):
            raise ConfirmationFailed(f"{f.id}: invalid retained turn cwd")
        turn = item.get("turn")
        role = item.get("role")
        raw_path = item.get("path")
        if (
            not isinstance(turn, int)
            or isinstance(turn, bool)
            or turn < 1
            or role not in {"A", "B", "A-repair"}
            or not isinstance(raw_path, str)
            or not raw_path
        ):
            raise ConfirmationFailed(f"{f.id}: invalid retained turn cwd")
        if (turn, role) in lease.turn_cwds:
            raise ConfirmationFailed(f"{f.id}: duplicate retained turn cwd")
        cwd = _safe_retained_path(Path(raw_path), f.fdir / ".agent-cwd", "turn cwd")
        if not cwd.is_dir():
            raise ConfirmationFailed(f"{f.id}: retained turn cwd is unavailable: {cwd}")
        lease.turn_cwds[(turn, role)] = cwd
    for item in raw_completed:
        if not isinstance(item, dict):
            raise ConfirmationFailed(f"{f.id}: invalid completed turn checkpoint")
        turn = item.get("turn")
        role = item.get("role")
        result = item.get("result")
        digest = item.get("result_digest")
        prompt_digest = item.get("prompt_digest")
        raw_cwd = item.get("cwd")
        verdict = item.get("verdict")
        if (
            not isinstance(turn, int)
            or isinstance(turn, bool)
            or turn < 1
            or role not in {"A", "B", "A-repair"}
            or not isinstance(result, str)
            or not result
            or not isinstance(digest, str)
            or re.fullmatch(r"[0-9a-f]{64}", digest) is None
            or not isinstance(prompt_digest, str)
            or re.fullmatch(r"[0-9a-f]{64}", prompt_digest) is None
            or not isinstance(raw_cwd, str)
            or verdict not in CANON
        ):
            raise ConfirmationFailed(f"{f.id}: invalid completed turn checkpoint")
        key = (turn, role)
        if (
            key in lease.completed_turns
            or key not in lease.turn_cwds
            or str(lease.turn_cwds[key].absolute()) != raw_cwd
        ):
            raise ConfirmationFailed(f"{f.id}: completed turn checkpoint does not match its retained cwd")
        result_path = _safe_retained_path(f.fdir / result, f.fdir, "turn result")
        try:
            body = result_path.read_bytes()
        except OSError as exc:
            raise ConfirmationFailed(f"{f.id}: retained turn result is unavailable: {result_path}") from exc
        if hashlib.sha256(body).hexdigest() != digest:
            raise ConfirmationFailed(f"{f.id}: retained turn result changed: {result_path}")
        text = body.decode(errors="replace")
        lease.completed_turns[(turn, role)] = _CompletedTurn(
            prompt_digest,
            raw_cwd,
            verdict,
            text,
            result_path,
            digest,
        )
    for item in raw_no_corrections:
        if not isinstance(item, dict):
            raise ConfirmationFailed(f"{f.id}: invalid no-correction draft checkpoint")
        previous_turn = item.get("previous_turn")
        previous_role = item.get("previous_role")
        draft_digest = item.get("draft_digest")
        if (
            not isinstance(previous_turn, int)
            or isinstance(previous_turn, bool)
            or previous_turn < 1
            or previous_role not in {"A", "B"}
            or not isinstance(draft_digest, str)
            or re.fullmatch(r"[0-9a-f]{64}", draft_digest) is None
        ):
            raise ConfirmationFailed(f"{f.id}: invalid no-correction draft checkpoint")
        key = (previous_turn, previous_role)
        completed = lease.completed_turns.get(key)
        if key in lease.no_correction_drafts:
            raise ConfirmationFailed(f"{f.id}: duplicate no-correction draft checkpoint")
        if completed is None or completed.verdict != "PENDING REPAIR":
            raise ConfirmationFailed(
                f"{f.id}: no-correction draft checkpoint is not bound to a completed PENDING REPAIR turn"
            )
        lease.no_correction_drafts[key] = draft_digest
    for item in raw_repairs:
        if not isinstance(item, dict):
            raise ConfirmationFailed(f"{f.id}: invalid repair-turn checkpoint")
        previous_turn = item.get("previous_turn")
        previous_role = item.get("previous_role")
        turn = item.get("turn")
        prompt = item.get("prompt")
        original = item.get("original")
        verdict = item.get("verdict")
        disabled = item.get("disabled")
        if (
            not isinstance(previous_turn, int)
            or isinstance(previous_turn, bool)
            or previous_turn < 1
            or previous_role not in {"A", "B"}
            or not isinstance(turn, int)
            or isinstance(turn, bool)
            or turn < 1
            or not isinstance(prompt, str)
            or not prompt
            or (original is not None and not isinstance(original, str))
            or (verdict is not None and verdict not in CANON)
            or not isinstance(disabled, bool)
        ):
            raise ConfirmationFailed(f"{f.id}: invalid repair-turn checkpoint")
        repair_key = (previous_turn, previous_role)
        if repair_key in lease.repair_turns or repair_key in lease.no_correction_drafts:
            raise ConfirmationFailed(f"{f.id}: duplicate repair-turn checkpoint")
        lease.repair_turns[repair_key] = _RepairTurn(
            turn,
            prompt,
            original,
            verdict,
            disabled,
        )
    raw_issue_fix = value.get("issue_fix")
    if raw_issue_fix is not None:
        worker_turn = raw_issue_fix.get("worker_turn") if isinstance(raw_issue_fix, dict) else None
        evidence = raw_issue_fix.get("evidence") if isinstance(raw_issue_fix, dict) else None
        if (
            not isinstance(raw_issue_fix, dict)
            or not isinstance(worker_turn, int)
            or isinstance(worker_turn, bool)
            or (worker_turn, "A") not in lease.completed_turns
            or not isinstance(raw_issue_fix.get("prompt"), (str, type(None)))
            or not isinstance(raw_issue_fix.get("attempted"), bool)
            or not isinstance(raw_issue_fix.get("dropped"), (str, type(None)))
            or (
                evidence is not None
                and (
                    not isinstance(evidence, dict)
                    or any(
                        not isinstance(name, str)
                        or not _is_repro_name(f, name)
                        or not isinstance(digest, str)
                        or re.fullmatch(r"[0-9a-f]{64}", digest) is None
                        for name, digest in evidence.items()
                    )
                )
            )
        ):
            raise ConfirmationFailed(f"{f.id}: invalid issue-proposal correction checkpoint")
        lease.issue_fix = _IssueFix(
            worker_turn,
            raw_issue_fix["prompt"],
            raw_issue_fix["attempted"],
            raw_issue_fix["dropped"],
            evidence,
        )
    return lease


def _remove_lease_state(lease: _FindingLease) -> None:
    path = lease.state_path
    if path is not None:
        with contextlib.suppress(FileNotFoundError):
            path.unlink()


def _discard_persisted_lease(cfg: ConfirmConfig, f: Finding) -> None:
    path = _lease_file(f)
    if not path.exists() and not path.is_symlink():
        return
    try:
        lease = _load_lease(cfg, f)
        lease.cleanup()
    except Exception as exc:
        _log(f"  WARNING: {f.id}: could not clean stale resume lease ({exc})")
    finally:
        with contextlib.suppress(FileNotFoundError):
            path.unlink()


@dataclass
class ConfirmConfig:
    name: str
    ws: Workspace
    adapter: Path
    repo_dir: str = ""
    max_parallel: int = 4
    claude_alias: str = "claude"
    worktree: bool = True
    dry_run: bool = False
    prompt_extra: str = ""  # target's .prompt-extra.md, appended to every agent prompt
    resume_prompt_extra: str = ""  # latest guidance, manual continuation only
    # New controls stay after the original fields to preserve positional callers.
    # None = no Specular override; "" = explicit reset to the CLI default.
    model: str | None = None
    effort: str | None = None
    debate: bool = False
    rounds: int = 5
    max_turns: str = "0"
    policy_retries: int = DEFAULT_POLICY_RETRIES
    transient_resumes: int = DEFAULT_TRANSIENT_RESUMES
    # Internal repair-loop mode. The round scopes evidence/RR selection; the
    # durable token identifies the exact Phase-3 result for idempotent retries.
    # Initial Phase 4 leaves both unset and retains its existing behavior.
    repair_round: int | None = None
    repair_token: str | None = None
    # Repair mode confirms again only the violations a repair can have changed
    # (see ``_keeps_repair_verdict``). True confirms every current violation.
    reconfirm_all: bool = False
    # --confirm-first: ``scenarios_only`` confirms the Phase 1 Scenarios before
    # any model exists; ``after_scenarios`` confirms model checking against the
    # sealed Scenario results (confirm_first.py).
    scenarios_only: bool = False
    after_scenarios: bool = False
    # Codex config profile (`codex exec -p NAME`); None = the base Codex config.
    codex_profile: str | None = None
    # Runtime-only cursors survive this config's automatic rc75 retries. They
    # are deliberately absent from candidate/verdict fingerprints and disk.
    _policy_states: dict[tuple[str, ...], tuple[str, PolicyRetryState]] = field(
        default_factory=dict,
        init=False,
        repr=False,
        compare=False,
    )
    _policy_states_lock: Any = field(default_factory=threading.Lock, init=False, repr=False, compare=False)
    _finding_leases: dict[str, _FindingLease] = field(default_factory=dict, init=False, repr=False, compare=False)
    _finding_lease_pending: dict[str, threading.Event] = field(
        default_factory=dict, init=False, repr=False, compare=False
    )
    _finding_leases_lock: Any = field(default_factory=threading.Lock, init=False, repr=False, compare=False)

    def policy_state(self, key: tuple[str, ...], prompt: str) -> PolicyRetryState:
        """Return the cursor for one stable logical turn in this target run."""
        prompt_digest = hashlib.sha256(prompt.encode()).hexdigest()
        with self._policy_states_lock:
            entry = self._policy_states.get(key)
            if entry is None or entry[0] != prompt_digest:
                state = PolicyRetryState()
                self._policy_states[key] = (prompt_digest, state)
                return state
            return entry[1]

    def clear_policy_states(self, prefix: tuple[str, ...] = ()) -> None:
        """Discard terminal cursors, optionally below one logical-key prefix."""
        with self._policy_states_lock:
            if not prefix:
                self._policy_states.clear()
                return
            for key in [key for key in self._policy_states if key[: len(prefix)] == prefix]:
                del self._policy_states[key]

    def acquire_finding_lease(self, f: Finding) -> _FindingLease:
        """Reuse one finding's worktree and completed turns during rc75 replay."""
        finding_dir = f.fdir.absolute()
        creator = False
        try:
            while True:
                with self._finding_leases_lock:
                    existing = self._finding_leases.get(f.id)
                    if existing is not None:
                        if existing.finding_dir != finding_dir:
                            raise ConfirmationFailed(f"{f.id}: retry lease belongs to a different finding directory")
                        return existing
                    pending = self._finding_lease_pending.get(f.id)
                    if pending is None:
                        pending = threading.Event()
                        self._finding_lease_pending[f.id] = pending
                        creator = True
                if creator:
                    break
                pending.wait()

            resume_prefix = ("confirm", self.name, "finding", f.id)
            if resumelib.has_prefix(resume_prefix) and not resumelib.fresh_mode():
                candidate = _load_lease(self, f)
            else:
                candidate = _new_finding_lease(self, f)
            with self._finding_leases_lock:
                self._finding_leases[f.id] = candidate
            return candidate
        finally:
            if creator:
                with self._finding_leases_lock:
                    pending = self._finding_lease_pending.pop(f.id, None)
                if pending is not None:
                    pending.set()

    def release_finding_lease(
        self,
        finding_id: str,
        *,
        force: bool = False,
        retain_worktree: bool = False,
    ) -> None:
        """Release runtime-only state, optionally retaining the evidence worktree."""
        with self._finding_leases_lock:
            lease = self._finding_leases.pop(finding_id, None)
        if lease is None:
            return
        with lease._run_lock:
            if lease._closed:
                return
            lease._closed = True
            if not force and resumelib.has_prefix(("confirm", self.name, "finding", finding_id)):
                return
            lease.completed_turns.clear()
            lease.turn_cwds.clear()
            lease.repair_turns.clear()
            lease.no_correction_drafts.clear()
            lease.issue_fix = None
            if not retain_worktree:
                try:
                    lease.cleanup()
                except BaseException as exc:
                    message = f"  WARNING: {finding_id}: retry-lease cleanup failed ({exc})"
                    try:
                        _log(message)
                    except OSError:
                        print(message, flush=True)
            _remove_lease_state(lease)

    def clear_retry_runtime(self) -> None:
        """Release every lease/cursor when no immediate reactive replay follows."""
        with self._finding_leases_lock:
            finding_ids = list(self._finding_leases)
        for finding_id in finding_ids:
            self.release_finding_lease(finding_id)
        self.clear_policy_states()


@dataclass
class Outcome:
    finding: Finding
    status: str
    consensus: bool
    rounds: int
    body: str  # initial A evidence plus any later A defenses
    rr: str | None = None  # assigned RR-NNN when status is PENDING REPAIR
    bug_no: int = 0  # 1-based index in confirmed-bugs.md (the "## Entry N:" number)
    # Normalized phase return code for an INCOMPLETE outcome: 75 means the
    # scheduler may retry after rate limiting; 1 means a permanent/format/infra
    # failure. Canonical outcomes leave this at zero.
    failure_code: int = 0
    fingerprint: str | None = None  # Identity inspected by the worker; retained across later saves.


# ── prompt builders ──────────────────────────────────────────────────────────


def _context(cfg: ConfirmConfig, f: Finding, repo_for_agent: str) -> str:
    wd = cfg.ws.work_dir(cfg.name).absolute()
    return render(
        "confirmation/context",
        finding_json=json.dumps(f.data, indent=2, ensure_ascii=False),
        repo=repo_for_agent,
        spec_dir=str(wd / "spec"),
        repro_dir=str(wd / "repro"),
        fdir=str(f.fdir.absolute()),
        finding_id=f.id,
        bug_confirmation_skill=prompt_skill_ids("bug-confirmation"),
        repair_context=f.repair_context,
    )


def _worker_notes(cfg: ConfirmConfig, f: Finding) -> str:
    """Read-only working-notes pointer for one finding's confirmation turns."""
    return worker_notes_section(cfg.ws.work_dir(cfg.name).absolute(), f.fdir.absolute())


def _worker_notes_identity() -> dict[str, str]:
    """Verdict-fingerprint entry for the worker notes guidance.

    Empty when notes are off, so SPECULAR_NOTES=off keeps pre-notes fingerprints.
    """
    identity = worker_notes_identity()
    return {"notes": identity} if identity else {}


def _rules_identity() -> dict[str, str]:
    """Verdict-fingerprint entry for the pinned rules every turn prompt carries.

    Empty when rules are off, so SPECULAR_RULES=off keeps pre-rules fingerprints.
    """
    identity = rules_identity()
    return {"rules": identity} if identity else {}


def prompt_reproduce(cfg: ConfirmConfig, f: Finding, repo: str) -> str:
    return (
        render(
            "confirmation/reproduce",
            finding_id=f.id,
            canon=" / ".join(CANON),
            fdir=str(f.fdir.absolute()),
            work_dir=str(cfg.ws.work_dir(cfg.name).absolute()),
            context=_context(cfg, f, repo),
        )
        + _worker_notes(cfg, f)
        + cfg.prompt_extra
    )


def prompt_issue_fix(cfg: ConfirmConfig, f: Finding, status: str, error: str) -> str:
    """A continuation of the worker's own session; its context is already there."""
    return render(
        "confirmation/issue-fix",
        finding_id=f.id,
        status=status,
        error=error,
        proposal=str((f.fdir / "issue.json").absolute()),
        work_dir=str(cfg.ws.work_dir(cfg.name).absolute()),
    )


def prompt_challenge(cfg: ConfirmConfig, f: Finding, repo: str, debate: str) -> str:
    return (
        render(
            "confirmation/challenge",
            finding_id=f.id,
            canon=" / ".join(CANON),
            debate=debate,
            context=_context(cfg, f, repo),
        )
        + _worker_notes(cfg, f)
        + cfg.prompt_extra
    )


def prompt_defend(cfg: ConfirmConfig, f: Finding, repo: str, debate: str) -> str:
    return (
        render(
            "confirmation/defend",
            finding_id=f.id,
            canon=" / ".join(CANON),
            debate=debate,
            fdir=str(f.fdir.absolute()),
            context=_context(cfg, f, repo),
        )
        + _worker_notes(cfg, f)
        + cfg.prompt_extra
    )


def prompt_repair_draft_retry(
    cfg: ConfirmConfig,
    f: Finding,
    repo: str,
    warning: str,
    previous_log: Path,
) -> str:
    return (
        render(
            "confirmation/repair-draft-retry",
            finding_id=f.id,
            fdir=str(f.fdir.absolute()),
            draft=str((f.fdir / "repair-request.body.md").absolute()),
            previous_log=str(previous_log.absolute()),
            warning=warning,
            context=_context(cfg, f, repo),
        )
        + cfg.prompt_extra
    )


# ── one debate turn (blocking, via the shared phaselib primitive) ────────────


def _turn_prompt_digest(prompt: str) -> str:
    """Identify a turn prompt the same way in every process, so an attach can reuse it."""
    return hashlib.sha256(stable_skill_refs(prompt).encode()).hexdigest()


def run_turn(
    cfg: ConfirmConfig,
    f: Finding,
    role: str,
    turn_no: int,
    prompt: str,
    *,
    cwd: str | Path | None = None,
    lease: _FindingLease | None = None,
    resume_from: Path | None = None,
) -> tuple[str | None, str]:
    """Run one agent turn synchronously; return (verdict, response text).

    Raises :class:`RateLimited` on adapter exit 75 — the turn is never silently
    downgraded to a terminal verdict; the caller records an uncached INCOMPLETE
    outcome and returns 75 after writing the partial report so the scheduler retries.
    ``resume_from`` continues an earlier turn's exact native session."""
    prompt_file = f.fdir / f"turn{turn_no:02d}_{role}.prompt.md"
    log = f.fdir / f"turn{turn_no:02d}_{role}.log"
    if cfg.dry_run:
        _log(f"    [{f.id}] [DRY] turn {turn_no} {role} → {log.name}")
        return ("REPRODUCED" if role == "A" and turn_no == 1 else None), ""
    turn_key = (turn_no, role)
    resume_logical = ("confirm", cfg.name, "finding", f.id, str(turn_no), role)
    prompt_digest = _turn_prompt_digest(prompt)
    turn_cwd = str(Path(cwd).absolute()) if cwd is not None else None
    if lease is not None:
        completed = lease.completed_turns.get(turn_key)
        if completed is not None:
            if completed.prompt_digest != prompt_digest or completed.cwd != turn_cwd:
                raise ConfirmationFailed(f"{f.id} turn {turn_no} {role}: retry lease no longer matches the turn")
            _log(f"    [{f.id}] turn {turn_no} {role}: completed before rate limit — reuse")
            return completed.verdict, completed.text

    state_key = ("finding", f.id, str(turn_no), role)
    policy_state = cfg.policy_state(state_key, prompt)
    if lease is not None:
        _persist_lease(cfg, f, lease)
    rc, text = run_agent_blocking(
        cfg.adapter,
        prompt,
        prompt_file,
        log,
        phase_key=PHASE_KEY,
        work_dir=cfg.ws.work_dir(cfg.name).absolute(),
        gate_work_dir=f.fdir.absolute(),
        cwd=cwd,
        claude_alias=cfg.claude_alias,
        max_turns=cfg.max_turns,
        model=cfg.model,
        effort=cfg.effort,
        codex_profile=cfg.codex_profile,
        policy_retries=cfg.policy_retries,
        transient_resumes=cfg.transient_resumes,
        policy_state=policy_state,
        resume_logical=resume_logical,
        resume_phase=PHASE_KEY,
        resume_target=cfg.name,
        resume_kind="finding-turn",
        resume_finding_id=f.id,
        manual_prompt_extra=cfg.resume_prompt_extra,
        resume_from=resume_from,
    )
    if rc == 75:
        raise RateLimited(f"{f.id} turn {turn_no} {role}")
    if rc != 0:
        raise ConfirmationFailed(f"{f.id} turn {turn_no} {role}: adapter exited {rc}")
    if not text.strip():
        raise InvalidAgentOutput(f"{f.id} turn {turn_no} {role}: empty agent output")
    verdict = parse_verdict(text)
    return verdict, text


def _accept_turn(
    cfg: ConfirmConfig,
    f: Finding,
    role: str,
    turn_no: int,
    prompt: str,
    cwd: str | Path | None,
    lease: _FindingLease,
    verdict: str | None,
    text: str,
) -> None:
    """Commit a semantically accepted turn before making it non-resumable."""
    turn_cwd = str(Path(cwd).absolute()) if cwd is not None else None
    result_path = _turn_result_file(cfg, f, turn_no, role, text)
    digest = hashlib.sha256(result_path.read_bytes()).hexdigest()
    lease.completed_turns[(turn_no, role)] = _CompletedTurn(
        _turn_prompt_digest(prompt),
        turn_cwd,
        verdict,
        text,
        result_path,
        digest,
    )
    _persist_lease(cfg, f, lease)
    cfg.clear_policy_states(("finding", f.id, str(turn_no), role))


def _fresh_turn_cwd(f: Finding, role: str, turn_no: int, lease: _FindingLease | None = None) -> Path:
    """Create a trusted per-turn cwd outside the untrusted source checkout.

    Agent prompts carry the absolute source-repo path. Keeping adapter startup
    here prevents repository-owned Codex/Claude hooks or sandbox config from
    executing before the agent can inspect them as data.
    """
    root = f.fdir.absolute() / ".agent-cwd"
    if root.is_symlink() or (root.exists() and not root.is_dir()):
        root.unlink()
    root.mkdir(parents=True, exist_ok=True)
    cwd = root / f"turn{turn_no:02d}_{role}"
    turn_key = (turn_no, role)
    if lease is not None and turn_key in lease.turn_cwds:
        expected = lease.turn_cwds[turn_key]
        if expected != cwd or cwd.is_symlink() or not cwd.is_dir():
            raise ConfirmationFailed(f"{f.id}: retained cwd for turn {turn_no} {role} is no longer safe")
        return cwd
    if cwd.is_symlink():
        cwd.unlink()
    elif cwd.exists():
        shutil.rmtree(cwd)
    cwd.mkdir(parents=True)
    try:
        subprocess.run(
            ["git", "init", "--quiet", str(cwd)],
            env=_dispatcher_git_env(cwd),
            check=True,
            capture_output=True,
            text=True,
        )
    except (OSError, subprocess.CalledProcessError) as exc:
        raise ConfirmationFailed(f"{f.id}: could not create trusted per-turn cwd: {exc}") from exc
    if lease is not None:
        lease.turn_cwds[turn_key] = cwd
    return cwd


def _consolidate_cwd(work_dir: Path, *, fresh: bool) -> Path:
    """Return the stable, dispatcher-owned cwd for the consolidate agent."""
    cwd = work_dir.absolute() / ".consolidate-cwd"
    if fresh:
        if cwd.is_symlink():
            cwd.unlink()
        elif cwd.is_dir():
            shutil.rmtree(cwd)
        elif cwd.exists():
            cwd.unlink()
        cwd.mkdir(parents=True)
        try:
            subprocess.run(
                ["git", "init", "--quiet", str(cwd)],
                env=_dispatcher_git_env(cwd),
                check=True,
                capture_output=True,
                text=True,
            )
        except (OSError, subprocess.CalledProcessError) as exc:
            raise ConsolidateFailed(f"could not create trusted consolidate cwd: {exc}") from exc

    git_dir = cwd / ".git"
    if cwd.is_symlink() or not cwd.is_dir() or git_dir.is_symlink() or not git_dir.is_dir():
        raise ConsolidateFailed("consolidate cwd is not safe")
    try:
        probe = subprocess.run(
            ["git", "-C", str(cwd), "rev-parse", "--show-toplevel", "--absolute-git-dir"],
            env=_dispatcher_git_env(cwd),
            check=True,
            capture_output=True,
            text=True,
        )
    except (OSError, subprocess.CalledProcessError) as exc:
        raise ConsolidateFailed(f"could not validate retained consolidate cwd: {exc}") from exc
    paths = probe.stdout.splitlines()
    if len(paths) != 2 or Path(paths[0]).resolve() != cwd.resolve() or Path(paths[1]).resolve() != git_dir.resolve():
        raise ConsolidateFailed("consolidate cwd is not safe")
    return cwd


# ── per-finding git worktree (build isolation) ───────────────────────────────


def _retained_worktree_cleanup(root: Path, wt: Path, finding_id: str) -> Callable[[], None]:
    git_env = _dispatcher_git_env(root)

    def cleanup() -> None:
        result = subprocess.run(
            ["git", "-C", str(root), "worktree", "remove", "--force", str(wt)],
            env=git_env,
            capture_output=True,
            text=True,
        )
        if result.returncode == 0:
            return
        subprocess.run(["git", "-C", str(root), "worktree", "prune"], env=git_env, capture_output=True)
        message = f"{finding_id}: could not remove isolated worktree (left on disk): {result.stderr.strip()[:200]}"
        try:
            _log(f"  WARNING: {message}")
        except OSError:
            print(f"  WARNING: {message}", flush=True)

    return cleanup


def setup_repo(cfg: ConfirmConfig, f: Finding) -> tuple[str, Callable[[], None]]:
    """Return (repo_path_for_agent, cleanup). With worktree (default) each finding
    gets its own detached worktree so parallel builds and source patches do not
    collide. If isolation was requested, never fall back to the shared source
    checkout: a valid Level-3 reproduction may modify it."""
    repo = str(Path(cfg.repo_dir).absolute()) if cfg.repo_dir else ""
    if not cfg.worktree or cfg.dry_run or not repo:
        return repo, lambda: None
    try:
        return _setup_worktree(cfg, f, repo)
    except ConfirmationFailed:
        raise
    except Exception as exc:
        raise ConfirmationFailed(f"{f.id}: worktree isolation failed: {exc}") from exc


def _new_finding_lease(cfg: ConfirmConfig, f: Finding) -> _FindingLease:
    fingerprint = _verdict_fingerprint(cfg, f)
    repo, cleanup = setup_repo(cfg, f)
    try:
        if fingerprint != _verdict_fingerprint(cfg, f):
            raise ConfirmationFailed(f"{f.id}: inputs changed while preparing the confirmation snapshot; retry")
    except BaseException:
        cleanup()
        raise
    return _FindingLease(
        f.fdir.absolute(),
        repo,
        cleanup,
        source_repo=str(Path(cfg.repo_dir).absolute()) if cfg.repo_dir else "",
        fingerprint=fingerprint,
        state_path=_lease_file(f),
    )


def _nested_worktree_names(path: Path) -> bytes | None:
    """List a nested checkout's working files, or None for a plain directory."""
    marker = path / ".git"
    try:
        marker_mode = marker.lstat().st_mode
    except FileNotFoundError:
        return None
    except OSError as exc:
        raise ConfirmationFailed(f"cannot inspect nested Git checkout marker {marker}: {exc}") from exc
    if not (stat.S_ISDIR(marker_mode) or stat.S_ISREG(marker_mode)):
        raise ConfirmationFailed(f"nested Git checkout has an unsafe .git entry: {marker}")
    git_env = _dispatcher_git_env(path)
    root_result = subprocess.run(
        ["git", "-C", str(path), "rev-parse", "--show-toplevel"],
        env=git_env,
        capture_output=True,
    )
    if root_result.returncode != 0:
        raise ConfirmationFailed(f"untracked directory is not a readable nested Git checkout: {path}")
    nested_root = Path(root_result.stdout.decode(errors="surrogateescape").strip()).resolve()
    if nested_root != path.resolve():
        raise ConfirmationFailed(f"untracked directory is not a nested Git checkout root: {path}")
    files = subprocess.run(
        ["git", "-C", str(path), "ls-files", "--cached", "--others", "--exclude-standard", "-z", "--", "."],
        env=git_env,
        capture_output=True,
    )
    if files.returncode != 0:
        raise ConfirmationFailed(f"could not inspect nested Git checkout: {path}")
    return files.stdout


def _visible_snapshot_path(root: Path, relative: Path) -> tuple[Path, os.stat_result] | None:
    """Return the first non-directory on a path, without following symlinks."""
    current = root
    visible = Path()
    for part in relative.parts:
        visible /= part
        current /= part
        try:
            entry_stat = current.lstat()
        except FileNotFoundError:
            return None
        except OSError as exc:
            raise ConfirmationFailed(f"cannot inspect untracked repository entry {current}: {exc}") from exc
        if stat.S_ISLNK(entry_stat.st_mode) or stat.S_ISREG(entry_stat.st_mode):
            return visible, entry_stat
        if not stat.S_ISDIR(entry_stat.st_mode):
            raise ConfirmationFailed(f"unsupported untracked repository entry: {current}")
    return (visible, entry_stat) if relative.parts else None


def _validate_snapshot_symlink(root: Path, relative: Path) -> None:
    source = root / relative
    try:
        raw_target = os.readlink(source)
    except OSError as exc:
        raise ConfirmationFailed(f"cannot read untracked repository symlink {source}: {exc}") from exc
    target = Path(raw_target)
    if target.is_absolute():
        raise ConfirmationFailed(f"untracked repository symlink escapes the isolated worktree: {source}")
    remaining = list(relative.parent.parts)
    for part in target.parts:
        if part in ("", "."):
            continue
        if part == "..":
            if not remaining:
                raise ConfirmationFailed(f"untracked repository symlink escapes the isolated worktree: {source}")
            remaining.pop()
        else:
            remaining.append(part)
    try:
        (source.parent / target).resolve(strict=False).relative_to(root.resolve())
    except (OSError, RuntimeError, ValueError) as exc:
        raise ConfirmationFailed(f"untracked repository symlink escapes the isolated worktree: {source}") from exc


def _untracked_snapshot_paths(root: Path, raw_names: bytes) -> list[Path]:
    """Expand untracked nested checkouts into the working files to snapshot."""
    paths: set[Path] = set()
    pending = [(Path(), raw_names)]
    expanded: set[Path] = set()
    while pending:
        prefix, names = pending.pop()
        for raw_name in (name for name in names.split(b"\0") if name):
            nested_relative = Path(os.fsdecode(raw_name))
            if not nested_relative.parts or nested_relative.is_absolute() or ".." in nested_relative.parts:
                raise ConfirmationFailed(f"unsafe untracked repository path: {nested_relative}")
            requested = prefix / nested_relative
            visible = _visible_snapshot_path(root, requested)
            if visible is None:
                # A nested tracked file may have been deleted. Its absence is
                # the desired snapshot state, so there is nothing to copy.
                continue
            relative, entry_stat = visible
            paths.add(relative)
            if stat.S_ISLNK(entry_stat.st_mode):
                _validate_snapshot_symlink(root, relative)
                continue
            if stat.S_ISREG(entry_stat.st_mode) or relative in expanded:
                continue
            nested_names = _nested_worktree_names(root / relative)
            if nested_names is not None:
                expanded.add(relative)
                pending.append((relative, nested_names))
    return sorted(paths, key=lambda path: os.fsencode(path.as_posix()))


def _snapshot_path_lstat(root: Path, relative: Path) -> os.stat_result:
    visible = _visible_snapshot_path(root, relative)
    if visible is None or visible[0] != relative:
        raise ConfirmationFailed(f"untracked repository entry changed while being snapshotted: {root / relative}")
    return visible[1]


def _safe_snapshot_destination(wt: Path, relative: Path) -> Path:
    current = wt
    for part in relative.parent.parts:
        current /= part
        try:
            entry_stat = current.lstat()
        except FileNotFoundError:
            current.mkdir()
            entry_stat = current.lstat()
        except OSError as exc:
            raise ConfirmationFailed(f"cannot inspect isolated worktree path {current}: {exc}") from exc
        if not stat.S_ISDIR(entry_stat.st_mode):
            raise ConfirmationFailed(f"untracked repository entry escapes the isolated worktree: {current}")
    return current / relative.name


def _copy_untracked_paths(root: Path, wt: Path, paths: list[Path]) -> None:
    directory_modes: list[tuple[Path, int]] = []
    for relative in paths:
        source = root / relative
        source_stat = _snapshot_path_lstat(root, relative)
        destination = _safe_snapshot_destination(wt, relative)
        if stat.S_ISLNK(source_stat.st_mode):
            _validate_snapshot_symlink(root, relative)
            if destination.exists() or destination.is_symlink():
                raise ConfirmationFailed(f"isolated worktree destination already exists: {destination}")
            destination.symlink_to(os.readlink(source))
        elif stat.S_ISDIR(source_stat.st_mode):
            try:
                destination_stat = destination.lstat()
            except FileNotFoundError:
                destination.mkdir()
            else:
                if not stat.S_ISDIR(destination_stat.st_mode):
                    raise ConfirmationFailed(f"isolated worktree destination is not a directory: {destination}")
            directory_modes.append((destination, stat.S_IMODE(source_stat.st_mode)))
        elif stat.S_ISREG(source_stat.st_mode):
            if destination.exists() or destination.is_symlink():
                raise ConfirmationFailed(f"isolated worktree destination already exists: {destination}")
            shutil.copy2(source, destination)
        else:
            raise ConfirmationFailed(f"unsupported untracked repository entry: {source}")
    for destination, mode in reversed(directory_modes):
        destination_stat = destination.lstat()
        if not stat.S_ISDIR(destination_stat.st_mode):
            raise ConfirmationFailed(f"isolated worktree directory changed while being copied: {destination}")
        os.chmod(destination, mode, follow_symlinks=False)


def _setup_worktree(cfg: ConfirmConfig, f: Finding, repo: str) -> tuple[str, Callable[[], None]]:
    """Per-finding detached git worktree with the launch dir's local changes copied
    in. Raises on any failure; the finding then remains uncached and retryable."""
    git_env = _dispatcher_git_env(repo)
    probe = subprocess.run(
        ["git", "-C", repo, "rev-parse", "--is-inside-work-tree"],
        env=git_env,
        capture_output=True,
        text=True,
    )
    if probe.returncode != 0 or probe.stdout.strip() != "true":
        raise ConfirmationFailed(f"{f.id}: worktree isolation requested but {repo!r} is not a git checkout")
    root_result = subprocess.run(
        ["git", "-C", repo, "rev-parse", "--show-toplevel"], env=git_env, capture_output=True, text=True
    )
    if root_result.returncode != 0:
        raise ConfirmationFailed(f"{f.id}: could not resolve repository root: {root_result.stderr.strip()}")
    root = Path(root_result.stdout.strip()).resolve()
    status_cmd = ["git", "-C", str(root), "status", "--porcelain", "--untracked-files=all"]
    pathspec = ["--", "."]
    try:
        output_rel = cfg.ws.work_dir(cfg.name).resolve().relative_to(root)
    except ValueError:
        output_rel = None
    if output_rel is not None and output_rel.parts:
        # Ignore only this dispatcher's own output. Every other tracked or
        # untracked change is copied into the isolated worktree below.
        rel = output_rel.as_posix()
        pathspec += [f":(exclude){rel}", f":(exclude){rel}/**"]
    status_cmd += pathspec
    dirty = subprocess.run(status_cmd, env=git_env, capture_output=True, text=True)
    if dirty.returncode != 0:
        raise ConfirmationFailed(f"{f.id}: could not inspect repository state: {dirty.stderr.strip()}")
    patch = subprocess.run(
        ["git", "-C", str(root), "diff", "--binary", "HEAD", *pathspec], env=git_env, capture_output=True
    )
    untracked = subprocess.run(
        ["git", "-C", str(root), "ls-files", "--others", "--exclude-standard", "-z", *pathspec],
        env=git_env,
        capture_output=True,
    )
    if patch.returncode != 0 or untracked.returncode != 0:
        raise ConfirmationFailed(f"{f.id}: could not snapshot local repository changes")
    untracked_paths = _untracked_snapshot_paths(root, untracked.stdout)
    base_wt = f.fdir.absolute() / "worktree"
    try:
        base_wt.parent.resolve().relative_to(cfg.ws.work_dir(cfg.name).resolve())
    except ValueError as exc:
        raise ConfirmationFailed(f"{f.id}: worktree destination escapes the confirmation output") from exc
    wt = _prepare_worktree_destination(root, git_env, base_wt, f)

    try:
        subprocess.run(
            ["git", "-C", str(root), "worktree", "add", "--detach", "--force", str(wt)],
            env=git_env,
            check=True,
            capture_output=True,
            text=True,
        )
    except subprocess.CalledProcessError as e:
        raise ConfirmationFailed(f"{f.id}: worktree isolation failed: {e.stderr.strip()[:200]}") from e

    try:
        if patch.stdout:
            applied = subprocess.run(
                ["git", "-C", str(wt), "apply", "--binary", "-"],
                env=git_env,
                input=patch.stdout,
                capture_output=True,
            )
            if applied.returncode != 0:
                raise ConfirmationFailed(
                    f"{f.id}: could not apply tracked local changes to isolated worktree: "
                    f"{applied.stderr.decode(errors='replace').strip()[:200]}"
                )
        _copy_untracked_paths(root, wt, untracked_paths)
    except Exception:
        subprocess.run(
            ["git", "-C", str(root), "worktree", "remove", "--force", str(wt)],
            env=git_env,
            capture_output=True,
        )
        raise

    if dirty.stdout.strip():
        _log(f"  [{f.id}] copied tracked/untracked local changes into isolated worktree")

    return str(wt), _retained_worktree_cleanup(root, wt, f.id)


def _worktree_candidates(base: Path) -> list[Path]:
    deterministic = [base, *(base.with_name(f"{base.name}-{index}") for index in range(1, 5))]
    randomised = [
        base.with_name(f"{base.name}-{os.getpid()}-{threading.get_ident()}-{secrets.token_hex(4)}") for _ in range(8)
    ]
    return deterministic + randomised


def _remove_stale_worktree(root: Path, git_env: dict[str, str] | None, wt: Path, f: Finding) -> OSError | None:
    if wt.is_symlink():
        raise ConfirmationFailed(f"{f.id}: refusing stale worktree symlink")
    # Target only this dispatcher-owned path. Avoid global `worktree prune`,
    # which can affect unrelated user worktrees.
    subprocess.run(
        ["git", "-C", str(root), "worktree", "remove", "--force", str(wt)],
        env=git_env,
        capture_output=True,
    )
    if not wt.exists():
        return None
    try:
        if wt.is_dir():
            shutil.rmtree(wt)
        else:
            wt.unlink()
    except OSError as exc:
        return exc
    return None


def _prepare_worktree_destination(root: Path, git_env: dict[str, str] | None, base_wt: Path, f: Finding) -> Path:
    base_wt.parent.mkdir(parents=True, exist_ok=True)
    candidates = _worktree_candidates(base_wt)
    failures: list[str] = []
    for index, wt in enumerate(candidates):
        failure = _remove_stale_worktree(root, git_env, wt, f)
        if failure is None:
            if index > 0:
                try:
                    _log(f"  WARNING: {f.id}: using alternate isolated worktree {wt} after stale cleanup failure")
                except OSError:
                    print(
                        f"  WARNING: {f.id}: using alternate isolated worktree {wt} after stale cleanup failure",
                        flush=True,
                    )
            return wt
        failures.append(f"{wt}: {failure}")
        next_wt = candidates[index + 1] if index + 1 < len(candidates) else None
        if next_wt is not None:
            message = f"{f.id}: could not remove stale isolated worktree {wt}: {failure}; trying {next_wt}"
            try:
                _log(f"  WARNING: {message}")
            except OSError:
                print(f"  WARNING: {message}", flush=True)
    raise ConfirmationFailed(
        f"{f.id}: could not prepare an isolated worktree after stale cleanup failures: {failures[0]}"
    )


# ── one finding: reproduce, then optional debate ─────────────────────────────


def _source_kind(f: Finding) -> str:
    source = str(f.data.get("source") or "").strip().lower().replace("_", "-")
    if source in {"model-checking", "mc"} or (not source and f.id.startswith("MC-")):
        return "model-checking"
    if source in {"code-review", "code review", "cr"} or (not source and f.id.startswith("CR-")):
        return "code-review"
    raise InvalidAgentOutput(f"{f.id}: unknown finding source {f.data.get('source')!r}")


def _validate_status_source(f: Finding, status: str) -> None:
    source = _source_kind(f)
    if status == "PENDING REPAIR" and source != "model-checking":
        raise InvalidAgentOutput(f"{f.id}: PENDING REPAIR is only valid for model-checking findings")
    if status == "DROPPED" and source != "code-review":
        raise InvalidAgentOutput(f"{f.id}: {status} is not a valid model-checking disposition")


def _without_verdict_lines(text: str) -> str:
    return "\n".join(line for line in text.splitlines() if not re.match(r"^\s*VERDICT\s*:", line, re.I)).strip()


def _repro_files(cfg: ConfirmConfig, f: Finding) -> list[Path]:
    # The prompts name `repro/test_bug<ID>_*` relative to the work dir; a worker
    # in its finding directory may resolve that path there instead.
    dirs = (cfg.ws.work_dir(cfg.name) / "repro", f.fdir / "repro")
    return [p for d in dirs for p in d.glob(f"test_bug{f.id}_*") if p.is_file()]


def _validate_turn_output(f: Finding, status: str | None, text: str) -> str:
    if status is None:
        raise InvalidAgentOutput(f"{f.id}: output has no canonical VERDICT")
    _validate_status_source(f, status)
    evidence = _without_verdict_lines(text)
    if len(evidence) < 20:
        raise InvalidAgentOutput(f"{f.id}: VERDICT has no substantive supporting evidence")
    return evidence


def _validate_final_artifacts(cfg: ConfirmConfig, f: Finding, status: str) -> None:
    _validate_status_source(f, status)
    if status == "REPRODUCED":
        repros = _repro_files(cfg, f)
        if not repros or any(p.stat().st_size == 0 for p in repros):
            raise InvalidAgentOutput(f"{f.id}: REPRODUCED requires a non-empty repro/test_bug{f.id}_* artifact")
    if status == "PENDING REPAIR":
        _read_repair_draft(cfg, f)


# A persistent issue proposal is reuse metadata for later runs, not confirmation
# evidence: an invalid one costs a future reanalysis, never this verdict.
ISSUE_FIX_ROLE = "A-issue"


def _issue_proposal_error(cfg: ConfirmConfig, f: Finding, status: str) -> str | None:
    """Return the validator error for a live verdict's worker proposal, if any."""
    work = cfg.ws.work_dir(cfg.name)
    proposal = f.fdir / "issue.json"
    if status not in CONFIRM or not (work / persistent_findings.CONTEXT).is_file():
        return None
    if not proposal.exists() and not proposal.is_symlink():
        return None
    source_kind = _source_kind(f)
    try:
        record = persistent_findings.validate_issue_proposal(work, proposal, source_kind=source_kind)
        if record["id"] != f.id:
            raise persistent_findings.FindingsError(f"proposal ID {record['id']!r} does not match finding ID {f.id!r}")
    except (OSError, ValueError, KeyError, TypeError) as exc:
        return " ".join(str(exc).split()) or type(exc).__name__
    return None


def _set_aside_issue_proposal(f: Finding) -> None:
    """Move an invalid proposal out of finalization's way, keeping it for diagnosis."""
    proposal = f.fdir / "issue.json"
    if not proposal.exists() and not proposal.is_symlink():
        return
    aside = f.fdir / persistent_findings.SET_ASIDE_PROPOSAL
    if aside.is_dir() and not aside.is_symlink():
        shutil.rmtree(aside)
    elif aside.exists() or aside.is_symlink():
        aside.unlink()
    os.replace(proposal, aside)


def _issue_proposal_note(error: str) -> str:
    return (
        "\n\n- **Persistence**: Not automatically reusable; the issue proposal failed validation "
        f"and was set aside as `{persistent_findings.SET_ASIDE_PROPOSAL}` ({error})."
    )


def _drop_issue_proposal(
    cfg: ConfirmConfig,
    f: Finding,
    status: str,
    error: str,
    lease: _FindingLease | None = None,
) -> str:
    """Keep the verdict, warn durably, and make the finding non-reusable."""
    message = (
        f"{f.id}: invalid persistent issue proposal ({error}); VERDICT {status} is kept, the proposal is set "
        f"aside as {persistent_findings.SET_ASIDE_PROPOSAL}, and this finding will not be reused automatically"
    )
    _log(f"  WARNING: {message}")
    with contextlib.suppress(OSError):
        timestamp = time.strftime("%Y-%m-%d %H:%M:%S UTC", time.gmtime())
        with (f.fdir / "error.txt").open("a", encoding="utf-8") as error_log:
            error_log.write(f"\n=== Warning at {timestamp} ===\n{message}\n")
    if lease is not None and lease.issue_fix is not None:
        # Record the decision before moving the file: a replay then never
        # mistakes the missing proposal for a valid absence.
        lease.issue_fix.dropped = error
        _persist_lease(cfg, f, lease)
    _set_aside_issue_proposal(f)
    return _issue_proposal_note(error)


_ISSUE_EVIDENCE_DIR = ".issue-fix-evidence"


def _is_repro_name(f: Finding, name: str) -> bool:
    return name.startswith(f"test_bug{f.id}_") and "/" not in name and "\\" not in name


def _remove_path(path: Path) -> None:
    if path.is_dir() and not path.is_symlink():
        shutil.rmtree(path)
    elif path.exists() or path.is_symlink():
        path.unlink()


def _snapshot_issue_evidence(cfg: ConfirmConfig, f: Finding) -> dict[str, str]:
    """Durably copy the judged reproduction evidence before a metadata-only turn."""
    root = f.fdir / _ISSUE_EVIDENCE_DIR
    staging = root.with_name(f"{root.name}.{secrets.token_hex(4)}.tmp")
    staging.mkdir()
    try:
        digests: dict[str, str] = {}
        for path in _repro_files(cfg, f):
            shutil.copy2(path, staging / path.name)
            digests[path.name] = hashlib.sha256((staging / path.name).read_bytes()).hexdigest()
        _remove_path(root)
        os.replace(staging, root)
    finally:
        if staging.exists():
            shutil.rmtree(staging)
    return digests


def _restore_issue_evidence(cfg: ConfirmConfig, f: Finding, digests: dict[str, str]) -> None:
    """Return reproduction evidence to exactly the judged snapshot.

    The snapshot lives in the agent-writable finding directory. Losing it is
    harmless while the evidence still matches the checkpoint digests; changed
    evidence without its retained copy fails closed before anything is touched.
    """
    repro_dir = cfg.ws.work_dir(cfg.name) / "repro"
    root = f.fdir / _ISSUE_EVIDENCE_DIR
    current = _repro_files(cfg, f)
    extra = [path for path in current if path.name not in digests]
    # Judged evidence is checked and restored where the worker wrote it.
    paths = {name: repro_dir / name for name in digests} | {p.name: p for p in current if p.name in digests}
    changed = [
        name
        for name, digest in sorted(digests.items())
        if not paths[name].is_file() or hashlib.sha256(paths[name].read_bytes()).hexdigest() != digest
    ]
    for name in changed:
        saved = root / name
        if (
            root.is_symlink()
            or saved.is_symlink()
            or not saved.is_file()
            or hashlib.sha256(saved.read_bytes()).hexdigest() != digests[name]
        ):
            raise ConfirmationFailed(
                f"{f.id}: reproduction evidence {paths[name]} changed after the verdict and its retained "
                f"snapshot {saved} is unavailable; rerun with --fresh-context"
            )
    for path in extra:
        path.unlink()
    for name in changed:
        path = paths[name]
        _remove_path(path)
        path.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(root / name, path)
    if extra or changed:
        _log(f"  WARNING: {f.id}: issue-proposal correction changed reproduction evidence; restored it")


def _close_issue_evidence(cfg: ConfirmConfig, f: Finding, lease: _FindingLease) -> None:
    """Forget the snapshot once the correction turn can no longer change evidence."""
    if lease.issue_fix is not None:
        lease.issue_fix.evidence = None
        _persist_lease(cfg, f, lease)
    _remove_path(f.fdir / _ISSUE_EVIDENCE_DIR)


def _settle_issue_proposal(
    cfg: ConfirmConfig,
    f: Finding,
    status: str,
    lease: _FindingLease,
    worker_turn: int,
) -> str:
    """Give an invalid proposal one correction in the worker's session, else drop it.

    Returns the report note for a dropped proposal ("" otherwise). Rate limits
    propagate so the replay continues the same correction turn; every other
    correction failure keeps the verdict.
    """
    fix = lease.issue_fix
    if fix is not None and fix.worker_turn != worker_turn:
        raise ConfirmationFailed(f"{f.id}: retained issue-proposal correction belongs to another turn")
    if fix is not None and fix.dropped is not None:
        _set_aside_issue_proposal(f)
        return _issue_proposal_note(fix.dropped)
    error = _issue_proposal_error(cfg, f, status)
    if error is None:
        if fix is not None:
            _close_issue_evidence(cfg, f, lease)
        return ""
    worker_log = f.fdir / f"turn{worker_turn:02d}_A.log"
    session = worker_log.with_suffix(".resume.json")
    worker_cwd = lease.turn_cwds.get((worker_turn, "A"))
    if fix is None:
        resumable = worker_cwd is not None and session.is_file() and not session.is_symlink()
        _log(
            f"  WARNING: {f.id}: invalid persistent issue proposal ({error}); "
            + ("asking the worker session to fix it once" if resumable else "the worker session cannot be resumed")
        )
        fix = _IssueFix(
            worker_turn,
            prompt_issue_fix(cfg, f, status, error) if resumable else None,
            evidence=_snapshot_issue_evidence(cfg, f) if resumable else None,
        )
        lease.issue_fix = fix
        _persist_lease(cfg, f, lease)
    if fix.prompt is not None and not fix.attempted:
        if fix.evidence is None:
            fix.evidence = _snapshot_issue_evidence(cfg, f)
            _persist_lease(cfg, f, lease)
        evidence = fix.evidence
        rate_limited: RateLimited | None = None
        try:
            run_turn(
                cfg,
                f,
                ISSUE_FIX_ROLE,
                worker_turn,
                fix.prompt,
                cwd=worker_cwd,
                lease=lease,
                resume_from=session,
            )
        except RateLimited as exc:
            rate_limited = exc
        except Exception as exc:
            _log(f"  WARNING: {f.id}: issue-proposal correction failed ({exc})")
        # Also on a rate limit; a crash is covered by the replay restore.
        try:
            _restore_issue_evidence(cfg, f, evidence)
        except Exception as exc:
            if rate_limited is None:
                raise
            # The replay restores again before any validation; keep the retryable status.
            _log(f"  WARNING: {f.id}: could not restore reproduction evidence yet ({exc})")
        if rate_limited is not None:
            raise rate_limited
        fix.attempted = True
        _close_issue_evidence(cfg, f, lease)
        cfg.clear_policy_states(("finding", f.id, str(worker_turn), ISSUE_FIX_ROLE))
        error = _issue_proposal_error(cfg, f, status)
        if error is None:
            _log(f"  [{f.id}] issue proposal corrected in the worker session")
            return ""
    return _drop_issue_proposal(cfg, f, status, error, lease)


def _repair_draft_warning(cfg: ConfirmConfig, f: Finding, draft: RepairDraft) -> str | None:
    """Return the legacy schema diagnostic without making it a gate."""
    try:
        _parse_repair_draft(draft.raw, cfg, f)
    except Exception as exc:
        return f"{f.id}: {exc or type(exc).__name__}"
    return None


def _restore_repair_draft(path: Path, body: str | None) -> None:
    """Restore the pre-correction draft state if the advisory turn damages it."""
    if path.is_symlink() or path.is_file():
        path.unlink()
    elif path.is_dir():
        shutil.rmtree(path)
    elif path.exists():
        path.unlink()
    if body is not None:
        path.write_text(body)


def _final_outcome(
    cfg: ConfirmConfig,
    f: Finding,
    status: str,
    consensus: bool,
    rounds: int,
    body: str,
    *,
    lease: _FindingLease,
    worker_turn: int,
) -> Outcome:
    _validate_final_artifacts(cfg, f, status)
    body += _settle_issue_proposal(cfg, f, status, lease, worker_turn)
    return Outcome(f, status, consensus, rounds, body)


def _compose_evidence(initial: str, defenses: list[str]) -> str:
    body = _without_verdict_lines(initial)
    additions = [_without_verdict_lines(text) for text in defenses]
    additions = [text for text in additions if text]
    if additions:
        body += "\n\n## Debate addendum\n\n" + "\n\n".join(additions)
    return body


def _debate_entry(f: Finding, role: str, turn_no: int, label: str, verdict: str | None) -> str:
    """One debate-index line: the verdict + a pointer to the turn's full log. The
    full agent output is NOT inlined — inlining every prior turn made the next
    turn's prompt exceed the agent's input limit (codex rejects >1 MiB); the
    agent reads the linked logs itself instead."""
    log = f.fdir / f"turn{turn_no:02d}_{role}.log"
    return f"\n## {label} — VERDICT: {verdict or '(none)'}\nFull turn log (read it for the full argument): {log}\n"


def run_finding(cfg: ConfirmConfig, f: Finding, *, _lease: _FindingLease | None = None) -> Outcome:
    if not f.id or set(f.id) - ID_CHARS or f.id in {".", ".."}:
        raise InvalidAgentOutput(f"unsafe finding id: {f.id!r}")
    f.fdir.mkdir(parents=True, exist_ok=True)
    repro_dir = cfg.ws.work_dir(cfg.name).absolute() / "repro"
    repro_dir.mkdir(parents=True, exist_ok=True)
    owned_lease = _lease is None
    lease = _new_finding_lease(cfg, f) if _lease is None else _lease
    if lease.finding_dir != f.fdir.absolute() or lease._closed:
        raise ConfirmationFailed(f"{f.id}: invalid retry lease")
    debate = f.fdir / "debate.md"
    lease._run_lock.acquire()
    try:
        with lease._run_lock:
            if not lease.initialized:
                # Fresh generations must create fresh artifacts. A reactive rc75
                # continuation keeps them, its exact worktree, and its cwd.
                # A scoped repair pass continues this finding's evidence. Keep
                # its prior reproduction artifacts available to the worker;
                # they may be reused or selectively updated, but must not be
                # erased merely because Phase 3 produced a new repair token.
                if cfg.repair_round is None:
                    for stale in _repro_files(cfg, f):
                        stale.unlink()
                rr_body = f.fdir / "repair-request.body.md"
                if rr_body.is_file():
                    rr_body.unlink()
                (f.fdir / persistent_findings.SET_ASIDE_PROPOSAL).unlink(missing_ok=True)
                for snapshot in (f.fdir / _ISSUE_EVIDENCE_DIR, *f.fdir.glob(f"{_ISSUE_EVIDENCE_DIR}.*.tmp")):
                    _remove_path(snapshot)
                lease.initialized = True
            if lease.issue_fix is not None and lease.issue_fix.evidence is not None:
                # Before any replayed validation: an interrupted metadata turn
                # must not leave changed evidence behind for this verdict.
                _restore_issue_evidence(cfg, f, lease.issue_fix.evidence)
            repo_for_agent = lease.repo_for_agent
            turn = 1

            def prepare_pending(previous_turn: int, previous_role: str = "A") -> int:
                """Reuse the durable draft decision or make at most one correction turn.

                Both correction and no-correction decisions are recorded before
                the next turn starts. A later rate-limit replay therefore cannot
                renumber an already-started B turn from mutable draft contents.
                """
                repair_key = (previous_turn, previous_role)
                repair = lease.repair_turns.get(repair_key)
                if repair_key in lease.no_correction_drafts:
                    return previous_turn
                original = repair.original if repair is not None else None
                if repair is None:
                    problem: Exception | str | None = None
                    try:
                        draft = _read_repair_draft(cfg, f)
                        original = draft.raw
                        problem = _repair_draft_warning(cfg, f, draft)
                    except InvalidRepairRequest as exc:
                        problem = exc
                        draft_path = f.fdir / "repair-request.body.md"
                        if not draft_path.is_symlink() and draft_path.is_file():
                            with contextlib.suppress(OSError, UnicodeError):
                                original = draft_path.read_text()

                    if problem is None:
                        assert original is not None
                        lease.no_correction_drafts[repair_key] = hashlib.sha256(original.encode()).hexdigest()
                        _persist_lease(cfg, f, lease)
                        return previous_turn

                    warning = str(problem)
                    _log(f"  WARNING: {warning}")
                    if lease.repair_retry_used:
                        if original is None:
                            assert isinstance(problem, Exception)
                            raise problem
                        lease.no_correction_drafts[repair_key] = hashlib.sha256(original.encode()).hexdigest()
                        _persist_lease(cfg, f, lease)
                        return previous_turn

                    lease.repair_retry_used = True
                    correction_turn = previous_turn + 1
                    repair = _RepairTurn(
                        correction_turn,
                        prompt_repair_draft_retry(
                            cfg,
                            f,
                            repo_for_agent,
                            warning,
                            f.fdir / f"turn{previous_turn:02d}_{previous_role}.log",
                        ),
                        original,
                    )
                    lease.repair_turns[repair_key] = repair

                correction_turn = repair.turn_no
                if repair.disabled:
                    return correction_turn
                if repair.verdict is None:
                    draft_path = f.fdir / "repair-request.body.md"
                    correction_cwd = _fresh_turn_cwd(f, "A-repair", correction_turn, lease)
                    try:
                        correction_verdict, correction_text = run_turn(
                            cfg,
                            f,
                            "A-repair",
                            correction_turn,
                            repair.prompt,
                            cwd=correction_cwd,
                            lease=lease,
                        )
                        repair.verdict = correction_verdict
                    except RateLimited:
                        raise
                    except Exception as exc:
                        repair.disabled = True
                        _restore_repair_draft(draft_path, original)
                        _persist_lease(cfg, f, lease)
                        cfg.clear_policy_states(("finding", f.id, str(correction_turn), "A-repair"))
                        if original is None or not original.strip():
                            raise
                        _log(f"  WARNING: {f.id}: repair-draft correction failed ({exc}); keeping the original draft")
                        return correction_turn

                    try:
                        corrected = _read_repair_draft(cfg, f)
                    except InvalidRepairRequest:
                        _restore_repair_draft(draft_path, original)
                        if original is None or not original.strip():
                            raise
                        _log(f"  WARNING: {f.id}: correction removed the usable draft; keeping the original draft")
                        corrected = _read_repair_draft(cfg, f)

                    corrected_warning = _repair_draft_warning(cfg, f, corrected)
                    if corrected_warning is not None:
                        _log(f"  WARNING: {corrected_warning} (continuing with the non-empty draft)")
                    _validate_turn_output(f, correction_verdict, correction_text)
                    _accept_turn(
                        cfg,
                        f,
                        "A-repair",
                        correction_turn,
                        repair.prompt,
                        correction_cwd,
                        lease,
                        correction_verdict,
                        correction_text,
                    )

                debate.write_text(
                    debate.read_text()
                    + _debate_entry(
                        f,
                        "A-repair",
                        correction_turn,
                        "A (repair-draft correction)",
                        repair.verdict,
                    )
                )
                return correction_turn

        # Turn 1 — Reproducer (neutral): investigate + reproduce.
        a_turn = 1  # the latest A turn: the worker session that owns issue.json
        a_prompt = prompt_reproduce(cfg, f, repo_for_agent)
        a_cwd = _fresh_turn_cwd(f, "A", 1, lease)
        a_verdict, a_text = run_turn(
            cfg,
            f,
            "A",
            1,
            a_prompt,
            cwd=a_cwd,
            lease=lease,
        )
        debate.write_text(
            f"# Debate: {f.id}\n\nThis is an INDEX of the debate. Each entry links the turn's "
            f"full agent log — open the logs you need; they are not inlined here.\n"
            + _debate_entry(f, "A", 1, "A (turn 1 — reproduce)", a_verdict)
        )
        _validate_turn_output(f, a_verdict, a_text)
        assert a_verdict is not None
        if a_verdict != "PENDING REPAIR" and (a_verdict not in CONFIRM or not cfg.debate):
            _validate_final_artifacts(cfg, f, a_verdict)
        _accept_turn(cfg, f, "A", 1, a_prompt, a_cwd, lease, a_verdict, a_text)
        if a_verdict == "PENDING REPAIR":
            turn = prepare_pending(turn)
        initial_text = a_text
        if a_verdict not in CONFIRM:
            _log(f"  [{f.id}] A: {a_verdict} (dismissal) — no debate")
            return _final_outcome(
                cfg, f, a_verdict, True, 0, _compose_evidence(a_text, []), lease=lease, worker_turn=a_turn
            )
        if not cfg.debate:
            _log(f"  [{f.id}] A: {a_verdict} (debate off) — verdict final")
            return _final_outcome(
                cfg, f, a_verdict, True, 0, _compose_evidence(a_text, []), lease=lease, worker_turn=a_turn
            )

        _log(f"  [{f.id}] A: {a_verdict} → opening debate")
        defenses: list[str] = []
        for rnd in range(1, cfg.rounds + 1):
            turn += 1
            b_prompt = prompt_challenge(cfg, f, repo_for_agent, str(debate))
            b_cwd = _fresh_turn_cwd(f, "B", turn, lease)
            b_verdict, b_text = run_turn(
                cfg,
                f,
                "B",
                turn,
                b_prompt,
                cwd=b_cwd,
                lease=lease,
            )
            debate.write_text(debate.read_text() + _debate_entry(f, "B", turn, f"B (round {rnd})", b_verdict))
            _validate_turn_output(f, b_verdict, b_text)
            assert b_verdict is not None
            if b_verdict != "PENDING REPAIR" and b_verdict == a_verdict:
                _validate_final_artifacts(cfg, f, b_verdict)
            _accept_turn(cfg, f, "B", turn, b_prompt, b_cwd, lease, b_verdict, b_text)
            # B agrees with A's current verdict → consensus already. Do NOT pull A
            # into a defense it does not need: A only ever hears about the debate
            # when B actually disagrees (the defend turn is where it is introduced).
            if b_verdict is not None and b_verdict == a_verdict:
                _log(f"  [{f.id}] round {rnd}: B={b_verdict} agrees — consensus, A not invoked")
                if a_verdict == "PENDING REPAIR":
                    turn = prepare_pending(turn, "B")
                return _final_outcome(
                    cfg,
                    f,
                    a_verdict,
                    True,
                    rnd,
                    _compose_evidence(initial_text, [*defenses, b_text]),
                    lease=lease,
                    worker_turn=a_turn,
                )
            turn += 1
            defend_prompt = prompt_defend(cfg, f, repo_for_agent, str(debate))
            defend_cwd = _fresh_turn_cwd(f, "A", turn, lease)
            a_verdict, a_text = run_turn(
                cfg,
                f,
                "A",
                turn,
                defend_prompt,
                cwd=defend_cwd,
                lease=lease,
            )
            debate.write_text(debate.read_text() + _debate_entry(f, "A", turn, f"A (round {rnd})", a_verdict))
            _validate_turn_output(f, a_verdict, a_text)
            assert a_verdict is not None
            if a_verdict != "PENDING REPAIR" and a_verdict == b_verdict:
                _validate_final_artifacts(cfg, f, a_verdict)
            _accept_turn(cfg, f, "A", turn, defend_prompt, defend_cwd, lease, a_verdict, a_text)
            a_turn = turn
            if a_verdict == "PENDING REPAIR":
                turn = prepare_pending(turn)
            defenses.append(a_text)
            _log(f"  [{f.id}] round {rnd}: B={b_verdict} A={a_verdict}")
            if a_verdict and b_verdict and a_verdict == b_verdict:
                return _final_outcome(
                    cfg,
                    f,
                    a_verdict,
                    True,
                    rnd,
                    _compose_evidence(initial_text, defenses),
                    lease=lease,
                    worker_turn=a_turn,
                )
        _log(f"  [{f.id}] no consensus after {cfg.rounds} rounds → NEEDS MORE INFO")
        return _final_outcome(
            cfg,
            f,
            "NEEDS MORE INFO",
            False,
            cfg.rounds,
            _compose_evidence(initial_text, defenses),
            lease=lease,
            worker_turn=a_turn,
        )
    finally:
        lease._run_lock.release()
        if owned_lease:
            lease._closed = True
            lease.cleanup()


# ── idempotent per-finding verdict cache (survives a rate-limit phase retry) ──


def _generation_content(cfg: ConfirmConfig) -> str:
    path = cfg.ws.work_dir(cfg.name) / "spec" / "confirmation-generation.json"
    try:
        return path.read_text() if path.is_file() else "0"
    except OSError as exc:
        raise ConfirmationFailed(f"cannot read confirmation generation: {exc}") from exc


def _digest(value: Any) -> str:
    encoded = json.dumps(value, sort_keys=True, separators=(",", ":"), ensure_ascii=False).encode()
    return hashlib.sha256(encoded).hexdigest()


def _adapter_identity(cfg: ConfirmConfig) -> dict[str, str]:
    path = cfg.adapter.expanduser()
    try:
        resolved = path.resolve(strict=True)
        content = hashlib.sha256(resolved.read_bytes()).hexdigest()
    except OSError:
        resolved = path.resolve()
        content = "missing"
    return {"path": str(resolved), "content": content}


def _tuning_identity(cfg: ConfirmConfig) -> dict[str, dict[str, str | None]]:
    """Effective tuning inputs known before an adapter starts.

    Explicit Specular values, including an empty reset, win over adapter-specific
    environment fallbacks. CLI config-file defaults remain intentionally opaque.
    """
    adapter = cfg.adapter.stem
    model: dict[str, str | None]
    effort: dict[str, str | None]
    if cfg.model is not None:
        model = {"source": "specular", "value": cfg.model}
    else:
        model_env = {
            "agy": "AGY_MODEL",
            "claude-code": "CLAUDE_MODEL",
            "codex": "CODEX_MODEL",
            "copilot-cli": "COPILOT_MODEL",
            "cursor-cli": "CURSOR_MODEL",
            "opencode": "OPENCODE_MODEL",
            "pi": "PI_MODEL",
        }.get(adapter)
        model_value = (os.environ.get(model_env) or None) if model_env is not None else None
        model = {"source": model_env if model_value is not None else "adapter-default", "value": model_value}

    if cfg.effort is not None:
        effort = {"source": "specular", "value": cfg.effort}
    elif adapter == "claude-code":
        # run_agent_blocking explicitly injects max, overriding CLAUDE_EFFORT.
        effort = {"source": "specular-default", "value": "max"}
    else:
        effort_env = {
            "agy": "AGY_EFFORT",
            "codex": "CODEX_EFFORT",
            "cursor-cli": "CURSOR_EFFORT",
            "opencode": "OPENCODE_EFFORT",
            "pi": "PI_EFFORT",
        }.get(adapter)
        effort_value = (os.environ.get(effort_env) or None) if effort_env is not None else None
        effort = {
            "source": effort_env if effort_value is not None else "adapter-default",
            "value": effort_value,
        }
    identity = {"model": model, "effort": effort}
    if cfg.codex_profile is not None:
        identity["codex_profile"] = {"source": "specular", "value": cfg.codex_profile}
    return identity


def _skill_identity() -> dict[str, str]:
    root = SKILLS / "bug-confirmation"
    result: dict[str, str] = {}
    if root.is_dir():
        for path in sorted(p for p in root.rglob("*") if p.is_file()):
            result[str(path.relative_to(root))] = hashlib.sha256(path.read_bytes()).hexdigest()
    return result


def _repo_cache_identity(cfg: ConfirmConfig) -> dict[str, str]:
    return next(_repo_cache_identities(cfg))


def _repo_cache_identities(cfg: ConfirmConfig) -> Iterator[dict[str, str]]:
    """Yield the repository cache identity, then the forms stored before full index names.

    Without ``--full-index`` the ``git diff`` index lines of text files use
    git's default abbreviation, which grows with the object count (e.g. when a
    confirmation fetches into the shared object store). The later values
    reproduce that diff for each default length so older caches stay valid.
    """
    repo = cfg.repo_dir.rstrip("/")
    if not repo:
        yield {"path": "", "head": "", "isolation": str(cfg.worktree)}
        return
    git_env = _dispatcher_git_env(repo)
    head = subprocess.run(["git", "-C", repo, "rev-parse", "HEAD"], env=git_env, capture_output=True)
    if head.returncode != 0:
        if cfg.worktree:
            raise ConfirmationFailed(f"worktree isolation requested but {repo!r} is not a git checkout")
        yield {"path": str(Path(repo).resolve()), "head": "non-git", "isolation": "False"}
        return
    root_result = subprocess.run(["git", "-C", repo, "rev-parse", "--show-toplevel"], env=git_env, capture_output=True)
    if root_result.returncode != 0:
        raise ConfirmationFailed(f"could not resolve repository root for cache identity: {repo!r}")
    root = Path(root_result.stdout.decode(errors="replace").strip()).resolve()
    identity = {
        "path": str(root),
        "head": head.stdout.decode(errors="replace").strip(),
        "isolation": str(cfg.worktree),
    }
    # Bind all local state in every mode. In worktree mode this ensures the
    # cached verdict matches the dirty snapshot copied into each isolation.
    pathspec = ["--", "."]
    try:
        output_rel = cfg.ws.work_dir(cfg.name).resolve().relative_to(root)
    except ValueError:
        output_rel = None
    if output_rel is not None and output_rel.parts:
        rel = output_rel.as_posix()
        pathspec += [f":(exclude){rel}", f":(exclude){rel}/**"]

    def git_diff(*options: str) -> subprocess.CompletedProcess[bytes]:
        return subprocess.run(["git", "-C", str(root), *options, "HEAD", *pathspec], env=git_env, capture_output=True)

    diff = git_diff("diff", "--binary", "--full-index")
    status = subprocess.run(
        ["git", "-C", str(root), "status", "--porcelain", "--untracked-files=all", *pathspec],
        env=git_env,
        capture_output=True,
    )
    untracked = subprocess.run(
        ["git", "-C", str(root), "ls-files", "--others", "--exclude-standard", "-z", *pathspec],
        env=git_env,
        capture_output=True,
    )
    if any(result.returncode != 0 for result in (diff, status, untracked)):
        raise ConfirmationFailed(f"could not inspect repository state for cache identity: {root}")
    untracked_paths = _untracked_snapshot_paths(root, untracked.stdout)

    def local_identity(diff_output: bytes) -> str:
        local = hashlib.sha256(diff_output + b"\0" + status.stdout)
        for relative in untracked_paths:
            path = root / relative
            local.update(b"\0" + os.fsencode(relative.as_posix()) + b"\0")
            entry_stat = _snapshot_path_lstat(root, relative)
            local.update(f"<mode:{entry_stat.st_mode:o}>".encode())
            if stat.S_ISLNK(entry_stat.st_mode):
                local.update(b"<symlink>" + os.fsencode(os.readlink(path)))
            elif stat.S_ISDIR(entry_stat.st_mode):
                local.update(b"<directory>")
            elif stat.S_ISREG(entry_stat.st_mode):
                try:
                    local.update(path.read_bytes())
                except OSError as exc:
                    local.update(f"<unreadable:{exc}>".encode())
            else:
                raise ConfirmationFailed(f"unsupported untracked repository entry: {path}")
        return local.hexdigest()

    yield {**identity, "local": local_identity(diff.stdout)}
    seen = {diff.stdout}
    for length in _LEGACY_DIFF_ABBREVS:
        legacy = git_diff("-c", f"core.abbrev={length}", "diff", "--binary")
        if legacy.returncode == 0 and legacy.stdout not in seen:
            seen.add(legacy.stdout)
            yield {**identity, "local": local_identity(legacy.stdout)}


def _prompt_sources() -> dict[str, str]:
    root = Path(__file__).resolve().parent / "prompts" / "confirmation"
    result: dict[str, str] = {}
    for name in ("context.md", "reproduce.md", "challenge.md", "defend.md", "repair-draft-retry.md", "issue-fix.md"):
        path = root / name
        result[name] = path.read_text() if path.is_file() else ""
    return result


def _spec_identity(cfg: ConfirmConfig, f: Finding) -> dict[str, str]:
    work_dir = cfg.ws.work_dir(cfg.name).resolve()
    spec_dir = work_dir / "spec"
    result: dict[str, str] = {}
    if spec_dir.is_dir():
        for path in sorted(p for p in spec_dir.rglob("*") if p.is_file() and p.suffix.lower() in {".tla", ".cfg"}):
            relative = str(path.relative_to(work_dir))
            if path.is_symlink():
                resolved = path.resolve()
                try:
                    resolved.relative_to(work_dir)
                except ValueError:
                    result[relative] = "unsafe-symlink"
                else:
                    target_hash = hashlib.sha256(resolved.read_bytes()).hexdigest() if resolved.is_file() else "missing"
                    result[relative] = f"symlink:{os.readlink(path)}:{target_hash}"
            else:
                result[relative] = hashlib.sha256(path.read_bytes()).hexdigest()
        # Bug numbers and RR links are assigned from candidate order. Bind the
        # complete candidate set so a reorder cannot reuse a verdict carrying an
        # RR whose ``bug_id: Bug N`` now points at a different report entry.
        candidates = spec_dir / "candidates.json"
        if candidates.is_file():
            result["spec/candidates.json"] = hashlib.sha256(candidates.read_bytes()).hexdigest()
    counterexample = f.data.get("counterexample")
    if isinstance(counterexample, str) and counterexample.strip():
        raw = Path(counterexample)
        if raw.is_absolute() or ".." in raw.parts:
            result["finding-counterexample"] = "unsafe-path"
        else:
            path = work_dir / raw
            resolved = path.resolve()
            try:
                resolved.relative_to(work_dir)
            except ValueError:
                result["finding-counterexample"] = "unsafe-path"
            else:
                if path.is_file() and not path.is_symlink():
                    result["finding-counterexample"] = hashlib.sha256(path.read_bytes()).hexdigest()
                elif path.is_symlink():
                    target_hash = hashlib.sha256(resolved.read_bytes()).hexdigest() if resolved.is_file() else "missing"
                    result["finding-counterexample"] = f"symlink:{os.readlink(path)}:{target_hash}"
                else:
                    result["finding-counterexample"] = "missing"
    return result


def _fingerprint_finding_data(f: Finding) -> dict[str, Any]:
    """Finding data for the verdict fingerprint, without ``persistent_record``.

    That key only points to the finding's persistent record. Phase 4 writes the
    record itself, so keeping the key would invalidate every verdict the next
    time this run's confirmation starts.
    """
    return {key: value for key, value in f.data.items() if key != "persistent_record"}


def _verdict_fingerprint(cfg: ConfirmConfig, f: Finding) -> str:
    return next(_verdict_fingerprints(cfg, f))


def _matches_verdict_fingerprint(cfg: ConfirmConfig, f: Finding, stored: object) -> bool:
    """Whether a stored fingerprint, current or legacy, binds the finding's current inputs."""
    return isinstance(stored, str) and stored in _verdict_fingerprints(cfg, f)


def _verdict_fingerprints(cfg: ConfirmConfig, f: Finding) -> Iterator[str]:
    """Yield the verdict fingerprint, then the legacy forms of the same inputs."""
    confirmation_identity: Any
    if cfg.repair_round is None:
        confirmation_identity = _generation_content(cfg)
    else:
        # A repair pass is scoped by the committed Phase-3 result, not by the
        # global confirmation generation that invalidates unrelated findings.
        confirmation_identity = {
            "repair_token": cfg.repair_token or f"repair-round:{cfg.repair_round}",
        }
    identity = {
        "version": _VERDICT_FINGERPRINT_VERSION,
        "generation": confirmation_identity,
        "finding": _fingerprint_finding_data(f),
        "spec": _spec_identity(cfg, f),
        "adapter": _adapter_identity(cfg),
        "claude_alias": cfg.claude_alias,
        "debate": cfg.debate,
        "rounds": cfg.rounds,
        "prompt_extra": cfg.prompt_extra,
        "max_turns": cfg.max_turns,
        "tuning": _tuning_identity(cfg),
        "prompts": _prompt_sources(),
        "skill": _skill_identity(),
        **_worker_notes_identity(),
        **_rules_identity(),
    }
    for repo in _repo_cache_identities(cfg):
        yield _digest({**identity, "repo": repo})


def _rr_field_text(text: str, key: str) -> list[str]:
    lines = text.splitlines()
    if lines and lines[0] == "---":
        try:
            end = lines.index("---", 1)
        except ValueError:
            return []
        lines = lines[1:end]
    else:
        # Legacy requests without a fenced header retain the old bounded read.
        lines = lines[:25]
    prefix = key + ":"
    return [line[len(prefix) :].strip() for line in lines if line.startswith(prefix)]


def _repair_request_cache_content(text: str, status: str) -> bytes:
    """Canonical RR bytes for cache validation.

    OPEN -> DEFERRED is orchestrator bookkeeping, not a new confirmation
    result. Normalize only that transition so the cached PENDING verdict remains
    reusable. IN_REPAIR and CONSUMED stay byte-distinct and therefore invalidate
    the old verdict as before.
    """
    lines = text.splitlines()
    if status == "DEFERRED":
        for i, line in enumerate(lines[:25]):
            if line.startswith("status:"):
                lines[i] = "status: OPEN"
                break
        defer_notes = {
            "- deferred (orchestrator): repair loop round cap reached",
            "- reconciled (orchestrator): deferred directory is authoritative",
        }
        if lines and lines[-1] in defer_notes:
            lines.pop()
    return ("\n".join(lines) + "\n").encode()


def _artifact_identity(cfg: ConfirmConfig, o: Outcome) -> dict[str, Any]:
    _validate_final_artifacts(cfg, o.finding, o.status)
    result: dict[str, Any] = {}
    if o.status == "REPRODUCED":
        result["repro"] = {
            path.name: hashlib.sha256(path.read_bytes()).hexdigest() for path in sorted(_repro_files(cfg, o.finding))
        }
    if o.status == "PENDING REPAIR":
        body_file = o.finding.fdir / "repair-request.body.md"
        body = body_file.read_bytes()
        result["repair_body"] = hashlib.sha256(body).hexdigest()
    if o.rr is not None:
        if not re.fullmatch(r"RR-\d+", str(o.rr)):
            raise InvalidRepairRequest(f"invalid cached repair id: {o.rr!r}")
        rr_dir = cfg.ws.work_dir(cfg.name) / "spec" / "repair-requests"
        matches = list(rr_dir.rglob(f"{o.rr}.md")) if rr_dir.is_dir() else []
        if len(matches) != 1:
            raise InvalidRepairRequest(f"cached repair {o.rr} must have exactly one active/deferred file")
        rr_file = matches[0]
        text = rr_file.read_text(errors="replace")
        ids = _rr_field_text(text, "id")
        statuses = _rr_field_text(text, "status")
        if (
            ids != [o.rr]
            or len(statuses) != 1
            or statuses[0]
            not in {
                "OPEN",
                "IN_REPAIR",
                "CONSUMED",
                "DEFERRED",
            }
        ):
            raise InvalidRepairRequest(f"cached repair {o.rr} has invalid id/status frontmatter")
        finding_ids = _rr_field_text(text, "finding_id")
        if finding_ids != [o.finding.id]:
            raise InvalidRepairRequest(f"cached repair {o.rr} has wrong finding_id")
        relative = rr_file.relative_to(rr_dir)
        expected = Path("deferred") / rr_file.name if statuses[0] == "DEFERRED" else Path(rr_file.name)
        if relative != expected:
            raise InvalidRepairRequest(f"cached repair {o.rr} has invalid location for status {statuses[0]}")
        cache_path = Path(rr_file.name) if statuses[0] == "DEFERRED" else relative
        result["repair_request"] = {
            "path": str(cache_path),
            "content": hashlib.sha256(_repair_request_cache_content(text, statuses[0])).hexdigest(),
        }
    return result


def _save_verdict(o: Outcome, cfg: ConfirmConfig) -> None:
    if o.fingerprint is None:
        o.fingerprint = _verdict_fingerprint(cfg, o.finding)
    o.finding.fdir.mkdir(parents=True, exist_ok=True)
    vf = o.finding.fdir / "verdict.json"
    tmp = vf.with_suffix(".json.tmp")
    tmp.write_text(
        json.dumps(
            {
                "cache_version": _CACHE_VERSION,
                "fingerprint": o.fingerprint,
                "status": o.status,
                "consensus": o.consensus,
                "rounds": o.rounds,
                "rr": o.rr,
                "body": o.body,
                "artifacts": _artifact_identity(cfg, o),
            },
            ensure_ascii=False,
        )
    )
    tmp.replace(vf)


def _load_verdict(f: Finding, cfg: ConfirmConfig) -> Outcome | None:
    vf = f.fdir / "verdict.json"
    if not vf.is_file():
        return None
    try:
        d = json.loads(vf.read_text())
    except (OSError, ValueError):
        return None
    try:
        if d.get("cache_version") != _CACHE_VERSION or not _matches_verdict_fingerprint(cfg, f, d.get("fingerprint")):
            return None
        status = str(d["status"])
        if status not in CANON:
            return None
        _validate_status_source(f, status)
        outcome = Outcome(f, status, bool(d["consensus"]), int(d["rounds"]), str(d["body"]), d.get("rr"))
        outcome.fingerprint = d["fingerprint"]
        if d.get("artifacts") != _artifact_identity(cfg, outcome):
            return None
        return outcome
    except (KeyError, TypeError, ValueError, OSError, ConfirmationFailed):
        return None


def _load_stored_verdict(f: Finding) -> Outcome | None:
    """Load prior terminal evidence without treating it as a reusable verdict.

    Repair mode needs the old disposition and body to keep the cumulative
    report intact even though the committed Phase-3 token deliberately changes
    the current finding's fingerprint. Cache reuse remains exclusively the job
    of :func:`_load_verdict`.
    """
    vf = f.fdir / "verdict.json"
    if not vf.is_file():
        return None
    try:
        data = json.loads(vf.read_text())
        if data.get("cache_version") != _CACHE_VERSION:
            return None
        status = str(data["status"])
        if status not in {*CANON, INCOMPLETE, "DEFERRED"}:
            return None
        _validate_status_source(f, status)
        rr = data.get("rr")
        if rr is not None and not isinstance(rr, str):
            return None
        return Outcome(
            f,
            status,
            bool(data["consensus"]),
            int(data["rounds"]),
            str(data["body"]),
            rr,
            fingerprint=str(data.get("fingerprint", "")),
        )
    except (KeyError, TypeError, ValueError, OSError, ConfirmationFailed):
        return None


def _rewrite_stored_body(f: Finding, body: str) -> None:
    """Atomically append evidence while leaving the old cache identity stale."""
    vf = f.fdir / "verdict.json"
    data = json.loads(vf.read_text())
    if str(data.get("body", "")) == body:
        return
    data["body"] = body
    tmp = vf.with_suffix(".json.tmp")
    tmp.write_text(json.dumps(data, ensure_ascii=False))
    tmp.replace(vf)


def run_finding_safe(
    cfg: ConfirmConfig,
    f: Finding,
    *,
    prior: Outcome | None = None,
    repair_evidence: str = "",
) -> Outcome:
    """One finding, isolated. A cached terminal verdict short-circuits (idempotent
    retry). A finding that cannot finish — rate limit, infrastructure error, or
    malformed output — is recorded as an INCOMPLETE outcome (error.txt kept for
    diagnosis, and NOT cached so a later retry re-attempts it). It never propagates
    to discard the whole target's report: the rest of the batch still delivers."""
    from specular import persistent_findings

    work = cfg.ws.work_dir(cfg.name).absolute()
    receipt_path = work / persistent_findings.RECEIPTS / f"{f.id}.json"
    if cfg.repair_round is None and receipt_path.is_file():
        try:
            source, run_id, previous = persistent_findings.context(work)
            receipt = json.loads(persistent_findings._bytes(work, f"{persistent_findings.RECEIPTS}/{f.id}.json"))
            persistent_findings.validate_reuse(work, source, run_id, receipt, previous)
            _log(f"  [{f.id}] {receipt['status']} — historical conclusion reused")
            return Outcome(f, receipt["status"], True, 0, persistent_findings.reused_body(work, f.id))
        except (OSError, ValueError, RuntimeError, KeyError) as exc:
            _log(f"  [{f.id}] historical conclusion needs reanalysis: {exc}")
            receipt_path.unlink(missing_ok=True)
    cached = _load_verdict(f, cfg)
    if cached is not None:
        resumelib.complete_prefix(("confirm", cfg.name, "finding", f.id))
        cfg.release_finding_lease(f.id, force=True)
        _discard_persisted_lease(cfg, f)
        cfg.clear_policy_states(("finding", f.id))
        _log(f"  [{f.id}] cached {cached.status} — skip (idempotent)")
        error = _issue_proposal_error(cfg, f, cached.status)
        if error is not None:
            # Inputs outside the verdict identity changed since it was saved.
            cached.body += _drop_issue_proposal(cfg, f, cached.status, error)
            try:
                _rewrite_stored_body(f, cached.body)
            except (OSError, ValueError) as exc:
                _log(f"  WARNING: {f.id}: could not record the persistence note in verdict.json ({exc})")
        return cached
    try:
        lease = cfg.acquire_finding_lease(f)
        o = run_finding(cfg, f, _lease=lease)
        o.fingerprint = lease.fingerprint
        if cfg.repair_round is not None:
            o.body = _merge_repair_evidence(prior, repair_evidence, o.body, cfg.repair_round)
        _save_verdict(o, cfg)
        resumelib.complete_prefix(("confirm", cfg.name, "finding", f.id))
        # Reproduction scripts may depend on files or builds in this exact
        # isolated checkout. Keep it as part of the terminal evidence bundle;
        # a later rerun safely replaces it through the stale-worktree path.
        cfg.release_finding_lease(f.id, force=True, retain_worktree=True)
        cfg.clear_policy_states(("finding", f.id))
        return o
    except Exception as exc:  # RateLimited / ConfirmationFailed / anything unexpected
        if not isinstance(exc, RateLimited):
            cfg.release_finding_lease(f.id)
            cfg.clear_policy_states(("finding", f.id))
        try:
            f.fdir.mkdir(parents=True, exist_ok=True)
            timestamp = time.strftime("%Y-%m-%d %H:%M:%S UTC", time.gmtime())
            with (f.fdir / "error.txt").open("a", encoding="utf-8") as error_log:
                error_log.write(f"\n=== Error at {timestamp} ===\n{traceback.format_exc()}")
        except OSError:
            pass
        failure_code = quota.RATE_LIMIT_RC if isinstance(exc, RateLimited) else 1
        reason = "rate-limited" if isinstance(exc, RateLimited) else str(exc) or type(exc).__name__
        _log(f"  [{f.id}] INCOMPLETE ({reason}) — see {f.fdir / 'error.txt'}; not cached, a retry re-attempts it")
        outcome = Outcome(
            f,
            INCOMPLETE,
            consensus=False,
            rounds=0,
            body=(
                "## Confirmation result\n"
                f"INCOMPLETE — this finding could not be confirmed ({reason}). It was NOT judged; "
                f"see `{f.fdir.name}/error.txt`. Re-run to retry."
            ),
            failure_code=failure_code,
        )
        if cfg.repair_round is not None:
            outcome.body = _merge_repair_evidence(prior, repair_evidence, outcome.body, cfg.repair_round)
        return outcome


# ── RR-NNN allocation (serial) — dispatcher owns the shared queue/lifecycle ──

# A per-finding agent writes only a semantic draft. The dispatcher is the sole
# owner of shared RR ids, lifecycle fields, locations, and append-only History.
_RR_LIFECYCLE_KEYS = {"id", "bug_id", "status", "round", "finding_id", "allocation_key"}
_RR_SEMANTIC_KEYS = {"target", "counterexample", "scope"}
_RR_SCOPE_KEYS = ("actions", "invariants", "hunt_cfgs", "fault_actions")
_RR_TARGET_SCOPE = {
    "SPEC_REPAIR": "actions",
    "FAULT_MODEL": "fault_actions",
    "INVARIANT": "invariants",
}
_RR_CITATION_RE = re.compile(
    r"(?:[A-Za-z0-9_.@/+~-]+\.[A-Za-z0-9]+:\d+|https?://\S+|\b[0-9a-f]{7,40}\b|"
    r"\b(?:issue|pr)\s*#\d+\b|\btests?/[A-Za-z0-9_.@/+~-]+|\btest_[A-Za-z0-9_]+\b)",
    re.IGNORECASE,
)


@dataclass(frozen=True)
class RepairDraft:
    raw: str
    frontmatter: tuple[str, ...]
    payload: str
    target: str
    counterexample: str
    scope: dict[str, tuple[str, ...]]
    trigger: str
    evidence: str
    proposed_change: str


@dataclass(frozen=True)
class TerminalRRSnapshot:
    relative_path: str
    content: bytes
    finding_id: str
    status: str


def _repair_frontmatter(body: str) -> tuple[list[str], str]:
    """Split a strict semantic RR draft into frontmatter and Markdown payload."""
    lines = body.splitlines()
    if not lines or lines[0] != "---":
        raise InvalidRepairRequest("repair draft must start with an exact --- frontmatter fence")
    try:
        end = lines.index("---", 1)
    except ValueError as exc:
        raise InvalidRepairRequest("repair draft is missing its closing --- frontmatter fence") from exc
    if end == 1:
        raise InvalidRepairRequest("repair draft frontmatter is empty")
    return lines[1:end], "\n".join(lines[end + 1 :]).strip()


def _scope_list(value: str, key: str) -> tuple[str, ...]:
    value = value.strip()
    if not (value.startswith("[") and value.endswith("]")):
        raise InvalidRepairRequest(f"repair draft scope.{key} must be a flow-style list")
    inner = value[1:-1].strip()
    if not inner:
        return ()
    result: list[str] = []
    for raw in inner.split(","):
        item = raw.strip()
        if len(item) >= 2 and item[0] == item[-1] and item[0] in {'"', "'"}:
            item = item[1:-1].strip()
        if not item or any(char in item for char in "[]\r\n"):
            raise InvalidRepairRequest(f"repair draft scope.{key} contains an invalid item")
        result.append(item)
    return tuple(result)


def _scope_block_item(value: str, key: str) -> str:
    item = value.strip()
    if len(item) >= 2 and item[0] == item[-1] and item[0] in {'"', "'"}:
        item = item[1:-1].strip()
    if not item or any(char in item for char in "[]\r\n"):
        raise InvalidRepairRequest(f"repair draft scope.{key} contains an invalid item")
    return item


def _safe_rr_path(value: str, field: str) -> None:
    path = Path(value)
    if not value or value == "." or path.is_absolute() or ".." in path.parts or re.match(r"^[A-Za-z]:[\\/]", value):
        raise InvalidRepairRequest(f"repair draft {field} must be a safe relative path")


def _rr_resolved_path(cfg: ConfirmConfig, value: str) -> Path:
    raw = Path(value)
    work_dir = cfg.ws.work_dir(cfg.name)
    base = work_dir if raw.parts and raw.parts[0] == "spec" else work_dir / "spec"
    return (base / raw).resolve()


def _parse_repair_draft(body: str, cfg: ConfirmConfig | None = None, f: Finding | None = None) -> RepairDraft:
    fm_lines, payload = _repair_frontmatter(body)
    top: dict[str, str] = {}
    scope: dict[str, tuple[str, ...]] = {}
    in_scope = False
    index = 0
    while index < len(fm_lines):
        line = fm_lines[index]
        if not line.strip():
            index += 1
            continue
        if line[0].isspace():
            if not in_scope:
                raise InvalidRepairRequest("repair draft has an indented field outside scope")
            match = re.fullmatch(r"\s+([A-Za-z_][A-Za-z0-9_-]*):\s*(.*)", line)
            if match is None:
                raise InvalidRepairRequest("repair draft scope fields must be indented")
            key, value = match.groups()
            if key not in _RR_SCOPE_KEYS:
                raise InvalidRepairRequest(f"repair draft has unknown scope field {key}")
            if key in scope:
                raise InvalidRepairRequest(f"repair draft repeats scope.{key}")
            if value.strip():
                scope[key] = _scope_list(value, key)
                index += 1
                continue
            items: list[str] = []
            index += 1
            while index < len(fm_lines):
                candidate = fm_lines[index]
                if not candidate.strip():
                    index += 1
                    continue
                item_match = re.fullmatch(r"\s+-\s+(.+?)\s*", candidate)
                if item_match is None:
                    break
                items.append(_scope_block_item(item_match.group(1), key))
                index += 1
            scope[key] = tuple(items)
            continue

        match = re.fullmatch(r"([A-Za-z_][A-Za-z0-9_-]*):\s*(.*)", line)
        if match is None:
            raise InvalidRepairRequest(f"repair draft has malformed frontmatter line: {line!r}")
        key, value = match.groups()
        in_scope = key == "scope"
        if key in _RR_LIFECYCLE_KEYS:
            raise InvalidRepairRequest(f"repair draft must not set dispatcher-owned field {key}")
        if key not in _RR_SEMANTIC_KEYS:
            raise InvalidRepairRequest(f"repair draft has unknown frontmatter field {key}")
        if key in top:
            raise InvalidRepairRequest(f"repair draft repeats {key}")
        if key == "scope" and value.strip():
            raise InvalidRepairRequest("repair draft scope must be a mapping")
        top[key] = value.strip()
        index += 1

    missing = sorted(_RR_SEMANTIC_KEYS - top.keys())
    if missing:
        raise InvalidRepairRequest(f"repair draft is missing {', '.join(missing)}")
    missing_scope = sorted(set(_RR_SCOPE_KEYS) - scope.keys())
    if missing_scope:
        raise InvalidRepairRequest(f"repair draft is missing scope.{', scope.'.join(missing_scope)}")

    target = top["target"]
    if target not in _RR_TARGET_SCOPE:
        raise InvalidRepairRequest(f"repair draft has invalid target {target!r}")
    if not scope["hunt_cfgs"]:
        raise InvalidRepairRequest("repair draft scope.hunt_cfgs must not be empty")
    target_scope = _RR_TARGET_SCOPE[target]
    if not scope[target_scope]:
        raise InvalidRepairRequest(f"repair draft target {target} requires non-empty scope.{target_scope}")

    counterexample = top["counterexample"].strip().strip("\"'")
    _safe_rr_path(counterexample, "counterexample")
    for hunt_cfg in scope["hunt_cfgs"]:
        _safe_rr_path(hunt_cfg, "scope.hunt_cfgs")
    if cfg is not None and f is not None:
        expected_counterexample = f.data.get("counterexample")
        if isinstance(expected_counterexample, str) and expected_counterexample.strip():
            _safe_rr_path(expected_counterexample.strip(), "finding counterexample")
            if _rr_resolved_path(cfg, counterexample) != _rr_resolved_path(cfg, expected_counterexample.strip()):
                raise InvalidRepairRequest(
                    f"repair draft counterexample does not match finding {f.id}: {counterexample!r}"
                )

    section_matches = list(re.finditer(r"(?m)^##\s+([^\n]+?)\s*$", payload))
    sections: dict[str, str] = {}
    allowed_sections = {"Trigger", "Evidence", "Proposed change"}
    for index, match in enumerate(section_matches):
        name = match.group(1)
        if name == "History":
            raise InvalidRepairRequest("repair draft must not contain dispatcher-owned History")
        if name not in allowed_sections:
            raise InvalidRepairRequest(f"repair draft has unknown section {name!r}")
        if name in sections:
            raise InvalidRepairRequest(f"repair draft repeats section {name}")
        end = section_matches[index + 1].start() if index + 1 < len(section_matches) else len(payload)
        sections[name] = payload[match.end() : end].strip()
    for required in ("Trigger", "Evidence"):
        if not sections.get(required):
            raise InvalidRepairRequest(f"repair draft is missing non-empty ## {required}")
    if not _RR_CITATION_RE.search(sections["Evidence"]):
        raise InvalidRepairRequest("repair draft Evidence must contain a code, issue, commit, or test citation")
    return RepairDraft(
        body,
        tuple(fm_lines),
        payload,
        target,
        counterexample,
        scope,
        sections["Trigger"],
        sections["Evidence"],
        sections.get("Proposed change", ""),
    )


def _permissive_repair_draft(body: str) -> RepairDraft:
    """Best-effort reader for agent-authored repair text.

    The strict parser remains useful for a correction warning, but formatting or
    schema disagreements must not block a non-empty handoff to the repair agent.
    """
    try:
        return _parse_repair_draft(body)
    except Exception:
        try:
            frontmatter, payload = _repair_frontmatter(body)
        except Exception:
            frontmatter, payload = [], body.strip()

        top: dict[str, str] = {}
        for line in frontmatter:
            match = re.fullmatch(r"([A-Za-z_][A-Za-z0-9_-]*):\s*(.*)", line)
            if match is not None and match.group(1) not in top:
                top[match.group(1)] = match.group(2).strip()
        sections: dict[str, str] = {}
        matches = list(re.finditer(r"(?m)^##\s+([^\n]+?)\s*$", payload))
        for index, match in enumerate(matches):
            end = matches[index + 1].start() if index + 1 < len(matches) else len(payload)
            sections.setdefault(match.group(1), payload[match.end() : end].strip())
        return RepairDraft(
            body,
            tuple(frontmatter),
            payload,
            top.get("target", ""),
            top.get("counterexample", "").strip("\"'"),
            {},
            sections.get("Trigger", ""),
            sections.get("Evidence", ""),
            sections.get("Proposed change", ""),
        )


def _repair_semantic_parts(draft: RepairDraft) -> tuple[list[str], str]:
    frontmatter: list[str] = []
    for line in draft.frontmatter:
        match = re.fullmatch(r"([A-Za-z_][A-Za-z0-9_-]*):\s*(.*)", line)
        if match is not None and match.group(1) in _RR_LIFECYCLE_KEYS:
            continue
        frontmatter.append(line)
    payload = draft.payload
    history = re.search(r"(?m)^##\s+History\s*$", payload)
    if history is not None:
        payload = payload[: history.start()].rstrip()
    return frontmatter, payload.strip()


def _repair_semantic_text(draft: RepairDraft) -> str:
    frontmatter, payload = _repair_semantic_parts(draft)
    if frontmatter:
        head = "\n".join(frontmatter)
        return f"---\n{head}\n---\n\n{payload}".strip()
    return payload.strip()


def _repair_allocation_key(cfg: ConfirmConfig, finding_id: str, draft: RepairDraft) -> str:
    """Stable identity without requiring the agent payload to match a schema."""
    del cfg
    return _digest({"finding_id": finding_id, "draft": _repair_semantic_text(draft)})


def _repair_draft_from_request(text: str) -> RepairDraft:
    """Recover agent-authored content from a published RR.

    This lets workspaces written by the earlier allocation-key algorithm retain
    an unchanged DEFERRED request after upgrading: the raw handoff, excluding
    dispatcher lifecycle and History, decides equality.
    """
    return _permissive_repair_draft(_repair_semantic_text(_permissive_repair_draft(text)))


def _read_repair_draft(cfg: ConfirmConfig, f: Finding) -> RepairDraft:
    path = f.fdir / "repair-request.body.md"
    if path.is_symlink() or not path.is_file():
        raise InvalidRepairRequest(f"{f.id}: PENDING REPAIR requires repair-request.body.md")
    try:
        body = path.read_text()
    except (OSError, UnicodeError) as exc:
        raise InvalidRepairRequest(f"{f.id}: cannot read repair-request.body.md: {exc}") from exc
    if not body.strip():
        raise InvalidRepairRequest(f"{f.id}: repair-request.body.md is empty")
    return _permissive_repair_draft(body)


def _merge_rr(
    rid: str,
    bug_id: str,
    cx_fallback: str,
    body: str,
    *,
    finding_id: str,
    allocation_key: str = "",
    status: str = "OPEN",
    round_: int = 0,
    history: list[str] | None = None,
) -> str:
    """Wrap a non-empty agent draft with dispatcher-owned lifecycle fields."""
    del cx_fallback
    if not finding_id or set(finding_id) - ID_CHARS or finding_id in {".", ".."}:
        raise InvalidRepairRequest(f"invalid stable finding_id {finding_id!r}")
    draft = _permissive_repair_draft(body)
    lifecycle = f"id: {rid}\nfinding_id: {finding_id}\nbug_id: {bug_id}\nstatus: {status}\nround: {round_}\n"
    if allocation_key:
        lifecycle += f"allocation_key: {allocation_key}\n"
    entries = list(history or [f"- r{round_} (phase4-confirm): created from {finding_id}"])
    semantic_frontmatter, payload = _repair_semantic_parts(draft)
    semantic_text = "\n".join(semantic_frontmatter)
    if semantic_text:
        semantic_text += "\n"
    history_text = "\n".join(entries)
    return f"---\n{lifecycle}{semantic_text}---\n\n{payload}\n\n## History\n{history_text}\n"


def _rr_history(text: str, round_: int) -> list[str]:
    match = re.search(r"(?m)^##\s+History\s*$", text)
    if match is None:
        return [f"- r{round_} (phase4-confirm): imported legacy request without dispatcher History"]
    history = text[match.end() :].strip()
    return history.splitlines() if history else []


def _concise_evidence(value: str, limit: int = 600) -> str:
    compact = re.sub(r"\s+", " ", value).strip()
    if len(compact) <= limit:
        return compact
    return compact[: limit - 1].rstrip() + "…"


def _load_repair_commit(cfg: ConfirmConfig) -> dict[str, Any]:
    """Verify the exact durable Phase-3 result selected by the pipeline."""
    assert cfg.repair_round is not None
    marker = cfg.ws.work_dir(cfg.name) / "spec" / ".repair-phase3-commit.json"
    if marker.is_symlink() or not marker.is_file():
        raise ConfirmationFailed("repair confirmation requires a safe .repair-phase3-commit.json")
    try:
        doc = json.loads(marker.read_text())
    except (OSError, UnicodeError, json.JSONDecodeError) as exc:
        raise ConfirmationFailed(f"invalid repair Phase-3 commit marker: {exc}") from exc
    if not isinstance(doc, dict) or doc.get("version") != 2:
        raise ConfirmationFailed("repair Phase-3 commit marker must use version 2")
    if doc.get("repair_round") != cfg.repair_round:
        raise ConfirmationFailed("repair Phase-3 commit marker has the wrong repair round")
    if (
        not cfg.repair_token
        or re.fullmatch(r"[0-9a-f]{32}", cfg.repair_token) is None
        or doc.get("commit_token") != cfg.repair_token
    ):
        raise ConfirmationFailed("repair Phase-3 commit marker has the wrong commit token")

    request_ids = doc.get("request_ids")
    violation_ids = doc.get("violation_ids")
    findings_json = doc.get("findings_json")
    if (
        not isinstance(request_ids, list)
        or not all(isinstance(value, str) and re.fullmatch(r"RR-\d+", value) for value in request_ids)
        or len(set(request_ids)) != len(request_ids)
        or not isinstance(violation_ids, list)
        or not all(
            isinstance(value, str)
            and value.startswith("MC-")
            and not (set(value) - ID_CHARS)
            and value not in {".", ".."}
            for value in violation_ids
        )
        or len(set(violation_ids)) != len(violation_ids)
        or not isinstance(findings_json, str)
    ):
        raise ConfirmationFailed("repair Phase-3 commit marker has invalid request or violation ids")
    try:
        snapshot = json.loads(findings_json)
    except json.JSONDecodeError as exc:
        raise ConfirmationFailed(f"repair Phase-3 findings snapshot is invalid: {exc}") from exc
    snapshot_findings = snapshot.get("findings") if isinstance(snapshot, dict) else None
    snapshot_ids = (
        [finding.get("id") for finding in snapshot_findings if isinstance(finding, dict)]
        if isinstance(snapshot_findings, list)
        else None
    )
    if snapshot_ids != violation_ids:
        raise ConfirmationFailed("repair Phase-3 violation ids do not match its findings snapshot")
    live = cfg.ws.work_dir(cfg.name) / "spec" / "findings.json"
    if live.is_symlink() or not live.is_file() or live.read_text() != findings_json:
        raise ConfirmationFailed("live findings.json diverges from the committed Phase-3 snapshot")
    return doc


def _repair_round_requests(
    cfg: ConfirmConfig,
    request_ids: list[str],
) -> dict[str, tuple[str, str]]:
    """Return this round's consumed RR id and newest Phase-3 History entry."""
    if cfg.repair_round is None:
        return {}
    rr_dir = cfg.ws.work_dir(cfg.name) / "spec" / "repair-requests"
    if request_ids and (not rr_dir.is_dir() or rr_dir.is_symlink()):
        raise InvalidRepairRequest("repair commit references requests but repair-requests is missing or unsafe")
    result: dict[str, tuple[str, str]] = {}
    for rid in request_ids:
        path = rr_dir / f"{rid}.md"
        if path.is_symlink() or not path.is_file():
            raise InvalidRepairRequest(f"repair request {path.name} must be a safe regular file")
        text = path.read_text(errors="replace")
        statuses = _rr_field_text(text, "status")
        finding_ids = _rr_field_text(text, "finding_id")
        ids = _rr_field_text(text, "id")
        if statuses != ["CONSUMED"] or ids != [rid] or len(finding_ids) != 1:
            raise InvalidRepairRequest(f"repair request {path.name} has invalid repair-round identity")
        finding_id = finding_ids[0]
        if finding_id in result:
            raise InvalidRepairRequest(
                f"repair round {cfg.repair_round} has multiple consumed requests for {finding_id}"
            )
        history = [line for line in _rr_history(text, cfg.repair_round) if line.strip()]
        newest = _concise_evidence(history[-1].lstrip("- ").strip()) if history else "repair completed"
        result[finding_id] = (ids[0], newest)
    return result


def _repair_affecting_requests(data: dict[str, Any], round_requests: set[str]) -> list[str] | None:
    """This round's repair requests that Phase 3 reports as changing the finding.

    ``None`` means none did. Requests of earlier rounds are ignored, so a
    marker left in ``findings.json`` does not confirm the finding again in every
    later round. A marker that names no request cannot be dated, so it counts
    for this round and yields an empty list.
    """
    value = data.get(REPAIR_AFFECTED_KEY)
    if not value:
        return None
    named = list(dict.fromkeys(re.findall(r"RR-\d+", json.dumps(value))))
    if not named:
        return []
    return [rid for rid in named if rid in round_requests] or None


def _keeps_repair_verdict(f: Finding, prior: Outcome | None, round_requests: set[str]) -> bool:
    """Whether a current violation keeps its verdict instead of being confirmed again.

    REPRODUCED rests on a reproduction in the real system, which no model repair
    changes. Any other settled verdict stands unless Phase 3 reports that this
    round's repair changed the finding.
    """
    if prior is None or prior.status not in REPAIR_KEPT:
        return False
    return prior.status == "REPRODUCED" or _repair_affecting_requests(f.data, round_requests) is None


def repair_confirmation_ids(work_dir: Path, commit: dict[str, Any]) -> list[str]:
    """The committed Phase-3 violations a repair pass confirms again.

    For the pipeline's banner and quota wait; ``_drive_confirmation`` applies
    the same rule to the findings it dispatches.
    """
    round_requests = set(commit["request_ids"])
    confirming: list[str] = []
    for finding in _findings_in(work_dir, json.loads(commit["findings_json"])["findings"]):
        if not _keeps_repair_verdict(finding, _load_stored_verdict(finding), round_requests):
            confirming.append(finding.id)
    return confirming


def _settle_kept_issue_proposals(cfg: ConfirmConfig, kept: list[Finding], prior_by_id: dict[str, Outcome]) -> None:
    """Set aside a kept finding's issue proposal that the repaired model no longer satisfies.

    The proposal was written against the model before the repair. One that
    cites a file the repair removed would fail registration when the run
    finishes, so it costs a later reanalysis instead, as for a cached verdict.
    """
    for finding in kept:
        prior = prior_by_id[finding.id]
        error = _issue_proposal_error(cfg, finding, prior.status)
        if error is None:
            continue
        prior.body += _drop_issue_proposal(cfg, finding, prior.status, error)
        try:
            _rewrite_stored_body(finding, prior.body)
        except (OSError, ValueError) as exc:
            _log(f"  WARNING: {finding.id}: could not record the persistence note in verdict.json ({exc})")


def _interrupted_finding_ids(cfg: ConfirmConfig) -> list[str]:
    """Findings whose confirmation conversation an earlier process left unfinished."""
    source = resumelib.unfinished_entries if resumelib.manual_mode() else resumelib.previous_entries
    entries = [entry for entry in source(phase=PHASE_KEY, target=cfg.name) if entry.get("kind") == "finding-turn"]
    return list(dict.fromkeys(str(entry.get("finding_id") or "") for entry in entries))


def _repair_evidence(
    cfg: ConfirmConfig,
    f: Finding,
    requests: dict[str, tuple[str, str]],
    *,
    current_violation: bool,
) -> str:
    assert cfg.repair_round is not None
    lines = [f"## Repair round {cfg.repair_round} evidence"]
    if cfg.repair_token:
        # The visible round counter restarts with a new pipeline invocation.
        # This durable identity keeps an exact retry idempotent without
        # suppressing a later repair that happens to display the same round.
        lines.append(f"<!-- specular-repair-token: {cfg.repair_token} -->")
    request = requests.get(f.id)
    if request is not None:
        rid, history = request
        request_path = cfg.ws.work_dir(cfg.name).absolute() / "spec" / "repair-requests" / f"{rid}.md"
        lines.append(f"- **Repair request**: `{request_path}`")
        if current_violation:
            lines.append("  Read its updated `## Evidence` before confirming the current violation.")
        lines.append(f"- **Phase 3 result**: {history}")
    if current_violation:
        results = {rid: history for rid, history in requests.values()}
        own = request[0] if request is not None else None
        for rid in _repair_affecting_requests(f.data, set(results)) or []:
            if rid == own:
                continue
            path = cfg.ws.work_dir(cfg.name).absolute() / "spec" / "repair-requests" / f"{rid}.md"
            lines.append(f"- **Changed by the repair of another finding**: `{path}`")
            lines.append("  Read that request before confirming the current violation.")
            lines.append(f"  Phase 3 result: {results[rid]}")
        summary = f.data.get("summary")
        if isinstance(summary, str) and summary.strip():
            lines.append(f"- **Current violation analysis**: {_concise_evidence(summary)}")
        counterexample = f.data.get("counterexample")
        if isinstance(counterexample, str) and counterexample.strip():
            lines.append(f"- **Counterexample**: `{counterexample.strip()}`")
    return "\n".join(lines)


def _repair_prompt_context(
    f: Finding,
    prior: Outcome | None,
    repair_evidence: str,
) -> str:
    """Tell a scoped worker to continue, rather than rediscover, its evidence."""
    lines = [
        "## Repair-loop evidence continuation",
        "",
        "This is not a fresh confirmation. Use the existing evidence and the current",
        "Phase 3 conformance result below. Do not repeat already-established work.",
        "Preserve correct evidence; if current source/trace evidence disproves a prior",
        "statement, explicitly correct that statement in your updated analysis.",
    ]
    if prior is not None:
        lines.extend(
            [
                "",
                f"- Existing disposition: `{prior.status}`" + (f" (`{prior.rr}`)" if prior.rr is not None else ""),
                f"- Existing evidence: `{f.fdir.absolute() / 'verdict.json'}`",
                "  Read this finding's `body` before investigating further.",
            ]
        )
    lines.extend(["", repair_evidence])
    return "\n".join(lines)


def _merge_repair_evidence(
    prior: Outcome | None,
    repair_evidence: str,
    current_body: str | None,
    repair_round: int,
) -> str:
    """Continue the existing evidence body with one concise repair update."""
    token_marker = re.search(r"<!-- specular-repair-token: [0-9a-f]{32} -->", repair_evidence)
    marker = token_marker.group(0) if token_marker is not None else f"## Repair round {repair_round} evidence"
    parts: list[str] = []
    if prior is not None and prior.body.strip():
        parts.append(prior.body.strip())
    if repair_evidence.strip() and not any(marker in part for part in parts):
        parts.append(repair_evidence.strip())
    if current_body is not None and current_body.strip():
        parts.append(f"## Phase 4 confirmation after repair round {repair_round}\n\n{current_body.strip()}")
    return "\n\n".join(parts)


def _prior_attempt_history(finding_id: str, records: list[tuple[str, Path, str, str, str]]) -> list[str]:
    """Seed a fresh request's History with the finding's terminal predecessors.

    A surviving finding re-enters repair as a new OPEN request; Phase 3 only
    reads that request, so without this thread it never learns what earlier
    rounds tried. One bullet per terminal record quotes its newest History
    line so a repair recorded as failed is never silently repeated.
    """
    entries = [f"- r0 (phase4-confirm): created from {finding_id}"]
    for rid, _path, text, status, _key in sorted(records, key=lambda record: record[0]):
        bullets = _rr_history(text, 0)
        last = bullets[-1].lstrip("- ").strip() if bullets else "no recorded History"
        entries.append(f"- r0 (phase4-confirm): prior attempt {rid} ({status}): {last}")
    return entries


def _atomic_replace_rr(path: Path, text: str) -> None:
    tmp = path.with_name(f".{path.name}.{os.getpid()}.{threading.get_ident()}.{secrets.token_hex(4)}.tmp")
    try:
        with tmp.open("x") as fh:
            fh.write(text)
            fh.flush()
            os.fsync(fh.fileno())
        os.replace(tmp, path)
    finally:
        tmp.unlink(missing_ok=True)


def _atomic_create_rr(path: Path, text: str) -> None:
    """Publish one complete RR without ever exposing a partial final path."""
    tmp = path.with_name(f".{path.name}.{os.getpid()}.{threading.get_ident()}.{secrets.token_hex(4)}.tmp")
    try:
        with tmp.open("x") as fh:
            fh.write(text)
            fh.flush()
            os.fsync(fh.fileno())
        os.link(tmp, path)
    finally:
        tmp.unlink(missing_ok=True)


_REPORT_RR_ROW_RE = re.compile(
    r"(?m)^\|\s*(\d+)\s*\|\s*([^|\s]+)\s*\|\s*([^|]+?)\s*\|"
    r"(?:\s*[^|]*\s*\|)?\s*$"
)
_REPORT_DETAIL_RE = re.compile(r"(?m)^##\s+(?:Bug|Entry)\s+(\d+)\s*:")
_REPORT_STATUS_FIELD_RE = re.compile(r"^\s*-\s*\*\*Status\*\*:", re.I)


def _report_table_rows(text: str) -> list[re.Match[str]]:
    """Disposition-table rows only; tables quoted inside Entry evidence are not rows."""
    first_detail = _REPORT_DETAIL_RE.search(text)
    return list(_REPORT_RR_ROW_RE.finditer(text, 0, first_detail.start() if first_detail else len(text)))


def _report_repair_status_key(status: str, rid: str) -> str | None:
    status = status.strip()
    if status in {"PENDING REPAIR", f"PENDING REPAIR ({rid})"}:
        return "PENDING REPAIR"
    if status in {"DEFERRED", f"DEFERRED (repair loop exhausted; {rid} in deferred/)"}:
        return "DEFERRED"
    return None


def _legacy_rr_report_identity(
    cfg: ConfirmConfig,
    rid: str,
    *,
    require_reference: bool = True,
) -> tuple[str, str] | None:
    """Prove the stable identity of a pre-``finding_id`` legacy request.

    The stored ``bug_id`` is deliberately ignored: ``Bug N`` is only a display
    label and may already be stale after candidates were reordered. The report
    is accepted only when its RR-bearing table row and matching detail section
    independently name the same stable Finding ID. Anything less fails closed
    so switching confirmation modes cannot silently create a duplicate OPEN.
    """
    report = cfg.ws.work_dir(cfg.name) / "confirmed-bugs.md"
    if report.is_symlink():
        raise InvalidRepairRequest(f"cannot migrate legacy repair {rid}: confirmed-bugs.md is missing or unsafe")
    if not report.is_file():
        if not require_reference:
            return None
        raise InvalidRepairRequest(f"cannot migrate legacy repair {rid}: confirmed-bugs.md is missing or unsafe")
    text = report.read_text()
    rows: list[tuple[int, str]] = []
    for match in _report_table_rows(text):
        rr_refs = re.findall(r"\bRR-\d+\b", match.group(3))
        if rid in rr_refs:
            rows.append((int(match.group(1)), match.group(2)))
    if not rows and not require_reference:
        return None
    if len(rows) != 1:
        raise InvalidRepairRequest(
            f"cannot migrate legacy repair {rid}: expected exactly one RR-bearing report row, found {len(rows)}"
        )
    bug_no, finding_id = rows[0]
    if not finding_id or set(finding_id) - ID_CHARS or finding_id in {".", ".."}:
        raise InvalidRepairRequest(f"cannot migrate legacy repair {rid}: unsafe finding id {finding_id!r}")

    details = list(_REPORT_DETAIL_RE.finditer(text))
    detail_ids: list[str] = []
    for index, match in enumerate(details):
        if int(match.group(1)) != bug_no:
            continue
        end = details[index + 1].start() if index + 1 < len(details) else len(text)
        detail_ids.extend(re.findall(r"(?m)^- \*\*Finding ID\*\*:\s*([^\s]+)\s*$", text[match.end() : end]))
    if detail_ids != [finding_id]:
        raise InvalidRepairRequest(
            f"cannot migrate legacy repair {rid}: report detail does not prove finding_id {finding_id}"
        )
    if sum(1 for match in _report_table_rows(text) if match.group(2) == finding_id) != 1:
        raise InvalidRepairRequest(
            f"cannot migrate legacy repair {rid}: finding_id {finding_id} is not unique in the report"
        )
    return finding_id, f"Bug {bug_no}"


def _rr_with_identity_fields(text: str, finding_id: str, allocation_key: str, bug_id: str | None) -> str:
    """Add missing dispatcher identity fields without changing semantic payload."""
    lines = text.splitlines()
    if not lines or lines[0] != "---":
        raise InvalidRepairRequest("legacy repair request is missing fenced frontmatter")
    try:
        end = lines.index("---", 1)
    except ValueError as exc:
        raise InvalidRepairRequest("legacy repair request is missing its closing frontmatter fence") from exc
    insert_at = next((i + 1 for i, line in enumerate(lines[1:end], 1) if line.startswith("id:")), 1)
    if not _rr_field_text(text, "finding_id"):
        lines.insert(insert_at, f"finding_id: {finding_id}")
        end += 1
        insert_at += 1
    if not _rr_field_text(text, "allocation_key"):
        lines.insert(insert_at, f"allocation_key: {allocation_key}")
        end += 1
    if bug_id is not None and _rr_field_text(text, "bug_id") != [bug_id]:
        bug_indexes = [i for i, line in enumerate(lines[1:end], 1) if line.startswith("bug_id:")]
        if len(bug_indexes) != 1:
            raise InvalidRepairRequest("legacy repair request has invalid bug_id")
        lines[bug_indexes[0]] = f"bug_id: {bug_id}"
    return "\n".join(lines) + "\n"


def _ensure_rr_stable_identities(
    cfg: ConfirmConfig,
    rr_dir: Path,
    *,
    verify_against_report: bool = False,
    require_active_report_link: bool = False,
) -> None:
    """Normalize legacy RRs before any identity lookup or new allocation."""
    active_by_finding: dict[str, list[str]] = {}
    for path in sorted(rr_dir.rglob("RR-*.md")):
        if path.is_symlink():
            raise InvalidRepairRequest(f"repair request {path.name} must not be a symlink")
        text = path.read_text()
        ids = _rr_field_text(text, "id")
        bug_ids = _rr_field_text(text, "bug_id")
        finding_ids = _rr_field_text(text, "finding_id")
        keys = _rr_field_text(text, "allocation_key")
        statuses = _rr_field_text(text, "status")
        if ids != [path.stem] or len(bug_ids) != 1:
            raise InvalidRepairRequest(f"repair request {path.name} has invalid legacy identity fields")
        if len(finding_ids) > 1 or len(keys) > 1:
            raise InvalidRepairRequest(f"repair request {path.name} repeats a stable identity field")
        if len(statuses) != 1 or statuses[0] not in {"OPEN", "IN_REPAIR", "CONSUMED", "DEFERRED"}:
            raise InvalidRepairRequest(f"repair request {path.name} has invalid status")
        report_identity = None
        if not finding_ids:
            report_identity = _legacy_rr_report_identity(cfg, ids[0])
        elif verify_against_report:
            report_identity = _legacy_rr_report_identity(
                cfg,
                ids[0],
                require_reference=False,
            )
            if report_identity is None and require_active_report_link and statuses[0] in {"OPEN", "IN_REPAIR"}:
                raise InvalidRepairRequest(
                    f"repair request {ids[0]} is {statuses[0]} but is not linked from confirmed-bugs.md"
                )
        reported_finding_id = report_identity[0] if report_identity is not None else None
        reported_bug_id = (
            report_identity[1] if report_identity is not None and statuses[0] in {"OPEN", "IN_REPAIR"} else None
        )
        if finding_ids and reported_finding_id is not None and finding_ids[0] != reported_finding_id:
            raise InvalidRepairRequest(
                f"repair request {ids[0]} finding_id {finding_ids[0]!r} conflicts with report identity "
                f"{reported_finding_id!r}"
            )
        if finding_ids:
            finding_id = finding_ids[0]
        else:
            assert reported_finding_id is not None
            finding_id = reported_finding_id
        if not finding_id or set(finding_id) - ID_CHARS or finding_id in {".", ".."}:
            raise InvalidRepairRequest(f"repair request {path.name} has invalid finding_id")
        expected_parent = rr_dir / "deferred" if statuses[0] == "DEFERRED" else rr_dir
        if path.parent != expected_parent:
            raise InvalidRepairRequest(f"repair request {ids[0]} has invalid location for status {statuses[0]}")
        if statuses[0] in {"OPEN", "IN_REPAIR"}:
            active_by_finding.setdefault(finding_id, []).append(ids[0])
        bug_id_changed = reported_bug_id is not None and bug_ids != [reported_bug_id]
        if keys and finding_ids and not bug_id_changed:
            continue
        try:
            allocation_key = (
                keys[0] if keys else _repair_allocation_key(cfg, finding_id, _repair_draft_from_request(text))
            )
        except InvalidRepairRequest as exc:
            raise InvalidRepairRequest(
                f"cannot migrate legacy repair {ids[0]}: semantic request is invalid ({exc})"
            ) from exc
        migrated = _rr_with_identity_fields(text, finding_id, allocation_key, reported_bug_id)
        _atomic_replace_rr(path, migrated)
    duplicates = {finding_id: rids for finding_id, rids in active_by_finding.items() if len(rids) > 1}
    if duplicates:
        finding_id, rids = next(iter(duplicates.items()))
        raise InvalidRepairRequest(
            f"finding_id {finding_id} has multiple active repair requests: {', '.join(sorted(rids))}"
        )


def validate_report_repair_references(cfg: ConfirmConfig) -> None:
    """Validate canonical report links against RR location and lifecycle state."""
    report = cfg.ws.work_dir(cfg.name) / "confirmed-bugs.md"
    if report.is_symlink() or not report.is_file():
        raise InvalidRepairRequest("confirmed-bugs.md is missing or unsafe")
    text = report.read_text()
    rr_dir = cfg.ws.work_dir(cfg.name) / "spec" / "repair-requests"
    details = list(_REPORT_DETAIL_RE.finditer(text))
    seen: set[str] = set()
    for row in _report_table_rows(text):
        bug_no = int(row.group(1))
        rendered_status = row.group(3).strip()
        pending = re.fullmatch(r"PENDING REPAIR \((RR-\d+)\)", rendered_status)
        deferred = re.fullmatch(r"DEFERRED \(repair loop exhausted; (RR-\d+) in deferred/\)", rendered_status)
        refs = re.findall(r"\bRR-\d+\b", rendered_status)
        if pending is None and deferred is None:
            if refs or rendered_status.startswith(("PENDING REPAIR", "DEFERRED")):
                raise InvalidRepairRequest(
                    f"report Entry {bug_no} has an RR reference with invalid status {rendered_status!r}"
                )
            continue
        match = pending or deferred
        assert match is not None
        rid = match.group(1)
        if refs != [rid] or rid in seen:
            raise InvalidRepairRequest(f"report repair reference {rid} is not unique")
        seen.add(rid)

        detail_statuses: list[str] = []
        for index, detail in enumerate(details):
            if int(detail.group(1)) != bug_no:
                continue
            end = details[index + 1].start() if index + 1 < len(details) else len(text)
            detail_statuses.extend(re.findall(r"(?m)^- \*\*Status\*\*:\s*(.+?)\s*$", text[detail.end() : end]))
        rendered_key = _report_repair_status_key(rendered_status, rid)
        if not detail_statuses or any(
            _report_repair_status_key(status, rid) != rendered_key for status in detail_statuses
        ):
            raise InvalidRepairRequest(f"report Entry {bug_no} table/detail repair status is inconsistent")

        matches = list(rr_dir.rglob(f"{rid}.md")) if rr_dir.is_dir() and not rr_dir.is_symlink() else []
        if len(matches) != 1:
            raise InvalidRepairRequest(f"report repair reference {rid} resolves to {len(matches)} files")
        expected_path = rr_dir / f"{rid}.md"
        expected_status = "OPEN"
        if deferred is not None:
            expected_path = rr_dir / "deferred" / f"{rid}.md"
            expected_status = "DEFERRED"
        path = matches[0]
        if path != expected_path or path.is_symlink():
            raise InvalidRepairRequest(f"report repair reference {rid} must be {expected_path.relative_to(rr_dir)}")
        statuses = _rr_field_text(path.read_text(), "status")
        if statuses != [expected_status]:
            raise InvalidRepairRequest(
                f"report repair reference {rid} requires status {expected_status}, found "
                f"{statuses[0] if len(statuses) == 1 else '<invalid>'}"
            )


def snapshot_terminal_rr_audit(cfg: ConfirmConfig) -> dict[str, TerminalRRSnapshot]:
    """Capture terminal bytes and active identity after identity preflight."""
    rr_dir = cfg.ws.work_dir(cfg.name) / "spec" / "repair-requests"
    if not rr_dir.is_dir() or rr_dir.is_symlink():
        return {}
    snapshot: dict[str, TerminalRRSnapshot] = {}
    for path in sorted(rr_dir.rglob("RR-*.md")):
        text = path.read_text()
        statuses = _rr_field_text(text, "status")
        ids = _rr_field_text(text, "id")
        finding_ids = _rr_field_text(text, "finding_id")
        if len(ids) != 1 or len(finding_ids) != 1 or len(statuses) != 1 or ids[0] in snapshot:
            raise InvalidRepairRequest(f"repair audit {path.name} has a duplicate or invalid identity")
        snapshot[ids[0]] = TerminalRRSnapshot(
            str(path.relative_to(rr_dir)),
            path.read_bytes(),
            finding_ids[0],
            statuses[0],
        )
    return snapshot


def _atomic_replace_rr_bytes(path: Path, content: bytes) -> None:
    tmp = path.with_name(f".{path.name}.{os.getpid()}.{threading.get_ident()}.{secrets.token_hex(4)}.tmp")
    try:
        with tmp.open("xb") as fh:
            fh.write(content)
            fh.flush()
            os.fsync(fh.fileno())
        os.replace(tmp, path)
    finally:
        tmp.unlink(missing_ok=True)


def _remove_rr_path(path: Path) -> None:
    if path.is_symlink() or path.is_file():
        path.unlink(missing_ok=True)
    elif path.exists():
        shutil.rmtree(path)


def restore_terminal_rr_audit(
    cfg: ConfirmConfig,
    snapshot: dict[str, TerminalRRSnapshot],
) -> list[str]:
    """Restore terminal paths/bytes and report every attempted mutation."""
    if not snapshot:
        return []
    rr_dir = cfg.ws.work_dir(cfg.name) / "spec" / "repair-requests"
    if rr_dir.is_symlink() or (rr_dir.exists() and not rr_dir.is_dir()):
        _remove_rr_path(rr_dir)
    rr_dir.mkdir(parents=True, exist_ok=True)
    violations: list[str] = []
    for rid, saved in snapshot.items():
        expected = rr_dir / saved.relative_path
        changed = False
        for path in list(rr_dir.rglob(f"{rid}.md")):
            if path != expected:
                _remove_rr_path(path)
                changed = True
        if expected.parent.is_symlink() or (expected.parent.exists() and not expected.parent.is_dir()):
            _remove_rr_path(expected.parent)
        expected.parent.mkdir(parents=True, exist_ok=True)
        current = None
        current_identity: tuple[list[str], list[str], list[str]] | None = None
        if expected.is_file() and not expected.is_symlink():
            current = expected.read_bytes()
            text = current.decode(errors="replace")
            current_identity = (
                _rr_field_text(text, "id"),
                _rr_field_text(text, "finding_id"),
                _rr_field_text(text, "status"),
            )
        expected_identity = ([rid], [saved.finding_id], [saved.status])
        terminal_changed = saved.status in {"CONSUMED", "DEFERRED"} and current != saved.content
        active_identity_changed = saved.status in {"OPEN", "IN_REPAIR"} and current_identity != expected_identity
        if terminal_changed or active_identity_changed:
            if expected.exists() and expected.is_dir() and not expected.is_symlink():
                shutil.rmtree(expected)
            _atomic_replace_rr_bytes(expected, saved.content)
            changed = True
        if changed:
            kind = "terminal audit" if saved.status in {"CONSUMED", "DEFERRED"} else "active identity"
            violations.append(f"{rid} {kind} was modified, moved, or deleted and was restored")
    return violations


def ensure_rr_stable_identities(
    cfg: ConfirmConfig,
    *,
    verify_against_report: bool = False,
    require_active_report_link: bool = False,
) -> None:
    """Validate/migrate every RR before legacy output or parallel reuse.

    The legacy Phase-4 launcher calls this after its agent exits; the parallel
    allocator calls it before looking up an existing request.  Keeping the same
    fail-closed implementation on both paths makes switching modes safe.
    """
    rr_dir = cfg.ws.work_dir(cfg.name) / "spec" / "repair-requests"
    if not rr_dir.exists():
        return
    if rr_dir.is_symlink() or not rr_dir.is_dir():
        raise InvalidRepairRequest("repair-requests must be a real directory")
    with _rr_lock:
        _ensure_rr_stable_identities(
            cfg,
            rr_dir,
            verify_against_report=verify_against_report,
            require_active_report_link=require_active_report_link,
        )


def allocate_rr(cfg: ConfirmConfig, o: Outcome) -> str:
    """Serially assign the next RR-NNN and file the agent-authored request."""
    draft = _read_repair_draft(cfg, o.finding)
    body = draft.raw
    rr_dir = cfg.ws.work_dir(cfg.name) / "spec" / "repair-requests"
    with _rr_lock:
        rr_dir.mkdir(parents=True, exist_ok=True)
        ensure_rr_stable_identities(cfg)
        # Confirmation generation, repo identity, adapter, and prompts decide
        # whether Phase 4 must run again; they do not by themselves describe a
        # different repair. Terminal DEFERRED requests reopen only when this
        # finding's raw handoff changes.
        allocation_key = _repair_allocation_key(cfg, o.finding.id, draft)
        records: list[tuple[str, Path, str, str, str]] = []
        for path in rr_dir.rglob("RR-*.md"):
            text = path.read_text(errors="replace")
            keys = _rr_field_text(text, "allocation_key")
            statuses = _rr_field_text(text, "status")
            ids = _rr_field_text(text, "id")
            finding_ids = _rr_field_text(text, "finding_id")
            same_finding = o.finding.id in finding_ids
            same_allocation = allocation_key in keys
            if not same_finding and not same_allocation:
                continue
            if same_allocation and not same_finding:
                raise InvalidRepairRequest(f"existing allocation key has wrong finding_id for {o.finding.id}")
            if path.is_symlink():
                raise InvalidRepairRequest(f"existing allocation for {o.finding.id} must not be a symlink")
            if finding_ids != [o.finding.id]:
                raise InvalidRepairRequest(f"existing allocation for {o.finding.id} has invalid finding_id")
            if len(keys) != 1:
                raise InvalidRepairRequest(f"existing allocation for {o.finding.id} has invalid allocation_key")
            status = statuses[0] if len(statuses) == 1 else ""
            if status not in {"OPEN", "IN_REPAIR", "DEFERRED", "CONSUMED"}:
                raise InvalidRepairRequest(
                    f"existing repair request for {o.finding.id} has invalid status {status or '<missing>'}"
                )
            if len(ids) != 1 or path.name != f"{ids[0]}.md":
                raise InvalidRepairRequest(f"existing allocation for {o.finding.id} has inconsistent id")
            expected_parent = rr_dir / "deferred" if status == "DEFERRED" else rr_dir
            if path.parent != expected_parent:
                raise InvalidRepairRequest(
                    f"existing allocation for {o.finding.id} has invalid location for status {status}"
                )
            rounds = _rr_field_text(text, "round")
            if len(rounds) != 1 or not rounds[0].isdigit():
                raise InvalidRepairRequest(f"existing allocation for {o.finding.id} has invalid round")
            try:
                existing_key = _repair_allocation_key(cfg, o.finding.id, _repair_draft_from_request(text))
            except InvalidRepairRequest:
                # A malformed body cannot prove semantic equality. OPEN will be
                # refreshed from the valid draft; DEFERRED remains immutable and
                # a new OPEN id is allocated.
                existing_key = ""
            records.append((ids[0], path, text, status, existing_key))

        active = [record for record in records if record[3] in {"OPEN", "IN_REPAIR"}]
        if len(active) > 1:
            raise InvalidRepairRequest(f"multiple active repair requests already exist for {o.finding.id}")
        if active:
            rid, path, text, status, old_key = active[0]
            if status == "IN_REPAIR":
                raise InvalidRepairRequest(
                    f"existing repair request {rid} for {o.finding.id} is IN_REPAIR and cannot be refreshed"
                )
            current_bug_ids = _rr_field_text(text, "bug_id")
            if len(current_bug_ids) != 1:
                raise InvalidRepairRequest(f"existing repair request {rid} has invalid bug_id")
            expected_bug_id = f"Bug {o.bug_no}" if o.bug_no > 0 else current_bug_ids[0]
            bug_changed = current_bug_ids != [expected_bug_id]
            semantic_changed = old_key != allocation_key
            if semantic_changed or bug_changed:
                round_ = int(_rr_field_text(text, "round")[0])
                history = _rr_history(text, round_)
                if semantic_changed:
                    history.append(f"- r{round_} (phase4-confirm): refreshed semantic payload for {o.finding.id}")
                updated = _merge_rr(
                    rid,
                    expected_bug_id,
                    str(o.finding.data.get("counterexample") or ""),
                    body,
                    finding_id=o.finding.id,
                    allocation_key=allocation_key,
                    status="OPEN",
                    round_=round_,
                    history=history,
                )
                _atomic_replace_rr(path, updated)
            return rid

        exact_deferred = [record for record in records if record[3] == "DEFERRED" and record[4] == allocation_key]
        if len(exact_deferred) > 1:
            raise InvalidRepairRequest(f"multiple deferred allocations match {o.finding.id}")
        if exact_deferred:
            return exact_deferred[0][0]

        nums = [int(m.group(1)) for p in rr_dir.rglob("RR-*.md") if (m := re.fullmatch(r"RR-(\d+)\.md", p.name))]
        next_num = max(nums, default=0) + 1
        cx = str(o.finding.data.get("counterexample") or "")
        # bug_id is the legacy report display label used by the RR ledger;
        # finding_id separately preserves the stable raw id.
        rid = f"RR-{next_num:03d}"
        merged = _merge_rr(
            rid,
            f"Bug {o.bug_no}",
            cx,
            body,
            finding_id=o.finding.id,
            allocation_key=allocation_key,
            history=_prior_attempt_history(o.finding.id, records) if records else None,
        )
        try:
            # Final guard against an external writer racing the in-process
            # lock. The hard-link publish is atomic and non-overwriting, so
            # readers never observe an empty/partial final RR.
            _atomic_create_rr(rr_dir / f"{rid}.md", merged)
        except FileExistsError:
            # Another dispatcher won the cross-process publish race. Rescan its
            # complete file before choosing/reusing an id; blindly incrementing
            # could create two active requests for one finding.
            return allocate_rr(cfg, o)
    return rid


# ── step 0: consolidate + dedup the two finding sources into candidates.json ──


def _scenario_refs(value: Any) -> set[str]:
    if isinstance(value, int):
        return {f"Scenario {value}"}
    if not isinstance(value, str):
        return set()
    if value.strip().isdigit():
        return {f"Scenario {int(value.strip())}"}
    return {f"Scenario {number}" for number in re.findall(r"\bScenario\s+(\d+)\b", value, re.I)}


def _validate_candidates(
    path: Path,
    expected_mc_ids: set[str] | dict[str, dict[str, Any]] | None = None,
    expected_scenarios: set[str] | None = None,
) -> list[str]:
    """Structural-minimum validation of candidates.json: only what would break
    the per-finding fan-out (unusable id, id collision, unroutable source). The
    stricter completeness / scenario-dedup / MC-immutability checks were removed on
    purpose — they only fail-closed (withhold) an otherwise-runnable batch without
    improving any verdict, and rejected sound consolidations (a scenario partly
    absorbed into an MC candidate while its distinct-site residual is emitted as a
    CR candidate is legitimate). Per-finding confirmation tolerates imperfect
    input; a weak candidate surfaces there, not as a whole-batch stop."""
    del expected_mc_ids, expected_scenarios  # intentionally no longer enforced
    errs: list[str] = []
    try:
        doc = json.loads(path.read_text())
    except (OSError, ValueError) as e:
        return [f"not valid JSON: {e}"]
    if not isinstance(doc, dict):
        return ["top level is not an object"]
    findings = doc.get("findings")
    if not isinstance(findings, list):
        return ["'findings' missing or not a list"]
    seen: set[str] = set()
    for i, f in enumerate(findings):
        where = f"findings[{i}]"
        if not isinstance(f, dict):
            errs.append(f"{where}: not an object")
            continue
        fid = f.get("id")
        if not isinstance(fid, str) or not fid or len(fid) > 128 or set(fid) - ID_CHARS or fid in {".", ".."}:
            errs.append(f"{where}: id missing or not filesystem-safe: {fid!r}")
        elif fid in seen:
            errs.append(f"{where}: duplicate id {fid!r}")
        else:
            seen.add(fid)
        if f.get("source") not in VALID_SOURCES:
            errs.append(f"{where}: source not in {VALID_SOURCES}: {f.get('source')!r}")
    return errs


def _expected_mc_ids(spec_dir: Path) -> tuple[dict[str, dict[str, Any]] | None, list[str]]:
    path = spec_dir / "findings.json"
    if not path.is_file():
        return None, []
    try:
        doc = json.loads(path.read_text())
    except (OSError, ValueError) as exc:
        return None, [f"invalid findings.json: {exc}"]
    findings = doc.get("findings") if isinstance(doc, dict) else None
    if not isinstance(findings, list):
        return None, ["invalid findings.json: 'findings' missing or not a list"]
    findings_by_id: dict[str, dict[str, Any]] = {}
    errs: list[str] = []
    for i, finding in enumerate(findings):
        fid = finding.get("id") if isinstance(finding, dict) else None
        if not isinstance(fid, str) or not fid:
            errs.append(f"invalid findings.json: findings[{i}] has no id")
        elif fid in findings_by_id:
            errs.append(f"invalid findings.json: duplicate id {fid!r}")
        else:
            findings_by_id[fid] = finding
            if not fid.startswith("MC-") or set(fid) - ID_CHARS or fid in {".", ".."}:
                errs.append(f"invalid findings.json: unsafe model-checking id {fid!r}")
            if finding.get("source") != "model-checking":
                errs.append(f"invalid findings.json: {fid} source must be 'model-checking'")
            for field in ("invariant", "config", "counterexample"):
                if not isinstance(finding.get(field), str) or not str(finding[field]).strip():
                    errs.append(f"invalid findings.json: {fid} requires non-empty {field}")
            counterexample = finding.get("counterexample")
            if isinstance(counterexample, str) and counterexample.strip():
                raw = Path(counterexample)
                if raw.is_absolute() or ".." in raw.parts:
                    errs.append(f"invalid findings.json: {fid} counterexample must stay under the work directory")
                else:
                    work_dir = spec_dir.parent.resolve()
                    cx = (work_dir / raw).resolve()
                    try:
                        cx.relative_to(work_dir)
                    except ValueError:
                        errs.append(f"invalid findings.json: {fid} counterexample escapes the work directory")
                    else:
                        if not cx.is_file() or cx.stat().st_size == 0:
                            errs.append(f"invalid findings.json: {fid} counterexample is missing or empty")
    return findings_by_id, errs


def _expected_brief_scenarios(work: Path) -> set[str] | None:
    text = "\n".join(path.read_text(errors="replace") for path in modeling_brief.documents(work))
    return {f"Scenario {number}" for number in re.findall(r"(?im)^#{2,4}\s+Scenario\s+(\d+)\s*:", text)}


def _candidate_fingerprint(cfg: ConfirmConfig) -> str:
    wd = cfg.ws.work_dir(cfg.name)
    spec_dir = wd / "spec"
    prompts = Path(__file__).resolve().parent / "prompts" / "confirmation"
    sources: list[tuple[str, Path]] = [
        ("brief", wd / "modeling-brief.md"),
        *((f"brief:{path.name}", path) for path in modeling_brief.companions(wd)),
        ("schema", SKILLS / "validation-workflow" / "references" / "findings-json-format.md"),
        ("ledger", modeling_brief.ledger(wd)),
    ]
    if not cfg.scenarios_only:
        # A Scenario-only pass ignores model outputs, so they do not bind it.
        sources += [("findings", spec_dir / "findings.json"), ("bug_report", spec_dir / "bug-report.md")]
    if cfg.after_scenarios:
        sources += [
            ("prompt", prompts / "consolidate-after-scenarios.md"),
            ("sealed", wd / confirm_first.STATE),
        ]
    else:
        sources.append(("prompt", prompts / "consolidate.md"))
        sources.append(("ledger_prompt", prompts / "consolidate-ledger-gaps.md"))
    files = {label: path.read_text(errors="replace") if path.is_file() else "" for label, path in sources}
    identity: dict[str, Any] = {
        "version": _CACHE_VERSION,
        "generation": _generation_content(cfg),
        "prompt_extra": cfg.prompt_extra,
        "adapter": _adapter_identity(cfg),
        "claude_alias": cfg.claude_alias,
        "max_turns": cfg.max_turns,
        "tuning": _tuning_identity(cfg),
        "files": files,
    }
    if cfg.scenarios_only or cfg.after_scenarios:
        identity["mode"] = "scenarios-only" if cfg.scenarios_only else "after-scenarios"
    return _digest(identity)


def _candidate_output_digest(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def _candidate_cache_valid(
    cfg: ConfirmConfig,
    out: Path,
    expected: set[str] | dict[str, dict[str, Any]] | None,
    expected_scenarios: set[str] | None = None,
) -> bool:
    if _validate_candidates(out, expected, expected_scenarios):
        return False
    sidecar = out.parent / _CANDIDATE_CACHE
    if not sidecar.is_file():
        # A candidates-only workspace is an explicit caller-provided input (and
        # is useful for unit/in-process callers). Real consolidation inputs need
        # a dispatcher-owned sidecar before they may be reused.
        wd = cfg.ws.work_dir(cfg.name)
        has_sources = any(
            path.is_file()
            for path in (out.parent / "findings.json", out.parent / "bug-report.md", *modeling_brief.documents(wd))
        )
        return not has_sources and not (out.parent / "confirmation-generation.json").is_file()
    try:
        meta = json.loads(sidecar.read_text())
        return bool(
            meta.get("cache_version") == _CACHE_VERSION
            and meta.get("fingerprint") == _candidate_fingerprint(cfg)
            and meta.get("output_digest") == _candidate_output_digest(out)
        )
    except (OSError, ValueError, TypeError):
        return False


def _write_candidate_cache(cfg: ConfirmConfig, out: Path) -> None:
    sidecar = out.parent / _CANDIDATE_CACHE
    tmp = sidecar.with_suffix(sidecar.suffix + ".tmp")
    tmp.write_text(
        json.dumps(
            {
                "cache_version": _CACHE_VERSION,
                "fingerprint": _candidate_fingerprint(cfg),
                "output_digest": _candidate_output_digest(out),
            },
            sort_keys=True,
        )
    )
    tmp.replace(sidecar)


def _run_consolidate_agent(
    cfg: ConfirmConfig,
    prompt: str,
    out: Path,
    resume_logical: tuple[str, ...],
    *,
    stem: str = "consolidate",
    stale: tuple[Path, ...] = (),
) -> None:
    """Run one consolidation agent that writes ``out``. Raises RateLimited on
    exit 75 and ConsolidateFailed on any other nonzero exit."""
    wd = cfg.ws.work_dir(cfg.name)
    spec_dir = wd / "spec"
    spec_dir.mkdir(parents=True, exist_ok=True)
    policy_state = cfg.policy_state(("consolidate",), prompt)
    fresh = policy_state.invocation_attempt == 0 and not resumelib.has_prefix(resume_logical)
    if fresh:
        # Do not let a fresh failed agent make stale output look fresh. An exact
        # rc75 continuation, however, may need candidates already written by its
        # still-live native session, so the replay must not delete them.
        out.unlink(missing_ok=True)
        (spec_dir / _CANDIDATE_CACHE).unlink(missing_ok=True)
        for path in stale:
            path.unlink(missing_ok=True)
    run_cwd = _consolidate_cwd(wd, fresh=fresh)
    try:
        rc, _ = run_agent_blocking(
            cfg.adapter,
            prompt,
            spec_dir / f".{stem}.prompt.md",
            spec_dir / f".{stem}.log",
            phase_key=PHASE_KEY,
            work_dir=wd,
            cwd=run_cwd,
            claude_alias=cfg.claude_alias,
            max_turns=cfg.max_turns,
            model=cfg.model,
            effort=cfg.effort,
            codex_profile=cfg.codex_profile,
            policy_retries=cfg.policy_retries,
            transient_resumes=cfg.transient_resumes,
            policy_state=policy_state,
            resume_logical=resume_logical,
            resume_phase=PHASE_KEY,
            resume_target=cfg.name,
            resume_kind="consolidate",
            manual_prompt_extra=cfg.resume_prompt_extra,
        )
    except BaseException:
        cfg.clear_policy_states(("consolidate",))
        raise
    if rc == 75:
        raise RateLimited(f"{cfg.name} consolidate")
    cfg.clear_policy_states(("consolidate",))
    if rc != 0:
        out.unlink(missing_ok=True)
        raise ConsolidateFailed(f"consolidate adapter exited {rc}")


_LEDGER_COMPLETION_ROUNDS = 2
_LEDGER_COVERAGE = "ledger-coverage.json"


def _ledger_source(wd: Path) -> str:
    path = modeling_brief.ledger(wd)
    if path.is_file():
        return f"`{path}` (the brief's § 6.2 Defect Ledger as JSON; read every entry)."
    return (
        "none written. If the Modeling Brief lists concrete findings outside its Scenarios "
        "(for example § 6 tables), treat each such row as a ledger row and keep its own ID."
    )


def _ledger_ids(wd: Path) -> list[str] | None:
    """Row ids of the defect ledger, or None when there is no readable ledger."""
    try:
        doc = json.loads(modeling_brief.ledger(wd).read_text())
    except (OSError, ValueError):
        return None
    rows = doc.get("defects") if isinstance(doc, dict) else None
    if not isinstance(rows, list):
        return None
    ids: list[str] = []
    for row in rows:
        rid = row.get("id") if isinstance(row, dict) else None
        if isinstance(rid, str) and rid.strip() and rid.strip() not in ids:
            ids.append(rid.strip())
    return ids


def _candidate_ids(candidates: Path) -> list[str]:
    """Ids of the candidates in a candidates.json; empty when it is unreadable."""
    try:
        doc = json.loads(candidates.read_text())
    except (OSError, ValueError):
        return []
    findings = doc.get("findings") if isinstance(doc, dict) else None
    if not isinstance(findings, list):
        return []
    return [f["id"] for f in findings if isinstance(f, dict) and isinstance(f.get("id"), str)]


def _ledger_gaps(ids: list[str], candidates: Path) -> list[str]:
    """Ledger rows that are not covered. A row ``<rid>`` is covered by its own candidate
    ``CR-<rid>``, by a model-checking candidate that lists it in ``ledger_ids``, or by a
    ``ledger_dispositions`` entry that gives a reason. A code-review Scenario candidate
    listing the row in its ``ledger_ids`` does not cover it: the row would be confirmed
    only as part of the Scenario, which is the bundling the ledger exists to prevent."""
    try:
        doc = json.loads(candidates.read_text())
    except (OSError, ValueError):
        return list(ids)
    if not isinstance(doc, dict):
        return list(ids)
    covered: set[str] = set()
    for cand in doc.get("findings") or []:
        if not isinstance(cand, dict):
            continue
        cid = cand.get("id")
        if isinstance(cid, str) and cid.startswith("CR-"):
            covered.add(cid.removeprefix("CR-"))
        if cand.get("source") == "model-checking" and isinstance(cand.get("ledger_ids"), list):
            covered.update(x.strip() for x in cand["ledger_ids"] if isinstance(x, str))
    for disp in doc.get("ledger_dispositions") or []:
        if isinstance(disp, dict) and isinstance(disp.get("id"), str) and str(disp.get("reason") or "").strip():
            covered.add(disp["id"].strip())
    return [rid for rid in ids if rid not in covered]


def _close_ledger_gaps(cfg: ConfirmConfig, out: Path) -> None:
    """Non-blocking completeness check: every defect-ledger row needs coverage as defined by
    ``_ledger_gaps``. Missing rows go back to the consolidation agent for at most two rounds;
    a round's output replaces candidates.json only if it is valid and keeps every existing
    candidate id. Whatever is still missing is reported, and the batch proceeds."""
    wd = cfg.ws.work_dir(cfg.name)
    spec_dir = wd / "spec"
    report = spec_dir / _LEDGER_COVERAGE
    ids = _ledger_ids(wd)
    if ids is None:
        report.unlink(missing_ok=True)
        return
    missing = _ledger_gaps(ids, out)
    rounds = 0
    while missing and rounds < _LEDGER_COMPLETION_ROUNDS:
        rounds += 1
        fixed = spec_dir / ".candidates-ledger-fix.json"
        logical = ("confirm", cfg.name, f"consolidate-ledger-{rounds}")
        prompt = (
            render(
                "confirmation/consolidate-ledger-gaps",
                name=cfg.name,
                current=str(out),
                ledger=str(modeling_brief.ledger(wd)),
                missing=", ".join(missing),
                out=str(fixed),
            )
            + cfg.prompt_extra
        )
        _log(f"  {cfg.name}: {len(missing)} defect-ledger row(s) lack a candidate; completion round {rounds}")
        try:
            _run_consolidate_agent(cfg, prompt, fixed, logical, stem=f"consolidate-ledger-{rounds}")
        except ConsolidateFailed as exc:
            _log(f"  {cfg.name}: ledger completion round {rounds} failed ({exc}); keeping the current candidates")
            break
        resumelib.complete_turn(logical, allow_previous_owner=resumelib.manual_mode())
        if not fixed.is_file() or _validate_candidates(fixed):
            fixed.unlink(missing_ok=True)
            _log(f"  {cfg.name}: ledger completion round {rounds} wrote no valid candidates; keeping the current ones")
        elif dropped := sorted(set(_candidate_ids(out)) - set(_candidate_ids(fixed))):
            fixed.unlink(missing_ok=True)
            _log(
                f"  {cfg.name}: ledger completion round {rounds} dropped existing candidate(s) "
                f"{', '.join(dropped)}; keeping the current ones"
            )
        else:
            fixed.replace(out)
        missing = _ledger_gaps(ids, out)
    report.write_text(
        json.dumps({"ledger_rows": len(ids), "missing": missing, "completion_rounds": rounds}, indent=2) + "\n"
    )
    if missing:
        _log(
            f"  WARNING {cfg.name}: {len(missing)} of {len(ids)} defect-ledger row(s) still have no candidate "
            f"or disposition after {rounds} completion round(s): {', '.join(missing)}"
        )
    else:
        _log(f"  {cfg.name}: all {len(ids)} defect-ledger rows have a candidate or a recorded disposition")


def consolidate(cfg: ConfirmConfig) -> None:
    """Phase-4 step 0: one agent merges MC (bug-report/findings.json) with
    code-review Scenarios (modeling-brief) and dedups them into candidates.json.
    Idempotent: a present-and-valid candidates.json is reused. Raises
    RateLimited on exit 75; raises RuntimeError if the output is missing/invalid."""
    if cfg.after_scenarios:
        _consolidate_after_scenarios(cfg)
        return
    wd = cfg.ws.work_dir(cfg.name)
    spec_dir = wd / "spec"
    out = spec_dir / "candidates.json"
    # A Scenario-only pass runs before any model exists. It ignores model
    # outputs even when a reused work directory still holds them.
    expected_mc_ids, source_errs = (None, []) if cfg.scenarios_only else _expected_mc_ids(spec_dir)
    external_candidates = (
        out.is_file()
        and not (spec_dir / "findings.json").is_file()
        and not (spec_dir / "bug-report.md").is_file()
        and not modeling_brief.documents(wd)
        and not (spec_dir / "confirmation-generation.json").is_file()
    )
    expected_scenarios = None if external_candidates else _expected_brief_scenarios(wd)
    resume_logical = ("confirm", cfg.name, "consolidate")
    if source_errs:
        raise ConsolidateFailed(f"invalid model-checking input for {cfg.name}: {source_errs[0]}")
    if out.is_file() and _candidate_cache_valid(cfg, out, expected_mc_ids, expected_scenarios):
        cfg.clear_policy_states(("consolidate",))
        resumelib.complete_turn(resume_logical, allow_previous_owner=resumelib.manual_mode())
        _log(f"  {cfg.name}: candidates.json present and valid — skipping consolidate")
        return
    if cfg.scenarios_only:
        mc_src = "none. This pass confirms the Scenarios before any model exists, so emit only code-review candidates."
    else:
        bug_report = spec_dir / "bug-report.md"
        findings_json = spec_dir / "findings.json"
        mc_src = (
            f"`{findings_json}` (structured MC findings — prefer this)"
            if findings_json.is_file()
            else f"`{bug_report}`"
        )
    prompt = (
        render(
            "confirmation/consolidate",
            name=cfg.name,
            mc_src=mc_src,
            brief=modeling_brief.listing(wd),
            ledger=_ledger_source(wd),
            out=str(out),
            validation_workflow_skill=prompt_skill_ids("validation-workflow"),
        )
        + cfg.prompt_extra
    )
    if cfg.dry_run:
        _log(f"  {cfg.name}: [DRY] consolidate → {out}")
        return
    _run_consolidate_agent(cfg, prompt, out, resume_logical)
    errs = (
        _validate_candidates(out, expected_mc_ids, expected_scenarios)
        if out.is_file()
        else ["no candidates.json produced"]
    )
    if errs:
        if out.is_file():
            out.unlink()  # drop the invalid file so load_findings does not choke on it
        raise ConsolidateFailed(f"no valid candidates.json for {cfg.name}: {errs[0]}")
    resumelib.complete_turn(resume_logical, allow_previous_owner=resumelib.manual_mode())
    _close_ledger_gaps(cfg, out)
    _write_candidate_cache(cfg, out)
    doc = json.loads(out.read_text())
    cand = doc.get("findings", [])
    n_merged = sum(1 for c in cand if c.get("dedup_note"))
    _log(f"  {cfg.name}: consolidated {len(cand)} candidates ({n_merged} absorbed a code-review dup)")


def _consolidate_after_scenarios(cfg: ConfirmConfig) -> None:
    """Step 0 after a sealed Scenario confirmation (--confirm-first=continue).

    The agent lists the model-checking findings and marks the sealed Scenario
    candidates each one repeats. The dispatcher then merges the sealed
    candidates in; their verdicts are carried, not confirmed again."""
    wd = cfg.ws.work_dir(cfg.name)
    spec_dir = wd / "spec"
    out = spec_dir / "candidates.json"
    raw = wd / confirm_first.MODEL_CANDIDATES
    try:
        sealed = confirm_first.load(wd)
    except confirm_first.SealError as exc:
        raise ConsolidateFailed(str(exc)) from exc
    _, source_errs = _expected_mc_ids(spec_dir)
    if source_errs:
        raise ConsolidateFailed(f"invalid model-checking input for {cfg.name}: {source_errs[0]}")
    resume_logical = ("confirm", cfg.name, "consolidate-after-scenarios")
    if out.is_file() and _candidate_cache_valid(cfg, out, None):
        cfg.clear_policy_states(("consolidate",))
        resumelib.complete_turn(resume_logical, allow_previous_owner=resumelib.manual_mode())
        _log(f"  {cfg.name}: candidates.json present and valid — skipping consolidate")
        return
    findings_json = spec_dir / "findings.json"
    bug_report = spec_dir / "bug-report.md"
    if cfg.dry_run:
        _log(f"  {cfg.name}: [DRY] match model checking to the sealed Scenario results → {out}")
        return
    if findings_json.is_file() or bug_report.is_file():
        mc_src = (
            f"`{findings_json}` (structured MC findings — prefer this)"
            if findings_json.is_file()
            else f"`{bug_report}`"
        )
        prompt = (
            render(
                "confirmation/consolidate-after-scenarios",
                name=cfg.name,
                mc_src=mc_src,
                scenario_candidates=str(wd / confirm_first.CANDIDATES),
                scenario_report=str(wd / confirm_first.REPORT),
                out=str(raw),
                validation_workflow_skill=prompt_skill_ids("validation-workflow"),
            )
            + cfg.prompt_extra
        )
        _run_consolidate_agent(
            cfg,
            prompt,
            raw,
            resume_logical,
            stem="consolidate-after-scenarios",
            stale=(out,),
        )
        try:
            doc = json.loads(raw.read_text())
        except (OSError, ValueError) as exc:
            raise ConsolidateFailed(f"no valid {confirm_first.MODEL_CANDIDATES} for {cfg.name}: {exc}") from exc
        model = doc.get("findings") if isinstance(doc, dict) else None
        if not isinstance(model, list):
            raise ConsolidateFailed(f"no valid {confirm_first.MODEL_CANDIDATES} for {cfg.name}: 'findings' missing")
    else:
        model = []
    merged, warnings = confirm_first.merge(model, sealed)
    for warning in warnings:
        _log(f"  {cfg.name}: WARNING: {warning}")
    spec_dir.mkdir(parents=True, exist_ok=True)
    tmp = out.with_name(f".{out.name}.{secrets.token_hex(4)}.tmp")
    tmp.write_text(json.dumps(merged, ensure_ascii=False, indent=2) + "\n")
    errs = _validate_candidates(tmp)
    if errs:
        tmp.unlink(missing_ok=True)
        raise ConsolidateFailed(f"no valid candidates.json for {cfg.name}: {errs[0]}")
    tmp.replace(out)
    _write_candidate_cache(cfg, out)
    resumelib.complete_turn(resume_logical, allow_previous_owner=resumelib.manual_mode())
    covered = len(confirm_first.covered_ids(merged))
    model_count = len(merged["findings"]) - len(sealed.candidates)
    _log(
        f"  {cfg.name}: {model_count + covered} model-checking candidate(s); {covered} repeat an earlier "
        f"confirmed defect and reuse its verdict; {len(sealed.candidates)} Scenario verdict(s) carried"
    )


# ── aggregation → confirmed-bugs.md ──────────────────────────────────────────


def _novelty(body: str) -> str:
    """Parse the Reproducer's per-bug Novelty: NEW / KNOWN-unfixed / KNOWN-fixed.
    Missing claims stay UNKNOWN; absence is not evidence that a bug is new."""
    claims = re.findall(r"(?im)^\s*-?\s*\*\*Novelty\*\*:\s*([^\r\n]+)", body)
    if not claims:
        return "UNKNOWN"
    claim = claims[-1]
    kind = re.match(r"\s*(NEW|KNOWN)\b", claim, re.IGNORECASE)
    if not kind:
        return "UNKNOWN"
    if kind.group(1).upper() == "NEW":
        return "NEW"
    # Bind fix-status to the same (last) Novelty declaration. An older claim's
    # metadata must not leak into a debate correction.
    fix = re.search(r"fix-status:\s*(unfixed|fixed)", claim, re.IGNORECASE)
    if not fix:
        return "UNKNOWN"
    return "KNOWN-fixed" if fix.group(1).lower() == "fixed" else "KNOWN-unfixed"


def _report_body(body: str) -> str:
    """Prevent nested agent prose from injecting canonical report records."""
    lines: list[str] = []
    for line in body.splitlines():
        if re.match(r"^\s*VERDICT\s*:", line, re.I):
            continue
        if _REPORT_STATUS_FIELD_RE.match(line):
            continue
        if re.match(r"^##\s+(?:Bug|Entry)\s+\d+\s*:", line, re.I):
            line = "\\" + line
        lines.append(line)
    return "\n".join(lines).strip()


def _label_historical_verdict(finding: Finding) -> None:
    path = finding.fdir / "verdict.md"
    if path.is_symlink() or not path.is_file():
        return
    notice = b"> Historical record. See [confirmed-bugs.md](../../confirmed-bugs.md) for the current result.\n\n"
    temporary = path.with_name(f".{path.name}.{secrets.token_hex(8)}.tmp")
    try:
        original = path.read_bytes()
        if original.startswith(notice):
            return
        temporary.write_bytes(notice + original)
        temporary.replace(path)
    except OSError as exc:
        with contextlib.suppress(OSError):
            _log(f"  WARNING: cannot label historical verdict {path}: {exc}")
    finally:
        with contextlib.suppress(OSError):
            temporary.unlink(missing_ok=True)


def aggregate(cfg: ConfirmConfig, outcomes: list[Outcome]) -> None:
    """Write the phase's confirmed-bugs.md from the per-finding outcomes. This is
    the canonical Phase-4 deliverable the classification phase (Phase 4b) and the
    repair loop read; A/B isolation is handled by the run dir, not by a separate
    filename. Headers are ``## Entry N:`` (integer N, table order) so Phase 4b's
    "one row per entry header" parsing aligns; the finding id (MC-1 / CR-2) is
    carried as a body field and a table column."""
    report = cfg.ws.work_dir(cfg.name) / "confirmed-bugs.md"

    def effective_status(outcome: Outcome) -> str:
        if outcome.status != "PENDING REPAIR" or outcome.rr is None:
            return outcome.status
        rr_dir = cfg.ws.work_dir(cfg.name) / "spec" / "repair-requests"
        deferred = rr_dir / "deferred" / f"{outcome.rr}.md"
        if not deferred.is_file():
            consumed = rr_dir / f"{outcome.rr}.md"
            if cfg.repair_round is not None and consumed.is_file():
                text = consumed.read_text(errors="replace")
                if _rr_field_text(text, "id") == [outcome.rr] and _rr_field_text(text, "status") == ["CONSUMED"]:
                    return "FALSE POSITIVE"
        else:
            text = deferred.read_text(errors="replace")
            if _rr_field_text(text, "id") == [outcome.rr] and _rr_field_text(text, "status") == ["DEFERRED"]:
                return "DEFERRED"
        return outcome.status

    effective = [(outcome, effective_status(outcome)) for outcome in outcomes]
    # A non-canonical status (e.g. INCOMPLETE from a finding whose confirmation
    # could not finish — infra error / rate limit) is rendered verbatim and simply
    # not counted as a bug/finding; it must never discard the whole report.
    incomplete = [o for o, status in effective if status not in CANON and status != "DEFERRED"]
    status_counts = {status: sum(effective_status == status for _, effective_status in effective) for status in CANON}
    deferred_count = sum(status == "DEFERRED" for _, status in effective)
    reproduced = [o for o, status in effective if status == "REPRODUCED"]
    nov = [_novelty(o.body) for o in reproduced]
    n_new = nov.count("NEW")
    n_known_unfixed = nov.count("KNOWN-unfixed")
    n_known_fixed = nov.count("KNOWN-fixed")
    n_unknown = nov.count("UNKNOWN")

    env_limited = [o for o, status in effective if status == "ENV_LIMITED"]
    masked = [o for o, status in effective if status == "MASKED"]

    lines = [f"# Confirmation Report — {cfg.name}", "", "## Final Result", ""]
    split = (
        f"Reproduced bugs: {len(reproduced)} = {n_new} NEW + {n_known_unfixed} KNOWN-unfixed"
        f" + {n_known_fixed} KNOWN-fixed + {n_unknown} UNKNOWN"
    )
    lines.append(split)
    # The "finding" tier — real defects that are not confirmed live bugs: real but
    # only triggerable in production (env-limited), or a real anomaly whose
    # consequence a safeguard currently masks. Reported separately so they are
    # neither miscounted as bugs nor lost as false positives.
    lines.append(f"Masked live findings: {len(masked)}")
    lines.append(f"Env-limited findings: {len(env_limited)}")
    lines.append(f"False positives: {status_counts['FALSE POSITIVE']}")
    lines.append(f"Dropped: {status_counts['DROPPED']}")
    lines.append(f"Needs more info: {status_counts['NEEDS MORE INFO']}")
    lines.append(f"Pending repair: {status_counts['PENDING REPAIR']}")
    lines.append(f"Incomplete: {len(incomplete)}")
    lines.append(f"Deferred: {deferred_count}")
    lines.append(f"Total disposition entries: {len(outcomes)}")
    lines.append(
        f"Dispositions: {len(outcomes)} total = {status_counts['REPRODUCED']} reproduced"
        f" + {status_counts['ENV_LIMITED']} env-limited + {status_counts['MASKED']} masked"
        f" + {status_counts['FALSE POSITIVE']} false-positive + {status_counts['NEEDS MORE INFO']} needs-more-info"
        f" + {status_counts['DROPPED']} dropped + {status_counts['PENDING REPAIR']} pending-repair"
        f" + {len(incomplete)} incomplete + {deferred_count} deferred"
    )
    lines.append("")
    lines.append("| Entry | Finding | Status | Counts as final bug? |")
    lines.append("|---|---|---|---|")
    for o, status in effective:
        if status == "DEFERRED":
            rendered_status = f"DEFERRED (repair loop exhausted; {o.rr} in deferred/)"
        elif status == "FALSE POSITIVE" and o.status == "PENDING REPAIR":
            rendered_status = status
        else:
            rr = f" ({o.rr})" if o.rr else ""
            rendered_status = f"{status}{rr}"
        counts = "yes" if status == "REPRODUCED" else "no"
        lines.append(f"| {o.bug_no} | {o.finding.id} | {rendered_status} | {counts} |")
    lines.append("")
    for o, status in effective:
        if status == "DEFERRED":
            rendered_status = f"DEFERRED (repair loop exhausted; {o.rr} in deferred/)"
        elif status == "FALSE POSITIVE" and o.status == "PENDING REPAIR":
            rendered_status = status
        else:
            rr = f" ({o.rr})" if o.rr else ""
            rendered_status = f"{status}{rr}"
        title = re.sub(r"[\r\n]+", " ", str(o.finding.data.get("title", ""))).strip()
        lines.append(f"## Entry {o.bug_no}: {title}")
        lines.append("")
        lines.append(f"- **Finding ID**: {o.finding.id}")
        lines.append(f"- **Status**: {rendered_status}")
        debate_summary = (
            "not run" if o.rounds == 0 else (f"{'consensus' if o.consensus else 'NO CONSENSUS'} in {o.rounds} round(s)")
        )
        lines.append(f"- **Debate**: {debate_summary}")
        lines.append(f"- **Transcript**: {o.finding.fdir / 'debate.md'}")
        lines.append("")
        lines.append(_report_body(o.body))
        lines.append("")
        lines.append("---")
        lines.append("")
    report.write_text("\n".join(lines))
    for outcome in outcomes:
        _label_historical_verdict(outcome.finding)
    _log(f"\nWrote {report}  ({len(outcomes)} findings, {len(reproduced)} reproduced)")


# ── driver ───────────────────────────────────────────────────────────────────


def _findings_from_data(cfg: ConfirmConfig, data: list[dict[str, Any]]) -> list[Finding]:
    return _findings_in(cfg.ws.work_dir(cfg.name), data)


def _findings_in(work_dir: Path, data: list[dict[str, Any]]) -> list[Finding]:
    conf_root = work_dir.absolute() / "confirmation"
    findings: list[Finding] = []
    for item in data:
        fid = str(item.get("id", ""))
        if not fid or set(fid) - ID_CHARS or fid in {".", ".."}:
            raise ConfirmationFailed(f"unsafe finding id: {fid!r}")
        findings.append(Finding(item, conf_root / fid))
    return findings


def _parse_report_status(value: str) -> tuple[str, str | None]:
    value = value.strip()
    if value in CANON or value == INCOMPLETE:
        return value, None
    pending = re.fullmatch(r"PENDING REPAIR \((RR-\d+)\)", value)
    if pending is not None:
        return "PENDING REPAIR", pending.group(1)
    deferred = re.fullmatch(r"DEFERRED \(repair loop exhausted; (RR-\d+) in deferred/\)", value)
    if deferred is not None:
        return "DEFERRED", deferred.group(1)
    raise ConfirmationFailed(f"cannot import prior report status {value!r}")


def _prior_report_catalog(cfg: ConfirmConfig) -> tuple[list[dict[str, Any]], list[Outcome]]:
    """Import a canonical Phase-4 report into the existing verdict model.

    Legacy confirmation remains a supported initial mode but did not write
    candidates.json or per-finding verdict.json. A scoped repair pass imports
    missing evidence from the canonical report so it can preserve the same
    findings while dispatching only the current MC violations.
    """
    report = cfg.ws.work_dir(cfg.name) / "confirmed-bugs.md"
    if report.is_symlink() or not report.is_file():
        return [], []
    text = report.read_text()
    rows = _report_table_rows(text)
    details = list(_REPORT_DETAIL_RE.finditer(text))
    if not rows and not details:
        return [], []
    if len(rows) != len(details):
        raise ConfirmationFailed("legacy confirmation report table/detail counts do not match")

    detail_by_number: dict[int, tuple[re.Match[str], int]] = {}
    for index, detail in enumerate(details):
        number = int(detail.group(1))
        if number in detail_by_number:
            raise ConfirmationFailed(f"legacy confirmation report repeats Entry {number}")
        end = details[index + 1].start() if index + 1 < len(details) else len(text)
        detail_by_number[number] = (detail, end)

    catalog: list[dict[str, Any]] = []
    outcomes: list[Outcome] = []
    seen_ids: set[str] = set()
    for row in rows:
        bug_no = int(row.group(1))
        finding_id = row.group(2).strip()
        if not finding_id or set(finding_id) - ID_CHARS or finding_id in {".", ".."} or finding_id in seen_ids:
            raise ConfirmationFailed(f"legacy confirmation report has invalid finding id {finding_id!r}")
        seen_ids.add(finding_id)
        detail_info = detail_by_number.get(bug_no)
        if detail_info is None:
            raise ConfirmationFailed(f"legacy confirmation report is missing Entry {bug_no}")
        detail, end = detail_info
        heading_end = text.find("\n", detail.end(), end)
        if heading_end < 0:
            heading_end = end
        title = text[detail.end() : heading_end].strip()
        block = text[heading_end:end].strip()
        detail_ids = re.findall(r"(?m)^- \*\*Finding ID\*\*:\s*([^\s]+)\s*$", block)
        if detail_ids != [finding_id]:
            raise ConfirmationFailed(f"legacy confirmation Entry {bug_no} does not match {finding_id}")
        status, rr = _parse_report_status(row.group(3))
        source_claims = re.findall(r"(?im)^\s*-\s*\*\*Source\*\*:\s*([^\r\n]+)", block)
        source_claim = source_claims[-1].strip().lower() if source_claims else ""
        if source_claim.startswith("mc") or finding_id.startswith("MC-"):
            source = "model-checking"
        elif source_claim.startswith("code review") or finding_id.startswith("CR-"):
            source = "code-review"
        else:
            raise ConfirmationFailed(f"legacy confirmation Entry {bug_no} has no usable Source")
        if status == "PENDING REPAIR" and source != "model-checking":
            raise ConfirmationFailed(f"legacy confirmation Entry {bug_no} has invalid repair source")

        data = {
            "id": finding_id,
            "source": source,
            "title": title,
            "summary": title,
        }
        finding = Finding(data, cfg.ws.work_dir(cfg.name).absolute() / "confirmation" / finding_id)
        body_lines = [
            line
            for line in block.splitlines()
            if not re.match(
                r"^\s*-\s*\*\*(?:Finding ID|Status|Debate|Transcript)\*\*:",
                line,
                re.I,
            )
        ]
        while body_lines and (not body_lines[-1].strip() or body_lines[-1].strip() == "---"):
            body_lines.pop()
        body = "\n".join(body_lines).strip() or "Imported evidence from the canonical legacy confirmation report."
        catalog.append(data)
        outcomes.append(Outcome(finding, status, True, 0, body, rr, bug_no))
    return catalog, outcomes


def _save_imported_verdict(outcome: Outcome) -> None:
    """Materialize legacy report evidence without making it a cache hit."""
    outcome.finding.fdir.mkdir(parents=True, exist_ok=True)
    verdict = outcome.finding.fdir / "verdict.json"
    if verdict.exists():
        return
    tmp = verdict.with_suffix(".json.tmp")
    tmp.write_text(
        json.dumps(
            {
                "cache_version": _CACHE_VERSION,
                "fingerprint": "legacy-report-import",
                "status": outcome.status,
                "consensus": outcome.consensus,
                "rounds": outcome.rounds,
                "rr": outcome.rr,
                "body": outcome.body,
                "artifacts": {},
            },
            ensure_ascii=False,
        )
    )
    tmp.replace(verdict)


def _prepare_repair_findings(cfg: ConfirmConfig) -> tuple[list[Finding], list[Finding]]:
    """Load current Phase-3 violations and merge them into the old catalog.

    The returned first list is the *only* dispatch set. The second is the
    cumulative catalog used to retain prior code-review/model-checking outcomes
    in the report and to keep stable entry ordering.
    """
    wd = cfg.ws.work_dir(cfg.name).absolute()
    spec_dir = wd / "spec"
    current_by_id, errs = _expected_mc_ids(spec_dir)
    if current_by_id is None:
        raise ConfirmationFailed("repair confirmation requires spec/findings.json")
    if errs:
        raise ConfirmationFailed(errs[0])

    candidates = spec_dir / "candidates.json"
    report_catalog, imported = _prior_report_catalog(cfg)
    if candidates.is_file():
        candidate_errs = _validate_candidates(candidates)
        if candidate_errs:
            raise ConfirmationFailed(f"invalid cumulative candidates: {candidate_errs[0]}")
        doc = json.loads(candidates.read_text())
        catalog_data = list(doc["findings"])
    else:
        catalog_data = list(report_catalog)
        doc = {"findings": catalog_data}

    covered = confirm_first.covered_ids(doc) if cfg.after_scenarios else set()
    current_by_id = {fid: item for fid, item in current_by_id.items() if fid not in covered}
    positions = {str(item["id"]): index for index, item in enumerate(catalog_data)}
    for item in report_catalog:
        fid = str(item["id"])
        if fid not in positions:
            positions[fid] = len(catalog_data)
            catalog_data.append(item)
    for fid, item in current_by_id.items():
        if fid in positions:
            catalog_data[positions[fid]] = item
        else:
            positions[fid] = len(catalog_data)
            catalog_data.append(item)
    doc["findings"] = catalog_data

    if not cfg.dry_run:
        # Import every missing prior verdict before publishing candidates.
        # If this loop is interrupted, candidates remains absent/unchanged and
        # the canonical report drives the same idempotent import on retry.
        for outcome in imported:
            _save_imported_verdict(outcome)
        spec_dir.mkdir(parents=True, exist_ok=True)
        tmp = candidates.with_suffix(".json.tmp")
        tmp.write_text(json.dumps(doc, ensure_ascii=False, indent=2) + "\n")
        tmp.replace(candidates)
        (spec_dir / _CANDIDATE_CACHE).unlink(missing_ok=True)

    current = _findings_from_data(cfg, list(current_by_id.values()))
    catalog = _findings_from_data(cfg, catalog_data)
    return current, catalog


def _carried_outcomes(cfg: ConfirmConfig, findings: list[Finding]) -> dict[str, Outcome]:
    """Sealed Scenario verdicts, reported again without another confirmation.

    A candidate sealed as INCOMPLETE has no verdict to carry; it is confirmed
    again in this pass like any other finding.
    """
    try:
        sealed = confirm_first.load(cfg.ws.work_dir(cfg.name))
    except confirm_first.SealError as exc:
        raise ConfirmationFailed(str(exc)) from exc
    by_id = {finding.id: finding for finding in findings}
    carried: dict[str, Outcome] = {}
    for fid in sealed.ids:
        if fid in sealed.incomplete:
            continue
        finding = by_id.get(fid)
        if finding is None:
            raise ConfirmationFailed(f"sealed Scenario candidate {fid} is missing from candidates.json")
        stored = _load_stored_verdict(finding)
        if stored is None or stored.status != sealed.statuses[fid]:
            raise ConfirmationFailed(f"{fid}: sealed Scenario verdict cannot be loaded")
        carried[fid] = stored
    return carried


def _candidate_doc(cfg: ConfirmConfig) -> dict[str, Any]:
    path = cfg.ws.work_dir(cfg.name) / "spec" / "candidates.json"
    if not path.is_file():
        return {}
    doc = json.loads(path.read_text())
    return doc if isinstance(doc, dict) else {}


def _covered_ids(cfg: ConfirmConfig) -> set[str]:
    return confirm_first.covered_ids(_candidate_doc(cfg))


def _confirm_first_notes(cfg: ConfirmConfig) -> dict[str, str]:
    if not cfg.after_scenarios or cfg.dry_run:
        return {}
    return confirm_first.report_notes(_candidate_doc(cfg))


def _with_notes(outcomes: list[Outcome], notes: dict[str, str]) -> list[Outcome]:
    """Report copies with model-checking cross-references; saved verdicts stay unchanged."""
    if not notes:
        return outcomes
    return [
        replace(outcome, body=f"{outcome.body.rstrip()}\n\n{notes[outcome.finding.id]}")
        if outcome.finding.id in notes
        else outcome
        for outcome in outcomes
    ]


def load_findings(cfg: ConfirmConfig) -> list[Finding]:
    wd = cfg.ws.work_dir(cfg.name).absolute()
    spec_dir = wd / "spec"
    path = spec_dir / "candidates.json"
    if not path.is_file():
        path = spec_dir / "findings.json"
    if not path.is_file():
        # No candidate list (e.g. --dry-run, which does not run consolidate, or a
        # consolidate that produced nothing) — nothing to fan out.
        return []
    doc = json.loads(path.read_text())
    errs = _validate_candidates(path) if path.name == "candidates.json" else []
    if errs:
        raise ConfirmationFailed(f"invalid candidate input: {errs[0]}")
    return _findings_from_data(cfg, doc.get("findings", []))


def run_parallel_confirmation(cfg: ConfirmConfig, *, retain_rate_limited_state: bool = False) -> int:
    """Drive step 0 (consolidate) → per-finding fan-out → aggregate for ONE
    target. Returns 75 when rate-limited incomplete findings remain and 1 for
    permanent/format/infrastructure incomplete findings, retaining the partial
    report either way. ``retain_rate_limited_state`` means the caller waits and
    replays this target after a 75; only then does 75 also win over another
    finding's permanent failure (see ``_drive_confirmation``). Pre-fan-out or
    aggregation failures withhold the deliverable."""
    result = 1
    try:
        try:
            if not cfg.dry_run:
                log_path = cfg.ws.work_dir(cfg.name) / "bug-confirmation.log"
                log_path.parent.mkdir(parents=True, exist_ok=True)
                log_path.write_text("")  # summary link + `tail -f` follow THIS run
                _set_log_file(log_path)
            result = _drive_confirmation(cfg, rate_limit_replay=retain_rate_limited_state)
        except Exception as exc:
            try:
                _log(f"confirmation driver crashed ({exc})")
            except OSError:
                print(f"confirmation driver crashed ({exc})", flush=True)
            result = 1 if cfg.dry_run else _withhold(cfg, "confirmation driver failure — deliverable withheld")
        return result
    finally:
        if result != quota.RATE_LIMIT_RC or not retain_rate_limited_state:
            cfg.clear_retry_runtime()
        _set_log_file(None)


def _withhold(cfg: ConfirmConfig, reason: str, code: int = 1) -> int:
    """Remove a stale deliverable and return an actionable failure code."""
    reports = [
        cfg.ws.work_dir(cfg.name) / "confirmed-bugs.md",
        cfg.ws.work_dir(cfg.name) / "spec" / "confirmed-bugs.md",
    ]
    # A repair pass updates a cumulative deliverable. If preparation itself
    # fails, the already-confirmed report remains the valid last-known result.
    if not cfg.dry_run and cfg.repair_round is None:
        for report in reports:
            if report.is_file():
                try:
                    report.unlink()
                except OSError as exc:
                    print(f"failed to remove stale {report}: {exc}", flush=True)
    try:
        _log(reason)
    except OSError:
        print(reason, flush=True)
    return code


def _post_validate_repair_state(cfg: ConfirmConfig) -> int:
    if cfg.dry_run:
        return 0
    try:
        ensure_rr_stable_identities(
            cfg,
            verify_against_report=True,
            require_active_report_link=True,
        )
        validate_report_repair_references(cfg)
    except (ConfirmationFailed, OSError, UnicodeError, ValueError) as exc:
        _log(f"repair identity post-validation failed ({exc}) — report retained for inspection")
        return 1
    return 0


def _drive_confirmation(cfg: ConfirmConfig, *, rate_limit_replay: bool = False) -> int:
    if cfg.max_parallel < 1:
        return _withhold(cfg, "invalid max_parallel; expected a positive integer")
    if cfg.debate and cfg.rounds < 1:
        return _withhold(cfg, "invalid debate rounds; expected a positive integer")
    if cfg.repair_round is not None and cfg.repair_round < 1:
        return _withhold(cfg, "invalid repair_round; expected a positive integer")
    if not cfg.dry_run:
        try:
            # This must precede consolidate/aggregation: the previous canonical
            # report may be the only proof that binds a pre-finding_id legacy RR
            # to its stable candidate. A zero-PENDING run still replaces that
            # report, so waiting until allocate_rr would lose the evidence.
            ensure_rr_stable_identities(
                cfg,
                verify_against_report=True,
                require_active_report_link=False,
            )
        except (ConfirmationFailed, OSError, UnicodeError, ValueError) as exc:
            _log(f"repair identity preflight failed ({exc}) — existing report retained")
            return 1

    prior_by_id: dict[str, Outcome] = {}
    repair_evidence_by_id: dict[str, str] = {}
    carried: dict[str, Outcome] = {}
    kept: list[Finding] = []
    try:
        if cfg.repair_round is None:
            try:
                consolidate(cfg)
            except RateLimited:
                return _withhold(
                    cfg,
                    "consolidate rate-limited — deliverable withheld for scheduler retry",
                    quota.RATE_LIMIT_RC,
                )
            except ConsolidateFailed as exc:
                return _withhold(
                    cfg,
                    f"consolidate failed ({exc}) — deliverable withheld; downstream gate + retry settle it",
                )
            findings = load_findings(cfg)
            from specular import persistent_findings

            work = cfg.ws.work_dir(cfg.name).absolute()
            ids = {finding.id for finding in findings}
            for receipt in persistent_findings.receipts(work):
                if receipt["id"] not in ids:
                    record = persistent_findings.load(work, receipt["id"])
                    findings.extend(_findings_from_data(cfg, [{"id": record["id"], "title": record["title"]}]))
            history = persistent_findings.index(work)
            for finding in findings:
                if finding.id in history:
                    finding.data["persistent_record"] = str(work / persistent_findings._record_path(finding.id))
            catalog = findings
            if cfg.after_scenarios and not cfg.dry_run:
                carried = _carried_outcomes(cfg, findings)
                findings = [finding for finding in findings if finding.id not in carried]
        else:
            commit = _load_repair_commit(cfg)
            findings, catalog = _prepare_repair_findings(cfg)
            # Violations that repeat a confirmed Scenario defect keep reusing
            # that verdict in repair rounds too.
            covered = _covered_ids(cfg) if cfg.after_scenarios else set()
            expected_ids = [fid for fid in commit["violation_ids"] if fid not in covered]
            if [finding.id for finding in findings] != expected_ids:
                raise ConfirmationFailed("current repair findings do not match the committed violation ids")
            requests = _repair_round_requests(cfg, commit["request_ids"])
            current_findings = {finding.id: finding for finding in findings}
            for finding in catalog:
                prior = _load_stored_verdict(finding)
                if prior is not None:
                    prior_by_id[finding.id] = prior
                repair_evidence_by_id[finding.id] = _repair_evidence(
                    cfg,
                    finding,
                    requests,
                    current_violation=finding.id in current_findings,
                )
            missing_prior = [
                finding.id
                for finding in catalog
                if finding.id not in current_findings and finding.id not in prior_by_id
            ]
            if missing_prior:
                raise ConfirmationFailed("cumulative findings have no prior evidence: " + ", ".join(missing_prior))
            for finding_id, (request_id, _history) in requests.items():
                prior = prior_by_id.get(finding_id)
                prior_matches = prior is not None and prior.status == "PENDING REPAIR" and prior.rr == request_id
                completed_current = (
                    _load_verdict(current_findings[finding_id], cfg)
                    if finding_id in current_findings and not prior_matches
                    else None
                )
                if not prior_matches and completed_current is None:
                    raise ConfirmationFailed(
                        f"repair request {request_id} has no matching prior PENDING REPAIR evidence for {finding_id}"
                    )
            if not cfg.reconfirm_all:
                # A finding whose conversation was interrupted was already being
                # confirmed again; it finishes rather than fall back to its old verdict.
                interrupted = set(_interrupted_finding_ids(cfg))
                round_requests = set(commit["request_ids"])
                kept = [
                    finding
                    for finding in findings
                    if finding.id not in interrupted
                    and _keeps_repair_verdict(finding, prior_by_id.get(finding.id), round_requests)
                ]
                kept_ids = {finding.id for finding in kept}
                findings = [finding for finding in findings if finding.id not in kept_ids]
            for finding in findings:
                finding.repair_context = _repair_prompt_context(
                    finding,
                    prior_by_id.get(finding.id),
                    repair_evidence_by_id[finding.id],
                )

            # A consumed request is a completed repair even when Phase 3 found
            # no current violation with that ID. Append its concise Phase-3
            # result to the same verdict evidence before rebuilding the report.
            if not cfg.dry_run:
                for finding in catalog:
                    prior = prior_by_id.get(finding.id)
                    request = requests.get(finding.id)
                    if prior is None or prior.status != "PENDING REPAIR" or request is None:
                        continue
                    if prior.rr != request[0]:
                        continue
                    body = _merge_repair_evidence(
                        prior,
                        repair_evidence_by_id[finding.id],
                        None,
                        cfg.repair_round,
                    )
                    _rewrite_stored_body(finding, body)
                    prior.body = body
        notes = _confirm_first_notes(cfg)
    except (ConfirmationFailed, OSError, ValueError, TypeError) as exc:
        return _withhold(cfg, f"candidate loading failed ({exc}) — deliverable withheld")
    if carried:
        _log(f"  {cfg.name}: {len(carried)} sealed Scenario verdict(s) carried without another confirmation")
    if kept:
        _log(
            f"  {cfg.name}: {len(kept)} current violation(s) keep their verdict without another confirmation: "
            + ", ".join(f"{finding.id} ({prior_by_id[finding.id].status})" for finding in kept)
        )
        if not cfg.dry_run:
            _settle_kept_issue_proposals(cfg, kept, prior_by_id)
    scope = f"{len(findings)} of {len(findings) + len(kept)}" if kept else str(len(findings))
    _log(
        f"Parallel confirmation: {cfg.name} — {scope} "
        f"{'current repair violations' if cfg.repair_round is not None else 'findings'}, "
        f"debate={'ON' if cfg.debate else 'OFF'}, max_parallel={cfg.max_parallel}"
    )
    if cfg.dry_run:
        for finding in findings:
            _log(f"    [{finding.id}] [DRY] would run confirmation")
        return 0
    if not findings:
        if cfg.repair_round is None:
            preserved = [carried[finding.id] for finding in catalog if finding.id in carried]
        else:
            preserved = [prior_by_id[finding.id] for finding in catalog if finding.id in prior_by_id]
        for index, preserved_outcome in enumerate(preserved, 1):
            preserved_outcome.bug_no = index
        aggregate(cfg, _with_notes(preserved, notes))
        return _post_validate_repair_state(cfg)

    outcomes: list[Outcome] = []
    unstarted: list[Finding] = []
    scheduled_findings = findings
    next_finding = 0
    rate_limit_seen = threading.Event()

    recovery_ids = _interrupted_finding_ids(cfg)
    if recovery_ids:
        by_id = {finding.id: finding for finding in findings}
        missing = [finding_id for finding_id in recovery_ids if finding_id not in by_id]
        if missing:
            return _withhold(
                cfg,
                "resume checkpoint no longer matches current findings: " + ", ".join(missing),
            )
        _log(f"Restoring {len(recovery_ids)} interrupted finding conversation(s) serially")
        failed_recoveries: list[Outcome] = []
        rate_limited_recovery: Outcome | None = None
        for finding_id in recovery_ids:
            finding = by_id[finding_id]
            if cfg.repair_round is None:
                recovered = run_finding_safe(cfg, finding)
            else:
                recovered = run_finding_safe(
                    cfg,
                    finding,
                    prior=prior_by_id.get(finding.id),
                    repair_evidence=repair_evidence_by_id[finding.id],
                )
            if recovered.status != INCOMPLETE:
                continue
            if recovered.failure_code == quota.RATE_LIMIT_RC:
                rate_limited_recovery = recovered
                break
            # One finding's permanent failure says nothing about the others:
            # keep it INCOMPLETE and go on restoring and running the rest.
            failed_recoveries.append(recovered)
        outcomes.extend(failed_recoveries)
        failed_ids = {outcome.finding.id for outcome in failed_recoveries}
        scheduled_findings = [finding for finding in findings if finding.id not in failed_ids]
        if rate_limited_recovery is not None:
            outcomes.append(rate_limited_recovery)
            for finding in scheduled_findings:
                if finding.id == rate_limited_recovery.finding.id:
                    continue
                cached = _load_verdict(finding, cfg)
                if cached is not None:
                    outcomes.append(cached)
                    continue
                outcomes.append(
                    Outcome(
                        finding,
                        INCOMPLETE,
                        consensus=False,
                        rounds=0,
                        body=(
                            "## Confirmation result\n"
                            "INCOMPLETE — this finding was not started while an interrupted conversation "
                            "was being restored. It was NOT judged and was NOT cached. Re-run to retry."
                        ),
                        failure_code=quota.RATE_LIMIT_RC,
                    )
                )
            scheduled_findings = []

    def run_scheduled(finding: Finding) -> Outcome | None:
        # A future may have been submitted before another worker reports a rate
        # limit but not have started confirmation yet. Keep that finding untouched
        # so the scheduler retry can run it later.
        if rate_limit_seen.is_set():
            return None
        if cfg.repair_round is None:
            outcome = run_finding_safe(cfg, finding)
        else:
            outcome = run_finding_safe(
                cfg,
                finding,
                prior=prior_by_id.get(finding.id),
                repair_evidence=repair_evidence_by_id[finding.id],
            )
        if outcome.status == INCOMPLETE and outcome.failure_code == quota.RATE_LIMIT_RC:
            # Set this in the worker before it releases its executor slot. That
            # closes the race where a queued future could otherwise begin between
            # this result becoming available and the dispatcher observing it.
            rate_limit_seen.set()
        return outcome

    # Exits before the pool joins, so a Ctrl-C ends workers' policy TLC waits.
    with ThreadPoolExecutor(max_workers=cfg.max_parallel) as ex, cancel_policy_tlc_waits_on_interrupt():
        in_flight: dict[Future[Outcome | None], Finding] = {}

        def fill_wave() -> None:
            nonlocal next_finding
            while (
                not rate_limit_seen.is_set()
                and next_finding < len(scheduled_findings)
                and len(in_flight) < cfg.max_parallel
            ):
                finding = scheduled_findings[next_finding]
                next_finding += 1
                in_flight[ex.submit(run_scheduled, finding)] = finding

        fill_wave()
        while in_flight:
            done, _ = wait(tuple(in_flight), return_when=FIRST_COMPLETED)
            for fut in done:
                finding = in_flight.pop(fut)
                try:
                    outcome = fut.result()
                except Exception as exc:  # run_finding_safe absorbs failures; stay robust regardless
                    _log(f"  [{finding.id}] worker crashed unexpectedly ({exc})")
                    outcome = Outcome(
                        finding,
                        INCOMPLETE,
                        consensus=False,
                        rounds=0,
                        body=f"## Confirmation result\nINCOMPLETE — worker crashed: {exc}.",
                        failure_code=1,
                    )
                if outcome is None:
                    unstarted.append(finding)
                else:
                    outcomes.append(outcome)

            if rate_limit_seen.is_set():
                # Futures that have not entered run_scheduled can still be
                # cancelled. A concurrently running finding returns normally and
                # remains in in_flight until its result is collected.
                for fut, finding in list(in_flight.items()):
                    if fut.cancel():
                        in_flight.pop(fut)
                        unstarted.append(finding)
            else:
                fill_wave()

    if rate_limit_seen.is_set():
        unstarted.extend(scheduled_findings[next_finding:])
        for finding in unstarted:
            cached = _load_verdict(finding, cfg)
            if cached is not None:
                _log(f"  [{finding.id}] cached {cached.status} — preserve after batch rate limit")
                outcomes.append(cached)
                continue
            _log(f"  [{finding.id}] INCOMPLETE (not started after batch rate limit) — not cached; retry later")
            incomplete = Outcome(
                finding,
                INCOMPLETE,
                consensus=False,
                rounds=0,
                body=(
                    "## Confirmation result\n"
                    "INCOMPLETE — this finding was not started because another finding was rate-limited. "
                    "It was NOT judged and was NOT cached. Re-run to retry."
                ),
                failure_code=quota.RATE_LIMIT_RC,
            )
            if cfg.repair_round is not None:
                incomplete.body = _merge_repair_evidence(
                    prior_by_id.get(finding.id),
                    repair_evidence_by_id[finding.id],
                    incomplete.body,
                    cfg.repair_round,
                )
            outcomes.append(incomplete)
    # Partial delivery beats total loss: a finding that could not finish is an
    # INCOMPLETE row, clearly marked; every completed finding is still reported. A
    # single infra error / rate limit no longer withholds the whole target.
    if cfg.repair_round is None:
        outcomes.extend(carried.values())
        order = {f.id: i for i, f in enumerate(catalog)}
        outcomes.sort(key=lambda o: order[o.finding.id])
        judged = outcomes
    else:
        current_outcomes = {outcome.finding.id: outcome for outcome in outcomes}
        # Rows carried unchanged from the prior report are reported but not
        # judged here: an INCOMPLETE one is retried by the ordinary Phase 4,
        # which runs only after this repair result has been processed.
        judged = list(current_outcomes.values())
        outcomes = [
            current_outcomes.get(finding.id) or prior_by_id[finding.id]
            for finding in catalog
            if finding.id in current_outcomes or finding.id in prior_by_id
        ]
    for i, o in enumerate(outcomes, 1):
        o.bug_no = i  # the "## Entry N:" number, in table order (drives aggregate + the RR bug_id)
    try:
        for o in outcomes:
            if o.status.startswith("PENDING REPAIR") and o.rr is None and not cfg.dry_run:
                o.rr = allocate_rr(cfg, o)
                _save_verdict(o, cfg)  # persist the assigned RR into the idempotent cache
        aggregate(cfg, _with_notes(outcomes, notes))
    except (ConfirmationFailed, OSError, ValueError) as exc:
        return _withhold(cfg, f"confirmation aggregation failed ({exc}) — deliverable withheld")
    post_validation = _post_validate_repair_state(cfg)
    if post_validation != 0:
        return post_validation
    # Keep the partial report, but do not tell the scheduler/downstream that an
    # incomplete target succeeded. Rate-limited findings (interrupted or never
    # started) are retryable with rc 75. When the caller will wait for quota and
    # replay this target, 75 wins even if another, independent finding failed
    # permanently: one failure must not cancel the others' retry, and the replay
    # keeps cached verdicts while re-attempting every uncached finding,
    # including the failed one. Without such a replay, or once no rate-limited
    # finding remains, a permanent failure wins, so it is never hidden behind 75.
    incomplete_codes = [o.failure_code or 1 for o in judged if o.status == INCOMPLETE]
    rate_limited = quota.RATE_LIMIT_RC in incomplete_codes
    permanent = any(code != quota.RATE_LIMIT_RC for code in incomplete_codes)
    if rate_limited and (rate_limit_replay or not permanent):
        return quota.RATE_LIMIT_RC
    if permanent:
        return 1
    return 0
__SPECULAR_FILE_END__

# --- files whose upstream copy has no trailing newline ---

# --- executable bits ---
chmod +x 'specular'

# --- integrity manifest (sha256 of every file in this part) ---
cat > "$MANIFEST" <<'__SPECULAR_FILE_END__'
95f11b152afff386865584aa394072ee048274f8226f0776f3bf71f1e176d6ae  skills/spec_generation/examples/cometbft/instrumentation-spec.md
17d49767f66d1a97cac824d7da1da54108ff5a20fff5f3ad1ab748085b5b0bd8  skills/spec_generation/examples/dpdk-ring/MC.cfg
d1364a19a0826e6135d4807fe4cc244046b43147178a440c6ca0b4e8f4802b73  skills/spec_generation/examples/dpdk-ring/MC.tla
be2d3dee20af6e20f26070e80060c2c158be9246571dbc871e82c1d29d9bb03c  skills/spec_generation/examples/dpdk-ring/Trace.cfg
b254eb7c313193a1c2d531cb11a9d6edca97276357aaf9a74692cda479672a86  skills/spec_generation/examples/dpdk-ring/Trace.tla
4d74b628db94f505917f79d5a8dd08c51332264b6625a61f21d5ca96ff082015  skills/spec_generation/examples/dpdk-ring/base.tla
f1f0e288c47dee243394a8428c1f60c6ddfb472f508792715d3d91a8efc4b47a  skills/spec_generation/examples/dpdk-ring/instrumentation-spec.md
15c445684529c59a59877951c7fb7df9a40da250aaa445f056ef48f56bb27044  skills/spec_generation/examples/etcdraft.tla
5704364f4870747858e35f3bebe36cacf53034363db4745aa172ff260eeeead9  skills/spec_generation/examples/hashicorp-raft-spec-generation.md
b5a31965f517ac310a92bbcf5d9d367cd782501bb0132db3c1c2293f13500b99  skills/spec_generation/guide.md
d104c2aad97b40c669fc2f041d2e49b63409d1c6c52849433e3c506bbdf71460  skills/spec_generation/references/base-spec-methodology.md
177a1a3e826555bf665c6445deae5c513e4f1455509e177b8a51a292f7097975  skills/spec_generation/references/brief-coverage-checklist.md
eda23e776037ee29077438090cc730289aa02877720fbb852273de0ee29b4396  skills/spec_generation/references/instrumentation-spec-format.md
b790643de7b0bfd6ed2f3a53816f4b3880c9437d736575342cbe8f0df2f702aa  skills/spec_generation/references/liveness-pattern.md
5b5984a0fe452e566cadb526983a2f38f01d27a728358209de5aecffa2fd8623  skills/spec_generation/references/mc-spec-pattern.md
240691cb41d681442774c8dc4db89ce8e69f243551aa4546bb2811fa9d35e79a  skills/spec_generation/references/trace-spec-pattern.md
6ee3fda4a4e34e05cde276921b89264d487a3982331cf05b0c2737128275a5a4  skills/specular-lite/SKILL.md
d682c96c9053c0426344b64909aa65b46ac2a5e9a8733a5ed17d3cd2bad7a127  skills/specular-lite/references/scripts.md
c44a15195fea130b8799a88e0257600a2e0e74b180f42b260da887e03b63a6a4  skills/specular-lite/scripts/prepare.py
bac17a644911c824469f9e22e807b0256b33144418e878dfda9065e12fdea1c6  skills/specular-lite/scripts/read_tlc.py
30b4805df76a82626a7065e3ca31ba20d72930c5d2adce712c4bfbb1b83dce67  skills/specular-lite/scripts/tlc.py
b743a07303a6261b700c89e7a6424868afc4e77b21f5d1c82ced8a8acc15ee6c  skills/tla-checking-workflow/SKILL.md
da047e08a6fb266284579b3395d93dbe6c24e0ef5ceae16fa9816ade1421c37a  skills/tla-checking-workflow/guide.md
c8929947c1afb9e4807f3edd0665f35fa3b340dde49d70b69892072ea2db0ef4  skills/tla-checking-workflow/references/spec-fidelity-checklist.md
ed8a952cf381378ab1896d8b9b1265b46ce55b2b7b4beae6e984df01997044a1  skills/tla-checking-workflow/references/tlc-gotchas.md
120918e5bd6cacf19a67e4dbbe50ffc6132943197f383311771f862e8890cbf9  skills/tla-trace-workflow/SKILL.md
9681673f9c7e8a92c0c3ecece715beffa64ba2e31cf2dff7f9aa8dc4740c3f90  skills/tla-trace-workflow/guide.md
5ea8e30237c2f5d6fe9aaaf1d9ada632dbfd8162a3cc0a30cc71172c819102db  skills/tla-trace-workflow/references/debugging.md
71482c1b20abf2c730877672e0ee6ecb9cec9d5aa14b540e2f5a500d024e47ba  skills/tla-trace-workflow/references/fix.md
2bedfbf01b09a64de6925b5bf32c51371e3856c5c155a605812b47cccc695f79  skills/tla-trace-workflow/references/validation.md
d2c17a35cd349b1e4bf2439e594017daf4db5794d476b6f5d60b37dfbbe0624f  skills/validation-workflow/SKILL.md
ce48dab95ea10c01829329f23a7883fee49593d5b5ab1720c8240f3709dbc0c4  skills/validation-workflow/examples/cometbft-bug-report.md
150ce3adb855f20bc21c8480bd3cd13a025371b22877ffe4298f139c6138294b  skills/validation-workflow/examples/libgomp-bug-report.md
76f208ed71754e0709d2143095c9439e9f69986d591f591d68623ec29a23fcbc  skills/validation-workflow/guide.md
84c9f3f6f1dd15e0e446aead7d515f80aa04dd1bcb19961463b6a7e619afc475  skills/validation-workflow/references/bug-report-format.md
8e2e8e1accc33289d3c33dee52cdb55da0556d8231dc8abe235135f1000330b6  skills/validation-workflow/references/findings-json-format.md
1391fe2f67f2be05474308e71cafa62e3f64eb70049c601dd4ab9dae2cfe44f3  skills/workflow-overview.md
3fe67e7d7e7b22c396d380f228d4819f9c9ecd7d3a0807a9f64a8a9efc76854c  skills/writing-modeling-guidance/SKILL.md
7aa8c1513c6cbc837843771a001a580b8a34c3264c797eb34ec9136411d7d23c  skills/writing-modeling-guidance/guide.md
6ef4d4556b1e1a0d4808abee3e1596f8741e4c3884946649c0d63e26c15560f3  specular
bc29032a21246a9e5fa64cbb4500b51286f441c8212c55e34c4f3d8880b439dd  src/specula/__init__.py
23863033c24f2a0a2ab8b56a3ffe066e355e13c65387a6f14a837acdb0b4f33d  src/specular/__init__.py
6a7596fe711bc56f579c5b9e3abb092911b0dc0a3425cdc6700ab44f9d53f07e  src/specular/adapters/__init__.py
8209afa321d4a1a5593507c0b1c6f6c2f5dff32a4d47f8c8a2505667505d4b4a  src/specular/adapters/agy.py
a32a4d0d3d0cd0308c40aac1af2dd287d1b81e5e7ff902eb861c0d9ca10e53b4  src/specular/adapters/claude_code.py
5771a23598906eec934dbc3c400dfa0ff48b49b9e11aa8e3eefd50596046a4d1  src/specular/adapters/cursor_cli.py
7bad1ceeafffa22a6928ca360dbb8d1b5cd26d87386078df317f41a809088ec0  src/specular/adapters/opencode.py
6e444648660b5e852227bd5f0a365947100cb98602907cd6d57a392c9f41b46e  src/specular/adapters/pi.py
48228364057ee3f3f6bfe76c2e1fbbd8dfe913f2d13e49f1e90e17df91e7f47b  src/specular/adapters/utils/__init__.py
74a6c55d1f5251d6f38941e2544813ec53dc27a44a8f20a28ffc948c1ad38b0d  src/specular/adapters/utils/claude_usage.py
2c412a678f1a6fc749514f2205f09534ccbc4bc032a8bf6a9f6b995837b6213d  src/specular/adapters/utils/copilot_usage.py
eb2c3ffc6cc702b3c16195979505c8fe2988f7b990daad1cc901bd60b36d4e7e  src/specular/adapters/utils/event_stream.py
5edf0ebc25b1678afe92f0b8190be29b310e90f5db6aeb5dfe9533c513f58b1c  src/specular/adapters/utils/json_cli.py
94e3004509ff0809a8bad51491d6eff547b9fb4a4f5f9877b14b18da7c22c600  src/specular/adapters/utils/policy.py
98a12509b46b7984c3d849ca7deb9bd4030a23b711c0ffd3c59091d5f44fa363  src/specular/adapters/utils/resume.py
f79e01b4a986be41a93e78b7eaa87b97e97052338b393480ba78919a884e675c  src/specular/adapters/utils/run_lock.py
356704d78e307689cc096b909d0ee0f47df0738bec296ab44054cfac25ade085  src/specular/adapters/utils/sandbox.py
506a94171cb095686490e3d9f4ba74d0f087b4a6e34b278d8cfad86691bf91e5  src/specular/adapters/utils/text.py
79520a31568c1f832396044dbe9600e67b3086fa5365cb987234fa8f4023ed2e  src/specular/adapters/utils/transient.py
7f8bd770eebcc1308b0142d9dd4d0399bbb2824bca683a9b3366e8868fcd65bd  src/specular/adapters/utils/usage.py
bb308e7bfb29156746553314ed19f0ede407e53366f2291a4b391380603a875a  src/specular/agent_config.py
7bbc397e3b0dbd5adef06d0b087ad33cbe6dde1e286c644c452832b85b7ec2c8  src/specular/brief.py
45b6556d34ff8fa87f5519e864ece354349f194ef7025052a858c513d05b2347  src/specular/ci_identity.py
26b0ac13ab8ce4fa6dce38b6ca59303297b06fae37dfb5ba1fc0a89065c27e99  src/specular/ci_inheritance.py
41cd29ae320f1dfc92f134d17618bb57d1aeb015983ed8e7d951a019c9a2b203  src/specular/ci_init.py
98049897e18e06d3a7c87c0ebf7722d7834dc2b3e725a7084b96ab329d1311fa  src/specular/ci_phase.py
ccbaa3b8395c694ce7b8eb419427dc27c43caf2f8f1668d59c53e9bfde1111d7  src/specular/ci_result.py
0126c4e45e729e6abb399868c754a6e03cc464fe26b5f228c9d4e95c0e5a3efd  src/specular/ci_store.py
9d374073df08c981edbd96ee1c3c6736878573a27d538ba88169546510e23981  src/specular/ci_verdict.py
d525af0fe18aa80a41d76563f7723b1b19f08474e58381ab5639e39c7c26d016  src/specular/ci_workflow.py
01f2d0b9c739414e54ef516a7586916c225d48c15f66cdbb59be1fcfaf097eed  src/specular/cli.py
b57aa3f57a6444ab05d61fba5ca42200970586cda11eedc5010e6f3042a2cc06  src/specular/confirm_first.py
9018e9372467d84ac13709de05a0263acf184130c90a674ab931eb64a45720a1  src/specular/confirmlib.py
__SPECULAR_FILE_END__

# --- verify this part ---
if command -v sha256sum >/dev/null 2>&1; then
  sha256sum -c --quiet "$MANIFEST" || die "unpacked files do not match the manifest"
  echo "Part 2: all files match the sha256 manifest."
elif command -v shasum >/dev/null 2>&1; then
  shasum -a 256 -c "$MANIFEST" >/dev/null || die "unpacked files do not match the manifest"
  echo "Part 2: all files match the sha256 manifest."
else
  echo "warning: no sha256sum/shasum found; integrity check skipped" >&2
fi
: > "$PREFIX/.specular-install/part2.ok"
