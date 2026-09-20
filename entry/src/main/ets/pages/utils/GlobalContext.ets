import socket from '@ohos.net.socket';
import util from '@ohos.util';
import { NotificationUtils } from './NotificationUtils';
import preferences from '@ohos.data.preferences';
import common from '@ohos.app.ability.common';//

export interface PetJsonPayload {
  deviceId?: string; // <--- 新增：用于接收服务器下发时的设备身份校验
  battery?: number;
  temp?: number;
  ntcTemp?: number;
  humidity?: number;
  stepCount?: number;
  petPos?: number[];
  isInside?: boolean;
  motionStatus?: number;
  jumpCount?: number;
  moveDuration?: number;
  restDuration?: number;
  fenceCenter?: number[];
  fenceRadius?: number;
}

export class GlobalDataManager {
  private tcp: socket.TCPSocket | null = null;
  private isConnected: boolean = false;
  private isConnecting: boolean = false;
  private reconnectTimer: number = -1;
  private pingTimer: number = -1;
  private readonly RECONNECT_DELAY = 3000;
  private lastSyncTimestamp: number = 0;
  private context: common.UIAbilityContext | null = null;

  // 👇 新增：时钟启动标记
  private isClockStarted: boolean = false;

  public constructor() {
    this.initDefaultData();
  }

  private initDefaultData(): void {
    AppStorage.setOrCreate('battery', 0);
    AppStorage.setOrCreate('temp', 0);
    AppStorage.setOrCreate('envTemp', 0);
    AppStorage.setOrCreate('ntcTemp', 0);
    AppStorage.setOrCreate('humidity', 0);
    AppStorage.setOrCreate('petPos', [113.591664, 24.814131]);
    AppStorage.setOrCreate('isInsideFence', true);
    AppStorage.setOrCreate('fenceCenter', [113.591664, 24.814131]);
    AppStorage.setOrCreate('fenceRadius', 20);
    AppStorage.setOrCreate('motionStatus', 2);
    AppStorage.setOrCreate('stepCount', 0);
    AppStorage.setOrCreate('jumpCount', 0);
    AppStorage.setOrCreate('moveDuration', 0);
    AppStorage.setOrCreate('restDuration', 0);
  }

  private encodeRemainingLength(length: number): number[] {
    const encoded: number[] = [];
    let x = length;
    do {
      let encodedByte = x % 128;
      x = Math.floor(x / 128);
      if (x > 0) {
        encodedByte = encodedByte | 128;
      }
      encoded.push(encodedByte);
    } while (x > 0);
    return encoded;
  }

  private sendSubscribePacket(): void {
    const topic = "testtopic/1";
    const topicArray = new util.TextEncoder().encodeInto(topic);
    const subLen = topicArray.length;
    const remainLen = 2 + 2 + subLen + 1;
    const mqttSubscribe = new Uint8Array([
      0x82, remainLen,
      0x00, 0x01,
      (subLen >> 8) & 0xFF, subLen & 0xFF,
      ...Array.from(topicArray),
      0x00
    ]);

    this.tcp?.send({ data: mqttSubscribe.buffer }, (err) => {
      if (!err) {
        console.info(`MQTT_TAG: 订阅成功 -> 正在监听 [${topic}]`);
      } else {
        console.error('MQTT_TAG: 订阅发送失败');
      }
    });
  }

  private sendPing(): void {
    if (this.isConnected && this.tcp) {
      const pingPacket = new Uint8Array([0xC0, 0x00]);
      this.tcp.send({ data: pingPacket.buffer });
    }
  }

  public async connectToServer(isForce: boolean = false): Promise<void> {
    if (isForce) {
      console.info('MQTT_TAG: [强制重连] 清理现有连接资源');
      this.isConnected = false;
      this.isConnecting = false;
      clearInterval(this.pingTimer);
      if (this.tcp) {
        try {
          this.tcp.off('message');
          this.tcp.off('close');
          this.tcp.off('error');
          this.tcp.close();
        } catch (e) {
          console.error('MQTT_TAG: 关闭旧连接异常');
        }
        this.tcp = null;
      }
    }

    if (this.isConnecting || (this.isConnected && !isForce)) {
      console.info(`MQTT_TAG: 忽略请求 (isConnecting:${this.isConnecting}, isConnected:${this.isConnected})`);
      return;
    }

    clearTimeout(this.reconnectTimer);
    this.isConnecting = true;

    setTimeout(() => {
      this.executeConnect();
    }, 200);
  }

