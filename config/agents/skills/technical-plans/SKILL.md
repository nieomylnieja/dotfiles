---
name: technical-plans
description: >-
  Create or restructure technical implementation plans for work across multiple
  PRs, services, or teams. Establish vocabulary, the target solution, dependencies,
  and acceptance criteria. Use for an unclear integration plan or delivery roadmap,
  not a small task checklist, PR description, or operational runbook.
---

# Technical implementation plans

Write a plan that lets a new reader understand the intended solution and choose the next implementation slice.
Support both human review and agent execution without requiring the conversation history.

## Ground the plan

Read the existing plan, relevant requirements, user decisions, and implementation evidence before asking questions.
Identify the intended reader, business outcome, scope, and constraints.
Separate settled requirements, engineering proposals, open decisions, and dated implementation facts.
When sources conflict, record which decision governs and link to the evidence.
Preserve explicit user corrections rather than silently restoring an older proposal.

Inspect enough implementation to verify important service boundaries and existing patterns.
Use the system's established architecture and terminology.
Mark an unverified detail as such instead of turning a plausible design into a claim about current behavior.

## Give the main document a clear direction

Choose sections that answer the reader's questions, usually in this order:

1. **Overview:** explain the intended final solution in a few paragraphs.
   State the business outcome, principal components, ownership, and main flow.
   Keep API payloads, table columns, and edge cases in later reference material.
   A diagram supplements this written explanation.
2. **Vocabulary:** define business terms before using them in rules.
   Distinguish terms with different effects, such as total allowance versus remaining balance.
   Resolve overloaded words, units, and lifecycle transitions.
   Include terms that affect decisions; omit a general technology glossary.
3. **Rules and scope:** collect settled behavior, constraints, and meaningful exclusions.
   Link each important rule to its authority.
   Label examples and proposed numerical values so they cannot become accidental requirements.
4. **Solution and ownership:** explain component responsibilities, sources of truth, and important trust or transaction boundaries.
   State the reasons for consequential choices.
   Describe target architecture separately from current delivery status.
5. **Delivery order:** group work into milestones that produce usable, testable behavior.
   Show the PR-sized slices, dependencies, and acceptance criteria within each milestone.
6. **Decisions and release gates:** name each unresolved choice, who must decide, and which slice or release it blocks.
   Distinguish an assigned owner from a suggested owner or an unassigned responsibility.

Adapt this structure to the work.
Do not add empty sections or force every plan into a fixed number of milestones.
Keep dependency and verification detail beside the deliverable it governs.

## Define executable slices

For each slice, specify:

- The behavior or interface it delivers and the scope it leaves for another slice.
- The prerequisite contracts, upstream work, and external decisions.
- An observable completion condition, including relevant failure or retry behavior.
- The verification boundary: for example, database integration, provider sandbox, or browser E2E.

Use a concrete before/after example when arithmetic, dates, state transitions, or ownership can be misunderstood.
Distinguish the final product contract from an early sandbox or compatibility slice.
Integrate frontend and backend capabilities incrementally when that enables useful testing.
Keep proposals visibly conditional until their contracts have been verified.

Preserve existing slice identifiers and links when reorganizing a plan.
Identify setup or upstream coordination separately from a customer-visible capability.
Choose tests for the behavior and project conventions; do not mandate TDD or duplicate coverage by default.

## Simplify an existing plan

Inventory unique requirements, decisions, examples, dependencies, and acceptance cases before trimming.
Give each rule one authoritative home and link to it from dependent sections.
Remove repeated explanations and superseded conversational history.
Keep exact heads, CI results, deployments, and dated findings in snapshots or verification reports.

Move substantial implementation contracts into a focused reference when they obscure the delivery order.
Tell readers when they need that reference.
Keep the main plan sufficient to understand the solution, decide what comes next, and assess readiness.
Splitting files is useful only if it improves those tasks.

## Verify and deliver

Compare the revision against the original requirements and decisions.
Check that no unique constraint or acceptance case disappeared during restructuring.
Check links and heading anchors, including links across documents.
Follow the project's Markdown and prose checks when available.

Read the result without relying on conversation context:

- What are we building, and what do its business terms mean?
- Which component owns each effect and source of truth?
- What ships first, and what must precede the next slice?
- What proves each slice works?
- Which decisions remain open, and when must they be resolved?
- Where can an implementer find detailed contracts and failure cases?

Report substantive structural changes and the checks performed.
Shortening is useful only when the plan remains complete and easier to use.

When publication is requested, use the destination's format and replace local links with verified shared URLs.
Preserve the distinction between the plan, implementation reference, source evidence, and operational guide.
Read back published content and verify the diagram source remains editable.

## Further guidance

- [Design Docs at Google][design-docs]: scope, overview, decisions, and tradeoffs.
- [arc42 solution strategy][arc42-strategy] and [glossary][arc42-glossary]: architectural direction and shared vocabulary.
- [Diátaxis][diataxis]: organize material around the reader's distinct needs.

[design-docs]: https://www.industrialempathy.com/posts/design-docs-at-google/
[arc42-strategy]: https://docs.arc42.org/section-4/
[arc42-glossary]: https://docs.arc42.org/section-12/
[diataxis]: https://diataxis.fr/
