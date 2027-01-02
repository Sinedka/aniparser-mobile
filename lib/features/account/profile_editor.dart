import 'dart:convert';

import '../../shared/widgets/adaptive_form_dialog.dart';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/core_api.dart';
import '../../core/failure_message.dart';

Widget profileAvatar(
  BuildContext context,
  String avatar, {
  double radius = 30,
}) {
  final primary = Theme.of(context).colorScheme.primary;
  return CircleAvatar(
    radius: radius,
    backgroundColor: primary.withValues(alpha: .14),
    foregroundImage: avatar.isEmpty ? null : MemoryImage(base64Decode(avatar)),
    child: Icon(Icons.person_outline_rounded, color: primary, size: radius),
  );
}

class ProfileEditor extends StatefulWidget {
  const ProfileEditor(this.core, this.profile, {super.key});
  final CoreCall core;
  final RecordData profile;
  @override
  State<ProfileEditor> createState() => _ProfileEditorState();
}

class _ProfileEditorState extends State<ProfileEditor> {
  late final name = TextEditingController(text: widget.profile['display_name']);
  late final handle = TextEditingController(text: widget.profile['username']);
  late final bio = TextEditingController(text: widget.profile['bio']);
  late String avatar = widget.profile['avatar'] ?? '';
  final form = GlobalKey<FormState>();
  bool busy = false;
  String? error;
  @override
  void dispose() {
    name.dispose();
    handle.dispose();
    bio.dispose();
    super.dispose();
  }

  Future<void> pick() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final image = await const MethodChannel('aniparser/ipc')
          .invokeMethod<String>('pickAvatar');
      if (mounted && image != null) avatar = image;
    } catch (_) {
      error = 'Не удалось открыть изображение. Выберите другое фото.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> save() async {
    if (!form.currentState!.validate()) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = await widget.core('updateProfile', {
        'profile': {
          'username': handle.text.trim().toLowerCase(),
          'display_name': name.text.trim(),
          'bio': bio.text.trim(),
          'avatar': avatar,
          'revision': widget.profile['revision'] ?? 0,
        },
      });
      if (mounted) Navigator.pop(context, result);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        busy = false;
        error = switch (e is CoreFailure ? e.status : null) {
          409 => 'Это имя пользователя уже занято.',
          412 => 'Профиль изменён на другом устройстве. Синхронизируйте данные и снова откройте редактор.',
          401 => 'Сессия истекла. Войдите снова.',
          400 => 'Проверьте имя, описание и фотографию.',
          _ =>
            'Профиль не сохранён. Проверьте подключение и повторите попытку.',
        };
      });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Мой профиль')),
    body: SafeArea(
      child: Form(
        key: form,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const SizedBox(height: 8),
            Center(child: profileAvatar(context, avatar, radius: 54)),
            Wrap(
              alignment: WrapAlignment.center,
              children: [
                TextButton.icon(
                  onPressed: busy ? null : pick,
                  icon: const Icon(Icons.photo_camera_outlined),
                  label: Text(
                    avatar.isEmpty ? 'Выбрать фото' : 'Изменить фото',
                  ),
                ),
                if (avatar.isNotEmpty)
                  TextButton(
                    onPressed: busy ? null : () => setState(() => avatar = ''),
                    child: const Text('Удалить'),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            LabeledFormField(
              label: 'Отображаемое имя',
              child: TextFormField(
                controller: name,
                enabled: !busy,
                maxLength: 48,
                textCapitalization: TextCapitalization.words,
                validator: (v) =>
                    v == null || v.trim().isEmpty ? 'Введите имя' : null,
              ),
            ),
            const SizedBox(height: 10),
            LabeledFormField(
              label: 'Имя пользователя',
              help: 'От 3 до 24 символов · a–z, 0–9 и _',
              child: TextFormField(
                controller: handle,
                enabled: !busy,
                maxLength: 24,
                autocorrect: false,
                enableSuggestions: false,
                decoration: const InputDecoration(
                  prefixText: '@',
                  errorMaxLines: 5,
                ),
                validator: (v) =>
                    RegExp(r'^[a-zA-Z0-9_]{3,24}$').hasMatch(v?.trim() ?? '')
                    ? null
                    : 'Используйте латинские буквы, цифры и _',
              ),
            ),
            const SizedBox(height: 10),
            LabeledFormField(
              label: 'О себе',
              help: 'Видно всем, кто открывает профиль',
              child: TextFormField(
                controller: bio,
                enabled: !busy,
                minLines: 2,
                maxLines: 5,
                maxLength: 300,
                keyboardType: TextInputType.multiline,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(errorMaxLines: 5),
                validator: (v) => (v?.trim().runes.length ?? 0) > 300
                    ? 'Сократите описание до 300 символов'
                    : null,
              ),
            ),
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            const SizedBox(height: 22),
            FilledButton(
              onPressed: busy ? null : save,
              child: Text(busy ? 'Подождите…' : 'Сохранить'),
            ),
          ],
        ),
      ),
    ),
  );
}
