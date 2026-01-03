import 'package:flutter/material.dart';
import 'package:geolink/screens/user_helpers.dart';
import 'package:geolink/widgets/app_components.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AppUserProfilePage extends StatefulWidget {
  final Map<String, dynamic> appUser;
  final Map<String, dynamic>? currentUser;

  const AppUserProfilePage({
    super.key,
    required this.appUser,
    required this.currentUser,
  });

  @override
  State<AppUserProfilePage> createState() => _AppUserProfilePageState();
}

class _AppUserProfilePageState extends State<AppUserProfilePage> {
  Map<String, dynamic>? _appUser;
  bool _loading = true;
  bool _depositing = false;

  bool _isAdminRole(Map<String, dynamic>? user) {
    if (user == null) return false;
    final raw = (user['Role'] ?? user['role'] ?? '').toString().trim();
    final role = raw.toLowerCase();
    return role == 'admin' || role == 'admins';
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

  String _formatNumber(dynamic v) {
    if (v == null) return '0';
    try {
      final s = v.toString();
      return s.replaceAllMapped(RegExp(r"\B(?=(\d{3})+(?!\d))"), (m) => ',');
    } catch (_) {
      return v.toString();
    }
  }

  String _displayName(Map<String, dynamic> u) {
    final fullName = (u['full_name'] ?? '').toString().trim();
    if (fullName.isNotEmpty) return fullName;
    final email = (u['email'] ?? '').toString().trim();
    if (email.isNotEmpty) return email;
    return (u['uuid'] ?? u['id'] ?? '(unknown)').toString();
  }

  @override
  void initState() {
    super.initState();
    _appUser = widget.appUser;
    _refresh();
  }

  Future<void> _refresh() async {
    setState(() => _loading = true);
    try {
      final uuid = (widget.appUser['uuid'] ?? '').toString();
      if (uuid.isNotEmpty) {
        final res = await Supabase.instance.client
            .from('app_users')
            .select('*')
            .eq('uuid', uuid)
            .limit(1);
        final dataRaw = _extractData(res);
        final row = (dataRaw is List && dataRaw.isNotEmpty)
            ? (dataRaw.first as Map).cast<String, dynamic>()
            : null;
        if (mounted) {
          setState(() {
            _appUser = row ?? widget.appUser;
            _loading = false;
          });
        }
        return;
      }

      if (mounted) {
        setState(() {
          _appUser = widget.appUser;
          _loading = false;
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _appUser = widget.appUser;
        _loading = false;
      });
    }
  }

  Future<void> _depositWallet(BuildContext context) async {
    final target = _appUser;
    if (target == null) return;

    final uuid = target['uuid'];
    if (uuid == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Target user uuid not found.')),
      );
      return;
    }

    final amountCtrl = TextEditingController();

    final amount = await showDialog<double?>(
      context: context,
      builder: (ctx) {
        bool submitting = false;
        String? errorText;

        Future<void> submit() async {
          final amountStr = amountCtrl.text.trim();
          final parsed = double.tryParse(amountStr) ?? 0;
          if (parsed <= 0) {
            errorText = 'Enter a deposit amount greater than 0.';
            (ctx as Element).markNeedsBuild();
            return;
          }

          submitting = true;
          errorText = null;
          (ctx as Element).markNeedsBuild();

          try {
            final supabase = Supabase.instance.client;
            final res = await supabase
                .from('app_users')
                .select('uuid,wallet_balance')
                .eq('uuid', uuid)
                .limit(1);
            final dataRaw = _extractData(res);
            final row = (dataRaw is List && dataRaw.isNotEmpty)
                ? (dataRaw.first as Map).cast<String, dynamic>()
                : null;

            if (row == null) {
              errorText = 'User not found.';
              submitting = false;
              (ctx as Element).markNeedsBuild();
              return;
            }

            final currentBalance =
                double.tryParse((row['wallet_balance'] ?? 0).toString()) ?? 0;
            final newBalance = currentBalance + parsed;

            await supabase
                .from('app_users')
                .update({'wallet_balance': newBalance})
                .eq('uuid', uuid);

            // Record deposit history (best-effort).
            try {
              final authUser = supabase.auth.currentUser;
              final depositedByAuthUserId = authUser?.id;
              final depositedByAppUserUuid = widget.currentUser?['uuid']
                  ?.toString();

              await supabase.from('wallet_deposits').insert({
                'target_app_user_uuid': uuid,
                'target_email': (_appUser?['email'] ?? '').toString(),
                'target_full_name': (_appUser?['full_name'] ?? '').toString(),
                'amount': parsed,
                'balance_before': currentBalance,
                'balance_after': newBalance,
                'deposited_by_auth_user_id': depositedByAuthUserId,
                'deposited_by_app_user_uuid': depositedByAppUserUuid,
              });
            } catch (_) {
              // Ignore history failures so deposit still succeeds.
            }

            if (ctx.mounted) Navigator.of(ctx).pop(parsed);
          } catch (e) {
            errorText = e.toString();
            submitting = false;
            (ctx as Element).markNeedsBuild();
          }
        }

        return AlertDialog(
          title: const Text('Deposit wallet'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Deposit to: ${(_appUser?['email'] ?? '').toString()}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: amountCtrl,
                  enabled: !submitting,
                  decoration: const InputDecoration(
                    labelText: 'Deposit amount',
                    hintText: '1000',
                  ),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  onSubmitted: (_) => submit(),
                ),
                if (errorText != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    errorText!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: submitting ? null : () => Navigator.of(ctx).pop(null),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: submitting ? null : submit,
              child: Text(submitting ? 'Depositing...' : 'Deposit'),
            ),
          ],
        );
      },
    );

    amountCtrl.dispose();

    if (amount == null) return;
    if (!mounted) return;

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('Deposited $amount')));

    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final u = _appUser ?? widget.appUser;
    final isAdmin = _isAdminRole(widget.currentUser);

    final name = _displayName(u);

    return Scaffold(
      appBar: AppBar(
        title: const Text('App User'),
        actions: [
          IconButton(
            onPressed: _refresh,
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh',
          ),
        ],
      ),
      body: _loading
          ? const SkeletonList()
          : SingleChildScrollView(
              padding: const EdgeInsets.all(12),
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

                        final leftFields = [
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6.0),
                            child: Row(
                              children: [
                                AvatarWidget(text: usernameInitials(name)),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        name,
                                        style: Theme.of(
                                          context,
                                        ).textTheme.titleLarge,
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        (u['email'] ?? '').toString(),
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(color: Colors.grey[600]),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Divider(),
                          InfoField(
                            title: const Text('UUID'),
                            value: (u['uuid'] ?? '(none)').toString(),
                          ),
                          InfoField(
                            title: const Text('Email'),
                            value: (u['email'] ?? '(none)').toString(),
                          ),
                          if ((u['phone'] ?? '').toString().isNotEmpty)
                            InfoField(
                              title: const Text('Phone'),
                              value: u['phone'].toString(),
                            ),
                          InfoField(
                            title: const Text('Role'),
                            value: (u['Role'] ?? u['role'] ?? '').toString(),
                          ),
                          InfoField(
                            title: const Text('Wallet balance'),
                            value: _formatNumber(u['wallet_balance'] ?? 0),
                          ),
                          InfoField(
                            title: const Text('Created'),
                            value: formatDateTimeShort(u['created_at']),
                          ),
                          InfoField(
                            title: const Text('Updated'),
                            value: formatDateTimeShort(u['updated_at']),
                          ),
                          InfoField(
                            title: const Text('Last seen'),
                            value: formatDateTimeShort(u['last_seen']),
                          ),
                        ];

                        final rightFields = [
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: 6.0,
                              horizontal: 8.0,
                            ),
                            child: Text(
                              'Actions',
                              style: Theme.of(context).textTheme.titleSmall
                                  ?.copyWith(fontWeight: FontWeight.w600),
                            ),
                          ),
                          if (isAdmin)
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                vertical: 8.0,
                                horizontal: 12.0,
                              ),
                              child: OutlinedButton(
                                onPressed: _depositing
                                    ? null
                                    : () async {
                                        setState(() => _depositing = true);
                                        try {
                                          await _depositWallet(context);
                                        } finally {
                                          if (mounted) {
                                            setState(() => _depositing = false);
                                          }
                                        }
                                      },
                                child: Text(
                                  _depositing
                                      ? 'Depositing...'
                                      : 'Deposit wallet',
                                ),
                              ),
                            ),
                        ];

                        if (wide) {
                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(child: Column(children: leftFields)),
                              const SizedBox(width: 12),
                              SizedBox(
                                width: 300,
                                child: Column(children: rightFields),
                              ),
                            ],
                          );
                        }

                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            ...leftFields,
                            const SizedBox(height: 12),
                            ...rightFields,
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}
