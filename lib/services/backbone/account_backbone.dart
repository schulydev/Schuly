import 'package:built_collection/built_collection.dart';
import 'package:dio/dio.dart';
import 'package:schuly_api/schuly_api.dart' hide LinkingApi;

import '../../domain/my_school.dart';
import '../active_account_service.dart';
import '../api_client.dart';
import '../api_time.dart';
import '../auth_service.dart';
import '../linked_accounts_controller.dart';
import '../linking_service.dart';
import '../reauth_request.dart';
import 'remote_target.dart';
import 'school_backbone.dart';
import 'school_bundle.dart';

/// Account mode: the Schuly server keeps the school data and syncs it, so everything is read through [ApiClient].
class AccountBackbone extends SchoolBackbone {
  const AccountBackbone();

  static final LinkingApi _linking = HttpLinkingApi();

  @override
  LinkingApi get linking => _linking;

  static const _handled = <String, dynamic>{ApiClient.handlesErrors: true};

  @override
  Set<BackboneCapability> get capabilities => const {...BackboneCapability.values};

  @override
  Future<SchoolBundle?> fetch() async {
    final schoolId = ActiveAccountService.instance.active?.id;
    if (schoolId == null) return null;
    final api = ApiClient.instance.api;

    final me = await api.getAuthApi().apiAuthMeGet(extra: _handled);
    final appUserId = me.data?.id;
    SchoolUserDto? mine;
    if (appUserId != null) {
      final users = await api.getSchoolUsersApi().apiSchoolUsersGet(extra: _handled);
      mine = (users.data ?? BuiltList<SchoolUserDto>()).where((u) => u.schoolId == schoolId).cast<SchoolUserDto?>().firstWhere((_) => true, orElse: () => null);
    }

    final myClassIds = {
      for (final c in (mine?.classes ?? const <UserClassDto>[])) c.classId,
    };
    final meId = mine?.id;

    final responses = await Future.wait<Response<dynamic>>([
      api.getExamsApi().apiExamsGet(extra: _handled),
      api.getAgendasApi().apiAgendasGet(extra: _handled),
      api.getAbsencesApi().apiAbsencesGet(extra: _handled),
      api.getClassApi().apiClassGet(extra: _handled),
      api.getSemesterReportsApi().apiSemesterReportsGet(extra: _handled),
      api.getTeachersApi().apiTeachersGet(extra: _handled),
      api.getStudentDocumentsApi().apiDocumentsGet(extra: _handled),
    ]);

    final exams = ((responses[0].data as BuiltList<ExamDto>?) ?? BuiltList<ExamDto>()).where((e) => e.schoolId == schoolId).toList(growable: false);

    final agenda = ApiTime.agenda(((responses[1].data as BuiltList<AgendaEntryDto>?) ?? BuiltList<AgendaEntryDto>()).where((a) =>
        (meId != null && a.schoolUserId == meId) ||
        a.entryType == AgendaEntryType.holiday ||
        myClassIds.isEmpty ||
        myClassIds.contains(a.classId)));

    final absences = ApiTime.absences(((responses[2].data as BuiltList<AbsenceDto>?) ?? BuiltList<AbsenceDto>()).where((a) => a.schoolId == schoolId));

    final classes = ApiTime.classes(((responses[3].data as BuiltList<ClassDto>?) ?? BuiltList<ClassDto>()).where((c) => c.schoolId == schoolId));

    final reports = ((responses[4].data as BuiltList<SemesterReportDto>?) ?? BuiltList<SemesterReportDto>()).where((r) => meId == null || r.schoolUserId == meId).toList(growable: false);

    final teachers = ((responses[5].data as BuiltList<TeacherDto>?) ?? BuiltList<TeacherDto>()).where((t) => t.schoolId == schoolId).toList(growable: false);

    final documents = ApiTime.documents(((responses[6].data as BuiltList<StudentDocumentDto>?) ?? BuiltList<StudentDocumentDto>()).where((d) => meId == null || d.schoolUserId == meId));

    return SchoolBundle(me: mine, exams: exams, agenda: agenda, absences: absences, classes: classes, reports: reports, teachers: teachers, documents: documents);
  }

  /// The server marks a linked account whose school login stopped working as expired (or in error and re-signable), and keeps
  /// serving its last data meanwhile. The account feeding the active school comes first.
  @override
  Future<ReauthRequest?> reauthRequest(Object? fetchError, {LinkedAccountsController? accounts}) async {
    final controller = accounts ?? LinkedAccountsController.instance;
    await controller.reloadAccounts();
    final needing = [for (final a in controller.accounts) if (!a.isProviderError && (a.status == LinkedAccountStatus.expired || (a.status == LinkedAccountStatus.error && a.canReauth)) && a.hasCapability(schoolDataCapability)) a];
    if (needing.isEmpty) return null;
    final activeAccountId = ActiveAccountService.instance.active?.pluginAccountId;
    final account = needing.firstWhere((a) => a.id == activeAccountId, orElse: () => needing.first);
    return ReauthRequest(providerId: account.providerId, accountId: account.id, title: account.title);
  }

  @override
  Future<void> signOut() => AuthService.signOut();

  @override
  Future<List<int>> downloadDocument(String id) async {
    final res = await ApiClient.instance.dio.get<List<int>>('/api/documents/$id', options: Options(responseType: ResponseType.bytes));
    final bytes = res.data;
    if (bytes == null) throw Exception('The server returned an empty document.');
    return bytes;
  }

  /// An account whose provider has the `absence_reporting` capability, preferring the active school's own account;
  /// the path comes from the capability's base path.
  @override
  Future<RemoteTarget?> absenceTarget({LinkedAccountsController? accounts}) async {
    final controller = accounts ?? LinkedAccountsController.instance;
    if (!controller.loaded) await controller.load();
    final candidates = controller.withCapability(absenceReportingCapability);
    if (candidates.isEmpty) return null;
    final activeAccountId = ActiveAccountService.instance.active?.pluginAccountId;
    final account = candidates.firstWhere((a) => a.id == activeAccountId, orElse: () => candidates.first);
    final basePath = account.capability(absenceReportingCapability)?.basePath;
    if (basePath == null || basePath.isEmpty) return null;
    return RemoteTarget.account(basePath: basePath, accountId: account.id);
  }

  /// The active school's plugin account.
  @override
  Future<RemoteTarget?> idCardTarget({MySchool? active}) async {
    final base = active?.pluginBasePath;
    final accountId = active?.pluginAccountId;
    if (base == null || base.isEmpty || accountId == null || accountId.isEmpty) return null;
    return RemoteTarget.account(basePath: '$base/accounts', accountId: accountId);
  }
}
