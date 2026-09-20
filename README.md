# Lingdong Sensing

**A low-power pet sensing and positioning system on OpenHarmony** — high-precision filtered tracking, long endurance in extreme scenarios, and all-environment caretaking for outdoor pets.

This repository is the **HarmonyOS client application** (`cnm.example.petwearablenb`, version 1.2.8): the ArkTS app that a pet owner actually holds — live pet position on a map, body temperature and activity, a 30-day health center, a geofence editor, an AI assistant, an owner community feed, and smart-home automation.

It talks directly to the cloud over a **hand-written MQTT 3.1.1 client built on raw TCP sockets** — no third-party MQTT library, no protocol parser. Sensor telemetry drives a single reactive graph (`AppStorage`), so one inbound packet lights up the pixel cat on the home screen, the floating status card, the health page, and the notification tray at the same time.

```
Device (Hi3863)  ──MQTT──►  Omega / Alpha  ──►  PHP + MySQL
                                                      │
                                          MQTT  testtopic/1
                                                      ▼
                                            ┌───────────────────┐
                                            │  This repository  │
                                            │  HarmonyOS / ArkTS│
                                            └───────────────────┘
```

---

## Table of Contents

- [What is in this repository](#what-is-in-this-repository)
- [System context](#system-context)
- [Feature tour](#feature-tour)
- [Architecture](#architecture)
- [Device payload contract](#device-payload-contract)
- [MQTT topics](#mqtt-topics)
- [Coordinates and geofencing](#coordinates-and-geofencing)
- [HTTP backend surface](#http-backend-surface)
- [Design system](#design-system)
- [Project structure](#project-structure)
- [Tech stack](#tech-stack)
- [Getting started](#getting-started)
- [Required configuration](#required-configuration)
- [Known gaps](#known-gaps)
- [References](#references)
- [License](#license)

---

## What is in this repository

| Included | Not included |
|---|---|
| The complete HarmonyOS/ArkTS application (`entry/` module) | Device firmware (Hi3863, C) |
| Hand-written MQTT 3.1.1 codec over `@ohos.net.socket` | `Omega.py` uplink service (~600 lines) |
| 21 routable pages and 20+ custom ArkTS components | `Alpha.py` downlink/configuration service (~180 lines) |
| WebView hybrid assets: AMap map, fence editor, track playback, AI chat UI | PHP REST layer (15 interfaces) |
| Design system, animations, notification logic | MySQL schema `petmonitor` (15 tables) |

Everything the app needs from the backend arrives as **one MQTT topic** and a set of **HTTP endpoints**. Both are blanked out in the committed source (see [Required configuration](#required-configuration)), so the app renders its interface but receives no data until you supply them.

---

## System context

*Lingdong Sensing* spans a full chain from sensor to screen. Understanding the whole chain is what makes the client's design choices legible:

- **Hardware** — a low-power wearable built on the HiSilicon **Hi3863** RISC-V IoT SoC. It carries an independent **GNSS** module, a **six-axis IMU** for step counting and motion classification, a contact **NTC** body-temperature sensor, an ambient temperature/humidity sensor, and a **4G Cat.1** module. Because the Hi3863 has on the order of 200 KB of RAM — not enough to run `paho-embedded-c` or `libmosquitto` — the firmware speaks a minimal MQTT subset (CONNECT / PUBLISH / PINGREQ only) assembled by hand.
- **Uplink service (`Omega`)** — Python. Parses each report, classifies motion, estimates step count by cross-validating an IMU-derived cadence against a GPS-distance estimate, evaluates the geofence, runs the automation rule engine, and pushes the full device state to the app.
- **Downlink service (`Alpha`)** — Python. A 3-second database poll guarded by an in-memory shadow cache, keeping device configuration (`upload_interval`, `upload_mode`) in sync without feedback loops.
- **Interface layer** — PHP-FPM, 15 endpoint files returning a uniform `{ code, msg, data }` shape, plus the 30-day health anomaly detection (activity drop, temperature rise, sustained fever).
- **Storage** — MySQL, 15 tables in three layers: real-time state, aggregated history, business management.
- **Client** — this repository.

---

## Feature tour

**Home** — a full-screen weather-driven scene (indoor light / overcast sky / looping rain video, cross-faded over 3 s) with an animated **pixel cat**, a frosted-glass clock-and-battery panel, and two floating cards. The cat is not a canned animation: its walk-rest cycle is interrupted and it lies down when body temperature crosses the fever line.

**Details / control center** — a gradient status card (`device online`, `battery 78%`, `pet status normal`) that turns from blue-green to red within 400 ms when temperature is abnormal, a smart-home entry card, a body-temperature card, and the four service entries: pet map, history track, geofence, health.

**Pet map & track replay** — live AMap view of the pet marker against the owner's own blue dot with avatar, and a separate page that replays the historical track from the server with `AMap.Marker.moveAlong`.

**Geofence** — pick a center on the map and drag the radius slider (20–1500 m, step 20). The app computes the Haversine distance locally, persists the fence, and pushes `app/fence/update` to the device over MQTT.

**Health center** — current readings (body temperature, humidity, steps, active and rest duration, jump count) rendered as a two-tier master/slave layout: the sensor value in large colored type, the outdoor reference from the AMap weather API in dim gray beneath it. A 30-day trend page adds local anomaly detection, and a per-day detail page breaks a single day into 24 hourly buckets with a custom canvas multi-line chart.

**AI assistant** — a WebView-hosted chat that receives the live device state as context (temperature, steps, active duration, fence status) and streams from an OpenAI-compatible endpoint. It can also act: a `find_pet` intent publishes `{"cmd":"locate"}` to the device.

**Pet Circle** — an owner community feed: image-and-text posts (up to 9 images), likes, comments, delete.

**Smart home & automation** — a device grid (`light` / `fan` / `ac`) with optimistic toggles and 3-second silent polling, plus a rule builder (trigger sensor `ntc_temp` / `temp` / `humidity`, operator `>` or `<`, threshold, target device and state).

**Account & devices** — email code plus password two-factor login, password reset, profile editing, and device binding by hardware ID with a factory PIN. One user may bind many devices; each device binds to exactly one user. The active-device switch drives the whole app.

---

## Architecture

### Runtime layers

```
┌──────────────────────────────────────────────────────────────┐
│  UI layer — ArkTS declarative components                     │
│  Index (5-tab shell) · PixelCat · PetFloatCard ·             │
│  WeatherBackground · InfoFloatingPanel · HealthCardComponent │
├──────────────────────────────────────────────────────────────┤
│  State layer — AppStorage + @StorageLink / @StorageProp      │
│  single source of truth for every live sensor value          │
├──────────────────────────────────────────────────────────────┤
│  Transport layer — GlobalDataManager (singleton)             │
│  TCPSocket · MQTT 3.1.1 codec · reconnect state machine      │
├──────────────────────────────────────────────────────────────┤
│  Side effects — NotificationUtils · preferences (3 stores)   │
│  fever and fence alerts · user/fence/city persistence        │
└──────────────────────────────────────────────────────────────┘
```

### Navigation model

Legacy `@ohos.router` throughout (`router.pushUrl` / `push` / `replaceUrl` / `back` / `getParams`); `Navigation` and `NavPathStack` are not used. `SplashPage` plays `rawfile/invideo.mp4` full-screen and replaces itself with `pages/Index`, which is a five-tab shell (`Tabs`, `barPosition: BarPosition.End`, tabs 2 and 3 preloaded):

| # | Tab | Content |
|---|---|---|
| 0 | 主页 / Home | `WeatherBackground` + `PixelCat` + `InfoFloatingPanel` + `PetFloatCard` + `WeatherFloatCard` |
| 1 | 详情 / Details | gradient status card, `SmartHomeEntryCard`, `HealthCardComponent`, service center |
| 2 | *(no label)* | `PetAiChat` — discoverable by icon only, deliberately the lowest visual weight |
| 3 | 宠圈 / Pet Circle | `MomentsTab` |
| 4 | 我的 / Profile | avatar card, settings list, logout |

21 routes are registered in `entry/src/main/resources/base/profile/main_pages.json`. Entries that need a bound device guard themselves with a toast rather than navigating to an empty page.

### Global state

There is no `PersistentStorage`, no `LocalStorage`, no `@Provide`/`@Consume`, and no `@Observed`/`@ObjectLink` in the codebase. Global state is **`AppStorage` alone**, with `@StorageLink` for two-way and `@StorageProp` for one-way binding. Every default is created once in `GlobalContext.ets` (`initDefaultData`), so a page can never read `undefined`.

| Key | Type | Written by | Read by |
|---|---|---|---|
| `ntcTemp` | number | `GlobalContext` (MQTT) | `Index`, `HealthPage`, `pixelcat`, `PetFloatCard`, `InfoFloatingPanel`, `HealthCardComponent`, `PetAiChat` |
| `envTemp` | number | `GlobalContext` (MQTT) | display only — deliberately never raises an alarm |
| `humidity` | number | `GlobalContext` | `Index`, `HealthPage`, `InfoFloatingPanel`, `PetAiChat` |
| `stepCount`, `jumpCount`, `moveDuration`, `restDuration` | number | `GlobalContext` | `Index`, `HealthPage`, `PetFloatCard`, `PetAiChat` |
| `motionStatus` | 1 / 2 / 3 | `GlobalContext` | `HealthPage`, `PetFloatCard`, `PetAiChat` |
| `battery` | number | `GlobalContext`, `Index`, `DeviceManagerPage` | `Index`, `InfoFloatingPanel`, `HealthPage`, `PetAiChat` |
| `petPos` | `[lng, lat]` WGS-84 | `GlobalContext` | `MapPage`, `TrackPage`, `Fence` |
| `fenceCenter`, `fenceRadius` | `[lng, lat]`, number | `GlobalContext`, `Fence` | `Fence`, `PetAiChat` |
| `isInsideFence` | boolean | `GlobalContext`, `Fence` | `Index`, `Fence`, `InfoFloatingPanel` |
| `lastSyncTime` | number | `GlobalContext` | `Index` (`@Watch` → 90 s link watchtower) |
| `currentDeviceId` | string | `Index`, `DeviceManagerPage` | `Index`, `TrackPage`, `DeviceManagerPage`, `PetAiChat` |
| `userName`, `userBio`, `userIcon` | string | `Index`, `UserPage` | `Index`, `UserPage`, `SmartHomePage` |
| `currentWeather`, `currentTemp`, `currentHumidity`, `currentCity` | various | `WeatherFloatCard`, `HealthPage` | `WeatherBackground` (`@Watch` → rain video), `HealthPage` |
| `globalTimeStr` | string | 1 s global clock in `GlobalContext` | clock panel |

Durable values go to `@ohos.data.preferences` instead, in three stores: `user_store` (token, name, bio, active device, deleted devices), `fence_store` (radius, center), and `MyPetSettings` (weather city code and name, managed by `ConfigManager`).

`emitter.emit({ eventId: 1 })` bridges the two: changing the city republishes the event, and `WeatherFloatCard` re-fetches the forecast.

### Native MQTT 3.1.1 client

`entry/src/main/ets/pages/utils/GlobalContext.ets` exports a singleton `globalManager` that implements the protocol by hand on top of `socket.constructTCPSocketInstance()`:

| Packet | Fixed header | Notes |
|---|---|---|
| CONNECT | `0x10` | Protocol name `MQTT`, level `0x04` (3.1.1), flags `0x02` (Clean Session), keep-alive `0x00 0x3C`, Client ID `MK_<0–999>` |
| SUBSCRIBE | `0x82` | Topic `testtopic/1`, QoS 0, packet identifier `0x00 0x01` |
| PUBLISH | `0x30` | QoS 0; remaining length produced by `encodeRemainingLength()` using MQTT's variable-length algorithm |
| PINGREQ | `0xC0 0x00` | Sent every 30 s by `setInterval` while connected |

Inbound frames arrive in `tcp.on('message')`. The payload is decoded with `TextDecoder('utf-8')`, then the JSON object is extracted by slicing from the first `{` to the last `}` — a pragmatic way to skip the MQTT header bytes, which means one JSON object per packet is expected.

`processRawData()` is the single dispatch point: it drops packets whose `deviceId` does not match the active device, then fans every field into `AppStorage.setOrCreate(...)`, so a single write refreshes only the components bound to that key.

The connection is managed by a small state machine — `isConnecting` guards against concurrent attempts, `isConnected` against re-initialisation, and a 3000 ms `reconnectTimer` retries with an optional force flag that tears down the old socket and all listeners first. A `lastSyncTimestamp` debounce (5 s) ensures exactly one `app/sync/request` is issued per connect or reconnect, never a repeated pull. `Index.ets` additionally watches `lastSyncTime` and force-reconnects after 90 s of silence.

### WebView hybrid layer

Three map surfaces and the chat UI are HTML assets in `entry/src/main/resources/rawfile/`, bridged to ArkTS in both directions:

| Asset | Purpose | Bridge |
|---|---|---|
| `map.html` | live pet + owner position | `javaScriptProxy` + `onInterceptRequest` serving a local avatar over a synthetic `https://localresource/...` URL |
| `fence_map.html` | fence center picker | map click → ArkTS (`onMapClick`) |
| `track_map.html` | history polyline + `moveAlong` playback | ArkTS → JS (`drawAdvancedTrack`, `startPlayback`) |
| `chat.html` | AI assistant | `JSBridge` exposes `getPetData`, `requestLatestData`, `sendCommand`, `requestFenceStatus`; every telemetry tick pushes into the page with `runJavaScript` |

### Notifications

`NotificationUtils.ts` publishes through `notificationManager` with `wantAgent` targeting bundle `cnm.example.petwearablenb`:

| ID | Meaning | Rate limit |
|---|---|---|
| 1001 | Body temperature ≥ 39.1 °C | 30 s |
| 1002 | Left the geofence | 30 s |
| 1003 | Returned inside the geofence | on state transition |
| 2002 | Emergency fallback | — |

Fence alerts fire on **state transitions**, not on every packet — a rising edge into "outside", and a falling edge back to "inside".

---

## Device payload contract

The app expects one flat JSON object per MQTT message on `testtopic/1`:

```ts
interface PetJsonPayload {
  deviceId?: string;       // identity check against the active device
  battery?: number;        // %
  temp?: number;           // ambient temperature — display only
  ntcTemp?: number;        // contact body temperature — the only alarm source
  humidity?: number;       // %
  stepCount?: number;
  petPos?: number[];       // [lng, lat] in WGS-84
  isInside?: boolean;      // server-side geofence verdict
  motionStatus?: number;   // 1 walking · 2 stationary/sleeping · 3 jumping/vigorous
  jumpCount?: number;
  moveDuration?: number;   // minutes
  restDuration?: number;   // minutes
  fenceCenter?: number[];  // [lng, lat]
  fenceRadius?: number;    // meters
}
```

The separation of `temp` and `ntcTemp` is deliberate and enforced in code: an ambient reading never triggers an alert. Only the contact sensor, mounted against the animal, can raise a fever notification.

The upstream reports are flattened on purpose. On the firmware the JSON string is assembled with `printf` line by line, so a nested object would mean inserting commas and newlines inside loops — a much higher error rate than one flat layer. Omega's parsing is correspondingly a single non-recursive pass.

---

## MQTT topics

| Direction | Topic | Payload |
|---|---|---|
| App subscribes | `testtopic/1` | full device state pushed by Omega |
| App publishes | `app/sync/request` | `{"action":"get_latest","device_id":"…"}` — debounced to one per connect |
| App publishes | `app/command` | `{"cmd":"locate"}` — triggered by a `find_pet` chat intent |
| App publishes | `app/fence/update` | `{"device_id":…,"fence_lng":…,"fence_lat":…,"fence_radius":…}` |

The ecosystem-wide channel map also includes `omega/1` (device uplink), `backend/+/config_update` (PHP → Alpha), `alpha/1/cmd` (Alpha → device), and a separate **port 1884** for smart-home commands, isolated from the device-data port 1883 so automation traffic never contends with telemetry.

---

## Coordinates and geofencing

The GNSS module reports raw **WGS-84**, and the database stores those raw values so the map vendor can be swapped later without touching the cloud data chain. The App converts to **GCJ-02** for AMap.

In this repository the conversion is a non-linear deflection algorithm — an out-of-China guard (longitude 73.66–135.05, latitude 3.86–53.55), offsets relative to the 105°E / 35°N reference, `transformLat` / `transformLng` sine-series expansions, and a latitude-dependent scale factor — implemented as inline JavaScript in the three map HTML assets. The ArkTS copy at `entry/src/main/ets/pages/utils/CoordTransform.ts` exists but is **not imported anywhere**; see [Known gaps](#known-gaps).

Geofencing is evaluated twice: the server sends its verdict in `isInside`, and the app independently recomputes the Haversine distance to the fence center with R = 6 378 137 m, comparing it against the radius. Alerts then fire on transitions.

---

## HTTP backend surface

All requests are `POST` with `Content-Type: application/json` and `expectDataType: OBJECT`, and all responses share the `{ code, msg, data }` envelope.

| Endpoint | Consumer |
|---|---|
| `send_code.php`, `register.php`, `login.php`, `reset_password.php` | `LoginPage`, `ForgetPassword` |
| `get_devices.php`, `bind_device.php`, `unbind_device.php`, `set_active_device.php` | `DeviceManagerPage` |
| `update_profile.php` (+ `get_profile.php`) | `UserPage` |
| device config read/write | `SettingsPage2` (sampling mode and upload interval, 3 s … 5 min) |
| `action`-dispatched smart-home API | `SmartHomePage` (`list` / `add` / `delete` / `set`) |
| `action`-dispatched automation API | `AutomationPage` (`list` / `add` / `toggle` / `delete` / `get_devices`) |
| `action`-dispatched moments API | `MomentsTab`, `MomentsPublish` (`list` / `like` / `comment` / `delete` / `publish`) |
| 30-day health summary + daily list | `HealthHistoryPage`; 24-hour breakdown for `HealthDetailPage` |
| track history | `TrackPage` |

External services used directly by the client:

- **AMap** weather API for the current city, for the dynamic background and the outdoor reference row in the health cards.
- **AMap JS SDK 2.0** inside WebView for all maps.
- **An OpenAI-compatible chat completions endpoint** (Volcano Engine Ark / Doubao-shaped) for the health insight text and the AI assistant, consumed with streaming.

---

## Design system

The visual language is documented in more detail in the frontend architecture write-up referenced below. In short:

| Role | Value |
|---|---|
| Base background | `#F7F9F8` — cool-tinted gray-green; keeps perceived brightness while cutting about 15% of the luminance stimulus versus pure white |
| Primary accent | `#2E5C31` — titles and highest emphasis |
| Secondary accent | `#439B47` — buttons, selected states |
| Gradient light green | `#60B664` — large gradients and background glow |
| Card face | `#FFFFFF` — the only card color |
| Fever warning | `#FF4D4F` — reserved exclusively for abnormal body temperature |

Three principles carry through every screen:

- **One hue, three lightness levels.** Users rank information importance without a shift in color perception.
- **Color scarcity.** Red appears only when the animal's temperature crosses 39.1 °C. Because it is almost never seen, its arrival is maximally salient.
- **Zero hard boundaries.** No dividers separate cards; hierarchy comes from shadows, corner radii (12 px on small cards, 24 px on top-level cards), and background contrast. Frosted-glass panels sample the pixels behind them through the system's rendering pipeline.

Motion is choreographed, not decorative: the four fever reactions (status card gradient, shadow glow, floating card background, status text) share one 400 ms duration and one easing curve — the synchronized-transition principle. Weather backgrounds cross-fade over 3 s rather than cutting.

---

## Project structure

```
Lingdong-Sensing/
├── AppScope/
│   ├── app.json5                      # bundle cnm.example.petwearablenb, v1.2.8
│   └── resources/base/element/        # app_name, layered icon
├── entry/
│   ├── build-profile.json5            # stageMode, target default
│   ├── obfuscation-rules.txt
│   └── src/
│       ├── main/
│       │   ├── module.json5           # abilities, permissions, background mode
│       │   ├── ets/
│       │   │   ├── entryability/      # EntryAbility — SplashPage, background task
│       │   │   ├── entrybackupability/
│       │   │   └── pages/
│       │   │       ├── Index.ets      # 5-tab shell + shared cards
│       │   │       ├── SplashPage.ets
│       │   │       ├── MapPage.ets · TrackPage.ets · Fence.ets
│       │   │       ├── Health*.ets    # current · 30-day trends · daily detail
│       │   │       ├── PetAiChat.ets · MomentsTab.ets · MomentsPublish.ets
│       │   │       ├── SmartHomePage.ets · AutomationPage.ets
│       │   │       ├── DeviceManagerPage.ets · UserPage.ets
│       │   │       ├── LoginPage.ets · ForgetPassword.ets
│       │   │       ├── SettingsPage.ets · SettingsPage2.ets · CitySettingsPage.ets
│       │   │       ├── pixelcat.ets · PetFloatCard.ets · WeatherFloatCard.ets
│       │   │       ├── WeatherBackground.ets · InfoFloatingPanel.ets
│       │   │       └── utils/
│       │   │           ├── GlobalContext.ets     # MQTT client + AppStorage defaults
│       │   │           ├── NotificationUtils.ts  # fever / fence alerts
│       │   │           ├── ConfigManager.ts      # city, weather prefs
│       │   │           └── CoordTransform.ts     # WGS-84 → GCJ-02 (unused, see gaps)
│       │   └── resources/
│       │       ├── base/{element,media,profile}  # 44 media assets, 21 routes
│       │       ├── dark/element/
│       │       └── rawfile/                      # map/fence/track/chat HTML, videos
│       ├── ohosTest/ · test/ · mock/
├── hvigor/hvigor-config.json5
├── code-linter.json5
└── oh-package.json5
```

---

## Tech stack

| Layer | Choice |
|---|---|
| Platform | HarmonyOS, stage model, API 22 target / API 12 minimum |
| Language & UI | ArkTS declarative UI, `@Entry` / `@Component` / `@Builder` |
| State | `AppStorage` with `@StorageLink` / `@StorageProp`; `@ohos.data.preferences` for durability |
| Transport | `@ohos.net.socket` TCPSocket + hand-written MQTT 3.1.1 |
| Maps | AMap JS SDK 2.0 in WebView, `@kit.LocationKit` for the owner's position |
| Charts | custom canvas components (`MultiLineChart`, tooltip rendering) |
| Navigation | `@ohos.router` |
| Notifications | `@ohos.notificationManager` + `wantAgent` |
| Runtime dependencies | **none** — no third-party libraries at all; the only ohpm packages are the test harnesses `@ohos/hypium` and `@ohos/hamock` |

The absence of dependencies is a design outcome, not an oversight: the protocol layer had to be hand-written for symmetry with the RAM-constrained firmware, and every remaining capability was small enough to implement directly.

---

## Getting started

### Prerequisites

- **DevEco Studio** with the HarmonyOS SDK (model version 6.0.2, API 22 target — API 12 is the minimum compatible device level).
- A signing configuration: the root `build-profile.json5` references `signingConfig: "default"`, which DevEco Studio provisions through *File → Project Structure → Signing Configs*. Without it the build fails.
- A HarmonyOS device or emulator. `module.json5` targets `phone`, `tablet`, and `2in1`.

### Build and run

1. Open the project root in DevEco Studio. It generates the hvigor wrapper on first open (the wrapper is not committed).
2. Let `ohpm` finish syncing; `oh-package-lock.json5` pins `@ohos/hypium` 1.0.25 and `@ohos/hamock` 1.0.0 for tests only.
3. Select the `entry` module and the `default` product, then **Run**.
4. For command-line builds, DevEco's hvigor wrapper exposes the usual tasks (`hvigorw assembleHap`); run `hvigorw --help` to see the flags for your plugin version.
5. Lint rules live in `code-linter.json5`: `plugin:@performance/recommended`, `plugin:@typescript-eslint/recommended`, and twelve `@security/no-unsafe-*` crypto rules — the AES, hash, DH, DSA, ECDSA, RSA, and 3DES variants are errors.

Tests are the stock hypium scaffolding (`entry/src/test`, `entry/src/ohosTest`) and do not yet cover application logic.

---

## Required configuration

The published source has been stripped of its endpoints. The app is source-complete and renders its interface, but no data will arrive until you provide these:

| What | Where |
|---|---|
| MQTT broker address | `GlobalContext.ets` — the `address` field of the `NetAddress` literal (port 1883, `family: 1`) |
| HTTP API base URL | `serverUrl` in `LoginPage`, `ForgetPassword`, `UserPage`, `DeviceManagerPage`, `SmartHomePage`, `AutomationPage`, `MomentsTab`, `MomentsPublish`; the URL literals in `Index`, `HealthHistoryPage`, `HealthDetailPage`, `TrackPage`; `serverSetUrl` / `serverGetUrl` in `SettingsPage2` |
| AMap key | `AMAP_KEY` in `WeatherFloatCard.ets` and in `HealthPage.ets` (the latter is empty, so the health page's outdoor reference row cannot load), plus the `AMapLoader.load` key and `securityJsCode` in `map.html`, `fence_map.html`, `track_map.html` |
| AI endpoint | `API_CONFIG` in `rawfile/chat.html` (`url`, `apiKey`, `model`) |

> **Security note.** A few third-party keys are hardcoded in the source rather than read from configuration — most notably in `WeatherFloatCard.ets` and in the health pages' AI calls — and the cleartext-traffic allowance in `module.json5` plus `network_config.json` is pinned to a specific development host. If you fork this project, rotate any credentials that were committed, move them into configuration, and narrow the cleartext allowance before shipping. Client-side keys are visible to anyone who unpacks the HAP — restrict them server-side by bundle name or referrer instead of relying on secrecy.

---

## Known gaps

Recorded honestly so contributors know what is real and what is scaffolding:

- **Duplicated and dead code.** `Indexcopy.ets`, `Indexcopy2.ets`, `LoginPage1.ets`, `LoginPage3.ets`, `XHealthDetailPage.ets`, `XHealthHistoryPage.ets`, and `utils/copy-GlobalContext.ets` are earlier revisions that are unreferenced. `CoordTransform.ts` implements WGS-84 → GCJ-02 but nothing imports it, because the live conversion happens inside the WebView assets; the two copies can drift apart.
- **Duplicate symbol.** `SettingsPage2.ets` is live and reachable, but its struct is also named `SettingsPage`, colliding with `SettingsPage.ets`.
- **Duplicate registrations.** `tcp.on('message')` is bound twice in `executeConnect()`, and `windowStage.loadContent('pages/SplashPage', …)` is called twice in `EntryAbility.onWindowStageCreate`.
- **No localisation.** `resources/` contains only `base` and `dark`; there is no `zh_CN` / `en_US` qualifier directory, so all user-facing strings are hardcoded Chinese. The dark theme directory exists but duplicates the single light colour entry, and the ability requests `COLOR_MODE_NOT_SET`.
- **App name mismatch.** `AppScope` declares `app_name` as `PetWearableNB` while the launcher label comes from `EntryAbility_label` ("灵动感知").
- **Unregistered ability.** `EntryBackupAbility` exists but is not declared in `module.json5`.
- **Two conflicting AI descriptions.** The published write-ups describe the assistant as DeepSeek V4 Pro; the code in this repository targets an OpenAI-compatible Volcano Engine Ark endpoint. Treat the code as authoritative.
- **No history caching on device.** Every historical view is a server round trip; only live values come over MQTT.

---

## References

The three technical write-ups that document this system end to end:

- *Lingdong Sensing — Frontend Interaction Architecture* — ArkTS component design, `AppStorage` reactive driving, and native MQTT integration.
- *Lingdong Sensing — Backend Architecture Teardown* — dual service processes, shadow caching, the IMU algorithm engine, and a pure native MQTT implementation.
- *Lingdong Sensing — Project Details* — hardware platform, sensor selection, the communication protocol, the coordinate chain, and full-chain low-power design.

---

## License

Released under the **MIT License**. See [LICENSE](LICENSE).

Copyright (c) 2026 Marcus-Julius-Maximus.
