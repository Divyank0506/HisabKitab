import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/supabase_config.dart';
import '../domain/auth_session.dart';

final authSessionProvider =
    StateNotifierProvider<AuthSessionNotifier, AuthSession?>((ref) {
  return AuthSessionNotifier();
});

class AuthSessionNotifier extends StateNotifier<AuthSession?> {
  AuthSessionNotifier() : super(null);

  static const _kRememberMe = 'auth_remember_me';
  static const _kUserId = 'auth_user_id';
  static const _kToken = 'auth_token';
  static const _kUsername = 'auth_username';
  static const _kFullName = 'auth_full_name';
  static const _kEmail = 'auth_email';
  static const _kPhone = 'auth_phone';
  static const _kPhoto = 'auth_photo';

  SupabaseClient? get _client =>
      SupabaseConfig.isConfigured ? Supabase.instance.client : null;

  Future<void> restoreSession() async {
    final prefs = await SharedPreferences.getInstance();
    final remember = prefs.getBool(_kRememberMe) ?? false;
    if (!remember) return;

    final userId = prefs.getInt(_kUserId);
    final token = prefs.getString(_kToken);
    final username = prefs.getString(_kUsername);
    if (userId == null || token == null || username == null) return;

    state = AuthSession(
      userId: userId,
      token: token,
      username: username,
      fullName: prefs.getString(_kFullName),
      email: prefs.getString(_kEmail),
      phoneNumber: prefs.getString(_kPhone),
      photoUrl: prefs.getString(_kPhoto),
    );
  }

