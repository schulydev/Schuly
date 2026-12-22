import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import '../../l10n/app_localizations.dart';
import '../../services/absence_reporting_service.dart';
import '../../services/backbone/remote_target.dart';
import '../../services/toast_service.dart';
import '../../utils/time_format.dart';
import '../core/dates.dart';
import '../core/ui/motion.dart';
import '../core/ui/month_calendar.dart';
import '../core/ui/pair_field.dart';
import '../core/ui/sheet.dart';

/// Words a failed report for the student; the school's own message is shown when it rejected the report.
String absenceReportErrorText(AppLocalizations t, AbsenceReportException e) {
  final server = e.serverMessage;
  return switch (e.kind) {
    AbsenceReportErrorKind.schoolRejected => server ?? t.absenceErrRejected,
    AbsenceReportErrorKind.invalidRequest => server ?? t.absenceErrInvalid,
    AbsenceReportErrorKind.notWithdrawable => t.absenceErrNotWithdrawable,
    AbsenceReportErrorKind.notAllowed => t.absenceErrNotAllowed,
    AbsenceReportErrorKind.signInExpired => t.absenceErrSignIn,
    AbsenceReportErrorKind.schoolUnavailable => t.absenceErrUnavailable,
    AbsenceReportErrorKind.network => t.absenceErrNetwork,
    AbsenceReportErrorKind.notAvailable || AbsenceReportErrorKind.other => t.absenceErrOther,
  };
}

String _issueText(AppLocalizations t, AbsenceDraftIssue issue) => switch (issue) {
      AbsenceDraftIssue.endBeforeStart => t.absenceIssueEndBeforeStart,
      AbsenceDraftIssue.timesIncomplete => t.absenceIssueTimesIncomplete,
      AbsenceDraftIssue.timeEndNotAfterStart => t.absenceIssueTimeEnd,
      AbsenceDraftIssue.reasonRequired => t.absenceIssueReasonRequired,
      AbsenceDraftIssue.reasonTooLong => t.absenceIssueReasonLong,
      AbsenceDraftIssue.commentTooLong => t.absenceIssueCommentLong,
    };

const _noReason = '';
const _otherReason = '__other__';

/// The "Report absence" sheet that sends the report to the school.
class ReportAbsenceSheet extends StatefulWidget {
  final RemoteTarget target;

  /// The day to start from, such as the day of an absence that still needs an excuse; today when null.
  final DateTime? initialFrom;
  final DateTime? initialTo;
  const ReportAbsenceSheet({super.key, required this.target, this.initialFrom, this.initialTo});

  @override
  State<ReportAbsenceSheet> createState() => _ReportAbsenceSheetState();
}

class _ReportAbsenceSheetState extends State<ReportAbsenceSheet> {
  final _reason = TextEditingController();
  final _comment = TextEditingController();
  late DateTime _from;
  late DateTime _to;
  String _reasonChoice = _noReason;
  bool _partial = false;
  FTime? _start;
  FTime? _end;
  bool _busy = false;
  String? _error;
  List<String>? _reasons;

  @override
  void initState() {
    super.initState();
    final start = widget.initialFrom ?? DateTime.now();
    _from = DateTime(start.year, start.month, start.day);
    final end = widget.initialTo ?? _from;
    _to = DateTime(end.year, end.month, end.day);
    if (_to.isBefore(_from)) _to = _from;
    _loadReasons();
  }

  Future<void> _loadReasons() async {
    final list = await AbsenceReportingService.instance.reasons(widget.target);
    if (mounted) setState(() => _reasons = list);
  }

  @override
  void dispose() {
    _reason.dispose();
    _comment.dispose();
    super.dispose();
  }

  static String? _clock(FTime? time) => time == null ? null : formatClock(time.hour, time.minute);

