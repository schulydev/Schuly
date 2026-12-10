/// "08:05": a clock time as two digits each, the way the server and the timeline write it.
String formatClock(int hour, int minute) => '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

/// The clock time of [d] as [formatClock] writes it.
String formatHm(DateTime d) => formatClock(d.hour, d.minute);
