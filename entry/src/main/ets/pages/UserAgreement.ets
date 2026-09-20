import router from '@ohos.router';

@Entry
@Component
struct UserAgreement {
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

        Text("用户协议")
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
        Text(`
一、服务说明
1. 本应用配合智能宠物定位硬件设备使用，提供实时定位、运动及健康监测预警、电子围栏、轨迹记录等功能。
2. 设备数据通过无线网络传输至应用端，应用仅提供数据展示与管理服务，不保证极端环境下绝对不间断服务。

二、用户义务
1. 禁止将本设备及应用用于非法追踪、侵犯他人隐私等违法违规行为，一经发现将立即停止服务并保留追责权利。

三、硬件与数据
1. 设备定位精度受环境、信号、天气、遮挡物等因素影响，实际使用效果可能存在偏差。
2. 应用所展示的位置、步数、电量、报警等信息均来自硬件上传，设备故障、信号弱可能导致数据延迟或异常。

四、免责条款
1. 因信号盲区、设备断电、设备故障、网络中断等原因导致定位失败或报警延迟，本方不承担由此造成的直接或间接损失。
2. 宠物安全、走失、意外等责任由宠物主人自行承担，本设备仅为辅助管理工具，不代表安全保障承诺。

五、协议修改
1. 平台有权在必要时修改协议，修改后将应用内公示，继续使用即视为同意更新后的协议。
2. 如不同意本协议，请立即停止使用设备及应用。

六、其他
1. 本协议自用户使用设备及应用之日起生效。
2. 本协议最终解释权归开发方松山'灵动感知'团队所有。
        `)
          .fontSize(16)
          .lineHeight(26)
          .padding(15);
      }
      .layoutWeight(1);
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Color.White);
  }
}