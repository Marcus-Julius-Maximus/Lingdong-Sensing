import router from '@ohos.router';

@Entry
@Component
struct HelpPage {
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

        Text("帮助中心")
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
        Column({ space: 18 }) {
          Text("常见问题")
            .fontSize(22)
            .fontWeight(FontWeight.Bold);

          Text("1. 设备无法连接？")
            .fontSize(17)
            .fontWeight(FontWeight.Bold);
          Text("① 检查设备是否开机、电量充足\n② 检查手机网络是否正常\n③ 设备靠近手机重新绑定\n④ 重启设备与APP重试")
            .fontSize(15)
            .lineHeight(24);

          Text("2. 定位不准确/不更新？")
            .fontSize(17)
            .fontWeight(FontWeight.Bold);
          Text("① 室内/地下室信号弱会影响定位\n② 确保设备佩戴在开阔位置\n③ 检查设备网络信号强度\n④ 定位存在一定正常偏差")
            .fontSize(15)
            .lineHeight(24);

          Text("3. 电子围栏不报警？")
            .fontSize(17)
            .fontWeight(FontWeight.Bold);
          Text("① 确认围栏已开启\n② 围栏半径设置过小可能频繁触发\n③ 设备网络延迟可能导致报警滞后")
            .fontSize(15)
            .lineHeight(24);

          Text("4. 设备耗电很快？")
            .fontSize(17)
            .fontWeight(FontWeight.Bold);
          Text("① 频繁定位/网络弱会增加耗电\n② 关闭不必要的实时刷新频率\n③ 低温环境会影响电池续航\n④ 长期使用建议及时充电")
            .fontSize(15)
            .lineHeight(24);

          Text("5. 设备如何充电与保养？")
            .fontSize(17)
            .fontWeight(FontWeight.Bold);
          Text("① 使用标配充电线充电\n② 避免浸泡、摔打、高温暴晒\n③ 保持充电口清洁干燥\n④ 长期不用请充满电存放")
            .fontSize(15)
            .lineHeight(24);

          Text("联系我们")
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .margin({ top: 10 });

          Text("技术支持：松山'灵动感知'团队\n版本：V1.2.8\n")
            .fontSize(14)
            .fontColor("#666")
            .lineHeight(22)
            .margin({ bottom: 30 });
        }
        .padding(15)
        .width('100%');
      }
      .layoutWeight(1);
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Color.White);
  }
}