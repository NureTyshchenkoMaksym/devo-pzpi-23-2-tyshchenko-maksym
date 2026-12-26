# Лабораторна робота №2 — Retro Garage
**Тищенко Максим, ПЗПІ-23-2. Дисципліна «Технології DevOps».**

Розгортання OpenCart 3.0 на LAMP у Debian GNU/Linux. Наскрізний проєкт: інтернет-магазин класичних автомобілів «Retro Garage».

## Що саме інсталюється
Підготовлено сценарії для наявного Debian 13 (trixie) у WSL на Windows 10. Вони встановлюють Apache2, MariaDB (реалізація MySQL-сумісної СУБД), PHP 8.4-FPM та OpenCart **3.0.5.1**. Це адаптація методики з Debian 10/PHP 7.3/OpenCart 3.0.3.8: Debian 13 є новішим дозволеним середовищем, а OpenCart залишається в гілці 3.0.x. За потреби погодьте зміну точкової версії з викладачем.

Стандартна схема: Windows browser → localhost:80 → Apache → PHP-FPM → MariaDB. Без Docker у цій лабораторній. Магазин призначено лише для локальної демонстрації, не для публічного розгортання; не відкривайте порт у мережу.

## 1. Як запустити (з Windows 10)
1. Розпакуйте ZIP у Downloads. В архіві є папка `lab2`.
2. У PowerShell виконайте `wsl -d Debian` (уже встановлена в ЛР1).
3. У **Debian**, а не PowerShell, виконайте:

```bash
cp -r /mnt/c/Users/saxonec/Downloads/lab2 ~/
cd ~/lab2
ls -la
cat /etc/os-release
ps -p 1 -o comm=
```

Якщо ваш шлях відрізняється, змініть його. Потрібні доступ до Інтернету, systemd і sudo. Відсутність systemd: перевірте `/etc/wsl.conf` і, не видаляючи наявні інші налаштування, додайте/змініть секцію:

```ini
[boot]
systemd=true
```

Потім `exit`, у PowerShell `wsl --shutdown` (зупинить усі WSL-дистрибутиви), `wsl -d Debian`, знову `cd ~/lab2`. У ЛР1 systemd уже працював.

## 2. Автоматична підготовка LAMP і файлів OpenCart

```bash
sudo bash code/install.sh --upgrade
```

`--upgrade` виконує передбачене методикою оновлення Debian. Якщо потрібно лише встановити залежності, використайте `sudo bash code/install.sh`, без оновлення решти пакетів. Перший запуск може тривати кілька хвилин. Під час встановлення створюється окрема БД `opencart` і локальний користувач `retro_garage`; скрипт відмовиться перезаписувати вже наявну чужу БД/директорію. Root MariaDB використовує локальний Unix socket. Ніякого `GRANT ... ON *.*`, віддаленого користувача або методичного спільного пароля немає.

Після появи **READY FOR WEB INSTALLATION** зробіть скріншот. Для перевірки статусів:
```bash
systemctl --no-pager status mariadb
systemctl --no-pager status apache2
systemctl --no-pager status php8.4-fpm
php -v
php -m
sudo apache2ctl configtest
ip -4 -brief address
```

Якщо викладач вимагає саме демонстрацію secure installation, у свіжому ізольованому Debian можна додатково запустити `sudo mariadb-secure-installation` і прочитати всі запити; не змінюйте root socket authentication і не зачіпайте інші бази. Скрипт не змінює глобально облікові записи, а показує лічильники анонімних та нелокальних root-акаунтів. `mysql.service` у MariaDB може бути псевдонімом, канонічна служба — `mariadb.service`.

## 3. Чотири кроки інсталятора у браузері Windows
Відкрийте **http://localhost/opencart/install/index.php**, використовуючи саме localhost від першого до останнього кроку. Збережіть скріншоти кожного екрану.

1. **License agreement** — прочитайте ліцензію та Continue.
2. **Pre-Installation** — перевірте успішність усіх вимог/прав і Continue.
3. **Configuration** — внесіть дані:

| Поле | Значення |
|---|---|
| DB Driver | MySQLi |
| Hostname | localhost |
| Username (DB) | retro_garage |
| Password (DB) | з приватної команди нижче |
| Database | opencart |
| Port | 3306 |
| Prefix | oc_ |
| Username (Admin) | admin |
| Password (Admin) | окремий складний пароль, придуманий вами |
| E-Mail | ваша навчальна адреса |

Пароль БД згенеровано автоматично; подивіться окремою командою:
```bash
sudo cat /var/lib/retro-garage-lab2/db-password
```
**Не знімайте команду під час відеозапису, не публікуйте пароль, config.php, приватний client.cnf або email із форми.** На скріншоті Configuration приховайте персональні дані та пароль.

