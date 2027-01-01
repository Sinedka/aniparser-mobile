import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'friend_status.dart';
import 'auth_captcha.dart';
import 'person_page.dart';
import '../../core/core_api.dart';
import '../lists/lists_page.dart';
import '../lists/list_api.dart';
import '../../core/failure_message.dart';
import 'profile_editor.dart';
import 'profile_hearts.dart';
import 'account_date.dart';
import 'friends_page.dart';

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

class _AccountState extends State<AccountPage> with WidgetsBindingObserver {
  bool get _foreground =>
      (WidgetsBinding.instance.lifecycleState ?? AppLifecycleState.resumed) ==
      AppLifecycleState.resumed;

  final email = TextEditingController(), password = TextEditingController();
  RecordData state = {};
  RecordData options = {};
  int? hearts;
  List<RecordData> friends = [];
  bool loadingSocial = false;
  bool visible = false;

  void updateAccount(RecordData snapshot) {
    if (snapshot['signed_in'] != true ||
        snapshot['status'] == 'expired' ||
        snapshot['email'] != state['email']) {
      hearts = null;
      friends = [];
    }
    state = snapshot;
  }

  Future<void> refreshSocial() async {
    if (!mounted ||
        !widget.active ||
        !_foreground ||
        loadingSocial ||
        state['signed_in'] != true ||
        state['status'] == 'expired' ||
        ModalRoute.of(context)?.isCurrent == false)
      return;
    final owner = state['email'];
    loadingSocial = true;
    try {
      final result = await widget.core('friends', {
        'action': 'list',
        'section': 'preview',
      });
      if (mounted &&
          state['signed_in'] == true &&
          state['email'] == owner &&
          state['status'] != 'expired' &&
          result is RecordData) {
        final preview = orderedFriends(
          rows(result['preview'] ?? result['people'] ?? []),
        ).take(5).toList();
        setState(() {
          hearts = result['hearts'] as int?;
          friends = preview;
        });
      }
    } catch (_) {
      if (mounted && state['email'] == owner) {
        setState(
          () => friends = [
            for (final p in friends) {...p, 'presence': null},
          ],
        );
      }
    } finally {
      loadingSocial = false;
    }
  }

  Future<void> loadOptions() async {
    try {
      final data = await widget.core('getAuthProviders', {});
      if (mounted && data is RecordData) setState(() => options = data);
    } catch (_) {
      /* Offline login screen still supports local navigation. */
    }
  }

  Future<void> showPerson(String id) async {
    await showListPage<void>(context, PersonPage(widget.core, id));
    if (mounted) await refresh();
  }

