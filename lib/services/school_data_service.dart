import 'package:flutter/foundation.dart';
import 'package:schuly_api/schuly_api.dart';

import 'active_account_service.dart';
import 'api_time.dart';
import 'backbone/school_backbone.dart';
import 'backbone/school_bundle.dart';
import 'school_data_snapshot.dart';
import 'student_id_card_service.dart';
import 'private_account_store.dart';
import 'reauth_request.dart';
import 'toast_service.dart';
import '../utils/device_strings.dart';

class SchoolDataService extends ChangeNotifier {
  SchoolDataService._();
  static final SchoolDataService instance = SchoolDataService._();

  SchoolUserDto? _me;
  List<ExamDto> _exams = const [];
  List<AgendaEntryDto> _agenda = const [];
  List<AbsenceDto> _absences = const [];
  List<ClassDto> _classes = const [];
  List<SemesterReportDto> _reports = const [];
  List<TeacherDto> _teachers = const [];
  List<StudentDocumentDto> _documents = const [];
  Set<BundleSection> _notOffered = const {};
  bool _loading = false;
  Object? _error;
  int _generation = 0;
  bool _hasLoaded = false;
  String? _snapshotKey;
  ReauthRequest? _reauth;
  DateTime? _lastSuccess;
  DateTime? _lastAttempt;

  /// How long after the last successful refresh a return to the foreground refreshes again.
  Duration resumeThreshold = const Duration(minutes: 5);

  /// The shortest time between two refreshes that a return to the foreground starts, so a failing refresh is not retried on every resume.
  Duration resumeRetryGap = const Duration(seconds: 30);

  /// Where the clock comes from; tests replace it.
  @visibleForTesting
  DateTime Function() clock = DateTime.now;

  SchoolUserDto? get me => _me;

  /// The student's full name from the school's user info, or null when it holds none.
  String? get meName {
    final name = '${_me?.firstName ?? ''} ${_me?.lastName ?? ''}'.trim();
    return name.isEmpty ? null : name;
  }

  /// When the last refresh succeeded, or null if none has yet.
  DateTime? get lastRefreshed => _lastSuccess;
  List<ExamDto> get exams => _exams;
  List<AgendaEntryDto> get agenda => _agenda;
  List<AbsenceDto> get absences => _absences;
  List<ClassDto> get classes => _classes;
  List<SemesterReportDto> get reports => _reports;
  List<TeacherDto> get teachers => _teachers;
  List<StudentDocumentDto> get documents => _documents;
  /// Whether the school system leaves [section] out by design, so an empty list means "not offered" rather than "nothing yet".
  bool notOffered(BundleSection section) => _notOffered.contains(section);

  bool get loading => _loading;
  Object? get error => _error;
  bool get hasLoaded => _hasLoaded;

  /// The account whose school login has to be entered again, or null. The data shown stays the last known state meanwhile.
  ReauthRequest? get reauth => _reauth;

  /// Test-only: sets the data directly and notifies, as a finished refresh does.
  @visibleForTesting
  void setForTest({SchoolUserDto? me, List<ExamDto> exams = const [], List<AgendaEntryDto> agenda = const [], List<AbsenceDto> absences = const [], List<ClassDto> classes = const [], Set<BundleSection> notOffered = const {}}) {
    _me = me;
    _exams = exams;
    _agenda = agenda;
    _absences = absences;
    _classes = classes;
    _notOffered = notOffered;
    _hasLoaded = true;
    notifyListeners();
  }

  Map<String, String> get classNameById {
    final out = <String, String>{};
    for (final c in _classes) {
      if (c.id != null && c.name.isNotEmpty) out[c.id!] = c.name;
    }
    return out;
  }

  Map<String, GradeDto> get myGradesByExam {
    final out = <String, GradeDto>{};
    final grades = _me?.grades;
    if (grades != null) {
      for (final g in grades) {
        if (g.examId != null) out[g.examId!] = g;
      }
    }
    return out;
  }

  String? get _currentKey {
    final id = ActiveAccountService.instance.active?.id;
    if (id == null) return null;
    return Backbone.current.can(BackboneCapability.crossDeviceSync) ? 'account.$id' : 'private.$id';
  }

