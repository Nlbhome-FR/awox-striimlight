# AwoX StriimLIGHT SLW10-14 — piloter la lumière sans l'application AwoX

Lampe-enceinte **AwoX StriimLIGHT SLW10-14** (`SLW10-14AE71`) : elle apparaît comme un simple
rendu DLNA dans les logiciels de musique, alors qu'elle contient un **Linux embarqué « MozartII »
avec un démon lumière pilotable en REST**. Ce dépôt documente l'appareil et donne la procédure
complète, refaite à la main puis vérifiée : accès série, exploration système, API REST, et
intégration Home Assistant.

> **Avertissement.** Ce serveur REST **n'a aucune authentification**, et le compte console est le
> couple d'usine **`root` / `root`**. Toujours en pratique sur ces appareils : ne jamais l'exposer
> sur Internet, ne pas le brancher sur un réseau invité ou public. Et ne jamais écrire dans la
> mémoire flash de la lampe : c'est le seul moyen de la rendre irrécupérable.

## 1. Ce que c'est, matériellement

| Élément | Valeur relevée sur l'appareil |
|---|---|
| Modèle | AwoX StriimLIGHT SLW10-14 (`SLW10-14AE71`) |
| SoC | Ralink **RT3052 / RT3050F** (MIPS) |
| RAM | 64 Mo |
| Flash | NAND Hynix 32 Mio, rootfs **jffs2 monté en lecture seule** |
| Bootloader | U-Boot **3.5.3.0 « AWOX Mozart II »** |
| Noyau | **Linux 2.6.21** (compilé en 2019) |
| Shell | **BusyBox 1.26.2** (ash) |
| Firmware | **19.03.1** |

Deux services sont à retenir :

- **`/usr/local/bin/castafiore-lightd`** — le démon lumière, qui expose des objets **ubus** ;
- **`uhttpd -p 34000 -f -h /usr/local/share/restd/`** — un serveur web qui fait le pont
  **HTTP → ubus**. C'est lui, et lui seul, dont on a besoin : aucun accès série n'est nécessaire
  pour piloter la lumière au quotidien.

## 2. L'API REST (port 34000)

Remplacez `<IP>` par l'adresse de la lampe sur votre réseau local.

| Méthode | Chemin | Effet |
|---|---|---|
| `GET` | `/Light/Capability/LightStatus.json` | `{"white_light_status":{"state":bool,"level":0-100}}` |
| `GET` | `/Light/Capability/WhiteBrightness.json` | `{"brightness":0-100}` |
| `POST` | `/Light/Capability/SwitchPower.json` | corps `{"state":true}` ou `{"state":false}` |
| `POST` | `/Light/Capability/WhiteBrightness.json` | corps `{"brightness":0-100}` |

Les `POST` répondent `{"id":"<route>","status":"passed","response_code":200}` — mais **c'est le
`GET` qui fait foi** : relisez `LightStatus.json` pour vérifier que l'état a réellement changé.

```bash
# allumer
curl -s -X POST -H 'Content-Type: application/json' \
  -d '{"state":true}' http://<IP>:34000/Light/Capability/SwitchPower.json

# luminosité à 40 %
curl -s -X POST -H 'Content-Type: application/json' \
  -d '{"brightness":40}' http://<IP>:34000/Light/Capability/WhiteBrightness.json
```

Un tableau de bord interne existe sur `http://<IP>:34000/dashboard2/#/`, mais il affiche
`config_use_light = 0` : **la lumière n'apparaît pas dans son interface**, ce qui a laissé croire
que le firmware ne la gérait pas. L'API, elle, fonctionne très bien.

Le script [`scripts/awox-light.sh`](scripts/awox-light.sh) enveloppe tout ça :

```bash
export AWOX_IP="<adresse-de-la-lampe>"     # celle de VOTRE lampe
./scripts/awox-light.sh status
./scripts/awox-light.sh on
./scripts/awox-light.sh bright 40
./scripts/awox-light.sh off
```

## 3. Les mêmes commandes en ubus (utile seulement avec le shell série)

```sh
ubus call light.capability.status get '{}'
ubus call light.capability.power_state get '{}'
ubus call light.capability.power_state set '{"state":true}'
ubus call light.capability.white.brightness get '{}'
ubus call light.capability.white.brightness set '{"brightness":50}'
ubus call light.capability.dimming_level set '{"level":50}'
ubus -v list light.capability.white.brightness
```

Le pont REST → ubus est décrit dans `/usr/local/configs/restd/light.json` (et `light-white.json`,
`core.json`, `spotify.json`, `voice-control.json`) : chaque entrée associe un chemin HTTP à un
`model_name` ubus.

## 4. Refaire l'accès root par l'UART

