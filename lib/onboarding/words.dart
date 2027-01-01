/// What the new-ID-photo screens say. The server's own words (the privacy
/// notice, a send-back reason, a refusal) are shown as sent and are not
/// repeated here.
///
/// The first group is copied from the web. The second is from the approved
/// prototype and card NH-524, and is logged in docs/PHONE-DECISIONS.md.
const onboardingWords = (
  // The web's words.
  readFullNotice: 'Read the full privacy notice',
  noticeHeading: 'Privacy notice',
  version: 'Version',
  agree: 'I have read and agree to the declaration above',
  accept: 'Accept and continue',
  noticeChanged: 'The privacy notice has changed. Read it and agree again.',
  offline: "We can't connect right now. Check your connection and try again.",
  tryAgain: 'Try again',
  paused: 'Changes are switched off for now.',
  idName: 'National ID',
  withHr: 'With HR',
  accepted: 'Accepted',
  badFile: "This file can't be used. Use a PDF, JPG or PNG up to 10 MB.",
  // The prototype's and the card's.
  newId: 'New ID photo needed',
  takePhoto: 'Take photo',
  beforeUpload: 'Before you upload',
  idCard: 'ID card',
  canYouRead: 'Can you read it?',
  send: 'Yes, send it',
  retake: 'Retake',
  checking: 'Checking your photo',
  lightEnough: 'Light enough',
  tooDark: 'Too dark',
  sharp: 'Sharp',
  moveToLight: 'Move to better light and try again.',
  sentToHr: 'With HR.',
  done: 'Done',
  hrChecking: 'HR is checking your ID.',
  back: 'Back',
  yourPhoto: 'The photo you took',
  // The prototype's Home and Documents panel (NH-525).
  beforeFirstDay: 'Before your first day',
  bankChange: 'Bank change',
  documentsTitle: 'Documents',
  idShort: 'ID',
  bankLetter: 'Bank letter',
  matric: 'Matric certificate',
  otherQualifications: 'Other qualifications',
  add: 'Add',
  sentBack: 'Sent back',
  from: 'From',
  // The web's approved words for the card that asks for the next document
  // (NH-541), and the prototype's line for documents HR is checking.
  uploadDocuments: 'Upload your documents',
  uploadBank: 'Upload bank letter',
  uploadNewLetter: 'Upload a new letter',
  uploadMatric: 'Upload matric',
  uploadNewCertificate: 'Upload a new certificate',
  uploadQualification: 'Upload qualification',
  hrCheckingDocuments: 'HR is checking your documents.',
  // The run of several documents (NH-541): the prototype's words.
  skip: 'Skip',
  next: 'Yes, next',
  sendingRun: 'Sending',
  sentRun: 'Sent',
  hrWillCheck: 'HR will check your documents.',
  close: 'Close',
);

/// The title over the camera and the check for one document.
String documentTitle(String type) => switch (type) {
  'BANK_CONFIRMATION' => onboardingWords.bankLetter,
  'MATRIC_CERTIFICATE' => onboardingWords.matric,
  'TERTIARY_QUALIFICATION' => onboardingWords.otherQualifications,
  _ => onboardingWords.idCard,
};

/// The line of bars on the camera and the check, read out: "1 of 3".
String stepWords(int step, int of) => '$step of $of';

/// "1 of 2 required".
String requiredWords(int done, int of) => '$done of $of required';

/// When the documents are due, in the web's words, counted in South African
/// calendar days. Null without a real date.
String? dueWords(String? due, DateTime now) {
  final date = DateTime.tryParse('${due ?? ''}T00:00:00Z');
  if (date == null) return null;
  final there = now.toUtc().add(const Duration(hours: 2));
  final days = date
      .difference(DateTime.utc(there.year, there.month, there.day))
      .inDays;
  String plural(int n) => '$n ${n == 1 ? 'day' : 'days'}';
  if (days < 0) return 'Overdue by ${plural(-days)}';
  if (days == 0) return 'Due today';
  return 'Due in ${plural(days)}';
}
