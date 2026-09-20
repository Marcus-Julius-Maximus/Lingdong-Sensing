import router from '@ohos.router';
import preferences from '@ohos.data.preferences';
import { webview } from '@kit.ArkWeb';
import { globalManager } from './utils/GlobalContext';

class JSBridge {
  callback: (lng: number, lat: number) => void = (lng, lat) => {};
  onMapClick(lng: number, lat: number) {
    this.callback(lng, lat);
  }
}

interface FenceUpdatePayload {
  device_id: string;
  fence_lng: number;
  fence_lat: number;
  fence_radius: number;
}

@Entry
@Component
struct Fence {
  controller: webview.WebviewController = new webview.WebviewController();
  private jsBridge = new JSBridge();
  @StorageLink('isInsideFence') isInsideFence: boolean = true;
  @StorageLink('fenceRadius') @Watch('onFenceChange') fenceRadius: number = 20;
  @StorageLink('fenceCenter') @Watch('onFenceChange') fenceCenter: number[] = [113.591664, 24.814131];
  @StorageLink('petPos') @Watch('onPetPosChange') petPos: number[] = [113.591664, 24.814131];

  @State isEditing: boolean = false;

  onFenceChange() {
    this.syncMap();
  }

  onPetPosChange() {
    this.syncMap();
  }


  async aboutToAppear() {
    let syncRadius: number | undefined = AppStorage.get<number>('fenceRadius');
    let syncCenter: number[] | undefined = AppStorage.get<number[]>('fenceCenter');
    if (syncRadius === 20 || syncRadius === undefined || syncCenter === undefined) {
      console.info('[FenceLog] 后台无同步数据或为默认值，尝试加载本地持久化数据');
      await this.loadSettings();
    } else {
      console.info('[FenceLog] 检测到后台已同步最新数据');
      this.fenceRadius = syncRadius;
      this.fenceCenter = syncCenter;
    }

    this.jsBridge.callback = (lng, lat) => {
      this.fenceCenter = [lng, lat];
      this.checkFenceStatus();
    };
  }

  async loadSettings() {
    try {
      let pref = await preferences.getPreferences(getContext(this), 'fence_store');
      this.fenceRadius = await pref.get('radius', 20) as number;
      let centerStr = await pref.get('center', "113.617542,24.822306") as string;
      this.fenceCenter = centerStr.split(',').map(v => parseFloat(v));

      this.checkFenceStatus();
    } catch (e) { console.error("加载失败"); }
  }

  async saveToPreferences() {
    try {
      let pref = await preferences.getPreferences(getContext(this), 'fence_store');
      await pref.put('radius', this.fenceRadius);
      await pref.put('center', this.fenceCenter.join(','));
      await pref.flush();
    } catch (e) { console.error("保存失败"); }
  }

  getDistance(pos1: number[], pos2: number[]): number {
    const R = 6378137;
    const dLat = (pos2[1] - pos1[1]) * Math.PI / 180;
    const dLng = (pos2[0] - pos1[0]) * Math.PI / 180;
    const a = Math.sin(dLat / 2) * Math.sin(dLat / 2) +
      Math.cos(pos1[1] * Math.PI / 180) * Math.cos(pos2[1] * Math.PI / 180) *
      Math.sin(dLng / 2) * Math.sin(dLng / 2);
    const c = 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
    return R * c;
  }

  checkFenceStatus() {
    const distance = this.getDistance(this.petPos, this.fenceCenter);
    const result = distance <= this.fenceRadius;
    if (AppStorage.get<boolean>('isInsideFence') !== result) {
      AppStorage.setOrCreate('isInsideFence', result);
      console.info(`[FenceLog] 围栏状态变更: ${result}`);
    }
  }