  private executeConnect(): void {
    console.info('MQTT_TAG: 尝试通过1883端口连接...');
    AppStorage.setOrCreate('lastSyncTime', Date.now());

    if (this.tcp) {
      this.tcp.off('message');
      this.tcp.off('close');
      this.tcp.off('error');
    }

    this.tcp = socket.constructTCPSocketInstance();

    this.tcp.on('message', (value: socket.SocketMessageInfo) => {
      try {
        let textDecoder = util.TextDecoder.create('utf-8');
        let rawData = textDecoder.decode(new Uint8Array(value.message));

        const startIdx = rawData.indexOf('{');
        const endIdx = rawData.lastIndexOf('}');

        if (startIdx !== -1 && endIdx !== -1 && endIdx > startIdx) {
          const jsonStr = rawData.substring(startIdx, endIdx + 1);
          this.processRawData(JSON.parse(jsonStr) as PetJsonPayload);
        }
      } catch (e) {
        console.error('MQTT_TAG: 解析或分发数据失败');
      }
    });

    let serverAddress: socket.NetAddress = {
      address: '',
      port: 1883,
      family: 1
    };

    this.tcp.connect({ address: serverAddress }, (err) => {
      if (err) {
        console.error('MQTT_TAG: TCP 失败 -> ' + JSON.stringify(err));
        this.isConnected = false;
        this.isConnecting = false;
        this.triggerReconnect();
        return;
      }

      this.isConnected = true;
      this.isConnecting = false;
      console.info('MQTT_TAG: 连接已通，发送 3.1.1 连接...');

      const clientId = "MK_" + Math.floor(Math.random() * 1000);
      const idEncoder = new util.TextEncoder().encodeInto(clientId);
      const idLen = idEncoder.length;
      const remainLen = 10 + 2 + idLen;

      const mqtt3Connect = new Uint8Array([
        0x10, remainLen,
        0x00, 0x04,
        0x4D, 0x51, 0x54, 0x54,
        0x04,
        0x02,
        0x00, 0x3C,
        (idLen >> 8) & 0xFF, idLen & 0xFF,
        ...Array.from(idEncoder)
      ]);

      this.tcp?.send({ data: mqtt3Connect.buffer }, (sendErr) => {
        if (!sendErr) {
          console.info('MQTT_TAG: 成功，准备订阅...');
          this.sendSubscribePacket();

          clearInterval(this.pingTimer);
          this.pingTimer = setInterval(() => this.sendPing(), 30000);

          setTimeout(() => {
            const now = Date.now();
            if (this.isConnected && (now - this.lastSyncTimestamp > 5000)) {
              let currentId = AppStorage.get<string>('currentDeviceId');
              if (currentId) {
                let payload = JSON.stringify({
                  action: "get_latest",
                  device_id: currentId
                });
                this.publish("app/sync/request", payload);
                this.lastSyncTimestamp = now;
                console.info(`MQTT_TAG: 已发出受控的数据同步请求 (设备: ${currentId})`);
              } else {
                console.info('MQTT_TAG: 暂未选中任何设备，不发送同步请求');
              }
            }
          }, 1000);
        }
      });
    });

    this.tcp.on('message', (value: socket.SocketMessageInfo) => {
      try {
        let textDecoder = util.TextDecoder.create('utf-8');
        let rawData = textDecoder.decode(new Uint8Array(value.message));
        console.info(`MQTT_TAG: 收到MQTT原始流-> ${rawData}`);
        const startIdx = rawData.indexOf('{');
        const endIdx = rawData.lastIndexOf('}');

        if (startIdx !== -1 && endIdx !== -1 && endIdx > startIdx) {
          const jsonStr = rawData.substring(startIdx, endIdx + 1);
          console.info(`MQTT_TAG: 提取到JSON-> ${jsonStr}`);
          this.processRawData(JSON.parse(jsonStr) as PetJsonPayload);
          AppStorage.setOrCreate('lastSyncTime', Date.now());
        } else {
          console.debug(`MQTT_TAG: 该数据流为MQTT心跳同步`);
          AppStorage.setOrCreate('lastSyncTime', Date.now());
        }
      } catch (e) {
        console.error('MQTT_TAG: 解析报文时发生错误: ' + e.message);
      }
    });

    this.tcp.on('error', (err) => {
      console.error('MQTT_TAG: TCP 运行时错误');
      this.isConnected = false;
      this.isConnecting = false;
      clearInterval(this.pingTimer);
      this.triggerReconnect();
    });
  }

  private updateFenceAndCheck(isInside: boolean): void {
    AppStorage.setOrCreate('isInsideFence', isInside);
    NotificationUtils.checkFenceStatus(isInside);
  }

  private updateTempAndCheck(val: number): void {
    AppStorage.setOrCreate('temp', val);
    NotificationUtils.checkTemperature(val);
  }

  private triggerReconnect(): void {
    clearTimeout(this.reconnectTimer);
    if (this.isConnecting) return;

    console.info(`MQTT_TAG: 将在 ${this.RECONNECT_DELAY}ms 后尝试重新连接...`);
    this.reconnectTimer = setTimeout(() => {
      this.connectToServer();
    }, this.RECONNECT_DELAY);
  }

