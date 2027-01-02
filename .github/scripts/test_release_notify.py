import html
import re
import unittest

from release_notify import prepare, utf16_units


def event():
    return {
        "action": "published",
        "repository": {"full_name": "Sinedka/aniparser-mobile"},
        "release": {
            "tag_name": "v1.0.0",
            "name": "AniParser Mobile 1.0.0",
            "draft": False,
            "prerelease": False,
            "body": "## Исправления\n- Плеер & <UI>\n- Синхронизация",
            "html_url": "https://evil.invalid/",
            "assets": [
                {"name": "aniparser-mobile-1.0.0-arm64-v8a.apk", "state": "uploaded", "size": 50000000, "browser_download_url": "https://evil.invalid/app.apk"},
                {"name": "aniparser-mobile-1.0.0-x86_64.apk", "state": "uploaded", "size": 49000000},
                {"name": "aniparser-mobile-1.0.0.1-debug.apk", "state": "uploaded", "size": 150000000},
            ],
        },
    }


class ReleaseNotifyTest(unittest.TestCase):
    def test_stable_message_has_safe_html_and_buttons(self):
        payload = prepare(event(), "-1001234567890")
        self.assertIn("AniParser Mobile 1.0.0", payload["text"])
        self.assertIn("• Плеер &amp; &lt;UI&gt;", payload["text"])
        self.assertNotIn("evil.invalid", str(payload))
        self.assertNotIn("debug.apk", str(payload))
        buttons = [row[0]["url"] for row in payload["reply_markup"]["inline_keyboard"]]
        self.assertEqual(len(buttons), 3)
        self.assertTrue(all(url.startswith("https://github.com/Sinedka/aniparser-mobile/releases/") for url in buttons))
        self.assertTrue(buttons[0].endswith("arm64-v8a.apk"))
        self.assertTrue(buttons[1].endswith("x86_64.apk"))
        self.assertTrue(buttons[2].endswith("/tag/v1.0.0"))

    def test_all_unstable_or_wrong_events_rejected(self):
        for key, value in [("draft", True), ("prerelease", True), ("tag_name", "v1.0.0-rc.1"), ("tag_name", "v1.0.0.1"), ("name", "AniParser Mobile 1.0.0 Beta"), ("tag_name", "v1.0.0/../x")]:
            with self.subTest(key=key, value=value):
                data = event()
                data["release"][key] = value
                self.assertIsNone(prepare(data, "test"))
        data = event()
        data["action"] = "edited"
        self.assertIsNone(prepare(data, "test"))
        data = event()
        data["repository"]["full_name"] = "someone/other"
        self.assertIsNone(prepare(data, "test"))

    def test_long_emoji_notes_fit_telegram_limit_and_keep_links(self):
        data = event()
        data["release"]["body"] = "<>&🎉" * 10000
        payload = prepare(data, "test")
        parsed = html.unescape(re.sub(r"</?b>", "", payload["text"]))
        self.assertLessEqual(utf16_units(parsed), 4096)
        self.assertIn("Полное описание на GitHub.", parsed)
        self.assertEqual(len(payload["reply_markup"]["inline_keyboard"]), 3)

    def test_missing_and_pending_assets_use_release_page_only(self):
        data = event()
        data["release"]["assets"][0]["state"] = "new"
        data["release"]["assets"][1]["size"] = 0
        data["release"]["body"] = ""
        payload = prepare(data, "test")
        self.assertEqual(len(payload["reply_markup"]["inline_keyboard"]), 1)
        self.assertIn("Смотрите список изменений на GitHub", payload["text"])

    def test_missing_flags_fail_closed(self):
        data = event()
        del data["release"]["prerelease"]
        self.assertIsNone(prepare(data, "test"))


if __name__ == "__main__":
    unittest.main()
