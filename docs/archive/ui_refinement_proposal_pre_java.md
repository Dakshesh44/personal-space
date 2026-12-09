# Archived UI proposal

This proposal predates the Java backend migration and is retained for history. The current project direction and migration status are documented in [the roadmap](../ROADMAP.md).

# Personal Space — Sidebar Refinement & Feature Expansion

Refine the existing Flutter Windows desktop UI: keep the current 8-tab dark sidebar identity, improve visual consistency, and progressively surface backend features that are already supported by the API but not yet exposed in the Flutter app.

## Scope & Phasing

This is a very large request spanning **all 8 pages + shared components + visual theme**. It cannot be done safely in one pass. The plan breaks the work into **phases**, each independently deployable and testable.

> [!IMPORTANT]
> **Phase 1** covers visual refinement and the sidebar polish — the highest-impact, lowest-risk changes. Subsequent phases add functionality page by page. Each phase should be reviewed and merged before the next begins.

---

## Phase 1 — Visual Refinement & Sidebar Polish

### Shared Design System

#### [MODIFY] [app_widgets.dart](file:///c:/Users/Dakshesh%20N/Desktop/Personal%20Space/personal_space_app/lib/app_widgets.dart)

- Add shared constants: `appSpacing`, `appRadius`, `appTransitionDuration`
- Add a lighter [Panel](file:///c:/Users/Dakshesh%20N/Desktop/Personal%20Space/personal_space_app/lib/app_widgets.dart#81-101) variant (`PanelLight`) for secondary content that isn't a card
- Add reusable `SectionDivider`, `InlineLabel`, and `QuickActionButton` widgets
- Standardize [Panel](file:///c:/Users/Dakshesh%20N/Desktop/Personal%20Space/personal_space_app/lib/app_widgets.dart#81-101) border radius from `18` → `14` for a tighter, cleaner look
- Reduce [MetricCard](file:///c:/Users/Dakshesh%20N/Desktop/Personal%20Space/personal_space_app/lib/app_widgets.dart#102-135) internal padding for less oversized cards

#### [MODIFY] [main.dart](file:///c:/Users/Dakshesh%20N/Desktop/Personal%20Space/personal_space_app/lib/main.dart)

- **Sidebar**: Increase vertical spacing between `NavigationRail` destinations via `NavigationRailDestination` padding
- **Sidebar**: Ensure consistent icon sizing (`22px` outline, `22px` selected)
- **Sidebar**: Refine active-state indicator: tighter pill shape, subtle purple glow
- **Sidebar**: Consistent typography: `fontFamily: 'Segoe UI Variable'` fallback for Windows
- **App bar**: Tighten spacing, reduce visual weight of connection badge
- **Transitions**: Add `AnimatedSwitcher` around `IndexedStack` for smooth page transitions (or use `PageTransition` wrapper)
- **Theme**: Reduce default button padding, tighten dialog border radius from `18` → `14`

### Per-Page Visual Cleanup (Layout Only — No New Features)

#### [MODIFY] [dashboard_page.dart](file:///c:/Users/Dakshesh%20N/Desktop/Personal%20Space/personal_space_app/lib/dashboard_page.dart)

- Reduce oversized metric cards (smaller padding, compact text)
- Add more whitespace between sections (`SizedBox(height: 28)` between panels)
- Use inline text rows instead of card-wrapping for simple data (next event, streak count)
- Improve page hierarchy: clear section headings with `SectionDivider`

#### [MODIFY] [tasks_page.dart](file:///c:/Users/Dakshesh%20N/Desktop/Personal%20Space/personal_space_app/lib/tasks_page.dart)

- Consistent button/form styling with theme
- Tighter task row spacing

#### [MODIFY] [goals_page.dart](file:///c:/Users/Dakshesh%20N/Desktop/Personal%20Space/personal_space_app/lib/goals_page.dart)

- Reduce card sizes, improve grid density
- Better progress bar styling

#### [MODIFY] [roadmaps_page.dart](file:///c:/Users/Dakshesh%20N/Desktop/Personal%20Space/personal_space_app/lib/roadmaps_page.dart)

- Cleaner milestone sections, tighter cards

#### [MODIFY] [notes_page.dart](file:///c:/Users/Dakshesh%20N/Desktop/Personal%20Space/personal_space_app/lib/notes_page.dart)

- Consistent card sizing with other pages

#### [MODIFY] [schedule_page.dart](file:///c:/Users/Dakshesh%20N/Desktop/Personal%20Space/personal_space_app/lib/schedule_page.dart)

- Consistent event row styling

#### [MODIFY] [analytics_page.dart](file:///c:/Users/Dakshesh%20N/Desktop/Personal%20Space/personal_space_app/lib/analytics_page.dart)

- Reduce metric card size, improve section hierarchy

#### [MODIFY] [assistant_page.dart](file:///c:/Users/Dakshesh%20N/Desktop/Personal%20Space/personal_space_app/lib/assistant_page.dart)

- Consistent message bubble styling

---

## Phase 2 — Tasks: Subtasks, Filter Tabs, Projects

#### [MODIFY] [tasks_page.dart](file:///c:/Users/Dakshesh%20N/Desktop/Personal%20Space/personal_space_app/lib/tasks_page.dart)

- Add tab bar: Today / Upcoming / Overdue / All / Completed
- Add subtask support: inline expandable subtask list per task (backend already has `task_subtasks` table)
- Add project grouping: group tasks by `project_id` with collapsible sections
- Quick completion: checkbox toggle in the task row

#### [MODIFY] [backend_client.dart](file:///c:/Users/Dakshesh%20N/Desktop/Personal%20Space/personal_space_app/lib/backend_client.dart)

- Add `listSubtasks(taskId)`, `createSubtask(taskId, ...)`, `updateSubtask(...)`, `deleteSubtask(...)` methods wrapping existing API endpoints

---

## Phase 3 — Goals: Habits, Streaks, Milestones

#### [MODIFY] [goals_page.dart](file:///c:/Users/Dakshesh%20N/Desktop/Personal%20Space/personal_space_app/lib/goals_page.dart)

- Add connected habits section (backend `habits` table already exists)
- Show streak visualization inline in goal cards
- Add milestones linked to goals (via roadmaps)
- Goal activity/history panel

#### [MODIFY] [backend_client.dart](file:///c:/Users/Dakshesh%20N/Desktop/Personal%20Space/personal_space_app/lib/backend_client.dart)

- Add `listHabits()`, `createHabit(...)`, `logHabit(habitId)`, `habitStreak(habitId)` methods

---

## Phase 4 — Home Dashboard: Full Integration

#### [MODIFY] [dashboard_page.dart](file:///c:/Users/Dakshesh%20N/Desktop/Personal%20Space/personal_space_app/lib/dashboard_page.dart)

- Habits section: show today's habits with check-off
- Focus summary: total focus minutes today
- "What should I do now?" quick AI button
- Quick Add FAB or inline row
- Streaks summary
- Better schedule/event integration

---

## Phase 5 — Notes, Timeline, AI Space, Analytics Expansion

#### [MODIFY] [notes_page.dart](file:///c:/Users/Dakshesh%20N/Desktop/Personal%20Space/personal_space_app/lib/notes_page.dart)

- Search bar
- Tags display
- Link notes to goals/projects/tasks (use existing FK columns: `goal_id`, `project_id`, `task_id`, `roadmap_item_id`)

#### [MODIFY] [schedule_page.dart](file:///c:/Users/Dakshesh%20N/Desktop/Personal%20Space/personal_space_app/lib/schedule_page.dart)

- Day/week toggle calendar view
- Routines section (recurring plans)
- Upcoming deadlines from tasks

#### [MODIFY] [assistant_page.dart](file:///c:/Users/Dakshesh%20N/Desktop/Personal%20Space/personal_space_app/lib/assistant_page.dart)

- Quick action chips: "Plan today", "What should I do now?", "Organize tasks", "Goal review", "Weekly review"
- Page context awareness (pass current page to AI)

#### [MODIFY] [analytics_page.dart](file:///c:/Users/Dakshesh%20N/Desktop/Personal%20Space/personal_space_app/lib/analytics_page.dart)

- Time range selector: Daily / Weekly / Monthly
- Task completion chart
- Goal/habit consistency visualization
- Focus/study time summary
- Planned vs actual display
- Productivity trends
- Best productive days
- AI insights button

---

## Verification Plan

### Automated Tests

All existing tests must keep passing. Run from `personal_space_app/`:

```powershell
flutter analyze
flutter test
```

Existing tests:
- [test/widget_test.dart](file:///c:/Users/Dakshesh%20N/Desktop/Personal%20Space/personal_space_app/test/widget_test.dart) — app startup/connection screen
- [test/task_management_test.dart](file:///c:/Users/Dakshesh%20N/Desktop/Personal%20Space/personal_space_app/test/task_management_test.dart) — task edit and cancel via menu
- [test/data_refresh_test.dart](file:///c:/Users/Dakshesh%20N/Desktop/Personal%20Space/personal_space_app/test/data_refresh_test.dart) — dashboard reload, goal check-ins
- [test/analytics_goals_test.dart](file:///c:/Users/Dakshesh%20N/Desktop/Personal%20Space/personal_space_app/test/analytics_goals_test.dart) — analytics goal progress
- [test/ai_actions_test.dart](file:///c:/Users/Dakshesh%20N/Desktop/Personal%20Space/personal_space_app/test/ai_actions_test.dart) — AI action confirmation
- [test/service_startup_test.dart](file:///c:/Users/Dakshesh%20N/Desktop/Personal%20Space/personal_space_app/test/service_startup_test.dart) — service startup flow

### Manual Verification

After each phase, run the app (`flutter run -d windows`) and verify:

1. **Sidebar**: all 8 tabs visible, consistent spacing, correct icons, purple active state with refined highlight
2. **Responsive**: resize the window — layout adapts, no overflow errors
3. **Visual**: cards are not oversized, consistent whitespace, smooth transitions when switching tabs
4. **Per-page**: new features (subtasks, habits, search, etc.) create/display/delete correctly

> [!NOTE]
> Phases 2–5 are intentionally deferred. This plan asks for your approval to **start with Phase 1** only. Each subsequent phase will get its own detailed plan before execution.
