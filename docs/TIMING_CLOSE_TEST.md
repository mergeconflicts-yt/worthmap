# Contour — monthly close timing test

Status: **not run.** This file is the test kit. Phase 4 acceptance stays open
until one person completes a timed close with test data.

Sources: SPEC 3.1 (monthly close under 10 minutes), SPEC 17.1, SCREENS X70 and
X71, DECISIONS `CLOSED-G10` and `CLOSE-PROGRESS`.

## What the test proves

- A person completes the five-step close with test data in under 10 minutes.
- A skipped step is valid. The close is saved only after "Save and finish"
  (`CLOSED-G10`).

## Test data

- The debug demo build (`flutter run`). All data is synthetic.
- Use a fresh demo. Do not use `DEMO_PERSIST`; a saved close would hide the
  close row. If the demo is persistent, remove its demo vault first.
- The close month is the previous month. The demo shows one close row on
  Home.

No personal accounts. No real statements. No screen recording.

## Participants

- One primary participant who did not build the app.
- A facilitator dry run is allowed. Do not count it.
- If the run fails, fix the cause and run a new session. Do not reuse a
  person who has seen the answers.

## Privacy

- Use the ID P1. Do not write a name, email or real amounts in this
  repository.
- The data is synthetic. Keep any signed consent outside this repository.

## Session script

1. Read this to the person:
   "This is a test of a finance app prototype. The data is not real. I will
   ask you to close the month. Do it as you normally would. Do not ask me for
   help; if you are stuck, say so and we stop the task. I will time the
   task."
2. Open the app. Tap Start. Show Home.
3. Read the task once:
   "Close the current month. Complete or skip each step, then save the
   month. Start now."
4. Start the stopwatch when the person taps the close row.
5. Record the time when the person leaves each step:
   - import statements (or Skip)
   - clear the Inbox (or Skip)
   - update values (or Skip)
   - check open items (or Skip)
   - save the month
6. Stop the stopwatch when the "Saved on this phone" caption appears after
   "Save and finish".
7. Ask: "What was clear? What was not?" Record only product feedback.

The facilitator may read the task again only if the person asks. That is
help and the run fails.

## Pass rule

- Elapsed time from the close row to the saved caption is **under 10:00**
  (600 seconds).
- No help.
- A step may be completed or skipped. Record which.
- A failed save does not count. Cancel or retry is a fail for that run.

## Results

| Session | Person | Close month | Elapsed | Statements | Inbox | Values | Open items | Save | Help | Pass |
|---|---|---|---|---|---|---|---|---|---|---|
| 1 | P1 |  |  |  |  |  |  |  |  |  |

Step cells: `done`, `skip` or the time. Example: `statements 1:20, inbox
skip`.

## Result summary

- Elapsed: ___ min ___ s.
- Pass limit: 10:00.
- Pass: yes / no.
- Cause of a fail:
- Fix and retest date:

## Acceptance

- [ ] One timed session is complete.
- [ ] The time is under 10:00.
- [ ] No help was given.
- [ ] The result is recorded here and in `docs/PHASE4_ACCEPTANCE.md`.
