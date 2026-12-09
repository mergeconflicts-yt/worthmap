# Contour — Home usability test (five people)

Status: **not run.** This file is the test kit. Phase 4 acceptance stays open
until five people who did not build the app complete the sessions and the
results table is filled.

Sources: SPEC 1.5 (time to understand Home: 3 to 5 seconds), SPEC 3.4 (five
people, no help, record time and taps), SCREENS X10, X11, X13.

## What the test proves

- A person understands the Home position after a five-second look.
- A person finds the main actions without help.
- A failure is a task that needs help or exceeds its target. Fix and test
  again before acceptance.

## Participants

- Five people who did not build the app.
- Mixed experience with finance apps is allowed. Record the level, not a name.
- One session per person. No person repeats a session after seeing the
  answers.

## Materials

- One iPhone with the debug demo build (`flutter run`; the debug entry uses
  `DemoBootstrap`). All data is synthetic.
- One stopwatch.
- This file and the result table.
- A plain cover for the screen, or the phone's lock button.

No screen recording. No personal accounts. No real statements.

## Privacy

- Do not write a participant's name, email or real amounts in this repository.
- Use the IDs P1 to P5. Keep any signed consent outside this repository.
- The demo data is synthetic. It is never a real person's position.
- Aggregate results only. Delete session notes that identify a person.

## Session script (about 10 minutes)

1. Read this to the person:
   "This is a test of a finance app prototype. The data is not real. I will
   show you one screen for five seconds and ask what you remember. Then I
   will ask you to find a few things. There is no wrong answer about you. Do
   not ask me for help; if you are stuck, say so and we stop the task."
2. Open the app. Tap Start. Show Home.
3. Say: "Look at this screen. You have five seconds." Start the stopwatch.
   Cover the screen after five seconds.
4. Ask the five questions below. Do not show the screen. Record which facts
   are correct.
5. Show Home again. Give each task. Start the stopwatch. Record time, taps
   and whether the person needed help. Stop at 60 seconds.
6. Debrief: "What was clear? What was not?" Record only product feedback.

## Five-second comprehension

Ask these five questions after the five-second look:

1. What is your overall position?
2. What came in this month, and what went out?
3. How much cash can you use?
4. What needs your attention first?
5. Which month is being closed?

A fact is correct when the person gives the number or fact that the screen
shows, or a correct plain-language version of it. A guess or a wrong number
is not correct.

Proposed pass rule: at least 4 of 5 facts correct, with no help, in the
five-second look. This is the acceptance measure for "understands Home in 3
to 5 seconds". Record the actual time.

## Tasks

Each task starts on Home. Target: complete within 60 seconds, no help.

1. "Show me how much you can use until the next income."
2. "Open the close for the current month."
3. "Find the next payment that is due."
4. "Open the detail of the investment total."
5. "Find what changed in net worth this month."

Targets follow SPEC 3.1 and 3.4 (record time and taps). A task fails if the
person needs help or exceeds 60 seconds. Fix and retest.

## Results

Fill one row per person. Keep names out of this file.

| Person | Finance-app level | Facts correct (of 5) | Look time | Task 1 | Task 2 | Task 3 | Task 4 | Task 5 | Help needed | Pass |
|---|---|---|---|---|---|---|---|---|---|---|
| P1 |  |  |  |  |  |  |  |  |  |  |
| P2 |  |  |  |  |  |  |  |  |  |  |
| P3 |  |  |  |  |  |  |  |  |  |  |
| P4 |  |  |  |  |  |  |  |  |  |  |
| P5 |  |  |  |  |  |  |  |  |  |  |

Task cells: time in seconds, taps, and `pass` or `fail`. Example: `12 s,
4 taps, pass`.

## Result summary

- Pass count: ___ of 5.
- Median time to state four facts: ___ seconds.
- Tasks passed without help: ___ of 25.
- Failures to fix:
  1.
  2.
- Retest date: ___

## Acceptance

- [ ] Five sessions are complete.
- [ ] Each person states at least 4 of 5 facts after a five-second look.
- [ ] Each task passes without help within 60 seconds.
- [ ] Failures are fixed and retested.
- [ ] This file and `docs/PHASE4_ACCEPTANCE.md` hold the summary.
