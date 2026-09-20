@Component
export struct PetFloatCard {

  @StorageLink('ntcTemp') temp: number = 38.0;
  @StorageLink('motionStatus') motionStatus: number = 0;
  @StorageLink('stepCount') stepCount: number = 0;
  @StorageLink('moveDuration') moveDuration: number = 0;
  @StorageLink('restDuration') restDuration: number = 0;


  private getMotionText(): string {
    if (this.motionStatus === 3) return "剧烈跳跃";
    if (this.motionStatus === 1) return "活跃运动";
    return "静止小憩";
  }

  build() {
    Column({ space: 8 }) {

      Row() {
        Text("宠物状态")
          .fontSize(14)
          .fontColor('#CCFFFFFF')
          .layoutWeight(1)


        Text(`${this.temp.toFixed(1)}°C`)
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.temp >= 39.1 ? '#ff000000' : '#FFFFFF')
      }
      .width('100%')


      Row() {
        Text(this.getMotionText())
          .fontSize(14)
          .fontColor('#FFFFFF')
          .backgroundColor(this.temp >= 39.1 ? 'rgba(255, 77, 79, 0.3)' : 'rgba(255, 255, 255, 0.15)')
          .padding({ left: 8, right: 8, top: 2, bottom: 2 })
          .borderRadius(10)

        if (this.temp >= 39.1) {
          Text("⚠️ 高温")
            .fontSize(14)
            .fontColor('#ff000000')
            .margin({ left: 5 })
        }
      }
      .width('100%')

      Divider().color('rgba(255, 255, 255, 0.1)')


      Column({ space: 4 }) {
        Row() {
          Text("今日步数:").fontSize(11).fontColor('#AAFFFFFF')
          Blank()
          Text(`${this.stepCount}`).fontSize(11).fontColor('#FFFFFF')
            .padding({ left: 0, right: 64, top: 0, bottom: 0 })
        }.width('100%')

        Row() {
          Text("活跃/休息:").fontSize(11).fontColor('#AAFFFFFF')
          Blank()
          Text(` ${this.moveDuration}分钟/${this.restDuration}分钟`).fontSize(11).fontColor('#FFFFFF')
        }.width('100%')
      }
    }
    .width(180)
    .padding(12)
    .backgroundColor(this.temp >= 39.1 ? 'rgba(180, 0, 0, 0.6)' : 'rgba(0, 0, 0, 0.4)')
    .borderRadius(12)
    .backgroundBlurStyle(BlurStyle.Thin)
    .border({
      width: 1,
      color: this.temp >= 39.1 ? 'rgba(255, 77, 79, 0.8)' : 'rgba(255, 255, 255, 0.1)'
    })
    .animation({ duration: 400, curve: Curve.EaseInOut })
    .margin({ top: 210, right: -180 })
  }
}