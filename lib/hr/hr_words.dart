/// What HR's document check says (NH-526). The server's own words (a refusal,
/// a surname comparison) are shown as sent. The first group is the approved
/// prototype's; the second is new for the phone and logged in
/// docs/PHONE-DECISIONS.md.
const hrWords = (
  // The approved prototype's.
  nothingNeedsYou: 'Nothing needs you',
  thingNeedsYou: 'thing needs you',
  thingsNeedYou: 'things need you',
  check: 'Check',
  onboarding: 'Onboarding',
  askForNew: 'Ask for a new one',
  acceptDocument: 'Accept document',
  acceptThis: 'Accept this document?',
  cannotUndo: 'This cannot be undone.',
  cancel: 'Cancel',
  accepted: 'Document accepted',
  askedForNew: 'New copy asked for',
  // The three reasons HR picks from. The employee reads the one picked.
  reasons: ['Too dark', 'Cut off', 'Wrong document'],
  // New for the phone.
  idToCheck: 'ID to check.',
  toCheck: 'to check.',
  idPhoto: 'The ID photo',
  pdfNotShown: 'This file is a PDF. Open it on the web to see it.',
  pdfBroken: 'This PDF could not be shown.',
  pdfPageOf: 'Page',
  stayClosed: 'The ID stays closed until your face or fingerprint is checked.',
  notThere: 'This document is not there any more.',
  notAllowed: "You can't open this.",
  noAddress: 'This build cannot open documents yet.',
  readsReason: 'reads the reason.',
  theEmployeeReads: 'The employee reads the reason.',
  pictureBroken: 'This picture could not be shown.',
  pickReason: 'Pick a reason first.',
);
