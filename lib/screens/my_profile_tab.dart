import 'package:flutter/material.dart';
import 'package:geolink/screens/user_helpers.dart';
import 'package:geolink/widgets/app_components.dart';

class MyProfileTab extends StatelessWidget {
  final Map<String, dynamic>? myUser;
  final bool loading;
  final Future<void> Function()? onRetry;
  final void Function(Map<String, dynamic>)? onOpenFullProfile;
  final Future<void> Function()? onLogout;

  const MyProfileTab({
    super.key,
    required this.myUser,
    this.loading = false,
    this.onRetry,
    this.onOpenFullProfile,
    this.onLogout,
  });

  String _formatNumber(dynamic v) {
    if (v == null) return '0';
    try {
      final s = v.toString();
      return s.replaceAllMapped(RegExp(r"\B(?=(\d{3})+(?!\d))"), (m) => ',');
    } catch (_) {
      return v.toString();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (loading) {
      // Render a skeleton version of the profile card to indicate loading
      return SingleChildScrollView(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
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
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: const [
                            SkeletonBox(
                              width: 72,
                              height: 72,
                              borderRadius: BorderRadius.all(
                                Radius.circular(999),
                              ),
                            ),
                            SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  SkeletonBox(
                                    width: double.infinity,
                                    height: 18,
                                  ),
                                  SizedBox(height: 8),
                                  SkeletonBox(width: 180, height: 12),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        const Divider(),
                        const SizedBox(height: 8),
                        // info fields skeletons
                        const SkeletonBox(
                          width: double.infinity,
                          height: 12,
                          margin: EdgeInsets.symmetric(vertical: 8),
                        ),
                        const SkeletonBox(
                          width: double.infinity,
                          height: 12,
                          margin: EdgeInsets.symmetric(vertical: 8),
                        ),
                        const SkeletonBox(
                          width: 220,
                          height: 12,
                          margin: EdgeInsets.symmetric(vertical: 8),
                        ),
                        const SkeletonBox(
                          width: 160,
                          height: 12,
                          margin: EdgeInsets.symmetric(vertical: 8),
                        ),
                        const SizedBox(height: 12),
                        // actions area
                        const SkeletonBox(
                          width: 120,
                          height: 36,
                          borderRadius: BorderRadius.all(Radius.circular(6)),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }
    if (myUser == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('No profile found'),
            const SizedBox(height: 8),
            ElevatedButton(onPressed: onRetry, child: const Text('Retry')),
          ],
        ),
      );
    }

    final fullName = (myUser!['full_name'] ?? '').toString();
    final displayName = fullName.isNotEmpty
        ? fullName
        : (myUser!['email'] ?? '').toString();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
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

                      final leftFields = [
                        // Display basic info
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6.0),
                          child: Row(
                            children: [
                              AvatarWidget(text: usernameInitials(displayName)),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      displayName.isNotEmpty
                                          ? displayName
                                          : '(NO NAME)',
                                      style: Theme.of(
                                        context,
                                      ).textTheme.titleLarge,
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      (myUser!['email'] ?? '').toString(),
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
                          title: const Text('Email'),
                          value: (myUser!['email'] ?? '(none)').toString(),
                        ),
                        if ((myUser!['phone'] ?? '').toString().isNotEmpty)
                          InfoField(
                            title: const Text('Phone'),
                            value: myUser!['phone'].toString(),
                          ),
                        InfoField(
                          title: const Text('Role'),
                          value: (myUser!['Role'] ?? '').toString(),
                        ),
                        InfoField(
                          title: const Text('Wallet balance'),
                          value: _formatNumber(myUser!['wallet_balance'] ?? 0),
                        ),
                        InfoField(
                          title: const Text('Created'),
                          value: formatDateTimeShort(myUser!['created_at']),
                        ),
                        InfoField(
                          title: const Text('Updated'),
                          value: formatDateTimeShort(myUser!['updated_at']),
                        ),
                        InfoField(
                          title: const Text('Last seen'),
                          value: formatDateTimeShort(myUser!['last_seen']),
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
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: 8.0,
                            horizontal: 12.0,
                          ),
                          child: OutlinedButton(
                            onPressed: () async {
                              final confirm = await showDialog<bool>(
                                context: context,
                                builder: (ctx) => AlertDialog(
                                  title: const Text('Sign out'),
                                  content: const Text(
                                    'Are you sure you want to sign out?',
                                  ),
                                  actions: [
                                    TextButton(
                                      onPressed: () =>
                                          Navigator.of(ctx).pop(false),
                                      child: const Text('Cancel'),
                                    ),
                                    ElevatedButton(
                                      onPressed: () =>
                                          Navigator.of(ctx).pop(true),
                                      child: const Text('Sign out'),
                                    ),
                                  ],
                                ),
                              );
                              if (confirm == true) {
                                try {
                                  await onLogout?.call();
                                } catch (_) {}
                              }
                            },
                            child: const Text('Logout'),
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
        ],
      ),
    );
  }
}
