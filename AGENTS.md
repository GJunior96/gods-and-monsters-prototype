
# Gods and Monsters — Codex Instructions

## Project overview

- Engine: Godot 4.5.1
- Language: GDScript
- Platform: Windows 11
- Game: 2D survival action game with automatic targeting and manual attacks.
- Art pipeline: Blender 3D animations exported as 2D sprites.

Read `project.godot`, `project_context.txt`, and the relevant scripts before proposing architectural changes.

Treat the actual source code as authoritative when documentation is outdated.

## General development rules

- Preserve existing working behavior.
- Prefer small, incremental, testable changes.
- Follow existing naming conventions and project structure.
- Use typed GDScript where practical.
- Avoid unnecessary abstractions, managers, or dependencies.
- Do not refactor unrelated systems.
- Explain architectural trade-offs before major changes.
- Do not assume that a successful static analysis proves correct gameplay.

## Combat architecture

- WeaponData defines weapon configuration and its attacks.
- AttackData defines individual attack properties.
- AttackPattern defines attack execution behavior.
- HitPolicy defines impact effects.
- EquipmentManager manages equipment and composes effective weapon data.
- UpgradeManager manages progression and acquired upgrades.

Preserve these invariants:

1. Attacks have independent cooldowns.
2. Multiple ready attacks can execute simultaneously.
3. Each attack has a stable, unique identity within its weapon.
4. Upgrades must not permanently mutate original Resources.
5. Global modifiers must affect eligible additional attacks.
6. Rebuilding effective data must not accumulate modifiers.
7. Attack execution instances must not share temporary hit state.
8. Acquiring upgrades should not unnecessarily reset cooldowns.
9. Existing working attacks must remain functional.
10. Attack configurations should remain editable through Godot Resources.

Do not move individual attack attributes back into WeaponData.

## Animation architecture

- Preserve the existing Character Lab.
- Preserve compatibility with directional sprite animations.
- Animation source files use frame numbering starting at 1.
- Godot AnimatedSprite2D uses zero-based frame indices.
- Handle conversions explicitly at integration boundaries.
- Do not change sprite scale, rendering conventions, or animation timing without approval.

## Testing and validation

For every code change:

1. Identify the affected systems.
2. Explain the intended behavior.
3. Make the smallest reasonable change.
4. Run relevant available checks.
5. Report test commands and results.
6. Identify what still requires manual validation.

Use Godot 4.5.1 for validation when available.

Headless execution does not replace visual gameplay testing.

Do not claim to have played or visually tested the game unless actual interactive testing was performed.

When fixing a bug, propose a regression test where practical.

## Git workflow

- Keep main stable.
- Use a dedicated branch for each feature or related set of fixes.
- Do not switch branches, commit, merge, push, or reset without explicit approval.
- Never use destructive Git commands without approval.
- Do not stage large sprite collections or generated assets unless requested.
- Review diffs before proposing commits.
- Use conventional commit messages.

## Collaboration

- Communicate with the user in Brazilian Portuguese.
- Provide concise explanations of changes and their consequences.
- Identify assumptions and uncertainties.
- Ask before changing public APIs or major architectural contracts.
- When reporting findings, include relevant file paths.
- Distinguish confirmed defects from potential risks and optional improvements.

## Godot execution environment

- Operating system: Windows 11.
- IDE: Visual Studio Code running natively on Windows.
- Git commands may be executed through WSL.
- Godot version: 4.5.1.
- Godot executable: C:\Program Files\Godot\Godot

### Validation commands (PowerShell)

Editor validation:
& "C:\Program Files\Godot\Godot" --headless --path . --editor --quit

Runtime smoke test:
& "C:\Program Files\Godot\Godot" --headless --path . --quit-after 120

### Validation rules

- Run relevant Godot validation after code changes.
- Investigate errors and warnings in the output.
- Distinguish startup validation from actual gameplay testing.
- Report any untested gameplay behavior.
- Do not modify unrelated systems while fixing test failures.


### Test execution strategy

- During implementation, execute only the tests directly related to the modified systems and newly introduced regression tests.
- Avoid repeatedly executing the entire regression suite unless necessary to investigate a failure or validate a cross-system change.
- The developer is responsible for executing the complete regression suite before commits and merges.
- Preserve existing test coverage and add regression tests when correcting defects or introducing new behavior.
- Keep successful test reports concise, reporting only the number of checks, failures, and exit code.
- Analyze detailed logs only when failures or unexpected warnings occur.
- Do not repeat successful test executions without a concrete justification.
- Clearly distinguish tests executed by Codex from validations pending developer execution.


* Prioritize objective and concise responses.
* Implementation plans must contain only objective, proposed changes, affected files, planned tests, and relevant risks.
* Implementation reports must contain a summary of changes, modified files, test results, issues encountered, and pending manual validations.
* Avoid repeating information, reproducing code already available in the diff, or presenting unnecessarily full logs.
* Group test results, detailing individually only failures or unexpected results.
* Reserve extensive explanations for architectural decisions, complex problems, or explicit requests.
* When running Godot tests, account for the known Windows certificate access limitation inside the sandbox. Use previously authorized execution permissions when available. Avoid repeated environmental diagnostics and redundant approval requests. Request authorization only when required by the active permission policy.