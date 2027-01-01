import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/utils/chat_poll_controller.dart';

// testWidgets runs inside fake time, so tester.pump(duration) moves the
// controller's timers forward without the test actually waiting.
void main() {
  testWidgets('quiet polls wait 4, 8, 15, 60 and then 60 seconds', (tester) async {
    var now = 0;
    final calls = <int>[];
    final controller = ChatPollController(poll: () async {
      calls.add(now);
      return false;
    })
      ..start();
    for (var s = 1; s <= 4 + 8 + 15 + 60 + 60; s++) {
      now = s;
      await tester.pump(const Duration(seconds: 1));
    }
    expect(calls, [4, 12, 27, 87, 147]);
    controller.dispose();
  });

  testWidgets('a poll with new messages goes back to 4 seconds', (tester) async {
    var now = 0;
    final calls = <int>[];
    // Quiet, quiet, then new messages, then quiet again.
    final answers = [false, false, true, false];
    final controller = ChatPollController(poll: () async {
      calls.add(now);
      return answers[calls.length - 1];
    })
      ..start();
    for (var s = 1; s <= 4 + 8 + 15 + 4; s++) {
      now = s;
      await tester.pump(const Duration(seconds: 1));
    }
    expect(calls, [4, 12, 27, 31]);
    controller.dispose();
  });

  testWidgets('reset after a send goes back to 4 seconds', (tester) async {
    var now = 0;
    final calls = <int>[];
    final controller = ChatPollController(poll: () async {
      calls.add(now);
      return false;
    })
      ..start();
    for (var s = 1; s <= 12; s++) {
      now = s;
      await tester.pump(const Duration(seconds: 1));
    }
    // The next quiet wait would be 15 s; a reset makes it 4 s from now.
    controller.reset();
    for (var s = 13; s <= 16; s++) {
      now = s;
      await tester.pump(const Duration(seconds: 1));
    }
    expect(calls, [4, 12, 16]);
    controller.dispose();
  });

  testWidgets('a poll slower than the wait never overlaps the next one', (tester) async {
    var running = 0;
    var maxRunning = 0;
    var polls = 0;
    final controller = ChatPollController(poll: () async {
      polls++;
      running++;
      if (running > maxRunning) maxRunning = running;
      await Future<void>.delayed(const Duration(seconds: 20));
      running--;
      return true;
    })
      ..start();
    for (var s = 1; s <= 120; s++) {
      await tester.pump(const Duration(seconds: 1));
      // Calls that arrive mid-poll must not start a second one.
      if (s == 10) controller.resume();
      if (s == 11) controller.reset();
    }
    expect(maxRunning, 1);
    // Each round is the 20 s poll plus a 4 s wait: polls start at 4, 28,
    // 52, 76 and 100 s.
    expect(polls, 5);
    controller.dispose();
    await tester.pump(const Duration(seconds: 30));
  });

  testWidgets('no polls while paused; resume polls straight away', (tester) async {
    var polls = 0;
    final controller = ChatPollController(poll: () async {
      polls++;
      return false;
    })
      ..start();
    controller.pause();
    await tester.pump(const Duration(seconds: 60));
    expect(polls, 0);

    controller.resume();
    await tester.pump();
    expect(polls, 1);
    // And carries on polling afterwards; that poll was quiet, so the next
    // wait is the second step.
    await tester.pump(const Duration(seconds: 7));
    expect(polls, 1);
    await tester.pump(const Duration(seconds: 1));
    expect(polls, 2);
    controller.dispose();
  });

  testWidgets('resume while not paused neither polls nor resets the wait', (tester) async {
    var polls = 0;
    final controller = ChatPollController(poll: () async {
      polls++;
      return false;
    })
      ..start();
    await tester.pump(const Duration(seconds: 4));
    expect(polls, 1);

    // E.g. Android's "resumed" after the notification shade was pulled down.
    controller.resume();
    await tester.pump();
    expect(polls, 1);
    // Still on the 8 s wait that followed the quiet poll.
    await tester.pump(const Duration(seconds: 7));
    expect(polls, 1);
    await tester.pump(const Duration(seconds: 1));
    expect(polls, 2);
    controller.dispose();
  });

  testWidgets('skipped polls keep the shortest wait', (tester) async {
    var now = 0;
    final calls = <int>[];
    // Skipped three times (a slow first load), then quiet.
    final answers = <bool?>[null, null, null, false, false];
    final controller = ChatPollController(poll: () async {
      calls.add(now);
      return answers[calls.length - 1];
    })
      ..start();
    for (var s = 1; s <= 4 * 4 + 8; s++) {
      now = s;
      await tester.pump(const Duration(seconds: 1));
    }
    expect(calls, [4, 8, 12, 16, 24]);
    controller.dispose();
  });

  testWidgets('nothing fires after dispose', (tester) async {
    var polls = 0;
    final controller = ChatPollController(poll: () async {
      polls++;
      return false;
    })
      ..start();
    controller.dispose();
    controller.resume();
    controller.reset();
    await tester.pump(const Duration(seconds: 120));
    expect(polls, 0);
  });

  test('the waits are 4, 8, 15 and 60 seconds', () {
    expect(chatPollDelays, const [
      Duration(seconds: 4),
      Duration(seconds: 8),
      Duration(seconds: 15),
      Duration(seconds: 60),
    ]);
  });
}
