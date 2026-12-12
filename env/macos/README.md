# macOS Tahoe на GTX 1660 SUPER (`env/macos`)

macOS 26 Tahoe как **hackintosh-VM с полным PCI-passthrough** на ноде
`bare-pve`: GTX 1660 SUPER, USB-контроллеры и onboard-аудио уходят в гостя
целиком, как у `env/windows`. Загрузчик — OpenCore
([`LongQT-sea/OpenCore-ISO`](https://github.com/LongQT-sea/OpenCore-ISO) v0.7),
графическое ускорение — сторонний драйвер
[`nullmoth/nvidia-macos-driver`](https://github.com/nullmoth/nvidia-macos-driver)
(кексты + прошивка GPU из NVIDIA `.run`).

Гость делит железо с `env/windows` и `env/ubuntu` и **взаимоисключается** с
ними: переключением рулит `scripts/gpu-arbiter.sh` (pre-start хук) и
`scripts/workstation.sh`, см. корневой README, раздел «Переключение ОС».
Арбитр узнаёт гостя по имени VM — **`macos-workstation`**, менять его нельзя.

Это не то же самое, что `env/macos-tahoe-desktop` (там описана карта GTX 950 и
OCLP без Metal) и `env/macos-tahoe-headless` (другая нода, без GPU).

## Статус

Проверено на живом стенде (VM 109):

```
Гость:      macOS 26.7.3, x86_64
GPU:        NVIDIA GeForce GTX 1660 SUPER (10de:21c4, TU116)
Драйвер:    nullmoth-nvidia 3.1, Metal Support: Metal 4
Кексты:     com.nullmoth.NVRMFB, NVRM, NVAccel, NVRMAGDC, NMXAudio — загружены
```

Оговорки со стороны самого драйвера (его собственные документы): релиз 3.1
заявлен для macOS 15, macOS 26 формально не квалифицирована, валидация Turing
помечена как `Pending`, основной тест-стенд — RTX 5060. Здесь он заработал,
но это стенд-специфичный результат, не гарантия.

## Стек

```
Нода:           bare-pve (Proxmox VE 9.2.2)
Terraform:      >= 1.16, bpg/proxmox ~> 0.124.0 (установлен 0.124.0)
Модуль:         iac-proxmox-lab//modules/pve-vm, тег modules/v0.2.0
Машина:         q35 + OVMF (efidisk, pre-enrolled keys выключены), cpu host
Диски:          virtio0 100 ГиБ raw (система), ide0 OpenCore ISO (после установки пустой),
                ide2 recovery-диск (вне Terraform, удаляется после установки)
Сеть:           virtio, vmbr0, MAC BC:24:11:F9:5D:83, адрес по DHCP
RAM / vCPU:     12288 МиБ без balloon / 4 ядра
```

## Структура

```
env/macos/
├── backend.tf     # S3 (MinIO), ключ macos/terraform.tfstate, lockfile
├── hardware.tf    # только комментарий: маппинги принадлежат env/windows
├── main.tf        # вызов pve-vm
├── outputs.tf
├── providers.tf   # API-токен, без SSH-блока (снипеты тут не заливаются)
├── variables.tf
├── versions.tf
└── README.md      # этот файл
scripts/macos-vm-setup.sh   # root@pam-часть: hookscript, args, recovery-диск
```

## Переменные

### `env/macos`

| Переменная          | По умолчанию | Описание |
|---|---|---|
| `proxmox_node`      | `bare-pve` | Нода |
| `proxmox_api_token` | — (sensitive) | API-токен `terraform@pve` |
| `cores`             | `4` | vCPU (у i5-4460 ровно 4 потока, без SMT) |
| `memory`            | `12288` | МиБ. Как у Windows-VM и Ubuntu-CT: вместе не запускаются |
| `protection`        | `true` | Флаг защиты VM в Proxmox; перед destroy/replace снять осознанно |
| `iso_file_id`       | `"none"` | OpenCore ISO в `ide0`. До установки был `local:iso/LongQT-OpenCore-v0.7.iso`; `"none"` — пустой привод |
| `gpu_primary`       | `true` | `x-vga` на карте (вывод на физический монитор). `false` — std VGA + noVNC, нужно только на время установки |
| `agent_enabled`     | `false` | QEMU guest agent; у стокового macOS его нет |

Фиксировано в `main.tf`: имя `macos-workstation` (по нему арбитр узнаёт гостя),
`os_type = "other"`, `on_boot = false`, `started = false`, CPU `host`,
`secure_boot = false`, системный диск `virtio0` 100 ГиБ raw, сеть `virtio` /
`vmbr0` / MAC `BC:24:11:F9:5D:83` (отличается от windows `…5D:82`).
`vga_type` = `none` при `gpu_primary = true`, иначе `std`.

PCI-маппинги не создаются: `gtx1660s`, `usb-xhci`, `usb-ehci1`, `usb-ehci2`,
`onboard-audio` принадлежат `env/windows` (`hardware.tf` здесь — только
комментарий). Порядок: сначала `apply` для `env/windows`, потом `env/macos`.
Это же значит, что `destroy` у `env/windows` снесёт маппинги из-под macOS.

## Установка с нуля

### 1. Что делает Terraform, а что — root@pam на ноде

Terraform (токен) создаёт VM: диски, сеть, `hostpci`, привод с OpenCore ISO.
Остальное — `root@pam`-only (Proxmox режет `hookscript` и `args` для токена)
и делается скриптом `scripts/macos-vm-setup.sh`:

- `hookscript: local:snippets/gpu-arbiter.sh`;
- `args:` — `-cpu host,vendor=GenuineIntel,+invtsc,+hypervisor,kvm=on,vmware-cpuid-freq=on`,
  `qemu-xhci` + `usb-kbd` (при `x-vga=1` у Proxmox нет эмулированной
  клавиатуры, в OpenCore picker без неё не попасть), `nec-usb-xhci.msi=off` и
  `ICH9-LPC.acpi-pci-hotplug-with-bridge-support=off` (ACPI-hotplug фикс:
  без него проброшенные устройства не видны macOS как реальные `IOPCIDevice`);
- recovery-образ `BaseSystem.img` импортируется диском на `ide2`
  (`cache=unsafe`), вне Terraform.

`args` нельзя класть в Terraform: токен получит `only root can set 'args' config`.

### 2. Порядок

```bash
# 0. Подготовить recovery-образ и положить на ноду:
#    /var/lib/vz/template/iso/BaseSystem.img
#    и LongQT-OpenCore-v0.7.iso в local:iso/

# 1. Маппинги и арбитр уже должны стоять (env/windows apply, install-gpu-arbiter.sh)

# 2. Создать VM; на установку -- std VGA и OpenCore ISO
terraform -chdir=env/macos apply \
  -var gpu_primary=false \
  -var iso_file_id=local:iso/LongQT-OpenCore-v0.7.iso

# 3. root@pam-часть (hookscript, args, recovery-диск)
ssh bare-pve bash -s -- <vmid> < scripts/macos-vm-setup.sh

# 4. Отдать железо macOS и стартануть
ssh bare-pve /usr/local/sbin/workstation.sh start macos
```

6. В OpenCore picker выбрать recovery → Disk Utility → стереть целевой диск как
   **APFS** (GUID) → Reinstall macOS Tahoe. Установка качает ~19 ГБ, несколько
   ребутов; picker переживает их.
7. Setup Assistant, локальная учётка, Remote Login (SSH). Если мастер завис на
   «Update Mac Automatically» — `qm stop` + `qm start`, прогресс сохраняется.
8. Поставить драйвер [`nullmoth/nvidia-macos-driver`](https://github.com/nullmoth/nvidia-macos-driver)
   по его README (кексты + прошивка из NVIDIA `.run`). Проверка: в
   «Об этом Mac» — GTX 1660 SUPER, Metal; `kextstat | grep nullmoth`.
9. Убрать recovery-диск (`qm set <vmid> --delete ide2`, затем unused-том),
   `terraform apply` с дефолтами (`gpu_primary = true`, `iso_file_id = "none"`),
   `qm stop` / `qm start` — картинка уходит на монитор.

## Переключение ОС

`macos-workstation` — третий гость арбитра рядом с `windows-workstation` и
`ubuntu-workstation`. Host-side привязка у macOS и Windows одинаковая
(`vfio-pci`), поэтому между ними своп PCI-драйверов не нужен, но взаимное
исключение по-прежнему работает: `pre-start` отменит старт, если запущен
любой другой гость.

```bash
ssh bare-pve /usr/local/sbin/workstation.sh status
ssh bare-pve /usr/local/sbin/workstation.sh start macos            # откажет, если кто-то запущен
ssh bare-pve /usr/local/sbin/workstation.sh start macos --force    # погасить другого -> старт
ssh bare-pve /usr/local/sbin/workstation.sh stop                   # погасить всё, ничего не стартовать
```

Игровые NTFS-диски (`games-ssd`/`games-hdd`) macOS не получает: они привязаны
к Windows-VM и монтируются на хосте только для Ubuntu-CT.

## Известные ограничения

- **`args` и `hookscript` — только root@pam.** После любого `apply`,
  пересоздающего VM, заново запустить `scripts/macos-vm-setup.sh <vmid>`.
  Обычные in-place изменения их не затрагивают.
- **Драйвер не от Apple.** Ускорение даёт сторонний `nullmoth/nvidia-macos-driver`;
  его релиз 3.1 заявлен для macOS 15, 26 формально не квалифицирована,
  Turing помечен `Pending`. Обновление macOS может сломать кексты — после
  апдейта проверять до перезагрузки.
- **Нет вывода до драйвера.** На экране OpenCore/ранней загрузки монитор может
  быть тёмным (нет GOP в OVMF для этой карты); поэтому на установку —
  `gpu_primary = false` и noVNC.
- **`x-vga=1` отключает консоль Proxmox** и эмулированную клавиатуру
  (`-vga none`) — ввод только через проброшенные USB-контроллеры или `usb-kbd`
  из `args`.
- **Локальная консоль хоста недоступна**: USB и onboard-аудио целиком у гостя.
  Доступ к `bare-pve` — SSH / IPMI.
- **Зависание Setup Assistant** на «Update Mac Automatically» лечится
  stop/start.
- **`protection = true`**: перед `destroy`/replace снять флаг.
- **Общий state-бакет**, ключ `macos/terraform.tfstate`, `use_lockfile`;
  секреты — `tf-secrets` (рецепт `pve`) / `scripts/apply-wrapper.sh`.
