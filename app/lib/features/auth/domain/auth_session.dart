class AuthSession {
  const AuthSession({
    required this.userId,
    required this.token,
    required this.username,
    this.fullName,
    this.email,
    this.phoneNumber,
    this.photoUrl,
  });

  final int userId;
  final String token;
  final String username;
  final String? fullName;
  final String? email;
  final String? phoneNumber;
  final String? photoUrl;

  factory AuthSession.fromJson(Map<String, dynamic> json) {
    return AuthSession(
      userId: (json['UserID'] as num).toInt(),
      token: json['Token'] as String,
      username: json['Username'] as String,
      fullName: json['FullName'] as String?,
      email: json['Email'] as String?,
      phoneNumber: json['PhoneNumber'] as String?,
      photoUrl: json['PhotoURL'] as String?,
    );
  }
}
