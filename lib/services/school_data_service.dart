import 'package:flutter/foundation.dart';
import 'package:schuly_api/schuly_api.dart';

import 'active_account_service.dart';
import 'api_time.dart';
import 'app_mode_service.dart';
import 'backbone/school_backbone.dart';
import 'backbone/school_bundle.dart';
import 'school_data_snapshot.dart';
import 'student_id_card_service.dart';
import 'private_account_store.dart';
import 'toast_service.dart';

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
  bool _loading = false;
  Object? _error;
  int _generation = 0;
  bool _hasLoaded = false;
  String? _snapshotKey;

  SchoolUserDto? get me => _me;
  List<ExamDto> get exams => _exams;
  List<AgendaEntryDto> get agenda => _agenda;
  List<AbsenceDto> get absences => _absences;
  List<ClassDto> get classes => _classes;
  List<SemesterReportDto> get reports => _reports;
  List<TeacherDto> get teachers => _teachers;
  List<StudentDocumentDto> get documents => _documents;
  bool get loading => _loading;
  Object? get error => _error;
  bool get hasLoaded => _hasLoaded;

  /// Test-only: sets the data directly and notifies, as a finished refresh does.
  @visibleForTesting
  void setForTest({SchoolUserDto? me, List<ExamDto> exams = const [], List<AgendaEntryDto> agenda = const [], List<AbsenceDto> absences = const [], List<ClassDto> classes = const []}) {
    _me = me;
    _exams = exams;
    _agenda = agenda;
    _absences = absences;
    _classes = classes;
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
    return AppModeService.instance.isPrivate ? 'private.$id' : 'account.$id';
  }

  /// Loads the last successful snapshot from disk so the first frame shows real
  /// data instead of an empty home. Called once at startup, before a live
  /// [refresh] has had a chance to commit.
  Future<void> loadCached() async {
    if (_hasLoaded) return;
    String? key;
    if (AppModeService.instance.isPrivate) {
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

  /// The one refresh path for both modes: asks the current [SchoolBackbone], keeps what it could not fetch, and only
  /// saves the snapshot when every section arrived.
  Future<void> refresh() async {
    final gen = ++_generation;
    final key = _currentKey;
    if (_snapshotKey != null && _snapshotKey != key) _resetData();
    _snapshotKey = key;

    _loading = true;
    _error = null;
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
      // A partial answer is shown, but the last complete snapshot stays on disk for the next launch.
      if (merged.complete) {
        if (key != null) await SchoolDataSnapshotStore.instance.save(key, SchoolDataSnapshot(me: _me, exams: _exams, agenda: _agenda, absences: _absences, classes: _classes, reports: _reports, teachers: _teachers, documents: _documents));
      } else {
        ToastService.error('Some data could not be refreshed', 'Your school did not answer every request. Pull down to try again.');
      }
      _hasLoaded = true;
    } catch (e) {
      if (gen != _generation) return;
      _error = e;
      if (_me != null) ToastService.error('Could not refresh', e);
    } finally {
      if (gen == _generation) {
        _loading = false;
        notifyListeners();
      }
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
    _error = null;
    _hasLoaded = false;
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
