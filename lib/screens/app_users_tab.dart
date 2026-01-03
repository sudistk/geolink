import 'package:flutter/material.dart';
import 'package:geolink/screens/user_helpers.dart';
import 'package:geolink/widgets/app_components.dart';

class AppUsersTab extends StatelessWidget {
  final List<Map<String, dynamic>> appUsers;
  final bool loading;
  final Future<void> Function()? onRefresh;
  final void Function(Map<String, dynamic>)? onUserTap;

  const AppUsersTab({
    super.key,
    required this.appUsers,
    this.loading = false,
    this.onRefresh,
    this.onUserTap,
  });

  String _displayName(Map<String, dynamic> u) {
    final fullName = (u['full_name'] ?? '').toString().trim();
    if (fullName.isNotEmpty) return fullName;
    final email = (u['email'] ?? '').toString().trim();
    if (email.isNotEmpty) return email;
    return (u['uuid'] ?? u['id'] ?? '(unknown)').toString();
  }

  String _subtitle(Map<String, dynamic> u) {
    final email = (u['email'] ?? '').toString().trim();
    final role = (u['Role'] ?? u['role'] ?? '').toString().trim();
    final wallet = (u['wallet_balance'] ?? 0).toString();

    final parts = <String>[];
    if (email.isNotEmpty) parts.add(email);
    if (role.isNotEmpty) parts.add('Role: $role');
    parts.add('Wallet: $wallet');
    return parts.join(' • ');
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return const SkeletonList();
    if (appUsers.isEmpty) {
      return RefreshIndicator(
        onRefresh: onRefresh ?? () async {},
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: const [
            SizedBox(height: 120),
            Center(child: Text('No app users')),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: onRefresh ?? () async {},
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(8),
        itemCount: appUsers.length,
        itemBuilder: (context, i) {
          final u = appUsers[i];
          final name = _displayName(u);
          return AppCard(
            child: AppListTile(
              leading: AvatarWidget(text: usernameInitials(name)),
              title: Text(name),
              subtitle: Text(
                _subtitle(u),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: onUserTap == null ? null : () => onUserTap!(u),
            ),
          );
        },
      ),
    );
  }
}
