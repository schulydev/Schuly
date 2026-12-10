import 'package:flutter_test/flutter_test.dart';
import 'package:schuly/services/backbone/school_bundle.dart';
import 'package:schuly_api/schuly_api.dart';

TeacherDto _teacher(String id) => TeacherDto((b) => b
  ..id = id
  ..firstName = 'A'
  ..lastName = 'B'
  ..code = id);

StudentDocumentDto _doc(String id) => StudentDocumentDto((b) => b
  ..id = id
  ..title = id);

void main() {
  final previous = SchoolBundle(teachers: [_teacher('t1')], documents: [_doc('d1')], exams: const [], agenda: const [], absences: const [], classes: const [], reports: const []);

  test('an unavailable section keeps the previous value instead of becoming empty', () {
    final merged = const SchoolBundle(exams: [], agenda: [], absences: [], classes: []).mergedOnto(previous);

    expect(merged.teachers!.map((t) => t.id), ['t1']);
    expect(merged.documents!.map((d) => d.id), ['d1']);
  });

  test('a section that arrived replaces the previous value, even when it is empty', () {
    final merged = const SchoolBundle(teachers: [], documents: [], exams: [], agenda: [], absences: [], classes: [], reports: []).mergedOnto(previous);

    expect(merged.teachers, isEmpty);
    expect(merged.documents, isEmpty);
  });

  test('complete only when every section arrived', () {
    const all = SchoolBundle(exams: [], agenda: [], absences: [], classes: [], reports: [], teachers: [], documents: []);
    expect(all.mergedOnto(SchoolBundle.empty).complete, isTrue);
    expect(const SchoolBundle(exams: [], agenda: [], absences: [], classes: [], reports: [], teachers: []).mergedOnto(previous).complete, isFalse);
    expect(const SchoolBundle(exams: [], agenda: [], absences: [], classes: [], reports: [], teachers: [], documents: [], complete: false).mergedOnto(previous).complete, isFalse);
  });

  test('an unavailable user keeps the previous one and is not complete', () {
    final me = SchoolUserDto((b) => b
      ..id = 'u'
      ..firstName = 'A'
      ..lastName = 'B'
      ..email = 'a@b.c'
      ..role = Roles.student);
    final before = SchoolBundle(me: me);
    final merged = const SchoolBundle(meAvailable: false, exams: [], agenda: [], absences: [], classes: [], reports: [], teachers: [], documents: []).mergedOnto(before);

    expect(merged.me, me);
    expect(merged.complete, isFalse);
  });

  test('an available but absent user is a user that is gone', () {
    final before = SchoolBundle(me: SchoolUserDto((b) => b
      ..id = 'u'
      ..firstName = 'A'
      ..lastName = 'B'
      ..email = 'a@b.c'
      ..role = Roles.student));
    expect(const SchoolBundle().mergedOnto(before).me, isNull);
  });
}
