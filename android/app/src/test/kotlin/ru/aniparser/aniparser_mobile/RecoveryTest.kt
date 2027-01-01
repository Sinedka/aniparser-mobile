package ru.aniparser.aniparser_mobile

import java.io.File
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import ru.aniparser.core.readQueueCommand

class RecoveryTest {
    @get:Rule val folder = TemporaryFolder()

    @Test fun brokenCommandPreservesJobAndAllowsNewCommandsAfterRestart() {
        val journal = folder.newFile("job.json").apply { writeText("""{"files":["saved.mp4",null]}""") }
        val command = folder.newFile("job.json.command")
        for (invalid in listOf("{", """{"action":"resume","index":2}""", """{"action":"erase"}""")) {
            command.writeText(invalid)
            assertNull(readQueueCommand(command, 2))
            assertFalse(command.exists())
            assertEquals(invalid, File(command.path + ".invalid").readText())
            assertEquals("saved.mp4", JSONObject(journal.readText()).getJSONArray("files").getString(0))
        }
        for (action in listOf("resume", "cancel")) {
            command.writeText("""{"action":"$action","index":1}""")
            assertEquals(action, readQueueCommand(command, 2)?.getString("action"))
        }
        assertThrows(java.io.IOException::class.java) {
            readQueueCommand(folder.newFolder("unreadable"), 2)
        }
    }

    @Test fun invalidLegacyRuleDoesNotBlockOthersAndTransportFailureRetries() {
        val legacy = mutableMapOf("1" to "{", "2" to """{"id":2}""", "3" to """{"id":3}""")
        val imported = mutableListOf<Int>()
        var offline = true
        fun migrate() = migrateAlertRules(legacy.toMap(), {
            val id = it.getInt("id")
            if (offline && id == 2) throw java.io.IOException()
            imported.add(id)
        }, { legacy.remove(it) }, { key, raw -> legacy.remove(key); legacy["invalid:$key"] = raw })
        migrate()
        assertEquals(listOf(3), imported)
        assertEquals(setOf("2","invalid:1"), legacy.keys)
        offline = false
        migrate()
        migrate()
        assertEquals(listOf(3,2), imported)
        assertEquals(mapOf("invalid:1" to "{"), legacy)
    }

    @Test fun lostOAuthContextRestartsOnlyWhenThereIsNoLiveResult() {
        var restarts = 0
        resumeOAuth(null) { restarts++ }
        resumeOAuth({ false }) { restarts++ }
        assertEquals(2, restarts)
        resumeOAuth({ true }) { restarts++ }
        assertEquals(2, restarts)
    }

    @Test fun mediaRuntimeIsRetiredOnlyAfterSuccessfulActivation() {
        val unrelated = folder.newFolder("media-python-tmp")
        val versions = (1..4).map { folder.newFolder("media-python-arm64-v8a-3.14.11-2026.10.26-00000000000$it") }
        val current = versions[2]
        File(current, "yt-dlp.whl").createNewFile()
        val launcher = File(current, "lib/python3.14/aniparser_download.py")
        launcher.parentFile!!.mkdirs()
        launcher.createNewFile()
        retireMediaRuntimes(versions.last())
        assertTrue(versions.all { it.exists() })
        retireMediaRuntimes(current)
        assertTrue(unrelated.exists())
        assertEquals(listOf(current), versions.filter { it.exists() })
    }
}
