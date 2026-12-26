# ЛР4 — IaC для Retro Garage: Ansible + Terraform

Студент: Тищенко М. В., ПЗПІ-23-2.
Наскрізний проєкт: інфраструктура інтернет-магазину класичних автомобілів Retro Garage на OpenCart 3.0.

## Призначення

Ansible конфігурує окремий Debian 13 із systemd: базові пакунки, Docker Engine, Docker Compose та Nginx. Nginx приймає HTTP на порту 80 та проксіює на демонстраційний backend, доступний тільки через loopback:18084. Це конфігурація reverse proxy, а не просто return на зовнішньому порту. Діагностичний backend є другою серверною секцією Nginx; це не розгорнутий OpenCart. Terraform незалежно керує Docker-мережею, образом nginx:alpine та контейнером з локальним портом 8082. У подальшій роботі демонстраційний backend можна замінити на сервіс OpenCart.

**Статус:** виконано автономні перевірки YAML, шаблона Jinja2, статичних структур Terraform, Bash і фактичний HTTP-запит до Python-моделі проксі. Ці перевірки не замінюють Ansible, Terraform, Nginx і Docker. Відсутність відповідних CLI/daemon зафіксована у evidence/offline-checks.txt. Ілюстрації команд у screenshots/ позначені як демонстраційні (не реальний вивід). Фактичні SSH, Ansible ping, PLAY RECAP, terraform plan/apply/destroy потрібно отримати на цільовій ВМ.

## Структура

- inventory.ini, ansible.cfg: параметри адреси і SSH.
- site.yml, templates/nginx.conf.j2: автоматизація конфігурації.
- terraform/main.tf: декларативні ресурси Docker.
- code/run-ansible.sh: реальне інтеграційне виконання і журнали.
- code/check-config.sh, tests/test_config.py: автономні перевірки.
- evidence/offline-checks.txt: справжній автономний протокол.
- screenshots/: ілюстрації та візуалізація протоколу.
- report.txt: текстовий звіт.

## 1. Підготувати окремий цільовий сервер

Не запускайте цей playbook на існуючому сервері ЛР2: він керує **повним** /etc/nginx/nginx.conf і використовує 80 (конфлікт з Apache). Потрібна окрема Debian 13 VM без сервісів на 80 та 18084, а також NAT для APT, доступний із control node приватний IP і systemd. IP 192.168.56.101 є умовним прикладом із методички. Обмежте доступ до портів 22/80 лабораторною мережею. На цільовій VM установіть:

    sudo apt update
    sudo apt install -y openssh-server python3 python3-apt sudo
    sudo systemctl enable --now ssh
    # Лише якщо користувача deployer ще не створено:
    sudo adduser deployer
    sudo usermod -aG sudo deployer
    ip -br address

На control node (наприклад, Debian WSL):

    sudo apt update
    sudo apt install -y ansible-core openssh-client python3-yaml python3-jinja2
    ansible --version
    # Лише якщо відповідного ключа ще немає:
    ssh-keygen -t ed25519

Використайте фактичну адресу VM замість 192.168.56.101:

    ssh-copy-id -i ~/.ssh/id_ed25519.pub deployer@192.168.56.101
    ssh deployer@192.168.56.101

Перевірте fingerprint хоста під час першого підключення; не відключайте перевірку ключа сервера. Закрийте SSH сесію. Змінюйте лише копію інвентарю (вона не потрапляє до Git):

    cp inventory.ini inventory.local.ini
    nano inventory.local.ini

Установіть ansible_host, ansible_user, ansible_ssh_private_key_file відповідно до власного середовища. Після підтвердження, що сервер є окремою лабораторною VM, задайте lab4_dedicated_target=true. Не публікуйте приватні ключі, паролі або фактичний інвентар. За потреби використовуйте Ansible --ask-become-pass (-K), а не вставляйте пароль в YAML.

## 2. Ручне виконання Ansible

    ansible all -i inventory.local.ini -m ping
    ansible webservers -i inventory.local.ini -m command -a "df -h"
    ansible webservers -i inventory.local.ini -m command -a "uname -r"
    ansible-playbook -i inventory.local.ini site.yml --syntax-check
    ansible-playbook -i inventory.local.ini site.yml --check --diff -K
    ansible-playbook -i inventory.local.ini site.yml -K
    ansible-playbook -i inventory.local.ini site.yml -K

Перший dry run на чистій VM прогнозує установлення пакетів, але задачі, що вимагають уже наявного Nginx/Docker, пропускаються. Dry run не доводить працездатність серверів. Перший реальний запуск створює потрібний стан; після другого негайного запуску очікується changed=0, unreachable=0, failed=0. Якщо змінилися пакунки, конфігурація або служба, перевіряйте конкретну причину changed > 0.

