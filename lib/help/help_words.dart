/// Every word on the Help screens (NH-543). The prototype's words, the web's
/// approved words, and the few new ones logged in docs/PHONE-DECISIONS.md.
library;

const helpWords = (
  heading: 'How can we help?',
  search: 'Search',
  somethingPrivate: 'Something private',
  talkSafely: 'Talk to someone safely',
  askQuestion: 'Ask HR a question',
  askHr: 'Ask HR',
  typeQuestion: 'Type your question',
  answerReady: 'Answer ready, no need to wait',
  answer: 'Answer',
  thatHelps: 'That helps',
  isPrivate: 'Is this private, or about someone in HR?',
  noSendIt: 'No, send it to HR',
  yes: 'Yes',
  showWho: 'We show you who to speak to instead',
  sendToHr: 'Send to HR',
  hr: 'HR',
  message: 'Message',
  peopleToSpeakTo: 'People you can speak to',
  ccma: 'The CCMA gives free advice on problems at work.',
  ok: 'OK',
  noAnswers: 'No answers',
  nobodyYet: 'Nobody yet',
  notInHr: 'not in HR',
  goToCcma: 'Go to the CCMA website',
  openFile: 'Open the file',
  openLink: 'Open the link',
  fileFailed: 'The document could not be opened. Try again.',
  required: 'This is required',
  tooLong: 'This is too long',
  noConnection:
      "We can't connect right now. Check your connection and try again.",
  notSent: 'This could not be sent. Your changes are still here. Try again.',
  wrong: 'Something went wrong',
  tryAgain: 'Try again',
  changed: 'This page has changed. Check it and send it again.',
  paused: 'Changes are switched off for now.',
  noRecord: "We can't find your record. Ask your HR team.",
  everyoneReads: 'Everyone on the HR team can read this question.',
  comingSoon: 'This is coming soon.',
  close: 'Close',
  back: 'Back',
);

/// The status beside a question in the list.
const statusWords = (
  withHr: 'With HR',
  replied: 'HR replied',
  waiting: 'Waiting for you',
  closed: 'Closed',
  sorted: 'Sorted',
);

String namedReads(String name) => '$name will read this question.';

const ccmaAddress = 'https://www.ccma.org.za';