  private processRawData(raw: PetJsonPayload): void {
    let currentId = AppStorage.get<string>('currentDeviceId');
    if (raw.deviceId && currentId && raw.deviceId !== currentId) return;

    if (raw.battery !== undefined) AppStorage.setOrCreate('battery', Number(raw.battery));

    // 🌟 核心解耦：只允許 NTC 觸發警報！
    if (raw.ntcTemp !== undefined) {
      AppStorage.setOrCreate('ntcTemp', Number(raw.ntcTemp));
      NotificationUtils.checkTemperature(Number(raw.ntcTemp));
    }

    if (raw.temp !== undefined) {
      AppStorage.setOrCreate('envTemp', Number(raw.temp));
    }

    if (raw.humidity !== undefined) AppStorage.setOrCreate('humidity', Number(raw.humidity));
    if (raw.petPos !== undefined) AppStorage.setOrCreate('petPos', raw.petPos);
    if (raw.isInside !== undefined) { this.updateFenceAndCheck(raw.isInside); }
    if (raw.fenceCenter !== undefined) AppStorage.setOrCreate('fenceCenter', raw.fenceCenter);
    if (raw.fenceRadius !== undefined) AppStorage.setOrCreate('fenceRadius', Number(raw.fenceRadius));
    if (raw.motionStatus !== undefined) AppStorage.setOrCreate('motionStatus', Number(raw.motionStatus));
    if (raw.stepCount !== undefined) AppStorage.setOrCreate('stepCount', Number(raw.stepCount));
    if (raw.jumpCount !== undefined) AppStorage.setOrCreate('jumpCount', Number(raw.jumpCount));
    if (raw.moveDuration !== undefined) AppStorage.setOrCreate('moveDuration', Number(raw.moveDuration));
    if (raw.restDuration !== undefined) AppStorage.setOrCreate('restDuration', Number(raw.restDuration));


    console.info('MQTT_TAG: 数据已更新至AppStorage');
  }

  public syncFenceStatus(isInside: boolean): void {
    AppStorage.setOrCreate('isInsideFence', isInside);
  }

  // 👇 修复核心：完全重构 Init 方法，植入独立全局时钟
  public init(context: common.UIAbilityContext) {
    this.context = context;
    if (!this.isClockStarted) {
      this.isClockStarted = true;
      this.updateGlobalClock(); // 立即执行一次

      setInterval(() => {
        this.updateGlobalClock();
      }, 1000);
    }
  }

  private updateGlobalClock() {
    let date = new Date();
    let h = date.getHours().toString().padStart(2, '0');
    let m = date.getMinutes().toString().padStart(2, '0');
    let s = date.getSeconds().toString().padStart(2, '0');
    AppStorage.setOrCreate('globalTimeStr', `${h}:${m}:${s}`);
  }

  private async saveToDisk(radius?: number, center?: number[]) {
    try {
      console.info('MQTT_TAG: 配置已更新至 AppStorage，暂不执行跨线程磁盘写入以防崩溃');
      // 如果你以后非要写入磁盘，请在 Index.ets 里监听 @Watch('fenceRadius') 然后去写
    } catch (e) {
      console.warn('MQTT_TAG: 持久化保存失败');
    }
  }
  // 在 GlobalDataManager 类里添加此方法
  public disconnect(): void {
    console.info('MQTT_TAG: 执行彻底断开连接 (账号登出或重置)...');
    this.isConnected = false;
    this.isConnecting = false;
    clearInterval(this.pingTimer);
    clearTimeout(this.reconnectTimer);

    if (this.tcp) {
      try {
        this.tcp.off('message');
        this.tcp.off('close');
        this.tcp.off('error');
        this.tcp.close();
      } catch (e) { }
      this.tcp = null;
    }
  }
  public publish(topic: string, message: string): void {
    if (!this.isConnected || !this.tcp) {
      console.error('MQTT_TAG: 发布失败 -> 未连接服务器');
      return;
    }
    const topicEncoder = new util.TextEncoder().encodeInto(topic);
    const msgEncoder = new util.TextEncoder().encodeInto(message);
    const topicLen = topicEncoder.length;
    const msgLen = msgEncoder.length;
    const totalRemaining = 2 + topicLen + msgLen;
    const remainingEncoded = this.encodeRemainingLength(totalRemaining);
    const mqttPublish = new Uint8Array([
      0x30,
      ...remainingEncoded,
      (topicLen >> 8) & 0xFF, topicLen & 0xFF,
      ...Array.from(topicEncoder),
      ...Array.from(msgEncoder)
    ]);
    this.tcp.send({ data: mqttPublish.buffer }, (err) => {
      if (err) console.error('MQTT_TAG: 发送 PUBLISH 失败');
    });
  }
}
export const globalManager: GlobalDataManager = new GlobalDataManager();