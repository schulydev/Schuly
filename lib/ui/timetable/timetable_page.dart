import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter/widgets.dart';
import 'package:forui/assets.dart';
import 'package:schuly_api/schuly_api.dart';

import '../../domain/school_days.dart';
import '../../l10n/app_localizations.dart';
import '../../services/outlook_calendar.dart';
import '../../services/school_data_service.dart';
import '../core/dates.dart';
import '../core/theme/schuly_theme.dart';
import '../core/ui/kit.dart';
import '../core/ui/motion.dart';
import '../core/ui/now_ticker.dart';
import '../core/ui/month_calendar.dart';
import '../dashboard/tab_requests.dart';
import 'day_strip.dart';
import 'day_timeline.dart';
import 'outlook_events.dart';
import 'week_glance.dart';

enum _View { day, week }

class TimetablePage extends StatefulWidget {
  const TimetablePage({super.key});

  @override
  State<TimetablePage> createState() => _TimetablePageState();
}

class _TimetablePageState extends State<TimetablePage> {
  DateTime? _selected; // null until the user picks or the page anchors itself
  bool _userPicked = false;
  _View _view = _View.day;

  SchoolDays _days = const SchoolDays(perWeek: 5);

  /// Pages through days in the day view and through weeks in the week view.
  late PageController _pages;
  final ValueNotifier<StripPosition> _strip = ValueNotifier((week: 0, column: 0));

