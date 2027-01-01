import 'package:material_ui/material_ui.dart';

import '../../core/core_api.dart';
import '../../shared/widgets/page_header.dart';
import '../account/account_date.dart';
import '../account/delete_account.dart';
import '../account/profile_editor.dart';
import 'privacy_page.dart';

class AccountSettingsPage extends StatefulWidget {
  const AccountSettingsPage(this.core, {super.key, required this.onSignedOut});
  final CoreCall core;
  final VoidCallback onSignedOut;

  @override
  State<AccountSettingsPage> createState() => _AccountSettingsState();
}

class _AccountSettingsState extends State<AccountSettingsPage> {
  RecordData? account;
  bool busy = false;
  String? message;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load([String? device]) async {
    setState(() {
      busy = true;
      message = null;
    });
    try {
      final result = device == null
          ? await widget.core('getAccount', {})
          : await widget.core('revokeDevice', {'device': device});
      if (mounted) account = result as RecordData;
    } catch (_) {
      message = device == null
          ? 'Не удалось загрузить данные аккаунта.'
          : 'Не удалось отвязать устройство. Проверьте подключение.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> editProfile() async {
    final result = await Navigator.push<RecordData>(
      context,
      MaterialPageRoute(
        builder: (_) => ProfileEditor(
          widget.core,
          account!['profile'] ?? <String, dynamic>{},
        ),
      ),
    );
    if (mounted && result != null) {
      setState(() {
        account = result;
        message = null;
      });
    }
  }

  Future<void> logout() async {
    setState(() {
      busy = true;
      message = null;
    });
    try {
      final result = await widget.core('logout', {}) as RecordData;
      if (!mounted) return;
      account = result;
      message = result['revocation_confirmed'] == false
          ? 'Вы вышли на этом устройстве. Сервер не подтвердил завершение сеанса. '
                'Откройте настройки аккаунта на другом устройстве и завершите этот сеанс.'
          : 'Вы вышли из аккаунта.';
      widget.onSignedOut();
    } catch (_) {
      message = 'Не удалось выйти из аккаунта. Повторите попытку.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> removeAccount() async {
    setState(() => busy = true);
    List providers = const [];
    try {
      final options = await widget.core('getAuthProviders', {});
      providers = options['providers'] ?? const [];
    } catch (_) {
      // Password confirmation remains available.
    }
    if (!mounted) return;
    final result = await Navigator.push<RecordData>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            DeleteAccountPage(widget.core, account!['email'] ?? '', providers),
      ),
    );
    if (!mounted) return;
    setState(() {
      busy = false;
      if (result != null) {
        account = result;
        message = result['cleanup_failed'] == true
            ? 'Аккаунт удалён с сервера. Не удалось полностью очистить данные устройства.'
            : 'Аккаунт удалён навсегда.';
      }
    });
    if (result != null) widget.onSignedOut();
  }

  @override
  Widget build(BuildContext context) {
    final profile = account?['profile'] as RecordData? ?? {};
    final devices = account?['devices'] as List? ?? const [];
    final theme = Theme.of(context);
    return Scaffold(
      appBar: const PageHeader('Аккаунт'),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (busy) const LinearProgressIndicator(),
            if (message != null) Text(message!),
            if (account == null) ...[
              if (!busy)
                TextButton(onPressed: load, child: const Text('Повторить')),
            ] else if (account!['signed_in'] != true) ...[
              if (message == null)
                const Text(
                  'Войдите в аккаунт на вкладке «Аккаунт» внизу экрана.',
                ),
            ] else ...[
              Card(
                margin: EdgeInsets.zero,
                child: ListTile(
                  leading: profileAvatar(
                    context,
                    profile['avatar'] ?? '',
                    radius: 24,
                  ),
                  title: Text(profile['display_name'] ?? 'Мой профиль'),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(account!['email'] ?? ''),
                      const SizedBox(height: 4),
                      Text(
                        'Редактировать профиль',
                        style: TextStyle(color: theme.colorScheme.primary),
                      ),
                    ],
                  ),
                  trailing: const Icon(Icons.edit_outlined),
                  onTap: busy ? null : editProfile,
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: busy ? null : logout,
                icon: const Icon(Icons.logout),
                label: const Text('Выйти из аккаунта'),
              ),
              const SizedBox(height: 24),
              Card(
                margin: EdgeInsets.zero,
                child: ListTile(
                  leading: const Icon(Icons.lock_outline),
                  title: const Text('Приватность'),
                  subtitle: const Text('Списки аниме и активность'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: busy
                      ? null
                      : () => Navigator.push<void>(
                          context,
                          MaterialPageRoute(
                            builder: (_) => PrivacyPage(widget.core),
                          ),
                        ),
                ),
              ),
              const SizedBox(height: 20),
              Text('Устройства', style: theme.textTheme.titleMedium),
              const SizedBox(height: 8),
              Card(
                margin: EdgeInsets.zero,
                child: Column(
                  children: [
                    if (devices.isEmpty)
                      const ListTile(title: Text('Нет привязанных устройств')),
                    for (final d in devices)
                      ListTile(
                        leading: Icon(
                          d['name'] == 'Android'
                              ? Icons.smartphone
                              : Icons.computer,
                        ),
                        title: Text(
                          d['current'] == true
                              ? '${d['name']} · Это устройство'
                              : d['name'],
                        ),
                        subtitle: Text(accountDate(d['seen'])),
                        trailing: d['current'] == true
                            ? null
                            : IconButton(
                                tooltip: 'Отвязать устройство',
                                icon: const Icon(Icons.link_off),
                                onPressed: busy ? null : () => load(d['id']),
                              ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              TextButton.icon(
                onPressed: busy ? null : removeAccount,
                style: TextButton.styleFrom(
                  foregroundColor: theme.colorScheme.error,
                ),
                icon: const Icon(Icons.delete_outline),
                label: const Text('Удалить аккаунт'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
