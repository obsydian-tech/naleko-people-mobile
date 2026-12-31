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
