import 'package:flutter_test/flutter_test.dart';
import 'package:scglow/ui/format.dart';

void main() {
  test('formatCompact: as-is below 1000, one decimal K and M, dash for null', () {
    expect(formatCompact(null), '—');
    expect(formatCompact(0), '0');
    expect(formatCompact(793), '793');
    expect(formatCompact(1000), '1.0K');
    expect(formatCompact(12300), '12.3K');
    expect(formatCompact(139000), '139.0K');
    expect(formatCompact(999999), '1.0M');
    expect(formatCompact(1200000), '1.2M');
    expect(formatCompact(9900000), '9.9M');
  });
}
