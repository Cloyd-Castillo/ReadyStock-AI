import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api/api_service.dart';
import '../models/models.dart';
import '../utils/format.dart';
import '../utils/strings.dart';
import '../utils/ui_helpers.dart';

/// F8/F9 "Family Sync": optional account, household, and sync status.
class AccountScreen extends StatefulWidget {
  /// Defaults to the app's engine; tests pass their own.
  final SyncEngine? engine;

  const AccountScreen({super.key, this.engine});

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  final _server = TextEditingController();
  final _email = TextEditingController();
  final _name = TextEditingController();
  final _password = TextEditingController();
  final _householdName = TextEditingController();
  final _code = TextEditingController();

  SyncAccount? account;
  SyncStatus? status;
  bool loading = true;
  bool busy = false;
  bool registering = false;
  String? error;

  /// Field errors from checking the form before sending it.
  Map<String, String> fieldErrors = {};

  SyncEngine? get _engine => widget.engine ?? ApiService.sync;

  @override
  void initState() {
    super.initState();
    _load(refresh: true);
  }

  @override
  void dispose() {
    for (final c in [
      _server,
      _email,
      _name,
      _password,
      _householdName,
      _code,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load({bool refresh = false}) async {
    try {
      final current = await ApiService.instance.getSyncAccount();
      final syncStatus = await ApiService.instance.getSyncStatus();
      if (!mounted) return;
      setState(() {
        account = current;
        status = syncStatus;
        loading = false;
        if (current != null && _server.text.isEmpty) {
          _server.text = current.serverUrl;
        }
      });
      // Member list and household may have changed on another phone.
      if (refresh && current != null) await _refreshQuietly();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        loading = false;
        error = e.message;
      });
    }
  }

  Future<void> _refreshQuietly() async {
    try {
      await _engine?.refreshAccount();
      await _load();
    } on SyncException catch (e) {
      // Offline is normal; a signed-out session shows the sign-in form.
      if (e.kind == SyncError.signedOut) await _load();
    }
  }

  String _errorText(SyncError kind) => switch (kind) {
    SyncError.offline => tr('family.error.offline'),
    SyncError.badUrl => tr('family.error.badUrl'),
    SyncError.signedOut => tr('family.error.signedOut'),
    SyncError.badLogin => tr('family.error.badLogin'),
    SyncError.emailTaken => tr('family.error.emailTaken'),
    SyncError.badCode => tr('family.error.badCode'),
    SyncError.household => tr('family.error.household'),
    SyncError.tooMany => tr('family.error.tooMany'),
    SyncError.invalid => tr('family.error.invalid'),
    SyncError.server => tr('family.error.server'),
  };

  /// Runs one action with a spinner; shows its error, then reloads.
  Future<void> _run(Future<void> Function(SyncEngine engine) action) async {
    final engine = _engine;
    if (engine == null || busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await action(engine);
    } on SyncException catch (e) {
      if (mounted) setState(() => error = _errorText(e.kind));
    } on ApiException catch (e) {
      if (mounted) setState(() => error = e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
    await _load();
  }

  // ---- signing in -------------------------------------------------------------

  static final _emailPattern = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

  bool _checkSignInForm() {
    final errors = <String, String>{};
    if (SyncApi.normalizeUrl(_server.text) == null) {
      errors['server'] = tr('family.error.badUrl');
    }
    if (!_emailPattern.hasMatch(_email.text.trim())) {
      errors['email'] = tr('family.error.email');
    }
    if (registering && _name.text.trim().isEmpty) {
      errors['name'] = tr('family.error.name');
    }
    final length = _password.text.length;
    if (length < (registering ? 8 : 1) || length > 128) {
      errors['password'] = tr('family.error.password');
    }
    setState(() => fieldErrors = errors);
    return errors.isEmpty;
  }

  Future<void> _submitSignIn() async {
    if (!_checkSignInForm()) return;
    await _run((engine) async {
      if (registering) {
        await engine.register(
          _server.text,
          email: _email.text.trim(),
          name: _name.text.trim(),
          password: _password.text,
        );
      } else {
        await engine.login(
          _server.text,
          email: _email.text.trim(),
          password: _password.text,
        );
      }
      _password.clear();
    });
  }

  // ---- household -----------------------------------------------------------------

  Future<void> _createHousehold() async {
    final name = _householdName.text.trim();
    if (name.isEmpty || name.length > 60) {
      setState(() => fieldErrors = {'household': tr('family.error.name')});
      return;
    }
    setState(() => fieldErrors = {});
    await _run((engine) => engine.createHousehold(name));
  }

  Future<void> _joinHousehold() async {
    final code = _code.text.replaceAll(RegExp(r'\s+'), '').toUpperCase();
    if (!RegExp(r'^[A-Z0-9]{6}$').hasMatch(code)) {
      setState(() => fieldErrors = {'code': tr('family.error.code')});
      return;
    }
    setState(() => fieldErrors = {});
    await _run((engine) => engine.joinHousehold(code));
  }

  Future<void> _syncNow() => _run((engine) async {
    await engine.syncNow();
    if (mounted) showMessage(context, tr('family.synced'));
  });

  Future<void> _confirmLeave() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(tr('family.leaveTitle')),
        content: Text(tr('family.leaveBody')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(tr('common.cancel')),
          ),
          TextButton(
            key: const ValueKey('family-leave-confirm'),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(
              tr('family.leave'),
              style: const TextStyle(color: kRed),
            ),
          ),
        ],
      ),
    );
    if (yes == true) await _run((engine) => engine.leaveHousehold());
  }

  Future<void> _copyCode(String code) async {
    await Clipboard.setData(ClipboardData(text: code));
    if (mounted) showMessage(context, tr('family.codeCopied'));
  }

  // ---- drawing ----------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5FAFC),
      appBar: AppBar(
        backgroundColor: kNavy,
        foregroundColor: Colors.white,
        title: Text(tr('family.title')),
        centerTitle: true,
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                if (error != null) _errorBox(error!),
                ...switch (account) {
                  null => _signInForm(),
                  SyncAccount(household: null) => _noHousehold(account!),
                  _ => _householdView(account!, account!.household!),
                },
              ],
            ),
    );
  }

  Widget _errorBox(String text) => Container(
    key: const ValueKey('family-error'),
    margin: const EdgeInsets.only(bottom: 16),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: const Color(0xFFFBE3E3),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Text(text, style: const TextStyle(color: kRed)),
  );

  Widget _field(
    String key,
    TextEditingController controller,
    String label, {
    String? hint,
    String? helper,
    bool obscure = false,
    TextInputType? keyboard,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextField(
      key: ValueKey('family-$key'),
      controller: controller,
      obscureText: obscure,
      keyboardType: keyboard,
      autocorrect: false,
      enabled: !busy,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        helperText: helper,
        helperMaxLines: 2,
        errorText: fieldErrors[key],
        border: const OutlineInputBorder(),
      ),
    ),
  );

  Widget _button(String key, String label, VoidCallback onPressed) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: FilledButton(
      key: ValueKey('family-$key'),
      onPressed: busy ? null : onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: kNavy,
        minimumSize: const Size.fromHeight(48),
      ),
      child: busy
          ? const SizedBox(
              height: 20,
              width: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Text(label),
    ),
  );

  Widget _text(String text, {bool bold = false}) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Text(
      text,
      style: TextStyle(
        fontSize: bold ? 16 : 14,
        fontWeight: bold ? FontWeight.bold : FontWeight.normal,
        color: bold ? kNavy : Colors.black87,
      ),
    ),
  );

  List<Widget> _signInForm() => [
    _text(tr('family.intro')),
    SegmentedButton<bool>(
      key: const ValueKey('family-mode'),
      segments: [
        ButtonSegment(value: false, label: Text(tr('family.haveAccount'))),
        ButtonSegment(value: true, label: Text(tr('family.newAccount'))),
      ],
      selected: {registering},
      onSelectionChanged: busy
          ? null
          : (value) => setState(() {
              registering = value.first;
              fieldErrors = {};
            }),
    ),
    const SizedBox(height: 16),
    _field(
      'server',
      _server,
      tr('family.serverUrl'),
      hint: tr('family.serverHint'),
      helper: tr('family.plainHttp'),
      keyboard: TextInputType.url,
    ),
    _field(
      'email',
      _email,
      tr('family.email'),
      keyboard: TextInputType.emailAddress,
    ),
    if (registering) _field('name', _name, tr('family.name')),
    _field('password', _password, tr('family.password'), obscure: true),
    _button(
      'submit',
      registering ? tr('family.register') : tr('family.signIn'),
      _submitSignIn,
    ),
  ];

  List<Widget> _noHousehold(SyncAccount a) => [
    _text(tr('family.signedInAs', {'name': a.name, 'email': a.email})),
    _text(tr('family.noHousehold')),
    _field('household', _householdName, tr('family.householdName')),
    _button('create', tr('family.create'), _createHousehold),
    const Divider(height: 32),
    _field('code', _code, tr('family.inviteCode')),
    _button('join', tr('family.join'), _joinHousehold),
    const SizedBox(height: 12),
    _signOutButton(),
  ];

  List<Widget> _householdView(SyncAccount a, HouseholdInfo h) {
    final last = status?.lastSyncedAt;
    final pending = status?.pending ?? 0;
    final syncError = _engine?.lastError;
    return [
      _text(tr('family.signedInAs', {'name': a.name, 'email': a.email})),
      Material(
        color: kCardBlue,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _text(tr('family.household', {'name': h.name}), bold: true),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      tr('family.shareCode', {'code': h.inviteCode}),
                      key: const ValueKey('family-invite-code'),
                    ),
                  ),
                  IconButton(
                    tooltip: tr('family.copyCode'),
                    icon: const Icon(Icons.copy, color: kNavy),
                    onPressed: () => _copyCode(h.inviteCode),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                tr('family.members'),
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              for (final m in h.members)
                Text(
                  m.role == 'owner'
                      ? tr('family.owner', {'name': m.name})
                      : m.name,
                ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 16),
      _text(
        last == null
            ? tr('family.neverSynced')
            : tr('family.lastSynced', {'time': formatTimestamp(last)}),
      ),
      if (pending > 0) _text(tr('family.pending', {'count': pending})),
      if (a.serverUrl.startsWith('http://'))
        Padding(
          key: const ValueKey('family-plain-http'),
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(
            children: [
              const Icon(Icons.lock_open, size: 18, color: Colors.black54),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  tr('family.plainHttp'),
                  style: const TextStyle(fontSize: 13, color: Colors.black54),
                ),
              ),
            ],
          ),
        ),
      if (syncError != null && error == null) _errorBox(_errorText(syncError)),
      _button('sync', tr('family.syncNow'), _syncNow),
      OutlinedButton(
        key: const ValueKey('family-leave'),
        onPressed: busy ? null : _confirmLeave,
        style: OutlinedButton.styleFrom(
          foregroundColor: kRed,
          minimumSize: const Size.fromHeight(48),
        ),
        child: Text(tr('family.leave')),
      ),
      const SizedBox(height: 12),
      _signOutButton(),
    ];
  }

  Widget _signOutButton() => TextButton(
    key: const ValueKey('family-signout'),
    onPressed: busy ? null : () => _run((engine) => engine.logout()),
    child: Text(tr('family.signOut')),
  );
}
