
class PrivateRefreshResult {
  final bool success;
  final String? message;
  final String? accessToken;
  final String? refreshToken;
  final String? webSessionId;
  final String? webSessionUserId;
  final String? webSessionTransId;

  final String? contextState;

  const PrivateRefreshResult({
    required this.success,
    this.message,
    this.accessToken,
    this.refreshToken,
    this.webSessionId,
    this.webSessionUserId,
    this.webSessionTransId,
    this.contextState,
  });
}

class PrivateGrade {
  final String? id;
  final String? examId;
  final String? subject;
  final double? score;
  final String? date;
  final String? comment;
  final double? points;

  /// The class average the school reports for the grade's exam; null when the school does not.
  final double? classAverage;
  const PrivateGrade({
    this.id,
    this.examId,
    this.subject,
    this.score,
    this.date,
    this.comment,
    this.points,
    this.classAverage,
  });

  factory PrivateGrade.fromJson(Map<String, dynamic> j) => PrivateGrade(
        id: j['id'] as String?,
        examId: j['examId'] as String?,
        subject: j['subject'] as String?,
        score: (j['score'] as num?)?.toDouble(),
        date: j['date'] as String?,
        comment: j['comment'] as String?,
        points: (j['points'] as num?)?.toDouble(),
        classAverage: (j['classAverage'] as num?)?.toDouble(),
      );
}

class PrivateExam {
  final String? id;
  final String? name;
  final String? subject;
  final String? startDate;
  final String? endDate;
  final String? room;
  final String? comment;
  final String? type;
  const PrivateExam({
    this.id,
    this.name,
    this.subject,
    this.startDate,
    this.endDate,
    this.room,
    this.comment,
    this.type,
  });

  factory PrivateExam.fromJson(Map<String, dynamic> j) => PrivateExam(
        id: j['id'] as String?,
        name: j['name'] as String?,
        subject: j['subject'] as String?,
        startDate: j['startDate'] as String?,
        endDate: j['endDate'] as String?,
        room: j['room'] as String?,
        comment: j['comment'] as String?,
        type: j['type'] as String?,
      );
}

class PrivateAbsence {
  final String? id;
  final String? from;
  final String? to;
  final String? reason;
  final String? subject;
  final bool? excused;
  const PrivateAbsence({
    this.id,
    this.from,
    this.to,
    this.reason,
    this.subject,
    this.excused,
  });

  factory PrivateAbsence.fromJson(Map<String, dynamic> j) => PrivateAbsence(
        id: j['id'] as String?,
        from: j['from'] as String?,
        to: j['to'] as String?,
        reason: j['reason'] as String?,
        subject: j['subject'] as String?,
        excused: j['excused'] as bool?,
      );
}

class PrivateAgendaEvent {
  final String? id;
  final String? title;
  final String? startDate;
  final String? endDate;
  final String? room;
  final String? type;
  final String? comment;

  /// The teachers of the lesson, when the school names them.
  final List<PrivateTeacher> teachers;
  const PrivateAgendaEvent({
    this.id,
    this.title,
    this.startDate,
    this.endDate,
    this.room,
    this.type,
    this.comment,
    this.teachers = const [],
  });

  factory PrivateAgendaEvent.fromJson(Map<String, dynamic> j) => PrivateAgendaEvent(
        id: j['id'] as String?,
        title: j['title'] as String?,
        startDate: j['startDate'] as String?,
        endDate: j['endDate'] as String?,
        room: j['room'] as String?,
        type: j['type'] as String?,
        comment: j['comment'] as String?,
        teachers: PrivateTeacher.listFrom(j['teachers']),
      );
}

/// A teacher named on an agenda event: either a bare name / code string or an object.
class PrivateTeacher {
  final String? id;
  final String firstName;
  final String lastName;
  final String code;
  const PrivateTeacher({this.id, this.firstName = '', this.lastName = '', this.code = ''});

  static List<PrivateTeacher> listFrom(Object? raw) {
    if (raw is! List) return const [];
    return [for (final t in raw) ?_one(t)];
  }

  static PrivateTeacher? _one(Object? t) {
    if (t is String) {
      final name = t.trim();
      return name.isEmpty ? null : PrivateTeacher(lastName: name);
    }
    if (t is! Map) return null;
    final first = (t['firstName'] as String? ?? '').trim();
    var last = (t['lastName'] as String? ?? '').trim();
    final code = (t['code'] as String? ?? t['shortName'] as String? ?? '').trim();
    if (first.isEmpty && last.isEmpty) last = (t['name'] as String? ?? '').trim();
    if (first.isEmpty && last.isEmpty && code.isEmpty) return null;
    return PrivateTeacher(id: t['id']?.toString(), firstName: first, lastName: last, code: code);
  }
}