  DateTime get _today {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  DateTime get _day => _selected ?? _days.dayAt(_days.indexOf(_today));

  @override
  void initState() {
    super.initState();
    SchoolDataService.instance.addListener(_onDataChanged);
    OutlookCalendar.instance.addListener(_onDataChanged);
    TabRequests.day.addListener(_onDayRequested);
    _autoAnchor();
    _days = _schoolDays();
    _pages = _controller();
    if (TabRequests.day.value != null) WidgetsBinding.instance.addPostFrameCallback((_) => _onDayRequested());
  }

  @override
  void dispose() {
    SchoolDataService.instance.removeListener(_onDataChanged);
    OutlookCalendar.instance.removeListener(_onDataChanged);
    TabRequests.day.removeListener(_onDayRequested);
    _pages.dispose();
    _strip.dispose();
    super.dispose();
  }

  // This page is const in the dashboard, so its parent rebuilding does not reach it.
  void _onDataChanged() => setState(() {
        final before = _selected;
        _autoAnchor();
        final days = _schoolDays();
        if (before == _selected && days.perWeek == _days.perWeek) return;
        _days = days;
        _replacePages();
      });

  /// A widget asked for a day: show it, whether the pages are built yet or not.
  void _onDayRequested() {
    final day = TabRequests.day.value;
    if (day == null || !mounted) return;
    TabRequests.day.value = null;
    setState(() {
      _userPicked = true;
      _selected = _days.dayAt(_days.indexOf(day));
      _replacePages();
    });
  }

  void _autoAnchor() {
    if (_userPicked || _selected != null) return;
    _selected = _nearestEntryDay(SchoolDataService.instance.agenda, _today);
  }

  static DateTime? _nearestEntryDay(List<AgendaEntryDto> agenda, DateTime today) {
    final days = <DateTime>{for (final a in agenda) if (a.entryType != AgendaEntryType.holiday) dayOf(a.date)}.toList()..sort();
    if (days.isEmpty) return null;
    for (final d in days) {
      if (!d.isBefore(today)) return d; // soonest upcoming, today included
    }
    return days.last; // everything is in the past: the most recent day
  }

  static SchoolDays _schoolDays() => SchoolDays(perWeek: SchoolDataService.instance.agenda.any((a) => a.entryType != AgendaEntryType.holiday && dayOf(a.date).weekday > 5) ? 7 : 5);

  PageController _controller() {
    final index = _days.indexOf(_day);
    final controller = PageController(initialPage: _view == _View.day ? index : index ~/ _days.perWeek);
    controller.addListener(() => _follow(controller.page!));
    _follow(controller.initialPage.toDouble());
    return controller;
  }

  void _replacePages() {
    final old = _pages;
    _pages = _controller();
    WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
  }

  /// Moves the strip along with the pages. Between a week's last day and the next Monday the weeks move, and the
  /// marker crosses back to the first column.
  void _follow(double page) {
    final n = _days.perWeek;
    if (_view == _View.week) {
      _strip.value = (week: page, column: _days.indexOf(_day) % n + 0.0);
      return;
    }
    final week = (page / n).floor(), column = page - week * n;
    final over = (column - (n - 1)).clamp(0.0, 1.0);
    _strip.value = (week: week + over, column: over > 0 ? (n - 1) * (1 - over) : column);
  }

  void _onPage(int page) {
    HapticFeedback.selectionClick();
    setState(() {
      _userPicked = true;
      _selected = _days.dayAt(_view == _View.day ? page : page * _days.perWeek + _days.indexOf(_day) % _days.perWeek);
    });
  }

  /// Goes to [day], sliding when it is close and at once when it is weeks away.
  void _go(DateTime day) {
    final index = _days.indexOf(day);
    final page = _view == _View.day ? index : index ~/ _days.perWeek;
    if (_view == _View.week) {
      setState(() {
        _userPicked = true;
        _selected = _days.dayAt(index);
      });
    }
    final far = (page - _pages.page!).abs() > 2 * _days.perWeek;
    if (far || Motion.reduced(context)) {
      _pages.jumpToPage(page);
    } else {
      _pages.animateToPage(page, duration: const Duration(milliseconds: 420), curve: Motion.ease);
    }
    if (_view == _View.week) _follow(_pages.page!);
  }

  void _show(_View view) => setState(() {
        _view = view;
        _replacePages();
      });

  Future<void> _refresh() async {
    OutlookCalendar.instance.clear();
    await SchoolDataService.instance.refresh();
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    final dates = Dates(context);
    final tokens = context.tokens;
    final inset = MediaQuery.paddingOf(context);
    final agenda = SchoolDataService.instance.agenda;
    final today = _today;
    final marks = <DateTime, Color>{
      for (final a in agenda) if (a.entryType == AgendaEntryType.event) dayOf(a.date): tokens.calendarEvent,
      for (final a in agenda) if (a.entryType == AgendaEntryType.test) dayOf(a.date): tokens.calendarTest,
    };

    final page = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(kGutter, inset.top, kGutter, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ...PageNotices.of(context),
              PageTitle(
                t.tabTimetable,
                second: dates.monthYear(_day),
                picker: (context, close) => SizedBox(
                  width: 320,
                  child: MonthCalendar(
                    value: _day,
                    marks: (d) => marks[d],
                    first: DateTime(today.year - 5),
                    last: DateTime(today.year + 3, 12, 31),
                    onPick: (d) {
                      close();
                      _go(d);
                    },
                  ),
                ),
                trailing: _TodayButton(
                  // The arrow points the way the days will move.
                  back: today.isBefore(_day),
                  shown: _days.indexOf(_day) != _days.indexOf(today),
                  onPress: () => _go(today),
                ),
                bottom: 18,
              ),
              DayStrip(
                position: _strip,
                days: _days,
                today: today,
                marks: (d) => marks[d],
                inset: _view == _View.week ? WeekGlance.hoursWidth : 0,
                onPick: _go,
                onWeek: (by) => _go(DateTime(_day.year, _day.month, _day.day + 7 * by)),
              ),
            ],
          ),
        ),
        Expanded(
          child: NowTicker(
            builder: (context, now) => FadeSwap(
              child: PageView.builder(
                key: ObjectKey(_pages),
                controller: _pages,
                onPageChanged: _onPage,
                itemCount: _view == _View.day ? _days.count : SchoolDays.weeks,
                itemBuilder: (context, i) => MediaQuery(
                  // Under the day strip only the fade is left of the top.
                  data: MediaQuery.of(context).copyWith(padding: inset.copyWith(top: 14)),
                  // The header above shows them.
                  child: PageNotices(notices: const [], child: Builder(builder: (context) => _view == _View.day ? _dayPage(context, _days.dayAt(i), now) : _weekPage(context, _days.dayAt(i * _days.perWeek), now))),
                ),
              ),
            ),
          ),
        ),
      ],
    );

    return Stack(
      children: [
        Positioned.fill(child: page),
        // In the top bar, level with the school button.
        Positioned(right: kGutter, top: inset.top - kTopBar + 8, child: Segmented<_View>(width: 148, value: _view, onChange: _show, segments: [(_View.day, t.timetableDay), (_View.week, t.timetableWeek)])),
      ],
    );
  }

  Widget _dayPage(BuildContext context, DateTime day, DateTime now) {
    final t = AppLocalizations.of(context)!;
    final agenda = SchoolDataService.instance.agenda;
    final entries = agenda.where((a) => a.entryType != AgendaEntryType.holiday && sameDay(dayOf(a.date), day)).toList()..sort((a, b) => a.date.compareTo(b.date));
    final holiday = agenda.where((a) => a.entryType == AgendaEntryType.holiday && !dayOf(a.date).isAfter(day) && !dayOf(a.endDate ?? a.date).isBefore(day)).firstOrNull;
    final outlook = OutlookCalendar.instance.week(mondayOf(day)).where((e) => e.coversDay(day)).toList();
    return PageList(
      onRefresh: _refresh,
      children: [
        if (entries.isEmpty) EmptyNote(holiday != null ? holiday.title : t.nothingScheduled) else DayTimeline(entries: entries, now: now, isToday: sameDay(day, _today)),
        ...outlookSection(context, outlook),
      ],
    );
  }

  Widget _weekPage(BuildContext context, DateTime monday, DateTime now) => Padding(
        padding: EdgeInsets.fromLTRB(kGutter, 10, kGutter, MediaQuery.paddingOf(context).bottom + 6),
        child: WeekGlance(
          days: [for (var i = 0; i < _days.perWeek; i++) DateTime(monday.year, monday.month, monday.day + i)],
          agenda: SchoolDataService.instance.agenda,
          now: now,
          outlook: OutlookCalendar.instance.week(monday),
        ),
      );
}

/// The way back to today, there only while another day is open.
class _TodayButton extends StatelessWidget {
  const _TodayButton({required this.back, required this.shown, required this.onPress});

  final bool back;
  final bool shown;
  final VoidCallback onPress;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
        duration: Motion.of(context, Motion.base),
        switchInCurve: Motion.ease,
        switchOutCurve: Curves.easeIn,
        transitionBuilder: (child, animation) => FadeTransition(opacity: animation, child: ScaleTransition(scale: Tween(begin: 0.85, end: 1.0).animate(animation), child: child)),
        child: shown
            ? BarButton(icon: back ? FLucideIcons.arrowLeft : FLucideIcons.arrowRight, label: AppLocalizations.of(context)!.homeToday, onPress: onPress)
            : const SizedBox.shrink(),
      );
}
