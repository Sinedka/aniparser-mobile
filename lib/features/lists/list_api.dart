import 'package:material_ui/material_ui.dart';

import '../../core/core_api.dart';
import '../../core/failure_message.dart';

const audiences = {
  'none': 'Никто',
  'link': 'По ссылке',
  'friends': 'Друзья',
  'all': 'Все',
};
const listBase = 'https://sync.aniparser.site/list/#';
final listKey = RegExp(r'^[A-Z2-7]{26}(?:\.[A-Z2-7]{26})?$');
final listRevision = ValueNotifier(0);

Future<RecordData> listCall(
  CoreCall core,
  String action, [
  RecordData args = const {},
]) async => await core('animeLists', {'action': action, ...args}) as RecordData;

String listError(Object e) => switch (e is CoreFailure ? e.status : null) {
  401 || 403 => 'Войдите в аккаунт для этого действия.',
  404 => 'Список удалён или доступ закрыт.',
  409 => 'Список изменился. Откройте его заново.',
  412 => 'Сначала заполните профиль на вкладке «Аккаунт».',
  422 => 'Можно создать до 100 списков.',
  400 => 'Проверьте название, описания и состав списка.',
  _ => 'Не удалось загрузить данные. Проверьте подключение.',
};

Future<T?> showListPage<T>(BuildContext context, Widget page) =>
    Navigator.push<T>(context, MaterialPageRoute(builder: (_) => page));
