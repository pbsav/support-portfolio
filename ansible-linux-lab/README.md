# Ansible Linux Infrastructure Lab

Практический **учебный проект** для подготовки к стажировке системного администратора: Linux, Ansible, Nginx, PostgreSQL, systemd, диагностика и GitHub Actions. Проект не является продуктом VK Tech и не подтверждает коммерческий опыт. Он показывает подход к инфраструктуре как к коду и даёт воспроизводимые задания для самостоятельной практики.

**Проверено в CI 29.11.2026:** все шесть комбинаций Ubuntu 22.04/24.04/26.04 и PostgreSQL прошли успешно. На Ubuntu 26.04 отдельно проверен sudo с настоящим паролем. Ansible core 2.20 поддерживает Python 3.12–3.14; на 26.04 используется PostgreSQL 18. [Отчёт проверки](docs/validation.md) · [CI run](https://github.com/pbsav/support-portfolio/actions/runs/46287746859) · [ветка проекта](https://github.com/pbsav/support-portfolio/tree/feat/ansible-linux-lab/ansible-linux-lab) · [черновик PR](https://github.com/pbsav/support-portfolio/pull/1).

**Практика на пользовательской VM:** развёртывание Ubuntu 26.04, идемпотентность без БД, обнаружение сбоя Nginx, восстановление, SQL и проверки после перезагрузки подтверждены присланным выводом терминала. Идемпотентность с включённой БД на этой VM пока не подтверждена отдельным результатом test.sh. [Отчёт о практике](docs/practice-report.md) · [Описание для портфолио и резюме](docs/portfolio.md).

## Архитектура

```text
Управляющий Linux/WSL2 узел (Python 3.12–3.14, Ansible)
       │ SSH с проверкой ключа хоста + sudo
       ▼
Отдельная Ubuntu Server VM 22.04 / 24.04 / 26.04, systemd
 ├─ baseline: пакеты, sysctl, опциональные SSH/UFW
 ├─ nginx: статическая страница :80 и GET /healthz
 ├─ postgresql (опция): 14 / 16 / 18, localhost:5432, peer через сокет
 └─ healthcheck.timer → service (nobody) → HTTP, systemd, диск, pg_isready
                                           └─ журнал systemd, exit code
```

Достаточно одной VM с 2 CPU, 2 GB RAM и 15 GB диска. Для PostgreSQL удобно 4 GB RAM. Это ориентиры для учебного стенда, не sizing production. VM должна иметь доступ к Ubuntu apt-репозиториям; управляющая машина — к PyPI и Ansible Galaxy. Windows не используется как управляющий узел напрямую: нужны Linux или WSL2. Хосты не создаются самим Ansible.

## Структура

```text
ansible.cfg                  # роли, inventory, проверка SSH host key
playbook.yml                 # применение; serial: 1, become, preflight
verify.yml                   # поведенческие проверки
inventories/lab/              # безопасный пример, применение заблокировано
inventories/ci/               # localhost для временных CI VM
roles/{baseline,nginx,postgresql,healthcheck}/
scripts/test.sh               # converge → repeat → verify
scripts/check-idempotency.py  # анализ JSON по всем хостам
scripts/incident.sh           # остановка Nginx и восстановление с trap
tests/idempotency-callback.yml
docs/{security,runbook,validation}.md
```

В портфолио workflow расположен в `../.github/workflows/ansible-lab.yml`. ZIP сохраняет ту же структуру: корень `ansible-linux-lab-project/` содержит `.github/` и подпапку `ansible-linux-lab/`. После распаковки переходите в `ansible-linux-lab-project/ansible-linux-lab`. Если публикуете отдельный репозиторий, делайте `git init` в `ansible-linux-lab-project/`: workflow будет работать без изменения путей.

## Быстрый запуск

1. Создайте отдельную Ubuntu VM, снимок и доступ к консоли гипервизора. Создайте обычного пользователя с sudo, установите `openssh-server` и Python 3. Убедитесь, что SSH по ключу и sudo работают. Не используйте действующий Zabbix-сервер или VM с важными данными: роль Nginx владеет всей `/etc/nginx/nginx.conf`.
2. На управляющем Ubuntu/Linux-узле:

```bash
sudo apt-get update
sudo apt-get install -y python3-venv python3-pip openssh-client
cd ansible-linux-lab
python3 -m venv .venv
source .venv/bin/activate
python -m pip install -r requirements.txt
ansible-galaxy collection install -r requirements.yml
ansible-galaxy collection install -r tests/idempotency-callback.yml
cp -r inventories/lab inventories/local
```

Зависимости Python ограничены совместимыми сериями; коллекции закреплены. CI сохраняет фактически разрешённые версии. Для точного повторения успешного CI используйте его `python-packages.txt`. Контроллер требует Python 3.12–3.14: используйте Ubuntu 24.04 или 26.04. Целевой Ubuntu 22.04 работает со штатным Python 3.10. Для контроллера на 22.04 нужен отдельный Python 3.12+.

3. В `inventories/local/hosts.yml` замените `192.0.2.10` и пользователя на свои. Адрес из примера зарезервирован для документации. В `inventories/local/group_vars/all.yml` установите:

```yaml
lab_confirm_dedicated_host: true
postgresql_enabled: false  # true — установить локальный PostgreSQL
baseline_manage_firewall: false
baseline_manage_ssh: false
```

4. Подключитесь вручную и сверьте отпечаток SSH-ключа с консолью VM. Не отключайте `host_key_checking`. Проверьте соединение и состав хостов:

```bash
ssh ubuntu@YOUR_VM_IP
# Выйдите из SSH после проверки sudo -v.
ansible-inventory -i inventories/local/hosts.yml --graph
ansible -i inventories/local/hosts.yml lab -m ansible.builtin.ping
ansible-playbook -i inventories/local/hosts.yml playbook.yml --list-hosts
ansible-playbook -i inventories/local/hosts.yml playbook.yml --syntax-check
ansible-playbook -i inventories/local/hosts.yml playbook.yml -K
ansible-playbook -i inventories/local/hosts.yml verify.yml -K
curl --fail http://YOUR_VM_IP/healthz
```

`-K` запрашивает пароль sudo, не SSH. Пароль не хранится в inventory. При passwordless sudo флаг можно опустить. Сначала проверьте обычное применение, затем включайте сетевые ограничения по [инструкции безопасности](docs/security.md).

## Роли и переменные

| Переменная | По умолчанию | Назначение |
|---|---|---|
| `lab_confirm_dedicated_host` | `false` | Явно разрешает изменение выделенной VM |
| `postgresql_enabled` | `false` | Установка локального PostgreSQL |
| `baseline_manage_ssh` | `false` | Запрет root/password SSH после подтверждения ключа |
| `baseline_key_access_confirmed` | `false` | Подтверждение работающего non-root SSH по ключу |
| `baseline_manage_firewall` | `false` | Включение UFW с allow-правилами перед deny |
| `baseline_admin_cidr` | пусто | Разрешённый источник SSH, обязателен для UFW |
| `baseline_http_cidr` | пусто | Разрешённый источник HTTP, обязателен для UFW |
| `baseline_ssh_port` | `22` | Должен совпадать с `ansible_port`; SSH-порт не меняется |
| `nginx_site_title` | название lab | Заголовок страницы, HTML-экранирование |
| `healthcheck_disk_used_limit` | `90` | Проверка падает при использовании диска ≥ порога |

Переменные ролей находятся в `defaults/main.yml`; inventory переопределяет значения. Не задавайте `postgresql_enabled` внутри роли в обход inventory: от него также зависит healthcheck. PostgreSQL использует штатный кластер `main` и порт 5432; установка на VM с существующей БД не поддерживается. При переключении `postgresql_enabled` в false уже установленная БД **не удаляется и не останавливается**.

Шаблон Nginx проверяется `nginx -t -c %s` до замены файла; SSH — `sshd -t`, Bash — `bash -n`. Handlers применяют sysctl, reload Nginx/SSH, restart PostgreSQL и перечитывание systemd только после изменения соответствующих файлов. Изменение PostgreSQL требует краткого перезапуска.

## Тестирование

```bash
ansible-lint
bash scripts/test.sh inventories/local/hosts.yml -K
# Уже настроенный стенд: прогноз изменений без применения
ansible-playbook -i inventories/local/hosts.yml playbook.yml --check --diff -K
```

`test.sh` делает реальное применение, второй запуск с JSON callback и verify. Парсер требует `changed=0`, `failures=0`, `unreachable=0`, `rescued=0`, `ignored=0` у каждого хоста и отклоняет пустую статистику. Логи сохраняются в `artifacts/`, который исключён из Git. Это проверка идемпотентности состояния, а не гарантия отсутствия внешних изменений между запусками.

Первый `--check` на пустой машине не является установкой: пакеты, каталоги и службы ещё отсутствуют, поэтому зависимые задачи могут завершиться ошибкой. Проверяйте check mode после реального converge. Verify и инцидент требуют реальных работающих служб, их не запускают с `--check`.

CI выполняет lint, syntax check, converge, второй запуск, verify, check mode, `systemd-analyze verify`, ShellCheck и контролируемый отказ Nginx. Матрица: Ubuntu 22.04/24.04/26.04 × PostgreSQL выключен/включён. Это временные GitHub-hosted VM с локальным Ansible connection; CI не обращается к вашей VM и не получает SSH-секретов. SSH/UFW в этой матрице выключены: их обязательно проверять отдельно с консольным доступом. Проверка после перезагрузки — тоже отдельный ручной этап.

Текущий статус и границы доказательств: [docs/validation.md](docs/validation.md). Запуск workflow и его результат — разные вещи; успешность подтверждается зелёным run и логами.

## Мониторинг и учебный инцидент

Каждую минуту systemd запускает проверки службы Nginx, точного ответа `/healthz`, заполнения `/` и, при включении БД, `pg_isready`. При ошибке service получает failed status и ненулевой exit code. Следующий timer-запуск повторит проверку; автоматического рестарта Nginx и отправки уведомлений нет. История доступна через journald.

```bash
# На целевой VM, только в согласованное время учебного сбоя:
sudo systemctl list-timers ansible-lab-healthcheck.timer
sudo systemctl start ansible-lab-healthcheck.service
sudo journalctl -u ansible-lab-healthcheck.service -n 30 --no-pager
# Скопируйте scripts/incident.sh на VM и выполните:
sudo bash incident.sh
```

Сценарий останавливает Nginx, требует ошибку healthcheck и восстанавливает службу через trap даже при ошибке. После восстановления повторяет проверку. Вызов `systemctl start` oneshot-проверки не заменяет проверку срабатывания таймера по расписанию: дождитесь следующего запуска и посмотрите журнал. [Runbook и шаблон отчёта](docs/runbook.md).

## Ограничения и безопасность

- Это одноузловой lab, без HA, TLS, балансировки, Kubernetes, резервного копирования и централизованных алертов. HTTP допустим только в изолированной учебной сети; Интернет-публикация не предусмотрена.
- Локальный `/healthz` проверяет Nginx, а не пользовательский путь через сеть. Отдельно выполните curl с управляющего узла; он выявляет проблемы UFW/маршрутов.
- PostgreSQL: локальная учебная установка без пользователей приложения, миграций и паролей. `SELECT 1` проверяет SQL через peer; `pg_isready` проверяет готовность, не бизнес-логику и не восстановление backup.
- Безопасный default не включает управление SSH/UFW. Существующие firewall-правила не сбрасываются. Переключение флагов обратно в false не отменяет уже применённую конфигурацию.
- Проект изменяет сервер через sudo и полностью заменяет nginx.conf. Делайте snapshot. Не запускайте на production и существующем сервере БД.
- Секреты, личные IP и логи не коммитятся; для будущих секретов используйте Ansible Vault. `--diff` не подходит для задач с секретами; добавляйте `no_log: true` и `diff: false`.

## Как показать проект на собеседовании

После самостоятельного запуска можно описать его как: «Учебный Ansible Linux Infrastructure Lab: настроил Ubuntu VM, роли Nginx и локального PostgreSQL, healthcheck через systemd, проверил повторный запуск и восстановление после отказа; результаты приложены в журнале практики». Оставляйте только выполненные вами действия и реальные доказательства. CI, написанный помощником, сам по себе не подтверждает личный опыт эксплуатации.

## Документация инструментов

- [Ansible: template и validate](https://docs.ansible.com/projects/ansible/latest/collections/ansible/builtin/template_module.html)
- [Ansible Lint: установка](https://docs.ansible.com/projects/lint/installing/)
- [Ansible: check mode](https://docs.ansible.com/projects/ansible/latest/playbook_guide/playbooks_checkmode.html)

Запуск и обновление существующей Ubuntu 26.04 VM: [docs/ubuntu-26.md](docs/ubuntu-26.md). На 26.04 CI использует управляющий Python 3.14; дополнительно проверяется реальная аутентификация через sudo с паролем.
