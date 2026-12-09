# Personal Space: end-user redesign plan

## What the user is asking for

Personal Space should help one person remember what matters, choose what to do
next, and return tomorrow without feeling that maintaining the app is another
task. It needs to connect study, exams, tasks, goals, focus time, and personal
health records while keeping the first screen calm when there is a lot going on.

The main product test is not how many records can fit on Home. It is whether a
busy user can answer these questions in a few seconds:

1. What is important today?
2. What is the next small action?
3. How much time do I have, and what can I focus on?
4. Can I record something personal in one quick step?

## Implementation status — first pass

Implemented in the Flutter app:

- Home sorts open tasks by due date and priority, limits the visible tasks,
  goals, schedule entries, exams, and routines, and keeps roadmap detail
  collapsed until requested.
- The focus card offers 15, 25, 50, and custom minute durations. It can focus on
  an open task, goal, exam, or a specific exam topic. Task focus time now saves
  the selected task relationship.
- Sidebar destinations are grouped into collapsible sections so the expanded
  navigation shows fewer choices at once.
- Exam topics now use the backend's `title` and `status` fields, so topic
  creation, completion, and preparation progress use the same data consistently.
- Health has quick logs for wheezing, allergy, cold symptoms, nasal blockage,
  medicine, and nasal spray. The custom form retains optional severity and
  notes; repeat medicine names are suggested from recent records.
- Health now has one-tap tiles for Wheezing, Allergy, Cold, Nasal blockage,
  Pink tablet, Blue tablet, Cold tablet, and Nasal spray. Each tile writes the
  current date and time without opening a form; a separate custom action remains
  available for details.
- Exam cards no longer use an unbounded flexible spacer inside their wrapping
  layout, and a topic fetch failure no longer prevents the other exams from
  appearing.
- Home Quick Add now sends health and medicine entries to the existing API
  routes with the required timestamps.
- Home task rows now offer direct completion and due-date rescheduling.
- A Home “Customize” dialog lets the user hide or restore sections; choices are
  kept while the app remains open. The sidebar sections can also be collapsed.

Still planned for refinement: persistent and reorderable Home sections,
stronger task-to-exam-topic
relationships in stored data, and a health history view focused on the user's
symptom patterns. The current focus-to-exam relationship is recorded in the
session subject text; a dedicated exam/topic identifier would require a data
model change.

## What the current app already has

- Home loads tasks, goals, events and plans, study sessions, habits, exams,
  health logs, and progress. It renders several large panels at once, including
  tasks, schedule, focus, goals, habits, exams, and roadmaps.
- The navigation has ten destinations: Home, Tasks, Goals, Roadmaps, Exams,
  Health, Notes, Timeline, AI Space, and Analytics.
- Tasks can be linked to goals and projects, and a task focus session can credit
  time to the task and goal.
- Exams have topics and a preparation percentage. Starting an exam focus session
  is possible, but it is saved under a generic exam subject rather than a topic
  or concrete next action.
- Health can save general health logs and medicine records, but recording a
  symptom or medicine is a separate dialog flow. The current screen does not
  put the user's recurring wheezing, allergy, cold, nasal blockage, and spray
  tracking into a short personal quick-log flow.

These foundations are useful. The redesign should connect the existing records
and simplify the daily path before adding more feature areas.

## Proposed experience

### 1. Home becomes a calm daily command page

Use one scrollable page with a strong hierarchy and a small number of visible
sections. Keep the first viewport useful without filling it with every active
goal or every open task.

- **Today strip:** date, next scheduled commitment, overdue count, due-today
  count, and focus time so far. Keep this compact and avoid decorative counters
  that do not change a user's next decision.
- **Choose your next action:** show up to three recommended actions, ordered by
  due date and importance. Each row should show its context (exam, goal, class,
  or personal) and have direct actions such as complete, reschedule, or focus.
- **One focus card:** select a task, exam topic, or goal action before starting
  the timer. Preserve that relationship in the saved focus session so time is
  credited to the thing the user chose. Make “start 15 / 25 / custom minutes”
  quick and let the user start without configuring a full plan.
- **Upcoming commitments:** show the next few classes, deadlines, and exams in
  time order. A “See week” action opens the full timeline.
- **Goals and exam prep:** show a compact progress summary for a few active
  priorities. Collapse the rest behind “View all”; never let four or more goal
  cards push today's actions out of sight.
- **Personal check-in:** a small, optional health check-in and quick-log action.
  Keep it dismissible and do not make a wellness streak or missed log feel like
  failure.
- **Progressive disclosure:** section headers expand or collapse, with a
  remembered preference. Home can remain a single page without rendering every
  detail at once.

Use a responsive two-column layout on wide desktop screens and a single-column
flow on narrow windows. Keep a consistent maximum content width, card height,
spacing, and heading style. Avoid making every item a separate large tile.

### 2. Link exam preparation to the actual work

