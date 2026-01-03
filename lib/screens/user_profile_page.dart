import 'package:flutter/material.dart';
import 'package:geolink/screens/user_helpers.dart';
import 'package:geolink/widgets/app_components.dart';
import 'package:geolink/utils/ovpn_download.dart';
import 'package:flutter/foundation.dart' show kIsWeb, kDebugMode;
import 'package:supabase_flutter/supabase_flutter.dart';

class UserProfilePage extends StatefulWidget {
  final Map<String, dynamic> user;
  final List<Map<String, dynamic>> sessions;
  final List<Map<String, dynamic>> usage;

  const UserProfilePage({
    super.key,
    required this.user,
    this.sessions = const [],
    this.usage = const [],
  });

  @override
  State<UserProfilePage> createState() => _UserProfilePageState();
}

class _UserProfilePageState extends State<UserProfilePage> {
  List<Map<String, dynamic>> _appUsers = [];
  bool _appUsersLoading = true;
  List<Map<String, dynamic>> _profiles = [];
  bool _profilesLoading = true;

  Map<String, dynamic>? _currentAppUser;
  bool _currentAppUserLoading = true;
  bool _renewing = false;
  bool _deleting = false;

  // Track in-flight toggle to avoid double taps
  bool _togglingActive = false;

  // Normalizes the "is_active" value from various shapes (bool, '1', 'true', 't', 'yes', etc.)
  bool _isActive() {
    final v = widget.user['is_active'];
    if (v == null) return false;
    if (v is bool) return v;
    final s = v.toString().trim().toLowerCase();
    return s == '1' || s == 'true' || s == 't' || s == 'yes';
  }

  @override
  void initState() {
    super.initState();
    _fetchAppUsers();
    _fetchProfiles();
    _loadCurrentAppUser();
  }

  /// Helper to extract data from Supabase responses in both JS/web and native shapes.
  dynamic _extractData(dynamic res) {
    if (res == null) return null;
    if (res is List) return res;
    try {
      final maybeList = List<dynamic>.from(res);
      return maybeList;
    } catch (_) {
      // fallthrough
    }
    try {
      final data = (res as dynamic).data;
      return data;
    } catch (_) {
      // fallthrough
    }
    if (res is Map && res.containsKey('data')) return res['data'];
    return res;
  }

  Future<void> _loadCurrentAppUser() async {
    try {
      final authUser = Supabase.instance.client.auth.currentUser;
      if (authUser == null) {
        setState(() {
          _currentAppUser = null;
          _currentAppUserLoading = false;
        });
        return;
      }

      final userId = authUser.id;
      final email = (authUser.email ?? '').toLowerCase();

      final res = await Supabase.instance.client
          .from('app_users')
          .select('*')
          .or('auth_user_id.eq.$userId,email.eq.$email')
          .limit(1);

      final dataRaw = _extractData(res);
      final user = (dataRaw is List && dataRaw.isNotEmpty)
          ? (dataRaw.first as Map).cast<String, dynamic>()
          : null;

      if (!mounted) return;
      setState(() {
        _currentAppUser = user;
        _currentAppUserLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _currentAppUser = null;
        _currentAppUserLoading = false;
      });
    }
  }

  double _asDouble(dynamic v) {
    if (v == null) return 0;
    if (v is num) return v.toDouble();
    return double.tryParse(v.toString()) ?? 0;
  }

  int _asInt(dynamic v) {
    if (v == null) return 0;
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.tryParse(v.toString()) ?? 0;
  }

  DateTime? _parseDateTime(dynamic v) {
    if (v == null) return null;
    if (v is DateTime) return v;
    final s = v.toString().trim();
    if (s.isEmpty) return null;
    try {
      return DateTime.parse(s);
    } catch (_) {
      return null;
    }
  }

  Map<String, dynamic>? _getSelectedProfile() {
    if (_profilesLoading) return null;
    final profileId = widget.user['profile_id'];
    if (profileId == null) return null;
    final profileIdStr = profileId.toString().trim().toLowerCase();
    for (final p in _profiles) {
      final pid = p['id']?.toString().trim().toLowerCase();
      if (pid != null && pid == profileIdStr) return p;
    }
    return null;
  }

