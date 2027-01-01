# Batsi chat on the phone (NH-547, step A)

HR taps **Batsi** and gets a full screen to ask questions in: a moving line while
Batsi works, the answer typing in, Stop, Copy, Try again, and the same old chats
the person has on the web. Spec: NH-547 (red). This is step A only; step B (real
steps and never paying twice) is in hr-portal, and steps C and D wait for Iggie.

**Nothing here changes what Batsi may do**: not its instructions, tools, model,
number hiding, the company switch or the hourly limit. The phone only asks the
two doors that already exist and reads the chats that already exist.

## Who sees it

- HR staff only (`hr_staff`). Managers, admins and employees never do.
- The build needs `AGENT_API_BASE_URL` (https only; the same value NH-546 uses).
  Without it the Batsi tab says "This is coming soon." and nothing is called.
- With it, the tab is there only while the company's modules (`GET
  /v1/company/modules`, on the company's own address) include `ask_batsi`. A failed
  or empty read counts as off until Batsi has been seen on in this sign-in; after
  that the tab stays until the server itself says 403.

## Files

| File | What it does |
|---|---|
| `lib/batsi/batsi_api.dart` | The only place that talks to the servers. One outcome type for every row of spec 4.6. |
| `lib/batsi/batsi_models.dart` | What an answer is drawn from. Only words, blocks and check rows are kept; raw look-up data and a register draft's details are never held. |
| `lib/batsi/batsi_controller.dart` | The chat: asking, Stop, Try again, lost answers, the list, delete. One per sign-in, memory only. |
| `lib/batsi/batsi_holder.dart` | Whether the tab is there, and the one controller. Emptied at sign-out or a changed person, company or rights. |
| `lib/batsi/batsi_screen.dart`, `answer_blocks_view.dart`, `chat_groups.dart` | The screen, the drawer, the blocks, Today / Yesterday / months. |
| `lib/batsi/redact.dart` | The server's number rule, copied, so a saved question can be matched with the one asked. |
| `packages/phone_parts` | `AnswerText(typing: true)` and `ShellTab.onSelect`. |

## Which door

An open chat follows its own mark. The recruitment question card goes to
`POST /agent/v1/talentflow/chat` with `{ view: 'recruitment' }`. Everything else
goes to `POST /agent/v1/ai-chat` with `{ view: 'today' }`, or `{ view: 'person',
employeeId }` when Batsi was opened from a person's record.

## A lost answer

The program may work for 60 seconds, but the line to the phone is cut at 30 and
the app waits 35. The answer can then be finished, paid for and kept. So the app
looks before it asks again: after 5, 15 and 30 seconds, and once more no earlier
than 65 seconds after the question was sent. Only the last look may say "not
found". An open chat is found when it holds the person's next message equal to
the question (numbers hidden as the server does) and an answer after it. A new
chat is found when exactly one chat that was not in the newest page before has the
question as its title. The phone's clock and the server's times are never
compared. **The app never sends the same question again by itself.**

## Nothing kept

Chats, titles, questions and answers live in memory for this sign-in. Nothing is
written to the phone's storage or to logs (a test scans the code for it). The
screen is covered in the app switcher, and no read starts while the app is locked.

## Not done here, and why

- **The drawer's foot shows the person's name only.** The company's name has no
  read yet.
- **"Is {name} ready to start on {day}?"** has no source yet, so the card does not
  show (the controller takes a `starter` when NH-545 step B gives one).
- **Opened from a person's record** (`BatsiController.looking`) is ready, but no
  record screen calls it yet.
- **Side-by-side pictures** (AC-3), the dev run with a robot login (AC-14) and the
  real question on Iggie's iPhone (AC-15) are owed and need people.