Treat an exam as a container for subject, date, topics, and preparation status.
Each topic should be able to produce a small study action with an estimated
duration and optional due date. From an exam topic, the user should be able to:

- mark it as not started, in progress, or reviewed;
- create or open its related task;
- start focus directly on that topic;
- see focused minutes and the next planned review;
- see the next exam and its remaining topic count on Home.

If the data model cannot link a topic to a task/session yet, add the smallest
stable relationship needed. Do not duplicate an exam as a goal, roadmap, and
task just to make it visible in multiple places. Keep one source of truth and
display linked items in their relevant contexts.

### 3. Make focus time context-aware and forgiving

Offer a shared focus entry point from Home, Tasks, Goals, Exams, and Roadmaps.
Before a session starts, show the selected item and allow a fast change of
context. Support short sessions (for example 10 or 15 minutes) as first-class
options, plus 25 minutes and custom duration. On completion, save actual elapsed
time to the selected task/topic/goal where applicable. If the user stops early,
offer “save elapsed time” and “discard” without guilt-inducing copy.

### 4. Personalize Health around fast logging

Make the Health landing view a personal tracker, not a generic metrics form.
Provide one-tap presets that the user can edit, for example:

- Wheezing / breathing
- Allergy
- Cold symptoms
- Nasal blockage
- Nasal spray taken

A symptom entry should take only a few taps: select symptom, choose a simple
severity (none / mild / moderate / severe), optional note or trigger, and time
(default now). A medicine entry should record the user's medicine name, dose as
entered by the user, time, and optional note; support a “taken now” action and
reusable personal medicine presets. Do not infer a dose or tell the user when
to take medicine. Any reminders should be explicitly configured by the user.

Show recent entries in a readable timeline, with filters for symptoms and
medicine. Add a simple seven-day view so the user can notice patterns without
making medical conclusions. Keep edit/delete easy, and allow skipping logging.
Do not add streaks for symptoms or medicine.

### 5. Reduce navigation and entry friction

Group existing destinations under a smaller set of plain-language areas:

- **Home** — daily overview and quick actions
- **Plan** — tasks, goals, roadmaps, timeline
- **Study** — exams, topics, focus history
- **Wellbeing** — health logs, medicine, habits
- **Library** — notes and reference material
- **Insights** — analytics and AI assistance

On desktop, keep these groups visible in the rail/sidebar and let related pages
remain one click away. Provide a consistent global Quick Add menu that adapts to
the current area: task, exam/topic, focus session, health symptom, medicine,
note, or event. Preserve search and make keyboard shortcuts discoverable.

## Keep-it-usable principles

- **Capture before organizing:** allow a quick entry with only a title or preset;
  make due dates, tags, links, and notes optional follow-up details.
- **No blank-page penalty:** new users should see a useful “start here” prompt
  and suggested setup only where relevant.
- **Low maintenance:** sensible defaults, recent choices, reusable presets, and
  one-step completion/rescheduling.
- **No guilt loops:** no streak pressure for health, skipped sessions, or missed
  tasks. Show recovery actions such as “move to tomorrow” or “choose one thing.”
- **Accessible by default:** clear text labels, readable contrast, keyboard
  navigation, and controls that do not depend on color alone.
- **Trustworthy personal data:** make health and medicine entries explicit,
  editable, locally stored under the current local-first model, and easy to
  review or delete.

## Suggested delivery order

### Phase 1 — Daily usability

Redesign Home hierarchy; cap visible tasks/goals; add collapse/expand and
“view all” links; unify Quick Add; make focus selection clearer; tune spacing,
empty states, and narrow-window behavior. This gives an immediate benefit
without first changing every record type.

### Phase 2 — Study connections

Connect exam topics to actionable study items and focus sessions. Show exam
deadlines and topic progress in Home and allow the user to open the full exam
plan from there.

### Phase 3 — Personal health quick logs

Add editable symptom/medicine presets, one-step logging, a recent timeline, and
a simple weekly view. Preserve user's own medicine labels and entered dose; do
not create clinical recommendations.

### Phase 4 — Personalization and polish

Let the user choose which Home sections appear, reorder a few sections, choose
their default focus length, and configure optional reminders. Improve empty,
offline, and error states across pages. Review the full workflow with real
personal data after each phase.

## How to judge whether it worked

- On opening Home, a user can identify today's next action and next commitment
  without visiting another page.
- A task or exam topic can go from visible on Home to a saved, correctly linked
  focus session in a few interactions.
- A symptom or medicine can be logged in under 15 seconds after first-time
  setup, and a repeat entry needs only a couple of taps.
- A long list of goals and tasks does not push the daily summary and next action
  out of the initial view.
- A user who skips a day can resume naturally without clearing warnings or
  rebuilding a plan.

## Recommended first implementation slice

Start with a Home redesign and a small shared “next action” model, plus a
context-aware focus action. Keep existing pages and stored data working. Then
build the exam-topic linkage and health quick-log presets as separate slices.
This tests the core daily experience before undertaking a broad navigation or
data-model rewrite.
