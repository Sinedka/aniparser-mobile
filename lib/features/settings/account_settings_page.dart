import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../shared/widgets/adaptive_form_dialog.dart';

import '../../core/core_api.dart';
import '../../core/failure_message.dart';
import '../account/auth_captcha.dart';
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
  RecordData identity = {};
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
      if (!mounted) return;
      account = result as RecordData;
      if (account?['signed_in'] == true && account?['status'] != 'expired') {
        try {
          final options = await widget.core('getIdentityStatus', {});
          if (mounted && options is RecordData) identity = options;
        } catch (_) {
          // Older or offline servers still allow account settings.
        }
      } else {
        identity = {};
      }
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

  Future<void> changeIdentity({required bool emailChange}) async {
    if (busy || account?['status'] == 'expired') return;
    final proof = await showDialog<RecordData>(
      context: context,
      builder: (_) => _IdentityProofDialog(emailChange: emailChange),
    );
    if (!mounted || proof == null) return;
    setState(() {
      busy = true;
      message = null;
    });
    try {
      if (emailChange) {
        final result = await authCall(widget.core, 'requestEmailChange', proof);
        if (result is! RecordData || result['requested'] != true) {
          throw const CoreFailure('Unconfirmed', 502);
        }
        if (mounted) {
          message = 'Если новый адрес доступен, на него придёт письмо. После подтверждения войдите заново. Библиотека останется.';
        }
      } else {
        final start = await widget.core('beginGoogleLink', {});
        if (!mounted) return;
        final code = await const MethodChannel('aniparser/ipc')
            .invokeMapMethod<String, String>('openOAuth', start['url'])
            .timeout(const Duration(minutes: 5));
        if (!mounted) return;
        if (code == null) {
          message = 'Привязка отменена.';
          return;
        }
        final result = await widget.core('finishGoogleLink', {
          ...code,
          ...proof,
        });
        if (result is! RecordData || result['google_linked'] != true) {
          throw const CoreFailure('Unconfirmed', 502);
        }
        if (mounted) {
          identity = result;
          message = 'Google привязан. Можно входить обоими способами.';
        }
      }
    } catch (error) {
      if (!mounted) return;
      message = switch (error is CoreFailure ? error.status : null) {
        400 || 403 =>
          emailChange
              ? 'Проверьте новый адрес и текущий пароль AniParser.'
              : 'Проверьте пароль AniParser и Google-аккаунт.',
        409 => 'Этот Google-аккаунт уже используется или привязан к другому профилю.',
        401 => 'Сессия истекла. Войдите заново.',
        428 => 'Не удалось пройти проверку. Повторите позже.',
        429 => 'Слишком много попыток. Попробуйте позже.',
        499 => 'Проверка отменена.',
        _ => 'Не удалось выполнить действие. Проверьте подключение.',
      };
    } finally {
      proof.clear();
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> resetIdentityPassword() async {
    final address = account?['email'];
    if (busy || address is! String || address.isEmpty) return;
    setState(() {
      busy = true;
      message = null;
    });
    try {
      await authCall(widget.core, 'requestPasswordReset', {'email': address});
      if (mounted) {
        message = 'Проверьте почту. После смены пароля нужно войти заново.';
      }
    } catch (error) {
      if (mounted) {
        message = switch (error is CoreFailure ? error.status : null) {
          429 => 'Слишком много попыток. Попробуйте позже.',
          499 => 'Проверка отменена.',
          _ => 'Не удалось отправить письмо. Повторите позже.',
        };
      }
    } finally {
      if (mounted) setState(() => busy = false);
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
      identity = {};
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
              if (identity['email_change_available'] == true ||
                  identity['google_available'] == true) ...[
                const SizedBox(height: 12),
                Card(
                  margin: EdgeInsets.zero,
                  child: Column(
                    children: [
                      if (identity['email_change_available'] == true) ...[
                        ListTile(
                          leading: const Icon(Icons.alternate_email),
                          title: const Text('Сменить электронную почту'),
                          subtitle: const Text('Подтверждение нового адреса'),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: busy || account?['status'] == 'expired'
                              ? null
                              : () => changeIdentity(emailChange: true),
                        ),
                        ListTile(
                          leading: const Icon(Icons.password),
                          title: const Text('Задать или восстановить пароль'),
                          subtitle: const Text('Письмо на текущую почту'),
                          onTap: busy || account?['status'] == 'expired'
                              ? null
                              : resetIdentityPassword,
                        ),
                      ],
                      if (identity['google_available'] == true)
                        ListTile(
                          leading: const Icon(Icons.link_outlined),
                          title: Text(
                            identity['google_linked'] == true
                                ? 'Google привязан'
                                : 'Привязать Google',
                          ),
                          subtitle: const Text('Вход в тот же профиль'),
                          trailing: Icon(
                            identity['google_linked'] == true
                                ? Icons.check_circle_outline
                                : Icons.chevron_right,
                          ),
                          onTap:
                              busy ||
                                  identity['google_linked'] == true ||
                                  account?['status'] == 'expired'
                              ? null
                              : () => changeIdentity(emailChange: false),
                        ),
                    ],
                  ),
                ),
              ],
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

class _IdentityProofDialog extends StatefulWidget {
  const _IdentityProofDialog({required this.emailChange});
  final bool emailChange;

  @override
  State<_IdentityProofDialog> createState() => _IdentityProofDialogState();
}

class _IdentityProofDialogState extends State<_IdentityProofDialog> {
  final address = TextEditingController(), password = TextEditingController();

  @override
  void dispose() {
    address.dispose();
    password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final canSubmit =
        password.text.length >= 8 &&
        (!widget.emailChange || address.text.trim().contains('@'));
    return AdaptiveFormDialog(
      title: widget.emailChange
          ? 'Сменить электронную почту'
          : 'Привязать Google',
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.emailChange
                ? 'На новый адрес придёт письмо. Для подтверждения потребуется текущий пароль; все устройства выйдут из аккаунта.'
                : 'Подтвердите текущий пароль, затем выберите Google-аккаунт в браузере. Ваши данные не изменятся.',
          ),
          const SizedBox(height: 12),
          if (widget.emailChange) ...[
            LabeledFormField(
              label: 'Новая почта',
              child: TextField(
                controller: address,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                textInputAction: TextInputAction.next,
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(height: 12),
          ],
          LabeledFormField(
            label: 'Текущий пароль AniParser',
            child: TextField(
              controller: password,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              onChanged: (_) => setState(() {}),
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'Входили только через Google? Сначала задайте пароль через восстановление.',
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Отмена'),
        ),
        FilledButton(
          onPressed: canSubmit
              ? () => Navigator.pop(context, <String, dynamic>{
                  'password': password.text,
                  if (widget.emailChange) 'newEmail': address.text.trim(),
                })
              : null,
          child: Text(widget.emailChange ? 'Отправить письмо' : 'Продолжить'),
        ),
      ],
    );
  }
}
