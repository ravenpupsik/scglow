String formatDuration(Duration d) {
  final total = d.inSeconds < 0 ? 0 : d.inSeconds;
  final h = total ~/ 3600;
  final m = (total % 3600) ~/ 60;
  final s = (total % 60).toString().padLeft(2, '0');
  return h > 0 ? '$h:${m.toString().padLeft(2, '0')}:$s' : '$m:$s';
}

String formatMs(int ms) => formatDuration(Duration(milliseconds: ms));

String formatCommentTime(int? ms) => ms == null ? '—' : formatMs(ms);

// Null is hidden or missing. Below 1000 the number is shown as-is, including 0.
// Thousands and millions use one decimal, a comma separator, and no trailing «,0».
String formatCount(int? n) {
  if (n == null) return '—';
  if (n < 1000) return '$n';
  if (n < 1000000) {
    final parts = _oneDecimal(n, 1000);
    if (parts.$1 >= 1000) return _count(1, 0, 'млн');
    return _count(parts.$1, parts.$2, 'тыс.');
  }
  final parts = _oneDecimal(n, 1000000);
  return _count(parts.$1, parts.$2, 'млн');
}

(int, int) _oneDecimal(int n, int unit) {
  var whole = n ~/ unit;
  var tenth = (n % unit * 10 + unit ~/ 2) ~/ unit;
  if (tenth >= 10) {
    whole += 1;
    tenth = 0;
  }
  return (whole, tenth);
}

String _count(int whole, int tenth, String unit) =>
    tenth == 0 ? '$whole $unit' : '$whole,$tenth $unit';

// Null is hidden or missing. From 1000 one decimal, English compact: 12.3K, 1.2M.
String formatCompact(int? n) {
  if (n == null) return '—';
  if (n < 1000) return '$n';
  if (n < 999950) {
    final t = (n * 10 + 500) ~/ 1000;
    return '${t ~/ 10}.${t % 10}K';
  }
  final t = (n * 10 + 500000) ~/ 1000000;
  return '${t ~/ 10}.${t % 10}M';
}
