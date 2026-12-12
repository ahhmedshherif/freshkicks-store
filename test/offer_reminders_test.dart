import 'package:flutter_test/flutter_test.dart';
import 'package:freshkicks_store/offer_reminders.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

void main() {
  test(
    'offer reminders use Cairo wall time before and after the selected hour',
    () {
      tzdata.initializeTimeZones();
      final cairo = tz.getLocation('Africa/Cairo');
      final afternoon = tz.TZDateTime(cairo, 2026, 12, 12, 15);
      expect(
        nextOfferTime(afternoon, 13),
        tz.TZDateTime(cairo, 2026, 12, 13, 13),
      );
      expect(
        nextOfferTime(afternoon, 20),
        tz.TZDateTime(cairo, 2026, 12, 12, 20),
      );
    },
  );

  test('Cairo wall time is preserved when daylight saving starts', () {
    tzdata.initializeTimeZones();
    final cairo = tz.getLocation('Africa/Cairo');
    final before = tz.TZDateTime(cairo, 2026, 4, 23, 20);
    final next = nextOfferTime(before, 20);
    expect(next.hour, 20);
    expect(next.difference(before), const Duration(hours: 23));
  });
}
