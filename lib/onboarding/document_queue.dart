import 'dart:async';

import 'package:flutter/foundation.dart';

import 'onboarding_api.dart';

/// Where one confirmed document is on its way to HR.
enum JobState {
  /// Waiting its turn, or about to be tried again.
  waiting,
  sending,

  /// Failed once: it is tried again by itself when the next one goes, or at
  /// the end.
  retryLater,
  sent,

  /// Not sent. The server refused it ([UploadJob.refused]) or no answer came.
  failed,
}

/// One confirmed document. It belongs to the sign-in that made it (NH-541,
/// section 9): [who] and [epoch] are checked before the link, after it and
/// before the file.
class UploadJob {
  UploadJob({
    required this.type,
    required this.bytes,
    required this.pdf,
    required this.before,
    required this.who,
    required this.epoch,
    required this.remember,
    required this.forget,
  });

  final String type;

  /// In memory only, until it is sent or dropped.
  Uint8List? bytes;
  final bool pdf;

  /// How many files the server listed for this type before this one.
  final int before;
  final String? who;
  final int epoch;

  /// Keeps "just sent" for the person who sent it, even after they left.
  final VoidCallback remember;

  /// Takes it back: it was not sent, so the person is asked for it again.
  final VoidCallback forget;

  JobState state = JobState.waiting;
  int attempts = 0;

  /// The file step got no answer: the list is read before any second try.
  bool fileLost = false;
  bool refused = false;

  /// The server's own words when it refused.
  String? words;

  bool get inFlight =>
      state == JobState.waiting ||
      state == JobState.sending ||
      state == JobState.retryLater;
}

/// The documents confirmed and not yet with HR, sent one at a time in order,
/// while the person photographs the next (NH-541, 4.3). One per sign-in.
class DocumentQueue extends ChangeNotifier {
  DocumentQueue({
    required this.api,
    required this.stillMine,
    required this.filesOf,
    required this.onPaused,
    required this.onSent,
    required this.onFailed,
  });

  final OnboardingApi api;

  /// The person who made the job is still signed in.
  final bool Function(String? who) stillMine;

  /// How many files the server lists now for a type; null when it does not
  /// list the type. Throws when the list cannot be read.
  final Future<int?> Function(String type) filesOf;
  final VoidCallback onPaused;
  final void Function(UploadJob job) onSent;
  final void Function(UploadJob job) onFailed;

  final jobs = <UploadJob>[];
  int _epoch = 0;
  int get epoch => _epoch;
  bool _running = false;
  bool _ending = false;
  bool _endFailed = false;
  bool _disposed = false;

  /// A run is open: what failed keeps its photo for "Try again". Otherwise a
  /// failed photo is let go at once.
  bool holdFailed = false;
  final _quiet = <Completer<void>>[];

  /// Something is still on its way.
  bool get busy => jobs.any((j) => j.inFlight);

  bool _valid(UploadJob job) => job.epoch == _epoch && stillMine(job.who);

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  /// A new document goes last. Earlier ones that failed once are tried again
  /// first, as this one goes.
  void add(UploadJob job) {
    _ending = false;
    _endFailed = false;
    _retryWaiting();
    jobs.add(job);
    _notify();
    unawaited(_pump());
  }

  /// The run is over, or the person left it: what failed once is tried again
  /// by itself. After one more "no connection" the rest is not worked through.
  void finish() {
    _ending = true;
    _endFailed = false;
    _retryWaiting();
    _notify();
    unawaited(_pump());
  }

  /// "Try again": only the ones given, none twice.
  void retry(Iterable<UploadJob> those) {
    _ending = true;
    _endFailed = false;
    for (final j in those) {
      if (j.state != JobState.failed || j.refused || j.bytes == null) continue;
      j.state = JobState.waiting;
      j.attempts = 0;
    }
    _notify();
    unawaited(_pump());
  }

  /// Something else (a single document) wants its turn: what failed once goes
  /// again, and this answers when nothing is on its way.
  Future<void> takeTurn() {
    _retryWaiting();
    unawaited(_pump());
    if (!busy) return Future.value();
    final c = Completer<void>();
    _quiet.add(c);
    return c.future;
  }