  AbsenceDraft _draft() => AbsenceDraft(
        dateFrom: _from,
        dateTo: _to,
        hourFrom: _partial ? _clock(_start) : null,
        hourTo: _partial ? _clock(_end) : null,
        reason: _reasonChoice == _otherReason ? _reason.text : _reasonChoice,
        customReason: _reasonChoice == _otherReason,
        comment: _comment.text,
      );

  Future<void> _send() async {
    final t = AppLocalizations.of(context)!;
    final draft = _draft();
    final issue = draft.validate();
    if (issue != null) {
      setState(() => _error = _issueText(t, issue));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await AbsenceReportingService.instance.create(widget.target, draft);
      ToastService.success(t.absenceSentToast);
      if (mounted) Navigator.of(context).pop(true);
    } on AbsenceReportException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = absenceReportErrorText(t, e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    final colors = context.theme.colors;
    final typography = context.theme.typography;
    final today = DateTime.now();
    final first = DateTime(today.year - 1);
    final last = DateTime(today.year + 1, 12, 31);
    final format = Dates(context).fieldFormat;
    return SchulySheet(
      title: t.absenceReportTitle,
      subtitle: t.absenceReportSubtitle,
      action: t.absenceCancel,
      footer: FButton(variant: .primary, size: .lg, onPress: _busy ? null : _send, child: Text(_busy ? t.absenceSending : t.absenceSend)),
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          PairField(
            labels: (t.absenceFrom, t.absenceTo),
            values: (format.format(_from), format.format(_to)),
            picker: (context, field, close) => MonthCalendar(
              value: field == 0 ? _from : _to,
              first: field == 0 ? first : _from,
              last: last,
              onPick: (d) {
                setState(() {
                  if (field == 1) {
                    _to = d;
                  } else {
                    _from = d;
                    if (_to.isBefore(d)) _to = d;
                  }
                });
                close();
              },
            ),
          ),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t.absenceWholeDay, style: typography.body.sm.copyWith(fontWeight: FontWeight.w500)),
                    Text(t.absenceWholeDayHint, style: typography.body.xs.copyWith(color: colors.mutedForeground)),
                  ],
                ),
              ),
              FSwitch(value: !_partial, onChange: _busy ? null : (v) => setState(() => _partial = !v)),
            ],
          ),
          Unfold(
            open: _partial,
            child: PairField(
              labels: (t.absenceTimeStart, t.absenceTimeEnd),
              values: (_clock(_start), _clock(_end)),
              // The wheels always stand on a time, so opening them chooses it.
              onOpen: (field) => setState(() => field == 0 ? _start ??= const FTime(8) : _end ??= const FTime(12)),
              picker: (context, field, close) => SizedBox(
                height: 180,
                child: FTimePicker(hour24: true, control: .managed(initial: field == 0 ? _start : _end, onChange: (v) => setState(() => field == 0 ? _start = v : _end = v))),
              ),
            ),
          ),
          FSelect<String>(
            label: Text(t.absenceReasonLabel),
            enabled: _reasons != null,
            control: FSelectControl<String>.lifted(value: _reasonChoice, onChange: (v) => setState(() => _reasonChoice = v ?? _noReason)),
            items: {
              t.absenceReasonNone: _noReason,
              for (final r in _reasons ?? const <String>[]) r: r,
              t.absenceReasonOther: _otherReason,
            },
          ),
          if (_reasonChoice == _otherReason)
            FTextField(control: FTextFieldControl.managed(controller: _reason), label: Text(t.absenceReasonCustomLabel), maxLength: absenceTextLimit),
          FTextField(control: FTextFieldControl.managed(controller: _comment), label: Text(t.absenceCommentLabel), hint: t.absenceCommentHint, minLines: 2, maxLines: 4),
          if (_error != null) Text(_error!, style: typography.body.xs.copyWith(color: colors.destructive)),
          Text(t.absenceReportFootnote, style: typography.body.xs2.copyWith(color: colors.mutedForeground)),
        ],
      ),
    );
  }
}
