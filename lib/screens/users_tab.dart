import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolink/screens/user_helpers.dart';
import 'package:geolink/widgets/app_components.dart';

class _FocusSearchIntent extends Intent {
  const _FocusSearchIntent();
}

class _ClearSearchIntent extends Intent {
  const _ClearSearchIntent();
}

class UsersTab extends StatefulWidget {
  final List<Map<String, dynamic>> users;
  final List<Map<String, dynamic>> online;
  final DateTime? lastUpdated;
  final Future<void> Function()? onRefresh;
  final void Function(Map<String, dynamic>)? onUserTap;
  // Optional callback when the Add user button is pressed. If null, a placeholder dialog is shown.
  final Future<void> Function()? onAddUser;
  // Loading flag to show skeleton placeholders
  final bool loading;

  const UsersTab({
    super.key,
    required this.users,
    required this.online,
    this.lastUpdated,
    this.onRefresh,
    this.onUserTap,
    this.onAddUser,
    this.loading = false,
  });

  @override
  State<UsersTab> createState() => _UsersTabState();
}

class _UsersTabState extends State<UsersTab> {
  final TextEditingController _searchCtrl = TextEditingController();
  final FocusNode _searchFocus = FocusNode(debugLabel: 'usersTabSearch');
  String _query = '';

  String _sortField = 'expiration'; // expiration | name | created
  bool _sortAsc = true;

  @override
  void initState() {
    super.initState();
    _searchCtrl.addListener(() {
      final q = _searchCtrl.text.trim();
      if (q != _query) setState(() => _query = q);
    });
  }