  void _retryWaiting() {
    for (final j in jobs) {
      if (j.state == JobState.retryLater) j.state = JobState.waiting;
    }
  }

  /// What did not go and will not be tried again is let go of.
  void forgetFailed() {
    for (final j in jobs.where((j) => j.state == JobState.failed)) {
      j.bytes = null;
    }
    jobs.removeWhere((j) => j.state == JobState.sent || j.bytes == null);
    _notify();
  }

  /// The run's own jobs are finished with: failed ones are dropped.
  void dropJobs(Iterable<UploadJob> those) {
    for (final j in those) {
      if (j.state == JobState.failed) j.bytes = null;
    }
    jobs.removeWhere((j) => j.state == JobState.sent || j.bytes == null);
    _notify();
  }

  /// Everything goes: a new person, a pause, the end of the session.
  void clear() {
    _epoch++;
    for (final j in jobs) {
      j.bytes = null;
      // A file already on its way may still arrive, and then it is
      // remembered; nothing else is.
      if (j.state != JobState.sent) j.forget();
    }
    jobs.clear();
    _release();
    _notify();
  }

  @override
  void dispose() {
    clear();
    _disposed = true;
    super.dispose();
  }

  void _release() {
    if (busy) return;
    for (final c in _quiet) {
      if (!c.isCompleted) c.complete();
    }
    _quiet.clear();
  }

  Future<void> _pump() async {
    if (_running) return;
    _running = true;
    try {
      while (!_disposed) {
        final next = jobs.where((j) => j.state == JobState.waiting).firstOrNull;
        if (next == null) break;
        await _attempt(next);
      }
    } finally {
      _running = false;
      _release();
      _notify();
    }
  }

  void _drop(UploadJob job) {
    job.bytes = null;
    jobs.remove(job);
  }

  Future<void> _attempt(UploadJob job) async {
    if (!_valid(job)) return _drop(job);
    job.state = JobState.sending;
    job.attempts++;
    _notify();
    try {
      if (job.fileLost) {
        // It may have arrived although no answer did: read before trying. A
        // list that cannot be read counts as "no connection", never as "it did
        // not arrive": sending blind would give HR the same document twice.
        final now = await filesOf(job.type);
        if (!_valid(job)) return _drop(job);
        if (now != null && now > job.before) return _sent(job);
      }
      final bytes = job.bytes;
      if (bytes == null) return _drop(job);
      await api.sendDocument(
        bytes,
        documentType: job.type,
        pdf: job.pdf,
        proceed: () => _valid(job),
      );
      _sent(job);
    } on Dropped {
      _drop(job);
    } on Paused {
      final mine = _valid(job);
      clear();
      if (mine) onPaused();
    } on Refused catch (e) {
      if (!_valid(job)) return _drop(job);
      job.refused = true;
      job.words = e.words;
      _failed(job);
    } on FileNotConfirmed {
      job.fileLost = true;
      _offline(job);
    } catch (_) {
      _offline(job);
    }
  }

  void _sent(UploadJob job) {
    // Kept for the person even when they have gone, so they are not asked
    // for it again.
    job.remember();
    job.bytes = null;
    job.state = JobState.sent;
    if (_valid(job)) {
      onSent(job);
    } else {
      jobs.remove(job);
    }
    _notify();
  }

  void _offline(UploadJob job) {
    if (!_valid(job)) return _drop(job);
    if (job.attempts >= 2) {
      _failed(job);
      if (_ending) _failRest();
      return;
    }
    if (_ending) {
      if (_endFailed) {
        // A second "no connection" at the end: show the result at once.
        _failed(job);
        _failRest();
      } else {
        _endFailed = true;
        job.state = JobState.waiting;
      }
      return;
    }
    job.state = JobState.retryLater;
    _notify();
  }

  void _failRest() {
    for (final j in jobs.where((j) => j.inFlight).toList()) {
      _failed(j);
    }
  }

  void _failed(UploadJob job) {
    job.state = JobState.failed;
    if (!holdFailed) job.bytes = null;
    job.forget();
    onFailed(job);
    _notify();
  }
}
