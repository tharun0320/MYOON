---
name: agent-handoff
description: "Prepare or consume a WearNow Codex–Claude handoff for substantive work, preserving uncommitted files and explicit task ownership."
---
# agent-handoff

## When to use
Prepare or consume a WearNow Codex–Claude handoff for substantive work, preserving uncommitted files and explicit task ownership.

## Required context
Read the active root instructions and [shared policy](../../../docs/ai/README.md), then [HANDOFF](../../../docs/ai/HANDOFF.md), [WORKING_WITH_BOTH](../../../docs/ai/WORKING_WITH_BOTH.md), [FEATURE_STATUS](../../../docs/ai/FEATURE_STATUS.md), [DEVELOPMENT_WORKFLOW](../../../docs/ai/DEVELOPMENT_WORKFLOW.md).

## Workflow
1. Outgoing: record agent/date/request, exact changed files, checkpoint and what was deliberately not implemented.
2. List commands actually run with pass/fail/not-run, logs/screenshots and unresolved issues; separate prior reports from independent checks.
3. Record design decisions, required owner review and the next authorized action; release edit ownership when stopping.
4. Incoming: inspect the handoff, current Git status and relevant task delta before editing; verify dependencies and appropriate checks.
5. Agree one edit owner and stay within the owner's scope; archive dated handoffs only for useful milestones.

## Relevant files
- [docs/ai/HANDOFF.md](../../../docs/ai/HANDOFF.md)
- [docs/ai/handoffs/2026-10-27-account-landing.md](../../../docs/ai/handoffs/2026-10-27-account-landing.md)

## Constraints
No automatic agent dispatch, commits, remote messages or changes outside the authorized task.

## Verification
Ensure another agent can locate the files/evidence and continue without assuming a live session or discarding work.

## Deliverables
A current HANDOFF.md, meaningful history when needed and a clear ownership/approval boundary.

## Common mistakes
Confusing a handoff with permission to message another chat, start a new feature or edit simultaneously.
