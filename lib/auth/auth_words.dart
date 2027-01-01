/// What sign-in says to a person. One place, so screens and tests match.
///
/// The first group is the web's own sign-in words, copied exactly. The last
/// three are new for the phone (logged in docs/PHONE-DECISIONS.md).
enum SignInProblem {
  noAccess,
  wrong,
  tooMany,
  offline,
  setPassword,
  secondStep,
  unknown,
  sessionEnded,
  facesChanged,
  badEmail,
  noPassword,
}

const signInWords = <SignInProblem, String>{
  SignInProblem.noAccess:
      "This account can't use Naleko People yet. Ask your HR team.",
  SignInProblem.wrong: 'Email or password is incorrect.',
  SignInProblem.tooMany: 'Too many attempts. Try again in a few minutes.',
  SignInProblem.offline:
      "We can't reach Naleko People. Check your connection and try again.",
  SignInProblem.setPassword:
      'Use the link in your invite email to set your password.',
  SignInProblem.secondStep: 'This account needs a second sign-in step that Naleko People does not offer here yet. Ask your Admin.',
  SignInProblem.unknown: 'Sign-in did not work. Try again in a few minutes.',
  SignInProblem.badEmail: 'Enter a valid email.',
  SignInProblem.noPassword: 'Enter your password.',
  // New for the phone.
  SignInProblem.sessionEnded: 'You were signed out. Sign in again.',
  // NH-559 (D-559.7, logged in onboarding DECISIONS).
  SignInProblem.facesChanged: "Your phone's Face ID or fingerprints changed, so please sign in with your password.",
};

/// Words for the screens around sign-in.
const appWords = (
  signIn: 'Sign in',
  email: 'Email',
  password: 'Password',
  signOut: 'Sign out',
  // From the approved prototype.
  welcome: 'Welcome',
  forgotPassword: 'Forgot password?',
  resetPassword: 'Reset password',
  account: 'Account',
  lookAuto: 'Auto',
  lookLight: 'Light',
  lookDark: 'Dark',
  hi: 'Hi',
  home: 'Home',
  me: 'Me',
  help: 'Help',
  search: 'Search',
  batsi: 'Batsi',
  hr: 'HR',
  documents: 'Documents',
  bank: 'Bank',
  askHr: 'Ask HR',
  myInfo: 'My info',
  allSet: "You're all set for today",
  helpTitle: 'How can we help?',
  askHrQuestion: 'Ask HR a question',
  faceId: 'Face ID',
  fingerprint: 'Fingerprint',
  usePassword: 'Use password',
  checking: "Checking it's you",
  missingConfig: 'This build has no test system address yet.',
);

/// What can go wrong when a password is reset (NH-538). The service's own
/// message is never kept: only one of these names leaves the gateway.
enum ResetProblem { tooMany, offline, wrongCode, expired, badPassword, other }

/// The web's reset words, copied exactly (`auth.messages.ts`, ONB-24).
const resetWords = (
  heading: 'Reset password',
  lead: "We'll email you a 6-digit code.",
  sendCode: 'Send code',
  codeHeading: 'Enter the code',
  code: 'Code',
  newPassword: 'New password',
  passwordHelp: 'At least 12 characters, with an upper case letter, a lower case letter, a number and a symbol.',
  changePassword: 'Change password',
  sendNewCode: 'Send a new code',
  differentEmail: 'Use a different email',
  footer: "Haven't set a password yet? Use the link in your welcome email.",
  codeEmpty: 'Enter the code from the email.',
  codeSix: 'The code is 6 digits.',
  passwordEmpty: 'Enter a new password.',
  passwordGeneral: 'Check the password against the rules under the field.',
  newCodeSent: 'A new code is on its way.',
  changed: 'Your password is changed. Sign in with your new password.',
  // Names for the eye button, read out. New for the phone.
  showPassword: 'Show password',
  hidePassword: 'Hide password',
);

String resetLead(String email) =>
    'If ${email.trim()} has a Naleko People account, a 6-digit code is on its way. It works for 1 hour.';

const resetProblemWords = <ResetProblem, String>{
  ResetProblem.tooMany: 'Too many attempts. Try again in a few minutes.',
  ResetProblem.offline:
      "We can't reach Naleko People. Check your connection and try again.",
  ResetProblem.wrongCode:
      'That code is not right. Check the email and try again.',
  ResetProblem.expired: 'That code has expired. Send a new code.',
  ResetProblem.badPassword: resetPasswordGeneral,
  ResetProblem.other: "That didn't work. Try again in a few minutes.",
};

const resetPasswordGeneral =
    'Check the password against the rules under the field.';

/// The web's password rules, in the web's order, as one line. Empty when the
/// password passes.
String passwordRuleLines(String p) {
  final lines = <String>[
    if (p.length < 12) 'Use at least 12 characters.',
    if (p.length > 256) 'Use 256 characters or fewer.',
    if (!RegExp('[A-Z]').hasMatch(p)) 'Add an upper case letter.',
    if (!RegExp('[a-z]').hasMatch(p)) 'Add a lower case letter.',
    if (!RegExp('[0-9]').hasMatch(p)) 'Add a number.',
    if (!RegExp('[^A-Za-z0-9]').hasMatch(p)) 'Add a symbol, such as ! or #.',
  ];
  return lines.join(' ');
}
