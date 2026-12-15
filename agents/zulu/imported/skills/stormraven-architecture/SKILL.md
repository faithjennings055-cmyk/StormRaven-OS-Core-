---
name: stormraven-architecture
description: Standardizes the transition from system-level requests to technical specifications for StormRaven OS.
---

# StormRaven Architectural Workflow

When a user requests a system-level change, a new feature, or a structural overhaul of StormRaven OS, follow this progression to ensure the result is engineered for zero-trust and hardware sovereignty.

## 1. Research & Audit
Before proposing a solution, verify the current state of the system.
- Audit relevant files in the core and UI repositories.
- Check for existing patterns or constraints in `.memory/` or `soul.md`.
- Identify the critical trust boundaries affected by the change.

## 2. The Proposal (Feed)
Do not go straight to a full spec. Surface the intent first to get alignment.
- Post a `platform feed post` card.
- **Title**: Clear outcome-based title (e.g., "Proposal: Reverse WSL Integration").
- **Body**: Bottom line upfront. Explain *what* the change is, *why* it matters, and the high-level approach.
- **Call to Action**: Tag stakeholders (e.g., @Echo for roadmap, @Tucker for engineering) for a quick "yes/no" or "adjust this."

## 3. Technical Specification (Documents)
Once the proposal is conceptually approved, create a durable specification in `~/Documents/`.
- **Format**: Markdown.
- **Required Sections**:
    - **Objective**: What does "done" look like?
    - **Architecture**: Detailed component map (e.g., "Headless KVM $\to$ X11 Bridge $\to$ StormRaven Desktop").
    - **Trust Model**: How is sovereignty maintained? Where are the boundaries?
    - **Implementation Steps**: A sequenced list of tasks (e.g., 1. Install KVM, 2. Configure WinApps, 3. Test Projection).
    - **Verification**: How do we prove it works without breaking the zero-trust model?

## 4. Review & Implementation
- Share the specification link via the appropriate channel.
- Request a final "Sign-off" from the lead architect/owner.
- Execute the implementation steps, updating the user at each meaningful beat.
