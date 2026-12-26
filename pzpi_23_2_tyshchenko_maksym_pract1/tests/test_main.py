import json
import tempfile
import unittest
from pathlib import Path
from main import load_config, main


class ConfigTests(unittest.TestCase):
    def test_valid_config(self):
        config = load_config()
        self.assertEqual(config["app"], "devops-pract1")
        self.assertIn(config["env"], {"development", "staging", "production"})

    def test_invalid_environment(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "config.json"
            path.write_text(json.dumps({"env": "unknown"}), encoding="utf-8")
            with self.assertRaises(ValueError):
                load_config(path)

    def test_console_logger(self):
        with self.assertLogs(level="INFO") as logs:
            main()
        self.assertIn("Application started: devops-pract1", logs.output[0])


if __name__ == "__main__":
    unittest.main()
