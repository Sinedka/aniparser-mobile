import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

/// Keep the server status for recovery decisions. Diagnostic text can contain
/// signed media URLs, paths or stack traces, so it stays out of the UI.
class CoreFailure implements Exception {
  const CoreFailure(this.message, this.status);
  final String message;
  final int? status;

  @override
  String toString() => message;
}

String failureMessage(Object? cause, String fallback, {int? status}) {
  if (cause is CoreFailure) status ??= cause.status;
  if (cause is MissingPluginException) {
    return 'Компонент приложения недоступен. Перезапустите приложение.';
  }
  if (cause is PlatformException && cause.code == 'downloads') {
    return 'Не удалось запустить фоновую загрузку. Откройте приложение и повторите попытку.';
  }
  final detail = switch (cause) {
    PlatformException e => '${e.code} ${e.message} ${e.details}',
    FileSystemException e => '${e.message} ${e.osError?.message}',
    _ => cause.toString(),
  }.toLowerCase();
  bool has(String pattern) => detail.contains(pattern);
  if (cause is FileSystemException) {
    switch (cause.osError?.errorCode) {
      case 28:
      case 122:
        return 'Недостаточно места. Освободите память и повторите попытку.';
      case 13:
      case 30:
        return 'Нет доступа к хранилищу. Проверьте разрешения приложения.';
      case 2:
        return 'Файл не найден. Скачайте серию заново.';
    }
  }
  if (has('no space left') ||
      has('disk quota exceeded') ||
      has('enospc') ||
      has('disk full')) {
    return 'Недостаточно места. Освободите память и повторите попытку.';
  }
  if (has('permission denied') ||
      has('read-only file system') ||
      has('eacces')) {
    return 'Нет доступа к хранилищу. Проверьте разрешения приложения.';
  }
  if (has('remote host terminated') ||
      has('certpath') ||
      has('sslhandshake') ||
      has('certificate_verify_failed')) {
    return 'Не удалось проверить сертификат. Проверьте дату и время на устройстве.';
  }
  if (has('ipc') ||
      has('сервис ядра') ||
      cause is SocketException &&
          cause.address?.type == InternetAddressType.unix) {
    return 'Нет связи с ядром приложения. Повторите попытку.';
  }
  if (cause is TimeoutException || has('timed out') || has('timeout')) {
    return 'Время ожидания истекло. Проверьте соединение и повторите попытку.';
  }
  if (cause is HandshakeException ||
      has('certificate') ||
      has('ssl handshake')) {
    return 'Не удалось установить защищённое соединение. Проверьте дату и время на устройстве.';
  }
  if (status == null || status == 0) {
    final code = RegExp(
      r'(?:http(?: error)?|response code|status code|server returned)[: =]+([45]\d\d)\b',
    ).firstMatch(detail);
    status = int.tryParse(code?[1] ?? '');
  }
  switch (status ?? 0) {
    case 401:
    case 403:
      return 'Источник отклонил запрос. Повторите попытку или выберите другой источник.';
    case 404:
    case 410:
      return 'Запрошенный материал больше недоступен у источника.';
    case 408:
    case 504:
      return 'Сервер долго не отвечает. Повторите попытку позже.';
    case 429:
      return 'Слишком много запросов. Подождите немного и повторите попытку.';
    case >= 500 && <= 599:
      return 'Сервер временно недоступен. Повторите попытку позже.';
  }
  if (cause is SocketException ||
      has('network error') ||
      has('offline') ||
      has('failed to connect') ||
      has('connection aborted') ||
      has('сеть недоступна') ||
      has('network is unreachable') ||
      has('network_connection') ||
      has('unknownhost') ||
      has('unable to resolve') ||
      has('failed host lookup') ||
      has('connection reset') ||
      has('connection refused') ||
      has('нет подключения') ||
      has('нет сети') ||
      has('no connection') ||
      has('нет соединения') ||
      has('обрыв')) {
    return 'Соединение прервано. Проверьте интернет и повторите попытку.';
  }
  if (has('io_file_not_found') ||
      has('file not found') ||
      has('filenotfound') ||
      has('enoent') ||
      has('no such file')) {
    return 'Файл не найден. Скачайте серию заново.';
  }
  if (has('decoder') || has('codec') || has('unsupported format')) {
    return 'Устройство не поддерживает формат видео. Выберите другое качество или источник.';
  }
  if (has('queue is full') || has('too many active download jobs')) {
    return 'Очередь заполнена. Дождитесь завершения текущих загрузок.';
  }

  if (has('failed to create decoder') || has('format exceeds capabilities')) {
    return 'Устройство не поддерживает это видео. Выберите другое качество.';
  }
  if (has('download service interrupted'))
    return 'Фоновая загрузка остановлена. Проверьте свободное место и нажмите «Продолжить».';
  if (has('нет доступа к очереди'))
    return 'Очередь недоступна. Проверьте доступ к памяти и перезапустите приложение.';
  if (has('unknown download job id'))
    return 'Ядро потеряло задание. Нажмите «Продолжить».';
  if (has('download path already'))
    return 'Имя файла уже занято. Проверьте сохранённые серии.';
  if (has('no video for episode') ||
      has('video unavailable') ||
      has('invalid stream url') ||
      has('нет доступных видеопотоков') ||
      has('нет доступных потоков') ||
      has('серии не найдены') ||
      has('нет доступных источников')) {
    return 'Серия недоступна. Выберите другой источник или озвучку.';
  }
  if (has('incomplete video'))
    return 'Видео скачано не полностью. Повторите загрузку.';
  if (has('removed player'))
    return 'Плеер больше недоступен. Выберите другой источник.';
  if (has('ffmpeg') || has('yt-dlp') || has('hls') || has('malformed media')) {
    return 'Не удалось обработать видео. Повторите загрузку или смените источник.';
  }
  if (cause is FormatException || cause is TypeError) {
    return 'Получены некорректные данные. Повторите попытку позже.';
  }
  if (cause is FileSystemException)
    return 'Не удалось открыть или сохранить файл. Проверьте доступ к памяти.';
  if (has('сервис загрузок') || has('ядро загрузок')) {
    return 'Не удалось запустить сервис загрузок. Перезапустите приложение.';
  }
  return fallback;
}
