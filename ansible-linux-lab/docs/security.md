# Безопасное включение SSH и firewall

Выполняйте только на выделенной VM со snapshot и работающей консолью. Перед изменениями откройте вторую SSH-сессию, проверьте ключевой вход обычного пользователя и `sudo -v`. После применения не закрывайте старую сессию, пока новый вход не сработал.

В локальном inventory:

```yaml
baseline_manage_ssh: true
baseline_key_access_confirmed: true
baseline_manage_firewall: true
baseline_ssh_port: 22
baseline_admin_cidr: "192.168.56.1/32"  # фактический адрес источника SSH, учитывая NAT
baseline_http_cidr: "192.168.56.0/24"   # ваша изолированная сеть клиентов
```

Это пример, не универсальные адреса. Порт должен совпадать с `ansible_port`. Роль не меняет SSH Port: учитывайте существующую конфигурацию и socket activation Ubuntu. UFW сначала добавляет разрешения, затем включает deny incoming. Правила для исходящих соединений разрешающие; egress filtering не реализован. Старые allow-правила остаются и могут расширять доступ: проверьте `sudo ufw status numbered` и IPv6 (`IPV6=yes` в `/etc/default/ufw`).

Роль устанавливает ранний SSH drop-in и проверяет синтаксис перед reload. В SSH обычно действует первое найденное значение; более ранние директивы основного файла и Match-блоки могут изменить результат. `verify.yml` проверяет глобальный `sshd -T`, но для Match дополнительно проверьте `sudo sshd -T -C user=ubuntu,host=lab,addr=CLIENT_IP`. Не полагайтесь только на имя drop-in. После применения выполните новый SSH-вход по ключу, убедитесь в запрете пароля, HTTP из разрешённой сети и запрете соединений из запрещённой.

Проверки на VM:

```bash
sudo sshd -t
sudo sshd -T | grep -E 'permitrootlogin|passwordauthentication|kbdinteractiveauthentication'
sudo ufw status verbose
sudo ss -lntp
```

Если доступ потерян, используйте консоль: `sudo ufw disable`; проверьте разрешённые CIDR и порт. Для отката SSH удалите только `/etc/ssh/sshd_config.d/00-ansible-lab.conf`, выполните `sudo sshd -t && sudo systemctl reload ssh`. Смена флага на false не удалит файл или firewall-правила. Полный откат lab — восстановление snapshot; БД вручную не удаляйте. Резервные nginx-файлы `nginx.conf.*~` создаются Ansible при изменении, но snapshot надёжнее для полного отката.

SSH-ключи и Vault-пароль хранятся вне репозитория. Для будущих секретов: `ansible-vault create inventories/local/group_vars/vault.yml`, применение с `--ask-vault-pass`. Сейчас роли не требуют секретов БД, расшифрованный пример не нужен. Никогда не публикуйте Vault-пароль вместе с зашифрованным файлом.
