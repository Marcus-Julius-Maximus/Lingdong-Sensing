# Lingdong Sensing

**A low-power pet sensing and positioning system on OpenHarmony** — high-precision filtered tracking, long endurance in extreme scenarios, and all-environment caretaking for outdoor pets.

This repository is the **HarmonyOS client application** (`cnm.example.petwearablenb`, version 1.2.8): the ArkTS app a pet owner actually holds. Live position on a map, body temperature and activity at a glance, a 30-day health center, a geofence editor, an AI assistant that knows the animal's current state, an owner community feed, and smart-home automation driven by the pet's own sensors.

It talks to the cloud over a **hand-written MQTT 3.1.1 client built directly on raw TCP sockets** — no third-party MQTT library, no protocol parser, every packet header assembled byte by byte. Inbound telemetry lands in a single reactive graph (`AppStorage`), so one packet lights up the pixel cat on the home screen, the floating status card, the health center, and the notification tray at the same moment.

```
  ┌──────────────┐        ┌──────────────┐        ┌──────────────────┐
  │   Wearable   │ MQTT   │  Mosquitto   │        │   Omega (uplink) │
  │   Hi3863     │ ─────► │   broker     │ ─────► │   Alpha (down)   │
  │ GNSS · IMU   │        │  1883 / 1884 │        │   PHP · MySQL    │
  │ NTC · 4G     │        └──────────────┘        └──────────────────┘
  └──────────────┘                                         │
                                            MQTT  testtopic/1
                                                           ▼
                                                 ┌───────────────────┐
                                                 │  This repository  │
                                                 │  HarmonyOS · ArkTS│
                                                 └───────────────────┘
```

---

## Table of Contents

