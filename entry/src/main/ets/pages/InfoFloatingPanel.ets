import systemDateTime from '@ohos.systemDateTime';
import router from '@ohos.router';
import { globalManager } from './utils/GlobalContext';

// 👇 核心方案：在组件外部（文件模块层）声明纯 JS 定时器
// 这里的代码完全脱离了 ArkUI 组件树，系统无论怎么重绘、复用组件，都绝对杀不死它！
let isGlobalClockRunning = false;

function startUnkillableClock() {
  if (isGlobalClockRunning) return;
  isGlobalClockRunning = true;

  setInterval(() => {
    let date = new Date();
    let h = date.getHours().toString().padStart(2, '0');
    let m = date.getMinutes().toString().padStart(2, '0');
    let s = date.getSeconds().toString().padStart(2, '0');
    // 每秒将时间写入全局响应式内存
    AppStorage.setOrCreate('UnkillableTime', `${h}:${m}:${s}`);
  }, 1000);
}

@Component
export struct InfoFloatingPanel {
  @StorageProp('battery') battery: number = 0;
  @StorageLink('ntcTemp') temp: number = 38.0;
  @StorageProp('humidity') humidity: number = 0;
  @StorageLink('isInsideFence') isInsideFence: boolean = true;

  // 👇 组件只负责“无脑”接收全局内存里的时间，彻底卸下维护定时的包袱
  @StorageProp('UnkillableTime') currentTime: string = "00:00:00";

  aboutToAppear() {
    // 立即执行一次，防止前 1 秒显示 00:00:00
    let date = new Date();
    let h = date.getHours().toString().padStart(2, '0');
    let m = date.getMinutes().toString().padStart(2, '0');
    let s = date.getSeconds().toString().padStart(2, '0');
    AppStorage.setOrCreate('UnkillableTime', `${h}:${m}:${s}`);

    // 启动不死时钟（函数内部有防重复启动保护）
    startUnkillableClock();
  }

  build() {
    Column() {
      // 这里的 currentTime 会自动随着 AppStorage 的改变而丝滑刷新
      Text(`Time: ${this.currentTime}`)
        .fontSize(28)
        .fontWeight(FontWeight.Bold)
        .fontColor('#FFFFFF')
        .margin({ bottom: 8, top: 12 })

      Column({ space: 8 }) {
        Row() {
          Row({ space: 0 }) {
            Text("电量: ").fontSize(16).fontColor('#CCCCCC')
            Text(`${Math.round(this.battery)}%`)
              .fontSize(16)
              .fontColor('#FFFFFF')
              .fontWeight(FontWeight.Medium)
          }.width('45%').justifyContent(FlexAlign.Center).margin({ left: 38 })

          Row({ space: 0 }) {
            Text("围栏: ").fontSize(16).fontColor('#CCCCCC')
            Text(this.isInsideFence ? "安全" : "越界")
              .fontSize(16)
              .fontColor(this.isInsideFence ? '#FFFFFF' : '#FF4D4F')
              .fontWeight(this.isInsideFence ? FontWeight.Medium : FontWeight.Bold)
          }.width('45%')
        }
        .width('100%')
        .justifyContent(FlexAlign.Center)
      }
      .margin({ bottom: 15 })
    }
    .width(350)
    .alignItems(HorizontalAlign.Center)
    .backgroundColor('rgba(0, 0, 0, 0.3)')
    .borderRadius(20)
    .backgroundBlurStyle(BlurStyle.Thin)
    .border({ width: 1, color: 'rgba(255, 255, 255, 0.15)' })
    .margin({ top: 100 })
  }
}