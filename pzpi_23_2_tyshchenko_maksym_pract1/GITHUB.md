# Відтворення роботи у реальному GitHub-репозиторії

Це альтернативний спосіб завантаження: він створює справжні коміти та PR, а не лише остаточний стан файлів. Виконуйте в Git Bash / Linux / WSL. Рецензент має бути окремим користувачем GitHub із відповідним доступом.

## 1. Початковий стан

Розпакуйте архів ПОЗА каталогом репозиторію. Задайте шлях до розпакованої папки:

```bash
SRC="/absolute/path/to/pract1"
git clone https://github.com/NureTyshchenkoMaksym/devo-pzpi-23-2-tyshchenko-maksym.git
cd devo-pzpi-23-2-tyshchenko-maksym
git switch main
git pull --ff-only origin main
git config user.name "Maksym Tyshchenko"
git config user.email "YOUR_GITHUB_EMAIL"
python "$SRC/replay_git.py" --baseline pract1
# Якщо каталог pract1 не порожній, зупиніться: не перезаписуйте існуючу роботу.
git add pract1
git commit -m "chore: initialize application"
git push origin main
```

Замініть шлях SRC та email на власні. Якщо репозиторій використовує master, узгодьте назву гілки з викладачем. Якщо main захищено правилами, використовуйте дозволені PR для інтеграції замість прямого push.

## 2. Короткоживуча feature-гілка та PR

```bash
git switch -c feature/add-logger
cp "$SRC/main.py" pract1/main.py
mkdir -p pract1/tests
cp "$SRC/tests/test_main.py" pract1/tests/
cd pract1
python -m unittest discover -s tests -v
cd ..
git add pract1/main.py pract1/tests/
git commit -m "feat: add console logger"
git push -u origin feature/add-logger
```

На GitHub відкрийте Pull requests → New pull request. Base: main; compare: feature/add-logger. Заголовок: `feat: add console logger`. Опис: «Додано консольний логер, читання параметрів конфігурації та три тести. Перевірка: python -m unittest discover -s tests -v».

Запросіть одногрупника через Reviewers (за потреби надайте доступ до репозиторію). Одногрупник відкриває Files changed, перевіряє змінені рядки та тести, вибирає Review changes, додає власний коментар і, якщо немає зауважень, обирає Approve → Submit review. Приклад теми коментаря: чи коректний рівень логування та чи проходить тест для недопустимого середовища.

Зробіть скріншот сторінки PR з назвою, main / feature/add-logger, коментарем та Approved; вставте в звіт. Після Approve виконайте Merge pull request (merge commit, якщо він дозволений). Видаліть короткоживучу гілку; оновіть локальний main:

```bash
git switch main
git pull --ff-only origin main
git branch -d feature/add-logger
```

## 3. Симуляція конфлікту

Використайте один локальний клон, послідовно імітуючи ролі Б та А. До початку config.json має містити development у рядку 5.

```bash
git switch -c feature/config
# Відкрийте pract1/config.json і змініть лише env: development -> staging.
git add pract1/config.json
git commit -m "feat: set staging environment"
git push -u origin feature/config

git switch main
# Відкрийте pract1/config.json і змініть лише env: development -> production.
git add pract1/config.json
git commit -m "feat: set production environment"
git push origin main

git merge feature/config
git status --short
cat -n pract1/config.json
```

Очікувана ознака конфлікту: `CONFLICT (content)`, `UU pract1/config.json`. Зробіть перший знімок екрана. Відредагуйте файл, щоб залишити рівно один рядок `"env": "production"` та видалити всі маркери конфлікту, або скопіюйте узгоджений файл:

```bash
cp "$SRC/config.json" pract1/config.json
git add pract1/config.json
git commit -m "fix: resolve merge conflict in config"
git push origin main
git status --short
git log --graph --oneline --all --decorate
git branch -d feature/config
git push origin --delete feature/config
```

Зробіть другий знімок екрана після коміту та окремий знімок графа. Якщо main захищено, злиття та оновлення main оформлюйте згідно з правилами репозиторію (через узгоджену гілку інтеграції та PR).

## 4. Решта матеріалів

```bash
cp "$SRC/README.md" "$SRC/GITHUB.md" "$SRC/replay_git.py" pract1/
cp -r "$SRC/evidence" pract1/
git add pract1
git commit -m "docs: add reproducible lab instructions and evidence"
git push origin main
```

Якщо папку з фінальним станом уже додано, не видаляйте чужу історію і не застосовуйте force push. Локальний сценарій можна запустити окремо, а справжні коміти — узгодити з викладачем.
