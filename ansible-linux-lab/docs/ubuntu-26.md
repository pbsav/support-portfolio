# Запуск на существующей Ubuntu 26.04 VM

Контроллер использует Ansible core 2.20 с Python 3.12–3.14. Целевая Ubuntu 26.04 работает со штатным Python 3.14; PostgreSQL при включении роли — версия 18. Поддержка 22.04/24.04 в ролях сохраняется, но контроллер на Ubuntu 22.04 требует отдельного Python 3.12+.

Обновление вашей VM (в SSH-сессии Ubuntu):

```bash
cd ~/support-portfolio/ansible-linux-lab
git fetch origin
git switch main
git pull --ff-only origin main
source .venv/bin/activate
python -m pip install --upgrade -r requirements.txt
ansible-galaxy collection install -r requirements.yml
ansible-galaxy collection install -r tests/idempotency-callback.yml
ansible-playbook -i inventories/local/hosts.yml playbook.yml -K
ansible-playbook -i inventories/local/hosts.yml verify.yml -K
bash scripts/test.sh inventories/local/hosts.yml -K
```

Локальный inventory исключён из Git и не заменяется при обновлении. SSH/UFW оставьте выключенными для первого запуска. Snapshot VM нужен так же, как при первоначальной установке.

`tasks/become.yml` до Gathering Facts без повышения привилегий ищет `sudo.ws`, затем обычный `sudo` и задаёт `ansible_become_exe` для хоста. Явное значение `ansible_become_exe` в inventory имеет приоритет. На вашей VM путь `/usr/bin/sudo.ws` уже подтверждён. Системный sudo, sudoers и требование пароля роли не изменяют. Вводите свой пароль на `BECOME password`; не сохраняйте пароль в inventory.

CI на Ubuntu 26.04 использует Python 3.14 и дополнительно проверяет парольный sudo через временного пользователя без NOPASSWD. Этот тест запускается только на одноразовом GitHub runner; `tests/sudo-password.sh` не предназначен для пользовательской VM. Результаты более позднего запуска на пользовательской VirtualBox VM оформлены отдельно: [отчёт о практике](practice-report.md).

Источники совместимости: [Ansible support matrix](https://docs.ansible.com/projects/ansible/latest/reference_appendices/release_and_maintenance.html), [PostgreSQL 18 в Ubuntu 26.04](https://packages.ubuntu.com/resolute/postgresql-18).
