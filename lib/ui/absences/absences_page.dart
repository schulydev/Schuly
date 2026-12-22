import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';
import 'package:schuly_api/schuly_api.dart';

import '../../domain/absence_status.dart';
import '../../l10n/app_localizations.dart';
import '../../services/absence_reporting_service.dart';
import '../../services/api_client.dart';
import '../../services/api_error.dart';
import '../../services/api_time.dart';
import '../../services/reported_absences.dart';
import '../../services/backbone/school_bundle.dart';
import '../../services/school_data_service.dart';
import '../../services/toast_service.dart';
import '../core/dates.dart';
import '../core/ui/kit.dart';
import '../core/ui/motion.dart';
import '../core/ui/pair_field.dart';
import '../core/ui/sheet.dart';
import '../grades/grade_data.dart';
import '../dashboard/tab_requests.dart';
import 'absence_detail_sheet.dart';
import 'report_absence_sheet.dart';

enum _Filter { all, absences, delays }

class AbsencesPage extends StatefulWidget {
  const AbsencesPage({super.key});

  @override
  State<AbsencesPage> createState() => _AbsencesPageState();
}

class _AbsencesPageState extends State<AbsencesPage> {
  final PageController _pages = PageController();

  /// Where the pages stand, for the control above them.
  final ValueNotifier<double> _position = ValueNotifier(0);
  _Filter _filter = _Filter.all;
  int? _period;

  ReportedAbsences get _reports => ReportedAbsences.instance;

  @override
  void initState() {
    super.initState();
    _pages.addListener(() => _position.value = _pages.page!);
    _reports.start();
    _reports.addListener(_onDataChanged);
    // This page is const in the dashboard, so its parent rebuilding does not reach it.
    SchoolDataService.instance.addListener(_onDataChanged);
    TabRequests.reportAbsence.addListener(_onReportRequested);
    // Built after the request was made (a cold start from a widget): act on it once the page is up.
    if (TabRequests.reportAbsence.value) WidgetsBinding.instance.addPostFrameCallback((_) => _onReportRequested());
  }

  /// The report shortcut of a home screen widget: loads where reports go first, so the form is the right one.
  Future<void> _onReportRequested() async {
    if (!TabRequests.reportAbsence.value) return;
    TabRequests.reportAbsence.value = false;
    await _reports.load();
    if (mounted) await _openReport(context);
  }

  @override
  void dispose() {
    _reports.removeListener(_onDataChanged);
    SchoolDataService.instance.removeListener(_onDataChanged);
    _pages.dispose();
    _position.dispose();
    TabRequests.reportAbsence.removeListener(_onReportRequested);
    super.dispose();
  }

  void _onDataChanged() => setState(() {});

