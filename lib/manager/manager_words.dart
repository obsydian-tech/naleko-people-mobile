/// What the manager's and the admin's Home says (NH-554). Every line is the
/// web's, HR's Home's, or NH-545's, except the two marked new, which take the
/// recommended option and are logged in docs/PHONE-DECISIONS.md.
const managerWords = (
  // The web's and HR's Home's.
  feedbackOwed: 'Your interview feedback is owed.',
  giveFeedback: 'Give feedback',
  waitingForApproval: 'Waiting for your approval.',
  review: 'Review',
  newBankAccount: 'New bank account to approve.',
  askedToChange: 'Asked to change the',
  check: 'Check',
  interviews: 'Interviews',
  offerApproval: 'Offer approval',
  employeeRecord: 'Employee record',
  offerFor: 'Offer for',
  // New.
  waitingForDecision: 'Waiting for your decision.',
  decide: 'Decide',
  settingsOnWeb: 'Company settings are on the web.',
  couldNotLoad: 'Some things could not be loaded.',
);

/// The web's name for what a person asked to change.
const requestDetails = <String, String>{
  'bank_account': 'bank account',
  'legal_name': 'legal name',
  'id_number': 'ID number',
  'tax_number': 'tax number',
  'date_of_birth': 'date of birth',
};
