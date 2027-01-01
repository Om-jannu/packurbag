import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:packurbag/models/shared_itinerary.dart';
import 'package:packurbag/theme/app_theme.dart';
import 'package:packurbag/widgets/itinerary_card_bubble.dart';

void main() {
  testWidgets('shows the title, destination, dates and activity count', (tester) async {
    var opened = 0;
    final shared = SharedItinerary.tryParse({
      'v': 1,
      'title': 'Goa Escape',
      'destination': 'Goa',
      'startDate': '2026-12-01',
      'endDate': '2026-12-05',
      'items': [
        {'text': 'Beach', 'date': '2026-12-02'},
        {'text': 'Fort', 'date': '2026-12-03'},
      ],
    })!;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: ItineraryCardBubble(itinerary: shared, isMe: false, onView: () => opened++),
        ),
      ),
    );
    expect(find.text('Goa Escape'), findsOneWidget);
    expect(find.text('Goa · 1 Dec – 5 Dec 2026'), findsOneWidget);
    expect(find.text('2 activities'), findsOneWidget);
    await tester.tap(find.text('View'));
    expect(opened, 1);
  });
}
