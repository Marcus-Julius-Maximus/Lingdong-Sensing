@Component
export struct InfoFloatingPanel {
  @StorageProp('battery') battery: number = 0;
  @StorageLink('ntcTemp') temp: number = 38.0;
  @StorageProp('humidity') humidity: number = 0;
  @StorageLink('isInsideFence') isInsideFence: boolean = true;

  @State currentTime: string = "00:00:00";
  private clockTimer: number = -1;

  private updateTime(): void {
    const date: Date = new Date();
    const h: string = date.getHours().toString().padStart(2, '0');
    const m: string = date.getMinutes().toString().padStart(2, '0');
    const s: string = date.getSeconds().toString().padStart(2, '0');
    this.currentTime = `${h}:${m}:${s}`;
  }

  private stopClock(): void {
    if (this.clockTimer !== -1) {
      clearInterval(this.clockTimer);
      this.clockTimer = -1;
    }
  }

  aboutToAppear(): void {
    this.updateTime();
  }

  aboutToDisappear(): void {
    this.stopClock();
  }

  build() {
    Column() {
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
    .onVisibleAreaChange([0], (visible: boolean) => {
      if (!visible) {
        this.stopClock();
      } else if (this.clockTimer === -1) {
        this.updateTime();
        this.clockTimer = setInterval(() => this.updateTime(), 1000);
      }
    })
  }
}