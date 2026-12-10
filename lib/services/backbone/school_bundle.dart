import 'package:schuly_api/schuly_api.dart';

/// A section of the school's data that a school system may leave out by design.
enum BundleSection { absences, reports, documents }

/// One fetch of the school's data. A null section was not available this time (the system does not offer it, or
/// answering failed), which is not the same as an empty one: [mergedOnto] keeps the previous value for it.
class SchoolBundle {
  const SchoolBundle({this.me, this.meAvailable = true, this.exams, this.agenda, this.absences, this.classes, this.reports, this.teachers, this.documents, this.complete = true, this.notOffered = const {}});

  /// An empty, complete bundle, the starting point nothing has been merged onto yet.
  static const empty = SchoolBundle(exams: [], agenda: [], absences: [], classes: [], reports: [], teachers: [], documents: []);

  final SchoolUserDto? me;

  /// False when [me] could not be fetched, so a null [me] means "unknown" rather than "no user".
  final bool meAvailable;
  final List<ExamDto>? exams;
  final List<AgendaEntryDto>? agenda;
  final List<AbsenceDto>? absences;
  final List<ClassDto>? classes;
  final List<SemesterReportDto>? reports;
  final List<TeacherDto>? teachers;
  final List<StudentDocumentDto>? documents;

  /// True only when every section was fetched. Incomplete data is shown, but never kept as the last known good state.
  final bool complete;

  /// Sections this school system does not offer at all. They are empty by design, which is not the same as having nothing to show.
  final Set<BundleSection> notOffered;

  /// This bundle with every unavailable section taken from [previous]. The result is complete only when this one was
  /// and nothing is missing.
  SchoolBundle mergedOnto(SchoolBundle previous) => SchoolBundle(
        me: meAvailable ? me : previous.me,
        exams: exams ?? previous.exams,
        agenda: agenda ?? previous.agenda,
        absences: absences ?? previous.absences,
        classes: classes ?? previous.classes,
        reports: reports ?? previous.reports,
        teachers: teachers ?? previous.teachers,
        documents: documents ?? previous.documents,
        notOffered: notOffered,
        complete: complete && meAvailable && exams != null && agenda != null && absences != null && classes != null && reports != null && teachers != null && documents != null,
      );
}
