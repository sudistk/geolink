import 'package:flutter/material.dart';

String normalizeString(dynamic v) {
  if (v == null) return '';
  try {
    return v.toString().trim().toLowerCase();
  } catch (_) {
    return '';
  }
}

String usernameInitials(String username) {
  if (username.isEmpty) return '';
  final parts = username.split(RegExp(r'\s+'))..removeWhere((p) => p.isEmpty);
  if (parts.isEmpty) return '';
  if (parts.length == 1) {
    final s = parts.first;
    return s.length >= 2 ? s.substring(0, 2).toUpperCase() : s.substring(0, 1).toUpperCase();
  }
  final a = parts.first[0];
  final b = parts.last[0];
  return (a + b).toUpperCase();
}

String formatBytesAuto(dynamic value) {
  if (value == null) return '0 B';
  num bytes;
  if (value is num) bytes = value;
  else if (value is String) bytes = num.tryParse(value) ?? 0;
  else {
    try {
      bytes = value as num;
    } catch (_) {
      bytes = 0;
    }
  }
  if (bytes < 1024) return '${bytes.toStringAsFixed(0)} B';
  final kb = bytes / 1024;
  if (kb < 1024) return '${kb.toStringAsFixed(2)} KB';
  final mb = kb / 1024;
  if (mb < 1024) return '${mb.toStringAsFixed(2)} MB';
  final gb = mb / 1024;
  return '${gb.toStringAsFixed(2)} GB';
}

String formatDateTimeShort(dynamic value) {
  if (value == null) return 'Unknown';
  DateTime? dt;
  if (value is DateTime) dt = value;
  else if (value is String) dt = DateTime.tryParse(value);
  if (dt == null) return 'Unknown';
  final l = dt.toLocal();
  final dd = l.day.toString().padLeft(2, '0');
  final mm = l.month.toString().padLeft(2, '0');
  final yyyy = l.year.toString().padLeft(4, '0');
  final hh = l.hour.toString().padLeft(2, '0');
  final min = l.minute.toString().padLeft(2, '0');
  return '$dd-$mm-$yyyy $hh:$min';
}

String formatExpiration(dynamic expiresAt) {
  if (expiresAt == null) return 'No expiration';
  DateTime? dt;
  if (expiresAt is DateTime) dt = expiresAt;
  else if (expiresAt is String) dt = DateTime.tryParse(expiresAt);
  if (dt == null) return 'No expiration';
  final local = dt.toLocal();
  final dd = local.day.toString().padLeft(2, '0');
  final mm = local.month.toString().padLeft(2, '0');
  final yyyy = local.year.toString().padLeft(4, '0');
  final hh = local.hour.toString().padLeft(2, '0');
  final min = local.minute.toString().padLeft(2, '0');
  return '$dd-$mm-$yyyy $hh:$min';
}

bool isUserExpired(dynamic expiresAt) {
  if (expiresAt == null) return false;
  DateTime? dt;
  if (expiresAt is DateTime) dt = expiresAt;
  else if (expiresAt is String) dt = DateTime.tryParse(expiresAt);
  if (dt == null) return false;
  return dt.toUtc().isBefore(DateTime.now().toUtc());
}

bool isUserOnline(Map<String, dynamic> user, List<Map<String, dynamic>> online) {
  if (online.isEmpty) return false;
  final userId = user['id'];
  final username = normalizeString(user['username']);
  for (final o in online) {
    try {
      final oUserId = o['user_id'];
      final oUsername = normalizeString(o['username']);
      if (oUserId != null && userId != null && oUserId == userId) return true;
      if (oUsername.isNotEmpty && username.isNotEmpty && oUsername == username) return true;
      final userEmail = normalizeString(user['email']);
      final oEmail = normalizeString(o['email']);
      if (oEmail.isNotEmpty && userEmail.isNotEmpty && oEmail == userEmail) return true;
    } catch (_) {}
  }
  return false;
}

Color? statusColorForUser(BuildContext context, Map<String, dynamic> user, List<Map<String, dynamic>> online) {
  final cs = Theme.of(context).colorScheme;
  if (isUserExpired(user['expires_at'])) return cs.error;
  if (isUserOnline(user, online)) return cs.primary;
  return const Color(0xFFFFC107);
}

// New helper: find a matching user for a given online session entry.
// Returns the matched user map or null if no match is found.
Map<String, dynamic>? matchUserForOnline(Map<String, dynamic> o, List<Map<String, dynamic>> users) {
  if (users.isEmpty) return null;
  try {
    final uid = o['user_id'];
    if (uid != null) {
      final m = users.firstWhere((u) => u['id'] == uid, orElse: () => <String, dynamic>{});
      if (m.isNotEmpty) return m;
    }

    final unameNorm = normalizeString(o['username']);
    if (unameNorm.isNotEmpty) {
      final m = users.firstWhere((u) => normalizeString(u['username']) == unameNorm, orElse: () => <String, dynamic>{});
      if (m.isNotEmpty) return m;
    }

    final emailNorm = normalizeString(o['email']);
    if (emailNorm.isNotEmpty) {
      final m = users.firstWhere((u) => normalizeString(u['email']) == emailNorm, orElse: () => <String, dynamic>{});
      if (m.isNotEmpty) return m;
    }
  } catch (_) {}
  return null;
}
