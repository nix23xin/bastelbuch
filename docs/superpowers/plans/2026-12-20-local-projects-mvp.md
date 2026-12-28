# Lokaler Projekt-MVP Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace sample projects with editable projects, statuses, checkable steps, and local persistence in the macOS app.

**Architecture:** Keep `AppShell` and the existing visual style. Add one model/store file using `shared_preferences` to persist a JSON list in the app's local preferences; wire the project list and overview actions to that store.

**Tech Stack:** Flutter/Dart, `shared_preferences`, `flutter_test`.

**Spec:** `docs/superpowers/specs/2026-12-20-local-projects-mvp-design.md`

## Global Constraints

- Store project data locally in the app; do not add authentication, cloud sync, encryption, or backup.
- Keep the existing app shell and styles; do not rewrite unrelated inventory/shopping/settings screens.
- Reject blank project titles and require confirmation before deleting a project.
- Never replace unreadable persisted data with an empty list and then overwrite it silently.

## Review Focus

- Whitespace-only titles must be rejected (Task 2 form validation test).
- A project with zero steps must display 0% progress without division errors (Task 1 model test).
- Completed steps and project status must survive serialization (Task 1 round-trip test).
- Invalid stored JSON must surface an error without being overwritten (Task 1 corrupt-data test).
- Deleting the final project must leave an empty list after reload (Task 2 persistence test).

---

### Task 1: Project model and local store

**Files:**
- Modify: `pubspec.yaml`
- Create: `lib/project_store.dart`
- Create: `test/project_store_test.dart`

**Interfaces:**
- `ProjectStatus { planned, inProgress, paused, completed }`.
- `ProjectStep({required String title, bool isDone = false})`.
- `CraftProject({required String id, required String title, required ProjectStatus status, required List<ProjectStep> steps})` with `double get progress` returning `0` for an empty step list.
- `ProjectStore.loadProjects() -> Future<List<CraftProject>>` and `ProjectStore.saveProjects(List<CraftProject> projects) -> Future<void>`. 
- Persist all fields as JSON under the `projects_v1` preference key using `shared_preferences`.

- [ ] Add failing store tests for empty storage, a full status/step round-trip, zero-step progress, and invalid JSON.
- [ ] Add `shared_preferences` and implement the model/store.
- [ ] Run `flutter test test/project_store_test.dart`; all store tests pass.

### Task 2: Wire project UI and CRUD

**Files:**
- Modify: `lib/main.dart`
- Modify: `test/widget_test.dart`

**Interfaces:**
- `AppShell` owns the loaded `List<CraftProject>` and writes changes with `ProjectStore.saveProjects`.
- Project form creates or edits title, one of the four statuses, and newline-separated step titles.
- Project cards show status and step progress, allow checking/unchecking steps, and offer edit/delete actions; deletion requires confirmation.

- [ ] Add failing widget tests for creating a project, rejecting a blank title, toggling a step, and deleting the last project.
- [ ] Replace hardcoded overview/project samples with stored data and connect create/edit/delete/status/step interactions.
- [ ] Run `flutter test`; the widget and store tests pass, including reload after deletion.

### Task 3: Verify the macOS MVP

**Files:**
- No additional source files.

- [ ] Run `flutter pub get`.
- [ ] Run `flutter analyze`; no errors or warnings beyond the known `material.dart` deprecation infos.
- [ ] Run `flutter test` and `flutter run -d macos`; confirm the project list is usable and persists after restarting.
