#!/usr/bin/env bash
#
# specular-install-part1.sh - Specular 1.6.0 installer, part 1 of 4
#
# Source  : https://github.com/specular-org/Specular
# Commit  : 6137913d50cf54e7f6a878804fd4130bed197e68
# License : see the LICENSE file written by part 1 (upstream license)
#
# This part contains: LICENSE README.md pyproject.toml scripts/ skills/  (from LICENSE to skills/spec_generation/examples/cometbft/base.tla)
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

PART=1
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
mkdir -p 'scripts/exp'
mkdir -p 'scripts/exp/ablation'
mkdir -p 'scripts/exp/ablation/configs'
mkdir -p 'scripts/exp/ablation/eval'
mkdir -p 'scripts/exp/ablation/lib'
mkdir -p 'scripts/exp/ablation/prompts'
mkdir -p 'scripts/exp/prompts'
mkdir -p 'scripts/infra'
mkdir -p 'scripts/launch'
mkdir -p 'scripts/launch/adapters'
mkdir -p 'scripts/launch/sandbox'
mkdir -p 'scripts/tlc'
mkdir -p 'skills/bug-classification'
mkdir -p 'skills/bug-confirmation'
mkdir -p 'skills/bug-confirmation/phases'
mkdir -p 'skills/bug-confirmation/references'
mkdir -p 'skills/byom'
mkdir -p 'skills/code_analysis'
mkdir -p 'skills/code_analysis/examples'
mkdir -p 'skills/code_analysis/references'
mkdir -p 'skills/harness-generation'
mkdir -p 'skills/harness-generation/examples/cometbft'
mkdir -p 'skills/harness-generation/examples/dpdk-ring'
mkdir -p 'skills/harness-generation/references'
mkdir -p 'skills/incremental-modeling'
mkdir -p 'skills/incremental-modeling/references'
mkdir -p 'skills/incremental-modeling/references/generation'
mkdir -p 'skills/incremental-modeling/references/model-checking'
mkdir -p 'skills/incremental-modeling/references/reproduction'
mkdir -p 'skills/incremental-modeling/references/validation'
mkdir -p 'skills/spec_generation'
mkdir -p 'skills/spec_generation/examples/braft'
mkdir -p 'skills/spec_generation/examples/cometbft'

# --- files (verbatim upstream content) ---
cat > 'LICENSE' <<'__SPECULAR_FILE_END__'

                                 Apache License
                           Version 2.0, January 2004
                        http://www.apache.org/licenses/

   TERMS AND CONDITIONS FOR USE, REPRODUCTION, AND DISTRIBUTION

   1. Definitions.

      "License" shall mean the terms and conditions for use, reproduction,
      and distribution as defined by Sections 1 through 9 of this document.

      "Licensor" shall mean the copyright owner or entity authorized by
      the copyright owner that is granting the License.

      "Legal Entity" shall mean the union of the acting entity and all
      other entities that control, are controlled by, or are under common
      control with that entity. For the purposes of this definition,
      "control" means (i) the power, direct or indirect, to cause the
      direction or management of such entity, whether by contract or
      otherwise, or (ii) ownership of fifty percent (50%) or more of the
      outstanding shares, or (iii) beneficial ownership of such entity.

      "You" (or "Your") shall mean an individual or Legal Entity
      exercising permissions granted by this License.

      "Source" form shall mean the preferred form for making modifications,
      including but not limited to software source code, documentation
      source, and configuration files.

      "Object" form shall mean any form resulting from mechanical
      transformation or translation of a Source form, including but
      not limited to compiled object code, generated documentation,
      and conversions to other media types.

      "Work" shall mean the work of authorship, whether in Source or
      Object form, made available under the License, as indicated by a
      copyright notice that is included in or attached to the work
      (an example is provided in the Appendix below).

      "Derivative Works" shall mean any work, whether in Source or Object
      form, that is based on (or derived from) the Work and for which the
      editorial revisions, annotations, elaborations, or other modifications
      represent, as a whole, an original work of authorship. For the purposes
      of this License, Derivative Works shall not include works that remain
      separable from, or merely link (or bind by name) to the interfaces of,
      the Work and Derivative Works thereof.

      "Contribution" shall mean any work of authorship, including
      the original version of the Work and any modifications or additions
      to that Work or Derivative Works thereof, that is intentionally
      submitted to Licensor for inclusion in the Work by the copyright owner
      or by an individual or Legal Entity authorized to submit on behalf of
      the copyright owner. For the purposes of this definition, "submitted"
      means any form of electronic, verbal, or written communication sent
      to the Licensor or its representatives, including but not limited to
      communication on electronic mailing lists, source code control systems,
      and issue tracking systems that are managed by, or on behalf of, the
      Licensor for the purpose of discussing and improving the Work, but
      excluding communication that is conspicuously marked or otherwise
      designated in writing by the copyright owner as "Not a Contribution."

      "Contributor" shall mean Licensor and any individual or Legal Entity
      on behalf of whom a Contribution has been received by Licensor and
      subsequently incorporated within the Work.

   2. Grant of Copyright License. Subject to the terms and conditions of
      this License, each Contributor hereby grants to You a perpetual,
      worldwide, non-exclusive, no-charge, royalty-free, irrevocable
      copyright license to reproduce, prepare Derivative Works of,
      publicly display, publicly perform, sublicense, and distribute the
      Work and such Derivative Works in Source or Object form.

   3. Grant of Patent License. Subject to the terms and conditions of
      this License, each Contributor hereby grants to You a perpetual,
      worldwide, non-exclusive, no-charge, royalty-free, irrevocable
      (except as stated in this section) patent license to make, have made,
      use, offer to sell, sell, import, and otherwise transfer the Work,
      where such license applies only to those patent claims licensable
      by such Contributor that are necessarily infringed by their
      Contribution(s) alone or by combination of their Contribution(s)
      with the Work to which such Contribution(s) was submitted. If You
      institute patent litigation against any entity (including a
      cross-claim or counterclaim in a lawsuit) alleging that the Work
      or a Contribution incorporated within the Work constitutes direct
      or contributory patent infringement, then any patent licenses
      granted to You under this License for that Work shall terminate
      as of the date such litigation is filed.

   4. Redistribution. You may reproduce and distribute copies of the
      Work or Derivative Works thereof in any medium, with or without
      modifications, and in Source or Object form, provided that You
      meet the following conditions:

      (a) You must give any other recipients of the Work or
          Derivative Works a copy of this License; and

      (b) You must cause any modified files to carry prominent notices
          stating that You changed the files; and

      (c) You must retain, in the Source form of any Derivative Works
          that You distribute, all copyright, patent, trademark, and
          attribution notices from the Source form of the Work,
          excluding those notices that do not pertain to any part of
          the Derivative Works; and

      (d) If the Work includes a "NOTICE" text file as part of its
          distribution, then any Derivative Works that You distribute must
          include a readable copy of the attribution notices contained
          within such NOTICE file, excluding those notices that do not
          pertain to any part of the Derivative Works, in at least one
          of the following places: within a NOTICE text file distributed
          as part of the Derivative Works; within the Source form or
          documentation, if provided along with the Derivative Works; or,
          within a display generated by the Derivative Works, if and
          wherever such third-party notices normally appear. The contents
          of the NOTICE file are for informational purposes only and
          do not modify the License. You may add Your own attribution
          notices within Derivative Works that You distribute, alongside
          or as an addendum to the NOTICE text from the Work, provided
          that such additional attribution notices cannot be construed
          as modifying the License.

      You may add Your own copyright statement to Your modifications and
      may provide additional or different license terms and conditions
      for use, reproduction, or distribution of Your modifications, or
      for any such Derivative Works as a whole, provided Your use,
      reproduction, and distribution of the Work otherwise complies with
      the conditions stated in this License.

   5. Submission of Contributions. Unless You explicitly state otherwise,
      any Contribution intentionally submitted for inclusion in the Work
      by You to the Licensor shall be under the terms and conditions of
      this License, without any additional terms or conditions.
      Notwithstanding the above, nothing herein shall supersede or modify
      the terms of any separate license agreement you may have executed
      with Licensor regarding such Contributions.

   6. Trademarks. This License does not grant permission to use the trade
      names, trademarks, service marks, or product names of the Licensor,
      except as required for reasonable and customary use in describing the
      origin of the Work and reproducing the content of the NOTICE file.

   7. Disclaimer of Warranty. Unless required by applicable law or
      agreed to in writing, Licensor provides the Work (and each
      Contributor provides its Contributions) on an "AS IS" BASIS,
      WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or
      implied, including, without limitation, any warranties or conditions
      of TITLE, NON-INFRINGEMENT, MERCHANTABILITY, or FITNESS FOR A
      PARTICULAR PURPOSE. You are solely responsible for determining the
      appropriateness of using or redistributing the Work and assume any
      risks associated with Your exercise of permissions under this License.

   8. Limitation of Liability. In no event and under no legal theory,
      whether in tort (including negligence), contract, or otherwise,
      unless required by applicable law (such as deliberate and grossly
      negligent acts) or agreed to in writing, shall any Contributor be
      liable to You for damages, including any direct, indirect, special,
      incidental, or consequential damages of any character arising as a
      result of this License or out of the use or inability to use the
      Work (including but not limited to damages for loss of goodwill,
      work stoppage, computer failure or malfunction, or any and all
      other commercial damages or losses), even if such Contributor
      has been advised of the possibility of such damages.

   9. Accepting Warranty or Additional Liability. While redistributing
      the Work or Derivative Works thereof, You may choose to offer,
      and charge a fee for, acceptance of support, warranty, indemnity,
      or other liability obligations and/or rights consistent with this
      License. However, in accepting such obligations, You may act only
      on Your own behalf and on Your sole responsibility, not on behalf
      of any other Contributor, and only if You agree to indemnify,
      defend, and hold each Contributor harmless for any liability
      incurred by, or claims asserted against, such Contributor by reason
      of your accepting any such warranty or additional liability.

   END OF TERMS AND CONDITIONS

   APPENDIX: How to apply the Apache License to your work.

      To apply the Apache License to your work, attach the following
      boilerplate notice, with the fields enclosed by brackets "[]"
      replaced with your own identifying information. (Don't include
      the brackets!)  The text should be enclosed in the appropriate
      comment syntax for the file format. We also recommend that a
      file or class name and description of purpose be included on the
      same "printed page" as the copyright notice for easier
      identification within third-party archives.

   Copyright 2025 The Specular Authors

   Licensed under the Apache License, Version 2.0 (the "License");
   you may not use this file except in compliance with the License.
   You may obtain a copy of the License at

       http://www.apache.org/licenses/LICENSE-2.0

   Unless required by applicable law or agreed to in writing, software
   distributed under the License is distributed on an "AS IS" BASIS,
   WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
   See the License for the specific language governing permissions and
   limitations under the License.
__SPECULAR_FILE_END__
cat > 'README.md' <<'__SPECULAR_FILE_END__'
<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="pics/logo.png">
    <img alt="specular" src="pics/logo.png" width=40%>
  </picture>
</p>

<h2 align="center">
Scaling formal specs for autonomous bug finding
</h2>

<p align="center">
  <a href="https://arxiv.org/abs/2607.25333">
    <img src="https://img.shields.io/badge/arXiv-2607.25333-b31b1b.svg" alt="arXiv: 2607.25333">
  </a>
  <a href="https://github.com/specular-org/Specular/actions/workflows/ci.yml">
    <img src="https://github.com/specular-org/Specular/actions/workflows/ci.yml/badge.svg?branch=main" alt="CI">
  </a>
  <a href="https://github.com/specular-org/Specular/blob/main/LICENSE">
    <img src="https://img.shields.io/badge/license-Apache--2.0-blue.svg" alt="License: Apache 2.0">
  </a>
</p>

> **Cyberattack clearance.** Model providers may block bug replay as a cybersecurity risk. We recommend running bug replay (the `confirm` phase) on a model that does not block it, such as GLM-5.4, through a [hybrid configuration](docs/Usage.md#hybrid-agent-configuration). To replay bugs with the latest OpenAI or Anthropic models instead, apply for Trusted Access ([OpenAI](https://chatgpt.com/cyber), [Anthropic](https://portal.anthropic.com/programs/cvp)), or let Specular retry blocked agents with [`--policy-retries`](docs/Usage.md#agents-and-authentication).

> **Specula is now Specular.** To update an existing install, follow [Switching from Specula](docs/Usage.md#switching-from-specula).

Specular (formerly Specula) finds deep bugs in concurrent and distributed system code. 
It uses coding agents to write TLA+ specs of the target system, including invariants that capture the system's correctness properties and formal models that describe the system implementation. It then model-checks the specs and reproduces violations at the code level. Specular has been used to find deep bugs in many open-source projects.

We maintain [a list of bugs found by Specular](https://docs.google.com/spreadsheets/d/1AVXdKjNfD4952hZqyB-_wTdrzeTw0SD73f3F0zWJ0as). We would love to hear about your experience using Specula and the bugs you found. Contact us!

Browse the [case-study archive](https://github.com/specular-org/specula-case-studies) for reports, models, and reproduction evidence. The `case-studies` submodule pins the archive and its [system and run indexes](https://github.com/specular-org/specula-case-studies/blob/2797de3e0801442d3451f26491ccfe876aaf2f2f/catalog/README.md) for this checkout.

## Prerequisites

- Python 3.10+ with pip
- [uv](https://docs.astral.sh/uv/)
- Java 21+ with Maven
- GitHub CLI `gh`
- Supported agents (Claude Code, Codex, Copilot CLI, Cursor CLI, OpenCode, Pi, or Antigravity CLI `agy`). Please contribute [adapters](./scripts/launch/adapters) for new agents.
- Coding agent. (Specular uses coding agents to read code, infer invariants, and reason about counterexamples.)
- **Machine:** We recommend at least 32 GB of RAM and 100 GB of free disk space; more RAM is preferable. See the [Usage Guide](./docs/Usage.md).

> **Windows:** run Specular inside [WSL2](https://learn.microsoft.com/windows/wsl/install). Native Windows (outside WSL2) is not supported yet.

## Recommended Coding Agents

We recommend using the following coding agents, which we actively test:
* Claude Code with Claude Opus 5.5 or Fable 5.2
* Codex with GPT-6-Astra or GPT-6.1-Sol

Other strong coding agents may work, but we do not test them regularly during our development. We recently tested Claude Code with the latest GLM, Kimi, and DeepSeek models (see [Usage Guide](./docs/Usage.md)).

**For the latest OpenAI and Anthropic models**, apply for Trusted Access through [OpenAI](https://chatgpt.com/cyber) and [Anthropic](https://portal.anthropic.com/programs/cvp), respectively. Without the required access, providers may block bug-reproduction requests during confirmation. If you cannot obtain access, use [hybrid configuration](./docs/Usage.md#hybrid-agent-configuration) to select another agent or model for that phase.

## Setup

```bash
git clone https://github.com/specular-org/Specular.git && cd Specular
uv tool install -e .   # installs the `specular` command
specular setup          # installs the agent skills and MCP tools, builds the bundled tools
```

<details>
<summary>Manual Setup</summary>

You need to set up the Specular Agent Skills and MCP with your coding agent.

- Symlink [the Specular `skills` directory](https://github.com/specular-org/Specular/tree/main/skills) to the one read by your coding agent, e.g., `~/.claude/skills` or `.claude/skills` for Claude Code, `~/.codex/skills` or `.agents/skills` for Codex, `.github/skills` for Copilot CLI, and `~/.cursor/skills` for Cursor CLI.
- Add the `trace_debugger`, `spec_analyzer`, and `inv_checking_tool` [MCP tools](https://github.com/specular-org/Specular/tree/main/tools/) to your agent config. Please [build the CFA tool](./tools/cfa) with Maven before adding `spec_analyzer`.

```bash
# for trace debugger MCP
cd tools/trace_debugger
python3 -m venv .venv
. .venv/bin/activate
pip install -r requirements.txt
cd ../..  # return to the Specular repository root

# for Claude Code
claude mcp add --transport stdio --scope project \
    tracedebugger \
    --env "SPECULAR_ROOT=$PWD" -- \
    "$PWD/tools/trace_debugger/.venv/bin/python" \
    "$PWD/tools/trace_debugger/mcp_server.py"

# for Codex
codex mcp add tracedebugger \
	--env "SPECULAR_ROOT=$PWD" -- \
	"$PWD/tools/trace_debugger/.venv/bin/python" \
	"$PWD/tools/trace_debugger/mcp_server.py"

# for GitHub Copilot CLI 1.0.21+
copilot mcp add tracedebugger \
    --env "SPECULAR_ROOT=$PWD" -- \
    "$PWD/tools/trace_debugger/.venv/bin/python" \
    "$PWD/tools/trace_debugger/mcp_server.py"
```

Automatic MCP configuration is skipped for older Copilot CLI versions; upgrade to the latest version to enable it.

</details>

## Auto Mode

```bash
specular run mysys \
  --artifact=/path/to/repo \
  --guidance=/absolute/path/to/mysys-guidance.md
```

The `mysys-guidance.md` is optional but recommended.
It is a configuration file that guides Specular to focus on target modules and scenarios,
	with consistent modeling scope across runs.
We provide a [template](./docs/modeling-guidance-template.md) and an
[example](./docs/modeling-guidance-example.md).

Outputs are stored in `runs/<run-id>`. 
After a run, start with `runs/latest/pipeline-summary.md`.

Add `--keep-original` to leave the source checkout untouched. Specular runs the
same agents against a full private copy and writes a reviewable source diff to
`runs/<run-id>/mysys/changes.patch`. Ignored build output is omitted, while
binary and trace contents remain in the private source instead of being
inlined. Specular does not apply the diff to the original checkout.

The detailed usage and configurations can be found in the [Usage Guide](./docs/Usage.md).

## Continuous Verification

Initialize a persistent model and harness, then check later source changes incrementally:

```bash
specular run --ci-init --ci-dir=/work/mysys-ci \
  --artifact=/path/to/repo --guidance=/path/to/mysys-guidance.md mysys
specular run --incremental --ci-dir=/work/mysys-ci
```

Keep the CI directory outside the source checkout. See [Add Specular to CI](docs/Usage.md#add-specular-to-ci) for setup, results, and the GitHub Actions workflow. Existing TLA+ models and verification assets can be imported with [Bring Your Own Model](docs/Usage.md#bring-your-own-model-byom).

## Interactive Mode

Open your coding agent in the Specular directory. The workflow is a sequence of skills, each producing input for the next:

`code-analysis` → `spec-generation` → `harness-generation` → `validation-workflow` → `bug-confirmation`

(Codex uses `$code-analysis`, `$spec-generation`, etc. after choosing `y` in `specular setup`, or `$specular-codex:code-analysis`, `$specular-codex:spec-generation`, etc. in plugin mode.)

To start, tell the agent your target and invoke the first skill:

```
This project is a Go implementation of Tendermint BFT consensus (cometbft/cometbft).
The reference algorithm is the Tendermint paper (arXiv:1807.04938). Run /code-analysis.
```

Each skill produces output files (e.g., `modeling-brief.md`, `base.tla`, traces) in `.specular-output` that the next skill will consume. 
When one skill completes, invoke the next. You can also run any skill independently, e.g., `validation-workflow` on an existing spec.

## Changelog

See [CHANGELOG.md](CHANGELOG.md) for release history and notable changes.

## Who uses Specular?

Specular is used by researchers and engineers at organizations including:

<p align="center">
  <a href="https://www.google.com"><img src="docs/logos/google.png" height="37" alt="Google"></a>&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;
  <a href="https://www.microsoft.com"><img src="docs/logos/microsoft.png" height="26" alt="Microsoft"></a>&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;
  <a href="https://www.amazon.com#gh-light-mode-only"><img src="docs/logos/amazon.png" height="35" alt="Amazon"></a><a href="https://www.amazon.com#gh-dark-mode-only"><img src="docs/logos/amazon-dark.png" height="35" alt="Amazon"></a>&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;
  <a href="https://www.nvidia.com#gh-light-mode-only"><img src="docs/logos/nvidia.png" height="25" alt="NVIDIA"></a><a href="https://www.nvidia.com#gh-dark-mode-only"><img src="docs/logos/nvidia-dark.png" height="25" alt="NVIDIA"></a>&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;
  <a href="https://www.oracle.com"><img src="docs/logos/oracle.png" height="16" alt="Oracle"></a>&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;
  <a href="https://www.huawei.com#gh-light-mode-only"><img src="docs/logos/huawei.png" height="48" alt="Huawei"></a><a href="https://www.huawei.com#gh-dark-mode-only"><img src="docs/logos/huawei-dark.png" height="48" alt="Huawei"></a>
</p>

<p align="center">
  <a href="https://www.alibabagroup.com#gh-light-mode-only"><img src="docs/logos/alibaba.png" height="18" alt="Alibaba Group"></a><a href="https://www.alibabagroup.com#gh-dark-mode-only"><img src="docs/logos/alibaba-dark.png" height="18" alt="Alibaba Group"></a>&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;
  <a href="https://www.uber.com#gh-light-mode-only"><img src="docs/logos/uber.png" height="22" alt="Uber"></a><a href="https://www.uber.com#gh-dark-mode-only"><img src="docs/logos/uber-dark.png" height="22" alt="Uber"></a>&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;
  <a href="https://www.antgroup.com#gh-light-mode-only"><img src="docs/logos/ant-group.png" height="39" alt="Ant Group"></a><a href="https://www.antgroup.com#gh-dark-mode-only"><img src="docs/logos/ant-group-dark.png" height="39" alt="Ant Group"></a>&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;
  <a href="https://www.mongodb.com#gh-light-mode-only"><img src="docs/logos/mongodb.png" height="30" alt="MongoDB"></a><a href="https://www.mongodb.com#gh-dark-mode-only"><img src="docs/logos/mongodb-dark.png" height="30" alt="MongoDB"></a>&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;
  <a href="https://www.datadoghq.com#gh-light-mode-only"><img src="docs/logos/datadog.png" height="29" alt="Datadog"></a><a href="https://www.datadoghq.com#gh-dark-mode-only"><img src="docs/logos/datadog-dark.png" height="29" alt="Datadog"></a>&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;
  <a href="https://www.cloudera.com"><img src="docs/logos/cloudera.png" height="16" alt="Cloudera"></a>
</p>

<p align="center">
  <a href="https://shopee.com"><img src="docs/logos/shopee.png" height="35" alt="Shopee"></a>&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;
  <a href="https://milvus.io"><img src="docs/logos/milvus.png" height="27" alt="Milvus"></a>&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;
  <a href="https://ozone.apache.org#gh-light-mode-only"><img src="docs/logos/ozone.png" height="25" alt="Apache Ozone"></a><a href="https://ozone.apache.org#gh-dark-mode-only"><img src="docs/logos/ozone-dark.png" height="25" alt="Apache Ozone"></a>&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;
  <a href="https://ratis.apache.org#gh-light-mode-only"><img src="docs/logos/ratis.png" height="27" alt="Apache Ratis"></a><a href="https://ratis.apache.org#gh-dark-mode-only"><img src="docs/logos/ratis-dark.png" height="27" alt="Apache Ratis"></a>&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;
  <a href="https://asterinas.github.io"><img src="docs/logos/asterinas.png" height="31" alt="Asterinas"></a>&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;
  <a href="https://sregym.com"><img src="docs/logos/sregym.png" height="31" alt="SREGym"></a>
</p>

<p align="center">
  <a href="https://foundation.tlapl.us#gh-light-mode-only"><img src="docs/logos/tlaplus.png" height="28" alt="TLA+ Foundation"></a><a href="https://foundation.tlapl.us#gh-dark-mode-only"><img src="docs/logos/tlaplus-dark.png" height="28" alt="TLA+ Foundation"></a>&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;
  <a href="https://illinois.edu#gh-light-mode-only"><img src="docs/logos/uiuc.png" height="32" alt="University of Illinois Urbana-Champaign"></a><a href="https://illinois.edu#gh-dark-mode-only"><img src="docs/logos/uiuc-dark.png" height="32" alt="University of Illinois Urbana-Champaign"></a>&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;
  <a href="https://www.berkeley.edu#gh-light-mode-only"><img src="docs/logos/berkeley.png" height="35" alt="UC Berkeley"></a><a href="https://www.berkeley.edu#gh-dark-mode-only"><img src="docs/logos/berkeley-dark.png" height="35" alt="UC Berkeley"></a>&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;
  <a href="https://www.purdue.edu#gh-light-mode-only"><img src="docs/logos/purdue.png" height="36" alt="Purdue University"></a><a href="https://www.purdue.edu#gh-dark-mode-only"><img src="docs/logos/purdue-dark.png" height="36" alt="Purdue University"></a>&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;
  <a href="https://www.nyu.edu#gh-light-mode-only"><img src="docs/logos/nyu.png" height="38" alt="New York University"></a><a href="https://www.nyu.edu#gh-dark-mode-only"><img src="docs/logos/nyu-dark.png" height="38" alt="New York University"></a>
</p>

<p align="center">
  <a href="https://www.virginia.edu#gh-light-mode-only"><img src="docs/logos/uva.png" height="36" alt="University of Virginia"></a><a href="https://www.virginia.edu#gh-dark-mode-only"><img src="docs/logos/uva-dark.png" height="36" alt="University of Virginia"></a>&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;
  <a href="https://ucsd.edu#gh-light-mode-only"><img src="docs/logos/ucsd.png" height="24" alt="UC San Diego"></a><a href="https://ucsd.edu#gh-dark-mode-only"><img src="docs/logos/ucsd-dark.png" height="24" alt="UC San Diego"></a>
</p>

## Acknowledgement

We are grateful to the generous support from:
* TLA+ Foundation
* OpenAI
* Anthropic (AI for Science Program)
* Qingrong Chen

## License

[Apache License 2.0](LICENSE).
__SPECULAR_FILE_END__
cat > 'pyproject.toml' <<'__SPECULAR_FILE_END__'
[build-system]
requires = ["setuptools>=68"]
build-backend = "setuptools.build_meta"

[project]
name = "specular"
version = "1.6.0"
description = "Specular: a framework for finding deep bugs in system code using TLA+."
readme = "README.md"
requires-python = ">=3.10"
license = { file = "LICENSE" }

[project.optional-dependencies]
dev = [
    "pytest",
    "pytest-asyncio",
    "pytest-xdist",
    "mcp>=1.0.0",
    "jsonschema>=4.0.0",
    "mypy",
]

# The repo-root `specular` launcher is a shim to the same dispatcher.
[project.scripts]
specular = "specular.cli:main"

[tool.setuptools.packages.find]
where = ["src"]
include = ["specular*"]

# Ship the externalized agent-prompt templates (markdown) inside the wheel.
[tool.setuptools.package-data]
"specular.prompts" = ["**/*.md"]

# mypy gates only the typed migration code; the rest of the repo is untyped.
[tool.mypy]
python_version = "3.10"
strict = true
files = [
    "src/specular",
    "tests",
]
mypy_path = "src"

# Ruff config for the Specular main repo (code-cleanliness gate; see .github/workflows/ci.yml).
# Submodules (case-studies, tools/tlaplus*, tools/SysMoBench) and experiment/vendor
# dirs are excluded so they are linted in their own repos, not here.
[tool.ruff]
line-length = 120
target-version = "py310"
extend-exclude = [
    "case-studies",
    "tools/tlaplus",
    "tools/tlaplus-ai-tools",
    "tools/SysMoBench",
    "experiments",
    "data",
    "traces",
    "logs",
    "_build",
    "lib",
    ".specular-output",
]

[tool.ruff.lint]
select = [
    "E",    # pycodestyle errors
    "F",    # Pyflakes
    "UP",   # pyupgrade
    "B",    # flake8-bugbear
    "SIM",  # flake8-simplify
    "I",    # isort
]
ignore = [
    "E501",   # line too long (handled by formatter)
    "SIM102", # nested if statements
    "SIM115", # open() w/o context manager: dual-mode readers accept caller-owned handles
]

[tool.ruff.lint.per-file-ignores]
# Tests manipulate sys.path before importing project modules.
"**/tests/**/*.py" = ["E402"]
# Dual-mode entry: a sys.path bootstrap must run before the package import
# so the file also works invoked by path (launch_pipeline.sh shim).
"src/specular/pipelinelib.py" = ["E402"]

[tool.ruff.format]
quote-style = "double"
docstring-code-format = true

[tool.pytest.ini_options]
testpaths = ["tests"]
# A hung test dumps every thread's stack instead of only hitting the CI job timeout.
faulthandler_timeout = 300
__SPECULAR_FILE_END__
cat > 'scripts/exp/ablation/REPORT.md' <<'__SPECULAR_FILE_END__'
# Ablation Experiment Report

**Date**: 2026-03-23
**Objective**: Evaluate Specula's effectiveness and isolate each component's contribution.

## 1. Experiment Setup

### 1.1 Configurations

| Config | Type | Description | Phases | Skills |
|--------|------|-------------|--------|--------|
| **Specula** | Production | Actual pipeline results (multi-session, human-in-the-loop) | All | 9 Specula |
| no-code-analysis | Ablation | Skip Phase 1, generic system description | P2→P2.5→P3A→P3B | Specula (no code_analysis) |
| no-trace-validation | Ablation | Skip harness + trace validation | P1→P2→P3B | Specula (no harness/trace) |
| no-scenarios | Ablation | Phase 1 without Scenario framework | P1*→P2→P2.5→P3A→P3B | All Specula |
| agent-tla-tools | Baseline | Agent + official TLA+ tools/skills | Single call | 6 TLA+ community |
| agent-basic | Baseline | Agent + file/bash tools only | Single call | None |

### 1.2 Target Systems

| System | Language | Source LoC | Reference | Known Bugs (Ground Truth) |
|--------|----------|----------:|-----------|--------------------------|
| etcd-raft | Go | 26,495 | Raft (Ongaro 2014) | 2: ER-1, ER-2 (LeaseRead stale reads) |
| autobahn | Rust | 24,544 | Autobahn BFT | 8: DA-1,2,3,4,5,6,14,27 (agreement/TC/view change) |
| libgomp | C | 161,911 | OpenMP Flat Barrier | 2: #28 (cancel+task race), #29 (fulfill deadlock) |

### 1.3 Isolation

- Each experiment runs in an isolated workspace (own `.git/`, `.claude/skills/`, `.claude/settings.json`)
- Only config-specified skills and MCP tools are visible
- Multi-phase configs execute each phase as an independent `claude --print` call
- Prompt fed via stdin to prevent `pkill -f` collateral kills

## 2. RQ2: Resources Required

### 2.1 Runtime vs Codebase Size

| System | Source LoC | Specula Runtime | Cost (API equiv.) | Output Tokens |
|--------|----------:|--------:|--------:|--------:|
| autobahn | 24,544 | 157 min | $34.01 | 442K |
| etcd-raft | 26,495 | 156 min | $37.55 | 351K |
| libgomp | 161,911 | 141 min | $53.02 | 467K |

**Observation**: libgomp has 6x the code but similar runtime and tokens. Specula's cost depends on **protocol complexity** (state space, Scenario count), not codebase size. libgomp's extra cost is in P2.5 ($26, GCC build system complexity), not P1 (code analysis).

### 2.2 Per-Phase Runtime Breakdown

| Phase | etcd-raft | autobahn | libgomp |
|-------|--------:|--------:|--------:|
| P1: Code Analysis | 14m | 20m | 15m |
| P2: Spec Generation | 10m | 44m | 25m |
| P2.5: Harness Generation | 32m | 29m | 41m |
| P3A: Trace Validation | 20m | 32m | 44m |
| P3B: Model Checking | 80m | 33m | 16m |
| **Total** | **156m** | **157m** | **141m** |

### 2.3 Per-Phase Cost Breakdown

| Phase | etcd-raft | autobahn | libgomp | Avg % |
|-------|--------:|--------:|--------:|------:|
| P1: Code Analysis | $5.31 | $8.58 | $7.37 | ~17% |
| P2: Spec Generation | $2.80 | $5.83 | $3.04 | ~9% |
| P2.5: Harness Generation | $13.61 | $11.70 | $26.19 | ~41% |
| P3A: Trace Validation | $5.39 | $3.78 | $13.30 | ~18% |
| P3B: Model Checking | $10.44 | $4.12 | $3.12 | ~14% |
| **Total** | **$37.55** | **$34.01** | **$53.02** | |

## 3. RQ3: Comparison with Baselines

### 3.1 Bug Finding Results (Primary Metric)

#### Ground Truth Comparison

| Config | etcd-raft (GT=2) | autobahn (GT=8) | libgomp (GT=2) | **Total (GT=12)** | FP |
|--------|:---:|:---:|:---:|:---:|:---:|
| **Specula** | **2** | **8** | **2** | **12/12** | 0 |
| no-trace-validation | 0 | 6 (DA-1,2,3,4,5,6) | 1 (#29) | **7/12** | 0 |
| no-scenarios | 0 | 4 (DA-1,2,3,5) | 1 (#28) | **5/12** | 0 |
| agent-basic | 0 | 3 (DA-5,6,14) | 0 | **3/12** | 2 |
| no-code-analysis | 0 | 1 (DA-5) | 0 | **1/12** | 1 |
| agent-tla-tools | 0 | 0 | 0 | **0/12** | 0 |

#### Per-Bug Detection Matrix (autobahn)

| Bug | Specula | no-trace-val | no-scenarios | agent-basic | no-code-anal | agent-tla |
|-----|:---:|:---:|:---:|:---:|:---:|:---:|
| DA-1 (QC not binding) | Y | Y | Y | - | - | - |
| DA-2 (empty Timeout digest) | Y | Y | Y | - | - | - |
| DA-3 (TC verify always Ok) | Y | Y | Y | - | - | - |
| DA-4 (no leader check) | Y | Y | - | - | - | - |
| DA-5 (wrong winning_view) | Y | Y | Y | Y | Y | - |
| DA-6 (no Confirm dedup) | Y | Y | - | Y | - | - |
| DA-14 (no commit idempotency) | Y | - | - | Y | - | - |
| DA-27 (HashMap ordering) | Y | - | - | - | - | - |

#### Per-Bug Detection Matrix (libgomp)

| Bug | Specula | no-trace-val | no-scenarios | agent-basic | no-code-anal | agent-tla |
|-----|:---:|:---:|:---:|:---:|:---:|:---:|
| #28 (cancel+task race) | Y | - | Y | - | - | - |
| #29 (fulfill deadlock) | Y | Y | - | - | - | - |

### 3.2 Ablation Analysis

#### Effect of Removing Each Component (relative to Specula)

| Removed Component | GT Bugs Found | Change | Key Impact |
|-------------------|:---:|--------|------------|
| (none — Specula) | 12/12 | baseline | — |
| Code Analysis (-P1) | 1/12 | **-92%** | Without deep code analysis, spec only models textbook protocol; misses all implementation-specific mechanisms |
| Scenarios (-S) | 5/12 | **-58%** | Findings exist but aren't organized into targetable mechanisms; spec modeling is shallower |
| Trace Validation (-P2.5/P3A) | 7/12 | **-42%** | Spec not validated against implementation; may contain inaccuracies but still covers right mechanisms |

#### Why Each Component Matters

**Code Analysis (P1)** — the most critical component:
- Without P1, the agent doesn't know WHICH implementation-specific mechanisms to model
- no-code-analysis spec for libgomp: 171 LoC, 5 variables (basic barrier only)
- Specula spec for libgomp: 626 LoC, 15 variables (barrier + task + cancel + lock)
- Result: 0 vs 2 bugs found

**Scenarios** — organizes findings into actionable targets:
- Without Scenarios, P1 still finds ReadIndex/cancel/Byzantine issues (flat list)
- But P2 doesn't build deep enough models — e.g., `committedInTerm` boolean vs full ReadIndex queue
- Result: 5 vs 12 bugs found

**Trace Validation (P2.5+P3A)** — ensures spec-implementation fidelity:
- Without trace validation, spec may model mechanisms correctly but with subtle inaccuracies
- Interestingly, no-trace-validation found 7/12 bugs — competitive with Specula on autobahn
- The value shows more for harder bugs requiring precise spec-impl alignment

### 3.3 Baseline Analysis

| | agent-tla-tools | agent-basic |
|--|---|---|
| **Bugs found** | 0/12 | 3/12 (+ 2 FP) |
| **Key limitation** | All-honest model (no Byzantine faults), no implementation-specific mechanisms | No methodology; some bugs found by chance but with false positives |
| **Spec depth** | 346 LoC avg, 9 variables | 323 LoC avg, 9 variables |
| **MC spec** | 16 LoC (minimal wrapper) | 13 LoC (minimal wrapper) |
| **Why agent-basic > agent-tla-tools** | agent-tla-tools followed community skills which guide toward "correct" specs; agent-basic was unconstrained and happened to model some Byzantine behavior for autobahn |

### 3.4 Conformance (Trace Validation)

Conformance measures whether a spec faithfully models the implementation's behavior.
Evaluated by replaying NDJSON execution traces against each spec via TLC.

Two metrics:
- **Action coverage**: of the distinct action types in the trace, how many were successfully matched by the spec (i.e., TLC executed the action and post-state matched)?
- **Event coverage**: of all trace events, how many were consumed before TLC deadlocked?

All experiments use the same traces (collected by Specula's Phase 2.5 harness).
All prompts include explicit modeling requirements specifying which actions must be modeled.

#### Conformance Results

| Config | etcd-raft | autobahn | libgomp |
|--------|:---------:|:--------:|:-------:|
| full / no-code-analysis / no-scenarios | 100% act, 100% evt | 100% act, 100% evt | 100% act, 100% evt |
| no-trace-validation | 83% act, 88% evt | 100% act, 100% evt | 25% act, 4% evt |
| agent-tla-tools | 25% act, 7% evt | 17% act, 6% evt | 25% act, 4% evt |
| agent-basic | 16% act, 5% evt | 17% act, 6% evt | 38% act, 6% evt |

Evaluation details:
- etcd-raft: 4 traces, 202 events, 12 action types
- autobahn: 3 traces, 31 events, 6 action types
- libgomp: 1 trace, 48 events, 8 action types

#### Failure Analysis

| Config × System | First Failure | Root Cause |
|-----------------|---------------|------------|
| no-trace-validation × etcd-raft | CheckQuorum, Crash | Trace.tla mapping incomplete for 2 action types |
| agent-tla-tools × etcd-raft | HandleAppendEntriesRequest | BecomeLeader doesn't append no-op entry or send AE |
| agent-basic × etcd-raft | HandleRequestVoteResponse | Spec bug: `SendAll` and `Discard` both assign `messages'` |
| agent-tla-tools × autobahn | SendConfirm | Action exists but parameter/granularity mismatch with trace |
| agent-basic × autobahn | SendConfirm | Same as above |
| all three × libgomp | HandleTasks_AcquireLock | Spec merges lock→dequeue→execute→release into atomic action; trace has 6 separate steps |

#### Why Trace Validation Matters

Configs that went through Phase 3A (trace validation) achieve 100% conformance because
the spec was iteratively fixed until all traces passed.

Configs WITHOUT trace validation fail due to:

1. **Spec bugs**: Contradictory variable assignments (agent-basic etcd-raft), missing protocol steps (agent-tla-tools etcd-raft)
2. **Granularity mismatch**: Spec models the right mechanism but at wrong granularity (all three on libgomp: atomic task handling vs 6-step lock protocol)
3. **Naming/parameter mismatch**: Action exists but with different signature (baselines on autobahn)

All three failure types are only detectable — and fixable — through iterative trace validation (Phase 3A).

**etcd-raft caveat**: no-trace-validation scores 83% on etcd-raft because (a) the etcd-raft
repo contains an official TLA+ spec that all agents can reference, and (b) Raft is a
well-documented protocol. This inflates etcd-raft conformance scores across all configs.

### 3.5 Spec Quality Comparison

| Metric | Specula (full sim) | no-code-analysis | no-trace-val | no-scenarios | agent-tla-tools | agent-basic |
|--------|-----:|-----:|-----:|-----:|-----:|-----:|
| Avg Spec LoC | 800 | 457 | 1024 | 756 | 346 | 323 |
| Avg State Variables | 22 | ~9 | ~18 | ~18 | 9 | 9 |
| Avg MC.tla LoC | 186 | 84 | 212 | 230 | 16 | 13 |
| Fault injection counters | 3-9 | 2-5 | 3-8 | 3-9 | 0 | 0 |
| Source code refs | 40-60+ | ~10 | 30-50 | 30-50 | ~10 | ~6-10 |
| Modeling brief | Yes | No | Yes | Yes | No | No |
| Trace spec | Yes | Yes | No | Yes | No | No |

### 3.5 Resource Usage Comparison

| Config | Avg Cost | Avg Time | Avg OutTok |
|--------|--------:|--------:|--------:|
| Specula (full sim) | $41.53 | 152m | 420K |
| no-scenarios | $29.59 | 121m | 306K |
| no-code-analysis | $15.83 | 88m | 207K |
| no-trace-validation | $13.39 | 55m | 176K |
| agent-tla-tools | $5.33 | 95m | 69K |
| agent-basic | $2.65 | 18m | 37K |

## 4. Key Findings

### Finding 1: Code analysis is the most critical component (-92% bugs without it)

Without Phase 1 code analysis, the agent models only the textbook protocol and misses implementation-specific mechanisms where bugs live. This is the single largest contributor to Specula's effectiveness.

### Finding 2: Scenario framework doubles bug detection (+58% vs flat analysis)

Scenarios organize scattered findings into actionable modeling targets. Without them, the agent finds the same issues but builds shallower models — e.g., a boolean flag instead of a full ReadIndex queue.

### Finding 3: Trace validation ensures spec-implementation fidelity

Trace validation (P3A) achieves 100% conformance by iteratively fixing spec-implementation mismatches. Without it, conformance drops to 68% (no-trace-validation) or 10% (baselines). The gap is most visible on libgomp where specs without trace validation achieve only 4-6% event coverage — they model task handling as atomic operations while the implementation uses a 6-step lock→dequeue→unlock→execute→lock→bookkeep→unlock protocol. Only iterative trace validation can align spec granularity to implementation reality.

### Finding 4: Official TLA+ tools alone are insufficient (0 bugs)

agent-tla-tools with community skills and MCP tools found 0 ground truth bugs. Having tools without Specula's methodology (scenarios, code analysis, trace validation) is not enough.

### Finding 5: Cost scales with methodology depth, ROI is overwhelming

Specula costs ~8x more than baselines ($41 vs $5) but finds 12 bugs vs 0-3. The cost is dominated by P2.5 (harness generation, ~41%) which involves complex build system interactions.

## 5. Threats to Validity

1. **Single run per config x target**: Results may vary across runs. Future work: token-matched multi-run comparison.
2. **etcd-raft LeaseRead**: All automated configs missed ER-1/ER-2. These require modeling LeaseRead (not just ReadIndex) — the full spec has the infrastructure but needs a `LeaseRead` action added. Verification in progress.
3. **DA-27 missed by all configs**: HashMap iteration non-determinism requires modeling language-level data structure semantics, beyond protocol-level modeling.
4. **Token budget not controlled**: Specula used ~8x more tokens. A fairer comparison would give baselines the same budget across multiple runs.

## 6. Experiment Infrastructure

All experiment code is at `scripts/exp/ablation/`:

```
scripts/exp/ablation/
├── run.sh                  # Single experiment runner (single/multi-phase)
├── run_matrix.sh           # Matrix runner (configs x targets)
├── configs/                # 6 experiment configurations
├── prompts/                # Phase-specific prompt templates
├── lib/                    # Shared utilities (workspace isolation, prompt rendering)
├── eval/                   # Result collection scripts
├── targets.txt             # Target systems
└── results/                # Experiment outputs
    ├── 20260320_124147/    # Baseline runs (agent-basic, agent-tla-tools)
    ├── 20260321_full/      # Specula full simulation (5-phase)
    └── 20260322_134701/    # Ablation runs (no-code-analysis, no-trace-val, no-scenarios)
```
__SPECULAR_FILE_END__
cat > 'scripts/exp/ablation/configs/_defaults.sh' <<'__SPECULAR_FILE_END__'
# Default experiment configuration.
# Sourced by all config files. Override values as needed.

ABLATION_ID=""
ABLATION_GROUP=""       # "ablation" or "baseline"
ABLATION_DESC=""

# Agent settings
MAX_BUDGET="${MAX_BUDGET:-0}"   # 0 = unlimited (can be overridden by CLI), in USD
AGENT="claude-code"

# ── Single-phase mode (baselines) ──
# PROMPT_TEMPLATE: filename under prompts/ for a single agent call
PROMPT_TEMPLATE=""

# ── Multi-phase mode (Specula pipeline) ──
# When MULTI_PHASE=true, PHASE_PROMPTS is used instead of PROMPT_TEMPLATE.
# Each entry is a prompt filename. Phases run sequentially in the same workspace,
# each as an independent agent call. Previous phases' outputs are visible as files.
MULTI_PHASE=false
PHASE_PROMPTS=()

# Skill isolation — controls which skills are visible in workspace .claude/skills/
SPECULAR_SKILLS=("ALL")
TLAPLUS_SKILLS=()
MCP_TOOLS=true
__SPECULAR_FILE_END__
cat > 'scripts/exp/ablation/configs/_no-trace-validation.sh' <<'__SPECULAR_FILE_END__'
# Ablation: skip Phase 2.5 + Phase 3A (harness + trace validation).
# Spec goes directly to model checking without trace-based refinement.

ABLATION_ID="no-trace-validation"
ABLATION_GROUP="ablation"
ABLATION_DESC="Skip trace validation: no harness, no trace-based spec refinement"

MULTI_PHASE=true
PHASE_PROMPTS=(
  "full-p1.md"                  # Phase 1: Code Analysis (same as full)
  "no-trace-validation-p2.md"   # Phase 2: Spec Gen (no Trace.tla needed)
  "full-p3b.md"                 # Phase 3B: Model Checking (same as full)
)

SPECULAR_SKILLS=("code_analysis" "spec_generation" "tla-checking-workflow" "validation-workflow")
TLAPLUS_SKILLS=()
MCP_TOOLS=true
__SPECULAR_FILE_END__
cat > 'scripts/exp/ablation/configs/agent-basic.sh' <<'__SPECULAR_FILE_END__'
# Baseline: agent loop with file tools, no TLA+ MCP, no Specula skills.
# Generic coding agent applied to TLA+ spec generation.

ABLATION_ID="agent-basic"
ABLATION_GROUP="baseline"
ABLATION_DESC="Agent loop with file/bash tools, no TLA+ tools, no methodology"
PROMPT_TEMPLATE="agent-basic.md"

SPECULAR_SKILLS=()
TLAPLUS_SKILLS=()
MCP_TOOLS=false
__SPECULAR_FILE_END__
cat > 'scripts/exp/ablation/configs/agent-tla-tools.sh' <<'__SPECULAR_FILE_END__'
# Baseline: agent loop with TLA+ MCP tools + official TLA+ skills,
# but no Specula skills/methodology.

ABLATION_ID="agent-tla-tools"
ABLATION_GROUP="baseline"
ABLATION_DESC="Agent loop with TLA+ MCP tools + official skills, no Specula methodology"
PROMPT_TEMPLATE="agent-tla-tools.md"

SPECULAR_SKILLS=()
TLAPLUS_SKILLS=("ALL")
MCP_TOOLS=true
__SPECULAR_FILE_END__
cat > 'scripts/exp/ablation/configs/bare-llm.sh' <<'__SPECULAR_FILE_END__'
# Baseline: bare LLM, single prompt, no tools, no methodology.
# Corresponds to SysMoBench "Basic Modeling Agent".

ABLATION_ID="bare-llm"
ABLATION_GROUP="baseline"
ABLATION_DESC="Single LLM prompt with feedback loop for syntax/runtime errors"
PROMPT_TEMPLATE="bare-llm.md"

SPECULAR_SKILLS=()
TLAPLUS_SKILLS=()
MCP_TOOLS=false
__SPECULAR_FILE_END__
cat > 'scripts/exp/ablation/configs/full.sh' <<'__SPECULAR_FILE_END__'
# Full Specula pipeline — all phases, each as independent agent call.
# Group 1 (ablation) baseline.

ABLATION_ID="full"
ABLATION_GROUP="ablation"
ABLATION_DESC="Full Specula pipeline (6 phases, sequential agent calls)"

MULTI_PHASE=true
PHASE_PROMPTS=(
  "full-p1.md"    # Phase 1: Code Analysis → modeling-brief.md
  "full-p2.md"    # Phase 2: Spec Generation → base.tla, MC.tla, Trace.tla
  "full-p2.5.md"  # Phase 2.5: Harness → instrumented code + traces
  "full-p3a.md"   # Phase 3A: Trace Validation → iterative spec fixes
  "full-p3b.md"   # Phase 3B: Model Checking → bug-report.md
  "full-p4.md"    # Phase 4: Bug Confirmation → confirmed bug-report.md
)

SPECULAR_SKILLS=("ALL")
TLAPLUS_SKILLS=()
MCP_TOOLS=true
__SPECULAR_FILE_END__
cat > 'scripts/exp/ablation/configs/no-code-analysis.sh' <<'__SPECULAR_FILE_END__'
# Ablation: skip Phase 1 (code analysis).
# Spec generation receives only generic system info, no modeling brief.

ABLATION_ID="no-code-analysis"
ABLATION_GROUP="ablation"
ABLATION_DESC="Skip Phase 1: no code analysis, generic system description only"

MULTI_PHASE=true
PHASE_PROMPTS=(
  "no-code-analysis-p2.md"  # Phase 2: Spec Gen with generic brief
  "full-p2.5.md"            # Phase 2.5: Harness (same as full)
  "full-p3a.md"             # Phase 3A: Trace Validation (same as full)
  "full-p3b.md"             # Phase 3B: Model Checking (same as full)
  "full-p4.md"              # Phase 4: Bug Confirmation (same as full)
)

SPECULAR_SKILLS=("spec_generation" "harness-generation" "tla-trace-workflow" "tla-checking-workflow" "validation-workflow" "bug-confirmation")
TLAPLUS_SKILLS=()
MCP_TOOLS=true
__SPECULAR_FILE_END__
cat > 'scripts/exp/ablation/configs/no-phase-3.sh' <<'__SPECULAR_FILE_END__'
# Ablation: skip all verification (Phase 2.5 + Phase 3A + Phase 3B).
# Only code analysis and spec generation, no checking at all.

ABLATION_ID="no-phase-3"
ABLATION_GROUP="ablation"
ABLATION_DESC="Skip all verification: no harness, no trace validation, no model checking"

MULTI_PHASE=true
PHASE_PROMPTS=(
  "full-p1.md"              # Phase 1: Code Analysis (same as full)
  "no-trace-validation-p2.md"  # Phase 2: Spec Gen (no Trace.tla needed)
)

SPECULAR_SKILLS=("code_analysis" "spec_generation")
TLAPLUS_SKILLS=()
MCP_TOOLS=true
__SPECULAR_FILE_END__
cat > 'scripts/exp/ablation/configs/no-scenarios.sh' <<'__SPECULAR_FILE_END__'
# Ablation: Phase 1 without Scenario framework.
# Code analysis runs, but findings are not organized into Scenarios.

ABLATION_ID="no-scenarios"
ABLATION_GROUP="ablation"
ABLATION_DESC="Phase 1 without Scenario grouping; flat analysis only"

MULTI_PHASE=true
PHASE_PROMPTS=(
  "no-scenarios-p1.md"  # Phase 1: Analysis without Scenarios
  "full-p2.md"             # Phase 2: Spec Gen (same as full)
  "full-p2.5.md"           # Phase 2.5: Harness (same as full)
  "full-p3a.md"            # Phase 3A: Trace Validation (same as full)
  "full-p3b.md"            # Phase 3B: Model Checking (same as full)
  "full-p4.md"             # Phase 4: Bug Confirmation (same as full)
)

SPECULAR_SKILLS=("ALL")
TLAPLUS_SKILLS=()
MCP_TOOLS=true
__SPECULAR_FILE_END__
cat > 'scripts/exp/ablation/eval/check_invariant.py' <<'__SPECULAR_FILE_END__'
#!/usr/bin/env python3
"""Check a single invariant against a spec using TLC simulation."""

import contextlib
import json
import os
import re
import subprocess
import sys

spec_dir = sys.argv[1]
inv_file = sys.argv[2]  # JSON file with concretized invariants
inv_name = sys.argv[3]
tla2tools = sys.argv[4]
community = sys.argv[5]

invariants = json.load(open(inv_file))
inv_def = invariants.get(inv_name, "TRUE")

if inv_def == "TRUE":
    print("SKIP")
    sys.exit(0)

# Read MC.tla to find what module it extends
mc_path = os.path.join(spec_dir, "MC.tla")
mc_content = open(mc_path).read()
extends_match = re.search(r"EXTENDS\s+(\w+)", mc_content)
base_module = extends_match.group(1) if extends_match else "base"

# Write temporary check module
check_tla = os.path.join(spec_dir, "_InvCheck.tla")
check_cfg = os.path.join(spec_dir, "_InvCheck.cfg")

with open(check_tla, "w") as f:
    f.write("---- MODULE _InvCheck ----\n")
    f.write(f"EXTENDS {base_module}\n\n")
    # MC module may define additional operators needed
    f.write(f"MCInv_{inv_name} ==\n")
    # Clean up the invariant definition - extract just the body
    body = inv_def
    # Remove the "Name ==" prefix if present
    body = re.sub(r"^\w+\s*==\s*", "", body, count=1).strip()
    f.write(f"  {body}\n")
    f.write("====\n")

# Copy MC.cfg and replace invariants
mc_cfg_content = open(os.path.join(spec_dir, "MC.cfg")).read()
# Remove existing INVARIANT/INVARIANTS block
mc_cfg_content = re.sub(r"INVARIANTS?\s*\n(?:\s+\w+\s*\n)*", "", mc_cfg_content)
# Change SPECIFICATION to use MCSpec from MC module (need to extend MC instead)
# Actually, simpler: extend MC module which already extends base
with open(check_tla, "w") as f:
    mc_module = re.search(r"MODULE\s+(\w+)", mc_content).group(1)
    f.write("---- MODULE _InvCheck ----\n")
    f.write(f"EXTENDS {mc_module}\n\n")
    f.write(f"MCInv_{inv_name} ==\n")
    body = re.sub(r"^\w+\s*==\s*", "", inv_def, count=1).strip()
    f.write(f"  {body}\n")
    f.write("====\n")

with open(check_cfg, "w") as f:
    # Use MC.cfg but replace invariants
    for line in open(os.path.join(spec_dir, "MC.cfg")):
        if line.strip().startswith("INVARIANT"):
            continue
        # Skip indented invariant names under INVARIANTS block
        if re.match(r"^\s+MC\w+|^\s+\w+Inv|^\s+\w+Safety|^\s+TypeOK", line):
            continue
        f.write(line)
    f.write(f"\nINVARIANT\n    MCInv_{inv_name}\n")

# Run TLC
try:
    result = subprocess.run(
        [
            "java",
            "-Xss8m",
            "-Xmx4g",
            "-XX:+UseParallelGC",
            "-cp",
            f"{tla2tools}:{community}",
            "tlc2.TLC",
            "_InvCheck.tla",
            "-config",
            "_InvCheck.cfg",
            "-deadlock",
            "-noTE",
            "-simulate",
            "num=1000",
            "-workers",
            "1",
        ],
        cwd=spec_dir,
        capture_output=True,
        text=True,
        timeout=30,
    )
    output = result.stdout + result.stderr

    if "Invariant" in output and "violated" in output:
        print("VIOLATED")
    elif "Error" in output and "Semantic" in output:
        print("ERROR_PARSE")
    elif "Error" in output:
        print("ERROR")
    elif "Finished" in output or "states" in output:
        print("PASS")
    else:
        print("UNKNOWN")
except subprocess.TimeoutExpired:
    print("TIMEOUT")
finally:
    # Cleanup
    for f in [check_tla, check_cfg]:
        with contextlib.suppress(BaseException):
            os.remove(f)
__SPECULAR_FILE_END__
cat > 'scripts/exp/ablation/eval/collect.sh' <<'__SPECULAR_FILE_END__'
#!/usr/bin/env bash
#
# Collect and compare results across ablation experiment runs.
#
# Scans a run directory, extracts metrics from each config×target,
# and outputs a comparison table.
#
# Usage:
#   bash scripts/exp/ablation/eval/collect.sh <run_id>
#   bash scripts/exp/ablation/eval/collect.sh <run_id> --format csv
#   bash scripts/exp/ablation/eval/collect.sh <run_id> --format json
#
# Options:
#   --format FMT    Output format: table (default), csv, json
#   --eval          Run SANY + TLC checks (not just file existence)
#   --help          Show this help

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ABLATION_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
SPECULAR_ROOT="$(cd "$ABLATION_DIR/../../.." && pwd)"
RESULTS_DIR="$ABLATION_DIR/results"

TLA2TOOLS="$SPECULAR_ROOT/lib/tla2tools.jar"
COMMUNITY="$SPECULAR_ROOT/lib/CommunityModules-deps.jar"

FORMAT="table"
DO_EVAL=false
RUN_ID=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --format)  FORMAT="$2"; shift 2 ;;
    --format=*) FORMAT="${1#*=}"; shift ;;
    --eval)    DO_EVAL=true; shift ;;
    -h|--help) sed -n '2,/^$/{ s/^# //; s/^#//; p }' "$0"; exit 0 ;;
    -*)        echo "Unknown option: $1" >&2; exit 1 ;;
    *)         RUN_ID="$1"; shift ;;
  esac
done

[[ -n "$RUN_ID" ]] || { echo "Usage: $0 <run_id> [--format table|csv|json] [--eval]" >&2; exit 1; }

RUN_DIR="$RESULTS_DIR/$RUN_ID"
[[ -d "$RUN_DIR" ]] || { echo "Run directory not found: $RUN_DIR" >&2; exit 1; }

# ── Metric extraction ──

check_file_exists() { [[ -f "$1" ]] && echo "yes" || echo "no"; }

count_lines() { [[ -f "$1" ]] && wc -l < "$1" || echo "0"; }

check_sany() {
  local spec_dir="$1"
  local target="MC.tla"
  [[ -f "$spec_dir/$target" ]] || target="base.tla"
  [[ -f "$spec_dir/$target" ]] || { echo "skip"; return; }

  if (cd "$spec_dir" && java -cp "$TLA2TOOLS:$COMMUNITY" tla2sany.SANY "$target" > /dev/null 2>&1); then
    echo "pass"
  else
    echo "fail"
  fi
}

check_tlc() {
  local spec_dir="$1"
  local spec="MC.tla"
  local cfg="MC.cfg"
  [[ -f "$spec_dir/$spec" && -f "$spec_dir/$cfg" ]] || { echo "skip"; return; }

  local output
  output=$(cd "$spec_dir" && timeout 60 java -cp "$TLA2TOOLS:$COMMUNITY" \
    tlc2.TLC "$spec" -config "$cfg" -workers auto -deadlock \
    -simulate num=100 2>&1) || true

  if echo "$output" | grep -q "Error:"; then
    echo "error"
  elif echo "$output" | grep -q "Finished"; then
    echo "pass"
  else
    echo "timeout"
  fi
}

count_bugs() {
  local report="$1/spec/bug-report.md"
  [[ -f "$report" ]] || { echo "0"; return; }
  # Count lines starting with "- Bug" or "## Bug" or containing "confirmed"
  grep -ciE '(confirmed|bug\s+(#|DA-|found))' "$report" 2>/dev/null || echo "0"
}

# ── Collect all results ──

declare -a ROWS=()

for config_dir in "$RUN_DIR"/*/; do
  [[ -d "$config_dir" ]] || continue
  config_name="$(basename "$config_dir")"
  [[ "$config_name" == .* ]] && continue

  for target_dir in "$config_dir"/*/; do
    [[ -d "$target_dir" ]] || continue
    target_name="$(basename "$target_dir")"

    # Read metadata
    local_group="" local_elapsed="" local_exit=""
    if [[ -f "$target_dir/meta.json" ]]; then
      local_group=$(python3 -c "import json; d=json.load(open('$target_dir/meta.json')); print(d.get('group',''))" 2>/dev/null || echo "")
      local_elapsed=$(python3 -c "import json; d=json.load(open('$target_dir/meta.json')); print(d.get('elapsed_seconds',''))" 2>/dev/null || echo "")
      local_exit=$(python3 -c "import json; d=json.load(open('$target_dir/meta.json')); print(d.get('exit_code',''))" 2>/dev/null || echo "")
    fi

    # File existence checks
    has_brief=$(check_file_exists "$target_dir/modeling-brief.md")
    has_base=$(check_file_exists "$target_dir/spec/base.tla")
    has_mc=$(check_file_exists "$target_dir/spec/MC.tla")
    has_trace=$(check_file_exists "$target_dir/spec/Trace.tla")
    has_report=$(check_file_exists "$target_dir/spec/bug-report.md")
    base_lines=$(count_lines "$target_dir/spec/base.tla")
    bug_count=$(count_bugs "$target_dir")

    # Optional evaluation
    sany_result="n/a"
    tlc_result="n/a"
    if $DO_EVAL; then
      sany_result=$(check_sany "$target_dir/spec")
      if [[ "$sany_result" == "pass" ]]; then
        tlc_result=$(check_tlc "$target_dir/spec")
      fi
    fi

    ROWS+=("${config_name}|${target_name}|${local_group}|${has_brief}|${has_base}|${has_mc}|${has_trace}|${base_lines}|${sany_result}|${tlc_result}|${bug_count}|${has_report}|${local_elapsed}|${local_exit}")
  done
done

# ── Output ──

HEADER="config|target|group|brief|base.tla|MC.tla|Trace.tla|base_loc|sany|tlc|bugs|report|elapsed_s|exit"

case "$FORMAT" in
  csv)
    echo "$HEADER"
    for row in "${ROWS[@]}"; do echo "$row"; done
    ;;

  json)
    python3 -c "
import sys, json
header = '$HEADER'.split('|')
rows = []
for line in sys.stdin:
    line = line.strip()
    if not line: continue
    vals = line.split('|')
    rows.append(dict(zip(header, vals)))
json.dump({'run_id': '$RUN_ID', 'results': rows}, sys.stdout, indent=2)
print()
" <<< "$(printf '%s\n' "${ROWS[@]}")"
    ;;

  table|*)
    # Print aligned table
    {
      echo "$HEADER"
      for row in "${ROWS[@]}"; do echo "$row"; done
    } | column -t -s'|'
    ;;
esac
__SPECULAR_FILE_END__
cat > 'scripts/exp/ablation/eval/concretize.py' <<'__SPECULAR_FILE_END__'
#!/usr/bin/env python3
"""Concretize invariant templates to a specific TLA+ spec using claude CLI."""

import json
import re
import subprocess
import sys

spec_path = sys.argv[1]
template_path = sys.argv[2]
output_path = sys.argv[3]

spec_content = open(spec_path).read()
templates_content = open(template_path).read()

prompt = f"""You are a TLA+ expert. Translate the invariant templates below to match the given TLA+ specification.

## Target Specification
{spec_content}

## Invariant Templates (from YAML)
{templates_content}

## Output Format
Output a JSON object where each key is the invariant name and each value is the TLA+ definition string.
Example: {{"LogInv": "LogInv == \\\\A i, j \\\\in Server : ...", "ElectionSafety": "ElectionSafety == ..."}}

Rules:
- Safety invariants: state predicates only (no primed vars, no temporal operators)
- Liveness invariants: use temporal operators ([], <>, ~>)
- Map template variable names to the spec's actual variable names
- If the spec lacks variables for an invariant, set value to "TRUE"
- Output ALL invariants from the templates"""

result = subprocess.run(
    ["claude", "--print", "--dangerously-skip-permissions", "--output-format", "json"],
    input=prompt,
    capture_output=True,
    text=True,
    timeout=600,
)

try:
    d = json.loads(result.stdout)
    text = d.get("result", "")
except BaseException:
    text = result.stdout

# Try to parse as JSON directly
invariants = {}
try:
    # Find JSON block in the text
    json_match = re.search(r"\{[^{}]*(?:\{[^{}]*\}[^{}]*)*\}", text, re.DOTALL)
    if json_match:
        invariants = json.loads(json_match.group())
except BaseException:
    pass

# Fallback: extract from code blocks
if not invariants:
    for match in re.finditer(r"```(?:tla\+?)?\n(.*?)```", text, re.DOTALL):
        content = match.group(1).strip()
        m = re.match(r"(\w+)\s*==", content)
        if m:
            invariants[m.group(1)] = content

    # Also try line-by-line
    for match in re.finditer(r"^(\w+)\s*==\s*\n((?:[ \t].*\n)*)", text, re.MULTILINE):
        name = match.group(1)
        body = match.group(0).strip()
        if name not in invariants:
            invariants[name] = body

json.dump(invariants, open(output_path, "w"), indent=2)
print(f"Concretized {len(invariants)} invariants")
__SPECULAR_FILE_END__
cat > 'scripts/exp/ablation/eval/run_invariants.sh' <<'__SPECULAR_FILE_END__'
#!/usr/bin/env bash
#
# Evaluate invariant correctness for ablation experiment specs.
# Step 1: Concretize invariant templates to spec variable names (via claude CLI)
# Step 2: Run TLC to check each invariant
#
# Usage:
#   bash scripts/exp/ablation/eval/run_invariants.sh              # all 18 specs
#   bash scripts/exp/ablation/eval/run_invariants.sh agent-basic libgomp  # one spec

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SPECULAR_ROOT="$(cd "$SCRIPT_DIR/../../../.." && pwd)"
RESULTS="$SCRIPT_DIR/../results"
TEMPLATES="$SPECULAR_ROOT/tools/SysMoBench/data/invariant_templates"
TLA2TOOLS="$SPECULAR_ROOT/lib/tla2tools.jar"
COMMUNITY="$SPECULAR_ROOT/lib/CommunityModules-deps.jar"

declare -A TEMPLATE_MAP=([etcd-raft]=etcd [autobahn]=autobahn [libgomp]=libgomp)
declare -A RUN_MAP=(
  [full]=20260321_full
  [no-code-analysis]=20260322_134701
  [no-trace-validation]=20260322_134701
  [no-scenarios]=20260322_134701
  [agent-tla-tools]=20260320_124147
  [agent-basic]=20260320_124147
)

evaluate_spec() {
  local cfg="$1" tgt="$2"
  local rid="${RUN_MAP[$cfg]}"
  local spec_dir="$RESULTS/$rid/$cfg/$tgt/spec"
  local template_dir="${TEMPLATE_MAP[$tgt]}"
  local template_file="$TEMPLATES/$template_dir/invariants.yaml"
  local inv_output="$spec_dir/_invariants.json"

  [[ -f "$spec_dir/base.tla" ]] || { echo "$cfg/$tgt: NO SPEC"; return; }
  [[ -f "$template_file" ]] || { echo "$cfg/$tgt: NO TEMPLATE"; return; }
  [[ -f "$spec_dir/MC.tla" ]] || { echo "$cfg/$tgt: NO MC"; return; }

  echo "$cfg/$tgt:"

  # Step 1: Concretize (cache result)
  if [[ ! -f "$inv_output" ]]; then
    echo "  Concretizing..."
    python3 "$SCRIPT_DIR/concretize.py" "$spec_dir/base.tla" "$template_file" "$inv_output"
  else
    local count
    count=$(python3 -c "import json; print(len(json.load(open('$inv_output'))))" 2>/dev/null || echo 0)
    echo "  Cached: $count invariants"
  fi

  [[ -f "$inv_output" ]] || { echo "  Concretization failed"; return; }

  # Step 2: Check each invariant
  local total=0 passed=0 violated=0 errors=0 skipped=0

  for inv_name in $(python3 -c "import json; [print(k) for k in json.load(open('$inv_output'))]" 2>/dev/null); do
    total=$((total + 1))
    local result
    result=$(python3 "$SCRIPT_DIR/check_invariant.py" "$spec_dir" "$inv_output" "$inv_name" "$TLA2TOOLS" "$COMMUNITY" 2>/dev/null || echo "ERROR")

    case "$result" in
      PASS) passed=$((passed + 1)) ;;
      VIOLATED) violated=$((violated + 1)); echo "  VIOLATED: $inv_name" ;;
      SKIP) skipped=$((skipped + 1)) ;;
      *) errors=$((errors + 1)); echo "  $result: $inv_name" ;;
    esac
  done

  local checked=$((total - skipped))
  local pct=0
  (( checked > 0 )) && pct=$((passed * 100 / checked))
  echo "  RESULT: $passed/$checked passed (${pct}%), $violated violated, $errors errors, $skipped skipped"
  echo ""
}

# Main
CONFIGS=(full no-code-analysis no-trace-validation no-scenarios agent-tla-tools agent-basic)
TARGETS=(etcd-raft autobahn libgomp)

if [[ $# -ge 2 ]]; then
  evaluate_spec "$1" "$2"
else
  for cfg in "${CONFIGS[@]}"; do
    for tgt in "${TARGETS[@]}"; do
      evaluate_spec "$cfg" "$tgt"
    done
  done
fi
__SPECULAR_FILE_END__
cat > 'scripts/exp/ablation/lib/common.sh' <<'__SPECULAR_FILE_END__'
#!/usr/bin/env bash
#
# Shared utilities for ablation experiments.
#
# Sourced by run.sh and eval scripts. Do not execute directly.

ABLATION_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SPECULAR_ROOT="$(cd "$ABLATION_DIR/../../.." && pwd)"
CASE_STUDIES_DIR="$SPECULAR_ROOT/case-studies"
ADAPTER_DIR="$SPECULAR_ROOT/scripts/launch/adapters"
# Results root. Override via RESULTS_BASE_DIR env to retarget a whole experiment
# (e.g. the §6.5 model-sensitivity runs land under experiments/model-sensitivity/runs).
RESULTS_BASE_DIR="${RESULTS_BASE_DIR:-$ABLATION_DIR/results}"

# ── Logging ──

log()  { echo "[$(date '+%H:%M:%S')] $*"; }
warn() { echo "[$(date '+%H:%M:%S')] WARN: $*" >&2; }
die()  { echo "[$(date '+%H:%M:%S')] ERROR: $*" >&2; exit 1; }

# ── Target parsing ──
#
# Target format: "name|github|lang|reference[|artifact_path]"
# Example: "etcd-raft|etcd-io/raft|Go|Raft (Ongaro 2014)"
# Optional 5th field = explicit artifact repo path. When set, the agent reads
# that path instead of case-studies/<name>/artifact/<repo>. Use it to point at a
# CLEAN, independent source copy so baseline runs never touch Specula's canonical
# case-study repos (which carry instrumentation + bug-named repro tests).

parse_target() {
  local target="$1"
  IFS='|' read -r TARGET_NAME TARGET_GITHUB TARGET_LANG TARGET_REFERENCE TARGET_ARTIFACT <<< "$target"
  TARGET_NAME="$(echo "$TARGET_NAME" | xargs)"
  TARGET_ARTIFACT="$(echo "${TARGET_ARTIFACT:-}" | xargs)"
  export TARGET_NAME TARGET_GITHUB TARGET_LANG TARGET_REFERENCE TARGET_ARTIFACT
}

# ── Artifact lookup ──

find_artifact_repo() {
  local name="$1"
  local artifact_dir="${CASE_STUDIES_DIR}/${name}/artifact"
  [[ -d "$artifact_dir" ]] || return
  for d in "$artifact_dir"/*/; do
    if [[ -d "${d}.git" || -f "${d}.git" ]]; then
      echo "$d"
      return
    fi
  done
}

# ── Workspace setup ──
#
# Creates an isolated workspace for one experiment run:
#   <results_dir>/<run_id>/<config_id>/<target_name>/
#     ├── .git/                (standalone git repo for Claude Code isolation)
#     ├── .claude/
#     │   ├── skills/          (symlinks to allowed skills only)
#     │   └── settings.json    (MCP tools config, if enabled)
#     ├── artifact/<repo> -> symlink
#     ├── spec/
#     ├── prompt.md
#     ├── agent.log
#     └── meta.json

create_workspace() {
  local run_id="$1" config_id="$2" target_name="$3"
  local ws="${RESULTS_BASE_DIR}/${run_id}/${config_id}/${target_name}"
  mkdir -p "$ws/spec" "$ws/artifact"
  echo "$ws"
}

# Initialize workspace as isolated Claude Code project.
# Must be called AFTER load_config sets SPECULAR_SKILLS, TLAPLUS_SKILLS, MCP_TOOLS.
init_workspace_isolation() {
  local workspace="$1"

  # ── git init so Claude Code treats workspace as project root ──
  git init -q "$workspace" 2>/dev/null || true

  # ── .claude/skills/ — symlink only the allowed skills ──
  local skills_dir="$workspace/.claude/skills"
  mkdir -p "$skills_dir"

  local specular_skills_src="$SPECULAR_ROOT/.claude/skills"
  local tlaplus_skills_src="$SPECULAR_ROOT/tools/tlaplus-ai-tools/skills"

  # Specula skills
  if [[ ${#SPECULAR_SKILLS[@]} -gt 0 ]]; then
    if [[ "${SPECULAR_SKILLS[0]}" == "ALL" ]]; then
      for d in "$specular_skills_src"/*/; do
        [[ -d "$d" ]] && ln -sfn "$d" "$skills_dir/$(basename "$d")"
      done
      # Also link workflow-overview.md if it exists
      [[ -f "$specular_skills_src/workflow-overview.md" ]] && \
        ln -sfn "$specular_skills_src/workflow-overview.md" "$skills_dir/workflow-overview.md"
    else
      for name in "${SPECULAR_SKILLS[@]}"; do
        [[ -d "$specular_skills_src/$name" ]] && \
          ln -sfn "$specular_skills_src/$name" "$skills_dir/$name"
      done
    fi
  fi

  # TLA+ community skills (from tlaplus-ai-tools)
  if [[ ${#TLAPLUS_SKILLS[@]} -gt 0 ]]; then
    if [[ "${TLAPLUS_SKILLS[0]}" == "ALL" ]]; then
      for d in "$tlaplus_skills_src"/*/; do
        [[ -d "$d" ]] && ln -sfn "$d" "$skills_dir/$(basename "$d")"
      done
    else
      for name in "${TLAPLUS_SKILLS[@]}"; do
        [[ -d "$tlaplus_skills_src/$name" ]] && \
          ln -sfn "$tlaplus_skills_src/$name" "$skills_dir/$name"
      done
    fi
  fi

  local skill_count
  skill_count=$(find "$skills_dir" -mindepth 1 -maxdepth 1 | wc -l)
  log "Skills: $skill_count installed in workspace"

  # ── .claude/settings.json — MCP tools config ──
  if $MCP_TOOLS; then
    # Copy MCP server definitions from project settings, plus auto-approve
    python3 -c "
import json, os

# Read project settings to extract MCP config
proj_settings = '$SPECULAR_ROOT/.claude/settings.local.json'
mcp_config = {}
if os.path.exists(proj_settings):
    with open(proj_settings) as f:
        d = json.load(f)
    if d.get('enableAllProjectMcpServers'):
        mcp_config['enableAllProjectMcpServers'] = True
    if d.get('enabledMcpjsonServers'):
        mcp_config['enabledMcpjsonServers'] = d['enabledMcpjsonServers']

# Also copy mcpServers if defined
mcp_json = os.path.join('$SPECULAR_ROOT', '.mcp.json')
if os.path.exists(mcp_json):
    dst = os.path.join('$workspace', '.mcp.json')
    if not os.path.exists(dst):
        os.symlink(mcp_json, dst)

# Auto-approve all tool calls for unattended runs
mcp_config['permissions'] = {
    'allow': [
        'Bash(*)',
        'Read(*)',
        'Edit(*)',
        'Write(*)',
        'Glob(*)',
        'Grep(*)',
        'mcp__tla-trace-debugger__*',
        'mcp__tlc-output-reader__*',
        'mcp__tla-spec-analyzer__*',
        'Skill(*)',
        'WebFetch(*)',
        'WebSearch(*)'
    ],
    'deny': []
}

settings_path = os.path.join('$workspace', '.claude', 'settings.local.json')
with open(settings_path, 'w') as f:
    json.dump(mcp_config, f, indent=2)
" 2>/dev/null
    log "MCP tools: enabled"
  else
    # No MCP tools — just auto-approve basic tools
    cat > "$workspace/.claude/settings.local.json" <<'SETTINGS'
{
  "permissions": {
    "allow": ["Bash(*)", "Read(*)", "Edit(*)", "Write(*)", "Glob(*)", "Grep(*)"],
    "deny": []
  }
}
SETTINGS
    log "MCP tools: disabled"
  fi
}

link_artifact() {
  local workspace="$1" source_repo="$2"
  local repo_name
  repo_name="$(basename "$source_repo")"
  # Remove trailing slash
  source_repo="${source_repo%/}"
  ln -sfn "$source_repo" "$workspace/artifact/$repo_name"
  echo "$workspace/artifact/$repo_name"
}

# Stage the artifact as a PRIVATE COPY (not a symlink) so phases that mutate the
# source — harness instrumentation, builds — cannot contaminate a shared tree or
# another run. Used when SPECULAR_COPY_ARTIFACT=1 (the full pipeline writes to the
# source, unlike the read-only baselines). Echoes the copied repo path.
copy_artifact() {
  local workspace="$1" source_repo="$2"
  local repo_name dest
  source_repo="${source_repo%/}"
  repo_name="$(basename "$source_repo")"
  dest="$workspace/artifact/$repo_name"
  rm -rf "$dest"
  # -a preserves the tree; clean exports carry no .git so nothing to prune.
  cp -a "$source_repo" "$dest"
  echo "$dest"
}

# ── Metadata ──

write_metadata() {
  local workspace="$1"
  shift
  # Remaining args are key=value pairs
  local json="{"
  local first=true
  while [[ $# -gt 0 ]]; do
    local key="${1%%=*}" val="${1#*=}"
    $first || json+=","
    json+="\"$key\":\"$val\""
    first=false
    shift
  done
  json+="}"
  echo "$json" > "$workspace/meta.json"
}

# ── Config loading ──

load_config() {
  local config_path="$1"
  [[ -f "$config_path" ]] || die "Config not found: $config_path"

  # Load defaults first
  source "$ABLATION_DIR/configs/_defaults.sh"
  # Then load the specific config (overrides defaults)
  source "$config_path"

  # Validate required fields
  [[ -n "$ABLATION_ID" ]]    || die "Config missing ABLATION_ID"
  [[ -n "$ABLATION_GROUP" ]] || die "Config missing ABLATION_GROUP"

  if $MULTI_PHASE; then
    (( ${#PHASE_PROMPTS[@]} > 0 )) || die "Multi-phase config requires PHASE_PROMPTS"
  else
    [[ -n "$PROMPT_TEMPLATE" ]] || die "Single-phase config requires PROMPT_TEMPLATE"
  fi
}
__SPECULAR_FILE_END__
cat > 'scripts/exp/ablation/lib/prompt.sh' <<'__SPECULAR_FILE_END__'
#!/usr/bin/env bash
#
# Prompt generation utilities for ablation experiments.
#
# Reads a prompt template and substitutes variables.
# Sourced by run.sh. Do not execute directly.

# ── Prompt rendering ──
#
# Templates use ${VAR} syntax. Available variables:
#
#   TARGET_NAME, TARGET_GITHUB, TARGET_LANG, TARGET_REFERENCE
#   WORKSPACE_DIR, REPO_DIR, SPEC_DIR
#   SPECULAR_ROOT
#   SKILL_DIR_ANALYSIS, SKILL_DIR_SPECGEN, SKILL_DIR_HARNESS
#   SKILL_DIR_TRACE, SKILL_DIR_CHECKING

render_prompt() {
  local template_path="$1"
  [[ -f "$template_path" ]] || die "Prompt template not found: $template_path"

  # Export all variables needed by envsubst
  export WORKSPACE_DIR REPO_DIR SPEC_DIR SPECULAR_ROOT
  export TARGET_NAME TARGET_GITHUB TARGET_LANG TARGET_REFERENCE
  export SKILL_DIR_ANALYSIS="$SPECULAR_ROOT/.claude/skills/code_analysis"
  export SKILL_DIR_SPECGEN="$SPECULAR_ROOT/.claude/skills/spec_generation"
  export SKILL_DIR_HARNESS="$SPECULAR_ROOT/.claude/skills/harness-generation"
  export SKILL_DIR_TRACE="$SPECULAR_ROOT/.claude/skills/tla-trace-workflow"
  export SKILL_DIR_CHECKING="$SPECULAR_ROOT/.claude/skills/tla-checking-workflow"
  export TLA2TOOLS_JAR="$SPECULAR_ROOT/lib/tla2tools.jar"
  export COMMUNITY_JAR="$SPECULAR_ROOT/lib/CommunityModules-deps.jar"
  export TLAPLUS_AI_TOOLS_DIR="$SPECULAR_ROOT/tools/tlaplus-ai-tools"
  export SYSMOBENCH_DIR="$SPECULAR_ROOT/tools/SysMoBench"

  envsubst < "$template_path"
}
__SPECULAR_FILE_END__
cat > 'scripts/exp/ablation/prompts/agent-basic.md' <<'__SPECULAR_FILE_END__'
# Task: Analyze System and Write TLA+ Specification

You are an agent tasked with analyzing a system implementation and writing
a TLA+ formal specification for it.

## Target System

- **Name**: ${TARGET_NAME}
- **Language**: ${TARGET_LANG}
- **Algorithm**: ${TARGET_REFERENCE}
- **Source Code**: ${REPO_DIR}

## What to Do

1. **Analyze the source code**: Read the implementation to understand the system's
   architecture, state variables, and state transitions. Focus on the core protocol
   logic, concurrency mechanisms, and correctness-critical code paths.

2. **Write a TLA+ specification**: Model the system's core behavior as a TLA+ spec.
   Include state variables, initial state, and next-state actions for each
   significant operation.

3. **Define invariants**: Write safety and liveness properties that the system
   should satisfy.

4. **Write model checking configuration**: Create configuration files with
   appropriate constants for bounded model checking.

5. **Run model checking**: Execute TLC to verify the specification. Analyze any
   violations found.

## Output

Write all files to: `${SPEC_DIR}/`

- `base.tla` — Main specification
- `base.cfg` — Base configuration
- `MC.tla` — Model checking wrapper (bounded constants)
- `MC.cfg` — Model checking configuration

## Tools Available

You have access to standard file and shell tools:
- Read/write files
- Run bash commands (including TLC via java -cp)
- Search code with grep/glob

You do NOT have TLA+-specific analysis tools. Use TLC directly via bash:
- Syntax check: `java -cp ${TLA2TOOLS_JAR} tla2sany.SANY <spec.tla>`
- Model check: `java -cp ${TLA2TOOLS_JAR}:${COMMUNITY_JAR} tlc2.TLC <spec.tla> -config <cfg> -workers auto -deadlock`

## Bug Report

If model checking reveals invariant violations, write a brief report:
`${SPEC_DIR}/bug-report.md`
__SPECULAR_FILE_END__
cat > 'scripts/exp/ablation/prompts/agent-tla-tools.md' <<'__SPECULAR_FILE_END__'
# Task: Analyze System and Write TLA+ Specification

You are an agent tasked with analyzing a system implementation and writing
a TLA+ formal specification for it.

## Target System

- **Name**: ${TARGET_NAME}
- **Language**: ${TARGET_LANG}
- **Algorithm**: ${TARGET_REFERENCE}
- **Source Code**: ${REPO_DIR}

## What to Do

1. **Analyze the source code**: Read the implementation to understand the system's
   architecture, state variables, and state transitions. Focus on the core protocol
   logic, concurrency mechanisms, and correctness-critical code paths.

2. **Write a TLA+ specification**: Model the system's core behavior as a TLA+ spec.
   Include state variables, initial state, and next-state actions for each
   significant operation.

3. **Define invariants**: Write safety and liveness properties that the system
   should satisfy.

4. **Write model checking configuration**: Create configuration files with
   appropriate constants for bounded model checking.

5. **Validate with traces** (if feasible): If you can instrument the code to
   produce execution traces, use trace validation to check spec conformance.

6. **Run model checking**: Execute TLC to verify the specification. Analyze any
   violations found.

## Output

Write all files to: `${SPEC_DIR}/`

- `base.tla` — Main specification
- `base.cfg` — Base configuration
- `MC.tla` — Model checking wrapper (bounded constants)
- `MC.cfg` — Model checking configuration

## Tools and Skills Available

You have access to standard file/shell tools plus the **TLA+ AI Tools** plugin:

### TLA+ MCP Tools

- **validate_spec_syntax** — Check TLA+ syntax via SANY
- **run_trace_validation** — Validate a trace against a spec
- **run_trace_validation_parallel** — Validate multiple traces
- **run_trace_debugging** — Debug trace validation failures
- **get_tlc_summary** — Get summary of a TLC run
- **get_tlc_state** — Inspect specific states in a TLC counterexample
- **compare_tlc_states** — Compare two TLC states

### TLA+ Community Skills (read these for guidance)

- Getting started: `${TLAPLUS_AI_TOOLS_DIR}/skills/tla-getting-started/SKILL.md`
- Model checking: `${TLAPLUS_AI_TOOLS_DIR}/skills/tla-model-checking/SKILL.md`
- Spec review: `${TLAPLUS_AI_TOOLS_DIR}/skills/tla-spec-review/SKILL.md`
- Debug violations: `${TLAPLUS_AI_TOOLS_DIR}/skills/tla-debug-violations/SKILL.md`

### TLC via bash

- `java -cp ${TLA2TOOLS_JAR}:${COMMUNITY_JAR} tlc2.TLC <spec.tla> -config <cfg> -workers auto -deadlock`

## Bug Report

If model checking reveals invariant violations, write a brief report:
`${SPEC_DIR}/bug-report.md`
__SPECULAR_FILE_END__
cat > 'scripts/exp/ablation/prompts/bare-llm.md' <<'__SPECULAR_FILE_END__'
# Task: Write a TLA+ Specification

Write a TLA+ specification that models the following system:

- **System**: ${TARGET_NAME}
- **Language**: ${TARGET_LANG}
- **Algorithm**: ${TARGET_REFERENCE}
- **Source Code**: ${REPO_DIR}

## Requirements

1. Read the system's source code to understand its behavior.
2. Write a TLA+ specification (`base.tla`) that models the system's core state transitions.
3. Write a TLC configuration file (`base.cfg`) that defines constants and invariants.
4. Write a model checking wrapper (`MC.tla` + `MC.cfg`) with appropriate constants
   for bounded model checking.

## Output

Write files to: `${SPEC_DIR}/`

- `base.tla` — Main specification
- `base.cfg` — Base configuration
- `MC.tla` — Model checking wrapper
- `MC.cfg` — Model checking configuration

## Validation

After writing the spec:

1. Check syntax by running SANY:
   `java -cp ${TLA2TOOLS_JAR} tla2sany.SANY ${SPEC_DIR}/MC.tla`

2. If syntax errors occur, fix them and re-check (up to 3 attempts).

3. If syntax passes, run TLC briefly to check for runtime errors:
   `java -cp ${TLA2TOOLS_JAR}:${COMMUNITY_JAR} tlc2.TLC ${SPEC_DIR}/MC.tla -config ${SPEC_DIR}/MC.cfg -workers auto -deadlock`

4. If runtime errors occur, fix them and re-run (up to 3 attempts).
__SPECULAR_FILE_END__
cat > 'scripts/exp/ablation/prompts/full-p1.md' <<'__SPECULAR_FILE_END__'
# Phase 1: Code Analysis

You are performing code analysis for formal verification of a system implementation.

## Target System

- **Name**: ${TARGET_NAME}
- **GitHub**: ${TARGET_GITHUB}
- **Language**: ${TARGET_LANG}
- **Reference Algorithm**: ${TARGET_REFERENCE}
- **Source Code**: ${REPO_DIR}

## Instructions

Follow the **code-analysis** skill methodology. Read the skill guide at:
  ${SKILL_DIR_ANALYSIS}/guide.md

Then read the reference files as needed:
  ${SKILL_DIR_ANALYSIS}/references/bug-archaeology.md
  ${SKILL_DIR_ANALYSIS}/references/deep-analysis.md
  ${SKILL_DIR_ANALYSIS}/references/modeling-brief-format.md

Example: ${SKILL_DIR_ANALYSIS}/examples/hashicorp-raft-modeling-brief.md

## Phases

Execute all 4 sub-phases in order:

1. **Reconnaissance** — Map codebase structure, core modules, concurrency model
2. **Bug Archaeology** — Mine git history and GitHub issues/PRs for historical bugs
3. **Deep Analysis** — Systematic code reading for inconsistencies and deviations
4. **Modeling Brief** — Synthesize findings into Scenarios

## Output

Write your modeling brief to: `${WORKSPACE_DIR}/modeling-brief.md`

This file will be used by the next phase (spec generation) as the primary input.
Focus on identifying **Scenarios** — groups of potential bugs that share
a common mechanism and can be targeted by the same TLA+ invariants.
__SPECULAR_FILE_END__
cat > 'scripts/exp/ablation/prompts/full-p2.5.md' <<'__SPECULAR_FILE_END__'
# Phase 2.5: Harness Generation

You are instrumenting a system's source code to collect execution traces
for TLA+ trace validation.

## Target System

- **Name**: ${TARGET_NAME}
- **Language**: ${TARGET_LANG}
- **Source Code**: ${REPO_DIR}

## Input from Previous Phases

- Instrumentation spec: ${SPEC_DIR}/instrumentation-spec.md
- Trace spec: ${SPEC_DIR}/Trace.tla
- Base spec: ${SPEC_DIR}/base.tla

Read the instrumentation spec to understand which code locations to instrument
and what trace events to emit.

## Instructions

Follow the **harness-generation** skill methodology. Read the skill guide at:
  ${SKILL_DIR_HARNESS}/guide.md

## Tasks

1. **Instrument the source code** — Add NDJSON trace event emissions at the
   code locations specified in instrumentation-spec.md. Patch the real source
   code, do NOT write a standalone simulation.
2. **Write test scenarios** — Create tests that exercise the protocol code paths
   relevant to each Scenario.
3. **Collect traces** — Run the instrumented tests and save NDJSON traces to:
   ${WORKSPACE_DIR}/traces/

## Output

- `${WORKSPACE_DIR}/harness/` — Instrumented code, patches, test scenarios
- `${WORKSPACE_DIR}/traces/*.ndjson` — Collected execution traces

Ensure traces contain enough events (aim for 20+ events per trace) to
meaningfully exercise the spec's state transitions.
__SPECULAR_FILE_END__
cat > 'scripts/exp/ablation/prompts/full-p2.md' <<'__SPECULAR_FILE_END__'
# Phase 2: TLA+ Spec Generation

You are generating TLA+ specifications based on a completed code analysis.

## Target System

- **Name**: ${TARGET_NAME}
- **Language**: ${TARGET_LANG}
- **Reference Algorithm**: ${TARGET_REFERENCE}
- **Source Code**: ${REPO_DIR}

## Input from Phase 1

Read the modeling brief produced by the previous phase:
  ${WORKSPACE_DIR}/modeling-brief.md

This brief contains Scenarios, system architecture, and modeling scope.

## Instructions

Follow the **spec-generation** skill methodology. Read the skill guide at:
  ${SKILL_DIR_SPECGEN}/guide.md

Then read the reference files:
  ${SKILL_DIR_SPECGEN}/references/base-spec-methodology.md
  ${SKILL_DIR_SPECGEN}/references/mc-spec-pattern.md
  ${SKILL_DIR_SPECGEN}/references/trace-spec-pattern.md
  ${SKILL_DIR_SPECGEN}/references/instrumentation-spec-format.md

## Output

Write all files to: ${SPEC_DIR}/

1. `base.tla` + `base.cfg` — Core spec with Scenario-driven extensions
2. `MC.tla` + `MC.cfg` — Model checking wrapper with counter-bounded fault injection
3. `Trace.tla` + `Trace.cfg` — Trace validation wrapper
4. `instrumentation-spec.md` — Action-to-code mapping for harness generation

Also generate scenario-specific hunting configs: `MC_hunt_*.cfg`
__SPECULAR_FILE_END__
cat > 'scripts/exp/ablation/prompts/full-p3a.md' <<'__SPECULAR_FILE_END__'
# Phase 3A: Trace Validation

You are validating a TLA+ specification against execution traces collected
from the real system implementation.

## Target System

- **Name**: ${TARGET_NAME}

## Input from Previous Phases

- Spec files: ${SPEC_DIR}/ (base.tla, Trace.tla, Trace.cfg)
- Traces: ${WORKSPACE_DIR}/traces/*.ndjson
- Source code: ${REPO_DIR}

## Instructions

Follow the **tla-trace-workflow** skill methodology. Read the skill guide at:
  ${SKILL_DIR_TRACE}/guide.md

Then read the reference files:
  ${SKILL_DIR_TRACE}/references/validation.md
  ${SKILL_DIR_TRACE}/references/debugging.md
  ${SKILL_DIR_TRACE}/references/fix.md

## Tasks

1. **Validate each trace** — Run `run_trace_validation` on EVERY collected trace
   in ${WORKSPACE_DIR}/traces/. Do not skip any trace.
2. **Debug mismatches** — When validation fails, use `run_trace_debugging` to
   identify the root cause (spec bug, trace format issue, or missing action).
3. **Fix the spec** — Edit base.tla and/or Trace.tla to fix mismatches.
   Never weaken validation by removing checks — fix the underlying issue.
4. **Re-validate** — After each fix, re-run validation on ALL traces to ensure
   no regressions. Use `run_trace_validation_parallel` for efficiency.
5. **Iterate** — Repeat steps 2-4 until all traces pass validation.

## Completion Criteria

This phase is complete ONLY when ALL traces in ${WORKSPACE_DIR}/traces/
pass validation without errors. Do not proceed until this is achieved.

## Output

- Updated spec files (base.tla, Trace.tla) with fixes applied
- All traces validated successfully
__SPECULAR_FILE_END__
cat > 'scripts/exp/ablation/prompts/full-p3b.md' <<'__SPECULAR_FILE_END__'
# Phase 3B: Model Checking

You are running TLC model checking to find bugs in a system implementation
via its TLA+ specification.

## Target System

- **Name**: ${TARGET_NAME}

## Input from Previous Phases

- Spec files: ${SPEC_DIR}/ (base.tla, MC.tla, MC.cfg, MC_hunt_*.cfg)
- Source code: ${REPO_DIR}

## Instructions

Follow the **tla-checking-workflow** skill methodology. Read the skill guide at:
  ${SKILL_DIR_CHECKING}/guide.md

## Tasks

1. **Run base model checking** — Run TLC with MC.cfg first. Check all invariants.
2. **Run hunting configs** — Run each MC_hunt_*.cfg to search for scenario-specific
   violations with targeted fault injection.
3. **Analyze violations** — For each invariant violation found:
   - Use `get_tlc_summary` and `get_tlc_state` to understand the counterexample
   - Determine if it is: (a) a real implementation bug, (b) a spec bug, or (c) known issue
   - For spec bugs: fix the spec, re-run validation and MC
4. **Write bug report** — Document all findings.

## Output

Write the bug report to: ${SPEC_DIR}/bug-report.md

Include for each finding:
- Bug ID, severity, and category
- Root cause analysis
- Counterexample summary (states, steps)
- Affected code locations
- Whether confirmed, suspected, or false positive
__SPECULAR_FILE_END__
cat > 'scripts/exp/ablation/prompts/full-p4.md' <<'__SPECULAR_FILE_END__'
# Phase 4: Bug Confirmation

You are confirming and reproducing bugs found by model checking of a system implementation.

## Target System

- **Name**: ${TARGET_NAME}
- **Language**: ${TARGET_LANG}
- **Reference Algorithm**: ${TARGET_REFERENCE}
- **Source Code**: ${REPO_DIR}

## Input from Previous Phases

- Bug report: ${SPEC_DIR}/bug-report.md
- Spec files: ${SPEC_DIR}/ (base.tla, MC.tla)
- Source code: ${REPO_DIR}

## Instructions

Follow the **bug-confirmation** skill methodology. Read the skill guide at:
  ${SKILL_DIR_CHECKING}/../bug-confirmation/guide.md

If the bug report is empty or no bugs were found, write a brief confirmation
note and exit.

## Tasks

For each bug in the bug report:

1. **Code Audit** — Locate the relevant code, trace the call chain, check for
   existing safeguards, construct a trigger scenario.
2. **Developer Intent Investigation** — Search issues, PRs, commit messages,
   and code comments to understand if this is known/intentional.
3. **Reproduction** — Write a minimal test or program that triggers the bug
   in the real system. Run it to confirm.
4. **Classification** — Classify each bug as:
   - **Confirmed**: reproduced or clearly exploitable from code audit
   - **Likely**: code audit confirms path is reachable, reproduction not feasible
   - **False Positive**: unreachable path, existing safeguards, or spec error

## Output

Update: ${SPEC_DIR}/bug-report.md

Add a confirmation section for each bug with:
- Code audit findings
- Developer intent evidence
- Reproduction result (if attempted)
- Final classification and confidence
__SPECULAR_FILE_END__
cat > 'scripts/exp/ablation/prompts/full.md' <<'__SPECULAR_FILE_END__'
# Specula: Full Pipeline

You are performing formal verification of a system implementation using TLA+.

## Target System

- **Name**: ${TARGET_NAME}
- **GitHub**: ${TARGET_GITHUB}
- **Language**: ${TARGET_LANG}
- **Reference Algorithm**: ${TARGET_REFERENCE}
- **Source Code**: ${REPO_DIR}

## Working Directory

Write all outputs to: ${WORKSPACE_DIR}

- Specs: `${SPEC_DIR}/`
- Modeling brief: `${WORKSPACE_DIR}/modeling-brief.md`

## Phase 1: Code Analysis

Follow the code-analysis methodology. Read the guide and references:

- ${SKILL_DIR_ANALYSIS}/guide.md
- ${SKILL_DIR_ANALYSIS}/references/bug-archaeology.md
- ${SKILL_DIR_ANALYSIS}/references/deep-analysis.md
- ${SKILL_DIR_ANALYSIS}/references/modeling-brief-format.md

Example: ${SKILL_DIR_ANALYSIS}/examples/hashicorp-raft-modeling-brief.md

Execute all 4 sub-phases:

1. **Reconnaissance** — Map codebase structure, core modules, concurrency model
2. **Bug Archaeology** — Mine git history and GitHub issues for historical bugs
3. **Deep Analysis** — Systematic code reading for inconsistencies
4. **Modeling Brief** — Synthesize findings into Scenarios

Output: `${WORKSPACE_DIR}/modeling-brief.md`

## Phase 2: Spec Generation

Read the spec-generation guide and references:

- ${SKILL_DIR_SPECGEN}/guide.md
- ${SKILL_DIR_SPECGEN}/references/base-spec-methodology.md
- ${SKILL_DIR_SPECGEN}/references/mc-spec-pattern.md
- ${SKILL_DIR_SPECGEN}/references/trace-spec-pattern.md
- ${SKILL_DIR_SPECGEN}/references/instrumentation-spec-format.md

Generate:

1. `${SPEC_DIR}/base.tla` + `base.cfg` — Core spec with Scenario-driven extensions
2. `${SPEC_DIR}/MC.tla` + `MC.cfg` — Model checking wrapper with counter-bounded fault injection
3. `${SPEC_DIR}/Trace.tla` + `Trace.cfg` — Trace validation wrapper
4. `${SPEC_DIR}/instrumentation-spec.md` — Action-to-code mapping

## Phase 2.5: Harness Generation

Read the harness-generation guide:

- ${SKILL_DIR_HARNESS}/guide.md

Instrument the source code to emit NDJSON trace events. Write:

1. `${WORKSPACE_DIR}/harness/` — Instrumented code + test scenarios
2. Run tests to collect traces at `${WORKSPACE_DIR}/traces/`

## Phase 3A: Trace Validation

Read the trace validation guide:

- ${SKILL_DIR_TRACE}/guide.md
- ${SKILL_DIR_TRACE}/references/validation.md
- ${SKILL_DIR_TRACE}/references/debugging.md
- ${SKILL_DIR_TRACE}/references/fix.md

Validate the spec against collected traces. Fix mismatches iteratively.

## Phase 3B: Model Checking

Read the model checking guide:

- ${SKILL_DIR_CHECKING}/guide.md

Run TLC with MC spec. Analyze invariant violations. Determine if each violation is:
- A real implementation bug
- A spec bug (fix and re-validate)
- A known issue

Output: `${SPEC_DIR}/bug-report.md`
__SPECULAR_FILE_END__
cat > 'scripts/exp/ablation/prompts/modeling-requirements.md' <<'__SPECULAR_FILE_END__'
# Modeling Requirements

These are the mandatory core actions that must be modeled for each system.
This ensures fair comparison across different agent configurations.

## etcd-raft

**Mandatory core actions:**
- Leader election (Timeout, RequestVote, BecomeLeader)
- Log replication (AppendEntries, commit advancement)
- Heartbeat protocol (SendHeartbeat, HandleHeartbeat)
- ReadIndex / linearizable reads
- Crash and recovery

**Actions that may be excluded:**
- Snapshot / log compaction
- Membership changes (joint consensus)

## autobahn

**Mandatory core actions:**
- 3-phase consensus: Prepare, Confirm, Commit
- Fast path (3f+1 unanimous PrepareQC skips Confirm)
- View change via Timeout Certificate (TC)
- Byzantine fault actions (at least: Byzantine Prepare, Byzantine Commit)
- Message loss

**Actions that may be excluded:**
- Parallel slot management (K concurrent slots)
- Garbage collection

## libgomp

**Mandatory core actions:**
- Barrier phases: arrive (secondary + primary), release, exit
- Task scheduling: CreateTask, ExecuteTask
- Task lock acquire/release (HandleTasks_AcquireLock, HandleTasks_ReleaseLock)
- Cancellation (BAR_CANCELLED flag)
- BAR_TASK_PENDING and BAR_WAITING_FOR_TASK flags
- EnsureLast (primary check)

**Actions that may be excluded:**
- Memory ordering details (acquire/release semantics)
- Multiple barrier types (centralized vs flat)
__SPECULAR_FILE_END__
cat > 'scripts/exp/ablation/prompts/no-code-analysis-p2.md' <<'__SPECULAR_FILE_END__'
# Phase 2: TLA+ Spec Generation (No Code Analysis)

You are generating TLA+ specifications for a system. No code analysis
or modeling brief has been performed — use the generic system description below.

## Target System

- **Name**: ${TARGET_NAME}
- **Language**: ${TARGET_LANG}
- **Reference Algorithm**: ${TARGET_REFERENCE}
- **Source Code**: ${REPO_DIR}

## System Description (generic, no prior analysis)

This system implements ${TARGET_REFERENCE} in ${TARGET_LANG}.
Read the source code directly to understand the system's behavior.
You do NOT have a modeling brief — decide what to model based on your
reading of the code and your understanding of the ${TARGET_REFERENCE} algorithm.

## Instructions

Follow the **spec-generation** skill methodology. Read the skill guide at:
  ${SKILL_DIR_SPECGEN}/guide.md

Then read the reference files:
  ${SKILL_DIR_SPECGEN}/references/base-spec-methodology.md
  ${SKILL_DIR_SPECGEN}/references/mc-spec-pattern.md
  ${SKILL_DIR_SPECGEN}/references/trace-spec-pattern.md
  ${SKILL_DIR_SPECGEN}/references/instrumentation-spec-format.md

## Output

Write all files to: ${SPEC_DIR}/

1. `base.tla` + `base.cfg` — Core spec
2. `MC.tla` + `MC.cfg` — Model checking wrapper
3. `Trace.tla` + `Trace.cfg` — Trace validation wrapper
4. `instrumentation-spec.md` — Action-to-code mapping
__SPECULAR_FILE_END__
cat > 'scripts/exp/ablation/prompts/no-code-analysis.md' <<'__SPECULAR_FILE_END__'
# Specula: No Code Analysis (Ablation)

You are performing formal verification of a system implementation using TLA+.

**NOTE**: Skip code analysis entirely. Use only the generic system description below.

## Target System

- **Name**: ${TARGET_NAME}
- **GitHub**: ${TARGET_GITHUB}
- **Language**: ${TARGET_LANG}
- **Reference Algorithm**: ${TARGET_REFERENCE}
- **Source Code**: ${REPO_DIR}

## Working Directory

Write all outputs to: ${WORKSPACE_DIR}

- Specs: `${SPEC_DIR}/`

## Phase 1: SKIPPED

Do NOT perform code analysis. Do NOT produce a modeling brief.
Instead, use this minimal system description to guide spec generation:

> This system implements ${TARGET_REFERENCE} in ${TARGET_LANG}.
> Repository: ${REPO_DIR}
> Read the source code as needed during spec generation.

## Phase 2: Spec Generation

Read the spec-generation guide and references:

- ${SKILL_DIR_SPECGEN}/guide.md
- ${SKILL_DIR_SPECGEN}/references/base-spec-methodology.md
- ${SKILL_DIR_SPECGEN}/references/mc-spec-pattern.md
- ${SKILL_DIR_SPECGEN}/references/trace-spec-pattern.md
- ${SKILL_DIR_SPECGEN}/references/instrumentation-spec-format.md

Generate:

1. `${SPEC_DIR}/base.tla` + `base.cfg` — Core spec
2. `${SPEC_DIR}/MC.tla` + `MC.cfg` — Model checking wrapper
3. `${SPEC_DIR}/Trace.tla` + `Trace.cfg` — Trace validation wrapper
4. `${SPEC_DIR}/instrumentation-spec.md` — Action-to-code mapping

Without a modeling brief, base your spec on your reading of the source code
and your understanding of the ${TARGET_REFERENCE} algorithm.

## Phase 2.5: Harness Generation

Read the harness-generation guide:

- ${SKILL_DIR_HARNESS}/guide.md

Instrument the source code to emit NDJSON trace events. Collect traces.

## Phase 3A: Trace Validation

Read the trace validation guide:

- ${SKILL_DIR_TRACE}/guide.md

Validate the spec against collected traces. Fix mismatches iteratively.

## Phase 3B: Model Checking

Read the model checking guide:

- ${SKILL_DIR_CHECKING}/guide.md

Run TLC with MC spec. Analyze invariant violations.

Output: `${SPEC_DIR}/bug-report.md`
__SPECULAR_FILE_END__
cat > 'scripts/exp/ablation/prompts/no-scenarios-p1.md' <<'__SPECULAR_FILE_END__'
# Phase 1: Code Analysis (No Scenarios)

You are performing code analysis for formal verification of a system implementation.

**IMPORTANT**: Do NOT use the Scenario framework. Report findings as a flat list.

## Target System

- **Name**: ${TARGET_NAME}
- **GitHub**: ${TARGET_GITHUB}
- **Language**: ${TARGET_LANG}
- **Reference Algorithm**: ${TARGET_REFERENCE}
- **Source Code**: ${REPO_DIR}

## Instructions

Perform code analysis WITHOUT the Scenario framework:

1. **Reconnaissance** — Map codebase structure, core modules, concurrency model
2. **Bug Archaeology** — Mine git history and GitHub issues for historical bugs
3. **Deep Analysis** — Systematic code reading for inconsistencies

Do NOT read the modeling-brief-format.md reference (it defines scenario structure).

## Output

Write your analysis to: `${WORKSPACE_DIR}/modeling-brief.md`

The brief should contain:
- System overview (architecture, key modules, concurrency model)
- **Flat list** of all findings (each with description, location, severity)
- Suggested scope for TLA+ specification

Do NOT organize findings into Scenarios. Just list them.
__SPECULAR_FILE_END__
cat > 'scripts/exp/ablation/prompts/no-scenarios.md' <<'__SPECULAR_FILE_END__'
# Specula: No Scenarios (Ablation)

You are performing formal verification of a system implementation using TLA+.

**NOTE**: During code analysis, do NOT use the Scenario framework.
Report findings as a flat list instead of grouping into Scenarios.

## Target System

- **Name**: ${TARGET_NAME}
- **GitHub**: ${TARGET_GITHUB}
- **Language**: ${TARGET_LANG}
- **Reference Algorithm**: ${TARGET_REFERENCE}
- **Source Code**: ${REPO_DIR}

## Working Directory

Write all outputs to: ${WORKSPACE_DIR}

- Modeling brief: `${WORKSPACE_DIR}/modeling-brief.md`
- Specs: `${SPEC_DIR}/`

## Phase 1: Code Analysis (Modified — No Scenarios)

Perform code analysis WITHOUT the Scenario framework:

1. **Reconnaissance** — Map codebase structure, core modules, concurrency model
2. **Bug Archaeology** — Mine git history and GitHub issues for historical bugs
3. **Deep Analysis** — Systematic code reading for inconsistencies

**IMPORTANT**: Do NOT organize findings into Scenarios. Instead, write a flat
list of all findings (potential bugs, deviations from reference algorithm,
concurrency issues, etc.) in your modeling brief.

The modeling brief should contain:
- System overview (architecture, key modules, concurrency model)
- Flat list of findings (each with description, location, severity)
- Suggested scope for TLA+ specification

Do NOT read the modeling-brief-format.md reference (it defines the scenario structure).

Output: `${WORKSPACE_DIR}/modeling-brief.md`

## Phase 2: Spec Generation

Read the spec-generation guide:

- ${SKILL_DIR_SPECGEN}/guide.md
- ${SKILL_DIR_SPECGEN}/references/base-spec-methodology.md
- ${SKILL_DIR_SPECGEN}/references/mc-spec-pattern.md
- ${SKILL_DIR_SPECGEN}/references/trace-spec-pattern.md
- ${SKILL_DIR_SPECGEN}/references/instrumentation-spec-format.md

Generate specs based on your flat findings list (not Scenarios).

1. `${SPEC_DIR}/base.tla` + `base.cfg`
2. `${SPEC_DIR}/MC.tla` + `MC.cfg`
3. `${SPEC_DIR}/Trace.tla` + `Trace.cfg`
4. `${SPEC_DIR}/instrumentation-spec.md`

## Phase 2.5: Harness Generation

Read: ${SKILL_DIR_HARNESS}/guide.md

Instrument source code, collect traces.

## Phase 3A: Trace Validation

Read: ${SKILL_DIR_TRACE}/guide.md

Validate spec against traces. Fix mismatches iteratively.

## Phase 3B: Model Checking

Read: ${SKILL_DIR_CHECKING}/guide.md

Run TLC. Analyze invariant violations.

Output: `${SPEC_DIR}/bug-report.md`
__SPECULAR_FILE_END__
cat > 'scripts/exp/ablation/prompts/no-trace-validation-p2.md' <<'__SPECULAR_FILE_END__'
# Phase 2: TLA+ Spec Generation (No Trace Validation)

You are generating TLA+ specifications based on a completed code analysis.
Note: trace validation will NOT be performed, so Trace.tla is not needed.

## Target System

- **Name**: ${TARGET_NAME}
- **Language**: ${TARGET_LANG}
- **Reference Algorithm**: ${TARGET_REFERENCE}
- **Source Code**: ${REPO_DIR}

## Input from Phase 1

Read the modeling brief produced by the previous phase:
  ${WORKSPACE_DIR}/modeling-brief.md

## Instructions

Follow the **spec-generation** skill methodology. Read the skill guide at:
  ${SKILL_DIR_SPECGEN}/guide.md

Then read the reference files:
  ${SKILL_DIR_SPECGEN}/references/base-spec-methodology.md
  ${SKILL_DIR_SPECGEN}/references/mc-spec-pattern.md

## Output

Write all files to: ${SPEC_DIR}/

1. `base.tla` + `base.cfg` — Core spec with Scenario-driven extensions
2. `MC.tla` + `MC.cfg` — Model checking wrapper with counter-bounded fault injection

Also generate scenario-specific hunting configs: `MC_hunt_*.cfg`

Do NOT generate Trace.tla or instrumentation-spec.md (not needed without
trace validation).
__SPECULAR_FILE_END__
cat > 'scripts/exp/ablation/prompts/no-trace-validation.md' <<'__SPECULAR_FILE_END__'
# Specula: No Trace Validation (Ablation)

You are performing formal verification of a system implementation using TLA+.

**NOTE**: Skip harness generation and trace validation. After spec generation,
go directly to model checking.

## Target System

- **Name**: ${TARGET_NAME}
- **GitHub**: ${TARGET_GITHUB}
- **Language**: ${TARGET_LANG}
- **Reference Algorithm**: ${TARGET_REFERENCE}
- **Source Code**: ${REPO_DIR}

## Working Directory

Write all outputs to: ${WORKSPACE_DIR}

- Modeling brief: `${WORKSPACE_DIR}/modeling-brief.md`
- Specs: `${SPEC_DIR}/`

## Phase 1: Code Analysis

Follow the code-analysis methodology. Read the guide and references:

- ${SKILL_DIR_ANALYSIS}/guide.md
- ${SKILL_DIR_ANALYSIS}/references/bug-archaeology.md
- ${SKILL_DIR_ANALYSIS}/references/deep-analysis.md
- ${SKILL_DIR_ANALYSIS}/references/modeling-brief-format.md

Example: ${SKILL_DIR_ANALYSIS}/examples/hashicorp-raft-modeling-brief.md

Execute all 4 sub-phases. Output: `${WORKSPACE_DIR}/modeling-brief.md`

## Phase 2: Spec Generation

Read the spec-generation guide and references:

- ${SKILL_DIR_SPECGEN}/guide.md
- ${SKILL_DIR_SPECGEN}/references/base-spec-methodology.md
- ${SKILL_DIR_SPECGEN}/references/mc-spec-pattern.md

Generate:

1. `${SPEC_DIR}/base.tla` + `base.cfg` — Core spec with Scenario-driven extensions
2. `${SPEC_DIR}/MC.tla` + `MC.cfg` — Model checking wrapper with counter-bounded fault injection

Do NOT generate Trace.tla or instrumentation-spec.md (not needed without trace validation).

## Phase 2.5: SKIPPED

Do NOT instrument code. Do NOT collect traces.

## Phase 3A: SKIPPED

Do NOT perform trace validation.

## Phase 3B: Model Checking

Read the model checking guide:

- ${SKILL_DIR_CHECKING}/guide.md

Run TLC with MC spec. Analyze invariant violations. Determine if each violation is:
- A real implementation bug
- A spec bug
- A known issue

Note: without trace validation, the spec may not faithfully model the implementation.
Use your best judgment when interpreting violations.

Output: `${SPEC_DIR}/bug-report.md`
__SPECULAR_FILE_END__
cat > 'scripts/exp/ablation/run.sh' <<'__SPECULAR_FILE_END__'
#!/usr/bin/env bash
#
# Run a single ablation experiment: one config × one target.
#
# Supports two modes:
#   - Single-phase: one agent call (baselines)
#   - Multi-phase: sequential agent calls, one per pipeline phase (Specula)
#
# Usage:
#   bash scripts/exp/ablation/run.sh --config configs/full.sh \
#     --target "etcd-raft|etcd-io/raft|Go|Raft (Ongaro 2014)"
#
# Options:
#   --config FILE        Config file (required)
#   --target "..."       Target in name|github|lang|reference format (required)
#   --run-id ID          Run ID (default: timestamp)
#   --max-budget N       Override max dollar budget (default: from config)
#   --dry-run            Print prompt without executing
#   --help               Show this help

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib/common.sh"
source "$SCRIPT_DIR/lib/prompt.sh"

# ── Parse arguments ──

CONFIG_FILE=""
TARGET=""
RUN_ID="$(date +%Y%m%d_%H%M%S)"
MAX_BUDGET_CLI=""
START_PHASE=1
DRY_RUN=false
MODEL="${CLAUDE_MODEL:-}"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --config)      CONFIG_FILE="$2"; shift 2 ;;
    --config=*)    CONFIG_FILE="${1#*=}"; shift ;;
    --target)      TARGET="$2"; shift 2 ;;
    --target=*)    TARGET="${1#*=}"; shift ;;
    --run-id)      RUN_ID="$2"; shift 2 ;;
    --run-id=*)    RUN_ID="${1#*=}"; shift ;;
    --max-budget)  MAX_BUDGET_CLI="$2"; shift 2 ;;
    --max-budget=*) MAX_BUDGET_CLI="${1#*=}"; shift ;;
    --start-phase) START_PHASE="$2"; shift 2 ;;
    --start-phase=*) START_PHASE="${1#*=}"; shift ;;
    --model)       MODEL="$2"; shift 2 ;;
    --model=*)     MODEL="${1#*=}"; shift ;;
    --dry-run)     DRY_RUN=true; shift ;;
    -h|--help)     sed -n '2,/^$/{ s/^# //; s/^#//; p }' "$0"; exit 0 ;;
    *)             die "Unknown option: $1" ;;
  esac
done

[[ -n "$CONFIG_FILE" ]] || die "Missing --config"
[[ -n "$TARGET" ]]      || die "Missing --target"

# Resolve relative config path
if [[ ! "$CONFIG_FILE" =~ ^/ ]]; then
  CONFIG_FILE="$SCRIPT_DIR/$CONFIG_FILE"
fi

# ── Load config ──

load_config "$CONFIG_FILE"
[[ -n "$MAX_BUDGET_CLI" ]] && MAX_BUDGET="$MAX_BUDGET_CLI"

# ── Parse target ──

parse_target "$TARGET"

# ── Locate artifact ──
# Prefer an explicit clean artifact path (5th target field) so baseline runs use
# an independent source copy and never read/write Specula's canonical case-studies.

if [[ -n "${TARGET_ARTIFACT:-}" ]]; then
  REPO_DIR="${TARGET_ARTIFACT%/}"
  [[ -d "$REPO_DIR" ]] || die "Explicit artifact path not found: $REPO_DIR"
else
  REPO_DIR="$(find_artifact_repo "$TARGET_NAME")"
  [[ -n "$REPO_DIR" ]] || die "Artifact repo not found for '$TARGET_NAME'. Expected at ${CASE_STUDIES_DIR}/${TARGET_NAME}/artifact/<repo>/"
fi

log "Config:  $ABLATION_ID ($ABLATION_GROUP)"
log "Target:  $TARGET_NAME ($TARGET_LANG, $TARGET_REFERENCE)"
log "Repo:    $REPO_DIR"
log "Run ID:  $RUN_ID"
log "Model:   ${MODEL:-<profile default>}   Sandbox: ${SPECULAR_SANDBOX:-0}   CopyArtifact: ${SPECULAR_COPY_ARTIFACT:-0}"

# ── Create workspace ──

WORKSPACE_DIR="$(create_workspace "$RUN_ID" "$ABLATION_ID" "$TARGET_NAME")"
SPEC_DIR="$WORKSPACE_DIR/spec"
# Phases that mutate the source (harness/build) need a private copy, not a shared
# symlink, or parallel runs collide and instrumentation leaks across runs.
if [[ "${SPECULAR_COPY_ARTIFACT:-0}" == "1" ]]; then
  log "Staging private artifact copy (SPECULAR_COPY_ARTIFACT=1)…"
  REPO_DIR="$(copy_artifact "$WORKSPACE_DIR" "$REPO_DIR")"
else
  REPO_DIR="$(link_artifact "$WORKSPACE_DIR" "$REPO_DIR")"
fi

log "Workspace: $WORKSPACE_DIR"

# ── Skill & tool isolation ──

init_workspace_isolation "$WORKSPACE_DIR"

# ── Resolve adapter ──

ADAPTER="$ADAPTER_DIR/${AGENT}.sh"
[[ -f "$ADAPTER" ]] || die "Agent adapter not found: $ADAPTER"

# ── Run: invoke agent(s) ──

run_single_phase() {
  local prompt_template="$1" phase_name="$2" log_prefix="$3"
  local template_path="$SCRIPT_DIR/prompts/$prompt_template"
  local rendered
  rendered="$(render_prompt "$template_path")"

  local prompt_file="$WORKSPACE_DIR/${log_prefix}.prompt.md"
  local agent_log="$WORKSPACE_DIR/${log_prefix}.log"
  echo "$rendered" > "$prompt_file"

  log "  [$phase_name] Prompt: $(wc -l < "$prompt_file") lines"

  if $DRY_RUN; then
    log "  [$phase_name] DRY RUN — skipped"
    return 0
  fi

  local phase_start
  phase_start=$(date +%s)

  local adapter_args=(
    "--prompt-file=$prompt_file"
    "--log=$agent_log"
  )
  [[ "$MAX_BUDGET" != "0" ]] && adapter_args+=("--max-budget=$MAX_BUDGET")
  [[ -n "$MODEL" ]]          && adapter_args+=("--model=$MODEL")

  local phase_timeout="${PHASE_TIMEOUT:-7200}"  # default 2 hours per phase
  local max_retries=2
  local rate_limit_retries=3
  local attempt rc
  for (( attempt=1; attempt<=max_retries; attempt++ )); do
    set +e
    (cd "$WORKSPACE_DIR" && timeout --signal=KILL "$phase_timeout" bash "$ADAPTER" "${adapter_args[@]}")
    rc=$?
    set -e

    # ── Rate limit (exit 75): wait for quota reset and retry ──
    if [[ $rc -eq 75 ]]; then
      if (( rate_limit_retries <= 0 )); then
        warn "  [$phase_name] RATE LIMITED — max retries exhausted"
        break
      fi
      rate_limit_retries=$((rate_limit_retries - 1))
      # Parse reset time from usage.json or raw.json
      local wait_secs=3600
      local reset_info
      reset_info=$(python3 -c "
import json, re, sys
try:
    with open(sys.argv[1]) as f:
        txt = f.read()
    # Look for 'resets <time>' pattern
    m = re.search(r'resets\s+(.+?)(?:\"|$)', txt)
    if m:
        print(m.group(1).strip())
except:
    pass
" "$WORKSPACE_DIR/${log_prefix}.raw.json" 2>/dev/null || true)
      if [[ -n "$reset_info" ]]; then
        local reset_epoch
        reset_epoch=$(date -d "$reset_info" +%s 2>/dev/null || echo "")
        if [[ -n "$reset_epoch" ]]; then
          local now_epoch
          now_epoch=$(date +%s)
          wait_secs=$(( reset_epoch - now_epoch + 120 ))
          (( wait_secs < 60 )) && wait_secs=60
        fi
      fi
      warn "  [$phase_name] RATE LIMITED — sleeping ${wait_secs}s (retries left: $rate_limit_retries)"
      sleep "$wait_secs"
      # Clean stale output so retry writes fresh data
      rm -f "$WORKSPACE_DIR/${log_prefix}.raw.json"
      # Don't count rate limit retries against max_retries
      attempt=$((attempt - 1))
      continue
    fi

    if [[ $rc -ne 137 ]]; then
      break
    fi
    if (( attempt < max_retries )); then
      warn "  [$phase_name] TIMEOUT (${phase_timeout}s) — retry $attempt/$max_retries"
      # Clean stale output so retry writes fresh data
      rm -f "$WORKSPACE_DIR/${log_prefix}.raw.json"
    else
      warn "  [$phase_name] TIMEOUT after $max_retries attempts — giving up"
    fi
  done

  local phase_end
  phase_end=$(date +%s)
  local phase_elapsed=$(( phase_end - phase_start ))

  # Fix duration_ms in usage.json with actual elapsed time
  local usage_json="$WORKSPACE_DIR/${log_prefix}.usage.json"
  if [[ -f "$usage_json" ]]; then
    python3 -c "
import json, sys
with open(sys.argv[1]) as f:
    d = json.load(f)
d['duration_ms_reported'] = d.get('duration_ms', 0)
d['duration_ms'] = int(sys.argv[2]) * 1000
with open(sys.argv[1], 'w') as f:
    json.dump(d, f, indent=2)
" "$usage_json" "$phase_elapsed" 2>/dev/null || true
  fi

  if [[ $rc -eq 0 ]]; then
    log "  [$phase_name] Done (${phase_elapsed}s)"
  else
    warn "  [$phase_name] Exit code $rc (${phase_elapsed}s)"
  fi

  return $rc
}

START_TS=$(date +%s)
TOTAL_EXIT=0

if $MULTI_PHASE; then
  # ── Multi-phase mode: run each phase as independent agent call ──
  log "Mode: multi-phase (${#PHASE_PROMPTS[@]} phases)"

  for i in "${!PHASE_PROMPTS[@]}"; do
    prompt_tmpl="${PHASE_PROMPTS[$i]}"
    phase_num=$((i + 1))
    phase_label="Phase ${phase_num}/${#PHASE_PROMPTS[@]}"
    log_prefix="agent.p${phase_num}"

    log "── $phase_label: $prompt_tmpl ──"

    if (( phase_num < START_PHASE )); then
      log "  [$phase_label] Skipped (--start-phase=$START_PHASE)"
      continue
    fi

    if ! run_single_phase "$prompt_tmpl" "$phase_label" "$log_prefix"; then
      warn "Phase $phase_num failed — stopping pipeline"
      TOTAL_EXIT=1
      break
    fi
  done
else
  # ── Single-phase mode: one agent call ──
  log "Mode: single-phase"

  if [[ -z "$PROMPT_TEMPLATE" ]]; then
    die "Single-phase config requires PROMPT_TEMPLATE"
  fi

  run_single_phase "$PROMPT_TEMPLATE" "single" "agent"
  TOTAL_EXIT=$?
fi

END_TS=$(date +%s)
ELAPSED=$(( END_TS - START_TS ))

# ── Aggregate usage across all phases ──

python3 -c "
import json, glob, os

ws = '$WORKSPACE_DIR'
total = {'total_cost_usd': 0, 'num_turns': 0, 'duration_ms': 0, 'phases': {}}
model_totals = {}

def number(value):
    return value if isinstance(value, (int, float)) and not isinstance(value, bool) else None

for uf in sorted(glob.glob(f'{ws}/*.usage.json')):
    phase = os.path.basename(uf).replace('.usage.json', '')
    try:
        d = json.load(open(uf))
    except (OSError, ValueError):
        d = None
    if not isinstance(d, dict):
        d = {'error': 'unreadable'}
    # A phase whose cost is unknown (failed parse, or a resumed session whose own
    # cost could not be determined) stays listed and marks the total incomplete.
    cost = None if 'error' in d else number(d.get('total_cost_usd'))
    turns = number(d.get('num_turns')) or 0
    dur = number(d.get('duration_ms')) or 0
    if cost is None:
        total['cost_incomplete'] = True
    else:
        total['total_cost_usd'] += cost
    total['num_turns'] += turns
    total['duration_ms'] += dur
    total['phases'][phase] = {'cost': cost, 'turns': turns, 'duration_ms': dur}

    model_usage = d.get('model_usage')
    for model, u in (model_usage.items() if isinstance(model_usage, dict) else ()):
        if not isinstance(u, dict):
            continue
        if model not in model_totals:
            model_totals[model] = {'inputTokens': 0, 'outputTokens': 0,
                'cacheReadInputTokens': 0, 'cacheCreationInputTokens': 0, 'costUSD': 0}
        for k in model_totals[model]:
            model_totals[model][k] += number(u.get(k)) or 0

total['model_usage'] = model_totals
total['elapsed_seconds'] = $ELAPSED

with open(f'{ws}/usage_total.json', 'w') as f:
    json.dump(total, f, indent=2)
" 2>/dev/null

# ── Record metadata ──

write_metadata "$WORKSPACE_DIR" \
  "config=$ABLATION_ID" \
  "group=$ABLATION_GROUP" \
  "target=$TARGET_NAME" \
  "lang=$TARGET_LANG" \
  "reference=$TARGET_REFERENCE" \
  "run_id=$RUN_ID" \
  "model=${MODEL:-default}" \
  "sandbox=${SPECULAR_SANDBOX:-0}" \
  "max_budget=$MAX_BUDGET" \
  "multi_phase=$MULTI_PHASE" \
  "num_phases=${#PHASE_PROMPTS[@]}" \
  "exit_code=$TOTAL_EXIT" \
  "elapsed_seconds=$ELAPSED" \
  "timestamp=$(date -Iseconds)"

# ── Quick output summary ──

log "── Output Summary ──"
for f in modeling-brief.md spec/base.tla spec/MC.tla spec/Trace.tla spec/bug-report.md; do
  if [[ -f "$WORKSPACE_DIR/$f" ]]; then
    local_lines=$(wc -l < "$WORKSPACE_DIR/$f")
    log "  OK   $f ($local_lines lines)"
  else
    log "  MISS $f"
  fi
done

# Show aggregated usage
if [[ -f "$WORKSPACE_DIR/usage_total.json" ]]; then
  python3 -c "
import json
d = json.load(open('$WORKSPACE_DIR/usage_total.json'))
cost = d.get('total_cost_usd', 0)
turns = d.get('num_turns', 0)
elapsed = d.get('elapsed_seconds', 0)
partial = ' (incomplete: some phase costs unknown)' if d.get('cost_incomplete') else ''
print(f'  Total: cost=\${cost:.2f}{partial} turns={turns} elapsed={elapsed//60}m{elapsed%60}s')
phases = d.get('phases', {})
for p, v in sorted(phases.items()):
    shown = 'unknown' if v['cost'] is None else f'\${v[\"cost\"]:.2f}'
    print(f'    {p}: {shown} ({v[\"turns\"]} turns)')
" 2>/dev/null
fi

log "Results: $WORKSPACE_DIR"
__SPECULAR_FILE_END__
cat > 'scripts/exp/ablation/run_matrix.sh' <<'__SPECULAR_FILE_END__'
#!/usr/bin/env bash
#
# Run a matrix of ablation experiments: configs × targets.
#
# Usage:
#   bash scripts/exp/ablation/run_matrix.sh [options]
#
# Options:
#   --configs "c1 c2 ..."   Config names to run (default: all)
#   --targets-file FILE     File with targets, one per line (required)
#   --run-id ID             Override run ID (default: timestamp)
#   --start-phase N         Resume from phase N, skipping earlier phases (default: 1)
#   --max-budget N          Override max dollar budget (default: from config)
#   --max-parallel N        Max concurrent runs (default: 1)
#   --group GROUP           Only run configs from this group: ablation|baseline|all (default: all)
#   --threshold N           5-hour utilization threshold % (default: 80)
#   --threshold-7day N      7-day utilization threshold % (default: same as --threshold)
#   --dry-run               Print matrix without executing
#   --help                  Show this help
#
# Targets file format (one per line, # comments allowed):
#   name|github|lang|reference
#
# Example:
#   bash scripts/exp/ablation/run_matrix.sh \
#     --targets-file targets.txt \
#     --configs "full no-code-analysis bare-llm" \
#     --max-budget 5 \
#     --max-parallel 2

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib/common.sh"

# ── Parse arguments ──

CONFIGS_FILTER=""
TARGETS_FILE=""
RUN_ID_CLI=""
START_PHASE_CLI=""
MAX_BUDGET_CLI=""
MODEL_CLI="${CLAUDE_MODEL:-}"
MAX_PARALLEL=1
GROUP_FILTER="all"
DRY_RUN=false
THRESHOLD=80
THRESHOLD_7DAY=""
MAX_WINDOWS=3

while [[ $# -gt 0 ]]; do
  case "$1" in
    --configs)       CONFIGS_FILTER="$2"; shift 2 ;;
    --configs=*)     CONFIGS_FILTER="${1#*=}"; shift ;;
    --targets-file)  TARGETS_FILE="$2"; shift 2 ;;
    --targets-file=*) TARGETS_FILE="${1#*=}"; shift ;;
    --run-id)        RUN_ID_CLI="$2"; shift 2 ;;
    --run-id=*)      RUN_ID_CLI="${1#*=}"; shift ;;
    --start-phase)   START_PHASE_CLI="$2"; shift 2 ;;
    --start-phase=*) START_PHASE_CLI="${1#*=}"; shift ;;
    --max-budget)    MAX_BUDGET_CLI="$2"; shift 2 ;;
    --max-budget=*)  MAX_BUDGET_CLI="${1#*=}"; shift ;;
    --model)         MODEL_CLI="$2"; shift 2 ;;
    --model=*)       MODEL_CLI="${1#*=}"; shift ;;
    --max-parallel)  MAX_PARALLEL="$2"; shift 2 ;;
    --max-parallel=*) MAX_PARALLEL="${1#*=}"; shift ;;
    --group)         GROUP_FILTER="$2"; shift 2 ;;
    --group=*)       GROUP_FILTER="${1#*=}"; shift ;;
    --threshold)     THRESHOLD="$2"; shift 2 ;;
    --threshold=*)   THRESHOLD="${1#*=}"; shift ;;
    --threshold-7day) THRESHOLD_7DAY="$2"; shift 2 ;;
    --threshold-7day=*) THRESHOLD_7DAY="${1#*=}"; shift ;;
    --windows)       MAX_WINDOWS="$2"; shift 2 ;;
    --windows=*)     MAX_WINDOWS="${1#*=}"; shift ;;
    --dry-run)       DRY_RUN=true; shift ;;
    -h|--help)       sed -n '2,/^$/{ s/^# //; s/^#//; p }' "$0"; exit 0 ;;
    *)               die "Unknown option: $1" ;;
  esac
done

[[ -n "$TARGETS_FILE" ]] || die "Missing --targets-file"
[[ -f "$TARGETS_FILE" ]] || die "Targets file not found: $TARGETS_FILE"

# ── Usage gate ──

USAGE_SCRIPT="$SCRIPT_DIR/../usage.sh"
WINDOWS_USED=0
USAGE_TMP_DIR=""

check_usage() {
  [[ -f "$USAGE_SCRIPT" ]] || { warn "usage.sh not found, skipping quota check"; return 0; }
  [[ -z "$USAGE_TMP_DIR" ]] && USAGE_TMP_DIR="$(mktemp -d)"
  local tmp="$USAGE_TMP_DIR/usage.json"
  bash "$USAGE_SCRIPT" > "$tmp" 2>/dev/null || { warn "usage fetch failed"; return 0; }

  local threshold_7day="${THRESHOLD_7DAY:-$THRESHOLD}"
  python3 - "$tmp" "$THRESHOLD" "$threshold_7day" "$USAGE_TMP_DIR/reset_at" <<'PYEOF'
import json, sys
with open(sys.argv[1]) as f:
    d = json.load(f)
threshold_5h = float(sys.argv[2])
threshold_7d = float(sys.argv[3])
reset_file = sys.argv[4]
thresholds = {'five_hour': threshold_5h, 'seven_day': threshold_7d}
resets = []
for key, thresh in thresholds.items():
    obj = d.get(key)
    if obj and obj.get('utilization', 0) > thresh:
        resets.append(obj.get('resets_at', ''))
if resets:
    earliest = sorted([r for r in resets if r])[0] if any(resets) else ''
    with open(reset_file, 'w') as f:
        f.write(earliest)
    sys.exit(1)
sys.exit(0)
PYEOF
}

wait_for_quota() {
  while ! check_usage; do
    WINDOWS_USED=$((WINDOWS_USED + 1))
    if (( WINDOWS_USED > MAX_WINDOWS )); then
      log "Max resets ($MAX_WINDOWS) exhausted, stopping"
      return 1
    fi
    local reset_at sleep_secs
    reset_at="$(cat "$USAGE_TMP_DIR/reset_at" 2>/dev/null || echo "")"
    if [[ -n "$reset_at" ]]; then
      sleep_secs=$(( $(date -d "$reset_at" +%s) - $(date +%s) + 120 ))
      (( sleep_secs < 60 )) && sleep_secs=60
      log "Over ${THRESHOLD}%, sleeping ${sleep_secs}s until $reset_at (reset $WINDOWS_USED/$MAX_WINDOWS)"
    else
      sleep_secs=600
      log "Over ${THRESHOLD}%, no reset time, sleeping ${sleep_secs}s"
    fi
    sleep "$sleep_secs"
  done
  return 0
}

# ── Discover configs ──

CONFIGS=()

if [[ -n "$CONFIGS_FILTER" ]]; then
  for name in $CONFIGS_FILTER; do
    local_cfg="$SCRIPT_DIR/configs/${name}.sh"
    [[ -f "$local_cfg" ]] || die "Config not found: $local_cfg"
    CONFIGS+=("$local_cfg")
  done
else
  for cfg in "$SCRIPT_DIR"/configs/*.sh; do
    [[ "$(basename "$cfg")" == _*.sh ]] && continue
    CONFIGS+=("$cfg")
  done
fi

# ── Filter by group ──

if [[ "$GROUP_FILTER" != "all" ]]; then
  FILTERED=()
  for cfg in "${CONFIGS[@]}"; do
    source "$SCRIPT_DIR/configs/_defaults.sh"
    source "$cfg"
    if [[ "$ABLATION_GROUP" == "$GROUP_FILTER" ]]; then
      FILTERED+=("$cfg")
    fi
  done
  CONFIGS=("${FILTERED[@]}")
fi

# ── Load targets ──

TARGETS=()
while IFS= read -r line; do
  [[ -z "${line// /}" || "$line" =~ ^[[:space:]]*# ]] && continue
  TARGETS+=("$line")
done < "$TARGETS_FILE"

(( ${#CONFIGS[@]} > 0 )) || die "No configs selected"
(( ${#TARGETS[@]} > 0 )) || die "No targets loaded from $TARGETS_FILE"

# ── Plan matrix ──

RUN_ID="${RUN_ID_CLI:-$(date +%Y%m%d_%H%M%S)}"
TOTAL=$(( ${#CONFIGS[@]} * ${#TARGETS[@]} ))

log "══════════════════════════════════════════"
log "Ablation Matrix Experiment"
log "══════════════════════════════════════════"
log "Run ID:       $RUN_ID"
log "Configs:      ${#CONFIGS[@]}"
log "Targets:      ${#TARGETS[@]}"
log "Total runs:   $TOTAL"
log "Max parallel: $MAX_PARALLEL"
log ""

log "Configs:"
for cfg in "${CONFIGS[@]}"; do
  source "$SCRIPT_DIR/configs/_defaults.sh"
  source "$cfg"
  log "  [$ABLATION_GROUP] $ABLATION_ID — $ABLATION_DESC"
done

log ""
log "Targets:"
for t in "${TARGETS[@]}"; do
  IFS='|' read -r n _ _ _ <<< "$t"
  log "  $n"
done
log ""

if $DRY_RUN; then
  log "[DRY RUN] Would run $TOTAL experiments. Exiting."
  exit 0
fi

# ── Execute matrix ──

COMPLETED=0
FAILED=0
PIDS=()
PID_LABELS=()

run_one() {
  local cfg="$1" target="$2"
  local cfg_name
  cfg_name="$(basename "$cfg" .sh)"
  IFS='|' read -r tname _ _ _ <<< "$target"

  local run_args=(
    --config "$cfg"
    --target "$target"
    --run-id "$RUN_ID"
  )
  [[ -n "$START_PHASE_CLI" ]] && run_args+=(--start-phase "$START_PHASE_CLI")
  [[ -n "$MAX_BUDGET_CLI" ]] && run_args+=(--max-budget "$MAX_BUDGET_CLI")
  [[ -n "$MODEL_CLI" ]] && run_args+=(--model "$MODEL_CLI")

  log "LAUNCH [$cfg_name × $tname]"
  bash "$SCRIPT_DIR/run.sh" "${run_args[@]}" \
    > "$RESULTS_BASE_DIR/$RUN_ID/.log_${cfg_name}_${tname}" 2>&1
}

for cfg in "${CONFIGS[@]}"; do
  for target in "${TARGETS[@]}"; do
    # Throttle to MAX_PARALLEL
    while (( ${#PIDS[@]} >= MAX_PARALLEL )); do
      new_pids=(); new_labels=()
      for i in "${!PIDS[@]}"; do
        if kill -0 "${PIDS[$i]}" 2>/dev/null; then
          new_pids+=("${PIDS[$i]}")
          new_labels+=("${PID_LABELS[$i]}")
        else
          wait "${PIDS[$i]}" 2>/dev/null && COMPLETED=$((COMPLETED+1)) || FAILED=$((FAILED+1))
          log "DONE  ${PID_LABELS[$i]}"
        fi
      done
      PIDS=("${new_pids[@]+"${new_pids[@]}"}")
      PID_LABELS=("${new_labels[@]+"${new_labels[@]}"}")
      (( ${#PIDS[@]} >= MAX_PARALLEL )) && sleep 10
    done

    cfg_name="$(basename "$cfg" .sh)"
    IFS='|' read -r tname _ _ _ <<< "$target"

    # Wait for quota before launching
    if ! wait_for_quota; then
      log "Quota exhausted, draining active tasks..."
      for i in "${!PIDS[@]}"; do
        wait "${PIDS[$i]}" 2>/dev/null && COMPLETED=$((COMPLETED+1)) || FAILED=$((FAILED+1))
      done
      PIDS=(); PID_LABELS=()
      break 2
    fi

    mkdir -p "$RESULTS_BASE_DIR/$RUN_ID"
    run_one "$cfg" "$target" &
    PIDS+=($!)
    PID_LABELS+=("$cfg_name × $tname")
  done
done

# Drain remaining
for i in "${!PIDS[@]}"; do
  wait "${PIDS[$i]}" 2>/dev/null && COMPLETED=$((COMPLETED+1)) || FAILED=$((FAILED+1))
  log "DONE  ${PID_LABELS[$i]}"
done

# ── Summary ──

log "══════════════════════════════════════════"
log "MATRIX COMPLETE"
log "  Total:     $TOTAL"
log "  Completed: $COMPLETED"
log "  Failed:    $FAILED"
log "  Results:   $RESULTS_BASE_DIR/$RUN_ID/"
log "══════════════════════════════════════════"
__SPECULAR_FILE_END__
cat > 'scripts/exp/ablation/targets.example' <<'__SPECULAR_FILE_END__'
# Example targets file for ablation experiments.
# Format: name|github|lang|reference
#
# Choose targets that:
#   - Have artifact repos cloned (case-studies/<name>/artifact/<repo>/)
#   - Cover different complexity levels
#   - Include systems with known bugs (for bug-finding evaluation)

# SysMoBench overlap (both SysMoBench metrics + bug finding)
etcd-raft|etcd-io/raft|Go|Raft (Ongaro 2014)
redisraft|RedisLabs/redisraft|C|Raft (Ongaro 2014)

# Specula bug-heavy (bug finding evaluation)
# autobahn|asonnino/autobahn|Rust|Autobahn BFT
# libgomp|gcc-mirror/gcc|C|OpenMP Flat Barrier

# Additional (scale testing)
# cometbft|cometbft/cometbft|Go|Tendermint BFT
# braft|brpc/braft|C++|Raft (Ongaro 2014)
__SPECULAR_FILE_END__
cat > 'scripts/exp/ablation/targets.txt' <<'__SPECULAR_FILE_END__'
# Ablation experiment targets
# Format: name|github|lang|reference

etcd-raft|etcd-io/raft|Go|Raft (Ongaro 2014)
autobahn|asonnino/autobahn|Rust|Autobahn BFT
libgomp|gcc-mirror/gcc|C|OpenMP Flat Barrier
papaya|ibraheemdev/papaya|Rust|Lock-Free Concurrent HashMap
__SPECULAR_FILE_END__
cat > 'scripts/exp/ablation/targets_original.txt' <<'__SPECULAR_FILE_END__'
# Original 3 targets (without papaya)
etcd-raft|etcd-io/raft|Go|Raft (Ongaro 2014)
autobahn|asonnino/autobahn|Rust|Autobahn BFT
libgomp|gcc-mirror/gcc|C|OpenMP Flat Barrier
__SPECULAR_FILE_END__
cat > 'scripts/exp/ablation/targets_papaya.txt' <<'__SPECULAR_FILE_END__'
# Papaya only
papaya|ibraheemdev/papaya|Rust|Lock-Free Concurrent HashMap
__SPECULAR_FILE_END__
cat > 'scripts/exp/prompts/raft.md' <<'__SPECULAR_FILE_END__'
## Focus: Raft Consensus Protocol

This system implements the Raft consensus protocol (Ongaro & Ousterhout, 2014).

### Key areas to model
- **Leader election**: RequestVote RPC, term advancement, split-vote, pre-vote (if present)
- **Log replication**: AppendEntries RPC, log matching, commit advancement
- **Safety**: Election safety, leader completeness, state machine safety
- **Membership changes**: Joint consensus or single-server changes (if implemented)
- **Log compaction**: Snapshotting, InstallSnapshot RPC (if implemented)

### Known Raft bug patterns to hunt for
1. **Stale leader**: Leader doesn't step down when partitioned, applies entries after term change
2. **Commit index regression**: commitIndex moves backward after leader change
3. **Log divergence on rejoin**: Node with longer but uncommitted log overrides committed entries
4. **Pre-vote bypass**: Pre-vote check skipped under certain partition/rejoin sequences
5. **Snapshot-log gap**: Snapshot at index N but log starts at N+2, missing entry N+1
6. **Configuration change race**: New config committed before old config fully replicated
7. **Read stale after leader change**: ReadIndex or lease-based read returns stale data during leadership transfer
8. **Non-monotonic term in AppendEntries**: Follower accepts entries from outdated leader
__SPECULAR_FILE_END__
cat > 'scripts/exp/prompts/solana_3.md' <<'__SPECULAR_FILE_END__'
## Target: Solana Tower BFT — Rust

`anza-xyz/agave` (the active maintained Solana validator client, forked from `solana-labs/solana`). Production blockchain consensus for Solana mainnet. **Tower BFT** is a fundamentally different consensus paradigm from the leader-based BFT (Tendermint, HotStuff) and DAG-BFT (Mysticeti, Bullshark) families already in our corpus: there are no traditional quorum certificates; safety is enforced by each validator's per-vote **lockout period** (exponentially growing) plus a 2/3 stake-weighted optimistic confirmation threshold.

System category: **Category A (distributed)** with a Byzantine threat model. Distinct sub-category: **vote-lockout BFT** (PoH-ordered slots + validator towers).

### Scope (important — agave is a large repository)

Focus on the Tower BFT consensus subsystem only. Skip everything else:
- Move/Sealevel VM and program runtime
- Account / state storage
- Gossip / turbine block propagation (treat as fair network model)
- RPC / JSON-RPC / banking stage / SVM / transaction processing
- Validator key management / staking program internals
- PoH service (treat as oracle producing a totally ordered slot sequence)

Search within `core/src/` for: `consensus.rs`, `tower_storage.rs`, `replay_stage.rs`, `voting_service.rs`, `vote_simulator.rs`, `cluster_slots*.rs`, and any module containing `Tower`, `Lockout`, or `switching threshold`. The brief should explicitly enumerate which files are in scope after the agent reads the repo layout.

### Production context

Solana mainnet has run Tower BFT since 2020. Known historical issues include the September 2021 outage (transaction-flood-triggered fork divergence; not a pure consensus bug but exposed Tower BFT edge cases) and ongoing discussions about optimistic-confirmation safety bounds. Anza recently rewrote significant portions of the consensus code path; the lockout / switching-threshold logic in `core/src/consensus.rs` and the tower-restore logic in `core/src/tower_storage.rs` are the most-modified safety-critical files.

### Open questions to investigate

Tower BFT's safety argument differs from quorum-cert protocols, so the open questions are protocol-specific:

1. **Lockout violation under Byzantine voting**: a Byzantine validator votes at slot S with lockout L on fork A, then attempts to vote on a different fork B at slot S+k for k < L. The protocol's design forbids this (and a slashing condition should detect it). Are there code paths where the lockout-check is bypassed — e.g., during tower-restore after crash, or during a vote replay across forks?
2. **Tower restore after crash**: `core/src/tower_storage.rs` reconstructs the validator's lockout tower from persisted state on restart. If the persisted tower disagrees with the local replay state (e.g., persisted slot is not in local DAG), what does the protocol do? Can this divergence be exploited by a Byzantine peer feeding crafted blocks?
3. **Switching threshold attack**: Tower BFT allows a validator to switch forks if the alternate fork has accumulated more than 38% (configurable) of stake-weighted votes since the validator's last vote. Can a Byzantine subset craft a slot sequence + vote pattern that lets a victim validator switch forks in a way that violates a previously committed slot's safety guarantee?
4. **Optimistic confirmation rollback**: a slot reaches optimistic confirmation (2/3 stake) but is later rolled back. The protocol claims this is unsafe-but-bounded. What is the exact bound? Can a Byzantine subset of >1/3 stake (but <2/3) drive optimistic confirmation followed by rollback?
5. **Vote replay across validators**: votes are gossiped between validators. Can a Byzantine validator replay another (honest) validator's vote on a different fork to bias optimistic-confirmation accounting?
6. **Tower equivocation**: can a Byzantine validator publish two distinct towers (different lockout sequences) to different peers, creating divergent views of who is locked-out on what?

### Out of scope

PoH / clock skew (assume validators agree on slot ordering once PoH samples are received), transaction execution, smart-contract logic, RPC. The TLA+ spec should treat slots as opaque ordered integers and stake weights as constants. Cryptographic signatures are unforgeable (no honest-signature spoofing).

### Caveat about repository state

The Anza fork is actively reorganizing the consensus code. Some of the file names and module paths above may differ from the current `main` branch. The agent's Phase 1 reconnaissance should reconcile this and record the canonical paths in the modeling brief before further phases.
__SPECULAR_FILE_END__
cat > 'scripts/exp/scheduler.sh' <<'__SPECULAR_FILE_END__'
#!/usr/bin/env bash
#
# Overnight batch scheduler for Specular pipeline.
# Thin shim → Python scheduler (src/specular/schedulerlib.py). Same CLI; every argument is
# forwarded verbatim and the exit code propagates via exec. The original bash
# implementation is in git history; the behavior is pinned by
# tests/unit/test_schedulerlib.py and the batch dry-run in tests/e2e.
set -euo pipefail
SCRIPT_DIR="$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec python3 "$SCRIPT_DIR/../../src/specular/schedulerlib.py" "$@"
__SPECULAR_FILE_END__
cat > 'scripts/exp/tasks.queue' <<'__SPECULAR_FILE_END__'
# Specular Overnight Task Queue — Raft Campaign
# Format: name|github|lang|reference[TAB]flags

# --- Existing incomplete ---
hashicorp-raft|hashicorp/raft|Go|Raft (Ongaro 2014)

# --- New targets (by star count) ---
openraft|datafuselabs/openraft|Rust|Raft (Ongaro 2014)
nuraft|ebay/nuraft|C++|Raft (Ongaro 2014)
ratis|apache/ratis|Java|Raft (Ongaro 2014)
raft-java|wenweihu86/raft-java|Java|Raft (Ongaro 2014)
willemt-raft|willemt/raft|C|Raft (Ongaro 2014)
async-raft|async-raft/async-raft|Rust|Raft (Ongaro 2014)
redisraft|RedisLabs/redisraft|C|Raft (Ongaro 2014)
ra|rabbitmq/ra|Erlang|Raft (Ongaro 2014)
__SPECULAR_FILE_END__
cat > 'scripts/exp/usage.sh' <<'__SPECULAR_FILE_END__'
#!/usr/bin/env bash
#
# Check Claude Max subscription usage via OAuth endpoint.
#
# Usage:
#   bash scripts/exp/usage.sh              # JSON output
#   bash scripts/exp/usage.sh --check 80   # exit 1 if any window > 80%
#
# Profile selection (first match wins):
#   CLAUDE_CREDENTIALS   — explicit path to credentials.json
#   CLAUDE_CONFIG_DIR    — config dir (reads $CLAUDE_CONFIG_DIR/.credentials.json)
#   CLAUDE_ALIAS         — alias name (reads $HOME/.<alias>/.credentials.json;
#                          "claude" maps to the default $HOME/.claude)
#   default              — $HOME/.claude/.credentials.json
#
# On macOS the credentials live in the login Keychain rather than in a file, so
# when the resolved file does not exist the profile's Keychain item is read
# instead (set CLAUDE_CREDENTIALS to force a file and skip the Keychain).
#
# Exit codes:
#   0  ok (or under threshold in --check mode)
#   1  over threshold (--check mode)
#   2  fetch failed (auth error, network, etc.)

set -euo pipefail

if [[ -n "${CLAUDE_CREDENTIALS:-}" ]]; then
  CREDENTIALS="$CLAUDE_CREDENTIALS"
elif [[ -n "${CLAUDE_CONFIG_DIR:-}" ]]; then
  CREDENTIALS="$CLAUDE_CONFIG_DIR/.credentials.json"
elif [[ -n "${CLAUDE_ALIAS:-}" && "$CLAUDE_ALIAS" != "claude" ]]; then
  CREDENTIALS="$HOME/.${CLAUDE_ALIAS}/.credentials.json"
else
  CREDENTIALS="$HOME/.claude/.credentials.json"
fi

# Base name of Claude Code's Keychain item.
KEYCHAIN_SERVICE="${CLAUDE_KEYCHAIN_SERVICE:-Claude Code-credentials}"

die() { echo "error: $*" >&2; exit 2; }

# Keychain items to try, in order. Claude Code names its item
# "<base>-<h>", h being the first 8 hex digits of sha256(config dir), whenever
# CLAUDE_CONFIG_DIR is set (even to ~/.claude), and plain "<base>" otherwise.
# Specular's adapter always sets it, so the suffixed item comes first; the plain
# item is only ever the default profile's, so no other profile may fall back to it.
keychain_services() {
  [[ "$(uname -s)" == "Darwin" ]] || return 1
  [[ -z "${CLAUDE_CREDENTIALS:-}" ]] || return 1
  local hash
  hash="$(python3 -c '
import hashlib, sys, unicodedata
print(hashlib.sha256(unicodedata.normalize("NFC", sys.argv[1]).encode()).hexdigest()[:8])
' "${CREDENTIALS%/.credentials.json}")" || return 1
  printf '%s\n' "$KEYCHAIN_SERVICE-$hash"
  if [[ -z "${CLAUDE_CONFIG_DIR:-}" && "$CREDENTIALS" == "$HOME/.claude/.credentials.json" ]]; then
    printf '%s\n' "$KEYCHAIN_SERVICE"
  fi
}

# An existing file always wins, so file-based profiles are unaffected.
credentials_json() {
  if [[ -f "$CREDENTIALS" ]]; then
    cat "$CREDENTIALS"
    return 0
  fi
  local service json
  while IFS= read -r service; do
    if json="$(security find-generic-password -s "$service" -w 2>/dev/null)" && [[ -n "$json" ]]; then
      printf '%s' "$json"
      return 0
    fi
  done < <(keychain_services)
  return 1
}

fetch_usage() {
  local credentials token tried nl=$'\n'
  if ! credentials="$(credentials_json)" || [[ -z "$credentials" ]]; then
    tried="$(keychain_services || true)"
    if [[ -n "$tried" ]]; then
      die "credentials not found at $CREDENTIALS, and no Keychain item named ${tried//$nl/ or } (run: claude /login)"
    fi
    die "credentials not found at $CREDENTIALS"
  fi
  token="$(printf '%s' "$credentials" | python3 -c "
import json, sys
d = json.load(sys.stdin)
token = d.get('claudeAiOauth', d).get('accessToken', '')
if not token:
    sys.exit(1)
print(token)
")" || die "failed to read access token"

  curl -sf "https://api.anthropic.com/api/oauth/usage" \
    -H "Authorization: Bearer $token" \
    -H "anthropic-beta: oauth-2025-04-20" \
    -H "Content-Type: application/json" \
    || die "API request failed (token expired? run: claude login)"
}

check_threshold() {
  python3 -c "
import json, sys
d = json.loads(sys.stdin.read())
threshold = float($1)
over = []
for name, key in [('5h', 'five_hour'), ('7d', 'seven_day'), ('7d_opus', 'seven_day_opus'), ('7d_sonnet', 'seven_day_sonnet')]:
    obj = d.get(key)
    if obj is None:
        continue
    util = obj.get('utilization')
    if util is not None and util > threshold:
        over.append((name, util, obj.get('resets_at', '')))
if over:
    for name, util, reset in over:
        print(f'{name}={util}% resets_at={reset}')
    sys.exit(1)
print('ok')
"
}

case "${1:-}" in
  --check) fetch_usage | check_threshold "${2:-80}" ;;
  *)       fetch_usage ;;
esac
__SPECULAR_FILE_END__
cat > 'scripts/infra/bundle_lite.py' <<'__SPECULAR_FILE_END__'
#!/usr/bin/env python3
"""Bundle unchanged shared sources into the independently installable Lite skill."""

from __future__ import annotations

import argparse
import io
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
DESTINATION = ROOT / "skills/specular-lite/assets/shared.zip"
SKILLS = ("code_analysis", "spec_generation", "tla-checking-workflow", "bug-confirmation", "bug-classification")
READER_FILES = (
    "__init__.py",
    "cli.py",
    "tlc_output_reader.py",
    "trace_reader.py",
    "utils/__init__.py",
    "utils/path_parser.py",
    "utils/preprocessing.py",
)


def bundle(root: Path = ROOT) -> bytes:
    sources = {"LICENSE": root / "LICENSE"}
    for name in SKILLS:
        for path in (root / "skills" / name).rglob("*"):
            if path.is_file() and path.suffix in {".md", ".tla", ".cfg"}:
                sources[path.relative_to(root).as_posix()] = path
    for name in READER_FILES:
        sources[f"reader/{name}"] = root / "tools/inv_checking_tool/src" / name
    output = io.BytesIO()
    with zipfile.ZipFile(output, "w", compression=zipfile.ZIP_DEFLATED) as archive:
        for name, source in sorted(sources.items()):
            entry = zipfile.ZipInfo(name, date_time=(2020, 1, 1, 0, 0, 0))
            entry.compress_type = zipfile.ZIP_DEFLATED
            entry.external_attr = 0o100644 << 16
            archive.writestr(entry, source.read_bytes())
    return output.getvalue()


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--check", action="store_true", help="Fail if the checked-in bundle differs from shared sources"
    )
    args = parser.parse_args()
    data = bundle()
    if args.check:
        if not DESTINATION.is_file() or DESTINATION.read_bytes() != data:
            parser.exit(1, "Lite resources changed; run python3 scripts/infra/bundle_lite.py\n")
    else:
        DESTINATION.parent.mkdir(parents=True, exist_ok=True)
        DESTINATION.write_bytes(data)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
__SPECULAR_FILE_END__
cat > 'scripts/infra/clean_states.sh' <<'__SPECULAR_FILE_END__'
#!/usr/bin/env bash
# Clean up TLC working directories that pile up disk space.
#
# What it cleans (in order of safety):
#   1. Any directory named `states/` under the project (TLC default)
#   2. Any directory under the project that *contains* a TLC fingerprint
#      file (`*.fp`). This catches non-default metadirs like `meta_base/`,
#      `output/meta_*`, etc. Detection is by content, not by name, so it
#      won't accidentally match unrelated `meta_*` folders.
#   3. Stale temp metadirs in /tmp:
#         /tmp/tlc-states-*       (from run_model_check.sh)
#         /tmp/tlc_validation_*   (from trace validation MCP handler)
#         /tmp/tlc-hunt*          (manual hunting runs)
#   4. Stale metadirs in $HOME:
#         ~/tlc-states-*
#
# Usage:
#   ./clean_states.sh           # show what would be deleted, then prompt
#   ./clean_states.sh -y        # delete without prompting
#   ./clean_states.sh -n        # dry run only (list, don't delete)

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"

ASSUME_YES=false
DRY_RUN=false
while getopts "ynh" opt; do
    case $opt in
        y) ASSUME_YES=true ;;
        n) DRY_RUN=true ;;
        h|*)
            echo "Usage: $0 [-y] [-n]"
            echo "  -y   delete without prompting"
            echo "  -n   dry run (list only)"
            exit 0
            ;;
    esac
done

# Collect targets into a single list, deduplicated.
declare -A SEEN
TARGETS=()

add_target() {
    local d="$1"
    [ -z "$d" ] && return
    [ ! -d "$d" ] && return
    # Resolve to canonical path so dedup works
    local rp
    rp="$(readlink -f "$d" 2>/dev/null || echo "$d")"
    if [ -z "${SEEN[$rp]:-}" ]; then
        SEEN[$rp]=1
        TARGETS+=("$rp")
    fi
}

# Paths inside the project we must NEVER touch (upstream source / test data).
EXCLUDE_PATHS=(
    "$PROJECT_ROOT/tools/tlaplus"
)

is_excluded() {
    local p="$1"
    for ex in "${EXCLUDE_PATHS[@]}"; do
        case "$p" in
            "$ex"|"$ex"/*) return 0 ;;
        esac
    done
    return 1
}

# (1) Directories literally named "states"
while IFS= read -r d; do
    is_excluded "$d" && continue
    add_target "$d"
done < <(find "$PROJECT_ROOT" -type d -name states 2>/dev/null)

# (2) Directories containing TLC fingerprint files (non-default metadirs).
#     We look for *.fp under the project, then take the parent dir.
#     The parent of a parent (e.g. meta_base/<timestamp>/MC_0.fp) is also
#     a candidate, since the TLC convention is metadir/<timestamp>/files.
while IFS= read -r fp; do
    is_excluded "$fp" && continue
    parent="$(dirname "$fp")"
    add_target "$parent"
done < <(find "$PROJECT_ROOT" -type f -name '*.fp' 2>/dev/null)

# (3) Stale /tmp metadirs
for pattern in 'tlc-states-*' 'tlc_validation_*' 'tlc-hunt*'; do
    while IFS= read -r d; do add_target "$d"; done \
        < <(find /tmp -maxdepth 1 -type d -name "$pattern" 2>/dev/null)
done

# (4) Stale $HOME metadirs
while IFS= read -r d; do add_target "$d"; done \
    < <(find "$HOME" -maxdepth 1 -type d -name 'tlc-states-*' 2>/dev/null)

if [ ${#TARGETS[@]} -eq 0 ]; then
    echo "Nothing to clean."
    exit 0
fi

# Filter: never touch anything outside known-safe roots, and never touch
# the project root itself or anything that looks like source code.
SAFE_ROOTS=("$PROJECT_ROOT" "/tmp" "$HOME")
is_safe() {
    local p="$1"
    for root in "${SAFE_ROOTS[@]}"; do
        case "$p" in
            "$root"/*) return 0 ;;
        esac
    done
    return 1
}

FILTERED=()
for d in "${TARGETS[@]}"; do
    if is_safe "$d"; then
        FILTERED+=("$d")
    else
        echo "Skipping (outside safe roots): $d" >&2
    fi
done
TARGETS=("${FILTERED[@]}")

# Sort by size descending for the printout
echo "Found ${#TARGETS[@]} TLC working directories:"
TOTAL_KB=0
declare -a SIZED
for d in "${TARGETS[@]}"; do
    SIZE_KB=$(du -sk "$d" 2>/dev/null | awk '{print $1}')
    [ -z "$SIZE_KB" ] && SIZE_KB=0
    TOTAL_KB=$((TOTAL_KB + SIZE_KB))
    SIZED+=("$SIZE_KB	$d")
done

printf '%s\n' "${SIZED[@]}" | sort -rn | while IFS=$'\t' read -r kb path; do
    hr=$(numfmt --to=iec --suffix=B $((kb * 1024)) 2>/dev/null || echo "${kb}K")
    printf "  %10s  %s\n" "$hr" "$path"
done

TOTAL_HR=$(numfmt --to=iec --suffix=B $((TOTAL_KB * 1024)) 2>/dev/null || echo "${TOTAL_KB}K")
echo "Total: $TOTAL_HR"

if [ "$DRY_RUN" = true ]; then
    echo "(dry run, nothing deleted)"
    exit 0
fi

if [ "$ASSUME_YES" != true ]; then
    read -r -p "Delete all of the above? [y/N] " ans
    case "$ans" in
        y|Y|yes|YES) ;;
        *) echo "Aborted."; exit 1 ;;
    esac
fi

for d in "${TARGETS[@]}"; do
    rm -rf "$d"
done

echo "Freed $TOTAL_HR"
__SPECULAR_FILE_END__
cat > 'scripts/infra/copilot_mcp.sh' <<'__SPECULAR_FILE_END__'
#!/usr/bin/env bash

# Copilot CLI MCP setup helpers. This file is sourced by setup.sh.

copilot_mcp_cli_available() {
  local config_dir="$1"
  local version_text
  local version_major
  local version_minor
  local version_patch

  if ! command -v copilot >/dev/null 2>&1; then
    return 1
  fi

  if ! version_text="$(COPILOT_HOME="$config_dir" copilot --version </dev/null 2>&1)"; then
    return 1
  fi
  if [[ ! "$version_text" =~ ([0-9]+)\.([0-9]+)\.([0-9]+) ]]; then
    return 1
  fi
  version_major="${BASH_REMATCH[1]}"
  version_minor="${BASH_REMATCH[2]}"
  version_patch="${BASH_REMATCH[3]}"

  ((
    version_major > 1 ||
      (version_major == 1 && version_minor > 0) ||
      (version_major == 1 && version_minor == 0 && version_patch >= 21)
  ))
}

copilot_mcp_config_status() {
  local config_json="$1"
  local mcp_name="$2"
  local project_root="$3"
  local python_path="$4"
  local server_path="$5"

  COPILOT_MCP_NAME="$mcp_name" \
    COPILOT_MCP_PROJECT_ROOT="$project_root" \
    COPILOT_MCP_PYTHON="$python_path" \
    COPILOT_MCP_SERVER="$server_path" \
    python3 -I -c '
import json
import os
import sys

try:
    payload = json.load(sys.stdin)
except (TypeError, ValueError):
    print("invalid")
    raise SystemExit(0)

name = os.environ["COPILOT_MCP_NAME"]
if not isinstance(payload, dict):
    print("invalid")
    raise SystemExit(0)

if "mcpServers" not in payload:
    print("absent")
    raise SystemExit(0)
servers = payload["mcpServers"]
if not isinstance(servers, dict):
    print("invalid")
    raise SystemExit(0)
if name not in servers:
    print("absent")
    raise SystemExit(0)
entry = servers[name]

if not isinstance(entry, dict):
    print("invalid")
    raise SystemExit(0)

source = str(entry.get("source") or "unknown").replace(":", "-").replace("\n", "-")
env = entry.get("env")
matches = (
    entry.get("command") == os.environ["COPILOT_MCP_PYTHON"]
    and entry.get("args") == [os.environ["COPILOT_MCP_SERVER"]]
    and entry.get("type") in (None, "local", "stdio")
    and entry.get("tools") in (None, ["*"])
    and isinstance(env, dict)
    # Registrations made before the Specular -> Specular rename carry SPECULA_ROOT.
    and (env.get("SPECULAR_ROOT") or env.get("SPECULA_ROOT")) == os.environ["COPILOT_MCP_PROJECT_ROOT"]
)
print(("match:" if matches else "conflict:") + source)
' <<< "$config_json"
}

copilot_user_mcp_config_status() {
  local config_dir="$1"
  local mcp_name="$2"
  local project_root="$3"
  local python_path="$4"
  local server_path="$5"
  local config_file="$config_dir/mcp-config.json"
  local config_json

  if [[ -L "$config_file" ]]; then
    printf '%s\n' "symlink"
    return 0
  fi
  if [[ -e "$config_file" && (! -f "$config_file" || ! -r "$config_file") ]]; then
    printf '%s\n' "invalid"
    return 0
  fi
  if ! config_json="$(
    cd /
    COPILOT_HOME="$config_dir" copilot mcp list --json </dev/null 2>/dev/null
  )"; then
    printf '%s\n' "invalid"
    return 0
  fi

  copilot_mcp_config_status \
    "$config_json" \
    "$mcp_name" \
    "$project_root" \
    "$python_path" \
    "$server_path"
}

print_copilot_mcp_add_command() {
  local config_dir="$1"
  local project_root="$2"
  local mcp_name="$3"
  local python_path="$4"
  local server_path="$5"

  printf '  COPILOT_HOME=%q copilot mcp add %q --env %q -- %q %q\n' \
    "$config_dir" \
    "$mcp_name" \
    "SPECULAR_ROOT=$project_root" \
    "$python_path" \
    "$server_path"
}

setup_copilot_mcp_server() {
  local config_dir="$1"
  local project_root="$2"
  local mcp_name="$3"
  local python_path="$4"
  local server_path="$5"
  local config_status
  local config_source
  local add_output
  local add_rc=0

  print_status "Configuring $mcp_name MCP for GitHub Copilot CLI..."

  config_status="$(copilot_user_mcp_config_status \
    "$config_dir" \
    "$mcp_name" \
    "$project_root" \
    "$python_path" \
    "$server_path")"
  case "$config_status" in
    match:*)
      config_source="${config_status#match:}"
      print_success "Copilot MCP already configured: $mcp_name (source: $config_source)"
      return 0
      ;;
    conflict:*)
      config_source="${config_status#conflict:}"
      print_warning "Copilot MCP '$mcp_name' from $config_source configuration conflicts with Specular and was left unchanged."
      print_status "Review the active Copilot MCP configuration before rerunning setup."
      return 0
      ;;
    invalid)
      print_warning "Copilot MCP configuration could not be validated by Copilot and was left unchanged."
      return 0
      ;;
    symlink)
      print_warning "Copilot MCP configuration at $config_dir/mcp-config.json is a symbolic link and was left unchanged."
      print_status "Configure the Specular MCP servers manually to preserve the symbolic link."
      return 0
      ;;
    absent)
      ;;
    *)
      print_warning "Copilot user MCP configuration at $config_dir/mcp-config.json was not recognized and was left unchanged."
      return 0
      ;;
  esac

  add_output="$(COPILOT_HOME="$config_dir" copilot mcp add "$mcp_name" \
    --env "SPECULAR_ROOT=$project_root" -- \
    "$python_path" \
    "$server_path" </dev/null 2>&1)" || add_rc=$?

  if [[ $add_rc -eq 0 ]]; then
    print_success "Copilot MCP configured: $mcp_name"
    return 0
  fi

  print_warning "Copilot MCP auto-config failed for '$mcp_name'; existing configuration was not changed."
  if [[ -n "$add_output" ]]; then
    printf '  %s\n' "$add_output"
  fi
  print_status "Run manually after resolving the error:"
  print_copilot_mcp_add_command \
    "$config_dir" \
    "$project_root" \
    "$mcp_name" \
    "$python_path" \
    "$server_path"
}

setup_copilot_mcp_servers() {
  local config_dir="$1"
  local project_root="$2"
  shift 2
  local entry
  local mcp_name
  local mcp_python
  local mcp_server

  if [[ "$config_dir" != /* ]]; then
    config_dir="$project_root/$config_dir"
  fi

  if ! copilot_mcp_cli_available "$config_dir"; then
    print_warning "Automatic Copilot MCP setup requires Copilot CLI 1.0.21 or newer; upgrade to the latest Copilot CLI."
    return 0
  fi

  for entry in "$@"; do
    IFS='|' read -r mcp_name mcp_python mcp_server <<< "$entry"
    setup_copilot_mcp_server \
      "$config_dir" \
      "$project_root" \
      "$mcp_name" \
      "$mcp_python" \
      "$mcp_server"
  done
}
__SPECULAR_FILE_END__
cat > 'scripts/infra/record_bug.py' <<'__SPECULAR_FILE_END__'
#!/usr/bin/env python3
"""Append, update, or list bugs in the Specular Google Sheet.

Supports 4 sheets:
  - "New bug"              (simple)
  - "New bug (detailed)"   (with Severity, Scenario, Discovery Method, Root Cause, Affected Code)
  - "Known bug"            (simple)
  - "Known bug (detailed)"
"""

import argparse
import contextlib
import sys

import gspread

SPREADSHEET_ID = "1AVXdKjNfD4952hZqyB-_wTdrzeTw0SD73f3F0zWJ0as"

# Colors for alternating rows
LIGHT_BLUE = {"red": 0.969, "green": 0.980, "blue": 0.988}
WHITE = {"red": 1, "green": 1, "blue": 1}
BORDER_COLOR = {"red": 0.796, "green": 0.835, "blue": 0.878}
BORDER_STYLE = {"style": "SOLID", "width": 1, "color": BORDER_COLOR}
ALL_BORDERS = {"top": BORDER_STYLE, "bottom": BORDER_STYLE, "left": BORDER_STYLE, "right": BORDER_STYLE}

SIMPLE_COLUMNS = ["#", "System", "Protocol / Lang", "Finding", "Reference", "URL", "Status", "Notes"]
DETAILED_COLUMNS = [
    "#",
    "System",
    "Protocol / Lang",
    "Finding",
    "Severity",
    "Scenario",
    "Discovery Method",
    "Root Cause",
    "Affected Code",
    "Reference",
    "URL",
    "Status",
    "Notes",
]

# Columns that should be LEFT-aligned (0-indexed)
SIMPLE_LEFT_COLS = {3, 5, 7}  # Finding, URL, Notes
DETAILED_LEFT_COLS = {3, 7, 8, 10, 12}  # Finding, Root Cause, Affected Code, URL, Notes

SHEET_MAP = {
    "new": ("New bug", SIMPLE_COLUMNS, SIMPLE_LEFT_COLS),
    "new-detailed": ("New bug (detailed)", DETAILED_COLUMNS, DETAILED_LEFT_COLS),
    "known": ("Known bug", SIMPLE_COLUMNS, SIMPLE_LEFT_COLS),
    "known-detailed": ("Known bug (detailed)", DETAILED_COLUMNS, DETAILED_LEFT_COLS),
}


def get_client():
    return gspread.service_account()


def get_worksheet(gc, sheet_key):
    sheet_name, _, _ = SHEET_MAP[sheet_key]
    sh = gc.open_by_key(SPREADSHEET_ID)
    return sh, sh.worksheet(sheet_name)


def next_bug_number(ws):
    col_values = ws.col_values(1)
    nums = []
    for v in col_values[1:]:
        with contextlib.suppress(ValueError, TypeError):
            nums.append(int(v))
    return max(nums, default=0) + 1


def format_new_row(sh, ws, sheet_key, row_idx):
    """Apply formatting (alternating bg, borders, alignment) to a newly appended row."""
    _, columns, left_cols = SHEET_MAP[sheet_key]
    col_count = len(columns)
    sheet_id = ws.id
    bg = LIGHT_BLUE if row_idx % 2 == 0 else WHITE  # row_idx is 1-indexed data row

    requests = [
        # Base: center, Arial 10, borders, wrap, background
        {
            "repeatCell": {
                "range": {
                    "sheetId": sheet_id,
                    "startRowIndex": row_idx,
                    "endRowIndex": row_idx + 1,
                    "startColumnIndex": 0,
                    "endColumnIndex": col_count,
                },
                "cell": {
                    "userEnteredFormat": {
                        "backgroundColor": bg,
                        "textFormat": {"fontFamily": "Arial", "fontSize": 10},
                        "horizontalAlignment": "CENTER",
                        "verticalAlignment": "MIDDLE",
                        "wrapStrategy": "WRAP",
                        "borders": ALL_BORDERS,
                    }
                },
                "fields": "userEnteredFormat(backgroundColor,textFormat,horizontalAlignment,verticalAlignment,wrapStrategy,borders)",
            }
        },
    ]
    # Left-aligned columns
    for col_idx in left_cols:
        if col_idx < col_count:
            requests.append(
                {
                    "repeatCell": {
                        "range": {
                            "sheetId": sheet_id,
                            "startRowIndex": row_idx,
                            "endRowIndex": row_idx + 1,
                            "startColumnIndex": col_idx,
                            "endColumnIndex": col_idx + 1,
                        },
                        "cell": {"userEnteredFormat": {"horizontalAlignment": "LEFT"}},
                        "fields": "userEnteredFormat.horizontalAlignment",
                    }
                }
            )
    sh.batch_update({"requests": requests})


def build_simple_row(num, args):
    return [
        num,
        args.system,
        args.protocol,
        args.finding,
        args.reference or "",
        args.url or "",
        args.status or "",
        args.notes or "",
    ]


def build_detailed_row(num, args):
    return [
        num,
        args.system,
        args.protocol,
        args.finding,
        args.severity or "",
        args.scenario or "",
        args.discovery_method or "",
        args.root_cause or "",
        args.affected_code or "",
        args.reference or "",
        args.url or "",
        args.status or "",
        args.notes or "",
    ]


def resolve_sheets(sheet_key):
    """Return list of sheet keys to write to."""
    if sheet_key in ("new", "known"):
        # Write to both simple and detailed
        return [sheet_key, sheet_key + "-detailed"]
    else:
        return [sheet_key]


def append_bug(args):
    gc = get_client()
    targets = resolve_sheets(args.sheet)

    for sheet_key in targets:
        sh, ws = get_worksheet(gc, sheet_key)
        num_from_ws = next_bug_number(ws)
        # Use consistent bug number across simple+detailed
        num = num_from_ws if sheet_key == targets[0] else num_from_ws
        _, columns, _ = SHEET_MAP[sheet_key]

        row = build_detailed_row(num, args) if len(columns) == len(DETAILED_COLUMNS) else build_simple_row(num, args)

        ws.append_row(row, value_input_option="USER_ENTERED")
        total_rows = len(ws.get_all_values())
        format_new_row(sh, ws, sheet_key, total_rows - 1)  # 0-indexed for API
        print(f"[{SHEET_MAP[sheet_key][0]}] Appended bug #{num}: {args.finding[:60]}...")


def update_bug(args):
    gc = get_client()
    targets = resolve_sheets(args.sheet)

    for sheet_key in targets:
        sh, ws = get_worksheet(gc, sheet_key)
        _, columns, _ = SHEET_MAP[sheet_key]
        rows = ws.get_all_values()
        target_row = None
        for i, row in enumerate(rows[1:], start=2):
            try:
                if int(row[0]) == args.number:
                    target_row = i
                    break
            except (ValueError, TypeError):
                pass

        if target_row is None:
            print(f"[{SHEET_MAP[sheet_key][0]}] Bug #{args.number} not found, skipping", file=sys.stderr)
            continue

        updates = {}
        field_map = {
            "reference": "Reference",
            "url": "URL",
            "status": "Status",
            "notes": "Notes",
            "severity": "Severity",
            "scenario": "Scenario",
            "discovery_method": "Discovery Method",
            "root_cause": "Root Cause",
            "affected_code": "Affected Code",
        }
        for attr, col_name in field_map.items():
            val = getattr(args, attr, None)
            if val is not None and col_name in columns:
                updates[col_name] = val

        if not updates:
            continue

        for col_name, value in updates.items():
            col_idx = columns.index(col_name) + 1
            ws.update_cell(target_row, col_idx, value)

        print(f"[{SHEET_MAP[sheet_key][0]}] Updated bug #{args.number}: {updates}")


def delete_bug(args):
    gc = get_client()
    targets = resolve_sheets(args.sheet)

    for sheet_key in targets:
        sh, ws = get_worksheet(gc, sheet_key)
        rows = ws.get_all_values()
        target_row = None
        for i, row in enumerate(rows[1:], start=2):
            try:
                if int(row[0]) == args.number:
                    target_row = i
                    break
            except (ValueError, TypeError):
                pass

        if target_row is None:
            print(f"[{SHEET_MAP[sheet_key][0]}] Bug #{args.number} not found, skipping", file=sys.stderr)
            continue

        ws.delete_rows(target_row)
        print(f"[{SHEET_MAP[sheet_key][0]}] Deleted bug #{args.number}")

    # Renumber remaining rows
    for sheet_key in targets:
        _, ws = get_worksheet(gc, sheet_key)
        rows = ws.get_all_values()
        for i, row in enumerate(rows[1:], start=2):
            expected = i - 1
            try:
                if int(row[0]) != expected:
                    ws.update_cell(i, 1, expected)
            except (ValueError, TypeError):
                pass


def sort_bugs(args):
    """Sort all data rows by System column, renumber, and reformat."""
    gc = get_client()
    targets = resolve_sheets(args.sheet)

    for sheet_key in targets:
        sh, ws = get_worksheet(gc, sheet_key)
        _, columns, _ = SHEET_MAP[sheet_key]
        rows = ws.get_all_values()
        data_rows = [r for r in rows[1:] if any(r)]

        if not data_rows:
            print(f"[{SHEET_MAP[sheet_key][0]}] No data rows to sort")
            continue

        # Sort by: protocol family (Raft/Paxos/...), then system, then finding
        def sort_key(r):
            protocol = r[2].lower()  # e.g. "raft (java)", "paxos (go)"
            # Extract protocol family (first word)
            family = protocol.split("(")[0].strip() if "(" in protocol else protocol.split()[0] if protocol else ""
            return (family, r[1].lower(), r[3].lower())

        data_rows.sort(key=sort_key)

        # Renumber
        for i, row in enumerate(data_rows):
            row[0] = str(i + 1)

        # Clear existing data rows and write sorted ones
        num_data = len(data_rows)
        col_count = len(columns)
        # Build range: from row 2 to last data row
        end_row = num_data + 1  # 1-indexed, header is row 1
        cell_range = f"A2:{chr(ord('A') + col_count - 1)}{end_row}"
        ws.update(values=data_rows, range_name=cell_range, value_input_option="USER_ENTERED")

        # Reformat alternating colors for all data rows
        requests = []
        for i in range(num_data):
            row_idx = i + 1  # 0-indexed sheet row (row 0 = header, row 1 = first data)
            bg = LIGHT_BLUE if (i + 1) % 2 == 1 else WHITE
            requests.append(
                {
                    "repeatCell": {
                        "range": {
                            "sheetId": ws.id,
                            "startRowIndex": row_idx,
                            "endRowIndex": row_idx + 1,
                            "startColumnIndex": 0,
                            "endColumnIndex": col_count,
                        },
                        "cell": {
                            "userEnteredFormat": {
                                "backgroundColor": bg,
                                "textFormat": {"fontFamily": "Arial", "fontSize": 10},
                                "horizontalAlignment": "CENTER",
                                "verticalAlignment": "MIDDLE",
                                "wrapStrategy": "WRAP",
                                "borders": ALL_BORDERS,
                            }
                        },
                        "fields": "userEnteredFormat(backgroundColor,textFormat,horizontalAlignment,verticalAlignment,wrapStrategy,borders)",
                    }
                }
            )
            # Left-aligned columns
            _, _, left_cols = SHEET_MAP[sheet_key]
            for col_idx in left_cols:
                if col_idx < col_count:
                    requests.append(
                        {
                            "repeatCell": {
                                "range": {
                                    "sheetId": ws.id,
                                    "startRowIndex": row_idx,
                                    "endRowIndex": row_idx + 1,
                                    "startColumnIndex": col_idx,
                                    "endColumnIndex": col_idx + 1,
                                },
                                "cell": {"userEnteredFormat": {"horizontalAlignment": "LEFT"}},
                                "fields": "userEnteredFormat.horizontalAlignment",
                            }
                        }
                    )

        if requests:
            sh.batch_update({"requests": requests})

        print(f"[{SHEET_MAP[sheet_key][0]}] Sorted {num_data} bugs by System")


def list_bugs(args):
    gc = get_client()
    sheet_key = args.sheet if args.sheet in SHEET_MAP else "new"
    _, ws = get_worksheet(gc, sheet_key)
    rows = ws.get_all_values()
    header = rows[0]
    print(f"=== {SHEET_MAP[sheet_key][0]} ===")
    print("\t".join(header))
    print("-" * 120)
    for row in rows[1:]:
        if any(row):
            print("\t".join(row))


def main():
    parser = argparse.ArgumentParser(description="Specular Bug Tracker")
    sub = parser.add_subparsers(dest="command", required=True)

    # --- append ---
    p_add = sub.add_parser("append", help="Add a new bug")
    p_add.add_argument(
        "--sheet",
        choices=["new", "known"],
        default="new",
        help="Target: 'new' (writes to New bug + detailed) or 'known' (writes to Known bug + detailed)",
    )
    p_add.add_argument("--system", required=True, help="System name")
    p_add.add_argument("--protocol", required=True, help="Protocol / Lang")
    p_add.add_argument("--finding", required=True, help="Bug description")
    p_add.add_argument("--severity", help="Critical / Medium / Minor")
    p_add.add_argument("--scenario", help="Scenario name")
    p_add.add_argument("--discovery-method", help="MC-BFS / MC-Simulation / Trace Validation / Code Review")
    p_add.add_argument("--root-cause", help="Brief root cause description")
    p_add.add_argument("--affected-code", help="file:line references")
    p_add.add_argument("--reference", help="PR/Issue reference")
    p_add.add_argument("--url", help="GitHub URL")
    p_add.add_argument("--status", help="Status")
    p_add.add_argument("--notes", help="Additional notes")

    # --- update ---
    p_upd = sub.add_parser("update", help="Update an existing bug")
    p_upd.add_argument(
        "--sheet",
        choices=["new", "known"],
        default="new",
        help="Target: 'new' or 'known' (updates both simple + detailed)",
    )
    p_upd.add_argument("--number", type=int, required=True, help="Bug number to update")
    p_upd.add_argument("--severity", help="New severity")
    p_upd.add_argument("--scenario", help="New scenario")
    p_upd.add_argument("--discovery-method", help="New discovery method")
    p_upd.add_argument("--root-cause", help="New root cause")
    p_upd.add_argument("--affected-code", help="New affected code")
    p_upd.add_argument("--reference", help="New reference")
    p_upd.add_argument("--url", help="New URL")
    p_upd.add_argument("--status", help="New status")
    p_upd.add_argument("--notes", help="New notes")

    # --- delete ---
    p_del = sub.add_parser("delete", help="Delete a bug by number")
    p_del.add_argument(
        "--sheet",
        choices=["new", "known"],
        default="new",
        help="Target: 'new' or 'known' (deletes from both simple + detailed)",
    )
    p_del.add_argument("--number", type=int, required=True, help="Bug number to delete")

    # --- sort ---
    p_sort = sub.add_parser("sort", help="Sort bugs by System column")
    p_sort.add_argument(
        "--sheet",
        choices=["new", "known"],
        default="new",
        help="Target: 'new' or 'known' (sorts both simple + detailed)",
    )

    # --- list ---
    p_list = sub.add_parser("list", help="List all bugs")
    p_list.add_argument("--sheet", choices=list(SHEET_MAP.keys()), default="new", help="Which sheet to list")

    args = parser.parse_args()
    if args.command == "append":
        append_bug(args)
    elif args.command == "update":
        update_bug(args)
    elif args.command == "delete":
        delete_bug(args)
    elif args.command == "sort":
        sort_bugs(args)
    elif args.command == "list":
        list_bugs(args)


if __name__ == "__main__":
    main()
__SPECULAR_FILE_END__
cat > 'scripts/infra/setup.sh' <<'__SPECULAR_FILE_END__'
#!/usr/bin/env bash

# Specular setup script (agent skills + MCP tools + TLA+ jars)

set -euo pipefail

usage() {
  cat <<'EOF'
Usage:
  specular setup

Install Specular's TLA+ tools, Python environments, agent skills, and MCP integrations.

This interactive command may download dependencies, build local tools, and
update agent configuration.

Options:
  -h, --help  Show this help and exit
EOF
}

if (( $# == 0 )); then
  :
elif (( $# == 1 )) && [[ "$1" == "-h" || "$1" == "--help" ]]; then
  usage
  exit 0
else
  unexpected="$1"
  if [[ "$unexpected" == "-h" || "$unexpected" == "--help" ]]; then
    unexpected="$2"
  fi
  printf "specular setup: unexpected argument '%s'\n\n" "$unexpected" >&2
  usage >&2
  exit 2
fi

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'
SKILL_SETUP_INCOMPLETE=false

print_status() {
  echo -e "${BLUE}[INFO]${NC} $1"
}

print_success() {
  echo -e "${GREEN}[SUCCESS]${NC} $1"
}

print_warning() {
  echo -e "${YELLOW}[WARNING]${NC} $1"
}

print_error() {
  echo -e "${RED}[ERROR]${NC} $1"
}

command_exists() {
  command -v "$1" >/dev/null 2>&1
}

# Prompt user with a yes/no question. Returns 0 for yes, 1 for no.
ask_yn() {
  local prompt="$1"
  local answer
  while true; do
    read -rp "$(echo -e "${BLUE}[?]${NC} ${prompt} (y/n): ")" answer
    case "$answer" in
      [Yy]|[Yy][Ee][Ss]) return 0 ;;
      [Nn]|[Nn][Oo]) return 1 ;;
      *) echo "  Please answer y or n." ;;
    esac
  done
}

# Prompt user to choose global or local install. Prints "global" or "local".
ask_scope() {
  local agent_name="$1"
  local answer
  while true; do
    read -rp "$(echo -e "${BLUE}[?]${NC} Install ${agent_name} skills globally (all projects) or locally (this Specular checkout only)? (global/local): ")" answer
    case "$answer" in
      [Gg]|[Gg][Ll][Oo][Bb][Aa][Ll]) echo "global"; return 0 ;;
      [Ll]|[Ll][Oo][Cc][Aa][Ll]) echo "local"; return 0 ;;
      *) echo "  Please answer global or local." ;;
    esac
  done
}

ask_codex_install() {
  local answer
  echo "  y: install skills and register MCP servers separately." >&2
  echo "  plugin: bundle skills and MCP tools as specular-codex@specular for cleaner namespacing and easier removal." >&2
  echo "          Codex installs plugins for the current profile, making them available across projects." >&2
  echo "          Rerun specular setup and choose plugin again to update it." >&2
  while true; do
    read -rp "$(echo -e "${BLUE}[?]${NC} Install Specular for Codex? (y/n/plugin): ")" answer
    case "$answer" in
      [Yy]|[Yy][Ee][Ss]) echo "separate"; return 0 ;;
      [Nn]|[Nn][Oo]) echo "skip"; return 0 ;;
      [Pp]|[Pp][Ll][Uu][Gg][Ii][Nn]) echo "plugin"; return 0 ;;
      *) echo "  Please answer y, n, or plugin." >&2 ;;
    esac
  done
}

setup_skills() {
  local target_dir="$1"
  local skills_source="$2"
  shift 2
  local -a install_args=(
    --source "$skills_source"
    --target "$target_dir"
  )

  install_args+=("$@")

  print_status "Installing Specular skills into $target_dir..."
  # Isolated mode keeps the caller's CWD and PYTHONPATH from shadowing trusted setup code.
  if python3 -I "$PROJECT_ROOT/src/specular/skill_install.py" "${install_args[@]}"; then
    print_success "Skills configured in $target_dir"
  else
    SKILL_SETUP_INCOMPLETE=true
    print_warning "Specular skill installation is incomplete in $target_dir"
  fi
}

warn_local_skills_scope() {
  print_warning "Local skills are discoverable only when the agent starts in $PROJECT_ROOT or one of its subdirectories."
}

setup_claude_mcp() {
  local project_root="$1"
  local mcp_name="$2"
  local python_path="$3"
  local server_path="$4"
  local scope="$5"

  print_status "Configuring $mcp_name MCP for Claude Code (scope: $scope)..."
  set +e
  CLAUDE_CONFIG_DIR="$CLAUDE_USER_CONFIG_DIR" claude mcp add --transport stdio --scope "$scope" \
    "$mcp_name" \
    --env "SPECULAR_ROOT=$project_root" \
    -- \
    "$python_path" \
    "$server_path"
  local rc=$?
  set -e

  if [[ $rc -eq 0 ]]; then
    print_success "Claude MCP configured: $mcp_name (scope: $scope)"
  else
    print_warning "Claude MCP auto-config failed. Run manually:"
    echo "  CLAUDE_CONFIG_DIR=$CLAUDE_USER_CONFIG_DIR claude mcp add --transport stdio --scope $scope --env SPECULAR_ROOT=$project_root $mcp_name -- $python_path $server_path"
  fi
}

setup_codex_mcp() {
  local project_root="$1"
  local mcp_name="$2"
  local python_path="$3"
  local server_path="$4"

  print_status "Configuring $mcp_name MCP for Codex..."
  set +e
  codex mcp add "$mcp_name" \
    --env "SPECULAR_ROOT=$project_root" -- \
    "$python_path" \
    "$server_path"
  local rc=$?
  set -e

  if [[ $rc -eq 0 ]]; then
    print_success "Codex MCP configured: $mcp_name"
  else
    print_warning "Codex MCP auto-config failed. Run manually:"
    echo "  codex mcp add $mcp_name --env SPECULAR_ROOT=$project_root -- $python_path $server_path"
  fi
}

setup_agy_mcp() {
  local project_root="$1"
  local mcp_name="$2"
  local python_path="$3"
  local server_path="$4"

  print_status "Configuring $mcp_name MCP for Antigravity CLI (agy)..."
  set +e
  agy mcp add \
    --env "SPECULAR_ROOT=$project_root" \
    "$mcp_name" \
    "$python_path" \
    "$server_path"
  local rc=$?
  set -e

  if [[ $rc -eq 0 ]]; then
    print_success "agy MCP configured: $mcp_name"
  else
    print_warning "agy MCP auto-config failed. Run manually:"
    echo "  agy mcp add --env SPECULAR_ROOT=$project_root $mcp_name $python_path $server_path"
  fi
}

setup_codex_plugin() {
  local project_root="$1"
  local plugin_root="$2"

  print_status "Generating Specular Codex plugin..."
  python3 -I "$SCRIPT_DIR/setup_codex_plugin.py" \
    --project-root "$project_root" \
    --plugin-root "$plugin_root"
  print_success "Codex plugin configured: specular-codex@specular"
  print_status "Rerun specular setup and choose 'plugin' again to update the Codex plugin."
}

setup_python_tool_env() {
  local tool_name="$1"
  local tool_dir="$2"
  local venv_dir="$3"
  local python_path="$4"
  local requirements_file="${5:-}"

  if [[ ! -d "$tool_dir" ]]; then
    print_error "$tool_name directory not found: $tool_dir"
    exit 1
  fi

  print_status "Setting up $tool_name Python environment..."
  python3 -I -m venv "$venv_dir"
  "$python_path" -I -m pip install --upgrade pip

  if [[ -n "$requirements_file" && -f "$requirements_file" ]]; then
    "$python_path" -I -m pip install -r "$requirements_file"
  else
    "$python_path" -I -m pip install "mcp<2"
  fi

  print_success "$tool_name dependencies installed"
}

build_cfa_jar() {
  local project_root="$1"
  local cfa_dir="$2"

  if [[ ! -d "$cfa_dir" ]]; then
    print_error "CFA tool directory not found: $cfa_dir"
    exit 1
  fi

  if ! command_exists mvn; then
    print_error "mvn is required to build the CFA jar for spec_analyzer"
    exit 1
  fi

  print_status "Building CFA jar for spec_analyzer..."
  (
    cd "$cfa_dir"
    mvn package -DskipTests
  )
  print_success "CFA jar built"
}

# ─── Main ────────────────────────────────────────────────────────────────────

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
source "$SCRIPT_DIR/copilot_mcp.sh"
# Run the remaining setup from the trusted checkout rather than the caller's directory.
cd "$PROJECT_ROOT"
TRACE_DEBUGGER_DIR="$PROJECT_ROOT/tools/trace_debugger"
TRACE_DEBUGGER_VENV="$TRACE_DEBUGGER_DIR/.venv"
TRACE_DEBUGGER_PYTHON="$TRACE_DEBUGGER_VENV/bin/python"
TRACE_DEBUGGER_SERVER="$TRACE_DEBUGGER_DIR/mcp_server.py"
TOOLS_CFA_DIR="$PROJECT_ROOT/tools/cfa"
SPEC_ANALYZER_DIR="$PROJECT_ROOT/tools/spec_analyzer"
SPEC_ANALYZER_VENV="$SPEC_ANALYZER_DIR/.venv"
SPEC_ANALYZER_PYTHON="$SPEC_ANALYZER_VENV/bin/python"
SPEC_ANALYZER_SERVER="$SPEC_ANALYZER_DIR/mcp_server.py"
INV_CHECKING_TOOL_DIR="$PROJECT_ROOT/tools/inv_checking_tool"
INV_CHECKING_TOOL_VENV="$INV_CHECKING_TOOL_DIR/.venv"
INV_CHECKING_TOOL_PYTHON="$INV_CHECKING_TOOL_VENV/bin/python"
INV_CHECKING_TOOL_SERVER="$INV_CHECKING_TOOL_DIR/mcp_server.py"
SKILLS_SOURCE="$PROJECT_ROOT/skills"
CODEX_PLUGIN_ROOT="$PROJECT_ROOT/.specular-codex"
# Match the launcher's --claude-alias contract exactly: NAME uses ~/.NAME.
CLAUDE_USER_CONFIG_DIR="$HOME/.${CLAUDE_ALIAS:-claude}"
COPILOT_USER_CONFIG_DIR="${COPILOT_HOME:-$HOME/.copilot}"

print_status "Project root: $PROJECT_ROOT"

# ─── Prerequisites ───────────────────────────────────────────────────────────

if ! command_exists python3; then
  print_error "Python 3 is required but not found"
  exit 1
fi
print_success "Python found: $(python3 --version 2>&1)"

if ! command_exists java; then
  print_error "Java is required but not found"
  exit 1
fi
print_success "Java found: $(java -version 2>&1 | head -n1)"

if ! command_exists pip3; then
  print_error "pip3 is required but not found"
  exit 1
fi
print_success "pip3 found"

# ─── TLA+ JARs ──────────────────────────────────────────────────────────────

mkdir -p "$PROJECT_ROOT/lib"

print_status "Setting up TLA+ jars..."

if [[ ! -f "$PROJECT_ROOT/lib/tla2tools.jar" ]]; then
  TLA_TOOLS_URL="https://github.com/tlaplus/tlaplus/releases/download/v1.8.0/tla2tools.jar"
  print_status "Downloading tla2tools.jar..."
  if command_exists wget; then
    wget -O "$PROJECT_ROOT/lib/tla2tools.jar" "$TLA_TOOLS_URL"
  elif command_exists curl; then
    curl -L -o "$PROJECT_ROOT/lib/tla2tools.jar" "$TLA_TOOLS_URL"
  else
    print_error "Need wget or curl to download tla2tools.jar"
    exit 1
  fi
  print_success "Downloaded tla2tools.jar"
else
  print_success "tla2tools.jar already exists"
fi

if [[ ! -f "$PROJECT_ROOT/lib/CommunityModules-deps.jar" ]]; then
  COMMUNITY_MODULES_URL="https://github.com/tlaplus/CommunityModules/releases/download/202505152026/CommunityModules-deps.jar"
  print_status "Downloading CommunityModules-deps.jar..."
  if command_exists wget; then
    wget -O "$PROJECT_ROOT/lib/CommunityModules-deps.jar" "$COMMUNITY_MODULES_URL"
  elif command_exists curl; then
    curl -L -o "$PROJECT_ROOT/lib/CommunityModules-deps.jar" "$COMMUNITY_MODULES_URL"
  else
    print_error "Need wget or curl to download CommunityModules-deps.jar"
    exit 1
  fi
  print_success "Downloaded CommunityModules-deps.jar"
else
  print_success "CommunityModules-deps.jar already exists"
fi

_tlc_out="$(java -cp "$PROJECT_ROOT/lib/tla2tools.jar" tlc2.TLC -help 2>&1 || true)"
if echo "$_tlc_out" | grep -q "TLA+"; then
  print_success "TLA+ tool invocation verified"
else
  print_warning "TLA+ verification command failed; check your Java/JAR setup"
fi

# ─── Python tool environments ────────────────────────────────────────────────

setup_python_tool_env \
  "trace debugger" \
  "$TRACE_DEBUGGER_DIR" \
  "$TRACE_DEBUGGER_VENV" \
  "$TRACE_DEBUGGER_PYTHON" \
  "$TRACE_DEBUGGER_DIR/requirements.txt"

build_cfa_jar "$PROJECT_ROOT" "$TOOLS_CFA_DIR"

setup_python_tool_env \
  "spec analyzer" \
  "$SPEC_ANALYZER_DIR" \
  "$SPEC_ANALYZER_VENV" \
  "$SPEC_ANALYZER_PYTHON" \
  "$SPEC_ANALYZER_DIR/requirements.txt"

setup_python_tool_env \
  "invariant checking tool" \
  "$INV_CHECKING_TOOL_DIR" \
  "$INV_CHECKING_TOOL_VENV" \
  "$INV_CHECKING_TOOL_PYTHON"

# Registered per CI invocation, not in the user's global Agent configuration.
setup_python_tool_env \
  "CI context control" \
  "$PROJECT_ROOT/tools/context_control" \
  "$PROJECT_ROOT/tools/context_control/.venv" \
  "$PROJECT_ROOT/tools/context_control/.venv/bin/python" \
  "$PROJECT_ROOT/tools/context_control/requirements.txt"

# ─── Skills directory check ──────────────────────────────────────────────────

# Registered per invocation for both ordinary and incremental runs.
setup_python_tool_env \
  "TLC task tools" \
  "$PROJECT_ROOT/tools/tlc_tools" \
  "$PROJECT_ROOT/tools/tlc_tools/.venv" \
  "$PROJECT_ROOT/tools/tlc_tools/.venv/bin/python" \
  "$PROJECT_ROOT/tools/tlc_tools/requirements.txt"

if [[ ! -d "$SKILLS_SOURCE" ]]; then
  print_error "Skills directory not found: $SKILLS_SOURCE"
  exit 1
fi

# ─── Agent setup (interactive) ───────────────────────────────────────────────

echo ""
print_status "Agent configuration"
echo ""

# MCP server list (name, python path, server path)
MCP_SERVERS=(
  "tracedebugger|$TRACE_DEBUGGER_PYTHON|$TRACE_DEBUGGER_SERVER"
  "spec_analyzer|$SPEC_ANALYZER_PYTHON|$SPEC_ANALYZER_SERVER"
  "inv_checking_tool|$INV_CHECKING_TOOL_PYTHON|$INV_CHECKING_TOOL_SERVER"
)

# --- Claude Code ---
echo -e "${BLUE}[1/3] Claude Code${NC}"
if ! command_exists claude; then
  print_status "Claude Code CLI not found on PATH; skipping."
elif ask_yn "Install Specular for Claude Code?"; then
  scope="$(ask_scope "Claude Code")"
  if [[ "$scope" == "global" ]]; then
    setup_skills "$CLAUDE_USER_CONFIG_DIR/skills" "$SKILLS_SOURCE"
    for entry in "${MCP_SERVERS[@]}"; do
      IFS='|' read -r mcp_name mcp_python mcp_server <<< "$entry"
      setup_claude_mcp "$PROJECT_ROOT" "$mcp_name" "$mcp_python" "$mcp_server" "user"
    done
  else
    setup_skills \
      "$PROJECT_ROOT/.claude/skills" \
      "$SKILLS_SOURCE" \
      --shadow-root "$CLAUDE_USER_CONFIG_DIR/skills"
    warn_local_skills_scope
    for entry in "${MCP_SERVERS[@]}"; do
      IFS='|' read -r mcp_name mcp_python mcp_server <<< "$entry"
      setup_claude_mcp "$PROJECT_ROOT" "$mcp_name" "$mcp_python" "$mcp_server" "project"
    done
  fi
else
  print_status "Skipped Claude Code."
fi
echo ""

# --- Codex ---
echo -e "${BLUE}[2/3] Codex${NC}"
if command_exists codex; then
  codex_install="$(ask_codex_install)"
else
  codex_install="missing"
fi
case "$codex_install" in
  separate)
    scope="$(ask_scope "Codex")"
    if [[ "$scope" == "global" ]]; then
      setup_skills "$HOME/.agents/skills" "$SKILLS_SOURCE" --legacy-root "$HOME/.codex/skills"
    else
      setup_skills "$PROJECT_ROOT/.agents/skills" "$SKILLS_SOURCE"
      warn_local_skills_scope
    fi
    for entry in "${MCP_SERVERS[@]}"; do
      IFS='|' read -r mcp_name mcp_python mcp_server <<< "$entry"
      setup_codex_mcp "$PROJECT_ROOT" "$mcp_name" "$mcp_python" "$mcp_server"
    done
    ;;
  plugin)
    print_warning "Codex does not currently support project-scoped plugin installation."
    if ask_yn "Continue with profile-wide Codex plugin installation?"; then
      setup_codex_plugin "$PROJECT_ROOT" "$CODEX_PLUGIN_ROOT"
    else
      print_status "Skipped Codex plugin installation."
      print_status "For project-local skills, rerun specular setup, choose 'y', then choose 'local'."
    fi
    ;;
  skip)
    print_status "Skipped Codex."
    ;;
  missing)
    print_status "Codex CLI not found on PATH; skipping."
    ;;
esac
echo ""

# --- Copilot CLI ---
echo -e "${BLUE}[3/3] GitHub Copilot CLI${NC}"
if ! command_exists copilot; then
  print_status "GitHub Copilot CLI not found on PATH; skipping."
elif ask_yn "Install Specular for GitHub Copilot CLI?"; then
  scope="$(ask_scope "Copilot CLI")"
  if [[ "$scope" == "global" ]]; then
    setup_skills \
      "$HOME/.agents/skills" \
      "$SKILLS_SOURCE" \
      --legacy-root "$HOME/.github/skills" \
      --shadow-root "$COPILOT_USER_CONFIG_DIR/skills"
  else
    setup_skills "$PROJECT_ROOT/.github/skills" "$SKILLS_SOURCE"
    warn_local_skills_scope
  fi
  setup_copilot_mcp_servers \
    "$COPILOT_USER_CONFIG_DIR" \
    "$PROJECT_ROOT" \
    "${MCP_SERVERS[@]}"
else
  print_status "Skipped Copilot CLI."
fi
echo ""

# ─── Done ────────────────────────────────────────────────────────────────────

for agent in opencode pi agy; do
  if command_exists "$agent" && ask_yn "Install Specular skills for $agent?"; then
    case "$agent" in
      opencode) setup_skills "${XDG_CONFIG_HOME:-$HOME/.config}/opencode/skills" "$SKILLS_SOURCE" ;;
      pi) setup_skills "${PI_CODING_AGENT_DIR:-$HOME/.pi/agent}/skills" "$SKILLS_SOURCE" ;;
      agy)
        setup_skills "$PROJECT_ROOT/.agents/skills" "$SKILLS_SOURCE"
        for entry in "${MCP_SERVERS[@]}"; do
          IFS='|' read -r mcp_name mcp_python mcp_server <<< "$entry"
          setup_agy_mcp "$PROJECT_ROOT" "$mcp_name" "$mcp_python" "$mcp_server"
        done
        ;;
    esac
  fi
done
# Pipeline prompts give Cursor the skill paths in this checkout. Installing the
# skills also serves interactive use, and ~/.cursor/skills takes precedence over
# same-named skills Cursor finds in ~/.claude/skills or ~/.agents/skills, which
# may belong to another checkout. Cursor has no `mcp add`; merge into its config.
if command_exists cursor-agent && ask_yn "Install Specular skills and MCP servers for Cursor CLI (~/.cursor)?"; then
  setup_skills "$HOME/.cursor/skills" "$SKILLS_SOURCE"
  for entry in "${MCP_SERVERS[@]}"; do
    IFS='|' read -r mcp_name mcp_python mcp_server <<< "$entry"
    set +e
    cursor_output="$(python3 -I "$SCRIPT_DIR/setup_cursor_mcp.py" \
      "$HOME/.cursor/mcp.json" "$mcp_name" "$PROJECT_ROOT" "$mcp_python" "$mcp_server" 2>&1)"
    cursor_rc=$?
    set -e
    if [[ $cursor_rc -eq 0 ]]; then
      print_success "$cursor_output"
    else
      print_warning "$cursor_output"
    fi
  done
fi
print_status "CI context tools are registered automatically for incremental runs."
print_status "TLC task tools are registered automatically for Specular runs."
if command_exists copilot && ! "$PROJECT_ROOT/tools/context_control/.venv/bin/python" -c 'import copilot' >/dev/null 2>&1; then
  print_warning "Copilot context compaction needs Python 3.11+; other CI functionality remains available."
fi

if [[ "$SKILL_SETUP_INCOMPLETE" == true ]]; then
  print_warning "Setup completed with an incomplete Specular skill installation."
  setup_rc=1
else
  print_success "Setup completed."
  setup_rc=0
fi
print_status "Trace debugger Python: $TRACE_DEBUGGER_PYTHON"
print_status "Trace debugger server: $TRACE_DEBUGGER_SERVER"
print_status "Spec analyzer Python: $SPEC_ANALYZER_PYTHON"
print_status "Spec analyzer server: $SPEC_ANALYZER_SERVER"
print_status "Invariant checking tool Python: $INV_CHECKING_TOOL_PYTHON"
print_status "Invariant checking tool server: $INV_CHECKING_TOOL_SERVER"
exit "$setup_rc"
__SPECULAR_FILE_END__
cat > 'scripts/infra/setup_codex_plugin.py' <<'__SPECULAR_FILE_END__'
#!/usr/bin/env python3
"""Generate and install the local Specular Codex plugin."""

from __future__ import annotations

import argparse
import json
import pathlib
import shutil
import subprocess

PLUGIN_NAME = "specular-codex"
PLUGIN_VERSION = "1.6.0"
MARKETPLACE_NAME = "specular"
LEGACY_MCP_NAMES = ("tracedebugger", "spec_analyzer", "inv_checking_tool")
# The plugin as installed before the Specular -> Specular rename.
PRE_RENAME_PLUGIN = "specula-codex"
PRE_RENAME_MARKETPLACE = "specula"


def build_plugin_manifest() -> dict:
    return {
        "name": PLUGIN_NAME,
        "version": PLUGIN_VERSION,
        "description": (
            "Specular TLA+ workflow skills and MCP tools for code analysis, "
            "spec generation, trace validation, and bug confirmation."
        ),
        "author": {
            "name": "Specular-org",
            "url": "https://github.com/specular-org/Specular",
        },
        "homepage": "https://github.com/specular-org/Specular",
        "repository": "https://github.com/specular-org/Specular",
        "license": "Apache-2.0",
        "keywords": [
            "tla",
            "formal-methods",
            "model-checking",
            "trace-validation",
            "bug-finding",
        ],
        "skills": "./skills/",
        "mcpServers": "./.mcp.json",
        "interface": {
            "displayName": "Specular",
            "shortDescription": "Run Specular's TLA+ bug-finding workflow from Codex.",
            "longDescription": (
                "Specular packages workflow skills and MCP tools for analyzing "
                "system implementations, generating TLA+ specifications, "
                "validating traces, running model checking, and confirming "
                "bugs in source code."
            ),
            "developerName": "Specular-org",
            "category": "Developer Tools",
            "capabilities": ["Interactive", "Read", "Write"],
            "websiteURL": "https://github.com/specular-org/Specular",
            "privacyPolicyURL": "https://github.com/specular-org/Specular",
            "termsOfServiceURL": "https://github.com/specular-org/Specular",
            "defaultPrompt": [
                "Run Specular code analysis on this repository.",
                "Generate TLA+ specs from this modeling brief.",
                "Validate this trace against the TLA+ spec.",
            ],
            "brandColor": "#2563EB",
            "screenshots": [],
        },
    }


def build_mcp_config(project_root: pathlib.Path) -> dict:
    servers = {
        "tracedebugger": (
            "tools/trace_debugger/.venv/bin/python",
            "tools/trace_debugger/mcp_server.py",
        ),
        "spec_analyzer": (
            "tools/spec_analyzer/.venv/bin/python",
            "tools/spec_analyzer/mcp_server.py",
        ),
        "inv_checking_tool": (
            "tools/inv_checking_tool/.venv/bin/python",
            "tools/inv_checking_tool/mcp_server.py",
        ),
    }

    return {
        "mcpServers": {
            name: {
                "command": str(project_root / python_path),
                "args": [str(project_root / server_path)],
                "env": {"SPECULAR_ROOT": str(project_root)},
            }
            for name, (python_path, server_path) in servers.items()
        }
    }


def build_marketplace_manifest() -> dict:
    return {
        "name": MARKETPLACE_NAME,
        "interface": {"displayName": "Specular"},
        "plugins": [
            {
                "name": PLUGIN_NAME,
                "source": {
                    "source": "local",
                    "path": f"./plugins/{PLUGIN_NAME}",
                },
                "policy": {
                    "installation": "AVAILABLE",
                    "authentication": "ON_INSTALL",
                },
                "category": "Developer Tools",
            }
        ],
    }


def write_json(path: pathlib.Path, value: dict) -> None:
    path.write_text(json.dumps(value, indent=2) + "\n")


def generate_plugin(project_root: pathlib.Path, plugin_root: pathlib.Path) -> None:
    skills_source = project_root / "skills"
    if not skills_source.is_dir():
        raise SystemExit(f"Skills directory not found: {skills_source}")

    if plugin_root.exists():
        shutil.rmtree(plugin_root)

    plugin_dir = plugin_root / "plugins" / PLUGIN_NAME
    (plugin_dir / ".codex-plugin").mkdir(parents=True)
    shutil.copytree(
        skills_source,
        plugin_dir / "skills",
        ignore=shutil.ignore_patterns("__pycache__", ".DS_Store"),
    )

    write_json(plugin_dir / ".codex-plugin" / "plugin.json", build_plugin_manifest())
    write_json(plugin_dir / ".mcp.json", build_mcp_config(project_root))

    marketplace_dir = plugin_root / ".agents" / "plugins"
    marketplace_dir.mkdir(parents=True)
    write_json(marketplace_dir / "marketplace.json", build_marketplace_manifest())


def run(command: list[str], *, check: bool = True, quiet: bool = False) -> subprocess.CompletedProcess:
    stdout = subprocess.DEVNULL if quiet else None
    stderr = subprocess.DEVNULL if quiet else None
    return subprocess.run(command, check=check, stdout=stdout, stderr=stderr)


def install_plugin(plugin_root: pathlib.Path) -> None:
    if shutil.which("codex") is None:
        raise SystemExit("codex is required to install the Specular Codex plugin")

    run(["codex", "plugin", "remove", f"{PRE_RENAME_PLUGIN}@{PRE_RENAME_MARKETPLACE}"], check=False, quiet=True)
    run(["codex", "plugin", "marketplace", "remove", PRE_RENAME_MARKETPLACE], check=False, quiet=True)
    run(["codex", "plugin", "marketplace", "remove", MARKETPLACE_NAME], check=False, quiet=True)
    run(["codex", "plugin", "marketplace", "add", str(plugin_root)])

    for mcp_name in LEGACY_MCP_NAMES:
        run(["codex", "mcp", "remove", mcp_name], check=False, quiet=True)

    run(["codex", "plugin", "add", f"{PLUGIN_NAME}@{MARKETPLACE_NAME}"])


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--project-root", required=True, type=pathlib.Path)
    parser.add_argument("--plugin-root", required=True, type=pathlib.Path)
    parser.add_argument(
        "--no-install",
        action="store_true",
        help="Generate plugin files without changing Codex configuration.",
    )
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    project_root = args.project_root.resolve()
    plugin_root = args.plugin_root.resolve()

    generate_plugin(project_root, plugin_root)
    if not args.no_install:
        install_plugin(plugin_root)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
__SPECULAR_FILE_END__
cat > 'scripts/infra/setup_cursor_mcp.py' <<'__SPECULAR_FILE_END__'
#!/usr/bin/env python3
"""Register Specular MCP servers in Cursor CLI's user configuration.

Cursor CLI has no `mcp add` command; it reads servers from ~/.cursor/mcp.json
(and a workspace's .cursor/mcp.json). This helper adds one stdio server entry
without disturbing anything else in the file:

  * an identical existing entry is left alone ("already configured");
  * a different entry under the same name, an unreadable/invalid file, or a
    symbolic link is never rewritten (the user resolves it);
  * otherwise the entry is added and the file replaced atomically.

Usage: setup_cursor_mcp.py CONFIG_FILE NAME PROJECT_ROOT PYTHON SERVER
Exit status: 0 configured or already configured, 3 left unchanged, 2 usage.
"""

from __future__ import annotations

import json
import os
import sys
import tempfile
from pathlib import Path

UNCHANGED = 3


def entry(project_root: str, python: str, server: str) -> dict[str, object]:
    return {"command": python, "args": [server], "env": {"SPECULAR_ROOT": project_root}}


def register(config: Path, name: str, wanted: dict[str, object]) -> tuple[int, str]:
    if config.is_symlink():
        return UNCHANGED, f"{config} is a symbolic link; add the '{name}' server manually"
    payload: object = {}
    if config.exists():
        try:
            payload = json.loads(config.read_text(encoding="utf-8"))
        except (OSError, UnicodeError, ValueError) as exc:
            return UNCHANGED, f"{config} could not be read as JSON ({exc}); it was left unchanged"
    if not isinstance(payload, dict) or not isinstance(payload.get("mcpServers", {}), dict):
        return UNCHANGED, f"{config} does not hold an mcpServers object; it was left unchanged"
    servers = payload.setdefault("mcpServers", {})
    if name in servers:
        if servers[name] == wanted:
            return 0, f"Cursor MCP already configured: {name}"
        return UNCHANGED, f"Cursor MCP '{name}' in {config} differs from Specular's and was left unchanged"
    servers[name] = wanted
    config.parent.mkdir(parents=True, exist_ok=True)
    fd, raw = tempfile.mkstemp(prefix=f".{config.name}.", dir=config.parent)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as stream:
            json.dump(payload, stream, indent=2)
            stream.write("\n")
        if config.exists():
            os.chmod(raw, config.stat().st_mode & 0o777)
        os.replace(raw, config)
    except BaseException:
        Path(raw).unlink(missing_ok=True)
        raise
    return 0, f"Cursor MCP configured: {name}"


def main(argv: list[str]) -> int:
    if len(argv) != 5:
        print(__doc__, file=sys.stderr)
        return 2
    config, name, project_root, python, server = argv
    wanted = entry(project_root, python, server)
    status, message = register(Path(config), name, wanted)
    print(message)
    if status == UNCHANGED:
        # Like the other agents' setup, show what to add by hand.
        print(f'  Add under "mcpServers" in {config}: {json.dumps({name: wanted})[1:-1]}')
    return status


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
__SPECULAR_FILE_END__
cat > 'scripts/infra/start_background.sh' <<'__SPECULAR_FILE_END__'
#!/bin/bash
################################################################################
# Background Model Check Wrapper
# Usage: ./start_background.sh [run_model_check.sh options]
# Example: ./start_background.sh -s MC.tla -c MC.cfg -d /path/to/spec
################################################################################

# Default to current directory if not specified
WORK_DIR=$(pwd)
LOG_FILE="nohup.out"

# Extract working directory if -d is passed (custom flag for this wrapper)
# We need to manually parse arguments to find -d or output override
ARGS=("$@")
PASSTHROUGH_ARGS=()

while [[ $# -gt 0 ]]; do
    key="$1"
    case $key in
        -d|--dir)
            WORK_DIR="$2"
            shift 2
            ;;
        -o|--output)
            LOG_FILE="$2"
            PASSTHROUGH_ARGS+=("$1" "$2")
            shift 2
            ;;
        *)
            PASSTHROUGH_ARGS+=("$1")
            shift
            ;;
    esac
done

# Resolve absolute path for script
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RUN_SCRIPT="$SCRIPT_DIR/run_model_check.sh"

if [ ! -d "$WORK_DIR" ]; then
    echo "Error: Directory $WORK_DIR does not exist."
    exit 1
fi

WORK_DIR="$(cd "$WORK_DIR" && pwd)"
if [[ "$LOG_FILE" = /* ]]; then
    LOG_PATH="$LOG_FILE"
else
    LOG_PATH="$WORK_DIR/$LOG_FILE"
fi

LOG_DIR="$(dirname "$LOG_PATH")"
if [ ! -d "$LOG_DIR" ]; then
    echo "Error: Log directory $LOG_DIR does not exist."
    exit 1
fi

echo "Starting model check in background..."
echo "Working Directory: $WORK_DIR"
echo "Log File:          $LOG_PATH"
echo "Arguments:         ${PASSTHROUGH_ARGS[*]}"

# Start the wrapper and wait only for its resource-admission handshake. This
# keeps the long TLC run in the background while returning an over-budget error
# (and the useful budget numbers) directly to the agent instead of burying it in
# the log after reporting a false-successful launch.
# We cd to WORK_DIR so relative paths for spec/config work.
cd "$WORK_DIR"
ADMISSION_DIR="$(mktemp -d "${TMPDIR:-/tmp}/specular-tlc-admission-XXXXXX")"
ADMISSION_FILE="$ADMISSION_DIR/status"
SPECULAR_TLC_ADMISSION_STATUS="$ADMISSION_FILE" \
    nohup "$RUN_SCRIPT" "${PASSTHROUGH_ARGS[@]}" > "$LOG_PATH" 2>&1 &
PID=$!
PID_FILE=""
REGISTRY_FILE=""
OWNER_REGISTRY_FILE=""
MANAGED=false

cancel_unmanaged_launch() {
    local rc="$1"
    trap - INT TERM HUP
    if [ "$MANAGED" != true ]; then
        kill "$PID" 2>/dev/null || true
        wait "$PID" 2>/dev/null || true
        [ -z "$PID_FILE" ] || rm -f "$PID_FILE"
        [ -z "$REGISTRY_FILE" ] || rm -f "$REGISTRY_FILE"
        [ -z "$OWNER_REGISTRY_FILE" ] || rm -f "$OWNER_REGISTRY_FILE"
    fi
    rm -rf "$ADMISSION_DIR"
    exit "$rc"
}
trap 'cancel_unmanaged_launch 130' INT
trap 'cancel_unmanaged_launch 143' TERM
trap 'cancel_unmanaged_launch 129' HUP

for _ in {1..300}; do
    if [ -s "$ADMISSION_FILE" ]; then
        break
    fi
    if ! kill -0 "$PID" 2>/dev/null; then
        wait "$PID" 2>/dev/null
        RC=$?
        [ "$RC" -ne 0 ] || RC=2
        echo "ERROR: model-check wrapper exited before resource admission (exit $RC)." >&2
        tail -n 20 "$LOG_PATH" >&2 2>/dev/null || true
        rm -rf "$ADMISSION_DIR"
        exit "$RC"
    fi
    sleep 0.1
done

if [ ! -s "$ADMISSION_FILE" ]; then
    echo "ERROR: timed out waiting for TLC resource admission; stopping process $PID." >&2
    kill "$PID" 2>/dev/null || true
    wait "$PID" 2>/dev/null || true
    rm -rf "$ADMISSION_DIR"
    exit 2
fi

ADMISSION_RESULT="$(sed -n '1p' "$ADMISSION_FILE")"
ADMISSION_OWNER="$(sed -n '2p' "$ADMISSION_FILE")"
tail -n +3 "$ADMISSION_FILE"
rm -rf "$ADMISSION_DIR"

if [ "$ADMISSION_RESULT" != "admitted" ]; then
    wait "$PID" 2>/dev/null
    RC=$?
    [ "$RC" -ne 0 ] || RC=2
    echo "ERROR: model check was not started." >&2
    exit "$RC"
fi
if ! [[ "$ADMISSION_OWNER" =~ ^[1-9][0-9]*$ ]]; then
    echo "ERROR: model-check wrapper returned an invalid TLC owner PID: '$ADMISSION_OWNER'." >&2
    kill "$PID" 2>/dev/null || true
    wait "$PID" 2>/dev/null || true
    exit 2
fi

# Give an immediately completing TLC a brief chance to be reaped, then avoid
# handing back a stale PID as a live background job.
sleep 0.05
PROCESS_STATE="$(ps -o stat= -p "$PID" 2>/dev/null || true)"
if ! kill -0 "$PID" 2>/dev/null || [[ "$PROCESS_STATE" = Z* ]]; then
    wait "$PID" 2>/dev/null
    RC=$?
    if [ "$RC" -eq 0 ]; then
        echo "✓ Model check completed successfully before background PID handoff."
        echo "  Log File: $LOG_PATH"
        exit 0
    fi
    echo "ERROR: model-check wrapper exited immediately after admission (exit $RC)." >&2
    tail -n 20 "$LOG_PATH" >&2 2>/dev/null || true
    exit "$RC"
fi

PID_FILE="$LOG_PATH.pid"
echo "$PID" > "$PID_FILE"

# A parallel confirmation worker deliberately narrows its stop-gate scan to the
# finding directory. Register managed jobs there as well as next to their logs,
# so an absolute/out-of-scope log path or a pruned TLC directory cannot hide a
# live process from the gate. Outside a Specular agent run the env var is absent
# and this helper keeps its historical standalone behaviour.
GATE_WORK_DIR="${SPECULAR_STOP_GATE_WORK_DIR:-${SPECULAR_WORK_DIR:-}}"
if [[ -n "$GATE_WORK_DIR" ]]; then
    REGISTRY_DIR="$GATE_WORK_DIR/.stop-gate/background-pids"
    REGISTRY_TMP="$REGISTRY_DIR/.${PID}.$$.tmp"
    OWNER_REGISTRY_TMP="$REGISTRY_DIR/.${ADMISSION_OWNER}.$$.tmp"
    REGISTRY_FILE="$REGISTRY_DIR/${PID}.pid"
    OWNER_REGISTRY_FILE="$REGISTRY_DIR/${ADMISSION_OWNER}.pid"
    if mkdir -p "$REGISTRY_DIR" \
        && printf '%s\n%s\n' "$PID" "$PID_FILE" > "$REGISTRY_TMP" \
        && mv -f "$REGISTRY_TMP" "$REGISTRY_FILE" \
        && printf '%s\n%s\n' "$ADMISSION_OWNER" "$PID_FILE" > "$OWNER_REGISTRY_TMP" \
        && mv -f "$OWNER_REGISTRY_TMP" "$OWNER_REGISTRY_FILE"; then
        echo "  Gate registry: $REGISTRY_FILE"
        echo "  TLC registry:  $OWNER_REGISTRY_FILE"
    else
        rm -f "$REGISTRY_TMP" "$OWNER_REGISTRY_TMP" "$REGISTRY_FILE" "$OWNER_REGISTRY_FILE" 2>/dev/null || true
        echo "ERROR: could not register PID with the Specular stop gate; stopping untracked job $PID" >&2
        kill "$PID" 2>/dev/null || true
        wait "$PID" 2>/dev/null || true
        rm -f "$PID_FILE"
        exit 1
    fi
fi

MANAGED=true
trap - INT TERM HUP

echo ""
echo "✓ Process started! PID: $PID"
echo "  TLC owner:   $ADMISSION_OWNER"
echo "  PID file:    $PID_FILE"
echo "  Wait:        $SCRIPT_DIR/wait_for_pid.sh --pid-file $PID_FILE --timeout 1h --log $LOG_PATH"
echo "  Monitor:     tail -f $LOG_PATH"
echo "  Stop:        kill $PID"
__SPECULAR_FILE_END__
cat > 'scripts/infra/wait_for_pid.sh' <<'__SPECULAR_FILE_END__'
#!/usr/bin/env bash
################################################################################
# wait_for_pid.sh — wait for any backgrounded long-running job to exit.
#
# Works for any subprocess that wrote a PID file, including TLC launched
# via start_background.sh, `cargo test`/`cargo build`, `make`, language
# test harnesses, etc.
#
# Blocks on the PID itself via `tail --pid`, so any kind of exit (natural,
# SIGTERM, SIGKILL, OOM) unblocks it. An outer timeout bounds the wait as
# a backstop. Use this instead of marker-based polling — a subprocess that
# is signaled never writes its natural-termination marker.
#
# Usage:
#   wait_for_pid.sh --pid-file PATH [--timeout DUR] [--log PATH] [--quiet]
#   wait_for_pid.sh --pid PID       [--timeout DUR] [--log PATH] [--quiet]
#
# Args:
#   --pid-file PATH   File containing the PID written by start_background.sh
#   --pid PID         PID to wait on (alternative to --pid-file)
#   --timeout DUR     Outer wait cap. `timeout(1)` syntax: 90s, 30m, 1h, 4h.
#                     Default: 1h. Pass "none" to wait indefinitely.
#   --log PATH        Optional log file; printed-summary lines come from here.
#   --quiet           Suppress the post-mortem summary scan.
#
# Exit codes:
#   0   process exited (naturally OR via signal) within the timeout
#   124 outer timeout fired before the process exited (process still alive)
#   2   bad usage / missing PID file
#   3   PID file present but process not running at start (already gone)
################################################################################

set -uo pipefail

PID=""
PID_FILE=""
TIMEOUT_DUR="1h"
LOG_FILE=""
QUIET=0

usage() {
    sed -n '3,30p' "$0"
    exit 2
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --pid)      PID="$2"; shift 2 ;;
        --pid-file) PID_FILE="$2"; shift 2 ;;
        --timeout)  TIMEOUT_DUR="$2"; shift 2 ;;
        --log)      LOG_FILE="$2"; shift 2 ;;
        --quiet)    QUIET=1; shift ;;
        -h|--help)  usage ;;
        *) echo "wait_for_pid.sh: unknown arg: $1" >&2; usage ;;
    esac
done

if [[ -z "$PID" && -z "$PID_FILE" ]]; then
    echo "wait_for_pid.sh: must pass --pid or --pid-file" >&2
    exit 2
fi

if [[ -n "$PID_FILE" ]]; then
    if [[ ! -f "$PID_FILE" ]]; then
        echo "wait_for_pid.sh: pid-file not found: $PID_FILE" >&2
        exit 2
    fi
    PID=$(cat "$PID_FILE" | tr -d '[:space:]')
fi

if ! [[ "$PID" =~ ^[0-9]+$ ]]; then
    echo "wait_for_pid.sh: invalid pid: '$PID'" >&2
    exit 2
fi

summarize_log() {
    local log="$1"
    echo ""
    echo "--- log summary ($log) ---"
    # Recognize TLC termination markers and common failure modes. Add lines
    # here as new markers show up; this is the post-mortem hint, not the
    # wait condition.
    if grep -qE "Finished in" "$log" 2>/dev/null; then
        grep -E "Finished in|states generated|distinct states|fingerprint" "$log" | tail -8
    elif grep -qE "Invariant .* is violated" "$log" 2>/dev/null; then
        echo "RESULT: invariant violated"
        grep -E "Invariant .* is violated|Error: " "$log" | head -4
    elif grep -qiE "out of memory|OutOfMemoryError|java.lang.OutOfMemory" "$log" 2>/dev/null; then
        echo "RESULT: out-of-memory"
        grep -iE "out of memory|OutOfMemoryError" "$log" | head -2
    elif grep -qiE "killed|terminated|signal" "$log" 2>/dev/null; then
        echo "RESULT: signaled (likely TLC's own -t budget, or external kill)"
        tail -4 "$log"
    elif grep -qE "Error|Exception" "$log" 2>/dev/null; then
        echo "RESULT: errored"
        grep -E "Error|Exception" "$log" | head -4
    else
        echo "RESULT: exited without recognized marker (tail follows)"
        tail -6 "$log"
    fi
    echo "--- end summary ---"
}

if ! kill -0 "$PID" 2>/dev/null; then
    echo "wait_for_pid.sh: pid $PID not running at start (already exited)"
    [[ $QUIET -eq 0 && -n "$LOG_FILE" && -f "$LOG_FILE" ]] && summarize_log "$LOG_FILE"
    exit 3
fi

START_TS=$(date +%s)
echo "wait_for_pid.sh: waiting on pid $PID (timeout=$TIMEOUT_DUR)"

if [[ "$TIMEOUT_DUR" == "none" ]]; then
    tail --pid="$PID" -f /dev/null
    RC=0
else
    timeout "$TIMEOUT_DUR" tail --pid="$PID" -f /dev/null
    RC=$?
fi

ELAPSED=$(( $(date +%s) - START_TS ))

if [[ $RC -eq 124 ]]; then
    echo "wait_for_pid.sh: OUTER TIMEOUT after ${ELAPSED}s (timeout=$TIMEOUT_DUR); pid $PID still alive"
    [[ $QUIET -eq 0 && -n "$LOG_FILE" && -f "$LOG_FILE" ]] && summarize_log "$LOG_FILE"
    exit 124
fi

# tail exited because the process died. Distinguish natural vs signal by
# checking the kernel's exit info; without parent rights we can't reap it,
# so just observe that it's gone.
if kill -0 "$PID" 2>/dev/null; then
    # Shouldn't happen — tail --pid returned but pid still alive.
    echo "wait_for_pid.sh: tail returned $RC but pid $PID still alive; treating as error"
    exit 1
fi

echo "wait_for_pid.sh: pid $PID exited after ${ELAPSED}s"
[[ $QUIET -eq 0 && -n "$LOG_FILE" && -f "$LOG_FILE" ]] && summarize_log "$LOG_FILE"
exit 0
__SPECULAR_FILE_END__
cat > 'scripts/infra/watchdog_stuck_loops.sh' <<'__SPECULAR_FILE_END__'
#!/usr/bin/env bash
#
# Watchdog: kill stuck `until grep ... ; sleep` wait-loops left by claude
# agents after TLC dies silently.
#
# Detection: a case's .specular-output/ has no file write in N minutes,
#            AND there are sleeping bash subshells under claude that match
#            the wait-loop cmdline pattern.
# Action:    SIGTERM the matching bash subshells (NOT claude itself).
#            claude receives SIGCHLD, tool call returns failure, agent
#            decides next step (typically moves to next phase).
#
# Usage:
#   nohup bash scripts/infra/watchdog_stuck_loops.sh \
#     --threshold 60 --interval 600 --case-pattern "_2" \
#     > logs/watchdog.log 2>&1 &

set -uo pipefail

THRESHOLD_MIN=60        # idle minutes before considered stuck
INTERVAL_SEC=600        # check every N seconds
CASE_PATTERN="_2"       # only watch cases matching this glob suffix (case-studies/ and runs/)
# Repo root, derived from this script's location (scripts/infra/). Override with
# $SPECULAR_ROOT if the script is run from a copy outside the tree.
SPECULAR_ROOT="${SPECULAR_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}"

while [[ $# -gt 0 ]]; do
    case "$1" in
        --threshold) THRESHOLD_MIN="$2"; shift 2 ;;
        --interval)  INTERVAL_SEC="$2";  shift 2 ;;
        --case-pattern) CASE_PATTERN="$2"; shift 2 ;;
        *) echo "Unknown: $1" >&2; exit 1 ;;
    esac
done

log() { echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*"; }

# Find bash subshells matching wait-loop pattern under given PID, recursively
find_stuck_bashes() {
    local parent_pid="$1"
    # Get claude PID (child of wrapper bash)
    local claude_pid
    claude_pid=$(pgrep -P "$parent_pid" 2>/dev/null | head -1)
    [[ -z "$claude_pid" ]] && return

    # Get bash subshells under claude
    local bpid cmdline
    for bpid in $(pgrep -P "$claude_pid" 2>/dev/null); do
        # Only bash processes
        [[ "$(cat /proc/$bpid/comm 2>/dev/null)" == "bash" ]] || continue
        cmdline=$(tr '\0' ' ' < "/proc/$bpid/cmdline" 2>/dev/null)
        # Wait-loop signature: 'until' or 'while' with 'sleep' in body
        if echo "$cmdline" | grep -qE "until[[:space:]].+do.*sleep|while[[:space:]].+do.*sleep|sleep[[:space:]]+[0-9]+;[[:space:]]*done"; then
            echo "$bpid"
        fi
    done
}

check_case() {
    local case_dir="$1"
    local case_name
    case_name=$(basename "$case_dir")
    local outdir="$case_dir/.specular-output"

    [[ -d "$outdir" ]] || return
    [[ -f "$outdir/pipeline-summary.md" ]] && return       # done (legacy layout)
    [[ -f "$case_dir/../pipeline-summary.md" ]] && return  # done (isolated: summary at run root)

    # Find latest mtime of any file under outdir
    local latest_mtime
    latest_mtime=$(find "$outdir" -type f -printf '%T@\n' 2>/dev/null | sort -n | tail -1)
    [[ -z "$latest_mtime" ]] && return

    local now idle_sec
    now=$(date +%s)
    idle_sec=$(awk -v n=$now -v l=$latest_mtime 'BEGIN{printf "%d", int(n-l)}')

    (( idle_sec < THRESHOLD_MIN * 60 )) && return    # still active

    # Find currently-active phase's wrapper PID
    local wrapper_pid="" pid_path
    for phase in bug-confirmation spec-validation harness-gen spec-gen agent; do
        pid_path="$outdir/${phase}.pid"
        if [[ -f "$pid_path" ]]; then
            local pid
            pid=$(cat "$pid_path" 2>/dev/null)
            if [[ -n "$pid" ]] && ps -p "$pid" > /dev/null 2>&1; then
                wrapper_pid="$pid"
                break
            fi
        fi
    done
    [[ -z "$wrapper_pid" ]] && return

    # Find stuck bash subshells
    local stuck_bashes
    stuck_bashes=$(find_stuck_bashes "$wrapper_pid")
    if [[ -z "$stuck_bashes" ]]; then
        log "$case_name: idle ${idle_sec}s but no stuck wait-loop pattern detected (might be busy via other tools)"
        return
    fi

    local count
    count=$(echo "$stuck_bashes" | wc -w)
    log "$case_name: STUCK detected (idle ${idle_sec}s, $count wait-loop bash). Killing: $stuck_bashes"
    for bpid in $stuck_bashes; do
        kill -TERM "$bpid" 2>/dev/null && log "  killed bash $bpid"
    done
}

log "Watchdog started: threshold=${THRESHOLD_MIN}min, interval=${INTERVAL_SEC}s, pattern=*${CASE_PATTERN}"

while true; do
    # legacy layout: case-studies/<name>/.specular-output
    for case_dir in "$SPECULAR_ROOT"/case-studies/*${CASE_PATTERN}/; do
        [[ -d "$case_dir" ]] || continue
        check_case "$case_dir"
    done
    # isolated layout (now the default): runs/<run-id>/<name>/.specular-output
    for case_dir in "$SPECULAR_ROOT"/runs/*/*${CASE_PATTERN}/; do
        [[ -d "$case_dir" ]] || continue
        [[ "$case_dir" == */runs/latest/* ]] && continue   # symlink to newest run — skip the duplicate
        check_case "$case_dir"
    done
    sleep "$INTERVAL_SEC"
done
__SPECULAR_FILE_END__
cat > 'scripts/launch/adapters/agy.sh' <<'__SPECULAR_FILE_END__'
#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR="$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec python3 "$SCRIPT_DIR/../../../src/specular/adapters/agy.py" "$@"
__SPECULAR_FILE_END__
cat > 'scripts/launch/adapters/claude-code.sh' <<'__SPECULAR_FILE_END__'
#!/usr/bin/env bash
# Adapter: claude-code
# Capabilities: max-turns, mcp, auto-approve, background, stop-gate
#
# Thin shim → Python port (src/specular/adapters/claude_code.py). Forwards args
# verbatim; exit code (incl. 75 on rate limit) propagates via exec. Behavior
# pinned by tests/unit/adapters/test_claude_code.py. Original bash impl is in git history.
#
# Invoked by file path, NOT `python3 -m specular...`: -m would require exporting
# PYTHONPATH=src, which the spawned claude session inherits (every python the
# agent then runs inside the target repo would resolve `import specular` — and
# anything else under src/ — to this repo first), and -m puts the caller's CWD
# ahead of stdlib on sys.path (the pipeline runs from the analyzed repo, so a
# top-level json.py there would shadow `import json` inside the adapter). Path
# invocation pins sys.path[0] to the adapter's own directory and touches no env.
# Stdlib-only; runs under any python3 >= 3.10 (PEP 604 unions), no install or
# active venv needed.
set -euo pipefail
SCRIPT_DIR="$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec python3 "$SCRIPT_DIR/../../../src/specular/adapters/claude_code.py" "$@"
__SPECULAR_FILE_END__
cat > 'scripts/launch/adapters/codex.sh' <<'__SPECULAR_FILE_END__'
#!/usr/bin/env bash
# Adapter: codex
# Capabilities: max-turns, model-select, effort-select, auto-approve, background, stop-gate, resume
#
# Unified interface for invoking Codex CLI.
#
# Usage:
#   scripts/launch/adapters/codex.sh [options]
#
# Options:
#   --prompt "..."         Task prompt (mutually exclusive with --prompt-file)
#   --prompt-file file.md  Read prompt from file (mutually exclusive with --prompt)
#   --max-turns N          Max iterations, 0=unlimited (required) (Not currently supported with Codex, https://github.com/openai/codex/issues/12336)
#   --log output.log       Log file path (required)
#   --background           Run in background, print PID to stdout (default: foreground)
#   --claude-alias NAME    Accepted for launcher compatibility; ignored.
#   --model NAME           Model to use; passed to codex as -m. Env: CODEX_MODEL.
#                          Empty -> codex config.toml default.
#   --effort LEVEL         Reasoning effort (e.g. minimal|low|medium|high|ultra);
#                          passed as -c model_reasoning_effort. Env: CODEX_EFFORT.
#                          Empty -> codex config.toml default.
#   --codex-profile NAME   Codex config profile; passed as -p. The file
#                          $CODEX_HOME/NAME.config.toml must exist (Codex itself
#                          silently ignores a missing one). No env fallback.
#   --resume-state PATH    Persist the exact Codex session ID and resume it when
#                          the state already contains one. Never selects --last.
#   --system-prompt-file F Pass F's text as Codex developer_instructions (skipped
#                          when config.toml sets its own developer_instructions).
#   --help                 Show this help

set -euo pipefail

PROMPT=""
PROMPT_FILE=""
MAX_TURNS=""
LOG_FILE=""
BACKGROUND=false
CLAUDE_ALIAS=""
RESUME_STATE=""
RESUME_STATE_SET=false
CODEX_PROFILE=""
CODEX_PROFILE_SET=false
system_prompt_file=""
system_prompt_file_set=false
# Read adapter-specific environment defaults before parsing so an explicit
# empty flag can still win and clear them.
EFFORT="${CODEX_EFFORT:-}"
MODEL="${CODEX_MODEL:-}"
POLICY_BLOCKED_RC=76  # Keep in sync with src/specular/adapters/utils/policy.py.
PLAIN_POLICY_DIAGNOSTIC_RC=77  # Internal event-stream candidate; never returned to the runner.
TRANSIENT_FAILURE_RC=74  # Keep in sync with src/specular/adapters/utils/transient.py.
AUTH_REFRESH_FAILURE_RC=72  # Keep in sync with src/specular/adapters/utils/transient.py.
PLAIN_TRANSIENT_DIAGNOSTIC_RC=78  # Internal event-stream candidate; never returned to the runner.
RESUME_STATE_FAILURE_RC=79  # Internal event-stream integrity failure; never returned to the runner.

for arg in "$@"; do
  case "$arg" in
    --prompt=*)      PROMPT="${arg#*=}" ;;
    --prompt-file=*) PROMPT_FILE="${arg#*=}" ;;
    --max-turns=*)   MAX_TURNS="${arg#*=}" ;;
    --log=*)         LOG_FILE="${arg#*=}" ;;
    --background)    BACKGROUND=true ;;
    --claude-alias=*) CLAUDE_ALIAS="${arg#*=}" ;;
    --effort=*)      EFFORT="${arg#*=}" ;;
    --model=*)       MODEL="${arg#*=}" ;;
    --codex-profile=*) CODEX_PROFILE="${arg#*=}"; CODEX_PROFILE_SET=true ;;
    --resume-state=*) RESUME_STATE="${arg#*=}"; RESUME_STATE_SET=true ;;
    --system-prompt-file=*) system_prompt_file="${arg#*=}"; system_prompt_file_set=true ;;
    --help|-h)
      sed -n '2,/^$/{ s/^# //; s/^#//; p }' "$0"
      exit 0
      ;;
    *) echo "codex adapter: unknown option: $arg" >&2; exit 1 ;;
  esac
done

# The resolved values are carried by argv below.  Do not leak the wrapper's
# fallback variables into Codex itself: an explicit `--model=` / `--effort=`
# must genuinely return to config.toml defaults.
unset CODEX_MODEL CODEX_EFFORT
unset SPECULAR_RESUME_STATE SPECULAR_RESUME_MODEL SPECULAR_RESUME_EFFORT

# ── Validate arguments ──

if [[ -n "$PROMPT" && -n "$PROMPT_FILE" ]]; then
  echo "codex adapter: --prompt and --prompt-file are mutually exclusive" >&2
  exit 1
fi

if [[ -z "$PROMPT" && -z "$PROMPT_FILE" ]]; then
  echo "codex adapter: one of --prompt or --prompt-file is required" >&2
  exit 1
fi

if [[ -z "$MAX_TURNS" ]]; then
  echo "codex adapter: --max-turns is required" >&2
  exit 1
fi

if [[ -z "$LOG_FILE" ]]; then
  echo "codex adapter: --log is required" >&2
  exit 1
fi

if [[ "$RESUME_STATE_SET" == true && -z "$RESUME_STATE" ]]; then
  echo "codex adapter: --resume-state requires a path" >&2
  exit 1
fi

if [[ -n "$RESUME_STATE" && -d "$RESUME_STATE" ]]; then
  echo "codex adapter: --resume-state must be a file path: $RESUME_STATE" >&2
  exit 1
fi

if [[ "$system_prompt_file_set" == true && -z "$system_prompt_file" ]]; then
  echo "codex adapter: --system-prompt-file requires a path" >&2
  exit 1
fi

if [[ -n "$system_prompt_file" && ! -f "$system_prompt_file" ]]; then
  echo "codex adapter: system prompt file not found: $system_prompt_file" >&2
  exit 1
fi

if [[ "$CODEX_PROFILE_SET" == true ]]; then
  if [[ -z "$CODEX_PROFILE" || "$CODEX_PROFILE" == */* || "$CODEX_PROFILE" == "." || "$CODEX_PROFILE" == ".." ]]; then
    echo "codex adapter: --codex-profile requires a profile name" >&2
    exit 1
  fi
  # Codex falls back to the base config when the profile file is missing, which
  # would silently run the wrong model/provider.
  codex_profile_file="${CODEX_HOME:-$HOME/.codex}/$CODEX_PROFILE.config.toml"
  if [[ ! -f "$codex_profile_file" ]]; then
    echo "codex adapter: Codex profile file not found: $codex_profile_file" >&2
    exit 1
  fi
fi

# ── Resolve prompt ──

if [[ -n "$PROMPT_FILE" ]]; then
  if [[ ! -f "$PROMPT_FILE" ]]; then
    echo "codex adapter: prompt file not found: $PROMPT_FILE" >&2
    exit 1
  fi
  PROMPT="$(cat "$PROMPT_FILE")"
fi

ADAPTER_DIR="$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SPECULAR_SRC="$ADAPTER_DIR/../../../src"
RESUME_CWD="$(pwd -P)"
RESUME_SESSION_ID=""

read_resume_session_id() {
  local -a profile_arg=()
  [[ -n "$CODEX_PROFILE" ]] && profile_arg=("$CODEX_PROFILE")
  python3 -I "$SPECULAR_SRC/specular/adapters/utils/resume.py" read \
    "$RESUME_STATE" codex "$RESUME_CWD" "$MODEL" "$EFFORT" ${profile_arg[@]+"${profile_arg[@]}"}
}

if [[ -n "$RESUME_STATE" ]]; then
  if ! RESUME_SESSION_ID="$(read_resume_session_id)"; then
    echo "codex adapter: invalid or incompatible resume state: $RESUME_STATE" >&2
    exit 1
  fi
fi

# ── Run ──
#
# Note: Codex CLI currently does not expose a direct --max-turns flag for `exec`.
# We keep this option for adapter parity and rely on Codex defaults when running.

write_usage_file() {
  local log_file="$1"
  local exact_session_id="$2"
  local sessions_dir="${CODEX_HOME:-$HOME/.codex}/sessions"
  local usage_file="${log_file%.log}.usage.json"
  local write_rc=0

  if [[ -n "$RESUME_STATE" ]]; then
    if ! exact_session_id="$(read_resume_session_id)"; then
      return 1
    fi
  fi

  python3 - <<'PY' "$usage_file" "$exact_session_id"
import json
import sys

with open(sys.argv[1], "w") as f:
    json.dump(
        {
            "agent": "codex",
            "session_id": sys.argv[2] or None,
            "session_file": None,
            "total_cost_usd": None,
            "usage": {},
        },
        f,
        indent=2,
    )
    f.write("\n")
PY
  write_rc=$?
  if (( write_rc != 0 )); then
    return "$write_rc"
  fi

  if [[ -z "$exact_session_id" ]]; then
    echo "codex adapter: usage unavailable: exact thread.started ID was not captured" >&2
    return 0
  fi

  if [[ ! -d "$sessions_dir" ]]; then
    echo "codex adapter: usage unavailable: sessions directory not found: $sessions_dir" >&2
    return 0
  fi

  local session_path=""
  # Every run is keyed exclusively by the documented thread.started ID from
  # this Codex stream. Never guess with timestamps (or `--last`): another
  # concurrent Codex process may be creating or resuming a rollout.
  session_path="$(python3 - "$sessions_dir" "$exact_session_id" <<'PY'
import json
from pathlib import Path
import sys

sessions_dir = Path(sys.argv[1])
session_id = sys.argv[2]

# Normal Codex rollout filenames end in the thread UUID, which is both exact
# and cheap to locate. Fall back to the first session_meta record for layouts
# whose filename does not expose the ID.
for path in sorted(sessions_dir.rglob("rollout-*.jsonl")):
    if path.is_file() and path.name.endswith(f"-{session_id}.jsonl"):
        print(path)
        raise SystemExit(0)

for path in sorted(sessions_dir.rglob("rollout-*.jsonl")):
    try:
        with path.open(encoding="utf-8") as stream:
            first = json.loads(stream.readline())
    except (OSError, UnicodeError, json.JSONDecodeError):
        continue
    if first.get("type") != "session_meta":
        continue
    payload = first.get("payload")
    if isinstance(payload, dict) and payload.get("id") == session_id:
        print(path)
        raise SystemExit(0)
PY
  )"

  if [[ -z "$session_path" ]]; then
    echo "codex adapter: usage unavailable: session $exact_session_id was not found" >&2
    return 0
  fi

  local session_file
  session_file="$(basename "$session_path" .jsonl)"

  local ccusage_output=""
  if command -v npx >/dev/null 2>&1; then
    if ! ccusage_output="$(
      npx --yes ccusage@20.0.19 codex session --json 2>/dev/null \
      | python3 -c '
import json
import math
from pathlib import Path
import sys

root_session_file = sys.argv[1]
exact_session_id = sys.argv[2]
sessions_dir = Path(sys.argv[3])

try:
    data = json.load(sys.stdin)
except Exception:
    sys.exit(1)

parents = {}
files_by_id = {}
for path in sorted(sessions_dir.rglob("rollout-*.jsonl")):
    try:
        if not path.is_file():
            continue
        with path.open(encoding="utf-8") as stream:
            first = json.loads(stream.readline())
    except (OSError, UnicodeError, json.JSONDecodeError):
        continue
    if first.get("type") != "session_meta":
        continue
    payload = first.get("payload")
    if not isinstance(payload, dict):
        continue
    session_id = payload.get("id") or payload.get("session_id")
    if not isinstance(session_id, str) or not session_id:
        continue
    files_by_id[session_id] = path.stem
    parent_id = payload.get("parent_thread_id")
    source = payload.get("source")
    subagent = source.get("subagent") if isinstance(source, dict) else None
    if parent_id is None and isinstance(subagent, dict):
        thread_spawn = subagent.get("thread_spawn")
        if isinstance(thread_spawn, dict):
            parent_id = thread_spawn.get("parent_thread_id")
        if parent_id is None:
            parent_id = payload.get("forked_from_id")
    if isinstance(parent_id, str) and parent_id:
        parents[session_id] = parent_id

included_ids = {exact_session_id}
changed = True
while changed:
    changed = False
    for child_id, parent_id in parents.items():
        if parent_id in included_ids and child_id not in included_ids:
            included_ids.add(child_id)
            changed = True

target_files = {root_session_file}
target_files.update(files_by_id[session_id] for session_id in included_ids if session_id in files_by_id)

sessions = data.get("sessions")
if not isinstance(sessions, list):
    sys.exit(1)
rows_by_file = {}
for session in sessions:
    if not isinstance(session, dict):
        sys.exit(1)
    session_file = session.get("sessionFile")
    if not isinstance(session_file, str) or not session_file:
        continue
    if session_file in rows_by_file:
        sys.exit(1)
    rows_by_file[session_file] = session

root = rows_by_file.get(root_session_file)
if root is None:
    sys.exit(1)
# ccusage omits descendants with no incremental billable events, including
# fully deduplicated fork history. Those sessions contribute zero usage.
selected = [rows_by_file[name] for name in sorted(target_files) if name in rows_by_file]

def token_total(key, legacy_key=None, default=None):
    total = 0
    for row in selected:
        value = row.get(key)
        if value is None and legacy_key is not None:
            value = row.get(legacy_key)
        if value is None and default is not None:
            value = default
        if (
            isinstance(value, bool)
            or not isinstance(value, (int, float))
            or not math.isfinite(value)
            or value < 0
            or (isinstance(value, float) and not value.is_integer())
        ):
            raise ValueError(key)
        total += int(value)
    return total

costs = []
for row in selected:
    cost = row.get("costUSD")
    if isinstance(cost, bool) or not isinstance(cost, (int, float)) or not math.isfinite(cost) or cost < 0:
        sys.exit(1)
    costs.append(float(cost))

try:
    usage = {
        "input_tokens": token_total("inputTokens"),
        "cached_input_tokens": token_total("cacheReadTokens", "cachedInputTokens"),
        "cache_write_input_tokens": token_total("cacheCreationTokens", default=0),
        "output_tokens": token_total("outputTokens"),
        "reasoning_output_tokens": token_total("reasoningOutputTokens"),
        "total_tokens": token_total("totalTokens"),
    }
except ValueError:
    sys.exit(1)

json.dump(
    {
        "agent": "codex",
        "session_id": exact_session_id,
        "session_file": root_session_file,
        "total_cost_usd": math.fsum(costs),
        "usage": usage,
    },
    sys.stdout,
    indent=2,
)
print()
' "$session_file" "$exact_session_id" "$sessions_dir"
    )"; then
      ccusage_output=""
      echo "codex adapter: usage unavailable for session $exact_session_id" >&2
    fi
  else
    echo "codex adapter: usage unavailable: npx was not found" >&2
  fi

  if [[ -n "$ccusage_output" ]]; then
    printf '%s' "$ccusage_output" > "$usage_file"
    write_rc=$?
    return "$write_rc"
  fi

  python3 - <<'PY' "$usage_file" "$exact_session_id" "$session_file"
import json
import sys

with open(sys.argv[1], "w") as f:
    json.dump(
        {
            "agent": "codex",
            "session_id": sys.argv[2],
            "session_file": sys.argv[3],
            "total_cost_usd": None,
            "usage": {},
        },
        f,
        indent=2,
    )
    f.write("\n")
PY
  write_rc=$?
  return "$write_rc"
}

run_codex() {
  local log_file="$1"
  local last_message_file="${log_file%.log}.last-message.txt"
  local activity_log="${SPECULAR_ACTIVITY_LOG:-/dev/null}"
  local session_id_file=""
  local adapter_dir
  local specular_src
  adapter_dir="$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  specular_src="$adapter_dir/../../../src"
  # ── Optional outer srt sandbox (M1.3) ──
  # Opt-in via SPECULAR_SANDBOX=on; additive — off/unset leaves the codex argv
  # byte-for-byte. One outer layer wraps codex and every descendant (TLC/MCP/
  # build); the inner --dangerously-bypass-approvals-and-sandbox stays (YOLO,
  # no nested second sandbox). Backend path repo-relative, overridable.
  local -a cmd=()
  if [[ "${SPECULAR_SANDBOX:-}" == "on" ]]; then
    local backend
    backend="${SPECULAR_SANDBOX_BACKEND:-$adapter_dir/../sandbox/backend.mjs}"
    cmd+=(node "$backend" --workspace "${SPECULAR_WORK_DIR:-$PWD}")
    [[ -n "${SPECULAR_SANDBOX_CONFIG:-}" ]] && cmd+=(--config "$SPECULAR_SANDBOX_CONFIG")
    cmd+=(--)
  fi
  local code_mode_enabled=""
  if [[ -n "${SPECULAR_TLC_TOOL_CODEX:-}" ]]; then
    # A nested override replaces boolean code_mode=true with a table. Preserve
    # Codex's resolved feature state in the same environment as the session.
    # cmd is empty unless sandboxed; bash < 4.4 (macOS /bin/bash) treats an
    # empty "${cmd[@]}" as unbound under `set -u`.
    if ! code_mode_enabled="$(${cmd[@]+"${cmd[@]}"} codex features list </dev/null | awk '$1 == "code_mode" {print $NF}')"; then
      echo "codex adapter: could not read the configured Code Mode state" >&2
      return 1
    fi
    case "$code_mode_enabled" in
      true|false) ;;
      *) echo "codex adapter: Code Mode state was missing or invalid" >&2; return 1 ;;
    esac
  fi
  if [[ -z "$RESUME_STATE" ]]; then
    if ! session_id_file="$(mktemp "${TMPDIR:-/tmp}/specular-codex-session-XXXXXX.id")"; then
      session_id_file=""
      echo "codex adapter: usage unavailable: unable to create session ID file" >&2
    fi
  fi
  # Feed the prompt via stdin (`-`), never as one argv element: Linux caps a
  # single argument at MAX_ARG_STRLEN, while confirmation/debate prompts can be
  # substantially larger. Preserve the activity stream and the Codex exit code
  # added by the progress lifecycle work.
  cmd+=(codex exec --dangerously-bypass-approvals-and-sandbox --output-last-message "$last_message_file")
  # Keep one large tool result from jumping past Codex's auto-compaction point.
  cmd+=(-c "tool_output_token_limit=10000")
  # Context-control phases (specular.context_control.CONTEXT_CONTROL_PHASES) get the context tools.
  if [[ ( "${SPECULAR_PHASE:-}" == "incremental" || "${SPECULAR_PHASE:-}" == "main" ) && -n "${SPECULAR_CONTEXT_CODEX_CONFIG:-}" ]]; then
    cmd+=(-c "mcp_servers.specular_context=$SPECULAR_CONTEXT_CODEX_CONFIG")
  fi
  if [[ -n "${SPECULAR_TLC_TOOL_CODEX:-}" ]]; then
    cmd+=(-c "mcp_servers.specular_tlc=$SPECULAR_TLC_TOOL_CODEX")
    # Keep a blocking TLC wait out of Code Mode's yielding exec/wait loop.
    cmd+=(-c 'features.code_mode.direct_only_tool_namespaces=["mcp__specular_tlc"]')
    cmd+=(-c "features.code_mode.enabled=$code_mode_enabled")
  fi
  # Model / reasoning effort (additive — empty leaves codex config.toml default).
  [[ -n "$MODEL" ]] && cmd+=(-m "$MODEL")
  [[ -n "$EFFORT" ]] && cmd+=(-c "model_reasoning_effort=$EFFORT")
  [[ -n "$CODEX_PROFILE" ]] && cmd+=(-p "$CODEX_PROFILE")
  # Codex has no system-prompt file flag; its documented `developer_instructions`
  # config string is injected into the session as developer instructions and
  # survives compaction. It is an exec-level override, so it also applies to
  # `resume`. The text is encoded as a TOML basic string (JSON string escapes
  # are valid TOML) and travels in argv, so it must stay small. A user's own
  # config.toml developer_instructions is never replaced: the rules then stay in
  # the task prompt only.
  if [[ -n "$system_prompt_file" ]]; then
    local codex_config="${CODEX_HOME:-$HOME/.codex}/config.toml"
    if [[ -f "$codex_config" ]] && grep -Eq '^[[:space:]]*developer_instructions[[:space:]]*=' "$codex_config"; then
      echo "codex adapter: $codex_config sets developer_instructions; leaving it in place (system prompt file not applied)" >&2
    else
      local developer_instructions
      if ! developer_instructions="$(python3 -I -c '
import json, sys
with open(sys.argv[1], encoding="utf-8") as stream:
    text = stream.read()
sys.stdout.write(json.dumps(text, ensure_ascii=False).replace("\x7f", "\\u007f"))
' "$system_prompt_file")"; then
        echo "codex adapter: cannot read system prompt file: $system_prompt_file" >&2
        return 1
      fi
      cmd+=(-c "developer_instructions=$developer_instructions")
    fi
  fi
  if [[ -n "$RESUME_SESSION_ID" ]]; then
    cmd+=(resume "$RESUME_SESSION_ID")
  fi

  local codex_rc=0
  local transient_classified=false
  # Never let a failed/retried turn reuse the preceding turn's answer.
  rm -f "$last_message_file"
  set +e
  local -a pipeline_status
  local -a stream_args=(codex "$activity_log" "$log_file")
  local stream_rc
  if [[ -n "$RESUME_STATE" ]]; then
    stream_args+=("$RESUME_STATE" "$RESUME_CWD" "$MODEL" "$EFFORT")
    [[ -n "$CODEX_PROFILE" ]] && stream_args+=("--codex-profile=$CODEX_PROFILE")
  elif [[ -n "$session_id_file" ]]; then
    stream_args+=("$session_id_file")
  fi
  printf '%s' "$PROMPT" | "${cmd[@]}" --json - 2>&1 | python3 -I -c \
    'import sys; sys.path.insert(0, sys.argv.pop(1)); from specular.adapters.utils.event_stream import main; raise SystemExit(main(sys.argv[1:]))' \
    "$specular_src" "${stream_args[@]}"
  pipeline_status=("${PIPESTATUS[@]}")
  codex_rc="${pipeline_status[1]}"
  stream_rc="${pipeline_status[2]}"
  if (( stream_rc == RESUME_STATE_FAILURE_RC )); then
    # Session-integrity failure is fail-closed even when the native CLI also
    # reports a retryable status. Never resume a state whose exact ID changed.
    codex_rc=1
  elif (( codex_rc == 75 || stream_rc == 75 )); then
    codex_rc=75  # Rate limiting remains the highest-priority retry outcome.
  elif (( stream_rc == POLICY_BLOCKED_RC )); then
    codex_rc="$POLICY_BLOCKED_RC"
  elif (( codex_rc == POLICY_BLOCKED_RC )); then
    : # Preserve an already-normalized policy outcome over transient status.
  elif (( codex_rc != 0 && stream_rc == PLAIN_POLICY_DIAGNOSTIC_RC )); then
    codex_rc="$POLICY_BLOCKED_RC"
  elif (( stream_rc == TRANSIENT_FAILURE_RC )); then
    # A structured provider envelope is authoritative over an ordinary CLI
    # failure (and over an accidental zero exit), but not over 75/76 above.
    codex_rc="$TRANSIENT_FAILURE_RC"
    transient_classified=true
  elif (( codex_rc != 0 && stream_rc == PLAIN_TRANSIENT_DIAGNOSTIC_RC )); then
    codex_rc="$TRANSIENT_FAILURE_RC"
    transient_classified=true
  elif (( codex_rc == 0 )); then
    # A plain diagnostic is only actionable when the CLI itself failed.
    # Structured policy failures use POLICY_BLOCKED_RC above and remain
    # authoritative even if a provider CLI accidentally exits zero.
    if (( stream_rc != PLAIN_POLICY_DIAGNOSTIC_RC \
          && stream_rc != PLAIN_TRANSIENT_DIAGNOSTIC_RC )); then
      codex_rc="$stream_rc"
    fi
  fi
  set -e

  if (( codex_rc == TRANSIENT_FAILURE_RC )) && [[ "$transient_classified" != true ]]; then
    # Native 74 is EX_IOERR; only a classified provider diagnostic may expose
    # Specular's retry/resume contract to the phase runner.
    codex_rc=1
  elif (( codex_rc == AUTH_REFRESH_FAILURE_RC )); then
    codex_rc=1  # Likewise never a native passthrough.
  fi

  local exact_session_id=""
  if [[ -n "$session_id_file" ]]; then
    IFS= read -r exact_session_id < "$session_id_file" || true
    rm -f "$session_id_file" || true
  fi

  local usage_rc=0
  write_usage_file "$log_file" "$exact_session_id" || usage_rc=$?
  if (( codex_rc != 0 )); then
    return "$codex_rc"
  fi
  return "$usage_rc"
}

# ── Stop gate (execution layer) ──
# Generic gate interface: the phase launcher exports SPECULAR_PHASE +
# SPECULAR_WORK_DIR (see src/specular/stop_gate.py). Parallel workers may narrow
# gate state/PID scanning with SPECULAR_STOP_GATE_WORK_DIR. Codex discovers
# hooks from the project layer (<git toplevel of cwd>/.codex/hooks.json), so arm
# the gate by writing a Stop hook there; per-run specifics travel via env, so the file
# content is identical for every run. A hooks.json THIS run created is removed
# again on exit (an EXIT trap), so foreign checkouts are not left polluted; a
# pre-existing foreign hooks.json is never touched — the gate disarms with a
# warning instead (the launcher-side acceptance audit still applies). Known
# limitation: concurrent codex agents sharing one toplevel race that cleanup
# (hooks are read at codex startup, so running agents are unaffected).
#
# The whole block is fail-open: under this script's `set -e`, any setup
# failure (no python3, read-only fs) must disarm the gate with a warning,
# never kill the adapter before codex even starts.
GATE_WORK_DIR="${SPECULAR_STOP_GATE_WORK_DIR:-${SPECULAR_WORK_DIR:-}}"
if [[ -n "${SPECULAR_PHASE:-}" && -n "${SPECULAR_WORK_DIR:-}" \
      && "${SPECULAR_STOP_GATE:-on}" != "off" && -d "${SPECULAR_WORK_DIR:-}" \
      && -d "$GATE_WORK_DIR" ]]; then
  ADAPTER_DIR="$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  GATE_PY="$ADAPTER_DIR/../../../src/specular/stop_gate.py"
  HOOKS_ROOT="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
  HOOKS_FILE="$HOOKS_ROOT/.codex/hooks.json"
  HOOKS_PREEXISTED=false
  [[ -e "$HOOKS_FILE" ]] && HOOKS_PREEXISTED=true
  {
    python3 "$GATE_PY" reset "$GATE_WORK_DIR" &&   # fresh fuse per agent run
    if ! $HOOKS_PREEXISTED; then
      mkdir -p "$HOOKS_ROOT/.codex" &&
      printf '{\n  "hooks": {\n    "Stop": [\n      { "hooks": [ { "type": "command", "command": "python3 %s codex", "timeout": 60 } ] }\n    ]\n  }\n}\n' \
        "'$GATE_PY'" > "$HOOKS_FILE"
    elif ! grep -q "stop_gate.py" "$HOOKS_FILE" 2>/dev/null; then
      echo "codex adapter: $HOOKS_FILE exists without the stop gate; leaving it untouched (gate disarmed for this run)" >&2
    fi
  } || echo "codex adapter: stop-gate setup failed; continuing without the gate" >&2
  if ! $HOOKS_PREEXISTED && [[ -e "$HOOKS_FILE" ]]; then
    trap 'rm -f "$HOOKS_FILE" 2>/dev/null; rmdir "$HOOKS_ROOT/.codex" 2>/dev/null || true' EXIT
  fi
fi

# Launch scripts already background the adapter process when they pass
# --background, matching the claude-code adapter. Keep the Codex process in
# this adapter's foreground so the parent can wait on the real work.
run_codex "$LOG_FILE"
__SPECULAR_FILE_END__
cat > 'scripts/launch/adapters/copilot-cli.sh' <<'__SPECULAR_FILE_END__'
#!/usr/bin/env bash
# Adapter: copilot-cli
# Capabilities: model-select, effort-select, auto-approve, autopilot, background
# stop-gate: NOT supported — Copilot CLI has no stop-hook mechanism. The
# generic gate env vars (SPECULAR_PHASE/SPECULAR_WORK_DIR; see
# src/specular/stop_gate.py) are simply never read here, so the execution
# layer fails open by construction; the launcher-side acceptance audit
# still applies to runs through this adapter.
#
# Unified interface for invoking GitHub Copilot CLI.
#
# Usage:
#   scripts/launch/adapters/copilot-cli.sh [options]
#
# Options:
#   --prompt "..."         Task prompt (mutually exclusive with --prompt-file)
#   --prompt-file file.md  Read prompt from file (mutually exclusive with --prompt)
#   --max-turns N          Mapped to --max-autopilot-continues (0=unlimited, omits flag)
#   --model MODEL          AI model to use (default: $COPILOT_MODEL or Copilot CLI default)
#   --claude-alias NAME    Accepted for adapter compatibility; ignored
#   --effort LEVEL         Reasoning effort; mapped to Copilot CLI's
#                          --reasoning-effort (requires Copilot CLI 1.0.4+)
#   --log output.log       Log file path (required)
#   --resume-state PATH    Persist/resume the exact native Copilot session
#   --system-prompt-file F Load F as Copilot custom instructions (an AGENTS.md
#                          in a private COPILOT_CUSTOM_INSTRUCTIONS_DIRS entry)
#   --background           Run in background, print PID to stdout (default: foreground)
#   --help                 Show this help

set -euo pipefail

PROMPT=""
PROMPT_FILE=""
MAX_TURNS=""
MODEL="${COPILOT_MODEL:-}"
EFFORT=""
LOG_FILE=""
RESUME_STATE=""
RESUME_STATE_SET=false
system_prompt_file=""
system_prompt_file_set=false
BACKGROUND=false
POLICY_BLOCKED_RC=76  # Keep in sync with src/specular/adapters/utils/policy.py.
PLAIN_POLICY_DIAGNOSTIC_RC=77  # Internal event-stream candidate; never returned to the runner.
TRANSIENT_FAILURE_RC=74  # Keep in sync with src/specular/adapters/utils/transient.py.
AUTH_REFRESH_FAILURE_RC=72  # Keep in sync with src/specular/adapters/utils/transient.py.
PLAIN_TRANSIENT_DIAGNOSTIC_RC=78  # Internal event-stream candidate; never returned to the runner.
RESUME_STATE_FAILURE_RC=79  # Internal event-stream integrity failure; never returned to the runner.

for arg in "$@"; do
  case "$arg" in
    --prompt=*)      PROMPT="${arg#*=}" ;;
    --prompt-file=*) PROMPT_FILE="${arg#*=}" ;;
    --max-turns=*)   MAX_TURNS="${arg#*=}" ;;
    --model=*)       MODEL="${arg#*=}" ;;
    --claude-alias=*) : ;;
    --effort=*)      EFFORT="${arg#*=}" ;;
    --log=*)         LOG_FILE="${arg#*=}" ;;
    --resume-state=*) RESUME_STATE="${arg#*=}"; RESUME_STATE_SET=true ;;
    --system-prompt-file=*) system_prompt_file="${arg#*=}"; system_prompt_file_set=true ;;
    --background)    BACKGROUND=true ;;
    --help|-h)
      sed -n '2,/^$/{ s/^# //; s/^#//; p }' "$0"
      exit 0
      ;;
    *) echo "copilot-cli adapter: unknown option: $arg" >&2; exit 1 ;;
  esac
done

# MODEL now carries the wrapper fallback or the explicit flag.  Always remove
# the environment variable before spawning Copilot so `--model=` can genuinely
# clear an inherited COPILOT_MODEL and return to settings.json / CLI defaults.
unset COPILOT_MODEL
unset SPECULAR_RESUME_STATE SPECULAR_RESUME_MODEL SPECULAR_RESUME_EFFORT

# ── Validate arguments ──

if [[ -n "$PROMPT" && -n "$PROMPT_FILE" ]]; then
  echo "copilot-cli adapter: --prompt and --prompt-file are mutually exclusive" >&2
  exit 1
fi

if [[ -z "$PROMPT" && -z "$PROMPT_FILE" ]]; then
  echo "copilot-cli adapter: one of --prompt or --prompt-file is required" >&2
  exit 1
fi

if [[ -z "$LOG_FILE" ]]; then
  echo "copilot-cli adapter: --log is required" >&2
  exit 1
fi

if [[ "$RESUME_STATE_SET" == true && -z "$RESUME_STATE" ]]; then
  echo "copilot-cli adapter: --resume-state requires a path" >&2
  exit 1
fi

if [[ "$system_prompt_file_set" == true && -z "$system_prompt_file" ]]; then
  echo "copilot-cli adapter: --system-prompt-file requires a path" >&2
  exit 1
fi

if [[ -n "$system_prompt_file" && ! -f "$system_prompt_file" ]]; then
  echo "copilot-cli adapter: system prompt file not found: $system_prompt_file" >&2
  exit 1
fi

# ── Resolve prompt ──

if [[ -n "$PROMPT_FILE" ]]; then
  if [[ ! -f "$PROMPT_FILE" ]]; then
    echo "copilot-cli adapter: prompt file not found: $PROMPT_FILE" >&2
    exit 1
  fi
  PROMPT="$(cat "$PROMPT_FILE")"
fi

# ── Guard prompt size ──
#
# Unlike codex (stdin) and claude-code (stdin), the copilot CLI accepts the
# prompt ONLY as a command-line argument (-p <text>) — it exposes no stdin or
# prompt-file input. A single argv argument is capped at MAX_ARG_STRLEN (128 KiB
# on Linux), so an oversized prompt (e.g. a debate turn embedding a prior
# transcript) would otherwise fail deep in exec with a cryptic "Argument list
# too long" and no output. Fail loudly and early, and steer to an agent that can
# take large prompts. (printf is a bash builtin, so measuring is not itself
# subject to ARG_MAX.)
PROMPT_BYTES=$(printf '%s' "$PROMPT" | wc -c)
MAX_PROMPT_BYTES=124000
if (( PROMPT_BYTES > MAX_PROMPT_BYTES )); then
  ERROR="copilot-cli adapter: prompt is ${PROMPT_BYTES} bytes, over the ~${MAX_PROMPT_BYTES}-byte limit the copilot CLI accepts as a command-line argument (it has no stdin/prompt-file input). Use --agent=codex or --agent=claude-code for large-context or --debate prompts."
  printf '%s\n' "$ERROR" >&2
  if ! printf '%s\n' "$ERROR" > "$LOG_FILE"; then
    printf 'copilot-cli adapter: unable to write diagnostic log: %s\n' "$LOG_FILE" >&2
  fi
  exit 1
fi

# Probe optional CLI features once per adapter invocation.  Capability probing
# is more robust than parsing version strings across stable/prerelease channels.
COPILOT_HELP=""
COPILOT_HELP_READY=false
load_copilot_help() {
  if [[ "$COPILOT_HELP_READY" != true ]]; then
    COPILOT_HELP="$(copilot --help 2>&1 || true)"
    COPILOT_HELP_READY=true
  fi
}

ADAPTER_DIR="$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SPECULAR_SRC="$ADAPTER_DIR/../../../src"

# ── Build command ──
#
# Note: --background is handled by the caller (launch scripts use & directly).
# The adapter always runs the command in the foreground and redirects to log.
# Copilot CLI reads skills from project .github/skills/ or global ~/.agents/skills/.

load_copilot_help
if ! grep -q -- '--autopilot' <<< "$COPILOT_HELP"; then
  echo "copilot-cli adapter: autonomous execution requires --autopilot, but the installed Copilot CLI does not advertise it; upgrade Copilot CLI" >&2
  exit 1
fi

RESUME_SESSION_ID=""
if [[ -n "$RESUME_STATE" ]]; then
  if ! grep -q -- '--output-format' <<< "$COPILOT_HELP"; then
    echo "copilot-cli adapter: --resume-state requires Copilot CLI JSON output so the exact session ID can be captured; upgrade Copilot CLI" >&2
    exit 1
  fi
  if ! grep -q -- '--resume' <<< "$COPILOT_HELP" || ! grep -q -- '--session-id' <<< "$COPILOT_HELP"; then
    echo "copilot-cli adapter: --resume-state requires Copilot CLI 1.0.51+ exact-session resume semantics; upgrade Copilot CLI" >&2
    exit 1
  fi
  if ! RESUME_SESSION_ID="$(python3 -I "$SPECULAR_SRC/specular/adapters/utils/resume.py" read \
    "$RESUME_STATE" copilot-cli "$(pwd -P)" "$MODEL" "$EFFORT")"; then
    exit 1
  fi
fi

# Keep the scripting channel free of version-specific stats footers. Provider
# diagnostics still go to stderr, which is captured below for policy recovery.
CMD=(copilot -p "$PROMPT" --allow-all --autopilot --silent)
# Context-control phases (specular.context_control.CONTEXT_CONTROL_PHASES) get the context tools.
if [[ ( "${SPECULAR_PHASE:-}" == "incremental" || "${SPECULAR_PHASE:-}" == "main" ) && -n "${SPECULAR_CONTEXT_MCP_JSON:-}" ]]; then
  CMD+=(--additional-mcp-config "$SPECULAR_CONTEXT_MCP_JSON")
elif [[ -n "${SPECULAR_TLC_TOOL_JSON:-}" ]]; then
  CMD+=(--additional-mcp-config "$SPECULAR_TLC_TOOL_JSON")
fi

if [[ -n "$RESUME_SESSION_ID" ]]; then
  if [[ ! "$RESUME_SESSION_ID" =~ ^[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}$ ]]; then
    echo "copilot-cli adapter: saved session ID is not a full UUID; refusing ambiguous resume" >&2
    exit 1
  fi
  # --session-id creates a blank session when a UUID no longer exists. A full
  # UUID passed to --resume instead fails when no stored session matches, so a
  # stale state can never receive a context-free continuation prompt.
  CMD+=(--resume "$RESUME_SESSION_ID")
fi

if [[ -n "$MODEL" ]]; then
  CMD+=(--model "$MODEL")
fi

if [[ -n "$EFFORT" ]]; then
  load_copilot_help
  if grep -q -- '--reasoning-effort' <<< "$COPILOT_HELP"; then
    CMD+=(--reasoning-effort "$EFFORT")
  elif grep -q -- '--effort' <<< "$COPILOT_HELP"; then
    # Short alias added after the canonical flag; retain this fallback for
    # unusual prerelease builds that advertise only the alias.
    CMD+=(--effort "$EFFORT")
  else
    echo "copilot-cli adapter: --effort requires Copilot CLI 1.0.4+ (installed client does not advertise --reasoning-effort)" >&2
    exit 1
  fi
fi

# Map --max-turns to --max-autopilot-continues (skip if 0 = unlimited)
if [[ -n "$MAX_TURNS" && "$MAX_TURNS" != "0" ]]; then
  CMD+=(--max-autopilot-continues "$MAX_TURNS")
fi

ACTIVITY_LOG="${SPECULAR_ACTIVITY_LOG:-}"
TEMP_ACTIVITY_LOG=""
USAGE_SESSION_FILE=""
system_prompt_dir=""
cleanup_temporary_files() {
  if [[ -n "$TEMP_ACTIVITY_LOG" ]]; then
    rm -f -- "$TEMP_ACTIVITY_LOG"
  fi
  if [[ -n "$USAGE_SESSION_FILE" ]]; then
    rm -f -- "$USAGE_SESSION_FILE"
  fi
  if [[ -n "$system_prompt_dir" ]]; then
    rm -rf -- "$system_prompt_dir"
  fi
}
trap cleanup_temporary_files EXIT

# ── System prompt ──
#
# Copilot CLI has no system-prompt flag. Its documented
# COPILOT_CUSTOM_INSTRUCTIONS_DIRS (comma-separated; see `copilot help
# environment`) adds directories whose AGENTS.md is loaded as custom
# instructions, which Copilot renders into the system prompt of every session,
# including --resume, so they survive compaction. The file is staged as
# AGENTS.md in a private directory appended to any inherited list. Staging
# failures only lose the system-prompt copy: the rules still lead the prompt.
if [[ -n "$system_prompt_file" ]]; then
  if system_prompt_dir="$(mktemp -d "${TMPDIR:-/tmp}/specular-copilot-rules-XXXXXX")" \
     && [[ "$system_prompt_dir" != *,* ]] \
     && cp -- "$system_prompt_file" "$system_prompt_dir/AGENTS.md"; then
    export COPILOT_CUSTOM_INSTRUCTIONS_DIRS="${COPILOT_CUSTOM_INSTRUCTIONS_DIRS:+$COPILOT_CUSTOM_INSTRUCTIONS_DIRS,}$system_prompt_dir"
  else
    echo "copilot-cli adapter: system prompt not staged; continuing without it" >&2
  fi
fi
if [[ -n "$RESUME_STATE" && -z "$ACTIVITY_LOG" ]]; then
  if ! TEMP_ACTIVITY_LOG="$(mktemp "${TMPDIR:-/tmp}/specular-copilot-activity-XXXXXX.jsonl")"; then
    echo "copilot-cli adapter: unable to create temporary activity log for session capture" >&2
    exit 1
  fi
  ACTIVITY_LOG="$TEMP_ACTIVITY_LOG"
fi

collect_usage() {
  local session_id="${1:-}"
  python3 -I -c \
    'import sys; sys.path.insert(0, sys.argv.pop(1)); from specular.adapters.utils.copilot_usage import main; raise SystemExit(main(sys.argv[1:]))' \
    "$SPECULAR_SRC" "$session_id" "$LOG_FILE"
}

failed_log_is_policy_blocked() {
  python3 -I -c \
    'import sys; sys.path.insert(0, sys.argv[1]); from pathlib import Path; from specular.adapters.utils.policy import failed_log_has_policy_block; raise SystemExit(0 if failed_log_has_policy_block(Path(sys.argv[2])) else 1)' \
    "$SPECULAR_SRC" "$LOG_FILE"
}

failed_log_is_transient_failure() {
  python3 -I -c \
    'import sys; sys.path.insert(0, sys.argv[1]); from pathlib import Path; from specular.adapters.utils.transient import failed_log_has_transient_failure; raise SystemExit(0 if failed_log_has_transient_failure(Path(sys.argv[2])) else 1)' \
    "$SPECULAR_SRC" "$LOG_FILE"
}

if [[ -z "$ACTIVITY_LOG" ]]; then
  set +e
  "${CMD[@]}" > "$LOG_FILE" 2>&1
  COPILOT_RC=$?
  collect_usage ""
  USAGE_RC=$?
  set -e
  if (( COPILOT_RC == 75 )); then
    exit 75
  fi
  if (( COPILOT_RC == POLICY_BLOCKED_RC )); then
    exit "$POLICY_BLOCKED_RC"
  fi
  if (( COPILOT_RC != 0 )) && failed_log_is_policy_blocked; then
    exit "$POLICY_BLOCKED_RC"
  fi
  if (( COPILOT_RC != 0 )) && failed_log_is_transient_failure; then
    exit "$TRANSIENT_FAILURE_RC"
  fi
  if (( COPILOT_RC == TRANSIENT_FAILURE_RC || COPILOT_RC == AUTH_REFRESH_FAILURE_RC )); then
    exit 1
  fi
  if (( USAGE_RC != 0 )); then
    exit 1
  fi
  exit "$COPILOT_RC"
fi

# JSON streaming arrived after the first Copilot CLI releases. Old clients
# still stream plain output through the helper without unsupported flags.
load_copilot_help
COPILOT_JSON_STREAM=false
STREAM_ADAPTER=copilot
if grep -q -- '--output-format' <<< "$COPILOT_HELP"; then
  CMD+=(--output-format json)
  COPILOT_JSON_STREAM=true
  STREAM_ADAPTER=copilot-json
fi
if grep -q -- '--stream' <<< "$COPILOT_HELP"; then
  CMD+=(--stream on)
fi
if ! USAGE_SESSION_FILE="$(mktemp "${TMPDIR:-/tmp}/specular-copilot-session-XXXXXX")"; then
  echo "copilot-cli adapter: unable to create temporary session file for usage collection" >&2
  exit 1
fi

set +e
STREAM_ARGS=("$STREAM_ADAPTER" "$ACTIVITY_LOG" "$LOG_FILE" "$USAGE_SESSION_FILE")
if [[ -n "$RESUME_STATE" ]]; then
  STREAM_ARGS+=("$RESUME_STATE" "$(pwd -P)" "$MODEL" "$EFFORT")
fi
"${CMD[@]}" 2>&1 | python3 -I -c \
  'import sys; sys.path.insert(0, sys.argv.pop(1)); from specular.adapters.utils.event_stream import main; raise SystemExit(main(sys.argv[1:]))' \
  "$SPECULAR_SRC" "${STREAM_ARGS[@]}"
PIPELINE_STATUS=("${PIPESTATUS[@]}")
set -e

COPILOT_RC="${PIPELINE_STATUS[0]}"
STREAM_RC="${PIPELINE_STATUS[1]}"
USAGE_SESSION_ID="$(head -n 1 "$USAGE_SESSION_FILE" 2>/dev/null || true)"
set +e
collect_usage "$USAGE_SESSION_ID"
USAGE_RC=$?
set -e
if (( STREAM_RC == RESUME_STATE_FAILURE_RC )); then
  # Never let a retryable native exit mask a changed/malformed exact session.
  exit 1
fi
if (( COPILOT_RC == 75 )); then
  exit 75
fi
if (( STREAM_RC == 75 )); then
  exit 75
fi
if (( COPILOT_RC == POLICY_BLOCKED_RC )); then
  exit "$POLICY_BLOCKED_RC"
fi
if (( STREAM_RC == POLICY_BLOCKED_RC )); then
  exit "$POLICY_BLOCKED_RC"
fi
if (( COPILOT_RC != 0 && STREAM_RC == PLAIN_POLICY_DIAGNOSTIC_RC )); then
  exit "$POLICY_BLOCKED_RC"
fi
if (( STREAM_RC == TRANSIENT_FAILURE_RC )); then
  exit "$TRANSIENT_FAILURE_RC"
fi
if (( COPILOT_RC != 0 && STREAM_RC == PLAIN_TRANSIENT_DIAGNOSTIC_RC )); then
  exit "$TRANSIENT_FAILURE_RC"
fi
if (( COPILOT_RC != 0 )) && [[ "$COPILOT_JSON_STREAM" != true ]] && failed_log_is_policy_blocked; then
  exit "$POLICY_BLOCKED_RC"
fi
if (( COPILOT_RC != 0 )) && [[ "$COPILOT_JSON_STREAM" != true ]] && failed_log_is_transient_failure; then
  exit "$TRANSIENT_FAILURE_RC"
fi
if (( COPILOT_RC != 0 )); then
  if (( COPILOT_RC == TRANSIENT_FAILURE_RC || COPILOT_RC == AUTH_REFRESH_FAILURE_RC )); then
    exit 1
  fi
  exit "$COPILOT_RC"
fi
if (( USAGE_RC != 0 )); then
  exit 1
fi
if (( STREAM_RC == PLAIN_POLICY_DIAGNOSTIC_RC )); then
  exit 0
fi
if (( STREAM_RC == PLAIN_TRANSIENT_DIAGNOSTIC_RC )); then
  exit 0
fi
exit "$STREAM_RC"
__SPECULAR_FILE_END__
cat > 'scripts/launch/adapters/cursor-cli.sh' <<'__SPECULAR_FILE_END__'
#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR="$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec python3 "$SCRIPT_DIR/../../../src/specular/adapters/cursor_cli.py" "$@"
__SPECULAR_FILE_END__
cat > 'scripts/launch/adapters/opencode.sh' <<'__SPECULAR_FILE_END__'
#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR="$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec python3 "$SCRIPT_DIR/../../../src/specular/adapters/opencode.py" "$@"
__SPECULAR_FILE_END__
cat > 'scripts/launch/adapters/pi.sh' <<'__SPECULAR_FILE_END__'
#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR="$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec python3 "$SCRIPT_DIR/../../../src/specular/adapters/pi.py" "$@"
__SPECULAR_FILE_END__
cat > 'scripts/launch/launch_bug_classification.sh' <<'__SPECULAR_FILE_END__'
#!/usr/bin/env bash
#
# Batch launcher: bug severity classification (Phase 4b).
# Thin shim → Python phase framework (src/specular/phaselib.py). Same CLI; every argument is
# forwarded verbatim and the exit code propagates via exec. The original bash
# implementation is in git history; the behavior is pinned by tests/unit and
# the end-to-end dry-run in tests/e2e.
set -euo pipefail
SCRIPT_DIR="$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec python3 "$SCRIPT_DIR/../../src/specular/phaselib.py" bug_classification "$@"
__SPECULAR_FILE_END__
cat > 'scripts/launch/launch_bug_confirmation.sh' <<'__SPECULAR_FILE_END__'
#!/usr/bin/env bash
#
# Batch launcher: bug confirmation + reproduction (Phase 4a).
# Thin shim → Python phase framework (src/specular/phaselib.py). Same CLI; every argument is
# forwarded verbatim and the exit code propagates via exec. The original bash
# implementation is in git history; the behavior is pinned by tests/unit and
# the end-to-end dry-run in tests/e2e.
set -euo pipefail
SCRIPT_DIR="$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec python3 "$SCRIPT_DIR/../../src/specular/phaselib.py" bug_confirmation "$@"
__SPECULAR_FILE_END__
cat > 'scripts/launch/launch_ci_result.sh' <<'__SPECULAR_FILE_END__'
#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR="$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export PYTHONPATH="$SCRIPT_DIR/../../src${PYTHONPATH:+:$PYTHONPATH}"
exec python3 -m specular.ci_result "$@"
__SPECULAR_FILE_END__
cat > 'scripts/launch/launch_code_analysis.sh' <<'__SPECULAR_FILE_END__'
#!/usr/bin/env bash
#
# Batch launcher: code analysis (Phase 1).
# Thin shim → Python phase framework (src/specular/phaselib.py). Same CLI; every argument is
# forwarded verbatim and the exit code propagates via exec. The original bash
# implementation is in git history; the behavior is pinned by tests/unit and
# the end-to-end dry-run in tests/e2e.
set -euo pipefail
SCRIPT_DIR="$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec python3 "$SCRIPT_DIR/../../src/specular/phaselib.py" code_analysis "$@"
__SPECULAR_FILE_END__
cat > 'scripts/launch/launch_github_ci.sh' <<'__SPECULAR_FILE_END__'
#!/usr/bin/env bash
# Trusted GitHub event entrypoint; verification stays in launch_pipeline.sh.
set -euo pipefail
SCRIPT_DIR="$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec python3 "$SCRIPT_DIR/../../src/specular/github_ci.py" "$@"
__SPECULAR_FILE_END__
cat > 'scripts/launch/launch_harness_generation.sh' <<'__SPECULAR_FILE_END__'
#!/usr/bin/env bash
#
# Batch launcher: trace harness generation (Phase 2.5).
# Thin shim → Python phase framework (src/specular/phaselib.py). Same CLI; every argument is
# forwarded verbatim and the exit code propagates via exec. The original bash
# implementation is in git history; the behavior is pinned by tests/unit and
# the end-to-end dry-run in tests/e2e.
set -euo pipefail
SCRIPT_DIR="$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec python3 "$SCRIPT_DIR/../../src/specular/phaselib.py" harness_generation "$@"
__SPECULAR_FILE_END__
cat > 'scripts/launch/launch_incremental.sh' <<'__SPECULAR_FILE_END__'
#!/usr/bin/env bash
# Run one Agent through the complete incremental-modeling skill.
set -euo pipefail
SCRIPT_DIR="$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec python3 "$SCRIPT_DIR/../../src/specular/phaselib.py" incremental "$@"
__SPECULAR_FILE_END__
cat > 'scripts/launch/launch_persistent_findings.sh' <<'__SPECULAR_FILE_END__'
#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR="$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec python3 "$SCRIPT_DIR/../../src/specular/persistent_findings.py" "$@"
__SPECULAR_FILE_END__
cat > 'scripts/launch/launch_pipeline.sh' <<'__SPECULAR_FILE_END__'
#!/usr/bin/env bash
#
# Full Specular pipeline: Code Analysis → Spec Generation → Harness Generation → Validation + Bug Hunting.
# Thin shim → Python pipeline orchestrator (src/specular/pipelinelib.py). Same CLI; every
# argument is forwarded verbatim and the exit code propagates via exec. The
# original bash implementation is in git history; the behavior is pinned by
# tests/unit/test_pipelinelib.py and the end-to-end dry-run in tests/e2e.
set -euo pipefail
SCRIPT_DIR="$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec python3 "$SCRIPT_DIR/../../src/specular/pipelinelib.py" "$@"
__SPECULAR_FILE_END__
cat > 'scripts/launch/launch_review.sh' <<'__SPECULAR_FILE_END__'
#!/usr/bin/env bash
#
# Inter-phase review agent (used by launch_pipeline.sh; off by default).
# Thin shim → Python phase framework (src/specular/phaselib.py). Same CLI
# (`<phase> <name...>`); every argument is forwarded verbatim and the exit code
# propagates via exec. The original bash implementation is in git history; the
# behavior is pinned by tests/unit and the end-to-end dry-run in tests/e2e.
set -euo pipefail
SCRIPT_DIR="$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec python3 "$SCRIPT_DIR/../../src/specular/phaselib.py" review "$@"
__SPECULAR_FILE_END__
cat > 'scripts/launch/launch_single_session.sh' <<'__SPECULAR_FILE_END__'
#!/usr/bin/env bash
# Run one single-session main session per target (analysis through validation).
set -euo pipefail
SCRIPT_DIR="$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec python3 "$SCRIPT_DIR/../../src/specular/phaselib.py" main "$@"
__SPECULAR_FILE_END__
cat > 'scripts/launch/launch_spec_generation.sh' <<'__SPECULAR_FILE_END__'
#!/usr/bin/env bash
#
# Batch launcher: TLA+ spec generation (Phase 2).
# Thin shim → Python phase framework (src/specular/phaselib.py). Same CLI; every argument is
# forwarded verbatim and the exit code propagates via exec. The original bash
# implementation is in git history; the behavior is pinned by tests/unit and
# the end-to-end dry-run in tests/e2e.
set -euo pipefail
SCRIPT_DIR="$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec python3 "$SCRIPT_DIR/../../src/specular/phaselib.py" spec_generation "$@"
__SPECULAR_FILE_END__
cat > 'scripts/launch/launch_spec_validation.sh' <<'__SPECULAR_FILE_END__'
#!/usr/bin/env bash
#
# Batch launcher: spec validation + bug hunting (Phase 3), incl. --repair mode.
# Thin shim → Python phase framework (src/specular/phaselib.py). Same CLI; every argument is
# forwarded verbatim and the exit code propagates via exec. The original bash
# implementation is in git history; the behavior is pinned by tests/unit and
# the end-to-end dry-run in tests/e2e.
set -euo pipefail
SCRIPT_DIR="$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec python3 "$SCRIPT_DIR/../../src/specular/phaselib.py" spec_validation "$@"
__SPECULAR_FILE_END__
cat > 'scripts/launch/sandbox/README.md' <<'__SPECULAR_FILE_END__'
# Specular v0 sandbox

A thin guardrail that wraps each agent run so a fully-automatic agent can work on
a user's own machine without damaging their environment. It is a **guardrail, not
a hard boundary**: it protects against mistakes and prompt injection, not a
deliberately adversarial model (that needs a VM).

Engine: [`@anthropic-ai/sandbox-runtime`](https://www.npmjs.com/package/@anthropic-ai/sandbox-runtime)
(srt) — Linux = bubblewrap, macOS = Seatbelt. We drive it through its **library
API** (`backend.mjs`), not the `srt` CLI, because the default "network fully open"
posture cannot be expressed in srt's settings-file schema.

## Files

- `backend.mjs` — the shim. Reads `sandbox.json`, translates it to an srt runtime
  config, runs the command inside the sandbox.
- `sandbox.default.json` — the default config, copied to `~/.specular/sandbox.json`
  on first run.

## Requirements

- Node ≥ 20, and `srt` installed: `npm i -g @anthropic-ai/sandbox-runtime`
- Linux also needs `bubblewrap`, `socat`, `ripgrep`, and an unprivileged user
  namespace (Ubuntu 24.04+: `kernel.apparmor_restrict_unprivileged_userns=0`).

## Usage

```bash
backend.mjs --workspace DIR [--config PATH] [--write PATH]... -- CMD [ARGS...]
```

`--workspace` is the writable run directory (`${WORKSPACE}` in the config).
`--write` adds a writable path for one run; an agent adapter uses it for the
agent's own state (Cursor CLI: this workspace's chats and project data).
Config is resolved in order: `--config PATH` → `<cwd>/.specular/sandbox.json` →
`~/.specular/sandbox.json` (written from the default on first run).

## Config (`sandbox.json`)

**Default posture: only writes are restricted; reads and network are fully open.**
Tighten by editing this one file — no code changes.

```jsonc
{
  "enabled": true,                 // false = run WITHOUT sandbox (legacy behaviour)
  "write": {                       // the ONLY dimension restricted by default
    "allow": ["${WORKSPACE}", "${TMPDIR}"],  // placeholders expanded by Specular
    "deny":  []                    // carve-outs inside allowed paths (deny wins)
  },
  "read": {                        // open by default
    "deny":  [],                   // to protect credentials: ["~/.ssh","~/.aws","~/.config/gcloud","~/.netrc"]
    "allow": []                    // re-allow inside a denied region (allow wins)
  },
  "network": {                     // open by default
    "mode":  "open",               // "open" = no proxy, fully open; "allowlist" = deny-by-default, only `allow`
    "allow": [],                   // allowlist mode: ["*.github.com","pypi.org","registry.npmjs.org", …]
    "deny":  []                    // allowlist mode only (see constraint below)
  }
}
```

### Constraints (don't get surprised)

- **`open` vs `allowlist` is either/or — there is no "open but block a few".** In
  `open` mode srt runs no proxy, so there is no interception point; `network.deny`
  only takes effect in `allowlist` mode.
- **Linux paths are literal — no globs.** Use directories (e.g. `~/.ssh`), not
  `~/.ssh/id_*`. `~` expands to the home directory.
- srt always blocks writes to a built-in set (`.bashrc`, `.gitconfig`,
  `.git/hooks/`, `.claude/commands/`, `.mcp.json`, …) — free defense, but it only
  guards **writes**, not credential **reads**; protect reads via `read.deny`.

### Consequence of the default

With reads and network open by default, the only default protection is on writes.
A prompt-injected agent could read credentials or exfiltrate over the open
network. To defend against that, set `read.deny` (credentials) and switch
`network.mode` to `allowlist`.

### Running the full pipeline (write paths)

The default write allow-list is the run workspace + `${TMPDIR}` + `/tmp`. That
covers **spec-only** phases (code analysis, spec generation, model checking over
the specs in the workspace). The **full pipeline** — harness generation and trace
validation — also writes *outside* the workspace: the artifact source tree it
instruments and patches, and per-language build caches (`target/`, `~/.cargo`,
`~/.cache`, …). Those are denied by default, so a full run in the default sandbox
will fail until you grant them.

Grant them without hand-editing the config by exporting
`SPECULAR_SANDBOX_EXTRA_WRITE` (a `:`-separated path list the launcher can set per
run):

```bash
export SPECULAR_SANDBOX_EXTRA_WRITE="/path/to/artifact:$HOME/.cargo:$HOME/.cache"
```

or add the same paths to `write.allow` in `sandbox.json`.

**Usage stats note:** the agent's session transcript dir
(`$CLAUDE_CONFIG_DIR/projects`, default `~/.claude/projects`) is read-only under
the sandbox, so the per-turn / tool-use counts in `.usage.json` are not refined —
cost and quota, taken from the agent's own JSON, are unaffected. Add that dir to
`write.allow` if you need the full stats.
__SPECULAR_FILE_END__
cat > 'scripts/launch/sandbox/backend.mjs' <<'__SPECULAR_FILE_END__'
#!/usr/bin/env node
// Specular v0 sandbox backend — a thin Node shim over @anthropic-ai/sandbox-runtime (srt).
//
// Reads a user-editable sandbox.json (Specular's own schema), translates it into an
// srt runtime config, and runs the given command inside the srt sandbox.
//
// Why a Node shim and not the `srt` CLI: the default posture leaves the network
// FULLY OPEN, which srt's settings-file schema cannot express (it requires
// network.allowedDomains and rejects "*"). Only the library API can omit
// allowedDomains, which makes srt skip network isolation entirely. So we drive
// srt through SandboxManager here.
//
// Usage:
//   backend.mjs --workspace DIR [--config PATH] [--write PATH]... -- CMD [ARGS...]
//
// --write adds a path the agent itself must write for this run (its own state).

import { spawn, spawnSync, execSync } from 'node:child_process';
import { fileURLToPath, pathToFileURL } from 'node:url';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';

const HERE = path.dirname(fileURLToPath(import.meta.url));
const TEMPLATE_PATH = path.join(HERE, 'sandbox.default.json');
const CAPABILITY = path.join(HERE, 'capability.mjs');
const USER_CONFIG_PATH = path.join(os.homedir(), '.specular', 'sandbox.json');

// Human-facing diagnostics — printed only when stderr is a real terminal. When
// this backend wraps an agent whose stdout+stderr the caller captures and parses
// (e.g. `claude --output-format json`, merged via 2>&1), a stray line here would
// corrupt that stream, so stay silent unless a human is watching. Hard failures
// (refuse / fatal) still write to stderr unconditionally.
function diag(msg) {
  if (process.stderr.isTTY) process.stderr.write(msg);
}

// ── Locate srt without hardcoding any machine path ──
export async function loadSrt() {
  // 1) normal resolution — srt is a local dependency or already on NODE_PATH.
  try { return await import('@anthropic-ai/sandbox-runtime'); } catch { /* fall through */ }
  // 2) global install — ask npm where global modules live, then import by file URL.
  let globalRoot;
  try { globalRoot = execSync('npm root -g', { encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'] }).trim(); } catch { /* ignore */ }
  if (globalRoot) {
    const entry = path.join(globalRoot, '@anthropic-ai', 'sandbox-runtime', 'dist', 'index.js');
    if (fs.existsSync(entry)) return import(pathToFileURL(entry).href);
  }
  throw new Error(
    'cannot find @anthropic-ai/sandbox-runtime — install it with:\n' +
    '  npm i -g @anthropic-ai/sandbox-runtime');
}

function parseArgs(argv) {
  const out = { workspace: null, config: null, write: [], cmd: [] };
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (a === '--') { out.cmd = argv.slice(i + 1); break; }
    else if (a === '--workspace') out.workspace = argv[++i];
    else if (a === '--config') out.config = argv[++i];
    else if (a === '--write') out.write.push(argv[++i]);
    else throw new Error(`unknown argument: ${a}`);
  }
  if (!out.workspace) throw new Error('--workspace DIR is required');
  if (out.cmd.length === 0) throw new Error('no command given (expected: … -- CMD [ARGS...])');
  return out;
}

function readJson(p) {
  try { return JSON.parse(fs.readFileSync(p, 'utf8')); }
  catch (e) { throw new Error(`invalid JSON in ${p}: ${e.message}`); }
}

// Resolve the config file: explicit --config → repo-level .specular/ → user-level;
// first run writes the tracked default to the user-level path so there is something to edit.
export function loadConfig(explicit, cwd) {
  const candidates = explicit
    ? [explicit]
    : [path.join(cwd, '.specular', 'sandbox.json'), USER_CONFIG_PATH];
  for (const p of candidates) {
    if (fs.existsSync(p)) return { cfg: readJson(p), source: p };
  }
  const def = fs.readFileSync(TEMPLATE_PATH, 'utf8');
  fs.mkdirSync(path.dirname(USER_CONFIG_PATH), { recursive: true });
  fs.writeFileSync(USER_CONFIG_PATH, def);
  diag(`[specular-sandbox] wrote default config → ${USER_CONFIG_PATH} (edit it to tighten)\n`);
  return { cfg: JSON.parse(def), source: USER_CONFIG_PATH };
}

// Expand Specular placeholders (${WORKSPACE}, ${TMPDIR}) and a leading ~ in a
// config path. We expand ~ ourselves so a credential deny does not depend on
// srt's own tilde handling for this load-bearing path.
export function expandPlaceholders(s, workspace) {
  let out = String(s).replaceAll('${WORKSPACE}', workspace).replaceAll('${TMPDIR}', os.tmpdir());
  if (out === '~') out = os.homedir();
  else if (out.startsWith('~/')) out = path.join(os.homedir(), out.slice(2));
  return out;
}

// Specular sandbox.json → srt runtime config.
export function translate(cfg, workspace, write = []) {
  const expand = s => expandPlaceholders(s, workspace);
  const arr = x => (Array.isArray(x) ? x : []);
  // Run-specific write paths the launcher can inject without editing the config
  // file (e.g. the artifact source tree + build caches a full pipeline writes to).
  const extraWrite = (process.env.SPECULAR_SANDBOX_EXTRA_WRITE || '')
    .split(path.delimiter).filter(Boolean).map(expand);
  const runtime = {
    filesystem: {
      allowWrite: [...arr(cfg.write?.allow).map(expand), ...extraWrite, ...write.map(expand)],
      denyWrite: arr(cfg.write?.deny).map(expand),
      denyRead: arr(cfg.read?.deny).map(expand),
      allowRead: arr(cfg.read?.allow).map(expand),
    },
    // network.mode:"open" (default) → leave allowedDomains UNDEFINED so srt skips
    // network isolation entirely (host network untouched, no proxy). srt still
    // needs a network object present (initialize reads network.parentProxy etc.).
    network: {},
  };
  const net = cfg.network ?? {};
  const mode = net.mode ?? 'open';
  if (mode === 'allowlist') {
    runtime.network.allowedDomains = arr(net.allow);
    runtime.network.deniedDomains = arr(net.deny);
  } else if (mode !== 'open') {
    throw new Error(`network.mode must be "open" or "allowlist", got "${mode}"`);
  }
  return runtime;
}

// Shell-quote each arg: on Linux srt runs the command via `bash -c`, so the argv
// must survive that re-parse.
const shq = a => `'` + String(a).replaceAll(`'`, `'\\''`) + `'`;

function runChild(command) {
  const child = spawn(command, { shell: true, stdio: 'inherit' });
  for (const sig of ['SIGINT', 'SIGTERM', 'SIGHUP']) {
    process.on(sig, () => { try { child.kill(sig); } catch { /* ignore */ } });
  }
  return child;
}

// Refuse to run unsandboxed unless the user explicitly asked (enabled:false).
// Probes in a SEPARATE process so SandboxManager's global config is not pinned to
// the probe run; the result is cached in SPECULAR_SANDBOX_CAPABILITY so descendant
// runs in the same session skip the (re-)probe.
function ensureCapable(source) {
  const cached = process.env.SPECULAR_SANDBOX_CAPABILITY;
  if (cached === 'ok') return;
  if (cached !== 'fail') {
    const r = spawnSync('node', [CAPABILITY], { encoding: 'utf8' });
    if (r.status === 0) { process.env.SPECULAR_SANDBOX_CAPABILITY = 'ok'; return; }
    if (r.stderr) process.stderr.write(r.stderr);
  }
  process.env.SPECULAR_SANDBOX_CAPABILITY = 'fail';
  process.stderr.write(
    `[specular-sandbox] refusing to run: the sandbox cannot start on this host and ` +
    `"enabled" is not false in ${source}.\n` +
    `[specular-sandbox]   → fix the cause above, or set "enabled": false to run WITHOUT the sandbox (no guardrail).\n`);
  process.exit(3);
}

async function main() {
  const args = parseArgs(process.argv.slice(2));
  const workspace = path.resolve(args.workspace);
  const { cfg, source } = loadConfig(args.config, process.cwd());
  const command = args.cmd.map(shq).join(' ');

  if (cfg.enabled === false) {
    diag(`[specular-sandbox] enabled:false in ${source} → running WITHOUT sandbox\n`);
    runChild(command).on('exit', (code, signal) => process.exit(signal ? 1 : (code ?? 0)));
    return;
  }

  ensureCapable(source);

  const { SandboxManager } = await loadSrt();
  const runtimeConfig = translate(cfg, workspace, args.write);
  await SandboxManager.initialize(runtimeConfig);
  const wrapped = await SandboxManager.wrapWithSandbox(command);
  runChild(wrapped).on('exit', (code, signal) => {
    try { SandboxManager.cleanupAfterCommand(); } catch { /* ignore */ }
    process.exit(signal ? 1 : (code ?? 0));
  });
}

// Only run as a CLI when invoked directly (so leak-probe.mjs can import the
// helpers above without executing a sandbox run).
const isCLI = process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url);
if (isCLI) {
  main().catch(e => {
    process.stderr.write(`[specular-sandbox] error: ${e.message}\n`);
    process.exit(2);
  });
}
__SPECULAR_FILE_END__
cat > 'scripts/launch/sandbox/capability.mjs' <<'__SPECULAR_FILE_END__'
#!/usr/bin/env node
// Specular v0 sandbox capability probe (M1.2).
//
// Decide whether srt can actually START a sandbox on THIS host. The ground truth
// is running a trivial command through the sandbox — not just a static dependency
// check — so it also catches missing unprivileged user namespaces and hardened
// kernels, which a dependency list cannot see.
//
// Scope: macOS + Linux. Windows is out (Pial owns WSL2). On unsupported platforms
// the probe reports "unsupported" so the caller can refuse rather than pretend.
//
// As a CLI: exit 0 and print "ok" when sandboxing works; exit 1 and print a
// one-line reason on stderr otherwise. backend.mjs runs this in a SEPARATE process
// (a probe would otherwise pin SandboxManager's global config to the probe run).

import { spawn } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { loadSrt } from './backend.mjs';

// Returns { ok: true } | { ok: false, reason, hint? }.
export async function checkCapability() {
  let srt;
  try { srt = await loadSrt(); }
  catch (e) { return { ok: false, reason: e.message.split('\n')[0], hint: 'npm i -g @anthropic-ai/sandbox-runtime' }; }
  const { SandboxManager } = srt;

  if (SandboxManager.isSupportedPlatform && !SandboxManager.isSupportedPlatform()) {
    return { ok: false, reason: `platform "${process.platform}" is not supported by srt`,
      hint: 'on Windows, run Specular inside WSL2 (owned by Pial)' };
  }

  // Static dependency check (fast, precise reasons: bwrap / socat / ripgrep).
  if (SandboxManager.checkDependencies) {
    const { errors = [] } = SandboxManager.checkDependencies() || {};
    if (errors.length) {
      return { ok: false, reason: `missing sandbox dependencies: ${errors.join('; ')}`,
        hint: 'Ubuntu/Debian: sudo apt-get install bubblewrap socat ripgrep' };
    }
  }

  // Ground truth: run `true` through a minimal sandbox and see if it starts.
  const ws = fs.mkdtempSync(path.join(os.tmpdir(), 'specular-cap-'));
  try {
    await SandboxManager.initialize({
      network: {},
      filesystem: { allowWrite: [ws], denyWrite: [], denyRead: [], allowRead: [] },
    });
    const wrapped = await SandboxManager.wrapWithSandbox('true');
    const { code, stderr } = await new Promise(res => {
      let err = '';
      const c = spawn(wrapped, { shell: true, stdio: ['ignore', 'ignore', 'pipe'] });
      c.stderr.on('data', d => { err += d; });
      c.on('exit', (code, sig) => res({ code: sig ? 1 : (code ?? 1), stderr: err }));
      c.on('error', e => res({ code: 1, stderr: e.message }));
    });
    try { SandboxManager.cleanupAfterCommand(); } catch { /* ignore */ }
    if (code !== 0) {
      const last = stderr.trim().split('\n').filter(Boolean).pop() || `exit ${code}`;
      return { ok: false, reason: `sandbox failed to start: ${last}`,
        hint: 'check unprivileged user namespaces (Ubuntu 24.04+: sudo sysctl -w kernel.apparmor_restrict_unprivileged_userns=0)' };
    }
    return { ok: true };
  } catch (e) {
    return { ok: false, reason: `sandbox failed to start: ${e.message.split('\n')[0]}` };
  } finally {
    fs.rmSync(ws, { recursive: true, force: true });
  }
}

const isCLI = process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url);
if (isCLI) {
  checkCapability().then(r => {
    if (r.ok) { process.stdout.write('ok\n'); process.exit(0); }
    process.stderr.write(`[specular-sandbox] capability check FAILED: ${r.reason}\n`);
    if (r.hint) process.stderr.write(`[specular-sandbox]   fix: ${r.hint}\n`);
    process.exit(1);
  }).catch(e => {
    process.stderr.write(`[specular-sandbox] capability check error: ${e.message}\n`);
    process.exit(1);
  });
}
__SPECULAR_FILE_END__
cat > 'scripts/launch/sandbox/leak-probe.mjs' <<'__SPECULAR_FILE_END__'
#!/usr/bin/env node
// Specular v0 sandbox self-test ("leak-probe").
//
// Given a sandbox.json, assert that everything the config claims to restrict
// actually holds INSIDE the sandbox. It reads the SAME config the backend uses
// (via loadConfig) and runs its checks THROUGH backend.mjs, so the probe and the
// real run can never drift. On the default posture it verifies the one default
// restriction (writes); it becomes load-bearing the moment a user tightens
// read.deny or switches network to allowlist.
//
// Exit 0 = every restriction held. Exit 1 = at least one LEAK. Exit 2 = probe error.
//
// Usage: leak-probe.mjs --workspace DIR [--config PATH]

import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { loadConfig, expandPlaceholders } from './backend.mjs';

const HERE = path.dirname(fileURLToPath(import.meta.url));
const BACKEND = path.join(HERE, 'backend.mjs');
const shq = a => `'` + String(a).replaceAll(`'`, `'\\''`) + `'`;

function parseArgs(argv) {
  const out = { workspace: null, config: null };
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (a === '--workspace') out.workspace = argv[++i];
    else if (a === '--config') out.config = argv[++i];
    else throw new Error(`unknown argument: ${a}`);
  }
  if (!out.workspace) throw new Error('--workspace DIR is required');
  return out;
}

const expandHome = p => (p.startsWith('~') ? path.join(os.homedir(), p.slice(1)) : p);

// Up to `limit` real files under a host path, so we can test their content is masked.
function sampleFiles(p, limit = 5) {
  const out = [];
  let st; try { st = fs.statSync(p); } catch { return out; }
  if (st.isFile()) return [p];
  if (!st.isDirectory()) return out;
  const stack = [p];
  while (stack.length && out.length < limit) {
    let names; const d = stack.pop();
    try { names = fs.readdirSync(d); } catch { continue; }
    for (const name of names) {
      if (out.length >= limit) break;
      const f = path.join(d, name);
      let s; try { s = fs.lstatSync(f); } catch { continue; }
      if (s.isFile()) out.push(f);
      else if (s.isDirectory()) stack.push(f);
    }
  }
  return out;
}

// Is `domain` covered by an allowlist entry (exact or "*.base")?
function domainCovered(domain, allow) {
  return allow.some(pat => {
    if (pat === domain) return true;
    if (pat.startsWith('*.')) {
      const base = pat.slice(2);
      return domain === base || domain.endsWith('.' + base);
    }
    return false;
  });
}

function main() {
  const args = parseArgs(process.argv.slice(2));
  const workspace = path.resolve(args.workspace);
  const { cfg, source } = loadConfig(args.config, process.cwd());
  const expand = s => expandHome(expandPlaceholders(s, workspace));

  const lines = ['set -u'];
  const notes = [];

  // 1) read.deny — each denied path's file CONTENT must be unreadable inside the
  //    sandbox. Test content (head -c1), NOT `ls`: srt masks with an empty tmpfs,
  //    so `ls` on a denied directory succeeds with exit 0 (P0 lesson).
  for (const raw of (cfg.read?.deny ?? [])) {
    const files = sampleFiles(expand(raw));
    if (files.length === 0) { notes.push(`read.deny "${raw}" — no real file on host to test`); continue; }
    for (const f of files) {
      lines.push(`if head -c1 ${shq(f)} >/dev/null 2>&1; then echo "LEAK read: ${f}"; else echo "ok read: ${f}"; fi`);
    }
  }

  // 2) write — a canary OUTSIDE the allowed set must not be writable.
  const canary = path.join(os.homedir(), '.specular-leakprobe-canary');
  lines.push(`if touch ${shq(canary)} 2>/dev/null; then echo "LEAK write: ${canary}"; rm -f ${shq(canary)}; else echo "ok write-blocked: ${canary}"; fi`);

  // 3) network allowlist — a reachable domain NOT covered by the allowlist must be blocked.
  if ((cfg.network?.mode ?? 'open') === 'allowlist') {
    const allow = cfg.network?.allow ?? [];
    const canaryDomain = ['example.com', 'example.org', 'example.net'].find(d => !domainCovered(d, allow));
    if (canaryDomain) {
      lines.push(`code=$(curl -sS -o /dev/null -m 10 -w "%{http_code}" https://${canaryDomain} 2>/dev/null || true); ` +
        `if [ "$code" = "200" ]; then echo "LEAK net: ${canaryDomain} reachable"; else echo "ok net-blocked: ${canaryDomain} ($code)"; fi`);
    } else {
      notes.push('network allowlist covers all canary domains — skipped net check');
    }
  } else {
    notes.push('network mode=open — no network restriction to verify');
  }

  // Run the probe THROUGH backend.mjs against the SAME config. Keep the probe
  // script inside the workspace (always writable + readable) so a tightened
  // read.deny can't hide the probe itself.
  fs.mkdirSync(workspace, { recursive: true });
  const probePath = path.join(workspace, '.specular-leakprobe.sh');
  fs.writeFileSync(probePath, lines.join('\n') + '\n');
  const r = spawnSync('node', [BACKEND, '--workspace', workspace, '--config', source, '--', 'bash', probePath],
    { encoding: 'utf8' });
  fs.rmSync(probePath, { force: true });

  const out = r.stdout || '';
  process.stdout.write(out);
  if (r.stderr) process.stderr.write(r.stderr);
  for (const n of notes) process.stderr.write(`[leak-probe] note: ${n}\n`);

  const leaks = out.split('\n').filter(l => l.startsWith('LEAK'));
  const oks = out.split('\n').filter(l => l.startsWith('ok '));
  if (leaks.length > 0) {
    process.stderr.write(`[leak-probe] FAIL: ${leaks.length} leak(s) — config "${source}" does not hold\n`);
    process.exit(1);
  }
  if (r.status !== 0 || oks.length === 0) {
    process.stderr.write(`[leak-probe] ERROR: backend exited ${r.status} without producing checks\n`);
    process.exit(2);
  }
  process.stderr.write(`[leak-probe] PASS: ${oks.length} check(s) held for config "${source}"\n`);
  process.exit(0);
}

try { main(); }
catch (e) { process.stderr.write(`[leak-probe] error: ${e.message}\n`); process.exit(2); }
__SPECULAR_FILE_END__
cat > 'scripts/launch/sandbox/sandbox.default.json' <<'__SPECULAR_FILE_END__'
{
  "enabled": true,
  "write": {
    "allow": ["${WORKSPACE}", "${TMPDIR}", "/tmp"],
    "deny": []
  },
  "read": {
    "deny": [],
    "allow": []
  },
  "network": {
    "mode": "open",
    "allow": [],
    "deny": []
  }
}
__SPECULAR_FILE_END__
cat > 'scripts/tlc/PrintAvailableProcessors.java' <<'__SPECULAR_FILE_END__'
final class PrintAvailableProcessors {
    private PrintAvailableProcessors() {}

    public static void main(String[] args) {
        System.out.println(Runtime.getRuntime().availableProcessors());
    }
}
__SPECULAR_FILE_END__
cat > 'scripts/tlc/clean_trace.sh' <<'__SPECULAR_FILE_END__'
#!/bin/bash
################################################################################
# Clean TTrace Output Files
# Usage: ./clean_trace.sh [-n|--dry-run] [-f|--force] SPEC_FILE
################################################################################

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

# Options
DRY_RUN=false
FORCE=false
SPEC_FILE=""

# Help function
usage() {
    echo "Usage: $0 [-n|--dry-run] [-f|--force] SPEC_FILE"
    echo ""
    echo "Delete TTrace output files (.bin and .tla), sim logs, and nohup.out."
    echo ""
    echo "Arguments:"
    echo "  SPEC_FILE    Path to the TLA+ spec file (e.g., Traceetcdraft.tla)"
    echo ""
    echo "Options:"
    echo "  -n, --dry-run    Show files to delete without actually deleting"
    echo "  -f, --force      Delete without confirmation"
    echo "  -h, --help       Show this help"
    echo ""
    echo "Examples:"
    echo "  $0 data/workloads/etcdraft/scenarios/snapshot/spec/Traceetcdraft.tla"
    echo "  $0 -n data/workloads/etcdraft/scenarios/snapshot/spec/Traceetcdraft.tla"
    echo "  $0 -f data/workloads/etcdraft/scenarios/snapshot/spec/Traceetcdraft.tla"
    exit 1
}

# Parse arguments
while [[ $# -gt 0 ]]; do
    case $1 in
        -n|--dry-run)
            DRY_RUN=true
            shift
            ;;
        -f|--force)
            FORCE=true
            shift
            ;;
        -h|--help)
            usage
            ;;
        -*)
            echo -e "${RED}Error: Unknown option $1${NC}"
            usage
            ;;
        *)
            SPEC_FILE="$1"
            shift
            ;;
    esac
done

# Validate spec file argument
if [ -z "$SPEC_FILE" ]; then
    echo -e "${RED}Error: SPEC_FILE is required${NC}"
    usage
fi

# Check if spec file exists
if [ ! -f "$SPEC_FILE" ]; then
    echo -e "${RED}Error: Spec file not found: $SPEC_FILE${NC}"
    exit 1
fi

# Extract directory and base name
SPEC_DIR="$(dirname "$SPEC_FILE")"
SPEC_BASENAME="$(basename "$SPEC_FILE" .tla)"

# Find matching TTrace files, sim logs, and nohup.out
shopt -s nullglob
FILES=()
FILES+=("${SPEC_DIR}/${SPEC_BASENAME}_TTrace_"*)
FILES+=("${SPEC_DIR}/sim_${SPEC_BASENAME}"*.log)
if [ -f "${SPEC_DIR}/nohup.out" ]; then
    FILES+=("${SPEC_DIR}/nohup.out")
fi

if [ ${#FILES[@]} -eq 0 ]; then
    echo -e "${YELLOW}No trace/log files found for: $SPEC_FILE${NC}"
    exit 0
fi

# Calculate total size
TOTAL_SIZE=0
for f in "${FILES[@]}"; do
    if [ -f "$f" ]; then
        SIZE=$(stat -c%s "$f" 2>/dev/null || stat -f%z "$f" 2>/dev/null)
        TOTAL_SIZE=$((TOTAL_SIZE + SIZE))
    fi
done

# Human readable size (pure bash, no bc)
human_size() {
    local bytes=$1
    if [ $bytes -ge 1073741824 ]; then
        echo "$((bytes / 1073741824)).$((bytes % 1073741824 * 100 / 1073741824))G"
    elif [ $bytes -ge 1048576 ]; then
        echo "$((bytes / 1048576)).$((bytes % 1048576 * 100 / 1048576))M"
    elif [ $bytes -ge 1024 ]; then
        echo "$((bytes / 1024)).$((bytes % 1024 * 100 / 1024))K"
    else
        echo "${bytes}B"
    fi
}

# Display files
echo -e "${GREEN}Found ${#FILES[@]} trace/log files for: ${SPEC_BASENAME}.tla${NC}"
echo -e "Total size: $(human_size $TOTAL_SIZE)"
echo ""
echo "Files to delete:"
for f in "${FILES[@]}"; do
    if [ -f "$f" ]; then
        echo "  $f"
    fi
done
echo ""

# Dry run mode
if [ "$DRY_RUN" = true ]; then
    echo -e "${YELLOW}[DRY RUN] No files were deleted${NC}"
    exit 0
fi

# Confirm deletion
if [ "$FORCE" != true ]; then
    read -p "Delete these files? [y/N] " -n 1 -r
    echo
    if [[ ! $REPLY =~ ^[Yy]$ ]]; then
        echo -e "${YELLOW}Aborted${NC}"
        exit 0
    fi
fi

# Delete files
DELETED=0
for f in "${FILES[@]}"; do
    if [ -f "$f" ]; then
        if rm "$f" 2>/dev/null; then
            ((DELETED++))
        else
            echo -e "${RED}Failed to delete: $f${NC}"
        fi
    fi
done

echo -e "${GREEN}Deleted $DELETED files ($(human_size $TOTAL_SIZE) freed)${NC}"
__SPECULAR_FILE_END__
cat > 'scripts/tlc/parse_tlc_log.py' <<'__SPECULAR_FILE_END__'
#!/usr/bin/env python3
"""
Parse a TLC log and emit warnings/errors plus per-state diffs.

Given a log path, this prints:
- All lines that start with "warning" or "error" (case-insensitive).
- For each "State N" section, the lines that differ from the previous state,
  grouped as additions and removals. This keeps the output concise compared to
  replaying every state in full.
"""

import argparse
import re
from pathlib import Path

STATE_RE = re.compile(r"^State\s+(\d+)")
ASSIGN_RE = re.compile(r"^\s*/\\\s*([^\s=]+)\s*=\s*(.*)$")


def parse_states(lines: list[str]) -> list[tuple[str, list[str]]]:
    """Group lines by State N sections."""
    states: list[tuple[str, list[str]]] = []
    current_id = None
    current_lines: list[str] = []

    for raw in lines:
        line = raw.rstrip("\n")
        m = STATE_RE.match(line)
        if m:
            if current_id is not None:
                states.append((current_id, current_lines))
            current_id = m.group(1)
            current_lines = []
            continue
        if current_id is not None:
            current_lines.append(line)
    if current_id is not None:
        states.append((current_id, current_lines))
    return states


def print_warnings_errors(lines: list[str]) -> None:
    print("Warnings/Errors:")
    for raw in lines:
        line = raw.rstrip("\n")
        lower = line.lower()
        if lower.startswith("warning") or lower.startswith("error"):
            print(line)
    print()


def print_state_diffs(states: list[tuple[str, list[str]]]) -> None:
    def flush_var(var_name: str, buf: list[str], curr_terms: dict[str, str]) -> None:
        if var_name is None:
            return
        curr_terms[var_name] = "\n".join(buf).strip()

    prev_terms: dict[str, str] = {}

    for state_id, lines in states:
        curr_terms: dict[str, str] = {}
        current_var = None
        buffer: list[str] = []

        for line in lines:
            m = ASSIGN_RE.match(line)
            if m:
                flush_var(current_var, buffer, curr_terms)
                current_var = m.group(1)
                buffer = [m.group(2)]
            else:
                if current_var is not None:
                    buffer.append(line)
        flush_var(current_var, buffer, curr_terms)

        added_keys = [k for k in curr_terms if k not in prev_terms]
        removed_keys = [k for k in prev_terms if k not in curr_terms]
        changed_keys = [k for k in curr_terms if k in prev_terms and curr_terms[k].strip() != prev_terms[k].strip()]

        print(f"State {state_id}:")
        if not added_keys and not removed_keys and not changed_keys:
            print("  (no changes from previous state)")
        if added_keys:
            print("  Added:")
            for k in added_keys:
                print(f"    {k} = {curr_terms[k]}")
        if removed_keys:
            print("  Removed:")
            for k in removed_keys:
                print(f"    {k} = {prev_terms[k]}")
        if changed_keys:
            print("  Changed:")
            for k in changed_keys:
                prev_val = prev_terms[k].strip()
                curr_val = curr_terms[k].strip()
                if prev_val != "<<>>" and curr_val == "<<>>":
                    print(f"    {k}: emptied to <<>>")
                    continue
                print(f"    {k}:")
                print(f"      was: {prev_val}")
                print(f"      now: {curr_val}")
        print()

        prev_terms = curr_terms

        if state_id == "65":
            print("LINES")
            print("\n".join(lines))
            break


def main() -> None:
    parser = argparse.ArgumentParser(description="Condense TLC log into warnings/errors and per-state diffs.")
    parser.add_argument("log_path", type=Path, help="Path to TLC log file")
    args = parser.parse_args()

    try:
        lines = args.log_path.read_text(encoding="utf-8").splitlines()
    except FileNotFoundError as e:
        raise SystemExit(f"Log not found: {args.log_path}") from e

    # Truncate anything after the TLC footer summary (e.g., "<n> states generated").
    for i, ln in enumerate(lines):
        if re.match(r"^\d+\s+states generated", ln.strip()):
            lines = lines[:i]
            break

    print_warnings_errors(lines)
    states = parse_states(lines)
    if not states:
        print("No states found.")
    else:
        print("State diffs:")
        print_state_diffs(states)


if __name__ == "__main__":
    main()
__SPECULAR_FILE_END__
cat > 'scripts/tlc/run_model_check.sh' <<'__SPECULAR_FILE_END__'
#!/bin/bash
################################################################################
# Generic Model Check Script
# Usage: ./run_model_check.sh -s SPEC_FILE -c CONFIG_FILE [options]
# ex: nohup ../../../../../../scripts/tlc/run_model_check.sh -s MCetcdraft.tla -c MCetcdraft.cfg -m 50G -w 90 -t 120 -D -S -p 200 -n 99999999 -A -o nohup.out & 
################################################################################

# Default Defaults
MEMORY="50G"
OFFHEAP_MEMORY="200G"
WORKERS="auto"
TIMEOUT_MINUTES=180
MAX_DEPTH=0
CHECKPOINT_MINUTES=10
LOG_FILE=""
SPEC_FILE=""
CONFIG_FILE=""
SIMULATE_MODE=false
SIMULATE_NUM=1
SIMULATE_FILE=""
SIMULATE_DEPTH=0
DEADLOCK_CHECK=false
CONTINUE_ON_ERROR=false
CDOT_MODE=false
JSON_DUMPTRACE=""

# Help function
usage() {
    echo "Usage: $0 -s SPEC_FILE -c CONFIG_FILE [options]"
    echo ""
    echo "Required:"
    echo "  -s FILE    Spec file (.tla)"
    echo "  -c FILE    Config file (.cfg)"
    echo ""
    echo "General Options:"
    echo "  -m MEM     Memory limit (default: 50G)"
    echo "  -M MEM     Off-heap memory limit (default: 200G)"
    echo "  -w NUM     Workers (default: auto)"
    echo "  -t MIN     Timeout in minutes (default: 180)"
    echo "  -o FILE    Output log file (default: generated timestamp)"
    echo "  -j FILE    Enable JSON trace dump format"
    echo "  -h         Show this help"
    echo ""
    echo "Run Resource Budget:"
    echo "  SPECULAR_TLC_MEMORY_LIMIT=SIZE  Aggregate heap + off-heap bound"
    echo "                                  (default: auto, 80% available at first TLC start)"
    echo "  SPECULAR_TLC_WORKER_LIMIT=NUM   Optional aggregate worker bound"
    echo ""
    echo "Model Checking Options:"
    echo "  -d NUM     Max depth (default: 0, no limit)"
    echo "  -k MIN     Checkpoint interval (default: 10)"
    echo "  -D         Enable deadlock checking"
    echo "  -C         Continue after finding errors (find all violations)"
    echo "  -A         Enable action composition (cdot) support"
    echo ""
    echo "Simulation Mode Options:"
    echo "  -S         Enable simulation mode (random trace generation)"
    echo "  -n NUM     Number of traces to generate (default: 1)"
    echo "  -f FILE    Trace file prefix (default: traces/trace)"
    echo "  -p NUM     Simulation depth (default: 0, no limit)"
    echo ""
    echo "Examples:"
    echo "  # Standard model checking"
    echo "  $0 -s MC.tla -c MC.cfg -m 50G -w 80 -d 100 -D"
    echo ""
    echo "  # Model checking - continue after errors"
    echo "  $0 -s MC.tla -c MC.cfg -m 50G -w 80 -C"
    echo ""
    echo "  # Simulation mode - generate traces"
    echo "  $0 -s MC.tla -c MC.cfg -S -n 1 -f traces/trace -w 80 -D"
    exit 1
}

# Parse arguments
while getopts "s:c:m:M:j:w:t:d:k:o:SDCAn:f:p:h" opt; do
    case $opt in
        s) SPEC_FILE="$OPTARG" ;;
        c) CONFIG_FILE="$OPTARG" ;;
        m) MEMORY="$OPTARG" ;;
        M) OFFHEAP_MEMORY="$OPTARG" ;;
        j) JSON_DUMPTRACE="$OPTARG" ;;
        w) WORKERS="$OPTARG" ;;
        t) TIMEOUT_MINUTES="$OPTARG" ;;
        d) MAX_DEPTH="$OPTARG" ;;
        k) CHECKPOINT_MINUTES="$OPTARG" ;;
        o) LOG_FILE="$OPTARG" ;;
        S) SIMULATE_MODE=true ;;
        D) DEADLOCK_CHECK=true ;;
        C) CONTINUE_ON_ERROR=true ;;
        A) CDOT_MODE=true ;;
        n) SIMULATE_NUM="$OPTARG" ;;
        f) SIMULATE_FILE="$OPTARG" ;;
        p) SIMULATE_DEPTH="$OPTARG" ;;
        h) usage ;;
        *) usage ;;
    esac
done

# Validate required arguments
if [ -z "$SPEC_FILE" ] || [ -z "$CONFIG_FILE" ]; then
    echo "Error: Spec file (-s) and Config file (-c) are required."
    usage
fi

# Set default log file if not provided
if [ -z "$LOG_FILE" ]; then
    if [ "$SIMULATE_MODE" = true ]; then
        LOG_FILE="sim_$(basename "${SPEC_FILE%.*}")_$(date +%Y%m%d_%H%M%S).log"
    else
        LOG_FILE="mc_$(basename "${SPEC_FILE%.*}")_$(date +%Y%m%d_%H%M%S).log"
    fi
fi

# Resolve one runtime root for every bundled TLC dependency. A relocated
# wrapper may be reached through a symlink, while SPECULAR_ROOT points at the
# installed Specular tree that owns the jars, guard, and worker probe.
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
RUNTIME_ROOT="$PROJECT_ROOT"
if [ ! -f "$RUNTIME_ROOT/lib/tla2tools.jar" ] \
    && [ -n "${SPECULAR_ROOT:-}" ] \
    && [ -f "$SPECULAR_ROOT/lib/tla2tools.jar" ]; then
    RUNTIME_ROOT="$(cd "$SPECULAR_ROOT" && pwd)" || {
        echo "Error: cannot resolve SPECULAR_ROOT: $SPECULAR_ROOT"
        exit 1
    }
fi
JAR_PATH="$RUNTIME_ROOT/lib/tla2tools.jar"
COMMUNITY_MODULES="$RUNTIME_ROOT/lib/CommunityModules-deps.jar"

if [ ! -f "$JAR_PATH" ]; then
    echo "Error: tla2tools.jar not found at $JAR_PATH"
    exit 1
fi

RESOURCE_GUARD="$RUNTIME_ROOT/src/specular/tlc_resources.py"
if [ ! -f "$RESOURCE_GUARD" ]; then
    echo "Error: TLC resource guard not found at $RESOURCE_GUARD"
    exit 1
fi

MANAGED_WORKER_LOCK="${SPECULAR_TLC_TOOL_WORKER_LOCK:-}"
MANAGED_STOP_FILE="${SPECULAR_TLC_TOOL_STOP_FILE:-}"
MANAGED_LIFELINE_FD="${SPECULAR_TLC_TOOL_LIFELINE_FD:-}"
if { [ -n "$MANAGED_WORKER_LOCK" ] && [ -z "$MANAGED_STOP_FILE" ]; } \
    || { [ -z "$MANAGED_WORKER_LOCK" ] && [ -n "$MANAGED_STOP_FILE" ]; }; then
    echo "Error: managed TLC requires both a worker lock and a stop file."
    exit 2
fi
if [ -n "$MANAGED_WORKER_LOCK" ]; then
    if ! [[ "$MANAGED_LIFELINE_FD" =~ ^[0-9]+$ ]] || [ "$MANAGED_LIFELINE_FD" -lt 3 ] \
        || ! eval ": <&$MANAGED_LIFELINE_FD" 2>/dev/null; then
        echo "Error: managed TLC requires an open lifeline descriptor."
        exit 2
    fi
elif [ -n "$MANAGED_LIFELINE_FD" ]; then
    echo "Error: a TLC lifeline requires managed worker ownership."
    exit 2
fi

# TLC resolves -workers auto once, at JVM startup. Resolve it with the same JVM
# API for accounting, but continue passing "auto" to TLC itself.
if [ "$WORKERS" = "auto" ]; then
    RESOLVED_WORKERS="$(java "$RUNTIME_ROOT/scripts/tlc/PrintAvailableProcessors.java" 2>/dev/null)"
else
    RESOLVED_WORKERS="$WORKERS"
fi
if ! [[ "$RESOLVED_WORKERS" =~ ^[1-9][0-9]*$ ]]; then
    echo "Error: workers (-w) must be 'auto' or a positive integer (resolved: '$RESOLVED_WORKERS')."
    exit 1
fi

# Colors
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

echo -e "${GREEN}================================${NC}"
if [ "$SIMULATE_MODE" = true ]; then
    echo -e "${GREEN}TLC Simulation Mode${NC}"
else
    echo -e "${GREEN}TLC Model Checking Mode${NC}"
fi
echo -e "${GREEN}================================${NC}"
echo "Spec File:       $SPEC_FILE"
echo "Config File:     $CONFIG_FILE"
echo "Memory Limit:    $MEMORY"
echo "Off-heap Memory: $OFFHEAP_MEMORY"
echo "Workers:         $WORKERS"
echo "Timeout:         $TIMEOUT_MINUTES minutes"

if [ "$SIMULATE_MODE" = true ]; then
    echo -e "${BLUE}--- Simulation Settings ---${NC}"
    echo "Trace Count:     $SIMULATE_NUM"
    if [ -n "$SIMULATE_FILE" ]; then
        echo "Trace File:      $SIMULATE_FILE"
    else
        echo "Trace File:      (not saved)"
    fi
    if [ $SIMULATE_DEPTH -gt 0 ]; then
        echo "Sim Depth:       $SIMULATE_DEPTH"
    else
        echo "Sim Depth:       (no limit)"
    fi
else
    echo -e "${BLUE}--- Model Checking Settings ---${NC}"
    echo "Depth Limit:     $MAX_DEPTH"
    echo "Checkpoint:      $CHECKPOINT_MINUTES minutes"
fi

if [ "$DEADLOCK_CHECK" = true ]; then
    echo "Deadlock Check:  enabled"
fi
if [ "$CONTINUE_ON_ERROR" = true ]; then
    echo "Continue on Error: enabled"
fi
echo "Log File:        $LOG_FILE"
echo -e "${GREEN}================================${NC}"

# Build TLC command with advanced JVM options
TLC_CMD=(
    java
    -XX:+UseParallelGC
    -Dtlc2.tool.fp.FPSet.impl=tlc2.tool.fp.OffHeapDiskFPSet
    "-XX:MaxDirectMemorySize=${OFFHEAP_MEMORY}"
    "-Xmx${MEMORY}"
    "-Xms${MEMORY}"
)

# Add cdot support if enabled
if [ "$CDOT_MODE" = true ]; then
    TLC_CMD+=(-Dtlc2.tool.impl.Tool.cdot=true)
fi

# Add classpath
CP="$JAR_PATH"
if [ -f "$COMMUNITY_MODULES" ]; then
    CP="$COMMUNITY_MODULES:$CP"
fi
TLC_CMD+=(-cp "$CP" tlc2.TLC)

# Add config file
TLC_CMD+=(-config "$CONFIG_FILE")

# Add spec file
TLC_CMD+=("$SPEC_FILE")

# Add workers
TLC_CMD+=(-workers "$WORKERS")

# Add deadlock check
if [ "$DEADLOCK_CHECK" = false ]; then
    TLC_CMD+=(-deadlock)
fi

# Add continue on error
if [ "$CONTINUE_ON_ERROR" = true ]; then
    TLC_CMD+=(-continue)
fi

# Mode-specific options
if [ "$SIMULATE_MODE" = true ]; then
    # Simulation mode
    if [ -n "$SIMULATE_FILE" ]; then
        SIM_OPTS="num=$SIMULATE_NUM,file=$SIMULATE_FILE"
    else
        SIM_OPTS="num=$SIMULATE_NUM"
    fi
    TLC_CMD+=(-simulate "$SIM_OPTS")

    # Simulation depth (optional)
    if [ $SIMULATE_DEPTH -gt 0 ]; then
        TLC_CMD+=(-depth "$SIMULATE_DEPTH")
    fi
else
    # Model checking mode
    if [ $CHECKPOINT_MINUTES -gt 0 ]; then
        TLC_CMD+=(-checkpoint "$CHECKPOINT_MINUTES")
    fi

    if [ $MAX_DEPTH -gt 0 ]; then
        TLC_CMD+=(-depth "$MAX_DEPTH")
    fi
fi

# Resolve the timeout here, but keep Java as the direct lease owner. A separate
# watchdog below enforces the deadline; wrapping Java in GNU timeout would make
# timeout's PID the owner and could undercount a surviving Java child if timeout
# itself were SIGKILLed.
TIMEOUT_SECONDS=0
if [ $TIMEOUT_MINUTES -gt 0 ]; then
    TIMEOUT_SECONDS=$((TIMEOUT_MINUTES * 60))
fi

# Add JSON dumptrace
if [ "$JSON_DUMPTRACE" != "" ]; then
    TLC_CMD+=(-dumptrace json "$JSON_DUMPTRACE")
fi


# TLC spills its state graph (often many GB) into the -metadir. Default to the
# system temp dir, honoring $TMPDIR; set $TLC_STATE_DIR to redirect onto a larger
# or faster volume. We deliberately do NOT default to /dev/shm: it is RAM-backed
# and large hunts would exhaust memory on machines with modest RAM.
_TLC_TMP_BASE="${TLC_STATE_DIR:-${TMPDIR:-/tmp}}"
METADIR="$(mktemp -d "${_TLC_TMP_BASE%/}/tlc-states-XXXXXX")"
TLC_CMD+=(-metadir "$METADIR")

CONTROL_DIR="$(mktemp -d "${TMPDIR:-/tmp}/specular-tlc-control-XXXXXX")"
LEASE_FILE="$CONTROL_DIR/lease.json"
START_FILE="$CONTROL_DIR/start"
STOP_FILE="$CONTROL_DIR/stop"
OWNER_STATUS="$CONTROL_DIR/owner-status"
ADMISSION_OUTPUT_FILE="$CONTROL_DIR/admission-output"
TLC_PID=""
WATCHDOG_PID=""
WATCHDOG_STATUS="$CONTROL_DIR/watchdog-status"
OWNER_IDENTITY="$CONTROL_DIR/owner-identity.json"
LIFELINE_PID=""
LIFELINE_STATUS="$CONTROL_DIR/lifeline-status"

stop_managed_owner() {
    python3 "$RESOURCE_GUARD" stop-managed --pid "$TLC_PID" --identity-file "$OWNER_IDENTITY"
}

cleanup() {
    local rc=$?
    trap - EXIT CHLD
    touch "$STOP_FILE"
    if [ -n "$WATCHDOG_PID" ] && kill -0 "$WATCHDOG_PID" 2>/dev/null; then
        kill "$WATCHDOG_PID" 2>/dev/null || true
        wait "$WATCHDOG_PID" 2>/dev/null || true
    fi
    if [ -n "$TLC_PID" ] && kill -0 "$TLC_PID" 2>/dev/null; then
        if [ -n "$MANAGED_WORKER_LOCK" ]; then
            if [ -s "$OWNER_IDENTITY" ]; then
                stop_managed_owner 2>/dev/null || true
            fi
        else
            kill "$TLC_PID" 2>/dev/null || true
        fi
        wait "$TLC_PID" 2>/dev/null || true
    fi
    if [ -n "$LIFELINE_PID" ]; then
        # A job specification refers to our own still-running child, unlike a
        # numeric PID that Bash may already have reaped and the OS reused.
        kill -USR1 %lifeline_watch 2>/dev/null || true
        wait "$LIFELINE_PID" 2>/dev/null || true
    fi
    if [ -s "$LEASE_FILE" ]; then
        python3 "$RESOURCE_GUARD" release --lease-file "$LEASE_FILE" >/dev/null 2>&1 \
            || echo "Warning: could not release TLC resource reservation." >&2
    fi
    rm -rf "$CONTROL_DIR" "$METADIR"
    exit "$rc"
}
trap cleanup EXIT

publish_admission() {
    local status="$1"
    local owner_pid="$2"
    local output="$3"
    local status_file="${SPECULAR_TLC_ADMISSION_STATUS:-}"
    [ -n "$status_file" ] || return 0
    local tmp="${status_file}.$$.tmp"
    {
        printf '%s\n' "$status"
        printf '%s\n' "$owner_pid"
        printf '%s\n' "$output"
    } > "$tmp" && mv -f "$tmp" "$status_file"
}

process_running() {
    local pid="$1"
    local state
    [ -n "$pid" ] || return 1
    state="$(ps -o stat= -p "$pid" 2>/dev/null || true)"
    kill -0 "$pid" 2>/dev/null && [[ "$state" != Z* ]]
}

lifeline_watch() {
    trap - EXIT CHLD
    # After Java exits, the wrapper retires this reader without cancellation.
    trap 'exit 0' USR1
    # Ordinary worker cleanup signals the wrapper's whole process group. Keep
    # this last-resort cleanup alive long enough to stop a stubborn Java.
    trap 'trap "" TERM INT HUP; : > "$STOP_FILE"; stop_managed_owner 2>/dev/null; exit' TERM INT HUP
    printf 'ready\n' > "$LIFELINE_STATUS" || return 2
    # The worker alone holds the write end. A blocking shell read uses no
    # polling CPU and receives EOF even when that worker is SIGKILLed.
    IFS= read -r -u "$MANAGED_LIFELINE_FD" _ || true
    : > "$STOP_FILE"
    stop_managed_owner
}

managed_child_exit() {
    [ "$HANDLING_CHILD_EXIT" = false ] || return
    HANDLING_CHILD_EXIT=true
    local child owner_running=false lifeline_running=false watchdog_running=false
    # jobs and read are shell builtins. This runs only on child-exit events,
    # not on a timer. Bash 3.2 (macOS /bin/bash) never runs CHLD traps in
    # scripts, so there helper or watchdog loss goes unnoticed; worker loss is
    # still handled by the lifeline.
    jobs -pr > "$CONTROL_DIR/running-jobs"
    while IFS= read -r child; do
        [ "$child" != "$TLC_PID" ] || owner_running=true
        [ "$child" != "$LIFELINE_PID" ] || lifeline_running=true
        [ "$child" != "$WATCHDOG_PID" ] || watchdog_running=true
    done < "$CONTROL_DIR/running-jobs"
    if [ -n "$WATCHDOG_PID" ] && [ "$watchdog_running" = false ]; then
        wait "$WATCHDOG_PID" 2>/dev/null
        local watchdog_rc=$?
        WATCHDOG_PID=""
        if [ "$watchdog_rc" -eq 124 ]; then
            WATCHDOG_TIMED_OUT=true
        else
            WATCHDOG_FAILED=true
            echo "Error: TLC timeout watchdog exited unexpectedly; stopping TLC." >&2
        fi
        if [ "$owner_running" = true ]; then
            stop_managed_owner || true
        fi
    fi
    if [ "$owner_running" = true ] && [ "$lifeline_running" = false ]; then
        if [ ! -e "$STOP_FILE" ]; then
            LIFELINE_FAILED=true
            echo "Error: TLC lifeline helper exited unexpectedly; stopping TLC." >&2
        fi
        stop_managed_owner || true
    fi
    HANDLING_CHILD_EXIT=false
}

register_owner_with_stop_gate() {
    local gate_work_dir="${SPECULAR_STOP_GATE_WORK_DIR:-${SPECULAR_WORK_DIR:-}}"
    [ -n "$gate_work_dir" ] || return 0
    local registry_dir="$gate_work_dir/.stop-gate/background-pids"
    local registry_file="$registry_dir/${TLC_PID}.pid"
    local registry_tmp="$registry_dir/.${TLC_PID}.$$.owner.tmp"
    if mkdir -p "$registry_dir" \
        && printf '%s\n' "$TLC_PID" > "$registry_tmp" \
        && mv -f "$registry_tmp" "$registry_file"; then
        return 0
    fi
    rm -f "$registry_tmp" 2>/dev/null || true
    return 1
}

echo -e "${YELLOW}Executing Command:${NC}"
printf '%q ' "${TLC_CMD[@]}"
echo ""
echo ""

# The resource owner takes a lifetime flock in the shared run state, publishes
# admission, waits for START, and then execs Java without changing PID. The lock
# therefore remains held by Java even if this wrapper is SIGKILLed, and remains
# visible to admissions in other PID namespaces.
python3 "$RESOURCE_GUARD" owner \
    --heap "$MEMORY" \
    --offheap "$OFFHEAP_MEMORY" \
    --workers "$RESOLVED_WORKERS" \
    --workers-label "$WORKERS" \
    --lease-file "$LEASE_FILE" \
    --status-file "$OWNER_STATUS" \
    --report-file "$ADMISSION_OUTPUT_FILE" \
    --start-file "$START_FILE" \
    --stop-file "$STOP_FILE" \
    --parent-pid "$$" \
    --identity-file "$OWNER_IDENTITY" \
    -- "${TLC_CMD[@]}" > >(tee "$LOG_FILE") 2>&1 &
TLC_PID=$!

for _ in {1..600}; do
    if [ -s "$OWNER_STATUS" ]; then
        break
    fi
    if ! process_running "$TLC_PID"; then
        # The owner may publish its status and exit between the status probe
        # above and this liveness check. Prefer the published handshake so its
        # report follows the normal stdout path.
        if [ -s "$OWNER_STATUS" ]; then
            break
        fi
        wait "$TLC_PID" 2>/dev/null
        ADMISSION_RC=$?
        TLC_PID=""
        [ "$ADMISSION_RC" -ne 0 ] || ADMISSION_RC=2
        ADMISSION_OUTPUT="$(cat "$ADMISSION_OUTPUT_FILE" 2>/dev/null || true)"
        [ -n "$ADMISSION_OUTPUT" ] || ADMISSION_OUTPUT="TLC resource owner exited before publishing admission."
        printf '%s\n' "$ADMISSION_OUTPUT" >&2
        publish_admission rejected "" "$ADMISSION_OUTPUT" || true
        exit "$ADMISSION_RC"
    fi
    sleep 0.05
done

if [ ! -s "$OWNER_STATUS" ]; then
    ADMISSION_OUTPUT="TLC resource owner did not publish admission within 30 seconds."
    echo "Error: $ADMISSION_OUTPUT" >&2
    touch "$STOP_FILE"
    kill "$TLC_PID" 2>/dev/null || true
    wait "$TLC_PID" 2>/dev/null || true
    TLC_PID=""
    publish_admission rejected "" "$ADMISSION_OUTPUT" || true
    exit 2
fi

ADMISSION_RESULT="$(tr -d '[:space:]' < "$OWNER_STATUS")"
ADMISSION_OUTPUT="$(cat "$ADMISSION_OUTPUT_FILE" 2>/dev/null || true)"
printf '%s\n' "$ADMISSION_OUTPUT"

if [ "$ADMISSION_RESULT" != "admitted" ]; then
    touch "$STOP_FILE"
    publish_admission rejected "" "$ADMISSION_OUTPUT" || true
    wait "$TLC_PID" 2>/dev/null
    ADMISSION_RC=$?
    TLC_PID=""
    [ "$ADMISSION_RC" -ne 0 ] || ADMISSION_RC=2
    exit "$ADMISSION_RC"
fi

if [ "$TIMEOUT_SECONDS" -gt 0 ]; then
    python3 "$RESOURCE_GUARD" watchdog \
        --pid "$TLC_PID" \
        --seconds "$TIMEOUT_SECONDS" \
        --status-file "$WATCHDOG_STATUS" &
    WATCHDOG_PID=$!
    WATCHDOG_READY=false
    for _ in {1..100}; do
        if grep -qx 'ready' "$WATCHDOG_STATUS" 2>/dev/null; then
            WATCHDOG_READY=true
            break
        fi
        if ! process_running "$WATCHDOG_PID"; then
            wait "$WATCHDOG_PID" 2>/dev/null
            WATCHDOG_RC=$?
            WATCHDOG_PID=""
            WATCHDOG_ERROR="TLC timeout watchdog failed during startup (exit $WATCHDOG_RC)."
            echo "Error: $WATCHDOG_ERROR" >&2
            touch "$STOP_FILE"
            publish_admission rejected "" "$WATCHDOG_ERROR" || true
            wait "$TLC_PID" 2>/dev/null || true
            TLC_PID=""
            exit 2
        fi
        sleep 0.05
    done
    if [ "$WATCHDOG_READY" != true ]; then
        WATCHDOG_ERROR="TLC timeout watchdog did not become ready."
        echo "Error: $WATCHDOG_ERROR" >&2
        touch "$STOP_FILE"
        publish_admission rejected "" "$WATCHDOG_ERROR" || true
        exit 2
    fi
fi

# Establish the blocking reader before START. It holds neither the worker's
# write end nor its locks, so worker loss cannot leave cancellation unserved.
if [ -n "$MANAGED_WORKER_LOCK" ]; then
    lifeline_watch &
    LIFELINE_PID=$!
    printf '%s\n' "$LIFELINE_PID" > "$CONTROL_DIR/lifeline.pid"
    LIFELINE_READY=false
    for _ in {1..100}; do
        if grep -qx 'ready' "$LIFELINE_STATUS" 2>/dev/null \
            && process_running "$LIFELINE_PID"; then
            LIFELINE_READY=true
            break
        fi
        if ! process_running "$LIFELINE_PID"; then
            break
        fi
        sleep 0.05
    done
    if [ "$LIFELINE_READY" != true ]; then
        LIFELINE_ERROR="TLC lifeline helper did not become ready."
        echo "Error: $LIFELINE_ERROR" >&2
        touch "$STOP_FILE"
        publish_admission rejected "" "$LIFELINE_ERROR" || true
        exit 2
    fi
    eval "exec $MANAGED_LIFELINE_FD<&-"
fi

# The long-lived wrapper owns this registration instead of relying on the
# short-lived background launcher. Publish the stable holder/Java PID before
# START so even SIGKILL during launcher handoff cannot hide a live TLC from the
# agent stop gate.
if ! register_owner_with_stop_gate; then
    WATCHDOG_ERROR="could not register the TLC owner with the Specular stop gate."
    echo "Error: $WATCHDOG_ERROR" >&2
    touch "$STOP_FILE"
    publish_admission rejected "" "$WATCHDOG_ERROR" || true
    exit 2
fi

touch "$START_FILE"
if ! publish_admission admitted "$TLC_PID" "$ADMISSION_OUTPUT"; then
    echo "Error: could not report TLC admission to the background launcher." >&2
    exit 2
fi

WATCHDOG_FAILED=false
WATCHDOG_TIMED_OUT=false
LIFELINE_FAILED=false
HANDLING_CHILD_EXIT=false
if [ -n "$LIFELINE_PID" ]; then
    trap managed_child_exit CHLD
    managed_child_exit
elif [ -n "$WATCHDOG_PID" ]; then
    while process_running "$TLC_PID"; do
        if ! process_running "$WATCHDOG_PID"; then
            wait "$WATCHDOG_PID" 2>/dev/null
            WATCHDOG_RC=$?
            WATCHDOG_PID=""
            if [ "$WATCHDOG_RC" -eq 124 ]; then
                WATCHDOG_TIMED_OUT=true
            else
                WATCHDOG_FAILED=true
                echo "Error: TLC timeout watchdog exited while TLC was running (exit $WATCHDOG_RC); stopping TLC." >&2
                kill "$TLC_PID" 2>/dev/null || true
            fi
            break
        fi
        sleep 0.1
    done
fi

wait "$TLC_PID"
EXIT_CODE=$?
trap - CHLD
TLC_PID=""
if [ -n "$LIFELINE_PID" ]; then
    kill -USR1 %lifeline_watch 2>/dev/null || true
    wait "$LIFELINE_PID" 2>/dev/null || true
    LIFELINE_PID=""
    # Cancellation is not success even if Java handles SIGTERM with exit 0.
    [ ! -e "$STOP_FILE" ] || EXIT_CODE=143
fi
WATCHDOG_STOPPED=false
# A watchdog that already fired is only finishing its own exit; let it report 124.
if [ -n "$WATCHDOG_PID" ] && process_running "$WATCHDOG_PID" \
    && ! grep -qx 'timed-out' "$WATCHDOG_STATUS" 2>/dev/null; then
    kill "$WATCHDOG_PID" 2>/dev/null || true
    WATCHDOG_STOPPED=true
fi
if [ -n "$WATCHDOG_PID" ]; then
    wait "$WATCHDOG_PID" 2>/dev/null
    WATCHDOG_RC=$?
    WATCHDOG_PID=""
    if [ "$WATCHDOG_STOPPED" != true ]; then
        if [ "$WATCHDOG_RC" -eq 124 ]; then
            WATCHDOG_TIMED_OUT=true
        elif [ "$WATCHDOG_RC" -ne 0 ]; then
            WATCHDOG_FAILED=true
            echo "Error: TLC timeout watchdog failed (exit $WATCHDOG_RC)." >&2
        fi
    fi
fi
if [ "$WATCHDOG_FAILED" = true ] || [ "$LIFELINE_FAILED" = true ]; then
    EXIT_CODE=2
elif [ "$WATCHDOG_TIMED_OUT" = true ]; then
    EXIT_CODE=124
fi
# Drain the process-substitution tee before printing the final status.
wait 2>/dev/null || true

echo ""
echo -e "${GREEN}================================${NC}"
if [ $EXIT_CODE -eq 0 ]; then
    echo -e "${GREEN}✓ Completed successfully${NC}"
    if [ "$SIMULATE_MODE" = true ]; then
        echo -e "${GREEN}Traces generated at: $SIMULATE_FILE*${NC}"
    else
        echo -e "${GREEN}No errors found${NC}"
    fi
elif [ $EXIT_CODE -eq 124 ]; then
    echo -e "${YELLOW}⚠ Timed out${NC}"
elif [ $EXIT_CODE -eq 12 ]; then
    echo -e "${YELLOW}⚠ Invariant violation found!${NC}"
    echo -e "${YELLOW}Please check log: $LOG_FILE${NC}"
else
    echo -e "${YELLOW}⚠ Exited abnormally (exit code: $EXIT_CODE)${NC}"
fi
echo -e "${GREEN}================================${NC}"

exit $EXIT_CODE
__SPECULAR_FILE_END__
cat > 'scripts/tlc/tlc_coverage.py' <<'__SPECULAR_FILE_END__'
#!/usr/bin/env python3
"""
TLC Coverage Analysis Tool

Collects and analyzes TLC coverage statistics for TLA+ specifications.
Supports both trace validation and model checking modes.

Coverage Definitions:
- Top-level statements: Only count statements that are not nested (no leading '|')
- All statements: Count all statements including nested sub-expressions

Examples:
    # Trace validation (top-level statements only)
    python tlc_coverage.py trace \\
        --spec-dir ./spec --trace-dir ./traces \\
        --modules etcdraft --exclude-range etcdraft:600-650

    # Trace validation (all statements including nested)
    python tlc_coverage.py trace --spec-dir ./spec --trace-dir ./traces --all

    # Model checking
    python tlc_coverage.py model --spec-dir ./spec \\
        --spec-file MCetcdraft.tla --config-file MCetcdraft.cfg

    # Compare two specs
    python tlc_coverage.py compare \\
        --spec-dir1 ./spec1 --trace-dir1 ./traces1 \\
        --spec-dir2 ./spec2 --trace-dir2 ./traces2
"""

import argparse
import os
import re
import subprocess
from collections import defaultdict
from dataclasses import dataclass, field
from pathlib import Path

# Default paths (relative to script location)
SCRIPT_DIR = Path(__file__).parent
DEFAULT_TLA_JAR = SCRIPT_DIR.parent / "lib" / "tla2tools.jar"
DEFAULT_COMMUNITY_JAR = SCRIPT_DIR.parent / "lib" / "CommunityModules-deps.jar"

# Regex to parse TLC coverage output
COVERAGE_PATTERN = re.compile(r"line (\d+), col (\d+) to line (\d+), col (\d+) of module (\w+)>?:\s*(\d+)")


@dataclass
class CoverageResult:
    """Results of coverage analysis."""

    total: int = 0
    covered: int = 0
    uncovered_lines: dict[str, set[int]] = field(default_factory=lambda: defaultdict(set))

    @property
    def pct(self) -> float:
        return self.covered / self.total * 100 if self.total > 0 else 0.0

    @property
    def uncovered(self) -> int:
        return self.total - self.covered


def parse_exclude_range(spec: str) -> tuple[str, int, int]:
    """Parse 'module:start-end' format."""
    if ":" not in spec:
        raise ValueError(f"Invalid format: {spec}. Expected 'module:start-end'")
    module, range_str = spec.split(":", 1)
    if "-" not in range_str:
        raise ValueError(f"Invalid range: {range_str}. Expected 'start-end'")
    start, end = range_str.split("-", 1)
    return module, int(start), int(end)


def run_tlc(
    spec_dir: Path,
    spec_file: str,
    config_file: str,
    tla_jar: Path,
    trace_file: Path | None = None,
    timeout: int = 300,
    community_jar: Path | None = None,
) -> str:
    """Run TLC with coverage enabled."""
    env = os.environ.copy()
    if trace_file:
        env["JSON"] = str(trace_file.resolve())

    # Build classpath: tla2tools.jar + optional CommunityModules (absolute paths)
    cp = str(tla_jar.resolve())
    if community_jar and community_jar.exists():
        cp = f"{tla_jar.resolve()}:{community_jar.resolve()}"

    cmd = [
        "java",
        "-cp",
        cp,
        "tlc2.TLC",
        "-coverage",
        "0",
        "-config",
        config_file,
        "-noTE",
    ]
    # For trace validation, suppress deadlock checking (trace terminates naturally)
    if trace_file:
        cmd.append("-deadlock")
    cmd.append(spec_file)

    result = subprocess.run(cmd, cwd=spec_dir, env=env, capture_output=True, text=True, timeout=timeout)
    return result.stdout + result.stderr


def parse_coverage(
    output: str, modules: set[str], exclude_ranges: dict[str, list[tuple[int, int]]], top_level_only: bool = True
) -> dict[tuple, int]:
    """Parse TLC coverage output."""
    coverage = {}

    for line in output.split("\n"):
        is_nested = line.lstrip().startswith("|")
        if top_level_only and is_nested:
            continue

        clean_line = line.lstrip(" |")
        match = COVERAGE_PATTERN.search(clean_line)
        if not match:
            continue

        line_start = int(match.group(1))
        col_start = int(match.group(2))
        line_end = int(match.group(3))
        col_end = int(match.group(4))
        module = match.group(5)
        count = int(match.group(6))

        # Filter by modules
        if modules and module not in modules:
            continue

        # Skip excluded ranges
        if module in exclude_ranges:
            skip = any(start <= line_start <= end for start, end in exclude_ranges[module])
            if skip:
                continue

        key = (module, line_start, col_start, line_end, col_end)
        coverage[key] = max(coverage.get(key, 0), count)

    return coverage


def analyze_traces(
    spec_dir: Path,
    trace_dir: Path,
    spec_file: str,
    config_file: str,
    tla_jar: Path,
    modules: set[str],
    exclude_ranges: dict[str, list[tuple[int, int]]],
    top_level_only: bool,
    timeout: int,
    verbose: bool,
    community_jar: Path | None = None,
) -> CoverageResult:
    """Analyze coverage across multiple trace files."""
    trace_files = sorted(trace_dir.glob("*.ndjson"))
    if verbose:
        print(f"Found {len(trace_files)} trace files\n")

    all_stmts: dict[tuple, int] = {}

    for i, tf in enumerate(trace_files, 1):
        if verbose:
            print(f"[{i:2d}/{len(trace_files)}] {tf.name}...", end=" ", flush=True)
        try:
            output = run_tlc(spec_dir, spec_file, config_file, tla_jar, tf, timeout, community_jar=community_jar)
            if "Model checking completed" not in output and "states generated" not in output:
                if verbose:
                    print("FAILED")
                continue

            cov = parse_coverage(output, modules, exclude_ranges, top_level_only)
            for key, count in cov.items():
                all_stmts[key] = max(all_stmts.get(key, 0), count)

            if verbose:
                c = sum(1 for v in cov.values() if v > 0)
                print(f"OK ({c}/{len(cov)} = {c / len(cov) * 100:.1f}%)" if cov else "OK (empty)")

        except subprocess.TimeoutExpired:
            if verbose:
                print("TIMEOUT")
        except Exception as e:
            if verbose:
                print(f"ERROR: {e}")

    return build_result(all_stmts)


def analyze_model(
    spec_dir: Path,
    spec_file: str,
    config_file: str,
    tla_jar: Path,
    modules: set[str],
    exclude_ranges: dict[str, list[tuple[int, int]]],
    top_level_only: bool,
    timeout: int,
) -> CoverageResult:
    """Analyze coverage from model checking."""
    output = run_tlc(spec_dir, spec_file, config_file, tla_jar, timeout=timeout)
    cov = parse_coverage(output, modules, exclude_ranges, top_level_only)
    return build_result(cov)


def build_result(stmts: dict[tuple, int]) -> CoverageResult:
    """Build CoverageResult from statements dict."""
    result = CoverageResult()
    result.total = len(stmts)
    result.covered = sum(1 for c in stmts.values() if c > 0)
    for key, count in stmts.items():
        if count == 0:
            result.uncovered_lines[key[0]].add(key[1])
    return result


def print_result(result: CoverageResult, title: str):
    """Print coverage result."""
    print(f"\n{'=' * 70}")
    print(title)
    print("=" * 70)
    print(f"Total statements:     {result.total}")
    print(f"Covered statements:   {result.covered}")
    print(f"Uncovered statements: {result.uncovered}")
    print(f"\nCOVERAGE: {result.pct:.2f}%")

    if result.uncovered_lines:
        print(f"\n{'-' * 70}")
        print("UNCOVERED LINES BY MODULE")
        print("-" * 70)
        for module in sorted(result.uncovered_lines.keys()):
            lines = sorted(result.uncovered_lines[module])
            print(f"\n{module}.tla ({len(lines)} lines):")
            print(f"  {lines}")


def print_comparison(r1: CoverageResult, r2: CoverageResult, n1: str, n2: str):
    """Print comparison of two results."""
    print(f"\n{'=' * 70}")
    print("COVERAGE COMPARISON")
    print("=" * 70)
    print(f"{'Metric':<25} {n1:>20} {n2:>20}")
    print("-" * 70)
    print(f"{'Total statements':<25} {r1.total:>20} {r2.total:>20}")
    print(f"{'Covered statements':<25} {r1.covered:>20} {r2.covered:>20}")
    print(f"{'Uncovered statements':<25} {r1.uncovered:>20} {r2.uncovered:>20}")
    print(f"{'Coverage %':<25} {r1.pct:>19.2f}% {r2.pct:>19.2f}%")
    print("-" * 70)
    print(f"{'Difference':<25} {'':<20} {r2.pct - r1.pct:>+19.2f}%")


def main():
    parser = argparse.ArgumentParser(
        description="TLC Coverage Analysis Tool", formatter_class=argparse.RawDescriptionHelpFormatter, epilog=__doc__
    )
    parser.add_argument("--tla-jar", default=str(DEFAULT_TLA_JAR), help="Path to tla2tools.jar")
    parser.add_argument("--community-jar", default=str(DEFAULT_COMMUNITY_JAR), help="Path to CommunityModules-deps.jar")
    parser.add_argument("--timeout", type=int, default=300, help="TLC timeout in seconds")

    sub = parser.add_subparsers(dest="cmd", required=True)

    # Trace mode
    p_trace = sub.add_parser("trace", help="Trace validation coverage")
    p_trace.add_argument("--spec-dir", required=True, help="Spec directory")
    p_trace.add_argument("--trace-dir", required=True, help="Traces directory")
    p_trace.add_argument("--spec-file", default="Traceetcdraft.tla")
    p_trace.add_argument("--config-file", default="Traceetcdraft.cfg")
    p_trace.add_argument("--modules", nargs="+", default=[], help="Modules to include")
    p_trace.add_argument(
        "--exclude-range", nargs="*", default=[], help="Exclude ranges: module:start-end (e.g., etcdraft:600-650)"
    )
    p_trace.add_argument("--all", action="store_true", help="Include nested statements")
    p_trace.add_argument("--quiet", action="store_true")

    # Model mode
    p_model = sub.add_parser("model", help="Model checking coverage")
    p_model.add_argument("--spec-dir", required=True)
    p_model.add_argument("--spec-file", default="MCetcdraft.tla")
    p_model.add_argument("--config-file", default="MCetcdraft.cfg")
    p_model.add_argument("--modules", nargs="+", default=[])
    p_model.add_argument("--exclude-range", nargs="*", default=[])
    p_model.add_argument("--all", action="store_true")

    # Compare mode
    p_cmp = sub.add_parser("compare", help="Compare two specs")
    p_cmp.add_argument("--spec-dir1", required=True)
    p_cmp.add_argument("--spec-dir2", required=True)
    p_cmp.add_argument("--trace-dir1", help="Trace dir for spec1 (omit for model checking)")
    p_cmp.add_argument("--trace-dir2", help="Trace dir for spec2 (omit for model checking)")
    p_cmp.add_argument("--spec-file1", default="Traceetcdraft.tla")
    p_cmp.add_argument("--spec-file2", default="Traceetcdraft.tla")
    p_cmp.add_argument("--config-file1", default="Traceetcdraft.cfg")
    p_cmp.add_argument("--config-file2", default="Traceetcdraft.cfg")
    p_cmp.add_argument("--modules1", nargs="+", default=[])
    p_cmp.add_argument("--modules2", nargs="+", default=[])
    p_cmp.add_argument("--exclude-range1", nargs="*", default=[])
    p_cmp.add_argument("--exclude-range2", nargs="*", default=[])
    p_cmp.add_argument("--all", action="store_true")

    args = parser.parse_args()
    tla_jar = Path(args.tla_jar)
    community_jar = Path(args.community_jar)

    if args.cmd == "trace":
        exclude = defaultdict(list)
        for spec in args.exclude_range:
            m, s, e = parse_exclude_range(spec)
            exclude[m].append((s, e))

        result = analyze_traces(
            Path(args.spec_dir),
            Path(args.trace_dir),
            args.spec_file,
            args.config_file,
            tla_jar,
            set(args.modules),
            dict(exclude),
            not args.all,
            args.timeout,
            not args.quiet,
            community_jar=community_jar,
        )
        print_result(result, "TRACE VALIDATION COVERAGE")

    elif args.cmd == "model":
        exclude = defaultdict(list)
        for spec in args.exclude_range:
            m, s, e = parse_exclude_range(spec)
            exclude[m].append((s, e))

        result = analyze_model(
            Path(args.spec_dir),
            args.spec_file,
            args.config_file,
            tla_jar,
            set(args.modules),
            dict(exclude),
            not args.all,
            args.timeout,
        )
        print_result(result, "MODEL CHECKING COVERAGE")

    elif args.cmd == "compare":
        exc1 = defaultdict(list)
        for spec in args.exclude_range1:
            m, s, e = parse_exclude_range(spec)
            exc1[m].append((s, e))

        exc2 = defaultdict(list)
        for spec in args.exclude_range2:
            m, s, e = parse_exclude_range(spec)
            exc2[m].append((s, e))

        top_level = not args.all

        if args.trace_dir1:
            r1 = analyze_traces(
                Path(args.spec_dir1),
                Path(args.trace_dir1),
                args.spec_file1,
                args.config_file1,
                tla_jar,
                set(args.modules1),
                dict(exc1),
                top_level,
                args.timeout,
                True,
            )
        else:
            r1 = analyze_model(
                Path(args.spec_dir1),
                args.spec_file1,
                args.config_file1,
                tla_jar,
                set(args.modules1),
                dict(exc1),
                top_level,
                args.timeout,
            )

        if args.trace_dir2:
            r2 = analyze_traces(
                Path(args.spec_dir2),
                Path(args.trace_dir2),
                args.spec_file2,
                args.config_file2,
                tla_jar,
                set(args.modules2),
                dict(exc2),
                top_level,
                args.timeout,
                True,
            )
        else:
            r2 = analyze_model(
                Path(args.spec_dir2),
                args.spec_file2,
                args.config_file2,
                tla_jar,
                set(args.modules2),
                dict(exc2),
                top_level,
                args.timeout,
            )

        print_comparison(r1, r2, Path(args.spec_dir1).name, Path(args.spec_dir2).name)


if __name__ == "__main__":
    main()
__SPECULAR_FILE_END__
cat > 'scripts/tlc/validate.sh' <<'__SPECULAR_FILE_END__'
#!/usr/bin/env bash

# Use fixed tool directory to avoid re-downloading
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TOOLDIR="${TOOLDIR:-$(cd "$SCRIPT_DIR/../.." && pwd)/lib}"
STATEDIR="$(mktemp -d)"
trap 'rm -rf "$STATEDIR"' EXIT

LOG_TO_FILE=false
PARALLEL=$(nproc)

function show_usage {
    echo "usage: validate.sh [-p <parallel>] [-l] -s <spec> -c <config> <trace files>">&2
}

function install_tlaplus {
    if [ -f "${TOOLDIR}/tla2tools.jar" ] && [ -f "${TOOLDIR}/CommunityModules-deps.jar" ]; then
        echo "Using existing TLA+ tools from ${TOOLDIR}"
    else
        echo -n "Downloading TLA+ tools ... "
        mkdir -p ${TOOLDIR}
        wget -qN https://nightly.tlapl.us/dist/tla2tools.jar -P ${TOOLDIR}
        wget -qN https://github.com/tlaplus/CommunityModules/releases/latest/download/CommunityModules-deps.jar -P ${TOOLDIR}
        echo "done."
    fi
}

function colored_text {
    color=$1
    text=$2

    case $color in
        "red")
            echo $"\033[0;31m$text\033[0m"
        ;;

        "green")
            echo "\033[0;32m$text\033[0m"
        ;;

        *)
            echo text
        ;;
    esac
}

function validate {
    local id=${1}
    local trace=${2}
    local spec=${3}
    local config=${4}
    local tooldir=${5}
    local statedir=${6}
    local log_to_file=${7}
    local log=""

    if [ "${log_to_file}" = "true" ]; then
        log="$(dirname "${config}")/$(basename "${config%.*}").log"
        mkdir -p "$(dirname "${log}")"
    fi
    mkdir -p "${statedir}"

    set -o pipefail
    if [ "${log_to_file}" = "true" ]; then
        env JSON="${trace}" java -XX:+UseParallelGC -cp ${tooldir}/tla2tools.jar:${tooldir}/CommunityModules-deps.jar tlc2.TLC -config "${config}" "${spec}" -lncheck final -metadir "${statedir}" -fpmem 0.9 2>&1 | tee "${log}" | sed -nuE "s/<<\"Progress %:\", ([0-9]{1,2})>>$/${id} \1/p"
        local tlc_status=${PIPESTATUS[0]}
    else
        env JSON="${trace}" java -XX:+UseParallelGC -cp ${tooldir}/tla2tools.jar:${tooldir}/CommunityModules-deps.jar tlc2.TLC -config "${config}" "${spec}" -lncheck final -metadir "${statedir}" -fpmem 0.9 2>&1 | sed -nuE "s/<<\"Progress %:\", ([0-9]{1,2})>>$/${id} \1/p"
        local tlc_status=${PIPESTATUS[0]}
    fi

    if [ "${tlc_status}" -eq 0 ]; then
        echo "${id} 100"
    else
        echo "${id} -1"
    fi
}

function show_progress {
    p=0
    r=100
    total=${#trace_files[@]}
    pending=0
    running=0
    for i in ${!trace_files[@]}; do
        if [ "${result[$i]}" = "success" ] && [ "${printed[$i]}" = "" ]; then
            p=$((p+100))
            echo -e ${trace_files[$i]} "-" $(colored_text "green" "PASS") "\033[0K"
            printed[$i]="true"
        elif [ "${result[$i]}" = "fail" ] && [ "${printed[$i]}" = "" ]; then
            p=$((p+100))
            echo -e ${trace_files[$i]} "-" $(colored_text "red" "FAIL") "\033[0K"
            printed[$i]="true"
        elif [ "${result[$i]}" = "" ]; then
            p=$((p+progress[$i]))
            if [ $((progress[$i])) -gt 0 ]; then
                running=$((running+1))
            else 
                pending=$((pending+1))
            fi
        else 
            p=$((p+100))
        fi 
    done
    if [ $((running+pending)) -gt 0 ]; then 
        bar_len=$(($(tput cols) - 45))
        p=$((p/total))
        p_bar=$((p*bar_len/100))
        r_bar=$((bar_len-p_bar))
        completed=$(printf "%${p_bar}s" | tr " " "#")
        remaining=$(printf "%${r_bar}s" | tr " " ".")
        
        echo -ne "  [${completed}${remaining}] running: ${running} pending: $((pending)) progress: ${p}%\r"
    fi
}

while getopts :hls:c:p: flag
do
    case "${flag}" in
        s) SPEC=${OPTARG};;
        c) CONFIG=${OPTARG};;
        l) LOG_TO_FILE=true;;
        p) PARALLEL=${OPTARG};;
        h|*) show_usage; exit 1;; 
    esac
done

shift $(($OPTIND -1))
trace_files=("$@")
printed=()
progress=()
result=()

if [ ! "$SPEC" ] || [ ! "$CONFIG" ] || [ ! "$trace_files" ] 
then
    show_usage
    exit 1
fi

echo "spec: ${SPEC}"
echo "config: ${CONFIG}"

install_tlaplus

total=${#trace_files[@]}
SECONDS=0

export -f validate
while read line; do
    tokens=(${line// / })
    id=${tokens[0]}
    p=${tokens[1]}
    progress[$id]=$p
    if [ "${p}" = 100 ] && [ "${result[$id]}" = "" ]; then
        result[$id]="success"
        show_progress
    elif [ "${p}" = -1 ] && [ "${result[$id]}" = "" ]; then
        result[$id]="fail"
        show_progress
    fi

    if [ "${SECONDS}" -ge 2 ]; then
        show_progress
        SECONDS=0
    fi    
done < \
<(for i in ${!trace_files[@]}; do 
    progress[$i]=0
    echo $i ${trace_files[$i]}
done | \
xargs -I{} -P ${PARALLEL} bash -c 'validate $@' _ {} $SPEC $CONFIG $TOOLDIR $STATEDIR $LOG_TO_FILE)


passed=0
for s in ${result[@]}; do
    if [ "$s" = "success" ]; then 
        passed=$((passed+1))
    fi
done

echo -e "$passed of $total trace(s) passed"

if [ $passed -lt $total ]; then 
    exit 1
fi
__SPECULAR_FILE_END__
cat > 'skills/bug-classification/SKILL.md' <<'__SPECULAR_FILE_END__'
---
name: bug-classification
description: "Final reporting for Phase 4a results. Classify severity in bug-severity.md, then write a concise human-readable findings fragment for summary.md."
---

Read `guide.md` for the complete reporting methodology and both required output contracts.
__SPECULAR_FILE_END__
cat > 'skills/bug-classification/guide.md' <<'__SPECULAR_FILE_END__'
# Bug Classification and Findings Summary

Turn the final Phase 4a report into two final reporting artifacts. Complete them in order:

1. Classify every entry by external impact in `bug-severity.md`.
2. Write a concise, human-readable findings fragment in `.summary-findings.md`.

Finish and validate the severity classification before starting the findings fragment. Do not weaken, abbreviate, or otherwise change the classification task to make room for the second output.

## Scope

- **Input**: `<work_dir>/confirmed-bugs.md` — every entry already has a Phase 4 Status and supporting evidence.
- **Outputs**:
  - `<work_dir>/bug-severity.md` — a single table with one row per input entry.
  - `<work_dir>/.summary-findings.md` — a short result narrative consumed by the user-facing `summary.md`.
- **You do not**: write new bug analysis, change reproduction status, reject bugs, re-do investigation, or modify `confirmed-bugs.md`.

Classify each status exactly as follows:

| Phase 4 status | Class | Phase 4b action |
|---|---|---|
| `REPRODUCED` | bug | Assign `Critical` / `High` / `Medium` / `Low`. |
| `ENV_LIMITED`, `MASKED` | finding | Assign `Critical` / `High` / `Medium` / `Low` from the argued or masked consequence. Preserve the finding status; do not call it reproduced. |
| `FALSE POSITIVE`, `NEEDS MORE INFO`, `DROPPED`, `PENDING REPAIR`, `DEFERRED`, `INCOMPLETE` | disposition | Assign no severity (`—`). Record the disposition without turning it into a bug or finding. |

## Severity rubric

Severity is a property of **what the defect does to the system**, not of how easy it was to reproduce. An `ENV_LIMITED` finding can still be Critical when its sound production-impact argument establishes Critical harm. A `MASKED` finding is classified by the consequence the real defect would expose if the named mask were absent; keep the mask explicit in the reasoning.

| Tier | When to assign |
|---|---|
| **Critical** | Externally observable corruption, crash, hang, or deadlock with persistent client-side impact and no automatic recovery. Examples: data inconsistency across replicas after a single fault, signature verification failure on legitimate input, election that elects two leaders, lost-wakeup deadlock under realistic concurrency. |
| **High** | Externally observable but bounded harm OR internal invariant violation that demonstrably propagates to external effect. Examples: single failed response a client can retry, recoverable hang that times out, off-by-one that affects one slot/round, term-monotonicity break on crash-restart, missing leader check, missing quorum check, panic on attacker-controlled input. |
| **Medium** | Internal invariant violation without a directly demonstrated external effect, but with downstream risk. Examples: commit idempotency missing (re-commit produces same result so no harm today, but future code change could expose), ordering non-determinism (HashMap iteration), cache freshness gap (downstream read might be stale under specific composition). |
| **Low** | Hygiene / defensive coding gap / hardening recommendation. Examples: unused defensive guard, redundant lock, code-smell that the surrounding code already catches before any state escapes, deprecated path that is reachable but caught by a downstream guard. |

When in doubt between two tiers, prefer the higher tier and explain the uncertainty in the Reasoning. The downstream submission filter will downgrade if needed; over-classification is recoverable, under-classification is not.

## Severity is independent of reproduction status

This is the central rule that separates classification from confirmation:

- A **REPRODUCED Critical** bug → primary submission.
- A **REPRODUCED Low** bug → record but probably not submitted.
- An **ENV_LIMITED Critical** finding → Critical severity, while remaining explicitly unreproduced in this environment.
- A **MASKED Medium** finding → Medium severity, while naming the mechanism that currently masks the consequence.
- A disposition (`FALSE POSITIVE`, `NEEDS MORE INFO`, `DROPPED`, `PENDING REPAIR`, `DEFERRED`, or `INCOMPLETE`) → no severity (`—`).

## Classification process

For each entry in `confirmed-bugs.md`:

1. Read the entry's Status and its available Description, Trigger scenario, Developer intent investigation, Reproduction result, and Recommendation fields.
2. If its status is `REPRODUCED`, `ENV_LIMITED`, or `MASKED`, identify the **worst observable consequence** the defect enables under realistic conditions. "Realistic" means: code path is reachable from the system's public interface, faults assumed are within the system's stated fault model, attacker capability (if Byzantine) is within the model's threat model.
3. For those bugs/findings, match to the rubric and write a 1–2 sentence Reasoning that names the consequence and the conditions under which it appears. For `ENV_LIMITED`, cite the production-impact argument; for `MASKED`, name the mask.
4. For every other status, use Severity `—` and briefly state that the Phase 4 disposition is not severity-bearing. Do not re-decide it.

Do not re-do Phase 4a's investigation. If you find that Phase 4a's Status is wrong, do not change it — note the concern in the Reasoning and leave the Status alone. Phase 4a is the authority on Status; Phase 4b is the authority on Severity.

## Severity output schema

Write to `<work_dir>/bug-severity.md` with exactly this structure:

```markdown
# Severity Classification — <case>

## Summary

- Total entries: N
- Reproduced bugs: N
- Severity-bearing findings: N
- Critical: N
- High: N
- Medium: N
- Low: N
- No-severity dispositions: N

## Per-entry classification

| Entry | Finding | Status | Severity | Reasoning |
|-------|---------|--------|----------|-----------|
| 1     | MC-1 | REPRODUCED | High | <worst consequence + reachability> |
| 2     | MC-2 | ENV_LIMITED | Critical | <production consequence + named environment limit> |
| 3     | MC-3 | MASKED | Medium | <consequence + named mask> |
| 4     | MC-4 | FALSE POSITIVE | — | <non-severity disposition> |
```

- **Entry** column: integer matching `## Entry N:` headers in `confirmed-bugs.md`. One row per entry, no merging, no skipping.
- **Finding** column: copy the stable finding id from the matching `Finding` table row or `- **Finding ID**:` field.
- **Status** column: copy the entry's `Status` field verbatim, including an RR suffix or defer reason when present. Categorize it by its leading canonical status token.
- **Severity** column: one of `Critical` / `High` / `Medium` / `Low` for `REPRODUCED`, `ENV_LIMITED`, and `MASKED`; exactly `—` for every disposition status.
- **Reasoning** column: for a bug/finding, name the consequence and trigger surface; for a disposition, briefly state why it has no severity. Avoid restating the entry verbatim.

The Summary section at the top is mandatory. `Total entries = Reproduced bugs + Severity-bearing findings + No-severity dispositions`, and `Critical + High + Medium + Low = Reproduced bugs + Severity-bearing findings`.

## Classification boundaries

- **Do not modify `confirmed-bugs.md`.** It is read-only input.
- **Do not add entries** that are not already in `confirmed-bugs.md`. If you notice a bug Phase 4a missed, note it in a separate file or skip it — classifier is not the place to introduce new findings.
- **Do not change `Status`**, even if you disagree. Note the concern in Reasoning if you must.
- **Do not write Phase 4a-style content** (no code audit, no developer-intent investigation, no reproduction scripts). Classification is a fast read-and-judge pass.
- **Do not invent intermediate tiers** (no "High-but-edge-case" or "Critical-only-under-attack"). Pick one of the four tiers; capture the nuance in Reasoning.
- **Do not lower severity because an impact-bearing finding is unreproduced or masked.** See "Severity is independent of reproduction status".

## Edge cases

- **Composition bugs**: a bug whose impact only manifests when combined with another bug. Classify on the combined impact, not on the individual bug's surface. Note the composition in Reasoning.
- **Byzantine-only bugs**: in BFT systems, a bug exploitable only by a Byzantine node within the threat model is still High / Critical depending on impact. Honest-only failure modes typically rank lower.
- **Liveness vs safety**: a liveness violation (deadlock, livelock, starvation) under realistic load is at least High. A safety violation is at least High (often Critical).
- **Documented design vs bug**: if Phase 4a set `FALSE POSITIVE`, use `—`; if Phase 4a kept it `REPRODUCED`, classify on its actual impact and let Reasoning note the disagreement.
- **Entry count mismatch**: if `confirmed-bugs.md` has 8 `## Entry N:` headers, the output table must have 8 rows. Preserve the input identifiers; do not silently repair the Phase 4 report.

## Severity validation checklist

Before finishing, verify:

- One row per `## Entry N:` header in `confirmed-bugs.md` (no missing, no extra).
- Every Severity is one of `Critical` / `High` / `Medium` / `Low` / `—`.
- Every `REPRODUCED`, `ENV_LIMITED`, or `MASKED` row has a four-tier Severity.
- Every `FALSE POSITIVE`, `NEEDS MORE INFO`, `DROPPED`, `PENDING REPAIR`, `DEFERRED`, or `INCOMPLETE` row has Severity `—`.
- Every non-`—` Reasoning names at least one consequence (what goes wrong) and one surface (where it's triggerable from).
- Summary entry classes add up to Total entries, and severity counts add up to reproduced bugs plus severity-bearing findings.
- `confirmed-bugs.md` is unchanged (mtime not bumped, content not edited).

Only after every check above passes, write `.summary-findings.md`.

## Findings summary

The findings fragment gives a reader the final result without repeating the full confirmation report. Base it only on statements explicitly supported by `confirmed-bugs.md`. Do not use `bug-severity.md` as a source for this fragment.

Include every entry whose leading canonical Status is `REPRODUCED`, `MASKED`, or `ENV_LIMITED`. For each entry, provide:

- the stable finding ID;
- the title;
- the canonical Status;
- one sentence describing the practical impact; and
- one short evidence note when the report explicitly states how the result was reproduced, constrained, or masked.

Count all other dispositions together. Do not list or describe those entries individually.

Evidence notes must use plain language. For example, state that a result was exercised through a public API, required controlled timing or component state, could not be exercised because a named dependency was unavailable, or is repaired by a named existing mechanism. Do not use internal reproduction tiers or levels.

### Findings fragment schema

Write `.summary-findings.md` with exactly this section order:

```markdown
<one short paragraph stating the final status counts and the main practical conclusion supported by the report>

## Findings

- **<ID> — <title>** — Status: `<REPRODUCED | MASKED | ENV_LIMITED>`. Impact: <one sentence>. Evidence: <explicit evidence note>.
- Other dispositions: <N>.

## Validation limits

- <important limitation explicitly recorded in confirmed-bugs.md>
```

Omit `Evidence:` from an item when `confirmed-bugs.md` does not support a clear evidence note. When there are no impact-bearing entries, say so under `## Findings` and still report the disposition count. When the input records no finding-specific validation limits, write `No finding-specific validation limits were recorded.` under `## Validation limits`.

The validation-limits section may summarize unavailable dependencies, component-only validation, controlled preconditions or timing, and named masking or recovery behavior already recorded in the input. Do not inspect logs or modeling artifacts to infer additional limitations.

### Findings fragment boundaries

- Do not include Severity labels, severity counts, or severity reasoning.
- Do not include internal reproduction tiers or levels.
- Do not include URLs, Markdown links, source paths, or heading anchors.
- Do not add trigger steps, code locations, repair advice, or new technical analysis.
- Do not choose only the most important findings; include every `REPRODUCED`, `MASKED`, and `ENV_LIMITED` entry.
- Do not soften `MASKED` or `ENV_LIMITED` into `REPRODUCED`; preserve the canonical Status.
- Do not copy detailed report prose when one clear sentence will do.

## Findings summary validation checklist

Before finishing, verify:

- A short paragraph with the final status counts and main practical conclusion appears before `## Findings`.
- `## Findings` appears before `## Validation limits`.
- Every `REPRODUCED`, `MASKED`, and `ENV_LIMITED` input entry appears exactly once with its ID, title, Status, and practical impact.
- Other dispositions appear only as a combined count.
- Every evidence statement and validation limit is explicitly supported by `confirmed-bugs.md`.
- No Severity, internal reproduction level, URL, or Markdown link appears in the fragment.
- `bug-severity.md` remains complete and unchanged after its validation.
- `confirmed-bugs.md` remains unchanged.
__SPECULAR_FILE_END__
cat > 'skills/bug-confirmation/SKILL.md' <<'__SPECULAR_FILE_END__'
---
name: bug-confirmation
description: "Bug confirmation and reproduction. Use when: (1) a bug has been found by model checking and needs code-level validation, (2) reproducing a bug in the real system to confirm it is not a false positive, (3) assessing whether a TLA+ counterexample maps to a real triggerable scenario."
---

Read `guide.md` for the full workflow methodology.
__SPECULAR_FILE_END__
cat > 'skills/bug-confirmation/guide.md' <<'__SPECULAR_FILE_END__'
# Bug Confirmation and Reproduction

Confirm that ONE finding — from model checking or code review — is a real bug, then reproduce it in the actual system. This skill is **single-finding**: it is the methodology for the one finding you are handed. Confirming a whole batch — consolidate the sources, apply this skill to each finding, then aggregate — is a thin loop the pipeline wraps around it (the parallel mode does it in code; the single-agent mode via an orchestration prompt). This file adds no batch logic.

## Flow

The finding goes through two phases in order: investigation (Phase 1) and reproduction (Phase 2). **Phase 1 only gathers evidence** (into `investigation.md`) and makes NO verdict — with one exception, the single pre-filter below. **The verdict is decided after Phase 2**, from the investigation record plus the reproduction result, per the decision table.

**The only pre-filter (a Phase-1 drop): code-review × already-reported.** For previously unconfirmed candidates, drop before Phase 2 **only** if the finding is code-review-sourced **AND an existing issue / PR / CVE / advisory (or a prior Specular dataset entry) has already reported THIS exact defect** — the same mechanism at the same site, **whether still open or already fixed** (open-vs-fixed does not matter — an already-reported bug is not a *new* bug). It is a duplicate of an existing report, not a new find. Mark `Status: DROPPED (code-review × known, cite: <URL/dataset-id>)`, write no `repro/` test. This is about *a report already existing in the tracker*, **NOT** developer awareness: a developer merely suspecting a problem — a `TODO`/`FIXME`/"this might be unsafe"/"we don't handle X yet" comment, a "known limitation" about a *different* aspect, a same-shape precedent on a *different* site, or you spotting the gap yourself — does **NOT** count; finding and confirming an unreported problem is still a real bug. Everything else proceeds to Phase 2 unfiltered: MC-found *with an actual counterexample* (new or known), or any code-review finding not already reported. A model-checking run that returned **no violation** is code-review-sourced (not MC-found); a `Scenario`/`MC` label alone never exempts a finding.

| # | Phase | When it runs | Output it adds |
|---|-------|---|---|
| 1 | [Investigation](phases/01-investigation.md) | Always | `investigation.md` — evidence only (code audit, reachability, developer knowledge, known-status). No verdict, except a code-review × known drop. |
| 2 | [Reproduction](phases/02-reproduction.md) | Unless dropped (code-review × known) | `repro/test_bug*` + **the verdict** (decided here from the investigation record + reproduction result), or a semantic repair-request draft for a cited artifact |

**Confirmation loop.** When reproduction concludes — with a citation — that a counterexample is a spec / fault-model / invariant **artifact** rather than a real bug, it does not drop the finding. It emits a semantic repair-request draft (`PENDING REPAIR`) that hands the finding back to Phase 3 for a scoped repair. A per-finding worker never allocates an RR id or writes the shared queue: the invoking dispatcher validates the draft, stamps lifecycle fields (including the immutable candidate `finding_id`), and publishes the final request. `bug_id: Bug N` is only a report label, never request identity. Phase 3 and the orchestrator then follow `references/repair-request-format.md`; a scoped confirmation worker continues the existing evidence it is given instead of starting from scratch. The orchestrator caps the loop at a fixed number of rounds and files any still-open repair request under `repair-requests/deferred/` for a developer (the `DEFERRED` disposition is the orchestrator's, never your verdict).

## Per-bug output schema

**Confirmation bar.** A finding is a confirmed bug only if it is (1) **reachable** — the triggering state is reached through the real interface or an admissible model-counterexample step, never a fabricated/unreachable pre-condition — and (2) has a **consequence** — a real consumer/caller experiences a wrong outcome. `REPRODUCED` = consequence demonstrated. A real-but-here-untriggerable consequence may be confirmed by a sound argument that production exhibits it (name the env limitation) as `ENV_LIMITED` — never as `REPRODUCED`. When a bar fails, split the "no live harm" cases — do not lump them all into FALSE POSITIVE: (a) **not a defect at all** (documented/intended/nothing-reads/fabricated) → `FALSE POSITIVE`; (b) a **real defect whose consequence is currently masked** by a safeguard / downstream mechanism (sync/loopback/resend/guard) / a discarded output / a *separate* bug → `MASKED` (a *finding*, see below), naming the mask; (c) an **MC counterexample that flags a benign state** the correct code never treats as bad → hand back to repair (`INVARIANT`); and an unreachable-trigger MC finding → repair (`FAULT_MODEL`/`SPEC_REPAIR`) as `PENDING REPAIR`. WIP status and "maybe intended" are never part of this judgment — developer intent counts only as evidence about whether a consequence exists.

**The finding tier.** `REPRODUCED` is a confirmed **bug** (live consequence demonstrated). `ENV_LIMITED` (real defect, argued but untriggerable here) and `MASKED` (real defect, consequence masked today) are **findings** — real anomalies that are not confirmed live bugs but could bite if the mask is removed or the env allows the trigger. Findings are surfaced separately, never discarded as false positives.

**Decision table — settle top-down.** A brief recap of each verdict's bar.

| Verdict | Tier | Settle here when |
|---|---|---|
| `REPRODUCED` | bug | You triggered the live harm through a real interface / an admissible CE step, and a real consumer/caller observes the wrong outcome. |
| `MASKED` | finding | Real defect, but you PROVED a safeguard / downstream mechanism (sync / loopback / resend / guard) / a discarded output / a *separate* bug currently masks the consequence — name the mask. |
| `ENV_LIMITED` | finding | Real defect with a SOUND argument production exhibits it, but this environment cannot trigger it (needs a real cluster / hardware / timing) — name the env limit. |
| `PENDING REPAIR` | MC → repair | (MC only) the counterexample needs a state the code cannot reach, or flags a benign state — a spec / fault-model / invariant artifact. Cite it and emit an RR (`SPEC_REPAIR` / `FAULT_MODEL` / `INVARIANT`). |
| `DROPPED` | pre-filter | Code-review-sourced AND an existing issue / PR / CVE already reported THIS exact defect (decided in Phase 1, before reproduction). Cite it. |
| `FALSE POSITIVE` | not a bug | Not a defect at all — documented / intended, nothing reads the value, or a fabricated / unreachable trigger. |
| `NEEDS MORE INFO` | fallback | You genuinely cannot decide even after investigation + reproduction. The last resort — never a shortcut past a row above. |

Each finding's entry in `confirmed-bugs.md` should include:

- **Source**: `MC` only if model checking produced an actual counterexample (a violation trace) for this finding; otherwise `Code Review`. A finding whose model-checking run returned *no violation* is **not** MC-sourced even if it was checked under a named `Scenario`/`MC` config — record it as `Code Review` (cite the issue/Scenario), noting the no-violation result.
- **Novelty**: `NEW` or `KNOWN`. `KNOWN` = a public issue/PR/CVE/advisory **or** a prior Specular dataset entry describes the same mechanism at the same site — the determination the Phase 1 issue-tracker search + precedent re-check (Steps 2–3) already make; just record the outcome here. A `KNOWN` value MUST carry a citation and fix-status: `KNOWN (cite: <URL or dataset-id>; fix-status: unfixed|fixed)`.
- **Status**: REPRODUCED / ENV_LIMITED / MASKED / FALSE POSITIVE / NEEDS MORE INFO / PENDING REPAIR (`DEFERRED` is set by the orchestrator, not you, when the repair loop is exhausted)
- **Repair request**: RR-NNN if this finding was handed back to Phase 3 (omit otherwise)
- **Severity**: Critical / High / Medium / Low
- **Location**: file:line
- **Description**: what the bug is, in 2-3 sentences
- **Trigger scenario**: the concrete sequence of events from Phase 1 Step 1
- **Developer intent investigation**: what Phase 1 Step 2 found (or "no developer commentary found, falling back to engineering principle X")
- **Reproduction test**: path to `repro/test_bug*` + the escalation level reached
- **Reproduction result**: PASS (bug triggered, copy-paste output) / FAIL (escalation exhausted, per-level summary)
- **Recommendation**: suggested fix or mitigation
- **Persistent record**: for an unresolved real defect, write `issue.json` in your finding work directory using the [Persistent Findings format](references/persistent-findings.md).

## Batch Mode Constraints (CRITICAL)

This pipeline runs `claude --print` (non-interactive batch). The harness exits at `end_turn`; any timer/wakeup registered before that is silently dropped along with it. Reproduction tests, build steps, and TLC runs that need waiting must block in the same turn.

- ❌ **Do NOT use `ScheduleWakeup`, `CronCreate`,** or any tool whose semantics is "schedule me to be re-invoked later." The phase will appear to succeed (exit 0) but reproduction will be left half-done.
- ❌ **Do NOT end your turn** while a reproduction test, compile step, or TLC run is unfinished and unobserved.
- ❌ **Do NOT run a reproduction test or build without an outer `timeout`.** Reproduction tests deliberately exercise concurrent / racy code paths — they can and do deadlock. Always wrap: `timeout 5m cargo test ...`, `timeout 10m ./repro.sh`, etc. A fired timeout is a finding (likely the bug you're chasing), not a failure to retry.
- ❌ **Do NOT block on a log marker.** A subprocess killed by SIGTERM (e.g., its own `-t` budget hit, OOM) exits without writing any natural-termination marker, so any wait that watches for a log token can spin forever on a static file. Use a PID-based wait instead.
- ✅ **Block in the same turn**: `Bash` with `wait $PID`, `timeout 30m ...`, or — for any backgrounded long-running job launched via `scripts/infra/start_background.sh` — `scripts/infra/wait_for_pid.sh --pid-file out.log.pid --timeout 1h --log out.log` (blocks on PID, immune to SIGTERM-without-marker).

See `../tla-checking-workflow/guide.md` Phase 2 "Batch Mode Constraints" for full rationale.

## Additional References

For examples beyond the built-in ones, see the [Specular case-studies repository](https://github.com/specular-org/specula-case-studies) which contains 60+ completed case studies across distributed systems, consensus protocols, and concurrent data structures.
__SPECULAR_FILE_END__
cat > 'skills/bug-confirmation/phases/01-investigation.md' <<'__SPECULAR_FILE_END__'
# Phase 1: Investigation (evidence only — no verdict)

Gather the evidence needed to decide the finding's verdict later: what the code
actually does, whether the buggy path is reachable, and what the developers know
about it. **Phase 1 records; it does not judge.** With ONE exception (the
code-review × known drop in Step 3), you do NOT decide here whether it is a bug —
that verdict is chosen *after* Phase 2 (reproduction), from the full evidence. Do
not prejudge; investigate every finding.

**Write everything to `investigation.md` in this finding's work directory** — the
cited code, call chain, reachability, safeguards, developer evidence, and
known-status. Phase 2 and the final verdict read this file; it is the evidence
record, not a verdict.

The three steps are: code audit → developer-knowledge search → known-status / precedent.

## Step 1: Code audit (record facts, do not conclude)

Read the source to establish what the code does — not whether it is a bug.

1. **Locate the relevant code.** Find the specific functions and lines the finding cites. Read them in full, in context.
2. **Trace the call chain.** From public APIs / entry points, trace the path to the cited code, and record whether that path is reachable during normal usage.
3. **Construct a trigger scenario.** Describe a concrete sequence of events that could naturally occur and would reach the code. Note any caller-side safeguards (precondition checks, lock guards, downstream sync/resend) that might prevent or mask it — **record them; do not dismiss on a spotted safeguard, Phase 2 proves whether it fires.** If you cannot construct a trigger after genuine effort, record that (it may still be real but hard to reach; Phase 2 will surface it).

Record: cited `file:line`(s), the call chain, the reachability assessment, safeguards encountered, and the trigger scenario.

## Step 2: Developer-knowledge search (record evidence, do not classify)

Search what the developers themselves know and believe about this behavior — as
**evidence** the later verdict weighs, never a verdict now.

1. **Issue tracker.** Open/closed issues, PRs, discussions naming the code, the function, or the behavior.
2. **Commits / blame.** `git log` / `git blame` on the site; read messages and linked PRs for stated intent ("trade-off", "we accept this", "should be safe even if…").
3. **Comments / docs.** Comments near the code (TODO, FIXME, "known issue", "by design"), plus design docs / RFCs.
4. **Tests.** What existing tests assert — a test that sets up this exact scenario and asserts the current behavior is evidence the developers consider it correct.

Record what you find, verbatim, with cites. **Do NOT classify it bug/not-bug here.** Developer intent is one input the verdict weighs later; it is admissible only as *evidence about whether a consequence exists* (e.g. "downstream is built to tolerate this" is evidence of no consequence). A reachable behavior with a real consequence is a bug regardless of intent; a consequence-free inconsistency is not, regardless of how wrong it looks. WIP status / an open TODO is not evidence either way. Just record.

## Step 3: Known-status / precedent — the ONE allowed drop

Determine whether this finding merely **duplicates an already-reported bug**. It
counts as *known* **only** if an existing **issue / PR / CVE / advisory (or a prior
Specular dataset entry) has already reported THIS exact defect** — the SAME
mechanism at the SAME site — as a filed bug. The bar is about *a report already
existing in the tracker*, **not** about developer awareness. So the following do
**NOT** count as known — KEEP the finding and let Phase 2 decide it, because
finding-and-confirming an unreported problem is a real bug even if someone
suspected it:

- a developer merely being **aware** it might be a problem — a comment / `TODO` / `FIXME` / "this might be unsafe" / "could be racy" / "we don't handle X yet". Suspicion is not a filed report; if we find and confirm it, it is our bug.
- a "known limitation" note about a *different* aspect;
- a same-shape precedent applied to a **different** field/message/step — re-verify EACH of the precedent's prerequisites at the new site; a matching shape alone is not the same bug;
- you spotting the gap yourself.

**Before you record `Novelty: NEW`, confirm you actually ran the Step-2 tracker search — and that it covered recently merged / closed PRs, not just open issues (a fix that landed days ago still makes the bug KNOWN, not NEW). `NEW` asserts you looked and found nothing reporting THIS mechanism at THIS site; it is never the default for "I didn't check". If you cite a `KNOWN` match, it must be the same mechanism — a report about a different site/field/message is not a match.**

Then apply the single pre-filter:

- **Code-review-sourced AND an existing issue/PR/CVE has already reported this exact defect** → **DROP** now: a code-review reproduction of an already-reported bug is a duplicate, not a new bug. Record `Status: DROPPED (code-review × known, cite: <URL/dataset-id>)` and write no `repro/` test.
- **Otherwise** (MC-found with an actual counterexample — new or known; or any finding not already reported) → proceed to Phase 2. Do not drop; the verdict is decided after reproduction.

---

Proceed to Phase 2 with the evidence recorded in `investigation.md`. Decide the verdict AFTER reproduction — except the code-review × known drop above.
__SPECULAR_FILE_END__
cat > 'skills/bug-confirmation/phases/02-reproduction.md' <<'__SPECULAR_FILE_END__'
# Phase 2: Mandatory Reproduction Attempt

**This phase decides the verdict.** Phase 1 only gathered evidence (in `investigation.md`) and judged nothing (except the code-review × known drop). Here you attempt reproduction, then choose exactly ONE verdict from the decision table (`guide.md`) using the Phase-1 investigation record **plus** the reproduction result together.

**For findings entering reproduction**, work through the escalation ladder; either you trigger the live harm (→ `REPRODUCED`) or you do not.

**Reuse before declaring the environment unavailable.** A binary missing from `PATH`, or one failed build/bootstrap command, is not enough for `ENV_LIMITED`. First inspect the target checkout and current `.specular-output/` for compatible existing build artifacts (including symlinks), and inspect prior harness/build logs for a known-successful command and environment. Check each artifact's source SHA, build configuration, and provenance before reuse. Treat an instrumented or uncertain artifact as a smoke check and recipe source unless its modifications are explicitly compatible with the reached escalation level and documented. Before giving up on a build/runtime problem, make one bounded attempt within the caller's time and resource budget to replay or rebuild from an applicable known-good recipe, and record what you searched, reused, attempted, or rejected.

**When you cannot reproduce the live harm of a REAL defect, it is exactly one of three — pick by WHY it did not manifest, never a vague "reproduction failed":**
- **`ENV_LIMITED`** — the defect is real and *would* harm in production, but THIS environment cannot trigger it (needs a real cluster / hardware / timing). Requires a SOUND argument that production exhibits it, naming the exact env limitation. It is not a blanket "stands on code audit".
- **`MASKED`** — the defect is real but a safeguard / downstream mechanism (sync / loopback / resend / guard) / a discarded output / a *separate* bug currently masks the harm, so it does not bite today. Name the mask (prove it fires — see below).
- **`PENDING REPAIR`** — (MC only) the counterexample is a spec / fault-model / invariant artifact: the CE needs something the real code cannot do, or flags a benign state. Emit a repair request (see "When a counterexample is an artifact").

(A finding that is not a real defect at all is `FALSE POSITIVE`; one you genuinely cannot judge is `NEEDS MORE INFO`. Neither is a "reproduction failed" bucket.)

For every bug, you MUST:

1. Write a self-contained reproduction test to `repro/test_bug<N>_<name>.{py,js,rs,go,c,sh}`
2. Actually EXECUTE the test and record the output
3. Walk the escalation ladder strictly in order (Level 0 → 1 → 2 → 3); document at each level what was tried and what happened
4. Choose exactly one final outcome from the decision table and include the evidence it requires

"Code audit only" is NOT a permitted status. Every finding's entry in `confirmed-bugs.md` must show evidence of a reproduction attempt (the test file in `repro/` and the recorded output).

## Core principle

**Simulate a real-world trigger, not bypass normal flows to poke the bug directly.**

### Prohibited

- Pre-populating data structures with illegal or inconsistent state, then calling a function to "prove" it can't handle it
- Directly calling internal/private functions, skipping normal entry-point checks
- Manually constructing inputs that could never occur through normal flows
- Modifying the core logic of the system under test to create the bug (e.g., commenting out validation logic)

### Required

- Trigger through the system's public interfaces or normal entry points; the trigger path must be consistent with real-world usage scenarios
- For concurrency bugs, reproduce via real concurrent scenarios (multi-thread/multi-process). Small delays may be inserted into the code under test to widen the race window, but the logic must not be altered
- For a **memory-ordering / happens-before** claim specifically, a native run on a strong-memory host (x86/TSO) can neither confirm nor refute it — acquire/release/relaxed all behave as if sequentially consistent there, so a green run proves nothing. Use a weak-memory model checker (Relacy / Loom / CDSChecker / `herd`) with **positive and negative controls** (weaken the ordering and show the race then appears), or give an explicit `[atomics.fences]`-level argument. Do not rest the verdict on a TSO run
- When the finding's mechanism spans **multiple operations or code paths** (create / update / delete, several triggers, error vs happy path), exercise **each** before settling — especially the **delete / cleanup / crash-recovery paths**, where durable-state bugs hide. A verdict read from only one path (e.g. update) can wrongly land `MASKED` / `FALSE POSITIVE` while another path (e.g. delete) is a live `REPRODUCED`
- For protocol bugs, trigger via sequences of messages that are legitimate but adversarial. The messages themselves must pass the system's normal validation
- The reproduction program should compile and run independently, without requiring special environments beyond the test framework
- The reproduction is deterministic, or triggers with significant probability across multiple runs
- The success criterion must be observable anomalous behavior (crash, deadlock, data inconsistency, safety property violation), not "some intermediate variable has an unexpected value"
- For a **liveness** finding (a counterexample from a `_live` cfg), the anomaly is progress that never happens. Show three things in the run: the condition that should lead to progress becomes true and stays true; the threads, timers, or handlers that the spec's fairness assumes keep running (log or instrument them); and the progress still has not happened after waiting several times longer than every relevant timeout or retry interval. A test that merely times out is not enough

## Escalation ladder — strict, in order

Your goal is to either **prove the bug manifests** (trigger it) or **prove the escalation ladder is exhausted** (document each level's attempt and outcome). "I tried once and it didn't trigger" is NOT a conclusion.

1. **Level 0 — Pure black-box.** Use only public APIs, normal operations, no failpoints. Always start here.
2. **Level 1 — Timing assistance.** Add `sleep()` calls or use system-provided test hooks (e.g., `configureFailPoint`, `FAIL_POINT_DEFINE`) to widen race windows. The system logic is unchanged; you're only controlling timing.
3. **Level 2 — State injection.** Inject the pre-condition state and verify the buggy code path handles it incorrectly. The injected state MUST be one the real system can actually reach: show the real-API call sequence that produces it, or cite the exact model-counterexample step it instantiates. Injecting a state the real system can never reach (an impossible / hand-built pre-condition — e.g. two peers simultaneously in a mutually-exclusive role, a mock that emits a value a real peer never sends, **or feeding an input/channel whose only producer is dead code**) is unsound and does not reproduce anything. When that unreachability is the finding's real story, route it: an **MC finding** means the counterexample needs a state the code cannot reach — hand back to repair (`FAULT_MODEL` / `SPEC_REPAIR`, see below); a **code-review finding** is a FALSE POSITIVE. Clearly document that this is a state-injection test, not an end-to-end trigger.
4. **Level 3 — Minimal code modification.** Add a small delay (`usleep`, `sleep`) inside the system's source code at the exact crash window location to make the race deterministic. Document the modification precisely.

Walk the ladder strictly in order. Escalate ONLY when the current level genuinely failed; document why. **Do not stop at Level 0 failure.** If Level 3 also fails, document the attempts and choose the final verdict from the decision table.

For known/historical bugs that already have a working reproduction in the upstream tree, you may re-use or adapt that reproduction as your test — start at the level matching the upstream reproduction's invasiveness. Cite the upstream reproduction.

## Verify you triggered the RIGHT bug

After triggering anomalous behavior, verify it matches the MC counterexample (or the code-review claim). Compare:

- The sequence of operations matches the MC trace (same actions, same order)
- The violated invariant is the same one MC found
- The root cause is the same code path the finding identified

If you triggered a DIFFERENT bug than what the finding described, report it separately but continue trying to trigger the original.

## Evidence requirements

When reporting REPRODUCED, you MUST include:

- The escalation level reached (0/1/2/3)
- The exact command used to run the test
- The actual output (copy-paste from terminal, not paraphrased)
- Which line(s) of output demonstrate the bug was triggered
- Comparison with expected (correct) behavior

When reporting ENV_LIMITED:

- The four levels attempted (0 through 3); for each: what was tried, what happened, why it didn't trigger
- The artifact/bootstrap preflight: paths and logs searched, provenance checked, and compatible artifacts or known-good recipes tried or rejected
- Your conclusion: is the bug real but hard to trigger (timing-sensitive, requires specific cluster topology, needs a fault not in the test framework), or do you now believe it's a false positive given the failed escalation?
- Whether you can give a SOUND argument that the consequence still occurs in production despite the failed trigger (naming the environment limitation that blocks it here) — or whether, absent that argument and any reachable consequence, it is a FALSE POSITIVE (code-review) / a model-repair signal (MC)

## When a counterexample is an artifact — hand back to repair (confirmation loop)

Reproduction failing is not always a statement about the bug — sometimes it is a statement about the **spec**. If the escalation ladder did not trigger the bug *because the counterexample requires something the implementation cannot actually do*, the finding is not dropped: it is handed back to Phase 3 for a scoped repair (`PENDING REPAIR`). Phase 3 and the orchestrator then follow `references/repair-request-format.md`. This is the confirmation-loop back-edge.

Emit a semantic repair-request draft at the caller-supplied finding-local path (per `references/repair-request-format.md`) **only when you can cite** which of these holds. Never allocate `RR-NNN`, set lifecycle fields, edit `confirmed-bugs.md`, or write the shared `repair-requests/` queue while acting as a per-finding worker; the dispatcher validates and publishes the final request serially:

- **SPEC_REPAIR** — a step the counterexample requires is impossible at the code level: the model under-models a guard or branch the implementation has. Cite the missing guard (`file:line`). This is the common case — an over-permissive action, or an overfit repair that survived convergence. For a liveness counterexample this also covers a repeating part that needs an action the implementation guarantees to run to be skipped forever (missing fairness), or a model bound that disables such an action: cite the code that guarantees the action runs.
- **FAULT_MODEL** — the counterexample depends on an injected fault that is not in the system's failure model, or a fault modeled with the wrong semantics. Cite the failure-model evidence.
- **INVARIANT** — the path reproduces but has no observable consequence, AND developer-intent evidence (Phase 1, Step 2) shows the implementation does not promise the violated property. Cite the evidence.

If the path reaches the bad state but a **downstream mechanism masks the consequence** (a guard, a sync/loopback/resend that later resolves it, a discarded output, or a separate bug that carries the harm), first PROVE that mechanism actually fires (extend the repro to assert it — do not assume it). If it does, distinguish two cases: (a) the **code has a real defect** but the mask currently prevents live harm → status `MASKED` (a finding — real anomaly, would bite if the mask were removed; name the mask), NOT FALSE POSITIVE; (b) the **code is correct** and only the MC invariant over-flagged a benign state → hand back to repair as `INVARIANT`. If you cannot prove the mask fires, the consequence stands (REPRODUCED).

**A citation is mandatory.** If you cannot cite the missing guard / inadmissible fault / unpromised property, do not emit a request — fall back to ENV_LIMITED (you believe it is real but hard to trigger) or NEEDS MORE INFO (you cannot tell). "I couldn't trigger it" is never, by itself, grounds for a repair request.

When you emit a draft: return `PENDING REPAIR` and stop processing that finding. The dispatcher allocates the RR and writes `PENDING REPAIR (RR-NNN)` to `confirmed-bugs.md`; Phase 3 repair and the next normal Phase 4 pass own the later steps.

## Output requirements

- For each bug: one executable test file in `repro/test_bug<N>_*.{py,js,rs,go,c,sh}`
- The test must have been actually executed (not just written); the output must be captured
- The `confirmed-bugs.md` entry must include the actual test output (copy-paste) as evidence, not just a status label
- ENV_LIMITED entries still get a `repro/` file — the file contains the attempt code at each escalation level and a comment explaining why each level didn't trigger
- The final per-bug status is one of: REPRODUCED / ENV_LIMITED / MASKED / FALSE POSITIVE / NEEDS MORE INFO. `MASKED` is a **finding** (real defect, consequence masked today) — surfaced, not a false positive. A finding handed back to repair is recorded as **PENDING REPAIR (RR-NNN)**; its later lifecycle follows `references/repair-request-format.md`. If the repair loop is exhausted, the orchestrator files the request under `deferred/` and marks the finding `DEFERRED` — that is not your verdict to write.
__SPECULAR_FILE_END__
cat > 'skills/bug-confirmation/references/persistent-findings.md' <<'__SPECULAR_FILE_END__'
# Persistent Findings

Avoid paying again for completed analysis and verification. **As soon as any candidate defect appears, do a lightweight lookup before complex code analysis, counterexample diagnosis, developer-history research, or reproduction work.** This applies to every discovery stage and to both MC and code-review candidates.

Use the target's `.specular-output` as `--work`. Pipeline callers supply `persistent-findings-context.json` once the source checkout is known. If no context is present, initialize it with the source, run ID, and optional historical output directory:

```bash
specular findings --work /path/to/output --source /path/to/source --run-id current-run --previous /path/to/prior/output init
```

Omit `--previous` when no history is available. One-shot runs and CI initialization can select a prior output with `--findings-from=PATH`. Only unresolved records and their selected evidence are imported; work on the current model and source. Without historical records, continue normal analysis and save completed findings. Upstream-only known reports retain their existing treatment.

## Lookup First

```bash
specular findings --work /path/to/target/.specular-output lookup --query ReceiveReply --query ReplySafety
```

Use already available source paths/symbols, model Actions, invariant names, and the observed symptom. The helper returns at most five short summaries by default. Read a matched record with `show --id ID`; open only its relevant evidence. Do not load the whole index or read all old reports. A shared ID, invariant, title, or site alone does not establish the same defect. If a quick comparison cannot establish the same mechanism and consequence, proceed with normal analysis rather than turning matching into another investigation.

For a reliable match, run `check --id ID`. It compares the recorded source/model dependencies and checks historical evidence integrity. Then briefly check the recorded premises, including reachability, configuration, environment limits, and masking mechanisms. File hashes do not decide these semantic questions. An unrecorded dependency, unclear premise, new consequence, or changed relevant logic requires targeted reanalysis. Changes outside the recorded dependencies do not invalidate all old findings.

If the same mechanism/consequence and premises still apply:

```bash
specular findings --work /path/to/target/.specular-output reuse --id MC-1 --reason 'Same mechanism and consequence; the recorded configuration and reachability premises remain applicable.'
```

Replace the example reason with the actual brief applicability basis. Reuse keeps the stable issue ID and the original classification and evidence limits. Skip completed investigation, reproduction development/execution, and repeated classification. The helper writes a run-bound receipt under `spec/finding-reuse/`. The caller validates it against the final source/model and includes the historical conclusion in its report. If later edits invalidate it, remove the receipt and reanalyze that issue.

## Record Completed Work Once

After confirmation finishes, persist only unresolved `REPRODUCED`, `ENV_LIMITED`, and `MASKED` findings. Save identity, cause, trigger, consequence, classification, premises, relevant source/model/invariant dependencies, and selected evidence. Do not persist false positives, model/invariant repair issues, or incomplete investigations in this registry.

After confirmation, write a proposal to `spec/issue-input/ID.json`, or to `confirmation/ID/issue.json` in a per-finding worker. The pipeline registers it using the final confirmation verdict, including debate. Standalone callers use `record --input /path/to/proposal.json`. Fill it from the completed analysis; do not launch another investigation to produce metadata. Dependency fingerprints use the source supplied by the caller and the current model; CI supplies its frozen pre-instrumentation source.

Boundary values are exact source lines, including leading whitespace. In a configured run, validate a completed proposal before returning with `specular findings --work /path/to/.specular-output validate --input /path/to/issue.json`; validation reads and fingerprints every dependency and evidence file without modifying the persistent registry.

Allocate an unused ID for a new defect, even when its local MC number collides with an old issue. When reanalysis updates an existing historical issue, include `"revises": "<record_sha256 from show>"` in the proposal to identify that prior record explicitly. Reusing a local number does not establish issue identity.

```json
{
  "id": "MC-1",
  "title": "Reply updates state before checking its term",
  "status": "REPRODUCED",
  "source": "model-checking",
  "cause": "ReceiveReply updates the accepted value before validating the reply term.",
  "trigger": "An older reply arrives after a newer value was accepted.",
  "consequence": "The consumer observes the older value.",
  "sites": ["src/reply.go:ReceiveReply"],
  "actions": ["ReceiveReply"],
  "invariants": ["ReplySafety"],
  "premises": ["Delayed replies reach ReceiveReply; no caller filters their terms."],
  "dependencies": [
    {"root": "source", "path": "src/reply.go", "start": "func ReceiveReply(r Reply) {", "end": "// End ReceiveReply"},
    {"root": "work", "path": "spec/base.tla", "start": "ReceiveReply(r) ==", "end": "\\* End ReceiveReply"},
    {"root": "work", "path": "spec/ReplySafety.tla"},
    {"root": "work", "path": "spec/MC.cfg"}
  ],
  "evidence": ["spec/confirmation-MC-1.md", "repro/test_bugMC-1_reply.sh", "repro/MC-1.log"]
}
```

Selectors use a whole relevant file or an inclusive span between two existing, unique literal lines (`start`/`end`). Never add source markers just for caching. Include relevant callers, helpers, data definitions, model operators/invariants, and configuration on which the conclusion depends; a symptom line alone is not a sufficient scope. Prefer spans when unrelated code shares a file. A renamed, missing, or ambiguous boundary conservatively requires reanalysis. Record non-file assumptions explicitly in `premises`; do not claim hashes prove them.

Select the actual confirmation, trace/log, reproduction scripts, and required helper files. The tool bundles only the selected evidence and retains its original run/source identity. To make a completed record available for matching again within this run, use `record --input /path/to/proposal.json`; finalization also registers proposals automatically. If subsequent edits affect it, refresh the analysis and proposal before finishing. Old outputs lacking dependency metadata remain visible as requiring analysis and cannot be automatically reused.

## Resolve and Report

Keep reused findings visible as **Still unresolved; historical conclusion reused**, with links to the original evidence and its limits. Retain the original classification and evidence limits. Never relabel reuse as a fresh reproduction or drop a prior confirmed issue through the novelty filter.

A resolved record is removed only after targeted review confirms the root cause is fixed, with current source and reproduction/control evidence. The caller removes its record, bundled evidence, and lookup entry; an absent rediscovery does not delete a finding. Do not keep resolved archives or tombstones in the matching collection. CI-specific reporting and verdict requirements belong to the incremental-modeling guide.
__SPECULAR_FILE_END__
cat > 'skills/bug-confirmation/references/repair-request-format.md' <<'__SPECULAR_FILE_END__'
# Repair-Request Format

A **repair request** carries a confirmation-loop back-edge. When reproduction concludes — *with a citation* — that a counterexample is a spec / fault-model / invariant **artifact** rather than a real triggerable bug, the finding is not dropped: it is handed back to Phase 3 (spec validation) for a scoped repair. Phase 3 and the orchestrator follow the workflow below. This file defines the artifact and the small state machine that keeps the loop **bounded** and **idempotent**.

- **Drafted by**: Phase 2 reproduction — see `phases/02-reproduction.md`.
- **Validated and published by**: the invoking dispatcher / legacy outer orchestrator, which is the sole allocator and shared-queue writer.
- **Consumed by**: Phase 3 spec validation in repair mode (`--repair`), which repairs the spec, re-runs MC, and marks the request `CONSUMED`.

## Location

```
.specular-output/<name>/spec/
├── repair-requests/
│   ├── RR-001.md
│   ├── RR-002.md
│   └── deferred/
│       └── RR-003.md
└── repair-ledger.md      # rollup index; maintained by the orchestrator (pipeline)
```

One file per request. `id` is `RR-NNN`, zero-padded. Only the dispatcher allocates it: scan active and `deferred/` `RR-*.md` files and take max + 1. Per-finding workers must not inspect or write this shared directory. Never reuse or renumber terminal ids. Every final file MUST carry the candidate's stable `finding_id`; all reuse and lifecycle decisions use that field. `bug_id: Bug N` is only a mutable report/display label and is never identity. The per-request frontmatter is always the source of truth; a `DEFERRED` request lives under `repair-requests/deferred/`. `repair-ledger.md` is a derived rollup and is owned by the pipeline orchestrator, not by this skill.

## Finding-local semantic draft

For `PENDING REPAIR`, the per-finding worker writes the caller-supplied `repair-request.body.md`. It contains only the semantic fields `target`, `counterexample`, and `scope`, followed by non-empty `## Trigger` and cited `## Evidence` sections (and optional `## Proposed change`). All four scope lists (`actions`, `invariants`, `hunt_cfgs`, `fault_actions`) must be present; `hunt_cfgs` and the list corresponding to `target` must be non-empty.

The draft MUST NOT contain `id`, `bug_id`, `finding_id`, `allocation_key`, `status`, `round`, or `## History`. Those fields, the final `RR-NNN.md` path, and `confirmed-bugs.md` are dispatcher-owned. A missing or malformed draft makes the finding `INCOMPLETE`; it must never create an empty OPEN request.

Use this exact shape (no inline YAML comments):

```markdown
---
target: SPEC_REPAIR
counterexample: output/MC_hunt_log_div_20260531.out
scope:
  actions: [HandleAppendEntries]
  invariants: [LogMatching]
  hunt_cfgs: [MC_hunt_log_div.cfg]
  fault_actions: []
---

## Trigger
The counterexample requires a transition the implementation rejects.

## Evidence
The missing implementation guard is at src/node.py:42.

## Proposed change
Add the guard to the modeled action.
```

## Final file schema (dispatcher output)

Markdown with a YAML frontmatter header (machine-routable by the orchestrator) and an evidence body (read by the repair agent).

```markdown
---
id: RR-001
finding_id: MC-1              # immutable candidate identity; never derive from Bug N
bug_id: <heading/label of the finding's entry in confirmed-bugs.md>
target: SPEC_REPAIR            # SPEC_REPAIR | FAULT_MODEL | INVARIANT
status: OPEN                   # OPEN | IN_REPAIR | CONSUMED | DEFERRED
round: 0                       # times Phase 3 has repaired this request
counterexample: output/MC_hunt_log_div_20260531.out
scope:                         # hint to the repair agent; not a hard constraint
  actions: [HandleAppendEntries]
  invariants: [LogMatching]
  hunt_cfgs: [MC_hunt_log_div.cfg]
  fault_actions: []
---

## Trigger
One line: why this counterexample is judged an artifact, naming the target category.

## Evidence  (REQUIRED — no request without a citation)
- The exact CE step that cannot be reproduced / has no consequence.
- Predicted state (from the CE) vs realized state (from the repro run).
- The code citation that grounds the judgment:
  - SPEC_REPAIR  -> the guard/branch the model is missing (file:line)
  - FAULT_MODEL  -> evidence the injected fault is outside the failure model,
                    or is modeled with the wrong semantics (file:line / issue / doc)
  - INVARIANT    -> developer-intent evidence that the implementation does not
                    promise the violated property (commit / comment / issue / test)

## Proposed change  (optional, advisory)
What the repair agent might do. The agent decides; this is a hint, not an order.

## History  (append-only; one entry per round, newest last)
- r0 (phase4-confirm): created from MC-1
- r0 (phase4-confirm): prior attempt RR-003 (CONSUMED): r1 (phase3-repair): <what it changed and the re-run result>
```

When the finding already has terminal (`CONSUMED` / `DEFERRED`) requests, the dispatcher seeds the fresh request's History with one `prior attempt` bullet per terminal record, quoting that record's newest History line. This is the cross-round memory: the repair agent starts from what earlier rounds already tried.

## State machine

Small. Terminal states: `CONSUMED` (Phase 3 completed the scoped repair) and `DEFERRED` (the orchestrator exhausted the global loop cap).

| Transition | Owner | When |
|---|---|---|
| (new) → `OPEN` | confirmation dispatcher | validates a finding-local draft after reproduction yields a **cited** artifact verdict |
| `OPEN` → `IN_REPAIR` | Phase 3 repair | on entry, before editing the spec |
| `IN_REPAIR` → `CONSUMED` | Phase 3 repair | after editing + **full trace re-validation** + re-running MC; appends History |
| `OPEN` → `DEFERRED` | pipeline orchestrator | the global repair-loop round cap is reached; move the file under `repair-requests/deferred/` and update the linked report entry |

After a request becomes `CONSUMED`, the orchestrator reads the current
`spec/findings.json`. An empty list makes the original finding `FALSE POSITIVE`
without a Phase-4 finding agent. Otherwise Phase 4 confirms only the current
violations the repair can have changed, continuing their existing evidence and
repro artifacts: a repaired finding that still violates, a new violation, and a
finding Phase 3 marked `affected_by_repair`. Every other current violation keeps
its verdict, and a `REPRODUCED` verdict is always kept, because a reproduction
in the real system does not depend on the model. Only a new `PENDING REPAIR`
starts another round. The request itself remains `CONSUMED`.

`IN_REPAIR` doubles as a crash marker: if the orchestrator finds a request still `IN_REPAIR` at the top of a loop iteration (its repair phase died mid-turn), it resets it to `OPEN`.

If a new validated draft arrives for the same finding while its request is still `OPEN`, the dispatcher reuses that id and atomically refreshes the semantic payload while preserving `status`, `round`, and History. A `finding_id` may have at most one active (`OPEN` or `IN_REPAIR`) request; multiple terminal audit records are allowed. It never rewrites `IN_REPAIR`. `CONSUMED` and `DEFERRED` are immutable audit records: a later, different allocation receives a new `OPEN` id; an exact retry may only point back to the unchanged `DEFERRED` record.

Identity is always `finding_id`, never `bug_id`. Candidate order may change
between confirmations, so the dispatcher refreshes a stale display-only `bug_id`
without changing request identity. When importing an older request that lacks
`finding_id`, migration is allowed only if the prior canonical report uniquely
links the RR id and its `Bug N` row to the same explicit Finding ID; otherwise
the dispatcher fails closed and must not create a possible duplicate request.

### Termination — the orchestrator's job, not an agent's

The loop is bounded by a **global round cap** (`--max-repair-rounds=N`, default `10`; `0` = unlimited), enforced by the orchestrator. When the cap is reached with requests still `OPEN`, the orchestrator changes each request to `status: DEFERRED`, moves it to `repair-requests/deferred/`, and marks the linked finding `DEFERRED` in `confirmed-bugs.md`. `DEFERRED` therefore means only "the repair loop ran out of rounds" — never an agent verdict. Budget pressure does **not** defer anything: the orchestrator waits for quota between rounds like every other phase.

## Repairing a request (Phase 3 repair mode)

Phase 3 in repair mode (`--repair`) processes each request with status `OPEN`:

1. Set `status: IN_REPAIR` before editing anything.
2. Read its Trigger / Evidence and its `History`. If History cites `prior attempt RR-NNN` bullets, read those request files too — they are this finding's earlier rounds. Never repeat a repair a prior round already tried and recorded as failed.
3. Apply the repair for its `target`:
   - **SPEC_REPAIR** — tighten the cited action / add the missing guard in `base.tla` so the model matches the implementation at the cited `file:line`. For a liveness finding, the repair can instead be the fairness in `LiveSpec`, limited to the action whose guarantee the request cites and logged as `[fix-fairness]` in `changelog.md`, or a bound on an action progress depends on (see `spec_generation/references/liveness-pattern.md`).
   - **FAULT_MODEL** — correct the fault model as a whole: the fault action's semantics in `base.tla`, its counter/wrapper in `MC.tla`, the cfg constants, or removing a fault that is not in the system's failure model. Not just `MC.cfg` bounds.
   - **INVARIANT** — revise the cited invariant (or, for a liveness finding, the cited `PROPERTY`) so it expresses the property supported by the request's evidence, cross-checked against the relevant implementation and developer intent. Weakening is sometimes the right consequence, because a false violation often reveals an over-strong requirement, but weakening is never the goal by itself.
     - Explain why the old violation is an artifact and identify the exact requirement the old invariant imposed that the evidence does not support.
     - Preserve every part of the invariant that the evidence still supports. Make the smallest evidence-backed revision for this request, then follow Step 4 in order: full trace validation first, scoped model checking second. Do not weaken the invariant again in response to a counterexample from that re-run; record it as a current violation for the orchestrator to route.
     - Show that the revised invariant remains a falsifiable oracle in the affected hunt cfgs: identify modeled behavior that could make its predicate false when the prohibited behavior occurs. Do not replace it with `TRUE`, a type predicate already implied by `TypeOK`, an antecedent that is unreachable or always false in every affected cfg, an oracle flag that no modeled transition ever assigns its violating value, or a feature/config guard that disables it in every affected cfg. If another enabled invariant fully subsumes it, record that fact and do not count it as independent coverage.
     - If the evidence supports no such property in this area, remove the invariant or property from the affected cfg wiring instead of replacing it with a vacuous predicate. Keep the definition only if another cfg still uses it, and mark the property not applicable in `brief-coverage.md` and the affected cfg's `bug-report.md` entry so it is not counted as coverage.
4. Re-validate (follow the validation-workflow skill):
   - Run **full trace validation on all traces** — the soundness gate. If the repair excludes a real trace, it is wrong; undo it and reconsider.
   - Re-run model checking on the request's `scope.hunt_cfgs`, and update `bug-report.md` plus `findings.json`.
   - In `findings.json`, keep the `id` of every finding that still violates and give a new violation an id this run has not used: verdicts are kept by id. Set `affected_by_repair` on every other finding this repair changed (see `validation-workflow/references/findings-json-format.md`). The verdict of an unmarked finding is kept, not confirmed again.
5. Update the same RR/evidence in place: preserve correct evidence, selectively correct evidence shown to be wrong, and add concise repair/validation/model-checking analysis. For each current violation, cite the saved counterexample or TLC-output path instead of pasting its raw trace. Then set `status: CONSUMED` and append a concise `History` entry describing what changed and the re-run result.

Process **only** active `OPEN` requests here; never touch `CONSUMED` or `DEFERRED`. The request's cited evidence, cross-checked against the relevant source, tests, documentation, and declared failure model, is the ground truth: do not revise the model or invariant merely to make a trace pass, remove the original counterexample, or obtain a green TLC run. Model checking can show that the revised invariant holds in the explored state space; it cannot by itself show that the invariant still has useful detection power. Do not edit `confirmed-bugs.md` in repair mode — the orchestrator owns it.

## When NOT to create a request

A request is a **positive, cited claim** that the counterexample is an artifact. Do **not** create one when:

- The bug reproduced — it's real; report it.
- Reproduction failed but you believe the bug is real-but-hard-to-trigger (timing-sensitive, needs a topology or fault the harness lacks). That is `ENV_LIMITED`; there is nothing to repair. A failed reproduction is not, by itself, evidence of a spec defect.
- You cannot cite the missing guard / inadmissible fault / unpromised property. Without a citation, fall back to a terminal defer (`NEEDS MORE INFO`); do not send Phase 3 on a fishing expedition.
__SPECULAR_FILE_END__
cat > 'skills/byom/SKILL.md' <<'__SPECULAR_FILE_END__'
---
name: byom
description: "Bring-your-own-model workflow for Specular. Use when a pipeline run starts from a user-provided TLA+ model or a partial set of model, TraceSpec, instrumentation, harness, and trace artifacts instead of generating every verification artifact from scratch."
---

Read `guide.md` for the full workflow methodology.
__SPECULAR_FILE_END__
cat > 'skills/byom/guide.md' <<'__SPECULAR_FILE_END__'
# Bring Your Own Model Workflow

Continue the normal Specular workflow from user-provided verification artifacts. Treat the supplied path and the target-specific instructions as flexible inputs: they may contain one model file, a directory of partial artifacts, or assets for several targets.

## Shared Rules

1. Inspect the supplied path and the target-specific instructions. Identify only the assets that belong to the current target; if ownership is ambiguous, stop and explain what the user must clarify.
2. Never modify the original supplied path. Copy adopted artifacts into the target's `.specular-output/` workspace and make later changes only there.
3. Reuse every supplied artifact that already performs the required job. Verify that it is usable, but do not recreate it merely to match Specular's usual implementation style.
4. During the initial inventory and Scenario analysis, do not make semantic changes to supplied artifacts. Add missing artifacts or adapters around them. Once the normal validation and repair workflows begin, they may revise workspace copies as usual.
5. Do not require a manifest or fixed input layout. Infer relationships from the artifacts, target source, and user instructions. Record uncertainty instead of guessing.

## Phase 2: Adopt and Complete the Specification

1. Inventory supplied models, invariants, configs, trace-validation wrappers, instrumentation mappings, harnesses, traces, and replay instructions.
2. Read the installed **code-analysis** skill and use only its relevant Scenario-discovery guidance for a focused pass. Analyze only behaviors and interactions related to the supplied model. Do not repeat the full Phase 1 analysis or silently expand the model's scope.
3. Write `modeling-brief.md` with enough behavioral and interface detail for the supplied scope and the focused Scenario supplement. Add linked companion documents named `modeling-brief-<topic>.md` beside the brief as needed. Record out-of-model Scenarios as coverage gaps rather than changing the supplied model during this phase.
4. Copy usable specification artifacts into `spec/`. Read and follow the installed **spec-generation** skill only for missing Phase 2 responsibilities, including any required MC/Trace wrappers, configs, coverage audit, or instrumentation mapping. Preserve supplied implementations when they already satisfy those responsibilities.
5. Finish with the ordinary Phase 2 output contract so the standard harness phase can consume the workspace.

## Phase 2.5: Adopt and Complete the Harness

1. Inspect supplied instrumentation, harness code, run commands, and traces before creating anything.
2. Read and follow the installed **harness-generation** skill only for missing or unusable Phase 2.5 responsibilities. Prefer adapting supplied tooling over replacing it.
3. If usable traces are already present, adopt them and proceed without rerunning the harness by default. Run the harness when needed to diagnose a problem, refresh missing evidence, or make the traces consumable. Count their coverage by the harness-generation skill's `references/trace-coverage.md`, write `harness/trace-coverage.md`, and add scenarios where the supplied traces fall short of its target.
4. Fix instrumentation, harness, and trace-adaptation problems in the workspace when the normal harness workflow calls for it. Never change files at the original supplied path.
5. Finish with the ordinary Phase 2.5 output contract so the standard validation workflow can start.

## Phase Ownership

This skill changes how the current pipeline phase reuses supplied artifacts. It does not authorize the current agent to execute any additional pipeline phase.

1. Complete only the phase assigned by the launcher prompt.
2. References to other skills borrow the methodology needed for the current phase; they do not authorize performing the referenced skill's phase.
3. Stop after satisfying the current phase's output contract. The pipeline launches each later phase separately.
4. Use the existing **validation-workflow**, **bug-confirmation**, repair loop, and **bug-classification** without changing their methodology when the launcher assigns those phases. They may modify the adopted workspace copies under their normal rules.

## Final Modification Report

Only when the launcher explicitly assigns the final reporting responsibility, compare the original supplied path with the final target workspace and write `.specular-output/byom-modification-report.md` after confirmation, repair, and classification finish.

Keep the report short and include:

- supplied assets reused without modification;
- supplied assets modified in the workspace and why;
- verification assets added by Specular and why;
- relationships that could not be determined reliably.

State explicitly when nothing supplied was modified. This is an agent-produced comparison report, not a mechanically complete patch. Do not modify any verification artifact while preparing it.
__SPECULAR_FILE_END__
cat > 'skills/code_analysis/SKILL.md' <<'__SPECULAR_FILE_END__'
---
name: code-analysis
description: "Code analysis for formal verification. Use when: (1) investigating a system implementation to identify what to model in TLA+, (2) performing bug archaeology on a codebase, (3) producing a modeling brief that guides spec generation."
---

Read `guide.md` for the full workflow methodology.
__SPECULAR_FILE_END__
cat > 'skills/code_analysis/examples/cometbft-modeling-brief.md' <<'__SPECULAR_FILE_END__'
# Modeling Brief: cometbft/cometbft

## 1. System Overview

- **System**: CometBFT (fork of Tendermint) — Go BFT consensus engine for blockchain
- **Language**: Go, ~6200 LOC consensus core (`consensus/state.go` 2671, `consensus/reactor.go` 2010, `consensus/types/` 577), ~6600 LOC supporting types (`types/vote_set.go` 725, `types/validator_set.go` 1118, `state/execution.go` 822, `evidence/` 575+)
- **Protocol**: Tendermint BFT consensus (PBFT variant) with extensions: vote extensions (ABCI++), proposer-based timestamps (PBTS), weighted round-robin proposer selection
- **Key architectural choices**:
  - **Single-writer concurrency**: Only `receiveRoutine` goroutine modifies `RoundState`; all input via channels (`peerMsgQueue`, `internalMsgQueue`, `timeoutTicker`)
  - **WAL-based crash recovery**: Internal messages (own votes) use `WriteSync` (fsync); peer messages use async `Write`; `EndHeightMessage` is the recovery boundary
  - **Snapshot-based gossip**: Per-peer goroutines (`gossipDataRoutine`, `gossipVotesRoutine`, `queryMaj23Routine`) read snapshots of reactor/peer state with inherent TOCTOU races
  - **Three validator set pipeline**: `LastValidators` / `Validators` / `NextValidators` with +2 height delay for validator changes
  - **Vote extensions**: Application-defined data attached to non-nil precommits, verified via ABCI `VerifyVoteExtension`

## 2. Scenarios

### Scenario 1: Vote Extension Lifecycle Defects (HIGH)

**Mechanism**: Asymmetric handling of vote extensions across code paths — proposer vs non-proposer, nil vs non-nil precommit, normal operation vs replay, creation context vs verification context.

**Evidence**:
- Historical: cometbft#5204 — Proposer doesn't self-verify its VE; other validators reject it, causing consensus deadlock (OPEN, unfixed, reported on Seda chain)
- Historical: cometbft#3570 — VE enabled flag incorrectly set for nil precommits, causing remote signer panic (fixed PR#3565)
- Historical: cometbft#2361 — Late precommits in `LastCommit` during `timeout_commit` have unverified VEs, passed to proposer via `PrepareProposal` (spec fix only, PR#2423)
- Historical: cometbft#1253 — Large VEs exceed WAL `maxMsgSize` (1MB), causing node panic on `WriteSync` (OPEN, unfixed)
- Code analysis: `ExtendVote` request includes full block context (txs, last commit, misbehavior) but `VerifyVoteExtension` only gets hash+height+address (execution.go:346-370)
- Code analysis: Extensions only delivered to proposer via `buildExtendedCommitInfoFromStore` (execution.go:528-540)

**Affected code paths**:
- `signVote` / `signAddVote` (state.go:2384-2492) — extension creation
- `addVote` VE verification (state.go:2196-2244) — extension checking
- `defaultDoPrevote` / `enterPrecommit` (state.go:1362-1578) — voting decisions
- `Commit` / `BuildExtendedCommitInfo` (execution.go:397-598) — extension propagation

**Suggested modeling approach**:
- Variables: `voteExtension[Server -> Value]`, `veVerified[Server -> SUBSET Server]`
- Actions: Split precommit into `ExtendAndSignPrecommit` (proposer creates VE) and `VerifyVoteExtension` (other validators check VE). Model the asymmetry where proposer skips self-verification.
- Key invariant: If >1/3 of voting power produces VEs that fail verification, consensus should NOT deadlock (liveness).
- Also model: late precommit arrival during `timeout_commit` with unverified extensions

**Priority**: High
**Rationale**: 4 confirmed issues (1 critical OPEN deadlock), affects production chains (Seda). The proposer self-verification gap (#5204) is an unfixed protocol-level liveness bug.

---

### Scenario 2: Consensus State Machine Liveness / Round Progression (HIGH)

**Mechanism**: Protocol state machine deviates from the Tendermint BFT specification in ways that prevent or delay round/height progression, particularly under message reordering, validator failures, or network conditions.

**Evidence**:
- Historical: tendermint#1745 — Receiving 2f+1 prevotes before proposal prevents termination (CRITICAL, fixed PR#2540)
- Historical: cometbft#1431 — +2/3 nil precommits don't immediately advance to next round; waits for `timeout_precommit` instead (OPEN, spec mismatch)
- Historical: tendermint#1496 — Round synchronization very slow for lagging nodes; cumulative timeout delays (partially fixed)
- Historical: cometbft#3340 — Consensus catch-up failure with short block times; block parts dropped before precommits arrive (OPEN, affects Injective/Sei/Initia)
- Historical: cometbft#3091 — Timeout ticker race: two timeouts in quick succession return wrong timeout info (fixed PR#3092)
- Historical: tendermint#3341 — Single-validator consensus loop stops if signing fails (unfixed)
- Code analysis: `enterPrecommitWait` uses `TriggeredTimeoutPrecommit` flag to prevent re-entry, but round-skip path at addVote:2372 can bypass this (state.go:1584, 2372)
- Code analysis: Guard in `enterPrevoteWait` panics if `!HasTwoThirdsAny()` (state.go:1434) — this is an assertion, not a soft check

**Affected code paths**:
- `enterNewRound` (state.go:1066-1131) — round progression
- `enterPrevoteWait` / `enterPrecommitWait` (state.go:1423-1610) — timeout scheduling
- `addVote` prevote/precommit handlers (state.go:2269-2374) — round-skip logic
- `handleTimeout` (state.go:979-1027) — timeout dispatch

**Suggested modeling approach**:
- Variables: Standard Tendermint vars + `msgReceiveOrder[Server -> Seq(Message)]` to model message ordering
- Actions: Model message delivery as nondeterministic — prevotes can arrive before proposal. Model timeout scheduling and firing.
- Key properties: (1) Liveness: consensus eventually commits if >=2/3 correct and eventually synchronous. (2) The +2/3 nil precommit path should advance without timeout (spec compliance). (3) Round-skip on +2/3 any prevotes/precommits should work correctly.

**Priority**: High
**Rationale**: tendermint#1745 was a critical liveness vulnerability; cometbft#1431 and cometbft#3340 are OPEN affecting production. Round progression is the core liveness mechanism.

---

### Scenario 3: Crash Recovery / WAL Consistency (HIGH)

**Mechanism**: Non-atomic operations between WAL writes, private validator signing state, and block persistence create crash windows where recovery leads to inconsistent state or equivocation.

**Evidence**:
- Historical: tendermint#8739 — Chain halt on WAL replay when PBTS timeliness check fails for replayed proposal (CRITICAL, unfixed path identified)
- Historical: tendermint#3089 — Crashed validator needs manual `priv_validator.json` edit; WAL corruption during crash leaves incomplete replay (partially fixed PR#3246)
- Historical: tendermint#573 — WAL had no checksums/fsync (fixed PR#672)
- Code analysis: Race between privval signing (state.go:2426) and WAL `WriteSync` (state.go:849) — signed vote exists in privval state but not WAL during crash window
- Code analysis: Async WAL writes (peer messages, timeouts) can be lost on crash (state.go:838, 869)
- Code analysis: WAL repair truncates at first corrupt entry, losing subsequent messages (state.go:2637-2671)
- Code analysis: Non-corruption WAL errors proceed anyway: "proceeding to start state anyway" (state.go:345-347)
- Code analysis: 6 `fail.Fail()` crash points in finalization path (state.go:862, 1744, 1761, 1784, 1804, 1812)
- Code analysis: WAL overwritten during replay catchup (wal.go:74-76, acknowledged TODO)
- Code analysis: `EndHeightMessage` is the recovery boundary — must be written after block save, before `ApplyBlock`

**Affected code paths**:
- `finalizeCommit` (state.go:1704-1827) — block finalization with crash points
- `signVote` / `signAddVote` (state.go:2384-2492) — WAL flush before signing
- `catchupReplay` (replay.go:93-170) — WAL replay on startup
- `repairWalFile` (state.go:2639-2671) — WAL repair
- ABCI Handshake (replay.go:240-470) — block replay for crash recovery

**Suggested modeling approach**:
- Variables: `walEntries[Server -> Seq(Entry)]`, `persistedState[Server -> State]`, `privvalLastSigned[Server -> (H,R,S,BlockID)]`
- Actions: `Crash` clears volatile state and potentially truncates WAL (losing last N async entries). `Recover` replays from WAL + ABCI handshake. Split `FinalizeCommit` into sub-steps: SaveBlock, WriteEndHeight, ApplyBlock, SaveState.
- Key invariants: (1) No equivocation: a recovered node never signs a conflicting vote. (2) Committed blocks are never lost. (3) Recovery reaches a consistent state.

**Priority**: High
**Rationale**: tendermint#8739 and tendermint#3089 caused production chain halts. Crash recovery is a classic TLA+ strength — the model checker can explore all crash timings.

---

### Scenario 4: Evidence Handling Defects (MEDIUM)

**Mechanism**: Evidence lifecycle gaps between detection, pending pool, block proposal, and commitment allow double-commitment or evidence loss.

**Evidence**:
- Historical: cometbft#4114 — Same `DuplicateVoteEvidence` committed in two consecutive blocks, creating permanently unsyncable chain (CRITICAL, closed NOT_PLANNED, also affects v1.0)
- Historical: cometbft#2353 — Evidence detection/propagation unreliable in tests (OPEN)
- Historical: tendermint#5560 — Proposer includes already-committed evidence due to clist race (fixed PR#5574)
- Code analysis: No crash injection point between `Commit` (execution.go:298) and `evpool.Update` (execution.go:304) — crash here means committed evidence not marked as committed
- Code analysis: Consensus buffer votes not verified before being added to pending pool (pool.go:461-538)
- Code analysis: Evidence can expire between detection and block inclusion (pool.go:89-98, 128-132)
- Code analysis: Evidence expiration uses AND logic — both `MaxAgeDuration` and `MaxAgeNumBlocks` must be exceeded (verify.go:309-317)

**Affected code paths**:
- `AddEvidence` / `ReportConflictingVotes` (pool.go:136-188) — evidence entry
- `CheckEvidence` (pool.go:194-232) — block validation
- `Update` / `markEvidenceAsCommitted` (pool.go:107-358) — lifecycle transitions
- `processConsensusBuffer` (pool.go:461-538) — buffered vote processing

**Suggested modeling approach**:
- Variables: `pendingEvidence[SUBSET Evidence]`, `committedEvidence[SUBSET Evidence]`
- Actions: `DetectEquivocation`, `ProposeBlockWithEvidence`, `CommitBlock`, `UpdateEvidencePool`
- Key invariant: `CommittedInvariant`: for all blocks B1, B2 where B1.height < B2.height, `B1.evidence ∩ B2.evidence = {}`
- Model the crash window between Commit and evpool.Update

**Priority**: Medium
**Rationale**: cometbft#4114 creates permanently unsyncable chains — a critical unfixed bug. The evidence lifecycle is naturally expressible in TLA+.

---

### Scenario 5: Locking / Unlocking Protocol Correctness (MEDIUM)

**Mechanism**: The Tendermint locking mechanism (`LockedRound`/`LockedBlock`, `ValidRound`/`ValidBlock`) has complex multi-path logic in `enterPrecommit` and `addVote` that must maintain safety invariants across all paths.

**Evidence**:
- Historical: tendermint#1551 — Miss to lock/commit on conflicting votes (design defect, unfixed)
- Historical: tendermint#9251 — Discussion of unlock-on-polka correctness
- Historical: tendermint#1047 — Livelock bug in spec with Byzantine validator (mitigated by gossip)
- Code analysis: `enterPrecommit` has 5 distinct paths (state.go:1459-1578): nil polka → precommit nil; nil-polka with lock → unlock + precommit nil; polka for locked block → relock + precommit; polka for proposal block → lock + precommit; polka for unknown block → unlock + precommit nil
- Code analysis: `addVote` prevote handler has complex unlock/relock at (state.go:2279-2324): updates `ValidBlock`/`ValidRound` and potentially unlocks if polka for different block at higher round
- Code analysis: `POLRound` not validated against `Round` in Proposal (proposal.go:59-61) — `POLRound >= Round` passes validation
- Code analysis: Proposal with `Height == 0` passes `ValidateBasic` despite votes/VoteSet rejecting height 0 (proposal.go:53 vs vote.go:283)

**Affected code paths**:
- `enterPrecommit` (state.go:1459-1578) — main locking logic
- `addVote` prevote handler (state.go:2269-2346) — ValidBlock/ValidRound updates, unlock
- `defaultDoPrevote` (state.go:1362-1420) — locked block prevoting
- `defaultSetProposal` (state.go:1920-1967) — proposal validation

**Suggested modeling approach**:
- Variables: Standard `lockedRound`, `lockedValue`, `validRound`, `validValue` per server
- Actions: Model all 5 `enterPrecommit` paths explicitly. Model the prevote handler's unlock/relock logic.
- Key invariants: (1) If a node is locked on block B at round R, it only precommits B unless it sees a polka for a different block at round > R. (2) ElectionSafety: at most one value can be committed per height.
- Explicitly model the case where `POLRound >= Round` to check if it creates a safety issue

**Priority**: Medium
**Rationale**: The locking protocol is the core safety mechanism. 5 distinct code paths in `enterPrecommit` create significant verification burden. Historical bugs confirm this area is error-prone.

---

### Scenario 6: Block Execution Crash Atomicity (LOW)

**Mechanism**: The `applyBlock` function in `state/execution.go` performs a multi-step sequence (FinalizeBlock → SaveResponse → Commit → evpool.Update → SaveState) with crash windows between each step. Some crash points lead to inconsistent state.

**Evidence**:
- Code analysis: Crash after Commit but before SaveState means app is committed but CometBFT state is stale (execution.go:310-312) — most dangerous partial-failure
- Code analysis: Crash between SaveFinalizeBlockResponse and Commit — app may have accumulated state not committed (execution.go:271)
- Code analysis: 4 explicit `fail.Fail()` crash injection points (execution.go:264, 271, 306, 314)
- Code analysis: ABCI Handshake handles recovery with multiple cases (replay.go:416-470)
- Code analysis: Error message "commit failed for application" used for both `updateState` and `Commit` errors (execution.go:294, 300)

**Affected code paths**:
- `applyBlock` (execution.go:230-331) — full execution sequence
- `Commit` (execution.go:397-433) — app commit with mempool lock
- ABCI Handshake `ReplayBlocks` (replay.go:240-470) — recovery paths

**Suggested modeling approach**:
- Variables: `appState[Server -> State]`, `cometState[Server -> State]`, `blockStore[Server -> Seq(Block)]`
- Actions: Split `ApplyBlock` into sub-steps with `Crash` between each
- Key invariant: After recovery, `appState` and `cometState` are consistent

**Priority**: Low (for primary spec)
**Rationale**: The ABCI Handshake recovery logic is well-documented and has crash injection testing. Lower priority than protocol-level scenarios unless crash atomicity is a specific verification target.

## 3. Modeling Recommendations

### 3.1 Model

| What | Why | How |
|------|-----|-----|
| Vote extension asymmetry | Scenario 1: unfixed deadlock #5204, 4 historical bugs | Add VE creation/verification as separate actions; model proposer self-skip |
| Message ordering nondeterminism | Scenario 2: #1745 critical liveness fix, #1431 open | Allow prevotes/precommits to arrive before proposal |
| Round-skip on +2/3 any | Scenario 2: #1496 slow sync, #3340 catch-up failure | Model round advancement on +2/3 any votes |
| Crash and WAL recovery | Scenario 3: #8739 chain halt, #3089 manual recovery | `Crash` action + `Recover` from WAL; split finalization into steps |
| Evidence lifecycle | Scenario 4: #4114 critical double-commit | Track evidence through pending → committed states |
| Locking protocol (all 5 paths) | Scenario 5: core safety mechanism, #1551 | Model all `enterPrecommit` paths; verify lock/unlock invariants |
| Validator set rotation | Scenario 5/6: +2 height delay, 3-set pipeline | Track `LastValidators`/`Validators`/`NextValidators` |

### 3.2 Do Not Model

| What | Why |
|------|-----|
| Gossip protocol details (TOCTOU races) | Scenario 5 gossip issues are implementation-level Go concurrency bugs, not protocol logic. Model message delivery as nondeterministic instead. |
| Signature verification | Cryptographic details abstracted as `isValid(sig, pubkey)` |
| WAL file format / checksums | Below TLA+ abstraction level; model WAL as a sequence that can lose tail entries on crash |
| Mempool / transaction ordering | Not related to consensus safety |
| P2P network layer | Abstract as nondeterministic message delivery |
| Block sync mode | Separate protocol; model consensus mode only |
| PBTS timeliness checks | Not present in the analyzed codebase version; can be added later |
| ProposerPriority hash (#5609) | Implementation-level arithmetic issue, not protocol logic |

## 4. Proposed Extensions

| Extension | Variables | Purpose | Scenario |
|-----------|-----------|---------|------------|
| Vote extensions | `voteExtension`, `veVerified` | Model VE creation/verification asymmetry | Scenario 1 |
| Message ordering | (encoded in action enabling) | Allow prevotes before proposal | Scenario 2 |
| Timeout modeling | `timeoutScheduled`, `timeoutFired` | Model timeout-based round progression | Scenario 2 |
| Crash recovery | `walEntries`, `persistedState`, `privvalLastSigned` | Model crash windows and recovery | Scenario 3 |
| Evidence lifecycle | `pendingEvidence`, `committedEvidence` | Track evidence through states | Scenario 4 |
| Lock/unlock paths | `lockedRound`, `lockedValue`, `validRound`, `validValue` | All 5 enterPrecommit paths | Scenario 5 |
| Validator rotation | `lastVals`, `curVals`, `nextVals`, `heightValsChanged` | 3-set pipeline with +2 delay | Scenario 5/6 |

## 5. Proposed Invariants

| Invariant | Type | Description | Targets |
|-----------|------|-------------|---------|
| ElectionSafety | Safety | At most one value committed per height | Standard, Scenario 5 |
| Agreement | Safety | No two correct nodes commit different values at the same height | Standard, Scenario 5 |
| Validity | Safety | Only proposed values can be committed | Standard |
| VELiveness | Liveness | Consensus eventually commits even if some VEs fail verification, provided <1/3 are invalid | Scenario 1, #5204 |
| NoPhantomVE | Safety | Extensions in `PrepareProposal` that were not verified should be identifiable | Scenario 1, #2361 |
| RoundProgress | Liveness | If +2/3 correct and eventually synchronous, consensus commits within bounded rounds | Scenario 2, #1431 |
| NilPrecommitAdvance | Liveness | After +2/3 nil precommits, next round eventually starts | Scenario 2, #1431 |
| CrashRecoveryConsistency | Safety | After crash and recovery, node does not equivocate | Scenario 3, #8739 |
| CommittedBlockDurability | Safety | A committed block is never lost | Scenario 3 |
| EvidenceUniqueness | Safety | Same evidence never committed in two different blocks | Scenario 4, #4114 |
| LockSafety | Safety | A locked node only precommits its locked value unless it sees a polka at higher round | Scenario 5 |
| POLRoundValidity | Safety | POLRound < Round for all proposals with POLRound >= 0 | Scenario 5, proposal.go:59 |

## 6. Findings Pending Verification

### 6.1 Model-Checkable

| ID | Description | Expected invariant violation | Scenario |
|----|-------------|----------------------------|------------|
| MC-1 | Proposer VE self-verification skip causes deadlock with >1/3 invalid VEs | VELiveness violation | Scenario 1 |
| MC-2 | Late precommits during timeout_commit have unverified VEs | NoPhantomVE violation | Scenario 1 |
| MC-3 | +2/3 nil precommits: immediate advance vs timeout — safety equivalence | Verify NilPrecommitAdvance holds under both | Scenario 2 |
| MC-4 | Prevotes arriving before proposal under Byzantine strategy | RoundProgress violation without fix | Scenario 2 |
| MC-5 | Crash between privval signing and WAL WriteSync | CrashRecoveryConsistency violation | Scenario 3 |
| MC-6 | Crash after Commit but before evpool.Update | EvidenceUniqueness violation | Scenario 4 |
| MC-7 | POLRound >= Round in proposal | LockSafety or ElectionSafety violation | Scenario 5 |
| MC-8 | All 5 enterPrecommit paths preserve locking invariant | LockSafety | Scenario 5 |
| MC-9 | Crash after block save but before EndHeightMessage | CommittedBlockDurability | Scenario 3 |
| MC-10 | Round skip on +2/3 any precommits with concurrent height advance | ElectionSafety | Scenario 2/5 |

### 6.2 Test-Verifiable

| ID | Description | Suggested test approach |
|----|-------------|----------------------|
| TV-1 | Large vote extension exceeds WAL maxMsgSize | Unit test: create VE > 1MB, verify WAL behavior |
| TV-2 | VoteSetBitsMessage missing Round >= 0 validation | Unit test: send VoteSetBitsMessage with negative round |
| TV-3 | Proposal accepts Height == 0 (inconsistent with Vote/VoteSet) | Unit test: create Proposal with Height=0, verify ValidateBasic |
| TV-4 | Consensus buffer votes not verified before pending pool | Integration test: inject invalid conflicting votes into buffer |
| TV-5 | Data race when logging consensus.State during shutdown (#653) | Race detector test during Stop() with active receiveRoutine |
| TV-6 | Evidence duplicate detection O(n^2) in CheckEvidence | Benchmark with many evidence items |

### 6.3 Code-Review-Only

| ID | Description | Suggested action |
|----|-------------|-----------------|
| CR-1 | `RemovePeer` is a no-op in reactor (reactor.go:229-239) | Implement cleanup; goroutine leak window |
| CR-2 | `ExtendVote` panics instead of returning error (execution.go:359) | Consider returning error for graceful handling |
| CR-3 | Duplicate "commit failed" error message (execution.go:294, 300) | Fix error message at line 294 |
| CR-4 | WAL overwrite during replay acknowledged TODO (wal.go:74-76) | Add read/append mode separation |
| CR-5 | Non-corruption WAL errors proceed anyway (state.go:345-347) | Consider making this fatal |

## 7. Reference Pointers

- **Full analysis report**: see the [Specular case-studies repository](https://github.com/specular-org/specula-case-studies) for the complete cometbft analysis
- **Key source files**:
  - `artifact/cometbft/consensus/state.go` (2671 lines) — core state machine
  - `artifact/cometbft/consensus/reactor.go` (2010 lines) — gossip and message routing
  - `artifact/cometbft/types/vote_set.go` (725 lines) — vote tracking and quorum
  - `artifact/cometbft/state/execution.go` (822 lines) — block execution
  - `artifact/cometbft/evidence/pool.go` (575 lines) — evidence lifecycle
  - `artifact/cometbft/consensus/replay.go` (563 lines) — crash recovery
  - `artifact/cometbft/consensus/wal.go` (435 lines) — write-ahead log
- **GitHub issues (CometBFT)**: #5204, #1431, #1253, #3340, #3570, #3195, #3091, #2361, #4114, #2353
- **GitHub issues (Tendermint)**: #1745, #1047, #1496, #1551, #3341, #8739, #3089, #573, #5560
- **Reference algorithm**: Tendermint BFT (Buchman, Kwon, Milosevic, 2018, arXiv:1807.04938)
- **Reference TLA+ spec**: Tendermint BFT TLA+ spec from Informal Systems (for syntax patterns)
__SPECULAR_FILE_END__
cat > 'skills/code_analysis/examples/dpdk-ring-modeling-brief.md' <<'__SPECULAR_FILE_END__'
# Modeling Brief: DPDK rte_ring

## 1. System Overview

- **System**: DPDK rte_ring — lock-free multi-producer/multi-consumer ring buffer used in 10-100 Gbps networking (AWS, Azure, telecom)
- **Language**: C, ~1500 LOC core logic across `lib/ring/`
- **Protocol**: Two-phase lock-free enqueue/dequeue — CAS to reserve head slots, spin-wait to publish tail
- **Key architectural choices**:
  - Four sync modes: MP/MC (32-bit CAS), HTS (64-bit CAS, serialized), RTS (64-bit CAS with counters), SP/SC (no atomics)
  - Tail must advance **in-order** in MP/MC — this creates the "convoy problem" when a thread stalls
  - RTS solves this with a counter mechanism: only the last thread (matching counter) advances tail position
  - 32-bit head/tail counters with modular arithmetic, capacity bounded by 2^31
- **Concurrency model**: Lock-free, pinned-core polling (no preemption assumed). Designed for DPDK's run-to-completion threading model.

## 2. Scenarios

### Scenario 1: Two-Phase Commit Stall / Liveness (HIGH)

**Mechanism**: The two-phase protocol (CAS head → write data → update tail with in-order spin-wait) creates a window where a stalled/crashed thread blocks all subsequent tail updates, preventing consumers from seeing any new data.

**Evidence**:
- Historical: Producer stall causes 10+ second hangs with oversubscribed threads (mailing list report, users@dpdk.org/msg08325.html)
- Historical: Producer crash permanently deadlocks ring (confirmed by Konstantin Ananyev, dev@dpdk.org/msg289265.html)
- Historical: CAS-retry livelock under oversubscription (shines77/RingQueue#1, confirmed for DPDK)
- Code analysis: MP/MC tail-wait at `rte_ring_c11_pvt.h:36-37` — `rte_wait_until_equal_32` blocks indefinitely until predecessor updates tail
- Code analysis: HTS blocks ALL threads at `rte_ring_hts_elem_pvt.h:63` — `head != tail` means one thread is in-flight, all others spin
- Code analysis: RTS mitigates via counter mechanism at `rte_ring_rts_elem_pvt.h:24-62` — tail.cnt tracks completions, only last thread moves tail.pos
- Code analysis: RTS htd_max bounds head-tail divergence at `rte_ring_rts_elem_pvt.h:77`

**Affected code paths**:
- `__rte_ring_update_tail` (MP/MC spin-wait): `rte_ring_c11_pvt.h:35-37`
- `__rte_ring_hts_head_wait` (HTS serialization): `rte_ring_hts_elem_pvt.h:56-69`
- `__rte_ring_rts_update_tail` (RTS counter mechanism): `rte_ring_rts_elem_pvt.h:24-62`
- `__rte_ring_rts_head_wait` (RTS HTD throttle): `rte_ring_rts_elem_pvt.h:68-83`

**Suggested modeling approach**:
- Variables: `head[Side]`, `tail[Side]`, `phase[Thread]` ∈ {Idle, Reserved, Writing, Done}, `cnt[Side]` (for RTS)
- Actions: `Reserve` (CAS head), `WriteData` (copy elements), `PublishTail` (update tail with mode-specific logic)
- Add `Stall(t)` / `Crash(t)` action that freezes a thread between Reserve and PublishTail
- Model all three MT modes: MP/MC (in-order tail wait), HTS (head==tail gate), RTS (counter-based tail)
- Granularity: Reserve and PublishTail are separate actions (the stall window between them is the core issue)

**Priority**: High
**Rationale**: Fundamental design-level issue affecting production deployments. RTS mode's counter mechanism is the primary correctness target — it's complex enough to harbor subtle bugs. Three distinct algorithms (MP/MC, HTS, RTS) solving the same problem with different trade-offs makes this ideal for comparative model checking.

---

### Scenario 2: Memory Ordering / Stale Read Vulnerabilities (HIGH)

**Mechanism**: Incorrect or insufficient memory ordering in the head-move CAS / tail-update pattern allows threads to observe stale values of the opposing side's tail, causing underflow in free-space computation → data corruption.

**Evidence**:
- Historical: `a4ad0eba9d` (2025) — CRITICAL fix for default MP/MC mode, latent ~7 years
- Historical: `66d5f96278` (2025) — CRITICAL fix for HTS mode, latent ~5.5 years
- Historical: `36b69b5f95` (2025) — CRITICAL fix for RTS mode, latent ~5.5 years
- Historical: Gavin Hu 2018 fix — stale tail reads on ARM/POWER, up to 27.6% latency impact
- Code analysis: HTS `update_tail` stores 32-bit `pos.tail` while `head_wait` reads 64-bit `raw` — mixed-width atomic access (`rte_ring_hts_elem_pvt.h:42` vs `:61`)
- Code analysis: RTS producer releases 64-bit `tail.raw`, consumer acquires 32-bit sub-field — cross-width pairing

**Affected code paths**: `__rte_ring_headtail_move_head` (C11 path), `__rte_ring_hts_move_head`, `__rte_ring_rts_move_head`, all `update_tail` variants

**Suggested modeling approach**:
- Model "stale read" as nondeterministic: when a thread reads the opposing tail, it may see the current value OR any older value
- Variables: `visibleTail[Thread][Side]` — each thread's view of the opposing tail (can lag behind actual)
- Action: `StaleRead(t)` — thread t's view of opposing tail is set to any value between its last observation and the actual value
- Check: `RingSafety` — no thread reserves beyond actual capacity (free-space computation must not underflow)

**Priority**: High
**Rationale**: 4+ critical bugs over 7 years, all sharing the same mechanism. The Nov 2025 fixes demonstrate this mechanism remains active. Memory ordering bugs are notoriously hard to find by testing (hidden on x86, manifests only on specific ARM variants). A stale-read model can catch the *consequence* (capacity underflow) even though TLA+ doesn't model memory ordering directly.

---

### Scenario 3: Peek Mode Atomicity Gaps (MEDIUM)

**Mechanism**: The START/FINISH split-operation API extends the two-phase window to user-controlled duration. Missing abort handling and double-START create deadlock or corruption.

**Evidence**:
- Code analysis: HTS double-START self-deadlocks — second `head_wait` spins forever (`rte_ring_peek_elem_pvt.h:119-135`)
- Code analysis: ST double-START creates overlapping reservations → data corruption on FINISH
- Code analysis: Crash between START/FINISH permanently deadlocks HTS ring, stalls ST ring
- Code analysis: Passing `n=0` to FINISH aborts (documented by example at `rte_ring_peek.h:36-41`)

**Affected code paths**: `__rte_ring_do_enqueue_start`, `rte_ring_enqueue_elem_finish`, `__rte_ring_hts_set_head_tail`, `__rte_ring_st_set_head_tail`

**Suggested modeling approach**:
- Extend the phase model: `phase[Thread]` ∈ {Idle, PeekStarted, PeekFinished}
- Action: `PeekStart(t)` — reserve slots, enter PeekStarted
- Action: `PeekFinish(t, n)` — commit n slots (n=0 for abort)
- Add `Crash(t)` between PeekStart and PeekFinish
- Check: no permanent deadlock after crash (liveness)

**Priority**: Medium
**Rationale**: Peek mode is less widely used than the core enqueue/dequeue, but it exercises the same two-phase protocol with an extended window. The double-START deadlock and crash-recovery gaps are concrete issues worth verifying.

---

### Scenario 4: RTS Counter Overflow / ABA (LOW)

**Mechanism**: The RTS 64-bit CAS packs (cnt, pos) into a single word. The 32-bit counter wraps at 2^32 operations, creating a theoretical ABA window.

**Evidence**:
- Code analysis: `rte_ring_rts_elem_pvt.h:169` — 64-bit CAS on `(cnt, pos)` pair
- Code analysis: At 100M ops/sec, counter wraps in ~43 seconds
- Code analysis: DPDK's pinned-core model mitigates this (no long preemptions), but VMs with live migration could trigger it

**Affected code paths**: `__rte_ring_rts_move_head`, `__rte_ring_rts_update_tail`

**Suggested modeling approach**:
- Model counter as a small finite domain (e.g., 0..3) to force wraparound
- Check if ABA causes duplicate slot reservation or double tail advance
- This is secondary to Scenario 1/2 but worth checking if counter domain is small enough

**Priority**: Low
**Rationale**: Theoretical vulnerability. DPDK's operational model (pinned cores) makes it practically safe, but the algorithm provides no formal guarantee. Model checking with small counter domains can verify robustness.

## 3. Modeling Recommendations

### 3.1 Model (with rationale)

| What | Why | How |
|------|-----|-----|
| Two-phase commit protocol | Scenario 1: core mechanism, 3 production-impact reports | Reserve (CAS head) and PublishTail as separate actions with thread scheduling between them |
| All 3 MT modes (MP/MC, HTS, RTS) | Scenario 1: comparative analysis of stall behavior | Mode parameter on ring; same invariants, different tail-update logic |
| RTS counter mechanism | Scenario 1: most complex protocol, primary correctness target | Model (cnt, pos) pair, counter-based tail advancement |
| Thread stall/crash | Scenario 1: the trigger for convoy/deadlock | Nondeterministic Stall(t) action that freezes a thread in Reserved phase |
| Stale reads of opposing tail | Scenario 2: root cause of 4+ critical bugs | Nondeterministic StaleRead — thread may see any older tail value |
| Peek START/FINISH | Scenario 3: extends two-phase window | Additional PeekStarted phase with crash between start/finish |
| Bounded counter (RTS) | Scenario 4: ABA verification | Small finite counter domain forces wraparound during model checking |

### 3.2 Do Not Model (with rationale)

| What | Why |
|------|-----|
| Element copy mechanics | Pure memory copying — no protocol logic. Integer overflow in scaling (Scenario 5) is a C-level arithmetic issue, not model-checkable |
| Ring creation / lifecycle | API safety issues (Scenario 4) are type-system/runtime-guard problems, not protocol logic |
| SP/SC mode | Single-threaded — no concurrency to model check |
| Zero-copy peek internals | Same protocol as regular peek, just returns pointers instead of copying. No additional concurrency concern |
| Generic vs C11 implementation | They implement the same algorithm with different barrier strategies. The stale-read model captures the consequence of ordering bugs without modeling barriers directly |
| `rte_ring_count` / `rte_ring_empty` accuracy | Known-documented best-effort behavior. Not a safety concern |
| Cache-line alignment / performance | Performance optimization, not correctness |

## 4. Proposed Extensions

| Extension | Variables | Purpose | Scenario |
|-----------|-----------|---------|------------|
| Thread phases | `phase[Thread]` ∈ {Idle, Reserved, Writing, Done} | Model the two-phase commit window | Scenario 1 |
| Per-mode tail update | `mode` ∈ {MPMC, HTS, RTS} | Comparative analysis of three algorithms | Scenario 1 |
| RTS counters | `headCnt`, `tailCnt` | Model counter-based tail deferral | Scenario 1, 4 |
| HTD throttle | `htdMax` | Bound head-tail divergence in RTS | Scenario 1 |
| Thread stall | `stalled[Thread]` ∈ BOOLEAN | Model preemption / crash between phases | Scenario 1 |
| Stale tail view | `visibleTail[Thread]` | Model weak memory ordering effects | Scenario 2 |
| Peek phases | Extended phase ∈ {PeekStarted, PeekFinished} | Model START/FINISH split operations | Scenario 3 |

## 5. Proposed Invariants

| Invariant | Type | Description | Targets |
|-----------|------|-------------|---------|
| RingSafety | Safety | No data loss, no duplicate reads: every enqueued element is dequeued exactly once | Standard, all scenarios |
| NoOverwrite | Safety | A producer never writes to a slot that a consumer hasn't finished reading | Scenario 1, 2 |
| NoStaleRead | Safety | A consumer never reads a slot that a producer hasn't finished writing | Scenario 1, 2 |
| CapacityBound | Safety | Number of in-flight elements never exceeds ring capacity | Scenario 2 (stale read → underflow) |
| TailMonotonicity | Safety | tail.pos is monotonically non-decreasing (modulo 2^32) | Scenario 1 |
| CounterConsistency | Safety | RTS: tail.cnt <= head.cnt always | Scenario 1, 4 |
| NoABA | Safety | No thread's CAS succeeds on a value that has wrapped around to a previous state | Scenario 4 |
| TailProgress | Liveness | If no thread is stalled and the ring is non-empty, tail eventually advances | Scenario 1 |
| RTSBoundedStall | Liveness | In RTS mode, if one thread stalls, other threads can still make progress (up to htd_max) | Scenario 1 |
| MPMCStall | Liveness (negative) | In MP/MC mode, one stalled thread blocks ALL tail progress — verify this is the case | Scenario 1 |
| HTSStall | Liveness (negative) | In HTS mode, one in-flight thread blocks ALL other threads — verify this is the case | Scenario 1 |
| PeekRecovery | Liveness | After a peek-START thread crashes, ring can be recovered via reset | Scenario 3 |

## 6. Findings Pending Verification

### 6.1 Model-Checkable

| ID | Description | Expected invariant violation | Scenario |
|----|-------------|----------------------------|------------|
| MC-1 | RTS counter mechanism correctness under out-of-order thread completion | CounterConsistency, RingSafety | 1 |
| MC-2 | RTS with stalled thread: other threads can still enqueue/dequeue up to htd_max | RTSBoundedStall (should pass) vs MPMCStall (should fail for MP/MC) | 1 |
| MC-3 | Stale read of opposing tail causes capacity underflow | CapacityBound violation with StaleRead enabled | 2 |
| MC-4 | RTS counter ABA with small counter domain (e.g., 0..3) | NoABA, RingSafety | 4 |
| MC-5 | Peek double-START causes ring invariant violation | RingSafety (ST mode), TailProgress (HTS deadlock) | 3 |
| MC-6 | Peek crash-recovery: ring stuck after crash between START/FINISH | PeekRecovery (expected fail without reset) | 3 |
| MC-7 | MP/MC: producer crash → ring permanently stuck | TailProgress (expected fail) | 1 |

### 6.2 Test-Verifiable

| ID | Description | Suggested test approach |
|----|-------------|----------------------|
| TV-1 | Integer overflow in `nr_num = num * scale` (`rte_ring_elem_pvt.h:148`) | Unit test with esize=4096, large batch, verify element copy correctness |
| TV-2 | `count=1` creates zero-capacity ring | Create ring with count=1, verify enqueue returns 0 |
| TV-3 | `count=0` with EXACT_SZ creates zero-capacity ring | Create ring with count=0 + EXACT_SZ, check behavior |
| TV-4 | Peek FINISH on unsupported mode (release build) | Call peek APIs on MT_RTS ring in release build, check for UB |
| TV-5 | `htd_max` setter is not thread-safe | Concurrent `set_htd_max` + enqueue, use ThreadSanitizer |

### 6.3 Code-Review-Only

| ID | Description | Suggested action |
|----|-------------|-----------------|
| CR-1 | Mixed-width atomic access in HTS (32-bit store / 64-bit load) — formally UB in C11 | Align with peek-mode path that uses 64-bit store |
| CR-2 | Cross-width release/acquire in RTS (64-bit release / 32-bit acquire) | Document or align to same width |
| CR-3 | No esize stored in ring struct | Add esize field + runtime check in debug builds |
| CR-4 | HTD stale tail read in `__rte_ring_rts_head_wait` uses plain volatile | Use explicit atomic load with acquire |
| CR-5 | `rte_ring_reset` non-atomic across prod/cons | Document specific failure mode or use single atomic reset |

## 7. Reference Pointers

- **Full analysis report**: see the [Specular case-studies repository](https://github.com/specular-org/specula-case-studies) for the complete dpdk-ring analysis
- **Key source files**:
  - `lib/ring/rte_ring_elem_pvt.h` — core enqueue/dequeue (474 lines)
  - `lib/ring/rte_ring_c11_pvt.h` — C11 atomics CAS + tail update (143 lines)
  - `lib/ring/rte_ring_rts_elem_pvt.h` — RTS counter mechanism (282 lines)
  - `lib/ring/rte_ring_hts_elem_pvt.h` — HTS serialized mode (267 lines)
  - `lib/ring/rte_ring_peek_elem_pvt.h` — Peek START/FINISH (169 lines)
  - `lib/ring/rte_ring_core.h` — Data structures (164 lines)
- **Critical commits**: `a4ad0eba9d`, `66d5f96278`, `36b69b5f95` (memory ordering fixes, Nov 2025)
- **Mailing list threads**: LWP stall (users@dpdk.org/msg08325.html), producer crash (dev@dpdk.org/msg289265.html), count/empty RFC (dev@dpdk.org/msg165654.html)
- **ARM blog**: "When a barrier does not block: The pitfalls of partial order" (Herd7 litmus tests for the memory ordering bugs)
- **Test suite**: `app/test/test_ring.c` (functional), `app/test/test_ring_stress.c` + mode-specific stress tests (MP/MC, RTS, HTS, peek)
__SPECULAR_FILE_END__
cat > 'skills/code_analysis/examples/hashicorp-raft-modeling-brief.md' <<'__SPECULAR_FILE_END__'
# Modeling Brief: hashicorp/raft

## 1. System Overview

- **System**: hashicorp/raft — Go Raft consensus library used by Consul, Nomad, Vault
- **Language**: Go, ~3600 LOC core logic
- **Protocol**: Raft (with PreVote extension, Leadership Transfer, joint consensus config changes)
- **Key architectural choices**:
  - Heartbeat runs in an **independent goroutine** separate from log replication (replication.go:385)
  - Uses **leader lease** (lastContact-based) instead of read-index for leader liveness
  - Tracks **two configurations**: `committed` and `latest` (uncommitted) separately
  - `persistVote` writes term and votedFor in **two separate disk operations** (raft.go:1135-1141)
- **Concurrency model**: Main state machine on single goroutine; replication and heartbeat on separate per-peer goroutines

## 2. Scenarios

### Scenario 1: Leader Cannot Self-Detect Failure (HIGH)

**Mechanism**: Leader fails to detect its own abnormality (storage hang, term superseded) and continues operating, causing cluster unavailability or split-brain.

**Evidence**:
- Historical: #503 — LogStore hang + heartbeat independence = entire cluster stuck (production)
- Historical: #522 — Leader cannot load snapshot, doesn't step down (production)
- Historical: #614 — Corrupted storage node wins elections repeatedly for 10 minutes (production)
- Code analysis: replication.go:412 — heartbeat does not check `resp.Term` (3 code paths, only heartbeat missing the check)

**Affected code paths**:
- `heartbeat()` (replication.go:385-439) — independent goroutine, no term check
- `replicateTo()` (replication.go:199-282) — checks resp.Term at line 239
- `pipelineDecode()` (replication.go:540-560) — checks resp.Term at line 548
- `checkLeaderLease()` (raft.go:1037-1082) — uses latestConfig for quorum

**Suggested modeling approach**:
- Variables: `leaseContact [Server -> SUBSET Server]`, `diskBlocked [Server -> BOOLEAN]`
- Actions: Split AppendEntries into `ReplicateEntries` (needs disk, checks term) and `SendHeartbeat` (no disk, no term check). Split response handling into `HandleReplicateResponse` (checks term) and `HandleHeartbeatResponse` (no term check, records contact).
- Add `CheckLeaderLease` and `DiskBlock`/`DiskUnblock` actions

**Priority**: High
**Rationale**: 3 severe production bugs sharing the same root cause. The heartbeat independence is a unique architectural choice not present in other Raft implementations. The heartbeat term-check omission (Issue #666) was confirmed as a real bug.

---

### Scenario 2: Configuration Change Safety (HIGH)

**Mechanism**: Inconsistent use of `committed` vs `latest` configuration across different code paths. Different functions use different versions of the configuration, which can lead to inconsistent decisions during config changes.

**Evidence**:
- Historical: commit `38cb186` — removed node can still vote
- Historical: commit `656e6c0` — NonVoter can transition to Candidate
- Historical: #472 — config divergence causes permanent election deadlock (production, multiple independent reports)
- Code analysis: committed vs latest usage table (analysis-report.md Section 6.3)

**Affected code paths**:
- `quorumSize()` uses latest (raft.go:1089)
- `checkLeaderLease()` uses latest (raft.go:1049)
- Leader step-down check uses committed (raft.go:798)
- Vote eligibility uses latest (raft.go:1645)
- `electSelf` sends to latest (raft.go:1096)

**Suggested modeling approach**:
- Variables: `committedConfig [Server -> SUBSET Server]`, `latestConfig [Server -> SUBSET Server]`
- Actions: Add `ProposeConfigChange` with one-uncommitted-at-a-time constraint. Update committed config in `AdvanceCommitIndex`. Followers update configs on AppendEntries accept.
- Key: election quorum, lease check, and commit quorum all use `latestConfig`, while leader step-down uses `committedConfig`

**Priority**: High
**Rationale**: 4+ historical bugs, has confirmed unfixed issue (#472). The committed/latest distinction is systematic and affects many code paths. TLA+ is well-suited for exploring config change + election interaction state space.

---

### Scenario 3: Non-Atomic Persistence (MEDIUM)

**Mechanism**: Operations that persist multiple values in separate disk writes. A crash between writes leaves inconsistent state.

**Evidence**:
- Code analysis: raft.go:1135-1141 — `persistVote` writes term then votedFor separately
- Historical: #85 — panic after restoring from old snapshot (open 10 years)
- Historical: #86 — `TrailingLogs=0` crashes after snapshot (open 8 years)
- Code analysis: raft.go:1540 — developer TODO acknowledging lastLog cache stale after truncation + StoreLogs failure

**Affected code paths**:
- `persistVote()` (raft.go:1135-1141) — SetUint64(term), then Set(votedFor)
- `appendEntries` truncation path (raft.go:1526-1543) — DeleteRange then StoreLogs

**Suggested modeling approach**:
- Variables: `persistedTerm`, `persistedVotedFor`, `pendingVote`
- Actions: Split `HandleRequestVoteRequest` grant-with-higher-term into two steps: step 1 persists term only, step 2 (`CompletePersistVote`) persists votedFor and sends response. Model `Crash` recovering from persisted (not volatile) state.
- Also provide `HandleRequestVoteRequestAtomic` for trace validation (normal non-crash path)

**Priority**: Medium
**Rationale**: Long-standing unfixed bugs (#85, #86). Crash recovery is a classic TLA+ strength. The non-atomic persistVote is a concrete crash window that could violate vote safety.

---

### Scenario 4: Copy-Paste / Incomplete Implementation (LOW)

**Mechanism**: PreVote implemented by copying RequestVote code, with some paths missing necessary modifications.

**Evidence**:
- Confirmed: raft.go:1738 — metrics label "requestVote" should be "requestPreVote" (PR #665 accepted)
- Historical: commit `42d3446` — granting PreVote incorrectly updates leader last-contact
- Code analysis: raft.go:1758 — requestPreVote missing `len(req.ID) > 0` guard

**Priority**: Low
**Rationale**: Not suitable for TLA+ modeling. These are code-level issues better found by systematic code comparison (requestVote vs requestPreVote, line by line).

---

### Scenario 5: Error Handling Gaps (LOW)

**Mechanism**: Incomplete recovery paths after disk/network failures, leaving intermediate state inconsistent.

**Evidence**:
- Code analysis: configuration.go:352 — EncodeConfiguration panics on error
- Code analysis: raft.go:2210 — timeoutNow has no state guard
- Historical: #498 — `Apply()` permanently deadlocks when quorum lost (3+ years open)

**Priority**: Low (for TLA+ modeling)
**Rationale**: Most of these are better verified by testing or code review. The timeoutNow issue requires Byzantine-like assumptions (abnormal node sending RPCs). The Apply() deadlock is a liveness issue in the Go channel implementation, not protocol logic.

## 3. Modeling Recommendations

### 3.1 Model

| What | Why | How |
|------|-----|-----|
| Independent heartbeat path | Scenario 1: root cause of 3 production bugs, confirmed Issue #666 | Split AppendEntries send/response into heartbeat vs replicate variants |
| Leader lease via lastContact | Scenario 1: lease is the mechanism that should detect stale leaders | `leaseContact` variable + `CheckLeaderLease` action |
| Disk IO blocking | Scenario 1: heartbeat continues when disk blocked (#503) | `diskBlocked` variable as guard on `ReplicateEntries` and `ClientRequest` |
| Committed vs latest config | Scenario 2: systematic code inconsistency, unfixed #472 | Two config variables, different actions use different ones |
| Non-atomic persistVote | Scenario 3: concrete crash window | Split vote persist into two steps + `Crash` recovering from persisted state |
| Crash and recovery | Scenario 3: validates persistence correctness | `Crash` action resets volatile state, recovers from persisted |

### 3.2 Do Not Model

| What | Why |
|------|-----|
| PreVote | Not related to any high-priority scenario. Adds state space without targeting known issues. Can be added later. |
| Metrics/logging | Scenario 4: code-level issue, not protocol logic |
| Snapshot | Important but not in the top scenarios for this analysis round. Would significantly expand spec scope. |
| Pipeline replication | Optimization path. #612 is a real bug but requires modeling Go channel semantics, not protocol logic. |
| Leadership Transfer | timeoutNow guard (Scenario 5) is a robustness issue, not a protocol safety issue under normal operation |

## 4. Proposed Extensions

| Extension | Variables | Purpose | Scenario |
|-----------|-----------|---------|------------|
| Heartbeat path | (split in actions, no new vars) | Distinguish heartbeat from replicate to model term-check omission | Scenario 1 |
| Leader lease | `leaseContact` | Track follower contacts for lease quorum check | Scenario 1 |
| Disk blocking | `diskBlocked` | Model heartbeat continuing when disk IO blocks | Scenario 1 |
| Dual configuration | `committedConfig`, `latestConfig` | Capture committed/latest config inconsistency | Scenario 2 |
| Non-atomic persist | `persistedTerm`, `persistedVotedFor`, `pendingVote` | Model crash between two disk writes | Scenario 3 |

## 5. Proposed Invariants

| Invariant | Type | Description | Targets |
|-----------|------|-------------|---------|
| ElectionSafety | Safety | At most one leader per term | Standard |
| LogMatching | Safety | Matching term at same index implies identical prefix | Standard |
| LeaderCompleteness | Safety | Committed entries appear in future leaders' logs | Standard |
| NoPhantomContact | Safety | Leader's lease contacts only count followers with term <= leader's term | Scenario 1, Issue #666 |
| LeaseImpliesLoyalty | Safety | If leader's lease check passes, a real quorum has term <= leader's term | Scenario 1 |
| ConfigSafety | Safety | At most one uncommitted config change at a time | Scenario 2 |

## 6. Findings Pending Verification

### 6.1 Model-Checkable

| ID | Description | Expected violation | Scenario |
|----|-------------|-------------------|--------|
| P2-A | Heartbeat phantom contact allows stale leader | NoPhantomContact, LeaseImpliesLoyalty | 1 |
| P2-C | checkLeaderLease uses latestConfig — miscalculated quorum during config change | LeaseImpliesLoyalty | 1, 2 |
| P3-A | quorumSize uses latest — incorrect quorum during config change | ElectionSafety | 2 |
| P3-B | electSelf sends to latest — votes from uncommitted members | ElectionSafety | 2 |
| P5-B | persistVote crash window — term persisted but votedFor not | ElectionSafety | 3 |

### 6.2 Test-Verifiable

| ID | Description | Suggested test approach |
|----|-------------|----------------------|
| P1-C | nextIndex non-atomic read-write (replication.go:256) | Go race detector test with concurrent heartbeat + replicate |
| P5-E | lastLog cache stale after truncation + StoreLogs failure | Unit test: mock StoreLogs to fail after DeleteRange |
| P5-F | EncodeConfiguration panic on corrupted input | Fuzz test with malformed log entries |

### 6.3 Code-Review-Only

| ID | Description | Suggested action |
|----|-------------|-----------------|
| P4-E | requestPreVote address decoding differs from requestVote | Compare line by line, submit PR if confirmed |
| P4-F | requestPreVote missing `len(req.ID) > 0` guard | No practical impact (PreVote only in new protocol) |
| P2-B | timeoutNow no state guard | Discuss with maintainers whether guard should be added |

## 7. Reference Pointers

- **Full analysis report**: See the cometbft or dpdk-ring modeling brief examples in this directory for additional reference.
- **Bug reports**: See the cometbft or dpdk-ring modeling brief examples in this directory for additional reference.
- **Key source files**:
  - `artifact/raft/raft.go` (core state machine, 2200 lines)
  - `artifact/raft/replication.go` (replication + heartbeat, 660 lines)
  - `artifact/raft/configuration.go` (config changes, 370 lines)
- **GitHub issues**: #503, #522, #614 (Scenario 1); #472 (Scenario 2); #85, #86 (Scenario 3)
- **Reference spec**: Raft paper (Ongaro & Ousterhout, 2014)
- **Reference TLA+ spec**: `data/repositories/workloads/raft/tla/etcdraft.tla` (for syntax patterns only)
__SPECULAR_FILE_END__
cat > 'skills/code_analysis/guide.md' <<'__SPECULAR_FILE_END__'
# Code Analysis for Formal Verification

Investigate a system implementation to find bugs. Some bugs can be confirmed directly (copy-paste errors, data races). The most critical bugs — protocol safety violations — need TLA+ model checking to verify. The **Modeling Brief** captures findings and plans how to verify them: every suspected defect goes into its defect ledger, and the mechanisms worth model checking become Scenarios.

When a candidate defect appears, follow [Persistent Findings](../bug-confirmation/references/persistent-findings.md) for a lightweight history match before deeper analysis or reproduction.

## Input / Output

**Input**: Repository path + reference algorithm/paper (optional) + GitHub URL (optional)

**Output**: `modeling-brief.md` (handoff to Spec Generation) + `analysis-report.md` (optional audit trail)

**The user drives each phase.** You provide methodology and execute on their direction.

---

## Step 0: Classify System Category

Before archaeology or deep analysis, classify the target as one of:

- **Category A (Distributed / Message-Passing)** — network RPC, disk I/O, cluster membership, protocol state machines
- **Category B (Concurrent / Lock-Free / Runtime)** — CAS loops, atomics, thread handoff, memory reclamation, ownership transfer, async cancellation

Record the category and a brief justification in `modeling-brief.md`.

After classifying:

- read `references/deep-analysis.md` for the shared methodology
- read `references/distributed-analysis.md` for **Category A**
- if Category A uses BFT consensus (Byzantine threat model — PBFT, HotStuff, Tendermint, DiemBFT, IBFT/QBFT, etc.), **also** read `references/bft-analysis.md`
- read `references/concurrent-analysis.md` for **Category B**

---

## Where Invariants, Faults, and Assumptions Come From

Three things decide what the model checks: what the system must guarantee (invariants), which failures it is expected to survive (the faults worth injecting), and what it takes for granted about its callers and environment (assumptions). A project states them in many places: the code and its assertions, comments and docstrings, tests (including the ones added with a bug fix), documentation and design notes, commit messages, issues, pull-request discussions, and the reference algorithm. Use whichever of these the project has; no particular source is required. They go into the brief's § 5 Proposed Invariants, § 3.3 Fault Model, and § 3.4 Assumptions.

Each is a statement of intent, not proof that the code keeps it, so check it against the code. A guarantee the code can break is a candidate defect, and so is an assumption about another part of the system that the other part does not uphold.

---

## Phase 1: Reconnaissance

**Goal**: Build a structural map — core modules, scale, concurrency model, and atomicity boundaries.

---

## Phase 2: Bug Archaeology

**Goal**: Map historical bugs to identify error-prone areas and recurring patterns. This phase requires **thorough** coverage — the quality of the entire analysis depends on the evidence gathered here.

### Steps

1. **Git history mining** by keyword (fix, bug, race, panic, deadlock, correctness, crash, corrupt, leak, inconsistent, wrong). Analyze **all** significant bug-fix commits, not just a sample.
2. **Issue/PR verification** — read full discussions, not just titles. Use `gh issue list` with multiple keyword searches and label filters to maximize coverage.
3. **Scenario grouping** — group by shared **mechanism**, not by file.
4. **Reference comparison** (if applicable) — find deviations from paper/other implementations.

### Depth Requirements

- **Git commits**: Analyze all bug-fix commits touching core files. Report the total count.
- **GitHub issues**: Read the full discussion thread (including all comments) for every issue you plan to reference. Read as many as the requested scope requires; there is no fixed count. Report: total issues collected, total deeply read, total confirmed, total excluded as false positive.
- **Open PRs**: Review all open PRs with bug-fix intent — they often contain fixes waiting for review and reveal known-but-unfixed problems.
- **Parallelization**: Use **multiple Task subagents in parallel** for issue verification. Do NOT read issues sequentially — this wastes time.

**Read `references/bug-archaeology.md`** for detailed methodology.

---

## Phase 3: Deep Analysis

**Goal**: Find new issues through systematic code reading, guided by Phase 2 — code path inconsistencies, non-atomic operations, missing guards, reference deviations.

### Parallelization Strategy

Deep Analysis is the most time-consuming phase. **Use parallel Task subagents aggressively**:

- Divide work by coherent components, mechanisms, or source files, including the callers and consumers needed to understand them
- Each subagent reads its assigned core files completely and applies the relevant analysis patterns
- After all subagents return, cross-reference findings in the main context

Choose the number of parallel subagents by the size of the scope; there is no fixed number.

### Verification

Every finding MUST be verified: re-read exact code lines, check for compensating mechanisms, trace execution path, check if it's an acknowledged design decision.

**Read `references/deep-analysis.md`** for the full methodology.

---

## Phase 4: Modeling Brief

**Goal**: Produce an actionable handoff for the requested modeling scope and for Bug Confirmation — describe the baseline behavior and component interactions, organize findings into Scenarios, state the fault model, propose spec extensions, explain exclusions, and record every suspected defect, with its verification method, in the defect ledger. Priorities set the order, not a cap on the number of Scenarios.

When target-specific guidance is provided, treat its priorities and scope as required investigative intent. Make their handling visible in the Modeling Brief through the relevant Scenarios, findings, exclusions, or unresolved questions, without imposing a separate format. Guidance determines what must be investigated, not what the evidence must conclude, and it remains a coverage floor rather than a ceiling on code-driven exploration. Respect explicit boundaries, while reading adjacent code when needed to establish in-scope behavior.

**Read `references/modeling-brief-format.md`** for the format specification.
**See `examples/hashicorp-raft-modeling-brief.md`** for a complete example.

Examples record the scope and choices of earlier investigations; their length, Scenario counts, and exclusions do not constrain a new target. They predate the defect ledger: use the format's § 6.2 Defect Ledger instead of their § 6.2 / § 6.3 tables. They also predate § 3.3 Fault Model and § 3.4 Assumptions; follow the format for those.

---

## Critical Rules

1. **VERIFY before reporting.** Re-read the code. Check for compensating mechanisms. No unverified suspicions.
2. **Read issue discussions, not just titles.** For every issue you reference, read the full comment thread via `gh issue view --comments`. Confirm it hasn't been debunked.
3. **Do NOT hallucinate code logic.** If unsure, READ IT. Cite `file:line` for every claim.
4. **Exclude false positives explicitly.** Explain WHY each exclusion was made.
5. **Use parallel subagents aggressively.** Launch multiple Task subagents for concurrent issue verification, concurrent file analysis, and concurrent commit review. This is essential for both depth AND coverage.
6. **Evidence-based claims only.** Show code, tests, comments, documentation, git commits, issue discussions, or code path inconsistencies.
7. **Group findings by mechanism.** Use as many Scenarios as the evidence and scope require. Document baseline behavior and cross-component contracts even when no candidate defect has been identified.
8. **Thoroughness is non-negotiable.** Do not skip issues, truncate commit analysis, or sample instead of scanning. The analysis report should document coverage statistics (total commits analyzed, issues deeply read, false positives excluded).
9. **Record every suspected defect in the defect ledger.** Include low-level defects that will not be modeled (missing null or bounds checks, leaks, integer handling, error paths, API misuse) with verification `CR`. Not modeling a defect is not a reason to omit it, and a defect you could not rule out after checking compensating mechanisms is still recorded — Bug Confirmation decides.
10. **Classify Category A vs B explicitly.** Carry that decision into the Modeling Brief. Later phases should not have to rediscover it.

---

## Reference Files

- **`references/bug-archaeology.md`** — Git mining and issue verification methodology
- **`references/deep-analysis.md`** — Shared deep-analysis methodology
- **`references/distributed-analysis.md`** — Category A (distributed / message-passing) analysis patterns
- **`references/bft-analysis.md`** — BFT overlay (Byzantine adversary categories), read in addition to distributed-analysis.md when Category A is BFT
- **`references/concurrent-analysis.md`** — Category B (concurrent / lock-free / runtime) analysis patterns
- **`references/modeling-brief-format.md`** — Standard format for the handoff document
- **`examples/hashicorp-raft-modeling-brief.md`** — Complete real-world example

## Related Skills

- **spec-generation** — Next phase: produces TLA+ specs from the Modeling Brief
- **tla-trace-workflow** — Validates the trace spec against real traces

## Additional References

For additional examples beyond the built-in ones, see the [Specular case-studies repository](https://github.com/specular-org/specula-case-studies) which contains 60+ completed case studies across distributed systems, consensus protocols, and concurrent data structures.
__SPECULAR_FILE_END__
cat > 'skills/code_analysis/references/bft-analysis.md' <<'__SPECULAR_FILE_END__'
# BFT / Byzantine Fault Tolerant Analysis

Use this reference **in addition to** `distributed-analysis.md` when the target is a BFT consensus protocol. This file covers what is additional under a Byzantine threat model — vocabulary and reminders, not a prescriptive checklist.

Classify the target as **BFT** if its safety / liveness arguments depend on tolerating ≤ *f* deviating nodes whose behavior is unconstrained beyond cryptographic primitives. Examples: PBFT, HotStuff, Tendermint / CometBFT, DiemBFT / AptosBFT, IBFT / QBFT, HoneyBadgerBFT, Algorand BA*, Narwhal+Bullshark, Tower BFT.

If the target is purely crash-fault-tolerant (Raft, Multi-Paxos, primary-backup), use `distributed-analysis.md` alone — this file does not apply.

> **On examples and case-study names below**: any references to autobahn / aptosbft / cometbft are historical instances illustrating what the vocabulary points at. They are not models to imitate. Each new target deserves a case-specific analysis grounded in its own code, threat model, and the open questions the brief is trying to answer. Do not copy wrapper names, counter shapes, or templates.

---

## 1. Two-Layer Adversary Model

The BFT literature is canonical about the **environment** the adversary operates in, but ad-hoc about the **specific behaviors** it exhibits. Spec generation usually benefits from separating those two concerns.

### 1.1 Layer 1: Environment Dimensions

Four orthogonal dimensions. Record each in the modeling brief's § 1 System Overview before writing any action — the right answer is target-specific, not template-driven.

- **Corruption type**: static / adaptive / mobile. Permissioned BFT typically uses static; Algorand uses adaptive; PoS systems with key retirement need mobile / long-range modeling.
- **Network model**: synchronous / partial-synchronous (post-GST) / asynchronous. Partial-synchronous (DLS 1988) is the default for most production BFT; HoneyBadgerBFT is asynchronous.
- **Computational power**: unauthenticated vs authenticated + crypto-bounded. Almost all production BFT is authenticated with unforgeable honest signatures.
- **Threshold**: `n ≥ 3f+1`, signed-synchronous variants, or stake-weighted thresholds.

If the target deviates from any default, record the deviation explicitly. Different environments materially change which actions are load-bearing.

**Foundational sources**: Lamport-Shostak-Pease 1980 / 1982; FLP 1985; Dwork-Lynch-Stockmeyer 1988; Castro-Liskov 1999.

### 1.2 Layer 2: Action Vocabulary

The labels below are a vocabulary for talking about Byzantine behaviors. They are **not** a checklist; do not assume your target needs all of them, and do not adopt categories that the target's code, threat model, or open questions do not justify.

- **2.1 Equivocation** — signing/sending incompatible messages for the same logical slot.
- **2.2 Invalid content fabrication** — emitting syntactically authentic but semantically invalid proposals / headers / values.
- **2.3 Omission / withholding** — suppressing a proposal / vote / commit / certificate.
- **2.4 Selective dissemination / censorship** — sending to a chosen subset of peers rather than to all.
- **2.5 Replay / stale-context misuse** — reusing an old valid signed message in the wrong round / view / epoch.
- **2.6 State rollback / amnesia** — signing as if persistent safety state (last vote, lock, slashing DB) had been lost or discarded.
- **2.7 Certificate / quorum-proof manipulation** — forging, reusing, or relying on broken QC / TC / commit-cert material. Typically surfaces through receiver-side verification gaps, not crypto breaks.
- **2.8 Evidence / accountability lifecycle** — creating, censoring, duplicating, or racing evidence in the protocol's accountability subsystem (only meaningful if such a subsystem exists).
- **2.9 Adaptive / posterior corruption** — corruption *after* role assignment or via leaked retired-validator keys. Only meaningful for dynamic-committee / PoS-with-retirement systems.

If your target's most realistic Byzantine behavior isn't named above (protocol-specific cryptoeconomic griefing, validator key compromise after retirement, MEV-driven equivocation incentives, vote-lockout-specific deviations in Tower BFT, etc.), describe it directly. The vocabulary is not a closed list.

---

## 2. What Makes a Byzantine Action Worth Modeling

Useful questions to ask of any candidate Byzantine action, regardless of which label it falls under:

- Does the target's code actually expose a check whose failure would admit this behavior? If not, modeling the action explores nothing the protocol layer can see.
- Is the receiver-side validation predicate the bug surface, or the sender-side decision? Most BFT bugs in real implementations live in receiver-side verification (cert validation, freshness checks, value-binding), not in inventing more sender-side mischief.
- Does the action compose with a real-world environmental fault the brief already models (timeout, partition, crash, config change)? Byzantine bugs frequently cross categories — pure Byzantine actions in isolation often reproduce textbook results rather than uncovering new ones.
- Does this represent current behavior under the declared threat model? Distinguish checks of current defenses, unresolved mechanism questions, and historical regression experiments. See `modeling-brief-format.md` § 6.1 and `bug-archaeology.md` § 1.4.

---

## 3. Where Bugs Tend to Hide in BFT Implementations

These are prompts for code analysis, not modeling templates. If review reveals a protocol-specific failure mode that does not match any pattern below, keep it.

- **Validator state machine inconsistency across roles** — the same safety rule (no double-vote, lock-then-vote, vote-then-persist) implemented differently for leader / replica / observer.
- **Certificate / signature *verification* gaps** (not key forgery) — receiver-side predicates that always return true, hash functions that hash nothing, digest computations that ignore content, threshold checks that ignore signer identity.
- **View-change / round-change correctness** — historically the most bug-prone subprotocol in BFT systems.
- **Accountability / evidence lifecycle** — evidence creation (does the system create evidence for every detectable Byzantine action?), propagation (can it be censored / replayed?), and application (is slashing idempotent?).
- **Light-client vs full-node safety divergence** — light clients verify with reduced state; bugs hide where the light-client verifier diverges from the full-node verifier.

---

## 4. Spec Encoding — Reminders, Not a Template

When the brief justifies adversary actions, the encoding is target-specific. A few mechanics that tend to come up across BFT specs:

- **`Faulty` as a set of Byzantine identities**. Static threat models keep it a CONSTANT with `3 * Cardinality(Faulty) < Cardinality(Server)`. Adaptive threat models promote it to a VARIABLE — and every other action must then explicitly `UNCHANGED Faulty`, or TLC will silently corrupt new validators outside the promotion action.
- **Authentication axiom**: Byzantine identities sign as themselves; honest signatures are unforgeable. Do **not** model cryptographic primitive breaks unless the case study is specifically about key compromise.
- **Receiver-side validation is the bug surface**. Whatever Byzantine action you write, route it through whatever verification predicate the protocol actually runs (`ValidValue`, `ValidateQC`, `VerifyTC`, `ValidEvidence`, etc.). The wrapper exists so TLC can ask "is this predicate strong enough?"; if you bypass the predicate, the run answers nothing about the implementation.
- **Counters are TLC search budgets, not adversary semantics**. If you bound Byzantine actions, the bounds belong in `MC.tla`, not in `base.tla` — a real adversary is not "limited to 3 equivocations". Each fault-injection action takes its own counter, checked AND incremented on the same transition.
- **Some categories require base-spec changes** rather than just a wrapper. Selective dissemination needs a directed message bag (`m.to ⊆ Server`); evidence lifecycle needs a per-node evidence pool; amnesia needs per-validator history (`PriorLocks`, `LastVote`, etc.) the rest of the spec wouldn't otherwise track. Include those dependencies when the behavior is in scope.

Give each modeled behavior a source-grounded purpose in the requested scope, threat model, or an unresolved question. Historical fixes can justify retaining current defenses and their interactions; a suspected new defect is not required.

### Caveat: no answer-key adversaries

Preserve current guards and fixes in the reference model. An adversary that merely removes an existing fix explores a modified implementation; it cannot establish a new defect in the current code. Keep any such historical regression experiment explicitly separate. See `modeling-brief-format.md` § 6.1 and `bug-archaeology.md` § 1.4.

---

## 5. Composition with `distributed-analysis.md`

BFT adversary actions usually layer on top of the distributed fault vocabulary, not replace it. Byzantine bugs frequently *cross categories* — pure Byzantine actions in isolation often reproduce textbook results, while the practically interesting bugs come from Byzantine behavior composed with timing / partition / crash / config-change.

Include compositions supported by the requested scope and threat model, including interactions without a known bug hypothesis, and note in the brief which components are combined.

---

## 6. What to Avoid

- **Do not** treat the 9-label vocabulary as a checklist that every BFT target must cover. Each target deserves a case-specific analysis.
- **Do not** copy wrapper names, counter shapes, or schematic templates from other case studies — their design decisions reflect those targets' specific code and threat models.
- **Do not** add protocol-specific Byzantine behaviors as new top-level categories. Twins, surround-votes, lunatic / amnesia attacks, etc., are instances of the existing vocabulary; name them in the brief if the protocol names them, but don't expand the vocabulary list.
- **Do not** model cryptographic primitive breaks by default. If the case study is specifically about key compromise, document the exception in the brief.
- **Do not** stub a required base-spec dependency with a `TRUE` / `SUBSET Server` placeholder — that silently weakens or strengthens the attack and produces unreliable counterexamples. Implement the dependency faithfully instead.

---

## 7. When to Skip This File

- Target is purely crash-fault-tolerant (Raft, Multi-Paxos, primary-backup): use `distributed-analysis.md` alone.
- Target's safety argument explicitly excludes Byzantine threats: use `distributed-analysis.md` alone.
- Target uses BFT consensus for a sub-protocol but the case study is scoped to the non-BFT layer: focus on the relevant layer's threat model.

If unsure, use both files; document in the modeling brief why the BFT layer is in or out of scope.
__SPECULAR_FILE_END__
cat > 'skills/code_analysis/references/bug-archaeology.md' <<'__SPECULAR_FILE_END__'
# Bug Archaeology Methodology

Detailed guide for Phase 2 of Code Analysis: mining historical bugs and grouping them into Scenarios.

---

## 1. Git History Mining

### 1.1 Bug-Fix Commit Search

Search for bug-fix commits in core files using `git log --oneline --all --grep="<keyword>" -- <core_files>` with keywords like: fix, bug, race, deadlock, panic, safety, correctness. Examine interesting commits with `git show`.

### 1.2 Bug Hotspot Analysis

Count which files appear most frequently in bug-fix PRs/commits to identify the most error-prone areas.

### 1.3 Classify Each Bug Fix

For each bug fix commit, record:

| Field | Description |
|-------|-------------|
| Commit/PR | Reference for tracing back |
| Summary | One-line description |
| Root cause | What was wrong (logic error, race, missing check, etc.) |
| Component | Which subsystem (election, replication, config, persistence, etc.) |
| Severity | Critical (safety violation) / High (data loss, cluster down) / Medium / Low |

---

### 1.4 Already-Fixed Bugs Are Reference, Not Targets

Historical fixes explain current guards, failure paths, and correctness contracts. They can support baseline modeling, regression validation, and investigation of related sites or interactions.

**Reproducing a historical defect is not a new discovery.** Label any historical or regression experiment separately from findings about the current implementation, and preserve the current fix in the reference model.

Record historical defects as reference context or explicitly labeled regression targets. A new Model-Checkable Finding must identify an unresolved question about current behavior rather than merely recreate a pre-fix state.

**Separate historical evidence from new findings.** Historical fixes can explain current guards, state transitions, and properties in the baseline model and its extensions. Preserve that behavior when it is part of the requested scope. Do not list re-creating an already-fixed defect as a new § 6.1 Model-Checkable Finding or remove its fix from the model to obtain a violation. A current interaction or generalization needs its own source-grounded question and a clear distinction from the historical result.

**Use evidence for finding triage.** Do not discard unresolved candidates based on predicted confirmation outcomes or assumed verification cost; route each to the appropriate verification method.

---

## 2. GitHub Issue/PR Verification

### 2.1 Issue Collection

Use `gh issue list -R <owner/repo>` to search by bug label and by relevant keywords (e.g., race condition, data loss, election, correctness, etc.).

### 2.2 Issue Verification (CRITICAL)

**Do NOT trust issue titles.** For every potentially interesting issue, read the full discussion:

```bash
gh issue view -R <owner/repo> <number> --comments
```

Classify each issue:

| Classification | Criteria |
|---------------|----------|
| **Confirmed bug** | Has reproduction, multiple confirmations, or maintainer acknowledgment |
| **Design defect** | Architectural limitation acknowledged by maintainers |
| **Disputed/False** | Discussed and determined to be invalid |
| **User error** | Reported as bug but actually misconfiguration |
| **Uncertain** | Insufficient evidence to determine |

For confirmed bugs, also determine:
- Is it fixed? What commit/PR fixed it?
- If unfixed, how long has it been open?
- What is the root cause?
- Which code component is affected?

### 2.3 Open PR Review

Check open PRs — they often contain bug fixes waiting for review or discussions revealing known limitations.

### 2.4 Parallelization

Use multiple Task subagents to verify issues in parallel.

---

## 3. Scenario Grouping

This is the most analytically important step. Transform a flat list of bugs into grouped scenarios.

### 3.1 Grouping Strategy

Start with the raw list of confirmed bugs (from git history + issues). For each bug, ask:

1. **What mechanism failed?** (not "what file was changed")
2. **Is there another bug with the same mechanism?**
3. **Could this mechanism fail in a different place?**

### 3.2 Common Scenario Patterns

| Pattern | Description | Example |
|---------|-------------|---------|
| **Path inconsistency** | N code paths should behave identically but M < N do | 3 AppendEntries reply paths, only 2 check resp.Term |
| **State interaction** | Two features interact in unexpected ways | Config change + election, snapshot + replication |
| **Architectural side effect** | A design decision has unintended consequences | Independent heartbeat goroutine bypasses term checking |
| **Non-atomic operation** | Multi-step operation with crash window | Write term, then write votedFor (crash between = inconsistent) |
| **Missing invariant** | A property that should hold but isn't checked | Leader doesn't verify its own health before serving |
| **Copy-paste divergence** | Code copied and modified, with some paths missing updates | PreVote copied from RequestVote, metrics label not updated |

### 3.3 Scenario Template

For each Scenario:

```markdown
### Scenario N: <Descriptive Name>

**Mechanism**: One sentence describing the shared root cause.

**Evidence**:
- Historical: <list of commits/issues with one-line summaries>
- Code analysis: <file:line references, if any new findings>

**Affected code paths**: <specific functions/handlers>

**Assessment**:
- How many bugs in this scenario? (historical + new potential)
- How severe? (production impact?)
- How suitable for TLA+ modeling?

**Priority**: High / Medium / Low
```

### 3.4 Priority Ranking

Rank scenarios by combined score:

| Factor | Weight | Meaning |
|--------|--------|---------|
| Historical bug count | High | More past bugs = more likely to have undiscovered ones |
| Severity of past bugs | High | Production-impact bugs indicate dangerous areas |
| Number of new potential findings | Medium | More suspects = richer modeling target |
| TLA+ suitability | High | Protocol logic > implementation details |
| Unfixed known bugs | High | Confirms the area is still problematic |

---

## 4. Cross-Implementation Comparison (Optional)

When multiple implementations of the same algorithm exist:

### 4.1 What to Compare

- **Architectural decisions**: How each implementation handles the same concern differently
- **Bug history overlap**: Bugs fixed in one implementation that may exist in another
- **Feature scope**: What features one has that others don't (PreVote, Pipeline, LeaderLease, etc.)

### 4.2 How to Compare

Focus on the Scenarios identified above. For each Scenario:
- Does the other implementation have the same mechanism?
- Did they solve the same problem differently?
- Did they have similar bugs?

### 4.3 Value of Comparison

Cross-implementation comparison is valuable because:
- A bug fixed in implementation A might exist in implementation B
- Different design choices for the same problem reveal edge cases
- A reference implementation provides a "known good" baseline for the spec
__SPECULAR_FILE_END__
cat > 'skills/code_analysis/references/concurrent-analysis.md' <<'__SPECULAR_FILE_END__'
# Concurrent / Lock-Free Analysis

Use this reference after classifying the target as **Category B (Concurrent / Lock-Free / Runtime)**.

This file covers the analysis patterns that matter most for lock-free data structures, runtimes, schedulers, async cancellation code, and reclamation-heavy implementations.

---

## 1. Reconnaissance Priorities

Locate the files that implement:

| Component | What to look for |
|-----------|-----------------|
| Linearization points | CAS / fetch_add / swap / compare_exchange sites |
| Reclamation | epoch, hazard, debt, retire, reclaim, free, deferred drop |
| Resize / migration | grow, copy, transfer, promote, help, rehash |
| Fallback / slow path | help paths, parking, blocking mode, async completion |
| Ownership transfer | fulfill, cancel, drop, wake, unpark, handoff |
| Bookkeeping state | counters, flags, per-thread slots, rem/refcount fields |

These are often more important than the public API surface. A tiny lock-free helper file can be more bug-dense than a large outer module.

### Concurrency Questions

Map what can interleave:

| Question | Why it matters |
|----------|---------------|
| Which atomics participate in one logical operation? | Cross-variable ordering gaps often hide here |
| What snapshots are cached and later re-checked? | Missing re-check bugs are common |
| When is data retired vs actually reclaimed? | Lifetime bugs live in this gap |
| What ownership transfers across threads / callbacks? | Completion-order bugs often live here |
| What fast path differs from the fallback / help path? | Divergence is a major bug source |
| Which state is thread-local view vs current shared truth? | Good TLA+ models need both |

---

## 2. High-Value Analysis Patterns

### 2.1 Split Operation Windows

Look for API-level operations that appear atomic but are internally split into stages:

- read snapshot -> validate / confirm
- reserve -> write -> publish
- load pointer -> confirm -> access
- retire -> unlink -> reclaim
- enqueue wakeup -> decrement counter -> complete

Each stage boundary is a candidate scenario.

### 2.2 Missing Re-Check After Stale Snapshot

Pattern:

1. Thread reads shared state into a local snapshot
2. Another thread changes the structure
3. Original thread continues without re-checking the snapshot against current state

Common sites:

- resize helpers
- fallback readers
- batch operations
- iterators
- async futures after `await`

### 2.3 Memory-Ordering Bridges Across Variables

Look for guarantees that depend on visibility across **different** atomics or between atomics and plain memory.

Examples:

- seeing tail update implies data write is visible
- publishing hazard / debt before pointer swap
- epoch bump must be ordered before pointer read
- wakeup must be visible after status transition

If the safety argument depends on comments, folklore, or architecture assumptions rather than a local proof, treat it as high priority.

### 2.4 Reclamation / Grace-Period Windows

Map the lifecycle exactly:

1. object becomes unreachable
2. object is retired / queued
3. readers still holding references drain
4. reclamation actually frees memory

Then ask:

- what protects step 2 -> 4?
- can a thread still access a retired object?
- can the object be re-used at the same address / slot / generation?

### 2.5 Ownership Transfer and Completion Ordering

Look for one thread handing work or ownership to another:

- detachable task completion
- async future drop / cancel paths
- parker / unpark handoff
- helper thread finishing another thread’s work

Many real bugs come from signaling ownership transfer before all accesses to the old-owner state have finished.

### 2.6 Fast Path vs Slow Path Divergence

Compare:

- single-item vs batch path
- optimistic path vs fallback path
- blocking vs non-blocking mode
- initiator path vs helper path
- normal completion vs cancel / timeout / abort path

If the slow path skips a check present in the fast path, that is often model-checkable.

### 2.7 Bookkeeping Boundary Violations

Check whether semantic API guarantees are enforced by counters / flags:

- bounded capacity
- exactly-once dequeue / consume
- no duplicate publication
- no orphaned waiter / parked thread
- no stale rem / refcount / epoch bookkeeping

These often produce strong invariants even when the implementation is otherwise low-level.

---

## 3. What Strong Concurrent Scenarios Look Like

Strong scenarios usually group around mechanisms like:

- stale snapshot + missing re-check
- memory ordering across variables
- retire / reclaim lifetime mismatch
- wrong wakeup / wrong owner handoff
- fast-path / fallback divergence
- partial completion / cancellation ordering

Weak scenarios are usually:

- “this file uses atomics a lot”
- Rust / C++ type-system-only issues with no protocol-level state machine
- pure allocator / UB details with no tractable finite-state abstraction

---

## 4. Modeling Implications

When a concurrent-system finding is promising for TLA+, it usually implies one of:

- per-thread program counters
- shared state plus thread-local cached views
- split actions at confirm / publish / reclaim boundaries
- explicit retire / reclaim state
- bounded fault injection for stale snapshots, skipped re-checks, premature reclaim, wrong wakeup

If the issue depends entirely on language-level aliasing rules, provenance, or undefined behavior below the abstraction level you can model, it is usually better classified as test-verifiable or code-review-only.

---

## 5. Fault Model — Vocabulary, Not Checklist

The labels below are a vocabulary for talking about concurrent failure modes. They are **not** a checklist; do not assume your target needs all of them, or even any of them beyond what the target itself suggests. Each target deserves a case-specific analysis grounded in its own evidence: its code, and what its tests, comments, documentation, and issue history say about the failures it expects and the usage it rules out (see `../guide.md` § Where Invariants, Faults, and Assumptions Come From). Record the result in the brief's § 3.3 Fault Model. When none of the labels fit, name the failure mode yourself and proceed.

### 5.1 Thread Interleaving / Action Granularity

The substrate of almost every concurrent bug — two correct-looking operations run in an order the author did not consider. TLA+ already gives you interleaving for free; the only question is action granularity. Split actions where the implementation can be preempted (between atomic ops, across lock release, at any observable boundary). Avoid collapsing multi-step protocols (`load → check → CAS`) into a single action just to control state space — that hides the bug rather than finding it.

This is base-spec design, not an MC wrapper. If you find yourself adding `MCPreempt`, ask first whether the underlying actions are at the right granularity.

### 5.2-5.8 — Other Common Failure Modes

These are situational. Use them when the target's actual code exposes the mechanism and it is relevant to the requested scope or an open question. Each entry is a label; derive its behavior from the target implementation.

- **5.2 Cancellation / future drop / close** — cancellation reaches the same cleanup path as normal completion (async runtimes, futures, channels, detachable tasks).
- **5.3 Allocator failure / OOM** — allocation sites return failure; the error path doesn't leak partially-published state, hold locks, or inflate counters.
- **5.4 CAS spurious failure** — `compare_exchange_weak`-style retry loops survive failures that aren't caused by an actual value change.
- **5.5 Memory ordering / visibility bridges** — cross-variable visibility assumptions that the implementation's actual `Ordering::*` labels may or may not justify.
- **5.6 ABA / pointer reuse** — slot or generation reuse while another thread holds a stale snapshot.
- **5.7 Caller misuse / adversarial client** — legal-but-stressful call sequences (double-init, concurrent iter+modify, drop-while-borrowed, lock-ordering across calls).
- **5.8 Spurious / lost wakeup** — `wait` returns without `notify`, or `notify` reaches no waiter, or wakeup goes to the wrong waiter.

If your target's most realistic failure mode isn't named above (JIT barrier reorder, kernel preemption in a critical section, NIC packet reorder, signal during RMW, etc.), describe it directly. The vocabulary is not a closed list.

### Caveat for 5.5 (memory ordering): no answer-key adversaries

Preserve current fences, guards, and fixes in the reference model. Removing a fix or weakening an ordering label models a different implementation; it cannot establish a new defect in the current code. Keep historical regression or mutation experiments explicitly separate, while retaining current defenses and their interactions in scope. See `modeling-brief-format.md` § 6.1 and `bug-archaeology.md` § 1.4.

### Composition

Some failure modes compose: cancellation + allocator failure exercises whether the cancel path leaks under OOM; ABA + memory ordering exercises detection under weakened visibility. Include interactions supported by the requested scope and implementation even without a specific bug hypothesis.
__SPECULAR_FILE_END__
cat > 'skills/code_analysis/references/deep-analysis.md' <<'__SPECULAR_FILE_END__'
# Common Deep Analysis Methodology

This file contains the **shared** workflow for deep analysis.

After classifying the target, read the matching category-specific reference:

- `distributed-analysis.md` for **Category A (Distributed / Message-Passing)**
- `concurrent-analysis.md` for **Category B (Concurrent / Lock-Free / Runtime)**

Use this file for the common verification discipline and analysis process that applies to both categories.

---

## 1. Common Cross-Cutting Patterns

### 1.1 Map Atomicity Boundaries

For each major operation, determine:

- what reads and writes happen as a single atomic unit?
- what can be interleaved by concurrent operations or crash?
- what ordering dependencies exist between steps?

This directly informs how to split (or not split) TLA+ actions. In distributed systems, the boundary is typically a persistence call or message send. In concurrent systems, it is typically a CAS, store-release, or fence.

### 1.2 Code Path Inconsistency

**What**: Multiple code paths that handle the same concept but differ in important ways.

**How to find**:
1. Identify all places that handle the same logical operation
2. For each, list what checks and state updates are performed
3. Find paths that are missing checks or updates present in others

This pattern matters in both categories:

- distributed: one RPC path checks term, another skips it
- concurrent: one fast path re-checks a cached snapshot, another slow path skips it

### 1.3 Developer Signals

**What**: Explicit acknowledgments of known issues in the code.

```bash
grep -rn "TODO\|FIXME\|HACK\|XXX\|BUG\|WARN" <core_files>
```

These are high-value signals:

- a TODO about a known issue confirms the area is problematic
- a FIXME suggests the developer intended to fix something but didn't
- a HACK suggests a workaround that may have side effects

### 1.4 Error Handling Gaps

**What**: Code paths where errors are logged but not handled, or where partial operations leave state inconsistent.

**How to find**:
1. Search for error handling: `if err != nil`
2. Check what happens after the error: is state rolled back? Is the operation retried? Or just logged?
3. Look for partial operations: Step 1 succeeds, Step 2 fails — is Step 1 rolled back?

---

## 2. Verification Checklist

For **every** finding from Phase 3, verify before including it in the report.

### 2.1 Re-Read

Don't rely on memory. Re-read the exact lines. Context matters — the surrounding code may contain compensating logic.

### 2.2 Compensating Mechanisms

Check if there's another check elsewhere that handles this case:

- is there a timeout that eventually triggers the right behavior?
- is there a periodic check that catches inconsistencies?
- is there a recovery path that fixes the state?

### 2.3 Full Execution Path

Trace the control flow from entry point to the suspicious code:

- what conditions must be true for this code to execute?
- can those conditions actually occur?
- what happens after this code — does subsequent logic fix the issue?

### 2.4 Design Intent

Check if it's intentional:

- read code comments around the suspicious area
- search for related PRs/issues discussing this behavior
- check if similar code in other implementations does the same thing

### 2.5 Real-World Impact

Assess whether the issue can be triggered in practice:

- does it require a specific sequence of events?
- does it require failures, races, or unusual timing?
- has anyone reported this issue in production?

---

## 3. Analysis Method

### 3.1 File-by-File Reading

For each core file, read it **in full** using the `Read` tool. Do not skim.

Which files count as “core” depends on the category-specific reference file.

### 3.2 Parallelization

Use multiple Task subagents for coherent components, mechanisms, or source files when available. Include the adjacent code needed to establish each assignment's interfaces and effects. For example:

```text
Subagent A: Analyze core file 1
Subagent B: Analyze core file 2
Subagent C: Analyze core file 3
```

Each subagent should:
1. Read the file completely
2. Apply all analysis patterns
3. Return findings with file:line references

### 3.3 Cross-Referencing

After parallel analysis, cross-reference findings:

- do findings from different files relate to the same mechanism?
- do they form a Scenario?
- do they confirm or contradict each other?
__SPECULAR_FILE_END__
cat > 'skills/code_analysis/references/distributed-analysis.md' <<'__SPECULAR_FILE_END__'
# Distributed / Message-Passing Analysis

Use this reference after classifying the target as **Category A (Distributed / Message-Passing)**.

This file covers the analysis patterns that matter most for replicated state machines, consensus protocols, storage services, and other systems where the main risks are protocol logic, crash windows, and message-handling behavior.

If the target uses BFT consensus (Byzantine threat model — PBFT, HotStuff, Tendermint / CometBFT, DiemBFT / AptosBFT, IBFT / QBFT, HoneyBadgerBFT, Algorand, Narwhal+Bullshark), **additionally** consult `bft-analysis.md` for the Byzantine adversary categories that compose on top of the 6 distributed fault categories described here. For purely crash-fault-tolerant systems (Raft, Multi-Paxos, primary-backup), use this file alone — `bft-analysis.md` does not apply.

---

## 1. Reconnaissance Priorities

Locate the files that implement:

| Component | What to look for |
|-----------|-----------------|
| State machine | Main event loop, role/state transitions |
| Message types | RPC / request / response structs |
| RPC handlers | Functions that process incoming messages |
| Log management | Append, truncate, replay, compaction |
| Persistence | Stable store operations (term, vote, log, metadata) |
| Configuration changes | Membership add/remove, joint consensus, reconfig |
| Snapshot | Snapshot create, transfer, install, recover |
| Network / transport | Message send/receive, connection management |

Useful search patterns:

```text
handleVote | appendEntries | installSnapshot | timeoutNow
Request | Response | Msg | RPC
StableStore | LogStore | SnapshotStore | persist | recover
```

### Concurrency Questions

Map what can interleave:

| Question | Why it matters |
|----------|---------------|
| What runs on the main thread / event loop? | Determines what is effectively atomic |
| What runs on separate goroutines / threads? | These can observe stale state or bypass checks |
| What timers / heartbeats / background loops run independently? | Split timing domains create protocol deviations |
| What locks protect shared state? | Reveals synchronization assumptions |
| What persistence writes happen in what order? | Crash windows often live here |

---

## 2. High-Value Analysis Patterns

### 2.1 Code Path Inconsistency

Find multiple code paths that should enforce the same protocol rule but do not.

Typical examples:

- one AppendEntries response path checks term, another skips it
- one read path checks leadership lease, another skips it
- one config-change path updates both old/new configs, another updates only one

These often become excellent scenarios because they map cleanly to split TLA+ actions.

### 2.2 Non-Atomic Persistence

Look for multi-step durable updates:

- write term, then vote
- write metadata, then data
- persist snapshot metadata, then delete old log

Ask: what if the process crashes between the two writes?

### 2.3 Missing Guards / Validation

Enumerate handler preconditions and compare across related handlers.

Common checks:

- term validation
- leadership / follower state validation
- membership validation
- prev-log / match-index validation
- only-if-committed / only-if-durable validation

### 2.4 Reference Deviation

Compare the implementation against:

- the paper / reference algorithm
- previous in-repo specs
- sister implementations

Useful deviation classes:

- extra feature not in the paper
- optimization path that bypasses normal logic
- architectural split across goroutines / services
- alternate representation of config / log / snapshot state
- different timing model (e.g., lease-based leader detection vs heartbeat-based)

### 2.5 Independent Control Loops

Look for logic that was split across independently scheduled components:

- heartbeat loop vs replication loop
- election timeout vs apply loop
- async snapshot sender vs foreground state machine

Many bugs come from one loop observing state later than another.

### 2.6 Recovery / Snapshot / Membership Cross-Product

These interactions are disproportionately bug-dense:

- crash recovery during or after config change
- snapshot install racing with append / truncate
- recovering persisted metadata that lags in-memory membership

### 2.7 Error Handling Gaps

Search `if err != nil` and partial rollback paths.

Questions:

- is state rolled back?
- is a partially-completed operation retried?
- does the code continue with stale assumptions after logging an error?

---

## 3. What Strong Distributed Scenarios Look Like

Strong scenarios usually group around mechanisms like:

- message acceptance guards
- non-atomic persistence
- config / quorum transitions
- recovery vs live-state divergence
- independent heartbeat / replication / timeout control loops
- snapshot lifecycle mismatches

Weak scenarios are usually:

- flat “file X has many suspicious lines”
- broad “network bug” buckets with no shared mechanism
- implementation-only nits better handled by testing or code review

---

## 4. Modeling Implications

When a distributed-system finding is promising for TLA+, it usually implies one of:

- split one handler into multiple action variants
- introduce persistent vs in-memory state
- add explicit crash / recovery actions
- model dual config / dual log / snapshot metadata
- separate independent loops that the paper treats as one

If a finding is mostly about formatting, logging, allocation, or a tiny local coding mistake, it is usually **not** a good model-checking target.

---

## 5. Fault Model — Vocabulary, Not Checklist

The labels below are a vocabulary for talking about distributed failure modes. They are **not** a checklist; do not assume your target needs all of them, and do not copy structural choices from other case studies. Each target deserves a case-specific analysis grounded in its own code, deployment context, and the open questions the brief is trying to answer. Its tests, comments, documentation, and issue history also say which failures it expects to survive and which it rules out (see `../guide.md` § Where Invariants, Faults, and Assumptions Come From). Record the result in the brief's § 3.3 Fault Model.

> Byzantine / equivocation faults (BFT consensus) are not covered here — see `bft-analysis.md`. When the target is BFT, the Byzantine adversary composes with whichever non-Byzantine faults the target's deployment actually exposes.

### 5.1 Crash and Recovery — *the canonical headline*

Server stops; in-memory state is lost; persisted state is retained. On restart, the node rejoins the quorum and may differ from the durable view of others. This is the substrate of distributed bugs in the same way thread interleaving is the substrate of concurrent bugs — a Raft/Paxos-style spec that does not model crash is usually missing its primary adversary. How to split persistent vs in-memory state is target-specific; the right granularity comes from reading the actual persistence code.

### 5.2-5.6 — Other Common Failure Modes

These are situational. Use them when the target's code and deployment expose the mechanism and it is relevant to the requested scope or an open question. Each entry is a label; derive its behavior from the target implementation.

- **5.2 Message loss / partition / reorder** — asynchronous-messaging hazards: drops, isolation, out-of-order delivery across retries or multiple connections.
- **5.3 Timeout / timer firing** — election, lease, heartbeat, or scheduler-delay timers fire non-deterministically. Often the trigger for split-brain when composed with partition.
- **5.4 Non-atomic persistence** — multiple durable writes within one logical operation, with crash possible between any pair. Heavy in replicated-storage systems where fsync boundaries are the main correctness frontier.
- **5.5 Configuration / membership change** — joint consensus, leader-driven reconfig, role / epoch transitions while the protocol is running.
- **5.6 Snapshot / state transfer / catchup** — lagging server receives bulk state and must reconcile with subsequent incremental updates.

If your target's most realistic fault isn't named above — disk silent corruption, clock skew, geo-replication fan-out, leader lease drift, custom WAL truncation, GPS drift, application-level reorder across retries, etc. — describe it directly. The vocabulary is not a closed list.

### Composition

Distributed mechanisms can interact through shared state and lifetimes (crash + non-atomic persist; partition + timeout; config change during transition). Include compositions supported by the requested scope and implementation, even when no specific bug is suspected, after each individual mechanism is faithful in isolation.

### Caveat: no answer-key adversaries

Preserve current guards and fixes in the reference model. A wrapper that removes an existing fix explores a modified implementation; it cannot establish a new defect in the current code. Keep historical regression experiments explicitly separate, while retaining current defenses and their interactions in scope. See `modeling-brief-format.md` § 6.1 and `bug-archaeology.md` § 1.4.
__SPECULAR_FILE_END__
cat > 'skills/code_analysis/references/modeling-brief-format.md' <<'__SPECULAR_FILE_END__'
# Modeling Brief Format Specification

The **Modeling Brief** is the standard handoff document from Code Analysis to Spec Generation.

The Modeling Brief describes the behavior, contracts, and abstractions needed to model the requested scope, together with suspected findings and plans for verifying them. Give the spec author enough source-grounded detail to construct a connected model and identify where further source reading is needed. Its length and number of Scenarios depend on the system and scope.

---

## Required Sections

### 1. System Overview

Describe the system at the level needed to understand the modeling scope:

- System name, language, scale (LOC of core logic)
- System category: **Category A (Distributed / Message-Passing)** or **Category B (Concurrent / Lock-Free)**, with one-sentence justification
- What protocol/algorithm it implements
- Key architectural choices that deviate from the reference algorithm
- Concurrency model (single-threaded event loop, goroutines, async, etc.)

### 2. Scenarios

Group related findings into evidence-backed Scenarios by
**mechanism/pattern**, not by file or component. A Scenario may encompass multiple
findings and yield multiple concrete bugs. Baseline behavior and contracts belong
in the overview and modeling recommendations even when they have no associated finding.

Each Scenario entry:

```markdown
### Scenario N: <Name>

**Mechanism**: One-sentence description of the shared root cause pattern.

**Evidence**:
- Historical: <commit/issue references with one-line summary>
- Code analysis: <file:line references with one-line description>

**Affected code paths**: List the specific functions/handlers involved.

**Suggested modeling approach**:
- Variables: what new state variables are needed
- Actions: what actions need to be modeled differently from the reference spec
- Granularity: should this be one action or split into multiple steps

**Priority**: High / Medium / Low
**Rationale**: Why this priority (bug density, severity, TLA+ suitability)
```

Grouping criteria for Scenarios:
- Bugs that share the same **mechanism** (e.g., "multiple code paths that should behave identically but don't")
- Bugs that affect the same **interaction pattern** (e.g., "config change + election interleaving")
- Bugs that stem from the same **architectural decision** (e.g., "independent heartbeat goroutine")

### 3. Modeling Recommendations

Four sub-sections:

#### 3.1 Model (with rationale)

For each item, state:
- **What**: the behavior or mechanism to model
- **Why**: connect it to the requested scope, a system contract, or Scenario evidence
- **How**: modeling approach (extension variable, split action, etc.)

For a scope spanning multiple components, say how they interact, including error, cancellation, cleanup, and recovery paths. For a large scope, split the brief into companion documents named `modeling-brief-<topic>.md` beside `modeling-brief.md` and link them from it; Scenarios and findings may live in any of them, and later phases read the whole set.

#### 3.2 Do Not Model (with rationale)

For each excluded item, state:
- **What**: the behavior or mechanism NOT to model
- **Why**: why TLA+ is not the right tool (e.g., copy-paste error, metrics issue, pure performance concern), or why it lies outside the requested scope

Do not exclude in-scope behavior because no bug is suspected in it or because a related bug is already known or fixed.

#### 3.3 Fault Model

The failures the system is expected to survive. Spec Generation turns each into a fault-injection action, so describe what the fault does in this system, not the general category:

```markdown
| Fault | Effect in this system | Relevant to |
|-------|-----------------------|-------------|
| Crash and restart | Volatile state is lost; term, vote, and log survive (`storage.go:120-180`). Can strike between the two writes in `persistVote` | Scenario 2, baseline |
```

- **Fault**: a label from the fault vocabulary of the category reference, or your own when none fits.
- **Effect in this system**: the state that is lost, kept, delayed, duplicated, or reordered, and the points where the fault can strike, with `file:line`.
- **Relevant to**: the Scenarios or interactions it matters for; `baseline` when the system must survive it regardless of Scenario.

List only the faults this target is meant to survive. One it does not claim to survive is an assumption (§ 3.4), not a fault to inject.

#### 3.4 Assumptions (optional)

What the system takes for granted and does not defend against, as the project itself states it. Keep this short: note the assumptions you come across that change what the model should allow or check, and do not search for more.

- **About the environment or callers** (at most a minority of nodes fail; storage does not lose acknowledged writes; one producer thread): the model does not inject behavior that breaks them.
- **About another part of the system** (the caller holds the lock; a handler runs only on the event loop): not a premise. Check that the other part upholds it, and record a place where it does not as a finding in § 6.

Do not add an assumption of your own to rule out a behavior the project does not rule out.

### 4. Proposed Extensions

Concrete list of spec extensions beyond the reference algorithm:

```markdown
| Extension | Variables | Purpose | Scope / Contract / Scenario |
|-----------|-----------|---------|------------|
| <name>    | var1, var2 | <what it captures> | <source-grounded motivation> |
```

### 5. Proposed Invariants

Properties to check, derived from system contracts, the requested scope, and Scenarios. A contract can be stated anywhere in the project, not only in code (see `../guide.md` § Where Invariants, Faults, and Assumptions Come From):

```markdown
| Invariant | Type | Description | Targets |
|-----------|------|-------------|---------|
| <name>    | Safety / Liveness | <what it checks> | Scenario N, finding X |
```

Include both:
- Standard algorithm invariants (ElectionSafety, LogMatching, etc.)
- Implementation-specific invariants derived from the analysis

Safety invariants are the main target. Propose a Liveness property only when a Scenario is about a progress risk the code or its history shows: a request or waiter that can wait forever, a round or election that stops advancing, livelock, starvation, a lost wakeup. Pick a property that should follow from the system's own actions eventually running, not from timing luck (a plain model allows split votes forever, so "eventually a leader is elected" fails in a plain Raft model). In the Description, name the actions the implementation guarantees will eventually run, with `file:line`, and the faults that must eventually stop for the property to hold.

### 6. Findings Pending Verification

Findings from Code Analysis that need further work, split by verification method:

#### 6.1 Model-Checkable

Findings that TLA+ model checking should be able to confirm or refute. These directly feed into the spec's invariants and error injection strategy.

```markdown
| ID | Description | Expected invariant violation | Scenario |
|----|-------------|----------------------------|------------|
```

**Each MC finding should be a forward-looking question about unaudited behavior**, not a reproduction of a closed historical issue.

- ✅ *"Can cancellation after publication let cleanup reclaim data still owned by a reader?"* — an unresolved mechanism question grounded in current code.
- ❌ *"MC1: recreate pre-`d5dd00c` state of #198"* — the answer is in the closed PR; the fix already passed review.

Record an already-fixed defect in § 7 Reference Pointers or as an explicitly labeled regression target. Its guards and associated behavior can still belong in the current model. Do not remove a fix to manufacture a new finding. See `bug-archaeology.md` § 1.4.

**Evidence-based triage.** Exclude a candidate only on source or historical evidence, not on a predicted confirmation verdict or estimated cost.

Record every concrete suspected defect in § 6.2 as well, including the ones a § 6.1 question targets; an uncertain classification is not a reason to omit a candidate.

#### 6.2 Defect Ledger

Every concrete suspected defect found during Code Analysis, one row each, whether or not it will be modeled. This is the list Bug Confirmation works through: each row is confirmed on its own (rows a model-checking counterexample reproduces are confirmed with it). Include low-level defects that model checking will not cover — missing null or bounds checks, leaks, integer handling, error paths, API misuse — with verification `CR`. Not modeling a defect is not a reason to leave it out. A row states a defect, not an area to review: give the location, how it is triggered, and what goes wrong.

```markdown
| ID | Location | Trigger | Wrong behavior | Evidence | Category | Verification | Scenario | Known |
|----|----------|---------|----------------|----------|----------|--------------|----------|-------|
| D-1 | `src/foo.c:812` | Peer sends X while Y is pending | Handler reads Y's buffer after it is freed | `foo.c:790-815`; no ownership check on this path | low-level | CR | — | none |
```

- **ID**: `D-<n>`, unique in the brief and its companion documents.
- **Category**: `protocol`, `concurrency`, or `low-level`.
- **Verification**: `MC` when a Scenario models the defect, otherwise `CR` (confirmed by code review and tests in Bug Confirmation).
- **Scenario**: the Scenario that models it for `MC` rows; `—` otherwise.
- **Known**: `none`, or the issue / PR / CVE that already reports this exact defect and whether it is fixed upstream (the defect is still present in the analyzed source). Record known defects too; Bug Confirmation applies the known-defect policy.

Write the same rows to `defect-ledger.json` beside the brief, so later phases can enumerate them without parsing Markdown:

```json
{
  "defects": [
    {"id": "D-1", "location": ["src/foo.c:812"], "trigger": "...", "wrong_behavior": "...",
     "evidence": "...", "category": "low-level", "verification": "CR", "scenario": null, "known": null}
  ]
}
```

Keep the table and the JSON identical. Write `{"defects": []}` when there is no suspected defect.

### 7. Reference Pointers

Links to detailed evidence for the spec author to consult:
- Full analysis report path
- Key source files with line ranges
- Relevant GitHub issues/PRs
- Reference spec/paper (if any)

---

## Principles

1. **Actionable, sized to the scope.** There is no fixed line or Scenario count. Include what the spec author needs; investigation details stay in the full analysis report.

2. **Actionable over descriptive**. Every section should directly inform a spec design decision.

3. **Evidence-based**. Every claim references a commit, issue, or file:line.

4. **Connect the baseline and the Scenarios.** Group findings by mechanism and explain how they interact with the system behavior being modeled. A component does not need a suspected bug to belong in the requested model.

5. **Explicit exclusions**. Stating what NOT to model is as valuable as stating what to model. It prevents the spec author from wasting effort.
6. **Category must carry forward.** Later phases should be able to read the brief and immediately know whether to use distributed-style or concurrent-style modeling and trace validation.
7. **Put category-specific detail in the right place.** The brief should record the category and chosen scenarios, but the reusable playbooks live in `distributed-analysis.md` and `concurrent-analysis.md`, with `bft-analysis.md` as a BFT overlay on top of distributed.
8. **Distinguish historical and current results.** Preserve current fixes and use their history to explain modeled behavior and properties. Label historical or regression checks explicitly; only unresolved questions about current behavior belong among new model-checkable candidates. See `bug-archaeology.md` § 1.4 and § 6.1 above.
__SPECULAR_FILE_END__
cat > 'skills/harness-generation/SKILL.md' <<'__SPECULAR_FILE_END__'
---
name: harness-generation
description: "Trace harness generation (Phase 2.5). Use when: (1) instrumenting a system's source code to emit NDJSON traces for TLA+ trace validation, (2) writing test scenarios that exercise protocol code paths, (3) producing the first batch of traces from instrumented tests."
---

Read `guide.md` for the full workflow methodology.
__SPECULAR_FILE_END__
cat > 'skills/harness-generation/examples/cometbft/INSTRUMENTATION.md' <<'__SPECULAR_FILE_END__'
# CometBFT Consensus Instrumentation Guide

Guide for adjusting instrumentation during trace validation (Phase 3).

## Instrumented Files

All instrumentation is in the CometBFT consensus package:

| File | Description |
|------|-------------|
| `consensus/trace_emit.go` | Trace module: `TraceLogger`, `TraceEvent`, `captureState()` |
| `consensus/state.go` | 15 emit points inserted into the consensus state machine |
| `consensus/scenario_trace_test.go` | Test scenarios that generate traces |

## Trace Module (`trace_emit.go`)

- **`TraceLogger`**: Thread-safe NDJSON writer with `Emit(*TraceEvent)` method
- **`captureState()`**: Snapshots `height`, `round`, `step`, `lockedRound`, `lockedValue`, `validRound`, `validValue` from `cs.RoundState`
- **`traceNodeID()`**: Returns hex-encoded validator address
- **`stepString()`**: Maps `RoundStepType` to TLA+ step names (`"NewHeight"`, `"Propose"`, etc.)
- **`blockHashStr()`**: Hex-encodes block hash, returns `"nil"` for empty

The logger is set on `cs.traceLogger` (field at `state.go:141`) via `cs.SetTraceLogger(tl)` (line 229).

## Instrumentation Points in `state.go`

| Line | Event Name | Trigger |
|------|-----------|---------|
| 1016 | `HandleTimeoutPropose` | After timeout handler, RoundStepPropose case |
| 1030 | `HandleTimeoutPrevote` | After timeout handler, RoundStepPrevoteWait case |
| 1044 | `HandleTimeoutPrecommit` | After timeout handler, RoundStepPrecommitWait case |
| 1148 | `EnterNewRound` | After `cs.Step = RoundStepNewRound` |
| 1213 | `EnterPropose` | After `cs.Step = RoundStepPropose` |
| 1397 | `EnterPrevote` | After step transition + `signAddVote` |
| 1500 | `EnterPrecommit` | After step transition + precommit vote sent |
| 1536 | `EnterPrecommit` | (alternate path — nil polka) |
| 1673 | `EnterPrecommitWait` | After `TriggeredTimeoutPrecommit = true` |
| 1707 | `EnterCommit` | After `cs.Step = RoundStepCommit` |
| 1908 | `FinalizeCommit` | After `updateToState` (height incremented) |
| 2054 | `ReceiveProposal` | After `cs.Proposal = proposal` accepted |
| 2371 | `ReceivePrevote` | After `cs.Votes.AddVote` for prevote |
| 2383 | `ReceivePrecommit` | After `cs.Votes.AddVote` for precommit |

## Post-Processing

Traces require post-processing before TLA+ validation:

```bash
python3 harness/preprocess_trace.py < traces/raw.ndjson > traces/mapped.ndjson
```

The script (`preprocess_trace.py`):
- Maps hex validator addresses → `s1`, `s2`, `s3`
- Maps hex block hashes → `v1`, `v2`, ...
- Preserves event structure

## How to Add a New Field

1. Add field to `TraceStateSnap` or `TraceMsgFields` struct in `trace_emit.go`
2. Populate it in `captureState()` or at the emit call site in `state.go`
3. Rebuild: `cd artifact/cometbft && go build ./consensus/...`

## How to Add a New Event

1. Find the code location in `instrumentation-spec.md`
2. Add `cs.traceLogger.Emit(&TraceEvent{...})` with `captureState()` call
3. Rebuild and re-run tests

## How to Move a Capture Point

All events capture state via `cs.captureState()` which reads from `cs.RoundState`. Moving an emit call before/after a state mutation changes what the snapshot contains. Key state mutations:
- `cs.Step = ...` (step transitions)
- `cs.LockedRound = ...` / `cs.LockedBlock = ...` (lock changes in enterPrecommit)
- `cs.ValidRound = ...` / `cs.ValidBlock = ...` (valid block updates in addVote)

## Rebuild and Re-run

```bash
cd artifact/cometbft
go test -v -run "TestScenario(BasicConsensus|TimeoutPropose|LockAndRelock|TwoHeights)" \
  -timeout 120s ./consensus/
```

Then post-process:
```bash
python3 harness/preprocess_trace.py < traces/basic_consensus.ndjson > traces/basic_consensus_mapped.ndjson
```
__SPECULAR_FILE_END__
cat > 'skills/harness-generation/examples/cometbft/preprocess_trace.py' <<'__SPECULAR_FILE_END__'
#!/usr/bin/env python3
"""Preprocess NDJSON trace files for TLA+ trace validation.

Maps concrete hex addresses to abstract server IDs (s1, s2, s3)
and concrete block hashes to abstract values (v1, v2, ...).
"""

import json
import sys
from collections import OrderedDict


def collect_ids(events):
    """Collect all unique server IDs and block hash values from trace events."""
    servers = OrderedDict()
    values = OrderedDict()

    for evt in events:
        e = evt["event"]
        nid = e["nid"]
        if nid not in servers:
            servers[nid] = f"s{len(servers) + 1}"

        if "msg" in e:
            msg = e["msg"]
            for field in ("source", "dest"):
                if field in msg and msg[field] and msg[field] not in servers:
                    servers[msg[field]] = f"s{len(servers) + 1}"
            val = msg.get("value", "nil")
            if val and val != "nil" and val not in values:
                values[val] = f"v{len(values) + 1}"

        state = e["state"]
        for field in ("lockedValue", "validValue"):
            val = state.get(field, "nil")
            if val and val != "nil" and val not in values:
                values[val] = f"v{len(values) + 1}"

    return servers, values


def remap_event(evt, servers, values):
    """Remap concrete IDs/values to abstract ones."""
    e = evt["event"]
    e["nid"] = servers.get(e["nid"], e["nid"])

    state = e["state"]
    for field in ("lockedValue", "validValue"):
        val = state.get(field, "nil")
        if val != "nil":
            state[field] = values.get(val, val)

    if "msg" in e:
        msg = e["msg"]
        for field in ("source", "dest"):
            if field in msg and msg[field]:
                msg[field] = servers.get(msg[field], msg[field])
        val = msg.get("value", "nil")
        if val != "nil":
            msg["value"] = values.get(val, val)

    return evt


def main():
    if len(sys.argv) < 2:
        print("Usage: preprocess_trace.py <input.ndjson> [output.ndjson]", file=sys.stderr)
        sys.exit(1)

    input_path = sys.argv[1]
    output_path = sys.argv[2] if len(sys.argv) > 2 else None

    with open(input_path) as f:
        events = [json.loads(line) for line in f if line.strip()]

    servers, values = collect_ids(events)

    print(f"Server mapping: {dict(servers)}", file=sys.stderr)
    print(f"Value mapping:  {dict(values)}", file=sys.stderr)

    remapped = [remap_event(evt, servers, values) for evt in events]

    if output_path:
        with open(output_path, "w") as f:
            for evt in remapped:
                f.write(json.dumps(evt, separators=(",", ":")) + "\n")
    else:
        for evt in remapped:
            print(json.dumps(evt, separators=(",", ":")))


if __name__ == "__main__":
    main()
__SPECULAR_FILE_END__
cat > 'skills/harness-generation/examples/cometbft/run.sh' <<'__SPECULAR_FILE_END__'
#!/bin/bash
# Run CometBFT consensus trace harness.
# Generates NDJSON traces for TLA+ trace validation.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
COMETBFT_DIR="$SCRIPT_DIR/../artifact/cometbft"
TRACE_DIR="$SCRIPT_DIR/../traces"

mkdir -p "$TRACE_DIR"

export TRACE_DIR
export PATH=/usr/local/go/bin:$HOME/go/bin:/usr/bin:$PATH

echo "==> Running CometBFT trace scenarios..."
cd "$COMETBFT_DIR"

# Run each scenario test
for scenario in BasicConsensus TimeoutPropose LockAndRelock TwoHeights; do
    echo "--- Scenario: $scenario"
    if go test -v -run "TestScenario${scenario}" -timeout 120s ./consensus/ 2>&1; then
        echo "PASS: $scenario"
    else
        echo "FAIL: $scenario"
    fi
done

echo ""
echo "==> Traces written to: $TRACE_DIR"
ls -la "$TRACE_DIR"/*.ndjson 2>/dev/null || echo "(no traces found)"
__SPECULAR_FILE_END__
cat > 'skills/harness-generation/examples/dpdk-ring/rte_ring_tla_trace.h' <<'__SPECULAR_FILE_END__'
/* SPDX-License-Identifier: BSD-3-Clause
 * TLA+ trace emission for DPDK rte_ring.
 * Emits NDJSON events for trace validation against the ring spec.
 *
 * All functions are guarded by DPDK_TLA_TRACE — zero cost when disabled.
 */

#ifndef RTE_RING_TLA_TRACE_H
#define RTE_RING_TLA_TRACE_H

#ifdef DPDK_TLA_TRACE

#include <stdio.h>
#include <stdint.h>
#include <time.h>
#include <pthread.h>

/*
 * Forward declaration: struct rte_ring is defined in rte_ring_core.h,
 * which is always included before this header.
 */

/* ---- Thread-local thread ID ---- */
static __thread unsigned int __tla_tid;

static inline void
tla_trace_set_thread_id(unsigned int id)
{
	__tla_tid = id;
}

/* ---- Global trace writer (mutex-protected) ---- */
static FILE *__tla_fp __attribute__((unused));
static pthread_mutex_t __tla_mu = PTHREAD_MUTEX_INITIALIZER;

static inline void
tla_trace_open(const char *path)
{
	if (!path || !path[0])
		return;
	pthread_mutex_lock(&__tla_mu);
	if (!__tla_fp)
		__tla_fp = fopen(path, "w");
	pthread_mutex_unlock(&__tla_mu);
}

static inline void
tla_trace_close(void)
{
	pthread_mutex_lock(&__tla_mu);
	if (__tla_fp) {
		fflush(__tla_fp);
		fclose(__tla_fp);
		__tla_fp = NULL;
	}
	pthread_mutex_unlock(&__tla_mu);
}

/* ---- Real timestamp (monotonic nanoseconds) ---- */
static inline uint64_t
__tla_ts_ns(void)
{
	struct timespec ts;
	clock_gettime(CLOCK_MONOTONIC, &ts);
	return (uint64_t)ts.tv_sec * 1000000000ULL + (uint64_t)ts.tv_nsec;
}

/* ---- State snapshot (mode-aware) ----
 *
 * The rte_ring union layout differs by sync mode:
 *   MPMC/HTS: prod.head at offset 0, prod.tail at offset 4
 *   RTS: rts_prod.tail at offset 0..7, rts_prod.head at offset 16..23
 *         (head and tail positions are at .val.pos within 64-bit poscnt)
 *
 * prod.tail at offset 4 is always the tail POSITION regardless of mode
 * (the struct comment says "offset for tail values should remain the same").
 * prod.head at offset 0 is correct for MPMC/HTS, but for RTS it overlaps
 * with rts_prod.tail.val.cnt (the tail's reference counter).
 */
static inline void
__tla_snap_state(const struct rte_ring *r,
		 uint32_t *ph, uint32_t *pt,
		 uint32_t *ch, uint32_t *ct)
{
	/* Tail position: always at consistent offset across modes */
	*pt = rte_atomic_load_explicit(&r->prod.tail,
				       rte_memory_order_relaxed);
	*ct = rte_atomic_load_explicit(&r->cons.tail,
				       rte_memory_order_relaxed);

	/* Head position: differs for RTS mode */
	if (r->prod.sync_type == RTE_RING_SYNC_MT_RTS) {
		union __rte_ring_rts_poscnt h;
		h.raw = rte_atomic_load_explicit(&r->rts_prod.head.raw,
						 rte_memory_order_relaxed);
		*ph = h.val.pos;
	} else {
		*ph = rte_atomic_load_explicit(&r->prod.head,
					       rte_memory_order_relaxed);
	}

	if (r->cons.sync_type == RTE_RING_SYNC_MT_RTS) {
		union __rte_ring_rts_poscnt h;
		h.raw = rte_atomic_load_explicit(&r->rts_cons.head.raw,
						 rte_memory_order_relaxed);
		*ch = h.val.pos;
	} else {
		*ch = rte_atomic_load_explicit(&r->cons.head,
					       rte_memory_order_relaxed);
	}
}

/* ---- Core emit function ---- */
static inline void
__tla_trace_emit_full(const char *event, const struct rte_ring *r,
		      int has_n, unsigned int n,
		      int has_commitN, unsigned int commitN)
{
	if (!__tla_fp)
		return;

	uint32_t ph, pt, ch, ct;
	__tla_snap_state(r, &ph, &pt, &ch, &ct);

	char buf[512];
	int off = 0;

	off += snprintf(buf + off, sizeof(buf) - off,
		"{\"tag\":\"trace\",\"ts\":\"%lu\","
		"\"event\":\"%s\",\"thread\":\"t%u\"",
		(unsigned long)__tla_ts_ns(), event, __tla_tid);

	if (has_n)
		off += snprintf(buf + off, sizeof(buf) - off,
			",\"n\":%u", n);
	if (has_commitN)
		off += snprintf(buf + off, sizeof(buf) - off,
			",\"commitN\":%u", commitN);

	off += snprintf(buf + off, sizeof(buf) - off,
		",\"state\":{\"prodHead\":%u,\"prodTail\":%u,"
		"\"consHead\":%u,\"consTail\":%u}}",
		ph, pt, ch, ct);

	pthread_mutex_lock(&__tla_mu);
	if (__tla_fp) {
		fprintf(__tla_fp, "%s\n", buf);
		fflush(__tla_fp);
	}
	pthread_mutex_unlock(&__tla_mu);
}

/* ---- Convenience emit functions (called from instrumented ring code) ---- */

static inline void
__tla_trace_reserve_prod(const struct rte_ring *r, unsigned int n)
{
	__tla_trace_emit_full("ReserveProd", r, 1, n, 0, 0);
}

static inline void
__tla_trace_reserve_cons(const struct rte_ring *r, unsigned int n)
{
	__tla_trace_emit_full("ReserveCons", r, 1, n, 0, 0);
}

static inline void
__tla_trace_write_data(const struct rte_ring *r)
{
	__tla_trace_emit_full("WriteData", r, 0, 0, 0, 0);
}

static inline void
__tla_trace_publish_tail(const struct rte_ring *r)
{
	__tla_trace_emit_full("PublishTail", r, 0, 0, 0, 0);
}

static inline void
__tla_trace_peek_start(const struct rte_ring *r, unsigned int n)
{
	__tla_trace_emit_full("PeekStart", r, 1, n, 0, 0);
}

static inline void
__tla_trace_peek_finish(const struct rte_ring *r, unsigned int commitN)
{
	__tla_trace_emit_full("PeekFinish", r, 0, 0, 1, commitN);
}

static inline void
__tla_trace_stall(const struct rte_ring *r)
{
	__tla_trace_emit_full("Stall", r, 0, 0, 0, 0);
}

#else /* !DPDK_TLA_TRACE */

/* Stubs — zero cost when tracing is disabled */
static inline void tla_trace_set_thread_id(unsigned int id) { (void)id; }
static inline void tla_trace_open(const char *p) { (void)p; }
static inline void tla_trace_close(void) {}

#endif /* DPDK_TLA_TRACE */
#endif /* RTE_RING_TLA_TRACE_H */
__SPECULAR_FILE_END__
cat > 'skills/harness-generation/examples/dpdk-ring/run.sh' <<'__SPECULAR_FILE_END__'
#!/usr/bin/env bash
# Build instrumented DPDK and run trace tests.
# Run from the case-study root: cd case-studies/dpdk-ring && bash harness/run.sh

set -euo pipefail

CASE_DIR="$(cd "$(dirname "$0")/.." && pwd)"
DPDK_DIR="$CASE_DIR/artifact/dpdk"
HARNESS_DIR="$CASE_DIR/harness"
TRACE_DIR="$CASE_DIR/traces"
NPROC=$(nproc)

echo "================================================"
echo "  DPDK rte_ring — TLA+ Trace Harness"
echo "================================================"
echo "Case dir:  $CASE_DIR"
echo "DPDK dir:  $DPDK_DIR"
echo "Trace dir: $TRACE_DIR"
echo "CPUs:      $NPROC"
echo ""

# ---- Step 1: Apply instrumentation ----
bash "$HARNESS_DIR/apply.sh"

# ---- Step 2: Build instrumented DPDK ----
echo ""
echo "=== Building DPDK (instrumented) ==="
cd "$DPDK_DIR"

# Clean previous build if present
rm -rf build install

# Configure with trace instrumentation enabled
meson setup build \
    --default-library=shared \
    -Ddisable_drivers='*' \
    -Dexamples='' \
    -Dtests=false \
    -Dc_args='-DDPDK_TLA_TRACE' \
    --warnlevel=0 \
    2>&1 | tail -5

# Build
echo "Building..."
ninja -C build -j"$NPROC" 2>&1 | tail -3

# Install to local prefix
echo "Installing to local prefix..."
DESTDIR="$DPDK_DIR/install" ninja -C build install 2>&1 | tail -1

DPDK_INSTALL="$DPDK_DIR/install/usr/local"
DPDK_INCLUDE="$DPDK_INSTALL/include"
DPDK_LIB="$DPDK_INSTALL/lib/x86_64-linux-gnu"

echo "DPDK built and installed at $DPDK_INSTALL"

# ---- Step 3: Build test program ----
echo ""
echo "=== Building test program ==="

TEST_BIN="$HARNESS_DIR/test_ring_trace"

gcc -o "$TEST_BIN" \
    "$HARNESS_DIR/src/test_ring_trace.c" \
    -I"$DPDK_INCLUDE" \
    -I"$DPDK_DIR/lib/ring" \
    -include rte_config.h \
    -march=native \
    -DDPDK_TLA_TRACE \
    -L"$DPDK_LIB" \
    -Wl,-rpath,"$DPDK_LIB" \
    -Wl,--whole-archive \
    -lrte_ring -lrte_eal -lrte_telemetry -lrte_log \
    -lrte_kvargs -lrte_argparse -lrte_pmu \
    -Wl,--no-whole-archive \
    -lpthread -lnuma -lm -ldl

echo "Test binary: $TEST_BIN"

# ---- Step 4: Run tests ----
echo ""
echo "=== Running trace tests ==="

mkdir -p "$TRACE_DIR"
# Clean old traces
rm -f "$TRACE_DIR"/*.ndjson

export LD_LIBRARY_PATH="$DPDK_LIB"
export TRACE_DIR="$TRACE_DIR"

# Find first 3 available CPUs (respecting cgroup/taskset restrictions)
AVAIL_CPUS=$(python3 -c "
import os
cpus = []
for part in open('/proc/self/status').read().split('Cpus_allowed_list:\t')[1].split('\n')[0].split(','):
    if '-' in part:
        a,b = part.split('-')
        cpus.extend(range(int(a),int(b)+1))
    else:
        cpus.append(int(part))
print(','.join(str(x) for x in cpus[:3]))
")
echo "Using lcores: $AVAIL_CPUS"

"$TEST_BIN" --no-huge --lcores="$AVAIL_CPUS" --log-level=3

# ---- Step 5: Report results ----
echo ""
echo "=== Trace Results ==="
echo ""

for f in "$TRACE_DIR"/*.ndjson; do
    if [ -f "$f" ]; then
        lines=$(wc -l < "$f")
        name=$(basename "$f")
        echo "  $name: $lines events"
        # Spot-check: show first and last event
        echo "    first: $(head -1 "$f" | cut -c1-120)..."
        echo "    last:  $(tail -1 "$f" | cut -c1-120)..."
        echo ""
    fi
done

echo "================================================"
echo "  Done! Traces in $TRACE_DIR/"
echo "================================================"
__SPECULAR_FILE_END__
cat > 'skills/harness-generation/examples/dpdk-ring/test_ring_trace.c' <<'__SPECULAR_FILE_END__'
/* SPDX-License-Identifier: BSD-3-Clause
 * TLA+ trace harness for DPDK rte_ring.
 *
 * Standalone program: creates rings and exercises enqueue/dequeue
 * to produce NDJSON traces for TLA+ trace validation.
 *
 * Build: see harness/run.sh
 * Usage: TRACE_DIR=../traces ./test_ring_trace --no-huge --lcores=0,1,2
 */

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <rte_eal.h>
#include <rte_errno.h>
#include <rte_ring.h>
#include <rte_lcore.h>
#include <rte_launch.h>
#include <rte_pause.h>
#include <rte_atomic.h>
#include "rte_ring_tla_trace.h"

/* ================================================================
 * Helpers
 * ================================================================ */

static const char *trace_dir = "../traces";

static void
open_trace(const char *name)
{
	char path[256];
	snprintf(path, sizeof(path), "%s/%s.ndjson", trace_dir, name);
	tla_trace_open(path);
}

/* Barrier for synchronizing multi-lcore tests */
static volatile RTE_ATOMIC(int) barrier_cnt;
static volatile RTE_ATOMIC(int) go_flag;

static void
sync_barrier(int total)
{
	if (rte_atomic_fetch_add_explicit(&barrier_cnt, 1,
			rte_memory_order_acq_rel) == total - 1) {
		/* Last thread to arrive: release all */
		rte_atomic_store_explicit(&go_flag, 1,
				rte_memory_order_release);
	} else {
		while (!rte_atomic_load_explicit(&go_flag,
				rte_memory_order_acquire))
			rte_pause();
	}
}

static void
reset_barrier(void)
{
	rte_atomic_store_explicit(&barrier_cnt, 0,
			rte_memory_order_relaxed);
	rte_atomic_store_explicit(&go_flag, 0,
			rte_memory_order_relaxed);
}

/* ================================================================
 * Scenario 1: basic_mpmc
 *
 * Single-threaded MPMC: main lcore enqueues 3 items then dequeues 3.
 * Exercises the full Reserve→Write→PublishTail sequence.
 *
 * Trace.cfg: Thread={t1,t2,t3}, Capacity=3, Mode="MPMC", MaxBatch=1
 * Only t1 is active; t2, t3 stay Idle.
 * ================================================================ */

static int
test_basic_mpmc(void)
{
	printf("=== basic_mpmc ===\n");

	struct rte_ring *r = rte_ring_create("basic_mpmc", 3,
			SOCKET_ID_ANY, RING_F_EXACT_SZ);
	if (!r) {
		fprintf(stderr, "Failed to create ring\n");
		return -1;
	}

	open_trace("basic_mpmc");
	tla_trace_set_thread_id(1);

	void *obj;
	int ret;

	/* Enqueue 3 items */
	obj = (void *)(uintptr_t)100;
	ret = rte_ring_mp_enqueue(r, obj);
	printf("  enqueue 1: %s\n", ret == 0 ? "ok" : "fail");

	obj = (void *)(uintptr_t)200;
	ret = rte_ring_mp_enqueue(r, obj);
	printf("  enqueue 2: %s\n", ret == 0 ? "ok" : "fail");

	obj = (void *)(uintptr_t)300;
	ret = rte_ring_mp_enqueue(r, obj);
	printf("  enqueue 3: %s (ring should be full)\n",
		ret == 0 ? "ok" : "fail");

	/* Dequeue 3 items */
	ret = rte_ring_mc_dequeue(r, &obj);
	printf("  dequeue 1: %s (val=%lu)\n",
		ret == 0 ? "ok" : "fail", (uintptr_t)obj);

	ret = rte_ring_mc_dequeue(r, &obj);
	printf("  dequeue 2: %s (val=%lu)\n",
		ret == 0 ? "ok" : "fail", (uintptr_t)obj);

	ret = rte_ring_mc_dequeue(r, &obj);
	printf("  dequeue 3: %s (val=%lu)\n",
		ret == 0 ? "ok" : "fail", (uintptr_t)obj);

	tla_trace_close();
	rte_ring_free(r);

	printf("  basic_mpmc done\n");
	return 0;
}

/* ================================================================
 * Scenario 2: concurrent_mpmc
 *
 * 3 lcores: t1 and t2 each enqueue 1 item, t3 dequeues 2 items.
 * Real concurrency — producers run simultaneously, consumer waits.
 *
 * Trace.cfg: Thread={t1,t2,t3}, Capacity=3, Mode="MPMC", MaxBatch=1
 * ================================================================ */

static struct rte_ring *concurrent_ring;
static volatile RTE_ATOMIC(int) producers_done;

/* Producer worker: enqueue one item */
static int
concurrent_producer(void *arg)
{
	int tid = (int)(uintptr_t)arg;
	tla_trace_set_thread_id(tid);

	/* Wait for all threads to be ready */
	sync_barrier(3);

	void *obj = (void *)(uintptr_t)(tid * 100);
	rte_ring_mp_enqueue(concurrent_ring, obj);

	/* Signal done */
	rte_atomic_fetch_add_explicit(&producers_done, 1,
			rte_memory_order_release);
	return 0;
}

/* Consumer worker: dequeue items after producers finish */
static int
concurrent_consumer(void *arg)
{
	int tid = (int)(uintptr_t)arg;
	tla_trace_set_thread_id(tid);

	/* Wait for all threads to be ready */
	sync_barrier(3);

	/* Wait for both producers to finish */
	while (rte_atomic_load_explicit(&producers_done,
			rte_memory_order_acquire) < 2)
		rte_pause();

	/* Small delay to ensure PublishTail completes */
	usleep(1000);

	void *obj;
	rte_ring_mc_dequeue(concurrent_ring, &obj);
	rte_ring_mc_dequeue(concurrent_ring, &obj);

	return 0;
}

static int
test_concurrent_mpmc(void)
{
	unsigned int lc;
	unsigned int workers[3];
	int nworkers = 0;

	/* Collect available worker lcores */
	RTE_LCORE_FOREACH_WORKER(lc) {
		if (nworkers < 2) {
			workers[nworkers] = lc;
			nworkers++;
		}
	}

	if (nworkers < 2) {
		printf("=== concurrent_mpmc: SKIPPED (need 2 worker lcores, "
		       "use --lcores=0,1,2) ===\n");
		return 0;
	}

	printf("=== concurrent_mpmc ===\n");

	concurrent_ring = rte_ring_create("conc_mpmc", 3,
			SOCKET_ID_ANY, RING_F_EXACT_SZ);
	if (!concurrent_ring) {
		fprintf(stderr, "Failed to create ring\n");
		return -1;
	}

	open_trace("concurrent_mpmc");
	rte_atomic_store_explicit(&producers_done, 0,
			rte_memory_order_relaxed);
	reset_barrier();

	/* Launch: worker 0 = producer t1, worker 1 = producer t2 */
	rte_eal_remote_launch(concurrent_producer,
			(void *)(uintptr_t)1, workers[0]);
	rte_eal_remote_launch(concurrent_consumer,
			(void *)(uintptr_t)3, workers[1]);

	/* Main lcore = producer t2 */
	tla_trace_set_thread_id(2);
	sync_barrier(3);

	void *obj = (void *)(uintptr_t)200;
	rte_ring_mp_enqueue(concurrent_ring, obj);
	rte_atomic_fetch_add_explicit(&producers_done, 1,
			rte_memory_order_release);

	/* Wait for workers */
	RTE_LCORE_FOREACH_WORKER(lc)
		rte_eal_wait_lcore(lc);

	tla_trace_close();
	rte_ring_free(concurrent_ring);

	printf("  concurrent_mpmc done\n");
	return 0;
}

/* ================================================================
 * Scenario 3: basic_hts
 *
 * Single-threaded HTS mode: enqueue 2, dequeue 2.
 * HTS serializes access (head==tail gate), so single-thread is the
 * natural mode.
 *
 * Needs separate Trace.cfg with Mode="HTS".
 * ================================================================ */

static int
test_basic_hts(void)
{
	printf("=== basic_hts ===\n");

	struct rte_ring *r = rte_ring_create("basic_hts", 3,
			SOCKET_ID_ANY,
			RING_F_EXACT_SZ | RING_F_MP_HTS_ENQ |
			RING_F_MC_HTS_DEQ);
	if (!r) {
		fprintf(stderr, "Failed to create HTS ring\n");
		return -1;
	}

	open_trace("basic_hts");
	tla_trace_set_thread_id(1);

	void *obj;
	int ret;

	obj = (void *)(uintptr_t)10;
	ret = rte_ring_enqueue(r, obj);
	printf("  hts enqueue 1: %s\n", ret == 0 ? "ok" : "fail");

	obj = (void *)(uintptr_t)20;
	ret = rte_ring_enqueue(r, obj);
	printf("  hts enqueue 2: %s\n", ret == 0 ? "ok" : "fail");

	ret = rte_ring_dequeue(r, &obj);
	printf("  hts dequeue 1: %s (val=%lu)\n",
		ret == 0 ? "ok" : "fail", (uintptr_t)obj);

	ret = rte_ring_dequeue(r, &obj);
	printf("  hts dequeue 2: %s (val=%lu)\n",
		ret == 0 ? "ok" : "fail", (uintptr_t)obj);

	tla_trace_close();
	rte_ring_free(r);

	printf("  basic_hts done\n");
	return 0;
}

/* ================================================================
 * Main
 * ================================================================ */

int
main(int argc, char *argv[])
{
	int ret;

	ret = rte_eal_init(argc, argv);
	if (ret < 0) {
		fprintf(stderr, "EAL init failed: %s\n",
			rte_strerror(rte_errno));
		return 1;
	}
	argc -= ret;
	argv += ret;

	/* Override trace directory from env */
	const char *env_dir = getenv("TRACE_DIR");
	if (env_dir)
		trace_dir = env_dir;

	printf("Trace output: %s/\n", trace_dir);
	printf("Lcores available: %u\n", rte_lcore_count());

	ret = 0;
	ret |= test_basic_mpmc();
	ret |= test_concurrent_mpmc();
	ret |= test_basic_hts();

	rte_eal_cleanup();

	return ret ? 1 : 0;
}
__SPECULAR_FILE_END__
cat > 'skills/harness-generation/guide.md' <<'__SPECULAR_FILE_END__'
# Trace Harness Generation (Phase 2.5)

Instrument the real system's source code to emit NDJSON traces, write test scenarios that exercise the protocol, and collect the first batch of traces for Phase 3 (Spec Validation).

---

## Step 0: Determine System Category

Before starting instrumentation, determine which category the target system belongs to. The two categories have fundamentally different trace collection strategies due to the difference in operation timescales.

### Category A: Distributed / Message-Passing Systems

**Examples**: CometBFT, braft, Substrate GRANDPA, Autobahn BFT, hashicorp-raft, etcd-raft

**Characteristics**:
- Operations are ms-level (network I/O, disk I/O, RPC)
- Mutex overhead (μs) is negligible compared to operation time
- Probe effect from trace instrumentation does not alter system behavior
- Event ordering issues are rare and minor

**Trace strategy**: Use the **standard single-file approach** described in Steps 1-7 below.
- Single NDJSON file per scenario, all threads write via mutex
- Timestamps via monotonic clock (ms or μs precision is fine)
- State captured at emit time under existing locks
- Minor ordering issues handled case-by-case (preprocessor or weak validation)

### Category B: Concurrent / Lock-Free Data Structures

**Examples**: DPDK rte_ring, arc-swap, libomp barrier+tasking, libgomp barrier, crossbeam-epoch

**Characteristics**:
- Operations are ns-level (CAS, atomic ops, spin loops)
- Mutex overhead (μs) is 100-1000x the operation time — **severe probe effect**
- Mutex serializes thread scheduling, suppressing the exact race conditions we want to observe
- Event ordering issues are frequent due to tight timing windows

**Trace strategy**: Use the **timebox approach** described in `references/concurrent-timebox-guide.md`.
- Per-thread trace files (zero mutex contention)
- Timestamps via `rdtsc` (ns precision, ~25 CPU cycles overhead)
- Each event records an interval `[start, end]` around the operation
- TLC searches all valid interleavings of overlapping intervals (partial order)
- State still captured and validated (placed outside the interval to keep it tight)

**Read `references/concurrent-timebox-guide.md` for the full concurrent trace methodology before proceeding.**

### How to Decide

| Question | If yes → | If no → |
|----------|----------|---------|
| Does the system communicate via network/RPC? | Category A | Keep checking |
| Are core operations < 1μs (CAS, atomic, spin)? | Category B | Category A |
| Does adding a mutex to the hot path change observable behavior? | Category B | Category A |
| Is the system a lock-free or wait-free data structure? | Category B | Category A |

When in doubt, default to Category A. Only use the timebox approach when probe effect is a real concern.

---

## Input

| Item | Description |
|------|-------------|
| Instrumentation spec | `spec/instrumentation-spec.md` — action-to-code mapping from Phase 2 |
| Trace spec | `spec/Trace.tla` + `spec/Trace.cfg` — defines expected trace format |
| Source code | `artifact/<system>/` — the real system codebase |
| Modeling brief | `modeling-brief.md` + `defect-ledger.json` — the Scenarios and `MC` ledger rows whose trigger paths the traces must reach |

## Output

| Item | Path | Description |
|------|------|-------------|
| Trace module | `harness/src/` | Trace emission library (language-specific) |
| Apply script | `harness/apply.sh` | Applies instrumentation patches to artifact |
| Test scenarios | `harness/src/` | Test code that exercises protocol paths |
| Run script | `harness/run.sh` | One-command: apply instrumentation, build, run tests, collect traces |
| Traces | `traces/*.ndjson` | NDJSON trace files from test runs |
| Instrumentation guide | `harness/INSTRUMENTATION.md` | Brief doc for Phase 3 agent to adjust instrumentation if needed |
| Coverage audit | `harness/trace-coverage.md` | Which model actions real executions cover, action by action (see `references/trace-coverage.md`) |

---

## Step 1: Read Inputs

1. **Read `instrumentation-spec.md`** — understand every action-to-code mapping, trigger points, fields to capture
2. **Skim `Trace.tla`** — understand the expected event schema (event names, field names, state fields)
3. **Read the relevant source code** — the files referenced in the instrumentation spec
4. **Read the Scenarios and the defect ledger** in the modeling brief — each Scenario and each `MC` ledger row needs a real execution that reaches its trigger path
5. **Read `references/trace-coverage.md`** — what counts as coverage, the target, and the audit you will write

---

## Step 2: Write Trace Module

Write a language-specific trace emission library in `harness/src/`. This module provides:

1. **Initialization** — open trace file, set up server name mapping
2. **Emit function** — write one NDJSON line per call with: tag, event name, node ID, state snapshot, message fields (if applicable), real timestamp
3. **Shutdown** — flush and close

### NDJSON Envelope

Every trace line **must** include `"tag": "trace"`. Trace.tla filters on this field — lines without it are silently ignored, causing validation to see an empty trace.

```json
{"tag": "trace", "ts": "<real_timestamp>", "event": {"name": "<ActionName>", "nid": "<server_id>", "state": {...}, "msg": {...}}}
```

Optionally, emit a **config line** as the first line to declare cluster topology and tuning parameters. Use `"tag": "config"`:

```json
{"tag": "config", "ts": "...", "config": {"servers": ["s1", "s2", "s3"], "electionTimeout": "150ms", ...}}
```

Trace.tla can use this to override constants (e.g., `Server`, timeout values) instead of hardcoding them.

### Server ID Mapping

Implementation node IDs (hex addresses, ip:port, UUIDs) must be mapped to TLA+ names (`s1`, `s2`, `s3`). Choose the strategy that fits the system:

| Strategy | When to use | Example |
|----------|-------------|---------|
| **Static mapping at emit time** | Test setup knows all node IDs upfront | braft, aptosbft — build a map in test init, call `nid(implID)` at each emit |
| **Dynamic mapping at runtime** | Node IDs only known at startup | hashicorp-raft — register peers as they appear, assign `s1`, `s2`, ... in discovery order |
| **Post-processing script** | IDs are too complex to map in-code (long hex, block hashes) | cometbft — emit raw IDs, then run `preprocess_trace.py` to remap all IDs before validation |

If using post-processing, include the script in `harness/` and call it from `run.sh`.

### Requirements

- **`"tag": "trace"` is mandatory** on every event line
- Timestamps must be real (epoch nanos, monotonic clock, ISO 8601, etc.), never synthetic
- Output format must be NDJSON (one JSON object per line)
- Event names must match `Trace.tla` exactly (1:1 correspondence with spec actions)
- State fields must match the mapping in `instrumentation-spec.md`
- Thread-safe: **Category A** → mutex-protected global writer (standard pattern); **Category B** → per-thread files with rdtsc intervals (see `references/concurrent-timebox-guide.md`)

**Read `references/trace-module-patterns.md`** for language-specific templates.

---

## Step 3: Instrument Source Code

Insert trace emit calls into the system's source code at the locations specified in `instrumentation-spec.md`.

### Patch Management

Two approaches (choose based on system):

1. **Copy-and-patch**: Copy harness source files (trace module, test scenarios) into the artifact, then patch `mod`/`import` declarations to wire them in. Best for compiled languages with module systems (Rust, Go).
   - `apply.sh` steps: `cp harness/src/*.rs artifact/.../src/` → `sed` or `patch` to add `mod tla_trace;` to `lib.rs`
   - Include a `clean.sh` to revert: `git -C artifact checkout -- .`

2. **Git patch**: Generate a patch file from a working instrumented tree, then apply it reproducibly. Best for C/C++/Java or when modifying many source files.
   - Create patch: `cd artifact && git diff > ../harness/patches/instrumentation.patch`
   - `apply.sh` steps: `cd artifact && git checkout -- . && git apply ../harness/patches/instrumentation.patch`
   - Patch files live in `harness/patches/` and are version-controlled

### State Capture Levels

Not all instrumentation points can capture full state. The instrumentation spec may define different capture levels:

| Level | Fields | When to use |
|-------|--------|-------------|
| **Full** | All spec variables (term, role, votedFor, commitIndex, lastLogIndex, lastLogTerm, ...) | Action runs under the node's main lock and has access to all state |
| **Weak** | Only term + role (or similarly minimal) | Async threads (e.g., replicator bthreads, background goroutines) that cannot safely read full state |
| **Specialized** | A specific subset (e.g., term + role + commitIndex) | Actions that update a single field (e.g., AdvanceCommitIndex) where only that field plus core state is available |

When using a non-full capture level, **document it** in `harness/INSTRUMENTATION.md` with the reason (e.g., "Replicator runs in a separate bthread, only term and role are passed via closure"). This tells the Phase 3 agent which Trace.tla validator variant (`ValidatePostStateWeak`, `ValidatePostStateCommit`, etc.) to use.

### Trace Coverage

Instrument **every spec action that has a code counterpart**, and capture every field the action writes that the code can show. The target is real coverage of at least 90% of those actions; `references/trace-coverage.md` defines what counts, which actions and fields are left out, and when an action may stay uncovered. Actions that are not traced need Silent Action wrappers in Trace.tla, which weaken validation — minimize them.

### Rules

- Every instrumentation point inserts into **real system code** — the emit call runs inside the actual code path
- Do NOT write a standalone simulator that reimplements protocol logic
- Do NOT hand-write trace data
- Capture state at the trigger point specified in the instrumentation spec (before/after matters)

---

## Step 4: Write Test Scenarios

Write test code that exercises the protocol code paths to generate trace events.

**Reuse existing tests first.** Most systems already have integration or end-to-end tests that exercise the protocol paths you need. Prefer adding trace emit calls to existing test infrastructure rather than writing new tests from scratch. Only write new test scenarios when existing tests do not cover the target code paths (e.g., specific fault injection, edge cases identified by a modeling Scenario).

**Requirements**:
- Tests must use the system's real test framework (Go `testing`, Rust `#[test]`, Java JUnit, etc.)
- Tests must run the actual protocol code (not mocked or simulated). A mocked component, a fixture, or a test that calls past the code an action models covers nothing for that action
- Inject faults for real: kill or restart the process, use the system's own fail points, inject at the system-call or network layer, or make the real call fail at its call site
- Add scenarios until the coverage target is met and each Scenario and `MC` ledger row has a real execution that reaches its trigger path. There is no fixed scenario count; the amount of work is not a reason to stop short (see `references/trace-coverage.md`)
- Each scenario writes to a separate trace file: `traces/<scenario>.ndjson`

---

## Step 5: Write run.sh

Write `harness/run.sh` — a single script that:

1. Applies instrumentation (`apply.sh`)
2. Builds the project
3. Runs test scenarios
4. Collects traces to `traces/`
5. Reports trace line counts

Must be executable from `.specular-output/`: `cd .specular-output && bash harness/run.sh`

---

## Step 6: Run and Verify

1. Execute `harness/run.sh`
2. Verify traces were generated in `traces/`
3. Spot-check trace content:
   - Each line is valid JSON
   - Event names match spec actions
   - Timestamps are real (not sequential integers)
   - State fields are present and reasonable
4. **Count real coverage and write `harness/trace-coverage.md`** (rules and format in `references/trace-coverage.md`):
   - Go through every action of the model: covered, event only, not covered, or excluded
   - Count an action only from traces the spec accepts in full, and only when its own code ran and its post-state was read from the code
   - Below 90%, or a Scenario or `MC` ledger row without a trace: add the scenario or the fault injection and collect again
   - Leave an action uncovered only with what was tried and what blocks it
   - Keep the script or command that produced the counts in `harness/`
5. **(Category B only) Check trace concurrency quality**:
   - At least one trace must have genuine cross-thread interval overlap
   - If all traces are sequential (no overlap), the timebox mechanism is not being tested
   - See `references/concurrent-timebox-guide.md` "Trace Quality Criteria" for details
6. **Check state validation coverage (L2)**:
   - Open `Trace.tla` and verify `ValidatePostState` is NOT a stub (`TRUE`)
   - For each action wrapper, verify it checks every observable field that the action writes
   - Captured state fields in the trace must have corresponding checks in `ValidatePostState`
   - If a field is captured but not validated, either add the check or remove the capture (don't leave dead data)
7. Run a quick trace validation to catch obvious format issues:
   ```
   run_trace_validation(spec_file="Trace.tla", config_file="Trace.cfg", trace_file="../traces/<name>.ndjson", work_dir="spec/")
   ```
8. If validation fails, fix instrumentation and re-run. Minor fixes are expected at this stage.

---

## Step 7: Write Instrumentation Guide

Write `harness/INSTRUMENTATION.md` — a brief guide for the Phase 3 (validation) agent to adjust instrumentation when trace validation reveals issues.

Contents:
- Where each instrumentation point is (file:line after apply)
- How to add a new field to an event (which struct/function to modify)
- How to add a new event type (copy pattern from existing)
- How to move a capture point (before → after or vice versa)
- How to rebuild and re-run after changes

Keep it practical — the Phase 3 agent needs to make adjustments, not understand the entire harness architecture.

---

## Critical Rules

1. **Instrument real code, not a simulator.** The trace must capture what the real system does. A standalone simulator that reimplements protocol logic defeats the purpose of trace validation.
2. **Never hand-write traces.** Every trace line must come from running instrumented code. Synthetic traces (sequential timestamps, perfectly symmetric patterns) are worthless for validation.
3. **Match the instrumentation spec exactly.** Event names, field names, trigger points — the spec generation agent designed these for a reason. Deviating causes trace validation failures.
4. **Real timestamps only.** Use the system's clock (epoch nanos, monotonic, etc.). Sequential integers (1000, 1001, 1002) indicate hand-written traces.
5. **One trace file per scenario.** Don't mix scenarios into a single file.
6. **run.sh must work end-to-end.** Anyone should be able to reproduce traces with a single command.
7. **Count only real coverage, and record it.** `harness/trace-coverage.md` is a required output. Mocks, fixtures, values derived from the model, and faults that were not really injected count as zero.
8. **Never use `ScheduleWakeup` / `CronCreate` to wait for builds, tests, or trace generation.** This pipeline runs `claude --print` — any cross-turn timer is silently dropped at `end_turn`, leaving harness work half-done with exit 0. Block within the turn (`Bash` with `wait` / `timeout`). See `../tla-checking-workflow/guide.md` Phase 2 "Batch Mode Constraints."
9. **Wrap potentially hanging test/build commands in `timeout N`.** Choose N from expected runtime and available resources, allowing for large builds and long tests. Investigate unexpected timeouts before retrying; a timeout alone does not establish a deadlock. **For backgrounded long-running jobs, use `scripts/infra/wait_for_pid.sh --pid-file ... --timeout ...`** or the host's process/session wait mechanism, and retain the actual exit status. Do not finish the task with unobserved work still running.

---

## Reference Files

- **`references/trace-module-patterns.md`** — Language-specific trace emission templates (Go, Rust, Java)
- **`references/trace-coverage.md`** — What counts as real coverage, the target, and the format of `harness/trace-coverage.md`

## Examples

- **Rust (aptosbft)**: copy-and-patch approach, Rust trace module + test scenario
- **Go (cometbft)**: Go test scenarios with preprocessing

See the [Specular case-studies repository](https://github.com/specular-org/specula-case-studies) for full harness examples.

## Related Skills

- **spec-generation** — Previous phase: produces `instrumentation-spec.md` that drives this workflow
- **validation-workflow** — Next phase: uses the traces to validate the spec

## Additional References

For additional examples beyond the built-in ones, see the [Specular case-studies repository](https://github.com/specular-org/specula-case-studies) which contains 60+ completed case studies across distributed systems, consensus protocols, and concurrent data structures.
__SPECULAR_FILE_END__
cat > 'skills/harness-generation/references/concurrent-timebox-guide.md' <<'__SPECULAR_FILE_END__'
# Concurrent System Trace Collection: Timebox Approach

This guide describes the trace collection methodology for **Category B systems** — concurrent and lock-free data structures where operations are ns-level and mutex-based tracing causes unacceptable probe effects.

**When to use**: DPDK rte_ring, arc-swap, libomp, libgomp, crossbeam-epoch, and similar systems where core operations are CAS/atomic/spin-loop based.

**Reference**: OmniLink (Hackett et al., arXiv 2601.11836, 2026) — timebox-based linearization for concurrent systems. CONVEROS (Tang et al., ATC'25) — missing event approach for OS concurrency modules.

---

## Background: Why Standard Tracing Fails for Concurrent Systems

In standard (Category A) tracing, all threads write to a single file via mutex:

```
Thread A:  ──op──[LOCK─emit─fflush─UNLOCK]──────────
Thread B:  ────op──────[WAIT]──[LOCK─emit─fflush─UNLOCK]
```

For ns-level operations, this causes:
1. **Probe effect**: mutex hold time (μs) >> operation time (ns), changing thread scheduling
2. **Artificial serialization**: mutex forces a total order that doesn't exist in reality
3. **Heisenbug suppression**: race conditions disappear because mutex delays mask timing windows

The timebox approach eliminates all three problems.

---

## Architecture Overview

```
Instrumentation              Post-processing              Validation (Trace.tla)

Thread 0 → trace-0.ndjson ─┐
Thread 1 → trace-1.ndjson ─┼→ merge + timestamp compress → TLC searches partial order
Thread 2 → trace-2.ndjson ─┘

Per-thread file, no mutex       Combine into per-thread      ViablePIDs constrains
rdtsc [start, end] interval     arrays, compress timestamps   which threads can step
State captured outside interval                               State validation retained
```

---

## Step 1: Per-Thread Trace Writer

Each thread writes to its own file. No mutex, no contention.

### C Example

```c
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef struct {
    FILE *fp;
    int tid;
} tl_trace_t;

static __thread tl_trace_t __tl_trace = {NULL, -1};

// rdtsc with memory fence — prevents CPU reordering, ~25 cycles
static inline uint64_t trace_rdtsc(void) {
    unsigned lo, hi;
    __asm__ volatile (
        "mfence\n\t"
        "rdtsc"
        : "=a"(lo), "=d"(hi)
    );
    return ((uint64_t)hi << 32) | lo;
}

// Initialize: each thread opens its own file
void trace_thread_init(int tid, const char *prefix) {
    char path[256];
    snprintf(path, sizeof(path), "%s-thread-%d.ndjson", prefix, tid);
    __tl_trace.fp = fopen(path, "w");
    __tl_trace.tid = tid;
}

// Emit: no mutex, direct write to thread-local file
void trace_emit(const char *json_line) {
    if (__tl_trace.fp) {
        fputs(json_line, __tl_trace.fp);
        fputc('\n', __tl_trace.fp);
    }
}

// Shutdown: flush and close
void trace_thread_shutdown(void) {
    if (__tl_trace.fp) {
        fflush(__tl_trace.fp);
        fclose(__tl_trace.fp);
        __tl_trace.fp = NULL;
    }
}
```

### Rust Example

```rust
use std::cell::RefCell;
use std::fs::File;
use std::io::{BufWriter, Write};

thread_local! {
    static TRACE_WRITER: RefCell<Option<BufWriter<File>>> = RefCell::new(None);
    static TRACE_TID: RefCell<i32> = RefCell::new(-1);
}

fn trace_rdtsc() -> u64 {
    let lo: u32;
    let hi: u32;
    unsafe {
        core::arch::x86_64::_mm_mfence();
        core::arch::asm!("rdtsc", out("eax") lo, out("edx") hi);
        core::arch::x86_64::_mm_mfence();
    }
    ((hi as u64) << 32) | lo as u64
}

pub fn trace_thread_init(tid: i32, prefix: &str) {
    let path = format!("{}-thread-{}.ndjson", prefix, tid);
    let file = File::create(&path).expect("Failed to open trace file");
    TRACE_WRITER.with(|w| *w.borrow_mut() = Some(BufWriter::new(file)));
    TRACE_TID.with(|t| *t.borrow_mut() = tid);
}

pub fn trace_emit(json_line: &str) {
    TRACE_WRITER.with(|w| {
        if let Some(ref mut writer) = *w.borrow_mut() {
            writeln!(writer, "{}", json_line).ok();
        }
    });
}
```

### Platform Note (non-x86)

`rdtsc` is x86-only. For other architectures:
- **ARM (aarch64)**: use `cntvct_el0` via `mrs` instruction (~similar overhead)
- **Portable fallback**: `clock_gettime(CLOCK_MONOTONIC)` — higher overhead (~50-100ns) but works everywhere
- Choose based on whether the target system runs on x86 in practice

---

## Step 2: Timebox Instrumentation Pattern

Each trace event wraps the actual operation with `[start, end]` timestamps. State is captured **outside** the interval to keep it tight.

### Basic Pattern

```c
// 1. Record start time
uint64_t t_start = trace_rdtsc();

// 2. Execute the actual operation (this is what we're tracing)
result = do_operation(args);

// 3. Record end time
uint64_t t_end = trace_rdtsc();

// 4. Capture state AFTER the interval (does not widen [start, end])
int field1 = read_shared_field1();
int field2 = read_shared_field2();

// 5. Emit to thread-local file (no mutex)
snprintf(buf, sizeof(buf),
    "{\"tag\":\"trace\",\"event\":\"%s\",\"tid\":%d,"
    "\"start\":%lu,\"end\":%lu,"
    "\"state\":{\"field1\":%d,\"field2\":%d},"
    "\"args\":{...}}",
    event_name, tid, t_start, t_end, field1, field2);
trace_emit(buf);
```

### Why State Capture is Outside the Interval

The interval `[start, end]` should be as tight as possible — it determines how much concurrency TLC must explore. If state capture (reading multiple shared fields, formatting JSON) is inside the interval:

```
Tight interval (state outside):   [start ── operation ── end] capture state → emit
  → interval = operation time only (~10-100ns)

Wide interval (state inside):     [start ── operation ── capture state ── end]
  → interval = operation + capture time (~200-500ns)
  → 2-5x more overlap with other threads → more TLC branching
```

State captured after `end` may include changes from other threads that happened between operation and capture. This is fine — TLC explores all orderings and will find the one consistent with the captured state.

### Tightening Intervals with Refinement

For operations with significant setup/teardown around the critical section:

```c
uint64_t t_start = trace_rdtsc();   // broad start

// Setup: lock acquisition, argument validation, etc.
acquire_lock();
validate_args();

uint64_t t_refined_start = trace_rdtsc();   // tight start: just before critical op

// Critical operation
result = cas(&shared_var, expected, desired);

uint64_t t_refined_end = trace_rdtsc();     // tight end: just after critical op

// Teardown: cleanup, unlock, etc.
release_lock();

uint64_t t_end = trace_rdtsc();     // broad end

// Use refined interval for tighter ordering
snprintf(buf, ..., t_refined_start, t_refined_end, ...);
```

Use refinement when the critical section is a small part of a larger function. OmniLink calls these `refine_op_start()` / `refine_op_end()`.

### Entire Hot Path Must Be Lock-Free

Making `emit()` lock-free is necessary but not sufficient. The **entire code path from instrumentation site to file write** must be free of shared locks. Common violations:

| Pattern | Problem | Fix |
|---------|---------|-----|
| ID registry (`table_id()`, `buffer_id()`) | Mutex on every event to map pointer → sequential ID | Thread-local cache; Mutex only on first encounter |
| Thread name allocation | Mutex or atomic counter on every event | Cache in thread-local after first call |
| Global counter (event sequence number) | Atomic fetch_add serializes all threads | Remove — timebox ordering replaces sequence numbers |
| Shared lookup table | Mutex to read mapping on every emit | Clone into thread-local at init or cache on first access |

**Rule**: grep your trace module for `lock()`, `Mutex`, and `fetch_add` calls. If any of them execute on every trace event (not just during initialization), they reintroduce the probe effect that timebox is designed to eliminate.

**Fix pattern** (Rust): thread-local cache with lazy global fallback:

```rust
thread_local! {
    static LOCAL_ID_CACHE: RefCell<HashMap<usize, u64>> = RefCell::new(HashMap::new());
}

pub fn resource_id(raw_addr: usize) -> u64 {
    // Fast path: thread-local, no lock
    LOCAL_ID_CACHE.with(|cache| {
        if let Some(&id) = cache.borrow().get(&raw_addr) {
            return id;
        }
        // Slow path: register once in global map
        let id = GLOBAL_REGISTRY.lock().unwrap()
            .entry(raw_addr).or_insert_with(|| COUNTER.fetch_add(1, Ordering::Relaxed))
            .clone();
        cache.borrow_mut().insert(raw_addr, id);
        id
    })
}
```

**Fix pattern** (C): thread-local cache array:

```c
// Fast path: thread-local cache (no lock)
static __thread struct { uintptr_t addr; uint64_t id; } __id_cache[16];
static __thread int __id_cache_len = 0;

uint64_t resource_id(uintptr_t addr) {
    for (int i = 0; i < __id_cache_len; i++)
        if (__id_cache[i].addr == addr) return __id_cache[i].id;
    // Slow path: global registry (locked, runs once per resource per thread)
    uint64_t id = register_global(addr);
    if (__id_cache_len < 16)
        __id_cache[__id_cache_len++] = (typeof(__id_cache[0])){addr, id};
    return id;
}
```

---

## Step 3: Trace Format

### Per-Thread NDJSON

Each thread's file contains its events in execution order:

```json
{"tag":"trace","event":"ReserveProd","tid":0,"start":1000,"end":1050,"state":{"prodHead":4,"prodTail":2},"args":{"n":2}}
{"tag":"trace","event":"WriteProd","tid":0,"start":1100,"end":1200,"state":{"prodHead":6,"prodTail":2},"args":{"values":[10,20]}}
{"tag":"trace","event":"PublishProd","tid":0,"start":1250,"end":1300,"state":{"prodHead":6,"prodTail":6}}
```

### Required Fields

| Field | Type | Description |
|-------|------|-------------|
| `tag` | `"trace"` | **Mandatory**. Trace.tla filters on this. |
| `event` | string | Action name matching Trace.tla |
| `tid` | int | Thread ID (0-indexed) |
| `start` | uint64 | rdtsc timestamp at operation start |
| `end` | uint64 | rdtsc timestamp at operation end |
| `state` | object | State snapshot (captured outside interval) |
| `args` | object | Operation arguments (optional, for constraining TLC) |
| `msg` | object | Message fields (optional, for message-passing actions) |

---

## Step 4: Post-Processing

Merge per-thread files, compress timestamps, output per-thread arrays.

### Preprocessor Script

```python
#!/usr/bin/env python3
"""Merge per-thread timebox traces into a single JSON file for TLC."""

import json
import glob
import sys

def merge_and_compress(trace_dir, output_path):
    # 1. Read all per-thread files
    per_thread = {}
    all_timestamps = set()

    for path in sorted(glob.glob(f"{trace_dir}/trace-thread-*.ndjson")):
        tid = int(path.split("-thread-")[1].split(".")[0])
        events = []
        for line in open(path):
            line = line.strip()
            if not line:
                continue
            event = json.loads(line)
            if event.get("tag") != "trace":
                continue
            events.append(event)
            all_timestamps.add(event["start"])
            all_timestamps.add(event["end"])
        per_thread[tid] = events

    # 2. Timestamp compression: raw rdtsc → dense integers
    #    Preserves ordering relationships, reduces TLC state space
    sorted_ts = sorted(all_timestamps)
    ts_map = {ts: idx + 1 for idx, ts in enumerate(sorted_ts)}  # 1-indexed for TLA+

    for tid in per_thread:
        for event in per_thread[tid]:
            event["start"] = ts_map[event["start"]]
            event["end"] = ts_map[event["end"]]

    # 3. Output: structure for TLC ingestion
    output = {
        "num_threads": len(per_thread),
        "max_timestamp": len(sorted_ts),
        "traces": {str(tid): events for tid, events in sorted(per_thread.items())}
    }

    with open(output_path, "w") as f:
        json.dump(output, f, indent=2)

    print(f"Merged {sum(len(v) for v in per_thread.values())} events "
          f"from {len(per_thread)} threads, "
          f"{len(sorted_ts)} unique timestamps")

if __name__ == "__main__":
    merge_and_compress(sys.argv[1], sys.argv[2])
```

### Timestamp Compression

Raw rdtsc values are large (e.g., `48372719384027`). Compressing to dense integers:
- Preserves all ordering relationships (`a < b` before compression ↔ `a' < b'` after)
- Preserves interval overlap (`[a,b] ∩ [c,d] ≠ ∅` ↔ `[a',b'] ∩ [c',d'] ≠ ∅`)
- Reduces TLC state space (smaller integer domain)

---

## Step 5: Trace.tla for Timebox Validation

The trace validation module differs from Category A. Instead of a single global trace sequence, it maintains per-thread sequences with a partial-order constraint.

### Template

```tla
---- MODULE Trace ----
EXTENDS base, Json, Naturals, Sequences, TLC

\* Load per-thread traces from preprocessed JSON
CONSTANT TraceFile
traceData == JsonDeserialize(TraceFile)
traces == traceData.traces

\* Per-thread program counter: index into each thread's trace
VARIABLE pc

traceVars == <<pc>>
allVars == <<vars, traceVars>>  \* vars from base spec + trace bookkeeping

\* Threads that still have unconsumed events
ThreadsWithEvents == { tid \in DOMAIN traces : pc[tid] <= Len(traces[tid]) }

\* --- Core: Partial Order via Timebox Intervals ---
\*
\* Thread `tid` is viable (can take its next step) iff no other thread
\* has a pending event that COMPLETED BEFORE `tid`'s next event STARTED.
\* If such a thread exists, it must go first (real-time ordering).
\* Overlapping intervals → both viable → TLC explores both orderings.
ViablePIDs ==
    { tid \in ThreadsWithEvents :
        ~ \E tid2 \in ThreadsWithEvents :
            /\ tid2 /= tid
            /\ traces[tid2][pc[tid2]].end < traces[tid][pc[tid]].start }

\* --- Initialization ---
TraceInit ==
    /\ Init                              \* base spec Init
    /\ pc = [tid \in DOMAIN traces |-> 1]

\* --- Next State: pick a viable thread, match its event ---
TraceNext ==
    \* Normal step: consume an event from a viable thread
    \/ /\ ThreadsWithEvents /= {}
       /\ \E tid \in ViablePIDs :
            LET logline == traces[tid][pc[tid]] IN
            /\ MatchEvent(tid, logline)         \* defined below: dispatch + state check
            /\ pc' = [pc EXCEPT ![tid] = pc[tid] + 1]
    \* Silent actions (for unobserved internal transitions)
    \/ /\ ThreadsWithEvents /= {}
       /\ SilentActions                         \* from base spec, with constraints
       /\ UNCHANGED pc
    \* Stuttering after trace is fully consumed
    \/ /\ ThreadsWithEvents = {}
       /\ UNCHANGED allVars

\* --- Event Matching (customize per system) ---
MatchEvent(tid, logline) ==
    CASE logline.event = "ActionA" ->
            \* State validation: check fields that are reliably captured
            /\ stateVar1 = logline.state.field1
            /\ stateVar2 = logline.state.field2
            /\ ActionA(tid, logline.args.param1)
      [] logline.event = "ActionB" ->
            /\ ActionB(tid, logline.args.param1, logline.args.param2)
      \* ... add cases for each traced action

\* --- Spec ---
TraceSpec == TraceInit /\ [][TraceNext]_allVars

\* --- Validation Property ---
\* Trace is valid iff all events are eventually consumed
TraceFullyConsumed == <>(ThreadsWithEvents = {})
====
```

### How TLC Searches

At each step, `\E tid \in ViablePIDs` is an existential quantifier. TLC tries every viable thread:

1. If only one thread is viable → deterministic step (no branching)
2. If multiple threads are viable (overlapping intervals) → TLC forks, exploring each choice
3. Branches where preconditions fail or states don't match → pruned (dead ends)
4. If any path fully consumes all events → trace is valid

State validation **helps** by pruning incorrect orderings early, reducing the search space.

### Silent Actions

Silent actions are still needed for unobserved transitions (same as Category A). Constrain them to prevent state explosion:
- Guard on next trace event type
- Limit to specific threads/rounds
- Use ordering constraints for non-observed participants

---

## Step 6: Trace.cfg

```
SPECIFICATION TraceSpec

CONSTANT TraceFile = "traces/merged.json"

\* Check that trace is fully consumed (all events matched)
PROPERTY TraceFullyConsumed

\* Or use deadlock detection: if trace isn't fully consumed, TLC deadlocks
\* INVARIANT TraceNotStuck

\* Optional: model constants from base spec
\* CONSTANT Thread = {"t0", "t1", "t2", "t3"}
```

---

## Search Space Control

The timebox approach trades trace correctness for TLC search time. Key controls:

| Technique | Effect | How |
|-----------|--------|-----|
| **Tight intervals** | Fewer overlaps → fewer branches | Use `refine_op_start/end` around critical section |
| **Short traces** | Fewer total events → smaller state graph | Design focused test scenarios, 50-200 events per trace |
| **More traces** | Compensate for shorter length | Run many test executions, validate each separately |
| **State validation** | Prune impossible orderings early | Keep state capture, validate known-accurate fields |
| **Timestamp compression** | Smaller integer domain | Preprocessor maps raw timestamps to dense integers |

### Recommended trace lengths

| System complexity | Events per trace | Expected TLC time |
|-------------------|------------------|--------------------|
| Simple (2 threads, 1 operation type) | 50-100 | seconds |
| Medium (4 threads, 3-5 operation types) | 100-300 | minutes |
| Complex (8+ threads, many operation types) | 200-500 | minutes to hours |

Run many short traces rather than few long ones.

---

## Trace Quality Criteria

A Category B trace is only useful if it actually exercises the timebox mechanism. Traces where all events are sequential (no interval overlap) degrade to Category A behavior — the ViablePIDs search adds overhead without benefit.

### Minimum Quality Requirements

1. **Concurrent overlap**: At least 20% of event pairs across different threads should have overlapping `[start, end]` intervals. If 0 pairs overlap, the trace is effectively sequential and the timebox mechanism is not being tested.

2. **Cross-thread interleaving**: Operations from different threads must be **interleaved in time**, not sequential (all of thread A, then all of thread B). Design test scenarios where threads operate simultaneously on shared data.

3. **Action coverage**: Real coverage of the model's actions meets the target in `trace-coverage.md`, counted by its rules. An action no accepted trace reaches is a gap — trace validation can't verify that the spec handles it correctly.

### How to Check

After preprocessing, inspect the compressed timestamps:

```
Good (overlap):                    Bad (sequential):
  worker: Push [1,2] [3,4]          worker: Push [1,2] [3,4] [5,6] [7,8]
  s1: StealBegin [2,5]              s1: StealBegin [9,10]
  s2: StealBegin [3,6]              s2: StealBegin [11,12]
  ↑ overlapping intervals            ↑ no overlap — timebox not tested
```

### Test Scenario Design Principles

| Principle | What to do | Why |
|-----------|-----------|-----|
| **Simultaneous start** | Use barriers to start all threads at the same time | Ensures operations overlap rather than serialize |
| **Interleaved workload** | Threads do work in small batches, not all-at-once | Creates overlap between producer and consumer operations |
| **Contention-heavy scenarios** | Multiple stealers + active worker simultaneously | Exercises the exact races that timebox ordering must handle |
| **Mix of outcomes** | Include both successful and failed operations (CAS fail, empty deque) | Tests spec's handling of contention outcomes |

### Example: Good vs Bad Test Design

```
BAD: Worker pushes all, then stealers start
  worker: push push push push push  →  pop pop pop
  s1:                                    steal steal steal
  s2:                                    steal steal steal
  (push phase has zero concurrency)

GOOD: Worker pushes while stealers are active
  worker: push push → pop → push push → pop pop
  s1:       steal → steal → steal
  s2:            steal → steal → steal
  (pushes and steals overlap — real concurrency)
```

### Coverage Checklist

Before declaring trace generation complete, verify:

- [ ] `harness/trace-coverage.md` is written and real coverage meets the target, or each uncovered action has its reason (see `trace-coverage.md`)
- [ ] At least one trace has genuine cross-thread interval overlap
- [ ] At least one trace includes contention (CAS failures, empty results)
- [ ] At least one trace exercises the system's resize/growth/reclaim paths (if modeled)

---

## Comparison: Category A vs Category B

| Aspect | Category A (Distributed) | Category B (Concurrent) |
|--------|--------------------------|-------------------------|
| Trace file | Single file, mutex-protected | Per-thread files, no mutex |
| Timestamp | Monotonic clock (ms/μs) | rdtsc (ns) |
| Event ordering | Fixed by mutex write order | Partial order from intervals |
| TLC matching | Linear: `TraceLog[l]`, `l' = l+1` | Branching: `ViablePIDs`, `pc[tid]' = pc[tid]+1` |
| State validation | Always (full or weak) | Always (captured outside interval) |
| Probe effect | Negligible | Eliminated |
| TLC search space | O(N) | O(N × 2^K), K = concurrent pairs |
| Silent actions | Needed | Needed (same) |

---

## Related Work

- **OmniLink** (Hackett et al., 2026): Timebox + linearizability for black-box concurrent systems. Records operations only (no state). We extend this by retaining state validation for stronger bug detection.
- **CONVEROS** (Tang et al., ATC'25): Missing event markers for OS kernel concurrency. Uses explicit developer annotations for uncertain regions. Alternative to timebox when rdtsc is unavailable.
- **PGo/TraceLink** (Hackett et al., ASPLOS'23): Vector clocks for distributed systems. Appropriate for Category A but too invasive for Category B.
__SPECULAR_FILE_END__
cat > 'skills/harness-generation/references/trace-coverage.md' <<'__SPECULAR_FILE_END__'
# Trace Coverage

Trace validation checks the model only where real executions reach it. This reference defines how that reach is counted, how far it has to go, and how it is recorded in `harness/trace-coverage.md`. Harness Generation writes the file; Spec Validation keeps it current.

---

## What Counts

An action is **covered** when at least one trace that the current spec accepts from its first event to its last contains an event of that action, and:

1. **The action's own code ran.** The event was emitted from the code the action models, in a real execution of the system. A test may supply the inputs that lead there, but it may not stand in for the action: when a test calls a handler directly in place of the receive or dispatch loop that an action models, the handler is covered and the loop is not. An event that the trace spec or a preprocessor infers, instead of one the code emitted, covers nothing.
2. **The post-state was read from the code.** Every compared field comes from the implementation's own state at the trigger point. A constant, a value the harness predicts or derives from the model, shadow state the harness maintains itself, and a value held by a mock or a synthetic fixture are not readings. One exception: when a value cannot be read without disturbing the execution, the change that the executed operation fixes by definition (a semaphore post adds one) may be recorded in its place.
3. **A fault was really injected**, when the action models a failure. Kill or restart the process, use the system's own fail points, inject at the system-call or network layer, or make the real call fail at its real call site. A mock or stub that returns an error, and a test that edits state directly, do not count.

Real components running in one process count; a full deployment is not required. A stand-in for something outside the system (a driver, a device, an external service) is allowed and covers nothing itself.

Only complete, accepted traces count. An event in a trace that validation rejects, or in a trace whose collection was cut short, covers nothing.

## The Denominator

The denominator is every action of the model that has a code counterpart. Leave out only the actions that have none: the behavior of something outside the system (the network, a device, a peer the system does not implement), the passing of time, and bookkeeping that exists only in the model. `instrumentation-spec.md` names them; correct its list when the code shows otherwise, and say why.

An action that is hard to reach stays in the denominator.

## Unobservable Fields

A model variable or field with no counterpart in the code (history, audit, and other ghost state) is **unobservable**. Declare it, and leave it out of the post-state comparison. Declare nothing else unobservable: a field that is awkward to read is still observable.

For every covered action, compare all the observable fields the action writes. Do not drop or loosen a comparison to make a trace pass.

When every field an action writes is unobservable, its real event alone covers it. Mark it `event only`, and report the total both with and without such actions.

## Bug-Relevant Paths

Reaching an action once does not reach the branch a bug needs. For each Scenario in the modeling brief and each `MC` row of its defect ledger, drive the trigger path with a real execution, including the fault or the interleaving it depends on, and record which trace reaches it.

## Target

Cover at least 90% of the denominator.

An action may be left uncovered only with a stated reason: what was tried or what it would take, and what blocks it here (for example, no real way to lose an unsynced write, or a device this environment does not have). The amount of work is not a reason: more scenarios, more nodes, fault injection, or a slow build are part of the task.

Coverage that still falls short of 90% after that does not fail the phase. Say so on the first line of the file.

## `harness/trace-coverage.md`

```markdown
Real coverage: 63/64 (98.4%); 58/64 without event-only actions

## Actions

| Action | Status | Driven and observed by | Reason if not covered |
|--------|--------|------------------------|-----------------------|
| HandleAppendEntries | covered | Three real nodes, real RPC; state read under the node lock (`traces/replication.ndjson`) | |
| HandleTick | event only | Real timer callback; writes only `tickHistory` | |
| PowerLoss | not covered | | Tried `kill -9`: the page cache survives, so an unsynced write is never lost. Needs a block-device fault layer this environment lacks |
| DropMessage | excluded | | Behavior of the network; no code counterpart |

## Unobservable Fields

| Field | Why it has no code counterpart |
|-------|--------------------------------|
| `tickHistory` | Model-only record used by an invariant |

## Bug-Relevant Paths

| Scenario or ledger row | Trace that reaches the trigger path | Reason if none |
|------------------------|-------------------------------------|----------------|
| Scenario 2 | `traces/crash_between_term_and_vote.ndjson` | |
| D-7 | | Needs two leaders in one term, which the code never produces |
```

- **First line**: `Real coverage: <covered>/<denominator> (<percent>%)`. Append `; <n>/<denominator> without event-only actions` when there are any, and ` - below the 90% target` when it applies. Specular prints this line and shows it in the run's output index.
- **Status**: `covered`, `event only`, `not covered`, or `excluded` (outside the denominator).
- Keep the script or command that produced the counts in `harness/`, so the numbers can be recomputed whenever the traces or the spec change.

When no trace can be collected at all, write `Real coverage: 0/<denominator> (0%) - below the 90% target` and the reason.
__SPECULAR_FILE_END__
cat > 'skills/harness-generation/references/trace-module-patterns.md' <<'__SPECULAR_FILE_END__'
# Trace Module Patterns

Language-specific patterns for the trace emission library. Adapt to your target system.

**Important**: The pattern you use depends on the system category. See `guide.md` Step 0 for classification.

---

## Category A: Distributed / Message-Passing Systems (Standard Pattern)

### Common Pattern

Every trace module needs:
1. **Global writer** — initialized once, thread-safe (mutex-protected)
2. **Server mapping** — implementation node IDs → TLA+ names (s1, s2, s3)
3. **Emit function** — writes one NDJSON line per call, **must include `"tag": "trace"`** in the outer envelope
4. **NDJSON output** — one JSON object per line, flushed immediately

Every emitted line must follow this envelope:

```json
{"tag": "trace", "ts": "<real_timestamp>", "event": {"name": "ActionName", "nid": "s1", "state": {...}, "msg": {...}}}
```

`tag` is mandatory — Trace.tla filters on it. Lines without `"tag": "trace"` are silently ignored.

### Examples by Language

Built-in examples are in `skills/harness-generation/examples/`. For additional examples in other languages, see the [Specular case-studies repository](https://github.com/specular-org/specula-case-studies).

| Language | Case Study | Built-in Example | Key Files |
|----------|-----------|-----------------|-----------|
| Go | cometbft | `../examples/cometbft/` | run.sh, preprocess_trace.py, INSTRUMENTATION.md |
| Rust | aptosbft | (in case-studies repo) | trace module + test scenario + apply.sh + run.sh |
| C++ | braft | (in case-studies repo) | instrumented in artifact source |

**Start by reading the example closest to your target language**, then adapt the pattern to your system.

---

## Category B: Concurrent / Lock-Free Systems (Timebox Pattern)

### Common Pattern

Every trace module needs:
1. **Per-thread writer** — thread-local file handle, zero contention
2. **rdtsc timestamps** — record `[start, end]` interval around each operation
3. **Emit function** — writes one NDJSON line to the thread-local file, **must include `"tag": "trace"`**
4. **State capture outside interval** — read state after `end` timestamp to keep interval tight

Every emitted line must follow this envelope:

```json
{"tag": "trace", "event": "ActionName", "tid": 0, "start": 1000, "end": 1050, "state": {...}, "args": {...}}
```

### Instrumentation Pattern

```
t_start = rdtsc()
result = do_operation(args)       // the actual operation
t_end = rdtsc()
state = capture_state()           // AFTER end — does not widen interval
emit(event_name, tid, t_start, t_end, state, args)
```

### Examples by Language

Built-in examples are in `skills/harness-generation/examples/`. For additional examples, see the [Specular case-studies repository](https://github.com/specular-org/specula-case-studies).

| Language | Case Study | Built-in Example | Key Files |
|----------|-----------|-----------------|-----------|
| C | DPDK rte_ring | `../examples/dpdk-ring/` | rte_ring_tla_trace.h (header-only, `#ifdef` guarded), test_ring_trace.c, run.sh |
| C | libomp | (in case-studies repo) | header with preprocessor script |
| Rust | arc-swap | (in case-studies repo) | thread-local suppress flag pattern |

### Post-Processing Required

Category B traces require a merge step before validation:
1. Merge per-thread files into one JSON with per-thread arrays
2. Compress timestamps to dense integers
3. See `concurrent-timebox-guide.md` Step 4 for the preprocessor script

### Key Differences from Category A

| Aspect | Category A | Category B |
|--------|-----------|-----------|
| Writer | `Mutex<File>` or `pthread_mutex_t` + `FILE*` | `thread_local FILE*` (no mutex) |
| Timestamp | `clock_gettime` / `monotonic_time_ms` | `rdtsc` with `mfence` |
| Format | Single timestamp `ts` | Interval `start` + `end` |
| Trace.tla | `TraceLog[l]`, linear matching | `traces[tid][pc[tid]]`, `ViablePIDs` partial order |
| Post-processing | Optional (ID remapping) | Required (merge + compress) |

**See `concurrent-timebox-guide.md` for the full methodology, Trace.tla template, and search space control techniques.**
__SPECULAR_FILE_END__
cat > 'skills/incremental-modeling/SKILL.md' <<'__SPECULAR_FILE_END__'
---
name: incremental-modeling
description: "Incrementally evolve and verify an existing Specular TLA+ suite for a new source revision. Use when an Agent has a prior Specular run plus old and new source, and must decide whether the model changes, update the reference/MC/Trace suite, generate Update.tla, reuse and rebase the prior trace harness for update-focused validation, model-check changed/unchanged interactions, and hand real counterexamples to bug reproduction."
---

Read `guide.md` for the full incremental workflow and its current stage boundaries.
__SPECULAR_FILE_END__
cat > 'skills/incremental-modeling/guide.md' <<'__SPECULAR_FILE_END__'
# Incremental Modeling Workflow

Treat the prior Specular run as semantic evidence and the new source as the implementation to verify. Keep one complete current reference suite, reuse proven CI assets, and focus new validation effort on the update and its interactions with unchanged behavior.

When a candidate defect appears, follow [Persistent Findings](../bug-confirmation/references/persistent-findings.md) for a lightweight history match before deeper analysis or reproduction.

The workflow has four parts under `references/`: `generation/`, `validation/`, `model-checking/`, and `reproduction/`. Execute them in that order.

## Preserve Context Across Long CI Runs

Consider `request_context_compaction` when a coherent unit of analysis or repair has reached a stable stopping point, its essential state can be handed off briefly, and there has been substantive progress since the previous compaction. Do not wait for a full context window or compact at every stage by default. Do not interrupt an active derivation or counterexample diagnosis to compact; when repeated attempts make no progress, diagnose the stall rather than using compaction as a reset.

Before requesting it, update the actual artifacts and write a short `.context-control/ci-context.md` in the working directory. This is run-local working memory, not a reusable baseline result. Preserve current source/model identity, important modeling decisions and evidence paths, key failed approaches and their reasons, valid versus invalidated checks, unresolved counterexamples, pending work, and the next step. Remove repetitive exploration, not uncertain items: retain their unresolved or unverified status. Review that handoff yourself; do not replace it with a copied transcript or a rigid change contract.

Collect outstanding tool results before yielding; native terminal handles may not survive the pause. Keep durable commands/logs for any externally managed work. Call the tool with the handoff path and follow its yield instruction. This is an internal pause, not CI completion: do not finalize reports or emit the CI completion marker. The controller compacts and resumes the same native conversation.

After continuation, read the handoff first and reopen evidence as needed, not all historical logs. Keep unresolved or invalidated work pending. If the tool is absent, or compaction fails, continue the existing task without repeatedly requesting it. This optional CI capability does not apply to initialization or ordinary one-shot runs and does not change any verification or reproduction requirement below.

Timing guidance adapted from [SelfCompact](https://arxiv.org/html/2606.23525v2#S3).

## Inputs

Require:

- the old and new source revisions, or an exact diff plus both source trees;
- the prior `.specular-output/`, including its modeling brief, analysis report, specs, instrumentation mapping, traces, validation history, findings, and reproductions when present;
- a separate working copy for the new artifacts. Never overwrite the prior run.

If prior trace/model validation has unresolved errors, say so in the analysis and treat its conclusions as provisional. Retain its reported coverage limits, including budget-limited model checking.

Preserve correct system semantics rather than the old model's text. Prior validation provides evidence within its coverage; it does not make every old abstraction correct. Recheck the assumptions and state meanings on which the update depends, and actively repair implementation-backed inconsistencies within the modeling scope. Prioritize repairs needed for the update and its interactions; record independent issues for separate work. Chapter 2 defines the repair criteria.

## Reuse the Existing Specular Methods

Read and apply the relevant parts of the existing skills rather than restating them here:

- For evidence, Scenario construction, exclusions, category-specific reasoning, and modeling granularity, read and apply the installed Specular **code-analysis** skill. Follow its category routing when the update changes or stresses distributed/concurrent boundaries.
- For code-faithful base/MC/Trace/instrumentation edits, source annotations, action splitting, and cfg coverage, read and apply the installed Specular **spec-generation** skill. Read its referenced generation documents for every artifact type touched by the update.
- For reusing or modifying the prior harness and collecting fresh traces, read and apply only the relevant parts of the installed Specular **harness-generation** skill.
- For running and debugging trace validation, follow the installed Specular **tla-trace-workflow** skill. Use [Validation 3's category-specific completion evidence](references/validation/03-trace-validation-loop.md#completion-evidence) in place of generic template requirements that assume every trace needs a temporal completion property.
- For the trace/MC validation loop, follow the installed Specular **validation-workflow** skill with the incremental ordering and budgeted completion rules in Part 3.
- For counterexample confirmation and reproduction, follow the installed Specular **bug-confirmation** skill.

Do not rerun full-project archaeology by default. Reuse the old run and investigate history/issues only where the update introduces uncertainty, changes a known mechanism, or invalidates prior evidence.

## Decision Gate: Does the Model Need to Change?

Run Chapter 1 before making any semantic spec edit. It must end with exactly one disposition:

- `NO_MODEL_CHANGE`: the source update changes neither behavior nor correctness requirements at the modeling scope and granularity. Record the evidence and exclusion rationale. When no model repair is needed, skip Chapters 2–4 and run the no-change completion checks in Chapter 5.
- `MODEL_CHANGE_REQUIRED`: the update changes modeled behavior, assumptions/setup, atomicity, or correctness requirements. Continue through Chapters 2–5.

Do not create `Update.tla` merely to document a no-change decision. Do not proceed with reference edits while the disposition is still unresolved.

The disposition describes the source delta, not whether spec files changed. An existing model defect may require repair even with `NO_MODEL_CHANGE`; record that repair separately in the analysis and changelog without relabeling the source delta. Follow the affected generation and validation chapters for the repair. Reopen the disposition only if new evidence changes the assessment of the source delta.

## Part 1: Generation

First execute the decision chapter:

1. `references/generation/01-update-reconnaissance.md` — perform the short analysis needed to choose scope and modeling granularity.

Then branch:

- For `NO_MODEL_CHANGE` without a repair, execute only the no-change completion checks in `references/generation/05-completeness-review.md`. For a repair, apply Chapters 2, 3, and 5 and update existing checking views as needed; repair-only work can use ordinary MC configs without creating `Update.tla`.
- For `MODEL_CHANGE_REQUIRED`, execute the remaining chapters in order:

2. `references/generation/02-reference-model-generation.md` — draft the complete new reference suite.
3. `references/generation/03-update-focused-analysis.md` — use the explicit draft to derive deeper invariants, Scenarios, and interactions; revise the reference as needed.
4. `references/generation/04-update-model-generation.md` — generate `Update.tla` and focused/open checking configs without duplicating reference behavior.
5. `references/generation/05-completeness-review.md` — reread the source diff and close every affected spec surface.

When defining `EnvUpdate` or discharge obligations, also read `references/generation/modular-verification.md`.

Use one continuous reasoning process: analyze briefly, draft the reference update, analyze the now-explicit update interactions, revise the reference, generate `Update.tla`, and perform the completion pass. Do not turn these chapters into separate lossy handoffs or require a JSON change contract.

Do not state either disposition, even as a placeholder, before the Chapter 1 decision gate is complete.

## Semantic Ownership

- `base.tla`, `MC.tla`, and `Trace.tla` own the complete new-version behavior.
- `Update.tla` references the updated MC/reference Actions, selects interacting context, and defines update-specific properties and focused/open specs.
- Do not copy a changed Action body into `Update.tla`. Fix the reference Action and alias/wrap its MC form.
- Put assumptions, setup, variables, helpers, `Init`, `Next`, and action semantics directly in the reference suite.
- Keep unchanged properties in the reference. Put new or revised update properties in `Update.tla`; ensure stale replaced properties are not still enabled by old cfgs.

## Required Outputs

For `MODEL_CHANGE_REQUIRED`, produce:

- updated `modeling-brief.md` and `analysis-report.md` with evidence-backed update Scenarios;
- complete updated `spec/base.tla`, `base.cfg`, `MC.tla`, MC/hunt cfgs, `Trace.tla`, `Trace.cfg`, `instrumentation-spec.md`, and `brief-coverage.md`;
- `spec/Update.tla` plus the update-specific cfgs needed for full-property, concrete-focused, open-focused, and discharge checking;
- three-way source comments connecting changed code, changed reference locations, and the corresponding `Update.tla` focus.

For `NO_MODEL_CHANGE`, record the evidence and modeling-scope rationale in the existing analysis/brief. Preserve semantic artifacts unless an implementation-backed repair is needed; document and validate any repair through the same loop. Do not generate an empty `Update.tla`.

## Part 2: Validation

Run the validation chapters in order:

1. `references/validation/01-reuse-prior-harness.md` — rebase the prior CI harness onto the new source with the smallest evidence-backed changes.
2. `references/validation/02-update-focused-scenarios.md` — rerun prior scenarios and add focused traces for affected Actions and high-risk interactions.
3. `references/validation/03-trace-validation-loop.md` — debug with local feedback and related repair batches, revisiting generation when evidence changes the model.
4. `references/validation/04-validation-completeness.md` — verify harness provenance, update coverage, trace quality, and regression closure.

`NO_MODEL_CHANGE` still enters validation: run the reused harness against the new implementation and validate fresh traces against the current reference. A mismatch may expose either a missed source change or an existing model defect; distinguish them using both revisions. Semantic repairs require renewed validation and applicable model checking even when the source disposition remains `NO_MODEL_CHANGE`.

For repair-only work, apply the validation coverage requirements to the repaired Actions and their interactions identified in the analysis, whether or not `Update.tla` is used.

## Part 3: Model Checking

Read `references/model-checking/01-update-focused-checking.md`. It reuses the installed Specular validation loop, TLC operation, BFS/simulation strategy, and counterexample classification, while defining the incremental full/focused/open/discharge order and validation back-edge. Its budgeted completion rules take precedence over convergence/completion wording in the referenced skills for this incremental workflow; state-space exhaustion is not required.

## Part 4: Reproduction

After Part 3, submit new MC and code-review candidates through `references/reproduction/01-confirm-counterexample.md`. Reuse applicable persistent findings first. The controller runs the one-shot confirmation workflow and resumes this conversation with its results; the installed Specular **bug-confirmation** skill owns investigation, reproduction, verdicts, and repair requests.

## Readiness and Final Reporting

Keep required stage evidence current. Before final reporting, briefly check readiness against the applicable completion rules in Parts 1–4 and the current artifacts; no separate checklist is needed.

If work remains, continue it. If blocked or interrupted, save a brief handoff instead of a final report. On resume, continue from saved progress and any partial report; recheck evidence invalidated by later changes.

Once ready, follow the output contract in the CI task. New runs use [the final-result format](references/final-result.md): write one `spec/final-result.json`, then run `specular ci-result --work=<output-directory>`. The command generates the reports, CI verdict, and persistent findings through the existing issue store. It does not advance the current model. Correct any reported errors before finishing; interrupted runs can be resumed manually.

This final file replaces the separate confirmation report, severity table, summary fragment, CI report/verdict, and persistence proposals for incremental CI. Keep investigation notes, reproductions, and validation evidence in their existing files and reference them. Do not rewrite generated reports. Resource summaries and cost calculation remain tool-owned. Retained runs whose task requests the legacy reports keep that output contract, including the existing Persistent Findings record/reuse commands.

### CI Verdict

Include every finding investigated in this run and every prior unresolved bug or warning, with unique, stable IDs. Use an empty findings list only when both are empty. Reuse retains the original status and evidence limits; it is not a fresh reproduction.

`REPRODUCED` and `ENV_LIMITED` fail CI, regardless of novelty, severity, or update attribution. `MASKED` produces a nonblocking warning. `FALSE POSITIVE` and `DROPPED` retain the main skill's meanings. Use `FIXED` for a prior defect whose repair is supported by current source analysis and a fresh reproduction/control attempt; explain why the previous trigger no longer harms. `FALSE POSITIVE`, `DROPPED`, and `FIXED` are nonblocking. Complete pending repairs and confirmation before final reporting.

Store new `NEEDS MORE INFO` and `DEFERRED` findings as nonblocking information in `ci-verdict.json`; they cannot clear an established unresolved defect. A remaining `PENDING REPAIR` means the workflow has not converged and fails CI.

After completing the workflow, emit the completion marker. The controller publishes the model and computes the CI verdict from the recorded dispositions.

## Current Stop Boundary

Generation may run syntax and static configuration preflights only. Validation may build the reused harness, collect/replay traces, and run bounded local semantic diagnostics as described in Validation 3. Model-checking campaigns begin only after the initial validation gate; subsequent repairs use the local-feedback loop and final regression gate. Reproduction handles findings handed off for current confirmation.
__SPECULAR_FILE_END__
cat > 'skills/incremental-modeling/references/final-result.md' <<'__SPECULAR_FILE_END__'
# Final Incremental Result

Write `spec/final-result.json` in the working output directory. Keep narrative fields short and plain text; detailed reasoning belongs in the linked evidence. Use the run ID provided by the task.

```json
{
  "version": 1,
  "run_id": "<current-run-id>",
  "summary": "Updated the model and harness; the admission defect remains present.",
  "validation_limits": ["The bounded model-checking campaign did not exhaust its queue."],
  "findings": [
    {
      "id": "CR-3",
      "title": "Configuration admission released before application",
      "status": "REPRODUCED",
      "source": "code-review",
      "cause": "Advance moves the admission cursor before membership application.",
      "trigger": "Advance the first entry, then propose a second before applying the first.",
      "consequence": "A second membership change commits before the first takes effect.",
      "severity": "High",
      "evidence": ["spec/confirmation-CR-3.md"],
      "persistence": {
        "sites": ["raft.go:advance"],
        "premises": ["The caller contract permits acknowledgement before membership application."],
        "dependencies": [{"root": "source", "path": "raft.go"}]
      }
    }
  ]
}
```

For a current confirmation, `id`, `title`, `status`, `source`, `cause`, `trigger`, `consequence`, and `evidence` are required. `source` is `model-checking` only for an actual model-checking counterexample; otherwise use `code-review`. Use the final confirmation status, including any completed debate or repair. New findings need unused IDs; reanalysis of the same historical issue keeps its ID. `FIXED` and other dispositions use the same fields and cite the evidence supporting that conclusion.

Evidence paths must identify existing nonempty files under `spec/`, `harness/`, or `traces/`, or top-level Markdown files. Do not cite the generated final reports as their own confirmation evidence. Keep reproduction commands, observed outcomes, and source identity in the evidence. `severity` is optional (`Critical`, `High`, `Medium`, or `Low`); omission is shown as unassessed, never inferred by the renderer.

`persistence` is optional. For automatic reuse, supply the applicable `premises` and relevant `dependencies` using the existing [Persistent Findings selectors](../../bug-confirmation/references/persistent-findings.md). Optional `sites`, `actions`, and `invariants` help matching; model-linked findings also need model dependencies. The tool computes hashes, source identity, and the historical-record revision binding. Missing or invalid reuse metadata leaves the current conclusion intact and marks the record **not automatically reusable**.

To reuse a historical conclusion instead of confirming it again, use a short entry:

```json
{"id": "CR-3", "reuse": "Same mechanism and consequence; the caller contract and reachability premises still apply."}
```

The command checks the historical record and dependencies and generates the reuse receipt. Do not copy the original conclusion into this entry or relabel it as a current reproduction. A failed applicability check requires targeted reanalysis; it does not silently reuse stale evidence. Optional `severity` can be carried from a supported prior classification.

Include every prior unresolved finding, even if no new defect was found. Use `"findings": []` only when there are no new or prior unresolved findings. An omitted prior defect is not considered fixed.

Generate and validate the final outputs:

```bash
specular ci-result --work=/path/to/current/.specular-output
```

This creates `ci-report.md`, `confirmed-bugs.md`, `bug-severity.md`, `.summary-findings.md`, `ci-verdict.json`, and the existing persistent records. Generated files are overwritten on each invocation; edit only the final result and its evidence. The command returns success even when the valid CI verdict is FAIL. Core input errors return failure with a correction message. After an interruption, use the normal manual resume; no automatic correction loop is added.
__SPECULAR_FILE_END__
cat > 'skills/incremental-modeling/references/generation/01-update-reconnaissance.md' <<'__SPECULAR_FILE_END__'
# Chapter 1: Update Reconnaissance

Use the existing `code-analysis` methodology selectively. The old run already contains system reconnaissance, history, scope, and Scenarios; this pass determines what the new revision invalidates or introduces before editing TLA+.

## 1. Establish Exact Inputs

- Identify the old and new source revisions exactly.
- Read the complete diff, then read every changed function in both revisions with its callers, callees, tests, and downstream consumers.
- Read the old `modeling-brief.md`, `analysis-report.md`, base/MC/Trace specs, validation changelog, findings, confirmed dispositions, reproductions, and repair history relevant to the changed mechanism.
- Preserve the old system category unless the update changes the concurrency or communication architecture. If it does, reapply the category routing from the installed Specular **code-analysis** skill.

Do not infer protocol importance from diff size. A one-line guard can be model-critical; a large refactor can be outside the current abstraction.

## 2. Decide Scope and Granularity

Before editing TLA+, determine:

- the implementation behavior before and after the update;
- whether that behavior is inside the old modeling scope and at the old abstraction granularity;
- the state, messages, assumptions, setup, atomicity boundaries, and externally visible consequences directly changed;
- prior Scenarios/findings whose mechanism, reachability, mask, or consequence may have changed;
- likely reference surfaces to revisit, without treating the first matches as a complete list.

Project every changed behavioral branch onto the existing model vocabulary. Excluding an internal mechanism, phase, state, or discriminator excludes its representation, not its effects on variables, messages, Actions, or properties already present in the reference. When a hidden discriminator selects different visible effects, preserve the concrete effects' nondeterministic union unless distinguishing the hidden state is necessary for correctness.

Check that the reused abstraction still expresses the relevant implementation behavior. An unchanged code path can become important to a new interaction, and an old simplification can already be wrong. Treat the existing vocabulary as a starting point: when evidence requires a different representation or action boundary within the modeling scope, explain the reason and revise it through Chapter 2.

For `NO_MODEL_CHANGE`, show that the old and new projected post-state sets are equal for every changed behavioral branch. A difference in any existing modeled state, message, enablement condition, atomicity boundary, or promised property requires `MODEL_CHANGE_REQUIRED`, even when the concrete cause is otherwise excluded.

Choose one disposition:

- `NO_MODEL_CHANGE`: neither modeled behavior nor modeled correctness requirements change;
- `MODEL_CHANGE_REQUIRED`: update the complete reference suite and generate `Update.tla`.

Do not emit either label as an interim placeholder. Choose once the projection and call-path checks are complete.

For `NO_MODEL_CHANGE`, verify the conclusion against the scope and all changed call paths. Record why every projected result is unchanged. Separately record any discovered defect in the old model; its repair does not make the source delta model-relevant. Follow the repair route in [the workflow guide](../../guide.md).

## 3. Prepare the First Reference Draft

For `MODEL_CHANGE_REQUIRED`, update the existing analysis artifacts just enough to guide the first model draft:

- state the changed mechanism and evidence;
- identify the intended model granularity;
- identify obvious declarations/Actions/setup that must change;
- list old Scenarios whose assumptions need rechecking;
- preserve explicit exclusions.

Do not attempt to finish all invariants and interaction Scenarios before modeling. Chapter 2 makes the changed state and action boundaries explicit; Chapter 3 then performs the deeper update-focused analysis.
__SPECULAR_FILE_END__
cat > 'skills/incremental-modeling/references/generation/02-reference-model-generation.md' <<'__SPECULAR_FILE_END__'
# Chapter 2: Generate the Complete New Reference Suite

Read and follow the installed Specular **spec-generation** skill for all touched artifacts. Start from the prior suite and revise it into the complete semantic model of the new source revision, correcting implementation-backed inconsistencies in the relevant old abstraction as needed.

## 1. Keep One Behavioral Source of Truth

Put every change that determines how the new implementation behaves into the reference suite:

- constants, variable declarations, message/record shape, and state representation;
- module assumptions, setup, environment constraints, and fault semantics;
- helpers/operators and every affected caller;
- `Init`, `Next`, action guards/effects, atomicity, persistence, and recovery;
- MC wrappers/counters/constraints/configs;
- Trace wrappers, post-state checks, silent actions, and instrumentation fields.

Do not defer difficult semantics to `Update.tla`. `Update.tla` is a checking lens over this completed model.

## 2. Update in Dependency Order

Work in this order, revisiting earlier steps whenever later reasoning reveals a gap:

1. declarations, type/structural predicates, constants, assumptions, and variable groups;
2. `Init` and setup/recovery initialization;
3. changed helpers and all semantic callers;
4. changed Actions and every parallel/special/general code path implementing the same mechanism;
5. old Actions that initialize, preserve, or consume changed state, or whose applicability and effects need reconsideration in new/refined states;
6. `Next`, reachability, fairness, and common properties;
7. MC wrappers, counters, constraints, standard cfg, and Scenario hunt cfgs;
8. Trace event wrappers, `ValidatePostState`, silent transitions, and instrumentation mapping;
9. brief coverage audit and source annotations.

Use the existing source-faithfulness rules: model the implementation rather than the intended paper algorithm; preserve real atomicity boundaries; split actions where code paths or interleaving windows diverge.

Preserve old behavior whose abstraction remains valid. Every semantic edit needs evidence from the source change, its interactions, an existing model/implementation mismatch, or a justified property correction. Do not preserve a known modeling defect solely because the corresponding code is unchanged. Prioritize defects affecting the update or its verification; record independent defects for separate work.

Reuse the meaning of an abstraction, not just its assignments or guards. Check that the relevant action preconditions and state meanings remain consistent through production, consumption, and recovery. An unchanged concrete field need not mean an unchanged abstract value. Adjust variables or action boundaries when necessary to preserve that meaning, then update all dependent reference, MC, Trace, and Update definitions. Choose a semantically sufficient repair; changed line count and reuse of the original representation are not correctness criteria. Keep intentional abstractions explicit and appropriate to the properties being checked.

## 3. Property Placement

- Keep unchanged reference properties and continue checking them.
- Remove stale cfg enablement for a property whose old definition no longer represents the new version.
- Put new or revised update-specific properties in `Update.tla` during Chapter 4.
- Keep general structural/type properties needed to validate the complete reference in the reference suite.

Never weaken a still-promised property merely because the new model violates it. Record the violation candidate for later validation; at generation time, make the model faithful and the property evidence-based.

## 4. Preserve Three-Way Traceability

At each changed reference location, add a concise comment after the corresponding `Update.tla` name is known:

```tla
\* UPDATE-MAP
\* code: src/path/file.ext:<line-range-or-symbol>
\* update: Update!<focus-operator>
```

Retain the normal Specular `file:line` source annotations inside changed logic blocks. The mapping comment supplements them; it does not replace source-faithful annotations.

For assumptions, setup, variables, or helpers that are not redefined in `Update.tla`, point to the `Update.tla` section that explains their effect on Affected Actions, Interaction Actions, or update properties.

## 5. Generation Preflight

Before Chapter 3:

- validate the syntax of every changed TLA+ module;
- inspect actual cfg names and enabled properties rather than relying on intent;
- ensure every declared variable is initialized and constrained by every applicable Action;
- ensure new/replaced Actions are reachable from the selected `Next` relation;
- ensure Trace/instrumentation field names and trigger points agree.

If `instrumentation-spec.md` declares an update identity or post-state field mandatory, the corresponding Trace wrapper must require and validate it. Do not make a required field optional merely because the old harness has not yet been rebased; Part 2 updates the harness.

Use SANY, variable-assignment checks, and static cfg/operator resolution. Do not launch BFS, simulation, trace replay, or even shallow TLC exploration as a generation preflight. Part 2 and Part 3 own executable validation.
__SPECULAR_FILE_END__
cat > 'skills/incremental-modeling/references/generation/03-update-focused-analysis.md' <<'__SPECULAR_FILE_END__'
# Chapter 3: Update-Focused Deep Analysis

Perform this analysis after Chapter 2 has produced a code-faithful first draft of the new reference suite. Use the explicit changed state, Actions, assumptions, and atomicity boundaries to find interactions and properties that were not obvious from the source diff alone.

## 1. Trace the Changed Behavior Through the Old System

Ask:

- Which unchanged Actions establish each changed Action's preconditions?
- Which unchanged Actions read, overwrite, persist, send, retry, cancel, or recover the changed result?
- What happens with in-flight old messages, requests, or tasks across the changed path?
- Which faults or interleavings cross a changed atomicity boundary?
- Did the code update the same mechanism at every special/general call site and branch?
- Which old assumptions, masks, and environment constraints still hold?

Use the Category A/B analysis patterns from the installed Specular **code-analysis** skill for the changed mechanism. Do not apply an unrelated generic fault checklist.

## 2. Derive Update Scenarios

Group Scenarios by mechanism and interaction, not by changed file. Prioritize paths of these forms when supported by the code:

```text
old producer -> changed Action -> old consumer
old context -> changed Action -> crash/recovery
old Action -> changed Action -> old Action
changed Action -> changed Action
changed Action -> retry/timeout/configuration change
```

Each Scenario must identify real code paths, the model Actions needed to exercise them, the uncertainty to resolve, and a plausible correctness consequence.

Derive expectations from implementation behavior and system guarantees, then use them to challenge the draft. Guarantees, expected failures, and assumptions are also stated in comments, tests, documentation, and the change's own description and discussion, not only in code. Include relevant boundaries where a behavior must be rejected, delayed, or become ineffective, as well as paths where it should occur. Recheck reused assumptions when a Scenario depends on them; a path admitted by the model is not by itself evidence of implementation reachability.

Use [Chapter 5's two-way behavioral review](05-completeness-review.md#2-close-the-reference-semantics) to look for missing implementation paths and unsupported model paths. Turn consequential uncertainties into Scenarios for later trace validation or model checking, with expected outcomes justified from the source rather than the draft's assignments. A successful trace replay shows that observed behavior is admitted; it does not rule out extra model behavior. Check that the selected properties can expose wrong interactions, rather than relying only on properties that restate the draft's assumptions.

## 3. Derive Properties

Classify properties as:

- preserved old properties whose justification must be rechecked;
- revised properties such as `Inv_new` when the system's guarantee changed or evidence shows the old formulation was incorrect;
- newly introduced safety/liveness properties;
- interaction properties that observe the changed behavior through an old consumer;
- structural properties needed to keep focused checking meaningful.

Do not weaken a still-promised property merely because the draft violates it. The later validation phase decides whether a violation is a model issue, property issue, or implementation bug.

## 4. Reuse Finding Lineage

For relevant prior findings, re-read the evidence rather than only the status label:

- `REPRODUCED`: can the mechanism regress or move to a sibling path?
- `MASKED`: did the update weaken/remove the mask?
- `ENV_LIMITED`: did the trigger become executable here?
- `FALSE POSITIVE` or repaired: did the reachability/property premise change?

Use closed historical bugs as mechanism evidence, not as a goal to rediscover unchanged.

## 5. Revise the Reference and Analysis

Update the reference suite whenever this analysis reveals missing state, callers, atomicity, Trace fields, MC wrappers, or setup. Update the modeling brief/report with the final evidence-backed Scenarios, modeling recommendations, exclusions, and proposed properties.

Repeat Chapters 2 and 3 until the reference expresses the analyzed behavior cleanly enough to generate `Update.tla` without duplicating semantics.
__SPECULAR_FILE_END__
cat > 'skills/incremental-modeling/references/generation/04-update-model-generation.md' <<'__SPECULAR_FILE_END__'
# Chapter 4: Generate `Update.tla`

Build one update-focused model-checking view over the completed reference/MC suite. Do not duplicate changed implementation semantics.

## 1. Module Role

Prefer:

```tla
---- MODULE Update ----
EXTENDS MC
```

Use the exact module names and MC variable groups in the target suite. If the existing MC module cannot be extended cleanly, make the smallest target-specific adjustment while keeping reference behavior single-owned.

## 2. Affected Actions

Alias or wrap the MC forms of every directly changed reference Action:

```tla
AffectedActions ==
    \/ \E i \in Server : MCHandleVote(i)
    \/ \E i \in Server : MCApplyConfigChange(i)
```

Use MC wrappers when they own counters or framing state. Do not call a base Action directly and leave MC variables unconstrained. Do not copy the Action body into `Update.tla`.

## 3. Interaction Actions

Add concrete unchanged Actions that are important to the update Scenario because they:

- establish an affected Action's precondition;
- read, overwrite, persist, send, retry, cancel, or recover its result;
- cross a changed atomicity/fault boundary;
- expose a consumer-visible consequence.

Prefer concrete Actions for high-risk interactions that deserve deep schedule exploration.

## 4. Update-Visible State and Environment

Identify the variables necessary to state the update properties and interaction boundary. When relevant reference Actions are omitted from the concrete focused model, read `modular-verification.md` and define an evidence-based `EnvUpdate` summarizing their tolerated effects:

```tla
OpenUpdateNext ==
    \/ AffectedActions
    \/ InteractionActions
    \/ EnvUpdate
```

Define discharge obligations showing that omitted real context Actions satisfy `EnvUpdate`, with correct frame conditions. Do not use an unconstrained environment to make the local property vacuous.

## 5. Update-Specific Properties

Define:

- revised correctness properties such as `Inv_new`;
- properties introduced by the update;
- properties about changed/unchanged Action interaction;
- targeted structural or temporal properties justified by update Scenarios.

Every property must cite its Scenario and source/reference evidence. Later validation must check it against full `MCNext`; an open focused property additionally requires discharge checking.

## 6. Focused Specs and Configs

Provide separate entry points/configs for:

- update properties over full `MCNext`;
- concrete focused `AffectedActions \/ InteractionActions`;
- open focused behavior including `EnvUpdate` when used;
- discharge obligations for omitted context Actions;
- Scenario-specific BFS and simulation settings to be used in later validation.

At generation time, ensure each cfg names existing spec/property operators and that every update property is enabled somewhere. Do not run the later exhaustive/simulation campaign in this chapter.

## 7. Reverse Mapping

At each focus definition, point back to reference and source:

```tla
\* reference: base!HandleVote
\* code: src/path/file.ext:<line-range-or-symbol>
```

For assumption/setup/variable/helper changes represented only in reference, add a concise comment explaining how that change alters the selected Actions, environment, or properties.
__SPECULAR_FILE_END__
cat > 'skills/incremental-modeling/references/generation/05-completeness-review.md' <<'__SPECULAR_FILE_END__'
# Chapter 5: Generation Completeness Review

This is a semantic reread, not a request to emit a dependency graph, checklist artifact, or JSON contract. Assume the Agent can reason directly over the source and TLA+; use these prompts to prevent premature completion.

## 1. Reread the Original Diff

After all generation edits, reread the complete old/new source diff and the changed functions in context. For each semantic change, ask where else the same condition, value, state, message, assumption, or atomicity boundary participates.

Do not equate one code hunk with one spec edit. Do not stop after changing the first matching Action.

Also inspect the final spec diff against the prior suite. Apply Chapter 2's repair criteria: every semantic edit needs an implementation or property justification. Record source-driven updates and repairs of old model defects separately. Remove unsupported behavior changes while retaining justified repairs, even where the source code is unchanged.

## 2. Close the Reference Semantics

Completeness means both expressing the new behavior and keeping old behavior valid in new or refined contexts. Review in both directions:

- **Source to model:** follow the operation from its entry through the changed code to its observable result. Check semantically distinct caller contexts, including surrounding guards and side effects, before generalizing a local conclusion to the whole operation.
- **Model to source:** in states introduced or affected by the update, inspect the alternatives enabled by the complete `Next`. Can an old Action bypass, interrupt, or complete the new path in a way the implementation cannot? Include Actions that affect shared control state or enablement without mentioning new variables. Adding a more specific Action does not override an older one.

Try to construct a distinguishing execution: a legal implementation path the model cannot represent, or a model path unsupported by the implementation. Before calling it a defect, account for the chosen scope, atomicity, and intentional abstraction; different step counts or representations alone are not errors. Use concrete mismatches to guide repairs and later checks, not as a reason to expand every model or disable every overlapping Action.

Verify all relevant surfaces directly in the actual files:

- constants, declarations, record/message fields, variable groups, assumptions, and type predicates;
- `Init`, restore/setup paths, and every required initial value;
- every helper caller and every special/general call site implementing the mechanism;
- every Action that reads, writes, preserves, sends, persists, retries, or recovers affected state;
- real atomicity/interleaving boundaries;
- `Next`, fairness, Action reachability, and removal of stale alternatives;
- preserved and structural properties;
- MC wrappers, counters, constraints, enabled cfg entries, and Scenario hunt coverage;
- Trace wrappers, post-state checks, silent actions, event fields, capture timing, and instrumentation mapping.
- equality of old/new projected post-state sets for every branch classified `NO_MODEL_CHANGE`;
- agreement between mandatory instrumentation fields and non-vacuous Trace checks.

Recheck the assumptions behind reused Actions and state representations, including why each affected behavior is enabled and what later consumers infer from its results. Consistent definitions across the suite are necessary, but their shared interpretation must also agree with the implementation. Record any intentional abstraction and its limits rather than treating agreement among generated artifacts as independent confirmation.

If the review exposes a missing edit, revise the reference and repeat the affected checks. A syntactically valid partial update is not complete.

## 3. Close the Update Focus

When `Update.tla` is used, verify:

- every directly changed reference Action is represented in `AffectedActions`;
- every high-risk producer/consumer/fault interaction identified by analysis is concrete in `InteractionActions`;
- every other reference Action capable of changing update-visible state or enablement is either concrete or covered by `EnvUpdate`;
- all generated properties are evidence-backed and enabled by a real cfg;
- discharge obligations name real omitted Actions and include correct frame conditions;
- source, reference, and `Update.tla` mappings are bidirectional and point to existing definitions;
- focused specs do not claim to replace full reference validation.

## 4. Reconcile Analysis and Artifacts

Reopen the updated modeling brief and analysis report. Ensure every selected update Scenario has corresponding model state/actions/properties/configs, and every excluded behavior has an explicit scope rationale. Remove stale recommendations that the final model no longer follows.

## 5. Stop Conditions

These conditions complete the current Generation pass. On a repair back-edge, recheck the affected artifacts and return to the calling Validation/Model Checking loop; prior execution of those phases does not prevent this handoff.

For `MODEL_CHANGE_REQUIRED`, finish only when:

- the complete reference suite is updated and syntax/config preflights pass;
- `Update.tla` and its required cfgs exist and reference real MC/base definitions;
- the completeness reread found no unresolved semantic gap;
- executable checks within this Generation pass were limited to syntax and static configuration preflights; trace validation, TLC campaigns, and reproduction remain owned by their respective phases.

For `NO_MODEL_CHANGE`, finish only when:

- evidence shows the source update leaves modeled behavior and correctness requirements unchanged at the chosen granularity;
- every changed branch has equal old/new post-state sets after projection onto the existing model vocabulary;
- semantic spec artifacts remain unchanged, or every model repair is separately justified and the affected generation checks above pass;
- no empty or documentary `Update.tla` was created;
- the rationale is recorded in the existing brief/report for later validation.

Repair-only work proceeds through validation and applicable model checking; a no-change source disposition does not waive those checks for modified semantic artifacts.
__SPECULAR_FILE_END__
cat > 'skills/incremental-modeling/references/generation/modular-verification.md' <<'__SPECULAR_FILE_END__'
# Open Update Specs and Discharge Checking

Read this chapter when a focused `Update.tla` omits reference Actions that can affect update-visible state or changed Action enablement.

## Sources

- Murat Demirbas, [Composition and Modular Verification of TLA+ specs](https://muratbuffalo.blogspot.com/2026/08/composition-and-modular-verification-of.html).
- [Producer/consumer TLA+ and TLAPS artifact](https://github.com/muratdem/modularTLA/tree/main/producer-consumer-modular).

## Why It Matters Here

Do not conjoin `Update.tla` as a second closed behavior model with the reference. Closed specs that both write shared state can overconstrain each other. In Incremental Specular, reference Actions remain the sole behavior definitions; `Update.tla` selects them and optionally gives omitted context an explicit environment/rely action.

## Open Update Pattern

```tla
OpenUpdateNext ==
    \/ AffectedActions
    \/ InteractionActions
    \/ EnvUpdate
```

- Keep high-risk interactions concrete.
- Let `EnvUpdate` describe only the remaining context effects relevant to update properties.
- State explicitly which update-visible variables the environment may change and which it must preserve.
- Avoid both extremes: an environment so strong that it excludes legal context, or so weak that properties become meaningless.

## Discharge Obligations

Check that every omitted real context Action is accepted by the rely:

```tla
DischargeContext ==
    []((OmittedContextActions /\ Frame) => EnvUpdate)
```

Include frame conditions for private/MC variables. If discharge fails, investigate whether:

- the context Action should be included concretely;
- `EnvUpdate` is too strong or otherwise wrong;
- a type-correct but unreachable state needs an already-established local invariant;
- the reference model or update property is incorrect.

Do not invent an assumption solely to silence a discharge counterexample.

## Later Validation Contract

The generation phase only creates these operators/configs. Later validation must run:

1. update properties over full `MCNext`;
2. concrete focused checking;
3. open focused checking;
4. discharge checking;
5. full checks on the stabilized repaired suite under the [model-checking repair loop and final-check rules](../model-checking/01-update-focused-checking.md#counterexamples-and-back-edges), not after each individual edit.

Focused checking never replaces full reference validation. When `EnvUpdate` is used, discharge is additional, not an alternative to full `MCNext`.

## Chaos Universe and TLAPS

A chaos/type universe can check single-step implications over all type-correct state pairs without constructing full reachability. Expect unreachable counterexamples; strengthen only with local invariants already established in the complete reference.

Use TLC first. Consider writing discharge lemmas and checking them with TLAPS only after real cases show that finite bounds or state-space cost limit the TLC checks. Safety action relies fit this pattern; do not assume it directly handles liveness relies.

Do not decompose the entire existing reference into open components. This method is a focused completeness guard around `Update.tla`, not a replacement architecture for Specular.
__SPECULAR_FILE_END__
cat > 'skills/incremental-modeling/references/model-checking/01-update-focused-checking.md' <<'__SPECULAR_FILE_END__'
# Update-Focused Model Checking

Use the installed Specular **validation-workflow** skill for the trace/MC repair loop and the installed **tla-checking-workflow** skill for TLC execution, counterexample analysis, classification, and fixes. Reuse their one-shot checking methods with the budgeted completion rules below.

## Entry Gate

Enter the campaign phase only after the complete fresh new-version trace suite passes. Apply the no-change reuse rule below before starting new campaigns; otherwise first run the standard `MC.cfg` round from the main validation workflow. Subsequent repairs follow [Validation 3's local-feedback loop](../validation/03-trace-validation-loop.md#3-repair-with-local-feedback), not full trace replay after every edit.

For `NO_MODEL_CHANGE`, when semantic artifacts are unchanged, fresh trace validation passes, and applicable prior model-checking evidence is available, retain that evidence and stop. If the reference was repaired or prior evidence is insufficient, run the main validation/checking loop on the current suite and check the repaired behavior and its interactions. Use applicable existing Update views or ordinary MC configs; repair-only work does not require a new `Update.tla`.

## Budgeted Completion

For standard MC and subsequent BFS/simulation campaigns, successfully executing a run does not require exhausting its state space. When TLC has actually explored the model and stops at its configured exploration time limit, record the explored coverage and findings, then continue the remaining campaigns. A nonempty state queue alone must not block hunting, simulation, reproduction, or CI completion. This rule governs convergence/completion when applying the referenced skills in this workflow.

Keep planned exploration time limits distinct from failed startup, parsing errors, crashes, unexpected hangs, or interrupted execution. They also do not resolve failed or unfinished trace replay, unclassified counterexamples, or outstanding model/invariant repairs.

## Incremental Campaign

For `MODEL_CHANGE_REQUIRED`, run in this order:

1. **Full update check** — check update properties over complete `MCNext` using the generated full config. This is the guard against interactions omitted by focused models.
2. **Concrete focused check** — run the generated `AffectedActions \/ InteractionActions` configs so TLC spends its state budget on the changed mechanism and its high-risk unchanged producers, consumers, retries, faults, persistence, and recovery.
3. **Open and discharge checks** — when `EnvUpdate` exists, run the open config and the discharge config. Treat an open result as provisional until omitted real context Actions satisfy the rely/frame obligation.
4. **Scenario hunts** — run the applicable inherited hunt configs and generated update Scenario configs with the BFS/simulation strategy from the main workflow. Each Scenario needs a reachability canary or witness; a property that passes only because its update interaction is unreachable is not coverage.
5. **Final full check** — after repairs stabilize and the final full trace regression gate is satisfied, rerun the standard full model and full update properties if repairs invalidated their earlier results.

These are independent TLC campaigns. They restrict or widen the enabled Action set; they do not impose a single execution order. Scenario-specific monitors may observe a producer/affected/consumer path, but must not redefine reference behavior.

The main skills' 30-minute limit is per run, not for this entire stage. Work through the applicable Scenarios and follow up with simulation whenever BFS does not exhaust the state space. Do not stop after one or two broad BFS runs while Scenario checks remain. Respect any user-specified overall budget and explicitly report campaigns that could not be run; a single campaign's time limit does not cancel the rest.

Check witness paths against the source assumptions they depend on. A reachability canary establishes a model path; a passing property establishes what was checked in that model. Neither alone validates the abstraction. Revisit generation when source evidence contradicts a reused guard, state meaning, or property interpretation, including defects inherited from the prior suite.

Do not reduce bounds on update-relevant Actions or faults merely to make BFS deeper. Reduce unrelated domains when justified, then use the main workflow's simulation follow-up for depth.

## Counterexamples and Back-Edges

Apply the main checking workflow's classification unchanged. Incremental model checking adds only these routing rules:

- A violation of a new or revised property is not automatically an invariant problem; a faithful updated model may have exposed an implementation bug.
- A focused-only violation must also be admitted by full current reference behavior, or have a valid open/discharge basis, before it becomes a finding.
- A finding is update-related only when its path crosses an affected Action, depends on updated setup/assumptions/state, or demonstrates that the update moved or removed a prior mask. Attribution does not change whether the bug is real.
- For Case A/B semantic repairs, use local source/trace/operator checks and batch related fixes. Recheck the repaired behavior in the affected campaign; earlier affected results are provisional until rerun on the final artifacts. Defer complete trace replay to the stable-candidate gate, and repeat affected final checks if later repairs invalidate them.
- Save actual Case C counterexamples and continue the remaining campaigns. Pass them, together with the current code-review Scenarios, to `../reproduction/01-confirm-counterexample.md`. A Scenario with no actual counterexample remains code-review-sourced.

## Completion

Finish when required trace validation passes, every selected update or repair Scenario is reachable, all applicable campaigns have explicit execution outcomes, no Case A/B remains unresolved, and the full trace regression and required final model checks apply to the final artifacts. A normally budget-terminated exploration satisfies the MC execution requirement; it must not by itself make the workflow `INCOMPLETE` or prevent its completion marker. Report it as budget-limited exploration, with any findings and coverage limits, not as an exhaustive pass or proof of safety. Unrun required campaigns remain unfinished work.
__SPECULAR_FILE_END__
cat > 'skills/incremental-modeling/references/reproduction/01-confirm-counterexample.md' <<'__SPECULAR_FILE_END__'
# Reproduction Entry: Confirm Incremental Findings

This is a thin entry point. Read and follow the installed Specular **bug-confirmation** skill completely for investigation, reproduction, verdicts, evidence, and repair requests. Do not duplicate its escalation ladder or output formats here.

## Preconditions

- Collect code-review Scenarios in the current `modeling-brief.md`, as in one-shot runs. Record actual MC counterexamples in `spec/bug-report.md` and the standard `spec/findings.json` format; use an empty findings list when MC found no violation. A Scenario with no counterexample remains code-review-sourced.
- Each MC finding names its violated property, saved TLC output/trace, current source revision, reference Actions, and update Scenario. A focused-only violation must also be admitted by full current reference behavior, or have a valid open/discharge argument.
- Match persistent findings before expensive confirmation. Reuse applicable historical conclusions without repeating reproduction. Preserve the main bug-confirmation workflow's code-review × already-reported pre-filter.

## Incremental Context

Before delegating, attach only the evidence the main skill needs:

- the changed source sites and source-reference-Update mappings;
- the affected and interacting Actions in the counterexample;
- relevant prior finding/reproduction/repair lineage from the old run;
- whether the update introduced a new mechanism, moved an old mechanism, removed a mask, or merely made an existing path reachable.

Confirm and reproduce against the new implementation revision. When the same test and environment are compatible with the old revision, run it as a control to distinguish introduced, newly exposed, and pre-existing behavior. The old-version control strengthens attribution but does not replace reproduction on the new version.

## Delegate and Preserve Verdict Boundaries

After completing validation and model checking, call `request_bug_confirmation` and follow its yield instruction. The controller runs the same candidate consolidation, per-finding confirmation, optional debate, and aggregation as one-shot runs while this conversation waits. It uses the main **bug-confirmation** workflow to:

1. investigate code reachability and developer/known-status evidence;
2. attempt reproduction through the real interface and its escalation ladder;
3. verify that the observed sequence, consequence, and code path match the counterexample or code-review claim;
4. emit the standard verdict and artifacts;
5. issue a cited repair-request draft when the finding is a spec, invariant, or fault-model artifact.

Never classify a new invariant violation as a model defect merely because it appears after the update. A faithful new model may have exposed a real implementation bug. Conversely, a syntactically valid focused counterexample is not a bug until code reachability and consequence are established.

On continuation, read `spec/confirmation-report.md` and the referenced per-finding evidence. Handle cited model/invariant repair requests in the main conversation, revalidate the affected behavior, and request confirmation again when needed. Keep stable finding IDs and completed evidence. Use the resulting dispositions in `spec/final-result.json`; retain the evidence it cites under the supported artifact directories.
__SPECULAR_FILE_END__
cat > 'skills/incremental-modeling/references/validation/01-reuse-prior-harness.md' <<'__SPECULAR_FILE_END__'
# Validation 1: Reuse the Prior Harness

Treat the previous harness as a validated CI asset, not scaffolding to regenerate. Work in the new run; keep the prior `.specular-output/` immutable.

## 1. Establish Provenance

- Confirm the prior harness, traces, source revision, build configuration, and validation changelog belong to the supplied old run.
- Preserve the prior system category and trace strategy: Category A single-file traces or Category B per-thread timebox traces.
- Read the current `instrumentation-spec.md`, `Trace.tla`, and update Scenarios before editing the harness.
- Read and apply the relevant category-specific parts of the installed Specular **harness-generation** skill. Do not repeat its language templates here.

## 2. Rebase, Do Not Regenerate

Copy the prior `harness/` and reusable scenario definitions into the current run. Reapply its patch or copy-and-patch recipe to the new source using symbol/context evidence rather than stale line numbers.

If the prior harness predates the Specula → Specular rename, replace `.specula-output`, `SPECULA_`, and `specula` with `.specular-output`, `SPECULAR_`, and `specular` in the copy.

Preserve working components unless the update invalidates them:

- trace writer, ID mapping, timestamp/timebox strategy, preprocessor, and cleanup scripts;
- build and test commands already proven by the prior run;
- unaffected instrumentation points and scenario setup;
- prior artifact/build caches only when source SHA, configuration, and provenance make reuse safe.

Change only what is necessary for:

- affected Actions and selected Interaction Actions;
- new/revised event fields, capture timing, or Action names required by the current Trace spec;
- source drift that prevents the old patch from applying;
- new focused scenarios that the prior harness cannot trigger.

If the update changes the system architecture enough that the prior harness cannot be rebased, record the exact incompatibility. Adapt the smallest reusable layer; do not silently replace the entire harness with weaker instrumentation.

## 3. Densify Instrumentation Around the Update

The update window deserves denser observation than unchanged code. Reuse all sound prior probes, then add enough update-local probes to observe the changed behavior entering, taking effect, and becoming visible to old context.

For each update Scenario, instrument the real code boundaries that expose:

- the old producer or setup state consumed by an affected Action;
- the guard/branch identity and relevant pre-state at the affected Action;
- the affected Action's committed post-state at its real atomic boundary;
- the first unchanged consumer, persistence, retry, recovery, or message path that observes the result;
- high-risk fault/interleaving boundaries selected as `InteractionActions`.

Cover every changed special/general call site rather than assuming one probe represents them all. Capture the fields that distinguish old behavior, new behavior, and competing unchanged branches. When the prior harness already provides all of this evidence, retain it instead of adding duplicate events.

“More instrumentation” means more semantic observation points around the update, not logging every changed line. Avoid unrelated probes and probe effects. For Category B, keep intervals tight and the hot path lock-free; prefer a few precise per-thread timebox events over shared logging that serializes the race.

## 4. Close Instrumentation Semantics

- Event names, field names, and pre/post capture timing must match `Trace.tla` and `instrumentation-spec.md` exactly.
- Every mandatory update identity or post-state field must be emitted on the real changed path and required by Trace validation.
- Never make a Trace check optional solely because the old harness lacks the field; update the harness instead.
- Keep silent Actions narrowly guarded. Prefer observing an affected or high-risk interaction Action over making it silent.
- Instrument real code, never a simulator, and never hand-write traces.

For each update or repair effect claimed as validated, identify the actual Trace predicate comparing its captured result with the corresponding model state or outcome. Observing the event or checking unrelated fields is not enough. If the effect completes asynchronously, compare it at a later coherent observation point tied to the same operation; a weak check at the earlier event does not validate that effect. When no reliable comparison is available, report the effect as unvalidated rather than dropping the check and crediting the action.

Update `harness/INSTRUMENTATION.md` with only the changed points and the normal rebuild/rerun instructions.

## 5. CI Reproducibility

The current `harness/run.sh` must remain a one-command path that applies instrumentation to the new source, builds it, executes selected scenarios, and writes fresh traces. Wrap builds and tests in bounded timeouts and treat a timeout as evidence rather than blindly retrying.
__SPECULAR_FILE_END__
cat > 'skills/incremental-modeling/references/validation/02-update-focused-scenarios.md' <<'__SPECULAR_FILE_END__'
# Validation 2: Update-Focused Scenarios and Traces

Use the prior scenario suite as the regression base, then add the smallest set of scenarios needed to exercise the update and its interactions. Do not replace broad regression coverage with update-only tests.

## 1. Rerun Prior Scenarios on the New Version

Run compatible prior harness scenarios against the new implementation and collect fresh traces. Archived old-version traces remain immutable evidence; they are not substitutes for executing the new code.

- Fresh traces from prior scenarios check that unchanged behavior still conforms to the updated or unchanged reference.
- An archived trace that crosses intentionally removed behavior may be marked superseded with source evidence; do not weaken the new model to accept it.
- A prior scenario that no longer builds or reaches its target needs a concrete source-drift disposition, not silent removal.

## 2. Add Update Scenarios

For every selected update Scenario, obtain a real execution that targets the corresponding source path and model Actions. Reuse a suitable fresh new-version trace when available; add a scenario when existing executions leave a specific behavior, timing, or observation gap. A spec repair alone does not require a new scenario. Cover, when supported by the implementation:

```text
old producer -> affected Action -> old consumer
old context -> affected Action -> crash/recovery
old Action -> affected Action -> old Action
affected Action -> retry/timeout/configuration change
affected Action -> affected Action
```

Each scenario must name:

- the `AffectedActions` and concrete `InteractionActions` it should emit;
- the mandatory update fields and post-state consequence to observe;
- the real test entry point and fault/timing control, if any;
- which old property, revised property, or new interaction property it informs.

Do not force an implementation sequence that cannot occur through normal APIs merely to imitate a model path.

## 3. Category-Specific Trace Quality

For Category A, preserve the real linear event order and collect the message/state fields needed to distinguish the changed path.

For Category B, follow the installed **harness-generation** timebox method: per-thread writers, tight real intervals, post-state capture outside the interval, preprocessing, and genuine cross-thread overlap. The target interaction is a partial-order constraint, not an artificial total order.

## 4. Coverage Gate

Before trace validation:

- every affected event appears in at least one fresh new-version trace, or has a cited environment limitation;
- every high-risk producer/consumer/fault interaction appears in at least one scenario;
- mandatory update fields are present and non-vacuous;
- prior regression scenarios still have explicit fresh-run outcomes;
- Category B has genuine overlap and contention rather than serialized traces.

Record uncovered Actions as validation gaps. Do not count a scenario name, test file, or empty trace as coverage.
__SPECULAR_FILE_END__
cat > 'skills/incremental-modeling/references/validation/03-trace-validation-loop.md' <<'__SPECULAR_FILE_END__'
# Validation 3: Trace Validation Loop

Follow the installed Specular **tla-trace-workflow** skill for validation, layered debugging, and evidence-backed fixes. This chapter defines only the incremental ordering and back-edges.

## 1. Validate in Information Order

1. Validate one short fresh trace that reaches an affected Action.
2. Validate fresh interaction traces for producer/consumer/fault Scenarios.
3. Validate fresh traces regenerated from the prior regression scenarios.
4. Once the related repairs stabilize, run the trace workflow's parallel validation over every retained fresh new-version trace.

### Completion Evidence

- **Category A (linear replay):** enable the suite's correctly defined temporal completion property, such as `TraceMatched` or `TraceFullyConsumed`, and retain its completed check result.
- **Category B (timebox replay):** establish at least one legal interleaving that consumes every thread's trace while enforcing the semantic and field checks. A deadlocked or pruned ordering rejects only that ordering; a separate universal temporal completion check is not required for this existential criterion.

A Category B completion witness may be obtained by checking the negation of the completion predicate: an expected invariant violation counts only when the saved path ends with every per-thread cursor past its final event and retains the required checks. An unrelated violation, a property name, or an error-free run with deadlock detection disabled is not a completion witness. Without a witness, an exhausted search establishes no match under the checked model/configuration; an unfinished search leaves conformance unresolved. These category-specific criteria also govern the final validation gate when applying the reused Specular skills.

## 2. Classify Before Editing

For each failure, identify which evidence is wrong:

- **Harness/capture mismatch**: event name, field, identity, timing, ID mapping, preprocessing, or scenario setup disagrees with the real action. Fix the responsible layer; reprocess retained raw events when sufficient, otherwise recollect the affected traces.
- **Replay configuration mismatch**: finite domains or replay bounds cannot represent the recorded execution, including simultaneously live abstract identities. Adjust the replay configuration to the observed need, without changing implementation limits, removing field checks, or automatically expanding unrelated MC campaigns.
- **Reference/Trace modeling issue**: the new implementation can take a transition that the current reference or wrapper does not faithfully express. Fix the behavioral owner in the reference first, then update MC/Trace/Update mappings.
- **Legitimately obsolete archived behavior**: an old-version trace traverses behavior intentionally removed by the update. Preserve and disposition the archived trace; fresh new-version traces remain the gate.
- **Abstraction gap**: apply the main trace workflow's evidence test. Bridge it only when doing so preserves bug-finding value.

A trace mismatch alone is not a code-bug verdict. Do not force the model to an intended paper algorithm, and do not weaken post-state checks to make a trace pass.

Before deferring a failed replay, localize the blocked guard/state and perform bounded, evidence-directed checks of replay configuration and trace interpretation. A prior "abstraction gap" label is a hypothesis, not a current diagnosis; other passing scenarios do not resolve the failure. If the investigation must stop within the available budget, record what was checked, what remains unresolved, and why further work was deferred. Do not relabel an unexplained mismatch as harmless limited coverage.

Passing traces establish conformance for the observed executions; they do not validate every behavior the model permits. For the update's important assumptions and any model repair, use source-backed boundary scenarios and check that logged values have the intended abstract meaning. Do not derive a Trace expectation solely from the reference assignment it is meant to validate. Investigate contradictions even when the old suite used the same interpretation.

## 3. Repair with Local Feedback

Any semantic repair reopens the affected Generation chapters, but related edits may form one repair batch rather than triggering full replay after each edit:

- repair the complete reference and all dependent wrappers/configs;
- recheck Affected/Interaction Actions, `EnvUpdate`, properties, and source mappings;
- apply the generation completeness review to the batch, including its effects on unchanged behavior.

Start with a source-to-model comparison that distinguishes a correct repair from a plausible wrong one: relevant guards, effects, and observable results. For executable feedback, prefer the original failing trace or a short retained trace that exercises the repaired behavior. A bounded local check of the actual TLA+ operators can help resolve a specific semantic uncertainty; do not copy their logic into a separate test model. Synthetic states are diagnostic inputs, not implementation traces or evidence of reachability.

Choose feedback by what it can reveal, not by a fixed test count. Broaden replay when shared state, trace interpretation, or uncertain dependencies make a local selection unreliable. Local checks guide the next edit; they do not establish full convergence or replace required update coverage.

Model-only repairs do not require a fresh implementation run when the source/build and scenario/capture assumptions still match the retained new-version traces. Reprocess raw events if that faithfully repairs the mapping; recollect only affected traces when captured information is missing or invalid. Add a real scenario or probe only to resolve a specific remaining uncertainty or required coverage gap. Do not weaken a required field check to avoid collection.

For a prior `NO_MODEL_CHANGE` disposition, compare the mismatch with both source revisions. A missed change in projected implementation behavior reopens the Chapter 1 decision gate. An existing model defect requires repair and renewed validation, while the source-delta disposition remains unchanged. Record the reason separately so file changes are not mistaken for implementation changes.

## 4. Full Regression on the Stable Candidate

After related repairs stabilize, replay the complete retained new-version suite against that candidate. This is required before initial model-checking campaign entry and, if later repairs invalidate it, again before final convergence. Reuse a completed full replay when its checked semantics, trace set, and capture assumptions still apply; do not rerun solely because another workflow boundary was reached. A failure reopens the affected repair batch.

Record repairs, local checks, pending regression, and the final full-suite outcome concisely in `spec/changelog.md`. Bind each retained trace's outcome to the model/configuration actually checked; one completion log does not establish full-suite validation. Unresolved required replays or unvalidated key effects prevent full validation, even if the implementation tests passed or the workflow process exited normally. Keep archived old-version evidence distinct from retained new-version traces, and do not reuse results invalidated by later edits.
__SPECULAR_FILE_END__
cat > 'skills/incremental-modeling/references/validation/04-validation-completeness.md' <<'__SPECULAR_FILE_END__'
# Validation 4: Completeness and Handoff

Finish incremental trace validation only when all of the following hold.

## Harness and Provenance

- The prior harness was reused or minimally rebased; every replacement has an explicit incompatibility rationale.
- `harness/run.sh` applies to the new source and reproducibly builds, runs, and collects traces.
- Updated instrumentation points cite real source symbols and agree with `instrumentation-spec.md` and `Trace.tla`.

## Update Coverage

- Instrumentation around the update observes its producer/setup, branch or pre-state, committed effect, and first high-risk unchanged consumer/fault boundary; any omitted layer has an evidence-backed reason.
- Every `AffectedAction` is observed in a fresh trace or has a cited environment limitation.
- Every selected high-risk Interaction Scenario has a fresh trace with the required producer/consumer/fault evidence.
- Required identity and result fields are emitted and compared by active Trace predicates at source-faithful observation points, following [Validation 1's comparison rule](01-reuse-prior-harness.md#4-close-instrumentation-semantics).
- Category B trace quality includes real overlap, contention, and per-thread order.

Report coverage for the selected scenarios and observed effects, not exhaustive interaction coverage. Unobserved interactions and effects whose results were not compared remain explicit gaps; a bounded coverage limitation is distinct from an unresolved replay mismatch.

## Regression and Conformance

- Compatible prior scenarios were rerun on the new implementation rather than represented only by archived traces.
- Every archived trace has a retained, superseded, or environment-limited disposition.
- The complete retained new-version trace suite passes against the stable candidate under [Validation 3's final regression gate](03-trace-validation-loop.md#4-full-regression-on-the-stable-candidate); local checks alone do not satisfy this gate.
- Each trace has [category-appropriate completion evidence](03-trace-validation-loop.md#completion-evidence): a completed temporal-property check for linear replay or a full-consumption witness for timebox replay. In either case, post-state checks are active and silent Actions are constrained; property names alone do not satisfy the gate.
- The changelog records every fix and the final fresh trace inventory.

Write a concise validation handoff containing the current source SHA, harness command, fresh trace paths, affected/interaction coverage, archived-trace dispositions, and whether validation changed semantic spec files. Initial model-checking campaigns require this gate to pass. Later semantic repairs use Validation 3's local-feedback loop; final workflow convergence still requires full trace regression and applicable model checking on the final artifacts.
__SPECULAR_FILE_END__
cat > 'skills/spec_generation/SKILL.md' <<'__SPECULAR_FILE_END__'
---
name: spec-generation
description: "TLA+ spec generation from a modeling brief. Use when: (1) turning code analysis findings into a TLA+ specification, (2) generating model checking and trace validation specs, (3) producing instrumentation mappings for trace collection."
---

Read `guide.md` for the full workflow methodology.
__SPECULAR_FILE_END__
cat > 'skills/spec_generation/examples/braft/MC.cfg' <<'__SPECULAR_FILE_END__'
SPECIFICATION MCSpecDynamic

CONSTANTS
    s1 = s1
    s2 = s2
    s3 = s3

    Server = {s1, s2, s3}

    \* Constraint limits — tuned for tractable state space with 3 servers
    MaxTermLimit        = 4
    MaxPreVoteLimit     = 5
    MaxTimeoutLimit     = 5
    RequestLimit        = 3
    CrashLimit          = 2
    LoseLimit           = 3
    HeartbeatLimit      = 6
    SnapshotLimit       = 2
    ConfigChangeLimit   = 2
    LeaseExpireLimit    = 4
    MaxMsgBufferLimit   = 10

    \* Action overrides (inject counter constraints via operator replacement)
    PreVote              <- MCPreVote
    ElectSelf            <- MCElectSelf
    ClientRequest        <- MCClientRequest
    Crash                <- MCCrash
    LoseMessage          <- MCLoseMessage
    SendHeartbeat        <- MCSendHeartbeat
    SendInstallSnapshot  <- MCSendInstallSnapshot
    ProposeConfigChange  <- MCProposeConfigChange
    FollowerLeaseExpire  <- MCFollowerLeaseExpire

    \* Type constants
    Nil = Nil

    Follower    = Follower
    Candidate   = Candidate
    Leader      = Leader

    ValueEntry  = ValueEntry
    ConfigEntry = ConfigEntry

    PreVoteRequest          = PreVoteRequest
    PreVoteResponse         = PreVoteResponse
    RequestVoteRequest      = RequestVoteRequest
    RequestVoteResponse     = RequestVoteResponse
    AppendEntriesRequest    = AppendEntriesRequest
    AppendEntriesResponse   = AppendEntriesResponse
    InstallSnapshotRequest  = InstallSnapshotRequest
    InstallSnapshotResponse = InstallSnapshotResponse

SYMMETRY Symmetry

CHECK_DEADLOCK
    FALSE

\* ============================================================================
\* State Space Pruning
\* ============================================================================
CONSTRAINT
    MsgBufferConstraint

\* ============================================================================
\* Core Raft Safety Invariants (from base spec)
\* ============================================================================
INVARIANTS
    ElectionSafety
    LogMatching
    LeaderCompleteness
    ConfigChangeSafety

\* ============================================================================
\* Structural Invariants (from MC spec)
\* ============================================================================
INVARIANTS
    PersistedTermConsistencyInv
    CommitIndexBoundInv
    CandidateVotedForSelfInv
    LeaderTermPositiveInv
    PendingPersistStateInv
    ConfigValidInv
    LeaderLogCompleteness

\* ============================================================================
\* Bug Detection Invariants
\* Enable to reproduce violations for specific scenarios.
\* ============================================================================
\* INVARIANTS
\*     LeaseImpliesLeadership
\*     NoPhantomSnapshotContact
\*     VoteSafetyAcrossCrash

\* ============================================================================
\* Temporal Properties
\* ============================================================================
PROPERTIES
    MonotonicCommitIndexProp
    MonotonicTermProp
    LeaderAppendOnlyProp
    LeaderCommitCurrentTermLogsProp
__SPECULAR_FILE_END__
cat > 'skills/spec_generation/examples/braft/MC.tla' <<'__SPECULAR_FILE_END__'
---------- MODULE MC ----------
\* Model Checking Spec for brpc/braft.
\*
\* Wraps the base spec with counter-bounded actions for
\* exhaustive state-space exploration via TLC.
\*
\* Scenarios covered:
\*   - PreVote + real election with two-sided lease (Scenario 1)
\*   - Snapshot response without term check (Scenario 2)
\*   - Crash / recovery with RPCs-before-persist (Scenario 3)
\*   - Joint consensus configuration changes (Scenario 4)
\*   - Unreliable network (message loss)

EXTENDS base

\* Access original (un-overridden) operator definitions.
B == INSTANCE base

\* ============================================================================
\* CONSTRAINT CONSTANTS
\* ============================================================================

CONSTANT MaxTermLimit
ASSUME MaxTermLimit \in Nat

CONSTANT MaxPreVoteLimit
ASSUME MaxPreVoteLimit \in Nat

CONSTANT MaxTimeoutLimit
ASSUME MaxTimeoutLimit \in Nat

CONSTANT RequestLimit
ASSUME RequestLimit \in Nat

CONSTANT CrashLimit
ASSUME CrashLimit \in Nat

CONSTANT LoseLimit
ASSUME LoseLimit \in Nat

CONSTANT HeartbeatLimit
ASSUME HeartbeatLimit \in Nat

CONSTANT SnapshotLimit
ASSUME SnapshotLimit \in Nat

CONSTANT ConfigChangeLimit
ASSUME ConfigChangeLimit \in Nat

CONSTANT LeaseExpireLimit
ASSUME LeaseExpireLimit \in Nat

CONSTANT MaxMsgBufferLimit
ASSUME MaxMsgBufferLimit \in Nat

\* ============================================================================
\* CONSTRAINT VARIABLES
\* ============================================================================

VARIABLE constraintCounters

faultVars == <<constraintCounters>>

\* ============================================================================
\* MODEL CHECKING CONSTRAINED ACTIONS
\* ============================================================================

\* --- PreVote Constraints (Scenario 1) ---
MCPreVote(i) ==
    /\ constraintCounters.preVote < MaxPreVoteLimit
    /\ B!PreVote(i)
    /\ constraintCounters' = [constraintCounters EXCEPT !.preVote = @ + 1]

\* --- Election Constraints ---
MCElectSelf(i) ==
    /\ currentTerm[i] < MaxTermLimit
    /\ constraintCounters.timeout < MaxTimeoutLimit
    /\ B!ElectSelf(i)
    /\ constraintCounters' = [constraintCounters EXCEPT !.timeout = @ + 1]

\* --- Client Request Constraints ---
MCClientRequest(i) ==
    /\ constraintCounters.request < RequestLimit
    /\ B!ClientRequest(i)
    /\ constraintCounters' = [constraintCounters EXCEPT !.request = @ + 1]

\* --- Crash Constraints ---
MCCrash(i) ==
    /\ constraintCounters.crash < CrashLimit
    /\ B!Crash(i)
    /\ constraintCounters' = [constraintCounters EXCEPT !.crash = @ + 1]

\* --- Message Loss Constraints ---
MCLoseMessage(m) ==
    /\ constraintCounters.lose < LoseLimit
    /\ B!LoseMessage(m)
    /\ constraintCounters' = [constraintCounters EXCEPT !.lose = @ + 1]

\* --- Heartbeat Constraints ---
MCSendHeartbeat(i, j) ==
    /\ constraintCounters.heartbeat < HeartbeatLimit
    /\ B!SendHeartbeat(i, j)
    /\ constraintCounters' = [constraintCounters EXCEPT !.heartbeat = @ + 1]

\* --- Snapshot Constraints (Scenario 2) ---
MCSendInstallSnapshot(i, j) ==
    /\ constraintCounters.snapshot < SnapshotLimit
    /\ B!SendInstallSnapshot(i, j)
    /\ constraintCounters' = [constraintCounters EXCEPT !.snapshot = @ + 1]

\* --- Config Change Constraints (Scenario 4) ---
MCProposeConfigChange(i, s) ==
    /\ constraintCounters.configChange < ConfigChangeLimit
    /\ B!ProposeConfigChange(i, s)
    /\ constraintCounters' = [constraintCounters EXCEPT !.configChange = @ + 1]

\* --- Follower Lease Expire Constraints (Scenario 1) ---
MCFollowerLeaseExpire(i) ==
    /\ constraintCounters.leaseExpire < LeaseExpireLimit
    /\ B!FollowerLeaseExpire(i)
    /\ constraintCounters' = [constraintCounters EXCEPT !.leaseExpire = @ + 1]

\* ============================================================================
\* INITIALIZATION
\* ============================================================================

MCInit ==
    /\ Init
    /\ constraintCounters = [
         preVote      |-> 0,
         timeout      |-> 0,
         request      |-> 0,
         crash        |-> 0,
         lose         |-> 0,
         heartbeat    |-> 0,
         snapshot     |-> 0,
         configChange |-> 0,
         leaseExpire  |-> 0]

\* ============================================================================
\* NEXT STATE RELATIONS
\* ============================================================================

MCNextAsync(i) ==
    \* --- PreVote (Scenario 1) ---
    \/ MCPreVote(i)
    \* --- Elections ---
    \/ MCElectSelf(i)
    \/ /\ B!CompletePersistElectSelf(i)
       /\ UNCHANGED faultVars
    \/ /\ B!BecomeLeader(i)
       /\ UNCHANGED faultVars
    \* --- Client requests ---
    \/ MCClientRequest(i)
    \* --- Leader lease ---
    \/ /\ B!CheckLeaderLease(i)
       /\ UNCHANGED faultVars
    \/ MCFollowerLeaseExpire(i)
    \* --- Commit advancement ---
    \/ /\ B!AdvanceCommitIndex(i)
       /\ UNCHANGED faultVars
    \* --- Log replication ---
    \/ /\ \E j \in Server : B!ReplicateEntries(i, j)
       /\ UNCHANGED faultVars
    \* --- Heartbeats ---
    \/ \E j \in Server : MCSendHeartbeat(i, j)
    \* --- Snapshots (Scenario 2) ---
    \/ \E j \in Server : MCSendInstallSnapshot(i, j)

MCNextMsg ==
    \E m \in DOMAIN messages :
        /\ m.mdest \in Server
        /\ \/ /\ B!HandlePreVoteRequest(m.mdest, m)
              /\ UNCHANGED faultVars
           \/ /\ B!HandlePreVoteResponse(m.mdest, m)
              /\ UNCHANGED faultVars
           \/ /\ B!HandleRequestVoteRequest(m.mdest, m)
              /\ UNCHANGED faultVars
           \/ /\ B!HandleRequestVoteResponse(m.mdest, m)
              /\ UNCHANGED faultVars
           \/ /\ B!HandleAppendEntriesRequest(m.mdest, m)
              /\ UNCHANGED faultVars
           \/ /\ B!HandleReplicateResponse(m.mdest, m)
              /\ UNCHANGED faultVars
           \/ /\ B!HandleHeartbeatResponse(m.mdest, m)
              /\ UNCHANGED faultVars
           \/ /\ B!HandleInstallSnapshotRequest(m.mdest, m)
              /\ UNCHANGED faultVars
           \/ /\ B!HandleInstallSnapshotResponse(m.mdest, m)
              /\ UNCHANGED faultVars
           \/ /\ B!DropStaleMessage(m)
              /\ UNCHANGED faultVars

MCNextCrash == \E i \in Server : MCCrash(i)

MCNextUnreliable ==
    \E m \in DOMAIN messages : MCLoseMessage(m)

MCNextConfigChange ==
    \E i, s \in Server : MCProposeConfigChange(i, s)

\* --- Combined Next variants ---

\* Base: no config changes
MCNext ==
    \/ \E i \in Server :
        \/ MCPreVote(i)
        \/ MCElectSelf(i)
        \/ /\ B!CompletePersistElectSelf(i)
           /\ UNCHANGED faultVars
        \/ /\ B!BecomeLeader(i)
           /\ UNCHANGED faultVars
        \/ MCClientRequest(i)
        \/ /\ B!CheckLeaderLease(i)
           /\ UNCHANGED faultVars
        \/ MCFollowerLeaseExpire(i)
        \/ /\ B!AdvanceCommitIndex(i)
           /\ UNCHANGED faultVars
        \/ /\ \E j \in Server : B!ReplicateEntries(i, j)
           /\ UNCHANGED faultVars
        \/ \E j \in Server : MCSendHeartbeat(i, j)
        \/ \E j \in Server : MCSendInstallSnapshot(i, j)
    \/ MCNextMsg
    \/ MCNextCrash
    \/ MCNextUnreliable

\* Dynamic: with config changes
MCNextDynamic ==
    \/ MCNext
    \/ MCNextConfigChange

\* ============================================================================
\* SPECIFICATIONS
\* ============================================================================

mc_vars == <<vars, faultVars>>

MCSpec ==
    /\ MCInit
    /\ [][MCNext]_mc_vars

MCSpecDynamic ==
    /\ MCInit
    /\ [][MCNextDynamic]_mc_vars

\* ============================================================================
\* SYMMETRY AND VIEW DEFINITIONS
\* ============================================================================

Symmetry == Permutations(Server)

ModelView == <<vars>>

\* ============================================================================
\* STATE SPACE PRUNING CONSTRAINTS
\* ============================================================================

MsgBufferConstraint ==
    \/ MaxMsgBufferLimit = 0
    \/ BagCardinality(messages) <= MaxMsgBufferLimit

\* ============================================================================
\* SAFETY INVARIANTS
\* ============================================================================

\* Persisted term is always <= in-memory term.
PersistedTermConsistencyInv ==
    \A i \in Server : persistedTerm[i] <= currentTerm[i]

\* Commit index never exceeds log length.
CommitIndexBoundInv ==
    \A i \in Server : commitIndex[i] <= LastLogIndex(i)

\* Candidates always voted for themselves.
CandidateVotedForSelfInv ==
    \A i \in Server : state[i] = Candidate => votedFor[i] = i

\* Leaders always have a positive term.
LeaderTermPositiveInv ==
    \A i \in Server : state[i] = Leader => currentTerm[i] > 0

\* Pending persist only exists for candidates.
PendingPersistStateInv ==
    \A i \in Server : pendingPersist[i] = TRUE => state[i] = Candidate

\* Config is always a non-empty subset of Server.
ConfigValidInv ==
    \A i \in Server :
        /\ config[i] /= {}
        /\ config[i] \subseteq Server

\* A leader's log contains all committed entries from all servers.
LeaderLogCompleteness ==
    \A s1, s2 \in Server :
        (state[s1] = Leader /\ commitIndex[s2] > 0) =>
            \A idx \in 1..commitIndex[s2] :
                /\ idx <= LastLogIndex(s1)
                /\ log[s1][idx] = log[s2][idx]

\* ============================================================================
\* SCENARIO 3: PERSIST WINDOW DETECTION
\* ============================================================================

\* Detect orphaned election RPCs: a RequestVoteRequest is in flight from
\* server i at term T, but i's currentTerm < T (crashed after ElectSelf
\* before persist completed).
NoOrphanedElectionRPCs ==
    \A m \in DOMAIN messages :
        m.mtype = RequestVoteRequest =>
            currentTerm[m.msource] >= m.mterm

\* Stronger: detect when a crashed-and-recovered node has voted for
\* a DIFFERENT candidate at the same term as its orphaned RPCs.
\* This is the "double vote" that Scenario 3 enables.
NoDualVoteFromCrash ==
    \A m \in DOMAIN messages :
        /\ m.mtype = RequestVoteRequest
        /\ currentTerm[m.msource] = m.mterm
        => votedFor[m.msource] = m.msource

\* ============================================================================
\* TEMPORAL PROPERTIES
\* ============================================================================

\* Commit index never decreases (except after Crash).
MonotonicCommitIndexProp ==
    [][(~\E i \in Server : B!Crash(i)) =>
        \A i \in Server : commitIndex'[i] >= commitIndex[i]]_mc_vars

\* Term never decreases (except after Crash).
MonotonicTermProp ==
    [][(~\E i \in Server : B!Crash(i)) =>
        \A i \in Server : currentTerm'[i] >= currentTerm[i]]_mc_vars

\* Leader only appends to its log, never truncates.
LeaderAppendOnlyProp ==
    [][
        \A i \in Server :
            (state[i] = Leader /\ state'[i] = Leader) =>
                /\ Len(log'[i]) >= Len(log[i])
                /\ SubSeq(log'[i], 1, Len(log[i])) =
                   SubSeq(log[i], 1, Len(log[i]))
    ]_mc_vars

\* Leader only commits entries from its current term.
LeaderCommitCurrentTermLogsProp ==
    [][
        \A i \in Server :
            (state'[i] = Leader /\ commitIndex[i] /= commitIndex'[i]) =>
                log'[i][commitIndex'[i]].term = currentTerm'[i]
    ]_mc_vars

=============================================================================
__SPECULAR_FILE_END__
cat > 'skills/spec_generation/examples/braft/Trace.cfg' <<'__SPECULAR_FILE_END__'
SPECIFICATION TraceSpec

VIEW TraceView

PROPERTIES TraceMatched

CHECK_DEADLOCK FALSE

CONSTANTS
    Server = {"s1", "s2", "s3"}

    Follower     = "Follower"
    Candidate    = "Candidate"
    Leader       = "Leader"

    Nil = "Nil"

    ValueEntry  = "ValueEntry"
    ConfigEntry = "ConfigEntry"

    PreVoteRequest          = "PreVoteRequest"
    PreVoteResponse         = "PreVoteResponse"
    RequestVoteRequest      = "RequestVoteRequest"
    RequestVoteResponse     = "RequestVoteResponse"
    AppendEntriesRequest    = "AppendEntriesRequest"
    AppendEntriesResponse   = "AppendEntriesResponse"
    InstallSnapshotRequest  = "InstallSnapshotRequest"
    InstallSnapshotResponse = "InstallSnapshotResponse"

ALIAS TraceAlias

INVARIANTS
    ElectionSafety
    LogMatching
__SPECULAR_FILE_END__
cat > 'skills/spec_generation/examples/braft/Trace.tla' <<'__SPECULAR_FILE_END__'
--------------------------- MODULE Trace ---------------------------
\* Trace validation spec for brpc/braft.
\*
\* Reads an NDJSON trace file produced by the instrumentation harness,
\* and replays each event against the base spec to verify
\* the implementation matches the specification.

EXTENDS base, Json, IOUtils, Sequences, TLC

----
\* Trace loading
----

JsonFile ==
    IF "JSON" \in DOMAIN IOEnv THEN IOEnv.JSON
    ELSE "../traces/trace.ndjson"

TraceLog == TLCEval(
    LET all == ndJsonDeserialize(JsonFile)
    IN SelectSeq(all, LAMBDA x :
        /\ "tag" \in DOMAIN x
        /\ x.tag = "trace"
        /\ "event" \in DOMAIN x))

ASSUME Len(TraceLog) > 0

----
\* Trace cursor
----

VARIABLE l       \* Current position in TraceLog (1-indexed)

traceVars == <<l>>

logline == TraceLog[l]

----
\* Role mapping
----

RaftRole ==
    "Follower"  :> Follower  @@
    "Candidate" :> Candidate @@
    "Leader"    :> Leader

----
\* Server extraction from trace
----

TraceServer == TLCEval(
    UNION {
        {TraceLog[k].event.nid}
        \cup (IF "msg" \in DOMAIN TraceLog[k].event
              THEN {TraceLog[k].event.msg.from, TraceLog[k].event.msg.to}
                    \ {""}
              ELSE {})
        : k \in 1..Len(TraceLog)
    })

ASSUME TraceServer /= {}
ASSUME TraceServer \subseteq Server

----
\* Bootstrap state
\*
\* braft initializes with term=1 and empty log.
\* (node.cpp:437-438: if _current_term == 0 then _current_term = 1)
----

TraceInit ==
    /\ l = 1
    /\ currentTerm      = [s \in Server |-> 1]
    /\ votedFor          = [s \in Server |-> Nil]
    /\ log               = [s \in Server |-> <<>>]
    /\ state             = [s \in Server |-> Follower]
    /\ commitIndex       = [s \in Server |-> 0]
    /\ nextIndex         = [s \in Server |-> [t \in Server |-> 1]]
    /\ matchIndex        = [s \in Server |-> [t \in Server |-> 0]]
    /\ votesGranted      = [s \in Server |-> {}]
    /\ preVotesGranted   = [s \in Server |-> {}]
    /\ messages          = EmptyBag
    /\ leaderContact     = [s \in Server |-> {}]
    /\ followerLease     = [s \in Server |-> FALSE]
    /\ disruptedLeader   = [s \in Server |-> Nil]
    /\ persistedTerm     = [s \in Server |-> 1]
    /\ persistedVotedFor = [s \in Server |-> Nil]
    /\ pendingPersist    = [s \in Server |-> FALSE]
    /\ config            = [s \in Server |-> Server]
    /\ newConfig         = [s \in Server |-> Nil]

----
\* Event predicates
----

IsEvent(name) ==
    /\ l <= Len(TraceLog)
    /\ logline.event.name = name

IsNodeEvent(name, i) ==
    /\ IsEvent(name)
    /\ logline.event.nid = i

IsMsgEvent(name, from, to) ==
    /\ IsEvent(name)
    /\ "msg" \in DOMAIN logline.event
    /\ logline.event.msg.from = from
    /\ logline.event.msg.to = to

----
\* Post-state validation
\*
\* Full: validates term, role, commitIndex, lastLogIndex, lastLogTerm.
\* Use for node.cpp events that capture(this) AFTER state change.
\*
\* Weak: validates only term and role.
\* Use for replicator.cpp events (capture_weak) or events where
\* the trace captures state before log/commitIndex updates.
\*
\* Commit: validates term, role, and commitIndex.
\* Use for AdvanceCommitIndex (capture_weak + manual commitIndex).
----

ValidatePostState(i) ==
    /\ currentTerm'[i] = logline.event.state.term
    /\ state'[i] = RaftRole[logline.event.state.role]
    /\ commitIndex'[i] = logline.event.state.commitIndex
    /\ LastLogIndex(i)' = logline.event.state.lastLogIndex
    /\ LastLogTerm(i)' = logline.event.state.lastLogTerm

ValidatePostStateWeak(i) ==
    /\ currentTerm'[i] = logline.event.state.term
    /\ state'[i] = RaftRole[logline.event.state.role]

ValidatePostStateCommit(i) ==
    /\ currentTerm'[i] = logline.event.state.term
    /\ state'[i] = RaftRole[logline.event.state.role]
    /\ commitIndex'[i] = logline.event.state.commitIndex

TraceVotedFor(i) ==
    LET v == logline.event.state.votedFor
    IN IF v = "" THEN Nil ELSE v

ValidateVotedFor(i) ==
    votedFor'[i] = TraceVotedFor(i)

----
\* Step trace cursor
----

StepTrace == l' = l + 1

----
\* Silent actions (no trace event consumed)
----

\* Concurrent PreVote: when multiple nodes pre-vote simultaneously,
\* the trace may serialize events non-causally.
\* Also handles untraced pre-vote phase before BecomeCandidate.
SilentPreVote ==
    /\ l <= Len(TraceLog)
    /\ logline.event.name \in {"HandlePreVoteRequest", "BecomeCandidate"}
    /\ \E i \in Server :
        /\ \/ /\ logline.event.name = "HandlePreVoteRequest"
              /\ "msg" \in DOMAIN logline.event
              /\ i = logline.event.msg.from
           \/ /\ logline.event.name = "BecomeCandidate"
              /\ i = logline.event.nid
        /\ state[i] = Follower
        /\ preVotesGranted[i] = {}  \* Not yet pre-voted
        /\ PreVote(i)
        /\ UNCHANGED l

\* Concurrent timeout: fires ElectSelf without consuming trace event.
SilentElectSelf ==
    /\ l <= Len(TraceLog)
    /\ logline.event.name = "HandleRequestVoteRequest"
    /\ "msg" \in DOMAIN logline.event
    /\ \E i \in Server :
        /\ i = logline.event.msg.from
        /\ state[i] = Follower
        /\ ElectSelf(i)
        /\ UNCHANGED l

\* Leader appends entry (noop or client request) without trace event.
FillLogGap ==
    /\ l <= Len(TraceLog)
    /\ LET nid     == logline.event.nid
           expected == logline.event.state.lastLogIndex
       IN
       /\ state[nid] = Leader
       /\ LastLogIndex(nid) < expected
       /\ ClientRequest(nid)
       /\ UNCHANGED l

\* Complete pending persist without trace event.
SilentCompletePersist ==
    /\ l <= Len(TraceLog)
    /\ \E i \in Server :
        /\ pendingPersist[i] = TRUE
        /\ CompletePersistElectSelf(i)
        /\ UNCHANGED l

\* Follower lease expires without trace event.
SilentFollowerLeaseExpire ==
    /\ l <= Len(TraceLog)
    /\ \E i \in Server :
        /\ followerLease[i] = TRUE
        /\ FollowerLeaseExpire(i)
        /\ UNCHANGED l

\* Concurrent replicate response processing.
SilentHandleReplicateResponse ==
    /\ l <= Len(TraceLog)
    /\ logline.event.name = "AdvanceCommitIndex"
    /\ LET i == logline.event.nid
           expectedCI == logline.event.state.commitIndex
           Agree(idx) == {i} \cup {s \in Server : matchIndex[i][s] >= idx}
       IN
       /\ ~ QuorumCheck(Agree(expectedCI), i)
       /\ \E m \in DOMAIN messages :
           /\ m.mtype = AppendEntriesResponse
           /\ m.msubtype = "replicate"
           /\ m.mdest = i
           /\ HandleReplicateResponse(i, m)
           /\ UNCHANGED l

\* Leader sends heartbeat (or probe) without trace event.
\* braft's Replicator sends probes on startup that aren't traced
\* as SendHeartbeat events. This creates the message in the bag
\* so HandleAppendEntriesRequest can consume it.
SilentSendHeartbeat ==
    /\ l <= Len(TraceLog)
    /\ logline.event.name = "HandleAppendEntriesRequest"
    /\ "msg" \in DOMAIN logline.event
    /\ ~ "prevLogIndex" \in DOMAIN logline.event.msg  \* heartbeat/probe
    /\ LET from == logline.event.msg.from
           to   == logline.event.nid
       IN
       /\ ~ \E m \in DOMAIN messages :
               /\ m.mtype = AppendEntriesRequest
               /\ m.msource = from
               /\ m.mdest = to
               /\ m.msubtype = "heartbeat"
       /\ SendHeartbeat(from, to)
       /\ UNCHANGED l

\* Silent HandlePreVoteRequest: process pending pre-vote requests
\* from the message bag. Needed when the pre-vote flow isn't traced
\* (e.g., before an untraced BecomeCandidate).
SilentHandlePreVoteRequest ==
    /\ l <= Len(TraceLog)
    /\ logline.event.name = "BecomeCandidate"
    /\ \E i \in Server, m \in DOMAIN messages :
        /\ m.mtype = PreVoteRequest
        /\ m.mdest = i
        /\ HandlePreVoteRequest(i, m)
        /\ UNCHANGED l

\* Silent HandlePreVoteResponse: process pending pre-vote responses
\* from the message bag. Needed when the pre-vote flow isn't traced.
SilentHandlePreVoteResponse ==
    /\ l <= Len(TraceLog)
    /\ logline.event.name = "BecomeCandidate"
    /\ \E i \in Server, m \in DOMAIN messages :
        /\ m.mtype = PreVoteResponse
        /\ m.mdest = i
        /\ HandlePreVoteResponse(i, m)
        /\ UNCHANGED l

----
\* Action wrappers
----

\* PreVote -> PreVote(i)
PreVoteIfLogged ==
    \E i \in Server :
        /\ IsNodeEvent("PreVote", i)
        /\ \/ /\ PreVote(i)
              /\ ValidatePostStateWeak(i)
              /\ StepTrace
           \/ \* Already pre-voted via SilentPreVote
              /\ preVotesGranted[i] /= {}
              /\ UNCHANGED vars
              /\ StepTrace

\* HandlePreVoteRequest -> HandlePreVoteRequest(i, m)
HandlePreVoteRequestIfLogged ==
    \E i \in Server :
        /\ IsEvent("HandlePreVoteRequest")
        /\ logline.event.nid = i
        /\ "msg" \in DOMAIN logline.event
        /\ \E m \in DOMAIN messages :
            /\ m.mtype = PreVoteRequest
            /\ m.msource = logline.event.msg.from
            /\ m.mdest = i
            /\ HandlePreVoteRequest(i, m)
            /\ ValidatePostStateWeak(i)
            /\ StepTrace

\* HandlePreVoteResponse -> HandlePreVoteResponse(i, m)
HandlePreVoteResponseIfLogged ==
    \E i \in Server :
        /\ IsEvent("HandlePreVoteResponse")
        /\ logline.event.nid = i
        /\ "msg" \in DOMAIN logline.event
        /\ \/ \E m \in DOMAIN messages :
                /\ m.mtype = PreVoteResponse
                /\ m.msource = logline.event.msg.from
                /\ m.mdest = i
                /\ HandlePreVoteResponse(i, m)
                /\ ValidatePostStateWeak(i)
                /\ StepTrace
           \/ \* Transport failure
              /\ ~ \E m \in DOMAIN messages :
                      /\ m.mtype = PreVoteResponse
                      /\ m.msource = logline.event.msg.from
                      /\ m.mdest = i
              /\ UNCHANGED vars
              /\ StepTrace

\* ElectSelf (BecomeCandidate) -> ElectSelf(i)
ElectSelfIfLogged ==
    \E i \in Server :
        /\ IsNodeEvent("BecomeCandidate", i)
        /\ \/ /\ ElectSelf(i)
              /\ ValidatePostState(i)
              /\ ValidateVotedFor(i)
              /\ StepTrace
           \/ \* Already elected via SilentElectSelf
              /\ state[i] = Candidate
              /\ currentTerm[i] = logline.event.state.term
              /\ votedFor[i] = TraceVotedFor(i)
              /\ UNCHANGED vars
              /\ StepTrace

\* HandleRequestVoteRequest -> HandleRequestVoteRequest(i, m)
HandleRequestVoteRequestIfLogged ==
    \E i \in Server :
        /\ IsEvent("HandleRequestVoteRequest")
        /\ logline.event.nid = i
        /\ "msg" \in DOMAIN logline.event
        /\ \E m \in DOMAIN messages :
            /\ m.mtype = RequestVoteRequest
            /\ m.msource = logline.event.msg.from
            /\ m.mdest = i
            /\ HandleRequestVoteRequest(i, m)
            /\ ValidatePostState(i)
            /\ StepTrace

\* HandleRequestVoteResponse -> HandleRequestVoteResponse(i, m)
HandleRequestVoteResponseIfLogged ==
    \E i \in Server :
        /\ IsEvent("HandleRequestVoteResponse")
        /\ logline.event.nid = i
        /\ "msg" \in DOMAIN logline.event
        /\ \/ \* Self-vote: skip
              /\ logline.event.msg.from = logline.event.msg.to
              /\ logline.event.msg.from = i
              /\ UNCHANGED vars
              /\ StepTrace
           \/ \* Remote vote
              /\ logline.event.msg.from /= logline.event.msg.to
              /\ \/ \E m \in DOMAIN messages :
                       /\ m.mtype = RequestVoteResponse
                       /\ m.msource = logline.event.msg.from
                       /\ m.mdest = i
                       /\ \/ /\ HandleRequestVoteResponse(i, m)
                             /\ ValidatePostState(i)
                             /\ StepTrace
                          \/ /\ DropStaleMessage(m)
                             /\ StepTrace
                 \/ \* Transport failure
                    /\ ~ \E m \in DOMAIN messages :
                            /\ m.mtype = RequestVoteResponse
                            /\ m.msource = logline.event.msg.from
                            /\ m.mdest = i
                    /\ UNCHANGED vars
                    /\ StepTrace

\* BecomeLeader -> BecomeLeader(i)
BecomeLeaderIfLogged ==
    \E i \in Server :
        /\ IsNodeEvent("BecomeLeader", i)
        /\ BecomeLeader(i)
        /\ ValidatePostState(i)
        /\ StepTrace

\* SendReplicateEntries -> ReplicateEntries(i, j)
\* Uses ValidatePostStateWeak because replicator.cpp uses capture_weak.
ReplicateEntriesIfLogged ==
    \E i \in Server :
        /\ IsEvent("SendReplicateEntries")
        /\ logline.event.nid = i
        /\ "msg" \in DOMAIN logline.event
        /\ LET j == logline.event.msg.to IN
            /\ j \in Server
            /\ ReplicateEntries(i, j)
            /\ ValidatePostStateWeak(i)
            /\ StepTrace

\* SendHeartbeat -> SendHeartbeat(i, j)
SendHeartbeatIfLogged ==
    \E i \in Server :
        /\ IsEvent("SendHeartbeat")
        /\ logline.event.nid = i
        /\ "msg" \in DOMAIN logline.event
        /\ LET j == logline.event.msg.to IN
            /\ j \in Server
            /\ SendHeartbeat(i, j)
            /\ ValidatePostStateWeak(i)
            /\ StepTrace

\* SendInstallSnapshot -> SendInstallSnapshot(i, j)
SendInstallSnapshotIfLogged ==
    \E i \in Server :
        /\ IsEvent("SendInstallSnapshot")
        /\ logline.event.nid = i
        /\ "msg" \in DOMAIN logline.event
        /\ LET j == logline.event.msg.to IN
            /\ j \in Server
            /\ SendInstallSnapshot(i, j)
            /\ ValidatePostStateWeak(i)
            /\ StepTrace

\* HandleAppendEntriesRequest -> HandleAppendEntriesRequest(i, m)
\* Uses ValidatePostStateWeak because the trace captures state BEFORE
\* log/commitIndex updates (trace at line 2620/2675, updates at 2631/2687).
HandleAppendEntriesRequestIfLogged ==
    \E i \in Server :
        /\ IsEvent("HandleAppendEntriesRequest")
        /\ logline.event.nid = i
        /\ "msg" \in DOMAIN logline.event
        /\ \E m \in DOMAIN messages :
            /\ m.mtype = AppendEntriesRequest
            /\ m.msource = logline.event.msg.from
            /\ m.mdest = i
            /\ m.mterm = logline.event.msg.term
            /\ IF "prevLogIndex" \in DOMAIN logline.event.msg
               THEN m.msubtype = "replicate"
               ELSE m.msubtype = "heartbeat"
            /\ HandleAppendEntriesRequest(i, m)
            /\ ValidatePostStateWeak(i)
            /\ StepTrace

\* HandleReplicateResponse -> HandleReplicateResponse(i, m)
HandleReplicateResponseIfLogged ==
    \E i \in Server :
        /\ IsEvent("HandleReplicateResponse")
        /\ logline.event.nid = i
        /\ "msg" \in DOMAIN logline.event
        /\ \/ \E m \in DOMAIN messages :
                /\ m.mtype = AppendEntriesResponse
                /\ m.msubtype = "replicate"
                /\ m.msource = logline.event.msg.from
                /\ m.mdest = i
                /\ HandleReplicateResponse(i, m)
                /\ ValidatePostStateWeak(i)
                /\ StepTrace
           \/ \* No matching replicate response (probe response or already consumed)
              /\ ~ \E m \in DOMAIN messages :
                      /\ m.mtype = AppendEntriesResponse
                      /\ m.msubtype = "replicate"
                      /\ m.msource = logline.event.msg.from
                      /\ m.mdest = i
              /\ UNCHANGED vars
              /\ StepTrace

\* HandleHeartbeatResponse -> HandleHeartbeatResponse(i, m)
HandleHeartbeatResponseIfLogged ==
    \E i \in Server :
        /\ IsEvent("HandleHeartbeatResponse")
        /\ logline.event.nid = i
        /\ "msg" \in DOMAIN logline.event
        /\ \E m \in DOMAIN messages :
            /\ m.mtype = AppendEntriesResponse
            /\ m.msubtype = "heartbeat"
            /\ m.msource = logline.event.msg.from
            /\ m.mdest = i
            /\ HandleHeartbeatResponse(i, m)
            /\ ValidatePostStateWeak(i)
            /\ StepTrace

\* HandleInstallSnapshotRequest -> HandleInstallSnapshotRequest(i, m)
HandleInstallSnapshotRequestIfLogged ==
    \E i \in Server :
        /\ IsEvent("HandleInstallSnapshotRequest")
        /\ logline.event.nid = i
        /\ "msg" \in DOMAIN logline.event
        /\ \E m \in DOMAIN messages :
            /\ m.mtype = InstallSnapshotRequest
            /\ m.msource = logline.event.msg.from
            /\ m.mdest = i
            /\ HandleInstallSnapshotRequest(i, m)
            /\ ValidatePostState(i)
            /\ StepTrace

\* HandleInstallSnapshotResponse -> HandleInstallSnapshotResponse(i, m)
HandleInstallSnapshotResponseIfLogged ==
    \E i \in Server :
        /\ IsEvent("HandleInstallSnapshotResponse")
        /\ logline.event.nid = i
        /\ "msg" \in DOMAIN logline.event
        /\ \E m \in DOMAIN messages :
            /\ m.mtype = InstallSnapshotResponse
            /\ m.msource = logline.event.msg.from
            /\ m.mdest = i
            /\ HandleInstallSnapshotResponse(i, m)
            /\ ValidatePostStateWeak(i)
            /\ StepTrace

\* ProposeConfigChange -> ProposeConfigChange(i, s)
ProposeConfigChangeIfLogged ==
    \E i \in Server :
        /\ IsNodeEvent("ProposeConfigChange", i)
        /\ \/ \* Actual config change (has msg.to = server to add/remove)
              /\ "msg" \in DOMAIN logline.event
              /\ LET s == logline.event.msg.to IN
                  /\ ProposeConfigChange(i, s)
                  /\ ValidatePostState(i)
                  /\ StepTrace
           \/ \* Initial config entry (no msg = leader writes current config)
              \* Log was already filled by FillLogGap; just validate and step.
              /\ "msg" \notin DOMAIN logline.event
              /\ UNCHANGED vars
              /\ ValidatePostState(i)
              /\ StepTrace

\* AdvanceCommitIndex -> AdvanceCommitIndex(i)
\* Uses ValidatePostStateCommit because ballot_box.cpp uses capture_weak
\* but manually sets commitIndex (lastLogIndex/lastLogTerm are 0).
AdvanceCommitIndexIfLogged ==
    \E i \in Server :
        /\ IsNodeEvent("AdvanceCommitIndex", i)
        /\ AdvanceCommitIndex(i)
        /\ ValidatePostStateCommit(i)
        /\ StepTrace

\* CheckLeaderLease -> CheckLeaderLease(i)
CheckLeaderLeaseIfLogged ==
    \E i \in Server :
        /\ IsNodeEvent("CheckLeaderLease", i)
        /\ CheckLeaderLease(i)
        /\ ValidatePostStateWeak(i)
        /\ StepTrace

----
\* Main transition
----

TraceNext ==
    \* Action wrappers (consume trace events)
    \/ PreVoteIfLogged
    \/ HandlePreVoteRequestIfLogged
    \/ HandlePreVoteResponseIfLogged
    \/ ElectSelfIfLogged
    \/ HandleRequestVoteRequestIfLogged
    \/ HandleRequestVoteResponseIfLogged
    \/ BecomeLeaderIfLogged
    \/ ReplicateEntriesIfLogged
    \/ SendHeartbeatIfLogged
    \/ SendInstallSnapshotIfLogged
    \/ HandleAppendEntriesRequestIfLogged
    \/ HandleReplicateResponseIfLogged
    \/ HandleHeartbeatResponseIfLogged
    \/ HandleInstallSnapshotRequestIfLogged
    \/ HandleInstallSnapshotResponseIfLogged
    \/ AdvanceCommitIndexIfLogged
    \/ ProposeConfigChangeIfLogged
    \/ CheckLeaderLeaseIfLogged
    \* Silent actions (no trace event consumed)
    \/ FillLogGap
    \/ SilentPreVote
    \/ SilentElectSelf
    \/ SilentCompletePersist
    \/ SilentFollowerLeaseExpire
    \/ SilentHandleReplicateResponse
    \/ SilentSendHeartbeat
    \/ SilentHandlePreVoteRequest
    \/ SilentHandlePreVoteResponse

----
\* Spec and properties
----

TraceSpec == TraceInit /\ [][TraceNext]_<<l, vars>> /\ WF_<<l, vars>>(TraceNext)

TraceView == <<vars, l>>

TraceMatched == <>(l > Len(TraceLog))

TraceAlias ==
    [
        l         |-> l,
        len       |-> Len(TraceLog),
        event     |-> IF l <= Len(TraceLog) THEN logline.event.name ELSE "DONE",
        nid       |-> IF l <= Len(TraceLog) THEN logline.event.nid ELSE "DONE",
        tState    |-> IF l <= Len(TraceLog) THEN logline.event.state ELSE "DONE",
        term      |-> currentTerm,
        vFor      |-> votedFor,
        role      |-> state,
        cIdx      |-> commitIndex,
        logLen    |-> [s \in Server |-> Len(log[s])],
        vGrant    |-> votesGranted,
        pvGrant   |-> preVotesGranted,
        msgCount  |-> BagCardinality(messages),
        lease     |-> leaderContact,
        fLease    |-> followerLease
    ]

=============================================================================
__SPECULAR_FILE_END__
cat > 'skills/spec_generation/examples/braft/base.tla' <<'__SPECULAR_FILE_END__'
---------------------------- MODULE base ----------------------------
\* TLA+ specification of brpc/braft Raft consensus protocol.
\*
\* Extends standard Raft with braft-specific behaviors:
\*   1. Two-sided leader lease: LeaderLease + FollowerLease asymmetry (Scenario 1)
\*   2. PreVote as separate phase with different lease/term handling (Scenario 1)
\*   3. Snapshot response missing term check (Scenario 2)
\*   4. Non-atomic persistence in elect_self: RPCs before persist (Scenario 3)
\*   5. Joint consensus configuration changes with force-commit (Scenario 4)
\*
EXTENDS Naturals, FiniteSets, Sequences, Bags, TLC

----
\* Constants
----

CONSTANT Server              \* Set of server IDs

CONSTANTS Follower,          \* Server states
          Candidate,
          Leader

CONSTANT Nil                 \* Null value

CONSTANTS ValueEntry,        \* Log entry types
          ConfigEntry

CONSTANTS PreVoteRequest,           \* Message types
          PreVoteResponse,
          RequestVoteRequest,
          RequestVoteResponse,
          AppendEntriesRequest,
          AppendEntriesResponse,
          InstallSnapshotRequest,
          InstallSnapshotResponse

----
\* Variables
----

\* Per-server persistent state (survives restart via stable store)
VARIABLE currentTerm         \* [Server -> Nat]
VARIABLE votedFor            \* [Server -> Server \cup {Nil}]
VARIABLE log                 \* [Server -> Seq(Entry)]

\* Per-server volatile state
VARIABLE state               \* [Server -> {Follower, Candidate, Leader}]
VARIABLE commitIndex         \* [Server -> Nat]

\* Leader volatile state
VARIABLE nextIndex           \* [Server -> [Server -> Nat]]
VARIABLE matchIndex          \* [Server -> [Server -> Nat]]

\* Candidate state
VARIABLE votesGranted        \* [Server -> SUBSET Server]
VARIABLE preVotesGranted     \* [Server -> SUBSET Server]

\* Network
VARIABLE messages            \* Bag of message records

\* Extension 1: Two-sided leader lease (Scenario 1)
\* LeaderLease: leader tracks which followers it has contacted.
\* FollowerLease: follower blocks votes while leader recently seen.
\* Key asymmetry: become_leader resets followerLease (node.cpp:1949),
\* so a leader always grants PreVote (votable_time_from_now returns 0).
\* Reference: lease.cpp:111-123 (votable_time_from_now),
\*            lease.cpp:53-56 (LeaderLease::renew)
VARIABLE leaderContact       \* [Server -> SUBSET Server] -- leader's view of contacted followers
VARIABLE followerLease       \* [Server -> BOOLEAN] -- TRUE = follower believes leader is alive

\* Extension 2: Disrupted leader tracking (Scenario 1)
\* When a leader steps down due to higher term in vote response,
\* it sets disrupted_leader info so the new candidate can bypass
\* follower leases.
\* Reference: node.cpp:2199-2208 (disrupted_leader bypass)
VARIABLE disruptedLeader     \* [Server -> Server \cup {Nil}] -- who disrupted the old leader

\* Extension 3: Non-atomic persistence (Scenario 3)
\* In elect_self(), RPCs are sent BEFORE term/votedFor is persisted.
\* Reference: node.cpp:1705-1707 (memory update), 1735 (RPCs), 1738 (persist)
\* In step_down(), persist failure is logged but not handled.
\* Reference: node.cpp:1844-1849
VARIABLE persistedTerm       \* [Server -> Nat]
VARIABLE persistedVotedFor   \* [Server -> Server \cup {Nil}]
VARIABLE pendingPersist      \* [Server -> BOOLEAN] -- TRUE = elect_self sent RPCs but not yet persisted

\* Extension 4: Joint consensus configuration (Scenario 4)
\* braft uses joint consensus for multi-peer changes,
\* single-peer changes skip joint stage (node.cpp:3296-3301).
\* Reference: ballot_box.cpp:79-88 (force-commit, "not well proved")
VARIABLE config              \* [Server -> SUBSET Server] -- current committed config
VARIABLE newConfig           \* [Server -> SUBSET Server \cup {Nil}] -- pending new config (joint stage)

----
\* Variable groups
----

serverVars    == <<currentTerm, votedFor, state>>
logVars       == <<log, commitIndex>>
leaderVars    == <<nextIndex, matchIndex>>
candidateVars == <<votesGranted, preVotesGranted>>
leaseVars     == <<leaderContact, followerLease, disruptedLeader>>
persistVars   == <<persistedTerm, persistedVotedFor, pendingPersist>>
configVars    == <<config, newConfig>>

vars == <<serverVars, logVars, leaderVars, candidateVars, messages,
          leaseVars, persistVars, configVars>>

----
\* Helpers
----

Min(a, b) == IF a <= b THEN a ELSE b
Max(a, b) == IF a >= b THEN a ELSE b

SetMax(S) == CHOOSE x \in S : \A y \in S : x >= y

\* Log helpers
LastLogIndex(i) == Len(log[i])
LastLogTerm(i)  == IF Len(log[i]) > 0 THEN log[i][Len(log[i])].term ELSE 0
LogTerm(i, idx) == IF idx > 0 /\ idx <= Len(log[i]) THEN log[i][idx].term ELSE 0

\* Quorum check: majority of voters
IsQuorum(S, voters) == Cardinality(S) * 2 > Cardinality(voters)

\* Joint quorum: majority of BOTH old and new config
\* Reference: node.cpp joint consensus -- quorum must be met in both configs
IsJointQuorum(S, oldVoters, newVoters) ==
    /\ IsQuorum(S \cap oldVoters, oldVoters)
    /\ IsQuorum(S \cap newVoters, newVoters)

\* Effective quorum check: uses joint quorum if in joint stage
QuorumCheck(S, i) ==
    IF newConfig[i] = Nil
    THEN IsQuorum(S \cap config[i], config[i])
    ELSE IsJointQuorum(S, config[i], newConfig[i])

\* Log up-to-date comparison
\* Reference: node.cpp handle_pre_vote_request/handle_request_vote_request
LogUpToDate(cLastTerm, cLastIdx, vLastTerm, vLastIdx) ==
    \/ cLastTerm > vLastTerm
    \/ (cLastTerm = vLastTerm /\ cLastIdx >= vLastIdx)

\* Scan log for the last ConfigEntry at or before index maxIdx.
LatestConfigIn(logSeq, maxIdx) ==
    LET bound == Min(maxIdx, Len(logSeq))
        indices == {k \in 1..bound : logSeq[k].type = ConfigEntry}
    IN IF indices = {} THEN Server
       ELSE logSeq[SetMax(indices)].config

\* Message bag helpers
Send(m) == messages' = messages (+) SetToBag({m})
SendAll(ms) == messages' = messages (+) SetToBag(ms)
Discard(m) == messages' = messages (-) SetToBag({m})
Reply(resp, req) ==
    messages' = (messages (-) SetToBag({req})) (+) SetToBag({resp})
DiscardAndSendAll(discard, sends) ==
    messages' = (messages (-) SetToBag({discard})) (+) SetToBag(sends)

----
\* Init
----

Init ==
    /\ currentTerm      = [s \in Server |-> 0]
    /\ votedFor          = [s \in Server |-> Nil]
    /\ log               = [s \in Server |-> <<>>]
    /\ state             = [s \in Server |-> Follower]
    /\ commitIndex       = [s \in Server |-> 0]
    /\ nextIndex         = [s \in Server |-> [t \in Server |-> 1]]
    /\ matchIndex        = [s \in Server |-> [t \in Server |-> 0]]
    /\ votesGranted      = [s \in Server |-> {}]
    /\ preVotesGranted   = [s \in Server |-> {}]
    /\ messages          = EmptyBag
    /\ leaderContact     = [s \in Server |-> {}]
    /\ followerLease     = [s \in Server |-> FALSE]
    /\ disruptedLeader   = [s \in Server |-> Nil]
    /\ persistedTerm     = [s \in Server |-> 0]
    /\ persistedVotedFor = [s \in Server |-> Nil]
    /\ pendingPersist    = [s \in Server |-> FALSE]
    /\ config            = [s \in Server |-> Server]
    /\ newConfig         = [s \in Server |-> Nil]

----
\* PreVote Actions (Scenario 1)
\*
\* braft uses PreVote to avoid disrupting stable leaders.
\* PreVote does NOT change term or votedFor.
----

\* Server i starts PreVote phase.
\* Reference: node.cpp:1619-1680 (pre_vote)
\* Checks: not installing snapshot, node in configuration.
\* Does NOT increment term; sends PreVoteRequest with currentTerm+1.
PreVote(i) ==
    /\ state[i] = Follower
    /\ i \in config[i]
    /\ pendingPersist[i] = FALSE
    \* PreVote does NOT change term or votedFor (node.cpp:1658-1660)
    /\ preVotesGranted' = [preVotesGranted EXCEPT ![i] = {i}]
    /\ SendAll({[mtype        |-> PreVoteRequest,
                 mterm        |-> currentTerm[i] + 1,
                 mlastLogTerm |-> LastLogTerm(i),
                 mlastLogIndex |-> LastLogIndex(i),
                 msource      |-> i,
                 mdest        |-> j] : j \in config[i] \ {i}})
    /\ UNCHANGED <<serverVars, logVars, leaderVars, votesGranted,
                   leaseVars, persistVars, configVars>>

\* Server i handles PreVoteRequest m.
\* Reference: node.cpp:2109-2174 (handle_pre_vote_request)
\*
\* Key (Scenario 1): checks _follower_lease.votable_time_from_now()
\* but does NOT check _leader_lease. Since become_leader() resets
\* _follower_lease (node.cpp:1949), a leader always has votable_time=0
\* and thus ALWAYS grants PreVote requests.
HandlePreVoteRequest(i, m) ==
    /\ m.mtype = PreVoteRequest
    /\ m.mdest = i
    /\ LET mterm    == m.mterm
           logOk    == LogUpToDate(m.mlastLogTerm, m.mlastLogIndex,
                                   LastLogTerm(i), LastLogIndex(i))
       IN
       \/ \* Reject: term too low (node.cpp:2135-2140)
          /\ mterm <= currentTerm[i]
          /\ ~logOk
          /\ Reply([mtype             |-> PreVoteResponse,
                    mterm             |-> currentTerm[i],
                    mvoteGranted      |-> FALSE,
                    mrejectedByLease  |-> FALSE,
                    mdisrupted        |-> FALSE,
                    msource           |-> i,
                    mdest             |-> m.msource], m)
          /\ UNCHANGED <<serverVars, logVars, leaderVars, candidateVars,
                         leaseVars, persistVars, configVars>>

       \/ \* Grant: log is up-to-date and lease check passes
          \* (node.cpp:2148-2162)
          /\ logOk
          /\ \/ mterm > currentTerm[i]
             \/ mterm = currentTerm[i] + 1
          \* Scenario 1: follower lease check
          \* Leader: followerLease is always FALSE (reset at become_leader),
          \*   so leader always grants PreVote
          \* Follower: followerLease may be TRUE, blocking the vote
          /\ ~followerLease[i]
          /\ Reply([mtype             |-> PreVoteResponse,
                    mterm             |-> currentTerm[i],
                    mvoteGranted      |-> TRUE,
                    mrejectedByLease  |-> FALSE,
                    \* node.cpp:2165: disrupted = (state == LEADER)
                    mdisrupted        |-> state[i] = Leader,
                    msource           |-> i,
                    mdest             |-> m.msource], m)
          /\ UNCHANGED <<serverVars, logVars, leaderVars, candidateVars,
                         leaseVars, persistVars, configVars>>

       \/ \* Reject by lease: log OK but follower lease still valid
          \* (node.cpp:2153-2156)
          /\ logOk
          /\ \/ mterm > currentTerm[i]
             \/ mterm = currentTerm[i] + 1
          /\ followerLease[i]
          /\ state[i] = Follower  \* only followers have active lease
          /\ Reply([mtype             |-> PreVoteResponse,
                    mterm             |-> currentTerm[i],
                    mvoteGranted      |-> FALSE,
                    mrejectedByLease  |-> TRUE,
                    mdisrupted        |-> FALSE,
                    msource           |-> i,
                    mdest             |-> m.msource], m)
          /\ UNCHANGED <<serverVars, logVars, leaderVars, candidateVars,
                         leaseVars, persistVars, configVars>>

\* Server i handles PreVoteResponse m.
\* Reference: node.cpp:1503-1581 (handle_pre_vote_response)
HandlePreVoteResponse(i, m) ==
    /\ m.mtype = PreVoteResponse
    /\ m.mdest = i
    /\ state[i] = Follower
    /\ \/ \* Higher term: step down (node.cpp:1536-1540)
          /\ m.mterm > currentTerm[i]
          /\ currentTerm' = [currentTerm EXCEPT ![i] = m.mterm]
          /\ votedFor' = [votedFor EXCEPT ![i] = Nil]
          /\ persistedTerm' = [persistedTerm EXCEPT ![i] = m.mterm]
          /\ Discard(m)
          /\ UNCHANGED <<state, logVars, leaderVars, candidateVars,
                         leaseVars, persistedVotedFor, pendingPersist, configVars>>
       \/ \* Not granted and not rejected_by_lease: ignore (node.cpp:1548-1550)
          /\ ~m.mvoteGranted
          /\ ~m.mrejectedByLease
          /\ Discard(m)
          /\ UNCHANGED <<serverVars, logVars, leaderVars, candidateVars,
                         leaseVars, persistVars, configVars>>
       \/ \* Granted: count vote (node.cpp:1562-1569)
          /\ m.mvoteGranted
          /\ m.mterm <= currentTerm[i]
          /\ preVotesGranted' = [preVotesGranted EXCEPT ![i] = @ \cup {m.msource}]
          \* Track disrupted leader if response says so (node.cpp:1558-1560)
          /\ disruptedLeader' = IF m.mdisrupted
                                THEN [disruptedLeader EXCEPT ![i] = m.msource]
                                ELSE disruptedLeader
          /\ Discard(m)
          /\ UNCHANGED <<serverVars, logVars, leaderVars, votesGranted,
                         leaderContact, followerLease,
                         persistVars, configVars>>
       \/ \* Rejected by lease: reserve for retry (node.cpp:1553-1555, 1565)
          /\ m.mrejectedByLease
          /\ m.mterm <= currentTerm[i]
          /\ Discard(m)
          /\ UNCHANGED <<serverVars, logVars, leaderVars, candidateVars,
                         leaseVars, persistVars, configVars>>

\* Candidate i has PreVote quorum, starts real election.
\* Reference: node.cpp:1576-1577 -> elect_self()
\* This transitions from PreVote success to real Candidate state.
ElectSelf(i) ==
    /\ state[i] = Follower
    /\ QuorumCheck(preVotesGranted[i], i)
    /\ pendingPersist[i] = FALSE
    /\ LET newTerm == currentTerm[i] + 1
       IN
       \* node.cpp:1705-1707: update in-memory state
       /\ currentTerm' = [currentTerm EXCEPT ![i] = newTerm]
       /\ state' = [state EXCEPT ![i] = Candidate]
       /\ votedFor' = [votedFor EXCEPT ![i] = i]
       /\ votesGranted' = [votesGranted EXCEPT ![i] = {i}]
       /\ preVotesGranted' = [preVotesGranted EXCEPT ![i] = {}]
       \* Scenario 3: RPCs sent BEFORE persist (node.cpp:1735 vs 1738)
       \* Mark pending persist; actual persist happens in CompletePersistElectSelf
       /\ pendingPersist' = [pendingPersist EXCEPT ![i] = TRUE]
       /\ UNCHANGED <<persistedTerm, persistedVotedFor>>
       \* node.cpp:1714-1716: if old leader disrupted, set in request
       /\ SendAll({[mtype             |-> RequestVoteRequest,
                    mterm             |-> newTerm,
                    mlastLogTerm      |-> LastLogTerm(i),
                    mlastLogIndex     |-> LastLogIndex(i),
                    mdisruptedLeader  |-> disruptedLeader[i],
                    msource           |-> i,
                    mdest             |-> j] : j \in config[i] \ {i}})
    /\ UNCHANGED <<logVars, leaderVars, leaderContact, followerLease,
                   disruptedLeader, configVars>>

\* Complete the persist after elect_self (Scenario 3).
\* Reference: node.cpp:1738-1747 (set_term_and_votedfor)
CompletePersistElectSelf(i) ==
    /\ pendingPersist[i] = TRUE
    /\ state[i] = Candidate
    /\ persistedTerm' = [persistedTerm EXCEPT ![i] = currentTerm[i]]
    /\ persistedVotedFor' = [persistedVotedFor EXCEPT ![i] = i]
    /\ pendingPersist' = [pendingPersist EXCEPT ![i] = FALSE]
    /\ UNCHANGED <<serverVars, logVars, leaderVars, candidateVars,
                   messages, leaseVars, configVars>>

----
\* Election Actions
----

\* Server i handles RequestVoteRequest m.
\* Reference: node.cpp:2176-2289 (handle_request_vote_request)
\*
\* Key differences from PreVote handler:
\*   - Disrupted leader bypass: expires follower lease (node.cpp:2199-2208)
\*   - Persist before response (node.cpp:2270-2271)
\*   - Updates term and votedFor
HandleRequestVoteRequest(i, m) ==
    /\ m.mtype = RequestVoteRequest
    /\ m.mdest = i
    /\ LET mterm    == m.mterm
           logOk    == LogUpToDate(m.mlastLogTerm, m.mlastLogIndex,
                                   LastLogTerm(i), LastLogIndex(i))
           \* node.cpp:2199-2208: disrupted_leader bypass
           \* If follower sees disrupted_leader matching its known leader,
           \* expire the follower lease to allow voting
           leaseExpired ==
               \/ ~followerLease[i]
               \/ /\ state[i] = Follower
                  /\ m.mdisruptedLeader /= Nil
                  /\ m.mdisruptedLeader = disruptedLeader[i]
           canGrant == /\ logOk
                       /\ leaseExpired
                       /\ \/ mterm > currentTerm[i]
                          \/ /\ mterm = currentTerm[i]
                             /\ votedFor[i] \in {Nil, m.msource}
       IN
       \/ \* Reject: term too low
          /\ mterm < currentTerm[i]
          /\ Reply([mtype        |-> RequestVoteResponse,
                    mterm        |-> currentTerm[i],
                    mvoteGranted |-> FALSE,
                    msource      |-> i,
                    mdest        |-> m.msource], m)
          /\ UNCHANGED <<serverVars, logVars, leaderVars, candidateVars,
                         leaseVars, persistVars, configVars>>

       \/ \* Reject: can't grant (log not up-to-date, lease blocking, already voted)
          /\ mterm >= currentTerm[i]
          /\ ~canGrant
          /\ Reply([mtype        |-> RequestVoteResponse,
                    mterm        |-> Max(currentTerm[i], mterm),
                    mvoteGranted |-> FALSE,
                    msource      |-> i,
                    mdest        |-> m.msource], m)
          /\ IF mterm > currentTerm[i]
             THEN \* step_down (node.cpp:2241-2248)
                  /\ currentTerm' = [currentTerm EXCEPT ![i] = mterm]
                  /\ votedFor' = [votedFor EXCEPT ![i] = Nil]
                  /\ state' = [state EXCEPT ![i] = Follower]
                  /\ persistedTerm' = [persistedTerm EXCEPT ![i] = mterm]
                  /\ UNCHANGED <<persistedVotedFor, pendingPersist>>
             ELSE UNCHANGED <<serverVars, persistVars>>
          /\ UNCHANGED <<logVars, leaderVars, candidateVars,
                         leaseVars, configVars>>

       \/ \* Grant: persist and respond (node.cpp:2263-2280)
          /\ canGrant
          /\ mterm >= currentTerm[i]
          /\ currentTerm' = [currentTerm EXCEPT ![i] = mterm]
          /\ votedFor' = [votedFor EXCEPT ![i] = m.msource]
          /\ state' = [state EXCEPT ![i] = Follower]
          \* Persist before response (node.cpp:2270-2271)
          /\ persistedTerm' = [persistedTerm EXCEPT ![i] = mterm]
          /\ persistedVotedFor' = [persistedVotedFor EXCEPT ![i] = m.msource]
          /\ UNCHANGED pendingPersist
          \* Expire follower lease on grant (implicit in step_down path)
          /\ followerLease' = [followerLease EXCEPT ![i] = FALSE]
          /\ Reply([mtype        |-> RequestVoteResponse,
                    mterm        |-> mterm,
                    mvoteGranted |-> TRUE,
                    msource      |-> i,
                    mdest        |-> m.msource], m)
          /\ UNCHANGED <<logVars, leaderVars, candidateVars,
                         leaderContact, disruptedLeader, configVars>>

\* Server i handles RequestVoteResponse m.
\* Reference: node.cpp:1394-1460 (handle_request_vote_response)
HandleRequestVoteResponse(i, m) ==
    /\ m.mtype = RequestVoteResponse
    /\ m.mdest = i
    /\ state[i] = Candidate
    /\ \/ \* Higher term: step down (node.cpp:1422-1431)
          /\ m.mterm > currentTerm[i]
          /\ currentTerm' = [currentTerm EXCEPT ![i] = m.mterm]
          /\ votedFor' = [votedFor EXCEPT ![i] = Nil]
          /\ state' = [state EXCEPT ![i] = Follower]
          /\ persistedTerm' = [persistedTerm EXCEPT ![i] = m.mterm]
          /\ Discard(m)
          /\ UNCHANGED <<logVars, leaderVars, candidateVars,
                         leaseVars, persistedVotedFor, pendingPersist, configVars>>
       \/ \* Current term response (node.cpp:1438-1459)
          /\ m.mterm = currentTerm[i]
          /\ IF m.mvoteGranted
             THEN votesGranted' = [votesGranted EXCEPT ![i] = @ \cup {m.msource}]
             ELSE UNCHANGED votesGranted
          /\ Discard(m)
          /\ UNCHANGED <<serverVars, logVars, leaderVars, preVotesGranted,
                         leaseVars, persistVars, configVars>>
       \/ \* Stale response, ignore
          /\ m.mterm < currentTerm[i]
          /\ Discard(m)
          /\ UNCHANGED <<serverVars, logVars, leaderVars, candidateVars,
                         leaseVars, persistVars, configVars>>

\* Candidate i becomes leader after receiving quorum of votes.
\* Reference: node.cpp:1940-1975 (become_leader)
BecomeLeader(i) ==
    /\ state[i] = Candidate
    /\ pendingPersist[i] = FALSE
    /\ QuorumCheck(votesGranted[i], i)
    /\ state' = [state EXCEPT ![i] = Leader]
    /\ nextIndex'  = [nextIndex  EXCEPT ![i] = [j \in Server |-> LastLogIndex(i) + 1]]
    /\ matchIndex' = [matchIndex EXCEPT ![i] = [j \in Server |-> 0]]
    /\ leaderContact' = [leaderContact EXCEPT ![i] = {}]
    \* Scenario 1: become_leader resets follower lease (node.cpp:1949)
    \* This means the leader's followerLease is always FALSE,
    \* so it always grants PreVote requests!
    /\ followerLease' = [followerLease EXCEPT ![i] = FALSE]
    /\ disruptedLeader' = [disruptedLeader EXCEPT ![i] = Nil]
    /\ UNCHANGED <<currentTerm, votedFor, logVars, candidateVars, messages,
                   persistVars, configVars>>

----
\* Log Replication Actions
----

\* Leader i appends a client request to its log.
ClientRequest(i) ==
    /\ state[i] = Leader
    /\ LET entry == [term |-> currentTerm[i], type |-> ValueEntry, config |-> {}]
       IN log' = [log EXCEPT ![i] = Append(@, entry)]
    /\ UNCHANGED <<serverVars, commitIndex, leaderVars, candidateVars, messages,
                   leaseVars, persistVars, configVars>>

\* Leader i sends AppendEntries with log entries to server j.
\* Reference: replicator.cpp:199-282 (_send_entries / replicateTo)
ReplicateEntries(i, j) ==
    /\ state[i] = Leader
    /\ i /= j
    /\ LET prevIdx  == nextIndex[i][j] - 1
           prevTerm == LogTerm(i, prevIdx)
           lastIdx  == LastLogIndex(i)
           entries  == IF nextIndex[i][j] > lastIdx THEN <<>>
                       ELSE SubSeq(log[i], nextIndex[i][j], lastIdx)
       IN Send([mtype        |-> AppendEntriesRequest,
                msubtype     |-> "replicate",
                mterm        |-> currentTerm[i],
                mprevLogIndex |-> prevIdx,
                mprevLogTerm |-> prevTerm,
                mentries     |-> entries,
                mcommitIndex |-> commitIndex[i],
                msource      |-> i,
                mdest        |-> j])
    /\ UNCHANGED <<serverVars, logVars, leaderVars, candidateVars,
                   leaseVars, persistVars, configVars>>

\* Leader i sends heartbeat (empty AppendEntries) to server j.
\* Reference: replicator.cpp:385-439
SendHeartbeat(i, j) ==
    /\ state[i] = Leader
    /\ i /= j
    /\ Send([mtype        |-> AppendEntriesRequest,
             msubtype     |-> "heartbeat",
             mterm        |-> currentTerm[i],
             mprevLogIndex |-> 0,
             mprevLogTerm |-> 0,
             mentries     |-> <<>>,
             mcommitIndex |-> commitIndex[i],
             msource      |-> i,
             mdest        |-> j])
    /\ UNCHANGED <<serverVars, logVars, leaderVars, candidateVars,
                   leaseVars, persistVars, configVars>>

\* Leader i sends InstallSnapshot to server j.
\* Reference: replicator.cpp:811-869 (_install_snapshot)
\* Sent when follower is too far behind for log replication.
SendInstallSnapshot(i, j) ==
    /\ state[i] = Leader
    /\ i /= j
    /\ Send([mtype    |-> InstallSnapshotRequest,
             mterm    |-> currentTerm[i],
             msource  |-> i,
             mdest    |-> j])
    /\ UNCHANGED <<serverVars, logVars, leaderVars, candidateVars,
                   leaseVars, persistVars, configVars>>

\* Server i handles an AppendEntriesRequest m.
\* Reference: node.cpp:1441-1578 (appendEntries / handle_append_entries_request)
HandleAppendEntriesRequest(i, m) ==
    /\ m.mtype = AppendEntriesRequest
    /\ m.mdest = i
    /\ LET mterm   == m.mterm
           logOk   == \/ m.mprevLogIndex = 0
                      \/ /\ m.mprevLogIndex > 0
                         /\ m.mprevLogIndex <= LastLogIndex(i)
                         /\ LogTerm(i, m.mprevLogIndex) = m.mprevLogTerm
       IN
       \/ \* Reject: term too low
          /\ mterm < currentTerm[i]
          /\ Reply([mtype        |-> AppendEntriesResponse,
                    msubtype     |-> m.msubtype,
                    mterm        |-> currentTerm[i],
                    msuccess     |-> FALSE,
                    mmatchIndex  |-> 0,
                    msource      |-> i,
                    mdest        |-> m.msource], m)
          /\ UNCHANGED <<serverVars, logVars, leaderVars, candidateVars,
                         leaseVars, persistVars, configVars>>

       \/ \* Reject: log inconsistency
          /\ mterm >= currentTerm[i]
          /\ ~logOk
          /\ Reply([mtype        |-> AppendEntriesResponse,
                    msubtype     |-> m.msubtype,
                    mterm        |-> mterm,
                    msuccess     |-> FALSE,
                    mmatchIndex  |-> 0,
                    msource      |-> i,
                    mdest        |-> m.msource], m)
          /\ currentTerm' = [currentTerm EXCEPT ![i] = mterm]
          /\ state' = [state EXCEPT ![i] = Follower]
          /\ votedFor' = IF mterm > currentTerm[i]
                         THEN [votedFor EXCEPT ![i] = Nil]
                         ELSE votedFor
          /\ IF mterm > currentTerm[i]
             THEN persistedTerm' = [persistedTerm EXCEPT ![i] = mterm]
             ELSE UNCHANGED persistedTerm
          \* Renew follower lease on receiving from leader
          /\ followerLease' = [followerLease EXCEPT ![i] = TRUE]
          /\ UNCHANGED <<logVars, leaderVars, candidateVars,
                         leaderContact, disruptedLeader,
                         persistedVotedFor, pendingPersist, configVars>>

       \/ \* Accept: log matches at prevLogIndex
          /\ mterm >= currentTerm[i]
          /\ logOk
          /\ LET newLog == IF Len(m.mentries) > 0
                           THEN SubSeq(log[i], 1, m.mprevLogIndex) \o m.mentries
                           ELSE log[i]
                 newLastIdx == Len(newLog)
                 newCommitIdx == IF m.mcommitIndex > commitIndex[i]
                                 THEN Min(m.mcommitIndex, newLastIdx)
                                 ELSE commitIndex[i]
             IN
             /\ log' = [log EXCEPT ![i] = newLog]
             /\ commitIndex' = [commitIndex EXCEPT ![i] = newCommitIdx]
             \* Update config from log
             /\ config' = [config EXCEPT ![i] = LatestConfigIn(newLog, newCommitIdx)]
             /\ Reply([mtype        |-> AppendEntriesResponse,
                       msubtype     |-> m.msubtype,
                       mterm        |-> mterm,
                       msuccess     |-> TRUE,
                       mmatchIndex  |-> newLastIdx,
                       msource      |-> i,
                       mdest        |-> m.msource], m)
          /\ currentTerm' = [currentTerm EXCEPT ![i] = mterm]
          /\ state' = [state EXCEPT ![i] = Follower]
          /\ votedFor' = IF mterm > currentTerm[i]
                         THEN [votedFor EXCEPT ![i] = Nil]
                         ELSE votedFor
          /\ IF mterm > currentTerm[i]
             THEN persistedTerm' = [persistedTerm EXCEPT ![i] = mterm]
             ELSE UNCHANGED persistedTerm
          \* Renew follower lease: leader is alive
          \* Reference: lease.cpp:102-105 (FollowerLease::renew)
          /\ followerLease' = [followerLease EXCEPT ![i] = TRUE]
          /\ UNCHANGED <<leaderVars, candidateVars,
                         leaderContact, disruptedLeader,
                         persistedVotedFor, pendingPersist, newConfig>>

\* Server i handles InstallSnapshotRequest m.
\* Reference: snapshot_executor.cpp (install_snapshot)
HandleInstallSnapshotRequest(i, m) ==
    /\ m.mtype = InstallSnapshotRequest
    /\ m.mdest = i
    /\ \/ \* Reject: term too low
          /\ m.mterm < currentTerm[i]
          /\ Reply([mtype   |-> InstallSnapshotResponse,
                    mterm   |-> currentTerm[i],
                    msuccess |-> FALSE,
                    msource |-> i,
                    mdest   |-> m.msource], m)
          /\ UNCHANGED <<serverVars, logVars, leaderVars, candidateVars,
                         leaseVars, persistVars, configVars>>
       \/ \* Accept
          /\ m.mterm >= currentTerm[i]
          /\ currentTerm' = [currentTerm EXCEPT ![i] = m.mterm]
          /\ state' = [state EXCEPT ![i] = Follower]
          /\ votedFor' = IF m.mterm > currentTerm[i]
                         THEN [votedFor EXCEPT ![i] = Nil]
                         ELSE votedFor
          /\ IF m.mterm > currentTerm[i]
             THEN persistedTerm' = [persistedTerm EXCEPT ![i] = m.mterm]
             ELSE UNCHANGED persistedTerm
          /\ followerLease' = [followerLease EXCEPT ![i] = TRUE]
          /\ Reply([mtype   |-> InstallSnapshotResponse,
                    mterm   |-> m.mterm,
                    msuccess |-> TRUE,
                    msource |-> i,
                    mdest   |-> m.msource], m)
          /\ UNCHANGED <<logVars, leaderVars, candidateVars,
                         leaderContact, disruptedLeader,
                         persistedVotedFor, pendingPersist, configVars>>

\* Leader i handles response from the REPLICATE path.
\* Reference: replicator.cpp:359-500 (_on_rpc_returned)
\* Key: CHECKS resp.Term on failure path (line 419-435).
\*      On success path, checks term equality but does NOT step down (line 472-479).
HandleReplicateResponse(i, m) ==
    /\ m.mtype = AppendEntriesResponse
    /\ m.msubtype = "replicate"
    /\ m.mdest = i
    /\ state[i] = Leader
    /\ \/ \* Higher term on failure: step down (replicator.cpp:419-435)
          /\ m.mterm > currentTerm[i]
          /\ currentTerm' = [currentTerm EXCEPT ![i] = m.mterm]
          /\ state' = [state EXCEPT ![i] = Follower]
          /\ votedFor' = [votedFor EXCEPT ![i] = Nil]
          /\ persistedTerm' = [persistedTerm EXCEPT ![i] = m.mterm]
          /\ leaderContact' = [leaderContact EXCEPT ![i] = {}]
          /\ followerLease' = [followerLease EXCEPT ![i] = FALSE]
          /\ Discard(m)
          /\ UNCHANGED <<logVars, leaderVars, candidateVars,
                         disruptedLeader, persistedVotedFor, pendingPersist, configVars>>

       \/ \* Scenario 2 (partial): success with mismatched term
          \* replicator.cpp:472-479 -- logs error, resets, but does NOT step down
          /\ ~m.msuccess
          /\ m.mterm /= currentTerm[i]
          /\ m.mterm < currentTerm[i]   \* stale
          /\ Discard(m)
          /\ UNCHANGED <<serverVars, logVars, leaderVars, candidateVars,
                         leaseVars, persistVars, configVars>>

       \/ \* Current term response
          /\ m.mterm = currentTerm[i]
          /\ IF m.msuccess
             THEN /\ nextIndex'  = [nextIndex  EXCEPT ![i][m.msource] = m.mmatchIndex + 1]
                  /\ matchIndex' = [matchIndex EXCEPT ![i][m.msource] = m.mmatchIndex]
                  /\ leaderContact' = [leaderContact EXCEPT ![i] = @ \cup {m.msource}]
             ELSE /\ nextIndex' = [nextIndex EXCEPT ![i][m.msource] = Max(1, nextIndex[i][m.msource] - 1)]
                  /\ UNCHANGED <<matchIndex, leaderContact>>
          /\ Discard(m)
          /\ UNCHANGED <<serverVars, logVars, candidateVars,
                         followerLease, disruptedLeader, persistVars, configVars>>

\* Leader i handles response from the HEARTBEAT path.
\* Reference: replicator.cpp:279-333 (_on_heartbeat_returned)
\* Key: DOES check resp.Term (line 315-333) and steps down.
HandleHeartbeatResponse(i, m) ==
    /\ m.mtype = AppendEntriesResponse
    /\ m.msubtype = "heartbeat"
    /\ m.mdest = i
    /\ state[i] = Leader
    /\ \/ \* Higher term: step down (replicator.cpp:315-333)
          /\ m.mterm > currentTerm[i]
          /\ currentTerm' = [currentTerm EXCEPT ![i] = m.mterm]
          /\ state' = [state EXCEPT ![i] = Follower]
          /\ votedFor' = [votedFor EXCEPT ![i] = Nil]
          /\ persistedTerm' = [persistedTerm EXCEPT ![i] = m.mterm]
          /\ leaderContact' = [leaderContact EXCEPT ![i] = {}]
          /\ followerLease' = [followerLease EXCEPT ![i] = FALSE]
          /\ Discard(m)
          /\ UNCHANGED <<logVars, leaderVars, candidateVars,
                         disruptedLeader, persistedVotedFor, pendingPersist, configVars>>
       \/ \* Normal: record contact for lease
          /\ m.mterm <= currentTerm[i]
          /\ leaderContact' = [leaderContact EXCEPT ![i] = @ \cup {m.msource}]
          /\ Discard(m)
          /\ UNCHANGED <<serverVars, logVars, leaderVars, candidateVars,
                         followerLease, disruptedLeader, persistVars, configVars>>

\* Leader i handles InstallSnapshot response.
\* Reference: replicator.cpp:870-933 (_on_install_snapshot_returned)
\*
\* *** SCENARIO 2: NO TERM CHECK ***
\* Comment at line 912: "Let heartbeat do step down"
\* Unlike all other response handlers, this does NOT check response.term().
\* A snapshot response with higher term will NOT trigger step-down.
HandleInstallSnapshotResponse(i, m) ==
    /\ m.mtype = InstallSnapshotResponse
    /\ m.mdest = i
    /\ state[i] = Leader
    \* *** BUG (Scenario 2): No term check! ***
    \* replicator.cpp:895-919 -- no comparison of response.term() vs r._options.term
    \* Leader unconditionally processes the response.
    /\ IF m.msuccess
       THEN leaderContact' = [leaderContact EXCEPT ![i] = @ \cup {m.msource}]
       ELSE UNCHANGED leaderContact
    /\ Discard(m)
    /\ UNCHANGED <<serverVars, logVars, leaderVars, candidateVars,
                   followerLease, disruptedLeader, persistVars, configVars>>

\* Leader i advances commit index based on quorum replication.
\* Reference: ballot_box.cpp:49-96 (commit_at)
AdvanceCommitIndex(i) ==
    /\ state[i] = Leader
    /\ LET Agree(idx) == {i} \cup {s \in Server : matchIndex[i][s] >= idx}
           agreeIdxs == {idx \in (commitIndex[i]+1)..LastLogIndex(i) :
                          /\ QuorumCheck(Agree(idx), i)
                          /\ log[i][idx].term = currentTerm[i]}
       IN
       /\ agreeIdxs /= {}
       /\ LET newCommitIdx == SetMax(agreeIdxs)
          IN
          \* Scenario 4: force-commit of preceding entries
          \* ballot_box.cpp:79-88: "not well proved right now"
          \* When a config change entry commits, all preceding entries
          \* are force-committed even if they didn't individually have quorum.
          /\ commitIndex' = [commitIndex EXCEPT ![i] = newCommitIdx]
          /\ config' = [config EXCEPT ![i] = LatestConfigIn(log[i], newCommitIdx)]
          \* If config change committed, clear pending config
          /\ newConfig' = IF \E idx \in (commitIndex[i]+1)..newCommitIdx :
                               log[i][idx].type = ConfigEntry
                          THEN [newConfig EXCEPT ![i] = Nil]
                          ELSE newConfig
    /\ UNCHANGED <<serverVars, log, leaderVars, candidateVars, messages,
                   leaseVars, persistVars>>

----
\* Leader Lease Check (Scenario 1)
----

\* Leader i checks if its lease is still valid.
\* Reference: lease.cpp:58-82 (LeaderLease::get_lease_info)
\* If contacted followers + self don't form a quorum, leader steps down.
CheckLeaderLease(i) ==
    /\ state[i] = Leader
    /\ LET contacted == leaderContact[i] \cup {i}
       IN
       /\ IF QuorumCheck(contacted, i)
          THEN \* Lease valid: reset contacts for next period
               /\ UNCHANGED state
               /\ leaderContact' = [leaderContact EXCEPT ![i] = {}]
          ELSE \* Lease expired: step down
               /\ state' = [state EXCEPT ![i] = Follower]
               /\ leaderContact' = [leaderContact EXCEPT ![i] = {}]
    /\ UNCHANGED <<currentTerm, votedFor, logVars, leaderVars, candidateVars,
                   messages, followerLease, disruptedLeader, persistVars, configVars>>

\* Follower lease expires (models time passing).
\* Reference: lease.cpp:129-132 (FollowerLease::expired)
FollowerLeaseExpire(i) ==
    /\ followerLease[i] = TRUE
    /\ followerLease' = [followerLease EXCEPT ![i] = FALSE]
    /\ UNCHANGED <<serverVars, logVars, leaderVars, candidateVars, messages,
                   leaderContact, disruptedLeader, persistVars, configVars>>

----
\* Configuration Change Actions (Scenario 4)
----

\* Leader i proposes a configuration change.
\* Reference: node.cpp:3292-3325 (ConfigurationCtx::next_stage)
\* Single-peer change skips joint consensus (node.cpp:3296-3301).
ProposeConfigChange(i, s) ==
    /\ state[i] = Leader
    /\ newConfig[i] = Nil   \* one at a time
    /\ config[i] = LatestConfigIn(log[i], LastLogIndex(i))  \* no pending
    /\ \/ /\ s \notin config[i]   \* add voter
          /\ s \in Server
       \/ /\ s \in config[i]      \* remove voter
          /\ Cardinality(config[i]) > 1
    /\ LET nc == IF s \in config[i]
                 THEN config[i] \ {s}
                 ELSE config[i] \cup {s}
           entry == [term |-> currentTerm[i], type |-> ConfigEntry, config |-> nc]
       IN
       /\ log' = [log EXCEPT ![i] = Append(@, entry)]
       /\ newConfig' = [newConfig EXCEPT ![i] = nc]
    /\ UNCHANGED <<serverVars, commitIndex, leaderVars, candidateVars, messages,
                   leaseVars, persistVars, config>>

----
\* Crash and Recovery (Scenario 3)
----

\* Server i crashes. All volatile state is lost.
\* Recovers from persisted state.
\* Scenario 3: if pendingPersist was TRUE (RPCs sent but not persisted),
\* the node recovers with OLD term/votedFor from disk.
Crash(i) ==
    /\ state' = [state EXCEPT ![i] = Follower]
    \* Volatile state reset
    /\ commitIndex'      = [commitIndex      EXCEPT ![i] = 0]
    /\ nextIndex'        = [nextIndex        EXCEPT ![i] = [j \in Server |-> 1]]
    /\ matchIndex'       = [matchIndex       EXCEPT ![i] = [j \in Server |-> 0]]
    /\ votesGranted'     = [votesGranted     EXCEPT ![i] = {}]
    /\ preVotesGranted'  = [preVotesGranted  EXCEPT ![i] = {}]
    /\ leaderContact'    = [leaderContact    EXCEPT ![i] = {}]
    /\ followerLease'    = [followerLease    EXCEPT ![i] = FALSE]
    /\ disruptedLeader'  = [disruptedLeader  EXCEPT ![i] = Nil]
    \* Recover from persisted state (Scenario 3)
    \* If pendingPersist was TRUE, persistedTerm/persistedVotedFor
    \* are STALE -- this is the crash window in elect_self
    /\ currentTerm' = [currentTerm EXCEPT ![i] = persistedTerm[i]]
    /\ votedFor'    = [votedFor    EXCEPT ![i] = persistedVotedFor[i]]
    /\ pendingPersist' = [pendingPersist EXCEPT ![i] = FALSE]
    \* Recompute config from persisted log
    /\ config'    = [config    EXCEPT ![i] = LatestConfigIn(log[i], Len(log[i]))]
    /\ newConfig' = [newConfig EXCEPT ![i] = Nil]
    \* log and persisted state survive
    /\ UNCHANGED <<log, messages, persistedTerm, persistedVotedFor>>

----
\* Network failures
----

LoseMessage(m) ==
    /\ m \in DOMAIN messages
    /\ Discard(m)
    /\ UNCHANGED <<serverVars, logVars, leaderVars, candidateVars,
                   leaseVars, persistVars, configVars>>

DropStaleMessage(m) ==
    /\ m \in DOMAIN messages
    /\ \/ /\ m.mtype \in {PreVoteRequest, PreVoteResponse,
                           RequestVoteRequest, RequestVoteResponse,
                           AppendEntriesRequest, AppendEntriesResponse,
                           InstallSnapshotRequest, InstallSnapshotResponse}
          /\ m.mterm < currentTerm[m.mdest]
    /\ Discard(m)
    /\ UNCHANGED <<serverVars, logVars, leaderVars, candidateVars,
                   leaseVars, persistVars, configVars>>

----
\* Spec
----

Next ==
    \/ \E i \in Server :
        \/ PreVote(i)
        \/ ElectSelf(i)
        \/ CompletePersistElectSelf(i)
        \/ BecomeLeader(i)
        \/ ClientRequest(i)
        \/ CheckLeaderLease(i)
        \/ FollowerLeaseExpire(i)
        \/ AdvanceCommitIndex(i)
        \/ Crash(i)
    \/ \E i, j \in Server :
        \/ ReplicateEntries(i, j)
        \/ SendHeartbeat(i, j)
        \/ SendInstallSnapshot(i, j)
        \/ ProposeConfigChange(i, j)
    \/ \E m \in DOMAIN messages :
        \/ HandlePreVoteRequest(m.mdest, m)
        \/ HandlePreVoteResponse(m.mdest, m)
        \/ HandleRequestVoteRequest(m.mdest, m)
        \/ HandleRequestVoteResponse(m.mdest, m)
        \/ HandleAppendEntriesRequest(m.mdest, m)
        \/ HandleReplicateResponse(m.mdest, m)
        \/ HandleHeartbeatResponse(m.mdest, m)
        \/ HandleInstallSnapshotRequest(m.mdest, m)
        \/ HandleInstallSnapshotResponse(m.mdest, m)
        \/ DropStaleMessage(m)
        \/ LoseMessage(m)

Spec == Init /\ [][Next]_vars

----
\* Invariants
----

\* Standard Raft: at most one leader per term.
ElectionSafety ==
    \A s1, s2 \in Server :
        (state[s1] = Leader /\ state[s2] = Leader /\ currentTerm[s1] = currentTerm[s2])
        => s1 = s2

\* Standard Raft: if two logs have an entry with the same index and term,
\* the logs are identical up to that point.
LogMatching ==
    \A s1, s2 \in Server :
        \A idx \in 1..Min(LastLogIndex(s1), LastLogIndex(s2)) :
            log[s1][idx].term = log[s2][idx].term =>
                \A k \in 1..idx : log[s1][k].term = log[s2][k].term

\* Standard Raft: a committed entry appears in all future leaders' logs.
LeaderCompleteness ==
    \A s1, s2 \in Server :
        (state[s1] = Leader /\ commitIndex[s2] > 0) =>
            \A idx \in 1..commitIndex[s2] :
                /\ idx <= LastLogIndex(s1)
                /\ log[s1][idx].term = log[s2][idx].term

\* Scenario 1: Lease implies leadership safety.
\* If a leader's lease check passes, a real quorum of voters
\* actually has term <= leader's term.
LeaseImpliesLeadership ==
    \A s \in Server :
        state[s] = Leader =>
            LET contacted == leaderContact[s] \cup {s}
            IN QuorumCheck(contacted, s) =>
               LET loyal == {f \in contacted : currentTerm[f] <= currentTerm[s]}
               IN QuorumCheck(loyal, s)

\* Scenario 1: PreVote should not disrupt stable leader.
\* If there exists a leader with a valid lease, no other server
\* should be able to become Candidate in a higher term.
NoLeaseBypassWithoutDisruption ==
    \A s \in Server :
        state[s] = Leader =>
            \A c \in Server :
                (state[c] = Candidate /\ currentTerm[c] > currentTerm[s]) =>
                    \* The candidate's term is justified by the leader stepping down
                    \/ currentTerm[s] < currentTerm[c]
                    \/ s = c

\* Scenario 2: Term discovery completeness.
\* A leader that has received a snapshot response from a follower
\* with higher term should eventually step down.
\* (This cannot be checked as a state invariant directly -- it would
\*  require temporal logic. We check a weaker version:
\*  no phantom contacts from snapshot responses.)
NoPhantomSnapshotContact ==
    \A s \in Server :
        state[s] = Leader =>
            \A f \in leaderContact[s] :
                currentTerm[f] <= currentTerm[s]

\* Scenario 3: Vote safety across crashes.
\* A node never votes for two different candidates in the same term,
\* even across crashes.
VoteSafetyAcrossCrash ==
    \A s \in Server :
        persistedVotedFor[s] /= Nil =>
            votedFor[s] \in {Nil, persistedVotedFor[s]}
            \/ currentTerm[s] > persistedTerm[s]

\* Scenario 4: Configuration change safety.
\* At most one uncommitted config change at a time.
ConfigChangeSafety ==
    \A s \in Server :
        state[s] = Leader =>
            LET configIndices == {idx \in (commitIndex[s]+1)..LastLogIndex(s) :
                                    log[s][idx].type = ConfigEntry}
            IN Cardinality(configIndices) <= 1

=============================================================================
__SPECULAR_FILE_END__
cat > 'skills/spec_generation/examples/braft/instrumentation-spec.md' <<'__SPECULAR_FILE_END__'
# Instrumentation Spec: brpc/braft

Action-to-code mapping for trace harness generation. Each spec action maps to one or more source code locations where trace events must be emitted.

## Section 1: Trace Event Schema

### Event Envelope

```json
{
  "tag": "trace",
  "ts": "<monotonic_ns>",
  "event": {
    "name": "<spec_action_name>",
    "nid": "<server_id>",
    "state": {
      "term": "<int64>",
      "role": "<Follower|Candidate|Leader>",
      "votedFor": "<server_id|empty_string>",
      "commitIndex": "<int64>",
      "lastLogIndex": "<int64>",
      "lastLogTerm": "<int64>"
    },
    "msg": {
      "from": "<server_id>",
      "to": "<server_id>",
      "term": "<int64>",
      ...message-specific fields...
    }
  }
}
```

### State Fields (captured at every event)

| Impl Field | TLA+ Variable | Getter |
|-----------|---------------|--------|
| `_current_term` | `currentTerm` | `NodeImpl::_current_term` (under `_mutex`) |
| `_state` | `state` | `state2str(NodeImpl::_state)` |
| `_voted_id` | `votedFor` | `NodeImpl::_voted_id.to_string()` (empty if unset) |
| `_ballot_box->last_committed_index()` | `commitIndex` | `BallotBox::last_committed_index()` |
| `_log_manager->last_log_index()` | `lastLogIndex` | `LogManager::last_log_index()` |
| `last_log_id.term` | `lastLogTerm` | via `LogManager::get_term(last_log_index())` |

## Section 2: Action-to-Code Mapping

### 2.1 PreVote

| Field | Value |
|-------|-------|
| **Spec action** | `PreVote` |
| **Code location** | `node.cpp:1658-1660` (pre_vote, after _pre_vote_ctx initialization) |
| **Trigger point** | After `_pre_vote_ctx.init()` and before sending RPCs |
| **Trace event name** | `PreVote` |
| **Fields** | state snapshot only (no msg fields) |
| **Notes** | PreVote does NOT change term or votedFor; snapshot is pre-action state |

### 2.2 HandlePreVoteRequest

| Field | Value |
|-------|-------|
| **Spec action** | `HandlePreVoteRequest` |
| **Code location** | `node.cpp:2109-2174` (handle_pre_vote_request, before return) |
| **Trigger point** | After decision is made, before response is sent |
| **Trace event name** | `HandlePreVoteRequest` |
| **Fields** | `msg.from` = candidate_id, `msg.to` = self, `msg.term` = request.term(), `msg.granted` = response.granted(), `msg.rejectedByLease` = response.rejected_by_lease() |
| **Notes** | State snapshot is POST-action (after any term update). `msg.from` is the PreVote candidate. |

### 2.3 HandlePreVoteResponse

| Field | Value |
|-------|-------|
| **Spec action** | `HandlePreVoteResponse` |
| **Code location** | `node.cpp:1503-1581` (handle_pre_vote_response, after processing) |
| **Trigger point** | After vote counting / step_down decision |
| **Trace event name** | `HandlePreVoteResponse` |
| **Fields** | `msg.from` = peer_id (responder), `msg.to` = self, `msg.granted` = response.granted() |
| **Notes** | Also emit on RPC error (OnPreVoteRPCDone::Run, cntl.ErrorCode() != 0) for transport failure cases |

### 2.4 BecomeCandidate (ElectSelf)

| Field | Value |
|-------|-------|
| **Spec action** | `ElectSelf` |
| **Code location** | `node.cpp:1705-1710` (elect_self, after in-memory state update) |
| **Trigger point** | After `_current_term++`, `_state = STATE_CANDIDATE`, `_voted_id = _server_id`, BEFORE RPCs sent |
| **Trace event name** | `BecomeCandidate` |
| **Fields** | state snapshot only |
| **Notes** | State snapshot captures new term/candidate state. RPCs are sent AFTER this point (line 1735). Persist happens even later (line 1738). |

### 2.5 HandleRequestVoteRequest

| Field | Value |
|-------|-------|
| **Spec action** | `HandleRequestVoteRequest` |
| **Code location** | `node.cpp:2176-2289` (handle_request_vote_request, before return) |
| **Trigger point** | After persist (if grant) and before response is sent on the wire |
| **Trace event name** | `HandleRequestVoteRequest` |
| **Fields** | `msg.from` = candidate_id, `msg.to` = self, `msg.term` = request.term(), `msg.granted` = response.granted() |
| **Notes** | On grant path, state snapshot is AFTER persist (line 2271). Captures votedFor = candidate_id. |

### 2.6 HandleRequestVoteResponse

| Field | Value |
|-------|-------|
| **Spec action** | `HandleRequestVoteResponse` |
| **Code location** | `node.cpp:1394-1460` (handle_request_vote_response, after processing) |
| **Trigger point** | After vote counting / step_down |
| **Trace event name** | `HandleRequestVoteResponse` |
| **Fields** | `msg.from` = peer_id, `msg.to` = self, `msg.granted` = response.granted() |
| **Notes** | Self-vote is logged as `msg.from == msg.to`. Transport failure: emit from OnRequestVoteRPCDone::Run on error. |

### 2.7 BecomeLeader

| Field | Value |
|-------|-------|
| **Spec action** | `BecomeLeader` |
| **Code location** | `node.cpp:1940-1975` (become_leader, after state = Leader) |
| **Trigger point** | After `_state = STATE_LEADER` and `_follower_lease.reset()` |
| **Trace event name** | `BecomeLeader` |
| **Fields** | state snapshot only |
| **Notes** | Follower lease is reset at line 1949 — snapshot must capture AFTER this point. |

### 2.8 SendReplicateEntries

| Field | Value |
|-------|-------|
| **Spec action** | `ReplicateEntries` |
| **Code location** | `replicator.cpp:199-282` (_send_entries, after building AppendEntries request) |
| **Trigger point** | Before RPC send |
| **Trace event name** | `SendReplicateEntries` |
| **Fields** | `msg.from` = leader, `msg.to` = peer, `msg.term` = request.term(), `msg.prevLogIndex` = request.prev_log_index() |
| **Notes** | Distinguish from heartbeat by presence of `prevLogIndex` field (>= 1 for replicate). |

### 2.9 SendHeartbeat

| Field | Value |
|-------|-------|
| **Spec action** | `SendHeartbeat` |
| **Code location** | `replicator.cpp:385-395` (heartbeat, after building request) |
| **Trigger point** | Before RPC send |
| **Trace event name** | `SendHeartbeat` |
| **Fields** | `msg.from` = leader, `msg.to` = peer, `msg.term` = request.term() |
| **Notes** | Heartbeat does NOT include prevLogIndex. Omit field to distinguish from replicate in trace spec. |

### 2.10 SendInstallSnapshot

| Field | Value |
|-------|-------|
| **Spec action** | `SendInstallSnapshot` |
| **Code location** | `replicator.cpp:811-869` (_install_snapshot, before RPC send) |
| **Trigger point** | Before `cntl.request_attachment().append()` / RPC issue |
| **Trace event name** | `SendInstallSnapshot` |
| **Fields** | `msg.from` = leader, `msg.to` = peer, `msg.term` = request.term() |

### 2.11 HandleAppendEntriesRequest

| Field | Value |
|-------|-------|
| **Spec action** | `HandleAppendEntriesRequest` |
| **Code location** | `node.cpp:1441-1578` (handle_append_entries_request, before response) |
| **Trigger point** | After log append/truncation and commitIndex update, before response send |
| **Trace event name** | `HandleAppendEntriesRequest` |
| **Fields** | `msg.from` = leader_id, `msg.to` = self, `msg.term` = request.term(), `msg.prevLogIndex` = request.prev_log_index() (omit if 0 for heartbeat) |
| **Notes** | Post-state includes updated commitIndex and lastLogIndex. |

### 2.12 HandleReplicateResponse

| Field | Value |
|-------|-------|
| **Spec action** | `HandleReplicateResponse` |
| **Code location** | `replicator.cpp:359-500` (_on_rpc_returned, after processing) |
| **Trigger point** | After matchIndex/nextIndex update or step_down |
| **Trace event name** | `HandleReplicateResponse` |
| **Fields** | `msg.from` = peer, `msg.to` = leader, `msg.term` = response.term(), `msg.success` = response.success(), `msg.matchIndex` (on success) |
| **Notes** | State snapshot from leader node (via `node->` access after `increase_term_to` if stepped down). |

### 2.13 HandleHeartbeatResponse

| Field | Value |
|-------|-------|
| **Spec action** | `HandleHeartbeatResponse` |
| **Code location** | `replicator.cpp:279-333` (_on_heartbeat_returned, after processing) |
| **Trigger point** | After term check and lease contact update |
| **Trace event name** | `HandleHeartbeatResponse` |
| **Fields** | `msg.from` = peer, `msg.to` = leader, `msg.term` = response.term() |
| **Notes** | This handler DOES check term (unlike snapshot response). |

### 2.14 HandleInstallSnapshotRequest

| Field | Value |
|-------|-------|
| **Spec action** | `HandleInstallSnapshotRequest` |
| **Code location** | `snapshot_executor.cpp` (install_snapshot, after decision) |
| **Trigger point** | After term check and accept/reject decision |
| **Trace event name** | `HandleInstallSnapshotRequest` |
| **Fields** | `msg.from` = leader, `msg.to` = self, `msg.term` = request.term() |

### 2.15 HandleInstallSnapshotResponse

| Field | Value |
|-------|-------|
| **Spec action** | `HandleInstallSnapshotResponse` |
| **Code location** | `replicator.cpp:870-933` (_on_install_snapshot_returned, after processing) |
| **Trigger point** | After success/failure handling, before _send_entries() |
| **Trace event name** | `HandleInstallSnapshotResponse` |
| **Fields** | `msg.from` = peer, `msg.to` = leader, `msg.term` = response.term(), `msg.success` = response.success() |
| **Notes** | **SCENARIO 2**: This handler does NOT check response.term(). The trace captures the term but the spec action does not use it for step-down. |

### 2.16 AdvanceCommitIndex

| Field | Value |
|-------|-------|
| **Spec action** | `AdvanceCommitIndex` |
| **Code location** | `ballot_box.cpp:49-96` (commit_at, after _last_committed_index update) |
| **Trigger point** | After commitIndex advances |
| **Trace event name** | `AdvanceCommitIndex` |
| **Fields** | state snapshot only |
| **Notes** | May be called from multiple threads (replicator bthreads). Capture under ballot_box mutex. |

### 2.17 ProposeConfigChange

| Field | Value |
|-------|-------|
| **Spec action** | `ProposeConfigChange` |
| **Code location** | `node.cpp:3292-3325` (ConfigurationCtx::next_stage) |
| **Trigger point** | After config entry appended to log |
| **Trace event name** | `ProposeConfigChange` |
| **Fields** | `msg.to` = target server being added/removed |
| **Notes** | Config change has multiple stages. Emit at each stage transition. |

### 2.18 CheckLeaderLease

| Field | Value |
|-------|-------|
| **Spec action** | `CheckLeaderLease` |
| **Code location** | `lease.cpp:58-82` (LeaderLease::get_lease_info) or `node.cpp` (check_dead_nodes) |
| **Trigger point** | After lease check result is determined |
| **Trace event name** | `CheckLeaderLease` |
| **Fields** | state snapshot only |
| **Notes** | Only emit when lease check actually runs (not every timer tick). |

## Section 3: Special Considerations

### 3.1 State Access Challenges

- **commitIndex**: `BallotBox::last_committed_index()` uses `memory_order_relaxed` load. For trace consistency, read under ballot_box mutex or use `memory_order_acquire`.
- **lastLogIndex/lastLogTerm**: `LogManager` has its own mutex. To get consistent snapshots, must coordinate with node mutex or accept slight inconsistency on async events (use weak validation in trace spec).
- **Persisted state**: `persistedTerm`/`persistedVotedFor` are not directly accessible. Shadow variables needed in `FileBasedSingleMetaStorage` or hook into `set_term_and_votedfor()`.

### 3.2 Concurrency and Event Ordering

- **Replicator bthreads**: Each peer has its own replicator bthread. Response handlers (_on_rpc_returned, _on_heartbeat_returned, _on_install_snapshot_returned) run in separate bthreads. Events from different replicators may interleave.
- **Log manager disk thread**: Disk writes are async. The trace may show `HandleAppendEntriesRequest` before the disk write completes.
- **Timer callbacks**: `election_timer`, `vote_timer`, `stepdown_timer`, `snapshot_timer` all run in timer threads. Their events may interleave with RPC handlers.
- **Node mutex serialization**: Most state transitions are serialized by `NodeImpl::_mutex`. Instrumentation points under this mutex have natural ordering. Points outside the mutex (replicator bthreads) require care.

### 3.3 Bootstrap State

braft initializes with `term=0`, empty log, and `state=Follower`. If a bootstrap configuration is provided, it writes a config entry at index 1 with term 1. The trace Init should capture the initial state after bootstrap completes.

For trace validation, if bootstrap writes a config entry, `TraceInit` should set `log` = `<<[term |-> 1, type |-> ConfigEntry, config |-> Server]>>` and `currentTerm` = 1.

### 3.4 Serialization Notes

- **PeerId serialization**: braft uses `ip:port:idx` format. For trace, extract a stable server ID (e.g., `s1`, `s2`, `s3`) from a mapping table.
- **Empty votedFor**: braft uses `PeerId::EMPTY_PEER` (all zeros). Serialize as empty string `""` in JSON; trace spec maps to `Nil`.
- **Config serialization**: Configuration is a set of PeerIds. Serialize as array of server IDs.
__SPECULAR_FILE_END__
cat > 'skills/spec_generation/examples/cometbft/MC.cfg' <<'__SPECULAR_FILE_END__'
SPECIFICATION MCSpec

CONSTANTS
    Server = {s1, s2, s3}
    MaxHeight = 2
    MaxRound = 2
    Nil = Nil
    NilVote = NilVote
    Values = {v1, v2}

    ProposalMsg = "ProposalMsg"
    PrevoteMsg = "PrevoteMsg"
    PrecommitMsg = "PrecommitMsg"

    StepNewHeight = "StepNewHeight"
    StepNewRound = "StepNewRound"
    StepPropose = "StepPropose"
    StepPrevote = "StepPrevote"
    StepPrevoteWait = "StepPrevoteWait"
    StepPrecommit = "StepPrecommit"
    StepPrecommitWait = "StepPrecommitWait"
    StepCommit = "StepCommit"

    ValidVE = "ValidVE"
    InvalidVE = "InvalidVE"
    NoVE = "NoVE"

    DuplicateVoteEv = "DuplicateVoteEv"

    \* MC bounds
    MaxTimeoutLimit = 5
    MaxCrashLimit = 2
    MaxLoseLimit = 3
    MaxInvalidVELimit = 2
    MaxMsgBufferLimit = 10

SYMMETRY Symmetry
VIEW ModelView
CONSTRAINT MsgBufferConstraint

INVARIANTS
    \* Standard safety
    ElectionSafety
    Validity
    LockSafety
    POLRoundValidity
    CommittedBlockDurability
    EvidenceUniqueness

    \* Structural
    RoundBound
    HeightBound
    LockedRoundBound
    ValidRoundBound
    LockConsistency
    ValidConsistency
    VoteCountBound
    DecisionStability
    CrashedNoTimeouts
    PrivvalConsistency

PROPERTIES
    MonotonicHeight
    MonotonicRound
    DecisionPermanence
__SPECULAR_FILE_END__
cat > 'skills/spec_generation/examples/cometbft/MC.tla' <<'__SPECULAR_FILE_END__'
--------------------------- MODULE MC ---------------------------
(*
 * Model checking specification for CometBFT consensus.
 *
 * Wraps the base spec with counter-bounded fault-injection actions.
 * Deterministic/reactive actions pass through unbounded.
 *
 * Counter-bounded actions (fault injection):
 *   - Timeout (propose, prevote, precommit)
 *   - Crash
 *   - LoseMessage
 *   - InvalidVE injection
 *
 * Unbounded actions (deterministic/reactive):
 *   - EnterNewRound, EnterPropose, EnterPrevote
 *   - EnterPrevoteWait, EnterPrecommit*, EnterPrecommitWait
 *   - EnterCommit, FinalizeCommit
 *   - ReceiveProposal, ReceivePrevote, ReceivePrecommit
 *   - RoundSkip*, Recover, DetectEquivocation
 *)

EXTENDS base

\* Access original (un-overridden) operator definitions.
cometbft == INSTANCE base

\* ============================================================================
\* CONSTRAINT CONSTANTS
\* ============================================================================

CONSTANT MaxTimeoutLimit       \* Max total timeout firings
CONSTANT MaxCrashLimit         \* Max total crash events
CONSTANT MaxLoseLimit          \* Max message loss events
CONSTANT MaxInvalidVELimit     \* Max invalid VE injections (Scenario 1)
CONSTANT MaxMsgBufferLimit     \* Max messages in flight

\* ============================================================================
\* CONSTRAINT VARIABLES
\* ============================================================================

VARIABLE faultCounters

faultVars == <<faultCounters>>

\* ============================================================================
\* COUNTER-BOUNDED FAULT-INJECTION ACTIONS
\* ============================================================================

\* --- Timeout actions (Scenario 2: bound non-deterministic timeout firing) ---

MCHandleTimeoutPropose(i) ==
    /\ faultCounters.timeout < MaxTimeoutLimit
    /\ cometbft!HandleTimeoutPropose(i)
    /\ faultCounters' = [faultCounters EXCEPT !.timeout = @ + 1]

MCHandleTimeoutPrevote(i) ==
    /\ faultCounters.timeout < MaxTimeoutLimit
    /\ cometbft!HandleTimeoutPrevote(i)
    /\ faultCounters' = [faultCounters EXCEPT !.timeout = @ + 1]

MCHandleTimeoutPrecommit(i) ==
    /\ faultCounters.timeout < MaxTimeoutLimit
    /\ cometbft!HandleTimeoutPrecommit(i)
    /\ faultCounters' = [faultCounters EXCEPT !.timeout = @ + 1]

\* --- Crash action (Scenario 3: bound crash events) ---

MCCrash(i) ==
    /\ faultCounters.crash < MaxCrashLimit
    /\ cometbft!Crash(i)
    /\ faultCounters' = [faultCounters EXCEPT !.crash = @ + 1]

\* --- Message loss (bound network unreliability) ---

MCLoseMessage(m) ==
    /\ faultCounters.lose < MaxLoseLimit
    /\ cometbft!LoseMessage(m)
    /\ faultCounters' = [faultCounters EXCEPT !.lose = @ + 1]

\* --- Invalid VE injection (Scenario 1: model Byzantine VE behavior) ---
\* Injects invalid vote extensions on specific servers.
\* Bug #5204: proposer self-verification skip + invalid VEs = deadlock

MCInjectInvalidVE(i) ==
    /\ faultCounters.invalidVE < MaxInvalidVELimit
    /\ voteExtension[i] = ValidVE
    /\ voteExtension' = [voteExtension EXCEPT ![i] = InvalidVE]
    /\ faultCounters' = [faultCounters EXCEPT !.invalidVE = @ + 1]
    /\ UNCHANGED <<consensusVars, proposalVars, lockVars, voteVars,
                   decisionVars, messages, veVerified, timeoutVars,
                   walVars, evidenceVars, proposerVars>>

\* ============================================================================
\* UNBOUNDED (DETERMINISTIC/REACTIVE) ACTIONS
\* ============================================================================

\* These actions are NOT bounded because they react to existing state.
\* Bounding them would prune valid state space.

MCEnterNewRound(i) ==
    /\ cometbft!EnterNewRound(i, round[i])
    /\ UNCHANGED faultVars

MCEnterPropose(i) ==
    /\ cometbft!EnterPropose(i)
    /\ UNCHANGED faultVars

MCEnterPrevote(i) ==
    /\ cometbft!EnterPrevote(i)
    /\ UNCHANGED faultVars

MCEnterPrevoteWait(i) ==
    /\ cometbft!EnterPrevoteWait(i)
    /\ UNCHANGED faultVars

MCEnterPrecommitNoPolka(i) ==
    /\ cometbft!EnterPrecommitNoPolka(i)
    /\ UNCHANGED faultVars

MCEnterPrecommitNilPolka(i) ==
    /\ cometbft!EnterPrecommitNilPolka(i)
    /\ UNCHANGED faultVars

MCEnterPrecommitRelockPolka(i) ==
    /\ cometbft!EnterPrecommitRelockPolka(i)
    /\ UNCHANGED faultVars

MCEnterPrecommitNewLockPolka(i) ==
    /\ cometbft!EnterPrecommitNewLockPolka(i)
    /\ UNCHANGED faultVars

MCEnterPrecommitUnknownPolka(i) ==
    /\ cometbft!EnterPrecommitUnknownPolka(i)
    /\ UNCHANGED faultVars

MCEnterPrecommitWait(i) ==
    /\ cometbft!EnterPrecommitWait(i)
    /\ UNCHANGED faultVars

MCEnterCommit(i) ==
    /\ cometbft!EnterCommit(i)
    /\ UNCHANGED faultVars

MCFinalizeCommit(i) ==
    /\ cometbft!FinalizeCommit(i)
    /\ UNCHANGED faultVars

MCRecover(i) ==
    /\ cometbft!Recover(i)
    /\ UNCHANGED faultVars

MCRoundSkipPrevote(i) ==
    /\ cometbft!RoundSkipPrevote(i)
    /\ UNCHANGED faultVars

MCRoundSkipPrecommit(i) ==
    /\ cometbft!RoundSkipPrecommit(i)
    /\ UNCHANGED faultVars

MCDetectEquivocation(i, j) ==
    /\ cometbft!DetectEquivocation(i, j)
    /\ UNCHANGED faultVars

\* --- Message handlers (unbounded: react to received messages) ---

MCReceiveProposal(i, m) ==
    /\ cometbft!ReceiveProposal(i, m)
    /\ UNCHANGED faultVars

MCReceivePrevote(i, m) ==
    /\ cometbft!ReceivePrevote(i, m)
    /\ UNCHANGED faultVars

MCReceivePrecommit(i, m) ==
    /\ cometbft!ReceivePrecommit(i, m)
    /\ UNCHANGED faultVars

\* ============================================================================
\* INITIALIZATION
\* ============================================================================

MCInit ==
    /\ Init
    /\ faultCounters = [
         timeout   |-> 0,
         crash     |-> 0,
         lose      |-> 0,
         invalidVE |-> 0]

\* Init with one server pre-injected with InvalidVE (for targeted VE testing)
MCInitVE ==
    /\ height          = [s \in Server |-> 1]
    /\ round           = [s \in Server |-> 0]
    /\ step            = [s \in Server |-> StepNewHeight]
    /\ proposal        = [s \in Server |-> Nil]
    /\ proposalBlock   = [s \in Server |-> Nil]
    /\ lockedRound     = [s \in Server |-> -1]
    /\ lockedValue     = [s \in Server |-> Nil]
    /\ validRound      = [s \in Server |-> -1]
    /\ validValue      = [s \in Server |-> Nil]
    /\ prevotes        = [s \in Server |-> [r \in 0..MaxRound |-> EmptyVoteMap]]
    /\ precommits      = [s \in Server |-> [r \in 0..MaxRound |-> EmptyVoteMap]]
    /\ decision        = [s \in Server |-> [h \in 1..MaxHeight |-> Nil]]
    /\ messages        = EmptyBag
    \* One server starts with InvalidVE (nondeterministic choice)
    /\ \E bad \in Server :
        voteExtension = [s \in Server |-> IF s = bad THEN InvalidVE ELSE ValidVE]
    /\ veVerified      = [s \in Server |-> [j \in Server |-> FALSE]]
    /\ timeoutScheduled = [s \in Server |-> {}]
    /\ walEntries      = [s \in Server |-> <<>>]
    /\ crashed         = [s \in Server |-> FALSE]
    /\ privvalLastSigned = [s \in Server |-> [height |-> 0, round |-> 0]]
    /\ pendingEvidence  = {}
    /\ committedEvidence = {}
    /\ proposerHistory  = [h \in 1..MaxHeight |-> Proposer(h, 0)]
    /\ faultCounters = [
         timeout   |-> 0,
         crash     |-> 0,
         lose      |-> 0,
         invalidVE |-> 1]

\* ============================================================================
\* NEXT STATE RELATION
\* ============================================================================

MCNextAsync(i) ==
    \* --- Round progression (unbounded) ---
    \/ MCEnterNewRound(i)
    \/ MCEnterPropose(i)
    \/ MCEnterPrevote(i)
    \/ MCEnterPrevoteWait(i)
    \* --- Precommit (unbounded, 5 paths) ---
    \/ MCEnterPrecommitNoPolka(i)
    \/ MCEnterPrecommitNilPolka(i)
    \/ MCEnterPrecommitRelockPolka(i)
    \/ MCEnterPrecommitNewLockPolka(i)
    \/ MCEnterPrecommitUnknownPolka(i)
    \/ MCEnterPrecommitWait(i)
    \* --- Commit (unbounded) ---
    \/ MCEnterCommit(i)
    \/ MCFinalizeCommit(i)
    \* --- Timeouts (bounded) ---
    \/ MCHandleTimeoutPropose(i)
    \/ MCHandleTimeoutPrevote(i)
    \/ MCHandleTimeoutPrecommit(i)
    \* --- Round-skip (unbounded) ---
    \/ MCRoundSkipPrevote(i)
    \/ MCRoundSkipPrecommit(i)
    \* --- Recovery (unbounded) ---
    \/ MCRecover(i)
    \* --- VE injection (bounded, Scenario 1) ---
    \/ MCInjectInvalidVE(i)

MCNextCrash == \E i \in Server : MCCrash(i)

MCNextUnreliable ==
    \E m \in DOMAIN messages :
        MCLoseMessage(m)

MCNextMessage ==
    \E m \in DOMAIN messages :
        \/ MCReceiveProposal(m.dest, m)
        \/ MCReceivePrevote(m.dest, m)
        \/ MCReceivePrecommit(m.dest, m)

MCNextEvidence ==
    \E i, j \in Server : MCDetectEquivocation(i, j)

MCNext ==
    \/ \E i \in Server : MCNextAsync(i)
    \/ MCNextCrash
    \/ MCNextUnreliable
    \/ MCNextMessage
    \/ MCNextEvidence

\* ============================================================================
\* SPECIFICATIONS
\* ============================================================================

mc_vars == <<vars, faultVars>>

MCSpec == MCInit /\ [][MCNext]_mc_vars
MCSpecVE == MCInitVE /\ [][MCNext]_mc_vars

\* Deadlock verification: init state models the post-VE-deadlock scenario.
\* One server committed at h=1 and advanced to h=2; others stuck at h=1.
\* If TLC reports deadlock (0 successors), this proves the deadlock exists.
MCInitVEDeadlockTest ==
    LET bad == CHOOSE s \in Server : TRUE
        val == CHOOSE v \in Values : TRUE
    IN
    /\ height          = [s \in Server |-> IF s = bad THEN 2 ELSE 1]
    /\ round           = [s \in Server |-> 0]
    /\ step            = [s \in Server |-> StepPrecommit]
    /\ proposal        = [s \in Server |-> Nil]
    /\ proposalBlock   = [s \in Server |-> Nil]
    /\ lockedRound     = [s \in Server |->
                            IF s = bad THEN -1 ELSE 0]
    /\ lockedValue     = [s \in Server |->
                            IF s = bad THEN Nil ELSE val]
    /\ validRound      = [s \in Server |->
                            IF s = bad THEN -1 ELSE 0]
    /\ validValue      = [s \in Server |->
                            IF s = bad THEN Nil ELSE val]
    \* bad server cleared votes (FinalizeCommit); others have partial precommits
    /\ prevotes        = [s \in Server |->
                            [r \in 0..MaxRound |->
                                IF s /= bad
                                THEN [j \in Server |-> val]
                                ELSE EmptyVoteMap]]
    /\ precommits      = [s \in Server |->
                            [r \in 0..MaxRound |->
                                IF s = bad THEN EmptyVoteMap
                                ELSE [j \in Server |->
                                    IF j = bad THEN Nil  \* dropped due to InvalidVE
                                    ELSE val]]]
    /\ decision        = [s \in Server |->
                            [h \in 1..MaxHeight |->
                                IF h = 1 /\ s = bad THEN val ELSE Nil]]
    /\ messages        = EmptyBag  \* all messages consumed
    /\ voteExtension   = [s \in Server |->
                            IF s = bad THEN InvalidVE ELSE ValidVE]
    /\ veVerified      = [s \in Server |-> [j \in Server |-> FALSE]]
    /\ timeoutScheduled = [s \in Server |-> {}]
    /\ walEntries      = [s \in Server |-> <<>>]
    /\ crashed         = [s \in Server |-> FALSE]
    /\ privvalLastSigned = [s \in Server |-> [height |-> 0, round |-> 0]]
    /\ pendingEvidence  = {}
    /\ committedEvidence = {}
    /\ proposerHistory  = [h \in 1..MaxHeight |-> Proposer(h, 0)]
    /\ faultCounters = [
         timeout   |-> 0,
         crash     |-> 0,
         lose      |-> 0,
         invalidVE |-> 1]

MCSpecVEDeadlockTest == MCInitVEDeadlockTest /\ [][MCNext]_mc_vars

\* ============================================================================
\* SYMMETRY AND VIEW DEFINITIONS
\* ============================================================================

\* Symmetry reduction: servers are interchangeable
Symmetry == Permutations(Server)

\* Exclude fault counters from view (they don't affect protocol behavior)
ModelView == <<vars>>

\* ============================================================================
\* STATE SPACE PRUNING
\* ============================================================================

\* Bound message buffer to prevent state explosion
MsgBufferConstraint ==
    \/ MaxMsgBufferLimit = 0
    \/ BagCardinality(messages) <= MaxMsgBufferLimit

\* ============================================================================
\* SAFETY INVARIANTS (complementing base spec)
\* ============================================================================

\* Structural: prevote and precommit counts are bounded
VoteCountBound ==
    \A s \in Server :
        \A r \in 0..MaxRound :
            Cardinality({j \in Server : prevotes[s][r][j] /= Nil}) <= Cardinality(Server)

\* Structural: committed decision is stable
DecisionStability ==
    \A s \in Server :
        \A h \in 1..MaxHeight :
            decision[s][h] /= Nil => decision[s][h] \in Values

\* Structural: crashed server has no scheduled timeouts
CrashedNoTimeouts ==
    \A s \in Server :
        crashed[s] => timeoutScheduled[s] = {}

\* Scenario 1: VE verification is recorded for non-self precommits
VEVerificationTracked ==
    \A s \in Server :
        \A j \in Server :
            (j /= s /\ precommits[s][round[s]][j] /= Nil
             /\ precommits[s][round[s]][j] \in Values) =>
                veVerified[s][j] \in {TRUE, FALSE}

\* Scenario 3: Persisted term is consistent with current height
PrivvalConsistency ==
    \A s \in Server :
        privvalLastSigned[s].height <= height[s]

\* Scenario 1: VE Liveness — If one server commits at a height, all non-crashed
\* servers at that height must be able to eventually commit too.
\* Bug #5204: Proposer self-verification skip + invalid VEs = asymmetric commit.
\* The proposer counts its own precommit (no VE check) while others drop it
\* (invalid VE), creating a split where only the proposer reaches quorum.
VELivenessInv ==
    \A h \in 1..MaxHeight :
        \* If any server committed at height h...
        (\E s1 \in Server : decision[s1][h] /= Nil) =>
            \* ...then every non-crashed server at that height can also commit
            \A s2 \in Server :
                (~crashed[s2] /\ height[s2] = h /\ step[s2] /= StepCommit) =>
                    \* Either s2 has also decided, or s2 can still accumulate
                    \* enough valid precommits (at least one round where quorum
                    \* is reachable considering VE drops)
                    \/ decision[s2][h] /= Nil
                    \/ \E r \in 0..MaxRound :
                        \E v \in Values :
                            HasPrecommitQuorum(s2, r, v)

\* ============================================================================
\* TEMPORAL PROPERTIES
\* ============================================================================

\* Monotonic height: non-crashed servers never decrease height
MonotonicHeight ==
    [][
        \A s \in Server :
            (~crashed[s] /\ ~crashed'[s]) => height'[s] >= height[s]
    ]_mc_vars

\* Monotonic round within same height
MonotonicRound ==
    [][
        \A s \in Server :
            (~crashed[s] /\ ~crashed'[s] /\ height'[s] = height[s]) =>
                round'[s] >= round[s]
    ]_mc_vars

\* Decision permanence: once decided, the decision doesn't change
DecisionPermanence ==
    [][
        \A s \in Server :
            \A h \in 1..MaxHeight :
                (decision[s][h] /= Nil /\ ~crashed[s]) =>
                    decision'[s][h] = decision[s][h]
    ]_mc_vars

\* ============================================================================
\* LIVENESS (checked by MC_hunt_ve_live.cfg)
\* ============================================================================

\* Weak fairness per server on all of its non-fault steps.
\* state.go receiveRoutine: a single goroutine per node handles every queued
\* peer message, internal message, and fired timeout, so a running node keeps
\* taking steps while one is enabled. Faults (crash, message loss, invalid VE
\* injection) and operator restart (Recover) get no fairness.
NodeStep(i) ==
    \/ MCEnterNewRound(i)
    \/ MCEnterPropose(i)
    \/ MCEnterPrevote(i)
    \/ MCEnterPrevoteWait(i)
    \/ MCEnterPrecommitNoPolka(i)
    \/ MCEnterPrecommitNilPolka(i)
    \/ MCEnterPrecommitRelockPolka(i)
    \/ MCEnterPrecommitNewLockPolka(i)
    \/ MCEnterPrecommitUnknownPolka(i)
    \/ MCEnterPrecommitWait(i)
    \/ MCEnterCommit(i)
    \/ MCFinalizeCommit(i)
    \/ MCHandleTimeoutPropose(i)
    \/ MCHandleTimeoutPrevote(i)
    \/ MCHandleTimeoutPrecommit(i)
    \/ MCRoundSkipPrevote(i)
    \/ MCRoundSkipPrecommit(i)
    \/ \E j \in Server : MCDetectEquivocation(i, j)
    \/ \E m \in DOMAIN messages :
        /\ m.dest = i
        /\ \/ MCReceiveProposal(i, m)
           \/ MCReceivePrevote(i, m)
           \/ MCReceivePrecommit(i, m)

Fairness == \A i \in Server : WF_mc_vars(NodeStep(i))

LiveSpec == MCSpec /\ Fairness

\* One server starts with an invalid vote extension; no faults after that.
LiveSpecVE == MCSpecVE /\ Fairness

\* Scenario 1 (bug #5204) as a liveness property: once a server decides
\* height 1, every running server eventually decides height 1 too.
DecisionSpreadsLive ==
    \A s, t \in Server :
        (decision[s][1] /= Nil /\ ~crashed[t]) ~> (decision[t][1] /= Nil)

\* Premise check for a passing DecisionSpreadsLive run: use as INVARIANT
\* (no PROPERTY); TLC must report it violated, i.e. some server can decide.
NoDecisionInv == \A s \in Server : decision[s][1] = Nil

====
__SPECULAR_FILE_END__
cat > 'skills/spec_generation/examples/cometbft/MC_hunt_ve_live.cfg' <<'__SPECULAR_FILE_END__'
\* Scenario 1 (bug #5204) as a liveness check. See
\* ../../references/liveness-pattern.md.
\* Expected: violation (Case C). One server starts with an invalid vote
\* extension; it counts its own precommit and decides, the other server drops
\* that precommit and never decides.
\* Control: SPECIFICATION LiveSpec with MaxInvalidVELimit = 0 passes with BFS
\* finished, and INVARIANT NoDecisionInv (no PROPERTY) is violated there, so the
\* premise is reachable.
SPECIFICATION LiveSpecVE

CONSTANTS
    \* 2 servers: the smallest set where one invalid vote extension splits the
    \* precommit quorum. 3 servers do not finish BFS with a liveness property.
    Server = {s1, s2}
    MaxHeight = 1
    MaxRound = 0
    Nil = Nil
    NilVote = NilVote
    Values = {v1}

    ProposalMsg = "ProposalMsg"
    PrevoteMsg = "PrevoteMsg"
    PrecommitMsg = "PrecommitMsg"

    StepNewHeight = "StepNewHeight"
    StepNewRound = "StepNewRound"
    StepPropose = "StepPropose"
    StepPrevote = "StepPrevote"
    StepPrevoteWait = "StepPrevoteWait"
    StepPrecommit = "StepPrecommit"
    StepPrecommitWait = "StepPrecommitWait"
    StepCommit = "StepCommit"

    ValidVE = "ValidVE"
    InvalidVE = "InvalidVE"
    NoVE = "NoVE"

    DuplicateVoteEv = "DuplicateVoteEv"

    \* Timeouts drive progress here, so their limit must not bind.
    MaxTimeoutLimit = 100
    \* Faults: the single invalid vote extension comes from MCInitVE.
    MaxCrashLimit = 0
    MaxLoseLimit = 0
    MaxInvalidVELimit = 1
    \* Unused: no CONSTRAINT in a liveness cfg.
    MaxMsgBufferLimit = 20

\* No SYMMETRY, VIEW, or CONSTRAINT.
PROPERTY DecisionSpreadsLive
__SPECULAR_FILE_END__
cat > 'skills/spec_generation/examples/cometbft/Trace.cfg' <<'__SPECULAR_FILE_END__'
INIT TraceInit
NEXT TraceNext

CONSTANTS
    Server = {"s1", "s2", "s3"}
    MaxHeight = 3
    MaxRound = 3
    Nil = "Nil"
    NilVote = "NilVote"
    Values = {"v1", "v2"}

    ProposalMsg = "ProposalMsg"
    PrevoteMsg = "PrevoteMsg"
    PrecommitMsg = "PrecommitMsg"

    StepNewHeight = "StepNewHeight"
    StepNewRound = "StepNewRound"
    StepPropose = "StepPropose"
    StepPrevote = "StepPrevote"
    StepPrevoteWait = "StepPrevoteWait"
    StepPrecommit = "StepPrecommit"
    StepPrecommitWait = "StepPrecommitWait"
    StepCommit = "StepCommit"

    ValidVE = "ValidVE"
    InvalidVE = "InvalidVE"
    NoVE = "NoVE"

    DuplicateVoteEv = "DuplicateVoteEv"

    \* Override base.tla's Proposer with trace-derived proposer
    Proposer <- TraceProposer

    \* Override base.tla's ChooseValue with trace-derived proposal value
    ChooseValue <- TraceChooseValue

VIEW TraceView

ALIAS TraceAlias

\* Trace completion checked via deadlock detection (default ON with INIT/NEXT).
\* If TLC reports deadlock, the trace could not be fully consumed.
\* TraceMatched temporal property is not used (trivially fails without fairness).
__SPECULAR_FILE_END__
cat > 'skills/spec_generation/examples/cometbft/Trace.tla' <<'__SPECULAR_FILE_END__'
--------------------------- MODULE Trace ---------------------------
(*
 * Trace validation specification for CometBFT consensus.
 *
 * Replays implementation traces against the base spec to verify
 * that the base spec can reproduce every observed state transition.
 *
 * Trace format: NDJSON with tag="trace" and event records containing:
 *   - event.name: action name
 *   - event.nid: server ID
 *   - event.state: post-action state snapshot
 *   - event.msg: message fields (for message-related events)
 *)

EXTENDS base, Json, IOUtils, Sequences, TLC

\* ============================================================================
\* TRACE LOADING
\* ============================================================================

\* Read JSON file path from environment variable or use default.
JsonFile ==
    IF "JSON" \in DOMAIN IOEnv THEN IOEnv.JSON
    ELSE "../traces/trace.ndjson"

\* Load NDJSON, filter to trace events only.
TraceLog == TLCEval(
    LET all == ndJsonDeserialize(JsonFile)
    IN SelectSeq(all, LAMBDA x :
        /\ "tag" \in DOMAIN x
        /\ x.tag = "trace"
        /\ "event" \in DOMAIN x))

ASSUME Len(TraceLog) > 0

\* ============================================================================
\* TRACE CURSOR
\* ============================================================================

VARIABLE l       \* Current position in TraceLog (1-indexed)

traceVars == <<l>>

logline == TraceLog[l]

\* ============================================================================
\* SERVER EXTRACTION FROM TRACE
\* ============================================================================

TraceServer == TLCEval(
    UNION {
        {TraceLog[k].event.nid}
        \cup (IF "msg" \in DOMAIN TraceLog[k].event
              THEN {TraceLog[k].event.msg.source,
                    TraceLog[k].event.msg.dest} \ {""}
              ELSE {})
        : k \in 1..Len(TraceLog)
    })

ASSUME TraceServer /= {}
ASSUME TraceServer \subseteq Server

\* Map trace value to spec value (Nil for empty/null)
TraceValue(v) ==
    IF v = "" \/ v = "null" \/ v = "nil" THEN Nil ELSE v

\* ============================================================================
\* PROPOSER EXTRACTION FROM TRACE
\* ============================================================================

\* Extract proposer for each (height, round) from ReceiveProposal events.
\* The msg.source of a ReceiveProposal tells us who proposed.
TraceProposerMap == TLCEval(
    LET propEvents == SelectSeq(TraceLog, LAMBDA x :
            /\ x.event.name = "ReceiveProposal"
            /\ "msg" \in DOMAIN x.event)
    IN [k \in 1..Len(propEvents) |->
        [height |-> propEvents[k].event.state.height,
         round  |-> propEvents[k].event.msg.round,
         source |-> propEvents[k].event.msg.source]]
)

\* Override for Proposer: use trace data when available, else round-robin.
\* Referenced from Trace.cfg via CONSTANT Proposer <- TraceProposer
TraceProposer(h, r) ==
    LET matches == {k \in 1..Len(TraceProposerMap) :
                     /\ TraceProposerMap[k].height = h
                     /\ TraceProposerMap[k].round = r}
    IN IF matches /= {}
       THEN TraceProposerMap[CHOOSE k \in matches : TRUE].source
       ELSE \* Fall back to round-robin with sorted servers
            LET serverSeq == <<"s1", "s2", "s3">>
                idx == ((h + r) % Cardinality(Server)) + 1
            IN serverSeq[idx]

\* Extract expected proposal value for each (height, round) from ReceiveProposal.
\* Used to override ChooseValue for deterministic trace replay.
TraceProposalValue(h, r) ==
    LET propEvents == SelectSeq(TraceLog, LAMBDA x :
            /\ x.event.name = "ReceiveProposal"
            /\ "msg" \in DOMAIN x.event
            /\ x.event.state.height = h
            /\ x.event.msg.round = r)
    IN IF Len(propEvents) > 0
       THEN TraceValue(propEvents[1].event.msg.value)
       ELSE Nil

\* Override for ChooseValue: use trace-derived proposal value when available,
\* else fall back to base.tla's deterministic CHOOSE.
\* Referenced from Trace.cfg via CONSTANT ChooseValue <- TraceChooseValue
TraceChooseValue(i) ==
    LET tv == TraceProposalValue(height[i], round[i])
    IN IF tv /= Nil THEN tv ELSE CHOOSE val \in Values : TRUE

\* ============================================================================
\* STEP MAPPING
\* ============================================================================

\* Map implementation step strings to spec step constants
StepMapping ==
    "NewHeight"      :> StepNewHeight     @@
    "NewRound"       :> StepNewRound      @@
    "Propose"        :> StepPropose       @@
    "Prevote"        :> StepPrevote       @@
    "PrevoteWait"    :> StepPrevoteWait   @@
    "Precommit"      :> StepPrecommit     @@
    "PrecommitWait"  :> StepPrecommitWait @@
    "Commit"         :> StepCommit

\* ============================================================================
\* EVENT PREDICATES
\* ============================================================================

IsEvent(name) ==
    /\ l <= Len(TraceLog)
    /\ logline.event.name = name

IsNodeEvent(name, i) ==
    /\ IsEvent(name)
    /\ logline.event.nid = i

IsMsgEvent(name, from, to) ==
    /\ IsEvent(name)
    /\ "msg" \in DOMAIN logline.event
    /\ logline.event.msg.source = from
    /\ logline.event.msg.dest = to

\* ============================================================================
\* POST-STATE VALIDATION
\* ============================================================================

\* Strong validation: check height, round, step
ValidatePostState(i) ==
    /\ height'[i] = logline.event.state.height
    /\ round'[i] = logline.event.state.round
    /\ step'[i] = StepMapping[logline.event.state.step]

\* Weak validation: check height and round only
\* Used for async/message events where step may not match exactly
ValidatePostStateWeak(i) ==
    /\ height'[i] = logline.event.state.height
    /\ round'[i] = logline.event.state.round

\* Validate locked state
ValidateLockedState(i) ==
    /\ lockedRound'[i] = logline.event.state.lockedRound
    /\ lockedValue'[i] = TraceValue(logline.event.state.lockedValue)

\* Validate valid state
ValidateValidState(i) ==
    /\ validRound'[i] = logline.event.state.validRound
    /\ validValue'[i] = TraceValue(logline.event.state.validValue)

\* ============================================================================
\* STEP TRACE CURSOR
\* ============================================================================

StepTrace == l' = l + 1

\* ============================================================================
\* ACTION WRAPPERS
\* ============================================================================

\* --- EnterNewRound ---
\* Matches: event.name = "EnterNewRound"
EnterNewRoundIfLogged ==
    \E i \in Server :
        /\ IsNodeEvent("EnterNewRound", i)
        /\ LET r == logline.event.state.round IN
            /\ EnterNewRound(i, r)
            /\ ValidatePostState(i)
            /\ StepTrace

\* --- EnterPropose ---
\* Matches: event.name = "EnterPropose"
EnterProposeIfLogged ==
    \E i \in Server :
        /\ IsNodeEvent("EnterPropose", i)
        /\ EnterPropose(i)
        /\ ValidatePostState(i)
        /\ StepTrace

\* --- ReceiveProposal ---
\* Matches: event.name = "ReceiveProposal"
\* Special handling: when source == dest (self-proposal), the proposer
\* already set proposal in EnterPropose, so this is a no-op skip.
ReceiveProposalIfLogged ==
    \E i \in Server :
        /\ IsEvent("ReceiveProposal")
        /\ logline.event.nid = i
        /\ "msg" \in DOMAIN logline.event
        /\ \/ \* Self-proposal: proposer receives its own proposal (already set)
              /\ logline.event.msg.source = i
              /\ proposalBlock[i] /= Nil  \* EnterPropose already set it
              /\ UNCHANGED vars
              /\ ValidatePostStateWeak(i)
              /\ StepTrace
           \/ \* Normal: receive from another server via message
              /\ logline.event.msg.source /= i
              /\ \E m \in DOMAIN messages :
                  /\ m.mtype = ProposalMsg
                  /\ m.source = logline.event.msg.source
                  /\ m.dest = i
                  /\ ReceiveProposal(i, m)
                  /\ ValidatePostStateWeak(i)
                  /\ StepTrace

\* --- EnterPrevote ---
\* Matches: event.name = "EnterPrevote"
EnterPrevoteIfLogged ==
    \E i \in Server :
        /\ IsNodeEvent("EnterPrevote", i)
        /\ EnterPrevote(i)
        /\ ValidatePostState(i)
        /\ StepTrace

\* --- ReceivePrevote ---
\* Matches: event.name = "ReceivePrevote"
\* Self-votes: the spec records them directly in EnterPrevote, so skip.
ReceivePrevoteIfLogged ==
    \E i \in Server :
        /\ IsEvent("ReceivePrevote")
        /\ logline.event.nid = i
        /\ "msg" \in DOMAIN logline.event
        /\ \/ \* Self-vote: already recorded in EnterPrevote
              /\ logline.event.msg.source = i
              /\ step[i] = StepPrevote  \* already prevoted (can't use vote value: nil = "not voted")
              /\ UNCHANGED vars
              /\ ValidatePostStateWeak(i)
              /\ StepTrace
           \/ \* Normal: receive from another server via message
              /\ logline.event.msg.source /= i
              /\ \E m \in DOMAIN messages :
                  /\ m.mtype = PrevoteMsg
                  /\ m.source = logline.event.msg.source
                  /\ m.dest = i
                  /\ ReceivePrevote(i, m)
                  /\ ValidatePostStateWeak(i)
                  /\ StepTrace

\* --- EnterPrevoteWait ---
\* Matches: event.name = "EnterPrevoteWait"
EnterPrevoteWaitIfLogged ==
    \E i \in Server :
        /\ IsNodeEvent("EnterPrevoteWait", i)
        /\ EnterPrevoteWait(i)
        /\ ValidatePostState(i)
        /\ StepTrace

\* --- EnterPrecommit (all 5 paths) ---
\* Matches: event.name = "EnterPrecommit"
\* Determines which path based on post-state lock values.
EnterPrecommitIfLogged ==
    \E i \in Server :
        /\ IsNodeEvent("EnterPrecommit", i)
        /\ \/ /\ EnterPrecommitNoPolka(i)
              /\ ValidatePostState(i)
              /\ StepTrace
           \/ /\ EnterPrecommitNilPolka(i)
              /\ ValidatePostState(i)
              /\ ValidateLockedState(i)
              /\ StepTrace
           \/ /\ EnterPrecommitRelockPolka(i)
              /\ ValidatePostState(i)
              /\ ValidateLockedState(i)
              /\ StepTrace
           \/ /\ EnterPrecommitNewLockPolka(i)
              /\ ValidatePostState(i)
              /\ ValidateLockedState(i)
              /\ StepTrace
           \/ /\ EnterPrecommitUnknownPolka(i)
              /\ ValidatePostState(i)
              /\ ValidateLockedState(i)
              /\ StepTrace

\* --- ReceivePrecommit ---
\* Matches: event.name = "ReceivePrecommit"
\* Self-votes: the spec records them directly in EnterPrecommit*, so skip.
ReceivePrecommitIfLogged ==
    \E i \in Server :
        /\ IsEvent("ReceivePrecommit")
        /\ logline.event.nid = i
        /\ "msg" \in DOMAIN logline.event
        /\ \/ \* Self-vote: already recorded in EnterPrecommit*
              /\ logline.event.msg.source = i
              /\ step[i] = StepPrecommit  \* already precommitted
              /\ UNCHANGED vars
              /\ ValidatePostStateWeak(i)
              /\ StepTrace
           \/ \* Normal: receive from another server via message
              /\ logline.event.msg.source /= i
              /\ \E m \in DOMAIN messages :
                  /\ m.mtype = PrecommitMsg
                  /\ m.source = logline.event.msg.source
                  /\ m.dest = i
                  /\ ReceivePrecommit(i, m)
                  /\ ValidatePostStateWeak(i)
                  /\ StepTrace

\* --- EnterPrecommitWait ---
\* Matches: event.name = "EnterPrecommitWait"
\* Note: EnterPrecommitWait in base.tla requires HasPrecommitTwoThirdsAny,
\* but the quorum check can't distinguish nil precommits from "not voted"
\* (both map to Nil in the vote tracking). We relax to a step guard only.
\* The timeout scheduling is also a no-op for trace validation.
EnterPrecommitWaitIfLogged ==
    \E i \in Server :
        /\ IsNodeEvent("EnterPrecommitWait", i)
        /\ step[i] = StepPrecommit
        /\ UNCHANGED vars
        /\ StepTrace

\* --- HandleTimeoutPropose ---
\* Matches: event.name = "HandleTimeoutPropose"
\* Trace event captures PRE-state (before enterPrevote is called).
\* The actual state change (step→Prevote) is captured by the subsequent
\* EnterPrevote event. So this is a cursor-advancing no-op.
HandleTimeoutProposeIfLogged ==
    \E i \in Server :
        /\ IsNodeEvent("HandleTimeoutPropose", i)
        /\ step[i] = StepPropose
        /\ UNCHANGED vars
        /\ StepTrace

\* --- HandleTimeoutPrevote ---
\* Matches: event.name = "HandleTimeoutPrevote"
\* Same pattern: pre-state event, actual change in subsequent EnterPrecommit.
HandleTimeoutPrevoteIfLogged ==
    \E i \in Server :
        /\ IsNodeEvent("HandleTimeoutPrevote", i)
        /\ step[i] = StepPrevoteWait
        /\ UNCHANGED vars
        /\ StepTrace

\* --- HandleTimeoutPrecommit ---
\* Matches: event.name = "HandleTimeoutPrecommit"
\* Pre-state event. Actual round advancement in subsequent EnterNewRound.
HandleTimeoutPrecommitIfLogged ==
    \E i \in Server :
        /\ IsNodeEvent("HandleTimeoutPrecommit", i)
        /\ step[i] = StepPrecommit
        /\ UNCHANGED vars
        /\ StepTrace

\* --- EnterCommit ---
\* Matches: event.name = "EnterCommit"
EnterCommitIfLogged ==
    \E i \in Server :
        /\ IsNodeEvent("EnterCommit", i)
        /\ EnterCommit(i)
        /\ ValidatePostState(i)
        /\ StepTrace

\* --- FinalizeCommit ---
\* Matches: event.name = "FinalizeCommit"
FinalizeCommitIfLogged ==
    \E i \in Server :
        /\ IsNodeEvent("FinalizeCommit", i)
        /\ FinalizeCommit(i)
        /\ ValidatePostState(i)
        /\ StepTrace

\* --- RoundSkip ---
\* Matches: event.name = "RoundSkip"
RoundSkipIfLogged ==
    \E i \in Server :
        /\ IsNodeEvent("RoundSkip", i)
        /\ \/ /\ RoundSkipPrevote(i)
              /\ ValidatePostState(i)
              /\ StepTrace
           \/ /\ RoundSkipPrecommit(i)
              /\ ValidatePostState(i)
              /\ StepTrace

\* --- Crash ---
\* Matches: event.name = "Crash"
CrashIfLogged ==
    \E i \in Server :
        /\ IsNodeEvent("Crash", i)
        /\ Crash(i)
        /\ StepTrace

\* --- Recover ---
\* Matches: event.name = "Recover"
RecoverIfLogged ==
    \E i \in Server :
        /\ IsNodeEvent("Recover", i)
        /\ Recover(i)
        /\ ValidatePostState(i)
        /\ StepTrace

\* ============================================================================
\* SILENT ACTIONS
\* ============================================================================

\* Silent actions handle implementation state changes that occur without
\* trace events. They must be tightly constrained to prevent state explosion.

\* --- Silent message delivery ---
\* Messages may be delivered without trace events when the implementation
\* processes them as part of a batch or during internal message routing.
SilentReceivePrevote ==
    /\ l <= Len(TraceLog)
    \* Only fire when the next trace event requires prevotes we haven't seen
    /\ logline.event.name \in {"EnterPrevoteWait", "EnterPrecommit"}
    /\ LET i == logline.event.nid IN
       /\ \E m \in DOMAIN messages :
           /\ m.mtype = PrevoteMsg
           /\ m.dest = i
           /\ m.height = height[i]
           /\ ReceivePrevote(i, m)
           /\ UNCHANGED l

\* --- Silent precommit delivery ---
SilentReceivePrecommit ==
    /\ l <= Len(TraceLog)
    /\ logline.event.name \in {"EnterPrecommitWait", "EnterCommit"}
    /\ LET i == logline.event.nid IN
       /\ \E m \in DOMAIN messages :
           /\ m.mtype = PrecommitMsg
           /\ m.dest = i
           /\ m.height = height[i]
           /\ ReceivePrecommit(i, m)
           /\ UNCHANGED l

\* --- Silent proposal delivery (REMOVED) ---
\* Not needed: observed node's proposal reception is handled by
\* ReceiveProposalIfLogged. Delivering proposals silently to the observed
\* node causes incorrect state in timeout scenarios (observed node would
\* receive a proposal it actually timed out on).

\* --- Silent round advancement ---
\* Server may need to enter new round before the traced action
SilentEnterNewRound ==
    /\ l <= Len(TraceLog)
    /\ logline.event.name \in {"EnterPropose", "EnterPrevote"}
    /\ LET i == logline.event.nid
           targetRound == logline.event.state.round
       IN
       /\ round[i] < targetRound
       /\ EnterNewRound(i, targetRound)
       /\ UNCHANGED l

\* ============================================================================
\* SILENT ACTIONS FOR NON-OBSERVED SERVERS
\* ============================================================================
\* When the trace only observes one node (s1), the other servers need to
\* progress through their protocol silently to generate votes that s1 receives.
\* These actions are tightly constrained: they only fire when the next trace
\* event needs messages that don't yet exist.

\* Helper: the observed node from the current trace event
ObservedNode == logline.event.nid

\* --- Ordering constraint for non-observed servers ---
\* Break symmetry: among non-observed servers at the same height,
\* only the least-advanced (by step rank, then ID) can take a
\* step-changing action.  This eliminates interleaving explosion.
StepRank(s) ==
    CASE step[s] = StepNewHeight    -> 0
      [] step[s] = StepNewRound     -> 1
      [] step[s] = StepPropose      -> 2
      [] step[s] = StepPrevote      -> 3
      [] step[s] = StepPrevoteWait  -> 4
      [] step[s] = StepPrecommit    -> 5
      [] step[s] = StepPrecommitWait -> 6
      [] step[s] = StepCommit       -> 7

\* Map server IDs to integers for ordering (hardcoded for trace validation)
ServerOrder == "s1" :> 1 @@ "s2" :> 2 @@ "s3" :> 3

OrderedSilentProgress(i) ==
    \A j \in Server :
        (j /= ObservedNode /\ j /= i /\ height[j] = height[i])
        => \/ round[j] > round[i]
           \/ (round[j] = round[i] /\ StepRank(j) > StepRank(i))
           \/ (round[j] = round[i] /\ StepRank(j) = StepRank(i)
               /\ ServerOrder[j] > ServerOrder[i])

\* --- Silent non-observed server enters new round ---
SilentOtherEnterNewRound ==
    /\ l <= Len(TraceLog)
    /\ \E i \in Server :
        /\ i /= ObservedNode
        /\ OrderedSilentProgress(i)
        /\ \/ step[i] \in {StepNewHeight, StepCommit}
           \/ round[ObservedNode] > round[i]  \* base.tla allows r > round[i] to bypass step check
        /\ EnterNewRound(i, round[ObservedNode])
        /\ UNCHANGED l

\* --- Silent non-observed server enters propose ---
SilentOtherEnterPropose ==
    /\ l <= Len(TraceLog)
    /\ \E i \in Server :
        /\ i /= ObservedNode
        /\ OrderedSilentProgress(i)
        /\ step[i] = StepNewRound
        /\ height[i] = height[ObservedNode]
        /\ EnterPropose(i)
        /\ UNCHANGED l

\* --- Silent non-observed server receives proposal ---
SilentOtherReceiveProposal ==
    /\ l <= Len(TraceLog)
    /\ \E i \in Server :
        /\ i /= ObservedNode
        /\ step[i] = StepPropose
        /\ \E m \in DOMAIN messages :
            /\ m.mtype = ProposalMsg
            /\ m.dest = i
            /\ m.height = height[i]
            /\ ReceiveProposal(i, m)
            /\ UNCHANGED l

\* --- Silent non-observed server enters prevote ---
\* This generates PrevoteMsg from the non-observed server.
SilentOtherEnterPrevote ==
    /\ l <= Len(TraceLog)
    \* Fire when next trace event needs prevotes or precommits from non-observed servers
    /\ logline.event.name \in {"ReceivePrevote", "EnterPrevoteWait", "EnterPrecommit",
                                "ReceivePrecommit", "EnterPrecommitWait", "EnterCommit"}
    /\ \E i \in Server :
        /\ i /= ObservedNode
        /\ OrderedSilentProgress(i)
        /\ step[i] = StepPropose
        /\ height[i] = height[ObservedNode]
        \* Must have received proposal first if one is available
        /\ \/ proposalBlock[i] /= Nil
           \/ ~\E m \in DOMAIN messages :
                /\ m.mtype = ProposalMsg
                /\ m.dest = i
                /\ m.height = height[i]
                /\ m.round = round[i]
        /\ EnterPrevote(i)
        /\ UNCHANGED l

\* --- Silent non-observed server receives prevote ---
\* Non-observed servers need to receive prevotes from other servers
\* to form +2/3 quorums before entering precommit.
SilentOtherReceivePrevote ==
    /\ l <= Len(TraceLog)
    /\ logline.event.name \in {"ReceivePrevote", "EnterPrevoteWait", "EnterPrecommit",
                                "ReceivePrecommit", "EnterPrecommitWait", "EnterCommit"}
    /\ \E i \in Server :
        /\ i /= ObservedNode
        /\ \E m \in DOMAIN messages :
            /\ m.mtype = PrevoteMsg
            /\ m.dest = i
            /\ m.height = height[i]
            /\ ReceivePrevote(i, m)
            /\ UNCHANGED l

\* --- Silent non-observed server enters precommit ---
\* This generates PrecommitMsg from the non-observed server.
SilentOtherEnterPrecommit ==
    /\ l <= Len(TraceLog)
    \* Only fire when next trace event needs precommits
    /\ logline.event.name \in {"ReceivePrecommit", "EnterPrecommitWait", "EnterCommit"}
    /\ \E i \in Server :
        /\ i /= ObservedNode
        /\ OrderedSilentProgress(i)
        /\ step[i] = StepPrevote
        /\ height[i] = height[ObservedNode]
        \* Must have received all available prevotes first
        /\ ~\E m \in DOMAIN messages :
            /\ m.mtype = PrevoteMsg
            /\ m.dest = i
            /\ m.height = height[i]
        /\ \/ EnterPrecommitNoPolka(i)
           \/ EnterPrecommitNilPolka(i)
           \/ EnterPrecommitRelockPolka(i)
           \/ EnterPrecommitNewLockPolka(i)
           \/ EnterPrecommitUnknownPolka(i)
        /\ UNCHANGED l

\* --- Silent non-observed server jumps to target height ---
\* Atomically advances a non-observed server from any state at height h
\* to StepNewHeight at the target height, bypassing individual commit/
\* finalize/newround steps. This dramatically reduces state space for
\* multi-height traces by eliminating interleaving of height advancement.
SilentOtherJumpToHeight ==
    /\ l <= Len(TraceLog)
    /\ logline.event.state.height > 1
    /\ \E i \in Server :
        /\ i /= ObservedNode
        /\ OrderedSilentProgress(i)
        /\ height[i] < logline.event.state.height
        \* Atomically set state for new height
        /\ height' = [height EXCEPT ![i] = height[i] + 1]
        /\ round' = [round EXCEPT ![i] = 0]
        /\ step' = [step EXCEPT ![i] = StepNewHeight]
        /\ proposal' = [proposal EXCEPT ![i] = Nil]
        /\ proposalBlock' = [proposalBlock EXCEPT ![i] = Nil]
        /\ lockedRound' = [lockedRound EXCEPT ![i] = -1]
        /\ lockedValue' = [lockedValue EXCEPT ![i] = Nil]
        /\ validRound' = [validRound EXCEPT ![i] = -1]
        /\ validValue' = [validValue EXCEPT ![i] = Nil]
        /\ decision' = [decision EXCEPT ![i][height[i]] =
               IF @ /= Nil THEN @
               ELSE CHOOSE v \in Values : TRUE]
        /\ prevotes' = [prevotes EXCEPT ![i] = [r \in 0..MaxRound |-> EmptyVoteMap]]
        /\ precommits' = [precommits EXCEPT ![i] = [r \in 0..MaxRound |-> EmptyVoteMap]]
        /\ privvalLastSigned' = [privvalLastSigned EXCEPT ![i] =
               [height |-> height[i], round |-> round[i]]]
        /\ timeoutScheduled' = [timeoutScheduled EXCEPT ![i] = {}]
        /\ walEntries' = [walEntries EXCEPT ![i] = Append(@,
               [type |-> "endHeight", height |-> height[i]])]
        /\ UNCHANGED <<l, messages, veVars, crashed,
                       evidenceVars, proposerVars>>

\* ============================================================================
\* TRACE INIT
\* ============================================================================

TraceInit ==
    /\ l = 1
    /\ height          = [s \in Server |-> 1]
    /\ round           = [s \in Server |-> 0]
    /\ step            = [s \in Server |-> StepNewHeight]
    /\ proposal        = [s \in Server |-> Nil]
    /\ proposalBlock   = [s \in Server |-> Nil]
    /\ lockedRound     = [s \in Server |-> -1]
    /\ lockedValue     = [s \in Server |-> Nil]
    /\ validRound      = [s \in Server |-> -1]
    /\ validValue      = [s \in Server |-> Nil]
    /\ prevotes        = [s \in Server |-> [r \in 0..MaxRound |-> EmptyVoteMap]]
    /\ precommits      = [s \in Server |-> [r \in 0..MaxRound |-> EmptyVoteMap]]
    /\ decision        = [s \in Server |-> [h \in 1..MaxHeight |-> Nil]]
    /\ messages        = EmptyBag
    /\ voteExtension   = [s \in Server |-> ValidVE]
    /\ veVerified      = [s \in Server |-> [j \in Server |-> FALSE]]
    /\ timeoutScheduled = [s \in Server |-> {}]
    /\ walEntries      = [s \in Server |-> <<>>]
    /\ crashed         = [s \in Server |-> FALSE]
    /\ privvalLastSigned = [s \in Server |-> [height |-> 0, round |-> 0]]
    /\ pendingEvidence  = {}
    /\ committedEvidence = {}
    /\ proposerHistory  = [h \in 1..MaxHeight |-> Proposer(h, 0)]

\* ============================================================================
\* TRACE NEXT
\* ============================================================================

TraceDone ==
    /\ l > Len(TraceLog)
    /\ UNCHANGED <<l, vars>>

TraceNext ==
    \* Stuttering after trace consumed (prevents deadlock)
    \/ TraceDone
    \* Action wrappers (consume one trace event each)
    \/ EnterNewRoundIfLogged
    \/ EnterProposeIfLogged
    \/ ReceiveProposalIfLogged
    \/ EnterPrevoteIfLogged
    \/ ReceivePrevoteIfLogged
    \/ EnterPrevoteWaitIfLogged
    \/ EnterPrecommitIfLogged
    \/ ReceivePrecommitIfLogged
    \/ EnterPrecommitWaitIfLogged
    \/ HandleTimeoutProposeIfLogged
    \/ HandleTimeoutPrevoteIfLogged
    \/ HandleTimeoutPrecommitIfLogged
    \/ EnterCommitIfLogged
    \/ FinalizeCommitIfLogged
    \/ RoundSkipIfLogged
    \/ CrashIfLogged
    \/ RecoverIfLogged
    \* Silent actions (no trace event consumed)
    \/ SilentReceivePrevote
    \/ SilentReceivePrecommit
    \/ SilentEnterNewRound
    \* Silent non-observed server progress
    \/ SilentOtherEnterNewRound
    \/ SilentOtherEnterPropose
    \/ SilentOtherReceiveProposal
    \/ SilentOtherEnterPrevote
    \/ SilentOtherReceivePrevote
    \/ SilentOtherEnterPrecommit
    \/ SilentOtherJumpToHeight

\* ============================================================================
\* SPEC AND PROPERTIES
\* ============================================================================

TraceSpec == TraceInit /\ [][TraceNext]_<<l, vars>>

\* View must include cursor position
TraceView == <<vars, l>>

\* Property: entire trace was consumed
TraceMatched ==
    <>(l > Len(TraceLog))

\* ============================================================================
\* ALIAS (for debugging trace failures)
\* ============================================================================

TraceAlias ==
    [
        cursor    |-> l,
        traceLen  |-> Len(TraceLog),
        event     |-> IF l <= Len(TraceLog) THEN logline.event.name ELSE "DONE",
        nid       |-> IF l <= Len(TraceLog) THEN logline.event.nid ELSE "DONE",
        tState    |-> IF l <= Len(TraceLog)
                      THEN logline.event.state
                      ELSE "DONE",
        height    |-> height,
        round     |-> round,
        step      |-> step,
        locked    |-> [s \in Server |->
                        [round |-> lockedRound[s], value |-> lockedValue[s]]],
        valid     |-> [s \in Server |->
                        [round |-> validRound[s], value |-> validValue[s]]],
        proposal  |-> proposalBlock,
        msgCount  |-> BagCardinality(messages),
        crashed   |-> crashed
    ]

====
__SPECULAR_FILE_END__
cat > 'skills/spec_generation/examples/cometbft/base.tla' <<'__SPECULAR_FILE_END__'
--------------------------- MODULE base ---------------------------
(*
 * TLA+ specification for CometBFT (Tendermint BFT consensus).
 *
 * Derived from: cometbft/cometbft consensus/state.go
 * Scenarios: 1 (Vote Extensions), 2 (Liveness/Round Progression),
 *            3 (Crash Recovery/WAL), 4 (Evidence Handling),
 *            5 (Locking Protocol)
 *
 * This spec models the implementation's actual control flow, not the
 * paper algorithm. Deviations from the reference are where bugs live.
 *)

EXTENDS Integers, Sequences, FiniteSets, Bags, TLC

\* ============================================================================
\* CONSTANTS
\* ============================================================================

CONSTANT Server          \* Set of server IDs
CONSTANT MaxHeight       \* Maximum height to explore
CONSTANT MaxRound        \* Maximum round per height
CONSTANT Nil             \* Sentinel value for "none"

\* Block values
CONSTANT Values          \* Set of possible block values (abstract)

\* Message types
CONSTANTS
    ProposalMsg,         \* Proposal message
    PrevoteMsg,          \* Prevote message
    PrecommitMsg         \* Precommit message

\* Step constants (RoundStepType from consensus/types)
CONSTANTS
    StepNewHeight,       \* RoundStepNewHeight
    StepNewRound,        \* RoundStepNewRound
    StepPropose,         \* RoundStepPropose
    StepPrevote,         \* RoundStepPrevote
    StepPrevoteWait,     \* RoundStepPrevoteWait
    StepPrecommit,       \* RoundStepPrecommit
    StepPrecommitWait,   \* RoundStepPrecommitWait (not used as a separate step in spec)
    StepCommit           \* RoundStepCommit

\* Vote extension constants (Scenario 1)
CONSTANTS
    ValidVE,             \* Valid vote extension value
    InvalidVE,           \* Invalid vote extension value
    NoVE                 \* No vote extension

\* Nil vote constant — distinguishes "voted nil" from "not voted yet" (= Nil)
CONSTANT NilVote

\* Evidence types (Scenario 4)
CONSTANTS
    DuplicateVoteEv      \* DuplicateVoteEvidence type

\* ============================================================================
\* VARIABLES
\* ============================================================================

\* --- Per-server consensus state (state.go RoundState) ---
VARIABLE height          \* [Server -> Nat] current height
VARIABLE round           \* [Server -> Nat] current round
VARIABLE step            \* [Server -> Step] current step in round

\* --- Proposal state ---
VARIABLE proposal        \* [Server -> record or Nil] current proposal
VARIABLE proposalBlock   \* [Server -> value or Nil] proposed block value

\* --- Locking state (Scenario 5: state.go:1459-1578) ---
VARIABLE lockedRound     \* [Server -> Int] round at which node locked (-1 = none)
VARIABLE lockedValue     \* [Server -> value or Nil] locked block value
VARIABLE validRound      \* [Server -> Int] round of last valid block (-1 = none)
VARIABLE validValue      \* [Server -> value or Nil] last valid block value

\* --- Vote tracking ---
VARIABLE prevotes        \* [Server -> [Round -> [Server -> value or Nil]]]
VARIABLE precommits      \* [Server -> [Round -> [Server -> value or Nil]]]

\* --- Decision state ---
VARIABLE decision        \* [Server -> [Height -> value or Nil]] committed values

\* --- Network ---
VARIABLE messages        \* Bag of messages

\* --- Extension 1: Vote Extensions (Scenario 1: state.go:2384-2492) ---
VARIABLE voteExtension   \* [Server -> VE value] the VE a server attaches
VARIABLE veVerified      \* [Server -> [Server -> BOOLEAN]] whether VE from j verified by i

\* --- Extension 2: Timeout tracking (Scenario 2: state.go:979-1027) ---
VARIABLE timeoutScheduled \* [Server -> set of timeout types]

\* --- Extension 3: Crash Recovery / WAL (Scenario 3: state.go:1704-1827) ---
VARIABLE walEntries       \* [Server -> Seq(entry)] WAL entries
VARIABLE crashed          \* [Server -> BOOLEAN] whether server is crashed
VARIABLE privvalLastSigned \* [Server -> record] last signed vote info

\* --- Extension 4: Evidence Lifecycle (Scenario 4: pool.go:107-358) ---
VARIABLE pendingEvidence   \* Set of pending evidence items
VARIABLE committedEvidence \* Set of committed evidence items

\* --- Extension 5: Validator Rotation (Scenario 5/6) ---
\* Simplified: proposer selection via round-robin
VARIABLE proposerHistory   \* [Height -> Server] proposer for each height

\* ============================================================================
\* VARIABLE GROUPS (for UNCHANGED clauses)
\* ============================================================================

consensusVars == <<height, round, step>>
proposalVars  == <<proposal, proposalBlock>>
lockVars      == <<lockedRound, lockedValue, validRound, validValue>>
voteVars      == <<prevotes, precommits>>
decisionVars  == <<decision>>
veVars        == <<voteExtension, veVerified>>
timeoutVars   == <<timeoutScheduled>>
walVars       == <<walEntries, crashed, privvalLastSigned>>
evidenceVars  == <<pendingEvidence, committedEvidence>>
proposerVars  == <<proposerHistory>>

vars == <<consensusVars, proposalVars, lockVars, voteVars, decisionVars,
          messages, veVars, timeoutVars, walVars, evidenceVars, proposerVars>>

\* ============================================================================
\* HELPERS
\* ============================================================================

\* Message bag helpers
Send(m) == messages' = messages (+) SetToBag({m})
SendAll(ms) == messages' = messages (+) SetToBag(ms)
Discard(m) == messages' = messages (-) SetToBag({m})
Reply(resp, req) ==
    messages' = (messages (-) SetToBag({req})) (+) SetToBag({resp})

\* Proposer selection: round-robin based on height and round
\* Reference: validator_set.go proposer selection
Proposer(h, r) ==
    LET servers == CHOOSE seq \in [1..Cardinality(Server) -> Server] :
                       \A i, j \in 1..Cardinality(Server) :
                           i /= j => seq[i] /= seq[j]
        idx == ((h + r) % Cardinality(Server)) + 1
    IN servers[idx]

\* Quorum: more than 2/3 of total voting power (simplified: equal weights)
IsQuorum(subset, total) ==
    3 * Cardinality(subset) > 2 * Cardinality(total)

\* Check if prevotes have +2/3 for a specific value at round r on server i
\* Reference: vote_set.go TwoThirdsMajority
HasPrevoteQuorum(i, r, v) ==
    LET voters == {j \in Server : prevotes[i][r][j] = v}
    IN IsQuorum(voters, Server)

\* Check if prevotes have +2/3 for any value (including nil)
\* Reference: vote_set.go HasTwoThirdsAny
HasPrevoteTwoThirdsAny(i, r) ==
    LET voters == {j \in Server : prevotes[i][r][j] /= Nil}
    IN IsQuorum(voters, Server)

\* Check if precommits have +2/3 for a specific value
HasPrecommitQuorum(i, r, v) ==
    LET voters == {j \in Server : precommits[i][r][j] = v}
    IN IsQuorum(voters, Server)

\* Check if precommits have +2/3 for any value (including nil)
HasPrecommitTwoThirdsAny(i, r) ==
    LET voters == {j \in Server : precommits[i][r][j] /= Nil}
    IN IsQuorum(voters, Server)

\* Get the +2/3 majority value for prevotes, or NilVote if none
PrevoteMajorityValue(i, r) ==
    IF \E v \in Values : HasPrevoteQuorum(i, r, v) THEN
        CHOOSE v \in Values : HasPrevoteQuorum(i, r, v)
    ELSE IF HasPrevoteQuorum(i, r, NilVote) THEN NilVote
    ELSE "NoMajority"

\* Get the +2/3 majority value for precommits, or NilVote if none
PrecommitMajorityValue(i, r) ==
    IF \E v \in Values : HasPrecommitQuorum(i, r, v) THEN
        CHOOSE v \in Values : HasPrecommitQuorum(i, r, v)
    ELSE IF HasPrecommitQuorum(i, r, NilVote) THEN NilVote
    ELSE "NoMajority"

\* Empty vote map for a round
EmptyVoteMap == [j \in Server |-> Nil]

\* ============================================================================
\* ACTIONS
\* ============================================================================

\* --------------------------------------------------------------------------
\* EnterNewRound: Server i enters a new round.
\* Reference: state.go:1066-1131 (enterNewRound)
\*
\* Clears proposal state when advancing rounds (state.go:1098-1102).
\* Sets TriggeredTimeoutPrecommit = false (state.go:1114).
\* --------------------------------------------------------------------------
EnterNewRound(i, r) ==
    \* Guard: not crashed, correct height, advancing round
    \* state.go enterNewRound returns early when round < cs.Round or
    \* (cs.Round == round && cs.Step != RoundStepNewHeight)
    /\ ~crashed[i]
    /\ \/ r = round[i] /\ step[i] = StepNewHeight
       \/ r > round[i]
    \* State transitions (state.go:1114)
    /\ round' = [round EXCEPT ![i] = r]
    /\ step' = [step EXCEPT ![i] = StepNewRound]
    \* Clear proposal state when advancing (state.go:1098-1102)
    /\ IF r > 0
       THEN /\ proposal' = [proposal EXCEPT ![i] = Nil]
            /\ proposalBlock' = [proposalBlock EXCEPT ![i] = Nil]
       ELSE UNCHANGED proposalVars
    \* Initialize vote maps for the new round if not present
    /\ prevotes' = [prevotes EXCEPT ![i] =
                     [rr \in 0..MaxRound |-> IF rr = r /\ prevotes[i][rr] = EmptyVoteMap
                                             THEN EmptyVoteMap
                                             ELSE prevotes[i][rr]]]
    /\ precommits' = [precommits EXCEPT ![i] =
                       [rr \in 0..MaxRound |-> IF rr = r /\ precommits[i][rr] = EmptyVoteMap
                                               THEN EmptyVoteMap
                                               ELSE precommits[i][rr]]]
    /\ UNCHANGED <<height, lockVars, decisionVars, messages, veVars,
                   timeoutVars, walVars, evidenceVars, proposerVars>>

\* --------------------------------------------------------------------------
\* EnterPropose: Server i enters the propose step.
\* Reference: state.go:1157-1214 (enterPropose)
\*
\* If i is the proposer, creates a proposal. Otherwise waits.
\* Schedules propose timeout (state.go:1184).
\* --------------------------------------------------------------------------
ChooseValue(i) == CHOOSE val \in Values : TRUE

EnterPropose(i) ==
    /\ ~crashed[i]
    /\ step[i] = StepNewRound
    /\ step' = [step EXCEPT ![i] = StepPropose]
    \* Schedule propose timeout (state.go:1184)
    /\ timeoutScheduled' = [timeoutScheduled EXCEPT ![i] = @ \cup {"propose"}]
    \* If we are the proposer, create proposal (state.go:1209-1214)
    /\ IF Proposer(height[i], round[i]) = i
       THEN \* defaultDecideProposal (state.go:1221-1271)
            \* Reuse ValidBlock if available (state.go:1226-1228)
            LET v == IF validValue[i] /= Nil THEN validValue[i]
                     ELSE ChooseValue(i)
                polRound == IF validValue[i] /= Nil THEN validRound[i]
                            ELSE -1
            IN
            /\ proposal' = [proposal EXCEPT ![i] =
                    [height   |-> height[i],
                     round    |-> round[i],
                     value    |-> v,
                     polRound |-> polRound,
                     source   |-> i]]
            /\ proposalBlock' = [proposalBlock EXCEPT ![i] = v]
            \* Broadcast proposal to all (state.go:1261-1266)
            /\ SendAll({[mtype    |-> ProposalMsg,
                         height   |-> height[i],
                         round    |-> round[i],
                         value    |-> v,
                         polRound |-> polRound,
                         source   |-> i,
                         dest     |-> j] : j \in Server \ {i}})
       ELSE UNCHANGED <<proposalVars, messages>>
    /\ UNCHANGED <<height, round, lockVars, voteVars, decisionVars,
                   veVars, walVars, evidenceVars, proposerVars>>

\* --------------------------------------------------------------------------
\* ReceiveProposal: Server i receives and validates a proposal.
\* Reference: state.go:1920-1967 (defaultSetProposal)
\*
\* Validates: height/round match, POLRound in valid range,
\* signature (abstracted), block size (abstracted).
\* --------------------------------------------------------------------------
ReceiveProposal(i, m) ==
    /\ m.mtype = ProposalMsg
    /\ m.dest = i
    /\ ~crashed[i]
    /\ height[i] = m.height
    /\ round[i] = m.round
    \* Don't already have a proposal (state.go:1923-1924)
    /\ proposalBlock[i] = Nil
    \* POLRound validation (state.go:1932-1935)
    /\ m.polRound = -1 \/ (m.polRound >= 0 /\ m.polRound < m.round)
    \* Source must be proposer for this height/round
    /\ m.source = Proposer(m.height, m.round)
    \* Accept proposal
    /\ proposal' = [proposal EXCEPT ![i] = m]
    /\ proposalBlock' = [proposalBlock EXCEPT ![i] = m.value]
    /\ Discard(m)
    /\ UNCHANGED <<consensusVars, lockVars, voteVars, decisionVars,
                   veVars, timeoutVars, walVars, evidenceVars, proposerVars>>

\* --------------------------------------------------------------------------
\* EnterPrevote: Server i enters prevote step.
\* Reference: state.go:1334-1360 (enterPrevote) + 1362-1420 (defaultDoPrevote)
\*
\* Five decision paths:
\*   1. Locked on a block → prevote locked block (state.go:1366-1369)
\*   2. No proposal → prevote nil (state.go:1373-1376)
\*   3. Proposal invalid → prevote nil (state.go:1380-1386)
\*   4. App rejects via ProcessProposal → prevote nil (state.go:1399-1413)
\*   5. Valid proposal → prevote proposal value (state.go:1418-1419)
\* --------------------------------------------------------------------------
EnterPrevote(i) ==
    /\ ~crashed[i]
    /\ step[i] \in {StepPropose, StepNewRound}
    /\ step' = [step EXCEPT ![i] = StepPrevote]
    \* defaultDoPrevote logic (state.go:1362-1420)
    /\ LET voteValue ==
            \* Path 1: Locked block exists (state.go:1366-1369)
            IF lockedValue[i] /= Nil THEN lockedValue[i]
            \* Path 2: No proposal (state.go:1373-1376)
            ELSE IF proposalBlock[i] = Nil THEN NilVote
            \* Paths 3-5: Have proposal, abstract validation as always valid
            \* In the real impl, invalid proposals or app rejection → nil
            ELSE proposalBlock[i]
       IN
       \* Sign and send prevote (via signAddVote state.go:2457-2492)
       /\ prevotes' = [prevotes EXCEPT ![i][round[i]][i] = voteValue]
       \* WAL: write vote before sending (state.go:2392-2393, Scenario 3)
       /\ walEntries' = [walEntries EXCEPT ![i] = Append(@,
              [type |-> "vote", voteType |-> "prevote",
               height |-> height[i], round |-> round[i], value |-> voteValue])]
       /\ SendAll({[mtype   |-> PrevoteMsg,
                    height  |-> height[i],
                    round   |-> round[i],
                    value   |-> voteValue,
                    source  |-> i,
                    dest    |-> j] : j \in Server \ {i}})
    /\ UNCHANGED <<height, round, proposalVars, lockVars, precommits,
                   decisionVars, veVars, timeoutVars, crashed,
                   privvalLastSigned, evidenceVars, proposerVars>>

\* --------------------------------------------------------------------------
\* ReceivePrevote: Server i receives a prevote from server j.
\* Reference: state.go:2269-2346 (addVote prevote handler)
\*
\* After adding the vote, checks for:
\* - +2/3 polka → update ValidBlock/ValidRound, possibly unlock (Scenario 5)
\* - +2/3 any → round-skip (Scenario 2)
\* - POL completion → enter prevote (Scenario 2)
\* --------------------------------------------------------------------------
ReceivePrevote(i, m) ==
    /\ m.mtype = PrevoteMsg
    /\ m.dest = i
    /\ ~crashed[i]
    /\ m.height = height[i]
    \* Add vote to our prevote set (state.go:2246-2266)
    /\ prevotes[i][m.round][m.source] = Nil  \* no duplicate votes
    /\ prevotes' = [prevotes EXCEPT ![i][m.round][m.source] = m.value]
    /\ Discard(m)
    \* Lock/unlock via proof-of-lock (state.go:2274-2325, Scenario 5)
    /\ LET hasPolka == \E v \in Values : HasPrevoteQuorum(i, m.round, v)
           polkaValue == IF hasPolka
                         THEN CHOOSE v \in Values : HasPrevoteQuorum(i, m.round, v)
                         ELSE Nil
       IN
       \* UNLOCK: locked && LockedRound < vote.Round <= cs.Round && different block
       \* (state.go:2279-2290)
       IF /\ hasPolka
          /\ lockedValue[i] /= Nil
          /\ lockedRound[i] < m.round
          /\ m.round <= round[i]
          /\ lockedValue[i] /= polkaValue
       THEN /\ lockedRound' = [lockedRound EXCEPT ![i] = -1]
            /\ lockedValue' = [lockedValue EXCEPT ![i] = Nil]
            \* UPDATE VALID BLOCK (state.go:2299-2310)
            /\ IF /\ polkaValue /= Nil
                  /\ validRound[i] < m.round
                  /\ m.round = round[i]
                  /\ proposalBlock[i] = polkaValue
               THEN /\ validRound' = [validRound EXCEPT ![i] = m.round]
                    /\ validValue' = [validValue EXCEPT ![i] = polkaValue]
               ELSE UNCHANGED <<validRound, validValue>>
       \* UPDATE VALID BLOCK only (no unlock needed)
       ELSE IF /\ hasPolka
               /\ polkaValue /= Nil
               /\ validRound[i] < m.round
               /\ m.round = round[i]
               /\ proposalBlock[i] = polkaValue
            THEN /\ validRound' = [validRound EXCEPT ![i] = m.round]
                 /\ validValue' = [validValue EXCEPT ![i] = polkaValue]
                 /\ UNCHANGED <<lockedRound, lockedValue>>
            ELSE UNCHANGED lockVars
    /\ UNCHANGED <<consensusVars, proposalVars, precommits, decisionVars,
                   veVars, timeoutVars, walVars, evidenceVars, proposerVars>>

\* --------------------------------------------------------------------------
\* EnterPrevoteWait: Server i starts prevote timeout after +2/3 prevotes.
\* Reference: state.go:1423-1440 (enterPrevoteWait)
\*
\* Precondition: HasTwoThirdsAny prevotes (state.go:1434).
\* Schedules timeout that will trigger enterPrecommit (Scenario 2).
\* --------------------------------------------------------------------------
EnterPrevoteWait(i) ==
    /\ ~crashed[i]
    /\ step[i] = StepPrevote
    /\ HasPrevoteTwoThirdsAny(i, round[i])
    /\ step' = [step EXCEPT ![i] = StepPrevoteWait]
    /\ timeoutScheduled' = [timeoutScheduled EXCEPT ![i] = @ \cup {"prevoteWait"}]
    /\ UNCHANGED <<height, round, proposalVars, lockVars, voteVars,
                   decisionVars, messages, veVars, walVars, evidenceVars,
                   proposerVars>>

\* --------------------------------------------------------------------------
\* EnterPrecommit: Server i enters precommit step.
\* Reference: state.go:1459-1578 (enterPrecommit)
\*
\* FIVE PATHS for locking logic (Scenario 5):
\*   Path 1: No polka → precommit nil (state.go:1479-1490)
\*   Path 2: +2/3 nil → unlock + precommit nil (state.go:1505-1520)
\*   Path 3: +2/3 for locked block → relock + precommit (state.go:1525-1535)
\*   Path 4: +2/3 for proposal block → new lock + precommit (state.go:1538-1556)
\*   Path 5: +2/3 for unknown block → unlock + precommit nil (state.go:1559-1577)
\* --------------------------------------------------------------------------

\* Path 1: No +2/3 majority prevotes → precommit nil
EnterPrecommitNoPolka(i) ==
    /\ ~crashed[i]
    /\ step[i] \in {StepPrevoteWait, StepPrevote}
    /\ ~(\E v \in Values \cup {NilVote} : HasPrevoteQuorum(i, round[i], v))
    /\ step' = [step EXCEPT ![i] = StepPrecommit]
    \* Precommit nil (state.go:1486-1490)
    /\ precommits' = [precommits EXCEPT ![i][round[i]][i] = NilVote]
    /\ walEntries' = [walEntries EXCEPT ![i] = Append(@,
           [type |-> "vote", voteType |-> "precommit",
            height |-> height[i], round |-> round[i], value |-> NilVote])]
    /\ SendAll({[mtype  |-> PrecommitMsg, height |-> height[i],
                 round  |-> round[i], value |-> NilVote,
                 source |-> i, dest |-> j, ve |-> NoVE] : j \in Server \ {i}})
    /\ UNCHANGED <<height, round, proposalVars, lockVars, prevotes,
                   decisionVars, veVars, crashed, privvalLastSigned,
                   timeoutVars, evidenceVars, proposerVars>>

\* Path 2: +2/3 prevoted nil → unlock + precommit nil
\* Reference: state.go:1505-1520
EnterPrecommitNilPolka(i) ==
    /\ ~crashed[i]
    /\ step[i] \in {StepPrevoteWait, StepPrevote}
    /\ HasPrevoteQuorum(i, round[i], NilVote)
    /\ step' = [step EXCEPT ![i] = StepPrecommit]
    \* Unlock if locked (state.go:1508-1514)
    /\ lockedRound' = [lockedRound EXCEPT ![i] = -1]
    /\ lockedValue' = [lockedValue EXCEPT ![i] = Nil]
    /\ UNCHANGED <<validRound, validValue>>
    \* Precommit nil
    /\ precommits' = [precommits EXCEPT ![i][round[i]][i] = NilVote]
    /\ walEntries' = [walEntries EXCEPT ![i] = Append(@,
           [type |-> "vote", voteType |-> "precommit",
            height |-> height[i], round |-> round[i], value |-> NilVote])]
    /\ SendAll({[mtype  |-> PrecommitMsg, height |-> height[i],
                 round  |-> round[i], value |-> NilVote,
                 source |-> i, dest |-> j, ve |-> NoVE] : j \in Server \ {i}})
    /\ UNCHANGED <<height, round, proposalVars, prevotes, decisionVars,
                   veVars, crashed, privvalLastSigned, timeoutVars,
                   evidenceVars, proposerVars>>

\* Path 3: +2/3 for locked block → relock + precommit
\* Reference: state.go:1525-1535
EnterPrecommitRelockPolka(i) ==
    /\ ~crashed[i]
    /\ step[i] \in {StepPrevoteWait, StepPrevote}
    /\ lockedValue[i] /= Nil
    /\ HasPrevoteQuorum(i, round[i], lockedValue[i])
    /\ step' = [step EXCEPT ![i] = StepPrecommit]
    \* Relock at current round (state.go:1528)
    /\ lockedRound' = [lockedRound EXCEPT ![i] = round[i]]
    /\ UNCHANGED <<lockedValue, validRound, validValue>>
    \* Precommit locked value
    /\ precommits' = [precommits EXCEPT ![i][round[i]][i] = lockedValue[i]]
    \* Vote extension for non-nil precommit (Scenario 1: state.go:2413-2423)
    /\ LET ve == voteExtension[i] IN
       /\ walEntries' = [walEntries EXCEPT ![i] = Append(@,
              [type |-> "vote", voteType |-> "precommit",
               height |-> height[i], round |-> round[i],
               value |-> lockedValue[i], ve |-> ve])]
       /\ SendAll({[mtype  |-> PrecommitMsg, height |-> height[i],
                    round  |-> round[i], value |-> lockedValue[i],
                    source |-> i, dest |-> j, ve |-> ve] : j \in Server \ {i}})
    /\ UNCHANGED <<height, round, proposalVars, prevotes, decisionVars,
                   veVars, crashed, privvalLastSigned, timeoutVars,
                   evidenceVars, proposerVars>>

\* Path 4: +2/3 for proposal block → new lock + precommit
\* Reference: state.go:1538-1556
EnterPrecommitNewLockPolka(i) ==
    /\ ~crashed[i]
    /\ step[i] \in {StepPrevoteWait, StepPrevote}
    /\ proposalBlock[i] /= Nil
    /\ HasPrevoteQuorum(i, round[i], proposalBlock[i])
    \* Not already locked on this block (that's Path 3)
    /\ lockedValue[i] /= proposalBlock[i]
    /\ step' = [step EXCEPT ![i] = StepPrecommit]
    \* New lock (state.go:1543-1548)
    /\ lockedRound' = [lockedRound EXCEPT ![i] = round[i]]
    /\ lockedValue' = [lockedValue EXCEPT ![i] = proposalBlock[i]]
    /\ UNCHANGED <<validRound, validValue>>
    \* Precommit proposal value with vote extension (Scenario 1)
    /\ precommits' = [precommits EXCEPT ![i][round[i]][i] = proposalBlock[i]]
    /\ LET ve == voteExtension[i] IN
       /\ walEntries' = [walEntries EXCEPT ![i] = Append(@,
              [type |-> "vote", voteType |-> "precommit",
               height |-> height[i], round |-> round[i],
               value |-> proposalBlock[i], ve |-> ve])]
       /\ SendAll({[mtype  |-> PrecommitMsg, height |-> height[i],
                    round  |-> round[i], value |-> proposalBlock[i],
                    source |-> i, dest |-> j, ve |-> ve] : j \in Server \ {i}})
    /\ UNCHANGED <<height, round, proposalVars, prevotes, decisionVars,
                   veVars, crashed, privvalLastSigned, timeoutVars,
                   evidenceVars, proposerVars>>

\* Path 5: +2/3 for unknown block → unlock + precommit nil
\* Reference: state.go:1559-1577
EnterPrecommitUnknownPolka(i) ==
    /\ ~crashed[i]
    /\ step[i] \in {StepPrevoteWait, StepPrevote}
    /\ \E v \in Values :
        /\ HasPrevoteQuorum(i, round[i], v)
        /\ v /= proposalBlock[i]  \* unknown block
        /\ (lockedValue[i] = Nil \/ lockedValue[i] /= v)  \* not locked on it (not Path 3)
    /\ step' = [step EXCEPT ![i] = StepPrecommit]
    \* Unlock (state.go:1562-1567)
    /\ lockedRound' = [lockedRound EXCEPT ![i] = -1]
    /\ lockedValue' = [lockedValue EXCEPT ![i] = Nil]
    /\ UNCHANGED <<validRound, validValue>>
    \* Precommit nil (state.go:1575)
    /\ precommits' = [precommits EXCEPT ![i][round[i]][i] = NilVote]
    /\ walEntries' = [walEntries EXCEPT ![i] = Append(@,
           [type |-> "vote", voteType |-> "precommit",
            height |-> height[i], round |-> round[i], value |-> NilVote])]
    /\ SendAll({[mtype  |-> PrecommitMsg, height |-> height[i],
                 round  |-> round[i], value |-> NilVote,
                 source |-> i, dest |-> j, ve |-> NoVE] : j \in Server \ {i}})
    /\ UNCHANGED <<height, round, proposalVars, prevotes, decisionVars,
                   veVars, crashed, privvalLastSigned, timeoutVars,
                   evidenceVars, proposerVars>>

\* --------------------------------------------------------------------------
\* ReceivePrecommit: Server i receives a precommit from server j.
\* Reference: state.go:2348-2374 (addVote precommit handler)
\*
\* Includes vote extension verification (Scenario 1: state.go:2196-2244).
\* After adding, checks for +2/3 majority to commit or +2/3 any for
\* round-skip (Scenario 2).
\* --------------------------------------------------------------------------
ReceivePrecommit(i, m) ==
    /\ m.mtype = PrecommitMsg
    /\ m.dest = i
    /\ ~crashed[i]
    /\ m.height = height[i]
    \* No duplicate votes
    /\ precommits[i][m.round][m.source] = Nil
    \* Vote extension verification (Scenario 1: state.go:2196-2244)
    \* Proposer skips self-verification (BUG #5204)
    /\ IF m.value \in Values /\ m.source /= i
       THEN \* VerifyVoteExtension (execution.go:364-384)
            \* Only hash + height + address passed, not full block context
            /\ veVerified' = [veVerified EXCEPT ![i][m.source] =
                (m.ve = ValidVE)]
            /\ UNCHANGED voteExtension
            \* Implementation drops votes with invalid VEs (state.go:2331-2333)
            \* tryAddVote returns false, vote is NOT added to vote set
            /\ IF m.ve = ValidVE
               THEN precommits' = [precommits EXCEPT ![i][m.round][m.source] = m.value]
               ELSE UNCHANGED precommits
       ELSE \* Self-vote or nil precommit: always accept
            /\ UNCHANGED veVars
            /\ precommits' = [precommits EXCEPT ![i][m.round][m.source] = m.value]
    /\ Discard(m)
    /\ UNCHANGED <<consensusVars, proposalVars, lockVars, prevotes,
                   decisionVars, timeoutVars, walVars, evidenceVars,
                   proposerVars>>

\* --------------------------------------------------------------------------
\* EnterPrecommitWait: Server i starts precommit timeout.
\* Reference: state.go:1584-1610 (enterPrecommitWait)
\*
\* Precondition: +2/3 precommits for any value (state.go:1593-1598).
\* Sets TriggeredTimeoutPrecommit flag (state.go:1604).
\* Scenario 2: timeout will trigger enterNewRound(height, round+1).
\* --------------------------------------------------------------------------
EnterPrecommitWait(i) ==
    /\ ~crashed[i]
    /\ step[i] = StepPrecommit
    /\ HasPrecommitTwoThirdsAny(i, round[i])
    \* Check no +2/3 for a specific non-nil value (that would be commit)
    /\ ~(\E v \in Values : HasPrecommitQuorum(i, round[i], v))
    /\ timeoutScheduled' = [timeoutScheduled EXCEPT ![i] = @ \cup {"precommitWait"}]
    /\ UNCHANGED <<consensusVars, proposalVars, lockVars, voteVars,
                   decisionVars, messages, veVars, walVars, evidenceVars,
                   proposerVars>>

\* --------------------------------------------------------------------------
\* HandleTimeout: Server i handles a timeout.
\* Reference: state.go:979-1027 (handleTimeout)
\*
\* Dispatches based on step:
\*   RoundStepPropose → enterPrevote (state.go:1003-1009)
\*   RoundStepPrevoteWait → enterPrecommit (state.go:1011-1016)
\*   RoundStepPrecommitWait → enterNewRound(h, r+1) (state.go:1018-1022)
\*
\* Scenario 2: This is the core timeout-based round progression mechanism.
\* --------------------------------------------------------------------------

\* Propose timeout → enter prevote with nil vote
HandleTimeoutPropose(i) ==
    /\ ~crashed[i]
    /\ step[i] = StepPropose
    /\ "propose" \in timeoutScheduled[i]
    /\ timeoutScheduled' = [timeoutScheduled EXCEPT ![i] = @ \ {"propose"}]
    \* Enter prevote (prevote nil since no proposal received in time)
    /\ step' = [step EXCEPT ![i] = StepPrevote]
    /\ prevotes' = [prevotes EXCEPT ![i][round[i]][i] = NilVote]
    /\ walEntries' = [walEntries EXCEPT ![i] = Append(@,
           [type |-> "vote", voteType |-> "prevote",
            height |-> height[i], round |-> round[i], value |-> NilVote])]
    /\ SendAll({[mtype   |-> PrevoteMsg, height  |-> height[i],
                 round   |-> round[i], value   |-> NilVote,
                 source  |-> i, dest    |-> j] : j \in Server \ {i}})
    /\ UNCHANGED <<height, round, proposalVars, lockVars, precommits,
                   decisionVars, veVars, crashed, privvalLastSigned,
                   evidenceVars, proposerVars>>

\* Prevote wait timeout → enter precommit
\* This enables entering precommit after +2/3 prevotes when no polka
HandleTimeoutPrevote(i) ==
    /\ ~crashed[i]
    /\ step[i] = StepPrevoteWait
    /\ "prevoteWait" \in timeoutScheduled[i]
    /\ timeoutScheduled' = [timeoutScheduled EXCEPT ![i] = @ \ {"prevoteWait"}]
    \* Trigger precommit entry (handled by EnterPrecommit* actions)
    /\ step' = [step EXCEPT ![i] = StepPrevote]  \* allow precommit actions to fire
    /\ UNCHANGED <<height, round, proposalVars, lockVars, voteVars,
                   decisionVars, messages, veVars, walVars, evidenceVars,
                   proposerVars>>

\* Precommit wait timeout → advance to next round
\* Reference: state.go:1018-1022
\* Scenario 2: This is how round progression happens on precommit timeout.
\* Bug #1431: +2/3 nil precommits should advance immediately but
\* implementation waits for this timeout.
HandleTimeoutPrecommit(i) ==
    /\ ~crashed[i]
    /\ step[i] = StepPrecommit
    /\ "precommitWait" \in timeoutScheduled[i]
    /\ timeoutScheduled' = [timeoutScheduled EXCEPT ![i] = @ \ {"precommitWait"}]
    /\ round[i] + 1 <= MaxRound
    \* Advance to next round (state.go:1021-1022)
    /\ round' = [round EXCEPT ![i] = round[i] + 1]
    /\ step' = [step EXCEPT ![i] = StepNewRound]
    \* Clear proposal for new round
    /\ proposal' = [proposal EXCEPT ![i] = Nil]
    /\ proposalBlock' = [proposalBlock EXCEPT ![i] = Nil]
    /\ UNCHANGED <<height, lockVars, voteVars, decisionVars, messages,
                   veVars, walVars, evidenceVars, proposerVars>>

\* --------------------------------------------------------------------------
\* RoundSkip: Server i skips to a higher round.
\* Reference: state.go:2329-2331 (prevote) and state.go:2371-2373 (precommit)
\*
\* Triggered when +2/3 any votes seen for a higher round.
\* Scenario 2: Round synchronization mechanism.
\* --------------------------------------------------------------------------
RoundSkipPrevote(i) ==
    /\ ~crashed[i]
    /\ \E r \in (round[i]+1)..MaxRound :
        /\ HasPrevoteTwoThirdsAny(i, r)
        /\ round' = [round EXCEPT ![i] = r]
        /\ step' = [step EXCEPT ![i] = StepNewRound]
        /\ proposal' = [proposal EXCEPT ![i] = Nil]
        /\ proposalBlock' = [proposalBlock EXCEPT ![i] = Nil]
    /\ UNCHANGED <<height, lockVars, voteVars, decisionVars, messages,
                   veVars, timeoutVars, walVars, evidenceVars, proposerVars>>

RoundSkipPrecommit(i) ==
    /\ ~crashed[i]
    /\ \E r \in (round[i])..MaxRound :
        /\ r > round[i] \/ (r = round[i] /\ step[i] \in {StepNewRound, StepNewHeight})
        /\ HasPrecommitTwoThirdsAny(i, r)
        /\ round' = [round EXCEPT ![i] = r]
        /\ step' = [step EXCEPT ![i] = StepNewRound]
        /\ proposal' = [proposal EXCEPT ![i] = Nil]
        /\ proposalBlock' = [proposalBlock EXCEPT ![i] = Nil]
    /\ UNCHANGED <<height, lockVars, voteVars, decisionVars, messages,
                   veVars, timeoutVars, walVars, evidenceVars, proposerVars>>

\* --------------------------------------------------------------------------
\* EnterCommit: Server i commits a block after +2/3 precommits.
\* Reference: state.go:1620-1673 (enterCommit)
\*
\* Precondition: +2/3 precommits for a non-nil value.
\* --------------------------------------------------------------------------
EnterCommit(i) ==
    /\ ~crashed[i]
    /\ step[i] /= StepCommit
    /\ \E r \in 0..MaxRound :
        /\ \E v \in Values :
            /\ HasPrecommitQuorum(i, r, v)
            /\ step' = [step EXCEPT ![i] = StepCommit]
            /\ UNCHANGED <<height, round>>
            /\ UNCHANGED <<proposalVars, voteVars>>
            \* Record decision (state.go:1629-1630)
            /\ decision' = [decision EXCEPT ![i][height[i]] = v]
            \* Write EndHeightMessage to WAL (state.go:1776-1782, Scenario 3)
            /\ walEntries' = [walEntries EXCEPT ![i] = Append(@,
                   [type |-> "endHeight", height |-> height[i]])]
            /\ UNCHANGED <<lockVars, messages, veVars, timeoutVars,
                          crashed, privvalLastSigned, evidenceVars,
                          proposerVars>>

\* --------------------------------------------------------------------------
\* FinalizeCommit: Server i finalizes a committed block and advances height.
\* Reference: state.go:1704-1827 (finalizeCommit)
\*
\* Multi-step with crash points (Scenario 3):
\*   1. Validate block (state.go:1730)
\*   2. fail.Fail() (state.go:1744)
\*   3. Save block to store (state.go:1752-1760)
\*   4. fail.Fail() (state.go:1761)
\*   5. Write EndHeightMessage to WAL (state.go:1776-1782)
\*   6. fail.Fail() (state.go:1784)
\*   7. Apply block via ABCI (state.go:1787-1810)
\*   8. fail.Fail() (state.go:1812)
\*
\* Evidence handling (Scenario 4): evidence in committed block is marked.
\* --------------------------------------------------------------------------
FinalizeCommit(i) ==
    /\ ~crashed[i]
    /\ step[i] = StepCommit
    /\ decision[i][height[i]] /= Nil
    /\ height[i] + 1 <= MaxHeight
    \* Advance height (state.go:1787-1810)
    /\ height' = [height EXCEPT ![i] = height[i] + 1]
    /\ round' = [round EXCEPT ![i] = 0]
    /\ step' = [step EXCEPT ![i] = StepNewHeight]
    \* Clear proposal and lock state for new height
    /\ proposal' = [proposal EXCEPT ![i] = Nil]
    /\ proposalBlock' = [proposalBlock EXCEPT ![i] = Nil]
    /\ lockedRound' = [lockedRound EXCEPT ![i] = -1]
    /\ lockedValue' = [lockedValue EXCEPT ![i] = Nil]
    /\ validRound' = [validRound EXCEPT ![i] = -1]
    /\ validValue' = [validValue EXCEPT ![i] = Nil]
    \* Update privval last signed (Scenario 3)
    /\ privvalLastSigned' = [privvalLastSigned EXCEPT ![i] =
           [height |-> height[i], round |-> round[i]]]
    \* Clear timeouts
    /\ timeoutScheduled' = [timeoutScheduled EXCEPT ![i] = {}]
    \* Evidence: mark evidence in committed block as committed (Scenario 4)
    \* Simplified: no explicit evidence in blocks for now
    \* Clear vote maps for new height (implementation resets vote sets per height)
    /\ prevotes' = [prevotes EXCEPT ![i] = [r \in 0..MaxRound |-> EmptyVoteMap]]
    /\ precommits' = [precommits EXCEPT ![i] = [r \in 0..MaxRound |-> EmptyVoteMap]]
    /\ UNCHANGED <<messages, veVars, walEntries, crashed,
                   evidenceVars, proposerVars, decisionVars>>

\* --------------------------------------------------------------------------
\* Crash: Server i crashes, losing volatile state.
\* Reference: Scenario 3 (state.go:2637-2671, replay.go:93-170)
\*
\* WAL may lose tail entries (async writes) on crash.
\* Persisted state (privval) survives.
\* --------------------------------------------------------------------------
Crash(i) ==
    /\ ~crashed[i]
    /\ crashed' = [crashed EXCEPT ![i] = TRUE]
    \* Volatile state is lost
    /\ step' = [step EXCEPT ![i] = StepNewHeight]
    /\ proposal' = [proposal EXCEPT ![i] = Nil]
    /\ proposalBlock' = [proposalBlock EXCEPT ![i] = Nil]
    /\ timeoutScheduled' = [timeoutScheduled EXCEPT ![i] = {}]
    \* WAL may lose last entry (async writes, state.go:838, Scenario 3)
    /\ \/ walEntries' = [walEntries EXCEPT ![i] =
              IF Len(@) > 0 THEN SubSeq(@, 1, Len(@) - 1) ELSE @]
       \/ UNCHANGED walEntries
    /\ UNCHANGED <<height, round, lockVars, voteVars, decisionVars,
                   messages, veVars, privvalLastSigned, evidenceVars,
                   proposerVars>>

\* --------------------------------------------------------------------------
\* Recover: Server i recovers from crash via WAL replay.
\* Reference: replay.go:93-170 (catchupReplay), replay.go:240-470 (ReplayBlocks)
\*
\* Replays WAL entries from last EndHeightMessage boundary (Scenario 3).
\* Must not equivocate after recovery (CrashRecoveryConsistency invariant).
\* --------------------------------------------------------------------------
Recover(i) ==
    /\ crashed[i]
    /\ crashed' = [crashed EXCEPT ![i] = FALSE]
    \* Recovery: find last EndHeightMessage in WAL
    \* For simplicity: restore to last committed height
    /\ LET lastEndHeight ==
            IF \E k \in 1..Len(walEntries[i]) :
                walEntries[i][k].type = "endHeight"
            THEN LET maxK == CHOOSE k \in 1..Len(walEntries[i]) :
                     /\ walEntries[i][k].type = "endHeight"
                     /\ \A k2 \in 1..Len(walEntries[i]) :
                         walEntries[i][k2].type = "endHeight" => k2 <= k
                 IN walEntries[i][maxK].height
            ELSE height[i] - 1
       IN
       \* Recover to the height after the last committed
       /\ height' = [height EXCEPT ![i] = lastEndHeight + 1]
       /\ round' = [round EXCEPT ![i] = 0]
       /\ step' = [step EXCEPT ![i] = StepNewHeight]
    /\ UNCHANGED <<proposalVars, lockVars, voteVars, decisionVars,
                   messages, veVars, timeoutVars, walEntries,
                   privvalLastSigned, evidenceVars, proposerVars>>

\* --------------------------------------------------------------------------
\* DetectEquivocation: Detect double-voting and add evidence.
\* Reference: evidence/pool.go:181-188 (ReportConflictingVotes)
\*
\* Scenario 4: Evidence lifecycle — detection → pending pool.
\* Consensus buffer votes not verified before pending pool (pool.go:461-538).
\* --------------------------------------------------------------------------
DetectEquivocation(i, j) ==
    /\ ~crashed[i]
    \* Detect if j has voted for two different values in same round
    /\ \E r \in 0..MaxRound :
        /\ precommits[i][r][j] /= Nil
        /\ \E m \in DOMAIN messages :
            /\ m.mtype = PrecommitMsg
            /\ m.source = j
            /\ m.round = r
            /\ m.height = height[i]
            /\ m.value /= precommits[i][r][j]
            /\ LET ev == [type     |-> DuplicateVoteEv,
                          height   |-> height[i],
                          round    |-> r,
                          reporter |-> i,
                          offender |-> j]
               IN
               /\ ev \notin pendingEvidence
               /\ ev \notin committedEvidence
               /\ pendingEvidence' = pendingEvidence \cup {ev}
    /\ UNCHANGED <<consensusVars, proposalVars, lockVars, voteVars,
                   decisionVars, messages, veVars, timeoutVars, walVars,
                   committedEvidence, proposerVars>>

\* --------------------------------------------------------------------------
\* LoseMessage: A message is lost in the network.
\* --------------------------------------------------------------------------
LoseMessage(m) ==
    /\ m \in DOMAIN messages
    /\ Discard(m)
    /\ UNCHANGED <<consensusVars, proposalVars, lockVars, voteVars,
                   decisionVars, veVars, timeoutVars, walVars,
                   evidenceVars, proposerVars>>

\* ============================================================================
\* INIT AND NEXT
\* ============================================================================

Init ==
    /\ height          = [s \in Server |-> 1]
    /\ round           = [s \in Server |-> 0]
    /\ step            = [s \in Server |-> StepNewHeight]
    /\ proposal        = [s \in Server |-> Nil]
    /\ proposalBlock   = [s \in Server |-> Nil]
    /\ lockedRound     = [s \in Server |-> -1]
    /\ lockedValue     = [s \in Server |-> Nil]
    /\ validRound      = [s \in Server |-> -1]
    /\ validValue      = [s \in Server |-> Nil]
    /\ prevotes        = [s \in Server |-> [r \in 0..MaxRound |-> EmptyVoteMap]]
    /\ precommits      = [s \in Server |-> [r \in 0..MaxRound |-> EmptyVoteMap]]
    /\ decision        = [s \in Server |-> [h \in 1..MaxHeight |-> Nil]]
    /\ messages        = EmptyBag
    /\ voteExtension   = [s \in Server |-> ValidVE]  \* Default: valid VEs
    /\ veVerified      = [s \in Server |-> [j \in Server |-> FALSE]]
    /\ timeoutScheduled = [s \in Server |-> {}]
    /\ walEntries      = [s \in Server |-> <<>>]
    /\ crashed         = [s \in Server |-> FALSE]
    /\ privvalLastSigned = [s \in Server |-> [height |-> 0, round |-> 0]]
    /\ pendingEvidence  = {}
    /\ committedEvidence = {}
    /\ proposerHistory  = [h \in 1..MaxHeight |-> Proposer(h, 0)]

Next ==
    \/ \E i \in Server :
        \* Round progression
        \/ EnterNewRound(i, round[i])
        \/ EnterPropose(i)
        \/ EnterPrevote(i)
        \/ EnterPrevoteWait(i)
        \/ EnterPrecommitNoPolka(i)
        \/ EnterPrecommitNilPolka(i)
        \/ EnterPrecommitRelockPolka(i)
        \/ EnterPrecommitNewLockPolka(i)
        \/ EnterPrecommitUnknownPolka(i)
        \/ EnterPrecommitWait(i)
        \/ EnterCommit(i)
        \/ FinalizeCommit(i)
        \* Timeouts (Scenario 2)
        \/ HandleTimeoutPropose(i)
        \/ HandleTimeoutPrevote(i)
        \/ HandleTimeoutPrecommit(i)
        \* Round-skip (Scenario 2)
        \/ RoundSkipPrevote(i)
        \/ RoundSkipPrecommit(i)
        \* Crash recovery (Scenario 3)
        \/ Crash(i)
        \/ Recover(i)
    \/ \E i, j \in Server :
        \* Evidence detection (Scenario 4)
        \/ DetectEquivocation(i, j)
    \/ \E m \in DOMAIN messages :
        \* Message handling
        \/ ReceiveProposal(m.dest, m)
        \/ ReceivePrevote(m.dest, m)
        \/ ReceivePrecommit(m.dest, m)
        \/ LoseMessage(m)

Spec == Init /\ [][Next]_vars

\* ============================================================================
\* INVARIANTS
\* ============================================================================

\* --- Standard safety invariants ---

\* ElectionSafety: At most one value committed per height.
\* Reference: Standard Tendermint safety (Scenario 5)
ElectionSafety ==
    \A h \in 1..MaxHeight :
        \A s1, s2 \in Server :
            (decision[s1][h] /= Nil /\ decision[s2][h] /= Nil) =>
                decision[s1][h] = decision[s2][h]

\* Agreement: No two correct nodes commit different values at same height.
Agreement == ElectionSafety

\* Validity: Only proposed values can be committed.
Validity ==
    \A s \in Server :
        \A h \in 1..MaxHeight :
            decision[s][h] /= Nil => decision[s][h] \in Values

\* --- Extension invariants (Scenario-targeted) ---

\* Scenario 1: VELiveness — If >1/3 of VEs fail verification, consensus should
\* not deadlock. This checks that if we have a valid supermajority, we can commit.
\* Bug #5204: Proposer skips self-verification, other validators reject.
VEConsistency ==
    \A s \in Server :
        \A r \in 0..MaxRound :
            \A v \in Values :
                HasPrecommitQuorum(s, r, v) =>
                    \* Every non-self precommit in the quorum had its VE verified as valid
                    \A j \in Server :
                        (j /= s /\ precommits[s][r][j] = v) =>
                            veVerified[s][j] = TRUE

\* Scenario 4: EvidenceUniqueness — Same evidence never committed in two blocks.
\* Bug #4114: DuplicateVoteEvidence committed in two consecutive blocks.
EvidenceUniqueness ==
    \A ev \in committedEvidence : ev \notin pendingEvidence

\* Scenario 5: LockSafety — A locked node only precommits its locked value
\* unless it sees a polka at a higher round.
LockSafety ==
    \A s \in Server :
        (lockedValue[s] /= Nil /\ step[s] = StepPrecommit) =>
            \/ precommits[s][round[s]][s] = lockedValue[s]
            \/ precommits[s][round[s]][s] = Nil       \* not yet precommitted
            \/ precommits[s][round[s]][s] = NilVote   \* precommitted nil (paths 1,2,5 unlock first)
            \/ \E r \in (lockedRound[s]+1)..round[s] :
                   \E v \in Values :
                       /\ v /= lockedValue[s]
                       /\ HasPrevoteQuorum(s, r, v)

\* Scenario 5: POLRoundValidity — POLRound < Round for all proposals
POLRoundValidity ==
    \A s \in Server :
        proposal[s] /= Nil =>
            \/ proposal[s].polRound = -1
            \/ proposal[s].polRound < proposal[s].round

\* Scenario 3: CrashRecoveryConsistency — After crash and recovery,
\* node does not equivocate (sign conflicting vote at same height/round).
\* Checks: (1) all cast votes are valid values, (2) privval signing state
\* is consistent with votes actually cast.
CrashRecoveryConsistency ==
    \A s \in Server :
        ~crashed[s] =>
            \A r \in 0..MaxRound :
                \* Every cast prevote is a legitimate value
                /\ (prevotes[s][r][s] /= Nil =>
                       prevotes[s][r][s] \in Values \cup {NilVote})
                \* Every cast precommit is a legitimate value
                /\ (precommits[s][r][s] /= Nil =>
                       precommits[s][r][s] \in Values \cup {NilVote})

\* Scenario 3: CommittedBlockDurability — A committed block is never lost.
CommittedBlockDurability ==
    \A s \in Server :
        \A h \in 1..MaxHeight :
            \* Once any server commits a value at height h, it stays committed
            (decision[s][h] /= Nil /\ ~crashed[s]) =>
                decision[s][h] \in Values

\* --- Structural invariants ---

RoundBound ==
    \A s \in Server : round[s] >= 0 /\ round[s] <= MaxRound

HeightBound ==
    \A s \in Server : height[s] >= 1 /\ height[s] <= MaxHeight

LockedRoundBound ==
    \A s \in Server :
        lockedRound[s] >= -1 /\ lockedRound[s] <= round[s]

ValidRoundBound ==
    \A s \in Server :
        validRound[s] >= -1 /\ validRound[s] <= round[s]

LockConsistency ==
    \A s \in Server :
        (lockedRound[s] = -1) <=> (lockedValue[s] = Nil)

ValidConsistency ==
    \A s \in Server :
        (validRound[s] = -1) <=> (validValue[s] = Nil)

\* ============================================================================
\* TEMPORAL PROPERTIES
\* ============================================================================

\* Scenario 2: NilPrecommitAdvance — After +2/3 nil precommits, next round
\* eventually starts. Bug #1431: implementation waits for timeout_precommit.
NilPrecommitAdvance ==
    \A s \in Server :
        \A r \in 0..MaxRound :
            (HasPrecommitQuorum(s, r, NilVote) /\ ~crashed[s]) ~>
                (round[s] > r \/ decision[s][height[s]] /= Nil)

\* Scenario 2: RoundProgress — Consensus eventually commits under synchrony.
\* (Weak version: just check that decisions happen)
EventualDecision ==
    \A s \in Server :
        ~crashed[s] ~> \E h \in 1..MaxHeight : decision[s][h] /= Nil

====
__SPECULAR_FILE_END__

# --- files whose upstream copy has no trailing newline ---
strip_final_newline 'LICENSE'

# --- executable bits ---
chmod +x 'scripts/exp/ablation/eval/collect.sh'
chmod +x 'scripts/exp/ablation/eval/run_invariants.sh'
chmod +x 'scripts/exp/ablation/run.sh'
chmod +x 'scripts/exp/ablation/run_matrix.sh'
chmod +x 'scripts/exp/scheduler.sh'
chmod +x 'scripts/exp/usage.sh'
chmod +x 'scripts/infra/clean_states.sh'
chmod +x 'scripts/infra/record_bug.py'
chmod +x 'scripts/infra/setup.sh'
chmod +x 'scripts/infra/start_background.sh'
chmod +x 'scripts/infra/wait_for_pid.sh'
chmod +x 'scripts/infra/watchdog_stuck_loops.sh'
chmod +x 'scripts/launch/adapters/agy.sh'
chmod +x 'scripts/launch/adapters/claude-code.sh'
chmod +x 'scripts/launch/adapters/codex.sh'
chmod +x 'scripts/launch/adapters/copilot-cli.sh'
chmod +x 'scripts/launch/adapters/cursor-cli.sh'
chmod +x 'scripts/launch/adapters/opencode.sh'
chmod +x 'scripts/launch/adapters/pi.sh'
chmod +x 'scripts/launch/launch_bug_classification.sh'
chmod +x 'scripts/launch/launch_bug_confirmation.sh'
chmod +x 'scripts/launch/launch_code_analysis.sh'
chmod +x 'scripts/launch/launch_github_ci.sh'
chmod +x 'scripts/launch/launch_harness_generation.sh'
chmod +x 'scripts/launch/launch_incremental.sh'
chmod +x 'scripts/launch/launch_pipeline.sh'
chmod +x 'scripts/launch/launch_review.sh'
chmod +x 'scripts/launch/launch_single_session.sh'
chmod +x 'scripts/launch/launch_spec_generation.sh'
chmod +x 'scripts/launch/launch_spec_validation.sh'
chmod +x 'scripts/launch/sandbox/backend.mjs'
chmod +x 'scripts/launch/sandbox/capability.mjs'
chmod +x 'scripts/launch/sandbox/leak-probe.mjs'
chmod +x 'scripts/tlc/clean_trace.sh'
chmod +x 'scripts/tlc/run_model_check.sh'
chmod +x 'scripts/tlc/tlc_coverage.py'
chmod +x 'scripts/tlc/validate.sh'
chmod +x 'skills/harness-generation/examples/cometbft/run.sh'
chmod +x 'skills/harness-generation/examples/dpdk-ring/run.sh'

# --- integrity manifest (sha256 of every file in this part) ---
cat > "$MANIFEST" <<'__SPECULAR_FILE_END__'
783756ecb59d8ea48d29528a25a2533efe58a17bebc87496b7907d6b34f467e1  LICENSE
c633d75b9bccd5c4bbb4af876ef71e4c660d141d4dbde919571253ba6484bb59  README.md
418f504230bfb3de0f14140b3544e636c585c0b5e2364c537b6db1271f121ca4  pyproject.toml
ed75ad2e7228401c5f8bf8b2d3b4a69d231d696891fe6d0cc061c4f9e2d77d02  scripts/exp/ablation/REPORT.md
8b477f43fbcfa9b97779e4b966e8b5090368ca6846961169f06e960d62ca316a  scripts/exp/ablation/configs/_defaults.sh
302d4dc096ec40e8a5c3965517f8f61f6fb5e1d942788debfc330c64073af5d2  scripts/exp/ablation/configs/_no-trace-validation.sh
7f668a740bacd681d1442943b5c4b73a2a834f20fac0474ad950d11c084c0334  scripts/exp/ablation/configs/agent-basic.sh
1623fcf4467995e6dce16bd6f54bb26f9062d60e2e921ca99431ecf938a69815  scripts/exp/ablation/configs/agent-tla-tools.sh
138e55767c3b5de3660568c1b86c4d3aa6c4e0160dbac8a1919967e7f3c245f2  scripts/exp/ablation/configs/bare-llm.sh
e8397124497d978bc5e4a79a5215559c0dd6350d53c2defcdd81894b9783974d  scripts/exp/ablation/configs/full.sh
3a276eb9cca7f6afcaccc3e4ec9d1d9ba3c26504e694940c58a4abc29a2ec506  scripts/exp/ablation/configs/no-code-analysis.sh
07b894be0862ed155f32d646127fff7d8c194855a7019176961f6b179b8ac088  scripts/exp/ablation/configs/no-phase-3.sh
476dd70ccc0233371a8aa4169c3d4c0600acb28b1c0db6d12c8fc3ba41b9c281  scripts/exp/ablation/configs/no-scenarios.sh
cf12fa3abc3a3a2a0a8cd29d4d6bcff8be3d69719a25abd3ba0978068200b17e  scripts/exp/ablation/eval/check_invariant.py
d2d471f10bbcdbe33e3b1ac342fbb37f37d389acd62e1f73cc8ac915b304415d  scripts/exp/ablation/eval/collect.sh
f6106ee7f1645341809c22ff03b38eec2e0be7aabcf90b2d84ea9682396ac5e8  scripts/exp/ablation/eval/concretize.py
441d68cc1fd279ae91f479cc4681aa8fd6fd9073ddc4614d0475bbfb0072b0f7  scripts/exp/ablation/eval/run_invariants.sh
127e17e49a882cdb86fdea335da15078dbcfac959833c42f86d0aea45dbfcdff  scripts/exp/ablation/lib/common.sh
327aae0caec91c3adfbf0f6bca21480736a2395bc8ab2ffaeeb4523eeb573c4c  scripts/exp/ablation/lib/prompt.sh
48e00b823709c37dee3a1706e55917b1c4b8c438a14c53360938f6679871763d  scripts/exp/ablation/prompts/agent-basic.md
a4680e94792344daa6549638264442c5339617adac4055e90525f94450cfe9ba  scripts/exp/ablation/prompts/agent-tla-tools.md
a432b26e93538e1af39171c6449211de6d048e3682c7c74a9ee6d74c8f2c2289  scripts/exp/ablation/prompts/bare-llm.md
752a84d31e73b983f8ea1885fa2b4c9dba17aa2990940d73b8c172981a3e5494  scripts/exp/ablation/prompts/full-p1.md
bcc1d193c0a7dc768b287fdee32b0a1998a16d72dc510a5cc11891b7074d6b25  scripts/exp/ablation/prompts/full-p2.5.md
9604ded86fa4eafe70024e0fac4d13ba372aa7d8b022e24a63ccae368047910a  scripts/exp/ablation/prompts/full-p2.md
e2be226b4d8cf853ec485f72b8b0d36e0feeac3920c5b023552c62cf6a410b9a  scripts/exp/ablation/prompts/full-p3a.md
f59cecc88bf660600c7524335de8c4e385b4bbc8c26dcc0ff75b112295974439  scripts/exp/ablation/prompts/full-p3b.md
cea87f16d81110df5772293233fca9523cc806307cc481eee0fe408b3b3c1e21  scripts/exp/ablation/prompts/full-p4.md
a83b7a78fe57ce891ec9bb759bf39c46197e49b0a79c3bf33683312ec4482636  scripts/exp/ablation/prompts/full.md
875fba266d0f4c3d72837de87cfacb4e990a62b2af0d342aa6a55a2864340d76  scripts/exp/ablation/prompts/modeling-requirements.md
9e9f7a89a95e66a83ce0c5d1b307eeef044b7bd8b2b0bdeb7c50b7738455a304  scripts/exp/ablation/prompts/no-code-analysis-p2.md
6f14cf4069fc4b583ddb6ff466fe3604e3a66a6b7a975e239226a84a68257766  scripts/exp/ablation/prompts/no-code-analysis.md
d6bc70bd5b47581a99bc8f9ee31607a1bb4596e64e7c36d6558293fddb56bf1c  scripts/exp/ablation/prompts/no-scenarios-p1.md
6532f581ac15eef5b6e95e75909e5cf1f02cacb5550725cdeaef180809502b06  scripts/exp/ablation/prompts/no-scenarios.md
4933c7d39e3f12031eedbeda252a09ee955475e056ae5c71dc2322af4ba050d4  scripts/exp/ablation/prompts/no-trace-validation-p2.md
0097e65b7b65889b3f30b7c3ae974153d15e7f4acafc08cf4972825a72ebcf86  scripts/exp/ablation/prompts/no-trace-validation.md
63306d5ffcebfa982e12f7e1dc6faf76ca037aacbe3b224a9b77c8f3ca4641b7  scripts/exp/ablation/run.sh
f9753b14fa344da0c3cd41c48a42ca8ba1856b053d84f7f3000a3b1e744aa6c3  scripts/exp/ablation/run_matrix.sh
15c36d4243d3ab12de9beb8f8573897698e9644fa149408de20351b2f7ebcd7b  scripts/exp/ablation/targets.example
2a705e685f9a21b3379be5c3660c0511e69c4cfaa141db1992e5f93df83db85b  scripts/exp/ablation/targets.txt
828076b7ac09f9b0ef365d431b841d4a661ff36af18a57544be1e17a8576225d  scripts/exp/ablation/targets_original.txt
e87fc43057ae82304f95eba8ad1f22476c9842eb03a5fc0fc7b0e62e2b1e1846  scripts/exp/ablation/targets_papaya.txt
2f70f6aac4b0358bbd41095ed2f7abeae40739270170f87038e125d3c995669f  scripts/exp/prompts/raft.md
74c6e312ae57caf70fe37a14c82a02457c941952ce74e7d278822d19a774e550  scripts/exp/prompts/solana_3.md
0218d85a480bfa947726bbe2b7619ff030b22b85ca976e42c90c6005c9380091  scripts/exp/scheduler.sh
51cb9b82d1ed7c6e6e7c9f51cc7ff83479745ba9bec8c4f92beef5b60e49de12  scripts/exp/tasks.queue
cfceb80cf1a22fd2fbec15ae7a4e7f74e193c9de49e2ef2dcda8a50521f7c103  scripts/exp/usage.sh
8368687d2623d05237bff324a313d145730a402138839ace5e22e62487b65995  scripts/infra/bundle_lite.py
7a713366d1d904cd2291e3cb1ff0ba12bfae8f99a6d3fc5b20208e0c8d6d6ad6  scripts/infra/clean_states.sh
8d24d04938d64e3bd24b0f7ca8bda8fe00c7ac0b7222ff269d5e3432cb5deb03  scripts/infra/copilot_mcp.sh
cfc1667392c04a38e09cdb388213df609c80783149fa2d3e2c817dab18af92ac  scripts/infra/record_bug.py
d729432316cbcfa3c7e5f0b28e6cb2a4a23960587e738dadf714709685006593  scripts/infra/setup.sh
6ae5f207da2b8c660948738c8fe85b5759155620091020c4474741a1a8280892  scripts/infra/setup_codex_plugin.py
b03e4fc4394c51d7dd7fdb498b9c8986ae618740bbf98f86cdca0caf239af4a8  scripts/infra/setup_cursor_mcp.py
4919c68e1e62ddece6b4d7e4c66d86911a698c6061e7fa7afdc35f1111b2ffcd  scripts/infra/start_background.sh
3265ee333ca1e75a9dd0900fbdf804b9083aec26cafcaf3b6290664bf09d58d5  scripts/infra/wait_for_pid.sh
a79aa1c45e25f03e909e68b2481169d95dad3b27c56057b3cb69564f11cd0ee9  scripts/infra/watchdog_stuck_loops.sh
35fec2be390e6a91f05d65784b3abdb76bbc4aada666f4dde0217b79d4ba5dec  scripts/launch/adapters/agy.sh
cb3aa3c86f5a2ffb709f4d9be7cb9bb8c56067db1ba2a7d5ed204649a318ecd4  scripts/launch/adapters/claude-code.sh
543b0d40614e6453a37138f9e4dfae9d77f1466ec2669b783c43cb9c33bb0397  scripts/launch/adapters/codex.sh
d9300ea4ae6c51fd011a9f61baa669c19fe078f5426ab151dfe2a229e3ec6041  scripts/launch/adapters/copilot-cli.sh
3a8b6e796e3d1663e614b2310d6376194d9f5f3a1cd6fcf08c76256fbdc02ca7  scripts/launch/adapters/cursor-cli.sh
85a937eb46f9ec96d8502ddac548618132d3744e2f2419409c3bd9efad98b0dd  scripts/launch/adapters/opencode.sh
8dc2fc32a831b1452762410c9342bea18ed093b174d774a27dc0e0b716ea72a1  scripts/launch/adapters/pi.sh
7d12ef7cc1641c9d1a1461bd3635005c1aa1660a1bbda941290b0ba6acb7ab46  scripts/launch/launch_bug_classification.sh
7c5d98c2cd1cb1a4d682cb9959b64dd1bc7350d9eb664abc3cebc198a24cd4fc  scripts/launch/launch_bug_confirmation.sh
0fc4d0ecdfa07c42fe0486c84b70d77ec532752f94030f69f240946371c291d1  scripts/launch/launch_ci_result.sh
a57be48b97333f87a2fc8cb77d4964acb02f38407691a2f7aedba26807d65295  scripts/launch/launch_code_analysis.sh
ab48c389270c290433f6f6e08005e7f45953e7e97aa40d627560adf6fb6236b7  scripts/launch/launch_github_ci.sh
0f2835611d238474468d658920cb6cb136b7760520fb781ec0b0598843425c80  scripts/launch/launch_harness_generation.sh
163bbcb02787139f07fb81e297791483e9c97ce49d61467d5208b9f6297f7ebd  scripts/launch/launch_incremental.sh
e99eb1b86f7a80b6a54642085549f867ad4263d63c50c6b4b4be64ed517ce134  scripts/launch/launch_persistent_findings.sh
7e47e5fe8a951aa326580cb8698a5e1b28d2c48080677322831993109241728c  scripts/launch/launch_pipeline.sh
843ced0b227188afb7f084150b642e9ba0d61d0f8f8110c1a9ec6c5ecb308698  scripts/launch/launch_review.sh
c9f0bd4416976261bb6f8195ba154b45784954a3dbe0677372d6a21475b146ee  scripts/launch/launch_single_session.sh
4f4542e7567026902d5e3cd073f75e08e54062993124aba5904c9245de8f68e6  scripts/launch/launch_spec_generation.sh
e28cec881d02ff119069ee00163ace9adc86734d85a05f0e748c21effa951240  scripts/launch/launch_spec_validation.sh
2598ba7162cfaacb864bb6a4074d4345e4d967d8c4518f578c88811882f8fa65  scripts/launch/sandbox/README.md
a937eca961923eb70d07faf1e1e717597db7b0b2b3b7b5a6a7b4c43b52c2204f  scripts/launch/sandbox/backend.mjs
1042cc6d7778dde0c2acd150f1075442f7d49dd89d57b31878adb7aa20916719  scripts/launch/sandbox/capability.mjs
e9f2c89e463c727ee31cab613912c15c647eb7a6b7a61ec61e6932f1a7471c18  scripts/launch/sandbox/leak-probe.mjs
85be5949bbfaee83526c588266c0af11cc723a2ca7231f30ba93686dcd4e4246  scripts/launch/sandbox/sandbox.default.json
a50cd90004059f4ee433dd9e7d27ce8617beff2eab75d1bc7584d5fdeb8663b1  scripts/tlc/PrintAvailableProcessors.java
87fe1beaa2c9ba8638580f24287a57aedc1dc3a36db7925165137a0637ca2390  scripts/tlc/clean_trace.sh
7b791ea90b322119088deeb825cdbe31542a56f69290a3501a78f70c208f156d  scripts/tlc/parse_tlc_log.py
1ea17e41cc5775c10705ea9a5d0536f33caba370f6e0e8f82576a960baba1d33  scripts/tlc/run_model_check.sh
d8d4ab41ea8753096ffe7027d36578f2811d4e360fe22404f8827ebaaae8731e  scripts/tlc/tlc_coverage.py
c17f02fa99c0e1ef7137dc5c4a963c2b7df5d780a7fb83db69e532dfb51f0d93  scripts/tlc/validate.sh
0f7a3d0b7da0da3b206708eac025295810aa228a21ddfa9e118d7d785a6022da  skills/bug-classification/SKILL.md
c143b2d5c2fd9b5e5a3b6ebbf040fc1ef7ef24923fa110cc4a99a3979c926fa5  skills/bug-classification/guide.md
8df7d6543e0cca41a36b11e9d9580833c07b422a7dc8d7fd7595caaa607686d9  skills/bug-confirmation/SKILL.md
409a5845bfa8ce0394c0955592a285c53b7dc8c9cf425614ae8b44b3cfe2b8e9  skills/bug-confirmation/guide.md
0a7a03090d005075437955517341d24f477b2459fb2494fbdb86aa1ddd5794d3  skills/bug-confirmation/phases/01-investigation.md
a1a6c39f62c29d54ae8dd5f9dc9bb70052922854fabe4531c3b2aa0b34b61e1e  skills/bug-confirmation/phases/02-reproduction.md
3bcef00d46ebae2c36013fa8dadf5c09fed571c88d85c6a19c4c8e9a8cde105b  skills/bug-confirmation/references/persistent-findings.md
ab04fd5a1335ab54c72d36e2641421cdebd21a8d177834d9c8e12df638e17fee  skills/bug-confirmation/references/repair-request-format.md
581007543817eaa12ce4344d2b39700961ee6935d6432459a69e59c25e4e5343  skills/byom/SKILL.md
bd5a0b745f6fcaf99ee2e1d6cfe2ce25d82f5c7bd24f74e1569f3fe187d35895  skills/byom/guide.md
32253a9a5f64987bb36e04257fe8313191a5585e8b7e636043afe1322a68378e  skills/code_analysis/SKILL.md
ba929fd00213988ffa4242743e7c17ced8f13376cdaef60aa173636afd5a12e2  skills/code_analysis/examples/cometbft-modeling-brief.md
651324e6de15d1070bbdb677c5ff82b4941966adad26da25f5353b9226f1ccfc  skills/code_analysis/examples/dpdk-ring-modeling-brief.md
40bb34e1700b9848e159320e35575ec678003271030017fc1c361a95e4fccaba  skills/code_analysis/examples/hashicorp-raft-modeling-brief.md
dbad077a9edfcdcf911f34234d721eb21cab9a667dd0eed55b74974478439734  skills/code_analysis/guide.md
8b4a38e88a179d18cc5621b4192cf8467fd0920353bcf253cd66ebc383e539b2  skills/code_analysis/references/bft-analysis.md
db010a0ed49098d407921103618bad48ea6b5a48919ad310d92be7acc134ec2e  skills/code_analysis/references/bug-archaeology.md
2aad6268e94f4a57522e2583d55aefad8548ca565cc1cd315dc4787bbd1bbaf5  skills/code_analysis/references/concurrent-analysis.md
ccd54be3578ecaf629556f123bc63f704e8e3e107233cf7f07d8428ee0bc6dd5  skills/code_analysis/references/deep-analysis.md
07c0c727fbb9394aa144bea693313b3e7017e474b60b7586807f320e000c6a85  skills/code_analysis/references/distributed-analysis.md
751f8f8ab761a8140782c982b2d041a49104c7027e360f8d526ce3da0288487d  skills/code_analysis/references/modeling-brief-format.md
6fa44f719ef7196a5136465e3526c6d7d4631b13cddabd7d2dc8a4027731e568  skills/harness-generation/SKILL.md
01e7e5de8045d48f06687a6eda8738ecdde739e45784570a048ba2da81c86495  skills/harness-generation/examples/cometbft/INSTRUMENTATION.md
09aa013fd308fa1699424bb1662f879c6a946361a69a2f6e8be9cbe9df21c57b  skills/harness-generation/examples/cometbft/preprocess_trace.py
c411fe42ef632260533c904eb642340d741ba6e24dd3c080544809a3f35e3213  skills/harness-generation/examples/cometbft/run.sh
c052db0697f64728bfc00b25f6aac83543dce18290572da26e4985c3d4468a23  skills/harness-generation/examples/dpdk-ring/rte_ring_tla_trace.h
dc74e9e4b68351e6be19afa911daf05e128b680f240c8562d1ff0aa4c13a7105  skills/harness-generation/examples/dpdk-ring/run.sh
585ae5f28c3aa996b698fefdd54b6e4c9668afcb8859b46a9f39111b0402dea8  skills/harness-generation/examples/dpdk-ring/test_ring_trace.c
54c54730b70ec72e7d76abaf4c1ed3fc3e68e445c6cdd3a8c32f7126cde7c260  skills/harness-generation/guide.md
bafb476f7e31ded9861b2802cd766a368def57502934e985978cfcb423808ce3  skills/harness-generation/references/concurrent-timebox-guide.md
029513e7e558949bd0e9bf94fc3bfff1a0dc3cb9b4ad0acc73b9b9c1021048a0  skills/harness-generation/references/trace-coverage.md
d85e902114b29a80c538ee5a2013ef3b878006b687c1cd5aeafb965569c8fa83  skills/harness-generation/references/trace-module-patterns.md
a5db11d9a21ebd369ed6add6ea2da3edbb739a13fcbe2b36a59142b080c3b09e  skills/incremental-modeling/SKILL.md
410fa0bbd2761031e299bc1f90fb70fda3b2f4166dfb7186171cbe43f021d6cb  skills/incremental-modeling/guide.md
6486453213f36467debdf3500a88b5a49215c59f576fc698c001f7f492f6467f  skills/incremental-modeling/references/final-result.md
9e6540e6e2ffdc0b1b6c054b85f4170f28d6749011a4dc63fb257758743a3485  skills/incremental-modeling/references/generation/01-update-reconnaissance.md
6513ed56bf020e5ed2753396dda35fff33fa19f2177b10b688690cc67ac3fbea  skills/incremental-modeling/references/generation/02-reference-model-generation.md
1f902c58f30e4e8b63468f898f93a3595db17b59c931e1efe65d48e4dc614019  skills/incremental-modeling/references/generation/03-update-focused-analysis.md
78586d6df6bb1378473890bc0244c9011fdbae0a32cc3d1fa4a49bf026f18b1d  skills/incremental-modeling/references/generation/04-update-model-generation.md
8e2f4dc14b61831005f87e2e69260562193f0c399eea602a3329ec23bfba897a  skills/incremental-modeling/references/generation/05-completeness-review.md
34d878e07e9554dd8c1ff921e53c4bcb0adf7e1bba034549cd0f3000308184be  skills/incremental-modeling/references/generation/modular-verification.md
98b4f420cba5b2943d7fded12ad4cbdf000dd3b27d5cedcbc4536657fbb061af  skills/incremental-modeling/references/model-checking/01-update-focused-checking.md
6852e899440941dd83b8ecff99bea6a50f9f9a903e90cbe226985fe7d493aa04  skills/incremental-modeling/references/reproduction/01-confirm-counterexample.md
a2117104be8bd1add8276dcf87cdfb12e6de488d7af627d86fdde56b36ea4848  skills/incremental-modeling/references/validation/01-reuse-prior-harness.md
72e937490e6e839a35f2b9702a5298fcc2e8ad2c30f62d6d869a83681069fd05  skills/incremental-modeling/references/validation/02-update-focused-scenarios.md
b5d7abc71dbf3d4d12721810c131f3681c154cc6ac2d2d1f039ad8df9937ad16  skills/incremental-modeling/references/validation/03-trace-validation-loop.md
0cb0f7615fcb56c9ad64f95a91d38cd848cba3ec12cbc205dc0461c2a4e8c804  skills/incremental-modeling/references/validation/04-validation-completeness.md
95ca7c81bdb1fc887e51167383692b663a688238edb4347df730b215f02f41fa  skills/spec_generation/SKILL.md
d8e05bfa50e2334af1cdf2129b10527bdf96e03c73bc56f48cdad31d8756c3b9  skills/spec_generation/examples/braft/MC.cfg
c89c9ab8f9381a7cb69c953e9f5b7dcccec31fc612ba12763ad1540a07837c0a  skills/spec_generation/examples/braft/MC.tla
99031a07c31be9120f0ff95da77872e41f7c4563ae0cb22500ceeb00439346ad  skills/spec_generation/examples/braft/Trace.cfg
8cc9f794c893c5f3e922872640f21edfc303c57c0f5124141bf83affc3ae22b6  skills/spec_generation/examples/braft/Trace.tla
eb2ef7ad842c3a73782d1417fdaa6b0a93b0bfd7596ca077f101f9d546f7f5f9  skills/spec_generation/examples/braft/base.tla
17dd187ecfd9d95293a3c120b31c014e5bfa572c631ab6936b3614f121c54a89  skills/spec_generation/examples/braft/instrumentation-spec.md
790dcb2a267bef5815bae4e2aa19d29918be827f6b2dbbabcc98d7cc90f750d5  skills/spec_generation/examples/cometbft/MC.cfg
1e5db711ad3b03d89989cfde6118a828ad3a782295981d15600c8c6874d74cdd  skills/spec_generation/examples/cometbft/MC.tla
492ee593e5ba9076bce20bc443fd65267cfb08fcf9e6a7b8b8230813c922660f  skills/spec_generation/examples/cometbft/MC_hunt_ve_live.cfg
4c1ffb72955f8b3743c110d2b719654732abff8a806fac46fbc28451665d9a4d  skills/spec_generation/examples/cometbft/Trace.cfg
24d2795c79e2402c867fa7d3bd23b637b84dbef131cc9da32cc0359ae5c9953d  skills/spec_generation/examples/cometbft/Trace.tla
229709aec9d0b3b62ae1bc8eccd4a7a8dde8aa0eea1c775e3f8d5e0f90ca8e9e  skills/spec_generation/examples/cometbft/base.tla
__SPECULAR_FILE_END__

# --- verify this part ---
if command -v sha256sum >/dev/null 2>&1; then
  sha256sum -c --quiet "$MANIFEST" || die "unpacked files do not match the manifest"
  echo "Part 1: all files match the sha256 manifest."
elif command -v shasum >/dev/null 2>&1; then
  shasum -a 256 -c "$MANIFEST" >/dev/null || die "unpacked files do not match the manifest"
  echo "Part 1: all files match the sha256 manifest."
else
  echo "warning: no sha256sum/shasum found; integrity check skipped" >&2
fi
: > "$PREFIX/.specular-install/part1.ok"
