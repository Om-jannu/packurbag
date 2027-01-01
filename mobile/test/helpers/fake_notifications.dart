import 'package:packurbag/services/notification_service.dart';

/// Records payment request notices instead of showing them.
class RecordingNotifications extends NotificationService {
  RecordingNotifications() : super(supported: false);

  final notices = <({String requestId, String title, String body})>[];
  var cancelAllCalls = 0;

  @override
  Future<bool> showSplitRequestNotice({
    required String requestId,
    required String title,
    required String body,
  }) async {
    notices.add((requestId: requestId, title: title, body: body));
    return true;
  }

  @override
  Future<void> cancelAllSplitRequestNotices() async {
    cancelAllCalls++;
  }
}