4. **Installation complete** — зробіть скріншот повідомлення про успішну інсталяцію. Не видаляйте `install` вручну до виконання наступного кроку.

## 4. Завершення і демонстрація
У Debian:
```bash
cd ~/lab2
sudo bash code/finish.sh
```
Сценарій перевіряє наявність конфігурацій, таблиць і адміністратора, встановлює текстову назву Retro Garage, переміщує службовий storage за межі web-root, обмежує права config.php, видаляє лише каталог /var/www/html/opencart/install та запускає перевірку. Не створює фальшивих товарів: демонстраційний каталог OpenCart залишається стандартним, налаштування асортименту — наступний етап проєкту.

Відкрийте:
- http://localhost/opencart/ — головна сторінка магазину Retro Garage;
- http://localhost/opencart/admin/ — увійдіть під своїм admin-акаунтом; зробіть скріншот панелі після входу.

Повторна діагностика:
```bash
sudo bash code/check.sh
```

## 5. Якщо виникла помилка
- Якщо браузер не відкриває localhost, перевірте `curl -I http://localhost/opencart/install/index.php` у WSL (до завершення) і статус Apache. WSL має передавати localhost Windows у Linux; перевірте, що порт 80 Windows не зайнятий іншою програмою. Якщо HTTP 403 лише з Windows, Apache обмежено локальними клієнтами; не відкривайте всім, а перевірте localhost-forwarding WSL або налаштуйте дозвіл лише на адресу Windows-хоста.
- Якщо MariaDB не запускається: `sudo journalctl -u mariadb -n 40 --no-pager`.
- Якщо Apache/PHP: `sudo journalctl -u apache2 -n 40 --no-pager`, `sudo journalctl -u php8.4-fpm -n 40 --no-pager`, `sudo tail -n 40 /var/log/apache2/error.log`.
- Якщо GitHub не скачав ZIP: завантажте офіційний [opencart-3.0.5.1.zip](https://github.com/opencart/opencart/releases/download/3.0.5.1/opencart-3.0.5.1.zip) у Windows Downloads, потім:
```bash
sudo bash code/install.sh --archive /mnt/c/Users/saxonec/Downloads/opencart-3.0.5.1.zip
```
  SHA-256 звіряється з фактично перевіреним релізом. Не вимикайте перевірку.
- Повторний запуск install.sh не видаляє керовані файли чи вже створені таблиці; якщо майстер інсталяції завершився, але є проблема з finish.sh, виправте помилку та повторіть finish.sh. Не запускайте вебмайстер повторно поверх робочого магазину.
- Для діагностики без змін: `bash tests/test.sh`. За наявності завантаженого офіційного ZIP: `bash tests/test.sh /path/to/opencart-3.0.5.1.zip`.

## 6. Матеріали для GitHub і звіту
Архів не містить сторонніх бібліотек CMS: вони завантажуються з офіційного релізу. До GitHub завантажте папку `lab2/` (code, tests, report.txt, README, screenshots, evidence). Файли `evidence-local` залишаються локальними, оскільки можуть містити деталі середовища. Якщо публікуєте вибіркові логи, перевірте їх на відсутність особистих даних та паролів.

У `screenshots/` містяться дев’ять справжніх знімків екрана з розгортання 26.12.2026 на ПК студента (WSL, Debian 13). У звіті крок 3/4 Configuration описано за введеними параметрами: окремий скріншот не зроблено. До DL NURE подається оновлений PDF. У GitHub — report.txt з актуальними результатами, скріншоти і вихідні файли.

Відеодемонстрація: https://youtu.be/3yTN0rOwasI

Стан перевірки: файл `evidence/offline-checks.txt` містить фактичні результати bash -n, тестів аргументів, root guard, SHA-256 та розпакування справжнього OpenCart 3.0.5.1. Розгортання LAMP, вебмайстер і вхід в адмінпанель виконано на ПК студента. Служби MariaDB, Apache2 і PHP-FPM активні; створено 134 таблиці та одного активного адміністратора. Вітрина Retro Garage доступна за HTTP 200; захищені конфігураційні шляхи повернули HTTP 403; каталог установлення видалено. Вибірковий текстовий опис фактичного виводу наведено в evidence/results-from-screenshots.txt. На ПК студента робоча папка має назву pzpi_23_2_tyshchenko_maksym_lab2; у командах нижче/вище шлях ~/lab2 слід замінити фактичним, якщо назва відрізняється.

Джерела:
- https://github.com/opencart/opencart/releases/tag/3.0.5.1
- https://github.com/opencart/opencart/releases/tag/3.0.5.0 (підтримка PHP 8.4)
- https://packages.debian.org/trixie/php8.4-fpm
- https://packages.debian.org/trixie/default-mysql-server
- https://github.com/NureTyshchenkoMaksym/devo-pzpi-23-2-tyshchenko-maksym