  Future<void> _persistSession(AuthSession session, bool rememberMe) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kRememberMe, rememberMe);
    if (rememberMe) {
      await prefs.setInt(_kUserId, session.userId);
      await prefs.setString(_kToken, session.token);
      await prefs.setString(_kUsername, session.username);
      if (session.fullName != null) {
        await prefs.setString(_kFullName, session.fullName!);
      } else {
        await prefs.remove(_kFullName);
      }
      if (session.email != null) {
        await prefs.setString(_kEmail, session.email!);
      } else {
        await prefs.remove(_kEmail);
      }
      if (session.phoneNumber != null) {
        await prefs.setString(_kPhone, session.phoneNumber!);
      } else {
        await prefs.remove(_kPhone);
      }
      if (session.photoUrl != null) {
        await prefs.setString(_kPhoto, session.photoUrl!);
      } else {
        await prefs.remove(_kPhoto);
      }
    } else {
      await _clearPrefs(prefs);
    }
  }

  Future<void> _clearPrefs(SharedPreferences prefs) async {
    await prefs.remove(_kUserId);
    await prefs.remove(_kToken);
    await prefs.remove(_kUsername);
    await prefs.remove(_kFullName);
    await prefs.remove(_kEmail);
    await prefs.remove(_kPhone);
    await prefs.remove(_kPhoto);
  }

  Future<void> login({
    required String username,
    required String password,
    bool rememberMe = true,
  }) async {
    final trimmedUser = username.trim();
    if (trimmedUser.isEmpty || password.isEmpty) {
      throw ArgumentError('Username and password are required.');
    }

    if (SupabaseConfig.demoMode) {
      final session = AuthSession(
        userId: 1,
        token: 'demo-token',
        username: trimmedUser,
        fullName: trimmedUser,
      );
      state = session;
      await _persistSession(session, rememberMe);
      return;
    }

    final client = _client;
    if (client == null) {
      throw StateError('Supabase is not configured.');
    }

    final result = await client.rpc<List<dynamic>>(
      'PR_SEC_User_Login',
      params: {
        'p_username': trimmedUser,
        'p_password': password,
      },
    );

    if (result.isEmpty) {
      throw StateError('Invalid username or password.');
    }

    final session = AuthSession.fromJson(result.first as Map<String, dynamic>);
    state = session;
    await _persistSession(session, rememberMe);
  }

  Future<void> register({
    required String username,
    required String password,
    String? fullName,
    String? email,
    String? phoneNumber,
    String? photoUrl,
    bool rememberMe = true,
  }) async {
    final trimmedUser = username.trim();
    if (trimmedUser.length < 3 || password.length < 6) {
      throw ArgumentError(
        'Username must be 3+ chars and password 6+ chars.',
      );
    }

    if (SupabaseConfig.demoMode) {
      final session = AuthSession(
        userId: 1,
        token: 'demo-token',
        username: trimmedUser,
        fullName: fullName?.trim().isNotEmpty == true
            ? fullName!.trim()
            : trimmedUser,
        email: email?.trim().isEmpty == true ? null : email?.trim(),
        phoneNumber:
            phoneNumber?.trim().isEmpty == true ? null : phoneNumber?.trim(),
        photoUrl: photoUrl?.trim().isEmpty == true ? null : photoUrl?.trim(),
      );
      state = session;
      await _persistSession(session, rememberMe);
      return;
    }

    final client = _client;
    if (client == null) {
      throw StateError('Supabase is not configured.');
    }

    await client.rpc<int>(
      'PR_SEC_User_Insert',
      params: {
        'p_username': trimmedUser,
        'p_password': password,
        'p_fullname': fullName?.trim(),
        'p_email': email?.trim(),
        'p_phonenumber': phoneNumber?.trim(),
        'p_photourl': photoUrl?.trim(),
      },
    );

    await login(
      username: trimmedUser,
      password: password,
      rememberMe: rememberMe,
    );
  }

  /// Normalizes common share links (e.g. Google Drive) to a direct image URL.
  static String? normalizePhotoUrl(String? raw) {
    final trimmed = raw?.trim() ?? '';
    if (trimmed.isEmpty) return null;
    final gdriveFile =
        RegExp(r'drive\.google\.com/file/d/([^/]+)').firstMatch(trimmed);
    if (gdriveFile != null) {
      return 'https://drive.google.com/uc?export=view&id=${gdriveFile.group(1)}';
    }
    final gdriveOpen =
        RegExp(r'drive\.google\.com/open\?id=([^&]+)').firstMatch(trimmed);
    if (gdriveOpen != null) {
      return 'https://drive.google.com/uc?export=view&id=${gdriveOpen.group(1)}';
    }
    return trimmed;
  }

  Future<void> updateProfile({
    String? fullName,
    String? email,
    String? phoneNumber,
    String? photoUrl,
  }) async {
    final current = state;
    if (current == null) throw StateError('Not signed in.');

    final cleanFullName = fullName?.trim().isNotEmpty == true
        ? fullName!.trim()
        : current.fullName;
    final cleanEmail = email?.trim() ?? '';
    final cleanPhone = phoneNumber?.trim() ?? '';
    final normalizedPhoto = normalizePhotoUrl(photoUrl);

    if (!SupabaseConfig.demoMode) {
      final client = _client;
      if (client == null) throw StateError('Supabase is not configured.');
      await client.rpc<bool>(
        'PR_SEC_User_Update',
        params: {
          'p_token': current.token,
          'p_fullname': cleanFullName,
          'p_email': cleanEmail,
          'p_phonenumber': cleanPhone,
          'p_photourl': normalizedPhoto ?? '',
        },
      );
    }

    final updated = AuthSession(
      userId: current.userId,
      token: current.token,
      username: current.username,
      fullName: cleanFullName,
      email: cleanEmail.isEmpty ? null : cleanEmail,
      phoneNumber: cleanPhone.isEmpty ? null : cleanPhone,
      photoUrl: normalizedPhoto,
    );
    state = updated;

    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_kRememberMe) == true) {
      await _persistSession(updated, true);
    }
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final current = state;
    if (current == null) throw StateError('Not signed in.');
    if (SupabaseConfig.demoMode) return;

    final client = _client;
    if (client == null) throw StateError('Supabase is not configured.');
    await client.rpc<bool>(
      'PR_SEC_User_ChangePassword',
      params: {
        'p_token': current.token,
        'p_currentpassword': currentPassword,
        'p_newpassword': newPassword,
      },
    );
  }

  Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kRememberMe, false);
    await _clearPrefs(prefs);

    if (SupabaseConfig.demoMode) {
      state = null;
      return;
    }

    final client = _client;
    final current = state;
    if (client != null && current != null) {
      try {
        await client.rpc<bool>(
          'PR_SEC_User_Logout',
          params: {'p_token': current.token},
        );
      } catch (_) {
        // Clear local session even if server call fails.
      }
    }
    state = null;
  }
}