class PrivateSemesterSubject {
  final String subjectCode;
  final String subjectName;
  final String? subjectTypeMarker;
  final double? grade;
  final String? marker;
  const PrivateSemesterSubject({required this.subjectCode, required this.subjectName, this.subjectTypeMarker, this.grade, this.marker});

  factory PrivateSemesterSubject.fromJson(Map<String, dynamic> j) => PrivateSemesterSubject(
        subjectCode: j['subjectCode'] as String? ?? '',
        subjectName: j['subjectName'] as String? ?? '',
        subjectTypeMarker: j['subjectTypeMarker'] as String?,
        grade: (j['grade'] as num?)?.toDouble(),
        marker: j['marker'] as String?,
      );
}

/// A semester report ("Zeugnis") from the stateless reports endpoint, shaped like the server's own report.
class PrivateSemesterReport {
  final String? id;
  final String programCode;
  final int schoolYearStart;
  final int semesterHalf;
  final String className;
  final String? promotionDecision;
  final double? gradeAverage;
  final int? insufficientGradeCount;
  final int? deficiencyPoints;
  final int? excusedAbsences;
  final int? unexcusedAbsences;
  final int? totalAbsences;
  final List<PrivateSemesterSubject> subjects;
  const PrivateSemesterReport({this.id, this.programCode = '', this.schoolYearStart = 0, this.semesterHalf = 1, this.className = '', this.promotionDecision, this.gradeAverage, this.insufficientGradeCount, this.deficiencyPoints, this.excusedAbsences, this.unexcusedAbsences, this.totalAbsences, this.subjects = const []});

  factory PrivateSemesterReport.fromJson(Map<String, dynamic> j) => PrivateSemesterReport(
        id: j['id']?.toString(),
        programCode: j['programCode'] as String? ?? '',
        schoolYearStart: (j['schoolYearStart'] as num?)?.toInt() ?? 0,
        semesterHalf: (j['semesterHalf'] as num?)?.toInt() ?? 1,
        className: j['className'] as String? ?? '',
        promotionDecision: j['promotionDecision'] as String?,
        gradeAverage: (j['gradeAverage'] as num?)?.toDouble(),
        insufficientGradeCount: (j['insufficientGradeCount'] as num?)?.toInt(),
        deficiencyPoints: (j['deficiencyPoints'] as num?)?.toInt(),
        excusedAbsences: (j['excusedAbsences'] as num?)?.toInt(),
        unexcusedAbsences: (j['unexcusedAbsences'] as num?)?.toInt(),
        totalAbsences: (j['totalAbsences'] as num?)?.toInt(),
        subjects: [for (final s in (j['subjects'] as List<dynamic>? ?? const [])) PrivateSemesterSubject.fromJson(s as Map<String, dynamic>)],
      );
}

/// An entry of the stateless documents list; the file itself comes from the download endpoint.
class PrivateDocument {
  final String? id;
  final String title;
  final String? comment;
  final String? category;
  final String? enteredBy;
  final String? fileName;
  final int? fileSizeBytes;
  final String? followUpAction;
  final String? followUpDate;
  final String? completedDate;
  final String? createdAt;
  const PrivateDocument({this.id, this.title = '', this.comment, this.category, this.enteredBy, this.fileName, this.fileSizeBytes, this.followUpAction, this.followUpDate, this.completedDate, this.createdAt});

  factory PrivateDocument.fromJson(Map<String, dynamic> j) => PrivateDocument(
        id: j['id']?.toString(),
        title: j['title'] as String? ?? '',
        comment: j['comment'] as String?,
        category: j['category'] as String?,
        enteredBy: j['enteredBy'] as String?,
        fileName: j['fileName'] as String?,
        fileSizeBytes: (j['fileSizeBytes'] as num?)?.toInt(),
        followUpAction: j['followUpAction'] as String?,
        followUpDate: j['followUpDate'] as String?,
        completedDate: j['completedDate'] as String?,
        createdAt: j['createdAt'] as String?,
      );
}

class PrivateUserInfo {
  final String? firstName;
  final String? lastName;
  final String? email;
  final String? entryDate;
  const PrivateUserInfo({
    this.firstName,
    this.lastName,
    this.email,
    this.entryDate,
  });

  factory PrivateUserInfo.fromJson(Map<String, dynamic> j) => PrivateUserInfo(
        firstName: j['firstName'] as String?,
        lastName: j['lastName'] as String?,
        email: j['email'] as String?,
        entryDate: j['entryDate'] as String?,
      );
}
