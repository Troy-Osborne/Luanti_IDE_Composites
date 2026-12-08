# User experience contract — guidance without confinement

This is a cross-cutting acceptance contract for every new game feature. The game is a working environment, not a sequence of compulsory quests. Examples are not boundaries. Stage S00 is frozen for the current playtest; later implementations must incorporate these rules incrementally.

## Defaults and agency
- Guided exploration is the default. Explain purpose, what can be changed, the immediate goal, and one practical first action. Use short progressive disclosures rather than covering the world in modal tutorials.
- Never assume users have programming knowledge. Define unfamiliar terms in context, give a concrete example, and make fuller help available.
- Help remains available on every screen and object interaction; use a visible Help/Why control where native hover tooltips are unavailable. Keyboard alternatives and readable labels are required; never rely on colour alone.
- After a successful action, show what actually changed, what the user can reasonably do next, and why. Include a way back, an alternative approach, and where applicable undo.
- Suggest actions using actual prerequisites and current context. Highlight only applicable actions. If unavailable, explain what is missing and how to obtain it.
- Offer Guided, Assisted and Independent modes, independently configurable per tool. Default to showing first-use help for each newly encountered capability. Ask whether to suppress repeat tips; never silently disable new-feature help. Offer replay/reset and permanent Help access.
- A user leaving the introductory route is exploring, not failing. Do not forcibly redirect, lock the toolbox or assume an unrecognized goal is incorrect. Ask what they want only when needed.
- For unfamiliar but valid configurations, explain tradeoffs, relevant constraints, alternative strategies, and what evidence would distinguish them. Permit experimentation in a safe preview or disposable workspace.
- Invalid inputs: distinguish syntax, incompatible type, missing prerequisite, permissions, unavailable provider, timeout, stale state, and internal defect. Include actionable recovery, preserved state and trace ID. Do not claim a rollback succeeded without evidence.
- Destructive/irreversible changes and external effects require explicit preview/confirmation as appropriate. Important validation and safety notices remain enabled in every mode.

## Extension-facing contract (proposed, not yet implemented)
Interaction descriptors can optionally declare:
- stable object/action/field IDs, descriptor revision, short label, purpose, examples, contextual help, units, default and valid range;
- prerequisites, availability reason, effect category, expected observable result, alternative actions, undo/recovery path;
- success/failure response templates, severity and trace IDs;
- next-action edges with applicability predicates and rationale, never arbitrary commands embedded in external text;
- guidance topic ID and revision, allowing new functionality to introduce new help without resetting all preferences.

A trusted local renderer validates descriptors, escapes content and checks actual permissions and current state on action submission. Local and external providers use the same help vocabulary. Extensions may offer bespoke interaction modes; the contract describes user outcomes, not a compulsory widget library.

Separate onboarding progress and preferences from functional state. Opening, closing or suppressing help cannot alter simulation behaviour. Live feedback loops continue independently of a formspec. A tutorial is a set of observations and optional actions, not a privileged alternative execution path.

## UX definition of done
For each new stage, add a short introductory path, a deliberate off-path task, a recoverable invalid action and a repeat-use test. Where applicable also test help with a disconnected external provider and stale state.
1. New user can discover purpose and perform a basic useful action without reading source code.
2. Result and next steps are intelligible, and a different valid path still works.
3. A failure explains why, suggests safe recovery, retains state and emits a traceable diagnostic.
4. Help suppression, replay and independent mode work without changing the functional result.
5. Every user-facing action can be reached and understood without relying only on colour or hover.
6. Critical confirmations remain regardless of assistance preference.

## Diagnostic evidence (planned for post-S00)
Emit structured IDE-LAB events: help_open, help_dismiss, suggested_action, action_attempt, action_outcome, recovery_offer, recovery_outcome. Record build, session, object/action ID, descriptor revision, outcome, error category, trace ID and applicable suggestion IDs. Never log private document contents, secret values, access tokens or arbitrary form text by default. These events prove that a path was offered or invoked, not that the user understood it.

Ask the tester only what the log cannot show: Was the purpose clear? Could you find the next action? Was the alternative understandable? Did you feel trapped, interrupted, or unsure? Observe rather than assume comprehension.
