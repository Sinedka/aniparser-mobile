import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../shared/widgets/quick_links.dart';
import '../../core/core_api.dart';
import '../../core/failure_message.dart';
import 'profile_editor.dart';
import 'delete_account.dart';
import 'friends_page.dart';

class AccountPage extends StatefulWidget {
  const AccountPage(
    this.core, {
    super.key,
    required this.active,
    this.invite,
    required this.onProfile,
  });
  final CoreCall core;
  final bool active;
  final String? invite;
  final VoidCallback onProfile;
  @override
  State<AccountPage> createState() => _AccountState();
}

class _AccountState extends State<AccountPage> {
  final email = TextEditingController(), password = TextEditingController();
  RecordData state = {};
  RecordData options = {};
  bool visible = false;
  Future<void> loadOptions() async {
    try {
      final data = await widget.core('getAuthProviders', {});
      if (mounted && data is RecordData) setState(() => options = data);
    } catch (_) {
      /* Offline login screen still supports local navigation. */
    }
  }

  late String? pendingInvite = inviteCode(widget.invite ?? '');
  Future<void> showFriends() async {
    if (state['profile']?['username'] == null) {
      await editProfile();
      if (!mounted || state['profile']?['username'] == null) return;
    }
    final code = pendingInvite;
    await Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (_) => FriendsPage(widget.core, invite: code)),
    );
    if (mounted) {
      setState(() => pendingInvite = null);
      await refresh();
    }
  }

  Future<void> removeAccount() async {
    final result = await Navigator.push<RecordData>(
      context,
      MaterialPageRoute(
        builder: (_) => DeleteAccountPage(
          widget.core,
          state['email'] ?? '',
          options['providers'] ?? const [],
        ),
      ),
    );
    if (!mounted || result == null) return;
    generation++;
    setState(() {
      state = result;
      form = false;
      password.clear();
      email.clear();
      message = result['cleanup_failed'] == true
          ? 'Аккаунт удалён с сервера. Не удалось полностью очистить данные устройства.'
          : 'Аккаунт удалён навсегда.';
    });
    widget.onProfile();
  }

  Future<void> editProfile() async {
    final result = await Navigator.push<RecordData>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            ProfileEditor(widget.core, state['profile'] ?? <String, dynamic>{}),
      ),
    );
    if (mounted && result != null) {
      generation++;
      setState(() {
        state = result;
        message = null;
      });
    }
  }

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
    loadOptions();
    timer = Timer.periodic(const Duration(seconds: 5), (_) => refresh());
  }

  @override
  void didUpdateWidget(AccountPage old) {
    super.didUpdateWidget(old);
    if (widget.active && !old.active) {
      refresh();
      loadOptions();
    }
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
      if (method == 'beginOAuth') {
        if (!form) {
          final choice = await showDialog<bool>(
            context: context,
            builder: (context) => AlertDialog(
              title: const Text('Перенести библиотеку?'),
              content: const Text(
                'При первом входе объединим историю и списки с аккаунтом. Локальная копия останется на устройстве.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Без переноса'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Перенести'),
                ),
              ],
            ),
          );
          if (choice == null || !mounted) return;
          merge = choice;
        }
        final start = await widget.core(method, args);
        if (!mounted) return;
        final code = await const MethodChannel('aniparser/ipc')
            .invokeMapMethod<String, String>('openOAuth', start['url'])
            .timeout(const Duration(minutes: 5));
        if (code == null) {
          message = 'Вход отменён.';
          return;
        }
        method = 'finishOAuth';
        args = {...code, 'merge': merge};
      }
      final result = await widget.core(method, args);
      if (!mounted) return;
      state = result as RecordData;
      if (['login', 'register', 'finishOAuth', 'logout'].contains(method)) {
        visible = false;
        password.clear();
        email.clear();
        form = false;
        widget.onProfile();
        if (method == 'register' ||
            (method == 'finishOAuth' &&
                state['profile']?['username'] == null)) {
          await editProfile();
        }
      }
      if (method.startsWith('request'))
        message =
            'Если почта настроена и адрес зарегистрирован, проверьте входящие.';
    } catch (e) {
      if (!mounted) return;
      message = switch (e is CoreFailure ? e.status : null) {
        429 => 'Слишком много попыток. Попробуйте чуть позже.',
        501 when method == 'beginOAuth' => 'Этот способ входа пока недоступен.',
        501 => 'Восстановление по почте пока недоступно.',
        503 => 'Не удалось открыть защищённое хранилище.',
        400 when method == 'register' =>
          'Проверьте адрес и пароль. Возможно, аккаунт уже создан.',
        400 when method == 'finishOAuth' =>
          'Не удалось подтвердить вход. Повторите попытку.',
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
    String two(int value) => value.toString().padLeft(2, '0');
    return '${two(d.day)}.${two(d.month)}.${d.year} · ${two(d.hour)}:${two(d.minute)}';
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
                leading: Icon(
                  state['status'] == 'synced'
                      ? Icons.cloud_done_outlined
                      : Icons.sync,
                  color: Theme.of(context).colorScheme.primary,
                ),
                title: Text(status),
                subtitle: Text(
                  'Последняя синхронизация\n${date(context, state['last_sync'])}',
                ),
              ),
              FilledButton.icon(
                onPressed: busy ? null : () => action('syncNow'),
                icon: const Icon(Icons.refresh),
                label: Text(
                  MediaQuery.sizeOf(context).width < 360
                      ? 'Синхронизировать'
                      : 'Синхронизировать сейчас',
                  textAlign: TextAlign.center,
                ),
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
              TextButton(
                onPressed: busy ? null : removeAccount,
                style: TextButton.styleFrom(
                  foregroundColor: Colors.red.shade300,
                ),
                child: const Text('Удалить аккаунт'),
              ),
            ] else ...[
              for (final provider in ['google', 'github'])
                if ((options['providers'] as List?)?.contains(provider) == true)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(48, 48),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      icon: const Icon(Icons.open_in_new_rounded, size: 18),
                      onPressed: busy
                          ? null
                          : () => action('beginOAuth', {'provider': provider}),
                      label: Text(
                        provider == 'google'
                            ? 'Продолжить с Google'
                            : 'Продолжить с GitHub',
                      ),
                    ),
                  ),
              if (!form) ...[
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
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        signup ? 'Регистрация' : 'Вход по почте',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Закрыть',
                      onPressed: busy
                          ? null
                          : () => setState(() {
                              form = false;
                              password.clear();
                              message = null;
                            }),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: email,
                  keyboardType: TextInputType.emailAddress,
                  autocorrect: false,
                  decoration: const InputDecoration(
                    labelText: 'Электронная почта',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: password,
                  obscureText: !visible,
                  enableSuggestions: false,
                  autocorrect: false,
                  decoration: InputDecoration(
                    suffixIcon: IconButton(
                      tooltip: visible ? 'Скрыть пароль' : 'Показать пароль',
                      onPressed: () => setState(() => visible = !visible),
                      icon: Icon(
                        visible
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                      ),
                    ),
                    labelText: 'Пароль',
                    helperText: signup ? 'Минимум 8 символов' : null,
                  ),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Перенести библиотеку'),
                  subtitle: const Text('Копия останется на устройстве.'),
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
                if (!signup && options['smtp'] == true)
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
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final signed = state['signed_in'] == true;
    final profile = state['profile'] as RecordData? ?? {};
    final handle = profile['username'] as String? ?? '';
    return ListView(
      key: ValueKey(signed),
      primary: false,
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        88 + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        const SizedBox(height: 12),
        Row(
          children: [
            profileAvatar(context, profile['avatar'] ?? ''),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    signed
                        ? profile['display_name'] ?? 'Мой профиль'
                        : 'Локальный профиль',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (signed && handle.isNotEmpty)
                    Text(
                      '@$handle',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: theme.colorScheme.primary),
                    ),
                  const SizedBox(height: 3),
                  Text(
                    signed
                        ? state['email'] ?? ''
                        : 'История и списки на этом устройстве',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            if (signed)
              IconButton(
                tooltip: 'Редактировать профиль',
                onPressed: busy ? null : editProfile,
                icon: const Icon(Icons.edit_outlined),
              ),
          ],
        ),
        const SizedBox(height: 24),
        if (signed || pendingInvite != null) ...[
          Card(
            margin: EdgeInsets.zero,
            child: ListTile(
              leading: Icon(
                Icons.people_outline,
                color: theme.colorScheme.primary,
              ),
              title: Text(
                pendingInvite != null ? 'Приглашение в друзья' : 'Друзья',
              ),
              subtitle: Text(
                !signed
                    ? 'Войдите, чтобы посмотреть приглашение.'
                    : pendingInvite != null
                    ? 'Посмотреть приглашение'
                    : (state['friend_requests'] ?? 0) > 0
                    ? 'Входящие заявки · ${state['friend_requests']}'
                    : 'Заявки и рекомендации',
              ),
              trailing: signed ? const Icon(Icons.chevron_right) : null,
              onTap: signed && !busy ? showFriends : null,
            ),
          ),
          const SizedBox(height: 12),
        ],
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
