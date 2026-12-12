import 'package:cryptography/cryptography.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'services/history_sync_service.dart';
import 'services/history_vault.dart';

class AccountSyncPage extends StatefulWidget {
  const AccountSyncPage({
    super.key,
    required this.client,
    required this.vault,
    required this.deviceId,
    this.onAccountChanged,
  });

  final SupabaseClient? client;
  final HistoryVault vault;
  final String deviceId;
  final Future<void> Function()? onAccountChanged;

  @override
  State<AccountSyncPage> createState() => _AccountSyncPageState();
}

class _AccountSyncPageState extends State<AccountSyncPage> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _vaultPassphrase = TextEditingController();
  bool _createAccount = false;
  bool _busy = false;
  SecretKey? _accountKey;
  String? _message;
  bool _messageIsError = false;

  SupabaseClient? get _client => widget.client;
  User? get _user => _client?.auth.currentUser;

  @override
  void initState() {
    super.initState();
    _loadSavedVaultKey();
  }

  Future<void> _loadSavedVaultKey() async {
    if (_user == null) return;
    try {
      final saved = await widget.vault.loadSavedAccountKey();
      if (mounted && saved != null) setState(() => _accountKey = saved);
    } catch (_) {
      // The user can unlock the vault manually if secure storage is unavailable.
    }
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _vaultPassphrase.dispose();
    super.dispose();
  }

  Future<void> _authenticate() async {
    final client = _client;
    if (client == null) return;
    if (_email.text.trim().isEmpty || _password.text.isEmpty) {
      _showMessage('Enter your email and account password.', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      if (_createAccount) {
        final response = await client.auth.signUp(
          email: _email.text.trim(),
          password: _password.text,
        );
        if (response.session == null) {
          _showMessage('Check your email to confirm the new account, then sign in.');
        } else {
          _showMessage('Account created. Now set your private vault passphrase.');
          await widget.onAccountChanged?.call();
        }
      } else {
        await client.auth.signInWithPassword(
          email: _email.text.trim(),
          password: _password.text,
        );
        _showMessage('Signed in. Unlock your encrypted history vault.');
        await widget.onAccountChanged?.call();
      }
    } catch (error) {
      _showMessage('Account request failed: $error', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _unlockVault() async {
    if (_client == null || _user == null) return;
    setState(() => _busy = true);
    try {
      final key = await widget.vault.unlockCloudVault(_vaultPassphrase.text);
      if (!mounted) return;
      setState(() => _accountKey = key);
      _showMessage('Private vault unlocked on this device.');
    } catch (error) {
      _showMessage('Vault could not be unlocked: $error', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _syncHistory() async {
    final client = _client;
    final key = _accountKey;
    if (client == null || key == null) return;
    setState(() => _busy = true);
    try {
      final user = client.auth.currentUser;
      if (user == null) throw StateError('Sign in before syncing private history.');
      // Always resolve the local file and key from the currently signed-in
      // account. Never upload a previous account's or guest's local history.
      final accountStore = EncryptedHistoryStore(widget.vault, scopeId: user.id);
      final accountLocalKey = await widget.vault.loadOrCreateLocalKey(scopeId: user.id);
      final before = await accountStore.readAll(accountLocalKey);
      final sync = PrivateHistorySyncService(
        client: client,
        vault: widget.vault,
        localStore: accountStore,
      );
      await sync.sync(
        localKey: accountLocalKey,
        accountVaultKey: key,
        deviceId: widget.deviceId,
      );
      final after = await accountStore.readAll(accountLocalKey);
      _showMessage('Private sync complete. ${after.length} history records are available on this device (before sync: ${before.length}).');
      await widget.onAccountChanged?.call();
    } catch (error) {
      _showMessage('Sync failed. Local history is unchanged where possible. $error', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signOut() async {
    final client = _client;
    if (client == null) return;
    setState(() => _busy = true);
    try {
      final signedOutUserId = client.auth.currentUser?.id;
      await client.auth.signOut();
      await widget.vault.forgetSavedAccountKey(userId: signedOutUserId);
      if (mounted) setState(() => _accountKey = null);
      await widget.onAccountChanged?.call();
      _showMessage('Signed out. Encrypted local history remains on this device.');
    } catch (error) {
      _showMessage('Sign out failed: $error', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showMessage(String value, {bool error = false}) {
    if (!mounted) return;
    setState(() {
      _message = value;
      _messageIsError = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final client = _client;
    final user = _user;
    return Scaffold(
      appBar: AppBar(title: const Text('Private account & sync')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const Icon(Icons.shield_outlined, size: 42),
            const SizedBox(height: 12),
            const Text(
              'Your history stays private to your account',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            const Text(
              'Market data and analysis run on this device. Optional sync uploads only encrypted history. Other users cannot view your records.',
              style: TextStyle(color: Colors.white70, height: 1.4),
            ),
            const SizedBox(height: 20),
            if (client == null)
              _notice(
                'Private cloud sync is not configured in this build. Local app features can work without your Ubuntu server. Configure the Supabase project URL and publishable key at build time to enable account sync.',
              )
            else if (user == null) ...[
              TextField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                decoration: const InputDecoration(labelText: 'Email address'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _password,
                obscureText: true,
                autofillHints: _createAccount
                    ? const [AutofillHints.newPassword]
                    : const [AutofillHints.password],
                decoration: const InputDecoration(labelText: 'Account password'),
              ),
              const SizedBox(height: 14),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _createAccount,
                onChanged: _busy ? null : (value) => setState(() => _createAccount = value),
                title: const Text('Create a new account'),
              ),
              FilledButton(
                onPressed: _busy ? null : _authenticate,
                child: Text(_busy
                    ? 'Please wait…'
                    : (_createAccount ? 'Create private account' : 'Sign in')),
              ),
            ] else ...[
              _notice('Signed in as ${user.email ?? user.id}.'),
              const SizedBox(height: 14),
              TextField(
                controller: _vaultPassphrase,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Private vault passphrase',
                  helperText: 'Use at least 12 characters. This is separate from your account password.',
                ),
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _busy ? null : _unlockVault,
                child: const Text('Unlock encrypted history'),
              ),
              if (_accountKey != null) ...[
                const SizedBox(height: 10),
                FilledButton.icon(
                  onPressed: _busy ? null : _syncHistory,
                  icon: const Icon(Icons.sync),
                  label: const Text('Sync my devices'),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Keep your vault passphrase safe. It is never sent to the sync service. If you lose it, encrypted cloud history cannot be decrypted.',
                  style: TextStyle(color: Colors.orangeAccent, fontSize: 12, height: 1.4),
                ),
              ],
              const SizedBox(height: 14),
              OutlinedButton(
                onPressed: _busy ? null : _signOut,
                child: const Text('Sign out'),
              ),
            ],
            if (_message != null) ...[
              const SizedBox(height: 18),
              _notice(_message!, error: _messageIsError),
            ],
            if (_busy) const Padding(
              padding: EdgeInsets.only(top: 16),
              child: Center(child: CircularProgressIndicator()),
            ),
          ],
        ),
      ),
    );
  }

  Widget _notice(String message, {bool error = false}) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: error ? const Color(0xFF3B2528) : const Color(0xFF172D2A),
      borderRadius: BorderRadius.circular(12),
      border: Border.all(
        color: error ? const Color(0xFF744047) : const Color(0xFF285A4D),
      ),
    ),
    child: Text(message, style: const TextStyle(height: 1.4)),
  );
}
