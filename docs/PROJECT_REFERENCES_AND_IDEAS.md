# Personal Space: project references and ideas

This document collects projects to study and possible improvements for Personal Space. The repositories are references for product and implementation ideas; they are not dependencies, endorsements, or commitments to copy code. Check each project's current license and attribution requirements before reusing any code or assets.

## Current project direction

Personal Space is a Windows-first personal organizer built with Flutter and SQLite. Its backend is migrating from FastAPI to Java/Spring Boot; the previous implementation is retained in `legacy/python-backend` as a reference. Restore feature and data parity before expanding the product scope.

## GitHub projects worth studying

| Repository | What to look at | Ideas that may transfer |
|---|---|---|
| [StudyFlow](https://github.com/elieh999/studyflow) | A Flutter study planner with courses, assignments, focus timer, flashcards, grades, and local SQLite storage. | A tidy course-to-assignment workflow, study insights, and how study notes can connect to revision. Compare its scope with Personal Space's existing study and focus features before adding anything. |
| [Komorebi](https://github.com/MushiSenpai/komorebi) | A Flutter, SQLite-based personal productivity app with tasks, calendar, notes, and a task-linked Pomodoro timer. | Review its screen organization and how it keeps the timer connected to a task. Its platform and feature scope differ, so treat it as UI and workflow inspiration. |
| [Super Productivity](https://github.com/super-productivity/super-productivity) | An offline-first planner combining tasks, time tracking, and focus sessions. | Study timeboxing, daily planning, flexible focus sessions, and the way tracked time is presented back against tasks. |
| [ActivityWatch](https://github.com/ActivityWatch/activitywatch) | A privacy-focused activity tracker with local storage and modular watchers. | Learn from clear opt-in controls, activity categories, idle detection, and transparent local data handling. Personal Space already has optional activity tracking, so focus on privacy controls and understandable summaries. |
| [AppFlowy](https://github.com/AppFlowy-IO/AppFlowy) | A large Flutter workspace for notes, projects, and collaboration, with local and synced workspace concepts. | Study navigation, document and task organization, and recovery around interrupted sync. It is a broad collaborative product, while Personal Space is a single-user local-first desktop app. The repository lists AGPL-3.0; review carefully before considering code reuse. |
| [Flutter samples](https://github.com/flutter/samples) | Official Flutter examples, including desktop-oriented patterns. | Use for small, focused examples of Flutter UI, platform behavior, accessibility, and app structure rather than copying a whole application. |
| [Caledoro](https://github.com/choonhows/Caledoro) | Flutter offline-first planner with task-linked focus and calendar workflows. | Review its compact capture and focus navigation patterns; Personal Space remains Windows-first. |
| [FocusFlow](https://github.com/ainews1/focusflow) | Flutter local-first tasks, calendar, Pomodoro timer, and AI assistant. | Compare quick task entry and explicit local data ownership; do not duplicate its architecture wholesale. |

These repositories are learning references only. No source code or assets from them have been copied into Personal Space. Check each repository's current license before considering reuse. This document is the project's attribution and reference record; it does not imply endorsement or affiliation.

## A practical order for improvements

### 1. Make the existing app dependable

- Complete the Windows workflows and improve clear loading, empty, offline, and failure states.
- Finish a documented backup and restore walkthrough, including confirmation that restored data is usable.
- Add versioned database migrations so future updates can change the schema safely.
- Review larger local datasets for slow screens and searches; fix measured bottlenecks.
- Prepare a distributable Windows build and verify installation and upgrade behavior on another Windows setup.

### 2. Make daily planning easier to understand

- Review the dashboard and weekly schedule as one workflow: see commitments, choose a task, start focus, and record completion.
- Make it easy to reschedule missed work without losing the original task details or its history.
- Improve study summaries so planned time, completed focus time, and task progress are easy to distinguish.
- Refine browser pairing and editable site categories before expanding activity tracking.

### 3. Make local AI useful and reviewable

- Improve the quality of daily plans using the user's schedule, priorities, and available time.
- Keep proposed edits visible for review before they change tasks or plans.
- Show when the local model is unavailable and provide a useful non-AI path through the same workflow.
- Document which information is sent to the local model and keep the user's ability to accept or reject suggestions clear.

### 4. Strengthen privacy and recovery before sync

- Add an optional retention setting for screen and browser activity history.
- Keep activity tracking off until the user enables it, and make pausing, clearing, and excluding titles easy to find.
- Complete and review encrypted sync only after conflict handling, key recovery, retry behavior, and restore workflows are dependable.
- Defer cloud deployment until the security, access, cost, monitoring, and recovery plans are reviewed.

### 5. Consider new features only after the foundations

- A command palette or quick-capture shortcut could speed up adding a task or note, if it fits the current Windows app structure.
- A lightweight weekly review could summarize completed work, unfinished plans, and focus time, with links back to the underlying records.
- Calendar import/export could be explored if the current weekly schedule is not enough for the user's workflow.
- Mobile support should stay a later decision, consistent with the current roadmap.

## Suggested learning plan

1. Compare the study workflows in StudyFlow and Super Productivity with the existing Personal Space study calendar and task-linked focus flow.
2. Review ActivityWatch's privacy and activity-category approach against the current optional screen and browser tracking controls.
3. Study Flutter samples and Komorebi for desktop interaction details that improve existing screens.
4. Pick one improvement from the roadmap, implement it in a small reviewable change, and update the documentation with what changed and how it was checked.

## Applied improvement

- Added global task quick capture from the Windows app bar and `Ctrl+Shift+N`. It creates a normal pending task through the existing authenticated local API, so captured items immediately appear on Home and Tasks. This applies the quick-capture workflow idea from the local-first planner references without importing their code.

Treat the ideas above as candidates to evaluate against actual project gaps. Avoid adding features just to make the project larger; a reliable, well-documented desktop app is a stronger result.
