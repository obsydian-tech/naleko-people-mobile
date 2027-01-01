/// What the Batsi chat says (NH-547). The first group is copied from the web's
/// approved words (chat.service.ts, chat-dialogs.ts) or the approved prototype.
/// The second group is new and logged in docs/PHONE-DECISIONS.md under rule
/// 7(a). The server's own sentences (a robot's "AI skipped", a refusal) are
/// shown as sent and are not repeated here.
const batsiWords = (
  // The web's words.
  working: 'Batsi is working on it',
  stopped: 'Stopped. Nothing was changed.',
  error: 'I could not answer that. Try again in a few minutes.',
  notOn: 'Ask Batsi is not switched on for your company.',
  notOnNext: 'Ask your administrator to switch it on.',
  offline: 'You are offline. You can ask again when you are back online.',
  loadFailed: 'We could not load your chats.',
  openFailed: 'We could not open this chat.',
  newChat: 'New chat',
  today: 'Looking at Today',
  placeholder: 'Ask Batsi',
  deleteOneTitle: 'Delete this chat?',
  deleteOneBody:
      'This removes the chat for good. The audit log keeps that a chat was '
      'deleted, not what it said.',
  deleteOneButton: 'Delete chat',
  deleteAllTitle: 'Delete all your chats?',
  deleteAllBody:
      'This removes all of your chats for good. The audit log keeps that you '
      'deleted them, not what they said.',
  deleteAllButton: 'Delete all my chats',
  deleteFailed: 'It did not go through. Nothing was changed.',
  cancel: 'Cancel',
  checks: 'Checks',
  matches: 'Matches',
  needsALook: 'Needs a look',
  doesntMatch: "Doesn't match",
  beingChecked: 'Being checked',
  missing: 'Missing',
  tryAgain: 'Try again',
  // The prototype's words.
  title: 'Batsi',
  chats: 'Chats',
  searchChats: 'Search chats',
  send: 'Send',
  stop: 'Stop',
  attach: 'Attach a document',
  copy: 'Copy',
  changesNothing: 'Batsi changes nothing until you approve.',
  noChats: 'No chats yet.',
  today2: 'Today',
  yesterday: 'Yesterday',
  previous7: 'Previous 7 days',
  // New, taken under rule 7(a).
  registerDraft: 'Nobody was added. Add a person on the web.',
  copied: 'Copied',
  readingRecords: 'Batsi is reading your records',
  checkingDocuments: 'Checking the documents',
  writingAnswer: 'Writing the answer',
  comingSoon: 'This is coming soon.',
  back: 'Back',
  closeChats: 'Close',
  noMatch: 'No chats match.',
  // The app's own small words.
  moreRows: 'More rows are on the web.',
);

/// "Hi Zodwa. Pick a question or ask me." (web: `greeting`).
String batsiGreeting(String first) => 'Hi $first. Pick a question or ask me.';

/// "Looking at Zodwa Nkosi" (web: `looking`).
String batsiLooking(String name) => 'Looking at $name';

/// "Ask anything about Zodwa" (web: `placeholderPerson`).
String batsiAskAbout(String first) => 'Ask anything about $first';

/// "You have reached the hourly limit for questions. Try again in N minutes."
String batsiLimit(int minutes) =>
    'You have reached the hourly limit for questions. Try again in $minutes '
    'minutes.';

/// The three question cards (web words; the second only for a real starter).
const batsiAskDocuments = "Who hasn’t sent their documents?";
String batsiAskReady(String name, String day) =>
    'Is $name ready to start on $day?';
const batsiAskAtRisk = 'Which candidates are at risk?';
