/// A traveler the signed-in user has blocked (GET /users/blocks). A plain
/// class, so no generated code is needed.
class BlockedTraveler {
  const BlockedTraveler({required this.userId, required this.username});

  final String userId;
  final String username;

  factory BlockedTraveler.fromJson(Map<String, dynamic> json) => BlockedTraveler(
        userId: json['userId'] as String,
        username: json['username'] as String? ?? '',
      );
}