  Future<void> _refresh() async {
    await Future.wait([SchoolDataService.instance.refresh(), _reports.load()]);
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    final dates = Dates(context);
    final svc = SchoolDataService.instance;
    final reported = _reports.reported;
    final notOffered = svc.notOffered(BundleSection.absences);
    final all = svc.absences.toList()..sort((a, b) => b.from.compareTo(a.from));

    final periods = periodsFor(all.map((a) => semesterKey(a.from.toLocal())));
    final period = (_period != null && periods.contains(_period)) ? _period! : defaultPeriod(periods);
    final inTerm = all.where((a) => periods.length < 2 || inPeriod(period, semesterKey(a.from.toLocal()))).toList();
    List<AbsenceDto> only(_Filter filter) => switch (filter) {
          _Filter.all => inTerm,
          _Filter.absences => inTerm.where((a) => a.type != AbsenceType.delay).toList(),
          _Filter.delays => inTerm.where((a) => a.type == AbsenceType.delay).toList(),
        };

    // The row's status in the web's words (the same the drawer shows).
    final webRows = {for (final r in absenceRowsNow()) if (r.absence?.id != null) r.absence!.id!: r};

    List<Widget> rowsOf(List<AbsenceDto> absences) {
      final rows = <Widget>[];
      String? month;
      var group = <FTile>[];
      void flush() {
        if (group.isNotEmpty) rows.add(FTileGroup(divider: FItemDivider.full, children: group));
        group = [];
      }

      for (final a in absences) {
        final from = a.from.toLocal();
        final m = dates.monthYear(from);
        if (m != month) {
          flush();
          month = m;
          rows.add(Padding(
            padding: const EdgeInsets.fromLTRB(2, 22, 2, 8),
            child: Text(m, style: context.theme.typography.body.xs.copyWith(fontWeight: FontWeight.w500, color: context.theme.colors.mutedForeground)),
          ));
        }
        final web = webRows[a.id];
        final several = !sameDay(from, a.until.toLocal());
        group.add(FTile(
          prefix: DateTile(weekday: dates.weekdayShort(from), day: from.day),
          title: Text(a.reason.trim().isEmpty ? absenceTitle(t, a) : a.reason.trim()),
          subtitle: Padding(padding: const EdgeInsets.only(top: 2), child: (web == null ? null : absenceStatusLabel(context, web)) ?? absenceStateLabel(context, absenceState(a, reported))),
          details: several ? Text('– ${dates.weekdayDayMonth(a.until.toLocal())}') : (a.type == AbsenceType.delay ? Text(t.absenceTypeDelay) : null),
          suffix: chevron(),
          onPress: () => _openDetail(context, a),
        ));
      }
      flush();
      return rows;
    }

    final canReport = !notOffered && (_reports.target != null || svc.me != null);

    final inset = MediaQuery.paddingOf(context);
    final reports = reported.isEmpty
        ? null
        : Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SectionHead(t.absenceWaitingTitle, top: 0),
                FTileGroup(
                  divider: FItemDivider.full,
                  children: [
                    for (final r in reported)
                      FTile(
                        title: Text(_reportWhen(dates, r)),
                        subtitle: _reportText(r).isEmpty ? null : Text(_reportText(r)),
                        suffix: FButton(variant: .secondary, mainAxisSize: MainAxisSize.min, onPress: () => _confirmWithdraw(context, r), child: Text(t.absenceWithdraw)),
                      ),
                  ],
                ),
              ],
            ),
          );

    Widget page(_Filter filter) {
      final absences = only(filter);
      return PageList(
        onRefresh: _refresh,
        // The last row can be scrolled clear of the button.
        bottom: canReport ? 76 : 24,
        children: [
          if (filter != _Filter.delays) ?reports,
          if (absences.isEmpty) EmptyNote(t.absencesEmpty) else for (final (i, row) in rowsOf(absences).indexed) RiseIn(key: ValueKey((_period, i)), order: i, child: row),
        ],
      );
    }

    final title = PageTitle(
      t.tabAbsences,
      second: periods.isEmpty ? null : periodLabel(t, period),
      options: [for (final k in periods) (label: periodLabel(t, k), selected: k == period, onPick: () => setState(() => _period = k))],
      bottom: 18,
    );
    if (notOffered) return PageList(onRefresh: _refresh, children: [title, NotOfferedNote(t.absencesNotOfferedDetail)]);

    return Stack(
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(kGutter, inset.top, kGutter, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ...PageNotices.of(context),
                  title,
                  Segmented<_Filter>(
                    value: _filter,
                    position: _position,
                    onChange: (f) => _pages.animateToPage(f.index, duration: Motion.of(context, const Duration(milliseconds: 420)) + const Duration(milliseconds: 1), curve: Motion.ease),
                    segments: [(_Filter.all, t.absenceFilterAll), (_Filter.absences, t.absenceFilterAbsences), (_Filter.delays, t.absenceFilterDelays)],
                  ),
                ],
              ),
            ),
            Expanded(
              child: MediaQuery(
                // Under the header only the fade is left of the top.
                data: MediaQuery.of(context).copyWith(padding: inset.copyWith(top: 14)),
                child: PageNotices(
                  notices: const [],
                  child: PageView(controller: _pages, onPageChanged: (i) => setState(() => _filter = _Filter.values[i]), children: [for (final f in _Filter.values) page(f)]),
                ),
              ),
            ),
          ],
        ),
        if (canReport)
          Positioned(right: kGutter, bottom: inset.bottom + 10, child: BarButton(icon: FLucideIcons.plus, label: t.absenceReportTitle, filled: true, large: true, onPress: () => _openReport(context))),
      ],
    );
  }

  static String _reportWhen(Dates dates, ReportedAbsence r) {
    final days = sameDay(r.dateFrom, r.dateTo) ? dates.weekdayDayMonth(r.dateFrom) : '${dates.weekdayDayMonth(r.dateFrom)} – ${dates.weekdayDayMonth(r.dateTo)}';
    return r.hourFrom != null && r.hourTo != null ? '$days, ${r.hourFrom} – ${r.hourTo}' : days;
  }

  static String _reportText(ReportedAbsence r) => [r.reason, r.comment].whereType<String>().where((s) => s.trim().isNotEmpty).join(' · ');

  Future<void> _openDetail(BuildContext context, AbsenceDto a) => showAbsenceDetail(
        context,
        a,
        onEdit: _reports.target == null ? () => _openForm(context, existing: a) : null,
      );

  Future<void> _openReport(BuildContext context) async {
    final target = _reports.target;
    if (target == null) return _openForm(context);
    final changed = await showSchulySheet<bool>(context, builder: (_) => ReportAbsenceSheet(target: target));
    if (changed == true) await _refresh();
  }

  /// The Schuly-only form, for schools without absence reporting.
  Future<void> _openForm(BuildContext context, {AbsenceDto? existing}) async {
    final changed = await showSchulySheet<bool>(context, builder: (_) => _AbsenceForm(existing: existing));
    if (changed == true) await _refresh();
  }

  Future<void> _confirmWithdraw(BuildContext context, ReportedAbsence report) async {
    final target = _reports.target;
    if (target == null) return;
    final t = AppLocalizations.of(context)!;
    final dates = Dates(context);
    final confirmed = await showSchulySheet<bool>(
      context,
      builder: (sheetCtx) => SchulySheet(
        title: t.absenceWithdrawQuestion,
        subtitle: t.absenceWithdrawSubtitle(dates.dayMonth(report.dateFrom)),
        footer: SheetButtons(
          left: FButton(variant: .outline, size: .lg, onPress: () => Navigator.of(sheetCtx).pop(false), child: Text(t.absenceKeep)),
          right: FButton(variant: .destructive, size: .lg, onPress: () => Navigator.of(sheetCtx).pop(true), child: Text(t.absenceWithdraw)),
        ),
      ),
    );
    if (confirmed != true) return;
    try {
      await AbsenceReportingService.instance.withdraw(target, report.ids);
      ToastService.success(t.absenceWithdrawnToast);
    } on AbsenceReportException catch (e) {
      ToastService.error(t.absenceWithdrawTitle, absenceReportErrorText(t, e));
    }
    await _refresh();
  }
}