Перевірте через curl (замінити IP фактичним):

    curl -i --noproxy '*' -H 'Host: retro-garage.lab.local' http://192.168.56.101/
    ansible webservers -i inventory.local.ini -b -K -m command -a "systemctl is-active docker nginx"
    ansible webservers -i inventory.local.ini -b -K -m command -a "docker compose version"

Очікується HTTP 200 та "Configured via Ansible IaC!". Браузер на control node може відкрити IP без DNS; front server має default_server. Перевірка uri виконується на самій VM, після flush_handlers. Після першого запуску валідація nginx -t має підтвердити правильність конфігурації; template.validate перевіряє тимчасовий файл перед його копіюванням.

Альтернатива ручним командам: автоматизований сценарій (він запускає справжні команди і зберігає логи):

    LAB4_INVENTORY=inventory.local.ini bash code/run-ansible.sh -K

Зберігає evidence-local/ (ігнорується Git); перевіряє PLAY RECAP другого запуску. Не запускайте, якщо inventory.local.ini не вказує на власну окрему VM. Модуль apt використовує репозиторії Debian 13, не додає сторонній Docker APT-репозиторій. У Debian 13 встановлюються docker.io, docker-cli, docker-compose 2.x. Паролі та приватні ключі не входять до проєкту.

## 3. Terraform (Advanced)

Terraform виконуйте в каталозі terraform/ на окремій VM, де є Terraform CLI >=1.4 і Docker Engine з авторизованим доступом до сокета. Можна скопіювати тільки папку terraform/ до VM. Не публікуйте Docker API у незахищеній мережі; доступ до Docker є привілейованим. Інсталюйте Terraform згідно з офіційною документацією HashiCorp. Переконайтеся, що порт 8082, ім'я terraform-managed-nginx і назва мережі retro-garage-lab4-net не зайняті іншими ресурсами.

    cd terraform
    terraform --version
    docker info
    terraform init
    terraform fmt -check
    terraform validate
    terraform plan -out=lab4.tfplan
    terraform apply lab4.tfplan
    terraform output nginx_url
    curl -i --noproxy '*' http://127.0.0.1:8082/
    terraform state list
    terraform state show docker_container.nginx
    terraform plan
    terraform destroy
    terraform state list

План у новому робочому каталозі має містити 3 ресурси (мережа, образ і контейнер). Це прогноз, не виміряний результат. Перевірте план до apply. Другий plan за незмінних умов має показати відсутність змін. Аналізуйте state локально, не публікуйте його (можливі секрети та ідентифікатори). Підтверджуйте destroy лише для власного окремого state. keep_locally=true залишає кеш образу після знищення Terraform-ресурсу, щоб не прибрати образ, потрібний іншій роботі. Мережа та контейнер мають бути видалені. Зафіксуйте згенерований .terraform.lock.hcl після успішного init; цей файл не є секретом.

Контейнер доступний лише на loopback Docker-хоста. Для браузера control node, якщо Terraform запущено на VM, використайте SSH-тунель (фактичний IP):

    ssh -L 8082:127.0.0.1:8082 deployer@192.168.56.101

Потім відкрийте http://localhost:8082/ на control node. Налаштований системний Nginx на 80 та Terraform-контейнер на 8082 не конфліктують.

## 4. Автономний тест (без Docker/SSH)

    sudo apt install -y python3-yaml python3-jinja2
    bash code/check-config.sh

Перевіряє Bash, YAML, важливі інваріанти, шаблон Jinja2 і фактичну взаємодію двох локальних Python HTTP-серверів. HCL перевіряється статично на наявність ресурсів, залежностей і збалансовані дужки; це не повноцінний HCL-парсер. За наявності Ansible/Terraform CLI запускає також --syntax-check/fmt -check. Реальний запуск служб, зміну state або застосування інфраструктури автономний тест не виконує.

## 5. Здача

Розпакуйте архів і завантажте папку lab4 в репозиторій:
https://github.com/NureTyshchenkoMaksym/devo-pzpi-23-2-tyshchenko-maksym

.gitignore виключає state, плани, секрети й приватні журнали. PDF подайте в DL NURE; report.txt міститься у папці. Якщо викладач вимагає саме фактичні скріншоти, виконайте пункти 2–3 і замініть демонстраційні ілюстрації реальними результатами, зберігши чесне розмежування автономних та інтеграційних тестів.

## Джерела
- https://docs.ansible.com/projects/ansible/latest/collections/ansible/builtin/apt_module.html
- https://docs.ansible.com/projects/ansible/latest/collections/ansible/builtin/template_module.html
- https://docs.ansible.com/projects/ansible/latest/playbook_guide/playbooks_checkmode.html
- https://packages.debian.org/trixie/docker-compose
- https://nginx.org/en/docs/http/ngx_http_proxy_module.html
- https://developer.hashicorp.com/terraform/cli/run
- https://registry.terraform.io/providers/kreuzwerker/docker/3.0.2/docs/resources/container
