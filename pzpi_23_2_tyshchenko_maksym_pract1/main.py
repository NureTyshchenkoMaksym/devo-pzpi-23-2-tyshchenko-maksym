"""Minimal application demonstrating Git collaboration."""
import json
import logging
from pathlib import Path

CONFIG_PATH = Path(__file__).with_name("config.json")


def load_config(path=CONFIG_PATH):
    with Path(path).open(encoding="utf-8") as source:
        config = json.load(source)
    if config["env"] not in {"development", "staging", "production"}:
        raise ValueError("Unknown environment")
    return config


def main():
    config = load_config()
    logging.basicConfig(
        level=config["log_level"],
        format="%(levelname)s: %(message)s",
    )
    logging.info("Application started: %s (%s)", config["app"], config["env"])


if __name__ == "__main__":
    main()
