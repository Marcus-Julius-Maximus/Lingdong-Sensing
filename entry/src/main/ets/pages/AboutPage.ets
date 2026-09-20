import router from '@ohos.router';

@Entry
@Component
struct AboutPage {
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
          Text("基于OpenHarmony的低功\n耗宠物动态感知与定位系统")
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .margin({ top: 10 });


          Text("版本号：V1.2.8")
            .fontSize(16)
            .fontColor('#666');

          Text("系统介绍")
            .fontSize(20)
            .fontWeight(FontWeight.Bold);
          Text(`本系统基于鸿蒙ArkTS开发，搭配低功耗物联网硬件，专为宠物安全守护与实时交互设计。实现精准定位、运动监测、电子围栏、健康状态预警一体化管理，解决宠物走失、无人陪伴、安全监护等核心问题，适用于家庭、户外等多场景使用。`)
            .fontSize(16)
            .lineHeight(26);

          Text("核心功能")
            .fontSize(20)
            .fontWeight(FontWeight.Bold);
          Text(` 实时定位：GPS/北斗+基站融合定位
 状态监测：体温、电量、运动步数实时监测
 健康分析：记录宠物健康数据并给出分析与预警
 电子围栏：自定义安全区域，越界自动告警
 远程通信：4G蜂窝网络无论何时何处始终陪伴
 低功耗设计：硬件长续航，适合长期携带
 数据安全：用户信息加密，保护隐私安全`)
            .fontSize(16)
            .lineHeight(26);

          Text("技术支持")
            .fontSize(20)
            .fontWeight(FontWeight.Bold);
          Text(`开发环境：DevEco Studio
通信技术：4GLTE蜂窝网络
定位技术：多模卫星,蜂窝定位
适用设备：鸿蒙手机,智能宠物穿戴硬件
版权所有 © 2026 松山"灵动感知团队"`)
            .fontSize(16)
            .lineHeight(26)
            .fontColor('#666')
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