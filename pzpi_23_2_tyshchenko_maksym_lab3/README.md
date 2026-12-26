# Лабораторна робота №3 — Retro Garage / Apache2 на Alpine

Студент: Тищенко Максим (ПЗПІ-23-2). Дисципліна «Технології DevOps».
Наскрізний проєкт: інфраструктура інтернет-магазину класичних автомобілів Retro Garage на OpenCart 3.0.

**Статус:** код підготовлено; Bash-синтаксис, наявність необхідних директив та HTTP-відповіді HTML-прототипу перевірено у відокремленому середовищі. Docker Engine і локальний браузер у цьому середовищі недоступні. Фактична Docker-збірка, розміри образів, запуск Apache, bind mount і docker exec не виміряні. Зображення команд є позначеними демонстраційними ілюстраціями; макети сторінок — не браузерні скріншоти. Реальний протокол доступний у evidence/offline-checks.txt.

## Структура

- Dockerfile — образ Alpine 3.23 + Apache2, перевірка конфігурації та healthcheck.
- apache/httpd.conf — мінімальна конфігурація Apache, 404, журнали в файлах і stdout.
- public_html/ — index.html, 404.html, style.css.
- code/demo.sh — збірка, порівняння розмірів, запуск контейнерів і автоматичні перевірки.
- code/preview.py — допоміжний локальний HTTP-прототип (не Apache та не Docker).
- tests/test_preview.py — автономний тест вихідних файлів та HTTP-прототипу.
- evidence/ — протокол фактичних автономних тестів.
- screenshots/ — демонстраційні ілюстрації, позначені за типом.
- report.txt — звіт у текстовому форматі.

## Запуск (за потреби) на Windows 10 + WSL2 Debian

Установіть Docker Desktop з підтримкою WSL2 або Docker Engine у Debian та переконайтесь, що daemon працює. Щоб не змінювати LAMP з ЛР2, використовуються порти 8080 і 8081, а не порт 80 хоста. Для bind mount скопіюйте каталог до файлової системи Linux, наприклад:

```bash
cp -r /mnt/c/Users/saxonec/Downloads/lab3 ~/devops-lab3-docker
cd ~/devops-lab3-docker
docker version
docker info
```

Якщо каталог у Downloads має іншу назву, вкажіть фактичну назву. Docker CLI повинен мати доступ до daemon; використовуйте встановлений вами спосіб доступу (зокрема через інтеграцію Docker Desktop), не відкривайте socket стороннім.

### Автоматизована перевірка

```bash
bash code/demo.sh
```

Сценарій будує my-apache-alpine:v1, завантажує офіційний Debian-based httpd:2.4-trixie, виводить розміри обох і різницю у відсотках. Порівнюються локальні образи для однакової платформи через docker image inspect. Далі запускає два контейнери, тестує HTML та 404, друкує логи, перевіряє синтаксис Apache і процеси, перевіряє bind mount та файли журналів. Контейнери залишаються запущеними для перевірки в браузері.

Відкрийте http://localhost:8080/ і http://localhost:8080/missing та http://localhost:8081/. Завжди перевіряйте фактичні HTTP-коди; сторінка /404.html сама по собі може повертати 200, а /missing має повертати 404.

```bash
docker exec -it web_server sh
ps aux
exit
bash code/demo.sh cleanup
```

Сценарій відмовляється перезаписувати вже наявні контейнери з такими іменами, а cleanup видаляє лише контейнери, створені цим сценарієм (за службовою міткою). Логи host_logs/ залишаються після видалення контейнерів; не публікуйте їх без перевірки персональних даних.

### Ручне виконання команд з методички (альтернатива сценарію)

```bash
docker build -t my-apache-alpine:v1 .
docker pull httpd:2.4-trixie
docker images my-apache-alpine:v1
docker images httpd:2.4-trixie
docker image inspect -f '{{.Size}}' my-apache-alpine:v1
docker image inspect -f '{{.Size}}' httpd:2.4-trixie

docker run -d -p 127.0.0.1:8080:80 --name web_server my-apache-alpine:v1
curl -i http://localhost:8080/
curl -i http://localhost:8080/missing
docker logs web_server
mkdir -p host_logs
docker run -d -p 127.0.0.1:8081:80 \
  -v "$PWD/host_logs:/var/log/apache2" \
  --name web_server_mounted my-apache-alpine:v1
curl -i http://localhost:8081/
curl -i http://localhost:8081/missing
ls -l host_logs
tail -n 10 host_logs/access.log
tail -n 10 host_logs/error.log
docker exec -it web_server sh
ps aux
exit
docker stop web_server web_server_mounted
docker rm web_server web_server_mounted
```

Публікація на 127.0.0.1 замість усіх інтерфейсів навмисна. Для лабораторної роботи це зменшує зовнішню доступність, не змінюючи функціональність портів. Не запускайте ручний і автоматизований сценарії одночасно: назви контейнерів та порти збігаються. Якщо порт зайнятий, перевірте, яка служба його використовує, перш ніж змінювати налаштування.

### Автономні тести (не Docker)

```bash
bash -n code/demo.sh
python3 tests/test_preview.py
python3 code/preview.py --port 8080
# Перегляд через браузер http://localhost:8080
# Для завершення Ctrl+C.
```

На HTTP-прототипі 404 реалізовано Python-обробником для перевірки HTML. У Docker його реалізує Apache ErrorDocument; це різні середовища.

## GitHub

Завантажте папку lab3/ до репозиторію:
https://github.com/NureTyshchenkoMaksym/devo-pzpi-23-2-tyshchenko-maksym

Звіт PDF подається на DL NURE, report.txt уже входить до папки. Після фактичного запуску Docker, якщо це вимагатиме викладач, замініть демонстраційні ілюстрації реальними знімками та внесіть виміряні розміри. Наявні автономні результати залишайте з їхнім справжнім статусом.

## Джерела
- https://docs.docker.com/reference/dockerfile/
- https://docs.docker.com/engine/storage/bind-mounts/
- https://hub.docker.com/_/alpine
- https://hub.docker.com/_/httpd
- https://pkgs.alpinelinux.org/packages?branch=v3.23&name=apache2
- https://httpd.apache.org/docs/2.4/en/custom-error.html
- https://httpd.apache.org/docs/2.4/mod/mod_log_config.html.en
