import 'package:flutter/material.dart';
import 'package:geolink/screens/user_helpers.dart';
import 'package:geolink/widgets/app_components.dart';

class OnlineTab extends StatelessWidget {
  final List<Map<String, dynamic>> online;
  final List<Map<String, dynamic>> users;
  final Future<void> Function()? onRefresh;
  final void Function(Map<String, dynamic>)? onUserMatched;
  // Loading flag
  final bool loading;

  const OnlineTab({super.key, required this.online, required this.users, this.onRefresh, this.onUserMatched, this.loading = false});

  @override
  Widget build(BuildContext context) {
    if (loading) return const SkeletonList();

    // Show only online sessions that can be matched to a known user from `users`.
    final filteredOnline = online.where((o) => matchUserForOnline(o, users) != null).toList().cast<Map<String, dynamic>>();

    if (filteredOnline.isEmpty) return const Center(child: Text('No online sessions'));
    return RefreshIndicator(
      onRefresh: onRefresh ?? () async {},
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(8),
        itemCount: filteredOnline.length + 1,
        itemBuilder: (context, i) {
          if (i == 0) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 8.0),
              child: Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Chip(label: Text('Users online: ${filteredOnline.length}')),
                ],
              ),
            );
          }

          final o = filteredOnline[i - 1];
          final email = (o['email'] ?? '').toString();
          final username = (o['username'] ?? '').toString();
          // Fallbacks for view column names: `started_at`, `bytes_sent`, `bytes_received`.
          final sessionId = (o['session_id'] ?? o['id'] ?? '').toString();
          final ip = (o['ip'] ?? '').toString();
          // Use username > email > session id > ip as display name so rows are identifiable
          final rawDisplay = username.isNotEmpty
              ? username
              : (email.isNotEmpty ? email : (sessionId.isNotEmpty ? sessionId : ip));
          final displayName = rawDisplay.toUpperCase();
          // connected/start time: try known variants
          final connected = o['connect_time'] ?? o['connected_at'] ?? o['started_at'] ?? o['startedAt'];
          // bytes: try common variants from different views/columns
          final bytesIn = o['bytes_in'] ?? o['bytes_received'] ?? o['rx_bytes'] ?? 0;
          final bytesOut = o['bytes_out'] ?? o['bytes_sent'] ?? o['tx_bytes'] ?? 0;

          final initials = usernameInitials(displayName);

          final upColor = Theme.of(context).colorScheme.primary;
          final downColor = Theme.of(context).colorScheme.secondary;

          return AppCard(
            child: AppListTile(
              title: Text(displayName),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Since: ${formatDateTimeShort(connected)}'),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Tooltip(
                        message: 'Upload',
                        child: Semantics(
                          label: 'Upload',
                          child: Icon(Icons.arrow_upward, size: 16, color: upColor),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text('Up: ${formatBytesAuto(bytesOut)}', style: const TextStyle(fontSize: 12)),
                      const SizedBox(width: 16),
                      Tooltip(
                        message: 'Download',
                        child: Semantics(
                          label: 'Download',
                          child: Icon(Icons.arrow_downward, size: 16, color: downColor),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text('Down: ${formatBytesAuto(bytesIn)}', style: const TextStyle(fontSize: 12)),
                    ],
                  ),
                ],
              ),
              leading: AvatarWidget(text: initials, showStatus: true, statusColor: Theme.of(context).colorScheme.primary),
              onTap: () {
                // use shared helper to find the matched user for this online session
                final userMatch = matchUserForOnline(o, users);
                if (userMatch != null && userMatch.isNotEmpty) {
                  onUserMatched?.call(userMatch);
                }
              },
            ),
          );
        },
      ),
    );
  }
}