  /// Loads the last successful snapshot from disk so the first frame shows real
  /// data instead of an empty home. Called once at startup, before a live
  /// [refresh] has had a chance to commit.
  Future<void> loadCached() async {
    if (_hasLoaded) return;
    String? key;
    if (!Backbone.current.can(BackboneCapability.crossDeviceSync)) {
      final id = await PrivateAccountStore.instance.activeId();
      if (id == null) return;
      key = 'private.$id';
    } else {
      final id = await ActiveAccountService.persistedActiveId();
      if (id == null) return;
      key = 'account.$id';
    }

    final gen = _generation;
    final snapshot = await SchoolDataSnapshotStore.instance.load(key);
    if (snapshot == null || gen != _generation || _hasLoaded) return;

    _me = snapshot.me;
    _exams = snapshot.exams;
    _agenda = ApiTime.agenda(snapshot.agenda);
    _absences = ApiTime.absences(snapshot.absences);
    _classes = ApiTime.classes(snapshot.classes);
    _reports = snapshot.reports;
    _teachers = snapshot.teachers;
    _documents = ApiTime.documents(snapshot.documents);
    _snapshotKey = key;
    _hasLoaded = true;
    notifyListeners();
  }

  /// Refreshes after the app returned to the foreground, but only when the data is older than [resumeThreshold] and no refresh is
  /// running or was just tried. Returns whether a refresh ran.
  Future<bool> refreshOnResume() async {
    if (_loading || _currentKey == null) return false;
    final now = clock();
    final last = _lastSuccess;
    if (last != null && now.difference(last) < resumeThreshold) return false;
    final attempt = _lastAttempt;
    if (attempt != null && now.difference(attempt) < resumeRetryGap) return false;
    await refresh();
    return true;
  }

  /// The one refresh path for both modes: asks the current [SchoolBackbone], keeps what it could not fetch, and only
  /// saves the snapshot when every section arrived.
  Future<void> refresh() async {
    final gen = ++_generation;
    final key = _currentKey;
    if (_snapshotKey != null && _snapshotKey != key) _resetData();
    _snapshotKey = key;

    _loading = true;
    _error = null;
    _lastAttempt = clock();
    notifyListeners();
    try {
      final fetched = await Backbone.current.fetch();
      if (gen != _generation) return;
      if (fetched == null) {
        _resetData();
        _hasLoaded = true;
        return;
      }
      final merged = fetched.mergedOnto(bundle);
      _apply(merged);
      _lastSuccess = clock();
      _reauth = await _reauthFor(null);
      // A partial answer is shown, but the last complete snapshot stays on disk for the next launch.
      if (merged.complete) {
        if (key != null) await SchoolDataSnapshotStore.instance.save(key, SchoolDataSnapshot(me: _me, exams: _exams, agenda: _agenda, absences: _absences, classes: _classes, reports: _reports, teachers: _teachers, documents: _documents));
      } else {
        final t = deviceStrings();
        ToastService.error(t.toastPartialRefreshTitle, t.toastPartialRefreshBody);
      }
      _hasLoaded = true;
    } catch (e) {
      if (gen != _generation) return;
      _error = e;
      _reauth = await _reauthFor(e);
      if (gen != _generation) return;
      if (_me != null && _reauth == null) ToastService.error(deviceStrings().toastRefreshFailed, e);
    } finally {
      if (gen == _generation) {
        _loading = false;
        notifyListeners();
      }
    }
  }

  Future<ReauthRequest?> _reauthFor(Object? error) async {
    try {
      return await Backbone.current.reauthRequest(error);
    } catch (_) {
      return _reauth;
    }
  }

  /// What is held now, as a complete bundle: the base a partial fetch is merged onto.
  SchoolBundle get bundle => SchoolBundle(me: _me, exams: _exams, agenda: _agenda, absences: _absences, classes: _classes, reports: _reports, teachers: _teachers, documents: _documents);

  void _apply(SchoolBundle b) {
    _me = b.me;
    _exams = b.exams ?? _exams;
    _agenda = b.agenda ?? _agenda;
    _absences = b.absences ?? _absences;
    _classes = b.classes ?? _classes;
    _reports = b.reports ?? _reports;
    _teachers = b.teachers ?? _teachers;
    _documents = b.documents ?? _documents;
    _notOffered = b.notOffered;
  }

  void _resetData() {
    _me = null;
    _exams = const [];
    _agenda = const [];
    _absences = const [];
    _classes = const [];
    _reports = const [];
    _teachers = const [];
    _documents = const [];
    _notOffered = const {};
    _error = null;
    _hasLoaded = false;
    _reauth = null;
    _lastSuccess = null;
  }

  void clear() {
    _generation++;
    _resetData();
    _snapshotKey = null;
    notifyListeners();
  }

  /// Ends the first-load state without touching the data: the school list could
  /// not be fetched, so the cached snapshot is the best there is to show.
  void settle() {
    if (_hasLoaded) return;
    _hasLoaded = true;
    notifyListeners();
  }

  Future<void> clearCache() async {
    await SchoolDataSnapshotStore.instance.clear();
    // Runs on sign-out and on unlinking an account; the offline Lernendenausweis goes with the rest.
    await StudentIdCardService.instance.clearCache();
  }
}
