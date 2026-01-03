import 'package:flutter_test/flutter_test.dart';
import 'package:geolink/screens/user_helpers.dart';

void main() {
  test('formatBytesAuto formats common sizes', () {
    expect(formatBytesAuto(0), '0 B');
    expect(formatBytesAuto(1023), '1023 B');
    expect(formatBytesAuto(1024), '1.00 KB');
    expect(formatBytesAuto(1024 * 1024), '1.00 MB');
  });
}
