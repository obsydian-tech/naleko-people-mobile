/// What the Me tab says (NH-542). The first group is the web's words (My
/// details), copied. The second is the approved prototype's. The last two
/// lines are new for the phone and logged in docs/PHONE-DECISIONS.md. The
/// server's own words (a refusal, "We can't find your record.") are shown as
/// sent and are not repeated here.
const meWords = (
  // The web's.
  loadFailed: 'Your details could not be loaded.',
  tryAgain: 'Try again',
  missing: 'Not on the record yet',
  noContacts: 'No emergency contacts yet',
  recorded: 'Showing this is recorded',
  saved: 'Saved',
  notSaved: 'This could not be saved. Your changes are still here. Try again.',
  changedElsewhere: 'Someone else changed this. Here is the latest.',
  paused: 'Changes are switched off for now.',
  offline: "We can't connect right now. Check your connection and try again.",
  // The prototype's.
  bank: 'Bank',
  idAndTax: 'ID and tax',
  documents: 'Documents',
  phoneAndAddress: 'Phone and address',
  emergencyContact: 'Emergency contact',
  account: 'Account',
  idNumber: 'ID number',
  taxNumber: 'Tax number',
  phone: 'Phone',
  address: 'Address',
  withHr: 'With HR',
  payGoesHere: 'Your pay goes to this account until HR approves the new one.',
  changeAccount: 'Change account',
  askForChange: 'Ask for a change',
  save: 'Save',
  done: 'Done',
  idSentBack: 'ID needs a new photo',
  // New for the phone.
  stayHidden:
      'The number stays hidden until your face or fingerprint is checked.',
  prompt: 'Show your number',
);
