import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../shared/widgets/quick_links.dart';
import '../../core/core_api.dart';
import '../../core/failure_message.dart';

class AccountPage extends StatefulWidget {
  const AccountPage(
    this.core, {
    super.key,
    required this.active,
    required this.onProfile,
  });
  final CoreCall core;
  final bool active;
  final VoidCallback onProfile;
  @override
  State<AccountPage> createState() => _AccountState();
}

class _AccountState extends State<AccountPage> {
  final email = TextEditingController(), password = TextEditingController();
  RecordData state = {};
  bool busy = false,
      signup = false,
      merge = true,
      form = false,
      reading = false;
  String? message;
  Timer? timer;
  int generation = 0;
  @override
  void initState() {
    super.initState();
    refresh();
    timer = Timer.periodic(const Duration(seconds: 5), (_) => refresh());
  }

  @override
  void didUpdateWidget(AccountPage old) {
    super.didUpdateWidget(old);
    if (widget.active && !old.active) refresh();
  }

  Future<void> refresh() async {
    if (!widget.active || busy || reading) return;
    reading = true;
    final g = generation;
    try {
      final snapshot = await widget.core('getAccount', {});
      if (mounted && g == generation && snapshot is RecordData)
        setState(() => state = snapshot);
    } catch (_) {
      if (mounted && g == generation)
        setState(() => message = 'Не удалось получить данные профиля');
    } finally {
      reading = false;
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    email.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> action(String method, [RecordData args = const {}]) async {
    if (busy) return;
    generation++;
    setState(() {
      busy = true;
      message = null;
    });
    try {
      final result = await widget.core(method, args);
      if (!mounted) return;
      state = result as RecordData;
      if (['login', 'register', 'logout'].contains(method)) {
        password.clear();
        email.clear();
        form = false;
        widget.onProfile();
      }
      if (method.startsWith('request'))
        message =
            'Если почта настроена и адрес зарегистрирован, проверьте входящие.';
    } catch (e) {
      if (!mounted) return;
      message = switch (e is CoreFailure ? e.status : null) {
        429 => 'Слишком много попыток. Попробуйте чуть позже.',
        501 => 'Восстановление по почте пока недоступно.',
        503 => 'Не удалось открыть защищённое хранилище.',
        400 when method == 'register' =>
          'Проверьте адрес и пароль. Возможно, аккаунт уже создан.',
        400 || 401 => 'Проверьте адрес и пароль.',
        _ => 'Не удалось связаться с сервисом. Проверьте подключение.',
      };
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  String date(BuildContext context, int? t) {
    if (t == null || t == 0) return 'Ещё не выполнялась';
    final d = DateTime.fromMillisecondsSinceEpoch(t * 1000);
    final local = MaterialLocalizations.of(context);
    return '${local.formatShortDate(d)}, ${local.formatTimeOfDay(TimeOfDay.fromDateTime(d), alwaysUse24HourFormat: true)}';
  }

  Widget panel(BuildContext context) {
    final signed = state['signed_in'] == true;
    final status = switch (state['status']) {
      'error' => 'Не удалось обработать изменения. Данные сохранены локально.',
      'synced' => 'Синхронизировано',
      'syncing' => 'Синхронизация…',
      'offline' => 'Нет связи. Изменения сохранены на устройстве.',
      'limited' => 'Сервис занят. Повторим позже.',
      'expired' => 'Сессия завершена. Выйдите и войдите снова.',
      _ => 'Ожидание синхронизации',
    };
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (busy) const LinearProgressIndicator(),
            if (message != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(message!),
              ),
            if (signed) ...[
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.sync),
                title: Text(status),
                subtitle: Text(
                  'Последняя синхронизация\n${date(context, state['last_sync'])}',
                ),
              ),
              FilledButton.icon(
                onPressed: busy ? null : () => action('syncNow'),
                icon: const Icon(Icons.refresh),
                label: const Text('Синхронизировать сейчас'),
              ),
              if (state['smtp'] == true && state['verified'] != true)
                TextButton(
                  onPressed: busy ? null : () => action('requestVerification'),
                  child: const Text('Подтвердить почту'),
                ),
              const Divider(height: 32),
              Text(
                'Устройства',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              for (final d in state['devices'] ?? [])
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    d['name'] == 'Android' ? Icons.smartphone : Icons.computer,
                  ),
                  title: Text(
                    d['current'] == true
                        ? '${d['name']} · Это устройство'
                        : d['name'],
                  ),
                  subtitle: Text(date(context, d['seen'])),
                  trailing: d['current'] == true
                      ? null
                      : IconButton(
                          tooltip: 'Завершить сеанс',
                          icon: const Icon(Icons.logout),
                          onPressed: busy
                              ? null
                              : () =>
                                    action('revokeDevice', {'device': d['id']}),
                        ),
                ),
              OutlinedButton(
                onPressed: busy ? null : () => action('logout'),
                child: const Text('Выйти из аккаунта'),
              ),
            ] else if (!form) ...[
              FilledButton(
                onPressed: () => setState(() {
                  form = true;
                  signup = false;
                }),
                child: const Text('Войти'),
              ),
              TextButton(
                onPressed: () => setState(() {
                  form = true;
                  signup = true;
                }),
                child: const Text('Создать аккаунт'),
              ),
            ] else ...[
              TextField(
                controller: email,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                decoration: const InputDecoration(
                  labelText: 'Электронная почта',
                ),
              ),
              TextField(
                controller: password,
                obscureText: true,
                enableSuggestions: false,
                autocorrect: false,
                decoration: const InputDecoration(
                  labelText: 'Пароль',
                  helperText: 'От 8 до 72 байт',
                ),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Объединить с локальной библиотекой'),
                subtitle: const Text(
                  'При первом переносе. Локальная копия останется на устройстве.',
                ),
                value: merge,
                onChanged: (v) => setState(() => merge = v == true),
              ),
              FilledButton(
                onPressed: busy
                    ? null
                    : () => action(signup ? 'register' : 'login', {
                        'email': email.text.trim(),
                        'password': password.text,
                        'merge': merge,
                      }),
                child: Text(signup ? 'Зарегистрироваться' : 'Войти'),
              ),
              if (!signup)
                TextButton(
                  onPressed: busy
                      ? null
                      : () => action('requestPasswordReset', {
                          'email': email.text.trim(),
                        }),
                  child: const Text('Забыли пароль?'),
                ),
              TextButton(
                onPressed: busy
                    ? null
                    : () => setState(() {
                        signup = !signup;
                        message = null;
                      }),
                child: Text(signup ? 'Уже есть аккаунт' : 'Создать аккаунт'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        16 + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        const SizedBox(height: 12),
        Row(
          children: [
            CircleAvatar(
              radius: 28,
              backgroundColor: theme.colorScheme.primary.withValues(alpha: .15),
              child: Icon(
                Icons.person_outline_rounded,
                color: theme.colorScheme.primary,
                size: 32,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    state['email']?.toString().isNotEmpty == true
                        ? state['email']
                        : 'Локальный профиль',
                    style: theme.textTheme.titleLarge,
                  ),
                  Text(
                    state['signed_in'] == true
                        ? 'Библиотека и настройки плеера'
                        : 'История и списки на этом устройстве',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
        panel(context),
        const SizedBox(height: 12),
        const Card(margin: EdgeInsets.zero, child: QuickLinks()),
        const SizedBox(height: 12),
        Card(
          margin: EdgeInsets.zero,
          child: Column(
            children: [
              for (final (icon, label, tab) in [
                (Icons.history, 'История просмотра', 'history'),
                (Icons.favorite_border, 'Избранное', 'favorites'),
                (Icons.bookmark_border, 'В планах', 'planned'),
              ])
                ListTile(
                  leading: Icon(icon),
                  title: Text(label),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () =>
                      Navigator.pushNamed(context, '/library?tab=$tab'),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