- [Highlights](#highlights)
- [What is in this repository](#what-is-in-this-repository)
- [System context](#system-context)
- [Feature tour](#feature-tour)
- [Architecture](#architecture)
- [Device payload contract](#device-payload-contract)
- [Sensor semantics](#sensor-semantics)
- [MQTT topics](#mqtt-topics)
- [Coordinates and geofencing](#coordinates-and-geofencing)
- [HTTP backend surface](#http-backend-surface)
- [Design system](#design-system)
- [Project structure](#project-structure)
- [Tech stack](#tech-stack)
- [Getting started](#getting-started)
- [Configuration](#configuration)
- [Extending the app](#extending-the-app)
- [Roadmap](#roadmap)
- [Glossary](#glossary)
- [References](#references)
- [License](#license)

---

## Highlights

- **Zero third-party runtime dependencies.** No MQTT library, no map SDK package, no chart library, no state-management framework. The only ohpm packages in the lockfile are the hypium and hamock test harnesses.
- **A protocol written by hand, on purpose.** MQTT 3.1.1 CONNECT, SUBSCRIBE, PUBLISH and PINGREQ are assembled into `Uint8Array` buffers and pushed through `@ohos.net.socket` — the same minimal subset the RAM-constrained firmware speaks, so both ends of the link are built from the same understanding of the protocol.
- **One reactive graph.** `AppStorage` holds every live sensor value; components bind with `@StorageLink` and `@StorageProp`. A single field update re-renders exactly the components that read it — no manual refresh calls anywhere.
- **Temperature as behaviour.** Crossing 39.1 °C is not just a label change. The pixel cat immediately lies down and starts breathing heavily, the status card's gradient and glow turn red, the floating card shifts four visual properties at once, and a notification is posted. All of it shares one 400 ms transition.
- **Edge-triggered alerting.** Fence notifications fire on state *transitions* — a rising edge into "outside", a falling edge back to "inside" — rather than on every packet, so the tray stays quiet while the situation is unchanged.
- **Two independent geofence verdicts.** The server sends `isInside` with each report, and the app recomputes the distance itself with a local Haversine evaluation. A disagreement surfaces immediately instead of silently.
- **Disciplined connection handling.** One controlled sync request per connect (5 s debounce), a 3 s reconnect backoff, a 30 s protocol keep-alive, a 90 s silence watchtower, and a background data-transfer task that keeps the link alive when the app leaves the foreground.
- **Hybrid rendering where it pays off.** Native ArkTS for the shell and interaction, AMap JS 2.0 inside WebView for cartography, with a bidirectional bridge in both directions — including a local avatar served to the page through an intercepted synthetic URL.
- **A design system with rules, not taste.** One hue in three lightness levels, warning red reserved for a single physiological event, no dividers anywhere, hierarchy carried by shadow and radius alone.
- **Offline-first pickers.** The city selector ships a bundled province and city table with 367 adcode entries, so setting a location never waits on the network.

---

## What is in this repository

| Included | Provided by the wider system |
|---|---|
| The complete HarmonyOS/ArkTS application (`entry/` module) | Device firmware on the Hi3863 |
| A hand-written MQTT 3.1.1 codec over `@ohos.net.socket` | `Omega`, the Python uplink service (~600 lines) |
| 21 routable pages and 20+ custom ArkTS components | `Alpha`, the Python configuration-downlink service (~180 lines) |
| WebView hybrid assets: map, fence editor, track playback, AI chat | The PHP REST layer (15 interfaces) |
| The design system, animations, and notification logic | The MySQL schema `petmonitor` (15 tables) |
| Local persistence, session handling, and the device-binding UI | The MQTT broker and its topic topology |

The app is the last link of that chain: it consumes **one MQTT topic** for real-time state and a **set of HTTP endpoints** for anything historical or transactional. Both are supplied at configuration time — see [Configuration](#configuration).

---

## System context

*Lingdong Sensing* spans the whole distance from sensor to screen. Knowing the rest of the chain is what makes the client's design choices legible.

| Component | Technology | Responsibility |
|---|---|---|
| Wearable | Hi3863 RISC-V IoT SoC, GNSS, six-axis IMU, NTC, ambient sensor, 4G Cat.1 | Sampling, on-device motion pre-computation, three-level power management, MQTT reporting |
| Message broker | Mosquitto, ports 1883 (telemetry) and 1884 (smart home) | Carries every real-time message; the two ports keep automation traffic out of the telemetry path |
| `Omega` | Python | Parses each report, classifies motion, estimates steps, evaluates the geofence and the automation engine, aggregates hourly and daily health data, pushes full state to the app |
| `Alpha` | Python | Keeps device configuration in sync: a 3-second database poll guarded by an in-memory shadow cache |
| Interface layer | PHP-FPM, 15 endpoint files | Authentication, device binding, configuration, health and track queries, smart home and automation, social feed; uniform `{ code, msg, data }` responses |
| Storage | MySQL, 15 tables in three layers | Real-time state, aggregated history, business management |
| Client | **This repository** — HarmonyOS, ArkTS | Presentation, interaction, local persistence, alerting, and the real-time link |

Why the client matters architecturally: it is the only component that must remain responsive to a 3-second telemetry cadence *and* render a month of history, a social feed, and an automation console in the same process, on a battery. That dual pressure is the origin of most decisions documented below.

---

## Feature tour

### Home — a scene, not a dashboard

The first screen is a full-screen weather-driven environment rather than a grid of numbers.

- **Weather background.** The app requests the current city's live conditions and writes the description into global state. A background component watches that field and switches between three renderings: bright indoor light on a clear day, a lower-temperature cumulus sky when overcast, and on rain the same dark sky with a looping raindrop animation layered over it. The video plays muted, without controls, in fill mode, and never intercepts touches. Every change cross-fades over three seconds — the old scene drops its opacity and the new one takes over with no visible cut.
- **Pixel cat.** An animated cat drawn in pixel-art frames walks, rests, and reacts — see [Temperature as behaviour](#sensor-semantics) for what drives it.
- **Frosted glass panel.** A translucent clock-and-battery strip with live fence status, driven by a global one-second clock that runs independently of the page lifecycle.
- **Floating cards.** A pet-status card (temperature, motion state, steps, active and rest minutes) and a weather card (city, temperature, humidity, refreshed every 30 minutes).

### Details — the control centre

A gradient status card carries device connectivity, battery with a translucent ring progress bar, and a normal/abnormal pet verdict. Beneath it sit the smart-home entry, a body-temperature card that mirrors the temperature card's layout for visual symmetry, and the four service entries: **pet map, history track, geofence, health**. Each entry checks whether a device is bound before navigating and offers to bind one if not.

### Map and track replay

The live map shows the pet marker alongside the owner's own position as a blue dot with an avatar. The history page replays recorded movement: the app fetches the track points, draws them as a polyline, and animates a marker along the recorded path in chronological order.

### Geofence

Pick a centre by tapping the map, then set a radius on a slider from 20 to 1500 metres in 20-metre steps. The fence is persisted locally, re-evaluated on every position update with a Haversine computation, and pushed to the device over MQTT so the hardware enforces the same boundary. The editor and a read-only display mode share the same map surface.

### Health centre

Three levels of resolution, from the current instant to a month of history.

- **Now** — body temperature, humidity, today's steps, active duration, rest duration, jump count, and battery, with the pet's status derived from the readings.
- **Thirty days** — a daily summary list with a health score, fever-warning count, trend warnings, and risk predictions; two consecutive days below 70% of the 30-day mean steps raise an activity-drop label, three consecutive days of rising temperature raise a risk prediction, and two or more cumulative fever hours in a day count as a sustained fever. Selecting any label opens the day it refers to.
- **A single day** — 24 hourly buckets for temperature, step distribution, and active ratio, drawn on a custom canvas chart with peak markers and a tooltip on touch, plus an AI-written narrative of the day's behaviour.

Every card uses a two-tier layout: the on-board sensor reading in large coloured type, and the outdoor reference reading from the weather service in dim grey beneath it. Seeing both side by side lets an owner tell whether a reading was pulled up by the environment or is independently abnormal.

### AI assistant

A chat surface that knows the device. Every telemetry update is pushed into the chat page, so answers are grounded in the animal's current temperature, steps, active duration, and fence status rather than in generic advice. It can also act: asking it to find the pet publishes a locate command to the device. The conversation is streamed from an OpenAI-compatible endpoint, so the interface stays responsive while text arrives.

### Pet Circle

An owner community feed: publish up to nine images with text, browse other owners' posts, like, comment, and delete your own. Posts are login-gated and pull-to-refresh; images are encoded client-side and uploaded with the post.

### Smart home and automation

A device grid of lights, fans, and air conditioners, each rendered as a card with an icon, name, and a physical-style toggle. Toggling is optimistic — the UI switches immediately and rolls back if the server rejects the change — while a silent three-second poll merges server state without disturbing an in-flight interaction. Above that sits the rule builder: choose a trigger sensor (body temperature, ambient temperature, or humidity), a comparison operator, a threshold value, a target device, and the state to set. Rules are stored server-side, evaluated on every incoming report, and de-duplicated so a device already in the target state is never commanded twice.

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
│  fever and fence alerts · user / fence / city persistence    │
├──────────────────────────────────────────────────────────────┤
│  Hybrid layer — WebView · AMap JS · chat page · JS bridge    │
└──────────────────────────────────────────────────────────────┘
```

Each layer is independently testable in principle: the transport layer knows nothing about components, the state layer knows nothing about the network, and components only ever read and write keys.

### Application lifecycle

`EntryAbility` sets up the process in four steps:

1. **`onCreate`** — instantiates the global data manager, requests notification permission, and sets the colour mode so the app renders the same way under either system theme.
2. **`onWindowStageCreate`** — loads `SplashPage`, which plays a short full-screen video over a poster frame and replaces itself with `pages/Index` on finish (or on error, so a missing decoder never traps the user on a black screen). The window is then switched to full-screen layout with an explicit background colour.
3. **`onBackground`** — starts a continuous **data transfer** background task tied to the ability through a `wantAgent`, so the MQTT link keeps receiving while the app is not in front.
4. **`onForeground`** — stops that task, returning the process to normal scheduling.

### Navigation model

Navigation uses `@ohos.router` (`pushUrl`, `push`, `replaceUrl`, `back`, `getParams`). `SplashPage` replaces itself with `pages/Index`, which is a five-tab shell built on `Tabs` with `barPosition: BarPosition.End` and preloading for the two heaviest tabs:

| # | Tab | Content |
|---|---|---|
| 0 | 主页 / Home | `WeatherBackground` + `PixelCat` + `InfoFloatingPanel` + `PetFloatCard` + `WeatherFloatCard` |
| 1 | 详情 / Details | gradient status card, `SmartHomeEntryCard`, `HealthCardComponent`, service centre |
| 2 | *(no label)* | `PetAiChat` — discoverable by icon alone, deliberately the lowest visual weight |
| 3 | 宠圈 / Pet Circle | `MomentsTab` |
| 4 | 我的 / Profile | avatar card, settings list, session controls |

The tab bar is a small piece of choreography: the active icon scales to 1.1× under a friction curve while a soft green capsule fades in behind it, so selection reads as a physical settle rather than a colour swap.

21 routes are registered in `entry/src/main/resources/base/profile/main_pages.json`:

| Area | Routes |
|---|---|
| Shell | `SplashPage`, `Index`, `LoginPage`, `ForgetPassword` |
| Tracking | `MapPage`, `TrackPage`, `Fence` |
| Health | `HealthPage`, `HealthHistoryPage`, `HealthDetailPage` |
| Devices | `DeviceManagerPage`, `SettingsPage`, `SettingsPage2`, `CitySettingsPage` |
| Assistant & social | `PetAiChat` (embedded), `MomentsPublish` |
| Smart home | `SmartHomePage`, `AutomationPage` |
| Account & info | `UserPage`, `UserAgreement`, `AboutPage`, `HelpPage` |

### Global state

There is no `PersistentStorage`, no `LocalStorage`, and no observer-object graph. Global state is **`AppStorage` alone**, with `@StorageLink` for two-way and `@StorageProp` for one-way binding. Every default is created once in `GlobalContext.ets` (`initDefaultData`), which means no component can ever read `undefined` and no page needs defensive null handling for a value that has not arrived yet.

| Key | Type | Written by | Read by |
|---|---|---|---|
| `ntcTemp` | number | `GlobalContext` (MQTT) | `Index`, `HealthPage`, `pixelcat`, `PetFloatCard`, `InfoFloatingPanel`, `HealthCardComponent`, `PetAiChat` |
| `envTemp` | number | `GlobalContext` (MQTT) | display surfaces |
| `humidity` | number | `GlobalContext` | `Index`, `HealthPage`, `InfoFloatingPanel`, `PetAiChat` |
| `stepCount`, `jumpCount`, `moveDuration`, `restDuration` | number | `GlobalContext` | `Index`, `HealthPage`, `PetFloatCard`, `PetAiChat` |
| `motionStatus` | 1 / 2 / 3 | `GlobalContext` | `HealthPage`, `PetFloatCard`, `PetAiChat` |
| `battery` | number | `GlobalContext`, `Index`, `DeviceManagerPage` | `Index`, `InfoFloatingPanel`, `HealthPage`, `PetAiChat` |
| `petPos` | `[lng, lat]`, WGS-84 | `GlobalContext` | `MapPage`, `TrackPage`, `Fence` |
| `fenceCenter`, `fenceRadius` | `[lng, lat]`, number | `GlobalContext`, `Fence` | `Fence`, `PetAiChat` |
| `isInsideFence` | boolean | `GlobalContext`, `Fence` | `Index`, `Fence`, `InfoFloatingPanel` |
| `lastSyncTime` | number | `GlobalContext` | `Index` — `@Watch` drives the online indicator and the 90 s watchtower |
| `currentDeviceId` | string | `Index`, `DeviceManagerPage` | `Index`, `TrackPage`, `DeviceManagerPage`, `PetAiChat` |
| `userName`, `userBio`, `userIcon` | string | `Index`, `UserPage` | `Index`, `UserPage`, `SmartHomePage` |
| `currentWeather`, `currentTemp`, `currentHumidity`, `currentCity` | various | `WeatherFloatCard`, `HealthPage` | `WeatherBackground` (`@Watch` → rain mode), `HealthPage` |
| `globalTimeStr` | string | one-second clock in `GlobalContext` | the frosted clock panel |
| `UnkillableTime` | string | module-level interval in `InfoFloatingPanel` | the same panel |

Reading a key is a one-line binding, including when the local name differs from the key:

```ts
@StorageLink('ntcTemp') temp: number = 38.0;              // body temperature
@StorageLink('stepCount') stepCount: number = 0;
@StorageLink('lastSyncTime') @Watch('onDataOrHeartbeatReceived') lastSyncTime: number = 0;
```

Durable values live in `@ohos.data.preferences` instead, in three stores: `user_store` (token, name, bio, active device, deleted devices), `fence_store` (radius, centre), and `MyPetSettings` (weather city code and name, managed by `ConfigManager`). `emitter.emit({ eventId: 1 })` bridges the two layers: changing the city republishes the event and the weather card immediately re-fetches.

### The reactive data path

A single report travels this route, and every step is deliberate:

1. The firmware reports; the broker forwards; `Omega` validates, persists, and republishes the full device state on `testtopic/1`.
2. `tcp.on('message')` receives the raw buffer and decodes it to a UTF-8 string with `TextDecoder`.
3. The JSON object is bounded by the first `{` and the last `}`, which skips the protocol header bytes without a length parse.
4. `processRawData()` performs an identity check: a packet whose `deviceId` differs from the active device is discarded, so a multi-device account never shows another animal's temperature.
5. Each present field is written with `AppStorage.setOrCreate(...)`.
6. Side effects run: the fever check for the contact sensor and the fence-transition check.
7. `lastSyncTime` is bumped, which flips the online indicator to "synced" and resets the 90-second watchtower.
8. Every bound component re-renders — the cat, the two floating cards, the status card, the health page, and the AI assistant's context.

```ts
private processRawData(raw: PetJsonPayload): void {
  let currentId = AppStorage.get<string>('currentDeviceId');
  if (raw.deviceId && currentId && raw.deviceId !== currentId) return;

  if (raw.battery !== undefined) AppStorage.setOrCreate('battery', Number(raw.battery));
  if (raw.ntcTemp !== undefined) {
    AppStorage.setOrCreate('ntcTemp', Number(raw.ntcTemp));
    NotificationUtils.checkTemperature(Number(raw.ntcTemp));
  }
  if (raw.temp !== undefined) AppStorage.setOrCreate('envTemp', Number(raw.temp));
  // … remaining fields follow the same pattern
}
```

### Native MQTT 3.1.1 client

`entry/src/main/ets/pages/utils/GlobalContext.ets` exports a singleton `globalManager` that implements the protocol on top of `socket.constructTCPSocketInstance()`:

| Packet | Fixed header | Notes |
|---|---|---|
| CONNECT | `0x10` | Protocol name `MQTT`, level `0x04` (3.1.1), flags `0x02` (Clean Session), keep-alive `0x00 0x3C`, client ID `MK_<0–999>` |
| SUBSCRIBE | `0x82` | Topic `testtopic/1`, QoS 0, packet identifier `0x00 0x01` |
| PUBLISH | `0x30` | QoS 0; remaining length produced by `encodeRemainingLength()` using MQTT's variable-length algorithm |
| PINGREQ | `0xC0 0x00` | Sent every 30 s by `setInterval` while connected |

The CONNECT packet is assembled as an array of bytes — protocol name, level, flags, keep-alive, then a two-byte length prefix and the client ID as UTF-8:

```ts
const mqtt3Connect = new Uint8Array([
  0x10, remainLen,
  0x00, 0x04,
  0x4D, 0x51, 0x54, 0x54,   // "MQTT"
  0x04,                     // protocol level 4 (3.1.1)
  0x02,                     // connect flags: clean session
  0x00, 0x3C,               // keep alive
  (idLen >> 8) & 0xFF, idLen & 0xFF,
  ...Array.from(idEncoder)
]);
```

Outbound commands use the same encoder with an arbitrary topic and payload, which keeps every publish on one code path:

```ts
public publish(topic: string, message: string): void {
  // …encode topic and body, then:
  const mqttPublish = new Uint8Array([
    0x30, ...remainingEncoded,
    (topicLen >> 8) & 0xFF, topicLen & 0xFF, ...Array.from(topicEncoder),
    ...Array.from(msgEncoder)
  ]);
  this.tcp.send({ data: mqttPublish.buffer }, (err) => { /* … */ });
}
```

### Outbound commands

| Purpose | Topic | Payload |
|---|---|---|
| Full state pull | `app/sync/request` | `{"action":"get_latest","device_id":"…"}` — issued once per connect, protected by a 5 s debounce |
| Locate the pet | `app/command` | `{"cmd":"locate"}` — triggered from the assistant |
| Update the fence | `app/fence/update` | `{"device_id":…,"fence_lng":…,"fence_lat":…,"fence_radius":…}` |
| Force a manual sync | `app/sync/request` | reachable from the service centre's force-sync entry |

### WebView hybrid layer

Three map surfaces and the chat interface are HTML assets under `entry/src/main/resources/rawfile/`, bridged to ArkTS in both directions:

| Asset | Purpose | Bridge |
|---|---|---|
| `map.html` | live pet and owner position | `javaScriptProxy` plus `onInterceptRequest`, which serves the local avatar to the page over a synthetic `https://localresource/...` URL |
| `fence_map.html` | fence centre picker and radius display | map tap → ArkTS (`onMapClick`) |
| `track_map.html` | history polyline and animated playback | ArkTS → JS (`drawAdvancedTrack`, `startPlayback`) |
| `chat.html` | AI assistant | `JSBridge` exposes `getPetData`, `requestLatestData`, `sendCommand`, `requestFenceStatus`; each telemetry tick is pushed into the page with `runJavaScript` |

Keeping the map in a WebView buys the mature JS SDK's rendering and gesture handling; keeping the shell native buys the declarative state binding the rest of the app depends on. The bridge is what makes the split invisible.

### Notifications

`NotificationUtils.ts` publishes through `notificationManager` with a `wantAgent` that returns the user to the app:

| ID | Meaning | Trigger discipline |
|---|---|---|
| 1001 | Body temperature ≥ 39.1 °C | at most once per 30 s |
| 1002 | Left the geofence | at most once per 30 s, on the transition out |
| 1003 | Returned inside the geofence | on the transition back in |
| 2002 | Emergency fallback | when the primary posting path fails |

Alerts are edge-triggered rather than level-triggered, which is why a pet sitting outside the fence produces one notification rather than one every three seconds.

### Reliability and resilience

- **Reconnect state machine.** Two booleans (`isConnecting`, `isConnected`) prevent concurrent connection attempts and duplicate initialisation; a 3000 ms timer retries after a drop. A force flag tears down event listeners, timers, and the socket before rebuilding, which is what the user-triggered force-sync uses.
- **One sync per connect.** `lastSyncTimestamp` plus a 5 s window means exactly one full-state pull is issued per connection, however many events fire during startup.
- **Silence watchtower.** `Index` watches `lastSyncTime`; 90 seconds without any packet marks the link as timed out in the UI and triggers an automatic reconnect.
- **Background continuity.** A continuous data-transfer task keeps the socket alive while the app is backgrounded, and is stopped the moment the app returns to the foreground.
- **Session teardown.** Logging out clears local credentials, disconnects the real-time link, resets UI state to guest mode, and returns to the login page — the multi-device login path stays open.
- **Idempotent rendering.** Because components bind to keys rather than holding copies, a reconnect that replays state causes no visual glitch.

---

## Device payload contract

The app expects one flat JSON object per MQTT message on `testtopic/1`. All fields are optional; only the ones present are applied.

```ts
interface PetJsonPayload {
  deviceId?: string;       // identity check against the active device
  battery?: number;        // %
  temp?: number;           // ambient temperature
  ntcTemp?: number;        // contact body temperature — the alarm source
  humidity?: number;       // %
  stepCount?: number;
  petPos?: number[];       // [lng, lat] in WGS-84
  isInside?: boolean;      // server-side geofence verdict
  motionStatus?: number;   // 1 walking · 2 stationary/sleeping · 3 jumping/vigorous
  jumpCount?: number;
  moveDuration?: number;   // minutes
  restDuration?: number;   // minutes
  fenceCenter?: number[];  // [lng, lat]
  fenceRadius?: number;    // metres
}
```

A representative report looks like this:

```json
{
  "deviceId": "LD-2F41A9",
  "battery": 78,
  "temp": 26.4,
  "ntcTemp": 38.6,
  "humidity": 61,
  "stepCount": 4210,
  "petPos": [113.591664, 24.814131],
  "isInside": true,
  "motionStatus": 1,
  "jumpCount": 12,
  "moveDuration": 96.5,
  "restDuration": 143.2,
  "fenceCenter": [113.591664, 24.814131],
  "fenceRadius": 200
}
```

Keeping the payload flat is a deliberate upstream decision with a client-side benefit: the app's dispatch is a straight-line sequence of presence checks rather than a recursive walk, so unmarshalling cost is constant and predictable — which matters when a packet may arrive every three seconds on a battery.

---

## Sensor semantics

**Temperature has two channels, and only one of them alarms.** `ntcTemp` is the contact sensor mounted against the animal; `temp` is the ambient reference. The dispatch code enforces the distinction, so a hot afternoon raises no fever alert, while the health centre can still show both side by side.

**`motionStatus` is a three-value classification** produced upstream from the IMU's deviation from gravitational acceleration and accumulated gyroscopic energy:

| Value | Meaning | Typical signature |
|---|---|---|
| 1 | Walking / light motion | moderate acceleration deviation, moderate rotational energy |
| 2 | Stationary / sleeping | near-zero deviation and rotation |
| 3 | Jumping / vigorous motion | high acceleration spike, or high accumulated rotation |

**Active ratio** is derived on the client from the two duration fields: `moveDuration / (moveDuration + restDuration)`, rendered as a ring so activity reads as a proportion rather than two numbers.

**Fever threshold** is 39.1 °C across the app — the status card, the floating card, the cat's behaviour, the notification layer, and the health scoring all draw the same line between normal and abnormal.

**Fence verdicts** arrive in two independent forms (`isInside` from the server, and a local Haversine recomputation), and their agreement is what the UI reports.

---

## MQTT topics

| Direction | Topic | Payload |
|---|---|---|
| App subscribes | `testtopic/1` | full device state pushed by `Omega` |
| App publishes | `app/sync/request` | `{"action":"get_latest","device_id":"…"}` |
| App publishes | `app/command` | `{"cmd":"locate"}` |
| App publishes | `app/fence/update` | `{"device_id":…,"fence_lng":…,"fence_lat":…,"fence_radius":…}` |

The ecosystem-wide channel map also includes `omega/1` (device uplink), `backend/+/config_update` (interface layer → `Alpha`), `alpha/1/cmd` (configuration push to the device), and a separate **port 1884** for smart-home commands. The port split is what keeps an automation burst from delaying a telemetry packet.

---

## Coordinates and geofencing

GNSS hardware reports raw **WGS-84**, and the cloud stores those raw values so the map vendor can be changed later without touching the data chain. The app converts to **GCJ-02** for the map SDK, using a non-linear deflection algorithm:

1. **Guard.** Coordinates outside mainland China (longitude 73.66–135.05, latitude 3.86–53.55) are returned unchanged.
2. **Offset basis.** Latitude and longitude are expressed relative to the 105°E / 35°N reference point.
3. **Sine-series expansion.** `transformLat` and `transformLng` superimpose periodic terms with short and long periods, which model the local deflection ripples and the broader geoid deviation respectively.
4. **Scale and apply.** The offsets are multiplied by a latitude-dependent factor and added back to the original coordinates.

Geofencing then works on the converted position, and the local evaluation is a compact, well-understood computation:

```ts
getDistance(pos1: number[], pos2: number[]): number {
  const R = 6378137;
  const dLat = (pos2[1] - pos1[1]) * Math.PI / 180;
  const dLng = (pos2[0] - pos1[0]) * Math.PI / 180;
  const a = Math.sin(dLat / 2) ** 2 +
    Math.cos(pos1[1] * Math.PI / 180) * Math.cos(pos2[1] * Math.PI / 180) *
    Math.sin(dLng / 2) ** 2;
  return R * 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
}
```

Distance is compared against the stored radius; a change in the inside/outside verdict updates the shared state and, through the notification layer, produces the transition alert.

---

## HTTP backend surface

All requests are `POST` with `Content-Type: application/json` and `expectDataType: OBJECT`, and all responses share the `{ code, msg, data }` envelope, so error handling is uniform across every page.

| Area | Endpoints | Consumers |
|---|---|---|
| Authentication | `send_code.php`, `register.php`, `login.php`, `reset_password.php` | `LoginPage`, `ForgetPassword` |
| Device binding | `get_devices.php`, `bind_device.php`, `unbind_device.php`, `set_active_device.php` | `DeviceManagerPage` |
| Profile | `update_profile.php`, `get_profile.php` | `UserPage`, `Index` |
| Device configuration | configuration read/write | `SettingsPage2` — sampling mode and upload interval (3 s … 5 min) |
| Smart home | action-dispatched `list` / `add` / `delete` / `set` | `SmartHomePage` |
| Automation | action-dispatched `list` / `add` / `toggle` / `delete` / `get_devices` | `AutomationPage` |
| Social | action-dispatched `list` / `like` / `comment` / `delete` / `publish` | `MomentsTab`, `MomentsPublish` |
| Health | 30-day summary and daily list; 24-hour breakdown | `HealthHistoryPage`, `HealthDetailPage` |
| Tracking | position history | `TrackPage` |

External services consumed directly by the client:

- **AMap weather** for the current city, feeding the dynamic background and the outdoor reference row in the health cards.
- **AMap JS SDK 2.0** inside the WebView for all cartography.
- **An OpenAI-compatible chat completions endpoint**, streamed, for the health narratives and the assistant.

### Account and binding flow

Registration collects a username, an email, and a six-digit verification code, then issues a session token immediately so a new user lands logged in. Login verifies code and password together — two factors, both required — before writing a fresh 16-byte random token. No server session is kept: every sensitive call validates the token against the user record, which is what allows the same account to be used from several devices without coordination.

Device binding requires the hardware ID **and** the factory PIN burned into the module, so possession of the serial number alone is not enough. Binding is exclusive: if the device already belongs to another account, the response carries that owner's masked username so the user knows who to contact. Switching the active device updates the server, the local preference store, and shared state, then immediately pulls that device's current state.

---

## Design system

The interface is a monitoring surface someone looks at for long stretches, which sets the tone: quiet by default, loud only when it matters.

| Role | Value |
|---|---|
| Base background | `#F7F9F8` — cool-tinted gray-green; keeps perceived brightness while cutting roughly 15% of the luminance stimulus versus pure white |
| Primary accent | `#2E5C31` — titles and the highest emphasis tier |
| Secondary accent | `#439B47` — buttons, selected states, the tab indicator |
| Gradient light green | `#60B664` — large gradients and background glow |
| Card face | `#FFFFFF` — the only card colour |
| Fever warning | `#FF4D4F` — reserved for abnormal body temperature alone |

Three principles run through every screen:

- **One hue, three lightness levels.** Users rank information importance without a shift in colour perception, which is why dark, mid, and light green can carry three distinct weights on their own.
- **Colour scarcity.** Red appears only when temperature crosses the fever line. Because it is almost never seen, its arrival is maximally salient — the palette itself becomes an alert channel.
- **Zero hard boundaries.** No dividers separate cards. Hierarchy comes from shadows, corner radii (12 px on small cards, 24 px on top-level cards), and background contrast.

Motion is choreographed, not decorative. The four fever reactions — status card gradient, shadow glow, floating card background, and status text — share one 400 ms duration and one easing curve, so they read as a single event. Weather backgrounds cross-fade over three seconds instead of cutting. The tab indicator settles under a friction curve. Nothing in the app animates without a reason tied to state.

### Component inventory

| Component | Role |
|---|---|
| `Index` | five-tab shell; also hosts `SmartHomeEntryCard`, `HealthCardComponent`, and `SettingItemComponent` |
| `pixelcat` | temperature-driven frame-animation state machine with colour-matrix response |
| `WeatherBackground` | three weather renderings with a three-second cross-fade |
| `WeatherFloatCard` | city, temperature, and humidity, refreshed on a 30-minute cadence |
| `PetFloatCard` | motion-state text, temperature-linked styling, steps, and durations |
| `InfoFloatingPanel` | frosted clock, battery, and fence status over a global clock |
| `PetAiChat` | telemetry-aware chat, bridged to the WebView |
| `HealthCardComponent` | reusable metric card with unit, icon, and threshold colouring |
| `SmartHomeEntryCard` | fixed-height entry mirrored against the temperature card |
| `SettingItemComponent` | generic settings row with divider control, destructive styling, and callback injection |
| `QuickButton` | service entry with icon, colour coding, and arrow affordance |
| `MultiLineChart` | canvas chart for the 24-hour view, with peak markers and a touch tooltip |
| `TabBuilder` | tab bar item with capsule indicator and friction-curve scale |
| `NotificationUtils` | alert publishing, permission requests, and rate limiting |

---

## Project structure

```
Lingdong-Sensing/
├── AppScope/
│   ├── app.json5                      # bundle cnm.example.petwearablenb, v1.2.8
│   └── resources/base/element/        # app name and layered launcher icon
├── entry/
│   ├── build-profile.json5            # stage model, default target
│   ├── obfuscation-rules.txt
│   └── src/
│       ├── main/
│       │   ├── module.json5           # abilities, permissions, background mode
│       │   ├── ets/
│       │   │   ├── entryability/      # EntryAbility — splash, lifecycle, background task
│       │   │   ├── entrybackupability/
│       │   │   └── pages/
│       │   │       ├── Index.ets      # 5-tab shell plus shared cards
│       │   │       ├── SplashPage.ets
│       │   │       ├── MapPage.ets · TrackPage.ets · Fence.ets
│       │   │       ├── HealthPage.ets · HealthHistoryPage.ets · HealthDetailPage.ets
│       │   │       ├── PetAiChat.ets · MomentsTab.ets · MomentsPublish.ets
│       │   │       ├── SmartHomePage.ets · AutomationPage.ets
│       │   │       ├── DeviceManagerPage.ets · UserPage.ets
│       │   │       ├── LoginPage.ets · ForgetPassword.ets
│       │   │       ├── SettingsPage.ets · SettingsPage2.ets · CitySettingsPage.ets
│       │   │       ├── pixelcat.ets · PetFloatCard.ets · WeatherFloatCard.ets
│       │   │       ├── WeatherBackground.ets · InfoFloatingPanel.ets
│       │   │       └── utils/
│       │   │           ├── GlobalContext.ets     # MQTT client + AppStorage defaults
│       │   │           ├── NotificationUtils.ts  # fever and fence alerts
│       │   │           ├── ConfigManager.ts      # city and weather preferences
│       │   │           └── CoordTransform.ts     # WGS-84 → GCJ-02 conversion
│       │   └── resources/
│       │       ├── base/{element,media,profile}  # 44 media assets, 21 routes
│       │       ├── dark/element/
│       │       └── rawfile/                      # map, fence, track and chat HTML; videos
│       ├── ohosTest/ · test/ · mock/
├── hvigor/hvigor-config.json5
├── code-linter.json5
└── oh-package.json5
```

---

## Tech stack

| Layer | Choice |
|---|---|
| Platform | HarmonyOS, stage model, API 22 target / API 12 minimum, phone · tablet · 2in1 |
| Language and UI | ArkTS declarative UI — `@Entry`, `@Component`, `@Builder`, `@Watch` |
| State | `AppStorage` with `@StorageLink` / `@StorageProp`; `@ohos.data.preferences` for durability; `emitter` for cross-layer events |
| Transport | `@ohos.net.socket` TCPSocket with a hand-written MQTT 3.1.1 codec |
| Maps and location | AMap JS SDK 2.0 in WebView; `@kit.LocationKit` for the owner's own position |
| Charts | custom canvas components with touch tooltips |
| Navigation | `@ohos.router` |
| Notifications | `@ohos.notificationManager` with `wantAgent` |
| Background work | `@ohos.resourceschedule.backgroundTaskManager` in data-transfer mode |
| Runtime dependencies | none — the lockfile contains only the hypium and hamock test harnesses |

The absence of dependencies is an outcome, not a shortcut: the protocol layer had to be hand-written for symmetry with the memory-constrained firmware, and every remaining capability — coordinate conversion, charts, alerting — proved small enough to implement directly and keep fully understood.

---

## Getting started

### Prerequisites

- **DevEco Studio** with the HarmonyOS SDK (model version 6.0.2; API 22 target, API 12 minimum compatible level).
- A signing configuration: the root `build-profile.json5` references `signingConfig: "default"`, which DevEco Studio provisions under *File → Project Structure → Signing Configs*.
- A HarmonyOS device or emulator. `module.json5` declares `phone`, `tablet`, and `2in1`.

### Build and run

1. Open the project root in DevEco Studio; it generates the hvigor wrapper on first open.
2. Let `ohpm` finish syncing — `oh-package-lock.json5` pins `@ohos/hypium` 1.0.25 and `@ohos/hamock` 1.0.0.
3. Select the `entry` module and the `default` product, then **Run**.
4. For command-line builds, the generated wrapper exposes the usual hvigor tasks (`hvigorw assembleHap`); `hvigorw --help` lists the flags for your plugin version.

### Quality tooling

`code-linter.json5` applies `plugin:@performance/recommended`, `plugin:@typescript-eslint/recommended`, and twelve `@security/no-unsafe-*` cryptography rules, with the AES, hash, DH, DSA, ECDSA, RSA, and 3DES variants at error level. The test tree follows the standard hypium layout — `entry/src/test` for local unit tests and `entry/src/ohosTest` for on-device instrumented tests:

```
entry/src/test/LocalUnit.test.ets        # entry point, run via testsuite()
entry/src/ohosTest/ets/test/             # instrumented suites
```

### Permissions requested

| Permission | Why |
|---|---|
| `ohos.permission.INTERNET` | MQTT over TCP and every HTTP call |
| `ohos.permission.LOCATION` | showing the owner's own position relative to the pet |
| `ohos.permission.APPROXIMATELY_LOCATION` | the same, on devices where precise location is unavailable or declined |
| Notification access | fever and fence alerts; requested at startup |

---

## Configuration

The app reads its endpoints and third-party keys from the locations below, so a deployment can be pointed at your own infrastructure without touching application logic.

| What | Where |
|---|---|
| MQTT broker address | `GlobalContext.ets` — the `address` field of the `NetAddress` literal (port 1883, `family: 1`) |
| HTTP API base URL | `serverUrl` in `LoginPage`, `ForgetPassword`, `UserPage`, `DeviceManagerPage`, `SmartHomePage`, `AutomationPage`, `MomentsTab`, and `MomentsPublish`; the URL literals in `Index`, `HealthHistoryPage`, `HealthDetailPage`, and `TrackPage`; `serverSetUrl` and `serverGetUrl` in `SettingsPage2` |
| Map key | `AMAP_KEY` in `WeatherFloatCard.ets` and `HealthPage.ets`, plus the loader key and security code in `map.html`, `fence_map.html`, and `track_map.html` |
| Assistant endpoint | `API_CONFIG` in `rawfile/chat.html` — `url`, `apiKey`, and `model` |

Following the platform's own guidance, keys that ship inside a distributed package are best treated as public: restrict them server-side by bundle name or referrer, and keep any secret that must stay secret on the server.

---

## Extending the app

The three recipes below cover almost every change to this codebase.

**Add a new sensor field.** Extend `PetJsonPayload` in `GlobalContext.ets`, map it inside `processRawData`, give it a default in `initDefaultData`, then bind it wherever it is displayed:

```ts
// 1. contract
export interface PetJsonPayload { /* … */ activityScore?: number; }

// 2. dispatch
if (raw.activityScore !== undefined) AppStorage.setOrCreate('activityScore', Number(raw.activityScore));

// 3. default
AppStorage.setOrCreate('activityScore', 0);

// 4. binding, in any component
@StorageLink('activityScore') activityScore: number = 0;
```

Because step 3 guarantees the key exists, no component needs a null check.

**Add a page.** Create the `.ets` file with an `@Entry` decorator, register its path in `entry/src/main/resources/base/profile/main_pages.json`, and navigate to it with `router.pushUrl({ url: 'pages/YourPage', params: { … } })`. Read the parameters in the target with `router.getParams()`.

**Add an alert.** Add a static method to `NotificationUtils` following the existing pattern: build the notification request, attach the `wantAgent`, and gate the call behind its own timestamp field so the alert cannot fire more often than intended.

---

## Roadmap

Directions the architecture is already shaped to accept:

- **Vendor-neutral maps.** Positions are stored and transmitted in WGS-84 and converted at the presentation layer, so supporting an additional map provider is additive.
- **More sensors.** New fields enter through one interface and one dispatch function before reaching any component.
- **Localisation packages.** User-facing strings are ready to move into qualifier resource directories when a second language ships.
- **Larger screens.** The 2in1 and tablet device types are already declared; multi-column layouts can build on the same cards.
- **Deeper offline capability.** The city table already ships in the binary, and the same approach extends to other lookup data.
- **Wider automated coverage.** The hypium harnesses are wired and ready for suites covering the protocol encoder, the coordinate conversion, and the health scoring rules.

---

## Glossary

| Term | Meaning |
|---|---|
| **ArkTS** | The TypeScript-based language and declarative UI framework used for HarmonyOS applications |
| **HAP** | Harmony Ability Package — the installable artifact produced by a build |
| **`AppStorage`** | Process-wide key-value store; components bind to it declaratively for live updates |
| **`@StorageLink` / `@StorageProp`** | Two-way and one-way binding decorators connecting a component field to an `AppStorage` key |
| **MQTT** | The lightweight publish/subscribe protocol used for all real-time messaging |
| **QoS** | Quality of service in MQTT; this client operates at QoS 0 for telemetry |
| **PINGREQ** | The two-byte MQTT keep-alive packet (`0xC0 0x00`) |
| **NTC** | Negative temperature coefficient thermistor — the contact body-temperature sensor |
| **IMU** | Inertial measurement unit; here a six-axis accelerometer and gyroscope |
| **GNSS** | Global navigation satellite system; the positioning source |
| **Cat.1** | A 4G LTE category aimed at IoT devices, chosen for low-latency bidirectional traffic |
| **WGS-84** | The international coordinate system produced by the GNSS module |
| **GCJ-02** | The coordinate system required by Chinese map providers; the app converts between the two |
| **Geofence** | A virtual boundary around a point; entries and exits are alerted on transition |
| **Haversine** | The great-circle distance formula used for fence and step-length computations |
| **`Omega` / `Alpha`** | The uplink and configuration-downlink services in the wider system |
| **Shadow cache** | `Alpha`'s in-memory copy of device configuration, used to detect real database changes |
| **hypium** | The HarmonyOS unit-test framework used by the test tree |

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