  @override
  void didUpdateWidget(covariant UsersTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Keep search if data updates; nothing to do here for now.
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _focusSearch() {
    _searchFocus.requestFocus();
    final text = _searchCtrl.text;
    _searchCtrl.selection = TextSelection(
      baseOffset: 0,
      extentOffset: text.length,
    );
  }

  void _clearSearch() {
    if (_searchCtrl.text.isEmpty) return;
    _searchCtrl.clear();
    _focusSearch();
  }

  List<Map<String, dynamic>> _applyFilter(List<Map<String, dynamic>> source) {
    final q = normalizeString(_query);
    if (q.isEmpty) return source;
    return source
        .where((u) {
          final uname = normalizeString(u['username']);
          final email = normalizeString(u['email']);
          final idStr = normalizeString(u['id']);
          return uname.contains(q) || email.contains(q) || idStr.contains(q);
        })
        .toList(growable: false);
  }

  DateTime? _asDateTime(dynamic v) {
    if (v == null) return null;
    if (v is DateTime) return v;
    final s = v.toString().trim();
    if (s.isEmpty) return null;
    return DateTime.tryParse(s);
  }

  String _nameKey(Map<String, dynamic> u) {
    final username = (u['username'] ?? '').toString().trim();
    if (username.isNotEmpty) return username.toLowerCase();
    final email = (u['email'] ?? '').toString().trim();
    if (email.isNotEmpty) return email.toLowerCase();
    return (u['id'] ?? '').toString().toLowerCase();
  }

  List<Map<String, dynamic>> _applySort(List<Map<String, dynamic>> source) {
    if (source.length <= 1) return source;
    final list = List<Map<String, dynamic>>.from(source);
    int cmpNullableDate(DateTime? a, DateTime? b) {
      if (a == null && b == null) return 0;
      if (a == null) return 1; // nulls last
      if (b == null) return -1;
      return a.compareTo(b);
    }

    int cmpString(String a, String b) => a.compareTo(b);

    int compare(Map<String, dynamic> a, Map<String, dynamic> b) {
      switch (_sortField) {
        case 'name':
          return cmpString(_nameKey(a), _nameKey(b));
        case 'created':
          final ad = _asDateTime(a['created_at'] ?? a['created']);
          final bd = _asDateTime(b['created_at'] ?? b['created']);
          return cmpNullableDate(ad, bd);
        case 'expiration':
        default:
          final ad = _asDateTime(a['expires_at']);
          final bd = _asDateTime(b['expires_at']);
          return cmpNullableDate(ad, bd);
      }
    }

    list.sort((a, b) {
      final c = compare(a, b);
      return _sortAsc ? c : -c;
    });
    return list;
  }

  @override
  Widget build(BuildContext context) {
    if (widget.loading) return const SkeletonList();
    if (widget.users.isEmpty) return const Center(child: Text('No users'));

    final filtered = _applyFilter(widget.users);
    final sorted = _applySort(filtered);

    return Shortcuts(
      shortcuts: const <ShortcutActivator, Intent>{
        SingleActivator(LogicalKeyboardKey.keyF, control: true):
            _FocusSearchIntent(),
        SingleActivator(LogicalKeyboardKey.escape): _ClearSearchIntent(),
      },
      child: Actions(
        actions: <Type, Action<Intent>>{
          _FocusSearchIntent: CallbackAction<_FocusSearchIntent>(
            onInvoke: (intent) {
              _focusSearch();
              return null;
            },
          ),
          _ClearSearchIntent: CallbackAction<_ClearSearchIntent>(
            onInvoke: (intent) {
              if (_query.isNotEmpty) {
                _clearSearch();
              } else {
                FocusManager.instance.primaryFocus?.unfocus();
              }
              return null;
            },
          ),
        },
        child: FocusTraversalGroup(
          child: RefreshIndicator(
            onRefresh: widget.onRefresh ?? () async {},
            child: ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(8),
              itemCount: filtered.length + 1,
              itemBuilder: (context, i) {
                if (i == 0) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Search on its own line
                        TextField(
                          focusNode: _searchFocus,
                          controller: _searchCtrl,
                          textInputAction: TextInputAction.search,
                          decoration: InputDecoration(
                            hintText: 'Search users (username, email, id)',
                            prefixIcon: const Icon(Icons.search),
                            suffixIcon: _query.isNotEmpty
                                ? IconButton(
                                    tooltip: 'Clear',
                                    icon: const Icon(Icons.clear),
                                    onPressed: () {
                                      _clearSearch();
                                    },
                                  )
                                : null,
                            border: const OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                        const SizedBox(height: 8),
                        // Sort controls
                        Row(
                          children: [
                            Expanded(
                              child: DropdownButtonFormField<String>(
                                value: _sortField,
                                decoration: const InputDecoration(
                                  labelText: 'Sort by',
                                  border: OutlineInputBorder(),
                                  isDense: true,
                                ),
                                items: const [
                                  DropdownMenuItem(
                                    value: 'expiration',
                                    child: Text('Expiration'),
                                  ),
                                  DropdownMenuItem(
                                    value: 'name',
                                    child: Text('Name'),
                                  ),
                                  DropdownMenuItem(
                                    value: 'created',
                                    child: Text('Created'),
                                  ),
                                ],
                                onChanged: (v) {
                                  if (v == null) return;
                                  setState(() => _sortField = v);
                                },
                              ),
                            ),
                            const SizedBox(width: 8),
                            IconButton(
                              tooltip: _sortAsc ? 'Ascending' : 'Descending',
                              icon: Icon(
                                _sortAsc
                                    ? Icons.arrow_upward
                                    : Icons.arrow_downward,
                              ),
                              onPressed: () =>
                                  setState(() => _sortAsc = !_sortAsc),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        // Summary chips on a single horizontal line (scrollable if needed)
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              Chip(
                                label: Text(
                                  'Users: ${sorted.length}/${widget.users.length}',
                                ),
                              ),
                              const SizedBox(width: 8),
                              if (widget.lastUpdated != null) ...[
                                Chip(
                                  label: Text(
                                    'Last updated: ${formatDateTimeShort(widget.lastUpdated)}',
                                  ),
                                ),
                                const SizedBox(width: 8),
                              ],
                            ],
                          ),
                        ),
                        if (sorted.isEmpty) ...[
                          const SizedBox(height: 12),
                          Center(
                            child: Text(
                              'No matching users',
                              style: Theme.of(context).textTheme.bodyMedium
                                  ?.copyWith(color: Colors.grey[600]),
                            ),
                          ),
                        ],
                      ],
                    ),
                  );
                }

                final u = sorted[i - 1];
                final username = (u['username'] ?? '').toString();
                final expires = u['expires_at'];
                final initials = usernameInitials(username);
                final statusColor = statusColorForUser(
                  context,
                  u,
                  widget.online,
                );

                return AppCard(
                  child: AppListTile(
                    leading: AvatarWidget(
                      text: initials,
                      showStatus: statusColor != null,
                      statusColor: statusColor,
                    ),
                    title: Text(
                      username.isNotEmpty
                          ? username.toUpperCase()
                          : '(NO USERNAME)',
                    ),
                    subtitle: Text('Expiration: ${formatExpiration(expires)}'),
                    onTap: () => widget.onUserTap?.call(u),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
