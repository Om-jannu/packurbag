import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// JVM-free checks of the Android widget resources and providers (read as text).
const _main = 'android/app/src/main';

String _read(String path) => File('$_main/$path').readAsStringSync();
bool _exists(String path) => File('$_main/$path').existsSync();

void main() {
  for (final w in ['trip', 'sos']) {
    group('$w widget', () {
      final info = _read('res/xml/${w}_widget_info.xml');

      test('is resizable, has sizes, picker previews and a description', () {
        expect(info, contains('android:resizeMode="horizontal|vertical"'));
        for (final attr in [
          'minWidth', 'minHeight', 'minResizeWidth', 'minResizeHeight',
          'maxResizeWidth', 'maxResizeHeight', 'targetCellWidth',
          'targetCellHeight', 'previewLayout', 'previewImage', 'description',
        ]) {
          expect(info, contains('android:$attr='), reason: attr);
        }
        expect(_exists('res/layout/${w}_widget_preview.xml'), isTrue);
        expect(_exists('res/drawable-nodpi/${w}_widget_preview.png'), isTrue);
        expect(_exists('res/layout/${w}_widget_compact.xml'), isTrue);
      });

      test('has a rounded background with the system radius on Android 12+', () {
        expect(_read('res/drawable/${w == 'trip' ? 'widget' : 'sos_widget'}_bg.xml'),
            contains('<corners android:radius="24dp"'));
        expect(_read('res/drawable-v31/${w == 'trip' ? 'widget' : 'sos_widget'}_bg.xml'),
            contains('@android:dimen/system_app_widget_background_radius'));
      });
    });
  }

  test('the two widgets have different labels and descriptions', () {
    final strings = _read('res/values/strings.xml');
    String v(String name) =>
        RegExp('name="$name">([^<]*)<').firstMatch(strings)!.group(1)!;
    expect(v('trip_widget_label'), isNot(v('sos_widget_label')));
    expect(v('trip_widget_description'), isNot(v('sos_widget_description')));
    expect(v('sos_widget_description'), contains('slide to cancel'));
    expect(v('sos_widget_caption'), 'Opens SOS, slide to cancel');
    final manifest = _read('AndroidManifest.xml');
    expect(manifest, contains('android:label="@string/trip_widget_label"'));
    expect(manifest, contains('android:label="@string/sos_widget_label"'));
  });

  test('dark mode colours exist for the widget backgrounds', () {
    final night = _read('res/values-night/colors.xml');
    for (final c in ['widget_bg', 'widget_sos_bg', 'widget_sos_badge']) {
      expect(night, contains('name="$c"'));
    }
  });

  test('tap targets are at least 48dp and buttons are described', () {
    final large = _read('res/layout/trip_widget_large.xml');
    final compact = _read('res/layout/trip_widget_compact.xml');
    expect(large, contains('android:layout_height="48dp"'));
    expect(compact, contains('android:layout_width="48dp"'));
    expect(large, contains('contentDescription="@string/trip_widget_add_expense"'));
    expect(compact, contains('contentDescription="@string/trip_widget_add_expense"'));
    expect(_read('res/layout/sos_widget_large.xml'), contains('sos_widget_content_description'));
    expect(_read('res/layout/sos_widget_compact.xml'), contains('sos_widget_content_description'));
  });

  test('providers use immutable PendingIntents and never place calls', () {
    for (final f in ['TripWidgetProvider', 'SosWidgetProvider']) {
      final src = _read('kotlin/com/packurbag/app/$f.kt');
      expect(src, contains('PendingIntent.FLAG_IMMUTABLE'));
      expect(src, isNot(contains('FLAG_MUTABLE')));
      expect(src, isNot(contains('ACTION_CALL')));
      expect(src, isNot(contains('ACTION_DIAL')));
      expect(src, isNot(contains('SmsManager')));
      expect(src, contains('RemoteViews('));
    }
    final manifest = _read('AndroidManifest.xml');
    expect(RegExp(r'\.SosWidgetProvider"\s+android:exported="true"').hasMatch(manifest), isTrue);
    expect(RegExp(r'\.TripWidgetProvider"\s+android:exported="true"').hasMatch(manifest), isTrue);
  });

  test('the widget stores only the title, two day numbers and the signed-in flag', () {
    final src = _read('kotlin/com/packurbag/app/TripWidgetProvider.kt');
    final keys = RegExp(r'const val KEY_\w+ = "(\w+)"').allMatches(src).map((m) => m.group(1)).toSet();
    expect(keys, {'title', 'startEpochDay', 'endEpochDay', 'signedIn'});
  });
}