  Future<void> showFriends() async {
    if (state['profile']?['username'] == null) {
      await editProfile();
      if (!mounted || state['profile']?['username'] == null) return;
    }
    await Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (_) => FriendsPage(widget.core)),
    );
    if (mounted) {
      await refresh();
    }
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
        updateAccount(result);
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
    WidgetsBinding.instance.addObserver(this);
    refresh();
    loadOptions();
    _scheduleRefresh();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _scheduleRefresh();
    if (_foreground) unawaited(refresh());
  }

  void _scheduleRefresh() {
    timer?.cancel();
    if (!_foreground || !widget.active) return;
    timer = Timer.periodic(
      const Duration(seconds: 5),
      (t) => refresh(withSocial: t.tick % 6 == 0),
    );
  }

  @override
  void didUpdateWidget(AccountPage old) {
    super.didUpdateWidget(old);
    if (widget.active != old.active) _scheduleRefresh();
    if (widget.active && !old.active) {
      refresh();
      loadOptions();
    }
  }

  Future<void> refresh({bool withSocial = true}) async {
    if (!_foreground || !widget.active || busy || reading) return;
    reading = true;
    final g = generation;
    try {
      final snapshot = await widget.core('getAccount', {});
      if (mounted && g == generation && snapshot is RecordData) {
        setState(() => updateAccount(snapshot));
        if (withSocial) unawaited(refreshSocial());
      }
    } catch (_) {
      if (mounted && g == generation)
        setState(() => message = 'Не удалось получить данные профиля');
    } finally {
      reading = false;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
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
      final result = await authCall(widget.core, method, args);
      if (!mounted) return;
      if (method == 'register' &&
          (result as RecordData)['verification_pending'] == true) {
        updateAccount(result);
        password.clear();
        visible = false;
        signup = false;
        form = true;
        message = 'Аккаунт создан. Подтвердите почту по ссылке в письме, затем войдите.';
        return;
      }
      updateAccount(result as RecordData);
      if (mounted && (method == 'syncNow' || hearts == null))
        unawaited(refreshSocial());
      if (['login', 'register', 'finishOAuth'].contains(method)) {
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
        428 => 'Не удалось пройти проверку. Повторите попытку позже.',
        499 => 'Проверка отменена.',
        409 when method == 'finishOAuth' => 'Войдите в существующий аккаунт, затем привяжите Google в настройках аккаунта.',
        501 when method == 'register' => 'Регистрация по почте пока недоступна. Войдите через Google или GitHub.',
        403
            when method == 'login' &&
                options['require_verified_email'] == true =>
          'Подтвердите почту или проверьте, не заблокирован ли аккаунт.',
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
                  'Последняя синхронизация\n${accountDate(state['last_sync'], fallback: 'Ещё не выполнялась')}',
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
                if (!signup &&
                    options['smtp'] == true &&
                    options['require_verified_email'] == true)
                  TextButton(
                    onPressed: busy
                        ? null
                        : () => action('requestVerification', {
                            'email': email.text.trim(),
                          }),
                    child: const Text(
                      'Отправить письмо подтверждения повторно',
                    ),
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
                  if (signed && hearts != null) ...[
                    const SizedBox(height: 4),
                    ProfileHearts(hearts!),
                  ],
                  if (!signed) ...[
                    const SizedBox(height: 3),
                    Text(
                      'История и списки на этом устройстве',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (signed)
              IconButton(
                tooltip: 'Редактировать профиль',
                onPressed: busy ? null : editProfile,
                icon: const Icon(Icons.edit_outlined),
              ),
            IconButton(
              tooltip: 'Настройки',
              onPressed: () async {
                await Navigator.pushNamed(context, '/settings');
                if (mounted) await refresh();
              },
              icon: const Icon(Icons.settings_outlined),
            ),
          ],
        ),
        if (profile['bio'] case final String bio
            when signed && bio.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(bio),
        ],
        const SizedBox(height: 24),
        if (signed) ...[
          Card(
            margin: EdgeInsets.zero,
            child: Column(
              children: [
                ListTile(
                  leading: Icon(
                    Icons.people_outline,
                    color: theme.colorScheme.primary,
                  ),
                  title: const Text('Друзья'),
                  subtitle: Text(
                    (state['friend_requests'] ?? 0) > 0
                        ? 'Входящие заявки · ${state['friend_requests']}'
                        : 'Заявки и рекомендации',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: busy ? null : showFriends,
                ),
                if (friends.isNotEmpty) ...[
                  const Divider(height: 1),
                  for (final person in friends)
                    FriendTile(
                      person,
                      compact: true,
                      onTap: busy || person['profile_id'] == null
                          ? null
                          : () => showPerson(person['profile_id']),
                      trailing: const Icon(Icons.chevron_right, size: 18),
                    ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (signed) ...[
          Card(
            margin: EdgeInsets.zero,
            child: ListTile(
              leading: const Icon(Icons.emoji_events_outlined),
              title: const Text('Мои топы и списки'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () async {
                if (state['profile']?['username'] == null) await editProfile();
                if (mounted && state['profile']?['username'] != null)
                  showListPage<void>(
                    context,
                    ListsPage(widget.core, mine: true),
                  );
              },
            ),
          ),
          const SizedBox(height: 12),
        ],
        panel(context),
      ],
    );
  }
}
