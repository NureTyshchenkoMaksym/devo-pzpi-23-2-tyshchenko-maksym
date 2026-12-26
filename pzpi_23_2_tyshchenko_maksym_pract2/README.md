# Практична робота №2

**Проєктування CI/CD-конвеєра та порівняльний аналіз стратегій автоматизованого розгортання вебзастосунків Rolling Update, Blue-Green та Canary.**

Тищенко М. В., ПЗПІ-23-2. Дисципліна «Технології DevOps».

Репозиторій: https://github.com/NureTyshchenkoMaksym/devo-pzpi-23-2-tyshchenko-maksym

## Що реалізовано

Навчальний безстановий REST API Inventory із двома фіксованими товарами та endpoint-ами /, /live, /health, /api/items. Python 3.12; лише стандартна бібліотека. БД не потрібна для цього варіанта. Впроваджено демонстраційний Blue-Green проксі та контролер, який робить справжні HTTP-запити до двох незалежних серверів, перевіряє готовність кандидата, перемикає активний слот і повертає трафік на стабільну версію при помилках. Проксі є локальним навчальним механізмом, а не виробничим балансувальником.

## Запуск без Docker

У каталозі pract2:

```bash
python app.py
```

У браузері відкрийте http://127.0.0.1:8080/api/items або http://127.0.0.1:8080/health.

```bash
python -m unittest discover -s tests -v
python -m deploy.bluegreen --scenario all
```

Демонстрація виконує 4 експерименти: normal (green стає активним), HTTP 500, latency (0,35 с штучної затримки) та unready (кандидат не готовий). У двох аварійних сценаріях після перемикання повертається blue; unready не допускається до трафіку.

Критерії: 3 послідовні HTTP 200 з /health і очікуваною версією; smoke-test /api/items; після перемикання 20 синтетичних запитів, менше 5% HTTP 5xx/мережевих збоїв, p95 не більше 250 мс та 0 невалідних успішних/4xx відповідей. За будь-якої невідповідності контролер перемикає проксі назад, повторює readiness і вибірку запитів. Лабораторні пороги не є SLA.

## Docker (за наявності Docker Engine)

```bash
docker build -t pract2-api:local .
docker run --rm -p 127.0.0.1:8080:8080 pract2-api:local
```

На Linux або Git Bash можна перевірити контейнерний staging та production-like стенд:

```bash
bash deploy/run_staging.sh pract2-api:local 2.0.0
bash deploy/run_docker_demo.sh pract2-api:local 2.0.0
```

У контейнерному стенді старий і новий слоти створюються з одного демонстраційного образу, але працюють незалежно і мають різні APP_VERSION. У справжньому релізі старий слот має містити попередній перевірений digest образу; новий — digest кандидата. Стенд очищає контейнери після запуску.

## GitHub Actions

**Важливо:** копіюйте в корінь існуючого репозиторію одночасно папку `pract2/` і файл `.github/workflows/pract2-cicd.yml`, а не вкладайте `.github` у pract2. Не замінюйте інші workflow. Див. [GITHUB.md](GITHUB.md).

- Pull Request до main: lint, unittest, перевірка синтаксису, Docker build без публікації.
- Push до main / запуск вручну на main: якість, побудова та публікація GHCR, staging на тому самому digest, production-demo з Blue-Green і моніторингом.
- SonarQube виконується лише на main, якщо задано SONAR_HOST_URL; тоді потрібен SONAR_TOKEN і проєкт SonarQube. Налаштований Quality Gate блокує подальші jobs. Без SonarQube конвеєр працює з lint, тестами та compileall, але не заявляє повноцінний аналіз SonarQube.

## Матеріали

- `app.py`, `tests/test_lab.py` — застосунок і 10 тестів.
- `deploy/health.py`, `deploy/bluegreen.py` — перевірки та керування трафіком.
- `Dockerfile`, `deploy/*.sh` — контейнерні сценарії.
- `docs/` — діаграми та опис архітектури/стратегій.
- `evidence/` — фактичні журнали локального запуску без Docker.

У локальному середовищі виконано тести та HTTP-демонстрацію. Docker/GHCR/GitHub Actions/SonarQube підготовлені, але віддалений запуск і справжнє виробниче розгортання не виконані.