  double _readProfilePrice(Map<String, dynamic> profile) {
    const keys = [
      'price',
      'amount',
      'cost',
      'plan_price',
      'profile_price',
      'monthly_price',
      'renew_price',
    ];
    for (final k in keys) {
      if (profile.containsKey(k) && profile[k] != null)
        return _asDouble(profile[k]);
    }
    return 0;
  }

  int _readProfileValidityDays(Map<String, dynamic> profile) {
    const keys = [
      'validity_days',
      'valid_days',
      'duration_days',
      'days',
      'validity',
    ];
    for (final k in keys) {
      if (profile.containsKey(k) && profile[k] != null)
        return _asInt(profile[k]);
    }
    return 0;
  }

  ({String key, dynamic value})? _appUserPrimaryKey(
    Map<String, dynamic> appUser,
  ) {
    if (appUser['uuid'] != null) return (key: 'uuid', value: appUser['uuid']);
    if (appUser['id'] != null) return (key: 'id', value: appUser['id']);
    if (appUser['auth_user_id'] != null)
      return (key: 'auth_user_id', value: appUser['auth_user_id']);
    if (appUser['email'] != null)
      return (key: 'email', value: appUser['email']);
    return null;
  }

  Future<void> _renewUser(BuildContext context) async {
    if (_renewing) return;
    final vpnUserId = widget.user['id']?.toString();
    if (vpnUserId == null || vpnUserId.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('VPN user ID not found.')));
      return;
    }

    final profile = _getSelectedProfile();
    if (profile == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Cannot renew: profile not loaded or missing.'),
        ),
      );
      return;
    }

    final price = _readProfilePrice(profile);
    final validityDays = _readProfileValidityDays(profile);
    if (price <= 0 || validityDays <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Cannot renew: profile price/validity days not configured.',
          ),
        ),
      );
      return;
    }

    if (_currentAppUserLoading) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Loading your wallet...')));
      return;
    }
    if (_currentAppUser == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Cannot renew: app user profile not found.'),
        ),
      );
      return;
    }

    final wallet = _asDouble(_currentAppUser!['wallet_balance']);
    final nowUtc = DateTime.now().toUtc();
    final currentExpiry = _parseDateTime(widget.user['expires_at'])?.toUtc();
    final base = (currentExpiry != null && currentExpiry.isAfter(nowUtc))
        ? currentExpiry
        : nowUtc;
    final newExpiry = base.add(Duration(days: validityDays));

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Renew user'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Price: $price'),
            Text('Validity: $validityDays days'),
            Text('Wallet balance: $wallet'),
            const SizedBox(height: 8),
            Text('New expiry: ${formatDateTimeShort(newExpiry)}'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Renew'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    if (wallet < price) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Insufficient wallet balance.')),
      );
      return;
    }

    final pk = _appUserPrimaryKey(_currentAppUser!);
    if (pk == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Cannot renew: app user primary key missing.'),
        ),
      );
      return;
    }

    setState(() {
      _renewing = true;
    });
    try {
      final newBalance = wallet - price;

      // Debit wallet first with a guard to reduce race conditions.
      final walletRes = await Supabase.instance.client
          .from('app_users')
          .update({'wallet_balance': newBalance})
          .eq(pk.key, pk.value)
          .gte('wallet_balance', price)
          .select('wallet_balance');

      final walletData = _extractData(walletRes);
      if (walletData is List && walletData.isEmpty) {
        throw Exception('Insufficient wallet balance (race).');
      }

      // Extend expiry.
      await Supabase.instance.client
          .from('vpn_users')
          .update({'expires_at': newExpiry.toIso8601String()})
          .eq('id', vpnUserId);

      if (!mounted) return;
      setState(() {
        widget.user['expires_at'] = newExpiry.toIso8601String();
        _currentAppUser = {..._currentAppUser!, 'wallet_balance': newBalance};
      });

      // Best-effort: write activation/renewal report.
      try {
        final authUser = Supabase.instance.client.auth.currentUser;
        await Supabase.instance.client.from('vpn_activations').insert({
          'vpn_user_id': vpnUserId,
          'last_expiration': currentExpiry?.toIso8601String(),
          'new_expiration': newExpiry.toIso8601String(),
          'activation_date': DateTime.now().toUtc().toIso8601String(),
          'activation_price': price,
          'activated_by_auth_user_id': authUser?.id,
          'activated_by_app_user_uuid': _currentAppUser?['uuid'],
          'balance_before': wallet,
          'balance_after': newBalance,
        });
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Renewed, but failed to save activation report: $e',
              ),
            ),
          );
        }
      }

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Renewed successfully.')));
    } catch (e) {
      // Best-effort rollback if we already debited.
      try {
        final wallet = _asDouble(_currentAppUser?['wallet_balance']);
        final rollbackBalance = wallet + price;
        await Supabase.instance.client
            .from('app_users')
            .update({'wallet_balance': rollbackBalance})
            .eq(pk.key, pk.value);
        if (mounted) {
          setState(() {
            _currentAppUser = {
              ...?_currentAppUser,
              'wallet_balance': rollbackBalance,
            };
          });
        }
      } catch (_) {
        // ignore rollback failures
      }
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Renew failed: $e')));
      }
    } finally {
      if (mounted)
        setState(() {
          _renewing = false;
        });
    }
  }

  Future<void> _deleteExpiredUser(BuildContext context) async {
    if (_deleting) return;

    final vpnUserId = widget.user['id']?.toString();
    if (vpnUserId == null || vpnUserId.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('VPN user ID not found.')));
      return;
    }

    if (!isUserExpired(widget.user['expires_at'])) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Delete is allowed only for expired users.'),
        ),
      );
      return;
    }

    if (_currentAppUserLoading) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Loading your profile...')));
      return;
    }

    final username =
        (widget.user['username'] ?? widget.user['email'] ?? '(user)')
            .toString();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete user'),
        content: Text(
          'This will permanently delete "$username". This action cannot be undone.\n\nContinue?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() {
      _deleting = true;
    });
    try {
      // Fetch a fresh snapshot (best-effort) so the log contains full current DB details.
      Map<String, dynamic> snapshot = Map<String, dynamic>.from(widget.user);
      try {
        final res = await Supabase.instance.client
            .from('vpn_users')
            .select('*')
            .eq('id', vpnUserId)
            .limit(1);
        final dataRaw = _extractData(res);
        if (dataRaw is List && dataRaw.isNotEmpty) {
          snapshot = (dataRaw.first as Map).cast<String, dynamic>();
        }
      } catch (_) {
        // ignore snapshot refresh failures
      }

      final authUser = Supabase.instance.client.auth.currentUser;
      final deletionLog = {
        'vpn_user_id': vpnUserId,
        'deleted_at': DateTime.now().toUtc().toIso8601String(),
        'deleted_by_auth_user_id': authUser?.id,
        'deleted_by_app_user_uuid': _currentAppUser?['uuid'],
        'vpn_user_snapshot': snapshot,
      };

      // Insert log first; if this fails we do NOT delete.
      await Supabase.instance.client
          .from('vpn_user_deletions')
          .insert(deletionLog);

      // Delete dependent rows first (some deployments use RESTRICT FKs).
      // We try common FK column names and ignore "table/column not found" failures.
      Future<void> deleteChildRows(
        String table,
        List<String> possibleFkColumns,
      ) async {
        for (final col in possibleFkColumns) {
          try {
            await Supabase.instance.client
                .from(table)
                .delete()
                .eq(col, vpnUserId);
            return;
          } catch (_) {
            // try next column name
          }
        }
      }

      // Known child tables in this app/domain
      await deleteChildRows('vpn_usage_daily', ['user_id', 'vpn_user_id']);
      await deleteChildRows('vpn_sessions', ['user_id', 'vpn_user_id']);

      // Now delete.
      await Supabase.instance.client
          .from('vpn_users')
          .delete()
          .eq('id', vpnUserId);

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('User deleted successfully.')),
      );

      // Close profile page since the user no longer exists.
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Delete failed: $e')));
      }
    } finally {
      if (mounted)
        setState(() {
          _deleting = false;
        });
    }
  }

  Future<void> _fetchAppUsers() async {
    try {
      final response = await Supabase.instance.client
          .from('app_users')
          .select();
      setState(() {
        _appUsers = List<Map<String, dynamic>>.from(response as List);
        _appUsersLoading = false;
      });
    } catch (_) {
      setState(() {
        _appUsersLoading = false;
      });
    }
  }

  Future<void> _fetchProfiles() async {
    try {
      final response = await Supabase.instance.client
          .from('vpn_profiles')
          .select();
      setState(() {
        _profiles = List<Map<String, dynamic>>.from(response as List);
        _profilesLoading = false;
      });
    } catch (_) {
      setState(() {
        _profilesLoading = false;
      });
    }
  }

  String _getParentName() {
    final parentId = widget.user['parent_id'] ?? widget.user['parent'];
    if (parentId == null || _appUsersLoading)
      return parentId?.toString() ?? '(none)';
    final parent = _appUsers.firstWhere(
      (u) => u['uuid']?.toString() == parentId.toString(),
      orElse: () => {},
    );
    if (parent.isNotEmpty) {
      return parent['full_name']?.toString() ??
          parent['username']?.toString() ??
          parent['email']?.toString() ??
          parentId.toString();
    }
    return parentId.toString();
  }

  String _getProfileName() {
    if (_profilesLoading) return '(none)';
    final profileId = widget.user['profile_id'];
    if (profileId == null) return '(none)';
    final profileIdStr = profileId.toString().trim().toLowerCase();
    for (final p in _profiles) {
      final pid = p['id']?.toString().trim().toLowerCase();
      // Debug: print both values for troubleshooting
      // ignore: avoid_print
      if (kDebugMode) {
        print('Comparing profileId: $profileIdStr to profile id: $pid');
      }
      if (pid != null && pid == profileIdStr) {
        return p['name']?.toString() ?? '(none)';
      }
    }
    return '(none)';
  }

  // Helper: try many common field names to decide whether a row belongs to the current user
  bool _matchesUserRow(Map row) {
    try {
      final uid = widget.user['id']?.toString();
      final uname = (widget.user['username'] ?? '').toString().toLowerCase();
      final uemail = (widget.user['email'] ?? '').toString().toLowerCase();

      // Check common id fields
      final candidateIds = <String?>[
        row['user_id']?.toString(),
        row['userid']?.toString(),
        row['id']?.toString(),
        row['account_id']?.toString(),
      ];
      if (uid != null && uid.isNotEmpty) {
        for (final cid in candidateIds) {
          if (cid != null && cid == uid) return true;
        }
      }

      // Check username-like fields
      final candidateNames = <String?>[
        row['username']?.toString(),
        row['user']?.toString(),
        row['acct_username']?.toString(),
        row['account']?.toString(),
      ];
      for (final cn in candidateNames) {
        if (cn != null && cn.toLowerCase() == uname && uname.isNotEmpty)
          return true;
      }

      // Check email-like fields
      final candidateEmails = <String?>[
        row['email']?.toString(),
        row['user_email']?.toString(),
      ];
      for (final ce in candidateEmails) {
        if (ce != null && ce.toLowerCase() == uemail && uemail.isNotEmpty)
          return true;
      }
    } catch (_) {}
    return false;
  }

  List<Map<String, dynamic>> _filterSessions() {
    return widget.sessions.where((s) => _matchesUserRow(s)).toList();
  }

  List<Map<String, dynamic>> _filterUsage() {
    // Attempt to match usage entries using the same robust matching rules
    return widget.usage.where((u) => _matchesUserRow(u)).toList();
  }

  // Return a two-digit day string (DD) from various possible day formats.
  // Tries ISO parse first, then regex for day numbers, then falls back to taking up to 2 chars.
  String _dayAvatarText(dynamic dayVal) {
    try {
      if (dayVal == null) return '?';
      final s = dayVal.toString().trim();
      if (s.isEmpty) return '?';

      // Try ISO-like parse (e.g., 2023-07-15, 2025-10-17T12:00:00)
      try {
        final dt = DateTime.parse(s);
        return dt.day.toString().padLeft(2, '0');
      } catch (_) {}

      // Look for a 1-2 digit day anywhere (prefer last occurrence)
      final matches = RegExp(r'\d{1,2}').allMatches(s).toList();
      for (final m in matches.reversed) {
        final token = m.group(0);
        if (token == null) continue;
        final d = int.tryParse(token);
        if (d != null && d >= 1 && d <= 31) return d.toString().padLeft(2, '0');
      }

      // Fallback: take first two characters
      return (s.length >= 2 ? s.substring(0, 2) : s).toUpperCase();
    } catch (_) {
      return '?';
    }
  }

  // --- Action helpers for Info tab buttons ---
  Future<void> _changePassword(BuildContext context) async {
    final controller = TextEditingController();
    bool submitted = false;
    bool isLoading = false;
    String? errorText;
    bool passwordChanged = false;
    await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Change password'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: controller,
                obscureText: true,
                decoration: InputDecoration(
                  labelText: 'New password',
                  errorText: submitted && controller.text.isEmpty
                      ? 'Password cannot be empty'
                      : errorText,
                ),
                onChanged: (_) {
                  setState(() {
                    errorText = null;
                  });
                },
              ),
              if (isLoading)
                const Padding(
                  padding: EdgeInsets.only(top: 12.0),
                  child: CircularProgressIndicator(),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: isLoading
                  ? null
                  : () async {
                      setState(() {
                        submitted = true;
                      });
                      if (controller.text.isEmpty) return;
                      setState(() {
                        isLoading = true;
                      });
                      try {
                        final vpnUserId = widget.user['id']?.toString();
                        if (vpnUserId == null || vpnUserId.isEmpty) {
                          setState(() {
                            errorText = 'VPN user ID not found or invalid';
                            isLoading = false;
                          });
                          return;
                        }
                        await Supabase.instance.client
                            .from('vpn_users')
                            .update({'password_hash': controller.text})
                            .eq('id', vpnUserId);
                        setState(() {
                          passwordChanged = true;
                        });
                        Navigator.of(ctx).pop(true);
                      } catch (e) {
                        setState(() {
                          errorText = e.toString();
                          isLoading = false;
                        });
                      }
                    },
              child: const Text('Change'),
            ),
          ],
        ),
      ),
    );
    if (controller.text.isNotEmpty && errorText == null && passwordChanged) {
      setState(() {
        widget.user['password_hash'] = controller.text;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Password changed successfully')),
      );
    } else if (errorText != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Password change failed: $errorText')),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Password not changed: field was empty')),
      );
    }
  }

  Future<void> _toggleActive(BuildContext context) async {
    final current = _isActive();
    final userId = widget.user['id'];
    if (userId == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('User ID not found.')));
      return;
    }
    if (_togglingActive) return; // guard
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(current ? 'Deactivate user' : 'Activate user'),
        content: Text(
          'Are you sure you want to ${current ? 'deactivate' : 'activate'} this user?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      setState(() {
        _togglingActive = true;
      });
      await Supabase.instance.client
          .from('vpn_users')
          .update({'is_active': !current})
          .eq('id', userId);
      setState(() {
        widget.user['is_active'] = !current;
        _togglingActive = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Active status changed to: ${!current}')),
      );
    } catch (e) {
      setState(() {
        _togglingActive = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to change active status: $e')),
      );
    }
  }

  // Reset the user's Hardware ID (uv_uuid) — placeholder (persists to vpn_users only)
  Future<void> _resetUuid(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reset Hardware ID'),
        content: const Text(
          "Are you sure you want to reset this user's Hardware ID?",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Reset'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    final userId = widget.user['id'];
    if (userId == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('User ID not found.')));
      return;
    }
    try {
      await Supabase.instance.client
          .from('vpn_users')
          .update({'uv_uuid': null})
          .eq('id', userId);
      setState(() {
        widget.user['uv_uuid'] = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Hardware ID reset successfully')),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to reset Hardware ID: $e')),
      );
    }
  }

  Future<void> _downloadOvpn() async {
    final username =
        (widget.user['username'] ?? widget.user['email'] ?? 'client')
            .toString();
    try {
      final res = await downloadOvpn(username);
      if (res != null) {
        if (mounted)
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(kIsWeb ? 'Downloaded OVPN: $res' : 'Shared OVPN'),
            ),
          );
      } else {
        if (mounted)
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Failed to share/download OVPN file')),
          );
      }
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to download OVPN file: $e')),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final sessionsFiltered = _filterSessions();
    final usageFiltered = _filterUsage();

    // Use a DefaultTabController with three tabs: Info, History, Usage
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            ((widget.user['username'] ?? '(no username)')
                .toString()
                .toUpperCase()),
          ),
          bottom: TabBar(
            labelColor: Theme.of(context).colorScheme.onPrimary,
            unselectedLabelColor: Theme.of(
              context,
            ).colorScheme.onPrimary.withAlpha(179),
            indicatorColor: Theme.of(context).colorScheme.onPrimary,
            tabs: const [
              Tab(text: 'Info'),
              Tab(text: 'History'),
              Tab(text: 'Usage'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            // Info tab
            SingleChildScrollView(
              padding: const EdgeInsets.all(12.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Full-page centered card: constrained width and responsive two-column layout
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8.0),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 920),
                        child: AppCard(
                          margin: const EdgeInsets.symmetric(
                            vertical: 12.0,
                            horizontal: 0,
                          ),
                          padding: const EdgeInsets.all(20.0),
                          child: LayoutBuilder(
                            builder: (context, bc) {
                              final wide = bc.maxWidth > 700;
                              // split fields into two groups for layout
                              final nonActionFields = [
                                InfoField(
                                  title: const Text('Email'),
                                  value: (widget.user['email'] ?? '(none)')
                                      .toString(),
                                ),
                                InfoField(
                                  title: const Text('Created at'),
                                  value: formatDateTimeShort(
                                    widget.user['created_at'] ??
                                        widget.user['created'],
                                  ),
                                ),
                                InfoField(
                                  title: const Text('Updated at'),
                                  value: formatDateTimeShort(
                                    widget.user['updated_at'] ??
                                        widget.user['updated'],
                                  ),
                                ),
                                InfoField(
                                  title: const Text('Parent'),
                                  value: _appUsersLoading
                                      ? 'Loading parent...'
                                      : (_getParentName().isEmpty ||
                                                _getParentName() == '(none)'
                                            ? 'Parent not found'
                                            : _getParentName()),
                                ),
                                // Moved before Actions
                                InfoField(
                                  title: const Text('Profile'),
                                  value: _profilesLoading
                                      ? 'Loading profile...'
                                      : _getProfileName(),
                                ),
                                InfoField(
                                  title: const Text('Expires at'),
                                  value: formatDateTimeShort(
                                    widget.user['expires_at'],
                                  ),
                                  // No trailing button
                                ),
                              ];

                              final actionFields = [
                                InfoField(
                                  title: const Text('Password'),
                                  value:
                                      (widget.user['password_hash'] ??
                                              widget.user['password'] ??
                                              '(none)')
                                          .toString(),
                                  trailing: IconButton(
                                    icon: const Icon(
                                      Icons.lock_outline,
                                      size: 20,
                                    ),
                                    tooltip: 'Change password',
                                    onPressed: () => _changePassword(context),
                                  ),
                                ),
                                InfoField(
                                  title: const Text('Hardware ID'),
                                  value: (() {
                                    final v = (widget.user['uv_uuid'] ?? '')
                                        .toString();
                                    if (v.isEmpty) return '(none)';
                                    return v.length > 6
                                        ? '...' + v.substring(v.length - 6)
                                        : v;
                                  })(),
                                  trailing: IconButton(
                                    icon: const Icon(
                                      Icons.restart_alt,
                                      size: 20,
                                    ),
                                    tooltip: 'Reset Hardware ID',
                                    onPressed: () => _resetUuid(context),
                                  ),
                                ),
                                InfoField(
                                  title: const Text('Active'),
                                  value: _isActive() ? 'Yes' : 'No',
                                  trailing: IconButton(
                                    icon: Icon(
                                      _isActive()
                                          ? Icons.toggle_on
                                          : Icons.toggle_off,
                                      size: 22,
                                      color: _isActive()
                                          ? Theme.of(
                                              context,
                                            ).colorScheme.primary
                                          : null,
                                    ),
                                    tooltip: 'Toggle active',
                                    onPressed: _togglingActive
                                        ? null
                                        : () => _toggleActive(context),
                                  ),
                                ),
                                InfoField(
                                  title: const Text('Renew'),
                                  value: (() {
                                    final profile = _getSelectedProfile();
                                    if (profile == null)
                                      return _profilesLoading
                                          ? 'Loading...'
                                          : 'No profile';
                                    final price = _readProfilePrice(profile);
                                    final days = _readProfileValidityDays(
                                      profile,
                                    );
                                    final wallet = _asDouble(
                                      _currentAppUser?['wallet_balance'],
                                    );
                                    final walletLabel = _currentAppUserLoading
                                        ? 'wallet: loading'
                                        : 'wallet: $wallet';
                                    if (price <= 0 || days <= 0)
                                      return 'Not configured ($walletLabel)';
                                    return 'Price: $price / $days days ($walletLabel)';
                                  })(),
                                  trailing: IconButton(
                                    icon: const Icon(Icons.autorenew, size: 20),
                                    tooltip: 'Renew user',
                                    onPressed:
                                        (_renewing ||
                                            _profilesLoading ||
                                            _currentAppUserLoading)
                                        ? null
                                        : () => _renewUser(context),
                                  ),
                                ),
                                if (isUserExpired(widget.user['expires_at']))
                                  InfoField(
                                    title: const Text('Delete'),
                                    value: 'Expired user only',
                                    trailing: IconButton(
                                      icon: const Icon(
                                        Icons.delete_outline,
                                        size: 20,
                                      ),
                                      tooltip: 'Delete expired user',
                                      onPressed: _deleting
                                          ? null
                                          : () => _deleteExpiredUser(context),
                                    ),
                                  ),
                              ];

                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  // header row with avatar, title and download
                                  Row(
                                    children: [
                                      AvatarWidget(
                                        text: usernameInitials(
                                          (widget.user['username'] ?? '')
                                              .toString(),
                                        ).toUpperCase(),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              (widget.user['username'] ??
                                                      '(NO USERNAME)')
                                                  .toString(),
                                              style: Theme.of(
                                                context,
                                              ).textTheme.titleLarge,
                                            ),
                                            const SizedBox(height: 4),
                                            Text(
                                              (widget.user['email'] ?? '')
                                                  .toString(),
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .bodySmall
                                                  ?.copyWith(
                                                    color: Colors.grey[600],
                                                  ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      IconButton(
                                        icon: const Icon(
                                          Icons.download,
                                          size: 22,
                                        ),
                                        tooltip: 'Download OVPN',
                                        onPressed: _downloadOvpn,
                                      ),
                                    ],
                                  ),
                                  const Divider(height: 20),

                                  // responsive body: two columns on wide screens
                                  if (wide)
                                    Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Expanded(
                                          child: Column(
                                            children: nonActionFields,
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            children: [
                                              Padding(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      vertical: 6.0,
                                                      horizontal: 8.0,
                                                    ),
                                                child: Text(
                                                  'Actions',
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .titleSmall
                                                      ?.copyWith(
                                                        fontWeight:
                                                            FontWeight.w600,
                                                      ),
                                                ),
                                              ),
                                              ...actionFields,
                                            ],
                                          ),
                                        ),
                                      ],
                                    )
                                  else
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        ...nonActionFields,
                                        const SizedBox(height: 8),
                                        Padding(
                                          padding: const EdgeInsets.symmetric(
                                            vertical: 6.0,
                                            horizontal: 8.0,
                                          ),
                                          child: Text(
                                            'Actions',
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleSmall
                                                ?.copyWith(
                                                  fontWeight: FontWeight.w600,
                                                ),
                                          ),
                                        ),
                                        ...actionFields,
                                      ],
                                    ),
                                ],
                              );
                            },
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // History (sessions) tab
            SingleChildScrollView(
              padding: const EdgeInsets.all(12.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const AppSectionTitle('Sessions'),
                  const SizedBox(height: 8),
                  if (sessionsFiltered.isEmpty)
                    const Text('No sessions for this user'),
                  for (final s in sessionsFiltered)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6.0),
                      child: AppCard(
                        child: AppListTile(
                          leading: AvatarWidget(
                            text: usernameInitials(
                              (s['username'] ?? s['email'] ?? '').toString(),
                            ).toUpperCase(),
                            showStatus: false,
                          ),
                          title: Text(
                            (s['username'] ?? s['email'] ?? 'session')
                                .toString()
                                .toUpperCase(),
                          ),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Connected: ${formatDateTimeShort(s['connected_at'] ?? s['connect_time'])}',
                              ),
                              Text(
                                'Disconnected: ${formatDateTimeShort(s['disconnected_at'] ?? s['disconnect_time'] ?? s['disconnected'])}',
                              ),
                              const SizedBox(height: 6),
                              // Match OnlineTab: colored icons with tooltip/semantics and small labels
                              Builder(
                                builder: (context) {
                                  final upColor = Theme.of(
                                    context,
                                  ).colorScheme.primary;
                                  final downColor = Theme.of(
                                    context,
                                  ).colorScheme.secondary;
                                  final uploadVal = formatBytesAuto(
                                    s['bytes_out'] ??
                                        s['upload'] ??
                                        s['tx_bytes'],
                                  );
                                  final downloadVal = formatBytesAuto(
                                    s['bytes_in'] ??
                                        s['download'] ??
                                        s['rx_bytes'],
                                  );
                                  return Wrap(
                                    spacing: 8.0,
                                    runSpacing: 4.0,
                                    children: [
                                      Tooltip(
                                        message: 'Upload',
                                        child: Semantics(
                                          label: 'Upload',
                                          child: Icon(
                                            Icons.arrow_upward,
                                            size: 16,
                                            color: upColor,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        'Up: $uploadVal',
                                        style: const TextStyle(fontSize: 12),
                                      ),
                                      Tooltip(
                                        message: 'Download',
                                        child: Semantics(
                                          label: 'Download',
                                          child: Icon(
                                            Icons.arrow_downward,
                                            size: 16,
                                            color: downColor,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        'Down: $downloadVal',
                                        style: const TextStyle(fontSize: 12),
                                      ),
                                    ],
                                  );
                                },
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),

            // Usage tab
            SingleChildScrollView(
              padding: const EdgeInsets.all(12.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const AppSectionTitle('Usage (daily)'),
                  const SizedBox(height: 8),
                  if (usageFiltered.isEmpty)
                    const Text('No usage entries for this user'),
                  for (final u in usageFiltered)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6.0),
                      child: AppCard(
                        child: AppListTile(
                          leading: AvatarWidget(text: _dayAvatarText(u['day'])),
                          title: Text((u['day'] ?? '').toString()),
                          subtitle: Builder(
                            builder: (context) {
                              final upColor = Theme.of(
                                context,
                              ).colorScheme.primary;
                              final downColor = Theme.of(
                                context,
                              ).colorScheme.secondary;
                              final uploadVal = formatBytesAuto(
                                u['bytes_out'] ?? u['upload'] ?? u['tx_bytes'],
                              );
                              final downloadVal = formatBytesAuto(
                                u['bytes_in'] ?? u['download'] ?? u['rx_bytes'],
                              );
                              return Wrap(
                                spacing: 8.0,
                                runSpacing: 4.0,
                                children: [
                                  Tooltip(
                                    message: 'Upload',
                                    child: Semantics(
                                      label: 'Upload',
                                      child: Icon(
                                        Icons.arrow_upward,
                                        size: 16,
                                        color: upColor,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    'Up: $uploadVal',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                  Tooltip(
                                    message: 'Download',
                                    child: Semantics(
                                      label: 'Download',
                                      child: Icon(
                                        Icons.arrow_downward,
                                        size: 16,
                                        color: downColor,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    'Down: $downloadVal',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ],
                              );
                            },
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
