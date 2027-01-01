package ru.aniparser.aniparser_mobile

import java.io.File
import java.nio.file.Files
import java.nio.file.LinkOption

// The launcher hash is part of the version. Exclude staging folders, unrelated
// user data and symlinks. Called only before starting the native singleton.
private val installedRuntime = Regex("""media-python-(arm64-v8a|x86_64)-[0-9.]+-[0-9.]+-[0-9a-f]{12}""")

internal fun retireMediaRuntimes(active: File) {
    if (!active.isDirectory || !File(active, "yt-dlp.whl").isFile ||
        !File(active, "lib/python3.14/aniparser_download.py").isFile) return
    for (old in active.parentFile?.listFiles().orEmpty()) {
        if (old == active || !installedRuntime.matches(old.name) ||
            !Files.isDirectory(old.toPath(), LinkOption.NOFOLLOW_LINKS)) continue
        try {
            // Files.walk does not follow symlinks.
            Files.walk(old.toPath()).use { paths ->
                paths.sorted(Comparator.reverseOrder()).forEach { Files.deleteIfExists(it) }
            }
        } catch (_: java.io.IOException) {
            // Retry on the next service start. The active runtime is usable.
        } catch (_: java.io.UncheckedIOException) {
            // A directory may disappear during traversal.
        }
    }
}
