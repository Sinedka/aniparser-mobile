import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/core_api.dart';
import '../../core/failure_message.dart';

class DeleteAccountPage extends StatefulWidget {
  const DeleteAccountPage(this.core, this.email, this.providers, {super.key});
  final CoreCall core;
  final String email;
  final List providers;
  @override
  State<DeleteAccountPage> createState() => _DeleteAccountState();
}

class _DeleteAccountState extends State<DeleteAccountPage> {
  final address = TextEditingController(), password = TextEditingController();
  bool busy = false;
  String? error;
  String method = 'password';
  bool get matched =>
      widget.email.isNotEmpty &&
      address.text.trim().toLowerCase() == widget.email.toLowerCase();
  @override
  void dispose() {
    address.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> erase() async {
    if (busy || !matched) return;
    final agree = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('Удалить аккаунт навсегда?'),
        content: Text(
          'Аккаунт ${widget.email} и его облачную библиотеку нельзя будет восстановить.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.red.shade300,
              foregroundColor: Colors.black,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Удалить навсегда'),
          ),
        ],
      ),
    );
    if (!mounted || agree != true) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final data = <String, dynamic>{'confirm': true, 'email': widget.email};
      if (method == 'password') {
        data['password'] = password.text;
        password.clear();
      } else {
        final start = await widget.core('beginOAuth', {
          'provider': method,
          'for_deletion': true,
        });
        if (!mounted) return;
        final code = await const MethodChannel('aniparser/ipc')
            .invokeMapMethod<String, String>('openOAuth', start['url'])
            .timeout(const Duration(minutes: 5));
        if (!mounted) return;
        if (code == null) {
          error = 'Подтверждение отменено.';
          return;
        }
        data['code'] = code['code'];
        data['state'] = code['state'];
      }
      final result = await widget.core('deleteAccount', data);
      if (!mounted) return;
      if (result is! RecordData || result['signed_in'] != false) {
        throw const CoreFailure('Unconfirmed', 502);
      }
      Navigator.pop(context, result);
    } catch (e) {
      error = switch (e is CoreFailure ? e.status : null) {
        401 => 'Сессия истекла. Войдите заново.',
        400 || 403 =>
          method == 'password'
              ? 'Проверьте почту и пароль.'
              : 'Выберите тот же аккаунт, с которым входили в AniParser.',
        429 => 'Слишком много попыток. Попробуйте позже.',
        _ => 'Сервер не подтвердил удаление. Проверьте соединение и состояние аккаунта.',
      };
    } finally {
      if (mounted)
        setState(() {
          busy = false;
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final canDelete =
        !busy && matched && (method != 'password' || password.text.isNotEmpty);
    return PopScope(
      canPop: !busy,
      child: Scaffold(
        appBar: AppBar(title: const Text('Удаление аккаунта')),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(
                'Это действие необратимо',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              const Text(
                'Сервер удалит профиль, историю, списки, прогресс и настройки. Все сеансы завершатся.',
              ),
              const SizedBox(height: 12),
              const Text(
                'На этом устройстве останутся гостевая библиотека и загрузки. Локальные копии на других устройствах могут сохраниться.',
              ),
              const SizedBox(height: 22),
              Text('Введите адрес ${widget.email}'),
              const SizedBox(height: 10),
              TextField(
                controller: address,
                enabled: !busy,
                autocorrect: false,
                keyboardType: TextInputType.emailAddress,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'Электронная почта',
                ),
              ),
              const SizedBox(height: 16),
              if (widget.providers.isNotEmpty) ...[
                const Text('Способ подтверждения'),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final item in ['password', 'google', 'github'])
                      if (item == 'password' || widget.providers.contains(item))
                        ChoiceChip(
                          label: Text(
                            item == 'password'
                                ? 'Пароль'
                                : item == 'google'
                                ? 'Google'
                                : 'GitHub',
                          ),
                          selected: method == item,
                          onSelected: busy
                              ? null
                              : (_) => setState(() {
                                  method = item;
                                  password.clear();
                                  error = null;
                                }),
                        ),
                  ],
                ),
                const SizedBox(height: 12),
              ],
              if (method == 'password')
                TextField(
                  controller: password,
                  enabled: !busy,
                  obscureText: true,
                  enableSuggestions: false,
                  autocorrect: false,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Пароль AniParser',
                  ),
                )
              else
                const Text(
                  'После подтверждения откроется браузер. Выберите привязанный аккаунт и вернитесь в AniParser для завершения удаления.',
                ),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    error!,
                    style: TextStyle(color: Colors.red.shade200),
                  ),
                ),
              const SizedBox(height: 24),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.red.shade300,
                  foregroundColor: Colors.black,
                ),
                onPressed: canDelete ? erase : null,
                child: Text(busy ? 'Подождите…' : 'Удалить аккаунт'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
