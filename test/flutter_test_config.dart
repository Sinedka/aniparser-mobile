import 'dart:async';
import 'dart:io';

// Flutter starts one isolate per test suite. Build the actual native library
// once, even when several suites start simultaneously on a clean checkout.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  if (Platform.isLinux &&
      !Platform.environment.containsKey('ANIPARSER_POLICY')) {
    const source = 'third_party/aniparser_core/src/core/policy';
    const build = 'out/policy';
    await Directory(build).create(recursive: true);
    final lock = await File('$build/build.lock').open(mode: FileMode.append);
    try {
      await lock.lock(FileLock.blockingExclusive);
      final library = File('$build/libaniparser_policy.so');
      if (!await library.exists() ||
          await Directory(source).list().any(
            (entry) =>
                entry.statSync().modified.isAfter(library.lastModifiedSync()),
          )) {
        for (final args in [
          ['-S', source, '-B', build, '-G', 'Ninja'],
          ['--build', build, '-j2'],
        ]) {
          final result = await Process.run('cmake', args);
          if (result.exitCode != 0)
            throw StateError('${result.stdout}\n${result.stderr}');
        }
      }
    } finally {
      await lock.close();
    }
  }
  await testMain();
}
