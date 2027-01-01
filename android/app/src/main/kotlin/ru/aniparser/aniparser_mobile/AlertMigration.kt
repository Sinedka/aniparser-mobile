package ru.aniparser.aniparser_mobile

import org.json.JSONException
import org.json.JSONObject

internal fun migrateAlertRules(
    entries: Map<String, *>,
    importRule: (JSONObject) -> Unit,
    committed: (String) -> Unit,
    quarantine: (String, String) -> Unit,
) {
    for ((key, raw) in entries) {
        if (raw !is String || key.toLongOrNull() == null) continue
        val rule = try { JSONObject(raw) } catch (_: JSONException) {
            quarantine(key, raw)
            continue
        }
        try {
            importRule(rule)
        } catch (_: Exception) {
            // Keep the original until Core confirms import. A bad record or
            // unavailable IPC must not block other rules or inbox operations.
            continue
        }
        committed(key)
    }
}
