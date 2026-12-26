# Завантаження до студентського репозиторію

Розпакуйте архів. Його кореневі елементи — `pract2/` та `.github/workflows/pract2-cicd.yml`.

## У GitHub через вебінтерфейс

1. Відкрийте репозиторій, гілку main. Оберіть Add file → Upload files та завантажте папку pract2.
2. Перевірте, що файл workflow є саме за адресою `.github/workflows/pract2-cicd.yml`. Прихована папка .github може не перенестися через браузер. Якщо так, створіть файл через Add file → Create new file із назвою `.github/workflows/pract2-cicd.yml` і вставте його вміст із архіву. Не видаляйте існуючі workflow.
3. Commit changes. Відкрийте Actions → PR2 CI-CD (Blue-Green lab). Push до main запускає workflow; також доступний Run workflow на main.
4. Залежно від політики репозиторію дозвольте GitHub Actions та публікацію package у GHCR. GITHUB_TOKEN генерується GitHub автоматично; PAT не потрібен для цього workflow. Якщо GHCR уже містить package із таким ім'ям, переконайтеся, що репозиторію надано доступ до нього.
5. За бажанням налаштуйте SonarQube: створіть проєкт із ключем devops-pract2-inventory-api, у Settings → Secrets and variables → Actions додайте repository variable SONAR_HOST_URL (URL доступного runner серверу) та repository secret SONAR_TOKEN. Якщо сервер не доступний з hosted runner, потрібен відповідний self-hosted runner або інший мережевий доступ. Не додавайте секрети у код.
6. Після успішного запуску можна додати до звіту реальні скріншоти Actions та GHCR. Його jobs: quality, build_pr (тільки PR) або package → staging → production_demo (main).

## Або Git CLI

```bash
git clone https://github.com/NureTyshchenkoMaksym/devo-pzpi-23-2-tyshchenko-maksym.git
cd devo-pzpi-23-2-tyshchenko-maksym
git switch main
git pull --ff-only origin main
# Скопіюйте pract2 і .github/workflows/pract2-cicd.yml з архіву;
# перевірте, що не замінюєте чужі файли.
git add pract2 .github/workflows/pract2-cicd.yml
git commit -m "feat: add CI/CD and deployment strategy lab"
git push origin main
```

Якщо main захищена, відкрийте Pull Request і інтегруйте зміни за правилами репозиторію.

## Для справжнього production (план, не виконана частина)

Використати захищене environment production і окремий довірений runner із доступом до балансувальника та платформи. Зберігати active slot і стабільний digest у постійному сховищі; розгортати новий digest тільки в неактивний слот. Виконати readiness, інтеграційний smoke, переключити LB атомарно, спостерігати за реальними метриками (5xx, p95, кількість запитів), за потреби переключити LB на збережений слот і перевірити відновлення. Після вікна спостереження зберегти новий digest як стабільний. Не використовувати APP_FAULT або X-Lab-Production у виробничому коді. Додати TLS, справжній reverse proxy/LB, зовнішню телеметрію, журнал релізів і доступ лише за мінімальними правами.
