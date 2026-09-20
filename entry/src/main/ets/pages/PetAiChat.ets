import webview from '@ohos.web.webview';
import { globalManager } from './utils/GlobalContext';

// 统一宠物实时数据接口（推送用 & JSBridge 返回用）
interface PetRealData {
  battery: number;
  temp: number;
  humidity: number;
  petPos: number[];
  isInsideFence: boolean;
  motionStatus: number;
  stepCount: number;
  jumpCount: number;
  moveDuration: number;
  restDuration: number;
  fenceCenter: number[];
  fenceRadius: number;
}

interface FenceStatusData {
  isInside: boolean;
  center: number[];
  radius: number;
}

interface JSBridgeObject {
  getPetData: () => string;
  requestLatestData: () => void;
  sendCommand: (command: string) => void;
  requestFenceStatus: () => void;
}

@Entry
@Component
export struct PetAiChat {
  controller: webview.WebviewController = new webview.WebviewController();

  // 所有需要联动的 AppStorage 属性，统一绑定 @Watch('onDataChange')
  @StorageLink('petPos') @Watch('onDataChange') petPos: number[] = [0, 0];
  @StorageLink('ntcTemp') @Watch('onDataChange') temp: number = 0;
  @StorageLink('humidity') @Watch('onDataChange') humidity: number = 0;
  @StorageLink('motionStatus') @Watch('onDataChange') motionStatus: number = 2;
  @StorageLink('stepCount') @Watch('onDataChange') stepCount: number = 0;
  @StorageLink('battery') @Watch('onDataChange') battery: number = 0;
  @StorageLink('isInsideFence') @Watch('onDataChange') isInsideFence: boolean = true;
  @StorageLink('jumpCount') @Watch('onDataChange') jumpCount: number = 0;
  @StorageLink('moveDuration') @Watch('onDataChange') moveDuration: number = 0;
  @StorageLink('restDuration') @Watch('onDataChange') restDuration: number = 0;
  @StorageLink('fenceCenter') @Watch('onDataChange') fenceCenter: number[] = [];
  @StorageLink('fenceRadius') @Watch('onDataChange') fenceRadius: number = 20;
  @StorageLink('currentDeviceId') @Watch('onDeviceSwitch') currentDeviceId: string = '';

  // JSBridge 对象
  private jsBridge: JSBridgeObject = {
    getPetData: (): string => {
      const data: PetRealData = {
        battery: AppStorage.get<number>('battery') ?? 0,
        temp: AppStorage.get<number>('temp') ?? 0,
        humidity: AppStorage.get<number>('humidity') ?? 0,
        petPos: AppStorage.get<number[]>('petPos') ?? [0, 0],
        isInsideFence: AppStorage.get<boolean>('isInsideFence') ?? true,
        motionStatus: AppStorage.get<number>('motionStatus') ?? 2,
        stepCount: AppStorage.get<number>('stepCount') ?? 0,
        jumpCount: AppStorage.get<number>('jumpCount') ?? 0,
        moveDuration: AppStorage.get<number>('moveDuration') ?? 0,
        restDuration: AppStorage.get<number>('restDuration') ?? 0,
        fenceCenter: AppStorage.get<number[]>('fenceCenter') ?? [],
        fenceRadius: AppStorage.get<number>('fenceRadius') ?? 20
      };
      return JSON.stringify(data);
    },

    requestLatestData: () => {
      this.pushDataToWeb();
    },

    sendCommand: (command: string) => {
      if (command === 'find_pet') {
        globalManager.publish('app/command', JSON.stringify({ cmd: 'locate' }));
      }
    },

    requestFenceStatus: () => {
      const status: FenceStatusData = {
        isInside: AppStorage.get<boolean>('isInsideFence') ?? true,
        center: AppStorage.get<number[]>('fenceCenter') ?? [],
        radius: AppStorage.get<number>('fenceRadius') ?? 20
      };
      this.controller.runJavaScript(`onFenceData(${JSON.stringify(status)})`);
    }
  };
  onDeviceSwitch() {
    this.controller.runJavaScript("clearChatHistory()");
    this.pushDataToWeb();
  }
  // @Watch 回调：任何一个被监听的属性变化都会触发
  onDataChange() {
    this.pushDataToWeb();
  }

  // 推送完整实时数据到 WebView
  pushDataToWeb() {
    const data: PetRealData = {
      battery: this.battery,
      temp: this.temp,
      humidity: this.humidity,
      petPos: this.petPos,
      isInsideFence: this.isInsideFence,
      motionStatus: this.motionStatus,
      stepCount: this.stepCount,
      jumpCount: this.jumpCount,
      moveDuration: this.moveDuration,
      restDuration: this.restDuration,
      fenceCenter: this.fenceCenter,
      fenceRadius: this.fenceRadius
    };
    this.controller.runJavaScript(`onPetDataUpdate(${JSON.stringify(data)})`);
  }

  aboutToAppear() {
    // 页面出现时的逻辑（可留空）
  }

  build() {
    Column() {
      Web({
        src: $rawfile("chat.html"),
        controller: this.controller
      })
        .width("100%")
        .height("100%")
        .javaScriptAccess(true)
        .onlineImageAccess(true)
        .domStorageAccess(true)
        .javaScriptProxy({
          object: this.jsBridge,
          name: "JSBridge",
          methodList: ["getPetData", "requestLatestData", "sendCommand", "requestFenceStatus"], // 补上 getPetData
          controller: this.controller
        })
        .onPageEnd(() => {
          // 网页加载完毕，首次推送
          this.pushDataToWeb();
        })
    }
  }
}