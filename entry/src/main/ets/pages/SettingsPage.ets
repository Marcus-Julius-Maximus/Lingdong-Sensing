import router from '@ohos.router';

@Entry
@Component
struct SettingsPage {
  build() {
    Column() {

      Row() {
        Image($r('app.media.previous'))
          .width(24)
          .height(24)
          .objectFit(ImageFit.Contain)
          .onClick(() => {
            router.back();
          })

        Text("关于系统")
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .margin({ left: 15 })
          .fontColor('#1A1A1A')

        Blank()
      }
      .width('100%')
      .padding({ top: 50, bottom: 20, left: 20, right: 20 })
      .backgroundColor('#FFFFFF');

      Scroll() {
        Column({ space: 16 }) {
          Column() {
            this.SettingItem("用户协议", $r('app.media.document'), "pages/UserAgreement")
            this.CustomDivider()

            this.SettingItem("关于软件", $r('app.media.information'), "pages/AboutPage")
            this.CustomDivider()

            this.SettingItem("帮助中心", $r('app.media.help'), "pages/HelpPage")
            this.CustomDivider()

            //this.SettingItem("", $r('app.media.settings'), "pages/")
          }
          .width('92%')
          .backgroundColor('#fff6f6f6')
          .borderRadius(24)
          .padding({ top: 4, bottom: 4 })
          .shadow({ radius: 20, color: '#08000000', offsetY: 8 })
          .margin({ top: 15 })
          .clip(true)
        }
        .width('100%')
        .padding({ bottom: 30 })
      }
      .layoutWeight(1)
      .edgeEffect(EdgeEffect.Spring);
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#F8F9FA')
  }


  @Builder CustomDivider() {
    Divider()
      .margin({ left: 60, right: 15 })
      .color('#F2F2F2')
      .strokeWidth(1)
  }


  @Builder SettingItem(title: string, icon: Resource, url: string) {
    Row() {

      Stack() {
        Image(icon)
          .width(22)
          .height(22)
          .objectFit(ImageFit.Contain)
      }
      .width(44)
      .height(44)
      .backgroundColor('#F7F8FA')
      .borderRadius(14)
      .margin({ right: 16 })

      Text(title)
        .fontSize(16)
        .fontColor('#1A1A1A')
        .fontWeight(FontWeight.Medium)

      Blank()

      Image($r('app.media.forward'))
        .width(20)
        .height(20)
        .opacity(0.9)
        .objectFit(ImageFit.Contain)
    }
    .width('100%')
    .height(72)
    .padding({ left: 16, right: 20 })
    .borderRadius(20)
    .clip(true)
    .stateStyles({
      pressed: { .backgroundColor('#F2F2F2') },
      normal: { .backgroundColor('#FFFFFF') }
    })
    .animation({ duration: 150, curve: Curve.EaseOut })
    .onClick(() => {
      router.pushUrl({ url: url });
    });
  }
}