  syncMap() {
    try {
      this.controller.runJavaScript(`updateFence(${this.fenceCenter[0]}, ${this.fenceCenter[1]}, ${this.fenceRadius})`);
      this.controller.runJavaScript(`updatePetPos(${this.petPos[0]}, ${this.petPos[1]})`);
    } catch (e) {
      console.warn("Webview未就绪，暂存同步");
    }
    this.checkFenceStatus();
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      Web({ src: $rawfile('fence_map.html'), controller: this.controller })
        .width('100%').height('100%')
        .domStorageAccess(true)
        .javaScriptAccess(true)
        .javaScriptProxy({
          object: this.jsBridge,
          name: "JSBridge",
          methodList: ["onMapClick"],
          controller: this.controller
        })
        .onPageEnd(() => { this.syncMap(); })

      Button() {
        Image($r('app.media.pet_collar'))
          .width(39).height(39)
      }
      .width(45).height(45)
      .backgroundColor(Color.White)
      .borderRadius(10)
      .shadow({ radius: 15, color: '#20000000', offsetY: 5 })
      .position({ x: '86%', y: '61%' })
      .onClick(() => {
        this.controller.runJavaScript(`reCenterPet()`);
      })

      Row() {
        Button() {
          Image($r('app.media.previous')).width(24).height(24)
        }
        .width(44).height(44).backgroundColor('#AAFFFFFF').borderRadius(22)
        .onClick(() => router.back())

        Blank()

        Row() {
          Text(`${this.fenceRadius}`).fontSize(20).fontWeight(FontWeight.Bolder)
            .fontColor(this.isEditing ? '#007DFF' : Color.Black)
          Text("m").fontSize(12).fontColor(Color.Grey).margin({ bottom: 2, left: 2 })
        }
        .margin({ right: 15 }).padding({ left: 12, right: 12, top: 4, bottom: 4 })
        .backgroundColor('#CCFFFFFF').borderRadius(15)

        Text(this.isInsideFence ? "✅ 安全" : "⚠️ 越界")
          .fontSize(14).fontColor(Color.White)
          .padding({ left: 12, right: 12, top: 8, bottom: 8 })
          .backgroundColor(this.isInsideFence ? "#FF4CAF50" : "#FFD32F2F")
          .borderRadius(20)
          .animation({ duration: 300 })

      }.width('100%').padding({ top: 50, left: 20, right: 20 })

      Column() {
        Rect().width(40).height(4).fill('#E0E0E0').borderRadius(2).margin({ top: 12, bottom: 20 })
        Text(this.isEditing ? "正在设置围栏..." : "电子围栏已锁定").fontSize(18).fontWeight(FontWeight.Bold).width('100%')

        Slider({ value: this.fenceRadius, min: 20, max: 1500, step: 20 })
          .enabled(this.isEditing).opacity(this.isEditing ? 1 : 0.3)
          .selectedColor('#007DFF')
          .onChange((v) => {
            this.fenceRadius = Math.floor(v);
            this.controller.runJavaScript(`setRadius(${this.fenceRadius})`);
            this.checkFenceStatus();
          })

        Button(this.isEditing ? "完成并保存设置" : "重新选址")
          .width('100%').height(50).margin({ top: 20 })
          .backgroundColor(this.isEditing ? "#007DFF" : "#F0F7FF")
          .fontColor(this.isEditing ? Color.White : "#007DFF")
          .borderRadius(12)
          .onClick(() => {
            if (!this.isEditing) {
              this.isEditing = true;
              this.controller.runJavaScript(`setEditMode(true)`);
            } else {
              this.isEditing = false;
              this.controller.runJavaScript(`setEditMode(false)`);

              this.saveToPreferences();

              let currentDeviceId = AppStorage.get<string>('currentDeviceId') || 'MK-000100';
              const fencePayload: FenceUpdatePayload = {
                device_id: currentDeviceId, // ✅ 使用真实的设备 ID
                fence_lng: this.fenceCenter[0],
                fence_lat: this.fenceCenter[1],
                fence_radius: this.fenceRadius
              };
              globalManager.publish("app/fence/update", JSON.stringify(fencePayload));
              globalManager.syncFenceStatus(this.isInsideFence);
              this.syncMap();
            }
          })
      }
      .width('100%').padding({ left: 25, right: 25, bottom: 40 })
      .backgroundColor(Color.White).borderRadius({ topLeft: 32, topRight: 32 })
      .shadow({ radius: 30, color: '#20000000', offsetY: -10 })
      .position({ y: '68%' })
    }
    .width('100%').height('100%')
  }
}