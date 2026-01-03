import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:geolink/screens/users_tab.dart';
import 'package:geolink/screens/online_tab.dart';
import 'package:geolink/screens/app_users_tab.dart';
import 'package:geolink/screens/my_profile_tab.dart';
import 'package:geolink/screens/user_profile_page.dart';
import 'package:geolink/screens/app_user_profile_page.dart';
import 'package:flutter/foundation.dart' show kDebugMode, debugPrint;

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with TickerProviderStateMixin {
  final _supabase = Supabase.instance.client;
  TabController? _tabController;

  // Data holders
  List<Map<String, dynamic>> _users = [];
  List<Map<String, dynamic>> _appUsers = [];
  // ignore: unused_field
  List<Map<String, dynamic>> _sessions = [];
  // ignore: unused_field
  List<Map<String, dynamic>> _usage = [];
  List<Map<String, dynamic>> _online = [];
  // Cached current user's record for the "My Profile" tab
  Map<String, dynamic>? _myUser;
  bool _profileLoading = false;

  bool _loading = false;
  bool _didInit = false;
  DateTime? _lastUpdated;

  bool _isAdminRole(Map<String, dynamic>? user) {
    if (user == null) return false;
    final raw = (user['Role'] ?? user['role'] ?? '').toString().trim();
    final role = raw.toLowerCase();
    return role == 'admin' || role == 'admins';
  }

  int get _tabLength => _isAdminRole(_myUser) ? 4 : 3;

  void _ensureTabController() {
    final desired = _tabLength;
    final existing = _tabController;
    if (existing != null && existing.length == desired) return;

    final prevIndex = existing?.index ?? 0;
    existing?.dispose();
    final next = TabController(length: desired, vsync: this);
    next.index = prevIndex.clamp(0, desired - 1);
    next.addListener(() {
      if (mounted) setState(() {});
    });
    _tabController = next;
  }

  @override
  void initState() {
    super.initState();
    // Tabs: All Users, Online Users, (optional App Users), My Profile
    _ensureTabController();
    // don't call _refreshAll() here because it uses context-dependent APIs (ScaffoldMessenger)
    // we'll trigger the initial load in didChangeDependencies (after first frame)
  }

  @override
  void dispose() {
    _tabController?.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_didInit) {
      _didInit = true;
      // schedule the initial refresh after the first frame so context is safe
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        // Refresh common data first, then load the signed-in user's profile.
        await _refreshAll();
        if (!mounted) return;
        await _loadMyProfile();
      });
    }
  }

  // Loads the currently authenticated user's record from the `app_users` table
  // or by querying the backend if needed.
  Future<void> _loadMyProfile() async {
    if (!mounted) return;
    setState(() => _profileLoading = true);
    try {
      final authUser = _supabase.auth.currentUser;
      if (authUser == null) {
        // No signed-in user
        _myUser = null;
        return;
      }

      final userId = authUser.id;
      final email = (authUser.email ?? '').toLowerCase();

      // Try to find in cached users first (if app_users rows are stored in _users this will work),
      // otherwise query the `app_users` table by `auth_user_id` or `email`.
      try {
        final match = _users.firstWhere((u) {
          final authId = u['auth_user_id'];
          final uemail = (u['email'] ?? '').toString().toLowerCase();
          return (authId != null && authId == userId) ||
              (uemail.isNotEmpty && uemail == email);
        }, orElse: () => <String, dynamic>{});
        if (match.isNotEmpty) {
          _myUser = match;
          return;
        }
      } catch (_) {}

      // Not in cache — query the backend for the user's app_users row
      final res = await _supabase
          .from('app_users')
          .select('*')
          .or('auth_user_id.eq.$userId,email.eq.$email')
          .limit(1);
      final dataRaw = _extractData(res);
      if (dataRaw is List && dataRaw.isNotEmpty) {
        _myUser = (dataRaw.first as Map).cast<String, dynamic>();
      } else {
        _myUser = null;
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('loadMyProfile error: $e');
      }
      _myUser = null;
    } finally {
      if (!mounted) return;
      setState(() => _profileLoading = false);
      // Role may have changed tab availability.
      _ensureTabController();
      // Keep app users list fresh for admins.
      if (_isAdminRole(_myUser)) {
        _fetchAppUsers();
      }
    }
  }

  /// Helper to extract data from Supabase responses in both JS/web and native shapes.
  /// Some clients return a plain List, others return an object with a `data` key or `.data` getter.
  dynamic _extractData(dynamic res) {
    if (res == null) return null;
    // If it's already a Dart List, return it.
    if (res is List) return res;

    // Some JS interop objects (JSArray) aren't Dart Lists but can be converted.
    // Try to create a List from the object (this will work for JSArray/iterable-like objects).
    try {
      final maybeList = List<dynamic>.from(res);
      return maybeList;
    } catch (_) {
      // fallthrough
    }

    // map-like response (JS interop may surface as Map)
    if (res is Map && res.containsKey('data')) return res['data'];
    // try `.data` getter (PostgrestResponse etc.)
    try {
      // Accessing `res.data` may throw NoSuchMethodError on some shapes, so wrap in try/catch
      final dyn = res.data;
      return dyn;
    } catch (_) {
      return null;
    }
  }

  Future<void> _refreshAll() async {
    if (mounted) setState(() => _loading = true);
    final futures = <Future<void>>[
      _fetchUsers(),
      _fetchSessions(),
      _fetchUsage(),
      _fetchOnline(),
    ];
    if (_isAdminRole(_myUser)) {
      futures.add(_fetchAppUsers());
    }
    await Future.wait(futures);
    if (mounted)
      setState(() {
        _loading = false;
        _lastUpdated = DateTime.now();
      });
  }

  Future<void> _fetchAppUsers() async {
    try {
      final res = await _supabase
          .from('app_users')
          .select(
            'uuid,email,full_name,Role,wallet_balance,created_at,updated_at,last_seen',
          )
          .order('created_at', ascending: false)
          .limit(500);

      final dataRaw = _extractData(res);
      if (dataRaw == null)
        throw Exception('Failed to fetch app users (no data)');
      final data = (dataRaw as List).cast<Map<String, dynamic>>();
      if (mounted) setState(() => _appUsers = data);
    } catch (e) {
      if (kDebugMode) {
        debugPrint('fetchAppUsers error: $e');
      }
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error fetching app users: $e')));
      }
    }
  }

  void _openAppUserProfile(Map<String, dynamic> appUser) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            AppUserProfilePage(appUser: appUser, currentUser: _myUser),
      ),
    );
  }

  Future<void> _fetchUsers() async {
    try {
      final res = await _supabase
          .from('vpn_users')
          .select('*')
          .order('created_at', ascending: false)
          .limit(200);

      // debug: show raw response shape
      if (kDebugMode) {
        debugPrint('raw res vpn_users: $res');
      }

      final dataRaw = _extractData(res);
      // debug: show extracted data type and length if possible
      if (kDebugMode) {
        debugPrint(
          'extracted vpn_users type: ${dataRaw?.runtimeType} count: ${(dataRaw is List) ? dataRaw.length : 'n/a'}',
        );
      }

      if (dataRaw == null) throw Exception('Failed to fetch users (no data)');
      final data = (dataRaw as List).cast<Map<String, dynamic>>();
      if (mounted) setState(() => _users = data);
    } catch (e) {
      if (kDebugMode) {
        debugPrint('fetchUsers error: $e');
      }
      if (mounted)
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error fetching users: $e')));
    }
  }

  Future<void> _fetchSessions() async {
    try {
      dynamic res;
      try {
        // try with ordering first (use `connected_at` per schema)
        res = await _supabase
            .from('vpn_sessions')
            .select('*')
            .order('connected_at', ascending: false)
            .limit(200);
      } catch (e) {
        // if ordering column doesn't exist (Postgres 42703) or any other PostgrestException,
        // retry without ordering to still show results.
        if (kDebugMode) {
          debugPrint(
            'ordering by connected_at failed, retrying without order: $e',
          );
        }
        res = await _supabase.from('vpn_sessions').select('*').limit(200);
      }

      // debug
      if (kDebugMode) {
        debugPrint('raw res vpn_sessions: $res');
      }

      final dataRaw = _extractData(res);
      // debug
      if (kDebugMode) {
        debugPrint(
          'extracted vpn_sessions type: ${dataRaw?.runtimeType} count: ${(dataRaw is List) ? dataRaw.length : 'n/a'}',
        );
      }

      if (dataRaw == null)
        throw Exception('Failed to fetch sessions (no data)');
      final data = (dataRaw as List).cast<Map<String, dynamic>>();
      if (mounted) setState(() => _sessions = data);
    } catch (e) {
      if (kDebugMode) {
        debugPrint('fetchSessions error: $e');
      }
      if (mounted)
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error fetching sessions: $e')));
    }
  }

  Future<void> _fetchUsage() async {
    try {
      final res = await _supabase
          .from('vpn_usage_daily')
          .select('*')
          .order('day', ascending: false)
          .limit(200);

      // debug
      if (kDebugMode) {
        debugPrint('raw res vpn_usage_daily: $res');
      }

      final dataRaw = _extractData(res);
      // debug
      if (kDebugMode) {
        debugPrint(
          'extracted vpn_usage_daily type: ${dataRaw?.runtimeType} count: ${(dataRaw is List) ? dataRaw.length : 'n/a'}',
        );
      }

      if (dataRaw == null) throw Exception('Failed to fetch usage (no data)');
      final data = (dataRaw as List).cast<Map<String, dynamic>>();
      if (mounted) setState(() => _usage = data);
    } catch (e) {
      if (kDebugMode) {
        debugPrint('fetchUsage error: $e');
      }
      if (mounted)
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error fetching usage: $e')));
    }
  }

  Future<void> _fetchOnline() async {
    try {
      // Fetch all rows from the view `v_online_sessions` (no filters).
      dynamic res;
      try {
        // Try ordering by started_at (the view exposes this column)
        res = await _supabase
            .from('v_online_sessions')
            .select('*')
            .order('started_at', ascending: false);
      } catch (e) {
        // ordering might fail if the view doesn't expose the column in the client's response shape; retry without order
        if (kDebugMode) {
          debugPrint(
            'ordering v_online_sessions by started_at failed, retrying without order: $e',
          );
        }
        res = await _supabase.from('v_online_sessions').select('*');
      }

      // debug
      if (kDebugMode) {
        debugPrint('raw res v_online_sessions (all): $res');
      }

      final dataRaw = _extractData(res);
      // debug
      if (kDebugMode) {
        debugPrint(
          'extracted v_online_sessions type: ${dataRaw?.runtimeType} count: ${(dataRaw is List) ? dataRaw.length : 'n/a'}',
        );
      }

      if (dataRaw == null)
        throw Exception('Failed to fetch online sessions (no data)');
      final data = (dataRaw as List).cast<Map<String, dynamic>>();
      if (mounted) setState(() => _online = data);
    } catch (e) {
      if (kDebugMode) {
        debugPrint('fetchOnline error: $e');
      }
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error fetching online sessions: $e')),
        );
    }
  }

  Future<void> _signOut() async {
    await _supabase.auth.signOut();
  }

  void _openUserProfile(Map<String, dynamic> user) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (ctx) =>
            UserProfilePage(user: user, sessions: _sessions, usage: _usage),
      ),
    );
  }

  // Show a dialog to add a new user and insert into vpn_users (placeholder/basic behavior).
  Future<void> _onAddUser() async {
    // Prepare controllers
    final usernameCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final passwordCtrl = TextEditingController();

    // Fetch app_users to populate the parent dropdown (we'll display full_name/username/email)
    List<Map<String, dynamic>> appUsers = [];
    try {
      if (kDebugMode) {
        debugPrint('Fetching app_users columns: uuid,full_name,email');
      }
      final res = await _supabase
          .from('app_users')
          .select('uuid,full_name,email')
          .order('full_name', ascending: true);
      final data = _extractData(res);
      if (data is List) appUsers = List<Map<String, dynamic>>.from(data);
    } catch (e) {
      if (kDebugMode) {
        debugPrint('Failed to fetch app_users for parent dropdown: $e');
      }
    }

    // default selected parent: try cached _myUser (uuid or id)
    String? defaultParent;
    try {
      if (_myUser != null) {
        defaultParent = (_myUser!['uuid'] ?? _myUser!['id'])?.toString();
      }
    } catch (_) {}

    // Show dialog with Username, Email, Password, and Parent dropdown
    final result = await showDialog<Map<String, String>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) {
          String? selectedParent = defaultParent;

          // If defaultParent isn't in appUsers, don't preselect
          if (selectedParent != null &&
              !appUsers.any(
                (u) =>
                    (u['uuid']?.toString() ?? u['id']?.toString()) ==
                    selectedParent,
              )) {
            selectedParent = null;
          }

          // Build dropdown items and defensive checks

          final dropdownItems = appUsers.map<DropdownMenuItem<String>>((u) {
            final uuid = (u['uuid'] ?? u['id'])?.toString() ?? '';
            final fullName = (u['full_name'] ?? '').toString().trim();
            final label = fullName.isNotEmpty
                ? fullName
                : ((u['email'] ?? uuid).toString());
            return DropdownMenuItem(value: uuid, child: Text(label));
          }).toList();

          final bool parentsAvailable = dropdownItems.isNotEmpty;

          // Only provide initialValue when the selectedParent is present in the items
          final String? initialValueForDropdown =
              (parentsAvailable &&
                  selectedParent != null &&
                  dropdownItems.any((it) => it.value == selectedParent))
              ? selectedParent
              : null;

          return AlertDialog(
            title: const Text('Add user'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: usernameCtrl,
                    decoration: const InputDecoration(labelText: 'Username'),
                  ),
                  TextField(
                    controller: emailCtrl,
                    decoration: const InputDecoration(labelText: 'Email'),
                    keyboardType: TextInputType.emailAddress,
                  ),
                  TextField(
                    controller: passwordCtrl,
                    decoration: const InputDecoration(labelText: 'Password'),
                    obscureText: true,
                  ),
                  const SizedBox(height: 12),
                  // If there are no parents available, show a hint and disable selection
                  DropdownButtonFormField<String>(
                    initialValue: initialValueForDropdown,
                    items: parentsAvailable ? dropdownItems : null,
                    onChanged: parentsAvailable
                        ? (v) => setState(() {
                            selectedParent = v;
                          })
                        : null,
                    decoration: const InputDecoration(labelText: 'Parent'),
                    isExpanded: true,
                    hint: parentsAvailable
                        ? null
                        : const Text('No parent users found'),
                    disabledHint: parentsAvailable
                        ? null
                        : const Text('No parent users available'),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(null),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: () {
                  final uname = usernameCtrl.text.trim();
                  final email = emailCtrl.text.trim().toLowerCase();
                  final pwd = passwordCtrl.text;
                  if (uname.isEmpty || email.isEmpty || pwd.isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Username, email, and password are required',
                        ),
                      ),
                    );
                    return;
                  }
                  if (!email.contains('@')) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Please enter a valid email'),
                      ),
                    );
                    return;
                  }
                  if (!parentsAvailable ||
                      selectedParent == null ||
                      selectedParent!.isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Please select a parent')),
                    );
                    return;
                  }
                  Navigator.of(ctx).pop({
                    'username': uname,
                    'email': email,
                    'password': pwd,
                    'parent_id': selectedParent!,
                  });
                },
                child: const Text('Add'),
              ),
            ],
          );
        },
      ),
    );

    // Always dispose controllers after the dialog closes.
    usernameCtrl.dispose();
    emailCtrl.dispose();
    passwordCtrl.dispose();

    if (result == null) return;

    try {
      final username = result['username'] ?? '';
      final email = result['email'] ?? '';
      final password = result['password'] ?? '';
      final parentId = result['parent_id'] ?? '';

      if (username.isEmpty ||
          email.isEmpty ||
          password.isEmpty ||
          parentId.isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Missing required fields.')),
          );
        }
        return;
      }

      // NOTE: This is VPN-user management. We intentionally insert into `vpn_users`.
      // Column names vary across deployments, so we use common fields already referenced elsewhere in the app.
      await _supabase.from('vpn_users').insert({
        'username': username,
        'email': email,
        'password_hash': password,
        'parent_id': parentId,
        'is_active': true,
      });

      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('User "$username" added')));
      }

      // Refresh the list so the new user appears.
      await _fetchUsers();
    } catch (e) {
      if (kDebugMode) {
        debugPrint('addUser error: $e');
      }
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Failed to add user: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // Tab controller is created in initState and updated when profile/role loads.
    final tabController = _tabController;
    if (tabController == null) {
      // Extremely defensive: should not happen, but avoids null crashes.
      return const SizedBox.shrink();
    }
    final isAdmin = _isAdminRole(_myUser);

    // Responsive: phone uses bottom navigation, wide/web uses left navigation rail
    final isPhone = MediaQuery.of(context).size.width < 700;

    final content = /*_loading ? const Center(child: CircularProgressIndicator()) :*/
        TabBarView(
          controller: tabController,
          children: <Widget>[
            UsersTab(
              users: _users,
              online: _online,
              lastUpdated: _lastUpdated,
              onRefresh: _fetchUsers,
              onUserTap: _openUserProfile,
              onAddUser: _onAddUser,
              loading: _loading,
            ),
            OnlineTab(
              online: _online,
              users: _users,
              onRefresh: _fetchOnline,
              onUserMatched: _openUserProfile,
              loading: _loading,
            ),
            if (isAdmin)
              AppUsersTab(
                appUsers: _appUsers,
                onRefresh: _fetchAppUsers,
                onUserTap: _openAppUserProfile,
                loading: _loading,
              ),
            MyProfileTab(
              myUser: _myUser,
              loading: _profileLoading,
              onRetry: _loadMyProfile,
              onOpenFullProfile: (u) => _openUserProfile(u),
              onLogout: _signOut,
            ),
          ],
        );

    if (isPhone) {
      return WillPopScope(
        onWillPop: () async => false,
        child: Scaffold(
          appBar: AppBar(
            automaticallyImplyLeading: false,
            title: const Text('GeoLink CMS'),
            actions: [
              IconButton(
                onPressed: _refreshAll,
                icon: const Icon(Icons.refresh),
              ),
              // Removed the Add user button from the app bar (phones)
            ],
          ),
          body: content,
          floatingActionButton: tabController.index == 0
              ? FloatingActionButton(
                  onPressed: _onAddUser,
                  child: const Icon(Icons.add),
                  tooltip: 'Add user',
                )
              : null,
          bottomNavigationBar: Container(
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(
                  color: Theme.of(context).colorScheme.primary,
                  width: 2,
                ),
              ),
            ),
            child: BottomNavigationBar(
              currentIndex: tabController.index,
              onTap: (i) {
                tabController.animateTo(i);
              },
              type: BottomNavigationBarType.fixed,
              items: [
                const BottomNavigationBarItem(
                  icon: Icon(Icons.person),
                  label: 'All Users',
                ),
                const BottomNavigationBarItem(
                  icon: Icon(Icons.cloud_queue),
                  label: 'Online Users',
                ),
                if (isAdmin)
                  const BottomNavigationBarItem(
                    icon: Icon(Icons.manage_accounts),
                    label: 'App Users',
                  ),
                const BottomNavigationBarItem(
                  icon: Icon(Icons.person_outline),
                  label: 'My Profile',
                ),
              ],
            ),
          ),
        ),
      );
    }

    // Web / wide layout: left navigation rail + content
    return WillPopScope(
      onWillPop: () async => false,
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: const Text('GeoLink CMS'),
          actions: [
            IconButton(onPressed: _refreshAll, icon: const Icon(Icons.refresh)),
            // Removed the Add user button from the app bar (wide/web)
          ],
        ),
        body: Row(
          children: [
            NavigationRail(
              selectedIndex: tabController.index,
              onDestinationSelected: (i) => tabController.animateTo(i),
              labelType: NavigationRailLabelType.all,
              destinations: [
                const NavigationRailDestination(
                  icon: Icon(Icons.person),
                  label: Text('All Users'),
                ),
                const NavigationRailDestination(
                  icon: Icon(Icons.cloud_queue),
                  label: Text('Online Users'),
                ),
                if (isAdmin)
                  const NavigationRailDestination(
                    icon: Icon(Icons.manage_accounts),
                    label: Text('App Users'),
                  ),
                const NavigationRailDestination(
                  icon: Icon(Icons.person_outline),
                  label: Text('My Profile'),
                ),
              ],
            ),
            const VerticalDivider(width: 1),
            Expanded(child: content),
          ],
        ),
        // Add the floating action button for wide/web layout as well (shown only on the All Users tab)
        floatingActionButton: tabController.index == 0
            ? FloatingActionButton(
                onPressed: _onAddUser,
                child: const Icon(Icons.add),
                tooltip: 'Add user',
              )
            : null,
      ),
    );
  }
}