class _AbsenceForm extends StatefulWidget {
  final AbsenceDto? existing;
  const _AbsenceForm({this.existing});
  @override
  State<_AbsenceForm> createState() => _AbsenceFormState();
}

class _AbsenceFormState extends State<_AbsenceForm> {
  late final TextEditingController _reason;
  late AbsenceType _type;
  late DateTime _from;
  late DateTime _until;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _reason = TextEditingController(text: e?.reason ?? '');
    _type = e?.type ?? AbsenceType.absence;
    _from = dayOf(e?.from ?? DateTime.now());
    _until = dayOf(e?.until ?? DateTime.now());
  }

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final api = ApiClient.instance.api.getAbsencesApi();
      final existing = widget.existing;
      if (existing == null) {
        final schoolUserId = SchoolDataService.instance.me?.id;
        await api.apiAbsencesPost(
          createAbsenceCommand: CreateAbsenceCommand((b) => b
            ..reason = _reason.text.trim()
            ..type = _type
            ..from = ApiTime.utcDate(_from)
            ..until = ApiTime.utcDate(_until)
            ..schoolUserId = schoolUserId),
        );
      } else {
        await api.apiAbsencesPut(
          updateAbsenceCommand: UpdateAbsenceCommand((b) => b
            ..absenceId = existing.id
            ..reason = _reason.text.trim()
            ..type = _type
            ..from = ApiTime.utcDate(_from)
            ..until = ApiTime.utcDate(_until)
            ..schoolUserId = existing.schoolUserId),
        );
      }
      if (mounted) Navigator.of(context).pop(true);
    } on DioException catch (e) {
      if (!mounted) return;
      setState(() => _error = ApiError.describe(e));
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete() async {
    final existing = widget.existing;
    if (existing?.id == null) return;
    setState(() => _busy = true);
    try {
      await ApiClient.instance.api.getAbsencesApi().apiAbsencesIdDelete(id: existing!.id!);
      if (mounted) Navigator.of(context).pop(true);
    } on DioException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = ApiError.describe(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    final colors = context.theme.colors;
    final today = DateTime.now();
    return SchulySheet(
      title: widget.existing == null ? t.absenceReportTitle : t.absenceEdit,
      action: t.absenceCancel,
      footer: widget.existing == null
          ? FButton(variant: .primary, size: .lg, onPress: _busy ? null : _save, child: Text(_busy ? t.saving : t.save))
          : SheetButtons(
              left: FButton(variant: .outline, size: .lg, style: dangerLabel(context), onPress: _busy ? null : _delete, child: Text(t.delete)),
              right: FButton(variant: .primary, size: .lg, onPress: _busy ? null : _save, child: Text(_busy ? t.saving : t.save)),
            ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          Segmented<AbsenceType>(
            value: _type,
            onChange: (v) => setState(() => _type = v),
            segments: [(AbsenceType.absence, t.absenceTypeAbsence), (AbsenceType.delay, t.absenceTypeDelay)],
          ),
          DateRangeField(
            labels: (t.absenceFrom, t.absenceTo),
            from: _from,
            until: _until,
            first: DateTime(today.year - 1),
            last: DateTime(today.year + 1, 12, 31),
            onChanged: (from, until) => setState(() {
              _from = from;
              _until = until;
            }),
          ),
          FTextField(control: FTextFieldControl.managed(controller: _reason), label: Text(t.absenceReasonLabel)),
          if (_error != null) Text(_error!, style: context.theme.typography.body.xs.copyWith(color: colors.destructive)),
        ],
      ),
    );
  }
}