À faire seulement si l'appareil est réinitialisé, si vous en récupérez un autre, ou pour explorer.
**Le pilotage REST de la section 2 suffit pour l'usage normal.**

1. **Ouvrir la lampe** et repérer les pads **GND / TX / RX** (série 3,3 V niveau TTL).
2. **Adaptateur USB↔UART TTL** type FT232RL — **surtout pas** un adaptateur RS232 (±12 V, il
   détruirait l'appareil). Câblage : `GND↔GND`, `TX lampe ↔ RX adaptateur`,
   `RX lampe ↔ TX adaptateur`. **Ne pas brancher le 3,3 V ni le 5 V** : la lampe est alimentée par
   sa prise secteur.
3. Terminal série : **57600 bauds, 8N1, aucun contrôle de flux**. Le noyau démarre avec
   `console=ttyS1,57600n8` ; à 115200 on n'obtient que du charabia.
4. Alimenter la lampe et **laisser défiler le bootlog sans rien taper**. U-Boot affiche son menu
   (`Please choose the operation: … 3: Boot system code via Flash`) : laisser sur **3**, qui est
   l'option par défaut.
5. Arrivé à `Welcome to MozartII` puis `SLW10-14AE71 login:`, se connecter avec le couple
   **d'usine** `root` / `root`. Invite attendue : `SLW10-14AE71[~]#`.
6. Explorer **en lecture seule** : `uname -a`, `ps`, `mount`, `ubus list`, `ubus -v list`, `netstat -an`,
   `find /usr/local/configs/restd -type f`.
7. **Ne jamais écrire dans la NAND** (`dd`, `mtd`, `flash_erase`, `vi`) : le rootfs est en lecture
   seule et c'est le moyen le plus sûr de bricker la lampe. Pas de `curl` sur l'appareil : utiliser
   `wget`, ou tester depuis un PC.

## 5. Intégration Home Assistant

Exemple de `rest_command` + curseur de luminosité. Remplacez l'adresse par celle de **votre** lampe
et, idéalement, posez une **réservation DHCP** sur son adresse MAC : si elle change, tout tombe en
timeout.

```yaml
rest_command:
  awox_light_on:
    url: "http://<adresse-de-la-lampe>:34000/Light/Capability/SwitchPower.json"
    method: POST
    content_type: "application/json"
    payload: '{"state":true}'
  awox_light_off:
    url: "http://<adresse-de-la-lampe>:34000/Light/Capability/SwitchPower.json"
    method: POST
    content_type: "application/json"
    payload: '{"state":false}'
  awox_brightness:
    url: "http://<adresse-de-la-lampe>:34000/Light/Capability/WhiteBrightness.json"
    method: POST
    content_type: "application/json"
    payload: '{"brightness":{{ brightness }}}'

input_number:
  luminosite_awox:
    name: Luminosité lampe
    min: 0
    max: 100
    step: 1
    mode: slider          # obligatoire pour obtenir un curseur
```

```yaml
alias: AwoX Luminosité
triggers:
  - trigger: state
    entity_id: input_number.luminosite_awox
actions:
  - action: rest_command.awox_brightness
    data:
      brightness: "{{ trigger.to_state.state | int }}"
```

Côté carte : un `button` avec `tap_action: {action: perform-action, perform_action:
rest_command.awox_light_on}`, et une carte `entities` sur `input_number.luminosite_awox`.
Un capteur REST sur `LightStatus.json` avec
`value_template: "{{ value_json.white_light_status.state }}"` permet d'avoir un vrai retour d'état.

## 6. Pièges rencontrés

- **Débit série** : 57600. Un flux illisible = mauvais débit ; un silence total = TX/RX inversés.
- **Shell BusyBox coincé sur le prompt secondaire `>`** (quote ou backtick non fermé) : `Ctrl+C`
  ne fonctionne pas sur cette liaison ; collez la quote manquante ou fermez/rouvrez la session.
- **Ne pas coller plusieurs commandes d'un coup** : elles partent dans le prompt secondaire et rien
  ne s'exécute.
- **L'adresse IP en dur casse tout** si la lampe en change : réservation DHCP obligatoire.
- **Lampe « absente »** : le port 34000 n'est ouvert que si l'appareil est alimenté **et** associé
  au WiFi. Diagnostiquer avec un test TCP sur 34000 (l'adresse a peut-être changé), pas seulement
  au ping.
- **La partie enceinte et la partie lumière sont deux services distincts** du même boîtier : voir
  un rendu DLNA en veille ne dit rien de l'état de la lumière.

## Licence

MIT. Le contenu de ce dépôt a été produit en rétro-ingénierie sur un appareil personnel, à des fins
d'interopérabilité. Aucune affiliation avec AwoX.
